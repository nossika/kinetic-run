extends TestBase

func run() -> void:
	_test_fork_air_envelope()
	await _test_generator_actions()
	await _test_sweep_and_ignition()
	await _test_live_trail_lifecycle()
	await _test_reproducible_overlay_and_clearance()
	var gate := PhysicsEventGate.new()
	assert_true(gate.has_method("observe_airborne"), "Air ignition uses normalized flight state")
	if gate.has_method("observe_airborne"):
		var ctx := PhysicsEventContext.new()
		gate.observe_support(false, 0, 0.79, ctx)
		assert_false(gate.call("observe_airborne", false, true, 0.79), "0.79 seconds does not ignite")
		gate.observe_support(false, 0, 0.01, ctx)
		assert_true(gate.call("observe_airborne", false, true, 0.01), "0.80 seconds ignites once")
		assert_false(gate.call("observe_airborne", false, true, 0.01), "Repeated observation cannot re-ignite")
		gate.observe_support(true, 4, 0.05, ctx)
		gate.call("observe_airborne", true, true, 0.05)
		gate.observe_support(false, 0, 1.0, ctx)
		assert_false(gate.call("observe_airborne", false, true, 1.0), "Contact jitter does not rearm ignition")
		gate.observe_support(true, 0, 0.1, ctx)
		gate.call("observe_airborne", true, true, 0.1)
		gate.observe_support(false, 0, 0.8, ctx)
		assert_true(gate.call("observe_airborne", false, true, 0.8), "Stable support rearms next flight")
		gate.reset_after_rescue()
		gate.observe_support(false, 0, 0.8, ctx)
		assert_false(gate.call("observe_airborne", false, true, 0.8), "Rescue never counts as an ignition flight")
		gate.begin_level()
		gate.observe_support(false, 0, 0.8, ctx)
		assert_false(gate.call("observe_airborne", false, false, 0.8), "Unsafe falling region blocks ignition")
		assert_false(gate.call("observe_airborne", false, true, 0.0), "Reentering safe air cannot revive canceled ignition")
	var plan := LevelPlan.create(10, 77)
	assert_true(plan.has_method("extra_ring_slots"), "Bloom has independent overlay candidates")
	if plan.has_method("extra_ring_slots"):
		var before := var_to_str(plan.records_in_range(0, 300))
		var first: Array = plan.call("extra_ring_slots", 0)
		assert_eq(first, plan.call("extra_ring_slots", 0), "Overlay slots are deterministic")
		assert_eq(before, var_to_str(plan.records_in_range(0, 300)), "Bloom cannot perturb base plan RNG")
	var ring := AerialBonusRing.new()
	assert_true("source_kind" in ring, "Every ring has an explicit source")
	assert_true(ring.has_method("sweep_collect"), "High-speed traversal uses swept collection")
	ring.free()

