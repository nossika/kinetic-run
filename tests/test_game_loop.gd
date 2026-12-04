extends TestBase


func run() -> void:
	await _test_run_report_reset()
	await _test_main_scene_boots_and_rolls_forward()
	await _test_finish_draft_next_level_and_timeout_restart()
	await _test_lower_drag_preserves_speed_in_3d_simulation()
	await _test_vertical_gravity_zero_roll_and_slope_stability()
	await _test_deterministic_seed_across_levels_and_legendary_exclusion()
	await _test_hud_seed_modal_pause_bonus_ring_and_summary_seed_actions()
	await _test_pause_holds_the_level()
	await _test_ramp_gap_central_jump_and_forward_respawn()


func _test_main_scene_boots_and_rolls_forward() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	assert_true(main_packed != null, "Main scene res://scenes/main.tscn must exist")
	if main_packed == null:
		return

	var world = main_packed.instantiate()
	scene_tree.root.add_child(world)
	await scene_tree.physics_frame

	assert_eq(world.game_state, "START_SCREEN", "Game boots into START_SCREEN with pre-generated seed and 3 starter balls")
	assert_true(world.run_state.seed_text != "", "Boot automatically generates non-empty random seed")
	assert_eq(world.current_starter_balls.size(), 3, "Start screen rolls 3 starter ball options from seed")
	assert_true(world.start_screen_panel != null and world.start_screen_panel.visible, "StartScreenPanel is visible on boot")
	assert_false(world.hud_overlay.visible, "HudOverlay is hidden while on START_SCREEN")

	var boot_z: float = world.player_ball.global_position.z
	for _i in range(10):
		await scene_tree.physics_frame
	assert_approx(world.player_ball.global_position.z, boot_z, 0.01, "Ball stays paused at start gate while on START_SCREEN")

	# Changing seed on START_SCREEN deterministically regenerates starter balls & track
	world.set_start_screen_seed_text("STORY_START_101")
	var snap_101_names: Array[String] = [
		world.current_starter_balls[0].display_name,
		world.current_starter_balls[1].display_name,
		world.current_starter_balls[2].display_name,
	]
	world.set_start_screen_seed_text("STORY_START_202")
	var snap_202_names: Array[String] = [
		world.current_starter_balls[0].display_name,
		world.current_starter_balls[1].display_name,
		world.current_starter_balls[2].display_name,
	]
	assert_true(snap_101_names != snap_202_names, "Changing seed on StartScreen regenerates the 3 starter balls")
	world.set_start_screen_seed_text("STORY_START_101")
	assert_eq(
		world.current_starter_balls[1].display_name,
		snap_101_names[1],
		"Re-entering same seed on StartScreen reproduces identical starter balls"
	)

	# Verify StartScreenPanel renders real-time 3D SubViewport previews for all 3 starter balls
	var has_3d_previews: bool = world.start_screen_panel.has_method("get_preview_widgets")
	assert_true(has_3d_previews, "StartScreenPanel exposes get_preview_widgets() for real 3D starter ball previews")
	var previews: Array = world.start_screen_panel.call("get_preview_widgets") if has_3d_previews else []
	assert_eq(previews.size(), 3, "StartScreenPanel creates 3 real-time 3D starter ball preview viewports")
	for idx in range(previews.size()):
		var prev := previews[idx] as SubViewportContainer
		var ball_def: StarterBallDefinition = world.current_starter_balls[idx]
		assert_true(prev != null, "Card %d preview is a SubViewportContainer" % idx)
		if prev != null:
			var sub_vp := prev.get_node_or_null("PreviewViewport") as SubViewport
			assert_true(sub_vp != null and sub_vp.own_world_3d, "Card %d preview uses isolated own_world_3d SubViewport" % idx)
			var mesh_inst: MeshInstance3D = prev.call("get_ball_mesh_instance")
			assert_true(mesh_inst != null and mesh_inst.mesh != null, "Card %d preview builds real 3D ball Mesh" % idx)
			if mesh_inst != null and mesh_inst.mesh != null:
				if ball_def.shape_type == "sphere":
					assert_true(mesh_inst.mesh is SphereMesh, "Sphere starter ball preview uses SphereMesh")
				elif ball_def.shape_type == "rugby":
					assert_true(mesh_inst.mesh is ArrayMesh, "Rugby starter ball preview uses ellipsoid ArrayMesh")
				elif ball_def.shape_type == "capsule_roller":
					assert_true(mesh_inst.mesh is CapsuleMesh, "Capsule roller starter ball preview uses CapsuleMesh")
			var expected_scale := ball_def.radius / StatSheet.BASE_RADIUS
			assert_approx(float(prev.call("get_ball_scale_ratio")), expected_scale, 0.01, "Card %d 3D preview scales proportionally to ball radius" % idx)
			assert_true(bool(prev.call("is_preview_active")), "Card %d 3D preview is active while StartScreenPanel is visible" % idx)
			var roll_before: float = float(prev.call("get_roll_angle"))
			prev.call("_advance_preview_anim", 0.30)
			var roll_after: float = float(prev.call("get_roll_angle"))
			assert_true(absf(roll_after - roll_before) > 0.3, "Card %d 3D preview continuously rolls forward" % idx)

	# Selecting starter ball 1 launches RACING with that ball's physical attributes
	var picked_ball = world.current_starter_balls[1]
	world.select_starter_ball(1)
	assert_eq(world.game_state, "RACING", "Selecting a starter ball enters RACING state")
	assert_false(world.start_screen_panel.visible, "StartScreenPanel hides once RACING begins")
	for idx in range(previews.size()):
		var prev := previews[idx] as SubViewportContainer
		if prev != null and is_instance_valid(prev):
			assert_false(bool(prev.call("is_preview_active")), "Card %d 3D preview suspends rendering once RACING begins" % idx)
	assert_true(world.hud_overlay.visible, "HudOverlay becomes visible in RACING")
	assert_approx(world.player_ball.mass, picked_ball.mass, 0.01, "Selected starter ball mass applied to PlayerBall3D")
	assert_approx(world.run_state.time_remaining, 30.0, 0.2, "RACING starts with ~30.0s countdown")
	assert_true(
		world.get_node_or_null("WorkbenchBackdrop") == null,
		"Cluttered gridded WorkbenchBackdrop is removed in storybook environment"
	)
	var wenv := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	assert_true(wenv != null and wenv.environment != null, "WorldEnvironment configured")
	if wenv != null and wenv.environment != null:
		assert_true(wenv.environment.fog_enabled, "Horizon depth fog is enabled")

	var z_start: float = world.player_ball.global_position.z
	for _i in range(28):
		await scene_tree.physics_frame

	assert_lt(
		world.player_ball.global_position.z,
		z_start - 1.5,
		"Selected starter ball rolls forward along -Z under sloped gravity"
	)

	world.queue_free()
	await scene_tree.process_frame


