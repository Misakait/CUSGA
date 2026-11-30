"""沿用木生态的独立场景方案，拼合土、水、火、金48个地点。"""
from pathlib import Path
import colorsys
import json
import math
import random
import re
import sys
from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
import build_wood_samples as base
import draw_other_biomes as art
import road_shapes

ROOT = base.ROOT
MANIFEST = json.loads((ROOT / 'resources/content/content_manifest.json').read_text(encoding='utf8'))
MAPS = [m for m in MANIFEST['maps'] if m['tier'] > 1]
PALETTES = {
    'earth': ('#baa171', '#d6bb85', '#ae9062', '#ac8062', '#85765f'),
    'water': ('#7ba6a0', '#d4ceb0', '#5a9394', '#9ab9b2', '#3f7d8c'),
    'fire': ('#71646b', '#b39b83', '#5d5967', '#967064', '#b05e4e'),
    'gold': ('#7d8b78', '#c1b38b', '#657c70', '#9a9570', '#4e716c'),
}
MATERIAL_PROPS = {
    'earth': {'branch': 'dry_shrub', 'stone': 'sandstone_stack', 'earth_clay': 'clay_bank',
              'earth_bone': 'fossil_slab', 'earth_ochre': 'ochre_crag', 'earth_salt': 'salt_crust',
              'earth_quartz': 'quartz_cluster', 'earth_flint': 'flint_boulder',
              'earth_coal': 'coal_outcrop', 'earth_ore': 'iron_seam'},
    'water': {'branch': 'driftwood', 'stone': 'reef_pillar', 'water_coral': 'fan_coral',
              'water_pearl': 'pearl_clam', 'fish': 'tidal_pool', 'water_glue': 'tube_coral',
              'water_icejade': 'ice_spires', 'water_kelp': 'kelp_tuft', 'water_silk': 'silk_anemone',
              'water_silverfish': 'silverfish_pool', 'water_driftwood': 'driftwood'},
    'fire': {'branch': 'charred_log', 'stone': 'basalt_stack', 'fire_obsidian': 'obsidian_spires',
             'fire_flower': 'fire_bloom', 'fire_ash': 'ash_drift', 'fire_ember': 'ember_tree',
             'fire_crystal': 'ember_crystal', 'fire_ore': 'fire_ore', 'fire_sulfur': 'sulfur_vent',
             'fire_scale': 'scale_nest'},
    'gold': {'branch': 'copper_tree', 'stone': 'iron_pillar', 'gold_iron': 'iron_outcrop',
             'gold_copper': 'copper_boulders', 'gold_silver': 'silver_crystal',
             'gold_magnet': 'magnet_spires', 'gold_gear': 'gear_heap', 'gold_core': 'core_pedestal',
             'gold_wire': 'wire_coil', 'gold_sand': 'gold_sand'},
}
# 主体素材直接对应地点，集市和入口使用独立棚屋、石门场景。
HEROES = {
    'fossil_cliff': 'fossil_slab', 'gem_vein': 'quartz_cluster', 'karst_cave': 'cave_stalagmites',
    'meteor_crater': 'sinkhole', 'rocky_plain': 'sandstone_stack', 'stone_market': 'stone_stall',
    'boulder_maze': 'sandstone_stack', 'crystal_cave': 'quartz_cluster',
    'gravel_highland': 'broken_column', 'quicksand_vortex': 'sinkhole',
    'sandstone_canyon': 'sandstone_stack', 'gate_of_stone': 'stone_arch',
    'coral_shoal': 'fan_coral', 'crystal_river': 'reef_pillar', 'deep_sea_rift': 'sea_arch',
    'frozen_lake': 'ice_boulder', 'waterfall_cave': 'waterfall_stone',
    'abyss_sea_market': 'coral_stall', 'crystal_shoal': 'blue_shells',
    'deep_sea_undercurrent': 'kelp_tuft', 'frozen_lake_shore': 'ice_boulder',
    'shallow_reef': 'reef_pillar', 'waterfall_pool': 'waterfall_stone',
    'gate_of_surging_sea': 'sea_arch',
    'ash_plain': 'ember_tree', 'lava_riverside': 'lava_basin', 'obsidian_cliff': 'obsidian_spires',
    'sulfur_rift': 'sulfur_vent', 'volcanic_foothills': 'basalt_stack',
    'scorched_wilds_exchange': 'forge_stall', 'ash_hill': 'ember_tree',
    'geothermal_valley': 'hot_spring', 'igneous_cliff': 'basalt_stack',
    'lava_plateau': 'lava_bubbles', 'sulfur_passage': 'sulfur_vent',
    'gate_of_scorched_wilds': 'fire_arch',
    'copper_rust_forest': 'copper_tree', 'gear_wasteland': 'gear_heap',
    'golden_sand_plain': 'gold_sand', 'iron_ridge_canyon': 'iron_pillar',
    'magnetite_mine': 'magnet_spires', 'steel_dome_exchange': 'metal_stall',
    'alloy_rift_valley': 'broken_pipe', 'magnetite_hills': 'magnet_spires',
    'ore_vein_field': 'copper_boulders', 'rusted_plains': 'rusty_barrel',
    'smelting_ruins': 'furnace', 'gate_steel_dome': 'steel_arch',
}


