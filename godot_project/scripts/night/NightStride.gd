extends RefCounted
## One non-gameplay clock per actor. In metres the ground is square; screen Y
## is projected by 0.62. Clock, body facing and movement direction are independent.
const SKIN := preload("res://shaders/night_stride.gdshader")
const SQ := 0.62
const CELL := Vector2(72,112)
const TURN_MARGIN := 0.105 # 6 degrees each side of the old row boundary
var material: ShaderMaterial
var cycle := 0.0
var weight := 0.0
var bend := 0.0
var row := -1
var mirror := false
var lean := Vector2.ZERO
var look := 0.0
var effort := 0.0
var _backward := false
var _rest := 0.0

func _init(sprite: Sprite2D, highlight := 0.4) -> void:
	if sprite == null or sprite.texture == null:
		return
	if sprite.texture.get_size() != CELL * Vector2(sprite.hframes, sprite.vframes):
		return
	material = ShaderMaterial.new()
	material.shader = SKIN
	material.set_shader_parameter("rim", highlight)
	sprite.material = material
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func face(angle: float) -> void:
	# Hysteresis applies to art only; gameplay keeps the exact original angle.
	var a := wrapf(angle, -PI, PI)
	var edge := deg_to_rad(50.0)
	if row != -1:
		edge += TURN_MARGIN if row == 1 else -TURN_MARGIN
	mirror = cos(a) < 0.0 and absf(a) >= PI - edge
	row = 1 if (absf(a) <= edge or mirror) else (0 if a > 0.0 else 2)


func step(delta: float, screen_v: Vector2, angle: float, moving: bool,
		low := false, frozen := false, period_m := 2.0) -> int:
	face(angle)
	var ground := Vector2(screen_v.x, screen_v.y / SQ) / 64.0
	var speed := ground.length() if moving else 0.0
	var active := speed > 0.06
	var dir := ground.normalized() if active else Vector2.ZERO
	var k := 1.0 - exp(-delta * 14.0)
	var new_look := cos(angle) if row != 1 else sin(angle) * 0.35
	look = lerpf(look, new_look, k)
	lean = lean.lerp(dir, k)
	weight = lerpf(weight, 1.0 if active else 0.0, k)
	effort = lerpf(effort, clampf((speed - 1.6) / 2.8, 0.0, 1.0), k)
	bend = move_toward(bend, 1.0 if low else 0.0, delta * 5.8)
	if active:
		_rest = 0.0
		var along := dir.dot(Vector2.from_angle(angle))
		if absf(along) > 0.16:
			_backward = along < 0.0
		if not frozen:
			var hz := minf(2.25, speed / period_m)
			cycle = fposmod(cycle + (-1.0 if _backward else 1.0) * delta * hz, 1.0)
	else:
		_rest += delta
		# Land a half-finished step rather than resuming it after a long stop.
		if not frozen and _rest > 0.16:
			cycle = 0.0
	if material != null:
		var theta := cycle * TAU
		var lateral := lean.x * (-1.0 if mirror else 1.0)
		material.set_shader_parameter("gait", Vector4(sin(theta), cos(theta), weight, smoothstep(0.0, 1.0, bend)))
		material.set_shader_parameter("bearing", Vector4(1.0 if row == 1 else 0.0, look, lateral, effort))
	if not active:
		return 0
	# Spend less time on the near-identical bookend frames, more on passing poses.
	var art_phase := cycle + sin(cycle * TAU) * 0.036
	return 1 + clampi(floori(art_phase * 8.0), 0, 7)


func settle() -> void:
	weight = 0.0
	bend = 0.0
	if material != null:
		material.set_shader_parameter("gait", Vector4.ZERO)
		material.set_shader_parameter("bearing", Vector4.ZERO)
