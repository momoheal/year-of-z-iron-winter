extends "res://tests/smoke_kit.gd"
## --headless --path godot_project -s res://tests/winter_score_smoke.gd
## Real campaign and night roots. No simulation frames or player autosaves.

var score

func _init() -> void:
	_run.call_deferred()


func _settle() -> void:
	for i in 70:
		score._process(1.0 / 30.0)


func _check(key: String, label: String) -> void:
	_settle()
	_assert(score.cue == key and score.voice.playing, label, str(score.cue))


func _run() -> void:
	score = root.get_node("WinterScore")
	score.set_process(false)
	var master := AudioServer.get_bus_volume_db(0)
	for key in score.CUES:
		var music: AudioStreamOggVorbis = score._clip(key)
		_assert(music != null and music.loop and music.loop_offset == 0.0 and music.get_length() > 40.0, "Loop: " + key)
		if music == null:
			continue
		# Decode across the boundary, not just header or duration checks.
		var playback := music.instantiate_playback()
		playback.start(music.get_length()-0.09)
		var data := playback.mix_audio(1.0, int(AudioServer.get_mix_rate() * 0.24))
		var amplitude := 0.0
		for sample in data:
			amplitude = maxf(amplitude, sample.length())
		_assert(playback.get_loop_count() >= 1 and amplitude > 0.0001 and amplitude < 1.4, "Decoded wrap: " + key, str(amplitude))
		playback.stop()
	var campaign = load("res://scenes/campaign.tscn").instantiate()
	root.add_child(campaign)
	current_scene = campaign
	campaign.set_process(false)
	campaign.hud.set_sound_on(true)
	_check("northbound", "title")
	campaign.sim.phase = "base"
	_check("room_602", "base")
	var base_db: float = score.voice.volume_db
	campaign.hud.cutscene = CanvasLayer.new()
	campaign.hud.add_child(campaign.hud.cutscene)
	_settle()
	_assert(score.voice.volume_db < base_db - 5.0, "scene dialogue ducks without restarting")
	campaign.hud.cutscene.free()
	campaign.hud.cutscene = null
	campaign.sim.phase = "map"
	_check("northbound", "map")
	campaign.sim.phase = "raid"
	_check("black_wires", "greybox fallback")
	campaign.hud.set_sound_on(false)
	_settle()
	_assert(not score.voice.playing, "campaign sound toggle")
	campaign.hud.set_sound_on(true)
	campaign.sim.phase = "report"
	campaign.sim.last_report = {"reason":"downed"}
	_check("room_602", "lost")
	campaign.sim.last_report = {"reason":"extracted"}
	_check("return", "homecoming")
	campaign.sim.phase = "ending"
	_check("return", "ending")
	current_scene = null
	campaign.free()
	_settle()
	_assert(not score.voice.playing, "no orphan playback")
	var night = load("res://scenes/night_explore.tscn").instantiate()
	root.add_child(night)
	current_scene = night
	night.set_process(false)
	night.state = "play"
	_check("black_wires", "freight yard")
	var night_db: float = score.voice.volume_db
	_assert(night_db < base_db - 4, "positional SFX headroom")
	night.state = "cutscene"
	_settle()
	_assert(score.voice.volume_db < night_db - 5.0, "night CG ducks")
	night.state = "play"
	night.sfx.set_tension(0.8)
	_check("crossing","pursuit")
	night.sfx.set_tension(0.0)
	_check("crossing","pressure held")
	night.hurt = 0.2
	_settle()
	_assert(score.voice.volume_db < -22, "critical sound duck")
	night.hurt = 0
	for i in 4:
		_settle()
	_check("black_wires","back to stealth")
	night.muted = true
	_settle()
	_assert(not score.voice.playing, "night mute")
	night.muted = false
	night.state = "extracted"
	_check("return","extraction")
	paused = true
	score._process(0.01)
	_assert(score.voice.stream_paused, "pause")
	paused = false
	_settle()
	_assert(not score.voice.stream_paused and score.get_child_count() == 1, "resume with a single player")
	_assert(is_equal_approx(master, AudioServer.get_bus_volume_db(0)), "master untouched")
	current_scene = null
	night.free()
	score._stop()
	print("RESULT: ", passes, " passed, ", failures.size(), " failed")
	quit(0 if failures.is_empty() else 1)
