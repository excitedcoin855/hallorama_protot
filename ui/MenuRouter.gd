class_name MenuRouter
extends CanvasLayer

var _panels: Dictionary = {}
var _active_key: String = ""
var _hud_label: Label = null

func setup(dev_menu: DevMenu, feel_menu: FeelTriggerMenu, story_menu: StoryCinemaMenu, gfx_menu: GraphicsMenu, console_menu: CommandConsole) -> void:
	layer = 10

	var hud_bar: PanelContainer = PanelContainer.new()
	hud_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	hud_bar.position = Vector2(12.0, 12.0)
	_hud_label = Label.new()
	_hud_label.text = "HALLORAMA PROTOT | [F1] Dev/Regions  [F2] Feel/Triggers  [F3] Story/Cinema  [F4] Graphics/Cam  [F5/F9] Save/Reset  [F6] Console/WS  [V] 1P/3P  [P] Photo  [G] Groundbreak"
	hud_bar.add_child(_hud_label)
	add_child(hud_bar)

	_register_panel("F1", dev_menu)
	_register_panel("F2", feel_menu)
	_register_panel("F3", story_menu)
	_register_panel("F4", gfx_menu)
	_register_panel("F6", console_menu)
	_update_mouse_mode()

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
