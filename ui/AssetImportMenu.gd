class_name AssetImportMenu
extends PanelContainer

signal assets_changed(summary: String)
signal play_mode_requested()

var _cat_target_opt: OptionButton = null
var _cat_filter_opt: OptionButton = null
var _file_list: ItemList = null
var _status_label: Label = null
var _file_dialog: FileDialog = null
var _dir_dialog: FileDialog = null
var _game_title_edit: LineEdit = null
var _start_region_opt: OptionButton = null
var _default_gfx_opt: OptionButton = null
var _default_cam_opt: OptionButton = null
var _hide_hud_chk: CheckBox = null
var _listed_items: Array[Dictionary] = []

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(680.0, 490.0)
	UITheme.style_panel(self, Color(0.22, 0.84, 0.62, 0.9))
	_build_ui()
	_build_dialogs()
	refresh_list()
	_load_game_config_ui()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	var title: Label = Label.new()
	title.text = "F8 — Files, Folder Importer & Game Setup"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var btn_play: Button = Button.new()
	btn_play.text = "Play Mode (Tab)"
	btn_play.pressed.connect(func() -> void: play_mode_requested.emit())
	header.add_child(btn_play)
	vbox.add_child(header)

	var scope_lbl: Label = Label.new()
	scope_lbl.name = "GameScopeLabel"
	scope_lbl.text = "Target Game Folder: %s" % (("games/" + Persistence.active_game_slug + "/") if not Persistence.active_game_slug.is_empty() else "Root Default Project")
	vbox.add_child(scope_lbl)

	var tabs: TabContainer = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(tabs)

	# --- TAB 1: Files & Folders Importer ---
	var imp_tab: VBoxContainer = VBoxContainer.new()
	imp_tab.name = "Files & Import"
	imp_tab.add_theme_constant_override("separation", 6)
	tabs.add_child(imp_tab)

	var hint: Label = Label.new()
	hint.text = "Tip: Drag & drop files or folders right onto the game window to auto-sort them into the right folder."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	imp_tab.add_child(hint)

	var import_row: HBoxContainer = HBoxContainer.new()
	var tgt_lbl: Label = Label.new()
	tgt_lbl.text = "Destination:"
	import_row.add_child(tgt_lbl)

	_cat_target_opt = OptionButton.new()
	_cat_target_opt.add_item("auto")
	for k: String in ProjectLayout.get_category_keys():
		_cat_target_opt.add_item(k)
	import_row.add_child(_cat_target_opt)

	var btn_imp_file: Button = Button.new()
	btn_imp_file.text = "Import File(s)"
	btn_imp_file.pressed.connect(func() -> void:
		if _file_dialog != null:
			_file_dialog.popup_centered(Vector2i(760, 480))
	)
	import_row.add_child(btn_imp_file)

	var btn_imp_dir: Button = Button.new()
	btn_imp_dir.text = "Import Folder"
	btn_imp_dir.pressed.connect(func() -> void:
		if _dir_dialog != null:
			_dir_dialog.popup_centered(Vector2i(760, 480))
	)
	import_row.add_child(btn_imp_dir)

	var btn_ensure: Button = Button.new()
	btn_ensure.text = "Rebuild Folders"
	btn_ensure.pressed.connect(func() -> void:
		var r: Dictionary = ProjectLayout.ensure_structure(true)
		_status_label.text = "Verified %d folders (%d newly created)." % [int(r.get("verified_count", 0)), (r.get("created", []) as Array).size()]
		assets_changed.emit(_status_label.text)
		refresh_list()
	)
	import_row.add_child(btn_ensure)
	imp_tab.add_child(import_row)

	# Filter & folder tools row
	var filt_row: HBoxContainer = HBoxContainer.new()
	var f_lbl: Label = Label.new()
	f_lbl.text = "Browse:"
	filt_row.add_child(f_lbl)

	_cat_filter_opt = OptionButton.new()
	_cat_filter_opt.add_item("all")
	for k: String in ProjectLayout.get_category_keys():
		_cat_filter_opt.add_item(k)
	_cat_filter_opt.item_selected.connect(func(_i: int) -> void: refresh_list())
	_cat_filter_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filt_row.add_child(_cat_filter_opt)

	var btn_rescan: Button = Button.new()
	btn_rescan.text = "Rescan"
	btn_rescan.pressed.connect(refresh_list)
	filt_row.add_child(btn_rescan)

	var btn_open: Button = Button.new()
	btn_open.text = "Open Folder"
	btn_open.pressed.connect(_on_open_selected_folder)
	filt_row.add_child(btn_open)
	imp_tab.add_child(filt_row)

	_file_list = ItemList.new()
	_file_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_file_list.custom_minimum_size = Vector2(0.0, 210.0)
	imp_tab.add_child(_file_list)

	var item_actions: HBoxContainer = HBoxContainer.new()
	var btn_spawn_sel: Button = Button.new()
	btn_spawn_sel.text = "Spawn Selected Model"
	btn_spawn_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_spawn_sel.pressed.connect(_on_spawn_selected)
	item_actions.add_child(btn_spawn_sel)

	var btn_del_file: Button = Button.new()
	btn_del_file.text = "Delete File"
	btn_del_file.pressed.connect(_on_delete_selected)
	item_actions.add_child(btn_del_file)
	imp_tab.add_child(item_actions)

	# --- TAB 2: Game Project Settings (Turn into a Game) ---
	var game_tab: VBoxContainer = VBoxContainer.new()
	game_tab.name = "Game Settings"
	game_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(game_tab)

	var gt_row: HBoxContainer = HBoxContainer.new()
	var gt_lbl: Label = Label.new()
	gt_lbl.text = "Game Title:"
	gt_lbl.custom_minimum_size = Vector2(140.0, 0.0)
	gt_row.add_child(gt_lbl)
	_game_title_edit = LineEdit.new()
	_game_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gt_row.add_child(_game_title_edit)
	game_tab.add_child(gt_row)

	var sr_row: HBoxContainer = HBoxContainer.new()
	var sr_lbl: Label = Label.new()
	sr_lbl.text = "Start Region:"
	sr_lbl.custom_minimum_size = Vector2(140.0, 0.0)
	sr_row.add_child(sr_lbl)
	_start_region_opt = OptionButton.new()
	_start_region_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for rid: String in Persistence.list_regions():
		_start_region_opt.add_item(rid)
	sr_row.add_child(_start_region_opt)
	game_tab.add_child(sr_row)

	var dg_row: HBoxContainer = HBoxContainer.new()
	var dg_lbl: Label = Label.new()
	dg_lbl.text = "Default Graphics:"
	dg_lbl.custom_minimum_size = Vector2(140.0, 0.0)
	dg_row.add_child(dg_lbl)
	_default_gfx_opt = OptionButton.new()
	for p: String in CommandBus.VALID_GRAPHICS:
		_default_gfx_opt.add_item(p)
	_default_gfx_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dg_row.add_child(_default_gfx_opt)
	game_tab.add_child(dg_row)

	var dc_row: HBoxContainer = HBoxContainer.new()
	var dc_lbl: Label = Label.new()
	dc_lbl.text = "Default Camera:"
	dc_lbl.custom_minimum_size = Vector2(140.0, 0.0)
	dc_row.add_child(dc_lbl)
	_default_cam_opt = OptionButton.new()
	for m: String in CommandBus.VALID_CAMERA_MODES:
		_default_cam_opt.add_item(m)
	_default_cam_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dc_row.add_child(_default_cam_opt)
	game_tab.add_child(dc_row)

	_hide_hud_chk = CheckBox.new()
	_hide_hud_chk.text = "Start in clean Play Mode (hide editor hotkeys until F1-F8 or Tab is pressed)"
	game_tab.add_child(_hide_hud_chk)

	var save_cfg_btn: Button = Button.new()
	save_cfg_btn.text = "Save Game Config (state/game_config.json)"
	save_cfg_btn.pressed.connect(_on_save_game_config)
	game_tab.add_child(save_cfg_btn)

	var export_note: Label = Label.new()
	export_note.text = "To package as a standalone game: run ./export.sh linux or ./export.sh windows (or GitHub Actions 'Build Executables')."
	export_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	game_tab.add_child(export_note)

	_status_label = Label.new()
	_status_label.text = "Ready."
	vbox.add_child(_status_label)

