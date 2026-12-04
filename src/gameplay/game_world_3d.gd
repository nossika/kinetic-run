class_name GameWorld3D
extends Node3D

var game_state: String = "START_SCREEN"
var run_state: RunState = RunState.new()
var synergy_bus: PhysicsSynergyBus = PhysicsSynergyBus.new()
var upgrade_catalog: UpgradeCatalog = UpgradeCatalog.new()
var thrust_controller: LateralThrustController = LateralThrustController.new()

var track_generator: TrackGenerator3D = null
var player_ball: PlayerBall3D = null
var chase_camera: ChaseCamera3D = null
var start_screen_panel: StartScreenPanel = null
var hud_overlay: HudOverlay = null
var draft_panel: UpgradeDraftPanel = null
var summary_panel: RunSummaryPanel = null

var current_starter_balls: Array[StarterBallDefinition] = []
var selected_starter_ball: StarterBallDefinition = null
var current_draft_choices: Array[UpgradeDefinition] = []
var override_tilt_input: Variant = null

var telemetry := RunTelemetry.new()
var _finish_pending: bool = false
var _previous_local_pos := Vector3.ZERO
var _thrust_left_active: bool = false
var _thrust_right_active: bool = false
var _level_start_peak_speed := 0.0
var _level_start_peak_energy := 0.0
var _level_start_smashes := 0
var _level_start_history := 0

var _vfx_rings: Array[Dictionary] = []


func _ready() -> void:
	_setup_lighting_and_sky()
	_setup_world_nodes()
	_setup_ui_layer()
	open_start_screen("")


func _exit_tree() -> void:
	if get_world_3d() != null:
		PhysicsServer3D.space_set_active(get_world_3d().space, true)


func _setup_lighting_and_sky() -> void:
	var is_headless := DisplayServer.get_name() == "headless"
	var env := Environment.new()
	if not is_headless:
		var sky := Sky.new()
		var sky_tex := MaterialLibrary.load_storybook_sky_texture()
		if sky_tex != null:
			var pano_mat := PanoramaSkyMaterial.new()
			pano_mat.panorama = sky_tex
			pano_mat.energy_multiplier = 0.80
			sky.sky_material = pano_mat
		else:
			var sky_mat := ProceduralSkyMaterial.new()
			sky_mat.sky_top_color = Color(0.20, 0.56, 0.88)
			sky_mat.sky_horizon_color = Color(0.54, 0.80, 0.96)
			sky_mat.ground_horizon_color = Color(0.54, 0.80, 0.96)
			sky_mat.ground_bottom_color = Color(0.36, 0.66, 0.90)
			sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.sky_rotation = Vector3(deg_to_rad(-12.0), 0.0, 0.0)
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.46, 0.76, 0.94)

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.80
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.24
	env.ambient_light_color = Color(0.84, 0.90, 0.98)
	env.ambient_light_energy = 0.18

	# Crisp storybook distance: virtually zero white haze so silhouettes stay razor-clear
	env.fog_enabled = true
	env.fog_light_color = Color(0.46, 0.76, 0.96)
	env.fog_light_energy = 0.72
	env.fog_density = 0.00018
	env.fog_sky_affect = 0.0

	env.glow_enabled = false

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "MainSunLight"
	sun.rotation_degrees = Vector3(-54.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.89)
	sun.light_energy = 0.86
	sun.shadow_opacity = 0.90
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 62.0
	sun.shadow_enabled = not is_headless
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFillLight"
	fill.rotation_degrees = Vector3(-34.0, 148.0, 0.0)
	fill.light_color = Color(0.80, 0.88, 1.0)
	fill.light_energy = 0.12
	fill.shadow_enabled = false
	add_child(fill)


