class_name StoryRunner
extends Node

signal story_node_changed(node_id: String, node_data: Dictionary)

var _cinema_runner: CinemaRunner = null
var _waiting_cutscene_id: String = ""
var _advance_depth: int = 0
const MAX_AUTO_ADVANCE: int = 6

func setup(cinema_runner: CinemaRunner) -> void:
	_cinema_runner = cinema_runner
	if _cinema_runner != null:
		_cinema_runner.cutscene_finished.connect(_on_cutscene_finished)
	CommandBus.story_advance_requested.connect(_on_story_advance_requested)
	EventBus.gameplay_event.connect(_on_gameplay_event)

func get_active_node() -> Dictionary:
	var cur_id: String = StateRegistry.active_story_node
	var node: Dictionary = StateRegistry.find_story_node(cur_id)
	if node.is_empty():
		var nodes: Array = StateRegistry.story_graph.get("nodes", [])
		if not nodes.is_empty() and nodes[0] is Dictionary:
			node = nodes[0] as Dictionary
			StateRegistry.active_story_node = str(node.get("id", ""))
	return node

func advance(target_node_id: String = "") -> Dictionary:
	var current: Dictionary = get_active_node()
	if current.is_empty():
		return {}

	var next_id: String = target_node_id
	if next_id.is_empty():
		var outs: Array = current.get("next", [])
		if outs.is_empty():
			return current
		next_id = str(outs[0])

	var next_node: Dictionary = StateRegistry.find_story_node(next_id)
	if next_node.is_empty():
		push_warning("StoryRunner: target node '%s' not found in story_graph.json" % next_id)
		return {}

	StateRegistry.active_story_node = next_id
	StateRegistry.mark_dirty()
	story_node_changed.emit(next_id, next_node.duplicate(true))
	EventBus.emit_event("on_mission_state", "story_runner", next_id, {"type": str(next_node.get("type", "mission"))})

	if str(next_node.get("type", "")) == "cutscene":
		var fname: String = str(next_node.get("file", ""))
		if not fname.is_empty():
			_waiting_cutscene_id = fname.trim_suffix(".json")
			CommandBus.execute({"action": "play_cutscene", "cutscene_id": fname})
	else:
		_waiting_cutscene_id = ""
	return next_node

func _on_story_advance_requested(target_node_id: String) -> void:
	_advance_depth = 0
	advance(target_node_id)

func _on_cutscene_finished(cutscene_id: String) -> void:
	if _waiting_cutscene_id.is_empty() or _waiting_cutscene_id != cutscene_id:
		return
	if _advance_depth >= MAX_AUTO_ADVANCE:
		push_warning("StoryRunner: stopped auto-advance cycle guard at depth %d" % _advance_depth)
		_waiting_cutscene_id = ""
		return
	_waiting_cutscene_id = ""
	_advance_depth += 1
	advance("")

func _on_gameplay_event(event_name: String, _source_id: String, _target_id: String, payload: Dictionary) -> void:
	if event_name == "on_mission_state" and bool(payload.get("advance", false)):
		advance(str(payload.get("next_id", "")))
