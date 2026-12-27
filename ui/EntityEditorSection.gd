class_name EntityEditorSection
extends VBoxContainer

signal pick_in_world_requested()
signal assets_imported()

var _entity_opt: OptionButton = null
var _model_opt: OptionButton = null
var _collider_opt: OptionButton = null
var _col_mode_opt: OptionButton = null
var _tex_opt: OptionButton = null
var _tint_btn: ColorPickerButton = null
var _scale_x: SpinBox = null
var _scale_y: SpinBox = null
var _scale_z: SpinBox = null
var _rot_spin: SpinBox = null
var _hp_spin: SpinBox = null
var _dlg_opt: OptionButton = null

var _parts_list: ItemList = null
var _part_model_opt: OptionButton = null
var _part_tex_opt: OptionButton = null
var _part_tint_btn: ColorPickerButton = null
var _part_ox: SpinBox = null
var _part_oy: SpinBox = null
var _part_oz: SpinBox = null
var _part_scale: SpinBox = null

var _prefab_edit: LineEdit = null
var _status_lbl: Label = null
var _file_dialog: FileDialog = null
var _import_target: String = "model"
var _attachments: Array[Dictionary] = []
var _loading_form: bool = false

const COLLISION_MODES: Array[String] = ["trimesh", "convex", "box", "none"]

func setup() -> void:
	add_theme_constant_override("separation", 5)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	refresh_all()

