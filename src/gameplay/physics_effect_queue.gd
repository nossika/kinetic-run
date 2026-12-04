class_name PhysicsEffectQueue
extends RefCounted

signal wave_processed(event: PhysicsEventContext)
var targets_provider: Callable
var processed_waves := 0
var queue_peak := 0
var radius_clips := 0
var _waves_this_step := 0
var _opening_round := true
var _native_collected := false
var _wave_sequence := 0
var _round_cutoff := -1
var _round_native_cutoff_tick := -1
var _round_barrel_hits: Dictionary = {}
var _settling_waves := false
var _tick := -1
var _step_applied := 0.0
var _forward: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _cancelled: Array[Dictionary] = []

func begin_step(tick: int) -> void:
	if _tick != tick:
		_tick = tick
		_step_applied = 0.0
		_waves_this_step = 0
		_opening_round = true
		_native_collected = false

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
		enqueue_wave(pending)

func enqueue_wave(intent: Dictionary, native_blast_tick: int = -1) -> void:
	var pending := intent.duplicate()
	if pending.get("event_context") is PhysicsEventContext:
		pending.event_context = pending.event_context.copy_context()
	if pending.get("kind", "wave") == "wave" and targets_provider.is_valid():
		pending["targets"] = _snapshot_targets(targets_provider.call())
	_wave_sequence += 1
	pending["wave_sequence"] = _wave_sequence
	pending["native_blast_tick"] = native_blast_tick
	_waves.append(pending)
	queue_peak = maxi(queue_peak, _waves.size())

func pending_count() -> int:
	return _waves.size()

func process_waves(active_entities: Array[Node3D], _gate: PhysicsEventGate, budget: int = 64) -> void:
	if _settling_waves:
		return
	_settling_waves = true
	if not _native_collected:
		_native_collected = true
		# Native contact collection is a per-step phase, even on an empty queue.
		for entity in active_entities:
			if is_instance_valid(entity) and entity is ExplosiveBarrel and not entity.is_queued_for_deletion():
				(entity as ExplosiveBarrel)._flush_native_impacts()
	while _round_cutoff >= 0 or (not _waves.is_empty() and _waves_this_step < budget):
		if _round_cutoff < 0:
			_round_cutoff = _wave_sequence
			_round_native_cutoff_tick = _tick if _opening_round else -1
		if not _collect_wave_round(active_entities, budget):
			# Resume the same generation cutoff and candidates with the next budget.
			break
		# Waves emitted by these explosions form the next causal round.
		var barrel_hits := _round_barrel_hits
		_reset_wave_round()
		_opening_round = false
		var ids := barrel_hits.keys()
		ids.sort()
		for id in ids:
			var pending: Dictionary = barrel_hits[id]
			var barrel := pending.node.get_ref() as ExplosiveBarrel
			if is_instance_valid(barrel) and not barrel.is_queued_for_deletion():
				barrel.settle_shockwaves(pending.hits)
	_settling_waves = false

