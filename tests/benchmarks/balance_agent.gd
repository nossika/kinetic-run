class_name BalanceAgent
extends RefCounted

# Inputs contain only local position/velocity and geometry visible ahead.
func choose_axis(observation: Dictionary) -> float:
	var pos: Vector3 = observation.get("position", Vector3.ZERO)
	var velocity: Vector3 = observation.get("velocity", Vector3.ZERO)
	var target_x := 0.0
	for section in observation.get("visible_sections", []):
		var distance: float = pos.z - float(section.entry_z)
		var approach := 22.0 if String(section.type) == "NarrowBridge" else 10.0
		if distance > approach or pos.z < float(section.exit_z) - 1.0:
			continue
		match String(section.type):
			"RampGap": target_x = 4.8
			"SplitPath": target_x = 3.8
			"NarrowBridge": target_x = 0.0
		if String(section.type) in ["RampGap", "SplitPath", "NarrowBridge"]:
			break
	for obstacle in observation.get("visible_obstacles", []):
		var ahead: float = pos.z - obstacle.position.z
		if obstacle.kind == "bumper" and absf(target_x - obstacle.position.x) < 1.5 and ahead > -2.5 and ahead < maxf(7.0, -velocity.z * 0.9):
			target_x = 1.5 if obstacle.position.x <= 0.0 else -1.5
			for other in observation.get("visible_obstacles", []):
				if other.kind == "heavy" and absf(other.position.z - obstacle.position.z) < 5.0:
					target_x = -1.5 if other.position.x > 0.0 else 1.5
	for obstacle in observation.get("visible_obstacles", []):
		var ahead: float = pos.z - obstacle.position.z
		if obstacle.kind == "headwind" and ahead > -7.0 and ahead < maxf(14.0, -velocity.z * 1.1):
			target_x = -3.8 if obstacle.position.x > 0 else 3.8
	var effort := (target_x - pos.x) * 4.0 - velocity.x * 2.2
	return signf(effort) if absf(effort) > 0.5 else 0.0

func choose_upgrade(previews: Array[Dictionary], policy: String, rng: RandomNumberGenerator) -> int:
	if previews.is_empty():
		return -1
	if policy == "random":
		return rng.randi_range(0, previews.size() - 1)
	var priorities: Array = ["low_drag", "impact_drive", "external_sail", "light_shell"] if policy == "repeat" else ["impact_wave", "impact_drive", "landing_wave", "landing_drive", "elastic_skin", "ring_bloom", "ring_trail", "air_ignition", "loss_cell", "external_sail", "light_shell", "low_drag"]
	var best := 0
	var best_score := -INF
	for i in range(previews.size()):
		var preview: Dictionary = previews[i]
		var index := priorities.find(preview.id)
		var score := 100.0 - float(index) if index >= 0 else 0.0
		if policy == "repeat":
			score += float(preview.level_before) * 20.0
		if score > best_score:
			best_score = score
			best = i
	return best

static func interaction_cases() -> Dictionary:
	return {
		"mass_A": ["ballast", "ballast", "ballast", "ballast"],
		"drive_B": ["impact_drive", "impact_drive", "impact_drive", "impact_drive"],
		"mass_drive_AB": ["ballast", "ballast", "impact_drive", "impact_drive"],
		"bounce_A": ["elastic_skin", "elastic_skin", "elastic_skin", "elastic_skin"],
		"landing_B": ["landing_drive", "landing_drive", "landing_drive", "landing_drive"],
		"bounce_landing_AB": ["elastic_skin", "elastic_skin", "landing_drive", "landing_drive"],
		"wave_A": ["impact_wave", "impact_wave", "impact_wave", "impact_wave"],
		"wave_drive_AB": ["impact_wave", "impact_wave", "impact_drive", "impact_drive"],
		"rings_ABC": ["ring_bloom", "ring_trail", "air_ignition"],
		"rings_control": ["external_sail", "external_sail", "external_sail"]}
