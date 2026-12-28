extends Node2D
## NightExplore.gd — 「夜间广轨货场」（L03 · yard）夜潜美术切片的总控。
##
## 与 Campaign.gd 的 _draw() 灰盒不同，这个场景是完整的节点化 2.5D 场景：
##   Ground（烘焙地面，light_mask=2）+ World（Y-sort 的道具 / 角色精灵）
##   + 2D 灯光（Ground 灯投影 / Objects 灯不投影）+ CanvasModulate 夜色 + 雪粒子 + 后处理。
## 玩法是 Exploration Demo 的子集：三方潜行（玩家 / 灰鳞狂暴者 / ОСК 清杀队）、手电、噪声、
## 扔罐头借刀杀人、搜刮、体温、撤离；外加回退半人的道德抉择（良知 / 卌 划痕，口径与 RaidSim 抉择 A 一致）。
## 物品与容器掉落表直接读 CampaignData，后续可以把本场景接进 CampaignSim 的夜潜阶段。
##
## 操作：WASD 移动 · 鼠标朝向 · Ctrl 蹲伏 · Shift 冲刺 · 长按 E 搜刮/撤离 · G 扔罐头
##       F 手电 · M 静音 · F5 重来（仅独立跑）· Esc 暂停菜单（继续 / 音量 / 放弃夜潜 / 退出）
##       叶莲娜伙伴：C 命令最近可见 OSK 停步 8 秒（冷却 25 秒）；扎哈尔伙伴：V 抢商人/半人物资，尸体额外 +1
##       靠近半人按 E → 抉择面板：1 喂药退烧 / 2 绕开 / 3 撬棍灭口 / Esc 先不决定
##
## P1.5 天亮：战役里 cfg.night 是这一夜的秒数，最后 DAWN_WINDOW（20%）开始「天色渐变」——
##      后处理 dawn 参数抬曝光 / 退冷调 / 化霜，CanvasModulate 由夜青转黎明清灰，风雪变薄，
##      远处一声调车汽笛；到点按 dawn 结束（背包保留一半、生命 −22，由 CampaignSim.finish_raid 结）。
## P2.5 声音：NightSfx 程序化合成 + AudioStreamPlayer2D 定位；emit_noise() 的声纹同时是真声音，
##      清杀兵的面具呼吸挂在兵身上（4 米内可闻），紧张度驱动心跳。
## 手感：受伤 / 枪声 / 扑咬 / 警报 / 结局都往 shake 里加创伤量，镜头按 shake² 抖动并轻微推镜。

const Data := preload("res://scripts/CampaignData.gd")
const SfxScript := preload("res://scripts/night/NightSfx.gd")
const Beats := preload("res://scripts/night/LevelBeats.gd")
const Arsenal := preload("res://scripts/night/Arsenal.gd")
const Zones := preload("res://scripts/night/NightZones.gd")
const TEX_GLOW := preload("res://art/50_vfx/VFX_Light_Radial_Soft.png")
const TEX_BLOOD := preload("res://art/50_vfx/VFX_Blood_Mist.png")
const MonumentsScript := preload("res://scripts/night/NightMonuments.gd")
const OSK_CONCEPT_PORTRAIT := preload("res://art/10_characters/portraits/PRT_OSK_Concept.png")
const TEX_SPARK := preload("res://art/50_vfx/VFX_Impact_Spark.png")
const SovietUI := preload("res://scripts/ui/SovietUI.gd")
const SovietMeter := preload("res://scripts/ui/SovietMeter.gd")
const SovietChrome := preload("res://scripts/ui/SovietChrome.gd")
const SovietStarMeter := preload("res://scripts/ui/SovietStarMeter.gd")
const PauseMenuScript := preload("res://scripts/ui/PauseMenu.gd")
const NavGridScript := preload("res://scripts/night/NavGrid.gd")
const NightMiniMapScript := preload("res://scripts/night/NightMiniMap.gd")
const NightCoachScript := preload("res://scripts/night/NightCoach.gd")
const StorySlidesScript := preload("res://scripts/ui/StorySlides.gd")
const CutsceneData := preload("res://scripts/data/CutsceneData.gd")
const RaidResultScript := preload("res://scripts/raid/RaidResult.gd")
## 夜潜真正结束的状态；只有这些能回战役结算（cutscene / interaction / modding 不算）。
const END_STATES := ["extracted", "dawn", "downed", "frozen", "abort"]

const MAP_ART_DIRS := {
	"yard": "Yard", "marshalling": "Marshalling", "manor": "Manor",
	"mine": "MineNo3", "market": "Market", "coldstore": "Coldstore",
	"canteen": "Canteen", "sanitarium": "Sanitarium", "boiler": "Boiler",
	"underpass": "Underpass", "greenhouse": "Greenhouse", "archive": "Archive",
	"workshop": "Workshop", "birch": "Birch",
	"station_buran_yard": "StationBuranYard", "eagle_beak_cliff": "EagleBeakCliff",
	"broadcast_tower_302": "BroadcastTower302",
}

const PPM := 64.0
const SQ := 0.62
const SEARCH_TIME := 2.2
const EXTRACT_TIME := 1.6
const REACH := 1.45
const WARMTH_DECAY := 100.0 / 240.0
const WARMTH_FIRE := 7.0
const CAN_RANGE := 9.0
const CAN_NOISE := 9.0
const CORPSE_CATS := ["med", "val", "intel"]
const OSK_SUPPLY_CATS := ["med", "part"]
const YELENA_STOP_RANGE := 12.0
const YELENA_STOP_SECONDS := 8.0
const YELENA_STOP_COOLDOWN := 25.0
# ---- Q 背后处决（P2.3）：蹲伏 + 背后 120° + 目标未追击 + 1.2s + 一击毙命 + 3m 噪声 ----
const EXEC_TIME := 1.2
const EXEC_BACK_HALF := deg_to_rad(60.0)     # 「背后 120°」= 目标朝向的反方向 ±60°
const EXEC_RANGE_M := 1.9                    # 与撬棍 reach 同口径：得贴到身边
const EXEC_NOISE := 3.0
const EXEC_COOLDOWN := 1.0
const EXEC_CHASING := ["chase", "windup", "lunge"]
# ---- AI 脚步（P2.5）：低频脚步 + 遮挡衰减，口径在 NightSfx.occluded_db ----
const AI_STEP_INTERVAL := 0.46
const AI_STEP_DB := -13.0
# ---- 天亮（P1.5）----
const DAWN_WINDOW := 0.2                                  # 夜长最后 20% 开始天亮
const NIGHT_MOD := Color(0.27, 0.32, 0.45)                # 与场景里 CanvasModulate 的初值一致
const INTERIOR_MOD := Color(0.40, 0.45, 0.58)             # 室内关：抬一点冷色底光，别让地面材质黑成一片
const DAWN_MOD := Color(0.60, 0.575, 0.565)               # 黎明前的清灰（比夜色亮、比白天冷）
const DAWN_SNOW_A := 0.5                                  # 天亮时雪粒子留多少
const INTERIOR_LEVELS := ["canteen", "sanitarium", "boiler", "underpass", "workshop", "greenhouse", "archive"] # 室内关：雪只在地面贴图里，不挂满屏飘雪
var base_mod := NIGHT_MOD                                 # 夜色基准：室内关换成 INTERIOR_MOD
# ---- 声音（P2.5）----
const MASK_BREATH_M := 4.0                                # 面具呼吸的可闻半径（规划 P2.5：4 米）
const WARMTH_CHILL_AT := [35.0, 20.0, 8.0]                # 失温提示音的三个档
# ---- 镜头震动 ----
const SHAKE_PX := 16.0                                    # shake=1 时的最大位移（像素）
const SHAKE_DECAY := 0.85                                 # 每秒衰减（外加 0.9×shake 的自衰减）
const STEP_RAIL_BAND := 0.95                              # 距轨心这么近就算踩在枕木 / 钢轨上
const DEFAULT_RAIL_Y := [26.0, 33.0]                      # 关卡没给 rail_y 元数据时的兜底（yard）

# ---- 地面贴花（DECAL）----
# 贴花全部挂在 $Decals（z_index = -1），静态、不进 World 的 Y-sort ——
# 否则一张贴地血泊会按 Y 排到角色前面，把腿盖住。
# 两个池分开管：血泊/弹孔是「记号」，留到本局结束；脚印是「痕迹」，会化掉。
# 合成一个 FIFO 的话，跑一趟就能用一串脚印把血泊顶掉。
const DECAL_MARKS_CAP := 48                               # 记号上限（超出丢最早的）
const DECAL_TRACKS_CAP := 64                              # 痕迹上限
const DECAL_TRACK_FADE := 25.0                            # 脚印多久化完（秒）
const DECAL_BOOT_SIDE_M := 0.15                           # 左右脚向两侧偏这么多（米）
const DECAL_TEX := {
	"boot_l": preload("res://art/50_vfx/VFX_Decal_Footprint_Boot_L.png"),
	"boot_r": preload("res://art/50_vfx/VFX_Decal_Footprint_Boot_R.png"),
	"paw": preload("res://art/50_vfx/VFX_Decal_Footprint_Paw.png"),
	"bullet_snow": preload("res://art/50_vfx/VFX_Decal_Bullet_Snow.png"),
	"bullet_metal": preload("res://art/50_vfx/VFX_Decal_Bullet_Metal.png"),
	"bullet_wood": preload("res://art/50_vfx/VFX_Decal_Bullet_Wood.png"),
	"blood_s": preload("res://art/50_vfx/VFX_Decal_Blood_Pool_S.png"),
	"blood_m": preload("res://art/50_vfx/VFX_Decal_Blood_Pool_M.png"),
	"blood_l": preload("res://art/50_vfx/VFX_Decal_Blood_Pool_L.png"),
	"blood_trail": preload("res://art/50_vfx/VFX_Decal_Blood_Trail.png"),
}
const TEX_BLOOD_SPLAT := preload("res://art/50_vfx/VFX_Blood_Splat.png")

# P1: 是否从战役出发（RaidBridge 持有 sim/cfg）。false = F2 独立灰盒跑。
var in_campaign := false
var bag_max := 8
var night_left := 0.0
var night_max := 0.0
var _pause: CanvasLayer = null      # Esc 暂停菜单（第一次按 Esc 时才建）
var nav = null                      # 共享寻路网格（NavGrid）：狂暴者 / 半人 / 清杀兵 / 伙伴绕障用
var cold := 1.0                # cfg.cold：体温下降倍率，同时决定风雪音量（P1.4 / P2.5）
var day_n := 1                 # cfg.day：HUD 标题里的「第 N 夜」

# 关卡身份：由 build_scene.py 写在根节点的 metadata 上（没有就用 yard 的口径，兼容旧场景 / F2）
const COLDSTORE_TRACE := "北雨棚排水窄缝"
var first_coldstore_visit := false
var level_id := "yard"
var level_zh := "夜间广轨货场"
var level_en := "Broad-Gauge Freight Yard"
var objective_zh := "目标：三号车厢的透析液（门口有狂暴者）· 用 G 罐头把它引进清杀队的光锥"
var extract_zh := "回锅炉房通风口撤离"     # 提示里会补「（长按 E）」，别自己再写一遍
var prize := "dial"            # 本关的关键物资（yard = 妈妈的透析液）
var map_bounds_px := Vector2.ZERO
var map_art_day: Texture2D
var map_art_night: Texture2D
var rail_y: Array = []         # 铁轨中心线（米）→ 脚步材质

# 天亮（P1.5）
var dawn_t := 0.0              # 夜长最后 20% 的进度 0..1（未缓动）
var dawn_cued := false         # 「天边发白」的提示 / 汽笛只放一次
var dawn_final_cued := false   # 最后 15 秒的催促只放一次
const DAWN_FINAL_WARN := 15.0
var chill_step := 0            # 失温提示音打到第几档

# 镜头震动 / 推镜
var shake := 0.0               # 创伤量 0..1（实际位移按 shake²）
var punch := 0.0               # 受伤时的推镜量
var _shake_t := 0.0

var state := "play"            # play | choice | interaction | modding | cutscene | frozen | downed | extracted | dawn | abort
var _night_story_kind := ""
var _vasily_qte_target: Node2D = null
var _vasily_failed_target: Node2D = null
var _vasily_qte_attempted := false
var pack: Array[String] = []
var warmth := 100.0
var hp := 100.0
var mate_id := ""                # 本夜所带伙伴（_spawn_follower 写入；gulya 用于急救）
var follower: Node2D = null
var _gulya_used := false         # 古丽娅「每夜救一次重伤」是否已用
var _zakhar_betrayed := false
var _yelena_stop_cooldown := 0.0
var hurt := 0.0                # 受伤闪红计时
var borrowed := 0              # 借刀杀人：清杀队替你清掉的狂暴者
var companion_kills := 0        # 伙伴协助击杀（狂暴者 / 清杀兵）
var kill_squad_engaged := false
var downed_by_osk := false
var rabids: Array = []
var halfs: Array = []
var searchlights: Array = []
# 道德账（接进战役时按同样口径回写 CampaignSim：raid_add_conscience / raid_add_tally）
# --- 三区（白 / 红 / 黑）---
var zones: Array = []          # [{id, rects:[Rect2 米]}]，来自场景根的 metadata/zones
var zone_id := ""              # 玩家当前所在区（"" = 老场景没划分区）
var zone_time := 0.0           # 在当前区连续待了多久（红区「禁止进入」的宽限计时）
var zone_warned := false       # 红区提示只弹一次
var zone_curfew := false       # 红区：已经被清杀队盯上
var zone_seen := {}            # 已经进过的区（只报一次「进入黑区」）
var markets: Array = []        # 黑市（night_market）
var market_used := false       # 黑市一夜只做一次买卖
var market_rumor_heard := false
var robbed_markets := {}
var survivors: Array = []      # 黑区的幸存者（night_survivor）
var survivor_seen := {}
var survivor_rumor_heard := {}
var survivor_ration_given := {}
var loot_pickups: Array[Node2D] = []
var interaction_target: Node2D = null
var interaction_kind := ""
var interaction_message := ""
var _interaction_options: Array[Dictionary] = []

var conscience := 0.0          # 本夜良知变化
var tally := 0                 # 卌 划痕（亲手灭口才划）
var half_saved := 0
var half_lost := 0             # 被清杀队误杀的半人
var choice_half = null       # NightHalf
var choice_msg := ""
var cans := 3

# ---- 战斗（P5）----
var weapons: Array[String] = ["crowbar"]
var w_idx := 0
var weapon := "crowbar"
var mag: Dictionary = {}                  # 武器 id → 弹匣内
var reserve: Dictionary = {}              # 武器 id → 备弹
var weapon_mods: Dictionary = {}          # 武器 id → 已安装的改造件 id 列表
var cool := 0.0                           # 攻击冷却
var _exec_target: Node = null             # Q 背后处决：正在摸的目标
var _exec_t := 0.0                        # 处决进度（秒）
var _exec_cd := 0.0                       # 处决后的冷却
var _ai_step_t := {}                      # 各 AI 的脚步计时（按 instance_id）
var reload_left := 0.0                    # 装填剩余时间（>0 = 正在装填）
var swing_t := 0.0                        # 挥击动画剩余时间
var muzzle_t := 0.0                       # 枪口焰剩余时间
var tracers: Array[Dictionary] = []       # 曳光：{from, to, life}
var impacts: Array[Dictionary] = []       # 弹着：{pos, life}
var casings: Array[Dictionary] = []       # 弹壳：{pos, vel, life}
var hit_marks: Array[Dictionary] = []     # 命中标记：{pos, life, kill}
var soldier_kills := 0
var rabid_kills := 0
var _w_sprite: Sprite2D = null
var _flash_sprite: Sprite2D = null
var _flash_light: PointLight2D = null
var osk_rifle_recovered := false
var search_target: Node2D = null
var search_prog := 0.0
var extract_prog := 0.0
var exit_px := Vector2.ZERO
var ripples: Array[Dictionary] = []
var floats: Array[Dictionary] = []
var thrown: Array[Dictionary] = []
var soldiers: Array = []
var containers: Array = []
var _lock_hint_t := 0.0
var slush: Array = []          # [center_m: Vector2, radii_m: Vector2]
var warm_lights: Array = []    # [pos_px, radius_m]
var fade_props: Array = []
var muted := false
var debug_draw := false                  # F3 调试层：只影响 Overlay 绘制，不改任何玩法判定
var t := 0.0

var player
var font: SystemFont
var sfx
var rng := RandomNumberGenerator.new()
var _search_noise := 0.0
# 贴花池（见 DECAL_MARKS_CAP 注释）；_boot_side 用来让左右脚印交替
var _marks: Array[Sprite2D] = []
var _tracks: Array[Sprite2D] = []
var _boot_side := 0

@onready var cam: Camera2D = $Camera2D
@onready var post: ColorRect = $Post/Grade
@onready var hud_root: Control = $HUD/Root
@onready var night_mod: CanvasModulate = get_node_or_null("CanvasModulate")
@onready var snow_back: GPUParticles2D = get_node_or_null("Camera2D/Snow")
@onready var snow_front: GPUParticles2D = get_node_or_null("FrontSnow/Flakes")

var _lbl_status: Label
var exposure_label := "暗处"          # Cached HUD sample; world caption never runs an extra light test.
var _lbl_zone: Label
var _lbl_bag: Label
var _lbl_hint: Label
var _action_panel: PanelContainer
var _action_progress: ProgressBar
var _lbl_center: Label
var _btn_end_return: Button
var _lbl_clock: Label
var _lbl_target: Label
var _lbl_bearing: Label
var _lbl_exit: Label
var _lbl_threat: Label
var _lbl_landmarks: Label
var _lbl_weapon: Label
var _minimap: Control
var _coach: NightCoachScript
var mission_marker: Variant = null
var mission_marker_title := ""
var mission_marker_optional := false
var _m_warm
var _m_hp
var _lbl_warm_val: Label
var _lbl_hp_val: Label
var _chrome
var _brief_card: PanelContainer
var _brief_lbl: Label
var _choice_panel: PanelContainer
var _choice_head: Label
var _choice_lbl: Label
var _interaction_panel: PanelContainer
var _interaction_head: Label
var _interaction_lbl: Label
var _supply_picker: OptionButton
var _interaction_actions: VBoxContainer
var _weapon_mod_panel: PanelContainer
var _weapon_mod_label: Label
var _osk_bark_panel: PanelContainer = null
var _osk_bark_portrait: TextureRect = null
var _osk_bark_speaker: Label = null
var _osk_bark_label: Label = null
var _osk_bark_life := 0.0
var _osk_bark_priority := 0
var osk_last_bark: Dictionary = {}
var _hit_stop_serial := 0

# ============================================================================
# 关卡导演（LevelBeats.gd 的数据在这里跑）
# ============================================================================
var beats: Dictionary = {}
var landmarks: Array = []              # 本关地标（米制坐标）
var landmark_seen: Array[String] = []
var monuments = null                  # NightMonuments：旧时代纪念物（摆放 + 走近时的评语）
var mission_retry := false              # 无普通物资的剧情补访；不刷新耗尽的箱子
var objective_px := Vector2.ZERO       # 关键物资所在容器的交互点（方位读数用）
var brief_t := 0.0                     # 开场档案卡剩余时间
## 镜头下边界比地图多放这么多像素：底部电传条约 85px 高，出生点贴着地图南沿的关卡
## （食堂 / 疗养院 / 钳工房 / 档案库…）主角原来正好被电传条挡住。
const CAM_PAD_BOTTOM := 96
## 档案卡至少停留这么久，之后玩家一动就开始淡出（不必干等 7.5 秒）
const BRIEF_MIN := 2.0
var beat_events: Array = []            # 本关环境节拍
var beat_timer := 0.0                  # 距离下一次节拍
var beat_phase := ""                   # "" | warn | live
var beat_t := 0.0
var beat_idx := 0
var beat_flare := 0.0                  # 炉口爆燃的视觉强度 0..1
var beat_rake: Sprite2D = null         # 溜放中的车皮
var beat_rake_lane := 0.0
var beat_shoved := false               # 本次溜放是否已经被刮倒过
var _rake_rumble := 0.0                # 车皮轮轨声的节拍
var switch_thrown := false             # 转辙器是否已经扳到另一股
var forklift_used := false             # 叉车只能发动一次
var door_wedged := false               # 冷库铁门已被撬棍卡死（coldstore 的 wedge 机关）
var _flare_light: PointLight2D = null   # 炉口爆燃用的补光灯（不抢 NightFlicker 的火苗）
var _furnace_px := Vector2.ZERO

static func to_m(p: Vector2) -> Vector2:
	return Vector2(p.x / PPM, p.y / (PPM * SQ))

static func dist_m(a: Vector2, b: Vector2) -> float:
	return to_m(a - b).length()

func _ready() -> void:
	rng.randomize()
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Noto Sans CJK SC", "Noto Sans SC", "Microsoft YaHei", "SimHei",
		"PingFang SC", "Segoe UI", "Arial"])
	sfx = SfxScript.new()
	sfx.name = "NightSfx"
	add_child(sfx)
	_read_level_meta()
	_install_generated_map_art()
	# 室内关（食堂后厨 / 疗养院地下室）：关全屏飘雪、抬底光、风声退到窗外 + 房间低鸣
	if level_id in INTERIOR_LEVELS:
		for p in [snow_back, snow_front]:
			if p != null:
				p.emitting = false
				p.visible = false
		base_mod = INTERIOR_MOD
		if night_mod != null:
			night_mod.color = base_mod
		sfx.set_interior(true)
	# P1: 战役出发 → 读 cfg 初始化背包 / 携带物 / 天亮倒计时；F2 独立跑用灰盒默认。
	in_campaign = RaidBridge.active
	var cfg: Dictionary = RaidBridge.cfg if in_campaign else {}
	if in_campaign and level_id == "coldstore" and RaidBridge.sim != null:
		first_coldstore_visit = int(RaidBridge.sim.node_state(level_id).get("visits", 0)) == 0
	var mods_v: Variant = cfg.get("weapon_mods", {})
	weapon_mods = (mods_v as Dictionary).duplicate(true) if mods_v is Dictionary else {}
	if in_campaign:
		bag_max = int(cfg.get("pack_max", 8))
		var ld: Dictionary = cfg.get("load", {})
		for i in int(ld.get("water", 0)):
			pack.append("water")
		for i in int(ld.get("asp", 0)):
			pack.append("asp")
		for i in int(ld.get("band", 0)):
			pack.append("band")
		cans = int(ld.get("can", 0))
		night_max = float(cfg.get("night", 120.0))
		night_left = night_max
		cold = clampf(float(cfg.get("cold", 1.0)), 0.2, 2.0)     # P1.4：体温下降速度 × cold
		day_n = maxi(1, int(cfg.get("day", 1)))
		muted = not bool(cfg.get("sound_on", true))               # 战役里关过音效就别在这儿突然响
	else:
		pack.append("water")       # F2 出门前灌的热水壶 —— 喂半人退烧要用
		cans = 3
	player = $World/Player
	player.ctl = self
	for s in get_tree().get_nodes_in_group("night_osk"):
		s.ctl = self
		soldiers.append(s)
	for n in get_tree().get_nodes_in_group("night_searchlight"):
		n.ctl = self
		searchlights.append(n)
	for r in get_tree().get_nodes_in_group("night_rabid"):
		r.ctl = self
		rabids.append(r)
	for h in get_tree().get_nodes_in_group("night_half"):
		h.ctl = self
		halfs.append(h)
	containers = get_tree().get_nodes_in_group("night_container")
	mission_retry = in_campaign and float(cfg.get("left", 1.0)) <= 0.06 and RaidBridge.sim != null \
		and RaidBridge.sim.story_retry_pending(level_id)
	_setup_special_containers()
	for m in get_tree().get_nodes_in_group("night_market"):
		markets.append(m)
	for sv in get_tree().get_nodes_in_group("night_survivor"):
		survivors.append(sv)
	fade_props = get_tree().get_nodes_in_group("night_fade")
	for z in get_tree().get_nodes_in_group("night_slush"):
		slush.append([to_m(z.global_position), Vector2(float(z.get_meta("rx", 1.0)), float(z.get_meta("ry", 1.0)))])
	for w in get_tree().get_nodes_in_group("night_warm"):
		warm_lights.append([w.global_position, float(w.get_meta("radius", 2.5))])
	exit_px = $Markers/Exit.global_position
	monuments = MonumentsScript.new()
	monuments.spawn(self)          # 必须在烘寻路网格之前：纪念物挡人
	_build_nav()
	player.global_position = $Markers/Spawn.global_position
	if player.has_method("snap_visual"):
		player.snap_visual()
	cam.global_position = player.global_position
	cam.reset_smoothing()
	_setup_breath()
	_wire_audio()
	_init_beats()
	_init_weapons()
	_build_hud()
	_init_post_defaults()
	_spawn_follower()
	_start_coach()
	_refresh_hud()


## 首次战役夜潜保留实地提示，撤离或主动关闭后写入已有的引导记录。
func _start_coach() -> void:
	if not in_campaign or RaidBridge.sim == null:
		return
	var seen: Variant = RaidBridge.sim.get("seen")
	if not (seen is Dictionary) or bool((seen as Dictionary).get("night", false)):
		return
	_coach = NightCoachScript.new()
	_coach.name = "NightCoach"
	_coach.ctl = self
	_coach.lang = RaidBridge.sim.lang
	_coach.finished.connect(_on_coach_finished)
	hud_root.add_child(_coach)
	brief_t = 0.0
	_brief_card.hide()


func _on_coach_finished() -> void:
	if not campaign_seen_set.has("night"):
		campaign_seen_set.append("night")      # 结算时写回战役（T04：夜里不直接改战役）
	_coach = null


func _spawn_follower() -> void:
	## 伙伴跟随：战役出发时 RaidBridge.cfg.mate 指定带谁（"" = 没带，不生成）；
	## F2 独立跑默认灰烬，可用 --mate=ash/anna/gulya/pavel/ivan 覆盖。
	mate_id = ""
	var rb := get_node_or_null("/root/RaidBridge")
	if rb != null and rb.active:
		mate_id = String(rb.cfg.get("mate", ""))
		if mate_id == "":
			return                                  # 战役这一夜没带伙伴 → 无跟随者
	else:
		mate_id = "ash"
		var mate_args: PackedStringArray = OS.get_cmdline_args()
		mate_args.append_array(OS.get_cmdline_user_args())
		for a in mate_args:
			if a.begins_with("--mate="):
				mate_id = a.substr(7)
	var script = load("res://scripts/night/NightFollower.gd")
	if script == null:
		return
	var f = script.new()
	f.mate_id = mate_id
	f.player_target = player
	f.ctl = self
	follower = f
	$World.add_child(f)
	f.global_position = player.global_position + Vector2(-48, 28)
	f.z_index = player.z_index


