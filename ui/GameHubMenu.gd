class_name GameHubMenu
extends PanelContainer

signal game_switched(slug: String, title: String)
signal close_requested()

var _games_list: ItemList = null
var _listed_games: Array[Dictionary] = []
var _name_edit: LineEdit = null
var _tpl_opt: OptionButton = null
var _chk_map: Dictionary = {}
var _active_label: Label = null
var _status_label: Label = null

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(640.0, 460.0)
	UITheme.style_panel(self, Color(0.98, 0.78, 0.28, 0.92))
	_build_ui()
	refresh_games()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	var title: Label = Label.new()
	title.text = "F10 — Multi-Game Hub (Isolated Per-Game Folders)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var btn_x: Button = Button.new()
	btn_x.text = "✕"
	btn_x.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(btn_x)
	vbox.add_child(header)

	_active_label = Label.new()
	vbox.add_child(_active_label)

	var tabs: TabContainer = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(tabs)

	# --- TAB 1: Your Games ---
	var list_tab: VBoxContainer = VBoxContainer.new()
	list_tab.name = "My Games"
	list_tab.add_theme_constant_override("separation", 6)
	tabs.add_child(list_tab)

	_games_list = ItemList.new()
	_games_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games_list.custom_minimum_size = Vector2(0.0, 220.0)
	list_tab.add_child(_games_list)

	var actions: HBoxContainer = HBoxContainer.new()
	var btn_load: Button = Button.new()
	btn_load.text = "Switch / Load Game"
	btn_load.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_load.pressed.connect(_on_load_selected)
	actions.add_child(btn_load)

	var btn_dup: Button = Button.new()
	btn_dup.text = "Duplicate"
	btn_dup.pressed.connect(_on_duplicate_selected)
	actions.add_child(btn_dup)

	var btn_open: Button = Button.new()
	btn_open.text = "Open Folder"
	btn_open.pressed.connect(_on_open_selected)
	actions.add_child(btn_open)

	var btn_del: Button = Button.new()
	btn_del.text = "Delete"
	btn_del.pressed.connect(_on_delete_selected)
	actions.add_child(btn_del)
	list_tab.add_child(actions)

	var extra_row: HBoxContainer = HBoxContainer.new()
	var btn_root: Button = Button.new()
	btn_root.text = "Use Root Default Project"
	btn_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_root.pressed.connect(func() -> void:
		GameManager.set_active_game("")
		refresh_games()
		game_switched.emit("", "Hallorama Protot (Root)")
		_status_label.text = "Switched to root project folder."
	)
	extra_row.add_child(btn_root)

	var btn_ref: Button = Button.new()
	btn_ref.text = "Refresh"
	btn_ref.pressed.connect(refresh_games)
	extra_row.add_child(btn_ref)

	var btn_upd: Button = Button.new()
	btn_upd.text = "Check Updates"
	btn_upd.pressed.connect(_on_check_updates)
	extra_row.add_child(btn_upd)
	list_tab.add_child(extra_row)

	# --- TAB 2: New Game Wizard ---
	var new_tab: VBoxContainer = VBoxContainer.new()
	new_tab.name = "Create New Game"
	new_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(new_tab)

	var n_row: HBoxContainer = HBoxContainer.new()
	var n_lbl: Label = Label.new()
	n_lbl.text = "Game Name:"
	n_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	n_row.add_child(n_lbl)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "e.g. Castle Quest, Drift City, Retro Arena"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_row.add_child(_name_edit)
	new_tab.add_child(n_row)

	var t_row: HBoxContainer = HBoxContainer.new()
	var t_lbl: Label = Label.new()
	t_lbl.text = "Starter Template:"
	t_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	t_row.add_child(t_lbl)
	_tpl_opt = OptionButton.new()
	for tpl: String in GameManager.TEMPLATES:
		_tpl_opt.add_item(tpl)
	_tpl_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_row.add_child(_tpl_opt)
	new_tab.add_child(t_row)

	var needs_lbl: Label = Label.new()
	needs_lbl.text = "Tailor Folders For This Game's Needs:"
	new_tab.add_child(needs_lbl)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	var need_defs: Array[Array] = [
		["animations", "Animations", true],
		["audio", "Audio (SFX/Music/Dlg)", true],
		["cutscenes", "Cutscenes", true],
		["dialogues", "Dialogues", true],
		["prefabs", "Prefabs", true],
		["workspaces", "Team Workspaces", true],
		["ui", "UI / Portraits", true],
	]
	for item: Array in need_defs:
		var chk: CheckBox = CheckBox.new()
		chk.text = str(item[1])
		chk.button_pressed = bool(item[2])
		_chk_map[str(item[0])] = chk
		grid.add_child(chk)
	new_tab.add_child(grid)

	var btn_create: Button = Button.new()
	btn_create.text = "Create Game & Switch Into It"
	btn_create.pressed.connect(_on_create_game)
	new_tab.add_child(btn_create)

	var note: Label = Label.new()
	note.text = "Each game gets its own completely isolated folder under games/<game_slug>/ (assets, regions, cutscenes, dialogues, prefabs, workspaces, bridge, exports)."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	new_tab.add_child(note)

	_status_label = Label.new()
	_status_label.text = "Ready."
	vbox.add_child(_status_label)

