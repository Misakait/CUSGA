"""生成五生态资源与清单。无需运行 Godot 命令行；运行验证必须使用编辑器 MCP。"""
from pathlib import Path
import json, re, math, hashlib, subprocess

ROOT = Path(__file__).resolve().parents[2]
ITEMS = {}; RECIPES = []; MAPS = []; SETS = []; MONSTERS = []
BIO = ['wood', 'earth', 'water', 'fire', 'gold']
LABEL = ['木', '土', '水', '火', '金']
COLORS = ['#77b954', '#c59758', '#58acd0', '#ed874a', '#dbbd5b']
ATTR = ['物攻','物防','法强','法抗','速度','生命上限','能量上限','固定物穿','物穿率','固定法穿','法穿率','暴击率','暴击倍率','闪避率','吸血率']
STATIONS = {'':'徒手','workbench':'工作台','kiln':'陶窑','alchemy':'炼药台','loom':'织造台','forge':'锻造炉','master_forge':'精工台'}

def put(path, text):
    p = ROOT/path; p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding='utf-8', newline='\n')

def q(v): return json.dumps(v, ensure_ascii=False)
def ref(i): return f'ExtResource("{i}")'
def sub(i): return f'SubResource("{i}")'
def ext(typ, path, i): return f'[ext_resource type="{typ}" path="res://{path}" id="{i}"]\n'
def arr(values, typ='Resource'): return f'Array[{typ}](['+', '.join(values)+'])'
def tags(values): return arr(['&'+q(v) for v in values], 'StringName')

def icon(key, tier, shape='crystal'):
    shapes = {
      'herb':'<path d="M30 52V20M30 37Q9 36 12 18Q31 17 30 37M31 30Q52 29 51 11Q32 12 31 30" fill="COLOR"/>',
      'crystal':'<path d="M15 24L31 8L49 22L44 48L28 56L12 42Z" fill="COLOR"/><path d="M31 8L28 56M15 24L49 22M12 42L44 48" fill="none"/>',
      'fiber':'<path d="M15 14Q48 7 48 21Q12 23 15 34Q52 28 48 45Q29 61 15 48" fill="none" stroke="COLOR" stroke-width="8"/>',
      'wood':'<path d="M13 47L25 9L46 15L40 55Z" fill="COLOR"/><path d="M22 46L32 20M31 48L38 23" fill="none"/>',
      'food':'<path d="M10 32H54Q52 56 32 56Q12 55 10 32Z" fill="COLOR"/><path d="M22 25Q16 19 22 12M33 25Q27 18 34 9M43 25Q37 19 43 12" fill="none"/>',
      'potion':'<path d="M24 9H40V24L51 45Q53 56 43 57H21Q11 56 13 45L24 24Z" fill="COLOR"/><path d="M18 39H46M23 16H41" fill="none"/>',
      'fish':'<path d="M11 32L3 20V45L11 34Q33 9 56 31Q35 54 11 32Z" fill="COLOR"/><circle cx="44" cy="29" r="3" fill="#eee"/>',
      'relic':'<path d="M32 5L40 21L58 24L45 37L48 56L32 47L16 56L19 37L6 24L24 21Z" fill="COLOR"/><circle cx="32" cy="31" r="8" fill="#efe5b5"/>',
      'ingot':'<path d="M14 20L41 15L55 38L45 51L7 46Z" fill="COLOR"/><path d="M14 20L19 37L55 38M19 37L7 46" fill="none"/>',
      'building':'<path d="M8 30L31 10L56 30H49V54H15V30Z" fill="COLOR"/><path d="M26 54V35H38V54" fill="#2c3342"/>',
    }
    # 使用可编辑矢量轮廓，材料类型和生态颜色共同区分内容。
    svg='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><g stroke="#252b37" stroke-width="3" stroke-linejoin="round" stroke-linecap="round">'+shapes[shape].replace('COLOR',COLORS[tier-1])+'</g></svg>'
    path=f'res/content/icons/{key}.svg'; put(path,svg); return path

def item(key,name,tier,kind='材料',shape='crystal',path=None,existing_icon=None,**extra):
    ITEMS[key]=dict(id=key,name=name,tier=tier,kind=kind,path=path or f'resources/content/items/{key}.tres',icon=existing_icon or icon(key,tier,shape),**extra)

