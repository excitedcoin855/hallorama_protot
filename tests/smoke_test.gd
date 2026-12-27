extends Node

var _failures: int = 0
var _passed: int = 0

func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("SMOKE_PASS: %s" % label)
	else:
		_failures += 1
		printerr("SMOKE_FAIL: %s" % label)

func _ready() -> void:
	print("=== Hallorama Protot Smoke Suite ===")

	_assert(CommandBus != null and StateRegistry != null and EventBus != null, "Autoloads registered")

	# Save original files to restore cleanly after test
	var orig_cmd_in: String = _read_raw("res://bridge/command_in.json")
	var orig_state_out: String = _read_raw("res://bridge/state_out.json")
	var orig_triggers: String = _read_raw("res://state/triggers.json")
	var orig_graphics: String = _read_raw("res://state/graphics.json")

	# 1. AssetScanner fallbacks
	var models: Array[String] = AssetScanner.scan_models()
	_assert(models.has("primitive_building_box") and models.has("primitive_npc_capsule") and models.has("primitive_fluid_zone"), "AssetScanner primitive fallbacks present")
	var tex_pair: Dictionary = AssetScanner.load_texture_pair("nonexistent_texture_xyz")
	_assert(tex_pair["high"] != null and tex_pair["ps2"] != null, "AssetScanner procedural texture fallback works")

	# 2. CommandBus execute + deduplication + undo
	var ok_spawn: bool = CommandBus.execute({
		"cmd_id": "smoke_spawn_1",
		"action": "spawn_entity",
		"id": "smoke_guard",
		"category": "character",
		"model": "primitive_npc_capsule",
		"pos": [1.0, 0.0, 2.0],
		"hostility": "neutral",
		"movement_mode": "patrol",
		"waypoints": [[1.0, 0.0, 2.0], [4.0, 0.0, 2.0]],
	})
	_assert(ok_spawn and StateRegistry.has_entity("smoke_guard"), "CommandBus spawn_entity works")

	var dup_spawn: bool = CommandBus.execute({
		"cmd_id": "smoke_spawn_1",
		"action": "spawn_entity",
		"id": "smoke_guard_dup",
	})
	_assert(not dup_spawn and not StateRegistry.has_entity("smoke_guard_dup"), "CommandBus cmd_id deduplication works")

	var ok_hostile: bool = CommandBus.execute({"action": "set_hostility", "id": "smoke_guard", "state": "hostile"})
	_assert(ok_hostile and str(StateRegistry.get_entity("smoke_guard").get("hostility", "")) == "hostile", "CommandBus set_hostility works")

	var ok_undo: bool = CommandBus.execute({"action": "undo"})
	_assert(ok_undo and str(StateRegistry.get_entity("smoke_guard").get("hostility", "")) == "neutral", "CommandBus undo restores hostility")

	var bad_verb: bool = CommandBus.execute({"action": "nonexistent_verb"})
	_assert(not bad_verb, "CommandBus safely rejects unknown verb")

	# 3. TriggerEvaluator on_hit -> set_hostility
	var trig_eval: TriggerEvaluator = TriggerEvaluator.new()
	add_child(trig_eval)
	CommandBus.execute({
		"cmd_id": "smoke_trig_1",
		"action": "add_trigger",
		"id": "smoke_t1",
		"enabled": true,
		"once": true,
		"when": "on_hit",
		"source": "player",
		"target": "smoke_guard",
		"condition": {"field": "impact_force", "op": "gte", "value": 5.0},
		"then": "set_hostility",
		"params": {"entity_id": "smoke_guard", "state": "hostile"},
	})
	EventBus.emit_event("on_hit", "player", "smoke_guard", {"impact_force": 8.0})
	_assert(str(StateRegistry.get_entity("smoke_guard").get("hostility", "")) == "hostile", "TriggerEvaluator fires rule on_hit")
	trig_eval.queue_free()

	# 4. StoryCinemaMenu validator (valid cyclic graph + defect detection)
	var region_data: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	var ents: Dictionary = {}
	for e: Variant in (region_data.get("entities", []) as Array):
		if e is Dictionary:
			ents[str((e as Dictionary).get("id", ""))] = e
	var sg: Dictionary = Persistence.load_story_graph()
	var cs_files: Array[String] = Persistence.list_cutscenes()
	var valid_report: Dictionary = StoryCinemaMenu.validate_story_graph(sg, ents, cs_files)
	_assert(bool(valid_report.get("ok", false)), "Story graph validator accepts valid cyclic baseline graph")

	var bad_graph: Dictionary = {
		"nodes": [
			{"id": "m_01", "type": "mission", "next": ["missing_node"]},
			{"id": "cs_orphan", "type": "cutscene", "file": "does_not_exist.json", "next": []},
		]
	}
	var bad_report: Dictionary = StoryCinemaMenu.validate_story_graph(bad_graph, ents, cs_files)
	_assert(not bool(bad_report.get("ok", true)) and (bad_report.get("issues", []) as Array).size() >= 3, "Story graph validator flags dead link, missing file, and orphan")

	var zero_cycle_graph: Dictionary = {
		"nodes": [
			{"id": "cs_a", "type": "cutscene", "file": "missing_a.json", "next": ["cs_b"]},
			{"id": "cs_b", "type": "cutscene", "file": "missing_b.json", "next": ["cs_a"]},
		]
	}
	var cycle_report: Dictionary = StoryCinemaMenu.validate_story_graph(zero_cycle_graph, ents, cs_files)
	_assert((cycle_report.get("issues", []) as Array).has("Zero-delay infinite loop detected"), "Story graph validator catches zero-delay infinite loop")

	# 5. Persistence atomic round-trip
	var tmp_res: String = "res://state/snapshots/_smoke_atomic.json"
	var wrote: bool = Persistence.write_json_atomic(tmp_res, {"ok": true, "value": 42})
	var read_back: Variant = Persistence.read_json_safe(tmp_res, {})
	_assert(wrote and read_back is Dictionary and int((read_back as Dictionary).get("value", 0)) == 42, "Persistence atomic write & read round-trip works")
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_res)
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)

	# 6. LLMBridge end-to-end atomic batch dispatch
	var batch: Array = [
		{"cmd_id": "bridge_t0", "action": "set_graphics", "preset": "ps2"},
		{"cmd_id": "bridge_t1", "action": "set_feel", "hitstop_ms": 72.0},
	]
	Persistence.write_json_atomic("res://bridge/command_in.json", batch)
	var bridge: LLMBridge = LLMBridge.new()
	add_child(bridge)
	var dispatched: int = bridge.poll_command_in(true)
	_assert(dispatched == 2, "LLMBridge dispatches JSON batch commands")
	var state_out: Variant = Persistence.read_json_safe("res://bridge/state_out.json", {})
	_assert(state_out is Dictionary and str((state_out as Dictionary).get("graphics_preset", "")) == "ps2", "LLMBridge writes updated state_out.json")
	bridge.queue_free()

	# Restore clean files
	_write_raw("res://bridge/command_in.json", orig_cmd_in if not orig_cmd_in.is_empty() else "[]\n")
	_write_raw("res://bridge/state_out.json", orig_state_out if not orig_state_out.is_empty() else "{}\n")
	if not orig_triggers.is_empty():
		_write_raw("res://state/triggers.json", orig_triggers)
	if not orig_graphics.is_empty():
		_write_raw("res://state/graphics.json", orig_graphics)

	print("=== Smoke Summary: %d passed, %d failed ===" % [_passed, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

func _read_raw(res_path: String) -> String:
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_p):
		return ""
	var f: FileAccess = FileAccess.open(abs_p, FileAccess.READ)
	if f == null:
		return ""
	var s: String = f.get_as_text()
	f.close()
	return s

func _write_raw(res_path: String, text: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	var f: FileAccess = FileAccess.open(abs_p, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.flush()
		f.close()
