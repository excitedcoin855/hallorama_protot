class_name DevMenu
extends PanelContainer

enum EditMode { SPAWN, SELECT, ADD_WAYPOINT, DELETE }

var current_mode: EditMode = EditMode.SPAWN
var _asset_opt: OptionButton = null
var _mode_label: Label = null
var _selected_label: Label = null
var _hostility_opt: OptionButton = null
var _movement_opt: OptionButton = null
var _status_label: Label = null
var _entity_list_opt: OptionButton = null
var _grid_snap_chk: CheckBox = null
var _rot_spin: SpinBox = null
var _search_edit: LineEdit = null
var _prefab_edit: LineEdit = null
var _region_opt: OptionButton = null
var _camera_rig: CameraRig = null
var _template_section: CharacterTemplateSection = null
var _entity_editor: EntityEditorSection = null
var _tabs: TabContainer = null

func setup(camera_rig: CameraRig) -> void:
	_camera_rig = camera_rig
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(500.0, 520.0)
	UITheme.style_panel(self, Color(0.22, 0.74, 0.96, 0.9))
	_build_ui()
	CommandBus.entity_spawned.connect(_on_entities_changed)
	CommandBus.entity_updated.connect(func(_id: String, _d: Dictionary) -> void: refresh_entities())
	CommandBus.entity_deleted.connect(_on_entity_deleted)
	CommandBus.hostility_changed.connect(_on_hostility_changed)
	CommandBus.movement_mode_changed.connect(_on_movement_changed)
	refresh_entities()

func refresh_templates() -> void:
	if _template_section != null:
		_template_section.refresh_templates()
	if _entity_editor != null:
		_entity_editor.refresh_all()

