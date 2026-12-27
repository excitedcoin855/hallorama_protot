class_name LLMBridge
extends Node

const COMMAND_IN_PATH: String = "res://bridge/command_in.json"
const STATE_OUT_PATH: String = "res://bridge/state_out.json"
const POLL_INTERVAL: float = 0.2
const FLUSH_INTERVAL: float = 0.5

var _poll_timer: float = 0.0
var _flush_timer: float = 0.0
var _last_mtime: int = -1
var _last_dispatched_count: int = 0

func _ready() -> void:
	CommandBus.command_executed.connect(_on_state_event)
	EventBus.gameplay_event.connect(_on_gameplay_event)
	write_state_out()

func _process(delta: float) -> void:
	_poll_timer += delta
	_flush_timer += delta
	if _poll_timer >= POLL_INTERVAL:
		_poll_timer = 0.0
		poll_command_in(false)
	if _flush_timer >= FLUSH_INTERVAL:
		_flush_timer = 0.0
		if StateRegistry.bridge_dirty:
			write_state_out()

func poll_command_in(force: bool = false) -> int:
	var abs_path: String = ProjectSettings.globalize_path(COMMAND_IN_PATH)
	if not FileAccess.file_exists(abs_path):
		return 0
	var mtime: int = FileAccess.get_modified_time(abs_path)
	if not force and mtime == _last_mtime:
		return 0
	var file: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return 0
	var raw: String = file.get_as_text()
	file.close()
	if raw.strip_edges().is_empty():
		return 0

	var parser: JSON = JSON.new()
	if parser.parse(raw) != OK:
		# Likely mid-write; retry next poll without updating _last_mtime
		return 0

	_last_mtime = mtime
	var dispatched: int = 0
	var data: Variant = parser.data
	if data is Array:
		for item: Variant in (data as Array):
			if item is Dictionary:
				if CommandBus.execute(item as Dictionary):
					dispatched += 1
	elif data is Dictionary:
		if CommandBus.execute(data as Dictionary):
			dispatched += 1

	_last_dispatched_count = dispatched
	if dispatched > 0:
		write_state_out()
	return dispatched

func write_state_out() -> bool:
	StateRegistry.bridge_dirty = false
	var snapshot: Dictionary = StateRegistry.to_bridge_snapshot()
	snapshot["last_bridge_dispatched"] = _last_dispatched_count
	return Persistence.write_json_atomic(STATE_OUT_PATH, snapshot)

func _on_state_event(_cmd: Dictionary) -> void:
	StateRegistry.mark_dirty()

func _on_gameplay_event(_event_name: String, _source_id: String, _target_id: String, _payload: Dictionary) -> void:
	StateRegistry.mark_dirty()
