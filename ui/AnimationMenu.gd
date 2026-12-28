class_name AnimationMenu
extends PanelContainer

signal open_entity_editor_requested(entity_id: String)
signal assets_changed(msg: String)

var _tabs: TabContainer = null
var _entity_opt: OptionButton = null
var _slot_opts: Dictionary = {}
var _custom_add_opt: OptionButton = null
var _custom_set_list: ItemList = null
var _custom_set: Array[String] = []
var _speed_spin: SpinBox = null
var _status_lbl: Label = null
var _file_dialog: FileDialog = null

# Tab 2: Make Custom Animation
var _clip_list: ItemList = null
var _clips: Array[Dictionary] = []
var _editing_clip_id: String = ""
var _c_name_edit: LineEdit = null
var _c_motion_opt: OptionButton = null
var _c_axis_opt: OptionButton = null
var _c_speed_slider: HSlider = null
var _c_speed_lbl: Label = null
var _c_amp_slider: HSlider = null
var _c_amp_lbl: Label = null
var _c_dur_spin: SpinBox = null
var _c_loop_chk: CheckBox = null

# Tab 3: Complete Entity Design (mesh + texture + tint + scale + anims + prefab)
var _d_summary_lbl: Label = null
var _d_model_opt: OptionButton = null
var _d_tex_opt: OptionButton = null
var _d_tint_btn: ColorPickerButton = null
var _d_scale_spin: SpinBox = null
var _d_prefab_edit: LineEdit = null

var _syncing: bool = false

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(700.0, 500.0)
	UITheme.style_panel(self, Color(0.84, 0.48, 0.98, 0.94))
	_build_ui()
	_build_file_dialog()
	CommandBus.entity_spawned.connect(func(_d: Dictionary) -> void: refresh_all())
	CommandBus.entity_updated.connect(func(_id: String, _d: Dictionary) -> void:
		if _entity_opt != null:
			_load_entity_data(_current_entity_id())
	)
	CommandBus.entity_deleted.connect(func(_id: String) -> void: refresh_all())
	refresh_all()

func _build_ui() -> void:
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var hdr: HBoxContainer = HBoxContainer.new()
	var title: Label = Label.new()
	title.text = "N — Animation Menu & Complete Entity Design"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var btn_import: Button = Button.new()
	btn_import.text = "+ Import Anim File..."
	btn_import.pressed.connect(func() -> void:
		if _file_dialog != null:
			_file_dialog.popup_centered(Vector2i(760, 460))
	)
	hdr.add_child(btn_import)
	root.add_child(hdr)

	# Shared entity selector across all 3 tabs
	var sel_row: HBoxContainer = HBoxContainer.new()
	var sel_lbl: Label = Label.new()
	sel_lbl.text = "Entity:"
	sel_row.add_child(sel_lbl)

	var btn_prev: Button = Button.new()
	btn_prev.text = "◀"
	btn_prev.pressed.connect(func() -> void: _cycle_entity(-1))
	sel_row.add_child(btn_prev)

	_entity_opt = OptionButton.new()
	_entity_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entity_opt.item_selected.connect(func(idx: int) -> void:
		if _syncing or idx < 0:
			return
		var eid: String = _entity_opt.get_item_text(idx)
		StateRegistry.selected_entity_id = eid
		_load_entity_data(eid)
	)
	sel_row.add_child(_entity_opt)

	var btn_next: Button = Button.new()
	btn_next.text = "▶"
	btn_next.pressed.connect(func() -> void: _cycle_entity(1))
	sel_row.add_child(btn_next)

	var btn_stop: Button = Button.new()
	btn_stop.text = "Stop Anim"
	btn_stop.pressed.connect(func() -> void:
		var eid: String = _current_entity_id()
		if not eid.is_empty():
			CommandBus.execute({"action": "play_entity_anim", "id": eid, "clip": "(none)"})
			_say("Stopped animation on %s" % eid)
	)
	sel_row.add_child(btn_stop)
	root.add_child(sel_row)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)

	_build_entity_set_tab()
	_build_custom_maker_tab()
	_build_full_design_tab()

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_lbl.text = "Select any entity (NPC, prop, building, or imported GLB) to assign animations or edit its design!"
	root.add_child(_status_lbl)

