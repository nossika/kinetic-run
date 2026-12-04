extends TestBase

const FUSE_DELAY := 0.65
const MONSTER_ID := "fixture:burst"


func run() -> void:
	await test_encounter_fixture_restarts_initial_state()
	await test_encounter_start_phase_is_consistent()
	await test_encounter_counts_only_burst_caused_smashes()
	await test_temporary_slime_removal_releases_slowdown()
	await test_patrol_slime_is_bounded_and_stops_on_knockdown()
	test_fuse_consumes_once()
	await test_fuse_arms_on_common_physics_clock()
	await test_contact_and_timeout_detonate_once()
	await test_floor_rail_player_do_not_detonate()
	await test_original_contact_does_not_spend_fuse()
	await test_environment_chain_has_no_player_reward()
	await test_burst_barrel_ownership()
	await test_burst_barrel_ownership(true)
	await test_burst_barrel_ownership(false, true)
	await test_burst_barrel_ownership(false, false, true)
	await test_wind_knockdown_hits_barrel()
	await test_wind_driven_barrel_clears_without_boost()
	await test_wind_driven_barrel_clears_without_boost(true)
	await test_wind_obstacle_relays_to_barrel(false)
	await test_wind_obstacle_relays_to_barrel(true)
	await test_player_debris_takes_over_marked_monster()
	await test_same_step_environment_knockdown_hits_barrel()
	await test_same_step_knockdown_reaches_passive_player()
	await test_same_step_barrel_relay(false)
	await test_same_step_barrel_relay(true)
	await test_barrel_settlement_uses_solver_speed(false)
	await test_barrel_settlement_uses_solver_speed(true)
	await test_barrel_settlement_freezes_provenance(false)
	await test_barrel_settlement_freezes_provenance(true)
	await test_barrel_settlement_freezes_provenance(false, "wave")
	await test_barrel_settlement_freezes_provenance(true, "wave")
	await test_barrel_settlement_freezes_provenance(false, "abyss")
	await test_barrel_settlement_freezes_provenance(true, "abyss")
	await test_barrel_wave_candidates_prefer_player(false)
	await test_barrel_wave_candidates_prefer_player(true)
	await test_native_barrel_wave_starts_next_round(false)
	await test_native_barrel_wave_starts_next_round(true)
	await test_native_barrel_wave_starts_next_round(false, true)
	await test_native_barrel_wave_starts_next_round(true, true)
	for native_first in [false, true]:
		await test_native_barrel_wave_phase(native_first, false)
		await test_native_barrel_wave_phase(native_first, true)
	for source_kind in ["crate", "monster"]:
		await test_mixed_abyss_contact_keeps_root(source_kind, false)
		await test_mixed_abyss_contact_keeps_root(source_kind, true)
	await test_late_abyss_barrel_wave_in_race_loop()
	await test_direct_player_keeps_barrel_boost()
	await test_unowned_barrel_only_clears()
	await test_unsampled_environment_relay_only_clears()
	await test_passive_ball_relay_only_clears()
	await test_passive_ball_relay_only_clears(true)
	await test_passive_ball_revokes_crate_root()
	await test_same_step_passive_ball_revokes_crate_root(true)
	await test_same_step_passive_ball_revokes_crate_root(false)
	await test_airborne_contact_provenance(true)
	await test_airborne_contact_provenance(true, true)
	await test_airborne_contact_provenance(false)
	await test_airborne_contact_provenance(false, true)
	await test_bumper_provenance(true)
	await test_bumper_provenance(false)
	await test_platform_exit_provenance(true)
	await test_platform_exit_provenance(false)
	await test_platform_exit_provenance(false, true)
	await test_corner_exit_provenance(true)
	await test_corner_exit_provenance(false)
	await test_corner_crossing_samples()
	await test_lingering_support_preserves_exit_provenance()
	await test_passive_approach_components()
	await test_monster_wave_speed_clip()
	await test_landing_provenance(true)
	await test_landing_provenance(false)
	await test_passive_rail_rebound_does_not_claim_crate()
	await test_unsampled_relay_revokes_stale_root()
	await test_barrel_wave_speed_budget("single")
	await test_barrel_wave_speed_budget("burst_stack")
	await test_barrel_wave_speed_budget("blast_then_burst")
	await test_barrel_wave_speed_budget("burst_then_blast")
	await test_passive_ball_knocks_down_monster()
	await test_opposed_debris_keeps_player_root()
	await test_environment_barrel_hits_passive_player()
	await test_environment_barrel_crate_reaches_passive_player(false)
	await test_environment_barrel_crate_reaches_passive_player(true)
	await test_active_player_hits_environment_marked_crate()
	await test_historical_environment_crate_relay(true)
	await test_historical_environment_crate_relay(false)
	await test_historical_environment_crate_relay(true, "wave")
	await test_historical_environment_crate_relay(true, "collision")
	await test_historical_environment_crate_relay(true, "relay")
	await test_historical_environment_crate_relay(true, "", true)
	await test_historical_environment_crate_relay(true, "", true, true)
	await test_player_owned_debris_keeps_barrel_boost()
	await test_player_owned_debris_keeps_barrel_boost(true)
	await test_player_debris_and_side_contact_on_marked_barrel()
	await test_player_debris_and_side_contact_on_marked_barrel(true)
	await test_burst_clears_during_rescue()
	await test_queued_burst_cancels_when_recycled()
	await test_pause_retry_and_stream_recycle()
	await test_race_clock_and_next_level()
	await test_seeded_chain_monster_patrol()


func test_fuse_consumes_once() -> void:
	var fuse := FuseState.new()
	var ctx := PhysicsEventContext.new()
	ctx.physics_tick = 42
	assert_false(fuse.try_detonate(), "An unarmed fuse cannot detonate")
	assert_true(fuse.arm(ctx, FUSE_DELAY), "First displacement arms the fuse")
	if "context" in fuse:
		fuse.set("context", null)
	ctx.physics_tick = 50
	fuse.copy_origin().physics_tick = 60
	assert_eq(fuse.armed_tick(), 42, "Neither caller context nor returned context can mutate the armed snapshot")
	assert_false(fuse.advance(0.25), "The first fraction of a fuse does not expire")
	assert_false(fuse.arm(ctx, FUSE_DELAY), "Repeated displacement does not reset the clock")
	assert_true(fuse.advance(0.40), "The original deadline remains in effect")
	assert_true(fuse.advance(0.0), "Observing the deadline does not consume eligibility")
	assert_true(fuse.try_detonate(), "One of contact or timeout can consume eligibility")
	assert_false(fuse.try_detonate(), "The other cause cannot consume it again")
	assert_false(fuse.arm(ctx, FUSE_DELAY), "A spent fuse cannot be rearmed")


func test_fuse_arms_on_common_physics_clock() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var direct := _spawn_burst(world, Vector3(30, 12, 0), "fixture:clock-player")
	var environmental := _spawn_burst(world, Vector3(50, 12, 0), "fixture:clock-environment")
	_place_ball(ball, direct.global_position + Vector3.LEFT * 1.65)
	var ram := ContactProbe.new()
	ram.target_body = environmental
	world.track_generator._spawn_entity(ram)
	ram.global_position = environmental.global_position + Vector3.LEFT * 1.65
	ram.gravity_scale = 0.0
	ram.mass = 10.0
	var detonations: Dictionary = {}
	var controller := world.track_generator.chain_reaction_controller
	controller.detonated.connect(func(ctx, source): detonations[source] = ctx)
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3.RIGHT * 18.0
	ram.linear_velocity = Vector3.RIGHT * 18.0
	var armed_frame := -1
	for _frame in range(10):
		await scene_tree.physics_frame
		# Match GameWorld: flush the player's contacts, then advance before the monster callbacks.
		ball._flush_pending_contact_events()
		if direct.is_dislodged and armed_frame < 0:
			armed_frame = Engine.get_physics_frames()
			assert_eq(ram.contact_tick, armed_frame, "Jolt samples both knockdowns on the same step")
			assert_false(environmental.is_dislodged, "The environment confirmation runs after the world clock")
		controller.advance(1.0 / 60.0)
		if armed_frame >= 0:
			break
	assert_gt(armed_frame, -1, "The player knockdown physically arms its fuse")
	await scene_tree.physics_frame
	assert_true(environmental.is_dislodged, "The same-step environmental contact also arms a fuse")
	assert_true(PhysicsEventGate.has_player_owner(direct.fuse.copy_origin()), "The direct fixture really uses the player path")
	assert_false(PhysicsEventGate.has_player_owner(environmental.fuse.copy_origin()), "The ram fixture really uses the environment path")
	ram.queue_free()
	direct.gravity_scale = 0.0
	environmental.gravity_scale = 0.0
	var steps := roundi(FUSE_DELAY * 60.0)
	for step in range(1, steps + 1):
		controller.advance(1.0 / 60.0)
		if step < steps:
			assert_eq(detonations.size(), 0, "Neither fuse may expire before the full interval (step %d)" % step)
			await scene_tree.physics_frame
	assert_eq(detonations.size(), 2, "Both fuses expire on the same physics step")
	for source in [direct, environmental]:
		if detonations.has(source):
			assert_eq(detonations[source].physics_tick, armed_frame + steps, "Timeout timing is independent of callback order")
	await _clean_up(world)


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
	await scene_tree.physics_frame
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 2, "The second monster can independently detonate naturally")
	for ctx in blasts:
		assert_true(ctx.owner == null and ctx.source_kind == "environment", "Environment remains the source throughout the chain")
	if not blasts.is_empty():
		assert_approx(blasts[0].world_pos.distance_to(elapsed_position), 0.0, 0.01, "Environment timeout uses the actual body position")
	assert_eq(rewards.size(), 0, "Environment cannot award player events")
	await _clean_up(world)


func test_burst_barrel_ownership(second_is_barrel: bool = false, stale_crate_owner: bool = false, crate_relay: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	# Resolve explicitly so player support does not restore gravity on the sloped track.
	ball.set_physics_process(false)
	var start := Vector3(30, 12, 0)
	_place_ball(ball, start + Vector3(5.5 if crate_relay else 3.0, 0, -3.2))
	var monster := _spawn_burst(world, start)
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(3, 4, 2), "cross_right", 90.0)
	world.track_generator._spawn_entity(wind)
	wind.global_position = start
	for frame in range(20):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "Real wind arms the source for the barrel regression")
	wind.monitoring = false
	var origin := monster.global_position
	var barrel := TrackEntityFactory.create_explosive_barrel(Vector3.ZERO)
	world.track_generator._spawn_entity(barrel)
	barrel.global_position = origin + Vector3.RIGHT * 2.4
	barrel.gravity_scale = 0.0
	var blocker: RigidBody3D
	if second_is_barrel:
		blocker = TrackEntityFactory.create_explosive_barrel(Vector3.ZERO)
	else:
		blocker = TrackEntityFactory.create_crate(Vector3.ZERO, "light" if crate_relay else "medium")
	world.track_generator._spawn_entity(blocker)
	blocker.global_position = origin + Vector3.RIGHT * 5.3
	blocker.gravity_scale = 0.0
	var last_barrel: ExplosiveBarrel
	if crate_relay:
		last_barrel = TrackEntityFactory.create_explosive_barrel(Vector3.ZERO)
		world.track_generator._spawn_entity(last_barrel)
		last_barrel.global_position = origin + Vector3.RIGHT * 27.0
		last_barrel.gravity_scale = 0.0
		barrel.add_collision_exception_with(last_barrel)
		last_barrel.add_collision_exception_with(barrel)
	if stale_crate_owner:
		var old_root := ball.make_event_context()
		old_root.root_event_id = "fixture:stale-crate"
		ball.claim_entity_motion(blocker, old_root)
	var native_hits: Array[Node] = []
	var barrel_blasts: Array[PhysicsEventContext] = []
	var second_blasts: Array[PhysicsEventContext] = []
	var relay_hits: Array[Node] = []
	var rewards: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.body_entered.connect(func(body): native_hits.append(body))
	barrel.barrel_exploded.connect(func(ctx, _body): barrel_blasts.append(ctx))
	if second_is_barrel:
		(blocker as ExplosiveBarrel).barrel_exploded.connect(func(ctx, _body): second_blasts.append(ctx))
	if crate_relay:
		last_barrel.body_entered.connect(func(body): relay_hits.append(body))
		last_barrel.barrel_exploded.connect(func(ctx, _body): second_blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	_advance(world, FUSE_DELAY)
	assert_false(barrel.is_detonated, "The natural burst pushes the live barrel without detonating it directly")
	await scene_tree.physics_frame
	assert_gt(barrel.linear_velocity.x, 3.0, "The natural burst gives the barrel real motion toward the second entity")
	if crate_relay:
		var before_pause := barrel.global_position
		world.request_pause()
		for frame in range(130):
			await scene_tree.physics_frame
		assert_approx(barrel.global_position.distance_to(before_pause), 0.0, 0.01, "Pausing freezes the moving barrel and its motion provenance")
		world.resume_from_pause()
	for frame in range(35):
		await scene_tree.physics_frame
		if barrel.is_detonated:
			break
		if stale_crate_owner and not native_hits.has(blocker):
			assert_approx(blocker.linear_velocity.length(), 0.0, 0.1, "The old player-owned crate is stationary before impact")
	assert_true(native_hits.has(blocker), "Jolt reports the moving barrel striking the second entity")
	assert_eq(barrel_blasts.size(), 1, "The physical strike still detonates the barrel")
	if not barrel_blasts.is_empty():
		assert_lt(ball.global_position.distance_to(barrel_blasts[0].world_pos), ExplosiveBarrel.BLAST_RADIUS, "The player stands within barrel boost range")
		assert_eq(barrel_blasts[0].source_kind, "environment", "The barrel inherits the burst's environmental origin")
		assert_true(barrel_blasts[0].owner == null, "The moving environmental barrel cannot borrow the target's old player root")
	if crate_relay:
		assert_gt(blocker.linear_velocity.x, 3.0, "The first barrel transfers actual momentum to the relay crate")
		blocker.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		blocker.linear_damp = 0.0
		_place_ball(ball, last_barrel.global_position + Vector3(0, 0, -3.2))
		# Leave the first barrel wave queued so only the native contact can set off the last barrel.
		var relay_steps := 0
		for frame in range(360):
			await scene_tree.physics_frame
			relay_steps += 1
			if last_barrel.is_detonated:
				break
		assert_gt(relay_steps, 120, "A long-running moving crate retains the same physical cause")
		assert_true(relay_hits.has(blocker), "Jolt reports the crate striking the second barrel")
		assert_eq(second_blasts.size(), 1, "The second barrel detonates before any pending barrel wave resolves")
		if not second_blasts.is_empty():
			assert_lt(ball.global_position.distance_to(second_blasts[0].world_pos), ExplosiveBarrel.BLAST_RADIUS, "The player is also in range of the second barrel")
			assert_true(second_blasts[0].source_kind == "environment" and second_blasts[0].owner == null, "The second barrel inherits environmental motion through the crate")
	ball.resolve_effects()
	if second_is_barrel:
		assert_eq(second_blasts.size(), 1, "The other barrel also detonates after impact")
		if not second_blasts.is_empty():
			assert_eq(second_blasts[0].source_kind, "environment", "The struck barrel inherits environmental motion from the first")
	assert_eq(rewards.size(), 0, "The environmental barrel chain grants no player rewards")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "The environmental barrel chain grants no forward impulse")
	assert_approx(ball.linear_velocity.dot(-ball.get_track_basis().z), 0.0, 0.01, "The nearby player gains no forward speed")
	await _clean_up(world)


func test_player_owned_debris_keeps_barrel_boost(after_environment_push: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	_place_ball(ball, Vector3(30, 12, -3))
	var barrel := TrackEntityFactory.create_explosive_barrel(Vector3.ZERO)
	world.track_generator._spawn_entity(barrel)
	barrel.global_position = Vector3(30, 12, 0)
	barrel.gravity_scale = 0.0
	var debris := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(debris)
	debris.global_position = Vector3(27.5, 12, 0)
	debris.gravity_scale = 0.0
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	if after_environment_push:
		var environmental := PhysicsEventContext.new()
		environmental.clear_player_ownership()
		barrel.apply_burst_push(environmental, Vector3.RIGHT * 0.25)
		assert_true(PhysicsEventGate.has_environment_motion(barrel), "A light environment wave leaves an active barrel marker")
	var origin := ball.make_event_context()
	origin.root_event_id = "fixture:owned-debris"
	ball.claim_entity_motion(debris, origin)
	debris.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(20):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_eq(blasts.size(), 1, "Real player-owned debris detonates the barrel once")
	if not blasts.is_empty():
		assert_eq(blasts[0].root_event_id, origin.root_event_id, "The barrel retains the player's root")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 1, "Player-owned barrel blast still boosts exactly once")
	await _clean_up(world)


