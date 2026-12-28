"""逐块绘制独立透明底像素素材；图像只用整数像素和最近邻缩放。"""
from pathlib import Path
import math
from PIL import Image, ImageColor, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "res/content/scenery/wood"


def polygon(d, points, color, outline=None, width=1):
    d.polygon(points, fill=color)
    if outline:
        d.line(points+[points[0]], fill=outline, width=width)


# 林冠统一从左上受光，背面向冷青偏移，最亮的黄绿只留给少数叶尖。
OAK_GREENS = ("#224b42", "#295d47", "#39774b", "#56934d", "#78ae53", "#a2c860", "#c4d77b")


def crown(im, lobes, palette=OAK_GREENS):
    """按画好的团块位置堆叠枝叶，用连贯的像素色阶描述朝向。"""
    d = ImageDraw.Draw(im)
    for index, (cx, cy, rx, ry, exposure) in enumerate(lobes):
        for y in range(max(0, cy-ry-3), min(im.height, cy+ry+4)):
            for x in range(max(0, cx-rx-4), min(im.width, cx+rx+5)):
                # 叶片成簇伸出轮廓。上下邻近的一组像素共享走向，避免散点颗粒。
                a = .57*x + .28*y + index
                b = .34*x - .65*y - index
                u = (x-cx + 1.45*math.sin(b) + .85*math.sin(.37*a)) / rx
                v = (y-cy + 1.55*math.sin(a) + .9*math.cos(.49*b)) / ry
                r2 = u*u + v*v
                if r2 > 1:
                    continue
                depth = math.sqrt(1-r2)
                light = -.50*u - .76*v + .31*depth + exposure
                light += .085*math.sin(.85*a) + .045*math.sin(1.12*b)
                level = sum(light > edge for edge in (-.52, -.16, .15, .52, .82, 1.05))
                d.point((x, y), fill=palette[level])


def ground_shadow(d, bounds):
    """半透明双层投影让同一棵树能落在草地和土路上。"""
    x1, y1, x2, y2 = bounds
    d.ellipse(bounds, fill=(28, 53, 47, 57))
    d.ellipse((x1+4, y1+1, x2-7, y2-1), fill=(30, 53, 43, 82))


def crown_sprigs(im, positions, palette=OAK_GREENS):
    """在指定的团块交界处挑出叶尖，局部颜色随底下的受光面变化。"""
    levels = {ImageColor.getcolor(color, "RGBA"): i for i, color in enumerate(palette)}
    d = ImageDraw.Draw(im)
    for x,y,side,length in positions:
        level = levels.get(im.getpixel((x,y)))
        if level is None:
            continue
        light = palette[min(level+1, len(palette)-1)]
        mid = palette[max(0,level-1)]
        polygon(d, [(x-2*side,y+1),(x,y-1),(x+length*side,y-3),
                    (x+(length-1)*side,y),(x+2*side,y+2)], light)
        d.line((x+side,y+2,x+(length-2)*side,y+1), fill=mid)
        polygon(d, [(x-2*side,y+2),(x-4*side,y),(x-5*side,y-3),
                    (x-2*side,y-2),(x,y+1)], light)


def young_oak():
    im = Image.new("RGBA", (64, 76))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (11, 66, 58, 74))
    polygon(d, [(29,34),(35,35),(36,46),(43,40),(49,34),(47,42),(37,53),
                (36,61),(40,68),(48,71),(39,71),(33,67),(29,74),(25,74),
                (27,66),(18,71),(13,71),(24,63),(28,53),(27,47),(21,44),(18,36),
                (24,41),(29,42)], "#6e4c39", "#3a483b")
    polygon(d, [(30,42),(33,45),(32,53),(30,62),(32,66),(28,71),(29,65),
                (23,67),(27,62)], "#b5804b")
    d.line((28,54,27,62,20,68), fill="#d1a461")
    d.line((35,55,33,61,36,66), fill="#4e4438", width=2)
    d.line((29,57,30,55,31,56), fill="#ddb774")
    lobes = [(16,32,13,12,-.14),(34,36,16,13,-.18),(49,28,13,12,-.21),
             (43,17,14,13,-.06),(23,17,14,11,.05),(32,12,12,10,.08),
             (54,24,8,8,-.16),(13,27,11,10,.02),(26,28,14,12,.03),
             (40,33,10,8,-.20)]
    crown(im, lobes)
    crown_sprigs(im, [(22,14,-1,5),(38,10,1,4),(12,26,-1,4),(27,28,1,5),
                      (35,21,1,4),(44,30,1,6),(51,22,1,5),(16,38,-1,4)])
    return im


