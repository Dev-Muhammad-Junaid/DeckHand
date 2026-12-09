# Draws the store demo's sample Mac desktop: pixel style, no text, no brands.
import re, sys, math
from PIL import Image, ImageDraw, ImageFilter

src = open(sys.argv[1]).read()
def glyph(name):
    m = re.search(r'name: "%s",.*?pattern: \[(.*?)\]' % name, src, re.S)
    return re.findall(r'"([.#*o]{9})"', m.group(1))

W, H = 1600, 1000
img = Image.new("RGB", (W, H))
d = ImageDraw.Draw(img)

# Wallpaper: cobalt to navy with a soft glow, then a dot grid.
for y in range(H):
    for x in range(0, W, 8):
        t = y / H
        gx = math.exp(-(((x - 1150) / 700) ** 2 + ((y - 250) / 520) ** 2))
        r = int(10 + 30 * gx + 6 * (1 - t))
        g = int(16 + 50 * gx + 10 * (1 - t))
        b = int(60 + 120 * gx + 40 * (1 - t))
        d.line([(x, y), (x + 8, y)], fill=(r, g, b))
pitch = 16
for y in range(36, H, pitch):
    for x in range(4, W, pitch):
        gx = math.exp(-(((x - 1150) / 600) ** 2 + ((y - 250) / 420) ** 2))
        a = 0.10 + 0.35 * gx
        base = img.getpixel((x, y))
        c = tuple(int(base[i] + (200 - base[i]) * a) for i in range(3))
        s = int(pitch * 0.22)
        d.rounded_rectangle([x, y, x + s, y + s], radius=1, fill=c)

def rr(box, r, fill, outline=None):
    d.rounded_rectangle(box, radius=r, fill=fill, outline=outline)

def shadow(box, r, spread=18, alpha=90):
    sh = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(sh)
    x0, y0, x1, y1 = box
    sd.rounded_rectangle([x0, y0 + 10, x1, y1 + 14], radius=r, fill=alpha)
    sh = sh.filter(ImageFilter.GaussianBlur(spread))
    black = Image.new("RGB", (W, H), (0, 0, 8))
    img.paste(black, (0, 0), sh)

