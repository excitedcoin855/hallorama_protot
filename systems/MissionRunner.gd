class_name MissionRunner
extends Node

signal mission_state_changed(summary: Dictionary)

var active_mission_id: String = ""
var active_mission: Dictionary = {}
var progress: Array[int] = []
var completed_ids: Array[String] = []
var _pending_next_id: String = ""
var _waiting_outro_cs: String = ""
var _check_timer: float = 0.0
var _cinema_ref: CinemaRunner = null

func setup(cinema_runner: CinemaRunner = null) -> void:
	_cinema_ref = cinema_runner
	if _cinema_ref != null:
		_cinema_ref.cutscene_finished.connect(_on_cutscene_finished)
	EventBus.gameplay_event.connect(_on_gameplay_event)
	CommandBus.dialogue_requested.connect(_on_dialogue_requested)
	CommandBus.mission_start_requested.connect(start_mission)
	CommandBus.mission_complete_requested.connect(complete_mission)
	CommandBus.mission_reset_requested.connect(reset_all)
	CommandBus.missions_updated.connect(_on_missions_updated)

func _process(delta: float) -> void:
	if active_mission_id.is_empty():
		return
	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0
	_evaluate_reach_conditions()

func start_mission(mission_id: String, play_intro: bool = true) -> bool:
	var msn: Dictionary = MissionStore.get_mission(mission_id)
	if msn.is_empty():
		push_warning("MissionRunner: mission '%s' not found" % mission_id)
		return false
	active_mission_id = mission_id
	active_mission = msn
	_pending_next_id = ""
	_waiting_outro_cs = ""
	progress.clear()
	var conds: Array = active_mission.get("conditions", [])
	for _i: int in range(conds.size()):
		progress.append(0)
	StateRegistry.active_story_node = mission_id
	EventBus.emit_event("on_mission_state", "system", mission_id, {"state": "started"})
	var intro_cs: String = str(active_mission.get("intro_cutscene", "")).strip_edges()
	if play_intro and not intro_cs.is_empty():
		CommandBus.execute({"action": "play_cutscene", "cutscene_id": intro_cs})
	_emit_summary()
	return true

func complete_mission(mission_id: String = "") -> bool:
	var target_id: String = mission_id if not mission_id.is_empty() else active_mission_id
	if target_id.is_empty():
		return false
	var msn: Dictionary = active_mission if target_id == active_mission_id else MissionStore.get_mission(target_id)
	if msn.is_empty():
		return false
	if not completed_ids.has(target_id):
		completed_ids.append(target_id)
	var cmd_raw: Variant = msn.get("on_complete_command", {})
	if cmd_raw is Dictionary and not (cmd_raw as Dictionary).is_empty():
		CommandBus.execute((cmd_raw as Dictionary).duplicate(true))
	EventBus.emit_event("on_mission_state", "player", target_id, {"state": "completed"})

	var outro_cs: String = str(msn.get("outro_cutscene", "")).strip_edges()
	var nxt_id: String = str(msn.get("next_mission", "")).strip_edges()
	if target_id == active_mission_id:
		active_mission_id = ""
		active_mission = {}
		progress.clear()
	if not outro_cs.is_empty():
		_waiting_outro_cs = outro_cs.trim_suffix(".json")
		_pending_next_id = nxt_id
		CommandBus.execute({"action": "play_cutscene", "cutscene_id": outro_cs})
	elif not nxt_id.is_empty():
		start_mission(nxt_id)
	_emit_summary()
	return true

func reset_all() -> void:
	active_mission_id = ""
	active_mission = {}
	progress.clear()
	completed_ids.clear()
	_pending_next_id = ""
	_waiting_outro_cs = ""
	_emit_summary()

func get_summary() -> Dictionary:
	var conds_out: Array[Dictionary] = []
	var conds: Array = active_mission.get("conditions", [])
	for i: int in range(conds.size()):
		if conds[i] is Dictionary:
			var c: Dictionary = conds[i] as Dictionary
			var cur: int = progress[i] if i < progress.size() else 0
			var need: int = maxi(int(c.get("count", 1)), 1)
			conds_out.append({
				"label": str(c.get("label", str(c.get("type", "cond")))),
				"current": cur,
				"required": need,
				"done": cur >= need,
			})
	return {
		"active_id": active_mission_id,
		"title": str(active_mission.get("title", "")),
		"description": str(active_mission.get("description", "")),
		"conditions": conds_out,
		"completed_count": completed_ids.size(),
	}