## 显式初始化后处理 shader 参数。未 set 过的 ShaderMaterial，get_shader_parameter
## 返回 null（即使 shader 里有默认值），这会让刚 _ready 后的断言 / float() 转换失败。
## 只设 shader 参数，不碰 sfx / 夜色 / 雪（那些等第一帧 _update_post 自然驱动）。
## 寻路网格：按地面大图的尺寸、所有挡人的静态碰撞体烘一次（关卡是静态的）。
func _build_nav() -> void:
	var ground := get_node_or_null("Ground") as Sprite2D
	if ground == null or ground.texture == null:
		return
	nav = NavGridScript.new()
	var bounds := map_bounds_px if map_bounds_px.x > 0.0 else Vector2(ground.texture.get_size()) * ground.scale.abs()
	nav.build(self, bounds, 13.0)


## 把已生成的完整地图画作放入实际夜潜关卡。原地面尺寸作为玩法边界保留，
## 只替换底图像素；场景中的碰撞、互动道具、动态角色和灯光仍按原坐标工作。
func _install_generated_map_art() -> void:
	var ground := get_node_or_null("Ground") as Sprite2D
	if ground == null or ground.texture == null:
		return
	map_bounds_px = Vector2(cam.limit_right, cam.limit_bottom)
	var folder := String(MAP_ART_DIRS.get(level_id, ""))
	if folder == "":
		return
	var base := "res://art/80_maps/%s/" % folder
	var day_path := base + "map.png"
	var night_path := base + "map_night.png"
	if not ResourceLoader.exists(day_path):
		return
	map_art_day = load(day_path) as Texture2D
	if ResourceLoader.exists(night_path):
		map_art_night = load(night_path) as Texture2D
	if map_art_day == null:
		return
	var facade_glow := get_node_or_null("Lights/FacadeGlow") as PointLight2D
	if facade_glow != null:
		facade_glow.enabled = false
	ground.texture = map_art_day
	ground.centered = false
	ground.scale = Vector2(map_bounds_px.x / float(map_art_day.get_width()),
		map_bounds_px.y / float(map_art_day.get_height()))
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Outdoor map art is darker than the old baked floor; compensate for the shared night grade.
	# Indoor levels keep their lighter interior grade unchanged.
	ground.modulate = Color(1.65, 1.65, 1.65, 1.0) if level_id not in INTERIOR_LEVELS else Color.WHITE
	# Keep the old facade only in the camera's non-playable north padding. Its full original
	# texture would otherwise cover the north edge of the generated map plate.
	var old_facade := get_node_or_null("World/Facade/Sprite") as Sprite2D
	if old_facade != null and old_facade.texture != null:
		old_facade.region_enabled = true
		old_facade.region_rect = Rect2(0.0, 0.0, float(old_facade.texture.get_width()),
			minf(480.0, float(old_facade.texture.get_height())))


func _init_post_defaults() -> void:
	var mat := post.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("frost", clampf((35.0 - warmth) / 35.0, 0.0, 1.0))
	mat.set_shader_parameter("alarm", 0.0)
	mat.set_shader_parameter("dawn", 0.0)
	mat.set_shader_parameter("cam_offset", cam.get_screen_center_position())


## 关卡身份：build_scene.py 把这些写在根节点的 metadata 上，多张图共用同一个脚本。
## 旧场景 / 手工场景没有元数据时退回 yard 的口径（F2 独立跑也是这套）。
func _read_level_meta() -> void:
	level_id = String(get_meta("level_id", level_id))
	level_zh = String(get_meta("level_zh", level_zh))
	level_en = String(get_meta("level_en", level_en))
	objective_zh = String(get_meta("objective_zh", objective_zh))
	extract_zh = String(get_meta("extract_zh", extract_zh))
	prize = String(get_meta("prize", prize))
	# rail_y 元数据缺失 → 用兜底（yard）；写成空串 → 这张图没有铁轨（manor）
	rail_y = []
	if has_meta("rail_y"):
		for part in String(get_meta("rail_y", "")).split(","):
			var v := part.strip_edges()
			if v != "":
				rail_y.append(float(v))
	else:
		rail_y = DEFAULT_RAIL_Y.duplicate()
	# 三区：没有 metadata/zones 的老场景 → zones 为空，全套分区逻辑自动不生效
	zones = Zones.parse(String(get_meta("zones", "")))
	zone_id = ""
	zone_time = 0.0


