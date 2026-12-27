class_name NetSync
extends Node

signal status_changed(status_text: String)

const DEFAULT_PORT: int = 24567
const REPLICATED_ACTIONS: Array[String] = [
	"spawn_entity",
	"delete_entity",
	"set_hostility",
	"set_movement_mode",
	"set_waypoints",
	"set_feel",
	"set_graphics",
	"teleport_entity",
	"load_region",
	"trigger_groundbreak",
	"advance_story",
	"play_cutscene",
]

var active_mode: String = "offline" # "offline" | "host" | "client"
var _peer: ENetMultiplayerPeer = null
var _suppress_broadcast: bool = false

func _ready() -> void:
	CommandBus.command_executed.connect(_on_command_executed)
	CommandBus.coop_host_requested.connect(host_session)
	CommandBus.coop_join_requested.connect(join_session)
	CommandBus.coop_stop_requested.connect(stop_session)

func _exit_tree() -> void:
	stop_session()

func host_session(port: int = DEFAULT_PORT) -> bool:
	stop_session()
	var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: int = enet.create_server(port, 8)
	if err != OK:
		push_warning("NetSync: failed to host on port %d (err=%d)" % [port, err])
		status_changed.emit("Host failed (err=%d)" % err)
		return false
	_peer = enet
	multiplayer.multiplayer_peer = _peer
	active_mode = "host"
	status_changed.emit("Hosting LAN Co-op on :%d" % port)
	return true

func join_session(host: String = "127.0.0.1", port: int = DEFAULT_PORT) -> bool:
	stop_session()
	var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: int = enet.create_client(host, port)
	if err != OK:
		push_warning("NetSync: failed to join %s:%d (err=%d)" % [host, port, err])
		status_changed.emit("Join failed (err=%d)" % err)
		return false
	_peer = enet
	multiplayer.multiplayer_peer = _peer
	active_mode = "client"
	status_changed.emit("Joining %s:%d..." % [host, port])
	return true

func stop_session() -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	if multiplayer != null:
		multiplayer.multiplayer_peer = null
	active_mode = "offline"
	status_changed.emit("Offline")

func _on_command_executed(cmd: Dictionary) -> void:
	if active_mode == "offline" or _suppress_broadcast:
		return
	if bool(cmd.get("_from_net", false)):
		return
	var action: String = str(cmd.get("action", ""))
	if not REPLICATED_ACTIONS.has(action):
		return
	var payload: String = JSON.stringify(cmd)
	rpc("receive_command", payload)

@rpc("any_peer", "call_remote", "reliable")
func receive_command(json_payload: String) -> void:
	var parser: JSON = JSON.new()
	if parser.parse(json_payload) != OK or not (parser.data is Dictionary):
		return
	var cmd: Dictionary = (parser.data as Dictionary).duplicate(true)
	cmd["_from_net"] = true
	_suppress_broadcast = true
	CommandBus.execute(cmd)
	_suppress_broadcast = false