func refresh_games() -> void:
	if _active_label != null:
		var cur: String = Persistence.active_game_slug
		_active_label.text = "Active Game: %s" % (("games/" + cur + "/") if not cur.is_empty() else "Root Default (state/, assets/, ...)")
	if _games_list == null:
		return
	_games_list.clear()
	_listed_games = GameManager.list_games()
	for g: Dictionary in _listed_games:
		var slug: String = str(g.get("slug", ""))
		var marker: String = "★ " if slug == Persistence.active_game_slug else "  "
		_games_list.add_item("%s%s  [%s]  (%d entities) — games/%s/" % [
			marker,
			str(g.get("title", slug)),
			str(g.get("template", "sandbox")),
			int(g.get("entity_count", 0)),
			slug,
		])

func _selected_game() -> Dictionary:
	if _games_list == null:
		return {}
	var sel: PackedInt32Array = _games_list.get_selected_items()
	if sel.is_empty():
		return {}
	return _listed_games[sel[0]]

func _on_create_game() -> void:
	var raw_name: String = _name_edit.text.strip_edges()
	if raw_name.is_empty():
		_status_label.text = "Enter a game name first."
		return
	var tpl: String = _tpl_opt.get_item_text(_tpl_opt.selected)
	var needs: Dictionary = {}
	for k: Variant in _chk_map.keys():
		needs[str(k)] = (_chk_map[k] as CheckBox).button_pressed
	var res: Dictionary = GameManager.create_game(raw_name, tpl, needs)
	if not bool(res.get("ok", false)):
		_status_label.text = "Could not create game: %s" % str(res.get("error", "unknown"))
		return
	var slug: String = str(res["slug"])
	GameManager.set_active_game(slug)
	_name_edit.text = ""
	refresh_games()
	game_switched.emit(slug, str(res["title"]))
	_status_label.text = "Created '%s' (%d tailored folders) and switched into it." % [str(res["title"]), int(res.get("folders_created", 0))]

func _on_load_selected() -> void:
	var g: Dictionary = _selected_game()
	if g.is_empty():
		_status_label.text = "Select a game from the list first."
		return
	var slug: String = str(g["slug"])
	if GameManager.set_active_game(slug):
		refresh_games()
		game_switched.emit(slug, str(g.get("title", slug)))
		_status_label.text = "Loaded game '%s'." % str(g.get("title", slug))

func _on_duplicate_selected() -> void:
	var g: Dictionary = _selected_game()
	if g.is_empty():
		return
	var src_slug: String = str(g["slug"])
	var copy_name: String = "%s_copy_%d" % [src_slug, int(Time.get_unix_time_from_system()) % 1000]
	var res: Dictionary = GameManager.duplicate_game(src_slug, copy_name)
	if bool(res.get("ok", false)):
		refresh_games()
		_status_label.text = "Duplicated '%s' -> games/%s/" % [src_slug, str(res["slug"])]
	else:
		_status_label.text = "Duplicate failed: %s" % str(res.get("error", ""))

func _on_open_selected() -> void:
	var g: Dictionary = _selected_game()
	var dir_abs: String = str(g.get("abs_dir", GameManager.get_games_root_abs()))
	DirAccess.make_dir_recursive_absolute(dir_abs)
	OS.shell_open(dir_abs)
	_status_label.text = "Opened %s" % dir_abs

func _on_delete_selected() -> void:
	var g: Dictionary = _selected_game()
	if g.is_empty():
		return
	var slug: String = str(g["slug"])
	var was_active: bool = (slug == Persistence.active_game_slug)
	if GameManager.delete_game(slug):
		refresh_games()
		if was_active:
			game_switched.emit("", "Hallorama Protot (Root)")
		_status_label.text = "Deleted game '%s'." % slug

func _on_check_updates() -> void:
	var ver_abs: String = Persistence.resolve_root_path("res://VERSION")
	var cur_ver: String = "dev"
	if FileAccess.file_exists(ver_abs):
		var vf: FileAccess = FileAccess.open(ver_abs, FileAccess.READ)
		if vf != null:
			cur_ver = vf.get_as_text().strip_edges()
			vf.close()
	var script_abs: String = Persistence.resolve_root_path("res://update.sh")
	var out: Array = []
	var rc: int = OS.execute("bash", [script_abs, "--check"], out, true)
	if rc == 0 and not out.is_empty():
		var lines: PackedStringArray = str(out[0]).split("\n", false)
		_status_label.text = "v%s — %s" % [cur_ver, lines[lines.size() - 1] if not lines.is_empty() else "Checked."]
	else:
		_status_label.text = "v%s — Run ./update.sh in terminal to check/install updates." % cur_ver
