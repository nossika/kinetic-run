class_name LevelPlan
extends RefCounted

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

# Four addressable slots per 100m. No prefix walk or unbounded cache.
func chunk_at(index: int) -> Dictionary:
	if index < 0:
		return {}
	@warning_ignore("integer_division")
	var records := _segment(index / 4)
	var slot := index % 4
	return records[slot] if slot < records.size() else {}

func records_in_range(from_m: float, to_m: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var first := maxi(0, int(floor(from_m / 100.0)))
	var last := mini(int(ceil(total_length / 100.0)) - 1, int(floor(to_m / 100.0)))
	for segment in range(first, last + 1):
		for record in _segment(segment):
			if record.to_m > from_m and record.from_m <= to_m:
				result.append(record)
	return result

func _segment(segment: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var begin := float(segment) * 100.0
	var end := minf(total_length, begin + 100.0)
	if begin >= end:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = RunState._splitmix32(RunState.derive_track_seed(run_seed, level) ^ (segment * 73856093) ^ BalanceConfig.RULE_VERSION.hash())
	var types: Array[String] = ["StraightWide", "StraightWide", "StraightWide"]
	if level >= 3:
		types[0] = ["StraightWide", "WaveHills", "RampGap"][rng.randi_range(0, 2)]
	if level >= 4:
		types[1] = ["StraightWide", "PinballAlley", "FunnelGauntlet"][rng.randi_range(0, 2)]
	if level >= 5:
		types[2] = ["StraightWide", "NarrowBridge", "SplitPath"][rng.randi_range(0, 2)]
		if types[2] == "NarrowBridge" and segment % 5 != 0:
			types[2] = "StraightWide"
	var cursor := begin
	for role in range(3):
		var kind := types[role]
		var length_m: float = LENGTHS[kind]
		if cursor + length_m > end:
			break
		var record := _record(segment * 4 + role, kind, cursor, length_m)
		record.slots = TrackPopulation.plan_slots(record, level, segment, role, rng)
		result.append(record)
		cursor += length_m
	if end > cursor:
		result.append(_record(segment * 4 + result.size(), "SafeStraight", cursor, end - cursor))
	return result

func _record(index: int, kind: String, progress: float, length_m: float) -> Dictionary:
	return {"index": index, "id": "%s:%s:%s:%s" % [BalanceConfig.RULE_VERSION, run_seed, level, index],
		"type": kind, "length": length_m, "from_m": progress, "to_m": progress + length_m,
		"entry_z": start_z - progress, "exit_z": start_z - progress - length_m, "slots": []}

func get_opportunities() -> Dictionary:
	# Capability guarantees from the teaching template, not a scan of an infinite plan.
	return {"land": level >= 3, "rebound": true, "smash": level >= 2,
		"boost": true, "ring": level >= 3, "air": level >= 3, "wind": level >= 5}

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
		var pos: Vector3 = base.position + Vector3(0, 0.6, -4.0)
		if record.type == "RampGap":
			pos.z = record.entry_z - 11.0
		slots.append({"id": record.id + ":bloom", "position": pos, "roll": rng.randf(), "chunk_index": chunk_index})
	return slots
