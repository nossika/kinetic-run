class_name UpgradeEffects
extends RefCounted

static func icon_key_for(def: UpgradeDefinition) -> String:
	if def.id in ["ballast", "light_shell", "heavy_fall"]:
		return "stat_mass"
	if def.id in ["landing_wave", "impact_wave", "wave_lens", "elastic_skin", "wide_shell"]:
		return "stat_wave"
	if def.id in ["ring_bloom", "ring_trail", "air_steering", "loss_cell"]:
		return "stat_ring"
	return "stat_boost"


static func _clean_metric_and_value(def: UpgradeDefinition, before: BuildState, after: BuildState, eligible: bool) -> Dictionary:
	var a := before.get_level(def.id)
	var b := a + int(eligible)
	if not def.stat_key.is_empty():
		var k := def.stat_key
		var v0 := before.stats.get_stat(k)
		var v1 := after.stats.get_stat(k)
		var unit: String = {"mass": " kg", "radius": " m"}.get(k, "")
		var label: String = {"mass": "质量", "radius": "半径", "bounce": "弹性", "linear_damp": "阻尼", "air_gravity_scale": "空中重力", "air_control": "空中侧推"}.get(k, k)
		var cap := "（上限）" if eligible and absf((v1 - v0)) + 0.0001 < absf(def.increment) else ""
		return {"label": label, "value": "%.2f → %.2f%s%s" % [v0, v1, unit, cap]}
	if not def.event_name.is_empty():
		var old_ex := example_for(def, a, before.stats)
		var new_ex := example_for(def, b, after.stats)
		var label_map := {
			"landing_drive": "落地提速",
			"landing_wave": "落地冲量",
			"rebound_drive": "反弹提速",
			"impact_drive": "破障提速",
			"impact_wave": "破障冲量",
		}
		if new_ex.get("kind", "") == "wave":
			return {"label": label_map.get(def.id, def.title), "value": "%.1f → %.1f N·s" % [float(old_ex.get("impulse_ns", 0.0)), float(new_ex.get("impulse_ns", 0.0))]}
		return {"label": label_map.get(def.id, def.title), "value": "%.2f → %.2f m/s" % [float(old_ex.get("delta_v", 0.0)), float(new_ex.get("delta_v", 0.0))]}
	match def.id:
		"loss_cell":
			return {"label": "储能容量", "value": "%.0f → %.0f J" % [60.0 * float(a), 60.0 * float(b)]}
		"external_sail":
			return {"label": "场景借力", "value": "%.0f%% → %.0f%%" % [before.stats.get_stat("external_boost_mult") * 100.0, after.stats.get_stat("external_boost_mult") * 100.0]}
		"wave_lens":
			return {"label": "波范围", "value": "%.0f%% → %.0f%%" % [before.stats.get_stat("shockwave_radius_mult") * 100.0, after.stats.get_stat("shockwave_radius_mult") * 100.0]}
		"ring_bloom":
			return {"label": "额外星环", "value": "%d → %d" % [a, b]}
		"air_ignition":
			var dv0 := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(a))
			var dv1 := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(b))
			return {"label": "腾空提速", "value": "%.2f → %.2f m/s" % [dv0, dv1]}
		"ring_trail":
			var tr0 := 0.0 if a <= 0 else minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(a) * before.stats.get_stat("external_boost_mult"))
			var tr1 := minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(b) * after.stats.get_stat("external_boost_mult"))
			return {"label": "追击推进", "value": "%.2f → %.2f m/s" % [tr0, tr1]}
	return {"label": def.title, "value": "Lv.%d → Lv.%d" % [a, b]}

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
	if def.id == "air_ignition":
		return BalanceConfig.AIR_IGNITION_DELTA_V * float(rank) < BalanceConfig.MAX_STEP_BOOST - 0.000001
	if not def.stat_key.is_empty():
		return absf(clipped_increment(def, build.stats)) > 0.000001
	return true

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
	var clone := build.copy_state()
	var relative_parts: Array[String] = []
	if eligible:
		clone.apply_upgrade(def)
		for key in StatSheet.STAT_DEFS:
			var difference := clone.stats.get_stat(key) - build.stats.get_stat(key)
			if absf(difference) > 0.000001:
				deltas[key] = difference
				var before_value := build.stats.get_stat(key)
				var rel_str := "%+0.0f%%" % ((clone.stats.get_stat(key) / before_value - 1.0) * 100.0) if absf(before_value) > 0.000001 else "%+0.2f" % difference
				relative_parts.append(rel_str)
				var cap_note := "（已达上限）" if not def.stat_key.is_empty() and key == def.stat_key and absf(difference) + 0.0001 < absf(def.increment) else ""
				lines.append("%s：%.2f → %.2f  %s%s" % [stat_label(key), before_value, clone.stats.get_stat(key), rel_str, cap_note])
	var example := example_for(def, before + int(eligible), clone.stats)
	var comparisons := comparison_lines(def, build, clone)
	if lines.is_empty():
		if eligible and not comparisons.is_empty() and comparisons[0] != "实际收益取决于路线、接触和操作":
			lines.append(comparisons[0])
		else:
			lines.append(def.description)
	if relative_parts.is_empty() and eligible:
		var old_example := example_for(def, before, build.stats)
		for metric in ["delta_v", "impulse_ns", "radius"]:
			if old_example.has(metric) and example.has(metric) and float(old_example[metric]) > 0.000001:
				relative_parts.append("%+0.0f%%" % ((float(example[metric]) / float(old_example[metric]) - 1.0) * 100.0))
				break
		if relative_parts.is_empty() and def.id in ["loss_cell", "ring_bloom"]:
			if before == 0:
				relative_parts.append("新增")
			else:
				relative_parts.append("%+0.0f%%" % ((float(before + 1) / float(before) - 1.0) * 100.0))
		elif relative_parts.is_empty() and def.id == "air_ignition":
			var old_dv := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(before))
			var new_dv := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(before + 1))
			if old_dv <= 0.000001:
				relative_parts.append("新增")
			else:
				relative_parts.append("%+0.0f%%" % ((new_dv / old_dv - 1.0) * 100.0))
		elif relative_parts.is_empty() and def.id == "ring_trail":
			var old_trail := 0.0 if before <= 0 else minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(before) * build.stats.get_stat("external_boost_mult"))
			var new_trail := minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(before + 1) * clone.stats.get_stat("external_boost_mult"))
			if old_trail <= 0.000001:
				relative_parts.append("新增")
			else:
				relative_parts.append("%+0.0f%%" % ((new_trail / old_trail - 1.0) * 100.0))
		if relative_parts.is_empty() and not example.is_empty():
			relative_parts.append("新增")
	var short_cost := def.tradeoff
	var cut := short_cost.length()
	for separator in ["；", "。"]:
		var at := short_cost.find(separator)
		if at >= 0:
			cut = mini(cut, at)
	short_cost = short_cost.substr(0, cut).left(18)
	var history_lines: Array[String] = []
	for item in build.history:
		if item.id == def.id and not item.actual_stat_deltas.is_empty():
			for key in item.actual_stat_deltas:
				history_lines.append("%s 实际 %+0.2f" % [stat_label(key), float(item.actual_stat_deltas[key])])
	var relative_text := ", ".join(relative_parts)
	var badge_text := "NEW" if relative_text == "新增" else relative_text
	var clean := _clean_metric_and_value(def, build, clone, eligible)
	return {"id": def.id, "title": def.title, "level_before": before, "level_after": before + int(eligible),
		"eligible": eligible, "reason": reason, "actual_stat_deltas": deltas, "primary_lines": lines,
		"relative_text": relative_text, "badge_text": badge_text, "icon_key": icon_key_for(def),
		"metric_label": str(clean.label), "value_change_text": str(clean.value), "short_cost": short_cost,
		"tradeoff": def.tradeoff, "example": example, "capabilities": def.capabilities.duplicate(),
		"works_now": works_now(def, opportunities), "comparison_lines": comparisons, "history_lines": history_lines}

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
	var s := float(rank)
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

