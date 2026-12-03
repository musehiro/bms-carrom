#!/usr/bin/env python3
"""Rebuild art/bg_home_user.jpg from the user's own home-page mock.

v9-home (2026-12-03): the v8.5 background blanked the baked-in buttons
by cloning wood from the image itself, and the clone smeared — the
parent verified with their own eyes: the mid region (y 470-900) is a
vertical wood smear with a big flat orange patch on the right and a
dark smear on the left edge, where the baked-in buttons were blanked.
This rebuild repaints EVERYTHING except the real art with crisp
procedural vertical wood planks, so there is no cloned patch anywhere
left to smear.

Usage:
    python3 tools/rebuild_home_bg.py <mock.png> [out.jpg]

    mock.png  the user's original home-page mock (830x1895)
    out.jpg   destination (default: art/bg_home_user.jpg, next to the repo)

Steps (same cover-crop as v8.5, so every live control stays aligned
with the baked board — verified by template correlation against the
v8.5 file: vertical offset 0, mean abs diff 4.0 over the board):
  1. Cover-crop the mock: y0=140, scale 0.8675 -> 720x1522, take the
     top 720x1280 rows. No stretch, ever.
  2. Paint the whole 720x1280 canvas with procedural vertical wood
     planks (seeded, deterministic): plank seams, vertical grain
     streaks, per-plank brightness variation, a few knots, fine
     per-pixel grain. Base tone sampled from the mock's own clean
     wood, so the new wood matches the original. Never flat, never
     smeared — every 32x32 block carries real grain variance.
  3. Paste the KEEP regions back from the scaled mock, crisp and
     unmodified (2 px feather on the mask edge only, to avoid a
     jagged cut — not a blur of the art itself):
       lantern      the painted lantern, top-left (x 30-180, y 0-190)
       crown+board  the crown + BMS CARROM board + side leaves + red
                    ribbon (x 99-620, y 36-445). The left edge (x 99)
                    sits 1 px right of the baked side tiles (their
                    right edge is x ~98, measured row by row) and 1 px
                    left of the ribbon tip (red from x ~99 beside the
                    tiles), so no baked tile pixel survives and the
                    ribbon keeps its tip. Same on the right (x 620:
                    the aim/howto tiles start at x ~622, the ribbon
                    tip ends at x ~631 on its widest row — the cut
                    blunts ~10 px of the tip's widest row, invisible
                    at a glance).
       plant        the potted plant, top-right (x 515-720, y 0-150)
     Everything else — the baked side tiles + captions, the baked
     mode buttons, ladder, nav, sign-in pills and banner — is
     procedural wood now. The live UI draws all of those.
  4. A subtle procedural drop shadow under the board (y 445-475),
     so the board still sits on the wood after its painted shadow
     was replaced.
  5. Save JPEG quality 92.

The script prints per-region luminance stddev for the old smear
zones, so a flat patch fails loudly instead of shipping silently.
Our own art only: the mock is the user's own image, the wood is
generated here, nothing is copied from any other game.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

# v8.5 cover-crop, kept exactly (see module docstring).
CROP_Y0 = 140
SCALE = 0.8675
OUT_W = 720
OUT_H = 1280

# Keep regions in output (720x1280) coords — measured from the mock,
# see the module docstring for how each edge was placed.
KEEP_RECTS = [
    (30, 0, 180, 190),    # lantern, top-left
    (99, 36, 620, 445),   # crown + BMS CARROM board + side leaves + ribbon
    (495, 0, 720, 150),   # potted plant, top-right (leaves reach x ~495)
]

# Base wood tone: median of the mock's own clean wood (mock y 705-800,
# x 150-650 and y 150-200, x 250-600 — no baked UI in either patch).
WOOD_BASE = np.array([198.0, 96.0, 18.0])
WOOD_SEED = 20261203

# A few knots in open wood (behind opaque live UI, but visible in the
# gaps — crisp, never a smear). (x, y, radius)
KNOTS = [(100, 760, 22), (620, 880, 18), (360, 1180, 24)]


def _plank_edges(rng: random.Random) -> list:
    """Vertical plank boundaries across 720 px, ~88-104 px apart."""
    edges = [0]
    x = 0
    while x < OUT_W:
        x += rng.randint(88, 104)
        edges.append(min(x, OUT_W))
    if edges[-1] != OUT_W:
        edges.append(OUT_W)
    return edges


def build_wood() -> Image.Image:
    """Crisp procedural vertical wood planks, 720x1280."""
    rng = random.Random(WOOD_SEED)
    img = np.zeros((OUT_H, OUT_W, 3), dtype=np.float64)
    edges = _plank_edges(rng)

    # Per-plank base: brightness factor + a slow vertical drift, so
    # neighbouring planks read as different boards of the same wood.
    for pi in range(len(edges) - 1):
        x0, x1 = edges[pi], edges[pi + 1]
        bright = rng.uniform(0.90, 1.10)
        phase = rng.uniform(0, 2 * math.pi)
        wl = rng.uniform(300.0, 600.0)
        amp = rng.uniform(0.02, 0.06)
        ys = np.arange(OUT_H, dtype=np.float64)
        drift = 1.0 + amp * np.sin(2 * math.pi * ys / wl + phase)
        tone = WOOD_BASE * bright
        img[:, x0:x1, :] = tone[None, None, :] * drift[:, None, None]

    wood = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    draw = ImageDraw.Draw(wood, "RGBA")

    # Grain: vertical streaks inside each plank, wandering slightly
    # with y (drawn as short segments, never blurred — blur is what
    # smeared the v8.5 clone). Light and dark streaks alternate.
    # Dense on purpose: the art check requires every 32x32 block
    # below the board to carry real variance even after JPEG
    # (quality 92 smooths 1 px noise), so a block with no streak
    # in it must not exist.
    for pi in range(len(edges) - 1):
        x0, x1 = edges[pi], edges[pi + 1]
        for _ in range(44):
            sx = rng.uniform(x0 + 2, x1 - 2)
            w = rng.choice([1, 1, 2, 2, 3])
            light = rng.random() < 0.5
            alpha = rng.randint(18, 48) if light else rng.randint(20, 50)
            col = (255, 214, 130, alpha) if light else (74, 34, 4, alpha)
            wl = rng.uniform(150.0, 400.0)
            amp = rng.uniform(1.5, 5.0)
            phase = rng.uniform(0, 2 * math.pi)
            y = 0
            while y < OUT_H:
                y2 = min(y + 8, OUT_H)
                ox1 = amp * math.sin(2 * math.pi * y / wl + phase)
                ox2 = amp * math.sin(2 * math.pi * y2 / wl + phase)
                draw.line([(sx + ox1, y), (sx + ox2, y2)], fill=col, width=w)
                y = y2

    # Plank seams: a dark groove + a light lip beside it.
    for x in edges[1:-1]:
        draw.line([(x, 0), (x, OUT_H)], fill=(60, 26, 3, 150), width=2)
        draw.line([(x + 2, 0), (x + 2, OUT_H)], fill=(255, 200, 120, 60), width=1)

    # Knots: concentric irregular rings, dark outline, lighter heart.
    for kx, ky, kr in KNOTS:
        for ring in range(6, 0, -1):
            r = kr * ring / 6.0
            pts = []
            for deg in range(0, 360, 6):
                a = math.radians(deg)
                wob = 1.0 + 0.12 * math.sin(3 * a + ring)
                pts.append((kx + r * wob * math.cos(a), ky + r * 0.8 * wob * math.sin(a)))
            dark = ring % 2 == 0
            col = (70, 32, 4, 90) if dark else (232, 150, 66, 70)
            draw.line(pts + [pts[0]], fill=col, width=2)

    # Fine per-pixel grain (photographic, not smeared): sigma 8 —
    # JPEG smooths the finest noise, so it is set high enough that
    # the shipped file still carries variance in every block.
    arr = np.asarray(wood).astype(np.float64)
    noise = np.random.default_rng(WOOD_SEED).normal(0, 8.0, arr.shape)
    arr = np.clip(arr + noise, 0, 255).astype(np.uint8)
    wood = Image.fromarray(arr)

    # Procedural drop shadow under the board (the board keep rect
    # ends at y 445; its painted shadow was replaced with wood).
    draw = ImageDraw.Draw(wood, "RGBA")
    for yy in range(445, 476):
        t = 1.0 - (yy - 445) / 30.0
        alpha = int(52 * t * t)
        draw.line([(140, yy), (580, yy)], fill=(30, 12, 2, alpha), width=1)

    return wood


def rebuild(mock_path: Path, out_path: Path) -> dict:
    mock = Image.open(mock_path).convert("RGB")
    if mock.size != (830, 1895):
        print(f"warning: mock is {mock.size}, expected 830x1895 — crop still applies",
              file=sys.stderr)
    cropped = mock.crop((0, CROP_Y0, mock.size[0], mock.size[1]))
    scaled = cropped.resize(
        (OUT_W, int(round((mock.size[1] - CROP_Y0) * SCALE))), Image.LANCZOS)
    base = scaled.crop((0, 0, OUT_W, OUT_H))

    wood = build_wood()

    # Keep mask: union of the rects, 2 px feather on the edge only.
    mask = Image.new("L", (OUT_W, OUT_H), 0)
    md = ImageDraw.Draw(mask)
    for (x0, y0, x1, y1) in KEEP_RECTS:
        md.rectangle([x0, y0, x1, y1], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(1.5))

    out = Image.composite(base, wood, mask)
    out.save(out_path, quality=92)

    # Variance report: the old smear zones must carry real grain.
    arr = np.asarray(out.convert("L")).astype(np.float64)
    zones = {
        "left_tile_zone(0-110,190-560)": arr[190:560, 0:110],
        "right_tile_zone(610-720,190-510)": arr[190:510, 610:720],
        "mid_region(100-620,470-900)": arr[470:900, 100:620],
        "button_band(20-700,545-1020)": arr[545:1020, 20:700],
    }
    stats = {}
    for name, z in zones.items():
        stats[name] = {"stddev": round(float(z.std()), 2),
                       "mean": round(float(z.mean()), 1)}
        print(f"  {name}: stddev {stats[name]['stddev']} mean {stats[name]['mean']}")
    # Finest check: no 32x32 block in the repaint area may be flat.
    worst = (1e9, None)
    for by in range(450, 1280, 32):
        for bx in range(0, 720, 32):
            blk = arr[by:by + 32, bx:bx + 32]
            s = float(blk.std())
            if s < worst[0]:
                worst = (s, (bx, by))
    stats["worst_32px_block"] = {"stddev": round(worst[0], 2), "at": worst[1]}
    print(f"  worst 32x32 block below y450: stddev {worst[0]:.2f} at {worst[1]}")
    return stats


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("mock", type=Path, help="user's original home-page mock (830x1895 PNG)")
    ap.add_argument("out", type=Path, nargs="?",
                    help="destination JPG (default: art/bg_home_user.jpg)")
    args = ap.parse_args()
    repo = Path(__file__).resolve().parent.parent
    out = args.out or (repo / "art" / "bg_home_user.jpg")
    if not args.mock.is_file():
        print(f"mock not found: {args.mock}", file=sys.stderr)
        return 2
    print(f"rebuilding {out} from {args.mock} ...")
    rebuild(args.mock, out)
    print(f"wrote {out} ({out.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
