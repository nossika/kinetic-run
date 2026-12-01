# Early Track Pacing & Cluster Density (`endless-v2`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Shorten the baseline track length curve (`75→155m` across Levels 1–5, `+25m/level` thereafter), replace `100m` sparse track segments with `64m` zero-dead-zone segments, unlock joyful smash/jump/ring interactions starting in Level 1 while deferring harsh hazards to Levels 3–4, and upgrade isolated obstacles into chainable crate pairs and bowling-pin clusters.

**Architecture:** `BalanceConfig` bumps `RULE_VERSION` to `"endless-v2"` and defines the shifted piecewise linear distance curve. `LevelPlan` switches to `64.0m` 3-slot random-access segments (`role 0` vertical/launch chunk + `role 1` encounter/route chunk + `role 2` seam/sprint `SafeStraight`) so two functional chunks (`50–62m`) always fit without truncation while preserving `O(1)` streaming lookup and level-invariant full-segment quotas from Level 4+. `TrackPopulation` places 2/3-pin clusters (`~1.04–1.11m` spacing) and chainable crate/barrel groups (`~2.05–2.08m` spacing, inside `2.5m` `impact_wave` / `3.0m` `landing_wave` radii and above `1.90m` rigidbody clearance) on flat terrain slabs while keeping a clear navigable lane and `< 100` active entities in the `320m` streaming window.

**Tech Stack:** Godot 4.6.2 (Jolt Physics 3D), GDScript, headless test runner (`./scripts/test.sh`), headless balance benchmark runner (`./scripts/benchmark.sh`, `scripts/summarize-balance.py`).

## Global Constraints

- `BalanceConfig.RULE_VERSION` MUST be `"endless-v2"`; `ROUND_SECONDS` stays `30.0` with zero timer extensions.
- Track length formula MUST be `75.0 + 20.0 * (n - 1)` for `1 <= n <= 5` (`75, 95, 115, 135, 155m`) and `155.0 + 25.0 * (n - 5)` for `n > 5`.
- Existing 3D geometry in `src/track/track_chunk_base.gd` (`StraightWide=26`, `WaveHills=30`, `NarrowBridge=24`, `SplitPath=32`, `RampGap=28`, `PinballAlley=26`, `FunnelGauntlet=30`) MUST NOT be resized.
- Every spawned entity MUST stay within `[record.exit_z + 1.50, record.entry_z - 1.50]` and `[finish_z + 1.40, BalanceConfig.START_Z - 1.40]`.
- Co-planar `WoodenPin` pairs MUST keep XZ distance `>= 0.92m`; co-planar non-pin `RigidBody3D` pairs (including pin-to-crate/barrel/heavy) MUST keep XZ distance `>= 1.90m`.
- Ground rigidbodies on `WaveHills` MUST sit only on flat `y = 0.0` slabs (`z ∈ [-16.0, -14.0]` valley or `z ≈ -28.0` exit apron), never on sloped/crest segments (`-3..-13.5` or `-16.5..-27.0`), so unhit obstacles remain stationary (`< 0.15m` drift on `-11°` track).
- Streaming window (`WINDOW_AHEAD = 240.0`, `WINDOW_BEHIND = 80.0`) MUST keep `active_chunks.size() < 20` on startup (`< 22` moving) and `active_entities.size() < 100` at all progress offsets up to Level `1,000,000`.
- Any new Chinese characters added to `src/` MUST exist in `assets/fonts/noto_sans_sc_ui.ttf` (verified by `tests/test_balance_contract.gd`).

---

### Task 1: Update Length Curve, Rule Version, and `64m` `LevelPlan` Addressing

**Files:**
- Modify: `src/core/balance_config.gd:1-22`
- Modify: `src/track/level_plan.gd:1-95`
- Modify: `tests/test_core_stats.gd:66-85`
- Modify: `tests/test_endless_rules.gd:1-15`
- Modify: `tests/test_level_plan.gd:1-50`

**Interfaces:**
- Consumes: `RunState.derive_track_seed(run_seed: int, level: int) -> int`, `RunState._splitmix32(x: int) -> int`, `TrackPopulation.plan_slots(record: Dictionary, level: int, segment: int, role: int, rng: RandomNumberGenerator) -> Array[Dictionary]`
- Produces:
  - `BalanceConfig.RULE_VERSION == "endless-v2"`
  - `BalanceConfig.length_for_level(level: int) -> float` (`75, 95, 115, 135, 155, 180...`)
  - `LevelPlan.SEGMENT_LENGTH == 64.0`, `LevelPlan.SLOTS_PER_SEGMENT == 3`
  - `LevelPlan.chunk_at(index: int) -> Dictionary` (`segment = index / 3`, `slot = index % 3`)
  - `LevelPlan.records_in_range(from_m: float, to_m: float) -> Array[Dictionary]`
  - `LevelPlan.get_opportunities() -> Dictionary` (`land/rebound/smash/boost/ring/air == true` from L1, `wind == (level >= 2)`)

