class_name StoryCinemaMenu
extends PanelContainer

var _graph_edit: GraphEdit = null
var _validation_label: Label = null
var _cutscene_opt: OptionButton = null
var _clip_opt: OptionButton = null
var _actor_opt: OptionButton = null
var _dialogue_opt: OptionButton = null
var _scrubber: HSlider = null
var _time_label: Label = null
var _ghost_chk: CheckBox = null
var _cinema_runner: CinemaRunner = null
var _camera_rig: CameraRig = null
var _updating_scrubber: bool = false
var _tabs: TabContainer = null
var _mission_section: MissionBuilderSection = null
var _cutscene_section: CutsceneBuilderSection = null

func setup(cinema_runner: CinemaRunner, camera_rig: CameraRig) -> void:
	_cinema_runner = cinema_runner
	_camera_rig = camera_rig
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(920.0, 520.0)
	UITheme.style_panel(self, Color(0.72, 0.45, 0.98, 0.9))
	_build_ui()
	_rebuild_graph()
	_refresh_cinema_dropdowns()
	if _cinema_runner != null:
		_cinema_runner.playback_updated.connect(_on_playback_updated)
	CommandBus.story_node_added.connect(func(_n: Dictionary) -> void: _rebuild_graph())
	CommandBus.story_nodes_linked.connect(func(_a: String, _b: String) -> void: _rebuild_graph())

