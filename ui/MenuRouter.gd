class_name MenuRouter
extends CanvasLayer

var _panels: Dictionary = {}
var _bar_buttons: Dictionary = {}
var _active_key: String = ""
var _play_mode: bool = false
var _show_fps: bool = true
var _hud_bar: PanelContainer = null
var _status_panel: PanelContainer = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _status_hud: Label = null
var _crosshair: ColorRect = null
var _palette_panel: PanelContainer = null
var _palette_input: LineEdit = null
var _interact_panel: PanelContainer = null
var _interact_label: Label = null
var _mission_panel: PanelContainer = null
var _mission_label: Label = null
var _letterbox_top: ColorRect = null
var _letterbox_bot: ColorRect = null
var _letterbox_target: float = 0.0
var _letterbox_cur: float = 0.0
var _nearest_dialogue_id: String = ""
var _nearest_entity_id: String = ""
var _dialogue_open: bool = false
var _hud_timer: float = 0.0
var _dev_menu: DevMenu = null
var _feel_menu: FeelTriggerMenu = null
var _story_menu: StoryCinemaMenu = null
var _collab_menu: CollabMenu = null
var _import_menu: AssetImportMenu = null
var _games_menu: GameHubMenu = null
var _build_studio: BuildMoveStudio = null
var _anim_menu: AnimationMenu = null

