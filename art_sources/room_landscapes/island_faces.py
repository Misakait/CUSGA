"""绘制岛体南缘的窄断面，并将它铺到原有瓦片地面之外。"""
from functools import lru_cache
import math
import re
from zlib import crc32

from PIL import Image, ImageDraw


# 顺序决定图集行号。颜色依次为表皮、浅层、岩面、背光、底部和细节亮色。
PALETTES = {
    "wood": ("#537448", "#826c49", "#6c5540", "#534b3b", "#42483c", "#a38b62"),
    "earth": ("#bd955f", "#b47e56", "#97674f", "#79564a", "#654b44", "#d4a875"),
    "water": ("#588f89", "#638e89", "#47797e", "#3c646e", "#344f60", "#8eb4a6"),
    "fire": ("#6b606d", "#75616a", "#5e515d", "#4c404e", "#3e3645", "#cb795b"),
    "gold": ("#657c70", "#89826a", "#646d64", "#505957", "#434c4d", "#ba9971"),
}


def _face_strip(biome):
    width = 256
    cap, light, stone, shade, foot, glint = PALETTES[biome]
    strip = Image.new("RGBA", (width, 32))
    draw = ImageDraw.Draw(strip)
    index = list(PALETTES).index(biome)
    # 横切面先按连续的256像素长带绘制，最后才切砖，同一段内的岩层和根才接得上。
    for x in range(width):
        angle = math.tau * x / width
        wave = math.sin(angle*3 + index) + .5*math.sin(angle*7 + .8)
        depth = round(19 + 3*wave + 1.5*math.sin(angle*5))
        ledge = round(5 + 1.3*wave)
        strata = round(11 + 1.9*math.sin(angle*2 + .5) + wave)
        draw.line((x, 0, x, depth), fill=foot)
        draw.line((x, 0, x, depth-2), fill=shade)
        draw.line((x, 0, x, min(strata, depth-3)), fill=stone)
        draw.line((x, 0, x, ledge), fill=light)
        draw.line((x, 0, x, 1 + round(.65*wave)), fill=cap)

    silhouette = strip.getchannel("A")
    # 这些手画的形状以不同宽度错开，只有少数断层碰到最下沿。
    for origin in (-width, 0, width):
        for i, offset in enumerate((5, 37, 63, 99, 122, 161, 185, 218, 247)):
            x = origin + offset
            y = (0, 2, -1, 1, 0)[i % 5]
            if biome == "wood":
                draw.polygon([(x, 0), (x+7, 0), (x+5, 5), (x+3, 7), (x+2, 13+y),
                              (x-1, 17+y), (x, 10), (x+2, 6)], fill=shade)
                draw.line([(x+5, 1), (x+4, 5), (x+2, 7), (x+1, 12+y)], fill=glint)
                draw.line([(x+3, 6), (x+7, 9), (x+9, 9)], fill=stone)
                if i % 3 == 0:
                    draw.polygon([(x+9, 11), (x+13, 9), (x+18, 10), (x+15, 13)],
                                 fill=shade)
            elif biome == "earth":
                draw.polygon([(x-1, 8+y), (x+6, 7+y), (x+22, 7+y),
                              (x+13, 9+y), (x+4, 10+y)], fill=glint if i % 3 == 0 else light)
                draw.line([(x+16, 10+y), (x+13, 13+y), (x+12, 15+y), (x+9, 16+y)], fill=shade)
            elif biome == "water":
                draw.polygon([(x, 6), (x+6, 5+y), (x+11, 7), (x+9, 11+y),
                              (x+5, 14+y), (x+1, 10)], fill=shade)
                draw.line([(x, 7), (x+4, 5+y), (x+8, 5+y)], fill=light)
                if i % 2 == 0:
                    draw.line([(x+14, 3), (x+17, 4), (x+20, 3)], fill=glint)
                    draw.line([(x+16, 5), (x+17, 7)], fill=light)
            elif biome == "fire":
                draw.polygon([(x, 3), (x+9, 4+y), (x+9, 10), (x+6, 13), (x+5, 22),
                              (x+1, 22), (x+3, 11), (x, 8)], fill=shade)
                draw.line([(x+10, 5+y), (x+10, 10), (x+7, 13), (x+6, 18+y)],
                          fill=glint if i in (2, 6) else foot)
            else:
                draw.polygon([(x-1, 4), (x+15, 4), (x+13, 12+y), (x+10, 15+y),
                              (x-2, 15+y)], fill=stone)
                draw.line([(x-1, 4), (x+14, 4)], fill=light)
                draw.line([(x+15, 5), (x+14, 12+y), (x+11, 16+y)], fill=foot)
                draw.rectangle((x+1, 6, x+2, 7), fill=glint)
    strip.putalpha(silhouette)
    return strip


