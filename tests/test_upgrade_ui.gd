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