func _setup_world_nodes() -> void:
	track_generator = TrackGenerator3D.new()
	track_generator.name = "TrackGenerator3D"
	track_generator.finish_crossed.connect(on_finish_line_crossed)
	track_generator.barrel_detonated.connect(_on_barrel_detonated)
	track_generator.chain_reaction_controller.detonated.connect(_on_chain_monster_detonated)
	track_generator.bonus_ring_collected.connect(_on_bonus_ring_collected)
	add_child(track_generator)

	player_ball = PlayerBall3D.new()
	player_ball.name = "PlayerBall3D"
	add_child(player_ball)
	player_ball.setup(synergy_bus)
	player_ball.safe_flight_provider = func(): return track_generator.has_safe_flight_region(track_generator.world_to_track_local(player_ball.global_position))
	player_ball.respawn_state_changed.connect(func(active):
		if active:
			track_generator.clear_temporary_rings()
			telemetry.record_event("fall", "player"))
	player_ball.wave_entities_provider = func(): return track_generator.active_entities
	player_ball.effect_queue.wave_processed.connect(func(ctx): _spawn_vfx_ring(ctx.world_pos, ctx.wave_radius))
	player_ball.target_smashed.connect(_on_target_smashed)
	player_ball.effect_receipt.connect(telemetry.record_receipt)
	player_ball.normalized_event.connect(func(ctx): telemetry.record_event(ctx.event_name, ctx.entity_id))

	chase_camera = ChaseCamera3D.new()
	chase_camera.name = "ChaseCamera3D"
	chase_camera.current = true
	add_child(chase_camera)


func _setup_ui_layer() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "UILayer"
	add_child(canvas)

	hud_overlay = HudOverlay.new()
	hud_overlay.pause_requested.connect(request_pause)
	canvas.add_child(hud_overlay)

	start_screen_panel = StartScreenPanel.new()
	start_screen_panel.starter_ball_selected.connect(select_starter_ball)
	start_screen_panel.seed_changed.connect(set_start_screen_seed_text)
	start_screen_panel.randomize_seed_requested.connect(randomize_start_screen_seed)
	canvas.add_child(start_screen_panel)

	draft_panel = UpgradeDraftPanel.new()
	draft_panel.upgrade_chosen.connect(select_draft_upgrade)
	draft_panel.continue_requested.connect(continue_without_upgrade)
	canvas.add_child(draft_panel)

	summary_panel = RunSummaryPanel.new()
	summary_panel.restart_requested.connect(func() -> void: open_start_screen(""))
	summary_panel.retry_level_requested.connect(retry_current_level)
	summary_panel.continue_requested.connect(resume_from_pause)
	canvas.add_child(summary_panel)


func open_start_screen(seed_text: String = "") -> void:
	telemetry.reset_run()
	synergy_bus.reset_all()
	selected_starter_ball = null
	player_ball.apply_starter_ball(null)
	run_state.start_new_run_from_text(seed_text)
	_refresh_start_screen_state_and_preview()


func set_start_screen_seed_text(raw_text: String) -> void:
	telemetry.reset_run()
	synergy_bus.reset_all()
	selected_starter_ball = null
	run_state.start_new_run_from_text(raw_text)
	_refresh_start_screen_state_and_preview()


func randomize_start_screen_seed() -> void:
	open_start_screen("")


func _refresh_start_screen_state_and_preview() -> void:
	current_starter_balls = StarterBallCatalog.roll_starter_balls(run_state.run_seed, 3)
	if draft_panel != null:
		draft_panel.visible = false
	if summary_panel != null:
		summary_panel.visible = false
	if hud_overlay != null:
		hud_overlay.visible = false

	_set_world_simulation_active(true)
	run_state.begin_level(1)
	synergy_bus.reset_level_transient()
	thrust_controller.reset()
	_thrust_left_active = false
	_thrust_right_active = false

	track_generator.generate_track(1, run_state.run_seed)
	player_ball.track_reference = track_generator.get_track_root()
	if not current_starter_balls.is_empty():
		player_ball.apply_starter_ball(current_starter_balls[0])
	var preview_pos := track_generator.track_local_to_world(Vector3(0.0, player_ball.current_radius + 0.15, -1.5))
	player_ball.reset_for_track(preview_pos)
	player_ball.linear_velocity = Vector3.ZERO
	player_ball.angular_velocity = Vector3.ZERO
	player_ball.set_paused(true)
	chase_camera.snap_to_target(preview_pos)
	thrust_controller.apply_vertical_gravity_to_space(get_world_3d().space)
	_set_world_simulation_active(false)

	game_state = "START_SCREEN"
	if start_screen_panel != null:
		start_screen_panel.show_start_screen(run_state.seed_text, current_starter_balls)


