class_name BalanceSample
extends RefCounted

static func make_record(report: Dictionary, level: int, card_count: int, mode: String, policy: String) -> Dictionary:
	var result := report.duplicate(true)
	result.merge({"completed": bool(report.get("completed", false)), "elapsed_s": float(report.get("elapsed_s", 30.0)),
		"level": level, "card_count": card_count, "mode": mode, "policy": policy,
		"legal_card_count": mode != "run" or card_count == level - 1,
		"engine": Engine.get_version_info().string, "rule_version": BalanceConfig.RULE_VERSION}, true)
	return result