def bars(x, y, widths, h=8, gap=14, color=(200, 204, 214)):
    for w in widths:
        if w:
            rr([x, y, x + w, y + h], h // 2, color)
        y += gap

def window(box, title_w=120, dark=False):
    x0, y0, x1, y1 = box
    shadow(box, 14)
    body = (38, 42, 52) if dark else (246, 247, 250)
    bar = (48, 52, 64) if dark else (232, 234, 240)
    rr(box, 14, body)
    rr([x0, y0, x1, y0 + 40], 14, bar)
    d.rectangle([x0, y0 + 26, x1, y0 + 40], fill=bar)
    for i, c in enumerate([(176, 180, 190)] * 3):
        d.ellipse([x0 + 16 + i * 20, y0 + 14, x0 + 28 + i * 20, y0 + 26], fill=c)
    mid = (x0 + x1) // 2
    rr([mid - title_w // 2, y0 + 16, mid + title_w // 2, y0 + 24], 4, (150, 155, 168) if not dark else (110, 116, 130))
    return (x0, y0 + 40, x1, y1)

# Menu bar (no logo, no words: a dot cluster and grey bars).
d.rectangle([0, 0, W, 30], fill=(228, 232, 242))
for i in range(3):
    for j in range(3):
        if (i, j) != (2, 0):
            d.rectangle([18 + i * 5, 8 + j * 5, 21 + i * 5, 11 + j * 5], fill=(40, 46, 70))
x = 52
for w in [46, 34, 34, 44, 52, 38]:
    rr([x, 11, x + w, 19], 4, (70, 76, 96) if x == 52 else (120, 126, 146))
    x += w + 18
x = W - 24
for w in [64, 16, 16, 16, 22]:
    rr([x - w, 11, x, 19], 4, (120, 126, 146))
    x -= w + 16

# Back window: a writing app, text as bars.
c = window((90, 84, 700, 600), title_w=90)
x0, y0, x1, y1 = c
bars(x0 + 40, y0 + 40, [300], h=14, color=(60, 66, 84))
bars(x0 + 40, y0 + 80, [520, 500, 540, 380, 0, 510, 530, 470, 520, 260, 0, 500, 440], h=8, gap=20)

# Small window: a player.
c = window((1130, 600, 1500, 840), title_w=60, dark=True)
x0, y0, x1, y1 = c
art = (x0 + 24, y0 + 24, x0 + 144, y0 + 144)
rr(art, 10, (229, 72, 77))
pg = glyph("play")
for j, row in enumerate(pg):
    for i, ch in enumerate(row):
        if ch != ".":
            px, py = art[0] + 24 + i * 8, art[1] + 24 + j * 8
            rr([px, py, px + 6, py + 6], 2, (255, 236, 236))
bars(x0 + 168, y0 + 36, [160, 110], h=10, gap=24, color=(210, 214, 226))
rr([x0 + 168, y0 + 110, x1 - 24, y0 + 116], 3, (80, 86, 104))
rr([x0 + 168, y0 + 110, x0 + 250, y0 + 116], 3, (240, 242, 248))

# Front window: the editor with a pixel-art canvas.
c = window((420, 150, 1240, 760), title_w=110)
x0, y0, x1, y1 = c
# toolbar
d.rectangle([x0, y0, x1, y0 + 44], fill=(238, 240, 245))
xx = x0 + 20
for k in range(7):
    rr([xx, y0 + 10, xx + 24, y0 + 34], 6, (61, 90, 254) if k == 0 else (206, 210, 220))
    xx += 36
# tools rail
d.rectangle([x0, y0 + 44, x0 + 56, y1 - 14], fill=(232, 234, 240))
for k in range(8):
    rr([x0 + 16, y0 + 62 + k * 42, x0 + 40, y0 + 86 + k * 42], 6, (61, 90, 254) if k == 1 else (196, 200, 212))
# layers panel
d.rectangle([x1 - 190, y0 + 44, x1, y1 - 14], fill=(240, 241, 246))
bars(x1 - 170, y0 + 64, [80], h=10, color=(90, 96, 116))
for k in range(5):
    yy = y0 + 96 + k * 46
    rr([x1 - 174, yy, x1 - 16, yy + 36], 8, (222, 228, 252) if k == 0 else (228, 230, 238))
    rr([x1 - 166, yy + 6, x1 - 142, yy + 30], 4, [(61, 90, 254), (31, 163, 122), (242, 169, 59), (142, 108, 239), (74, 144, 217)][k])
    rr([x1 - 132, yy + 14, x1 - 60, yy + 22], 4, (160, 166, 180))
# swatches
for k, col in enumerate([(13, 20, 60), (61, 90, 254), (120, 170, 255), (31, 163, 122), (242, 169, 59), (229, 72, 77), (250, 250, 252)]):
    sx = x1 - 174 + (k % 4) * 40
    sy = y1 - 110 + (k // 4) * 40
    rr([sx, sy, sx + 30, sy + 30], 6, col)
# canvas: a pixel landscape on a 32 x 24 grid
cx0, cy0 = x0 + 84, y0 + 70
cell = 16
gw, gh = 32, 24
sky_top, sky_bot = (120, 170, 255), (200, 220, 255)
for j in range(gh):
    t = j / gh
    col = tuple(int(sky_top[i] + (sky_bot[i] - sky_top[i]) * t) for i in range(3))
    for i in range(gw):
        d.rectangle([cx0 + i * cell, cy0 + j * cell, cx0 + (i + 1) * cell - 1, cy0 + (j + 1) * cell - 1], fill=col)
def put(i, j, col):
    if 0 <= i < gw and 0 <= j < gh:
        d.rectangle([cx0 + i * cell, cy0 + j * cell, cx0 + (i + 1) * cell - 1, cy0 + (j + 1) * cell - 1], fill=col)
# sun
for j in range(gh):
    for i in range(gw):
        if (i - 23) ** 2 + (j - 6) ** 2 <= 9:
            put(i, j, (255, 214, 92))
# far hills
for i in range(gw):
    top = int(13 + 3 * math.sin(i / 4.0))
    for j in range(top, gh):
        put(i, j, (92, 120, 220))
# near hills
for i in range(gw):
    top = int(17 + 2.5 * math.sin(i / 3.0 + 2))
    for j in range(top, gh):
        put(i, j, (31, 163, 122) if j < 21 else (22, 120, 92))
# a tree
for j in range(12, 17):
    put(8, j, (90, 60, 40))
for j in range(9, 13):
    for i in range(6, 11):
        if abs(i - 8) + abs(j - 10.5) < 3.2:
            put(i, j, (18, 110, 80))
# grid lines and a selection
d.rectangle([cx0 - 1, cy0 - 1, cx0 + gw * cell, cy0 + gh * cell], outline=(206, 210, 220))
d.rectangle([cx0 + 20 * cell - 2, cy0 + 3 * cell - 2, cx0 + 27 * cell + 1, cy0 + 10 * cell + 1], outline=(61, 90, 254), width=3)

# Dock with the demo apps' icons.
apps = [("region", (61, 90, 254)), ("type", (242, 169, 59)), ("search", (31, 163, 122)), ("deck", (74, 144, 217)),
        ("play", (229, 72, 77)), ("pin", (142, 108, 239)), ("terminal", (48, 52, 63))]
size, gap = 64, 14
dw = len(apps) * size + (len(apps) - 1) * gap + 32
dx0 = (W - dw) // 2
dy0 = H - size - 34
shadow((dx0, dy0, dx0 + dw, dy0 + size + 20), 22, spread=14, alpha=60)
rr([dx0, dy0, dx0 + dw, dy0 + size + 20], 22, (210, 218, 238))
for k, (name, col) in enumerate(apps):
    ix = dx0 + 16 + k * (size + gap)
    iy = dy0 + 10
    rr([ix, iy, ix + size, iy + size], 15, col)
    g = glyph(name)
    p = 6
    gx0 = ix + (size - 9 * p) // 2
    gy0 = iy + (size - 9 * p) // 2
    for j, row in enumerate(g):
        for i, ch in enumerate(row):
            if ch != ".":
                rr([gx0 + i * p, gy0 + j * p, gx0 + i * p + 4, gy0 + j * p + 4], 1, (255, 255, 255))
    if k < 5:
        d.ellipse([ix + size // 2 - 3, iy + size + 4, ix + size // 2 + 3, iy + size + 10], fill=(60, 66, 90))

img.save(sys.argv[2], optimize=True)
print(img.size)
