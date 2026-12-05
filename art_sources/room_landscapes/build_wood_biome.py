"""把独立景物场景拼入12张木生态地图；原地图外形、连接、碰撞和物资数值不变。"""
from pathlib import Path
import json
import math
import re
import sys

sys.dont_write_bytecode=True
import build_wood_samples as base
import draw_wood_expansion as art

ROOT=base.ROOT
MANIFEST=json.loads((ROOT/'resources/content/content_manifest.json').read_text(encoding='utf8'))
MAPS=[d for d in MANIFEST['maps'] if d['tier']==1]

THEMES={
 'deep_forest':('幽深密林','birch_tree',['blue_mushrooms','amber_mushrooms','herb_patch','fern']),
 'sea_of_flowers':('繁花之海','flowering_tree',['white_flowers','violet_flowers','honey_hive','herb_patch']),
 'vine_swamp':('藤蔓湿地','willow_tree',['cattails','lotus_leaves','herb_patch','blue_mushrooms']),
 'jade_abyss_exchange':('碧渊集市','birch_tree',['honey_hive','herb_patch','white_flowers','leaf_bush']),
 'ancient_root_tunnel':('古根隧道','spruce_tree',['blue_mushrooms','fern','amber_mushrooms','leaf_bush']),
 'bamboo_wind_path':('竹风小径','bamboo',['herb_patch','blue_mushrooms','white_flowers','fern']),
 'honey_meadow':('蜜香草甸','flowering_tree',['honey_hive','white_flowers','violet_flowers','leaf_bush']),
 'mossy_valley':('苔藓山谷','birch_tree',['blue_mushrooms','amber_mushrooms','fern','herb_patch']),
 'tree_shadow_path':('树影小径','spruce_tree',['herb_patch','honey_hive','white_flowers','fern']),
 'gate_of_jade_abyss':('碧渊之门','birch_tree',['white_flowers','herb_patch','violet_flowers','leaf_bush']),
}


def scene_text(placements,areas):
    names=list(dict.fromkeys(p[0] for p in placements))
    lines=['[gd_scene format=3]','']
    for name in names:
        lines.append(f'[ext_resource type="PackedScene" path="res://scenes/map_scenes/decorations/props/{name}.tscn" id="{name}"]')
    lines+=['','[node name="PixelScenery" type="Node2D"]','texture_filter = 1']
    for index,(name,x,y,flip) in enumerate(placements):
        lines+=['',f'[node name="{name.title().replace("_","")}{index+1}" parent="." instance=ExtResource("{name}")]',
                f'position = Vector2({x}, {y})',f'scale = Vector2({-2 if flip else 2}, 2)']
    lines+=['','[node name="ResourceAreas" type="Node2D" parent="."]','visible = false']
    for name,materials,points in areas:
        lines+=['',f'[node name="{name}" type="Polygon2D" parent="ResourceAreas"]',
                'polygon = PackedVector2Array('+', '.join(str(v) for p in points for v in p)+')',
                'color = Color(0.5, 0.9, 0.55, 0.3)',
                'metadata/materials = ['+', '.join('"'+m+'"' for m in materials)+']']
    lines.append('')
    return '\n'.join(lines)


