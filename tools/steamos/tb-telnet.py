#!/usr/bin/env python3
"""Talk to the TB710FU initramfs /diag.sh telnetd (172.16.42.1:23) without telnetlib.

  python3 tools/steamos/tb-telnet.py "uname -a" "dmesg | tail -5"
  python3 tools/steamos/tb-telnet.py --file cmds.txt --out work/steamos/diag/run.log

Each command runs in the same shell (busybox `sh -l`), so exports/cd persist.
Output is stripped of telnet IAC negotiation and echoed command lines.
"""
import argparse
import os
import re
import socket
import sys
import time

HOST = os.environ.get("TB_DIAG_HOST", "172.16.42.1")
PORT = int(os.environ.get("TB_DIAG_PORT", "23"))


def strip_iac(data):
    out = bytearray()
    i = 0
    while i < len(data):
        if data[i] == 0xFF and i + 1 < len(data):
            cmd = data[i + 1]
            if cmd == 0xFA:  # subnegotiation
                j = data.find(b"\xFF\xF0", i)
                i = (j + 2) if j >= 0 else len(data)
                continue
            i += 3 if cmd in (0xFB, 0xFC, 0xFD, 0xFE) else 2
            continue
        out.append(data[i])
        i += 1
    return bytes(out)


class Diag:
    def __init__(self, timeout=8.0):
        self.s = socket.create_connection((HOST, PORT), timeout=timeout)
        self.s.settimeout(1.0)
        self.buf = b""
        self._drain(1.2)

    def _drain(self, seconds):
        end = time.time() + seconds
        while time.time() < end:
            try:
                d = self.s.recv(65536)
                if not d:
                    break
                self.buf += d
            except socket.timeout:
                continue
            except OSError:
                break

    def run(self, cmd, wait=1.5):
        self.s.sendall(cmd.encode() + b"\n")
        self.buf = b""
        self._drain(wait)
        text = strip_iac(self.buf).decode("utf-8", "replace")
        text = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", text)
        lines = text.splitlines()
        # drop the echoed command line and the trailing prompt
        if lines and lines[0].strip().endswith(cmd.strip()):
            lines = lines[1:]
        while lines and lines[-1].strip() in ("", "~ #", "#", "$"):
            lines.pop()
        return "\n".join(lines)

    def close(self):
        try:
            self.s.close()
        except OSError:
            pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmds", nargs="*")
    ap.add_argument("--file")
    ap.add_argument("--out")
    ap.add_argument("--wait", type=float, default=1.5)
    args = ap.parse_args()
    cmds = list(args.cmds)
    if args.file:
        cmds += [l.strip() for l in open(args.file) if l.strip() and not l.startswith("#")]
    if not cmds:
        sys.exit("no commands")

    d = Diag()
    chunks = []
    try:
        for c in cmds:
            out = d.run(c, wait=args.wait)
            chunks.append(f"### {c}\n{out}\n")
            print(f"### {c}\n{out}\n")
    finally:
        d.close()
    if args.out:
        os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
        open(args.out, "w").write("\n".join(chunks))
        print(f"[saved] {args.out}")


if __name__ == "__main__":
    main()