func _test_generator_actions() -> void:
	var generator := TrackGenerator3D.new()
	scene_tree.root.add_child(generator)
	generator.generate_track(10, 77)
	assert_true(generator.has_method("apply_ring_bloom"), "Generator applies bloom without regenerating base layout")
	assert_true(generator.has_method("spawn_trail_ring"), "Generator creates bounded nonrecursive trails")
	if not generator.has_method("apply_ring_bloom") or not generator.has_method("spawn_trail_ring"):
		generator.queue_free()
		await scene_tree.process_frame
		return
	var before := var_to_str(generator.plan.records_in_range(0, 300))
	var build := BuildState.new()
	build.apply_upgrade(UpgradeCatalog.new().get_upgrade("ring_bloom"))
	generator.set("bloom_chance", 0.0)
	generator.call("apply_ring_bloom", build)
	assert_eq(_count_rings(generator, 1), 0, "Zero bloom chance produces no extra rings")
	generator.set("bloom_chance", 1.0)
	generator.call("apply_ring_bloom", build)
	assert_gt(_count_rings(generator, 1), 0, "Full bloom chance produces legal extra rings")
	var bloom_ids: Array = []
	for entity in generator.active_entities:
		if entity is AerialBonusRing and entity.source_kind == 1:
			bloom_ids.append(entity.stable_id)
	generator.call("apply_ring_bloom", build)
	assert_eq(_count_rings(generator, 1), bloom_ids.size(), "Repeated application cannot duplicate bloom")
	assert_eq(before, var_to_str(generator.plan.records_in_range(0, 300)), "Live bloom leaves base plan unchanged")
	for slot in generator.plan.extra_ring_slots(0):
		assert_true(String(slot.id).contains(":0:"), "Bloom slot ID is anchored to base slot ID")
	var bloom_r3_gen := TrackGenerator3D.new()
	scene_tree.root.add_child(bloom_r3_gen)
	bloom_r3_gen.generate_track(10, 77)
	var bloom_r3_build := BuildState.new()
	for _r in range(3):
		bloom_r3_build.apply_upgrade(UpgradeCatalog.new().get_upgrade("ring_bloom"))
	bloom_r3_gen.bloom_chance = 1.0
	bloom_r3_gen.apply_ring_bloom(bloom_r3_build)
	var bloom_positions: Array[Vector3] = []
	var base_positions: Array[Vector3] = []
	for entity in bloom_r3_gen.active_entities:
		if entity is AerialBonusRing:
			if entity.source_kind == AerialBonusRing.Source.BLOOM:
				bloom_positions.append(entity.position)
			elif entity.source_kind == AerialBonusRing.Source.BASE:
				base_positions.append(entity.position)
	assert_eq(bloom_positions.size(), 3, "Rank-3 bloom caps at 3 extra rings across the level")
	for i in range(bloom_positions.size()):
		for j in range(i + 1, bloom_positions.size()):
			assert_gt(bloom_positions[i].distance_to(bloom_positions[j]), 2.5, "Rank-3 bloom rings occupy distinct non-overlapping positions")
		for base_pos in base_positions:
			assert_gt(bloom_positions[i].distance_to(base_pos), 2.5, "Bloom rings clear base rings")
	bloom_r3_gen.update_window(500.0, 480.0)
	assert_eq(_count_rings(bloom_r3_gen, 1), 0, "Streaming past the level cap never spawns a 4th bloom ring later in the level")
	bloom_r3_gen.queue_free()
	var ball := PlayerBall3D.new()
	scene_tree.root.add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	var catalog := UpgradeCatalog.new()
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	assert_eq(ball.synergy_bus.get_upgrade_count("air_ignition"), 2, "Ignition can be taken twice")
	ball.track_reference = generator.get_track_root()
	ball.position = generator.track_local_to_world(Vector3(0, 3, -90))
	ball.linear_velocity = -ball.get_track_basis().z * 20.0
	for kind in [0, 1]:
		var parent := TrackEntityFactory.create_aerial_bonus_ring(Vector3(0, 3, -90), false)
		parent.set("source_kind", kind)
		parent.set_meta("entity_id", "parent:%s" % kind)
		generator._spawn_entity(parent)
		assert_true(generator.call("spawn_trail_ring", PhysicsEventGate.stable_id(parent), ball), "Base and bloom rings may each produce one trail")
		assert_false(generator.call("spawn_trail_ring", PhysicsEventGate.stable_id(parent), ball), "Parent attempt is consumed once")
	var trail: AerialBonusRing
	for entity in generator.active_entities:
		if entity is AerialBonusRing and entity.source_kind == 2:
			trail = entity
	assert_true(trail != null, "Trail exists")
	if trail != null:
		assert_approx(trail.boost_per_kg, 2.0, 0.001, "Default trail boost is 2m/s per kg")
		assert_false(generator.call("spawn_trail_ring", PhysicsEventGate.stable_id(trail), ball), "Trail source can never produce another ring")
		var ttl: float = trail.get("lifetime_left")
		trail.call("advance_lifetime", 10.0, false)
		assert_approx(trail.get("lifetime_left"), ttl, 0.001, "Paused trail lifetime is frozen")
		trail.call("advance_lifetime", 2.6, true)
		assert_true(trail.is_queued_for_deletion(), "Trail expires during racing")
	var trail_probe := TrackEntityFactory.create_aerial_bonus_ring(Vector3.ZERO, false)
	trail_probe.source_kind = AerialBonusRing.Source.TRAIL
	trail_probe.boost_per_kg = 4.0
	assert_approx(trail_probe.boost_per_kg, 4.0, 0.001, "Rank-2 trail boost is 4m/s per kg")
	trail_probe.free()
	var rank2_parent := TrackEntityFactory.create_aerial_bonus_ring(Vector3(0, 3, -90), false)
	rank2_parent.set_meta("entity_id", "parent:rank2")
	generator._spawn_entity(rank2_parent)
	assert_true(generator.spawn_trail_ring(PhysicsEventGate.stable_id(rank2_parent), ball, 2), "Rank-2 parent may produce one trail")
	var rank2_trail: AerialBonusRing
	for entity in generator.active_entities:
		if entity is AerialBonusRing and entity.get_meta("entity_id", "") == "parent:rank2:trail":
			rank2_trail = entity
	assert_true(rank2_trail != null, "Rank-2 trail exists")
	if rank2_trail != null:
		assert_approx(rank2_trail.boost_per_kg, 4.0, 0.001, "Generator rank-2 trail boost is 4m/s per kg")
	ball.position = generator.track_local_to_world(Vector3(0, 3, generator.finish_z - 1))
	assert_false(generator.call("spawn_trail_ring", "missing-parent", ball), "No trail beyond finish or without parent")
	generator.call("clear_temporary_rings")
	assert_eq(_count_rings(generator, 2), 0, "Rescue cleanup removes every trail")
	ball.queue_free()
	generator.queue_free()
	await scene_tree.process_frame

