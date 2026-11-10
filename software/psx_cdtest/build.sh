#!/bin/sh
# Assemble cdtest.s into a PS-X EXE (WSL / Linux, needs clang and llvm-objcopy).
set -e
cd "$(dirname "$0")"
llvm-mc -triple=mipsel-unknown-none -mcpu=mips1 -filetype=obj -o cdtest.o cdtest.s
llvm-objcopy -O binary --only-section=.text cdtest.o cdtest.text
python3 - <<'EOF'
import struct
code = open("cdtest.text", "rb").read()
code += b"\0" * (-len(code) % 0x800)
hdr = bytearray(0x800)
hdr[0:8] = b"PS-X EXE"
struct.pack_into("<IIII", hdr, 0x10, 0x80010000, 0, 0x80010000, len(code))
struct.pack_into("<II", hdr, 0x30, 0x801FFF00, 0)
hdr[0x4C:0x4C + 32] = b"Sony Computer Entertainment Inc."[:32]
open("cdtest.exe", "wb").write(bytes(hdr) + code)
print(f"cdtest.exe: {len(code)} bytes of code")
EOF
rm -f cdtest.o cdtest.text