func _test_finish_draft_next_level_and_timeout_restart() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		return

	var world = main_packed.instantiate()
	scene_tree.root.add_child(world)
	await scene_tree.physics_frame
	world.select_starter_ball(0)

	var level1_finish_z: float = world.track_generator.finish_z

	# Simulate crossing finish line -> transitions to DRAFTING with 3 choices
	world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0.0, 1.0, world.track_generator.finish_z - 0.1))
	world.on_finish_line_crossed()
	world.simulate_race_step(0.0)
	assert_eq(world.game_state, "DRAFTING", "Crossing finish enters DRAFTING state")
	assert_false(world.hud_overlay.visible, "HudOverlay hides during DRAFTING")
	assert_eq(world.current_draft_choices.size(), 3, "Draft screen offers 3 upgrade choices")

	# Pick choice 0 -> advances to Level 2 with longer track and reset 30s timer
	var picked_id: String = world.current_draft_choices[0].id
	world.select_draft_upgrade(0)
	assert_eq(world.game_state, "RACING", "Selecting upgrade resumes RACING on next level")
	assert_true(world.hud_overlay.visible, "HudOverlay becomes visible again when advancing to next level")
	assert_eq(world.run_state.current_level, 2, "Advances to Level 2")
	assert_approx(world.run_state.time_remaining, 30.0, 0.05, "Level 2 resets timer to 30.0s")
	assert_true(world.run_state.owned_upgrade_ids.has(picked_id), "Selected upgrade recorded in RunState")
	assert_lt(world.track_generator.finish_z, level1_finish_z, "Level 2 finish_z is substantially further than Level 1")

	# Simulate timeout -> enters GAME_OVER, then retry restores this level's start
	var failed_level: int = world.run_state.current_level
	var failed_seed: String = world.run_state.seed_text
	var failed_upgrades: Array = world.run_state.owned_upgrade_ids.duplicate()
	world.run_state.record_smash(3)
	world.simulate_race_step(35.0)
	assert_eq(world.game_state, "GAME_OVER", "Expiring timer enters GAME_OVER state")
	assert_false(world.hud_overlay.visible, "HudOverlay hides during GAME_OVER")
	assert_true(world.summary_panel.has_signal("retry_level_requested"), "Failure summary can retry the current level")
	assert_false(world.summary_panel.has_signal("restart_same_seed_requested"), "Same-seed ball reselect is gone")
	world.summary_panel.emit_signal("retry_level_requested")
	assert_eq(world.game_state, "RACING", "Retry returns to racing")
	assert_true(world.hud_overlay.visible, "HudOverlay returns for the retried level")
	assert_false(world.summary_panel.visible, "Summary closes when retrying the level")
	assert_eq(world.run_state.current_level, failed_level, "Retry stays on the failed level")
	assert_eq(world.run_state.seed_text, failed_seed, "Retry keeps the same track seed")
	assert_eq(world.run_state.owned_upgrade_ids, failed_upgrades, "Retry keeps the build from level start")
	assert_approx(world.run_state.time_remaining, 30.0, 0.05, "Retry restores the 30s timer")
	assert_eq(world.run_state.total_smashed, 0, "Retry drops smashes earned during the failed attempt")
	var retry_local: Vector3 = world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_lt(absf(BalanceConfig.START_Z - retry_local.z), 3.0, "Retry places the ball back at the level start")

	# Restart run -> resets back to Level 1 with clean upgrades
	world.restart_run(777)
	assert_eq(world.game_state, "RACING", "Restart returns to RACING")
	assert_true(world.hud_overlay.visible, "HudOverlay becomes visible again after restart_run")
	assert_eq(world.run_state.current_level, 1, "Restart resets level to 1")
	assert_eq(world.run_state.owned_upgrade_ids.size(), 0, "Restart clears owned upgrades")

	world.queue_free()
	await scene_tree.process_frame


