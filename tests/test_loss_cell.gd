extends TestBase

func run() -> void:
	await _test_player_settlement()
	await _test_real_collision(false)
	await _test_real_collision(true)
	var script = load("res://src/core/loss_cell.gd")
	assert_true(script != null, "LossCell stores contact-boundary translational loss")
	if script == null:
		return
	var cell: LossCell = script.new()
	cell.set_rank(1)
	assert_approx(cell.capacity_j, 60.0, 0.001, "Rank one capacity is 60 joules")
	cell.set_rank(4)
	assert_approx(cell.capacity_j, 240.0, 0.001, "Capacity adds 60J per rank")
	cell.set_rank(1)
	var a := _contact("a", 1)
	var b := _contact("b", 1)
	var contacts: Array[PhysicsEventContext] = [a, b]
	assert_approx(cell.charge_contacts(contacts, 1.5), 16.2, 0.001, "10 to 8 loses 27J and stores 16.2J once for two targets")
	a.physics_tick = 2
	assert_approx(cell.charge_contacts([a], 1.5), 0.0, 0.001, "Repeated target never charges twice")
	assert_approx(cell.release_old_balance(-2.0, 1.5, true), 0.0, 0.001, "Reverse motion preserves stored energy")
	assert_approx(cell.energy_j, 16.2, 0.001, "Reverse motion does not consume energy")
	var dv: float = cell.release_old_balance(8.0, 1.5, true)
	assert_approx(dv, sqrt(64.0 + 21.6) - 8.0, 0.001, "Release modifies forward energy only")
	assert_approx(cell.energy_j, 0.0, 0.001, "Release empties old balance")
	cell.energy_j = 60.0
	var full := _contact("full", 3)
	assert_approx(cell.charge_contacts([full], 1.5), 0.0, 0.001, "Full storage clips charging")
	cell.release_old_balance(8.0, 1.5, true)
	full.physics_tick = 4
	assert_approx(cell.charge_contacts([full], 1.5), 0.0, 0.001, "Full-capacity first attempt still consumes target")
	for kind in ["floor", "static_rebound", "barrel"]:
		var excluded := _contact(kind, 5)
		excluded.kind = kind
		assert_approx(cell.charge_contacts([excluded], 1.5), 0.0, 0.001, "Excluded contacts do not charge")
	var invalid := _contact("invalid", 6)
	invalid.contact_snapshot_valid = false
	assert_approx(cell.charge_contacts([invalid], 1.5), 0.0, 0.001, "Unreliable boundaries do not charge")
	var zero := _contact("zero", 7)
	zero.post_velocity = zero.pre_velocity
	assert_approx(cell.charge_contacts([zero], 1.5), 0.0, 0.001, "No real translational loss means zero charge")
	zero.physics_tick = 8
	zero.post_velocity *= 0.5
	assert_approx(cell.charge_contacts([zero], 1.5), 0.0, 0.001, "Zero-loss first attempt consumes target")
	cell.reset_rescue()
	assert_approx(cell.energy_j, 0.0, 0.001, "Rescue clears energy")
	assert_approx(cell.charge_contacts([a], 1.5), 0.0, 0.001, "Rescue preserves consumed target eligibility")
	cell.reset_level()
	assert_approx(cell.charge_contacts([a], 1.5), 16.2, 0.001, "New level resets finite target pool")
	cell.set_rank(4)
	assert_approx(cell.capacity_j, 240.0, 0.001, "Rank scales capacity linearly at 60J per rank")

func _contact(id: String, tick: int) -> PhysicsEventContext:
	var ctx := PhysicsEventContext.new()
	ctx.entity_id = id
	ctx.physics_tick = tick
	ctx.kind = "movable"
	ctx.source_kind = "direct"
	ctx.contact_snapshot_valid = true
	ctx.normal_speed = 10.0
	ctx.pre_velocity = Vector3(0, 0, -10)
	ctx.post_velocity = Vector3(0, 0, -8)
	return ctx

