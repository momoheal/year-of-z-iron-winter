extends RefCounted
## CampaignData.gd — 《Z年纪事：凛冬铁轨》探索循环 DEMO 的静态数据层。
##
## 1:1 对应 prototypes/Year_of_Z_Iron_Winter_Exploration_Demo.html 的：
##   CFG / ITEMS / WEAPONS / MATES / LOCS / STORY / STR
## 全部为 const 数据；CampaignSim 只读，CampaignHUD 只读，RaidGen 只读。
## 多语言：每个条目同时携带 zh / en，由 CampaignSim.lang 决定取哪一份。

# ============================================================================
# CFG — 与 HTML 的 CFG 一致
# ============================================================================
const MAP_W := 64
const MAP_H := 48
const TILE := 1.0                 # 1 格 = 1 逻辑米
const PPM := 26.0                 # 每逻辑米像素（DEMO 用 26，世界缩放到 1920x1080 视口）
const SQUASH := 0.62              # 75° 斜俯视的 y 轴压缩
const WALL_H := 0.62
const FOV_DEG := 90.0
const SIGHT := 12.0
const SIGHT_CRACKED := 7.2

## 战斗浮字在标点或空格附近换行；保留完整文本，不截断文学扩写后的句子。
static func wrap_float_text(txt: String, limit: int = 32) -> String:
	if txt.length() <= limit:
		return txt
	var rows: Array[String] = []
	var line := ""
	var soft_breaks := "，。！？；：…,.!?; "
	for ch in txt:
		line += ch
		if line.length() >= limit and (soft_breaks.contains(ch) or line.length() >= limit + 6):
			rows.append(line.strip_edges())
			line = ""
	if not line.is_empty():
		rows.append(line.strip_edges())
	# 句子只在末尾出现标点时，柔性分行可能仍得到一整行；按上限硬切兜底。
	if rows.size() <= 1 and txt.length() > limit:
		rows.clear()
		for start in range(0, txt.length(), limit):
			rows.append(txt.substr(start, limit))
	return "\n".join(rows)
const NEAR_SENSE := 1.8
const BAG := 12
const SPEED_WALK := 3.2
const SPEED_SNEAK := 1.6
const SPEED_SPRINT := 5.0
const NOISE_WALK := 2.5
const NOISE_SNEAK := 0.8
const NOISE_SPRINT := 7.5
const NOISE_SEARCH := 3.2
const NOISE_CAN := 9.0
const NOISE_GUN := 25.0
const NIGHT_FROM := 22 * 60       # 22:00
const NIGHT_TO := 4 * 60          # 次日 04:00（120 分钟 = 1 夜）

# 瓦片
const TT_FLOOR := 0
const TT_WALL := 1
const TT_SLUSH := 2
const TT_COVER := 3
const TT_FENCE := 4
const TT_DOOR := 5
const TT_WEDGED := 6
const TT_BDOOR := 7

# ============================================================================
# ITEMS — 26 种物资
# ============================================================================
const ITEMS := {
	"rye": {"ic": "RYE", "cat": "food", "zh": "黑麦碎粒", "en": "Buckwheat Grits"},
	"can": {"ic": "CAN", "cat": "food", "zh": "铁皮罐头", "en": "Tin Can"},
	"water": {"ic": "H2O", "cat": "food", "zh": "热水壶", "en": "Hot Water Flask"},
	"asp": {"ic": "ASP", "cat": "med", "zh": "阿司匹林", "en": "Aspirin"},
	"band": {"ic": "BND", "cat": "med", "zh": "绷带", "en": "Bandage"},
	"abx": {"ic": "ABX", "cat": "med", "zh": "抗生素", "en": "Antibiotics"},
	"dial": {"ic": "DIA", "cat": "med", "zh": "腹膜透析液", "en": "Dialysis Fluid"},
	"scrap": {"ic": "SCR", "cat": "scrap", "zh": "废钢件", "en": "Scrap Steel"},
	"wire": {"ic": "WIR", "cat": "scrap", "zh": "铁丝", "en": "Steel Wire"},
	"elec": {"ic": "ELC", "cat": "scrap", "zh": "电子元件", "en": "Electronics"},
	"wood": {"ic": "WOD", "cat": "scrap", "zh": "木柴", "en": "Firewood"},
	"kero": {"ic": "KER", "cat": "scrap", "zh": "煤油", "en": "Kerosene"},
	"intel": {"ic": "DOC", "cat": "intel", "zh": "调度单/底单", "en": "Dispatch Slip"},
	"photo": {"ic": "PHO", "cat": "intel", "zh": "焚化炉照片", "en": "Furnace Photos"},
	"barrel": {"ic": "BAR", "cat": "part", "zh": "枪管", "en": "Shotgun Barrel"},
	"stock": {"ic": "STK", "cat": "part", "zh": "枪托", "en": "Gun Stock"},
	"pin": {"ic": "PIN", "cat": "part", "zh": "击针", "en": "Firing Pin"},
	"bolt": {"ic": "BLT", "cat": "part", "zh": "莫辛枪机", "en": "Mosin Bolt"},
	"ammo": {"ic": "AMO", "cat": "part", "zh": "步枪弹", "en": "Rifle Ammo"},
	"suppressor": {"ic": "SUP", "cat": "part", "zh": "消音器", "en": "Suppressor"},
	"scope": {"ic": "OPT", "cat": "part", "zh": "狙击镜", "en": "Rifle Scope"},
	"blade": {"ic": "BLD", "cat": "part", "zh": "宽背砍骨刀", "en": "Butcher Cleaver"},
	"vodka": {"ic": "VOD", "cat": "val", "zh": "伏特加", "en": "Vodka"},
	"watch": {"ic": "WCH", "cat": "val", "zh": "旧手表", "en": "Old Watch"},
	"tape": {"ic": "TAP", "cat": "val", "zh": "黑绝缘胶布", "en": "Electrical Tape"},
	"glass": {"ic": "BOT", "cat": "val", "zh": "空玻璃瓶", "en": "Empty Bottle"},
	"ration_ticket": {"ic": "TKT", "cat": "val", "zh": "工人区粮食配给券", "en": "Workers' Ration Ticket"},
}

# 战利品分类池（genLoot 的 CAT）
const LOOT_CATS := {
	"food": ["rye", "rye", "can", "water"],
	"med": ["asp", "band", "abx", "dial"],
	"scrap": ["scrap", "scrap", "wire", "elec", "wood"],
	"warm": ["wood", "wood", "kero", "water"],
	"intel": ["intel", "intel", "photo"],
	"part": ["barrel", "stock", "pin", "bolt", "ammo", "suppressor", "scope", "blade"],
	"weapon": ["blade", "barrel", "stock", "pin", "scrap", "scrap"],
	"val": ["vodka", "watch", "tape", "glass", "ration_ticket"],
}

# 容器类型 → 倾向分类池
const CONTAINER_CATS := {
	"medcab": ["med", "med"],
	"fridge": ["food", "med"],
	"crate": ["scrap", "food", "warm"],
	"locker": ["scrap", "food", "val"],
	"briefcase": ["intel", "val", "med"],
	"safe": ["val", "part", "med"],
	"hidden": ["part", "med", "val", "intel"],
	"car": ["scrap", "part", "food"],
	"dumpster": ["food", "scrap", "val"],
	"supply": ["food", "med", "warm"],
}

const CONTAINER_NAMES := {
	"crate": {"zh": "旧木箱", "en": "Old Crate"},
	"locker": {"zh": "铁皮柜", "en": "Steel Locker"},
	"medcab": {"zh": "医疗柜", "en": "Medicine Cabinet"},
	"briefcase": {"zh": "公文包", "en": "Briefcase"},
	"safe": {"zh": "保险柜", "en": "Safe"},
	"hidden": {"zh": "暗格", "en": "Hidden Stash"},
	"car": {"zh": "报废车", "en": "Dead Car"},
	"dumpster": {"zh": "垃圾箱", "en": "Dumpster"},
	"supply": {"zh": "配给箱", "en": "Supply Crate"},
	"fridge": {"zh": "冷柜", "en": "Freezer"},
}

# ============================================================================
# WEAPONS — 5 把武器（收集度决定火力）
# ============================================================================
const WEAPONS := [
	{"id": "fist", "ic": "FST", "zh": "赤手", "en": "Bare Fists", "displayable": false, "dmg": 8.0, "range": 0.9,
		"arc": 70.0, "up": 0.2, "act": 0.1, "rec": 0.3, "need": 0, "parts": [],
		"note_zh": "两手空空，挡不住狂暴者，顶多把人推开。",
		"note_en": "Empty hands. You cannot stop a rabid with these."},
	{"id": "crowbar", "ic": "CRW", "zh": "铸铁道钉撬棍", "en": "Railway Crowbar", "dmg": 34.0,
		"range": 1.3, "arc": 60.0, "up": 0.35, "act": 0.15, "rec": 0.45, "need": 0, "parts": [],
		"note_zh": "长按 E 用撬棍卡住门，能顶 15 秒；弯头可把饭盒推过 12 厘米的门下缝。",
		"note_en": "Wedge doors (hold E, 15s); the claw pushes tins through 12cm gaps."},
	{"id": "cleaver", "ic": "CLV", "zh": "东街生锈砍骨刀", "en": "Rusty Butcher Cleaver",
		"dmg": 46.0, "range": 1.0, "arc": 45.0, "up": 0.25, "act": 0.1, "rec": 0.35,
		"need": 1, "parts": ["blade"],
		"note_zh": "正面劈中狂暴者，刀一定会卡进锁骨缝——1.5 秒内连按 6 次攻击键才能拔出。",
		"note_en": "Frontal heavy strikes jam in the collarbone: 6 presses in 1.5s."},
	{"id": "shotgun", "ic": "SG", "zh": "改装双管猎枪", "en": "Sawed-off Shotgun", "dmg": 95.0,
		"range": 9.0, "arc": 0.0, "up": 0.4, "act": 0.02, "rec": 0.9,
		"need": 3, "parts": ["barrel", "stock", "pin"], "ammo": 2,
		"note_zh": "心跳越快，弹丸散得越开；枪声一响，所有巡逻的清杀队都会闻声而来。",
		"note_en": "Spread widens with BPM; the blast wakes every patrol on the map."},
	{"id": "mosin", "ic": "MOS", "zh": "莫辛纳甘步枪", "en": "Mosin–Nagant", "dmg": 150.0,
		"range": 18.0, "arc": 0.0, "up": 0.55, "act": 0.02, "rec": 1.35,
		"need": 2, "parts": ["bolt", "ammo"], "ammo": 3,
		"note_zh": "一枪放倒一个；拉栓慢，枪声比风雪传得还远。",
		"note_en": "One shot, one body. Slow bolt, and the sound carries farther than the blizzard."},
]

# ============================================================================
# MATES — 每夜只能带 1 名
# ============================================================================
const MATES := [
	{"id": "ash", "ic": "ASH", "zh": "灰烬（灰狼犬）", "en": "Ash (Wolfdog)",
		"zh_p": "嗅觉预警：6m 内标出容器/生物；三态叫声分辨狂暴者、半人、求救者。",
		"en_p": "Olfactory warning: marks containers & creatures within 6m; tri-state bark separates rabid / half-human / kin.",
		"lock_zh": "第一幕冷库：帮谢尔盖带走玛丽亚并喂灰犬后入队；低头离开则不加入", "lock_en": "Act I Cold Storage: joins if you help Sergey carry Maria's body out and feed the wolfdog"},
	{"id": "anna", "ic": "ANA", "zh": "安娜（0419）", "en": "Anna (0419)",
		"zh_p": "发热者视线与听觉警戒范围 -25%；辨认半人并标注状态；背包 +4 格。",
		"en_p": "Rabid sight and hearing range -25%; identifies half-humans; +4 pack slots.",
		"lock_zh": "疗养院地下室救援后入队", "lock_en": "Joins after the Sanatorium rescue"},
	{"id": "gulya", "ic": "GLY", "zh": "古丽娅（医师）", "en": "Gulya (Medic)",
		"zh_p": "每夜可救一次重伤；医疗类容器产出 +50%。",
		"en_p": "Revives you once per night; +50% medical haul.",
		"lock_zh": "与安娜一同获救", "lock_en": "Rescued together with Anna"},
	{"id": "pavel", "ic": "PAV", "zh": "帕维尔老爹（钳工）", "en": "Old Pavel (Fitter)",
		"zh_p": "可撬开焊死门与保险柜；武器耐久不损耗。",
		"en_p": "Opens welded doors & safes; weapons never degrade.",
		"lock_zh": "东街食堂事件后入队", "lock_en": "Joins after the Canteen beat"},
	{"id": "ivan", "ic": "IVA", "zh": "老轨伊万（列车长）", "en": "Old Ivan (Conductor)",
		"zh_p": "显示隐藏容器、撤离点常亮、路上耗时 -20%。",
		"en_p": "Reveals hidden stashes, keeps extraction marked, -20% travel time.",
		"lock_zh": "黑市剧情中选择分给冻伤者抗生素后入队", "lock_en": "Joins if you give antibiotics to the frostbitten people at the market"},
	{"id": "yelena", "ic": "YEL", "zh": "叶莲娜（秘密广播员）", "en": "Yelena (Hidden Broadcaster)",
		"zh_p": "按 C 命令最近且视线可达的 OSK 停步 8 秒；冷却 25 秒。",
		"en_p": "Press C to halt the nearest visible OSK for 8 seconds; 25-second cooldown.",
		"lock_zh": "在黑市地图的旧信号检修室找到叶莲娜后，可选择邀请入队", "lock_en": "Can be recruited after finding Yelena at the Old Signal Workshop on the market map"},
	{"id": "zakhar", "ic": "ZAK", "zh": "核算员扎哈尔", "en": "Zakhar (Quartermaster)",
		"zh_p": "尸体搜刮多得 1 件；按 V 抢商人或半人可得额外物资。若阿列克谢走灭绝人性的路线，他会为换取冬季配额向清杀队举报并背叛。",
		"en_p": "Finds one extra item on corpses; press V to rob traders or half-humans for extra supplies. On the ruthless route, he reports you to OSK in exchange for a winter ration quota.",
		"lock_zh": "货场剧情后入队", "lock_en": "Joins after the freight yard story"},
]

## 伙伴只在对应地图剧情节点后解锁；validator 会核对地点、剧情和选项。
const MATE_UNLOCKS := {
	"ash": {"location": "coldstore", "story": "coldstore", "choice": 0},
	"zakhar": {"location": "yard", "story": "yard", "choice": 0},
	"pavel": {"location": "canteen", "story": "canteen", "choice": 0},
	"anna": {"location": "sanitarium", "story": "sanitarium", "choice": 0},
	"gulya": {"location": "sanitarium", "story": "sanitarium", "choice": 0},
	"ivan": {"location": "market", "story": "market", "choice": 1},
	"yelena": {"location": "market", "story": "broadcast", "trigger": "landmark:旧信号检修室", "choice": 0},
}

## 全量文学剧本的场景 ID 与战役内首次触发节拍的对应表。
## 完整场景数据由 tools/sync_story_dialogue.py 生成到 data/story_dialogue.json。
const STORY_SOURCE_SCENES := {
	"coldstore": "1-2",
	"yard": "1-4A",
	"canteen": "2-2",
	"sanitarium": "2-4",
	"market": "3-2",
	"broadcast": "3-2A",
	"manor": "3-3",
}

static var _script_dialogue_cache: Dictionary = {}

static func script_scene(scene_id: String) -> Array:
	if _script_dialogue_cache.is_empty():
		var file := FileAccess.open("res://data/story_dialogue.json", FileAccess.READ)
		if file == null:
			push_error("Missing res://data/story_dialogue.json; run tools/sync_story_dialogue.py --sync")
			return []
		var parsed = JSON.parse_string(file.get_as_text())
		if not parsed is Dictionary:
			push_error("Invalid res://data/story_dialogue.json")
			return []
		_script_dialogue_cache = parsed.get("scenes", {})
	var record: Dictionary = _script_dialogue_cache.get(scene_id, {})
	return (record.get("lines", []) as Array).duplicate(true)