func test_player_debris_and_side_contact_on_marked_barrel(with_side_impulse: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3.FORWARD * 3.2)
	var barrel := MultiContactBarrelProbe.new()
	world.track_generator._spawn_entity(barrel)
	barrel.global_position = center
	barrel.gravity_scale = 0.0
	var debris := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	var side := TrackEntityFactory.create_crate(Vector3.ZERO)
	for body in [debris, side]:
		world.track_generator._spawn_entity(body)
		body.gravity_scale = 0.0
	debris.global_position = center + Vector3.LEFT * 2.5
	side.global_position = center + Vector3.BACK * (1.065 if with_side_impulse else 0.995)
	side.add_collision_exception_with(debris)
	debris.add_collision_exception_with(side)
	barrel.side = side
	barrel.debris = debris
	var overlaps: Array[Node] = []
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.body_entered.connect(func(body): overlaps.append(body))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	barrel.apply_burst_push(environmental, Vector3.RIGHT * 0.015)
	PhysicsEventGate.record_environment_motion(side)
	var root := ball.make_event_context()
	root.speed = 18.0
	root.root_event_id = "fixture:barrel-with-side-contact"
	ball.claim_entity_motion(debris, root)
	debris.linear_velocity = Vector3.RIGHT * 18.0
	if with_side_impulse:
		side.linear_velocity = Vector3.FORWARD * 0.95
	for frame in range(20):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_true(overlaps.has(side), "Jolt reports the side crate touching the barrel")
	assert_gt(barrel.debris_tick, -1, "The incoming player debris transfers a real impulse")
	var side_impulse := float(barrel.side_impulses.get(barrel.debris_tick, 0.0))
	if with_side_impulse:
		assert_gt(side_impulse, 0.001, "Jolt reports a second real impact in the blast step")
	else:
		assert_approx(side_impulse, 0.0, 0.001, "The side overlap has no solver impulse in the blast step")
	assert_eq(blasts.size(), 1, "The three-body impact detonates once")
	if not blasts.is_empty():
		assert_eq(blasts[0].physics_tick, barrel.debris_tick, "The same solver step produces the blast")
		assert_eq(blasts[0].root_event_id, root.root_event_id, "The side crate cannot override the verified incoming debris root")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 1, "The three-body impact gives one legal player boost")
	await _clean_up(world)


func test_same_step_environment_knockdown_hits_barrel() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3(1.0, 0, -3.2))
	var barrel := _spawn_review_barrel(world, center + Vector3.RIGHT * 1.15)
	var ram := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(ram)
	ram.global_position = center + Vector3.LEFT * 1.23
	ram.gravity_scale = 0.0
	ram.mass = 8.0
	var monster := KnockdownProbe.new()
	world.track_generator._spawn_entity(monster)
	monster.global_position = center
	monster.configure({"patrol_origin": monster.position})
	monster.ram = ram
	monster.barrel = barrel
	var blasts: Array[PhysicsEventContext] = []
	var armed_at_blast: Array[bool] = []
	var rewards: Array[PhysicsEventContext] = []
	barrel.barrel_exploded.connect(func(ctx, _body):
		blasts.append(ctx)
		armed_at_blast.append(monster.is_dislodged))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	ram.apply_central_impulse(Vector3.RIGHT * 100.0)
	barrel.linear_velocity = Vector3.LEFT * 3.6
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	assert_true(monster.is_dislodged, "The unowned ram genuinely knocks down the monster")
	assert_gt(monster.ram_tick, -1, "Jolt reports the initial knockdown impulse")
	assert_eq(monster.barrel_tick, monster.ram_tick, "The knockdown and barrel receive impulse in the same step")
	assert_eq(armed_at_blast, [false], "The barrel settles before the monster's knockdown callback")
	if not blasts.is_empty():
		assert_eq(blasts[0].physics_tick, monster.ram_tick, "The barrel settles in the original step")
		assert_true(blasts[0].owner == null and blasts[0].source_kind == "environment", "A new same-step knockdown already conveys its environment origin")
	ball.resolve_effects()
	assert_eq(rewards.size(), 0, "Same-step knockdown gives no player reward")
	assert_approx(ball.linear_velocity.dot(-ball.get_track_basis().z), 0.0, 0.01, "Same-step knockdown gives no forward boost")
	await _clean_up(world)


func test_wind_knockdown_hits_barrel() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var start := Vector3(30, 12, 0)
	_place_ball(ball, start + Vector3(2.5, 0, -3.2))
	var monster := _spawn_burst(world, start)
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(4, 4, 2), "cross_right", 190.0)
	world.track_generator._spawn_entity(wind)
	wind.global_position = start
	var barrel := _spawn_review_barrel(world, start + Vector3.RIGHT * 1.8)
	var hits: Array[Node] = []
	var armed_on_impact: Array[bool] = []
	var blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	barrel.body_entered.connect(func(body):
		hits.append(body)
		if body == monster:
			armed_on_impact.append(monster.is_dislodged and not monster.is_detonated))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	for frame in range(34):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			monster.gravity_scale = 0.0
		if not blasts.is_empty():
			break
		_advance(world, 1.0 / 60.0)
	assert_eq(armed_on_impact, [true], "Real wind knocks down the monster before its fuse expires")
	assert_true(hits.has(monster), "The wind-driven monster actually strikes the live barrel")
	assert_eq(blasts.size(), 1, "The native impact explodes the barrel")
	if not blasts.is_empty():
		assert_eq(blasts[0].source_kind, "environment", "Wind knockdown is environmental motion before its natural burst")
		assert_lt(ball.global_position.distance_to(blasts[0].world_pos), ExplosiveBarrel.BLAST_RADIUS, "The barrel is close enough to boost the player")
	ball.resolve_effects()
	assert_eq(rewards.size(), 0, "Wind knockdown into a barrel gives no player reward")
	assert_approx(ball.linear_velocity.dot(-ball.get_track_basis().z), 0.0, 0.01, "Wind knockdown into a barrel gives no forward speed")
	await _clean_up(world)


func test_same_step_barrel_relay(reverse_insertion: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3(3.0, 0, -3.2))
	var monster := _spawn_burst(world, origin)
	assert_true(monster.on_ball_physical_impact(3.0), "Fixture arms an ownerless natural burst")
	await scene_tree.physics_frame
	var first := NativeBarrelProbe.new()
	var second := NativeBarrelProbe.new()
	var relay := RelayCrateProbe.new()
	var solver_order: Array[String] = []
	first.label = "first"
	second.label = "second"
	first.solver_order = solver_order
	second.solver_order = solver_order
	relay.solver_order = solver_order
	var bodies: Array[RigidBody3D] = [relay, first, second]
	if reverse_insertion:
		bodies.reverse()
	for body in bodies:
		world.track_generator._spawn_entity(body)
		body.gravity_scale = 0.0
	first.global_position = origin + Vector3.RIGHT * 1.422
	relay.global_position = origin + Vector3.RIGHT * 2.40
	second.global_position = origin + Vector3.RIGHT * 3.378
	relay.first = first
	relay.second = second
	var native_order: Array[String] = []
	var blasts: Array[PhysicsEventContext] = []
	var second_blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	first.body_entered.connect(func(body):
		if body == relay:
			native_order.append("first"))
	second.body_entered.connect(func(body):
		if body == relay:
			native_order.append("second"))
	first.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	second.barrel_exploded.connect(func(ctx, _body): second_blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	# Snapshot only the first barrel as a wave target: the crate and second barrel must use contact.
	world.track_generator.active_entities.erase(relay)
	world.track_generator.active_entities.erase(second)
	_advance(world, FUSE_DELAY)
	second.linear_velocity = Vector3.LEFT * 3.6
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	assert_gt(relay.first_tick, -1, "Jolt reports the initial barrel-to-crate impulse")
	assert_eq(relay.first_tick, relay.second_tick, "Both relay impulses occurred in the very same Jolt step")
	assert_eq(native_order.size(), 2, "Both barrels report native contact with the relay")
	assert_true(solver_order.has("relay") and solver_order.has("second"), "Both the relay and downstream barrel report solver contacts")
	var relay_before_second := solver_order.find("relay") < solver_order.find("second")
	assert_eq(relay_before_second, not reverse_insertion, "The downstream solver callback runs both before and after the relay")
	assert_eq(blasts.size(), 1, "The moving first barrel detonates by native contact")
	assert_eq(second_blasts.size(), 1, "The second barrel detonates without waiting for another collision")
	if not second_blasts.is_empty():
		assert_eq(second_blasts[0].physics_tick, relay.second_tick, "The downstream impact is settled in its original physics step")
		assert_true(second_blasts[0].source_kind == "environment" and second_blasts[0].owner == null, "Same-step relay retains environmental ownership")
	ball.resolve_effects()
	assert_eq(rewards.size(), 0, "Same-step environment relay grants no player rewards")
	assert_approx(ball.linear_velocity.dot(-ball.get_track_basis().z), 0.0, 0.01, "Same-step environment relay grants no forward speed")
	await _clean_up(world)


func test_barrel_settlement_uses_solver_speed(driver_first: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.FORWARD * 4.0)
	var driver := _spawn_review_barrel(world, origin)
	var neighbor := _spawn_review_barrel(world, origin + Vector3.RIGHT * 1.045)
	for body in [driver, neighbor]:
		body.set_physics_process(false)
		body.physics_material_override.bounce = 0.0
	var ram := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(ram)
	ram.gravity_scale = 0.0
	ram.global_position = origin + Vector3.BACK * 1.13
	ram.physics_material_override.bounce = 0.0
	await scene_tree.physics_frame
	# The neighbor only receives a gentle nudge. A separate hit qualifies the driver.
	neighbor.linear_velocity = Vector3.LEFT * 1.5
	ram.linear_velocity = Vector3.FORWARD * 4.1
	for _frame in range(8):
		await scene_tree.physics_frame
		if driver._native_impacts.has(ram.get_instance_id()) and neighbor._native_impacts.has(driver.get_instance_id()):
			break
	assert_eq(driver._native_impact_tick, Engine.get_physics_frames(), "The fixture settles the current Jolt step")
	assert_true(driver._native_impacts.has(ram.get_instance_id()), "Jolt samples the driver's harder hit")
	assert_true(neighbor._native_impacts.has(driver.get_instance_id()), "Jolt samples the gentle barrel contact in the same step")
	var gentle_impulse := Vector3.ZERO
	var gentle_speed := 0.0
	if neighbor._native_impacts.has(driver.get_instance_id()):
		gentle_impulse = neighbor._native_impacts[driver.get_instance_id()].impulse
		gentle_speed = PhysicsEventGate.rigid_impact_speed(neighbor, driver, gentle_impulse)
		assert_lt(gentle_speed, ExplosiveBarrel.RB_IMPACT_SPEED_THRESHOLD,
			"The neighbor's actual Jolt impact is below the gate")
	if driver_first:
		driver._flush_native_impacts()
		neighbor._flush_native_impacts()
	else:
		neighbor._flush_native_impacts()
		driver._flush_native_impacts()
	assert_true(driver.is_detonated, "The driver still detonates from the qualifying Jolt hit")
	assert_false(neighbor.is_detonated, "The driver's scripted launch is not a qualifying impact, regardless of settlement order")
	assert_approx(PhysicsEventGate.rigid_impact_speed(neighbor, driver, gentle_impulse), gentle_speed, 0.0001,
		"The same impact speed is observable after the launch rewrites the driver velocity")
	await _clean_up(world)


func test_barrel_settlement_freezes_provenance(source_first: bool, competitor: String = "") -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	if competitor == "abyss":
		origin = world.track_generator.track_local_to_world(Vector3(30, ExplosiveBarrel.ABYSS_LOCAL_Y - 0.1, 0))
	_place_ball(ball, origin + Vector3.FORWARD * 4.0)
	var source := _spawn_review_barrel(world, origin)
	var target := _spawn_review_barrel(world, origin + Vector3.RIGHT * 1.12)
	var blasts: Dictionary = {}
	var receipts: Array[Dictionary] = []
	var normalized: Array[PhysicsEventContext] = []
	var waves: Array[String] = []
	for barrel in [source, target]:
		barrel.set_physics_process(false)
		barrel.barrel_exploded.connect(func(ctx, body): blasts[body.get_instance_id()] = ctx)
		if competitor == "abyss":
			assert_lt(barrel.position.y, ExplosiveBarrel.ABYSS_LOCAL_Y, "Both barrels are ready for abyss recycling this step")
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): normalized.append(ctx))
	ball.effect_queue.wave_processed.connect(func(ctx): waves.append(ctx.entity_id))
	await scene_tree.physics_frame
	var root := ball.make_event_context()
	root.root_event_id = "fixture:incoming-barrel"
	ball.claim_entity_motion(source, root)
	source.linear_velocity = Vector3.RIGHT * 10.0
	for _frame in range(10):
		await scene_tree.physics_frame
		if source._native_impacts.has(target.get_instance_id()) and target._native_impacts.has(source.get_instance_id()):
			break
	assert_eq(source._native_impact_tick, Engine.get_physics_frames(), "The fixture settles the current Jolt step")
	assert_true(source._native_impacts.has(target.get_instance_id()) and target._native_impacts.has(source.get_instance_id()),
		"Both barrels report the same real Jolt contact")
	for body in [source, target]:
		var other := target if body == source else source
		var impact: Dictionary = body._native_impacts.get(other.get_instance_id(), {})
		if not impact.is_empty():
			assert_gt(PhysicsEventGate.rigid_impact_speed(body, other, impact.impulse), ExplosiveBarrel.RB_IMPACT_SPEED_THRESHOLD,
				"Both barrel impacts qualify before settlement")
	var falloff := clampf(1.0 - ball.global_position.distance_to(target.global_position) / (ExplosiveBarrel.BLAST_RADIUS * 1.25), 0.35, 1.0)
	if competitor == "wave":
		var unowned := PhysicsEventContext.new()
		unowned.clear_player_ownership()
		unowned.entity_id = "fixture:competing-wave"
		ball.effect_queue.enqueue_wave({"source_id": "barrel", "event_context": unowned,
			"position": target.global_position + Vector3.BACK * 2.0, "radius": 4.0, "impulse_ns": 30.0})
		if not source_first:
			ball.resolve_effects()
	for barrel in ([source, target] if source_first else [target, source]):
		if competitor == "abyss":
			barrel._physics_process(0.0)
		else:
			barrel._flush_native_impacts()
	assert_eq(blasts.size(), 2, "Both barrels detonate in either settlement order")
	if blasts.has(source.get_instance_id()) and blasts.has(target.get_instance_id()):
		assert_false(PhysicsEventGate.has_player_owner(blasts[source.get_instance_id()]), "The stationary target does not supply a reverse player root")
		assert_eq(blasts[target.get_instance_id()].root_event_id, root.root_event_id, "The incoming player root survives either settlement order")
		assert_true(PhysicsEventGate.has_player_owner(blasts[target.get_instance_id()]), "Only the downstream barrel has a valid player owner")
	ball.resolve_effects()
	var boosts := receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0)
	assert_eq(boosts.size(), 1, "The valid player root grants exactly one boost in either order")
	if boosts.size() == 1:
		assert_approx(boosts[0].applied_delta_v, ExplosiveBarrel.BALL_BLAST_IMPULSE_PER_KG * falloff, 0.001,
			"Either order applies the same downstream barrel boost")
	assert_eq(normalized.size(), 0, "The pair does not create an extra player smash")
	if competitor == "wave":
		assert_eq(waves.count("fixture:competing-wave"), 1, "The competing unowned wave is processed in the contact step")
	if competitor == "abyss":
		for barrel in [source, target]:
			assert_eq(waves.count(PhysicsEventGate.stable_id(barrel)), 1, "Each abyss barrel emits one clearing wave before it is recycled")
		await scene_tree.physics_frame
		assert_false(is_instance_valid(source) or is_instance_valid(target), "Both barrels are recycled after settling the step")
	await _clean_up(world)


func test_barrel_wave_candidates_prefer_player(player_first: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.FORWARD * 4.0)
	var barrel := _spawn_review_barrel(world, origin)
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	var environment := PhysicsEventContext.new()
	environment.clear_player_ownership()
	var player := ball.make_event_context()
	player.owner = weakref(ball)
	player.root_event_id = "fixture:incoming-wave"
	for ctx in ([player, environment] if player_first else [environment, player]):
		ball.effect_queue.enqueue_wave({"source_id": "barrel", "event_context": ctx,
			"position": origin + Vector3.BACK * 2.0, "radius": 4.0, "impulse_ns": 30.0})
	ball.resolve_effects()
	assert_eq(blasts.size(), 1, "Simultaneous ordinary waves detonate the barrel once")
	if blasts.size() == 1:
		assert_eq(blasts[0].root_event_id, player.root_event_id, "The confirmed wave root wins regardless of queue order")
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(),
		1, "Competing ordinary waves grant exactly one legal boost")
	await _clean_up(world)


