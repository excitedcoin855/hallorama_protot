class_name WorldManager
extends Node3D

var _entity_nodes: Dictionary = {}
var _player_ref: Node3D = null
var _graphics: GraphicsManager = null
var _trigger_eval: TriggerEvaluator = null
var _selection_ring: MeshInstance3D = null
var _shockwaves: Array[Dictionary] = []

func setup(player_ref: Node3D, graphics: GraphicsManager, trigger_eval: TriggerEvaluator) -> void:
	_player_ref = player_ref
	_graphics = graphics
	_trigger_eval = trigger_eval

	# Selection highlight ring follows StateRegistry.selected_entity_id
	_selection_ring = MeshInstance3D.new()
	var s_torus: TorusMesh = TorusMesh.new()
	s_torus.inner_radius = 0.72
	s_torus.outer_radius = 0.88
	_selection_ring.mesh = s_torus
	var s_mat: StandardMaterial3D = StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.albedo_color = Color(0.25, 0.92, 1.0, 0.9)
	_selection_ring.material_override = s_mat
	_selection_ring.visible = false
	add_child(_selection_ring)

	CommandBus.entity_spawned.connect(_on_entity_spawned)
	CommandBus.entity_updated.connect(_on_entity_updated)
	CommandBus.entity_deleted.connect(_on_entity_deleted)
	CommandBus.snapshot_saved.connect(_on_snapshot_saved)
	CommandBus.snapshot_loaded.connect(_on_snapshot_loaded)
	CommandBus.entity_teleported.connect(_on_entity_teleported)
	CommandBus.photo_mode_changed.connect(_on_photo_mode_changed)
	CommandBus.region_changed.connect(_on_region_changed)
	CommandBus.workspace_save_requested.connect(_on_workspace_save_requested)
	CommandBus.workspace_load_requested.connect(_on_workspace_load_requested)
	CommandBus.workspace_merge_requested.connect(_on_workspace_merge_requested)