- [ ] **Step 1: Update unit tests in `test_core_stats.gd`, `test_endless_rules.gd`, and `test_level_plan.gd` to expect the new curve and `64m` plan structure**

Update `tests/test_core_stats.gd` lines 72–74:

```gdscript
	assert_approx(run_script.target_length_for_level(1), 75.0, 0.01, "Level 1 length is 75m")
	assert_approx(run_script.target_length_for_level(5), 155.0, 0.01, "Level 5 length is 155m")
	assert_approx(run_script.target_length_for_level(10), 280.0, 0.01, "Level 10 length is 280m")
```

Update `tests/test_endless_rules.gd` line 4:

```gdscript
	for pair in [[1, 75.0], [5, 155.0], [10, 280.0], [50, 1280.0]]:
		assert_approx(RunState.target_length_for_level(pair[0]), pair[1], 0.001, "Endless length curve")
```

Replace `tests/test_level_plan.gd` with the `64m` segment & opportunity contract checks:

```gdscript
extends TestBase

func run() -> void:
	var script = load("res://src/track/level_plan.gd")
	assert_true(script != null, "Lazy level plan exists")
	if script == null:
		return
	assert_eq(BalanceConfig.RULE_VERSION, "endless-v2", "Rule version bumped to endless-v2")
	for seed_value in range(1, 101):
		for level in range(1, 11):
			var plan = script.create(level, seed_value)
			var records: Array = plan.records_in_range(0.0, plan.total_length)
			var cursor := -1.5
			for record in records:
				assert_approx(record.entry_z, cursor, 0.001, "Continuous seams")
				cursor = record.exit_z
				if record.type != "SafeStraight":
					assert_approx(record.length, script.LENGTHS[record.type], 0.001, "Functional chunk never truncated")
				assert_eq(plan.chunk_at(record.index), record, "Index lookup independent of visit order")
			assert_approx(-1.5 - cursor, BalanceConfig.length_for_level(level), 0.001, "Exact playable distance")
			assert_approx(plan.finish_z, cursor, 0.001)
			if level == 1:
				var l1_types := [records[0].type, records[1].type]
				assert_true(l1_types.has("StraightWide") and l1_types.has("WaveHills"), "Level 1 opens with StraightWide + WaveHills")
	var l1_opp: Dictionary = script.create(1, 888).get_opportunities()
	assert_true(l1_opp.land and l1_opp.rebound and l1_opp.smash and l1_opp.boost and l1_opp.ring and l1_opp.air, "Level 1 provides core action opportunities")
	assert_false(l1_opp.wind, "Level 1 omits wind")
	var l2_opp: Dictionary = script.create(2, 888).get_opportunities()
	for key in ["land", "rebound", "smash", "boost", "ring", "air", "wind"]:
		assert_true(bool(l2_opp.get(key, false)), "Level 2 unlocks all 7 draft opportunity tags: " + key)
	var near_plan = script.create(6, 888)
	var long_plan = script.create(50, 888)
	for segment in range(2):
		var seg_start := segment * 64.0
		var seg_end := (segment + 1) * 64.0 - 0.001
		var near_records: Array = near_plan.records_in_range(seg_start, seg_end)
		var long_records: Array = long_plan.records_in_range(seg_start, seg_end)
		assert_eq(_counts(near_records), _counts(long_records), "Per-64m resource budgets independent of level")
	var remote = script.create(1000000, 7)
	var last: Dictionary = remote.chunk_at(500000)
	remote.chunk_at(0)
	assert_eq(last, remote.chunk_at(500000), "Distant address is stable")

func _counts(records: Array) -> Dictionary:
	var result := {}
	for record in records:
		result["launch"] = int(result.get("launch", 0)) + (2 if record.type == "WaveHills" else (1 if record.type == "RampGap" else 0))
		for slot in record.slots:
			if slot.kind == "spring":
				result["launch"] = int(result.get("launch", 0)) + 1
				continue
			result[slot.kind] = int(result.get(slot.kind, 0)) + 1
	return result
```

- [ ] **Step 2: Run the three suites to confirm they fail against the old `120m` / `100m` code**

Run:
```bash
./scripts/test.sh --suite=test_core_stats
./scripts/test.sh --suite=test_endless_rules
./scripts/test.sh --suite=test_level_plan
```
Expected: FAIL on `Level 1 length is 75m`, `Endless length curve`, and `Rule version bumped to endless-v2`.

- [ ] **Step 3: Implement `BalanceConfig` curve and `LevelPlan` `64m` 3-slot planner**

