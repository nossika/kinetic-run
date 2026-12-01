class_name RunTelemetry
extends RefCounted

const HISTORY_LIMIT := 100
const EVENT_LIMIT := 128
var history: Array[Dictionary] = []
var events: Array[Dictionary] = []
var current: Dictionary = {}
var _finished := false


func reset_run() -> void:
	history.clear()
	events.clear()
	current.clear()
	_finished = false


func begin_level(level: int, length_m: float) -> void:
	current = {"level": level, "length_m": length_m, "events": {}, "receipts": {}, "rule_version": BalanceConfig.RULE_VERSION}
	events.clear()
	_finished = false


func record_event(event_name: String, source_id: String) -> void:
	if _finished or current.is_empty():
		return
	current.events[event_name] = int(current.events.get(event_name, 0)) + 1
	events.append({"name": event_name, "source_id": source_id})
	if events.size() > EVENT_LIMIT:
		events.pop_front()


func record_receipt(receipt: Dictionary) -> void:
	if _finished or current.is_empty():
		return
	var source := String(receipt.get("source_id", "unknown"))
	var sums: Dictionary = current.receipts.get(source, {"requested_delta_v": 0.0, "applied_delta_v": 0.0,
		"clipped_delta_v": 0.0, "cap_hits": 0, "cancelled": 0})
	for key in ["requested_delta_v", "applied_delta_v", "clipped_delta_v"]:
		sums[key] += float(receipt.get(key, 0.0))
	sums.cap_hits += int(float(receipt.get("clipped_delta_v", 0.0)) > 0.000001)
	sums.cancelled += int(not String(receipt.get("cancelled_reason", "")).is_empty())
	current.receipts[source] = sums


func finish_level(completed: bool, elapsed_s: float, progress_m: float) -> Dictionary:
	if current.is_empty():
		return {}
	if not _finished:
		current.merge({"completed": completed, "elapsed_s": elapsed_s,
			"remaining_s": maxf(0.0, BalanceConfig.ROUND_SECONDS - elapsed_s),
			"falls": int(current.events.get("fall", 0)), "event_counts": current.events.duplicate(),
			"progress_m": clampf(progress_m, 0.0, float(current.length_m))})
		history.append(current.duplicate(true))
		if history.size() > HISTORY_LIMIT:
			history.pop_front()
		_finished = true
	return current.duplicate(true)
