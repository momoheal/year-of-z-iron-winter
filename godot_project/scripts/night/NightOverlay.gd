extends Node2D
## NightOverlay.gd — 世界空间的玩法读数：噪声波纹、清杀兵的 ?/! 、狂暴者 / 半人辨识、可搜刮提示、飞罐、撤离点、浮字。
## 挂在 follow_viewport 的 CanvasLayer 下：坐标与世界一致，但不受 CanvasModulate 夜色压暗。

const SQ := 0.62
const REACH := 1.45
const Data := preload("res://scripts/CampaignData.gd")
const MiniMap := preload("res://scripts/night/NightMiniMap.gd")
## 配色唯一数据源：世界读数（曳光 / 命中标记 / 提示 / 头顶读数）全部走 SovietUI 常量，
## 不再自带一套亮色 —— 夜潜画面里只留「铁灰档案 + 军旗红 / 黄铜 / 霜蓝」这一套语言。
const SovietUI := preload("res://scripts/ui/SovietUI.gd")
## 声纹可访问性：六类声纹的非颜色冗余（线型 + 中心图标）。纯数据模块，见其内注释。
const RippleStyle := preload("res://scripts/night/NightRippleStyle.gd")
const CAN_TEX := preload("res://art/30_props/PRP_TinCan.png")
const SPARK_TEX := preload("res://art/50_vfx/VFX_Impact_Spark.png")
const BLOOD_TEX := preload("res://art/50_vfx/VFX_Blood_Mist.png")
const RADIAL_TEX := preload("res://art/50_vfx/VFX_Light_Radial_Soft.png")
## 顶部 HUD 面板（左档案卡 / 右任务卡）的下沿、底部操作栏的上沿，屏幕像素
const FLOAT_TOP_PX := 225.0
const FLOAT_BOTTOM_PX := 128.0
const CASING_TEX := preload("res://art/50_vfx/VFX_Shell_Casing.png")
## F3 调试层直接复用 AI 脚本的视锥口径，避免调试图和真实判定各画一套。
const SoldierScript := preload("res://scripts/night/NightSoldier.gd")
const DEBUG_PPM := 64.0

@onready var ctl = owner


func _is_en() -> bool:
	return ctl != null and ctl.has_method("_is_en") and bool(ctl._is_en())


func _tr(zh: String, en: String) -> String:
	return en if _is_en() else zh