## P2.5：环境层交给 NightSfx（风雪随 cfg.cold 变强、天亮退去），清杀兵挂上面具呼吸循环。
func _wire_audio() -> void:
	for a in get_tree().get_nodes_in_group("night_ambient"):
		_loop_audio(a)
	if sfx.ambient_count() == 0:
		# 兼容没有 night_ambient 分组的场景：扫全树，跳过 NightSfx 自己的声部
		var found: Array = find_children("*", "AudioStreamPlayer", true, false)
		found.append_array(find_children("*", "AudioStreamPlayer2D", true, false))
		for a in found:
			if a == sfx or sfx.is_ancestor_of(a):
				continue
			_loop_audio(a)
	sfx.set_cold(cold)
	sfx.set_muted(muted)
	if muted:
		AudioServer.set_bus_mute(0, true)
	for sd in soldiers:
		sfx.attach_loop(sd, "mask_breath", MASK_BREATH_M, -7.0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_hit_stop_serial += 1
	# M 键 / 战役带过来的静音是按主总线做的，别把它留给下一个场景
	AudioServer.set_bus_mute(0, false)
	# 暂停菜单开着时切场景 / 退出：别把整棵树留在暂停态
	if is_inside_tree():
		get_tree().paused = false

func _loop_audio(p: Node) -> void:
	var s = p.get("stream")
	if s is AudioStreamWAV:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
		p.set("stream", w)
		p.call("play")
	sfx.register_ambient(p, _ambient_role(String(p.name)))


## 环境层的角色（按节点名认）：wind 随 cfg.cold / 天亮变化，其余只做基准音量。
func _ambient_role(node_name: String) -> String:
	var n := node_name.to_lower()
	if n.begins_with("wind"):
		return "wind"
	if n.begins_with("fire"):
		return "fire"
	if n.begins_with("steam"):
		return "steam"
	if n.begins_with("lamp"):
		return "lamp"
	return ""

# ============================================================================
# 主循环
# ============================================================================
func _setup_breath() -> void:
	# 呼吸白气统一用 Breath.gd（可复用、随机相位）：玩家 + 夜潜 NPC（清杀兵/狂暴者/半人/幸存者）。
	var b = load("res://scripts/night/Breath.gd").new()
	player.add_child(b)
	b.position = Vector2(8, -82)
	for arr in [soldiers, rabids, halfs, survivors]:
		for n in arr:
			if is_instance_valid(n):
				var nb = load("res://scripts/night/Breath.gd").new()
				n.add_child(nb)
				nb.position = Vector2(6, -72)

func _process(delta: float) -> void:
	t += delta
	hurt = maxf(0.0, hurt - delta)
	_yelena_stop_cooldown = maxf(0.0, _yelena_stop_cooldown - delta)
	if _osk_bark_life > 0.0:
		_osk_bark_life = maxf(0.0, _osk_bark_life - delta)
		if _osk_bark_life <= 0.0:
			_osk_bark_priority = 0
			if _osk_bark_panel != null:
				_osk_bark_panel.visible = false
	# 跟随插值后的显示位置：高刷新率屏上镜头不再随 60 Hz 物理帧一顿一顿
	var follow: Vector2 = player.visual_position() if player.has_method("visual_position") else player.global_position
	cam.global_position = follow + Vector2(0, -40)
	_apply_shake(delta)
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.queue_redraw()
	if state == "play":
		_update_zone(delta)
		_update_interact(delta)
	if state == "play":
		_update_combat(delta)
		_update_warmth(delta)
		_update_director(delta)
		if in_campaign:
			night_left = maxf(0.0, night_left - delta)
			update_dawn()
			if night_left <= 0.0:
				_end("dawn")
	_update_brief(delta)
	_update_fx(delta)
	_update_fade()
	_update_post()
	_hud_tick(delta)
	$OverlayLayer/Overlay.queue_redraw()


func _show_night_story_slides(event_id: String) -> void:
	var pages: Array = CutsceneData.story_event_slides(event_id, {"ivan_present": mate_id == "ivan"})
	if pages.is_empty():
		return
	_night_story_kind = event_id
	state = "cutscene"
	if player != null:
		player.frozen = true
	var deck = StorySlidesScript.new()
	deck.slides = pages
	deck.lang = RaidBridge.sim.lang if in_campaign and RaidBridge.sim != null else "zh"
	var heading := "剧情记录"
	var heading_en := "STORY RECORD"
	if event_id == "crag_reveal":
		heading = "鹰嘴崖 · 车厢内"
		heading_en = "EAGLE'S CRAG · INSIDE THE BOXCAR"
	elif event_id == "mine_inscriptions":
		heading = "三号矿坑 · 矿下录音"
		heading_en = "MINE NO.3 · VOICE ON THE TAPE"
	elif event_id == "canteen_vasily_qte":
		heading = "东街食堂 · 卡刀"
		heading_en = "EAST STREET CANTEEN · THE BLADE JAMS"
	elif event_id == "redzone_mother":
		heading = "红区外围 · 退烧的母亲"
		heading_en = "RED ZONE PERIMETER · HER FEVER BROKE"
	deck.heading_zh = heading
	deck.heading_en = heading_en
	deck.choice_selected.connect(_on_night_story_choice_selected)
	deck.qte_finished.connect(_on_night_story_qte_finished)
	deck.finished.connect(_on_night_story_slides_finished)
	add_child(deck)


func _on_night_story_choice_selected(choice_id: String) -> void:
	if level_id == "eagle_beak_cliff" and _campaign_attempt() != null:
		if choice_id in ["all", "lana"]:
			_campaign_attempt().crag_rescue_scope = choice_id


func _on_night_story_qte_finished(success: bool) -> void:
	if _night_story_kind != "canteen_vasily_qte" or not is_instance_valid(_vasily_qte_target):
		return
	var target := _vasily_qte_target
	_vasily_qte_target = null
	if not target.has_method("is_alive") or not bool(target.call("is_alive")):
		return
	if success:
		_damage_enemy(target, float(target.get("hp")) + 1.0, "player", true)
	else:
		_vasily_failed_target = target


func _on_night_story_slides_finished() -> void:
	if state == "cutscene":
		state = "play"
		if player != null:
			player.frozen = false
	if is_instance_valid(_vasily_failed_target):
		damage_player(22.0, _vasily_failed_target)
		spawn_float(player.global_position + Vector2(0, -124), "刀没拔出来。瓦西里的手仍扣在你肩上。", SovietUI.BLOOD_HI)
		_vasily_failed_target = null
	_night_story_kind = ""

# ============================================================================
# 天亮（P1.5）：夜长最后 DAWN_WINDOW 里的天色渐变
# ============================================================================
## 天亮进度 0..1：只在战役模式（有 cfg.night）里推进；F2 独立跑恒为 0。
func dawn_progress() -> float:
	if not in_campaign or night_max <= 0.0:
		return 0.0
	var win := night_max * DAWN_WINDOW
	if night_left >= win:
		return 0.0
	return clampf(1.0 - night_left / win, 0.0, 1.0)


## 送进后处理 / CanvasModulate 的缓动值（smoothstep，别让天色线性发白）。
func dawn_grade() -> float:
	return smoothstep(0.0, 1.0, dawn_t)


func update_dawn() -> void:
	dawn_t = dawn_progress()
	if dawn_t > 0.0 and not dawn_cued:
		dawn_cued = true
		sfx.play("dawn_horn", -3.0)          # 远处调车机车的汽笛：诺沃斯克-17 的黎明是工业的
		add_shake(0.12)
		spawn_float(player.global_position + Vector2(0, -150),
			"天边发白了 —— %s" % extract_zh, SovietUI.SIGNAL)
	# 最后 15 秒再催一次，并把规则说清楚：天亮被抓到只带得回一半
	if in_campaign and night_left > 0.0 and night_left <= DAWN_FINAL_WARN and not dawn_final_cued:
		dawn_final_cued = true
		sfx.play("dawn_horn", -1.0)
		add_shake(0.18)
		spawn_float(player.global_position + Vector2(0, -170),
			"还有 %d 秒天亮 —— 来不及撤离，背包只带得回一半" % int(ceil(night_left)), SovietUI.BLOOD_HI)

## 与撤离标记重叠的掉落物不能截获撤离；走出标记中心仍可照常拾取。
func prioritizes_extraction() -> bool:
	var distance := dist_m(player.global_position, exit_px)
	return distance <= REACH * 0.55 or (extract_prog > 0.0 and distance <= REACH)


func _hold_extract(delta: float) -> void:
	search_target = null
	search_prog = 0.0
	extract_prog = minf(1.0, extract_prog + delta / EXTRACT_TIME)
	player.frozen = true
	if extract_prog >= 1.0:
		_end("extracted")


func _update_interact(delta: float) -> void:
	var holding := Input.is_action_pressed("interact")
	var near_exit := dist_m(player.global_position, exit_px) <= REACH
	if holding and prioritizes_extraction():
		_hold_extract(delta)
		return
	extract_prog = 0.0
	var h = nearest_half()
	if h != null and Input.is_action_just_pressed("interact"):
		open_choice(h)
		return
	var mech := nearest_mechanism()
	if not mech.is_empty() and Input.is_action_just_pressed("interact"):
		use_mechanism(mech)
		return
	var drop := nearest_loot_pickup()
	if drop != null and Input.is_action_just_pressed("interact"):
		_collect_loot_pickup(drop)
		return
	var mkt := nearest_market()
	if mkt != null and Input.is_action_just_pressed("interact"):
		_open_market_interaction(mkt)
		return
	var sv := nearest_survivor()
	if sv != null and Input.is_action_just_pressed("interact"):
		_open_survivor_interaction(sv)
		return
	var c: Node2D = nearest_container()
	var corpse := nearest_corpse()
	if corpse != null and (c == null or dist_m(player.global_position, corpse.global_position) <
		dist_m(player.global_position, interact_point(c))):
		c = corpse
	player.frozen = false
	if holding and near_exit and c == null:
		_hold_extract(delta)
		return
	if holding and c != null:
		var locked := bool(c.get_meta("locked", false))
		if locked and mate_id != "pavel":
			# 焊死的箱子：只有帕维尔的撬棍能开
			search_prog = 0.0
			search_target = null
			_lock_hint_t -= delta
			if _lock_hint_t <= 0.0:
				_lock_hint_t = 1.6
				spawn_float(c.global_position + Vector2(0, -90), "焊死了——需要帕维尔的撬棍", SovietUI.SIGNAL)
			return
		if search_target != c:
			search_target = c
			search_prog = 0.0
		var duration := 12.0 if in_campaign and level_id == "broadcast_tower_302" and c.name == &"RadioDesk" else SEARCH_TIME
		search_prog += delta / (duration * (1.8 if locked else 1.0))
		player.frozen = true
		_search_noise -= delta
		if _search_noise <= 0.0:
			emit_noise(c.global_position, 1.5, "search")
			_search_noise = 0.7
		if search_prog >= 1.0:
			_finish_search(c)
	else:
		search_target = null
		search_prog = 0.0

func _setup_special_containers() -> void:
	## 每关给普通容器放一个「焊死」箱与一个「隐藏」箱；关键目标容器始终保持可见可达。
	## 运行时按顺序确定性选取，不重生成场景，便于测试与平衡。
	if mission_retry:
		var active := String({"station_buran_yard": "DispatchLocker", "eagle_beak_cliff": "BrakeVan",
			"broadcast_tower_302": "RadioDesk"}.get(level_id, ""))
		if level_id == "manor":
			active = "IncineratorFeed"
			if _campaign_flag("manor_plan_trade"):
				active = "BatchPallet"
			elif _campaign_flag("manor_plan_release"):
				active = "GateBox"
		for c in containers:
			c.set_meta("searched", String(c.name) != active)
		return
	var candidates: Array[Node2D] = []
	for c in containers:
		if String(c.get_meta("guaranteed", "")) != prize and not (level_id == "manor" and c.name == &"IncineratorFeed"):
			candidates.append(c)
	if candidates.is_empty():
		return
	var li := floori(candidates.size() * 0.5)
	candidates[li].set_meta("locked", true)
	if candidates.size() >= 2:
		var hi := candidates.size() - 1
		if hi == li:
			hi = 0
		candidates[hi].set_meta("hidden", true)
		candidates[hi].modulate = Color(1, 1, 1, 0)   # 未显形前不可见


func nearest_container() -> Node2D:
	var best: Node2D = null
	var bd := REACH
	for c in containers:
		if bool(c.get_meta("searched", false)):
			continue
		if bool(c.get_meta("hidden", false)) and not bool(c.get_meta("revealed", false)):
			continue
		var d := dist_m(player.global_position, interact_point(c))
		if d < bd:
			bd = d
			best = c
	return best


func nearest_corpse() -> Node2D:
	var best: Node2D = null
	var bd := REACH
	for n in soldiers + rabids + halfs:
		if not is_instance_valid(n) or not n.has_method("is_alive") or n.is_alive():
			continue
		if bool(n.get_meta("corpse_searched", false)):
			continue
		var d := dist_m(player.global_position, n.global_position)
		if d < bd:
			bd = d
			best = n as Node2D
	return best


func nearest_loot_pickup() -> Node2D:
	var best: Node2D = null
	var bd := REACH * 1.4
	for drop in loot_pickups:
		if not is_instance_valid(drop):
			continue
		var d := dist_m(player.global_position, drop.global_position)
		if d < bd:
			bd = d
			best = drop
	return best


func _weapon_pickup_texture(id: String) -> String:
	match id:
		"rifle": return "res://art/30_props/PRP_Rifle_Mosin.png"
		"shotgun": return "res://art/30_props/PRP_Shotgun_Sawn.png"
		"pistol": return "res://art/30_props/PRP_Pistol_TT.png"
		"crowbar": return "res://art/30_props/PRP_Crowbar_Rail.png"
		"cleaver": return "res://art/30_props/PRP_CleaverBoard.png"
	return ""


func _spawn_loot_pickup(kind: String, id: String, pos: Vector2, label_text: String,
		amount := 0) -> Node2D:
	var drop := Node2D.new()
	drop.name = "LootPickup"
	drop.add_to_group("night_loot_pickup")
	drop.set_meta("loot_kind", kind)
	drop.set_meta("loot_id", id)
	drop.set_meta("label_zh", label_text)
	drop.set_meta("amount", amount)
	drop.z_index = 2
	$World.add_child(drop)
	drop.global_position = pos
	var ground_mark := Polygon2D.new()
	ground_mark.polygon = PackedVector2Array([
		Vector2(0, -11), Vector2(24, 0), Vector2(0, 11), Vector2(-24, 0)])
	ground_mark.color = Color(SovietUI.OCHRE_DIM, 0.42)
	drop.add_child(ground_mark)
	var icon_path := "res://art/30_props/PRP_Aleksei_FieldBackpack.png"
	var icon_scale := Vector2(0.14, 0.14)
	if kind == "weapon":
		icon_path = _weapon_pickup_texture(id)
		icon_scale = Vector2(0.32, 0.32)
	elif kind == "ammo":
		icon_path = "res://art/30_props/PRP_Ammo_Box_Open.png"
		icon_scale = Vector2(0.48, 0.48)
	if icon_path == "" or not ResourceLoader.exists(icon_path):
		icon_path = "res://art/30_props/PRP_Aleksei_FieldBackpack.png"
	var icon := Sprite2D.new()
	icon.texture = load(icon_path) as Texture2D
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	icon.centered = true
	icon.scale = icon_scale
	icon.position = Vector2(0, -9)
	icon.z_index = 1
	drop.add_child(icon)
	var tag := Label.new()
	tag.text = label_text
	tag.position = Vector2(-82, -67)
	tag.size = Vector2(164, 22)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_override("font", SovietUI.mono_font())
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", SovietUI.OCHRE)
	tag.add_theme_color_override("font_outline_color", SovietUI.IRON)
	tag.add_theme_constant_override("outline_size", 5)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.z_index = 2
	drop.add_child(tag)
	loot_pickups.append(drop)
	return drop


func _spawn_item_drop(id: String, pos: Vector2) -> void:
	_spawn_loot_pickup("item", id, pos, item_name(id))


func _spawn_osk_drops(soldier: Node2D) -> void:
	var weapon_id := String(soldier.get("loot_weapon_id"))
	if not Arsenal.is_gun(weapon_id):
		weapon_id = "rifle"
	var weapon_name := "缴获 · %s" % Arsenal.name_zh(weapon_id)
	_spawn_loot_pickup("weapon", weapon_id, soldier.global_position + Vector2(-26, 10), weapon_name)
	var supply_count := 2 if mate_id == "zakhar" else 1
	var supplies := _roll_items(OSK_SUPPLY_CATS, supply_count)
	for i in supplies.size():
		var offset := Vector2(26.0 + float(i) * 18.0, 12.0 + float(i % 2) * 11.0)
		_spawn_item_drop(supplies[i], soldier.global_position + offset)
	# 掉落物是地面拾取物；corpse_searched 只由 _finish_corpse_search 记录「搜尸→直接进包」，
	# 不能在这里提前置位，否则缴获武器/补给的搜尸路径会被整段跳过。
	spawn_float(soldier.global_position + Vector2(0, -154),
		"清杀兵掉落了武器和补给 · 按 E 拾取", SovietUI.OCHRE)


func _collect_loot_pickup(drop: Node2D) -> bool:
	if not is_instance_valid(drop):
		return false
	var kind := String(drop.get_meta("loot_kind", "item"))
	var id := String(drop.get_meta("loot_id", ""))
	var note := ""
	match kind:
		"weapon":
			if not weapons.has(id):
				_add_weapon(id)
				note = "缴获武器：%s" % Arsenal.name_zh(id)
			else:
				var spec: Dictionary = Arsenal.spec(id)
				var mag_cap := int(spec.get("mag", 0))
				var reserve_cap := int(spec.get("reserve_max", 0))
				var mag_add := mini(maxi(1, int(mag_cap / 2.0)), maxi(0, mag_cap - int(mag.get(id, 0))))
				var reserve_add := mini(maxi(2, int(int(spec.get("reserve", 0)) / 3.0)),
					maxi(0, reserve_cap - int(reserve.get(id, 0))))
				if mag_add + reserve_add <= 0:
					spawn_float(drop.global_position + Vector2(0, -98), "这把枪的弹药已经补满", SovietUI.SLATE)
					return false
				mag[id] = int(mag.get(id, 0)) + mag_add
				reserve[id] = int(reserve.get(id, 0)) + reserve_add
				note = "%s · 弹药补充" % Arsenal.name_zh(id)
		"ammo":
			var cap := int(Arsenal.spec(id).get("reserve_max", 32))
			var current := int(reserve.get(id, 0))
			var gained := mini(int(drop.get_meta("amount", 0)), maxi(0, cap - current))
			if gained <= 0:
				spawn_float(drop.global_position + Vector2(0, -98), "这类弹药已经装满", SovietUI.SLATE)
				return false
			reserve[id] = current + gained
			note = "+%d %s" % [gained, Arsenal.short_zh(id)]
		"item":
			if pack.size() >= bag_max:
				spawn_float(drop.global_position + Vector2(0, -98), "背包已满 · 物资留在地上", SovietUI.SIGNAL)
				return false
			pack.append(id)
			ammo_from_item(id)
			note = "拾取：%s" % item_name(id)
	if kind == "weapon" and id == "rifle":
		osk_rifle_recovered = true
	loot_pickups.erase(drop)
	var at := drop.global_position
	drop.queue_free()
	spawn_float(at + Vector2(0, -112), note, SovietUI.OCHRE)
	sfx.play("beep")
	emit_noise(at, 1.2, "search")
	return true

# ============================================================================
# 三区（白 / 红 / 黑）：进区提示、红区禁止进入的盘问、黑区资源加成
# ============================================================================
func _update_zone(delta: float) -> void:
	if zones.is_empty():
		return
	var z := Zones.zone_at(zones, to_m(player.global_position))
	if z != zone_id:
		var prev := zone_id
		zone_id = z
		zone_time = 0.0
		zone_warned = false
		zone_curfew = false
		_on_zone_enter(prev, z)
	if zone_id == "red":
		# 白区户口进红区：先警告，再被盘问 —— 站在管制带里不动不是办法
		zone_time += delta
		if not zone_warned and zone_time >= Zones.CURFEW_WARN:
			zone_warned = true
			spawn_float(player.global_position + Vector2(0, -160), "红区 · 白区居民禁止进入", SovietUI.BLOOD_HI)
			sfx.play("beep", -6.0)
		if not zone_curfew and zone_time >= Zones.CURFEW_CHALLENGE:
			zone_curfew = true
			_curfew_challenge()
	_survivor_lines()


func _on_zone_enter(_from: String, to: String) -> void:
	if to == "":
		return
	var inf := Zones.info(to)
	if inf.is_empty() or bool(zone_seen.get(to, false)):
		return
	zone_seen[to] = true
	spawn_float(player.global_position + Vector2(0, -176), String(inf["zh"]), inf["hud_col"])
	if to == "black":
		sfx.play("radio", -12.0)


func _curfew_challenge() -> void:
	var best: Node2D = null
	var bd := 1e9
	for s in soldiers:
		if bool(s.dead):
			continue
		var d := dist_m(s.global_position, player.global_position)
		if d < bd:
			bd = d
			best = s
	spawn_float(player.global_position + Vector2(0, -176), "管制带 · 出示通行证！", SovietUI.SIGNAL)
	add_shake(0.14)
	if best != null:
		best.alert_to(player.global_position)
		on_soldier_alert(best)


## 黑市：一罐罐头换 8 发，一夜一次。只换手里已有的枪。
func nearest_market() -> Node2D:
	var best: Node2D = null
	var bd := REACH * 1.4
	for m in markets:
		var d := dist_m(player.global_position, (m as Node2D).global_position)
		if d < bd:
			bd = d
			best = m
	return best


func nearest_survivor() -> Node2D:
	var best: Node2D = null
	var bd := REACH * 1.4
	for candidate in survivors:
		if not is_instance_valid(candidate) or String(candidate.get_meta("role", "survivor")) == "trader":
			continue
		var n := candidate as Node2D
		var d := dist_m(player.global_position, n.global_position)
		if d < bd:
			bd = d
			best = n
	return best


func _market_ammo_quote(m: Node2D) -> Dictionary:
	var wid := ""
	if in_campaign:
		if RaidBridge.sim != null:
			var wv: Variant = RaidBridge.cfg.get("weapon", {})
			var campaign_id := String(wv.get("id", "crowbar")) if wv is Dictionary else String(wv)
			var mapped := String(CARRY_MAP.get(campaign_id, ""))
			if weapons.has(mapped) and Arsenal.is_gun(mapped):
				wid = mapped
	if wid.is_empty():
		for id in ["rifle", "shotgun", "pistol"]:
			if weapons.has(id):
				wid = id
				break
	var cost := int(m.get_meta("cans", 1))
	var gain := int(m.get_meta("ammo", 8))
	var quote := {"weapon": wid, "cost": cost, "gain": gain, "amount": 0, "reason": ""}
	if market_used:
		quote["reason"] = "今晚的交易额度已用"
	elif wid == "":
		quote["reason"] = "你还没有枪"
	elif cans < cost:
		quote["reason"] = "罐头不足（需要 %d）" % cost
	else:
		var cap := int(Arsenal.spec(wid).get("reserve_max", 32))
		var cur := int(reserve.get(wid, 0))
		quote["amount"] = mini(gain, maxi(0, cap - cur))
		if int(quote["amount"]) <= 0:
			quote["reason"] = "这把枪的备弹已满"
	return quote


func trade_market(m: Node2D) -> bool:
	var quote := _market_ammo_quote(m)
	if String(quote["reason"]) != "":
		spawn_float(m.global_position + Vector2(0, -110), "摊主：%s" % String(quote["reason"]), SovietUI.SLATE)
		return false
	var wid := String(quote["weapon"])
	var cost := int(quote["cost"])
	var add := int(quote["amount"])
	cans -= cost
	reserve[wid] = int(reserve.get(wid, 0)) + add
	market_used = true
	spawn_float(m.global_position + Vector2(0, -110),
		"黑市：−%d 罐头 · +%d %s" % [cost, add, Arsenal.short_zh(wid)], SovietUI.SIGNAL)
	sfx.play("click", -2.0)
	emit_noise(m.global_position, 2.0, "search")
	return true


func _open_market_interaction(m: Node2D) -> void:
	_open_interaction("market", m)


func _open_survivor_interaction(sv: Node2D) -> void:
	_open_interaction("survivor", sv)


func _open_interaction(kind: String, target: Node2D) -> void:
	if state != "play" or not is_instance_valid(target):
		return
	interaction_kind = kind
	interaction_target = target
	interaction_message = ""
	state = "interaction"
	player.frozen = true
	search_target = null
	search_prog = 0.0
	extract_prog = 0.0
	_show_interaction()


func _close_interaction() -> void:
	if state != "interaction":
		return
	state = "play"
	player.frozen = false
	interaction_target = null
	interaction_kind = ""
	_interaction_panel.visible = false


func _add_interaction_option(id: String, label: String, enabled := true) -> void:
	_interaction_options.append({"id": id, "label": label, "enabled": enabled})


func _show_interaction() -> void:
	if _interaction_panel == null or not is_instance_valid(interaction_target):
		return
	_interaction_options.clear()
	_supply_picker.visible = interaction_kind == "sealed_meds"
	_interaction_panel.offset_top = -160 if _supply_picker.visible else -250
	_interaction_panel.offset_bottom = -_interaction_panel.offset_top
	_interaction_lbl.custom_minimum_size.y = 48 if _supply_picker.visible else 92
	_interaction_head.add_theme_font_size_override("font_size", 18 if _supply_picker.visible else 12)
	_interaction_lbl.text = interaction_message if interaction_message != "" \
		else "你可以按数字选择，也可以用鼠标点击。按 Esc 离开。"
	if interaction_kind == "market":
		_interaction_head.text = "ЧЕРНЫЙ РЫНОК · 黑市商人"
		var quote := _market_ammo_quote(interaction_target)
		var rounds := int(quote["amount"]) if String(quote["reason"]).is_empty() else int(quote["gain"])
		var ammo_text := "%d 罐头换 %d 发 %s弹药" % [int(quote["cost"]), rounds, Arsenal.short_zh(String(quote["weapon"]))]
		if String(quote["reason"]) != "":
			ammo_text += "（%s）" % String(quote["reason"])
		_add_interaction_option("ammo", ammo_text, String(quote["reason"]) == "")
		var band_reason := ""
		if market_used:
			band_reason = "今晚的交易额度已用"
		elif cans < 2:
			band_reason = "罐头不足（需要 2）"
		elif pack.size() >= bag_max:
			band_reason = "背包已满"
		var band_text := "两罐头换一卷绷带"
		if band_reason != "":
			band_text += "（%s）" % band_reason
		_add_interaction_option("bandage", band_text, band_reason == "")
		_add_interaction_option("rumor",
			"打听附近线索（已问过）" if market_rumor_heard else "打听附近线索",
			not market_rumor_heard)
		_add_interaction_option("leave", "离开摊位")
	elif interaction_kind == "sealed_meds":
		var english: bool = in_campaign and RaidBridge.sim != null and RaidBridge.sim.lang == "en"
		_interaction_head.text = "SOUTH STORE · SEALED MEDICAL CRATE" if english else "南库 · 封存药箱"
		_interaction_lbl.text = ("Your pack is full. Leave one supply behind to take Mother's dialysis fluid, or close the lid and come back later."
			if english else "背包满了。留下手里的一件物资，就能带走母亲的腹透液。也可以先合上箱盖，回头再取。")
		_supply_picker.clear()
		_supply_picker.add_item("Choose a supply to leave" if english else "选择要留下的物资")
		_supply_picker.set_item_disabled(0, true)
		var counts := {}
		for item in pack:
			counts[item] = int(counts.get(item, 0)) + 1
		for item: String in counts:
			var label := String(Data.ITEMS.get(item, {}).get("en", item)) if english else item_name(item)
			_supply_picker.add_item("%s  ×%d" % [label, counts[item]])
			_supply_picker.set_item_metadata(_supply_picker.item_count - 1, item)
		_supply_picker.select(0)
		_add_interaction_option("exchange", "Leave one and take the fluid" if english else "留下所选物资一件，带走腹透液", false)
		_add_interaction_option("leave", "Close the lid" if english else "合上箱盖")
	else:
		_interaction_head.text = String(interaction_target.get_meta("title_zh", "附近的幸存者"))
		var key := str(interaction_target.get_instance_id())
		_add_interaction_option("rumor",
			"问问附近的情况（已问过）" if bool(survivor_rumor_heard.get(key, false)) else "问问附近的情况",
			not bool(survivor_rumor_heard.get(key, false)))
		var ration_reason := ""
		if bool(survivor_ration_given.get(key, false)):
			ration_reason = "已经给过他罐头"
		elif cans < 1:
			ration_reason = "没有罐头"
		var ration_text := "分给对方 1 罐头（良知 +3）"
		if ration_reason != "":
			ration_text += "（%s）" % ration_reason
		_add_interaction_option("ration", ration_text, ration_reason == "")
		_add_interaction_option("leave", "告别")

	for child in _interaction_actions.get_children():
		child.free()
	for i in _interaction_options.size():
		var option: Dictionary = _interaction_options[i]
		var button := Button.new()
		button.text = "[%d] %s" % [i + 1, String(option["label"])]
		button.custom_minimum_size = Vector2(0, 48)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = not bool(option["enabled"])
		SovietUI.dress_button(button, true, 15)
		button.pressed.connect(_choose_interaction.bind(i))
		_interaction_actions.add_child(button)
	_interaction_panel.visible = true
	if _supply_picker.visible:
		_supply_picker.grab_focus()


func _on_supply_selected(index: int) -> void:
	if interaction_kind == "sealed_meds":
		_interaction_options[0]["enabled"] = index > 0
		(_interaction_actions.get_child(0) as Button).disabled = index <= 0


func _choose_interaction(index: int) -> void:
	if state != "interaction" or index < 0 or index >= _interaction_options.size():
		return
	var option: Dictionary = _interaction_options[index]
	if not bool(option["enabled"]):
		return
	var id := String(option["id"])
	if id == "leave":
		_close_interaction()
		return
	if id == "exchange":
		var slot := pack.find(String(_supply_picker.get_item_metadata(_supply_picker.selected)))
		var crate := interaction_target
		if slot >= 0 and not bool(crate.get_meta("searched", false)):
			_remove_pack_item(slot)
			_close_interaction()
			_finish_search(crate)
		return
	if id == "ammo":
		if trade_market(interaction_target):
			interaction_message = "交易完成。商人把货物推到灯影里，今晚不再做第二笔。"
		else:
			interaction_message = "商人摇了摇头：今晚这笔交易做不成。"
	elif id == "bandage":
		if market_used or cans < 2 or pack.size() >= bag_max:
			interaction_message = "商人摆摆手：罐头不够、背包已满，或今晚的交易额度已经用完。"
		else:
			cans -= 2
			pack.append("band")
			market_used = true
			interaction_message = "你用两罐头换到一卷绷带。今晚的交易额度已用。"
			spawn_float(interaction_target.global_position + Vector2(0, -110),
				"黑市：−2 罐头 · +1 绷带", SovietUI.SIGNAL)
			sfx.play("click", -2.0)
			emit_noise(interaction_target.global_position, 2.0, "search")
	elif id == "rumor":
		if interaction_kind == "market":
			market_rumor_heard = true
		else:
			survivor_rumor_heard[str(interaction_target.get_instance_id())] = true
		interaction_message = _landmark_rumor(interaction_target.global_position)
	elif id == "ration":
		var key := str(interaction_target.get_instance_id())
		if cans < 1 or bool(survivor_ration_given.get(key, false)):
			interaction_message = "你翻了翻口袋，已没有可以分给他的罐头。"
		else:
			cans -= 1
			survivor_ration_given[key] = true
			conscience += 3.0
			var title := String(interaction_target.get_meta("title_zh", "幸存者"))
			interaction_message = "%s接过罐头，低声道谢。良知 +3。" % title
			spawn_float(interaction_target.global_position + Vector2(0, -112),
				"−1 罐头 · 良知 +3", SovietUI.FROST)
			sfx.play("click", -4.0)
	_show_interaction()


func _landmark_rumor(anchor: Vector2) -> String:
	var best: Dictionary = {}
	var best_distance := INF
	for landmark in landmarks:
		var name := String(landmark.get("name", ""))
		var note := String(landmark.get("note", ""))
		if name.is_empty() or note.is_empty() or landmark_seen.has(name):
			continue
		var distance := dist_m(anchor, _m_px(landmark.get("pos", [0.0, 0.0])))
		if distance < best_distance:
			best_distance = distance
			best = landmark
	if best.is_empty():
		return "对方压低声音：「附近能打听的事，我知道的你都已经查过了。」"
	return "对方压低声音，提起「%s」：%s" % [String(best["name"]), String(best["note"])]


## 幸存者：靠近时仍保留环境台词，按 E 还可以询问线索或分出一罐口粮。
func _survivor_lines() -> void:
	for sv in survivors:
		var n := sv as Node2D
		if survivor_seen.has(n.name):
			continue
		if dist_m(player.global_position, n.global_position) > 2.4:
			continue
		survivor_seen[n.name] = true
		var role := String(n.get_meta("role", "survivor"))
		var line := "「不想变成账本上的死数字，就别站在探照灯底下！」"
		if role == "trader":
			line = "「黑麦罐头换步枪子弹，一物换一物，眼泪和良心在这儿免谈。」"
		spawn_float(n.global_position + Vector2(0, -120), line, SovietUI.BONE)


func nearest_half():
	var best = null
	var bd := REACH * 1.2
	for h in halfs:
		if not h.is_alive() or h.resolved != "":
			continue
		var d := dist_m(player.global_position, h.global_position)
		if d < bd:
			bd = d
			best = h
	return best

# ============================================================================
# 道德抉择：回退半人（与 RaidSim.set_choice 抉择 A 同口径：A1 +7 / A2 −2 / A3 −10 且卌 +1）
# ============================================================================
func open_choice(h) -> void:
	if state != "play" or h == null or h.resolved != "" or not h.is_alive():
		return
	choice_half = h
	choice_msg = ""
	state = "choice"           # 世界暂停：清杀兵 / 狂暴者 / 半人都看 ctl.state
	player.frozen = true
	search_target = null
	search_prog = 0.0
	_show_choice()

func close_choice() -> void:
	if state != "choice":
		return
	state = "play"
	choice_half = null
	player.frozen = false
	_choice_panel.visible = false

func has_medicine() -> bool:
	return pack.has("asp") and pack.has("water")

## idx: 0 喂药退烧 · 1 绕开 · 2 撬棍灭口。返回 false = 没执行（缺药），面板保持打开。
func choose(idx: int) -> bool:
	if state != "choice" or choice_half == null:
		return false
	var h = choice_half
	var top: Vector2 = h.global_position + Vector2(0, -124)
	match idx:
		0:
			if not has_medicine():
				choice_msg = "你翻遍口袋：没有阿司匹林，或者热水壶已经空了。"
				_show_choice()
				return false
			_remove_pack_item(pack.find("asp"))
			_remove_pack_item(pack.find("water"))
			conscience += 7.0
			half_saved += 1
			h.save()
			if pack.size() < bag_max:
				pack.append("intel")
			spawn_float(top, "他眼底的紫黑血翳一点点退去，瞳孔重新聚起了人的光彩：「……谢谢你没拿撬棍砸死我……去西站水塔底下，找那个戴蓝毛线帽的老列车长……」", SovietUI.FROST)
			sfx.play("beep")
		1:
			conscience -= 2.0
			h.resolved = "left"
			spawn_float(top, "你绕开了他。身后的呜咽仍在追你，仿佛那不是他的声音，而是你自己的。", SovietUI.SLATE)
		_:
			conscience -= 10.0
			tally += 1
			h.resolved = "mercy"
			sfx.play("swing", -6.0)
			sfx.play_at("crowbar_hit", h.global_position, -2.0)
			add_shake(0.2)
			h.die("player")
	close_choice()
	return true

func on_half_killed(h, by: String) -> void:
	_splat(h.global_position, "s")                 # 半人已经没多少血了
	h.set_meta("corpse_searched", true)
	var pocket_items := _roll_items(CORPSE_CATS, 2 if mate_id == "zakhar" else 1)
	for i in pocket_items.size():
		_spawn_item_drop(pocket_items[i], h.global_position + Vector2(20 + i * 16, 12 + i * 8))
	if by == "player":
		# 抉择面板之外也灭得了口（撬棍 / 枪）：账一样要记，但别重复记
		if h.resolved != "mercy":
			h.resolved = "mercy"
			tally += 1
			conscience -= 10.0
		spawn_float(h.global_position + Vector2(0, -124), "撬棍落下。日志背面多了一道卌；你忽然不敢确定，这一道究竟记的是他，还是你。", SovietUI.SIGNAL)
		return
	h.resolved = "osk"
	half_lost += 1
	conscience -= 4.0
	spawn_float(h.global_position + Vector2(0, -124), "清杀队打死了半人 %s —— 他方才还会喊渴，眼睛里还映着灯。" % h.tag,
		SovietUI.BLOOD_HI)

func interact_point(c: Node2D) -> Vector2:
	return c.global_position + Vector2(c.get_meta("interact_offset", Vector2.ZERO))

func _remove_pack_item(slot: int) -> void:
	if slot < 0:
		return
	var attempt = _campaign_attempt()
	if attempt != null:
		if slot == attempt.archive_copy_slot:
			attempt.archive_copy_slot = -1
		elif slot < attempt.archive_copy_slot:
			attempt.archive_copy_slot -= 1
		if slot == attempt.manor_trade_slot:
			attempt.manor_trade_slot = -1
		elif slot < attempt.manor_trade_slot:
			attempt.manor_trade_slot -= 1
		if slot < attempt.manor_photo_slot:
			attempt.manor_photo_slot -= 1
	pack.remove_at(slot)


func _finish_search(c: Node2D) -> void:
	if soldiers.has(c) or rabids.has(c) or halfs.has(c):
		_finish_corpse_search(c)
		return
	if bool(c.get_meta("searched", false)):
		return
	var first_medicine_crate := first_coldstore_visit and c.name == &"SealedMeds"
	if first_medicine_crate and pack.size() >= bag_max and not pack.has("dial"):
		_open_interaction("sealed_meds", c)
		return
	if bool(c.get_meta("locked", false)):
		c.set_meta("locked", false)
		spawn_float(c.global_position + Vector2(0, -120), "帕维尔撬开了焊死的箱子", SovietUI.FROST)
	c.set_meta("searched", true)
	var spr := c.get_node_or_null("Sprite") as CanvasItem
	if spr != null:
		spr.self_modulate = Color(0.78, 0.8, 0.86)
	var kind := String(c.get_meta("container", "crate"))
	var got: Array[String] = []
	var g := String(c.get_meta("guaranteed", ""))
	if first_medicine_crate:
		got.append("dial")
	if g != "":
		got.append(g)
	var cats: Array = Data.CONTAINER_CATS.get(kind, CORPSE_CATS)
	# 黑区：离白区最远，东西也最多 —— 同一个容器多翻一件
	var n := 1 + (1 if rng.randf() < 0.45 else 0) + Zones.loot_bonus(Zones.zone_at(zones, to_m(c.global_position)))
	for i in n:
		var pool: Array = Data.LOOT_CATS[cats[rng.randi() % cats.size()]]
		got.append(String(pool[rng.randi() % pool.size()]))
	if mission_retry:
		got.clear()
		# The photo or ration slip is the objective itself, not randomly rolled loot.
		if level_id == "manor" and c.name in [&"IncineratorFeed", &"BatchPallet"] and g != "":
			got.append(g)
	var attempt = _campaign_attempt()          # 当局容器；独立跑 / 已结算为 null
	var camp_flags: Dictionary = RaidBridge.sim.flags if attempt != null else {}
	var names: Array[String] = []
	for id in got:
		if attempt != null \
		and level_id == "manor" and c.name == &"BatchPallet" and id == "dial" \
		and bool(camp_flags.get("manor_plan_trade", false)):
			attempt.manor_trade_slot = -2 # Ration slip is carried in the story, not in the pack.
			continue
		if attempt != null \
		and level_id == "manor" and c.name == &"IncineratorFeed" and id == "photo" \
		and (bool(camp_flags.get("manor_plan_trade", false)) \
			or bool(camp_flags.get("manor_plan_release", false))):
			continue
		if pack.size() >= bag_max:
			spawn_float(c.global_position + Vector2(0, -90), "背包满了 · Bag full", SovietUI.SIGNAL)
			break
		if attempt != null \
			and level_id == "manor" and c.name == &"IncineratorFeed" and id == "photo" \
			and attempt.manor_photo_slot < 0:
			attempt.manor_photo_slot = pack.size()
		if attempt != null \
			and level_id == "manor" and c.name == &"BatchPallet" and id == "dial" \
			and attempt.manor_trade_slot < 0:
			attempt.manor_trade_slot = pack.size()
		if attempt != null \
			and level_id == "archive" and c.name == &"File0420" and id == "intel" \
			and attempt.archive_copy_slot < 0:
			attempt.archive_copy_slot = pack.size()
		pack.append(id)
		names.append(item_name(id))
		ammo_from_item(id)
	if attempt != null:
		var clue := (level_id == "station_buran_yard" and c.name == &"DispatchLocker") \
			or (level_id == "eagle_beak_cliff" and c.name == &"BrakeVan") \
			or (level_id == "broadcast_tower_302" and c.name == &"RadioDesk")
		if clue:
			attempt.story_objective_reached = true
			var message := "目标已完成：撤离后确认结果"
			if level_id == "eagle_beak_cliff":
				message = "车厢门已打开。先看清里面的人。"
			elif level_id == "broadcast_tower_302":
				message = "传输完毕。沿南门撤离。"
			spawn_float(c.global_position + Vector2(0, -150), message, SovietUI.OCHRE)
			if level_id == "eagle_beak_cliff":
				_show_night_story_slides("crag_reveal")
		if level_id == "manor" and not RaidBridge.sim.manor_choice_settled():
			var manor_plan := "evidence"
			if bool(camp_flags.get("manor_plan_trade", false)):
				manor_plan = "trade"
			elif bool(camp_flags.get("manor_plan_release", false)):
				manor_plan = "release"
			var manor_goal_reached := false
			if manor_plan == "evidence":
				manor_goal_reached = c.name == &"IncineratorFeed" and attempt.manor_photo_slot >= 0
			elif manor_plan == "trade":
				manor_goal_reached = c.name == &"BatchPallet" and attempt.manor_trade_slot != -1
			elif manor_plan == "release" and c.name == &"GateBox":
				attempt.manor_release_reached = true
				manor_goal_reached = true
				spawn_float(c.global_position + Vector2(0, -150), "锁盒里的铁栓弹开了。地下室有人沿墙向外走。", SovietUI.OCHRE)
			if manor_goal_reached:
				attempt.story_objective_reached = true
				var done_note := "地下室的人已放出。现在可以撤离。" if manor_plan == "release" else "目标已完成。现在可以撤离。"
				spawn_float(c.global_position + Vector2(0, -176), done_note, SovietUI.OCHRE)
	if not names.is_empty():
		spawn_float(c.global_position + Vector2(0, -90), "+ " + "、".join(names), SovietUI.OCHRE)
	if g != "" and item_name(g) in names:
		var note := "拿到了 %s" % item_name(g)
		if g == "dial":
			note = "找到了妈妈的透析液"
		spawn_float(c.global_position + Vector2(0, -122), note, SovietUI.FROST)
	sfx.play("beep")
	search_target = null
	search_prog = 0.0


func _finish_corpse_search(body: Node2D) -> void:
	if bool(body.get_meta("corpse_searched", false)):
		return
	body.set_meta("corpse_searched", true)
	if body.is_in_group("night_osk"):
		_collect_osk_corpse(body)
	else:
		var count := 2 if mate_id == "zakhar" else 1
		var got := _roll_items(CORPSE_CATS, count)
		_award_loot_items(got, body.global_position, "尸体搜刮")
	emit_noise(body.global_position, 1.5, "search")
	sfx.play("beep")
	search_target = null
	search_prog = 0.0


func _collect_osk_corpse(body: Node2D) -> void:
	var id := String(body.get("loot_weapon_id"))
	if not Arsenal.is_gun(id):
		id = "rifle"
	if id == "rifle":
		osk_rifle_recovered = true
	var acquired := not weapons.has(id)
	if acquired:
		_add_weapon(id)
	else:
		var spec: Dictionary = Arsenal.spec(id)
		var cap := int(spec.get("mag", 0))
		var reserve_cap := int(spec.get("reserve_max", 0))
		mag[id] = mini(cap, int(mag.get(id, 0)) + maxi(1, int(cap / 2.0)))
		reserve[id] = mini(reserve_cap, int(reserve.get(id, 0)) + maxi(2, int(int(spec.get("reserve", 0)) / 3.0)))
	var weapon_note := "缴获武器：%s" % Arsenal.name_zh(id)
	if not acquired:
		weapon_note += " · 弹匣与备弹已补充"
	spawn_float(body.global_position + Vector2(0, -142), weapon_note, SovietUI.FROST)
	var count := 2 if mate_id == "zakhar" else 1
	var got := _roll_items(OSK_SUPPLY_CATS, count)
	_award_loot_items(got, body.global_position, "清杀队补给")


func _roll_items(cats: Array, count: int) -> Array[String]:
	var got: Array[String] = []
	for _i in count:
		if cats.is_empty():
			break
		var cat := String(cats[rng.randi_range(0, cats.size() - 1)])
		var pool: Array = Data.LOOT_CATS.get(cat, [])
		if not pool.is_empty():
			got.append(String(pool[rng.randi_range(0, pool.size() - 1)]))
	return got


func _award_loot_items(got: Array[String], pos: Vector2, source: String) -> void:
	var names: Array[String] = []
	for id in got:
		if pack.size() >= bag_max:
			break
		pack.append(id)
		names.append(item_name(id))
		ammo_from_item(id)
	var note := "%s · +%s" % [source, "、".join(names)] if not names.is_empty() else "背包满了 · Bag full"
	spawn_float(pos + Vector2(0, -104), note, SovietUI.OCHRE)

func _is_en() -> bool:
	return in_campaign and RaidBridge.sim != null and RaidBridge.sim.lang == "en"


func _tr(zh: String, en: String) -> String:
	return en if _is_en() else zh


func _bearing(delta_m: Vector2) -> String:
	return SovietUI.bearing_line_en(delta_m) if _is_en() else SovietUI.bearing_line(delta_m)


func _bearing_dir(delta_m: Vector2) -> String:
	return SovietUI.bearing_en(delta_m) if _is_en() else SovietUI.bearing_zh(delta_m)


func _level_display_name() -> String:
	if not _is_en():
		return level_zh
	for loc in Data.LOCS:
		if String(loc.get("id", "")) == level_id:
			return String(loc.get("en", level_zh))
	match level_id:
		"station_buran_yard": return "West Yard · Buran Sidings"
		"eagle_beak_cliff": return "Eagle's Crag"
		"broadcast_tower_302": return "Broadcast Tower 302"
	return level_zh


func _objective_display() -> String:
	if not _is_en():
		return objective_zh
	return "Locate %s and return to extraction." % item_name(prize)


func _extract_display() -> String:
	if not _is_en():
		return extract_zh
	return "Return to extraction point"


func item_name(id: String) -> String:
	var it: Dictionary = Data.ITEMS.get(id, {})
	return String(it.get("en" if _is_en() else "zh", id))

func _update_warmth(delta: float) -> void:
	var near_fire := false
	for w in warm_lights:
		if dist_m(player.global_position, w[0]) <= float(w[1]):
			near_fire = true
	if near_fire:
		warmth = minf(100.0, warmth + WARMTH_FIRE * delta)
	else:
		# P1.4：战役 cfg.cold 越大掉得越快（yard 1.0 / 下穿道 1.3 / 白桦林 1.5）
		warmth -= WARMTH_DECAY * cold * delta * (1.25 if player.on_slush else 1.0)
	# 失温分档提示（声音 + 浮字），别让玩家只盯着体温条
	var step := 0
	for thr in WARMTH_CHILL_AT:
		if warmth <= float(thr):
			step += 1
	if step > chill_step:
		chill_step = step
		sfx.play("chill", -8.0)
		spawn_float(player.global_position + Vector2(0, -146),
			"你在失温 —— 找火堆，或者回 602 室", SovietUI.FROST)
	if warmth <= 0.0:
		warmth = 0.0
		_end("frozen")

func is_slush(p: Vector2) -> bool:
	var m := to_m(p)
	for z in slush:
		var d: Vector2 = (m - z[0]) / z[1]
		if d.length_squared() <= 0.9:
			return true
	return false

func is_lit(p: Vector2) -> bool:
	for w in warm_lights:
		if dist_m(p, w[0]) <= float(w[1]) * 1.8:
			return true
	for light in searchlights:
		if is_instance_valid(light) and light.has_method("illuminates_point") and light.illuminates_point(p):
			return true
	return false

# ============================================================================
# 感知：清杀兵手电 / 探照灯塔
# ============================================================================
func can_see_player(origin: Vector2, range_m: float, half: float, facing: float, is_beam: bool) -> float:
	if state != "play":
		return 0.0
	var p: Vector2 = player.global_position
	var rng_m := range_m * (1.3 if (player.flashlight_on and not is_beam) else 1.0)
	if not has_clear_vision(origin, p, rng_m, half, facing, is_beam):
		return 0.0
	if is_beam:
		return 1.0
	var dist := dist_m(p, origin)
	var f := 1.0 - dist / rng_m * 0.55
	if player.crouching:
		f *= 0.5
	if player.sprinting:
		f *= 1.4
	if player.flashlight_on:
		f *= 1.5
	elif not is_lit(p):
		f *= 0.7
	return f

## Shared cone and occlusion test for OSK vision and searchlight beams.
## The searchlight keeps its own reach/angle, but a lit point and an OSK
## sight check use the same world scale, crouch cover layer, and raycast.
func has_clear_vision(origin: Vector2, target: Vector2, range_m: float, half: float,
		facing: float, is_beam: bool) -> bool:
	var d := to_m(target - origin)
	var dist := d.length()
	if dist > range_m:
		return false
	var in_cone := absf(angle_difference(facing, d.angle())) <= half
	if not in_cone and (is_beam or dist > 1.6):
		return false
	var mask := 1 | (2 if player != null and player.crouching else 0)
	var q := PhysicsRayQueryParameters2D.create(origin, target, mask)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()

func los_clear(a: Vector2, b: Vector2, mask: int) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, mask)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()