func _build_ui() -> void:
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 6)
	add_child(root_vbox)

	var title: Label = Label.new()
	title.text = "F3 — Story Graph, Missions & Live Cutscenes"
	root_vbox.add_child(title)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_tabs)

	var split: HSplitContainer = HSplitContainer.new()
	split.name = "Story Graph"
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.add_child(split)

	_mission_section = MissionBuilderSection.new()
	_mission_section.name = "Missions"
	_tabs.add_child(_mission_section)
	_mission_section.setup()
	_mission_section.open_cutscene_requested.connect(func(cs_file: String) -> void:
		if _cutscene_section != null:
			_cutscene_section.select_cutscene(cs_file)
		if _tabs != null:
			_tabs.current_tab = 2
	)

	_cutscene_section = CutsceneBuilderSection.new()
	_cutscene_section.name = "Cutscenes"
	_tabs.add_child(_cutscene_section)
	_cutscene_section.setup(_cinema_runner, _camera_rig)
	_cutscene_section.cutscenes_changed.connect(func() -> void:
		_refresh_cinema_dropdowns()
		if _mission_section != null:
			_mission_section.refresh_all()
	)

	# Left pane: Story Graph
	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(540.0, 420.0)
	var g_bar: HBoxContainer = HBoxContainer.new()
	var add_m: Button = Button.new()
	add_m.text = "+ Mission"
	add_m.pressed.connect(func() -> void: _add_node("mission"))
	g_bar.add_child(add_m)
	var add_c: Button = Button.new()
	add_c.text = "+ Cutscene"
	add_c.pressed.connect(func() -> void: _add_node("cutscene"))
	g_bar.add_child(add_c)
	var btn_check: Button = Button.new()
	btn_check.text = "Check Graph"
	btn_check.pressed.connect(_on_check_graph)
	g_bar.add_child(btn_check)
	var btn_save_g: Button = Button.new()
	btn_save_g.text = "Save Graph"
	btn_save_g.pressed.connect(func() -> void:
		Persistence.save_story_graph()
		_validation_label.text = "Saved state/story_graph.json"
	)
	g_bar.add_child(btn_save_g)
	var btn_adv: Button = Button.new()
	btn_adv.text = "Advance Story"
	btn_adv.pressed.connect(func() -> void:
		CommandBus.execute({"action": "advance_story"})
		_validation_label.text = "Active node: %s" % StateRegistry.active_story_node
	)
	g_bar.add_child(btn_adv)
	left.add_child(g_bar)

	_graph_edit = GraphEdit.new()
	_graph_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph_edit.right_disconnects = true
	_graph_edit.connection_request.connect(_on_connection_request)
	left.add_child(_graph_edit)

	_validation_label = Label.new()
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_validation_label.text = "Validator: click 'Check Graph' to audit links."
	left.add_child(_validation_label)
	split.add_child(left)

	# Right pane: Cinema Builder & Runner
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size = Vector2(340.0, 420.0)
	right.add_theme_constant_override("separation", 6)

	var cs_lbl: Label = Label.new()
	cs_lbl.text = "Cutscene File:"
	right.add_child(cs_lbl)
	_cutscene_opt = OptionButton.new()
	right.add_child(_cutscene_opt)

	var actor_lbl: Label = Label.new()
	actor_lbl.text = "Actor ID:"
	right.add_child(actor_lbl)
	_actor_opt = OptionButton.new()
	right.add_child(_actor_opt)

	var clip_lbl: Label = Label.new()
	clip_lbl.text = "Animation Clip (assets/animations/):"
	right.add_child(clip_lbl)
	_clip_opt = OptionButton.new()
	right.add_child(_clip_opt)

	var cap_btn: Button = Button.new()
	cap_btn.text = "Capture Current Camera Track"
	cap_btn.pressed.connect(_on_capture_camera)
	right.add_child(cap_btn)

	_ghost_chk = CheckBox.new()
	_ghost_chk.text = "Toggle Ghost Paths (Waypoints + Camera)"
	_ghost_chk.toggled.connect(func(on: bool) -> void:
		if _cinema_runner != null:
			_cinema_runner.set_ghost_paths(on)
	)
	right.add_child(_ghost_chk)

	_time_label = Label.new()
	_time_label.text = "Timeline: 0.00 / 5.00 s"
	right.add_child(_time_label)

	_scrubber = HSlider.new()
	_scrubber.min_value = 0.0
	_scrubber.max_value = 5.0
	_scrubber.step = 0.05
	_scrubber.value_changed.connect(func(t: float) -> void:
		if _updating_scrubber or _cinema_runner == null:
			return
		_cinema_runner.scrub_to(t)
	)
	right.add_child(_scrubber)

	var play_row: HBoxContainer = HBoxContainer.new()
	var btn_play: Button = Button.new()
	btn_play.text = "Play"
	btn_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_play.pressed.connect(func() -> void:
		if _cutscene_opt.item_count > 0:
			var fname: String = _cutscene_opt.get_item_text(_cutscene_opt.selected)
			CommandBus.execute({"action": "play_cutscene", "cutscene_id": fname})
	)
	play_row.add_child(btn_play)

	var btn_stop: Button = Button.new()
	btn_stop.text = "Stop"
	btn_stop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_stop.pressed.connect(func() -> void:
		if _cinema_runner != null:
			_cinema_runner.stop_cutscene()
	)
	play_row.add_child(btn_stop)
	right.add_child(play_row)

	var btn_refresh: Button = Button.new()
	btn_refresh.text = "Refresh Assets & Cutscenes"
	btn_refresh.pressed.connect(_refresh_cinema_dropdowns)
	right.add_child(btn_refresh)

	right.add_child(HSeparator.new())
	var dlg_lbl: Label = Label.new()
	dlg_lbl.text = "Dialogue File (dialogues/):"
	right.add_child(dlg_lbl)
	var dlg_row: HBoxContainer = HBoxContainer.new()
	_dialogue_opt = OptionButton.new()
	_dialogue_opt.name = "DialogueOpt"
	_dialogue_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for dname: String in DialogueStore.list_dialogues():
		_dialogue_opt.add_item(dname)
	dlg_row.add_child(_dialogue_opt)
	var btn_dlg: Button = Button.new()
	btn_dlg.text = "Talk"
	btn_dlg.pressed.connect(func() -> void:
		if _dialogue_opt != null and _dialogue_opt.item_count > 0:
			CommandBus.execute({"action": "play_dialogue", "dialogue_id": _dialogue_opt.get_item_text(_dialogue_opt.selected)})
	)
	dlg_row.add_child(btn_dlg)
	right.add_child(dlg_row)

	split.add_child(right)

func _add_node(node_type: String) -> void:
	var count: int = (StateRegistry.story_graph.get("nodes", []) as Array).size() + 1
	var prefix: String = "m" if node_type == "mission" else "cs"
	var nid: String = "%s_%02d" % [prefix, count]
	var data: Dictionary = {
		"id": nid,
		"type": node_type,
		"title": "%s %02d" % [node_type.capitalize(), count],
		"pos": [120 + (count % 4) * 180, 80 + int(count / 4) * 120],
		"next": [],
	}
	if node_type == "cutscene":
		data["file"] = "cs_ambush.json"
	CommandBus.execute({"action": "add_story_node", "id": nid, "type": node_type, "title": data["title"], "pos": data["pos"], "next": [], "file": data.get("file", "")})

