extends TestBase

func run() -> void:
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
	var panel := UpgradeDraftPanel.new()
	scene_tree.root.add_child(panel)
	assert_true(panel.has_signal("continue_requested"), "Short draft has a continue action")
	assert_true(panel.has_method("toggle_details"), "Keyboard can open numerical details")
	if panel.has_signal("continue_requested") and panel.has_method("toggle_details"):
		var previews: Array[Dictionary] = [preview]
		panel.call("show_choices", 5, previews, 225.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6, "remaining_s": 6.0, "falls": 1})
		var text := _text(panel)
		assert_true(text.contains("1.50") and text.contains("1.32"), "Card displays actual before/after stats")
		assert_true(text.contains("8.2") and text.contains("14.6"), "Header shows clear time and finish speed")
		assert_false(text.contains("225"), "Header omits next length")
		assert_false(text.contains("坠落"), "Header omits fall count")
		assert_false(text.contains("选择「"), "Pick button does not repeat the card title")
		assert_true(text.contains(preview.tradeoff), "Tradeoff visible without hovering")
		var key := InputEventKey.new()
		key.keycode = KEY_F1
		key.pressed = true
		panel._unhandled_input(key)
		assert_true(bool(panel.get("details_open")), "F1 expands details")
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
		run.time_remaining = 0.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 500.0, 1.0)
		assert_approx(time_bar.value, 100.0, 0.1, "Expired time fills the time bar")
		assert_approx(track_bar.value, 100.0, 0.1, "Finish fills the track bar")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "respawning": true}, 123.0, -1.0)
		assert_false(left_palm.visible, "Rescue hides the left palm")
		assert_false(right_palm.visible, "Rescue hides the right palm")
		assert_true(_text(hud).contains("377"), "Remaining distance uses real 500 minus 123")
		assert_false(_visible_text(hud).contains("储能"), "No capacitor bar before owning it")
		build.apply_upgrade(catalog.get_upgrade("loss_cell"))
		hud.call("update_from_state", run, build, {"length_m": 500.0, "energy_j": 16.2, "capacity_j": 60.0}, 123.0, 0.0)
		assert_true(_visible_text(hud).contains("16.2"), "Owned capacitor displays live stored energy")
	panel.queue_free()
	hud.queue_free()
	await scene_tree.process_frame

func _text(node: Node) -> String:
	var result := str(node.text) if node is Label or node is Button else ""
	for child in node.get_children():
		result += "\n" + _text(child)
	return result

func _visible_text(node: Node) -> String:
	if node is CanvasItem and not node.is_visible_in_tree():
		return ""
	var result := str(node.text) if node is Label or node is Button else ""
	for child in node.get_children():
		result += "\n" + _visible_text(child)
	return result