func _test_lower_drag_preserves_speed_in_3d_simulation() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		return

	# 1. Baseline unupgraded run on Level 4 seeded track
	var world_base = main_packed.instantiate()
	scene_tree.root.add_child(world_base)
	await scene_tree.physics_frame
	world_base.restart_run(20261125)
	world_base._start_level(1)

	for frame in range(120):
		world_base.override_tilt_input = sin(float(frame) * 0.15)
		await scene_tree.physics_frame

	var base_dist: float = absf(world_base.player_ball.global_position.z)
	var base_peak_kmh: float = world_base.run_state.peak_speed_kmh
	world_base.queue_free()
	await scene_tree.process_frame

	# 2. Emergent synergy build on the exact same Level 4 seeded track
	var world_synergy = main_packed.instantiate()
	scene_tree.root.add_child(world_synergy)
	await scene_tree.physics_frame
	world_synergy.restart_run(20261125)
	for _rank in range(7):
		world_synergy.synergy_bus.apply_upgrade(world_synergy.upgrade_catalog.get_upgrade("low_drag"))
	world_synergy._start_level(1)

	for frame in range(120):
		world_synergy.override_tilt_input = sin(float(frame) * 0.15)
		await scene_tree.physics_frame

	var syn_dist: float = absf(world_synergy.player_ball.global_position.z)
	var syn_peak_kmh: float = world_synergy.run_state.peak_speed_kmh

	assert_gt(
		syn_dist,
		base_dist + 0.1,
		"Lower damping covers more distance with identical controls"
	)
	assert_gt(
		syn_peak_kmh,
		base_peak_kmh + 0.1,
		"Lower damping retains greater speed"
	)

	world_synergy.queue_free()
	await scene_tree.process_frame


func _capture_world_track_state(world: Variant) -> Dictionary:
	var chunk_types: Array[String] = []
	for ch in world.track_generator.active_chunks:
		chunk_types.append(String(ch.chunk_type))

	var entity_records: Array[String] = []
	for ent in world.track_generator.active_entities:
		var node_ent := ent as Node3D
		if node_ent == null or not is_instance_valid(node_ent):
			continue
		var scr: Script = node_ent.get_script()
		var scr_path: String = scr.resource_path if scr != null else node_ent.get_class()
		var p: Vector3 = node_ent.position
		var rot_y: float = node_ent.rotation_degrees.y
		var extra: String = str(node_ent.get_meta("weight_label", ""))
		if node_ent is AerialBlocker:
			extra += "|phase=%0.4f" % (node_ent as AerialBlocker).initial_phase
		elif node_ent is WindZone:
			var wz := node_ent as WindZone
			extra += "|wind=%s:%0.2f@(%0.2f,%0.2f,%0.2f)" % [
				wz.wind_preset,
				wz.wind_force_newtons,
				wz.zone_size.x,
				wz.zone_size.y,
				wz.zone_size.z,
			]
		entity_records.append("%s@(%0.3f,%0.3f,%0.3f)rotY=%0.3f[%s]" % [scr_path, p.x, p.y, p.z, rot_y, extra])

	return {
		"chunk_types": chunk_types,
		"entity_records": entity_records,
	}


func _capture_draft_ids(choices: Array) -> Array[String]:
	var ids: Array[String] = []
	for def in choices:
		ids.append(String(def.id))
	return ids