func _process(delta: float) -> void:
	# Track F1 selected entity ring
	if _selection_ring != null:
		var sel_id: String = StateRegistry.selected_entity_id
		var sel_node: Node3D = get_entity_node(sel_id) if not sel_id.is_empty() else null
		if sel_node != null:
			_selection_ring.visible = true
			_selection_ring.global_position = sel_node.global_position + Vector3(0.0, 0.08, 0.0)
			var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.08
			_selection_ring.scale = Vector3(pulse, 1.0, pulse)
		else:
			_selection_ring.visible = false

	# Animate expanding groundbreak shockwave rings
	for i: int in range(_shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = _shockwaves[i]
		var mesh_node: MeshInstance3D = sw["node"] as MeshInstance3D
		var elapsed: float = float(sw["elapsed"]) + delta
		var life: float = float(sw["life"])
		if elapsed >= life or not is_instance_valid(mesh_node):
			if is_instance_valid(mesh_node):
				mesh_node.queue_free()
			_shockwaves.remove_at(i)
			continue
		sw["elapsed"] = elapsed
		var frac: float = elapsed / maxf(life, 0.01)
		var cur_scale: float = lerpf(0.6, float(sw["radius"]), frac)
		mesh_node.scale = Vector3(cur_scale, 1.0, cur_scale)
		var mat: StandardMaterial3D = mesh_node.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = clampf(1.0 - frac, 0.0, 1.0) * 0.85

func clear_all_entities() -> void:
	for k: Variant in _entity_nodes.keys():
		var node: Node = _entity_nodes[k]
		if is_instance_valid(node):
			node.queue_free()
	_entity_nodes.clear()

func rebuild_from_registry() -> void:
	clear_all_entities()
	for data: Dictionary in StateRegistry.get_entity_list():
		_spawn_node(data)

func get_entity_node(entity_id: String) -> Node3D:
	if _entity_nodes.has(entity_id):
		var node: Node3D = _entity_nodes[entity_id] as Node3D
		if is_instance_valid(node):
			return node
	return null

func get_entity_position(entity_id: String) -> Vector3:
	if entity_id == "player" and _player_ref != null:
		return _player_ref.global_position
	var node: Node3D = get_entity_node(entity_id)
	if node != null:
		return node.global_position
	return Vector3.ZERO

func set_all_npcs_frozen(frozen: bool) -> void:
	for k: Variant in _entity_nodes.keys():
		var node: Node = _entity_nodes[k]
		if node is NPCEntity:
			(node as NPCEntity).set_frozen(frozen)

func apply_knockback(target_id: String, impulse: Vector3, _ragdoll_blend: float) -> void:
	var node: Node3D = get_entity_node(target_id)
	if node is NPCEntity:
		(node as NPCEntity).apply_knockback(impulse)

func apply_damage(target_id: String, amount: float, source_id: String = "player") -> void:
	if target_id == "player" and _player_ref is PlayerController:
		(_player_ref as PlayerController).take_damage(amount, source_id)
		return
	var node: Node3D = get_entity_node(target_id)
	if node is NPCEntity:
		(node as NPCEntity).take_damage(amount, source_id)

func apply_radial_impulse(center: Vector3, radius: float, force: float) -> int:
	spawn_shockwave_ring(center, radius)
	var affected: int = 0
	for k: Variant in _entity_nodes.keys():
		var node: Node = _entity_nodes[k]
		if node is NPCEntity:
			var npc: NPCEntity = node as NPCEntity
			var diff: Vector3 = npc.global_position - center
			diff.y = 0.0
			var dist: float = diff.length()
			if dist <= radius:
				var falloff: float = clampf(1.0 - (dist / maxf(radius, 0.1)), 0.15, 1.0)
				var dir: Vector3 = diff.normalized() if dist > 0.05 else Vector3.RIGHT
				npc.apply_knockback(dir * force * falloff + Vector3(0.0, 5.5 * falloff, 0.0))
				affected += 1
	return affected

func spawn_shockwave_ring(center: Vector3, radius: float) -> void:
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	ring.mesh = torus
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.72, 0.22, 0.85)
	ring.material_override = mat
	ring.position = Vector3(center.x, 0.18, center.z)
	add_child(ring)
	_shockwaves.append({"node": ring, "elapsed": 0.0, "life": 0.42, "radius": maxf(radius, 1.5)})

func _on_entity_spawned(data: Dictionary) -> void:
	var eid: String = str(data.get("id", ""))
	if eid.is_empty():
		return
	if _entity_nodes.has(eid):
		var old_node: Node = _entity_nodes[eid]
		if is_instance_valid(old_node):
			old_node.queue_free()
		_entity_nodes.erase(eid)
	_spawn_node(data)

func _on_entity_updated(_entity_id: String, data: Dictionary) -> void:
	_on_entity_spawned(data)

func _on_entity_deleted(entity_id: String) -> void:
	if _entity_nodes.has(entity_id):
		var node: Node = _entity_nodes[entity_id]
		if is_instance_valid(node):
			node.queue_free()
		_entity_nodes.erase(entity_id)

func _on_snapshot_saved(path: String) -> void:
	Persistence.save_region_snapshot(path, true)

func _on_snapshot_loaded(path: String) -> void:
	var data: Dictionary = Persistence.load_region_snapshot(path)
	_apply_region_dict(data)

func _on_region_changed(region_id: String) -> void:
	var data: Dictionary = Persistence.load_region_by_id(region_id)
	if data.is_empty():
		push_warning("WorldManager: region '%s' not found in %s" % [region_id, Persistence.REGIONS_DIR])
		return
	_apply_region_dict(data)

func _apply_region_dict(data: Dictionary) -> void:
	StateRegistry.region_id = str(data.get("region_id", "sandbox_01"))
	StateRegistry.entities.clear()
	var list: Variant = data.get("entities", [])
	if list is Array:
		for item: Variant in (list as Array):
			if item is Dictionary:
				StateRegistry.set_entity(item as Dictionary)
	var mood_raw: Variant = data.get("mood", {})
	if _graphics != null and mood_raw is Dictionary:
		_graphics.apply_region_mood(mood_raw as Dictionary)
	if _trigger_eval != null:
		_trigger_eval.reset_once_flags()
	rebuild_from_registry()

