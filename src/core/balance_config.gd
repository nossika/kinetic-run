class_name BalanceConfig
extends RefCounted

const RULE_VERSION := "endless-v1"
const ROUND_SECONDS := 30.0
const START_Z := -1.5
const MAX_SPEED := 85.0
const MAX_STEP_BOOST := 45.0
const MAX_DEBRIS_SPEED := 32.0
const MAX_WAVE_RADIUS := 12.0
const RING_BLOOM_CHANCE := 0.50
const AIR_IGNITION_DELAY := 0.80
const AIR_IGNITION_DELTA_V := 4.0
const TRAIL_LIFETIME := 2.50
const WINDOW_AHEAD := 240.0
const WINDOW_BEHIND := 80.0


static func length_for_level(level: int) -> float:
	var n := maxi(1, level)
	return 120.0 + 20.0 * (n - 1) if n <= 5 else 200.0 + 25.0 * (n - 5)