func _rebuild_graph() -> void:
	if _graph_edit == null:
		return
	_graph_edit.clear_connections()
	for child: Node in _graph_edit.get_children():
		if child is GraphNode:
			child.queue_free()

	var nodes: Array = StateRegistry.story_graph.get("nodes", [])
	for n_v: Variant in nodes:
		if not (n_v is Dictionary):
			continue
		var n: Dictionary = n_v as Dictionary
		var nid: String = str(n.get("id", ""))
		var gn: GraphNode = GraphNode.new()
		gn.name = nid
		gn.title = "%s (%s)" % [str(n.get("title", nid)), str(n.get("type", "mission"))]
		var p: Array = n.get("pos", [100, 100])
		gn.position_offset = Vector2(float(p[0]), float(p[1]))
		var body_lbl: Label = Label.new()
		body_lbl.text = str(n.get("file", nid)) if str(n.get("type", "")) == "cutscene" else "ID: %s" % nid
		gn.add_child(body_lbl)
		gn.set_slot(0, true, 0, Color(0.3, 0.8, 1.0), true, 0, Color(0.4, 1.0, 0.5))
		_graph_edit.add_child(gn)

	for n_v2: Variant in nodes:
		if not (n_v2 is Dictionary):
			continue
		var n2: Dictionary = n_v2 as Dictionary
		var from_id: String = str(n2.get("id", ""))
		var next_arr: Array = n2.get("next", [])
		for to_v: Variant in next_arr:
			var to_id: String = str(to_v)
			if _graph_edit.has_node(NodePath(from_id)) and _graph_edit.has_node(NodePath(to_id)):
				_graph_edit.connect_node(from_id, 0, to_id, 0)

func _on_connection_request(from_node: StringName, _from_port: int, to_node: StringName, _to_port: int) -> void:
	CommandBus.execute({
		"action": "link_story_nodes",
		"from_id": str(from_node),
		"to_id": str(to_node),
	})

func refresh_all() -> void:
	_rebuild_graph()
	_refresh_cinema_dropdowns()
	if _mission_section != null:
		_mission_section.refresh_all()
	if _cutscene_section != null:
		_cutscene_section.refresh_all()

func _refresh_cinema_dropdowns() -> void:
	if _cutscene_opt != null:
		_cutscene_opt.clear()
		for fname: String in Persistence.list_cutscenes():
			_cutscene_opt.add_item(fname)
	if _clip_opt != null:
		_clip_opt.clear()
		for clip: String in AssetScanner.scan_animations():
			_clip_opt.add_item(clip)
	if _actor_opt != null:
		_actor_opt.clear()
		for e: Dictionary in StateRegistry.get_entity_list():
			if str(e.get("category", "")) == "character":
				_actor_opt.add_item(str(e.get("id", "")))
	if _dialogue_opt != null:
		_dialogue_opt.clear()
		for dname: String in DialogueStore.list_dialogues():
			_dialogue_opt.add_item(dname)

func _on_capture_camera() -> void:
	if _camera_rig == null or _cutscene_opt.item_count == 0:
		return
	var fname: String = _cutscene_opt.get_item_text(_cutscene_opt.selected)
	var data: Dictionary = Persistence.load_cutscene(fname)
	if data.is_empty():
		data = {"cutscene_id": fname.trim_suffix(".json"), "duration": 5.0, "tracks": []}
	var snap: Dictionary = _camera_rig.capture_snapshot()
	var tracks: Array = data.get("tracks", [])
	tracks.append({
		"type": "camera",
		"t_start": snappedf(_scrubber.value, 0.1),
		"t_end": snappedf(_scrubber.value + 2.0, 0.1),
		"pos": snap["pos"],
		"look_at": _actor_opt.get_item_text(_actor_opt.selected) if _actor_opt.item_count > 0 else [0.0, 1.0, 0.0],
		"fov": snap["fov"],
	})
	data["tracks"] = tracks
	Persistence.save_cutscene(fname, data)
	if _cinema_runner != null:
		_cinema_runner.load_cutscene(fname)
	_validation_label.text = "Captured camera track into %s" % fname

func _on_playback_updated(cur: float, dur: float, is_playing: bool) -> void:
	_updating_scrubber = true
	_scrubber.max_value = maxf(dur, 0.1)
	_scrubber.value = cur
	_time_label.text = "Timeline: %.2f / %.2f s (%s)" % [cur, dur, "PLAY" if is_playing else "HOLD"]
	_updating_scrubber = false