def make_prop_scenes():
    """复用木生态的场景结构；只替换贴图、尺寸与原生动画参数。"""
    destination = ROOT / 'scenes/map_scenes/decorations/props'
    for (biome, name), spec in art.ASSETS.items():
        width, height = Image.open(ROOT / f'res/content/scenery/{biome}/{name}.png').size
        cut, angle, period = (spec[k] for k in ('cut', 'angle', 'period'))
        lines = ['[gd_scene format=3]', '',
                 f'[ext_resource type="Texture2D" path="res://res/content/scenery/{biome}/{name}.png" id="texture"]',
                 '[ext_resource type="Script" path="res://scripts/map_scripts/scenery_prop.gd" id="behavior"]', '',
                 '[sub_resource type="RectangleShape2D" id="nearby_shape"]',
                 f'size = Vector2({width + 24}, {height + 24})']
        if cut:
            radians = math.radians(angle)
            lines += ['', '[sub_resource type="Animation" id="sway"]', 'resource_name = "sway"',
                      f'length = {period}', 'loop_mode = 1', 'tracks/0/type = "value"',
                      'tracks/0/interp = 2', 'tracks/0/loop_wrap = true',
                      'tracks/0/path = NodePath("Sprite2D:rotation")', 'tracks/0/keys = {',
                      f'"times": PackedFloat32Array(0, {period/4}, {period/2}, {period*3/4}, {period}),',
                      '"transitions": PackedFloat32Array(1, 1, 1, 1, 1),', '"update": 0,',
                      f'"values": [0.0, {radians}, 0.0, {-radians}, 0.0]', '}', '',
                      '[sub_resource type="AnimationLibrary" id="animations"]',
                      '_data = {', '&"sway": SubResource("sway")', '}']
        lines += ['', f'[node name="{name.title().replace("_", "")}" type="Node2D"]',
                  'texture_filter = 1', 'script = ExtResource("behavior")']
        if spec['front']:
            lines.append('z_index = 1')
        lines += ['', '[node name="Sprite2D" type="Sprite2D" parent="."]',
                  'texture = ExtResource("texture")', 'centered = false']
        if cut:
            lines += ['texture_filter = 2', f'position = Vector2(0, {-(height-cut)})',
                      f'offset = Vector2({-width/2}, {-cut})', 'region_enabled = true',
                      f'region_rect = Rect2(0, 0, {width}, {cut})', 'region_filter_clip_enabled = true', '',
                      '[node name="Base" type="Sprite2D" parent="."]',
                      'texture = ExtResource("texture")', 'centered = false',
                      f'offset = Vector2({-width/2}, {-(height-cut)})', 'region_enabled = true',
                      f'region_rect = Rect2(0, {cut}, {width}, {height-cut})']
        else:
            lines.append(f'offset = Vector2({-width/2}, {-height})')
        lines += ['', '[node name="AnimationPlayer" type="AnimationPlayer" parent="."]']
        if cut:
            lines += ['libraries = {', '&"": SubResource("animations")', '}', 'autoplay = "sway"']
        lines += ['', '[node name="Proximity" type="Area2D" parent="."]', 'collision_layer = 0',
                  'collision_mask = 16', 'monitorable = false', '',
                  '[node name="CollisionShape2D" type="CollisionShape2D" parent="Proximity"]',
                  f'position = Vector2(0, {-height/2})', 'shape = SubResource("nearby_shape")', '',
                  '[connection signal="body_entered" from="Proximity" to="." method="_on_body_entered"]',
                  '[connection signal="body_exited" from="Proximity" to="." method="_on_body_exited"]', '']
        (destination / f'{name}.tscn').write_text('\n'.join(lines), encoding='utf8')


