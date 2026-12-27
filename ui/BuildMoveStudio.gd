class_name BuildMoveStudio
extends PanelContainer

signal close_requested()
signal assets_changed(msg: String)

var _camera_rig: CameraRig = null
var _step_size: float = 1.0
var _step_btns: Dictionary = {}
var _selected_lbl: Label = null
var _status_lbl: Label = null
var _entity_opt: OptionButton = null
var _tex_opt: OptionButton = null
var _my_models_row: HFlowContainer = null
var _file_dialog: FileDialog = null
var _syncing: bool = false
var _compact: bool = false
var _body_row: HBoxContainer = null

func setup(camera_rig: CameraRig) -> void:
	_camera_rig = camera_rig
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 12.0
	offset_right = -12.0
	offset_top = -238.0
	offset_bottom = -46.0
	UITheme.style_panel(self, Color(0.24, 0.88, 0.64, 0.96))
	_build_ui()
	_build_file_dialog()
	CommandBus.entity_spawned.connect(func(_d: Dictionary) -> void: refresh_all())
	CommandBus.entity_updated.connect(func(_id: String, _d: Dictionary) -> void: refresh_selected_label())
	CommandBus.entity_deleted.connect(func(_id: String) -> void: refresh_all())
	refresh_all()

func _build_ui() -> void:
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	add_child(root)

	# Clean header bar
	var hdr: HBoxContainer = HBoxContainer.new()
	var title: Label = Label.new()
	title.text = "EASY BUILD & MOVE STUDIO (B)  —  1. Add  →  2. Pick (or click in world)  →  3. Move!"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_status_lbl = Label.new()
	_status_lbl.text = "Ready"
	_status_lbl.modulate = Color(0.75, 0.98, 0.84)
	hdr.add_child(_status_lbl)

	var btn_min: Button = Button.new()
	btn_min.text = "—"
	btn_min.tooltip_text = "Collapse / Expand bar"
	btn_min.pressed.connect(func() -> void:
		_compact = not _compact
		if _body_row != null:
			_body_row.visible = not _compact
		offset_top = -90.0 if _compact else -238.0
	)
	hdr.add_child(btn_min)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.pressed.connect(func() -> void: close_requested.emit())
	hdr.add_child(btn_close)
	root.add_child(hdr)

	_body_row = HBoxContainer.new()
	_body_row.add_theme_constant_override("separation", 10)
	_body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body_row)

	# === CARD 1: ADD MY STUFF (GREEN) ===
	var card_add: PanelContainer = _make_card(Color(0.22, 0.86, 0.54, 0.9), 1.35)
	var add_v: VBoxContainer = VBoxContainer.new()
	add_v.add_theme_constant_override("separation", 5)
	card_add.add_child(add_v)

	var btn_import: Button = Button.new()
	btn_import.text = "+ ADD FROM MY PC  (.glb / texture / sky / sound)"
	btn_import.custom_minimum_size = Vector2(0.0, 38.0)
	btn_import.pressed.connect(open_import_picker)
	add_v.add_child(btn_import)

	var my_lbl: Label = Label.new()
	my_lbl.text = "Click to spawn right in front of you (or drag-drop onto window):"
	my_lbl.modulate = Color(0.84, 0.94, 0.88)
	add_v.add_child(my_lbl)

	var scroll_m: ScrollContainer = ScrollContainer.new()
	scroll_m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_m.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_my_models_row = HFlowContainer.new()
	_my_models_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_my_models_row.add_theme_constant_override("h_separation", 4)
	_my_models_row.add_theme_constant_override("v_separation", 4)
	scroll_m.add_child(_my_models_row)
	add_v.add_child(scroll_m)
	_body_row.add_child(card_add)

	# === CARD 2: SELECTED OBJECT (BLUE) ===
	var card_sel: PanelContainer = _make_card(Color(0.28, 0.68, 0.98, 0.9), 1.0)
	var sel_v: VBoxContainer = VBoxContainer.new()
	sel_v.add_theme_constant_override("separation", 5)
	card_sel.add_child(sel_v)

	_selected_lbl = Label.new()
	_selected_lbl.text = "2. MOVING: (nothing)"
	_selected_lbl.modulate = Color(0.75, 0.92, 1.0)
	sel_v.add_child(_selected_lbl)

	var pick_row: HBoxContainer = HBoxContainer.new()
	var btn_prev: Button = Button.new()
	btn_prev.text = "◀"
	btn_prev.pressed.connect(func() -> void: _cycle_entity(-1))
	pick_row.add_child(btn_prev)

	_entity_opt = OptionButton.new()
	_entity_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entity_opt.item_selected.connect(func(idx: int) -> void:
		if _syncing or idx < 0:
			return
		var eid: String = _entity_opt.get_item_text(idx)
		StateRegistry.selected_entity_id = eid
		refresh_selected_label()
		_say("Selected %s" % eid)
	)
	pick_row.add_child(_entity_opt)

	var btn_next: Button = Button.new()
	btn_next.text = "▶"
	btn_next.pressed.connect(func() -> void: _cycle_entity(1))
	pick_row.add_child(btn_next)
	sel_v.add_child(pick_row)

	var tex_row: HBoxContainer = HBoxContainer.new()
	_tex_opt = OptionButton.new()
	_tex_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tex_row.add_child(_tex_opt)
	var btn_paint: Button = Button.new()
	btn_paint.text = "Paint Tex"
	btn_paint.pressed.connect(_on_paint_texture)
	tex_row.add_child(btn_paint)
	sel_v.add_child(tex_row)

	var q_row: HBoxContainer = HBoxContainer.new()
	var b_here: Button = Button.new()
	b_here.text = "Bring Here"
	b_here.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_here.pressed.connect(_bring_here)
	q_row.add_child(b_here)

	var b_dup: Button = Button.new()
	b_dup.text = "Copy"
	b_dup.pressed.connect(_duplicate_selected)
	q_row.add_child(b_dup)

	var b_undo: Button = Button.new()
	b_undo.text = "Undo"
	b_undo.pressed.connect(func() -> void:
		if CommandBus.execute({"action": "undo"}):
			_say("Undid last action!")
			refresh_all()
	)
	q_row.add_child(b_undo)

	var b_del: Button = Button.new()
	b_del.text = "Delete"
	b_del.modulate = Color(1.0, 0.58, 0.58)
	b_del.pressed.connect(_delete_selected)
	q_row.add_child(b_del)
	sel_v.add_child(q_row)
	_body_row.add_child(card_sel)

	# === CARD 3: BIG MOVE & TURN PAD (AMBER) ===
	var card_mv: PanelContainer = _make_card(Color(0.98, 0.78, 0.28, 0.9), 1.25)
	var mv_v: VBoxContainer = VBoxContainer.new()
	mv_v.add_theme_constant_override("separation", 4)
	card_mv.add_child(mv_v)

	var step_row: HBoxContainer = HBoxContainer.new()
	var s_lbl: Label = Label.new()
	s_lbl.text = "Step:"
	step_row.add_child(s_lbl)
	for pair: Array in [[0.25, "Fine"], [1.0, "Normal (1m)"], [3.0, "Big (3m)"]]:
		var sv: float = float(pair[0])
		var sb: Button = Button.new()
		sb.text = str(pair[1])
		sb.toggle_mode = true
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.button_pressed = is_equal_approx(sv, _step_size)
		sb.pressed.connect(func() -> void: _set_step(sv))
		step_row.add_child(sb)
		_step_btns[sv] = sb
	mv_v.add_child(step_row)

	var dpad: GridContainer = GridContainer.new()
	dpad.columns = 3
	dpad.add_theme_constant_override("h_separation", 4)
	dpad.add_theme_constant_override("v_separation", 4)
	mv_v.add_child(dpad)

	_pad_btn(dpad, "▲ Up", func() -> void: _nudge_local(Vector3.UP))
	_pad_btn(dpad, "↑ Forward", func() -> void: _nudge_camera_rel(0.0, 1.0))
	_pad_btn(dpad, "▼ Down", func() -> void: _nudge_local(Vector3.DOWN))

	_pad_btn(dpad, "← Left", func() -> void: _nudge_camera_rel(-1.0, 0.0))
	_pad_btn(dpad, "Ground", _drop_to_ground)
	_pad_btn(dpad, "→ Right", func() -> void: _nudge_camera_rel(1.0, 0.0))

	_pad_btn(dpad, "↺ -45°", func() -> void: _rotate_selected(-45.0))
	_pad_btn(dpad, "↓ Back", func() -> void: _nudge_camera_rel(0.0, -1.0))
	_pad_btn(dpad, "↻ +45°", func() -> void: _rotate_selected(45.0))

	var sz_row: HBoxContainer = HBoxContainer.new()
	var b_sm: Button = Button.new()
	b_sm.text = "Smaller (-)"
	b_sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sm.pressed.connect(func() -> void: _scale_selected(0.8))
	sz_row.add_child(b_sm)
	var b_bg: Button = Button.new()
	b_bg.text = "Bigger (+)"
	b_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_bg.pressed.connect(func() -> void: _scale_selected(1.25))
	sz_row.add_child(b_bg)
	var b_rst_r: Button = Button.new()
	b_rst_r.text = "Reset Rot"
	b_rst_r.pressed.connect(func() -> void:
		var eid: String = StateRegistry.selected_entity_id
		if not eid.is_empty():
			CommandBus.execute({"action": "update_entity", "id": eid, "rot_y": 0.0})
			_say("Reset rotation of %s" % eid)
	)
	sz_row.add_child(b_rst_r)
	mv_v.add_child(sz_row)
	_body_row.add_child(card_mv)

func _build_file_dialog() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.title = "Add Outside File (Model / Texture / Sky / Sound / JSON)"
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.filters = PackedStringArray([
		"*.glb,*.gltf,*.png,*.jpg,*.jpeg,*.webp,*.hdr,*.exr,*.ogg,*.wav,*.mp3,*.json ; All Supported Game Files",
		"*.glb,*.gltf ; 3D Models (Blender/Sketchfab/Meshy/Marble)",
		"*.png,*.jpg,*.jpeg,*.webp ; Textures",
		"*.hdr,*.exr ; Skyboxes & Lighting (HDRI)",
		"*.ogg,*.wav,*.mp3 ; Audio",
		"*.json ; Cutscenes / Dialogues / Regions",
	])
	_file_dialog.files_selected.connect(func(paths: PackedStringArray) -> void:
		import_and_use_paths(paths)
	)
	add_child(_file_dialog)

func open_import_picker() -> void:
	if _file_dialog != null:
		_file_dialog.popup_centered(Vector2i(820, 500))

func import_and_use_paths(paths: PackedStringArray) -> int:
	var imported_count: int = 0
	var last_msg: String = ""
	for p: String in paths:
		if DirAccess.dir_exists_absolute(p):
			var r: Dictionary = ProjectLayout.import_folder_recursive(p, "auto")
			imported_count += int(r.get("imported_count", 0))
			for item_v: Variant in (r.get("imported", []) as Array):
				if item_v is Dictionary:
					last_msg = _auto_apply_imported(item_v as Dictionary)
		else:
			var rf: Dictionary = ProjectLayout.import_file(p, "auto")
			if bool(rf.get("ok", false)):
				imported_count += 1
				last_msg = _auto_apply_imported(rf)
	refresh_all()
	if not last_msg.is_empty():
		_say(last_msg)
		assets_changed.emit(last_msg)
	elif imported_count > 0:
		var m: String = "Imported %d file(s)!" % imported_count
		_say(m)
		assets_changed.emit(m)
	return imported_count

