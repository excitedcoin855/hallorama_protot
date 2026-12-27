class_name MenuRouter
extends CanvasLayer

var _panels: Dictionary = {}
var _active_key: String = ""
var _play_mode: bool = false
var _hud_bar: PanelContainer = null
var _status_panel: PanelContainer = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _hud_label: Label = null
var _status_hud: Label = null
var _crosshair: ColorRect = null
var _hud_timer: float = 0.0
var _dev_menu: DevMenu = null
var _import_menu: AssetImportMenu = null

func setup(
	dev_menu: DevMenu,
	feel_menu: FeelTriggerMenu,
	story_menu: StoryCinemaMenu,
	gfx_menu: GraphicsMenu,
	console_menu: CommandConsole,
	collab_menu: CollabMenu = null,
	import_menu: AssetImportMenu = null
) -> void:
	layer = 10
	_dev_menu = dev_menu
	_import_menu = import_menu

	_hud_bar = PanelContainer.new()
	_hud_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_bar.position = Vector2(12.0, 12.0)
	UITheme.style_pill(_hud_bar)
	_hud_label = Label.new()
	_hud_label.text = "[F1] Dev  [F2] Feel  [F3] Story  [F4] Gfx/Cam  [F5/F9] Save/Reset  [F6] Console  [F7] Collab  [F8] Import/Game  [Tab] Play  [V] 1P/3P  [P] Photo  [G] Slam"
	_hud_bar.add_child(_hud_label)
	add_child(_hud_bar)

	# Bottom-left live telemetry pill
	_status_panel = PanelContainer.new()
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.anchor_top = 1.0
	_status_panel.anchor_bottom = 1.0
	_status_panel.offset_left = 12.0
	_status_panel.offset_top = -42.0
	_status_panel.offset_right = 700.0
	_status_panel.offset_bottom = -12.0
	UITheme.style_pill(_status_panel)
	_status_hud = Label.new()
	_status_panel.add_child(_status_hud)
	add_child(_status_panel)

	# Bottom-right auto-fading toast notifications
	_toast_panel = PanelContainer.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.anchor_left = 1.0
	_toast_panel.anchor_right = 1.0
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -430.0
	_toast_panel.offset_right = -12.0
	_toast_panel.offset_top = -54.0
	_toast_panel.offset_bottom = -12.0
	_toast_panel.visible = false
	UITheme.style_toast(_toast_panel)
	_toast_label = Label.new()
	_toast_panel.add_child(_toast_label)
	add_child(_toast_panel)

	# Subtle center crosshair dot when menus are closed
	_crosshair = ColorRect.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.color = Color(1.0, 1.0, 1.0, 0.78)
	_crosshair.custom_minimum_size = Vector2(6.0, 6.0)
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -3.0
	_crosshair.offset_top = -3.0
	_crosshair.offset_right = 3.0
	_crosshair.offset_bottom = 3.0
	add_child(_crosshair)

	_register_panel("F1", dev_menu)
	_register_panel("F2", feel_menu)
	_register_panel("F3", story_menu)
	_register_panel("F4", gfx_menu)
	_register_panel("F6", console_menu)
	if collab_menu != null:
		_register_panel("F7", collab_menu)
	if import_menu != null:
		_register_panel("F8", import_menu)
		import_menu.assets_changed.connect(func(summary: String) -> void:
			if _dev_menu != null:
				_dev_menu.refresh_assets()
			show_toast(summary)
		)
		import_menu.play_mode_requested.connect(func() -> void: set_play_mode(true))

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.files_dropped.connect(_on_files_dropped)

	_update_mouse_mode()
	_refresh_status_hud()

func _process(delta: float) -> void:
	_hud_timer += delta
	if _hud_timer >= 0.15:
		_hud_timer = 0.0
		_refresh_status_hud()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false

func show_toast(msg: String, duration: float = 3.2) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_timer = duration

func set_play_mode(enabled: bool) -> void:
	_play_mode = enabled
	if enabled:
		close_all()
	if _hud_bar != null:
		_hud_bar.visible = not enabled
	if _status_panel != null:
		_status_panel.visible = not enabled
	if enabled:
		show_toast("Play Mode ON — press Tab or F1-F8 for editor menus", 2.4)

