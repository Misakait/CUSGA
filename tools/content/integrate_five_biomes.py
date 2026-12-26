"""把内容接入现有房间、怪物、玩家与轮回配置，保持节点架构和资源身份。"""
from build_five_biomes import *
from resource_node_appearance import appearance

THEMES={
 'ancient_tree':['wood_bark','wood_resin'],'deep_forest':['wood_herb','wood_mushroom'],
 'sea_of_flowers':['wood_honey','wood_seed'],'spirit_bamboo_path':['wood_bamboo','wood_fiber'],
 'vine_swamp':['wood_mushroom','wood_herb'],'fossil_cliff':['earth_bone','earth_ochre'],
 'gem_vein':['earth_quartz','earth_flint'],'karst_cave':['earth_clay','earth_coal'],
 'rocky_plain':['earth_ore','earth_salt'],'meteor_crater':['earth_ore','earth_quartz'],
 'frozen_lake':['water_icejade','water_silverfish'],'coral_shoal':['water_coral','water_pearl'],
 'deep_sea_rift':['water_silk','water_glue'],'crystal_river':['water_icejade','water_kelp'],
 'magnetite_mine':['gold_magnet','gold_iron'],'gear_wasteland':['gold_gear','gold_core'],
 'golden_sand_plain':['gold_sand','gold_wire'],'copper_rust_forest':['gold_copper','gold_silver'],
}

def write_maps():
    for t,b in enumerate(BIO,1):
        for index,p in enumerate(sorted((ROOT/f'scenes/map_scenes/map_env/{b}').rglob('*.tscn'))):
            stem=p.stem
            chosen=[b+'_'+RAWS[t-1][i%8][0] for i in (index,index+3,index+5)]
            chosen=list(dict.fromkeys(THEMES.get(stem,[])+(['fish'] if t in [1,3] and any(x in stem for x in ['swamp','river','lake','pool','shoal']) else [])+chosen))[:4]
            common=['branch','stone','wood_fiber','berry','leaf'] if t==1 else ['branch','stone',b+'_'+RAWS[t-1][0][0]]
            keys=list(dict.fromkeys(common+chosen)); entries=[]; subs=''
            text='[gd_resource type="Resource" script_class="RoomTerrainProfile" format=3]\n\n'
            for path,i in [('core/map/room_terrain_profile.gd','profile'),('core/map/room_terrain_pool_entry.gd','entry'),('resources/interaction/terrain_card_data.gd','terrain'),('resources/interaction/reusable_gathering_interaction.gd','gather'),('resources/loot/loot_drop.gd','drop'),('resources/loot/loot_table.gd','loot')]: text+=ext('Script',path,i)
            for n,key in enumerate(keys):
                d=ITEMS[key]
                tag='wood' if key in ['branch','wood_resin','wood_bamboo','wood_bark','water_driftwood'] else 'fishing' if key in ['fish','water_silverfish'] else 'stone' if (t>1 and not any(x in key for x in ['silk','glue','kelp','flower','wire','silverfish'])) or key=='stone' else 'bush'
                tool={'wood':5,'stone':6,'fishing':7,'bush':5}[tag]
                tint, visual_scale = appearance(key)
                text+=ext('Resource',d['path'],'item'+str(n))+ext('Texture2D',d['icon'],'icon'+str(n)); entries.append(sub('entry'+str(n)))
                base=16+t*4 if tag!='bush' else 12+t*2
                subs+=f'\n[sub_resource type="Resource" id="drop{n}"]\nscript = {ref("drop")}\nItem = {ref("item"+str(n))}\nMinAmount = 2\nMaxAmount = 4\n\n[sub_resource type="Resource" id="loot{n}"]\nscript = {ref("loot")}\nDrops = '+arr([sub('drop'+str(n))],'ExtResource("drop")')+f'\n\n[sub_resource type="Resource" id="gather{n}"]\nscript = {ref("gather")}\nTimeCost = {base}\nGatheringTag = &{q(tag)}\nEncounterTag = &"{b}_encounter"\nMinimumTimeCost = 4\nEffectiveToolSlot = {tool}\nMaxHarvestCount = 3\nRefreshTimeCost = {100+t*20}\nDropTable = {sub("loot"+str(n))}\n\n[sub_resource type="Resource" id="terrain{n}"]\nscript = {ref("terrain")}\nCardId = &{q(stem+"_"+key)}\nCardName = '+q(d['name']+dict(wood='林',stone='矿脉',fishing='鱼群',bush='丛')[tag])+f'\nCardIcon = {ref("icon"+str(n))}\nDescription = '+q(f'可采集 3 次，每次 2～4 个；耗尽后经过 {100+t*20} 行动值再生。基础耗时 {base}，对应工具可减耗。')+f'\nInteractionBehavior = {sub("gather"+str(n))}\n\n[sub_resource type="Resource" id="entry{n}"]\nscript = {ref("entry")}\nTerrainData = {sub("terrain"+str(n))}\nWeight = {2.0 if n<len(common) else 3.0}\n'
                subs = subs.replace(f'CardIcon = {ref("icon"+str(n))}\n', f'CardIcon = {ref("icon"+str(n))}\nWorldTint = {tint}\nWorldVisualScale = {visual_scale}\n')
            profile=f'resources/content/terrain/{b}/{stem}.tres'
            text+=subs+'\n[resource]\nscript = '+ref('profile')+'\nTerrainPool = '+arr(entries,'ExtResource("entry")')+'\nGuaranteedEntries = '+arr(entries,'ExtResource("entry")')+f'\nMinCount = {len(keys)+1}\nMaxCount = {min(len(keys)+3,12)}\n'
            put(profile,text)
            s=p.read_text(encoding='utf-8')
            s=re.sub(r'\[ext_resource type="Resource"[^\n]*path="res://resources/(?:map/terrain|content/terrain)/[^\n]+',lambda m:re.sub(r'uid="[^"]+" ','',re.sub(r'path="[^"]+"','path="res://'+profile+'"',m.group(0))),s)
            p.write_text(s,encoding='utf-8')
            MAPS.append(dict(biome=b,tier=t,scene=p.relative_to(ROOT).as_posix(),profile=profile,resources=keys))

