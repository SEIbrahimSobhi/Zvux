#!/usr/bin/env python3
"""M5 test-only PE32+ validator (no runtime dependency for Zvux programs)."""
import struct
import sys

path = sys.argv[1]
d = open(path, "rb").read()


def u16(off):
    return struct.unpack_from("<H", d, off)[0]


def u32(off):
    return struct.unpack_from("<I", d, off)[0]


def u64(off):
    return struct.unpack_from("<Q", d, off)[0]


def check(cond, msg):
    if not cond:
        raise SystemExit("PE check failed: " + msg)


check(d[:2] == b"MZ", "DOS signature")
pe = u32(0x3C)
check(d[pe:pe + 4] == b"PE\0\0", "PE signature")
check(u16(pe + 4) == 0x8664, "x86-64 machine")
check(u16(pe + 6) == 2, "two sections")
check(u16(pe + 20) == 0xF0, "PE32+ optional header size")
opt = pe + 24
check(u16(opt) == 0x20B, "PE32+ magic")
check(u32(opt + 16) == 0x1000, "entry RVA")
check(u64(opt + 24) == 0x400000, "image base")
check(u32(opt + 32) == 0x1000, "section alignment")
check(u32(opt + 36) == 0x200, "file alignment")
check(u32(opt + 0x78) == 0x2080 and u32(opt + 0x7C) == 40, "import directory")
check(u16(opt + 0x46) == 0x8120, "no DYNAMIC_BASE (absolute IAT addresses need fixed base)")

secs = []
for i in range(2):
    b = opt + 0xF0 + i * 40
    secs.append({
        "name": d[b:b + 8],
        "vs": u32(b + 8),
        "va": u32(b + 12),
        "raw": u32(b + 16),
        "ptr": u32(b + 20),
        "ch": u32(b + 36),
    })
check(secs[0]["name"] == b".text\0\0\0", ".text name")
check(secs[1]["name"] == b".rdata\0\0", ".rdata name")
check(secs[0]["va"] == 0x1000 and secs[0]["ptr"] == 0x200, ".text mapping")
check(secs[1]["va"] == 0x2000 and secs[1]["ptr"] == 0x600, ".rdata mapping")
check(secs[0]["ch"] == 0x60000020 and secs[1]["ch"] == 0x40000040, "section flags")

data = 0x600
check(u64(data) == 0x2040, "GetStdHandle IAT hint")
check(u64(data + 8) == 0x2050, "WriteFile IAT hint")
check(u64(data + 16) == 0x205C, "ExitProcess IAT hint")
check(u64(data + 32) == 0x2040 and u64(data + 48) == 0x205C, "lookup table")
check(d[data + 66:data + 78] == b"GetStdHandle", "GetStdHandle name")
check(d[data + 82:data + 91] == b"WriteFile", "WriteFile name")
check(d[data + 94:data + 105] == b"ExitProcess", "ExitProcess name")
check(d[data + 192:data + 204] == b"KERNEL32.DLL", "DLL name")
check(u32(data + 128) == 0x2020 and u32(data + 144) == 0x20C0 and u32(data + 148) == 0x2000, "import descriptor")

code = d[0x200:0x200 + secs[0]["vs"]]
check(b"\xff\x14\x25\x00\x20\x40\x00" in code, "GetStdHandle IAT call")
check(b"\xff\x14\x25\x08\x20\x40\x00" in code, "WriteFile IAT call")
check(b"\xff\x14\x25\x10\x20\x40\x00" in code, "ExitProcess IAT call")
heap = u64(data + 512)
check(0x402200 <= heap < 0x403000, "heap pointer inside .rdata")

print("PE32+ structure OK:", path, "bytes:", len(d))
