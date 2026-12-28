"""把景物的接地面放回原岛面，并保留布景时选定的采集带和水岸搭配。"""
from functools import lru_cache
from pathlib import Path
import re

from PIL import Image, ImageChops, ImageDraw

from prop_footprints import FOOTPRINTS


PROP_NODE = re.compile(
    r'\[node name="[^"]+" parent="\." instance=ExtResource\("(?P<ref>[^"]+)"\)\]\n'
    r'position = Vector2\((?P<x>-?\d+), (?P<y>-?\d+)\)\n'
    r'scale = Vector2\((?P<sx>-?\d+), (?P<sy>-?\d+)\)')
# 以世界像素为单位。先试原位，再按实际距离找最近的有效位置；同距时有固定次序。
OFFSETS = sorted(((x, y) for y in range(-176, 177, 8) for x in range(-176, 177, 8)
                  if x*x + y*y <= 176*176), key=lambda p: (p[0]*p[0] + p[1]*p[1], abs(p[1]), p))
ART = Path(__file__).resolve().parents[2] / 'res/content/scenery'


@lru_cache(maxsize=None)
def _foot_mask(name, sx, sy):
    # 软植被只按根脚选点，叶尖可以伸出岸边；硬景物使用和玩家碰撞相同的多边形。
    polygons = FOOTPRINTS.get(name, [[(-2,-4), (2,-4), (2,-1), (-2,-1)]])
    scaled = [[(round(x*sx), round(y*sy)) for x,y in poly] for poly in polygons]
    left = min(x for poly in scaled for x,y in poly)
    top = min(y for poly in scaled for x,y in poly)
    right = max(x for poly in scaled for x,y in poly) + 1
    bottom = max(y for poly in scaled for x,y in poly) + 1
    mask = Image.new('1', (right-left, bottom-top))
    brush = ImageDraw.Draw(mask)
    for poly in scaled:
        brush.polygon([(x-left, y-top) for x,y in poly], fill=1)
    return left, top, mask


@lru_cache(maxsize=None)
def _silhouette(name, sx, sy):
    with Image.open(next(ART.glob(f'*/{name}.png'))) as image:
        shape = image.getchannel('A').point(lambda value: 255 if value >= 200 else 0)
    shape = shape.resize((shape.width*abs(sx), shape.height*abs(sy)), Image.Resampling.NEAREST)
    if sx < 0:
        shape = shape.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return shape, shape.histogram()[255]


def _covers_neighbor(x, y, shape, area, neighbors):
    left, top = x-shape.width//2, y-shape.height
    for other_x, other_y, other, other_area in neighbors:
        # 脚相距较远的高树可自然遮住背后的物件。同一排的大地标才需要留轮廓。
        if abs(other_y-y) > 64:
            continue
        ox, oy = other_x-other.width//2, other_y-other.height
        x0,y0 = max(left, ox),max(top, oy)
        x1,y1 = min(left+shape.width,ox+other.width), min(y,other_y)
        limit = .58 * min(area, other_area)
        if x0 >= x1 or y0 >= y1 or (x1-x0)*(y1-y0) <= limit:
            continue
        cut = shape.crop((x0-left,y0-top,x1-left,y1-top))
        other_cut = other.crop((x0-ox,y0-oy,x1-ox,y1-oy))
        if ImageChops.multiply(cut,other_cut).histogram()[255] > limit:
            return True
    return False