func _auto_apply_imported(res: Dictionary) -> String:
	var cat: String = str(res.get("category", ""))
	var fname: String = str(res.get("filename", ""))
	if cat == "models":
		spawn_model_ahead(fname)
		return "Added & placed '%s' in front of you!" % fname
	elif cat == "lighting":
		CommandBus.execute({"action": "set_skybox", "skybox": fname})
		return "Applied skybox '%s' live!" % fname
	elif cat == "textures_high" or cat == "textures_ps2":
		var eid: String = StateRegistry.selected_entity_id
		if not eid.is_empty() and StateRegistry.has_entity(eid):
			CommandBus.execute({"action": "update_entity", "id": eid, "texture": fname.get_basename()})
			return "Painted '%s' onto %s!" % [fname, eid]
		return "Imported texture '%s'! Select an object & click Paint Tex." % fname
	return "Added '%s' -> %s!" % [fname, cat]

func spawn_model_ahead(model_name: String, category_override: String = "") -> void:
	var spawn_p: Vector3 = _ahead_pos(4.5)
	var cat: String = category_override
	if cat.is_empty():
		cat = "character" if model_name.contains("npc") else "building"
	var cmd: Dictionary = {
		"action": "spawn_entity",
		"category": cat,
		"model": model_name,
		"pos": StateRegistry.vec3_to_arr(spawn_p),
		"rot_y": 0.0,
		"scale": [1.0, 1.0, 1.0] if model_name.ends_with(".glb") or model_name.ends_with(".gltf") or cat == "character" else [2.0, 2.0, 2.0],
	}
	if cat == "character":
		cmd["hostility"] = "neutral"
		cmd["movement_mode"] = "static"
	if CommandBus.execute(cmd):
		var best_id: String = ""
		var best_d: float = 9999.0
		for e: Dictionary in StateRegistry.get_entity_list():
			if str(e.get("model", "")) == model_name:
				var d: float = StateRegistry.arr_to_vec3(e.get("pos", [0.0, 0.0, 0.0])).distance_to(spawn_p)
				if d < best_d:
					best_d = d
					best_id = str(e.get("id", ""))
		if not best_id.is_empty():
			StateRegistry.selected_entity_id = best_id
		refresh_all()
		_say("Spawned '%s' — use Move pad!" % model_name)

