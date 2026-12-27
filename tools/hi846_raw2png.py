#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Convert an RMX3081 HI846 packed 10-bit pGAA frame to a viewable PNG.

The converter auto-detects the two VFE0 RDI0 capture formats:
  * 1632x1224 (2MP), 2048-byte lines, 2,506,752 bytes per frame
  * 3264x2448 (8MP), 4080-byte native lines, 9,987,840 bytes per frame
    (a 4096-byte-line 10,027,008-byte variant is also accepted)

Both use MIPI CSI-2 10-bit packed SGBRG (pGAA). The ISP path applies
black-level correction, radial lens-shading compensation, white balance,
a 3x3 sRGB color-correction matrix, soft highlight rolloff and sRGB gamma.
Requires numpy and Pillow.
"""

import argparse

import numpy as np
from PIL import Image, ImageFilter

MODES = {
    2506752: (1632, 1224, 2048),
    9987840: (3264, 2448, 4080),
    10027008: (3264, 2448, 4096),
}

DAYLIGHT_GAINS = (1.75, 1.0, 1.45)
CCM_SRGB = np.array([
    [1.55, -0.35, -0.20],
    [-0.15, 1.35, -0.20],
    [-0.05, -0.45, 1.50],
], dtype=np.float32)


def detect_mode(size):
    if size not in MODES:
        supported = ", ".join(str(s) for s in sorted(MODES))
        raise ValueError(
            f"unsupported frame size {size} bytes (expected one of {supported})"
        )
    return MODES[size]


def unpack_pgaa(path):
    """Unpack MIPI CSI-2 10-bit packed SGBRG into a 16-bit Bayer plane."""
    data = np.fromfile(path, dtype=np.uint8)
    width, height, stride = detect_mode(data.size)
    active = width * 10 // 8
    rows = data.reshape(height, stride)[:, :active].reshape(height, -1, 5)
    bayer = np.empty((height, width), dtype=np.uint16)
    bayer[:, 0::4] = (rows[:, :, 0].astype(np.uint16) << 2) | (rows[:, :, 4] & 0x03)
    bayer[:, 1::4] = (rows[:, :, 1].astype(np.uint16) << 2) | ((rows[:, :, 4] >> 2) & 0x03)
    bayer[:, 2::4] = (rows[:, :, 2].astype(np.uint16) << 2) | ((rows[:, :, 4] >> 4) & 0x03)
    bayer[:, 3::4] = (rows[:, :, 3].astype(np.uint16) << 2) | ((rows[:, :, 4] >> 6) & 0x03)
    return bayer


def _interpolate_channel(bayer, mask):
    """Fill unknown samples from the average of valid 3x3 neighbours."""
    plane = np.zeros(bayer.shape, dtype=np.float32)
    plane[mask] = bayer[mask]
    padded = np.pad(plane, 1, mode="edge")
    padded_mask = np.pad(mask.astype(np.float32), 1, mode="constant")
    sums = np.zeros(bayer.shape, dtype=np.float32)
    counts = np.zeros(bayer.shape, dtype=np.float32)
    for dy in range(3):
        for dx in range(3):
            sums += padded[dy:dy + bayer.shape[0], dx:dx + bayer.shape[1]]
            counts += padded_mask[dy:dy + bayer.shape[0], dx:dx + bayer.shape[1]]
    return np.where(mask, plane, sums / np.maximum(counts, 1.0))


def bilinear_demosaic(bayer):
    """Bilinear SGBRG10 debayer to float RGB in [0, 1] (no cv2 dependency)."""
    height, width = bayer.shape
    rgb = np.empty((height, width, 3), dtype=np.float32)

    # V4L2 SGBRG: row 0 is G B G B..., row 1 is R G R G....
    masks = [
        (1, 0, 0),
        (0, 1, 2),
        (0, 0, 1),
        (1, 1, 1),
    ]
    for row_parity, col_parity, channel in masks:
        mask = np.zeros((height, width), dtype=bool)
        mask[row_parity::2, col_parity::2] = True
        rgb[..., channel] = _interpolate_channel(bayer, mask)

    return np.clip(rgb, 0.0, 1.0)


def apply_lens_shading(rgb, strength):
    """Compensate radial falloff with a corner-normalized quadratic gain."""
    if strength <= 0:
        return rgb
    height, width = rgb.shape[:2]
    y = (np.arange(height, dtype=np.float32) - (height - 1) / 2.0) / ((height - 1) / 2.0)
    x = (np.arange(width, dtype=np.float32) - (width - 1) / 2.0) / ((width - 1) / 2.0)
    r2 = (x[None, :] * x[None, :] + y[:, None] * y[:, None]) / 2.0
    gain = 1.0 + strength * r2
    rgb *= gain[..., None]
    return rgb


def white_balance(rgb, mode):
    """Apply gray-world, fixed daylight, or no white balance."""
    if mode == "none":
        return rgb, (1.0, 1.0, 1.0)
    if mode == "daylight":
        gains = np.array(DAYLIGHT_GAINS, dtype=np.float32)
    else:
        valid = rgb.max(axis=2) < 0.95
        if not np.any(valid):
            return rgb, (1.0, 1.0, 1.0)
        means = np.array([rgb[..., c][valid].mean() for c in range(3)])
        target = float(means.mean())
        gains = np.clip(target / np.maximum(means, 1e-6), 0.5, 4.0).astype(np.float32)
    rgb *= gains
    return np.clip(rgb, 0.0, 1.0), tuple(float(g) for g in gains)


def apply_ccm(rgb):
    """Apply a row-normalized 3x3 linear sRGB color-correction matrix."""
    return np.clip(rgb @ CCM_SRGB.T, 0.0, 1.0)


def highlight_rolloff(rgb, knee=0.8):
    """Softly compress highlights above knee while preserving 1.0 white."""
    knee = float(knee)
    x = np.clip(rgb, 0.0, 1.0)
    compressed = knee + (1.0 - knee) * (
        1.0 - np.exp(-(x - knee) / (1.0 - knee))
    )
    d = knee + (1.0 - knee) * (1.0 - np.exp(-1.0))
    mapped = knee + (compressed - knee) * (1.0 - knee) / (d - knee)
    return np.where(x > knee, mapped, x)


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
    parser.add_argument("--black-level", type=int, default=64,
                        help="10-bit optical black level to subtract (default: 64)")
    parser.add_argument("--lens-shading", type=float, default=0.35,
                        help="radial corner gain compensation strength (default: 0.35)")
    parser.add_argument("--wb", choices=("gray", "daylight", "none"), default="gray",
                        help="white-balance mode (default: gray)")
    parser.add_argument("--no-white-balance", action="store_true",
                        help="alias for --wb none")
    parser.add_argument("--no-ccm", action="store_true",
                        help="skip the 3x3 sRGB color-correction matrix")
    parser.add_argument("--no-highlight-rolloff", action="store_true",
                        help="skip soft highlight compression")
    parser.add_argument("--no-sharpen", action="store_true",
                        help="skip the final unsharp mask")
    args = parser.parse_args()

    bayer = unpack_pgaa(args.input)
    describe("RAW10", bayer)

    black_level = max(0, min(args.black_level, 1022))
    linear = np.clip(
        (bayer.astype(np.float32) - black_level) / (1023.0 - black_level),
        0.0,
        1.0,
    )
    del bayer

    rgb = bilinear_demosaic(linear)
    del linear
    rgb = apply_lens_shading(rgb, args.lens_shading)
    wb_mode = "none" if args.no_white_balance else args.wb
    rgb, gains = white_balance(rgb, wb_mode)
    if not args.no_ccm:
        rgb = apply_ccm(rgb)
    if not args.no_highlight_rolloff:
        rgb = highlight_rolloff(rgb)
    encoded = np.clip(srgb_gamma(rgb), 0.0, 1.0)
    pixels = (encoded * 255.0 + 0.5).astype(np.uint8)

    image = Image.fromarray(pixels, "RGB")
    if not args.no_sharpen:
        image = image.filter(ImageFilter.UnsharpMask(radius=1.2, percent=80, threshold=3))
    image.save(args.output)
    pixels = np.asarray(image)

    print(f"White-balance gains (R,G,B): {gains[0]:.3f}, {gains[1]:.3f}, {gains[2]:.3f}")
    print(f"PNG: {args.output}")
    print(f"Dimensions: {pixels.shape[1]} x {pixels.shape[0]} (width x height), RGB")
    describe("PNG", pixels)
    for index, channel in enumerate("RGB"):
        print(f"  {channel} mean={float(pixels[..., index].mean()):.2f} "
              f"max={int(pixels[..., index].max())}")


if __name__ == "__main__":
    main()