func _on_workspace_save_requested(ws_name: String, author: String, note: String) -> void:
	CollabStore.save_workspace(ws_name, author, note)

func _on_workspace_load_requested(ws_name: String) -> void:
	var ws: Dictionary = CollabStore.load_workspace(ws_name)
	if ws.is_empty():
		push_warning("WorldManager: workspace '%s' not found" % ws_name)
		return
	_apply_region_dict(ws)
	if ws.has("feel") and ws["feel"] is Dictionary:
		StateRegistry.feel = (ws["feel"] as Dictionary).duplicate(true)
		CommandBus.feel_updated.emit(StateRegistry.feel.duplicate(true))
	if ws.has("triggers") and ws["triggers"] is Array:
		var loaded_trigs: Array[Dictionary] = []
		for t: Variant in (ws["triggers"] as Array):
			if t is Dictionary:
				loaded_trigs.append((t as Dictionary).duplicate(true))
		StateRegistry.triggers = loaded_trigs
	if ws.has("story_graph") and ws["story_graph"] is Dictionary:
		StateRegistry.story_graph = (ws["story_graph"] as Dictionary).duplicate(true)

func _on_workspace_merge_requested(ws_name: String, strategy: String) -> void:
	var report: Dictionary = CollabStore.merge_workspace_into_main(ws_name, strategy)
	if bool(report.get("merged", false)):
		_on_snapshot_loaded(Persistence.REGION_PATH)
		StateRegistry.triggers = Persistence.load_triggers()
		StateRegistry.story_graph = Persistence.load_story_graph()

func _on_entity_teleported(entity_id: String, pos_arr: Array) -> void:
	var target_pos: Vector3 = StateRegistry.arr_to_vec3(pos_arr)
	if entity_id == "player" and _player_ref != null:
		_player_ref.global_position = target_pos
		if _player_ref is CharacterBody3D:
			(_player_ref as CharacterBody3D).velocity = Vector3.ZERO
		return
	var node: Node3D = get_entity_node(entity_id)
	if node != null:
		node.global_position = target_pos
		if node is CharacterBody3D:
			(node as CharacterBody3D).velocity = Vector3.ZERO

func _on_photo_mode_changed(enabled: bool) -> void:
	set_all_npcs_frozen(enabled)