func _draw() -> void:
	if ctl == null or ctl.player == null:
		return
	var p: Vector2 = ctl.player.global_position
	if ctl.state == "play":
		_draw_service_marks(p)
		_draw_posture(ctl.player.visual_position())
	# 噪声波纹（按地面压缩成椭圆）
	for r in ctl.ripples:
		var rad: float = float(r["r"]) * 64.0
		var c: Color = r["col"]
		c.a = 0.55 * float(r["life"])
		_ellipse(r["pos"], rad, rad * SQ, c, 2.0)
		# 原色椭圆之上叠一层「去色也读得懂」的形状冗余；无条件常开。
		_draw_ripple_redundancy(r, rad, c)
	# 战斗特效：曳光 / 弹着 / 血雾 / 弹壳 / 命中标记
	for tr in ctl.tracers:
		var ta: float = clampf(float(tr["life"]) / 0.07, 0.0, 1.0)
		draw_line(tr["from"], tr["to"], Color(SovietUI.SIGNAL, 0.85 * ta), 2.4, true)
		draw_circle(tr["to"], 2.2, Color(SovietUI.TITLE, ta))
	for im in ctl.impacts:
		var life: float = float(im["life"])
		var tex: Texture2D = SPARK_TEX
		if String(im.get("tex", "")).ends_with("Blood_Mist.png"):
			tex = BLOOD_TEX
		elif String(im.get("tex", "")).ends_with("Impact_Spark.png"):
			tex = SPARK_TEX
		var kk: float = clampf(life / 0.3, 0.0, 1.0)
		var sc: float = float(im.get("scale", 1.0)) * lerpf(0.7, 1.25, 1.0 - kk)
		var sz: Vector2 = tex.get_size() * sc
		draw_texture_rect(tex, Rect2(Vector2(im["pos"]) - sz * 0.5, sz), false, Color(1, 1, 1, kk))
	for c in ctl.casings:
		draw_set_transform(Vector2(c["pos"]) + Vector2(0, 0), float(c["life"]) * 9.0)
		draw_texture(CASING_TEX, -CASING_TEX.get_size() * 0.5)
		draw_set_transform(Vector2.ZERO, 0.0)
	for hm in ctl.hit_marks:
		var ha: float = clampf(float(hm["life"]) / 0.45, 0.0, 1.0)
		var hc := Color(SovietUI.OCHRE, ha)
		if bool(hm.get("kill", false)):
			hc = Color(SovietUI.BLOOD_HI, ha)
		var hp2: Vector2 = hm["pos"]
		var spread := 7.0 + (1.0 - ha) * 9.0
		for d in [Vector2(-spread, -spread), Vector2(spread, spread), Vector2(-spread, spread), Vector2(spread, -spread)]:
			draw_line(hp2, hp2 + d, hc, 3.4 if bool(hm.get("kill", false)) else 2.8, true)
		draw_circle(hp2, 2.4, hc)
	# 撤离点使用与小地图相同的蓝色方形标记，叠加雪地柔和泛光与苏联战术虚线双环。
	var ex: Vector2 = ctl.exit_px
	var pulse := 0.5 + 0.5 * sin(ctl.t * 3.0)
	if ctl.state == "play" and ctl.dist_m(p, ex) <= 18.0:
		var ec := Color(MiniMap.EXIT_COLOR, 0.58 + 0.28 * pulse)
		var reach_px := REACH * 64.0
		var ry := reach_px * SQ
		# 柔和的雪地蓝白信标光晕，让几何圈融入油画雪地
		draw_set_transform(ex, 0.0, Vector2(1.0, SQ))
		draw_texture_rect(RADIAL_TEX, Rect2(Vector2(-reach_px * 1.18, -reach_px * 1.18), Vector2(reach_px * 2.36, reach_px * 2.36)),
			false, Color(MiniMap.EXIT_COLOR.r, MiniMap.EXIT_COLOR.g, MiniMap.EXIT_COLOR.b, 0.14 + 0.08 * pulse))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 外虚线脉冲环 + 内实线环 + 暗底描边
		_ellipse(ex, reach_px + 2.0, ry + 1.4, Color(0.02, 0.04, 0.07, 0.55), 3.6)
		_ellipse_styled(ex, reach_px + 7.0 + pulse * 3.0, (reach_px + 7.0 + pulse * 3.0) * SQ,
			Color(MiniMap.EXIT_COLOR, 0.26 + 0.18 * pulse), 1.6, "dashed")
		_ellipse(ex, reach_px, ry, ec, 2.2)
		_exit_paint(ex, ec)
		_exit_badge(ex + Vector2(0, -86), _tr("■ 撤离点", "■ Extraction"), MiniMap.EXIT_COLOR)
		if ctl.extract_prog > 0.0:
			_ellipse(ex, reach_px, ry, Color(SovietUI.TITLE, 0.95), 4.5, ctl.extract_prog)
	# 与任务卡、小地图共用当前目标，走近才在场景中标记。
	if ctl.state == "play" and ctl.mission_marker is Vector2:
		var op: Vector2 = ctl.mission_marker
		var od: float = ctl.dist_m(p, op)
		if od <= 18.0:
			var k0: float = clampf((18.0 - od) / 8.0, 0.0, 1.0)
			_ellipse(op, 30.0, 30.0 * SQ, Color(SovietUI.OCHRE, 0.22 + 0.3 * k0), 1.5)
			var glyph := "◇ " if ctl.mission_marker_optional else "◆ "
			_text(op + Vector2(0, -78), glyph + String(ctl.mission_marker_title),
				Color(MiniMap.TARGET_COLOR, 0.55 + 0.35 * k0), 14)
	# 近处未搜刮容器显示小菱形；隐藏容器在发现前仍不可见。
	if ctl.state == "play":
		for container in ctl.containers:
			if not is_instance_valid(container) or bool(container.get_meta("searched", false)):
				continue
			if bool(container.get_meta("hidden", false)) and not bool(container.get_meta("revealed", false)):
				continue
			var cp: Vector2 = ctl.interact_point(container)
			var distance: float = ctl.dist_m(p, cp)
			if distance > 8.0:
				continue
			var alpha: float = clampf((8.0 - distance) / 3.0, 0.25, 0.9)
			if ctl.mission_marker is Vector2 and cp.distance_to(ctl.mission_marker) < 40.0:
				continue
			var marker := cp + Vector2(0, -48)
			var diamond := PackedVector2Array([marker + Vector2(0, -9), marker + Vector2(7, 0), marker + Vector2(0, 9), marker + Vector2(-7, 0), marker + Vector2(0, -9)])
			draw_colored_polygon(PackedVector2Array([marker + Vector2(0, -10), marker + Vector2(8, 0), marker + Vector2(0, 10), marker + Vector2(-8, 0)]),
				Color(0.03, 0.04, 0.05, alpha * 0.65))
			draw_polyline(diamond, Color(SovietUI.OCHRE, alpha), 2.4, true)
			draw_circle(marker, 2.4, Color(SovietUI.TITLE, alpha))
	# 与底部 HUD 和 E 的交互优先级一致，避免撤离时仍提示搜刮。
	if ctl.state == "play" and ctl.prioritizes_extraction():
		_text(ex + Vector2(0, -114), _tr("长按 E 撤离", "Hold E to extract"), MiniMap.EXIT_COLOR, 15)
	elif ctl.state == "play":
		var c2: Node2D = ctl.nearest_container()
		var hf = ctl.nearest_half()
		var mech: Dictionary = ctl.nearest_mechanism()
		var drop: Node2D = ctl.nearest_loot_pickup()
		if hf != null:
			_ellipse(hf.global_position, 34.0, 34.0 * SQ, Color(SovietUI.SIGNAL, 0.6), 1.5)
			_text(p + Vector2(0, -132), _tr("按 E · 他在发烧（半人 %s）", "Press E · Feverish (Half-human %s)") % hf.tag, SovietUI.SIGNAL, 15)
		elif not mech.is_empty():
			var mnode: Node2D = mech["node2d"]
			_interaction_badge(mnode.global_position + Vector2(0, -89), String(mech.get("label", _tr("操作", "Use"))))
		elif drop != null:
			_ellipse(drop.global_position, 30.0, 30.0 * SQ, Color(SovietUI.OCHRE, 0.62), 2.0)
			var drop_id := String(drop.get_meta("loot_id", ""))
			var drop_lbl := String(ctl.item_name(drop_id)) if (_is_en() and String(drop.get_meta("loot_kind", "")) == "item" and drop_id != "") \
				else String(drop.get_meta("label_zh", _tr("物资", "Supplies")))
			_text(p + Vector2(0, -132), _tr("按 E · 拾取 ", "Press E · Pick up ") + drop_lbl, Color(SovietUI.OCHRE, 0.95), 15)
		elif c2 != null:
			var ip: Vector2 = ctl.interact_point(c2)
			_ellipse(ip, 34.0, 34.0 * SQ, Color(SovietUI.OCHRE, 0.5), 1.5)
			var nm := _cont_name(c2)
			_interaction_badge(p+Vector2(0,-137), _tr("长按搜刮 · ", "Hold E · Search ") + nm)
			if ctl.search_prog > 0.0:
				_arc(p + Vector2(0, -50), 34.0, ctl.search_prog, Color(SovietUI.OCHRE, 0.95), 4.0)
	# 清杀兵头顶读数
	for s in ctl.soldiers:
		if not s.is_alive():
			continue
		var sp: Vector2 = s.global_position + Vector2(0, -128)
		var su: float = clampf(float(s.suspicion), 0.0, 1.0)
		if s.state == "alert":
			_text(sp, "!", SovietUI.BLOOD_HI, 30)
		elif su > 0.05 or s.state in ["investigate", "search"]:
			_text(sp, "?", Color(SovietUI.SIGNAL, 0.5 + su * 0.5), 26)
			_arc(sp + Vector2(0, -8), 18.0, su, Color(SovietUI.SIGNAL, 0.85), 3.0)
		if s.aim_target != null:
			if s.aim_target in ctl.halfs:
				_text(sp + Vector2(0, -26), _tr("瞄准 —— 那是半人！", "Aiming — half-human!"), SovietUI.BLOOD_HI, 15)
			else:
				_text(sp + Vector2(0, -26), _tr("瞄准", "Aiming"), Color(SovietUI.FROST, 0.9), 14)
	# 狂暴者读数：追击 ! / 起跳预警红圈（0.45s）/ 循声 ?
	for r in ctl.rabids:
		if not r.is_alive():
			continue
		var rp: Vector2 = r.global_position
		if r.state == "windup":
			var k: float = clampf(r.windup / r.WINDUP, 0.0, 1.0)
			_ellipse(rp, 30.0 + 26.0 * (1.0 - k), (30.0 + 26.0 * (1.0 - k)) * SQ, Color(SovietUI.BLOOD_HI, 0.5 + 0.5 * k), 3.0)
			_text(rp + Vector2(0, -124), "!!", SovietUI.BLOOD_HI, 30)
		elif r.state in ["chase", "lunge"]:
			_text(rp + Vector2(0, -124), "!", SovietUI.BLOOD_HI, 28)
		elif r.state == "investigate":
			_text(rp + Vector2(0, -124), "?", Color(SovietUI.BLOOD_LIT, 0.8), 22)
	# 回退半人：嗅觉辨识（7m 内标注「半人」，和狂暴者区分开）
	for h in ctl.halfs:
		if not h.is_alive():
			continue
		var hp: Vector2 = h.global_position
		var d: float = ctl.dist_m(p, hp)
		if h.state == "saved":
			if d <= 4.0:
				_text(hp + Vector2(0, -70), _tr("退烧了 · 睡着", "Fever broke · asleep"), Color(SovietUI.FROST, 0.8), 13)
			continue
		var top := -84.0 if h.state == "huddle" else -118.0      # 蜷坐时矮一截
		if d <= 7.0 and h != ctl.nearest_half():                  # 可交互时由「按 E」提示代替
			var a := clampf((7.0 - d) / 2.0, 0.0, 1.0)
			_text(hp + Vector2(0, top), _tr("半人 %s", "Half-human %s") % h.tag, Color(SovietUI.OCHRE, 0.9 * a), 15)
		if h.state == "flinch":
			_text(hp + Vector2(0, top - 20.0), "!", Color(SovietUI.SIGNAL, 0.9), 22)
		elif h.state == "drift":
			_text(hp + Vector2(0, top - 20.0), "…", Color(SovietUI.SIGNAL, 0.8), 22)
	# 飞罐（抛物线）
	for c3 in ctl.thrown:
		var k: float = clampf(float(c3["t"]), 0.0, 1.0)
		var pos: Vector2 = Vector2(c3["from"]).lerp(c3["to"], k) + Vector2(0, -sin(k * PI) * 90.0 - 40.0 * (1.0 - k))
		draw_texture(CAN_TEX, pos - Vector2(8, 13))
	# 准星（枪）/ 挥击弧（撬棍）/ 装填环
	if ctl.state == "play":
		var mw: Vector2 = ctl.get_global_mouse_position()
		if ctl.cur_is_gun():
			var w: Dictionary = ctl.cur_w()
			var spread_px: float = clampf(float(w.get("spread", 2.0)) * 2.6, 5.0, 26.0)
			var cc := Color(SovietUI.OCHRE, 0.75)
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				var u := Vector2(cos(a), sin(a))
				draw_line(mw + u * spread_px, mw + u * (spread_px + 6.0), cc, 1.6, true)
			draw_circle(mw, 1.6, cc)
			if ctl.reload_left > 0.0:
				var rk: float = 1.0 - ctl.reload_left / maxf(0.01, float(w.get("reload", 1.4)))
				_arc(p, 52.0, clampf(rk, 0.0, 1.0), Color(SovietUI.OCHRE, 0.9), 4.0)
		else:
			var sway: float = clampf(ctl.swing_t / 0.24, 0.0, 1.0)
			if sway > 0.0:
				var a0: float = ctl.player.facing - 0.85 + (1.0 - sway) * 1.7
				draw_arc(p + Vector2(0, -28), 62.0, a0 - 0.35, a0 + 0.35, 12,
					Color(SovietUI.BONE, 0.55 * sway), 5.0, true)
	# 浮字（避让四周 HUD 面板，并防止同时冒出的多条浮字互相叠盖）
	var obstacles: Array[Rect2] = _hud_obstacles()
	var placed_rects: Array[Rect2] = []
	for f in ctl.floats:
		var fc: Color = f["col"]
		fc.a = clampf(float(f["life"]), 0.0, 1.0)
		var rows := String(f["txt"]).split("\n")
		var max_w := 0.0
		for row in rows:
			max_w = maxf(max_w, ctl.font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
		var block_h := 22.0 * float(maxi(0, rows.size() - 1)) + 24.0
		var fp: Vector2 = _place_float_world(Vector2(f["pos"]), Vector2(max_w, block_h), obstacles, placed_rects)
		for ri in rows.size():
			_text(fp + Vector2(0, 22.0 * ri), rows[ri], fc, 17)
	# F3 调试层最后画，叠在正常读数之上；开关关闭时整段不执行，画面与原来一致。
	if bool(ctl.get("debug_draw")):
		_draw_debug(p)


func _hud_obstacles() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if ctl == null:
		return rects
	var hud_root := ctl.get_node_or_null("HUD/Root") as Control
	if hud_root == null:
		return rects
	for path in ["Dossier", "Navigation", "Brief", "ActionHint/Teletype", "RelicTalk", "OSKBark"]:
		var node := hud_root.get_node_or_null(path) as Control
		if node == null or not node.is_visible_in_tree():
			continue
		if path == "Brief" and node.modulate.a <= 0.08:
			continue
		var r: Rect2 = node.get_global_rect()
		if r.size.x > 4.0 and r.size.y > 4.0:
			rects.append(r.grow(14.0))
	return rects


func _place_float_world(wp: Vector2, text_size_world: Vector2, obstacles: Array[Rect2], placed: Array[Rect2]) -> Vector2:
	if ctl.cam == null:
		return wp
	var vp_size: Vector2 = get_viewport_rect().size
	var cam_center: Vector2 = ctl.cam.get_screen_center_position()
	var cam_zoom: Vector2 = ctl.cam.zoom
	var zx: float = maxf(0.01, float(cam_zoom.x))
	var zy: float = maxf(0.01, float(cam_zoom.y))
	var sp := Vector2((wp.x - cam_center.x) * zx + vp_size.x * 0.5, (wp.y - cam_center.y) * zy + vp_size.y * 0.5)
	var w_px: float = maxf(48.0, text_size_world.x * zx)
	var h_px: float = maxf(24.0, text_size_world.y * zy)
	var half_w: float = w_px * 0.5
	var top_ascent: float = 18.0 * zy
	sp.x = clampf(sp.x, half_w + 26.0, maxf(half_w + 26.0, vp_size.x - half_w - 26.0))
	sp.y = clampf(sp.y, top_ascent + 26.0, maxf(top_ascent + 26.0, vp_size.y - FLOAT_BOTTOM_PX - (h_px - top_ascent)))
	# 先避开屏幕四周可见的 HUD 面板（左上档案卡、右上导航、顶部简报、底部操作栏/对白框）
	for _pass in 2:
		for obs in obstacles:
			var box := Rect2(sp.x - half_w, sp.y - top_ascent, w_px, h_px)
			if not box.intersects(obs):
				continue
			var obs_cx: float = obs.position.x + obs.size.x * 0.5
			var obs_cy: float = obs.position.y + obs.size.y * 0.5
			if obs_cx < vp_size.x * 0.34 and obs_cy < vp_size.y * 0.55:
				# 左上角档案卡：优先推到卡片右侧，若推不进去则落到卡片下方
				var push_right: float = obs.end.x + half_w + 6.0
				if push_right + half_w <= vp_size.x - 26.0:
					sp.x = maxf(sp.x, push_right)
				else:
					sp.y = maxf(sp.y, obs.end.y + top_ascent + 4.0)
			elif obs_cx > vp_size.x * 0.66 and obs_cy < vp_size.y * 0.55:
				# 右上角小地图与任务卡：优先推到左侧
				var push_left: float = obs.position.x - half_w - 6.0
				if push_left - half_w >= 26.0:
					sp.x = minf(sp.x, push_left)
				else:
					sp.y = maxf(sp.y, obs.end.y + top_ascent + 4.0)
			elif obs_cy < vp_size.y * 0.35:
				# 顶部居中简报卡：推到卡片下方
				sp.y = maxf(sp.y, obs.end.y + top_ascent + 4.0)
			else:
				# 底部操作栏 / 对白框：推到上方
				sp.y = minf(sp.y, obs.position.y - (h_px - top_ascent) - 4.0)
		sp.x = clampf(sp.x, half_w + 26.0, maxf(half_w + 26.0, vp_size.x - half_w - 26.0))
		sp.y = clampf(sp.y, top_ascent + 26.0, maxf(top_ascent + 26.0, vp_size.y - FLOAT_BOTTOM_PX - (h_px - top_ascent)))
	# 再错开同帧内的其他浮字，避免「列宁立像」「白区 · 安全区」「游乐穹顶」叠成一团
	var step_y: float = maxf(26.0, 24.0 * zy)
	for _i in 6:
		var box := Rect2(sp.x - half_w, sp.y - top_ascent, w_px, h_px)
		var clash := false
		for prev in placed:
			if box.intersects(prev):
				clash = true
				break
		if not clash:
			break
		if sp.y + step_y <= vp_size.y - FLOAT_BOTTOM_PX - (h_px - top_ascent):
			sp.y += step_y
		else:
			sp.y = maxf(top_ascent + 26.0, sp.y - step_y)
	placed.append(Rect2(sp.x - half_w, sp.y - top_ascent, w_px, h_px))
	return Vector2((sp.x - vp_size.x * 0.5) / zx + cam_center.x, (sp.y - vp_size.y * 0.5) / zy + cam_center.y)

func _draw_service_marks(p: Vector2) -> void:
	for m in ctl.beats.get("mechanisms",[]):
		var kind := String(m.get("kind",""))
		if (kind == "forklift" and ctl.forklift_used) or (kind == "wedge" and ctl.door_wedged):
			continue
		var prop := ctl.get_node_or_null(String(m.get("node",""))) as Node2D
		if prop == null:
			continue
		var q := prop.global_position
		var d: float = ctl.dist_m(p,q)
		if d >= 7.5:
			continue
		var close := d <= float(m.get("radius",2.4))
		# Never suggest a shortcut to a hidden interactive through another room.
		if not close and not ctl.los_clear(p,q+Vector2(0,16),1):
			continue
		var strength := 1.0 - smoothstep(3.0,7.5,d)
		if not close and d <= 5.0:
			_text(q+Vector2(0,-67 if kind=="wedge" else -55),String(m.get("label","")),Color(SovietUI.TITLE, strength*0.9),15)


## Small projected posture caption: "dark" describes lighting only, not invisibility.
## Moon, radial disc, or slush strokes provide redundancy without extra full-screen UI.
func _draw_posture(p: Vector2) -> void:
	if not ctl.player.crouching:
		return
	var light := String(ctl.exposure_label)
	var dark := light == "暗处"
	var tone := Color("bce4ee") if dark else Color("f0c582")
	var wet: bool = ctl.player.on_slush
	var light_disp := light
	if _is_en():
		light_disp = "Dark" if dark else ("Light on" if light == "手电亮" else "Lit")
	var label := light_disp + (_tr(" · 雪泥", " · Slush") if wet else "")
	var w: float = ctl.font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var a := p+Vector2(-w*0.5-14,29)
	var ink := Color(0.03,0.064,0.089,0.88)
	draw_rect(Rect2(a-Vector2(13,12),Vector2(w+36,25)),ink)
	draw_line(a+Vector2(-13,13),a+Vector2(w+23,13), Color(tone,0.67),1.3)
	draw_circle(a,5.6 if dark else 4.0,tone,true,-1,true)
	if dark:
		draw_circle(a+Vector2(2.8,-2.0),5.0,Color("0a1721"),true,-1,true)
	else:
		for i in 8:
			var v := Vector2.from_angle(i*TAU/8)
			draw_line(a+v*5.5,a+v*8,tone,1.25,true)
	draw_string(ctl.font,a+Vector2(13,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,tone)


func _interaction_badge(at: Vector2, label: String) -> void:
	var font: Font = ctl.font
	var w: float = font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
	var pos := at-Vector2(w*0.5+24,17)
	var ink := Color(0.036,0.053,0.066,0.92)
	var brass := Color("e4b764")
	draw_rect(Rect2(pos,Vector2(w+48,34)),ink)
	draw_line(pos,pos+Vector2(w+48,0),Color(brass,0.70),1.6)
	draw_rect(Rect2(pos+Vector2(5,5),Vector2(24,24)),brass)
	draw_string(font,pos+Vector2(12,23),"E",HORIZONTAL_ALIGNMENT_LEFT,-1,17,ink)
	draw_string(font,pos+Vector2(36,23),label,HORIZONTAL_ALIGNMENT_LEFT,-1,17,SovietUI.TITLE)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-6,16),at+Vector2(6,16),at+Vector2(0,22)]),brass)


