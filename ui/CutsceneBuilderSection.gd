class_name CutsceneBuilderSection
extends VBoxContainer

signal cutscenes_changed()

var _cinema_runner: CinemaRunner = null
var _camera_rig: CameraRig = null
var _files: Array[String] = []
var _active_file: String = ""
var _active_data: Dictionary = {"cutscene_id": "cs_new", "duration": 6.0, "tracks": []}

var _list: ItemList = null
var _track_list: ItemList = null
var _new_name_edit: LineEdit = null
var _dur_spin: SpinBox = null
var _actor_opt: OptionButton = null
var _clip_opt: OptionButton = null
var _dlg_opt: OptionButton = null
var _audio_opt: OptionButton = null
var _evt_action_opt: OptionButton = null
var _evt_target_edit: LineEdit = null
var _t_start_spin: SpinBox = null
var _t_end_spin: SpinBox = null
var _shake_spin: SpinBox = null
var _map_mission_opt: OptionButton = null
var _map_slot_opt: OptionButton = null
var _mapped_lbl: Label = null
var _status_lbl: Label = null

func setup(cinema_runner: CinemaRunner, camera_rig: CameraRig) -> void:
	_cinema_runner = cinema_runner
	_camera_rig = camera_rig
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	refresh_all()

func select_cutscene(fname: String) -> void:
	_active_file = fname
	refresh_all()

