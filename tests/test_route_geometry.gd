extends TestBase


func run() -> void:
	await test_fork_has_two_surfaces_and_real_gap()
	await test_central_crossing_keeps_ignition()
	await test_central_crossing_keeps_ignition(true)
	await test_unreachable_central_flight_cannot_ignite()
	await test_flight_reaching_fork_from_approach(false)
	await test_flight_reaching_fork_from_approach(true)
	await test_fork_fall_rescue_returns_supported_anchor()
	await test_largest_chassis_clear_both_branches_and_cross()
	await test_generated_fork_probe_keeps_real_encounter()


func _fork_world() -> Dictionary:
	var gen := TrackGenerator3D.new()
	scene_tree.root.add_child(gen)
	gen.generate_track(20, 1001)
	var forks := gen.plan.records_in_range(0.0, gen.total_length).filter(func(row): return row.type == "SplitPath")
	assert_false(forks.is_empty(), "The deterministic plan includes a fork")
	var record: Dictionary = forks[0]
	gen.update_window(record.from_m, record.from_m)
	for entity in gen.active_entities:
		entity.free()
	gen.active_entities.clear()
	await scene_tree.physics_frame
	return {"gen": gen, "record": record}


func test_fork_has_two_surfaces_and_real_gap() -> void:
	var fixture := await _fork_world()
	var gen: TrackGenerator3D = fixture.gen
	var record: Dictionary = fixture.record
	var ez: float = record.entry_z
	assert_eq(record.get("branches", []).size(), 2, "Fork records describe both physical routes")
	assert_eq(record.get("reward_candidates", null), [], "Task 3 defines the empty reward slot contract")
	for branch in record.branches:
		var start := RouteGeometry.sample(branch, 0.0)
		var finish := RouteGeometry.sample(branch, branch.arc_length + 5.0)
		var middle := RouteGeometry.sample(branch, branch.arc_length * 0.5)
		assert_eq(start.origin, branch.points[0], "Route samples start on the first point")
		assert_true(finish.origin.is_equal_approx(branch.points[-1]), "Distance clamps at the far end of the arc")
		assert_true(branch.arc_length > start.origin.distance_to(finish.origin), "Distance follows the curved route")
		assert_gt((-middle.basis.z).dot(Vector3.FORWARD), 0.9, "Sample basis faces along the route")
	for x in [-3.6, 3.6]:
		for offset in [5.0, 9.0, 14.0, 20.0, 25.0]:
			assert_false(gen.support_at(Vector3(x, 0.95, ez - offset), 0.95).is_empty(), "Branch supports the largest ball through every section")
	for offset in [9.0, 14.0, 20.0, 24.0]:
		assert_true(gen.support_at(Vector3(0, 0.95, ez - offset), 0.95).is_empty(), "Central void has no collision floor or divider")
		var ray := PhysicsRayQueryParameters3D.create(gen.track_local_to_world(Vector3(0, 3.0, ez - offset)),
			gen.track_local_to_world(Vector3(0, -1.0, ez - offset)), 1)
		assert_true(gen.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),
			"An unfiltered physics ray also misses any hidden divider in the void")
	for offset in [2.0, 29.0]:
		assert_false(gen.support_at(Vector3(0, 0.95, ez - offset), 0.95).is_empty(), "Entry and merge reconnect on a wide platform")
	gen.queue_free()
	await scene_tree.process_frame