func select_starter_ball(ball_index: int) -> void:
	if game_state != "START_SCREEN":
		return
	if ball_index < 0 or ball_index >= current_starter_balls.size():
		return
	selected_starter_ball = current_starter_balls[ball_index]
	synergy_bus.reset_all()
	player_ball.apply_starter_ball(selected_starter_ball)
	if start_screen_panel != null:
		start_screen_panel.visible = false
	if hud_overlay != null:
		hud_overlay.visible = true
	_start_level(1)


func restart_run(seed_val: int = 0) -> void:
	telemetry.reset_run()
	synergy_bus.reset_all()
	selected_starter_ball = null
	player_ball.apply_starter_ball(null)
	run_state.start_new_run(seed_val)
	if start_screen_panel != null:
		start_screen_panel.visible = false
	if hud_overlay != null:
		hud_overlay.visible = true
	if draft_panel != null:
		draft_panel.visible = false
	if summary_panel != null:
		summary_panel.visible = false
	_start_level(1)


func restart_run_with_seed_text(raw_text: String) -> void:
	telemetry.reset_run()
	synergy_bus.reset_all()
	selected_starter_ball = null
	player_ball.apply_starter_ball(null)
	run_state.start_new_run_from_text(raw_text)
	if start_screen_panel != null:
		start_screen_panel.visible = false
	if hud_overlay != null:
		hud_overlay.visible = true
	if draft_panel != null:
		draft_panel.visible = false
	if summary_panel != null:
		summary_panel.visible = false
	_start_level(1)


func request_pause() -> void:
	if game_state != "RACING" or summary_panel == null:
		return
	_set_world_simulation_active(false)
	game_state = "PAUSED"
	thrust_controller.reset()
	_thrust_left_active = false
	_thrust_right_active = false
	player_ball.clear_thrust_indicators()
	player_ball.set_paused(true)
	if hud_overlay != null:
		hud_overlay.update_thrust_indicators(0.0)
		hud_overlay.visible = false
	var local_pos := track_generator.world_to_track_local(player_ball.global_position)
	var progress := clampf(BalanceConfig.START_Z - local_pos.z, 0.0, track_generator.total_length)
	summary_panel.show_pause(run_state, synergy_bus.build, telemetry.current, telemetry.history, progress)


func resume_from_pause() -> void:
	if game_state != "PAUSED":
		return
	if summary_panel != null:
		summary_panel.visible = false
	_set_world_simulation_active(true)
	player_ball.set_paused(false)
	game_state = "RACING"
	if hud_overlay != null:
		hud_overlay.visible = true
	_refresh_hud()


func retry_current_level() -> void:
	if game_state != "GAME_OVER" and game_state != "PAUSED":
		return
	if summary_panel != null:
		summary_panel.visible = false
	run_state.peak_speed_kmh = _level_start_peak_speed
	run_state.max_kinetic_energy = _level_start_peak_energy
	run_state.total_smashed = _level_start_smashes
	while telemetry.history.size() > _level_start_history:
		telemetry.history.pop_back()
	_start_level(run_state.current_level)


func _set_world_simulation_active(active: bool) -> void:
	if track_generator != null:
		track_generator.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if is_inside_tree() and get_world_3d() != null:
		PhysicsServer3D.space_set_active(get_world_3d().space, active)


func _start_level(level: int) -> void:
	_set_world_simulation_active(true)
	_finish_pending = false
	run_state.begin_level(level)
	telemetry.begin_level(level, RunState.target_length_for_level(level))
	synergy_bus.reset_level_transient()
	thrust_controller.reset()
	_thrust_left_active = false
	_thrust_right_active = false

	track_generator.generate_track(level, run_state.run_seed)
	track_generator.apply_ring_bloom(synergy_bus.build)

	player_ball.track_reference = track_generator.get_track_root()
	player_ball.sync_from_stats()
	var start_pos := track_generator.track_local_to_world(Vector3(0.0, player_ball.current_radius + 0.15, -1.5))
	player_ball.reset_for_track(start_pos)
	_previous_local_pos = track_generator.world_to_track_local(start_pos)
	chase_camera.snap_to_target(start_pos)

	thrust_controller.apply_vertical_gravity_to_space(get_world_3d().space)

	game_state = "RACING"
	if hud_overlay != null:
		hud_overlay.visible = true
	_remember_level_start()
	_refresh_hud()