func test_native_barrel_wave_starts_next_round(native_first: bool, next_round_relay: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3.FORWARD * 4.0)
	var native_barrel := _spawn_review_barrel(world, center)
	var wave_barrel := _spawn_review_barrel(world, center + Vector3.RIGHT * 4.0)
	var downstream: ExplosiveBarrel
	var downstream_blasts: Array[PhysicsEventContext] = []
	if next_round_relay:
		downstream = _spawn_review_barrel(world, center + Vector3(3.0, 0.0, -4.0))
		downstream.barrel_exploded.connect(func(ctx, _body): downstream_blasts.append(ctx))
	for body in [native_barrel, wave_barrel]:
		body.set_physics_process(false)
	var driver := _spawn_review_crate(world, center + Vector3.LEFT * 2.0)
	var blasts: Array[PhysicsEventContext] = []
	var boosts: Array[Dictionary] = []
	var order: Array[String] = []
	var native_id := PhysicsEventGate.stable_id(native_barrel)
	ball.effect_queue.wave_processed.connect(func(ctx): order.append("wave:" + ctx.entity_id))
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "barrel" and receipt.get("applied_delta_v", 0.0) > 0.0:
			boosts.append(receipt))
	wave_barrel.barrel_exploded.connect(func(ctx, _body):
		blasts.append(ctx)
		order.append("blast:round-target")
		if not next_round_relay:
			native_barrel.queue_free())
	await scene_tree.physics_frame
	var root := ball.make_event_context()
	root.root_event_id = "fixture:native-next-round"
	ball.claim_entity_motion(driver, root)
	driver.linear_velocity = Vector3.RIGHT * 12.0
	await _wait_for_review_native_hit(native_barrel, driver)
	var unowned := PhysicsEventContext.new()
	unowned.clear_player_ownership()
	unowned.entity_id = "fixture:original-wave"
	var wave_center := wave_barrel.global_position if next_round_relay else center + Vector3.RIGHT * 2.0
	if native_first and next_round_relay:
		native_barrel._physics_process(0.0)
	ball.effect_queue.enqueue_wave({"source_id": "barrel", "event_context": unowned,
		"position": wave_center, "radius": 2.5, "impulse_ns": 30.0})
	if native_first:
		if not next_round_relay:
			native_barrel._physics_process(0.0)
		assert_true(native_barrel.is_detonated, "This order runs the native barrel callback before the effects queue")
	ball.resolve_effects()
	if next_round_relay and not native_first:
		native_barrel._physics_process(0.0)
		ball.resolve_effects()
	assert_true(native_barrel.is_detonated, "The first barrel settles its real native hit in either callback order")
	assert_eq(blasts.size(), 1, "The other barrel detonates once from the original round")
	if blasts.size() == 1:
		assert_false(PhysicsEventGate.has_player_owner(blasts[0]), "A same-step native wave cannot steal a pending detonation from the opening round")
	if not next_round_relay:
		assert_true(native_barrel.is_queued_for_deletion(), "The spent native barrel retires before the next round processes")
	assert_eq(order.count("wave:" + native_id), 1, "The committed native blast survives retirement between rounds")
	assert_gt(order.find("wave:" + native_id), order.find("blast:round-target"), "The new native barrel wave processes only after the current round commits")
	if next_round_relay:
		assert_eq(downstream_blasts.size(), 1, "Both successor waves compete for one downstream detonation")
		if downstream_blasts.size() == 1:
			assert_eq(downstream_blasts[0].root_event_id, root.root_event_id, "The native wave participates in the next round even outside the opening wave radius")
	assert_eq(boosts.size(), 2 if next_round_relay else 1, "Only the expected barrels grant a boost, regardless of callback order")
	await _clean_up(world)


func test_native_barrel_wave_phase(native_first: bool, overflow: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3.LEFT * 3.0)
	var native_barrel := _spawn_review_barrel(world, center)
	var target := _spawn_review_barrel(world, center + Vector3.RIGHT * 4.0)
	native_barrel.set_physics_process(false)
	target.set_physics_process(false)
	var staged: ExplosiveBarrel
	if overflow:
		staged = _spawn_review_barrel(world, center + Vector3.RIGHT * 11.0)
		staged.set_physics_process(false)
	var blasts: Array[PhysicsEventContext] = []
	var wave_frames: Array[int] = []
	var wave_order: Array[String] = []
	var boosts: Array[Dictionary] = []
	var native_id := PhysicsEventGate.stable_id(native_barrel)
	var native_blasts: Array[PhysicsEventContext] = []
	native_barrel.barrel_exploded.connect(func(ctx, _body): native_blasts.append(ctx))
	target.barrel_exploded.connect(func(ctx, _body):
		blasts.append(ctx)
		wave_order.append("fixture:target-blast"))
	ball.effect_queue.wave_processed.connect(func(ctx):
		if ctx.entity_id == native_id:
			wave_frames.append(Engine.get_physics_frames())
		wave_order.append(ctx.entity_id))
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "barrel" and receipt.get("applied_delta_v", 0.0) > 0.0:
			boosts.append(receipt))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3.RIGHT * 18.0
	var player_hit: PhysicsEventContext
	for _frame in range(16):
		await scene_tree.physics_frame
		player_hit = PhysicsEventGate.player_impact(native_barrel.get_instance_id())
		if PhysicsEventGate.has_player_owner(player_hit):
			break
	assert_true(PhysicsEventGate.has_player_owner(player_hit), "Jolt samples a qualified active player collision")
	assert_eq(ball.effect_queue.pending_count(), 0, "The native player hit does not enqueue a debris contact")
	var impact_frame := Engine.get_physics_frames()
	if native_first:
		native_barrel._physics_process(0.0)
	if overflow:
		for index in range(63):
			ball.effect_queue.enqueue_wave({"position": Vector3.ZERO})
		var unowned := PhysicsEventContext.new()
		unowned.clear_player_ownership()
		ball.effect_queue.enqueue_wave({"event_context": unowned, "position": staged.global_position,
			"radius": 1.0, "impulse_ns": 30.0})
		ball.effect_queue.enqueue_wave({"event_context": unowned, "position": target.global_position,
			"radius": 1.0, "impulse_ns": 30.0})
	ball.resolve_effects()
	if not native_first:
		native_barrel._physics_process(0.0)
	if overflow:
		assert_eq(ball.effect_queue.processed_waves, 64, "The first frame processes exactly the wave budget")
		assert_false(staged.is_detonated, "An opening-round candidate must wait for the rest of its round")
		assert_eq(blasts.size(), 0, "The 65th opening wave is still pending")
		assert_eq(wave_frames.size(), 0, "The native successor cannot spend opening-round budget")
		native_barrel.queue_free()
	else:
		assert_eq(wave_frames, [impact_frame], "An initially empty queue settles the native blast on the impact frame in either order")
		assert_eq(blasts.size(), 1, "The empty opening round does not delay the downstream native chain")
	await scene_tree.physics_frame
	ball.resolve_effects()
	if overflow:
		assert_false(is_instance_valid(native_barrel), "The native source retires while its wave is pending")
		assert_true(staged.is_detonated, "The opening-round candidate survives the budget rollover")
		assert_eq(wave_frames, [impact_frame + 1], "The native successor runs only after the remaining opening wave")
		assert_gt(wave_order.find(native_id), wave_order.find("fixture:target-blast"), "The 65th opening wave commits before the native successor")
	assert_eq(blasts.size(), 1, "The downstream barrel detonates once")
	assert_eq(native_blasts.size(), 1, "The native barrel detonates once")
	if blasts.size() == 1 and native_blasts.size() == 1:
		assert_eq(blasts[0].root_event_id, "" if overflow else native_blasts[0].root_event_id, "Opening-round membership determines the downstream root in either order")
	assert_eq(boosts.size(), 1 if overflow else 2, "Only the legally rooted barrels grant a boost")
	await _clean_up(world)


func test_mixed_abyss_contact_keeps_root(source_kind: String, source_first: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := world.track_generator.track_local_to_world(Vector3(30, ExplosiveBarrel.ABYSS_LOCAL_Y - 0.3, 0))
	_place_ball(ball, origin + Vector3.FORWARD * 4.0)
	var barrel := _spawn_review_barrel(world, origin)
	var start := origin + Vector3.LEFT * 2.0
	var driver: RigidBody3D
	if source_kind == "monster":
		var monster := _spawn_burst(world, start)
		assert_true(monster.on_ball_physical_impact(3.0), "The source monster is dislodged before the fixture sends it into the barrel")
		monster.gravity_scale = 0.0
		driver = monster
	else:
		driver = _spawn_review_crate(world, start)
	driver.set_physics_process(false)
	barrel.set_physics_process(false)
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	var root := ball.make_event_context()
	root.root_event_id = "fixture:abyss-" + source_kind
	ball.claim_entity_motion(driver, root)
	driver.linear_velocity = Vector3.RIGHT * 12.0
	await _wait_for_review_native_hit(barrel, driver)
	assert_lt(driver.position.y, ExplosiveBarrel.ABYSS_LOCAL_Y, "The %s is eligible for abyss recycling on impact" % source_kind)
	for body in ([driver, barrel] if source_first else [barrel, driver]):
		body._physics_process(0.0)
	ball.resolve_effects()
	assert_eq(blasts.size(), 1, "Recycling order does not drop a native hit from a %s" % source_kind)
	if blasts.size() == 1:
		assert_eq(blasts[0].root_event_id, root.root_event_id, "The %s keeps its sampled root for this contact" % source_kind)
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.get("applied_delta_v", 0.0) > 0.0).size(),
		1, "The %s impact grants one boost in either retirement order" % source_kind)
	await scene_tree.physics_frame
	assert_false(is_instance_valid(driver) or is_instance_valid(barrel), "Both mixed bodies still recycle after the physics step")
	await _clean_up(world)


func test_late_abyss_barrel_wave_in_race_loop() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := world.track_generator.track_local_to_world(Vector3(30, ExplosiveBarrel.ABYSS_LOCAL_Y - 0.15, 0))
	_place_ball(ball, Vector3(30, 10, 0))
	var barrel := _spawn_review_barrel(world, origin)
	var barrel_id := PhysicsEventGate.stable_id(barrel)
	var driver := _spawn_review_crate(world, origin + Vector3(-2, 0.3, 0))
	var target := _spawn_review_crate(world, origin + Vector3(0, 1.5, -3.0))
	var detonation_ticks: Array[int] = []
	var wave_ticks: Array[int] = []
	var recycled_waves: Array[Dictionary] = []
	barrel.set_physics_process(false)
	barrel.barrel_exploded.connect(func(_ctx, _body): detonation_ticks.append(Engine.get_physics_frames()))
	ball.effect_queue.wave_processed.connect(func(ctx):
		if ctx.entity_id == barrel_id:
			wave_ticks.append(Engine.get_physics_frames()))
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "barrel" and receipt.cancelled_reason == "recycled":
			recycled_waves.append(receipt))
	world.set_physics_process(true)
	await scene_tree.physics_frame
	driver.linear_velocity = Vector3.RIGHT * 12.0
	await _wait_for_review_native_hit(barrel, driver)
	# Exhaust the impact frame's wave budget to exercise the retired-source snapshot.
	for _index in range(64):
		ball.effect_queue.enqueue_wave({"position": Vector3.ZERO})
	barrel.set_physics_process(true)
	for frame in range(5):
		await scene_tree.physics_frame
	assert_eq(world.game_state, "RACING", "The world uses the normal racing callbacks")
	assert_eq(detonation_ticks.size(), 1, "The late native source detonates once before abyss retirement")
	assert_false(is_instance_valid(barrel), "The source is recycled by the normal entity callback")
	assert_eq(wave_ticks.size(), 1, "The normal race loop settles the late clearing wave once")
	if wave_ticks.size() == 1 and detonation_ticks.size() == 1:
		assert_gt(wave_ticks[0], detonation_ticks[0], "The late clearing wave crosses the source's retirement boundary")
	assert_eq(recycled_waves.size(), 0, "Retiring a barrel does not cancel its committed clearing wave")
	assert_gt(target.linear_velocity.length(), 0.5, "The late clearing wave transfers a real impulse to a surviving target")
	await _clean_up(world)


func _spawn_review_crate(world: GameWorld3D, at: Vector3) -> CrateObstacle:
	var crate := TrackEntityFactory.create_crate(Vector3.ZERO, "medium") as CrateObstacle
	world.track_generator._spawn_entity(crate)
	crate.global_position = at
	crate.gravity_scale = 0.0
	return crate


func _wait_for_review_native_hit(barrel: ExplosiveBarrel, driver: RigidBody3D) -> void:
	for frame in range(16):
		await scene_tree.physics_frame
		var hit: Dictionary = barrel._native_impacts.get(driver.get_instance_id(), {})
		if barrel._native_impact_tick == Engine.get_physics_frames() and not hit.is_empty():
			var speed := PhysicsEventGate.rigid_impact_speed(barrel, driver, hit.impulse)
			if speed > ExplosiveBarrel.RB_IMPACT_SPEED_THRESHOLD:
				assert_true(true, "Jolt samples a qualifying native barrel impact")
				return
	assert_true(false, "Jolt samples a qualifying native barrel impact")


func test_direct_player_keeps_barrel_boost() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.RIGHT * -3.0)
	var barrel := _spawn_review_barrel(world, origin)
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(20):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	ball.resolve_effects()
	assert_eq(blasts.size(), 1, "A real direct player collision still detonates the barrel once")
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 1, "The direct player collision still boosts exactly once")
	await _clean_up(world)


func test_unowned_barrel_only_clears() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.FORWARD * 3.2)
	var barrel := _spawn_review_barrel(world, origin)
	var receipts: Array[Dictionary] = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	var ctx := PhysicsEventContext.new()
	assert_eq(ctx.source_kind, "direct", "The default blast label is direct, not player provenance")
	barrel.detonate(ctx)
	ball.resolve_effects()
	assert_true(barrel.is_detonated, "An unowned barrel still clears")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "An unowned direct label cannot grant a boost")
	await _clean_up(world)


func test_unsampled_environment_relay_only_clears() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3(4.0, 0, -3.2))
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 4.0)
	var driver := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(driver)
	driver.global_position = origin
	driver.gravity_scale = 0.0
	var relay := RigidBody3D.new()
	relay.gravity_scale = 0.0
	relay.mass = 1.0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	relay.add_child(shape)
	world.track_generator._spawn_entity(relay)
	relay.global_position = origin + Vector3.RIGHT * 2.0
	var hits: Array[Node] = []
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	barrel.body_entered.connect(func(body): hits.append(body))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	PhysicsEventGate.apply_wave_impulse(driver, environmental, Vector3.RIGHT * 35.0)
	for frame in range(35):
		await scene_tree.physics_frame
		if barrel.is_detonated:
			break
	assert_true(hits.has(relay) and barrel.is_detonated, "The unsampled rigid body physically transmits an environmental impact to the barrel")
	assert_false(relay.has_meta("player_owned_root"), "An ordinary mechanical relay has no player root")
	ball.resolve_effects()
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "A missing relay provenance cannot give player propulsion")
	assert_eq(rewards.size(), 0, "The unsampled environmental relay yields no player events")
	await _clean_up(world)


