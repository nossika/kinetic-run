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
			var expected_size := Vector2i(256, 256) if key == "palm_push_right" else Vector2i(128, 128)
			if img != null:
				assert_eq(img.get_size(), expected_size, "Generated UI PNG matches expected pixel size: " + key)
	var barrel_tex_path := "res://assets/textures/barrel_tailwind_green.png"
	assert_true(FileAccess.file_exists(barrel_tex_path), "Generated green tailwind barrel texture exists")
	var barrel_img := Image.load_from_file(ProjectSettings.globalize_path(barrel_tex_path))
	assert_true(barrel_img != null, "Generated green tailwind barrel texture loads cleanly")
	if barrel_img != null:
		assert_eq(barrel_img.get_size(), Vector2i(512, 512), "Generated green tailwind barrel texture is 512x512")
	var build := BuildState.new()
	var catalog := UpgradeCatalog.new()
	var preview := UpgradeEffects.preview(catalog.get_upgrade("light_shell"), build, {"smash": true})
	assert_true(preview.has("comparison_lines"), "Preview exposes comparable conditional examples")
	assert_true(preview.has("relative_text") and str(preview.relative_text).contains("%"), "Preview exposes relative change")
	assert_true(preview.has("short_cost") and not str(preview.short_cost).is_empty() and str(preview.short_cost).length() <= 18, "Preview exposes short cost")
	assert_eq(str(preview.get("icon_key", "")), "stat_mass", "light_shell uses stat_mass icon")
	assert_eq(str(preview.get("metric_label", "")), "质量", "light_shell exposes concise metric label")
	assert_eq(str(preview.get("value_change_text", "")), "1.50 → 1.32 kg", "light_shell exposes clean value change")
	assert_true(str(preview.primary_lines).contains("%"), "Primary line includes relative change")
	if preview.has("comparison_lines"):
		var text := str(preview.comparison_lines)
		assert_true(text.contains("4.00") and text.contains("4.55"), "Fixed 6Ns shows 4.00 to 4.55m/s when mass drops 1.5 to 1.32")
	var rank_build := BuildState.new()
	var bloom_p0 := UpgradeEffects.preview(catalog.get_upgrade("ring_bloom"), rank_build, {"ring": true})
	assert_false(str(bloom_p0.comparison_lines).contains("%%"), "Rank-0 ring_bloom preview formats percentage cleanly")
	assert_true(str(bloom_p0.comparison_lines).contains("0") and str(bloom_p0.comparison_lines).contains("1"), "Rank-0 ring_bloom preview shows 0 -> 1")
	assert_eq(str(bloom_p0.relative_text), "新增", "Rank-0 ring_bloom shows 新增 relative change")
	assert_eq(str(bloom_p0.get("badge_text", "")), "NEW", "Rank-0 ring_bloom uses NEW badge")
	assert_eq(str(bloom_p0.get("icon_key", "")), "stat_ring", "ring_bloom uses stat_ring icon")
	assert_eq(str(bloom_p0.get("metric_label", "")), "额外星环", "ring_bloom exposes concise metric label")
	assert_eq(str(bloom_p0.get("value_change_text", "")), "0 → 1", "Rank-0 ring_bloom exposes 0 -> 1 value change")
	var wave_p0 := UpgradeEffects.preview(catalog.get_upgrade("landing_wave"), rank_build, {"land": true})
	assert_eq(str(wave_p0.get("icon_key", "")), "stat_wave", "landing_wave uses stat_wave icon")
	assert_eq(str(wave_p0.get("metric_label", "")), "落地冲量", "landing_wave exposes concise metric label")
	assert_eq(str(wave_p0.get("badge_text", "")), "NEW", "Rank-0 landing_wave uses NEW badge")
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
	assert_eq(str(ign_p1.get("icon_key", "")), "stat_boost", "air_ignition uses stat_boost icon")
	assert_eq(str(ign_p1.get("metric_label", "")), "腾空提速", "air_ignition exposes concise metric label")
	assert_eq(str(ign_p1.get("value_change_text", "")), "4.00 → 8.00 m/s", "Rank-1 air_ignition exposes 4.00 -> 8.00 m/s value change")
	assert_eq(str(ign_p1.get("badge_text", "")), "+100%", "Rank-1 air_ignition uses +100% badge")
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
		assert_true(visible_text.contains("+100%"), "Visible default card renders repeatable relative badge")
		assert_true(visible_text.contains("NEW"), "Visible default card renders NEW badge on Rank-0 unlock")
		assert_true(visible_text.contains("8.20 s") and visible_text.contains("14.6 m/s"), "Visible header shows clear time and finish speed")
		assert_true(visible_text.contains("225 m"), "Visible header briefly shows next level length")
		assert_false(visible_text.contains("坠落"), "Visible header omits fall count")
		assert_false(visible_text.contains("通关耗时"), "Visible header uses icons instead of verbose text prefix")
		assert_false(visible_text.contains("示例 ·"), "Default card omits verbose example prefix")
		assert_false(visible_text.contains("变化："), "Default card omits verbose relative prefix")
		assert_false(visible_text.contains(preview.short_cost), "Default card omits tradeoff prose")
		assert_false(visible_text.contains("额外自推合计最多45m/s/步"), "Default card hides F1 protection details")
		assert_false(visible_text.contains("当前路线有对应机会"), "Default card hides F1 opportunity line")
		panel.call("show_choices", 5, previews, 0.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6})
		assert_false(_visible_text(panel).contains("→ 0 m"), "Visible header hides next-track pill when next_length_m <= 0")
		panel.call("show_choices", 5, previews, 225.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6, "remaining_s": 6.0, "falls": 1})
		var key := InputEventKey.new()
		key.keycode = KEY_F1
		key.pressed = true
		panel._unhandled_input(key)
		assert_true(bool(panel.get("details_open")), "F1 expands details")
		assert_true(_visible_text(panel).contains("额外自推合计最多45m/s/步"), "F1 reveals protection details")
		panel._unhandled_input(key)
		assert_false(bool(panel.get("details_open")), "Second F1 collapses details")
		assert_false(_has_blocking_child_control(panel._card_panels[1]), "Default card children do not swallow mouse clicks before card gui_input")
		panel._card_panels[2].mouse_entered.emit()
		assert_eq(int(panel.get("_selected_idx")), 2, "Hovering card updates selected index")
		var chosen_idx := [-1]
		panel.upgrade_chosen.connect(func(idx: int): chosen_idx[0] = idx)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		panel._card_panels[1].gui_input.emit(click)
		assert_eq(chosen_idx[0], 1, "Left-clicking card directly emits upgrade_chosen with clicked index")
		assert_false(panel.visible, "Choosing a card via click closes draft panel")
		var locked_lens := UpgradeEffects.preview(catalog.get_upgrade("wave_lens"), BuildState.new(), {})
		var mixed_previews: Array[Dictionary] = [locked_lens, preview]
		panel.show_choices(5, mixed_previews, 225.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6})
		await scene_tree.process_frame
		assert_approx(panel._card_panels[0].modulate.a, 0.58, 0.01, "Ineligible card visually dims modulate alpha")
		assert_approx(panel._card_panels[1].modulate.a, 1.0, 0.01, "Eligible card retains full modulate alpha")
		assert_true(_visible_text(panel._card_panels[0]).contains(str(locked_lens.get("reason", ""))), "Ineligible card badge displays lock reason")
		chosen_idx[0] = -1
		panel._card_panels[0].gui_input.emit(click)
		assert_eq(chosen_idx[0], -1, "Left-clicking ineligible card does not emit upgrade_chosen")
		assert_true(panel.visible, "Left-clicking ineligible card keeps draft panel open")
		var orig_root_size := scene_tree.root.size
		scene_tree.root.size = Vector2i(1280, 720)
		await scene_tree.process_frame
		await scene_tree.process_frame
		var hover_ev := InputEventMouseMotion.new()
		hover_ev.position = panel._card_panels[1].get_global_rect().get_center()
		hover_ev.global_position = hover_ev.position
		scene_tree.root.push_input(hover_ev)
		assert_eq(scene_tree.root.gui_get_hovered_control(), panel._card_panels[1], "Hovered control at card center is the card PanelContainer itself")
		assert_eq(int(panel.get("_selected_idx")), 1, "Moving mouse onto card highlights that card")
		var center_click := InputEventMouseButton.new()
		center_click.button_index = MOUSE_BUTTON_LEFT
		center_click.pressed = true
		center_click.position = hover_ev.position
		center_click.global_position = hover_ev.position
		scene_tree.root.push_input(center_click)
		var center_release := InputEventMouseButton.new()
		center_release.button_index = MOUSE_BUTTON_LEFT
		center_release.pressed = false
		center_release.position = hover_ev.position
		center_release.global_position = hover_ev.position
		scene_tree.root.push_input(center_release)
		assert_eq(chosen_idx[0], 1, "Viewport click at card center passes through child labels/pills to card gui_input")
		scene_tree.root.size = orig_root_size
		await scene_tree.process_frame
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
	assert_true(hud.has_method("set_ball_screen_anchor"), "HUD exposes set_ball_screen_anchor")
	if hud.has_method("update_from_state"):
		var run := RunState.new()
		var time_bar: ProgressBar = hud.find_child("TimeBar", true, false)
		var track_bar: ProgressBar = hud.find_child("TrackBar", true, false)
		var track_marker: Control = hud.find_child("TrackBallMarker", true, false)
		var left_palm: Control = hud.find_child("LeftPalm", true, false)
		var right_palm: Control = hud.find_child("RightPalm", true, false)
		assert_true(track_marker != null, "Right track bar includes ball position marker")
		if hud.has_method("set_ball_screen_anchor"):
			hud.call("set_ball_screen_anchor", Vector2(640.0, 440.0), 42.0)
		run.time_remaining = 30.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 0.0, 0.0)
		assert_approx(time_bar.value, 0.0, 0.1, "Full time leaves the time bar empty")
		assert_approx(track_bar.value, 0.0, 0.1, "Start leaves the track bar empty")
		var marker_start_y := track_marker.position.y if track_marker != null else 0.0
		run.time_remaining = 15.0
		# Negative thrust_axis (pushing ball LEFT) -> force comes from RIGHT side -> RightPalm visible!
		hud.call("update_from_state", run, build, {"length_m": 500.0, "speed_mps": 10.0}, 123.0, -1.0)
		assert_approx(time_bar.value, 50.0, 0.1, "Top bar shows elapsed time")
		assert_approx(track_bar.value, 24.6, 0.1, "Right bar shows track progress")
		assert_true(_visible_text(hud).contains("377 m"), "Right bar compactly shows remaining meters")
		assert_false(_visible_text(hud).contains("种子"), "In-race HUD omits seed text clutter")
		assert_false(_visible_text(hud).contains("松手停止"), "In-race HUD omits verbose control instructions")
		assert_true(right_palm.visible, "Pushing ball left shows right-side palm pushing leftward")
		assert_false(left_palm.visible, "Left palm stays hidden during left-only push")
		assert_gt(right_palm.position.x, 640.0, "RightPalm sits to the right of ball center")
		# Positive thrust_axis (pushing ball RIGHT) -> force comes from LEFT side -> LeftPalm visible!
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 250.0, 1.0)
		assert_approx(track_bar.value, 50.0, 0.1, "Halfway track fills halfway from the start")
		assert_true(left_palm.visible, "Pushing ball right shows left-side palm pushing rightward")
		assert_false(right_palm.visible, "Right palm stays hidden during right-only push")
		assert_lt(left_palm.position.x + left_palm.size.x, 640.0, "LeftPalm sits to the left of ball center")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "thrust_left": true, "thrust_right": true}, 250.0, 0.0)
		assert_true(left_palm.visible and right_palm.visible, "Simultaneous left and right thrust displays both palms")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "thrust_left": false, "thrust_right": false}, 250.0, 1.0)
		assert_false(left_palm.visible or right_palm.visible, "Explicit false thrust_left/thrust_right report flags override non-zero thrust_axis")
		run.time_remaining = 0.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 500.0, 1.0)
		assert_approx(time_bar.value, 100.0, 0.1, "Expired time fills the time bar")
		assert_approx(track_bar.value, 100.0, 0.1, "Finish fills the track bar")
		if track_marker != null:
			assert_gt(marker_start_y, track_marker.position.y, "TrackBallMarker moves upward from start to finish")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "respawning": true, "thrust_left": true, "thrust_right": true}, 123.0, -1.0)
		assert_false(left_palm.visible, "Rescue hides the left palm")
		assert_false(right_palm.visible, "Rescue hides the right palm")
		assert_true(_visible_text(hud).contains("377 m"), "Remaining distance uses real 500 minus 123")
		assert_false(_visible_text(hud).contains(" J"), "No capacitor bar before owning it")
		build.apply_upgrade(catalog.get_upgrade("loss_cell"))
		hud.call("update_from_state", run, build, {"length_m": 500.0, "energy_j": 16.2, "capacity_j": 60.0}, 123.0, 0.0)
		assert_true(_visible_text(hud).contains("16.2 / 60 J"), "Owned capacitor displays live stored energy")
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
	Input.parse_input_event(ev_right_down)
	Input.flush_buffered_events()
	await scene_tree.process_frame
	world.simulate_race_step(1.0 / 60.0)
	assert_true(w_left.visible and not w_right.visible, "Single KEY_RIGHT push activates LeftPalm on left side of ball")
	Input.parse_input_event(ev_right_up)
	Input.flush_buffered_events()
	await scene_tree.process_frame
	world.queue_free()
	await scene_tree.process_frame

func _has_blocking_child_control(root: Control) -> bool:
	for child in root.get_children():
		if _child_blocks_mouse(child):
			return true
	return false

func _child_blocks_mouse(node: Node) -> bool:
	if node is CanvasItem and not node.visible:
		return false
	if node is Control and node.mouse_filter == Control.MOUSE_FILTER_STOP:
		return true
	for child in node.get_children():
		if _child_blocks_mouse(child):
			return true
	return false

func _visible_text(node: Node) -> String:
	if node is CanvasItem and not node.is_visible_in_tree():
		return ""
	var result := str(node.text) if node is Label or node is Button else ""
	for child in node.get_children():
		result += "\n" + _visible_text(child)
	return result
