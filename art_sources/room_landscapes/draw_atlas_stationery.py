"""以半尺寸整数像素绘制大地图海图、野外手记纸页和黄铜标章。"""

import math
from pathlib import Path
import random

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageFilter


OUTPUT = Path(__file__).resolve().parents[2] / "res/content/scenery/world_map"


def mix(a, b, portion):
    return tuple(round(start + (end - start) * portion) for start, end in zip(a, b))


def rgb(color):
    return ImageColor.getrgb(color)


def curve(points):
    """用手绘控制点生成平滑墨线，再落回整数像素格。"""
    path = []
    ends = [points[0], *points, points[-1]]
    for i in range(1, len(ends) - 2):
        a, b, c, d = ends[i - 1:i + 3]
        steps = max(3, round(math.dist(b, c) / 1.4))
        for step in range(steps):
            t = step / steps
            path.append(tuple(round(0.5 * (
                2 * b[k] + (c[k] - a[k]) * t
                + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t
                + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t * t * t
            )) for k in (0, 1)))
    return [*path, tuple(map(round, points[-1]))]


def polar(center, radius, angle):
    return (round(center[0] + radius * math.cos(angle)), round(center[1] + radius * math.sin(angle)))


def compass(image, center, radius, bright=False):
    draw = ImageDraw.Draw(image)
    dark, low, brass, bright_side, pearl = map(rgb, (
        ("#294139", "#92713c", "#bc9653", "#efcd82", "#ffebac") if bright else
        ("#253f3d", "#6b7759", "#a28d62", "#baa475", "#d0bb86")
    ))
    cx, cy = center
    for size, shade in ((0.72, low), (0.64, dark), (0.58, brass)):
        r = round(radius * size)
        draw.ellipse((cx-r, cy-r, cx+r, cy+r), outline=shade)
    for i in range(32):
        angle = i * math.tau / 32
        draw.line([polar(center, radius * (0.65 if i % 4 else 0.60), angle),
                   polar(center, radius * 0.71, angle)], fill=brass if i % 4 == 0 else low)
    for i in (1, 3, 5, 7, 0, 2, 4, 6):
        angle = (i - 2) * math.pi / 4
        tip = polar(center, radius * (0.61 if i % 2 else 1.0), angle)
        left = polar(center, radius * 0.22, angle - math.pi / 2)
        right = polar(center, radius * 0.22, angle + math.pi / 2)
        draw.polygon([tip, center, left], fill=bright_side if not i % 2 else brass)
        draw.polygon([tip, right, center], fill=low)
        draw.line([left, tip, right], fill=dark)
    core = max(2, round(radius * 0.12))
    draw.ellipse((cx-core, cy-core, cx+core, cy+core), fill=brass, outline=dark)
    draw.point((cx-1, cy-1), fill=pearl)


def island_shelves(image, islands):
    """先围绕所有岛体算浅水带，使紧邻的碎礁共享水色与潮纹。"""
    coast = Image.new("L", image.size)
    mask_draw = ImageDraw.Draw(coast)
    for outline in islands:
        mask_draw.polygon(outline, fill=255)
    masks = [coast]
    for i in range(1, 14):
        # 等距扩张使用圆润的邻域，细小离岸礁不会被套上方框。
        spread = masks[-1].filter(ImageFilter.GaussianBlur(1)).point(lambda p: 255 if p >= 55 else 0)
        masks.append(ImageChops.lighter(masks[-1], spread))
    water = Image.new("RGB", image.size, "#527b70")
    for depth, strength in [(13,0.09),(9,0.13),(6,0.16),(3,0.18)]:
        image.paste(Image.blend(image, water, strength), mask=masks[depth])
    # 排线随海岸坡度弯折，交错断笔，海底色沿夹缝汇合。
    for distance, color in [(2,"#80a395"),(5,"#62877a"),(9,"#466e68")]:
        rim = ImageChops.subtract(masks[distance], masks[distance-1])
        mask = rim.load()
        for y in range(image.height):
            for x in range(image.width):
                if mask[x,y] and math.sin(x*.18+y*.09+distance)+math.sin(x*.039-y*.17) < -.08:
                    mask[x,y] = 0
        image.paste(color, (0,0,image.width,image.height), rim)


