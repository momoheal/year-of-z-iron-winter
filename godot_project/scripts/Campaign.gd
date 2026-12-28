extends Node2D
## Campaign.gd — 「一夜」探索循环的渲染 / 输入层（对应 HTML Exploration Demo）。
##
## 战役由 CampaignSim（RefCounted 纯数据）、本文件的立即模式 _draw() 和 CampaignHUD（CanvasLayer）组成。
## 本文件负责三块视觉：
##   1. 城市地图（900×520，13 个节点 + 已解锁路径）
##   2. 夜潜世界（26px/米、y 轴 0.62 压缩的 75° 斜俯视，程序化街区 + 雾 + 探照锥 + 波纹）
##   3. 基地 / 结算 / 结局的背景交给 scripts/ui/CampaignBackdrop.gd（夜景立面 + 窗光 + 钠灯），这里只叠雪
## 所有可点击的按钮都在 HUD 里；地图节点本身用鼠标在世界里点选（_unhandled_input）。

const SimScript := preload("res://scripts/CampaignSim.gd")
const HudScript := preload("res://scripts/CampaignHUD.gd")
const SfxScript := preload("res://scripts/Sfx.gd")
const Data := preload("res://scripts/CampaignData.gd")
const BackdropScript := preload("res://scripts/ui/CampaignBackdrop.gd")
const SovietUI := preload("res://scripts/ui/SovietUI.gd")
const TEX_CITY_MAP := preload("res://art/60_ui/UI_City_Map.png")
const TEX_RADIAL := preload("res://art/50_vfx/VFX_Light_Radial_Soft.png")
# 支线夜潜（_draw_raid）材质化：可平铺雪 / 灰泥地面、侧视立面、容器贴图。
# 实体（玩家 / 敌人 / 伙伴）保持与节点化场景一致的程序化风格。
const TEX_SNOW := preload("res://art/20_tileset/TIL_Snow_Tile.png")
const TEX_CONCRETE := preload("res://art/20_tileset/TIL_Concrete_Tile.png")
const TEX_FACADE := preload("res://art/20_tileset/TIL_Facade_Town_A.png")
const TEX_CONTS := {
	"crate": preload("res://art/30_props/PRP_Crate_Wood_Stack.png"),
	"locker": preload("res://art/30_props/PRP_Locker_ElectricCabinet.png"),
	"medcab": preload("res://art/30_props/PRP_MedCabinet.png"),
	"briefcase": preload("res://art/30_props/PRP_Locker_ElectricCabinet.png"),
	"safe": preload("res://art/30_props/PRP_Locker_ElectricCabinet.png"),
	"hidden": preload("res://art/30_props/PRP_Crate_Wood_Stack.png"),
	"car": preload("res://art/30_props/PRP_Car_Moskvich_Wreck.png"),
	"dumpster": preload("res://art/30_props/PRP_Dumpster_Steel.png"),
	"supply": preload("res://art/30_props/PRP_SupplyCrates_Military.png"),
	"fridge": preload("res://art/30_props/PRP_ColdStore_Chest.png"),
	"corpse": preload("res://art/30_props/PRP_Corpse_Tarp.png"),
}
# 支线夜潜实体贴图化：主关同款角色 spritesheet（12列×3行 S/E/N，72×112/帧，W=E翻转）
const TEX_CHR := {
	"player": preload("res://art/10_characters/CHR_01_Aleksei/CHR_01_Aleksei_Sheet.png"),
	"rabid": preload("res://art/10_characters/CHR_03_Rabid/CHR_03_Rabid_Sheet.png"),
	"osk": preload("res://art/10_characters/CHR_05_OSK/CHR_05_OSK_Sheet.png"),
	"half": preload("res://art/10_characters/CHR_04_HalfHuman/CHR_04_HalfHuman_Sheet.png"),
}
const TEX_SURVIVOR := preload("res://art/30_props/PRP_Survivor_Stand.png")
const MATE_TEX := {   # 伙伴立绘前缀（+ Stand/Walk0..Walk7.png）
	"ash": "res://art/30_props/PRP_Ash_",
	"anna": "res://art/30_props/PRP_Anna_",
	"gulya": "res://art/30_props/PRP_Gulya_",
	"pavel": "res://art/30_props/PRP_Pavel_",
	"ivan": "res://art/30_props/PRP_Ivan_",
	"yelena": "res://art/30_props/PRP_Yelena_",
	"zakhar": "res://art/30_props/PRP_Zakhar_",
}

const SCREEN := Vector2(1920, 1080)
const TOP := 74.0                    # 顶栏高度
const VIEW_C := Vector2(960.0, 600.0)  # 世界投影中心（顶栏以下的视觉中心）
const MAP_RECT := Rect2(30, 128, 900, 520)
const MAP_PICK_R := 62.0
const BREATH_PERIOD := 3.4           # 呼吸白气的周期，和夜潜场景的 Breath.gd 对齐
const QA_MAP_SCENES := {
	KEY_F2: "res://scenes/night_explore.tscn",
	KEY_F3: "res://scenes/night_marshalling.tscn",
	KEY_F4: "res://scenes/night_manor.tscn",
	KEY_F5: "res://scenes/night_mine.tscn",
	KEY_F6: "res://scenes/night_market.tscn",
}

const COL := {
	"bg": Color("#05070a"),
	"floor": Color("#1a2230"),
	"floor2": Color("#161d29"),
	"slush": Color("#24404e"),
	"grout": Color("#0c1118"),
	"wallTop": Color("#2a3444"),
	"wallFront": Color("#141a24"),
	"wallEdge": Color("#4a5a70"),
	"door": Color("#6b4a2b"),
	"wedge": Color("#9a7425"),
	"cover": Color("#3a3f46"),
	"fence": Color("#64748b"),
	"player": Color("#e2e8f0"),
	"rabid": Color("#ef4444"),
	"osk": Color("#38bdf8"),
	"half": Color("#f59e0b"),
	"mate": Color("#4ade80"),
	"good": Color("#34d399"),
	"warn": Color("#fbbf24"),
	"bad": Color("#f43f5e"),
}

const SFX_ALIAS := {
	"good": "beep", "hit": "akm", "swing": "wedge", "jam": "bonejam",
	"extract": "beep", "bad": "thirst", "osk": "akm", "gun": "akm",
	"can": "can", "wedge": "wedge", "rabid": "thirst", "half": "thirst",
}

