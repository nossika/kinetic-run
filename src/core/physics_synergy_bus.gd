class_name PhysicsSynergyBus
extends RefCounted

var loss_cell := LossCell.new()
var build := BuildState.new()
var stats: StatSheet:
	get: return build.stats
var runtime_counters: Dictionary = {}

func reset_all() -> void:
	build.set_starter(null)
	loss_cell.set_rank(0)
	loss_cell.reset_level()
	runtime_counters.clear()

func reset_level_transient() -> void:
	loss_cell.reset_level()
	runtime_counters.clear()

func apply_upgrade(def: UpgradeDefinition) -> void:
	build.apply_upgrade(def)
	loss_cell.set_rank(build.get_level("loss_cell"))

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
