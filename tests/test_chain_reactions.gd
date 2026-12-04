extends TestBase

const FUSE_DELAY := 0.65
const MONSTER_ID := "fixture:burst"


func run() -> void:
	test_fuse_consumes_once()
	await test_contact_and_timeout_detonate_once()
	await test_floor_rail_player_do_not_detonate()
	await test_original_contact_does_not_spend_fuse()
	await test_environment_chain_has_no_player_reward()
	await test_pause_retry_and_stream_recycle()
	await test_race_clock_and_next_level()


func test_fuse_consumes_once() -> void:
	var fuse := FuseState.new()
	var ctx := PhysicsEventContext.new()
	assert_false(fuse.try_detonate(), "An unarmed fuse cannot detonate")
	assert_true(fuse.arm(ctx, FUSE_DELAY), "First displacement arms the fuse")
	assert_false(fuse.advance(0.25), "The first fraction of a fuse does not expire")
	assert_false(fuse.arm(ctx, FUSE_DELAY), "Repeated displacement does not reset the clock")
	assert_true(fuse.advance(0.40), "The original deadline remains in effect")
	assert_true(fuse.advance(0.0), "Observing the deadline does not consume eligibility")
	assert_true(fuse.try_detonate(), "One of contact or timeout can consume eligibility")
	assert_false(fuse.try_detonate(), "The other cause cannot consume it again")
	assert_false(fuse.arm(ctx, FUSE_DELAY), "A spent fuse cannot be rearmed")


func test_contact_and_timeout_detonate_once() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var monster := _spawn_burst(world, Vector3(30, 12, 0))
	var target := ContactProbe.new()
	target.configure_tier("medium")
	target.target_body = monster
	target.set_meta("entity_id", "fixture:crate")
	world.track_generator._spawn_entity(target)
	target.global_position = Vector3(33.3, 12, 0.48)
	target.gravity_scale = 0.0
	var barrel := TrackEntityFactory.create_explosive_barrel(Vector3.ZERO)
	world.track_generator._spawn_entity(barrel)
	barrel.global_position = Vector3(33.2, 12, 3.1)
	barrel.gravity_scale = 0.0
	var blasts: Array[PhysicsEventContext] = []
	var boosts: Array[Dictionary] = []
	var direct_rewards: Array[PhysicsEventContext] = []
	ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): boosts.append(receipt))
	ball.normalized_event.connect(func(ctx):
		if ctx.entity_id == MONSTER_ID:
			direct_rewards.append(ctx))
	_place_ball(ball, Vector3(27, 12, 0))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(25):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "The ball lands a real knockdown")
	monster.gravity_scale = 0.0
	assert_gt(monster.linear_velocity.x, 2.0, "The solver gives the monster forward motion")
	assert_approx(monster.linear_velocity.z, 0.0, 0.08, "Knockdown does not aim at the off-axis target")
	_place_ball(ball, Vector3(32, 12, -3.1))
	for frame in range(35):
		await scene_tree.physics_frame
		if target.contact_tick >= 0:
			break
		assert_approx(monster.linear_velocity.z, 0.0, 0.08, "In-flight velocity is not steered at the target")
	assert_gt(target.contact_tick, -1, "An independent Jolt direct-state probe saw the qualifying contact")
	# Deliver the full elapsed fuse interval on the same step as the contact fact.
	_advance(world, FUSE_DELAY)
	var count := blasts.size()
	assert_eq(count, 1, "Native target impact plus same-step timeout produce one explosion")
	assert_eq(direct_rewards.size(), 1, "Direct knockdown goes through the existing smash gate once")
	if count == 1:
		assert_eq(blasts[0].physics_tick, target.contact_tick, "The blast retains the solver contact tick")
		assert_lt(blasts[0].world_pos.distance_to(target.contact_world), 0.15, "Explosion starts at the native contact")
		assert_gt(blasts[0].world_pos.distance_to(target.monster_center), 0.40, "Explosion is not centered on the moving monster")
		assert_gt(blasts[0].world_pos.distance_to(ball.global_position), 2.0, "Explosion is not centered on the player")
		assert_lt(blasts[0].world_pos.distance_to(ball.global_position), blasts[0].wave_radius, "The player is inside the natural blast radius")
		assert_eq(blasts[0].source_kind, "derived", "Direct knockdown owns the natural blast as a derived effect")
		if not direct_rewards.is_empty():
			assert_eq(blasts[0].root_event_id, direct_rewards[0].root_event_id, "The blast retains the knockdown's player root")
	assert_false(barrel.is_detonated, "A natural burst does not invoke a nearby barrel's boost facility")
	await scene_tree.physics_frame
	assert_gt(barrel.linear_velocity.length(), 0.1, "The burst still physically clears a nearby barrel")
	_advance(world, 1.0)
	assert_eq(blasts.size(), 1, "The original monster never explodes again")
	assert_false(boosts.any(func(receipt): return receipt.get("applied_delta_v", 0.0) > 0.0), "Burst waves do not apply barrel-style player boost")
	await _clean_up(world)