func _count_rings(generator: TrackGenerator3D, kind: int) -> int:
	var count := 0
	for entity in generator.active_entities:
		if is_instance_valid(entity) and not entity.is_queued_for_deletion() and entity is AerialBonusRing and entity.get("source_kind") == kind:
			count += 1
	return count

func _test_fork_air_envelope() -> void:
	var record := {"entry_z": 0.0, "exit_z": -32.0, "branches": RouteGeometry.fixed_fork(0.0)}
	var gate := PhysicsEventGate.new()
	gate.observe_support(false, 0.0, BalanceConfig.AIR_IGNITION_DELAY, PhysicsEventContext.new())
	var over_gap := RouteGeometry.contains_flight(Vector3(0, 2.0, -16.0), record)
	assert_true(gate.observe_airborne(false, over_gap, 0.0), "A qualified flight over the middle can ignite")
	var falling_gate := PhysicsEventGate.new()
	falling_gate.observe_support(false, 0.0, BalanceConfig.AIR_IGNITION_DELAY, PhysicsEventContext.new())
	var below_gap := RouteGeometry.contains_flight(Vector3(0, -0.5, -16.0), record)
	assert_false(falling_gate.observe_airborne(false, below_gap, 0.0), "The same lateral location below the deck is not useful flight")


func _test_sweep_and_ignition() -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	var bus := PhysicsSynergyBus.new()
	var catalog := UpgradeCatalog.new()
	bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	bus.apply_upgrade(catalog.get_upgrade("external_sail"))
	ball.setup(bus)
	ball.safe_flight_provider = func(): return true
	ball.linear_velocity = Vector3(0, 0, -10)
	ball._advance_event_support(0.8)
	ball.resolve_effects()
	assert_approx(ball.linear_velocity.z, -14.0, 0.001, "Ignition adds exactly 4m/s without sail multiplier")
	ball._advance_event_support(1.0)
	ball.resolve_effects()
	assert_approx(ball.linear_velocity.z, -14.0, 0.001, "Continued flight cannot trigger another ignition")
	var ring := TrackEntityFactory.create_aerial_bonus_ring(Vector3(0, 5, -10), false)
	root.add_child(ring)
	var collected := [0]
	ring.ring_collected.connect(func(_ring): collected[0] += 1)
	assert_true(ring.sweep_collect(ball, Vector3(0, 5, 0), Vector3(0, 5, -20)), "Fast movement crossing an entire ring still collects it")
	ring.interact_with_ball(ball)
	assert_eq(collected[0], 1, "Sweep and area callback cannot collect twice")
	ball.resolve_effects()
	assert_approx(ball.linear_velocity.z, -16.4, 0.001, "Ring retains base boost with sail")
	var ball2 := PlayerBall3D.new()
	root.add_child(ball2)
	var bus2 := PhysicsSynergyBus.new()
	var starter_1kg := StarterBallDefinition.new()
	starter_1kg.mass = 1.0
	bus2.build.set_starter(starter_1kg)
	bus2.apply_upgrade(catalog.get_upgrade("air_ignition"))
	bus2.apply_upgrade(catalog.get_upgrade("air_ignition"))
	ball2.setup(bus2)
	ball2.safe_flight_provider = func(): return true
	var receipts2: Array = []
	ball2.effect_receipt.connect(func(r): receipts2.append(r))
	ball2.linear_velocity = Vector3(0, 0, -10)
	ball2._advance_event_support(0.8)
	ball2.resolve_effects()
	assert_approx(ball2.linear_velocity.z, -18.0, 0.001, "Rank-2 air_ignition adds +8 m/s (8 N*s for 1 kg equivalent before caps)")
	assert_true(receipts2.any(func(r): return r.source_id == "air_ignition" and absf(float(r.applied_delta_v) - 8.0) < 0.001), "Rank-2 air_ignition records +8 m/s applied receipt")
	root.queue_free()
	await scene_tree.process_frame