func _build_ui() -> void:
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tabs)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "World & Spawner"
	vbox.add_theme_constant_override("separation", 6)
	_tabs.add_child(vbox)

	_template_section = CharacterTemplateSection.new()
	_template_section.name = "Character Templates"
	_tabs.add_child(_template_section)
	_template_section.setup()

	_entity_editor = EntityEditorSection.new()
	_entity_editor.name = "Entity Editor"
	_tabs.add_child(_entity_editor)
	_entity_editor.setup()
	_entity_editor.pick_in_world_requested.connect(func() -> void:
		_set_mode(EditMode.SELECT)
		if _tabs != null:
			_tabs.current_tab = 0
	)
	_entity_editor.assets_imported.connect(func() -> void: refresh_assets())

	var title: Label = Label.new()
	title.text = "F1 — Dev Menu (Spawner, Prefabs & Regions)"
	vbox.add_child(title)

	# Search / filter assets + rescan
	var search_row: HBoxContainer = HBoxContainer.new()
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Filter models & prefabs..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(func(_t: String) -> void: refresh_assets())
	search_row.add_child(_search_edit)
	var btn_rescan_a: Button = Button.new()
	btn_rescan_a.text = "Rescan"
	btn_rescan_a.pressed.connect(refresh_assets)
	search_row.add_child(btn_rescan_a)
	vbox.add_child(search_row)

	# Asset selector
	var asset_row: HBoxContainer = HBoxContainer.new()
	var asset_lbl: Label = Label.new()
	asset_lbl.text = "Asset:"
	asset_row.add_child(asset_lbl)
	_asset_opt = OptionButton.new()
	_asset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asset_row.add_child(_asset_opt)
	vbox.add_child(asset_row)
	refresh_assets()

	# Mode buttons
	var modes_row: HBoxContainer = HBoxContainer.new()
	var btn_spawn: Button = Button.new()
	btn_spawn.text = "Spawn"
	btn_spawn.pressed.connect(func() -> void: _set_mode(EditMode.SPAWN))
	modes_row.add_child(btn_spawn)

	var btn_select: Button = Button.new()
	btn_select.text = "Select"
	btn_select.pressed.connect(func() -> void: _set_mode(EditMode.SELECT))
	modes_row.add_child(btn_select)

	var btn_wp: Button = Button.new()
	btn_wp.text = "Waypoint"
	btn_wp.pressed.connect(func() -> void: _set_mode(EditMode.ADD_WAYPOINT))
	modes_row.add_child(btn_wp)

	var btn_del: Button = Button.new()
	btn_del.text = "Delete"
	btn_del.pressed.connect(func() -> void: _set_mode(EditMode.DELETE))
	modes_row.add_child(btn_del)
	vbox.add_child(modes_row)

	_mode_label = Label.new()
	_mode_label.text = "Mode: SPAWN (Click world to place)"
	vbox.add_child(_mode_label)

	vbox.add_child(HSeparator.new())

	# Entity picker
	var sel_row: HBoxContainer = HBoxContainer.new()
	var sel_lbl: Label = Label.new()
	sel_lbl.text = "Entity:"
	sel_row.add_child(sel_lbl)
	_entity_list_opt = OptionButton.new()
	_entity_list_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entity_list_opt.item_selected.connect(_on_entity_dropdown_selected)
	sel_row.add_child(_entity_list_opt)
	vbox.add_child(sel_row)

	_selected_label = Label.new()
	_selected_label.text = "Selected: (none)"
	vbox.add_child(_selected_label)

	# Hostility selector
	var host_row: HBoxContainer = HBoxContainer.new()
	var host_lbl: Label = Label.new()
	host_lbl.text = "Hostility:"
	host_row.add_child(host_lbl)
	_hostility_opt = OptionButton.new()
	_hostility_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for h: String in CommandBus.VALID_HOSTILITY:
		_hostility_opt.add_item(h)
	_hostility_opt.item_selected.connect(_on_hostility_picked)
	host_row.add_child(_hostility_opt)
	vbox.add_child(host_row)

	# Movement Mode selector
	var mov_row: HBoxContainer = HBoxContainer.new()
	var mov_lbl: Label = Label.new()
	mov_lbl.text = "Movement:"
	mov_row.add_child(mov_lbl)
	_movement_opt = OptionButton.new()
	_movement_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m: String in CommandBus.VALID_MOVEMENT_MODES:
		_movement_opt.add_item(m)
	_movement_opt.item_selected.connect(_on_movement_picked)
	mov_row.add_child(_movement_opt)
	vbox.add_child(mov_row)

	var actions_row: HBoxContainer = HBoxContainer.new()
	var btn_clear_wp: Button = Button.new()
	btn_clear_wp.text = "Clear Waypoints"
	btn_clear_wp.pressed.connect(_on_clear_waypoints)
	actions_row.add_child(btn_clear_wp)

	var btn_delete_sel: Button = Button.new()
	btn_delete_sel.text = "Delete"
	btn_delete_sel.pressed.connect(_on_delete_selected)
	actions_row.add_child(btn_delete_sel)

	var btn_dup_sel: Button = Button.new()
	btn_dup_sel.text = "Duplicate"
	btn_dup_sel.pressed.connect(func() -> void:
		var eid: String = StateRegistry.selected_entity_id
		if eid.is_empty() or not StateRegistry.has_entity(eid):
			return
		var copy: Dictionary = StateRegistry.get_entity(eid)
		copy.erase("id")
		copy["action"] = "spawn_entity"
		var p: Vector3 = StateRegistry.arr_to_vec3(copy.get("pos", [0.0, 0.0, 0.0])) + Vector3(2.0, 0.0, 0.0)
		copy["pos"] = StateRegistry.vec3_to_arr(p)
		if CommandBus.execute(copy):
			_status_label.text = "Duplicated %s" % eid
	)
	actions_row.add_child(btn_dup_sel)

	var btn_bring: Button = Button.new()
	btn_bring.text = "Bring Here"
	btn_bring.pressed.connect(func() -> void:
		var eid: String = StateRegistry.selected_entity_id
		if eid.is_empty() or not StateRegistry.has_entity(eid):
			return
		var target_p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 6.0])) + Vector3(0.0, 0.0, -3.5)
		CommandBus.execute({"action": "teleport_entity", "id": eid, "pos": StateRegistry.vec3_to_arr(target_p)})
		_status_label.text = "Brought %s in front of player." % eid
	)
	actions_row.add_child(btn_bring)
	vbox.add_child(actions_row)

	vbox.add_child(HSeparator.new())

	# Region / Biome preset switcher
	var reg_row: HBoxContainer = HBoxContainer.new()
	var reg_lbl: Label = Label.new()
	reg_lbl.text = "Region:"
	reg_row.add_child(reg_lbl)
	_region_opt = OptionButton.new()
	_region_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg_row.add_child(_region_opt)
	refresh_regions()
	var btn_load_reg: Button = Button.new()
	btn_load_reg.text = "Load"
	btn_load_reg.pressed.connect(func() -> void:
		if _region_opt.item_count > 0:
			var chosen: String = _region_opt.get_item_text(_region_opt.selected)
			CommandBus.execute({"action": "load_region", "region_id": chosen})
			_status_label.text = "Loaded region: %s" % chosen
			refresh_entities()
	)
	reg_row.add_child(btn_load_reg)
	vbox.add_child(reg_row)

	# Snapshot buttons
	var snap_row: HBoxContainer = HBoxContainer.new()
	var btn_save: Button = Button.new()
	btn_save.text = "Save Snapshot (F5)"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.pressed.connect(func() -> void:
		CommandBus.execute({"action": "save_snapshot", "path": Persistence.REGION_PATH})
		_status_label.text = "Saved region.json snapshot."
	)
	snap_row.add_child(btn_save)

	var btn_reset: Button = Button.new()
	btn_reset.text = "Reset (F9)"
	btn_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_reset.pressed.connect(func() -> void:
		CommandBus.execute({"action": "load_snapshot", "path": Persistence.REGION_PATH})
		_status_label.text = "Reloaded region.json snapshot."
		refresh_entities()
	)
	snap_row.add_child(btn_reset)
	vbox.add_child(snap_row)

	# Placement grid snap + rotation bar
	var snap_cfg_row: HBoxContainer = HBoxContainer.new()
	_grid_snap_chk = CheckBox.new()
	_grid_snap_chk.text = "Grid Snap (1m)"
	_grid_snap_chk.button_pressed = false
	snap_cfg_row.add_child(_grid_snap_chk)

	var rot_lbl: Label = Label.new()
	rot_lbl.text = "Rot (R):"
	snap_cfg_row.add_child(rot_lbl)
	_rot_spin = SpinBox.new()
	_rot_spin.min_value = 0.0
	_rot_spin.max_value = 315.0
	_rot_spin.step = 45.0
	_rot_spin.value = 0.0
	snap_cfg_row.add_child(_rot_spin)
	vbox.add_child(snap_cfg_row)

	var quick_row: HBoxContainer = HBoxContainer.new()
	var btn_squad: Button = Button.new()
	btn_squad.text = "Spawn Squad (3)"
	btn_squad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_squad.pressed.connect(func() -> void:
		var base_p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 6.0]))
		for idx: int in range(3):
			var offset: Vector3 = Vector3((idx - 1) * 2.5, 0.0, -5.0)
			CommandBus.execute({
				"action": "spawn_entity",
				"category": "character",
				"model": "primitive_npc_capsule",
				"pos": StateRegistry.vec3_to_arr(base_p + offset),
				"hostility": "hostile",
				"movement_mode": "guard_look",
				"hp": 80.0,
				"max_hp": 80.0,
				"waypoints": [],
			})
		_status_label.text = "Spawned hostile squad of 3 ahead of player."
	)
	quick_row.add_child(btn_squad)

	var btn_home: Button = Button.new()
	btn_home.text = "Reset Player"
	btn_home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_home.pressed.connect(func() -> void:
		CommandBus.execute({"action": "teleport_entity", "id": "player", "pos": [0.0, 0.1, 6.0]})
		_status_label.text = "Teleported player to spawn."
	)
	quick_row.add_child(btn_home)
	vbox.add_child(quick_row)

	var prefab_row: HBoxContainer = HBoxContainer.new()
	_prefab_edit = LineEdit.new()
	_prefab_edit.placeholder_text = "prefab name (saves selected)"
	_prefab_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prefab_row.add_child(_prefab_edit)
	var btn_save_prefab: Button = Button.new()
	btn_save_prefab.text = "Save Prefab"
	btn_save_prefab.pressed.connect(func() -> void:
		var eid: String = StateRegistry.selected_entity_id
		if eid.is_empty() or not StateRegistry.has_entity(eid):
			_status_label.text = "Select an entity first to save as prefab."
			return
		var pname: String = _prefab_edit.text.strip_edges()
		if pname.is_empty():
			pname = eid
		var res: Dictionary = ProjectLayout.save_prefab(pname, StateRegistry.get_entity(eid))
		if bool(res.get("ok", false)):
			_status_label.text = "Saved prefab '%s' to state/prefabs/" % str(res.get("name", pname))
			refresh_assets()
	)
	prefab_row.add_child(btn_save_prefab)
	vbox.add_child(prefab_row)

	_status_label = Label.new()
	_status_label.text = "Ready."
	vbox.add_child(_status_label)