def rocky_island(image, outline, drop):
    """岩台用破折的层理包住背光崖壁，顶部保留更亮的草帽与沙滩。"""
    draw = ImageDraw.Draw(image)
    shadow = [(x+1,y+drop+1) for x,y in outline]
    draw.polygon(shadow,fill="#223f3b")
    for step in range(drop,0,-1):
        side = [(x,y+step) for x,y in outline]
        draw.polygon(side,fill="#5a6553" if step < drop-1 else "#404f46")
    cliff = Image.new("L",image.size)
    mask = ImageDraw.Draw(cliff)
    mask.polygon([(x,y+drop) for x,y in outline],fill=255)
    mask.polygon(outline,fill=0)
    detail = image.copy()
    pen = ImageDraw.Draw(detail)
    bx,by,ex,ey = (min(x for x,y in outline),min(y for x,y in outline),
                   max(x for x,y in outline),max(y for x,y in outline))
    for x in range(bx-5,ex+5,4):
        pen.line([(x-2,by),(x+3,ey+drop+1)],fill="#79816b")
    image.paste(detail, mask=cliff)
    draw.polygon(outline,fill="#7c8969")
    draw.line([*outline,outline[0]],fill="#abac82")
    # 地形表面的草坡和沙脊贴着岛形走，缩小后也能看清坡顶与崖底。
    mask.polygon(outline,fill=255)
    mask.polygon([(x+2,y-2) for x,y in outline],fill=0)
    cap = Image.new("L",image.size)
    ImageDraw.Draw(cap).polygon(outline,fill=255)
    image.paste("#989e77", (0,0,*image.size), ImageChops.multiply(cap,cliff))


def sea_stack(draw, x, y, width, height):
    """礁柱由三面岩壁、半截断崖与岩顶组成，边缘的刻线顺着石纹下落。"""
    def pt(s,t):
        return (round(x+s*width), round(y-t*height))
    def poly(coords, color):
        draw.polygon([pt(*coord) for coord in coords],fill=color)
    def line(coords, color):
        draw.line([pt(*coord) for coord in coords],fill=color)
    shape = [(-.93,.05),(-.78,.23),(-.53,.30),(-.45,.72),(-.34,.72),
             (-.16,.96),(.20,1),(.32,.90),(.58,.88),(.64,.64),(.55,.58),
             (.68,.20),(.88,.16),(1,.04),(.46,-.05),(-.17,-.08)]
    poly(shape,"#46564a")
    poly([(-.93,.05),(-.78,.23),(-.53,.30),(-.45,.72),(-.34,.72),
          (-.16,.96),(.10,.86),(.04,.58),(-.08,.51),(-.18,.18),(-.50,.05)],"#939577")
    poly([(-.50,.05),(-.18,.18),(-.08,.51),(.04,.58),(.10,.86),(.41,.82),
          (.32,.61),(.43,.52),(.32,.19),(.52,.03),(.04,-.03)],"#6b765f")
    poly([(-.16,.96),(.20,1),(.32,.90),(.58,.88),(.41,.82),(.10,.86)],"#b6ad85")
    line([(-.63,.14),(-.47,.31),(-.39,.57)],"#bab38c")
    line([(-.34,.49),(-.28,.60),(-.22,.63),(-.17,.81)],"#63705b")
    line([(.15,.21),(.17,.43),(.24,.49)],"#485c50")
    line([(.47,.48),(.53,.35),(.53,.16),(.64,.11)],"#82866a")
    line([(-.83,.04),(-.45,.01),(-.20,.04)],"#bac0a0")


