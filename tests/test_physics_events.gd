extends TestBase

func run() -> void:
	await _test_deferred_contact_facts()
	await _test_derived_target_eligibility()
	await _test_wave_edges_and_guards()
	_test_chain_queue()
	await _test_deep_barrel_chain()
	await _test_owned_debris_collision()
	var script = load("res://src/core/physics_event_gate.gd")
	assert_true(script != null, "One event gate owns physical reward eligibility")
	if script == null:
		return
	await _test_real_jolt_boundary()
	await _test_environment_collision_ownership()
	var gate = script.new()
	var owner := PlayerBall3D.new()
	var contest := PhysicsEventContext.new()
	contest.kind = "movable"
	contest.entity_id = "unowned-contact"
	contest.target_delta_v = 2.0
	contest.physics_tick = Engine.get_physics_frames()
	assert_eq(gate.observe_contact(contest).size(), 0, "A direct label without a player root cannot award smash")
	contest.owner = weakref(owner)
	contest.entity_id = "owner-without-root"
	assert_eq(gate.observe_contact(contest).size(), 0, "An owner alone cannot substitute for a player root")
	contest.entity_id = "same-frame-contest"
	contest.root_event_id = "fixture:player-contest"
	gate.mark_environment_displacement(contest.entity_id)
	assert_eq(gate.observe_contact(contest).size(), 1, "Direct contact wins same-frame environment ordering")
	gate.begin_level()
	var ctx := PhysicsEventContext.new()
	ctx.owner = weakref(owner)
	ctx.root_event_id = "fixture:player-contact"
	ctx.set("kind", "movable")
	ctx.entity_id = "crate:1"
	ctx.set("target_delta_v", 2.0)
	ctx.set("physics_tick", 10)
	assert_eq(gate.observe_contact(ctx).size(), 1, "Direct dislodging rewards once")
	assert_eq(gate.observe_contact(ctx).size(), 0, "Duplicate callback ignored")
	ctx.set("source_kind", "derived")
	assert_eq(gate.observe_contact(ctx).size(), 0, "Multiple waves cannot re-reward target")
	ctx.entity_id = "crate:slow"
	ctx.set("target_delta_v", 1.4)
	assert_eq(gate.observe_contact(ctx).size(), 0, "Weak unlocking does not award")
	ctx.set("physics_tick", 11)
	ctx.set("target_delta_v", 1.5)
	assert_eq(gate.observe_contact(ctx).size(), 1, "Weak unlocking does not consume eligibility")
	gate.mark_environment_displacement("crate:wind")
	ctx.entity_id = "crate:wind"
	ctx.set("physics_tick", Engine.get_physics_frames() + 1)
	assert_eq(gate.observe_contact(ctx).size(), 0, "Environment-unlocked targets never retroactively reward")
	gate.begin_level()
	ctx = PhysicsEventContext.new()
	gate.observe_support(false, 4.0, 0.39, ctx)
	assert_eq(gate.observe_support(true, 4.0, 0.0, ctx).size(), 0, "Under 0.40s airborne cannot trigger landing")
	gate.begin_level()
	gate.observe_support(false, 4.0, 0.40, ctx)
	assert_eq(gate.observe_support(true, 4.0, 0.0, ctx).size(), 1, "0.40s and 3m/s threshold")
	assert_eq(gate.observe_support(true, 4.0, 0.0, ctx).size(), 0, "One landing per flight")
	gate.begin_level()
	ctx.set("kind", "static_rebound")
	ctx.entity_id = "rail"
	ctx.impact_normal = Vector3.RIGHT
	ctx.normal_speed = 2.4
	ctx.set("post_velocity", Vector3.RIGHT)
	assert_eq(gate.observe_contact(ctx).size(), 0, "Slow normal contact cannot trigger rebound")
	ctx.entity_id = "rail:2"
	ctx.normal_speed = 3.0
	assert_eq(gate.observe_contact(ctx).size(), 1, "Real separating rebound qualifies")
	gate.observe_support(true, 0.0, 0.2, ctx)
	assert_eq(gate.observe_contact(ctx).size(), 0, "Global cooldown enforced")
	gate.observe_support(true, 0.0, 0.2, ctx)
	ctx.set("physics_tick", 2)
	assert_eq(gate.observe_contact(ctx).size(), 1, "Cooldown plus separation re-arms")
	ctx.entity_id = "floor"
	ctx.impact_normal = Vector3.UP
	gate.observe_support(true, 0.0, 0.4, ctx)
	assert_eq(gate.observe_contact(ctx).size(), 0, "Floor is not a rebound surface")
	gate.reset_after_rescue()
	ctx.impact_normal = Vector3.RIGHT
	ctx.entity_id = "rail:3"
	assert_eq(gate.observe_contact(ctx).size(), 0, "Rescue suppresses reward triggers")
	owner.free()

