extends Node
## Northbound — original score for Iron Winter. One persistent voice, separate from
## positional emitters. It only reads scene state and never writes buses or saves.

const ROOT := "res://art/70_audio/winter_score/"
const CUES := ["northbound", "room_602", "black_wires", "crossing", "return"]
const SILENT := -80.0

var voice := AudioStreamPlayer.new()
var cue := ""
var goal_db := SILENT
var _cache := {}
var _pressure_hold := 0.0
var _quiet_hold := 0.0
var _previous_scene := 0
var _warning := 0
var _chill := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	voice.name = "Score"
	voice.volume_db = SILENT
	voice.max_polyphony = 1
	add_child(voice)


func _clip(key: String) -> AudioStreamOggVorbis:
	if not _cache.has(key):
		var path := ROOT + key + ".ogg"
		var clip: AudioStreamOggVorbis
		if ResourceLoader.exists(path):
			clip = load(path) as AudioStreamOggVorbis
		elif FileAccess.file_exists(path):
			# Standalone source checkouts can be run before an editor import.
			clip = AudioStreamOggVorbis.load_from_file(path)
		if clip != null:
			clip.loop = true
			clip.loop_offset = 0.0
		else:
			push_warning("Winter score unavailable: " + key)
		_cache[key] = clip
	return _cache[key] as AudioStreamOggVorbis


func _stop() -> void:
	if not cue.is_empty() or voice.playing:
		voice.stop()
	voice.volume_db = SILENT
	cue = ""
	goal_db = SILENT


func _mix(key: String, db: float, delta: float) -> void:
	if key.is_empty():
		_stop()
		return
	goal_db = db
	if key != cue:
		# Fade through silence: a rapid menu/room/raid change never stacks cues.
		if voice.playing and voice.volume_db > -56.0:
			voice.volume_db = move_toward(voice.volume_db, SILENT, delta * 93.0)
			return
		voice.stop()
		cue = key
		voice.stream = _clip(key)
		if voice.stream == null:
			return
		voice.volume_db = minf(-42.0, db - 23.0)
		voice.play()
	var speed := 88.0 if db < voice.volume_db else 23.0
	voice.volume_db = move_toward(voice.volume_db, db, delta * speed)


func _campaign(scene: Node, delta: float) -> void:
	var sim = scene.get("sim")
	var hud = scene.get("hud")
	if sim == null or hud == null or not hud.sound_on:
		_stop()
		return
	var key := "northbound"
	var db := -7.0
	match String(sim.phase):
		"base":
			key = "room_602"
			db = -11.0
		"map":
			db = -9.5
		"raid":
			key = "black_wires"
			db = -18.0
		"report":
			key = "return" if sim.last_report.get("reason", "") in ["extracted", "dawn"] else "room_602"
			db = -10.0
		"ending":
			key = "return"
			db = -7.0
	if hud.cutscene_active() or sim.story_open:
		db -= 7.0
	elif sim.help_open or sim.logbook_open or sim.abort_confirm:
		db -= 4.0
	_mix(key, db, delta)


func _night(scene: Node, delta: float) -> void:
	if scene.get("muted"):
		_stop()
		return
	var state := String(scene.get("state"))
	var sfx = scene.get("sfx")
	var tension: float = sfx.tension if sfx != null else 0.0
	var warning := int(bool(scene.get("dawn_cued"))) + int(bool(scene.get("dawn_final_cued")))
	var chill := int(scene.get("chill_step"))
	# Use the same tension that already drives the heartbeat. Hold long enough
	# for a musical phrase, rather than retriggering at every AI state change.
	if state == "play" and tension >= 0.55:
		_pressure_hold = 8.5
	else:
		_pressure_hold = maxf(0.0, _pressure_hold - delta)
	if warning > _warning or chill > _chill or float(scene.get("hurt")) > 0.0 or float(scene.get("shake")) > 0.23:
		_quiet_hold = 1.8
	_warning = warning
	_chill = chill
	_quiet_hold = maxf(0.0, _quiet_hold - delta)
	var key := "crossing" if _pressure_hold > 0.0 else "black_wires"
	var db := -18.5 if _pressure_hold > 0.0 else -17.0
	if state in ["extracted", "dawn"]:
		key = "return"
		db = -14.0
	elif state in ["downed", "frozen", "abort"]:
		key = "room_602"
		db = -16.0
	elif state != "play":
		db -= 7.0
	if _quiet_hold > 0.0 or float(scene.get("extract_prog")) > 0.0:
		db -= 6.0
	_mix(key, db, delta)


func _process(delta: float) -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	if not is_instance_valid(scene):
		_stop()
		return
	if _previous_scene != scene.get_instance_id():
		_previous_scene = scene.get_instance_id()
		_pressure_hold = 0.0
		_quiet_hold = 0.0
		_warning = 0
		_chill = 0
	voice.stream_paused = tree.paused
	if tree.paused:
		return
	var file := scene.scene_file_path
	if file == "res://scenes/campaign.tscn":
		_campaign(scene, delta)
	elif file.begins_with("res://scenes/night_") and scene.has_method("tension_level"):
		_night(scene, delta)
	else:
		_stop()