func _build_ui() -> void:
	var sel_row: HBoxContainer = HBoxContainer.new()
	var sel_lbl: Label = Label.new()
	sel_lbl.text = "Entity:"
	sel_row.add_child(sel_lbl)
	_entity_opt = OptionButton.new()
	_entity_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entity_opt.item_selected.connect(func(idx: int) -> void:
		if _loading_form or idx < 0:
			return
		var eid: String = _entity_opt.get_item_text(idx)
		StateRegistry.selected_entity_id = eid
		_load_entity(eid)
	)
	sel_row.add_child(_entity_opt)

	var btn_pick: Button = Button.new()
	btn_pick.text = "Pick in World"
	btn_pick.pressed.connect(func() -> void: pick_in_world_requested.emit())
	sel_row.add_child(btn_pick)
	add_child(sel_row)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)

	# Model / predefined mesh + Import GLB
	var model_row: HBoxContainer = HBoxContainer.new()
	_model_opt = OptionButton.new()
	_model_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_row.add_child(_model_opt)
	var btn_imp_m: Button = Button.new()
	btn_imp_m.text = "Import GLB..."
	btn_imp_m.pressed.connect(func() -> void: _open_file_picker("model"))
	model_row.add_child(btn_imp_m)
	_add_field(grid, "Model / Mesh:", model_row)

	# Texture + Import Texture
	var tex_row: HBoxContainer = HBoxContainer.new()
	_tex_opt = OptionButton.new()
	_tex_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tex_row.add_child(_tex_opt)
	var btn_imp_t: Button = Button.new()
	btn_imp_t.text = "Import Tex..."
	btn_imp_t.pressed.connect(func() -> void: _open_file_picker("texture"))
	tex_row.add_child(btn_imp_t)
	_add_field(grid, "Texture Set:", tex_row)

	# Optional coarse collider + collision mode
	var col_row: HBoxContainer = HBoxContainer.new()
	_collider_opt = OptionButton.new()
	_collider_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_row.add_child(_collider_opt)
	_col_mode_opt = OptionButton.new()
	for cm: String in COLLISION_MODES:
		_col_mode_opt.add_item(cm)
	col_row.add_child(_col_mode_opt)
	_add_field(grid, "Collider:", col_row)

	# Tint & Dialogue
	_tint_btn = ColorPickerButton.new()
	_tint_btn.color = Color(0.88, 0.85, 0.80)
	_add_field(grid, "Tint Color:", _tint_btn)

	_dlg_opt = OptionButton.new()
	_dlg_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Dialogue:", _dlg_opt)

	# Scale XYZ & Rot Y / HP
	var sc_row: HBoxContainer = HBoxContainer.new()
	_scale_x = _spin(0.1, 30.0, 0.1, 1.0)
	_scale_y = _spin(0.1, 30.0, 0.1, 1.0)
	_scale_z = _spin(0.1, 30.0, 0.1, 1.0)
	sc_row.add_child(_scale_x)
	sc_row.add_child(_scale_y)
	sc_row.add_child(_scale_z)
	_add_field(grid, "Scale X/Y/Z:", sc_row)

	var stat_row: HBoxContainer = HBoxContainer.new()
	_rot_spin = _spin(-360.0, 360.0, 15.0, 0.0)
	_rot_spin.prefix = "Rot "
	_rot_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_row.add_child(_rot_spin)
	_hp_spin = _spin(1.0, 5000.0, 10.0, 100.0)
	_hp_spin.prefix = "HP "
	_hp_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_row.add_child(_hp_spin)
	_add_field(grid, "Rot / HP:", stat_row)

	var apply_row: HBoxContainer = HBoxContainer.new()
	var btn_apply: Button = Button.new()
	btn_apply.text = "Apply Changes (Ctrl+Z Undo)"
	btn_apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_apply.pressed.connect(_on_apply_changes)
	apply_row.add_child(btn_apply)
	var btn_ref: Button = Button.new()
	btn_ref.text = "Refresh"
	btn_ref.pressed.connect(refresh_all)
	apply_row.add_child(btn_ref)
	add_child(apply_row)

	add_child(HSeparator.new())
	var add_hdr: Label = Label.new()
	add_hdr.text = "Additive Build — Attach Extra Meshes / GLB Props to Entity:"
	add_child(add_hdr)

	var kit_row: HBoxContainer = HBoxContainer.new()
	var k1: Button = Button.new()
	k1.text = "+ Hat Cone"
	k1.pressed.connect(func() -> void: _quick_attach("primitive_cone", Vector3(0.0, 2.05, 0.0), 0.7, Color(0.95, 0.28, 0.28)))
	kit_row.add_child(k1)
	var k2: Button = Button.new()
	k2.text = "+ Shield Box"
	k2.pressed.connect(func() -> void: _quick_attach("primitive_building_box", Vector3(0.65, 1.0, 0.2), 0.55, Color(0.35, 0.65, 0.96)))
	kit_row.add_child(k2)
	var k3: Button = Button.new()
	k3.text = "+ Halo Torus"
	k3.pressed.connect(func() -> void: _quick_attach("primitive_torus", Vector3(0.0, 2.35, 0.0), 0.75, Color(0.98, 0.85, 0.25)))
	kit_row.add_child(k3)
	var k4: Button = Button.new()
	k4.text = "+ Orb Top"
	k4.pressed.connect(func() -> void: _quick_attach("primitive_sphere", Vector3(0.0, 2.8, 0.0), 0.6, Color(0.28, 0.95, 0.92)))
	kit_row.add_child(k4)
	add_child(kit_row)

	var p_row1: HBoxContainer = HBoxContainer.new()
	_part_model_opt = OptionButton.new()
	_part_model_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_row1.add_child(_part_model_opt)
	_part_tex_opt = OptionButton.new()
	_part_tex_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_row1.add_child(_part_tex_opt)
	_part_tint_btn = ColorPickerButton.new()
	_part_tint_btn.color = Color(0.96, 0.78, 0.28)
	p_row1.add_child(_part_tint_btn)
	add_child(p_row1)

	var p_row2: HBoxContainer = HBoxContainer.new()
	_part_ox = _spin(-10.0, 10.0, 0.1, 0.0)
	_part_ox.prefix = "X "
	_part_oy = _spin(-10.0, 10.0, 0.1, 1.8)
	_part_oy.prefix = "Y "
	_part_oz = _spin(-10.0, 10.0, 0.1, 0.0)
	_part_oz.prefix = "Z "
	_part_scale = _spin(0.1, 10.0, 0.1, 0.6)
	_part_scale.prefix = "S "
	p_row2.add_child(_part_ox)
	p_row2.add_child(_part_oy)
	p_row2.add_child(_part_oz)
	p_row2.add_child(_part_scale)
	var btn_add_part: Button = Button.new()
	btn_add_part.text = "+ Attach"
	btn_add_part.pressed.connect(_on_attach_custom_part)
	p_row2.add_child(btn_add_part)
	add_child(p_row2)

	_parts_list = ItemList.new()
	_parts_list.custom_minimum_size = Vector2(0.0, 88.0)
	add_child(_parts_list)

	var p_btns: HBoxContainer = HBoxContainer.new()
	var btn_rm_part: Button = Button.new()
	btn_rm_part.text = "Remove Part"
	btn_rm_part.pressed.connect(_on_remove_part)
	p_btns.add_child(btn_rm_part)
	var btn_clr_part: Button = Button.new()
	btn_clr_part.text = "Clear Parts"
	btn_clr_part.pressed.connect(func() -> void:
		_attachments.clear()
		_rebuild_parts_list()
		_on_apply_changes()
	)
	p_btns.add_child(btn_clr_part)
	_prefab_edit = LineEdit.new()
	_prefab_edit.placeholder_text = "prefab name..."
	_prefab_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_btns.add_child(_prefab_edit)
	var btn_pf: Button = Button.new()
	btn_pf.text = "Save Prefab"
	btn_pf.pressed.connect(_on_save_prefab)
	p_btns.add_child(btn_pf)
	add_child(p_btns)

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_lbl.text = "Select any entity to swap its mesh/model, texture, tint, collider, or attach extra parts!"
	add_child(_status_lbl)

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.size = Vector2i(760, 460)
	_file_dialog.file_selected.connect(_on_file_imported)
	add_child(_file_dialog)