func _exit_badge(at: Vector2, label: String, tint: Color) -> void:
	var font: Font = ctl.font
	var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var box := Rect2(at - Vector2(w * 0.5 + 12.0, 18.0), Vector2(w + 24.0, 26.0))
	draw_rect(box, Color(0.03, 0.05, 0.08, 0.86), true)
	draw_rect(box, Color(tint.r, tint.g, tint.b, 0.55), false, 1.2)
	draw_line(box.position, box.position + Vector2(box.size.x, 0), Color(tint, 0.88), 2.0)
	draw_string(font, at - Vector2(w * 0.5, 0.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)


func _exit_paint(at: Vector2, tint: Color) -> void:
	# Worn egress stencil, projected onto the real extraction point.
	for i in 3:
		var y := 20.0 + i * 9.0
		var a := at + Vector2(0, y)
		var hue := Color(tint, tint.a * (0.42 + i * 0.22))
		draw_polyline(PackedVector2Array([a + Vector2(-18, -6), a, a + Vector2(18, -6)]), hue, 2.8, true)
	# 四个方向的短表尺角标，增强工业档案感
	var rx := REACH * 64.0
	var ry := rx * SQ
	var tick := Color(tint, tint.a * 0.72)
	draw_line(at + Vector2(-rx - 7, 0), at + Vector2(-rx + 5, 0), tick, 2.0, true)
	draw_line(at + Vector2(rx - 5, 0), at + Vector2(rx + 7, 0), tick, 2.0, true)
	draw_line(at + Vector2(0, -ry - 6), at + Vector2(0, -ry + 4), tick, 2.0, true)
	draw_line(at + Vector2(0, ry - 4), at + Vector2(0, ry + 6), tick, 2.0, true)


func _cont_name(c: Node) -> String:
	var k := String(c.get_meta("container", "crate"))
	if k == "corpse":
		return _tr("冻僵的尸体", "Frozen corpse")
	if k == "supply" and String(c.get_meta("guaranteed", "")) != "":
		return _tr("三号闷罐车厢", "Boxcar No. 3")
	var d: Dictionary = Data.CONTAINER_NAMES.get(k, {})
	return String(d.get("en" if _is_en() else "zh", k))

func _text(pos: Vector2, s: String, c: Color, size: int) -> void:
	var w: float = ctl.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string_outline(ctl.font, pos - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5,
		Color(0, 0, 0, c.a * 0.8))
	draw_string(ctl.font, pos - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)

func _ellipse(c: Vector2, rx: float, ry: float, col: Color, w: float, fraction := 1.0) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := -PI / 2.0 + TAU * fraction * float(i) / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, w, true)