func refresh_assets() -> void:
	if _asset_opt == null:
		return
	var filter_txt: String = _search_edit.text.strip_edges().to_lower() if _search_edit != null else ""
	_asset_opt.clear()
	for model_name: String in AssetScanner.scan_models():
		if filter_txt.is_empty() or model_name.to_lower().contains(filter_txt):
			_asset_opt.add_item(model_name)
	for pf: String in ProjectLayout.list_prefabs():
		var label: String = "prefab:" + pf
		if filter_txt.is_empty() or label.to_lower().contains(filter_txt):
			_asset_opt.add_item(label)

func refresh_regions() -> void:
	if _region_opt == null:
		return
	_region_opt.clear()
	for rid: String in Persistence.list_regions():
		_region_opt.add_item(rid)

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_R and _rot_spin != null:
			_rot_spin.value = fmod(_rot_spin.value + 45.0, 360.0)
			_status_label.text = "Placement rotation: %.0f°" % _rot_spin.value
			return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if get_viewport().gui_get_hovered_control() != null:
				return
			_handle_world_click(mb.position)

func _handle_world_click(screen_pos: Vector2) -> void:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	var space: PhysicsDirectSpaceState3D = cam.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * 200.0)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return

	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
	if _grid_snap_chk != null and _grid_snap_chk.button_pressed:
		hit_pos.x = roundf(hit_pos.x)
		hit_pos.z = roundf(hit_pos.z)
	var collider: Object = hit.get("collider", null)
	var hit_id: String = ""
	if collider is Node:
		hit_id = str((collider as Node).get_meta("entity_id", ""))

	match current_mode:
		EditMode.SPAWN:
			if _asset_opt.item_count == 0:
				return
			var model_name: String = _asset_opt.get_item_text(_asset_opt.selected)
			if model_name.begins_with("prefab:"):
				var pf_name: String = model_name.trim_prefix("prefab:")
				var pf_data: Dictionary = ProjectLayout.load_prefab(pf_name)
				if not pf_data.is_empty():
					pf_data["action"] = "spawn_entity"
					pf_data["pos"] = StateRegistry.vec3_to_arr(hit_pos)
					pf_data["rot_y"] = _rot_spin.value if _rot_spin != null else 0.0
					if CommandBus.execute(pf_data):
						_status_label.text = "Spawned prefab '%s'" % pf_name
				return
			var cat: String = "building"
			if model_name.contains("npc"):
				cat = "character"
			elif model_name.contains("fluid"):
				cat = "fluid"
			var cmd: Dictionary = {
				"action": "spawn_entity",
				"category": cat,
				"model": model_name,
				"pos": StateRegistry.vec3_to_arr(hit_pos),
				"rot_y": _rot_spin.value if _rot_spin != null else 0.0,
			}
			if cat == "building":
				cmd["scale"] = [2.5, 2.5, 2.5]
			elif cat == "fluid":
				cmd["scale"] = [5.0, 2.0, 5.0]
			else:
				cmd["hostility"] = "neutral"
				cmd["movement_mode"] = "static"
				cmd["waypoints"] = []
			if CommandBus.execute(cmd):
				_status_label.text = "Spawned %s at %s (%.0f°)" % [model_name, str(StateRegistry.vec3_to_arr(hit_pos)), float(cmd["rot_y"])]
		EditMode.SELECT:
			if not hit_id.is_empty():
				_select_entity(hit_id)
		EditMode.ADD_WAYPOINT:
			var eid: String = StateRegistry.selected_entity_id
			if eid.is_empty() or not StateRegistry.has_entity(eid):
				_status_label.text = "Select an NPC first to add waypoints."
				return
			var ent: Dictionary = StateRegistry.get_entity(eid)
			var pts: Array = (ent.get("waypoints", []) as Array).duplicate(true)
			pts.append(StateRegistry.vec3_to_arr(hit_pos))
			CommandBus.execute({"action": "set_waypoints", "id": eid, "points": pts})
			_status_label.text = "Added waypoint #%d to %s" % [pts.size(), eid]
		EditMode.DELETE:
			if not hit_id.is_empty():
				CommandBus.execute({"action": "delete_entity", "id": hit_id})
				_status_label.text = "Deleted %s" % hit_id