func setup(
	dev_menu: DevMenu,
	feel_menu: FeelTriggerMenu,
	story_menu: StoryCinemaMenu,
	gfx_menu: GraphicsMenu,
	console_menu: CommandConsole,
	collab_menu: CollabMenu = null,
	import_menu: AssetImportMenu = null,
	games_menu: GameHubMenu = null,
	build_studio: BuildMoveStudio = null,
	anim_menu: AnimationMenu = null
) -> void:
	layer = 10
	_dev_menu = dev_menu
	_feel_menu = feel_menu
	_story_menu = story_menu
	_collab_menu = collab_menu
	_import_menu = import_menu
	_games_menu = games_menu
	_build_studio = build_studio
	_anim_menu = anim_menu

	# Cinematic letterbox bars (drawn behind menus, animated during live cutscenes)
	_letterbox_top = ColorRect.new()
	_letterbox_top.color = Color(0.0, 0.0, 0.0, 0.96)
	_letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_top.anchor_left = 0.0
	_letterbox_top.anchor_right = 1.0
	_letterbox_top.anchor_top = 0.0
	_letterbox_top.anchor_bottom = 0.0
	_letterbox_top.offset_bottom = 0.0
	add_child(_letterbox_top)

	_letterbox_bot = ColorRect.new()
	_letterbox_bot.color = Color(0.0, 0.0, 0.0, 0.96)
	_letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_bot.anchor_left = 0.0
	_letterbox_bot.anchor_right = 1.0
	_letterbox_bot.anchor_top = 1.0
	_letterbox_bot.anchor_bottom = 1.0
	_letterbox_bot.offset_top = 0.0
	add_child(_letterbox_bot)

	# Clickable top menu bar (no need to memorize F-keys)
	_hud_bar = PanelContainer.new()
	_hud_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_bar.position = Vector2(12.0, 10.0)
	UITheme.style_pill(_hud_bar)
	var bar_row: HBoxContainer = HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 4)
	_hud_bar.add_child(bar_row)

	if build_studio != null:
		_add_bar_btn(bar_row, "BUILD", "B Build / Move")
		(_bar_buttons["BUILD"] as Button).modulate = Color(0.58, 1.0, 0.72)
	if anim_menu != null:
		_add_bar_btn(bar_row, "ANIM", "N Anims")
		(_bar_buttons["ANIM"] as Button).modulate = Color(0.92, 0.68, 1.0)
	_add_bar_btn(bar_row, "F1", "F1 Dev")
	_add_bar_btn(bar_row, "F2", "F2 Feel")
	_add_bar_btn(bar_row, "F3", "F3 Story")
	_add_bar_btn(bar_row, "F4", "F4 Gfx")
	_add_bar_btn(bar_row, "F6", "F6 Console")
	if collab_menu != null:
		_add_bar_btn(bar_row, "F7", "F7 Collab")
	if import_menu != null:
		_add_bar_btn(bar_row, "F8", "F8 Files")
	if games_menu != null:
		_add_bar_btn(bar_row, "F10", "F10 Games")

	var btn_save: Button = Button.new()
	btn_save.text = "F5 Save"
	btn_save.pressed.connect(func() -> void:
		CommandBus.execute({"action": "save_snapshot", "path": Persistence.REGION_PATH})
		show_toast("Saved region snapshot")
	)
	bar_row.add_child(btn_save)

	var btn_play: Button = Button.new()
	btn_play.text = "Play (Tab)"
	btn_play.pressed.connect(func() -> void: set_play_mode(true))
	bar_row.add_child(btn_play)

	var btn_pal: Button = Button.new()
	btn_pal.text = "Ctrl+K"
	btn_pal.pressed.connect(func() -> void: toggle_palette())
	bar_row.add_child(btn_pal)

	var btn_help: Button = Button.new()
	btn_help.text = "?"
	btn_help.pressed.connect(func() -> void: toggle_panel("HELP"))
	bar_row.add_child(btn_help)

	add_child(_hud_bar)

	# Top-right live active mission tracker pill
	_mission_panel = PanelContainer.new()
	_mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_panel.anchor_left = 1.0
	_mission_panel.anchor_right = 1.0
	_mission_panel.offset_left = -330.0
	_mission_panel.offset_right = -12.0
	_mission_panel.offset_top = 54.0
	_mission_panel.offset_bottom = 128.0
	_mission_panel.visible = false
	UITheme.style_panel(_mission_panel, Color(0.96, 0.78, 0.28, 0.9))
	_mission_label = Label.new()
	_mission_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_mission_panel.add_child(_mission_label)
	add_child(_mission_panel)

	# Bottom-left live telemetry pill
	_status_panel = PanelContainer.new()
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.anchor_top = 1.0
	_status_panel.anchor_bottom = 1.0
	_status_panel.offset_left = 12.0
	_status_panel.offset_top = -42.0
	_status_panel.offset_right = 820.0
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
	_toast_panel.offset_left = -450.0
	_toast_panel.offset_right = -12.0
	_toast_panel.offset_top = -54.0
	_toast_panel.offset_bottom = -12.0
	_toast_panel.visible = false
	UITheme.style_toast(_toast_panel)
	_toast_label = Label.new()
	_toast_panel.add_child(_toast_label)
	add_child(_toast_panel)

	# Quick Action Palette (Ctrl+K)
	_palette_panel = PanelContainer.new()
	_palette_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_palette_panel.anchor_left = 0.5
	_palette_panel.anchor_right = 0.5
	_palette_panel.offset_left = -240.0
	_palette_panel.offset_right = 240.0
	_palette_panel.offset_top = 74.0
	_palette_panel.offset_bottom = 154.0
	_palette_panel.visible = false
	UITheme.style_panel(_palette_panel, Color(0.98, 0.78, 0.28, 0.95))
	var pal_vbox: VBoxContainer = VBoxContainer.new()
	var pal_lbl: Label = Label.new()
	pal_lbl.text = "Quick Palette (potato, ps2, balanced, high, ultra, wire, 1p, 3p, photo, mission, talk, save, reset, slam, play, fps, games, import)"
	pal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	pal_vbox.add_child(pal_lbl)
	_palette_input = LineEdit.new()
	_palette_input.placeholder_text = "Type a command and press Enter..."
	_palette_input.text_submitted.connect(_on_palette_submit)
	pal_vbox.add_child(_palette_input)
	_palette_panel.add_child(pal_vbox)
	add_child(_palette_panel)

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

	# Bottom-center proximity interact prompt ([E] Talk)
	_interact_panel = PanelContainer.new()
	_interact_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_panel.anchor_left = 0.5
	_interact_panel.anchor_right = 0.5
	_interact_panel.anchor_top = 1.0
	_interact_panel.anchor_bottom = 1.0
	_interact_panel.offset_left = -150.0
	_interact_panel.offset_right = 150.0
	_interact_panel.offset_top = -94.0
	_interact_panel.offset_bottom = -58.0
	_interact_panel.visible = false
	UITheme.style_pill(_interact_panel)
	_interact_label = Label.new()
	_interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_panel.add_child(_interact_label)
	add_child(_interact_panel)

	_register_panel("F1", dev_menu, "F1 — Dev Menu & Character Templates", Vector2(540.0, 600.0))
	_register_panel("F2", feel_menu, "F2 — Feel & Event Triggers", Vector2(700.0, 520.0))
	_register_panel("F3", story_menu, "F3 — Story, Missions & Live Cutscenes", Vector2(1020.0, 600.0))
	_register_panel("F4", gfx_menu, "F4 — Graphics (Potato → Max PC) & Camera", Vector2(540.0, 500.0))
	_register_panel("F6", console_menu, "F6 — Command Console, WS & Co-op", Vector2(680.0, 520.0))
	if collab_menu != null:
		_register_panel("F7", collab_menu, "F7 — Collab & Workspaces", Vector2(640.0, 520.0))
	if import_menu != null:
		_register_panel("F8", import_menu, "F8 — Files, Import & Game Setup", Vector2(700.0, 540.0))
		import_menu.assets_changed.connect(func(summary: String) -> void:
			if _dev_menu != null:
				_dev_menu.refresh_assets()
			show_toast(summary)
		)
		import_menu.play_mode_requested.connect(func() -> void: set_play_mode(true))
	if games_menu != null:
		_register_panel("F10", games_menu, "F10 — Multi-Game Hub", Vector2(700.0, 540.0))
		games_menu.close_requested.connect(close_all)

	if build_studio != null:
		build_studio.visible = false
		add_child(build_studio)
		build_studio.close_requested.connect(close_all)
		build_studio.assets_changed.connect(func(msg: String) -> void:
			if _dev_menu != null:
				_dev_menu.refresh_assets()
			show_toast(msg)
		)
		_panels["BUILD"] = build_studio

	if anim_menu != null:
		_register_panel("ANIM", anim_menu, "N — Animation Menu & Complete Entity Design", Vector2(780.0, 560.0))
		anim_menu.open_entity_editor_requested.connect(func(eid: String) -> void:
			StateRegistry.selected_entity_id = eid
			toggle_panel("F1")
			if _dev_menu != null:
				_dev_menu.refresh_templates()
		)
		anim_menu.assets_changed.connect(func(msg: String) -> void:
			if _dev_menu != null:
				_dev_menu.refresh_assets()
			show_toast(msg)
		)

	var help_panel: PanelContainer = PanelContainer.new()
	help_panel.custom_minimum_size = Vector2(540.0, 0.0)
	UITheme.style_panel(help_panel, Color(0.55, 0.72, 0.98, 0.95))
	var h_lbl: Label = Label.new()
	h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	h_lbl.text = "QUICK CONTROLS & WORKFLOW\n• EASIEST START: Press B (green 'B Build / Move') to add files, click objects & move them!\n• ANIMATIONS: Press N (purple 'N Anims') to assign/create animation sets & full entity designs!\n• Every menu has a title bar: drag to move, S / M / L sizes, □ maximize/restore, ◢ corner resize!\n• Move: WASD  |  Jump: Space  |  Attack: Left Click  |  Parry: Right Click  |  Talk: E\n• Camera: V (1st/3rd Person)  |  P (Photo Mode + Scroll Zoom)  |  G (Groundbreak)\n• Play Mode: Tab (hides editor UI)  |  Undo: Ctrl+Z  |  Quick Actions: Ctrl+K\n• Menus: B Build/Move · N Anims · F1 Dev/Templates/Entity Editor · F2 Feel/Triggers · F3 Story/Missions/Cutscenes · F4 Potato→Max Graphics · F6 Console/WS/Co-op · F7 Collab · F8 Import · F10 Multi-Game Hub\n• Update anytime: ./update.sh  (or click 'Update Hallorama Protot')"
	help_panel.add_child(h_lbl)
	_register_panel("HELP", help_panel, "Help & Quick Reference", Vector2(580.0, 390.0))

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.files_dropped.connect(_on_files_dropped)

	_update_mouse_mode()
	_refresh_status_hud()

