"""土水火金四套独立像素素材；几何、分层与像素细节均由手工绘图生成。"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import math

ROOT=Path(__file__).resolve().parents[2]
INK='#353d46'
ASSETS={}


def canvas(w,h):
    im=Image.new('RGBA',(w,h));return im,ImageDraw.Draw(im)


def poly(d,points,color,edge=None):
    d.polygon(points,fill=color)
    if edge:d.line(points+[points[0]],fill=edge,width=1)


def shadow(d,w,h,color='#655b52'):
    d.ellipse((w*.12,h-9,w*.89,h-1),fill=color)


def rock(colors=('#756457','#b29775','#d2b98d'),kind='round',ore=None):
    im,d=canvas(66,54);shadow(d,66,54)
    if kind=='slab':points=[(4,20),(19,7),(53,9),(62,31),(53,48),(10,46)]
    else:points=[(5,29),(12,15),(26,5),(44,8),(56,23),(62,41),(52,49),(18,50),(4,42)]
    poly(d,points,colors[0],INK)
    poly(d,[(8,28),(16,17),(27,9),(44,12),(48,26),(34,33),(14,36)],colors[1])
    poly(d,[(17,20),(28,11),(42,14),(37,22),(26,25),(19,29)],colors[2])
    d.line((17,35,32,30,47,35,54,29),fill=colors[2])
    d.line((27,37,24,46),fill=colors[1])
    if ore:
        for x,y in [(18,29),(36,21),(46,37),(26,42)]:
            poly(d,[(x-4,y),(x,y-5),(x+5,y-3),(x+6,y+2),(x,y+4)],ore[0],ore[1])
            d.line((x-1,y-2,x+2,y-2,x+3,y),fill=ore[2])
    return im


def pillar(colors=('#7c5947','#b77b51','#e0ae6e'),broken=False):
    im,d=canvas(78,114);shadow(d,78,114)
    for x,y,w,h in [(7,80,62,25),(13,56,51,27),(20,28,43,30),(25,8,35,25)]:
        poly(d,[(x,y+7),(x+8,y),(x+w-8,y+1),(x+w,y+9),(x+w-2,y+h-2),
                (x+w*.5,y+h+3),(x+3,y+h)],colors[0],INK)
        poly(d,[(x+4,y+8),(x+10,y+2),(x+w-9,y+3),(x+w-5,y+10),(x+w*.5,y+14),(x+5,y+12)],colors[2])
        poly(d,[(x+5,y+13),(x+w*.5,y+15),(x+w*.5,y+h-1),(x+5,y+h-3)],colors[1])
        d.line((x+w*.6,y+18,x+w-5,y+15),fill=colors[1])
    if broken:
        d.line((42,20,35,34,44,42,37,57,40,74),fill=colors[0],width=2)
        d.rectangle((20,42,29,46),fill=colors[2])
    return im


def crystals(colors=('#385973','#5995ae','#b4e2e4'),wide=False):
    im,d=canvas(76,82);shadow(d,76,82,'#405867')
    for x,y,h,w in [(18,73,38,13),(42,77,68,19),(61,72,41,12),(32,78,25,11)]:
        poly(d,[(x-w//2,y-h+10),(x,y-h),(x+w//2,y-h+10),(x+w//2,y-7),
                (x,y),(x-w//2,y-6)],colors[0],INK)
        poly(d,[(x,y-h+2),(x+w//2-2,y-h+10),(x+1,y-4),(x,y-2)],colors[1])
        poly(d,[(x-w//2+2,y-h+11),(x-1,y-h+3),(x-1,y-6),(x-w//2+2,y-10)],colors[2])
        d.line((x+1,y-h+14,x+3,y-h+19),fill='#f3e9c9')
    return im


def fossil():
    im=rock(('#92765d','#bc9d78','#dbbd8c'),'slab');d=ImageDraw.Draw(im)
    for i in range(20):
        t=i*.38;r=1+i*.6
        x,y=round(31+math.cos(t)*r),round(27+math.sin(t)*r)
        d.ellipse((x-1,y-1,x+1,y+1),fill='#ecd6a6')
    d.line((13,37,21,36,29,39,41,39,48,34),fill='#705c4b',width=2)
    return im


def bank(color=('#82614c','#b98059','#dbad72')):
    im,d=canvas(90,42);shadow(d,90,42)
    for x,y,w in [(3,24,34),(25,12,43),(56,22,31)]:
        poly(d,[(x,y+6),(x+8,y),(x+w-7,y),(x+w,y+9),(x+w-3,y+17),(x+3,y+16)],color[0],INK)
        poly(d,[(x+3,y+6),(x+9,y+2),(x+w-8,y+2),(x+w-3,y+7),(x+w-6,y+10),(x+8,y+9)],color[1])
        d.line((x+10,y+4,x+20,y+4),fill=color[2])
    return im


def shrub(colors=('#77724d','#a69b5a','#d4c27b'),flowers=False):
    im,d=canvas(48,48);shadow(d,48,48)
    for x,y in [(7,28),(14,14),(24,6),(33,16),(40,31)]:
        d.line((24,44,x,y),fill=colors[0],width=2)
        for i in range(3):
            yy=y+i*6
            poly(d,[(x,yy),(x-5,yy-3),(x-8,yy-1),(x-3,yy+3)],colors[1])
            poly(d,[(x,yy+3),(x+5,yy),(x+8,yy+2),(x+3,yy+5)],colors[2])
        if flowers:
            d.ellipse((x-3,y-3,x+3,y+3),fill='#efb36c')
            d.point((x,y),fill='#ffe9a6')
    return im


def arch(colors=('#6c6862','#9f9985','#d2c6a5'),metal=False):
    im,d=canvas(112,100);shadow(d,112,100)
    for x in [12,80]:
        poly(d,[(x,29),(x+17,25),(x+22,87),(x+27,94),(x-5,95),(x+1,80)],colors[0],INK)
        d.rectangle((x+3,34,x+8,86),fill=colors[1])
        for yy in [45,63,81]:d.line((x+1,yy,x+18,yy-2),fill=colors[2])
    poly(d,[(13,31),(22,13),(41,5),(73,5),(93,17),(100,32),(84,40),(73,24),(43,23),(28,40)],colors[1],INK)
    d.line((20,29,28,17,43,10,72,10,86,19,93,30),fill=colors[2],width=3)
    if metal:
        for x,y in [(23,23),(87,23),(20,77),(90,77)]:d.ellipse((x-2,y-2,x+2,y+2),fill='#d9c488',outline=INK)
    return im


def stall(colors=('#68594c','#a28d63','#d4bb80'),roof='#907659'):
    im,d=canvas(98,88);shadow(d,98,88)
    for x in [12,82]:d.rectangle((x,26,x+4,80),fill=colors[1],outline=INK)
    poly(d,[(5,27),(20,7),(77,7),(92,27),(92,39),(82,44),(13,44),(5,39)],roof,INK)
    for x in [17,34,51,68]:d.line((x,12,x-5,35),fill=colors[2],width=3)
    d.line((9,28,88,28),fill=colors[2],width=2)
    d.rectangle((9,56,89,77),fill=colors[0],outline=INK)
    d.rectangle((7,52,91,58),fill=colors[2],outline=INK)
    for x in [24,45,67]:d.rectangle((x,44,x+11,51),fill=colors[1],outline=INK)
    for x in [29,50,70]:d.line((x,60,x,74),fill=colors[1])
    return im


def pool(colors=('#354c59','#478e9e','#80c7cc'),bubbles=False):
    im,d=canvas(100,60)
    poly(d,[(2,28),(10,16),(31,7),(58,5),(82,12),(96,26),(96,40),(79,52),(52,57),(25,52),(8,43)],colors[0],INK)
    poly(d,[(8,29),(17,20),(34,12),(58,10),(78,17),(89,28),(89,39),(73,46),(50,51),(28,47),(14,39)],colors[1])
    d.line((16,25,32,16,49,14,67,17),fill=colors[2],width=2)
    d.line((30,36,46,36),fill=colors[2]);d.line((58,28,75,28),fill=colors[2])
    if bubbles:
        for x,y,r in [(32,24,4),(66,34,6),(79,22,3)]:
            d.ellipse((x-r,y-r,x+r,y+r),fill=colors[0],outline=colors[2])
            d.line((x-2,y-2,x,y-3),fill='#ffe4a8')
    return im


def coral(fan=True):
    im,d=canvas(78,70);shadow(d,78,70,'#4d877f')
    if fan:
        paths=[[(37,65),(31,43),(17,32),(8,14)],[(37,65),(41,38),(32,19),(34,4)],
               [(38,62),(54,44),(62,25),(69,19)],[(31,43),(18,45),(5,35)],[(41,38),(50,21),(51,8)],
               [(54,44),(69,40),(74,30)],[(18,32),(19,18),(13,7)]]
        for points in paths:
            d.line(points,fill='#804f78',width=7);d.line(points,fill='#d5789b',width=5)
            d.line([(x-1,y-1) for x,y in points],fill='#f4b4b4',width=2)
            x,y=points[-1];d.ellipse((x-3,y-3,x+3,y+3),fill='#f0a5b0')
    else:
        for x,y,h in [(12,58,27),(29,65,49),(47,64,40),(62,60,31)]:
            d.rounded_rectangle((x-6,y-h,x+7,y),radius=5,fill='#608fa1',outline=INK)
            d.line((x-3,y-h+8,x-3,y-3),fill='#a0d4cd',width=2)
            d.ellipse((x-6,y-h,x+7,y-h+9),fill='#badfd5',outline='#56828f')
            d.ellipse((x-3,y-h+2,x+4,y-h+6),fill='#3a637e')
    return im


def clam():
    im,d=canvas(66,46);shadow(d,66,46,'#4d877f')
    poly(d,[(7,26),(4,18),(11,7),(28,2),(48,5),(61,19),(58,29),(34,37)],'#8f729d',INK)
    for x in [12,22,32,42,52]:d.line((33,32,x,9),fill='#d0b9d0',width=3)
    d.ellipse((8,23,59,41),fill='#b995b0',outline=INK)
    d.ellipse((12,23,55,34),fill='#765e8c')
    d.ellipse((26,20,41,34),fill='#e6e4d1',outline='#bcbac9')
    d.ellipse((28,21,33,25),fill='#fff4d9')
    return im


def kelp():
    im,d=canvas(56,76);shadow(d,56,76,'#4d877f')
    for x,h,lean in [(9,45,-3),(24,65,5),(39,53,-4),(47,35,2)]:
        pts=[(x,70),(x-3,53),(x+lean,39),(x-3,70-h+8),(x+lean,70-h)]
        d.line(pts,fill='#316d70',width=5)
        d.line([(a-1,b) for a,b in pts],fill='#72b8a1',width=2)
        for yy in range(70-h+12,62,13):
            poly(d,[(x,yy),(x-8,yy-6),(x-9,yy-12),(x-2,yy-8)],'#5fa88f')
            poly(d,[(x+1,yy+3),(x+8,yy-1),(x+10,yy-7),(x+4,yy-4)],'#9bceac')
    return im


def driftwood(charred=False):
    im,d=canvas(88,46);shadow(d,88,46)
    colors=('#4b454c','#756064','#a78376') if charred else ('#777365','#b1a681','#dfcda4')
    poly(d,[(3,31),(19,25),(33,16),(43,3),(48,5),(45,19),(66,18),(80,9),(83,13),
            (69,28),(80,36),(75,41),(50,33),(32,35),(12,41)],colors[0],INK)
    d.line((10,34,32,28,46,26,66,24,77,15),fill=colors[1],width=4)
    d.line((25,30,39,22,43,10),fill=colors[2],width=2)
    if charred:d.line((33,30,43,28,49,30,58,27),fill='#eea15d')
    return im


def anemone():
    im,d=canvas(54,52);shadow(d,54,52,'#4d877f')
    for i in range(12):
        x=5+i*4;y=10+int(8*math.sin(i*.9))
        d.line((27,44,x,y+10,x+2,y),fill='#986caa',width=3)
        d.line((27,43,x+1,y+9,x+2,y+1),fill='#dab3d7')
        d.ellipse((x,y-1,x+4,y+3),fill='#eed8e2')
    d.ellipse((17,34,38,47),fill='#a487b5',outline=INK)
    d.ellipse((23,36,32,41),fill='#5c6695')
    return im


def shells():
    im,d=canvas(50,28)
    for x,y,r in [(11,18,9),(31,19,12),(43,10,6)]:
        d.pieslice((x-r,y-r,x+r,y+r),180,360,fill='#a2c9cf',outline='#547d91')
        for dx in [-4,0,4]:d.line((x,y,x+dx,y-r+3),fill='#e0e7d6')
    return im


def waterfall():
    im=pillar(('#4c7283','#7ea7ac','#bed7cb'));d=ImageDraw.Draw(im)
    poly(d,[(25,22),(52,22),(52,45),(57,64),(54,97),(17,97),(21,64),(25,44)],'#4c9db8',INK)
    for x in [27,33,41,48]:d.line((x,26,x-1,56,x+2,78,x,96),fill='#c7e7e4',width=2)
    d.ellipse((13,92,61,107),fill='#7ac1cd',outline='#3f7e9a')
    d.arc((18,94,56,104),0,180,fill='#e0eee2',width=2)
    return im


def flame_flower():
    im,d=canvas(54,48);shadow(d,54,48)
    for x,y in [(12,31),(29,23),(43,33)]:
        d.line((x,43,x,y),fill='#745b55',width=2)
        poly(d,[(x,y+5),(x-8,y-1),(x-4,y-11),(x,y-5),(x+3,y-16),(x+8,y-5),(x+7,y+3)],'#cb6754',INK)
        poly(d,[(x-3,y+1),(x-3,y-4),(x+2,y-8),(x+5,y-2),(x+2,y+3)],'#f3b75f')
        d.point((x+1,y-2),fill='#ffdf8c')
    return im


def ember_tree(copper=False):
    im,d=canvas(96,112);shadow(d,96,112)
    colors=('#4e494d','#79615a','#a77a61') if not copper else ('#485d58','#a17c50','#deb078')
    paths=[[(47,104),(47,48),(37,25),(38,7)],[(46,72),(23,54),(15,28),(6,20)],
           [(49,53),(67,33),(73,9)],[(51,84),(72,65),(84,45)],[(27,56),(12,56),(5,46)],
           [(65,36),(88,22),(90,10)]]
    for pts in paths:
        d.line(pts,fill=INK,width=9);d.line(pts,fill=colors[1],width=6)
        d.line([(x-1,y) for x,y in pts],fill=colors[2],width=2)
    if copper:
        for x,y in [(14,31),(38,13),(70,15),(81,45),(89,17)]:
            poly(d,[(x,y-7),(x+10,y-3),(x+8,y+5),(x-3,y+5),(x-6,y)],'#5c8c74',INK)
            d.line((x-2,y,x+6,y),fill='#a7be84')
    else:
        for x,y in [(15,29),(38,12),(74,14),(83,47),(9,47)]:
            poly(d,[(x-2,y+2),(x-4,y-3),(x,y-10),(x+3,y-3),(x+2,y+2)],'#ed9c58')
            d.line((x,y-4,x,y),fill='#ffdc87')
    return im


def vent():
    im=bank(('#716654','#ada16a','#e0d182'));d=ImageDraw.Draw(im)
    d.ellipse((34,19,60,30),fill='#514b50',outline='#d5c36d')
    for x,y in [(37,11),(50,4),(58,13)]:
        d.ellipse((x-6,y-2,x+5,y+9),fill='#c6c5a0')
        d.arc((x-4,y-1,x+4,y+6),180,300,fill='#e6dfb2')
    return im


def nest():
    im,d=canvas(72,46);shadow(d,72,46)
    d.ellipse((6,13,66,42),fill='#6b5650',outline=INK)
    for x,y in [(16,27),(26,33),(43,34),(58,27),(34,15)]:
        poly(d,[(x-8,y),(x,y-5),(x+8,y),(x+6,y+5),(x-6,y+5)],'#a57559',INK)
        d.line((x-4,y,x+4,y),fill='#d2aa77')
    for x,y in [(29,25),(42,22)]:
        d.ellipse((x-5,y-10,x+5,y+4),fill='#b5a297',outline=INK)
        d.line((x-2,y-6,x+2,y-3,x,y+1),fill='#f1c57f')
    return im


def gears():
    im,d=canvas(78,54);shadow(d,78,54)
    for x,y,r,color in [(24,29,17,'#a18b59'),(53,37,14,'#7e9587'),(51,15,10,'#b29660')]:
        pts=[]
        for i in range(32):
            a=i*math.tau/32;rr=r if i%4 in [0,1] else r-4
            pts.append((round(x+math.cos(a)*rr),round(y+math.sin(a)*rr)))
        poly(d,pts,color,INK)
        d.ellipse((x-r+5,y-r+5,x+r-5,y+r-5),outline='#d0bf87',width=2)
        d.ellipse((x-4,y-4,x+4,y+4),fill='#485754',outline=INK)
    return im


def coil():
    im,d=canvas(62,44);shadow(d,62,44)
    for y in [12,18,24,30]:
        d.ellipse((6,y-5,53,y+10),fill='#665c4c',outline=INK)
        d.arc((8,y-4,51,y+7),0,345,fill='#c18d52',width=3)
        d.arc((11,y-2,48,y+4),190,325,fill='#e2bb75',width=2)
    d.line((52,28,58,24,58,8),fill='#bd965f',width=3)
    return im


def machine(kind='core'):
    im,d=canvas(76,94);shadow(d,76,94)
    poly(d,[(15,39),(24,28),(54,28),(64,39),(64,79),(53,88),(21,87),(11,78)],'#536660',INK)
    poly(d,[(18,42),(26,34),(52,34),(57,42),(55,78),(21,78)],'#83927c')
    d.rectangle((23,46,53,70),fill='#364f53',outline='#b4b38c')
    if kind=='core':
        d.ellipse((28,48,48,68),fill='#71b6a4',outline='#d4d99e',width=2)
        d.line((35,52,35,63),fill='#edf0bd',width=2)
        for x in [26,49]:d.line((x,22,x,42),fill='#be9a5e',width=3)
        poly(d,[(26,21),(33,12),(43,12),(50,21),(45,28),(31,28)],'#9cb69b',INK)
    else:
        d.ellipse((25,47,52,72),fill='#493e46',outline='#b88e57',width=3)
        poly(d,[(32,67),(30,58),(36,50),(38,57),(44,51),(48,63),(43,69)],'#e6a960')
        d.rectangle((21,9,34,36),fill='#697469',outline=INK)
        for yy in [14,21,28]:d.line((23,yy,32,yy),fill='#a9ad88')
    return im


def barrel():
    im,d=canvas(46,60);shadow(d,46,60)
    d.rounded_rectangle((7,8,39,53),radius=5,fill='#96754e',outline=INK)
    d.rectangle((10,10,16,48),fill='#b39963')
    for yy in [16,42]:d.rectangle((7,yy,39,yy+4),fill='#577067',outline=INK)
    d.ellipse((7,4,39,16),fill='#7c7759',outline=INK)
    d.ellipse((11,7,34,12),outline='#c3b67a')
    d.rectangle((27,27,33,36),fill='#665c4c')
    return im


def pipe():
    im,d=canvas(88,54);shadow(d,88,54)
    poly(d,[(6,30),(6,16),(54,16),(61,9),(76,9),(82,16),(82,44),(64,44),(64,31)],'#596d67',INK)
    d.rectangle((9,18,55,24),fill='#b0b697')
    d.rectangle((66,17,76,39),fill='#8b9b80')
    for x in [17,46]:d.rectangle((x,13,x+5,34),fill='#9a875d',outline=INK)
    d.ellipse((60,37,85,49),fill='#3c5656',outline='#c0aa70',width=2)
    return im


def add(biome,name,label,draw,cut=0,angle=0,period=0,front=True):
    ASSETS[(biome,name)]={'label':label,'draw':draw,'cut':cut,'angle':angle,'period':period,'front':front}


def catalog():
    add('earth','sandstone_stack','风蚀层岩',lambda:pillar())
    add('earth','quartz_cluster','石英簇',lambda:crystals(('#79627d','#b09ab3','#eadad7')))
    add('earth','fossil_slab','螺旋化石',fossil)
    add('earth','clay_bank','黏土堆',bank)
    add('earth','flint_boulder','燧石岩',lambda:rock(('#565761','#8d8991','#c1bcb2'),'round',('#575467','#343b4a','#c4bcbc')))
    add('earth','salt_crust','盐晶地',lambda:bank(('#9c927d','#d8cbb0','#f5e8cc')),front=False)
    add('earth','iron_seam','生铁矿脉',lambda:rock(ore=('#9e6851','#5c4f48','#dfab72')))
    add('earth','coal_outcrop','煤岩',lambda:rock(('#383e49','#59606b','#8f9191')))
    add('earth','dry_shrub','旱地灌丛',lambda:shrub(),40,1.2,3.2,False)
    add('earth','tumble_grass','沙草',lambda:shrub(('#8b814b','#b6ac67','#e5cf87')),39,1.8,2.8,False)
    add('earth','broken_column','残破岩柱',lambda:pillar(('#6e6d62','#a5a18b','#d7cead'),True))
    add('earth','cave_stalagmites','石笋',lambda:crystals(('#685d55','#a28f77','#d0bca0')))
    add('earth','sinkhole','流沙涡',lambda:pool(('#947650','#b9965f','#dbc08a'),True),front=False)
    add('earth','stone_arch','岩石门',arch)
    add('earth','ochre_crag','赭石岩',lambda:rock(('#875545','#bd7b55','#e4b17c')))
    add('earth','stone_stall','石市摊棚',lambda:stall())
    add('water','fan_coral','扇珊瑚',coral,60,.6,3.4)
    add('water','tube_coral','管珊瑚',lambda:coral(False))
    add('water','pearl_clam','珍珠贝',clam)
    add('water','kelp_tuft','海藻',kelp,67,1.4,3.0)
    add('water','driftwood','浮木',driftwood)
    add('water','ice_spires','冰玉簇',crystals)
    add('water','silverfish_pool','银鳞鱼池',lambda:pool(),front=False)
    add('water','silk_anemone','绢丝海葵',anemone,44,1.3,3.2)
    add('water','blue_shells','贝壳滩',shells,front=False)
    add('water','sea_arch','海蚀石门',lambda:arch(('#507988','#7fa8ad','#c9dcd1')))
    add('water','tidal_pool','潮汐水洼',lambda:pool(('#3e7184','#62acba','#b4deda')),front=False)
    add('water','reef_pillar','礁岩柱',lambda:pillar(('#416d78','#719b9a','#a7c8b3')))
    add('water','coral_stall','贝市篷棚',lambda:stall(('#536d79','#94b6b4','#e3d8b3'),'#8d81ab'))
    add('water','ice_boulder','冰岩',lambda:rock(('#668b9f','#a8cdd5','#deebe5')))
    add('water','sea_grass','潮生草',lambda:shrub(('#346b6b','#5ca69a','#a9d3b0')),40,1.3,2.8,False)
    add('water','waterfall_stone','飞瀑岩',waterfall)
    add('fire','lava_basin','熔岩池',lambda:pool(('#62434d','#da724e','#ffd282'),True),front=False)
    add('fire','obsidian_spires','黑曜石簇',lambda:crystals(('#363b4e','#636276','#a599aa')))
    add('fire','sulfur_vent','硫磺喷口',vent)
    add('fire','ember_tree','余烬枯树',ember_tree,96,.4,3.4)
    add('fire','ash_drift','积灰堆',lambda:bank(('#66616a','#9e9394','#ccbbb0')),front=False)
    add('fire','fire_bloom','焰花',flame_flower,41,1.5,2.4,False)
    add('fire','ember_crystal','炽晶簇',lambda:crystals(('#8c484b','#dc8156','#ffd496')))
    add('fire','fire_ore','火铜岩',lambda:rock(('#57535d','#8a6d67','#b8977b'),'round',('#ce7e52','#824d48','#f5c780')))
    add('fire','scale_nest','熔鳞巢',nest)
    add('fire','basalt_stack','玄武岩柱',lambda:pillar(('#353c4c','#626170','#99929c')))
    add('fire','charred_log','炭化枯木',lambda:driftwood(True))
    add('fire','cinder_grass','灰烬草',lambda:shrub(('#66515a','#af7861','#dfac7a')),40,1.2,2.8,False)
    add('fire','fire_arch','灼岩石门',lambda:arch(('#484452','#8e6561','#cb9775')))
    add('fire','forge_stall','炉火摊棚',lambda:stall(('#544853','#9d705b','#d8aa74'),'#a6574c'))
    add('fire','hot_spring','地热泉',lambda:pool(('#72565a','#ae8e78','#d9c5a4'),True),front=False)
    add('fire','lava_bubbles','熔泡池',lambda:pool(('#62444e','#a64f48','#edaa68'),True),front=False)
    add('gold','copper_tree','铜锈树',lambda:ember_tree(True),96,.3,3.8)
    add('gold','iron_outcrop','精铁矿',lambda:rock(('#4a605e','#85948a','#c2c9b1'),'round',('#b5bcb0','#526c69','#e5dec0')))
    add('gold','silver_crystal','秘银晶簇',lambda:crystals(('#526875','#98b5bb','#e4e3cb')))
    add('gold','magnet_spires','磁铁晶柱',lambda:crystals(('#354a56','#5d7b7d','#abbca7')))
    add('gold','gear_heap','齿轮残堆',gears)
    add('gold','wire_coil','导灵线圈',coil)
    add('gold','core_pedestal','机核基座',machine)
    add('gold','gold_sand','金沙堆',lambda:bank(('#897345','#c5a45c','#edcf84')),front=False)
    add('gold','rusty_barrel','锈桶',barrel)
    add('gold','broken_pipe','残破管道',pipe)
    add('gold','steel_arch','钢穹门',lambda:arch(('#455d5c','#83998c','#c9c8a5'),True))
    add('gold','metal_stall','铸铁摊棚',lambda:stall(('#4f6260','#8d9e87','#c8bb86'),'#5e8c7d'))
    add('gold','copper_boulders','铜绿矿石',lambda:rock(('#5e6c5a','#99a47a','#c8c891'),'round',('#74a48b','#435f5a','#b8d0a3')))
    add('gold','iron_pillar','铆钉铁柱',lambda:pillar(('#435658','#819080','#b6b99b'),True))
    add('gold','cable_reeds','导线草',lambda:shrub(('#53675e','#9eaa75','#d4c685')),40,.8,3.2,False)
    add('gold','furnace','旧熔炉',lambda:machine('furnace'))


catalog()


def main():
    for biome in ['earth','water','fire','gold']:
        dest=ROOT/f'res/content/scenery/{biome}';dest.mkdir(parents=True,exist_ok=True)
        sheet=Image.new('RGB',(1120,1120),'#293f40');d=ImageDraw.Draw(sheet)
        font=ImageFont.truetype(str(ROOT/'res/font/Uranus_Pixel_11Px.ttf'),19)
        for i,((_,name),spec) in enumerate((k,v) for k,v in ASSETS.items() if k[0]==biome):
            im=spec['draw']();im.save(dest/(name+'.png'),optimize=True)
            x,y=i%4*280,i//4*280;d.rectangle((x+6,y+6,x+273,y+273),fill='#3f5654')
            sprite=im.resize((im.width*2,im.height*2),Image.Resampling.NEAREST)
            sheet.paste(sprite,(x+140-sprite.width//2,y+243-sprite.height),sprite)
            d.text((x+140,y+258),spec['label'],font=font,fill='#f5e4be',anchor='mm')
        sheet.save(Path(__file__).with_name(f'{biome}_assets.png'))
    print('生成土水火金独立景物64张')


if __name__=='__main__':main()