def oak():
    im = Image.new("RGBA", (144, 148))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (21, 132, 133, 146))
    # 粗枝负形留出天空；左侧折枝和右侧长枝打破树干的对称。
    polygon(d, [(60,107),(50,98),(40,92),(31,78),(22,74),(17,69),(29,73),
                (25,63),(31,64),(38,77),(47,84),(54,86),(51,74),(43,65),
                (48,60),(62,74),(70,82),(78,80),(87,67),(93,54),(98,59),
                (95,72),(101,68),(112,59),(116,60),(111,69),(98,81),
                (88,88),(84,105),(86,117),(91,128),(102,135),(122,140),
                (116,143),(99,141),(90,138),(84,133),(81,136),(78,144),
                (69,147),(66,146),(69,135),(65,130),(59,134),(50,140),
                (31,144),(23,143),(36,138),(47,132),(52,124),(56,115)],
            "#80563f", "#40443b", 2)
    polygon(d, [(35,77),(51,89),(59,90),(60,84),(65,89),(63,102),(61,114),
                (55,125),(57,125),(66,117),(66,124),(58,132),(41,139),
                (48,133),(54,119),(57,108),(57,99),(47,91)], "#ba814e")
    polygon(d, [(71,85),(80,82),(87,74),(86,81),(78,94),(74,109),(75,115),
                (72,121),(68,115),(67,105)], "#a96e45")
    polygon(d, [(95,78),(90,88),(84,100),(82,113),(86,128),(90,134),
                (102,138),(94,135),(85,133),(80,125),(76,120),(77,115),
                (79,106),(80,97),(86,86)], "#5e483b")
    polygon(d, [(67,119),(70,122),(72,130),(75,136),(73,142),(70,145),
                (71,137),(68,132)], "#c49558")
    d.line((46,135,54,131,59,123,63,120), fill="#d0a461", width=2)
    d.line((57,116,60,111,61,106), fill="#d0a461", width=2)
    d.line((77,124,81,129,82,133), fill="#b87c4c", width=2)
    d.line((67,101,70,95,74,95,76,99,74,105,70,108,68,107), fill="#c48e55", width=2)
    polygon(d, [(69,102),(71,97),(74,97),(75,100),(73,104),(70,106),(69,105)], "#594539")
    d.line((70,103,72,99), fill="#374238")
    # 根脚只在向光一侧点出苔，暗部保留木纹的整块形状。
    for x,y in [(32,139),(38,137),(86,134),(94,137)]:
        polygon(d, [(x,y),(x+2,y-2),(x+6,y-2),(x+5,y),(x+1,y+1)], "#82964f")
    lobes = [(25,53,20,17,-.18),(43,66,21,17,-.30),(72,70,22,18,-.30),
             (100,61,24,19,-.22),(119,45,18,17,-.17),(123,55,13,12,-.17),
             (99,29,22,20,-.08),(83,18,20,15,.00),(59,23,24,19,.06),
             (36,32,21,17,.00),(21,43,16,14,-.01),(44,48,24,16,.04),
             (71,44,21,17,-.10),(81,30,17,14,.02),(106,46,19,13,-.18),
             (76,59,17,14,-.13),(32,60,15,11,-.19)]
    crown(im, lobes)
    crown_sprigs(im, [(22,42,-1,7),(34,35,-1,5),(52,22,1,7),(60,16,-1,4),
                      (77,20,1,6),(87,30,1,7),(69,42,-1,7),(45,48,-1,6),
                      (31,54,1,7),(16,56,-1,4),(48,65,-1,5),(62,56,1,4),
                      (81,63,1,6),(93,49,1,5),(113,43,1,6),(118,59,1,4),
                      (97,66,1,5),(67,76,-1,5),(36,71,-1,4)])
    return im