func test_passive_ball_relay_only_clears(use_crate: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.RIGHT * 1.6)
	var first := _spawn_review_barrel(world, origin)
	var second: RigidBody3D
	if use_crate:
		second = TrackEntityFactory.create_crate(Vector3.ZERO)
		world.track_generator._spawn_entity(second)
		second.global_position = origin + Vector3.RIGHT * 4.0
		second.gravity_scale = 0.0
	else:
		second = _spawn_review_barrel(world, origin + Vector3.RIGHT * 4.0)
	first.add_collision_exception_with(second)
	second.add_collision_exception_with(first)
	var incoming: Array[PhysicsEventContext] = []
	var outgoing: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	var second_blasts: Array[PhysicsEventContext] = []
	if second is ExplosiveBarrel:
		second.barrel_exploded.connect(func(ctx, _body): second_blasts.append(ctx))
	ball.contact_snapshot.connect(func(ctx):
		if ctx.source_node != null and ctx.contact_snapshot_valid:
			if ctx.source_node.get_ref() == first:
				incoming.append(ctx)
			elif ctx.source_node.get_ref() == second:
				outgoing.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	first.apply_burst_push(environmental, Vector3.RIGHT * 38.0)
	for frame in range(30):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not outgoing.is_empty() and (not second is ExplosiveBarrel or second.is_detonated):
			break
	assert_gt(incoming.size(), 0, "Jolt samples the first barrel hitting the stationary player")
	assert_gt(outgoing.size(), 0, "Jolt samples the player transmitting momentum to the %s" % ("crate" if use_crate else "second barrel"))
	if not incoming.is_empty():
		assert_approx(incoming[0].pre_velocity.x, 0.0, 0.05, "The player begins at rest")
		assert_gt(incoming[0].post_velocity.x, 3.0, "The player retains real mechanical impulse")
	if not outgoing.is_empty():
		assert_gt(outgoing[0].pre_velocity.x, 3.0, "Passive momentum carries into the second collision")
		assert_eq(outgoing[0].source_kind, "environment", "Carried passive velocity does not establish a fresh player root")
	if second is ExplosiveBarrel:
		assert_true(second.is_detonated, "The second barrel still physically clears")
	else:
		assert_true(second.is_dislodged, "The passive ball still mechanically clears the crate")
		assert_false(second.has_meta("player_owned_root"), "The passive ball cannot claim a crate")
	assert_eq(rewards.size(), 0, "Passive momentum cannot yield a smash")
	if not second_blasts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(second_blasts[0]), "The outgoing collision must not register the ball as the source")
	ball.resolve_effects()
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "A passive player relay cannot award a barrel boost")
	await _clean_up(world)


func test_passive_ball_revokes_crate_root() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.LEFT * 1.65)
	var crate := TrackEntityFactory.create_crate(Vector3.ZERO)
	world.track_generator._spawn_entity(crate)
	crate.global_position = origin
	crate.gravity_scale = 0.0
	var contacts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == crate:
			contacts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3.RIGHT * 18.0
	for _frame in range(10):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not contacts.is_empty():
			break
	assert_true(PhysicsEventGate.motion_context(crate) != null, "A real active hit puts a player root on the crate")
	assert_eq(rewards.size(), 1, "The first physical hit earns its original smash")
	contacts.clear()
	rewards.clear()
	_place_ball(ball, origin + Vector3.LEFT * 1.65)
	crate.global_position = origin
	crate.linear_velocity = Vector3.ZERO
	crate.angular_velocity = Vector3.ZERO
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 2.0)
	ball.add_collision_exception_with(barrel)
	barrel.add_collision_exception_with(ball)
	var blasts: Array[PhysicsEventContext] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	await scene_tree.physics_frame
	ball.apply_passive_force(Vector3.RIGHT * (22.0 * ball.mass * 60.0), 1.0 / 60.0)
	for _frame in range(22):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not blasts.is_empty():
			break
	assert_gt(contacts.size(), 0, "The force drives the passive ball into the rooted crate")
	if not contacts.is_empty():
		assert_eq(contacts[0].source_kind, "environment", "The current ball impact has no player root")
	assert_true(PhysicsEventGate.motion_context(crate) == null, "The new environmental drive revokes the old root")
	assert_eq(blasts.size(), 1, "The displaced crate still detonates the barrel through Jolt")
	if not blasts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(blasts[0]), "The barrel cannot inherit the revoked root")
	ball.resolve_effects()
	assert_eq(rewards.size(), 0, "The passive relay grants no new player events")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "The passive relay grants no script propulsion")
	barrel.queue_free()
	crate.global_position = origin
	crate.linear_velocity = Vector3.ZERO
	crate.angular_velocity = Vector3.ZERO
	_place_ball(ball, origin + Vector3.FORWARD * 3.2)
	var fragment := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(fragment)
	fragment.global_position = origin + Vector3.LEFT * 1.65
	fragment.gravity_scale = 0.0
	var next_barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 2.0)
	next_barrel.add_collision_exception_with(fragment)
	fragment.add_collision_exception_with(next_barrel)
	blasts.clear()
	receipts.clear()
	next_barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	await scene_tree.physics_frame
	var root := ball.make_event_context()
	root.root_event_id = "fixture:independent-after-passive-ball"
	ball.claim_entity_motion(fragment, root)
	fragment.linear_velocity = Vector3.RIGHT * 18.0
	for _frame in range(25):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	var crate_root := PhysicsEventGate.motion_context(crate)
	assert_true(crate_root != null and crate_root.root_event_id == root.root_event_id, "A new rooted fragment can reclaim the previously displaced crate")
	assert_eq(blasts.size(), 1, "The crate physically clears a second barrel")
	if not blasts.is_empty():
		assert_eq(blasts[0].root_event_id, root.root_event_id, "Only the new incoming root reaches the second barrel")
	ball.resolve_effects()
	assert_false(rewards.any(func(ctx): return ctx.entity_id == PhysicsEventGate.stable_id(crate)), "Replacing motion does not re-award the crate's original smash")
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 1, "The legitimate new chain boosts once")
	await _clean_up(world)


func test_same_step_passive_ball_revokes_crate_root(sample_outgoing_impulse: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin)
	ball.mass = 10.0
	var driver := _spawn_review_barrel(world, origin + Vector3.LEFT * (ball.current_radius + 0.51))
	driver.mass = 12.0
	var crate := RelayCrateProbe.new()
	crate.first = ball
	crate.solver_order = []
	world.track_generator._spawn_entity(crate)
	crate.global_position = origin + Vector3.RIGHT * (ball.current_radius + 0.47)
	crate.gravity_scale = 0.0
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 2.85)
	barrel.add_collision_exception_with(ball)
	ball.add_collision_exception_with(barrel)
	driver.add_collision_exception_with(crate)
	crate.add_collision_exception_with(driver)
	driver.add_collision_exception_with(barrel)
	barrel.add_collision_exception_with(driver)
	var driver_hits: Array[PhysicsEventContext] = []
	var relay_hits: Array[PhysicsEventContext] = []
	var roots_at_relay: Array[PhysicsEventContext] = []
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == driver:
			driver_hits.append(ctx)
		if ctx.source_node.get_ref() == crate and ctx.target_velocity.x > 2.6:
			relay_hits.append(ctx)
			roots_at_relay.append(PhysicsEventGate.motion_context(crate)))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	var old := ball.make_event_context()
	old.root_event_id = "fixture:before-same-step-passive-ball"
	ball.claim_entity_motion(crate, old)
	assert_true(PhysicsEventGate.motion_context(crate) != null, "The stationary crate begins with a live old root")
	# Jolt may report zero impulse on a resting constraint that still transfers motion.
	if sample_outgoing_impulse:
		crate.linear_velocity = Vector3.LEFT * 0.90
	var env := PhysicsEventContext.new()
	env.clear_player_ownership()
	assert_approx(ball.linear_velocity.x, 0.0, 0.01, "The ball starts the relay at rest")
	driver.apply_burst_push(env, Vector3.RIGHT * 85.0)
	for _frame in range(22):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not blasts.is_empty():
			break
	assert_gt(driver_hits.size(), 0, "Jolt samples the driver striking the player")
	assert_gt(relay_hits.size(), 0, "Jolt samples the player displacing the old rooted crate")
	if not driver_hits.is_empty() and not relay_hits.is_empty():
		assert_eq(driver_hits[0].physics_tick, relay_hits[0].physics_tick, "Both real constraints transfer impulse in the same Jolt step")
		assert_eq(relay_hits[0].contact_snapshot_valid, sample_outgoing_impulse, "The fixture covers both reported and zero outgoing Jolt impulse")
		assert_true(-relay_hits[0].pre_velocity.x < PhysicsEventGate.MIN_INCOMING_SPEED, "There is no qualifying outgoing pre-step ball approach")
		if sample_outgoing_impulse:
			assert_eq(crate.first_tick, relay_hits[0].physics_tick, "The recipient independently reports the same solver tick")
	if not roots_at_relay.is_empty():
		assert_true(roots_at_relay[0] == null, "The same-step relay revokes the old root before downstream collision (reported impulse=%s)" % sample_outgoing_impulse)
	assert_true(PhysicsEventGate.motion_context(crate) == null, "The same-step relay revokes the crate's old root")
	assert_eq(blasts.size(), 1, "The crate still travels on to clear the barrel")
	if not blasts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(blasts[0]), "The barrel cannot inherit the old root through a stationary ball")
	ball.resolve_effects()
	assert_eq(rewards.size(), 0, "The same-step environmental relay grants no player event")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "The same-step environmental relay grants no boost")
	await _clean_up(world)


func test_airborne_contact_provenance(passive: bool, use_crate: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.track_reference = null
	var catalog := UpgradeCatalog.new()
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("impact_drive"))
	ball.safe_flight_provider = func(): return true
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin)
	ball.gravity_scale = 1.0
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	if passive:
		ball.apply_passive_force(Vector3.UP * (18.0 * ball.mass * 60.0), 1.0 / 60.0)
	else:
		ball.linear_velocity = Vector3.UP * 18.0
	for _frame in range(110):
		await scene_tree.physics_frame
		if ball.linear_velocity.y < -4.5:
			break
	assert_lt(ball.linear_velocity.y, -4.5, "The ball has crossed the apex and is physically descending")
	assert_true(ball.is_airborne() and ball.event_gate.air_time >= BalanceConfig.AIR_IGNITION_DELAY, "The airborne collision comes after ignition eligibility")
	var at := ball.global_position + Vector3.DOWN * 1.7 + Vector3(0, 0, ball.linear_velocity.z * 0.12)
	var target: RigidBody3D
	var blasts: Array[PhysicsEventContext] = []
	if use_crate:
		target = TrackEntityFactory.create_crate(Vector3.ZERO)
		world.track_generator._spawn_entity(target)
		target.global_position = at + Vector3.RIGHT * 0.62
		target.gravity_scale = 0.0
	else:
		target = _spawn_review_barrel(world, at)
		target.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	var impacts: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == target:
			impacts.append(ctx))
	for _frame in range(18):
		await scene_tree.physics_frame
		if not impacts.is_empty():
			break
	assert_gt(impacts.size(), 0, "Jolt samples a real airborne rigid-body collision")
	if not impacts.is_empty():
		assert_eq(PhysicsEventGate.has_player_owner(impacts[0]), not passive, "Only normal airborne motion owns the rigid contact")
	if use_crate:
		assert_true(target.is_dislodged, "The airborne collision still clears the crate")
		assert_eq(PhysicsEventGate.motion_context(target) != null, not passive, "Only active flight can claim the crate")
	else:
		assert_eq(blasts.size(), 1, "The airborne collision still clears the barrel")
		if not blasts.is_empty():
			assert_eq(PhysicsEventGate.has_player_owner(blasts[0]), not passive, "The barrel retains only legitimate player provenance")
	assert_eq(rewards.size(), 1 if not passive and use_crate else 0, "Only the active crate impact emits a smash event")
	if not rewards.is_empty():
		assert_eq(rewards[0].event_name, "smash", "An active airborne crate collision uses the normal smash path")
	for source in ["air_ignition", "barrel" if not use_crate else "impact_drive"]:
		assert_eq(receipts.filter(func(receipt): return receipt.source_id == source and receipt.applied_delta_v > 0.0).size(),
			0 if passive else 1, "Only a normal flight grants one %s impulse" % source)
	if passive:
		assert_false(receipts.any(func(receipt): return receipt.applied_delta_v > 0.0), "Passive flight earns no scripted propulsion")
	await _clean_up(world)


func test_bumper_provenance(passive: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.track_reference = null
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin)
	var bumper := TrackEntityFactory.create_pinball_bumper(Vector3.ZERO)
	world.track_generator._spawn_entity(bumper)
	bumper.global_position = origin + Vector3.RIGHT * 3.2
	var driver := _spawn_review_barrel(world, origin + Vector3.LEFT * 1.55)
	var contacts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == bumper:
			contacts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	if passive:
		var environmental := PhysicsEventContext.new()
		environmental.clear_player_ownership()
		driver.apply_burst_push(environmental, Vector3.RIGHT * 30.0)
	else:
		ball.linear_velocity = Vector3.RIGHT * 12.0
	for _frame in range(24):
		await scene_tree.physics_frame
		if not contacts.is_empty():
			break
	assert_gt(contacts.size(), 0, "Jolt samples a real bumper contact")
	if not contacts.is_empty():
		assert_gt(contacts[0].pre_velocity.x - contacts[0].post_velocity.x, 3.0, "The bumper retains its physical collision response")
		assert_eq(PhysicsEventGate.has_player_owner(contacts[0]), not passive, "Only the active contact carries a player root")
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "bumper" and receipt.applied_delta_v > 0.0).size(),
		0 if passive else 1, "Only an active ball receives the bumper's scripted boost")
	await _clean_up(world)