func _build_entity_set_tab() -> void:
	var tab: VBoxContainer = VBoxContainer.new()
	tab.name = "Entity Animation Set"
	tab.add_theme_constant_override("separation", 6)
	_tabs.add_child(tab)

	var spd_row: HBoxContainer = HBoxContainer.new()
	var spd_lbl: Label = Label.new()
	spd_lbl.text = "Preview Speed:"
	spd_row.add_child(spd_lbl)
	_speed_spin = SpinBox.new()
	_speed_spin.min_value = 0.2
	_speed_spin.max_value = 4.0
	_speed_spin.step = 0.1
	_speed_spin.value = 1.0
	spd_row.add_child(_speed_spin)
	var btn_ref: Button = Button.new()
	btn_ref.text = "Refresh Clips"
	btn_ref.pressed.connect(refresh_all)
	spd_row.add_child(btn_ref)
	tab.add_child(spd_row)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 5)
	tab.add_child(grid)

	for slot_key: String in AnimationStore.SLOT_KEYS:
		var lbl: Label = Label.new()
		lbl.text = slot_key.capitalize() + ":"
		lbl.custom_minimum_size = Vector2(95.0, 0.0)
		grid.add_child(lbl)

		var opt: OptionButton = OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(opt)
		_slot_opts[slot_key] = opt

		var btn_prev_c: Button = Button.new()
		btn_prev_c.text = "Play"
		var captured_key: String = slot_key
		btn_prev_c.pressed.connect(func() -> void:
			var eid: String = _current_entity_id()
			var o: OptionButton = _slot_opts[captured_key] as OptionButton
			if not eid.is_empty() and o.item_count > 0:
				var c: String = o.get_item_text(o.selected)
				CommandBus.execute({"action": "play_entity_anim", "id": eid, "clip": c, "speed": _speed_spin.value})
				_say("Playing '%s' on %s" % [c, eid])
		)
		grid.add_child(btn_prev_c)

	tab.add_child(HSeparator.new())
	var extra_hdr: Label = Label.new()
	extra_hdr.text = "Entity's Extra Animation Set (add imported or custom clips):"
	tab.add_child(extra_hdr)

	var add_row: HBoxContainer = HBoxContainer.new()
	_custom_add_opt = OptionButton.new()
	_custom_add_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(_custom_add_opt)
	var btn_add: Button = Button.new()
	btn_add.text = "+ Add to Set"
	btn_add.pressed.connect(func() -> void:
		if _custom_add_opt.item_count == 0:
			return
		var cid: String = _custom_add_opt.get_item_text(_custom_add_opt.selected)
		if cid != "(none)" and not _custom_set.has(cid):
			_custom_set.append(cid)
			_rebuild_custom_set_list()
			_save_anim_set_to_entity()
	)
	add_row.add_child(btn_add)
	tab.add_child(add_row)

	_custom_set_list = ItemList.new()
	_custom_set_list.custom_minimum_size = Vector2(0.0, 95.0)
	_custom_set_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(_custom_set_list)

	var act_row: HBoxContainer = HBoxContainer.new()
	var btn_play_extra: Button = Button.new()
	btn_play_extra.text = "Play Selected"
	btn_play_extra.pressed.connect(func() -> void:
		var sel: PackedInt32Array = _custom_set_list.get_selected_items()
		var eid: String = _current_entity_id()
		if not sel.is_empty() and not eid.is_empty():
			var cid: String = _custom_set[sel[0]]
			CommandBus.execute({"action": "play_entity_anim", "id": eid, "clip": cid, "speed": _speed_spin.value})
			_say("Playing '%s' on %s" % [cid, eid])
	)
	act_row.add_child(btn_play_extra)

	var btn_rm_extra: Button = Button.new()
	btn_rm_extra.text = "Remove"
	btn_rm_extra.pressed.connect(func() -> void:
		var sel: PackedInt32Array = _custom_set_list.get_selected_items()
		if not sel.is_empty():
			_custom_set.remove_at(sel[0])
			_rebuild_custom_set_list()
			_save_anim_set_to_entity()
	)
	act_row.add_child(btn_rm_extra)

	var btn_save_set: Button = Button.new()
	btn_save_set.text = "Save Animation Set (Ctrl+Z Undo)"
	btn_save_set.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save_set.pressed.connect(_save_anim_set_to_entity)
	act_row.add_child(btn_save_set)
	tab.add_child(act_row)