## 狂暴者视线：360°，近距离；墙挡，蹲在低矮掩体后也挡；开手电更远。
func rabid_sees_player(r: Node2D) -> bool:
	if state != "play":
		return false
	var p: Vector2 = player.global_position
	var dist := dist_m(p, r.global_position)
	var anna_factor := 0.75 if mate_id == "anna" else 1.0
	var rng_m: float = r.SIGHT * anna_factor * (1.3 if player.flashlight_on else 1.0) * (0.7 if player.crouching else 1.0)
	if dist > rng_m:
		return false
	return los_clear(r.global_position, p, 1 | (2 if player.crouching else 0))

## 三色声纹：骨白=玩家 / 军旗红=狂暴者 / 霜蓝=清杀队；钠灯=罐头、黄铜=搜刮、旧纸=半人。
## 谁听得见：清杀兵听玩家与罐头；狂暴者听一切人造声音（含枪声），不理同类的低吼和半人的呻吟；
## 半人被罐头 / 搜刮声吸引，听见枪声就逃。
## P2.5：声纹同时是真声音 —— quiet=true 表示只画波纹（例：子弹落点的二次标记，别重复响一枪）。
func emit_noise(pos: Vector2, radius_m: float, kind: String, quiet := false) -> void:
	var col := SovietUI.BONE
	match kind:
		"can":
			col = SovietUI.SIGNAL
		"search":
			col = SovietUI.OCHRE
		"rabid":
			col = SovietUI.BLOOD_LIT
		"gun":
			col = SovietUI.FROST
		"half":
			col = SovietUI.BONE_DIM
	ripples.append({"pos": pos, "r": 0.0, "max": radius_m, "col": col, "life": 1.0, "kind": kind})
	if not quiet:
		_voice_noise(pos, radius_m, kind)
	if kind not in ["rabid", "gun", "half"]:
		for s in soldiers:
			if dist_m(s.global_position, pos) <= radius_m:
				s.hear(pos, kind)
	if kind not in ["rabid", "half"]:
		var rabid_hearing_radius := radius_m * (0.75 if mate_id == "anna" else 1.0)
		for r in rabids:
			if r.is_alive() and dist_m(r.global_position, pos) <= rabid_hearing_radius:
				r.hear(pos, kind)
		for h in halfs:
			if h.is_alive() and dist_m(h.global_position, pos) <= radius_m:
				h.hear(pos, kind)


## 噪声 → 世界里的声音（AudioStreamPlayer2D，按 RADIUS_M 衰减，闭眼也能定位）。
func _voice_noise(pos: Vector2, radius_m: float, kind: String) -> void:
	match kind:
		"step":
			sfx.play_at(step_sound(pos, is_slush(pos)), pos, -7.0, 0.09)
		"can":
			sfx.play_at("can", pos, -2.0)
		"search":
			sfx.play_at("rummage", pos, -9.0)
		"gun":
			sfx.play_at("gunshot", pos, 0.0, 0.03)
		"rabid":
			# 半径大的那声是追击时的嘶吼，小的是游荡时的低吼（NightRabid 用 4.5 / 3.2 区分）
			sfx.play_at("snarl" if radius_m > 4.0 else "growl", pos, -3.0)
		"half":
			sfx.play_at("moan", pos, -5.0)
		"hit":
			sfx.play_at("bite", pos, -2.0)


## 脚下是什么：冻雪泥 / 黑冰 → 冰面脆响；轨心 ±0.95m → 枕木与钢轨；其余 → 踩实的雪。
func step_sound(pos: Vector2, on_slush: bool) -> String:
	if on_slush:
		return "step_ice"
	if level_id in INTERIOR_LEVELS:
		# 室内：瓷砖 / 水磨石是脆的「咔」，湿混凝土与地坪漆是闷硬的一脚，不再是踩雪
		return "step_tile" if level_id == "canteen" else "step_concrete"
	var y := to_m(pos).y
	for band in rail_y:
		if absf(y - float(band)) <= STEP_RAIL_BAND:
			return "step_rail"
	return "step_snow"


## AI 脚步：按固定低频间隔出声（只在真的在动时）。各 AI 的 _physics_process 调它。
## 用节点自己的 velocity 判移动，不另设标记；nav 走直线撞墙时也不会「原地踏步」。
func ai_step(node: Node2D, delta: float) -> void:
	if state != "play" or node == null or not is_instance_valid(node):
		return
	var vel: Variant = node.get("velocity")
	if not (vel is Vector2) or (vel as Vector2).length() < 4.0:
		return
	var key := node.get_instance_id()
	var acc := float(_ai_step_t.get(key, 0.0)) + delta
	if acc < AI_STEP_INTERVAL:
		_ai_step_t[key] = acc
		return
	_ai_step_t[key] = 0.0
	ai_footstep(node.global_position, node)


## 一声 AI 脚步：los_clear 用 layer-1（墙 / 车厢，和子弹 / 视线同口径）判遮挡，
## 被挡住就走 NightSfx 的衰减口径（更低 db + 轻量延迟反射），不产生噪声半径 / 不惊动 AI。
func ai_footstep(pos: Vector2, source: Node2D = null) -> void:
	var clear := true
	if source != null and player != null and is_instance_valid(source):
		clear = los_clear(source.global_position, player.global_position, 1)
	var db := SfxScript.occluded_db(clear, AI_STEP_DB)
	var sname := step_sound(pos, is_slush(pos))
	if clear:
		sfx.play_at(sname, pos, db, 0.09)
	else:
		sfx.play_at_occluded(sname, pos, db, 0.09)

func damage_player(amount: float, _by: Node) -> void:
	if state != "play":
		return
	hp = maxf(0.0, hp - amount)
	downed_by_osk = is_instance_valid(_by) and _by.is_in_group("night_osk")
	hurt = 0.35
	# 被咬：颅内的闷响 + 定位在伤口上的撕咬声 + 一脚踹在镜头上
	sfx.play("bonejam", -8.0)
	add_shake(0.55)
	punch = 1.0
	emit_noise(player.global_position, 6.0, "hit", downed_by_osk)
	var injury := "枪击" if downed_by_osk else "被咬了"
	spawn_float(player.global_position + Vector2(0, -120), "-%d %s！" % [int(amount), injury], SovietUI.BLOOD_HI)
	if hp <= 0.0:
		_check_downed()


## 清杀队看见玩家后进入交火；发现本身不结束夜潜。
func on_soldier_opened_fire(_by: Node) -> void:
	if state != "play" or kill_squad_engaged:
		return
	kill_squad_engaged = true
	show_osk_bark("execute")
	spawn_float(player.global_position + Vector2(0, -148), "清杀队锁定了你！找掩体或还击。", SovietUI.BLOOD_HI)
	add_shake(0.32)


## 清杀兵射击：有枪声、枪线与玩家伤害；掩体会阻止其获得视线并开火。
func soldier_fire_player(s: Node2D, at: Vector2) -> void:
	if state != "play" or not is_instance_valid(s) or not s.has_method("is_alive") \
		or not bool(s.call("is_alive")):
		return
	var muzzle_light := s.get_node_or_null("Muzzle") as PointLight2D
	if muzzle_light != null:
		muzzle_light.energy = 3.2
	var origin: Vector2 = s.global_position + Vector2(0, -42)
	tracers.append({"from": origin, "to": at + Vector2(0, -40), "life": 0.07})
	emit_noise(s.global_position, 10.0, "gun")
	damage_player(10.0, s)

func on_soldier_fired(s: Node2D, at: Vector2) -> void:
	# 枪声的震动按距离衰减：贴脸 0.5，26 米外只剩 0.06 的闷响
	var d := dist_m(player.global_position, s.global_position)
	add_shake(clampf(0.5 * (1.0 - d / 26.0), 0.06, 0.5))
	emit_noise(s.global_position, 10.0, "gun")
	emit_noise(at, 3.0, "gun", true)      # 落点只画波纹
	# 弹头是穿过去的：`at`（目标的脚下）往后再啃一个雪孔。
	# 目标自己摊的血由 on_rabid_killed / on_half_killed 负责，这里不重复。
	if rng.randf() < 0.4:
		var beyond := at + (at - s.global_position).normalized() * rng.randf_range(14.0, 34.0)
		add_decal("bullet_snow", beyond, rng.randf_range(-PI, PI), "marks")

## 狂暴者起跳（NightRabid 从 windup 切到 lunge 时调）：嘶吼 + 近距离的一震。
func on_rabid_lunge(r: Node2D) -> void:
	sfx.play_at("snarl", r.global_position, -2.0)
	var d := dist_m(player.global_position, r.global_position)
	if d <= 9.0:
		add_shake(clampf(0.34 * (1.0 - d / 9.0), 0.05, 0.34))

## 狂暴者第一次看见你（NightRabid 从游荡切到 chase 时调）。
func on_rabid_spotted(r: Node2D) -> void:
	sfx.play_at("snarl", r.global_position, -1.0)
	if dist_m(player.global_position, r.global_position) <= 7.0:
		add_shake(0.18)

# ============================================================================
# 地面贴花层
# ============================================================================
## 地面贴花的正确变换 = diag(1, SQ) · R(angle)。
## 别写成 sprite.rotation + sprite.scale.y：Godot 节点变换是 T·R·S，scale 在局部空间
## 先作用，会跟着贴花一起转 —— θ=90° 时被压缩的那根轴就跑到 X 上，脚印会侧着贴。
## 这里逐列乘 SQ：R 的第一列是贴花的 +X（= 朝向），第二列是 +Y，两列都按 SQ 压。
## 恒等式：det = SQ（任何 θ 都成立，测试里就这么断言）。
## angle 必须传「地面角」——player.facing / atan2(m.y / SQ, m.x) 那套已经反压缩过；
## 拿像素方向 atan2(m.y, m.x) 进来会压两遍。
static func _ground_transform(angle: float, at: Vector2) -> Transform2D:
	var r := Transform2D(angle, Vector2.ZERO)
	return Transform2D(Vector2(r.x.x, r.x.y * SQ), Vector2(r.y.x, r.y.y * SQ), at)


## $Decals 的软兜底：脚本被单独实例化（测试 / 灰盒）时也放得下贴花，不至于崩。
func _decals_root() -> Node2D:
	var d := get_node_or_null("Decals") as Node2D
	if d == null:
		d = Node2D.new()
		d.name = "Decals"
		d.z_index = -1
		add_child(d)
	return d


## 往地面上贴一张。pool = "marks"（血泊 / 弹孔，不褪）或 "tracks"（脚印，fade 秒化掉）。
func add_decal(key: String, at: Vector2, angle := 0.0,
		pool := "marks", fade := 0.0, scale_factor: float = 1.0) -> Sprite2D:
	var tex: Texture2D = DECAL_TEX.get(key, null)
	if tex == null:
		return null
	var s := Sprite2D.new()
	s.texture = tex
	s.light_mask = 2                                  # 和 Ground 一致：只吃地面灯的投影
	# 贴花的锚点在纹理中心，抬 4 px 让印子压在脚下而不是长在小腿上
	var decal_transform := _ground_transform(angle, at + Vector2(0, -4))
	s.transform = Transform2D(decal_transform.x * scale_factor,
		decal_transform.y * scale_factor, decal_transform.origin)
	_decals_root().add_child(s)
	if pool == "tracks":
		_tracks.append(s)
		# 脚印淡出或被淘汰时，同步从队列移除。
		s.tree_exiting.connect(func(): _tracks.erase(s), CONNECT_ONE_SHOT)
		var life := fade if fade > 0.0 else DECAL_TRACK_FADE
		# 用 tween 淡出而不是每帧遍历数组：暂停 / 时间缩放都不会算漏
		var tw := s.create_tween()
		tw.tween_interval(life * 0.55)
		tw.tween_property(s, "modulate:a", 0.0, life * 0.45)
		tw.tween_callback(s.queue_free)
		while _tracks.size() > DECAL_TRACKS_CAP:
			var old: Sprite2D = _tracks.pop_front()
			if is_instance_valid(old):
				old.queue_free()
	else:
		_marks.append(s)
		while _marks.size() > DECAL_MARKS_CAP:
			var old: Sprite2D = _marks.pop_front()
			if is_instance_valid(old):
				old.queue_free()
	return s


## 踩一脚印子。NightPlayer / NightFollower 在落脚那一帧调，angle 传地面角。
## kind = "boot"（左右脚交替 + 向两侧偏）或 "paw"（狼犬的爪印，单串）。
## 返回贴出来的那张精灵，方便调用方 / 测试确认落点。
func footprint(at: Vector2, angle: float, kind := "boot") -> Sprite2D:
	var key := "paw"
	var off := Vector2.ZERO
	if kind == "boot":
		_boot_side = 1 - _boot_side
		key = "boot_l" if _boot_side == 0 else "boot_r"
		# 印子落在脚外侧：沿贴花局部 +Y（横向）偏半个脚宽
		var side := 1.0 if _boot_side == 1 else -1.0
		off = Vector2(-sin(angle), cos(angle) * SQ) * (DECAL_BOOT_SIDE_M * PPM * side)
	return add_decal(key, at + off, angle, "tracks")


## 一摊血。size = "s" / "m" / "l"，按倒下的是什么体型挑。
## 血落地就冻住了（暗红、不再流），所以这里只放静态贴花 + 一下很快就暗掉的热血溅。
func _splat(pos: Vector2, size := "m") -> void:
	var key := "blood_" + size
	if not DECAL_TEX.has(key):
		key = "blood_m"
	var scale_factor := 0.24 if size == "s" else (0.29 if size == "m" else 0.35)
	var blood_pos := _clamp_blood_position(pos)
	add_decal(key, blood_pos, rng.randf_range(-PI, PI), "marks", 0.0, scale_factor)
	# 边界别是正圆：一半的尸体旁边再甩一道拖痕
	if rng.randf() < 0.5:
		var trail_pos := _clamp_blood_position(blood_pos + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-6.0, 6.0)))
		add_decal("blood_trail", trail_pos, rng.randf_range(-PI, PI), "marks", 0.0, 0.18)
	# 血刚落地还亮着，一两秒后冻成上面那摊暗红 —— 用一张会褪的亮溅当过渡
	var flash := Sprite2D.new()
	flash.texture = TEX_BLOOD_SPLAT
	flash.light_mask = 2
	var flash_transform := _ground_transform(rng.randf_range(-PI, PI), blood_pos + Vector2(0, -4))
	flash.transform = Transform2D(flash_transform.x * 0.25, flash_transform.y * 0.25,
		flash_transform.origin)
	flash.modulate = Color(1.0, 1.0, 1.0, 0.85)
	_decals_root().add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "modulate:a", 0.0, 1.4)
	tw.tween_callback(flash.queue_free)


func _clamp_blood_position(pos: Vector2) -> Vector2:
	if cam == null:
		return pos
	# 最宽血池旋转后仍不越过相机限定的可玩区域。
	var margin := 64.0
	var left := float(cam.limit_left) + margin
	var top := float(cam.limit_top) + margin
	var right := float(cam.limit_right) - margin
	var bottom := float(cam.limit_bottom) - margin
	if right <= left or bottom <= top:
		return pos
	return Vector2(clampf(pos.x, left, right), clampf(pos.y, top, bottom))


## 弹孔落在什么材质上。碰撞体上写了 meta "surface" 就用它；
## 没写就按货场的实际构成掷骰：雪堆 0.5 / 木箱木枕 0.3 / 铁皮车厢 0.2。
func _bullet_key(col: Object) -> String:
	if col != null and is_instance_valid(col) and col.has_meta("surface"):
		var s := String(col.get_meta("surface"))
		if s == "snow" or s == "wood" or s == "metal":
			return "bullet_" + s
	var r := rng.randf()
	if r < 0.5:
		return "bullet_snow"
	return "bullet_wood" if r < 0.8 else "bullet_metal"


func on_rabid_killed(r: Node2D, by: String) -> void:
	_splat(r.global_position, "l")                 # 一百公斤的东西，血摊得最大
	r.set_meta("corpse_searched", true)
	if level_id == "canteen" and String(r.name) == "Rabid_Vasily" and by in ["player", "companion"] \
	and in_campaign and RaidBridge.sim != null:
		_set_campaign_flag("vasily_killed")
	var pocket_items := _roll_items(CORPSE_CATS, 2 if mate_id == "zakhar" else 1)
	for i in pocket_items.size():
		_spawn_item_drop(pocket_items[i], r.global_position + Vector2(22 + i * 16, 10 + i * 8))
	sfx.play_at("bonejam", r.global_position, -6.0)      # 一百公斤的东西倒在雪里
	if by == "player":
		rabid_kills += 1
		spawn_float(r.global_position + Vector2(0, -130), "亲手放倒 1 只狂暴者", SovietUI.BLOOD_HI)
	elif by == "companion":
		companion_kills += 1
		spawn_float(r.global_position + Vector2(0, -130), "伙伴协助放倒 1 只狂暴者", SovietUI.FROST)
	elif by != "":
		borrowed += 1
		spawn_float(r.global_position + Vector2(0, -130), "借刀杀人：清杀队替你清掉 1 只狂暴者", SovietUI.FROST)

func raise_alarm(pos: Vector2, _by: Node) -> void:
	sfx.play("radio", -4.0)
	sfx.play_at("klaxon", pos, -6.0)
	add_shake(0.3)
	spawn_float(pos + Vector2(0, -120), "探照灯锁定！", SovietUI.BLOOD_HI)
	for s in soldiers:
		if dist_m(s.global_position, pos) <= 30.0:
			s.alert_to(pos)

func show_osk_bark(kind: String) -> void:
	var data: Dictionary = Data.OSK_BARKS.get(kind, {})
	if data.is_empty():
		return
	var priority: int = {"warning": 1, "chase": 2, "execute": 3, "death": 4}.get(kind, 0)
	if _osk_bark_life > 0.45 and priority < _osk_bark_priority:
		return
	var lines: Array = data.get("lines", [])
	if lines.is_empty():
		return
	var line: Dictionary = lines[rng.randi_range(0, lines.size() - 1)]
	var mood := String(data.get("mood", "calm"))
	_osk_bark_life = 3.4 if kind != "death" else 4.2
	_osk_bark_priority = priority
	osk_last_bark = {"kind": kind, "mood": mood, "zh": String(line.get("zh", ""))}
	if _osk_bark_portrait != null:
		_osk_bark_portrait.texture = OSK_CONCEPT_PORTRAIT
	if _osk_bark_speaker != null:
		_osk_bark_speaker.text = "ОСК · " + String(data.get("speaker_zh", "清杀队"))
	if _osk_bark_label != null:
		_osk_bark_label.text = String(line.get("zh", ""))
	if _osk_bark_panel != null:
		_osk_bark_panel.visible = true

func on_soldier_warning(_s: Node) -> void:
	show_osk_bark("warning")
	sfx.play("radio", -8.0)

func on_soldier_alert(_s: Node) -> void:
	if mate_id == "zakhar" and not _zakhar_betrayed:
		_betray_zakhar(_s)
	show_osk_bark("chase")
	sfx.play("radio", -3.0)          # 面具里的电台叫了一声：他们开始喊人了
	add_shake(0.16)


func _betray_zakhar(source: Node) -> void:
	_zakhar_betrayed = true
	if is_instance_valid(follower):
		follower.queue_free()
	follower = null
	for s in soldiers:
		if s == source or not s.is_alive():
			continue
		s.alert_to(player.global_position, false)
	spawn_float(player.global_position + Vector2(0, -158),
		"扎哈尔用扩音器报出你的位置，转投了清杀队。", SovietUI.SIGNAL)

func _check_downed() -> void:
	## 古丽娅「每夜救一次重伤」：本夜带古丽娅且急救还没用过，hp 归零不死、拉回 40。
	if mate_id == "gulya" and not _gulya_used:
		_gulya_used = true
		hp = 40.0
		spawn_float(player.global_position + Vector2(0, -150), "古丽娅急救：这一夜她把你拉了回来", SovietUI.CRT)
		return
	_end("downed")


func _end(reason: String) -> void:
	state = reason
	player.frozen = true
	# 环境的节拍也停下：别让画面在某次爆燃的红里定格
	beat_phase = ""
	beat_flare = 0.0
	if beat_rake != null and is_instance_valid(beat_rake):
		beat_rake.queue_free()
		beat_rake = null
	muzzle_t = 0.0
	reload_left = 0.0
	if _flash_sprite != null:
		_flash_sprite.visible = false
	sfx.set_tension(0.0)             # 心跳停下：这一夜已经结束了
	match reason:
		"extracted":
			sfx.play("beep")
			add_shake(0.12)
		"dawn":
			sfx.play("dawn_horn", -2.0)
			add_shake(0.18)
		"abort":
			sfx.play("thirst")
		"frozen":
			sfx.play("freeze", -2.0)
			add_shake(0.25)
		"downed":
			sfx.play("bonejam", -2.0)
			add_shake(0.7)

# P1 / M1: 把夜潜结果收成 RaidResult，交 CampaignSim.submit_raid_result 唯一入口结算，
#     再切回 campaign.tscn（_ready 会 take_sim 取回原 sim）。
func _return_to_campaign(reason: String) -> void:
	if not in_campaign:
		return
	if not END_STATES.has(reason):
		return                      # 过场 / 交互 / 改装面板里的 Enter / Esc 不是结束夜潜
	var sim = RaidBridge.sim
	if sim == null:
		RaidBridge.clear()
		get_tree().change_scene_to_file("res://scenes/campaign.tscn")
		return
	if sim.raid == null:
		# 这一局已经结算（按钮与 Enter 同帧等重复触发）：只回战役，保留桥上的 sim，不再结算。
		get_tree().change_scene_to_file("res://scenes/campaign.tscn")
		return
	if reason == "extracted" and is_instance_valid(_coach):
		_coach.finish()
	sim.submit_raid_result(build_raid_result(reason))
	get_tree().change_scene_to_file("res://scenes/campaign.tscn")

## 把这一夜的局部状态收成 RaidResult（M1 / T02）；不写任何战役状态，结算由 CampaignSim 负责。
## 剧情进度（目标达成、庄园 / 档案槽位、鹰嘴崖救援范围）夜里记在当局容器 sim.raid 上，这里一并带走。
func build_raid_result(reason: String):
	var settlement_reason: String = RaidResultScript.normalize_reason(reason)
	var sim = RaidBridge.sim
	var R = sim.raid if sim != null else null
	var res
	if R != null:
		res = RaidResultScript.from_raid_sim(R, settlement_reason)
	else:
		res = RaidResultScript.create()
		res.reason = settlement_reason
		res.loc_id = level_id
	var cfg_id := String(RaidBridge.cfg.get("raid_id", ""))
	if cfg_id != "":
		res.raid_id = cfg_id
	res.pack.clear()
	for id in pack:
		res.pack.append(String(id))
	res.refund_load = {}        # 携带消耗品出发时已并入 pack，结算不再重复归还
	res.hp = hp
	res.warmth = warmth
	res.half_saved = half_saved
	res.killed = borrowed + rabid_kills + companion_kills    # 借刀、亲手击杀、伙伴协助击杀
	# 枪里的余弹带回去（战役结算里武器行显示「弹匣 / 备弹」）
	var wv: Variant = R.weapon if R != null else RaidBridge.cfg.get("weapon", "")
	var campaign_weapon: String = String((wv as Dictionary).get("id", "")) if wv is Dictionary else String(wv)
	match campaign_weapon:
		"mosin":
			res.ammo = int(mag.get("rifle", 0)) + int(reserve.get("rifle", 0))
		"shotgun":
			res.ammo = int(mag.get("shotgun", 0)) + int(reserve.get("shotgun", 0))
	res.looted = _count_searched()
	res.total_cont = containers.size()
	res.events.clear()
	if not pack.is_empty():
		res.add_event("good", "带回 %d 件物资" % pack.size(), "Brought back %d items" % pack.size())
	if half_saved > 0:
		res.add_event("good", "救下半人 %d 名" % half_saved, "Saved %d half-humans" % half_saved)
	if borrowed > 0:
		res.add_event("knife", "借刀杀人 ×%d" % borrowed, "Borrowed knife ×%d" % borrowed)
	if rabid_kills > 0:
		res.add_event("good", "亲手放倒狂暴者 ×%d" % rabid_kills, "Rabids put down ×%d" % rabid_kills)
	if companion_kills > 0:
		res.add_event("good", "伙伴协助击杀 ×%d" % companion_kills, "Companion assists ×%d" % companion_kills)
	if soldier_kills > 0:
		res.add_event("witness", "打死清杀兵 ×%d" % soldier_kills, "OSK soldiers killed ×%d" % soldier_kills)
	if half_lost > 0:
		res.add_event("witness", "清杀队误杀半人 %d 名" % half_lost, "OSK gunned down %d half-humans" % half_lost)
	if settlement_reason == "dawn":
		res.add_event("note", "天亮前没回到撤离点：只带得回一半。", "Caught by dawn: only half the haul comes home.")
	# 道德账：结算入口一次性入账
	res.conscience_delta = conscience
	res.tally_delta = tally
	res.tally_reason_zh = "夜潜%s：亲手灭口" % level_zh
	res.tally_reason_en = "%s: mercy kill" % level_en
	res.sound_on = not muted        # 战役里的音效开关跟着人走
	res.weapon_mods = weapon_mods.duplicate(true)
	if first_coldstore_visit:
		res.coldstore_trace = COLDSTORE_TRACE in landmark_seen
	if osk_rifle_recovered:
		res.salvaged_weapons.append("mosin")
	for f in campaign_flags_set:
		res.flags_set.append(f)
	for k in campaign_seen_set:
		res.seen_set.append(k)
	return res