func _on_files_dropped(files: PackedStringArray) -> void:
	if _import_menu != null:
		_import_menu.import_paths(files)
	else:
		for f: String in files:
			if DirAccess.dir_exists_absolute(f):
				ProjectLayout.import_folder_recursive(f)
			else:
				ProjectLayout.import_file(f)
		if _dev_menu != null:
			_dev_menu.refresh_assets()
		show_toast("Dropped & imported %d item(s)." % files.size())

func _refresh_status_hud() -> void:
	if _status_hud == null:
		return
	var pt: Dictionary = StateRegistry.player_telemetry
	var hp_v: float = float(pt.get("hp", 100.0))
	var max_hp_v: float = float(pt.get("max_hp", 100.0))
	_status_hud.text = "Region: %s  |  Story: %s  |  HP: %.0f/%.0f  |  State: %s  |  Preset: %s  |  Cam: %s%s  |  Entities: %d" % [
		StateRegistry.region_id,
		StateRegistry.active_story_node,
		hp_v,
		max_hp_v,
		str(pt.get("state", "IDLE")),
		str(StateRegistry.graphics.get("preset", "high")).to_upper(),
		"1P" if StateRegistry.camera_mode == "first_person" else "3P",
		" [PHOTO]" if StateRegistry.photo_mode else "",
		StateRegistry.entities.size(),
	]

func _register_panel(key: String, panel: Control) -> void:
	panel.position = Vector2(12.0, 56.0)
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	_panels[key] = panel

func toggle_panel(key: String) -> void:
	if _play_mode:
		set_play_mode(false)
	if _active_key == key:
		_active_key = ""
	else:
		_active_key = key

	for k: Variant in _panels.keys():
		var p: Control = _panels[k] as Control
		p.visible = (str(k) == _active_key)
	_update_mouse_mode()

func close_all() -> void:
	_active_key = ""
	for k: Variant in _panels.keys():
		(_panels[k] as Control).visible = false
	_update_mouse_mode()

func _update_mouse_mode() -> void:
	if _crosshair != null:
		_crosshair.visible = _active_key.is_empty()
	if DisplayServer.get_name() == "headless":
		return
	if _active_key.is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _is_typing_in_ui() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focus: Control = vp.gui_get_focus_owner()
	return focus is TextEdit or focus is LineEdit

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	if ke.ctrl_pressed and ke.keycode == KEY_Z and not _is_typing_in_ui():
		CommandBus.execute({"action": "undo"})
		get_viewport().set_input_as_handled()
		return

	match ke.keycode:
		KEY_F1:
			toggle_panel("F1")
		KEY_F2:
			toggle_panel("F2")
		KEY_F3:
			toggle_panel("F3")
		KEY_F4:
			toggle_panel("F4")
		KEY_F5:
			CommandBus.execute({"action": "save_snapshot", "path": Persistence.REGION_PATH})
			show_toast("Saved region snapshot (state/region.json)")
		KEY_F6:
			toggle_panel("F6")
		KEY_F7:
			toggle_panel("F7")
		KEY_F8:
			toggle_panel("F8")
		KEY_F9:
			CommandBus.execute({"action": "load_snapshot", "path": Persistence.REGION_PATH})
			show_toast("Reset world to state/region.json")
		KEY_TAB:
			if not _is_typing_in_ui():
				set_play_mode(not _play_mode)
				get_viewport().set_input_as_handled()
		KEY_V:
			if not _is_typing_in_ui():
				var next_mode: String = "first_person" if StateRegistry.camera_mode == "third_person" else "third_person"
				CommandBus.execute({"action": "set_camera_mode", "mode": next_mode})
				show_toast("Camera: %s" % next_mode)
		KEY_P:
			if not _is_typing_in_ui():
				CommandBus.execute({"action": "set_photo_mode", "enabled": not StateRegistry.photo_mode})
				show_toast("Photo Mode: %s" % ("ON" if StateRegistry.photo_mode else "OFF"))
		KEY_G:
			if not _is_typing_in_ui():
				CommandBus.execute({"action": "trigger_groundbreak", "radius": 9.0, "force": 22.0})
		KEY_ESCAPE:
			close_all()