# ============================================================================
# 声纹可访问性冗余层 —— 形状无条件常开，与颜色设置无关
# ============================================================================
## 在原色椭圆之上叠加「线型 + 中心图标」。冗余层统一用骨白高对比，不沿用声纹原色：
## 否则狂暴者那条军旗红 SovietUI.BLOOD_LIT（#b8281c，亮度约 40/255）在夜色里连形状一起糊掉，冗余等于没做。
## 颜色 / 半径 / 寿命 / 监听规则全部不改，这里只画。
func _draw_ripple_redundancy(r: Dictionary, rad: float, base: Color) -> void:
	if not (r is Dictionary):
		return
	var cb := false
	var sg := get_node_or_null("/root/SaveGame")
	if sg != null:
		cb = bool(sg.get("colorblind_mode"))
	var v: Dictionary = RippleStyle.visual_for(r, cb)
	# 骨白（SovietUI.BONE 同族）：去色后仍是与夜底反差最大的一档。
	var col := Color(0.85, 0.82, 0.75, clampf(base.a * 1.8, 0.0, 1.0))
	var c: Vector2 = r["pos"]
	var w: float = float(v["width"])
	_ellipse_styled(c, rad, rad * SQ, col, w, String(v["pattern"]))
	_glyph(c, col, w, float(v["glyph_scale"]), String(v["glyph"]))
	if bool(v["show_label"]):
		_text(c + Vector2(0, -20.0), String(v["label"]), col, 15)


