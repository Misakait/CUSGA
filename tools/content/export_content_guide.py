"""从已接入的内容清单与实际资源导出玩家文档，不手工维护第二份数值。"""
from pathlib import Path
import json, re, html, colorsys

ROOT=Path(__file__).resolve().parents[2]
M=json.loads((ROOT/'resources/content/content_manifest.json').read_text(encoding='utf-8'))
I=M['items']; R=M['recipes']; MAPS=M['maps']; SETS=M['sets']; MON=M['monsters']
BIOMES=['wood','earth','water','fire','gold']; NAMES=['木','土','水','火','金']
ATTR=['物攻','物防','法强','法抗','速度','生命上限','能量上限','固定物穿','物穿率','固定法穿','法穿率','暴击率','暴击倍率','闪避率','吸血率']
STATIONS=M['stations']
SLOTS={0:'头盔',1:'胸甲',2:'护腿',3:'靴子',4:'武器',5:'斧',6:'镐',7:'鱼竿',8:'左护手',9:'右护手',10:'火把',11:'吊坠',12:'戒指一',13:'戒指二',14:'腰带',15:'魔法物品'}

def read(path): return (ROOT/path).read_text(encoding='utf-8')
def write(path,text): (ROOT/path).write_text(text.rstrip()+'\n',encoding='utf-8',newline='\n')
def name(key): return I[key]['name']

def production_sources():
    """按现场采集标签和固定产物归纳自动来源，避免列出不能生产的附加掉落。"""
    # 固定产品直接由建筑声明，现场取材的设备再从各地点的采集策略推导。
    result = {}
    # 标签与正式生产策略共用，给未接入的采集类型保留空白。
    by_tag = {}
    for item in I.values():
        if item.get('action') != 'production':
            continue
        # 每种生产设备只使用一种选料方式。
        settings = item['field']
        if 'product' in settings:
            result[settings['product']] = item['name']
        elif 'source' in settings:
            by_tag[settings['source']] = item['name']
    for room in MAPS:
        # 物资排列与地形子资源的编号一致，同种物品在多张地图上只登记一次。
        tags = re.findall(r'GatheringTag = &"([^"]+)"', read(room['profile']))
        for key, tag in zip(room['resources'], tags, strict=True):
            if tag in by_tag:
                result[key] = by_tag[tag]
    return result

# 在导出物品表之前只扫描一次实际地形配置。
PRODUCERS = production_sources()

def source(key):
    sources=[]
    if any(r['output']==key for r in R): sources.append('合成')
    if key in PRODUCERS: sources.append(PRODUCERS[key]+'自动送达')
    maps=[Path(x['scene']).stem for x in MAPS if key in x['resources']]
    if maps: sources.append('地图采集：'+'、'.join(maps))
    if key=='leather': sources.append('生态怪物掉落')
    if key.endswith('_essence') or key.endswith('_relic_weapon'): sources.append('对应生态怪物掉落')
    return '；'.join(sources)

def uses(key):
    values=[name(r['output']) for r in R if key in r['inputs']]
    if values: return '、'.join(dict.fromkeys(values))
    if I[key].get('action') == 'production': return '放置后自动生产'
    if I[key].get('action') == 'lookout': return '放置后按 T 查阅，塔下按 F 聚焦前方'
    return {'防具':'穿戴提升属性','饰品':'穿戴提升属性','武器':'穿戴提升输出','工具':'穿戴提升对应采集效率','补给':'背包左键菜单使用','建筑':'放置后靠近按 F 使用','探索目标':'归藏寄存或归途通关'}.get(I[key]['kind'],'')

def effects(d):
    parts=[]
    if d.get('stats'):
        for key,value in d['stats'].items():
            a=ATTR[int(key)]; parts.append(a+' +'+(f'{int(value*.85)}～{value}' if d.get('rare') else str(value)))
    if d.get('set'): parts.append(next(s['name'] for s in SETS if s['id']==d['set']))
    if d.get('target'): parts.append({'wood':'木材','stone':'矿石','fishing':'钓鱼'}[d['target']]+f'：减耗{d["reduction"]}，额外产量{d["yield_bonus"]}')
    if d.get('capacity'): parts.append(f'背包提升至{d["capacity"]}格，本局生效，不能重复叠加')
    for field,label in [('heal','生命'),('energy','能量'),('satiety','饱食')]:
        if d.get(field): parts.append(f'{label}+{d[field]}')
    if d['kind']=='补给': parts.append('使用耗时2行动值；相关状态全满或容量已达标时不消耗')
    if d['kind']=='建筑': parts.append(d.get('description','篝火：50行动值恢复最多200生命'))
    if d['id']=='five_seal': parts.append('归途祭坛通关消耗1个')
    return '；'.join(parts) or '加工与制作原料'