func refresh_all() -> void:
	if _my_models_row != null:
		for ch: Node in _my_models_row.get_children():
			ch.queue_free()
		var ext_models: Array[String] = AssetScanner.scan_external_models()
		if ext_models.is_empty():
			var hint: Label = Label.new()
			hint.text = "No external models yet — click '+ ADD FROM MY PC'!"
			hint.modulate = Color(0.85, 0.92, 0.85, 0.85)
			_my_models_row.add_child(hint)
		else:
			for m: String in ext_models:
				var mb: Button = Button.new()
				mb.text = "★ " + m.get_basename()
				mb.tooltip_text = "Click to spawn %s right ahead" % m
				mb.pressed.connect(func() -> void: spawn_model_ahead(m))
				_my_models_row.add_child(mb)
		for quick: Array in [
			["+ Box", "primitive_building_box", "building"],
			["+ Sphere", "primitive_sphere", "building"],
			["+ Cone", "primitive_cone", "building"],
			["+ Pillar", "primitive_arch_pillar", "building"],
			["+ Guard", "primitive_npc_capsule", "character"],
		]:
			var qb: Button = Button.new()
			qb.text = str(quick[0])
			var qm: String = str(quick[1])
			var qc: String = str(quick[2])
			qb.pressed.connect(func() -> void: spawn_model_ahead(qm, qc))
			_my_models_row.add_child(qb)

	if _tex_opt != null:
		_tex_opt.clear()
		for tb: String in AssetScanner.scan_texture_bases():
			_tex_opt.add_item(tb)

	if _entity_opt != null:
		_syncing = true
		_entity_opt.clear()
		var list: Array[Dictionary] = StateRegistry.get_entity_list()
		var sel_idx: int = -1
		for i: int in range(list.size()):
			var eid: String = str(list[i].get("id", ""))
			_entity_opt.add_item(eid)
			if eid == StateRegistry.selected_entity_id:
				sel_idx = i
		if sel_idx >= 0:
			_entity_opt.select(sel_idx)
		elif not list.is_empty():
			StateRegistry.selected_entity_id = str(list[0].get("id", ""))
			_entity_opt.select(0)
		_syncing = false
	refresh_selected_label()