func _add_bar_btn(row: HBoxContainer, key: String, label_txt: String) -> void:
	var btn: Button = Button.new()
	btn.text = label_txt
	btn.toggle_mode = true
	btn.pressed.connect(func() -> void: toggle_panel(key))
	row.add_child(btn)
	_bar_buttons[key] = btn

func _process(delta: float) -> void:
	_hud_timer += delta
	if _hud_timer >= 0.15:
		_hud_timer = 0.0
		_refresh_status_hud()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false
	if absf(_letterbox_cur - _letterbox_target) > 0.5:
		_letterbox_cur = lerpf(_letterbox_cur, _letterbox_target, clampf(delta * 8.0, 0.0, 1.0))
		if _letterbox_top != null:
			_letterbox_top.offset_bottom = _letterbox_cur
		if _letterbox_bot != null:
			_letterbox_bot.offset_top = -_letterbox_cur

func toggle_fps() -> void:
	_show_fps = not _show_fps
	_refresh_status_hud()
	show_toast("FPS counter: %s" % ("ON" if _show_fps else "OFF"), 1.8)

func toggle_palette() -> void:
	if _palette_panel == null:
		return
	var next_vis: bool = not _palette_panel.visible
	_palette_panel.visible = next_vis
	if next_vis and _palette_input != null:
		_palette_input.text = ""
		_palette_input.grab_focus()
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_update_mouse_mode()