func _spawn_node(data: Dictionary) -> void:
	var eid: String = str(data.get("id", ""))
	var category: String = str(data.get("category", "building"))
	var model_name: String = str(data.get("model", "primitive_building_box"))

	if category == "fluid" or model_name == "primitive_fluid_zone":
		var fz: FluidZone = FluidZone.new()
		fz.name = eid
		add_child(fz)
		fz.setup(data)
		_attach_extra_parts(fz, data.get("attachments", []))
		_entity_nodes[eid] = fz
		return

	if category == "character" or model_name == "primitive_npc_capsule":
		var npc: NPCEntity = NPCEntity.new()
		npc.name = eid
		var npc_tex: String = str(data.get("texture", "npc"))
		var npc_tint: Color = _read_tint(data, Color(0.88, 0.85, 0.80))
		var npc_mat: Material = _graphics.create_swappable_material(npc_tex, npc_tint) if _graphics != null else null
		add_child(npc)
		npc.setup(data, _player_ref, npc_mat)
		var visual_target: Node3D = npc.get_node_or_null("MeshInstance3D") as Node3D
		if visual_target == null:
			for ch: Node in npc.get_children():
				if ch is MeshInstance3D:
					visual_target = ch as Node3D
					break
		if model_name.ends_with(".glb") or model_name.ends_with(".gltf"):
			var gltf_visual: Node3D = _try_load_gltf_scene(model_name)
			if gltf_visual != null:
				npc.set_body_mesh_visible(false)
				npc.add_child(gltf_visual)
				visual_target = gltf_visual
		elif model_name != "primitive_npc_capsule" and AssetScanner.is_primitive_model(model_name):
			npc.swap_body_mesh(AssetScanner.build_primitive_mesh(model_name, Vector3(0.95, 1.85, 0.95)), npc_mat)
		_attach_extra_parts(npc, data.get("attachments", []))
		if visual_target != null:
			var npc_anim: ProceduralAnimator = ProceduralAnimator.new()
			npc_anim.name = "ProceduralAnimator"
			npc.add_child(npc_anim)
			npc_anim.setup(eid, visual_target)
			var npc_anim_set: Variant = data.get("animations", {})
			if npc_anim_set is Dictionary:
				var idle_c: String = str((npc_anim_set as Dictionary).get("idle", ""))
				if not idle_c.is_empty() and idle_c != "(none)":
					npc_anim.play_clip(idle_c, 1.0)
		_entity_nodes[eid] = npc
		return

	# Building / prop / object: try runtime .glb/.gltf first, else build chosen predefined mesh
	var body: StaticBody3D = StaticBody3D.new()
	body.name = eid
	body.set_meta("entity_id", eid)
	body.collision_layer = 1
	body.collision_mask = 1
	var scale_v: Vector3 = StateRegistry.arr_to_vec3(data.get("scale", [2.0, 2.0, 2.0]), Vector3(2.0, 2.0, 2.0))
	body.position = StateRegistry.arr_to_vec3(data.get("pos", [0.0, 0.0, 0.0]))
	body.rotation_degrees.y = float(data.get("rot_y", 0.0))

	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = scale_v
	col.shape = shape
	col.position = Vector3(0.0, scale_v.y * 0.5, 0.0)
	body.add_child(col)

	var loaded_gltf: Node3D = null
	if model_name.ends_with(".glb") or model_name.ends_with(".gltf"):
		loaded_gltf = _try_load_gltf_scene(model_name)

	var obj_visual: Node3D = null
	var col_mode: String = str(data.get("collision", "trimesh" if loaded_gltf != null else "box"))
	if loaded_gltf != null:
		loaded_gltf.scale = scale_v
		body.add_child(loaded_gltf)
		obj_visual = loaded_gltf
		var collider_model_name: String = str(data.get("collider_model", ""))
		if not collider_model_name.is_empty():
			var col_scene: Node3D = _try_load_gltf_scene(collider_model_name)
			if col_scene != null:
				col_scene.scale = scale_v
				_attach_mesh_collisions(col_scene, "trimesh", true, eid)
				body.add_child(col_scene)
		elif col_mode == "trimesh" or col_mode == "convex":
			_attach_mesh_collisions(loaded_gltf, col_mode, false, eid)
		if col_mode == "trimesh" or col_mode == "convex" or not collider_model_name.is_empty():
			col.queue_free()
	else:
		var mesh_inst: MeshInstance3D = MeshInstance3D.new()
		mesh_inst.mesh = AssetScanner.build_primitive_mesh(model_name, scale_v)
		mesh_inst.position = Vector3(0.0, scale_v.y * 0.5, 0.0)
		if _graphics != null:
			var b_tex: String = str(data.get("texture", "building"))
			var b_tint: Color = _read_tint(data, Color(0.86, 0.82, 0.76))
			mesh_inst.material_override = _graphics.create_swappable_material(b_tex, b_tint)
		body.add_child(mesh_inst)
		obj_visual = mesh_inst

	_attach_extra_parts(body, data.get("attachments", []))
	if obj_visual != null:
		var obj_anim: ProceduralAnimator = ProceduralAnimator.new()
		obj_anim.name = "ProceduralAnimator"
		body.add_child(obj_anim)
		obj_anim.setup(eid, obj_visual)
		var obj_anim_set: Variant = data.get("animations", {})
		if obj_anim_set is Dictionary:
			var o_idle: String = str((obj_anim_set as Dictionary).get("idle", ""))
			if not o_idle.is_empty() and o_idle != "(none)":
				obj_anim.play_clip(o_idle, 1.0)
	add_child(body)
	_entity_nodes[eid] = body