def field(path,key,default='0'):
    match=re.search(r'^'+key+r' = ([^\n]+)',read(path),re.M)
    return match.group(1) if match else default

def table(headers,rows):
    def cell(v): return str(v).replace('|','／').replace('\n','<br>')
    return '| '+' | '.join(headers)+' |\n| '+' | '.join('---' for _ in headers)+' |\n'+''.join('| '+' | '.join(cell(v) for v in row)+' |\n' for row in rows)+'\n'

# 单列玩家五境牌，避免把怪物用牌或旧测试牌算进可获得数量。
player_skill_count = len(list((ROOT/'resources/skill_cards/biomes').glob('*/*/wx_*.tres')))
# 新怪原生资源独立维护，不把表内的两只调试怪或旧清单重复算入。
bestiary_count = len(list((ROOT/'resources/monster/biomes').glob('*/*/yao_*.tres')))
intro=f'''# 游戏内容清单

本文列出 {len(I)} 项物品配置、{len(R)} 个生产配方、{len(SETS)} 套套装、{len(MAPS)} 张地图、{len(MON) + bestiary_count} 种生态怪物资源和 {player_skill_count} 张五境玩家技能卡。查战斗数值可按地图筛选[五境怪物图鉴](五境怪物图鉴.html)与[五境技能卡图鉴](五境技能卡图鉴.html)。

本清单由 `resources/content/content_manifest.json` 与实际资源生成；规则和数值的权威汇总仍是《游戏机制与玩法内容》。遗珍、设施、装备、补给都使用实际库存和既有结算流程。

## 开始游玩

1. 新开一局，从木境五系各一张的候选里选两张，默认直接出战。每到一境可打开背包刻印，任选一系免费三选一。刻印获得的牌需从背包装入卡组。
2. 在木生态收集树枝、小石块、粗麻；按 Tab 搜索“工作台”，使用树枝6、小石块4、粗麻3制作。
3. 打开背包，左键工作台选择“放置”；靠近按 F 打开制作。附近有墙体、其它实体阻挡时换到可达的一侧。
4. 寻找树脂和古树皮，加工韧木板与树皮纤维，制作青藤武器、工具、防具及32格行囊。行囊也要从背包菜单“使用补给”才生效。
5. 按木→土→水→火→金推进；陶窑、炼药台、织造台、锻造炉、精工台依次扩展制作能力。所有基本配方只使用当前及以前阶段材料。
6. 五行遗珍可掉落，也可稳定合成。归藏匣按 F 会将能完整容纳的遗珍整组移入本局收获，寄存后本局不可撤回，结束本局后进入仓库。
7. 想完成本局，在精工台将五种遗珍各1个制作成“五行归途印”，制作并放置归途祭坛，持印靠近按 F 通关。需要通关的遗珍先留在背包，避免提前寄存。

按 T 打开“五境舆图”。在 200% 及以上倍率，鼠标停在岛内的采集点图标上可看名称、剩余次数或距离恢复还差多少行动值。右页显示这个地点当前可用的采集点数，同类采集点会合并计数。点页首的木、土、水、火、金，可定位到该生态离你最近的已探索房间。

## 共通规则

- 资源点保证种类首先生成，再按地图物资池补充。每点可采3次，每次基础产出2～4个，概率100%；耗尽后按行动时间恢复，现实站着等待不会再生。
- 木、土、水、火、金资源刷新分别为120、140、160、180、200行动值。木材、矿石、钓鱼基础耗时分别按阶段为20、24、28、32、36行动值；草药类为14、16、18、20、22行动值。工具减耗后最低4行动值。长按实际秒数＝实际行动值÷10。
- 工具减耗只取指定槽位且标签相同的工具。新工具减耗8、12、16、20、24行动值，额外产量0、0、1、1、2；旧普通斧头保留17、普通镐保留10。
- 装备每件独占1格。普通装备为固定属性，遗珍之刃的每项属性在列出的85%～100%整数区间首次独立生成，穿脱不重随机。
- 守御、灵术每生态各一套，2件和4件效果累加；同一件装备只计一次套装件数。
- 消耗品从点击的来源槽位扣1件；恢复受当前上限限制。死亡、失效来源、相关状态全满时不扣物品或时间。背包扩容为目标容量32、40、48、56、64格，本局结束后新局恢复基础容量。
- 设施配方必须在当前房间对应设施180像素范围内，且没有实体遮挡；普通篝火范围仍为120像素。材料不足、设施不满足、产物放不下均不制作、不扣费。每次制作耗时按下表，乘以执行次数。
- 17 种建筑都要先在背包选择放置。原有工位、营帐、归藏匣与祭坛仍须到场。新增 7 种建筑每张制作消耗 8 行动值，可叠 64 张。每次落地扣 1 张，占地 64×64，放置半径 220 像素，交互半径 180 像素。放置、交互和自动生产额外消耗均为 0。长按左键 1 秒拆除，必掉 1 个树枝。
- 生产建筑从放置后开始计数。每首次进入 3 间新房送 1 批到背包，主路和支路均计入，跨境有效。折返、预加载、瞭望、过夜和战斗回场均不计数。放不下一整批时只保留 1 批，腾出空间后自动补发，发货后重新计数。拆除会丢弃该机进度和待发货物。
- 伐木机与采矿机分别从本房木材、矿脉的主产物中选 1 种，每批 2 件。默认取最近资源点，有多个选项时靠近按 F 轮换，保留进度，待发时锁定。纺绳机每批 1 条麻绳，药草园每批 2 株灵草，捕鱼器每批 2 条鱼。单一产物的设备按 F 暂停或恢复。生产不消耗采集次数，不触发遭遇或工具加成。
- 试锋鼓放下时从本境 5 名精英中等概率锁定 1 名，每名 20%。靠近可看对手和奖品，按 F 挑战，每鼓限 1 战。胜利在正常 4 份掉落之外必掉 1 个敌方战斗属性对应的卡胚。挑战未获准不扣次数，战败没有奖励。
- 瞭望塔放置时揭示前方 3 列主路和直连支路。前方无新情报时不扣牌。塔下按 F 聚焦前方，按 T 随时查图。塔标只预报必有物资种类，不增加探索数或生产进度。实地到达才显示采集点坐标、数量和恢复情况。
- 背包选中一格后可放下整组。物品留在本局当前房间，离开该物品 60 像素的拾取范围再靠近才捡回。装备保留原来的词条。满包时按扣料后的格子算能做几批，做一批放不下时可以直接改做能腾出整格的批数。
- 五座沿途集市只用普通原料交换，每次同种本境原料 3 份换已到达区域的另一种原料 1 份。每座每局 3 次，回访不刷新。交易不消耗金币和行动值，空间不足不扣材料或次数。
- 每次采集按所在生态最多独立尝试 3 条规则，命中即停。每条白天 4%、夜间 12%，无修正时总概率为 1−0.96³≈11.5264% 和 1−0.88³≈31.8528%。命中单怪组后，15% 从本境原有怪物中等概率抽取 1 只（依次 8、11、10、4、18 只），85% 在本境 30 种新怪中按权重抽取。新怪里本地属性占一半，其余每系占 12.5%。新怪的普通、精英、首领白天占 82%、14%、4%，夜间占 76%、18%、6%。当前正式地图没有绑定通道驻守池。
- 胜利时每只普通怪（含原有怪物）、精英、首领分别给 20、40、60 经验。1 级起步，升级需要 100 + 50 ×（当前等级 − 1）经验，每级给 3 点属性，在背包分配。50 级封顶，新局重置。
- 成功归途另得 200 金币，死亡和主动结束为 0。只有放下归藏匣并寄存过的遗珍能带回。仓库放不下的按件保留，进仓或腾出空间后自动补领。
- 原有生态怪物和新增普通怪抽 3 次，新增精英抽 4 次，新增首领抽 5 次。每次放回抽取。按原料、遗珍、属性卡胚、通用卡胚、遗珍武器、皮革排序，三档百分比分别为 40/15/30/5/2/8、32/19/31/8/3/7、22/24/30/12/5/7。每场至少 1 件遗珍武器的概率依次约为 5.88%、11.47%、22.62%。
- 局外商店只出售12种木阶段开局用品；高级装备保留卖价，但不直接上架。已寄存遗珍可以出售换金币用于下次出发、仓库和带入容量升级。
- 正式内容关闭死亡测试赠小麦；普通背包物品仍不会自动带出。归藏只有五种遗珍获得正式资格，容量默认5格，满格不扣货。持久化开关由轮回配置控制，正式配置已开启；在既有正式结算中保存，不恢复旧局。新物品目录已加入全局编号索引，保证重启读回遗珍与装备。

## 阶段目标

| 阶段 | 主要成长 | 制作设施与目标 |
| --- | --- | --- |
| 木 | 基础补给、青藤守御／灵术装备、工具和32格行囊 | 工作台、药草营帐、伐木机、纺绳机、药草园、捕鱼器、试锋鼓、瞭望塔、青木遗珍 |
| 土 | 岩骨装备、冶炼与药剂、40格行囊 | 陶窑、采矿机、炼药台、归藏匣、地脉遗珍 |
| 水 | 鲛绡织造、寒玉法术材料、48格行囊 | 织造台、沧澜装备、沧海遗珍 |
| 火 | 淬火钢、火琉璃、耐热甲衬、56格行囊 | 锻造炉、赤曜装备、赤焰遗珍 |
| 金 | 合金、灵磁金丝、聚能晶核、64格行囊 | 精工台、天工装备、归途祭坛与通关 |

'''