func test_central_crossing_keeps_ignition(toward_merge: bool = false) -> void:
	var fixture := await _fork_world()
	var gen: TrackGenerator3D = fixture.gen
	var ez: float = fixture.record.entry_z
	var ball := PlayerBall3D.new()
	gen.add_child(ball)
	ball.set_physics_process(false)
	var bus := PhysicsSynergyBus.new()
	ball.setup(bus)
	ball.track_reference = gen.get_track_root()
	ball.safe_flight_provider = func(): return gen.has_safe_flight_region(gen.world_to_track_local(ball.global_position))
	bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	var thrust := LateralThrustController.new()
	thrust.apply_vertical_gravity_to_space(gen.get_world_3d().space)
	var entry := Vector3(0, 1.6, ez - 15.0) if toward_merge else Vector3(-3.65, 0.9, ez - 10.0)
	ball.reset_for_track(gen.track_local_to_world(entry))
	ball.safe_floor_y = 0.0
	ball.linear_velocity = ball.get_track_basis() * (Vector3(0, 10.8, -14.0) if toward_merge else Vector3(8.9, 10.8, -8.0))
	var ignitions: Array[Dictionary] = []
	var timeline: Array[Dictionary] = []
	var clock := [0.0]
	ball.contact_snapshot.connect(func(ctx):
		var point := gen.world_to_track_local(ctx.world_pos)
		var intended := point.z <= ez - RouteGeometry.MERGE_OFFSET if toward_merge else point.x > 2.0
		if ctx.kind == "floor" and intended and not timeline.any(func(row): return row.kind == "landing"):
			timeline.append({"kind": "landing", "t": clock[0], "position": point}))
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "air_ignition" and receipt.get("applied_delta_v", 0.0) > 0.0:
			ignitions.append(receipt)
			timeline.append({"kind": "ignition", "t": clock[0], "position": gen.world_to_track_local(ball.global_position)}))
	var crossed_gap := false
	for frame in range(80):
		await scene_tree.physics_frame
		clock[0] = (frame + 1) / 60.0
		var local := gen.world_to_track_local(ball.global_position)
		if not crossed_gap and local.y > 1.0:
			var left := RouteGeometry.branch_section(fixture.record.branches[0], local.z)
			var right := RouteGeometry.branch_section(fixture.record.branches[1], local.z)
			if not left.is_empty() and not right.is_empty() and local.x > left.center.x + left.width * 0.5 \
					and local.x < right.center.x - right.width * 0.5:
				crossed_gap = true
				timeline.append({"kind": "gap_entry", "t": clock[0], "position": local})
		ball.step_ball(1.0 / 60.0, 0.0)
		if timeline.any(func(row): return row.kind == "landing"):
			break
	assert_true(crossed_gap, "The real Jolt arc goes through the central airspace")
	assert_eq(ignitions.size(), 1, "The central crossing qualifies for exactly one ignition")
	assert_eq(timeline.map(func(row): return row.kind), ["gap_entry", "ignition", "landing"],
		"The same Jolt timeline enters the gap, ignites, and contacts the intended deck")
	print("FORK FLIGHT %s %s" % ["merge" if toward_merge else "opposite", timeline])
	assert_false(gen.has_safe_flight_region(Vector3(0, -0.5, ez - 15.0)), "A ball below the fork is no longer in useful flight")
	assert_false(gen.has_safe_flight_region(Vector3(0, 2.0, gen.finish_z - 1.0)), "Flight beyond the finish is suppressed")
	gen.queue_free()
	await scene_tree.process_frame


func test_unreachable_central_flight_cannot_ignite() -> void:
	var fixture := await _fork_world()
	var gen: TrackGenerator3D = fixture.gen
	var ez: float = fixture.record.entry_z
	var ball := PlayerBall3D.new()
	gen.add_child(ball)
	ball.set_physics_process(false)
	var bus := PhysicsSynergyBus.new()
	ball.setup(bus)
	ball.track_reference = gen.get_track_root()
	ball.safe_flight_provider = func(): return gen.has_safe_flight_region(gen.world_to_track_local(ball.global_position))
	bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	LateralThrustController.new().apply_vertical_gravity_to_space(gen.get_world_3d().space)
	ball.reset_for_track(gen.track_local_to_world(Vector3(0, 1.6, ez - 8.0)))
	ball.safe_floor_y = 0.0
	ball.linear_velocity = ball.get_track_basis() * Vector3(0.0, 10.8, -4.0)
	var boosts: Array[Dictionary] = []
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "air_ignition" and receipt.get("applied_delta_v", 0.0) > 0.0:
			boosts.append(receipt))
	var was_in_envelope_at_threshold := false
	for _frame in range(120):
		await scene_tree.physics_frame
		ball.step_ball(1.0 / 60.0, 0.0)
		if ball.event_gate.air_time >= BalanceConfig.AIR_IGNITION_DELAY:
			var local := gen.world_to_track_local(ball.global_position)
			was_in_envelope_at_threshold = was_in_envelope_at_threshold or gen.has_safe_flight_region(local)
		if ball.is_respawning:
			break
	assert_true(was_in_envelope_at_threshold, "The real Jolt arc is high enough at ignition time")
	assert_true(ball.is_respawning, "The forward arc falls through the original gap before the merge")
	assert_eq(boosts.size(), 0, "Air above a real void cannot ignite without a reachable landing")
	gen.queue_free()
	await scene_tree.process_frame


