"""为五生态绘制原生地面瓦片；图集使用现有的八邻居顺序和16像素网格。"""
from functools import lru_cache
import math

import surface_detail
from terrain_paint import grain_atlas

from PIL import Image, ImageColor, ImageDraw


# 每笔占数个连续像素。两种墨色表现同一片叶、沙脊或石片的背光与受光面。
BRUSHES = {
    "blades": (((0, 3), (2, 4), (4, 4), (6, 2)), ((2, 3), (1, 1)), ((4, 3), (5, 0))),
    "leaf": (((0, 3), (2, 1), (5, 0), (4, 2), (2, 3), (0, 3)), ((1, 2), (3, 1))),
    "grit": (((0, 2), (2, 1), (4, 2), (3, 3), (0, 3)), ((1, 1), (3, 1))),
    "dune": (((0, 3), (3, 2), (7, 2), (10, 0)), ((2, 2), (5, 1), (7, 1))),
    "lamina": (((0, 2), (3, 1), (8, 1)), ((3, 3), (6, 2))),
    "ripple": (((0, 1), (3, 2), (6, 2), (9, 0)), ((2, 1), (5, 1))),
    "shell": (((0, 2), (2, 0), (4, 0), (5, 2), (2, 3), (0, 2)), ((1, 1), (3, 1))),
    "seam": (((0, 4), (3, 3), (4, 1), (8, 0)), ((1, 4), (3, 4))),
    "shale": (((0, 2), (3, 0), (7, 0), (5, 2), (2, 3), (0, 2)), ((2, 1), (5, 0))),
    "patina": (((0, 2), (2, 0), (5, 0), (4, 1), (6, 2), (2, 3)), ((0, 2), (2, 1))),
    "score": (((0, 3), (5, 0)), ((3, 3), (6, 1))),
}

# 各列从左至右对应基底、路面、第一覆盖层、第二覆盖层和低洼水面。
MOTIFS = {
    "wood":  ("blades", "grit", "blades", "leaf", "ripple"),
    "earth": ("dune", "grit", "lamina", "shale", "dune"),
    "water": ("ripple", "shell", "ripple", "shell", "ripple"),
    "fire":  ("shale", "grit", "seam", "shale", "seam"),
    "gold":  ("patina", "score", "patina", "shale", "ripple"),
}