func _build_custom_maker_tab() -> void:
	var tab: VBoxContainer = VBoxContainer.new()
	tab.name = "Make Custom Animation"
	tab.add_theme_constant_override("separation", 6)
	_tabs.add_child(tab)

	var bar: HBoxContainer = HBoxContainer.new()
	var btn_new: Button = Button.new()
	btn_new.text = "+ New"
	btn_new.pressed.connect(_on_new_clip)
	bar.add_child(btn_new)
	var btn_dup: Button = Button.new()
	btn_dup.text = "Duplicate"
	btn_dup.pressed.connect(_on_dup_clip)
	bar.add_child(btn_dup)
	var btn_del: Button = Button.new()
	btn_del.text = "Delete"
	btn_del.pressed.connect(_on_del_clip)
	bar.add_child(btn_del)
	var btn_prev: Button = Button.new()
	btn_prev.text = "Preview on Entity"
	btn_prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_prev.pressed.connect(_on_preview_custom_clip)
	bar.add_child(btn_prev)
	tab.add_child(bar)

	var split: HSplitContainer = HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(split)

	_clip_list = ItemList.new()
	_clip_list.custom_minimum_size = Vector2(220.0, 220.0)
	_clip_list.item_selected.connect(_on_clip_selected)
	split.add_child(_clip_list)

	var form: VBoxContainer = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 6)
	split.add_child(form)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	form.add_child(grid)

	_c_name_edit = LineEdit.new()
	_c_name_edit.placeholder_text = "e.g. Hero Float, Turbo Spin, Boss Roar"
	_c_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Clip Name:", _c_name_edit)

	_c_motion_opt = OptionButton.new()
	for m: String in AnimationStore.BASE_MOTIONS:
		_c_motion_opt.add_item(m)
	_add_field(grid, "Base Motion:", _c_motion_opt)

	_c_axis_opt = OptionButton.new()
	for a: String in AnimationStore.AXES:
		_c_axis_opt.add_item(a)
	_add_field(grid, "Axis:", _c_axis_opt)

	var sp_row: HBoxContainer = HBoxContainer.new()
	_c_speed_slider = HSlider.new()
	_c_speed_slider.min_value = 0.2
	_c_speed_slider.max_value = 20.0
	_c_speed_slider.step = 0.2
	_c_speed_slider.value = 3.0
	_c_speed_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_speed_lbl = Label.new()
	_c_speed_lbl.custom_minimum_size = Vector2(44.0, 0.0)
	_c_speed_lbl.text = "3.0"
	_c_speed_slider.value_changed.connect(func(v: float) -> void: _c_speed_lbl.text = "%.1f" % v)
	sp_row.add_child(_c_speed_slider)
	sp_row.add_child(_c_speed_lbl)
	_add_field(grid, "Speed:", sp_row)

	var amp_row: HBoxContainer = HBoxContainer.new()
	_c_amp_slider = HSlider.new()
	_c_amp_slider.min_value = 0.04
	_c_amp_slider.max_value = 2.0
	_c_amp_slider.step = 0.02
	_c_amp_slider.value = 0.25
	_c_amp_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_amp_lbl = Label.new()
	_c_amp_lbl.custom_minimum_size = Vector2(44.0, 0.0)
	_c_amp_lbl.text = "0.25"
	_c_amp_slider.value_changed.connect(func(v: float) -> void: _c_amp_lbl.text = "%.2f" % v)
	amp_row.add_child(_c_amp_slider)
	amp_row.add_child(_c_amp_lbl)
	_add_field(grid, "Strength:", amp_row)

	var dur_row: HBoxContainer = HBoxContainer.new()
	_c_dur_spin = SpinBox.new()
	_c_dur_spin.min_value = 0.2
	_c_dur_spin.max_value = 20.0
	_c_dur_spin.step = 0.1
	_c_dur_spin.value = 1.5
	dur_row.add_child(_c_dur_spin)
	_c_loop_chk = CheckBox.new()
	_c_loop_chk.text = "Loop"
	_c_loop_chk.button_pressed = true
	dur_row.add_child(_c_loop_chk)
	_add_field(grid, "Duration (s):", dur_row)

	var btn_save: Button = Button.new()
	btn_save.text = "Save Clip to Library (state/animations.json)"
	btn_save.pressed.connect(_on_save_clip)
	form.add_child(btn_save)

