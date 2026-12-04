extends SceneTree

const SUITES: Array[String] = [
	"res://tests/test_balance_contract.gd",
	"res://tests/test_upgrade_ui.gd",
	"res://tests/test_ring_upgrades.gd",
	"res://tests/test_loss_cell.gd",
	"res://tests/test_physics_events.gd",
	"res://tests/test_chain_reactions.gd",
	"res://tests/test_upgrade_state.gd",
	"res://tests/test_streaming_track.gd",
	"res://tests/test_level_plan.gd",
	"res://tests/test_endless_rules.gd",
	"res://tests/test_core_stats.gd",
	"res://tests/test_synergy_and_upgrades.gd",
	"res://tests/test_ball_and_gravity.gd",
	"res://tests/test_entities.gd",
	"res://tests/test_track_generator.gd",
	"res://tests/test_route_geometry.gd",
	"res://tests/test_game_loop.gd",
]


func _initialize() -> void:
	call_deferred("_execute_all")


func _execute_all() -> void:
	var total_assertions := 0
	var total_failures := 0
	var suite_count := 0

	var sanity := TestBase.new()
	sanity.assert_true(true, "Sanity check")
	suite_count += 1
	total_assertions += sanity.passed_assertions

	var selected: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--suite="):
			printerr("Unknown test argument: " + arg)
			quit(2)
			return
		var path := "res://tests/" + arg.trim_prefix("--suite=") + ".gd"
		if not SUITES.has(path):
			printerr("Unknown suite: " + path)
			quit(2)
			return
		selected.append(path)
	if selected.is_empty():
		selected.assign(SUITES)
	for suite_path in selected:
		var script_res: GDScript = load(suite_path)
		if script_res == null or not script_res.can_instantiate():
			printerr("FAIL: Could not load suite: %s" % suite_path)
			total_failures += 1
			continue
		var suite: TestBase = script_res.new()
		suite.scene_tree = self
		suite_count += 1
		if suite.has_method("run"):
			await suite.run()
		total_assertions += suite.passed_assertions
		if suite.failures.size() > 0:
			printerr("SUITE FAILED: %s" % suite_path)
			for msg in suite.failures:
				printerr("  - %s" % msg)
			total_failures += suite.failures.size()
		else:
			print("SUITE PASS: %s (%d assertions)" % [suite_path, suite.passed_assertions])

	if total_failures > 0:
		printerr("TEST SUMMARY: FAILED (%d failures across %d suites)" % [total_failures, suite_count])
		quit(1)
	else:
		print("TEST SUMMARY: PASS (%d suites, %d assertions, 0 failures)" % [suite_count, total_assertions])
		quit(0)
