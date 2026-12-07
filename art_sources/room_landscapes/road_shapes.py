"""为原地图绘制不同形状的瓦片道路，保留四个出口与全部碰撞。"""
from collections import deque
import heapq
import json
import math
from pathlib import Path
import re
from PIL import Image, ImageDraw
from prop_footprints import FOOTPRINTS
from ground_art import ground_variant

ROOT = Path(__file__).resolve().parents[2]
MAPS = json.loads((ROOT / 'resources/content/content_manifest.json').read_text(encoding='utf8'))['maps']
STYLES = ['林间环路', '双弯岔路', '斜向双叉', '偏心回环', '长弧支路',
          '遗迹尽头', '曲折峡路', '月牙弯路', '支环小径', '双环连廊']
DIRS = [(0,-1),(1,0),(0,1),(-1,0),(-1,-1),(1,-1),(1,1),(-1,1)]
# 两代原桥栏之间共同可走的格子。每个生态和两个相向的房间共用同一截面。
PORTALS = (
    ('Up', (38, 0), (0, 1)), ('Right', (79, 21), (-1, 0)),
    ('Down', (38, 44), (0, -1)), ('Left', (0, 21), (1, 0)),
)


def bridge_lanes(center, inward):
    x, y = center
    if inward[0]:
        return {(x, y + shift) for shift in (-1, 0, 1, 2)}
    return {(x + shift, y) for shift in (-1, 0, 1)}


def design(kind, vertical, horizontal):
    """每生态十二图按十种骨架变化；桥口固定，内部路口分开。"""
    data = next(d for d in MAPS if Path(d['scene']).stem == kind)
    siblings = [Path(d['scene']).stem for d in MAPS if d['tier'] == data['tier']]
    index = siblings.index(kind)
    mode = (index + (data['tier']-1)*3) % len(STYLES)
    w,n,e,s = (48,horizontal),(vertical,48),(1232,horizontal),(vertical,672)
    if mode == 0:
        ring = [(395,352),(455,255),(630,220),(825,255),(900,360),(825,455),(635,485),(460,451),(395,352)]
        chains = [ring,[w,ring[0]],[n,(vertical,130),ring[2]],[e,ring[4]],[s,(vertical,575),ring[6]]]
    elif mode == 1:
        a,b = (420,426),(875,298)
        chains = [[w,(225,355),(300,410),a,(565,420),(725,292),b,(1040,315),e],
                  [n,(vertical,140),(492,205),(402,310),a],[s,(vertical,580),(820,535),(935,435),b]]
    elif mode == 2:
        a,b = (415,285),(850,452)
        chains = [[w,(205,350),a],[n,(vertical,140),(520,225),a],
                  [a,(580,305),(710,412),b],[e,(1045,360),(946,416),b],
                  [s,(vertical,581),(765,520),b]]
    elif mode == 3:
        ring = [(345,340),(430,225),(700,200),(910,285),(950,430),(805,510),(505,490),(345,340)]
        chains = [ring,[w,(210,355),ring[0]],[n,(vertical,125),ring[2]],
                  [e,(1090,355),ring[4]],[s,(vertical,590),ring[6]]]
    elif mode == 4:
        a,b = (390,430),(930,430)
        chains = [[w,(230,365),a,(520,490),(730,494),b,(1090,370),e],
                  [n,(vertical,130),(440,205),(326,310),a],
                  [s,(vertical,580),(810,555),(993,510),b]]
    elif mode == 5:
        a,b = (475,365),(820,320)
        chains = [[w,(240,340),a,(655,425),(800,415),b,(1000,340),e],
                  [n,(vertical,140),(485,228),a],[s,(vertical,585),(750,480),(800,415)],
                  [b,(820,230),(970,192),(1050,230)]]
    elif mode == 6:
        a,b = (410,445),(880,260)
        chains = [[w,(225,355),(310,439),a,(565,460),(735,260),b,(1030,280),e],
                  [n,(vertical,143),(380,208),(300,310),(310,439)],
                  [s,(vertical,580),(970,550),(1040,390),(1030,280)]]
    elif mode == 7:
        a,b = (420,300),(865,440)
        chains = [[w,(210,350),a,(535,218),(740,215),(916,315),(960,390),b,(710,505),(560,500)],
                  [n,(vertical,130),(535,218)],[e,(1100,350),(960,390)],
                  [s,(vertical,590),(710,505)]]
    elif mode == 8:
        a,b = (410,390),(850,363)
        ring = [b,(775,268),(815,192),(960,190),(1030,260),(985,350),b]
        chains = [[w,(230,340),a,(600,453),(740,440),b,(1050,420),e],ring,
                  [n,(vertical,130),(510,220),a],[s,(vertical,580),(740,440)]]
    else:
        left = [(310,350),(330,250),(455,210),(565,280),(550,390),(425,455),(310,350)]
        right = [(775,360),(790,270),(925,238),(1010,330),(980,450),(845,476),(775,360)]
        chains = [left,right,[left[3],(660,310),right[0]],[w,left[0]],
                  [n,(vertical,125),left[2]],[e,right[3]],[s,(vertical,590),right[5]]]
    # 不镜像出口；只偏移内部控制点，使同骨架的不同地点仍有不同弧线。
    shift_x = (sum(map(ord,kind))%5-2)*9
    shift_y = (sum(map(ord,kind))%3-1)*10
    portals = {w,n,e,s}
    chains = [[(x+shift_x,y+shift_y) if (x,y) not in portals else (x,y) for x,y in c] for c in chains]
    return STYLES[mode], chains


