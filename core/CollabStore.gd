class_name CollabStore
extends RefCounted

const WORKSPACES_DIR: String = "res://state/workspaces"
const REPORT_PATH: String = "res://bridge/collab_report.json"

static func sanitize_name(raw: String) -> String:
	var lower: String = raw.strip_edges().to_lower().replace(" ", "-")
	var out: String = ""
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
	return out

static func workspace_path(name: String) -> String:
	var clean: String = sanitize_name(name)
	return "%s/%s.json" % [WORKSPACES_DIR, clean]

static func list_workspaces() -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = ProjectSettings.globalize_path(WORKSPACES_DIR)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".json"):
			out.append(fname.trim_suffix(".json"))
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out

static func load_workspace(name: String) -> Dictionary:
	var data: Variant = Persistence.read_json_safe(workspace_path(name), {})
	if data is Dictionary:
		return data as Dictionary
	return {}

static func delete_workspace(name: String) -> bool:
	var abs_path: String = ProjectSettings.globalize_path(workspace_path(name))
	if not FileAccess.file_exists(abs_path):
		return false
	return DirAccess.remove_absolute(abs_path) == OK

static func build_current_snapshot(ws_name: String, author: String = "local", note: String = "") -> Dictionary:
	var base_region: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	return {
		"schema": "hallorama_workspace_v1",
		"workspace": sanitize_name(ws_name),
		"author": author.strip_edges() if not author.strip_edges().is_empty() else "local",
		"note": note.strip_edges(),
		"updated_at": int(Time.get_unix_time_from_system()),
		"region_id": StateRegistry.region_id,
		"base_entities": _index_by_id(base_region.get("entities", [])),
		"entities": StateRegistry.get_entity_list(),
		"feel": StateRegistry.feel.duplicate(true),
		"graphics": StateRegistry.graphics.duplicate(true),
		"triggers": StateRegistry.triggers.duplicate(true),
		"story_graph": StateRegistry.story_graph.duplicate(true),
	}

static func save_workspace(ws_name: String, author: String = "local", note: String = "") -> Dictionary:
	var clean: String = sanitize_name(ws_name)
	if clean.is_empty():
		return {"ok": false, "error": "empty_workspace_name"}
	var snap: Dictionary = build_current_snapshot(clean, author, note)
	var ok: bool = Persistence.write_json_atomic(workspace_path(clean), snap)
	var report: Dictionary = {
		"ok": ok,
		"action": "save_workspace",
		"workspace": clean,
		"author": snap["author"],
		"entity_count": (snap["entities"] as Array).size(),
		"path": workspace_path(clean),
	}
	Persistence.write_json_atomic(REPORT_PATH, report)
	return report

static func diff_workspace_vs_main(ws_name: String) -> Dictionary:
	var ws: Dictionary = load_workspace(ws_name)
	if ws.is_empty():
		return {"ok": false, "error": "workspace_not_found", "workspace": ws_name}

	var main_region: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	var main_ents: Dictionary = _index_by_id(main_region.get("entities", []))
	var ws_ents: Dictionary = _index_by_id(ws.get("entities", []))
	var base_ents: Dictionary = ws.get("base_entities", {}) if ws.get("base_entities", {}) is Dictionary else {}

	var added: Array[String] = []
	var modified: Array[String] = []
	var deleted_in_ws: Array[String] = []
	var conflicts: Array[String] = []

	for id_v: Variant in ws_ents.keys():
		var eid: String = str(id_v)
		var ws_json: String = JSON.stringify(ws_ents[eid], "", true)
		if not main_ents.has(eid):
			if base_ents.has(eid):
				# Main deleted it while workspace existed
				var base_json: String = JSON.stringify(base_ents[eid], "", true)
				if ws_json != base_json:
					conflicts.append(eid)
			else:
				added.append(eid)
		else:
			var main_json: String = JSON.stringify(main_ents[eid], "", true)
			if ws_json != main_json:
				if base_ents.has(eid):
					var base_json2: String = JSON.stringify(base_ents[eid], "", true)
					if main_json != base_json2 and ws_json != base_json2:
						conflicts.append(eid)
					elif main_json == base_json2:
						modified.append(eid)
				else:
					conflicts.append(eid)

	for mid_v: Variant in main_ents.keys():
		var mid: String = str(mid_v)
		if base_ents.has(mid) and not ws_ents.has(mid):
			deleted_in_ws.append(mid)

	added.sort()
	modified.sort()
	deleted_in_ws.sort()
	conflicts.sort()

	var main_feel: Dictionary = Persistence.load_feel()
	var feel_changed: bool = JSON.stringify(ws.get("feel", {}), "", true) != JSON.stringify(main_feel, "", true)
	var main_triggers: Array[Dictionary] = Persistence.load_triggers()
	var triggers_changed: bool = JSON.stringify(ws.get("triggers", []), "", true) != JSON.stringify(main_triggers, "", true)
	var main_story: Dictionary = Persistence.load_story_graph()
	var story_changed: bool = JSON.stringify(ws.get("story_graph", {}), "", true) != JSON.stringify(main_story, "", true)

	return {
		"ok": true,
		"workspace": sanitize_name(ws_name),
		"author": str(ws.get("author", "unknown")),
		"note": str(ws.get("note", "")),
		"added": added,
		"modified": modified,
		"deleted_in_ws": deleted_in_ws,
		"conflicts": conflicts,
		"feel_changed": feel_changed,
		"triggers_changed": triggers_changed,
		"story_changed": story_changed,
	}