func refresh_selected_label() -> void:
	if _selected_lbl == null:
		return
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		_selected_lbl.text = "2. MOVING: (click any object!)"
		return
	var ent: Dictionary = StateRegistry.get_entity(eid)
	_selected_lbl.text = "2. MOVING: %s  (%s)" % [eid, str(ent.get("model", ""))]

func _set_step(val: float) -> void:
	_step_size = val
	for k_v: Variant in _step_btns.keys():
		(_step_btns[k_v] as Button).set_pressed_no_signal(is_equal_approx(float(k_v), val))
	_say("Step: %.2fm" % val)

func _cycle_entity(delta_idx: int) -> void:
	var list: Array[Dictionary] = StateRegistry.get_entity_list()
	if list.is_empty():
		return
	var cur: int = 0
	for i: int in range(list.size()):
		if str(list[i].get("id", "")) == StateRegistry.selected_entity_id:
			cur = i
			break
	var nxt: int = (cur + delta_idx + list.size()) % list.size()
	StateRegistry.selected_entity_id = str(list[nxt].get("id", ""))
	if _entity_opt != null:
		_syncing = true
		_entity_opt.select(nxt)
		_syncing = false
	refresh_selected_label()

func _nudge_camera_rel(right_dir: float, fwd_dir: float, mult: float = 1.0) -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		_say("Pick an object first!")
		return
	var fwd: Vector3 = _camera_rig.get_flat_forward() if _camera_rig != null else Vector3.FORWARD
	var right: Vector3 = _camera_rig.get_flat_right() if _camera_rig != null else Vector3.RIGHT
	var delta_v: Vector3 = (right * right_dir + fwd * fwd_dir) * (_step_size * mult)
	_nudge_world(delta_v)

func _nudge_local(dir_v: Vector3, mult: float = 1.0) -> void:
	_nudge_world(dir_v * (_step_size * mult))

func _nudge_world(delta_v: Vector3) -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		_say("Pick an object first!")
		return
	var cur_p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.get_entity(eid).get("pos", [0.0, 0.0, 0.0]))
	var next_p: Vector3 = cur_p + delta_v
	CommandBus.execute({"action": "teleport_entity", "id": eid, "pos": StateRegistry.vec3_to_arr(next_p)})
	_say("Moved %s -> (%.1f, %.1f, %.1f)" % [eid, next_p.x, next_p.y, next_p.z])

func _drop_to_ground() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	var p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.get_entity(eid).get("pos", [0.0, 0.0, 0.0]))
	p.y = 0.0
	CommandBus.execute({"action": "teleport_entity", "id": eid, "pos": StateRegistry.vec3_to_arr(p)})
	_say("Dropped %s to ground (Y=0)" % eid)

func _rotate_selected(deg: float) -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	var cur_r: float = float(StateRegistry.get_entity(eid).get("rot_y", 0.0))
	var next_r: float = fmod(cur_r + deg + 360.0, 360.0)
	CommandBus.execute({"action": "update_entity", "id": eid, "rot_y": next_r})
	_say("Rotated %s -> %.0f°" % [eid, next_r])

func _scale_selected(factor: float) -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	var sc: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.get_entity(eid).get("scale", [1.0, 1.0, 1.0]), Vector3.ONE)
	var ns: Vector3 = (sc * factor).clamp(Vector3(0.2, 0.2, 0.2), Vector3(30.0, 30.0, 30.0))
	CommandBus.execute({"action": "update_entity", "id": eid, "scale": StateRegistry.vec3_to_arr(ns)})
	_say("Scaled %s -> %.2fx" % [eid, ns.x])

