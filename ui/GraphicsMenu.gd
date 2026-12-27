class_name GraphicsMenu
extends PanelContainer

var _snap_slider: HSlider = null
var _depth_slider: HSlider = null
var _status_label: Label = null

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(340.0, 0.0)
	_build_ui()
	CommandBus.graphics_preset_changed.connect(_on_preset_changed)
	_refresh_status()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "F4 — Graphics & Master Shader"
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

	_status_label = Label.new()
	vbox.add_child(_status_label)

func _on_preset_changed(_preset: String) -> void:
	_refresh_status()

func _refresh_status() -> void:
	if _status_label != null:
		_status_label.text = "Active Preset: %s | Snap: %.0f | Depth: %.0f" % [
			str(StateRegistry.graphics.get("preset", "high")).to_upper(),
			float(StateRegistry.graphics.get("vertex_snap_res", 160.0)),
			float(StateRegistry.graphics.get("color_depth", 32.0)),
		]
