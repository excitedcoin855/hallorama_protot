class_name NPCEntity
extends CharacterBody3D

var entity_id: String = ""
var hostility: String = "neutral"
var movement_mode: String = "static"
var hp: float = 100.0
var max_hp: float = 100.0
var defeated: bool = false
var waypoints: Array[Vector3] = []
var current_waypoint_idx: int = 0
var move_speed: float = 3.8
var attack_damage: float = 10.0
var gravity: float = 18.0
var in_fluid: bool = false
var frozen: bool = false
var active_clip: String = ""
var _clip_timer: float = 0.0

var _player_ref: Node3D = null
var _mesh_instance: MeshInstance3D = null
var _indicator_mat: StandardMaterial3D = null
var _status_label: Label3D = null
var _knockback_vel: Vector3 = Vector3.ZERO
var _telemetry_timer: float = 0.0
var _attack_cooldown: float = 0.0

func setup(data: Dictionary, player_ref: Node3D, swappable_mat: Material) -> void:
	entity_id = str(data.get("id", "npc_01"))
	hostility = str(data.get("hostility", "neutral"))
	movement_mode = str(data.get("movement_mode", "static"))
	max_hp = maxf(float(data.get("max_hp", 100.0)), 1.0)
	hp = clampf(float(data.get("hp", max_hp)), 0.0, max_hp)
	move_speed = clampf(float(data.get("move_speed", 3.8)), 0.5, 20.0)
	attack_damage = clampf(float(data.get("damage", 10.0)), 0.0, 200.0)
	defeated = (hp <= 0.0)
	_player_ref = player_ref
	set_meta("entity_id", entity_id)
	collision_layer = 1
	collision_mask = 1

	global_position = StateRegistry.arr_to_vec3(data.get("pos", [0.0, 0.0, 0.0]))
	rotation_degrees.y = float(data.get("rot_y", 0.0))
	var sc_raw: Variant = data.get("scale", [1.0, 1.0, 1.0])
	if sc_raw is Array and (sc_raw as Array).size() >= 3:
		scale = StateRegistry.arr_to_vec3(sc_raw, Vector3.ONE)
	elif sc_raw is float or sc_raw is int:
		var sv: float = clampf(float(sc_raw), 0.25, 6.0)
		scale = Vector3(sv, sv, sv)
	_set_waypoints_raw(data.get("waypoints", []))

	var col: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.85
	col.shape = cap
	col.position = Vector3(0.0, 0.925, 0.0)
	add_child(col)

	_mesh_instance = MeshInstance3D.new()
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = 0.42
	mesh.height = 1.85
	_mesh_instance.mesh = mesh
	_mesh_instance.position = Vector3(0.0, 0.925, 0.0)
	if swappable_mat != null:
		_mesh_instance.material_override = swappable_mat
	add_child(_mesh_instance)

	# Hostility status halo above head
	var halo: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.24
	torus.outer_radius = 0.34
	halo.mesh = torus
	halo.position = Vector3(0.0, 2.05, 0.0)
	_indicator_mat = StandardMaterial3D.new()
	_indicator_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.material_override = _indicator_mat
	add_child(halo)

	# Compact billboard name + HP indicator
	_status_label = Label3D.new()
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.pixel_size = 0.008
	_status_label.position = Vector3(0.0, 2.48, 0.0)
	_status_label.outline_size = 6
	add_child(_status_label)
	_update_hostility_color()
	_refresh_label()

	CommandBus.hostility_changed.connect(_on_hostility_changed)
	CommandBus.movement_mode_changed.connect(_on_movement_mode_changed)
	CommandBus.waypoints_updated.connect(_on_waypoints_updated)
	CommandBus.world_physics_updated.connect(_on_world_physics_updated)

func _on_world_physics_updated(params: Dictionary) -> void:
	if params.has("gravity"):
		gravity = clampf(float(params["gravity"]), 1.0, 60.0)

func swap_body_mesh(mesh_res: Mesh, mat: Material = null) -> void:
	if _mesh_instance == null:
		return
	_mesh_instance.mesh = mesh_res
	_mesh_instance.visible = true
	if mat != null:
		_mesh_instance.material_override = mat

func set_body_mesh_visible(vis: bool) -> void:
	if _mesh_instance != null:
		_mesh_instance.visible = vis

func set_in_fluid(active: bool) -> void:
	in_fluid = active

func set_frozen(active: bool) -> void:
	frozen = active

func apply_knockback(impulse: Vector3) -> void:
	_knockback_vel += impulse

func take_damage(amount: float, source_id: String = "player") -> bool:
	if defeated or amount <= 0.0:
		return false
	hp = maxf(0.0, hp - amount)
	_clip_timer = maxf(_clip_timer, 0.22)
	if StateRegistry.has_entity(entity_id):
		(StateRegistry.entities[entity_id] as Dictionary)["hp"] = hp
	if hp <= 0.0:
		defeated = true
		frozen = true
		if _mesh_instance != null:
			_mesh_instance.rotation_degrees.z = 90.0
			_mesh_instance.position.y = 0.35
		_update_hostility_color()
		_refresh_label()
		EventBus.emit_event("on_kill", source_id, entity_id, {"final_damage": amount, "pos": StateRegistry.vec3_to_arr(global_position + Vector3(0.0, 1.0, 0.0))})
		return true
	_refresh_label()
	return false

func play_clip(clip_name: String, speed: float = 1.0) -> void:
	active_clip = clip_name
	_clip_timer = maxf(0.5, 1.5 / maxf(speed, 0.1))

