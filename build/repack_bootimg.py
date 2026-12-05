#!/usr/bin/env python3
"""Repack Android Boot Image v2 preserving Magisk ramdisk & stock DTB, replacing kernel and stripping cgroup_disable=pressure."""
import hashlib
import os
import struct
import sys

def align(sz: int, page: int = 4096) -> int:
    return ((sz + page - 1) // page) * page

def main():
    if len(sys.argv) not in (4, 5):
        print(f"Usage: {sys.argv[0]} <stock_boot.img> <new_Image.gz> <out_test-boot.img> [new_initramfs.cpio.gz]")
        sys.exit(1)

    stock_path, new_kernel_path, out_path = sys.argv[1:4]
    new_initramfs_path = sys.argv[4] if len(sys.argv) == 5 else None
    with open(stock_path, "rb") as f:
        orig = f.read()
    with open(new_kernel_path, "rb") as f:
        new_kernel = f.read()

    if orig[:8] != b"ANDROID!":
        raise ValueError("Invalid boot.img magic")

    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size, second_addr,
     tags_addr, page_size, header_version, os_version) = struct.unpack("<10I", orig[8:48])
    if header_version != 2:
        raise ValueError(f"Expected boot header_version 2, got {header_version}")

    recovery_dtbo_size, recovery_dtbo_offset, header_size, dtb_size, dtb_addr = struct.unpack("<IQIIQ", orig[1632:1660])
    k_off = page_size
    r_off = k_off + align(kernel_size, page_size)
    s_off = r_off + align(ramdisk_size, page_size)
    rd_off = s_off + align(second_size, page_size)
    d_off = rd_off + align(recovery_dtbo_size, page_size)

    ramdisk = orig[r_off : r_off + ramdisk_size]
    if new_initramfs_path:
        with open(new_initramfs_path, "rb") as f:
            ramdisk = f.read()
    second = orig[s_off : s_off + second_size] if second_size else b""
    rec_dtbo = orig[rd_off : rd_off + recovery_dtbo_size] if recovery_dtbo_size else b""
    dtb = orig[d_off : d_off + dtb_size] if dtb_size else b""

    # Parse cmdline (512 bytes @ 64), id (32 bytes @ 576), extra_cmdline (1024 bytes @ 608)
    old_cmd = orig[64:576].split(b"\x00", 1)[0].decode("ascii")
    old_extra = orig[608:1632].split(b"\x00", 1)[0].decode("ascii")
    full_cmd = " ".join(tok for tok in (old_cmd + " " + old_extra).split() if tok != "cgroup_disable=pressure")
    cmd_bytes = full_cmd.encode("ascii")
    if len(cmd_bytes) <= 511:
        new_cmd = cmd_bytes.ljust(512, b"\x00")
        new_extra = b"\x00" * 1024
    else:
        new_cmd = cmd_bytes[:511].ljust(512, b"\x00")
        new_extra = cmd_bytes[511:].ljust(1024, b"\x00")

    # Compute Android v2 boot image ID (SHA1 of kernel, ramdisk, second, recovery_dtbo, dtb + sizes)
    h = hashlib.sha1()
    h.update(new_kernel); h.update(struct.pack("<I", len(new_kernel)))
    h.update(ramdisk); h.update(struct.pack("<I", len(ramdisk)))
    h.update(second); h.update(struct.pack("<I", len(second)))
    if recovery_dtbo_size:
        h.update(rec_dtbo); h.update(struct.pack("<I", len(rec_dtbo)))
    h.update(dtb); h.update(struct.pack("<I", len(dtb)))
    id_bytes = h.digest().ljust(32, b"\x00")

    hdr = bytearray(page_size)
    hdr[0:8] = b"ANDROID!"
    hdr[8:48] = struct.pack(
        "<10I",
        len(new_kernel), kernel_addr,
        len(ramdisk), ramdisk_addr,
        len(second), second_addr,
        tags_addr, page_size, header_version, os_version,
    )
    hdr[48:64] = orig[48:64]  # product name
    hdr[64:576] = new_cmd
    hdr[576:608] = id_bytes
    hdr[608:1632] = new_extra
    hdr[1632:1660] = struct.pack("<IQIIQ", recovery_dtbo_size, recovery_dtbo_offset, header_size, dtb_size, dtb_addr)

    def pad(b: bytes) -> bytes:
        rem = len(b) % page_size
        return b if rem == 0 else b + b"\x00" * (page_size - rem)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(hdr)
        f.write(pad(new_kernel))
        f.write(pad(ramdisk))
        if second_size:
            f.write(pad(second))
        if recovery_dtbo_size:
            f.write(pad(rec_dtbo))
        if dtb_size:
            f.write(pad(dtb))

    print(f"Repacked {out_path}: total={os.path.getsize(out_path)} bytes")
    print(f"  new kernel_size={len(new_kernel)} (was {kernel_size}), ramdisk={len(ramdisk)} (was {ramdisk_size}), dtb={len(dtb)}")
    print(f"  new cmdline: {full_cmd}")

if __name__ == "__main__":
    main()