func test_platform_exit_provenance(passive: bool, exit_at_end: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.track_reference = null
	ball.safe_flight_provider = func(): return true
	ball.synergy_bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	var at := Vector3(30, 24, 0)
	var size := Vector3(14, 0.5, 2) if exit_at_end else Vector3(2, 0.5, 14)
	_static_box(world, at - Vector3.UP * 0.25, size)
	_place_ball(ball, at + Vector3.UP * (ball.current_radius + 0.02))
	ball.physics_material_override.bounce = 0.0
	var receipts: Array[Dictionary] = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	for _frame in range(12):
		await scene_tree.physics_frame
	assert_false(ball.is_airborne(), "The ball begins supported on the high platform")
	var forward := Vector3.FORWARD * 12.0
	if passive or exit_at_end:
		ball.linear_velocity = forward
		var gust := WindZone.new()
		var wind_speed := 4.0 if exit_at_end else 8.0
		gust.wind_force_newtons = wind_speed * ball.mass * 60.0 / pow(ball.current_radius / StatSheet.BASE_RADIUS, 1.5)
		gust._apply_wind_to_ball(ball, Vector3.RIGHT, 1.0 / 60.0)
		gust.free()
	else:
		ball.linear_velocity = forward + Vector3.RIGHT * 8.0
	for _frame in range(30):
		await scene_tree.physics_frame
		if ball.is_airborne():
			break
	var exit_offset := ball.global_position - at
	var exit_axis := Vector3.FORWARD if exit_at_end else Vector3.RIGHT
	assert_gt(exit_offset.dot(exit_axis), 1.0, "The ball crosses the intended edge")
	assert_lt(exit_offset.slide(exit_axis).slide(Vector3.UP).length(), 6.0, "The other edge is still well ahead")
	assert_gt(-ball.linear_velocity.z, absf(ball.linear_velocity.x), "The player is still rolling faster forward than sideways")
	for _frame in range(70):
		await scene_tree.physics_frame
		if ball.event_gate.air_time > BalanceConfig.AIR_IGNITION_DELAY + 0.05:
			break
	assert_gt((ball.global_position - at).dot(exit_axis), 2.0, "The ball physically moves beyond the deck edge")
	assert_lt(ball.global_position.y, at.y - 2.0, "The ball falls after leaving the deck")
	assert_gt(ball.event_gate.air_time, BalanceConfig.AIR_IGNITION_DELAY, "The airborne interval exceeds the ignition threshold")
	var barrel := _spawn_review_barrel(world, ball.global_position + Vector3.DOWN * 2.1 + ball.linear_velocity.slide(Vector3.UP) * 0.06)
	var blasts: Array[PhysicsEventContext] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	for _frame in range(12):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_eq(blasts.size(), 1, "The falling ball physically clears the barrel")
	if not blasts.is_empty():
		assert_eq(PhysicsEventGate.has_player_owner(blasts[0]), not passive, "Only an active platform exit can own the barrel impact")
	for source in ["air_ignition", "barrel"]:
		assert_eq(receipts.filter(func(receipt): return receipt.source_id == source and receipt.applied_delta_v > 0.0).size(),
			0 if passive else 1, "Only active platform departure receives %s" % source)
	await _clean_up(world)


func test_corner_exit_provenance(passive_first: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.track_reference = null
	ball.safe_flight_provider = func(): return true
	ball.synergy_bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	var at := Vector3(30, 24, 0)
	_static_box(world, at - Vector3.UP * 0.25, Vector3(2, 0.5, 2))
	var start := Vector3(0.98, 0.0, -0.91) if passive_first else Vector3(0.91, 0.0, -0.98)
	var passive_speed := 12.0 if passive_first else 28.0
	var active_speed := 28.0 if passive_first else 12.0
	_place_ball(ball, at + start + Vector3.UP * (ball.current_radius + 0.02))
	ball.physics_material_override.friction = 0.0
	ball.physics_material_override.bounce = 0.0
	var receipts: Array[Dictionary] = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	for _frame in range(12):
		await scene_tree.physics_frame
	assert_false(ball.is_airborne(), "The ball starts on Jolt support just inside the corner")
	assert_true(ball._solver_support != null, "Jolt reports the initial support shape")
	ball.linear_velocity = Vector3.FORWARD * active_speed
	var gust := WindZone.new()
	gust.wind_force_newtons = passive_speed * ball.mass * 60.0 / pow(ball.current_radius / StatSheet.BASE_RADIUS, 1.5)
	gust._apply_wind_to_ball(ball, Vector3.RIGHT, 1.0 / 60.0)
	gust.free()
	var supported_position := ball.global_position
	for _frame in range(9):
		await scene_tree.physics_frame
		if ball._solver_support == null:
			break
	assert_true(ball._solver_support == null, "Jolt confirms the ball has lost its support")
	var before := supported_position - at
	var after := ball.global_position - at
	assert_gt(after.x, 1.0, "The side edge is crossed before the unsupported sample")
	assert_lt(after.z, -1.0, "The end edge is also crossed before the unsupported sample")
	var side_time := (1.0 - before.x) / (after.x - before.x)
	var end_time := (-1.0 - before.z) / (after.z - before.z)
	assert_eq(side_time < end_time, passive_first, "The first crossing is set by the incoming trajectory")
	assert_eq(after.x - 1.0 > -1.0 - after.z, not passive_first, "The edge with the larger final overshoot is the later crossing")
	for _frame in range(75):
		await scene_tree.physics_frame
		if ball.event_gate.air_time > BalanceConfig.AIR_IGNITION_DELAY + 0.05:
			break
	assert_gt(ball.event_gate.air_time, BalanceConfig.AIR_IGNITION_DELAY, "The actual flight exceeds the ignition threshold")
	var barrel := _spawn_review_barrel(world, ball.global_position + Vector3.DOWN * 2.1 + ball.linear_velocity.slide(Vector3.UP) * 0.06)
	var blasts: Array[PhysicsEventContext] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	for _frame in range(12):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_eq(blasts.size(), 1, "The ball falling from the corner still physically clears the barrel")
	if not blasts.is_empty():
		assert_eq(PhysicsEventGate.has_player_owner(blasts[0]), not passive_first, "The first crossed edge determines player ownership")
	for source in ["air_ignition", "barrel"]:
		assert_eq(receipts.filter(func(receipt): return receipt.source_id == source and receipt.applied_delta_v > 0.0).size(),
			0 if passive_first else 1, "The first crossed edge determines %s eligibility" % source)
	await _clean_up(world)


func test_corner_crossing_samples() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var deck := _static_box(world, Vector3(30, 24, 0), Vector3(2, 0.5, 2))
	deck.rotation.y = PI / 5.0
	var shape := deck.get_child(0) as CollisionShape3D
	var before := shape.to_global(Vector3(0.9, 0.5, -0.8))
	var after := shape.to_global(Vector3(1.1, 0.5, -1.2))
	var diagonal := (shape.global_basis.x - shape.global_basis.z).normalized()
	var actual: Vector3 = ball._support_exit_axis(shape, before, after, Vector3.UP)
	assert_true(actual.is_equal_approx(diagonal), "Simultaneous crossings use the corner bisector even with unequal overshoot")
	var farther := shape.to_global(Vector3(1.15, 0.5, -1.5))
	assert_eq(ball._support_exit_axis(shape, after, farther, Vector3.UP), null,
		"A segment that stays outside cannot replace an already recorded crossing")
	assert_eq(ball._support_exit_axis(shape, after, before, Vector3.UP), Vector3.ZERO,
		"Returning inside the footprint clears the earlier crossing")
	var from_side := shape.to_global(Vector3(1.2, 0.5, 0.0))
	var past_end := shape.to_global(Vector3(0.5, 0.5, -1.2))
	var new_axis: Vector3 = ball._support_exit_axis(shape, from_side, past_end, Vector3.UP)
	assert_true(new_axis.is_equal_approx(-shape.global_basis.z.normalized()),
		"An outside-to-outside segment through the deck records a new exit")
	var near_corner := shape.to_global(Vector3(0.99995, 0.5, -1.00005))
	var single_axis: Vector3 = ball._support_exit_axis(shape, shape.to_global(Vector3(0.8, 0.5, -0.8)), near_corner, Vector3.UP)
	assert_true(single_axis.is_equal_approx(-shape.global_basis.z.normalized()),
		"A near-simultaneous but uncrossed edge cannot contribute its normal")
	var missed_end := shape.to_global(Vector3(0.9, 0.5, -2.0))
	assert_eq(ball._support_exit_axis(shape, from_side, missed_end, Vector3.UP), null,
		"An outside-to-outside segment that misses the deck retains the previous exit")
	var edge_start := shape.to_global(Vector3(1.0, 0.5, 1.2))
	var edge_end := shape.to_global(Vector3(1.0, 0.5, -1.2))
	var corner := shape.to_global(Vector3(1.0, 0.5, -1.0))
	assert_eq(ball._support_exit_axis(shape, edge_start, edge_end, Vector3.UP), null,
		"Traversing the whole boundary is not re-entry")
	assert_eq(ball._support_exit_axis(shape, edge_start, corner, Vector3.UP), null,
		"An endpoint on the corner cannot clear the previous exit")
	var barely_inside := shape.to_global(Vector3(0.999999, 0.5, 0.0))
	assert_eq(ball._support_exit_axis(shape, edge_start, barely_inside, Vector3.UP), null,
		"A near-boundary sample inside numerical tolerance is not re-entry")
	ball._solver_support_center = edge_start
	ball._solver_support_exit = PlayerBall3D.SupportExit.PASSIVE
	ball._solver_support = weakref(deck)
	ball._solver_support_shape = 0
	ball._sample_support_exit(weakref(deck), 0, corner, Vector3.UP, Vector3.ZERO, Vector3.FORWARD * 5.0)
	assert_eq(ball._solver_support_exit, PlayerBall3D.SupportExit.PASSIVE,
		"Touching the corner with residual support leaves the earlier passive crossing intact")
	ball._solver_support = null
	assert_true(ball._sample_support_exit(weakref(deck), 0, edge_end, Vector3.UP, Vector3.ZERO, Vector3.FORWARD * 5.0),
		"Brushing along the edge before losing support cannot award player ownership")
	ball._solver_support_center = from_side
	ball._solver_support_exit = PlayerBall3D.SupportExit.PASSIVE
	assert_false(ball._sample_support_exit(weakref(deck), 0, past_end, Vector3.UP, Vector3.ZERO, new_axis * 5.0),
		"The new active exit replaces the previously passive exit")
	ball._solver_support = weakref(deck)
	ball._solver_support_shape = 0
	ball._solver_support_center = from_side
	ball._solver_support_exit = PlayerBall3D.SupportExit.PASSIVE
	var inside_far_edge := shape.to_global(Vector3(-0.999995, 0.5, 0.9))
	assert_eq(ball._support_exit_axis(shape, from_side, inside_far_edge, Vector3.UP), Vector3.ZERO,
		"Crossing the inset but ending inside the actual footprint only confirms re-entry")
	ball._sample_support_exit(weakref(deck), 0, inside_far_edge, Vector3.UP, Vector3.ZERO, -shape.global_basis.x * 5.0)
	assert_eq(ball._solver_support_exit, PlayerBall3D.SupportExit.INSIDE, "The sample clears the prior exit without recording a new one")
	ball._solver_support = null
	var past_far_end := shape.to_global(Vector3(-0.999995, 0.5, 1.15))
	var passive_exit := shape.global_basis.z * 5.0
	assert_true(ball._sample_support_exit(weakref(deck), 0, past_far_end, Vector3.UP, passive_exit, passive_exit),
		"The next sample crosses only the real end edge and classifies its new passive motion")
	await _clean_up(world)


func test_lingering_support_preserves_exit_provenance() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.track_reference = null
	ball.safe_flight_provider = func(): return true
	ball.synergy_bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	var at := Vector3(30, 24, 0)
	_static_box(world, at - Vector3.UP * 0.25, Vector3(2, 0.5, 4))
	_place_ball(ball, at + Vector3(0.95, ball.current_radius + 0.02, 0.0))
	ball.physics_material_override.friction = 0.0
	ball.physics_material_override.bounce = 0.0
	var receipts: Array[Dictionary] = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	for _frame in range(12):
		await scene_tree.physics_frame
	assert_true(ball._solver_support != null, "Jolt reports support before the crossing")
	ball.apply_passive_force(Vector3.RIGHT * (2.5 * ball.mass * 60.0), 1.0 / 60.0)
	for _frame in range(12):
		await scene_tree.physics_frame
		if ball._solver_support_exit == PlayerBall3D.SupportExit.PASSIVE:
			break
	assert_true(ball._solver_support != null and ball._solver_support_exit == PlayerBall3D.SupportExit.PASSIVE, "Jolt still supports the ball after it has crossed by wind")
	assert_gt(ball.global_position.x - at.x, 1.0, "The environmental crossing has already happened")
	assert_gt(ball._passive_velocity.x, 1.0, "The crossing initially has qualifying passive momentum")
	ball.linear_velocity = Vector3(0.35, ball.linear_velocity.y, -8.0)
	for _frame in range(85):
		await scene_tree.physics_frame
		if ball.event_gate.air_time > BalanceConfig.AIR_IGNITION_DELAY + 0.05:
			break
	assert_true(ball._solver_support == null and ball.is_airborne(), "The ball actually falls after the brake")
	assert_gt(ball.event_gate.air_time, BalanceConfig.AIR_IGNITION_DELAY, "The flight lasts long enough to attempt ignition")
	assert_lt(absf(ball.linear_velocity.x), 1.0, "At takeoff the side velocity has lost its qualifying magnitude")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "air_ignition" and receipt.applied_delta_v > 0.0),
		"Braking after the passive crossing cannot turn the flight into a player ignition")
	var barrel := _spawn_review_barrel(world, ball.global_position + Vector3.DOWN * 2.1 + ball.linear_velocity.slide(Vector3.UP) * 0.06)
	var blasts: Array[PhysicsEventContext] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	for _frame in range(12):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_eq(blasts.size(), 1, "The braked ball still physically clears a barrel")
	if not blasts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(blasts[0]), "The barrel cannot inherit a player root after the passive exit")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0),
		"The braked flight cannot award barrel propulsion")
	await _clean_up(world)


func test_passive_approach_components() -> void:
	assert_approx(PhysicsEventGate.passive_contact_approach(Vector3.RIGHT * 0.6, Vector3.LEFT * 0.6, Vector3.LEFT),
		0.0, 0.0001, "Opposing impulses cancel rather than qualifying as forward passive approach")
	assert_lt(PhysicsEventGate.passive_contact_approach(Vector3.RIGHT * 1.2, Vector3.LEFT * 0.6, Vector3.LEFT),
		PhysicsEventGate.MIN_INCOMING_SPEED, "A counter-impulse can bring the effective approach below threshold")
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin)
	ball.mass = 10.0
	var driver := _spawn_review_barrel(world, origin + Vector3.LEFT * (ball.current_radius + 0.515))
	driver.mass = 12.0
	var crate := TrackEntityFactory.create_crate(Vector3.ZERO)
	world.track_generator._spawn_entity(crate)
	crate.global_position = origin + Vector3.RIGHT * (ball.current_radius + 0.504)
	crate.gravity_scale = 0.0
	crate.linear_damp = 0.0
	driver.add_collision_exception_with(crate)
	crate.add_collision_exception_with(driver)
	var driver_hits: Array[PhysicsEventContext] = []
	var crate_hits: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == driver:
			driver_hits.append(ctx)
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == crate:
			crate_hits.append(ctx))
	await scene_tree.physics_frame
	var old := ball.make_event_context()
	old.root_event_id = "fixture:before-passive-components"
	ball.claim_entity_motion(crate, old)
	ball.apply_passive_force(Vector3.RIGHT * (0.65 * ball.mass * 60.0), 1.0 / 60.0)
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	driver.apply_burst_push(environmental, Vector3.RIGHT * (1.72 * driver.mass))
	for _frame in range(10):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not driver_hits.is_empty() and not crate_hits.is_empty():
			break
	assert_gt(driver_hits.size(), 0, "Jolt samples the additional passive hit")
	assert_gt(crate_hits.size(), 0, "Jolt samples the ball displacing the old rooted crate")
	if not driver_hits.is_empty() and not crate_hits.is_empty():
		assert_eq(driver_hits[0].physics_tick, crate_hits[0].physics_tick, "The supplemental hit arrives during the crate contact")
		assert_true(crate_hits[0].pre_velocity.x > 0.4 and crate_hits[0].pre_velocity.x < 1.0, "The old approach is individually below threshold (%s)" % crate_hits[0].pre_velocity.x)
		var added := driver_hits[0].target_delta_v * driver.mass / ball.mass
		assert_true(added > 0.4 and added < 1.0 and added + crate_hits[0].pre_velocity.x >= 1.0, "The new contribution is individually small but their sum qualifies (%s)" % added)
	assert_true(PhysicsEventGate.motion_context(crate) == null, "Aligned split passive momentum supersedes old ownership")
	await _clean_up(world)


func test_monster_wave_speed_clip() -> void:
	var world := _make_world()
	var center := Vector3(30, 12, 0)
	var monster := _spawn_burst(world, center)
	monster.gravity_scale = 0.0
	var ctx := PhysicsEventContext.new()
	ctx.clear_player_ownership()
	ctx.world_pos = center + Vector3.LEFT
	ctx.wave_radius = 4.0
	await scene_tree.physics_frame
	monster.apply_shockwave(ctx, 200.0)
	monster.apply_shockwave(ctx, 200.0)
	assert_eq(int(monster.get_meta("debris_speed_clips", 0)), 2, "Both clipped monster-wave requests increment diagnostics")
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	assert_true(monster.is_dislodged, "The clipped wave still physically dislodges the monster")
	assert_gt(monster.linear_velocity.length(), 20.0, "The speed cap preserves clearing impulse")
	assert_lt(monster.linear_velocity.length(), BalanceConfig.MAX_DEBRIS_SPEED + 0.1, "Jolt sees capped monster debris speed")
	await _clean_up(world)


func test_landing_provenance(passive: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	var catalog := UpgradeCatalog.new()
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("landing_drive"))
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("landing_wave"))
	var at := Vector3(30, 12, 0)
	var floor := _static_box(world, at - Vector3.UP * 0.25, Vector3(10, 0.5, 16))
	_place_ball(ball, at + Vector3.UP * (ball.current_radius + 0.04))
	ball.physics_material_override.bounce = 0.0
	var landings: Array[PhysicsEventContext] = []
	var floor_hits: Array[PhysicsEventContext] = []
	var waves: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	ball.normalized_event.connect(func(ctx): landings.append(ctx))
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node.get_ref() == floor and ctx.vertical_impact >= 3.0:
			floor_hits.append(ctx))
	ball.effect_queue.wave_processed.connect(func(ctx): waves.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.gravity_scale = 1.0
	await scene_tree.physics_frame
	if passive:
		ball.apply_passive_force(Vector3.UP * (8.5 * ball.mass * 60.0), 1.0 / 60.0)
	else:
		ball.linear_velocity = Vector3.UP * 8.5
	var peak_height := ball.global_position.y
	for _frame in range(135):
		await scene_tree.physics_frame
		peak_height = maxf(peak_height, ball.global_position.y)
		if not floor_hits.is_empty() and not ball.is_airborne():
			break
	assert_gt(peak_height, at.y + ball.current_radius + 1.0, "The ball really rises before returning to the deck")
	assert_gt(floor_hits.size(), 0, "Jolt reports a real high-speed floor impact")
	assert_false(ball.is_airborne(), "Landing restores support regardless of provenance")
	assert_approx(ball.linear_velocity.y, 0.0, 0.25, "The floor still physically arrests the ball's descent")
	assert_eq(landings.size(), 0 if passive else 1, "Only the normal flight creates a normalized landing")
	if not landings.is_empty() and not passive:
		assert_true(PhysicsEventGate.has_player_owner(landings[0]), "The normal landing has a player root")
	assert_eq(waves.size(), 0 if passive else 1, "Only the normal landing sends the card wave")
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "landing_drive" and receipt.applied_delta_v > 0.0).size(),
		0 if passive else 1, "Only the normal landing gets scripted forward propulsion")
	await _clean_up(world)