def recipe(key,inputs,station='',amount=1,cost=None,path=None):
    d=dict(id=key,output=key,inputs=inputs,station=station,amount=amount,cost=cost if cost is not None else 2+ITEMS[key]['tier']*2,category={'材料':'材料加工'}.get(ITEMS[key]['kind'],ITEMS[key]['kind']))
    if path: d['path']=path
    RECIPES.append(d)

for key,name,path,shape in [('branch','树枝','items/items/branch.tres','wood'),('stone','小石块','items/items/littlerock.tres','crystal'),('berry','浆果','items/items/berry.tres','food'),('leaf','树叶','items/items/leaf.tres','herb'),('leather','皮革','items/items/leather.tres','fiber'),('fish','鱼','items/items/fish.tres','fish')]:
    item(key,name,1,path=path,shape=shape)

RAWS=[
 [('fiber','粗麻','fiber'),('resin','树脂','wood'),('herb','灵草','herb'),('bamboo','韧竹','wood'),('mushroom','青伞菇','herb'),('honey','野蜂蜜','potion'),('bark','古树皮','wood'),('seed','草籽','herb')],
 [('clay','黏土','crystal'),('flint','燧石','crystal'),('ore','粗铁矿','crystal'),('salt','岩盐','crystal'),('bone','化石骨','crystal'),('quartz','石英','crystal'),('coal','煤块','crystal'),('ochre','赭石','crystal')],
 [('coral','珊瑚','herb'),('pearl','珍珠','crystal'),('silk','鲛绡','fiber'),('glue','蚌胶','potion'),('kelp','海带','herb'),('icejade','寒玉','crystal'),('driftwood','沉木','wood'),('silverfish','银鳞鱼','fish')],
 [('obsidian','黑曜石','crystal'),('ember','余烬','crystal'),('sulfur','硫磺','crystal'),('flower','焰花','herb'),('crystal','炽晶','crystal'),('ash','火山灰','crystal'),('ore','赤铁矿','crystal'),('scale','熔甲片','crystal')],
 [('iron','精铁矿','crystal'),('copper','赤铜矿','crystal'),('sand','金砂','crystal'),('magnet','磁石','crystal'),('gear','旧齿轮','ingot'),('silver','银矿','crystal'),('wire','精金丝','fiber'),('core','晶核碎片','crystal')],
]
for t,b in enumerate(BIO,1):
    for suffix,name,shape in RAWS[t-1]: item(b+'_'+suffix,name,t,shape=shape)
    item(b+'_essence',['青木遗珍','地脉遗珍','沧海遗珍','赤焰遗珍','精金遗珍'][t-1],t,'探索目标','relic',sell=150*t,description='可在归藏匣寄存带出，也可用于稀有装备和五行归途印。')

PROCESSING=[
 ('rope','麻绳',1,{'wood_fiber':3},'',2,'fiber'),
 ('wood_board','韧木板',1,{'branch':3,'wood_resin':1},'workbench',2,'wood'),
 ('wood_thread','树皮纤维',1,{'wood_bark':2,'wood_fiber':1},'workbench',2,'fiber'),
 ('earth_brick','陶砖',2,{'earth_clay':3,'branch':1},'kiln',2,'ingot'),
 ('earth_ingot','生铁锭',2,{'earth_ore':3,'earth_coal':1},'kiln',1,'ingot'),
 ('earth_plate','岩骨甲片',2,{'earth_bone':2,'earth_flint':2,'earth_ochre':1,'rope':1},'workbench',2,'ingot'),
 ('water_cloth','鲛绡布',3,{'water_silk':2,'water_glue':1},'loom',2,'fiber'),
 ('water_jade','寒玉髓',3,{'water_icejade':2,'earth_quartz':1},'loom',1,'crystal'),
 ('water_board','沉木板',3,{'water_driftwood':3,'water_glue':1},'workbench',2,'wood'),
 ('fire_steel','淬火钢',4,{'fire_ore':3,'earth_ingot':1,'fire_ember':1,'fire_sulfur':1},'forge',2,'ingot'),
 ('fire_glass','火琉璃',4,{'fire_crystal':2,'earth_quartz':1},'forge',2,'crystal'),
 ('fire_lining','耐热甲衬',4,{'fire_scale':2,'water_cloth':1},'loom',2,'fiber'),
 ('gold_alloy','精金合金',5,{'gold_iron':2,'gold_copper':2,'fire_steel':1},'forge',2,'ingot'),
 ('gold_filament','灵磁金丝',5,{'gold_wire':2,'gold_magnet':1},'master_forge',2,'fiber'),
 ('gold_crystal','聚能晶核',5,{'gold_core':3,'water_jade':1,'fire_glass':1},'master_forge',1,'crystal'),
]
for key,name,t,inputs,station,count,shape in PROCESSING:
    item(key,name,t,shape=shape); recipe(key,inputs,station,count)