func _physics_process(delta: float) -> void:
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if frozen:
		return

	if not is_on_floor():
		velocity.y -= gravity * (0.45 if in_fluid else 1.0) * delta

	# Decay knockback recoil
	velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 6.0, 0.0, 1.0)) + _knockback_vel.x * delta * 6.0
	velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 6.0, 0.0, 1.0)) + _knockback_vel.z * delta * 6.0
	if _knockback_vel.y > 0.0:
		velocity.y += _knockback_vel.y
	_knockback_vel = _knockback_vel.lerp(Vector3.ZERO, clampf(delta * 8.0, 0.0, 1.0))

	var move_dir: Vector3 = Vector3.ZERO
	if hostility == "hostile" and _player_ref != null:
		var to_p: Vector3 = _player_ref.global_position - global_position
		to_p.y = 0.0
		var dist: float = to_p.length()
		if dist > 1.8:
			move_dir = to_p.normalized()
		elif dist <= 2.15 and _attack_cooldown <= 0.0:
			_attack_cooldown = 1.4
			var strike_dir: Vector3 = to_p.normalized() if dist > 0.05 else Vector3.FORWARD
			_clip_timer = 0.25
			EventBus.emit_event("on_hit", entity_id, "player", {
				"impact_force": 3.0,
				"damage": attack_damage,
				"vector": StateRegistry.vec3_to_arr(strike_dir),
				"pos": StateRegistry.vec3_to_arr(_player_ref.global_position),
			})
	elif movement_mode == "patrol" and not waypoints.is_empty():
		var target_wp: Vector3 = waypoints[current_waypoint_idx % waypoints.size()]
		var to_wp: Vector3 = target_wp - global_position
		to_wp.y = 0.0
		if to_wp.length() < 0.7:
			current_waypoint_idx = (current_waypoint_idx + 1) % waypoints.size()
		else:
			move_dir = to_wp.normalized()
	elif (movement_mode == "follow" or hostility == "attracted") and _player_ref != null:
		var to_p2: Vector3 = _player_ref.global_position - global_position
		to_p2.y = 0.0
		if to_p2.length() > 3.2:
			move_dir = to_p2.normalized()
	elif movement_mode == "guard_look" and _player_ref != null:
		var to_p3: Vector3 = _player_ref.global_position - global_position
		to_p3.y = 0.0
		if to_p3.length_squared() > 0.1:
			var yaw_target: float = atan2(-to_p3.x, -to_p3.z)
			rotation.y = lerp_angle(rotation.y, yaw_target, clampf(delta * 4.0, 0.0, 1.0))

	if move_dir.length_squared() > 0.01:
		var spd: float = move_speed * (0.6 if in_fluid else 1.0)
		velocity.x = lerpf(velocity.x, move_dir.x * spd, clampf(delta * 7.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * spd, clampf(delta * 7.0, 0.0, 1.0))
		var target_yaw: float = atan2(-move_dir.x, -move_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))

	if not bool(get_meta("external_anim_active", false)):
		if _clip_timer > 0.0 and _mesh_instance != null:
			_clip_timer -= delta
			_mesh_instance.position.y = 0.925 + sin(_clip_timer * 10.0) * 0.08
		elif _mesh_instance != null:
			_mesh_instance.position.y = 0.925

	move_and_slide()

	_telemetry_timer += delta
	if _telemetry_timer >= 0.25:
		_telemetry_timer = 0.0
		StateRegistry.update_entity_transform(entity_id, global_position, rotation_degrees.y)

func _refresh_label() -> void:
	if _status_label == null:
		return
	if defeated:
		_status_label.text = "%s [KO]" % entity_id
		_status_label.modulate = Color(0.65, 0.65, 0.65)
		return
	_status_label.text = "%s\nHP %.0f/%.0f" % [entity_id, hp, max_hp]
	match hostility:
		"hostile":
			_status_label.modulate = Color(1.0, 0.42, 0.42)
		"friendly":
			_status_label.modulate = Color(0.45, 1.0, 0.58)
		"attracted":
			_status_label.modulate = Color(1.0, 0.58, 0.92)
		_:
			_status_label.modulate = Color(1.0, 0.88, 0.42)

func _on_hostility_changed(eid: String, state: String) -> void:
	if eid != entity_id:
		return
	hostility = state
	_update_hostility_color()
	_refresh_label()

func _on_movement_mode_changed(eid: String, mode: String) -> void:
	if eid != entity_id:
		return
	movement_mode = mode

func _on_waypoints_updated(eid: String, points: Array) -> void:
	if eid != entity_id:
		return
	_set_waypoints_raw(points)
	current_waypoint_idx = 0

func _set_waypoints_raw(raw_points: Variant) -> void:
	waypoints.clear()
	if raw_points is Array:
		for p: Variant in (raw_points as Array):
			waypoints.append(StateRegistry.arr_to_vec3(p))

func _update_hostility_color() -> void:
	if _indicator_mat == null:
		return
	match hostility:
		"hostile":
			_indicator_mat.albedo_color = Color(0.95, 0.22, 0.22)
		"friendly":
			_indicator_mat.albedo_color = Color(0.22, 0.92, 0.38)
		"attracted":
			_indicator_mat.albedo_color = Color(0.95, 0.36, 0.85)
		_:
			_indicator_mat.albedo_color = Color(0.96, 0.78, 0.22)
