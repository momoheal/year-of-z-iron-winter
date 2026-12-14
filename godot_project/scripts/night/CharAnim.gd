extends RefCounted
## CharAnim.gd — grounded per-limb stride + additive breathing, impact and landing.
## NightStride skins the original atlas in-place. No replacement of the portrait or rig.
## 引擎契约不变：精灵表 864×336、12×3、锚点 (36,108)、hframes/vframes、场景 offset (0,-52)。
## 场景里 Sprite 的 offset 正好把脚底放在节点原点上，所以这里的缩放和旋转都绕脚底发生，
## 角色不会被从地面拔起来，也不需要动 pivot。
##
## 颜色归属：self_modulate 归本层独占（角色脚本改用 set_tint()）；modulate 留给外部
## （NightExplore 的命中闪白、NightSoldier 的尸体淡出），两边互不覆盖。
## 位置归属：本层每帧写 sprite.position，调用方要把「插值 / 传送后的静止坐标」通过 base_pos 给进来。

const Stride := preload("res://scripts/night/NightStride.gd")
const BREATH_PERIOD := 2.9
const BREATH_SCALE := 0.011
const LEAN_MAX := 0.014
const LEAN_SPEED := 11.0
var stride: Stride

const ATTACK_TIME := 0.42         # 一整个挥击：前摇 + 出手 + 后摇
const ATTACK_WINDUP := 0.06       # 前摇：后坐 + 压低
const ATTACK_STRIKE := 0.16       # 出手：前冲 + 拉长
const ATTACK_PULL_PX := 3.0
const ATTACK_LUNGE_PX := 7.0

const RECOIL_TIME := 0.18         # 枪械后坐
const RECOIL_PX := 4.5

const HURT_TIME := 0.30           # 受击：击退位移 + 抖动衰减
const HURT_FLASH_TIME := 0.10     # 闪白时长
const HURT_KNOCK_PX := 9.0
const HURT_HOLD := 0.16           # 硬直：调用方在此期间冻结自己的行走时钟

const FALL_TIME := 0.46           # 倒地落地过渡
const FALL_LIFT_PX := 12.0
const FALL_TILT := 0.42

var sprite: Sprite2D = null
var base_pos := Vector2.ZERO      # 精灵的静止本地坐标（调用方每帧给）
var base_scale := Vector2.ONE
var tint := Color.WHITE

var moving := false
var lean_sign := 0.0              # +1 向右倾 / -1 向左倾（屏幕 x）
var lean_y := 0.0                 # +1 朝镜头 / -1 背镜头（纵向移动时改用轻微的纵向形变）
var breath_gain := 1.0
var tremble := 0.0                # 横向发抖幅度（px）
var pose_squash := 0.0            # 姿态压扁（负 = 压低，正 = 拉长），给蓄力 / 前扑用
var flash_gain := 1.0             # 受击闪白强度（敌人已有外部闪白，调低避免叠爆）
var offset := Vector2.ZERO        # 本帧算出的额外位移（给跟随的手持物用）

var _breath := 0.0
var _breath_amp := 1.0
var _lean := 0.0
var _tremble_t := 0.0
var _squash := 0.0

var _atk_t := -1.0
var _atk_dir := Vector2.RIGHT
var _atk_gain := 1.0
var _recoil_t := -1.0
var _recoil_dir := Vector2.RIGHT
var _recoil_gain := 1.0
var _hurt_t := -1.0
var _knock := Vector2.ZERO
var _hold := 0.0
var _fall_t := -1.0
var _fall_dir := 0.0
var _fallen := false



func _init(p_sprite: Sprite2D, phase := 0.0, rim := 0.35) -> void:
	sprite = p_sprite
	stride = Stride.new(sprite, rim)
	if sprite != null:
		base_pos = sprite.position
		base_scale = sprite.scale
	# 每个角色错开呼吸相位，站在一起时不会整齐划一地一起起伏
	_breath = phase * BREATH_PERIOD


## 角色脚本的颜色不再直接写 sprite.self_modulate —— 交给本层合成（底色 × 受击闪白）。
func set_tint(c: Color) -> void:
	tint = c


## 硬直中：调用方别推进自己的行走动画时钟（顿帧手感，不动 Engine.time_scale）。
func is_holding() -> bool:
	return _hold > 0.0


## Retain the actual sprite's footing when facing and travel disagree.
func locomotion(delta: float, velocity: Vector2, facing: float, traveling: bool, crouched := false, cycle_m := 2.0) -> int:
	var col: int = stride.step(delta, velocity, facing, traveling, crouched, is_holding(), cycle_m)
	sprite.flip_h = stride.mirror
	moving = traveling
	lean_sign = stride.lean.x
	lean_y = stride.lean.y
	return col


## 挥击：前摇（后坐压低）→ 出手（前冲拉长）→ 后摇（回正）。dir 是屏幕方向。
func attack(dir: Vector2, strength := 1.0) -> void:
	_atk_t = 0.0
	_atk_dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	_atk_gain = strength
	_hold = maxf(_hold, ATTACK_WINDUP)


## 枪械后坐：朝反方向顶一下再弹回。
func recoil(dir: Vector2, strength := 1.0) -> void:
	_recoil_t = 0.0
	_recoil_dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	_recoil_gain = strength


## 受击：闪白 + 击退位移 + 短硬直。dir 是被打飞的方向（屏幕方向）。
func hurt(dir: Vector2, strength := 1.0) -> void:
	_hurt_t = 0.0
	_knock = (dir.normalized() if dir.length_squared() > 0.0001 else Vector2.LEFT) * HURT_KNOCK_PX * strength
	_hold = maxf(_hold, HURT_HOLD)


## 倒地：从「已经换成倒地帧」的那一刻起做落地过渡（抬起 → 砸下 → 压扁 → 回弹），
## 免得角色一瞬间变成一张贴在地上的贴片。dir_sign = 朝哪边倒。
func fall(dir_sign := 0.0) -> void:
	_fall_t = 0.0
	_fall_dir = clampf(dir_sign, -1.0, 1.0)
	_atk_t = -1.0
	_recoil_t = -1.0
	_hurt_t = -1.0
	stride.settle()
	_hold = 0.0


func update(delta: float) -> void:
	if sprite == null or not is_instance_valid(sprite):
		return
	_hold = maxf(0.0, _hold - delta)
	_breath += delta
	_tremble_t += delta
	_squash = lerpf(_squash, pose_squash, clampf(delta * 12.0, 0.0, 1.0))

	var off := Vector2.ZERO
	var sx := 1.0
	var sy := 1.0
	var rot := 0.0
	var flash := Color.WHITE
	var alive := not _fallen and _fall_t < 0.0

	# 1) 待机呼吸：1~2 px 的纵向起伏 + 极轻微的纵向缩放，脚底钉在原地
	if alive:
		_breath_amp = lerpf(_breath_amp, breath_gain, clampf(delta * 6.0, 0.0, 1.0))
		var b := sin(_breath * TAU / BREATH_PERIOD) * _breath_amp
		sy *= 1.0 + b * BREATH_SCALE
		if tremble > 0.0:
			off.x += sin(_tremble_t * 37.0) * tremble

	# 2) 姿态形变（蓄力压低 / 前扑拉长）
	if absf(_squash) > 0.0005:
		sy *= 1.0 + _squash
		sx *= 1.0 - _squash * 0.5

	# 3) 移动前倾：朝移动方向倒一点，停步回正
	var target := lean_sign * LEAN_MAX if (moving and alive) else 0.0
	_lean = lerpf(_lean, target, clampf(delta * LEAN_SPEED, 0.0, 1.0))
	rot += _lean
	if alive:
		sy *= 1.0 + lean_y * 0.006

	# 5) 攻击前摇 / 出手 / 后摇
	if _atk_t >= 0.0:
		_atk_t += delta
		var t := _atk_t
		if t >= ATTACK_TIME:
			_atk_t = -1.0
		else:
			var along := 0.0
			var sq := 0.0
			if t < ATTACK_WINDUP:
				var k := t / ATTACK_WINDUP
				along = -ATTACK_PULL_PX * k
				sq = -0.05 * k
			elif t < ATTACK_STRIKE:
				var k := (t - ATTACK_WINDUP) / (ATTACK_STRIKE - ATTACK_WINDUP)
				along = lerpf(-ATTACK_PULL_PX, ATTACK_LUNGE_PX, 1.0 - (1.0 - k) * (1.0 - k))
				sq = lerpf(-0.05, 0.05, k)
			else:
				var k := (t - ATTACK_STRIKE) / (ATTACK_TIME - ATTACK_STRIKE)
				along = ATTACK_LUNGE_PX * (1.0 - k) * (1.0 - k)
				sq = 0.05 * (1.0 - k)
			along *= _atk_gain
			sq *= _atk_gain
			off += _atk_dir * along
			sy *= 1.0 + sq
			sx *= 1.0 - sq * 0.5
			rot += _atk_dir.x * 0.09 * (along / ATTACK_LUNGE_PX)

	# 6) 枪械后坐
	if _recoil_t >= 0.0:
		_recoil_t += delta
		var k := 1.0 - _recoil_t / RECOIL_TIME
		if k <= 0.0:
			_recoil_t = -1.0
		else:
			var g := k * k * _recoil_gain
			off -= _recoil_dir * RECOIL_PX * g
			sy *= 1.0 + 0.03 * g
			rot -= _recoil_dir.x * 0.05 * g

	# 7) 受击：闪白 + 击退 + 抖动
	if _hurt_t >= 0.0:
		_hurt_t += delta
		var t := _hurt_t
		if t >= HURT_TIME:
			_hurt_t = -1.0
		else:
			var k := 1.0 - t / HURT_TIME
			off += _knock * k * k
			sy *= 1.0 - 0.06 * k
			sx *= 1.0 + 0.04 * k
			rot += sin(t * 46.0) * 0.035 * k
			var f := clampf(1.0 - t / HURT_FLASH_TIME, 0.0, 1.0) * flash_gain
			flash = Color(1.0 + 1.3 * f, 1.0 + 1.05 * f, 1.0 + 0.75 * f, 1.0)

	# 8) 倒地落地过渡
	if _fall_t >= 0.0:
		_fall_t += delta
		var k := clampf(_fall_t / FALL_TIME, 0.0, 1.0)
		if k >= 1.0:
			_fall_t = -1.0
			_fallen = true
		else:
			# 前 35%：身子还悬着、歪着往下掉；之后砸到地上压扁一下再回弹
			var drop := clampf(k / 0.35, 0.0, 1.0)
			off.y -= FALL_LIFT_PX * (1.0 - drop * drop)
			off.x += _fall_dir * 6.0 * (1.0 - k)
			rot += _fall_dir * FALL_TILT * (1.0 - ease(k, 0.4))
			var land := sin(clampf((k - 0.35) / 0.65, 0.0, 1.0) * PI)
			sy *= 1.0 - 0.13 * land
			sx *= 1.0 + 0.11 * land

	offset = off
	sprite.position = base_pos + off
	sprite.scale = Vector2(base_scale.x * sx, base_scale.y * sy)
	sprite.rotation = rot
	sprite.self_modulate = Color(tint.r * flash.r, tint.g * flash.g, tint.b * flash.b, tint.a)
