"""按正式房间的岸线和四向开关铺设栈桥，外观不参与物理碰撞。"""
from random import Random
import re
from PIL import Image, ImageDraw, ImageColor


def clear_old_blocks(text):
    """保留固定节点路径，移除旧障碍格。寻路和采集也必须读到空图层。"""
    pattern = r'(\[node name="TileMapLayer" [^\n]*parent="MapContainer/Obstack"[^\n]*\]\n)([^\[]*)'
    def clear(match):
        body = re.sub(r'^(tile_map_data|collision_enabled|navigation_enabled|visible) = .*\n', '', match[2], flags=re.M)
        return match[1]+'visible = false\ncollision_enabled = false\nnavigation_enabled = false\n'+body
    return re.sub(pattern, clear, text)


def _plank(variant, edge):
    """横向长板，外侧两格增加封边木梁、铆钉和麻绳。"""
    im = Image.new('RGBA', (16,16), '#4b3330')
    d = ImageDraw.Draw(im)
    rng = Random(variant+391)
    for y in (0,8):
        d.rectangle((0,y,15,y+6), rng.choice(('#ac6942','#b97846','#bd8050','#a96641')))
        d.line((0,y,15,y),'#e4ad65')
        d.line((0,y+6,15,y+6),'#82472f')
        for i in range(3):
            x = rng.randrange(15)
            v = y+rng.randint(2,5)
            d.line((x,v,x+rng.randint(1,6),v),rng.choice(('#c88c54','#965335')))
    if edge:
        d.rectangle((0,0,6,15),'#3a2c2b')
        d.rectangle((1,0,4,15),'#915234')
        d.line((1,0,1,15),'#e6ab63')
        for y in (2,10):
            d.rectangle((8,y,9,y+1),'#59362b')
            d.point((8,y),'#f2c87a')
        if variant % 2 == 0:
            d.rectangle((0,2,8,12),'#39282a')
            d.rectangle((1,3,7,10),'#b97241')
            d.rectangle((2,4,6,8),'#edb664')
            d.line((3,6,5,6),'#b47241')
            d.line((0,11,7,11),'#f1d287')
    return im


def paint_bridge(sheet, ground):
    """在扩展图集的第 16～17 行绘制木板、桥沿、断路封土。"""
    for i in range(4):
        plank, rail = _plank(i,False),_plank(i,True)
        atlas = (plank,rail,rail.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        for j,tile in enumerate(atlas):
            sheet.paste(tile,((16+j*4+i)*16,16*16))
            sheet.paste(tile.transpose(Image.Transpose.TRANSPOSE),((16+j*4+i)*16,17*16))
        end = Image.new('RGBA',(16,16),ground)
        d = ImageDraw.Draw(end)
        # 封口沿着原碰撞边画草皮和矮石牙，盖住没有出口时的半截黄路。
        d.rectangle((0,0,15,3), '#39413b')
        d.line((0,1,15,1),'#78775a')
        for x in (2,10):
            d.rectangle((x,2,x+4,5),'#514d3f')
            d.rectangle((x,1,x+3,3),'#ae9f72')
            d.line((x,1,x+3,1),'#d7c796')
        for direction in range(4):
            sheet.paste(end.rotate(-90*direction), ((28+direction)*16,16*16))


def banks(text, layers, biome, encode):
    """只在相应的父层开启时显示木桥或封口。使用同一接缝坐标接合不同生态。"""
    tileset = 'wood_tiles' if biome == 'wood' else 'biome_tiles'
    text = re.sub(r'\[node name="(Planks|EndCap)" type="TileMapLayer" parent="MapContainer/Bridge[^\n]*\]\n[^\[]*', '', text)
    # 桥板继承房间本身的层级，不能使用高于玩家的绝对层级。
    text = re.sub(r'(\[node name="Bridge(?:Container|Boundary|WithBoundary)"[^\n]*\]\n)z_index = -?\d+\n',
                  r'\1', text)
    parts = []
    for direction, side in enumerate(('Up','Right','Down','Left')):
        vertical = direction in (0,2)
        apron = layers[f'MapContainer/BridgeWithBoundary/{side}BridgeWithBoundary']
        start = apron[0][1 if vertical else 0]
        finish = (0,79,44,0)[direction]
        # 木板和栏杆只画在原有桥面上，禁止在水上制造能走的假路。
        deck = layers[f'MapContainer/BridgeContainer/{side}Bridge']
        lanes = [c[0 if vertical else 1] for c in deck if c[1 if vertical else 0] == finish]
        lo, hi = min(lanes), max(lanes)
        boards = []
        for step in range(min(start,finish), max(start,finish)+1):
            for lane in range(lo,hi+1):
                x,y = (lane,step) if vertical else (step,lane)
                edge = 1 if lane==lo else 2 if lane==hi else 0
                boards.append((x,y,0,16+4*edge+(x*3+y)%4,16 if vertical else 17,0))
        caps = [(x,y,0,28+direction,16,0) for x,y,*_ in apron]
        for name, parent, cells in [('Planks',f'BridgeContainer/{side}Bridge',boards),
                                    ('EndCap',f'BridgeWithBoundary/{side}BridgeWithBoundary',caps)]:
            parts.append(f'[node name="{name}" type="TileMapLayer" parent="MapContainer/{parent}"]\n'
                         'texture_filter = 1\ncollision_enabled = false\nnavigation_enabled = false\n'
                         f'tile_map_data = PackedByteArray("{encode(cells)}")\ntile_set = ExtResource("{tileset}")\n')
    return text.rstrip()+'\n\n'+'\n'.join(parts)
