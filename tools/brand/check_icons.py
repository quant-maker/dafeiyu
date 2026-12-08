from PIL import Image
from pathlib import Path

ROOT = Path(r'C:\Users\xqli\Documents\deepseek-harness\default-workspace\dafeiyu\assets\brand')
im = Image.open(ROOT / 'logo.png').convert('RGBA')
px = im.load()
W = im.size[0]


def region(x0, y0, x1, y1):
    n = 0
    r = g = b = 0
    greenish = 0
    for y in range(y0, y1, 4):
        for x in range(x0, x1, 4):
            pr, pg, pb, pa = px[x, y]
            if pa < 40:
                continue
            n += 1
            r += pr
            g += pg
            b += pb
            if pg > pr + 12 and pg > pb + 12:
                greenish += 1
    if n == 0:
        return None
    return (r // n, g // n, b // n, round(100 * greenish / n, 1))


print('corner alpha', px[4, 4][3], px[W // 2, 8][3])
print('top    (bg)      ', region(W // 3, 40, 2 * W // 3, 140))
print('moss band        ', region(W // 3, 470, 2 * W // 3, 560))
print('stone band       ', region(W // 3, 660, 2 * W // 3, 730))
print('spore area       ', region(int(W * 0.55), int(W * 0.24), int(W * 0.72), int(W * 0.36)))

fg = Image.open(ROOT / 'logo-foreground.png').convert('RGBA')
fpx = fg.load()
print('fg corner alpha', fpx[8, 8][3], 'fg center alpha', fpx[512, 512][3])
# 前景里内容的大致包围盒
minx, miny, maxx, maxy = 9999, 9999, 0, 0
for y in range(0, 1024, 4):
    for x in range(0, 1024, 4):
        if fpx[x, y][3] > 30:
            minx, miny = min(minx, x), min(miny, y)
            maxx, maxy = max(maxx, x), max(maxy, y)
print('fg content bbox', (minx, miny, maxx, maxy), 'side ratio', round((maxx - minx) / 1024, 2))
