class_name CommandConsole
extends PanelContainer

var _log_view: TextEdit = null
var _input_edit: TextEdit = null
var _status_label: Label = null

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(600.0, 440.0)
	UITheme.style_panel(self, Color(0.95, 0.42, 0.48, 0.9))
	_build_ui()
	CommandBus.command_executed.connect(_on_command_executed)
	_refresh_log()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "F6 — Command Console & LLM Bridge Inspector"
	vbox.add_child(title)

	_log_view = TextEdit.new()
	_log_view.editable = false
	_log_view.custom_minimum_size = Vector2(0.0, 175.0)
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_log_view)

	var lbl: Label = Label.new()
	lbl.text = "Raw JSON Command (Object or Array):"
	vbox.add_child(lbl)

	_input_edit = TextEdit.new()
	_input_edit.custom_minimum_size = Vector2(0.0, 95.0)
	_input_edit.text = "{\"action\": \"set_graphics\", \"preset\": \"ps2\"}"
	vbox.add_child(_input_edit)

	var btn_row: HBoxContainer = HBoxContainer.new()
	var btn_exec: Button = Button.new()
	btn_exec.text = "Execute JSON"
	btn_exec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_exec.pressed.connect(_on_execute_json)
	btn_row.add_child(btn_exec)

	var btn_undo: Button = Button.new()
	btn_undo.text = "Undo (Ctrl+Z)"
	btn_undo.pressed.connect(func() -> void:
		var ok: bool = CommandBus.execute({"action": "undo"})
		_status_label.text = "Undid last command." if ok else "Nothing to undo."
	)
	btn_row.add_child(btn_undo)

	var btn_snap: Button = Button.new()
	btn_snap.text = "Show State JSON"
	btn_snap.pressed.connect(func() -> void:
		_log_view.text = JSON.stringify(StateRegistry.to_bridge_snapshot(), "  ")
		_status_label.text = "Displayed StateRegistry snapshot."
	)
	btn_row.add_child(btn_snap)

	var btn_ws_on: Button = Button.new()
	btn_ws_on.text = "WS:8765 On"
	btn_ws_on.pressed.connect(func() -> void:
		CommandBus.execute({"action": "set_bridge_ws", "enabled": true, "port": 8765})
		_status_label.text = "WebSocket bridge requested on ws://127.0.0.1:8765"
	)
	btn_row.add_child(btn_ws_on)

	var btn_ws_off: Button = Button.new()
	btn_ws_off.text = "WS Off"
	btn_ws_off.pressed.connect(func() -> void:
		CommandBus.execute({"action": "set_bridge_ws", "enabled": false, "port": 8765})
		_status_label.text = "WebSocket bridge stopped."
	)
	btn_row.add_child(btn_ws_off)
	vbox.add_child(btn_row)

	var coop_row: HBoxContainer = HBoxContainer.new()
	var host_edit: LineEdit = LineEdit.new()
	host_edit.text = "127.0.0.1"
	host_edit.placeholder_text = "Host IP"
	host_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coop_row.add_child(host_edit)

	var btn_host: Button = Button.new()
	btn_host.text = "Host :24567"
	btn_host.pressed.connect(func() -> void:
		CommandBus.execute({"action": "host_coop", "port": 24567})
		_status_label.text = "Requested LAN Co-op host on :24567"
	)
	coop_row.add_child(btn_host)

	var btn_join: Button = Button.new()
	btn_join.text = "Join"
	btn_join.pressed.connect(func() -> void:
		CommandBus.execute({"action": "join_coop", "host": host_edit.text.strip_edges(), "port": 24567})
		_status_label.text = "Joining %s:24567..." % host_edit.text.strip_edges()
	)
	coop_row.add_child(btn_join)

	var btn_dc: Button = Button.new()
	btn_dc.text = "Co-op Off"
	btn_dc.pressed.connect(func() -> void:
		CommandBus.execute({"action": "stop_coop"})
		_status_label.text = "LAN Co-op stopped."
	)
	coop_row.add_child(btn_dc)
	vbox.add_child(coop_row)

	_status_label = Label.new()
	_status_label.text = "Ready."
	vbox.add_child(_status_label)

func _on_execute_json() -> void:
	var parser: JSON = JSON.new()
	if parser.parse(_input_edit.text) != OK:
		_status_label.text = "JSON error line %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		return
	var data: Variant = parser.data
	var ok_count: int = 0
	if data is Array:
		for item: Variant in (data as Array):
			if item is Dictionary and CommandBus.execute(item as Dictionary):
				ok_count += 1
	elif data is Dictionary:
		if CommandBus.execute(data as Dictionary):
			ok_count = 1
	_status_label.text = "Executed %d command(s)." % ok_count
	_refresh_log()

func _on_command_executed(_cmd: Dictionary) -> void:
	if visible:
		_refresh_log()

func _refresh_log() -> void:
	if _log_view == null:
		return
	var lines: Array[String] = []
	var hist: Array[Dictionary] = CommandBus.get_history()
	var start: int = maxi(0, hist.size() - 25)
	for i: int in range(start, hist.size()):
		lines.append("[%03d] %s" % [i + 1, JSON.stringify(hist[i])])
	_log_view.text = "\n".join(lines)