func test_floor_rail_player_do_not_detonate() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var monster := _spawn_burst(world, Vector3(30, 12, 0))
	var floor_body := _static_box(world, Vector3(32, 11.06, 0), Vector3(14, 0.6, 8))
	var rail := _static_box(world, Vector3(30, 12, 0.98), Vector3(14, 3, 0.6))
	rail.add_to_group("track_rail")
	var blasts: Array[PhysicsEventContext] = []
	ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	_place_ball(ball, Vector3(27, 12, 0))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3(18, 0, 0.0)
	var seen: Dictionary = {}
	for frame in range(28):
		await scene_tree.physics_frame
		for body in monster.get_colliding_bodies():
			seen[body] = true
		_advance(world, 1.0 / 60.0)
	assert_true(seen.has(floor_body), "Jolt reports floor contact")
	assert_true(seen.has(rail), "Jolt reports rail contact")
	assert_true(seen.has(ball), "Jolt reports player contact")
	assert_true(monster.is_dislodged, "Player impact arms the monster")
	assert_eq(blasts.size(), 0, "Floor, rail and player never cause contact detonation")
	var timeout_position := monster.global_position
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 1, "An otherwise untriggered fuse detonates at timeout")
	if not blasts.is_empty():
		assert_approx(blasts[0].world_pos.distance_to(timeout_position), 0.0, 0.01, "Timeout detonates at the current monster position")
	await _clean_up(world)


func test_original_contact_does_not_spend_fuse() -> void:
	var world := _make_world()
	var ball := world.player_ball
	_place_ball(ball, Vector3(70, 12, 0))
	var monster := _spawn_burst(world, Vector3(30, 12, 0))
	var ram := ContactProbe.new()
	ram.configure_tier("medium")
	ram.target_body = monster
	world.track_generator._spawn_entity(ram)
	ram.global_position = Vector3(27.5, 12, 0)
	ram.gravity_scale = 0.0
	ram.mass = 20.0
	ram.constant_force = Vector3.RIGHT * 220.0
	ram.physics_material_override.bounce = 0.0
	monster.physics_material_override.bounce = 0.0
	var blasts: Array[PhysicsEventContext] = []
	ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	await scene_tree.physics_frame
	ram.linear_velocity = Vector3.RIGHT * 8.0
	for frame in range(20):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "An environmental crate's solver impulse can arm the fuse")
	monster.gravity_scale = 0.0
	for frame in range(6):
		await scene_tree.physics_frame
		_advance(world, 1.0 / 60.0)
	assert_gt(ram.contact_ticks, 1, "Jolt reports continued impulse from the original ram contact")
	assert_eq(blasts.size(), 0, "The knockdown's own obstacle contact cannot immediately explode")
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 1, "The same fuse can expire once instead")
	await _clean_up(world)


func test_environment_chain_has_no_player_reward() -> void:
	var world := _make_world()
	var ball := world.player_ball
	_place_ball(ball, Vector3(70, 12, 0))
	var monster := _spawn_burst(world, Vector3(30, 12, 0))
	var follower := _spawn_burst(world, Vector3(30, 12, 3.0), "fixture:follower")
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(3.2, 4, 2), "cross_right", 90.0)
	world.add_child(wind)
	wind.global_position = monster.global_position
	var blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	for frame in range(20):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "Real wind force can knock down a patrol without player contact")
	var elapsed_position := monster.global_position
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 1, "An environmental knockdown still explodes")
	assert_true(follower.is_dislodged, "An environmental blast physically knocks down another burst monster")
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 2, "The second monster can independently detonate naturally")
	for ctx in blasts:
		assert_true(ctx.owner == null and ctx.source_kind == "environment", "Environment remains the source throughout the chain")
	if not blasts.is_empty():
		assert_approx(blasts[0].world_pos.distance_to(elapsed_position), 0.0, 0.01, "Environment timeout uses the actual body position")
	assert_eq(rewards.size(), 0, "Environment cannot award player events")
	await _clean_up(world)


