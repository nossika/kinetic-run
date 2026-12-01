class_name TrackPopulation
extends RefCounted

# Slots reuse the existing factories but consume a fixed segment budget.
# Positions are in track coordinates; mirroring never changes quotas.
static func plan_slots(record: Dictionary, level: int, segment: int, role: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var mirror := -1.0 if rng.randf() < 0.5 else 1.0
	if role == 0:
		_add(slots, record, "boost", Vector3(rng.randf_range(-0.4, 0.4), 0.06, -2.5))
		if level >= 3:
			if record.type == "StraightWide":
				_add(slots, record, "spring", Vector3(3.85 * mirror, 0.0, -8.0))
				_add(slots, record, "spring", Vector3(-3.85 * mirror, 0.0, -8.0))
			elif record.type == "RampGap":
				_add(slots, record, "spring", Vector3(5.1 * mirror, 0.0, -7.0))
			var ring_x := 3.85 * mirror if record.type == "StraightWide" else 0.0
			_add(slots, record, "ring", Vector3(ring_x, 2.8, -16.5 if record.type != "WaveHills" else -9.6))
		if level >= 2:
			_add(slots, record, "light", Vector3(-2.75, 0.50, -record.length + 2.0))
			_add(slots, record, "light", Vector3(2.75, 0.79, -record.length + 2.0), "pin")
	elif role == 1:
		if level >= 3:
			_add(slots, record, "light", Vector3(-2.8 * mirror, 0.50, -4.0))
			_add(slots, record, "light", Vector3(2.8 * mirror, 0.50, -8.0))
		if level >= 5:
			_add(slots, record, "medium", Vector3(-2.8 * mirror, 0.62, -12.0))
			_add(slots, record, "medium", Vector3(2.8 * mirror, 0.62, -16.0))
			_add(slots, record, "heavy", Vector3(-2.8 * mirror, 0.73, -20.0))
			_add(slots, record, "barrel", Vector3(2.8 * mirror, 0.65, -23.0))
		if level >= 4:
			_add(slots, record, "bumper", Vector3(4.3 * mirror, 0.65, -18.0))
	elif role == 2 and level >= 5:
		# No side wind on an unguarded bridge. A fixed 5-segment wind cycle.
		var preset: String = ["tailwind", "headwind", "updraft", "cross_left", "cross_right"][segment % 5]
		if record.type == "NarrowBridge":
			preset = "tailwind"
		var lane := 3.85 * mirror if record.type == "SplitPath" else 0.0
		_add(slots, record, "wind", Vector3(lane, 1.85, -8.0), preset)
		if segment % 2 == 1:
			_add(slots, record, "slime", Vector3(3.85 * mirror if record.type != "NarrowBridge" else 1.6, 0.05, -18.0))
	return slots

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
			"boost": entity = TrackEntityFactory.create_boost_pad(pos)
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
