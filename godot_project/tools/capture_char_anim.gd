extends SceneTree
## 角色程序化动画层（CharAnim.gd）实机验收：呼吸 / 前倾 / 攻击前摇后摇 / 受击 / 倒地落地。
## 导出 godot_project/screenshots/charanim_*.png —— 每张是一条动作序列的横向拼图
## （局部裁切 × 3 最近邻放大），顺便把精灵的 position/scale/rotation/self_modulate 打印出来。
##
## 跑：Godot --path godot_project -s tools/capture_char_anim.gd --fixed-fps 60
## （--fixed-fps 60 让每个 process_frame 恰好推进 1/60 秒，序列的节拍才是确定的）

const FOCUS := Vector2(2000, 1000)
const ZOOM := 3
const CELL := Vector2i(120, 150)

func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _crop(focus: Node2D, size: Vector2i) -> Image:
	var img := root.get_texture().get_image()
	var world: Vector2 = focus.global_position + Vector2(0, -44)
	var sp: Vector2 = root.get_canvas_transform() * world
	var x := int(clampf(sp.x - size.x * 0.5, 0.0, float(img.get_width() - size.x)))
	var y := int(clampf(sp.y - size.y * 0.5, 0.0, float(img.get_height() - size.y)))
	var crop := img.get_region(Rect2i(x, y, size.x, size.y))
	crop.resize(size.x * ZOOM, size.y * ZOOM, Image.INTERPOLATE_NEAREST)
	return crop


## 连续抓 n 帧（每帧之间隔 step 个 process_frame），拼成一条横向序列图。
func _strip(tag: String, focus: Node2D, n: int, step: int, size: Vector2i = CELL) -> void:
	var crops: Array = []
	for i in n:
		await RenderingServer.frame_post_draw
		crops.append(_crop(focus, size))
		await _frames(step)
	var w := size.x * ZOOM
	var h := size.y * ZOOM
	var out := Image.create_empty(w * n + 4 * (n - 1), h, false, crops[0].get_format())
	out.fill(Color(0.05, 0.05, 0.07, 1.0))
	for i in n:
		out.blit_rect(crops[i], Rect2i(0, 0, w, h), Vector2i(i * (w + 4), 0))
	var path := "res://screenshots/charanim_%s.png" % tag
	out.save_png(path)
	print("[charanim] ", path, " ", out.get_width(), "x", out.get_height())


func _dump(tag: String, nodes: Array) -> void:
	var line := "[state] %-12s" % tag
	for n in nodes:
		var s: Sprite2D = n.sprite
		line += " | %s f=%d p=(%.1f,%.1f) s=(%.3f,%.3f) r=%.3f c=(%.2f,%.2f,%.2f)" % [
			n.name, s.frame, s.position.x, s.position.y, s.scale.x, s.scale.y, s.rotation,
			s.self_modulate.r, s.self_modulate.g, s.self_modulate.b]
	print(line)


