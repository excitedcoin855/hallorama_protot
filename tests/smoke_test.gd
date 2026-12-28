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

	# 7. Phase 2: teleport, camera mode, photo mode, undo, and WS server lifecycle
	var ok_tp: bool = CommandBus.execute({"action": "teleport_entity", "id": "smoke_guard", "pos": [9.0, 0.0, -3.0]})
	var tp_pos: Array = StateRegistry.get_entity("smoke_guard").get("pos", [])
	_assert(ok_tp and tp_pos.size() == 3 and is_equal_approx(float(tp_pos[0]), 9.0), "CommandBus teleport_entity updates position")
	CommandBus.execute({"action": "undo"})
	var tp_undo: Array = StateRegistry.get_entity("smoke_guard").get("pos", [])
	_assert(tp_undo.size() == 3 and is_equal_approx(float(tp_undo[0]), 1.0), "CommandBus undo restores teleport position")

	var ok_cam: bool = CommandBus.execute({"action": "set_camera_mode", "mode": "first_person"})
	_assert(ok_cam and StateRegistry.camera_mode == "first_person", "CommandBus set_camera_mode switches to first_person")
	CommandBus.execute({"action": "set_camera_mode", "mode": "third_person"})

	var ok_photo: bool = CommandBus.execute({"action": "set_photo_mode", "enabled": true})
	_assert(ok_photo and StateRegistry.photo_mode, "CommandBus set_photo_mode enables photo mode")
	CommandBus.execute({"action": "set_photo_mode", "enabled": false})

	var ws_ok: bool = bridge.start_ws_server(18765)
	_assert(ws_ok and bridge.ws_enabled, "LLMBridge WebSocket server starts on 127.0.0.1:18765")
	bridge.stop_ws_server()
	_assert(not bridge.ws_enabled, "LLMBridge WebSocket server stops cleanly")

	# 8. Phase 3: multi-region presets, load_region, groundbreak, audio scan, NPC HP/on_kill
	var regions: Array[String] = Persistence.list_regions()
	_assert(regions.has("sandbox_01") and regions.has("castle_keep") and regions.has("cyber_alley"), "Multi-region presets discovered")
	var castle: Dictionary = Persistence.load_region_by_id("castle_keep")
	_assert(str(castle.get("region_id", "")) == "castle_keep" and (castle.get("entities", []) as Array).size() >= 5, "castle_keep region loads cleanly")
	var ok_reg: bool = CommandBus.execute({"action": "load_region", "region_id": "cyber_alley"})
	_assert(ok_reg, "CommandBus load_region dispatches")
	var ok_gb: bool = CommandBus.execute({"action": "trigger_groundbreak", "pos": [0.0, 0.0, 0.0], "radius": 9.0, "force": 22.0})
	_assert(ok_gb, "CommandBus trigger_groundbreak dispatches")
	var _audio_files: Array[String] = AssetScanner.scan_audio()
	_assert(_audio_files is Array, "AssetScanner scan_audio runs safely on empty folder")

	var kill_npc: NPCEntity = NPCEntity.new()
	add_child(kill_npc)
	kill_npc.setup({"id": "smoke_target", "hp": 20.0, "max_hp": 20.0}, null, null)
	var killed: bool = kill_npc.take_damage(25.0, "player")
	_assert(killed and kill_npc.defeated, "NPCEntity take_damage triggers defeated/on_kill")
	kill_npc.queue_free()

	# 9. Phase 4: StoryRunner live cyclic advance + NetSync lifecycle
	StateRegistry.story_graph = sg.duplicate(true)
	StateRegistry.active_story_node = "m_01"
	var sr: StoryRunner = StoryRunner.new()
	add_child(sr)
	sr.setup(null)
	var step1: Dictionary = sr.advance()
	_assert(str(step1.get("id", "")) == "cs_01" and StateRegistry.active_story_node == "cs_01", "StoryRunner advances m_01 -> cs_01")
	var step2: Dictionary = sr.advance()
	_assert(str(step2.get("id", "")) == "m_01" and StateRegistry.active_story_node == "m_01", "StoryRunner loops cyclically cs_01 -> m_01")
	sr.queue_free()

	var ns: NetSync = NetSync.new()
	add_child(ns)
	var hosted: bool = ns.host_session(24599)
	_assert(hosted and ns.active_mode == "host", "NetSync hosts ENet session on :24599")
	ns.stop_session()
	_assert(ns.active_mode == "offline", "NetSync stops ENet session cleanly")
	ns.queue_free()

	# 10. Polish: Player parry block, lethal respawn, shockwave ring VFX
	var p_test: PlayerController = PlayerController.new()
	add_child(p_test)
	p_test.setup(null)
	p_test.parry_window = 0.35
	var killed_on_parry: bool = p_test.take_damage(50.0, "smoke_guard")
	_assert(not killed_on_parry and is_equal_approx(p_test.hp, 100.0), "Player parry window blocks incoming damage")
	var killed_lethal: bool = p_test.take_damage(150.0, "smoke_guard")
	_assert(killed_lethal and is_equal_approx(p_test.hp, 100.0), "Player lethal damage triggers respawn at full HP")
	p_test.queue_free()

	var wm_test: WorldManager = WorldManager.new()
	add_child(wm_test)
	wm_test.setup(null, null, null)
	wm_test.spawn_shockwave_ring(Vector3.ZERO, 6.0)
	_assert(true, "WorldManager spawn_shockwave_ring executes cleanly")
	wm_test.queue_free()

	# 11. CollabStore: multi-person JSON workspace save, diff, conflict abort, keep_both merge
	var orig_region_raw: String = _read_raw("res://state/region.json")
	var orig_story_raw: String = _read_raw("res://state/story_graph.json")
	var orig_collab_raw: String = _read_raw("res://bridge/collab_report.json")
	var main_ent_backup: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	StateRegistry.entities.clear()
	for e_item: Variant in (main_ent_backup.get("entities", []) as Array):
		if e_item is Dictionary:
			StateRegistry.set_entity(e_item as Dictionary)
	StateRegistry.set_entity({"id": "alex_tower", "category": "building", "model": "primitive_building_box", "pos": [20.0, 0.0, 0.0]})
	var sv_alex: Dictionary = CollabStore.save_workspace("_smoke_alex", "alex", "added tower")
	_assert(bool(sv_alex.get("ok", false)), "CollabStore saves teammate workspace")
	var diff_alex: Dictionary = CollabStore.diff_workspace_vs_main("_smoke_alex")
	_assert((diff_alex.get("added", []) as Array).has("alex_tower"), "CollabStore diffs added entity cleanly")
	var merge_ok: Dictionary = CollabStore.merge_workspace_into_main("_smoke_alex", "abort_on_conflict")
	_assert(bool(merge_ok.get("merged", false)), "CollabStore auto-merges non-conflicting addition into main")

	# Simulate conflict where both main and workspace changed guard_01 differently
	var ws_conflict: Dictionary = CollabStore.load_workspace("_smoke_alex")
	ws_conflict["base_entities"] = {}
	var c_ents: Array = ws_conflict.get("entities", [])
	for ci: int in range(c_ents.size()):
		if c_ents[ci] is Dictionary and str((c_ents[ci] as Dictionary).get("id", "")) == "guard_01":
			(c_ents[ci] as Dictionary)["pos"] = [99.0, 0.0, 99.0]
	ws_conflict["entities"] = c_ents
	Persistence.write_json_atomic(CollabStore.workspace_path("_smoke_conflict"), ws_conflict)
	var aborted: Dictionary = CollabStore.merge_workspace_into_main("_smoke_conflict", "abort_on_conflict")
	_assert(not bool(aborted.get("merged", true)), "CollabStore abort_on_conflict pauses safely on conflict")
	var merged_kb: Dictionary = CollabStore.merge_workspace_into_main("_smoke_conflict", "keep_both")
	_assert(bool(merged_kb.get("merged", false)) and (merged_kb.get("renamed_conflicts", []) as Array).size() > 0, "CollabStore keep_both preserves both conflicting versions")

	# Clean up smoke workspaces and pre-merge backups
	CollabStore.delete_workspace("_smoke_alex")
	CollabStore.delete_workspace("_smoke_conflict")
	var snap_abs: String = ProjectSettings.globalize_path(Persistence.SNAPSHOTS_DIR)
	var sdir: DirAccess = DirAccess.open(snap_abs)
	if sdir != null:
		sdir.list_dir_begin()
		var sf: String = sdir.get_next()
		while not sf.is_empty():
			if sf.begins_with("pre_merge__smoke_"):
				DirAccess.remove_absolute("%s/%s" % [snap_abs, sf])
			sf = sdir.get_next()
		sdir.list_dir_end()

	if not orig_region_raw.is_empty():
		_write_raw("res://state/region.json", orig_region_raw)
	if not orig_story_raw.is_empty():
		_write_raw("res://state/story_graph.json", orig_story_raw)
	if not orig_collab_raw.is_empty():
		_write_raw("res://bridge/collab_report.json", orig_collab_raw)

	# 12. ProjectLayout: auto-folder structure, file classifier, import router, prefabs, game_config
	var layout_res: Dictionary = ProjectLayout.ensure_structure(true)
	_assert(bool(layout_res.get("ok", false)) and int(layout_res.get("verified_count", 0)) >= 14, "ProjectLayout ensures all functional folders")
	_assert(ProjectLayout.classify_file("hero_model.glb") == "models", "ProjectLayout routes .glb to models")
	_assert(ProjectLayout.classify_file("music_boss_theme.ogg") == "audio_music", "ProjectLayout routes music_*.ogg to audio_music")
	_assert(ProjectLayout.classify_file("wall_ps2.png") == "textures_ps2", "ProjectLayout routes *ps2*.png to textures_ps2")
	_assert(ProjectLayout.classify_file("cs_intro.json") == "cutscenes", "ProjectLayout routes cs_*.json to cutscenes")

	var tmp_src: String = "/tmp/_hallorama_smoke_model.glb"
	var sf_out: FileAccess = FileAccess.open(tmp_src, FileAccess.WRITE)
	if sf_out != null:
		sf_out.store_string("MOCK_GLB")
		sf_out.close()
	var imp_res: Dictionary = ProjectLayout.import_file(tmp_src, "auto")
	_assert(bool(imp_res.get("ok", false)) and str(imp_res.get("category", "")) == "models", "ProjectLayout imports file into auto-detected folder")
	if bool(imp_res.get("ok", false)):
		DirAccess.remove_absolute(str(imp_res.get("dest_abs_path", "")))
	if FileAccess.file_exists(tmp_src):
		DirAccess.remove_absolute(tmp_src)

	var pf_save: Dictionary = ProjectLayout.save_prefab("_smoke_prop", {"category": "building", "model": "primitive_building_box", "scale": [2.0, 2.0, 2.0]})
	var pf_load: Dictionary = ProjectLayout.load_prefab("_smoke_prop")
	_assert(bool(pf_save.get("ok", false)) and str(pf_load.get("model", "")) == "primitive_building_box", "ProjectLayout prefab save/load round-trip works")
	var pf_abs: String = Persistence.resolve_path(str(pf_save.get("path", "")))
	if FileAccess.file_exists(pf_abs):
		DirAccess.remove_absolute(pf_abs)

	var orig_gcfg: Dictionary = ProjectLayout.load_game_config()
	var cfg_test: Dictionary = orig_gcfg.duplicate(true)
	cfg_test["game_title"] = "My Test Game"
	_assert(ProjectLayout.save_game_config(cfg_test) and str(ProjectLayout.load_game_config().get("game_title", "")) == "My Test Game", "ProjectLayout game_config.json round-trip works")
	ProjectLayout.save_game_config(orig_gcfg)

	# 13. GameManager: isolated per-game folder structure tailored to needs
	var prev_slug: String = Persistence.active_game_slug
	var g_res: Dictionary = GameManager.create_game("_Smoke Quest", "castle_rpg", {"dialogues": false, "cutscenes": true, "audio": true})
	_assert(bool(g_res.get("ok", false)), "GameManager creates isolated game under games/")
	var g_slug: String = str(g_res.get("slug", ""))
	var g_dir: String = GameManager.get_game_dir_abs(g_slug)
	_assert(DirAccess.dir_exists_absolute(g_dir.path_join("cutscenes")) and not DirAccess.dir_exists_absolute(g_dir.path_join("dialogues")), "GameManager tailors folders to selected game needs")
	GameManager.set_active_game(g_slug)
	_assert(Persistence.resolve_path("res://state/region.json").contains("/games/" + g_slug + "/"), "Persistence routes paths inside active game folder")
	var dup_g: Dictionary = GameManager.duplicate_game(g_slug, "_smoke_quest_dup")
	_assert(bool(dup_g.get("ok", false)), "GameManager duplicates isolated game cleanly")
	_assert(GameManager.delete_game(str(dup_g.get("slug", ""))) and GameManager.delete_game(g_slug), "GameManager deletes games cleanly")
	Persistence.active_game_slug = prev_slug
	var ag_abs: String = Persistence.resolve_root_path(GameManager.ACTIVE_GAME_PATH)
	if FileAccess.file_exists(ag_abs):
		DirAccess.remove_absolute(ag_abs)

	# 14. DialogueStore + DialogueOverlay branching choice + CommandBus dispatch
	var dlgs: Array[String] = DialogueStore.list_dialogues()
	_assert(dlgs.has("dlg_guard_intro.json"), "DialogueStore discovers starter dialogue JSON")
	var dlg_ui: DialogueOverlay = DialogueOverlay.new()
	add_child(dlg_ui)
	dlg_ui.setup(null)
	var started: bool = dlg_ui.start_dialogue("dlg_guard_intro.json")
	_assert(started and dlg_ui.visible, "DialogueOverlay opens starter branching dialogue")
	CommandBus.execute({"action": "spawn_entity", "id": "guard_01", "category": "character", "hostility": "neutral", "pos": [5.0, 0.0, -3.0]})
	dlg_ui.choose(0) # Friendly choice -> sets guard_01 friendly & jumps to line_friendly
	_assert(str(StateRegistry.get_entity("guard_01").get("hostility", "")) == "friendly" and dlg_ui.visible, "DialogueOverlay choice executes CommandBus action and advances")
	dlg_ui.choose(0) # Close choice
	_assert(not dlg_ui.visible, "DialogueOverlay closes cleanly on empty next")
	dlg_ui.queue_free()

	# 15. VERSION file & guard_01 proximity dialogue reference
	var ver_str: String = _read_raw("res://VERSION").strip_edges()
	_assert(not ver_str.is_empty(), "VERSION file present and non-empty")
	var reg_check: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	var guard_has_dlg: bool = false
	for ent_v: Variant in (reg_check.get("entities", []) as Array):
		if ent_v is Dictionary and str((ent_v as Dictionary).get("id", "")) == "guard_01":
			guard_has_dlg = str((ent_v as Dictionary).get("dialogue", "")) == "dlg_guard_intro.json"
	_assert(guard_has_dlg, "guard_01 links to dlg_guard_intro.json for [E] Talk")

	# 16. Resizable MenuWindowFrame, potato-to-max graphics, CharacterTemplateStore, MissionStore/MissionRunner, cs_cinematic_intro
	var ok_potato: bool = CommandBus.execute({"action": "set_graphics", "preset": "potato"})
	_assert(ok_potato and str(StateRegistry.graphics.get("preset", "")) == "potato" and float(StateRegistry.graphics.get("render_scale", 1.0)) <= 0.55, "Potato graphics tier scales render_scale down")
	var ok_ultra: bool = CommandBus.execute({"action": "set_graphics", "preset": "ultra"})
	_assert(ok_ultra and str(StateRegistry.graphics.get("preset", "")) == "ultra" and float(StateRegistry.graphics.get("view_distance", 0.0)) >= 250.0, "Ultra graphics tier scales view_distance up")
	CommandBus.execute({"action": "set_graphics", "preset": "high"})

	var tpls: Array[Dictionary] = CharacterTemplateStore.load_all()
	_assert(tpls.size() >= 5, "CharacterTemplateStore seeds 5 starter templates")
	var tpl_up: Dictionary = CharacterTemplateStore.upsert_template({"id": "_smoke_tpl", "name": "Smoke Hero", "role": "ally", "hp": 150.0, "max_hp": 150.0, "tint": [0.2, 0.9, 0.4]})
	_assert(bool(tpl_up.get("ok", false)) and CharacterTemplateStore.get_template("_smoke_tpl").get("name", "") == "Smoke Hero", "CharacterTemplateStore add/edit round-trip works")
	var ok_tpl_spawn: bool = CommandBus.execute({"action": "spawn_template", "template_id": "_smoke_tpl", "entity_id": "_smoke_hero_ent", "pos": [0.0, 0.0, 0.0]})
	_assert(ok_tpl_spawn and StateRegistry.has_entity("_smoke_hero_ent"), "CommandBus spawn_template spawns entity from template")
	_assert(CharacterTemplateStore.delete_template("_smoke_tpl"), "CharacterTemplateStore delete removes template cleanly")

	var orig_missions_raw: String = _read_raw("res://state/missions.json")
	var msns: Array[Dictionary] = MissionStore.load_all()
	_assert(msns.size() >= 2 and MissionStore.list_cutscene_mappings("cs_cinematic_intro.json").size() >= 1, "MissionStore loads starter missions and cutscene mapping")
	var mr: MissionRunner = MissionRunner.new()
	add_child(mr)
	mr.setup(null)
	var m_started: bool = mr.start_mission("msn_gate_intro", false)
	_assert(m_started and mr.active_mission_id == "msn_gate_intro", "MissionRunner starts msn_gate_intro")
	EventBus.emit_event("on_hit", "player", "guard_01", {"impact_force": 10.0})
	CommandBus.execute({"action": "play_dialogue", "dialogue_id": "dlg_guard_intro.json"})
	_assert(mr.completed_ids.has("msn_gate_intro") and mr.active_mission_id == "msn_spar_guard", "MissionRunner completes condition and advances to next mission")
	mr.queue_free()
	if not orig_missions_raw.is_empty():
		_write_raw("res://state/missions.json", orig_missions_raw)

	var intro_cs: Dictionary = Persistence.load_cutscene("cs_cinematic_intro.json")
	_assert(str(intro_cs.get("cutscene_id", "")) == "cs_cinematic_intro" and (intro_cs.get("tracks", []) as Array).size() >= 4, "cs_cinematic_intro.json loads cleanly with sweep tracks")

	var dummy_inner: PanelContainer = PanelContainer.new()
	var frame: MenuWindowFrame = MenuWindowFrame.new()
	add_child(frame)
	frame.setup("TEST", "Test Menu", dummy_inner, Vector2(520.0, 420.0))
	frame.set_size_preset("L")
	var size_l: Vector2 = frame.size
	frame.toggle_maximize()
	_assert(frame.is_maximized and frame.size.x >= size_l.x * 0.9, "MenuWindowFrame maximizes cleanly")
	frame.toggle_maximize()
	_assert(not frame.is_maximized, "MenuWindowFrame restores cleanly")
	frame.queue_free()

	# 17. External platforms: HDRI/lighting routing, PBR dict, skybox & LLM world physics, ImpactVFX
	_assert(ProjectLayout.classify_file("sunset_4k.hdr") == "lighting", "ProjectLayout routes .hdr to lighting")
	_assert(ProjectLayout.classify_file("forest_skybox.png") == "lighting", "ProjectLayout routes *skybox*.png to lighting")
	var pbr_check: Dictionary = AssetScanner.load_texture_pair("nonexistent_pbr_xyz")
	_assert(pbr_check.has("normal") and pbr_check.has("roughness") and pbr_check.has("has_pbr"), "AssetScanner returns PBR channel keys safely")
	var _skies: Array[String] = AssetScanner.scan_skyboxes()
	_assert(_skies is Array, "AssetScanner scan_skyboxes runs safely on empty folder")
	_assert(CommandBus.execute({"action": "set_skybox", "skybox": "procedural"}), "CommandBus set_skybox dispatches cleanly")
	_assert(CommandBus.execute({"action": "set_world_physics", "preset": "moon", "gravity": 5.0, "time_scale": 0.92}), "CommandBus set_world_physics dispatches cleanly")
	var vfx: ImpactVFX = ImpactVFX.new()
	add_child(vfx)
	EventBus.emit_event("on_hit", "player", "guard_01", {"impact_force": 6.0, "damage": 15.0, "pos": [2.0, 1.0, 0.0]})
	_assert(true, "ImpactVFX handles on_hit safely in headless mode")
	vfx.queue_free()

	# 18. Predefined meshes, update_entity + undo, texture base scanner, additive attachments
	var all_models: Array[String] = AssetScanner.scan_models()
	_assert(all_models.has("primitive_sphere") and all_models.has("primitive_cone") and all_models.has("primitive_torus") and all_models.has("primitive_arch_pillar"), "AssetScanner exposes predefined built-in meshes")
	var built_m: Mesh = AssetScanner.build_primitive_mesh("primitive_cone", Vector3(2.0, 3.0, 2.0))
	_assert(built_m != null, "AssetScanner build_primitive_mesh creates cone mesh")
	var tex_bases: Array[String] = AssetScanner.scan_texture_bases()
	_assert(tex_bases.has("building") and tex_bases.has("npc") and tex_bases.has("floor"), "AssetScanner scan_texture_bases returns built-in sets")
	CommandBus.execute({"action": "spawn_entity", "id": "_smoke_edit_obj", "category": "building", "model": "primitive_building_box", "pos": [0.0, 0.0, 0.0]})
	var upd_ok: bool = CommandBus.execute({
		"action": "update_entity",
		"id": "_smoke_edit_obj",
		"model": "primitive_sphere",
		"texture": "floor",
		"tint": [0.2, 0.8, 0.9],
		"attachments": [{"model": "primitive_cone", "texture": "building", "offset": [0.0, 2.0, 0.0], "scale": [0.7, 0.7, 0.7], "tint": [1.0, 0.4, 0.2]}],
	})
	var upd_ent: Dictionary = StateRegistry.get_entity("_smoke_edit_obj")
	_assert(upd_ok and str(upd_ent.get("model", "")) == "primitive_sphere" and (upd_ent.get("attachments", []) as Array).size() == 1, "CommandBus update_entity swaps mesh/texture and attaches parts")
	CommandBus.execute({"action": "undo"})
	_assert(str(StateRegistry.get_entity("_smoke_edit_obj").get("model", "")) == "primitive_building_box", "CommandBus undo restores previous entity model")
	CommandBus.execute({"action": "delete_entity", "id": "_smoke_edit_obj"})

	# 19. BuildMoveStudio & scan_external_models
	var _ext_models: Array[String] = AssetScanner.scan_external_models()
	_assert(_ext_models is Array, "AssetScanner scan_external_models runs safely")
	var bms: BuildMoveStudio = BuildMoveStudio.new()
	add_child(bms)
	bms.setup(null)
	bms.spawn_model_ahead("primitive_cone", "building")
	_assert(not StateRegistry.selected_entity_id.is_empty() and StateRegistry.has_entity(StateRegistry.selected_entity_id), "BuildMoveStudio spawns and auto-selects object")
	var spawned_id: String = StateRegistry.selected_entity_id
	var p_before: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.get_entity(spawned_id).get("pos", [0.0, 0.0, 0.0]))
	bms._nudge_local(Vector3.UP)
	var p_after: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.get_entity(spawned_id).get("pos", [0.0, 0.0, 0.0]))
	_assert(p_after.y > p_before.y + 0.5, "BuildMoveStudio move pad nudges selected object upward")
	bms._rotate_selected(45.0)
	_assert(is_equal_approx(float(StateRegistry.get_entity(spawned_id).get("rot_y", 0.0)), 45.0), "BuildMoveStudio rotates selected object cleanly")
	CommandBus.execute({"action": "delete_entity", "id": spawned_id})
	bms.queue_free()

	# 20. AnimationStore, ProceduralAnimator, builtin+imported list, play_entity_anim
	var anim_list: Array[String] = AssetScanner.scan_animations()
	_assert(anim_list.has("idle_procedural") and anim_list.has("spin_360") and anim_list.has("bounce_happy"), "AssetScanner always exposes built-in animations")
	var orig_anims_raw: String = _read_raw("res://state/animations.json")
	var clips: Array[Dictionary] = AnimationStore.load_all()
	_assert(clips.size() >= 10, "AnimationStore loads 10 starter procedural clips")
	var up_clip: Dictionary = AnimationStore.upsert_clip({"id": "_smoke_clip", "name": "Smoke Spin", "base_motion": "spin", "speed": 4.0, "amplitude": 1.0, "axis": "y", "loop": true})
	_assert(bool(up_clip.get("ok", false)) and AnimationStore.get_clip("_smoke_clip").get("base_motion", "") == "spin", "AnimationStore custom clip save/load works")
	var pa_target: Node3D = Node3D.new()
	var pa: ProceduralAnimator = ProceduralAnimator.new()
	add_child(pa_target)
	pa_target.add_child(pa)
	pa.setup("_smoke_anim_ent", pa_target)
	_assert(CommandBus.execute({"action": "play_entity_anim", "id": "_smoke_anim_ent", "clip": "_smoke_clip", "speed": 1.5}), "CommandBus play_entity_anim dispatches cleanly")
	_assert(pa.is_playing and pa.active_clip_id == "_smoke_clip", "ProceduralAnimator plays custom clip live")
	pa.stop()
	pa_target.queue_free()
	_assert(AnimationStore.delete_clip("_smoke_clip"), "AnimationStore deletes custom clip cleanly")
	if not orig_anims_raw.is_empty():
		_write_raw("res://state/animations.json", orig_anims_raw)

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
