extends SceneTree

func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	root.size = Vector2i(1280, 720)
	var world := GameWorld3D.new()
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	await _save("start")

	world.restart_run_with_seed_text("UI_REVIEW")
	world.player_ball.set_physics_process(false)
	var catalog := UpgradeCatalog.new()
	for def in catalog.get_all_upgrades():
		world.synergy_bus.apply_upgrade(def)
	world._start_level(18)
	world.player_ball.set_paused(true)
	world._set_world_simulation_active(false)
	world.synergy_bus.loss_cell.energy_j = 37.5
	world.hud_overlay.visible = true
	world._refresh_hud()
	await _save("hud-full-build")

	# Showcase HUD during active rightward push with green/red items ahead
	_stage_hud_push_right(world)
	await _save("hud-push-right")

	world.override_tilt_input = null
	world._thrust_right_active = false
	world.thrust_controller.reset()
	world.player_ball.clear_thrust_indicators()
	world._refresh_hud()
	world.hud_overlay.visible = false

	var previews: Array[Dictionary] = []
	for id in ["light_shell", "landing_wave", "loss_cell"]:
		previews.append(UpgradeEffects.preview(catalog.get_upgrade(id), world.synergy_bus.build, {"land": true, "smash": true}))
	world.draft_panel.show_choices(17, previews, world.track_generator.total_length, {"elapsed_s": 8.2, "finish_speed_mps": 14.6, "remaining_s": 7.3, "falls": 0})
	await _save("draft-three")

	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	world.draft_panel._unhandled_input(key)
	await _save("draft-details")

	previews.resize(1)
	world.draft_panel.show_choices(17, previews, world.track_generator.total_length, {})
	await _save("draft-one")

	world.draft_panel.visible = false
	world.hud_overlay.visible = false
	world._enter_game_over()
	await _save("summary")

	# Clean 3D track showcase comparing positive green, negative red, and warm neutral entities
	_stage_track_colors_showcase(world)
	await _save("track-colors")

	world.queue_free()
	await process_frame
	quit()


func _stage_hud_push_right(world: GameWorld3D) -> void:
	world.game_state = "RACING"
	world.hud_overlay.visible = true
	world.draft_panel.visible = false
	world.summary_panel.visible = false
	world.start_screen_panel.visible = false
	world.run_state.time_remaining = 21.45

	var track_root := world.track_generator.get_track_root()
	for ent in world.track_generator.active_entities.duplicate():
		if is_instance_valid(ent):
			ent.free()
	world.track_generator.active_entities.clear()

	# Add visible green positive & red negative items down-track from the ball
	var hud_props: Array[Node3D] = [
		TrackEntityFactory.create_boost_pad(Vector3(-2.6, 0.06, -9.0), 2.4),
		TrackEntityFactory.create_explosive_barrel(Vector3(-1.4, 0.65, -14.0)),
		TrackEntityFactory.create_aerial_bonus_ring(Vector3(-2.4, 2.5, -18.5), true),
		TrackEntityFactory.create_slime_zone(Vector3(2.8, 0.05, -10.0), Vector2(2.4, 4.2)),
		TrackEntityFactory.create_bouncer_slime(Vector3(1.9, 0.62, -13.2), 1.5),
		TrackEntityFactory.create_crate(Vector3(3.4, 0.50, -16.0), "light", -14.0),
	]
	for prop in hud_props:
		track_root.add_child(prop)
		world.track_generator.active_entities.append(prop)

	var ball_local := Vector3(0.0, world.player_ball.current_radius + 0.15, -3.5)
	var ball_world := world.track_generator.track_local_to_world(ball_local)
	world.player_ball.global_position = ball_world
	world.chase_camera.snap_to_target(ball_world)
	world._thrust_right_active = true
	world.thrust_controller.current_axis = 1.0

	var center_2d := world.chase_camera.unproject_position(ball_world)
	var edge_world := ball_world + world.chase_camera.global_transform.basis.x.normalized() * world.player_ball.current_radius
	var radius_px := clampf(center_2d.distance_to(world.chase_camera.unproject_position(edge_world)), 24.0, 110.0)
	world.hud_overlay.set_ball_screen_anchor(center_2d, radius_px)
	world.hud_overlay.update_from_state(
		world.run_state,
		world.synergy_bus.build,
		{
			"length_m": world.track_generator.total_length,
			"speed_mps": 18.4,
			"energy_j": 37.5,
			"capacity_j": world.synergy_bus.loss_cell.capacity_j,
			"respawning": false,
			"thrust_left": false,
			"thrust_right": true,
		},
		world.track_generator.total_length * 0.38,
		1.0
	)


