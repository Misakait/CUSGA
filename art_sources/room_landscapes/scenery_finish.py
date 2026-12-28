"""在原生分辨率重绘景物，固定画布、根脚和动画切线。"""
from random import Random
from math import sin, cos
from PIL import Image, ImageDraw, ImageColor, ImageFilter


def _leaf(d,x,y,w,h,colors):
    # 两半叶片用不同色块，方向由叶尖控制。
    mid,light=colors
    a,b=x+w//2,y+h//2
    d.polygon([(x,y),(a-1,b+2),(x+w,y+h),(a+1,b-2)],mid)
    d.polygon([(x,y),(a+1,b-2),(x+w,y+h)],light)


def shrub(berries=False):
    w,h=(48,36) if berries else (54,40)
    im=Image.new('RGBA',(w,h))
    d=ImageDraw.Draw(im)
    rng=Random(226 if berries else 119)
    palette=['#142f32','#1a493b','#256247','#408147','#68a847','#98c955','#cce276']
    d.ellipse((2,h-9,w-3,h-2),'#132d3477')
    d.ellipse((8,h-10,w-7,h-4),'#142e31b0')
    # 中央向外分叉，透过叶丛空隙可以看到枝条。
    for x,y in [(4,12),(15,8),(w-5,9),(w-8,21)]:
        d.line([(w//2,h-5),(w//2-1,h-13),(x,y)],'#273c30',3)
        d.line((w//2-2,h-14,x,y),'#9c7243')
    for u,v,r in [(.32,.43,10),(.67,.38,10),(.48,.30,10),(.18,.61,8),(.80,.61,9),(.42,.62,11),(.61,.68,9)]:
        x,y=int(w*u),int(h*v)
        r=round(r*w/54)
        d.ellipse((x-r,y-r+2,x+r,y+r),palette[0])
        for j in range(3):
            for i in range(6):
                angle=1.1*i + j*.64
                a=x+round((r-3-j)*cos(angle))-j
                b=y+round((r-4-j)*sin(angle))-2*j
                size=rng.randrange(3,6)
                tone=1+j+int(i>2)
                d.polygon([(a-size,b),(a-2,b-size+1),(a+2,b-size),(a+size,b-1),
                           (a+size-1,b+2),(a,b+4),(a-3,b+3)],palette[tone])
                _leaf(d,a-1,b+1,rng.choice((3,-4,4)),-3,(palette[tone+1],palette[tone+2]))
    for u,v in [(.19,.37),(.36,.61),(.57,.30),(.77,.50),(.63,.72)]:
        x,y=int(w*u),int(h*v)
        if berries:
            for a,b in [(x-1,y),(x+2,y+2),(x+3,y-2)]:
                d.ellipse((a-2,b-2,a+2,b+3),'#61283f')
                d.ellipse((a-2,b-2,a+1,b+1),'#d94048')
                d.line((a-1,b-1,a,b-1),'#ffaf72')
        else:
            _leaf(d,x,y,5,-5,('#71ac44','#cbde6e'))
            _leaf(d,x,y,-5,-3,('#569541','#aacf56'))
            if v<.55:
                d.line((x-1,y,x+1,y),'#fff2bd')
                d.line((x,y-1,x,y+1),'#ffe398')
                d.point((x,y),'#eda63d')
    return im


def spruce():
    im=Image.new('RGBA',(92,128))
    d=ImageDraw.Draw(im)
    d.ellipse((10,111,83,123),'#1231386b')
    d.polygon([(28,121),(39,111),(42,44),(51,54),(52,111),(65,121),(48,118),(42,123),(41,118)],'#402e32')
    d.polygon([(34,118),(42,110),(44,65),(49,106),(45,119),(44,111)],'#a66437')
    d.line((44,99,43,112,38,117),'#f4b858',2)
    rng=Random(212)
    for j,(y,r) in enumerate([(92,44),(76,39),(61,33),(47,28),(33,21),(21,14)]):
        ox=46+j%3-1
        top= max(1,y-35)
        for dy,c in [(4,'#152e34'),(1,'#194339'),(-4,'#25604a')]:
            pts=[(ox,top),(ox-r,y+dy)]
            for i in range(-r+3,r-1,4):
                pts.append((ox+i,round(y+dy+6*(1-abs(i)/r))+rng.randint(-3,3)))
            d.polygon(pts+[(ox+r,y+dy)],c)
        for i in range(-r+3,r,4):
            a=ox+i
            b=round(top+(y-top)*abs(i)/r)
            for dy,ink in [(8,'#307651'),(4,'#429454'),(1,'#77b54f')]:
                if i>r*.35 and dy!=8:continue
                left=a-5 if i<0 else a+4
                d.polygon([(a,b+dy-3),(left,b+dy+5),(a,b+dy+3),(a+1,b+dy+7),(a+2,b+dy)],ink)
            if rng.random()<.55 and i<0:d.line((a-3,b+4,a,b),'#b3d664',2)
    return im


ROCKS={
    'flint_boulder':('#47435a','#83768a','#cab9aa','#f7ecbf'),
    'iron_seam':('#563e42','#94644a','#d48246','#ffcd76'),
    'coal_outcrop':('#292535','#46435b','#737798','#b5bdcf'),
    'ochre_crag':('#663539','#aa523d','#e38345','#ffcd84'),
    'ice_boulder':('#2d5873','#549eba','#78dee1','#e2fffa'),
    'fire_ore':('#3e3046','#6d4653','#ed6832','#ffdc66'),
    'copper_boulders':('#314e49','#58786a','#cf8043','#ffdb86'),
    'iron_outcrop':('#394451','#717980','#9db0b8','#efe5c3'),
    'moss_rock':('#29464c','#547274','#81ab53','#c9df7f')
}


def boulder(name,size):
    im=Image.new('RGBA',size)
    d=ImageDraw.Draw(im)
    w,h=size
    ink,base,vein,tip=ROCKS[name]
    rng=Random(name)
    d.ellipse((1,h-14,w-2,h-2),'#14263872')
    # 向阳断面与背光面共用折线，矿脉分布在岩石切面之间。
    for u,v,rx,ry in [(.55,.46,.35,.37),(.28,.61,.24,.25),(.73,.68,.20,.19)]:
        x,y,a,b=int(w*u),int(h*v),round(rx*w),round(ry*h)
        outline=[(x-a,y+b//2),(x-a+1,y-b//3),(x-a//3,y-b),(x+a//2,y-b+2),
                 (x+a,y-b//3),(x+a-1,y+b//2),(x+a//2,y+b),(x-a//2,y+b)]
        d.polygon(outline,ink,outline='#23303b',width=2)
        d.polygon([(x-a+2,y+b//2),outline[1],outline[2],outline[3],(x+a//3,y),(x-a//3,y+b-2)],base)
        shine=tuple(min(255,c+38) for c in ImageColor.getrgb(base))
        d.polygon([outline[1],outline[2],outline[3],(x+2,y-b//3),(x-a+4,y)],shine)
        d.line([outline[1],outline[2],outline[3]],tip)
        d.line([(x-a+2,y+1),(x-a//2,y+2),(x-a//3,y+6)],ink)
        for j in range(3):
            dx=x+rng.randrange(-a//2,a//2)
            dy=y+rng.randrange(-b//2,b//2)
            d.polygon([(dx-4,dy+1),(dx-2,dy-3),(dx+3,dy-4),(dx+4,dy),(dx+1,dy+3)],ink)
            d.polygon([(dx-3,dy),(dx-2,dy-3),(dx+2,dy-4),(dx+3,dy),(dx,dy+1)],vein)
            d.line((dx-2,dy-2,dx+1,dy-4),tip)
            d.point((dx+4,dy-4),tip)
    if name=='moss_rock':
        for a,b in [(9,11),(19,7),(25,4),(31,7),(37,16)]:
            for _ in range(9):
                x,y=a+rng.randint(-4,4),b+rng.randint(-2,2)
                d.ellipse((x-2,y,x+3,y+3),'#42623f')
                d.line((x-1,y,x+2,y),vein,2)
                d.point((x,y-1),tip)
    return im


def finish(im, name):
    """以原有轮廓为界添加材质：叶尖、断层、波光、金属高光和落地暗部。"""
    if name=='leaf_bush':return shrub()
    if name=='berry_bush':return shrub(True)
    if name=='spruce_tree':return spruce()
    if name in ROCKS:return boulder(name, im.size)
    if name=='market_stall':return im
    im=im.convert('RGBA')
    old=im.copy()
    px=old.load()
    d=ImageDraw.Draw(im)
    rng=Random(name)
    w,h=im.size
    water=name.endswith(('_pool','_spring','_bubbles','_basin'))
    leaves=name.endswith(('_tree','_grass','_bloom','_bush','_flowers','_reeds')) or name in ('fern','bamboo','kelp_tuft','herb_patch','cattails','lotus_leaves')
    for y in range(1,h-1):
        for x in range(1,w-1):
            r,g,b,a=px[x,y]
            if a<230:continue
            shade=min(1,max(0,(r+g+b-148)/455))
            lum=(1-shade)
            rgb=(r+int(15*shade-11*lum), g+int(7*shade-5*lum), b+int(7*lum-10*shade))
            if px[x-1,y][3]<96 or px[x,y-1][3]<96:
                rgb=(r+10,g+10,b+3)
            if px[x,y+1][3]<96:rgb=(r-20,g-18,b-8)
            d.point((x,y),tuple(max(0,min(255,c)) for c in rgb))
    for _ in range(w*h//(26 if leaves else 42)):
        x,y=rng.randint(2,w-5),rng.randint(2,h-4)
        r,g,b,a=px[x,y]
        if a<250 or any(px[x+u,y+v]!=px[x,y] for u,v in [(1,0),(-1,0),(0,1),(0,-1)]):continue
        dark=(max(0,r-27),max(0,g-22),max(0,b-8))
        light=(min(255,r+37),min(255,g+29),min(255,b+9))
        if leaves:
            d.line([(x-1,y),(x,y+1),(x+2,y)],dark)
            d.line([(x-1,y-1),(x,y),(x+2,y-2)],light)
        elif water:
            d.line((x-2,y+1,x+2,y+1),dark)
            d.line((x,y,x+4,y),light)
        else:
            d.line((x,y,x+2,y),dark)
            d.line((x-1,y-1,x+1,y-1),light)
    im.putalpha(old.getchannel('A'))
    return im
