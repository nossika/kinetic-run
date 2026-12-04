class_name LevelPlan
extends RefCounted

const SEGMENT_LENGTH := 64.0
const SLOTS_PER_SEGMENT := 3
const LENGTHS := {"StraightWide": 26.0, "WaveHills": 30.0, "NarrowBridge": 24.0,
	"SplitPath": 32.0, "RampGap": 28.0, "PinballAlley": 26.0, "FunnelGauntlet": 30.0}
var level: int
var run_seed: int
var total_length: float
var start_z := BalanceConfig.START_Z
var finish_z: float

static func create(p_level: int, p_seed: int) -> LevelPlan:
	var plan := LevelPlan.new()
	plan.level = maxi(1, p_level)
	plan.run_seed = p_seed
	plan.total_length = BalanceConfig.length_for_level(plan.level)
	plan.finish_z = plan.start_z - plan.total_length
	return plan

# Three addressable slots per 64m segment. No prefix walk or unbounded cache.
func chunk_at(index: int) -> Dictionary:
	if index < 0:
		return {}
	@warning_ignore("integer_division")
	var records := _segment(index / SLOTS_PER_SEGMENT)
	var slot := index % SLOTS_PER_SEGMENT
	return records[slot] if slot < records.size() else {}

func records_in_range(from_m: float, to_m: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var first := maxi(0, int(floor(from_m / SEGMENT_LENGTH)))
	var last := mini(int(ceil(total_length / SEGMENT_LENGTH)) - 1, int(floor(to_m / SEGMENT_LENGTH)))
	for segment in range(first, last + 1):
		for record in _segment(segment):
			if record.to_m > from_m and record.from_m <= to_m:
				result.append(record)
	return result

func _segment(segment: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var begin := float(segment) * SEGMENT_LENGTH
	var end := minf(total_length, begin + SEGMENT_LENGTH)
	if begin >= end:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = RunState._splitmix32(RunState.derive_track_seed(run_seed, level) ^ (segment * 73856093) ^ BalanceConfig.RULE_VERSION.hash())
	var types := _roll_segment_types(segment, rng)
	var is_partial_tail := end < begin + SEGMENT_LENGTH
	var cursor := begin
	for role in range(2):
		var kind := types[role]
		var length_m: float = LENGTHS[kind]
		if cursor + length_m > end:
			if is_partial_tail and end - cursor >= 26.0:
				kind = "PinballAlley" if (level >= 2 and role == 1) else "StraightWide"
				length_m = LENGTHS[kind]
			else:
				break
		var record := _record(segment * SLOTS_PER_SEGMENT + role, kind, cursor, length_m)
		record.slots = TrackPopulation.plan_slots(record, level, segment, role, rng)
		result.append(record)
		cursor += length_m
	if end > cursor:
		var tail_record := _record(segment * SLOTS_PER_SEGMENT + result.size(), "SafeStraight", cursor, end - cursor)
		if is_equal_approx(end, total_length) and tail_record.length >= 10.0:
			tail_record.slots = TrackPopulation.plan_slots(tail_record, level, segment, 2, rng)
		result.append(tail_record)
	return result

func _roll_segment_types(segment: int, rng: RandomNumberGenerator) -> Array[String]:
	if level == 1:
		var first: String = ["StraightWide", "WaveHills"][rng.randi_range(0, 1)]
		var second: String = "WaveHills" if first == "StraightWide" else "StraightWide"
		return [first, second]
	var role0: String = ["StraightWide", "WaveHills", "RampGap"][rng.randi_range(0, 2)]
	var role1: String = "StraightWide"
	if level == 2:
		role1 = ["StraightWide", "PinballAlley"][rng.randi_range(0, 1)]
	elif level == 3:
		role1 = ["StraightWide", "PinballAlley", "FunnelGauntlet", "SplitPath"][rng.randi_range(0, 3)]
	else:
		role1 = ["StraightWide", "PinballAlley", "FunnelGauntlet", "SplitPath", "NarrowBridge"][rng.randi_range(0, 4)]
		if role1 == "NarrowBridge" and (segment % 2 != 1 or role0 == "RampGap"):
			role1 = "StraightWide"
	return [role0, role1]

func _record(index: int, kind: String, progress: float, length_m: float) -> Dictionary:
	var entry_z := start_z - progress
	var branches: Array = RouteGeometry.fixed_fork(entry_z, length_m) if kind == "SplitPath" else []
	return {"index": index, "id": "%s:%s:%s:%s" % [BalanceConfig.RULE_VERSION, run_seed, level, index],
		"type": kind, "length": length_m, "from_m": progress, "to_m": progress + length_m,
		"entry_z": entry_z, "exit_z": entry_z - length_m, "slots": [],
		"branches": branches, "reward_candidates": []}

func get_opportunities() -> Dictionary:
	# Capability guarantees from the progression template, not a scan of an infinite plan.
	return {"land": true, "rebound": true, "smash": true,
		"boost": true, "ring": true, "air": true, "wind": level >= 2}

func extra_ring_slots(chunk_index: int) -> Array[Dictionary]:
	var record := chunk_at(chunk_index)
	var slots: Array[Dictionary] = []
	if record.is_empty():
		return slots
	var rng := RandomNumberGenerator.new()
	rng.seed = RunState._splitmix32(RunState.derive_track_seed(run_seed, level) ^ (chunk_index * 83492791) ^ "ring_bloom".hash())
	for base in record.slots:
		if base.kind != "ring":
			continue
		var positions := _bloom_candidate_positions(record, base.position)
		for bloom_index in range(1, positions.size() + 1):
			slots.append({
				"id": "%s:bloom:%d" % [base.id, bloom_index],
				"base_id": base.id,
				"position": positions[bloom_index - 1],
				"roll": rng.randf(),
				"chunk_index": chunk_index,
			})
	return slots

func _bloom_candidate_positions(record: Dictionary, base_pos: Vector3) -> Array[Vector3]:
	var ez := float(record.entry_z)
	if record.type == "WaveHills":
		return [
			Vector3(0.0, 3.4, ez - 13.6),
			Vector3(-3.0, 3.2, ez - 18.0),
			Vector3(3.0, 3.2, ez - 22.4),
		]
	if record.type == "RampGap":
		return [
			Vector3(0.0, 3.1, ez - 11.0),
			Vector3(-2.6, 2.9, ez - 20.4),
			Vector3(2.6, 2.9, ez - 24.4),
		]
	if record.type == "StraightWide":
		var inward := -signf(base_pos.x) if absf(base_pos.x) > 0.5 else 1.0
		return [
			Vector3(clampf(base_pos.x, -4.5, 4.5), 3.4, ez - 19.5),
			Vector3(clampf(base_pos.x + inward * 3.6, -4.5, 4.5), 3.2, ez - 11.5),
			Vector3(clampf(base_pos.x + inward * 7.2, -4.5, 4.5), 3.2, ez - 15.5),
		]
	var fallback_inward := -signf(base_pos.x) if absf(base_pos.x) > 0.5 else 1.0
	return [
		Vector3(clampf(base_pos.x, -4.5, 4.5), clampf(base_pos.y + 0.6, 2.2, 5.5), base_pos.z - 4.0),
		Vector3(clampf(base_pos.x + fallback_inward * 3.2, -4.5, 4.5), clampf(base_pos.y + 0.3, 2.2, 5.5), base_pos.z - 7.5),
		Vector3(clampf(base_pos.x - fallback_inward * 3.2, -4.5, 4.5), clampf(base_pos.y + 0.4, 2.2, 5.5), base_pos.z - 10.5),
	]
