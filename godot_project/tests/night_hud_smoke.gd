extends "res://tests/smoke_kit.gd"
## Regression for E-hold arbitration, action feedback and terminal-state HUD gating.

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var s: Node = (load("res://scenes/night_explore.tscn") as PackedScene).instantiate()
	root.add_child(s)
	s.set_process(false)
	var crate: Node2D = s.containers[0]
	crate.set_meta("searched", false)
	crate.set_meta("locked", false)
	crate.set_meta("hidden", false)
	crate.global_position += s.exit_px - s.interact_point(crate)
	s.player.global_position = s.exit_px
	s._refresh_hud()
	_assert(s.nearest_container() == crate, "fixture overlaps a searchable crate with extraction")
	_assert(s._lbl_hint.text.contains("\u64a4\u79bb"), "exit marker advertises extraction over the crate")
	_assert(not s._action_progress.visible, "no progress bar before a hold")

	Input.action_press("interact")
	s._update_interact(0.4)
	s._refresh_hud()
	_assert(s.extract_prog > 0.0 and s.search_prog == 0.0, "holding E at the marker does not search the overlapping crate")
	_assert(s._action_progress.visible and is_equal_approx(s._action_progress.value, s.extract_prog),
		"progress meter reflects the actual hold")
	Input.action_release("interact")
	s._update_interact(0.0)
	s._refresh_hud()
	_assert(s.extract_prog == 0.0 and not s._action_progress.visible and not s.player.frozen,
		"release clears progress and restores movement")

	Input.action_press("interact")
	s._update_interact(2.0)
	Input.action_release("interact")
	_assert(s.state == "extracted" and not bool(crate.get_meta("searched")), "extraction completes without consuming the crate")
	s.in_campaign = true
	s._refresh_hud()
	_assert(s._btn_end_return.visible and not s._action_panel.visible, "result shows the campaign return button only")
	s.state = "cutscene"
	s._refresh_hud()
	_assert(not s._btn_end_return.visible and not s._action_panel.visible, "cinematic hides return and action chrome")
	s.state = "downed"
	s._refresh_hud()
	_assert(s._btn_end_return.visible, "failure still shows the return button")
	s.queue_free()
	await process_frame
	print("RESULT: %d passed, %d failed" % [passes, failures.size()])
	quit(0 if failures.is_empty() else 1)

