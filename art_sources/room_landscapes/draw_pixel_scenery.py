"""逐块绘制独立透明底像素素材；图像只用整数像素和最近邻缩放。"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "res/content/scenery/wood"
OUTLINE = "#234d38"
PALETTE = ["#204b3b", "#2b713c", "#409b3f", "#71be42", "#a4d84b", "#d1e878"]


def polygon(d, points, color, outline=None, width=1):
    d.polygon(points, fill=color)
    if outline:
        d.line(points+[points[0]], fill=outline, width=width)


def leaves(d,x,y,shade=3):
    polygon(d,[(x,y+2),(x+3,y),(x+8,y),(x+11,y+3),(x+8,y+6),(x+4,y+7),(x,y+5)],PALETTE[shade])
    d.line((x+2,y+3,x+7,y+3), fill=PALETTE[min(shade+1,5)])


def young_oak():
    im=Image.new("RGBA",(96,112))
    d=ImageDraw.Draw(im)
    # 树干的分叉与根脚先画，树冠压在上方，树脚留下清楚的接地阴影。
    d.ellipse((25,102,77,111), fill="#2a5a38")
    polygon(d,[(38,59),(56,59),(57,78),(63,96),(74,104),(74,107),(58,106),(51,101),
               (46,110),(39,109),(41,99),(29,106),(21,106),(30,100),(36,88)],"#7d5135",OUTLINE,2)
    polygon(d,[(42,63),(49,66),(49,89),(55,101),(49,103),(46,97),(40,101),(44,87)],"#c08b4a")
    d.line((39,69,40,85,37,95),fill="#a76b3c",width=3)
    d.line((54,80,56,92,63,101),fill="#d0a15b",width=2)
    d.line((44,77,46,81,44,86),fill="#765037",width=2)
    polygon(d,[(54,78),(57,82),(57,85),(54,87),(52,85),(52,82)],"#e7ad3f")
    d.point((54,81), fill="#ffe190")
    crown=[(44,3),(58,3),(58,6),(68,6),(68,10),(77,10),(77,15),(84,15),(84,22),
           (89,22),(89,33),(93,33),(93,45),(90,45),(90,52),(86,52),(86,60),
           (79,60),(79,65),(68,65),(68,68),(60,68),(60,72),(45,72),(45,69),
           (34,69),(34,66),(24,66),(24,62),(14,62),(14,57),(7,57),(7,50),
           (3,50),(3,38),(6,38),(6,29),(11,29),(11,21),(18,21),(18,16),
           (26,16),(26,11),(35,11),(35,7),(44,7)]
    polygon(d,crown,PALETTE[2],PALETTE[0],2)
    polygon(d,[(6,41),(13,44),(22,43),(27,49),(37,47),(46,55),(59,51),(64,54),
               (73,48),(80,50),(91,41),(90,52),(86,52),(85,59),(78,59),
               (77,64),(67,64),(66,67),(58,67),(58,70),(46,70),(46,67),
               (35,67),(35,64),(24,64),(24,60),(15,60),(15,55),(8,55)],PALETTE[1])
    polygon(d,[(20,21),(27,21),(29,16),(36,16),(39,10),(49,9),(49,7),(59,8),
               (59,11),(67,11),(68,15),(75,15),(78,23),(75,31),(66,31),
               (62,36),(51,32),(45,38),(36,34),(27,35),(22,29),(17,28)],PALETTE[3])
    polygon(d,[(31,17),(38,17),(40,13),(49,12),(51,10),(59,12),(62,16),(67,16),
               (69,21),(63,22),(60,26),(51,25),(46,29),(39,25),(31,26),(28,22)],PALETTE[4])
    for x,y,s in [(9,35,3),(21,43,3),(36,45,2),(51,42,3),(66,40,3),(77,30,3),
                  (31,31,4),(48,18,4),(57,56,2),(20,24,3),(76,53,2),(39,58,2)]:
        leaves(d,x,y,s)
    for x,y in [(39,15),(54,11),(33,34),(72,23),(15,38),(62,46),(47,60)]:
        d.rectangle((x,y,x+2,y+1),fill=PALETTE[4])
    return im.resize((64, 76), Image.Resampling.NEAREST)


def oak():
    """树冠用互相遮叠的叶团塑形，光从左上方进入。"""
    import random
    im = Image.new("RGBA", (144, 148))
    d = ImageDraw.Draw(im)
    d.ellipse((36, 134, 120, 147), fill="#38683e")
    polygon(d, [(61, 76), (86, 73), (86, 109), (93, 129), (116, 140),
                (113, 143), (91, 140), (80, 133), (75, 146), (65, 147),
                (66, 133), (48, 142), (32, 142), (51, 130), (60, 110)],
            "#825237", "#3c4831", 2)
    polygon(d, [(65, 85), (76, 84), (75, 114), (79, 129), (73, 138),
                (70, 127), (65, 131), (67, 111)], "#bd8649")
    d.line((65, 95, 65, 114, 58, 128, 43, 138), fill="#ca9a56", width=2)
    d.line((83, 94, 81, 118, 89, 134, 103, 139), fill="#533d30", width=3)
    d.line((72, 101, 69, 105, 71, 114), fill="#664830", width=2)
    d.line((77, 116, 79, 123), fill="#e1af65", width=2)
    polygon(d, [(68, 98), (52, 84), (45, 72), (54, 73), (62, 85), (73, 90)], "#9b683c")
    polygon(d, [(80, 99), (95, 85), (103, 66), (107, 71), (102, 91), (83, 110)], "#795034")
    colors = ["#254e3d", "#326c43", "#448647", "#61a34a", "#83b94e", "#b1ce66"]
    # 后排叶团更暗，前排叶团有独立阴影，使树冠有体积而非圆盘。
    groups = [(33, 66, 49, 36), (68, 76, 53, 35), (106, 67, 48, 37),
              (23, 47, 43, 36), (124, 44, 36, 38), (104, 32, 49, 40),
              (45, 32, 54, 44), (72, 18, 52, 34), (76, 48, 56, 44),
              (36, 57, 47, 35), (108, 57, 48, 36), (73, 74, 47, 32)]
    for i, (cx, cy, w, h) in enumerate(groups):
        rng = random.Random(70+i)
        x, y = cx-w//2, cy-h//2
        mask = Image.new("L", im.size)
        md = ImageDraw.Draw(mask)
        outline = [(0.12,0.32),(0.18,0.19),(0.32,0.17),(0.40,0.05),(0.63,0.05),
                   (0.70,0.18),(0.84,0.21),(0.86,0.34),(0.96,0.41),(0.95,0.62),
                   (0.85,0.68),(0.81,0.81),(0.66,0.84),(0.57,0.94),(0.39,0.91),
                   (0.31,0.83),(0.16,0.81),(0.12,0.68),(0.04,0.59),(0.04,0.42)]
        polygon(md, [(round(x+u*w),round(y+v*h)) for u,v in outline],255)
        layer = Image.new("RGBA", im.size)
        ld = ImageDraw.Draw(layer)
        ld.rectangle((x, y, x+w, y+h), fill=colors[1])
        polygon(ld, [(x,y),(x+w,y),(x+w,y+h//2),(x+w-7,y+h//2+4),
                     (x+w-15,y+h//2+2),(x+w//2,y+h-8),(x+8,y+h-11),(x,y+h-17)],colors[2])
        polygon(ld, [(x,y),(x+w,y),(x+w-4,y+12),(x+w-15,y+13),
                     (x+w-19,y+20),(x+w//2,y+17),(x+12,y+22),(x,y+15)],colors[3])
        polygon(ld, [(x+8,y+6),(x+15,y+3),(x+w-16,y+4),(x+w-13,y+9),
                     (x+w-22,y+14),(x+21,y+12),(x+14,y+16),(x+9,y+12)],colors[4])
        # 每团只有少数叶片高光，保留大面积稳定的明暗。
        for k in range(14):
            px, py = rng.randint(x+8, x+w-9), rng.randint(y+6, y+h-10)
            color = colors[4] if py < cy else colors[3]
            polygon(ld, [(px-3, py+1), (px, py-2), (px+3, py-1), (px+4, py+1), (px+1, py+3)], color)
            ld.line((px-1,py+2,px+2,py+1),fill=colors[2] if py<cy else colors[1])
        ld.line((x+w//3, y+6, x+w//2-2, y+6), fill=colors[5])
        im.paste(layer, (0, 0), mask)
    return im


def grass():
    im=Image.new("RGBA",(20,16));d=ImageDraw.Draw(im)
    polygon(d,[(2,14),(3,8),(1,5),(5,6),(8,11),(8,4),(10,1),(12,7),
               (11,12),(16,7),(19,7),(16,11),(17,14)],"#397f3b")
    polygon(d,[(5,13),(5,10),(8,12),(9,8),(10,4),(11,9),(10,14)],"#82c34a")
    d.line((13,13,16,9),fill="#b6d65b")
    return im


def berry():
    im=Image.new("RGBA",(48,36));d=ImageDraw.Draw(im)
    d.ellipse((5,28,45,35),fill="#315b3a")
    outline=[(19,3),(29,3),(29,6),(37,6),(37,10),(42,10),(42,17),(46,17),
             (46,27),(42,27),(42,31),(33,31),(33,33),(17,33),(17,31),(7,31),
             (7,27),(3,27),(3,17),(6,17),(6,11),(13,11),(13,6),(19,6)]
    polygon(d,outline,"#3d9c40",OUTLINE)
    polygon(d,[(8,16),(14,13),(17,8),(25,6),(29,9),(34,9),(37,14),(34,18),
               (26,17),(22,20),(16,18),(10,21)],"#80c447")
    for x,y in [(11,17),(25,12),(36,20),(20,26),(7,25),(31,28)]:
        polygon(d,[(x,y-3),(x+3,y-3),(x+5,y-1),(x+5,y+3),(x+2,y+5),
                   (x-1,y+4),(x-3,y+2),(x-3,y-1)],"#9a2c63")
        d.rectangle((x-1,y-1,x+3,y+2),fill="#e35078")
        d.rectangle((x,y-2,x+1,y-1),fill="#ffb28b")
        d.line((x,y-4,x+2,y-4),fill="#284f33")
    return im


def bamboo():
    im=Image.new("RGBA",(64,84));d=ImageDraw.Draw(im)
    d.ellipse((6,74,59,82),fill="#315f3b")
    for x,y,h,lean in [(14,75,54,-3),(29,77,73,2),(46,76,63,4)]:
        polygon(d,[(x-2,y),(x-3+lean,y-h),(x+2+lean,y-h),(x+3,y)],"#407d39",OUTLINE)
        d.line((x,y-2,x+lean,y-h+2),fill="#a8cf5c",width=2)
        for j in range(1,5):
            yy=y-h*j//5;xx=x+lean*j//5
            d.line((xx-2,yy,xx+2,yy),fill="#2c6437")
            d.line((xx-2,yy-1,xx+2,yy-1),fill="#bfd56e")
            side=1 if j%2 else -1
            d.line((xx,yy,xx+side*12,yy-6),fill="#335e36")
            for k in range(1,4):
                px=xx+side*k*4;py=yy-2*k
                polygon(d,[(px,py),(px+side*5,py-7),(px+side*6,py-4),(px+side*2,py+1)],"#4c9941")
                if k==2:d.point((px+side*4,py-4),fill="#a8ce59")
        # 竹冠由独立的长叶片组成，压住上端空杆，在正式倍率下仍能认出竹林。
        cy=y-h+17
        cx=x+lean
        for side in [-1,1]:
            d.line((cx,cy+4,cx+side*16,cy-3),fill="#315f39")
            for k in range(4):
                px=cx+side*(3+k*4)
                py=cy+2-k*2
                polygon(d,[(px,py),(px+side*3,py-9),(px+side*7,py-13),
                           (px+side*7,py-7),(px+side*4,py-2)],"#357841")
                d.line((px+side*2,py-2,px+side*6,py-10),fill="#73b74b")
                polygon(d,[(px,py),(px+side*7,py+3),(px+side*10,py+9),
                           (px+side*5,py+7)],"#579d43")
    return im


def stone():
    im=Image.new("RGBA",(48,32));d=ImageDraw.Draw(im)
    d.ellipse((4,23,46,31),fill="#436c42")
    polygon(d,[(3,20),(7,10),(15,3),(27,1),(34,6),(40,14),(43,24),(37,28),
               (13,29),(4,25)],"#64817d","#344f46",2)
    polygon(d,[(6,17),(10,10),(16,6),(26,4),(31,7),(30,14),(18,20)],"#afbeb0")
    polygon(d,[(30,7),(35,11),(39,19),(37,25),(29,26),(24,20),(30,14)],"#7e9992")
    d.line((12,13,17,9,22,9),fill="#d7ddc3",width=2)
    d.line((24,15,27,12),fill="#d7ddc3")
    polygon(d,[(6,24),(12,22),(15,24),(20,23),(22,27),(11,28)],"#659747")
    polygon(d,[(35,24),(42,23),(46,27),(43,30),(35,29)],"#9ba98f","#45624b")
    return im


def fiber():
    im=Image.new("RGBA",(32,36));d=ImageDraw.Draw(im)
    d.ellipse((3,29,29,35),fill="#4a733b")
    for x,tip,side in [(7,11,-6),(12,2,2),(17,9,-1),(22,4,5),(27,15,2)]:
        polygon(d,[(x,32),(x+side,tip),(x+side+2,tip+3),(x+2,29)],"#4c853b")
        d.line((x+1,29,x+side+1,tip+4),fill="#bdcf63")
    for x,y in [(11,5),(22,3),(17,11)]:
        d.line((x,30,x,y),fill="#8caa49")
        polygon(d,[(x-2,y-2),(x,y-4),(x+2,y-2),(x+2,y+2),(x,y+4),(x-2,y+2)],"#d4d17b")
        d.point((x,y-2),fill="#ece09b")
    return im


def roots():
    im=Image.new("RGBA",(72,28));d=ImageDraw.Draw(im)
    for points in [
        [(34,0),(41,1),(44,10),(53,14),(69,17),(70,20),(59,20),(43,16),(38,10),(35,23),(31,26),(28,26),(32,13)],
        [(33,4),(30,12),(17,16),(3,20),(2,18),(14,12),(27,8)],
    ]:
        polygon(d,points,"#976d3d","#5d5336")
    d.line((35,3,36,11,32,22),fill="#cfad62",width=2)
    d.line((43,12,55,16,65,18),fill="#c49950")
    d.line((29,10,17,14,8,17),fill="#c49950")
    return im


def branch():
    im=Image.new("RGBA",(32,18));d=ImageDraw.Draw(im)
    polygon(d,[(2,13),(13,9),(19,3),(22,2),(22,5),(17,10),(28,8),(30,10),
               (17,13),(5,16)],"#76583b","#3e4f32")
    d.line((6,13,15,11,25,10),fill="#c5a061")
    d.line((17,8,20,5),fill="#c5a061")
    return im


def litter():
    im=Image.new("RGBA",(32,18));d=ImageDraw.Draw(im)
    for x,y,c in [(3,5,"#b9bd53"),(14,9,"#d2b964"),(23,3,"#77a744"),(7,13,"#62933f")]:
        polygon(d,[(x,y+2),(x+4,y),(x+7,y+1),(x+5,y+5),(x+2,y+5)],c)
        d.line((x+2,y+3,x+5,y+2),fill="#e0d77d")
    return im


def flower():
    im=Image.new("RGBA",(16,20));d=ImageDraw.Draw(im)
    d.line((8,18,8,8),fill="#4d903c")
    polygon(d,[(8,15),(11,12),(14,12),(13,15),(9,16)],"#78b745")
    d.rectangle((5,4,10,9),fill="#eee4a5")
    d.rectangle((3,5,12,7),fill="#eee4a5")
    d.rectangle((6,2,8,11),fill="#eee4a5")
    d.rectangle((6,5,8,7),fill="#e0ae4c")
    return im


def main():
    DEST.mkdir(parents=True,exist_ok=True)
    assets={"ancient_tree":oak(),"grass_tuft":grass(),"berry_bush":berry(),"bamboo":bamboo(),
            "moss_rock":stone(),"fiber_grass":fiber(),"tree_roots":roots(),
            "fallen_branch":branch(),"fallen_leaves":litter(),"small_flower":flower(),"young_tree":young_oak()}
    for name,im in assets.items():
        im.save(DEST/(name+".png"),optimize=True)
    sheet=Image.new("RGB",(1320,620),"#253d35")
    d=ImageDraw.Draw(sheet)
    labels=["古树","草丛","浆果丛","竹丛","苔石","粗麻","树根","枯枝","落叶","小花","小树"]
    font=ImageFont.truetype(str(ROOT/"res/font/Uranus_Pixel_11Px.ttf"),18)
    for i,((name,im),label) in enumerate(zip(assets.items(),labels)):
        x,y=(i%6)*220,(i//6)*310
        d.rectangle((x+6,y+6,x+214,y+304),fill="#345647")
        scale=1 if im.height>120 else (2 if im.height>80 else 3)
        sprite=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
        sheet.paste(sprite,(x+110-sprite.width//2,y+274-sprite.height),sprite)
        d.text((x+110,y+291),label,font=font,anchor="mm",fill="#e7edc2")
    sheet.save(Path(__file__).with_name("pixel_assets_preview.png"))


if __name__=="__main__":
    main()