def settle_props(scenery, layers, kind):
    """返回已就近校正落脚位置的场景文本。瓦片、资源区域和场景节点顺序保留。"""
    ground = {(c[0], c[1]) for c in layers['MapContainer/Ground/TileMapLayer']}
    walls = {(c[0], c[1]) for key,cells in layers.items()
             if '/Boundary/' in key or '/Obstack/' in key for c in cells}
    width = (max(x for x,y in ground) + 1) * 16
    height = (max(y for x,y in ground) + 1) * 16
    usable = Image.new('1', (width, height))
    brush = ImageDraw.Draw(usable)
    for x,y in ground - walls:
        brush.rectangle((16*x, 16*y, 16*x+15, 16*y+15), fill=1)
    # 有标定采集区域时，优先在原本所属的同一片区域内落脚。
    habitats = []
    for raw in re.findall(r'parent="ResourceAreas"[^\]]*\]\npolygon = PackedVector2Array\(([^)]*)\)', scenery):
        coords = list(map(float, raw.split(',')))
        mask = Image.new('1', usable.size)
        ImageDraw.Draw(mask).polygon(list(zip(coords[::2], coords[1::2])), fill=1)
        habitats.append(mask)
    refs = {ref:name for name,ref in re.findall(
        r'/decorations/props/(\w+)\.tscn" id="([^"]+)"', scenery)}
    # 玩家出生时脚心在房间中央下方。先预留正式横胶囊的整个外包框。
    occupied = Image.new('1', usable.size)
    ImageDraw.Draw(occupied).rectangle((624,368,656,386), fill=1)
    falls = Image.new('1', usable.size)
    hard_silhouettes = []
    # 在出生点留出转身空间。额外兼顾横向胶囊宽度，避免两块实体之间只剩下视觉上的小缝。
    clearance = Image.new('1', usable.size)
    ImageDraw.Draw(clearance).ellipse((580,328,700,426), fill=1)
    soft_roots = []
    where = {}
    for node in PROP_NODE.finditer(scenery):
        name = refs[node['ref']]
        x, y, sx, sy = (int(node[k]) for k in ('x','y','sx','sy'))
        left, top, foot = _foot_mask(name, sx, sy)
        hard = name in FOOTPRINTS
        if hard:
            shape, area = _silhouette(name, sx, sy)
        same_habitat = [h for h in habitats if h.getpixel((x,y))]
        # 香蒲和荷叶本来就可扎在水里；敷在林间浅池上的这些实例沿用水岸构图。
        if name in ('lotus_leaves', 'cattails') and kind == 'vine_swamp':
            continue
        # 瀑布和岩脚旁的接水潭共同组成一个地标，本来就需要部分交叠。
        waterfall_pool = kind in ('waterfall_cave', 'waterfall_pool') and name == 'tidal_pool'
        fit = None
        best_cost = float('inf')
        for dx,dy in OFFSETS:
            # 偏移代价单调递增，一旦大于当前最优代价就不用再扫描远处的候选点。
            distance = dx*dx + dy*dy
            if distance >= best_cost:
                break
            px, py = x+dx, y+dy
            bx, by = px+left, py+top
            box = (bx, by, bx+foot.width, by+foot.height)
            if bx < 0 or by < 0 or box[2] > width or box[3] > height:
                continue
            if ImageChops.subtract(foot, usable.crop(box)).getbbox():
                continue
            if hard:
                if ImageChops.logical_and(foot, occupied.crop(box)).getbbox():
                    continue
                if not waterfall_pool and ImageChops.logical_and(foot, falls.crop(box)).getbbox():
                    continue
                if _covers_neighbor(px, py, shape, area, hard_silhouettes):
                    continue
            # 可用空间完全被旧地洞切断时，再选最近的合法岸面，不把景物留在虚空。
            cost = distance
            if same_habitat and not any(h.getpixel((px,py)) for h in same_habitat):
                cost += 176**2
            if hard:
                if not waterfall_pool and ImageChops.logical_and(foot, clearance.crop(box)).getbbox():
                    cost += 56**2
            else:
                # 低矮植物在林缘成簇，但不能全部堆到同一个树脚。
                if occupied.getpixel((px, py)) or falls.getpixel((px, py)):
                    cost += 40**2
                if any((px-a)**2 + 2*(py-b)**2 < 32**2 for a,b in soft_roots):
                    cost += 32**2
            if cost < best_cost:
                fit, best_cost = (px,py), cost
        if fit is None:
            raise ValueError(f'{kind} 的 {name} 在 ({x},{y}) 附近没有可落脚的位置')
        px, py = fit
        if hard:
            # 接水潭仅可与瀑布岩重叠；它仍须避开玩家、周围其他地标和此前的水潭。
            is_waterfall = kind in ('waterfall_cave', 'waterfall_pool') and name == 'waterfall_stone'
            occupied_mask = falls if is_waterfall else occupied
            occupied_mask.paste(1, (px+left,py+top,px+left+foot.width,py+top+foot.height), mask=foot)
            # 用各块真实多边形向四周扫出一名玩家的宽度，拱门中央不能被包围盒填满。
            for margin_x in range(-36, 37, 3):
                for margin_y in (-20,-16,-12,-8,-4,0,4,8,12,16,20):
                    if (max(abs(margin_x)-16, 0)**2 + margin_y**2) <= 400:
                        clearance.paste(1, (px+left+margin_x, py+top+margin_y,
                                            px+left+margin_x+foot.width, py+top+margin_y+foot.height), mask=foot)
            if not is_waterfall:
                hard_silhouettes.append((px, py, shape, area))
        else:
            soft_roots.append((px,py))
        if fit != (x,y):
            where[node.start()] = (px,py)

    def move(node):
        if node.start() not in where:
            return node[0]
        px,py = where[node.start()]
        return node[0].replace(f"position = Vector2({node['x']}, {node['y']})",
                               f"position = Vector2({px}, {py})")
    return PROP_NODE.sub(move, scenery)
