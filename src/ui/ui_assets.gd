class_name UiAssets
extends RefCounted

const PATHS: Dictionary = {
	"palm_push_right": "res://assets/ui/palm_push_right.png",
	"timer": "res://assets/ui/icon_timer.png",
	"speed": "res://assets/ui/icon_speed.png",
	"flag_finish": "res://assets/ui/icon_flag_finish.png",
	"track_start": "res://assets/ui/icon_track_start.png",
	"ball_marker": "res://assets/ui/icon_ball_marker.png",
	"next_track": "res://assets/ui/icon_next_track.png",
	"energy_cell": "res://assets/ui/icon_energy_cell.png",
	"stat_mass": "res://assets/ui/icon_stat_mass.png",
	"stat_boost": "res://assets/ui/icon_stat_boost.png",
	"stat_wave": "res://assets/ui/icon_stat_wave.png",
	"stat_ring": "res://assets/ui/icon_stat_ring.png",
}

static var _cache: Dictionary = {}


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func get_icon(key: String) -> Texture2D:
	if is_headless() or not PATHS.has(key):
		return null
	if _cache.has(key):
		return _cache[key] as Texture2D
	var tex := load(str(PATHS[key])) as Texture2D
	_cache[key] = tex
	return tex