func _build_dialogs() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.filters = PackedStringArray([
		"*.glb,*.gltf,*.png,*.jpg,*.jpeg,*.webp,*.svg,*.hdr,*.exr,*.ogg,*.wav,*.mp3,*.json,*.anim,*.tres,*.res ; All Supported Files",
		"*.glb,*.gltf ; 3D Models",
		"*.png,*.jpg,*.jpeg,*.webp,*.svg ; Textures & UI",
		"*.hdr,*.exr ; Skyboxes & Lighting (HDRI)",
		"*.ogg,*.wav,*.mp3 ; Audio",
		"*.json ; Regions / Cutscenes / Prefabs",
		"*.anim,*.tres,*.res ; Animations",
	])
	_file_dialog.files_selected.connect(import_paths)
	add_child(_file_dialog)

	_dir_dialog = FileDialog.new()
	_dir_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_dir_dialog.dir_selected.connect(func(dir_path: String) -> void:
		import_paths(PackedStringArray([dir_path]))
	)
	add_child(_dir_dialog)

func import_paths(paths: PackedStringArray) -> void:
	var cat_override: String = _cat_target_opt.get_item_text(_cat_target_opt.selected) if _cat_target_opt != null else "auto"
	var ok_count: int = 0
	var skip_count: int = 0
	var last_cat: String = ""

	for p: String in paths:
		if DirAccess.dir_exists_absolute(p):
			var r: Dictionary = ProjectLayout.import_folder_recursive(p, cat_override)
			ok_count += int(r.get("imported_count", 0))
			skip_count += int(r.get("skipped_count", 0))
			var imps: Array = r.get("imported", [])
			if not imps.is_empty() and imps[0] is Dictionary:
				last_cat = str((imps[0] as Dictionary).get("category", ""))
		else:
			var rf: Dictionary = ProjectLayout.import_file(p, cat_override)
			if bool(rf.get("ok", false)):
				ok_count += 1
				last_cat = str(rf.get("category", ""))
			else:
				skip_count += 1

	var msg: String = "Imported %d file(s)%s (%d skipped)" % [
		ok_count,
		(" into %s" % last_cat) if ok_count == 1 and not last_cat.is_empty() else "",
		skip_count,
	]
	_status_label.text = msg
	assets_changed.emit(msg)
	refresh_list()

