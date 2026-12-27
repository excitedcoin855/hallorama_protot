class_name TriggerEvaluator
extends Node

var _fired_once: Dictionary = {}

func _ready() -> void:
	EventBus.gameplay_event.connect(_on_gameplay_event)
	CommandBus.trigger_added.connect(_on_trigger_changed)
	CommandBus.trigger_toggled.connect(_on_trigger_toggled)
	CommandBus.trigger_removed.connect(_on_trigger_removed)

func reset_once_flags() -> void:
	_fired_once.clear()

func evaluate_event(event_name: String, source_id: String, target_id: String, payload: Dictionary) -> int:
	var fired_count: int = 0
	var snapshot: Array[Dictionary] = StateRegistry.triggers.duplicate(true)
	for rule: Dictionary in snapshot:
		var tid: String = str(rule.get("id", ""))
		if not bool(rule.get("enabled", true)):
			continue
		if bool(rule.get("once", false)) and _fired_once.has(tid):
			continue
		if str(rule.get("when", "")) != event_name:
			continue
		var want_src: String = str(rule.get("source", "*"))
		if want_src != "*" and not want_src.is_empty() and want_src != source_id:
			continue
		var want_tgt: String = str(rule.get("target", "*"))
		if want_tgt != "*" and not want_tgt.is_empty() and want_tgt != target_id:
			continue
		var cond: Variant = rule.get("condition", {})
		if cond is Dictionary and not (cond as Dictionary).is_empty():
			if not _check_condition(cond as Dictionary, payload):
				continue

		if bool(rule.get("once", false)):
			_fired_once[tid] = true
		var then_action: String = str(rule.get("then", ""))
		if not then_action.is_empty():
			var cmd: Dictionary = {}
			var params: Variant = rule.get("params", {})
			if params is Dictionary:
				cmd = (params as Dictionary).duplicate(true)
			cmd["action"] = then_action
			cmd["cmd_id"] = "trig_%s_%d" % [tid, Time.get_ticks_usec()]
			if CommandBus.execute(cmd):
				fired_count += 1
	return fired_count

func _check_condition(cond: Dictionary, payload: Dictionary) -> bool:
	var field: String = str(cond.get("field", ""))
	if field.is_empty():
		return true
	if not payload.has(field):
		return false
	var actual: float = float(payload.get(field, 0.0))
	var expected: float = float(cond.get("value", 0.0))
	var op: String = str(cond.get("op", "gte"))
	match op:
		"gte":
			return actual >= expected
		"gt":
			return actual > expected
		"lte":
			return actual <= expected
		"lt":
			return actual < expected
		"eq":
			return is_equal_approx(actual, expected)
		"neq":
			return not is_equal_approx(actual, expected)
	return true

func _on_gameplay_event(event_name: String, source_id: String, target_id: String, payload: Dictionary) -> void:
	evaluate_event(event_name, source_id, target_id, payload)

func _on_trigger_changed(_rule: Dictionary) -> void:
	Persistence.save_triggers()

func _on_trigger_toggled(_tid: String, _enabled: bool) -> void:
	Persistence.save_triggers()

func _on_trigger_removed(tid: String) -> void:
	_fired_once.erase(tid)
	Persistence.save_triggers()