func _set_mode(mode: EditMode) -> void:
	current_mode = mode
	match mode:
		EditMode.SPAWN:
			_mode_label.text = "Mode: SPAWN (Click world to place)"
		EditMode.SELECT:
			_mode_label.text = "Mode: SELECT (Click entity)"
		EditMode.ADD_WAYPOINT:
			_mode_label.text = "Mode: ADD WAYPOINT (Click ground)"
		EditMode.DELETE:
			_mode_label.text = "Mode: DELETE (Click entity)"

func refresh_entities() -> void:
	if _entity_list_opt == null:
		return
	_entity_list_opt.clear()
	var list: Array[Dictionary] = StateRegistry.get_entity_list()
	var select_idx: int = -1
	for i: int in range(list.size()):
		var eid: String = str(list[i].get("id", ""))
		_entity_list_opt.add_item(eid)
		if eid == StateRegistry.selected_entity_id:
			select_idx = i
	if select_idx >= 0:
		_entity_list_opt.select(select_idx)
		_refresh_inspector(StateRegistry.selected_entity_id)
	elif list.size() > 0:
		_entity_list_opt.select(0)
		_select_entity(str(list[0].get("id", "")))
	else:
		_selected_label.text = "Selected: (none)"

func _select_entity(eid: String) -> void:
	StateRegistry.selected_entity_id = eid
	_refresh_inspector(eid)
	if _entity_editor != null:
		_entity_editor.sync_selection(eid)