func refresh_list() -> void:
	var scope_lbl: Label = get_node_or_null("VBoxContainer/GameScopeLabel") as Label
	if scope_lbl != null:
		scope_lbl.text = "Target Game Folder: %s" % (("games/" + Persistence.active_game_slug + "/") if not Persistence.active_game_slug.is_empty() else "Root Default Project")
	if _file_list == null or _cat_filter_opt == null:
		return
	_file_list.clear()
	var filt: String = _cat_filter_opt.get_item_text(_cat_filter_opt.selected)
	_listed_items = ProjectLayout.list_category_files(filt)
	for item: Dictionary in _listed_items:
		var kb: float = float(item.get("size_bytes", 0)) / 1024.0
		_file_list.add_item("[%s]  %s  (%.1f KB)" % [str(item.get("category", "")), str(item.get("name", "")), kb])

func _on_open_selected_folder() -> void:
	var filt: String = _cat_filter_opt.get_item_text(_cat_filter_opt.selected)
	var target_res: String = "res://assets" if filt == "all" else str(ProjectLayout.CATEGORY_DIRS.get(filt, "res://assets"))
	var abs_dir: String = Persistence.resolve_path(target_res)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	OS.shell_open(abs_dir)
	_status_label.text = "Opened %s" % abs_dir