func test_opposed_debris_keeps_player_root() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.FORWARD * 3.2)
	var barrel := MultiContactBarrelProbe.new()
	world.track_generator._spawn_entity(barrel)
	barrel.global_position = origin
	barrel.gravity_scale = 0.0
	barrel.max_contacts_reported = 16
	barrel.physics_material_override.bounce = 0.0
	var left := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	var right := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	for body in [left, right]:
		world.track_generator._spawn_entity(body)
		body.gravity_scale = 0.0
		body.physics_material_override.bounce = 0.0
	left.global_position = origin + Vector3.LEFT * 1.35
	right.global_position = origin + Vector3.RIGHT * 1.35
	barrel.debris = left
	barrel.side = right
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	var root := ball.make_event_context()
	root.root_event_id = "fixture:opposed-debris"
	ball.claim_entity_motion(left, root)
	left.linear_velocity = Vector3.RIGHT * 15.0
	right.linear_velocity = Vector3.LEFT * 15.0
	for frame in range(6):
		await scene_tree.physics_frame
		if barrel.debris_tick >= 0:
			break
	await scene_tree.physics_frame
	assert_gt(barrel.debris_tick, -1, "The rooted fragment actually hits the barrel")
	assert_gt(float(barrel.side_impulses.get(barrel.debris_tick, 0.0)), 1.0, "The opposite body's impulse occurs in the same step")
	assert_eq(blasts.size(), 1, "Opposed impulses still trigger one barrel blast")
	if not blasts.is_empty():
		assert_eq(blasts[0].root_event_id, root.root_event_id, "A counter-impulse cannot erase the incoming player's contact root")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 1, "The explicit incoming root still earns one boost")
	await _clean_up(world)


func test_passive_rail_rebound_does_not_claim_crate() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.RIGHT * 1.6)
	ball.physics_material_override.bounce = 0.6
	var source := _spawn_review_barrel(world, origin)
	var target := TrackEntityFactory.create_crate(Vector3.ZERO)
	world.track_generator._spawn_entity(target)
	target.global_position = origin + Vector3.LEFT * 2.0
	target.gravity_scale = 0.0
	source.add_collision_exception_with(target)
	target.add_collision_exception_with(source)
	var rail := _static_box(world, origin + Vector3.RIGHT * 4.2, Vector3(0.5, 6, 8))
	rail.physics_material_override = PhysicsMaterial.new()
	rail.physics_material_override.bounce = 0.6
	rail.add_to_group("track_rail")
	var contacts: Array[PhysicsEventContext] = []
	var rebounds: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node != null:
			if ctx.source_node.get_ref() == target:
				contacts.append(ctx)
			elif ctx.source_node.get_ref() == rail:
				rebounds.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	source.apply_burst_push(environmental, Vector3.RIGHT * 34.0)
	for frame in range(70):
		await scene_tree.physics_frame
		if source.is_detonated:
			source.add_collision_exception_with(ball)
		ball._flush_pending_contact_events()
		if not contacts.is_empty():
			break
	assert_gt(rebounds.size(), 0, "Jolt samples the passive ball's rail impact")
	if not rebounds.is_empty():
		assert_gt(rebounds[0].pre_velocity.x, 3.0, "The environment drives the incoming ball into the rail")
		assert_lt(rebounds[0].post_velocity.x, -3.0, "The elastic rail reverses the ball's velocity")
	assert_gt(contacts.size(), 0, "The reflected ball strikes the crate in Jolt")
	if not contacts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(contacts[0]), "A reflected passive approach is not a player root")
	assert_true(target.is_dislodged, "The reflected ball still physically clears the crate")
	assert_false(target.has_meta("player_owned_root"), "Reflection cannot claim the target")
	assert_eq(rewards.size(), 0, "The passive rail and following collision award no player events")
	await _clean_up(world)


func test_unsampled_relay_revokes_stale_root() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3(4, 0, -3.2))
	var driver := _spawn_review_barrel(world, origin)
	var target := TrackEntityFactory.create_crate(Vector3.ZERO)
	world.track_generator._spawn_entity(target)
	target.global_position = origin + Vector3.RIGHT * 3.3
	target.gravity_scale = 0.0
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 5.4)
	var relay := RigidBody3D.new()
	relay.mass = 2.0
	relay.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	relay.add_child(shape)
	world.track_generator._spawn_entity(relay)
	relay.global_position = origin + Vector3.RIGHT * 1.65
	relay.add_collision_exception_with(barrel)
	barrel.add_collision_exception_with(relay)
	driver.add_collision_exception_with(barrel)
	barrel.add_collision_exception_with(driver)
	var hits: Array[Node] = []
	var target_hits: Array[Node] = []
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	target.body_entered.connect(func(body): target_hits.append(body))
	barrel.body_entered.connect(func(body): hits.append(body))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	var old := ball.make_event_context()
	old.root_event_id = "fixture:stale-before-unsampled-hit"
	ball.claim_entity_motion(target, old)
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	driver.apply_burst_push(environmental, Vector3.RIGHT * 32.0)
	for frame in range(35):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_true(target_hits.has(relay), "The unsampled relay physically hits the old rooted crate")
	assert_true(hits.has(target), "The crate itself strikes the final barrel")
	assert_eq(blasts.size(), 1, "The downstream barrel still clears")
	if not blasts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(blasts[0]), "The old root must not reach the downstream barrel")
	assert_true(PhysicsEventGate.motion_context(target) == null, "A new unowned incoming impulse revokes the stale crate root")
	ball.resolve_effects()
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "The unsampled relay cannot redeem an old root")
	assert_eq(rewards.size(), 0, "The unsampled environmental relay grants no normalized player event")
	await _clean_up(world)


func test_barrel_wave_speed_budget(case_name: String) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3.FORWARD * 8.0)
	var barrel := _spawn_review_barrel(world, center)
	var single := case_name == "single"
	if not single:
		barrel.detonate()
	barrel.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	barrel.linear_damp = 0.0
	barrel.linear_velocity = Vector3.ZERO
	barrel.angular_velocity = Vector3.ZERO
	await scene_tree.physics_frame
	var queue := PhysicsEffectQueue.new()
	var burst := PhysicsEventContext.new()
	burst.clear_player_ownership()
	burst.kind = PhysicsEventContext.CHAIN_BURST
	var blast := PhysicsEventContext.new()
	blast.clear_player_ownership()
	var offset := Vector3.RIGHT * 2.0
	var burst_offset := offset
	if case_name in ["blast_then_burst", "burst_then_blast"]:
		burst_offset = (Vector3.RIGHT + barrel.global_basis.y * 0.42).normalized() * 2.0
	var burst_intent := {"event_context": burst, "position": center - burst_offset, "radius": 5.0, "impulse_ns": 14.0}
	var blast_intent := {"event_context": blast, "position": center - offset, "radius": 5.0, "impulse_ns": 20.0}
	queue.begin_step(Engine.get_physics_frames())
	if case_name == "blast_then_burst":
		queue.enqueue_wave(blast_intent)
	queue.enqueue_wave(burst_intent)
	if case_name == "burst_then_blast":
		queue.enqueue_wave(blast_intent)
	elif case_name == "burst_stack":
		queue.enqueue_wave(burst_intent)
	if not single:
		queue.enqueue_wave(burst_intent)
	queue.process_waves([barrel], ball.event_gate)
	assert_eq(queue.processed_waves, 1 if single else 3, "All wave effects are processed in one physics step")
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	var speed := barrel.linear_velocity.length()
	if single:
		assert_false(barrel.is_detonated, "One natural burst pushes a live barrel without detonating it")
		assert_approx(speed, 14.0 * 0.6 / barrel.mass, 0.05, "An unclipped burst retains its physical impulse")
		assert_eq(int(barrel.get_meta("debris_speed_clips", 0)), 0, "An unclipped wave does not count as a clip")
	else:
		assert_approx(speed, ExplosiveBarrel.MAX_SHOCKWAVE_SPEED, 0.05, "Jolt applies the shared capping budget (%s)" % case_name)
		assert_eq(int(barrel.get_meta("debris_speed_clips", 0)), 2, "Both clipped requests use the same diagnostics (%s)" % case_name)
	if case_name == "burst_stack":
		barrel.linear_velocity = Vector3.RIGHT * 28.0
		await scene_tree.physics_frame
		barrel.apply_burst_push(burst, Vector3.RIGHT * 6.0)
		await scene_tree.physics_frame
		await scene_tree.physics_frame
		assert_approx(barrel.linear_velocity.x, ExplosiveBarrel.MAX_SHOCKWAVE_SPEED, 0.05, "A later step can use the remaining budget above its new incoming speed")
		assert_eq(int(barrel.get_meta("debris_speed_clips", 0)), 3, "The later clipped push increments the same counter")
	await _clean_up(world)


func test_passive_ball_knocks_down_monster() -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.RIGHT * 1.6)
	var source := _spawn_review_barrel(world, origin)
	var monster := _spawn_burst(world, origin + Vector3.RIGHT * 4.0)
	source.add_collision_exception_with(monster)
	monster.add_collision_exception_with(source)
	var contacts: Array[PhysicsEventContext] = []
	var blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.contact_snapshot_valid and ctx.source_node != null and ctx.source_node.get_ref() == monster:
			contacts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	world.track_generator.chain_reaction_controller.detonated.connect(func(ctx, _body): blasts.append(ctx))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	source.apply_burst_push(environmental, Vector3.RIGHT * 38.0)
	for frame in range(34):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not contacts.is_empty():
			break
	await scene_tree.physics_frame
	assert_gt(contacts.size(), 0, "Jolt samples the passive ball knocking into the patrol")
	if not contacts.is_empty():
		assert_gt(contacts[0].target_delta_v * monster.mass, BouncerSlime.DISLODGE_IMPULSE, "The physical knockdown exceeds the normal impulse threshold")
		assert_false(PhysicsEventGate.has_player_owner(contacts[0]), "Passive impact is not a player root")
	var armed := monster.fuse.copy_origin()
	assert_true(armed != null and not PhysicsEventGate.has_player_owner(armed), "The real passive hit arms an unowned fuse")
	assert_true(monster.is_dislodged and monster.linear_velocity.x > 0.5, "The monster keeps the solved knockdown movement")
	monster.gravity_scale = 0.0
	monster.linear_velocity = Vector3.ZERO
	await scene_tree.physics_frame
	_place_ball(ball, monster.global_position + Vector3.FORWARD * 2.0)
	ball.linear_velocity = Vector3.BACK * 12.0
	contacts.clear()
	for frame in range(14):
		await scene_tree.physics_frame
		ball._flush_pending_contact_events()
		if not contacts.is_empty():
			break
	assert_gt(contacts.size(), 0, "Jolt samples a new player contact after the passive knockdown")
	world.track_generator.chain_reaction_controller.advance(0.2)
	assert_eq(blasts.size(), 0, "Player contact cannot cause early contact detonation")
	world.track_generator.chain_reaction_controller.advance(FUSE_DELAY)
	assert_eq(blasts.size(), 1, "The passive knockdown produces a natural burst")
	if not blasts.is_empty():
		assert_false(PhysicsEventGate.has_player_owner(blasts[0]), "The natural burst remains unowned")
	assert_eq(rewards.size(), 0, "The passive knockdown grants no player rewards")
	await _clean_up(world)


func test_wind_driven_barrel_clears_without_boost(drive_crate: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3(2.0, 0.0, -3.2))
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * (3.0 if drive_crate else 0.0))
	var crate := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(crate)
	crate.global_position = origin + Vector3.RIGHT * (0.0 if drive_crate else 3.0)
	crate.gravity_scale = 0.0
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(3.0, 3.0, 1.5), "cross_right", 90.0)
	world.track_generator._spawn_entity(wind)
	wind.global_position = origin
	var hits: Array[Node] = []
	var blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.body_entered.connect(func(body): hits.append(body))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	var peak_incoming := 0.0
	var source: RigidBody3D = crate if drive_crate else barrel
	for frame in range(40):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
		peak_incoming = maxf(peak_incoming, source.linear_velocity.x)
	assert_gt(peak_incoming, 3.0, "Wind alone drives the impact source")
	assert_true(hits.has(crate), "Jolt reports a barrel-crate collision driven by wind")
	assert_eq(blasts.size(), 1, "The wind-driven collision detonates once and clears the obstacle")
	assert_gt(absf(crate.linear_velocity.x), 1.0, "The crate keeps mechanical clearing momentum")
	if not blasts.is_empty():
		assert_lt(ball.global_position.distance_to(blasts[0].world_pos), ExplosiveBarrel.BLAST_RADIUS, "The stationary player is within barrel boost range")
		assert_true(blasts[0].owner == null and blasts[0].source_kind == "environment", "Wind provenance survives the real barrel collision")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 0, "Wind clearing does not add scripted player propulsion")
	assert_eq(rewards.size(), 0, "Wind clearing grants no player reward")
	await _clean_up(world)


func test_wind_obstacle_relays_to_barrel(use_brute: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3(2.0, 0.0, -3.2))
	var source: RigidBody3D = TrackEntityFactory.create_shield_brute(Vector3.ZERO) if use_brute else TrackEntityFactory.create_wooden_pin(Vector3.ZERO)
	world.track_generator._spawn_entity(source)
	source.global_position = center
	source.gravity_scale = 0.0
	var barrel := _spawn_review_barrel(world, center + Vector3.RIGHT * 3.2)
	var wind := TrackEntityFactory.create_wind_zone(Vector3.ZERO, Vector3(3.0, 3.0, 1.5), "cross_right", 440.0 if use_brute else 42.0)
	world.track_generator._spawn_entity(wind)
	wind.global_position = center
	var hits: Array[Node] = []
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	barrel.body_entered.connect(func(body): hits.append(body))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	for frame in range(50):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_false(wind.overlaps_body(barrel), "The live barrel is outside the wind area")
	assert_true(hits.has(source), "Jolt observes the wind-driven relay hitting the barrel")
	assert_eq(blasts.size(), 1, "The wind-driven relay clears the barrel once")
	if not blasts.is_empty():
		assert_lt(ball.global_position.distance_to(blasts[0].world_pos), ExplosiveBarrel.BLAST_RADIUS, "The player is within legacy boost range")
		assert_eq(blasts[0].source_kind, "environment", "The wind-driven relay keeps environmental attribution")
	ball.resolve_effects()
	assert_eq(rewards.size(), 0, "Wind relays award no player events")
	assert_false(receipts.any(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0), "Wind relays award no scripted boost")
	await _clean_up(world)


func test_player_debris_takes_over_marked_monster() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3(2.0, 0.0, -3.2))
	var debris := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(debris)
	debris.global_position = center + Vector3.LEFT * 2.5
	debris.gravity_scale = 0.0
	var monster := KnockdownProbe.new()
	monster.set_meta("entity_id", "fixture:marked-monster")
	world.track_generator._spawn_entity(monster)
	monster.global_position = center
	monster.configure({"patrol_origin": monster.position})
	var barrel := _spawn_review_barrel(world, center + Vector3.RIGHT * 3.7)
	debris.add_collision_exception_with(barrel)
	barrel.add_collision_exception_with(debris)
	monster.ram = debris
	monster.barrel = barrel
	var blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	PhysicsEventGate.apply_wave_impulse(monster, environmental, Vector3.RIGHT * 0.1)
	await scene_tree.physics_frame
	assert_true(PhysicsEventGate.has_environment_motion(monster) and monster.is_patrolling, "A weak environment push marks but does not dislodge the monster")
	var player_root := ball.make_event_context()
	player_root.speed = 18.0
	player_root.root_event_id = "fixture:debris-to-marked-monster"
	ball.claim_entity_motion(debris, player_root)
	debris.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(20):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_gt(monster.ram_tick, -1, "Jolt samples independent player debris hitting the monster")
	var fuse_origin := monster.fuse.copy_origin()
	assert_true(fuse_origin != null and fuse_origin.root_event_id == player_root.root_event_id, "The native knockdown arms the fuse with the player's root")
	var motion_root := PhysicsEventGate.motion_context(monster)
	assert_true(motion_root != null and motion_root.root_event_id == player_root.root_event_id, "The monster's solved motion inherits the same player root")
	assert_false(PhysicsEventGate.has_environment_motion(monster), "The old environment motion does not override the new incoming source")
	monster.gravity_scale = 0.0
	for frame in range(32):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_gt(monster.barrel_tick, monster.ram_tick, "A later real monster-barrel contact triggers the blast")
	assert_eq(blasts.size(), 1, "The monster detonates the barrel once")
	if not blasts.is_empty():
		assert_eq(blasts[0].root_event_id, player_root.root_event_id, "The barrel inherits the monster's current player root")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 1, "The legitimate player relay yields exactly one barrel boost")
	assert_false(rewards.any(func(ctx): return ctx.entity_id == PhysicsEventGate.stable_id(monster)), "The motion takeover does not retroactively reward the historic environment displacement")
	await _clean_up(world)


