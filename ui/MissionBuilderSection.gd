class_name MissionBuilderSection
extends VBoxContainer

signal open_cutscene_requested(cutscene_file: String)

var _list: ItemList = null
var _missions: Array[Dictionary] = []
var _editing_id: String = ""
var _conditions: Array[Dictionary] = []

var _title_edit: LineEdit = null
var _desc_edit: LineEdit = null
var _intro_opt: OptionButton = null
var _outro_opt: OptionButton = null
var _next_opt: OptionButton = null
var _cond_box: VBoxContainer = null
var _status_lbl: Label = null

func setup() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	refresh_all()

func _build_ui() -> void:
	var bar: HBoxContainer = HBoxContainer.new()
	var btn_new: Button = Button.new()
	btn_new.text = "+ New Mission"
	btn_new.pressed.connect(_on_new)
	bar.add_child(btn_new)

	var btn_dup: Button = Button.new()
	btn_dup.text = "Duplicate"
	btn_dup.pressed.connect(_on_duplicate)
	bar.add_child(btn_dup)

	var btn_del: Button = Button.new()
	btn_del.text = "Remove"
	btn_del.pressed.connect(_on_delete)
	bar.add_child(btn_del)

	var btn_start: Button = Button.new()
	btn_start.text = "Start Live"
	btn_start.pressed.connect(func() -> void:
		if not _editing_id.is_empty():
			CommandBus.execute({"action": "start_mission", "mission_id": _editing_id})
			_status_lbl.text = "Started mission '%s'!" % _editing_id
	)
	bar.add_child(btn_start)

	var btn_done: Button = Button.new()
	btn_done.text = "Force Complete"
	btn_done.pressed.connect(func() -> void:
		CommandBus.execute({"action": "complete_mission", "mission_id": _editing_id})
		_status_lbl.text = "Completed mission '%s'." % _editing_id
	)
	bar.add_child(btn_done)

	var btn_rst: Button = Button.new()
	btn_rst.text = "Reset"
	btn_rst.pressed.connect(func() -> void:
		CommandBus.execute({"action": "reset_missions"})
		_status_lbl.text = "Reset active mission tracker."
	)
	bar.add_child(btn_rst)
	add_child(bar)

	var split: HSplitContainer = HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(split)

	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(260.0, 260.0)
	_list.item_selected.connect(_on_selected)
	split.add_child(_list)

	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	split.add_child(right)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	right.add_child(grid)

	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Mission Title"
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Title:", _title_edit)

	_desc_edit = LineEdit.new()
	_desc_edit.placeholder_text = "Short player objective..."
	_desc_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Description:", _desc_edit)

	var intro_row: HBoxContainer = HBoxContainer.new()
	_intro_opt = OptionButton.new()
	_intro_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_row.add_child(_intro_opt)
	var btn_prev_in: Button = Button.new()
	btn_prev_in.text = "Play"
	btn_prev_in.pressed.connect(func() -> void: _preview_cutscene(_intro_opt))
	intro_row.add_child(btn_prev_in)
	_add_field(grid, "Intro Cutscene:", intro_row)

	var outro_row: HBoxContainer = HBoxContainer.new()
	_outro_opt = OptionButton.new()
	_outro_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outro_row.add_child(_outro_opt)
	var btn_prev_out: Button = Button.new()
	btn_prev_out.text = "Play"
	btn_prev_out.pressed.connect(func() -> void: _preview_cutscene(_outro_opt))
	outro_row.add_child(btn_prev_out)
	_add_field(grid, "Outro Cutscene:", outro_row)

	_next_opt = OptionButton.new()
	_next_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(grid, "Next Mission:", _next_opt)

	var cond_hdr: HBoxContainer = HBoxContainer.new()
	var cond_lbl: Label = Label.new()
	cond_lbl.text = "Mission Conditions (all must pass to complete):"
	cond_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cond_hdr.add_child(cond_lbl)
	var btn_add_c: Button = Button.new()
	btn_add_c.text = "+ Add Condition"
	btn_add_c.pressed.connect(func() -> void:
		_conditions.append({"type": "on_hit", "target": "guard_01", "count": 1, "radius": 4.0, "label": "Hit guard_01"})
		_rebuild_conditions_ui()
	)
	cond_hdr.add_child(btn_add_c)
	right.add_child(cond_hdr)

	_cond_box = VBoxContainer.new()
	_cond_box.add_theme_constant_override("separation", 4)
	right.add_child(_cond_box)

	var save_row: HBoxContainer = HBoxContainer.new()
	var btn_save: Button = Button.new()
	btn_save.text = "Save Mission"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.pressed.connect(_on_save)
	save_row.add_child(btn_save)

	var btn_jump_cs: Button = Button.new()
	btn_jump_cs.text = "Edit Intro Cutscene"
	btn_jump_cs.pressed.connect(func() -> void:
		var sel: String = _intro_opt.get_item_text(_intro_opt.selected) if _intro_opt.item_count > 0 else ""
		if not sel.is_empty() and sel != "(none)":
			open_cutscene_requested.emit(sel)
	)
	save_row.add_child(btn_jump_cs)
	right.add_child(save_row)

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_lbl.text = "Add missions, set conditions, and map Intro/Outro cutscenes here."
	add_child(_status_lbl)

