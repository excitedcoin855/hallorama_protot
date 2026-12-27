class_name GraphicsMenu
extends PanelContainer

var _snap_slider: HSlider = null
var _depth_slider: HSlider = null
var _scale_slider: HSlider = null
var _dist_slider: HSlider = null
var _tex_opt: OptionButton = null
var _fps_opt: OptionButton = null
var _chk_shadows: CheckBox = null
var _chk_ao: CheckBox = null
var _chk_glow: CheckBox = null
var _chk_fog: CheckBox = null
var _status_label: Label = null
var _syncing: bool = false

const TEX_MODES: Array[String] = ["auto", "flat_fast", "ps2_nearest", "high_pbr"]
const FPS_CAPS: Array[int] = [0, 30, 60, 120]

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(460.0, 0.0)
	UITheme.style_panel(self, Color(0.32, 0.64, 1.0, 0.9))
	_build_ui()
	CommandBus.graphics_preset_changed.connect(_on_preset_changed)
	CommandBus.camera_mode_changed.connect(func(_m: String) -> void: _refresh_status())
	CommandBus.photo_mode_changed.connect(func(_e: bool) -> void: _refresh_status())
	_sync_controls_from_state()
	_refresh_status()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "F4 — Graphics (Potato Power -> Max PC), Textures & Camera"
	vbox.add_child(title)

	var preset_lbl: Label = Label.new()
	preset_lbl.text = "1-Click Power Presets:"
	vbox.add_child(preset_lbl)

	var btn_grid: GridContainer = GridContainer.new()
	btn_grid.columns = 3
	btn_grid.add_theme_constant_override("h_separation", 6)
	btn_grid.add_theme_constant_override("v_separation", 6)
	for preset: String in CommandBus.VALID_GRAPHICS:
		var btn: Button = Button.new()
		match preset:
			"potato":
				btn.text = "POTATO (Ultra Low)"
			"ps2":
				btn.text = "PS2 (Retro)"
			"balanced":
				btn.text = "BALANCED"
			"high":
				btn.text = "HIGH (PBR)"
			"ultra":
				btn.text = "ULTRA (Max PC)"
			_:
				btn.text = preset.to_upper()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			CommandBus.execute({"action": "set_graphics", "preset": preset})
		)
		btn_grid.add_child(btn)
	vbox.add_child(btn_grid)

	vbox.add_child(HSeparator.new())

	# Texture mode + FPS cap
	var mode_row: HBoxContainer = HBoxContainer.new()
	var tex_lbl: Label = Label.new()
	tex_lbl.text = "Texture Style:"
	mode_row.add_child(tex_lbl)
	_tex_opt = OptionButton.new()
	_tex_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tm: String in TEX_MODES:
		_tex_opt.add_item(tm)
	_tex_opt.item_selected.connect(func(idx: int) -> void:
		if _syncing:
			return
		_dispatch_override({"texture_mode": TEX_MODES[idx]})
	)
	mode_row.add_child(_tex_opt)

	var fps_lbl: Label = Label.new()
	fps_lbl.text = "FPS Cap:"
	mode_row.add_child(fps_lbl)
	_fps_opt = OptionButton.new()
	for cap: int in FPS_CAPS:
		_fps_opt.add_item("Max" if cap == 0 else str(cap))
	_fps_opt.item_selected.connect(func(idx: int) -> void:
		if _syncing:
			return
		_dispatch_override({"fps_cap": FPS_CAPS[idx]})
	)
	mode_row.add_child(_fps_opt)
	vbox.add_child(mode_row)

	# HDRI / Skybox Lighting (assets/lighting/)
	var sky_row: HBoxContainer = HBoxContainer.new()
	var sky_lbl: Label = Label.new()
	sky_lbl.text = "Skybox / HDRI:"
	sky_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	sky_row.add_child(sky_lbl)
	var sky_opt: OptionButton = OptionButton.new()
	sky_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sky_opt.add_item("procedural")
	for sb: String in AssetScanner.scan_skyboxes():
		sky_opt.add_item(sb)
	sky_row.add_child(sky_opt)
	var btn_sky: Button = Button.new()
	btn_sky.text = "Apply"
	btn_sky.pressed.connect(func() -> void:
		if sky_opt.item_count > 0:
			CommandBus.execute({"action": "set_skybox", "skybox": sky_opt.get_item_text(sky_opt.selected)})
	)
	sky_row.add_child(btn_sky)
	var btn_sky_ref: Button = Button.new()
	btn_sky_ref.text = "↻"
	btn_sky_ref.pressed.connect(func() -> void:
		sky_opt.clear()
		sky_opt.add_item("procedural")
		for sb2: String in AssetScanner.scan_skyboxes():
			sky_opt.add_item(sb2)
	)
	sky_row.add_child(btn_sky_ref)
	vbox.add_child(sky_row)

	# Resolution Scale (0.35x -> 1.25x)
	var scale_row: HBoxContainer = HBoxContainer.new()
	var scale_lbl: Label = Label.new()
	scale_lbl.text = "Render Scale:"
	scale_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	scale_row.add_child(scale_lbl)
	_scale_slider = HSlider.new()
	_scale_slider.min_value = 0.35
	_scale_slider.max_value = 1.25
	_scale_slider.step = 0.05
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			_dispatch_override({"render_scale": v})
	)
	scale_row.add_child(_scale_slider)
	vbox.add_child(scale_row)

	# View Distance
	var dist_row: HBoxContainer = HBoxContainer.new()
	var dist_lbl: Label = Label.new()
	dist_lbl.text = "View Distance:"
	dist_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	dist_row.add_child(dist_lbl)
	_dist_slider = HSlider.new()
	_dist_slider.min_value = 35.0
	_dist_slider.max_value = 300.0
	_dist_slider.step = 5.0
	_dist_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_slider.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			_dispatch_override({"view_distance": v})
	)
	dist_row.add_child(_dist_slider)
	vbox.add_child(dist_row)

	# Feature toggles
	var tog_row: HBoxContainer = HBoxContainer.new()
	_chk_shadows = CheckBox.new()
	_chk_shadows.text = "Shadows"
	_chk_shadows.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_dispatch_override({"shadows_enabled": on})
	)
	tog_row.add_child(_chk_shadows)

	_chk_ao = CheckBox.new()
	_chk_ao.text = "SSAO"
	_chk_ao.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_dispatch_override({"ao_enabled": on})
	)
	tog_row.add_child(_chk_ao)

	_chk_glow = CheckBox.new()
	_chk_glow.text = "Glow"
	_chk_glow.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_dispatch_override({"glow_enabled": on})
	)
	tog_row.add_child(_chk_glow)

	_chk_fog = CheckBox.new()
	_chk_fog.text = "Fog"
	_chk_fog.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_dispatch_override({"fog_enabled": on})
	)
	tog_row.add_child(_chk_fog)
	vbox.add_child(tog_row)

	# Retro shader sliders
	var snap_row: HBoxContainer = HBoxContainer.new()
	var snap_lbl: Label = Label.new()
	snap_lbl.text = "Vertex Snap:"
	snap_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	snap_row.add_child(snap_lbl)
	_snap_slider = HSlider.new()
	_snap_slider.min_value = 32.0
	_snap_slider.max_value = 480.0
	_snap_slider.step = 8.0
	_snap_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_snap_slider.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			_dispatch_override({"vertex_snap_res": v})
	)
	snap_row.add_child(_snap_slider)
	vbox.add_child(snap_row)

	var depth_row: HBoxContainer = HBoxContainer.new()
	var depth_lbl: Label = Label.new()
	depth_lbl.text = "Color Depth:"
	depth_lbl.custom_minimum_size = Vector2(125.0, 0.0)
	depth_row.add_child(depth_lbl)
	_depth_slider = HSlider.new()
	_depth_slider.min_value = 4.0
	_depth_slider.max_value = 128.0
	_depth_slider.step = 4.0
	_depth_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_depth_slider.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			_dispatch_override({"color_depth": v})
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
		var node: Node = get_parent()
		while node != null:
			if node.has_method("toggle_fps"):
				node.call("toggle_fps")
				return
			node = node.get_parent()
	)
	disp_row.add_child(btn_fps)
	vbox.add_child(disp_row)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_status_label)

