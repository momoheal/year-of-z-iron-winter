extends Node2D
## Slot a practical lamp and worn sill under the existing prop. The world Y sort
## keeps the actor's legs in front of the threshold; no physics or light nodes.
var controller: Node
var kind := ""
var span := 45.0
var glow := GradientTexture2D.new()

func configure(scene: Node, prop: Node2D, mechanism: String) -> void:
	controller = scene
	kind = mechanism
	name = "ServiceSill"
	span = 26.0 if kind == "switch" else 55.0
	if kind == "wedge":
		var face := prop.get_node_or_null("Sprite") as Sprite2D
		if face != null:
			span = clampf(face.get_rect().size.x*0.36,40,87)
	glow.width = 80
	glow.height = 80
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5,0.5)
	glow.fill_to = Vector2(0.5,1.0)
	glow.gradient = Gradient.new()
	glow.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.25), Color(1,1,1,0)])
	glow.gradient.offsets = PackedFloat32Array([0.0,0.36,1.0])
	var paint := CanvasItemMaterial.new()
	paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = paint
	prop.add_child(self)


func _process(_delta: float) -> void:
	var spent: bool = (kind == "forklift" and controller.forklift_used) or (kind == "wedge" and controller.door_wedged)
	var d: float = controller.dist_m(controller.player.global_position, global_position)
	visible = not spent and d < 7.5
	if visible:
		self_modulate.a = 1.0 - smoothstep(3.0,7.5,d)


func _draw() -> void:
	_sill(Vector2.ZERO,span,0.92,kind=="wedge")


## A worn metal sill, a practical amber service light and a latch.
## This is a decorative overlay, not a new actor, collider or light source.
func _sill(q: Vector2, width: float, strength: float, door: bool) -> void:
	var ink := Color(0.035,0.048,0.057,0.78*strength)
	var brass := Color(0.92,0.72,0.36,0.85*strength)
	var snow := Color(0.68,0.83,0.89,0.65*strength)
	var edge := q + Vector2(0,4)
	# Scratches, wet brass and a few surviving strokes of diagonal floor paint.
	draw_rect(Rect2(edge-Vector2(width+4,0),Vector2(2*width+8,8)),ink)
	draw_line(edge-Vector2(width,0),edge+Vector2(width,0),snow,1.3)
	var n := int((width-4)/12.0)
	for i in range(-n,n):
		var foot := edge+Vector2(12*i,7)
		if i%4!=0:
			draw_line(foot,foot+Vector2(6,-5),brass,3.8,true)
		draw_line(foot+Vector2(3,3),foot+Vector2(3+(i%4),5+abs(i%3)),Color(snow,0.19*strength),1.3)
	for hand: int in [-1,1]:
		var jamb := edge+Vector2(width*hand,-3)
		draw_line(jamb,jamb-Vector2(0,20),ink,7)
		draw_line(jamb,jamb-Vector2(0,20),snow,1.6)
		draw_line(jamb-Vector2(0,20),jamb-Vector2(hand*9,20),brass,3.2)
	var light := q + Vector2(width-5,-45 if door else -24)
	draw_texture_rect(glow,Rect2(light-Vector2(50,52),Vector2(100,112)),false, Color(1.0,0.60,0.18,0.52*strength))
	draw_rect(Rect2(light-Vector2(7,10),Vector2(14,22)),ink)
	draw_rect(Rect2(light-Vector2(5,8),Vector2(10,18)),brass,false,1.2)
	draw_circle(light,3.7,Color(1.0,0.88,0.57,strength))
	draw_line(light-Vector2(9,10),light+Vector2(9,-10),snow,1.8)
	draw_line(light-Vector2(2,-7),light+Vector2(2,7),brass,1.0)
	draw_texture_rect(glow,Rect2(edge-Vector2(width,-5),Vector2(2*width,41)),false,Color(1.0,0.66,0.26,0.18*strength))


