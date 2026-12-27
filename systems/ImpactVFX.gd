class_name ImpactVFX
extends Node3D

var _popups: Array[Dictionary] = []

func _ready() -> void:
	EventBus.gameplay_event.connect(_on_gameplay_event)

func _process(delta: float) -> void:
	for i: int in range(_popups.size() - 1, -1, -1):
		var item: Dictionary = _popups[i]
		var lbl: Label3D = item["node"] as Label3D
		var t: float = float(item["elapsed"]) + delta
		var life: float = float(item["life"])
		if t >= life or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_popups.remove_at(i)
			continue
		item["elapsed"] = t
		lbl.position.y += delta * 1.4
		var frac: float = 1.0 - (t / maxf(life, 0.01))
		lbl.modulate.a = clampf(frac, 0.0, 1.0)

func _on_gameplay_event(event_name: String, _source_id: String, _target_id: String, payload: Dictionary) -> void:
	if event_name != "on_hit" and event_name != "on_kill":
		return
	var pos_v: Variant = payload.get("pos", null)
	var hit_pos: Vector3 = StateRegistry.arr_to_vec3(pos_v, Vector3(0.0, 1.2, 0.0)) if pos_v is Array else Vector3(0.0, 1.2, 0.0)
	if event_name == "on_hit":
		spawn_hit_burst(hit_pos, Color(1.0, 0.85, 0.35), float(payload.get("impact_force", 6.0)))
		var dmg: float = float(payload.get("damage", payload.get("impact_force", 0.0)))
		if dmg > 0.0:
			spawn_damage_popup(hit_pos + Vector3(0.0, 0.7, 0.0), "%.0f" % dmg, Color(1.0, 0.92, 0.38))
	elif event_name == "on_kill":
		spawn_hit_burst(hit_pos, Color(1.0, 0.32, 0.25), 14.0)
		spawn_damage_popup(hit_pos + Vector3(0.0, 1.0, 0.0), "KO!", Color(1.0, 0.35, 0.3))

func spawn_hit_burst(world_pos: Vector3, tint: Color, force: float = 8.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preset: String = str(StateRegistry.graphics.get("preset", "high"))
	var count: int = 24
	match preset:
		"potato":
			count = 6
		"ps2", "balanced":
			count = 14
		"ultra":
			count = 40
	var p: CPUParticles3D = CPUParticles3D.new()
	p.position = world_pos
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = 0.42
	p.amount = count
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = clampf(force * 0.65, 3.5, 14.0)
	p.gravity = Vector3(0.0, -14.0, 0.0)
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.11, 0.11, 0.11)
	p.mesh = mesh
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	p.material_override = mat
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)

func spawn_damage_popup(world_pos: Vector3, text: String, tint: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var lbl: Label3D = Label3D.new()
	lbl.text = text
	lbl.position = world_pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.pixel_size = 0.011
	lbl.outline_size = 6
	lbl.modulate = tint
	add_child(lbl)
	_popups.append({"node": lbl, "elapsed": 0.0, "life": 0.85})