func _test_real_jolt_boundary() -> void:
	var fixture := PhysicsFixture.new()
	scene_tree.root.add_child(fixture)
	await scene_tree.physics_frame
	assert_true(fixture.ball.has_signal("contact_snapshot"), "Native contact boundary exposes a snapshot")
	if not fixture.ball.has_signal("contact_snapshot"):
		fixture.queue_free()
		await scene_tree.process_frame
		return
	var captured: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	fixture.ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	fixture.ball.connect("contact_snapshot", func(ctx): captured.append(ctx))
	fixture.ball.constant_force = Vector3(6.0, 0.0, 0.0)
	fixture.ball.linear_velocity = Vector3(10.0, 0.0, 0.0)
	for frame in range(20):
		fixture.ball._saved_velocity_pre_step = Vector3(999.0, 0.0, 0.0)
		await scene_tree.physics_frame
	fixture.ball._on_body_entered(fixture.wall)
	fixture.ball._on_body_entered(fixture.wall)
	fixture.ball._flush_pending_contact_events()
	assert_eq(rewards.size(), 1, "Duplicate native/body signal reports cannot multiply rebound")
	assert_gt(captured.size(), 0, "Real Jolt impact sampled")
	if not captured.is_empty():
		var ctx := captured[0]
		assert_true(ctx.contact_snapshot_valid, "Real impulse reconstruction valid")
		assert_true(ctx.pre_velocity.x > 10.3 and ctx.pre_velocity.x < 11.0, "Contact boundary includes actual force, ignores stale 999m/s history")
		assert_approx(ctx.post_velocity.x, -0.30 * ctx.pre_velocity.x, 0.25, "Reconstructed boundary matches restitution under external force")
		print("JOLT SNAPSHOT before=%s after=%s" % [ctx.pre_velocity, ctx.post_velocity])
	fixture.queue_free()
	await scene_tree.process_frame

func _test_environment_collision_ownership() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var target := TrackEntityFactory.create_crate(Vector3(0, 3, 0))
	var projectile := TrackEntityFactory.create_crate(Vector3(-2.5, 3, 0), "medium")
	root.add_child(target)
	root.add_child(projectile)
	target.set_meta("entity_id", "fixture:environment-target")
	target.gravity_scale = 0.0
	projectile.gravity_scale = 0.0
	await scene_tree.physics_frame
	projectile.linear_velocity = Vector3(10, 0, 0)
	for frame in range(20):
		await scene_tree.physics_frame
	assert_true(target.is_dislodged, "Environmental rigidbody physically dislodges target")
	assert_true(target.has_meta("environment_displacement_tick"), "Environmental collision locks source ownership")
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	ball.position = Vector3(50, 3, 0)
	ball.setup(PhysicsSynergyBus.new())
	var rewards: Array = []
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.notify_derived_impact(target, Vector3(5, 0, 0), ball.make_event_context())
	assert_eq(rewards.size(), 0, "Later player-owned force cannot farm environment-displaced target")
	root.queue_free()
	await scene_tree.process_frame

