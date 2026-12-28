#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Minimal Android Boot Image v2 packer with Realme 8 Pro (RMX3081) defaults."""

import argparse
import hashlib
import struct
from pathlib import Path

BOOT_MAGIC = b"ANDROID!"
HEADER_VERSION = 2
HEADER_SIZE_V2 = 1660


def pad_page(data: bytes, page_size: int) -> bytes:
    rem = len(data) % page_size
    return data if rem == 0 else data + b"\x00" * (page_size - rem)


def pack_bootimg_v2(
    kernel: bytes,
    ramdisk: bytes,
    dtb: bytes,
    *,
    page_size: int = 4096,
    kernel_addr: int = 0x00008000,
    ramdisk_addr: int = 0x01000000,
    second_addr: int = 0x00000000,
    tags_addr: int = 0x00000100,
    dtb_addr: int = 0x01F00000,
    os_version: int = 0x18000184,
    board: str = "",
    cmdline: str = "",
) -> bytes:
    board_b = board.encode("ascii")[:16].ljust(16, b"\x00")
    cmd_full = cmdline.encode("ascii")
    if len(cmd_full) > 512 + 1024:
        raise ValueError("cmdline exceeds 1536 bytes")
    cmd_b = cmd_full[:512].ljust(512, b"\x00")
    extra_cmd_b = cmd_full[512:].ljust(1024, b"\x00")

    sha = hashlib.sha1()
    for blob in (kernel, ramdisk, b"", b"", dtb):
        sha.update(blob)
        sha.update(struct.pack("<I", len(blob)))
    img_id = sha.digest().ljust(32, b"\x00")

    header = struct.pack(
        "<8s10I16s512s32s1024sIQIIQ",
        BOOT_MAGIC,
        len(kernel),
        kernel_addr,
        len(ramdisk),
        ramdisk_addr,
        0,
        second_addr,
        tags_addr,
        page_size,
        HEADER_VERSION,
        os_version,
        board_b,
        cmd_b,
        img_id,
        extra_cmd_b,
        0,  # recovery_dtbo_size
        0,  # recovery_dtbo_offset
        HEADER_SIZE_V2,
        len(dtb),
        dtb_addr,
    )
    assert len(header) == HEADER_SIZE_V2

    parts = [
        pad_page(header, page_size),
        pad_page(kernel, page_size),
        pad_page(ramdisk, page_size),
    ]
    if dtb:
        parts.append(pad_page(dtb, page_size))
    return b"".join(parts)


def parse_int(val: str) -> int:
    return int(val, 0)


def main() -> None:
    p = argparse.ArgumentParser(
        description="Pack an Android Boot Image v2 for Realme 8 Pro (RMX3081)."
    )
    p.add_argument("--kernel", required=True, type=Path)
    p.add_argument("--ramdisk", required=True, type=Path)
    p.add_argument("--dtb", required=True, type=Path)
    p.add_argument("-o", "--output", required=True, type=Path)
    p.add_argument("--pagesize", default=4096, type=parse_int)
    p.add_argument("--kernel-addr", default=0x00008000, type=parse_int)
    p.add_argument("--ramdisk-addr", default=0x01000000, type=parse_int)
    p.add_argument("--tags-addr", default=0x00000100, type=parse_int)
    p.add_argument("--dtb-addr", default=0x01F00000, type=parse_int)
    p.add_argument("--os-version", default=0x18000184, type=parse_int)
    p.add_argument("--board", default="")
    p.add_argument("--cmdline", default="console=tty0 fbcon=font:TER16x32")
    args = p.parse_args()

    img = pack_bootimg_v2(
        kernel=args.kernel.read_bytes(),
        ramdisk=args.ramdisk.read_bytes(),
        dtb=args.dtb.read_bytes(),
        page_size=args.pagesize,
        kernel_addr=args.kernel_addr,
        ramdisk_addr=args.ramdisk_addr,
        tags_addr=args.tags_addr,
        dtb_addr=args.dtb_addr,
        os_version=args.os_version,
        board=args.board,
        cmdline=args.cmdline,
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(img)
    print(f"Wrote {args.output} ({len(img):,} bytes, header v{HEADER_VERSION})")


if __name__ == "__main__":
    main()
