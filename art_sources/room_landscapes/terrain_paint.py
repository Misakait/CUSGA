"""跨瓦片连续的明暗分区、土路铺石与各境地表细节。"""
import math
from random import Random
from PIL import Image, ImageDraw
from shore import paint_bridge


def grain_atlas(sheet, biome, ground):
    """四个角共享同一色阶。每格插值得到相邻连贯的斑驳色块。"""
    cool, sun, rim = {
        'wood': ('#164b46','#cbd856','#dada80'),
        'earth': ('#7c3836','#ffdb80','#f4cb87'),
        'water': ('#125576','#9ce7cd','#ccf0d7'),
        'fire': ('#28213f','#cf7756','#e0ad82'),
        'gold': ('#254249','#cbaf59','#f7c577'),
    }[biome]
    # 角点自左上按顺时针存放。轮廓内部加阶梯状抖动，边线处严格相接。
    for n in range(256):
        a,b,c,e = [(n >> shift) & 3 for shift in (0,2,4,6)]
        tile = Image.new('RGBA',(16,16))
        d = ImageDraw.Draw(tile)
        for j in range(8):
            for i in range(8):
                u,v = (i+.5)/8,(j+.5)/8
                mix = ((1-u)*a+u*b)*(1-v)+((1-u)*e+u*c)*v
                mix += .12*math.sin(i*2+j*1.8)*math.sin(math.pi*u)*math.sin(math.pi*v)
                tone = (cool+'58' if mix < .6 else cool+'39' if mix < 1.06 else
                        cool+'1b' if mix < 1.37 else sun+'11' if mix < 1.75 else
                        sun+'27' if mix < 2.35 else sun+'49')
                d.rectangle((i*2,j*2,i*2+1,j*2+1),tone)
        sheet.paste(tile,(256+16*(n%16),16*(n//16)))
    paint_bridge(sheet,ground)
    for i in range(16):
        rng = Random(i+58)
        for row in range(18,21):
            tile=Image.new('RGBA',(16,16))
            d=ImageDraw.Draw(tile)
            if row==18:
                # 土路上不等宽的片石、有方向的裂隙和受光的前缘。
                for x,y,w,h in [(1,2,9,5),(7,9,7,4),(1,11,3,2)][:1+i%3]:
                    y += rng.randint(-1,1)
                    shape = [(x,y+1),(x+2,y),(x+w-2,y),(x+w,y+1),(x+w-1,y+h-1),(x+2,y+h),(x,y+h-1)]
                    d.polygon([(a,b+1) for a,b in shape],fill='#5e413d80')
                    d.polygon(shape,fill=('#ffefbe62','#975e3b36','#ffe6a962')[i%3])
                    d.line(shape[:3],fill='#fff3c496')
                if i%2:
                    tile=tile.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            elif row==19:
                for j in range(4):
                    x,y=rng.randrange(2,12),rng.randrange(2,13)
                    d.line((x,y,x+2,y),cool+'66',2)
                    d.line((x+1,y-1,x+3,y-1),rim+'b0')
            else:
                # 路边苔痕或沙砾，形状随地块变化。
                for j in range(6):
                    x,y=rng.randrange(1,12),rng.randrange(2,14)
                    d.line((x,y,x+3,y),cool+'86',2)
                    if biome=='wood':
                        d.line([(x,y-1),(x+2,y),(x+3,y-2)],sun+'ce')
                    else:
                        d.line((x,y-1,x+3,y-1),rim+'a8')
            sheet.paste(tile,((16+i)*16,row*16))


def ground_detail(ground, road, kind):
    """返回区域阴影和小径细节两份原生格子列表。"""
    rng = Random(kind+'/terrain')
    phase = rng.random()*20
    def corner(x,y):
        # 大块冷暖交错，小块聚在坡面和林缘，避免每格都是同一个重复花纹。
        value = (math.sin(x*.37+y*.17+phase)+math.cos(y*.64-x*.23)
                 +.6*math.cos(.63*x+.58*y+phase)+.38*math.sin(x*1.12-y*.91))
        return min(3,max(0,round(1.5+value*.78)))
    shades, marks = [],[]
    for x,y in sorted(ground):
        n=sum(corner(x+dx,y+dy) << (2*i) for i,(dx,dy) in enumerate(((0,0),(1,0),(1,1),(0,1))))
        shades.append((x,y,0,16+n%16,n//16,0))
        on_path = (x,y) in road
        edge = any(((x+dx,y+dy) in road) != on_path for dx,dy in ((0,1),(1,0),(0,-1),(-1,0)))
        chance = rng.random()
        if on_path and chance < (.26 if not edge else .17):
            row=19 if edge else 18
        elif not on_path and chance < (.52 if edge else .065):
            row=20
        else:
            continue
        marks.append((x,y,0,16+rng.randrange(16),row,0))
    return shades,marks