func _test_vertical_gravity_zero_roll_and_slope_stability() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		return

	var world = main_packed.instantiate()
	scene_tree.root.add_child(world)
	await scene_tree.physics_frame

	assert_true("thrust_controller" in world, "GameWorld3D replaces tilt_controller with thrust_controller")
	assert_false("tilt_controller" in world, "GameWorld3D removes legacy tilt_controller property")

	# Pick a deterministic multi-chunk level where both 500g crates and 20kg ShieldBrutes sit down-slope
	if world.has_method("restart_run_with_seed_text"):
		world.call("restart_run_with_seed_text", "SLOPE_CHECK_2026")
	world._start_level(5)
	# Measure descent on a flat local section, away from launch geometry.
	var flat_record: Dictionary = world.track_generator.plan.chunk_at(1)
	world.player_ball.reset_for_track(world.track_generator.track_local_to_world(Vector3(0.0, 0.7, flat_record.entry_z - 1.0)))
	await scene_tree.physics_frame

	var space_rid: RID = world.get_world_3d().space
	var g_vec: Vector3 = PhysicsServer3D.area_get_param(space_rid, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR)
	var g_mag: float = float(PhysicsServer3D.area_get_param(space_rid, PhysicsServer3D.AREA_PARAM_GRAVITY))
	assert_approx(g_vec.x, 0.0, 0.001, "World space gravity vector X is strictly 0.0")
	assert_approx(g_vec.y, -1.0, 0.001, "World space gravity vector Y is strictly -1.0")
	assert_approx(g_vec.z, 0.0, 0.001, "World space gravity vector Z is strictly 0.0")
	assert_approx(g_mag, 22.0, 0.01, "World space gravity magnitude is 22.0 m/s^2")
	assert_approx(world.chase_camera.rotation_degrees.z, 0.0, 0.001, "ChaseCamera3D roll is strictly 0.0 at start")

	# Record unhit 500g, 800g WoodenPin, and 20kg rigidbodies far down the -11° slope (local Z < -45m so ball won't reach them in 30 frames)
	# Exclude light 500g/800g obstacles inside active WindZones (since WindZone intentionally blows light crates and pins!),
	# while keeping 20kg ShieldBrutes stationary everywhere.
	var active_wind_zones: Array[WindZone] = []
	for ent in world.track_generator.active_entities:
		if not is_instance_valid(ent):
			continue
		if ent is WindZone:
			active_wind_zones.append(ent as WindZone)
		elif ent is AerialBonusRing:
			var abr := ent as AerialBonusRing
			if abr.position.y >= 4.4:
				assert_false(
					abr.with_ground_stem,
					"World upper-air AerialBonusRing (Y >= 4.4m) suppresses floor stem"
				)

	var tracked_500g: Array[Dictionary] = []
	var tracked_800g: Array[Dictionary] = []
	var tracked_20kg: Array[Dictionary] = []
	for ent in world.track_generator.active_entities:
		var node_ent := ent as Node3D
		if node_ent == null or not is_instance_valid(node_ent) or node_ent.position.z > -45.0:
			continue
		var in_wind := false
		for wz in active_wind_zones:
			if wz.contains_local_point(node_ent.position, 0.5):
				in_wind = true
				break
		var w_lbl := str(node_ent.get_meta("weight_label", ""))
		if w_lbl == "500g" and node_ent is RigidBody3D and not in_wind:
			tracked_500g.append({"node": node_ent, "start_pos": node_ent.position})
		elif w_lbl == "800g" and node_ent is WoodenPin and not in_wind:
			tracked_800g.append({"node": node_ent, "start_pos": node_ent.position})
		elif w_lbl == "20kg" and node_ent is RigidBody3D:
			tracked_20kg.append({"node": node_ent, "start_pos": node_ent.position})

	assert_gt(float(tracked_500g.size()), 0.0, "Found unhit 500g RigidBody3D obstacles on sloped track")
	assert_gt(float(tracked_800g.size()), 0.0, "Found unhit 800g WoodenPin obstacles on sloped track")
	assert_gt(float(tracked_20kg.size()), 0.0, "Found unhit 20kg RigidBody3D obstacles on sloped track")

	var ball_start_world: Vector3 = world.player_ball.global_position
	var ball_start_local: Vector3 = world.track_generator.world_to_track_local(ball_start_world)

	# Simulate 30 physics frames, including lateral input frames to verify gravity & camera never tilt!
	for f in range(30):
		if f >= 10 and f < 20:
			world.override_tilt_input = 1.0
		else:
			world.override_tilt_input = 0.0
		await scene_tree.physics_frame
		var step_g_vec: Vector3 = PhysicsServer3D.area_get_param(space_rid, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR)
		assert_approx(step_g_vec.x, 0.0, 0.001, "Space gravity X stays 0.0 even under lateral thrust input")
		assert_approx(world.chase_camera.rotation_degrees.z, 0.0, 0.001, "Camera roll stays 0.0 under lateral thrust input")

	var ball_end_world: Vector3 = world.player_ball.global_position
	var ball_end_local: Vector3 = world.track_generator.world_to_track_local(ball_end_world)
	assert_lt(ball_end_local.z, ball_start_local.z - 2.0, "PlayerBall3D rolls downhill along sloped track -Z")
	assert_lt(ball_end_world.y, ball_start_world.y - 0.3, "PlayerBall3D descends in world Y along -11° sloped track")

	var max_disp_500g := 0.0
	for item in tracked_500g:
		var rb := item["node"] as Node3D
		if rb != null and is_instance_valid(rb):
			max_disp_500g = maxf(max_disp_500g, rb.position.distance_to(item["start_pos"] as Vector3))
	assert_lt(max_disp_500g, 0.15, "Unhit 500g rigidbodies stay stationary on -11° slope (< 0.15m over 30 frames)")

	var max_disp_800g := 0.0
	for item in tracked_800g:
		var rb := item["node"] as Node3D
		if rb != null and is_instance_valid(rb):
			max_disp_800g = maxf(max_disp_800g, rb.position.distance_to(item["start_pos"] as Vector3))
	assert_lt(max_disp_800g, 0.15, "Unhit 800g WoodenPins stay stationary upright on -11° slope (< 0.15m over 30 frames)")

	var max_disp_20kg := 0.0
	for item in tracked_20kg:
		var rb := item["node"] as Node3D
		if rb != null and is_instance_valid(rb):
			max_disp_20kg = maxf(max_disp_20kg, rb.position.distance_to(item["start_pos"] as Vector3))
	assert_lt(max_disp_20kg, 0.15, "Unhit 20kg rigidbodies stay stationary on -11° slope (< 0.15m over 30 frames)")

	world.queue_free()
	await scene_tree.process_frame