func refresh_all() -> void:
	_loading_form = true
	var models: Array[String] = AssetScanner.scan_models()
	var tex_bases: Array[String] = AssetScanner.scan_texture_bases()

	for opt: OptionButton in [_model_opt, _part_model_opt]:
		opt.clear()
		for m: String in models:
			opt.add_item(m)

	_collider_opt.clear()
	_collider_opt.add_item("(none)")
	for m2: String in models:
		if m2.ends_with(".glb") or m2.ends_with(".gltf"):
			_collider_opt.add_item(m2)

	for topt: OptionButton in [_tex_opt, _part_tex_opt]:
		topt.clear()
		for tb: String in tex_bases:
			topt.add_item(tb)

	_dlg_opt.clear()
	_dlg_opt.add_item("(none)")
	for d: String in DialogueStore.list_dialogues():
		_dlg_opt.add_item(d)

	_entity_opt.clear()
	var list: Array[Dictionary] = StateRegistry.get_entity_list()
	var sel_idx: int = -1
	for i: int in range(list.size()):
		var eid: String = str(list[i].get("id", ""))
		_entity_opt.add_item(eid)
		if eid == StateRegistry.selected_entity_id:
			sel_idx = i
	_loading_form = false
	if sel_idx >= 0:
		_entity_opt.select(sel_idx)
		_load_entity(StateRegistry.selected_entity_id)
	elif not list.is_empty():
		_entity_opt.select(0)
		_load_entity(str(list[0].get("id", "")))

func sync_selection(eid: String) -> void:
	if eid.is_empty() or not StateRegistry.has_entity(eid):
		return
	_loading_form = true
	_select_text(_entity_opt, eid)
	_loading_form = false
	_load_entity(eid)

func _load_entity(eid: String) -> void:
	var ent: Dictionary = StateRegistry.get_entity(eid)
	if ent.is_empty():
		return
	_loading_form = true
	_select_text(_model_opt, str(ent.get("model", "primitive_building_box")))
	_select_text(_tex_opt, str(ent.get("texture", "npc" if str(ent.get("category", "")) == "character" else "building")))
	var cm_str: String = str(ent.get("collider_model", ""))
	_select_text(_collider_opt, "(none)" if cm_str.is_empty() else cm_str)
	_select_text(_col_mode_opt, str(ent.get("collision", "trimesh")))
	var dlg_s: String = str(ent.get("dialogue", ""))
	_select_text(_dlg_opt, "(none)" if dlg_s.is_empty() else dlg_s)

	var tint_raw: Variant = ent.get("tint", null)
	if tint_raw is Array and (tint_raw as Array).size() >= 3:
		var a: Array = tint_raw as Array
		_tint_btn.color = Color(float(a[0]), float(a[1]), float(a[2]), 1.0)
	else:
		_tint_btn.color = Color(0.88, 0.85, 0.80)

	var sc: Vector3 = StateRegistry.arr_to_vec3(ent.get("scale", [1.0, 1.0, 1.0]), Vector3.ONE)
	_scale_x.value = sc.x
	_scale_y.value = sc.y
	_scale_z.value = sc.z
	_rot_spin.value = float(ent.get("rot_y", 0.0))
	_hp_spin.value = float(ent.get("max_hp", 100.0))

	_attachments.clear()
	var raw_att: Variant = ent.get("attachments", [])
	if raw_att is Array:
		for p_v: Variant in (raw_att as Array):
			if p_v is Dictionary:
				_attachments.append((p_v as Dictionary).duplicate(true))
	_rebuild_parts_list()
	_loading_form = false

func _on_apply_changes() -> void:
	var eid: String = _current_entity_id()
	if eid.is_empty():
		return
	var col_m: String = _collider_opt.get_item_text(_collider_opt.selected) if _collider_opt.item_count > 0 else "(none)"
	var dlg_s: String = _dlg_opt.get_item_text(_dlg_opt.selected) if _dlg_opt.item_count > 0 else "(none)"
	var cmd: Dictionary = {
		"action": "update_entity",
		"id": eid,
		"model": _model_opt.get_item_text(_model_opt.selected),
		"texture": _tex_opt.get_item_text(_tex_opt.selected),
		"collider_model": "" if col_m == "(none)" else col_m,
		"collision": _col_mode_opt.get_item_text(_col_mode_opt.selected),
		"tint": [snappedf(_tint_btn.color.r, 0.01), snappedf(_tint_btn.color.g, 0.01), snappedf(_tint_btn.color.b, 0.01)],
		"scale": [snappedf(_scale_x.value, 0.01), snappedf(_scale_y.value, 0.01), snappedf(_scale_z.value, 0.01)],
		"rot_y": snappedf(_rot_spin.value, 0.1),
		"max_hp": _hp_spin.value,
		"hp": _hp_spin.value,
		"dialogue": "" if dlg_s == "(none)" else dlg_s,
		"attachments": _attachments.duplicate(true),
	}
	if CommandBus.execute(cmd):
		_status_lbl.text = "Updated '%s' (%s, tex: %s, parts: %d)." % [eid, str(cmd["model"]), str(cmd["texture"]), _attachments.size()]