func _dispatch_override(extra: Dictionary) -> void:
	var cmd: Dictionary = {
		"action": "set_graphics",
		"preset": str(StateRegistry.graphics.get("preset", "high")),
		"keep_overrides": true,
	}
	for k: Variant in extra.keys():
		cmd[str(k)] = extra[k]
	CommandBus.execute(cmd)

func _sync_controls_from_state() -> void:
	_syncing = true
	var g: Dictionary = StateRegistry.graphics
	if _scale_slider != null:
		_scale_slider.value = float(g.get("render_scale", 1.0))
	if _dist_slider != null:
		_dist_slider.value = float(g.get("view_distance", 180.0))
	if _snap_slider != null:
		_snap_slider.value = float(g.get("vertex_snap_res", 160.0))
	if _depth_slider != null:
		_depth_slider.value = float(g.get("color_depth", 32.0))
	if _chk_shadows != null:
		_chk_shadows.button_pressed = bool(g.get("shadows_enabled", true))
	if _chk_ao != null:
		_chk_ao.button_pressed = bool(g.get("ao_enabled", true))
	if _chk_glow != null:
		_chk_glow.button_pressed = bool(g.get("glow_enabled", true))
	if _chk_fog != null:
		_chk_fog.button_pressed = bool(g.get("fog_enabled", false))
	if _tex_opt != null:
		var t_idx: int = TEX_MODES.find(str(g.get("texture_mode", "auto")))
		if t_idx >= 0:
			_tex_opt.select(t_idx)
	if _fps_opt != null:
		var f_idx: int = FPS_CAPS.find(int(g.get("fps_cap", 0)))
		if f_idx >= 0:
			_fps_opt.select(f_idx)
	_syncing = false

func _on_preset_changed(_preset: String) -> void:
	_sync_controls_from_state()
	_refresh_status()

func _refresh_status() -> void:
	if _status_label != null:
		var g: Dictionary = StateRegistry.graphics
		_status_label.text = "Preset: %s | Tex: %s | Scale: %.0f%% | Dist: %.0fm | FPS Cap: %s | Cam: %s" % [
			str(g.get("preset", "high")).to_upper(),
			str(g.get("texture_mode", "auto")),
			float(g.get("render_scale", 1.0)) * 100.0,
			float(g.get("view_distance", 180.0)),
			"Max" if int(g.get("fps_cap", 0)) == 0 else str(int(g.get("fps_cap", 0))),
			StateRegistry.camera_mode,
		]
