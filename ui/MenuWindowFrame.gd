class_name MenuWindowFrame
extends PanelContainer

signal close_requested()

var panel_key: String = ""
var content_panel: Control = null
var is_maximized: bool = false

var _scroll: ScrollContainer = null
var _btn_max: Button = null
var _dragging_move: bool = false
var _dragging_resize: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _resize_start_mouse: Vector2 = Vector2.ZERO
var _resize_start_size: Vector2 = Vector2.ZERO
var _saved_pos: Vector2 = Vector2(12.0, 58.0)
var _saved_size: Vector2 = Vector2(640.0, 480.0)
var _default_size: Vector2 = Vector2(640.0, 480.0)

func setup(key: String, title_text: String, inner: Control, initial_size: Vector2 = Vector2.ZERO) -> void:
	panel_key = key
	content_panel = inner
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	UITheme.style_panel(self, Color(0.45, 0.65, 0.92, 0.95))

	var outer_vbox: VBoxContainer = VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 4)
	outer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(outer_vbox)

	# Window chrome bar (drag to move + S/M/L + Maximize/Restore + Close)
	var header: PanelContainer = PanelContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	var h_style: StyleBoxFlat = StyleBoxFlat.new()
	h_style.bg_color = Color(0.11, 0.14, 0.2, 0.96)
	h_style.corner_radius_top_left = 6
	h_style.corner_radius_top_right = 6
	h_style.content_margin_left = 8.0
	h_style.content_margin_right = 6.0
	h_style.content_margin_top = 3.0
	h_style.content_margin_bottom = 3.0
	header.add_theme_stylebox_override("panel", h_style)
	header.gui_input.connect(_on_header_gui_input)

	var h_row: HBoxContainer = HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 4)
	header.add_child(h_row)

	var t_lbl: Label = Label.new()
	t_lbl.text = "%s  (drag to move)" % title_text
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_row.add_child(t_lbl)

	var btn_s: Button = Button.new()
	btn_s.text = "S"
	btn_s.tooltip_text = "Compact size"
	btn_s.pressed.connect(func() -> void: set_size_preset("S"))
	h_row.add_child(btn_s)

	var btn_m: Button = Button.new()
	btn_m.text = "M"
	btn_m.tooltip_text = "Medium size"
	btn_m.pressed.connect(func() -> void: set_size_preset("M"))
	h_row.add_child(btn_m)

	var btn_l: Button = Button.new()
	btn_l.text = "L"
	btn_l.tooltip_text = "Large size"
	btn_l.pressed.connect(func() -> void: set_size_preset("L"))
	h_row.add_child(btn_l)

	_btn_max = Button.new()
	_btn_max.text = "□"
	_btn_max.tooltip_text = "Maximize / Restore"
	_btn_max.pressed.connect(toggle_maximize)
	h_row.add_child(_btn_max)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.tooltip_text = "Close panel (Esc)"
	btn_close.pressed.connect(func() -> void: close_requested.emit())
	h_row.add_child(btn_close)
	outer_vbox.add_child(header)

	# Scrollable body so shrinking never hides controls
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer_vbox.add_child(_scroll)

	inner.visible = true
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(inner)

	# Bottom resize footer with drag handle
	var footer: HBoxContainer = HBoxContainer.new()
	var hint_lbl: Label = Label.new()
	hint_lbl.text = "Drag ◢ corner or use S / M / L / □ to resize"
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.modulate = Color(0.7, 0.78, 0.9, 0.75)
	footer.add_child(hint_lbl)

	var grip: Button = Button.new()
	grip.text = "◢"
	grip.flat = true
	grip.custom_minimum_size = Vector2(28.0, 22.0)
	grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	grip.gui_input.connect(_on_grip_gui_input)
	footer.add_child(grip)
	outer_vbox.add_child(footer)

	var vp_size: Vector2 = _get_vp_size()
	var base_w: float = maxf(inner.custom_minimum_size.x + 36.0, 460.0)
	var base_h: float = maxf(inner.custom_minimum_size.y + 84.0, 460.0)
	if initial_size.x > 0.0 and initial_size.y > 0.0:
		base_w = initial_size.x
		base_h = initial_size.y
	_default_size = Vector2(minf(base_w, vp_size.x - 24.0), minf(base_h, vp_size.y - 108.0))
	_saved_size = _default_size
	position = _saved_pos
	size = _default_size

func set_size_preset(preset: String) -> void:
	var vp: Vector2 = _get_vp_size()
	is_maximized = false
	if _btn_max != null:
		_btn_max.text = "□"
	match preset:
		"S":
			size = Vector2(minf(460.0, vp.x - 24.0), minf(380.0, vp.y - 108.0))
		"M":
			size = Vector2(minf(720.0, vp.x - 24.0), minf(520.0, vp.y - 108.0))
		"L":
			size = Vector2(minf(1040.0, vp.x - 24.0), minf(640.0, vp.y - 108.0))
		_:
			size = _default_size
	_saved_size = size
	_clamp_into_viewport()

func toggle_maximize() -> void:
	var vp: Vector2 = _get_vp_size()
	if not is_maximized:
		_saved_pos = position
		_saved_size = size
		is_maximized = true
		position = Vector2(8.0, 52.0)
		size = Vector2(maxf(420.0, vp.x - 16.0), maxf(300.0, vp.y - 100.0))
		if _btn_max != null:
			_btn_max.text = "❐"
	else:
		is_maximized = false
		position = _saved_pos
		size = _saved_size
		_clamp_into_viewport()
		if _btn_max != null:
			_btn_max.text = "□"

func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.double_click:
				toggle_maximize()
				return
			_dragging_move = mb.pressed and not is_maximized
			if _dragging_move:
				_drag_offset = get_global_mouse_position() - position
	elif event is InputEventMouseMotion and _dragging_move:
		position = get_global_mouse_position() - _drag_offset
		_clamp_into_viewport()

func _on_grip_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_resize = mb.pressed
			if _dragging_resize:
				is_maximized = false
				if _btn_max != null:
					_btn_max.text = "□"
				_resize_start_mouse = get_global_mouse_position()
				_resize_start_size = size
	elif event is InputEventMouseMotion and _dragging_resize:
		var delta: Vector2 = get_global_mouse_position() - _resize_start_mouse
		var vp: Vector2 = _get_vp_size()
		var new_w: float = clampf(_resize_start_size.x + delta.x, 360.0, maxf(400.0, vp.x - position.x - 8.0))
		var new_h: float = clampf(_resize_start_size.y + delta.y, 260.0, maxf(300.0, vp.y - position.y - 46.0))
		size = Vector2(new_w, new_h)
		_saved_size = size

func _clamp_into_viewport() -> void:
	var vp: Vector2 = _get_vp_size()
	position.x = clampf(position.x, 4.0, maxf(4.0, vp.x - 160.0))
	position.y = clampf(position.y, 48.0, maxf(48.0, vp.y - 120.0))

func _get_vp_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var r: Vector2 = vp.get_visible_rect().size
		if r.x > 100.0 and r.y > 100.0:
			return r
	return Vector2(1280.0, 720.0)
