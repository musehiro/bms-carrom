"""Gold-check frame analysis (round 3): measurements the two earlier studies did not pin down.
Reads 10fps frames frame_NNNN.png (frame i ~= t (i-1)/10 s) from this dir.
All regions in the recording's 720x1640 frame. Prints numeric results only.
"""
import os
from PIL import Image

D = os.path.dirname(os.path.abspath(__file__))
N = 180

def load(i):
    return Image.open(os.path.join(D, "frame_%04d.png" % i)).convert("RGB")

def region_mean(img, box):
    px = img.crop(box)
    d = list(px.getdata())
    n = len(d)
    return tuple(sum(c[k] for c in d) / n for k in range(3))

def region_diff(a, b, box):
    pa = list(a.crop(box).getdata())
    pb = list(b.crop(box).getdata())
    return sum(abs(x[0]-y[0]) + abs(x[1]-y[1]) + abs(x[2]-y[2]) for x, y in zip(pa, pb)) / len(pa)

def gold_pixels(img, box):
    # gold-ish: high R, mid G, low B
    d = list(img.crop(box).getdata())
    return sum(1 for r, g, bl in d if r > 180 and 120 < g < 210 and bl < 110)

# --- 1. Opponent-slot face cycle: mean abs diff of right frame region, consecutive frames, 0-9.5s
print("== 1. Right-slot (opp) region diff per 0.1s, frames 2..100 (t 0.1..9.9s) ==")
OPP = (485, 617, 635, 779)
prev = load(1)
for i in range(2, 101):
    cur = load(i)
    d = region_diff(prev, cur, OPP)
    if d > 6.0:
        print("  frame %3d t=%.1fs diff=%.1f  <-- change" % (i, (i-1)/10.0, d))
    prev = cur

# --- 2. Own-card region diff, frames 2..40 (early avatar change)
print("== 2. Own-card region diff, frames 2..40 ==")
OWN = (85, 617, 235, 779)
prev = load(1)
for i in range(2, 41):
    cur = load(i)
    d = region_diff(prev, cur, OWN)
    if d > 6.0:
        print("  frame %3d t=%.1fs diff=%.1f  <-- change" % (i, (i-1)/10.0, d))
    prev = cur

# --- 3. Back-arrow gold pixels over time (frames 1..130)
print("== 3. Back-arrow gold px (x54-125,y1509-1569), every 0.5s ==")
BACK = (54, 1509, 125, 1569)
for i in range(1, 131, 5):
    print("  frame %3d t=%4.1fs gold=%d" % (i, (i-1)/10.0, gold_pixels(load(i), BACK)))

# --- 4. Board-cut: global diff between consecutive frames, frames 110..130
print("== 4. Global frame diff, frames 111..130 (board cut window) ==")
FULL = (0, 0, 720, 1640)
prev = load(110)
for i in range(111, 131):
    cur = load(i)
    d = region_diff(prev, cur, FULL)
    print("  frame %3d t=%.1fs diff=%.2f" % (i, (i-1)/10.0, d))
    prev = cur

# --- 5. 'Your Turn' banner band brightness, frames 120..150 (y850-1000)
print("== 5. Banner band mean RGB (x100-620,y850-1000), frames 120..150 ==")
BAND = (100, 850, 620, 1000)
for i in range(120, 151):
    m = region_mean(load(i), BAND)
    print("  frame %3d t=%.1fs mean=(%.0f,%.0f,%.0f)" % (i, (i-1)/10.0, m[0], m[1], m[2]))

# --- 6. Pot label region brightness during burst (y1280-1320, x280-440), frames 92..125
print("== 6. Pot-label region mean (x280-440,y1280-1320), frames 92..125 ==")
POT = (280, 1280, 440, 1320)
for i in range(92, 126):
    m = region_mean(load(i), POT)
    print("  frame %3d t=%.1fs mean=(%.0f,%.0f,%.0f)" % (i, (i-1)/10.0, m[0], m[1], m[2]))

# --- 7. Striker glow pulse on idle board: sample ring around striker (board bottom baseline centre)
# Board x8-711 y552-1254; striker on bottom baseline centre ~= (360, 1170). Measure annulus r 30-45 mean green.
print("== 7. Striker-glow annulus mean (centre 360,1170, r30-45), frames 135..180 ==")
import math
def annulus_mean(img, cx, cy, r0, r1):
    tot = [0, 0, 0]; n = 0
    for y in range(cy - r1, cy + r1 + 1):
        for x in range(cx - r1, cx + r1 + 1):
            rr = math.hypot(x - cx, y - cy)
            if r0 <= rr <= r1:
                p = img.getpixel((x, y))
                tot[0] += p[0]; tot[1] += p[1]; tot[2] += p[2]; n += 1
    return tuple(t / n for t in tot)
for i in range(135, 181):
    m = annulus_mean(load(i), 360, 1170, 30, 45)
    print("  frame %3d t=%.1fs mean=(%.0f,%.0f,%.0f)" % (i, (i-1)/10.0, m[0], m[1], m[2]))

# --- 8. Tooltip swap: diff of own-name/tooltip zone (x20-340, y240-340) frames 130..180
print("== 8. Own tooltip zone diff (x20-340,y240-340), frames 131..180 ==")
TIP = (20, 240, 340, 340)
prev = load(130)
for i in range(131, 181):
    cur = load(i)
    d = region_diff(prev, cur, TIP)
    if d > 2.0:
        print("  frame %3d t=%.1fs diff=%.1f  <-- change" % (i, (i-1)/10.0, d))
    prev = cur

# --- 9. Opponent name colour on board: sample name zone right (x550-691, y240-280) vs own (x30-171,y240-280) at frame 140
print("== 9. Name-zone means at frame 140 (board, t=13.9s) ==")
f140 = load(140)
print("  own name zone  :", region_mean(f140, (30, 240, 171, 280)))
print("  opp name zone  :", region_mean(f140, (550, 240, 691, 280)))
print("  own score zone :", region_mean(f140, (30, 280, 171, 320)))
print("  opp score zone :", region_mean(f140, (550, 280, 691, 320)))
print("  tooltip zone   :", region_mean(f140, (20, 240, 340, 340)))
print("== 9b. Same zones at frame 178 (t=17.7s, after tooltip swap) ==")
f178 = load(178)
print("  own name zone  :", region_mean(f178, (30, 240, 171, 280)))
print("  opp name zone  :", region_mean(f178, (550, 240, 691, 280)))
print("  own score zone :", region_mean(f178, (30, 280, 171, 320)))
print("  opp score zone :", region_mean(f178, (550, 280, 691, 320)))

# --- 10. Any turn timer on the board? Diff of top-bar strip (y70-340) frames 140..180, excluding tooltip zone
print("== 10. Top-bar diff excl. tooltip zone, frames 141..180 (timer hunt) ==")
TOPL = (340, 70, 720, 340)  # right part of top bar (opp card + pot)
prev = load(140)
for i in range(141, 181):
    cur = load(i)
    d = region_diff(prev, cur, TOPL)
    if d > 1.5:
        print("  frame %3d t=%.1fs diff=%.1f  <-- change" % (i, (i-1)/10.0, d))
    prev = cur

# --- 11. 'Searching' label zone diff (x485-635, y790-830), frames 2..95: does the label animate?
print("== 11. 'Searching' label zone diff, frames 2..95 ==")
LBL = (485, 790, 635, 830)
prev = load(1)
for i in range(2, 96):
    cur = load(i)
    d = region_diff(prev, cur, LBL)
    if d > 3.0:
        print("  frame %3d t=%.1fs diff=%.1f  <-- change" % (i, (i-1)/10.0, d))
    prev = cur

# --- 12. VS sparkle zone: small crop around VS letters (x300-430,y640-770) diff, frames 2..90
print("== 12. VS zone diff, frames 2..90 ==")
VS = (300, 640, 430, 770)
prev = load(1)
for i in range(2, 91):
    cur = load(i)
    d = region_diff(prev, cur, VS)
    if d > 2.0:
        print("  frame %3d t=%.1fs diff=%.1f  <-- change" % (i, (i-1)/10.0, d))
    prev = cur
print("DONE")