func _run() -> void:
	await process_frame
	var scene: Node = load("res://scenes/night_explore.tscn").instantiate()
	root.add_child(scene)
	await _frames(70)
	var p = scene.player
	var s = scene.soldiers[0]
	var r = scene.rabids[0]
	var h = scene.halfs[0]
	var all := [p, s, r, h]

	# 摆成一排，全部停住（state 不是 play：敌人不跑 AI、玩家不吃输入，但 _process 照常推进动画层）
	scene.state = "hold"
	p.global_position = FOCUS
	p.facing = PI / 2.0
	p.snap_visual()
	s.global_position = FOCUS + Vector2(-96, 0)
	s.facing = PI / 2.0
	r.global_position = FOCUS + Vector2(96, 0)
	r.facing = PI / 2.0
	h.global_position = FOCUS + Vector2(192, 0)
	h.facing = PI / 2.0
	await _frames(4)

	# ---- 1) 待机呼吸：一个周期（2.6 s）里抓 8 帧 ----
	print("[1] idle breath")
	var breath: Array = []
	for i in 8:
		await RenderingServer.frame_post_draw
		breath.append(_crop(p, Vector2i(420, 150)))
		_dump("breath_%d" % i, all)
		await _frames(20)
	var bw := 420 * ZOOM
	var bh := 150 * ZOOM
	var bout := Image.create_empty(bw, bh * 2 + 4, false, breath[0].get_format())
	bout.fill(Color(0.05, 0.05, 0.07, 1.0))
	for i in 8:
		bout.blit_rect(breath[i], Rect2i(0, 0, bw, bh), Vector2i(0, (i / 4) * (bh + 4)))
	bout.save_png("res://screenshots/charanim_breath.png")
	print("[charanim] res://screenshots/charanim_breath.png ", bout.get_width(), "x", bout.get_height())

	# ---- 2) 行走前倾 / 停步回正（敌人挪远，免得被手电扫到）----
	print("[2] walk lean")
	s.global_position = FOCUS + Vector2(-900, -700)
	r.global_position = FOCUS + Vector2(900, -700)
	h.global_position = FOCUS + Vector2(900, -900)
	scene.state = "play"
	p.global_position = FOCUS
	p.snap_visual()
	await _frames(2)
	Input.action_press("move_right")
	await _frames(24)
	_dump("lean_right", [p])
	await _strip("lean_walk", p, 4, 3)
	Input.action_release("move_right")
	await _frames(14)
	_dump("lean_back", [p])
	await _strip("lean_stop", p, 4, 3)

	# ---- 3) 蹲走：两帧翻转踩在落脚上 + 纵向起伏 ----
	print("[3] crouch walk")
	Input.action_press("crouch")
	Input.action_press("move_right")
	await _frames(20)
	await _strip("crouch_walk", p, 6, 6)
	_dump("crouch", [p])
	Input.action_release("move_right")
	Input.action_release("crouch")
	await _frames(20)

	# ---- 4) 攻击前摇 / 出手 / 后摇（撬棍空挥）----
	print("[4] attack")
	p.global_position = FOCUS
	p.snap_visual()
	await _frames(6)
	scene.melee_swing()
	await _frames(1)
	_dump("atk_windup", [p])
	await _strip("attack", p, 6, 4)
	_dump("atk_end", [p])
	await _frames(30)

	# ---- 5) 玩家受击：闪白 + 击退 + 硬直 ----
	print("[5] player hurt")
	scene.damage_player(9.0, null)
	await _frames(1)
	_dump("hurt_flash", [p])
	await _strip("hurt", p, 6, 3)
	await _frames(30)

	# ---- 6) 敌人受击 / 倒地落地过渡 ----
	print("[6] enemy hurt + fall")
	s.global_position = FOCUS + Vector2(-110, 0)
	r.global_position = FOCUS + Vector2(110, 0)
	h.global_position = FOCUS + Vector2(220, 0)
	s.ctl = null
	r.ctl = null
	h.ctl = null
	await _frames(6)
	scene._damage_enemy(s, 20.0, "player", true)
	await _frames(1)
	_dump("osk_hurt", [s])
	await _strip("enemy_hurt", s, 5, 3)
	await _frames(40)
	s.ctl = scene
	r.ctl = scene
	h.ctl = scene
	scene._damage_enemy(s, 999.0, "player", true)
	scene._damage_enemy(r, 999.0, "player", true)
	scene._damage_enemy(h, 999.0, "player", true)
	await _frames(1)
	_dump("fall_start", [s, r, h])
	await _strip("fall", s, 6, 4, Vector2i(140, 150))
	_dump("fall_end", [s, r, h])

	# ---- 7) 玩家倒地 ----
	print("[7] player downed")
	scene.hp = 1.0
	scene.damage_player(5.0, null)
	await _frames(2)
	_dump("downed", [p])
	await _strip("downed", p, 6, 4)
	print("[charanim] done")
	quit()