func _build_ui() -> void:
	var top_row: HBoxContainer = HBoxContainer.new()
	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "new cutscene id (e.g. cs_boss_reveal)"
	_new_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_new_name_edit)

	var btn_new: Button = Button.new()
	btn_new.text = "+ New"
	btn_new.pressed.connect(_on_create_cutscene)
	top_row.add_child(btn_new)

	var btn_dup: Button = Button.new()
	btn_dup.text = "Duplicate"
	btn_dup.pressed.connect(_on_duplicate_cutscene)
	top_row.add_child(btn_dup)

	var btn_del: Button = Button.new()
	btn_del.text = "Delete"
	btn_del.pressed.connect(_on_delete_cutscene)
	top_row.add_child(btn_del)

	var btn_play: Button = Button.new()
	btn_play.text = "Play Live"
	btn_play.pressed.connect(func() -> void:
		if not _active_file.is_empty():
			CommandBus.execute({"action": "play_cutscene", "cutscene_id": _active_file})
	)
	top_row.add_child(btn_play)

	var btn_stop: Button = Button.new()
	btn_stop.text = "Stop"
	btn_stop.pressed.connect(func() -> void:
		if _cinema_runner != null:
			_cinema_runner.stop_cutscene()
	)
	top_row.add_child(btn_stop)
	add_child(top_row)

	var split: HSplitContainer = HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(220.0, 260.0)
	var cs_lbl: Label = Label.new()
	cs_lbl.text = "Cutscenes (cutscenes/*.json):"
	left.add_child(cs_lbl)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_cutscene_selected)
	left.add_child(_list)

	_mapped_lbl = Label.new()
	_mapped_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_mapped_lbl.text = "Mapped to: (none)"
	left.add_child(_mapped_lbl)

	var map_box: HBoxContainer = HBoxContainer.new()
	_map_mission_opt = OptionButton.new()
	_map_mission_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_box.add_child(_map_mission_opt)
	_map_slot_opt = OptionButton.new()
	_map_slot_opt.add_item("intro_cutscene")
	_map_slot_opt.add_item("outro_cutscene")
	map_box.add_child(_map_slot_opt)
	var btn_map: Button = Button.new()
	btn_map.text = "Map"
	btn_map.pressed.connect(_on_map_to_mission)
	map_box.add_child(btn_map)
	left.add_child(map_box)
	split.add_child(left)

	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	split.add_child(right)

	var timing_row: HBoxContainer = HBoxContainer.new()
	var dur_lbl: Label = Label.new()
	dur_lbl.text = "Duration(s):"
	timing_row.add_child(dur_lbl)
	_dur_spin = _spin(0.5, 120.0, 0.5, 6.0)
	timing_row.add_child(_dur_spin)

	var ts_lbl: Label = Label.new()
	ts_lbl.text = "Start:"
	timing_row.add_child(ts_lbl)
	_t_start_spin = _spin(0.0, 120.0, 0.25, 0.0)
	timing_row.add_child(_t_start_spin)

	var te_lbl: Label = Label.new()
	te_lbl.text = "End:"
	timing_row.add_child(te_lbl)
	_t_end_spin = _spin(0.25, 120.0, 0.25, 3.0)
	timing_row.add_child(_t_end_spin)

	var sk_lbl: Label = Label.new()
	sk_lbl.text = "Shake:"
	timing_row.add_child(sk_lbl)
	_shake_spin = _spin(0.0, 0.5, 0.02, 0.0)
	timing_row.add_child(_shake_spin)
	right.add_child(timing_row)

	# 1-Click Cinematic Shot Presets
	var cine_row: HBoxContainer = HBoxContainer.new()
	var p1: Button = Button.new()
	p1.text = "+ Dramatic Orbit"
	p1.pressed.connect(func() -> void: _add_cine_preset("orbit"))
	cine_row.add_child(p1)
	var p2: Button = Button.new()
	p2.text = "+ Hero Low-Angle"
	p2.pressed.connect(func() -> void: _add_cine_preset("hero"))
	cine_row.add_child(p2)
	var p3: Button = Button.new()
	p3.text = "+ Slow Push-In"
	p3.pressed.connect(func() -> void: _add_cine_preset("push"))
	cine_row.add_child(p3)
	var p_cap: Button = Button.new()
	p_cap.text = "+ Capture Cam"
	p_cap.pressed.connect(_add_camera_capture)
	cine_row.add_child(p_cap)
	right.add_child(cine_row)

	# Track Adders
	var add1: HBoxContainer = HBoxContainer.new()
	_actor_opt = OptionButton.new()
	_actor_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add1.add_child(_actor_opt)
	_clip_opt = OptionButton.new()
	_clip_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add1.add_child(_clip_opt)
	var btn_anim: Button = Button.new()
	btn_anim.text = "+ Anim"
	btn_anim.pressed.connect(_add_anim_track)
	add1.add_child(btn_anim)
	right.add_child(add1)

	var add2: HBoxContainer = HBoxContainer.new()
	_dlg_opt = OptionButton.new()
	_dlg_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add2.add_child(_dlg_opt)
	var btn_dlg: Button = Button.new()
	btn_dlg.text = "+ Dialogue"
	btn_dlg.pressed.connect(_add_dialogue_track)
	add2.add_child(btn_dlg)

	_audio_opt = OptionButton.new()
	_audio_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add2.add_child(_audio_opt)
	var btn_aud: Button = Button.new()
	btn_aud.text = "+ Audio"
	btn_aud.pressed.connect(_add_audio_track)
	add2.add_child(btn_aud)
	right.add_child(add2)

	var add3: HBoxContainer = HBoxContainer.new()
	_evt_action_opt = OptionButton.new()
	for act: String in ["set_hostility", "trigger_groundbreak", "set_graphics", "spawn_template", "play_dialogue"]:
		_evt_action_opt.add_item(act)
	add3.add_child(_evt_action_opt)
	_evt_target_edit = LineEdit.new()
	_evt_target_edit.placeholder_text = "arg (e.g. hostile / ps2 / tpl_royal_knight)"
	_evt_target_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add3.add_child(_evt_target_edit)
	var btn_evt: Button = Button.new()
	btn_evt.text = "+ Event"
	btn_evt.pressed.connect(_add_event_track)
	add3.add_child(btn_evt)
	right.add_child(add3)

	_track_list = ItemList.new()
	_track_list.custom_minimum_size = Vector2(0.0, 150.0)
	_track_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_track_list)

	var tr_btns: HBoxContainer = HBoxContainer.new()
	var btn_rm_tr: Button = Button.new()
	btn_rm_tr.text = "Remove Selected Track"
	btn_rm_tr.pressed.connect(_remove_selected_track)
	tr_btns.add_child(btn_rm_tr)

	var btn_save: Button = Button.new()
	btn_save.text = "Save Cutscene JSON"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.pressed.connect(_save_active)
	tr_btns.add_child(btn_save)
	right.add_child(tr_btns)

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_lbl.text = "Build live camera sweeps, animations, dialogue, audio, and map them to missions!"
	add_child(_status_lbl)