var sim
var hud
var sfx
var font: SystemFont
var snow: Array[Vector3] = []      # x, y, speed
var t: float = 0.0
var shake := 0.0
var _save_key := ""
var _save_retry_at := 0
var _save_retry_delay := 1000
var _save_attempt_key := ""
var _save_dirty := false
var _qa_maps_enabled := false
var backdrop: Node2D                # 标题 / 602 室 / 地图 / 结算的夜景背景（夜潜灰盒时隐藏）

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--check-export" in args:
		set_process_unhandled_input(false)
		preload("res://tools/check_export.gd").run.call_deferred(get_tree())
		return
	_qa_maps_enabled = "--qa-maps" in args
	# P1: 从夜潜场景回来时，RaidBridge 持有原 CampaignSim（含 stash/day/flags），
	# 取回复用；否则才开新档。
	if RaidBridge.active:
		sim = RaidBridge.take_sim()
	if sim == null:
		# 桥上没有 sim（新游戏 / 异常路径）：开新档，而不是在后面对 null 取 sound_on 崩溃
		sim = SimScript.new()
	elif _unsettled_node_raid(sim):
		# 节点化夜潜没有提交结果就回来了（场景异常退出等）：作废这一局、退回携带物，
		# 不能把它当旧灰盒夜潜在 602 的界面里原地跑起来。
		push_warning("Campaign: returned from a node raid without a result; departure cancelled")
		sim.cancel_departure()
	# 流程层把数据桥注入给 sim：sim 不再自己去场景树里找 autoload
	sim.raid_bridge = RaidBridge
	font = SovietUI.body_font()            # 与 HUD 共用同一套正文字体栈（SovietUI 统一维护兜底）
	backdrop = BackdropScript.new()
	backdrop.name = "Backdrop"
	add_child(backdrop)
	hud = HudScript.new()
	add_child(hud)
	hud.bind_campaign(sim, self)
	# P2.5：节点化夜潜场景里按过 M，回来时顶栏按钮要跟着变
	hud.set_sound_on(bool(sim.sound_on))
	if hud.has_signal("ui_sfx"):
		hud.connect("ui_sfx", Callable(self, "_on_ui_sfx"))
	sfx = SfxScript.new()
	add_child(sfx)
	for i in 160:
		snow.append(Vector3(randf() * SCREEN.x, randf() * SCREEN.y, 12.0 + randf() * 46.0))

## 回到战役时这一局仍开着、又是节点化地点（不该在本场景里跑灰盒）→ true。
static func _unsettled_node_raid(s) -> bool:
	if s.phase != "raid" or s.raid == null or s.pending_scene != "":
		return false
	return String(s.raid.loc.get("scene", "")) != ""

func _on_ui_sfx(name: String) -> void:
	if sfx != null and sfx.has_method(name):
		sfx.call(name)

# ============================================================================
# 主循环
# ============================================================================
func _process(delta: float) -> void:
	if sim == null:
		return
	# P1: depart 设了 pending_scene → 切到节点化夜潜场景
	#     （story_open 时先在本场景播完剧情，下一帧再切）
	#     剧情对白和抉择之后的图片幻灯都播完了才切，不然还没看就被切走了。
	if sim.pending_scene != "" and not sim.story_open and not hud.overlay_active():
		var sc: String = sim.pending_scene
		sim.pending_scene = ""
		var err := get_tree().change_scene_to_file(sc)
		if err == OK:
			return
		RaidBridge.clear()
		sim.cancel_departure()
		hud.show_departure_error()
	t += delta
	if sfx != null:
		sfx.set_muted(not hud.sound_on)
	sim.sound_on = hud.sound_on        # depart 时把它塞进 cfg，交给夜潜场景
	var paused: bool = sim.story_open or sim.abort_confirm or sim.logbook_open or sim.help_open \
		or hud.overlay_active() or sim.pending_scene != ""
	if sim.phase == "raid" and sim.greybox_raid() != null and not sim.greybox_raid().over and not paused:
		var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var mouse_world := screen_to_world(get_viewport().get_mouse_position())
		sim.greybox_raid().update(delta, move, Input.is_action_pressed("crouch"),
			Input.is_action_pressed("sprint"), mouse_world, Input.is_action_pressed("interact"))
		_drain_sfx()
		if sim.greybox_raid().over and sim.phase == "raid":
			sim.finish_raid(sim.greybox_raid().phase)
	_autosave()
	shimmy_snow(delta)
	hud.refresh()
	queue_redraw()

## 自动存档：进入安全点或有剧情进度时写入；失败时最多间隔 8 秒重试。
## 夜潜中途不存 —— 退出游戏 = 这一夜没发生过，回到出发前的 602 室。
func _autosave() -> void:
	var key := "%s|%d" % [sim.phase, sim.day]
	if key != _save_attempt_key:
		_save_attempt_key = key
		_save_retry_at = 0
		_save_retry_delay = 1000
	if not SaveGame.can_save(sim):
		_save_key = ""
		return
	if (key == _save_key and not _save_dirty) or Time.get_ticks_msec() < _save_retry_at:
		return
	if SaveGame.save(sim):
		_save_key = key
		_save_dirty = false
		_save_retry_at = 0
		_save_retry_delay = 1000
		hud.note_saved()
	else:
		_save_retry_at = Time.get_ticks_msec() + _save_retry_delay
		_save_retry_delay = mini(_save_retry_delay * 2, 8000)
		hud.warn_save(SaveGame.last_error)

func request_autosave() -> void:
	_save_dirty = true
	_autosave()

func _drain_sfx() -> void:
	if sim.greybox_raid() == null or sfx == null:
		return
	for e in sim.greybox_raid().drain_sfx():
		var name: String = String(SFX_ALIAS.get(String(e), String(e)))
		sfx.play(name)

func shimmy_snow(dt: float) -> void:
	for i in snow.size():
		var s := snow[i]
		s.y += s.z * dt
		s.x += sin(t * 0.6 + float(i)) * 6.0 * dt
		if s.y > SCREEN.y:
			s.y = -4.0
			s.x = randf() * SCREEN.x
		snow[i] = s