sections=[]
sections.append('## 套装与属性\n\n所有普通装备属性为加法，率类属性使用小数；本轮套装不配置率类属性。最高阶4件可以由任意四个不同合法部位满足。\n\n'+table(['套装','2件额外效果','4件额外效果','资源'],[(s['name'],'；'.join(ATTR[int(a)]+' +'+str(v) for a,v in s['bonuses'][0][1].items()),'；'.join(ATTR[int(a)]+' +'+str(v) for a,v in s['bonuses'][1][1].items()),'resources/content/sets/'+s['id']+'.tres') for s in SETS]))
item_rows=[]
for d in sorted(I.values(),key=lambda d:(d['tier'],d['kind'],d['id'])):
    item_rows.append((NAMES[d['tier']-1],d['kind'],d['name'],source(d['id']),uses(d['id']),effects(d),'／'.join(SLOTS[int(s)] for s in d.get('slots',[])) or '—',field(d['path'],'BuyPrice')+'/'+field(d['path'],'SellPrice'),d['path']))
sections.append('## 已接入物品\n\n买入／卖出单位为金币／件；有买价不代表上架。来源中的地图名对应下面的地图清单。\n\n'+table(['生态','类别','物品','来源','用途','效果','槽位','买价／卖价','资源路径'],item_rows))
recipe_rows=[]
for d in R:
    recipe_rows.append((NAMES[I[d['output']]['tier']-1],name(d['output']),' + '.join(name(k)+'×'+str(v) for k,v in d['inputs'].items()),d['amount'],STATIONS[d['station']],d['cost'],d['path']))