def grass():
    im = Image.new("RGBA", (20, 16))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (0,11,19,15))
    polygon(d, [(2,13),(1,8),(5,10),(3,4),(6,6),(9,11),(8,4),(10,1),
                (11,7),(11,10),(15,5),(18,4),(16,7),(14,12),(18,9),
                (19,9),(16,14),(11,15),(5,14)], "#366646")
    polygon(d, [(4,6),(7,8),(9,13),(7,12)], "#83ae50")
    polygon(d, [(9,4),(10,2),(10,8),(11,12),(9,10)], "#a0bf60")
    polygon(d, [(12,12),(14,8),(17,5),(15,9)], "#71a354")
    d.line((2,10,4,11,5,13), fill="#628f49")
    return im


def berry():
    im = Image.new("RGBA", (48, 36))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (2,27,47,35))
    greens = ("#234a43","#2d654e","#427c51","#568d51","#76aa59","#a5c269","#c5d588")
    crown(im, [(15,21,12,10,-.11),(33,21,12,10,-.08),(25,13,13,10,.02),
               (10,19,8,7,-.02),(23,24,11,7,-.23)], greens)
    crown_sprigs(im, [(11,12,-1,4),(24,7,1,5),(32,15,1,5),(17,24,-1,5),
                      (29,24,1,4),(40,21,1,4)], greens)
    for x,y,r in [(11,18,3),(15,20,3),(13,23,2),(25,12,3),(29,13,2),
                  (35,20,3),(38,23,2),(32,24,2),(21,26,3)]:
        d.ellipse((x-r,y-r,x+r,y+r), fill="#65354a")
        d.ellipse((x-r,y-r,x+r-1,y+r-1), fill="#b94b62")
        d.line((x-r+1,y-1,x-1,y-r+1), fill="#ed8b85")
        d.point((x,y-r), fill="#365941")
    return im