func _bring_here() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	var p: Vector3 = _ahead_pos(4.5)
	CommandBus.execute({"action": "teleport_entity", "id": eid, "pos": StateRegistry.vec3_to_arr(p)})
	_say("Brought %s right in front of you!" % eid)

func _duplicate_selected() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	var copy: Dictionary = StateRegistry.get_entity(eid)
	copy.erase("id")
	copy["action"] = "spawn_entity"
	var p: Vector3 = StateRegistry.arr_to_vec3(copy.get("pos", [0.0, 0.0, 0.0])) + Vector3(2.0, 0.0, 0.0)
	copy["pos"] = StateRegistry.vec3_to_arr(p)
	if CommandBus.execute(copy):
		_say("Copied %s!" % eid)

func _delete_selected() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	CommandBus.execute({"action": "delete_entity", "id": eid})
	_say("Deleted %s (Undo brings it back)" % eid)

func _on_paint_texture() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty() or not StateRegistry.has_entity(eid) or _tex_opt.item_count == 0:
		return
	var tex_name: String = _tex_opt.get_item_text(_tex_opt.selected)
	CommandBus.execute({"action": "update_entity", "id": eid, "texture": tex_name})
	_say("Painted '%s' onto %s!" % [tex_name, eid])

func _ahead_pos(dist: float) -> Vector3:
	var base_p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 6.0]))
	var fwd: Vector3 = _camera_rig.get_flat_forward() if _camera_rig != null else Vector3.FORWARD
	var target: Vector3 = base_p + fwd * dist
	target.y = 0.0
	return target

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if get_viewport().gui_get_hovered_control() != null:
				return
			_pick_entity_at(mb.position)
	elif event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if not ke.pressed:
			return
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return
		var mult: float = 3.0 if ke.shift_pressed else 1.0
		match ke.keycode:
			KEY_UP:
				_nudge_camera_rel(0.0, 1.0, mult)
				get_viewport().set_input_as_handled()
			KEY_DOWN:
				_nudge_camera_rel(0.0, -1.0, mult)
				get_viewport().set_input_as_handled()
			KEY_LEFT:
				_nudge_camera_rel(-1.0, 0.0, mult)
				get_viewport().set_input_as_handled()
			KEY_RIGHT:
				_nudge_camera_rel(1.0, 0.0, mult)
				get_viewport().set_input_as_handled()
			KEY_PAGEUP:
				_nudge_local(Vector3.UP, mult)
				get_viewport().set_input_as_handled()
			KEY_PAGEDOWN:
				_nudge_local(Vector3.DOWN, mult)
				get_viewport().set_input_as_handled()
			KEY_BRACKETLEFT:
				_rotate_selected(-15.0 * mult)
				get_viewport().set_input_as_handled()
			KEY_BRACKETRIGHT:
				_rotate_selected(15.0 * mult)
				get_viewport().set_input_as_handled()
			KEY_EQUAL:
				_scale_selected(1.15)
				get_viewport().set_input_as_handled()
			KEY_MINUS:
				_scale_selected(0.87)
				get_viewport().set_input_as_handled()

func _pick_entity_at(screen_pos: Vector2) -> void:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	var hit: Dictionary = cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 200.0))
	if hit.is_empty():
		return
	var col: Object = hit.get("collider", null)
	if col is Node:
		var eid: String = str((col as Node).get_meta("entity_id", ""))
		if not eid.is_empty() and StateRegistry.has_entity(eid):
			StateRegistry.selected_entity_id = eid
			refresh_all()
			_say("Selected %s!" % eid)

func _make_card(accent: Color, weight: float) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_stretch_ratio = weight
	UITheme.style_panel(pc, accent)
	return pc

func _pad_btn(grid: GridContainer, label_txt: String, cb: Callable) -> void:
	var b: Button = Button.new()
	b.text = label_txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	grid.add_child(b)

func _say(msg: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
