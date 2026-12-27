class_name MenuRouter
extends CanvasLayer

var _panels: Dictionary = {}
var _active_key: String = ""
var _hud_label: Label = null
var _status_hud: Label = null
var _crosshair: ColorRect = null
var _hud_timer: float = 0.0

func setup(dev_menu: DevMenu, feel_menu: FeelTriggerMenu, story_menu: StoryCinemaMenu, gfx_menu: GraphicsMenu, console_menu: CommandConsole, collab_menu: CollabMenu = null) -> void:
	layer = 10

	var hud_bar: PanelContainer = PanelContainer.new()
	hud_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	hud_bar.position = Vector2(12.0, 12.0)
	_hud_label = Label.new()
	_hud_label.text = "HALLORAMA | [F1] Dev  [F2] Feel  [F3] Story  [F4] Gfx/Cam  [F5/F9] Save/Reset  [F6] Console/WS  [F7] Collab  [V] 1P/3P  [P] Photo  [G] Slam"
	hud_bar.add_child(_hud_label)
	add_child(hud_bar)

	# Bottom-left live telemetry pill
	var status_panel: PanelContainer = PanelContainer.new()
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.anchor_top = 1.0
	status_panel.anchor_bottom = 1.0
	status_panel.offset_left = 12.0
	status_panel.offset_top = -42.0
	status_panel.offset_right = 680.0
	status_panel.offset_bottom = -12.0
	_status_hud = Label.new()
	status_panel.add_child(_status_hud)
	add_child(status_panel)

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
	_update_mouse_mode()
	_refresh_status_hud()

func _process(delta: float) -> void:
	_hud_timer += delta
	if _hud_timer >= 0.15:
		_hud_timer = 0.0
		_refresh_status_hud()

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
		KEY_F6:
			toggle_panel("F6")
		KEY_F7:
			toggle_panel("F7")
		KEY_F9:
			CommandBus.execute({"action": "load_snapshot", "path": Persistence.REGION_PATH})
		KEY_V:
			if not _is_typing_in_ui():
				var next_mode: String = "first_person" if StateRegistry.camera_mode == "third_person" else "third_person"
				CommandBus.execute({"action": "set_camera_mode", "mode": next_mode})
		KEY_P:
			if not _is_typing_in_ui():
				CommandBus.execute({"action": "set_photo_mode", "enabled": not StateRegistry.photo_mode})
		KEY_G:
			if not _is_typing_in_ui():
				CommandBus.execute({"action": "trigger_groundbreak", "radius": 9.0, "force": 22.0})
		KEY_ESCAPE:
			close_all()