def bamboo():
    im = Image.new("RGBA", (64,84))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (3,73,62,82))
    # 后排细竿向两侧挑开，中间两根主竿的竹节有可见的间隔。
    for bx,by,tx,ty,w,lit in [(14,76,7,32,2,False),(45,77,54,21,2,False),
                              (24,79,22,8,4,True),(38,77,41,12,3,True)]:
        polygon(d, [(bx-w//2,by),(tx-w//2,ty),(tx+w//2,ty),(bx+w//2+1,by)], "#3f7250", "#305641")
        d.line((bx-w//2+1,by-2,tx-w//2+1,ty+1), fill="#a3b960" if lit else "#6a975b")
        for t in (.20,.45,.71,.92):
            px,py = round(bx+(tx-bx)*t),round(by+(ty-by)*t)
            d.line((px-w//2-1,py,px+w//2+1,py-1), fill="#456547")
            d.line((px-w//2,py-1,px+w//2,py-2), fill="#c2ce79" if lit else "#93ad68")
    for x,y,dx,dy,leaves in [
        (22,22,-13,-10,[(3,-8),(-4,-10),(-7,-5),(-8,2)]),
        (23,17,10,-9,[(0,-7),(6,-5),(8,-1)]),
        (24,40,-14,-8,[(-3,-9),(-7,-7),(-8,0),(-7,6)]),
        (24,46,11,-9,[(1,-8),(7,-7),(9,-2)]),
        (40,31,11,-15,[(0,-8),(4,-10),(8,-4),(7,3)]),
        (40,41,-8,-9,[(-4,-7),(-7,-4),(-6,3)]),
        (39,57,14,-8,[(1,-8),(7,-6),(8,1),(5,6)]),
        (13,62,-6,-11,[(-2,-8),(-6,-5),(-7,0)]),
        (48,60,7,-8,[(1,-6),(6,-5),(6,1)])]:
        tipx,tipy = x+dx,y+dy
        d.line((x,y,x+dx//2,y+dy//2+2,tipx,tipy), fill="#446c48")
        for i,(lx,ly) in enumerate(leaves):
            px = round(x+dx*(.57+i*.13))
            py = round(y+dy*(.57+i*.13))
            lx, ly = round(lx*1.45), round(ly*1.38)
            midx,midy = px+lx//2,py+ly//2-1
            normal = (2,0) if abs(ly)>abs(lx) else (0,2)
            polygon(d, [(px,py),(midx-normal[0],midy-normal[1]),(px+lx,py+ly),
                        (midx+normal[0],midy+normal[1])],
                    ("#8bb75b","#377c54","#63a363","#356f50")[i])
            if i == 0:
                d.line((midx,midy,px+lx,py+ly), fill="#b0cd71")
    for px,py,lx,ly in [(19,26,-10,7),(16,28,-8,11),(29,21,8,9),
                        (34,34,-6,13),(49,23,9,8),(12,42,-8,10),
                        (27,42,6,12),(49,49,7,13),(52,49,9,8),(11,57,-6,11)]:
        polygon(d, [(px,py),(px+lx//2+2,py+ly//2-2),(px+lx,py+ly),
                    (px+lx//2-1,py+ly//2)], "#458756")
    return im


def stone():
    im = Image.new("RGBA", (48,32))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (1,23,47,31))
    polygon(d, [(3,22),(4,16),(9,8),(18,4),(25,3),(33,6),(39,13),(42,21),
                (39,26),(30,28),(15,29),(6,26)], "#677b79","#405652")
    polygon(d, [(5,18),(9,10),(17,6),(25,5),(29,8),(27,13),(20,16),(11,20)], "#abb7a7")
    polygon(d, [(28,7),(33,9),(38,14),(37,20),(32,24),(22,25),(23,18)], "#899e95")
    polygon(d, [(5,19),(12,17),(18,19),(25,15),(23,21),(16,24),(7,24)], "#7f9387")
    d.line((26,11,23,15,19,16,17,19), fill="#60766c")
    for x,y,w in [(7,11,7),(13,7,9),(19,5,8),(9,14,4),(28,7,4),(8,23,5)]:
        polygon(d, [(x,y),(x+3,y-2),(x+w,y-2),(x+w-1,y+1),(x+2,y+2),(x,y+3)], "#638653")
        d.line((x+1,y,x+3,y-1,x+w-1,y-1), fill="#a7b86a")
    polygon(d, [(33,28),(36,24),(40,23),(44,25),(46,28),(42,30),(35,30)], "#778c7f", "#485d52")
    d.line((35,26,39,24,42,25), fill="#b1bca1")
    return im


def fiber():
    im = Image.new("RGBA", (32,36))
    d = ImageDraw.Draw(im)
    ground_shadow(d, (1,29,31,35))
    for x,y,dx,dy in [(8,33,-6,-14),(12,33,-4,-22),(16,33,2,-23),(21,32,8,-18),(24,33,6,-9)]:
        polygon(d, [(x-2,y),(x+dx//2,y+dy//2),(x+dx,y+dy),
                    (x+dx//2+2,y+dy//2),(x+1,y-1)], "#669353")
    for bx,by,tipx,tipy in [(12,30,7,10),(16,32,15,2),(21,32,26,8)]:
        d.line((bx,by,bx,by-7,tipx,tipy+1), fill="#768950")
        dx = 1 if tipx>bx else -1
        for i in range(3):
            x = tipx-dx*(i//2)
            y = tipy+i*3
            polygon(d, [(x,y+5),(x-2,y+2),(x-2,y),(x,y+1),(x+1,y+2),
                        (x+3,y-1),(x+3,y+1)], "#b59b5e")
            d.line((x-1,y,x,y+2), fill="#e2cb83")
        d.line((tipx,tipy-1,tipx+dx,max(0,tipy-3)), fill="#e1ce8e")
    d.line((15,32,14,27,12,25), fill="#94b363")
    for x,y,s in [(8,27,-1),(17,25,1),(23,27,1),(13,19,-1)]:
        polygon(d, [(x,y),(x+2*s,y-3),(x+5*s,y-4),(x+7*s,y-5),
                    (x+6*s,y-2),(x+4*s,y),(x+s,y+1)], "#467a4c")
        d.line((x+s,y,x+5*s,y-3), fill="#a0b75f")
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
    from scenery_finish import finish
    DEST.mkdir(parents=True,exist_ok=True)
    assets={"ancient_tree":oak(),"grass_tuft":grass(),"berry_bush":berry(),"bamboo":bamboo(),
            "moss_rock":stone(),"fiber_grass":fiber(),"tree_roots":roots(),
            "fallen_branch":branch(),"fallen_leaves":litter(),"small_flower":flower(),"young_tree":young_oak()}
    for name,im in assets.items():
        im=finish(im,name)
        assets[name]=im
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
