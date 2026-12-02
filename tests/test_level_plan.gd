extends TestBase

func run() -> void:
	var script = load("res://src/track/level_plan.gd")
	assert_true(script != null, "Lazy level plan exists")
	if script == null:
		return
	assert_eq(BalanceConfig.RULE_VERSION, "endless-v3", "Rule version bumped to endless-v3")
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
			if level == 1:
				var l1_types := [records[0].type, records[1].type]
				assert_true(l1_types.has("StraightWide") and l1_types.has("WaveHills"), "Level 1 opens with StraightWide + WaveHills")
	var l1_opp: Dictionary = script.create(1, 888).get_opportunities()
	assert_true(l1_opp.land and l1_opp.rebound and l1_opp.smash and l1_opp.boost and l1_opp.ring and l1_opp.air, "Level 1 provides core action opportunities")
	assert_false(l1_opp.wind, "Level 1 omits wind")
	var l2_opp: Dictionary = script.create(2, 888).get_opportunities()
	for key in ["land", "rebound", "smash", "boost", "ring", "air", "wind"]:
		assert_true(bool(l2_opp.get(key, false)), "Level 2 unlocks all 7 draft opportunity tags: " + key)
	var near_plan = script.create(6, 888)
	var long_plan = script.create(50, 888)
	for segment in range(2):
		var seg_start := segment * 64.0
		var seg_end := (segment + 1) * 64.0 - 0.001
		var near_records: Array = near_plan.records_in_range(seg_start, seg_end)
		var long_records: Array = long_plan.records_in_range(seg_start, seg_end)
		assert_eq(_counts(near_records), _counts(long_records), "Per-64m resource budgets independent of level")
	var l1_plan = script.create(1, 888)
	var l1_records: Array = l1_plan.records_in_range(0.0, l1_plan.total_length)
	var l1_counts := _counts(l1_records)
	assert_gt(float(l1_counts.get("light", 0)), 10.0, "Level 1 spawns abundant smashable pins and crates")
	assert_gt(float(l1_counts.get("boost", 0)), 2.0, "Level 1 includes opening, mid, and sprint boost pads")
	assert_gt(float(l1_counts.get("ring", 0)), 0.0, "Level 1 includes aerial bonus ring")
	assert_gt(float(l1_records[-1].slots.size()), 0.0, "Level 1 sprint tail is populated")
	for level in [1, 2, 3, 4, 5, 6, 50]:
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