func test_flight_reaching_fork_from_approach(lands_on_entry: bool) -> void:
	var fixture := await _fork_world()
	var gen: TrackGenerator3D = fixture.gen
	var ez: float = fixture.record.entry_z
	var ball := PlayerBall3D.new()
	gen.add_child(ball)
	ball.set_physics_process(false)
	var bus := PhysicsSynergyBus.new()
	ball.setup(bus)
	ball.track_reference = gen.get_track_root()
	ball.safe_flight_provider = func(): return gen.has_safe_flight_region(gen.world_to_track_local(ball.global_position))
	bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	LateralThrustController.new().apply_vertical_gravity_to_space(gen.get_world_3d().space)
	var approach := 34.0 if lands_on_entry else 26.0
	ball.reset_for_track(gen.track_local_to_world(Vector3(0, 3.1, ez + approach)))
	ball.safe_floor_y = 0.0
	ball.linear_velocity = ball.get_track_basis() * Vector3(0, 10.8, -32.0)
	var boost_positions: Array[Vector3] = []
	var entry_contacts: Array[Vector3] = []
	ball.effect_receipt.connect(func(receipt):
		if receipt.source_id == "air_ignition" and receipt.get("applied_delta_v", 0.0) > 0.0:
			boost_positions.append(gen.world_to_track_local(ball.global_position)))
	ball.contact_snapshot.connect(func(ctx):
		var point := gen.world_to_track_local(ctx.world_pos)
		if ctx.kind == "floor" and point.z <= ez and point.z > ez - RouteGeometry.ENTRY_LENGTH:
			entry_contacts.append(point))
	var threshold := Vector3.INF
	var passed_below_gap := false
	for _frame in range(120):
		await scene_tree.physics_frame
		var local := gen.world_to_track_local(ball.global_position)
		passed_below_gap = passed_below_gap or (local.y < 0.0 and absf(local.x) < 0.5 \
			and local.z < ez - RouteGeometry.ENTRY_LENGTH and local.z > ez - RouteGeometry.MERGE_OFFSET)
		ball.step_ball(1.0 / 60.0, 0.0)
		if threshold == Vector3.INF and ball.event_gate.air_time + 0.000001 >= BalanceConfig.AIR_IGNITION_DELAY:
			threshold = local
		if ball.is_respawning or not entry_contacts.is_empty():
			break
	assert_true(threshold != Vector3.INF and threshold.z > ez and gen.has_safe_flight_region(threshold),
		"The real airborne ignition threshold is reached before the fork in eligible airspace")
	if lands_on_entry:
		assert_false(entry_contacts.is_empty(), "A shorter flight reaches real support on the fork entry platform")
		assert_eq(boost_positions.size(), 1, "The approaching flight with a supported landing ignites once")
		assert_true(boost_positions.size() == 1 and boost_positions[0].z > ez, "The supported flight ignites before it enters the fork")
	else:
		assert_true(passed_below_gap and ball.is_respawning, "The approach overshoots the entry platform and falls into the central gap")
		assert_eq(boost_positions.size(), 0, "An approaching flight that will miss the fork cannot ignite")
	print("FORK APPROACH entry_landing=%s threshold_offset=%.3f ignition_count=%d" % [lands_on_entry, ez - threshold.z, boost_positions.size()])
	gen.queue_free()
	await scene_tree.process_frame