func _remember_level_start() -> void:
	_level_start_peak_speed = run_state.peak_speed_kmh
	_level_start_peak_energy = run_state.max_kinetic_energy
	_level_start_smashes = run_state.total_smashed
	_level_start_history = telemetry.history.size()


func _unhandled_input(event: InputEvent) -> void:
	if game_state != "RACING":
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		request_pause()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_update_vfx_rings(delta)
	if game_state == "RACING":
		simulate_race_step(delta)


func simulate_race_step(delta: float) -> void:
	if game_state != "RACING":
		return

	if run_state.tick_timer(delta):
		_enter_game_over()
		return

	track_generator.advance_rings(delta, true, player_ball, _previous_local_pos, track_generator.world_to_track_local(player_ball.global_position))
	var input_axis := _read_tilt_input()
	var lat_mult := synergy_bus.stats.get_stat("tilt_lateral_force_mult")
	var lat_accel := thrust_controller.compute_lateral_accel(input_axis, lat_mult, player_ball.is_airborne(), synergy_bus.stats.get_stat("air_control"))
	player_ball.step_ball(delta, thrust_controller.current_axis, lat_accel)
	track_generator.chain_reaction_controller.advance(delta)
	if player_ball.is_respawning:
		player_ball.resolve_effects()

	var spd := player_ball.linear_velocity.length()
	var ek := 0.5 * player_ball.mass * spd * spd
	run_state.record_physics_sample(spd, ek)

	chase_camera.update_camera(
		player_ball.global_position,
		thrust_controller.current_axis,
		spd,
		delta
	)

	var local_pos := track_generator.world_to_track_local(player_ball.global_position)
	track_generator.update_window(BalanceConfig.START_Z - local_pos.z, BalanceConfig.START_Z - player_ball.last_safe_pos.z)
	if not player_ball.is_respawning and track_generator.crosses_finish(_previous_local_pos, local_pos, player_ball.current_radius):
		_finish_pending = true
	_previous_local_pos = local_pos
	if _finish_pending:
		_enter_drafting()
		return

	_refresh_hud()


func _read_tilt_input() -> float:
	if override_tilt_input != null:
		var clamped := clampf(float(override_tilt_input), -1.0, 1.0)
		_thrust_left_active = clamped < -0.05
		_thrust_right_active = clamped > 0.05
		return clamped

	var left_pressed := (
		Input.is_key_pressed(KEY_LEFT)
		or Input.is_physical_key_pressed(KEY_A)
	)
	var right_pressed := (
		Input.is_key_pressed(KEY_RIGHT)
		or Input.is_physical_key_pressed(KEY_D)
	)

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var vp := get_viewport()
		if vp != null and vp.gui_get_hovered_control() == null:
			var vp_size := vp.get_visible_rect().size
			if vp_size.x > 1.0:
				var mouse_x := vp.get_mouse_position().x
				if mouse_x < vp_size.x * 0.45:
					left_pressed = true
				elif mouse_x > vp_size.x * 0.55:
					right_pressed = true

	_thrust_left_active = left_pressed
	_thrust_right_active = right_pressed
	var axis := 0.0
	if left_pressed:
		axis -= 1.0
	if right_pressed:
		axis += 1.0
	return axis


func on_finish_line_crossed() -> void:
	if game_state == "RACING" and not player_ball.is_respawning:
		var current := track_generator.world_to_track_local(player_ball.global_position)
		_finish_pending = track_generator.crosses_finish(_previous_local_pos, current, player_ball.current_radius)