sections.append('## 实际合成链\n\n材料数量和产量的单位为个，耗时的单位为每次配方执行的行动值。合成界面数量表示执行次数，材料、产量和时间同时乘以次数。\n\n'+table(['生态','产物','单次材料','单次产量','设施','行动值','配方路径'],recipe_rows))
appearance_rows={}
for map_info in MAPS:
    text=read(map_info['profile'])
    for n,key in enumerate(map_info['resources']):
        if key in appearance_rows: continue
        block=re.search(r'\[sub_resource type="Resource" id="terrain'+str(n)+r'"\]\n(.*?)(?=\n\[)',text,re.S).group(1)
        rgb=[float(v) for v in re.search(r'WorldTint = Color\(([^)]+)\)',block).group(1).split(',')[:3]]
        hue,saturation,value=colorsys.rgb_to_hsv(*rgb)
        display_rgb=colorsys.hsv_to_rgb(hue,max(saturation,0.68),max(value,0.92))
        color='#'+''.join(f'{round(v*255):02x}' for v in display_rgb)
        scale=float(re.search(r'WorldVisualScale = ([^\n]+)',block).group(1))
        appearance_rows[key]=(name(key),color,scale,f'{49.6*scale:.2f}×{68*scale:.2f}',map_info['profile']+' / terrain'+str(n))
sections.append('''## 资源点与掉落物外观

资源点与掉落物共用已认可的圆角模板 `res/content/resource_cards/resource_frame.png`，保留原物品图标。模板为124×170透明PNG，具有大字标题、中央插画区和底栏；连续圆角、单条上沿亮边，无破损缺角或零碎高光。名称、状态与数量都实时显示，不画入模板。

资源点场景根倍率0.4，再乘 `WorldVisualScale`；下表尺寸为房间坐标像素，不含相机缩放。掉落卡倍率0.26，卡面与鼠标区域均32.24×44.2；正常资源点倍率0.88～1.24，宽43.65～61.50、高59.84～84.32。资源点鼠标区域随正常尺寸变化，实体阻挡保持原尺寸；掉落物物理层和掩码仍为0，不阻挡玩家。

可采集时底栏右侧显示“可采集”，左侧显示剩余次数/最大次数，例如3/3、2/3。耗尽后右侧切为“恢复中”，左侧显示剩余行动值；整体缩到正常的72%，图标缩到65%并变暗，禁止采集，但保留悬停查看详情。恢复配色为主题色向RGB(0.62,0.68,0.60)混合68%；中央保留浅色底。游戏行动时间到期后自动恢复原色、原尺寸、完整次数及交互；现实等待不会恢复。一次性采集仍完成后移除，其他地形显示“可交互”。

颜色与尺寸源为 `TerrainCardData.WorldTint/WorldVisualScale`，生成维护在 `tools/content/resource_node_appearance.py`。显示时保持材质色的色相，将饱和度至少提高到0.68、亮度至少提高到0.92；下表记录显示主题色。缺少显式颜色时，木材/矿物/水域/植物仍分别回退到#b69262/#b6a18b/#63c6de/#83b86d后应用同一公式。换色由 `card_template_tint.gdshader` 完成，中央底色为RGB(1,0.99,0.87)向主题色混合12%，边框保留原稿明暗。

掉落物按 `ItemTags` 中第一个匹配的生态标签显示木#65ce25、土/stone#ffae22、水/fishing#1dbef8、火#f57342、金#edc52d，未匹配时回退#ffae22。底栏显示“可拾取”；旧多件堆叠在左侧显示真实数量，单件不显示数字。靠近自动入包、满包不拾取、生成散射与拾取飞入规则不变。

资源点和掉落物保持静止，不播放Idle呼吸。鼠标每次进入时播放一次Hover挤压回弹：默认0.25秒，0.07秒时缩放为静止大小×(0.92,1.08)，0.16秒时为×(1.08,0.95)，0.25秒精确回到静止大小，随后持续悬停也不再运动；不附加染色或残留放大。恢复态以自身72%大小为基准弹跳。快速离开会终止回弹并复位，鼠标命中与物理位置不变。时长及两段倍率继续读取 `item_motion_config.tres` 的 `HoverDuration/HoverSquash/HoverStretch`，结束倍率固定为1，不使用 `HoverRest`。恢复完成、散射落地后不启动呼吸；采集抖动、生成散射与拾取飞入保留，人物动画未调整。

鼠标在同一资源上停留0.8秒后，复用已有 `TooltipPanel` 显示完整名称与说明；资源点还显示剩余采集次数、当前装备下的实际行动消耗，恢复中显示剩余恢复行动值，掉落物显示数量和自动拾取说明。移开、切换目标、拾取、移除、暂停或进入战斗会取消当前世界提示；切换目标重新等待，其他界面接管的提示不会被世界退出事件关闭。延迟与渐变沿用 `TooltipPanel.hover_delay=0.8`、`fade_duration=0.15`；接入脚本为 `core/ui/world_resource_tooltip.gd`，面板样式和字体不变。

标题区域为x=8～114、y=5～62，名称默认28号字，超出106像素宽度时优先分成两行；四字名称若26号能单行放下则使用26号，超长名称最低24号，保留完整名称。“矿脉”作为完整词放在第二行。状态和次数从11号提高到22号，并加1像素深色描边；底栏加高到y=132～163。中央图标中心为(61,97)，适配到52像素后随整卡缩放。模板外框尺寸124×170、配色、物品原图和世界尺寸不变。公共排版与一次回弹实现位于 `scripts/item_scripts/resource_card_style.gd`；可用 `art_sources/resource_cards/build_assets.py` 重建模板，原稿及实机预览说明见 `art_sources/resource_cards/README.md`。

'''+table(['材料','模板色','资源点倍率','正常卡面尺寸（像素）','示例配置与子资源'],[appearance_rows[k] for k in sorted(appearance_rows,key=lambda k:(I[k]['tier'],k))]))
map_rows=[(NAMES[d['tier']-1],Path(d['scene']).stem,'、'.join(name(k) for k in d['resources']),d['scene'],d['profile']) for d in MAPS]
sections.append('## 地图与物资\n\n每张地图初次生成时，每种保证资源至少出现一处，其余点按权重补充。五生态60个地点均使用专用16×16地面瓦片和独立像素景物：木31种，土、水、火、金各16种，共95种。内部道路按地点使用环路、双弯岔路、斜叉、回环、长弧、尽头支路等10种路网，各地点的弯路接回实际桥面，东西出口路宽 64 像素、南北出口路宽 48 像素。道路避开原坑洞和实体障碍，保持连通。每件贴图都有自己的场景，带动画的植物由AnimationPlayer轻摆、底部固定，靠近时整件在0.18秒内淡为35%不透明度，离开恢复。角色可以穿过软草、门洞及树冠下方，石脚、树干、池面和设备底座有实体轮廓。南侧岛体断面位于地图地面后方。资源按对应树林、矿脉、池塘或机械残件区域生成，原物资种类、数量、采集和怪物数值保留。原地图轮廓、边界、障碍与桥口连接保留，新增地面仍为原生瓦片，原图集没有覆盖。打开 scenes/map_scenes/previews/all_biomes_walk.tscn 按F6，选卡后F1～F5切换五生态、[ / ]切换60个地点、V切换全景与正式1.5倍率；五生态共用一个试玩入口。素材逐项尺寸、场景路径和动画数值见art_sources/room_landscapes/README.md，实机验收见docs/五生态地图美术验收.md。\n\n'+table(['生态','地点标识','保证出现的资源','场景路径','物资配置'],map_rows))
# 货单来自主场景加载的正式资源，新增原料时不会与地图表分叉。
def market_row(biome):
    path=f'resources/market/{biome}.tres'
    keys=re.findall(r'^\[ext_resource type="Resource"[^\n]* id="([^"]+)"\]',read(path),re.M)
    scene=field(path,'market_scene').strip('"')
    return field(path,'region_name').strip('"'),Path(scene).stem,len(keys),'、'.join(name(k) for k in keys)

