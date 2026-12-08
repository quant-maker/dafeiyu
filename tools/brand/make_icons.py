"""生成「石上苔」母版图标，并铺到 Android / Web / macOS / 应用内。

设计：深墨绿的底，底下一块圆润的石头，石头上覆着一团苔藓（中心亮、边缘毛糙），
右上方飘着几粒孢子。母版 1024×1024，圆角 22%。
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(r'C:\Users\xqli\Desktop\..\Documents\deepseek-harness\default-workspace\dafeiyu')
ROOT = Path(r'C:\Users\xqli\Documents\deepseek-harness\default-workspace\dafeiyu')

S = 4096  # 超采样
K = S / 1024.0


def sc(v):
    return int(round(v * K))


def lerp(c1, c2, t):
    return tuple(int(round(a + (b - a) * t)) for a, b in zip(c1, c2))


BG_CENTER = (24, 52, 34)
BG_EDGE = (6, 11, 8)
STONE_LIGHT = (128, 140, 126)
STONE_MID = (86, 98, 88)
STONE_DARK = (38, 46, 42)
MOSS_DARK = (36, 74, 44)
MOSS_MID = (78, 140, 74)
MOSS_LIGHT = (168, 217, 127)
SPORE = (207, 239, 176)


def background(size, rounded):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 径向渐变：中心略亮，四角压暗
    steps = 96
    for i in range(steps, 0, -1):
        t = i / steps
        r = t * size * 0.78
        col = lerp(BG_CENTER, BG_EDGE, min(1.0, t ** 0.85))
        box = [size / 2 - r, size / 2 - r, size / 2 + r, size / 2 + r]
        d.ellipse(box, fill=col + (255,))
    img = img.filter(ImageFilter.GaussianBlur(size * 0.02))
    if rounded:
        mask = Image.new('L', (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * 0.22), fill=255)
        img.putalpha(mask)
    return img


def art(size, seed=7):
    """石头 + 苔藓 + 孢子，画在透明画布上。"""
    rnd = random.Random(seed)
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = size / 2

    # 影子：石头下面一圈更暗的椭圆，让石头"坐"在底上
    d.ellipse(
        [cx - size * 0.30, size * 0.665, cx + size * 0.30, size * 0.735],
        fill=(0, 0, 0, 90),
    )
    img = img.filter(ImageFilter.GaussianBlur(size * 0.012))
    d = ImageDraw.Draw(img)

    # 石头：两块叠加的椭圆，稍微歪一点，避免太规整
    stone_box = [cx - size * 0.315, size * 0.505, cx + size * 0.315, size * 0.755]
    d.ellipse(stone_box, fill=STONE_MID + (255,))
    d.ellipse(
        [cx - size * 0.245, size * 0.525, cx + size * 0.185, size * 0.685],
        fill=STONE_LIGHT + (255,),
    )
    # 下半部分压暗
    shade = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(shade).ellipse(
        [cx - size * 0.33, size * 0.63, cx + size * 0.33, size * 0.78],
        fill=STONE_DARK + (140,),
    )
    shade = shade.filter(ImageFilter.GaussianBlur(size * 0.02))
    img.alpha_composite(shade)
    d = ImageDraw.Draw(img)

    # 苔藓：沿石头顶部弧线铺一坨，中间高、两侧矮
    moss_layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    md = ImageDraw.Draw(moss_layer)
    base_y = size * 0.545
    for i in range(150):
        t = i / 149.0
        x = cx + (t - 0.5) * size * 0.60
        arch = math.sin(math.pi * t)  # 中间高
        y = base_y - arch * size * 0.055 + rnd.uniform(-1, 1) * size * 0.012
        r = size * (0.035 + 0.030 * arch) + rnd.uniform(-1, 1) * size * 0.006
        # 上面的圆更亮：用 y 和 arch 混色
        col = lerp(MOSS_DARK, MOSS_MID, min(1.0, 0.35 + 0.65 * arch))
        md.ellipse([x - r, y - r, x + r, y + r], fill=col + (255,))

    # 毛茸茸的边缘：一堆小圆贴着苔藓外沿
    for i in range(260):
        t = rnd.random()
        x = cx + (t - 0.5) * size * 0.62
        arch = math.sin(math.pi * t)
        y = base_y - arch * size * 0.052 - rnd.uniform(0, 0.055) * size
        r = size * rnd.uniform(0.006, 0.018)
        col = lerp(MOSS_MID, MOSS_LIGHT, rnd.uniform(0.15, 0.95))
        md.ellipse([x - r, y - r, x + r, y + r], fill=col + (rnd.randint(180, 255),))

    # 苔藓上的高光点（湿苔藓那点反光）
    for i in range(90):
        x = cx + rnd.uniform(-0.26, 0.26) * size
        y = base_y - rnd.uniform(-0.01, 0.085) * size
        r = size * rnd.uniform(0.004, 0.010)
        md.ellipse([x - r, y - r, x + r, y + r], fill=MOSS_LIGHT + (rnd.randint(90, 200),))

    # 深色小斑点：让苔藓不至于像塑料
    for i in range(70):
        x = cx + rnd.uniform(-0.27, 0.27) * size
        y = base_y - rnd.uniform(-0.005, 0.075) * size
        r = size * rnd.uniform(0.003, 0.007)
        md.ellipse([x - r, y - r, x + r, y + r], fill=MOSS_DARK + (rnd.randint(80, 160),))

    moss_layer = moss_layer.filter(ImageFilter.GaussianBlur(size * 0.004))
    img.alpha_composite(moss_layer)

    # 孢子：几粒浮在右上，带柔光
    glow = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    spores = [(-0.10, 0.30, 0.020), (0.03, 0.245, 0.014), (0.14, 0.315, 0.011),
              (0.21, 0.255, 0.008), (0.09, 0.395, 0.009)]
    for dx, dy, rr in spores:
        x = cx + dx * size
        y = size * dy
        r = size * rr
        gd.ellipse([x - r * 2.4, y - r * 2.4, x + r * 2.4, y + r * 2.4], fill=SPORE + (70,))
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.012))
    img.alpha_composite(glow)
    d = ImageDraw.Draw(img)
    for dx, dy, rr in spores:
        x = cx + dx * size
        y = size * dy
        r = size * rr
        d.ellipse([x - r, y - r, x + r, y + r], fill=SPORE + (255,))

    return img


def render_master(size=1024, rounded=True, inset=1.0, bg=False):
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    if bg:
        out.alpha_composite(background(size, rounded))
    # art() 内部全部用「占画布比例」算坐标，直接按目标尺寸画就行。
    core = art(size)
    if inset != 1.0:
        w = int(size * inset)
        core = core.resize((w, w), Image.LANCZOS)
        if w > size:  # 放大后居中裁切，等于把图形顶满一点
            pad = (w - size) // 2
            core = core.crop((pad, pad, pad + size, pad + size))
            out.alpha_composite(core)
        else:
            pad = (size - w) // 2
            out.alpha_composite(core, (pad, pad))
    else:
        out.alpha_composite(core)
    return out


def save(img, path, size):
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(p)
    return p


def main():
    # 母版：不透明，圆角
    master = render_master(1024, rounded=True, inset=1.14, bg=True)
    p = ROOT / 'assets/brand/logo.png'
    p.parent.mkdir(parents=True, exist_ok=True)
    master.save(p)
    print('master', p, master.size)

    # 自适应图标前景：透明底，图形缩到 66%（安全区）
    fg = Image.new('RGBA', (1024, 1024), (0, 0, 0, 0))
    art_small = render_master(1024, rounded=False, inset=1.02, bg=False)
    fg.alpha_composite(art_small)
    (ROOT / 'assets/brand/logo-foreground.png').parent.mkdir(parents=True, exist_ok=True)
    fg.save(ROOT / 'assets/brand/logo-foreground.png')
    print('foreground', (ROOT / 'assets/brand/logo-foreground.png'))

    # 全出血（maskable / macOS 用不着圆角）
    square = render_master(1024, rounded=False, inset=1.14, bg=True)
    square.save(ROOT / 'assets/brand/logo-square.png')

    # 圆形（ic_launcher_round）
    circle = render_master(1024, rounded=False, inset=1.30, bg=True)
    mask = Image.new('L', (1024, 1024), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, 1023, 1023], fill=255)
    circle.putalpha(mask)
    circle.save(ROOT / 'assets/brand/logo-round.png')

    # ---- Android ----
    dpi = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}
    res = ROOT / 'android/app/src/main/res'
    for name, mul in dpi.items():
        save(master, res / f'mipmap-{name}/ic_launcher.png', int(48 * mul))
        save(circle, res / f'mipmap-{name}/ic_launcher_round.png', int(48 * mul))
        save(fg, res / f'mipmap-{name}/ic_launcher_foreground.png', int(108 * mul))
    print('android mipmaps written')

    # ---- Web ----
    web = ROOT / 'web'
    save(master, web / 'favicon.png', 64)
    save(master, web / 'favicon-32.png', 32)
    save(master, web / 'apple-touch-icon.png', 180)
    save(master, web / 'icons/Icon-192.png', 192)
    save(master, web / 'icons/Icon-512.png', 512)
    # maskable：图形留 20% 边距，背景铺满，不做圆角
    maskable = Image.new('RGBA', (1024, 1024), BG_EDGE + (255,))
    inner = render_master(1024, rounded=False, inset=0.92, bg=False)
    maskable.alpha_composite(inner)
    save(maskable, web / 'icons/Icon-maskable-192.png', 192)
    save(maskable, web / 'icons/Icon-maskable-512.png', 512)
    print('web icons written')

    # ---- macOS AppIcon 素材（CI 里 flutter create 出来的 appiconset 直接复制）----
    mac = ROOT / 'assets/brand/macos'
    for px in (16, 32, 64, 128, 256, 512, 1024):
        save(square, mac / f'icon_{px}.png', px)
    print('macos icons written')

    # ---- 预览拼图，方便人眼扫一遍 ----
    preview = Image.new('RGBA', (1200, 420), (16, 18, 18, 255))
    for i, (img, size) in enumerate([(master, 320), (circle, 240), (fg, 240)]):
        x = 40 + i * 380
        preview.alpha_composite(img.resize((size, size), Image.LANCZOS), (x, 50))
    preview.save(ROOT / 'assets/brand/preview.png')
    print('preview', ROOT / 'assets/brand/preview.png')


main()
