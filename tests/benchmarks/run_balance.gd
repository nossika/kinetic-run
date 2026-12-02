extends SceneTree

var _world: GameWorld3D
var _agent := BalanceAgent.new()
var _output: FileAccess
var _records: Array[Dictionary] = []
var _mode := "whiteball"
var _seed_set := "dev"
var _limit := 0
var _output_path := "res://build/balance/dev-whiteball.jsonl"
var _shape_filter := "all"
var _max_level := 40
var _level_override := 0
var _rugby_damp := -1.0
var _trace := false
var _decision_frames := 6

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"--mode": _mode = parts[1]
			"--seed-set": _seed_set = parts[1]
			"--output": _output_path = parts[1]
			"--limit-seeds": _limit = int(parts[1])
			"--shape": _shape_filter = parts[1]
			"--max-level": _max_level = int(parts[1])
			"--level": _level_override = int(parts[1])
			"--rugby-damp": _rugby_damp = float(parts[1])
			"--trace": _trace = parts[1] == "true"
			"--decision-frames": _decision_frames = clampi(int(parts[1]), 1, 30)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output_path.get_base_dir())
	_output = FileAccess.open(_output_path, FileAccess.WRITE)
	if _output == null:
		printerr("Cannot create benchmark output: " + _output_path)
		quit(1)
		return
	_world = GameWorld3D.new()
	root.add_child(_world)
	await process_frame
	_world.set_physics_process(false)
	_world.player_ball.set_physics_process(false)
	var first := 1001 if _seed_set == "dev" else 2001
	var count := 20 if _seed_set == "dev" else 30
	if _limit > 0:
		count = mini(count, _limit)
	for seed_value in range(first, first + count):
		if _mode == "whiteball":
			for shape in ["sphere", "rugby", "capsule_roller"]:
				if _shape_filter != "all" and shape != _shape_filter:
					continue
				_setup(seed_value, shape)
				for level in range(1, 6):
					await _race(level, seed_value, shape, "whiteball")
		elif _mode == "run":
			var run_shape := "sphere" if _shape_filter == "all" else _shape_filter
			for policy in ["random", "repeat", "mechanism"]:
				_setup(seed_value, run_shape)
				var rng := RandomNumberGenerator.new()
				rng.seed = RunState.derive_draft_seed(seed_value, 0)
				for level in range(1, _max_level + 1):
					var record := await _race(level, seed_value, run_shape, policy)
					if not record.completed:
						break
					var previews: Array[Dictionary] = []
					for def in _world.current_draft_choices:
						previews.append(UpgradeEffects.preview(def, _world.synergy_bus.build, LevelPlan.create(level + 1, seed_value).get_opportunities()))
					var choice := _agent.choose_upgrade(previews, policy, rng)
					if choice >= 0:
						_world.synergy_bus.apply_upgrade(_world.current_draft_choices[choice])
		elif _mode == "interaction":
			var inter_shape := "sphere" if _shape_filter == "all" else _shape_filter
			var inter_level := _level_override if _level_override > 0 else 10
			var cases := BalanceAgent.interaction_cases()
			for policy in cases:
				_setup(seed_value, inter_shape)
				_apply_cards(cases[policy])
				await _race(inter_level, seed_value, inter_shape, policy)
		elif _mode == "frozen":
			var frozen_shape := "sphere" if _shape_filter == "all" else _shape_filter
			_setup(seed_value, frozen_shape)
			_apply_cards(["impact_wave", "impact_drive", "landing_wave", "landing_drive", "elastic_skin", "ring_bloom", "ring_trail", "air_ignition"])
			for level in range(9, _max_level + 1):
				var record := await _race(level, seed_value, frozen_shape, "frozen_mechanism")
				if not record.completed:
					break
		print("BENCH %s/%s seed=%s samples=%s" % [_seed_set, _mode, seed_value, _records.size()])
	_output.close()
	var summary := {"samples": _records.size(), "successes": _records.filter(func(r): return r.completed).size(), "seed_set": _seed_set, "mode": _mode}
	var file := FileAccess.open(_output_path + ".summary.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "\t"))
	print("BENCH SUMMARY " + JSON.stringify(summary))
	_world.queue_free()
	await process_frame
	quit()

func _setup(seed_value: int, shape: String) -> void:
	_world.restart_run(seed_value)
	for starter in StarterBallCatalog.roll_starter_balls(seed_value):
		if starter.shape_type == shape:
			if shape == "rugby" and _rugby_damp >= 0.0:
				starter.linear_damp = _rugby_damp
			_world.selected_starter_ball = starter
			_world.player_ball.apply_starter_ball(starter)
			break

func _apply_cards(ids: Array) -> void:
	for id in ids:
		_world.synergy_bus.apply_upgrade(_world.upgrade_catalog.get_upgrade(id))

func _race(level: int, seed_value: int, shape: String, policy: String) -> Dictionary:
	_world._start_level(level)
	var frame := 0
	var start_us := Time.get_ticks_usec()
	var debris_clips: Dictionary = {}
	while _world.game_state == "RACING" and frame < 1802:
		await physics_frame
		var ball := _world.player_ball
		var generator := _world.track_generator
		var local := generator.world_to_track_local(ball.global_position)
		if frame % _decision_frames == 0:
			var progress := BalanceConfig.START_Z - local.z
			var obstacles: Array = []
			for entity in generator.active_entities:
				if not is_instance_valid(entity):
					continue
				var epos := generator.world_to_track_local(entity.global_position)
				if local.z - epos.z > -8.0 and local.z - epos.z < 35.0 and (entity is PinballBumper or entity is ShieldBrute or (entity is WindZone and entity.wind_preset == "headwind")):
					obstacles.append({"kind": "bumper" if entity is PinballBumper else ("headwind" if entity is WindZone else "heavy"), "position": epos})
			_world.override_tilt_input = _agent.choose_axis({"position": local,
				"velocity": generator.get_track_root().global_basis.inverse() * ball.linear_velocity,
				"visible_obstacles": obstacles, "visible_sections": generator.plan.records_in_range(maxf(0.0, progress), progress + 35.0)})
		for entity in generator.active_entities:
			if is_instance_valid(entity):
				debris_clips[entity.get_instance_id()] = int(entity.get_meta("debris_speed_clips", 0))
		_world.simulate_race_step(1.0 / 60.0)
		if _trace and level == 5 and frame % 60 == 0:
			print("TRACE ", seed_value, " ", frame / 60, " pos=", local, " vel=", generator.get_track_root().global_basis.inverse() * ball.linear_velocity, " contacts=", ball.get_colliding_bodies().map(func(body): return [body.get_class(), generator.world_to_track_local(body.global_position)]))
		frame += 1
	if _world.game_state == "RACING":
		_world._enter_game_over()
	var record := BalanceSample.make_record(_world.telemetry.current, level, _world.synergy_bus.build.history.size(), _mode, policy)
	record.merge({"seed": seed_value, "shape": shape, "agent_version": "visible-v2", "decision_frames": _decision_frames, "wall_ms": (Time.get_ticks_usec() - start_us) / 1000.0,
		"build": _world.synergy_bus.build.levels.duplicate(), "starter_damp": _world.selected_starter_ball.linear_damp,
		"final_position": _world.track_generator.world_to_track_local(_world.player_ball.global_position),
		"final_velocity": _world.track_generator.get_track_root().global_basis.inverse() * _world.player_ball.linear_velocity, "queue_peak": _world.player_ball.effect_queue.queue_peak,
		"wave_radius_clips": _world.player_ball.effect_queue.radius_clips,
		"processed_waves": _world.player_ball.effect_queue.processed_waves,
		"debris_speed_clips": debris_clips.values().reduce(func(a, b): return a + b, 0),
		"loss_invalid_snapshots": _world.synergy_bus.loss_cell.invalid_snapshots}, true)
	_records.append(record)
	_output.store_line(JSON.stringify(record))
	_output.flush()
	return record