func _test_deterministic_seed_across_levels_and_legendary_exclusion() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		return

	var world_a = main_packed.instantiate()
	var world_b = main_packed.instantiate()
	scene_tree.root.add_child(world_a)
	scene_tree.root.add_child(world_b)
	await scene_tree.physics_frame

	var has_seed_restart: bool = world_a.has_method("restart_run_with_seed_text")
	assert_true(has_seed_restart, "GameWorld3D exposes restart_run_with_seed_text(raw_text)")
	if not has_seed_restart:
		world_a.queue_free()
		world_b.queue_free()
		await scene_tree.process_frame
		return

	# 1. Exact reproduction of "TABLETOP2026" across Level 1 & Level 2 even when picking different stackable cards
	world_a.call("restart_run_with_seed_text", "TABLETOP2026")
	world_b.call("restart_run_with_seed_text", "TABLETOP2026")
	assert_eq(world_a.run_state.seed_text, "TABLETOP2026", "RunState preserves custom seed_text 'TABLETOP2026'")
	assert_eq(world_a.run_state.run_seed, world_b.run_state.run_seed, "Both runs derive identical run_seed")

	var l1_track_a := _capture_world_track_state(world_a)
	var l1_track_b := _capture_world_track_state(world_b)
	assert_eq(l1_track_a["chunk_types"], l1_track_b["chunk_types"], "TABLETOP2026 Level 1 chunks match 100%")
	assert_eq(l1_track_a["entity_records"], l1_track_b["entity_records"], "TABLETOP2026 Level 1 entities match 100%")

	world_a.player_ball.global_position = world_a.track_generator.track_local_to_world(Vector3(0.0, 1.0, world_a.track_generator.finish_z - 0.1))
	world_a.on_finish_line_crossed()
	world_a.simulate_race_step(0.0)
	world_b.player_ball.global_position = world_b.track_generator.track_local_to_world(Vector3(0.0, 1.0, world_b.track_generator.finish_z - 0.1))
	world_b.on_finish_line_crossed()
	world_b.simulate_race_step(0.0)
	var l1_draft_a := _capture_draft_ids(world_a.current_draft_choices)
	var l1_draft_b := _capture_draft_ids(world_b.current_draft_choices)
	assert_eq(l1_draft_a, l1_draft_b, "TABLETOP2026 Level 1 3-card draft choices match 100%")

	# Pick two different stackable upgrades on Level 1 (e.g. first stackable vs second stackable)
	var stackable_indices: Array[int] = []
	for idx in range(world_a.current_draft_choices.size()):
		if world_a.current_draft_choices[idx].max_rank != 1:
			stackable_indices.append(idx)
	assert_true(stackable_indices.size() >= 2, "Level 1 draft offers at least 2 stackable cards")
	var pick_a := stackable_indices[0] if stackable_indices.size() >= 1 else 0
	var pick_b := stackable_indices[1] if stackable_indices.size() >= 2 else 0

	world_a.select_draft_upgrade(pick_a)
	world_b.select_draft_upgrade(pick_b)

	var l2_track_a := _capture_world_track_state(world_a)
	var l2_track_b := _capture_world_track_state(world_b)
	assert_eq(l2_track_a["chunk_types"], l2_track_b["chunk_types"], "TABLETOP2026 Level 2 chunks match 100% despite different Level 1 picks")
	assert_eq(l2_track_a["entity_records"], l2_track_b["entity_records"], "TABLETOP2026 Level 2 entities match 100% despite different Level 1 picks")

	world_a.player_ball.global_position = world_a.track_generator.track_local_to_world(Vector3(0.0, 1.0, world_a.track_generator.finish_z - 0.1))
	world_a.on_finish_line_crossed()
	world_a.simulate_race_step(0.0)
	world_b.player_ball.global_position = world_b.track_generator.track_local_to_world(Vector3(0.0, 1.0, world_b.track_generator.finish_z - 0.1))
	world_b.on_finish_line_crossed()
	world_b.simulate_race_step(0.0)
	var l2_draft_a := _capture_draft_ids(world_a.current_draft_choices)
	var l2_draft_b := _capture_draft_ids(world_b.current_draft_choices)
	assert_eq(l2_draft_a.size(), 3, "Build A has three eligible choices")
	assert_eq(l2_draft_b.size(), 3, "Build B has three eligible choices")

	# Draft depends on build eligibility; layout does not. Unique-trait exclusions
	# are covered by test_upgrade_state across 100 consecutive drafts.

	world_a.queue_free()
	world_b.queue_free()
	await scene_tree.process_frame