## 六种互异线型：solid / dashed / double / dotted / dashdot / split。
## 分段 draw_polyline，单条声纹最多 24 次绘制调用，不改帧逻辑。
func _ellipse_styled(c: Vector2, rx: float, ry: float, col: Color, w: float, pattern: String) -> void:
	var n := 96
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	match pattern:
		"solid":
			draw_polyline(pts, col, w, true)
		"double":
			draw_polyline(pts, col, w, true)
			var inner := PackedVector2Array()
			for i in range(n + 1):
				var a := TAU * float(i) / float(n)
				inner.append(c + Vector2(cos(a) * rx * 0.86, sin(a) * ry * 0.86))
			draw_polyline(inner, col, w * 0.8, true)
		"dashed":
			_segments(pts, col, w, 8, 0.62)
		"dotted":
			_segments(pts, col, w, 24, 0.28)
		"dashdot":
			_segments(pts, col, w, 12, 0.62, true)
		"split":
			# 上半（屏幕 y 更小）虚线、下半实线：不看颜色也能和 dashed / solid 分开
			var upper := PackedVector2Array()
			var lower := PackedVector2Array()
			for i in range(n + 1):
				if sin(TAU * float(i) / float(n)) < 0.0:
					upper.append(pts[i])
				else:
					lower.append(pts[i])
			draw_polyline(lower, col, w, true)
			_segments(upper, col, w, 6, 0.55)
		_:
			draw_polyline(pts, col, w, true)