## T04：夜里触发的永久旗标 / 看完的引导先记在本地，收场时随 RaidResult 一次提交，不再直接改战役。
var campaign_flags_set: Array[String] = []
var campaign_seen_set: Array[String] = []

func _set_campaign_flag(flag: String) -> void:
	if not campaign_flags_set.has(flag):
		campaign_flags_set.append(flag)

## 战役里已有，或这一夜已经触发过。
func _campaign_flag(flag: String) -> bool:
	if campaign_flags_set.has(flag):
		return true
	return in_campaign and RaidBridge.sim != null and bool(RaidBridge.sim.flags.get(flag, false))

## 当前战役这一局的当局容器（RaidSim，夜里记剧情进度用）；独立跑 / 已结算时为 null。
func _campaign_attempt():
	if in_campaign and RaidBridge.sim != null:
		return RaidBridge.sim.raid
	return null


func _count_searched() -> int:
	var n := 0
	for c in containers:
		if bool(c.get_meta("searched", false)):
			n += 1
	return n

# ============================================================================
# 暂停菜单（Esc）：SceneTree.paused 冻结世界；放弃夜潜 / 退出游戏走这里
# ============================================================================
func open_pause() -> void:
	if state != "play":
		return
	if _pause == null:
		_pause = PauseMenuScript.new()
		_pause.name = "PauseMenu"
		_pause.abort_requested.connect(_on_pause_abort)
		_pause.quit_requested.connect(_on_pause_quit)
		add_child(_pause)
	if in_campaign:
		_pause.abort_label = _tr("放弃这次夜潜", "Abort Night Raid")
		_pause.abort_hint = _tr("背包清空，活着回 602 室", "Pack emptied; return alive to Room 602")
	else:
		_pause.abort_label = _tr("返回战役", "Return to Campaign")
		_pause.abort_hint = _tr("F2 独立跑：回到战役标题页", "Standalone run: return to title screen")
	_pause.set_lang("en" if _is_en() else "zh")
	search_target = null
	search_prog = 0.0
	extract_prog = 0.0
	_pause.open()


func close_pause() -> void:
	if _pause != null:
		_pause.close()


func is_paused() -> bool:
	return _pause != null and _pause.is_open()


func _on_pause_abort() -> void:
	if in_campaign:
		_end("abort")
	else:
		get_tree().change_scene_to_file("res://scenes/campaign.tscn")


## 退出游戏：战役存档停在出发前的 602 室（夜潜中途不存档），这一夜等于没发生。
func _on_pause_quit() -> void:
	get_tree().paused = false
	RaidBridge.clear()
	get_tree().quit()


# ============================================================================
# 输入
# ============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if state == "modding":
			match k:
				KEY_1, KEY_KP_1:
					_toggle_weapon_mod("suppressor")
				KEY_2, KEY_KP_2:
					_toggle_weapon_mod("scope")
				KEY_ESCAPE, KEY_T:
					_close_weapon_mod_panel()
			get_viewport().set_input_as_handled()
			return
		if state == "interaction":
			match k:
				KEY_1, KEY_KP_1:
					_choose_interaction(0)
				KEY_2, KEY_KP_2:
					_choose_interaction(1)
				KEY_3, KEY_KP_3:
					_choose_interaction(2)
				KEY_4, KEY_KP_4:
					_choose_interaction(3)
				KEY_ESCAPE:
					_close_interaction()
			get_viewport().set_input_as_handled()
			return
		if state == "choice":
			match k:
				KEY_1, KEY_KP_1:
					choose(0)
				KEY_2, KEY_KP_2:
					choose(1)
				KEY_3, KEY_KP_3:
					choose(2)
				KEY_ESCAPE:
					close_choice()
			get_viewport().set_input_as_handled()
			return
		match k:
			KEY_F3:
				# 调试层只由 Overlay 读，关掉时和原来画面逐像素一致。
				debug_draw = not debug_draw
			KEY_Q:
				# 夜潜里 Q 是背后处决（room A 的喝水在 Main.gd，另一套场景）。
				if state == "play":
					try_execute()
			KEY_F:
				if state == "play":
					player.toggle_flashlight()
					sfx.play("wedge")
			KEY_G:
				if state == "play":
					_throw_can(get_global_mouse_position())
			KEY_Z:
				if state == "play":
					use_hot_water()
			KEY_H:
				if state == "play":
					use_bandage()
			KEY_M:
				muted = not muted
				sfx.set_muted(muted)
				AudioServer.set_bus_mute(0, muted)
			KEY_T:
				if state == "play":
					_open_weapon_mod_panel()
			KEY_C:
				if state == "play" and mate_id == "yelena":
					_command_yelena_stop()
			KEY_V:
				if state == "play" and mate_id == "zakhar":
					_rob_nearest_target()
			KEY_1, KEY_KP_1, KEY_2, KEY_KP_2, KEY_3, KEY_KP_3, KEY_4, KEY_KP_4:
				# 1~4 换家伙（撬棍 / ТТ / 莫辛 / 双管）—— 只切已经到手的
				if state == "play":
					var slot := {KEY_1: 0, KEY_KP_1: 0, KEY_2: 1, KEY_KP_2: 1,
						KEY_3: 2, KEY_KP_3: 2, KEY_4: 3, KEY_KP_4: 3}
					if slot.has(k):
						swap_weapon(int(slot[k]))
			KEY_F5:
				# 独立地图允许重开，战役通过结算记账。
				if not in_campaign:
					get_tree().reload_current_scene()
			KEY_ESCAPE:
				if state == "play":
					open_pause()
					get_viewport().set_input_as_handled()
				elif END_STATES.has(state):
					# 只在真正结束后回写结算／重开；过场输入由过场接管。
					if in_campaign:
						_return_to_campaign(state)
					else:
						get_tree().reload_current_scene()
			KEY_ENTER, KEY_KP_ENTER:
				if END_STATES.has(state):
					if in_campaign:
						_return_to_campaign(state)
					else:
						get_tree().reload_current_scene()


func _command_yelena_stop() -> void:
	if _yelena_stop_cooldown > 0.0:
		spawn_float(player.global_position + Vector2(0, -120),
			"叶莲娜还需要 %.0f 秒才能再次发令" % ceilf(_yelena_stop_cooldown), SovietUI.SLATE)
		return
	var best: Node2D = null
	var bd := YELENA_STOP_RANGE
	for s in soldiers:
		if not s.is_alive():
			continue
		var d := dist_m(player.global_position, s.global_position)
		if d >= bd or not los_clear(player.global_position, s.global_position, 1):
			continue
		bd = d
		best = s
	if best == null:
		spawn_float(player.global_position + Vector2(0, -120), "叶莲娜看不到可下令的清杀兵", SovietUI.SLATE)
		return
	best.call("command_stop", YELENA_STOP_SECONDS)
	_yelena_stop_cooldown = YELENA_STOP_COOLDOWN
	spawn_float(best.global_position + Vector2(0, -122), "叶莲娜喝令：停步！", SovietUI.FROST)
	sfx.play("radio", -10.0)


func use_hot_water() -> bool:
	var slot := pack.find("water")
	if slot < 0:
		spawn_float(player.global_position + Vector2(0, -122), _tr("热水壶已经空了", "Your water flask is empty"), SovietUI.SLATE)
		return false
	if warmth >= 99.5:
		spawn_float(player.global_position + Vector2(0, -122), _tr("体温尚暖，先把热水留给更冷的时候", "Still warm enough — save the flask for later"), SovietUI.SLATE)
		return false
	_remove_pack_item(slot)
	warmth = minf(100.0, warmth + 22.0)
	spawn_float(player.global_position + Vector2(0, -126), _tr("喝口热水 · 体温 +22", "Drank hot water · Warmth +22"), SovietUI.SIGNAL)
	sfx.play("rummage", -6.0)
	return true


func use_bandage() -> bool:
	var slot := pack.find("band")
	if slot < 0:
		spawn_float(player.global_position + Vector2(0, -122), _tr("背包里没有绷带", "No bandages in pack"), SovietUI.SLATE)
		return false
	if hp >= 99.5:
		spawn_float(player.global_position + Vector2(0, -122), _tr("伤势已稳，无需再用绷带", "Health is full — no bandage needed"), SovietUI.SLATE)
		return false
	_remove_pack_item(slot)
	hp = minf(100.0, hp + 26.0)
	spawn_float(player.global_position + Vector2(0, -126), _tr("缠上绷带 · 生命 +26", "Applied bandage · Health +26"), SovietUI.FROST)
	sfx.play("rummage", -6.0)
	return true


func _rob_nearest_target() -> void:
	var h = nearest_half()
	if h != null and bool(h.get_meta("zakhar_robbed", false)):
		h = null
	var m := nearest_market()
	var half_dist := dist_m(player.global_position, h.global_position) if h != null else INF
	var market_dist := dist_m(player.global_position, m.global_position) if m != null else INF
	if h != null and half_dist <= market_dist:
		_rob_half(h)
	elif m != null:
		_rob_market(m)
	else:
		spawn_float(player.global_position + Vector2(0, -120), "附近没有能下手的商人或半人", SovietUI.SLATE)


func _rob_market(m: Node2D) -> void:
	var key := m.get_instance_id()
	if bool(robbed_markets.get(key, false)):
		spawn_float(m.global_position + Vector2(0, -110), "扎哈尔已经翻过这个摊位", SovietUI.SLATE)
		return
	robbed_markets[key] = true
	market_used = true
	_award_loot_items(_roll_items(["food", "med", "val"], 2), m.global_position, "扎哈尔抢走商人物资")
	spawn_float(m.global_position + Vector2(0, -142), "摊主：抓住那个戴蓝臂章的！", SovietUI.SIGNAL)
	emit_noise(m.global_position, 5.0, "search")
	sfx.play("radio", -7.0)


func _rob_half(h: Node2D) -> void:
	if bool(h.get_meta("zakhar_robbed", false)):
		spawn_float(h.global_position + Vector2(0, -100), "扎哈尔已经翻过他的口袋", SovietUI.SLATE)
		return
	h.set_meta("zakhar_robbed", true)
	if h.has_method("flee_from"):
		h.call("flee_from", player.global_position)
	_award_loot_items(_roll_items(CORPSE_CATS, 2), h.global_position, "扎哈尔抢走半人物资")
	emit_noise(h.global_position, 4.0, "search")


func _throw_can(target: Vector2) -> void:
	if cans <= 0:
		spawn_float(player.global_position + Vector2(0, -120), "没有空罐头了", SovietUI.SLATE)
		return
	var from: Vector2 = player.global_position
	var d := to_m(target - from)
	if d.length() > CAN_RANGE:
		d = d.normalized() * CAN_RANGE
		target = from + Vector2(d.x * PPM, d.y * PPM * SQ)
	cans -= 1
	sfx.play_at("can_throw", from, -8.0)
	thrown.append({"from": from, "to": target, "t": 0.0, "dur": 0.25 + d.length() / CAN_RANGE * 0.5})

# ============================================================================
# 战斗（P5）：撬棍 / ТТ-33 / 莫辛纳甘 / 截短双管
# ============================================================================
## 战役里的武器 id（CampaignData.WEAPONS）→ 军械库 id。
## 砍骨刀不是撬棍，但都是「贴上去、安静、慢」的一类，共用手感。
const CARRY_MAP := {
	"fist": "crowbar", "crowbar": "crowbar", "cleaver": "crowbar",
	"shotgun": "shotgun", "mosin": "rifle",
}

## 开场带什么：撬棍永远在；枪按战役里已经拼出来的算，F2 独立跑给手枪 + 步枪做验收。
func _init_weapons() -> void:
	weapons.clear()
	mag.clear()
	reserve.clear()
	_add_weapon("crowbar")
	var carried: Array[String] = []
	if in_campaign:
		# CampaignSim.depart() 写的是整张武器表（RaidSim 也按 Dictionary 读），F2 单独跑时才可能是 id 字符串
		var wv: Variant = RaidBridge.cfg.get("weapon", "crowbar")
		var bridged: String = String(wv.get("id", "crowbar")) if wv is Dictionary else String(wv)
		carried.append(String(CARRY_MAP.get(bridged, "crowbar")))
		carried.append("pistol")            # 缴获的 ТТ 是阿列克谢的底牌
	else:
		carried = ["pistol", "rifle"]
	for id in carried:
		_add_weapon(String(id))
	w_idx = 0
	for i in weapons.size():
		if weapons[i] != "crowbar":
			w_idx = i
			break
	weapon = weapons[w_idx]

	# 手里的家伙：一张会跟着朝向转的精灵 + 枪口焰 + 一点补光
	_w_sprite = Sprite2D.new()
	_w_sprite.name = "Weapon"
	_w_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_w_sprite.light_mask = 2
	_w_sprite.centered = false
	player.add_child(_w_sprite)
	player.move_child(_w_sprite, player.sprite.get_index())

	_flash_sprite = Sprite2D.new()
	_flash_sprite.name = "MuzzleFlash"
	_flash_sprite.texture = load("res://art/50_vfx/VFX_MuzzleFlash_Sheet.png")
	_flash_sprite.hframes = 4
	_flash_sprite.light_mask = 2
	_flash_sprite.z_index = 3
	_flash_sprite.visible = false
	player.add_child(_flash_sprite)

	_flash_light = PointLight2D.new()
	_flash_light.name = "MuzzleLight"
	_flash_light.texture = TEX_GLOW
	_flash_light.texture_scale = 2.2
	_flash_light.energy = 0.0
	_flash_light.light_mask = 3
	player.add_child(_flash_light)
	_pose_weapon(true)


func _add_weapon(id: String) -> void:
	if not Arsenal.has(id) or weapons.has(id):
		return
	weapons.append(id)
	mag[id] = Arsenal.start_mag(id)
	reserve[id] = Arsenal.start_reserve(id)


func cur_w() -> Dictionary:
	var w: Dictionary = Arsenal.spec(weapon).duplicate(true)
	var installed: Array = weapon_mods.get(weapon, [])
	if installed.has("suppressor"):
		w["noise"] = float(w.get("noise", 0.0)) * 0.28
		w["sound_db"] = -11.0
	if installed.has("scope"):
		w["reach"] = float(w.get("reach", 0.0)) * 1.45
		w["dmg"] = float(w.get("dmg", 0.0)) * 1.2
		w["spread"] = float(w.get("spread", 0.0)) * 0.72
	return w


func _mod_compatible(mod_id: String, weapon_id: String) -> bool:
	if not Arsenal.is_gun(weapon_id):
		return false
	if mod_id == "suppressor":
		return weapon_id in ["pistol", "rifle"]
	if mod_id == "scope":
		return weapon_id == "rifle"
	return false


func _mod_installed(weapon_id: String, mod_id: String) -> bool:
	var installed: Array = weapon_mods.get(weapon_id, [])
	return installed.has(mod_id)


func _toggle_weapon_mod(mod_id: String) -> void:
	if not _mod_compatible(mod_id, weapon):
		spawn_float(player.global_position + Vector2(0, -125),
			"這件改造不適用於" + Arsenal.name_zh(weapon), SovietUI.SIGNAL)
		return
	var installed: Array = weapon_mods.get(weapon, []).duplicate()
	if installed.has(mod_id):
		if pack.size() >= bag_max:
			spawn_float(player.global_position + Vector2(0, -125), "背包已滿，無法拆下改造件", SovietUI.SIGNAL)
			return
		installed.erase(mod_id)
		pack.append(mod_id)
		spawn_float(player.global_position + Vector2(0, -125), "已拆下" + item_name(mod_id), SovietUI.FROST)
	else:
		var slot := pack.find(mod_id)
		if slot < 0:
			spawn_float(player.global_position + Vector2(0, -125), "背包里没有" + item_name(mod_id), SovietUI.SIGNAL)
			return
		_remove_pack_item(slot)
		installed.append(mod_id)
		spawn_float(player.global_position + Vector2(0, -125), "已装上" + item_name(mod_id), SovietUI.FROST)
	if installed.is_empty():
		weapon_mods.erase(weapon)
	else:
		weapon_mods[weapon] = installed
	_pose_weapon(true)
	_refresh_weapon_mod_panel()


func _open_weapon_mod_panel() -> void:
	if state != "play" or _weapon_mod_panel == null:
		return
	state = "modding"
	player.frozen = true
	_refresh_weapon_mod_panel()
	_weapon_mod_panel.visible = true
	sfx.play("click", -10.0)


func _close_weapon_mod_panel() -> void:
	if _weapon_mod_panel != null:
		_weapon_mod_panel.visible = false
	if state == "modding":
		state = "play"
		player.frozen = false
	sfx.play("click", -10.0)


func _refresh_weapon_mod_panel() -> void:
	if _weapon_mod_label == null:
		return
	var suppressor_ok := _mod_compatible("suppressor", weapon)
	var scope_ok := _mod_compatible("scope", weapon)
	var suppressor_line := "已安装" if _mod_installed(weapon, "suppressor") else "背包 %d" % pack.count("suppressor")
	var scope_line := "已安装" if _mod_installed(weapon, "scope") else "背包 %d" % pack.count("scope")
	_weapon_mod_label.text = "当前武器：%s\n\n[1] 消音器：%s%s\n    枪声传播距离降低 72%%\n\n[2] 狙击镜：%s%s\n    仅步枪可用 · 射程 +45%% · 伤害 +20%%\n\nEsc / T 关闭" % [
		Arsenal.name_zh(weapon),
		"可装/可拆" if suppressor_ok else "不适用", " · " + suppressor_line if suppressor_ok else "",
		"可装/可拆" if scope_ok else "不适用", " · " + scope_line if scope_ok else "",
	]


func cur_is_gun() -> bool:
	return Arsenal.is_gun(weapon)


## 已经到手的武器列表（HUD 的 1~4 槽位用）
func weapon_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in Arsenal.ORDER.size():
		var id := String(Arsenal.ORDER[i])
		out.append({"id": id, "owned": weapons.has(id), "slot": i + 1,
			"label": Arsenal.short_zh(id)})
	return out


func swap_weapon(slot: int) -> void:
	var order := Arsenal.ORDER
	if slot < 0 or slot >= order.size():
		return
	var id := String(order[slot])
	if not weapons.has(id) or id == weapon:
		return
	weapon = id
	w_idx = slot
	reload_left = 0.0
	cool = 0.0
	swing_t = 0.0
	muzzle_t = 0.0
	_flash_sprite.hide()
	_flash_light.energy = 0.0
	_pose_weapon(true)
	sfx.play("click", -10.0)
	spawn_float(player.global_position + Vector2(0, -120), Arsenal.name_zh(id), SovietUI.OCHRE)


func _pose_weapon(refresh_texture := false) -> void:
	if _w_sprite == null:
		return
	var w := cur_w()
	if refresh_texture or _w_sprite.texture == null:
		_w_sprite.texture = load(String(w.get("tex", "")))
	var dir := _m_dir_px(_aim_vec())
	var row: int = player.sprite.frame / player.sprite.hframes
	var hand := Vector2(15, -33)
	if row == 1:
		hand.x = -5.0 if player.sprite.flip_h else 5.0
	elif row == 2:
		hand.x = -15.0
	if player.crouching:
		hand.y += 3.0
	var s := float(w.get("scale", 0.5))
	var grip: Vector2 = w["grip"]
	var flip: bool = dir.x < 0.0
	_w_sprite.position = hand
	_w_sprite.z_index = 0 if row == 2 else 2
	_w_sprite.scale = Vector2(s, s)
	_w_sprite.rotation = dir.angle() + float(w.get("hold_rot", 0.0)) * (-1.0 if flip else 1.0)
	_w_sprite.flip_v = flip
	_w_sprite.offset = Vector2(-grip.x, grip.y - _w_sprite.texture.get_height() if flip else -grip.y)


