class_name UpgradeDefinition
extends RefCounted

var id := ""
var title := ""
var description := ""
var tradeoff := ""
var stat_key := ""
var increment := 0.0
var event_name := ""
var max_rank := 0
var capabilities: Array[String] = []
var requires_capability := ""
# Transitional presentation fields until the draft UI consumes UpgradePreview.
var rarity := "common"
var layer := "chassis"
var stackable: bool:
	get: return max_rank != 1

func _init(p_id: String = "", p_title: String = "", p_description: String = "", p_tradeoff: String = "") -> void:
	id = p_id
	title = p_title
	description = p_description
	tradeoff = p_tradeoff