func _on_palette_submit(raw: String) -> void:
	var q: String = raw.strip_edges().to_lower()
	_palette_panel.visible = false
	_update_mouse_mode()
	if q.is_empty():
		return
	match q:
		"potato", "low":
			CommandBus.execute({"action": "set_graphics", "preset": "potato"})
			show_toast("Graphics: POTATO (Ultra Low)")
		"ps2":
			CommandBus.execute({"action": "set_graphics", "preset": "ps2"})
			show_toast("Graphics: PS2")
		"balanced", "mid":
			CommandBus.execute({"action": "set_graphics", "preset": "balanced"})
			show_toast("Graphics: BALANCED")
		"high":
			CommandBus.execute({"action": "set_graphics", "preset": "high"})
			show_toast("Graphics: HIGH")
		"ultra", "max":
			CommandBus.execute({"action": "set_graphics", "preset": "ultra"})
			show_toast("Graphics: ULTRA (Max PC)")
		"wire", "wireframe":
			CommandBus.execute({"action": "set_graphics", "preset": "wireframe"})
			show_toast("Graphics: WIREFRAME")
		"mission", "start mission":
			CommandBus.execute({"action": "start_mission", "mission_id": "msn_gate_intro"})
			show_toast("Started Mission: msn_gate_intro")
		"1p", "first", "fps_cam":
			CommandBus.execute({"action": "set_camera_mode", "mode": "first_person"})
		"3p", "third":
			CommandBus.execute({"action": "set_camera_mode", "mode": "third_person"})
		"photo":
			CommandBus.execute({"action": "set_photo_mode", "enabled": not StateRegistry.photo_mode})
		"save":
			CommandBus.execute({"action": "save_snapshot", "path": Persistence.REGION_PATH})
			show_toast("Saved region snapshot")
		"reset":
			CommandBus.execute({"action": "load_snapshot", "path": Persistence.REGION_PATH})
			show_toast("Reset world snapshot")
		"slam", "groundbreak":
			CommandBus.execute({"action": "trigger_groundbreak", "radius": 9.0, "force": 22.0})
		"play":
			set_play_mode(true)
		"fps":
			toggle_fps()
		"build", "move", "add":
			toggle_panel("BUILD")
		"anim", "anims", "animation", "design":
			toggle_panel("ANIM")
		"dev", "spawn", "templates", "characters":
			toggle_panel("F1")
		"feel", "triggers":
			toggle_panel("F2")
		"story", "cinema", "missions", "cutscenes":
			toggle_panel("F3")
		"gfx", "graphics":
			toggle_panel("F4")
		"console", "ws", "coop":
			toggle_panel("F6")
		"collab", "merge":
			toggle_panel("F7")
		"import", "files":
			toggle_panel("F8")
		"games", "new game", "hub":
			toggle_panel("F10")
		"help", "?":
			toggle_panel("HELP")
		"dialogue", "talk":
			CommandBus.execute({"action": "play_dialogue", "dialogue_id": "dlg_guard_intro.json"})
		_:
			show_toast("Unknown quick action: '%s'" % q, 2.5)

