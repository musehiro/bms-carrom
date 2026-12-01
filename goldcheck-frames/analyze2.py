"""Gold-check round 3, follow-up: (A) localize the 11.9-12.1s pre-cut motion;
(B) temporal-variance map over idle-board frames 140..180 to find what actually moves.
"""
import os
from PIL import Image

D = os.path.dirname(os.path.abspath(__file__))

def load(i):
    return Image.open(os.path.join(D, "frame_%04d.png" % i)).convert("RGB")

def region_diff(a, b, box):
    pa = list(a.crop(box).getdata())
    pb = list(b.crop(box).getdata())
    return sum(abs(x[0]-y[0]) + abs(x[1]-y[1]) + abs(x[2]-y[2]) for x, y in zip(pa, pb)) / len(pa)

# --- A. 8x8 grid of region diffs for frame pairs 119->120, 120->121, 121->122, 122->123
print("== A. Grid diffs (rows y 0-1640 step 205, cols x 0-720 step 90) ==")
for (i, j) in [(119, 120), (120, 121), (121, 122), (122, 123)]:
    a, b = load(i), load(j)
    print(" pair %d->%d (t %.1f->%.1f):" % (i, j, (i-1)/10.0, (j-1)/10.0))
    for r in range(8):
        row = []
        for c in range(8):
            box = (c*90, r*205, min(720, (c+1)*90), min(1640, (r+1)*205))
            row.append("%5.1f" % region_diff(a, b, box))
        print("   y%4d: %s" % (r*205, " ".join(row)))

# --- B. Variance map: downsample board area to 72x164 grid (10px cells), std over frames 140..180
print("== B. Idle-board temporal std (frames 140..180), 10px cells, top 20 cells ==")
frames = [load(i) for i in range(140, 181)]
W, H = 720, 1640
cells = []
for gy in range(0, H, 10):
    for gx in range(0, W, 10):
        vals = []
        for f in frames:
            px = f.crop((gx, gy, min(720, gx+10), min(1640, gy+10)))
            d = list(px.getdata())
            vals.append(sum(sum(c) for c in d) / len(d))
        mean = sum(vals) / len(vals)
        var = sum((v - mean) ** 2 for v in vals) / len(vals)
        cells.append((var ** 0.5, gx, gy))
cells.sort(reverse=True)
for sd, gx, gy in cells[:20]:
    print("  cell x=%3d y=%4d std=%.2f" % (gx, gy, sd))
print("  median std: %.2f" % sorted(c[0] for c in cells)[len(cells)//2])
# Also: same for the VS searching window (frames 30..90) for contrast
frames2 = [load(i) for i in range(30, 91)]
cells2 = []
for gy in range(0, H, 10):
    for gx in range(0, W, 10):
        vals = []
        for f in frames2:
            px = f.crop((gx, gy, min(720, gx+10), min(1640, gy+10)))
            d = list(px.getdata())
            vals.append(sum(sum(c) for c in d) / len(d))
        mean = sum(vals) / len(vals)
        var = sum((v - mean) ** 2 for v in vals) / len(vals)
        cells2.append((var ** 0.5, gx, gy))
cells2.sort(reverse=True)
print("== B2. Searching-window temporal std (frames 30..90), top 12 cells ==")
for sd, gx, gy in cells2[:12]:
    print("  cell x=%3d y=%4d std=%.2f" % (gx, gy, sd))
print("DONE")
