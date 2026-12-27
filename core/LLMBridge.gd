class_name LLMBridge
extends Node

const COMMAND_IN_PATH: String = "res://bridge/command_in.json"
const STATE_OUT_PATH: String = "res://bridge/state_out.json"
const POLL_INTERVAL: float = 0.2
const FLUSH_INTERVAL: float = 0.5
const DEFAULT_WS_PORT: int = 8765

var ws_enabled: bool = false
var ws_port: int = DEFAULT_WS_PORT

var _poll_timer: float = 0.0
var _flush_timer: float = 0.0
var _last_mtime: int = -1
var _last_dispatched_count: int = 0
var _tcp_server: TCPServer = null
var _ws_peers: Array[WebSocketPeer] = []

func _ready() -> void:
	CommandBus.command_executed.connect(_on_state_event)
	CommandBus.bridge_ws_toggled.connect(_on_ws_toggled)
	EventBus.gameplay_event.connect(_on_gameplay_event)
	write_state_out()

func _exit_tree() -> void:
	stop_ws_server()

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
	if ws_enabled:
		_poll_ws_server()

func start_ws_server(port: int = DEFAULT_WS_PORT) -> bool:
	stop_ws_server()
	ws_port = port
	_tcp_server = TCPServer.new()
	var err: int = _tcp_server.listen(ws_port, "127.0.0.1")
	if err != OK:
		push_warning("LLMBridge: WebSocket listen failed on 127.0.0.1:%d (err=%d)" % [ws_port, err])
		_tcp_server = null
		ws_enabled = false
		return false
	ws_enabled = true
	return true

func stop_ws_server() -> void:
	for peer: WebSocketPeer in _ws_peers:
		peer.close()
	_ws_peers.clear()
	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null
	ws_enabled = false

func _on_ws_toggled(enabled: bool, port: int) -> void:
	if enabled:
		start_ws_server(port)
	else:
		stop_ws_server()

func _poll_ws_server() -> void:
	if _tcp_server == null:
		return
	while _tcp_server.is_connection_available():
		var stream: StreamPeerTCP = _tcp_server.take_connection()
		if stream != null:
			var ws: WebSocketPeer = WebSocketPeer.new()
			if ws.accept_stream(stream) == OK:
				_ws_peers.append(ws)

	for i: int in range(_ws_peers.size() - 1, -1, -1):
		var peer: WebSocketPeer = _ws_peers[i]
		peer.poll()
		var st: int = peer.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while peer.get_available_packet_count() > 0:
				var raw: String = peer.get_packet().get_string_from_utf8()
				var count: int = _dispatch_json_text(raw)
				var reply: Dictionary = StateRegistry.to_bridge_snapshot()
				reply["dispatched"] = count
				peer.send_text(JSON.stringify(reply))
		elif st == WebSocketPeer.STATE_CLOSED:
			_ws_peers.remove_at(i)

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

	var dispatched: int = _dispatch_json_text(raw)
	if dispatched >= 0:
		_last_mtime = mtime
		_last_dispatched_count = dispatched
		if dispatched > 0:
			write_state_out()
		return dispatched
	return 0

func _dispatch_json_text(raw: String) -> int:
	var parser: JSON = JSON.new()
	if parser.parse(raw) != OK:
		return -1
	var dispatched: int = 0
	var data: Variant = parser.data
	if data is Array:
		for item: Variant in (data as Array):
			if item is Dictionary and CommandBus.execute(item as Dictionary):
				dispatched += 1
	elif data is Dictionary:
		if CommandBus.execute(data as Dictionary):
			dispatched += 1
	return dispatched

func write_state_out() -> bool:
	StateRegistry.bridge_dirty = false
	var snapshot: Dictionary = StateRegistry.to_bridge_snapshot()
	snapshot["last_bridge_dispatched"] = _last_dispatched_count
	snapshot["ws_enabled"] = ws_enabled
	snapshot["ws_port"] = ws_port
	return Persistence.write_json_atomic(STATE_OUT_PATH, snapshot)

func _on_state_event(_cmd: Dictionary) -> void:
	StateRegistry.mark_dirty()

func _on_gameplay_event(_event_name: String, _source_id: String, _target_id: String, _payload: Dictionary) -> void:
	StateRegistry.mark_dirty()
