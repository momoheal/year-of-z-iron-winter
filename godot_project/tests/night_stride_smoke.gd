extends "res://tests/smoke_kit.gd"
## Actor and stealth regression: visual clock, original movement, transitions and door cues.
const Gait := preload("res://scripts/night/NightStride.gd")
const Follower := preload("res://scripts/night/NightFollower.gd")
const DT := 1.0/60.0

func _init():
	_run.call_deferred()

func _run():
	var s: Node = (load("res://scenes/night_coldstore.tscn") as PackedScene).instantiate()
	root.add_child(s)
	s.process_mode=Node.PROCESS_MODE_DISABLED
	var p = s.player
	p.crouching=true
	p.moving=true
	var cols := {}
	var shape := p.get_node("Shape") as CollisionShape2D
	var pos: Vector2 = p.global_position
	for i in 82:
		p.facing=0
		p.velocity=Vector2.RIGHT*1.15*64
		p._animate(DT,1.15)
		p.anim.update(DT)
		cols[p.sprite.frame%12]=true
	_assert(cols.size()==8 and p.anim.stride.bend==1.0,"Crouch cycles eight real source drawings, not two duplicated front poses")
	_assert(p.global_position==pos and shape.position==Vector2(0,-2) and p.collision_mask==7,"Visual skin never moves the gameplay body or collider")
	for view: Array in [[0.0,1,false],[PI,1,true],[-PI/2,2,false],[PI/2,0,false]]:
		p.facing=float(view[0])
		p._animate(DT,1.15)
		_assert(int(p.sprite.frame/12)==int(view[1]) and p.sprite.flip_h==bool(view[2]),"Crouched direction %.2f"%p.facing)
	var steer := Gait.new(null)
	steer.face(0)
	for i in 60: steer.face(deg_to_rad(48.0 if i%2 else 52.0))
	_assert(steer.row==1,"Small glances around the 50 degree boundary retain the coat view")
	steer.face(deg_to_rad(60.0))
	_assert(steer.row==0,"A committed turn changes the coat view")
	var rates := []
	for speed in [1.15,2.6,4.4]:
		var x := Gait.new(null)
		var d := Gait.new(null)
		var wx: Vector2=Vector2.RIGHT*64*speed
		var wd: Vector2=Vector2(1.0,0.62)*64*speed/sqrt(2.0)
		for i in 20:
			x.step(DT,wx,0.0,true)
			d.step(DT,wd,PI/4.0,true)
		_assert(is_equal_approx(x.cycle,d.cycle),"Projected diagonal equals horizontal cadence at %.2f m/s"%speed)
		rates.append(x.cycle)
	_assert(rates[0]<rates[1] and rates[1]<rates[2],"Sneak, walk and sprint cadences rise in order")
	var old: float = p.anim.stride.cycle
	p.anim.hurt(Vector2.RIGHT)
	p._animate(DT,1.15)
	_assert(is_equal_approx(old,p.anim.stride.cycle),"Hit-stop preserves the planted phase")
	p.moving=false
	p.crouching=false
	p.velocity=Vector2.ZERO
	for i in 30:
		p._animate(DT,0.0)
		p.anim.update(DT)
	_assert(p.anim.stride.weight<0.01 and p.anim.stride.bend==0.0 and p.sprite.frame%12==0,"Idle recovers posture, phase and weight")
	for name in ["anna","gulya","ivan","pavel","yelena","zakhar","ash"]:
		var f := Follower.new()
		f.mate_id=name
		f.player_target=p
		s.get_node("World").add_child(f)
		f._moving=true
		f.velocity=Vector2.RIGHT*178.0
		f._update_facing(Vector2.RIGHT)
		for i in 17: f._update_walk_anim(DT)
		var phase: float=f._stride.cycle
		var prev: int=f._frame
		f._update_facing(Vector2.UP)
		_assert(phase>0 and f._stride.cycle==phase and f._frame==prev and f._facing=="N",name+" keeps foot phase on a turn")
		_assert((f._sprite.material!=null) == (name!="ash"),name+" selects its own body rig")
		f.queue_free()
	p.crouching=true
	p.flashlight_on=false
	p.global_position=s.get_node("World/Props/ColdVaultDoor").global_position+Vector2(-80,42)
	s._refresh_hud()
	_assert(s.exposure_label=="暗处" and not s.nearest_mechanism().is_empty(),"Door at night: correct dark state and in range")
	p.global_position=s.warm_lights[0][0]
	s._refresh_hud()
	_assert(s.exposure_label=="灯下","Ambient illumination is not marked dark")
	p.flashlight_on=true
	s._refresh_hud()
	_assert(s.exposure_label=="手电亮","Player light takes priority")
	s.queue_free()
	await process_frame
	print("RESULT: %d passed, %d failed" % [passes,failures.size()])
	quit(1 if failures.size()>0 else 0)