func _collect_wave_round(active_entities: Array[Node3D], budget: int) -> bool:
	var index := 0
	while index < _waves.size():
		var intent := _waves[index]
		# Effects generated during collection belong to the next round.
		if intent.wave_sequence > _round_cutoff:
			break
		# Native blasts are successors of this step, even if their callbacks already ran.
		if intent.native_blast_tick >= 0 and intent.native_blast_tick == _round_native_cutoff_tick:
			index += 1
			continue
		if _waves_this_step >= budget:
			return false
		_waves.remove_at(index)
		_waves_this_step += 1
		var ctx: PhysicsEventContext = intent.get("event_context", PhysicsEventContext.new())
		if intent.get("kind", "wave") == "contact":
			var entity = intent.entity.get_ref()
			var owner = ctx.owner.get_ref() if ctx.owner != null else null
			if is_instance_valid(entity) and not entity.is_queued_for_deletion() and is_instance_valid(owner):
				owner.notify_derived_impact(entity, intent.dv, ctx, int(intent.get("environment_revision", -1)))
			else:
				_cancelled.append({"source_id": "debris", "cancelled_reason": "recycled"})
			continue
		processed_waves += 1
		ctx.world_pos = intent.get("position", ctx.world_pos)
		var requested := float(intent.get("radius", 0.0))
		ctx.wave_radius = clampf(requested, 0.0, BalanceConfig.MAX_WAVE_RADIUS)
		if requested > ctx.wave_radius:
			radius_clips += 1
		var source = intent.get("source_node", ctx.source_node)
		if source is WeakRef:
			var node = source.get_ref()
			if not is_instance_valid(node) or node.is_queued_for_deletion():
				_cancelled.append({"source_id": intent.get("source_id", "wave"), "requested_delta_v": 0.0, "applied_delta_v": 0.0, "clipped_delta_v": 0.0, "cancelled_reason": "recycled"})
				continue
		ctx.wave_impulse = float(intent.get("impulse_ns", 0.0))
		wave_processed.emit(ctx)
		var targets: Array = intent.targets if intent.has("targets") else _snapshot_targets(active_entities)
		for target in targets:
			if target.id == ctx.entity_id:
				continue
			var entity = target.node.get_ref()
			if not is_instance_valid(entity) or entity.is_queued_for_deletion():
				_cancelled.append({"source_id": intent.get("source_id", "wave"), "cancelled_reason": "recycled"})
				continue
			if ctx.kind == PhysicsEventContext.CHAIN_BURST and entity is ExplosiveBarrel:
				# A natural burst may push a barrel, but must not invoke its boost facility.
				var offset: Vector3 = target.position - ctx.world_pos
				var falloff := clampf(1.0 - offset.length() / maxf(0.001, ctx.wave_radius), 0.0, 1.0)
				entity.apply_burst_push(ctx, offset.normalized() * (falloff * ctx.wave_impulse))
				continue
			var target_ctx := ctx.copy_context()
			target_ctx.target_position_snapshot = target.position
			if entity is ExplosiveBarrel:
				var hit := (entity as ExplosiveBarrel).collect_shockwave(target_ctx, ctx.wave_impulse)
				if not hit.is_empty():
					hit["retain_on_rescue"] = _is_world_wave_during_rescue(intent, ctx)
					var pending: Dictionary = _round_barrel_hits.get_or_add(target.id, {"node": target.node, "hits": []})
					pending.hits.append(hit)
			else:
				entity.apply_shockwave(target_ctx, ctx.wave_impulse)
	return true

func _reset_wave_round() -> void:
	_round_cutoff = -1
	_round_native_cutoff_tick = -1
	_round_barrel_hits = {}

func _snapshot_targets(entities: Array) -> Array:
	var targets: Array = []
	var touched := {}
	for entity in entities:
		if not is_instance_valid(entity) or entity.is_queued_for_deletion() or not entity.has_method("apply_shockwave"):
			continue
		var id := PhysicsEventGate.stable_id(entity)
		if touched.has(id):
			continue
		touched[id] = true
		targets.append({"id": id, "node": weakref(entity), "position": entity.global_position})
	targets.sort_custom(func(a, b): return a.id < b.id)
	return targets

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
	var retained: Array[Dictionary] = []
	for intent in _waves:
		var ctx: PhysicsEventContext = intent.get("event_context")
		if reason == "rescue" and _is_world_wave_during_rescue(intent, ctx):
			ctx.clear_player_ownership()
			retained.append(intent)
			continue
		_cancelled.append({"source_id": String(intent.get("source_id", "unknown")), "requested_delta_v": 0.0,
			"applied_delta_v": 0.0, "clipped_delta_v": 0.0, "cancelled_reason": reason})
	_forward.clear()
	_waves = retained
	if reason == "rescue":
		for pending in _round_barrel_hits.values():
			pending.hits = pending.hits.filter(func(hit): return hit.retain_on_rescue)
	else:
		_reset_wave_round()

func _is_world_wave_during_rescue(intent: Dictionary, ctx: PhysicsEventContext) -> bool:
	if ctx == null or intent.get("kind", "wave") != "wave":
		return false
	var source_id: String = intent.get("source_id", "")
	return source_id == PhysicsEventContext.CHAIN_BURST or (source_id == "barrel" and ctx.source_kind == "environment")

func take_cancelled() -> Array[Dictionary]:
	var result := _cancelled.duplicate()
	_cancelled.clear()
	return result

func reset_diagnostics() -> void:
	processed_waves = 0
	queue_peak = 0
	radius_clips = 0