func _test_hud_seed_modal_pause_bonus_ring_and_summary_seed_actions() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		return

	var world = main_packed.instantiate()
	scene_tree.root.add_child(world)
	await scene_tree.physics_frame

	assert_true(
		world.hud_overlay.get_node_or_null("SeedModal") == null,
		"Mid-run SeedModal is removed from HudOverlay (seed lives on StartScreen)"
	)
	assert_false(
		world.hud_overlay.has_method("open_seed_dialog"),
		"HudOverlay no longer exposes mid-run open_seed_dialog"
	)
	assert_true(world.summary_panel.has_signal("retry_level_requested"), "RunSummaryPanel can retry the failed level")
	assert_false(world.summary_panel.has_signal("restart_same_seed_requested"), "RunSummaryPanel no longer offers same-seed reselect")

	world.set_start_screen_seed_text("RING_AND_SUMMARY_88")
	world.select_starter_ball(0)
	await scene_tree.physics_frame

	# 1. Bonus ring signal adds +0.8s to RunState countdown
	world.run_state.time_remaining = 20.0
	world.track_generator.bonus_ring_collected.emit(null)
	assert_approx(world.run_state.time_remaining, 20.0, 0.01, "Ring collection never changes time")

	# 2. Player-triggered barrel boosts once; unowned debris only clears.
	var barrel_ball = TrackEntityFactory.create_explosive_barrel(Vector3(0.0, 0.65, -20.0))
	world.track_generator._spawn_entity(barrel_ball)
	world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0.0, 0.7, -21.0))
	world.player_ball.linear_velocity = -world.track_generator.get_track_root().global_transform.basis.z.normalized() * 10.0
	var barrel_distance: float = barrel_ball.global_position.distance_to(world.player_ball.global_position)
	barrel_ball.on_body_contact(world.player_ball)
	world.player_ball.resolve_effects()
	var speed_after_ball_blast: float = world.player_ball.linear_velocity.length()
	assert_approx(speed_after_ball_blast, 10.0 + 3.0 * (1.0 - barrel_distance / (ExplosiveBarrel.BLAST_RADIUS * 1.25)), 0.01, "Ball-triggered blast uses the 3m/s base with falloff")
	assert_lt(speed_after_ball_blast, 13.01, "Ball-triggered barrel blast boosts player_ball exactly once (no double boost)")

	var barrel_debris = TrackEntityFactory.create_explosive_barrel(Vector3(0.0, 0.65, -30.0))
	var fast_debris = TrackEntityFactory.create_crate(Vector3(0.0, 0.65, -29.0), "light")
	world.track_generator._spawn_entity(barrel_debris)
	world.track_generator._spawn_entity(fast_debris)
	world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0.0, 0.7, -31.5))
	world.player_ball.linear_velocity = -world.track_generator.get_track_root().global_transform.basis.z.normalized() * 10.0
	fast_debris.linear_velocity = Vector3(0.0, 4.0, -15.0)
	barrel_debris.on_body_contact(fast_debris)
	world.player_ball.resolve_effects()
	assert_true(barrel_debris.is_detonated, "Unowned debris can still detonate a barrel")
	assert_approx(world.player_ball.linear_velocity.length(), 10.0, 0.01, "Unowned debris cannot give the nearby player a scripted boost")

	# Distant barrel detonation (> 42m away) does not shake ChaseCamera3D
	world.chase_camera._shake_trauma = 0.0
	var far_origin: Vector3 = world.player_ball.global_position + Vector3(0.0, 0.0, -100.0)
	var blast_ctx := PhysicsEventContext.new()
	blast_ctx.world_pos = far_origin
	blast_ctx.wave_radius = 6.5
	world._on_barrel_detonated(blast_ctx, barrel_debris)
	assert_approx(world.chase_camera._shake_trauma, 0.0, 0.0001, "Barrel detonation 100m away (> 42m) adds zero camera shake")
	var near_origin: Vector3 = world.player_ball.global_position + Vector3(0.0, 0.0, -10.5)
	blast_ctx.world_pos = near_origin
	world._on_barrel_detonated(blast_ctx, barrel_debris)
	assert_gt(world.chase_camera._shake_trauma, 0.25, "Nearby barrel detonation (10.5m) adds distance-attenuated camera shake")

	# 3. Failure summary retries the level, and the remaining button still opens a fresh start screen
	world.simulate_race_step(35.0)
	assert_eq(world.game_state, "GAME_OVER", "Timeout enters GAME_OVER")
	var continue_btn := world.summary_panel.find_child("ContinueButton", true, false) as Button
	assert_true(continue_btn != null and not continue_btn.visible, "Failure summary hides the continue button")
	var summary_text := ""
	for child in world.summary_panel.find_children("*", "Button", true, false):
		summary_text += child.text
	assert_true(summary_text.contains("重新挑战本关"), "Summary offers a current-level retry")
	assert_false(summary_text.contains("同种子"), "Summary no longer offers same-seed reselect")
	world.summary_panel.emit_signal("retry_level_requested")
	assert_eq(world.game_state, "RACING", "retry_level_requested resumes the failed level")
	assert_eq(world.run_state.seed_text, "RING_AND_SUMMARY_88", "Level retry keeps the current seed")
	assert_approx(world.run_state.time_remaining, 30.0, 0.05, "Level retry restores a full timer")
	world.simulate_race_step(35.0)
	assert_eq(world.game_state, "GAME_OVER", "Retried level can still time out")
	world.summary_panel.emit_signal("restart_requested")
	assert_eq(world.game_state, "START_SCREEN", "restart_requested returns to START_SCREEN with fresh random seed")
	assert_true(world.run_state.seed_text != "RING_AND_SUMMARY_88", "Fresh restart rolls a new random seed")

	world.queue_free()
	await scene_tree.process_frame


