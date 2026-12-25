extends "res://tests/smoke_kit.gd"
## Continuity: replay actual departures, settlement, JSON save/load and branches.
const Data := preload("res://scripts/CampaignData.gd")
const Sim := preload("res://scripts/CampaignSim.gd")
const Saves := preload("res://autoload/SaveGame.gd")
const Cuts := preload("res://scripts/data/CutsceneData.gd")

func _init():
	_run.call_deferred()

func _late():
	var s := Sim.new()
	for key in ["archive_lead","story_yard","lana_car3","story_market","broadcast_signal","endgame_known","station_route","eagle_escape","manor_tip"]:
		s.flags[key] = true
	s.flags["first_act_pending"] = false
	s.story_done["market"] = true
	s.dial_machine_bags = 8
	s.load = {}
	return s

func _save_cycle(s):
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Saves.to_dict(s)))
	var copy := Sim.new()
	Saves.apply(copy,saved)
	return copy

func _settle(s, reason: String) -> void:
	s.finish_raid(reason)
	root.get_node("RaidBridge").clear()
	s.advance_day()

func _run():
	print("== Continuity audit (local save roundtrips) ==")
	for id: String in ["station_buran_yard","eagle_beak_cliff","broadcast_tower_302","manor","market"]:
		var s = _late()
		var key: String = {"station_buran_yard":"station_route", "eagle_beak_cliff":"eagle_escape", "broadcast_tower_302":"broadcast_complete", "manor":"truth","market":"manor_tip"}[id]
		if id == "broadcast_tower_302":
			s.flags["truth"] = true
		s.flags.erase(key)
		var place := Data.loc(id)
		for failure: String in ["downed","abort"]:
			var sent: bool = s.depart(place)
			_assert(sent, id + " starts before " + failure)
			if not sent: break
			if s.story_open:
				s.resolve_story(0)
			_settle(s,failure)
		var copy = _save_cycle(s)
		print("  ",id," visits=",copy.node_state(id)["visits"]," left=",copy.node_state(id)["left"]," retry=",copy.can_depart(place))
		_assert(copy.can_depart(place),id + " retry after 2 losses and save/load")
		_assert(not bool(copy.flags.get(key,false)), id + " failure never awards the missing objective")
		if copy.can_depart(place):
			copy.depart(place)
			copy.raid.story_objective_reached = true
			if id == "eagle_beak_cliff": copy.raid.crag_rescue_scope = "all"
			if id == "manor":
				copy.raid.pack.assign(["photo"])
				copy.raid.manor_photo_slot=0
			if id == "market": copy.raid.market_signal_found = true
			_settle(copy,"extracted")
			if id == "market" and copy.story_open: copy.resolve_story(0)
			_assert(bool(copy.flags.get(key,false)), id + " retry can settle successfully")
			_assert(not copy.can_depart(place), id + " no unlimited visits after success")
	var b = _late()
	b.flags.erase("manor_tip")
	_assert(b.objective()["zh"].contains("4.17") and b.objective()["en"].contains("4.17"), "Bilingual main objective refers to the actual broadcast landmark")
	for lang: String in ["zh","en"]:
		b.lang = lang
		_assert(b.lock_reason(Data.loc("manor")).contains("4.17"), "Manor lock hints use the right frequency in "+lang)
	for choice in [1,2]:
		var s = _late()
		s.conscience=40.0
		var name := "trade" if choice==1 else "release"
		for n in range(2):
			if not s.depart(Data.loc("manor")): break
			if n==0: s.resolve_story(choice)
			s.raid.story_objective_reached=true
			s.raid.manor_trade_slot=-2
			s.raid.manor_release_reached=true
			_settle(s,"extracted")
			s = _save_cycle(s)
			print(name," #",n+1," tally=",s.tally," conscience=",s.conscience," ",s.objective()["zh"])
			_assert(not bool(s.flags.get("truth",false)), name+" never fabricates evidence")
			_assert(s.objective()["zh"].contains("结束追查") and s.objective()["en"].contains("End the search"),name+" points at the existing ending action")
			_assert(s.tally==1 if choice==1 else is_equal_approx(s.conscience,45.0),name+" cannot award the decision twice")
	var ordinary = _late()
	ordinary.node_state("boiler")["left"]=0.05
	_assert(not ordinary.can_depart(Data.loc("boiler")),"Ordinary depleted sites remain unavailable")
	var early = _late()
	early.mother_alive=false
	early.flags.erase("market_refuge_found")
	early.node_state("market")["left"]=0.05
	_assert(early.can_depart(Data.loc("market")),"A lost mother can still lead to the refuge after early market visits")
	var endings := {}
	for alive in [true,false]:
		for truth in [true,false]:
			for betrayal in [true,false]:
				for tally in [0,4,5]:
					var s = _late()
					s.mother_alive=alive
					s.flags["truth"]=truth
					s.flags["betrayed"]=betrayal
					s.tally=tally
					var key: String = s.ending_key()
					var expected := "ENDING_A_RETURN_HOME" if alive else "ENDING_C_NUMBNESS"
					if truth:
						expected = "ENDING_B_FLAWED_LIBERATION" if tally>=5 else ("TRUE_ALPHA_HELLO_LANA" if alive and not betrayal else "TRUE_BETA_OUTLAND_FIRE")
					_assert(key==expected,"ending truth=%s alive=%s betrayal=%s marks=%d" % [truth,alive,betrayal,tally])
					var slides := Cuts.ending_slides(key,alive,s.ending_scene_context())
					_assert(not slides.is_empty() and ResourceLoader.exists(slides[0]["img"]), key+" has a reachable CG")
					endings[key]=true
	_assert(endings.size()==5,"all five actual ending keys")
	await _real_sites()
	print("RESULT: %d passed, %d failed" % [passes,failures.size()])
	quit(1 if failures.size()>0 else 0)

func _real_sites():
	for case: Array in [["market", "", "manor_tip",0], ["station_buran_yard","DispatchLocker","station_route",0],
			["eagle_beak_cliff","BrakeVan","eagle_escape",0],["broadcast_tower_302","RadioDesk","broadcast_complete",1],
			["manor","IncineratorFeed","truth",0],["manor","BatchPallet","manor_sold_semyon",1],["manor","GateBox","manor_workers_freed",2]]:
		var s = _late()
		var id := String(case[0])
		var expected := String(case[2])
		s.node_state(id)["left"]=0.05
		s.node_state(id)["visits"]=2
		s.seen["night"]=true
		s.flags.erase(expected)
		if id == "broadcast_tower_302":
			s.flags["truth"]=true
		if not s.depart(Data.loc(id)):
			_assert(false,id+" refused the story retry")
			continue
		if s.story_open: s.resolve_story(int(case[3]))
		var scene: Node = (load(s.pending_scene) as PackedScene).instantiate()
		root.add_child(scene)
		scene.process_mode=Node.PROCESS_MODE_DISABLED
		var available := []
		for c in scene.containers:
			if not bool(c.get_meta("searched",false)): available.append(String(c.name))
		_assert(scene.mission_retry and available==([] if id=="market" else [String(case[1])]), id+" retry restores only the right interaction",str(available))
		if id=="market":
			var landmark: Vector2 = scene._m_px([34.0,15.0])
			scene._refresh_hud()
			_assert(scene.mission_marker==landmark and "4.17" in scene._lbl_target.text,"Live market HUD and map point to the workshop")
			scene.player.global_position=scene._m_px([40.84,23.538])
			scene._update_landmarks()
			_assert(not s.raid.market_signal_found,"6.66 seller does not trigger Yelena's story")
			scene.player.global_position=landmark
			scene._update_landmarks()
			scene._refresh_hud()
			_assert(s.raid.market_signal_found and scene.mission_marker==null,"4.17 workshop triggers the return objective")
		else:
			var target: Node2D = scene.get_node("World/Props/"+String(case[1]))
			scene.player.global_position=scene.interact_point(target)
			_assert(scene.nearest_container()==target, id+" story interaction is reachable at the real marker")
			scene._finish_search(target)
			_assert(s.raid.story_objective_reached,id+" the real interaction marks the objective")
			if id=="eagle_beak_cliff":
				scene._on_night_story_choice_selected("all")
				_assert(s.raid.crag_rescue_scope=="all","The live train choice updates the active attempt")
			if id=="broadcast_tower_302":
				_assert("隐去" in s.objective()["zh"] and "names off" in s.objective()["en"], "Omitted names preserved in the goal")
		_assert(scene.pack==(["photo"] if expected=="truth" else []), id+" no refill of depleted containers",str(scene.pack))
		s.submit_raid_result(scene.build_raid_result("extracted"))
		if id=="market" and s.story_open: s.resolve_story(0)
		_assert(bool(s.flags.get(expected,false)),id+" real result settles "+expected)
		root.get_node("RaidBridge").clear()
		scene.queue_free()
		await process_frame