func _build_full_design_tab() -> void:
	var tab: VBoxContainer = VBoxContainer.new()
	tab.name = "Complete Entity Design"
	tab.add_theme_constant_override("separation", 6)
	_tabs.add_child(tab)

	_d_summary_lbl = Label.new()
	_d_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_d_summary_lbl.text = "Pick an entity to customize its look + animation + save as a reusable prefab."
	tab.add_child(_d_summary_lbl)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	tab.add_child(grid)

	_d_model_opt = OptionButton.new()
	_d_model_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Mesh / GLB:", _d_model_opt)

	_d_tex_opt = OptionButton.new()
	_d_tex_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Texture Set:", _d_tex_opt)

	_d_tint_btn = ColorPickerButton.new()
	_d_tint_btn.color = Color(0.88, 0.85, 0.80)
	_add_field(grid, "Tint Color:", _d_tint_btn)

	_d_scale_spin = SpinBox.new()
	_d_scale_spin.min_value = 0.2
	_d_scale_spin.max_value = 15.0
	_d_scale_spin.step = 0.1
	_d_scale_spin.value = 1.0
	_add_field(grid, "Scale:", _d_scale_spin)

	var btn_apply: Button = Button.new()
	btn_apply.text = "Apply Look + Animation Set"
	btn_apply.pressed.connect(_on_apply_full_design)
	tab.add_child(btn_apply)

	var btn_open_f1: Button = Button.new()
	btn_open_f1.text = "Open Full F1 Entity Editor (Attachments / Collider / Dialogue)"
	btn_open_f1.pressed.connect(func() -> void:
		open_entity_editor_requested.emit(_current_entity_id())
	)
	tab.add_child(btn_open_f1)

	var pf_row: HBoxContainer = HBoxContainer.new()
	_d_prefab_edit = LineEdit.new()
	_d_prefab_edit.placeholder_text = "prefab name (saves look + anim set + parts)"
	_d_prefab_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pf_row.add_child(_d_prefab_edit)
	var btn_pf: Button = Button.new()
	btn_pf.text = "Save Complete Prefab"
	btn_pf.pressed.connect(_on_save_complete_prefab)
	pf_row.add_child(btn_pf)
	tab.add_child(pf_row)

func _build_file_dialog() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.title = "Import Animation File (.glb / .gltf / .anim / .tres / .res)"
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.filters = PackedStringArray([
		"*.glb,*.gltf,*.anim,*.tres,*.res ; Animation Clips",
	])
	_file_dialog.files_selected.connect(_on_anim_files_imported)
	add_child(_file_dialog)