## 每帧的战斗状态：冷却 / 收尾装填 / 握枪姿势 / 枪口焰衰减 / 攻击输入。
func _update_combat(delta: float) -> void:
	cool = maxf(0.0, cool - delta)
	swing_t = maxf(0.0, swing_t - delta)
	muzzle_t = maxf(0.0, muzzle_t - delta)
	_exec_cd = maxf(0.0, _exec_cd - delta)
	_update_execute(delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()
	_pose_weapon()
	var w := cur_w()
	if _flash_sprite != null:
		_flash_sprite.visible = muzzle_t > 0.0
		if muzzle_t > 0.0:
			var k := clampf(1.0 - muzzle_t / 0.07, 0.0, 0.999)
			_flash_sprite.frame = int(k * 4.0)
			var muzzle_offset: Vector2 = w.get("muzzle", w["grip"]) - w["grip"]
			if _w_sprite.flip_v:
				muzzle_offset.y = -muzzle_offset.y
			var muzzle_pos := _w_sprite.transform * muzzle_offset
			_flash_sprite.position = muzzle_pos + Vector2.from_angle(_w_sprite.rotation) * (8.0 + 8.0 * k)
			_flash_light.position = muzzle_pos
			_flash_sprite.scale = Vector2(0.55, 0.55)
	if _flash_light != null:
		_flash_light.energy = 2.6 * clampf(muzzle_t / 0.07, 0.0, 1.0)
	if Input.is_action_just_pressed("reload"):
		start_reload()
	if player.frozen:
		return
	if String(w.get("kind", "melee")) == "melee":
		if Input.is_action_pressed("attack_primary") and cool <= 0.0:
			melee_swing()
		return
	if Input.is_action_just_pressed("attack_primary"):
		shoot()


## 朝向：地面坐标里指向鼠标的单位向量（y 已除以压缩比）。
func _aim_vec() -> Vector2:
	return Vector2(cos(player.facing), sin(player.facing))


func start_reload() -> void:
	if not cur_is_gun():
		return
	if reload_left > 0.0:
		return
	var id := weapon
	if int(mag.get(id, 0)) >= int(cur_w().get("mag", 0)):
		return
	if int(reserve.get(id, 0)) <= 0:
		sfx.play("click", -8.0)
		spawn_float(player.global_position + Vector2(0, -120), "没有备用弹药了", SovietUI.ASH)
		return
	reload_left = float(cur_w().get("reload", 1.4))
	sfx.play("reload", -3.0)
	emit_noise(player.global_position, 4.0, "search")


func _finish_reload() -> void:
	var id := weapon
	var cap := int(cur_w().get("mag", 0))
	var have := int(mag.get(id, 0))
	var pool := int(reserve.get(id, 0))
	var need := cap - have
	var take := mini(need, pool)
	mag[id] = have + take
	reserve[id] = pool - take
	sfx.play("click", -12.0)


func shoot() -> void:
	if reload_left > 0.0 or cool > 0.0:
		return
	var w := cur_w()
	var id := weapon
	if int(mag.get(id, 0)) <= 0:
		sfx.play("click", -6.0)
		start_reload()
		return
	mag[id] = int(mag.get(id, 0)) - 1
	cool = 1.0 / maxf(0.2, float(w.get("rate", 2.0)))
	muzzle_t = 0.07
	var noise := float(w.get("noise", 26.0))
	var origin: Vector2 = player.global_position + Vector2(0, -40)
	# 声纹 + AI：枪声自己不听「gunshot」，用这支枪的音色（步枪 / 双管各有各的响）
	sfx.play_at(String(w.get("sfx", "gunshot")), origin, float(w.get("sound_db", 0.0)), 0.02)
	emit_noise(player.global_position, noise, "gun", true)
	for s in soldiers:
		if s.is_alive() and dist_m(s.global_position, player.global_position) <= noise * 0.8:
			s.alert_to(player.global_position)          # 枪声：整片巡逻朝你压过来
	add_shake(clampf(0.22 + float(w.get("dmg", 40.0)) / 600.0, 0.2, 0.42))
	punch = 0.5
	casings.append({"pos": origin + Vector2(cos(player.facing - 1.2) * 10.0, -18.0),
		"vel": Vector2(randf_range(-40.0, 40.0), randf_range(-90.0, -40.0)), "life": 1.1})
	# 逐颗弹丸做命中
	var pellets := int(w.get("pellets", 1))
	var spread := float(w.get("spread", 1.0))
	var reach := float(w.get("reach", 16.0))
	var dmg := float(w.get("dmg", 40.0))
	for i in pellets:
		var ang: float = float(player.facing) + deg_to_rad(randf_range(-spread, spread))
		_cast_shot(origin, Vector2(cos(ang), sin(ang)), reach, dmg)


## 一发（或一颗弹丸）：先看有没有打到人，再看打到哪儿。
func _cast_shot(origin: Vector2, dir: Vector2, reach_m: float, dmg: float) -> void:
	var hit := _hit_enemy(origin, dir, reach_m)
	var stop := _ray_stop(origin, dir, reach_m)
	var to: Vector2 = stop["pos"]
	if not hit.is_empty():
		var node: Node2D = hit["node"]
		to = origin + _m_dir_px(dir) * (float(hit["t"]) * PPM)
		_damage_enemy(node, dmg, "player")
		hit_marks.append({"pos": node.global_position + Vector2(0, -46), "life": 0.45,
			"kill": node.has_method("is_alive") and not node.is_alive()})
		_spawn_vfx(TEX_BLOOD, to, 0.9, 0.35)
	else:
		_spawn_vfx(TEX_SPARK, to, 0.75, 0.2)
		# 只在真的打到东西时才留孔。打空了 to 是弹道尽头（半空里的一个点），
		# 在那儿贴弹孔会有一排洞浮在天上。
		if stop["hit"]:
			# 射线从胸口出去，命中点在墙/车厢的中腰。贴花是贴地的，
			# 所以去掉 40 px 的胸高偏移，让洞落在墙脚的地面上。
			add_decal(_bullet_key(stop["col"]), Vector2(to.x, to.y + 40.0),
				rng.randf_range(-PI, PI), "marks")
	tracers.append({"from": origin, "to": to, "life": 0.07})


func _m_dir_px(dir: Vector2) -> Vector2:
	return Vector2(dir.x, dir.y * SQ).normalized()


## 子弹会被什么挡住：只有墙 / 车厢 / 大件（物理层 1）。
## 返回 {pos, hit, col}。hit = false 表示这一枪打空了（弹道飞到 reach 尽头），
## 调用方靠这个位区分「打到墙」和「飞到天上」，别拿 pos 直接当弹着点。
func _ray_stop(origin: Vector2, dir: Vector2, reach_m: float) -> Dictionary:
	var dpx := _m_dir_px(dir)
	var to := origin + dpx * (reach_m * PPM)
	var q := PhysicsRayQueryParameters2D.create(origin, to, 1)
	var res := get_world_2d().direct_space_state.intersect_ray(q)
	if res.is_empty():
		return {"pos": to, "hit": false, "col": null}
	return {"pos": res["position"], "hit": true, "col": res.get("collider")}


## 射线上的第一个活人（含清杀兵 / 狂暴者 / 半人）。返回 {node, t}，t 为逻辑米。
func _hit_enemy(origin: Vector2, dir: Vector2, reach_m: float) -> Dictionary:
	var best := {}
	var bd := reach_m
	for e in _combat_targets():
		# 枪从胸口高度出去：目标也按胸口高度算，别让「脚的偏移」变成固定偏斜
		var rel := to_m((e.global_position + Vector2(0, -40)) - origin)
		var distance := rel.dot(dir)
		if distance <= 0.15 or distance > reach_m:
			continue
		var perp := absf(rel.cross(dir))
		if perp > _hit_radius(e):
			continue
		if not los_clear(origin, e.global_position, 1):
			continue
		if distance < bd:
			bd = distance
			best = {"node": e, "t": distance}
	return best


func _combat_targets() -> Array:
	var out: Array = []
	for s in soldiers:
		if s.is_alive():
			out.append(s)
	for r in rabids:
		if r.is_alive():
			out.append(r)
	for h in halfs:
		if h.is_alive():
			out.append(h)
	return out


func _hit_radius(e: Node) -> float:
	if e.is_in_group("night_osk"):
		return float(Arsenal.HIT_R["soldier"])
	if e.is_in_group("night_rabid"):
		return float(Arsenal.HIT_R["rabid"])
	return float(Arsenal.HIT_R["half"])


func _damage_enemy(e: Node, dmg: float, by: String, melee := false) -> void:
	if not e.has_method("hit"):
		return
	# 命中确认：停帧、暖白闪、镜头推近与更明显的受击震动；不改伤害判定。
	var spr = e.get("sprite")
	if spr is Sprite2D:
		spr.modulate.r = 2.4
		spr.modulate.g = 1.9
		spr.modulate.b = 1.35
		var flash: Tween = spr.create_tween().set_parallel(true)
		flash.tween_property(spr, "modulate:r", 1.0, 0.13)
		flash.tween_property(spr, "modulate:g", 1.0, 0.13)
		flash.tween_property(spr, "modulate:b", 1.0, 0.13)
	e.hit(dmg, by)
	var killed := e.has_method("is_alive") and not bool(e.call("is_alive"))
	var stop_time := (0.12 if killed else 0.075) if melee else (0.075 if killed else 0.045)
	hit_stop(stop_time)
	add_shake(0.2 if killed else 0.1)
	punch = maxf(punch, 0.82 if killed else 0.42)
	if by == "player" and not e.is_in_group("night_osk"):
		sfx.play_at("bonejam", e.global_position, -8.0, 0.02)


## 跟随伙伴在玩家附近自动加入交战；目标仍通过相同的生命值 / 死亡回调结算。
func companion_attack(attacker: Node2D, target: Node2D, dmg: float) -> void:
	if state != "play" or not is_instance_valid(attacker) or not is_instance_valid(target):
		return
	var ash_attack := String(attacker.get("mate_id")) == "ash"
	var max_range := 1.75 if ash_attack else 8.2
	if not target.has_method("is_alive") or not bool(target.call("is_alive")) \
		or dist_m(attacker.global_position, target.global_position) > max_range:
		return
	if not los_clear(attacker.global_position, target.global_position, 1):
		return
	if attacker.has_method("play_attack"):
		attacker.call("play_attack", target)
	var noise := 5.0
	if ash_attack:
		sfx.play_at("snarl", attacker.global_position, -5.0)
	else:
		var aid := String(attacker.get("_weapon_id"))
		var w: Dictionary = Arsenal.spec(aid)
		sfx.play_at(String(w.get("sfx", "gunshot")), attacker.global_position, -7.0, 0.02)
		noise = float(w.get("noise", 26.0)) * 0.55
	_damage_enemy(target, dmg, "companion", ash_attack)
	hit_marks.append({"pos": target.global_position + Vector2(0, -46), "life": 0.4,
		"kill": not bool(target.call("is_alive"))})
	_spawn_vfx(TEX_BLOOD, target.global_position + Vector2(0, -44), 0.9, 0.3)
	emit_noise(attacker.global_position, noise, "hit" if ash_attack else "gun", true)


## 撬棍：扇形近战。安静，但要贴到 1.9m 内，而且一次只能挑一个。
func melee_swing() -> void:
	var w := cur_w()
	cool = 1.0 / maxf(0.3, float(w.get("rate", 1.4)))
	swing_t = 0.24
	sfx.play_at("swing", player.global_position, -3.0, 0.08)
	var reach := float(w.get("reach", 1.9))
	var half := float(w.get("arc", 0.85))
	var dir := _aim_vec()
	var best: Node = null
	var bd := reach
	for e in _combat_targets():
		var rel := to_m(e.global_position - player.global_position)
		var d := rel.length()
		if d > reach or d < 0.01:
			continue
		if absf(angle_difference(dir.angle(), rel.angle())) > half:
			continue
		if not los_clear(player.global_position, e.global_position, 1):
			continue
		if d < bd:
			bd = d
			best = e
	if best != null:
		if level_id == "canteen" and in_campaign and String(best.name) == "Rabid_Vasily" \
		and RaidBridge.sim != null and bool(RaidBridge.sim.flags.get("ptsd", false)) \
		and not _vasily_qte_attempted:
			_vasily_qte_attempted = true
			_vasily_qte_target = best as Node2D
			_damage_enemy(best, 8.0, "player", true)
			_show_night_story_slides("canteen_vasily_qte")
			return
		_damage_enemy(best, float(w.get("dmg", 34.0)), "player", true)
		sfx.play_at("crowbar_hit", best.global_position, 0.0)
		add_shake(0.46)
		punch = 0.85
		hit_marks.append({"pos": best.global_position + Vector2(0, -46), "life": 0.45,
			"kill": not best.has_method("is_alive") or not best.is_alive()})
		_spawn_vfx(TEX_BLOOD,
			best.global_position + Vector2(0, -44), 1.15, 0.36)
	emit_noise(player.global_position, float(w.get("noise", 4.5)), "step", true)


# ============================================================================
# Q 背后处决（P2.3）：撬棍的静默杀。和正面挥击分开，条件全在 _exec_candidate。
# ============================================================================
## 按 Q 起手。返回 true 才表示真的摸到了背后（测试中据此判定正面 / 追击 / 壮硕的拒绝）。
func try_execute() -> bool:
	if state != "play" or player == null or player.frozen:
		return false
	if _exec_target != null or _exec_cd > 0.0 or cool > 0.0:
		return false
	if cur_is_gun():
		spawn_float(player.global_position + Vector2(0, -120), "得先换成撬棍才能摸黑处决", SovietUI.SLATE)
		return false
	if not player.crouching:
		spawn_float(player.global_position + Vector2(0, -120), "蹲下才能绕到背后", SovietUI.SLATE)
		return false
	var best: Node = null
	var bd := EXEC_RANGE_M
	for r in rabids:
		if not _exec_candidate(r):
			continue
		var d := dist_m(player.global_position, r.global_position)
		if d < bd:
			bd = d
			best = r
	if best == null:
		return false
	_exec_target = best
	_exec_t = 0.0
	player.frozen = true                   # 1.2 秒里不能挪动，否则「摸背」不成立
	cool = 0.35
	sfx.play_at("swing", player.global_position, -10.0)
	spawn_float(best.global_position + Vector2(0, -118), "摸到背后了…", SovietUI.SLATE)
	return true


## 处决资格：狂暴者 / 活着的 / 非壮硕 / 不在追击 / 背后 120° / 近身 / 无遮挡。
## 字段口径全部来自 NightRabid（brute、state、facing），没有就按「不存在 → 不拒绝」处理。
func _exec_candidate(e: Node) -> bool:
	if not is_instance_valid(e) or not e.is_in_group("night_rabid"):
		return false
	if not e.has_method("is_alive") or not bool(e.call("is_alive")):
		return false
	if bool(e.get("brute")):               # 壮硕变体拧不动脖子，必须打
		return false
	if String(e.get("state")) in EXEC_CHASING:
		return false
	var rel := to_m(player.global_position - e.global_position)
	if rel.length() < 0.01 or rel.length() > EXEC_RANGE_M:
		return false
	# facing 是地面角（y 已反压缩），和 to_m 出来的 rel 同口径。
	# 夹角 ≥ 120° 才算在背后；正面 / 侧面都不给处决。
	if absf(angle_difference(float(e.get("facing")), rel.angle())) < PI - EXEC_BACK_HALF:
		return false
	return los_clear(player.global_position, e.global_position, 1)


func _update_execute(delta: float) -> void:
	if _exec_target == null:
		return
	var e: Node = _exec_target
	if not is_instance_valid(e) or not _exec_candidate(e):
		_cancel_execute()
		return
	_exec_t += delta
	if _exec_t < EXEC_TIME:
		return
	_exec_target = null
	_exec_t = 0.0
	_exec_cd = EXEC_COOLDOWN
	cool = maxf(cool, 0.5)
	player.frozen = false
	_damage_enemy(e, 1e9, "player", true)   # 一击毙命，走同一个死亡 / 战果回调
	emit_noise(e.global_position, EXEC_NOISE, "step")   # 3m 噪声：有真实脚步声，也会惊动近处清杀兵
	add_shake(0.18)
	spawn_float(e.global_position + Vector2(0, -132), "背后处决", SovietUI.BLOOD_HI)


func _cancel_execute() -> void:
	_exec_target = null
	_exec_t = 0.0
	if player != null:
		player.frozen = false


func _spawn_vfx(tex: Texture2D, pos: Vector2, scale_k: float, life: float) -> void:
	impacts.append({"pos": pos, "life": life, "tex": tex.resource_path, "scale": scale_k})


## 搜到弹药类物品 → 补备弹（武器没到手时也能先攒着）
func ammo_from_item(item_id: String) -> void:
	var gain: Dictionary = Arsenal.ammo_for(item_id)
	if gain.is_empty():
		return
	var got: Array[String] = []
	for id in gain.keys():
		if not weapons.has(String(id)):
			continue
		var cap := int(Arsenal.spec(String(id)).get("reserve_max", 32))
		var cur := int(reserve.get(String(id), 0))
		var add := mini(int(gain[id]), cap - cur)
		if add <= 0:
			continue
		reserve[String(id)] = cur + add
		got.append("+%d %s" % [add, Arsenal.short_zh(String(id))])
	if not got.is_empty():
		spawn_float(player.global_position + Vector2(0, -150), "弹药 " + "、".join(got), SovietUI.SIGNAL)


# ============================================================================
# 战斗的后果（敌人那边回调过来）
# ============================================================================
func on_soldier_hurt(s: Node, _by: String) -> void:
	sfx.play_at("bonejam", s.global_position, -6.0)
	add_shake(0.12)


func on_soldier_killed(s: Node, by: String) -> void:
	show_osk_bark("death")
	soldier_kills += 1
	if by == "companion":
		companion_kills += 1
	conscience -= 0.5
	_splat(s.global_position, "m")
	_spawn_osk_drops(s as Node2D)
	sfx.play_at("bonejam", s.global_position, -4.0)
	spawn_float(s.global_position + Vector2(0, -140),
		"清杀兵倒了 —— 剩下的人会搜得更凶", SovietUI.BLOOD_LIT)
	# 同僚倒下：附近的人直接压过来
	for other in soldiers:
		if other != s and other.is_alive() and dist_m(other.global_position, s.global_position) <= 34.0:
			other.alert_to(s.global_position)


# ============================================================================
# 表现
# ============================================================================
const FLOAT_LINE := 24.0         # 浮字行高：同一处同时冒出几句时往上错开一行
const FLOAT_MAX := 6             # 屏幕上同时最多几句浮字，多了挤掉最旧的

func spawn_float(pos: Vector2, txt: String, col: Color) -> void:
	var wrapped := Data.wrap_float_text(txt)
	var rows := wrapped.split("\n")
	var p := pos - Vector2(0, FLOAT_LINE * (rows.size() - 1))
	for _i in 8:
		var clash := false
		for f in floats:
			var q: Vector2 = f["pos"]
			if absf(q.x - p.x) < 320.0 and absf(q.y - p.y) < FLOAT_LINE:
				clash = true
				break
		if not clash:
			break
		p.y -= FLOAT_LINE
	var life := 2.2 if rows.size() == 1 else clampf(2.2 + txt.length() * 0.055, 3.5, 7.0)
	floats.append({"pos": p, "txt": wrapped, "col": col, "life": life})
	while floats.size() > FLOAT_MAX:
		floats.pop_front()

func _update_fx(delta: float) -> void:
	for r in ripples:
		r["r"] = float(r["r"]) + delta * maxf(6.0, float(r["max"]) * 2.2)
		r["life"] = clampf(1.0 - float(r["r"]) / maxf(0.01, float(r["max"])), 0.0, 1.0)
	ripples = ripples.filter(func(r): return float(r["life"]) > 0.0)
	for f in floats:
		f["life"] = float(f["life"]) - delta
		f["pos"] = Vector2(f["pos"]) + Vector2(0, -22.0 * delta)
	floats = floats.filter(func(f): return float(f["life"]) > 0.0)
	for tracer in tracers:
		tracer["life"] = float(tracer["life"]) - delta
	tracers = tracers.filter(func(x): return float(x["life"]) > 0.0)
	for im in impacts:
		im["life"] = float(im["life"]) - delta
	impacts = impacts.filter(func(x): return float(x["life"]) > 0.0)
	for hm in hit_marks:
		hm["life"] = float(hm["life"]) - delta
	hit_marks = hit_marks.filter(func(x): return float(x["life"]) > 0.0)
	var settled: Array[Dictionary] = []
	for c in casings:
		c["life"] = float(c["life"]) - delta
		var v: Vector2 = c["vel"]
		v.y += 240.0 * delta
		c["vel"] = v
		c["pos"] = Vector2(c["pos"]) + v * delta
		if float(c["life"]) > 0.0:
			settled.append(c)
	casings = settled
	var landed: Array = []
	for c in thrown:
		c["t"] = float(c["t"]) + delta / float(c["dur"])
		if float(c["t"]) >= 1.0:
			landed.append(c)
	for c in landed:
		thrown.erase(c)
		emit_noise(c["to"], CAN_NOISE, "can")   # 波纹 + 落在世界里的哐啷声（_voice_noise）

func _update_fade() -> void:
	var p: Vector2 = player.global_position
	for n in fade_props:
		var spr := n.get_node_or_null("Sprite") as Sprite2D
		if spr == null:
			continue
		var r := spr.get_rect()
		var top_left: Vector2 = n.global_position + r.position
		var behind: bool = p.y < n.global_position.y and p.x > top_left.x and p.x < top_left.x + r.size.x \
			and p.y > top_left.y + 20.0
		var target := 0.55 if behind else 1.0
		spr.modulate.a = move_toward(spr.modulate.a, target, get_process_delta_time() * 3.0)

var _shadow_adapt := 0.0

func _update_post() -> void:
	var g := dawn_grade()
	var mat := post.material as ShaderMaterial
	if mat != null:
		var alarm := 0.0
		for s in soldiers:
			alarm = maxf(alarm, clampf(float(s.suspicion), 0.0, 1.0) if s.state == "alert" else 0.0)
		for r in rabids:
			if r.state in ["windup", "lunge"]:
				alarm = maxf(alarm, 0.6)
		if state == "downed":
			alarm = 1.0
		alarm = maxf(alarm, hurt / 0.35)
		alarm = maxf(alarm, beat_flare)          # 炉口爆燃：整屏泛红，但不是警报 —— 是炉膛
		mat.set_shader_parameter("frost", clampf((35.0 - warmth) / 35.0, 0.0, 1.0))
		mat.set_shader_parameter("alarm", alarm)
		mat.set_shader_parameter("dawn", g)
		mat.set_shader_parameter("cam_offset", cam.get_screen_center_position())
		var center: Vector2 = (player.get_global_transform_with_canvas().origin + Vector2(0,-33)) / get_viewport_rect().size
		mat.set_shader_parameter("eye_uv", center)
		var target := 1.0 if player.crouching and not player.flashlight_on else 0.0
		_shadow_adapt = lerpf(_shadow_adapt,target,1.0-exp(-get_process_delta_time()*7.0))
		mat.set_shader_parameter("eye_gain", _shadow_adapt)
	# 炉口爆燃：补光灯顶上（火焰那两盏归 NightFlicker 管，别去抢）
	if _flare_light != null and is_instance_valid(_flare_light):
		_flare_light.energy = 3.4 * beat_flare
	# 天亮：夜色（CanvasModulate）由夜青转黎明清灰，暴风雪变薄
	if night_mod != null:
		night_mod.color = base_mod.lerp(DAWN_MOD, g)
	var snow_a := lerpf(1.0, DAWN_SNOW_A, g)
	if snow_back != null:
		snow_back.modulate.a = snow_a
	if snow_front != null:
		snow_front.modulate.a = snow_a
	# P2.5：风声随天亮退去；紧张度驱动心跳
	sfx.set_dawn(g)
	sfx.set_tension(tension_level())


## 紧张度 0..1：清杀兵的怀疑 / 警戒、狂暴者的追击与起跳、结局。喂给 NightSfx 的心跳。
func tension_level() -> float:
	var k := 0.0
	for s in soldiers:
		if s.state == "alert":
			k = maxf(k, clampf(float(s.suspicion), 0.0, 1.0))
		elif s.state in ["investigate", "search"]:
			k = maxf(k, 0.2 + 0.35 * clampf(float(s.suspicion), 0.0, 1.0))
	for r in rabids:
		if not r.is_alive():
			continue
		if r.state in ["windup", "lunge"]:
			k = 1.0
		elif r.state == "chase":
			k = maxf(k, clampf(1.0 - dist_m(player.global_position, r.global_position) / 14.0, 0.35, 1.0))
	if state == "downed":
		k = 1.0
	return clampf(k, 0.0, 1.0)


## 镜头震动：trauma 模型（shake² 决定幅度），受伤 / 枪声 / 扑咬 / 警报 / 结局都往里加。
func add_shake(amount: float) -> void:
	shake = clampf(shake + amount, 0.0, 1.0)


func hit_stop(duration: float) -> void:
	_hit_stop_serial += 1
	var serial := _hit_stop_serial
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	if serial == _hit_stop_serial:
		Engine.time_scale = 1.0


func _apply_shake(delta: float) -> void:
	punch = maxf(0.0, punch - delta * 3.2)
	var z := 1.0 + punch * 0.06
	if not is_equal_approx(cam.zoom.x, z):
		cam.zoom = Vector2(z, z)
	if shake <= 0.0:
		if cam.offset != Vector2.ZERO:
			cam.offset = Vector2.ZERO
		if not is_zero_approx(cam.rotation):
			cam.rotation = 0.0
		return
	_shake_t += delta * (16.0 + 30.0 * shake)
	shake = maxf(0.0, shake - delta * (SHAKE_DECAY + 0.9 * shake))
	var k := shake * shake
	var amp := SHAKE_PX * k
	cam.offset = Vector2(
		sin(_shake_t * 1.7) + 0.4 * sin(_shake_t * 4.3),
		cos(_shake_t * 2.1) + 0.35 * cos(_shake_t * 5.1)) * amp * 0.72
	cam.rotation = sin(_shake_t * 1.3) * 0.014 * k

# ============================================================================
# 关卡导演：档案头 / 地标勘踏 / 环境节拍 / 专属机关
#   数据源：scripts/night/LevelBeats.gd（三张图共用本脚本，差异全在数据里）
#   原则：不新增美术资产、不改场景文件；一切都挂在已有节点与已有音色上。
# ============================================================================
func _init_beats() -> void:
	beats = Beats.for_level(level_id)
	landmarks = beats.get("landmarks", []).duplicate(true)
	beat_events = beats.get("events", []).duplicate(true)
	landmark_seen = []
	brief_t = 7.5 if not (beats.get("brief", []) as Array).is_empty() else 0.0
	beat_timer = float(beats.get("first_beat", 0.0))
	beat_phase = ""
	beat_t = 0.0
	beat_idx = 0
	beat_flare = 0.0
	beat_rake = null
	switch_thrown = false
	forklift_used = false
	door_wedged = false
	objective_px = _find_objective_point()
	for m in beats.get("mechanisms",[]):
		var prop := get_node_or_null(String(m.get("node",""))) as Node2D
		if prop != null and not prop.has_node("ServiceSill"):
			var plate := preload("res://scripts/night/NightServiceSill.gd").new()
			plate.configure(self,prop,String(m.get("kind","")))
	_gather_furnace_lights()


## 关键物资在哪：优先找「必出 prize」的容器，找不到就退回撤离点（HUD 不会指错方向）。
func _tracking_signal() -> bool:
	return level_id == "market" and _campaign_attempt() != null and _campaign_flag("broadcast_signal") \
		and not bool(RaidBridge.sim.story_done.get("broadcast", false)) and not _campaign_flag("manor_tip")


func _find_objective_point() -> Vector2:
	if _tracking_signal():
		for landmark in landmarks:
			if landmark.get("story_trigger", "") == "broadcast":
				return _m_px(landmark["pos"])
	if in_campaign and level_id == "manor" and RaidBridge.sim != null and not RaidBridge.sim.manor_choice_settled():
		if bool(RaidBridge.sim.flags.get("manor_plan_trade", false)):
			return interact_point($World/Props/BatchPallet)
		if bool(RaidBridge.sim.flags.get("manor_plan_release", false)):
			return interact_point($World/Props/GateBox)
		return interact_point($World/Props/IncineratorFeed)
	for c in containers:
		if String(c.get_meta("guaranteed", "")) == prize:
			return interact_point(c)
	for c in containers:
		if String(c.get_meta("guaranteed", "")) != "":
			return interact_point(c)
	return exit_px


## 炉口：manor 的 Lights/Furnace（挂着 NightFlicker 的火苗调制）。
## 爆燃不能去改那两盏灯的能量 —— NightFlicker 每帧会把它们写回基础值；
## 所以在 Lights 下单独挂一盏「补光」灯，只由爆燃驱动，平时 energy = 0。
func _gather_furnace_lights() -> void:
	_flare_light = null
	_furnace_px = Vector2.ZERO
	var node := get_node_or_null("Lights/Furnace") as Node2D
	if node == null:
		return
	_furnace_px = node.global_position
	var tex: Texture2D = TEX_GLOW
	if tex == null:
		return
	var flare := PointLight2D.new()
	flare.name = "FlareBurst"
	flare.texture = tex
	flare.color = Color(1.0, 0.72, 0.42)
	flare.energy = 0.0
	flare.texture_scale = 3.6
	flare.light_mask = 3
	var parent := node.get_parent()
	if parent == null:
		return
	parent.add_child(flare)
	flare.global_position = _furnace_px
	_flare_light = flare


func _m_px(pos: Array) -> Vector2:
	## 米制坐标（x 东 / y 南）→ 像素（地面按 SQ 压缩）
	return Vector2(float(pos[0]) * PPM, float(pos[1]) * PPM * SQ)


func _update_brief(delta: float) -> void:
	if brief_t <= 0.0:
		if _brief_card != null and _brief_card.visible:
			_brief_card.visible = false
		return
	brief_t = maxf(0.0, brief_t - delta)
	# 玩家已经开始走了：读够 BRIEF_MIN 秒就直接进入淡出段
	var walking: bool = player != null and (player as CharacterBody2D).velocity.length() > 20.0
	if brief_t > 1.6 and (7.5 - brief_t) >= BRIEF_MIN and walking:
		brief_t = 1.6
	if _brief_card == null:
		return
	_brief_card.visible = true
	# 前 1s 淡入、最后 1.6s 淡出
	var a := clampf(minf((7.5 - brief_t) * 2.5, brief_t / 1.6), 0.0, 1.0)
	_brief_card.modulate.a = a


func _update_director(delta: float) -> void:
	_update_landmarks()
	if monuments != null:
		monuments.update(delta)
	_update_beats(delta)


func _update_landmarks() -> void:
	for l in landmarks:
		var nm := String(l.get("name", ""))
		if nm == "" or nm in landmark_seen:
			continue
		var p := _m_px(l.get("pos", [0.0, 0.0]))
		if dist_m(player.global_position, p) <= float(l.get("radius", 4.0)):
			landmark_seen.append(nm)
			sfx.play("beep", -9.0)
			add_shake(0.05)
			spawn_float(player.global_position + Vector2(0, -158), "勘踏 · " + nm, SovietUI.OCHRE)
			var note := String(l.get("note", ""))
			if first_coldstore_visit and nm == COLDSTORE_TRACE:
				note = "饭盒底下压着半张转运票。编号只剩「04」，姓名栏撕掉了。你把这两个数字记下来。"
			if note != "":
				spawn_float(player.global_position + Vector2(0, -136), note, SovietUI.BONE_DIM)
			var story_trigger := String(l.get("story_trigger", ""))
			if level_id == "mine" and nm == "爆破断面" and in_campaign and RaidBridge.sim != null \
			and not _campaign_flag("mine_inscriptions_seen"):
				_set_campaign_flag("mine_inscriptions_seen")
				_show_night_story_slides("mine_inscriptions")
				return
			if story_trigger == "redzone_mother" and level_id == "yard" and in_campaign \
			and RaidBridge.sim != null and not _campaign_flag("redzone_mother_seen"):
				_set_campaign_flag("redzone_mother_seen")
				_show_night_story_slides("redzone_mother")
				return
			if story_trigger == "broadcast" and in_campaign:
				var tree := Engine.get_main_loop() as SceneTree
				var bridge := tree.root.get_node_or_null("RaidBridge") if tree != null else null
				var campaign_sim = bridge.get("sim") if bridge != null else null
				if campaign_sim != null and bool(campaign_sim.flags.get(String(l.get("requires_flag", "")), false)) \
					and not bool(campaign_sim.story_done.get(story_trigger, false)):
					if campaign_sim.raid == null:
						continue
					campaign_sim.raid.market_signal_found = true
					spawn_float(player.global_position + Vector2(0, -190),
						"已确认 4.17 MHz · 撤离后听取线索", SovietUI.OCHRE)


# ---------------------------------------------------------------------------
# 环境节拍
# ---------------------------------------------------------------------------
func _update_beats(delta: float) -> void:
	if beat_events.is_empty():
		return
	var ev: Dictionary = beat_events[beat_idx % beat_events.size()]
	var warn := float(ev.get("warn", 2.0))
	var live := float(ev.get("live", 2.0))
	if beat_phase == "":
		beat_timer -= delta
		if beat_timer <= 0.0:
			_begin_beat(ev)
		return
	beat_t += delta
	if beat_phase == "warn":
		if beat_t >= warn:
			_go_live_beat(ev)
	elif beat_phase == "live":
		_tick_beat(ev, delta)
		if beat_t >= warn + live:
			_end_beat(ev)


func _begin_beat(ev: Dictionary) -> void:
	beat_phase = "warn"
	beat_t = 0.0
	beat_shoved = false
	match String(ev.get("kind", "")):
		"hump":
			sfx.play("klaxon", -11.0)
			spawn_float(player.global_position + Vector2(0, -172), "驼峰溜放 —— 股道上来车皮了", SovietUI.SIGNAL)
		"flare":
			sfx.play("klaxon", -9.0)
			spawn_float(player.global_position + Vector2(0, -172), "炉膛要爆燃 —— 找影子", SovietUI.SIGNAL)


func _go_live_beat(ev: Dictionary) -> void:
	beat_phase = "live"
	match String(ev.get("kind", "")):
		"hump":
			_spawn_rake(ev)
			add_shake(0.12)
			sfx.play("crowbar_hit", -12.0)
		"flare":
			add_shake(0.1)
			sfx.play_at("gunshot", _furnace_px, -16.0)      # 一声闷响：炉膛吞了一口气


func _tick_beat(ev: Dictionary, delta: float) -> void:
	var warn := float(ev.get("warn", 2.0))
	var live := float(ev.get("live", 2.0))
	var k := clampf((beat_t - warn) / maxf(0.01, live), 0.0, 1.0)
	match String(ev.get("kind", "")):
		"hump":
			_tick_hump(ev, k, delta)
		"flare":
			_tick_flare(ev, k)


# --- 驼峰溜放 ----------------------------------------------------------------
func _spawn_rake(ev: Dictionary) -> void:
	var tex := load("res://art/30_props/PRP_Buran_Boxcar03.png") as Texture2D
	if tex == null:
		return
	beat_rake_lane = float(ev.get("lane_alt" if switch_thrown else "lane", 15.6))
	var spr := Sprite2D.new()
	spr.name = "HumpRake"
	spr.texture = tex
	spr.centered = false
	spr.light_mask = 2
	spr.offset = Vector2(-468, -410)                       # 与场景里那节闷罐车同一套定位
	spr.modulate = Color(0.34, 0.36, 0.42, 0.92)          # 夜色里的剪影
	spr.position = Vector2(float(ev.get("from", 43.0)) * PPM, beat_rake_lane * PPM * SQ)
	spr.z_index = 0
	$World.add_child(spr)
	# 挂在车皮上的一盏小灯：能看见它正在扫过来
	var lamp := PointLight2D.new()
	lamp.texture = TEX_GLOW
	lamp.color = Color(1.0, 0.86, 0.62)
	lamp.energy = 1.25
	lamp.texture_scale = 1.4
	lamp.light_mask = 3
	lamp.position = Vector2(300, -170)
	spr.add_child(lamp)
	beat_rake = spr


func _tick_hump(ev: Dictionary, k: float, delta: float) -> void:
	var from_x := float(ev.get("from", 43.0))
	var to_x := float(ev.get("to", 1.0))
	if beat_rake != null and is_instance_valid(beat_rake):
		var x := lerpf(from_x, to_x, k)
		beat_rake.position.x = x * PPM
		# 车皮每滑一段就轧一次道岔：轮轨声是真实的声音，会引来狂暴者
		_rake_rumble -= delta
		if _rake_rumble <= 0.0:
			_rake_rumble = 0.34
			sfx.play_at("step_rail", beat_rake.position, -11.0)
	if beat_shoved:
		return
	var lane := beat_rake_lane
	var pos_m := to_m(player.global_position)
	var rake_m := lerpf(from_x, to_x, k)
	if absf(pos_m.y - lane) <= 1.15 and absf(rake_m - pos_m.x) <= float(ev.get("shove", 2.2)):
		beat_shoved = true
		hp = maxf(0.0, hp - 9.0)
		warmth = maxf(0.0, warmth - 6.0)
		hurt = 0.45
		add_shake(0.7)
		punch = 1.0
		emit_noise(player.global_position, 12.0, "can")
		spawn_float(player.global_position + Vector2(0, -140), "被溜放的车皮刮倒了 —— 整个货场都听见了",
			SovietUI.BLOOD_HI)
		if hp <= 0.0:
			_check_downed()


# --- 炉口爆燃 ----------------------------------------------------------------
func _tick_flare(ev: Dictionary, k: float) -> void:
	var peak := sin(clampf(k * 1.25, 0.0, 1.0) * PI)
	beat_flare = maxf(0.0, minf(1.0, peak * 1.15))
	if beat_shoved:
		return
	var origin := _m_px(ev.get("pos", [34.0, 4.6]))
	if _furnace_px != Vector2.ZERO:
		origin = _furnace_px
	var radius := float(ev.get("radius", 22.0))
	if dist_m(player.global_position, origin) > radius:
		return
	# 蹲下 + 有遮挡（松树 / 车皮 / 钢管）= 影子够短，炉火照不到你
	var mask := 1 | (2 if player.crouching else 0)
	if player.crouching and not los_clear(origin, player.global_position, mask):
		return
	if not los_clear(origin, player.global_position, 1):
		return
	beat_shoved = true
	spawn_float(player.global_position + Vector2(0, -140), "炉口爆燃 —— 你的影子被钉在雪地上",
		SovietUI.BLOOD_HI)
	# 附近的清杀队会顺着这片亮压过来；狂暴者也会被惊动
	for s in soldiers:
		if dist_m(s.global_position, player.global_position) <= 34.0:
			s.alert_to(player.global_position)
	emit_noise(player.global_position, 10.0, "can", true)


func _end_beat(ev: Dictionary) -> void:
	beat_phase = ""
	beat_t = 0.0
	beat_idx += 1
	beat_timer = float(ev.get("period", 30.0))
	if beat_rake != null and is_instance_valid(beat_rake):
		beat_rake.queue_free()
		beat_rake = null
	beat_flare = 0.0


# ---------------------------------------------------------------------------
# 关卡机关（靠近按 E）
# ---------------------------------------------------------------------------
func nearest_mechanism() -> Dictionary:
	for m in beats.get("mechanisms", []):
		if String(m.get("kind", "")) == "forklift" and forklift_used:
			continue
		if String(m.get("kind", "")) == "wedge" and door_wedged:
			continue
		var node := get_node_or_null(String(m.get("node", ""))) as Node2D
		if node == null:
			continue
		if dist_m(player.global_position, node.global_position) <= float(m.get("radius", 2.4)):
			var out: Dictionary = m.duplicate()
			out["node2d"] = node
			return out
	return {}


func use_mechanism(m: Dictionary) -> void:
	match String(m.get("kind", "")):
		"switch":
			switch_thrown = not switch_thrown
			sfx.play_at("wedge", (m["node2d"] as Node2D).global_position, -3.0)
			emit_noise((m["node2d"] as Node2D).global_position, 7.0, "can")
			spawn_float(player.global_position + Vector2(0, -138),
				"%s 已扳向 %s 股" % [String(m.get("label", "转辙器")),
					"2" if switch_thrown else "1"], SovietUI.OCHRE)
			add_shake(0.08)
		"forklift":
			forklift_used = true
			var node := m["node2d"] as Node2D
			sfx.play_at("crowbar_hit", node.global_position, 0.0)
			sfx.play("klaxon", -8.0)
			emit_noise(node.global_position, 16.0, "can")
			add_shake(0.28)
			spawn_float(player.global_position + Vector2(0, -138),
				"叉车轰的一声窜出去 —— 16 米内的东西都朝那边去了", SovietUI.SIGNAL)
		"wedge":
			door_wedged = true
			var node := m["node2d"] as Node2D
			sfx.play_at("crowbar_hit", node.global_position, 0.0)
			sfx.play_at("wedge", node.global_position, -2.0)
			emit_noise(node.global_position, 12.0, "can")
			add_shake(0.22)
			spawn_float(player.global_position + Vector2(0, -138),
				"%s 被撬棍卡死了" % String(m.get("label", "铁门")), SovietUI.OCHRE)


# ============================================================================
# HUD
# ============================================================================
func _build_hud() -> void:
	# ---- 全屏金属框：暗角 / 角码 / 铆钉 / 扫描线 / 红星厂标 ----
	_chrome = SovietChrome.new()
	_chrome.name = "Chrome"
	_chrome.font = font
	_chrome.zone = String(beats.get("zone", "НОВОРСК-17 · ЖЕЛЕЗНАЯ ЗИМА"))
	_chrome.code = String(beats.get("code", ""))
	_chrome.accent = beats.get("accent", SovietUI.BLOOD)
	hud_root.add_child(_chrome)

	# ---- 左上：夜潜工作日志（档案牌） ----
	var left := PanelContainer.new()
	left.name = "Dossier"
	left.add_theme_stylebox_override("panel", SovietUI.plate(SovietUI.IRON, SovietUI.STEEL, 1, 12))
	left.position = Vector2(26, 22)
	left.custom_minimum_size.x = 410
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)

	# 红章条：档案号 + 天亮倒计时
	var stamp_row := PanelContainer.new()
	stamp_row.add_theme_stylebox_override("panel", SovietUI.stamp(7))
	stamp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(stamp_row)
	var sh := HBoxContainer.new()
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp_row.add_child(sh)
	var code_lbl := _mono_label(_tr("第 %s 夜" % SovietUI.night_zh(day_n), "DAY %d · NIGHT" % day_n), 14, SovietUI.BONE)
	code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(code_lbl)
	_lbl_clock = _mono_label("", 14, SovietUI.BONE)
	sh.add_child(_lbl_clock)

	var title := _label(_level_display_name(), 23, SovietUI.BONE)
	title.add_theme_font_override("font", SovietUI.display_font())
	lv.add_child(title)
	lv.add_child(SovietUI.rule(SovietUI.STEEL, 1))

	# 双星生命仪表：红色生命、钠灯黄体温；每半个星角代表 10%。
	var stars := HBoxContainer.new()
	stars.name = "StarVitals"
	stars.add_theme_constant_override("separation", 14)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(stars)
	var warm_row := _meter_row(stars, "体温", SovietUI.SIGNAL)
	_m_warm = warm_row[0]
	_lbl_warm_val = warm_row[1]
	var hp_row := _meter_row(stars, "生命", SovietUI.BLOOD_LIT)
	_m_hp = hp_row[0]
	_lbl_hp_val = hp_row[1]

	lv.add_child(SovietUI.rule(SovietUI.STEEL, 1))
	_lbl_status = _label("", 15, SovietUI.BONE)
	lv.add_child(_lbl_status)
	_lbl_zone = _label("", 14, SovietUI.BONE_DIM)
	lv.add_child(_lbl_zone)
	_lbl_weapon = _label("", 15, SovietUI.BONE)
	lv.add_child(_lbl_weapon)
	_lbl_bag = _label("", 14, SovietUI.OCHRE)
	lv.add_child(_lbl_bag)

	# ---- 右上：地图在先，任务与撤离说明紧随其后 ----
	var navigation := VBoxContainer.new()
	navigation.name = "Navigation"
	navigation.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	navigation.offset_left = -406
	navigation.offset_right = -26
	navigation.offset_top = 22
	navigation.offset_bottom = 22
	navigation.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	navigation.add_theme_constant_override("separation", 8)
	navigation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(navigation)
	_build_minimap(navigation)

	var right := PanelContainer.new()
	right.name = "Mission"
	right.add_theme_stylebox_override("panel", SovietUI.plate(SovietUI.IRON, SovietUI.STEEL, 1, 12))
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	navigation.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(rv)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", SovietUI.stamp(6))
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(head)
	var head_lbl := _mono_label(_tr("今夜任务", "TONIGHT'S MISSION"), 14, SovietUI.BONE)
	head.add_child(head_lbl)
	_lbl_target = _label(objective_zh, 16, SovietUI.BONE)
	rv.add_child(_lbl_target)
	_lbl_bearing = _label("", 14, SovietUI.OCHRE)
	rv.add_child(_lbl_bearing)
	rv.add_child(SovietUI.rule(SovietUI.STEEL, 1))
	_lbl_exit = _label("", 15, NightMiniMapScript.EXIT_COLOR)
	rv.add_child(_lbl_exit)
	_lbl_threat = _label("", 13, SovietUI.SIGNAL)
	rv.add_child(_lbl_threat)
	_lbl_landmarks = _label("", 13, SovietUI.BONE_DIM)   # 可读性：12→13 px，ASH 在深底上对比不足
	rv.add_child(_lbl_landmarks)

	# ---- 底部：电传打字机（长按 E 的提示都从这里打出来） ----
	var action_holder := CenterContainer.new()
	action_holder.name = "ActionHint"
	action_holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	action_holder.offset_top = -88
	action_holder.offset_bottom = -22
	action_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(action_holder)
	var bar := PanelContainer.new()
	bar.name = "Teletype"
	bar.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.035, 0.04, 0.042, 0.94), SovietUI.STEEL, 1, 12))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_holder.add_child(bar)
	_action_panel = bar
	var actions := VBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 5)
	bar.add_child(actions)
	_lbl_hint = _label("", 17, SovietUI.BONE)
	_lbl_hint.custom_minimum_size.x = 540
	_lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actions.add_child(_lbl_hint)
	_action_progress = ProgressBar.new()
	_action_progress.name = "HoldProgress"
	_action_progress.custom_minimum_size.y = 5
	_action_progress.max_value = 1.0
	_action_progress.step = 0.0
	_action_progress.show_percentage = false
	_action_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_progress.add_theme_stylebox_override("background", SovietUI.plate(SovietUI.IRON, SovietUI.STEEL, 1, 0))
	_action_progress.add_theme_stylebox_override("fill", SovietUI.plate(SovietUI.FROST, SovietUI.FROST, 0, 0))
	_action_progress.hide()
	actions.add_child(_action_progress)

	# ---- 清杀队短对白：右下角头像，不暂停战斗、不挡住底部操作提示 ----
	_osk_bark_panel = PanelContainer.new()
	_osk_bark_panel.name = "OSKBark"
	_osk_bark_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_osk_bark_panel.offset_left = -610
	_osk_bark_panel.offset_right = -26
	_osk_bark_panel.offset_top = -288
	_osk_bark_panel.offset_bottom = -102
	_osk_bark_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_osk_bark_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_osk_bark_panel.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.035, 0.04, 0.042, 0.96), SovietUI.BLOOD_LIT, 2, 12))
	_osk_bark_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_osk_bark_panel.visible = false
	hud_root.add_child(_osk_bark_panel)
	var oh := HBoxContainer.new()
	oh.add_theme_constant_override("separation", 14)
	oh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_osk_bark_panel.add_child(oh)
	_osk_bark_portrait = TextureRect.new()
	_osk_bark_portrait.custom_minimum_size = Vector2(132, 132)
	_osk_bark_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_osk_bark_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_osk_bark_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oh.add_child(_osk_bark_portrait)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 8)
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov.alignment = BoxContainer.ALIGNMENT_CENTER
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oh.add_child(ov)
	_osk_bark_speaker = _mono_label("ОСК · 清杀队", 12, SovietUI.BLOOD_LIT)
	ov.add_child(_osk_bark_speaker)
	_osk_bark_label = _label("", 17, SovietUI.BONE)
	_osk_bark_label.custom_minimum_size = Vector2(398, 0)
	_osk_bark_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_osk_bark_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(_osk_bark_label)

	# ---- 开场档案卡（七秒后自己淡掉） ----
	_brief_card = PanelContainer.new()
	_brief_card.name = "Brief"
	_brief_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# 卡片宽度按原设计（720 px × 0.78）直接算成像素，不再缩放整个 Control：
	# 缩放 Control 会让整块文字走双线性采样，字边缘发虚；改成字号与边距按比例缩小，文字按整数像素栅格化。
	_brief_card.offset_left = -281
	_brief_card.offset_right = 281
	# 顶部正中：落在左右两块 HUD 面板之间，不压在游戏画面中央
	_brief_card.offset_top = 24
	_brief_card.offset_bottom = 24
	_brief_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_brief_card.grow_vertical = Control.GROW_DIRECTION_END
	_brief_card.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.04, 0.042, 0.045, 0.96), beats.get("accent", SovietUI.BLOOD), 2, 16))
	_brief_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(_brief_card)
	_brief_lbl = _label("", 12, SovietUI.BONE)   # 原 16 px × 0.78 ≈ 12.5 px，取整到 12 px 按字号缩放
	_brief_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_brief_card.add_child(_brief_lbl)

	# ---- 中央读数（结局 / 被发现 / 天亮） ----
	_lbl_center = _label("", 30, SovietUI.BONE)
	_lbl_center.add_theme_font_override("font", SovietUI.display_font())
	_lbl_center.set_anchors_preset(Control.PRESET_CENTER)
	_lbl_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_center.offset_left = -700
	_lbl_center.offset_right = 700
	_lbl_center.offset_top = -170
	_lbl_center.offset_bottom = 170
	_lbl_center.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	_lbl_center.add_theme_constant_override("outline_size", 9)
	hud_root.add_child(_lbl_center)
	_btn_end_return = Button.new()
	_btn_end_return.text = "回到 602 室"
	_btn_end_return.custom_minimum_size = Vector2(300, 50)
	_btn_end_return.set_anchors_preset(Control.PRESET_CENTER)
	_btn_end_return.offset_left = -150
	_btn_end_return.offset_right = 150
	_btn_end_return.offset_top = 182
	_btn_end_return.offset_bottom = 232
	_btn_end_return.visible = false
	_btn_end_return.z_index = 20
	SovietUI.dress_button(_btn_end_return, true, 17)
	_btn_end_return.pressed.connect(_on_end_return_pressed)
	hud_root.add_child(_btn_end_return)

	# ---- 道德抉择：一张没人愿意填的问询单 ----
	_choice_panel = PanelContainer.new()
	_choice_panel.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.045, 0.04, 0.035, 0.97), SovietUI.OCHRE_DIM, 2, 22))
	_choice_panel.set_anchors_preset(Control.PRESET_CENTER)
	_choice_panel.offset_left = -440
	_choice_panel.offset_right = 440
	_choice_panel.offset_top = -190
	_choice_panel.offset_bottom = 190
	_choice_panel.visible = false
	hud_root.add_child(_choice_panel)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	_choice_panel.add_child(cv)
	var ch := PanelContainer.new()
	ch.add_theme_stylebox_override("panel", SovietUI.stamp(6))
	cv.add_child(ch)
	_choice_head = _mono_label("ОПРОСНЫЙ ЛИСТ · 问询单", 11, SovietUI.BONE)
	ch.add_child(_choice_head)
	_choice_lbl = _label("", 17, SovietUI.BONE)
	_choice_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_choice_lbl)

	# ---- 商人 / 幸存者交互：交易、询问线索、分出物资 ----
	_interaction_panel = PanelContainer.new()
	_interaction_panel.name = "NPCInteractionPanel"
	_interaction_panel.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.035, 0.042, 0.045, 0.98), SovietUI.SIGNAL, 2, 18))
	_interaction_panel.set_anchors_preset(Control.PRESET_CENTER)
	_interaction_panel.offset_left = -440
	_interaction_panel.offset_right = 440
	_interaction_panel.offset_top = -250
	_interaction_panel.offset_bottom = 250
	_interaction_panel.visible = false
	_interaction_panel.z_index = 15
	hud_root.add_child(_interaction_panel)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 12)
	_interaction_panel.add_child(iv)
	_interaction_head = _mono_label("ЧЕРНЫЙ РЫНОК · 黑市商人", 12, SovietUI.SIGNAL)
	_interaction_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	iv.add_child(_interaction_head)
	_interaction_lbl = _label("", 17, SovietUI.BONE)
	_interaction_lbl.custom_minimum_size = Vector2(760, 92)
	_interaction_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(_interaction_lbl)
	_supply_picker = OptionButton.new()
	_supply_picker.name = "SupplyToLeave"
	_supply_picker.custom_minimum_size.y = 48
	SovietUI.dress_button(_supply_picker, false, 16)
	_supply_picker.focus_mode = Control.FOCUS_ALL
	_supply_picker.get_popup().add_theme_font_override("font", SovietUI.body_font())
	_supply_picker.item_selected.connect(_on_supply_selected)
	iv.add_child(_supply_picker)
	_interaction_actions = VBoxContainer.new()
	_interaction_actions.add_theme_constant_override("separation", 8)
	iv.add_child(_interaction_actions)

	# ---- 武器改造：持有部件后可在夜潜中暂停安装 / 拆卸 ----
	_weapon_mod_panel = PanelContainer.new()
	_weapon_mod_panel.name = "WeaponModPanel"
	_weapon_mod_panel.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.045, 0.04, 0.035, 0.97), SovietUI.SIGNAL, 2, 22))
	_weapon_mod_panel.set_anchors_preset(Control.PRESET_CENTER)
	_weapon_mod_panel.offset_left = -340
	_weapon_mod_panel.offset_right = 340
	_weapon_mod_panel.offset_top = -205
	_weapon_mod_panel.offset_bottom = 205
	_weapon_mod_panel.visible = false
	hud_root.add_child(_weapon_mod_panel)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 14)
	_weapon_mod_panel.add_child(mv)
	var mh := _mono_label("АРСЕНАЛ · 武器改造", 12, SovietUI.SIGNAL)
	mv.add_child(mh)
	_weapon_mod_label = _label("", 18, SovietUI.BONE)
	_weapon_mod_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_weapon_mod_label)

	_update_brief_text()


