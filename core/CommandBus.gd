extends Node

signal command_executed(cmd: Dictionary)
signal entity_spawned(data: Dictionary)
signal entity_deleted(entity_id: String)
signal hostility_changed(entity_id: String, state: String)
signal movement_mode_changed(entity_id: String, mode: String)
signal waypoints_updated(entity_id: String, points: Array)
signal feel_updated(params: Dictionary)
signal graphics_preset_changed(preset: String)
signal trigger_added(rule: Dictionary)
signal trigger_toggled(trigger_id: String, enabled: bool)
signal trigger_removed(trigger_id: String)
signal story_node_added(node_data: Dictionary)
signal story_nodes_linked(from_id: String, to_id: String)
signal cutscene_requested(cutscene_id: String)
signal snapshot_saved(path: String)
signal snapshot_loaded(path: String)
signal undo_requested()
signal entity_teleported(entity_id: String, pos: Array)
signal camera_mode_changed(mode: String)
signal photo_mode_changed(enabled: bool)
signal bridge_ws_toggled(enabled: bool, port: int)
signal region_changed(region_id: String)
signal groundbreak_requested(pos: Array, radius: float, force: float)
signal story_advance_requested(target_node_id: String)
signal coop_host_requested(port: int)
signal coop_join_requested(host: String, port: int)
signal coop_stop_requested()
signal workspace_save_requested(ws_name: String, author: String, note: String)
signal workspace_load_requested(ws_name: String)
signal workspace_merge_requested(ws_name: String, strategy: String)
signal dialogue_requested(dialogue_id: String)
signal mission_start_requested(mission_id: String)
signal mission_complete_requested(mission_id: String)
signal mission_reset_requested()
signal missions_updated()
signal skybox_changed(skybox_file: String)
signal world_physics_updated(params: Dictionary)
signal entity_updated(entity_id: String, data: Dictionary)
signal entity_anim_requested(entity_id: String, clip_name: String, speed: float)

const VALID_HOSTILITY: Array[String] = ["hostile", "neutral", "friendly", "attracted"]
const VALID_MOVEMENT_MODES: Array[String] = ["static", "guard_look", "patrol", "follow"]
const VALID_GRAPHICS: Array[String] = ["potato", "ps2", "balanced", "high", "ultra", "wireframe"]
const VALID_CAMERA_MODES: Array[String] = ["third_person", "first_person"]

const MAX_SEEN_IDS: int = 512
const MAX_HISTORY: int = 256
const MAX_UNDO: int = 64

var _seen_ids: Dictionary = {}
var _seen_order: Array[String] = []
var _history: Array[Dictionary] = []
var _undo_stack: Array[Dictionary] = []
var _executing_undo: bool = false

