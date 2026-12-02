extends TestBase

func run() -> void:
	for pair in [[1, 75.0], [2, 150.0], [4, 300.0], [5, 375.0], [10, 750.0], [20, 1500.0]]:
		assert_approx(RunState.target_length_for_level(pair[0]), pair[1], 0.001, "Endless length curve")
	var telemetry := RunTelemetry.new()
	for level in range(105):
		telemetry.begin_level(level + 1, 120.0)
		for event in range(130):
			telemetry.record_event("ring", str(event))
		telemetry.record_receipt({"source_id": "ring", "applied_delta_v": 2.0, "clipped_delta_v": 1.0, "requested_delta_v": 3.0})
		var report := telemetry.finish_level(false, 30.0, 50.0)
		telemetry.finish_level(true, 10.0, 120.0)
		assert_false(report.completed, "Failed attempts remain recorded")
	assert_eq(telemetry.history.size(), 100, "Report history bounded and idempotent")
	assert_eq(telemetry.events.size(), 128, "Event log bounded")
	assert_eq(telemetry.current.receipts.ring.cap_hits, 1, "Safety cap receipt recorded")
	var clear_telemetry := RunTelemetry.new()
	clear_telemetry.begin_level(1, 75.0)
	clear_telemetry.note_finish_speed(14.6)
	var cleared := clear_telemetry.finish_level(true, 8.2, 75.0)
	assert_approx(float(cleared.finish_speed_mps), 14.6, 0.001, "Clear report stores finish speed")
	var fail_telemetry := RunTelemetry.new()
	fail_telemetry.begin_level(2, 150.0)
	fail_telemetry.note_finish_speed(9.0)
	var failed := fail_telemetry.finish_level(false, 30.0, 40.0)
	assert_false(failed.has("finish_speed_mps"), "Failure report does not invent a finish speed")
	var state := RunState.new()
	assert_false(state.has_method("add_bonus_time"), "No timer extension API")
	var world = load("res://scenes/main.tscn").instantiate()
	scene_tree.root.add_child(world)
	await scene_tree.physics_frame
	world.restart_run(101)
	world.set_physics_process(false)
	world.run_state.time_remaining = 12.0
	var ring := AerialBonusRing.new()
	world.add_child(ring)
	ring.interact_with_ball(world.player_ball)
	ring.interact_with_ball(world.player_ball)
	assert_approx(world.run_state.time_remaining, 12.0, 0.001, "Ring cannot extend countdown")
	world.player_ball.is_respawning = true
	world.player_ball.respawn_time_left = 1.2
	world.simulate_race_step(0.2)
	assert_approx(world.run_state.time_remaining, 11.8, 0.001, "Rescue costs race time")
	world.player_ball.is_respawning = false
	world.run_state.time_remaining = 0.01
	world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0, 1, world.track_generator.finish_z - 1.0))
	world.simulate_race_step(0.02)
	assert_eq(world.game_state, "GAME_OVER", "Expiration wins same-frame finish")
	var remaining: float = world.run_state.time_remaining
	world.simulate_race_step(1.0)
	assert_approx(world.run_state.time_remaining, remaining, 0.001, "Non-racing does not advance timer")
	for level in [9, 49, 99]:
		world.restart_run(101)
		world.run_state.current_level = level
		world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0.0, 1.0, world.track_generator.finish_z - 0.1))
		world.on_finish_line_crossed()
		world.simulate_race_step(0.0)
		assert_eq(world.game_state, "DRAFTING", "No terminal stage")
		world.select_draft_upgrade(0)
		assert_eq(world.run_state.current_level, level + 1, "Continues beyond milestone")
		assert_approx(world.run_state.time_remaining, 30.0)
	world.queue_free()
	await scene_tree.process_frame
