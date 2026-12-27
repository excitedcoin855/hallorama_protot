class_name DialogueOverlay
extends PanelContainer

signal dialogue_opened(dialogue_id: String)
signal dialogue_closed(dialogue_id: String)

var _speaker_lbl: Label = null
var _text_lbl: Label = null
var _choices_box: VBoxContainer = null
var _active_data: Dictionary = {}
var _active_id: String = ""
var _current_node_id: String = ""
var _current_choices: Array = []
var _player_ref: PlayerController = null

func setup(player_ref: PlayerController = null) -> void:
	_player_ref = player_ref
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -360.0
	offset_right = 360.0
	offset_top = -235.0
	offset_bottom = -54.0
	visible = false
	UITheme.style_panel(self, Color(0.96, 0.78, 0.32, 0.95))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	_speaker_lbl = Label.new()
	_speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_speaker_lbl)
	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.pressed.connect(close_dialogue)
	header.add_child(btn_close)
	vbox.add_child(header)

	_text_lbl = Label.new()
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_text_lbl.custom_minimum_size = Vector2(0.0, 52.0)
	vbox.add_child(_text_lbl)

	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_choices_box)

	CommandBus.dialogue_requested.connect(start_dialogue)

func start_dialogue(file_or_id: String) -> bool:
	var data: Dictionary = DialogueStore.load_dialogue(file_or_id)
	if data.is_empty():
		push_warning("DialogueOverlay: dialogue '%s' not found" % file_or_id)
		return false
	_active_data = data
	_active_id = str(data.get("dialogue_id", file_or_id.trim_suffix(".json")))
	var start_id: String = str(data.get("start", "line_1"))
	visible = true
	if _player_ref != null:
		_player_ref.set_frozen(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dialogue_opened.emit(_active_id)
	return show_node(start_id)

func show_node(node_id: String) -> bool:
	var nodes: Variant = _active_data.get("nodes", {})
	if not (nodes is Dictionary) or not (nodes as Dictionary).has(node_id):
		close_dialogue()
		return false
	var node: Dictionary = (nodes as Dictionary)[node_id] as Dictionary
	_current_node_id = node_id
	_speaker_lbl.text = str(node.get("speaker", "Speaker"))
	_text_lbl.text = str(node.get("text", ""))
	_current_choices = node.get("choices", []) if node.get("choices", []) is Array else []

	for child: Node in _choices_box.get_children():
		child.queue_free()

	if _current_choices.is_empty():
		var btn_ok: Button = Button.new()
		btn_ok.text = "[1] Continue"
		btn_ok.pressed.connect(close_dialogue)
		_choices_box.add_child(btn_ok)
	else:
		for i: int in range(_current_choices.size()):
			var ch_v: Variant = _current_choices[i]
			if not (ch_v is Dictionary):
				continue
			var ch: Dictionary = ch_v as Dictionary
			var btn: Button = Button.new()
			btn.text = "[%d] %s" % [i + 1, str(ch.get("text", "..."))]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.pressed.connect(func() -> void: choose(i))
			_choices_box.add_child(btn)
	return true

func choose(index: int) -> void:
	if index < 0 or index >= _current_choices.size():
		close_dialogue()
		return
	var ch_v: Variant = _current_choices[index]
	if not (ch_v is Dictionary):
		close_dialogue()
		return
	var ch: Dictionary = ch_v as Dictionary
	var cmd_raw: Variant = ch.get("command", null)
	if cmd_raw is Dictionary and not (cmd_raw as Dictionary).is_empty():
		CommandBus.execute((cmd_raw as Dictionary).duplicate(true))
	var next_id: String = str(ch.get("next", ""))
	if next_id.is_empty():
		close_dialogue()
	else:
		show_node(next_id)

func close_dialogue() -> void:
	var finished: String = _active_id
	visible = false
	_active_id = ""
	_current_node_id = ""
	_current_choices = []
	if _player_ref != null:
		_player_ref.set_frozen(false)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not finished.is_empty():
		dialogue_closed.emit(finished)

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_ESCAPE:
		close_dialogue()
		get_viewport().set_input_as_handled()
	elif ke.keycode >= KEY_1 and ke.keycode <= KEY_9:
		choose(int(ke.keycode - KEY_1))
		get_viewport().set_input_as_handled()