## 取每段前 ratio 画一小截；alternating 时奇数段缩到 35%，做「长-短-长-短」。
func _segments(pts: PackedVector2Array, col: Color, w: float, count: int, ratio: float, alternating := false) -> void:
	var total := float(pts.size() - 1)
	var seg := total / float(count)
	for k in count:
		var r := ratio
		if alternating and k % 2 == 1:
			r = ratio * 0.35
		var a := int(round(float(k) * seg))
		var b := int(round(float(k) * seg + seg * r))
		if b <= a:
			continue
		var part := PackedVector2Array()
		for i in range(a, mini(b, pts.size())):
			part.append(pts[i])
		if part.size() >= 2:
			draw_polyline(part, col, w, true)


## 六种互异中心图标，全部是几何形状，不依赖字体 / 颜色 / 贴图。
func _glyph(c: Vector2, col: Color, w: float, s: float, glyph: String) -> void:
	var u := 5.0 * s
	match glyph:
		"dot":
			draw_circle(c, u * 0.8, col)
		"triangle":
			var t := PackedVector2Array([c + Vector2(0, -u), c + Vector2(u * 0.9, u * 0.7),
				c + Vector2(-u * 0.9, u * 0.7), c + Vector2(0, -u)])
			draw_polyline(t, col, w, true)
		"square":
			var q := PackedVector2Array([c + Vector2(-u, -u), c + Vector2(u, -u),
				c + Vector2(u, u), c + Vector2(-u, u), c + Vector2(-u, -u)])
			draw_polyline(q, col, w, true)
		"diamond":
			var d := PackedVector2Array([c + Vector2(0, -u * 1.2), c + Vector2(u, 0),
				c + Vector2(0, u * 1.2), c + Vector2(-u, 0), c + Vector2(0, -u * 1.2)])
			draw_polyline(d, col, w, true)
		"cross":
			draw_line(c + Vector2(-u, 0), c + Vector2(u, 0), col, w, true)
			draw_line(c + Vector2(0, -u), c + Vector2(0, u), col, w, true)
		"ring":
			draw_arc(c, u, 0.0, TAU, 20, col, w, true)


