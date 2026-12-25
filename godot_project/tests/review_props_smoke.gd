extends "res://tests/smoke_kit.gd"

const SCENES := ["sanitarium", "canteen", "boiler", "archive"]
const FILES := ["field_medical_box.png", "kettle_bowl_tray.png", "gate_keyring.png", "tied_dossiers.png"]
const POSITIONS := [Vector2(1264.0, 843.2), Vector2(1744.0, 1160.64), Vector2(272.0, 466.24), Vector2(1904.0, 1081.28)]

func _init() -> void:
	_check.call_deferred()

func _check() -> void:
	for i in SCENES.size():
		var scene := load("res://scenes/night_" + SCENES[i] + ".tscn") as PackedScene
		var host := scene.instantiate()
		root.add_child(host)
		host.process_mode = Node.PROCESS_MODE_DISABLED
		var prop := host.get_node("World/Props").find_child("Monument_marx_*", false, false) as StaticBody2D
		_assert(prop != null, SCENES[i] + " spawns Marx once")
		if prop != null:
			var body := prop.get_node("Shape") as CollisionShape2D
			var sprite := prop.get_node("Sprite") as Sprite2D
			var detail := prop.get_node_or_null("ReviewDetail") as Sprite2D
			_assert(prop.position.distance_to(POSITIONS[i]) < 0.02, SCENES[i] + " preserves world anchor")
			_assert(prop.collision_layer == 1 and prop.collision_mask == 0, SCENES[i] + " preserves collision flags")
			_assert(body.shape.size.distance_to(Vector2(102.4, 31.744)) < 0.02 and is_equal_approx(body.position.y,-15.872), SCENES[i] + " preserves collision footprint")
			_assert(sprite.texture.get_size() * sprite.scale == Vector2(187.0, 300.0) * 0.59, SCENES[i] + " shrinks art only")
			_assert(detail != null and detail.get_child_count() == 0 and detail.texture.resource_path.ends_with(FILES[i]), SCENES[i] + " new decorative item without collisions")
			_assert(prop.get_child_count() == 3, SCENES[i] + " no other world nodes added")
		host.queue_free()
		await process_frame
	print("RESULT: %d passed, %d failed" % [passes, failures.size()])
	quit(1 if not failures.is_empty() else 0)
