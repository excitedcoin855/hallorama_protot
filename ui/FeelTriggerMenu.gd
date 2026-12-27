class_name FeelTriggerMenu
extends PanelContainer

var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _trigger_box: VBoxContainer = null
var _updating_sliders: bool = false

func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(540.0, 0.0)
	UITheme.style_panel(self, Color(0.96, 0.66, 0.22, 0.9))
	_build_ui()
	CommandBus.feel_updated.connect(_on_feel_updated)
	CommandBus.trigger_added.connect(_on_triggers_changed)
	CommandBus.trigger_toggled.connect(_on_trigger_toggled)
	CommandBus.trigger_removed.connect(_on_trigger_removed)
	_sync_sliders(StateRegistry.feel)
	rebuild_trigger_table()

func _build_ui() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "F2 — Feel Tuning & Trigger Rules"
	vbox.add_child(title)

	var preset_row: HBoxContainer = HBoxContainer.new()
	var presets: Dictionary = {
		"Snappy": {"hitstop_ms": 35.0, "knockback": 15.0, "turn_inertia": 16.0, "fluid_drag": 1.1},
		"Heavy": {"hitstop_ms": 95.0, "knockback": 28.0, "turn_inertia": 5.0, "fluid_drag": 2.0},
		"Retro": {"hitstop_ms": 50.0, "knockback": 14.0, "turn_inertia": 12.0, "fluid_drag": 1.4},
		"Action": {"hitstop_ms": 60.0, "knockback": 32.0, "turn_inertia": 13.0, "fluid_drag": 0.9},
	}
	for p_name_v: Variant in presets.keys():
		var p_name: String = str(p_name_v)
		var btn_p: Button = Button.new()
		btn_p.text = p_name
		btn_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_p.pressed.connect(func() -> void:
			var cmd: Dictionary = (presets[p_name] as Dictionary).duplicate(true)
			cmd["action"] = "set_feel"
			CommandBus.execute(cmd)
			Persistence.save_feel()
		)
		preset_row.add_child(btn_p)
	vbox.add_child(preset_row)

	_add_feel_slider(vbox, "hitstop_ms", "Hitstop (ms)", 0.0, 150.0, 1.0)
	_add_feel_slider(vbox, "knockback", "Knockback", 0.0, 40.0, 0.5)
	_add_feel_slider(vbox, "ragdoll_blend", "Ragdoll Blend", 0.0, 1.0, 0.05)
	_add_feel_slider(vbox, "turn_inertia", "Turn Inertia", 1.0, 20.0, 0.5)
	_add_feel_slider(vbox, "fluid_drag", "Fluid Drag", 0.0, 5.0, 0.1)

	vbox.add_child(HSeparator.new())
	var wp_lbl: Label = Label.new()
	wp_lbl.text = "World Physics Presets (LLM-Ready — state/world_physics.json):"
	vbox.add_child(wp_lbl)
	var wp_row: HBoxContainer = HBoxContainer.new()
	var wp_presets: Dictionary = {
		"Earth (18)": {"preset": "earth", "gravity": 18.0, "time_scale": 1.0},
		"Moon (5)": {"preset": "moon", "gravity": 5.0, "time_scale": 0.92},
		"Heavy (32)": {"preset": "heavy", "gravity": 32.0, "time_scale": 1.0},
		"Slow-Mo (0.5x)": {"preset": "slow_mo", "gravity": 12.0, "time_scale": 0.5},
	}
	for wn_v: Variant in wp_presets.keys():
		var wn: String = str(wn_v)
		var b_wp: Button = Button.new()
		b_wp.text = wn
		b_wp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_wp.pressed.connect(func() -> void:
			var cmd: Dictionary = (wp_presets[wn] as Dictionary).duplicate(true)
			cmd["action"] = "set_world_physics"
			CommandBus.execute(cmd)
		)
		wp_row.add_child(b_wp)
	vbox.add_child(wp_row)

	vbox.add_child(HSeparator.new())

	var trig_header: HBoxContainer = HBoxContainer.new()
	var trig_lbl: Label = Label.new()
	trig_lbl.text = "Event Triggers (state/triggers.json)"
	trig_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trig_header.add_child(trig_lbl)

	var add_btn: Button = Button.new()
	add_btn.text = "+ Add Trigger"
	add_btn.pressed.connect(_on_add_trigger_pressed)
	trig_header.add_child(add_btn)
	vbox.add_child(trig_header)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 190.0)
	_trigger_box = VBoxContainer.new()
	_trigger_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trigger_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_trigger_box)
	vbox.add_child(scroll)

