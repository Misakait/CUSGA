"""手绘木生态独立像素景物。透明PNG逐张输出，不使用图像模型或整图背景。"""
from pathlib import Path
import math
from PIL import Image, ImageDraw, ImageFont
from draw_pixel_scenery import crown, crown_sprigs, ground_shadow

ROOT=Path(__file__).resolve().parents[2]
DEST=ROOT/'res/content/scenery/wood'
INK='#294a3b'
LEAF=['#2c6344','#3f8648','#65ac4d','#93cc5c','#c7e486']


def poly(d,points,color,outline=None):
    d.polygon(points,fill=color)
    if outline:d.line(points+[points[0]],fill=outline,width=1)


def mass(d,x,y,w,h,palette=LEAF):
    """不规则叶团有统一左上光源，保留完整色块与少量叶簇。"""
    points=[(.03,.42),(.12,.26),(.24,.24),(.26,.13),(.43,.1),(.48,.02),(.66,.04),
            (.72,.16),(.86,.2),(.88,.34),(.98,.44),(.96,.64),(.86,.73),(.84,.85),
            (.65,.88),(.56,.97),(.36,.93),(.26,.85),(.12,.83),(.09,.66),(.02,.6)]
    poly(d,[(round(x+a*w),round(y+b*h)) for a,b in points],palette[0],INK)
    poly(d,[(x+2,y+h*.43),(x+w*.25,y+h*.23),(x+w*.6,y+h*.16),(x+w*.88,y+h*.32),
            (x+w*.92,y+h*.57),(x+w*.76,y+h*.69),(x+w*.57,y+h*.74),(x+w*.4,y+h*.84),
            (x+w*.18,y+h*.72),(x+w*.1,y+h*.6)],palette[1])
    poly(d,[(x+w*.12,y+h*.37),(x+w*.3,y+h*.19),(x+w*.5,y+h*.1),(x+w*.69,y+h*.17),
            (x+w*.83,y+h*.27),(x+w*.76,y+h*.46),(x+w*.57,y+h*.44),(x+w*.45,y+h*.57),
            (x+w*.25,y+h*.51)],palette[2])
    poly(d,[(x+w*.28,y+h*.23),(x+w*.5,y+h*.13),(x+w*.68,y+h*.21),(x+w*.7,y+h*.32),
            (x+w*.53,y+h*.38),(x+w*.43,y+h*.33),(x+w*.34,y+h*.4),(x+w*.23,y+h*.32)],palette[3])
    for u,v in [(.18,.48),(.4,.62),(.73,.53),(.6,.31),(.52,.79)]:
        xx,yy=round(x+u*w),round(y+v*h)
        poly(d,[(xx-3,yy),(xx,yy-2),(xx+4,yy),(xx+2,yy+2),(xx-1,yy+2)],palette[3 if v<.6 else 2])
        d.line((xx-1,yy+1,xx+2,yy+1),fill=palette[4 if v<.5 else 1])


def shadow(d,w,h):
    d.ellipse((w*.16,h-10,w*.88,h-2),fill='#416841')


