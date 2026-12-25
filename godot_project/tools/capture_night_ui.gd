extends SceneTree
## capture_night_ui.gd — 夜潜界面读数截图（开场档案卡 / 世界浮字 / 声纹 / 交互提示 / 结局中央读数）。
##
## 非 headless 运行（需要真实渲染）：
##   Godot_v4.7.2-stable_win64_console.exe --path godot_project -s tools/capture_night_ui.gd -- <out_dir>
##
## 所有读数都走 NightExplore 的真实代码路径（raise_alarm / on_soldier_opened_fire / damage_player /
## emit_noise / _finish_search / _update_warmth / _end），不手工指定颜色 —— 改配色前后各跑一次，
## 拍到的就是同一批读数在同一机位上的样子。
## 夜潜画面有光照、粒子与实体在动，不能逐像素比对；这里只保证「同一批读数、同一机位、同一流程」。
## 输出：<out_dir>/night_ui_<name>.png

var out_dir := "user://"
var s: Node


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join("night_ui_" + shot_name + ".png")
	img.save_png(path)
	print("[capture] ", path, " ", img.get_size())


## 截图时让清杀兵 / 狂暴者停在原地（与 screenshot_night.gd 同口径）。
func _freeze_ai() -> void:
	for so in s.soldiers:
		so.ctl = null
	for r in s.rabids:
		r.ctl = null


func _place_player(px: Vector2) -> void:
	var p = s.player
	p.global_position = px
	p.set_physics_process(false)
	s.cam.zoom = Vector2.ONE
	s.cam.global_position = p.global_position
	s.cam.reset_smoothing()


func _calm() -> void:
	s.shake = 0.0
	s.punch = 0.0
	s.hurt = 0.0


## 找一个还没搜过、没隐藏的容器（优先必出物资的，能同时拍到「拿到了 X」那一行）。
func _pick_container() -> Node2D:
	var fallback: Node2D = null
	for c in s.containers:
		if bool(c.get_meta("searched", false)):
			continue
		if bool(c.get_meta("hidden", false)) and not bool(c.get_meta("revealed", false)):
			continue
		if String(c.get_meta("guaranteed", "")) != "":
			return c
		if fallback == null:
			fallback = c
	return fallback


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	s = (load("res://scenes/night_explore.tscn") as PackedScene).instantiate()
	root.add_child(s)
	await _frames(6)
	_freeze_ai()
	_place_player(Vector2(20.5 * 64.0, 11.0 * 39.68))
	s.player.facing = -0.4
	await _frames(20)

	# 1) 开场档案卡（开局 7.5 秒内自己淡掉，这里在淡出前拍）
	await _shot("brief")

	# 2) 交互提示：半人「按 E」+ 容器菱形 / 「长按 E 搜刮」
	s.brief_t = 0.0
	var c := _pick_container()
	if c != null:
		_place_player(s.interact_point(c) + Vector2(0, 46))
	if not s.halfs.is_empty():
		var h = s.halfs[0]
		h.global_position = s.player.global_position + Vector2(-92, -8)
	await _frames(10)
	_calm()
	await _shot("prompts")

	# 3) 世界浮字：危险（红）/ 警戒（黄铜）/ 冷读数（霜蓝）三系各来一句
	s.floats.clear()
	var pp: Vector2 = s.player.global_position
	s.raise_alarm(pp + Vector2(-250, 60), null)      # 探照灯锁定！
	s.on_soldier_opened_fire(null)                  # 清杀队锁定了你！+ 右下角短对白
	s.damage_player(6.0, null)                      # -6 被咬了！
	s.warmth = 30.0
	s._update_warmth(0.0)                           # 你在失温
	if c != null:
		s._finish_search(c)                         # + 物资 / 拿到了 X
	await _frames(26)
	_calm()
	await _frames(2)
	await _shot("floats")

	# 4) 六类声纹（各画各的线型 + 图标，颜色由 emit_noise 决定）
	s.floats.clear()
	pp = s.player.global_position
	var kinds := ["step", "can", "search", "rabid", "gun", "half"]
	var offs := [Vector2(-330, -150), Vector2(-150, -210), Vector2(150, -210),
		Vector2(330, -150), Vector2(-230, 90), Vector2(230, 90)]
	for i in kinds.size():
		s.emit_noise(pp + offs[i], 5.0, kinds[i], true)
	await _frames(7)
	_calm()
	await _shot("ripples")

	# 5) 结局中央读数：倒下（红）/ 撤离成功（冷）
	s._end("downed")
	await _frames(30)
	_calm()
	await _frames(2)
	await _shot("downed")
	s._end("extracted")
	await _frames(20)
	_calm()
	await _frames(2)
	await _shot("extracted")
	quit(0)