for t,b in enumerate(BIO,1): recipe(b+'_essence',{b+'_'+RAWS[t-1][i][0]:4 for i in (1,3,5)},['workbench','kiln','loom','forge','master_forge'][t-1],cost=12)

BUILDINGS=[
 ('workbench','工作台',1,{'branch':6,'stone':4,'wood_fiber':3},'','station'),
 ('kiln','陶窑',2,{'earth_clay':6,'stone':8,'rope':2},'workbench','station'),
 ('alchemy','炼药台',2,{'earth_brick':4,'wood_herb':5,'wood_resin':2},'workbench','station'),
 ('loom','织造台',3,{'water_coral':4,'water_silk':4,'wood_board':4},'workbench','station'),
 ('forge','锻造炉',4,{'fire_obsidian':6,'fire_ember':4,'earth_brick':6},'kiln','station'),
 ('master_forge','精工台',5,{'gold_alloy':4,'gold_gear':4,'fire_glass':3,'water_board':2},'forge','station'),
 ('shelter','药草营帐',1,{'wood_board':4,'rope':3,'wood_herb':4},'workbench','rest'),
 ('harvest_vault','归藏匣',2,{'wood_board':4,'earth_brick':3,'rope':2},'workbench','vault'),
 ('return_altar','归途祭坛',5,{'gold_alloy':4,'gold_crystal':2,'fire_glass':4},'master_forge','ending'),
]
for key,name,t,inputs,station,action in BUILDINGS:
    desc={'station':f'放置后靠近按 F 打开{name}。对应配方需要在设施交互范围内制作。','rest':'每次休息消耗 40 行动值，最多恢复 400 生命。','vault':'靠近按 F，将背包中可容纳的五行遗珍整组寄存。寄存后本局不可撤回，本局结束后进入局外仓库。','ending':'持有五行归途印，靠近按 F 完成本局通关并结算。'}[action]
    item(key,name,t,'建筑','building',action=action,description=desc); recipe(key,inputs,station,cost=8)
item('campfire','篝火',1,'建筑',path='items/environment/campfire.tres',existing_icon='res/environment/campfire.png',action='existing')
recipe('campfire',{'branch':1},cost=0,path='resources/recipe/res/campfire_recipe.tres')