Update `src/core/balance_config.gd`:

```gdscript
class_name BalanceConfig
extends RefCounted

const RULE_VERSION := "endless-v2"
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
	return 75.0 + 20.0 * (n - 1) if n <= 5 else 155.0 + 25.0 * (n - 5)
```

Update `src/track/level_plan.gd`:

```gdscript
class_name LevelPlan
extends RefCounted

const SEGMENT_LENGTH := 64.0
const SLOTS_PER_SEGMENT := 3
const LENGTHS := {"StraightWide": 26.0, "WaveHills": 30.0, "NarrowBridge": 24.0,
	"SplitPath": 32.0, "RampGap": 28.0, "PinballAlley": 26.0, "FunnelGauntlet": 30.0}
var level: int
var run_seed: int
var total_length: float
var start_z := BalanceConfig.START_Z
var finish_z: float

static func create(p_level: int, p_seed: int) -> LevelPlan:
	var plan := LevelPlan.new()
	plan.level = maxi(1, p_level)
	plan.run_seed = p_seed
	plan.total_length = BalanceConfig.length_for_level(plan.level)
	plan.finish_z = plan.start_z - plan.total_length
	return plan

# Three addressable slots per 64m segment. No prefix walk or unbounded cache.
func chunk_at(index: int) -> Dictionary:
	if index < 0:
		return {}
	@warning_ignore("integer_division")
	var records := _segment(index / SLOTS_PER_SEGMENT)
	var slot := index % SLOTS_PER_SEGMENT
	return records[slot] if slot < records.size() else {}

func records_in_range(from_m: float, to_m: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var first := maxi(0, int(floor(from_m / SEGMENT_LENGTH)))
	var last := mini(int(ceil(total_length / SEGMENT_LENGTH)) - 1, int(floor(to_m / SEGMENT_LENGTH)))
	for segment in range(first, last + 1):
		for record in _segment(segment):
			if record.to_m > from_m and record.from_m <= to_m:
				result.append(record)
	return result

func _segment(segment: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var begin := float(segment) * SEGMENT_LENGTH
	var end := minf(total_length, begin + SEGMENT_LENGTH)
	if begin >= end:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = RunState._splitmix32(RunState.derive_track_seed(run_seed, level) ^ (segment * 73856093) ^ BalanceConfig.RULE_VERSION.hash())
	var types := _roll_segment_types(segment, rng)
	var is_partial_tail := end < begin + SEGMENT_LENGTH
	var cursor := begin
	for role in range(2):
		var kind := types[role]
		var length_m: float = LENGTHS[kind]
		if cursor + length_m > end:
			if is_partial_tail and end - cursor >= 26.0:
				kind = "PinballAlley" if (level >= 2 and role == 1) else "StraightWide"
				length_m = LENGTHS[kind]
			else:
				break
		var record := _record(segment * SLOTS_PER_SEGMENT + role, kind, cursor, length_m)
		record.slots = TrackPopulation.plan_slots(record, level, segment, role, rng)
		result.append(record)
		cursor += length_m
	if end > cursor:
		var tail_record := _record(segment * SLOTS_PER_SEGMENT + result.size(), "SafeStraight", cursor, end - cursor)
		if is_equal_approx(end, total_length) and tail_record.length >= 10.0:
			tail_record.slots = TrackPopulation.plan_slots(tail_record, level, segment, 2, rng)
		result.append(tail_record)
	return result

func _roll_segment_types(segment: int, rng: RandomNumberGenerator) -> Array[String]:
	if level == 1:
		var first := ["StraightWide", "WaveHills"][rng.randi_range(0, 1)]
		var second := "WaveHills" if first == "StraightWide" else "StraightWide"
		return [first, second]
	var role0 := ["StraightWide", "WaveHills", "RampGap"][rng.randi_range(0, 2)]
	var role1 := "StraightWide"
	if level == 2:
		role1 = ["StraightWide", "PinballAlley"][rng.randi_range(0, 1)]
	elif level == 3:
		role1 = ["StraightWide", "PinballAlley", "FunnelGauntlet", "SplitPath"][rng.randi_range(0, 3)]
	else:
		role1 = ["StraightWide", "PinballAlley", "FunnelGauntlet", "SplitPath", "NarrowBridge"][rng.randi_range(0, 4)]
		if role1 == "NarrowBridge" and segment % 3 != 1:
			role1 = "StraightWide"
	return [role0, role1]

func _record(index: int, kind: String, progress: float, length_m: float) -> Dictionary:
	return {"index": index, "id": "%s:%s:%s:%s" % [BalanceConfig.RULE_VERSION, run_seed, level, index],
		"type": kind, "length": length_m, "from_m": progress, "to_m": progress + length_m,
		"entry_z": start_z - progress, "exit_z": start_z - progress - length_m, "slots": []}

func get_opportunities() -> Dictionary:
	# Capability guarantees from the progression template, not a scan of an infinite plan.
	return {"land": true, "rebound": true, "smash": true,
		"boost": true, "ring": true, "air": true, "wind": level >= 2}

func extra_ring_slots(chunk_index: int) -> Array[Dictionary]:
	var record := chunk_at(chunk_index)
	var slots: Array[Dictionary] = []
	if record.is_empty():
		return slots
	var rng := RandomNumberGenerator.new()
	rng.seed = RunState._splitmix32(RunState.derive_track_seed(run_seed, level) ^ (chunk_index * 83492791) ^ "ring_bloom".hash())
	for base in record.slots:
		if base.kind != "ring":
			continue
		var pos: Vector3 = base.position + Vector3(0, 0.6, -4.0)
		if record.type == "RampGap":
			pos.z = record.entry_z - 11.0
		slots.append({"id": record.id + ":bloom", "position": pos, "roll": rng.randf(), "chunk_index": chunk_index})
	return slots
```

