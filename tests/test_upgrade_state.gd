extends TestBase

func run() -> void:
	var build_script = load("res://src/core/build_state.gd")
	assert_true(build_script != null, "Persistent atomic build state exists")
	if build_script == null:
		return
	var catalog := UpgradeCatalog.new()
	var expected := ["ballast", "light_shell", "elastic_skin", "wide_shell", "heavy_fall", "low_drag", "landing_drive", "landing_wave", "rebound_drive", "impact_drive", "impact_wave", "loss_cell", "external_sail", "wave_lens", "air_steering", "ring_bloom", "air_ignition", "ring_trail"]
	assert_eq(catalog.get_all_upgrades().size(), 18)
	for id in expected:
		assert_true(catalog.get_upgrade(id) != null, "Defined atomic trait " + id)
	var build = build_script.new()
	var starter := StarterBallDefinition.new()
	starter.mass = 7.9
	build.set_starter(starter)
	var receipt: Dictionary = build.apply_upgrade(catalog.get_upgrade("ballast"))
	assert_approx(receipt.actual_stat_deltas.mass, 0.1, 0.001, "Stores clipped increment")
	build.apply_upgrade(catalog.get_upgrade("light_shell"))
	build.rebuild_stats()
	assert_approx(build.stats.get_stat("mass"), 7.82, 0.001, "No hidden overflow debt")
	var effects = load("res://src/upgrades/upgrade_effects.gd")
	assert_false(effects.preview(catalog.get_upgrade("wave_lens"), build, {}).eligible, "Lens requires wave capability")
	build.apply_upgrade(catalog.get_upgrade("landing_wave"))
	assert_true(effects.preview(catalog.get_upgrade("wave_lens"), build, {}).eligible)
	var opportunities := {"land": true, "smash": true, "rebound": true, "air": true, "ring": true, "wind": true, "boost": true}
	for id in ["air_ignition", "ring_trail"]:
		build.apply_upgrade(catalog.get_upgrade(id))
		assert_true(effects.preview(catalog.get_upgrade(id), build, opportunities).eligible, "Speed ring traits stay repeatable")
	for _i in range(3):
		build.apply_upgrade(catalog.get_upgrade("ring_bloom"))
	assert_false(effects.preview(catalog.get_upgrade("ring_bloom"), build, opportunities).eligible, "Bloom stops at three extra rolls")
	var rng := RandomNumberGenerator.new()
	rng.seed = 999
	for pick in range(100):
		var before: Dictionary = build.levels.duplicate(true)
		var history_before: Array = build.history.duplicate(true)
		var rng_before := rng.state
		for def in catalog.get_all_upgrades():
			effects.preview(def, build, opportunities)
		assert_eq(build.levels, before, "Preview never changes ranks")
		assert_eq(build.history, history_before, "Preview never changes history")
		assert_eq(rng.state, rng_before, "Preview consumes no RNG")
		var choices: Array = catalog.call("roll_draft_choices", rng, 3, build, opportunities)
		assert_eq(choices.size(), 3, "Healthy draft after many choices")
		var ids := {}
		for choice in choices:
			assert_false(ids.has(choice.id), "Unique choices")
			ids[choice.id] = true
		build.apply_upgrade(choices[pick % 3])
	var ctx := PhysicsEventContext.create(10, 0, 0, 1.5, 8)
	ctx.set("event_name", "smash")
	var stats := StatSheet.new()
	var result: Array = effects.evaluate_event(catalog.get_upgrade("impact_drive"), 1, ctx, stats)
	assert_approx(result[0].impulse_ns / 1.5, 4.0)
	ctx.mass = 3.0
	result = effects.evaluate_event(catalog.get_upgrade("impact_drive"), 1, ctx, stats)
	assert_approx(result[0].impulse_ns / 3.0, 2.0)
	ctx.set("event_name", "land")
	result = effects.evaluate_event(catalog.get_upgrade("landing_drive"), 1, ctx, stats)
	assert_approx(result[0].impulse_ns / ctx.mass, 2.8)
	ctx.set("event_name", "rebound")
	ctx.set("normal_speed", 4.0)
	result = effects.evaluate_event(catalog.get_upgrade("rebound_drive"), 1, ctx, stats)
	assert_approx(result[0].impulse_ns / ctx.mass, 1.8)