def trunk(d,x,top,bottom,width=12,white=False):
    c=['#65654d','#b6b28a','#eee1b6','#fff0c8'] if white else ['#5e4936','#93633e','#c18a4c','#dfb268']
    poly(d,[(x-width//2,top),(x+width//2,top),(x+width//2-1,bottom-9),(x+width,bottom),
            (x+2,bottom-2),(x-5,bottom),(x-width-3,bottom),(x-width//2,bottom-9)],c[1],INK)
    poly(d,[(x-width//2+2,top+2),(x+1,top),(x,bottom-9),(x+5,bottom-2),(x-3,bottom-5),(x-width//2,bottom-1)],c[2])
    for yy in range(top+8,bottom-4,11):
        d.line((x-2,yy,x+width//2-2,yy+1),fill=c[0])
        d.point((x-width//2+2,yy+3),fill=c[3])


def birch():
    im = Image.new('RGBA',(80,116))
    d = ImageDraw.Draw(im)
    ground_shadow(d,(15,104,72,114))
    # 双干各自分叉，明亮的树皮和横向皮孔在绿荫里仍可辨认。
    poly(d,[(35,110),(38,100),(38,77),(35,53),(29,39),(29,33),(37,45),
            (39,54),(39,34),(42,34),(43,65),(47,57),(48,36),(52,27),
            (54,28),(52,42),(52,58),(45,74),(44,98),(47,106),(55,110),
            (45,109),(40,112),(36,112),(37,108),(29,111)],'#b9b69c','#535e54')
    poly(d,[(39,69),(41,71),(42,96),(44,105),(40,107),(40,101),(38,107)],'#eee0b9')
    d.line((31,39,37,50,39,67),fill='#d5ceb0',width=2)
    d.line((45,70,50,58,51,46),fill='#e9daba',width=2)
    for x,y,w in [(38,61,3),(42,73,2),(38,80,4),(41,87,3),(39,92,2),(38,100,3),(49,54,2)]:
        d.line((x,y,x+w,y-1),fill='#695f55')
    palette = ('#295649','#386c4c','#4c8a4c','#72a34f','#97bd5e','#b9d077','#d3df92')
    crown(im,[(21,43,16,15,-.14),(54,36,17,16,-.19),(39,22,18,18,.05),
              (29,33,14,12,.02),(59,28,12,11,-.05),(38,48,17,13,-.12),
              (15,51,9,11,-.17),(56,49,12,12,-.18)],palette)
    crown_sprigs(im,[(14,43,-1,4),(30,26,-1,5),(39,14,1,4),(45,21,1,5),
                      (58,33,1,5),(39,46,1,5),(21,51,-1,4)],palette)
    return im


def willow():
    im = Image.new('RGBA',(120,126))
    d = ImageDraw.Draw(im)
    ground_shadow(d,(18,113,107,124))
    poly(d,[(44,122),(55,112),(59,101),(56,79),(46,68),(38,55),
            (23,46),(26,42),(43,51),(46,44),(49,43),(48,56),(54,65),
            (61,70),(64,63),(59,43),(62,39),(69,58),(78,52),(84,37),
            (90,34),(88,48),(91,47),(98,44),(102,45),(90,54),(80,62),
            (74,76),(69,87),(69,104),(73,114),(85,121),(78,121),(68,116),
            (66,121),(59,124),(57,122),(60,114),(50,121)],'#896741','#455243')
    poly(d,[(47,58),(52,64),(61,72),(64,81),(64,99),(62,110),(56,117),
            (59,110),(61,99),(60,84),(57,75)],'#b19459')
    d.line((68,78,71,71,77,64,81,59),fill='#c1a269',width=2)
    d.line((65,90,64,102,66,110),fill='#6b593e',width=2)
    palette = ('#235749','#306c50','#418659','#5c9f5e','#80b464','#a6c671','#c2d686')
    crown(im,[(21,43,16,17,-.20),(45,40,20,20,-.11),(74,37,24,18,-.13),
              (99,41,15,14,-.17),(74,22,19,14,-.07),(55,19,18,13,.05),
              (33,30,19,17,.01),(55,35,16,13,-.06),(88,30,16,13,-.10)],palette)
    # 每绺柳条长短、垂向各异，最外侧拖长，在枝缝之间留出透光的空隙。
    for x,y,bend,length,bright in [(11,38,-4,33,False),(21,39,-6,43,True),
                                  (28,45,-4,24,False),(36,41,-2,39,True),
                                  (48,39,-4,25,False),(57,45,2,27,True),
                                  (73,39,2,24,False),(82,37,6,39,True),
                                  (91,41,6,28,False),(101,39,5,43,True),
                                  (106,39,6,27,False)]:
        line_color = '#5b9258' if bright else '#396f50'
        d.line((x,y,x+bend,y+length//2,x+bend-1,y+length),fill=line_color)
        for i in range(0,length-2,6):
            px = x+round(bend*min(1,i/(length*.55)))
            py = y+i
            side = -1 if (i//6)%2==0 else 1
            long = 8 if i<length-8 else 5
            poly(d,[(px,py),(px+side*3,py+2),(px+side*4,py+long),
                    (px+side,py+long-3)],'#85b869' if bright else '#4e8e5c')
    crown_sprigs(im,[(29,23,-1,5),(54,13,1,6),(67,27,1,4),(83,28,1,5),
                      (18,35,-1,5),(43,38,1,5),(90,39,1,4)],palette)
    return im


def blossom(d,x,y,color='#f39a9a'):
    for dx,dy in [(-3,0),(3,0),(0,-3),(0,3)]:
        d.rectangle((x+dx-1,y+dy-1,x+dx+1,y+dy+1),fill=color)
    d.rectangle((x-2,y-2,x+2,y+2),fill=color)
    d.point((x,y),fill='#ffe1a0')
    d.point((x-2,y-2),fill='#ffe4d0')


def flowering_tree():
    im = Image.new('RGBA',(104,116))
    d = ImageDraw.Draw(im)
    ground_shadow(d,(15,105,87,114))
    poly(d,[(30,111),(40,105),(45,91),(46,75),(36,62),(29,56),(21,51),
            (20,46),(29,49),(37,54),(33,39),(36,38),(41,54),(49,64),
            (55,60),(63,43),(69,36),(71,38),(67,49),(79,44),(84,44),
            (78,49),(65,56),(60,67),(55,80),(54,97),(60,106),(72,112),
            (62,112),(53,108),(49,114),(44,114),(45,107),(37,111)],
         '#795548','#454740')
    poly(d,[(48,73),(52,72),(50,91),(51,98),(48,106),(43,109),
            (47,98),(48,87)],'#b67f59')
    d.line((48,106,50,102,50,96),fill='#dca174',width=2)
    d.line((53,73,56,65,63,57),fill='#a47054',width=2)
    colors = ('#754d63','#96566b','#b16b7c','#cf8290','#e69ca0','#f1b8af','#f5d5bd')
    crown(im,[(21,44,17,15,-.13),(36,48,16,16,-.13),(65,42,20,15,-.14),
              (85,38,13,13,-.15),(73,28,17,15,-.06),(48,23,20,17,.03),
              (30,32,15,14,.05),(49,40,19,13,-.06)],colors)
    for x,y in [(18,43),(26,31),(48,17),(68,24),(80,35),(57,46),(36,48)]:
        d.line((x-2,y,x+1,y-1),fill='#fae0c4',width=2)
        d.point((x+2,y+1),fill='#c17382')
    for x,y in [(27,100),(67,107),(36,111)]:
        d.line((x,y,x+2,y-1),fill='#df9a99')
    return im


def spruce():
    im=Image.new('RGBA',(92,128));d=ImageDraw.Draw(im);shadow(d,92,128)
    trunk(d,46,75,123,12)
    colors=['#285941','#397d4a','#559c51','#87bd66','#bcda84']
    for x,y,w,h in [(4,58,84,48),(10,35,72,49),(20,15,53,48),(29,1,35,39)]:
        points=[(.5,0),(.65,.18),(.63,.24),(.8,.35),(.78,.45),(1,.68),(.95,.8),(.74,.84),
                (.65,.91),(.47,.87),(.28,.96),(.15,.86),(0,.81),(.04,.67),(.23,.43),(.21,.35),(.39,.18)]
        poly(d,[(round(x+a*w),round(y+b*h)) for a,b in points],colors[0],INK)
        poly(d,[(x+w*.49,y+2),(x+w*.58,y+h*.27),(x+w*.7,y+h*.49),(x+w*.83,y+h*.7),
                (x+w*.58,y+h*.64),(x+w*.35,y+h*.81),(x+w*.13,y+h*.72),(x+w*.34,y+h*.38)],colors[2])
        poly(d,[(x+w*.49,y+3),(x+w*.52,y+h*.26),(x+w*.43,y+h*.47),(x+w*.28,y+h*.6),
                (x+w*.41,y+h*.33)],colors[3])
        d.line((x+w*.25,y+h*.73,x+w*.41,y+h*.69),fill=colors[3])
    return im


def fern():
    im=Image.new('RGBA',(44,36));d=ImageDraw.Draw(im);shadow(d,44,36)
    for dx,dy in [(-18,-17),(-12,-26),(0,-30),(12,-26),(19,-15),(-20,-8),(20,-7)]:
        x0,y0=22,33;ex,ey=x0+dx,y0+dy
        d.line((x0,y0,ex,ey),fill='#739d4c')
        for i in range(2,8):
            t=i/8;px=x0+dx*t;py=y0+dy*t
            length=4*(1-t)+2
            for side in [-1,1]:
                poly(d,[(px,py),(px+side*length,py-2),(px+side*(length+1),py-5),
                        (px+side*1,py-2)],'#64a953' if side<0 else '#98ca68')
    return im


def leaf_bush():
    im=Image.new('RGBA',(54,40));d=ImageDraw.Draw(im);shadow(d,54,40)
    for args in [(2,13,30,25),(25,12,27,26),(13,1,32,29)]:mass(d,*args)
    for x,y in [(11,23),(26,15),(38,26)]:
        poly(d,[(x-4,y),(x+1,y-4),(x+6,y-3),(x+4,y+2),(x,y+4)],'#b1d87b')
        d.line((x-1,y+2,x+4,y-2),fill='#6fa857')
    return im


def mushrooms(blue=True):
    im=Image.new('RGBA',(44,32));d=ImageDraw.Draw(im);shadow(d,44,32)
    colors=['#3c6680','#528da5','#87c7cf','#c9ecdf'] if blue else ['#84543c','#bd7d44','#e7b664','#ffe0a0']
    for x,y,r in [(10,25,8),(26,29,12),(38,23,6)]:
        d.rectangle((x-2,y-8,x+2,y-1),fill='#e1d8aa')
        d.line((x+1,y-7,x+1,y-1),fill='#a6ac87')
        poly(d,[(x-r,y-10),(x-r+1,y-15),(x-r//2,y-19),(x+2,y-20),(x+r-2,y-16),
                (x+r,y-11),(x+r-1,y-8),(x-r+1,y-8)],colors[0],INK)
        poly(d,[(x-r+2,y-12),(x-r//2,y-17),(x+1,y-18),(x+r-3,y-15),(x+r-1,y-12)],colors[1])
        d.line((x-r//2,y-15,x,y-17,x+3,y-16),fill=colors[2],width=2)
        d.line((x-r+2,y-10,x+r-2,y-10),fill=colors[2])
        for dx,dy in [(-4,-13),(3,-14)]:d.rectangle((x+dx,y+dy,x+dx+1,y+dy+1),fill=colors[3])
    return im


def herb():
    im=Image.new('RGBA',(40,42));d=ImageDraw.Draw(im);shadow(d,40,42)
    for x,y in [(11,35),(21,38),(29,35)]:
        d.line((x,y,x-1,y-24),fill='#40754a',width=2)
        for j in range(3):
            yy=y-5-j*7
            for side in [-1,1]:
                poly(d,[(x,yy),(x+side*6,yy-5),(x+side*9,yy-5),(x+side*7,yy),(x+side*2,yy+2)],'#6bb56b')
                d.line((x+side*2,yy,x+side*6,yy-3),fill='#bae298')
        blossom(d,x-1,y-25,'#b6d9ee')
    return im


def flower_clump(violet=False):
    im=Image.new('RGBA',(40,36));d=ImageDraw.Draw(im);shadow(d,40,36)
    for x,y in [(9,16),(22,10),(31,22),(19,25)]:
        d.line((x,33,x,y+2),fill='#417d43')
        poly(d,[(x,29),(x-6,25),(x-7,22),(x-2,23)],'#7ab855')
        blossom(d,x,y,'#b6a0de' if violet else '#fff0cf')
        d.point((x,y),fill='#f1bd62')
    return im


def cattails():
    im=Image.new('RGBA',(48,68));d=ImageDraw.Draw(im);shadow(d,48,68)
    for x,y in [(10,23),(24,8),(35,19)]:
        d.line((x,63,x,y+8),fill='#7e9d50',width=2)
        poly(d,[(x-2,y),(x,y-3),(x+3,y),(x+3,y+11),(x,y+14),(x-2,y+11)],'#885e3f',INK)
        d.line((x,y,x,y+9),fill='#c69a5a')
    for x,ex,ey in [(8,2,34),(13,16,24),(20,15,31),(26,31,28),(35,44,31),(39,46,43)]:
        poly(d,[(x,64),(ex,ey),(ex+2,ey+4),(x+3,61)],'#518e4b')
        d.line((x+1,61,ex+1,ey+5),fill='#b8cb67')
    return im


def lotus():
    im=Image.new('RGBA',(56,32));d=ImageDraw.Draw(im)
    for x,y,r in [(13,20,12),(34,24,13),(35,10,9)]:
        d.ellipse((x-r,y-r//2,x+r,y+r//2),fill='#356e55',outline='#285c53')
        d.arc((x-r+2,y-r//2+1,x+r-2,y+r//2-2),185,340,fill='#81bf70')
        poly(d,[(x,y),(x+r,y-2),(x+r-1,y+3)],(0,0,0,0))
        d.line((x-r+4,y,x-1,y-2),fill='#579c5e')
    blossom(d,20,8,'#f4bdca')
    return im


def hive():
    im=Image.new('RGBA',(52,58));d=ImageDraw.Draw(im);shadow(d,52,58)
    d.line((8,4,43,9),fill='#705636',width=4)
    d.line((27,8,27,17),fill='#a17d42',width=2)
    poly(d,[(23,14),(32,14),(36,18),(39,29),(39,39),(35,46),(28,50),(19,47),
            (14,40),(14,28),(18,19)],'#a6753f',INK)
    for yy,w in [(18,12),(23,18),(28,22),(33,24),(38,22),(43,17)]:
        d.line((27-w//2,yy,27+w//2,yy),fill='#efc76b',width=3)
        d.line((28-w//2,yy-1,27,yy-1),fill='#ffe2a0')
    d.ellipse((25,32,32,40),fill='#614b36')
    for x,y in [(6,30),(43,23)]:
        d.rectangle((x-2,y-4,x,y-2),fill='#d4ebdf')
        d.rectangle((x+1,y-4,x+3,y-2),fill='#edf3d5')
        d.rectangle((x-1,y-1,x+3,y+2),fill='#e8bb55')
        d.line((x+1,y-1,x+1,y+2),fill='#5b5b38')
    mass(d,1,0,23,14)
    return im


def fallen_log():
    im=Image.new('RGBA',(80,42));d=ImageDraw.Draw(im);shadow(d,80,42)
    poly(d,[(7,20),(18,12),(64,12),(74,21),(71,33),(58,38),(14,35),(7,30)],'#795137',INK)
    poly(d,[(13,18),(22,14),(60,15),(65,20),(53,24),(15,23)],'#b17c46')
    for yy in [25,29,33]:d.line((18,yy,56,yy-1),fill='#574b34')
    d.ellipse((56,15,76,37),fill='#cd9e5c',outline='#604e35')
    d.ellipse((60,18,72,33),outline='#996b40',width=2)
    d.ellipse((63,22,69,29),outline='#996b40')
    mass(d,15,7,35,15)
    for x,y in [(22,6),(34,10)]:blossom(d,x,y,'#e2d6ab')
    return im


def stump():
    im=Image.new('RGBA',(50,46));d=ImageDraw.Draw(im);shadow(d,50,46)
    poly(d,[(12,11),(38,11),(37,30),(44,39),(37,41),(29,37),(24,44),(17,39),
            (7,42),(4,38),(12,29)],'#8f613c',INK)
    for x in [14,20,31,35]:d.line((x,19,x-1,34),fill='#c18a4b',width=2)
    d.ellipse((9,4,40,22),fill='#d7ad69',outline='#6d5235')
    d.ellipse((14,8,35,18),fill='#534f35',outline='#a17542')
    d.line((18,10,31,10),fill='#343f31',width=2)
    mass(d,0,31,20,12)
    return im


def root_arch():
    im=Image.new('RGBA',(120,88));d=ImageDraw.Draw(im)
    d.ellipse((8,71,112,86),fill='#416841')
    outer=[(4,79),(11,65),(13,45),(20,25),(31,11),(49,4),(70,5),(88,14),(103,34),
           (106,59),(116,78),(100,83),(88,75),(87,49),(77,31),(62,24),(47,26),(34,39),
           (31,59),(30,77),(17,84)]
    poly(d,outer,'#865c3c',INK)
    d.line((14,76,22,58,24,35,36,17,55,11,73,13,88,27,97,45,98,65,106,77),fill='#b8874d',width=4)
    d.line((23,75,24,52,32,31,47,18,65,17,81,25),fill='#d1a563',width=2)
    for x,y,w,h in [(9,60,23,19),(15,18,30,22),(42,2,41,20),(81,22,28,24),(88,64,27,18)]:mass(d,x,y,w,h)
    for x,y in [(36,20),(80,19)]:
        d.line((x,y,x-1,y+23),fill='#4a8b46')
        for j in range(3):poly(d,[(x,y+j*7),(x-4,y+j*7+2),(x-5,y+j*7+7),(x-1,y+j*7+5)],'#9ac969')
    return im


def market_stall():
    im=Image.new('RGBA',(108,104));d=ImageDraw.Draw(im);shadow(d,108,104)
    for x in [15,89]:
        d.rectangle((x,30,x+4,97),fill='#987045',outline=INK)
        d.line((x+1,34,x+1,94),fill='#d0a569')
    poly(d,[(10,19),(26,7),(83,7),(99,19),(103,46),(96,53),(12,53),(5,46)],'#327649',INK)
    for x in [9,26,43,60,77]:
        poly(d,[(x,23),(x+14,12),(x+19,12),(x+17,45),(x+9,50),(x,45)],'#76ac60' if x%2 else '#a5c77a')
    d.line((12,20,97,20),fill='#cae29b',width=2)
    d.rectangle((12,64,96,93),fill='#956b43',outline=INK)
    d.rectangle((9,60,99,66),fill='#d0a365',outline=INK)
    for x in [32,54,76]:d.line((x,68,x,91),fill='#6c563b')
    d.line((15,88,93,88),fill='#bd9156')
    for x,y in [(25,57),(49,57),(76,57)]:
        d.rectangle((x-8,y-8,x+7,y+1),fill='#ba9257',outline='#705738')
    mass(d,17,45,18,13)
    for x,y in [(43,52),(49,49),(54,53)]:blossom(d,x,y,'#e88d8d')
    for x in [72,78]:d.rectangle((x,49,x+4,56),fill='#e6d8a1')
    return im


def spirit_stone():
    im=Image.new('RGBA',(54,66));d=ImageDraw.Draw(im);shadow(d,54,66)
    poly(d,[(14,14),(28,2),(41,16),(45,48),(38,59),(16,61),(7,52)],'#577d73',INK)
    poly(d,[(16,16),(27,5),(30,20),(25,53),(12,53)],'#9eb5a0')
    poly(d,[(29,7),(38,18),(40,51),(28,56),(31,24)],'#759c8b')
    d.line((24,22,31,28,23,35,30,41,23,47),fill='#bde3ac',width=3)
    d.point((25,24),fill='#eef0bf')
    mass(d,3,51,25,12)
    return im


def pool():
    im=Image.new('RGBA',(88,56));d=ImageDraw.Draw(im)
    pts=[(2,25),(9,15),(24,7),(44,3),(66,8),(81,18),(86,31),(77,43),(59,51),
         (35,53),(15,46),(5,36)]
    poly(d,pts,'#426d55',INK)
    poly(d,[(7,25),(15,17),(29,10),(47,8),(65,13),(78,22),(79,33),(69,43),(52,47),
            (32,47),(16,40),(8,32)],'#4b9685')
    poly(d,[(14,27),(25,18),(45,14),(61,18),(71,25),(67,34),(49,40),(29,37)],'#62ad99')
    d.line((14,23,26,17,42,12,56,14),fill='#9acdb0',width=2)
    d.line((24,33,35,33),fill='#a9d8b8')
    d.line((49,25,63,25),fill='#a9d8b8')
    d.line((49,42,61,40),fill='#98c8a5')
    return im


ASSETS={
 'birch_tree':(birch,'白桦',78,.35,3.8), 'willow_tree':(willow,'垂柳',91,.45,3.6),
 'flowering_tree':(flowering_tree,'花树',80,.35,3.8), 'spruce_tree':(spruce,'青杉',106,.3,4.0),
 'fern':(fern,'蕨丛',30,1.5,2.8), 'leaf_bush':(leaf_bush,'阔叶灌丛',32,.6,3.2),
 'blue_mushrooms':(lambda:mushrooms(True),'青伞菇',0,0,0),
 'amber_mushrooms':(lambda:mushrooms(False),'蜜色菌簇',0,0,0),
 'herb_patch':(herb,'灵草',35,1.0,3.0),
 'white_flowers':(lambda:flower_clump(False),'白花簇',30,1.6,2.8),
 'violet_flowers':(lambda:flower_clump(True),'紫花簇',30,1.6,3.0),
 'cattails':(cattails,'香蒲',60,.8,3.5), 'lotus_leaves':(lotus,'荷叶',0,0,0),
 'honey_hive':(hive,'蜂巢',0,0,0), 'fallen_log':(fallen_log,'苔木',0,0,0),
 'hollow_stump':(stump,'空心树桩',0,0,0), 'root_arch':(root_arch,'古根拱',0,0,0),
 'market_stall':(market_stall,'林间木棚',0,0,0), 'spirit_stone':(spirit_stone,'青木灵石',0,0,0),
 'forest_pool':(pool,'林间浅池',0,0,0),
}


def main():
    from scenery_finish import finish
    DEST.mkdir(exist_ok=True,parents=True)
    sheet=Image.new('RGB',(1400,1280),'#233f38');d=ImageDraw.Draw(sheet)
    font=ImageFont.truetype(str(ROOT/'res/font/Uranus_Pixel_11Px.ttf'),20)
    for i,(name,(draw,label,*_)) in enumerate(ASSETS.items()):
        im=finish(draw(),name);im.save(DEST/(name+'.png'),optimize=True)
        x,y=(i%5)*280,(i//5)*320
        d.rectangle((x+6,y+6,x+273,y+313),fill='#35594a')
        factor=2
        scaled=im.resize((im.width*factor,im.height*factor),Image.Resampling.NEAREST)
        sheet.paste(scaled,(x+140-scaled.width//2,y+278-scaled.height),scaled)
        d.text((x+140,y+296),label,font=font,fill='#f3ebc9',anchor='mm')
    sheet.save(Path(__file__).with_name('wood_expansion_assets.png'))
    print('新增木生态贴图',len(ASSETS))


if __name__=='__main__':main()
