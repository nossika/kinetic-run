extends TestBase

func run() -> void:
	var gen := TrackGenerator3D.new()
	scene_tree.root.add_child(gen)
	assert_true(gen.has_method("update_window"), "Track has bounded streaming window")
	if not gen.has_method("update_window"):
		gen.queue_free()
		return
	gen.generate_track(1000000, 789)
	assert_lt(gen.active_chunks.size(), 20, "Millionth stage startup bounded")
	assert_lt(gen.active_entities.size(), 100, "Entity population bounded")
	var first_id: String = gen.active_entities[0].get_meta("entity_id")
	gen.mark_consumed(gen.active_entities[0])
	gen.active_entities[0].queue_free()
	await scene_tree.process_frame
	gen.update_window(1000.0, 15.0)
	var distant := _signature(gen)
	assert_true(gen.active_chunks.any(func(chunk): return chunk.entry_z >= -16.5 and chunk.exit_z <= -16.5), "Rescue anchor retained")
	var other := TrackGenerator3D.new()
	other.position.x = 100.0
	scene_tree.root.add_child(other)
	other.generate_track(1000000, 789)
	other.update_window(1000.0, 15.0)
	assert_eq(_signature(other), distant, "Addressed layout independent of visitation")
	var forward_entity: Node3D = gen.active_entities.filter(func(entity): return entity.position.z < -1000.0)[0]
	var forward_id: String = forward_entity.get_meta("entity_id")
	gen.mark_consumed(forward_entity)
	forward_entity.queue_free()
	await scene_tree.process_frame
	gen.update_window(0.0, 15.0)
	assert_false(gen.active_entities.any(func(entity): return entity.get_meta("entity_id") == first_id), "Consumed rewards never respawn")
	gen.update_window(1000.0, 15.0)
	assert_false(gen.active_entities.any(func(entity): return entity.get_meta("entity_id") == forward_id), "Consumed forward-window object does not return after backtracking")
	for progress in [2000.0, 5000.0, 10000.0, 100000.0]:
		gen.update_window(progress, progress - 10.0)
		assert_lt(gen.active_chunks.size(), 22, "Moving window remains bounded")
		assert_lt(gen.active_entities.size(), 100, "Moving population remains bounded")
	var million_end := gen.finish_z
	assert_true(gen.crosses_finish(Vector3(0, 1, million_end + 16.0), Vector3(0, 1, million_end - 16.0), 0.55), "Float32-safe swept crossing works even on level 1,000,000")
	gen.generate_track(50, 789)
	await scene_tree.physics_frame
	var end := gen.finish_z
	assert_true(gen.crosses_finish(Vector3(0, 1, end + 1), Vector3(0, 1, end - 1), 0.55), "Swept finish crossing")
	assert_false(gen.crosses_finish(Vector3(20, 1, end + 1), Vector3(20, 1, end - 1), 0.55), "Outside arch cannot finish")
	assert_false(gen.crosses_finish(Vector3(0, -10, end + 1), Vector3(0, -10, end - 1), 0.55), "Falling below track cannot finish")
	assert_false(gen.crosses_finish(Vector3(0, 1, end - 1), Vector3(0, 1, end + 1), 0.55), "Reverse crossing cannot finish")
	var ramps := gen.active_chunks.filter(func(chunk): return chunk.chunk_type == "RampGap")
	assert_false(ramps.is_empty(), "Fixture includes a gap")
	if not ramps.is_empty():
		var gap_z: float = ramps[0].entry_z - 17.0
		assert_true(gen.support_at(Vector3(0.0, 0.55, gap_z), 0.55).is_empty(), "Gap center cannot become rescue anchor")
		assert_false(gen.support_at(Vector3(5.125, 0.55, gap_z), 0.55).is_empty(), "Safe bypass has actual support")
	var forks := gen.plan.records_in_range(0, gen.total_length).filter(func(record): return record.type == "SplitPath")
	assert_false(forks.is_empty(), "The streaming fixture has a real fork")
	if not forks.is_empty():
		var fork: Dictionary = forks[0]
		var middle := Vector3(0, 2, fork.entry_z - 16.0)
		gen.update_window(fork.from_m + 16.0, fork.from_m + 16.0)
		await scene_tree.physics_frame
		assert_true(gen.has_safe_flight_region(middle), "The loaded fork exposes central airspace")
		gen.update_window(fork.to_m + 400.0, fork.from_m + 16.0)
		await scene_tree.physics_frame
		assert_true(gen.has_safe_flight_region(middle), "Streaming retains the fork around a saved rescue position")
		var anchor := gen.resolve_respawn_anchor(middle + Vector3.DOWN * 12.0, middle, 0.95)
		assert_false(gen.rescue_support_at(anchor, 0.95).is_empty(), "Retained fork can rescue onto a real deck")
		gen.update_window(fork.to_m + 400.0, fork.to_m + 400.0)
		assert_false(gen.has_safe_flight_region(middle), "An unloaded fork cannot provide a flight envelope")
	print("STREAM SNAPSHOT chunks=%d entities=%d" % [gen.active_chunks.size(), gen.active_entities.size()])
	gen.queue_free()
	other.queue_free()
	await scene_tree.process_frame

func _signature(gen: TrackGenerator3D) -> Array[String]:
	var result: Array[String] = []
	for entity in gen.active_entities:
		if entity.position.z < -900.0:
			result.append("%s:%s" % [entity.get_meta("entity_id"), entity.position])
	result.sort()
	return result