func _on_check_graph() -> void:
	var report: Dictionary = validate_story_graph(StateRegistry.story_graph, StateRegistry.entities, Persistence.list_cutscenes())
	var issues: Array = report.get("issues", [])
	if issues.is_empty():
		_validation_label.text = "Graph OK — 0 issues (%d nodes checked)." % int(report.get("node_count", 0))
	else:
		_validation_label.text = "Issues (%d): %s" % [issues.size(), "; ".join(issues)]

static func validate_story_graph(graph: Dictionary, entities: Dictionary, cutscene_files: Array[String]) -> Dictionary:
	var nodes: Array = graph.get("nodes", [])
	var node_map: Dictionary = {}
	var incoming: Dictionary = {}
	var issues: Array[String] = []

	for n_v: Variant in nodes:
		if not (n_v is Dictionary):
			continue
		var n: Dictionary = n_v as Dictionary
		var nid: String = str(n.get("id", ""))
		node_map[nid] = n
		incoming[nid] = 0

	for n_v2: Variant in nodes:
		if not (n_v2 is Dictionary):
			continue
		var n2: Dictionary = n_v2 as Dictionary
		var nid2: String = str(n2.get("id", ""))
		var next_arr: Array = n2.get("next", [])
		for to_v: Variant in next_arr:
			var to_id: String = str(to_v)
			if not node_map.has(to_id):
				issues.append("Dead link %s -> %s" % [nid2, to_id])
			else:
				incoming[to_id] = int(incoming.get(to_id, 0)) + 1

		if str(n2.get("type", "")) == "cutscene":
			var fname: String = str(n2.get("file", ""))
			if fname.is_empty() or not cutscene_files.has(fname):
				issues.append("Missing cutscene file '%s' on %s" % [fname, nid2])
			else:
				var cdata: Dictionary = Persistence.load_cutscene(fname)
				var tracks: Variant = cdata.get("tracks", [])
				if tracks is Array:
					for tr_v: Variant in (tracks as Array):
						if tr_v is Dictionary and str((tr_v as Dictionary).get("type", "")) == "animation":
							var actor_id: String = str((tr_v as Dictionary).get("actor_id", ""))
							if not actor_id.is_empty() and actor_id != "player" and not entities.has(actor_id):
								issues.append("Unspawned actor '%s' in %s" % [actor_id, fname])

	# Orphan check (entry node index 0 exempt)
	for i: int in range(nodes.size()):
		if not (nodes[i] is Dictionary):
			continue
		var nid3: String = str((nodes[i] as Dictionary).get("id", ""))
		if i > 0 and int(incoming.get(nid3, 0)) == 0:
			issues.append("Orphaned node '%s'" % nid3)

	# Zero-delay cycle check
	var has_zero_cycle: bool = _detect_zero_delay_cycle(node_map, cutscene_files)
	if has_zero_cycle:
		issues.append("Zero-delay infinite loop detected")

	return {
		"ok": issues.is_empty(),
		"node_count": nodes.size(),
		"issues": issues,
	}

static func _detect_zero_delay_cycle(node_map: Dictionary, cutscene_files: Array[String]) -> bool:
	var zero_adj: Dictionary = {}
	for nid_v: Variant in node_map.keys():
		var nid: String = str(nid_v)
		var n: Dictionary = node_map[nid] as Dictionary
		var dur: float = 0.0
		if str(n.get("type", "")) == "mission":
			# Missions wait for player completion; never zero-delay auto-loop
			continue
		var fname: String = str(n.get("file", ""))
		if cutscene_files.has(fname):
			var cdata: Dictionary = Persistence.load_cutscene(fname)
			dur = float(cdata.get("duration", 0.0))
		if dur <= 0.0:
			zero_adj[nid] = n.get("next", [])

	for start_v: Variant in zero_adj.keys():
		var start: String = str(start_v)
		var stack: Array[String] = [start]
		var visited: Dictionary = {}
		while not stack.is_empty():
			var cur: String = stack.pop_back()
			var outs: Array = zero_adj.get(cur, [])
			for nxt_v: Variant in outs:
				var nxt: String = str(nxt_v)
				if nxt == start:
					return true
				if zero_adj.has(nxt) and not visited.has(nxt):
					visited[nxt] = true
					stack.append(nxt)
	return false
