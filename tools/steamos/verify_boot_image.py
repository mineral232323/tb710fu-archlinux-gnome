#!/usr/bin/env python3
"""Verify a TB710FU Android boot v4 image that carries a kShimC payload.

Checks, all offline:
  * boot v4 header: magic, header_version, ramdisk_size (must be 0 for kShimC),
    cmdline (from the DTB's /chosen/bootargs)
  * the payload gzip contains a cpio initramfs, and /bin/busybox inside it is an
    aarch64 static ELF.  This is the check that would have caught the 2026-11-01
    black screen: the author's kernel/build.sh copies /bin/busybox from the build
    container, so building on an x86_64 host embeds an x86_64 busybox and the
    arm64 kernel cannot exec /init -> "No working init found" -> invisible halt.
  * a DTB given with --dtb is byte-identical inside the payload.

Usage:
  python3 tools/steamos/verify_boot_image.py work/steamos/boot-fixed/*.img --dtb work/steamos/dtb/diag.dtb
  (--dtb applies to every image: useful only when they share the DTB; omit it otherwise)
"""
import argparse
import hashlib
import struct
import sys
import zlib

MACHINE = {183: "aarch64", 62: "x86_64", 40: "arm"}


def gunzip_members(d, limit=64 * 1024 * 1024):
    """Yield (offset, decompressed) for every gzip member in d."""
    idx = 0
    while True:
        i = d.find(b"\x1f\x8b\x08", idx)
        if i < 0:
            return
        idx = i + 1
        try:
            raw = zlib.decompressobj(31).decompress(d[i : i + limit])
        except Exception:
            continue
        if raw:
            yield i, raw


def find_cpio(raw):
    if raw[:6] != b"070701":
        return None
    pos = 0
    entries = []
    busybox = None
    while pos + 110 <= len(raw) and raw[pos : pos + 6] == b"070701":
        h = raw[pos : pos + 110]
        try:
            size, namesize = int(h[54:62], 16), int(h[94:102], 16)
        except ValueError:
            break
        name = raw[pos + 110 : pos + 110 + namesize - 1].decode("utf8", "replace")
        data_at = (pos + 110 + namesize + 3) & ~3
        if name == "bin/busybox" or name.endswith("/busybox"):
            blob = raw[data_at : data_at + size]
            if blob[:4] == b"\x7fELF":
                busybox = struct.unpack("<H", blob[18:20])[0]
        entries.append(name)
        pos = (data_at + size + 3) & ~3
        if name == "TRAILER!!!":
            break
    return busybox, entries


def scan_initramfs(d, depth=0):
    if depth > 3:
        return []
    out = []
    for off, raw in gunzip_members(d):
        r = find_cpio(raw)
        if r:
            out.append((depth, off, r[0], r[1]))
        else:
            out.extend(scan_initramfs(raw, depth + 1))
    return out


def payloads(d):
    """Yield decompressed payload blobs (the kShimC packed kernel)."""
    for off, raw in gunzip_members(d):
        if len(raw) > 10_000_000:
            yield off, raw


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("images", nargs="+")
    ap.add_argument("--dtb")
    args = ap.parse_args()
    dtb = open(args.dtb, "rb").read() if args.dtb else None
    rc = 0
    for path in args.images:
        d = open(path, "rb").read()
        print(f"== {path}  ({len(d):,} B)")
        magic = d[:8]
        if magic != b"ANDROID!":
            print(f"   FAIL magic {magic!r} (expected b'ANDROID!')")
            rc = 1
            continue
        kernel_size, _, ramdisk_size, _ = struct.unpack("<IIII", d[8:24])
        header_version = struct.unpack("<I", d[40:44])[0]
        cmdline = d[44 : 44 + 512].split(b"\x00")[0].decode("utf8", "replace")
        sha = hashlib.sha256(d).hexdigest()
        print(f"   sha256     {sha}")
        print(f"   header     v{header_version} kernel={kernel_size:,} ramdisk={ramdisk_size}")
        print(f"   cmdline    {cmdline}")
        if header_version != 4:
            print("   WARN header_version != 4")
        if ramdisk_size != 0:
            print("   NOTE ramdisk_size != 0 (initramfs lives in the Image instead)")

        found = scan_initramfs(d)
        if not found:
            print("   FAIL no cpio initramfs found in the payload")
            rc = 1
        for depth, off, busy, entries in found:
            arch = MACHINE.get(busy, f"unknown({busy})")
            verdict = "OK" if busy == 183 else "FAIL busybox is not aarch64"
            print(f"   initramfs  depth={depth} off={hex(off)} busybox={arch} "
                  f"({verdict}) entries={len(entries)} {entries[:6]}")
            if busy != 183:
                rc = 1
        if dtb:
            hit = any(raw.find(dtb) >= 0 for _, raw in payloads(d))
            print(f"   dtb        {hashlib.sha256(dtb).hexdigest()[:16]} embedded={'yes' if hit else 'NO'}")
            if not hit:
                rc = 1
    print("== RESULT:", "OK" if rc == 0 else "PROBLEMS FOUND")
    return rc


if __name__ == "__main__":
    sys.exit(main())