def rgb(value):
    return tuple(bytes.fromhex(value.lstrip('#')))


def mix(a, b, t):
    return tuple(round(x + (y-x)*t) for x, y in zip(rgb(a), rgb(b)))


def make_tiles(biome, texture_path):
    """生成16像素过渡块，边界图仅调色副本，旧图集和碰撞定义保留。"""
    dest = ROOT / f'res/content/scenery/{biome}'
    ground, path, patch, mineral, basin = PALETTES[biome]
    sheet = Image.new('RGBA', (256, 800))
    for terrain, color in enumerate((path, patch, mineral)):
        for mask in range(256):
            tile = Image.new('RGBA', (16, 16), ground if terrain == 0 else (0, 0, 0, 0))
            d = ImageDraw.Draw(tile)
            n, e, s, w, nw, ne, se, sw = [bool(mask & (1 << i)) for i in range(8)]
            inside = set()
            for y in range(16):
                for x in range(16):
                    if not n and y < 2 + int(x in (0, 1, 14, 15)): continue
                    if not s and y > 13 - int(x in (0, 1, 14, 15)): continue
                    if not w and x < 2 + int(y in (0, 1, 14, 15)): continue
                    if not e and x > 13 - int(y in (0, 1, 14, 15)): continue
                    if not nw and x+y < 4: continue
                    if not ne and 15-x+y < 4: continue
                    if not se and 30-x-y < 4: continue
                    if not sw and x+15-y < 4: continue
                    inside.add((x, y))
            for x, y in inside:
                tile.putpixel((x, y), rgb(color) + (255,))
                if (x, y-1) not in inside and y > 0: d.point((x, y), fill=mix(color, '#353d46', .12))
                if (x, y+1) not in inside and y < 15: d.point((x, y), fill=mix(color, '#eee5c2', .18))
            rng = random.Random(terrain*1000 + mask + 43)
            for k in range(4):
                x, y = rng.randint(2, 12), rng.randint(2, 13)
                if all((x+dx, y) in inside for dx in (0, 1, 2)):
                    d.line((x, y, x+1, y), fill=mix(color, '#e8deba' if k%2 else '#41484d', .12))
            sheet.alpha_composite(tile, (mask%16*16, (terrain*16+mask//16)*16))
    for row, color in ((48, ground), (49, basin)):
        for variant in range(8):
            tile = Image.new('RGBA', (16, 16), color)
            d = ImageDraw.Draw(tile)
            rng = random.Random(241+variant)
            for k in range(2):
                x, y = rng.randint(1, 12), rng.randint(2, 13)
                d.line((x, y, x+(3 if row == 49 else 1), y), fill=mix(color, '#f3e7c2', .16))
            sheet.alpha_composite(tile, (variant*16, row*16))
    sheet.save(dest / f'{biome}_ground_tiles.png')
    lines = ['[gd_resource type="TileSet" format=3]', '',
             f'[ext_resource type="Texture2D" path="res://res/content/scenery/{biome}/{biome}_ground_tiles.png" id="texture"]', '',
             '[sub_resource type="TileSetAtlasSource" id="atlas"]', 'texture = ExtResource("texture")']
    for y in range(50):
        for x in range(8 if y >= 48 else 16): lines.append(f'{x}:{y}/0 = 0')
    lines += ['', '[resource]', 'sources/0 = SubResource("atlas")', '']
    (dest / f'{biome}_ground_tiles.tres').write_text('\n'.join(lines), encoding='utf8')
    legacy = Image.open(ROOT / texture_path.removeprefix('res://')).convert('RGBA')
    # 依据原有明度保留像素边缘轮廓，只把底色统一到新地面。
    for y in range(legacy.height):
        for x in range(legacy.width):
            r, g, b, a = legacy.getpixel((x, y))
            if not a: continue
            _, sat, value = colorsys.rgb_to_hsv(r/255, g/255, b/255)
            target = path if sat < .12 and value > .75 else ground
            factor = .57 + value*.62
            legacy.putpixel((x, y), tuple(min(255, round(c*factor)) for c in rgb(target)) + (a,))
    legacy.save(dest / f'{biome}_edges_tiles.png')


def clear_site(layers, x, y):
    """用原地面和阻挡选取落脚点；完整运行验证仍由Godot负责。"""
    ground = layers['MapContainer/Ground/TileMapLayer']
    solid = layers.get('MapContainer/Boundary/TileMapLayer', set()) | layers.get('MapContainer/Obstack/TileMapLayer', set())
    foot = {(cx, cy) for cx in range((x-17)//16, (x+17)//16+1)
            for cy in range((y-15)//16, (y+22)//16+1)}
    return foot <= ground and not foot & solid


def layout(d, layers):
    biome, kind = Path(d['scene']).parts[-3], Path(d['scene']).stem
    salt = sum(map(ord, kind))
    # 八片采集地围绕十字通路，局部位置随地点变化；每片只绑定相应材料。
    slots = [(270, 251), (1000, 253), (450, 256), (790, 255),
             (270, 530), (480, 540), (798, 533), (1010, 524)]
    shift = (salt%3-1)*16
    slots = [(x+shift, y+(salt%5-2)*5) for x, y in slots]
    unused_slots = slots[len(d['resources']):]
    props, areas, patches = [], [], []
    hero = HEROES[kind]
    props.append((hero, 720 if biome != 'earth' else 675, 280, False))
    if kind in ('copper_rust_forest', 'ash_plain', 'ash_hill'):
        props += [(hero, 1072, 285, True), (hero, 195, 471, False)]
    if kind in ('waterfall_cave', 'waterfall_pool'):
        props.append(('tidal_pool', 671, 290, False))
    for i, material in enumerate(d['resources']):
        sx, sy = slots[i]
        # 某些旧地图上方有封闭空洞，依真实落脚面积调整整片景物与区域。
        candidates = [(sx+dx, sy+dy) for dx in (0, -32, 32) for dy in (0, -24, 24)]
        def capacity(point):
            x, y = point
            return sum(clear_site(layers, xx, yy) for xx in range(x-90, x+91, 16)
                       for yy in range(y-65, y+66, 16))
        cx, cy = max(candidates, key=capacity)
        if capacity((cx, cy)) < 40 and unused_slots:
            # 原空洞不能当作新地面，整片景物改放到尚未使用且完整的岸边。
            alternative = max(unused_slots, key=capacity)
            if capacity(alternative) > capacity((cx, cy)):
                cx, cy = alternative
                unused_slots.remove(alternative)
        points = [(cx-107, cy-80), (cx+91, cy-80), (cx+112, cy-43),
                  (cx+106, cy+71), (cx-95, cy+78), (cx-112, cy+33)]
        if kind == 'crystal_river' and material == 'water_kelp':
            # 晶河下岸被原有水洞切碎；海藻改为上岸的连续藻带，不填平水洞。
            cx, cy = 342, 248
            points = [(174, 171), (493, 171), (541, 214), (527, 324), (177, 324)]
        areas.append(('Material'+str(i+1), [material], points))
        patches.append((cx, cy, 116, 83))
        prop = MATERIAL_PROPS[biome][material]
        for offset, flip in (((-42, -15), False), ((48, 37), True)):
            x, y = cx+offset[0], cy+offset[1]
            # 景物的脚也落在原地面上，避免半块岩石漂到岛外或空洞里。
            choices = [(x+dx, y+dy) for dx in (0, -16, 16, -32, 32) for dy in (0, -16, 16)]
            valid = [p for p in choices if clear_site(layers, *p)]
            if valid: props.append((prop, *valid[0], flip))
    filler = {'earth': 'tumble_grass', 'water': 'sea_grass', 'fire': 'cinder_grass', 'gold': 'cable_reeds'}[biome]
    accent = {'earth': 'broken_column', 'water': 'blue_shells', 'fire': 'lava_basin', 'gold': 'broken_pipe'}[biome]
    for i, (x, y) in enumerate([(176, 253), (384, 180), (527, 288), (849, 183), (1100, 301),
                                (182, 492), (367, 588), (544, 464), (741, 589), (1081, 577)]):
        x += shift
        if clear_site(layers, x, y): props.append((filler, x, y, bool(i%2)))
    for x, y in ((420, 204), (903, 300), (914, 572)):
        if clear_site(layers, x, y): props.append((accent, x, y, bool(x%2)))
    # 每生态16件素材都在相应主题地点使用，保持池、石、草分别独立。
    return props, areas, patches


def scenery_text(props, areas):
    names = list(dict.fromkeys(p[0] for p in props))
    lines = ['[gd_scene format=3]', '']
    for name in names:
        lines.append(f'[ext_resource type="PackedScene" path="res://scenes/map_scenes/decorations/props/{name}.tscn" id="{name}"]')
    lines += ['', '[node name="PixelScenery" type="Node2D"]', 'texture_filter = 1']
    for i, (name, x, y, flip) in enumerate(props):
        lines += ['', f'[node name="Prop{i+1}" parent="." instance=ExtResource("{name}")]',
                  f'position = Vector2({x}, {y})', f'scale = Vector2({-2 if flip else 2}, 2)']
    lines += ['', '[node name="ResourceAreas" type="Node2D" parent="."]', 'visible = false']
    for name, materials, points in areas:
        lines += ['', f'[node name="{name}" type="Polygon2D" parent="ResourceAreas"]',
                  'polygon = PackedVector2Array('+', '.join(str(v) for p in points for v in p)+')',
                  'color = Color(0.6, 0.8, 0.6, 0.3)',
                  'metadata/materials = ['+', '.join('"'+m+'"' for m in materials)+']']
    return '\n'.join(lines)+'\n'


def build_room(d):
    target = ROOT / d['scene']
    biome, kind = target.parts[-3], target.stem
    text = target.read_text(encoding='utf8')
    layers = base.read_layers(text)
    grid = {p: {(c[0], c[1]) for c in cells} for p, cells in layers.items()}
    ground = grid['MapContainer/Ground/TileMapLayer']
    props, areas, patches = layout(d, grid)
    (ROOT / f'scenes/map_scenes/decorations/{kind}_pixel.tscn').write_text(scenery_text(props, areas), encoding='utf8')
    up = grid['MapContainer/BridgeContainer/UpBridge']
    left = grid['MapContainer/BridgeContainer/LeftBridge']
    vertical = round((min(x for x,y in up)+max(x for x,y in up)+1)*8)
    horizontal = round((min(y for x,y in left)+max(y for x,y in left)+1)*8)
    road_cells,road_style=road_shapes.build(kind,ground,layers,scenery_text(props,areas))
    groups = [set(), set(), set()]
    for x, y in ground:
        wx, wy = x*16+8, y*16+8
        if (x,y) in road_cells: groups[0].add((x,y))
        else:
            for index, patch in enumerate(patches):
                if base.patch(wx, wy, [patch]):
                    groups[2 if index%3 == 2 else 1].add((x,y))
                    break
    surface = []
    for terrain, points in enumerate(groups):
        for x,y in sorted(points):
            mask = sum(1 << i for i,(dx,dy) in enumerate(base.NEIGHBORS) if (x+dx,y+dy) in points)
            surface.append((x,y,0,mask%16,terrain*16+mask//16,0))
    def replace_layer(name, parent, cells, extra=''):
        nonlocal text
        pattern = r'(\[node name="'+name+r'"[^\n]*parent="'+parent+r'"[^\n]*\]\n)(.*?)(?=\n\[|\Z)'
        text = re.sub(pattern, lambda m: m[1]+extra+'tile_map_data = PackedByteArray("'+base.encode(cells)+'")\n'
                      'tile_set = ExtResource("biome_tiles")\n', text, flags=re.S)
    replace_layer('TileMapLayer', 'MapContainer/Ground', [(x,y,0,(x*13+y*7)%8,48,0) for x,y in sorted(ground)])
    replace_layer('TileMapLayer2', 'MapContainer/Ground', surface, 'metadata/road_style = "'+road_style+'"\n')
    surface_by_cell={(c[0],c[1]):c for c in surface}
    for path in layers:
        if path.startswith('MapContainer/Ground/') and path.rsplit('/',1)[1] not in ('TileMapLayer','TileMapLayer2','WaterBasin'):
            pattern = r'(\[node name="'+path.rsplit('/',1)[1]+r'"[^\n]*parent="MapContainer/Ground"[^\n]*\]\n)(?!visible = false)'
            text = re.sub(pattern, r'\1visible = false\n', text)
    for path, cells in layers.items():
        if not path.startswith('MapContainer/BridgeContainer/'): continue
        is_vertical = path.endswith(('UpBridge', 'DownBridge'))
        center = vertical if is_vertical else horizontal
        road = {(x,y) for x,y,*_ in cells if abs((x*16+8 if is_vertical else y*16+8)-center) <= 27}
        joined = road | groups[0]
        data = []
        for x,y,*_ in cells:
            if (x,y) in ground:
                data.append(surface_by_cell.get((x,y),(x,y,0,(x*13+y*7)%8,48,0)))
            elif (x,y) in road:
                mask = sum(1 << i for i,(dx,dy) in enumerate(base.NEIGHBORS) if (x+dx,y+dy) in joined)
                data.append((x,y,0,mask%16,mask//16,0))
            else: data.append((x,y,0,(x*13+y*7)%8,48,0))
        replace_layer(path.rsplit('/',1)[1], 'MapContainer/BridgeContainer', data)
    holes = base.enclosed_holes(ground)
    if holes and '[node name="WaterBasin"' not in text:
        node = '[node name="WaterBasin" type="TileMapLayer" parent="MapContainer/Ground"]\nz_index = -1\n'
        node += 'tile_map_data = PackedByteArray("'+base.encode([(x,y,0,(x*13+y*7)%8,49,0) for x,y in sorted(holes)])+'")\n'
        node += 'tile_set = ExtResource("biome_tiles")\n\n'
        text = text.replace('[node name="Obstack"', node+'[node name="Obstack"',1)
    # 原装饰停显，避免新旧两批物件重叠；原文件、瓦片和实体碰撞均保留。
    text = re.sub(r'(\[node name="Decorations"[^\n]*\]\n)(?!visible = false)', r'\1visible = false\n', text)
    # 地点名已有正式入场提示，停显旧地图中央的调试文字，保持与木生态一致。
    text = re.sub(r'(\[node name="Label" type="Label" parent="\."[^\n]*\]\n)(?!visible = false)',
                  r'\1visible = false\n', text)
    source = {'earth':'res://res/UI/生态图集/土-生态/土-生态-地形瓦片.png',
              'water':'res://res/UI/生态图集/水-生态/水-生态.png',
              'fire':'res://res/UI/生态图集/火-生态/火-生态.png',
              'gold':'res://res/UI/生态图集/金-生态/金-生态.png'}[biome]
    text = re.sub(r'\[ext_resource type="Texture2D"[^\n]*path="'+re.escape(source)+r'"[^\n]*id="([^"]+)"\]',
                  lambda m: f'[ext_resource type="Texture2D" path="res://res/content/scenery/{biome}/{biome}_edges_tiles.png" id="{m[1]}"]', text)
    if 'id="biome_tiles"' not in text:
        refs = f'[ext_resource type="TileSet" path="res://res/content/scenery/{biome}/{biome}_ground_tiles.tres" id="biome_tiles"]\n\n'
        refs += f'[ext_resource type="PackedScene" path="res://scenes/map_scenes/decorations/{kind}_pixel.tscn" id="pixel_scenery"]\n\n'
        text = text.replace('[sub_resource',refs+'[sub_resource',1)
        text += '\n[node name="PixelScenery" parent="MapContainer" instance=ExtResource("pixel_scenery")]\n'
    after = base.read_layers(text)
    # 重建美术不能改变可走格子、桥口或任何原碰撞数据。
    assert {(c[0],c[1]) for c in after['MapContainer/Ground/TileMapLayer']} == ground
    for path, cells in layers.items():
        if any(key in path for key in ('/Boundary/', '/Obstack/', '/BridgeBoundary/', '/BridgeWithBoundary/')):
            assert after[path] == cells, (kind, path)
        if '/BridgeContainer/' in path:
            assert {(c[0],c[1]) for c in after[path]} == grid[path], (kind,path)
    target.write_text(text, encoding='utf8', newline='\n')
    return {p[0] for p in props}


def main():
    art.main()
    make_prop_scenes()
    for biome in PALETTES:
        sample = next(m for m in MAPS if Path(m['scene']).parts[-3] == biome)
        text = (ROOT / sample['scene']).read_text(encoding='utf8')
        # 重复重建仍从原始生态图集取色，避免调色副本被反复处理。
        original = {'earth':'res://res/UI/生态图集/土-生态/土-生态-地形瓦片.png',
                    'water':'res://res/UI/生态图集/水-生态/水-生态.png',
                    'fire':'res://res/UI/生态图集/火-生态/火-生态.png',
                    'gold':'res://res/UI/生态图集/金-生态/金-生态.png'}[biome]
        make_tiles(biome, original)
    used = set()
    for d in MAPS:
        used |= build_room(d)
    missing = {name for biome,name in art.ASSETS} - used
    assert not missing, missing
    print('四生态接入完成：64个独立景物场景，48张地图；原地图通行结构检查通过')


if __name__ == '__main__':
    main()
