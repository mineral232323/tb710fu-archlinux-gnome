#!/usr/bin/env python3
"""Lay the Android vendor files collected by fetch_vendor_firmware.sh out as a
/usr/lib/firmware tree that lichwang's DTB actually asks for, and inject nothing.

    python3 tools/steamos/map_vendor_firmware.py            # -> work/steamos/firmware/

Sources (work/steamos/android-fw/*.tar) are searched by file name; the author's DTB uses
these paths (see docs/firmware.md of lichwang/tb710fu-hyperos-steamos):

    novatek/novatek_nt36532_fw.bin
    qcom/sm8650/xiaoxin/gt/gen70900_zap.mbn
    qcom/sm8650/xiaoxin/gt/adsp.mdt + adsp.b00..bNN + adsp_dtb.mdt/.bNN
    qcom/sm8650/xiaoxin/gt/cdsp.mdt + cdsp.b00..bNN + cdsp_dtb.mdt/.bNN
    qcom/sm8650/xiaoxin/gt/{adspr,adsps,adspua,cdspr,battmgr}.jsn
    qcom/sm8650/xiaoxin/gt/vpu33_4v.mbn
    qcom/sm8650/Lenovo-TB710FU-tplg.bin     (stock tplg with I2S_SINK -> TDM_SINK)
    aw882xx_acf.bin, awinic/aw88461_tb710fu.bin

The tplg fix is the author's: module id 0x0700100A (I2S_SINK) -> 0x0700100E (TDM_SINK).
"""
import io
import os
import shutil
import sys
import tarfile

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(REPO, "work/steamos/android-fw")
DST = os.path.join(REPO, "work/steamos/firmware")
GT = "qcom/sm8650/xiaoxin/gt"

I2S_SINK = bytes.fromhex("0700100a")
TDM_SINK = bytes.fromhex("0700100e")


def load():
    files = {}
    for name in sorted(os.listdir(SRC)) if os.path.isdir(SRC) else []:
        if not name.endswith(".tar"):
            continue
        try:
            tar = tarfile.open(os.path.join(SRC, name))
        except tarfile.TarError:
            continue
        for m in tar:
            if m.isfile():
                files.setdefault(os.path.basename(m.name), []).append((name, tar, m))
    return files


def put(files, basename, dest, report, transform=None):
    for src, tar, memb in files.get(basename, []):
        data = tar.extractfile(memb).read()
        if transform:
            data = transform(data)
        path = os.path.join(DST, dest)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)
        report.append(f"  {basename:34s} (from {src}) -> {dest}  {len(data)} B")
        return True
    report.append(f"  MISSING {basename}")
    return False


def tplg_fix(data):
    n = data.count(I2S_SINK)
    if n == 1:
        data = data.replace(I2S_SINK, TDM_SINK)
        print("  tplg: I2S_SINK -> TDM_SINK applied")
    elif n == 0:
        print("  tplg: 0x0700100A not found (already TDM, or a different tplg)")
    else:
        print(f"  tplg: 0x0700100A appears {n} times -> NOT patched, inspect by hand")
    return data


def main():
    if not os.path.isdir(SRC):
        sys.exit(f"no {SRC} -- run tools/steamos/fetch_vendor_firmware.sh first")
    os.makedirs(DST, exist_ok=True)
    files = load()
    print(f"== {len(files)} unique file names in {SRC}")
    rep = []

    # ADSP / CDSP: .mdt plus its .b00..bNN segment files
    for base in ("adsp", "adsp_dtb", "cdsp", "cdsp_dtb"):
        put(files, f"{base}.mdt", f"{GT}/{base}.mdt", rep)
        for i in range(0, 64):
            name = f"{base}.b{i:02d}"
            if name not in files:
                break
            put(files, name, f"{GT}/{name}", rep)
            rep[-1] = rep[-1].replace("from", "seg from")
    for jsn in ("adspr.jsn", "adsps.jsn", "adspua.jsn", "cdspr.jsn", "battmgr.jsn"):
        put(files, jsn, f"{GT}/{jsn}", rep)

    put(files, "gen70900_zap.mbn", f"{GT}/gen70900_zap.mbn", rep)
    put(files, "vpu33_4v.mbn", f"{GT}/vpu33_4v.mbn", rep)

    # touch firmware: HyperOS calls it novatek_ts_fw.bin
    ok = put(files, "novatek_nt36532_fw.bin", "novatek/novatek_nt36532_fw.bin", rep)
    if not ok:
        ok = put(files, "novatek_ts_fw.bin", "novatek/novatek_nt36532_fw.bin", rep)
    if not ok:
        put(files, "nt36532_fw.bin", "novatek/novatek_nt36532_fw.bin", rep)

    # audio topology: stock Lenovo tplg + the author's I2S_SINK -> TDM_SINK fix
    tplgs = [b for b in files if b.endswith(".tplg") and "TB710FU" in b.upper()]
    tplgs += [b for b in files if b.endswith(".tplg") and b not in tplgs]
    for name in tplgs:
        if put(files, name, "qcom/sm8650/Lenovo-TB710FU-tplg.bin", rep, tplg_fix):
            break

    put(files, "aw882xx_acf.bin", "aw882xx_acf.bin", rep)
    put(files, "aw88461_tb710fu.bin", "awinic/aw88461_tb710fu.bin", rep)

    print("\n".join(rep))
    print(f"\n== tree: {DST}")
    for root, _, names in os.walk(DST):
        for n in sorted(names):
            p = os.path.join(root, n)
            print(f"  {os.path.relpath(p, DST):44s} {os.path.getsize(p):>10d}")
    print("\nNext: bash tools/steamos/inject_firmware.sh")


if __name__ == "__main__":
    main()