PREFIX=['青藤','岩骨','沧澜','赤曜','天工']
MAIN=['wood_board','earth_plate','water_cloth','fire_steel','gold_alloy']
SECOND=['wood_thread','earth_ingot','water_jade','fire_lining','gold_filament']
ARMOR=[('helmet','头盔',0,'LeatherHelmet'),('chest','胸甲',1,'LeatherBreastplate'),('legs','护腿',2,'LeatherLegguard_left'),('boots','靴子',3,'LeatherShoes_left'),('gloves','护手',8,'LeatherHandguard_left')]
for t,b in enumerate(BIO,1):
    prefix=PREFIX[t-1]; station=['workbench','workbench','loom','forge','master_forge'][t-1]
    for mode in ['warden','scholar']:
        SETS.append(dict(id=b+'_'+mode,tier=t,name=prefix+('守御套装' if mode=='warden' else '灵术套装'),bonuses=[(2,{(1 if mode=='warden' else 2):10*t}),(4,{(5 if mode=='warden' else 6):100*t if mode=='warden' else 10*t})]))
    for suffix,label,slot,texture in ARMOR:
        slots=[8,9] if suffix=='gloves' else [slot]; stats={1:8*t,3:5*t}
        if suffix=='chest': stats[5]=100*t
        if suffix=='boots': stats[4]=3*t
        key=b+'_'+suffix
        item(key,prefix+label,t,'防具',existing_icon=f'res/equip/{texture}.png',slots=slots,stats=stats,set=b+'_warden')
        recipe(key,{MAIN[t-1]:3 if suffix=='chest' else 2,SECOND[t-1]:1,'rope':1},station)
        if suffix in ['helmet','chest','boots','legs','gloves']:
            key=b+'_scholar_'+suffix; stats={2:9*t,3:8*t,1:3*t}
            if suffix=='chest': stats[6]=8*t
            item(key,prefix+'灵术'+label,t,'防具',existing_icon=f'res/equip/{texture}.png',slots=slots,stats=stats,set=b+'_scholar')
            recipe(key,{SECOND[t-1]:2,MAIN[t-1]:1,'wood_herb':2},station)
    for suffix,label,slots,texture,stats in [('pendant','吊坠',[11],'IronNecklace',{2:12*t,6:6*t}),('ring','戒指',[12,13],'IronRing',{0:10*t,2:6*t}),('belt','腰带',[14],'LeatherBelt',{5:100*t,1:5*t})]:
        key=b+'_'+suffix; item(key,prefix+label,t,'饰品',existing_icon=f'res/equip/{texture}.png',slots=slots,stats=stats)
        recipe(key,{SECOND[t-1]:2,MAIN[t-1]:1,'rope':1},station)
    for suffix,label,texture,stats in [('blade','战刃','StoneSword',{0:35*t,7:3*t}),('staff','灵杖','Truncheon',{2:35*t,6:5*t})]:
        key=b+'_'+suffix; item(key,prefix+label,t,'武器',existing_icon=f'res/tool/{texture}.png',slots=[4],stats=stats)
        recipe(key,{MAIN[t-1]:3,SECOND[t-1]:2,'branch':2},station)
    key=b+'_relic_weapon'; item(key,prefix+'遗珍之刃',t,'武器',existing_icon='res/tool/GoldenSword.png',slots=[4],stats={0:48*t,2:15*t,7:5*t},rare=True)
    recipe(key,{b+'_essence':2,MAIN[t-1]:4,SECOND[t-1]:3},station)
    for suffix,label,slot,tag,texture in [('axe','斧',5,'wood','StoneAx'),('pickaxe','镐',6,'stone','StonePickaxe'),('rod','鱼竿',7,'fishing','FishingRod')]:
        key=b+'_'+suffix; item(key,prefix+label,t,'工具',existing_icon=f'res/tool/{texture}.png',slots=[slot],stats={},target=tag,reduction=4+4*t,yield_bonus=(t-1)//2)
        recipe(key,{MAIN[t-1]:2,SECOND[t-1]:1,'rope':1},station)

FOODS=[
 ('berry_ration','浆果干粮',1,{'berry':3,'wood_seed':1},'',100,0,25),
 ('herb_bandage','草药绷带',1,{'wood_herb':2,'wood_fiber':1},'',220,0,0),
 ('mushroom_soup','青菇汤',1,{'wood_mushroom':2,'wood_honey':1},'workbench',150,20,30),
 ('honey_tea','蜂蜜草茶',1,{'wood_honey':1,'wood_herb':2},'',0,35,10),
 ('earth_ration','岩盐干粮',2,{'earth_salt':1,'wood_seed':3,'berry':2},'kiln',220,0,40),
 ('earth_tonic','岩骨药膏',2,{'earth_bone':1,'wood_herb':3,'wood_resin':1},'alchemy',400,0,0),
 ('earth_elixir','石英清露',2,{'earth_quartz':1,'wood_honey':1,'wood_herb':2},'alchemy',0,55,0),
 ('earth_stew','矿工炖汤',2,{'wood_mushroom':3,'earth_salt':1,'wood_herb':1},'kiln',300,25,35),
 ('water_meal','银鳞鱼宴',3,{'water_silverfish':2,'water_kelp':2,'earth_salt':1},'loom',450,25,50),
 ('water_potion','寒玉药剂',3,{'water_icejade':1,'wood_herb':3,'water_glue':1},'alchemy',650,0,0),
 ('water_tonic','珠光清露',3,{'water_pearl':1,'water_kelp':2,'wood_honey':1},'alchemy',100,75,0),
 ('water_wrap','鲛绡绷带',3,{'water_cloth':1,'wood_herb':2},'alchemy',550,0,0),
 ('fire_meal','焰花烤鱼',4,{'water_silverfish':2,'fire_flower':2,'earth_salt':1},'forge',650,35,60),
 ('fire_potion','赤焰愈伤膏',4,{'fire_ash':2,'wood_herb':3,'water_glue':1},'alchemy',900,0,0),
 ('fire_tonic','炽晶灵液',4,{'fire_crystal':1,'fire_flower':2,'water_pearl':1},'alchemy',200,100,0),
 ('fire_broth','暖玉浓汤',4,{'fire_flower':2,'water_kelp':2,'wood_mushroom':2},'forge',500,50,55),
 ('gold_meal','天工行军粮',5,{'gold_sand':1,'wood_honey':2,'earth_ration':2},'master_forge',850,50,80),
 ('gold_potion','聚能复苏剂',5,{'gold_crystal':1,'fire_potion':1,'water_pearl':2},'alchemy',1300,60,0),
 ('gold_tonic','精金凝神露',5,{'gold_silver':1,'water_tonic':1,'wood_herb':3},'alchemy',350,130,0),
 ('gold_stew','五域珍馐',5,{'water_meal':1,'fire_flower':2,'wood_honey':2,'earth_salt':1},'master_forge',1000,80,100),
]
for key,name,t,inputs,station,h,e,f in FOODS:
    item(key,name,t,'补给','potion' if f==0 else 'food',heal=h,energy=e,satiety=f); recipe(key,inputs,station,cost=4)
item('leaf_bandage','树叶绷带',1,'补给','herb',heal=100,energy=0,satiety=0)
recipe('leaf_bandage',{'leaf':3,'wood_fiber':1},cost=2)
item('grilled_fish','盐烤鲜鱼',2,'补给','food',heal=280,energy=15,satiety=40)
recipe('grilled_fish',{'fish':2,'earth_salt':1},'kiln',cost=4)
for t,b in enumerate(BIO,1):
    item(b+'_satchel',PREFIX[t-1]+'行囊',t,'补给','fiber',heal=0,energy=0,satiety=0,capacity=[32,40,48,56,64][t-1])
    recipe(b+'_satchel',{MAIN[t-1]:4,SECOND[t-1]:2,'rope':3},['workbench','workbench','loom','forge','master_forge'][t-1],cost=8)
item('five_seal','五行归途印',5,'探索目标','relic',description='集齐五域遗珍制成。持有此印，在归途祭坛按 F 完成本局。')
recipe('five_seal',{b+'_essence':1 for b in BIO},'master_forge',cost=20)

# 沿用旧物品资源身份，确保旧存档、商店与新配方使用同一个物品。
for p in sorted((ROOT/'items/equip').glob('*.tres'))+sorted((ROOT/'items/tool').glob('*.tres')):
    text=p.read_text(encoding='utf-8'); key=re.search(r'CardId = &"([^"]+)"',text).group(1)
    name_match=re.search(r'CardName = "([^"]+)"',text)
    name=name_match.group(1) if name_match else {'IronSword':'铁剑'}.get(p.stem,p.stem)
    tex_match=re.search(r'path="res://([^"]+\.png)"',text)
    tex=tex_match.group(1) if tex_match else 'res/tool/'+p.stem+'.png'
    t=5 if 'Golden' in key or 'Gloden' in key else 3 if 'Iron' in key else 1
    slots=list(map(int,re.search(r'ValidSlots = Array\[int\]\(\[([^]]*)',text).group(1).split(','))); slot=slots[0]
    kind='工具' if slot in [5,6,7] else '武器' if slot==4 else '饰品' if slot>=11 else '防具'
    stats={} if kind=='工具' else {0:30*t} if kind=='武器' else {1:6*t,3:4*t}
    if slot==1: stats[5]=90*t
    if slot==11: stats={2:10*t,6:5*t}
    if slot in [12,13]: stats={0:9*t,2:5*t}
    if slot==14: stats={5:80*t,1:4*t}
    if key=="Ax": slots=[5]
    extra=dict(slots=slots,stats=stats)
    if 'Leather' in key: extra['legacy_leather']=True
    if kind=='工具': extra.update(target={5:'wood',6:'stone',7:'fishing'}[slot],reduction={'Ax':17,'Pickaxe':10}.get(key,4+4*t),yield_bonus=(t-1)//2)
    item(key,name,t,kind,path=p.relative_to(ROOT).as_posix(),existing_icon=tex,**extra)
    recipe(key,dict({MAIN[t-1]:2,SECOND[t-1]:1,'rope':1},**({'leather':2} if 'Leather' in key else {})),['workbench','workbench','loom','forge','master_forge'][t-1])

# 远征建筑排在原有配方之后，旧配方的编号与排序保持稳定。图标使用独立手绘源。
# 每项依次记录标识、显示名、生态、材料、设施、交互类型、策略参数与卡面说明。
FIELD_BUILDINGS = [
    ('logging_saw', '伐木机', 1, {'branch': 4, 'stone': 3, 'rope': 2}, 'workbench',
     'production', {'source': 'wood', 'amount': 2},
     '锁定本房木材。每探索 3 间新房送 2 件入包，靠近按 F 可换产物。'),
    ('ore_drill', '采矿机', 2, {'earth_ingot': 2, 'earth_brick': 2, 'branch': 2}, 'kiln',
     'production', {'source': 'stone', 'amount': 2},
     '锁定本房矿物。每探索 3 间新房送 2 件入包，靠近按 F 可换矿种。'),
    ('rope_spinner', '纺绳机', 1, {'branch': 4, 'stone': 2, 'wood_fiber': 4}, 'workbench',
     'production', {'product': 'rope', 'amount': 1},
     '放置后每探索 3 间新房，自动送 1 条麻绳入包。'),
    ('herb_garden', '药草园', 1, {'branch': 4, 'leaf': 3, 'wood_herb': 2}, 'workbench',
     'production', {'product': 'wood_herb', 'amount': 2},
     '放置后每探索 3 间新房，自动送 2 株灵草入包。'),
    ('fish_trap', '捕鱼器', 1, {'branch': 4, 'wood_bamboo': 2, 'rope': 2}, 'workbench',
     'production', {'product': 'fish', 'amount': 2},
     '放置后每探索 3 间新房，自动送 2 条鱼入包。'),
    ('challenge_drum', '试锋鼓', 1, {'branch': 4, 'stone': 3, 'rope': 2}, '',
     'challenge', {}, '靠近按 F 挑战本境精英。胜利额外掉落 1 枚对应属性卡胚，每面鼓限 1 战。'),
    ('watchtower', '瞭望塔', 1, {'branch': 6, 'stone': 4, 'rope': 1}, '',
     'lookout', {}, '放置即揭示前方 3 间主路及相连支路的地点和物资。靠近按 F 查阅舆图。'),
]

for key, name, t, inputs, station, action, settings, desc in FIELD_BUILDINGS:
    item(key, name, t, '建筑', existing_icon=f'res/content/icons/{key}.svg',
         action=action, field=settings, description=desc)
    recipe(key, inputs, station, cost=8)


def write_items():
    for key,d in ITEMS.items():
        if key=='campfire': continue
        kind=d['kind']; script={'防具':'equipment/equipment_data','饰品':'equipment/equipment_data','武器':'equipment/equipment_data','工具':'tool/tool_data','补给':'consumable_data'}.get(kind,'item_data')
        script='resources/buildings/building_data.gd' if kind=='建筑' else 'resources/item/'+script+'.gd'
        old=(ROOT/d['path']).read_text(encoding='utf-8') if (ROOT/d['path']).exists() else ''
        if d['path'].startswith('items/'):
            original=subprocess.run(['git','show','HEAD:'+d['path']],cwd=ROOT,capture_output=True)
            if original.returncode==0: old=original.stdout.decode('utf-8')
        uid=re.search(r'uid="([^"]+)"',old); uidstr=' uid='+q(uid.group(1)) if uid else ''
        text='[gd_resource type="Resource" format=3'+uidstr+']\n\n'+ext('Script',script,'script')+ext('Texture2D',d['icon'],'icon'); subs=''; fields=[]
        if 'slots' in d: fields.append('ValidSlots = Array[int]('+q(d['slots'])+')')
        if 'set' in d: fields.append('SetType = PackedStringArray('+q(d['set'])+')')
        if d.get('stats'):
            text+=ext('Script','resources/item/equipment/equipment_attribute_bonus.gd','bonus'); refs=[]
            for n,(a,v) in enumerate(d['stats'].items()):
                lo=math.floor(v*.85) if d.get('rare') else v; refs.append(sub('bonus'+str(n)))
                subs+=f'\n[sub_resource type="Resource" id="bonus{n}"]\nscript = {ref("bonus")}\nAttribute = {a}\nMinValue = {lo}\nMaxValue = {v}\n'
            fields.append('AttributeBonuses = '+arr(refs,'ExtResource("bonus")'))
        if kind=='工具': fields+=['TargetGatheringTag = &'+q(d['target']),f'GatheringTimeReduction = {d["reduction"]}',f'YieldGrowth = {d["yield_bonus"]}']
        if kind=='补给': fields += [f'HealAmount = {d["heal"]}',f'EnergyAmount = {d["energy"]}',f'SatietyAmount = {d["satiety"]}','UseTimeCost = 2',f'InventoryCapacity = {d.get("capacity",0)}']
        if kind=='建筑':
            action=d['action']; inter='crafting_station_interaction' if action=='station' else 'rest_building_interaction' if action=='rest' else 'expedition_interaction'
            if 'field' in d:
                inter = action + '_interaction'
            text+=ext('Script','resources/buildings/'+inter+'.gd','interaction')
            subs+='\n[sub_resource type="Resource" id="interaction"]\nscript = '+ref('interaction')+'\n'
            if action=='station': subs+='StationId = &'+q(key)+'\nStationName = '+q(d['name'])+'\n'
            elif action=='rest': subs+='ActionPointCost = 40\nHealAmount = 400\nActionLabel = "休息"\n'
            elif action=='production':
                # 固定产物绑定真实物品，林场和矿机按放置房间的资源点选择。
                params = d['field']
                if 'product' in params:
                    text += ext('Resource', ITEMS[params['product']]['path'], 'product')
                    subs += 'product = ' + ref('product') + '\n'
                else:
                    subs += 'source_tag = &' + q(params['source']) + '\n'
                subs += f'batch_size = {params["amount"]}\nrooms_per_batch = 3\n'
            elif action=='lookout': subs+='forward_rooms = 3\n'
            elif action=='challenge':
                # 卡胚按实际战斗五行编号从 1 开始排列，金境目录名与金卡胚的名称不同。
                for element in ['wood', 'metal', 'water', 'earth', 'fire']:
                    text += ext('Resource', f'items/imprint/{element}_embryo.tres', element)
                subs += 'rewards = ' + arr([ref(e) for e in ['wood','metal','water','earth','fire']]) + '\n'
            else: subs+='Mode = '+str(0 if action=='vault' else 1)+'\n'
            fields+=['Interaction = '+sub('interaction'),'Footprint = Vector2(64, 64)','InteractionRadius = 180.0']
            text+=ext('Script','resources/loot/loot_drop.gd','drop')+ext('Script','resources/loot/loot_table.gd','loot')+ext('Resource',ITEMS['branch']['path'],'salvage')
            subs+='\n[sub_resource type="Resource" id="salvage_drop"]\nscript = '+ref('drop')+'\nItem = '+ref('salvage')+'\n\n[sub_resource type="Resource" id="salvage_table"]\nscript = '+ref('loot')+'\nDrops = '+arr([sub('salvage_drop')],'ExtResource("drop")')+'\n'
            fields+=['DestructionLoot = '+sub('salvage_table')]
        stats='；'.join(f'{ATTR[a]} +{v}' if not d.get('rare') else f'{ATTR[a]} +{math.floor(v*.85)}～{v}' for a,v in d.get('stats',{}).items()); desc=d.get('description','')
        if kind=='材料': desc=f'{LABEL[d["tier"]-1]}生态材料，可用于加工、补给或装备制作。'
        if stats: desc+=('\n' if desc else '')+stats
        if d.get('set'): desc+='\n'+next(x['name'] for x in SETS if x['id']==d['set'])+'：2/4 件激活效果，可混搭。'
        if kind=='工具': desc=f'对应{dict(wood="木材",stone="矿石",fishing="钓鱼")[d["target"]]}采集：减少 {d["reduction"]} 行动值，每条成功掉落额外 +{d["yield_bonus"]}。'
        if kind=='补给': desc='使用：'+'，'.join(n+f' +{v}' for n,v in [('生命',d['heal']),('能量',d['energy']),('饱食',d['satiety'])] if v)+'。消耗 2 行动值，相关状态全满时不消耗。'
        if d.get('capacity'): desc=f'使用后将本局背包容量提升至 {d["capacity"]} 格，已达目标不消耗。消耗 2 行动值。'
        d['description']=desc; price=d.get('sell',max(2,d['tier']*4))
        if kind in ['武器','防具','饰品','工具']: price=40*d['tier']
        old_tags=re.findall(r'&"([^"]+)"',re.search(r'^ItemTags = (.*)$',old,re.M).group(1)) if re.search(r'^ItemTags =',old,re.M) else []
        buy_match=re.search(r'^BuyPrice = (\d+)',old,re.M); sell_match=re.search(r'^SellPrice = (\d+)',old,re.M)
        buy=int(buy_match.group(1)) if buy_match and not d['path'].startswith('resources/content/') else price*2
        sell=int(sell_match.group(1)) if sell_match and not d['path'].startswith('resources/content/') else price
        fields+=['MaxStackSize = '+str(1 if 'slots' in d else 20 if kind=='补给' else 64),'ItemTags = '+tags(list(dict.fromkeys(old_tags+[BIO[d['tier']-1],'content_item']))),f'BuyPrice = {buy}',f'SellPrice = {sell}','CardId = &'+q(key),'CardName = '+q(d['name']),'CardIcon = '+ref('icon'),'Description = '+q(desc)]
        put(d['path'],text+subs+'\n[resource]\nscript = '+ref('script')+'\n'+'\n'.join(fields)+'\n')

def write_recipes():
    for d in RECIPES:
        if 'path' in d: continue
        key=d['id']; d['path']=f'resources/content/recipes/{key}.tres'
        text='[gd_resource type="Resource" format=3]\n\n'+ext('Script','resources/recipe/crafting_recipe.gd','recipe')+ext('Script','resources/recipe/crafting_ingredient.gd','ingredient')+ext('Resource',ITEMS[key]['path'],'output'); subs=''; inputs=[]
        for n,(k,count) in enumerate(d['inputs'].items()):
            text+=ext('Resource',ITEMS[k]['path'],'in'+str(n)); inputs.append(sub('in'+str(n)))
            subs+=f'\n[sub_resource type="Resource" id="in{n}"]\nscript = {ref("ingredient")}\nRequiredItem = {ref("in"+str(n))}\nAmount = {count}\n'
        put(d['path'],text+subs+'\n[resource]\nscript = '+ref('recipe')+'\nRecipeName = '+q(ITEMS[key]['name'])+'\nInputs = '+arr(inputs)+'\nOutputItem = '+ref('output')+f'\nOutputAmount = {d["amount"]}\nRequiredStation = &'+q(d['station'])+'\nCategory = '+q(d['category'])+f'\nActionCost = {d["cost"]}\n')
    text='[gd_resource type="Resource" format=3]\n\n'+ext('Script','resources/recipe/recipe_book_data.gd','book')
    for i,d in enumerate(RECIPES): text+=ext('Resource',d['path'],str(i))
    put('resources/content/recipe_book.tres',text+'\n[resource]\nscript = '+ref('book')+'\nRecipes = '+arr([ref(str(i)) for i in range(len(RECIPES))])+'\n')

def write_sets():
    for d in SETS:
        text='[gd_resource type="Resource" format=3]\n\n'+ext('Script','resources/item/equipment/equipment_set_data.gd','set')+ext('Script','resources/item/equipment/set_bonus_tier.gd','tier')+ext('Script','resources/item/equipment/equipment_set_attribute_bonus.gd','bonus'); subs=''; tiers=[]
        for n,(count,stats) in enumerate(d['bonuses']):
            refs=[]
            for a,v in stats.items():
                bn=f'b{n}_{a}'; refs.append(sub(bn)); subs+=f'\n[sub_resource type="Resource" id="{bn}"]\nscript = {ref("bonus")}\nAttribute = {a}\nValue = {float(v)}\n'
            tn='tier'+str(n); tiers.append(sub(tn)); subs+=f'\n[sub_resource type="Resource" id="{tn}"]\nscript = {ref("tier")}\nRequiredPieces = {count}\nAttributeBonuses = '+arr(refs,'ExtResource("bonus")')+'\n'
        put('resources/content/sets/'+d['id']+'.tres',text+subs+'\n[resource]\nscript = '+ref('set')+'\nSetType = '+q(d['id'])+'\nTiers = '+arr(tiers,'ExtResource("tier")')+'\n')

def check_dependencies():
    for d in RECIPES:
        t=ITEMS[d['output']]['tier']
        for k in d['inputs']: assert ITEMS[k]['tier']<=t,(d['id'],k)
        if d['station']: assert ITEMS[d['station']]['tier']<=t,(d['id'],'station')
    known={k for k in ITEMS if not any(x['output']==k for x in RECIPES)}
    for _ in RECIPES:
        old=len(known)
        for d in RECIPES:
            if all(k in known for k in d['inputs']) and (not d['station'] or d['station'] in known): known.add(d['output'])
        if len(known)==old: break
    assert all(d['output'] in known for d in RECIPES),'发现不可达配方或设施循环'

if __name__=='__main__':
    check_dependencies(); write_items(); write_recipes(); write_sets()
    put('resources/content/content_manifest.json',json.dumps(dict(items=ITEMS,recipes=RECIPES,maps=MAPS,sets=SETS,monsters=MONSTERS,stations=STATIONS),ensure_ascii=False,indent=2))
    print(f'物品 {len(ITEMS)}，配方 {len(RECIPES)}，套装 {len(SETS)}，依赖检查通过')
