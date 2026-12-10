"""最终母版：H「叶序莲座」。

叶子按 137.5° 螺旋从小到大地铺开（苔藓顶芽真实的生长方式），
中心留一个很小的空洞——不画满，留白本身是设计的一部分。

4096 超采样 → 1024，然后再派生出所有尺寸。
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(r'C:\Users\xqli\Documents\deepseek-harness\default-workspace\dafeiyu')

S = 4096
BASE = 1024.0                    # 所有几何参数都按 1024 的坐标写
K = S / BASE

# 背景：中心比边缘亮一点，不是死黑
BG_MID = (17, 26, 19)
BG_EDGE = (7, 12, 8)
# 叶子：外圈深、内圈亮（内圈的叶尖刚冒出来）
LEAF_OUT = (88, 158, 88)
LEAF_IN = (150, 222, 132)
LEAF_DEEP = (52, 100, 56)

# 整盘缩 3%：外圈叶尖原来离圆角边太近，手机上看着挤。
# 只动这里，形状、配色、数量都不变；左右各多出约 1.5% 的呼吸。
INSET = 0.97

ART = 0.74          # 中心那圈光的比例（跟随 INSET 一起缩）
N_LEAVES = 118
GOLDEN = math.radians(137.5)


def sc(v):
    return int(round(v * K))


def bg_layer(size=S):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = size / 2
    for i in range(96, 0, -1):
        t = i / 96
        r = t * size * 0.85
        col = tuple(int(round(a + (b - a) * t)) for a, b in zip(BG_MID, BG_EDGE))
        d.ellipse([cx - r, cx - r, cx + r, cx + r], fill=col + (255,))
    img = img.filter(ImageFilter.GaussianBlur(size * 0.016))
    return img


def rounded_mask(size, ratio=0.225):
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=int(size * ratio), fill=255
    )
    return m


def leaf(cx, cy, angle_deg, length, width, n=26):
    """一片向外指的叶：底在中心，尖在 length 处，两侧对称鼓出。"""
    pts = []
    for i in range(n + 1):
        t = i / n
        y = -length * t
        x = width * math.sin(math.pi * t ** 0.82)
        pts.append((x, y))
    for i in range(n, -1, -1):
        t = i / n
        y = -length * t
        x = -width * math.sin(math.pi * t ** 0.82)
        pts.append((x, y))
    a = math.radians(angle_deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts]


def rosette(size=S):
    """返回透明层的花盘，内容包围盒约 ART * size。"""
    layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx = cy = size / 2
    R = size * 0.288 * INSET

    # 从外向内画：外圈先落笔，内圈后叠上来，中心自然更亮
    order = list(range(N_LEAVES, 0, -1))
    for i in order:
        r = R * math.sqrt(i / N_LEAVES)
        a = i * GOLDEN
        x = cx + r * math.cos(a)
        y = cy + r * math.sin(a)
        t = i / N_LEAVES                                  # 1 = 最外圈
        length = (size * 0.72) * 0.092 * (0.55 + 0.85 * t) * INSET
        width = length * 0.36
        # 颜色：外圈深一点、内圈亮一点
        mix = 0.25 + 0.75 * (1.0 - t)
        col = tuple(int(round(p + (q - p) * mix)) for p, q in zip(LEAF_DEEP, LEAF_IN))
        d.polygon(leaf(x, y, math.degrees(a) + 90, length, width), fill=col + (255,))

    # 中心再压一层很淡的亮，像嫩芽刚冒头
    glow = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gr = size * ART * INSET * 0.10
    gd.ellipse([cx - gr, cy - gr, cx + gr, cy + gr], fill=LEAF_IN + (60,))
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.010))
    layer.alpha_composite(glow)
    return layer


def compose(size=S, rounded=True, with_bg=True, inset=1.0):
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    if with_bg:
        bg = bg_layer(size)
        out.alpha_composite(bg)
    art = rosette(size)
    if inset != 1.0:
        w = int(size * inset)
        art = art.resize((w, w), Image.LANCZOS)
        if w > size:
            pad = (w - size) // 2
            art = art.crop((pad, pad, pad + size, pad + size))
            out.alpha_composite(art)
        else:
            pad = (size - w) // 2
            out.alpha_composite(art, (pad, pad))
    else:
        out.alpha_composite(art)
    if rounded:
        out.putalpha(Image.composite(out.getchannel('A'), Image.new('L', (size, size), 0),
                                     rounded_mask(size)))
    return out


def save(img, path, px):
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    img.resize((px, px), Image.LANCZOS).save(p)
    print(f'  {p.relative_to(ROOT)}  {px}px')


def main():
    bundle = ROOT / 'assets/brand'
    print('master:')
    logo = compose(S, rounded=True, with_bg=True).resize((1024, 1024), Image.LANCZOS)
    save(logo, bundle / 'logo.png', 1024)

    fg = compose(S, rounded=False, with_bg=False, inset=0.92).resize((1024, 1024), Image.LANCZOS)
    save(fg, bundle / 'logo-foreground.png', 1024)

    square = compose(S, rounded=False, with_bg=True).resize((1024, 1024), Image.LANCZOS)
    save(square, bundle / 'logo-square.png', 1024)

    circle = square.copy()
    mask = Image.new('L', (1024, 1024), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, 1023, 1023], fill=255)
    circle.putalpha(mask)
    save(circle, bundle / 'logo-round.png', 1024)

    dpi = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}
    print('android:')
    res = ROOT / 'android/app/src/main/res'
    for name, mul in dpi.items():
        save(logo, res / f'mipmap-{name}/ic_launcher.png', int(48 * mul))
        save(circle, res / f'mipmap-{name}/ic_launcher_round.png', int(48 * mul))
        save(fg, res / f'mipmap-{name}/ic_launcher_foreground.png', int(108 * mul))

    web = ROOT / 'web'
    print('web:')
    save(logo, web / 'favicon.png', 64)
    save(logo, web / 'favicon-32.png', 32)
    save(logo, web / 'apple-touch-icon.png', 180)
    save(logo, web / 'icons/Icon-192.png', 192)
    save(logo, web / 'icons/Icon-512.png', 512)

    # maskable：背景铺满，花盘再收一档，保证被裁成圆形也还在安全区内
    maskable = Image.new('RGBA', (1024, 1024), BG_MID + (255,))
    inner = compose(S, rounded=False, with_bg=False, inset=0.80).resize((1024, 1024), Image.LANCZOS)
    maskable.alpha_composite(inner)
    save(maskable, web / 'icons/Icon-maskable-192.png', 192)
    save(maskable, web / 'icons/Icon-maskable-512.png', 512)

    print('macos:')
    for px in (16, 32, 64, 128, 256, 512, 1024):
        save(square, ROOT / f'assets/brand/macos/icon_{px}.png', px)

    print('preview:')
    sizes = [512, 96, 48, 32]
    strip = Image.new('RGBA', (sum(sizes) + 40 * len(sizes) + 40, 620), (13, 15, 14, 255))
    x = 40
    for sz in sizes:
        strip.alpha_composite(logo.resize((sz, sz), Image.LANCZOS), (x, 30))
        x += sz + 40
    strip.save(bundle / 'preview.png')
    print('  assets/brand/preview.png')

    # 数值自检
    px = logo.load()
    corners = [px[4, 4][3], px[1019, 4][3], px[4, 1019][3], px[1019, 1019][3]]
    print('自检 圆角 alpha', corners)
    total = green = 0
    for y in range(0, 1024, 3):
        for x in range(0, 1024, 3):
            r, g, b, a = px[x, y]
            if a < 30:
                continue
            total += 1
            if g > r + 8 and g > b + 8:
                green += 1
    print(f'自检 绿色占比 {100 * green / total:.1f}%')
    small = logo.resize((48, 48), Image.LANCZOS).convert('RGBA')
    sp = small.load()
    g48 = sum(1 for y in range(48) for x in range(48)
              if sp[x, y][3] > 40 and sp[x, y][1] > sp[x, y][0] + 8 and sp[x, y][1] > sp[x, y][2] + 8)
    print(f'自检 48px 绿色像素 {g48} / 2304 = {100 * g48 / 2304:.1f}%')


main()
