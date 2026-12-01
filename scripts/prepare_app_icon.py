#!/usr/bin/env python3
"""
Clean the uploaded Notch Quran logo, remove the bottom-right Gemini watermark,
center and sharpen the rounded-squircle emblem, and generate Resources/AppIcon.png
and Resources/AppIcon.icns.
"""

import argparse
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


DEFAULT_SOURCE = (
    "/Users/hamdanfareed/.gemini/antigravity/brain/"
    "e59f9567-6779-435d-b33e-84297895fc35/.user_uploaded/"
    "media_1796121125249_c55a1df2.jpg"
)


def clean_logo(source_path: Path, out_png: Path, out_icns: Path) -> None:
    img = Image.open(source_path).convert("RGB")
    arr = np.array(img, dtype=np.uint8)
    h, w, _ = arr.shape

    # 1. Remove the bottom-right Gemini sparkle watermark by mirroring the
    #    symmetrical bottom-left region onto the bottom-right watermark patch.
    #    The watermark lies inside x in [800..960], y in [780..970].
    patch_y0, patch_y1 = 760, h
    patch_x0, patch_x1 = 760, w
    bl_patch = arr[patch_y0:patch_y1, 0 : (w - patch_x0)]
    arr[patch_y0:patch_y1, patch_x0:w] = bl_patch[:, ::-1, :]

    # 2. Clean dark JPEG compression artifacts: snap near-black background to #000000
    max_ch = arr.max(axis=2)
    arr[max_ch < 14] = [0, 0, 0]

    # 3. Mild edge-preserving smoothing to reduce JPEG ringing while keeping crisp lines
    cleaned_rgb = Image.fromarray(arr, mode="RGB").filter(ImageFilter.MedianFilter(size=3))
    arr_clean = np.array(cleaned_rgb, dtype=np.uint8)
    # Re-snap pure blacks after median filter
    arr_clean[arr_clean.max(axis=2) < 12] = [0, 0, 0]

    # 4. Tight-crop to the artwork bounding box and center cleanly inside 1024x1024
    content_mask = arr_clean.max(axis=2) > 14
    ys, xs = np.where(content_mask)
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    cropped = Image.fromarray(arr_clean[y0:y1, x0:x1], mode="RGB")

    # Fit inside 840x840 (macOS Big Sur+ icon proportion inside 1024x1024 canvas)
    target_box = 840
    cropped.thumbnail((target_box, target_box), Image.Resampling.LANCZOS)
    cw, ch = cropped.size

    # Create RGBA canvas with transparent outside and clean rounded-squircle mask
    # matching the outer contour of the artwork.
    canvas_rgb = Image.new("RGB", (1024, 1024), (0, 0, 0))
    ox = (1024 - cw) // 2
    oy = (1024 - ch) // 2
    canvas_rgb.paste(cropped, (ox, oy))

    # Build alpha mask from the outermost non-black border so corners outside
    # the rounded emblem are transparent on macOS Dock/Finder/DMG.
    c_arr = np.array(canvas_rgb, dtype=np.uint8)
    fg = (c_arr.max(axis=2) > 14).astype(np.uint8) * 255
    # Fill interior holes using flood-fill from image corners
    mask_img = Image.fromarray(fg, mode="L")
    # Flood fill black background from (0,0) on an inverted mask approach:
    from PIL import ImageDraw

    # Erode slightly then dilate or floodfill outside on a copy
    ff_arr = fg.copy()
    h_m, w_m = ff_arr.shape
    visited = np.zeros((h_m, w_m), dtype=bool)
    stack = [(0, 0), (0, w_m - 1), (h_m - 1, 0), (h_m - 1, w_m - 1)]
    while stack:
        cy, cx = stack.pop()
        if cy < 0 or cy >= h_m or cx < 0 or cx >= w_m:
            continue
        if visited[cy, cx] or ff_arr[cy, cx] != 0:
            continue
        visited[cy, cx] = True
        stack.append((cy - 1, cx))
        stack.append((cy + 1, cx))
        stack.append((cy, cx - 1))
        stack.append((cy, cx + 1))

    # Inside emblem = everything NOT visited from outside corners
    alpha_arr = np.where(visited, 0, 255).astype(np.uint8)
    alpha_img = Image.fromarray(alpha_arr, mode="L").filter(ImageFilter.GaussianBlur(radius=0.8))

    rgba = canvas_rgb.convert("RGBA")
    rgba.putalpha(alpha_img)

    out_png.parent.mkdir(parents=True, exist_ok=True)
    rgba.save(out_png, format="PNG")

    # 5. Build .icns via iconutil, falling back to Pillow's built-in ICNS encoder
    out_icns.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmpdir:
        iconset_dir = Path(tmpdir) / "AppIcon.iconset"
        iconset_dir.mkdir(parents=True, exist_ok=True)
        sizes = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024),
        ]
        for name, px in sizes:
            resized = rgba.resize((px, px), Image.Resampling.LANCZOS)
            resized.save(iconset_dir / name, format="PNG")

        result = subprocess.run(
            ["iconutil", "-c", "icns", str(iconset_dir), "-o", str(out_icns)],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            rgba.save(out_icns, format="ICNS")

    print(f"Generated {out_png} and {out_icns}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=Path(DEFAULT_SOURCE))
    parser.add_argument("--out-png", type=Path, default=Path("Resources/AppIcon.png"))
    parser.add_argument("--out-icns", type=Path, default=Path("Resources/AppIcon.icns"))
    args = parser.parse_args()
    clean_logo(args.source, args.out_png, args.out_icns)


if __name__ == "__main__":
    main()