- [ ] **Step 4: Run the three suites to verify they pass**

Run:
```bash
./scripts/test.sh --suite=test_core_stats
./scripts/test.sh --suite=test_endless_rules
./scripts/test.sh --suite=test_level_plan
```
Expected: PASS (`0 failed` in all three suites).

- [ ] **Step 5: Commit Task 1**

```bash
git add src/core/balance_config.gd src/track/level_plan.gd tests/test_core_stats.gd tests/test_endless_rules.gd tests/test_level_plan.gd
git commit -m "feat: shorten baseline track curve and switch LevelPlan to 64m segments"
```

---

### Task 2: Implement Clustered & Chainable `TrackPopulation` and Update Generator/Contract Tests

**Files:**
- Modify: `src/track/track_population.gd:1-70`
- Modify: `tests/test_level_plan.gd:20-55`
- Modify: `tests/test_track_generator.gd:60-105`
- Modify: `tests/test_balance_contract.gd:70-85`

**Interfaces:**
- Consumes: `LevelPlan` record dictionary (`id`, `index`, `type`, `length`, `entry_z`, `exit_z`), `TrackEntityFactory` static constructors
- Produces: `TrackPopulation.plan_slots(record: Dictionary, level: int, segment: int, role: int, rng: RandomNumberGenerator) -> Array[Dictionary]` with:
  - Role 0 (`7` entities): `1 boost` + `1 spring` + `1 ring` + `4` landing breakables (`3-pin cluster + 1 light crate` on `StraightWide`/`RampGap`, or `2-pin pair + 2-crate valley pair` on `WaveHills`)
  - Role 1 (`6–9` entities depending on L1–L4+ progression and chunk geometry): pin clusters (`1.04–1.11m` spacing), chainable crate pairs (`2.05–2.08m` spacing), companion barrel at `L3+` (`2.05m` from crate pair), optional side bumper (`|x| >= 4.3m`) & `22N` wind at `L2+`, bypassable `ShieldBrute` & odd-segment slime at `L4+`, and safe bridge layout on `NarrowBridge`
  - Role 2 (`SafeStraight` sprint tail when `length >= 10.0m`): `1 boost` + `3-pin cluster` (+ `2-crate pair` when `length >= 18.0m`)

- [ ] **Step 1: Add failing assertions for L1 richness, L1 `WaveHills` unlock, sprint tail population, and chainable crate/pin clusters**

In `tests/test_level_plan.gd`, add assertions inside `run()` right before `var remote = ...`:

```gdscript
	var l1_plan = script.create(1, 888)
	var l1_records: Array = l1_plan.records_in_range(0.0, l1_plan.total_length)
	var l1_counts := _counts(l1_records)
	assert_gt(float(l1_counts.get("light", 0)), 10.0, "Level 1 spawns abundant smashable pins and crates")
	assert_gt(float(l1_counts.get("boost", 0)), 2.0, "Level 1 includes opening, mid, and sprint boost pads")
	assert_gt(float(l1_counts.get("ring", 0)), 0.0, "Level 1 includes aerial bonus ring")
	assert_gt(float(l1_records[-1].slots.size()), 0.0, "Level 1 sprint tail is populated")
	for level in [1, 2, 3, 4, 5, 6, 50]:
		var snapshot = script.create(level, 888)
		print("PLAN SNAPSHOT L%d length=%s counts=%s" % [level, snapshot.total_length, _counts(snapshot.records_in_range(0.0, snapshot.total_length))])
```

In `tests/test_track_generator.gd`, update `_test_chunk_variety_and_funnel_level_gate()` (lines 73–99) so Level 1 expects `StraightWide` + `WaveHills` while gating `FunnelGauntlet` (`L3+`) and `NarrowBridge` (`L4+`), and Level 5 across seeded tracks still covers all 7 chunk types:

```gdscript
	# Level 1 opens immediately with StraightWide + WaveHills, while gating tight/hazard chunks.
	var seen_lvl1_types: Dictionary = {}
	for s in range(1, 18):
		var info_early: Dictionary = gen.generate_track(1, s * 77)
		for ch in info_early["chunks"]:
			seen_lvl1_types[ch.chunk_type] = true
			assert_true(ch.chunk_type != "FunnelGauntlet", "FunnelGauntlet is gated until Level 3+")
			assert_true(ch.chunk_type != "NarrowBridge", "NarrowBridge is gated until Level 4+")
	assert_true(seen_lvl1_types.has("WaveHills"), "WaveHills is available right from Level 1")

	# Across seeded Level 5 tracks, all 7 chunk types appear
	var seen_types: Dictionary = {}
	for s in range(1, 30):
		var info_mid: Dictionary = gen.generate_track(5, s * 131)
		for ch in info_mid["chunks"]:
			seen_types[ch.chunk_type] = true

	for expected_type in [
		"StraightWide",
		"NarrowBridge",
		"SplitPath",
		"RampGap",
		"PinballAlley",
		"WaveHills",
		"FunnelGauntlet"
	]:
		assert_true(seen_types.has(expected_type), "Chunk type '%s' spawns by Level 5" % expected_type)
```

In `tests/test_balance_contract.gd`, update `_test_beginner_corridor()` to verify both the side bumper corridor on `155m` Level 5 AND the presence of wave-chainable obstacle pairs (`1.90m <= d <= 2.45m`):

```gdscript
func _test_beginner_corridor() -> void:
	var found_chain_pair := false
	for record in LevelPlan.create(5, 1001).records_in_range(0, 155):
		var chainables: Array[Vector2] = []
		for slot in record.slots:
			if slot.kind == "bumper":
				assert_true(absf(slot.position.x) >= 4.0, "Optional bumper leaves a generous central route")
			if slot.kind in ["light", "medium", "barrel"] and slot.variant != "pin":
				chainables.append(Vector2(slot.position.x, slot.position.z))
		for i in range(chainables.size()):
			for j in range(i + 1, chainables.size()):
				var d := chainables[i].distance_to(chainables[j])
				if d >= 1.90 and d <= 2.45:
					found_chain_pair = true
	assert_true(found_chain_pair, "Track population includes crate/barrel pairs within 2.5m wave chain radius")
```

- [ ] **Step 2: Run tests to verify they fail before `TrackPopulation` is updated**

Run:
```bash
./scripts/test.sh --suite=test_level_plan
./scripts/test.sh --suite=test_track_generator
./scripts/test.sh --suite=test_balance_contract
```
Expected: FAIL on `Level 1 spawns abundant smashable pins and crates`, `Level 1 sprint tail is populated`, and `Track population includes crate/barrel pairs within 2.5m wave chain radius`.

- [ ] **Step 3: Implement clustered & terrain-aware `TrackPopulation`**

Replace `src/track/track_population.gd` with:

```gdscript
class_name TrackPopulation
extends RefCounted

# Deterministic per-chunk population with bowling-pin clusters and wave-chainable crate groups.
# All coordinates respect MIN_PIN_CLEARANCE_XZ (0.92m), MIN_RB_CLEARANCE_XZ (1.90m), and flat-slab support.
static func plan_slots(record: Dictionary, level: int, segment: int, role: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var mirror := -1.0 if rng.randf() < 0.5 else 1.0
	if role == 0:
		_plan_launch_role(slots, record, mirror, rng)
	elif role == 1:
		_plan_encounter_role(slots, record, level, segment, mirror, rng)
	elif role == 2:
		_plan_sprint_tail(slots, record, mirror)
	return slots


static func _plan_launch_role(slots: Array[Dictionary], record: Dictionary, mirror: float, rng: RandomNumberGenerator) -> void:
	_add(slots, record, "boost", Vector3(rng.randf_range(-0.35, 0.35), 0.06, -2.6))
	if record.type == "WaveHills":
		# Keep ground rigidbodies strictly inside the flat middle valley (z in [-16.5, -13.5]) at y = 0.
		_add(slots, record, "spring", Vector3(3.6 * mirror, 0.0, -2.2))
		_add(slots, record, "ring", Vector3(0.0, 2.8, -9.6))
		_add_pin_pair(slots, record, -2.85 * mirror, -15.0)
		_add(slots, record, "light", Vector3(1.85 * mirror, 0.50, -15.0))
		_add(slots, record, "light", Vector3(3.92 * mirror, 0.50, -15.0))
	elif record.type == "RampGap":
		# Landing deck is flat y = 0 for z in [-28.0, -20.0]; side bridges at +-5.125 stay clear.
		_add(slots, record, "spring", Vector3(5.1 * mirror, 0.0, -7.0))
		_add(slots, record, "ring", Vector3(0.0, 2.8, -16.5))
		_add_pin_triangle(slots, record, -2.55 * mirror, -23.2)
		_add(slots, record, "light", Vector3(2.55 * mirror, 0.50, -23.2))
	else:
		_add(slots, record, "spring", Vector3(3.6 * mirror, 0.0, -8.0))
		_add(slots, record, "ring", Vector3(3.6 * mirror, 2.8, -15.5))
		_add_pin_triangle(slots, record, -2.6 * mirror, -21.5)
		_add(slots, record, "light", Vector3(2.6 * mirror, 0.50, -21.5))


static func _plan_encounter_role(slots: Array[Dictionary], record: Dictionary, level: int, segment: int, mirror: float, rng: RandomNumberGenerator) -> void:
	if level == 1:
		if record.type == "WaveHills":
			_add(slots, record, "boost", Vector3(rng.randf_range(-0.35, 0.35), 0.06, -2.2))
			_add_pin_triangle(slots, record, -2.75 * mirror, -15.0)
			_add(slots, record, "light", Vector3(1.85 * mirror, 0.50, -15.0))
			_add(slots, record, "light", Vector3(3.92 * mirror, 0.50, -15.0))
		else:
			_add_pin_triangle(slots, record, -2.65 * mirror, -6.5)
			_add_crate_pair(slots, record, 2.55 * mirror, -12.0, "light", "light", mirror)
			_add(slots, record, "boost", Vector3(rng.randf_range(-0.4, 0.4), 0.06, -20.5))
		return

	if record.type == "NarrowBridge":
		# Entry slab [0..-4] gets centered boost; unguarded span [-4..-20] gets tailwind + low ring;
		# wide exit apron [-20..-24] gets side targets outside the central bridge lane.
		_add(slots, record, "boost", Vector3(0.0, 0.06, -2.2))
		_add(slots, record, "wind", Vector3(0.0, 1.85, -10.0), "tailwind")
		_add(slots, record, "ring", Vector3(0.0, 2.35, -13.5))
		_add(slots, record, "light", Vector3(-3.2 * mirror, 0.50, -21.8))
		_add(slots, record, "medium", Vector3(3.2 * mirror, 0.62, -21.8))
		return

	var preset := _wind_preset(level, segment)
	if record.type == "SplitPath":
		# Fast lane on -3.85 * mirror, smash/chain lane on +3.85 * mirror (central divider occupies [-0.8, +0.8]).
		var fast_x := -3.85 * mirror
		var smash_x := 3.85 * mirror
		_add(slots, record, "ring", Vector3(fast_x, 2.6, -11.5))
		_add(slots, record, "wind", Vector3(fast_x, 1.85, -16.0), "tailwind" if level < 4 else preset)
		if level >= 4 and segment % 2 == 1:
			_add(slots, record, "slime", Vector3(fast_x, 0.05, -23.0))
		elif level < 4:
			_add(slots, record, "boost", Vector3(fast_x, 0.06, -23.0))
		_add_pin_pair(slots, record, smash_x, -7.5)
		_add_crate_pair(slots, record, smash_x - 0.35 * mirror, -13.0, "light", "medium", mirror)
		if level >= 3:
			_add(slots, record, "barrel", Vector3(smash_x, 0.65, -17.15))
		if level >= 4:
			_add(slots, record, "heavy", Vector3(smash_x - 0.5 * mirror, 0.73, -22.5))
		_add(slots, record, "bumper", Vector3(5.35 * mirror, 0.65, -27.5))
		return

	# Standard guarded encounter chunks: StraightWide (26m), PinballAlley (26m), FunnelGauntlet (30m)
	_add_pin_pair(slots, record, -2.65 * mirror, -5.2)
	_add_crate_pair(slots, record, 2.55 * mirror, -10.4, "light", "medium", mirror)
	if level >= 3:
		_add(slots, record, "barrel", Vector3(2.90 * mirror, 0.65, -14.55))
	if level >= 4:
		_add(slots, record, "heavy", Vector3(-2.75 * mirror, 0.73, -20.5))
	_add(slots, record, "bumper", Vector3(4.3 * mirror, 0.65, -18.5))
	_add(slots, record, "wind", Vector3(0.0, 1.85, -13.0), preset)
	if level >= 4 and segment % 2 == 1:
		_add(slots, record, "slime", Vector3(3.75 * mirror, 0.05, -22.2))


static func _plan_sprint_tail(slots: Array[Dictionary], record: Dictionary, mirror: float) -> void:
	if record.length < 10.0:
		return
	_add(slots, record, "boost", Vector3(0.0, 0.06, -2.5))
	if record.length >= 18.0:
		_add_crate_pair(slots, record, 2.55 * mirror, -8.2, "light", "light", mirror)
	var pin_z := -minf(record.length - 2.4, maxf(6.8, record.length - 4.5))
	_add_pin_triangle(slots, record, -1.85 * mirror if record.length >= 14.0 else 0.0, pin_z)


static func _wind_preset(level: int, segment: int) -> String:
	if level < 4:
		return ["tailwind", "updraft"][segment % 2]
	return ["tailwind", "headwind", "updraft", "cross_left", "cross_right"][segment % 5]


static func _add_pin_pair(slots: Array[Dictionary], record: Dictionary, center_x: float, center_z: float) -> void:
	_add(slots, record, "light", Vector3(center_x - 0.52, 0.79, center_z), "pin")
	_add(slots, record, "light", Vector3(center_x + 0.52, 0.79, center_z), "pin")


static func _add_pin_triangle(slots: Array[Dictionary], record: Dictionary, center_x: float, center_z: float) -> void:
	_add(slots, record, "light", Vector3(center_x, 0.79, center_z + 0.48), "pin")
	_add(slots, record, "light", Vector3(center_x - 0.56, 0.79, center_z - 0.48), "pin")
	_add(slots, record, "light", Vector3(center_x + 0.56, 0.79, center_z - 0.48), "pin")


static func _add_crate_pair(
	slots: Array[Dictionary],
	record: Dictionary,
	base_x: float,
	first_z: float,
	first_kind: String,
	second_kind: String,
	mirror: float
) -> void:
	var first_y := 0.62 if first_kind == "medium" else 0.50
	var second_y := 0.62 if second_kind == "medium" else 0.50
	# Offset (0.35, -2.05) -> XZ distance = 2.08m (> 1.90m clearance, < 2.50m impact_wave base radius).
	_add(slots, record, first_kind, Vector3(base_x, first_y, first_z))
	_add(slots, record, second_kind, Vector3(base_x + 0.35 * mirror, second_y, first_z - 2.05))


static func _add(slots: Array[Dictionary], record: Dictionary, kind: String, offset: Vector3, variant: String = "") -> void:
	slots.append({"id": "%s:%s" % [record.id, slots.size()], "kind": kind,
		"position": Vector3(offset.x, offset.y, record.entry_z + offset.z), "variant": variant})


static func populate(_chunk: TrackChunkBase, record: Dictionary) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for slot in record.slots:
		var pos: Vector3 = slot.position
		var entity: Node3D
		match String(slot.kind):
			"light", "medium":
				entity = TrackEntityFactory.create_wooden_pin(pos) if slot.variant == "pin" else TrackEntityFactory.create_crate(pos, slot.kind, 24.0 if slot.kind == "medium" else -12.0)
			"heavy": entity = TrackEntityFactory.create_shield_brute(pos)
			"boost": entity = TrackEntityFactory.create_boost_pad(pos)
			"spring": entity = TrackEntityFactory.create_spring_pad(pos)
			"ring": entity = TrackEntityFactory.create_aerial_bonus_ring(pos)
			"bumper": entity = TrackEntityFactory.create_pinball_bumper(pos)
			"barrel": entity = TrackEntityFactory.create_explosive_barrel(pos)
			"wind": entity = TrackEntityFactory.create_wind_zone(pos, Vector3(4.2, 3.6, 8.0), slot.variant, 22.0)
			"slime": entity = TrackEntityFactory.create_slime_zone(pos, Vector2(1.2, 5.0))
		if entity != null:
			entity.set_meta("entity_id", slot.id)
			entity.set_meta("slot_kind", slot.kind)
			entity.set_meta("chunk_index", record.index)
			result.append(entity)
	return result
```