func _add_feel_slider(parent: VBoxContainer, key: String, label_text: String, min_v: float, max_v: float, step_v: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(130.0, 0.0)
	row.add_child(lbl)

	var slider: HSlider = HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v: float) -> void: _on_slider_changed(key, v))
	row.add_child(slider)

	var val_lbl: Label = Label.new()
	val_lbl.custom_minimum_size = Vector2(54.0, 0.0)
	row.add_child(val_lbl)

	_sliders[key] = slider
	_value_labels[key] = val_lbl
	parent.add_child(row)

func _on_slider_changed(key: String, value: float) -> void:
	if _updating_sliders:
		return
	var cmd: Dictionary = {"action": "set_feel"}
	cmd[key] = value
	CommandBus.execute(cmd)
	Persistence.save_feel()

func _sync_sliders(params: Dictionary) -> void:
	_updating_sliders = true
	for key: Variant in _sliders.keys():
		var k: String = str(key)
		var v: float = float(params.get(k, 0.0))
		(_sliders[k] as HSlider).value = v
		(_value_labels[k] as Label).text = "%.2f" % v
	_updating_sliders = false

func _on_feel_updated(params: Dictionary) -> void:
	_sync_sliders(params)

func _on_add_trigger_pressed() -> void:
	var next_id: String = "trig_%02d" % (StateRegistry.triggers.size() + 1)
	var default_target: String = StateRegistry.selected_entity_id if not StateRegistry.selected_entity_id.is_empty() else "guard_01"
	CommandBus.execute({
		"action": "add_trigger",
		"id": next_id,
		"enabled": true,
		"once": true,
		"when": "on_hit",
		"source": "player",
		"target": default_target,
		"condition": {"field": "impact_force", "op": "gte", "value": 1.0},
		"then": "set_hostility",
		"params": {"entity_id": default_target, "state": "hostile"},
	})

func rebuild_trigger_table() -> void:
	if _trigger_box == null:
		return
	for child: Node in _trigger_box.get_children():
		child.queue_free()

	for rule: Dictionary in StateRegistry.triggers:
		var tid: String = str(rule.get("id", ""))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)

		var chk: CheckBox = CheckBox.new()
		chk.button_pressed = bool(rule.get("enabled", true))
		chk.toggled.connect(func(pressed: bool) -> void:
			CommandBus.execute({"action": "toggle_trigger", "id": tid, "enabled": pressed})
		)
		row.add_child(chk)

		var when_opt: OptionButton = OptionButton.new()
		for ev: String in EventBus.VALID_EVENTS:
			when_opt.add_item(ev)
		var ev_idx: int = EventBus.VALID_EVENTS.find(str(rule.get("when", "on_hit")))
		when_opt.select(maxi(ev_idx, 0))
		when_opt.item_selected.connect(func(idx: int) -> void:
			var updated: Dictionary = rule.duplicate(true)
			updated["action"] = "add_trigger"
			updated["when"] = EventBus.VALID_EVENTS[idx]
			CommandBus.execute(updated)
		)
		row.add_child(when_opt)

		var tgt_lbl: Label = Label.new()
		tgt_lbl.text = "%s → %s" % [str(rule.get("target", "*")), str(rule.get("then", ""))]
		tgt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tgt_lbl)

		var rm_btn: Button = Button.new()
		rm_btn.text = "X"
		rm_btn.pressed.connect(func() -> void:
			CommandBus.execute({"action": "remove_trigger", "id": tid})
		)
		row.add_child(rm_btn)

		_trigger_box.add_child(row)

func _on_triggers_changed(_rule: Dictionary) -> void:
	rebuild_trigger_table()

func _on_trigger_toggled(_tid: String, _enabled: bool) -> void:
	rebuild_trigger_table()

func _on_trigger_removed(_tid: String) -> void:
	rebuild_trigger_table()
