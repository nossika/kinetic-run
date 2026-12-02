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
	world.synergy_bus.loss_cell.energy_j = 37.5
	world._refresh_hud()
	await _save("hud-full-build")
	world.player_ball.set_paused(true)
	world._set_world_simulation_active(false)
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
	world._enter_game_over()
	await _save("summary")
	world.queue_free()
	await process_frame
	quit()

func _save(label: String) -> void:
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://build/screenshots")
	var image := root.get_texture().get_image()
	var path := "res://build/screenshots/" + label + ".png"
	image.save_png(path)
	print("SCREENSHOT " + path)