- [ ] **Step 4: Run the full automated test suite (`./scripts/test.sh`) and verify all 16 suites pass**

Run:
```bash
./scripts/test.sh
```
Expected: All 16 suites pass (`0 failed`, zero `SCRIPT ERROR` in `build/logs/tests.log`), confirming `test_level_plan`, `test_track_generator` (XZ clearance & bounds), `test_streaming_track` (`< 100` active entities & `< 22` chunks), `test_game_loop` (slope stability `< 0.15m`), `test_ring_upgrades`, and `test_balance_contract` all pass together.

- [ ] **Step 5: Commit Task 2**

```bash
git add src/track/track_population.gd tests/test_level_plan.gd tests/test_track_generator.gd tests/test_balance_contract.gd
git commit -m "feat: populate tracks with pin clusters, chainable crate pairs, and sprint tails"
```

---

### Task 3: Calibrate Benchmarks (`whiteball`, `interaction`, `run`) and Update Documentation

**Files:**
- Modify: `README.md:1-50`
- Modify: `docs/balance/endless-v1-report.md` (leave `endless-v1` historical record intact; link new `endless-v2` pacing note)
- Create: `docs/balance/endless-v2-pacing-report.md`

**Interfaces:**
- Consumes: `./scripts/benchmark.sh`, `scripts/summarize-balance.py`, `BalanceConfig`, `LevelPlan`, `TrackPopulation`
- Produces: Verified `endless-v2` development benchmark summary (`whiteball` L1–L5 pass rate `>= 95%` and median remaining time `>= 6.0s` across all 3 starter shapes, plus `interaction` & `run` verification) and updated player/developer docs.

