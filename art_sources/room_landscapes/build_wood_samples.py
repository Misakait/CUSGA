"""以原有房间地面和桥口为边界，手工铺设两张原生瓦片样板。"""
from pathlib import Path
import base64
import colorsys
import math
import random
import re
import struct
import sys
from PIL import Image, ImageDraw

# 源稿目录交付可编辑素材，避免重建时混入本机的Python缓存。
sys.dont_write_bytecode = True
import draw_pixel_scenery as sprites
import draw_wood_expansion as expansion
import road_shapes

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "res/content/scenery/wood"
SCENES = ROOT / "scenes/map_scenes/map_env/wood/main"
NEIGHBORS = [(0,-1),(1,0),(0,1),(-1,0),(-1,-1),(1,-1),(1,1),(-1,1)]


def make_tiles():
    """只画可复用的16像素小块，不生成整张地图贴图。"""
    sheet = Image.new("RGBA", (256, 800))
    palettes = [("#c4a16b", "#b18d5e", "#ddbd83"),
                ("#558b43", "#4e8340", "#609649"),
                ("#8c9951", "#7b8949", "#b0b162")]
    for terrain, (base, shade, light) in enumerate(palettes):
        for mask in range(256):
            tile = Image.new("RGBA", (16,16), "#629746" if terrain == 0 else (0,0,0,0))
            d = ImageDraw.Draw(tile)
            north,east,south,west,nw,ne,se,sw = [bool(mask & (1<<i)) for i in range(8)]
            inside = set()
            for y in range(16):
                for x in range(16):
                    if not north and y < 2 + (1 if x in (0,1,14,15) else 0): continue
                    if not south and y > 13 - (1 if x in (0,1,14,15) else 0): continue
                    if not west and x < 2 + (1 if y in (0,1,14,15) else 0): continue
                    if not east and x > 13 - (1 if y in (0,1,14,15) else 0): continue
                    if not nw and x+y < 4: continue
                    if not ne and (15-x)+y < 4: continue
                    if not se and (15-x)+(15-y) < 4: continue
                    if not sw and x+(15-y) < 4: continue
                    inside.add((x,y))
            for x,y in inside:
                tile.putpixel((x,y), tuple(int(base[i:i+2],16) for i in (1,3,5))+(255,))
                if (x,y-1) not in inside and y > 0: d.point((x,y), fill=shade)
                if (x,y+1) not in inside and y < 15: d.point((x,y), fill=light)
            rng = random.Random(117+terrain*300+mask)
            for k in range(4 if terrain == 0 else 7):
                x,y=rng.randint(2,12),rng.randint(2,13)
                if all((x+dx,y) in inside for dx in (0,1,2)):
                    d.line((x,y,x+1,y), fill=light if k%3 else shade)
                    if terrain == 2: d.point((x+1,y-1), fill=light)
            sheet.alpha_composite(tile, ((mask%16)*16, (terrain*16+mask//16)*16))
    for v in range(8):
        tile=Image.new("RGBA", (16,16), "#629746")
        d=ImageDraw.Draw(tile)
        rng=random.Random(150+v)
        for k in range(2):
            x,y=rng.randint(1,13),rng.randint(1,13)
            d.line((x,y,x+1,y), fill="#69a04b" if k%2 else "#5b9043")
        if v%3 == 0:
            d.line((9,11,9,9), fill="#79ab50")
            d.point((8,10),fill="#79ab50")
        sheet.alpha_composite(tile,(v*16,768))
        water=Image.new("RGBA",(16,16),'#4b9685')
        wd=ImageDraw.Draw(water)
        if v in [0,3,7]:
            wd.line((3,7,8,7),fill='#76b6a1')
            wd.point((9,6),fill='#76b6a1')
        sheet.alpha_composite(water,(v*16,784))
    sheet.save(ART/"wood_ground_tiles.png")
    lines=['[gd_resource type="TileSet" format=3]', '',
           '[ext_resource type="Texture2D" path="res://res/content/scenery/wood/wood_ground_tiles.png" id="texture"]', '',
           '[sub_resource type="TileSetAtlasSource" id="atlas"]', 'texture = ExtResource("texture")']
    for y in range(50):
        for x in range(8 if y >= 48 else 16):
            lines.append(f'{x}:{y}/0 = 0')
    lines += ['', '[resource]', 'sources/0 = SubResource("atlas")', '']
    (ART/"wood_ground_tiles.tres").write_text('\n'.join(lines), encoding='utf8')
    # 桥口和外轮廓沿用既有图集的形状与碰撞，只生成样板专用配色副本。
    legacy=Image.open(ROOT/"res/UI/尘世原.png").convert("RGBA")
    for y in range(legacy.height):
        for x in range(legacy.width):
            r,g,b,a=legacy.getpixel((x,y))
            if a == 0: continue
            h,s,v=colorsys.rgb_to_hsv(r/255,g/255,b/255)
            if .18 < h < .43 and s > .35:
                # 保留原边缘草叶的明暗，但与新草地的主体色对齐。
                ratio=(v-.64)*.65
                rgb=tuple(max(0,min(255,round(c*(1+ratio)))) for c in (98,151,70))
                legacy.putpixel((x,y),rgb+(a,))
            elif .055 < h < .16 and s > .25 and v > .4:
                ratio=(v-.85)*.7
                rgb=tuple(max(0,min(255,round(c*(1+ratio)))) for c in (196,161,107))
                legacy.putpixel((x,y),rgb+(a,))
    legacy.save(ART/"wood_edges_tiles.png")


def read_layers(text):
    result={}
    for n,p,b in re.findall(r'\[node name="([^"]+)"[^\n]*parent="([^"]+)"[^\n]*\]\n(.*?)(?=\n\[|\Z)',text,re.S):
        m=re.search(r'tile_map_data = PackedByteArray\("([^"]+)"\)',b)
        if m:
            raw=base64.b64decode(m[1])
            result[p+'/'+n]=list(struct.iter_unpack('<hhhhhh',raw[2:]))
    return result


def encode(cells):
    return base64.b64encode(b'\0\0'+b''.join(struct.pack('<hhhhhh',*c) for c in cells)).decode()


def distance_to_path(x,y,points):
    distances=[]
    for (ax,ay),(bx,by) in zip(points,points[1:]):
        dx,dy=bx-ax,by-ay
        t=max(0,min(1,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)))
        distances.append(math.hypot(x-ax-t*dx,y-ay-t*dy))
    return min(distances)


def patch(x,y,ellipses):
    return any(((x-cx)/rx)**2+((y-cy)/ry)**2 < 1+.07*math.sin(x*.05+y*.03) for cx,cy,rx,ry in ellipses)


def terrain_cells(ground,kind):
    if kind == 'ancient_tree':
        litter=[(433,292,125,63),(380,259,92,45)]
        moss=[(266,486,128,70),(466,525,103,59),(938,463,140,110),(860,207,122,61),
              (220,247,120,80),(1060,282,64,70)]
    else:
        litter=[(320,306,120,59),(523,234,108,55),(881,461,121,66),(480,505,142,59),(1080,423,90,65)]
        moss=[(275,236,136,100),(530,170,145,85),(891,243,145,99),(463,545,143,75),
              (920,531,152,87),(237,492,93,61),(1020,297,85,59)]
    groups=[set(),set(),set()]
    for x,y in ground:
        wx,wy=x*16+8,y*16+8
        if patch(wx,wy,litter): groups[2].add((x,y))
        elif patch(wx,wy,moss): groups[1].add((x,y))
    result=[]
    for kind,cells in enumerate(groups):
        for x,y in sorted(cells):
            mask=sum(1<<i for i,(dx,dy) in enumerate(NEIGHBORS) if (x+dx,y+dy) in cells)
            result.append((x,y,0,mask%16,kind*16+mask//16,0))
    return result


def make_prop_scenes():
    """每张贴图有自己的场景，动画和靠近区域可直接在Godot编辑。"""
    destination=ROOT/'scenes/map_scenes/decorations/props'
    destination.mkdir(exist_ok=True)
    # 截线以下的根部独立显示，动画只转动上方Sprite2D，不挪动碰撞与资源区域。
    moving={'ancient_tree':(102,0.25,4.0),'young_tree':(50,0.45,3.8),
            'bamboo':(75,0.8,3.6),'berry_bush':(28,0.45,3.4),
            'fiber_grass':(30,1.3,3.0),'grass_tuft':(13,1.8,2.8),'small_flower':(17,1.8,3.2)}
    names=['ancient_tree','young_tree','grass_tuft','berry_bush','bamboo','moss_rock',
           'fiber_grass','tree_roots','fallen_branch','fallen_leaves','small_flower']
    names += list(expansion.ASSETS)
    for name,(_,_,cut,angle,period) in expansion.ASSETS.items():
        if cut:moving[name]=(cut,angle,period)
    for name in names:
        width,height=Image.open(ART/(name+'.png')).size
        lines=['[gd_scene format=3]', '',
               f'[ext_resource type="Texture2D" path="res://res/content/scenery/wood/{name}.png" id="texture"]',
               '[ext_resource type="Script" path="res://scripts/map_scripts/scenery_prop.gd" id="behavior"]', '',
               '[sub_resource type="RectangleShape2D" id="nearby_shape"]',
               f'size = Vector2({width+24}, {height+24})']
        if name in moving:
            cut,angle,period=moving[name]
            radians=math.radians(angle)
            lines += ['', '[sub_resource type="Animation" id="sway"]', 'resource_name = "sway"',
                      f'length = {period}', 'loop_mode = 1', 'tracks/0/type = "value"',
                      'tracks/0/interp = 2', 'tracks/0/loop_wrap = true',
                      'tracks/0/path = NodePath("Sprite2D:rotation")',
                      'tracks/0/keys = {',
                      f'"times": PackedFloat32Array(0, {period/4}, {period/2}, {period*3/4}, {period}),',
                      '"transitions": PackedFloat32Array(1, 1, 1, 1, 1),',
                      '"update": 0,',f'"values": [0.0, {radians}, 0.0, {-radians}, 0.0]', '}', '',
                      '[sub_resource type="AnimationLibrary" id="animations"]',
                      '_data = {', '&"sway": SubResource("sway")', '}']
        lines += ['', f'[node name="{name.title().replace("_", "")}" type="Node2D"]',
                  'texture_filter = 1', 'script = ExtResource("behavior")']
        if name in ['ancient_tree','young_tree','bamboo','berry_bush','fiber_grass','moss_rock',
                    'birch_tree','willow_tree','flowering_tree','spruce_tree','leaf_bush',
                    'cattails','honey_hive','fallen_log','hollow_stump','root_arch','market_stall','spirit_stone']:
            lines.append('z_index = 1')
        lines += ['', '[node name="Sprite2D" type="Sprite2D" parent="."]',
                  'texture = ExtResource("texture")', 'centered = false']
        if name in moving:
            cut,_,_=moving[name]
            lines += ['texture_filter = 2',f'position = Vector2(0, {-(height-cut)})',
                      f'offset = Vector2({-width/2}, {-cut})', 'region_enabled = true',
                      f'region_rect = Rect2(0, 0, {width}, {cut})', 'region_filter_clip_enabled = true', '',
                      '[node name="Base" type="Sprite2D" parent="."]',
                      'texture = ExtResource("texture")', 'centered = false',
                      f'offset = Vector2({-width/2}, {-(height-cut)})', 'region_enabled = true',
                      f'region_rect = Rect2(0, {cut}, {width}, {height-cut})']
        else:
            lines.append(f'offset = Vector2({-width/2}, {-height})')
        lines += ['', '[node name="AnimationPlayer" type="AnimationPlayer" parent="."]']
        if name in moving:
            lines += ['libraries = {', '&"": SubResource("animations")', '}', 'autoplay = "sway"']
        lines += ['', '[node name="Proximity" type="Area2D" parent="."]',
                  'collision_layer = 0', 'collision_mask = 16', 'monitorable = false', '',
                  '[node name="CollisionShape2D" type="CollisionShape2D" parent="Proximity"]',
                  f'position = Vector2(0, {-height/2})', 'shape = SubResource("nearby_shape")', '',
                  '[connection signal="body_entered" from="Proximity" to="." method="_on_body_entered"]',
                  '[connection signal="body_exited" from="Proximity" to="." method="_on_body_exited"]', '']
        (destination/(name+'.tscn')).write_text('\n'.join(lines),encoding='utf8')


def place_scenery(kind):
    assets={'tree':'ancient_tree','young':'young_tree','grass':'grass_tuft','berry':'berry_bush',
            'bamboo':'bamboo','rock':'moss_rock','fiber':'fiber_grass','roots':'tree_roots',
            'branch':'fallen_branch','leaves':'fallen_leaves','flower':'small_flower'}
    lines=['[gd_scene format=3]', '']
    for key,name in assets.items():
        lines.append(f'[ext_resource type="PackedScene" path="res://scenes/map_scenes/decorations/props/{name}.tscn" id="{key}"]')
    lines += ['', '[node name="PixelScenery" type="Node2D"]', 'texture_filter = 1']
    count=0
    def put(key,x,y,flip=False):
        nonlocal count
        count+=1
        lines.extend(['', f'[node name="{assets[key].title().replace("_","")}{count}" parent="." instance=ExtResource("{key}")]',
                      f'position = Vector2({x}, {y})', f'scale = Vector2({-2 if flip else 2}, 2)'])
    if kind == 'ancient_tree':
        put('roots',434,349);put('tree',434,314)
        for x,y in [(207,270),(995,218),(176,491)]: put('young',x,y,x>500)
        for x,y in [(811,227),(934,254),(1015,286)]:put('rock',x,y,x>900)
        for x,y in [(263,484),(348,476),(296,538)]:put('berry',x,y,x>300)
        for x,y in [(425,531),(485,553),(531,518)]:put('fiber',x,y,x>450)
        for x,y in [(865,472),(956,511),(1005,467)]:put('bamboo',x,y,x>900)
        branches=[(330,308),(508,303),(390,360),(245,310)]
        leaves=[(320,278),(530,270),(482,330),(374,306),(543,305),(427,350),(902,510)]
        grasses=[(220,230),(270,270),(249,306),(555,274),(314,243),(793,247),(853,285),
                 (965,295),(1040,280),(1053,478),(827,486),(896,548),(234,447),(215,513),
                 (355,552),(391,547),(552,530),(465,580),(731,513),(767,200),(323,564),
                 (690,216),(1050,402),(301,180),(757,454),(1094,343),(333,420)]
        flowers=[(250,519),(371,521),(550,555),(782,268),(897,291),(1041,510),(730,478)]
        areas=[('TreeRoots',['branch','wood_bark','wood_resin'],[(287,264),(355,250),(399,278),(474,278),(514,253),(581,267),(595,390),(295,392)]),
               ('TreeLeft',['branch','wood_bark','wood_resin'],[(141,241),(272,237),(300,282),(287,327),(144,327)]),
               ('RockBand',['stone'],[(751,184),(916,184),(1048,239),(1048,308),(796,308),(752,265)]),
               ('BerryBushes',['berry','leaf'],[(211,430),(356,425),(391,465),(381,563),(218,563),(201,501)]),
               ('FiberGrass',['wood_fiber'],[(388,462),(534,460),(578,511),(560,585),(386,580)]),
               ('BambooGrove',['wood_bamboo'],[(805,400),(1017,400),(1054,451),(1037,555),(819,555),(788,486)])]
        solids=[('AncientTrunk',[(414,242),(449,242),(456,284),(478,310),(443,318),(424,305),(403,313),(410,285)])]
    else:
        for x,y in [(230,276),(303,261),(375,293),(453,213),(528,198),(595,227),
                    (810,273),(879,256),(963,289),(385,559),(470,535),(535,576),
                    (848,538),(933,557),(1006,525)]:put('bamboo',x,y,(x//64)%2==0)
        put('young',331,330);put('young',1092,423,True)
        for x,y in [(752,186),(1040,458),(1073,492)]:put('rock',x,y,x>900)
        for x,y in [(212,499),(282,526)]:put('berry',x,y,x>250)
        for x,y in [(1009,331),(1066,314),(713,539),(759,566)]:put('fiber',x,y,x>1030)
        branches=[(387,326),(427,305),(1040,421)]
        leaves=[(285,302),(521,241),(913,298),(907,477),(454,526),(1012,542),(578,222)]
        grasses=[(202,246),(284,220),(405,286),(474,173),(583,173),(617,234),(791,223),(878,209),
                 (985,255),(1012,301),(1096,326),(1087,462),(1047,520),(814,519),(866,570),
                 (763,583),(696,568),(514,594),(435,588),(358,546),(315,514),(193,527),
                 (203,461),(790,448),(433,267),(836,452),(980,570)]
        flowers=[(194,488),(309,537),(723,586),(1053,346),(780,192),(410,543)]
        areas=[('TreeRoots',['branch','wood_bark'],[(261,265),(408,263),(463,303),(450,354),(265,355)]),
               ('TreeRight',['branch','wood_bark'],[(992,378),(1118,375),(1145,423),(1122,471),(988,472)]),
               ('RockBand',['stone'],[(688,143),(826,143),(841,219),(682,226)]),
               ('RockLower',['stone'],[(987,432),(1125,432),(1135,510),(986,518)]),
               ('BerryBushes',['berry','leaf'],[(177,438),(302,438),(337,484),(323,562),(181,562)]),
               ('FiberGrass',['wood_fiber'],[(942,268),(1107,268),(1115,342),(943,345)]),
               ('FiberLower',['wood_fiber'],[(659,498),(789,496),(811,587),(665,593)]),
               ('BambooGrove',['wood_bamboo'],[(423,143),(601,143),(645,202),(637,262),(445,273),(411,230)]),
               ('BambooLower',['wood_bamboo'],[(787,462),(1020,463),(1042,514),(1022,581),(786,581)])]
        solids=[]
    for x,y in branches:put('branch',x,y)
    for x,y in leaves:put('leaves',x,y,x%3==0)
    for x,y in grasses:put('grass',x,y,x%3==0)
    for x,y in flowers:put('flower',x,y)
    lines += ['', '[node name="ResourceAreas" type="Node2D" parent="."]', 'visible = false']
    for name,materials,points in areas:
        flat=', '.join(str(v) for pt in points for v in pt)
        lines += ['', f'[node name="{name}" type="Polygon2D" parent="ResourceAreas"]',
                  f'polygon = PackedVector2Array({flat})', 'color = Color(0.9, 0.75, 0.3, 0.3)',
                  'metadata/materials = ['+', '.join('"'+m+'"' for m in materials)+']']
    lines += ['', '[node name="ArtSolids" type="StaticBody2D" parent="."]', 'collision_layer = 32', 'collision_mask = 16']
    for name,points in solids:
        lines += ['', f'[node name="{name}" type="CollisionPolygon2D" parent="ArtSolids"]',
                  'polygon = PackedVector2Array('+', '.join(str(v) for pt in points for v in pt)+')']
    target=ROOT/f'scenes/map_scenes/decorations/{kind}_pixel.tscn'
    target.write_text('\n'.join(lines)+'\n', encoding='utf8')


def enclosed_holes(ground):
    """只填原地面内部封闭的空洞，不延伸岛屿外形或增加可通行地面。"""
    xs,ys=zip(*ground)
    x0,x1,y0,y1=min(xs),max(xs),min(ys),max(ys)
    void={(x,y) for x in range(x0,x1+1) for y in range(y0,y1+1) if (x,y) not in ground}
    pending=[p for p in void if p[0] in [x0,x1] or p[1] in [y0,y1]]
    outside=set(pending)
    while pending:
        x,y=pending.pop()
        for dx,dy in NEIGHBORS[:4]:
            point=(x+dx,y+dy)
            if point in void and point not in outside:
                outside.add(point);pending.append(point)
    return void-outside


def build_room(kind, surface_cells=None):
    target=next(SCENES.parent.rglob(kind+'.tscn'))
    text=target.read_text(encoding='utf8')
    layers=read_layers(text)
    ground={(c[0],c[1]) for c in layers['MapContainer/Ground/TileMapLayer']}
    base=[(x,y,0,(x*13+y*7)%8,48,0) for x,y in sorted(ground)]
    surfaces=terrain_cells(ground,kind) if surface_cells is None else surface_cells
    scenery=(ROOT/f'scenes/map_scenes/decorations/{kind}_pixel.tscn').read_text(encoding='utf8')
    road,style=road_shapes.build(kind,ground,layers,scenery)
    # 资源地与落叶地继续沿用既有范围，只替换道路覆盖到的瓦片。
    surfaces=[c for c in surfaces if c[4]>=16 and (c[0],c[1]) not in road]+road_shapes.tiles(road)
    surface_by_cell={(c[0],c[1]):c for c in surfaces}
    for name,data in [('TileMapLayer',base),('TileMapLayer2',surfaces)]:
        pattern=r'(\[node name="'+name+r'"[^\n]*parent="MapContainer/Ground"[^\n]*\]\n)(.*?)(?=\n\[|\Z)'
        body='tile_map_data = PackedByteArray("'+encode(data)+'")\ntile_set = ExtResource("wood_tiles")\n'
        if name=='TileMapLayer2':body+='metadata/road_style = "'+style+'"\n'
        text=re.sub(pattern,lambda m:m[1]+body,text,flags=re.S)
    holes=enclosed_holes(ground)
    if holes:
        water=[(x,y,0,(x*13+y*7)%8,49,0) for x,y in sorted(holes)]
        body='z_index = -1\ntile_map_data = PackedByteArray("'+encode(water)+'")\ntile_set = ExtResource("wood_tiles")\n'
        pattern=r'(\[node name="WaterBasin"[^\n]*parent="MapContainer/Ground"[^\n]*\]\n)(.*?)(?=\n\[|\Z)'
        if re.search(pattern,text,re.S):text=re.sub(pattern,lambda m:m[1]+body,text,flags=re.S)
        else:
            node='[node name="WaterBasin" type="TileMapLayer" parent="MapContainer/Ground"]\n'+body+'\n'
            text=text.replace('[node name="BridgeWithBoundary"',node+'[node name="BridgeWithBoundary"',1)
    # 桥的结构与方向开关不变，将宽路重铺为与室内一致的小路和草肩。
    for path,cells in layers.items():
        if not path.startswith('MapContainer/BridgeContainer/'): continue
        vertical=path.endswith(('UpBridge','DownBridge'))
        road={(x,y) for x,y,*_ in cells if abs((x*16+8 if vertical else y*16+8)-(592 if vertical else 352))<=28}
        combined=road|{(x,y) for x,y,_,_,ay,_ in surfaces if ay<16}
        data=[]
        for x,y,*_ in cells:
            if (x,y) in ground:
                data.append(surface_by_cell.get((x,y),(x,y,0,(x*13+y*7)%8,48,0)))
            elif (x,y) in road:
                mask=sum(1<<i for i,(dx,dy) in enumerate(NEIGHBORS) if (x+dx,y+dy) in combined)
                data.append((x,y,0,mask%16,mask//16,0))
            else:data.append((x,y,0,(x*13+y*7)%8,48,0))
        name=path.rsplit('/',1)[1]
        pattern=r'(\[node name="'+name+r'"[^\n]*parent="MapContainer/BridgeContainer"[^\n]*\]\n)(.*?)(?=\n\[|\Z)'
        text=re.sub(pattern,lambda m:m[1]+'tile_map_data = PackedByteArray("'+encode(data)+'")\ntile_set = ExtResource("wood_tiles")\n',text,flags=re.S)
    text=re.sub(r'\[ext_resource type="Texture2D"[^\n]*path="res://res/UI/尘世原.png"([^\n]*)\]',
                r'[ext_resource type="Texture2D" path="res://res/content/scenery/wood/wood_edges_tiles.png"\1]',text)
    if 'id="wood_tiles"' not in text:
        insert='[ext_resource type="TileSet" path="res://res/content/scenery/wood/wood_ground_tiles.tres" id="wood_tiles"]\n'
        text=text.replace('[sub_resource',insert+'\n[sub_resource',1)
    if 'id="pixel_scenery"' not in text:
        text=text.replace('[sub_resource',f'[ext_resource type="PackedScene" path="res://scenes/map_scenes/decorations/{kind}_pixel.tscn" id="pixel_scenery"]\n\n[sub_resource',1)
    if '[node name="PixelScenery"' not in text:
        text+='\n[node name="PixelScenery" parent="MapContainer" instance=ExtResource("pixel_scenery")]\n'
    # 所有原有碰撞瓦片、地面格子和四向桥口均保留；只替换专用地面美术。
    target.write_text(text,encoding='utf8',newline='\n')
    print(kind,'ground',len(base),'surface',len(surfaces))


def main():
    sprites.main()
    expansion.main()
    make_tiles()
    make_prop_scenes()
    for kind in ['ancient_tree','spirit_bamboo_path']:
        place_scenery(kind)
        build_room(kind)


if __name__ == '__main__':
    main()