@lru_cache(maxsize=1)
def make_face_tiles(root):
    """一次生成五个生态共用的断面图集和无碰撞 TileSet。"""
    directory = root / "res/content/scenery"
    sheet = Image.new("RGBA", (256, 32*len(PALETTES)))
    for index, biome in enumerate(PALETTES):
        sheet.paste(_face_strip(biome), (0, index*32))
    sheet.save(directory / "island_faces.png")
    lines = ['[gd_resource type="TileSet" format=3]', '',
             '[ext_resource type="Texture2D" path="res://res/content/scenery/island_faces.png" id="texture"]',
             '', '[sub_resource type="TileSetAtlasSource" id="atlas"]', 'texture = ExtResource("texture")']
    lines.extend(f'{x}:{y}/0 = 0' for y in range(10) for x in range(16))
    lines += ['', '[resource]', 'sources/0 = SubResource("atlas")', '']
    (directory / "island_faces.tres").write_text('\n'.join(lines), encoding="utf8", newline="\n")


def add_island_face(text, biome, room_id, layers, ground, holes, encode):
    """依据南面真实外缘加入静态侧壁；返回更新后的房间场景文本。"""
    # 封口、开桥与两侧栏杆在不同连接状态下显示，一律为这一整组结构留白。
    bridge = {cell[:2] for path, cells in layers.items()
              if any(folder in path for folder in ("/BridgeContainer/", "/BridgeWithBoundary/", "/BridgeBoundary/"))
              for cell in cells}
    excluded = ground | holes | bridge
    row = list(PALETTES).index(biome) * 2
    phase = crc32(room_id.encode("utf8")) % 16
    faces = []
    for x, y in sorted(ground):
        if (x, y+1) in excluded or (x, y) in bridge:
            continue
        for depth in range(2):
            fy = y + 1 + depth
            # 单房间是80×45格，悬边只能画在本房间内，切图时才不会压到邻岛。
            if not (0 <= x < 80 and 0 <= fy < 45) or (x, fy) in excluded:
                break
            faces.append((x, fy, 0, (x+phase)%16, row+depth, 0))
    ref = '[ext_resource type="TileSet" path="res://res/content/scenery/island_faces.tres" id="island_face_tiles"]'
    if 'id="island_face_tiles"' not in text:
        text = text.replace('[sub_resource', ref+'\n\n[sub_resource', 1)
    node = ('[node name="IslandFace" type="TileMapLayer" parent="MapContainer"]\n'
            'z_index = -2\ntexture_filter = 1\ncollision_enabled = false\nnavigation_enabled = false\n'
            f'tile_map_data = PackedByteArray("{encode(faces)}")\n'
            'tile_set = ExtResource("island_face_tiles")\n')
    # 重建相同房间只替换本层，不累积额外节点。
    pattern = r'\[node name="IslandFace"[^\n]*parent="MapContainer"[^\n]*\]\n[^\[]*'
    if re.search(pattern, text):
        return re.sub(pattern, lambda _: node+'\n', text, count=1)
    return text.replace('[node name="Ground"', node+'\n[node name="Ground"', 1)