func _stage_track_colors_showcase(world: GameWorld3D) -> void:
	world._set_world_simulation_active(false)
	world.hud_overlay.visible = false
	world.draft_panel.visible = false
	world.summary_panel.visible = false
	world.start_screen_panel.visible = false

	world.track_generator.clear_track()
	var showcase_root := Node3D.new()
	showcase_root.name = "ShowcaseTrack"
	showcase_root.rotation_degrees = Vector3(TrackGenerator3D.TRACK_SLOPE_PITCH_DEG, 0.0, 0.0)
	world.track_generator.add_child(showcase_root)
	world.track_generator._track_root = showcase_root

	var floor_chunk := TrackChunkBase.new()
	showcase_root.add_child(floor_chunk)
	floor_chunk.build_safe_straight(2.0, 28.0)

	# Left side: Positive Green entities (BoostPad, SpringPad, ExplosiveBarrel, AerialBonusRing)
	# Center: Neutral entity (PinballBumper)
	# Right side: Negative Red entities (SlimeZone, BouncerSlime, WoodenPin, CrateObstacle, ShieldBrute)
	var entities: Array[Node3D] = [
		TrackEntityFactory.create_boost_pad(Vector3(-3.5, 0.06, -5.8), 2.4),
		TrackEntityFactory.create_spring_pad(Vector3(-3.5, 0.0, -10.6)),
		TrackEntityFactory.create_explosive_barrel(Vector3(-1.5, 0.65, -8.2)),
		TrackEntityFactory.create_aerial_bonus_ring(Vector3(-2.7, 2.45, -14.2), true),
		TrackEntityFactory.create_pinball_bumper(Vector3(0.0, 0.65, -10.8)),
		TrackEntityFactory.create_slime_zone(Vector3(3.3, 0.05, -6.2), Vector2(2.8, 3.8)),
		TrackEntityFactory.create_wooden_pin(Vector3(1.5, 0.79, -5.4)),
		TrackEntityFactory.create_wooden_pin(Vector3(2.1, 0.79, -5.8)),
		TrackEntityFactory.create_bouncer_slime(Vector3(1.7, 0.62, -8.8), 1.5),
		TrackEntityFactory.create_crate(Vector3(4.1, 0.50, -9.8), "light", -14.0),
		TrackEntityFactory.create_crate(Vector3(4.2, 0.62, -13.2), "medium", 18.0),
		TrackEntityFactory.create_shield_brute(Vector3(2.1, 0.73, -13.4)),
	]
	for ent in entities:
		ent.process_mode = Node.PROCESS_MODE_DISABLED
		showcase_root.add_child(ent)

	var ball_world := world.track_generator.track_local_to_world(Vector3(0.0, world.player_ball.current_radius + 0.15, -1.6))
	world.player_ball.global_position = ball_world
	world.player_ball.clear_thrust_indicators()
	world.chase_camera.position = ball_world + Vector3(0.0, 6.4, 7.6)
	world.chase_camera.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	world.chase_camera.fov = 64.0


func _save(label: String) -> void:
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://build/screenshots")
	var image := root.get_texture().get_image()
	var path := "res://build/screenshots/" + label + ".png"
	image.save_png(path)
	print("SCREENSHOT " + path)
