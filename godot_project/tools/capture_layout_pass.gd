extends SceneTree
## capture_layout_pass.gd — 布局自适应验收截图（剧情面板 / 结算页 / 城区地图 / 弹窗遮罩）。
##
## 补 capture_visual_pass.gd 没覆盖的四块：剧情面板宽度、结算页左留白与事件滚动区、
## 城区地图右侧面板死区、弹窗遮罩深浅；并可指定非 16:9 窗口尺寸证明自适应生效。
## 非 headless 运行（需要真实渲染）；不改存档（测试模式走 *_test 存档路径）。
##
##   Godot_v4.7.2-stable_win64_console.exe --path godot_project \
##       -s tools/capture_layout_pass.gd -- --tag=before --size=1920x1080 --still
##
## 输出：res://screenshots/layout_<tag>_<W>x<H>_<name>.png

const Data := preload("res://scripts/CampaignData.gd")

var tag := "now"
var still := false
var win := Vector2i(1920, 1080)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--size="):
			var parts := a.substr(7).split("x")
			if parts.size() == 2:
				win = Vector2i(int(parts[0]), int(parts[1]))
		elif a == "--still":
			still = true
	root.size = win
	DisplayServer.window_set_size(win)
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "res://screenshots/layout_%s_%dx%d_%s.png" % [tag, win.x, win.y, name]
	img.save_png(path)
	print("[layout] ", path, " ", img.get_size())


## 与 capture_visual_pass.gd 相同的冻结：飘雪、楼体灯光 / 雾带 / 屏幕边框呼吸全部钉死，
## 前后两次截图才能逐像素比对。
func _freeze(n: Node) -> void:
	for ch in n.get_children():
		var sc = ch.get_script()
		var path: String = sc.resource_path if sc != null else ""
		if path.ends_with("CampaignBackdrop.gd") or path.ends_with("SovietChrome.gd"):
			ch.process_mode = Node.PROCESS_MODE_DISABLED
			if ch.get("_t") != null:
				ch.set("_t", 0.0)
				ch.call("_process", 0.0)
			if ch is CanvasItem:
				(ch as CanvasItem).modulate.a = 1.0
		_freeze(ch)


func _run() -> void:
	var rb := root.get_node_or_null("RaidBridge")
	if rb != null:
		rb.clear()
	var c: Node = (load("res://scenes/campaign.tscn") as PackedScene).instantiate()
	root.add_child(c)
	await _frames(40)
	print("[layout] window=", root.size, " visible_rect=", root.get_visible_rect().size,
		" scale_mode=", root.content_scale_mode, " aspect=", root.content_scale_aspect)
	if still:
		c.snow.clear()
		_freeze(c)
		await _frames(2)
	var sim = c.sim
	var hud = c.hud
	sim.seen = {"base": true, "map": true, "night": true}
	sim.flags["first_act_pending"] = false
	hud._close_tutorial()

	# ---- 1) 602 室（回归基准） ----
	sim.phase = "base"
	hud._sig = ""
	await _frames(15)
	await _shot("base")

	# ---- 2) 城区地图：右侧面板死区 ----
	sim.flags["lana_car3"] = true
	sim.flags["story_yard"] = true
	sim.phase = "map"
	sim.selected_loc = "coldstore"
	hud._sig = ""
	await _frames(15)
	await _shot("map")

	# ---- 3) 剧情面板（带场景图 / 不带场景图两条遮罩路径） ----
	sim.phase = "base"
	for sid in ["coldstore", "warning"]:
		sim.story_id = sid
		sim.story_open = true
		hud._story_beat = ""
		hud._story_line = 0
		hud._sig = ""
		await _frames(15)
		await _shot("story_" + sid)
	sim.story_open = false
	hud._sig = ""
	await _frames(4)

	# ---- 4) 弹窗遮罩：帮助 / 日志 ----
	sim.help_open = true
	hud._sig = ""
	await _frames(15)
	await _shot("modal_help")
	sim.help_open = false
	sim.logbook_open = true
	hud._sig = ""
	await _frames(15)
	await _shot("modal_logbook")
	sim.logbook_open = false
	hud._sig = ""
	await _frames(4)

	# ---- 5) 结算页：跑一局灰盒夜潜，走真实结算入口 ----
	sim.phase = "base"
	sim.mates["ash"] = true
	sim.select_mate("ash")
	sim.nodes["coldstore"]["left"] = 1.0
	sim.force_greybox = true
	var ok: bool = sim.depart(Data.loc("coldstore"))
	sim.pending_scene = ""
	sim.story_open = false
	var raid = sim.greybox_raid()
	if raid != null:
		raid.looted = 3
		raid.killed = 2
	sim.finish_raid("extracted")
	sim.pending_scene = ""
	sim.story_open = false
	hud._sig = ""
	await _frames(20)
	print("[layout] depart=", ok, " phase=", sim.phase, " report=", sim.last_report.get("reason", ""))
	await _shot("report")
	if rb != null:
		rb.clear()
	quit()