func refresh_all() -> void:
	_files = Persistence.list_cutscenes()
	_list.clear()
	var sel_idx: int = -1
	for i: int in range(_files.size()):
		_list.add_item(_files[i])
		if _files[i] == _active_file:
			sel_idx = i
	_actor_opt.clear()
	for e: Dictionary in StateRegistry.get_entity_list():
		if str(e.get("category", "")) == "character":
			_actor_opt.add_item(str(e.get("id", "")))
	if _actor_opt.item_count == 0:
		_actor_opt.add_item("guard_01")
	_clip_opt.clear()
	for c: String in AssetScanner.scan_animations():
		_clip_opt.add_item(c)
	_dlg_opt.clear()
	for d: String in DialogueStore.list_dialogues():
		_dlg_opt.add_item(d)
	_audio_opt.clear()
	for a: String in AssetScanner.scan_audio():
		_audio_opt.add_item(a)
	if _audio_opt.item_count == 0:
		_audio_opt.add_item("(no audio files)")
	_map_mission_opt.clear()
	for m: Dictionary in MissionStore.load_all():
		_map_mission_opt.add_item(str(m.get("id", "")))

	if sel_idx >= 0:
		_list.select(sel_idx)
		_load_file(_files[sel_idx])
	elif not _files.is_empty():
		_list.select(0)
		_load_file(_files[0])

func _load_file(fname: String) -> void:
	_active_file = fname
	var data: Dictionary = Persistence.load_cutscene(fname)
	if data.is_empty():
		data = {"cutscene_id": fname.trim_suffix(".json"), "duration": 6.0, "tracks": []}
	_active_data = data
	_dur_spin.value = float(_active_data.get("duration", 6.0))
	_refresh_tracks_ui()
	_refresh_mapped_label()

func _refresh_mapped_label() -> void:
	var mapped: Array[String] = MissionStore.list_cutscene_mappings(_active_file)
	_mapped_lbl.text = "Mapped to: %s" % (", ".join(mapped) if not mapped.is_empty() else "(none)")

func _refresh_tracks_ui() -> void:
	_track_list.clear()
	var tracks: Variant = _active_data.get("tracks", [])
	if not (tracks is Array):
		return
	for i: int in range((tracks as Array).size()):
		var tr: Dictionary = (tracks as Array)[i] as Dictionary if (tracks as Array)[i] is Dictionary else {}
		var tt: String = str(tr.get("type", "unknown")).to_upper()
		var ts: float = float(tr.get("t_start", 0.0))
		var detail: String = ""
		match tt:
			"CAMERA":
				detail = "%.1f-%.1fs look=%s fov=%.0f->%.0f" % [ts, float(tr.get("t_end", ts + 2.0)), str(tr.get("look_at", "")), float(tr.get("fov", 55.0)), float(tr.get("fov_end", tr.get("fov", 55.0)))]
			"ANIMATION":
				detail = "%.1fs actor=%s clip=%s" % [ts, str(tr.get("actor_id", "")), str(tr.get("clip", ""))]
			"DIALOGUE":
				detail = "%.1fs file=%s" % [ts, str(tr.get("file", ""))]
			"AUDIO":
				detail = "%.1fs file=%s" % [ts, str(tr.get("file", ""))]
			"EVENT":
				var cmd: Dictionary = tr.get("command", {}) as Dictionary if tr.get("command", {}) is Dictionary else {}
				detail = "%.1fs action=%s" % [ts, str(cmd.get("action", ""))]
		_track_list.add_item("#%d [%s] %s" % [i + 1, tt, detail])

