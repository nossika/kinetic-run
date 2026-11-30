class_name UpgradeEffects
extends RefCounted

static func clipped_increment(def: UpgradeDefinition, stats: StatSheet) -> float:
	var current := stats.get_stat(def.stat_key)
	var bounds: Dictionary = StatSheet.STAT_DEFS[def.stat_key]
	return clampf(current + def.increment, bounds.min, bounds.max) - current

static func is_eligible(def: UpgradeDefinition, build: BuildState) -> bool:
	var rank := build.get_level(def.id)
	if def.max_rank > 0 and rank >= def.max_rank:
		return false
	if not def.requires_capability.is_empty() and not build.has_capability(def.requires_capability):
		return false
	if def.id == "wave_lens":
		var can_expand := false
		for owned in build._definitions.values():
			if owned.capabilities.has("emits_wave"):
				var example := example_for(owned, build.get_level(owned.id), build.stats)
				if float(example.get("radius", 12.0)) < BalanceConfig.MAX_WAVE_RADIUS - 0.000001:
					can_expand = true
		if not can_expand:
			return false
	if not def.stat_key.is_empty():
		return absf(clipped_increment(def, build.stats)) > 0.000001
	return sqrt(float(rank + 1)) > sqrt(float(rank))

static func works_now(def: UpgradeDefinition, opportunities: Dictionary) -> bool:
	if def.id in ["heavy_fall", "air_steering"]:
		return bool(opportunities.get("air", false))
	if not def.stat_key.is_empty():
		return true
	var opportunity := def.event_name
	if def.id in ["ring_bloom", "ring_trail"]:
		opportunity = "ring"
	elif def.id == "air_ignition":
		opportunity = "air"
	elif def.id == "external_sail":
		opportunity = "boost"
	elif def.id == "loss_cell":
		return bool(opportunities.get("smash", false)) and (bool(opportunities.get("land", false)) or bool(opportunities.get("rebound", false)))
	return bool(opportunities.get(opportunity, false))

static func preview(def: UpgradeDefinition, build: BuildState, opportunities: Dictionary) -> Dictionary:
	var before := build.get_level(def.id)
	var eligible := is_eligible(def, build)
	var deltas := {}
	var lines: Array[String] = []
	var reason := "" if eligible else ("需要发波能力" if not def.requires_capability.is_empty() and not build.has_capability(def.requires_capability) else "已达当前上限")
	if eligible:
		var clone := build.copy_state()
		clone.apply_upgrade(def)
		for key in StatSheet.STAT_DEFS:
			var difference := clone.stats.get_stat(key) - build.stats.get_stat(key)
			if absf(difference) > 0.000001:
				deltas[key] = difference
				lines.append("%s：%.2f → %.2f" % [stat_label(key), build.stats.get_stat(key), clone.stats.get_stat(key)])
	if lines.is_empty():
		lines.append(def.description)
	var example := example_for(def, before + 1, build.stats)
	return {"id": def.id, "title": def.title, "level_before": before, "level_after": before + int(eligible),
		"eligible": eligible, "reason": reason, "actual_stat_deltas": deltas, "primary_lines": lines,
		"tradeoff": def.tradeoff, "example": example, "capabilities": def.capabilities.duplicate(),
		"works_now": works_now(def, opportunities)}

static func stat_label(key: String) -> String:
	return {"mass": "质量 kg", "radius": "半径 m", "bounce": "弹性", "linear_damp": "阻尼",
		"air_gravity_scale": "空中重力", "air_control": "空中侧推", "external_boost_mult": "场景借力",
		"shockwave_radius_mult": "波范围"}.get(key, key)

static func example_for(def: UpgradeDefinition, rank: int, stats: StatSheet) -> Dictionary:
	var ctx := PhysicsEventContext.create(10.0, 0.0, 0.0, stats.get_stat("mass"), 8.0)
	ctx.normal_speed = 4.0
	ctx.event_name = def.event_name
	var effects := evaluate_event(def, rank, ctx, stats)
	if effects.is_empty():
		return {}
	var effect: Dictionary = effects[0]
	return {"assumption": "示例：落速8m/s，反弹法线速度4m/s，冲撞速度10m/s",
		"impulse_ns": effect.impulse_ns, "delta_v": effect.impulse_ns / ctx.mass, "radius": effect.radius, "kind": effect.kind}

static func evaluate_event(def: UpgradeDefinition, rank: int, ctx: PhysicsEventContext, stats: StatSheet) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if rank <= 0 or def.event_name != ctx.event_name:
		return result
	var s := sqrt(float(rank))
	var impulse := 0.0
	var radius := 0.0
	match def.id:
		"landing_drive": impulse = 0.35 * ctx.mass * ctx.vertical_impact * s
		"landing_wave":
			impulse = 0.50 * ctx.mass * ctx.vertical_impact * s
			radius = 3.0
		"rebound_drive": impulse = 0.45 * ctx.mass * ctx.normal_speed * s
		"impact_drive": impulse = 6.0 * s
		"impact_wave":
			impulse = (4.0 + 0.15 * ctx.mass * ctx.speed) * s
			radius = 2.5
	if impulse <= 0.0:
		return result
	result.append({"kind": "wave" if radius > 0.0 else "forward", "source_id": def.id,
		"root_event_id": ctx.root_event_id, "entity_id": ctx.entity_id, "impulse_ns": impulse,
		"position": ctx.world_pos, "radius": minf(BalanceConfig.MAX_WAVE_RADIUS, radius * stats.get_stat("shockwave_radius_mult")), "event_context": ctx})
	return result