static func comparison_lines(def: UpgradeDefinition, before: BuildState, after: BuildState) -> Array[String]:
	var lines: Array[String] = []
	var a := before.get_level(def.id)
	var b := after.get_level(def.id)
	if def.stat_key == "mass":
		lines.append("示例 · 固定6N·s前推：%.2f → %.2f m/s" % [6.0 / before.stats.get_stat("mass"), 6.0 / after.stats.get_stat("mass")])
	elif not def.event_name.is_empty():
		var old := example_for(def, a, before.stats)
		var new := example_for(def, b, after.stats)
		if new.get("kind", "") == "wave":
			lines.append("示例 · 对外冲量 %.2f → %.2f N·s；范围 %.1fm" % [old.get("impulse_ns", 0.0), new.impulse_ns, new.radius])
		else:
			lines.append("示例 · 前向提速 %.2f → %.2f m/s" % [old.get("delta_v", 0.0), new.get("delta_v", 0.0)])
		lines.append({"land": "条件：落速8m/s，有效落地", "rebound": "条件：法线接近速度4m/s，有效反弹", "smash": "条件：冲撞速度10m/s，首次有效破障"}[def.event_name])
	elif def.id == "loss_cell":
		lines.append("容量 %.1f → %.1f J；碰撞损耗回收60%%" % [60.0 * float(a), 60.0 * float(b)])
		lines.append("仅合格目标首次接触尝试；坠落清空")
	elif def.id == "external_sail":
		lines.append("示例 · 2m/s星环推进：%.2f → %.2f m/s" % [2.0 * before.stats.get_stat("external_boost_mult"), 2.0 * after.stats.get_stat("external_boost_mult")])
	elif def.id == "wave_lens":
		for owned in before._definitions.values():
			if owned.capabilities.has("emits_wave"):
				var old := example_for(owned, before.get_level(owned.id), before.stats)
				var new := example_for(owned, after.get_level(owned.id), after.stats)
				lines.append("%s范围 %.2f → %.2f m（最多12m）" % [owned.title, old.radius, new.radius])
	elif def.id == "ring_bloom":
		lines.append("额外候选：%d → %d 个（每次50%%机会）" % [a, b])
		lines.append("每关最多3个额外环，不改变基础赛道")
	elif def.id == "air_ignition":
		var before_dv := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(a))
		var after_dv := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(b))
		lines.append("腾空%.2fs提速：%.2f → %.2f m/s" % [BalanceConfig.AIR_IGNITION_DELAY, before_dv, after_dv])
		lines.append("每次飞行一次；稳定落地后重置")
	elif def.id == "ring_trail":
		var before_boost := 0.0 if a <= 0 else minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(a) * before.stats.get_stat("external_boost_mult"))
		var after_boost := minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(b) * after.stats.get_stat("external_boost_mult"))
		lines.append("追击环推进：%.2f → %.2f m/s" % [before_boost, after_boost])
		lines.append("存在%.2fs，追击环不再生成新环" % BalanceConfig.TRAIL_LIFETIME)
	else:
		lines.append("实际收益取决于路线、接触和操作")
	return lines

static func build_summary(build: BuildState, limit: int = 18) -> String:
	var parts: Array[String] = []
	for id in build.levels:
		if parts.size() >= limit:
			parts.append("另%d项" % (build.levels.size() - limit))
			break
		var def: UpgradeDefinition = build._definitions[id]
		parts.append("%s Lv.%d" % [def.title, build.get_level(id)])
	return " · ".join(parts) if not parts.is_empty() else "初始球 · 尚未选择强化"
