class_name PhysicsEffectQueue
extends RefCounted

var _tick := -1
var _step_applied := 0.0
var _forward: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _cancelled: Array[Dictionary] = []

func begin_step(tick: int) -> void:
	if _tick != tick:
		_tick = tick
		_step_applied = 0.0

func enqueue(intent: Dictionary) -> void:
	var pending := intent.duplicate()
	var impulse := float(pending.get("impulse_ns", 0.0))
	if not is_finite(impulse) or impulse <= 0.0:
		return
	if pending.get("event_context") is PhysicsEventContext:
		pending.event_context = pending.event_context.copy_context()
		pending["mass"] = pending.event_context.mass
	if String(pending.get("kind", "")) == "forward":
		_forward.append(pending)
	elif String(pending.get("kind", "")) == "wave":
		_waves.append(pending)

func take_waves() -> Array[Dictionary]:
	var result := _waves.duplicate()
	_waves.clear()
	return result

func flush_forward(ball: PlayerBall3D) -> Array[Dictionary]:
	var receipts: Array[Dictionary] = []
	if _forward.is_empty():
		return receipts
	var mass := maxf(0.1, ball.mass)
	var requested := 0.0
	for intent in _forward:
		requested += float(intent.impulse_ns) / mass
	var forward := -ball.get_track_basis().z.normalized()
	var velocity := ball.linear_velocity.limit_length(BalanceConfig.MAX_SPEED)
	var forward_speed := velocity.dot(forward)
	var transverse := velocity - forward * forward_speed
	var speed_room := maxf(0.0, sqrt(maxf(0.0, BalanceConfig.MAX_SPEED * BalanceConfig.MAX_SPEED - transverse.length_squared())) - forward_speed)
	var applied := minf(requested, minf(maxf(0.0, BalanceConfig.MAX_STEP_BOOST - _step_applied), speed_room))
	ball.linear_velocity = velocity + forward * applied
	_step_applied += applied
	for intent in _forward:
		var part := float(intent.impulse_ns) / mass
		var actual := part * applied / requested
		receipts.append({"source_id": String(intent.get("source_id", "unknown")), "requested_delta_v": part,
			"applied_delta_v": actual, "clipped_delta_v": maxf(0.0, part - actual), "cancelled_reason": ""})
	_forward.clear()
	return receipts

func clear(reason: String) -> void:
	for intent in _forward:
		var requested := float(intent.impulse_ns) / maxf(0.1, float(intent.get("mass", 1.5)))
		_cancelled.append({"source_id": String(intent.get("source_id", "unknown")), "requested_delta_v": requested,
			"applied_delta_v": 0.0, "clipped_delta_v": 0.0, "cancelled_reason": reason})
	for intent in _waves:
		_cancelled.append({"source_id": String(intent.get("source_id", "unknown")), "requested_delta_v": 0.0,
			"applied_delta_v": 0.0, "clipped_delta_v": 0.0, "cancelled_reason": reason})
	_forward.clear()
	_waves.clear()

func take_cancelled() -> Array[Dictionary]:
	var result := _cancelled.duplicate()
	_cancelled.clear()
	return result