func refresh_all() -> void:
	_missions = MissionStore.load_all()
	var cs_files: Array[String] = Persistence.list_cutscenes()
	for opt: OptionButton in [_intro_opt, _outro_opt]:
		if opt == null:
			continue
		opt.clear()
		opt.add_item("(none)")
		for f: String in cs_files:
			opt.add_item(f)
	if _next_opt != null:
		_next_opt.clear()
		_next_opt.add_item("(none)")
		for m: Dictionary in _missions:
			_next_opt.add_item(str(m.get("id", "")))
	if _list == null:
		return
	_list.clear()
	var sel_idx: int = -1
	for i: int in range(_missions.size()):
		var m: Dictionary = _missions[i]
		var mid: String = str(m.get("id", ""))
		var intro: String = str(m.get("intro_cutscene", ""))
		var outro: String = str(m.get("outro_cutscene", ""))
		var tag: String = ""
		if not intro.is_empty():
			tag += " [In]"
		if not outro.is_empty():
			tag += " [Out]"
		var ccount: int = (m.get("conditions", []) as Array).size() if m.get("conditions", []) is Array else 0
		_list.add_item("%s (%d cond)%s" % [str(m.get("title", mid)), ccount, tag])
		if mid == _editing_id:
			sel_idx = i
	if sel_idx >= 0:
		_list.select(sel_idx)
		_load_into_form(_missions[sel_idx])
	elif not _missions.is_empty():
		_list.select(0)
		_load_into_form(_missions[0])

func _load_into_form(m: Dictionary) -> void:
	_editing_id = str(m.get("id", ""))
	_title_edit.text = str(m.get("title", ""))
	_desc_edit.text = str(m.get("description", ""))
	var intro: String = str(m.get("intro_cutscene", ""))
	var outro: String = str(m.get("outro_cutscene", ""))
	var nxt: String = str(m.get("next_mission", ""))
	_select_text(_intro_opt, "(none)" if intro.is_empty() else intro)
	_select_text(_outro_opt, "(none)" if outro.is_empty() else outro)
	_select_text(_next_opt, "(none)" if nxt.is_empty() else nxt)
	_conditions.clear()
	var raw_c: Variant = m.get("conditions", [])
	if raw_c is Array:
		for c_v: Variant in (raw_c as Array):
			if c_v is Dictionary:
				_conditions.append((c_v as Dictionary).duplicate(true))
	_rebuild_conditions_ui()

func _rebuild_conditions_ui() -> void:
	for ch: Node in _cond_box.get_children():
		ch.queue_free()
	if _conditions.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(No conditions yet — click '+ Add Condition')"
		_cond_box.add_child(empty_lbl)
		return
	for i: int in range(_conditions.size()):
		var idx: int = i
		var cond: Dictionary = _conditions[idx]
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)

		var type_opt: OptionButton = OptionButton.new()
		for ct: String in MissionStore.CONDITION_TYPES:
			type_opt.add_item(ct)
		_select_text(type_opt, str(cond.get("type", "on_hit")))
		type_opt.item_selected.connect(func(sel: int) -> void:
			_conditions[idx]["type"] = MissionStore.CONDITION_TYPES[sel]
		)
		row.add_child(type_opt)

		var tgt_edit: LineEdit = LineEdit.new()
		tgt_edit.placeholder_text = "target id / file"
		tgt_edit.text = str(cond.get("target", ""))
		tgt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tgt_edit.text_changed.connect(func(txt: String) -> void:
			_conditions[idx]["target"] = txt
		)
		row.add_child(tgt_edit)

		var cnt_spin: SpinBox = SpinBox.new()
		cnt_spin.min_value = 1
		cnt_spin.max_value = 50
		cnt_spin.value = int(cond.get("count", 1))
		cnt_spin.value_changed.connect(func(v: float) -> void:
			_conditions[idx]["count"] = int(v)
		)
		row.add_child(cnt_spin)

		var lbl_edit: LineEdit = LineEdit.new()
		lbl_edit.placeholder_text = "HUD objective label"
		lbl_edit.text = str(cond.get("label", ""))
		lbl_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_edit.text_changed.connect(func(txt: String) -> void:
			_conditions[idx]["label"] = txt
		)
		row.add_child(lbl_edit)

		var btn_rm: Button = Button.new()
		btn_rm.text = "✕"
		btn_rm.pressed.connect(func() -> void:
			_conditions.remove_at(idx)
			_rebuild_conditions_ui()
		)
		row.add_child(btn_rm)
		_cond_box.add_child(row)

