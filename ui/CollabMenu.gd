class_name CollabMenu
extends PanelContainer

const STRATEGIES: Array[String] = ["abort_on_conflict", "keep_both", "theirs", "ours"]

var _name_edit: LineEdit = null
var _author_edit: LineEdit = null
var _note_edit: LineEdit = null
var _ws_opt: OptionButton = null
var _strat_opt: OptionButton = null
var _report_view: TextEdit = null
var _status_label: Label = null

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(600.0, 440.0)
	UITheme.style_panel(self, Color(0.36, 0.88, 0.94, 0.9))
	_build_ui()
	refresh_workspaces()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "F7 — Workspaces & Team Merge (Git-Like JSON Layers)"
	vbox.add_child(title)

	# Save current state as an isolated workspace layer
	var save_row: HBoxContainer = HBoxContainer.new()
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "workspace (e.g. alex-castle)"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(_name_edit)

	_author_edit = LineEdit.new()
	_author_edit.placeholder_text = "author"
	_author_edit.text = "dev"
	_author_edit.custom_minimum_size = Vector2(100.0, 0.0)
	save_row.add_child(_author_edit)

	var btn_save: Button = Button.new()
	btn_save.text = "Save Layer"
	btn_save.pressed.connect(_on_save_workspace)
	save_row.add_child(btn_save)
	vbox.add_child(save_row)

	_note_edit = LineEdit.new()
	_note_edit.placeholder_text = "Optional note describing what you changed (great for teammates & AI)"
	vbox.add_child(_note_edit)

	vbox.add_child(HSeparator.new())

	# Workspace picker + actions
	var pick_row: HBoxContainer = HBoxContainer.new()
	_ws_opt = OptionButton.new()
	_ws_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick_row.add_child(_ws_opt)

	var btn_refresh: Button = Button.new()
	btn_refresh.text = "Refresh"
	btn_refresh.pressed.connect(refresh_workspaces)
	pick_row.add_child(btn_refresh)

	var btn_load: Button = Button.new()
	btn_load.text = "Load"
	btn_load.pressed.connect(_on_load_workspace)
	pick_row.add_child(btn_load)

	var btn_diff: Button = Button.new()
	btn_diff.text = "Diff vs Main"
	btn_diff.pressed.connect(_on_diff_workspace)
	pick_row.add_child(btn_diff)

	var btn_del: Button = Button.new()
	btn_del.text = "Delete"
	btn_del.pressed.connect(_on_delete_workspace)
	pick_row.add_child(btn_del)
	vbox.add_child(pick_row)

	# Merge row
	var merge_row: HBoxContainer = HBoxContainer.new()
	var strat_lbl: Label = Label.new()
	strat_lbl.text = "On Conflict:"
	merge_row.add_child(strat_lbl)

	_strat_opt = OptionButton.new()
	for s: String in STRATEGIES:
		_strat_opt.add_item(s)
	_strat_opt.select(1) # Default keep_both for zero data loss
	merge_row.add_child(_strat_opt)

	var btn_merge: Button = Button.new()
	btn_merge.text = "Merge into Main"
	btn_merge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_merge.pressed.connect(_on_merge_workspace)
	merge_row.add_child(btn_merge)

	var btn_brief: Button = Button.new()
	btn_brief.text = "Export AI Brief"
	btn_brief.pressed.connect(_on_export_ai_brief)
	merge_row.add_child(btn_brief)
	vbox.add_child(merge_row)

	_report_view = TextEdit.new()
	_report_view.editable = false
	_report_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_report_view.custom_minimum_size = Vector2(0.0, 210.0)
	_report_view.text = "Save separate work layers here, diff against main, or merge cleanly.\nFor code/script branches use ./collab.sh start|save|sync|merge."
	vbox.add_child(_report_view)

	_status_label = Label.new()
	_status_label.text = "Ready."
	vbox.add_child(_status_label)

func refresh_workspaces() -> void:
	if _ws_opt == null:
		return
	_ws_opt.clear()
	for ws_name: String in CollabStore.list_workspaces():
		_ws_opt.add_item(ws_name)

func _selected_ws() -> String:
	if _ws_opt == null or _ws_opt.item_count == 0:
		return ""
	return _ws_opt.get_item_text(_ws_opt.selected)

func _on_save_workspace() -> void:
	var raw_name: String = _name_edit.text.strip_edges()
	if raw_name.is_empty():
		_status_label.text = "Enter a workspace name first."
		return
	CommandBus.execute({
		"action": "save_workspace",
		"name": raw_name,
		"author": _author_edit.text.strip_edges(),
		"note": _note_edit.text.strip_edges(),
	})
	refresh_workspaces()
	_status_label.text = "Saved workspace layer '%s'." % CollabStore.sanitize_name(raw_name)
	_report_view.text = JSON.stringify(Persistence.read_json_safe(CollabStore.REPORT_PATH, {}), "  ")

func _on_load_workspace() -> void:
	var ws_name: String = _selected_ws()
	if ws_name.is_empty():
		_status_label.text = "No workspace selected."
		return
	CommandBus.execute({"action": "load_workspace", "name": ws_name})
	_status_label.text = "Loaded workspace '%s' (main untouched)." % ws_name

func _on_diff_workspace() -> void:
	var ws_name: String = _selected_ws()
	if ws_name.is_empty():
		_status_label.text = "No workspace selected."
		return
	var diff: Dictionary = CollabStore.diff_workspace_vs_main(ws_name)
	_report_view.text = JSON.stringify(diff, "  ")
	var c_count: int = (diff.get("conflicts", []) as Array).size()
	var a_count: int = (diff.get("added", []) as Array).size()
	var m_count: int = (diff.get("modified", []) as Array).size()
	_status_label.text = "Diff '%s': +%d added, ~%d modified, !%d conflicts" % [ws_name, a_count, m_count, c_count]

func _on_merge_workspace() -> void:
	var ws_name: String = _selected_ws()
	if ws_name.is_empty():
		_status_label.text = "No workspace selected."
		return
	var strat: String = STRATEGIES[_strat_opt.selected]
	CommandBus.execute({"action": "merge_workspace", "name": ws_name, "strategy": strat})
	var report: Variant = Persistence.read_json_safe(CollabStore.REPORT_PATH, {})
	_report_view.text = JSON.stringify(report, "  ")
	if report is Dictionary and bool((report as Dictionary).get("merged", false)):
		_status_label.text = "Merged '%s' into main (%s)." % [ws_name, strat]
	else:
		_status_label.text = "Merge paused — inspect conflicts in report above."

func _on_delete_workspace() -> void:
	var ws_name: String = _selected_ws()
	if ws_name.is_empty():
		return
	if CollabStore.delete_workspace(ws_name):
		refresh_workspaces()
		_status_label.text = "Deleted workspace '%s'." % ws_name

func _on_export_ai_brief() -> void:
	var brief: Dictionary = CollabStore.export_ai_brief()
	_report_view.text = JSON.stringify(brief, "  ")
	_status_label.text = "Exported AI brief to bridge/collab_report.json"