func _test_pause_holds_the_level() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		return
	var world = main_packed.instantiate()
	scene_tree.root.add_child(world)
	await scene_tree.physics_frame
	world.set_start_screen_seed_text("PAUSE_LEVEL_9")
	world.select_starter_ball(0)
	await scene_tree.physics_frame

	var pause_btn := world.hud_overlay.find_child("PauseButton", true, false) as Button
	assert_true(pause_btn != null and pause_btn.visible, "Racing HUD shows a top-left pause button")
	world.run_state.time_remaining = 21.5
	world.run_state.record_smash(2)
	var held_pos: Vector3 = world.player_ball.global_position
	pause_btn.pressed.emit()
	assert_eq(world.game_state, "PAUSED", "Pause button opens the pause screen")
	assert_false(world.hud_overlay.visible, "HUD hides behind the pause card")
	assert_true(world.summary_panel.visible, "Pause reuses the summary card")
	assert_eq(world.summary_panel._title_label.text, "暂停", "Pause card titles the break")
	var continue_btn := world.summary_panel.find_child("ContinueButton", true, false) as Button
	assert_true(continue_btn != null and continue_btn.visible, "Pause card shows a continue button")
	assert_true(continue_btn.text.contains("继续游戏"), "Continue button is labeled for resuming the run")
	world.simulate_race_step(5.0)
	await scene_tree.physics_frame
	assert_approx(world.run_state.time_remaining, 21.5, 0.01, "Pause freezes the round timer")
	assert_approx(world.player_ball.global_position.distance_to(held_pos), 0.0, 0.05, "Pause holds the ball in place")
	assert_eq(world.run_state.total_smashed, 2, "Pause keeps smashes earned so far")

	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	world.summary_panel._unhandled_input(esc)
	assert_eq(world.game_state, "RACING", "Esc resumes the paused level")
	assert_true(world.hud_overlay.visible, "HUD returns after resume")
	assert_false(world.summary_panel.visible, "Pause card closes on resume")
	assert_approx(world.run_state.time_remaining, 21.5, 0.01, "Resume keeps the remaining time")

	var far_pos: Vector3 = world.track_generator.track_local_to_world(Vector3(1.4, 1.2, -36.0))
	world.player_ball.global_position = far_pos
	world.player_ball.linear_velocity = -world.track_generator.get_track_root().global_transform.basis.z.normalized() * 8.0
	await scene_tree.physics_frame
	var paused_at: Vector3 = world.player_ball.global_position
	world._unhandled_input(esc)
	assert_eq(world.game_state, "PAUSED", "Esc also opens pause during a level")
	var retry_btn := world.summary_panel.find_child("RetryLevelButton", true, false) as Button
	retry_btn.pressed.emit()
	assert_eq(world.game_state, "RACING", "Retry from pause restarts the current level")
	assert_eq(world.run_state.current_level, 1, "Pause retry stays on this level")
	assert_eq(world.run_state.total_smashed, 0, "Pause retry restores the level-start smash count")
	assert_approx(world.run_state.time_remaining, 30.0, 0.05, "Pause retry restores a full timer")
	assert_false(world.summary_panel.visible, "Retry closes the pause card")
	var restarted_local: Vector3 = world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_lt(absf(BalanceConfig.START_Z - restarted_local.z), 3.0, "Pause retry places the ball at the level start")
	assert_gt(world.player_ball.global_position.distance_to(paused_at), 20.0, "Pause retry leaves the pause position")
	assert_lt(world.chase_camera.global_position.distance_to(world.player_ball.global_position), 20.0, "Pause retry snaps the camera back to the ball")
	await scene_tree.physics_frame
	await scene_tree.physics_frame
	var after_local: Vector3 = world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_lt(absf(BalanceConfig.START_Z - after_local.z), 4.0, "Pause retry stays at the level start after physics steps")

	world.queue_free()
	await scene_tree.process_frame


func _test_run_report_reset() -> void:
	var world := GameWorld3D.new()
	scene_tree.root.add_child(world)
	await scene_tree.process_frame
	world.set_physics_process(false)
	for restart in [["restart_run", [101]], ["restart_run_with_seed_text", ["101"]], ["open_start_screen", ["101"]], ["set_start_screen_seed_text", ["101"]]]:
		world.restart_run(101)
		world.telemetry.record_event("fall", "player")
		world.telemetry.finish_level(true, 10.0, 120.0)
		world._start_level(2)
		world.simulate_race_step(35.0)
		world.callv(restart[0], restart[1])
		if world.game_state == "START_SCREEN":
			world.select_starter_ball(0)
		assert_eq(world.telemetry.history.size(), 0, "Restart clears previous run reports: " + restart[0])
		world.simulate_race_step(35.0)
		assert_eq(world.telemetry.history.size(), 1, "Second run only reports its own failed level")
		assert_true(world.summary_panel._stats_label.text.contains("最近1关坠落0次"), "Summary cannot inherit previous run falls")
	world.queue_free()
	await scene_tree.process_frame