func _record_level_result(completed: bool) -> void:
	var local_pos := track_generator.world_to_track_local(player_ball.global_position)
	telemetry.finish_level(completed, BalanceConfig.ROUND_SECONDS - run_state.time_remaining, BalanceConfig.START_Z - local_pos.z)


func _enter_drafting() -> void:
	telemetry.note_finish_speed(player_ball.linear_velocity.length())
	_finish_pending = false
	player_ball.cancel_pending_effects("level_complete")
	_record_level_result(true)
	_set_world_simulation_active(false)
	game_state = "DRAFTING"
	if hud_overlay != null:
		hud_overlay.visible = false
	thrust_controller.reset()
	_thrust_left_active = false
	_thrust_right_active = false
	player_ball.clear_thrust_indicators()
	player_ball.set_paused(true)

	var draft_rng := RandomNumberGenerator.new()
	draft_rng.seed = RunState.derive_draft_seed(run_state.run_seed, run_state.current_level)
	current_draft_choices = upgrade_catalog.roll_draft_choices(
		draft_rng,
		3,
		synergy_bus.build,
		LevelPlan.create(run_state.current_level + 1, run_state.run_seed).get_opportunities()
	)
	_refresh_hud()
	var previews: Array[Dictionary] = []
	var next_plan := LevelPlan.create(run_state.current_level + 1, run_state.run_seed)
	for def in current_draft_choices:
		previews.append(UpgradeEffects.preview(def, synergy_bus.build, next_plan.get_opportunities()))
	draft_panel.show_choices(run_state.current_level, previews, next_plan.total_length, telemetry.current)


func select_draft_upgrade(choice_index: int) -> void:
	if game_state != "DRAFTING":
		return
	if choice_index < 0 or choice_index >= current_draft_choices.size():
		return
	var chosen := current_draft_choices[choice_index]
	synergy_bus.apply_upgrade(chosen)
	run_state.record_upgrade(chosen.id)
	draft_panel.visible = false
	_start_level(run_state.current_level + 1)


func continue_without_upgrade() -> void:
	if game_state != "DRAFTING":
		return
	draft_panel.visible = false
	_start_level(run_state.current_level + 1)


func _enter_game_over() -> void:
	player_ball.cancel_pending_effects("timeout")
	_record_level_result(false)
	_set_world_simulation_active(false)
	game_state = "GAME_OVER"
	if hud_overlay != null:
		hud_overlay.visible = false
	thrust_controller.reset()
	_thrust_left_active = false
	_thrust_right_active = false
	player_ball.clear_thrust_indicators()
	player_ball.set_paused(true)
	_refresh_hud()
	summary_panel.show_summary(run_state, synergy_bus.build, telemetry.history)


func _on_bonus_ring_collected(ring: AerialBonusRing) -> void:
	if ring == null:
		return
	telemetry.record_event(["ring_base", "ring_bloom", "ring_trail"][ring.source_kind], PhysicsEventGate.stable_id(ring))
	if synergy_bus.get_upgrade_count("ring_trail") > 0 and ring.source_kind != AerialBonusRing.Source.TRAIL:
		track_generator.spawn_trail_ring(PhysicsEventGate.stable_id(ring), player_ball, synergy_bus.get_upgrade_count("ring_trail"))
	_refresh_hud()


func _on_target_smashed(_world_pos: Vector3) -> void:
	run_state.record_smash(1)
	chase_camera.add_shake(0.22)


func _on_chain_monster_detonated(event: PhysicsEventContext, source: ChainMonster) -> void:
	telemetry.record_event(event.event_name, event.entity_id)
	player_ball.effect_queue.enqueue_wave({
		"source_id": PhysicsEventContext.CHAIN_BURST, "source_node": weakref(source),
		"position": event.world_pos, "radius": event.wave_radius,
		"impulse_ns": event.wave_impulse, "event_context": event,
	})


