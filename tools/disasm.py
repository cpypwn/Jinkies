#!/usr/bin/env python3
# AArch64 raw-binary disassembler helper (reads user's console dumps as DATA).
# usage: disasm.py <bin> <start_off_hex> [num_insns]
import sys
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM

path = sys.argv[1]
off = int(sys.argv[2], 0)
n = int(sys.argv[3], 0) if len(sys.argv) > 3 else 20
with open(path, 'rb') as f:
    data = f.read()
code = data[off:off + n * 4]
md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
md.detail = False
for ins in md.disasm(code, off):
    print(f"0x{ins.address:06x}: {ins.mnemonic:<8}{ins.op_str}")