static func merge_workspace_into_main(ws_name: String, strategy: String = "abort_on_conflict") -> Dictionary:
	var diff: Dictionary = diff_workspace_vs_main(ws_name)
	if not bool(diff.get("ok", false)):
		return diff

	var conflicts: Array = diff.get("conflicts", [])
	if not conflicts.is_empty() and strategy == "abort_on_conflict":
		var abort_report: Dictionary = diff.duplicate(true)
		abort_report["merged"] = false
		abort_report["strategy"] = strategy
		abort_report["reason"] = "conflicts_detected"
		Persistence.write_json_atomic(REPORT_PATH, abort_report)
		return abort_report

	var ws: Dictionary = load_workspace(ws_name)
	var clean_ws: String = sanitize_name(ws_name)
	var main_region: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	var main_ents: Dictionary = _index_by_id(main_region.get("entities", []))
	var ws_ents: Dictionary = _index_by_id(ws.get("entities", []))

	# Safety backup before mutating main state
	Persistence.write_json_atomic(
		"%s/pre_merge_%s_%d.json" % [Persistence.SNAPSHOTS_DIR, clean_ws, int(Time.get_unix_time_from_system())],
		main_region
	)

	var renamed_conflicts: Array[String] = []
	for eid_v: Variant in diff.get("added", []):
		var eid: String = str(eid_v)
		main_ents[eid] = (ws_ents[eid] as Dictionary).duplicate(true)

	for mid_v: Variant in diff.get("modified", []):
		var mid: String = str(mid_v)
		main_ents[mid] = (ws_ents[mid] as Dictionary).duplicate(true)

	for did_v: Variant in diff.get("deleted_in_ws", []):
		var did: String = str(did_v)
		main_ents.erase(did)

	for cid_v: Variant in conflicts:
		var cid: String = str(cid_v)
		if strategy == "theirs" and ws_ents.has(cid):
			main_ents[cid] = (ws_ents[cid] as Dictionary).duplicate(true)
		elif strategy == "keep_both" and ws_ents.has(cid):
			var new_id: String = "%s__%s" % [cid, clean_ws]
			var copy: Dictionary = (ws_ents[cid] as Dictionary).duplicate(true)
			copy["id"] = new_id
			main_ents[new_id] = copy
			renamed_conflicts.append(new_id)
		# strategy == "ours" keeps main unchanged

	var sorted_keys: Array = main_ents.keys()
	sorted_keys.sort()
	var merged_list: Array[Dictionary] = []
	for k: Variant in sorted_keys:
		merged_list.append(main_ents[str(k)] as Dictionary)

	var merged_region: Dictionary = {
		"region_id": str(main_region.get("region_id", StateRegistry.region_id)),
		"entities": merged_list,
	}
	Persistence.write_json_atomic(Persistence.REGION_PATH, merged_region)

	# Merge triggers by ID (non-destructive union)
	var main_trigs: Dictionary = _index_by_id(Persistence.load_triggers())
	for tr_v: Variant in (ws.get("triggers", []) as Array):
		if tr_v is Dictionary:
			var tr: Dictionary = tr_v as Dictionary
			var tid: String = str(tr.get("id", ""))
			if not tid.is_empty():
				main_trigs[tid] = tr.duplicate(true)
	var trig_out: Array[Dictionary] = []
	for tk: Variant in main_trigs.keys():
		trig_out.append(main_trigs[str(tk)] as Dictionary)
	Persistence.write_json_atomic(Persistence.TRIGGERS_PATH, {"triggers": trig_out})

	# Merge story graph nodes by ID (union of nodes)
	var main_story: Dictionary = Persistence.load_story_graph()
	var story_map: Dictionary = _index_by_id(main_story.get("nodes", []))
	var ws_story: Variant = ws.get("story_graph", {})
	if ws_story is Dictionary:
		for n_v: Variant in ((ws_story as Dictionary).get("nodes", []) as Array):
			if n_v is Dictionary:
				var n: Dictionary = n_v as Dictionary
				var nid: String = str(n.get("id", ""))
				if not nid.is_empty():
					story_map[nid] = n.duplicate(true)
	var story_keys: Array = story_map.keys()
	story_keys.sort()
	var merged_nodes: Array[Dictionary] = []
	for sk: Variant in story_keys:
		merged_nodes.append(story_map[str(sk)] as Dictionary)
	Persistence.write_json_atomic(Persistence.STORY_GRAPH_PATH, {"nodes": merged_nodes})

	var report: Dictionary = diff.duplicate(true)
	report["merged"] = true
	report["strategy"] = strategy
	report["renamed_conflicts"] = renamed_conflicts
	report["total_main_entities"] = merged_list.size()
	Persistence.write_json_atomic(REPORT_PATH, report)
	return report

static func export_ai_brief() -> Dictionary:
	var ws_list: Array[String] = list_workspaces()
	var ws_diffs: Array[Dictionary] = []
	for ws_name: String in ws_list:
		ws_diffs.append(diff_workspace_vs_main(ws_name))
	var brief: Dictionary = {
		"timestamp": int(Time.get_unix_time_from_system()),
		"active_region": StateRegistry.region_id,
		"active_story_node": StateRegistry.active_story_node,
		"workspaces": ws_diffs,
		"ai_instructions": "Use ./collab.sh start <name> for code branches, merge cleanly into main via ./collab.sh merge <name>, or resolve JSON conflicts using strategy theirs|ours|keep_both in F7.",
	}
	Persistence.write_json_atomic(REPORT_PATH, brief)
	return brief

static func _index_by_id(arr: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (arr is Array):
		return out
	for item: Variant in (arr as Array):
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			var id_str: String = str(d.get("id", ""))
			if not id_str.is_empty():
				out[id_str] = d.duplicate(true)
	return out