func _on_barrel_detonated(event: PhysicsEventContext, source: ExplosiveBarrel) -> void:
	var origin := event.world_pos
	var radius := event.wave_radius
	if player_ball != null and chase_camera != null:
		var shake_t := clampf(1.0 - player_ball.global_position.distance_to(origin) / 42.0, 0.0, 1.0)
		if shake_t > 0.0:
			chase_camera.add_shake(0.38 * shake_t)
	if player_ball == null:
		return
	var player_owned: bool = PhysicsEventGate.has_player_owner(event) and event.owner.get_ref() == player_ball
	if player_owned and not player_ball.is_respawning:
		var dist := player_ball.global_position.distance_to(origin)
		if dist <= radius:
			var falloff := clampf(1.0 - dist / (radius * 1.25), 0.35, 1.0)
			player_ball.notify_external_boost(ExplosiveBarrel.BALL_BLAST_IMPULSE_PER_KG * player_ball.mass * falloff, origin, PhysicsEventGate.stable_id(source), "barrel")
	if not player_owned or not player_ball.is_respawning:
		# The blast is already committed; its snapshot does not need the spent barrel.
		var blast := event.copy_context()
		blast.source_node = null
		if not player_owned:
			blast.clear_player_ownership()
		player_ball.effect_queue.enqueue_wave({"kind": "wave", "source_id": "barrel",
			"position": origin, "radius": radius, "impulse_ns": ExplosiveBarrel.BLAST_FORCE, "event_context": blast},
			source.native_blast_tick)


func _spawn_vfx_ring(origin: Vector3, max_radius: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.84
	torus.outer_radius = 1.02
	torus.rings = 28
	torus.ring_segments = 14
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.99, 0.82, 0.52, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.98, 0.72, 0.36)
	mat.emission_energy_multiplier = 0.75
	torus.material = mat
	ring.mesh = torus
	ring.position = origin + Vector3(0.0, 0.18, 0.0)
	ring.scale = Vector3(0.2, 1.0, 0.2)
	add_child(ring)
	_vfx_rings.append({"node": ring, "elapsed": 0.0, "max_r": max_radius})


func _update_vfx_rings(delta: float) -> void:
	for i in range(_vfx_rings.size() - 1, -1, -1):
		var item: Dictionary = _vfx_rings[i]
		var node: MeshInstance3D = item["node"]
		if not is_instance_valid(node):
			_vfx_rings.remove_at(i)
			continue
		var elapsed := float(item["elapsed"]) + delta
		item["elapsed"] = elapsed
		var t := clampf(elapsed / 0.28, 0.0, 1.0)
		var r := lerpf(0.3, float(item["max_r"]), t)
		node.scale = Vector3(r, 1.0 - t * 0.65, r)
		if t >= 1.0:
			node.queue_free()
			_vfx_rings.remove_at(i)


func _refresh_hud() -> void:
	if hud_overlay == null:
		return
	if chase_camera != null and player_ball != null and get_viewport() != null and get_viewport().get_visible_rect().size.x > 1.0:
		var ball_world := player_ball.global_position
		if not chase_camera.is_position_behind(ball_world):
			var center_2d := chase_camera.unproject_position(ball_world)
			var edge_world := ball_world + chase_camera.global_transform.basis.x.normalized() * player_ball.current_radius
			var radius_px := clampf(center_2d.distance_to(chase_camera.unproject_position(edge_world)), 24.0, 110.0)
			hud_overlay.set_ball_screen_anchor(center_2d, radius_px)
	var local_pos := track_generator.world_to_track_local(player_ball.global_position)
	var progress := clampf(BalanceConfig.START_Z - local_pos.z, 0.0, track_generator.total_length)
	var racing := game_state == "RACING" and not player_ball.is_respawning
	var report := telemetry.current.duplicate()
	report.merge({"length_m": track_generator.total_length, "speed_mps": player_ball.linear_velocity.length(),
		"energy_j": synergy_bus.loss_cell.energy_j, "capacity_j": synergy_bus.loss_cell.capacity_j,
		"respawning": player_ball.is_respawning,
		"thrust_left": racing and (_thrust_left_active or thrust_controller.current_axis < -0.05),
		"thrust_right": racing and (_thrust_right_active or thrust_controller.current_axis > 0.05)}, true)
	hud_overlay.update_from_state(run_state, synergy_bus.build, report, progress, thrust_controller.current_axis)