func _test_player_settlement() -> void:
	var ball := PlayerBall3D.new()
	scene_tree.root.add_child(ball)
	var bus := PhysicsSynergyBus.new()
	bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("loss_cell"))
	ball.setup(bus)
	assert_true("loss_cell" in bus, "Player build owns a loss cell")
	if not "loss_cell" in bus:
		ball.queue_free()
		await scene_tree.process_frame
		return
	ball.linear_velocity = Vector3(2, 3, -8)
	bus.loss_cell.energy_j = 16.2
	var land := ball.make_event_context()
	land.event_name = "land"
	var contact := _contact("new-step", Engine.get_physics_frames())
	ball.contact_snapshot.emit(contact)
	ball._emit_normalized_event(land)
	ball._emit_normalized_event(land)
	ball.resolve_effects()
	assert_approx(ball.linear_velocity.z, -sqrt(64.0 + 21.6), 0.001, "Same-step release uses only old energy once")
	assert_approx(ball.linear_velocity.x, 2.0, 0.001, "Cell preserves lateral motion")
	assert_approx(ball.linear_velocity.y, 3.0, 0.001, "Cell preserves vertical motion")
	assert_approx(bus.loss_cell.energy_j, 16.2, 0.001, "Fresh loss charges after old-balance release")
	ball._emit_normalized_event(land)
	ball.resolve_effects()
	assert_approx(bus.loss_cell.energy_j, 16.2, 0.001, "Repeated same-tick event cannot release fresh charge")
	ball.cancel_pending_effects("rescue")
	assert_approx(bus.loss_cell.energy_j, 0.0, 0.001, "Rescue cancels and clears storage")
	ball.queue_free()
	await scene_tree.process_frame

func _test_real_collision(rotating: bool) -> void:
	var root := Node3D.new()
	scene_tree.root.add_child(root)
	var ball := PlayerBall3D.new()
	root.add_child(ball)
	var bus := PhysicsSynergyBus.new()
	bus.apply_upgrade(UpgradeCatalog.new().get_upgrade("loss_cell"))
	ball.setup(bus)
	ball.position = Vector3(0, 6, 0)
	ball.linear_damp = 0.0
	var crate := TrackEntityFactory.create_crate(Vector3(0.35 if rotating else 0.0, 6, -2.2), "medium")
	root.add_child(crate)
	crate.set_meta("entity_id", "real-loss-target")
	if rotating:
		crate.rotation.y = 0.4
	var snapshots: Array[PhysicsEventContext] = []
	ball.contact_snapshot.connect(func(ctx):
		if ctx.entity_id == "real-loss-target" and ctx.normal_speed >= 3.0:
			snapshots.append(ctx.copy_context()))
	await scene_tree.physics_frame
	ball.linear_velocity = Vector3(0, 0, -10)
	crate.linear_velocity = Vector3(0, 0, 3)
	crate.angular_velocity = Vector3(0, 5, 0) if rotating else Vector3.ZERO
	for frame in range(20):
		await scene_tree.physics_frame
	assert_true(not snapshots.is_empty(), "Real moving/rotating target produces contact snapshots")
	if not snapshots.is_empty():
		var ctx := snapshots[0]
		var expected := minf(60.0, 0.6 * maxf(0.0, 0.5 * ball.mass * (ctx.pre_velocity.length_squared() - ctx.post_velocity.length_squared())))
		assert_true(ctx.contact_snapshot_valid, "Native moving-body contact boundary is valid")
		assert_gt(expected, 0.0, "Fixture has a measured translational collision loss")
		assert_approx(bus.loss_cell.energy_j, expected, 0.001, "Cell uses player's translational loss even for moving/rotating target")
		assert_eq(bus.loss_cell._attempted.size(), 1, "Repeated native contacts consume one target")
		print("LOSS SNAPSHOT rotating=%s before=%s after=%s charge=%.4f" % [rotating, ctx.pre_velocity, ctx.post_velocity, bus.loss_cell.energy_j])
	root.queue_free()
	await scene_tree.process_frame
