class_name UpgradeCatalog
extends RefCounted

var _upgrades: Array[UpgradeDefinition] = []
var _by_id: Dictionary = {}

func _init() -> void:
	_physical("ballast", "配重块", "质量 +0.3kg", "固定冲量和风的加速变小；撞击更有力。", "mass", 0.3)
	_physical("light_shell", "轻质外壳", "质量 -0.2kg", "更易被撞偏，对外冲击变弱。", "mass", -0.2)
	_physical("elastic_skin", "高弹外皮", "弹性 +0.10", "更容易弹离地面路线。", "bounce", 0.1)
	_physical("wide_shell", "膨胀外壳", "半径 +0.04m，质量不变", "更易碰到障碍，迎风面积更大。", "radius", 0.04)
	_physical("heavy_fall", "下坠配重", "空中重力倍率 +0.20", "最高点和腾空时间减少。", "air_gravity_scale", 0.2)
	_physical("low_drag", "顺滑表皮", "普通阻尼 -0.04", "不免疫粘液，不额外产生推进。", "linear_damp", -0.04)
	_event("landing_drive", "落地折射", "落地下降速度 ×0.35×√等级转为前向提速", "需要有效落地。", "land")
	_event("landing_wave", "震地膜", "落地向外发波：0.50×质量×落速×√等级 N·s", "基础范围3m；推动障碍，不直接推自己。", "land", true)
	_event("rebound_drive", "反弹折射", "反弹法线速度 ×0.45×√等级转为前向提速", "需要有效反弹，擦边不会凭空增益。", "rebound")
	_event("impact_drive", "破障喷口", "有效破障获得 6×√等级 N·s 前向冲量", "同一目标只奖励一次；重球提速较少。", "smash")
	_event("impact_wave", "破障震波", "破障发波：(4+0.15×质量×碰前速度)×√等级 N·s", "基础范围2.5m；每个目标只奖励一次。", "smash", true)
	_add("loss_cell", "损耗电容", "收集接触平动能减少量的60%，容量60×√等级 J", "有效落地或反弹时释放；每目标一次尝试，坠落清空。")
	_add("external_sail", "借力帆", "场景有利外力 ×(1+0.15×√等级)", "只影响设施推进和顺风、上升风分量；不放大卡牌推进。")
	_add("wave_lens", "扩散膜", "卡牌波范围 ×(1+0.20×√等级)", "不增加中心冲量，最终半径最多12m。").requires_capability = "emits_wave"
	_physical("air_steering", "空中舵", "空中侧推系数 +0.10", "最高1.0，不产生前向推进。", "air_control", 0.1)
	_add("ring_bloom", "星环繁殖", "合法候选位置有50%概率多出现一个星环", "不改变基础赛道；可能本关没有新增环。").max_rank = 1
	_add("air_ignition", "滞空点火", "连续腾空0.8秒后，前向速度 +4m/s", "每次腾空一次；稳定落地才重置，救援不触发。").max_rank = 1
	_add("ring_trail", "追星尾迹", "穿过普通星环，在前方留下短暂追击环", "追击环存在2.5秒，且绝不再产生新环。").max_rank = 1

func _add(id: String, title: String, description: String, tradeoff: String) -> UpgradeDefinition:
	var def := UpgradeDefinition.new(id, title, description, tradeoff)
	_upgrades.append(def)
	_by_id[id] = def
	return def

func _physical(id: String, title: String, description: String, tradeoff: String, key: String, amount: float) -> void:
	var def := _add(id, title, description, tradeoff)
	def.stat_key = key
	def.increment = amount

func _event(id: String, title: String, description: String, tradeoff: String, event: String, wave: bool = false) -> void:
	var def := _add(id, title, description, tradeoff)
	def.event_name = event
	def.layer = "converter"
	if wave:
		def.capabilities.append("emits_wave")

func get_all_upgrades() -> Array[UpgradeDefinition]:
	return _upgrades.duplicate()

func get_upgrade(id: String) -> UpgradeDefinition:
	return _by_id.get(id)

func roll_draft_choices(rng: RandomNumberGenerator, count: int, build: BuildState, opportunities: Dictionary = {}) -> Array[UpgradeDefinition]:
	var pool: Array[UpgradeDefinition] = []
	var useful: Array[UpgradeDefinition] = []
	for def in _upgrades:
		if UpgradeEffects.is_eligible(def, build):
			pool.append(def)
			if UpgradeEffects.works_now(def, opportunities):
				useful.append(def)
	var chosen: Array[UpgradeDefinition] = []
	if count > 0 and not useful.is_empty():
		var guaranteed := useful[rng.randi_range(0, useful.size() - 1)]
		chosen.append(guaranteed)
		pool.erase(guaranteed)
	while chosen.size() < count and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		chosen.append(pool[index])
		pool.remove_at(index)
	for i in range(chosen.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := chosen[i]
		chosen[i] = chosen[j]
		chosen[j] = temp
	return chosen