# ============================================================================
# LOCS — 战役地点（x,y 为 900×520 城市地图坐标）
# ============================================================================
const LOCS := [
	{"id": "boiler", "x": 150, "y": 330, "dg": 1, "seed": 1101,
		"zh": "第3居住区 · 锅炉房后巷", "en": "Block 3 · Boiler Room Back Alley",
		"loot": ["food", "scrap"],
		"hint_zh": "楼下就能摸到，煤堆旁常有人堆杂物。", "hint_en": "Right downstairs; people stash junk by the coal pile.",
		"hint2_zh": "两只旧木箱、一台报废蒸汽泵。清杀队偶尔从东侧栅栏路过。",
		"hint2_en": "Two old crates, one dead steam pump. A patrol sometimes passes the east fence.",
		"time": 60, "cold": 0.4, "story": "", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_boiler.tscn"},
	{"id": "coldstore", "x": 150, "y": 120, "dg": 2, "seed": 2202,
		"zh": "城北四号铁路冷库", "en": "Rail Cold Storage No.4",
		"loot": ["med", "food"],
		"hint_zh": "据说封着一批医疗耗材，也冻死过人。", "hint_en": "Sealed medical stock, and people who froze beside it.",
		"hint2_zh": "南库 3 号柱后有人求救。冷库铁门可以撬棍卡死。",
		"hint2_en": "Someone is calling for help behind column 3. Cold-store doors can be wedged.",
		"time": 80, "cold": 0.9, "story": "coldstore", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_coldstore.tscn"},
	{"id": "yard", "x": 340, "y": 215, "dg": 3, "seed": 3303,
		"zh": "夜间广轨货场", "en": "Broad-Gauge Freight Yard",
		"loot": ["scrap", "intel"],
		"hint_zh": "编组表和废件堆都在那，灯也最亮。", "hint_en": "Marshalling slips and scrap piles. Also the brightest lights.",
		"hint2_zh": "两座煤水塔可躲探照灯；清杀队 2 人一组巡逻。",
		"hint2_en": "Two water towers break the searchlights; purge squads patrol in pairs.",
		"time": 90, "cold": 1.0, "story": "yard", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_explore.tscn"},
	{"id": "underpass", "x": 330, "y": 410, "dg": 2, "seed": 4404,
		"zh": "铁道下穿积冰道", "en": "Icy Rail Underpass",
		"loot": ["scrap", "warm"],
		"hint_zh": "黑冰很滑，声音会传得很远。有人在这儿烧火。", "hint_en": "Black ice is loud. Someone keeps a fire burning here.",
		"hint2_zh": "涉雪泥移动 ×0.65，噪声 ×2.0；火堆可回温。",
		"hint2_en": "Slush: speed ×0.65, noise ×2.0. The brazier restores warmth.",
		"time": 70, "cold": 1.3, "story": "", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_underpass.tscn"},
	{"id": "canteen", "x": 510, "y": 330, "dg": 3, "seed": 5505,
		"zh": "东街工人食堂 · 后厨", "en": "East Street Canteen · Kitchen",
		"loot": ["weapon", "food"],
		"hint_zh": "账面已清空的老楼，可里面还有十九只碗。", "hint_en": "Written off as empty. Nineteen bowls still inside.",
		"hint2_zh": "备餐台砧板上插着砍骨刀；窄门会被冲开。",
		"hint2_en": "A cleaver stands in the prep-table block; the narrow door can be breached.",
		"time": 90, "cold": 0.5, "story": "canteen", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_canteen.tscn"},
	{"id": "sanitarium", "x": 650, "y": 130, "dg": 4, "seed": 6606,
		"zh": "旧传染病疗养院 · 地下室", "en": "Old Sanatorium · Basement",
		"loot": ["med"],
		"hint_zh": "有人被皮带捆在铁架床上熬过了第四天。", "hint_en": "Someone was belted to a bed frame and survived the fourth day.",
		"hint2_zh": "地底铁笼区。需要至少 1 份医疗物资与 2 份情报线索。",
		"hint2_en": "Cage level. Needs 1 medical item and 2 intel leads.",
		"time": 110, "cold": 0.8, "story": "sanitarium", "req": {"intel": 2, "med": 1}, "req_flag": "",
		"scene": "res://scenes/night_sanitarium.tscn"},
	{"id": "market", "x": 670, "y": 275, "dg": 2, "seed": 7707,
		"zh": "铁路黑市（废弃工人镇）", "en": "Rail Black Market",
		"loot": ["intel", "val"],
		"hint_zh": "拿东西换东西。别相信任何人递过来的手。", "hint_en": "Goods for goods. Never trust the hand that offers.",
		"hint2_zh": "人会开枪，但比清杀队讲道理。可交易情报。",
		"hint2_en": "People shoot, but they argue first. Intel can be traded.",
		"time": 80, "cold": 0.9, "story": "market", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_market.tscn"},
	{"id": "manor", "x": 835, "y": 95, "dg": 5, "seed": 8808,
		"zh": "松林庄园 · 二号恒温库", "en": "Pine Manor · Depot No.2",
		"loot": ["med", "val"],
		"hint_zh": "墙外 −35℃，墙里 26℃。409 批腹透液就在那儿。", "hint_en": "-35°C outside, 26°C inside. The Batch-409 fluid is in there.",
		"hint2_zh": "电网高墙 + 特勤值守。被发现基本等于死。",
		"hint2_en": "Electric fence, private guards. Seen means dead.",
		"time": 120, "cold": 0.3, "story": "manor", "req": {}, "req_flag": "manor_tip",
		"scene": "res://scenes/night_manor.tscn"},
	{"id": "marshalling", "x": 800, "y": 390, "dg": 4, "seed": 9909,
		"zh": "西站调车场", "en": "West Station Marshalling Yard",
		"loot": ["part", "intel"],
		"hint_zh": "报废守车的工具箱里有支旧步枪，调度室外贴着今晚的发车令。",
		"hint_en": "A disassembled rifle is in a dead brake van; tonight's dispatch order is pinned outside.",
		"hint2_zh": "机车水箱里可能塞着手稿复写件。",
		"hint2_en": "Manuscript carbons might be stuffed in a tender toolbox.",
		"time": 100, "cold": 1.1, "story": "marshalling", "req": {}, "req_flag": "lana_car3",
		"scene": "res://scenes/night_marshalling.tscn"},
	{"id": "mine", "x": 860, "y": 470, "dg": 5, "seed": 1010,
		"zh": "3 号矿坑 · 温压爆破作业面", "en": "Mine Shaft No.3 · Blast Face",
		"loot": ["intel", "scrap"],
		"hint_zh": "灰鳞病的源头就埋在断面里。矿上还码着铝热剂。",
		"hint_en": "Grey-Scale's origin is cut open at the blast face. Thermite is stacked beside it.",
		"hint2_zh": "留守技术员博伊科守着起爆器；他手上的鳞屑正在掉。",
		"hint2_en": "Watch tech Boyko guards the detonator; his scales are flaking off.",
		"time": 100, "cold": 1.2, "story": "", "req": {}, "req_flag": "lana_car3",
		"scene": "res://scenes/night_mine.tscn"},
	{"id": "birch", "x": 620, "y": 470, "dg": 1, "seed": 1212,
		"zh": "白桦林废弃板房", "en": "Birch Grove Shacks",
		"loot": ["warm", "scrap"],
		"hint_zh": "风小，能捡到柴。偶尔有逃出来的人躲在这儿。",
		"hint_en": "Sheltered. Firewood, and sometimes people who ran.",
		"hint2_zh": "低风险补给点，适合缺体温的夜里。",
		"hint2_en": "Low-risk resupply. Good when you are freezing.",
		"time": 60, "cold": 1.5, "story": "", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_birch.tscn"},
	{"id": "workshop", "x": 480, "y": 130, "dg": 2, "seed": 6606,
		"zh": "机修车间", "en": "Machine Workshop",
		"loot": ["scrap", "part"],
		"hint_zh": "车床边散落着零件，焊机还能打着火。",
		"hint_en": "Parts by the lathes; the welder still sparks.",
		"hint2_zh": "车间里工具多，但巡逻队常来查。",
		"hint2_en": "Plenty of tools — and patrols check in often.",
		"time": 70, "cold": 0.8, "story": "", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_workshop.tscn"},
	{"id": "greenhouse", "x": 480, "y": 470, "dg": 1, "seed": 7707,
		"zh": "温室大棚", "en": "Greenhouse",
		"loot": ["food", "warm"],
		"hint_zh": "塑料布还算严实，冻土里埋着去年的土豆。",
		"hint_en": "The plastic still holds; last year's potatoes are in the frozen soil.",
		"hint2_zh": "低风险食物点，适合缺粮的夜里。",
		"hint2_en": "Low-risk food. Good when you are hungry.",
		"time": 60, "cold": 0.6, "story": "", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_greenhouse.tscn"},
	{"id": "archive", "x": 860, "y": 250, "dg": 3, "seed": 8808,
		"zh": "档案馆电报局", "en": "Archive & Telegraph Office",
		"loot": ["intel", "val"],
		"hint_zh": "旧电报和花名册都在，值钱的情报也在。",
		"hint_en": "Old telegrams and rosters — and valuable intel.",
		"hint2_zh": "高风险：清杀队重点盯防的情报点。",
		"hint2_en": "High risk: an intel site the purge squads watch closely.",
		"time": 90, "cold": 0.7, "story": "", "req": {}, "req_flag": "",
		"scene": "res://scenes/night_archive.tscn"},
	{"id": "station_buran_yard", "x": 720, "y": 425, "dg": 4, "seed": 1111,
		"zh": "布拉风货场 · 南侧编组线", "en": "Buran Yard · Southern Sidings",
		"loot": ["part", "intel"],
		"hint_zh": "货场里还有一份没盖注销章的交接底单。",
		"hint_en": "An unclosed handover copy remains somewhere in the yard.",
		"hint2_zh": "站房探照灯沿月台扫动；布拉风号尾部的检修柜可能留有底单。",
		"hint2_en": "A moving searchlight scans the platform. Check the maintenance locker by the Buran's rear cars.",
		"time": 95, "cold": 1.1, "story": "station_buran_yard", "req": {}, "req_flag": "endgame_known",
		"scene": "res://scenes/night_station_buran_yard.tscn"},
	{"id": "eagle_beak_cliff", "x": 835, "y": 350, "dg": 5, "seed": 1213,
		"zh": "鹰嘴崖 · 山谷检修线", "en": "Eagle's Crag · Valley Maintenance Line",
		"loot": ["med", "intel"],
		"hint_zh": "盘山线在悬崖边急转，谷底有一条旧检修道。",
		"hint_en": "The line bends sharply at Eagle's Crag. An old service road descends into the valley below.",
		"hint2_zh": "沿检修路靠近车厢，崖顶探照灯和巡逻兵都在找幸存者。",
		"hint2_en": "Use the maintenance path. Ridge lights and patrols are searching for survivors.",
		"time": 110, "cold": 1.4, "story": "eagle_beak_cliff", "req": {}, "req_flag": "station_route",
		"scene": "res://scenes/night_eagle_beak_cliff.tscn"},
	{"id": "broadcast_tower_302", "x": 675, "y": 185, "dg": 5, "seed": 1314,
		"zh": "302 高地 · 广播塔", "en": "Hill 302 · Broadcast Tower",
		"loot": ["med", "intel"],
		"hint_zh": "拉娜和幸存者需要一个能让全城听见的频率。",
		"hint_en": "Lana and the survivors need a frequency the whole city can hear.",
		"hint2_zh": "信号机组在塔顶；南门是唯一可撤离的出口。需要鹰嘴崖路线和庄园罪证。",
		"hint2_en": "The transmitter is at the tower. The south gate is the only extraction; requires the Crag route and Manor evidence.",
		"time": 120, "cold": 1.0, "story": "broadcast_tower_302", "req": {}, "req_flag": "eagle_escape",
		"req_flags": ["truth"], "scene": "res://scenes/night_broadcast_tower_302.tscn"},
]

# ============================================================================
# STORY — 7 段主线剧情节拍（首次进入该地点时触发）
# choices[*].ops 为数据化效果：
#   ["add", item_id, n] / ["take", item_id, n] / ["conscience", delta]
#   ["tally", n] / ["flag", flag_id] / ["mate", mate_id] / ["name", string]
# ============================================================================
const STORY := {
	"coldstore": {
		"title_zh": "账面死人", "title_en": "The Paper Dead",
		"file": "0892",
		"lines": [
			{"w": "", "zh": "白天，你领到一枚「二级留观·临时征召工」的蓝印。护卫班长切尔诺夫中士带你来到四号铁路冷库，搬运封口膜和医疗耗材。",
				"en": "By daylight, you receive a blue stamp: Level Two Observation, Temporary Conscript Labour. Sergeant Chernov, the guard detail leader, takes you to Rail Cold Storage No.4 to move sealing film and medical supplies."},
			{"w": "切尔诺夫中士", "zh": "莫罗佐夫，去南库。三号柱边上那批箱子，按清单点一遍。",
				"en": "Morozov, south hall. Count the crates by column three against the manifest."},
			{"w": "", "zh": "你绕过南库三号柱，听见一阵压得很低的咳嗽。一个男人用袄子裹着怀里的孩子，孩子的小手僵在袖口外，没有呼吸。男人叫谢尔盖，怀里的是女儿玛丽亚；她昨夜冻死了，转运车把他们落在这里。",
				"en": "You round column three and hear a stifled cough. A man wraps a child in his coat; her small hand is rigid at the cuff, and she is not breathing. He is Sergey. The child is his daughter Maria. She froze to death last night, and the transport left them here."},
			{"w": "", "zh": "你叫来切尔诺夫。中士接过谢尔盖递来的通行证，往磁卡终端上一划。屏幕亮起一行红字，他照着念了出来。",
				"en": "You call Chernov over. The sergeant takes Sergey's pass and swipes it through the terminal. A line flashes red and he reads it aloud."},
			{"w": "切尔诺夫中士", "mood": "intense", "zh": "档案 0892：昨日 22:00 已移交乌拉尔山线站。按主脑台账，当前坐标在册活人：0。莫罗佐夫，按清单办。继续搬箱子。",
				"en": "File 0892: transferred to the Ural Line Station yesterday at 22:00. Persons registered at this coordinate: zero. Follow the manifest, Morozov. Keep moving those crates."},
			{"w": "谢尔盖", "mood": "sad", "zh": "长官……机器搞错了。我昨天还在锅炉房换班。玛丽亚昨夜就没了，我不能把她一个人留在这儿。",
				"en": "Sergeant... the machine is wrong. I was on boiler-room shift yesterday. Maria died last night. I can't leave her here alone."},
			{"w": "", "mood": "sad", "zh": "配给箱的电子锁「咔」地一声落了死栓。谢尔盖跪在结了黑冰的水泥地上，用冻裂的指甲一寸寸抠着冰缝里掉出来的两粒黑麦，另一只手还托着女儿的后颈。账本写着「零」，他连求一块裹尸布都没资格。",
				"en": "The ration crate's lock snaps shut. Sergey kneels on the black ice, scraping two spilled grains of rye from a crack with split nails. His other hand still supports his daughter's neck. The ledger says zero; he is not even entitled to ask for a shroud."},
			{"w": "谢尔盖", "mood": "sad", "zh": "给我块布……求你，让我把她裹好。",
				"en": "Give me a piece of cloth... please. Let me wrap her."},
			{"w": "", "zh": "傍晚，切尔诺夫带车队离开。废弃收发亭旁，那只灰犬颈上缠着断铁丝，勒痕已经结痂，周围的毛长得稀疏。它没有靠近，只盯着你手里的黑麦饼。你摸到衣袋里的工作日志：谢尔盖还活着，玛丽亚已经死了。你决定要不要帮他带走女儿，再喂那只狗。",
				"en": "At dusk, Chernov leaves with the convoy. By the abandoned dispatch hut, the grey wolfdog watches your rye bread. Rusted wire has left a healed ring around its neck, where the fur grows thin. You reach for your logbook: Sergey is alive; Maria is dead. You decide whether to help him carry his daughter out, then feed the dog."},
		],
		"choices": [
			{"zh": "帮谢尔盖带走玛丽亚，喂灰犬并记下两人的名字",
				"en": "Help Sergey carry Maria out, feed the wolfdog, and record their names",
				"d_zh": "良知 ▲ · 谢尔盖离开冷库 · 玛丽亚姓名留档 · 灰烬入队", "d_en": "Conscience ▲ · Sergey leaves the cold store · Maria's name is recorded · Ash joins",
				"cls": "good",
				"ops": [["name", "Сергей · 谢尔盖（在世）；Мария · 玛丽亚（已故）"], ["conscience", 8], ["add", "scrap", 1]],
				"after_mate": "ash",
				"toast_zh": "你把黑麦饼塞进谢尔盖手里。他没吃，只把玛丽亚往怀里搂紧。你在日志上记下：谢尔盖还活着，玛丽亚昨夜冻死了。你扶谢尔盖站起，替他托住女儿的腿。剩下的碎屑喂给灰犬；剪断锈铁丝后，它自己跟上了你们。",
				"toast_en": "You put the rye bread in Sergey's hand. He does not eat; he only holds Maria closer. You record that Sergey is alive and Maria froze to death last night. You help him stand and support his daughter's legs. The wolfdog eats the crumbs; once freed from the wire, it chooses to follow."},
			{"zh": "不帮谢尔盖，低头搬你的箱子", "en": "Leave Sergey behind and keep hauling crates.",
				"d_zh": "不获得灰烬 · 谢尔盖仍抱着玛丽亚留在冷库", "d_en": "Ash does not join · Sergey stays in the cold store holding Maria",
				"cls": "",
				"ops": [["add", "scrap", 2]],
				"after_mate": "",
				"toast_zh": "你低头推车，没有帮谢尔盖，也没有喂那只灰犬。谢尔盖还抱着玛丽亚跪在三号柱后。灰犬留在收发亭旁，颈上的旧伤还在；它没有跟上。",
				"toast_en": "You keep hauling without helping Sergey or feeding the wolfdog. Sergey remains on his knees behind column three, holding Maria. The dog stays by the dispatch hut, its old neck wound still visible. It does not follow."},
		],
	},
	"yard": {
		"title_zh": "铁壳号的编组单", "title_en": "The Buran Consist",
		"lines": [
			{"w": "", "zh": "煤水塔被黑冰包裹的背阴处，一张被冻雪泡得发胀的油印编组单，像一块揭不掉的伤疤似的黏在调度箱铁皮背面：",
				"en": "In the water tower's shadow, a consist sheet rots against the back of a switch box:"},
			{"w": "", "mood": "intense", "zh": "【铁壳号 · 第 7 次特别运输 · 闷罐车厢 03 · 档案编号 0401—0576 · 终到：乌拉尔山线 · 销账点】",
				"en": "[BURAN · SPECIAL RUN 7 · BOXCAR 03 · FILES 0401–0576 · URALS LINE · CLOSURE POINT]"},
			{"w": "", "mood": "sad", "zh": "你的手指抖得几乎折不拢那张薄纸。拉娜的编号是 0420——不偏不倚，就像一颗被铁锤钉进棺木的钉子，死死夹在那串将死的数字中间。",
				"en": "You fold it into your inner pocket. Lana is 0420. She is inside that range."},
			{"w": "", "mood": "intense", "zh": "鞋跟碾碎冻雪。扎哈尔正往棉袄里塞的滤芯掉在地上；他看见你，脸色发白。远处巡逻灯朝这边扫来。",
				"en": "Your heel crunches the frozen snow. A filter slips from the coat Zakhar was stuffing it into. He sees you and goes pale as a patrol light swings this way."},
			{"w": "核算员扎哈尔", "mood": "sad", "zh": "别喊巡逻队。我叫扎哈尔。以前我替配给站登记每一袋粮，后来那本账上只剩空格。你不把这只滤芯的事报上去，我就跟你走，替你认废料、找补给。别把这当忠诚——我只是不想再挨饿。",
				"en": "Don't call the patrol. My name is Zakhar. I used to record every sack at the ration office; in the end, my ledger had only blanks. If you don't report this filter, I'll come with you and help identify salvage and find supplies. Don't call it loyalty. I just don't want to go hungry again."},
		],
		"choices": [
			{"zh": "不举报扎哈尔，收好编组单（+1 情报）", "en": "Do not report Zakhar; pocket the consist (+1 Intel)",
				"d_zh": "主线推进", "d_en": "Story lead", "cls": "good",
				"ops": [["add", "intel", 1], ["mate", "zakhar"]],
				"after_mate": "",
				"toast_zh": "你没有把那只滤芯交给巡逻队。扎哈尔扯下蓝臂章，把扩音器塞进棉袄，跟上了你。那张编组单隔着衬衣贴在肋骨上：0420 在第三节里等着你。",
				"toast_en": "You do not turn Zakhar in over the filter. He tears off his blue armband, hides the loudhailer under his coat and follows. The consist presses against your ribs: 0420 is waiting in the third car."},
		],
	},
	"canteen": {
		"title_zh": "锁骨里的砍骨刀", "title_en": "The Cleaver in the Collarbone",
		"lines": [
			{"w": "", "zh": "后厨杂物间的朽木门轰然炸裂！炊事员的独子瓦西里在 40℃ 高烧的狂乱谵妄里扑了出来，那双原本憨厚的眼睛里，此刻只剩下一片令人胆寒的紫黑血翳。",
				"en": "The pantry door explodes. Vasily, the cook's son, comes out in 40°C delirium, sclera black-purple."},
			{"w": "", "zh": "后背已经抵死了冰冷的备餐铁台，退无可退。你在令人窒息的腥气里胡乱摸索，五指猛地攥住了油腻砧板上那把沉重的宽背砍骨刀。",
				"en": "Cornered against the prep table, your hand finds the heavy-backed cleaver in the block."},
			{"w": "费奥多尔老爹", "mood": "intense", "zh": "……阿廖沙！别下手啊！我的瓦西里是个好孩子，他昨天夜里还冒着暴风雪给四楼瘫在床上的老工友送黑麦饼啊——！",
				"en": "…Alyosha! He was delivering bread to the fourth floor yesterday!"},
		],
		"choices": [
			{"zh": "进入后厨，保护自己并制住瓦西里", "en": "Enter the kitchen, defend yourself and stop Vasily",
				"d_zh": "自卫击杀，不记划痕", "d_en": "Self-defence · no tally stroke", "cls": "",
				"ops": [["flag", "ptsd"], ["flag", "vasily"], ["add", "blade", 1], ["conscience", -4]],
				"after_mate": "",
				"toast_zh": "你推开后厨的门。费奥多尔守在瓦西里身边；刀架上的宽背砍骨刀已被你取下。",
				"toast_en": "You enter the kitchen. Fyodor stays beside Vasily; the heavy cleaver is no longer in its block."},
		],
	},
	"market": {
		"title_zh": "黑市与老轨伊万", "title_en": "The Black Market and Old Ivan",
		"lines": [
			{"w": "", "zh": "黑市低矮漏风的铁皮棚下，在这条西伯利亚死线上跑了整整二十年专列的老列车长吐掉嘴里的劣质烟蒂，带着一身煤油与劣酒的寒气，把一张浸透机油的路线纸重重拍在你的胸口上。",
				"en": "Under the market's tin awning, the conductor who ran Siberian trains for twenty years spits out his cigarette and slaps an oil-paper note on your chest."},
			{"w": "", "zh": "> 灰烬同行", "en": "Ash present"},
			{"w": "", "zh": "> 灰烬缺席", "en": "Ash absent"},
			{"w": "老轨伊万", "mood": "intense",
				"zh": "小子，疗养所是写给家属看的。铁壳号要去鹰嘴崖 3 号废弃矿坑。一百七十六个退了烧的人，等着被封在里面销账。几点发车，西站调度室的红章令上才有。",
				"en": "Kid, the sanatorium is what they tell the families. The Buran is headed to the abandoned Pit No. 3 at Eagle's Crag. A hundred and seventy-six people whose fevers broke. They plan to seal them in. For the time, look for the red-stamped order at West Station."},
		],
		"choices": [
			{"zh": "C1 公平交易：付 2 废钢买路线（中立）", "en": "C1 Fair trade: pay 2 Scrap for the route",
				"d_zh": "情报 +1 · 地图标记旧信号检修室", "d_en": "Intel +1 · mark the Old Signal Workshop on the market map",
				"cls": "good",
				"ops": [["take", "scrap", 2], ["add", "intel", 1], ["flag", "broadcast_signal"]],
				"after_mate": "",
				"toast_zh": "伊万收下废钢，在黑市地图上圈出东侧棚户巷的旧信号检修室。清杀队监听组正追查 4.17 MHz 的短波；他说，发报的人藏在那一带。",
				"toast_en": "Ivan takes the scrap and circles the Old Signal Workshop in the market's eastern shanty lane. OSK is tracking a 4.17 MHz transmission; he says its sender is hiding nearby."},
			{"zh": "C3 倾囊相助：把抗生素分给这里冻伤的人（良知▲）",
				"en": "C3 Give everything: hand out your antibiotics",
				"d_zh": "良知 ▲▲ · 伊万入队 · 地图标记旧信号检修室", "d_en": "Conscience ▲▲ · Ivan joins · mark the Old Signal Workshop on the market map",
				"cls": "good",
				"ops": [["take", "abx", 1], ["conscience", 10], ["flag", "broadcast_signal"], ["mate", "ivan"]],
				"after_mate": "ivan",
				"toast_zh": "看着你把救命的药塞进冻烂脚趾的人手里，伊万把一只烤热的厚帆布手套塞进你怀里。他又在黑市地图上圈出东侧棚户巷的旧信号检修室：清杀队正追着 4.17 MHz 的短波搜人。",
				"toast_en": "Old Ivan joins your crew, gives you a warmed canvas glove, and circles the Old Signal Workshop on the market map. OSK is searching for the 4.17 MHz transmission."},
			{"zh": "C2 背叛：趁他引开哨兵，锁死铁门拿走磁卡（良知▼·卌+1）",
				"en": "C2 Betray: lock the door and take the keycard",
				"d_zh": "物资暴涨 · 卌 +1", "d_en": "Huge haul · tally +1", "cls": "bad",
				"ops": [["add", "abx", 2], ["add", "scrap", 3], ["add", "dial", 1],
					["tally", 1], ["conscience", -14], ["flag", "broadcast_signal"], ["flag", "betrayed"]],
				"after_mate": "",
				"toast_zh": "沉重的铁门被你从外头死死落了锁。门后先是一声难以置信的闷哼，紧接着是微声步枪短促得像踩碎冰碴似的点射声。你的背包被抢来的物资撑得满满当当，可你的灵魂却在日志背面多了一道洗不掉的血痕。",
				"toast_en": "The door shuts behind you. The shots are very short."},
		],
	},
	"market_refuge": {
		"title_zh": "一夜的栖身处", "title_en": "A Place for One Night",
		"lines": [
			{"w": "阿列克谢", "mood": "sad",
				"zh": "废信号室的门在身后合上。炉子没烧起来，桌上只有一台还能收到微弱短波的旧电台。至少这里没有巡逻靴声。",
				"en": "The abandoned signal room door shuts behind him. The stove is cold; an old shortwave set on the table still catches a faint signal. At least there are no patrol boots here."},
			{"w": "老轨伊万", "mood": "calm",
				"zh": "别把这儿当家，阿廖沙。就当一段临时站台。等你缓过来，再回 602 把该带的东西拿上。",
				"en": "Don't call this home, Alyosha. Think of it as a temporary platform. When you can stand again, go back to 602 for what you need."},
			{"w": "阿列克谢", "mood": "intense",
				"zh": "我会回来。妈妈的围巾还在床边，拉娜的事也还没完。先活过今晚。",
				"en": "I'll come back. Mother's scarf is still by the bed. Lana's case is still open. First I need to get through tonight."},
		],
		"choices": [
			{"zh": "锁好门，在短波声里歇一会儿", "en": "Lock the door and rest to the shortwave",
				"d_zh": "临时栖身处已找到", "d_en": "Temporary refuge secured", "cls": "good",
				"ops": [["flag", "market_refuge_seen"]], "after_mate": "",
				"toast_zh": "黑市栖身处能暂时躲开清杀队。602 室仍保留为母亲的纪念地和物资据点。",
				"toast_en": "The black-market refuge can hide you from OSK for now. Room 602 remains your memorial and supply base."},
		],
	},
	"broadcast": {
		"title_zh": "4.17 MHz：旧信号检修室", "title_en": "4.17 MHz: The Old Signal Workshop",
		"file": "0666-B",
		"lines": [
			{"w": "", "mood": "calm", "zh": "你按伊万圈在黑市地图上的位置，找到东侧棚户巷的旧信号检修室。4.17 MHz 的发射机刚被关掉，桌上压着松林庄园的排污管路线图。",
				"en": "You follow Ivan's mark on the market map to the Old Signal Workshop in the eastern shanty lane. Its 4.17 MHz transmitter has just gone quiet; a drainage plan of Pine Manor lies on the desk."},
			{"w": "叶莲娜", "mood": "calm", "zh": "我播了很多次。终于有人回话，我却先把发射机关了。我父亲把账本和第三节的记录锁在庄园里。排污管格栅松了，我带你进去。",
				"en": "I've sent the message many times. When someone finally answered, I shut the transmitter off first. My father has the ledgers and Boxcar Three's records locked in the manor. The drainage grate is loose. I'll take you in."},
			{"w": "阿列克谢", "mood": "calm", "zh": "你知道这会让你失去什么吗？",
				"en": "Do you know what this will cost you?"},
			{"w": "叶莲娜", "mood": "intense", "zh": "知道。先把门打开，出去以后再算。",
				"en": "I do. Open the door first. We can count the cost after we get out."},
		],
		"choices": [
			{"zh": "带叶莲娜同行，按她的路线进入松林庄园", "en": "Take Yelena with you and follow her route into Pine Manor",
				"d_zh": "叶莲娜入队 · 解锁松林庄园", "d_en": "Yelena joins · Pine Manor unlocked", "cls": "good",
				"ops": [["mate", "yelena"], ["flag", "manor_tip"]],
				"after_mate": "yelena",
				"toast_zh": "叶莲娜把频率表和排污路线交给你，背起自己的监听设备，跟你一起离开信号室。松林庄园的路线现在开放。",
				"toast_en": "Yelena gives you the frequency sheet and drainage route, shoulders her listening gear, and leaves with you. Pine Manor is now unlocked."},
			{"zh": "只记下排污路线，不带叶莲娜同行", "en": "Copy the drainage route but leave Yelena behind",
				"d_zh": "解锁松林庄园 · 叶莲娜不入队", "d_en": "Pine Manor unlocked · Yelena stays behind", "cls": "",
				"ops": [["flag", "manor_tip"]],
				"after_mate": "",
				"toast_zh": "你记下排污管路线，没有接过她的监听设备。叶莲娜留在信号室，松林庄园的入口已经找到。",
				"toast_en": "You copy the drainage route but leave her listening gear. Yelena stays behind; the manor entrance is found."},
		],
	},
	"sanitarium": {
		"title_zh": "0419 号在呼吸", "title_en": "0419 Is Breathing",
		"lines": [
			{"w": "", "zh": "地底最深处那间结满白霜的钢筋铁笼前，一个瘦得只剩一把骨头的年轻姑娘，正用两根磨断了扣眼的旧皮带，将自己的一双手腕死死勒在铁架床的栏杆上，勒得皮肉翻卷、深可见骨。",
				"en": "At the deepest cage, a young woman has belted her own wrists to the bed frame with two old straps."},
			{"w": "", "zh": "「灰烬」安静地走上前，摇着尾巴，把温热湿润的鼻尖轻轻贴了贴她布满脱落鳞屑的手背。姑娘剧烈地颤栗了一下，缓缓抬起头——她眼白里的紫黑充血已经完全退净，那双深陷的眸子里闪烁着受尽苦难后刀锋般清醒的光。",
				"en": "Ash walks up, tail low, and touches the back of her hand with a wet nose. The girl looks up — the blood has receded from her eyes. She is fully awake."},
			{"w": "安娜（0419）", "mood": "intense", "zh": "昨晚装车前，她让我再看一眼体温计。三十六度八。她手背的鳞都掉了，还隔着铁网把半片阿司匹林给我。她说你会来接她。",
				"en": "Before they loaded us last night, she made me look at the thermometer again. Thirty-six point eight. The scales were gone. She passed me half an aspirin through the wire. She said you'd come for her."},
		],
		"choices": [
			{"zh": "撬开铁笼，带她们走（消耗 1 份救援药品）", "en": "Pry the cage. Bring them out. (-1 medical)",
				"d_zh": "安娜 + 古丽娅 入队 · 解锁西站调车场", "d_en": "Anna + Dr. Gulya join · unlocks the marshalling yard",
				"cls": "good",
				"ops": [["mate", "anna"], ["mate", "gulya"], ["conscience", 6],
					["flag", "lana_car3"]],
				"after_mate": "",
				"toast_zh": "你用撬棍崩开了生锈的笼锁，替她解开了嵌进肉里的皮带。安娜（0419）与古丽娅医师搀扶着跟上了你，铁笼门轴在极夜的风雪里发出一声长长的、如释重负的悲鸣。",
				"toast_en": "Anna (0419) and Dr. Gulya join. The cage hinge screams in the snow."},
		],
	},
	"manor": {
		"title_zh": "焦油黑雪", "title_en": "Tar-Black Snow",
		"lines": [
			{"w": "", "zh": "一墙之隔，墙外是零下三十五度冻死骨头的苦寒地狱，墙里却是二十六度暖风熏人的特权天堂。履带叉车正轰鸣着，把一托盘又一托盘仅仅因为「距离保质期还有十五天」的谷饲牛排、黄油，连同你母亲救命的 409 批瑞士腹透液，整铲整铲地推进 2000℃ 的工业焚化炉！",
				"en": "-35°C outside the wall, 26°C inside. A forklift shoves beef, butter and Batch-409 dialysis fluid — \"fifteen days from expiry\" — into a 2000°C furnace."},
			{"w": "", "zh": "高耸的烟囱向着上风口喷吐出浓黑的脂臭油烟，混着鹅毛大雪飘向下风口两公里外的工人筒子楼。原来这就是落满全城窗台的「焦油黑雪」——饿极了的孩子闻着有烤肉的焦香，抓一把塞进嘴里，嚼碎的却全是烧化了的塑料包装袋与黑油垢！",
				"en": "The stack vomits black smoke into the snow and drifts two kilometres downwind to the workers' blocks. That is the tar-black snow: it smells like roast fat and tastes like burnt plastic."},
			{"w": "", "mood": "sad", "zh": "办公室里没有酒池肉林。茹科夫专员面前摆着的，也是一碗和白区饥民相同的冷水泡霉黑麦；他眼窝深陷，像许多夜没有睡过。签署三号矿坑活埋令的那只手没有躲你的撬棍，只是平静地指向窗外：「你以为我烧掉腹透液是因为贪婪？三十箱药，三百个病人。发下去，二十四座工人楼今夜就会拿菜刀互相开门。人类承受不起只有十分之一的人能活的自由。」",
				"en": "Zhukov's desk holds the same mouldy rye and cold water as the workers' canteen. He does not flinch from your crowbar: thirty crates, three hundred patients; distribution would mean a knife in every hallway by midnight."},
			{"w": "", "mood": "intense", "zh": "他低头喝了一口那碗霉水，仿佛在替全城领受圣餐：「他们也不能知道灰鳞病会自愈。知道了，过去每一张处决单都会变成他们亲手签的罪。只有电传机亮着绿灯，只有他们相信三号车厢里全是怪物，良民才睡得着。我把牛排烧成灰，把活人填进矿坑——是我替这四万个软弱的人背起下地狱的十字架。你去广播吧，阿列克谢。门一开，他们第一个撕碎的，也许不是我和我的台账，而是那个逼他们看见真相的你。」你的撬棍仍举在半空，可你忽然分不清，自己准备砸碎的是他的谎言，还是全城赖以活命的梦。",
				"en": "He drinks the mouldy water like communion. If the cured are human, every citizen becomes an accomplice; if they are monsters, the city can sleep. He calls the furnace his cross, and warns that the crowd may tear apart the witness before the executioner."},
			{"w": "", "zh": "你摸了摸相机。要拍清楚销毁记录，就得走到进料口。",
				"en": "You check the camera. To get a clear photograph of the ledger, you will need to reach the feed chute."},
		],
		"choices": [
			{"zh": "留下台账照片，带走 409 批透析液", "en": "Keep the ledger photograph and take Batch-409 fluid.",
				"d_zh": "照片能证明销毁记录；透析液能带回 602。地下室的人暂时留在门后。", "d_en": "The photograph can prove the destruction records; the fluid can return to Room 602. The people in the cellar remain behind for now.",
				"cls": "good",
				"ops": [["flag", "manor_plan_evidence"]],
				"after_mate": "",
				"toast_zh": "你把相机握紧。先留下能对上账本的证据，再带透析液离开。",
				"toast_en": "You hold on to the camera. First preserve evidence that can be checked against the ledger, then take the fluid out."},
			{"zh": "把老谢苗的藏身点交给茹科夫，换取配给", "en": "Give Zhukov old Semyon's hiding place in exchange for a ration allocation.",
				"d_zh": "茹科夫会兑现一袋 409 批药；老谢苗的位置也会被写进他的名单。", "d_en": "Zhukov will issue one bag of Batch-409 fluid; old Semyon's location will go into his ledger.",
				"cls": "bad",
				"ops": [["flag", "manor_plan_trade"]],
				"after_mate": "",
				"toast_zh": "你接过一张空白配给凭条。老谢苗的藏身处还没有写上去。",
				"toast_en": "You take a blank ration slip. Old Semyon's hiding place is not written on it yet."},
			{"zh": "趁对峙打开地下室，让工人先走", "en": "Open the cellar during the confrontation and let the workers leave first.",
				"d_zh": "地下室的人会先撤出庄园；你放弃拍下焚毁台账。", "d_en": "The people in the cellar will leave the estate first; you give up the furnace-ledger photograph.",
				"cls": "good",
				"ops": [["flag", "manor_plan_release"]],
				"after_mate": "",
				"toast_zh": "地下室的敲门声没有停。你记下了门禁锁盒的位置。",
				"toast_en": "The cellar knocking continues. You note the position of the access lock box."},
		],
	},
	"marshalling": {
		"title_zh": "十一点的发车令", "title_en": "The 23:00 Dispatch Order",
		"lines": [
			{"w": "", "zh": "西站调度室外的防寒铁皮板上，孤零零地钉着一张还没来得及撕毁的绝密发车令，上面内务部的红章新鲜得发黏，像一滩刚刚凝固的血：",
				"en": "A dispatch order is still pinned to the board outside the control room, the red stamp still tacky."},
			{"w": "", "zh": "【特别运输指令 · 严禁悬挂车次牌 · 发车时刻：23:00 · 行车区间：鹰嘴崖死线 · 第三节车厢核载：176 人 · 死令：实毁数与账面数必须绝对闭合】",
				"en": "[SPECIAL RUN · NO TRAIN NUMBER · 23:00 · EAGLE'S CRAG LINE · BOXCAR 3 · 176 PERSONS · PHYSICAL COUNT MUST EQUAL LEDGER]"},
			{"w": "", "zh": "你拍下那个鲜红的印鉴。报废守车的工具箱底躺着一支拆开的旧莫辛纳甘。枪托裂了，枪机抹着黄油。你把它装好；枪膛里还剩三发。",
				"en": "You photograph the fresh red stamp. At the bottom of the dead brake van's toolbox lies a disassembled Mosin–Nagant. The stock is split, and the bolt is greased. You fit it together; three rounds remain."},
		],
		"choices": [
			{"zh": "带走莫辛纳甘，抄下车次时刻", "en": "Take the Mosin–Nagant and copy the timetable",
				"d_zh": "莫辛纳甘入手 · 情报 +1 · 终局预告", "d_en": "Mosin–Nagant acquired · Intel +1 · endgame revealed",
				"cls": "good",
				"ops": [["add", "intel", 1], ["flag", "endgame_known"], ["weapon", "mosin"]],
				"after_mate": "",
				"toast_zh": "红章下面是 23:00。你把时刻抄在袖口，把莫辛纳甘背上肩。鹰嘴崖的路已经找到了。",
				"toast_en": "Beneath the red stamp: 23:00. You copy the time onto your cuff and sling the Mosin–Nagant over your shoulder. The road to Eagle's Crag is marked."},
		],
	},
	"pasha_watchtower": {
		"title_zh": "假人哨塔与新兵帕沙", "title_en": "The Dummy Watchtower and the Rookie Pasha",
		"file": "1-4",
		"lines": [
			{"w": "阿列克谢", "mood": "calm",
				"zh": "西站调车场的假人哨塔下，一个年轻新兵烧得发抖。探照灯还在转，他手里的体温计停在三十九度二。",
				"en": "Beneath the dummy watchtower at the West Yard, a young conscript shakes with fever. The searchlight still turns; his thermometer reads 39.2."},
			{"w": "帕沙", "mood": "sad",
				"zh": "大哥……你有退烧药吗？明早督察队要量体温。过了三十八度五，挂上哨塔的就会是我。",
				"en": "Brother... do you have anything for a fever? The inspectors take temperatures at dawn. Above 38.5, they will hang me from the tower."},
			{"w": "阿列克谢", "mood": "calm",
				"zh": "你是清杀队的人。可你现在只是个发着烧、想回家的孩子。",
				"en": "You wear an OSK coat. But right now you are only a feverish boy who wants to go home."},
		],
		"choices": [
			{"zh": "分给帕沙一片阿司匹林", "en": "Give Pasha one aspirin",
				"d_zh": "阿司匹林 −1 · 良知 +7 · 帕沙记住了你", "d_en": "Aspirin −1 · Conscience +7 · Pasha remembers you", "cls": "good",
				"ops": [["take", "asp", 1], ["conscience", 7], ["flag", "pasha_survived_to_crag"]], "after_mate": "",
				"toast_zh": "帕沙吞下药片，体温开始往下走。他答应明早把探照灯抬向天顶。",
				"toast_en": "Pasha swallows the tablet and his fever begins to break. He promises to aim the searchlight skyward at dawn."},
			{"zh": "贴墙绕行，把他的哭声留给黑暗", "en": "Slip past and leave his crying to the dark",
				"d_zh": "良知 −2 · 帕沙没有获救", "d_en": "Conscience −2 · Pasha is not saved", "cls": "",
				"ops": [["conscience", -2]], "after_mate": "",
				"toast_zh": "你退回阴影里。换岗的脚步声走近，随后响起一声短促的枪声。",
				"toast_en": "You retreat into the shadows. The changing patrol approaches, followed by one short gunshot."},
			{"zh": "夺走他的补给", "en": "Take his supplies",
				"d_zh": "罐头 +1 · 废料 +1 · 良知 −10 · 卌 +1", "d_en": "Tin +1 · Scrap +1 · Conscience −10 · one stroke", "cls": "bad",
				"ops": [["add", "can", 1], ["add", "scrap", 1], ["conscience", -10], ["tally", 1], ["flag", "pasha_robbed"]], "after_mate": "",
				"toast_zh": "你把帕沙按进雪里：“内务部的狗不值得救。你替他们守塔，也算帮凶。”你搜走他仅有的口粮，工作日志背面多了一道划痕。",
				"toast_en": "You force Pasha into the snow. “OSK dogs aren't worth saving. You guard their tower; you're complicit too.” You take his last ration. Another stroke marks the back of the logbook."},
		],
	},
	"station_buran_yard": {
		"title_zh": "底单没有销账", "title_en": "The Handover Copy Was Never Closed",
		"lines": [
			{"w": "老轨伊万", "zh": "这儿的表格只写了发车，没有写到站。铁壳号的车尾留着一份交接底单——不盖销账章，就不能说车里的人已经死了。",
				"en": "These forms record the departure, not the arrival. A handover copy remains by the Buran's rear cars. Without a closure stamp, nobody can claim the people aboard are dead."},
			{"w": "阿列克谢", "zh": "那就把底单带到鹰嘴崖。今晚不再让一串数字替我回答。",
				"en": "Then we take the copy to Eagle's Crag. Tonight I will not let a row of numbers answer for me."},
		],
		"choices": [
			{"zh": "先去检修柜查交接底单", "en": "Search the maintenance locker for the handover copy",
				"d_zh": "搜查底单并返回后开放鹰嘴崖", "d_en": "Search the locker and return to open the Crag route", "cls": "good",
				"ops": [], "after_mate": "",
				"toast_zh": "底单还在检修柜里。你记下位置，准备去抄。",
				"toast_en": "Find the copy in the dispatch locker, then bring the route back."},
		],
	},
	"eagle_beak_cliff": {
		"title_zh": "第三节车厢", "title_en": "Boxcar Three",
		"lines": [
			{"w": "阿列克谢", "zh": "鹰嘴崖的车轮停了。莫辛纳甘背好，先找到第三节车厢，把门打开。",
				"en": "The wheels have stopped at Eagle's Crag. The Mosin is slung and ready. Find Boxcar Three and open it."},
			{"w": "", "mood": "intense", "zh": "门后还有人在敲。崖顶的灯正往这边扫。",
				"en": "Someone is still knocking from inside. The ridge light is sweeping this way."},
		],
		"choices": [
			{"zh": "沿检修线靠近第三节车厢", "en": "Follow the maintenance line to Boxcar Three",
				"d_zh": "先打开车门，再决定带谁走。", "d_en": "Open the car first, then decide who to take.", "cls": "good",
				"ops": [], "after_mate": "",
				"toast_zh": "你沿检修线走向车尾。门后的敲击声停了一下，又响起来。",
				"toast_en": "You follow the maintenance line toward the rear cars. The knocking pauses, then starts again."},
		],
	},
	"broadcast_tower_302": {
		"title_zh": "302 台开播", "title_en": "302 Goes on Air",
		"lines": [
			{"w": "叶莲娜", "zh": "把底单和庄园照片都接进播音台。别只念数字——说出他们的名字。",
				"en": "Feed the dispatch copy and the Manor photographs into the board. Do not read only numbers. Say their names."},
			{"w": "阿列克谢", "zh": "名字念出去，家属就知道该找谁。清杀队也会听见。",
				"en": "Once the names are aired, families will know where to look. OSK will hear them too."},
			{"w": "拉娜", "zh": "哥……如果塔门守不住呢？", "en": "Alyosha… what if the door gives?"},
			{"w": "帕维尔", "zh": "那就让发射机多响一分钟。够全城听见，就够了。",
				"en": "Then keep the transmitter alive for one more minute. If the city hears it, that is enough."},
		],
		"choices": [
			{"zh": "完整播出证词和幸存者名单", "en": "Broadcast the testimony and every survivor's name",
				"d_zh": "守住发射机 · 良知 +5", "d_en": "Hold the transmitter · Conscience +5", "cls": "good",
				"ops": [["flag", "broadcast_plan"], ["flag", "broadcast_names"]], "after_mate": "",
				"toast_zh": "你合上发射机总闸。守住南门，直到名单传完。",
				"toast_en": "You bring the transmitter online. Hold the south gate until the list goes through."},
			{"zh": "只播罪证，切断个人姓名", "en": "Broadcast the evidence, omit the names",
				"d_zh": "守住发射机 · 卌 +1", "d_en": "Hold the transmitter · one stroke", "cls": "bad",
				"ops": [["flag", "broadcast_plan"], ["flag", "broadcast_omit_names"]], "after_mate": "",
				"toast_zh": "你决定只播照片和档案编号。到播音台后，等证据发完再走。",
				"toast_en": "You decide to air only the photographs and file numbers. Stay at the desk until transmission is complete."},
		],
	},
}

# 清杀队战斗短对白：警告 → 追杀 → 阵亡；execute 为玩家被击毙前的处决短句。
# 与 STORY 分表存放，避免战斗事件反复触发时把七段主线剧情重新打开。
const OSK_BARKS := {
	"warning": {
		"speaker_zh": "清杀队 · 警戒", "speaker_en": "OSK · Suspicious", "mood": "calm",
		"lines": [
			{"zh": "阴影里是谁？滚到探照灯底下来，把印鉴卡举过头顶！", "en": "Who is there? Step into the light. Papers, now."},
			{"zh": "不准动！手放在光柱里，别让我提醒第二遍。", "en": "Do not move. Keep your hands where I can see them."},
			{"zh": "宵禁封锁区。转过身，面朝铁墙慢慢退过来！", "en": "This sector is sealed. Turn around and approach slowly."},
		],
	},
	"chase": {
		"speaker_zh": "清杀队 · 追杀", "speaker_en": "OSK · Pursuit", "mood": "intense",
		"lines": [
			{"zh": "是夜潜者！焊死前头路口，绝不能让他钻回居住区！", "en": "Target spotted! Seal the junction. Do not let him reach the blocks!"},
			{"zh": "他插翅难逃！二号从涵洞包抄，探照灯死死钉住他！", "en": "He will not escape. Two, flank him. Keep the light on him!"},
			{"zh": "站住！再往前一步，按灰鳞狂暴者就地销账！", "en": "Halt! Run again and we fire!"},
		],
	},
	"death": {
		"speaker_zh": "清杀队 · 阵亡", "speaker_en": "OSK · Down", "mood": "death",
		"lines": [
			{"zh": "三号中弹……探照灯……别让光灭了……黑……", "en": "Three is hit... the light... do not let it go out..."},
			{"zh": "电传机……还亮着吗……替我划掉……编号……", "en": "Is the radio... still on... tell them..."},
			{"zh": "面具碎了……好冷……报告督察……活人还在……", "en": "I cannot see... report... the target is still..."},
		],
	},
	"execute": {
		"speaker_zh": "清杀队 · 目标清除", "speaker_en": "OSK · Target Down", "mood": "intense",
		"lines": [
			{"zh": "目标已物理清零。核对档案号，恢复灯火封锁。", "en": "Target down. Verify the file number. Restore the cordon."},
			{"zh": "停止射击。实毁数加一，写进午夜交接底单。", "en": "Cease pursuit. Enter the scene in the handover log."},
		],
	},
}

# 终局共同余响：帕沙的圣愚行为不改变结局判定，只追问救人与尊严是否必须有利可图。
const PASHA_EPILOGUE_ZH := "鹰嘴崖谷底，十八岁的清杀队新兵帕沙在崖顶反戈，替你和拉娜挡下督察队的机枪，随后顺着雪坡滚到一具从闷罐车厢摔出的无名女尸旁。他知道自己快死了，却仍用满是血的手解那件铅灰色防化服，执意把厚重的衣服套在早已冻僵的女人身上：「大哥……帮我把扣子系上……她穿着单衣，雪太大了……督察官说防化服是公家财产，少一件要枪毙……可她也是个人啊，不能光着身子见上帝……」他的最后一息没有救活任何人，也没有改变一张台账。可在整座城都计算一件衣服能换几发子弹时，这个连字也认不全的少年偏要把最后一寸温暖送给死人；正是这毫无用处的举动，使所有精明的生存账忽然显得比死亡更加贫穷。"

const PASHA_EPILOGUE_EN := "At Eagle's Crag, eighteen-year-old Pasha turns his rifle on the inspectors and takes their fire for you and Lana. Dying beside a nameless woman thrown from the boxcar, he struggles to pull off his state-issued protective suit and dress her frozen body: she is a person too, and cannot meet God half naked. His last act saves no one and changes no ledger; its useless mercy makes every careful calculation of survival suddenly look poorer than death."

# ============================================================================
# TEXT — UI 文案
# ============================================================================
const TEXT := {
	"zh": {
		"title": "《Z年纪事：凛冬铁轨》", "subtitle": "探索循环 DEMO · Godot 4 移植版",
		"tagline": "在诺沃斯克-17，电传机的绿灯证明配给已经抵达，档案上的划线证明一个人从未活过。",
		"start": "进入 602 室（开始）", "help": "操作说明", "logbook": "工作日志",
		"base_title": "据点 · 第3居住区 赫鲁晓夫楼 602 室",
		"base_sub": "透析机的低鸣替母亲数着剩下的时间。你白天替她换液，夜里翻过锅炉房气窗；每次回来，都要重新决定自己还是不是自己。",
		"map_title": "诺沃斯克-17 · 夜潜目标选择",
		"map_sub": "每夜只能去一个地方。你带走的不只是物资，也可能是某个人的最后一口气；先想清楚带谁、带什么，以及准备把谁留在黑暗里。",
		"back_base": "返回 602 室", "to_map": "前往夜潜地图",
		"sleep": "白昼：照顾母亲 / 休息到下一夜",
		"next_day": "回到 602 室（进入第二天）",
		"status": "状态", "party": "出战伙伴（每夜 1 名）", "story": "主线索记事板",
		"stash": "库存 / 储物", "weapons": "武器架 · 收集度决定火力",
		"mother": "卡佳妈妈 · 腹透液", "temp": "核心体温", "conscience": "良知",
		"tally": "卌 划痕", "truth": "真相存活", "day": "第 %d 天",
		"sortie": "携带", "depart": "出发（夜潜）", "danger": "危险度", "loot": "物资提示",
		"need": "需求", "time": "耗时", "state": "状态",
		"unexplored": "未踏足", "scouted": "已踏足", "story_tag": "主线", "solo": "独自行动",
		"extracted": "撤离成功", "downed": "重伤倒地 · 被拖回 602 室", "dawn": "天亮了 · 强行撤回",
		"abort": "放弃夜潜", "hp": "健康", "stam": "体力", "bpm": "心率", "warmth": "体温",
		"search": "搜刮中…", "open_door": "卡住这扇门", "extract_hint": "撤离点",
		"bag": "背包", "wpn": "武器", "mini": "小地图", "pack_full": "背包满了",
		"unlocked": "已解锁地点", "names": "日志背面的真名", "events": "事件记录",
		"objective": "当前目标", "haul": "带回的物资", "this_run": "本次记录",
		"events_report": "事件", "rack": "武器架更新", "back_page": "《双面工作日志》背面",
		"containers": "容器余量", "depart_ok": "出发（夜潜）", "locked": "未解锁",
		"night": "夜", "left": "剩余", "game_over": "终局 · 诺沃斯克-17",
		"ending_preview": "终局预演", "restart": "重新开始",
		"loaded": "已携带", "stock": "库存", "mate_none": "不带伙伴",
		"raid_help": "WASD 移动 · 鼠标定向 · Ctrl 蹲伏 · Shift 冲刺 · 左键/Space 攻击 · 按住 E 搜刮/撤离 · F 手电 · Q 处决 · Z 热水 · H 绷带 · G 扔罐 · R 装填 · 1-4 切武器 · T 改造 · Esc 暂停",
		"choice_a": "抉择 A · 你是否还承认他是人",
		"a1": "冒险喂他阿司匹林与温水，等他醒来", "a2": "贴墙绕行，把他的哭声留给黑暗", "a3": "一撬棍让他安静，再搜走他的罐头",
	},
	"en": {
		"title": "Year of Z: Iron Winter", "subtitle": "Exploration Loop DEMO · Godot 4 port",
		"tagline": "In Novorsk-17, a green teletype light proves the rations arrived; a stroke through a file number proves a person never lived.",
		"start": "Enter Room 602 (Start)", "help": "Controls", "logbook": "Logbook",
		"base_title": "Base · Khrushchyovka Block 3, Apt 602",
		"base_sub": "The dialysis machine counts the time Mother has left. By day you change her fluid; by night you climb through the boiler-room vent and ask what remains of you.",
		"map_title": "Novorsk-17 · Night Raid Target",
		"map_sub": "One location per night. You may carry back more than supplies—or leave someone's last breath behind. Choose who and what to bring, and whom to abandon.",
		"back_base": "Back to Room 602", "to_map": "Go to night map",
		"sleep": "Daytime: tend mother / rest until next night",
		"next_day": "Return to Room 602 (next day)",
		"status": "Status", "party": "Companion (1 per night)", "story": "Case Board",
		"stash": "Stash", "weapons": "Weapon Rack · firepower = what you found",
		"mother": "Mama Katya · Dialysis", "temp": "Core Temp", "conscience": "Conscience",
		"tally": "卌 Strokes", "truth": "Truth Alive", "day": "Day %d",
		"sortie": "Loadout", "depart": "Depart (Night Raid)", "danger": "Danger", "loot": "Spoils",
		"need": "Requires", "time": "Travel", "state": "State",
		"unexplored": "Unvisited", "scouted": "Scouted", "story_tag": "Story", "solo": "Go alone",
		"extracted": "EXTRACTED", "downed": "DOWNED · DRAGGED HOME", "dawn": "DAWN · FORCED RETREAT",
		"abort": "RAID ABORTED", "hp": "Health", "stam": "Stamina", "bpm": "BPM", "warmth": "Warmth",
		"search": "Searching…", "open_door": "Wedge this door", "extract_hint": "Extraction",
		"bag": "Pack", "wpn": "Weapon", "mini": "Map", "pack_full": "Pack is full",
		"unlocked": "Unlocked locations", "names": "Names on the back page", "events": "Event log",
		"objective": "Current objective", "haul": "Haul", "this_run": "This run",
		"events_report": "Events", "rack": "Weapon rack", "back_page": "Back page of the logbook",
		"containers": "Containers", "depart_ok": "Depart (Night Raid)", "locked": "Locked",
		"night": "Night", "left": "left", "game_over": "ENDING · NOVORSK-17",
		"ending_preview": "Ending preview", "restart": "Restart",
		"loaded": "Loaded", "stock": "stock", "mate_none": "Go alone",
		"raid_help": "WASD move · mouse aim · Ctrl crouch · Shift sprint · LMB/Space attack · hold E search/extract · F flashlight · Q execute · Z water · H bandage · G throw tin · R reload · 1-4 weapons · T mod · Esc pause",
		"choice_a": "CHOICE A · Do you still call him human?",
		"a1": "Risk aspirin and warm water; wait for him to wake", "a2": "Slip past and leave his crying to the dark", "a3": "Silence him with the crowbar, then take his tin",
	},
}

# 战利品分类的显示名
const CAT_NAMES := {
	"food": {"ic": "FOOD", "zh": "食物", "en": "Food"},
	"med": {"ic": "MED", "zh": "医疗", "en": "Medical"},
	"scrap": {"ic": "SCR", "zh": "废料", "en": "Scrap"},
	"intel": {"ic": "INT", "zh": "情报", "en": "Intel"},
	"warm": {"ic": "WARM", "zh": "取暖", "en": "Warmth"},
	"part": {"ic": "PART", "zh": "枪械零件", "en": "Gun parts"},
	"weapon": {"ic": "ARMS", "zh": "武器", "en": "Weapons"},
	"val": {"ic": "VAL", "zh": "值钱物", "en": "Valuables"},
}

# ============================================================================
# 查询工具（静态）
# ============================================================================
static func loc(id: String) -> Dictionary:
	for l in LOCS:
		if l["id"] == id:
			return l
	return {}

static func weapon(id: String) -> Dictionary:
	for w in WEAPONS:
		if w["id"] == id:
			return w
	return WEAPONS[0]

static func mate(id: String) -> Dictionary:
	for m in MATES:
		if m["id"] == id:
			return m
	return {}
