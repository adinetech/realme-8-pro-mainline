#!/usr/bin/env python3
"""Convert an RMX3081 HI846 packed 10-bit pGAA frame to a viewable PNG.

The capture is 1632x1224 SGBRG10 in 2048-byte lines (2040 active bytes plus
8 bytes of padding), as delivered by VFE0 RDI0. Requires numpy and Pillow.
"""

import argparse

import numpy as np
from PIL import Image

WIDTH = 1632
HEIGHT = 1224
STRIDE = 2048
ACTIVE_BYTES = WIDTH * 10 // 8  # 2040
FRAME_BYTES = STRIDE * HEIGHT   # 2506752


def unpack_pgaa(path):
    """Unpack MIPI CSI-2 10-bit packed SGBRG into a 16-bit Bayer plane."""
    data = np.fromfile(path, dtype=np.uint8)
    if data.size != FRAME_BYTES:
        raise ValueError(
            f"{path}: expected {FRAME_BYTES} bytes, got {data.size}"
        )
    rows = data.reshape(HEIGHT, STRIDE)[:, :ACTIVE_BYTES].reshape(HEIGHT, -1, 5)
    bayer = np.empty((HEIGHT, WIDTH), dtype=np.uint16)
    bayer[:, 0::4] = (rows[:, :, 0].astype(np.uint16) << 2) | (rows[:, :, 4] & 0x03)
    bayer[:, 1::4] = (rows[:, :, 1].astype(np.uint16) << 2) | ((rows[:, :, 4] >> 2) & 0x03)
    bayer[:, 2::4] = (rows[:, :, 2].astype(np.uint16) << 2) | ((rows[:, :, 4] >> 4) & 0x03)
    bayer[:, 3::4] = (rows[:, :, 3].astype(np.uint16) << 2) | ((rows[:, :, 4] >> 6) & 0x03)
    return bayer


def bilinear_demosaic(bayer):
    """Bilinear SGBRG10 debayer to float RGB in [0, 1] (no cv2 dependency)."""
    bayer = bayer.astype(np.float32)
    masks = np.zeros((HEIGHT, WIDTH, 3), dtype=np.float32)
    rgb = np.zeros((HEIGHT, WIDTH, 3), dtype=np.float32)

    # V4L2 SGBRG: row 0 is G B G B..., row 1 is R G R G....
    masks[0::2, 1::2, 2] = 1.0  # blue
    masks[1::2, 0::2, 0] = 1.0  # red
    masks[0::2, 0::2, 1] = 1.0  # green on blue rows
    masks[1::2, 1::2, 1] = 1.0  # green on red rows

    rgb[..., 0] = bayer * masks[..., 0]
    rgb[..., 1] = bayer * masks[..., 1]
    rgb[..., 2] = bayer * masks[..., 2]

    for channel in range(3):
        plane = rgb[..., channel]
        mask = masks[..., channel]
        padded = np.pad(plane, 1, mode="edge")
        padded_mask = np.pad(mask, 1, mode="constant")
        sums = np.zeros_like(plane)
        counts = np.zeros_like(plane)
        for dy in range(3):
            for dx in range(3):
                sums += padded[dy:dy + HEIGHT, dx:dx + WIDTH]
                counts += padded_mask[dy:dy + HEIGHT, dx:dx + WIDTH]
        rgb[..., channel] = np.where(mask > 0, plane, sums / np.maximum(counts, 1.0))

    return np.clip(rgb, 0.0, 1.0)


def white_balance(rgb):
    """Gray-world white balance, ignoring near-saturated pixels for the estimate."""
    valid = rgb.max(axis=2) < 0.95
    if not np.any(valid):
        return rgb, (1.0, 1.0, 1.0)
    means = np.array([rgb[..., c][valid].mean() for c in range(3)])
    target = float(means.mean())
    gains = np.clip(target / np.maximum(means, 1e-6), 0.5, 4.0)
    return np.clip(rgb * gains, 0.0, 1.0), tuple(float(g) for g in gains)


def srgb_gamma(rgb):
    """Linear light to sRGB transfer curve (gamma approximately 1/2.2)."""
    return np.where(
        rgb <= 0.0031308,
        12.92 * rgb,
        1.055 * np.power(np.maximum(rgb, 0.0), 1.0 / 2.4) - 0.055,
    )


def describe(name, values):
    flat = values.reshape(-1)
    nonzero = flat[flat > 0]
    nz_min = int(nonzero.min()) if nonzero.size else 0
    nz_max = int(nonzero.max()) if nonzero.size else 0
    print(f"{name}: min={int(flat.min())} max={int(flat.max())} "
          f"mean={float(flat.mean()):.2f} non-zero={nonzero.size}/{flat.size} "
          f"({100.0 * nonzero.size / flat.size:.2f}%) "
          f"non-zero-range={nz_min}..{nz_max} (span {nz_max - nz_min})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", nargs="?", default="/tmp/rmx3081_hi846.raw")
    parser.add_argument("output", nargs="?", default="/tmp/rmx3081_hi846.png")
    parser.add_argument("--black-level", type=int, default=0,
                        help="10-bit optical black level to subtract (default: 0)")
    parser.add_argument("--no-white-balance", action="store_true",
                        help="skip gray-world white balance")
    args = parser.parse_args()

    bayer = unpack_pgaa(args.input)
    describe("RAW10", bayer)

    linear = np.clip(
        (bayer.astype(np.float32) - args.black_level) / (1023.0 - args.black_level),
        0.0,
        1.0,
    )
    rgb = bilinear_demosaic(linear)
    if args.no_white_balance:
        gains = (1.0, 1.0, 1.0)
    else:
        rgb, gains = white_balance(rgb)
    encoded = np.clip(srgb_gamma(rgb), 0.0, 1.0)
    pixels = (encoded * 255.0 + 0.5).astype(np.uint8)

    Image.fromarray(pixels, "RGB").save(args.output)
    print(f"White-balance gains (R,G,B): {gains[0]:.3f}, {gains[1]:.3f}, {gains[2]:.3f}")
    print(f"PNG: {args.output}")
    print(f"Dimensions: {pixels.shape[1]} x {pixels.shape[0]} (width x height), RGB")
    describe("PNG", pixels)
    for index, channel in enumerate("RGB"):
        print(f"  {channel} mean={float(pixels[..., index].mean()):.2f} "
              f"max={int(pixels[..., index].max())}")


if __name__ == "__main__":
    main()