def solid_cells(scenery_text, ground):
    """用单件景物实际采用的多边形裁出占地；镜像只改变左右，拱门两柱分别计算。"""
    references = {ref: name for name, ref in re.findall(
        r'path="res://scenes/map_scenes/decorations/props/([^"/]+)\.tscn" id="([^"]+)"', scenery_text)}
    x0 = min(x for x, y in ground)
    y0 = min(y for x, y in ground)
    size = ((max(x for x, y in ground) - x0 + 1) * 16, (max(y for x, y in ground) - y0 + 1) * 16)
    mask = Image.new('1', size)
    brush = ImageDraw.Draw(mask)
    props = re.findall(r'parent="\." instance=ExtResource\("([^"]+)"\)\][^\[]*?'
                       r'position = Vector2\(([-\d.]+), ([-\d.]+)\)\n'
                       r'scale = Vector2\(([-\d.]+), ([-\d.]+)\)', scenery_text)
    for ref, x, y, sx, sy in props:
        for poly in FOOTPRINTS.get(references[ref], []):
            brush.polygon([(round(float(x) + px * float(sx)) - x0 * 16,
                            round(float(y) + py * float(sy)) - y0 * 16) for px, py in poly], fill=1)
    occupied = set()
    for cell in ground:
        x, y = (cell[0] - x0) * 16, (cell[1] - y0) * 16
        if mask.crop((x, y, x + 16, y + 16)).getbbox():
            occupied.add(cell)
    return occupied