func test_fork_fall_rescue_returns_supported_anchor() -> void:
	var fixture := await _fork_world()
	var gen: TrackGenerator3D = fixture.gen
	var ez: float = fixture.record.entry_z
	var fall := Vector3(0, -9, ez - 16.0)
	var stale := Vector3(0, 1.15, ez - 14.0)
	var anchor := gen.resolve_respawn_anchor(fall, stale, 0.95)
	assert_false(gen.support_at(anchor, 0.95).is_empty(), "Rescue chooses a ray-verified floor")
	assert_true(anchor.z >= stale.z, "Rescue does not jump ahead of the saved progress")
	assert_false(anchor.is_equal_approx(stale), "The saved position over the void cannot be reused")
	var ball := PlayerBall3D.new()
	gen.add_child(ball)
	ball.set_physics_process(false)
	var bus := PhysicsSynergyBus.new()
	ball.setup(bus)
	bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("air_ignition"))
	ball.track_reference = gen.get_track_root()
	ball.safe_flight_provider = func(): return gen.has_safe_flight_region(gen.world_to_track_local(ball.global_position))
	ball.reset_for_track(gen.track_local_to_world(Vector3(0, 0.8, ez - 16.0)))
	ball.last_safe_pos = stale
	ball.safe_floor_y = 0.0
	ball.linear_velocity = Vector3.ZERO
	var receipts: Array[Dictionary] = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	for _frame in range(90):
		await scene_tree.physics_frame
		ball.step_ball(1.0 / 60.0, 0.0)
		if ball.is_respawning:
			break
	assert_true(ball.is_respawning, "A stationary ball over the real void falls into normal rescue")
	assert_false(gen.rescue_support_at(ball.last_safe_pos, ball.current_radius).is_empty(), "Live rescue records actual fork support")
	assert_false(receipts.any(func(r): return r.source_id == "air_ignition" and r.get("applied_delta_v", 0.0) > 0),
		"A genuine fall grants no ignition receipt")
	ball.step_ball(PlayerBall3D.RESPAWN_DURATION + 0.01, 0.0)
	var respawn := gen.world_to_track_local(ball.global_position)
	assert_false(ball.is_respawning, "Rescue restores normal physics")
	assert_false(gen.rescue_support_at(respawn - Vector3.UP * 1.2, ball.current_radius).is_empty(),
		"The resumed ball is placed over collision support")
	gen.queue_free()
	await scene_tree.process_frame


func test_largest_chassis_clear_both_branches_and_cross() -> void:
	var fixture := ChainRunFixture.new()
	scene_tree.root.add_child(fixture)
	var cards: Array[String] = ["wide_shell", "wide_shell", "wide_shell", "wide_shell", "wide_shell", "wide_shell"]
	for shape in ChainRunFixture.SHAPES:
		for case_id in ChainRunFixture.FORK_CASES:
			fixture.setup_case(case_id, 1001, shape, cards, 12.0)
			while not fixture.is_finished():
				await scene_tree.physics_frame
			var result := fixture.sample_result()
			assert_approx(fixture.player_ball.current_radius, float(StatSheet.STAT_DEFS.radius.max), 0.0001, "%s uses the maximum real radius" % shape)
			assert_true(result.completed, "%s/%s reaches the merge with its actual collision shape" % [shape, case_id])
			assert_eq(result.falls, 0, "Maximum chassis clears without rescue")
			assert_eq(result.contacted_branch, "left" if case_id == "fork_left" else "right", "Jolt reports support on the intended real branch")
			if case_id == "fork_cross":
				assert_true(result.crossed_gap, "The offset trajectory traverses the actual void before landing")
	fixture.queue_free()
	await scene_tree.process_frame


func test_generated_fork_probe_keeps_real_encounter() -> void:
	var path := "res://tests/fixtures/generated_fork_fixture.gd"
	assert_true(ResourceLoader.exists(path), "The fork probe can sample a populated generated record in the race loop")
	if not ResourceLoader.exists(path):
		return
	var fixture: Node3D = load(path).new()
	scene_tree.root.add_child(fixture)
	var cards: Array[String] = []
	fixture.setup_case("generated_fork_left", 1001, "sphere", cards, 12.0)
	while not fixture.is_finished():
		await scene_tree.physics_frame
	var result: Dictionary = fixture.sample_result()
	assert_false(result.encounter.is_empty(), "The real TrackPopulation remains in the fork")
	assert_false(result.approach_camera.is_empty(), "The actual chase camera is sampled before the split")
	assert_true(result.approach_camera.any(func(sample): return sample.merge_center_clear \
		and not sample.encounter_in_frustum_and_clear.is_empty()), "Approach camera samples both encounter and merge before the void")
	assert_true(result.completed, "The real world side-thrust loop reaches the loaded merge")
	fixture.queue_free()
	await scene_tree.process_frame