func _build_minimap(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "NightMiniMapPanel"
	panel.add_theme_stylebox_override("panel",
		SovietUI.plate(Color(0.025, 0.035, 0.045, 0.96), SovietUI.STEEL, 1, 12))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 14)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(legend)
	legend.add_child(_label(_tr("小地图", "Map"), 14, SovietUI.BONE))
	legend.add_child(_label(_tr("● 你", "● You"), 13, NightMiniMapScript.PLAYER_COLOR))
	legend.add_child(_label(_tr("◆ 目标 / ◇ 线索" if first_coldstore_visit else "◆ 目标",
		"◆ Goal / ◇ Clue" if first_coldstore_visit else "◆ Goal"),
		13, NightMiniMapScript.TARGET_COLOR))
	legend.add_child(_label(_tr("■ 撤离", "■ Exit"), 13, NightMiniMapScript.EXIT_COLOR))
	for entry: Label in legend.get_children():
		entry.autowrap_mode = TextServer.AUTOWRAP_OFF
	_minimap = NightMiniMapScript.new()
	_minimap.name = "NightMiniMap"
	_minimap.controller = self
	_minimap.source_map = map_art_night if map_art_night != null else map_art_day
	if _minimap.source_map == null:
		_minimap.source_map = $Ground.texture
	_minimap.world_bounds_px = map_bounds_px
	_minimap.custom_minimum_size.y = 154
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_minimap)

func _show_choice() -> void:
	var h = choice_half
	if h == null or _choice_lbl == null:
		return
	var med := has_medicine()
	var lines: Array[String] = [
		_tr("抉择 · 他在发烧（半人 %s）", "CHOICE · Feverish (Half-human %s)") % h.tag,
		"",
		_tr("一个半人缩在雪里发抖。瞳孔还在，但烫得吓人。", "A half-human shivers in the snow. His pupils still focus, but he burns with fever."),
		_tr("清杀队分不清他和狂暴者 —— 手电扫到就开枪。", "The purge squad cannot tell him from a rabid — if their beam finds him, they shoot."),
		"",
		_tr("[1]  喂阿司匹林 + 热水（各 1）　良知 +7", "[1]  Give Aspirin + Hot Water (1 each)  Conscience +7")
			+ ("" if med else _tr("　—— 缺药", "  — missing supplies")),
		_tr("[2]  绕开，别惹麻烦　良知 −2", "[2]  Slip past, avoid trouble  Conscience −2"),
		_tr("[3]  撬棍灭口，划一道卌　良知 −10", "[3]  Silence with crowbar, carve a mark  Conscience −10"),
		_tr("[Esc]  先不决定（他会继续烧）", "[Esc]  Decide later (the fever keeps rising)"),
	]
	if choice_msg != "":
		lines.append("")
		lines.append(choice_msg)
	_choice_lbl.text = "\n".join(lines)
	_choice_panel.visible = true