def build(kind, ground, layers, scenery_text):
    """在真实地面上布路，遇水洞、障碍与大景物脚下时绕行。"""
    blocked = solid_cells(scenery_text, ground)
    for name,cells in layers.items():
        if '/Boundary/' in name or '/Obstack/' in name:
            blocked |= {(c[0],c[1]) for c in cells}
    available = ground - blocked
    # 图集里整片障碍包含装饰边缘，路心还留一格余量，让角色能走。
    safe = {p for p in available if all((p[0]+dx,p[1]+dy) in available for dx,dy in DIRS[:4])}
    if not safe:
        raise ValueError(kind+'没有可布路地面')
    # 池岸与石壁之间偶尔有只能容下一格的夹缝。控制点应吸附到能连续行走的主区域。
    remaining = safe.copy()
    largest = set()
    while remaining:
        first = remaining.pop()
        pocket = {first}
        pending = [first]
        while pending:
            x, y = pending.pop()
            for dx, dy in DIRS[:4]:
                point = (x + dx, y + dy)
                if point in remaining:
                    remaining.remove(point)
                    pocket.add(point)
                    pending.append(point)
        if len(pocket) > len(largest):
            largest = pocket
    safe = largest
    # 长桥在房内可能转弯或分岔，其包围盒中心不能用作地图边界的出口位置。
    style, chains = design(kind, 616, 352)
    feet = [(float(x),float(y)) for x,y in re.findall(r'position = Vector2\(([-\d.]+), ([-\d.]+)\)',scenery_text)]
    penalty = {}
    for x,y in safe:
        wx,wy = x*16+8,y*16+8
        # 只避开脚部，树冠仍可自然遮在路上；动画和原有碰撞不参与重写。
        penalty[(x,y)] = sum(7*math.exp(-((wx-fx)/42)**2-((wy-fy)/26)**2) for fx,fy in feet)
    def nearest(point):
        px,py = point
        return min(safe,key=lambda c:(c[0]*16+8-px)**2+(c[1]*16+8-py)**2)
    def route(start,end):
        queue=[(0,start)]
        cost={start:0.0};previous={}
        while queue:
            _,point=heapq.heappop(queue)
            if point==end:
                path=[point]
                while point in previous:
                    point=previous[point];path.append(point)
                return path
            for dx,dy in DIRS:
                nxt=(point[0]+dx,point[1]+dy)
                if nxt not in safe:continue
                if dx and dy and ((point[0]+dx,point[1]) not in safe or (point[0],point[1]+dy) not in safe):continue
                value=cost[point]+math.hypot(dx,dy)+penalty[nxt]
                if value>=cost.get(nxt,float('inf')):continue
                cost[nxt]=value;previous[nxt]=point
                distance=math.hypot(nxt[0]-end[0],nxt[1]-end[1])
                heapq.heappush(queue,(value+distance,nxt))
        raise ValueError(f'{kind}道路不连通：{start}->{end}')
    center=set()
    for chain in chains:
        anchors=[nearest(p) for p in chain]
        for a,b in zip(anchors,anchors[1:]):center.update(route(a,b))
    # 路心是连续的原地面格子；窄路只用16像素瓦片，绝不填平原水洞。
    road=set()
    for x,y in center:
        for dx,dy in [(0,0)]+DIRS:
            p=(x+dx,y+dy)
            if p in available:road.add(p)
    # 在每座真实桥面上从边界接回主路。外侧两行保留标准截面，入岛后可自然转弯。
    interior = road.copy()
    for side, seam, inward in PORTALS:
        deck = {cell[:2] for cell in layers[f'MapContainer/BridgeContainer/{side}Bridge']}
        rails = {cell[:2] for cell in layers[f'MapContainer/BridgeBoundary/{side}BridgeBoundary']}
        walkable = (available | deck) - blocked - rails
        apron = (seam[0] + inward[0], seam[1] + inward[1])
        entrance = bridge_lanes(seam, inward) | bridge_lanes(apron, inward)
        if not entrance <= (deck & walkable):
            raise ValueError(f'{kind} {side} 的标准道路截面超出实际可走桥面')
        pending = deque([apron])
        previous = {apron: None}
        while pending:
            point = pending.popleft()
            if point in interior:
                break
            # 同等距离时先朝房内前进，防止路径沿着地图拼接缝横走。
            for dx, dy in (inward, (-inward[1], inward[0]), (inward[1], -inward[0]), (-inward[0], -inward[1])):
                nxt = (point[0] + dx, point[1] + dy)
                depth = (nxt[0] - seam[0]) * inward[0] + (nxt[1] - seam[1]) * inward[1]
                if depth > 1 and nxt in walkable and nxt not in previous:
                    previous[nxt] = point
                    pending.append(nxt)
        else:
            raise ValueError(f'{kind} 的 {side} 桥面无法接入主路')
        road.update(entrance)
        # 横桥的中心落在两行之间。靠岸的前后排也沿用四格宽，避免中央凭空多出一截路肩。
        width_offsets = [(dx, dy) for dx in (-1, 0, 1)
                         for dy in ((-1, 0, 1, 2) if inward[0] else (-1, 0, 1))]
        while point != apron:
            for dx, dy in width_offsets:
                tile = (point[0] + dx, point[1] + dy)
                depth = (tile[0] - seam[0]) * inward[0] + (tile[1] - seam[1]) * inward[1]
                if depth > 1 and tile in walkable:
                    road.add(tile)
            point = previous[point]
    # 一次生成即可证明整张路网连通，避免漂亮的弯路在水洞两岸断开。
    reached={next(iter(road))};pending=list(reached)
    while pending:
        x,y=pending.pop()
        for dx,dy in DIRS[:4]:
            p=(x+dx,y+dy)
            if p in road and p not in reached:reached.add(p);pending.append(p)
    assert reached==road,(kind,'道路存在孤立片段')
    return road,style


def tiles(points,terrain=0):
    """根据真实邻路加上隔壁桥的首行，避免两个房间各自把路画成尽头。"""
    adjacent = set(points)
    for _, seam, inward in PORTALS:
        adjacent.update((x - inward[0], y - inward[1]) for x, y in bridge_lanes(seam, inward))
    result=[]
    for x,y in sorted(points):
        mask=sum(1<<i for i,(dx,dy) in enumerate(DIRS) if (x+dx,y+dy) in adjacent)
        result.append((x,y,0,mask%16,terrain*16+mask//16,0))
    return result


def bridge_tiles(cells, road_tiles, surface_tiles):
    """桥盖在岛面上方，两层必须复用同一张路肩瓦片，防止靠岸处被草肩截断。"""
    result = []
    for x, y, *_ in cells:
        tile = road_tiles.get((x, y)) or surface_tiles.get((x, y))
        result.append(tile or (x, y, 0, ground_variant(x, y), 48, 0))
    return result