func test_environment_barrel_hits_passive_player() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.RIGHT * 3.2)
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 1.4)
	var blasts: Array[PhysicsEventContext] = []
	var contacts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	var rewards: Array[PhysicsEventContext] = []
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.contact_snapshot.connect(func(ctx):
		if ctx.kind == "barrel" and ctx.contact_snapshot_valid:
			contacts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	barrel.apply_burst_push(environmental, Vector3.RIGHT * 16.0)
	for frame in range(20):
		await scene_tree.physics_frame
		if not contacts.is_empty() and not blasts.is_empty():
			break
	assert_gt(contacts.size(), 0, "Jolt samples the oncoming barrel hitting the player")
	if not contacts.is_empty():
		assert_approx(contacts[0].pre_velocity.x, 0.0, 0.06, "The player had no incoming motion toward the barrel")
		assert_gt(contacts[0].post_velocity.x, 1.0, "Jolt transfers momentum to the passive player")
	assert_eq(blasts.size(), 1, "The passive collision still detonates and clears the live barrel")
	if not blasts.is_empty():
		assert_true(blasts[0].owner == null and blasts[0].source_kind == "environment", "Passive player contact keeps environmental ownership")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), 0, "No scripted barrel propulsion is earned by a passive impact")
	assert_eq(rewards.size(), 0, "A passive collision emits no player reward")
	await _clean_up(world)


func test_same_step_knockdown_reaches_passive_player() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var center := Vector3(30, 12, 0)
	_place_ball(ball, center + Vector3.RIGHT * 1.175)
	var ram := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(ram)
	ram.global_position = center + Vector3.LEFT * 3.0
	ram.gravity_scale = 0.0
	ram.mass = 8.0
	var monster := KnockdownProbe.new()
	world.track_generator._spawn_entity(monster)
	monster.global_position = center
	monster.configure({"patrol_origin": monster.position})
	monster.ram = ram
	monster.barrel = ball
	var contacts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	var blasts: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.source_node != null and ctx.source_node.get_ref() == monster and ctx.contact_snapshot_valid:
			contacts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	world.track_generator.chain_reaction_controller.detonated.connect(func(ctx, _body): blasts.append(ctx))
	await scene_tree.physics_frame
	_place_ball(ball, center + Vector3.RIGHT * 1.0)
	ram.global_position = center + Vector3.LEFT * 1.22
	ram.mass = 20.0
	ram.linear_velocity = Vector3.RIGHT * 20.0
	ball.physics_material_override.bounce = 0.0
	monster.physics_material_override.bounce = 0.0
	ram.physics_material_override.bounce = 0.0
	ball.mass = 30.0
	ball.linear_velocity = Vector3.LEFT * 0.95
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	assert_gt(monster.ram_tick, -1, "The unowned ram actually hits the patrol")
	assert_eq(monster.barrel_tick, monster.ram_tick, "The real ram and player impulses occur in the same step")
	assert_gt(monster.other_impulse, BouncerSlime.DISLODGE_IMPULSE, "The passive contact has enough solver impulse to meet the raw knockdown threshold")
	assert_gt(contacts.size(), 0, "Jolt samples the monster striking the player")
	if not contacts.is_empty():
		assert_lt(-contacts[0].pre_velocity.x, 1.0, "The player has no qualifying incoming motion toward the monster")
		assert_gt(contacts[0].post_velocity.x, 1.0, "The solver pushes the player passively")
	assert_true(monster.is_dislodged, "The environment hits hard enough to arm the monster")
	var fuse_origin := monster.fuse.copy_origin()
	assert_true(fuse_origin != null and fuse_origin.owner == null, "A passive player contact cannot own the armed fuse")
	_advance(world, FUSE_DELAY)
	assert_eq(blasts.size(), 1, "The environment knockdown still produces a burst")
	if not blasts.is_empty():
		assert_true(blasts[0].owner == null and blasts[0].source_kind == "environment", "A passive player contact cannot become the fuse's root")
	assert_eq(rewards.size(), 0, "A passive player contact cannot award a smash")
	await _clean_up(world)


func test_environment_barrel_crate_reaches_passive_player(same_step: bool) -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.RIGHT * (3.43 if same_step else 3.65))
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 1.422)
	var crate := RelayCrateProbe.new()
	world.track_generator._spawn_entity(crate)
	crate.global_position = origin + Vector3.RIGHT * 2.40
	crate.gravity_scale = 0.0
	crate.first = barrel
	crate.second = ball
	crate.solver_order = []
	var contacts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.source_node != null and ctx.source_node.get_ref() == crate and ctx.contact_snapshot_valid:
			contacts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.synergy_bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("impact_drive"))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	if same_step:
		# Sub-threshold closing speeds keep both Jolt constraints active in one step.
		ball.mass = 10.0
		ball.linear_velocity = Vector3.LEFT * 0.95
		crate.linear_velocity = Vector3.RIGHT * 0.95
	barrel.apply_burst_push(environmental, Vector3.RIGHT * 24.0)
	for frame in range(8):
		await scene_tree.physics_frame
		if not contacts.is_empty():
			break
	assert_gt(crate.first_tick, -1, "Jolt samples the environment barrel hitting the relay crate")
	assert_gt(crate.second_tick, -1, "Jolt samples the relay crate hitting the player")
	assert_eq(crate.second_tick - crate.first_tick, 0 if same_step else 1, "The relay transfers momentum in the chosen solver step")
	assert_gt(contacts.size(), 0, "The player's solver snapshot contains the real crate impact")
	if not contacts.is_empty():
		if not same_step:
			assert_approx(contacts[0].pre_velocity.x, 0.0, 0.06, "The player is stationary before the delayed relay")
		assert_lt(-contacts[0].pre_velocity.x, 1.0, "The player has no qualifying incoming motion before the relay hits")
		assert_gt(contacts[0].post_velocity.x - contacts[0].pre_velocity.x, 0.075, "The passive player keeps the solver's mechanical momentum")
		assert_gt(contacts[0].target_delta_v, 1.5, "The same impulse would meet the raw smash threshold")
	assert_eq(rewards.size(), 0, "The environment relay produces no player smash or reward")
	assert_false(crate.has_meta("player_owned_root"), "Passive contact does not claim the relay crate for the player")
	assert_true(PhysicsEventGate.has_environment_motion(crate), "The relay keeps its environment provenance after hitting the player")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.applied_delta_v > 0.0).size(), 0, "The environment relay adds no scripted forward propulsion")
	await _clean_up(world)


func test_active_player_hits_environment_marked_crate() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3.LEFT * 2.5)
	var crate := TrackEntityFactory.create_crate(Vector3.ZERO)
	world.track_generator._spawn_entity(crate)
	crate.global_position = origin
	crate.gravity_scale = 0.0
	var rewards: Array[PhysicsEventContext] = []
	ball.normalized_event.connect(func(ctx):
		if ctx.entity_id == PhysicsEventGate.stable_id(crate) and ctx.event_name == "smash":
			rewards.append(ctx))
	await scene_tree.physics_frame
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	PhysicsEventGate.apply_wave_impulse(crate, environmental, Vector3.RIGHT * 0.1)
	await scene_tree.physics_frame
	assert_true(PhysicsEventGate.has_environment_motion(crate), "The crate still has historical environment motion")
	ball.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(12):
		await scene_tree.physics_frame
	assert_eq(rewards.size(), 1, "A later independent incoming player impact still yields one direct smash")
	var root := PhysicsEventGate.motion_context(crate)
	assert_true(root != null and root.source_kind == "direct", "The active player impact replaces the historical motion source")
	await _clean_up(world)


func test_historical_environment_crate_relay(incoming_player_debris: bool, superseded_by: String = "", fill_budget: bool = false, already_rewarded: bool = false) -> void:
	var world := _make_world()
	var ball := world.player_ball
	ball.set_physics_process(false)
	var origin := Vector3(30, 12, 0)
	_place_ball(ball, origin + Vector3(3.0, 0.0, -3.2))
	var relay := RelayCrateProbe.new()
	var debris := TrackEntityFactory.create_crate(Vector3.ZERO, "medium" if incoming_player_debris else "light")
	if not incoming_player_debris:
		relay.configure_tier("medium")
	for crate in [relay, debris]:
		world.track_generator._spawn_entity(crate)
		crate.gravity_scale = 0.0
	relay.global_position = origin
	debris.global_position = origin + Vector3.RIGHT * (-2.5 if incoming_player_debris else 2.5)
	var barrel := _spawn_review_barrel(world, origin + Vector3.RIGHT * 4.1)
	barrel.add_collision_exception_with(debris)
	debris.add_collision_exception_with(barrel)
	relay.first = debris
	relay.second = barrel
	relay.solver_order = []
	var rewards: Array[PhysicsEventContext] = []
	var blasts: Array[PhysicsEventContext] = []
	var receipts: Array[Dictionary] = []
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	barrel.barrel_exploded.connect(func(ctx, _body): blasts.append(ctx))
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	await scene_tree.physics_frame
	var relay_id := PhysicsEventGate.stable_id(relay)
	if already_rewarded:
		_place_ball(ball, origin + Vector3(0, 0, -2.0))
		ball.linear_velocity = Vector3.BACK * 18.0
		for frame in range(12):
			await scene_tree.physics_frame
			ball._flush_pending_contact_events()
			if not rewards.is_empty():
				break
		assert_eq(rewards.size(), 1, "The same relay previously earned a real direct smash")
		if not rewards.is_empty():
			assert_eq(rewards[0].entity_id, relay_id, "The previous smash was on the relay")
		_place_ball(ball, origin + Vector3(3.0, 0.0, -3.2))
		relay.global_position = origin
		relay.linear_velocity = Vector3.ZERO
		relay.angular_velocity = Vector3.ZERO
	var environmental := PhysicsEventContext.new()
	environmental.clear_player_ownership()
	PhysicsEventGate.apply_wave_impulse(relay, environmental, Vector3.RIGHT * (0.1 if incoming_player_debris else 32.0))
	await scene_tree.physics_frame
	assert_true(PhysicsEventGate.has_environment_motion(relay), "An actual environment impulse establishes the relay's old provenance")
	var player_root := ball.make_event_context()
	player_root.speed = 18.0
	player_root.root_event_id = "fixture:debris-to-marked-crate"
	ball.claim_entity_motion(debris, player_root)
	if fill_budget:
		for i in range(64):
			ball.effect_queue.enqueue_wave({"position": Vector3(0, 1000, 0), "radius": 0.0, "impulse_ns": 1.0})
	if incoming_player_debris:
		debris.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(24):
		await scene_tree.physics_frame
		if relay.first_tick >= 0:
			break
	assert_gt(relay.first_tick, -1, "Jolt samples the relay colliding with player-owned debris")
	assert_false(barrel.is_detonated, "The relay has not yet reached the barrel when its ownership is settled")
	if incoming_player_debris:
		PhysicsEventGate.settle_environment_contacts()
		assert_gt(ball.effect_queue.pending_count(), 0, "The native settlement queues the independent player contact")
		await scene_tree.physics_frame
		if superseded_by == "wave":
			PhysicsEventGate.apply_wave_impulse(relay, environmental, Vector3.RIGHT)
		elif superseded_by == "collision":
			var ram := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
			world.track_generator._spawn_entity(ram)
			ram.global_position = relay.global_position + Vector3.LEFT * 1.4
			ram.gravity_scale = 0.0
			ram.add_collision_exception_with(debris)
			debris.add_collision_exception_with(ram)
			ram.add_collision_exception_with(barrel)
			barrel.add_collision_exception_with(ram)
			var hits: Array[Node] = []
			ram.body_entered.connect(func(body): hits.append(body))
			PhysicsEventGate.apply_wave_impulse(ram, environmental, Vector3.RIGHT * 54.0)
			for frame in range(8):
				await scene_tree.physics_frame
				if hits.has(relay):
					break
			assert_true(hits.has(relay), "A new environmental ram hits the already marked relay before the old contact resolves")
			assert_false(barrel.is_detonated, "The superseding collision precedes the final barrel")
		elif superseded_by == "relay":
			var revision_before := PhysicsEventGate.environment_motion_revision(relay)
			var middle := RelayCrateProbe.new()
			var ram := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
			for body in [middle, ram]:
				world.track_generator._spawn_entity(body)
				body.gravity_scale = 0.0
				body.max_contacts_reported = 16
				body.add_collision_exception_with(debris)
				debris.add_collision_exception_with(body)
				body.add_collision_exception_with(barrel)
				barrel.add_collision_exception_with(body)
			middle.first = ram
			middle.second = relay
			middle.solver_order = []
			middle.global_position = relay.global_position + Vector3.LEFT * 0.955
			ram.global_position = middle.global_position + Vector3.LEFT * 1.07
			relay.linear_velocity = Vector3.LEFT * 0.9
			PhysicsEventGate.record_environment_motion(middle)
			PhysicsEventGate.apply_wave_impulse(ram, environmental, Vector3.RIGHT * 54.0)
			for frame in range(4):
				await scene_tree.physics_frame
				if middle.second_tick >= 0:
					break
			assert_gt(middle.first_tick, -1, "Jolt samples the environmental source hitting the marked intermediate crate")
			assert_eq(middle.first_tick, middle.second_tick, "Both environment relay contacts hit within one Jolt step")
			assert_false(barrel.is_detonated, "Both relay contacts precede the final barrel")
			PhysicsEventGate.settle_environment_contacts()
			assert_lt(PhysicsEventGate._incoming_speed(middle.get_instance_id(), relay.get_instance_id()), PhysicsEventGate.MIN_INCOMING_SPEED, "The middle crate only transfers incoming momentum")
			assert_gt(PhysicsEventGate.environment_motion_revision(relay), revision_before, "Same-step environment relay refreshes the already marked target")
		ball.resolve_effects()
		if fill_budget:
			assert_true(ball.effect_queue.pending_count() > 0, "The real debris contact is still pending after the 64-item budget")
	var player_relay := incoming_player_debris and superseded_by.is_empty()
	var new_root := PhysicsEventGate.motion_context(relay)
	if player_relay:
		assert_true(new_root != null and new_root.root_event_id == player_root.root_event_id, "Independently incoming debris gives the relay its player root")
		assert_false(PhysicsEventGate.has_environment_motion(relay), "The current player source replaces historic environment motion")
	else:
		assert_true(new_root == null, "A stationary or superseded debris contact cannot give the relay a player root")
		assert_true(PhysicsEventGate.has_environment_motion(relay), "The environment incident keeps its real source")
	assert_eq(rewards.size(), int(already_rewarded), "Inheriting the root does not award an old environment-displaced target")
	for frame in range(55):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_gt(relay.second_tick, relay.first_tick, "Only a later native collision between the relay and barrel can set off the barrel")
	assert_eq(blasts.size(), 1, "The relay sets off the barrel once")
	if fill_budget:
		assert_gt(ball.effect_queue.pending_count(), 0, "The barrel settles even though the game's effect queue was not drained")
	if not blasts.is_empty():
		assert_eq(blasts[0].root_event_id, player_root.root_event_id if player_relay else "", "The barrel inherits only a current incoming player root")
		assert_eq(PhysicsEventGate.has_player_owner(blasts[0]), player_relay, "The barrel preserves the relay's current provenance")
	ball.resolve_effects()
	assert_eq(receipts.filter(func(receipt): return receipt.source_id == "barrel" and receipt.applied_delta_v > 0.0).size(), int(player_relay), "Only a verified player relay grants one barrel boost")
	assert_eq(rewards.filter(func(ctx): return ctx.entity_id == relay_id).size(), int(already_rewarded), "The later blast does not retroactively award a smash on the relay")
	await _clean_up(world)


func _spawn_review_barrel(world: GameWorld3D, at: Vector3) -> ExplosiveBarrel:
	var barrel := TrackEntityFactory.create_explosive_barrel(Vector3.ZERO)
	world.track_generator._spawn_entity(barrel)
	barrel.global_position = at
	barrel.gravity_scale = 0.0
	return barrel