func _refresh_inspector(eid: String) -> void:
	var ent: Dictionary = StateRegistry.get_entity(eid)
	if ent.is_empty():
		_selected_label.text = "Selected: (none)"
		return
	var wp_count: int = (ent.get("waypoints", []) as Array).size() if ent.get("waypoints", []) is Array else 0
	_selected_label.text = "Selected: %s [%s] (wps: %d)" % [eid, str(ent.get("category", "")), wp_count]
	var h: String = str(ent.get("hostility", "neutral"))
	var h_idx: int = CommandBus.VALID_HOSTILITY.find(h)
	if h_idx >= 0:
		_hostility_opt.select(h_idx)
	var m: String = str(ent.get("movement_mode", "static"))
	var m_idx: int = CommandBus.VALID_MOVEMENT_MODES.find(m)
	if m_idx >= 0:
		_movement_opt.select(m_idx)

func _on_entity_dropdown_selected(idx: int) -> void:
	var eid: String = _entity_list_opt.get_item_text(idx)
	_select_entity(eid)

func _on_hostility_picked(idx: int) -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty():
		return
	var h: String = CommandBus.VALID_HOSTILITY[idx]
	CommandBus.execute({"action": "set_hostility", "id": eid, "state": h})

func _on_movement_picked(idx: int) -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty():
		return
	var m: String = CommandBus.VALID_MOVEMENT_MODES[idx]
	CommandBus.execute({"action": "set_movement_mode", "id": eid, "mode": m})

func _on_clear_waypoints() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty():
		return
	CommandBus.execute({"action": "set_waypoints", "id": eid, "points": []})
	_refresh_inspector(eid)

func _on_delete_selected() -> void:
	var eid: String = StateRegistry.selected_entity_id
	if eid.is_empty():
		return
	CommandBus.execute({"action": "delete_entity", "id": eid})

func _on_entities_changed(_data: Dictionary) -> void:
	refresh_entities()

func _on_entity_deleted(_eid: String) -> void:
	refresh_entities()

func _on_hostility_changed(eid: String, _state: String) -> void:
	if eid == StateRegistry.selected_entity_id:
		_refresh_inspector(eid)

func _on_movement_changed(eid: String, _mode: String) -> void:
	if eid == StateRegistry.selected_entity_id:
		_refresh_inspector(eid)