func refresh_all() -> void:
	_syncing = true
	var clip_ids: Array[String] = AnimationStore.list_all_available_clip_ids()
	for slot_key: String in AnimationStore.SLOT_KEYS:
		var opt: OptionButton = _slot_opts[slot_key] as OptionButton
		opt.clear()
		opt.add_item("(none)")
		for cid: String in clip_ids:
			opt.add_item(cid)
	_custom_add_opt.clear()
	for cid2: String in clip_ids:
		_custom_add_opt.add_item(cid2)

	_d_model_opt.clear()
	for m: String in AssetScanner.scan_models():
		_d_model_opt.add_item(m)
	_d_tex_opt.clear()
	for tb: String in AssetScanner.scan_texture_bases():
		_d_tex_opt.add_item(tb)

	_clips = AnimationStore.load_all()
	_clip_list.clear()
	var c_sel: int = -1
	for i: int in range(_clips.size()):
		var c: Dictionary = _clips[i]
		_clip_list.add_item("%s [%s]" % [str(c.get("name", c.get("id", ""))), str(c.get("base_motion", "bob"))])
		if str(c.get("id", "")) == _editing_clip_id:
			c_sel = i
	if c_sel >= 0:
		_clip_list.select(c_sel)
		_load_clip_into_form(_clips[c_sel])
	elif not _clips.is_empty():
		_clip_list.select(0)
		_load_clip_into_form(_clips[0])

	_entity_opt.clear()
	var ents: Array[Dictionary] = StateRegistry.get_entity_list()
	var e_sel: int = -1
	for j: int in range(ents.size()):
		var eid: String = str(ents[j].get("id", ""))
		_entity_opt.add_item(eid)
		if eid == StateRegistry.selected_entity_id:
			e_sel = j
	_syncing = false
	if e_sel >= 0:
		_entity_opt.select(e_sel)
		_load_entity_data(StateRegistry.selected_entity_id)
	elif not ents.is_empty():
		_entity_opt.select(0)
		_load_entity_data(str(ents[0].get("id", "")))

func sync_selection(eid: String) -> void:
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	_syncing = true
	_select_text(_entity_opt, eid)
	_syncing = false
	_load_entity_data(eid)

func _load_entity_data(eid: String) -> void:
	var ent: Dictionary = StateRegistry.get_entity(eid)
	if ent.is_empty():
		return
	var anim_raw: Variant = ent.get("animations", {})
	var anim_set: Dictionary = anim_raw as Dictionary if anim_raw is Dictionary else AnimationStore.default_entity_set()
	for slot_key: String in AnimationStore.SLOT_KEYS:
		var opt: OptionButton = _slot_opts[slot_key] as OptionButton
		var val: String = str(anim_set.get(slot_key, "(none)"))
		if val.is_empty():
			val = "(none)"
		_select_text(opt, val)
	_custom_set.clear()
	var c_raw: Variant = anim_set.get("custom", [])
	if c_raw is Array:
		for item: Variant in (c_raw as Array):
			_custom_set.append(str(item))
	_rebuild_custom_set_list()

	_select_text(_d_model_opt, str(ent.get("model", "primitive_building_box")))
	_select_text(_d_tex_opt, str(ent.get("texture", "npc" if str(ent.get("category", "")) == "character" else "building")))
	var tint_raw: Variant = ent.get("tint", null)
	if tint_raw is Array and (tint_raw as Array).size() >= 3:
		var ta: Array = tint_raw as Array
		_d_tint_btn.color = Color(float(ta[0]), float(ta[1]), float(ta[2]), 1.0)
	var sc: Vector3 = StateRegistry.arr_to_vec3(ent.get("scale", [1.0, 1.0, 1.0]), Vector3.ONE)
	_d_scale_spin.value = sc.x
	var att_count: int = (ent.get("attachments", []) as Array).size() if ent.get("attachments", []) is Array else 0
	_d_summary_lbl.text = "Entity: %s  |  Category: %s  |  Model: %s  |  Tex: %s  |  Parts: %d  |  Extra Anims: %d" % [
		eid,
		str(ent.get("category", "")),
		str(ent.get("model", "")),
		str(ent.get("texture", "default")),
		att_count,
		_custom_set.size(),
	]