func _input(event: InputEvent) -> void:
	if sim == null or not sim.story_open or hud.overlay_active():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		match event.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				hud.advance_story()
			KEY_1, KEY_KP_1:
				hud.choose_story(0)
			KEY_2, KEY_KP_2:
				hud.choose_story(1)
			KEY_3, KEY_KP_3:
				hud.choose_story(2)
			KEY_ESCAPE:
				if not sim.first_act_pending():
					sim.close_story()


func _unhandled_input(event: InputEvent) -> void:
	if hud.overlay_active() or sim.pending_scene != "":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			if sim.phase == "raid":
				sim.abort_confirm = not sim.abort_confirm
			elif sim.help_open:
				sim.help_open = false
			elif sim.logbook_open:
				sim.logbook_open = false
			elif sim.phase == "map":
				sim.phase = "base"
			return
		if k == KEY_F9:
			hud.open_save_menu()               # 存档 / 读档面板（夜潜途中不开）
			return
		if _qa_maps_enabled and sim.phase == "title" and QA_MAP_SCENES.has(k):
			get_tree().change_scene_to_file(QA_MAP_SCENES[k])
			return
		if k == KEY_M:
			hud.toggle_sound()         # 顶栏那个「音效：开 (M)」按钮终于对得起自己的提示
			return
		if k == KEY_L and sim.phase != "raid":
			sim.toggle_lang()
			return
		if sim.phase == "raid" and sim.greybox_raid() != null:
			_raid_key(k)
			return
		if k == KEY_ENTER or k == KEY_KP_ENTER:
			if sim.phase == "title":
				# 有存档时 Enter = 继续；新开局要点按钮并确认，防止一下把存档盖掉
				if SaveGame.has_save():
					hud.continue_game()
				else:
					hud.start_new_game()
			elif sim.phase == "report":
				sim.to_base()
			elif sim.phase == "base":
				if not sim.night_complete:
					hud.open_map()
			elif sim.phase == "map" and not (sim.help_open or sim.logbook_open):
				hud.depart_to(sim.location(sim.selected_loc))
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if sim.phase == "map":
				_pick_node(get_viewport().get_mouse_position())
			elif sim.phase == "raid" and sim.greybox_raid() != null and not sim.greybox_raid().over \
					and not (sim.story_open or sim.abort_confirm or sim.logbook_open or sim.help_open):
				sim.greybox_raid().attack()

func _raid_key(k: int) -> void:
	if sim.greybox_raid().over:
		return
	match k:
		KEY_Q, KEY_Z:
			sim.greybox_raid().drink()
		KEY_H:
			sim.greybox_raid().use_bandage()
		KEY_R:
			sim.greybox_raid().reload_gun()
		KEY_G:
			sim.greybox_raid().throw_can(screen_to_world(get_viewport().get_mouse_position()))
		KEY_SPACE:
			sim.greybox_raid().attack()

func _pick_node(mouse: Vector2) -> void:
	var local := (mouse - MAP_RECT.position)
	if not MAP_RECT.has_point(mouse):
		return
	var best := ""
	var bd := MAP_PICK_R
	for L in Data.LOCS:
		var d := Vector2(float(L["x"]) - local.x, float(L["y"]) - local.y).length()
		if d < bd:
			bd = d
			best = String(L["id"])
	if best != "":
		sim.selected_loc = best
		sim.phase = "map"

# ============================================================================
# 世界 ↔ 屏幕
# ============================================================================
func screen_to_world(sp: Vector2) -> Vector2:
	if sim.phase != "raid" or sim.greybox_raid() == null:
		return Vector2.ZERO
	var cam: Vector2 = sim.greybox_raid().cam
	return Vector2((sp.x - VIEW_C.x) / Data.PPM + cam.x,
		(sp.y - VIEW_C.y) / (Data.PPM * Data.SQUASH) + cam.y)

func project(sim_raid, wx: float, wy: float) -> Vector2:
	var cam: Vector2 = sim_raid.cam
	return Vector2((wx - cam.x) * Data.PPM + VIEW_C.x,
		(wy - cam.y) * Data.PPM * Data.SQUASH + VIEW_C.y)

# ============================================================================
# 绘制
# ============================================================================
func _draw() -> void:
	if sim == null:
		return
	# 只有灰盒夜潜在本场景里画地图；节点化夜潜切场景前的那几帧（出发剧情）仍画城区地图
	var in_raid: bool = sim.phase == "raid" and sim.greybox_raid() != null
	var departing: bool = sim.phase == "raid" and not in_raid
	if backdrop != null:
		backdrop.visible = not in_raid
		backdrop.mode = "map" if departing else String(sim.phase)
	if in_raid:
		draw_rect(Rect2(Vector2.ZERO, SCREEN), COL["bg"], true)
		_draw_raid()
	elif sim.phase == "map" or departing:
		_draw_city_map()
	_draw_snow()
	if sim.phase == "raid" and sim.greybox_raid() != null:
		_draw_raid_overlays()

func _draw_snow() -> void:
	var base_a := 0.06 if sim.phase == "raid" else 0.22
	for i in snow.size():
		var s := snow[i]
		# 三层景深飘雪：远景细雪雾、中景雪片、近景柔和风雪斜飘
		var depth := clampf((s.z - 12.0) / 46.0, 0.0, 1.0)
		var rad := lerpf(0.9, 2.3, depth)
		var a := base_a * lerpf(0.45, 1.0, depth)
		var p := Vector2(s.x, s.y)
		if depth > 0.65:
			draw_line(p, p + Vector2(-rad * 1.4, -rad * 2.2), Color(0.86, 0.93, 1.0, a * 0.55), 1.2, true)
		draw_circle(p, rad, Color(0.90, 0.95, 1.0, a))

