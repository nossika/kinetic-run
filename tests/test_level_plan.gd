extends TestBase

func run() -> void:
	var script = load("res://src/track/level_plan.gd")
	assert_true(script != null, "Lazy level plan exists")
	if script == null:
		return
	for seed_value in range(1, 101):
		for level in range(1, 11):
			var plan = script.create(level, seed_value)
			var records: Array = plan.records_in_range(0.0, plan.total_length)
			var cursor := -1.5
			for record in records:
				assert_approx(record.entry_z, cursor, 0.001, "Continuous seams")
				cursor = record.exit_z
				if record.type != "SafeStraight":
					assert_approx(record.length, script.LENGTHS[record.type], 0.001, "Functional chunk never truncated")
				assert_eq(plan.chunk_at(record.index), record, "Index lookup independent of visit order")
			assert_approx(-1.5 - cursor, BalanceConfig.length_for_level(level), 0.001, "Exact playable distance")
			assert_approx(plan.finish_z, cursor, 0.001)
	var near_plan = script.create(6, 888)
	var long_plan = script.create(50, 888)
	for segment in range(2):
		var near_counts := _counts(near_plan.records_in_range(segment * 100.0, (segment + 1) * 100.0 - 0.001))
		var long_counts := _counts(long_plan.records_in_range(segment * 100.0, (segment + 1) * 100.0 - 0.001))
		assert_eq(near_counts, long_counts, "Per-100m resource budgets independent of level")
		assert_eq(near_counts.get("light", 0), 4)
		assert_eq(near_counts.get("medium", 0), 2)
		assert_eq(near_counts.get("ring", 0), 1)
		assert_eq(near_counts.get("wind", 0), 1)
		assert_eq(near_counts.get("launch", 0), 2)
	for level in [1, 5, 6, 50]:
		var snapshot = script.create(level, 888)
		print("PLAN SNAPSHOT L%d length=%s counts=%s" % [level, snapshot.total_length, _counts(snapshot.records_in_range(0.0, snapshot.total_length))])
	var remote = script.create(1000000, 7)
	var last: Dictionary = remote.chunk_at(500000)
	remote.chunk_at(0)
	assert_eq(last, remote.chunk_at(500000), "Distant address is stable")

func _counts(records: Array) -> Dictionary:
	var result := {}
	for record in records:
		result["launch"] = int(result.get("launch", 0)) + (2 if record.type == "WaveHills" else (1 if record.type == "RampGap" else 0))
		for slot in record.slots:
			if slot.kind == "spring":
				result["launch"] = int(result.get("launch", 0)) + 1
				continue
			result[slot.kind] = int(result.get(slot.kind, 0)) + 1
	return result
