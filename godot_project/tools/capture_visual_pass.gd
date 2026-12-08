extends SceneTree
## capture_visual_pass.gd — 战役界面视觉验收截图（标题 中/英、城区地图、出发简报、602 室）。
## 非 headless 运行（需要真实渲染）；不写存档（测试模式自动用 *_test 存档路径，这里也不触发存档点）。
##   Godot_v4.7.2-stable_win64_console.exe --path godot_project -s tools/capture_visual_pass.gd -- --tag=after
## 输出：res://screenshots/visual_<tag>_<name>.png；--tag=final 时额外覆盖 departure_card.png / capture_campaign.png。

const Data := preload("res://scripts/CampaignData.gd")

var tag := "now"
var still := false            # --still：清掉飘雪，前后两次截图可逐像素比对


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a == "--still":
			still = true
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String, also: String = "") -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "res://screenshots/visual_%s_%s.png" % [tag, name]
	img.save_png(path)
	print("[capture] ", path, " ", img.get_size())
	if also != "" and tag == "final":
		img.save_png("res://screenshots/" + also)
		print("[capture] res://screenshots/", also)


func _freeze(n: Node) -> void:
	for ch in n.get_children():
		var sc = ch.get_script()
		var path: String = sc.resource_path if sc != null else ""
		if path.ends_with("CampaignBackdrop.gd") or path.ends_with("SovietChrome.gd"):
			ch.process_mode = Node.PROCESS_MODE_DISABLED
			if ch.get("_t") != null:
				ch.set("_t", 0.0)              # 灯光闪烁 / 雾带漂移的时钟钉在 0
				ch.call("_process", 0.0)       # 按 _t = 0 重画一次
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
	if still:
		# 冻结所有随时间变化的装饰：飘雪、楼体窗光 / 路灯、屏幕边框「老管子」呼吸
		c.snow.clear()
		_freeze(c)
		await _frames(2)
	var sim = c.sim
	var hud = c.hud
	# 1) 标题（中文 / 英文）
	await _shot("title_zh", "capture_campaign.png")
	sim.lang = "en"
	hud._sig = ""
	await _frames(10)
	await _shot("title_en")
	sim.lang = "zh"
	# 2) 602 室（关掉新手引导）
	sim.seen = {"base": true, "map": true, "night": true}
	sim.flags["first_act_pending"] = false
	sim.phase = "base"
	if hud.has_method("_close_tutorial"):
		hud._close_tutorial()
	hud._sig = ""
	await _frames(15)
	await _shot("base")
	# 3) 城区地图：解锁一半地点，让「已解锁 / 未解锁」两种标签都出现
	sim.flags["lana_car3"] = true
	sim.flags["story_yard"] = true
	sim.phase = "map"
	sim.selected_loc = "coldstore"
	hud._sig = ""
	await _frames(15)
	await _shot("map")
	# 4) 出发简报：停在切场景之前
	sim.phase = "base"
	sim.mates["ash"] = true
	sim.select_mate("ash")
	sim.nodes["coldstore"]["left"] = 1.0
	var ok: bool = sim.depart(Data.loc("coldstore"))
	sim.pending_scene = ""
	sim.story_open = false
	hud._sig = ""
	await _frames(15)
	print("[capture] depart ", ok, " phase ", sim.phase)
	await _shot("departure", "departure_card.png")
	if rb != null:
		rb.clear()
	quit()