func _label(txt: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _mono_label(txt: String, size: int, col: Color) -> Label:
	var l := _label(txt, size, col)
	l.add_theme_font_override("font", SovietUI.mono_font())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## 一枚十格五角星仪表：返回 [仪表, 数值 Label]（体温 / 健康共用一套）
func _meter_row(parent: Node, zh: String, col: Color) -> Array:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.custom_minimum_size = Vector2(156, 0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(head)
	var disp_name := _tr(zh, "Warmth" if zh == "体温" else ("Health" if zh == "生命" else zh))
	var nm := _label(disp_name, 15, SovietUI.BONE_DIM)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nm)
	var val := _mono_label("100%", 14, col)
	head.add_child(val)
	var m = SovietStarMeter.new()
	m.name = "StarMeter_" + zh
	m.fill = col
	m.fill_low = SovietUI.FROST if zh == "体温" else SovietUI.BLOOD_HI
	m.track = SovietUI.INK
	m.edge = SovietUI.OCHRE_DIM if zh == "体温" else SovietUI.STEEL_LIT
	m.custom_minimum_size = Vector2(98, 70)
	m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_child(m)
	return [m, val]


## 开场档案卡：这是什么地方 / 危险度 / 夜长 / 从哪儿出去
func _update_brief_text() -> void:
	if _brief_lbl == null:
		return
	var lines: Array[String] = []
	lines.append(String(beats.get("stamp", "СССР")) + "　·　" + String(beats.get("zone", "")))
	lines.append("")
	for b in beats.get("brief", []):
		lines.append(String(b))
	lines.append("")
	lines.append("危险度 %s　·　夜长 %s　·　撤离：%s" % [
		SovietUI.danger_pips(int(beats.get("danger", 3))),
		SovietUI.clock(night_max) if in_campaign else "无限制（独立地图）",
		extract_zh])
	_brief_lbl.text = "\n".join(lines)


## 核心体温在仪表上的颜色：正常是钠灯的琥珀，失温转霜蓝
func _warm_color() -> Color:
	if warmth <= 20.0:
		return SovietUI.FROST
	if warmth <= 35.0:
		return SovietUI.SIGNAL
	return SovietUI.OCHRE


func _nearest_unvisited_landmark() -> Dictionary:
	var best: Dictionary = {}
	var bd := 1e9
	for l in landmarks:
		if String(l.get("name", "")) in landmark_seen:
			continue
		var p := _m_px(l.get("pos", [0.0, 0.0]))
		var d := dist_m(player.global_position, p)
		if d < bd:
			bd = d
			best = l
	return best


## ---------------------------------------------------------------------------
## HUD 按变化刷新：每帧只算一个廉价签名（HUD 文字依赖的状态 + 量化后的玩家位置 + 进度百分比 + 时钟秒），
## 签名变了才整页重排文字；签名不变时最多 HUD_MAX_STALE 秒也强制刷一次（敌人走动带来的距离 / 方位变化）。
## 仪表与屏幕边框每帧照常更新。直接调用 _refresh_hud()（事件、测试）仍然是整页刷新。
## ---------------------------------------------------------------------------
const HUD_MAX_STALE := 0.1
const HUD_POS_QUANT := 24.0       # 玩家位置量化步长（像素）：约 0.4 米，方位 / 距离文字够用
var _hud_sig: int = 0
var _hud_age := 0.0
var hud_full_refreshes := 0       # 计数：基准与测试用来确认节流生效

func _hud_signature() -> int:
	var pp: Vector2 = player.global_position if player != null else Vector2.ZERO
	var attempt = _campaign_attempt()
	var story_bits := 0
	if attempt != null:
		story_bits = (1 if attempt.story_objective_reached else 0) | (2 if attempt.manor_release_reached else 0)
		story_bits += (attempt.manor_photo_slot + 2) * 4 + (attempt.manor_trade_slot + 3) * 4096
	return hash([state, pack, weapon, int(mag.get(weapon, 0)), int(reserve.get(weapon, 0)), reload_left > 0.0,
		cans, borrowed, int(conscience), tally, int(hp), int(warmth), zone_id,
		player.crouching if player != null else false, player.sprinting if player != null else false,
		player.flashlight_on if player != null else false, player.on_slush if player != null else false,
		Vector2i(pp / HUD_POS_QUANT), floori(extract_prog * 100.0), floori(search_prog * 100.0),
		int(night_left), dawn_t > 0.0, landmark_seen.size(), beat_phase, int(ceil(maxf(0.0, beat_timer))),
		interaction_kind, int(ceil(_yelena_stop_cooldown)), weapon_mods.get(weapon, []).size(),
		mission_marker != null, story_bits, half_saved, half_lost])

func _hud_tick(delta: float) -> void:
	if _m_warm == null:
		return
	_hud_age += delta
	var sig := _hud_signature()
	if sig != _hud_sig or _hud_age >= HUD_MAX_STALE:
		_hud_sig = sig
		_hud_age = 0.0
		_refresh_hud()
		return
	# 文字不变：只喂仪表与边框（都自带去抖）
	_m_warm.set_value(warmth / 100.0)
	_m_hp.set_value(hp / 100.0)
	if _chrome != null:
		var d := clampf(maxf(tension_level(), beat_flare), 0.0, 1.0)
		if state == "downed":
			d = 1.0
		_chrome.set_danger(d)


## HUD 每帧刷新的颜色覆盖只在变化时才写：add_theme_color_override 每次都会发主题变更通知、触发重排。
var _hud_color_cache: Dictionary = {}

func _hud_color(c: Control, col: Color) -> void:
	if c == null:
		return
	var key := c.get_instance_id()
	if _hud_color_cache.get(key) == col:
		return
	_hud_color_cache[key] = col
	c.add_theme_color_override("font_color", col)


func _refresh_hud() -> void:
	if _m_warm == null:
		return
	hud_full_refreshes += 1
	_m_warm.set_value(warmth / 100.0)
	_m_hp.set_value(hp / 100.0)
	_m_warm.fill = _warm_color()
	_lbl_warm_val.text = SovietUI.pct(warmth / 100.0)
	_lbl_hp_val.text = SovietUI.pct(hp / 100.0)
	_hud_color(_lbl_warm_val, _warm_color())
	_hud_color(_lbl_hp_val, SovietUI.BLOOD_LIT if hp <= 35.0 else SovietUI.BONE_DIM)

	# --- 时钟（战役里是离天亮还有多久；F2 独立跑是自由行动） ---
	if in_campaign:
		_lbl_clock.text = (_tr("天亮 %s", "DAWN %s") if dawn_t <= 0.0 else _tr("发白 %s", "FADING %s")) % SovietUI.clock(night_left)
		_hud_color(_lbl_clock, SovietUI.SIGNAL if dawn_t > 0.0 else SovietUI.BONE)
	else:
		_lbl_clock.text = "СВОБОДНЫЙ РЕЙД"
		_hud_color(_lbl_clock, SovietUI.BONE_DIM)

	# --- 姿态 / 读数一行 ---
	var stance := _tr("蹲伏", "Crouch") if player.crouching else (_tr("冲刺", "Sprint") if player.sprinting else _tr("步行", "Walk"))
	var light := _tr("手电开", "Light On") if player.flashlight_on else _tr("手电关", "Light Off")
	exposure_label = "手电亮" if player.flashlight_on else ("灯下" if is_lit(player.global_position) else "暗处")
	var lit := _tr("暴露", "Exposed") if exposure_label != "暗处" else _tr("暗处", "Dark")
	_lbl_status.text = _tr("%s  ·  %s  ·  %s  ·  罐头 %d\n借刀 %d  ·  良知 %+d  ·  卌 %s",
		"%s  ·  %s  ·  %s  ·  Cans %d\nLured %d  ·  Conscience %+d  ·  Marks %s") % [
		stance, light, lit, cans, borrowed, int(conscience), SovietUI.tally_glyphs(tally)]

	# --- 当前所在区（白 / 红 / 黑）---
	if _lbl_zone != null:
		if zone_id == "":
			_lbl_zone.text = ""
		else:
			var inf := Zones.info(zone_id)
			var line := String(inf.get("zh", zone_id))
			if _is_en():
				line = {"white": "White Zone · Safe", "red": "Red Zone · Restricted", "black": "Black Zone · Dead Zone"}.get(zone_id, line)
			if zone_id == "red":
				line += _tr("  ·  禁止进入（白区户口）", "  ·  Trespass (White-zone pass)")
			elif zone_id == "black":
				line += _tr("  ·  尸群无上限", "  ·  Unbounded swarm")
			_lbl_zone.text = _tr("所在区  ", "Zone  ") + line
			_hud_color(_lbl_zone, inf.get("hud_col", SovietUI.BONE_DIM))

	# --- 手里的家伙 ---
	var slots: Array[String] = []
	for sl in weapon_slots():
		if bool(sl["owned"]):
			var slot_lbl := String(sl["label"])
			if _is_en():
				slot_lbl = {"crowbar": "Crowbar", "pistol": "TT-33", "rifle": "Mosin", "shotgun": "Shotgun", "cleaver": "Cleaver"}.get(String(sl["id"]), slot_lbl)
			var tag := "%d·%s" % [int(sl["slot"]), slot_lbl]
			slots.append("[%s]" % tag if String(sl["id"]) == weapon else tag)
	var wline := Arsenal.label(weapon, int(mag.get(weapon, 0)), int(reserve.get(weapon, 0)), "en" if _is_en() else "zh")
	var installed_names: Array[String] = []
	for mod_id in weapon_mods.get(weapon, []):
		installed_names.append(item_name(String(mod_id)))
	if not installed_names.is_empty():
		wline += "  · " + " / ".join(installed_names)
	if reload_left > 0.0:
		wline += _tr("  装填中…", "  Reloading…")
	elif cur_is_gun() and int(mag.get(weapon, 0)) == 0:
		wline += _tr("  空仓 · R 装填", "  Empty · R Reload")
	_lbl_weapon.text = "%s\n%s" % [wline, "　".join(slots)]
	_hud_color(_lbl_weapon, SovietUI.SIGNAL if cur_is_gun() and int(mag.get(weapon, 0)) == 0 else SovietUI.BONE)

	var names: Array[String] = []
	for id in pack:
		names.append(item_name(id))
	var sep_items := ", " if _is_en() else "、"
	var bag_line := _tr("背包 %d/%d：%s", "Pack %d/%d: %s") % [pack.size(), bag_max,
		sep_items.join(names) if not names.is_empty() else "—"]
	# 天色发白后预告天亮的损失：按背包顺序隔项保留（与结算规则同口径）
	if in_campaign and dawn_t > 0.0 and pack.size() > 1:
		var keep: Array[String] = []
		for i in range(0, names.size(), 2):
			keep.append(names[i])
		bag_line += _tr("\n天亮被抓只保得住：", "\nDawn keeps only: ") + sep_items.join(keep)
	_lbl_bag.text = bag_line

	# --- 地图、任务与世界标记使用相同的任务状态 ---
	var has_prize := pack.has(prize)
	var attempt = _campaign_attempt()
	mission_marker = objective_px if objective_px != exit_px and not has_prize else null
	mission_marker_title = "目标"
	mission_marker_optional = false
	if attempt != null and level_id in ["station_buran_yard", "eagle_beak_cliff", "broadcast_tower_302"]:
		mission_marker = null if attempt.story_objective_reached else objective_px
		_lbl_target.text = "目标已完成。沿标记撤离。" if attempt.story_objective_reached else objective_zh
		if level_id == "broadcast_tower_302" and not attempt.story_objective_reached:
			_lbl_target.text = "在播音台长按 E，等传输完成"
			if search_target != null and search_target.name == &"RadioDesk":
				_lbl_target.text = "正在传输 · %d%%" % int(search_prog * 100)
		_lbl_bearing.text = "" if attempt.story_objective_reached else "目标方位  " + SovietUI.bearing_line(to_m(objective_px - player.global_position))
		_hud_color(_lbl_bearing, SovietUI.OCHRE)
	elif _tracking_signal():
		mission_marker = null if attempt.market_signal_found else objective_px
		mission_marker_title = "4.17 MHz · 旧信号检修室"
		_lbl_target.text = "已确认 4.17 MHz。撤回后听叶莲娜的线索。" if attempt.market_signal_found else "到旧信号检修室确认 4.17 MHz。6.66 MHz 是假药摊。"
		_lbl_bearing.text = "" if attempt.market_signal_found else "检修室  " + SovietUI.bearing_line(to_m(objective_px - player.global_position))
		_hud_color(_lbl_bearing, SovietUI.OCHRE)
	elif attempt != null and level_id == "market" and mission_retry:
		mission_marker = null
		_lbl_target.text = "黑市的物资已经耗尽。沿标记撤离，确认栖身处。"
		_lbl_bearing.text = ""
	elif attempt != null and level_id == "manor" and RaidBridge.sim.manor_choice_settled():
		mission_marker = null
		_lbl_target.text = "庄园抉择已结算。可以搜集余下物资，或沿标记撤离。"
		_lbl_bearing.text = ""
	elif attempt != null and level_id == "manor":
		mission_marker = objective_px
		var manor_plan := "evidence"
		if bool(RaidBridge.sim.flags.get("manor_plan_trade", false)):
			manor_plan = "trade"
		elif bool(RaidBridge.sim.flags.get("manor_plan_release", false)):
			manor_plan = "release"
		if attempt.story_objective_reached:
			mission_marker = null
			if manor_plan == "release":
				_lbl_target.text = "地下室的人已放出。沿标记撤离。"
			elif manor_plan == "trade":
				_lbl_target.text = "配给凭条已取。沿标记撤离。"
			else:
				_lbl_target.text = "照片已拍。沿标记撤离。"
			_lbl_bearing.text = ""
		elif manor_plan == "trade":
			_lbl_target.text = "去配给托盘取凭条，回去后才算成交。"
			_lbl_bearing.text = "配给托盘  " + SovietUI.bearing_line(to_m(objective_px - player.global_position))
		elif manor_plan == "release":
			_lbl_target.text = "打开门禁锁盒，让地下室的人沿围墙离开。"
			_lbl_bearing.text = "门禁锁盒  " + SovietUI.bearing_line(to_m(objective_px - player.global_position))
		else:
			_lbl_target.text = "在焚化炉进料口拍下台账，保留一格背包。"
			_lbl_bearing.text = "进料口  " + SovietUI.bearing_line(to_m(objective_px - player.global_position))
		_hud_color(_lbl_bearing, SovietUI.OCHRE)
	elif first_coldstore_visit:
		var checked := COLDSTORE_TRACE in landmark_seen
		var sealed_meds: Node2D = $World/Props/SealedMeds
		var searched := bool(sealed_meds.get_meta("searched", false))
		_lbl_bearing.text = "北雨棚已查看 · 转运票残号 04" if checked else ""
		mission_marker = null
		if pack.has("dial"):
			_lbl_target.text = "腹透液已装包。带回 602 给母亲。" if checked else "腹透液已装包。现在撤离，或绕去北雨棚找拉娜的线索。"
		elif searched:
			_lbl_target.text = "封存箱已搜过，背包里没有腹透液。"
		else:
			_lbl_target.text = ("背包已满。到南库封存箱挑一件物资留下，换装母亲的腹透液。"
				if pack.size() >= bag_max else "去南库封存箱取母亲的腹透液。背包要留一格。")
			mission_marker = interact_point(sealed_meds)
			mission_marker_title = "南库封存箱"
			_lbl_bearing.text = "◆ 封存箱  " + SovietUI.bearing_line(to_m(mission_marker - player.global_position))
		if not checked and (searched or pack.has("dial")):
			for landmark in landmarks:
				if landmark.get("name") == COLDSTORE_TRACE:
					mission_marker = _m_px(landmark["pos"])
					mission_marker_title = "北雨棚"
					mission_marker_optional = true
					_lbl_bearing.text = "◇ 可选 · 北雨棚  " + SovietUI.bearing_line(to_m(mission_marker - player.global_position))
					break
		_hud_color(_lbl_bearing, SovietUI.OCHRE)
	elif has_prize:
		_lbl_target.text = _tr("%s 已经在背包里 —— 回撤离点。", "%s is in your pack — head to extraction.") % item_name(prize)
		_lbl_bearing.text = _tr("目标方位  已完成", "Objective  Complete")
		_hud_color(_lbl_bearing, SovietUI.ASH)
	else:
		_lbl_target.text = _objective_display()
		_lbl_bearing.text = _tr("目标方位  ", "Bearing  ") + _bearing(to_m(objective_px - player.global_position))
		_hud_color(_lbl_bearing, SovietUI.OCHRE)
	_lbl_bearing.visible = not _lbl_bearing.text.is_empty()
	var exit_delta: Vector2 = exit_px - player.global_position
	var near_exit := dist_m(player.global_position, exit_px) <= REACH
	_lbl_exit.text = _tr("■ 撤离点  %s\n%s", "■ Extraction  %s\n%s") % [
		_tr("已抵达", "Reached") if near_exit else _bearing(to_m(exit_delta)), _extract_display()]

	var chasing := 0
	for r in rabids:
		if r.state in ["chase", "windup", "lunge"]:
			chasing += 1
	var threats: Array[String] = []
	if chasing > 0:
		threats.append(_tr("被 %d 只狂暴者盯上", "Pursued by %d rabid(s)") % chasing)
	var near_s = null
	var near_d := 1e9
	for s in soldiers:
		if not s.is_alive():
			continue
		var d := dist_m(player.global_position, s.global_position)
		if d < near_d:
			near_d = d
			near_s = s
	if near_s != null and near_d <= 26.0:
		var head := _tr("最近清杀兵 %dm %s", "Nearest OSK %dm %s") % [int(round(near_d)),
			_bearing_dir(to_m(near_s.global_position - player.global_position))]
		if near_s.state == "alert":
			head = _tr("清杀兵锁定！ ", "OSK LOCKED ON! ") + head
		threats.append(head)
	if player.on_slush:
		threats.append(_tr("脚下冻雪泥（噪声 ×2）", "Frozen slush underfoot (Noise ×2)"))
	if beat_phase == "warn":
		threats.append(_tr("环境警报：", "Hazard warning: ") + (_tr("溜放车皮", "Loose boxcar") if String(beat_events[beat_idx % beat_events.size()].get("kind", "")) == "hump" else _tr("炉口爆燃", "Furnace flare")))
	elif beat_phase == "live":
		threats.append(_tr("环境警报：正在进行", "Hazard active"))
	_lbl_threat.text = "\n".join(threats)
	_lbl_threat.visible = not threats.is_empty()
	_hud_color(_lbl_threat, SovietUI.BLOOD_LIT if (chasing > 0 or (near_s != null and near_s.state == "alert")) else SovietUI.SIGNAL)

	var lmk := _tr("勘踏 %d/%d", "Landmarks %d/%d") % [landmark_seen.size(), landmarks.size()]
	var nxt := _nearest_unvisited_landmark()
	if not nxt.is_empty():
		lmk += _tr("　·　未勘：%s %s", "  ·  Next: %s %s") % [String(nxt.get("name", "")),
			_bearing(to_m(_m_px(nxt.get("pos", [0.0, 0.0])) - player.global_position))]
	if not beat_events.is_empty() and beat_phase == "":
		lmk += _tr("　·　下次节拍 %ds", "  ·  Next hazard %ds") % int(ceil(maxf(0.0, beat_timer)))
	_lbl_landmarks.text = lmk

	# --- 底栏：交互键与当前进度 ---
	var mech := nearest_mechanism()
	var near_half = nearest_half()
	var near_drop := nearest_loot_pickup()
	if state == "interaction" and interaction_kind == "sealed_meds":
		_lbl_hint.text = _tr("Enter 展开清单    ↑↓ 挑选后按 Enter 确定    1 换取    Esc 合盖",
			"Enter: open list    ↑↓ then Enter: select    1: exchange    Esc: close")
	elif extract_prog > 0.0 and state == "play":
		_lbl_hint.text = _tr("持续按住 E · 撤离中 %d%%", "Hold E · Extracting %d%%") % mini(99, roundi(extract_prog * 100.0))
	elif search_prog > 0.0 and state == "play":
		_lbl_hint.text = _tr("持续按住 E · %s %d%%", "Hold E · %s %d%%") % [
			_tr("传输中", "Transmitting") if level_id == "broadcast_tower_302" and search_target != null and search_target.name == &"RadioDesk" else _tr("搜刮中", "Searching"),
			floori(search_prog * 100.0)]
	elif prioritizes_extraction():
		_lbl_hint.text = _tr("长按 E 撤离", "Hold E to extract")
	elif near_half != null:
		_lbl_hint.text = _tr("E · 半人 %s 在发烧 —— 喂药 / 绕开 / 灭口", "E · Half-human %s has fever — treat / bypass / silence") % near_half.tag
	elif not mech.is_empty():
		_lbl_hint.text = "E · " + String(mech.get("prompt", ""))
	elif near_drop != null:
		var drop_id := String(near_drop.get_meta("loot_id", ""))
		var drop_name := item_name(drop_id) if (_is_en() and String(near_drop.get_meta("loot_kind", "")) == "item" and drop_id != "") \
			else String(near_drop.get_meta("label_zh", _tr("物资", "Supplies")))
		_lbl_hint.text = _tr("E · 拾取掉落：%s", "E · Pick up: %s") % drop_name
	elif nearest_market() != null:
		_lbl_hint.text = _tr("E · 与黑市商人交谈 / 交易", "E · Talk / trade with market broker")
	elif nearest_survivor() != null:
		_lbl_hint.text = _tr("E · 与幸存者交谈", "E · Talk to survivor")
	elif nearest_container() != null or nearest_corpse() != null:
		_lbl_hint.text = _tr("长按 E 搜刮", "Hold E to search")
	elif near_exit:
		_lbl_hint.text = _tr("长按 E 撤离", "Hold E to extract")
	elif dawn_t > 0.0:
		_lbl_hint.text = _tr("天快亮了 · 沿右上的蓝色方位前往撤离点", "Dawn approaching · Follow the blue bearing to extraction")
	else:
		_lbl_hint.text = _tr("WASD 移动   Ctrl 蹲行   F 手电   Q 处决   E 互动   Esc 暂停",
			"WASD Move   Ctrl Crouch   F Light   Q Execute   E Interact   Esc Pause")
		if cur_is_gun():
			_lbl_hint.text += _tr("   R 装填", "   R Reload")
		if pack.has("water"):
			_lbl_hint.text += _tr("   Z 热水", "   Z Water")
		if pack.has("band"):
			_lbl_hint.text += _tr("   H 绷带", "   H Bandage")
	var hold_progress := maxf(extract_prog, search_prog)
	var show_side_action := state == "play" and hold_progress <= 0.0 and not near_exit
	if show_side_action and mate_id == "yelena":
		_lbl_hint.text += _tr("\nC 命令清杀兵停步", "\nC Order OSK patrol to halt") if _yelena_stop_cooldown <= 0.0 \
			else _tr("　·　C 冷却 %.0fs", "  ·  C cooldown %.0fs") % ceilf(_yelena_stop_cooldown)
	elif show_side_action and mate_id == "zakhar":
		var near_trader := nearest_market()
		var near_body := nearest_corpse()
		var zakhar_hint := _tr("V 抢劫商人/半人", "V Rob trader/half-human")
		if near_half != null and not bool(near_half.get_meta("zakhar_robbed", false)):
			zakhar_hint = _tr("V 抢半人物资", "V Rob half-human")
		elif near_trader != null:
			zakhar_hint = _tr("V 抢商人物资", "V Rob trader")
		elif near_half != null:
			zakhar_hint = _tr("E 半人抉择", "E Half-human choice")
		elif near_body != null:
			zakhar_hint = _tr("尸体搜刮额外 +1", "Extra +1 corpse loot")
		_lbl_hint.text += _tr("　·　", "  ·  ") + zakhar_hint
	_action_panel.visible = state == "play" or (state == "interaction" and interaction_kind == "sealed_meds")
	_action_progress.visible = state == "play" and hold_progress > 0.0
	_action_progress.value = clampf(hold_progress, 0.0, 1.0)
	var hint_color := SovietUI.FROST if prioritizes_extraction() else SovietUI.BONE
	_hud_color(_lbl_hint, hint_color)

	# --- 屏幕边框：警报时边缘渗红 ---
	if _chrome != null:
		var d := clampf(maxf(tension_level(), beat_flare), 0.0, 1.0)
		if state == "downed":
			d = 1.0
		_chrome.set_danger(d)

	# --- 中央读数 ---
	var again_hint := _tr("F5 / Enter / Esc 重来", "F5 / Enter / Esc Retry") if not in_campaign else _tr("Enter 回 602 室", "Enter: Return to Room 602")
	match state:
		"play", "choice", "interaction":
			_lbl_center.text = ""
		"downed":
			var downed_text := _tr("被狂暴者扑倒了\n高烧的身体烫得像炉子。", "Tackled by a rabid\nIts fevered body burns like a furnace.") \
				if not downed_by_osk else _tr("被清杀队枪击倒下\n枪声在雪地里远远传开。", "Gunned down by the purge squad\nThe shot echoes across the snow.")
			_lbl_center.text = "%s\n\n%s" % [downed_text, again_hint]
			_hud_color(_lbl_center, SovietUI.BLOOD_HI)
		"frozen":
			_lbl_center.text = _tr("体温耗尽，倒在了雪里\n\n%s", "Core warmth depleted — collapsed in the snow\n\n%s") % again_hint
			_hud_color(_lbl_center, SovietUI.FROST)
		"dawn":
			_lbl_center.text = _tr("天亮了\n你连滚带爬回到撤离点——只带得回一半。\n\n%s",
				"Dawn broke\nYou scrambled back to extraction — keeping only half your haul.\n\n%s") % again_hint
			_hud_color(_lbl_center, SovietUI.FROST)
		"abort":
			_lbl_center.text = _tr("你放弃了这次夜潜\n背包里的东西全留在了雪里。\n\n%s",
				"Raid aborted\nEverything in your pack was left in the snow.\n\n%s") % again_hint
			_hud_color(_lbl_center, SovietUI.SIGNAL)
		"extracted":
			var names2: Array[String] = []
			for id in pack:
				names2.append(item_name(id))
			var line := ""
			if prize == "dial":
				line = _tr("妈妈今晚有透析液了。", "Mother has dialysis fluid tonight.") if has_prize \
					else _tr("空着手回去，妈妈还在等透析液。", "Empty-handed — Mother is still waiting for dialysis fluid.")
			else:
				line = _tr("带回来的东西能换明天的口粮和药。", "What you brought back can buy tomorrow's rations and medicine.") if not pack.is_empty() \
					else _tr("空着手回去，602 室还是冷的。", "Empty-handed — Room 602 stays cold.")
			var moral := _tr("良知 %+d · 救下半人 %d · 误杀 %d · 卌 %s",
				"Conscience %+d · Saved %d · Lost %d · Marks %s") % [int(conscience), half_saved, half_lost,
				SovietUI.tally_glyphs(tally)]
			var lmk_line := _tr("勘踏 %d/%d · 借刀 ×%d", "Landmarks %d/%d · Lured ×%d") % [landmark_seen.size(), landmarks.size(), borrowed]
			_lbl_center.text = _tr("撤离成功 · %d 件物资\n%s\n%s\n%s\n%s\n\n%s",
				"EXTRACTED · %d ITEM(S)\n%s\n%s\n%s\n%s\n\n%s") % [
				pack.size(), (", " if _is_en() else "、").join(names2), line, moral, lmk_line,
				_tr("F5 / Enter / Esc 再来一夜", "F5 / Enter / Esc Play again") if not in_campaign else _tr("Enter 回 602 室 · 结算", "Enter: Return to Room 602 · Debrief")]
			_hud_color(_lbl_center, SovietUI.FROST)
	if _btn_end_return != null:
		_btn_end_return.visible = in_campaign and END_STATES.has(state)
		_btn_end_return.text = _tr("回到 602 室", "Return to Room 602") if in_campaign else ""


func _on_end_return_pressed() -> void:
	if in_campaign and END_STATES.has(state):
		_return_to_campaign(state)
