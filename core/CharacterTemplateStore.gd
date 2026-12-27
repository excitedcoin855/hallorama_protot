class_name CharacterTemplateStore
extends RefCounted

const TEMPLATES_PATH: String = "res://state/character_templates.json"

const DEFAULT_TEMPLATES: Array[Dictionary] = [
	{
		"id": "tpl_street_guard",
		"name": "Street Guard",
		"role": "guard",
		"model": "primitive_npc_capsule",
		"texture": "npc",
		"hostility": "neutral",
		"movement_mode": "patrol",
		"hp": 100.0,
		"max_hp": 100.0,
		"move_speed": 3.8,
		"damage": 10.0,
		"scale": 1.0,
		"tint": [0.88, 0.82, 0.68],
		"dialogue": "dlg_guard_intro.json",
		"notes": "Baseline patrolling guard linked to starter intro dialogue.",
	},
	{
		"id": "tpl_royal_knight",
		"name": "Royal Knight",
		"role": "enemy",
		"model": "primitive_npc_capsule",
		"texture": "npc",
		"hostility": "hostile",
		"movement_mode": "guard_look",
		"hp": 180.0,
		"max_hp": 180.0,
		"move_speed": 3.2,
		"damage": 18.0,
		"scale": 1.15,
		"tint": [0.58, 0.72, 0.92],
		"dialogue": "",
		"notes": "Heavy armored defender for castle_keep encounters.",
	},
	{
		"id": "tpl_cyber_drone",
		"name": "Cyber Drone",
		"role": "scout",
		"model": "primitive_npc_capsule",
		"texture": "npc",
		"hostility": "hostile",
		"movement_mode": "patrol",
		"hp": 60.0,
		"max_hp": 60.0,
		"move_speed": 5.5,
		"damage": 8.0,
		"scale": 0.78,
		"tint": [0.28, 0.94, 0.98],
		"dialogue": "",
		"notes": "Fast agile scout unit for cyber_alley scenarios.",
	},
	{
		"id": "tpl_friendly_guide",
		"name": "Friendly Guide",
		"role": "ally",
		"model": "primitive_npc_capsule",
		"texture": "npc",
		"hostility": "friendly",
		"movement_mode": "follow",
		"hp": 120.0,
		"max_hp": 120.0,
		"move_speed": 4.2,
		"damage": 0.0,
		"scale": 1.0,
		"tint": [0.36, 0.92, 0.56],
		"dialogue": "dlg_guard_intro.json",
		"notes": "Helpful companion that follows the player.",
	},
	{
		"id": "tpl_arena_boss",
		"name": "Arena Boss",
		"role": "boss",
		"model": "primitive_npc_capsule",
		"texture": "npc",
		"hostility": "hostile",
		"movement_mode": "guard_look",
		"hp": 400.0,
		"max_hp": 400.0,
		"move_speed": 3.5,
		"damage": 25.0,
		"scale": 1.55,
		"tint": [0.96, 0.34, 0.32],
		"dialogue": "",
		"notes": "Large high-HP boss template for climactic fights.",
	},
]

static func slugify(raw: String) -> String:
	var s: String = raw.strip_edges().to_lower()
	var out: String = ""
	var prev_us: bool = false
	for i: int in range(s.length()):
		var ch: String = s[i]
		var code: int = ch.unicode_at(0)
		var is_alnum: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		if is_alnum:
			out += ch
			prev_us = false
		elif not prev_us and not out.is_empty():
			out += "_"
			prev_us = true
	return out.trim_suffix("_")

static func load_all() -> Array[Dictionary]:
	var raw: Variant = Persistence.read_json_safe(TEMPLATES_PATH, {})
	var out: Array[Dictionary] = []
	if raw is Dictionary and (raw as Dictionary).has("templates") and (raw as Dictionary)["templates"] is Array:
		for item: Variant in ((raw as Dictionary)["templates"] as Array):
			if item is Dictionary:
				out.append(_normalize((item as Dictionary).duplicate(true)))
	if out.is_empty():
		for d: Dictionary in DEFAULT_TEMPLATES:
			out.append(d.duplicate(true))
		save_all(out)
	return out

static func save_all(templates: Array[Dictionary]) -> bool:
	return Persistence.write_json_atomic(TEMPLATES_PATH, {"templates": templates})

static func get_template(template_id: String) -> Dictionary:
	for tpl: Dictionary in load_all():
		if str(tpl.get("id", "")) == template_id:
			return tpl.duplicate(true)
	return {}