func _on_cutscene_finished(cutscene_id: String) -> void:
	if not _waiting_outro_cs.is_empty() and cutscene_id.trim_suffix(".json") == _waiting_outro_cs:
		var nxt: String = _pending_next_id
		_waiting_outro_cs = ""
		_pending_next_id = ""
		if not nxt.is_empty():
			start_mission(nxt)

func _on_missions_updated() -> void:
	if not active_mission_id.is_empty():
		var refreshed: Dictionary = MissionStore.get_mission(active_mission_id)
		if not refreshed.is_empty():
			active_mission = refreshed
			var conds: Array = active_mission.get("conditions", [])
			while progress.size() < conds.size():
				progress.append(0)
	_emit_summary()

func _on_dialogue_requested(dialogue_id: String) -> void:
	_advance_conditions("on_dialogue", dialogue_id)

func _on_gameplay_event(event_name: String, _source_id: String, target_id: String, payload: Dictionary) -> void:
	if active_mission_id.is_empty():
		return
	var match_target: String = target_id
	if event_name == "on_mission_state" and match_target.is_empty():
		match_target = str(payload.get("id", ""))
	_advance_conditions(event_name, match_target)
	if event_name == "custom_event":
		_advance_conditions("custom_event", str(payload.get("name", target_id)))

func _evaluate_reach_conditions() -> void:
	var conds: Array = active_mission.get("conditions", [])
	var p_pos: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 0.0]))
	var changed: bool = false
	for i: int in range(conds.size()):
		if not (conds[i] is Dictionary) or i >= progress.size():
			continue
		var c: Dictionary = conds[i] as Dictionary
		if str(c.get("type", "")) != "reach_pos":
			continue
		var need: int = maxi(int(c.get("count", 1)), 1)
		if progress[i] >= need:
			continue
		var goal: Vector3 = Vector3.ZERO
		var has_goal: bool = false
		if c.has("pos"):
			goal = StateRegistry.arr_to_vec3(c["pos"])
			has_goal = true
		else:
			var tid: String = str(c.get("target", ""))
			if not tid.is_empty() and StateRegistry.has_entity(tid):
				goal = StateRegistry.arr_to_vec3(StateRegistry.get_entity(tid).get("pos", [0.0, 0.0, 0.0]))
				has_goal = true
		if has_goal and p_pos.distance_to(goal) <= maxf(float(c.get("radius", 4.0)), 0.5):
			progress[i] = need
			changed = true
	if changed:
		_check_completion()

func _advance_conditions(cond_type: String, target_id: String) -> void:
	if active_mission_id.is_empty():
		return
	var conds: Array = active_mission.get("conditions", [])
	var changed: bool = false
	for i: int in range(conds.size()):
		if not (conds[i] is Dictionary) or i >= progress.size():
			continue
		var c: Dictionary = conds[i] as Dictionary
		if str(c.get("type", "")) != cond_type:
			continue
		var want: String = str(c.get("target", "")).strip_edges()
		var ok_target: bool = want.is_empty() or want == "any" or want == target_id or want.trim_suffix(".json") == target_id.trim_suffix(".json")
		if not ok_target:
			continue
		var need: int = maxi(int(c.get("count", 1)), 1)
		if progress[i] < need:
			progress[i] += 1
			changed = true
	if changed:
		_check_completion()

func _check_completion() -> void:
	var conds: Array = active_mission.get("conditions", [])
	var all_done: bool = not conds.is_empty()
	for i: int in range(conds.size()):
		if not (conds[i] is Dictionary) or i >= progress.size():
			continue
		var need: int = maxi(int((conds[i] as Dictionary).get("count", 1)), 1)
		if progress[i] < need:
			all_done = false
			break
	if all_done:
		complete_mission(active_mission_id)
	else:
		_emit_summary()

func _emit_summary() -> void:
	var sum: Dictionary = get_summary()
	StateRegistry.set_mission_summary(sum)
	mission_state_changed.emit(sum)