- [ ] **Step 1: Run development `whiteball` benchmark across all 3 starter ball shapes (`1001–1020`, 300 stage runs)**

Run:
```bash
./scripts/benchmark.sh --seed-set=dev --mode=whiteball --output=res://build/balance/dev-whiteball-v3.jsonl
python3 scripts/summarize-balance.py build/balance/dev-whiteball-v3.jsonl
```
Expected:
- Every stage L1–L5 for `sphere`, `rugby`, and `cylinder` achieves `>= 95%` pass rate (`>= 19/20`) and median `remaining_s >= 6.0`.
- L1–L3 elapsed completion times are noticeably brisker than `endless-v1` (e.g. L1 sphere ~`5–7s` instead of ~`9s`, rugby ~`8–10s` instead of ~`14.3s`) while recording non-zero smash/ring/launch events right from Level 1.
- *(If any shape/stage dips below `19/20` due to a specific obstacle lane alignment, run `./scripts/benchmark.sh --seed-set=dev --mode=whiteball --limit-seeds=1 --shape=rugby --trace=true --output=res://build/balance/trace.jsonl` to inspect the snagging coordinate, adjust the offending X/Z offset in `src/track/track_population.gd` while keeping all Task 2 clearance tests green, and re-run `./scripts/test.sh` + `dev-whiteball-v3.jsonl`.)*

- [ ] **Step 2: Run `interaction` and `run` regression benchmarks on development seeds (`--limit-seeds=5`)**

Run:
```bash
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=interaction --output=res://build/balance/dev-interaction-v3.jsonl
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=run --output=res://build/balance/dev-run-v3.jsonl
python3 scripts/summarize-balance.py build/balance/dev-interaction-v3.jsonl build/balance/dev-run-v3.jsonl
```
Expected: Zero script/physics errors, `legal_card_count` 100% valid, wave+drive (`wave_drive_AB`) and landing (`bounce_landing_AB`) trigger real smash/land events, and safety caps (`speed_guard`, `step_boost`) do not falsely clip normal runs.

- [ ] **Step 3: Update `README.md` and write `docs/balance/endless-v2-pacing-report.md`**

Update `README.md` opening paragraph & bottom links so they accurately reflect the `endless-v2` `75m` brisk start, `64m` clustered track layout, and new spec/report links:

```markdown
# 给我滚

Godot 4.6.2 / Jolt 的 3D 物理跑道游戏。每关固定 **30 秒**，第 1 关从紧凑的 **75 米**起步并铺设成簇球瓶、木箱组、跳台与星环，后期随关数持续加长跑道提高难度。用左右侧推控制球，借助真实碰撞、跳跃、星环和场景外力赶到终点。
```

And update the bottom paragraph of `README.md`:

```markdown
无尽构筑基础规则见[无尽构筑规格](docs/superpowers/specs/2026-11-28-endless-emergent-builds-design.md)；前几关节奏、紧凑分段与成簇密度修订见[节奏与密度规格](docs/superpowers/specs/2026-12-01-early-track-pacing-and-density-design.md)与[标定记录](docs/balance/endless-v2-pacing-report.md)（首版基线保留于[v1 数值报告](docs/balance/endless-v1-report.md)）。
```

Create `docs/balance/endless-v2-pacing-report.md` summarizing the exact `RULE_VERSION = "endless-v2"` curve (`75→155m`, `+25m`), per-level entity counts (`PLAN SNAPSHOT`), `dev-whiteball-v3` pass rates and median remaining times across `sphere` / `rugby` / `cylinder`, and `dev-interaction-v3` / `dev-run-v3` sample checks.

- [ ] **Step 4: Re-run full `./scripts/test.sh` to verify glyph coverage and zero regressions**

Run:
```bash
./scripts/test.sh
```
Expected: PASS (`16 suites`, `0 failed`).

- [ ] **Step 5: Commit Task 3**

```bash
git add README.md docs/balance/endless-v2-pacing-report.md src/track/track_population.gd
git commit -m "docs: record endless-v2 early pacing benchmarks and update README"
```
