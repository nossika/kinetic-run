class_name BalanceConfig
extends RefCounted

const RULE_VERSION := "endless-v3"
const ROUND_SECONDS := 30.0
const START_Z := -1.5
const MAX_SPEED := 85.0
const MAX_STEP_BOOST := 45.0
const MAX_DEBRIS_SPEED := 32.0
const MAX_WAVE_RADIUS := 12.0
const CHAIN_TURN_WARNING := 0.25
const BURST_FUSE_DELAY := 0.65
const BURST_WAVE_RADIUS := 5.0
const BURST_WAVE_IMPULSE := 24.0
const RING_BLOOM_CHANCE := 0.50
const AIR_IGNITION_DELAY := 0.80
const AIR_IGNITION_DELTA_V := 4.0
const TRAIL_LIFETIME := 2.50
const WINDOW_AHEAD := 240.0
const WINDOW_BEHIND := 80.0


static func length_for_level(level: int) -> float:
	return 75.0 * float(maxi(1, level))
