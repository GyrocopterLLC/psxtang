#!/bin/sh
# Build the MiSTer reference and the host build of cd_image.c, then compare them (run in WSL / Linux).
set -e
cd "$(dirname "$0")"
mkdir -p build
g++ -O1 -w -o build/mister_ref mister_ref.cpp
gcc -O1 -Wall -Wextra -Wno-unused-parameter -Ishim -I../psxtang-firmware/cd -o build/ours ours_main.c ../psxtang-firmware/cd/cd_image.c
MISTER_REF=build/mister_ref OURS=build/ours python3 run_compare.py