func _on_spawn_selected() -> void:
	var sel: PackedInt32Array = _file_list.get_selected_items()
	if sel.is_empty():
		_status_label.text = "Select a model or prefab first."
		return
	var item: Dictionary = _listed_items[sel[0]]
	var cat: String = str(item.get("category", ""))
	var fname: String = str(item.get("name", ""))
	var base_p: Vector3 = StateRegistry.arr_to_vec3(StateRegistry.player_telemetry.get("pos", [0.0, 0.0, 6.0])) + Vector3(0.0, 0.0, -4.5)
	if cat == "models":
		CommandBus.execute({
			"action": "spawn_entity",
			"category": "building",
			"model": fname,
			"pos": StateRegistry.vec3_to_arr(base_p),
			"scale": [1.0, 1.0, 1.0],
		})
		_status_label.text = "Spawned model '%s' ahead of player." % fname
		assets_changed.emit(_status_label.text)
	elif cat == "prefabs":
		var data: Dictionary = ProjectLayout.load_prefab(fname.trim_suffix(".json"))
		if not data.is_empty():
			data["action"] = "spawn_entity"
			data["pos"] = StateRegistry.vec3_to_arr(base_p)
			CommandBus.execute(data)
			_status_label.text = "Spawned prefab '%s'." % fname
			assets_changed.emit(_status_label.text)
	else:
		_status_label.text = "Only 'models' and 'prefabs' can be spawned directly."

func _on_delete_selected() -> void:
	var sel: PackedInt32Array = _file_list.get_selected_items()
	if sel.is_empty():
		return
	var item: Dictionary = _listed_items[sel[0]]
	var abs_path: String = str(item.get("abs_path", ""))
	if FileAccess.file_exists(abs_path) and DirAccess.remove_absolute(abs_path) == OK:
		_status_label.text = "Deleted %s" % str(item.get("name", ""))
		assets_changed.emit(_status_label.text)
		refresh_list()

func _load_game_config_ui() -> void:
	var cfg: Dictionary = ProjectLayout.load_game_config()
	_game_title_edit.text = str(cfg.get("game_title", "Hallorama Protot"))
	_hide_hud_chk.button_pressed = bool(cfg.get("hide_editor_hud_on_play", false))
	var sr: String = str(cfg.get("start_region", "sandbox_01"))
	for i: int in range(_start_region_opt.item_count):
		if _start_region_opt.get_item_text(i) == sr:
			_start_region_opt.select(i)
			break
	var dg: String = str(cfg.get("default_graphics", "high"))
	var dg_idx: int = CommandBus.VALID_GRAPHICS.find(dg)
	if dg_idx >= 0:
		_default_gfx_opt.select(dg_idx)
	var dc: String = str(cfg.get("default_camera_mode", "third_person"))
	var dc_idx: int = CommandBus.VALID_CAMERA_MODES.find(dc)
	if dc_idx >= 0:
		_default_cam_opt.select(dc_idx)

func _on_save_game_config() -> void:
	var cfg: Dictionary = {
		"game_title": _game_title_edit.text.strip_edges() if not _game_title_edit.text.strip_edges().is_empty() else "Hallorama Protot",
		"start_region": _start_region_opt.get_item_text(_start_region_opt.selected) if _start_region_opt.item_count > 0 else "sandbox_01",
		"start_story_node": StateRegistry.active_story_node,
		"default_graphics": _default_gfx_opt.get_item_text(_default_gfx_opt.selected),
		"default_camera_mode": _default_cam_opt.get_item_text(_default_cam_opt.selected),
		"hide_editor_hud_on_play": _hide_hud_chk.button_pressed,
	}
	if ProjectLayout.save_game_config(cfg):
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_title(str(cfg["game_title"]))
		_status_label.text = "Saved state/game_config.json ('%s')." % str(cfg["game_title"])
		assets_changed.emit(_status_label.text)