func _on_selected(idx: int) -> void:
	if idx >= 0 and idx < _missions.size():
		_load_into_form(_missions[idx])

func _on_new() -> void:
	_editing_id = ""
	_title_edit.text = "New Mission"
	_desc_edit.text = "Describe the objective..."
	_select_text(_intro_opt, "(none)")
	_select_text(_outro_opt, "(none)")
	_select_text(_next_opt, "(none)")
	_conditions = [{"type": "on_hit", "target": "guard_01", "count": 1, "radius": 4.0, "label": "Hit guard_01"}]
	_rebuild_conditions_ui()
	_status_lbl.text = "Edit mission details and click 'Save Mission'."

func _on_save() -> void:
	var t: String = _title_edit.text.strip_edges()
	if t.is_empty():
		_status_lbl.text = "Enter a mission title first."
		return
	var intro: String = _intro_opt.get_item_text(_intro_opt.selected) if _intro_opt.item_count > 0 else "(none)"
	var outro: String = _outro_opt.get_item_text(_outro_opt.selected) if _outro_opt.item_count > 0 else "(none)"
	var nxt: String = _next_opt.get_item_text(_next_opt.selected) if _next_opt.item_count > 0 else "(none)"
	var res: Dictionary = MissionStore.upsert_mission({
		"id": _editing_id,
		"title": t,
		"description": _desc_edit.text.strip_edges(),
		"intro_cutscene": "" if intro == "(none)" else intro,
		"outro_cutscene": "" if outro == "(none)" else outro,
		"next_mission": "" if nxt == "(none)" else nxt,
		"conditions": _conditions.duplicate(true),
	})
	if bool(res.get("ok", false)):
		_editing_id = str((res["mission"] as Dictionary)["id"])
		CommandBus.missions_updated.emit()
		refresh_all()
		_status_lbl.text = "Saved mission '%s' (%s)." % [t, _editing_id]

func _on_duplicate() -> void:
	if _editing_id.is_empty():
		return
	var res: Dictionary = MissionStore.duplicate_mission(_editing_id)
	if bool(res.get("ok", false)):
		_editing_id = str((res["mission"] as Dictionary)["id"])
		CommandBus.missions_updated.emit()
		refresh_all()
		_status_lbl.text = "Duplicated mission -> '%s'." % _editing_id

func _on_delete() -> void:
	if _editing_id.is_empty():
		return
	var old_id: String = _editing_id
	if MissionStore.delete_mission(old_id):
		_editing_id = ""
		CommandBus.missions_updated.emit()
		refresh_all()
		_status_lbl.text = "Removed mission '%s'." % old_id

func _preview_cutscene(opt: OptionButton) -> void:
	if opt == null or opt.item_count == 0:
		return
	var fname: String = opt.get_item_text(opt.selected)
	if fname != "(none)" and not fname.is_empty():
		CommandBus.execute({"action": "play_cutscene", "cutscene_id": fname})

func _add_field(grid: GridContainer, label_txt: String, ctrl: Control) -> void:
	var lbl: Label = Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(115.0, 0.0)
	grid.add_child(lbl)
	grid.add_child(ctrl)

func _select_text(opt: OptionButton, target: String) -> void:
	if opt == null:
		return
	for i: int in range(opt.item_count):
		if opt.get_item_text(i) == target:
			opt.select(i)
			return
