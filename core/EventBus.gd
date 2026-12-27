extends Node

signal gameplay_event(event_name: String, source_id: String, target_id: String, payload: Dictionary)

const VALID_EVENTS: Array[String] = [
	"on_enter",
	"on_hit",
	"on_kill",
	"on_anim_frame",
	"on_mission_state",
]

const MAX_RECENT_EVENTS: int = 16

var recent_events: Array[Dictionary] = []

func emit_event(event_name: String, source_id: String, target_id: String, payload: Dictionary = {}) -> void:
	if not VALID_EVENTS.has(event_name):
		push_warning("EventBus: unknown event_name '%s'" % event_name)
		return
	var entry: Dictionary = {
		"event": event_name,
		"source": source_id,
		"target": target_id,
		"payload": payload.duplicate(true),
		"time": int(Time.get_unix_time_from_system()),
	}
	recent_events.append(entry)
	while recent_events.size() > MAX_RECENT_EVENTS:
		recent_events.pop_front()
	gameplay_event.emit(event_name, source_id, target_id, payload)

func get_recent_compact() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in recent_events:
		out.append({
			"event": str(item.get("event", "")),
			"source": str(item.get("source", "")),
			"target": str(item.get("target", "")),
		})
	return out

func clear_events() -> void:
	recent_events.clear()