func test_burst_clears_during_rescue() -> void:
	var world := _make_world()
	var ball := world.player_ball
	var monster := _spawn_burst(world, Vector3(30, -12, 0))
	_place_ball(ball, Vector3(27, -12, 0))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3.RIGHT * 18.0
	for frame in range(25):
		await scene_tree.physics_frame
		if monster.is_dislodged:
			break
	assert_true(monster.is_dislodged, "The player arms the burst before falling")
	monster.gravity_scale = 0.0
	var target := TrackEntityFactory.create_crate(Vector3.ZERO, "medium")
	world.track_generator._spawn_entity(target)
	target.global_position = Vector3(35.8, -12, 2.2)
	target.gravity_scale = 0.0
	_place_ball(ball, Vector3(34, -12, -2.8))
	var blasts: Array[PhysicsEventContext] = []
	var rewards: Array[PhysicsEventContext] = []
	var boosts: Array[Dictionary] = []
	ball.effect_queue.wave_processed.connect(func(ctx): blasts.append(ctx))
	ball.normalized_event.connect(func(ctx): rewards.append(ctx))
	ball.effect_receipt.connect(func(receipt): boosts.append(receipt))
	ball.notify_external_boost(12.0, ball.global_position, "", "fixture:pre-rescue")
	world.set_physics_process(true)
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	assert_true(ball.is_respawning, "A real falling position enters the ball's rescue path")
	world.request_pause()
	for frame in range(45):
		await scene_tree.physics_frame
	assert_false(monster.is_detonated, "Pause freezes an active fuse even during rescue")
	assert_eq(blasts.size(), 0, "Pause does not process a rescue wave")
	world.resume_from_pause()
	for frame in range(50):
		await scene_tree.physics_frame
		if not blasts.is_empty():
			break
	assert_true(ball.is_respawning, "Rescue has not completed when the clearing wave must run")
	assert_true(monster.is_detonated, "The fuse still expires during rescue")
	assert_eq(blasts.size(), 1, "The natural clearing wave runs before player recovery")
	if not blasts.is_empty():
		assert_true(blasts[0].owner == null and blasts[0].source_kind == "environment", "Rescue removes player ownership from the clearing wave")
		assert_lt(ball.global_position.distance_to(blasts[0].world_pos), blasts[0].wave_radius, "The rescuing player is nearby")
	await scene_tree.physics_frame
	assert_gt(target.linear_velocity.length(), 0.5, "The rescue-time clearing wave actually pushes nearby debris in Jolt")
	assert_eq(rewards.size(), 0, "Rescue-time clearing grants no player rewards")
	assert_false(boosts.any(func(receipt): return receipt.applied_delta_v > 0.0), "Rescue-time clearing grants no forward impulse")
	assert_true(boosts.any(func(receipt): return receipt.source_id == "fixture:pre-rescue" and receipt.cancelled_reason == "rescue"), "Rescue still cancels queued player boosts")
	assert_approx(ball.linear_velocity.length(), 0.0, 0.01, "The ball remains stationary during rescue")
	await _clean_up(world)


func test_queued_burst_cancels_when_recycled() -> void:
	var world := _make_world()
	var track := world.track_generator
	var ball := world.player_ball
	ball.set_physics_process(false)
	var monster := _spawn_burst(world, Vector3(30, 12, 0))
	monster.set_meta("chunk_index", track.active_chunks[0].get_meta("chunk_index"))
	var target := TrackEntityFactory.create_crate(Vector3.ZERO)
	track._spawn_entity(target)
	target.global_position = monster.global_position + Vector3.RIGHT * 2.0
	target.gravity_scale = 0.0
	var bursts: Array[PhysicsEventContext] = []
	ball.effect_queue.wave_processed.connect(func(ctx):
		if ctx.kind == PhysicsEventContext.CHAIN_BURST:
			bursts.append(ctx))
	assert_true(monster.on_ball_physical_impact(3.0), "Fixture arms the source")
	await scene_tree.physics_frame
	var queue := ball.effect_queue
	queue.begin_step(Engine.get_physics_frames())
	for index in range(64):
		queue.enqueue_wave({"position": Vector3.ZERO})
	var no_targets: Array[Node3D] = []
	queue.process_waves(no_targets, ball.event_gate)
	track.chain_reaction_controller.advance(FUSE_DELAY)
	assert_eq(queue.pending_count(), 1, "The budget carries the committed blast into the next step")
	track.update_window(track.total_length + 100.0, track.total_length + 100.0)
	assert_false(is_instance_valid(monster), "Streaming recycles the already detonated source")
	await scene_tree.physics_frame
	queue.begin_step(Engine.get_physics_frames())
	queue.process_waves(no_targets, ball.event_gate)
	assert_eq(queue.pending_count(), 0, "The next physics step drains the recycled wave")
	assert_eq(bursts.size(), 0, "Recycled source is never emitted as a processed wave")
	assert_true(queue.take_cancelled().any(func(receipt): return receipt.source_id == "chain_burst" and receipt.cancelled_reason == "recycled"), "Recycling the queued source emits a cancellation receipt")
	assert_approx(target.linear_velocity.length(), 0.0, 0.01, "No phantom burst moves a still-live target")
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


func test_encounter_fixture_restarts_initial_state() -> void:
	var script_path := "res://tests/fixtures/chain_run_fixture.gd"
	assert_true(ResourceLoader.exists(script_path), "The fixed encounter fixture can be loaded")
	if not ResourceLoader.exists(script_path):
		return
	var fixture: Node3D = load(script_path).new()
	scene_tree.root.add_child(fixture)
	var cards: Array[String] = []
	fixture.setup_case("encounter_hit", 1001, "sphere", cards, 12.0)
	fixture.set_physics_process(false)
	var first_layout: Dictionary = fixture.initial_layout()
	var first_result: Dictionary = fixture.sample_result()
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	fixture.setup_case("encounter_hit", 1001, "sphere", cards, 12.0)
	assert_eq(fixture.initial_layout(), first_layout, "Restart restores the layout and patrol initial state")
	assert_eq(fixture.sample_result(), first_result, "Restart clears measurement state")
	fixture.setup_case("encounter_bypass", 1001, "sphere", cards, 12.0)
	assert_eq(fixture.initial_layout(), first_layout, "Hit and bypass start with the same layout and measurement gate")
	fixture.queue_free()
	await scene_tree.process_frame


func test_encounter_start_phase_is_consistent() -> void:
	var fixture := ChainRunFixture.new()
	scene_tree.root.add_child(fixture)
	fixture.set_physics_process(false)
	var cards: Array[String] = []
	# Build the first run between physics ticks and later runs from physics_frame,
	# as the probe does when it switches cases or shapes.
	await scene_tree.process_frame
	for shape in ChainRunFixture.SHAPES:
		for case_id in ChainRunFixture.CASES:
			fixture.setup_case(case_id, 1001, shape, cards, 12.0)
			while not fixture.is_finished():
				await scene_tree.physics_frame
			var result := fixture.sample_result()
			var first_input: Dictionary = result.timeline.filter(func(row): return row.kind == "input")[0]
			var entry: Vector3 = fixture.initial_layout().entry
			assert_approx(float(first_input.t), 0.0, 0.00001, "%s/%s applies its first input at t=0" % [shape, case_id])
			assert_true(Vector3(first_input.position[0], first_input.position[1], first_input.position[2]).is_equal_approx(entry),
				"%s/%s first samples the actual entry plane" % [shape, case_id])
			assert_approx(float(first_input.axis), 0.32 if case_id == "encounter_hit" else -0.78, 0.00001, "The first input uses the case pulse")
			var velocity: Array = first_input.get("velocity", [])
			assert_true(velocity.size() == 3 and Vector3(velocity[0], velocity[1], velocity[2]).is_equal_approx(Vector3.FORWARD * 12.0),
				"All runs sample the same track-local velocity before input")
			var after: Dictionary = result.get("first_step", {})
			assert_approx(float(after.get("t", -1.0)), 1.0 / 60.0, 0.00001, "The first solved step is sampled one tick after input")
			assert_true(after.has("position") and float(after.position[2]) < -0.15,
				"Jolt advances from the entry after, not before, the first timed input")
			assert_true(after.has("velocity") and float(after.velocity[0]) * float(first_input.axis) > 0.0,
				"The first solved step already contains the intended lateral input")
	fixture.queue_free()
	await scene_tree.process_frame


func test_encounter_counts_only_burst_caused_smashes() -> void:
	var fixture := ChainRunFixture.new()
	scene_tree.root.add_child(fixture)
	var cards: Array[String] = []
	fixture.setup_case("encounter_hit", 1001, "sphere", cards, 12.0)
	var before := fixture.player_ball.make_event_context()
	before.owner = weakref(fixture.player_ball)
	before.root_event_id = "fixture:shared-root"
	before.source_kind = "derived"
	before.event_name = "smash"
	before.entity_id = "fixture:before"
	fixture._observe_event(before)
	var burst := before.copy_context()
	burst.kind = PhysicsEventContext.CHAIN_BURST
	burst.entity_id = "encounter:burst"
	burst.parent_event_id = "fixture:burst-event"
	fixture._observe_wave(burst)
	assert_eq(fixture.telemetry.chain_target_ids(), [], "A same-root smash before the burst cannot be credited retroactively")
	var unrelated := before.copy_context()
	unrelated.entity_id = "fixture:unrelated-after"
	fixture._observe_event(unrelated)
	assert_eq(fixture.telemetry.chain_target_ids(), [], "A later smash with only a shared root is not caused by the burst")
	var after := before.copy_context()
	after.entity_id = "fixture:burst-target"
	after.parent_event_id = burst.parent_event_id
	var wrong_root := after.copy_context()
	wrong_root.entity_id = "fixture:wrong-root"
	wrong_root.root_event_id = "fixture:independent"
	fixture._observe_event(wrong_root)
	fixture._observe_event(after)
	fixture._observe_event(after)
	assert_eq(fixture.telemetry.chain_target_ids(), ["fixture:burst-target"], "A confirmed burst descendant counts once")
	fixture.queue_free()
	await scene_tree.process_frame


func test_temporary_slime_removal_releases_slowdown() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	ball.gravity_scale = 0.0
	ball.set_physics_process(false)
	var temporary := TrackEntityFactory.create_slime_zone(Vector3.ZERO)
	var persistent := TrackEntityFactory.create_slime_zone(Vector3.ZERO)
	if temporary.has_method("advance_lifetime"):
		temporary.set("lifetime_s", 1.5)
	root.add_child(temporary)
	root.add_child(persistent)
	for _frame in range(4):
		await scene_tree.physics_frame
	var can_expire := temporary.has_method("advance_lifetime")
	assert_true(can_expire, "Slime has a temporary lifetime API")
	assert_eq(ball._slime_zone_count, 2, "Two actual overlapping Jolt areas register independently")
	if can_expire:
		temporary.call("advance_lifetime", 1.5)
		persistent.call("advance_lifetime", 15.0)
	assert_eq(ball._slime_zone_count, 1, "Expiry releases only its own overlap immediately")
	assert_false(persistent.is_queued_for_deletion(), "Static slime does not expire")
	persistent.free()
	assert_eq(ball._slime_zone_count, 0, "Recycling the last area while occupied releases the remaining slowdown")
	root.queue_free()
	await scene_tree.process_frame


func test_patrol_slime_is_bounded_and_stops_on_knockdown() -> void:
	var world := _make_world()
	var monster := _spawn_burst(world, Vector3(30, 12, 0), "fixture:trail",
		{"patrol_half_range": 2.5, "initial_direction": 1.0})
	var peak := 0
	var first_patch: WeakRef
	var first_position := Vector3.ZERO
	for _frame in range(75):
		await scene_tree.physics_frame
		var patches := monster.get_children().filter(func(child): return child is SlimeZone)
		peak = maxi(peak, patches.size())
		if first_patch == null and not patches.is_empty():
			first_patch = weakref(patches[0])
			first_position = patches[0].global_position
	assert_gt(peak, 0, "Patrol distance samples produce temporary slime")
	assert_true(peak <= ChainMonster.MAX_TRAIL_ZONES, "A patrolling monster respects its live patch cap")
	if first_patch != null and first_patch.get_ref() != null:
		assert_eq(first_patch.get_ref().global_position, first_position, "A laid patch stays in place during patrol")
	assert_true(monster.on_ball_physical_impact(3.0), "The monster leaves patrol")
	for _frame in range(100):
		await scene_tree.physics_frame
	assert_eq(monster.get_children().filter(func(child): return child is SlimeZone).size(), 0,
		"Existing patches expire without being replenished by a knocked-down monster")
	await _clean_up(world)


func _make_world() -> GameWorld3D:
	var world := GameWorld3D.new()
	scene_tree.root.add_child(world)
	world.restart_run(1001)
	# Native bodies keep stepping; the fixture explicitly advances the gameplay clock.
	world.set_physics_process(false)
	return world


func test_seeded_chain_monster_patrol() -> void:
	var world := _make_world()
	var generator := world.track_generator
	var directions: Dictionary = {}
	var ranges: Dictionary = {}
	var first := _spawn_seeded_patrol(generator, "fixture:patrol")
	var initial_patrol := Vector2(first.initial_direction, first.patrol_half_range)
	var other := _spawn_seeded_patrol(generator, "fixture:other-patrol")
	assert_true(Vector2(other.initial_direction, other.patrol_half_range) != initial_patrol, "Stable entity IDs vary patrols within the same level")
	for seed_value in [1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009]:
		generator.generate_track(1, seed_value)
		var monster := _spawn_seeded_patrol(generator, "fixture:patrol")
		directions[monster.initial_direction] = true
		ranges[monster.patrol_half_range] = true
	assert_eq(directions.size(), 2, "Different run seeds allow both patrol directions")
	assert_gt(ranges.size(), 1, "Different run seeds allow different patrol ranges")
	assert_gt(initial_patrol.y, 0.0, "The default generated chain monster patrols a nonzero span")
	generator.generate_track(1, 1001)
	var repeat := _spawn_seeded_patrol(generator, "fixture:patrol")
	assert_eq(Vector2(repeat.initial_direction, repeat.patrol_half_range), initial_patrol, "Rebuilding the same level and seed exactly reproduces the patrol")
	var explicit := _spawn_seeded_patrol(generator, "fixture:explicit-patrol", {"initial_direction": -1.0, "patrol_half_range": 0.0})
	assert_eq(Vector2(explicit.initial_direction, explicit.patrol_half_range), Vector2(-1.0, 0.0), "Explicit stationary patrol and direction still override generated defaults")
	var direction_override := _spawn_seeded_patrol(generator, "fixture:patrol", {"initial_direction": -initial_patrol.x})
	assert_eq(direction_override.initial_direction, -initial_patrol.x, "An explicit direction overrides only the generated direction")
	assert_eq(direction_override.patrol_half_range, initial_patrol.y, "The unspecified range uses the same seeded default")
	await _clean_up(world)


func _spawn_seeded_patrol(generator: TrackGenerator3D, id: String, spec: Dictionary = {}) -> ChainMonster:
	var monster := TrackEntityFactory.create_chain_monster(Vector3(30, 12, 0), spec)
	monster.set_meta("entity_id", id)
	generator._spawn_entity(monster)
	return monster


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


class RelayCrateProbe extends CrateObstacle:
	var first: RigidBody3D
	var second: RigidBody3D
	var first_tick := -1
	var second_tick := -1
	var solver_order: Array[String]

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		super._integrate_forces(state)
		for i in range(state.get_contact_count()):
			if state.get_contact_impulse(i).length_squared() <= 0.000001:
				continue
			var other := state.get_contact_collider_object(i)
			if other == first and first_tick < 0:
				first_tick = Engine.get_physics_frames()
				solver_order.append("relay")
			elif other == second and second_tick < 0:
				second_tick = Engine.get_physics_frames()


class NativeBarrelProbe extends ExplosiveBarrel:
	var label: String
	var solver_order: Array[String]

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		super._integrate_forces(state)
		for i in range(state.get_contact_count()):
			if state.get_contact_collider_object(i) is RelayCrateProbe and state.get_contact_impulse(i).length_squared() > 0.000001:
				if not solver_order.has(label):
					solver_order.append(label)
				break


class MultiContactBarrelProbe extends ExplosiveBarrel:
	var debris: RigidBody3D
	var side: RigidBody3D
	var debris_tick := -1
	var side_impulses: Dictionary = {}

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		super._integrate_forces(state)
		var tick := Engine.get_physics_frames()
		for i in range(state.get_contact_count()):
			var other := state.get_contact_collider_object(i)
			var impulse := state.get_contact_impulse(i)
			if other == debris and impulse.length_squared() > 0.000001 and debris_tick < 0:
				debris_tick = tick
			elif other == side:
				side_impulses[tick] = float(side_impulses.get(tick, 0.0)) + impulse.length()


class KnockdownProbe extends ChainMonster:
	var ram: RigidBody3D
	var barrel: RigidBody3D
	var ram_tick := -1
	var barrel_tick := -1
	var other_impulse := 0.0

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		super._integrate_forces(state)
		for i in range(state.get_contact_count()):
			if state.get_contact_impulse(i).length_squared() <= 0.000001:
				continue
			var other := state.get_contact_collider_object(i)
			if other == ram and ram_tick < 0:
				ram_tick = Engine.get_physics_frames()
			elif other == barrel and barrel_tick < 0:
				barrel_tick = Engine.get_physics_frames()
				other_impulse = state.get_contact_impulse(i).length()