func execute(cmd: Dictionary) -> bool:
	if cmd.is_empty():
		return false
	var cmd_id: String = str(cmd.get("cmd_id", ""))
	if not cmd_id.is_empty():
		if _seen_ids.has(cmd_id):
			return false
		_remember_cmd_id(cmd_id)

	var action: String = str(cmd.get("action", ""))
	var ok: bool = false

	match action:
		"spawn_entity":
			ok = _cmd_spawn_entity(cmd)
		"delete_entity":
			ok = _cmd_delete_entity(cmd)
		"set_hostility":
			ok = _cmd_set_hostility(cmd)
		"set_movement_mode":
			ok = _cmd_set_movement_mode(cmd)
		"set_waypoints":
			ok = _cmd_set_waypoints(cmd)
		"set_feel":
			ok = _cmd_set_feel(cmd)
		"set_graphics":
			ok = _cmd_set_graphics(cmd)
		"add_trigger":
			ok = _cmd_add_trigger(cmd)
		"toggle_trigger":
			ok = _cmd_toggle_trigger(cmd)
		"remove_trigger":
			ok = _cmd_remove_trigger(cmd)
		"add_story_node":
			ok = _cmd_add_story_node(cmd)
		"link_story_nodes":
			ok = _cmd_link_story_nodes(cmd)
		"play_cutscene":
			ok = _cmd_play_cutscene(cmd)
		"save_snapshot":
			ok = _cmd_save_snapshot(cmd)
		"load_snapshot":
			ok = _cmd_load_snapshot(cmd)
		"teleport_entity":
			ok = _cmd_teleport_entity(cmd)
		"set_camera_mode":
			ok = _cmd_set_camera_mode(cmd)
		"set_photo_mode":
			ok = _cmd_set_photo_mode(cmd)
		"set_bridge_ws":
			ok = _cmd_set_bridge_ws(cmd)
		"load_region":
			ok = _cmd_load_region(cmd)
		"trigger_groundbreak":
			ok = _cmd_trigger_groundbreak(cmd)
		"advance_story":
			ok = _cmd_advance_story(cmd)
		"host_coop":
			ok = _cmd_host_coop(cmd)
		"join_coop":
			ok = _cmd_join_coop(cmd)
		"stop_coop":
			ok = _cmd_stop_coop(cmd)
		"save_workspace":
			ok = _cmd_save_workspace(cmd)
		"load_workspace":
			ok = _cmd_load_workspace(cmd)
		"merge_workspace":
			ok = _cmd_merge_workspace(cmd)
		"play_dialogue":
			ok = _cmd_play_dialogue(cmd)
		"start_mission":
			ok = _cmd_start_mission(cmd)
		"complete_mission":
			ok = _cmd_complete_mission(cmd)
		"reset_missions":
			mission_reset_requested.emit()
			ok = true
		"spawn_template":
			ok = _cmd_spawn_template(cmd)
		"set_skybox":
			ok = _cmd_set_skybox(cmd)
		"set_world_physics":
			ok = _cmd_set_world_physics(cmd)
		"update_entity":
			ok = _cmd_update_entity(cmd)
		"play_entity_anim":
			ok = _cmd_play_entity_anim(cmd)
		"undo":
			ok = undo_last()
			return ok
		_:
			push_warning("CommandBus: unknown action '%s'" % action)
			return false

	if ok:
		_record_history(cmd)
		command_executed.emit(cmd.duplicate(true))
		StateRegistry.mark_dirty()
	return ok

func undo_last() -> bool:
	if _undo_stack.is_empty():
		return false
	var inverse_cmd: Dictionary = _undo_stack.pop_back()
	_executing_undo = true
	var ok: bool = execute(inverse_cmd)
	_executing_undo = false
	undo_requested.emit()
	return ok

func get_history() -> Array[Dictionary]:
	return _history.duplicate(true)

func get_undo_count() -> int:
	return _undo_stack.size()

func clear_seen_ids() -> void:
	_seen_ids.clear()
	_seen_order.clear()

func _remember_cmd_id(cmd_id: String) -> void:
	_seen_ids[cmd_id] = true
	_seen_order.append(cmd_id)
	while _seen_order.size() > MAX_SEEN_IDS:
		var oldest: String = _seen_order.pop_front()
		_seen_ids.erase(oldest)

func _record_history(cmd: Dictionary) -> void:
	var entry: Dictionary = cmd.duplicate(true)
	entry["_ts"] = int(Time.get_unix_time_from_system())
	_history.append(entry)
	while _history.size() > MAX_HISTORY:
		_history.pop_front()

func _push_undo(inverse_cmd: Dictionary) -> void:
	if _executing_undo:
		return
	_undo_stack.append(inverse_cmd)
	while _undo_stack.size() > MAX_UNDO:
		_undo_stack.pop_front()

func _cmd_spawn_entity(cmd: Dictionary) -> bool:
	var data: Dictionary = cmd.duplicate(true)
	data.erase("cmd_id")
	data.erase("action")
	var eid: String = str(data.get("id", ""))
	if eid.is_empty():
		var prefix: String = str(data.get("category", "ent"))
		eid = StateRegistry.allocate_entity_id(prefix)
		data["id"] = eid
	var existed: bool = StateRegistry.has_entity(eid)
	var prev_data: Dictionary = StateRegistry.get_entity(eid) if existed else {}
	StateRegistry.set_entity(data)
	if existed:
		var inv: Dictionary = prev_data.duplicate(true)
		inv["action"] = "spawn_entity"
		_push_undo(inv)
	else:
		_push_undo({"action": "delete_entity", "id": eid})
	entity_spawned.emit(StateRegistry.get_entity(eid))
	return true

