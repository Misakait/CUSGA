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
    # 薄影只压住脚部，透明墨色让原有地表纹理透出来。
    tone = bytes.fromhex(color[1:])
    d.ellipse((int(w*.12), h-9, int(w*.88), h-2), fill=(*tone, 74))
    d.ellipse((int(w*.24), h-8, int(w*.75), h-3), fill=(39, 40, 44, 94))


def sandstone():
    im,d=canvas(78,114)
    shadow(d,78,114)
    # 风从右面侵蚀岩腰，左侧留下一条逐层退缩的风化脊。
    cliff=[(6,97),(10,91),(20,86),(24,76),(19,72),(20,65),(30,60),
           (33,47),(26,43),(24,35),(18,31),(19,23),(25,16),(40,12),
           (55,13),(64,18),(66,26),(59,32),(53,34),(49,44),(43,48),
           (42,60),(51,63),(49,69),(41,72),(42,80),(53,83),(53,88),
           (63,91),(68,100),(60,104),(37,109),(13,105)]
    poly(d,cliff,'#8b5348','#59414a')
    poly(d,[(19,24),(26,17),(40,13),(54,14),(63,19),(60,23),(48,27),(32,28)],'#e6ac78')
    poly(d,[(19,25),(33,29),(49,28),(62,23),(59,28),(44,34),(30,34),(22,31)],'#c6805a')
    poly(d,[(25,34),(38,36),(48,34),(42,40),(39,45),(33,45),(28,42)],'#d39669')
    poly(d,[(32,48),(39,48),(36,56),(34,61),(29,63)],'#c48660')
    poly(d,[(20,66),(30,62),(40,61),(49,64),(43,67),(30,69),(21,69)],'#df9f68')
    poly(d,[(25,72),(37,72),(35,77),(37,81),(26,85),(22,85)],'#b87255')
    poly(d,[(10,93),(22,86),(34,81),(44,81),(52,85),(48,88),(31,94),(17,97)],'#d19161')
    poly(d,[(8,97),(18,98),(40,93),(53,88),(57,92),(44,98),(25,103),(12,102)],'#b97352')
    for line in [[(25,21),(36,17),(43,17)],[(31,31),(40,32),(47,30)],[(27,39),(33,41),(37,41)],
                 [(25,66),(31,65),(36,65)],[(17,94),(26,90),(33,89)]]:
        d.line(line,fill='#f2c38a')
    for line in [[(56,16),(52,19),(50,23)],[(35,35),(33,38)],[(49,94),(45,98),(43,99)]]:
        d.line(line,fill='#9b634f')
    for x,y in [(8,104),(64,105),(66,96)]:
        poly(d,[(x-3,y),(x,y-3),(x+4,y-2),(x+5,y),(x+1,y+2)],'#a87054')
        d.line((x-1,y-2,x+2,y-2),fill='#d49b6e')
    return im


def reef_pillar():
    im,d=canvas(78,114)
    shadow(d,78,114,'#375f69')
    silhouette=[(7,97),(14,83),(15,71),(22,62),(20,53),(14,50),(14,41),
                (20,33),(24,22),(37,17),(41,11),(55,12),(64,20),(65,32),
                (59,41),(53,46),(51,58),(58,63),(60,71),(54,79),(59,86),
                (70,91),(70,102),(56,107),(32,108),(21,104),(11,104)]
    poly(d,silhouette,'#416a72','#334e63')
    poly(d,[(15,44),(22,35),(25,24),(38,19),(43,13),(55,14),(61,20),(57,26),
            (44,29),(40,37),(28,39),(22,47)],'#8ab6a3')
    poly(d,[(16,46),(25,43),(30,39),(40,39),(47,31),(58,28),(56,35),(46,43),
            (44,53),(34,57),(31,64),(21,64),(24,55)],'#63968c')
    poly(d,[(17,75),(23,66),(35,63),(43,57),(51,60),(55,65),(49,69),(35,73),
            (33,81),(21,88),(15,90)],'#70a194')
    poly(d,[(10,97),(18,89),(25,87),(34,80),(41,79),(41,85),(34,94),(23,100),(12,100)],'#80aa94')
    # 潮蚀孔有亮下唇与深后壁，远景仍能辨出礁石上的空腔。
    for x,y,r in [(43,24,4),(28,31,2),(32,45,4),(48,35,2),(42,65,3),(25,78,3),(51,90,4),(57,95,2)]:
        d.ellipse((x-r,y-r+1,x+r,y+r+1),fill='#95bcb0')
        d.ellipse((x-r,y-r,x+r,y+r-1),fill='#385b67')
        d.line((x-r+1,y-r+1,x,y-r),fill='#304e61')
    for x,y in [(17,92),(20,91),(43,100),(46,101),(49,99),(55,19)]:
        d.ellipse((x-2,y-2,x+1,y+1),fill='#c3d2ab')
        d.point((x,y),fill='#738f80')
    return im