func _test_chain_queue() -> void:
	var gate := PhysicsEventGate.new()
	assert_true(gate.has_method("claim_motion"), "Debris has expiring player motion attribution")
	var queue := PhysicsEffectQueue.new()
	assert_true(queue.has_method("process_waves"), "Waves process breadth first with a per-step budget")
	if not gate.has_method("claim_motion") or not queue.has_method("process_waves"):
		return
	var ctx := PhysicsEventContext.create(10, 0, 0, 1.5)
	ctx.root_event_id = "root"
	gate.call("claim_motion", "crate", ctx, 0.0)
	assert_true(not gate.call("get_motion_origin", "crate", 1.99).is_empty(), "Ownership persists before two seconds")
	assert_true(gate.call("get_motion_origin", "crate", 2.0).is_empty(), "Ownership expires at two seconds")
	gate.call("claim_motion", "slow", ctx, 0.0)
	gate.call("observe_motion_speed", "slow", 0.5, 0.0)
	gate.call("observe_motion_speed", "slow", 0.5, 0.30)
	assert_true(gate.call("get_motion_origin", "slow", 0.30).is_empty(), "Slow debris loses ownership after 0.3 seconds")
	for i in range(70):
		queue.call("enqueue_wave", {"kind": "wave", "impulse_ns": 8.0, "radius": 3.0, "position": Vector3.ZERO, "event_context": ctx})
	var entities: Array[Node3D] = []
	queue.call("process_waves", entities, gate, 64)
	assert_eq(queue.call("pending_count"), 6, "64 of 70 waves processed without dropping overflow")
	queue.call("process_waves", entities, gate, 64)
	assert_eq(queue.call("pending_count"), 6, "Repeated flush cannot reset same-step event budget")
	queue.begin_step(1)
	queue.call("process_waves", entities, gate, 64)
	assert_eq(queue.call("pending_count"), 0, "Remaining six waves process next step")
	queue.call("enqueue_wave", {"kind": "wave", "impulse_ns": 8.0, "radius": 3.0, "position": Vector3.ZERO, "event_context": ctx})
	queue.clear("level_change")
	assert_eq(queue.take_cancelled()[0].cancelled_reason, "level_change", "Wave cancellation is observable")

func _test_deep_barrel_chain() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	ball.position = Vector3(100, 10, 0)
	ball.setup(PhysicsSynergyBus.new())
	var entities: Array[Node3D] = []
	for i in range(6):
		var barrel := TrackEntityFactory.create_explosive_barrel(Vector3(i * 5.0, 10, 0))
		root.add_child(barrel)
		barrel.set_meta("entity_id", "chain:%s" % i)
		entities.append(barrel)
		barrel.barrel_exploded.connect(func(ctx, source): ball.effect_queue.enqueue_wave({"position": ctx.world_pos, "radius": ctx.wave_radius, "impulse_ns": 30.0, "event_context": ctx, "source_node": weakref(source)}))
	ball.wave_entities_provider = func(): return entities
	var ctx := ball.make_event_context()
	ctx.owner = weakref(ball)
	ctx.speed = 10.0
	ctx.root_speed = 10.0
	ctx.root_event_id = "six-barrels"
	entities[0].detonate(ctx)
	ball.resolve_effects()
	for barrel in entities:
		assert_true(barrel.is_detonated, "Chain reaches every unique barrel beyond depth three")
		assert_true(PhysicsEventGate.motion_context(barrel) != null, "Player root follows barrel chain")
	assert_eq(ball.effect_queue.processed_waves, 6, "Each barrel explodes once without recursive loops")
	assert_eq(ball.effect_queue.pending_count(), 0, "Six barrel chain drains completely")
	var env := TrackEntityFactory.create_explosive_barrel(Vector3(50, 10, 0))
	root.add_child(env)
	env.detonate()
	assert_true(PhysicsEventGate.motion_context(env) == null, "Environmental explosion has no player root")
	ball.effect_queue.enqueue_wave({"source_node": weakref(env), "impulse_ns": 10.0, "radius": 3.0, "event_context": ctx})
	env.queue_free()
	ball.effect_queue.process_waves(entities, ball.event_gate)
	var cancellations := ball.effect_queue.take_cancelled()
	assert_eq(cancellations.size(), 1, "Recycled source cancels its pending wave")
	if not cancellations.is_empty():
		assert_eq(cancellations[0].cancelled_reason, "recycled", "Recycling cancellation carries a reason")
	# Queue motion facts alongside waves so collisions cannot bypass the same budget.
	for i in range(70):
		ball.queue_debris_contact(entities[0], Vector3(2, 0, 0), ctx)
	assert_eq(ball.effect_queue.pending_count(), 70, "Derived contacts share the bounded event queue")
	ball.cancel_pending_effects("rescue")
	assert_eq(ball.effect_queue.pending_count(), 0, "Rescue cancels all deferred physical facts")
	root.queue_free()
	await scene_tree.process_frame

