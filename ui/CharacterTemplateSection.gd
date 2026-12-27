class_name CharacterTemplateSection
extends VBoxContainer

var _list: ItemList = null
var _templates: Array[Dictionary] = []
var _editing_id: String = ""

var _name_edit: LineEdit = null
var _role_edit: LineEdit = null
var _model_opt: OptionButton = null
var _tex_opt: OptionButton = null
var _host_opt: OptionButton = null
var _move_opt: OptionButton = null
var _dlg_opt: OptionButton = null
var _hp_spin: SpinBox = null
var _spd_spin: SpinBox = null
var _dmg_spin: SpinBox = null
var _scale_spin: SpinBox = null
var _tint_btn: ColorPickerButton = null
var _notes_edit: LineEdit = null
var _status_lbl: Label = null

func setup() -> void:
	add_theme_constant_override("separation", 5)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	refresh_templates()

func _build_ui() -> void:
	var split: VBoxContainer = VBoxContainer.new()
	split.add_theme_constant_override("separation", 5)
	add_child(split)

	var top_bar: HBoxContainer = HBoxContainer.new()
	var btn_new: Button = Button.new()
	btn_new.text = "+ New"
	btn_new.pressed.connect(_on_new)
	top_bar.add_child(btn_new)

	var btn_dup: Button = Button.new()
	btn_dup.text = "Duplicate"
	btn_dup.pressed.connect(_on_duplicate)
	top_bar.add_child(btn_dup)

	var btn_del: Button = Button.new()
	btn_del.text = "Remove"
	btn_del.pressed.connect(_on_delete)
	top_bar.add_child(btn_del)

	var btn_spawn: Button = Button.new()
	btn_spawn.text = "Spawn Ahead"
	btn_spawn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_spawn.pressed.connect(_on_spawn_selected)
	top_bar.add_child(btn_spawn)
	split.add_child(top_bar)

	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0.0, 130.0)
	_list.item_selected.connect(_on_selected)
	split.add_child(_list)

	split.add_child(HSeparator.new())

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	split.add_child(grid)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Template Name (e.g. Gate Captain)"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Name:", _name_edit)

	_role_edit = LineEdit.new()
	_role_edit.placeholder_text = "guard / enemy / ally / boss"
	_add_field(grid, "Role:", _role_edit)

	_model_opt = OptionButton.new()
	_model_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Model:", _model_opt)

	_tex_opt = OptionButton.new()
	_tex_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Texture:", _tex_opt)

	_host_opt = OptionButton.new()
	for h: String in CommandBus.VALID_HOSTILITY:
		_host_opt.add_item(h)
	_add_field(grid, "Hostility:", _host_opt)

	_move_opt = OptionButton.new()
	for m: String in CommandBus.VALID_MOVEMENT_MODES:
		_move_opt.add_item(m)
	_add_field(grid, "Movement:", _move_opt)

	_hp_spin = _make_spin(1.0, 5000.0, 10.0, 100.0)
	_add_field(grid, "Max HP:", _hp_spin)

	_spd_spin = _make_spin(0.5, 20.0, 0.2, 3.8)
	_add_field(grid, "Move Speed:", _spd_spin)

	_dmg_spin = _make_spin(0.0, 200.0, 1.0, 10.0)
	_add_field(grid, "Melee Damage:", _dmg_spin)

	_scale_spin = _make_spin(0.3, 4.0, 0.05, 1.0)
	_add_field(grid, "Body Scale:", _scale_spin)

	_dlg_opt = OptionButton.new()
	_dlg_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Dialogue:", _dlg_opt)

	_tint_btn = ColorPickerButton.new()
	_tint_btn.color = Color(0.88, 0.85, 0.80)
	_add_field(grid, "Tint Color:", _tint_btn)

	_notes_edit = LineEdit.new()
	_notes_edit.placeholder_text = "Optional notes..."
	_add_field(grid, "Notes:", _notes_edit)

	var save_row: HBoxContainer = HBoxContainer.new()
	var btn_save: Button = Button.new()
	btn_save.text = "Save Template"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.pressed.connect(_on_save)
	save_row.add_child(btn_save)

	var btn_ref: Button = Button.new()
	btn_ref.text = "Refresh Assets"
	btn_ref.pressed.connect(_refresh_dropdowns)
	save_row.add_child(btn_ref)
	split.add_child(save_row)

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_lbl.text = "Pick a template to edit, duplicate, remove, or spawn."
	split.add_child(_status_lbl)

func refresh_templates() -> void:
	_refresh_dropdowns()
	_templates = CharacterTemplateStore.load_all()
	if _list == null:
		return
	_list.clear()
	var sel_idx: int = -1
	for i: int in range(_templates.size()):
		var t: Dictionary = _templates[i]
		var tid: String = str(t.get("id", ""))
		_list.add_item("%s [%s] — HP %.0f · %s · %.1fx" % [
			str(t.get("name", tid)),
			str(t.get("role", "npc")),
			float(t.get("max_hp", 100.0)),
			str(t.get("hostility", "neutral")),
			float(t.get("scale", 1.0)),
		])
		if tid == _editing_id:
			sel_idx = i
	if sel_idx >= 0:
		_list.select(sel_idx)
		_load_into_form(_templates[sel_idx])
	elif not _templates.is_empty():
		_list.select(0)
		_load_into_form(_templates[0])

