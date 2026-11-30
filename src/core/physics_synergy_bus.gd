class_name PhysicsSynergyBus
extends RefCounted

const MAX_CHAIN_DEPTH := 3 # Removed when the breadth-first effect queue replaces legacy dispatch.

var build := BuildState.new()
var stats: StatSheet:
	get: return build.stats
var runtime_counters: Dictionary = {}

func reset_all() -> void:
	build.set_starter(null)
	runtime_counters.clear()

func reset_level_transient() -> void:
	runtime_counters.clear()

func apply_upgrade(def: UpgradeDefinition) -> void:
	build.apply_upgrade(def)

func get_upgrade_count(id: String) -> int:
	return build.get_level(id)

func get_active_upgrades() -> Array[UpgradeDefinition]:
	var result: Array[UpgradeDefinition] = []
	for def in build._definitions.values():
		result.append(def)
	return result

func rebuild_stats() -> void:
	if build.history.is_empty():
		build._base = stats.copy_sheet()
	build.rebuild_stats()

func handle_event(ctx: PhysicsEventContext) -> Array[Dictionary]:
	var intents: Array[Dictionary] = []
	for def in get_active_upgrades():
		intents.append_array(UpgradeEffects.evaluate_event(def, build.get_level(def.id), ctx, stats))
	return intents
