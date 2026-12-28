"""从正式远古巨树房间烘焙不含角色、卡片和树木的地表材质。"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance
import random, math, sys

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT/'scenes/map_scenes/previews/hd2d'
sys.path.insert(0, str(ROOT/'art_sources/room_landscapes'))
from build_wood_samples import read_layers
from build_map_thumbnails import tile

def bake():
    layers = read_layers((ROOT/'scenes/map_scenes/map_env/wood/main/ancient_tree.tscn').read_text('utf8'))
    art = ROOT/'res/content/scenery/wood'
    atlas = art/'wood_ground_tiles.png'
    extras = read_layers((ROOT/'scenes/map_scenes/decorations/ancient_tree_pixel.tscn').read_text('utf8'))
    floor = Image.new('RGBA',(1280,720),'#548044')
    for key in ['Ground/TileMapLayer','Ground/TileMapLayer2','Boundary/TileMapLayer']:
        for x,y,_,a,b,_ in layers['MapContainer/'+key]:
            floor.alpha_composite(tile(art/'wood_edges_tiles.png' if 'Boundary' in key else atlas,a,b),(16*x,16*y))
    for key in ['TerrainTone','PathMarks','SurfaceDetail']:
        for x,y,_,a,b,_ in extras['./'+key]:
            size = 32 if key=='SurfaceDetail' else 16
            floor.alpha_composite(tile(atlas,a,b).resize((size,size),Image.Resampling.NEAREST),(x*size,y*size))
    return floor

def explorer():
    # 沿用同一双脚锚点绘制三个方向，每个方向包含两帧迈步和一帧站立。
    sheet=Image.new("RGBA",(32*3,40*3))
    for side in range(3):
        for phase in range(3):
            frame=Image.new('RGBA',(32,40))
            d=ImageDraw.Draw(frame)
            bob=1 if phase==0 else 0
            def box(x,y,r,b,c):d.rectangle((x,y+bob,r,b+bob),c)
            def shape(p,c):d.polygon([(x,y+bob) for x,y in p],c)
            ink='#291f30'
            for x,t in [(11,1),(17,-1)]:
                dy=[0,2,-2][phase]*t
                box(x,29,x+4,35+dy,ink)
                box(x-1,34+dy,x+4,36+dy,ink)
                box(x,34+dy,x+3,34+dy,'#996045')
            shape([(10,18),(21,18),(25,29),(23,33),(8,33),(6,29)],ink)
            shape([(10,21),(20,21),(23,31),(8,31)],'#29656a')
            shape([(10,21),(14,22),(12,30),(8,30)],'#51a08b')
            box(13,24,18,30,'#213953')
            box(11,27,20,28,'#442b31')
            box(14,27,16,28,'#ffbc58')
            box(6,25,8,28,ink);box(7,25,8,27,'#eba86a')
            box(22,24,25,28,ink);box(23,25,24,27,'#eba86a')
            box(8,9,22,21,ink)
            if side!=2:
                box(11 if side==0 else 14,13,22,19,'#ce794e')
                box(12 if side==0 else 15,14,22,18,'#ffcf8e')
                for x in ([13,19] if side==0 else [20]):
                    box(x,15,x+1,17,ink);box(x,15,x,15,'#fff0c1')
            else:
                box(11,22,20,30,ink);box(12,23,19,29,'#905538');box(12,23,19,25,'#e49a47')
            shape([(10,18),(21,19),(23,22),(15,24),(10,22),(7,23),(2,28),(3,23)],'#9b2d32')
            box(10,19,21,21,'#f45832');box(12,20,16,20,'#ffb153')
            shape([(1,12),(5,9),(9,4),(14,1),(18,1),(23,6),(30,11),(29,14),(21,15),(10,14),(2,14)],ink)
            shape([(3,12),(11,5),(15,2),(18,3),(28,11),(23,13),(5,13)],'#b66531')
            shape([(4,11),(15,2),(18,4),(22,10)],'#ed9d3e')
            shape([(6,10),(14,4),(10,10)],'#ffda74')
            box(5,11,26,11,'#ffe08c');box(14,1,17,2,'#9a432c')
            box(23,8,24,12,'#b7342d');box(24,9,26,10,'#e54828')
            sheet.alpha_composite(frame,(phase*32,side*40))
    sheet.save(DEST/'traveller.png')

def main():
    floor=bake()
    # 疏密成片的阳光和树荫保留地块边界。道路本身仍从关卡数据读取。
    wash=Image.new('RGBA',floor.size)
    d=ImageDraw.Draw(wash)
    rng=random.Random(2509)
    for n in range(410):
        x,y=rng.randrange(1280),rng.randrange(720)
        if abs(x-440)<158 and y<348:continue
        for i in range(5):
            a=x+rng.randrange(-20,21);b=y+rng.randrange(-10,11)
            d.ellipse((a,b,a+rng.randrange(4,22),b+rng.randrange(2,9)),fill=(255,238,127,rng.randrange(9,43)))
    floor=Image.alpha_composite(floor,wash)
    floor=ImageEnhance.Color(floor).enhance(1.22)
    floor.save(DEST/'grove.png',optimize=True)
    explorer()
    # 柔光只用于环境微粒和灯火，不会写入角色及卡牌素材。
    glow=Image.new('RGBA',(64,64))
    for y in range(64):
        for x in range(64):
            r=math.hypot(x-31.5,y-31.5)/32
            glow.putpixel((x,y),(255,255,255,int(255*max(0,1-r)**3)))
    glow.save(DEST/'glow.png')

if __name__=='__main__':
    main()