func _refresh_dropdowns() -> void:
	if _model_opt != null:
		_model_opt.clear()
		for m: String in AssetScanner.scan_models():
			if not m.contains("fluid"):
				_model_opt.add_item(m)
	if _tex_opt != null:
		_tex_opt.clear()
		_tex_opt.add_item("npc")
		_tex_opt.add_item("building")
		_tex_opt.add_item("floor")
		var tex_dir: String = Persistence.resolve_path("res://assets/textures/high")
		var d: DirAccess = DirAccess.open(tex_dir)
		if d != null:
			d.list_dir_begin()
			var f: String = d.get_next()
			while not f.is_empty():
				if not d.current_is_dir() and (f.ends_with(".png") or f.ends_with(".jpg")):
					var base: String = f.get_basename()
					if base != "npc" and base != "building" and base != "floor":
						_tex_opt.add_item(base)
				f = d.get_next()
			d.list_dir_end()
	if _dlg_opt != null:
		_dlg_opt.clear()
		_dlg_opt.add_item("(none)")
		for dlg: String in DialogueStore.list_dialogues():
			_dlg_opt.add_item(dlg)

func _load_into_form(t: Dictionary) -> void:
	_editing_id = str(t.get("id", ""))
	_name_edit.text = str(t.get("name", ""))
	_role_edit.text = str(t.get("role", "npc"))
	_select_text(_model_opt, str(t.get("model", "primitive_npc_capsule")))
	_select_text(_tex_opt, str(t.get("texture", "npc")))
	_select_text(_host_opt, str(t.get("hostility", "neutral")))
	_select_text(_move_opt, str(t.get("movement_mode", "static")))
	var dlg: String = str(t.get("dialogue", ""))
	_select_text(_dlg_opt, "(none)" if dlg.is_empty() else dlg)
	_hp_spin.value = float(t.get("max_hp", 100.0))
	_spd_spin.value = float(t.get("move_speed", 3.8))
	_dmg_spin.value = float(t.get("damage", 10.0))
	_scale_spin.value = float(t.get("scale", 1.0))
	var tint_arr: Variant = t.get("tint", [0.88, 0.85, 0.80])
	if tint_arr is Array and (tint_arr as Array).size() >= 3:
		var a: Array = tint_arr as Array
		_tint_btn.color = Color(float(a[0]), float(a[1]), float(a[2]), 1.0)
	_notes_edit.text = str(t.get("notes", ""))

func _on_selected(idx: int) -> void:
	if idx >= 0 and idx < _templates.size():
		_load_into_form(_templates[idx])

func _on_new() -> void:
	_editing_id = ""
	_name_edit.text = "New Character"
	_role_edit.text = "npc"
	_hp_spin.value = 100.0
	_spd_spin.value = 3.8
	_dmg_spin.value = 10.0
	_scale_spin.value = 1.0
	_tint_btn.color = Color(0.85, 0.72, 0.42)
	_notes_edit.text = ""
	_status_lbl.text = "Edit fields and click 'Save Template' to create it."

func _on_save() -> void:
	var nm: String = _name_edit.text.strip_edges()
	if nm.is_empty():
		_status_lbl.text = "Enter a template name first."
		return
	var dlg_sel: String = _dlg_opt.get_item_text(_dlg_opt.selected) if _dlg_opt.item_count > 0 else "(none)"
	var payload: Dictionary = {
		"id": _editing_id,
		"name": nm,
		"role": _role_edit.text.strip_edges(),
		"model": _model_opt.get_item_text(_model_opt.selected) if _model_opt.item_count > 0 else "primitive_npc_capsule",
		"texture": _tex_opt.get_item_text(_tex_opt.selected) if _tex_opt.item_count > 0 else "npc",
		"hostility": _host_opt.get_item_text(_host_opt.selected) if _host_opt.item_count > 0 else "neutral",
		"movement_mode": _move_opt.get_item_text(_move_opt.selected) if _move_opt.item_count > 0 else "static",
		"hp": _hp_spin.value,
		"max_hp": _hp_spin.value,
		"move_speed": _spd_spin.value,
		"damage": _dmg_spin.value,
		"scale": _scale_spin.value,
		"tint": [snappedf(_tint_btn.color.r, 0.01), snappedf(_tint_btn.color.g, 0.01), snappedf(_tint_btn.color.b, 0.01)],
		"dialogue": "" if dlg_sel == "(none)" else dlg_sel,
		"notes": _notes_edit.text.strip_edges(),
	}
	var res: Dictionary = CharacterTemplateStore.upsert_template(payload)
	if bool(res.get("ok", false)):
		_editing_id = str((res["template"] as Dictionary)["id"])
		refresh_templates()
		_status_lbl.text = "Saved template '%s' (%s)." % [nm, _editing_id]

func _on_duplicate() -> void:
	if _editing_id.is_empty():
		return
	var res: Dictionary = CharacterTemplateStore.duplicate_template(_editing_id)
	if bool(res.get("ok", false)):
		_editing_id = str((res["template"] as Dictionary)["id"])
		refresh_templates()
		_status_lbl.text = "Duplicated template -> '%s'." % _editing_id

func _on_delete() -> void:
	if _editing_id.is_empty():
		return
	var old_id: String = _editing_id
	if CharacterTemplateStore.delete_template(old_id):
		_editing_id = ""
		refresh_templates()
		_status_lbl.text = "Removed template '%s'." % old_id

func _on_spawn_selected() -> void:
	if _editing_id.is_empty():
		_status_lbl.text = "Save or select a template first."
		return
	var base_p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 6.0]))
	var spawn_p: Vector3 = base_p + Vector3(0.0, 0.0, -4.0)
	if CommandBus.execute({"action": "spawn_template", "template_id": _editing_id, "pos": StateRegistry.vec3_to_arr(spawn_p)}):
		_status_lbl.text = "Spawned '%s' ahead of player." % _editing_id

func _add_field(grid: GridContainer, label_txt: String, ctrl: Control) -> void:
	var lbl: Label = Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(105.0, 0.0)
	grid.add_child(lbl)
	grid.add_child(ctrl)

func _make_spin(lo: float, hi: float, st: float, val: float) -> SpinBox:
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
