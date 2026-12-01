class_name TrackPopulation
extends RefCounted

# Deterministic per-chunk population with bowling-pin clusters and wave-chainable crate groups.
# All coordinates respect MIN_PIN_CLEARANCE_XZ (0.92m), MIN_RB_CLEARANCE_XZ (1.90m), and flat-slab support,
# while maintaining exact per-64m functional resource quotas from Level 4 onward regardless of chunk permutation.
static func plan_slots(record: Dictionary, level: int, segment: int, role: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var mirror := -1.0 if rng.randf() < 0.5 else 1.0
	if role == 0:
		_plan_launch_role(slots, record, mirror, rng)
	elif role == 1:
		_plan_encounter_role(slots, record, level, segment, mirror, rng)
	elif role == 2:
		_plan_sprint_tail(slots, record, mirror)
	return slots


static func _plan_launch_role(slots: Array[Dictionary], record: Dictionary, mirror: float, rng: RandomNumberGenerator) -> void:
	var boost_jitter := rng.randf_range(-0.35, 0.35)
	if record.type == "RampGap":
		# Center a wide 5.6m boost strip across the entry apron (-2.6m) so off-center ramp approaches never miss the boost.
		_add(slots, record, "boost", Vector3(0.0, 0.06, -2.6), "wide")
	else:
		_add(slots, record, "boost", Vector3(boost_jitter, 0.06, -2.6))
	if record.type == "WaveHills":
		# WaveHills provides 2 natural hill crests; keep ground rigidbodies on the flat middle valley (z in [-16.5, -13.5]).
		_add(slots, record, "ring", Vector3(0.0, 2.8, -9.6))
		_add_pin_pair(slots, record, -2.85 * mirror, -15.0)
		_add(slots, record, "light", Vector3(1.85 * mirror, 0.50, -15.0))
		_add(slots, record, "light", Vector3(3.92 * mirror, 0.50, -15.0))
	elif record.type == "RampGap":
		# RampGap provides 1 central ramp + 1 side spring (= 2 launch opportunities); landing deck is flat y = 0 past -18.2m.
		_add(slots, record, "spring", Vector3(5.1 * mirror, 0.0, -7.0))
		_add(slots, record, "ring", Vector3(0.0, 2.50, -16.2))
		_add_pin_triangle(slots, record, -2.55 * mirror, -23.2)
		_add(slots, record, "light", Vector3(2.55 * mirror, 0.50, -23.2))
	else:
		# StraightWide provides 2 side springs (= 2 launch opportunities).
		_add(slots, record, "spring", Vector3(3.6 * mirror, 0.0, -8.0))
		_add(slots, record, "spring", Vector3(-3.6 * mirror, 0.0, -8.0))
		_add(slots, record, "ring", Vector3(3.6 * mirror, 2.8, -15.5))
		_add_pin_triangle(slots, record, -2.6 * mirror, -21.5)
		_add(slots, record, "light", Vector3(2.6 * mirror, 0.50, -21.5))


static func _plan_encounter_role(slots: Array[Dictionary], record: Dictionary, level: int, segment: int, mirror: float, rng: RandomNumberGenerator) -> void:
	if level == 1:
		if record.type == "WaveHills":
			_add(slots, record, "boost", Vector3(rng.randf_range(-0.35, 0.35), 0.06, -2.2))
			_add_pin_triangle(slots, record, -2.75 * mirror, -15.0)
			_add(slots, record, "light", Vector3(1.85 * mirror, 0.50, -15.0))
			_add(slots, record, "light", Vector3(3.92 * mirror, 0.50, -15.0))
		else:
			_add_pin_triangle(slots, record, -2.65 * mirror, -6.5)
			_add_crate_pair(slots, record, 2.55 * mirror, -12.0, "light", "light", mirror)
			_add(slots, record, "boost", Vector3(rng.randf_range(-0.4, 0.4), 0.06, -20.5))
		return

	if record.type == "NarrowBridge":
		# Entry slab [0..-4] (10m wide) holds outer bumper & heavy away from center;
		# bridge [-4..-20] gets tailwind (+ odd-segment off-center slime);
		# exit slab [-20..-24] (10m wide) holds side pin pair + chainable crate/barrel triangle.
		_add(slots, record, "bumper", Vector3(4.3 * mirror, 0.65, -2.2))
		if level >= 4:
			_add(slots, record, "heavy", Vector3(-3.6 * mirror, 0.73, -2.2))
		_add(slots, record, "wind", Vector3(0.0, 1.85, -10.0), "tailwind")
		if level >= 4 and segment % 2 == 1:
			_add(slots, record, "slime", Vector3(1.65 * mirror, 0.05, -14.5))
		_add_pin_pair(slots, record, -3.35 * mirror, -21.6)
		_add(slots, record, "light", Vector3(2.25 * mirror, 0.50, -20.6))
		_add(slots, record, "medium", Vector3(4.28 * mirror, 0.62, -20.6))
		if level >= 3:
			_add(slots, record, "barrel", Vector3(3.26 * mirror, 0.65, -22.45))
		return

	var preset: String = _wind_preset(level, segment)
	if record.type == "SplitPath":
		# Keep both lane centerlines (x = +-3.6..3.9) clear so simple steering never wedges against the divider;
		# place wind near fork entry (-8.0) and optional smash/chain clusters along the outer lane corridor (+-5.3..5.6).
		var fast_x := -3.85 * mirror
		var outer_smash_x := 5.30 * mirror
		_add(slots, record, "wind", Vector3(fast_x, 1.85, -8.0), "tailwind" if level < 4 else preset)
		if level >= 4 and segment % 2 == 1:
			_add(slots, record, "slime", Vector3(-5.35 * mirror, 0.05, -16.5))
		_add_pin_pair(slots, record, outer_smash_x, -7.5)
		_add(slots, record, "light", Vector3(outer_smash_x, 0.50, -13.0))
		_add(slots, record, "medium", Vector3(5.55 * mirror, 0.62, -15.05))
		if level >= 3:
			_add(slots, record, "barrel", Vector3(5.50 * mirror, 0.65, -17.15))
		if level >= 4:
			_add(slots, record, "heavy", Vector3(-5.45 * mirror, 0.73, -21.5))
		_add(slots, record, "bumper", Vector3(5.55 * mirror, 0.65, -27.5))
		return

	# Standard guarded encounter chunks: StraightWide (26m), PinballAlley (26m), FunnelGauntlet (30m)
	# Place pin cluster on -mirror and heavy/bumper/wind/chainable crates on +mirror so both center (x = 0)
	# and headwind-avoidance (x = -3.8 * mirror) corridors remain unobstructed, and z in [-5.5, -14.5] stays inside FunnelGauntlet rails.
	_add_pin_pair(slots, record, -2.15 * mirror, -5.2)
	_add_crate_pair(slots, record, 2.25 * mirror, -9.6, "light", "medium", mirror)
	if level >= 3:
		_add(slots, record, "barrel", Vector3(2.35 * mirror, 0.65, -13.70))
	_add(slots, record, "bumper", Vector3(4.45 * mirror, 0.65, -17.8))
	if level >= 4:
		_add(slots, record, "heavy", Vector3(2.35 * mirror, 0.73, -19.8))
	var wind_z := -23.5 if record.type == "FunnelGauntlet" else -20.0
	_add(slots, record, "wind", Vector3(2.40 * mirror, 1.85, wind_z), preset)
	if level >= 4 and segment % 2 == 1:
		_add(slots, record, "slime", Vector3(2.35 * mirror, 0.05, -23.2))


static func _plan_sprint_tail(slots: Array[Dictionary], record: Dictionary, mirror: float) -> void:
	if record.length < 10.0:
		return
	_add(slots, record, "boost", Vector3(0.0, 0.06, -2.5))
	if record.length >= 18.0:
		_add_crate_pair(slots, record, 2.55 * mirror, -8.2, "light", "light", mirror)
	var pin_z := -minf(record.length - 2.4, maxf(6.8, record.length - 4.5))
	_add_pin_triangle(slots, record, -1.85 * mirror if record.length >= 14.0 else 0.0, pin_z)


static func _wind_preset(level: int, segment: int) -> String:
	var early_presets: Array[String] = ["tailwind", "updraft"]
	if level < 4:
		return early_presets[segment % 2]
	var full_presets: Array[String] = ["tailwind", "headwind", "updraft", "cross_left", "cross_right"]
	return full_presets[segment % 5]


static func _add_pin_pair(slots: Array[Dictionary], record: Dictionary, center_x: float, center_z: float) -> void:
	_add(slots, record, "light", Vector3(center_x - 0.52, 0.79, center_z), "pin")
	_add(slots, record, "light", Vector3(center_x + 0.52, 0.79, center_z), "pin")


static func _add_pin_triangle(slots: Array[Dictionary], record: Dictionary, center_x: float, center_z: float) -> void:
	_add(slots, record, "light", Vector3(center_x, 0.79, center_z + 0.48), "pin")
	_add(slots, record, "light", Vector3(center_x - 0.56, 0.79, center_z - 0.48), "pin")
	_add(slots, record, "light", Vector3(center_x + 0.56, 0.79, center_z - 0.48), "pin")


static func _add_crate_pair(
	slots: Array[Dictionary],
	record: Dictionary,
	base_x: float,
	first_z: float,
	first_kind: String,
	second_kind: String,
	mirror: float
) -> void:
	var first_y := 0.62 if first_kind == "medium" else 0.50
	var second_y := 0.62 if second_kind == "medium" else 0.50
	# Offset (0.35, -2.05) -> XZ distance = 2.08m (> 1.90m clearance, < 2.50m impact_wave base radius).
	_add(slots, record, first_kind, Vector3(base_x, first_y, first_z))
	_add(slots, record, second_kind, Vector3(base_x + 0.35 * mirror, second_y, first_z - 2.05))


static func _add(slots: Array[Dictionary], record: Dictionary, kind: String, offset: Vector3, variant: String = "") -> void:
	slots.append({"id": "%s:%s" % [record.id, slots.size()], "kind": kind,
		"position": Vector3(offset.x, offset.y, record.entry_z + offset.z), "variant": variant})


static func populate(_chunk: TrackChunkBase, record: Dictionary) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for slot in record.slots:
		var pos: Vector3 = slot.position
		var entity: Node3D
		match String(slot.kind):
			"light", "medium":
				entity = TrackEntityFactory.create_wooden_pin(pos) if slot.variant == "pin" else TrackEntityFactory.create_crate(pos, slot.kind, 24.0 if slot.kind == "medium" else -12.0)
			"heavy": entity = TrackEntityFactory.create_shield_brute(pos)
			"boost": entity = TrackEntityFactory.create_boost_pad(pos, 5.2 if slot.variant == "wide" else 2.4)
			"spring": entity = TrackEntityFactory.create_spring_pad(pos)
			"ring": entity = TrackEntityFactory.create_aerial_bonus_ring(pos)
			"bumper": entity = TrackEntityFactory.create_pinball_bumper(pos)
			"barrel": entity = TrackEntityFactory.create_explosive_barrel(pos)
			"wind": entity = TrackEntityFactory.create_wind_zone(pos, Vector3(4.2, 3.6, 8.0), slot.variant, 22.0)
			"slime": entity = TrackEntityFactory.create_slime_zone(pos, Vector2(1.2, 5.0))
		if entity != null:
			entity.set_meta("entity_id", slot.id)
			entity.set_meta("slot_kind", slot.kind)
			entity.set_meta("chunk_index", record.index)
			result.append(entity)
	return result