sections[-1]+='### 沿途集市\n\n在集市房间打开交易，左边交出本境同一种原料 3 份，右边挑选已到过区域的另一种原料 1 份。本境也可换，每座每局 3 次。已探明但没走到的区域不解锁。下表同时列出各境可交出和可换入的原料。\n\n'+table(['区域','集市场景','种类','原料'],[market_row(b) for b in BIOMES])


def monster_base_stats(data):
    # 只读取原怪物数值，不用生态档位推算；省略字段时采用资源脚本的现有默认值。
    text=read(data['path'])
    identity=re.search(r'^InitialAttributes = SubResource\("([^"]+)"\)',text,re.M).group(1)
    block=re.search(r'\[sub_resource[^\n]*id="'+re.escape(identity)+r'"\]\n(.*?)(?=\n\[|\Z)',text,re.S).group(1)
    defaults=read('resources/stats/starting_stats.gd')
    values=[]
    for key in ['BaseMaxHealth','BasePhysAtk','BasePhysDef','BaseMagPower','BaseMagResist','BaseSpeed']:
        explicit=re.search(r'^'+key+r' = ([^\n]+)',block,re.M)
        value=explicit.group(1) if explicit else re.search(r'var '+key+r': float = ([^\n]+)',defaults).group(1)
        values.append(f'{float(value):g}')
    return [NAMES[data['tier']-1],data['name']]+values+[data['path']]

def legacy_moves(data):
    # 原怪物在战斗中按技能集修正第一段直接伤害。技能资产缺省基础威力为 10。
    text=read(data['path'])
    bonus=int(field(data['path'],'base_damage_bonus'))
    slots=re.findall(r'^\[ext_resource type="Resource"[^\n]*path="res://([^"]+)" id="csv_skill_\d+"\]',text,re.M)
    moves=[]
    for path in slots:
        target=int(field(path,'TargetingType','1'))
        kind=('物','法','真')[int(field(path,'Type'))]
        amount=int(field(path,'BaseDamage','10'))+bonus
        label=field(path,'CardName').strip('"')
        area={1:'单',2:'群',5:'随机',6:'扩散'}[target]
        power=str(amount)
        if target==6:
            secondary=float(field(path,'SecondaryDamageMultiplier','1'))
            power+=f'/{int(amount*secondary+0.5)}'
        moves.append(f'{label} {kind}·{area} {power}')
    return NAMES[data['tier']-1],data['name'],bonus,'、'.join(moves)


sections.append(f'## 怪物与掉落\n\n[五境怪物图鉴](五境怪物图鉴.html)收录 {bestiary_count} 种新增怪物的招式、出招顺序、五行、数值与掉落。首领生命不高于一半时，从下一次选招开始永久变招，已预告的招式照常执行。\n\n原有 {len(MON)} 种全部进入本境普通怪池，按掉落所属区域分布。木、土、水境的基础物穿与法穿均为 0，火境为 4% 和 3%，金境为 14% 和 9%。表格直接读取每只怪物 `InitialAttributes` 指向的子资源；未显式配置的字段沿用 `resources/stats/starting_stats.gd` 默认值，不使用统一生态数值覆盖。正式主场景日成长为 0。实际伤害仍受攻防、五行和状态影响。\n\n'+table(['生态','怪物','基础生命','基础物攻','基础物防','基础法强','基础法抗','基础速度','资源'],[monster_base_stats(d) for d in MON])+table(['生态','怪物','40%原料','怪物资源','掉落池'],[(NAMES[d['tier']-1],d['name'],name(d['material']),d['path'],d['pool']) for d in MON]))
sections[-1]+='### 原有怪物的招式威力\n\n每回合随机使用一招。物、法分别指物理与法术，扩散列出主目标/相邻目标的威力。表中已含本怪的基础威力加值，仅作用于首个单段直接伤害效果，不改玩家同名牌。炸弹对主目标另附灼烧，初始 5 回合，最多 3 层。\n\n'+table(['区域','怪物','加值','招式与威力'],[legacy_moves(d) for d in MON])