func set_cinema_bars(active: bool) -> void:
	_letterbox_target = 64.0 if active else 0.0

func update_mission_hud(summary: Dictionary) -> void:
	if _mission_panel == null or _mission_label == null:
		return
	var aid: String = str(summary.get("active_id", ""))
	if aid.is_empty():
		_mission_panel.visible = false
		return
	var lines: Array[String] = ["MISSION: %s" % str(summary.get("title", aid))]
	var conds: Variant = summary.get("conditions", [])
	if conds is Array:
		for c_v: Variant in (conds as Array):
			if c_v is Dictionary:
				var c: Dictionary = c_v as Dictionary
				var mark: String = "[✓]" if bool(c.get("done", false)) else "[%d/%d]" % [int(c.get("current", 0)), int(c.get("required", 1))]
				lines.append("%s %s" % [mark, str(c.get("label", ""))])
	_mission_label.text = "\n".join(lines)
	_mission_panel.visible = true

func refresh_after_game_switch(display_title: String) -> void:
	if _dev_menu != null:
		_dev_menu.refresh_assets()
		_dev_menu.refresh_regions()
		_dev_menu.refresh_entities()
		if _dev_menu.has_method("refresh_templates"):
			_dev_menu.call("refresh_templates")
	if _feel_menu != null:
		_feel_menu.rebuild_trigger_table()
	if _story_menu != null:
		_story_menu.refresh_all()
	if _collab_menu != null:
		_collab_menu.refresh_workspaces()
	if _import_menu != null:
		_import_menu.refresh_list()
	if _games_menu != null:
		_games_menu.refresh_games()
	if _build_studio != null:
		_build_studio.refresh_all()
	if _anim_menu != null:
		_anim_menu.refresh_all()
	show_toast("Switched game -> %s" % display_title, 3.0)
	_refresh_status_hud()

func set_dialogue_open(is_open: bool) -> void:
	_dialogue_open = is_open
	_refresh_interact_prompt()
	_update_mouse_mode()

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
		show_toast("Play Mode ON — press Tab or B / N / F1-F10 for editor menus", 2.4)

func _on_files_dropped(files: PackedStringArray) -> void:
	if _build_studio != null:
		_build_studio.import_and_use_paths(files)
		if _dev_menu != null:
			_dev_menu.refresh_assets()
		if _import_menu != null:
			_import_menu.refresh_list()
		if _anim_menu != null:
			_anim_menu.refresh_all()
		return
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

func _refresh_interact_prompt() -> void:
	_nearest_dialogue_id = ""
	_nearest_entity_id = ""
	if _interact_panel == null or _interact_label == null:
		return
	var ui_busy: bool = _dialogue_open or (not _active_key.is_empty()) or (_palette_panel != null and _palette_panel.visible)
	if ui_busy:
		_interact_panel.visible = false
		return

	var p_arr: Array = StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 0.0])
	var p_pos: Vector3 = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])) if p_arr.size() >= 3 else Vector3.ZERO
	var best_dist: float = 3.8
	for ent: Dictionary in StateRegistry.get_entity_list():
		if str(ent.get("category", "")) != "character":
			continue
		if bool(ent.get("defeated", false)):
			continue
		var dlg_id: String = str(ent.get("dialogue", "")).strip_edges()
		if dlg_id.is_empty():
			continue
		var e_arr: Array = ent.get("pos", [])
		if e_arr.size() < 3:
			continue
		var e_pos: Vector3 = Vector3(float(e_arr[0]), float(e_arr[1]), float(e_arr[2]))
		var d: float = p_pos.distance_to(e_pos)
		if d <= best_dist:
			best_dist = d
			_nearest_dialogue_id = dlg_id
			_nearest_entity_id = str(ent.get("id", "NPC"))

	if not _nearest_dialogue_id.is_empty():
		_interact_label.text = "[E] Talk to %s" % _nearest_entity_id
		_interact_panel.visible = true
	else:
		_interact_panel.visible = false