func _collect_anim_set() -> Dictionary:
	var out: Dictionary = {"custom": _custom_set.duplicate()}
	for slot_key: String in AnimationStore.SLOT_KEYS:
		var opt: OptionButton = _slot_opts[slot_key] as OptionButton
		var val: String = opt.get_item_text(opt.selected) if opt.item_count > 0 else "(none)"
		out[slot_key] = "" if val == "(none)" else val
	return out

func _save_anim_set_to_entity() -> void:
	var eid: String = _current_entity_id()
	if eid.is_empty():
		return
	var anim_set: Dictionary = _collect_anim_set()
	if CommandBus.execute({"action": "update_entity", "id": eid, "animations": anim_set}):
		_say("Saved animation set to '%s'!" % eid)

func _on_apply_full_design() -> void:
	var eid: String = _current_entity_id()
	if eid.is_empty():
		return
	var s: float = _d_scale_spin.value
	var cmd: Dictionary = {
		"action": "update_entity",
		"id": eid,
		"model": _d_model_opt.get_item_text(_d_model_opt.selected),
		"texture": _d_tex_opt.get_item_text(_d_tex_opt.selected),
		"tint": [snappedf(_d_tint_btn.color.r, 0.01), snappedf(_d_tint_btn.color.g, 0.01), snappedf(_d_tint_btn.color.b, 0.01)],
		"scale": [s, s, s],
		"animations": _collect_anim_set(),
	}
	if CommandBus.execute(cmd):
		_say("Applied complete design (mesh + texture + tint + scale + anim set) to '%s'!" % eid)

func _on_save_complete_prefab() -> void:
	var eid: String = _current_entity_id()
	if eid.is_empty():
		return
	var pname: String = _d_prefab_edit.text.strip_edges()
	if pname.is_empty():
		pname = eid + "_design"
	var res: Dictionary = ProjectLayout.save_prefab(pname, StateRegistry.get_entity(eid))
	if bool(res.get("ok", false)):
		_say("Saved complete prefab '%s' (with mesh, texture, parts & anims)!" % str(res.get("name", pname)))
		assets_changed.emit(_status_lbl.text)

func _on_anim_files_imported(paths: PackedStringArray) -> void:
	var added: int = 0
	var last_name: String = ""
	for p: String in paths:
		var r: Dictionary = ProjectLayout.import_file(p, "animations")
		if bool(r.get("ok", false)):
			added += 1
			last_name = str(r.get("filename", ""))
			if not _custom_set.has(last_name):
				_custom_set.append(last_name)
	refresh_all()
	if added > 0:
		_save_anim_set_to_entity()
		var msg: String = "Imported %d animation file(s) (latest: %s) & added to set!" % [added, last_name]
		_say(msg)
		assets_changed.emit(msg)

func _rebuild_custom_set_list() -> void:
	_custom_set_list.clear()
	for cid: String in _custom_set:
		_custom_set_list.add_item(cid)

func _on_clip_selected(idx: int) -> void:
	if idx >= 0 and idx < _clips.size():
		_load_clip_into_form(_clips[idx])

func _load_clip_into_form(c: Dictionary) -> void:
	_editing_clip_id = str(c.get("id", ""))
	_c_name_edit.text = str(c.get("name", _editing_clip_id))
	_select_text(_c_motion_opt, str(c.get("base_motion", "bob")))
	_select_text(_c_axis_opt, str(c.get("axis", "y")))
	_c_speed_slider.value = float(c.get("speed", 2.0))
	_c_speed_lbl.text = "%.1f" % _c_speed_slider.value
	_c_amp_slider.value = float(c.get("amplitude", 0.25))
	_c_amp_lbl.text = "%.2f" % _c_amp_slider.value
	_c_dur_spin.value = float(c.get("duration", 1.5))
	_c_loop_chk.button_pressed = bool(c.get("loop", true))