def pine(draw,x,y,h):
    # 层层内收的树冠落在同一背光面，避免以空三角代替山上的植被。
    w = max(2, h//3)
    draw.line([(x,y-h+1),(x,y+1)],fill="#454f40")
    draw.polygon([(x,y-h),(x+w//2,y-h//2),(x+1,y-h//2),
                  (x+w,y-1),(x+1,y-2),(x-1,y),(x-w,y-1),
                  (x-1,y-h//2),(x-w//2,y-h//2)],fill="#3c594b")
    draw.line([(x-1,y-h+3),(x-w//2,y-h//2)],fill="#829678")


def rock_arch(draw, x, y):
    """双岩脚之间透出海面，崖孔的上沿以一笔深色刻出厚度。"""
    def points(vertices):
        return [(x+dx,y+dy) for dx,dy in vertices]
    draw.polygon(points([(-17,0),(-13,-7),(-10,-17),(-6,-21),(0,-21),(3,-23),
                         (8,-21),(12,-20),(13,-16),(16,-15),(15,-11),(13,-10),
                         (13,-3),(16,0),(11,2),(7,0),(8,-6),(5,-11),(0,-12),
                         (-4,-10),(-7,-2),(-10,1),(-14,2)]),fill="#485a4d")
    draw.polygon(points([(-17,0),(-13,-7),(-10,-17),(-6,-21),(0,-21),(4,-20),
                         (1,-17),(-4,-16),(-7,-12),(-10,-5),(-12,-1)]),fill="#a1a080")
    draw.polygon(points([(-6,-21),(-2,-22),(1,-22),(3,-24),(8,-22),(12,-20),
                         (9,-18),(5,-18),(1,-19),(-2,-18)]),fill="#b3af8b")
    draw.polygon(points([(13,-16),(15,-15),(14,-12),(11,-10),(10,-4),(12,0),
                         (8,0),(9,-7),(6,-12),(3,-14),(5,-15),(10,-14)]),fill="#798268")
    for stroke in [[(-14,-2),(-11,-7),(-10,-12)], [(-8,-12),(-6,-16),(-3,-17)],
                   [(3,-16),(6,-17),(10,-16)], [(10,-1),(11,-4),(11,-7)]]:
        draw.line(points(stroke),fill="#c0b795")
    draw.line(points([(-17,2),(-12,3),(-7,2)]),fill="#acb49a")


def tide(draw, x, y, width):
    # 雕版海浪用低而长的峰和两条短尾笔，气口朝向相邻岩岸。
    pts=[(0,.51),(.23,.45),(.46,.29),(.59,.03),(.70,.16),(.71,.36),
         (.63,.41),(.60,.29),(.57,.38),(.71,.58),(1,.57)]
    points=[(round(x+a*width),round(y+b*width*.30)) for a,b in pts]
    draw.line(curve(points),fill="#71968b")
    draw.line(curve([(x+width*.12,y+width*.22),(x+width*.35,y+width*.20),
                     (x+width*.5,y+width*.16)]),fill="#4e756e")


def sea_chart():
    w,h = 432,268
    image = Image.new("RGB",(w,h))
    pixels = image.load()
    rng = random.Random(27)
    deep,shoal = rgb("#244846"), rgb("#426e64")
    for y in range(h):
        for x in range(w):
            # 三片浅滩各有自己的水深，越靠地图中央越趋平静，海底不会铺出规整方块。
            strength = max(math.exp(-((x-cx)/rx)**2-((y-cy)/ry)**2)
                           for cx,cy,rx,ry in [(34,16,94,62),(421,24,60,69),(402,247,84,55)])
            current = .05*math.sin(x/56+y/28) + .03*math.cos(x/31-y/35)
            pixels[x,y] = mix(deep,shoal,min(1,max(0,.10+strength*.76+current+rng.uniform(-.024,.024))))
    islands = [
        [(-8,5),(2,4),(11,7),(21,4),(29,6),(32,9),(37,10),(40,16),
         (37,20),(41,22),(36,25),(27,25),(23,30),(15,31),(13,36),(3,35),(-8,42)],
        [(40,10),(48,6),(54,7),(62,4),(69,5),(75,9),(70,12),(63,11),(57,14),(49,15),(43,14)],
        [(17,42),(22,39),(29,40),(31,44),(26,46),(19,46)],
        [(39,32),(43,29),(48,30),(47,33),(42,34)],
        [(70,22),(76,21),(78,22),(75,24),(70,24)],
        [(383,5),(391,1),(390,-4),(437,-4),(440,30),(432,30),(427,25),(418,26),
         (414,21),(403,22),(399,17),(392,17),(391,12),(382,11),(379,8)],
        [(390,29),(395,26),(400,26),(401,28),(407,28),(408,31),(403,32),(398,31),(393,33)],
        [(418,43),(422,38),(427,39),(430,41),(432,44),(428,46),(420,46)],
        [(405,53),(407,50),(411,50),(412,52),(409,54)],
        [(337,252),(344,249),(349,245),(359,244),(364,240),(373,239),(381,243),
         (384,246),(381,248),(372,249),(370,251),(364,251),(357,256),(349,256),(342,255)],
        [(385,250),(392,247),(395,238),(401,234),(404,229),(414,228),(419,221),
         (426,217),(436,218),(437,275),(329,276),(337,267),(347,267),(355,263),
         (366,265),(377,260),(376,256),(386,255)],
        [(380,224),(386,223),(389,226),(386,228),(381,227)],
        [(406,206),(409,202),(415,203),(417,206),(414,208),(407,208)],
        [(325,261),(328,258),(332,258),(334,260),(330,263)],
    ]
    island_shelves(image,islands)
    for outline in islands:
        width = max(x for x,y in outline)-min(x for x,y in outline)
        rocky_island(image,outline,4 if width>25 else 2)
    draw = ImageDraw.Draw(image)
    for st in [(5,20,9,14),(16,18,11,19),(29,18,8,11),(18,28,7,10),(5,30,6,8),
               (53,11,8,9),(65,9,6,7),(24,43,4,5),
               (391,8,6,10),(404,12,8,18),(416,13,11,24),(427,21,7,18),
               (399,29,4,7),(424,43,6,14),(409,52,3,5),
               (347,252,6,9),(357,248,8,15),(371,244,9,20),(366,248,4,8),
               (387,257,7,14),(417,238,11,26),
               (428,228,7,18),(411,205,4,7),(384,225,3,6)]:
        sea_stack(draw,*st)
    rock_arch(draw,402,252)
    for tree in [(4,15,11),(9,11,14),(12,13,9),(24,10,12),(29,11,9),(6,29,7),
                 (48,10,7),(61,6,8),(66,7,6),(399,9,6),(422,11,9),(425,12,7),
                 (399,241,8),(402,239,10),(427,227,9)]:
        pine(draw,*tree)
    for x,y,length in [(6,57,17),(39,47,16),(77,13,17),(82,28,11),(7,83,11),
                       (368,16,11),(377,43,16),(397,64,19),(412,76,12),
                       (385,185,14),(399,190,10),(361,218,19),(342,234,13),
                       (308,250,17),(295,257,8),(28,139,10),(116,239,15)]:
        tide(draw,x,y,length)
    # 罗盘的短测向线到第二圆环为止；地图上不再铺覆盖房间的经纬格。
    center = (44,220)
    for angle in (-.78,.58,2.38,-2.55):
        draw.line((polar(center,19,angle),polar(center,33,angle)),fill="#56736a")
    compass(image,center,26)
    draw.line([(42,190),(44,186),(46,190)],fill="#aca57d")
    return image


def leaf(draw, start, end, width):
    """两条弧组成尖叶，主叶脉延伸向梢端。"""
    x, y = start
    dx, dy = end[0]-x, end[1]-y
    length = max(1, math.hypot(dx, dy))
    nx, ny = -dy/length, dx/length
    left = (x+dx*.44+nx*width, y+dy*.44+ny*width)
    right = (x+dx*.63-nx*width*.85, y+dy*.63-ny*width*.85)
    shape = curve([start,left,end,right,start])
    draw.polygon(shape, fill="#ddcda6")
    draw.line(shape, fill="#c8bc93")
    draw.line([start,end],fill="#ccbd96")


def journal_paper():
    w,h = 160,256
    image = Image.new("RGB", (w,h))
    pixels = image.load()
    rng = random.Random(100)
    main = rgb("#f0e3bd")
    dark = rgb("#d1ba8c")
    for y in range(h):
        for x in range(w):
            margin = max(0, 1-min(x,w-x-1,y,h-y-1)/12)
            shade = .15 + .30*margin*margin + .055*math.sin(x/32+y/59) + rng.uniform(-.05,.05)
            pixels[x,y] = mix(main,dark,shade)
    draw = ImageDraw.Draw(image)
    for _ in range(250):
        x,y = rng.randrange(2,w-2),rng.randrange(2,h-2)
        nearby = pixels[x,y]
        draw.line([(x,y),(x+rng.randrange(1,4),y)], fill=mix(nearby,dark,.10))
    # 两支压在页角的植物刻纹让笔记页有上下方向，正文所在的左侧与中央留白。
    draw.line(curve([(162,0),(150,15),(145,29),(148,38),(138,53),(134,65)]), fill="#bdaf86")
    for start, end, width in [
        ((151,14),(138,3),3),((148,20),(157,10),3),((146,28),(131,14),4),
        ((146,31),(157,21),3),((148,38),(134,29),3),((143,46),(157,35),3),
        ((140,49),(127,40),3),((136,59),(146,48),2),((135,62),(129,54),2)]:
        leaf(draw,start,end,width)
    draw.line(curve([(164,250),(148,237),(142,226),(137,219),(130,205),(127,192)]), fill="#b4aa7f")
    for start,end,width in [
        ((149,238),(153,219),4),((146,233),(132,235),3),((141,226),(146,209),3),
        ((138,220),(126,222),3),((135,215),(138,200),3),((132,209),(121,207),3),
        ((130,204),(131,192),2),((128,200),(120,195),2)]:
        leaf(draw,start,end,width)
    return image


def biome_stamps():
    """印圈保留纸色镂空，五种纹样靠外轮廓和内刻线都能辨认。"""
    strip = Image.new("RGBA", (160, 32))
    colors = [
        ("#466348", "#76915c", "#c1c388"),
        ("#79553c", "#aa7857", "#d8b77d"),
        ("#346560", "#66918b", "#c1ceab"),
        ("#8d4939", "#bf7048", "#ecc087"),
        ("#626447", "#969260", "#d9ca85"),
    ]
    for index, (ink, wash, glint) in enumerate(colors):
        seal = Image.new("RGBA", (32,32))
        draw = ImageDraw.Draw(seal)
        draw.ellipse((1,1,30,30), outline=ink)
        for angle in (33,123,213,303):
            draw.arc((3,3,28,28),angle,angle+58, fill=wash)
        if index == 0:
            draw.line([(9,25),(13,20),(16,16),(20,10),(23,7)], fill=ink, width=2)
            for points in [
                [(13,21),(9,19),(7,14),(9,14),(13,16),(15,19)],
                [(15,17),(12,13),(12,8),(16,10),(18,14)],
                [(18,14),(18,9),(20,6),(23,6),(22,11)],
                [(16,18),(20,14),(25,14),(23,18),(19,19)],
                [(12,22),(16,20),(22,20),(20,23),(15,24)],
            ]:
                draw.polygon(points, fill=wash, outline=ink)
        elif index == 1:
            for points in [[(6,21),(8,13),(11,11),(14,16),(14,23),(10,25)],
                           [(16,23),(19,14),(23,12),(26,14),(24,21),(21,24)],
                           [(11,21),(12,10),(17,5),(20,10),(18,22),(15,25)]]:
                draw.polygon(points, fill=wash, outline=ink)
                ax, ay = points[1]
                bx, by = points[-1]
                draw.line([(ax,ay), (ax+2,ay+2),(bx,by-2)],fill=glint)
        elif index == 2:
            draw.polygon([(6,14),(7,10),(10,9),(13,7),(16,8),(19,7),(22,9),
                          (24,10),(26,14),(23,18),(18,21),(14,21),(9,18)],
                         fill=wash, outline=ink)
            for a,b in [(8,12),(11,10),(15,9),(19,9),(23,11)]:
                draw.line([(a,b),(15,19)],fill=glint)
            draw.line(curve([(6,22),(10,21),(15,23),(20,24),(25,22)]),fill=ink)
            draw.line(curve([(10,25),(15,26),(20,26)]),fill=wash)
        elif index == 3:
            draw.polygon([(9,23),(7,19),(8,15),(12,11),(12,15),(15,12),(16,8),
                          (15,5),(20,9),(21,14),(23,12),(25,16),(25,20),
                          (21,24),(17,26),(13,26)],fill=wash,outline=ink)
            draw.polygon([(12,21),(14,17),(15,19),(19,14),(20,17),(21,18),
                          (20,22),(16,25),(14,24)],fill=glint)
        else:
            gear = []
            for tooth in range(8):
                for turn,radius in ((-.5,8),(-.27,8),(-.22,11),(.22,11),(.27,8)):
                    gear.append(polar((16,16),radius,(tooth+turn)*math.tau/8))
            draw.polygon(gear,fill=wash,outline=ink)
            draw.ellipse((10,10,22,22),outline=glint)
            draw.ellipse((12,12,20,20),fill=ink)
            draw.ellipse((14,14,18,18),fill=(0,0,0,0))
        strip.paste(seal, (index*32,0))
    return strip


def main():
    OUTPUT.mkdir(parents=True,exist_ok=True)
    emblem = Image.new("RGBA",(32,32))
    compass(emblem,(15,15),15,bright=True)
    for name,image in (("map_sea",sea_chart()),("atlas_paper",journal_paper()),
                       ("atlas_emblem",emblem),("biome_stamps",biome_stamps())):
        size = (image.width*2,image.height*2)
        image.resize(size,Image.Resampling.NEAREST).save(OUTPUT/f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