func _add_track(tr: Dictionary) -> void:
	var tracks: Array = _active_data.get("tracks", []) if _active_data.get("tracks", []) is Array else []
	tracks.append(tr)
	_active_data["tracks"] = tracks
	_dur_spin.value = maxf(_dur_spin.value, float(tr.get("t_end", tr.get("t_start", 0.0))))
	_active_data["duration"] = _dur_spin.value
	_refresh_tracks_ui()

func _add_cine_preset(kind: String) -> void:
	var actor: String = _actor_opt.get_item_text(_actor_opt.selected) if _actor_opt.item_count > 0 else "guard_01"
	var ts: float = _t_start_spin.value
	var te: float = maxf(_t_end_spin.value, ts + 1.5)
	var shake: float = _shake_spin.value
	match kind:
		"orbit":
			_add_track({"type": "camera", "t_start": ts, "t_end": te, "pos": [0.0, 3.0, 8.0], "pos_end": [12.0, 4.2, 2.0], "look_at": actor, "fov": 58.0, "fov_end": 48.0, "smooth": true, "shake": shake})
		"hero":
			_add_track({"type": "camera", "t_start": ts, "t_end": te, "pos": [2.2, 1.0, 2.0], "pos_end": [1.8, 1.4, 0.5], "look_at": actor, "fov": 46.0, "fov_end": 40.0, "smooth": true, "shake": shake})
		"push":
			_add_track({"type": "camera", "t_start": ts, "t_end": te, "pos": [6.0, 2.8, 6.0], "pos_end": [6.0, 1.8, -0.5], "look_at": actor, "fov": 62.0, "fov_end": 44.0, "smooth": true, "shake": shake})
	_save_active()
	_status_lbl.text = "Added '%s' cinematic camera sweep on %s." % [kind, actor]

func _add_camera_capture() -> void:
	var snap: Dictionary = _camera_rig.capture_snapshot() if _camera_rig != null else {"pos": [2.0, 2.5, 6.0], "fov": 55.0}
	var actor: String = _actor_opt.get_item_text(_actor_opt.selected) if _actor_opt.item_count > 0 else "guard_01"
	_add_track({"type": "camera", "t_start": _t_start_spin.value, "t_end": maxf(_t_end_spin.value, _t_start_spin.value + 1.0), "pos": snap["pos"], "pos_end": snap["pos"], "look_at": actor, "fov": snap["fov"], "fov_end": snap["fov"], "smooth": true, "shake": _shake_spin.value})
	_status_lbl.text = "Captured camera keyframe (remember to Save)."

func _add_anim_track() -> void:
	var actor: String = _actor_opt.get_item_text(_actor_opt.selected) if _actor_opt.item_count > 0 else "guard_01"
	var clip: String = _clip_opt.get_item_text(_clip_opt.selected) if _clip_opt.item_count > 0 else "patrol_bob"
	_add_track({"type": "animation", "t_start": _t_start_spin.value, "actor_id": actor, "clip": clip, "speed": 1.0})

func _add_dialogue_track() -> void:
	if _dlg_opt.item_count == 0:
		return
	_add_track({"type": "dialogue", "t_start": _t_start_spin.value, "file": _dlg_opt.get_item_text(_dlg_opt.selected)})

func _add_audio_track() -> void:
	if _audio_opt.item_count == 0:
		return
	var af: String = _audio_opt.get_item_text(_audio_opt.selected)
	if af.begins_with("("):
		return
	_add_track({"type": "audio", "t_start": _t_start_spin.value, "file": af, "volume_db": 0.0})