func _on_new_clip() -> void:
	_editing_clip_id = ""
	_c_name_edit.text = "New Animation"
	_c_speed_slider.value = 3.2
	_c_amp_slider.value = 0.3
	_c_dur_spin.value = 1.5
	_c_loop_chk.button_pressed = true
	_say("Adjust motion sliders and click 'Save Clip to Library'.")

func _on_save_clip() -> void:
	var nm: String = _c_name_edit.text.strip_edges()
	if nm.is_empty():
		_say("Enter a clip name first.")
		return
	var payload: Dictionary = {
		"id": _editing_clip_id,
		"name": nm,
		"source": "procedural",
		"base_motion": _c_motion_opt.get_item_text(_c_motion_opt.selected),
		"axis": _c_axis_opt.get_item_text(_c_axis_opt.selected),
		"speed": _c_speed_slider.value,
		"amplitude": _c_amp_slider.value,
		"duration": _c_dur_spin.value,
		"loop": _c_loop_chk.button_pressed,
	}
	var res: Dictionary = AnimationStore.upsert_clip(payload)
	if bool(res.get("ok", false)):
		_editing_clip_id = str((res["clip"] as Dictionary)["id"])
		refresh_all()
		_say("Saved custom animation '%s' (%s)!" % [nm, _editing_clip_id])

func _on_dup_clip() -> void:
	if _editing_clip_id.is_empty():
		return
	var res: Dictionary = AnimationStore.duplicate_clip(_editing_clip_id)
	if bool(res.get("ok", false)):
		_editing_clip_id = str((res["clip"] as Dictionary)["id"])
		refresh_all()
		_say("Duplicated animation -> %s" % _editing_clip_id)

func _on_del_clip() -> void:
	if _editing_clip_id.is_empty():
		return
	var old: String = _editing_clip_id
	if AnimationStore.delete_clip(old):
		_editing_clip_id = ""
		refresh_all()
		_say("Deleted clip '%s'." % old)

func _on_preview_custom_clip() -> void:
	_on_save_clip()
	var eid: String = _current_entity_id()
	if not eid.is_empty() and not _editing_clip_id.is_empty():
		CommandBus.execute({"action": "play_entity_anim", "id": eid, "clip": _editing_clip_id, "speed": _speed_spin.value})
		_say("Previewing '%s' on %s!" % [_editing_clip_id, eid])

func _cycle_entity(delta_idx: int) -> void:
	var list: Array[Dictionary] = StateRegistry.get_entity_list()
	if list.is_empty():
		return
	var cur: int = 0
	for i: int in range(list.size()):
		if str(list[i].get("id", "")) == _current_entity_id():
			cur = i
			break
	var nxt: int = (cur + delta_idx + list.size()) % list.size()
	var next_id: String = str(list[nxt].get("id", ""))
	StateRegistry.selected_entity_id = next_id
	_syncing = true
	_entity_opt.select(nxt)
	_syncing = false
	_load_entity_data(next_id)

func _current_entity_id() -> String:
	if _entity_opt == null or _entity_opt.item_count == 0:
		return StateRegistry.selected_entity_id
	return _entity_opt.get_item_text(_entity_opt.selected)

func _add_field(grid: GridContainer, label_txt: String, ctrl: Control) -> void:
	var lbl: Label = Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(105.0, 0.0)
	grid.add_child(lbl)
	grid.add_child(ctrl)

func _select_text(opt: OptionButton, target: String) -> void:
	if opt == null:
		return
	for i: int in range(opt.item_count):
		if opt.get_item_text(i) == target:
			opt.select(i)
			return

func _say(msg: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