func _test_ramp_gap_central_jump_and_forward_respawn() -> void:
	var world := GameWorld3D.new()
	scene_tree.root.add_child(world)
	await scene_tree.process_frame
	world.set_physics_process(false)

	# 1. Deterministically locate a Level 3 seed that opens with RampGap at entry_z = -1.5.
	# Even entering off-center at x = 2.0m from 0 m/s standstill clears the gap and triggers a land event.
	var ramp_seed := 0
	for candidate_seed in range(672559, 672620):
		var probe_ramp := LevelPlan.create(3, candidate_seed)
		if probe_ramp.chunk_at(0).type == "RampGap":
			ramp_seed = candidate_seed
			break
	assert_gt(ramp_seed, 0, "Located deterministic Level 3 opening RampGap seed")
	var ramp_seed_text := str(ramp_seed)
	world.restart_run_with_seed_text(ramp_seed_text)
	world._start_level(3)
	assert_eq(world.track_generator.plan.chunk_at(0).type, "RampGap", "Seed %s Level 3 opens with RampGap" % ramp_seed_text)
	world.player_ball.reset_for_track(
		world.track_generator.track_local_to_world(Vector3(2.0, world.player_ball.current_radius + 0.15, -1.5))
	)
	await scene_tree.physics_frame
	for _f in range(180):
		world.simulate_race_step(1.0 / 60.0)
		await scene_tree.physics_frame
	var after_jump_local := world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_false(world.player_ball.is_respawning, "Off-center RampGap launch does not fall into gap")
	assert_eq(int(world.telemetry.current.events.get("fall", 0)), 0, "Zero falls when rolling over opening RampGap")
	assert_gt(after_jump_local.y, 0.2, "Ball stays supported on top of landing deck after RampGap jump")
	assert_lt(after_jump_local.z, -21.0, "Ball clears opening RampGap onto landing deck")
	assert_gt(int(world.telemetry.current.events.get("land", 0)), 0, "Opening RampGap jump still qualifies a land physics event")

	# 1b. Rugby (highest drag 0.32) and light_shell + air_ignition (exact screenshot build) also clear opening RampGap cleanly.
	var catalog := UpgradeCatalog.new()
	world.open_start_screen(ramp_seed_text)
	var rugby_idx := 0
	for i in range(world.current_starter_balls.size()):
		if world.current_starter_balls[i].shape_type == "rugby":
			rugby_idx = i
			break
	world.select_starter_ball(rugby_idx)
	world.synergy_bus.apply_upgrade(catalog.get_upgrade("light_shell"))
	world.synergy_bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	world._start_level(3)
	await scene_tree.physics_frame
	for _f in range(180):
		world.simulate_race_step(1.0 / 60.0)
		await scene_tree.physics_frame
	var rugby_after_local := world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_eq(int(world.telemetry.current.events.get("fall", 0)), 0, "Rugby with light_shell + air_ignition clears opening RampGap with zero falls")
	assert_lt(rugby_after_local.z, -21.0, "Rugby clears opening RampGap onto landing deck")

	# 1c. Even entering the RampGap foot at crawl speed (1.5 m/s at z = -7.6m, having missed all prior boosts) clears the gap cleanly.
	world._start_level(3)
	world.player_ball.reset_for_track(
		world.track_generator.track_local_to_world(Vector3(0.0, world.player_ball.current_radius + 0.05, -7.6))
	)
	world.player_ball.linear_velocity = (-world.track_generator.get_track_root().global_transform.basis.z.normalized()) * 1.5
	await scene_tree.physics_frame
	for _f in range(150):
		world.simulate_race_step(1.0 / 60.0)
		await scene_tree.physics_frame
	var crawl_after_local := world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_eq(int(world.telemetry.current.events.get("fall", 0)), 0, "Crawl-speed entry onto RampGap ramp still clears the gap")
	assert_lt(crawl_after_local.z, -21.0, "Crawl-speed RampGap entry lands past the gap")

	# 2. Climbing RampGap slope must not record slope as last_safe_pos, and falling into RampGap
	# respawns forward onto the post-gap flat landing deck with zero repeat fall loop.
	world._start_level(3)
	await scene_tree.physics_frame
	world.player_ball.global_position = world.track_generator.track_local_to_world(
		Vector3(0.0, 0.35 + world.player_ball.current_radius, -9.8)
	)
	for _f in range(3):
		world.simulate_race_step(1.0 / 60.0)
		await scene_tree.physics_frame
	assert_gt(world.player_ball.last_safe_pos.z, -7.5, "RampGap upward slope does not overwrite last_safe_pos")

	world.player_ball.global_position = world.track_generator.track_local_to_world(Vector3(0.0, -9.5, -16.0))
	world.simulate_race_step(1.0 / 60.0)
	assert_true(world.player_ball.is_respawning, "Dropping into RampGap abyss starts respawn")
	assert_eq(int(world.telemetry.current.events.get("fall", 0)), 1, "Fall into RampGap increments fall count once")

	for _f in range(75):
		world.simulate_race_step(1.0 / 60.0)
		await scene_tree.physics_frame
	assert_false(world.player_ball.is_respawning, "Respawn completes after 1.2s penalty")
	var restored_local := world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_lt(restored_local.z, -18.5, "RampGap fall respawns forward onto post-gap landing deck")
	assert_lt(absf(restored_local.x), 0.25, "Forward respawn centers ball on landing deck")

	for _f in range(90):
		world.simulate_race_step(1.0 / 60.0)
		await scene_tree.physics_frame
	var post_roll_local := world.track_generator.world_to_track_local(world.player_ball.global_position)
	assert_eq(int(world.telemetry.current.events.get("fall", 0)), 1, "Ball never loops into a second RampGap fall after respawn")
	assert_lt(post_roll_local.z, -25.0, "Ball continues rolling smoothly down the track after forward respawn")

	# 3. NarrowBridge fall also advances respawn anchor onto the wide post-bridge exit slab.
	var found_nb := {}
	for candidate_seed in range(1001, 1060):
		var probe_plan := LevelPlan.create(4, candidate_seed)
		for idx in range(6):
			var rec := probe_plan.chunk_at(idx)
			if not rec.is_empty() and rec.type == "NarrowBridge":
				found_nb = {"seed": candidate_seed, "record": rec}
				break
		if not found_nb.is_empty():
			break
	assert_false(found_nb.is_empty(), "Located deterministic NarrowBridge seed for respawn check")
	if not found_nb.is_empty():
		world.restart_run(int(found_nb.seed))
		world._start_level(4)
		var nb_rec: Dictionary = found_nb.record
		var bridge_anchor := world.track_generator.resolve_respawn_anchor(
			Vector3(3.8, -9.5, float(nb_rec.entry_z) - 12.0),
			Vector3(0.0, 0.75, float(nb_rec.entry_z) - 1.5),
			world.player_ball.current_radius
		)
		assert_approx(bridge_anchor.z, float(nb_rec.entry_z) - 21.2, 0.05, "NarrowBridge fall resolves forward onto wide exit slab")
		assert_approx(bridge_anchor.x, 0.0, 0.01, "NarrowBridge forward respawn centers X at 0.0")

	world.queue_free()
	await scene_tree.process_frame