func _test_owned_debris_collision() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	ball.position = Vector3(100, 10, 0)
	ball.setup(PhysicsSynergyBus.new())
	var target := TrackEntityFactory.create_crate(Vector3(0, 3, 0))
	var projectile := TrackEntityFactory.create_crate(Vector3(-2.5, 3, 0), "medium")
	root.add_child(target)
	root.add_child(projectile)
	target.set_meta("entity_id", "owned-target")
	projectile.set_meta("entity_id", "owned-projectile")
	target.gravity_scale = 0.0
	projectile.gravity_scale = 0.0
	var rewards: Array = []
	ball.normalized_event.connect(func(event): rewards.append(event))
	await scene_tree.physics_frame
	var ctx := ball.make_event_context()
	ctx.speed = 10.0
	ctx.root_speed = 10.0
	ctx.root_event_id = "physical-owned-root"
	ball.claim_entity_motion(projectile, ctx)
	projectile.linear_velocity = Vector3(10, 0, 0)
	for frame in range(20):
		await scene_tree.physics_frame
	var target_rewards: Array = rewards.filter(func(event): return event.entity_id == "owned-target")
	assert_eq(target_rewards.size(), 1, "Real owned debris collision rewards target exactly once")
	if not target_rewards.is_empty():
		assert_eq(target_rewards[0].root_event_id, ctx.root_event_id, "Physical collision preserves root identity")
		assert_true(target_rewards[0].speed <= ctx.root_speed, "Derived hit strength cannot copy higher peak speed")
	root.queue_free()
	await scene_tree.process_frame

func _test_wave_edges_and_guards() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var crate := TrackEntityFactory.create_crate(Vector3(3, 5, 0))
	root.add_child(crate)
	var ctx := PhysicsEventContext.new()
	ctx.world_pos = Vector3(0, 5, 0)
	ctx.wave_radius = 3.0
	crate.apply_shockwave(ctx, 100.0)
	assert_approx(crate._queued_shockwave_dv, 0.0, 0.0001, "Wave impulse falls to zero at its edge")
	var queue := PhysicsEffectQueue.new()
	assert_true("targets_provider" in queue, "Deferred waves snapshot their original targets")
	if "targets_provider" in queue:
		var targets: Array[Node3D] = [crate]
		queue.set("targets_provider", func(): return targets)
		queue.enqueue_wave({"position": ctx.world_pos, "radius": 6.0, "impulse_ns": 10.0, "event_context": ctx})
		crate.position.x = 100.0
		queue.process_waves(targets, PhysicsEventGate.new())
		assert_gt(crate._queued_shockwave_dv, 0.0, "Queued wave keeps occurrence-time target position")
		crate.position.x = 3.0
	ctx.wave_radius = 6.0
	crate.apply_shockwave(ctx, 1000.0)
	assert_true(int(crate.get_meta("debris_speed_clips", 0)) > 0, "32m/s debris clamp is observable")
	root.queue_free()
	await scene_tree.process_frame