func _read_tint(data: Dictionary, fallback: Color) -> Color:
	var tint_raw: Variant = data.get("tint", null)
	if tint_raw is Array and (tint_raw as Array).size() >= 3:
		var tr: Array = tint_raw as Array
		return Color(clampf(float(tr[0]), 0.0, 1.0), clampf(float(tr[1]), 0.0, 1.0), clampf(float(tr[2]), 0.0, 1.0))
	return fallback

func _attach_extra_parts(parent: Node3D, attachments_raw: Variant) -> void:
	if not (attachments_raw is Array):
		return
	for i: int in range((attachments_raw as Array).size()):
		var part_v: Variant = (attachments_raw as Array)[i]
		if not (part_v is Dictionary):
			continue
		var part: Dictionary = part_v as Dictionary
		var p_model: String = str(part.get("model", "primitive_building_box"))
		var p_offset: Vector3 = StateRegistry.arr_to_vec3(part.get("offset", [0.0, 1.0, 0.0]), Vector3(0.0, 1.0, 0.0))
		var p_scale: Vector3 = StateRegistry.arr_to_vec3(part.get("scale", [0.5, 0.5, 0.5]), Vector3(0.5, 0.5, 0.5))
		var p_rot: Vector3 = StateRegistry.arr_to_vec3(part.get("rot", [0.0, 0.0, 0.0]), Vector3.ZERO)
		var p_tex: String = str(part.get("texture", "building"))
		var p_tint: Color = _read_tint(part, Color(0.92, 0.85, 0.55))

		var holder: Node3D = Node3D.new()
		holder.name = "Part_%d" % i
		holder.position = p_offset
		holder.rotation_degrees = p_rot
		if p_model.ends_with(".glb") or p_model.ends_with(".gltf"):
			var p_scene: Node3D = _try_load_gltf_scene(p_model)
			if p_scene != null:
				p_scene.scale = p_scale
				holder.add_child(p_scene)
			else:
				var fb: MeshInstance3D = MeshInstance3D.new()
				fb.mesh = AssetScanner.build_primitive_mesh("primitive_building_box", p_scale)
				if _graphics != null:
					fb.material_override = _graphics.create_swappable_material(p_tex, p_tint)
				holder.add_child(fb)
		else:
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = AssetScanner.build_primitive_mesh(p_model, p_scale)
			if _graphics != null:
				mi.material_override = _graphics.create_swappable_material(p_tex, p_tint)
			holder.add_child(mi)
		parent.add_child(holder)

func _attach_mesh_collisions(node: Node, col_mode: String, hide_visuals: bool, eid: String) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			if col_mode == "convex":
				mi.create_convex_collision()
			else:
				mi.create_trimesh_collision()
			for ch: Node in mi.get_children():
				if ch is StaticBody3D:
					ch.set_meta("entity_id", eid)
		if hide_visuals:
			mi.visible = false
	for child: Node in node.get_children():
		if not (child is StaticBody3D):
			_attach_mesh_collisions(child, col_mode, hide_visuals, eid)

func _try_load_gltf_scene(model_name: String) -> Node3D:
	var res_path: String = "%s/%s" % [AssetScanner.MODELS_DIR, model_name]
	var abs_path: String = Persistence.resolve_path(res_path)
	if not FileAccess.file_exists(abs_path):
		push_warning("WorldManager: missing model '%s'; falling back to primitive" % res_path)
		return null
	var gltf_doc: GLTFDocument = GLTFDocument.new()
	var gltf_state: GLTFState = GLTFState.new()
	var err: int = gltf_doc.append_from_file(abs_path, gltf_state)
	if err != OK:
		push_warning("WorldManager: failed to parse GLTF '%s' (err=%d); falling back to primitive" % [res_path, err])
		return null
	var scene: Node = gltf_doc.generate_scene(gltf_state)
	if scene is Node3D:
		return scene as Node3D
	if scene != null:
		scene.queue_free()
	return null