func _cmd_delete_entity(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return false
	var prev_data: Dictionary = StateRegistry.get_entity(eid)
	StateRegistry.remove_entity(eid)
	var inv: Dictionary = prev_data.duplicate(true)
	inv["action"] = "spawn_entity"
	_push_undo(inv)
	entity_deleted.emit(eid)
	return true

func _cmd_set_hostility(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	var state: String = str(cmd.get("state", "neutral"))
	if eid.is_empty() or not VALID_HOSTILITY.has(state):
		push_warning("CommandBus: invalid hostility '%s' for '%s'" % [state, eid])
		return false
	if not StateRegistry.has_entity(eid):
		return false
	var entity: Dictionary = StateRegistry.entities[eid] as Dictionary
	var prev_state: String = str(entity.get("hostility", "neutral"))
	entity["hostility"] = state
	_push_undo({"action": "set_hostility", "id": eid, "state": prev_state})
	hostility_changed.emit(eid, state)
	return true

func _cmd_set_movement_mode(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	var mode: String = str(cmd.get("mode", "static"))
	if eid.is_empty() or not VALID_MOVEMENT_MODES.has(mode):
		push_warning("CommandBus: invalid movement_mode '%s' for '%s'" % [mode, eid])
		return false
	if not StateRegistry.has_entity(eid):
		return false
	var entity: Dictionary = StateRegistry.entities[eid] as Dictionary
	var prev_mode: String = str(entity.get("movement_mode", "static"))
	entity["movement_mode"] = mode
	_push_undo({"action": "set_movement_mode", "id": eid, "mode": prev_mode})
	movement_mode_changed.emit(eid, mode)
	return true

func _cmd_set_waypoints(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return false
	var points_raw: Variant = cmd.get("points", cmd.get("waypoints", []))
	if not (points_raw is Array):
		return false
	var entity: Dictionary = StateRegistry.entities[eid] as Dictionary
	var prev_pts: Array = (entity.get("waypoints", []) as Array).duplicate(true)
	var new_pts: Array = (points_raw as Array).duplicate(true)
	entity["waypoints"] = new_pts
	_push_undo({"action": "set_waypoints", "id": eid, "points": prev_pts})
	waypoints_updated.emit(eid, new_pts)
	return true

func _cmd_set_feel(cmd: Dictionary) -> bool:
	var prev_feel: Dictionary = StateRegistry.feel.duplicate(true)
	var keys: Array[String] = ["hitstop_ms", "knockback", "ragdoll_blend", "turn_inertia", "fluid_drag"]
	var changed: bool = false
	for k: String in keys:
		if cmd.has(k):
			StateRegistry.feel[k] = float(cmd[k])
			changed = true
	if not changed:
		return false
	prev_feel["action"] = "set_feel"
	_push_undo(prev_feel)
	feel_updated.emit(StateRegistry.feel.duplicate(true))
	return true

func _cmd_set_graphics(cmd: Dictionary) -> bool:
	var prev_gfx: Dictionary = StateRegistry.graphics.duplicate(true)
	var preset: String = str(cmd.get("preset", StateRegistry.graphics.get("preset", "high")))
	if not VALID_GRAPHICS.has(preset):
		push_warning("CommandBus: invalid graphics preset '%s'" % preset)
		return false
	var preset_changed: bool = (preset != str(StateRegistry.graphics.get("preset", "high")))
	StateRegistry.graphics["preset"] = preset
	if preset_changed and GraphicsManager.PRESET_PROFILES.has(preset) and not cmd.has("keep_overrides"):
		var prof: Dictionary = GraphicsManager.PRESET_PROFILES[preset] as Dictionary
		for pk: Variant in prof.keys():
			if not cmd.has(pk) and str(pk) != "fog_density":
				StateRegistry.graphics[str(pk)] = prof[pk]
	if cmd.has("vertex_snap_res"):
		StateRegistry.graphics["vertex_snap_res"] = clampf(float(cmd["vertex_snap_res"]), 32.0, 640.0)
	if cmd.has("color_depth"):
		StateRegistry.graphics["color_depth"] = clampf(float(cmd["color_depth"]), 4.0, 256.0)
	if cmd.has("render_scale"):
		StateRegistry.graphics["render_scale"] = clampf(float(cmd["render_scale"]), 0.35, 1.35)
	if cmd.has("texture_mode"):
		StateRegistry.graphics["texture_mode"] = str(cmd["texture_mode"])
	if cmd.has("view_distance"):
		StateRegistry.graphics["view_distance"] = clampf(float(cmd["view_distance"]), 30.0, 500.0)
	if cmd.has("shadows_enabled"):
		StateRegistry.graphics["shadows_enabled"] = bool(cmd["shadows_enabled"])
	if cmd.has("ao_enabled"):
		StateRegistry.graphics["ao_enabled"] = bool(cmd["ao_enabled"])
	if cmd.has("glow_enabled"):
		StateRegistry.graphics["glow_enabled"] = bool(cmd["glow_enabled"])
	if cmd.has("fog_enabled"):
		StateRegistry.graphics["fog_enabled"] = bool(cmd["fog_enabled"])
	if cmd.has("fps_cap"):
		StateRegistry.graphics["fps_cap"] = clampi(int(cmd["fps_cap"]), 0, 240)
	prev_gfx["action"] = "set_graphics"
	_push_undo(prev_gfx)
	graphics_preset_changed.emit(preset)
	return true

func _cmd_add_trigger(cmd: Dictionary) -> bool:
	var rule: Dictionary = cmd.duplicate(true)
	rule.erase("cmd_id")
	rule.erase("action")
	var tid: String = str(rule.get("id", ""))
	if tid.is_empty():
		tid = "trig_%d" % (StateRegistry.triggers.size() + 1)
		rule["id"] = tid
	if not rule.has("enabled"):
		rule["enabled"] = true
	if not rule.has("once"):
		rule["once"] = false
	var idx: int = StateRegistry.get_trigger_index(tid)
	if idx >= 0:
		StateRegistry.triggers[idx] = rule
	else:
		StateRegistry.triggers.append(rule)
	trigger_added.emit(rule.duplicate(true))
	return true

func _cmd_toggle_trigger(cmd: Dictionary) -> bool:
	var tid: String = str(cmd.get("id", cmd.get("trigger_id", "")))
	var idx: int = StateRegistry.get_trigger_index(tid)
	if idx < 0:
		return false
	var enabled: bool = bool(cmd.get("enabled", not bool(StateRegistry.triggers[idx].get("enabled", true))))
	StateRegistry.triggers[idx]["enabled"] = enabled
	trigger_toggled.emit(tid, enabled)
	return true

func _cmd_remove_trigger(cmd: Dictionary) -> bool:
	var tid: String = str(cmd.get("id", cmd.get("trigger_id", "")))
	var idx: int = StateRegistry.get_trigger_index(tid)
	if idx < 0:
		return false
	StateRegistry.triggers.remove_at(idx)
	trigger_removed.emit(tid)
	return true

func _cmd_add_story_node(cmd: Dictionary) -> bool:
	var node_data: Dictionary = cmd.duplicate(true)
	node_data.erase("cmd_id")
	node_data.erase("action")
	var nid: String = str(node_data.get("id", ""))
	if nid.is_empty():
		return false
	StateRegistry.upsert_story_node(node_data)
	story_node_added.emit(node_data.duplicate(true))
	return true

func _cmd_link_story_nodes(cmd: Dictionary) -> bool:
	var from_id: String = str(cmd.get("from", cmd.get("from_id", "")))
	var to_id: String = str(cmd.get("to", cmd.get("to_id", "")))
	if from_id.is_empty() or to_id.is_empty():
		return false
	var linked: bool = StateRegistry.link_story_nodes(from_id, to_id)
	if linked:
		story_nodes_linked.emit(from_id, to_id)
	return linked

func _cmd_play_cutscene(cmd: Dictionary) -> bool:
	var cid: String = str(cmd.get("cutscene_id", cmd.get("id", "")))
	if cid.is_empty():
		return false
	cutscene_requested.emit(cid)
	return true

func _cmd_save_snapshot(cmd: Dictionary) -> bool:
	var path: String = str(cmd.get("path", "res://state/region.json"))
	snapshot_saved.emit(path)
	return true

func _cmd_load_snapshot(cmd: Dictionary) -> bool:
	var path: String = str(cmd.get("path", "res://state/region.json"))
	snapshot_loaded.emit(path)
	return true

func _cmd_teleport_entity(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	var pos_raw: Variant = cmd.get("pos", null)
	if eid.is_empty() or not (pos_raw is Array) or (pos_raw as Array).size() < 3:
		return false
	var target_pos: Vector3 = StateRegistry.arr_to_vec3(pos_raw)
	var arr_pos: Array = StateRegistry.vec3_to_arr(target_pos)
	if eid == "player":
		var prev_arr: Array = (StateRegistry.player_telemetry.get("pos", [0.0, 0.1, 6.0]) as Array).duplicate(true)
		StateRegistry.player_telemetry["pos"] = arr_pos
		_push_undo({"action": "teleport_entity", "id": "player", "pos": prev_arr})
		entity_teleported.emit("player", arr_pos)
		return true
	if not StateRegistry.has_entity(eid):
		return false
	var ent: Dictionary = StateRegistry.entities[eid] as Dictionary
	var prev_pos: Array = (ent.get("pos", [0.0, 0.0, 0.0]) as Array).duplicate(true)
	ent["pos"] = arr_pos
	_push_undo({"action": "teleport_entity", "id": eid, "pos": prev_pos})
	entity_teleported.emit(eid, arr_pos)
	return true

func _cmd_set_camera_mode(cmd: Dictionary) -> bool:
	var mode: String = str(cmd.get("mode", "third_person"))
	if not VALID_CAMERA_MODES.has(mode):
		push_warning("CommandBus: invalid camera mode '%s'" % mode)
		return false
	var prev_mode: String = StateRegistry.camera_mode
	StateRegistry.camera_mode = mode
	_push_undo({"action": "set_camera_mode", "mode": prev_mode})
	camera_mode_changed.emit(mode)
	return true

func _cmd_set_photo_mode(cmd: Dictionary) -> bool:
	var prev_enabled: bool = StateRegistry.photo_mode
	var enabled: bool = bool(cmd.get("enabled", not prev_enabled))
	StateRegistry.photo_mode = enabled
	_push_undo({"action": "set_photo_mode", "enabled": prev_enabled})
	photo_mode_changed.emit(enabled)
	return true

func _cmd_set_bridge_ws(cmd: Dictionary) -> bool:
	var enabled: bool = bool(cmd.get("enabled", true))
	var port: int = clampi(int(cmd.get("port", 8765)), 1024, 65535)
	bridge_ws_toggled.emit(enabled, port)
	return true

func _cmd_load_region(cmd: Dictionary) -> bool:
	var rid: String = str(cmd.get("region_id", cmd.get("id", "")))
	if rid.is_empty():
		return false
	region_changed.emit(rid)
	return true

func _cmd_trigger_groundbreak(cmd: Dictionary) -> bool:
	var pos_raw: Variant = cmd.get("pos", StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 0.0]))
	var pos_arr: Array = pos_raw as Array if pos_raw is Array else [0.0, 0.0, 0.0]
	var radius: float = clampf(float(cmd.get("radius", 8.0)), 1.0, 40.0)
	var force: float = clampf(float(cmd.get("force", 20.0)), 1.0, 80.0)
	groundbreak_requested.emit(pos_arr, radius, force)
	return true

func _cmd_advance_story(cmd: Dictionary) -> bool:
	var target_id: String = str(cmd.get("node_id", cmd.get("to", "")))
	story_advance_requested.emit(target_id)
	return true

func _cmd_host_coop(cmd: Dictionary) -> bool:
	var port: int = clampi(int(cmd.get("port", 24567)), 1024, 65535)
	coop_host_requested.emit(port)
	return true

func _cmd_join_coop(cmd: Dictionary) -> bool:
	var host: String = str(cmd.get("host", "127.0.0.1"))
	var port: int = clampi(int(cmd.get("port", 24567)), 1024, 65535)
	if host.is_empty():
		return false
	coop_join_requested.emit(host, port)
	return true

func _cmd_stop_coop(_cmd: Dictionary) -> bool:
	coop_stop_requested.emit()
	return true

func _cmd_save_workspace(cmd: Dictionary) -> bool:
	var ws_name: String = str(cmd.get("name", cmd.get("workspace", "")))
	if ws_name.strip_edges().is_empty():
		return false
	var author: String = str(cmd.get("author", "local"))
	var note: String = str(cmd.get("note", ""))
	workspace_save_requested.emit(ws_name, author, note)
	return true

func _cmd_load_workspace(cmd: Dictionary) -> bool:
	var ws_name: String = str(cmd.get("name", cmd.get("workspace", "")))
	if ws_name.strip_edges().is_empty():
		return false
	workspace_load_requested.emit(ws_name)
	return true

func _cmd_merge_workspace(cmd: Dictionary) -> bool:
	var ws_name: String = str(cmd.get("name", cmd.get("workspace", "")))
	if ws_name.strip_edges().is_empty():
		return false
	var strategy: String = str(cmd.get("strategy", "abort_on_conflict"))
	if strategy != "abort_on_conflict" and strategy != "theirs" and strategy != "ours" and strategy != "keep_both":
		strategy = "abort_on_conflict"
	workspace_merge_requested.emit(ws_name, strategy)
	return true

func _cmd_play_dialogue(cmd: Dictionary) -> bool:
	var did: String = str(cmd.get("dialogue_id", cmd.get("id", "")))
	if did.strip_edges().is_empty():
		return false
	dialogue_requested.emit(did)
	return true

func _cmd_start_mission(cmd: Dictionary) -> bool:
	var mid: String = str(cmd.get("mission_id", cmd.get("id", "")))
	if mid.strip_edges().is_empty():
		return false
	mission_start_requested.emit(mid)
	return true

func _cmd_complete_mission(cmd: Dictionary) -> bool:
	var mid: String = str(cmd.get("mission_id", cmd.get("id", "")))
	mission_complete_requested.emit(mid)
	return true

func _cmd_spawn_template(cmd: Dictionary) -> bool:
	var tid: String = str(cmd.get("template_id", cmd.get("id", "")))
	if tid.strip_edges().is_empty():
		return false
	var pos: Vector3 = StateRegistry.arr_to_vec3(cmd.get("pos", StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 2.0])))
	var custom_id: String = str(cmd.get("entity_id", ""))
	var spawn_cmd: Dictionary = CharacterTemplateStore.build_spawn_command(tid, pos, custom_id)
	if spawn_cmd.is_empty():
		push_warning("CommandBus: template '%s' not found" % tid)
		return false
	return _cmd_spawn_entity(spawn_cmd)

func _cmd_set_skybox(cmd: Dictionary) -> bool:
	var fname: String = str(cmd.get("skybox", cmd.get("file", "procedural"))).strip_edges()
	if fname.is_empty():
		fname = "procedural"
	StateRegistry.graphics["skybox"] = fname
	skybox_changed.emit(fname)
	return true

func _cmd_set_world_physics(cmd: Dictionary) -> bool:
	var out: Dictionary = {}
	if cmd.has("preset"):
		out["preset"] = str(cmd["preset"])
	if cmd.has("gravity"):
		out["gravity"] = clampf(float(cmd["gravity"]), 1.0, 60.0)
	if cmd.has("time_scale"):
		out["time_scale"] = clampf(float(cmd["time_scale"]), 0.1, 2.5)
	if out.is_empty():
		return false
	world_physics_updated.emit(out)
	return true

func _cmd_update_entity(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		push_warning("CommandBus: update_entity target '%s' not found" % eid)
		return false
	var prev_data: Dictionary = StateRegistry.get_entity(eid)
	var updated: Dictionary = prev_data.duplicate(true)
	for k_v: Variant in cmd.keys():
		var k: String = str(k_v)
		if k == "cmd_id" or k == "action" or k == "entity_id":
			continue
		if cmd[k_v] is Array or cmd[k_v] is Dictionary:
			updated[k] = (cmd[k_v]).duplicate(true)
		else:
			updated[k] = cmd[k_v]
	updated["id"] = eid
	StateRegistry.set_entity(updated)
	var inv: Dictionary = prev_data.duplicate(true)
	inv["action"] = "update_entity"
	_push_undo(inv)
	entity_updated.emit(eid, StateRegistry.get_entity(eid))
	return true

func _cmd_play_entity_anim(cmd: Dictionary) -> bool:
	var eid: String = str(cmd.get("id", cmd.get("entity_id", "")))
	var clip: String = str(cmd.get("clip", cmd.get("animation", "")))
	if eid.is_empty():
		return false
	var speed: float = clampf(float(cmd.get("speed", 1.0)), 0.1, 8.0)
	entity_anim_requested.emit(eid, clip, speed)
	return true