# 现有技能卡仍属于游戏内容，列出正式五行卡，避免清单只剩制作材料。
skill_rows=[]
for p in sorted((ROOT/'resources/skill_cards').glob('*.tres')):
    if p.stem.startswith('test_') or p.stem in ['bmob','senketsu']: continue
    text=p.read_text(encoding='utf-8'); skill=re.search(r'path="res://(resources/combat_skills/[^\"]+)"',text)
    if not skill: continue
    st=read(skill.group(1)); nm=re.search(r'(?:SkillName|CardName|Name) = "([^\"]+)"',st)
    skill_rows.append((p.stem,nm.group(1) if nm else p.stem,field(p.relative_to(ROOT).as_posix(),'StarLevel','1'),p.relative_to(ROOT).as_posix(),skill.group(1)))
sections.append('''## 五境技能卡

木境、土境、水境、火境、金境依次提升技能强度。每境可以刻印全部五行，每系在当地有 12 张三星、6 张四星、2 张五星。首印每局每境一次，单抽 1 胚、十连 10 胚，优先使用对应属性胚。普通刻印按 78%、20%、2% 选择星级。开局卡组不足 10 张时战斗会临时补足，借牌随战斗结束归还。

在[五境技能卡图鉴](五境技能卡图鉴.html)里可按地图、属性、能耗、效果、星级与类别选牌。木系擅长孢毒与回复，土系叠盾蓄力，水系抽牌返能，火系点燃引爆，金系裂甲连击。跨系也可连用，例如先用土系泥甲获得护盾，再用金系劈山斧耗盾追击。

## 既有技能卡

下表保留怪物招式与旧资源的对应关系，独立于五境玩家卡池。

'''+table(['卡牌标识','技能名称','星级','卡牌资源','战斗技能资源'],skill_rows))

# 旧资源未接入新流程时明确标记，不能把占位图标当作已经可玩的内容。
unused=[]; known={d['path'] for d in I.values()}
for p in sorted((ROOT/'items').rglob('*.tres')):
    path=p.relative_to(ROOT).as_posix()
    if path in known or '/imprint/' in path: continue
    text=p.read_text(encoding='utf-8'); match=re.search(r'CardName = "([^\"]+)"',text)
    unused.append((match.group(1) if match else p.stem,path,'保留的旧资源，未列入本轮五生态制作／采集链'))
sections.append('## 保留的旧资源\n\n以下文件仍保留以兼容已有引用；它们不计入上面已接入内容的数量。名称像药剂、食物不代表已具有使用效果，请优先使用本清单的实际补给配方。\n\n'+table(['名称','资源路径','状态'],unused))
sections.append('''## 验收与验证边界

建议从空手新局按阶段目标游玩。自动化验证覆盖资源加载、配方可达性、地图保证产出、设施门槛、补给精确扣除、行囊、再生、装备成长、怪物掉落、套装合法部位、遗珍满格与重复请求、商店阶段限制。五境新怪按地图与档位区分强度，旧生态怪物保留原有的基础属性。

Godot 4.7.1 主场景实测：制作并放置工作台；靠近且无遮挡可以制作，远离不能制作；按 F 打开制作界面；青藤战刃使物攻100→135；青藤四件使物防100→142、生命上限1000→1200；沧澜斧对木材减耗16，对矿石减耗0；归藏5个青木遗珍后从背包移走并在结算入仓；消耗归途印得到“五行归途”通关结局。

没有将自动化测试等同于长时间人工游玩。完整通关所需时长、难度曲线及重复游玩体验，需要最终游玩验收。当前稀有目标由稳定合成和随机掉落共同提供，避免必需物资只靠低概率掉落。

## 配置维护

内容生成：先运行 `tools/content/build_five_biomes.py`，再运行 `tools/content/integrate_five_biomes.py`，最后运行 `tools/content/export_content_guide.py`。生成后必须用已连接的Godot4.7.1编辑器扫描并运行测试。

逐项字段来源：物品 `CardName/CardId/BuyPrice/SellPrice/AttributeBonuses/TargetGatheringTag/GatheringTimeReduction/YieldGrowth/HealAmount/EnergyAmount/SatietyAmount/InventoryCapacity`；配方 `Inputs[].Amount/OutputAmount/RequiredStation/ActionCost`；房间 `GuaranteedEntries/TerrainPool/MinCount/MaxCount`；采集 `TimeCost/MinimumTimeCost/MaxHarvestCount/RefreshTimeCost/DropTable`；套装 `Tiers[].RequiredPieces/AttributeBonuses`；怪物 `InitialAttributes/drop_pool`。资源中的显式配置覆盖脚本默认值。
''')

