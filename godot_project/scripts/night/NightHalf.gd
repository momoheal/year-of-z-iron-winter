extends CharacterBody2D
## NightHalf.gd — 回退半人（CHR_04）：高烧正在退的感染者。还有瞳孔、不咬人，只会发抖和呻吟。
##
## 三态辨识的第三态（狂暴者 / 半人 / 求救者）：
##   * 清杀队分不清他和狂暴者 —— 光锥里一出现就开枪（NightSoldier._engage_rabids），记一次「误杀」。
##   * 他被罐头 / 搜刮的声音吸引，慢慢挪过去；听见枪声就抱头逃开。
##     所以「借刀杀人」引狂暴者进光锥时，也可能顺带把他引过去 —— 这是代价。
##   * 狂暴者把他当同类，不理他。
## 玩家靠近按 E 打开抉择（NightExplore.open_choice）：喂药退烧 / 绕开 / 撬棍灭口。

const PPM := 64.0
const SQ := 0.62
const DRIFT_SPEED := 0.7
const FLEE_SPEED := 1.6
const CharAnim := preload("res://scripts/night/CharAnim.gd")

@export var tag := "0388"           # 调度单上的编号（他的名字还没人知道）

const NavGridScript := preload("res://scripts/night/NavGrid.gd")
var _nav = NavGridScript.Agent.new()   # 自己的路径缓存（共享网格在 ctl.nav）

var ctl
var state := "huddle"               # huddle | drift | flinch | saved | dead
var resolved := ""                  # "" | saved | left | mercy | osk —— 玩家抉择 / 结局
var hp := 60.0
var facing := PI / 2.0
var target := Vector2.ZERO
var killed_by := ""

var _timer := 0.0
var _moan := 0.0
var _rng := RandomNumberGenerator.new()
var anim = null                 # 程序化动画层（CharAnim.gd）
var _prev_pos := Vector2.ZERO
var _cur_pos := Vector2.ZERO
var _sprite_base := Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite

func _ready() -> void:
	_rng.randomize()
	_moan = 1.5 + _rng.randf() * 3.0
	_sprite_base = sprite.position
	anim = CharAnim.new(sprite, _rng.randf())
	anim.flash_gain = 0.45        # NightExplore 已经给过一层命中闪白
	snap_visual()


func snap_visual() -> void:
	_prev_pos = global_position
	_cur_pos = global_position


func visual_position() -> Vector2:
	if global_position != _cur_pos:
		return global_position
	return _prev_pos.lerp(_cur_pos, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


func _process(delta: float) -> void:
	if anim != null:
		anim.base_pos = _sprite_base + (visual_position() - global_position)
		anim.update(delta)

func _physics_process(delta: float) -> void:
	_prev_pos = global_position
	if state == "dead":
		_cur_pos = global_position
		return
	if ctl == null or ctl.state != "play":
		velocity = Vector2.ZERO
		_cur_pos = global_position
		_animate(delta, false)
		return
	match state:
		"drift":
			_timer -= delta
			if _move_to(target, DRIFT_SPEED, 24.0) or _timer <= 0.0:
				state = "huddle"
		"flinch":
			_timer -= delta
			var away := _px2m(global_position - target).normalized()
			if away == Vector2.ZERO:
				away = Vector2(0, -1)
			_move_to(global_position + _m2px(away * 2.0), FLEE_SPEED)
			if _timer <= 0.0:
				state = "huddle"
		_:
			velocity = Vector2.ZERO
	# 呻吟：淡琥珀声纹（只是给玩家的提示，谁也不惊动）
	if state != "saved":
		_moan -= delta
		if _moan <= 0.0:
			_moan = 3.5 + _rng.randf() * 2.5
			ctl.emit_noise(global_position, 2.2, "half")
	_cur_pos = global_position
	_animate(delta, velocity.length() > 4.0)
	if ctl != null and ctl.has_method("ai_step"):
		ctl.ai_step(self, delta)

func hear(pos: Vector2, kind: String) -> void:
	if state in ["dead", "saved"]:
		return
	if kind == "gun":
		state = "flinch"
		target = pos
		_timer = 2.2
	elif kind in ["can", "search"] and state != "flinch":
		state = "drift"
		target = pos
		_timer = 12.0

func flee_from(pos: Vector2) -> void:
	if state in ["dead", "saved"]:
		return
	state = "flinch"
	target = pos
	_timer = 2.2

## 喂过药：缩回蒸汽管下的雪窝里睡着，清杀队的光锥扫过也认不出他。
func save() -> void:
	state = "saved"
	resolved = "saved"
	velocity = Vector2.ZERO
	collision_layer = 0
	if anim != null:
		anim.set_tint(Color(1.0, 0.94, 0.86))
	else:
		sprite.self_modulate = Color(1.0, 0.94, 0.86)

## 清杀队会不会朝他开枪
func is_target() -> bool:
	return state != "dead" and state != "saved"

func hit(dmg: float, by: String) -> void:
	if state == "dead":
		return
	hp -= dmg
	if hp <= 0.0:
		die(by)
	else:
		state = "flinch"
		_timer = 1.5
		if anim != null:
			anim.hurt(-Vector2(cos(facing), sin(facing) * SQ))

func die(by: String) -> void:
	if state == "dead":
		return
	state = "dead"
	killed_by = by
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	sprite.frame = sprite.frame - sprite.frame % 12 + 11   # 11 = 倒地尸体
	if anim != null:
		anim.set_tint(Color(0.75, 0.75, 0.78))
		anim.moving = false
		anim.tremble = 0.0
		anim.fall(-signf(cos(facing)))
	else:
		sprite.self_modulate = Color(0.75, 0.75, 0.78)
	ctl.on_half_killed(self, by)

func is_alive() -> bool:
	return state != "dead"

func _move_to(p: Vector2, spd_m: float, arrive_px: float = 6.0) -> bool:
	var d := p - global_position
	if d.length() <= arrive_px:
		velocity = Vector2.ZERO
		return true
	# 绕障：有共享网格就朝下一个路点走，直线可达时路点就是目标本身
	var wp: Vector2 = _nav.next(ctl.get("nav") if ctl != null else null, global_position, p,
		get_physics_process_delta_time())
	var dm := _px2m(wp - global_position).normalized()
	velocity = Vector2(dm.x * PPM, dm.y * PPM * SQ) * spd_m
	move_and_slide()
	var turn_k := clampf(1.0 - exp(-9.0 * get_physics_process_delta_time()), 0.0, 1.0)
	facing = lerp_angle(facing, atan2(dm.y, dm.x), turn_k)
	return false

static func _px2m(v: Vector2) -> Vector2:
	return Vector2(v.x / PPM, v.y / (PPM * SQ))

static func _m2px(v: Vector2) -> Vector2:
	return Vector2(v.x * PPM, v.y * PPM * SQ)

func _animate(delta: float, moving: bool) -> void:
	if anim == null:
		return
	var col: int = anim.locomotion(delta, velocity, facing, moving, false, 1.42)
	var row: int = anim.stride.row
	if not moving:
		col = 10 if state == "flinch" else 9
		if state == "saved":
			row = 0
	sprite.frame = row * 12 + col
	# 高烧发抖：没睡着的时候一直在抖；吃了药睡着以后只剩呼吸
	anim.tremble = 0.6 if state in ["huddle", "drift"] else 0.0
	anim.breath_gain = 0.55 if state == "saved" else 1.0
	# 蜷缩时把身子压得更低一些
	anim.pose_squash = -0.03 if (not moving and state != "saved") else 0.0