func _quick_attach(model_name: String, offset: Vector3, s: float, tint: Color) -> void:
	_attachments.append({
		"model": model_name,
		"texture": "building",
		"tint": [snappedf(tint.r, 0.01), snappedf(tint.g, 0.01), snappedf(tint.b, 0.01)],
		"offset": StateRegistry.vec3_to_arr(offset),
		"scale": [s, s, s],
		"rot": [0.0, 0.0, 0.0],
	})
	_rebuild_parts_list()
	_on_apply_changes()

func _on_attach_custom_part() -> void:
	var s: float = _part_scale.value
	_attachments.append({
		"model": _part_model_opt.get_item_text(_part_model_opt.selected),
		"texture": _part_tex_opt.get_item_text(_part_tex_opt.selected),
		"tint": [snappedf(_part_tint_btn.color.r, 0.01), snappedf(_part_tint_btn.color.g, 0.01), snappedf(_part_tint_btn.color.b, 0.01)],
		"offset": [snappedf(_part_ox.value, 0.01), snappedf(_part_oy.value, 0.01), snappedf(_part_oz.value, 0.01)],
		"scale": [s, s, s],
		"rot": [0.0, 0.0, 0.0],
	})
	_rebuild_parts_list()
	_on_apply_changes()

func _on_remove_part() -> void:
	var sel: PackedInt32Array = _parts_list.get_selected_items()
	if sel.is_empty():
		return
	var idx: int = sel[0]
	if idx >= 0 and idx < _attachments.size():
		_attachments.remove_at(idx)
		_rebuild_parts_list()
		_on_apply_changes()

func _rebuild_parts_list() -> void:
	_parts_list.clear()
	for i: int in range(_attachments.size()):
		var p: Dictionary = _attachments[i]
		var off: Array = p.get("offset", [0, 0, 0])
		_parts_list.add_item("#%d %s (tex:%s) @ %s" % [i + 1, str(p.get("model", "")), str(p.get("texture", "")), str(off)])

func _on_save_prefab() -> void:
	var eid: String = _current_entity_id()
	if eid.is_empty():
		return
	var pname: String = _prefab_edit.text.strip_edges()
	if pname.is_empty():
		pname = eid
	var res: Dictionary = ProjectLayout.save_prefab(pname, StateRegistry.get_entity(eid))
	if bool(res.get("ok", false)):
		_status_lbl.text = "Saved prefab '%s' (with model, texture & %d parts)!" % [str(res.get("name", pname)), _attachments.size()]
		assets_imported.emit()

func _open_file_picker(target: String) -> void:
	_import_target = target
	_file_dialog.clear_filters()
	if target == "model":
		_file_dialog.title = "Import External 3D Model (.glb / .gltf) & Apply"
		_file_dialog.add_filter("*.glb,*.gltf ; 3D Models (glTF)")
	else:
		_file_dialog.title = "Import External Texture (.png / .jpg / .webp) & Apply"
		_file_dialog.add_filter("*.png,*.jpg,*.jpeg,*.webp ; Textures")
	_file_dialog.popup_centered()

func _on_file_imported(path: String) -> void:
	var cat: String = "models" if _import_target == "model" else "textures_high"
	var res: Dictionary = ProjectLayout.import_file(path, cat)
	if not bool(res.get("ok", false)):
		_status_lbl.text = "Import failed: %s" % str(res.get("error", ""))
		return
	var fname: String = str(res.get("filename", ""))
	refresh_all()
	assets_imported.emit()
	if _import_target == "model":
		_select_text(_model_opt, fname)
	else:
		_select_text(_tex_opt, fname.get_basename())
	_on_apply_changes()
	_status_lbl.text = "Imported '%s' and applied live to '%s'!" % [fname, _current_entity_id()]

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

func _spin(lo: float, hi: float, st: float, val: float) -> SpinBox:
	var s: SpinBox = SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = val
	return s

func _select_text(opt: OptionButton, target: String) -> void:
	if opt == null:
		return
	for i: int in range(opt.item_count):
		if opt.get_item_text(i) == target:
			opt.select(i)
			return