func _arc(c: Vector2, r: float, frac: float, col: Color, w: float) -> void:
	draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * clampf(frac, 0.0, 1.0), 40, col, w, true)


# ============================================================================
# F3 调试层 —— 只读玩法数据，不写、不改判定，关掉后画面零影响
# ============================================================================
func _draw_debug(p: Vector2) -> void:
	# 清杀兵：视锥 + suspicion + 状态 + 目标点
	for s in ctl.soldiers:
		if not is_instance_valid(s) or not bool(s.call("is_alive")):
			continue
		var sp: Vector2 = s.global_position
		_debug_cone(sp, float(s.facing), SoldierScript.VIEW_RANGE, SoldierScript.VIEW_HALF,
			SovietUI.OCHRE)
		_text(sp + Vector2(0, -152),
			"OSK %s sus=%.2f" % [String(s.state), clampf(float(s.suspicion), 0.0, 1.0)],
			SovietUI.OCHRE, 13)
		_debug_target(s, SovietUI.OCHRE)
		_debug_nav(s, Color(SovietUI.OCHRE, 0.8))
	# 狂暴者 / 半人：状态 + 目标点 + 导航路径
	for r in ctl.rabids:
		if not is_instance_valid(r) or not bool(r.call("is_alive")):
			continue
		_text(r.global_position + Vector2(0, -142),
			"狂 %s%s" % [String(r.state), " [壮硕]" if bool(r.get("brute")) else ""],
			SovietUI.BLOOD_HI, 13)
		_debug_target(r, SovietUI.BLOOD_HI)
		_debug_nav(r, Color(SovietUI.BLOOD_HI, 0.8))
	for h in ctl.halfs:
		if not is_instance_valid(h) or not bool(h.call("is_alive")):
			continue
		_text(h.global_position + Vector2(0, -136), "半 %s" % String(h.state),
			SovietUI.SIGNAL, 13)
		_debug_target(h, SovietUI.SIGNAL)
		_debug_nav(h, Color(SovietUI.SIGNAL, 0.8))
	# 伙伴：跟随目标 + 导航路径
	var mate = ctl.get("follower")
	if mate != null and is_instance_valid(mate):
		_text(mate.global_position + Vector2(0, -130),
			"伴 %s" % String(mate.get("mate_id")), SovietUI.FROST, 13)
		_debug_target(mate, SovietUI.FROST)
		_debug_nav(mate, Color(SovietUI.FROST, 0.8))
	# 玩家 / 事件噪声半径：复用 ripples 的 max，画完整的「声明半径」外圈
	for r in ctl.ripples:
		var rad: float = float(r["max"]) * DEBUG_PPM
		var c: Color = r["col"]
		c.a = 0.22
		_ellipse(r["pos"], rad, rad * SQ, c, 1.0)
	# 图例（跟着玩家走，永远在视野里；全部半透明，不遮挡玩法读数）
	var lx := p.x - 470.0
	var ly := p.y - 250.0
	var lc := Color(SovietUI.BONE, 0.8)
	_text(Vector2(lx, ly), "F3 调试层 · 视锥=suspicion/状态 · X=目标点 · 连线=导航路径 · 圈=噪声半径", lc, 14)
	_text(Vector2(lx, ly + 20.0), "黄=清杀兵  红=狂暴者  橙=半人  蓝=伙伴  G=寻路终点  (再按 F3 关闭)", lc, 14)


