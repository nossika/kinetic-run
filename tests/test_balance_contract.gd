extends TestBase

func run() -> void:
	_test_beginner_corridor()
	_test_bundled_glyphs()
	await _test_diagnostics()
	await _test_starter_pose_reset()
	var script = load("res://tests/benchmarks/balance_sample.gd")
	assert_true(script != null, "Benchmark sample contract retains failures and legal counts")
	if script == null:
		return
	var sample = script.make_record({"completed": false, "elapsed_s": 30.0, "progress_m": 81.0, "length_m": 200.0}, 5, 4, "run", "random")
	assert_false(sample.completed, "Failed sample remains a failure")
	assert_approx(sample.elapsed_s, 30.0, 0.001, "Failure is never rewritten as zero-second completion")
	assert_eq(sample.card_count, 4, "Stage five uses four legal choices")
	assert_true(sample.legal_card_count, "Normal growth obeys stage n minus one")
	var invalid = script.make_record({}, 5, 7, "run", "random")
	assert_false(invalid.legal_card_count, "Unequal extra card budget is flagged")
	var frozen = script.make_record({}, 20, 8, "frozen", "mechanism")
	assert_eq(frozen.mode, "frozen", "Frozen build cannot be mixed into normal growth")
	var agent_script = load("res://tests/benchmarks/balance_agent.gd")
	assert_true(agent_script != null, "Visible-observation agent exists")
	if agent_script != null:
		var cases: Dictionary = agent_script.interaction_cases()
		for id in ["mass_A", "drive_B", "mass_drive_AB", "bounce_A", "landing_B", "bounce_landing_AB", "wave_A", "wave_drive_AB"]:
			assert_eq(cases[id].size(), 4, "Interaction comparisons share four-card budget")
		assert_eq(cases.rings_ABC.size(), cases.rings_control.size(), "Ring combo has equal-card control")
		var agent = agent_script.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var catalog := UpgradeCatalog.new()
		var build := BuildState.new()
		var previews: Array[Dictionary] = []
		for def in catalog.get_all_upgrades().slice(0, 3):
			previews.append(UpgradeEffects.preview(def, build, {}))
		var signature := var_to_str(LevelPlan.create(5, 77).records_in_range(0, 200))
		for i in range(30):
			agent.choose_upgrade(previews, "random", rng)
		assert_eq(signature, var_to_str(LevelPlan.create(5, 77).records_in_range(0, 200)), "Reward RNG cannot alter track plan")

func _test_diagnostics() -> void:
	var queue := PhysicsEffectQueue.new()
	assert_true(queue.has_method("reset_diagnostics"), "Queue measurements reset each level")
	if queue.has_method("reset_diagnostics"):
		queue.queue_peak = 70
		queue.radius_clips = 1
		queue.call("reset_diagnostics")
		assert_eq(queue.queue_peak, 0, "Queue peak cannot leak across benchmark levels")
		assert_eq(queue.radius_clips, 0, "Radius clips are per-level")
	var ball := PlayerBall3D.new()
	scene_tree.root.add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	ball.position = Vector3(0, 3, 0)
	ball.linear_velocity = Vector3(0, 0, -90)
	var receipts: Array = []
	ball.effect_receipt.connect(func(receipt): receipts.append(receipt))
	ball.step_ball(0.0, 0.0)
	assert_approx(ball.linear_velocity.length(), 85.0, 0.001, "Safety cap still applies to physical speed")
	assert_true(receipts.any(func(r): return r.source_id == "speed_guard" and r.clipped_delta_v == 5.0), "Physical speed cap has an observable receipt")
	ball.queue_free()
	await scene_tree.process_frame

func _test_starter_pose_reset() -> void:
	var ball := PlayerBall3D.new()
	scene_tree.root.add_child(ball)
	ball.setup(PhysicsSynergyBus.new())
	ball.rotation = Vector3(0.4, 0.8, 1.2)
	ball.reset_for_track(Vector3(0, 3, 0))
	assert_true(ball.global_basis.is_equal_approx(ball.get_track_basis()), "Every stage resets starter orientation instead of inheriting last stage tumble")
	ball.queue_free()
	await scene_tree.process_frame

func _test_beginner_corridor() -> void:
	var found_chain_pair := false
	for record in LevelPlan.create(5, 1001).records_in_range(0, 155):
		var chainables: Array[Vector2] = []
		for slot in record.slots:
			if slot.kind == "bumper":
				assert_true(absf(slot.position.x) >= 4.0, "Optional bumper leaves a generous central route")
			if slot.kind in ["light", "medium", "barrel"] and slot.variant != "pin":
				chainables.append(Vector2(slot.position.x, slot.position.z))
		for i in range(chainables.size()):
			for j in range(i + 1, chainables.size()):
				var d := chainables[i].distance_to(chainables[j])
				if d >= 1.90 and d <= 2.45:
					found_chain_pair = true
	assert_true(found_chain_pair, "Track population includes crate/barrel pairs within 2.5m wave chain radius")

func _test_bundled_glyphs() -> void:
	var font := load(UiTheme.BUNDLED_FONT_PATH) as FontFile
	var supported := font.get_supported_chars()
	for character in _source_glyphs("res://src"):
		if character.unicode_at(0) < 0x4e00 or character.unicode_at(0) > 0x9fff:
			continue
		assert_true(supported.contains(character), "Bundled font contains glyph: " + character)

func _source_glyphs(path: String) -> String:
	var text := ""
	for file in DirAccess.get_files_at(path):
		if file.ends_with(".gd"):
			text += FileAccess.get_file_as_string(path.path_join(file))
	for directory in DirAccess.get_directories_at(path):
		text += _source_glyphs(path.path_join(directory))
	var unique := ""
	for character in text:
		if not unique.contains(character):
			unique += character
	return unique