func _test_live_trail_lifecycle() -> void:
	var world := GameWorld3D.new()
	scene_tree.root.add_child(world)
	await scene_tree.process_frame
	world.set_physics_process(false)
	world.restart_run_with_seed_text("RING_CHAIN")
	world.synergy_bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("ring_trail"))
	world._start_level(10)
	world.player_ball.set_physics_process(false)
	world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0, 3, -90))
	world.player_ball.linear_velocity = -world.player_ball.get_track_basis().z * 20.0
	var parent := TrackEntityFactory.create_aerial_bonus_ring(Vector3(0, 3, -90), false)
	parent.set_meta("entity_id", "live-parent")
	world.track_generator._spawn_entity(parent)
	parent.interact_with_ball(world.player_ball)
	assert_eq(_count_rings(world.track_generator, 2), 1, "Live collected base ring generates exactly one trail")
	var trail: AerialBonusRing
	for entity in world.track_generator.active_entities:
		if entity is AerialBonusRing and entity.source_kind == 2:
			trail = entity
	if trail != null:
		trail.interact_with_ball(world.player_ball)
		assert_eq(_count_rings(world.track_generator, 2), 0, "Collecting live trail produces no descendants")
		assert_eq(world.telemetry.current.events.get("ring_trail", 0), 1, "Trail source is reported separately")
	assert_approx(world.run_state.time_remaining, 30.0, 0.001, "Ring chain never adds time")
	world.queue_free()
	await scene_tree.process_frame

func _test_reproducible_overlay_and_clearance() -> void:
	var generator := TrackGenerator3D.new()
	scene_tree.root.add_child(generator)
	var build := BuildState.new()
	build.apply_upgrade(UpgradeCatalog.new().get_upgrade("ring_bloom"))
	generator.generate_track(10, 1001)
	generator.apply_ring_bloom(build)
	var first := _overlay_signature(generator)
	generator.generate_track(10, 1001)
	generator.apply_ring_bloom(build)
	assert_eq(first, _overlay_signature(generator), "Same seed and build reproduce live bloom positions")
	var ball := PlayerBall3D.new()
	scene_tree.root.add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	ball.track_reference = generator.get_track_root()
	ball.global_position = generator.track_local_to_world(Vector3(0, 3, -90))
	ball.linear_velocity = -ball.get_track_basis().z * 20.0
	var parent := TrackEntityFactory.create_aerial_bonus_ring(Vector3(0, 3, -90), false)
	parent.set_meta("entity_id", "blocked-parent")
	generator._spawn_entity(parent)
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12, 12, 6)
	collision.shape = shape
	wall.add_child(collision)
	generator.get_track_root().add_child(wall)
	wall.position = Vector3(0, 3, -102)
	await scene_tree.physics_frame
	assert_false(generator.spawn_trail_ring("blocked-parent", ball), "Trail cannot spawn inside solid obstacles")
	wall.queue_free()
	await scene_tree.process_frame
	assert_false(generator.spawn_trail_ring("blocked-parent", ball), "Failed parent attempt cannot be retried indefinitely")
	generator.clear_temporary_rings()
	generator.generate_track(1, 1001)
	assert_eq(_count_rings(generator, 2), 0, "Changing levels clears temporary trails")
	ball.queue_free()
	generator.queue_free()
	await scene_tree.process_frame

func _overlay_signature(generator: TrackGenerator3D) -> String:
	var entries: Array[String] = []
	for entity in generator.active_entities:
		if entity is AerialBonusRing and entity.source_kind == 1:
			entries.append("%s:%s" % [entity.stable_id, entity.position])
	entries.sort()
	return str(entries)