def layout(kind):
    _,tree,flora=THEMES[kind]
    props=[]
    def put(name,x,y,flip=False):props.append((name,x,y,flip))
    if kind=='vine_swamp':
        put('forest_pool',835,548);put('forest_pool',962,522,True)
    put(tree,306,260)
    put('spruce_tree' if kind in ['deep_forest','ancient_root_tunnel','tree_shadow_path'] else tree,467,241,True)
    put('fallen_log',453,312);put('hollow_stump',236,315)
    put('moss_rock',914,232);put('moss_rock',1021,285,True)
    if kind in ['mossy_valley','gate_of_jade_abyss']:put('spirit_stone',863,280)
    put('berry_bush',253,488);put('berry_bush',361,532,True);put('leaf_bush',238,570)
    put('fiber_grass',473,535);put('fiber_grass',554,565,True)
    for i,name in enumerate(flora):put(name,758+(i%2)*190,491+(i//2)*68,i%2==1)
    if kind=='vine_swamp':
        put('lotus_leaves',839,525);put('lotus_leaves',946,507,True)
        put('cattails',762,560);put('cattails',1015,560,True)
    elif kind=='jade_abyss_exchange':
        put('market_stall',632,237);put('hollow_stump',735,258)
        put('white_flowers',558,250);put('violet_flowers',732,240)
    elif kind in ['ancient_root_tunnel','gate_of_jade_abyss']:
        put('root_arch',631,262)
        put('spirit_stone',535,275);put('spirit_stone',735,275,True)
    elif kind in ['sea_of_flowers','honey_meadow']:
        put('honey_hive',850,262);put('flowering_tree',1004,261,True)
        for i,(x,y) in enumerate([(228,428),(374,443),(748,558),(845,577),(1008,575),(802,444),(425,203)]):
            put('white_flowers' if i%2 else 'violet_flowers',x,y,i%2==0)
    elif kind in ['deep_forest','mossy_valley','tree_shadow_path']:
        put('birch_tree',1033,450,True);put('fern',872,321)
        put('blue_mushrooms',356,301);put('fallen_log',722,562,True)
    elif kind=='bamboo_wind_path':
        for x,y in [(739,256),(836,228),(1010,285),(431,564)]:put('bamboo',x,y,x>800)
    # 小景物围绕各片采集地边缘，不占据中央横纵通路。
    for i,(x,y) in enumerate([(212,273),(391,203),(538,275),(287,324),(865,206),(1060,281),
                              (192,497),(401,574),(427,502),(590,557),(697,483),(1045,560)]):
        put('fern' if i%3 else 'leaf_bush',x,y,i%2==0)
    for i,(x,y) in enumerate([(240,217),(376,288),(533,231),(826,279),(977,328),(201,456),
                              (344,583),(602,513),(714,568),(1031,449),(861,582),(1065,513)]):
        put('grass_tuft',x,y,i%2==0)
    for x,y in [(336,322),(494,292),(848,565)]:put('fallen_leaves',x,y)
    for x,y in [(212,531),(564,587),(1046,314)]:put('white_flowers',x,y)
    materials=next(d['resources'] for d in MAPS if Path(d['scene']).stem==kind)
    if 'wood_bamboo' in materials:
        put('bamboo',718,271);put('bamboo',788,285,True)
    areas=[('TreeGrove',['branch','wood_bark','wood_resin'],[(200,192),(534,192),(569,245),(552,331),(202,331)]),
           ('RockBank',['stone'],[(824,173),(1048,188),(1077,265),(1048,329),(824,322)]),
           ('BerryPatch',['berry','leaf'],[(188,428),(380,422),(423,471),(416,588),(198,592)]),
           ('FiberPatch',['wood_fiber'],[(430,451),(589,448),(626,510),(606,593),(433,592)]),
           ('ForestFloor',['wood_herb','wood_mushroom','wood_seed','wood_honey'],
            [(701,427),(1032,427),(1062,488),(1042,596),(711,596)])]
    if kind=='vine_swamp':
        # 鱼点只对应浅池与荷叶，菌菇与灵草留在池畔植物中。
        # 两个池心都有实体，完整沿岸区域要容得下多处鱼点，并给玩家留下靠岸的位置。
        areas.append(('Ponds',['fish'],[(738,465),(810,441),(976,434),(1057,467),
                                       (1069,533),(998,591),(785,601),(734,562)]))
        areas.append(('MushroomBank',['wood_herb','wood_mushroom','wood_seed'],
                      [(683,414),(1030,414),(1062,461),(1042,500),(686,500)]))
        put('blue_mushrooms',756,456);put('herb_patch',963,445)
    if 'wood_bamboo' in materials:
        areas.append(('BambooStand',['wood_bamboo'],[(657,179),(811,179),(827,313),(659,319)]))
    supported=[]
    for prop in props:
        name,x,y,flip=prop
        if name=='honey_hive':
            # 蜂巢挂在真实树冠下，避免悬空的树枝看起来像漂浮物。
            nearby=any(n in ['birch_tree','willow_tree','flowering_tree','spruce_tree']
                       and abs(tx-x)<65 and abs(ty-y)<65 for n,tx,ty,_ in props)
            if not nearby:supported.append(('birch_tree',x-20,y+20,False))
        supported.append(prop)
    return supported,areas


def surfaces(ground,kind):
    groups=[set(),set(),set()]
    for x,y in ground:
        wx,wy=x*16+8,y*16+8
        if base.patch(wx,wy,[(338,269,158,75),(462,301,100,39)]):
            groups[2].add((x,y))
        elif base.patch(wx,wy,[(290,519,125,84),(522,538,103,70),(874,520,185,91),(940,258,139,75)]):
            groups[1].add((x,y))
    cells=[]
    for terrain,points in enumerate(groups):
        for x,y in sorted(points):
            mask=sum(1<<i for i,(dx,dy) in enumerate(base.NEIGHBORS) if (x+dx,y+dy) in points)
            cells.append((x,y,0,mask%16,terrain*16+mask//16,0))
    return cells


def enrich_existing(kind):
    path=ROOT/f'scenes/map_scenes/decorations/{kind}_pixel.tscn'
    text=path.read_text(encoding='utf8')
    extras=([('birch_tree',693,229,False),('fallen_log',249,408,False),
             ('fern',540,278,False),('blue_mushrooms',342,318,False),('amber_mushrooms',534,326,False),
             ('herb_patch',745,500,False),('leaf_bush',1057,466,True),('white_flowers',369,588,False)]
            if kind=='ancient_tree' else
            [('fern',720,280,False),('blue_mushrooms',410,289,False),('herb_patch',1050,346,False),
             ('fallen_log',688,572,False),('violet_flowers',338,571,False),('leaf_bush',186,424,False)])
    refs='\n'.join(f'[ext_resource type="PackedScene" path="res://scenes/map_scenes/decorations/props/{name}.tscn" id="extra_{name}"]'
                   for name in dict.fromkeys(p[0] for p in extras))+'\n\n'
    text=text.replace('[node name="PixelScenery"',refs+'[node name="PixelScenery"',1)
    nodes=[]
    for i,(name,x,y,flip) in enumerate(extras):
        nodes+=['',f'[node name="Extra{i+1}" parent="." instance=ExtResource("extra_{name}")]',
                f'position = Vector2({x}, {y})',f'scale = Vector2({-2 if flip else 2}, 2)']
    text=text.replace('[node name="ResourceAreas"','\n'.join(nodes)+'\n\n[node name="ResourceAreas"',1)
    path.write_text(text,encoding='utf8')


def main():
    base.sprites.main();art.main();base.make_tiles();base.make_prop_scenes()
    for d in MAPS:
        kind=Path(d['scene']).stem
        if kind in ['ancient_tree','spirit_bamboo_path']:
            base.place_scenery(kind);enrich_existing(kind);base.build_room(kind)
        else:
            props,areas=layout(kind)
            (ROOT/f'scenes/map_scenes/decorations/{kind}_pixel.tscn').write_text(scene_text(props,areas),encoding='utf8')
            ground={(c[0],c[1]) for c in base.read_layers((ROOT/d['scene']).read_text(encoding='utf8'))['MapContainer/Ground/TileMapLayer']}
            base.build_room(kind,surfaces(ground,kind))
    print('木生态接入完成：31种景物，12张地图')


if __name__=='__main__':main()
