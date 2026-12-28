"""给原生地面增加稀疏的像素小景，使用图集末两行的空位，运行时无需脚本。"""
from random import Random
from terrain_paint import ground_detail
from PIL import Image, ImageDraw


# 暗面、主色、受光面和点色。前三种用于地面笔触，点色留给零星花瓣、矿屑和水光。
PALETTES = {
    'wood': ('#345e45', '#80ad47', '#b7c95d', '#ffe19c'),
    'earth': ('#956446', '#c68449', '#f1c37b', '#ffe1a4'),
    'water': ('#307d80', '#6ab9b3', '#a2d8bf', '#e1f6dc'),
    'fire': ('#44394c', '#995249', '#e57841', '#ffbd56'),
    'gold': ('#415957', '#9c7544', '#d3a959', '#fae09a'),
}


def paint(sheet, biome):
    """将八种原野笔触及八种路面细节画入第 8 至 15 列。"""
    dark, mid, light, glint = PALETTES[biome]
    for variant in range(16):
        tile = Image.new('RGBA', (16,16))
        draw = ImageDraw.Draw(tile)
        rng = Random(132 + variant)
        x, y = rng.randint(4, 6), rng.randint(7, 10)
        if variant < 8:
            # 先铺横向的稀疏底影，再勾不同朝向的细节，轮廓不与相邻格硬接。
            draw.ellipse((x-3,y-1,x+6,y+1), fill='#20353729')
            if biome == 'wood':
                for dx,dy,h in [(-2,0,2),(1,1,4),(4,-1,2)]:
                    a, b = x+dx, y+dy
                    draw.line([(a-1,b-1),(a,b),(a+2,b),(a+3,b-1)],dark)
                    draw.line([(a,b-1),(a-1,b-h)],mid)
                    draw.line([(a+1,b-1),(a+2,b-h)],light)
                    if variant in (1,6) and h > 2:
                        draw.rectangle((a+1,b-h-1,a+2,b-h),glint)
            elif biome == 'water':
                for dx,dy,w in [(-3,0,7),(2,-3,5),(5,2,3)]:
                    a,b = x+dx,y+dy
                    draw.line((a,b+1,a+w-2,b+1), dark+'98')
                    draw.line((a+1,b,a+w,b), light)
                if variant % 3 == 0:
                    draw.line((x,y-4,x,y-2),glint)
                    draw.line((x-1,y-3,x+1,y-3),glint)
            elif biome == 'fire':
                draw.line([(x-3,y+2),(x,y),(x+3,y),(x+4,y-2),(x+7,y-3)],dark,2)
                draw.line([(x,y),(x+3,y),(x+4,y-2)],mid)
                if variant in (1,4,7):
                    draw.point((x+3,y-1),glint)
                    draw.line((x+1,y,x+2,y),light)
            elif biome == 'earth':
                for dx,dy in [(-2,0),(1,-3)]:
                    a,b=x+dx,y+dy
                    draw.line([(a,b),(a+4,b),(a+8,b-2)],dark+'99')
                    draw.line((a+1,b-1,a+5,b-1),light)
                draw.point((x-2,y-3),glint)
            else:
                draw.polygon([(x-2,y),(x,y-3),(x+4,y-3),(x+6,y),(x+1,y+1)],mid,outline=dark)
                draw.line((x,y-3,x+3,y-3),light)
                draw.point((x+2,y-1),dark)
                draw.line((x+6,y-4,x+7,y-5),light)
            draw.point((x+7,y+3),light)
            draw.point((x-4,y-3),dark+'aa')
        else:
            # 碎石仅使用低对比的两级明暗，避免看起来像能拾取的资源。
            for _ in range(1+variant%3):
                a, b = rng.randint(2,10), rng.randint(2,12)
                w = rng.randint(2,4)
                draw.line((a,b+1,a+w,b+1),'#52302953')
                draw.line((a+1,b,a+w-1,b),'#fff3bc80')
            if variant in (9, 13):
                draw.line([(3,9),(6,7),(9,7)],'#5d41373d')
                draw.line((6,6,9,6),'#ffe7b752')
        sheet.paste(tile, ((8+variant%8)*16, (48+variant//8)*16))


def paint_water(root):
    """绘制一块首尾相接的深水底纹，所有房间在岛屿断面下共享同一张图。"""
    from math import cos, sin, tau
    path = root / 'res/content/scenery/island_water.png'
    w, h = 320, 180
    image = Image.new('RGB', (w, h))
    shades = ('#183b48', '#1a404c', '#1c4550', '#1f4952', '#214d54')
    from PIL import ImageColor
    palette = tuple(map(ImageColor.getrgb, shades))
    for y in range(h):
        for x in range(w):
            u, v = tau*x/w, tau*y/h
            # 两个方向都是整周期，房间边缘和跨桥处不会出现色带断口。
            level = sin(2*v + cos(2*u)) + .61*cos(3*u + sin(5*v)) + .4*sin(9*v + 3*cos(u))
            image.putpixel((x,y), palette[max(0,min(4,round(2+level)))])
    draw = ImageDraw.Draw(image)
    rng = Random(180)
    for _ in range(96):
        x, y = rng.randrange(12,w-13), rng.randrange(5,h-6)
        width = rng.randint(3,12)
        draw.line((x,y,x+width,y),rng.choice(('#265661','#2b5d64','#193a46')))
        if rng.random() < .42:
            draw.line((x-3,y+2,x+width-5,y+2),'#2c5d64')
            draw.line((x+2,y,x+width-1,y),'#34686c')
        if rng.random() < .08:
            draw.line((x,y-1,x+4,y-1),'#508483')
            draw.point((x+2,y-2),'#609893')
    image.save(path, optimize=True)


def decorate(text, biome, kind, layers, road, encode):
    """在完整的 2×2 地面上落笔。外沿、桥面、墙和障碍物不得被跨格图案盖住。"""
    ground = {c[:2] for c in layers['MapContainer/Ground/TileMapLayer']}
    # 旧桥层向岛内延伸十余格。先连续铺设整片明暗，避免在桥口附近切出矩形。
    shades, marks = ground_detail(ground, road, kind)
    for path, cells in layers.items():
        if any(part in path for part in ('/Boundary/', '/Obstack/', '/Bridge')):
            ground.difference_update(c[:2] for c in cells)
    # 只有通往桥端的几行需要避让木板，岸上延伸段仍绘制路面。
    marks = [m for m in marks if m[:2] in ground or (4 < m[0] < 75 and 4 < m[1] < 40)]
    rng = Random(kind)
    tiles = []
    for x,y in sorted(ground):
        if x%2 or y%2:
            continue
        square = {(x,y),(x+1,y),(x,y+1),(x+1,y+1)}
        if not square <= ground:
            continue
        count = len(square & road)
        if count in (2,3):
            continue
        # 不同地点使用固定种子。路旁点缀稍密，人物行进方向留白。
        if rng.random() > (0.39 if count == 4 else 0.46 if count == 1 else 0.27):
            continue
        tiles.append((x//2,y//2,0,8+rng.randrange(8),49 if count == 4 else 48,0))
    resource = f'[ext_resource type="TileSet" path="res://res/content/scenery/{biome}/{biome}_ground_tiles.tres" id="surface_detail"]'
    resource += '\n[ext_resource type="Texture2D" path="res://res/content/scenery/island_water.png" id="island_water"]'
    mark = '[node name="PixelScenery" type="Node2D"]'
    header, body = text.split(mark)
    # 各生态的地面最低为 -5，内部水洼再低一层，岛外海水必须位于两者之下。
    layer = ('[node name="IslandWater" type="Sprite2D" parent="."]\n'
             'z_index = -12\ntexture_repeat = 2\nscale = Vector2(2, 2)\n'
             'texture = ExtResource("island_water")\ncentered = false\n'
             'region_enabled = true\noffset = Vector2(-640, -360)\nregion_rect = Rect2(0, 0, 1920, 1080)\n\n'
             '[node name="SurfaceDetail" type="TileMapLayer" parent="."]\n'
             'scale = Vector2(2, 2)\ncollision_enabled = false\nnavigation_enabled = false\n'
             f'tile_map_data = PackedByteArray("{encode(tiles)}")\n'
             'tile_set = ExtResource("surface_detail")\n')
    # 地表色带先于地面小景和景物绘制，不得参与寻路与碰撞。
    for name, cells in [('PathMarks', marks), ('TerrainTone', shades)]:
        layer = (f'[node name="{name}" type="TileMapLayer" parent="."]\n'
                 'collision_enabled = false\nnavigation_enabled = false\n'
                 f'tile_map_data = PackedByteArray("{encode(cells)}")\n'
                 'tile_set = ExtResource("surface_detail")\n\n') + layer
    return header + resource + '\n\n' + mark + body.replace('texture_filter = 1\n', 'texture_filter = 1\n\n'+layer, 1)