static func upsert_template(data: Dictionary) -> Dictionary:
	var tpl: Dictionary = _normalize(data.duplicate(true))
	var list: Array[Dictionary] = load_all()
	var found: bool = false
	for i: int in range(list.size()):
		if str(list[i].get("id", "")) == str(tpl["id"]):
			list[i] = tpl
			found = true
			break
	if not found:
		list.append(tpl)
	var ok: bool = save_all(list)
	return {"ok": ok, "template": tpl}

static func duplicate_template(template_id: String, new_name: String = "") -> Dictionary:
	var src: Dictionary = get_template(template_id)
	if src.is_empty():
		return {"ok": false, "error": "Template not found"}
	var label: String = new_name.strip_edges()
	if label.is_empty():
		label = "%s Copy" % str(src.get("name", template_id))
	var base_id: String = "tpl_" + slugify(label)
	var nid: String = base_id
	var list: Array[Dictionary] = load_all()
	var idx: int = 2
	while _has_id(list, nid):
		nid = "%s_%d" % [base_id, idx]
		idx += 1
	src["id"] = nid
	src["name"] = label
	list.append(src)
	var ok: bool = save_all(list)
	return {"ok": ok, "template": src}

static func delete_template(template_id: String) -> bool:
	var list: Array[Dictionary] = load_all()
	var kept: Array[Dictionary] = []
	var removed: bool = false
	for tpl: Dictionary in list:
		if str(tpl.get("id", "")) == template_id:
			removed = true
		else:
			kept.append(tpl)
	if not removed:
		return false
	return save_all(kept)

static func build_spawn_command(template_id: String, pos: Vector3, custom_id: String = "") -> Dictionary:
	var tpl: Dictionary = get_template(template_id)
	if tpl.is_empty():
		return {}
	var s_val: float = clampf(float(tpl.get("scale", 1.0)), 0.25, 6.0)
	var cmd: Dictionary = {
		"action": "spawn_entity",
		"category": "character",
		"template_id": template_id,
		"model": str(tpl.get("model", "primitive_npc_capsule")),
		"texture": str(tpl.get("texture", "npc")),
		"pos": StateRegistry.vec3_to_arr(pos),
		"rot_y": 0.0,
		"hostility": str(tpl.get("hostility", "neutral")),
		"movement_mode": str(tpl.get("movement_mode", "static")),
		"hp": float(tpl.get("hp", 100.0)),
		"max_hp": float(tpl.get("max_hp", 100.0)),
		"move_speed": float(tpl.get("move_speed", 3.8)),
		"damage": float(tpl.get("damage", 10.0)),
		"scale": [s_val, s_val, s_val],
		"tint": tpl.get("tint", [0.88, 0.85, 0.80]),
		"dialogue": str(tpl.get("dialogue", "")),
		"waypoints": [],
	}
	if not custom_id.strip_edges().is_empty():
		cmd["id"] = custom_id.strip_edges()
	return cmd

static func _normalize(raw: Dictionary) -> Dictionary:
	var nm: String = str(raw.get("name", "Custom Character")).strip_edges()
	if nm.is_empty():
		nm = "Custom Character"
	var tid: String = str(raw.get("id", "")).strip_edges()
	if tid.is_empty():
		tid = "tpl_" + slugify(nm)
	var max_hp: float = maxf(float(raw.get("max_hp", raw.get("hp", 100.0))), 1.0)
	var hp: float = clampf(float(raw.get("hp", max_hp)), 1.0, max_hp)
	var tint_raw: Variant = raw.get("tint", [0.88, 0.85, 0.80])
	var tint: Array = [0.88, 0.85, 0.80]
	if tint_raw is Array and (tint_raw as Array).size() >= 3:
		var tr: Array = tint_raw as Array
		tint = [clampf(float(tr[0]), 0.0, 1.0), clampf(float(tr[1]), 0.0, 1.0), clampf(float(tr[2]), 0.0, 1.0)]
	return {
		"id": tid,
		"name": nm,
		"role": str(raw.get("role", "npc")),
		"model": str(raw.get("model", "primitive_npc_capsule")),
		"texture": str(raw.get("texture", "npc")),
		"hostility": str(raw.get("hostility", "neutral")),
		"movement_mode": str(raw.get("movement_mode", "static")),
		"hp": hp,
		"max_hp": max_hp,
		"move_speed": clampf(float(raw.get("move_speed", 3.8)), 0.5, 20.0),
		"damage": clampf(float(raw.get("damage", 10.0)), 0.0, 200.0),
		"scale": clampf(float(raw.get("scale", 1.0)), 0.25, 6.0),
		"tint": tint,
		"dialogue": str(raw.get("dialogue", "")),
		"notes": str(raw.get("notes", "")),
	}

static func _has_id(list: Array[Dictionary], tid: String) -> bool:
	for tpl: Dictionary in list:
		if str(tpl.get("id", "")) == tid:
			return true
	return false