def write_markets(maps):
    """从各境正式地形的采集清单生成换料白名单，参数为地图记录列表，无返回值。"""
    # 以配方产物为排除集，防止后续调整采集物时把加工品纳入集市。
    products = {recipe['output'] for recipe in RECIPES}
    for biome, label in zip(BIO, LABEL):
        # 每境只认正式集市的完整场景路径，避免普通测试地图或同名房间误用。
        rooms = [room for room in maps if room['biome'] == biome]
        # 解包恰好一个场景，地图配置有遗漏或重复时应在构建阶段发现。
        scene, = [room['scene'] for room in rooms if '/market/' in room['scene']]
        # 保留清单中的物品顺序，固定按钮位置，不因背包内容变化而跳动。
        gathered = {key for room in rooms for key in room['resources']}
        # 仅允许可采集原料，掉落专属物、胚、遗珍及加工品均不参与。
        goods = [key for key, item in ITEMS.items() if key in gathered and key not in products
                 and item['kind'] == '材料' and not key.endswith('_essence')]
        # 使用资源强引用，导出的游戏无需读取构建清单。
        text = '[gd_resource type="Resource" format=3]\n\n' + ext('Script', 'resources/market/market_stock.gd', 'stock')
        text += ''.join(ext('Resource', ITEMS[key]['path'], key) for key in goods)
        text += '\n[resource]\nscript = ' + ref('stock') + '\nregion_name = ' + q(label + '境')
        text += '\nregion_dir = ' + q('res://scenes/map_scenes/map_env/' + biome + '/')
        text += '\nmarket_scene = ' + q('res://' + scene) + '\nmaterials = ' + arr([ref(key) for key in goods]) + '\n'
        put(f'resources/market/{biome}.tres', text)

def write_monsters():
    by_biome={b:[] for b in BIO}
    element_tier={1:1,2:2,3:5,4:3,5:4}
    for p in sorted((ROOT/'resources/monster').glob('*.tres')):
        if p.stem.startswith('test_'): continue
        s=p.read_text(encoding='utf-8'); m=re.search(r'^ElementalProperty = (\d+)',s,re.M)
        if not m or int(m.group(1)) not in element_tier: continue
        t=element_tier[int(m.group(1))]; b=BIO[t-1]
        # 怪物基础属性完全沿用项目原有配置；本工具只新增或替换掉落池。
        # 这样重新生成内容时不会把战斗平衡和用户已有的怪物数值改掉。
        pool=f'resources/content/drops/{p.stem}.tres'
        text='[gd_resource type="Resource" format=3]\n\n'+ext('Script','resources/loot/monster_drop_pool.gd','pool')+ext('Script','resources/loot/monster_drop_entry.gd','entry')
        raw=b+'_'+RAWS[t-1][int(hashlib.md5(p.stem.encode()).hexdigest()[:4],16)%8][0]
        drops=[(ITEMS[raw]['path'],40),(ITEMS[b+'_essence']['path'],15),(f'items/imprint/{"metal" if b=="gold" else b}_embryo.tres',30),('items/imprint/universal_embryo.tres',5),(ITEMS[b+'_relic_weapon']['path'],2),(ITEMS['leather']['path'],8)]
        subs=''; entries=[]
        for n,(path,weight) in enumerate(drops):
            text+=ext('Resource',path,'item'+str(n)); subs+=f'\n[sub_resource type="Resource" id="e{n}"]\nscript = {ref("entry")}\ndrop_weight = {weight}\ndrop_item = {ref("item"+str(n))}\n'; entries.append(sub('e'+str(n)))
        put(pool,text+subs+'\n[resource]\nscript = '+ref('pool')+'\ndraw_count = 3\nentries = '+arr(entries,'ExtResource("entry")')+'\n')
        if 'id="content_drop_pool"' not in s:
            index=s.find('\n[sub_resource'); s=s[:index]+'\n'+ext('Resource',pool,'content_drop_pool')+s[index:]
        s=re.sub(r'^drop_pool = .*$', 'drop_pool = '+ref('content_drop_pool'),s,flags=re.M) if re.search(r'^drop_pool =',s,re.M) else s+'\ndrop_pool = '+ref('content_drop_pool')+'\n'
        p.write_text(s,encoding='utf-8',newline='\n'); by_biome[b].append(p.relative_to(ROOT).as_posix())
        MONSTERS.append(dict(path=p.relative_to(ROOT).as_posix(),name=re.search(r'MonsterName = "([^"]+)"',s).group(1),biome=b,tier=t,pool=pool,material=raw))
    return by_biome

def bind_player():
    p=ROOT/'scenes/player_scenes/Player.tscn'; s=p.read_text(encoding='utf-8')
    if 'id="content_book"' not in s:
        extra=ext('Resource','resources/content/recipe_book.tres','content_book')+''.join(ext('Resource','resources/content/sets/'+d['id']+'.tres','content_set_'+d['id']) for d in SETS)
        i=s.find('\n[sub_resource'); s=s[:i]+'\n'+extra+s[i:]
    s=s.replace('RecipeBook = SubResource("Resource_oyr7h")','RecipeBook = '+ref('content_book'))
    line='AllSetDatabase = '+arr([ref('content_set_'+d['id']) for d in SETS],'ExtResource("content_set_wood_warden")')
    if 'AllSetDatabase = ' in s: s=re.sub(r'^AllSetDatabase = .*$',line,s,flags=re.M)
    else: s=s.replace('script = ExtResource("7_b744r")','script = ExtResource("7_b744r")\n'+line)
    p.write_text(s,encoding='utf-8')

def bind_encounters(by_biome):
    for b in BIO:
        p=ROOT/f'resources/map/biomes_new/{b}_biome.tres'; s=p.read_text(encoding='utf-8')
        if 'id="content_encounter_script"' in s: continue
        text=ext('Script','resources/map/passage_guard_encounter_data.gd','content_encounter_script'); subs=''; enc=[]
        for n,path in enumerate(by_biome[b][:4]):
            text+=ext('Resource',path,'content_monster'+str(n)); subs+='\n[sub_resource type="Resource" id="content_encounter'+str(n)+'"]\nscript = '+ref('content_encounter_script')+'\nMonsters = '+arr([ref('content_monster'+str(n))])+'\n'; enc.append(sub('content_encounter'+str(n)))
        i=s.find('\n[sub_resource'); s=s[:i]+'\n'+text+subs+s[i:]
        s=re.sub(r'(scene_dir = "[^\n]+)',lambda m:m.group(1)+'\nguard_encounter_pool = '+arr(enc),s); p.write_text(s,encoding='utf-8')
    p=ROOT/'scenes/Main.tscn'; s=p.read_text(encoding='utf-8')
    if 'id="content_wood_encounter0"' not in s:
        extra=''; subs=''; rules=[]
        for b in BIO:
            for n,path in enumerate(by_biome[b][:3]):
                mid=f'content_{b}_monster{n}'; rid=f'content_{b}_encounter{n}'
                extra+=ext('Resource',path,mid); subs+=f'\n[sub_resource type="Resource" id="{rid}"]\nscript = ExtResource("9_bb450")\nTriggerTag = &"{b}_encounter"\nMonsterToSpawn = '+arr([ref(mid)])+'\nExtraChanceMultiplier = 1.0\nSpawnMessage = '+q('采集惊动了'+LABEL[BIO.index(b)]+'生态守卫！')+'\n'; rules.append(sub(rid))
        i=s.find('\n[sub_resource'); s=s[:i]+'\n'+extra+subs+s[i:]
        s=re.sub(r'^GatheringRules = .*$', 'BaseGatheringSpawnChance = 0.04\nNightChanceMultiplier = 3.0\nGatheringRules = '+arr(rules),s,flags=re.M); p.write_text(s,encoding='utf-8')

