"""生成她的默认头像（SVG）：和 App 图标同一片「叶序莲座」。

图标是位图（make_icons.py 4096 超采样），头像在界面里要缩到 34px 也要能用，
所以这里用矢量重画一遍同样的几何：118 片叶、137.5° 螺旋、外深内亮。
"""
import math
from pathlib import Path

ROOT = Path(r'C:\Users\xqli\Documents\deepseek-harness\default-workspace\dafeiyu')

VB = 100.0                     # viewBox 边
N_LEAVES = 118
GOLDEN = math.radians(137.5)

# 与 make_icons.py 同一组颜色（背景中心/边缘、叶尖亮/叶根深）
BG_MID = (17, 26, 19)
BG_EDGE = (7, 12, 8)
LEAF_DEEP = (52, 100, 56)
LEAF_IN = (150, 222, 132)
RIM = (143, 211, 196)


def hexc(rgb, a=None):
    s = '#%02X%02X%02X' % rgb
    return s


def mix(a, b, t):
    return tuple(int(round(p + (q - p) * t)) for p, q in zip(a, b))


def leaf(cx, cy, angle_deg, length, width, n=22):
    """一片向外指的叶：底在中心，尖在 length 处，两侧对称鼓出（同 make_icons）。"""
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


def rosette_paths():
    out = []
    cx = cy = VB / 2
    R = VB * 0.318
    # 从外向内落笔：内圈后叠上来，中心自然更亮
    for i in range(N_LEAVES, 0, -1):
        r = R * math.sqrt(i / N_LEAVES)
        a = i * GOLDEN
        x = cx + r * math.cos(a)
        y = cy + r * math.sin(a)
        t = i / N_LEAVES
        length = (VB * 0.78) * 0.092 * (0.55 + 0.85 * t)
        width = length * 0.36
        m = 0.25 + 0.75 * (1.0 - t)
        col = hexc(mix(LEAF_DEEP, LEAF_IN, m))
        pts = leaf(x, y, math.degrees(a) + 90, length, width)
        d = 'M' + ' L'.join(f'{px:.2f} {py:.2f}' for px, py in pts) + ' Z'
        out.append(f'  <path d="{d}" fill="{col}"/>')
    return out


def build():
    paths = rosette_paths()
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">
  <defs>
    <radialGradient id="bg" cx="50%" cy="50%" r="62%">
      <stop offset="0" stop-color="{hexc(BG_MID)}"/>
      <stop offset="1" stop-color="{hexc(BG_EDGE)}"/>
    </radialGradient>
    <radialGradient id="sprout" cx="50%" cy="50%" r="50%">
      <stop offset="0" stop-color="{hexc(LEAF_IN)}" stop-opacity="0.34"/>
      <stop offset="1" stop-color="{hexc(LEAF_IN)}" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <circle cx="50" cy="50" r="49" fill="url(#bg)"/>
  <circle cx="50" cy="50" r="47.6" fill="none" stroke="{hexc(RIM)}" stroke-opacity="0.42" stroke-width="1.1"/>
  <g>
{chr(10).join(paths)}
  </g>
  <circle cx="50" cy="50" r="7.4" fill="url(#sprout)"/>
  <circle cx="50" cy="50" r="44.4" fill="none" stroke="#F2F5F3" stroke-opacity="0.045"/>
</svg>
'''
    p = ROOT / 'assets/avatar/default_avatar.svg'
    open(p, 'w', encoding='utf-8', newline='\n').write(svg)
    print('wrote', p, len(svg), 'bytes,', len(paths), 'leaves')


build()