func _add_event_track() -> void:
	var act: String = _evt_action_opt.get_item_text(_evt_action_opt.selected)
	var arg: String = _evt_target_edit.text.strip_edges()
	var actor: String = _actor_opt.get_item_text(_actor_opt.selected) if _actor_opt.item_count > 0 else "guard_01"
	var cmd: Dictionary = {"action": act}
	match act:
		"set_hostility":
			cmd["id"] = actor
			cmd["state"] = arg if not arg.is_empty() else "hostile"
		"trigger_groundbreak":
			cmd["radius"] = 10.0
			cmd["force"] = 24.0
		"set_graphics":
			cmd["preset"] = arg if not arg.is_empty() else "ps2"
		"spawn_template":
			cmd["template_id"] = arg if not arg.is_empty() else "tpl_royal_knight"
		"play_dialogue":
			cmd["dialogue_id"] = arg if not arg.is_empty() else "dlg_guard_intro.json"
	_add_track({"type": "event", "t_start": _t_start_spin.value, "command": cmd})

func _remove_selected_track() -> void:
	var sel: PackedInt32Array = _track_list.get_selected_items()
	if sel.is_empty():
		return
	var tracks: Array = _active_data.get("tracks", []) if _active_data.get("tracks", []) is Array else []
	if sel[0] >= 0 and sel[0] < tracks.size():
		tracks.remove_at(sel[0])
		_active_data["tracks"] = tracks
		_refresh_tracks_ui()

func _on_create_cutscene() -> void:
	var raw: String = _new_name_edit.text.strip_edges()
	var cid: String = MissionStore.slugify(raw) if not raw.is_empty() else "cs_%d" % (int(Time.get_unix_time_from_system()) % 1000)
	if not cid.begins_with("cs_"):
		cid = "cs_" + cid
	var fname: String = cid + ".json"
	var data: Dictionary = {"cutscene_id": cid, "duration": 6.0, "tracks": []}
	if Persistence.save_cutscene(fname, data):
		_new_name_edit.text = ""
		_active_file = fname
		refresh_all()
		cutscenes_changed.emit()
		_status_lbl.text = "Created %s" % fname

func _on_duplicate_cutscene() -> void:
	if _active_file.is_empty():
		return
	var cid: String = _active_file.trim_suffix(".json") + "_copy"
	var copy: Dictionary = _active_data.duplicate(true)
	copy["cutscene_id"] = cid
	var fname: String = cid + ".json"
	if Persistence.save_cutscene(fname, copy):
		_active_file = fname
		refresh_all()
		cutscenes_changed.emit()
		_status_lbl.text = "Duplicated -> %s" % fname

func _on_delete_cutscene() -> void:
	if _active_file.is_empty():
		return
	var abs_p: String = Persistence.resolve_path("%s/%s" % [Persistence.CUTSCENES_DIR, _active_file])
	if FileAccess.file_exists(abs_p):
		DirAccess.remove_absolute(abs_p)
		_status_lbl.text = "Deleted %s" % _active_file
		_active_file = ""
		refresh_all()
		cutscenes_changed.emit()

func _on_map_to_mission() -> void:
	if _active_file.is_empty() or _map_mission_opt.item_count == 0:
		return
	var mid: String = _map_mission_opt.get_item_text(_map_mission_opt.selected)
	var slot: String = _map_slot_opt.get_item_text(_map_slot_opt.selected)
	if MissionStore.map_cutscene(mid, slot, _active_file):
		CommandBus.missions_updated.emit()
		_refresh_mapped_label()
		cutscenes_changed.emit()
		_status_lbl.text = "Mapped %s -> %s (%s)" % [_active_file, mid, slot]

func _save_active() -> void:
	if _active_file.is_empty():
		return
	_active_data["duration"] = _dur_spin.value
	if Persistence.save_cutscene(_active_file, _active_data):
		if _cinema_runner != null:
			_cinema_runner.load_cutscene(_active_file)
		cutscenes_changed.emit()
		_status_lbl.text = "Saved %s (%d tracks)" % [_active_file, (_active_data.get("tracks", []) as Array).size()]

func _on_cutscene_selected(idx: int) -> void:
	if idx >= 0 and idx < _files.size():
		_load_file(_files[idx])

func _spin(lo: float, hi: float, st: float, val: float) -> SpinBox:
	var s: SpinBox = SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = val
	return s