func _draw_city_map() -> void:
	# 地图底板：AI 手绘城区夜景（雪覆街区 / 冰河 / 铁路），配双层黄铜钢板档案框
	draw_rect(MAP_RECT.grow(6.0), Color(0.02, 0.03, 0.04, 0.82), true)
	draw_texture_rect(TEX_CITY_MAP, MAP_RECT, false)
	# 四周轻暗角压边，让地图融入战役界面
	draw_rect(MAP_RECT, Color(0.02, 0.03, 0.04, 0.16), false, 6.0)
	draw_rect(MAP_RECT.grow(1.0), Color(SovietUI.STEEL.r, SovietUI.STEEL.g, SovietUI.STEEL.b, 0.85), false, 2.0)
	draw_rect(MAP_RECT.grow(5.0), Color(SovietUI.OCHRE_DIM.r, SovietUI.OCHRE_DIM.g, SovietUI.OCHRE_DIM.b, 0.72), false, 1.5)
	# 四角 L 形黄铜角码
	var cl := 22.0
	var corner_col := Color(SovietUI.OCHRE, 0.82)
	var mr := MAP_RECT.grow(5.0)
	draw_line(mr.position, mr.position + Vector2(cl, 0), corner_col, 2.5)
	draw_line(mr.position, mr.position + Vector2(0, cl), corner_col, 2.5)
	draw_line(Vector2(mr.end.x, mr.position.y), Vector2(mr.end.x - cl, mr.position.y), corner_col, 2.5)
	draw_line(Vector2(mr.end.x, mr.position.y), Vector2(mr.end.x, mr.position.y + cl), corner_col, 2.5)
	draw_line(Vector2(mr.position.x, mr.end.y), Vector2(mr.position.x + cl, mr.end.y), corner_col, 2.5)
	draw_line(Vector2(mr.position.x, mr.end.y), Vector2(mr.position.x, mr.end.y - cl), corner_col, 2.5)
	draw_line(mr.end, mr.end + Vector2(-cl, 0), corner_col, 2.5)
	draw_line(mr.end, mr.end + Vector2(0, -cl), corner_col, 2.5)
	# 路径：从 3 号居住区（基地）连到每个已解锁节点
	var base_pos := Vector2(150, 330)
	var q := MAP_RECT.position + base_pos
	for L in Data.LOCS:
		var ok: bool = sim.loc_unlocked(L)
		if not ok:
			continue
		var p := MAP_RECT.position + Vector2(float(L["x"]), float(L["y"]))
		var sel_line: bool = String(L["id"]) == sim.selected_loc
		var line_col := Color(SovietUI.OCHRE, 0.65) if sel_line else Color(0.32, 0.50, 0.44, 0.55)
		draw_dashed_line(q, p, Color(0.01, 0.02, 0.03, 0.55), 3.4 if sel_line else 2.6, 9.0)
		draw_dashed_line(q, p, line_col, 2.2 if sel_line else 1.6, 9.0)
	# 节点与高可读性深色铭牌标签
	var pulse := 0.5 + 0.5 * sin(t * 3.2)
	for L in Data.LOCS:
		var p2 := MAP_RECT.position + Vector2(float(L["x"]), float(L["y"]))
		var ok2: bool = sim.loc_unlocked(L)
		var sel: bool = String(L["id"]) == sim.selected_loc
		var is_story: bool = String(L.get("story", "")) != ""
		var st: Dictionary = sim.node_state(String(L["id"]))
		var rad := 9.0 if ok2 else 6.0
		var col := Color("#8fb4c4") if ok2 else Color("#34414e")
		if is_story:
			col = Color("#f5b038") if ok2 else Color("#5c4724")
		if sel or (ok2 and is_story):
			var gr := (30.0 + 6.0 * pulse) if sel else 22.0
			var gcol := Color(0.98, 0.74, 0.22, 0.28 + 0.14 * pulse) if sel else Color(0.95, 0.65, 0.18, 0.16)
			draw_texture_rect(TEX_RADIAL, Rect2(p2 - Vector2(gr, gr), Vector2(gr * 2.0, gr * 2.0)), false, gcol)
		draw_circle(p2, rad + 2.4, Color(0.02, 0.03, 0.04, 0.92))
		draw_circle(p2, rad, col)
		if ok2:
			draw_arc(p2, rad + 4.5, 0.0, TAU, 24, Color(0.02, 0.03, 0.04, 0.65), 2.0, true)
			if float(st.get("left", 1.0)) < 0.35:
				draw_circle(p2, rad * 0.45, Color("#0b1015"))
		if sel:
			draw_arc(p2, rad + 11.0 + 2.0 * pulse, -PI / 2, -PI / 2 + TAU, 32, Color("#fbbf24"), 2.4, true)
			draw_arc(p2, rad + 15.0 + 2.0 * pulse, -PI / 2, -PI / 2 + TAU, 32, Color(0.98, 0.75, 0.14, 0.35), 1.4, true)
		var label: String = String(L["zh"] if sim.lang == "zh" else L["en"])
		if label.contains(" · "):
			label = label.split(" · ")[1]
		var fs := 16
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lp := p2 + Vector2(-tw / 2.0, 31)
		lp.x = clampf(lp.x, MAP_RECT.position.x + 12.0, MAP_RECT.end.x - tw - 12.0)
		lp.y = clampf(lp.y, MAP_RECT.position.y + 44.0, MAP_RECT.end.y - 10.0)
		# 半透明墨色底牌，让地名在雪地、铁轨与高光上都清晰锐利
		var pill := Rect2(lp.x - 6.0, lp.y - fs + 1.0, tw + 12.0, fs + 6.0)
		draw_rect(pill, Color(0.03, 0.045, 0.06, 0.84 if ok2 else 0.62), true)
		var border_col := Color(SovietUI.OCHRE, 0.88) if sel else (Color(SovietUI.STEEL_LIT, 0.65) if ok2 else Color(SovietUI.STEEL, 0.35))
		draw_rect(pill, border_col, false, 1.2 if sel else 1.0)
		var text_col := Color("#f5ebd6") if sel else (Color(0.84, 0.88, 0.92, 0.96) if ok2 else Color(0.62, 0.68, 0.74, 0.68))
		draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, text_col)
	# 左上角图幅标头牌
	var header_txt := "НОВОРСК-17 · 第 %d 夜" % sim.day if sim.lang == "zh" else "NOVORSK-17 · NIGHT %d" % sim.day
	var htw := font.get_string_size(header_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var hbox := Rect2(MAP_RECT.position + Vector2(10, 10), Vector2(htw + 22.0, 26.0))
	draw_rect(hbox, Color(0.04, 0.055, 0.065, 0.90), true)
	draw_rect(hbox, Color(SovietUI.OCHRE_DIM, 0.8), false, 1.2)
	draw_rect(Rect2(hbox.position, Vector2(4.0, hbox.size.y)), SovietUI.BLOOD_LIT, true)
	draw_string(font, hbox.position + Vector2(12, 18), header_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SovietUI.OCHRE)

# ----------------------------------------------------------------------------
# 夜潜世界
# ----------------------------------------------------------------------------
func _draw_raid() -> void:
	var R = sim.greybox_raid()
	if R == null:
		return
	var g: PackedByteArray = R.grid
	var W: int = R.W
	var H: int = R.H
	var pw := Data.PPM
	var ph := Data.PPM * Data.SQUASH
	var ht := Data.WALL_H * Data.PPM
	var cam: Vector2 = R.cam
	var i0: int = maxi(0, int(floor(cam.x - VIEW_C.x / pw)) - 1)
	var i1: int = mini(W - 1, int(ceil(cam.x + VIEW_C.x / pw)) + 1)
	var j0: int = maxi(0, int(floor(cam.y - VIEW_C.y / ph)) - 1)
	var j1: int = mini(H - 1, int(ceil(cam.y + (SCREEN.y - VIEW_C.y) / ph)) + 1)

	# ---- 地面：真实雪 / 灰泥材质平铺（替代纯色块灰盒），按 tile 类型叠色保留可读性 ----
	var indoor_locs := ["boiler", "underpass", "workshop", "archive"]
	var gtex: Texture2D = TEX_CONCRETE if indoor_locs.has(sim.selected_loc) else TEX_SNOW
	var gsz := Vector2(gtex.get_size())
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var s: Vector2 = project(R, float(i), float(j))
			if R.explored[j * W + i] == 0:
				draw_rect(Rect2(s, Vector2(pw + 1, ph + 1)), COL["bg"], true)
				continue
			var v: int = g[j * W + i]
			var reg := Rect2(fmod(i * pw, gsz.x), fmod(j * ph, gsz.y), pw + 1, ph + 1)
			draw_texture_rect_region(gtex, Rect2(s, Vector2(pw + 1, ph + 1)), reg)
			var c := Color(1, 1, 1, 0)
			if v == Data.TT_SLUSH:
				c = Color(0.2, 0.34, 0.42, 0.4)
			elif v == Data.TT_COVER or v == Data.TT_FENCE:
				c = Color(0.05, 0.07, 0.1, 0.3)
			elif v == Data.TT_WALL:
				c = Color(0.03, 0.05, 0.08, 0.45)
			elif v == Data.TT_DOOR or v == Data.TT_WEDGED or v == Data.TT_BDOOR:
				c = Color(0.05, 0.07, 0.1, 0.3)
			if c.a > 0.0:
				draw_rect(Rect2(s, Vector2(pw + 1, ph + 1)), c, true)

	# ---- 血渍 ----
	for d in R.decals:
		var ds: Vector2 = project(R, float(d["x"]), float(d["y"]))
		var dc := Color(String(d["c"]))
		dc.a = 0.62
		draw_circle(ds, 8.0, dc)
		draw_circle(ds + Vector2(5, -2), 4.5, dc)
		draw_circle(ds + Vector2(-6, 2), 3.5, dc)

	# ---- 立面（按行 y 排序，天然遮挡）----
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			if R.explored[j * W + i] == 0:
				continue
			var vv: int = g[j * W + i]
			var sp: Vector2 = project(R, float(i), float(j))
			if vv == Data.TT_WALL:
				var inner: bool = R.at(i - 1, j) == Data.TT_WALL and R.at(i + 1, j) == Data.TT_WALL \
					and R.at(i, j - 1) == Data.TT_WALL and R.at(i, j + 1) == Data.TT_WALL
				if inner:
					# 实心内墙：深色材质（正常被外墙遮挡，透视 / 全图时也有纹理而非纯黑块）
					var ireg := Rect2(fmod(i * pw, gsz.x), fmod(j * ph, gsz.y), pw + 1, ph + ht)
					draw_texture_rect_region(TEX_CONCRETE,
						Rect2(sp + Vector2(0, -ht), Vector2(pw + 1, ph + ht)), ireg, Color(0.3, 0.33, 0.4))
				else:
					# 侧视立面贴图（斜俯视 + 立面，替代纯色盒）
					var fw := float(TEX_FACADE.get_width())
					var freg := Rect2(fmod(i * pw, maxf(1.0, fw - pw - 1.0)), 0.0, pw + 1, ph + ht)
					draw_texture_rect_region(TEX_FACADE,
						Rect2(sp + Vector2(0, -ht), Vector2(pw + 1, ph + ht)), freg)
			elif vv == Data.TT_BDOOR:
				_draw_box(sp, pw, ph, ht * 0.9, Color("#6b4a2b"), Color("#2a1e12"), Color("#8a6a3c"))
				draw_rect(Rect2(sp + Vector2(pw * 0.45, ph * 0.3), Vector2(3, ht * 0.5)),
					Color("#1a1208"), true)
			elif vv == Data.TT_WEDGED:
				_draw_box(sp, pw, ph, ht * 0.95, COL["wedge"], Color("#2f2410"), Color("#c99b33"))
				draw_line(sp + Vector2(pw * 0.2, ph + ht * 0.55), sp + Vector2(pw * 0.8, ph + ht * 0.2),
					Color("#f59e0b"), 3.0)
			elif vv == Data.TT_DOOR:
				draw_rect(Rect2(sp, Vector2(pw + 1, ph + 1)), Color("#1a212b"), true)
				draw_rect(Rect2(sp + Vector2(0, -ht * 0.7), Vector2(pw * 0.14, ht * 0.72)),
					COL["door"], true)
				draw_rect(Rect2(sp + Vector2(pw * 0.86, -ht * 0.7), Vector2(pw * 0.14, ht * 0.72)),
					COL["door"], true)
				draw_rect(Rect2(sp + Vector2(0, -ht * 0.74), Vector2(pw, ht * 0.18)),
					Color("#3f2d1a"), true)
			elif vv == Data.TT_COVER:
				_draw_box(sp + Vector2(0, ph * 0.18), pw * 0.94, ph * 0.64, ht * 0.38,
					COL["cover"], Color("#1d242e"), Color("#556274"))
				for k in 3:
					draw_rect(Rect2(sp + Vector2(3 + k * (pw / 3.0), ph * 0.3),
						Vector2(pw * 0.16, ph * 0.4)), Color(0.45, 0.3, 0.18, 0.35), true)
			elif vv == Data.TT_FENCE:
				for k in 4:
					draw_line(sp + Vector2(k * (pw / 4.0), 0),
						sp + Vector2(k * (pw / 4.0), -ht * 0.8), COL["fence"], 1.0)
				draw_line(sp + Vector2(0, -ht * 0.8), sp + Vector2(pw, -ht * 0.8), COL["fence"], 1.0)
		# 该行容器
		for c in R.conts:
			if int(floor(float(c["y"]))) != j:
				continue
			if R.explored[j * W + int(floor(float(c["x"])))] == 0:
				continue
			_draw_container(R, c, pw, ph, ht)

	# ---- 火堆 ----
	for f in R.fires:
		var fs2: Vector2 = project(R, f.x, f.y)
		var pulse := 1.0 + sin(t * 3.1 + f.x) * 0.12
		for ring in 3:
			var rr: float = (16.0 + ring * 11.0) * pulse
			draw_circle(fs2, rr, Color(1.0, 0.55, 0.15, 0.045))
		draw_circle(fs2, 7.0, Color("#f59e0b"))
		draw_circle(fs2, 3.5, Color("#fde68a"))

	# ---- 实体 ----
	for e in R.ents:
		if e.dead:
			continue
		if R.explored[int(floor(e.y)) * W + int(floor(e.x))] == 0:
			continue
		var es: Vector2 = project(R, e.x, e.y)
		if not R.tile_visible_at(e.x, e.y) and e.kind != "mate":
			continue
		match e.kind:
			"rabid":
				_draw_rabid(es, e)
			"osk":
				_draw_osk(es, e)
			"half":
				_draw_half(es, e)
			"mate":
				var mv := _is_moving(e, es)
				var flip := false
				if _prev_dir.has(e):
					flip = cos(float(_prev_dir[e])) < 0.0
				var mh := 36.0 if e.id == "ash" else 46.0
				draw_circle(es + Vector2(0, 2), 8.0, Color(0.0, 0.0, 0.0, 0.45))
				_draw_still(es, _mate_tex(e.id, mv), flip, mh)
				_draw_name(es + Vector2(0, -mh - 6.0), _mate_name(e.id), "#4ade80")
			"survivor":
				var mv2 := _is_moving(e, es)
				var flip2 := false
				if _prev_dir.has(e):
					flip2 = cos(float(_prev_dir[e])) < 0.0
				draw_circle(es + Vector2(0, 2), 8.0, Color(0.0, 0.0, 0.0, 0.45))
				_draw_still(es, TEX_SURVIVOR, flip2, 46.0)
	# 容器上的「暗格」提示（伊万）
	for c2 in R.conts:
		if bool(c2.get("searched", false)) or String(c2["type"]) != "hidden":
			continue
		if sim.mate != "ivan":
			continue
		var cs: Vector2 = project(R, float(c2["x"]), float(c2["y"]))
		draw_arc(cs, 14.0, 0.0, TAU, 18, Color(0.98, 0.75, 0.14, 0.6), 1.5)

	# ---- 玩家 ----
	_draw_player(R, pw, ph)

	# ---- 雾 / 已知区域压暗 ----
	for j2 in range(j0, j1 + 1):
		for i2 in range(i0, i1 + 1):
			var vis: bool = R.vis[j2 * W + i2] == 1
			if vis:
				continue
			var s3: Vector2 = project(R, float(i2), float(j2))
			var expl: bool = R.explored[j2 * W + i2] == 1
			draw_rect(Rect2(s3, Vector2(pw + 1, ph + 1)),
				Color(0.02, 0.03, 0.04, 0.55 if expl else 1.0), true)

	# ---- 视野扇形边缘柔光 ----
	if R.poly.size() > 2:
		var pts := PackedVector2Array()
		for p in R.poly:
			pts.append(project(R, p.x, p.y) + Vector2(0, -2))
		draw_colored_polygon(pts, Color(0.88, 0.94, 1.0, 0.035))

	# ---- 波纹 ----
	for r in R.ripples:
		var rs: Vector2 = project(R, r.x, r.y)
		var a2: float = clampf(1.0 - r.r / maxf(0.01, r.max_r), 0.0, 1.0) * 0.7 * r.life
		var col := Color(String(r.color))
		col.a = a2
		_ellipse_arc(rs, r.r * Data.PPM, r.r * Data.PPM * Data.SQUASH, 0.0, TAU, 30, col, 1.6)

	# ---- 飞罐 ----
	for c3 in R.thrown_cans:
		var cp: Vector2 = project(R, lerpf(c3.x, c3.tx, c3.progress), lerpf(c3.y, c3.ty, c3.progress))
		draw_rect(Rect2(cp - Vector2(4, 4), Vector2(8, 8)), Color("#94a3b8"), true)

	# ---- 浮字 ----
	for f2 in R.floats:
		var fp: Vector2 = project(R, f2.x, f2.y)
		var txt: String = String(f2.zh if sim.lang == "zh" else f2.en)
		var fs3 := 17
		var fc := Color(String(f2.color))
		fc.a = clampf(f2.life, 0.0, 1.0)
		var rows := txt.split("\n")
		for ri in rows.size():
			var row := rows[ri]
			var w2: float = font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
			draw_string(font, fp + Vector2(-w2 / 2.0, 20.0 * ri), row, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, fc)

var _prev_pos: Dictionary = {}    # 实体上一帧屏幕位置（移动 / 朝向检测）
var _prev_dir: Dictionary = {}    # 实体最近移动方向（弧度）
var _mate_cache: Dictionary = {}  # 伙伴立绘帧缓存


func _is_moving(key: Variant, s: Vector2) -> bool:
	var mv := false
	if _prev_pos.has(key):
		var d: Vector2 = s - (_prev_pos[key] as Vector2)
		if d.length() > 0.45:
			mv = true
			_prev_dir[key] = d.angle()
	_prev_pos[key] = s
	return mv


## 角色 spritesheet（12列×3行 S/E/N，72×112/帧）：选方向行 + 站/走列 + 翻转 + 缩放
func _draw_char(s: Vector2, kind: String, face: float, moving: bool, h: float, tint: Color = Color(1, 1, 1, 1)) -> void:
	var deg := rad_to_deg(face)
	var row := 0
	var flip := false
	if absf(deg) <= 50.0:
		row = 1
	elif absf(deg) >= 130.0:
		row = 1
		flip = true
	elif deg > 0.0:
		row = 0
	else:
		row = 2
	var col := 0
	if moving:
		col = 1 + int(t * 7.0) % 8
	var fw := 72.0
	var fh := 112.0
	var dw := fw * (h / fh)
	var dest := Rect2(Vector2(-dw * 0.5, -h), Vector2(dw, h))
	var src := Rect2(col * fw, row * fh, fw, fh)
	draw_set_transform(s, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	draw_texture_rect_region(TEX_CHR[kind], dest, src, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 单张立绘（伙伴 / 幸存者）：底部贴地、保持宽高比、按移动方向翻转
func _draw_still(s: Vector2, tex: Texture2D, flip: bool, h: float, tint: Color = Color(1, 1, 1, 1)) -> void:
	if tex == null:
		return
	var tsz := tex.get_size()
	var dw := tsz.x * (h / tsz.y)
	var dest := Rect2(Vector2(-dw * 0.5, -h), Vector2(dw, h))
	draw_set_transform(s, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	draw_texture_rect(tex, dest, false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _mate_tex(id: String, moving: bool) -> Texture2D:
	var suffix := "Stand"
	if moving:
		suffix = "Walk%d" % (int(t * 8.0) % 8)
	var key := id + "_" + suffix
	if not _mate_cache.has(key):
		var base: String = MATE_TEX.get(id, "")
		if base == "":
			return null
		_mate_cache[key] = load(base + suffix + ".png")
	return _mate_cache[key]


func _draw_box(sp: Vector2, w: float, h: float, ht: float, top: Color, front: Color, edge: Color) -> void:
	draw_rect(Rect2(sp + Vector2(0, -ht), Vector2(w + 1, h + 1)), top, true)
	draw_rect(Rect2(sp + Vector2(0, -ht), Vector2(w + 1, h + 1)), edge, false, 1.0)
	draw_rect(Rect2(sp + Vector2(0, h - ht), Vector2(w + 1, ht)), front, true)
	draw_line(sp + Vector2(0, h - ht), sp + Vector2(w, h - ht), edge, 1.0)

func _draw_container(R, c: Dictionary, pw: float, ph: float, ht: float) -> void:
	var sp: Vector2 = project(R, float(c["x"]) - 0.35, float(c["y"]) - 0.35)
	var w := pw * 0.85
	var h := ph * 0.85
	var hh := ht * 0.55
	var t := String(c.get("type", "crate"))
	var tex: Texture2D = TEX_CONTS.get(t, TEX_CONTS["crate"])
	# 容器贴图：保持宽高比、底部贴地；已搜刮压暗
	var th := w * (float(tex.get_height()) / float(tex.get_width()))
	var tpos := sp + Vector2(0, h - th)
	var tint := Color(0.42, 0.44, 0.48) if bool(c.get("searched", false)) else Color(1, 1, 1)
	draw_texture_rect(tex, Rect2(tpos, Vector2(w, th)), false, tint)
	if t == "medcab" and not bool(c.get("searched", false)):
		draw_rect(Rect2(tpos + Vector2(w * 0.4, th * 0.15), Vector2(w * 0.18, th * 0.18)),
			Color("#ef4444"), true)
	if t == "hidden" and not bool(c.get("searched", false)) and sim.mate == "ivan":
		draw_arc(sp + Vector2(w * 0.5, -hh * 0.6), 12.0, 0.0, TAU, 16,
			Color(0.98, 0.75, 0.14, 0.75), 2.0)

func _draw_player(R, pw: float, ph: float) -> void:
	var p = R.player
	var s: Vector2 = project(R, p.x, p.y)
	# 影子
	draw_circle(s + Vector2(0, 2), 9.0 * (1.0 if not p.sneak else 0.85),
		Color(0.0, 0.0, 0.0, 0.45))
	# 光锥
	var half: float = Data.FOV_DEG * PI / 360.0
	var rng_vis: float = R.sight_range
	var pts := PackedVector2Array([s + Vector2(0, -4)])
	for k in range(0, 25):
		var a: float = p.face - half + 2.0 * half * float(k) / 24.0
		pts.append(s + Vector2(cos(a) * rng_vis * pw, sin(a) * rng_vis * ph) + Vector2(0, -4))
	var gc := Color(0.85, 0.93, 1.0, 0.05)
	draw_colored_polygon(pts, gc)
	# 躯干：角色 sheet 贴图（站立/行走帧 + 朝向），受伤泛红光
	var moving := _is_moving("player", s)
	var tint := Color(1, 1, 1, 1)
	if p.hurt > 0.0:
		tint = Color(1.0, 0.55, 0.55)
	_draw_char(s, "player", p.face, moving, 40.0 if p.sneak else 46.0, tint)
	_draw_breath(s, p.face)
	# 头顶血条（只在受伤时）
	if p.hp < 100.0:
		var wgt := 34.0
		draw_rect(Rect2(s + Vector2(-wgt / 2.0, -40), Vector2(wgt, 4)), Color(0.0, 0.0, 0.0, 0.6), true)
		draw_rect(Rect2(s + Vector2(-wgt / 2.0, -40), Vector2(wgt * clampf(p.hp / 100.0, 0.0, 1.0), 4)),
			COL["good"] if p.hp > 45.0 else COL["bad"], true)

## 严寒呼吸白气。战役这一层是纯 _draw() 灰盒，挂不了 Breath.gd 那个粒子节点，
## 就用几层同心圆把同一口气画出来。两处刻意对齐夜潜的 Breath.gd：
##   1) 往「上」飘（重力反向），只带一点朝向的倾斜 —— 不是沿地面朝前走；
##   2) 边飘边胀边淡，一次呼出 3 团连成一串。
## draw_circle 是硬边，单独一层会像塑料球，所以每团用 3 层递减半径叠出软边。
func _draw_breath(s: Vector2, face: float) -> void:
	var u := fmod(t, BREATH_PERIOD) / BREATH_PERIOD
	if u > 0.5:
		return                                  # 后半个周期是闭气，什么都不呼
	var k := u / 0.5                            # 0 = 刚呼出，1 = 散尽
	var lean := Vector2(cos(face), sin(face) * Data.SQUASH) * 0.30
	var a := sin(k * PI)                        # 两头 0、中间最浓
	for i in 3:
		var d := k * (6.0 + i * 7.0)            # 越靠后的那团飘得越远
		# 起点在头顶上方（角色高 46，嘴就在 42 附近），然后往上升 —— 不要贴着胸口冒
		var c := s + Vector2(0, -42.0 - d) + lean * d
		var r := 2.4 + k * (3.4 + i * 1.8)
		for j in 3:
			draw_circle(c, r * (1.0 - j * 0.32),
				Color(0.92, 0.95, 1.0, a * (0.28 - 0.06 * i + j * 0.07)))

func _draw_rabid(s: Vector2, e) -> void:
	draw_circle(s + Vector2(0, 2), 11.0 if e.brute else 9.0, Color(0.0, 0.0, 0.0, 0.5))
	var moving := _is_moving(e, s)
	var face := float(_prev_dir.get(e, e.face))   # 朝最近移动方向
	_draw_char(s, "rabid", face, moving, 52.0 if e.brute else 38.0)
	# 撕咬前摇
	if float(e.bite) > 0.2:
		draw_arc(s + Vector2(0, -8), 16.0, -0.7, 0.7, 8, Color(1.0, 0.4, 0.4, 0.7), 2.0)
	if float(e.hit_flash) > 0.0:
		draw_circle(s + Vector2(0, -8), 12.0, Color(1.0, 1.0, 1.0, 0.35))
	if e.state == "chase":
		draw_string(font, s + Vector2(-8, -34), "!",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#ef4444"))

func _draw_osk(s: Vector2, e) -> void:
	draw_circle(s + Vector2(0, 2), 9.0, Color(0.0, 0.0, 0.0, 0.5))
	# 手电锥
	var half: float = 22.5 * PI / 180.0
	var cone := PackedVector2Array([s + Vector2(0, -10)])
	for k in range(0, 15):
		var a: float = float(e.face) - half + 2.0 * half * float(k) / 14.0
		cone.append(s + Vector2(cos(a) * 14.0 * Data.PPM, sin(a) * 14.0 * Data.PPM * Data.SQUASH) + Vector2(0, -10))
	draw_colored_polygon(cone, Color(0.55, 0.83, 0.98, 0.055 + 0.06 * clampf(float(e.suspect), 0.0, 1.0)))
	# 躯干：角色 sheet 贴图（站立/行走帧 + 朝向）
	var moving := _is_moving(e, s)
	_draw_char(s, "osk", e.face, moving, 46.0)
	if float(e.lock) > 0.05:
		draw_arc(s + Vector2(0, -8), 13.0, -PI / 2, -PI / 2 + TAU * clampf(float(e.lock), 0.0, 1.0),
			18, Color("#7dd3fc"), 2.0)

func _draw_half(s: Vector2, e) -> void:
	var a := 0.85 + sin(float(e.ph) * 2.0) * 0.1
	draw_circle(s + Vector2(0, 2), 7.0, Color(0.0, 0.0, 0.0, 0.4))
	_draw_char(s, "half", PI / 2.0, false, 44.0, Color(1, 1, 1, a))
	if sim.mate == "anna":
		_draw_name(s + Vector2(0, -26), "0419 · 半人", "#f59e0b")
	elif e.used:
		_draw_name(s + Vector2(0, -26), "已救助", "#34d399")

func _draw_name(pos: Vector2, txt: String, hex: String) -> void:
	var c := Color(hex)
	c.a = 0.85
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, pos + Vector2(-w / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, c)

func _mate_name(id: String) -> String:
	var m: Dictionary = Data.mate(id)
	return String(m.get("zh" if sim.lang == "zh" else "en", id))

func _ellipse_arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, steps: int,
		col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for k in range(steps + 1):
		var a: float = a0 + (a1 - a0) * float(k) / float(steps)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width, true)

func _draw_raid_overlays() -> void:
	var R = sim.greybox_raid()
	if R == null:
		return
	var p = R.player
	# 受伤红边
	if p.hp < 40.0 or p.hurt > 0.0:
		var a := clampf((40.0 - p.hp) / 60.0, 0.0, 0.55)
		draw_rect(Rect2(0, TOP, SCREEN.x, SCREEN.y - TOP), Color(0.94, 0.27, 0.27, a * 0.22), true)
		for k in 4:
			draw_rect(Rect2(0, TOP + k * 6, SCREEN.x, 6), Color(0.94, 0.27, 0.27, a * 0.10), true)
	# 失温蓝边
	if p.warmth < 35.0:
		var a2 := clampf((35.0 - p.warmth) / 35.0, 0.0, 1.0) * 0.22
		draw_rect(Rect2(0, TOP, SCREEN.x, SCREEN.y - TOP), Color(0.49, 0.83, 0.99, a2 * 0.5), true)
		for k in 4:
			draw_rect(Rect2(0, SCREEN.y - (k + 1) * 7, SCREEN.x, 7), Color(0.49, 0.83, 0.99, a2 * 0.2), true)
	# 交互进度环
	if R.search_prog > 0.0:
		_ellipse_arc(VIEW_C, 120.0, 40.0, -PI / 2, -PI / 2 + TAU * R.search_prog, 40,
			Color(0.98, 0.85, 0.4, 0.85), 4.0)
	if R.extract_prog > 0.0:
		_ellipse_arc(project(R, R.entry.x, R.entry.y), 26.0, 18.0, -PI / 2,
			-PI / 2 + TAU * R.extract_prog, 30, Color(0.2, 0.9, 0.5, 0.9), 3.0)
	if R.wedge_prog > 0.0:
		_ellipse_arc(VIEW_C, 90.0, 30.0, -PI / 2, -PI / 2 + TAU * R.wedge_prog, 32,
			Color(0.98, 0.75, 0.14, 0.9), 4.0)
	if R.bdoor_prog > 0.0:
		_ellipse_arc(VIEW_C, 90.0, 30.0, -PI / 2, -PI / 2 + TAU * R.bdoor_prog, 32,
			Color(0.75, 0.6, 0.3, 0.9), 4.0)