def bind_production_economy():
    goods=['branch','stone','wood_fiber','wood_herb','berry','rope','Ax','Pickaxe','FishingRod','herb_bandage','berry_ration','wood_satchel']
    text='[gd_resource type="Resource" format=3 uid="uid://bvwok4goxoivg"]\n\n'+ext('Script','resources/shop/shop_catalog.gd','catalog')
    for i,key in enumerate(goods): text+=ext('Resource',ITEMS[key]['path'],'g'+str(i))
    put('resources/shop/shop_catalog.tres',text+'\n[resource]\nscript = '+ref('catalog')+'\nGoods = '+arr([ref('g'+str(i)) for i in range(len(goods))])+'\nAlsoIncludeEveryPricedItem = false\n')
    p=ROOT/'resources/map/default_passage_guard_settings.tres'
    text=p.read_text(encoding='utf-8'); text=re.sub(r'^BaseGuardChance = .*$', 'BaseGuardChance = 0.28',text,flags=re.M); p.write_text(text,encoding='utf-8')
    p=ROOT/'resources/recipe/res/campfire_recipe.tres'
    text=p.read_text(encoding='utf-8')
    if not re.search(r'^Category =',text,re.M): text+='\nCategory = "建筑"\n'
    p.write_text(text,encoding='utf-8')


def bind_settlement_and_tags():
    p=ROOT/'resources/tags/default_tag_catalog.tres'; s=p.read_text(encoding='utf-8'); values=re.findall(r'&"([^"]+)"',s)+['content_item','fishing']+[b+'_encounter' for b in BIO]
    s=re.sub(r'^Tags = .*$', 'Tags = '+tags(sorted(set(values))),s,flags=re.M); p.write_text(s,encoding='utf-8')
    p=ROOT/'resources/save/settlement_config.tres'; s=p.read_text(encoding='utf-8')
    if 'id="content_wood_relic"' not in s:
        i=s.find('\n[resource]'); s=s[:i]+'\n'+''.join(ext('Resource',ITEMS[b+'_essence']['path'],'content_'+b+'_relic') for b in BIO)+s[i:]
        s+='\nenable_death_test_reward = false\nallowed_resources = '+arr([ref('content_'+b+'_relic') for b in BIO])+'\n'
        # 正式内容开启跨进程保存；仅修改配置，不直接读取或改写玩家存档。
        if not re.search(r'^persistence_enabled =',s,re.M): s+='persistence_enabled = true\n'
        p.write_text(s,encoding='utf-8')
    # 篝火配方和拆除统一到地图实际产出的树枝身份，保留原配方一根树枝的成本。
    for path in ['resources/recipe/res/campfire_recipe.tres','items/environment/campfire.tres']:
        p=ROOT/path; s=p.read_text(encoding='utf-8'); s=re.sub(r'\[ext_resource type="Resource"[^\n]*path="res://resources/item/card/res_cards/branch.tres"[^\n]*',lambda m:re.sub(r'uid="[^"]+" ','',m.group(0).replace('resources/item/card/res_cards/branch.tres',ITEMS['branch']['path'])),s); p.write_text(s,encoding='utf-8')

if __name__=='__main__':
    for d in RECIPES: d.setdefault("path", "resources/content/recipes/"+d["id"]+".tres")
    write_maps(); by_biome=write_monsters(); bind_player(); bind_encounters(by_biome); bind_settlement_and_tags(); bind_production_economy()
    write_markets(MAPS)
    put('resources/content/content_manifest.json',json.dumps(dict(items=ITEMS,recipes=RECIPES,maps=MAPS,sets=SETS,monsters=MONSTERS,stations=STATIONS),ensure_ascii=False,indent=2))
    print(f'已接入 {len(MAPS)} 个地图，{len(MONSTERS)} 种怪物，{len(RECIPES)} 个配方')
