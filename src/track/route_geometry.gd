class_name RouteGeometry
extends RefCounted

const FORK_LENGTH := 32.0
const ENTRY_LENGTH := 5.0
const MERGE_OFFSET := 27.0
const HALF_DECK := 6.25
const MIN_FLIGHT_HEIGHT := 1.0
const MAX_FLIGHT_HEIGHT := 6.0


static func fixed_fork(entry_z: float, length_m: float = FORK_LENGTH) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for side in [-1, 1]:
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		var arc := 0.0
		for i in range(23):
			var t := float(i) / 22.0
			var bend := sin(PI * t)
			var half_center := HALF_DECK * 0.5 + (0.95 if side < 0 else 0.74) * bend
			var point := Vector3(side * half_center, 0.0, entry_z - lerpf(ENTRY_LENGTH, MERGE_OFFSET, t) * length_m / FORK_LENGTH)
			if i > 0:
				arc += points[-1].distance_to(point)
			points.append(point)
			widths.append(2.0 * (HALF_DECK - half_center))
		result.append({"id": "left" if side < 0 else "right", "points": points, "widths": widths, "arc_length": arc})
	return result


static func sample(branch: Dictionary, distance_m: float) -> Transform3D:
	var points: PackedVector3Array = branch.get("points", PackedVector3Array())
	if points.is_empty():
		return Transform3D.IDENTITY
	var remaining := maxf(0.0, distance_m)
	for i in range(points.size() - 1):
		var line := points[i + 1] - points[i]
		var length_m := line.length()
		if length_m <= 0.000001:
			continue
		if remaining <= length_m or i == points.size() - 2:
			return Transform3D(Basis.looking_at(line), points[i].lerp(points[i + 1], minf(1.0, remaining / length_m)))
		remaining -= length_m
	return Transform3D(Basis.IDENTITY, points[-1])


static func branch_section(branch: Dictionary, z: float) -> Dictionary:
	var points: PackedVector3Array = branch.points
	var widths: PackedFloat32Array = branch.widths
	for i in range(points.size() - 1):
		if z <= points[i].z and z >= points[i + 1].z:
			var t := inverse_lerp(points[i].z, points[i + 1].z, z)
			return {"center": points[i].lerp(points[i + 1], t), "width": lerpf(widths[i], widths[i + 1], t)}
	return {}


static func contains_flight(local_pos: Vector3, record: Dictionary) -> bool:
	var branches: Array = record.get("branches", [])
	if branches.is_empty() or local_pos.z > float(record.entry_z) or local_pos.z < float(record.exit_z):
		return false
	var left := INF
	var right := -INF
	var floor_y := INF
	for branch in branches:
		var section := branch_section(branch, local_pos.z)
		if section.is_empty():
			continue
		left = minf(left, section.center.x - 0.5 * section.width)
		right = maxf(right, section.center.x + 0.5 * section.width)
		floor_y = minf(floor_y, section.center.y)
	# Entry and merge are full-width platforms; between them the airspace spans both decks.
	if is_inf(floor_y):
		left = -HALF_DECK
		right = HALF_DECK
		floor_y = 0.0
	return local_pos.x >= left and local_pos.x <= right \
		and local_pos.y >= floor_y + MIN_FLIGHT_HEIGHT and local_pos.y <= floor_y + MAX_FLIGHT_HEIGHT


static func deck_touchdown(center: Vector3, velocity: Vector3, acceleration: Vector3, radius: float) -> Dictionary:
	# The fixed ribbons and merge share track-local y = 0.
	var height := center.y - radius
	if height < 0.0 or acceleration.y >= -0.0001:
		return {}
	var discriminant := velocity.y * velocity.y - 2.0 * acceleration.y * height
	var time := (-velocity.y - sqrt(discriminant)) / acceleration.y
	return {"time": time, "center": center + velocity * time + acceleration * (0.5 * time * time)}