def basalt():
    im,d=canvas(78,114)
    shadow(d,78,114)
    # 各节理柱独立断裂，后排高柱透出，前排矮柱压住岩根。
    for x,y,w,h in [(51,75,21,54),(29,80,24,69),(11,90,20,48),
                    (41,100,22,48),(21,105,24,36),(5,101,14,20),(59,103,14,25)]:
        top=y-h
        cap=[(x,top+5),(x+w//3,top),(x+w-5,top+1),(x+w,top+6),
             (x+w-5,top+10),(x+5,top+9)]
        poly(d,[(x,top+5),(x+w,top+6),(x+w-2,y-4),(x+w-6,y),
                (x+5,y+2),(x,y-2)],'#4d4658','#373646')
        poly(d,[(x+1,top+6),(x+5,top+8),(x+6,y),(x+1,y-2)],'#888094')
        poly(d,[(x+6,top+8),(x+w-6,top+9),(x+w-7,y-1),(x+7,y+1)],'#676377')
        poly(d,cap,'#a49aa7','#494756')
        d.line((x+2,top+5,x+w//3,top+1,x+w-6,top+2),fill='#c1b2b5')
        if h>40:
            d.line((x+5,top+14,x+7,top+24,x+6,top+28),fill='#565364')
    for x,y in [(15,100),(48,99),(55,93)]:
        d.line((x,y,x+3,y-2,x+5,y-2),fill='#c27661')
    return im


def iron_pillar():
    im,d=canvas(78,114)
    shadow(d,78,114)
    # 废铆梁带开孔和断面，轮廓中间保留一条可看到地面的空隙。
    frame='#34494e'
    poly(d,[(13,98),(25,90),(57,91),(68,100),(66,107),(28,110),(10,105)],'#615c4e',frame)
    poly(d,[(13,98),(25,91),(55,92),(64,98),(48,103),(26,104)],'#b49768',frame)
    for x in (23,44):
        poly(d,[(x,17),(x+8,18),(x+7,92),(x+4,100),(x-4,98)],'#5d766e',frame)
        d.line((x+1,21,x-1,94),fill='#b1b399',width=2)
    for vertices in [[(28,31),(31,28),(47,47),(45,54)],[(27,53),(44,38),(47,43),(28,62)],
                     [(26,67),(29,64),(45,81),(43,90)],[(26,89),(44,71),(46,76),(26,96)]]:
        poly(d,vertices,'#78907d',frame)
    for y in (24,57,87):
        poly(d,[(21,y),(50,y-2),(54,y+2),(52,y+8),(24,y+10),(19,y+7)],'#8b7959',frame)
        d.line((21,y+1,49,y-1),fill='#cab484')
        for x in (25,46):
            d.rectangle((x,y+3,x+2,y+5),fill='#344d4e')
            d.point((x,y+2),fill='#d4c59f')
    poly(d,[(17,18),(20,11),(29,13),(33,8),(37,12),(40,6),(47,11),(55,9),
            (58,15),(53,21),(28,24),(19,22)],'#676752',frame)
    poly(d,[(20,17),(23,13),(30,15),(33,11),(36,15),(42,10),(46,13),(53,12),
            (50,16),(29,19)],'#c19b66')
    for x,y in [(19,98),(57,98),(28,103),(49,102)]:
        d.rectangle((x,y,x+2,y+2),fill=frame)
        d.point((x,y),fill='#d4c196')
    return im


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


def crystals(colors=('#385973','#5995ae','#b4e2e4'), habit='ice'):
    im,d=canvas(76,82)
    shadow(d,76,82,'#405867')
    # 从晶根向尖端斜生，晶头、解理方向和群生轮廓按矿种区分。
    forms={
        'ice': [(23,71,7,31,8),(48,73,56,19,10),(39,74,31,6,10),(55,75,70,40,5),(24,76,22,50,6)],
        'quartz': [(19,70,10,43,6),(29,72,24,27,8),(44,71,55,11,9),(55,74,69,43,6),(37,76,36,40,10),(19,76,12,61,4)],
        'obsidian': [(17,73,19,48,6),(27,74,11,25,8),(39,75,49,5,12),(53,74,67,40,7),(44,77,49,54,6)],
        'ember': [(23,72,7,46,7),(37,71,27,11,11),(48,72,58,27,8),(29,75,25,45,7),(50,76,68,53,6)],
        'silver': [(24,73,15,22,7),(43,72,46,11,8),(55,73,69,42,5),(34,76,34,41,6)],
        'magnet': [(20,71,17,39,9),(46,72,55,20,12),(38,77,39,49,10)],
        'cave': [(15,75,12,39,7),(29,75,31,12,12),(49,75,45,33,10),(61,75,64,47,6),(35,77,37,53,7)]
    }
    for x,y,tip,top,r in forms[habit]:
        shoulder=top+(r//2 if habit=='magnet' else r+3)
        contour=[(x-r,y-4),(tip-r,shoulder),(tip,top),(tip+r,shoulder-2),(x+r,y-6),(x+2,y+1)]
        poly(d,contour,colors[0],INK)
        poly(d,[(tip-r+1,shoulder),(tip,top+2),(tip+1,shoulder+3),(x+1,y-4),(x-r+1,y-5)],colors[1])
        poly(d,[(tip-r+1,shoulder),(tip,top+2),(tip-1,shoulder+2),(x-r+3,y-10)],colors[2])
        poly(d,[(tip+1,top+3),(tip+r-1,shoulder-2),(tip+2,shoulder+3)],colors[1])
        if habit not in ('obsidian','cave','magnet'):
            d.line((tip-r+2,shoulder+2,tip-2,shoulder+5),fill=colors[2])
        if habit=='cave':
            for step in (.51,.70,.84):
                px,py=round(tip+(x-tip)*step),round(top+(y-top)*step)
                d.line((px-r+2,py,px,py+2,px+r-2,py),fill=colors[1])
    for x,y,s in [(8,75,4),(60,75,5),(25,78,3)]:
        poly(d,[(x-s,y),(x-1,y-s),(x+3,y-s+1),(x+s+1,y),(x+1,y+2)],colors[0])
        d.line((x-s+1,y-1,x-1,y-s+1,x+2,y-s+1),fill=colors[1])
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
    dark,mid,light=color
    edge=[(4,31),(13,27),(17,22),(27,21),(33,16),(45,14),(52,7),(60,8),
          (69,16),(68,18),(76,21),(80,29),(86,32),(82,35),(62,37),(50,35),
          (37,39),(14,38),(7,35),(3,35)]
    poly(d,edge,dark)
    poly(d,[(7,31),(15,28),(19,23),(28,23),(35,17),(47,16),(54,9),(61,10),
            (67,17),(63,18),(54,18),(49,24),(37,25),(29,29),(19,29),(13,33)],mid)
    poly(d,[(22,34),(36,30),(41,26),(52,25),(60,20),(70,21),(76,27),(71,30),
            (61,29),(53,32),(38,32),(32,35)],mid)
    d.line((17,26,21,24,28,24,35,19,41,18),fill=light,width=2)
    d.line((47,18,54,11,60,11),fill=light,width=2)
    d.line((43,28,50,27,57,23),fill=light)
    for x,y in [(6,36),(21,39),(78,33),(83,36),(36,35)]:
        d.line((x-2,y,x,y-1,x+2,y-1),fill=mid,width=2)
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


def grass(habitat):
    im,d=canvas(48,48)
    palette={'dune':('#74674c','#a59852','#ddba70'),'tide':('#386e72','#4b9588','#93bfa0'),
             'ash':('#65505d','#aa705b','#ce966a'),'wire':('#52635f','#8b8c67','#c2a56c')}
    dark,mid,lit=palette[habitat]
    shadow(d,48,48)
    # 叶尖朝向风口，同一丛里有扭折、贴地和前伸的不同叶姿。
    if habitat=='tide':
        blades=[[(19,42),(11,32),(7,20),(3,16),(9,17),(13,26),(16,29)],
                [(22,42),(18,30),(18,20),(13,12),(12,7),(17,10),(23,20),(22,30)],
                [(23,42),(24,31),(29,21),(28,14),(31,8),(34,6),(32,14),(34,21),(29,32)],
                [(26,43),(30,38),(32,29),(39,22),(43,23),(39,27),(36,34),(35,39)],
                [(17,43),(10,38),(7,34),(4,31),(11,33),(15,38)]]
        for pts in blades:
            poly(d,pts,mid)
            d.line(pts[:4], fill=dark)
            d.line(pts[3:5], fill=lit)
    elif habitat=='wire':
        for path in [[(17,43),(11,34),(11,23),(6,19),(6,14)],[(22,43),(21,29),(25,20),(24,9)],
                     [(30,43),(30,34),(37,27),(38,21)],[(20,43),(15,37),(15,30)],
                     [(25,43),(27,37),(34,35),(42,29)]]:
            d.line(path,fill=dark,width=3)
            d.line([(x-1,y) for x,y in path],fill=mid)
            x,y=path[-1]
            d.rectangle((x-2,y-2,x+1,y+1),fill=lit)
    else:
        for x,y,bend,root in [(2,25,10,22),(7,16,12,21),(11,10,14,24),(23,15,22,25),
                               (31,4,27,25),(41,12,35,29),(45,28,39,30),(13,29,17,27)]:
            # 干叶较长，炭草则露出被烧断的短尖。
            tip=y+6 if habitat=='ash' and x%2 else y
            pts=[(root-2,43),(bend-2,32),(x,tip),(bend+1,29),(root+2,42)]
            poly(d,pts,mid if x%3 else dark)
            d.line((bend,31,x,tip),fill=lit)
        if habitat=='dune':
            for x,y in [(11,11),(30,7),(40,15)]:
                d.line((x+1,y+5,x-2,y-1),fill=dark,width=2)
                d.line((x-2,y+1,x-3,y-1),fill=lit,width=2)
    for start,end in [((13,42),(19,43)),((23,44),(29,43)),((32,42),(35,40))]:
        d.line((start,end),fill=dark,width=2)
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


def pool(colors=('#354c59','#478e9e','#80c7cc'),kind='fish'):
    im,d=canvas(100,60)
    edge,body,shine=colors
    rim=[(4,30),(12,25),(12,19),(21,15),(32,15),(40,8),(55,7),(62,11),(70,11),
         (79,16),(79,20),(89,23),(94,30),(91,37),(82,39),(77,46),(65,48),
         (58,54),(41,55),(34,50),(22,49),(18,43),(10,41),(9,37),(4,35)]
    poly(d,rim,edge)
    inner=[(9,31),(18,25),(17,21),(25,18),(35,18),(41,12),(55,11),(62,15),
           (71,15),(76,20),(75,23),(87,26),(89,30),(87,34),(77,38),(74,42),
           (62,45),(54,49),(43,49),(35,46),(24,45),(22,40),(13,37)]
    poly(d,inner,body)
    if kind=='sand':
        d.line((18,29,26,22,39,22,47,16,55,16),fill=shine,width=2)
        d.line((34,43,50,46,67,38,72,34,65,28,51,26,42,29,51,32),fill=edge,width=2)
        d.line((29,38,40,41,52,41,61,37),fill=shine)
    elif kind in ('lava','embers'):
        basalt_shade='#51404c'
        for shelf in [[(13,26),(24,20),(37,20),(32,25),(22,26),(19,30)],
                      [(49,40),(55,35),(64,35),(65,38),(57,42)],
                      [(68,21),(75,21),(81,26),(73,26)],[(25,42),(33,39),(38,41),(37,45)]]:
            poly(d,shelf,edge)
            d.line(shelf[:3],fill=shine)
        if kind=='lava':
            d.line((26,35,35,31,48,32,58,27,68,27),fill=shine,width=2)
            d.line((31,36,39,34,45,34),fill='#f5ba70')
        else:
            for x,y,r in [(37,30,3),(62,24,4),(46,42,2)]:
                d.ellipse((x-r,y-r,x+r,y+r),fill=edge)
                d.arc((x-r,y-r,x+r,y+r),175,287,fill=shine)
        for x,y in [(10,38),(83,39),(62,48)]:
            poly(d,[(x-4,y),(x-1,y-2),(x+3,y-1),(x+4,y+1),(x,y+2)],basalt_shade)
    else:
        d.line((15,30,20,28,23,24,32,23),fill=shine,width=2)
        d.line((38,20,43,16,51,15),fill=shine)
        d.line((42,46,53,46,58,44),fill=shine)
        if kind=='fish':
            for x,y in [(42,29),(60,34)]:
                poly(d,[(x-5,y+1),(x-1,y-2),(x+4,y-2),(x+6,y),
                        (x+1,y+1),(x-3,y+1),(x-6,y+4)],edge)
                d.line((x-1,y-1,x+3,y-2),fill=shine)
        if kind=='spring':
            for x,y in [(36,25),(55,19)]:
                d.arc((x-3,y-4,x+5,y+2),170,320,fill=shine)
    # 把岸边的细碎石片分成两簇，让边缘可循但不变成一圈描线。
    for x,y,w in [(7,30,3),(12,24,3),(21,16,4),(74,44,4),(80,42,2),
                  (67,49,3),(59,52,2)]:
        d.line((x-w,y,x,y-1,x+2,y-1),fill=edge,width=2)
        d.line((x-w,y-1,x-1,y-2),fill=shine)
    return im


def coral(fan=True):
    im,d=canvas(78,70);shadow(d,78,70,'#4d877f')
    if fan:
        veins=[[(37,62),(30,45),(22,36),(19,26),(10,19),(9,14)],
               [(36,61),(36,46),(31,33),(32,22),(26,14),(27,7)],
               [(37,60),(43,43),(48,36),(48,23),(54,15),(54,9)],
               [(39,58),(54,47),(58,38),(65,35),(71,24)],
               [(31,47),(21,43),(13,34),(8,32),(5,24)],[(33,33),(23,27),(21,18),(15,10)],
               [(37,46),(41,35),(38,25),(40,18),(38,10),(42,4)],[(49,36),(57,28),(59,19),(65,14)],
               [(19,27),(16,31),(10,29)],[(33,26),(37,21),(36,16)],[(51,46),(62,43),(70,36)],
               [(25,39),(24,32),(28,26)],[(57,37),(53,30),(55,23)],[(61,23),(67,23),(72,19)]]
        for i,path in enumerate(veins):
            for j,(a,b) in enumerate(zip(path,path[1:])):
                w=max(2,6-j) if i<4 else max(2,4-j)
                d.line((a,b),fill='#a15a74',width=w+1)
                d.line((a,b),fill='#e78692',width=w)
                d.line((a[0]-1,a[1],b[0]-1,b[1]),fill='#f5abb0',width=1)
        poly(d,[(23,62),(31,58),(36,50),(40,49),(40,54),(46,51),(43,58),
                (51,62),(46,65),(34,66),(26,65)],'#b47080')
        d.line((27,62,33,61,36,58),fill='#f5afa7',width=2)
    else:
        for bx,by,tx,ty,r in [(24,60,13,35,6),(35,65,29,16,9),(52,61,57,24,7),
                              (56,65,68,39,5),(40,66,43,37,8),(26,65,20,50,4)]:
            mx,my=(tx+bx)//2,(ty+by)//2
            poly(d,[(bx-r,by-3),(mx-r,my+4),(tx-r,ty+2),(tx+r,ty+2),(mx+r-1,my+4),
                    (bx+r,by-2),(bx+2,by+1)],'#527f91','#3a6178')
            poly(d,[(tx-r+1,ty+2),(tx-2,ty+4),(mx-2,my+5),(bx-1,by-1),(bx-r+2,by-3),
                    (mx-r+2,my+3)],'#80b3b3')
            d.ellipse((tx-r,ty-3,tx+r,ty+5),fill='#a5d1c7',outline='#6298a2')
            d.ellipse((tx-r+2,ty-1,tx+r-2,ty+2),fill='#436d82')
            d.line((mx+1,my+5,mx+4,my+3),fill='#74a7ad')
            d.point((mx-3,my+7),fill='#bad5c5')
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
    dark,mid,pale=('#504451','#795e60','#ac7b68') if charred else ('#736e65','#ab9980','#d7c39d')
    if charred:
        rim=[(4,32),(9,24),(22,22),(34,17),(40,7),(46,8),(45,15),(42,18),
             (57,15),(64,10),(68,11),(65,18),(75,17),(83,13),(83,19),(76,23),
             (70,25),(73,29),(80,31),(80,34),(72,35),(63,30),(46,29),(30,35),(17,38),(10,38)]
    else:
        rim=[(3,32),(7,27),(18,25),(26,23),(32,17),(36,15),(39,9),(41,5),(46,3),
             (44,9),(43,15),(38,23),(49,22),(58,19),(64,16),(69,8),(73,6),(72,14),
             (68,19),(75,17),(82,10),(84,12),(80,20),(71,25),(64,26),(70,30),
             (77,31),(81,35),(74,36),(63,32),(58,29),(51,32),(38,32),(25,37),(12,40),(6,38)]
    poly(d,rim,dark,INK)
    d.line((12,29,21,28,31,24,37,19,42,10),fill=mid,width=3)
    d.line((14,34,22,33,33,29,47,27,57,24,64,21,73,20),fill=mid,width=3)
    d.line((19,34,29,31,35,29),fill=pale)
    d.line((51,25,58,23,62,20),fill=pale)
    d.ellipse((4,27,15,39),fill=mid,outline=dark)
    d.arc((6,29,13,37),120,347,fill=pale,width=2)
    d.point((10,34),fill=dark)
    if charred:
        d.line((32,28,41,26,44,27,50,23,55,23),fill='#e18b5a',width=2)
        d.line((42,26,44,26,48,23),fill='#ffd086')
        d.line((22,25,24,28,22,30),fill=INK)
    else:
        d.line((24,27,32,23,35,19),fill=pale)
        d.line((58,26,63,26,69,29),fill=mid,width=2)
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
    im,d=canvas(96,112)
    shadow(d,96,112)
    dark, bark, rim=('#514253','#87605b','#b88164') if not copper else ('#525856','#977858','#c89964')
    arms=[[(45,77),(34,68),(20,62),(16,55),(8,53),(3,46),(13,49),(12,40),
           (9,32),(15,36),(19,46),(24,54),(36,58),(41,63)],
          [(42,64),(37,49),(39,37),(33,29),(31,18),(33,8),(35,21),(40,27),
           (44,36),(45,45),(51,37),(57,34),(53,42),(47,50),(50,59)],
          [(47,84),(55,68),(65,63),(73,53),(77,42),(86,35),(83,42),(80,46),
           (78,55),(86,54),(91,50),(88,57),(77,61),(67,70),(59,74),(56,88)],
          [(47,65),(53,54),(62,47),(64,36),(67,29),(65,17),(71,23),(72,30),
           (80,24),(84,17),(84,24),(79,31),(72,35),(69,48),(62,55),(54,64)]]
    for pts in arms:
        poly(d,pts,dark,INK)
    root=[(11,105),(25,98),(36,93),(40,80),(38,68),(41,60),(45,54),(48,58),
          (50,55),(54,54),(52,63),(54,72),(60,67),(61,73),(54,88),(56,94),
          (67,100),(79,103),(70,105),(58,101),(50,99),(42,103),(36,107),(27,108),
          (32,103),(34,99),(22,104)]
    poly(d,root,dark,INK)
    for pts in [[(16,42),(22,54),(36,59),(42,67),(39,67),(33,62),(21,59)],
                [(35,23),(42,34),(43,45),(40,50),(41,37)],[(44,63),(48,58),(45,72),
                (47,82),(42,94),(34,99),(39,88),(42,77)],[(52,88),(58,73),(65,67),
                (75,58),(68,66),(60,75)],[(55,55),(64,46),(67,36),(69,33),(67,47)]]:
        poly(d,pts,bark)
    d.line((19,102,36,96,40,89),fill=bark,width=2)
    if copper:
        # 铜片状叶丛呈斜披形，顶面亮色和铜绿背面连成几个大色块。
        for x,y,s in [(23,41,9),(8,36,7),(13,48,6),(30,18,9),(39,13,6),
                      (64,19,9),(75,19,10),(86,13,7),(84,38,8),(74,47,7)]:
            poly(d,[(x-s,y),(x-s+2,y-5),(x,y-s),(x+5,y-s+2),(x+s,y-2),
                    (x+s-2,y+3),(x+2,y+7),(x-4,y+5)],'#507a70','#3e5e5e')
            poly(d,[(x-s+2,y),(x-s+3,y-4),(x,y-s+1),(x+5,y-s+1),(x+3,y-2),
                    (x-1,y+1)],'#87a987')
            d.line((x-s+3,y,x,y-4,x+4,y-5),fill='#afbe88')
        d.line((37,98,44,88,45,78),fill=rim)
    else:
        for pts in [[(36,98),(42,90),(43,83),(46,77)],[(46,72),(44,67),(46,64)],
                    [(23,56),(28,59),(34,60)],[(62,50),(65,47),(66,43)],
                    [(53,92),(55,98),(61,100)]]:
            d.line(pts,fill='#c16a52',width=2)
            d.line(pts[:2],fill='#f4b773')
        for x,y in [(33,17),(14,40),(71,31),(84,42)]:
            poly(d,[(x-2,y+1),(x-3,y-4),(x-1,y-8),(x,y-5),(x+2,y-10),
                    (x+3,y-4),(x+2,y)],'#d47a53')
            d.line((x,y-4,x+1,y-1),fill='#ffca76')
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
    add('earth','sandstone_stack','风蚀层岩',sandstone)
    add('earth','quartz_cluster','石英簇',lambda:crystals(('#79627d','#b09ab3','#eadad7'),'quartz'))
    add('earth','fossil_slab','螺旋化石',fossil)
    add('earth','clay_bank','黏土堆',bank)
    add('earth','flint_boulder','燧石岩',lambda:rock(('#565761','#8d8991','#c1bcb2'),'round',('#575467','#343b4a','#c4bcbc')))
    add('earth','salt_crust','盐晶地',lambda:bank(('#9c927d','#d8cbb0','#f5e8cc')),front=False)
    add('earth','iron_seam','生铁矿脉',lambda:rock(ore=('#9e6851','#5c4f48','#dfab72')))
    add('earth','coal_outcrop','煤岩',lambda:rock(('#383e49','#59606b','#8f9191')))
    add('earth','dry_shrub','旱地灌丛',lambda:shrub(),40,1.2,3.2,False)
    add('earth','tumble_grass','沙草',lambda:grass('dune'),39,1.8,2.8,False)
    add('earth','broken_column','残破岩柱',lambda:pillar(('#6e6d62','#a5a18b','#d7cead'),True))
    add('earth','cave_stalagmites','石笋',lambda:crystals(('#685d55','#a28f77','#d0bca0'),'cave'))
    add('earth','sinkhole','流沙涡',lambda:pool(('#947650','#b9965f','#dbc08a'),'sand'),front=False)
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
    add('water','tidal_pool','潮汐水洼',lambda:pool(('#3e7184','#62acba','#b4deda'),'tide'),front=False)
    add('water','reef_pillar','礁岩柱',reef_pillar)
    add('water','coral_stall','贝市篷棚',lambda:stall(('#536d79','#94b6b4','#e3d8b3'),'#8d81ab'))
    add('water','ice_boulder','冰岩',lambda:rock(('#668b9f','#a8cdd5','#deebe5')))
    add('water','sea_grass','潮生草',lambda:grass('tide'),40,1.3,2.8,False)
    add('water','waterfall_stone','飞瀑岩',waterfall)
    add('fire','lava_basin','熔岩池',lambda:pool(('#62434d','#da724e','#ffd282'),'lava'),front=False)
    add('fire','obsidian_spires','黑曜石簇',lambda:crystals(('#363b4e','#636276','#a599aa'),'obsidian'))
    add('fire','sulfur_vent','硫磺喷口',vent)
    add('fire','ember_tree','余烬枯树',ember_tree,96,.4,3.4)
    add('fire','ash_drift','积灰堆',lambda:bank(('#66616a','#9e9394','#ccbbb0')),front=False)
    add('fire','fire_bloom','焰花',flame_flower,41,1.5,2.4,False)
    add('fire','ember_crystal','炽晶簇',lambda:crystals(('#8c484b','#dc8156','#ffd496'),'ember'))
    add('fire','fire_ore','火铜岩',lambda:rock(('#57535d','#8a6d67','#b8977b'),'round',('#ce7e52','#824d48','#f5c780')))
    add('fire','scale_nest','熔鳞巢',nest)
    add('fire','basalt_stack','玄武岩柱',basalt)
    add('fire','charred_log','炭化枯木',lambda:driftwood(True))
    add('fire','cinder_grass','灰烬草',lambda:grass('ash'),40,1.2,2.8,False)
    add('fire','fire_arch','灼岩石门',lambda:arch(('#484452','#8e6561','#cb9775')))
    add('fire','forge_stall','炉火摊棚',lambda:stall(('#544853','#9d705b','#d8aa74'),'#a6574c'))
    add('fire','hot_spring','地热泉',lambda:pool(('#72565a','#ae8e78','#d9c5a4'),'spring'),front=False)
    add('fire','lava_bubbles','熔泡池',lambda:pool(('#62444e','#a64f48','#edaa68'),'embers'),front=False)
    add('gold','copper_tree','铜锈树',lambda:ember_tree(True),96,.3,3.8)
    add('gold','iron_outcrop','精铁矿',lambda:rock(('#4a605e','#85948a','#c2c9b1'),'round',('#b5bcb0','#526c69','#e5dec0')))
    add('gold','silver_crystal','秘银晶簇',lambda:crystals(('#526875','#98b5bb','#e4e3cb'),'silver'))
    add('gold','magnet_spires','磁铁晶柱',lambda:crystals(('#354a56','#5d7b7d','#abbca7'),'magnet'))
    add('gold','gear_heap','齿轮残堆',gears)
    add('gold','wire_coil','导灵线圈',coil)
    add('gold','core_pedestal','机核基座',machine)
    add('gold','gold_sand','金沙堆',lambda:bank(('#897345','#c5a45c','#edcf84')),front=False)
    add('gold','rusty_barrel','锈桶',barrel)
    add('gold','broken_pipe','残破管道',pipe)
    add('gold','steel_arch','钢穹门',lambda:arch(('#455d5c','#83998c','#c9c8a5'),True))
    add('gold','metal_stall','铸铁摊棚',lambda:stall(('#4f6260','#8d9e87','#c8bb86'),'#5e8c7d'))
    add('gold','copper_boulders','铜绿矿石',lambda:rock(('#5e6c5a','#99a47a','#c8c891'),'round',('#74a48b','#435f5a','#b8d0a3')))
    add('gold','iron_pillar','铆钉铁柱',iron_pillar)
    add('gold','cable_reeds','导线草',lambda:grass('wire'),40,.8,3.2,False)
    add('gold','furnace','旧熔炉',lambda:machine('furnace'))


catalog()


def main():
    from scenery_finish import finish
    for biome in ['earth','water','fire','gold']:
        dest=ROOT/f'res/content/scenery/{biome}';dest.mkdir(parents=True,exist_ok=True)
        sheet=Image.new('RGB',(1120,1120),'#293f40');d=ImageDraw.Draw(sheet)
        font=ImageFont.truetype(str(ROOT/'res/font/Uranus_Pixel_11Px.ttf'),19)
        for i,((_,name),spec) in enumerate((k,v) for k,v in ASSETS.items() if k[0]==biome):
            im=finish(spec['draw'](),name);im.save(dest/(name+'.png'),optimize=True)
            x,y=i%4*280,i//4*280;d.rectangle((x+6,y+6,x+273,y+273),fill='#3f5654')
            sprite=im.resize((im.width*2,im.height*2),Image.Resampling.NEAREST)
            sheet.paste(sprite,(x+140-sprite.width//2,y+243-sprite.height),sprite)
            d.text((x+140,y+258),spec['label'],font=font,fill='#f5e4be',anchor='mm')
        sheet.save(Path(__file__).with_name(f'{biome}_assets.png'))
    print('生成土水火金独立景物64张')


if __name__=='__main__':main()