markdown=intro+'\n'.join(sections)
write('docs/游戏内容清单.md',markdown)

def to_html(text):
    out=[]; in_table=False
    for line in text.splitlines():
        if line.startswith('| '):
            cells=[x.strip() for x in line.strip('|').split('|')]
            if all(c and set(c)<=set('-: ') for c in cells): continue
            if not in_table: out.append('<div class="table-wrap"><table>'); in_table=True; tag='th'
            else: tag='td'
            out.append('<tr>'+''.join('<'+tag+'>'+html.escape(c).replace('&lt;br&gt;','<br>')+'</'+tag+'>' for c in cells)+'</tr>')
        else:
            if in_table: out.append('</table></div>'); in_table=False
            if line.startswith('## '): out.append('<h2>'+html.escape(line[3:])+'</h2>')
            elif line.startswith('# '): out.append('<h1>'+html.escape(line[2:])+'</h1>')
            elif line.strip():
                # 只为受管的离线图鉴生成链接，其他输入仍按纯文本转义。
                paragraph = html.escape(line).replace('[五境技能卡图鉴](五境技能卡图鉴.html)', '<a href="五境技能卡图鉴.html">五境技能卡图鉴</a>')
                paragraph = paragraph.replace('[五境怪物图鉴](五境怪物图鉴.html)', '<a href="五境怪物图鉴.html">五境怪物图鉴</a>')
                out.append('<p>'+paragraph+'</p>')
    if in_table: out.append('</table></div>')
    return '\n'.join(out)

page='''<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>CUSGA 游戏内容清单</title>
<style>body{margin:0;background:#f4f1e9;color:#29332d;font:16px/1.7 "Microsoft YaHei",sans-serif}main{max-width:1500px;margin:auto;padding:32px}h1{font-size:38px;margin:10px 0}h2{margin-top:55px;border-bottom:2px solid #b6c3b1;padding-bottom:8px}p{max-width:1100px}header{position:sticky;top:0;background:#173a2e;color:white;padding:15px 32px;z-index:2;display:flex;align-items:center;gap:20px}header input{border:0;border-radius:6px;padding:11px;width:min(500px,65vw);font:inherit}.table-wrap{overflow:auto;background:white;border:1px solid #c9d1c7;border-radius:8px}table{border-collapse:collapse;width:100%;font-size:14px}th,td{padding:12px;text-align:left;vertical-align:top;border-bottom:1px solid #dce3d9;min-width:80px}th{background:#e1eadf;color:#173a2e}td:last-child{font-family:Consolas,monospace;font-size:12px;overflow-wrap:anywhere}tr:nth-child(even){background:#f8faf6}tr:hover{background:#edf4e9}.note{color:#c3dec8;font-size:14px}footer{padding:40px;text-align:center;color:#657061}@media print{header{position:static}input{display:none}main{padding:0}table{font-size:10px}}</style>
<header><strong>CUSGA · 内容清单</strong><input id="search" placeholder="搜索物品、材料、配方或地图名称"><span class="note">筛选所有表格 · 清空恢复全部</span></header><main>'''+to_html(markdown)+'''</main><footer>本清单由项目资源与玩法配置生成</footer><script>document.querySelector('#search').addEventListener('input',e=>{const q=e.target.value.trim().toLowerCase();document.querySelectorAll('table').forEach(t=>{t.querySelectorAll('tr').forEach((r,i)=>{r.hidden=i>0&&q&&!r.textContent.toLowerCase().includes(q)})})});</script></html>'''
write('docs/游戏内容清单.html',page)

# 权威汇总与玩家清单由同一输入生成，数值与路径不会各自漂移。
mechanics=read('docs/游戏机制与玩法内容.md')
heading='## 五生态物品与制作内容'
if heading in mechanics: mechanics=mechanics.split(heading)[0].rstrip()+'\n\n'
mechanics+='''## 五生态物品与制作内容

以下为已实现的当前机制，数值由实际资源生成。玩家阅读版为[游戏内容清单](游戏内容清单.md)，可搜索版为[内容清单网页](游戏内容清单.html)。这两份清单均为本文与配置的派生阅读视图。

'''+intro.split('## 共通规则')[1].split('## 阶段目标')[0].join(['## 共通规则',''])+'\n'+ '\n'.join(sections[:6])
write('docs/游戏机制与玩法内容.md',mechanics)
print(f'导出内容清单：{len(I)}项配置、{len(R)}配方、{len(MAPS)}地图、{len(MON) + bestiary_count}种生态怪物资源，另列{len(unused)}项保留旧资源。')