## 地面压缩过的扇形（y 乘 SQ），和 can_see_player / 视锥口径一致。
func _debug_cone(origin: Vector2, facing: float, range_m: float, half: float, col: Color) -> void:
	var rx := range_m * DEBUG_PPM
	var ry := rx * SQ
	var pts := PackedVector2Array()
	pts.append(origin)
	for i in 25:
		var a := facing - half + 2.0 * half * float(i) / 24.0
		pts.append(origin + Vector2(cos(a) * rx, sin(a) * ry))
	pts.append(origin)
	var fill_col := Color(col.r, col.g, col.b, 0.06)
	draw_colored_polygon(pts, fill_col)
	draw_polyline(pts, Color(col.r, col.g, col.b, 0.45), 1.3, true)


## 目标点：小方框 + 从实体连过去的细线；goal 在 INF 时不画。
func _debug_target(node: Node2D, col: Color) -> void:
	var tv: Variant = node.get("target")
	if not (tv is Vector2):
		return
	var tp: Vector2 = tv
	if tp == Vector2.INF or tp == Vector2.ZERO:
		return
	draw_line(node.global_position, tp, Color(col.r, col.g, col.b, 0.35), 1.0, true)
	draw_rect(Rect2(tp - Vector2(5, 5), Vector2(10, 10)), Color(col.r, col.g, col.b, 0.8), false, 1.5)


## NavGrid.Agent 的 path / goal：有路径就连线，有终点就画 G。
func _debug_nav(node: Node2D, col: Color) -> void:
	var agent: Object = node.get("_nav")
	if agent == null:
		return
	var pv: Variant = agent.get("path")
	if pv is PackedVector2Array and (pv as PackedVector2Array).size() > 0:
		var pts := PackedVector2Array([node.global_position])
		pts.append_array(pv as PackedVector2Array)
		draw_polyline(pts, col, 1.5, true)
	var gv: Variant = agent.get("goal")
	if gv is Vector2 and (gv as Vector2) != Vector2.INF:
		var gp: Vector2 = gv
		draw_rect(Rect2(gp - Vector2(4, 4), Vector2(8, 8)), col, false, 1.5)
		_text(gp + Vector2(0, -14), "G", col, 11)
