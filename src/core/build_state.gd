class_name BuildState
extends RefCounted

var stats := StatSheet.new()
var levels: Dictionary = {}
var history: Array[Dictionary] = []
var _base := StatSheet.new()
var _definitions: Dictionary = {}

func set_starter(def: StarterBallDefinition) -> void:
	levels.clear()
	history.clear()
	_definitions.clear()
	stats.reset_all()
	if def != null:
		for key in ["mass", "radius", "bounce", "linear_damp"]:
			stats.set_base_override(key, def.get(key))
	_base = stats.copy_sheet()

func get_level(id: String) -> int:
	return int(levels.get(id, 0))

func has_capability(capability: String) -> bool:
	for def in _definitions.values():
		if def.capabilities.has(capability):
			return true
	return false

func apply_upgrade(def: UpgradeDefinition) -> Dictionary:
	if def == null or not UpgradeEffects.is_eligible(def, self):
		return {}
	if history.is_empty():
		_base = stats.copy_sheet()
	var deltas := {}
	if not def.stat_key.is_empty():
		deltas[def.stat_key] = UpgradeEffects.clipped_increment(def, stats)
	var rank := get_level(def.id) + 1
	var receipt := {"id": def.id, "level": rank, "actual_stat_deltas": deltas}
	levels[def.id] = rank
	_definitions[def.id] = def
	history.append(receipt.duplicate(true))
	rebuild_stats()
	return receipt

func rebuild_stats() -> void:
	stats._base_overrides = _base._base_overrides.duplicate(true)
	stats._flats = _base._flats.duplicate(true)
	stats._mults = _base._mults.duplicate(true)
	stats._flags = _base._flags.duplicate(true)
	for entry in history:
		for key in entry.actual_stat_deltas:
			stats.add_flat(key, entry.actual_stat_deltas[key])
	stats.set_base_override("external_boost_mult", 1.0 + 0.15 * sqrt(float(get_level("external_sail"))))
	stats.set_base_override("shockwave_radius_mult", 1.0 + 0.20 * sqrt(float(get_level("wave_lens"))))

func copy_state() -> BuildState:
	var clone := BuildState.new()
	clone.stats = stats.copy_sheet()
	clone._base = _base.copy_sheet()
	clone.levels = levels.duplicate(true)
	clone.history.assign(history.duplicate(true))
	clone._definitions = _definitions.duplicate()
	return clone
