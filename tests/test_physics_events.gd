extends TestBase

func run() -> void:
	var script = load("res://src/core/physics_event_gate.gd")
	assert_true(script != null, "One event gate owns physical reward eligibility")
	if script == null:
		return
	await _test_real_jolt_boundary()
	await _test_environment_collision_ownership()
	var gate = script.new()
	var contest := PhysicsEventContext.new()
	contest.kind = "movable"
	contest.entity_id = "same-frame-contest"
	contest.target_delta_v = 2.0
	contest.physics_tick = Engine.get_physics_frames()
	gate.mark_environment_displacement(contest.entity_id)
	assert_eq(gate.observe_contact(contest).size(), 1, "Direct contact wins same-frame environment ordering")
	gate.begin_level()
	var ctx := PhysicsEventContext.new()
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
	ball.notify_derived_impact(target, Vector3(5, 0, 0), 0)
	assert_eq(rewards.size(), 0, "Later player-owned force cannot farm environment-displaced target")
	root.queue_free()
	await scene_tree.process_frame
