extends TestBase

func run() -> void:
	var ui_assets_script: GDScript = load("res://src/ui/ui_assets.gd")
	assert_true(ui_assets_script != null, "UiAssets loader script exists")
	if ui_assets_script != null:
		assert_true(ui_assets_script.get_icon("timer") == null, "UiAssets.get_icon returns null in headless mode")
		for key in ["palm_push_right", "timer", "speed", "flag_finish", "track_start", "ball_marker", "next_track", "energy_cell", "stat_mass", "stat_boost", "stat_wave", "stat_ring"]:
			assert_true(ui_assets_script.PATHS.has(key), "UiAssets registers key: " + key)
			var p: String = str(ui_assets_script.PATHS.get(key, ""))
			assert_true(FileAccess.file_exists(p), "Generated UI PNG exists on disk: " + p)
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			assert_true(img != null and img.detect_alpha() != Image.ALPHA_NONE, "Generated UI PNG has transparent alpha: " + p)
	assert_true(FileAccess.file_exists("res://assets/textures/barrel_tailwind_green.png"), "Generated green tailwind barrel texture exists")
	var build := BuildState.new()
	var catalog := UpgradeCatalog.new()
	var preview := UpgradeEffects.preview(catalog.get_upgrade("light_shell"), build, {"smash": true})
	assert_true(preview.has("comparison_lines"), "Preview exposes comparable conditional examples")
	assert_true(preview.has("relative_text") and str(preview.relative_text).contains("%"), "Preview exposes relative change")
	assert_true(preview.has("short_cost") and not str(preview.short_cost).is_empty() and str(preview.short_cost).length() <= 18, "Preview exposes short cost")
	assert_true(str(preview.primary_lines).contains("%"), "Primary line includes relative change")
	if preview.has("comparison_lines"):
		var text := str(preview.comparison_lines)
		assert_true(text.contains("4.00") and text.contains("4.55"), "Fixed 6Ns shows 4.00 to 4.55m/s when mass drops 1.5 to 1.32")
	var rank_build := BuildState.new()
	var bloom_p0 := UpgradeEffects.preview(catalog.get_upgrade("ring_bloom"), rank_build, {"ring": true})
	assert_false(str(bloom_p0.comparison_lines).contains("%%"), "Rank-0 ring_bloom preview formats percentage cleanly")
	assert_true(str(bloom_p0.comparison_lines).contains("0") and str(bloom_p0.comparison_lines).contains("1"), "Rank-0 ring_bloom preview shows 0 -> 1")
	assert_eq(str(bloom_p0.relative_text), "新增", "Rank-0 ring_bloom shows 新增 relative change")
	rank_build.apply_upgrade(catalog.get_upgrade("ring_bloom"))
	var bloom_p1 := UpgradeEffects.preview(catalog.get_upgrade("ring_bloom"), rank_build, {"ring": true})
	assert_true(str(bloom_p1.comparison_lines).contains("1") and str(bloom_p1.comparison_lines).contains("2"), "Rank-1 ring_bloom preview shows 1 -> 2")
	assert_eq(str(bloom_p1.relative_text), "+100%", "Rank-1 ring_bloom shows +100% relative change")
	rank_build.apply_upgrade(catalog.get_upgrade("ring_bloom"))
	var bloom_p2 := UpgradeEffects.preview(catalog.get_upgrade("ring_bloom"), rank_build, {"ring": true})
	assert_true(str(bloom_p2.comparison_lines).contains("2") and str(bloom_p2.comparison_lines).contains("3"), "Rank-2 ring_bloom preview shows 2 -> 3")
	assert_eq(str(bloom_p2.relative_text), "+50%", "Rank-2 ring_bloom shows +50% relative change")
	rank_build.apply_upgrade(catalog.get_upgrade("air_ignition"))
	var ign_p1 := UpgradeEffects.preview(catalog.get_upgrade("air_ignition"), rank_build, {"air": true})
	assert_true(str(ign_p1.comparison_lines).contains("4.00") and str(ign_p1.comparison_lines).contains("8.00"), "Rank-1 air_ignition preview shows 4.00 -> 8.00 m/s")
	assert_eq(str(ign_p1.relative_text), "+100%", "Rank-1 air_ignition shows +100% relative change")
	rank_build.apply_upgrade(catalog.get_upgrade("air_ignition"))
	var ign_p2 := UpgradeEffects.preview(catalog.get_upgrade("air_ignition"), rank_build, {"air": true})
	assert_true(str(ign_p2.comparison_lines).contains("8.00") and str(ign_p2.comparison_lines).contains("12.00"), "Rank-2 air_ignition preview shows 8.00 -> 12.00 m/s")
	assert_eq(str(ign_p2.relative_text), "+50%", "Rank-2 air_ignition shows +50% relative change")
	rank_build.apply_upgrade(catalog.get_upgrade("ring_trail"))
	var trail_p1 := UpgradeEffects.preview(catalog.get_upgrade("ring_trail"), rank_build, {"ring": true})
	assert_true(str(trail_p1.comparison_lines).contains("2.00") and str(trail_p1.comparison_lines).contains("4.00"), "Rank-1 ring_trail preview shows 2.00 -> 4.00 m/s")
	assert_eq(str(trail_p1.relative_text), "+100%", "Rank-1 ring_trail shows +100% relative change")
	rank_build.apply_upgrade(catalog.get_upgrade("ring_trail"))
	var trail_p2 := UpgradeEffects.preview(catalog.get_upgrade("ring_trail"), rank_build, {"ring": true})
	assert_true(str(trail_p2.comparison_lines).contains("4.00") and str(trail_p2.comparison_lines).contains("6.00"), "Rank-2 ring_trail preview shows 4.00 -> 6.00 m/s")
	assert_eq(str(trail_p2.relative_text), "+50%", "Rank-2 ring_trail shows +50% relative change")
	var sail_build := BuildState.new()
	sail_build.apply_upgrade(catalog.get_upgrade("external_sail"))
	sail_build.apply_upgrade(catalog.get_upgrade("ring_trail"))
	var sail_trail_p1 := UpgradeEffects.preview(catalog.get_upgrade("ring_trail"), sail_build, {"ring": true})
	assert_true(str(sail_trail_p1.comparison_lines).contains("2.40") and str(sail_trail_p1.comparison_lines).contains("4.80"), "Synergy external_sail + ring_trail preview scales 2.40 -> 4.80 m/s")
	rank_build.apply_upgrade(catalog.get_upgrade("loss_cell"))
	var cell_p1 := UpgradeEffects.preview(catalog.get_upgrade("loss_cell"), rank_build, {"land": true, "smash": true})
	assert_eq(str(cell_p1.relative_text), "+100%", "Rank-1 loss_cell shows +100% relative change")
	assert_true(str(cell_p1.comparison_lines).contains("60.0") and str(cell_p1.comparison_lines).contains("120.0"), "Rank-1 loss_cell preview shows 60.0 -> 120.0 J")
	var panel := UpgradeDraftPanel.new()
	scene_tree.root.add_child(panel)
	assert_true(panel.has_signal("continue_requested"), "Short draft has a continue action")
	assert_true(panel.has_method("toggle_details"), "Keyboard can open numerical details")
	if panel.has_signal("continue_requested") and panel.has_method("toggle_details"):
		var previews: Array[Dictionary] = [preview, ign_p1, bloom_p0]
		panel.call("show_choices", 5, previews, 225.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6, "remaining_s": 6.0, "falls": 1})
		var visible_text := _visible_text(panel)
		assert_true(visible_text.contains("1.50") and visible_text.contains("1.32"), "Visible default card displays actual before/after stats")
		assert_true(visible_text.contains("4.00") and visible_text.contains("8.00"), "Visible default card displays repeatable before/after values")
		assert_true(visible_text.contains("+100%"), "Visible default card renders repeatable relative_text")
		assert_true(visible_text.contains("变化：新增"), "Visible default card renders relative_text on Rank-0 non-stat card")
		assert_true(visible_text.contains("8.2") and visible_text.contains("14.6"), "Visible header shows clear time and finish speed")
		assert_false(visible_text.contains("225"), "Visible header omits next length")
		assert_false(visible_text.contains("坠落"), "Visible header omits fall count")
		assert_false(visible_text.contains("选择「"), "Pick button does not repeat the card title")
		assert_true(visible_text.contains(preview.short_cost), "Visible default card shows short cost")
		assert_false(visible_text.contains("额外自推合计最多45m/s/步"), "Default card hides F1 protection details")
		assert_false(visible_text.contains("当前路线有对应机会"), "Default card hides F1 opportunity line")
		var key := InputEventKey.new()
		key.keycode = KEY_F1
		key.pressed = true
		panel._unhandled_input(key)
		assert_true(bool(panel.get("details_open")), "F1 expands details")
		assert_true(_visible_text(panel).contains("额外自推合计最多45m/s/步"), "F1 reveals protection details")
		var empty: Array[Dictionary] = []
		panel.show_choices(5, empty, 225.0, {})
		var continued := [false]
		panel.connect("continue_requested", func(): continued[0] = true)
		key.keycode = KEY_ENTER
		panel._unhandled_input(key)
		assert_true(continued[0], "Empty pool Enter continues without getting stuck")
	var hud := HudOverlay.new()
	scene_tree.root.add_child(hud)
	assert_true(hud.has_method("update_from_state"), "HUD reads actual report length")
	if hud.has_method("update_from_state"):
		var run := RunState.new()
		hud.call("update_from_state", run, build, {"length_m": 500.0, "speed_mps": 10.0}, 123.0, 0.0)
		var time_bar: ProgressBar = hud.find_child("TimeBar", true, false)
		var track_bar: ProgressBar = hud.find_child("TrackBar", true, false)
		var left_palm: Control = hud.find_child("LeftPalm", true, false)
		var right_palm: Control = hud.find_child("RightPalm", true, false)
		assert_lt(left_palm.anchor_right, 0.5, "Left palm anchors to the left side")
		assert_gt(right_palm.anchor_left, 0.5, "Right palm anchors to the right side")
		await scene_tree.process_frame
		assert_lt(left_palm.get_global_rect().end.x, hud.size.x * 0.5, "Left palm rect stays on the left half")
		assert_gt(right_palm.get_global_rect().position.x, hud.size.x * 0.5, "Right palm rect stays on the right half")
		run.time_remaining = 30.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 0.0, 0.0)
		assert_approx(time_bar.value, 0.0, 0.1, "Full time leaves the time bar empty")
		assert_approx(track_bar.value, 0.0, 0.1, "Start leaves the track bar empty")
		run.time_remaining = 15.0
		hud.call("update_from_state", run, build, {"length_m": 500.0, "speed_mps": 10.0}, 123.0, -1.0)
		assert_approx(time_bar.value, 50.0, 0.1, "Top bar shows elapsed time")
		assert_approx(track_bar.value, 24.6, 0.1, "Right bar shows track progress")
		assert_true(_visible_text(hud).contains("剩余 377 m"), "Small text shows remaining distance")
		assert_true(left_palm.visible, "Left thrust shows the left palm")
		assert_false(right_palm.visible, "Right palm stays hidden")
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 250.0, 1.0)
		assert_approx(track_bar.value, 50.0, 0.1, "Halfway track fills halfway from the start")
		assert_true(right_palm.visible, "Right thrust shows the right palm")
		assert_false(left_palm.visible, "Left palm stays hidden during right-only thrust")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "thrust_left": true, "thrust_right": true}, 250.0, 0.0)
		assert_true(left_palm.visible and right_palm.visible, "Simultaneous left and right thrust displays both palms")
		run.time_remaining = 0.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 500.0, 1.0)
		assert_approx(time_bar.value, 100.0, 0.1, "Expired time fills the time bar")
		assert_approx(track_bar.value, 100.0, 0.1, "Finish fills the track bar")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "respawning": true, "thrust_left": true, "thrust_right": true}, 123.0, -1.0)
		assert_false(left_palm.visible, "Rescue hides the left palm")
		assert_false(right_palm.visible, "Rescue hides the right palm")
		assert_true(_visible_text(hud).contains("377"), "Remaining distance uses real 500 minus 123")
		assert_false(_visible_text(hud).contains("储能"), "No capacitor bar before owning it")
		build.apply_upgrade(catalog.get_upgrade("loss_cell"))
		hud.call("update_from_state", run, build, {"length_m": 500.0, "energy_j": 16.2, "capacity_j": 60.0}, 123.0, 0.0)
		assert_true(_visible_text(hud).contains("16.2"), "Owned capacitor displays live stored energy")
	panel.queue_free()
	hud.queue_free()
	var world := GameWorld3D.new()
	scene_tree.root.add_child(world)
	await scene_tree.process_frame
	world.set_physics_process(false)
	world.restart_run(1001)
	var ev_left_down := InputEventKey.new()
	ev_left_down.keycode = KEY_LEFT
	ev_left_down.pressed = true
	var ev_right_down := InputEventKey.new()
	ev_right_down.keycode = KEY_RIGHT
	ev_right_down.pressed = true
	Input.parse_input_event(ev_left_down)
	Input.parse_input_event(ev_right_down)
	Input.flush_buffered_events()
	await scene_tree.process_frame
	world.simulate_race_step(1.0 / 60.0)
	var w_left: Control = world.hud_overlay.find_child("LeftPalm", true, false)
	var w_right: Control = world.hud_overlay.find_child("RightPalm", true, false)
	assert_approx(world.thrust_controller.current_axis, 0.0, 0.001, "Simultaneous left+right input cancels net lateral thrust axis")
	assert_true(w_left.visible and w_right.visible, "Simultaneous left+right input in GameWorld3D shows both HUD palms")
	var ev_left_up := InputEventKey.new()
	ev_left_up.keycode = KEY_LEFT
	ev_left_up.pressed = false
	var ev_right_up := InputEventKey.new()
	ev_right_up.keycode = KEY_RIGHT
	ev_right_up.pressed = false
	Input.parse_input_event(ev_left_up)
	Input.parse_input_event(ev_right_up)
	Input.flush_buffered_events()
	await scene_tree.process_frame
	world.simulate_race_step(1.0 / 60.0)
	assert_false(w_left.visible or w_right.visible, "Releasing left+right hides both HUD palms")
	world.queue_free()
	await scene_tree.process_frame

func _visible_text(node: Node) -> String:
	if node is CanvasItem and not node.is_visible_in_tree():
		return ""
	var result := str(node.text) if node is Label or node is Button else ""
	for child in node.get_children():
		result += "\n" + _visible_text(child)
	return result
