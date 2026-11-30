"""把本地临时Godot截图整理成提交用总览；原始截图不进入版本管理。"""
from pathlib import Path
import json
import re
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / 'art_sources/room_landscapes'
MAPS = json.loads((ROOT/'resources/content/content_manifest.json').read_text(encoding='utf8'))['maps']
NAMES = dict(re.findall(r'"([^"]+)": "([^"]+)"',
                       (ROOT/'resources/map/room_transition_config.tres').read_text(encoding='utf8')))
FONT = str(ROOT/'res/font/Uranus_Pixel_11Px.ttf')


def label(stem):
    return NAMES.get(stem, NAMES.get(stem+'_t1',stem))


def screenshot(stem, tier):
    return Image.open(ART/('wood_previews' if tier == 1 else 'other_previews')/(stem+'.png')).convert('RGB')


def overview(name, examples):
    sheet = Image.new('RGB',(1280,800),'#263e39')
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(FONT,24)
    for i,(stem,tier,title) in enumerate(examples):
        x,y = i%2*640,i//2*400
        sheet.paste(screenshot(stem,tier).resize((640,360),Image.Resampling.LANCZOS),(x,y))
        draw.text((x+320,y+380),title,font=font,fill='#f1e4b4',anchor='mm')
    sheet.save(ART/name)


def main():
    for tier,biome in enumerate(['wood','earth','water','fire','gold'],1):
        sheet = Image.new('RGB',(1536,744),'#263e39')
        draw = ImageDraw.Draw(sheet)
        font = ImageFont.truetype(FONT,18)
        for i,data in enumerate(d for d in MAPS if d['tier'] == tier):
            stem = Path(data['scene']).stem
            x,y = i%4*384,i//4*248
            sheet.paste(screenshot(stem,tier).resize((384,216),Image.Resampling.LANCZOS),(x,y))
            draw.text((x+192,y+232),label(stem),font=font,fill='#f1e4b4',anchor='mm')
        sheet.save(ART/(biome+'_all_locations.png'))
    overview('other_biomes_overview.png',[
        ('fossil_cliff',2,'土 · 化石断崖'),('coral_shoal',3,'水 · 珊瑚浅滩'),
        ('lava_riverside',4,'火 · 熔岩河畔'),('gear_wasteland',5,'金 · 齿轮荒原')])
    overview('wood_biome_overview.png',[(stem,1,label(stem)) for stem in
        ['deep_forest','sea_of_flowers','vine_swamp','jade_abyss_exchange']])
    overview('road_shapes_ingame.png',[(stem,tier,label(stem)) for stem,tier in
        [('ancient_tree',1),('mossy_valley',1),('fossil_cliff',2),('gear_wasteland',5)]])
    print('五生态60处实机总览已整理')


if __name__ == '__main__':
    main()