func _test_deferred_contact_facts() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	ball.position = Vector3(1000, 1000, 1000)
	ball.set_physics_process(false)
	var first := TrackEntityFactory.create_crate(Vector3(2, 10, 0))
	var contest := TrackEntityFactory.create_crate(Vector3(6, 10, 0))
	root.add_child(first)
	root.add_child(contest)
	first.freeze = true
	contest.freeze = true
	first.set_meta("entity_id", "deferred:first")
	contest.set_meta("entity_id", "deferred:contest")
	var events: Array = []
	ball.normalized_event.connect(func(ctx): events.append(ctx))
	var origin := ball.make_event_context()
	origin.owner = weakref(ball)
	origin.root_speed = 10.0
	origin.root_event_id = "fixture:deferred-contact"
	var observed_tick := Engine.get_physics_frames()
	ball.effect_queue.begin_step(observed_tick)
	for i in range(64):
		ball.effect_queue.enqueue_wave({"radius": 0.0, "impulse_ns": 1.0, "event_context": origin})
	ball.queue_debris_contact(first, Vector3(3, 0, 0), origin)
	ball.queue_debris_contact(contest, Vector3(3, 0, 0), origin)
	var empty: Array[Node3D] = []
	ball.effect_queue.process_waves(empty, ball.event_gate)
	assert_eq(ball.effect_queue.pending_count(), 2, "Contact overflow waits after 64 events")
	first.position = Vector3(100, 10, 0)
	contest.set_meta("environment_displacement_tick", observed_tick)
	await scene_tree.physics_frame
	ball.effect_queue.begin_step(Engine.get_physics_frames())
	ball.effect_queue.process_waves(empty, ball.event_gate)
	assert_eq(events.size(), 2, "Same-occurrence player contact survives deferred environment arbitration")
	if not events.is_empty():
		assert_true(events[0].world_pos.is_equal_approx(Vector3(2, 10, 0)), "Deferred contact emits from occurrence position")
		assert_eq(events[0].physics_tick, observed_tick, "Deferred contact retains occurrence tick")
	var wave_target := TrackEntityFactory.create_crate(Vector3(200, 10, 0))
	root.add_child(wave_target)
	wave_target.freeze = true
	wave_target.set_meta("entity_id", "deferred:wave")
	origin.physics_tick = observed_tick
	origin.target_position_snapshot = Vector3(12, 10, 0)
	ball.notify_derived_impact(wave_target, Vector3(3, 0, 0), origin)
	assert_true(events.back().world_pos.is_equal_approx(Vector3(12, 10, 0)), "Derived wave uses captured target position")
	assert_eq(events.back().physics_tick, observed_tick, "Derived wave retains occurrence tick")
	var barrel := TrackEntityFactory.create_explosive_barrel(Vector3(300, 10, 0))
	root.add_child(barrel)
	var blasts: Array = []
	barrel.barrel_exploded.connect(func(ctx, _source): blasts.append(ctx))
	barrel.detonate(origin)
	assert_true(blasts[0].world_pos.is_equal_approx(Vector3(12, 10, 0)), "Deferred barrel explosion keeps captured target origin")
	root.queue_free()
	await scene_tree.process_frame

func _test_derived_target_eligibility() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	ball.position = Vector3(1000, 1000, 1000)
	var events: Array = []
	ball.normalized_event.connect(func(ctx): events.append(ctx))
	var origin := ball.make_event_context()
	origin.owner = weakref(ball)
	origin.root_speed = 10.0
	origin.root_event_id = "fixture:derived-eligibility"
	for detonated in [false, true]:
		var barrel := TrackEntityFactory.create_explosive_barrel(Vector3(10, 10, 0))
		root.add_child(barrel)
		barrel.set_meta("entity_id", "eligibility:barrel:%s" % detonated)
		if detonated:
			barrel.detonate()
		ball.notify_derived_impact(barrel, Vector3(3, 0, 0), origin)
	assert_eq(events.size(), 0, "Barrels and empty husks never award derived smash")
	var prop := RigidBody3D.new()
	root.add_child(prop)
	ball.notify_derived_impact(prop, Vector3(3, 0, 0), origin)
	assert_eq(events.size(), 0, "Unclassified bodies cannot become reward targets through debris")
	var crate := TrackEntityFactory.create_crate(Vector3(20, 10, 0))
	root.add_child(crate)
	ball.notify_derived_impact(crate, Vector3(3, 0, 0), origin)
	assert_eq(events.size(), 1, "Eligible movable still awards exactly one derived smash")
	root.queue_free()
	await scene_tree.process_frame
