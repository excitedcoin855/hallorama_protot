extends Node

const DEFAULT_FEEL: Dictionary = {
	"hitstop_ms": 55.0,
	"knockback": 18.0,
	"ragdoll_blend": 0.0,
	"turn_inertia": 8.0,
	"fluid_drag": 1.4,
}

const DEFAULT_GRAPHICS: Dictionary = {
	"preset": "high",
	"vertex_snap_res": 160.0,
	"color_depth": 32.0,
	"render_scale": 1.0,
	"texture_mode": "auto",
	"view_distance": 180.0,
	"shadows_enabled": true,
	"ao_enabled": true,
	"glow_enabled": true,
	"fog_enabled": false,
	"fps_cap": 0,
}

var region_id: String = "sandbox_01"
var entities: Dictionary = {}
var feel: Dictionary = DEFAULT_FEEL.duplicate(true)
var graphics: Dictionary = DEFAULT_GRAPHICS.duplicate(true)
var triggers: Array[Dictionary] = []
var story_graph: Dictionary = {"nodes": []}
var active_story_node: String = "m_01"
var active_mission_summary: Dictionary = {}
var camera_mode: String = "third_person"
var photo_mode: bool = false
var player_telemetry: Dictionary = {
	"pos": [0.0, 1.0, 6.0],
	"vel": [0.0, 0.0, 0.0],
	"state": "IDLE",
	"in_fluid": false,
	"hp": 100.0,
	"max_hp": 100.0,
}
var selected_entity_id: String = ""
var next_spawn_counter: int = 1
var bridge_dirty: bool = true

func mark_dirty() -> void:
	bridge_dirty = true

func set_mission_summary(summary: Dictionary) -> void:
	active_mission_summary = summary.duplicate(true)
	mark_dirty()

func set_entity(data: Dictionary) -> void:
	var eid: String = str(data.get("id", ""))
	if eid.is_empty():
		return
	var copy: Dictionary = data.duplicate(true)
	if not copy.has("pos"):
		copy["pos"] = [0.0, 0.0, 0.0]
	if not copy.has("rot_y"):
		copy["rot_y"] = 0.0
	if not copy.has("scale"):
		copy["scale"] = [1.0, 1.0, 1.0]
	if not copy.has("category"):
		copy["category"] = "building"
	if not copy.has("model"):
		copy["model"] = "primitive_building_box"
	if copy.get("category") == "character":
		if not copy.has("hostility"):
			copy["hostility"] = "neutral"
		if not copy.has("movement_mode"):
			copy["movement_mode"] = "static"
		if not copy.has("waypoints"):
			copy["waypoints"] = []
	entities[eid] = copy
	mark_dirty()

func get_entity(entity_id: String) -> Dictionary:
	if not entities.has(entity_id):
		return {}
	return (entities[entity_id] as Dictionary).duplicate(true)

func has_entity(entity_id: String) -> bool:
	return entities.has(entity_id)

func remove_entity(entity_id: String) -> bool:
	if not entities.has(entity_id):
		return false
	entities.erase(entity_id)
	if selected_entity_id == entity_id:
		selected_entity_id = ""
	mark_dirty()
	return true

func update_entity_transform(entity_id: String, pos: Vector3, rot_y_deg: float) -> void:
	if not entities.has(entity_id):
		return
	var entry: Dictionary = entities[entity_id] as Dictionary
	entry["pos"] = vec3_to_arr(pos)
	entry["rot_y"] = snappedf(rot_y_deg, 0.1)

func update_player_telemetry(pos: Vector3, vel: Vector3, state_name: String, in_fluid: bool, hp: float = 100.0, max_hp: float = 100.0) -> void:
	player_telemetry = {
		"pos": vec3_to_arr(pos),
		"vel": vec3_to_arr(vel),
		"state": state_name,
		"in_fluid": in_fluid,
		"hp": snappedf(hp, 0.1),
		"max_hp": snappedf(max_hp, 0.1),
	}

func allocate_entity_id(prefix: String) -> String:
	while true:
		var candidate: String = "%s_%02d" % [prefix, next_spawn_counter]
		next_spawn_counter += 1
		if not entities.has(candidate):
			return candidate
	return "%s_%d" % [prefix, Time.get_ticks_msec()]

func get_entity_list() -> Array[Dictionary]:
	var keys: Array = entities.keys()
	keys.sort()
	var list: Array[Dictionary] = []
	for k: Variant in keys:
		list.append((entities[str(k)] as Dictionary).duplicate(true))
	return list

func to_region_dict() -> Dictionary:
	return {
		"region_id": region_id,
		"entities": get_entity_list(),
	}

func to_bridge_snapshot() -> Dictionary:
	var compact_entities: Array[Dictionary] = []
	for e: Dictionary in get_entity_list():
		var item: Dictionary = {
			"id": str(e.get("id", "")),
			"category": str(e.get("category", "")),
			"pos": e.get("pos", [0.0, 0.0, 0.0]),
		}
		if e.has("hostility"):
			item["hostility"] = str(e.get("hostility", "neutral"))
		if e.has("movement_mode"):
			item["movement_mode"] = str(e.get("movement_mode", "static"))
		compact_entities.append(item)
	return {
		"timestamp": int(Time.get_unix_time_from_system()),
		"region_id": region_id,
		"graphics_preset": str(graphics.get("preset", "high")),
		"camera_mode": camera_mode,
		"photo_mode": photo_mode,
		"feel": feel.duplicate(true),
		"player": player_telemetry.duplicate(true),
		"active_story_node": active_story_node,
		"entities": compact_entities,
		"trigger_count": triggers.size(),
		"recent_events": EventBus.get_recent_compact(),
	}

func find_story_node(node_id: String) -> Dictionary:
	var nodes: Array = story_graph.get("nodes", [])
	for n: Variant in nodes:
		if n is Dictionary and str((n as Dictionary).get("id", "")) == node_id:
			return n as Dictionary
	return {}

func upsert_story_node(node_data: Dictionary) -> void:
	var nid: String = str(node_data.get("id", ""))
	if nid.is_empty():
		return
	var nodes: Array = story_graph.get("nodes", [])
	for i: int in range(nodes.size()):
		if nodes[i] is Dictionary and str((nodes[i] as Dictionary).get("id", "")) == nid:
			nodes[i] = node_data.duplicate(true)
			story_graph["nodes"] = nodes
			mark_dirty()
			return
	var copy: Dictionary = node_data.duplicate(true)
	if not copy.has("next"):
		copy["next"] = []
	nodes.append(copy)
	story_graph["nodes"] = nodes
	mark_dirty()

func link_story_nodes(from_id: String, to_id: String) -> bool:
	var from_node: Dictionary = find_story_node(from_id)
	var to_node: Dictionary = find_story_node(to_id)
	if from_node.is_empty() or to_node.is_empty():
		return false
	var next_arr: Array = from_node.get("next", [])
	if not next_arr.has(to_id):
		next_arr.append(to_id)
	from_node["next"] = next_arr
	mark_dirty()
	return true

func get_trigger_index(trigger_id: String) -> int:
	for i: int in range(triggers.size()):
		if str(triggers[i].get("id", "")) == trigger_id:
			return i
	return -1

static func vec3_to_arr(v: Vector3) -> Array[float]:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]

static func arr_to_vec3(arr: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if arr is Array and (arr as Array).size() >= 3:
		var a: Array = arr as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback
