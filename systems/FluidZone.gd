class_name FluidZone
extends Area3D

var entity_id: String = "fluid_01"
var fluid_density: float = 1.0
var drag_coeff: float = 1.2
var zone_size: Vector3 = Vector3(6.0, 2.0, 6.0)
var global_fluid_drag: float = 1.4

var _bodies_inside: Array[CharacterBody3D] = []
var _mesh_instance: MeshInstance3D = null

func setup(data: Dictionary) -> void:
	entity_id = str(data.get("id", "fluid_01"))
	set_meta("entity_id", entity_id)
	fluid_density = float(data.get("fluid_density", 1.0))
	drag_coeff = float(data.get("drag_coeff", 1.2))
	zone_size = StateRegistry.arr_to_vec3(data.get("scale", [6.0, 2.0, 6.0]), Vector3(6.0, 2.0, 6.0))
	global_position = StateRegistry.arr_to_vec3(data.get("pos", Vector3.ZERO), Vector3.ZERO)
	rotation_degrees.y = float(data.get("rot_y", 0.0))

	collision_layer = 0
	collision_mask = 1

	var col: CollisionShape3D = CollisionShape3D.new()
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = zone_size
	col.shape = box_shape
	col.position = Vector3(0.0, zone_size.y * 0.5, 0.0)
	add_child(col)

	_mesh_instance = MeshInstance3D.new()
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = zone_size
	_mesh_instance.mesh = box_mesh
	_mesh_instance.position = Vector3(0.0, zone_size.y * 0.5, 0.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var tint_raw: Variant = data.get("tint", null)
	if tint_raw is Array and (tint_raw as Array).size() >= 3:
		var tr: Array = tint_raw as Array
		mat.albedo_color = Color(clampf(float(tr[0]), 0.0, 1.0), clampf(float(tr[1]), 0.0, 1.0), clampf(float(tr[2]), 0.0, 1.0), 0.42)
	else:
		mat.albedo_color = Color(0.12, 0.52, 0.78, 0.42)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	CommandBus.feel_updated.connect(_on_feel_updated)
	_on_feel_updated(StateRegistry.feel)

func _on_feel_updated(params: Dictionary) -> void:
	global_fluid_drag = clampf(float(params.get("fluid_drag", global_fluid_drag)), 0.0, 5.0)

func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		var cb: CharacterBody3D = body as CharacterBody3D
		if not _bodies_inside.has(cb):
			_bodies_inside.append(cb)
		if cb.has_method("set_in_fluid"):
			cb.call("set_in_fluid", true)
		var actor_id: String = str(cb.get_meta("entity_id", cb.name.to_lower()))
		EventBus.emit_event("on_enter", actor_id, entity_id, {"depth_ratio": compute_depth_ratio(cb.global_position)})

func _on_body_exited(body: Node3D) -> void:
	if body is CharacterBody3D:
		var cb: CharacterBody3D = body as CharacterBody3D
		_bodies_inside.erase(cb)
		if cb.has_method("set_in_fluid"):
			cb.call("set_in_fluid", false)

func _physics_process(delta: float) -> void:
	for i: int in range(_bodies_inside.size() - 1, -1, -1):
		var cb: CharacterBody3D = _bodies_inside[i]
		if not is_instance_valid(cb):
			_bodies_inside.remove_at(i)
			continue
		var depth_ratio: float = compute_depth_ratio(cb.global_position)
		# Upward buoyancy proportional to submerged depth
		var buoyancy: float = depth_ratio * fluid_density * 14.5
		cb.velocity.y += buoyancy * delta

		# Velocity-squared fluid drag: F_d = 0.5 * density * v^2 * drag_coeff * area
		var speed: float = cb.velocity.length()
		if speed > 0.05:
			var drag_area: float = 0.75
			var drag_mag: float = 0.5 * fluid_density * speed * speed * drag_coeff * drag_area * global_fluid_drag
			var drag_accel: float = minf(drag_mag * delta, speed * 0.85)
			cb.velocity -= cb.velocity.normalized() * drag_accel

func compute_depth_ratio(world_pos: Vector3) -> float:
	var surface_y: float = global_position.y + zone_size.y
	var depth: float = surface_y - world_pos.y
	return clampf(depth / maxf(zone_size.y, 0.1), 0.0, 1.0)