func _refresh_status_hud() -> void:
	_refresh_interact_prompt()
	if _status_hud == null:
		return
	var pt: Dictionary = StateRegistry.player_telemetry
	var hp_v: float = float(pt.get("hp", 100.0))
	var max_hp_v: float = float(pt.get("max_hp", 100.0))
	var g_tag: String = Persistence.active_game_slug if not Persistence.active_game_slug.is_empty() else "root"
	var fps_str: String = ("  |  FPS: %d" % Engine.get_frames_per_second()) if _show_fps else ""
	_status_hud.text = "Game: %s  |  Region: %s  |  Story: %s  |  HP: %.0f/%.0f  |  %s  |  %s  |  %s%s  |  Ents: %d%s" % [
		g_tag,
		StateRegistry.region_id,
		StateRegistry.active_story_node,
		hp_v,
		max_hp_v,
		str(pt.get("state", "IDLE")),
		str(StateRegistry.graphics.get("preset", "high")).to_upper(),
		"1P" if StateRegistry.camera_mode == "first_person" else "3P",
		" [PHOTO]" if StateRegistry.photo_mode else "",
		StateRegistry.entities.size(),
		fps_str,
	]

func _register_panel(key: String, panel: Control, title_text: String = "", init_size: Vector2 = Vector2.ZERO) -> void:
	var frame: MenuWindowFrame = MenuWindowFrame.new()
	frame.name = "Frame_" + key
	frame.visible = false
	add_child(frame)
	frame.setup(key, title_text if not title_text.is_empty() else key, panel, init_size)
	frame.close_requested.connect(close_all)
	_panels[key] = frame

func toggle_panel(key: String) -> void:
	if _play_mode:
		set_play_mode(false)
	if _palette_panel != null:
		_palette_panel.visible = false
	if _active_key == key:
		_active_key = ""
	else:
		_active_key = key

	for k: Variant in _panels.keys():
		var ks: String = str(k)
		var is_open: bool = (ks == _active_key)
		(_panels[k] as Control).visible = is_open
		if _bar_buttons.has(ks):
			(_bar_buttons[ks] as Button).set_pressed_no_signal(is_open)
	if _active_key == "BUILD" and _build_studio != null:
		_build_studio.refresh_all()
	if _active_key == "ANIM" and _anim_menu != null:
		_anim_menu.refresh_all()
	_update_mouse_mode()

func close_all() -> void:
	_active_key = ""
	if _palette_panel != null:
		_palette_panel.visible = false
	for k: Variant in _panels.keys():
		(_panels[k] as Control).visible = false
		if _bar_buttons.has(str(k)):
			(_bar_buttons[str(k)] as Button).set_pressed_no_signal(false)
	_update_mouse_mode()

func _update_mouse_mode() -> void:
	var want_visible: bool = (not _active_key.is_empty()) or (_palette_panel != null and _palette_panel.visible) or _dialogue_open
	if _crosshair != null:
		_crosshair.visible = not want_visible
	if DisplayServer.get_name() == "headless":
		return
	if want_visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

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

	if ke.ctrl_pressed and ke.keycode == KEY_K:
		toggle_palette()
		get_viewport().set_input_as_handled()
		return

	if ke.ctrl_pressed and ke.keycode == KEY_Z and not _is_typing_in_ui():
		CommandBus.execute({"action": "undo"})
		get_viewport().set_input_as_handled()
		return

	match ke.keycode:
		KEY_B:
			if not _is_typing_in_ui():
				toggle_panel("BUILD")
				get_viewport().set_input_as_handled()
		KEY_N:
			if not _is_typing_in_ui():
				toggle_panel("ANIM")
				get_viewport().set_input_as_handled()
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
		KEY_F10:
			toggle_panel("F10")
		KEY_E:
			if not _is_typing_in_ui() and not _dialogue_open and not _nearest_dialogue_id.is_empty():
				CommandBus.execute({"action": "play_dialogue", "dialogue_id": _nearest_dialogue_id})
				get_viewport().set_input_as_handled()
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
