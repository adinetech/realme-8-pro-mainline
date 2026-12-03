#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/toolchains/clang-r383902/bin:/opt/toolchains/aarch64-linux-android-4.9/bin:$PATH"
cd /src/kernel

echo "=== Starting kernel build (Image.gz) with ld.lld ==="
make -j"$(nproc)" O=/src/out \
  ARCH=arm64 \
  CC=clang \
  LD=ld.lld \
  AR=llvm-ar \
  NM=llvm-nm \
  OBJCOPY=llvm-objcopy \
  OBJDUMP=llvm-objdump \
  STRIP=llvm-strip \
  CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-android- \
  Image.gz

mkdir -p /work/out
cp /src/out/arch/arm64/boot/Image.gz /work/out/Image.gz
ls -lh /work/out/Image.gz

echo "=== Repacking test-boot.img ==="
python3 /work/build/repack_bootimg.py /work/backups/boot.img /work/out/Image.gz /work/out/test-boot.img
ls -lh /work/out/test-boot.img
