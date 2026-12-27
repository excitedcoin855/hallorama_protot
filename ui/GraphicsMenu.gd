class_name GraphicsMenu
extends PanelContainer

var _snap_slider: HSlider = null
var _depth_slider: HSlider = null
var _status_label: Label = null

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(360.0, 0.0)
	UITheme.style_panel(self, Color(0.32, 0.64, 1.0, 0.9))
	_build_ui()
	CommandBus.graphics_preset_changed.connect(_on_preset_changed)
	CommandBus.camera_mode_changed.connect(func(_m: String) -> void: _refresh_status())
	CommandBus.photo_mode_changed.connect(func(_e: bool) -> void: _refresh_status())
	_refresh_status()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "F4 — Graphics, Shader & Camera"
	vbox.add_child(title)

	var btn_row: HBoxContainer = HBoxContainer.new()
	for preset: String in CommandBus.VALID_GRAPHICS:
		var btn: Button = Button.new()
		btn.text = preset.to_upper()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			CommandBus.execute({"action": "set_graphics", "preset": preset})
		)
		btn_row.add_child(btn)
	vbox.add_child(btn_row)

	var snap_row: HBoxContainer = HBoxContainer.new()
	var snap_lbl: Label = Label.new()
	snap_lbl.text = "PS2 Vertex Snap:"
	snap_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	snap_row.add_child(snap_lbl)
	_snap_slider = HSlider.new()
	_snap_slider.min_value = 32.0
	_snap_slider.max_value = 480.0
	_snap_slider.step = 8.0
	_snap_slider.value = float(StateRegistry.graphics.get("vertex_snap_res", 160.0))
	_snap_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_snap_slider.value_changed.connect(func(v: float) -> void:
		CommandBus.execute({
			"action": "set_graphics",
			"preset": str(StateRegistry.graphics.get("preset", "high")),
			"vertex_snap_res": v,
		})
	)
	snap_row.add_child(_snap_slider)
	vbox.add_child(snap_row)

	var depth_row: HBoxContainer = HBoxContainer.new()
	var depth_lbl: Label = Label.new()
	depth_lbl.text = "PS2 Color Depth:"
	depth_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	depth_row.add_child(depth_lbl)
	_depth_slider = HSlider.new()
	_depth_slider.min_value = 4.0
	_depth_slider.max_value = 128.0
	_depth_slider.step = 4.0
	_depth_slider.value = float(StateRegistry.graphics.get("color_depth", 32.0))
	_depth_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_depth_slider.value_changed.connect(func(v: float) -> void:
		CommandBus.execute({
			"action": "set_graphics",
			"preset": str(StateRegistry.graphics.get("preset", "high")),
			"color_depth": v,
		})
	)
	depth_row.add_child(_depth_slider)
	vbox.add_child(depth_row)

	vbox.add_child(HSeparator.new())
	var cam_row: HBoxContainer = HBoxContainer.new()
	var btn_3p: Button = Button.new()
	btn_3p.text = "3rd Person (V)"
	btn_3p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_3p.pressed.connect(func() -> void: CommandBus.execute({"action": "set_camera_mode", "mode": "third_person"}))
	cam_row.add_child(btn_3p)

	var btn_1p: Button = Button.new()
	btn_1p.text = "1st Person (V)"
	btn_1p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_1p.pressed.connect(func() -> void: CommandBus.execute({"action": "set_camera_mode", "mode": "first_person"}))
	cam_row.add_child(btn_1p)

	var btn_photo: Button = Button.new()
	btn_photo.text = "Photo Mode (P)"
	btn_photo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_photo.pressed.connect(func() -> void: CommandBus.execute({"action": "set_photo_mode", "enabled": not StateRegistry.photo_mode}))
	cam_row.add_child(btn_photo)
	vbox.add_child(cam_row)

	var disp_row: HBoxContainer = HBoxContainer.new()
	var btn_fs: Button = Button.new()
	btn_fs.text = "Toggle Fullscreen"
	btn_fs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fs.pressed.connect(func() -> void:
		if DisplayServer.get_name() == "headless":
			return
		var mode: int = DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	)
	disp_row.add_child(btn_fs)

	var btn_fps: Button = Button.new()
	btn_fps.text = "Toggle FPS"
	btn_fps.pressed.connect(func() -> void:
		var mr: Node = get_parent()
		if mr != null and mr.has_method("toggle_fps"):
			mr.call("toggle_fps")
	)
	disp_row.add_child(btn_fps)
	vbox.add_child(disp_row)

	_status_label = Label.new()
	vbox.add_child(_status_label)

func _on_preset_changed(_preset: String) -> void:
	_refresh_status()

func _refresh_status() -> void:
	if _status_label != null:
		_status_label.text = "Preset: %s | Cam: %s | Photo: %s | Snap: %.0f | Depth: %.0f" % [
			str(StateRegistry.graphics.get("preset", "high")).to_upper(),
			StateRegistry.camera_mode,
			"ON" if StateRegistry.photo_mode else "OFF",
			float(StateRegistry.graphics.get("vertex_snap_res", 160.0)),
			float(StateRegistry.graphics.get("color_depth", 32.0)),
		]