func test_pause_retry_and_stream_recycle() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var monster := _spawn_burst(world, Vector3(30, 14, 0), MONSTER_ID, {
		"patrol_axis": Vector3.FORWARD, "patrol_half_range": 0.12, "initial_direction": -1.0,
	})
	_place_ball(ball, Vector3(70, 12, 0))
	var initial := monster.position
	for frame in range(6):
		await scene_tree.physics_frame
	var edge := monster.position
	assert_approx(edge.x, initial.x, 0.002, "Patrol follows its configured track-local axis")
	assert_gt(edge.z, initial.z + 0.10, "Patrol direction and range are read from the spec")
	world.request_pause()
	for frame in range(20):
		await scene_tree.physics_frame
	assert_approx(monster.position.distance_to(edge), 0.0, 0.002, "Pause freezes patrol and its turn warning")
	world.resume_from_pause()
	for frame in range(5):
		await scene_tree.physics_frame
	assert_approx(monster.position.distance_to(edge), 0.0, 0.002, "The remaining telegraph still delays the reversal")
	for frame in range(12):
		await scene_tree.physics_frame
	assert_lt(monster.position.z, edge.z - 0.02, "The monster reverses after the warning")

	var blasts: Array[PhysicsEventContext] = []
	ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(4, 4, 4), "cross_right", 90.0)
	world.track_generator._spawn_entity(wind)
	wind.global_position = monster.global_position
	for frame in range(20):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "Lifecycle fixture has an active fuse")
	world.set_physics_process(true)
	world.request_pause()
	for frame in range(45):
		await scene_tree.physics_frame
	assert_eq(blasts.size(), 0, "Paused physics cannot spend a fuse")
	world.resume_from_pause()
	world.set_physics_process(false)
	_advance(world, 0.1)
	assert_eq(blasts.size(), 0, "Resuming does not spend the paused duration")
	world.request_pause()
	world.retry_current_level()
	assert_false(is_instance_valid(monster), "Retry frees old bodies")
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 0, "Retry clears old fuses")

	monster = _spawn_burst(world, Vector3(30, 12, 0))
	var track := world.track_generator
	monster.set_meta("chunk_index", track.active_chunks[0].get_meta("chunk_index"))
	wind = TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(4, 4, 4), "cross_right", 90.0)
	track._spawn_entity(wind)
	wind.global_position = monster.global_position
	for frame in range(20):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "Streaming fixture has an active fuse")
	var beyond_window := track.total_length + 100.0
	track.update_window(beyond_window, beyond_window)
	assert_false(is_instance_valid(monster), "Streaming recycles the armed body")
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 0, "A recycled weak source cannot leave a ghost blast")
	await _clean_up(world)


func test_race_clock_and_next_level() -> void:
	var world := _make_world()
	var start := Vector3(30, 12, 0)
	_spawn_burst(world, start)
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(4, 4, 4), "cross_right", 90.0)
	world.track_generator._spawn_entity(wind)
	wind.global_position = start
	var blasts: Array[PhysicsEventContext] = []
	world.player_ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	world.set_physics_process(true)
	for frame in range(60):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_eq(blasts.size(), 1, "The normal race physics clock drives the fuse and the wave queue")

	var next := _spawn_burst(world, start, "fixture:next")
	for frame in range(20):
		await scene_tree.physics_frame
		if next.is_dislodged:
			break
	assert_true(next.is_dislodged, "Fixture has an armed fuse before changing levels")
	world._start_level(2)
	assert_false(is_instance_valid(next), "Changing levels frees the original source")
	for frame in range(45):
		await scene_tree.physics_frame
	assert_eq(blasts.size(), 1, "Changing levels does not carry over an old fuse")
	await _clean_up(world)


func _make_world() -> GameWorld3D:
	var world := GameWorld3D.new()
	scene_tree.root.add_child(world)
	world.restart_run(1001)
	# Native bodies keep stepping; the fixture explicitly advances the gameplay clock.
	world.set_physics_process(false)
	return world


func _spawn_burst(world: GameWorld3D, at: Vector3, id: String = MONSTER_ID, overrides: Dictionary = {}) -> ChainMonster:
	var local := world.track_generator.world_to_track_local(at)
	var spec := {"variant": "burst", "patrol_origin": local, "patrol_half_range": 0.0}
	spec.merge(overrides, true)
	var monster := TrackEntityFactory.create_chain_monster(local, spec)
	monster.set_meta("entity_id", id)
	world.track_generator._spawn_entity(monster)
	return monster


func _advance(world: GameWorld3D, delta: float) -> void:
	world.track_generator.chain_reaction_controller.advance(delta)
	world.player_ball.resolve_effects()


func _place_ball(ball: PlayerBall3D, at: Vector3) -> void:
	ball.gravity_scale = 0.0
	ball.global_position = at
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO


func _static_box(parent: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	parent.add_child(body)
	body.global_position = at
	return body


func _clean_up(world: GameWorld3D) -> void:
	world.queue_free()
	await scene_tree.process_frame


class ContactProbe extends CrateObstacle:
	var target_body: RigidBody3D
	var contact_tick := -1
	var contact_ticks := 0
	var contact_world := Vector3.ZERO
	var monster_center := Vector3.ZERO

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		super._integrate_forces(state)
		for i in range(state.get_contact_count()):
			if state.get_contact_collider_object(i) == target_body and state.get_contact_impulse(i).length_squared() > 0.000001:
				contact_ticks += 1
				if contact_tick < 0:
					contact_tick = Engine.get_physics_frames()
					contact_world = state.get_contact_collider_position(i)
					monster_center = target_body.global_position
				break