def ground_variant(x, y):
    """返回格子坐标固定对应的八种地面笔触之一；底图和桥面共用以避免接缝。"""
    value = (x * 73856093) ^ (y * 19349663)
    value = ((value ^ (value >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
    return (value ^ (value >> 16)) & 7


@lru_cache(maxsize=256)
def _coverage(mask):
    """在格子中心、边中点、四角计算覆盖度，邻格共享的边使用相同采样值。"""
    n, e, s, w, nw, ne, se, sw = (bool(mask & (1 << bit)) for bit in range(8))

    def corner(side_a, side_b, diagonal):
        # 两块地只在角上相碰时留出间隙；三块地围住的内角让路肩在角点汇合。
        if diagonal and not (side_a or side_b):
            return -12
        return (-16, -3, 0, 16)[side_a + side_b + diagonal]

    tl, tr = corner(n, w, nw), corner(n, e, ne)
    bl, br = corner(s, w, sw), corner(s, e, se)

    def middle(a, b, connected):
        mean = (a + b) / 2
        return max(6, mean) if connected else min(-2, mean)

    # 一格宽的支路也必须保留路心。斜边随四角高度穿过整块瓦片，避免逐格直角折返。
    grid = ((tl, middle(tl, tr, n), tr),
            (middle(tl, bl, w), max(4, (tl+tr+bl+br)/4), middle(tr, br, e)),
            (bl, middle(bl, br, s), br))
    pixels = []
    for y in range(16):
        j, v = y // 8, (y % 8 + .5) / 8
        for x in range(16):
            i, u = x // 8, (x % 8 + .5) / 8
            top = grid[j][i] * (1-u) + grid[j][i+1] * u
            bottom = grid[j+1][i] * (1-u) + grid[j+1][i+1] * u
            # 周期取整格宽度，让短小的、断续的路肩纹理在砖缝两边接得上。
            grain = .57 * math.sin(math.tau * (x+2*y)/16) + .23 * math.cos(math.tau * (3*x-y)/16)
            level = top * (1-v) + bottom * v + grain
            pixels.append(0 if level < -1 else 88 if level < -.15 else 173 if level < .8 else 255)
    coverage = Image.new("L", (16, 16))
    coverage.putdata(pixels)
    return coverage


def _tint(color, target, amount):
    return tuple(round(c + (t-c) * amount) for c, t in zip(color, target))


def _material(color, motif, variant, strength):
    tile = Image.new("RGBA", (16, 16), color)
    if strength == 0:
        return tile
    strokes = BRUSHES[motif]
    ink = (_tint(color, (48, 58, 76), strength), _tint(color, (239, 222, 163), strength))
    width = max(x for stroke in strokes for x, _ in stroke) + 1
    left = 1 + (variant * 7 + 1) % (15-width)
    top = 2 + (variant * 5 + variant//3) % 9
    d = ImageDraw.Draw(tile)
    for index, stroke in enumerate(strokes):
        points = [(left + (width-1-x if variant % 3 == 0 else x), top + y) for x, y in stroke]
        d.line(points, fill=ink[min(index, 1)])
    return tile


def ground_atlas(biome, colors):
    """按基底、路、两层地被和水洼五个主色绘制512×800像素的完整图集。"""
    ground, path, patch, mineral, basin = map(ImageColor.getrgb, colors)
    ground_brush, path_brush, patch_brush, mineral_brush, basin_brush = MOTIFS[biome]
    sheet = Image.new("RGBA", (512, 800))
    for row, (color, motif) in enumerate(((path, path_brush), (patch, patch_brush),
                                         (mineral, mineral_brush))):
        for mask in range(256):
            # 内部只有同一块满格瓦片反复平铺。把笔触留在边沿，路心的大块平面供人物、资源卡阅读。
            strength = .15 if mask != 255 and mask % 4 != 1 else 0
            ink = _material(color, motif, mask, strength)
            coverage = _coverage(mask)
            if row == 0:
                # 桥面在房间外没有下层瓦片；路缘须带不透明基底，才能与两侧桥肩接合。
                # 受光的上沿和背光的下沿构成两级土坎，保留原有邻接掩码和桥面底色。
                ink = Image.composite(ink, Image.new("RGBA", (16, 16), ground), coverage)
                if mask != 255:
                    for y in range(16):
                        for x in range(16):
                            value = coverage.getpixel((x,y))
                            if value not in (88,173):
                                continue
                            raised = coverage.getpixel((x,min(y+1,15))) > coverage.getpixel((x,max(y-1,0)))
                            tint = (255,227,156) if raised and value == 173 else (50,43,51)
                            ink.putpixel((x,y), _tint(ink.getpixel((x,y))[:3],tint,.23 if value == 88 else .17))
            else:
                ink.putalpha(coverage)
            sheet.paste(ink, (mask % 16 * 16, (row*16 + mask//16) * 16))
    for variant in range(8):
        for row, color, motif in ((48, ground, ground_brush), (49, basin, basin_brush)):
            # 空白和轻重笔触交错，裸露的地面也能留出安静的间隔。
            strength = (0, .10, .15, .05, 0, .12, .075, .18)[variant]
            sheet.paste(_material(color, motif, variant, strength), (variant*16, row*16))
    grain_atlas(sheet, biome, ground)
    surface_detail.paint(sheet, biome)
    return sheet


def paint_edge_tiles(atlas, biome, ground):
    """只给生产地图实际占用的边界、桥侧和障碍边块着色；沿用每个原像素的透明度。"""
    rows, shades = {
        "earth": ((0, 1, 2, 3, 4, 5), ("#b78f65", "#a27c59", "#d1ab79")),
        "water": ((0, 1, 2, 4, 5, 6), ("#649b9b", "#538789", "#95c1b5")),
        "fire": ((1, 2, 3, 5, 6, 7, 8), ("#695d6b", "#584c5c", "#9b776e")),
        "gold": ((0, 2, 4, 5, 6, 7, 8), ("#6c8379", "#5b726c", "#ae9374")),
    }[biome]
    # 列号的四个二进制位依次表示右下、左下、右上、左上四个实心象限。
    common = (1, 2, 3, 4, 5, 7, 8, 10, 11, 12, 13, 14)
    clay_obstacles = (1, 2, 3, 4, 5, 8, 10, 11, 12, 13, 15)
    extras = {("earth", 1): (9, 15), ("water", 4): (15,), ("water", 5): (6,)}
    soil, dark, glint = map(ImageColor.getrgb, shades)
    quiet = _tint(ground, soil, .32)
    for row in rows:
        columns = clay_obstacles if (biome, row) == ("earth", 2) else common
        for col in columns + extras.get((biome, row), ()):
            origin = col*16, row*16
            for y in range(16):
                for x in range(16):
                    point = origin[0]+x, origin[1]+y
                    alpha = atlas.getpixel(point)[3]
                    if not alpha:
                        continue
                    quadrant = int(x < 8) + 2*int(y < 8)
                    dx, dy = abs(x-7.5)-.5, abs(y-7.5)-.5
                    # 根据当前实心象限到相邻空象限的距离画短笔触，拐角沿原蒙版自然折回。
                    distances = []
                    if not col & (1 << (quadrant ^ 1)):
                        distances.append((dx, y))
                    if not col & (1 << (quadrant ^ 2)):
                        distances.append((dy, x))
                    if not col & (1 << (quadrant ^ 3)):
                        distances.append((math.hypot(dx, dy), x+y))
                    depth, along = min(distances, default=(8, x))
                    phase = int(along + row*5 + (4 if quadrant == 3 else 0)) % 16
                    color = quiet if col == 15 else ground
                    if biome == "earth":
                        # 砂砾成组受光，背后的风蚀层逐渐没入同色沙地。
                        if phase < 8 and depth < (2 if phase in (0, 7) else 4):
                            color = dark if depth < 1 and 1 < phase < 6 else soil
                        if depth == 2 and 2 <= phase <= 5:
                            color = glint
                        if 10 <= phase <= 12 and depth < 2:
                            color = quiet
                    elif biome == "water":
                        tide = 1 if 2 <= phase <= 5 else 0
                        if phase < 10 and tide <= depth <= tide+1:
                            color = glint if 2 <= phase <= 6 else soil
                        if 3 <= phase <= 8 and depth == tide+2:
                            color = dark
                        if phase >= 13 and depth <= 2:
                            color = quiet
                    elif biome == "fire":
                        if 1 <= phase <= 9 and depth < (phase+4)//3:
                            color = dark if depth <= 1 else soil
                        if row % 3 == 2 and 7 <= phase <= 8 and depth == 1:
                            color = glint
                        if 11 <= phase <= 14 and depth <= 2:
                            color = soil
                    else:
                        if 1 <= phase <= 10 and depth < (2 if phase < 4 else 3):
                            color = dark if phase <= 3 else soil
                        if 6 <= phase <= 8 and depth == 1:
                            color = glint
                        if 12 <= phase <= 14 and depth <= 1:
                            color = quiet
                    if col == 15 and (x, y) in ((4, 8), (5, 7), (6, 7), (7, 7), (12, 11)):
                        color = soil
                    atlas.putpixel(point, color+(alpha,))
