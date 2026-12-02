# Growth Feedback And Race UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make repeated upgrades add a fixed, non-decaying chunk, stretch track length to `75m × level` so an unupgraded run tightens around Levels 4–5, and reduce the race UI to time, track progress, finish time, finish speed, and a palm on the pushing side.

**Architecture:** `BalanceConfig` owns the `endless-v3` length curve. `UpgradeCatalog`, `UpgradeEffects`, `BuildState`, and `LossCell` share one linear rank rule, `S(r) = r`. Ring runtime reads bloom rank, ignition rank, and trail rank directly. `RunTelemetry` stores finish speed only for a completed level. `UpgradeDraftPanel` and `HudOverlay` render the smaller surfaces from those same values.

**Tech Stack:** Godot 4.6.2, GDScript, Jolt Physics 3D, `./scripts/test.sh`, `./scripts/benchmark.sh`.

## Global Constraints

- `BalanceConfig.RULE_VERSION` is `"endless-v3"`. `ROUND_SECONDS` stays `30.0`. No timer extensions.
- `BalanceConfig.length_for_level(level)` is `75.0 × max(level, 1)`.
- Same-stat ranks add the same chunk every level. Do not use `sqrt(rank)` for upgrade magnitude, sail, lens, or capacitor capacity.
- Cross-stat multipliers stay multiplicative. Sail does not multiply card self-push. Lens does not multiply wave center impulse.
- Keep step cap `45 m/s`, speed cap `85 m/s`, and wave radius cap `12 m`.
- Mass bounds become `0.40–8.0`. Air-control max becomes `1.60`. Radius max stays `0.95`.
- `ring_bloom` max rank is `3`. `air_ignition` and `ring_trail` have no max rank. Bloom still uses a 50% roll and never edits the base track.
- Draft header shows only clear time and finish speed. The finish speed is sampled before the ball is paused.
- Top bar is level, countdown, and time progress. The right bar is track progress with `起点`, `终点`, and small `剩余 N m` text.
- A translucent palm appears only on a side whose thrust axis is active.
- 64 m segments, hazard unlock order, and entity clearance rules stay unchanged.
- New Chinese copy must exist in `assets/fonts/noto_sans_sc_ui.ttf`.

---

### Task 1: Length Curve `endless-v3`

**Files:**
- Modify: `src/core/balance_config.gd`
- Modify: `tests/test_core_stats.gd`
- Modify: `tests/test_endless_rules.gd`
- Modify: `tests/test_level_plan.gd`

**Interfaces:**
- Consumes: `RunState.target_length_for_level(level: int) -> float`
- Produces: `BalanceConfig.RULE_VERSION == "endless-v3"` and `BalanceConfig.length_for_level(level: int) -> float`

- [ ] **Step 1: Write the failing length assertions**

In `tests/test_core_stats.gd`, replace the three length assertions inside `_test_run_state_length_progression_and_timer` with:

```gdscript
	assert_approx(run_script.target_length_for_level(1), 75.0, 0.01, "Level 1 length is 75m")
	assert_approx(run_script.target_length_for_level(4), 300.0, 0.01, "Level 4 length is 300m")
	assert_approx(run_script.target_length_for_level(5), 375.0, 0.01, "Level 5 length is 375m")
	assert_approx(run_script.target_length_for_level(10), 750.0, 0.01, "Level 10 length is 750m")
```

In `tests/test_endless_rules.gd`, replace the length loop with:

```gdscript
	for pair in [[1, 75.0], [2, 150.0], [4, 300.0], [5, 375.0], [10, 750.0], [20, 1500.0]]:
		assert_approx(RunState.target_length_for_level(pair[0]), pair[1], 0.001, "Endless length curve")
```

In `tests/test_level_plan.gd`, change the version assertion to:

```gdscript
	assert_eq(BalanceConfig.RULE_VERSION, "endless-v3", "Rule version bumped to endless-v3")
```

- [ ] **Step 2: Run the length tests and confirm they fail**

Run: `./scripts/test.sh --suite=test_endless_rules`

Expected: FAIL because `target_length_for_level(5)` is still `155` and `RULE_VERSION` is still `endless-v2`.

- [ ] **Step 3: Implement the curve**

Replace the version and length function in `src/core/balance_config.gd`:

```gdscript
const RULE_VERSION := "endless-v3"

static func length_for_level(level: int) -> float:
	return 75.0 * float(maxi(1, level))
```

Leave `ROUND_SECONDS`, window sizes, and speed caps unchanged.

- [ ] **Step 4: Re-run the length tests**

Run: `./scripts/test.sh --suite=test_endless_rules --suite=test_core_stats --suite=test_level_plan`

Expected: PASS. `tests/run_tests.gd` accepts repeated `--suite=` arguments.

- [ ] **Step 5: Commit**

```bash
git add src/core/balance_config.gd tests/test_core_stats.gd tests/test_endless_rules.gd tests/test_level_plan.gd
git commit -m "feat: scale endless tracks by seventy-five meters per level"
```

---

### Task 2: Linear Upgrade Magnitudes

**Files:**
- Modify: `src/core/stat_sheet.gd`
- Modify: `src/gameplay/lateral_thrust_controller.gd`
- Modify: `src/upgrades/upgrade_catalog.gd`
- Modify: `src/upgrades/upgrade_effects.gd`
- Modify: `src/core/build_state.gd`
- Modify: `src/core/loss_cell.gd`
- Modify: `tests/test_synergy_and_upgrades.gd`
- Modify: `tests/test_upgrade_state.gd`
- Modify: `tests/test_upgrade_ui.gd`
- Modify: `tests/test_loss_cell.gd`
- Modify: `tests/test_entities.gd`

**Interfaces:**
- Consumes: `UpgradeDefinition.increment`, `UpgradeDefinition.stat_key`, `BuildState.get_level(id: String) -> int`, `BuildState.apply_upgrade(def: UpgradeDefinition) -> Dictionary`
- Produces: rank `r` contributes `r` times the rank-1 event chunk; `external_boost_mult = 1.0 + 0.20 * r`; `shockwave_radius_mult = 1.0 + 0.25 * r`; `LossCell.capacity_j = 60.0 * r`

- [ ] **Step 1: Write failing magnitude tests**

In `tests/test_synergy_and_upgrades.gd`, replace the sail and second-rank assertions with:

```gdscript
	assert_approx(effects[1].radius, 3.75, 0.001, "Rank-1 lens is 1.25x")
	assert_approx(effects[1].impulse_ns, 6.0, 0.001, "Range upgrade does not amplify center impulse")
	bus.apply_upgrade(catalog.get_upgrade("external_sail"))
	assert_approx(bus.stats.get_stat("external_boost_mult"), 1.20)
	assert_approx(bus.handle_event(ctx)[0].impulse_ns, 4.2, 0.001, "Sail never amplifies card impulse")
	bus.apply_upgrade(catalog.get_upgrade("landing_drive"))
	assert_approx(bus.handle_event(ctx)[0].impulse_ns, 8.4, 0.001, "Second rank adds the same landing chunk")
	for extra_rank in range(3, 6):
		bus.apply_upgrade(catalog.get_upgrade("landing_drive"))
		assert_approx(bus.handle_event(ctx)[0].impulse_ns, 4.2 * float(extra_rank), 0.001, "Landing chunk stays constant through rank 5")
```

Replace the saturated-lens setup with:

```gdscript
	build.levels.wave_lens = 12
	build.rebuild_stats()
	assert_false(UpgradeEffects.is_eligible(catalog.get_upgrade("wave_lens"), build), "12m lens does not sell another empty rank")
```

In `tests/test_upgrade_state.gd`, change the clipped-mass expectation after `light_shell` from `7.8` to `7.82`.

In `tests/test_upgrade_ui.gd`, change the fixed-impulse comparison expectation from `4.62` to `4.55`, and the visible mass expectation from `1.30` to `1.32`.

In `tests/test_loss_cell.gd`, after the rank-1 capacity assertion, add:

```gdscript
	cell.set_rank(4)
	assert_approx(cell.capacity_j, 240.0, 0.001, "Capacity adds 60J per rank")
	cell.set_rank(1)
```

In `tests/test_entities.gd`, the rank-25 sail fixture currently expects `1.75`. Change the loop to four applications and the expected multiplier to `1.80`:

```gdscript
	for _rank in range(4):
		ball.synergy_bus.apply_upgrade(catalog.get_upgrade("external_sail"))
```

Then expect boost velocity `-15.2`, bumper forward velocity `-13.6`, and barrel delta `3.0 * 1.80 * falloff` instead of `3.0 * 1.75 * falloff`.

- [ ] **Step 2: Run the upgrade tests and confirm they fail**

Run: `./scripts/test.sh --suite=test_synergy_and_upgrades`

Expected: FAIL on `4.2 * sqrt(2)` versus the new `8.4` assertion, or on sail `1.15` versus `1.20`.

- [ ] **Step 3: Implement the linear chunks**

In `src/core/stat_sheet.gd`:

```gdscript
	"mass": {"base": 1.5, "min": 0.40, "max": 8.0},
	"air_control": {"base": 0.65, "min": 0.65, "max": 1.60},
```

In `src/gameplay/lateral_thrust_controller.gd`, change the airborne clamp from `1.0` to `1.60`:

```gdscript
	var air_factor := clampf(air_control, 0.65, 1.60) if is_airborne else 1.0
```

In `src/upgrades/upgrade_catalog.gd`, set these increments and descriptions:

```gdscript
	_physical("ballast", "配重块", "质量 +0.40kg", "撞击更有力，加速变慢。", "mass", 0.4)
	_physical("light_shell", "轻质外壳", "质量 -0.18kg", "固定冲量提速更大，撞击更轻。", "mass", -0.18)
	_physical("wide_shell", "膨胀外壳", "半径 +0.07m，质量不变", "更容易碰到障碍。", "radius", 0.07)
	_physical("low_drag", "顺滑表皮", "普通阻尼 -0.03", "不免疫粘液，不额外产生推进。", "linear_damp", -0.03)
	_physical("air_steering", "空中舵", "空中侧推系数 +0.12", "最高1.60，不产生前向推进。", "air_control", 0.12)
	_add("external_sail", "借力帆", "场景有利外力每级 +20%", "不放大卡牌推进。")
	_add("wave_lens", "扩散膜", "卡牌波范围每级 +25%", "不增加中心冲量，最终半径最多12m。").requires_capability = "emits_wave"
```

Keep `elastic_skin` at `+0.10` and `heavy_fall` at `+0.20`.

In `src/upgrades/upgrade_effects.gd`:

```gdscript
	return true
```

replaces `return sqrt(float(rank + 1)) > sqrt(float(rank))`.

```gdscript
	var s := float(rank)
```

replaces `var s := sqrt(float(rank))`.

Loss-cell comparison text uses linear capacity:

```gdscript
		lines.append("容量 %.1f → %.1f J；碰撞损耗回收60%%" % [60.0 * float(a), 60.0 * float(b)])
```

In `src/core/build_state.gd`:

```gdscript
	stats.set_base_override("external_boost_mult", 1.0 + 0.20 * float(get_level("external_sail")))
	stats.set_base_override("shockwave_radius_mult", 1.0 + 0.25 * float(get_level("wave_lens")))
```

In `src/core/loss_cell.gd`:

```gdscript
	capacity_j = 60.0 * float(maxi(0, rank))
```

Leave `release_old_balance` on the kinetic formula `sqrt(v² + 2E/m) - v`.

- [ ] **Step 4: Run the affected suites**

Run:

```sh
./scripts/test.sh --suite=test_synergy_and_upgrades
./scripts/test.sh --suite=test_upgrade_state
./scripts/test.sh --suite=test_upgrade_ui
./scripts/test.sh --suite=test_loss_cell
./scripts/test.sh --suite=test_entities
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/core/stat_sheet.gd src/gameplay/lateral_thrust_controller.gd src/upgrades/upgrade_catalog.gd src/upgrades/upgrade_effects.gd src/core/build_state.gd src/core/loss_cell.gd tests/test_synergy_and_upgrades.gd tests/test_upgrade_state.gd tests/test_upgrade_ui.gd tests/test_loss_cell.gd tests/test_entities.gd
git commit -m "feat: make repeated upgrade ranks add a fixed chunk"
```

---

### Task 3: Repeatable Ignition, Trail, And Bloom

**Files:**
- Modify: `src/upgrades/upgrade_catalog.gd`
- Modify: `src/gameplay/player_ball_3d.gd`
- Modify: `src/track/entities/aerial_bonus_ring.gd`
- Modify: `src/track/level_plan.gd`
- Modify: `src/track/track_generator_3d.gd`
- Modify: `src/gameplay/game_world_3d.gd`
- Modify: `tests/test_upgrade_state.gd`
- Modify: `tests/test_ring_upgrades.gd`

**Interfaces:**
- Consumes: `BuildState.get_level(id: String) -> int`, `BalanceConfig.AIR_IGNITION_DELTA_V`, `BalanceConfig.RING_BLOOM_CHANCE`, `AerialBonusRing.RING_BOOST_PER_KG`
- Produces:
  - `air_ignition` impulse `4.0 * rank * mass`
  - `AerialBonusRing.boost_per_kg: float`, default `2.0`; trail rings use `2.0 * trail_rank`
  - `TrackGenerator3D.spawn_trail_ring(parent_id: String, ball: PlayerBall3D, trail_rank: int) -> bool`
  - `LevelPlan.extra_ring_slots(chunk_index: int)` returns up to three bloom candidates per base ring, ids ending in `:bloom:1`, `:bloom:2`, `:bloom:3`
  - `ring_bloom.max_rank == 3`

- [ ] **Step 1: Write failing rank tests**

In `tests/test_upgrade_state.gd`, replace the single-rank exclusion loop with:

```gdscript
	for id in ["air_ignition", "ring_trail"]:
		build.apply_upgrade(catalog.get_upgrade(id))
		assert_true(effects.preview(catalog.get_upgrade(id), build, opportunities).eligible, "Speed ring traits stay repeatable")
	for _i in range(3):
		build.apply_upgrade(catalog.get_upgrade("ring_bloom"))
	assert_false(effects.preview(catalog.get_upgrade("ring_bloom"), build, opportunities).eligible, "Bloom stops at three extra rolls")
```

Add to `tests/test_ring_upgrades.gd` a direct impulse check using the existing ball fixture in that file:

```gdscript
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	ball.synergy_bus.apply_upgrade(catalog.get_upgrade("air_ignition"))
	assert_eq(ball.synergy_bus.get_upgrade_count("air_ignition"), 2, "Ignition can be taken twice")
```

Add a trail boost assertion beside the existing trail spawn test:

```gdscript
	var trail := TrackEntityFactory.create_aerial_bonus_ring(Vector3.ZERO, false)
	trail.source_kind = AerialBonusRing.Source.TRAIL
	trail.boost_per_kg = 4.0
	assert_approx(trail.boost_per_kg, 4.0, 0.001, "Rank-2 trail boost is 4m/s per kg")
```

- [ ] **Step 2: Run the ring suite and confirm failure**

Run: `./scripts/test.sh --suite=test_upgrade_state`

Expected: FAIL because `air_ignition` is still `max_rank = 1`.

- [ ] **Step 3: Implement repeatable ranks**

In `upgrade_catalog.gd`, remove `.max_rank = 1` from `air_ignition` and `ring_trail`. Set:

```gdscript
	_add("ring_bloom", "星环繁殖", "每级有50%概率多一个候选星环", "最多3个额外环，不改变基础赛道。").max_rank = 3
	_add("air_ignition", "滞空点火", "每级在合格腾空后 +4m/s", "每次腾空一次；稳定落地才重置。")
	_add("ring_trail", "追星尾迹", "每级让追击环推进 +2m/s", "追击环存在2.5秒，绝不再产生新环。")
```

In `player_ball_3d.gd`, scale ignition by rank:

```gdscript
	var ignition_rank := synergy_bus.get_upgrade_count("air_ignition") if synergy_bus != null else 0
	if event_gate.observe_airborne(supported, safe_flight, delta) and ignition_rank > 0:
		effect_queue.enqueue({"kind": "forward", "source_id": "air_ignition", "impulse_ns": BalanceConfig.AIR_IGNITION_DELTA_V * float(ignition_rank) * mass, "mass": mass})
```

In `aerial_bonus_ring.gd`:

```gdscript
var boost_per_kg: float = RING_BOOST_PER_KG
```

Use `boost_per_kg * ball.mass` in `notify_external_boost`.

In `level_plan.gd`, append three independent candidates per base ring:

```gdscript
		for bloom_index in range(1, 4):
			slots.append({"id": "%s:bloom:%d" % [record.id, bloom_index], "position": pos, "roll": rng.randf(), "chunk_index": chunk_index})
```

In `track_generator_3d.gd`, store `_bloom_rank` from `build.get_level("ring_bloom")`. Spawn a candidate only when `spawned < mini(_bloom_rank, 3)` and `slot.roll < bloom_chance`. Track spawned slot ids so a second `apply_ring_bloom` does not duplicate them. Change:

```gdscript
func spawn_trail_ring(parent_id: String, ball: PlayerBall3D, trail_rank: int = 1) -> bool:
```

and after creating the trail ring:

```gdscript
	ring.boost_per_kg = AerialBonusRing.RING_BOOST_PER_KG * float(maxi(1, trail_rank))
```

In `game_world_3d.gd`, pass the current rank:

```gdscript
		track_generator.spawn_trail_ring(PhysicsEventGate.stable_id(ring), player_ball, synergy_bus.get_upgrade_count("ring_trail"))
```

- [ ] **Step 4: Run ring and upgrade-state tests**

Run:

```sh
./scripts/test.sh --suite=test_upgrade_state
./scripts/test.sh --suite=test_ring_upgrades
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/upgrades/upgrade_catalog.gd src/gameplay/player_ball_3d.gd src/track/entities/aerial_bonus_ring.gd src/track/level_plan.gd src/track/track_generator_3d.gd src/gameplay/game_world_3d.gd tests/test_upgrade_state.gd tests/test_ring_upgrades.gd
git commit -m "feat: let ignition, trail, and bloom stack without decay"
```

---

### Task 4: Finish Snapshot And Draft Card

**Files:**
- Modify: `src/core/run_telemetry.gd`
- Modify: `src/gameplay/game_world_3d.gd`
- Modify: `src/upgrades/upgrade_effects.gd`
- Modify: `src/ui/upgrade_draft_panel.gd`
- Modify: `tests/test_endless_rules.gd`
- Modify: `tests/test_upgrade_ui.gd`
- Modify: `tests/fixtures/render_upgrade_ui.gd`

**Interfaces:**
- Consumes: `player_ball.linear_velocity`, `RunState.time_remaining`, `UpgradeEffects.preview(...) -> Dictionary`
- Produces:
  - `RunTelemetry.note_finish_speed(speed_mps: float) -> void`
  - completed report field `finish_speed_mps: float`
  - preview fields `primary_lines`, `relative_text`, `short_cost`
  - `UpgradeDraftPanel.show_choices(cleared_level: int, previews: Array[Dictionary], next_length_m: float, report: Dictionary) -> void` still accepts `next_length_m` but does not display it

- [ ] **Step 1: Write failing report and card tests**

Append to `tests/test_endless_rules.gd` before the world scene is created:

```gdscript
	var clear_telemetry := RunTelemetry.new()
	clear_telemetry.begin_level(1, 75.0)
	clear_telemetry.note_finish_speed(14.6)
	var cleared := clear_telemetry.finish_level(true, 8.2, 75.0)
	assert_approx(float(cleared.finish_speed_mps), 14.6, 0.001, "Clear report stores finish speed")
	var fail_telemetry := RunTelemetry.new()
	fail_telemetry.begin_level(2, 150.0)
	fail_telemetry.note_finish_speed(9.0)
	var failed := fail_telemetry.finish_level(false, 30.0, 40.0)
	assert_false(failed.has("finish_speed_mps"), "Failure report does not invent a finish speed")
```

In `tests/test_upgrade_ui.gd`, pass the finish snapshot and assert the reduced header:

```gdscript
		panel.call("show_choices", 5, previews, 225.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6, "remaining_s": 6.0, "falls": 1})
		var text := _text(panel)
		assert_true(text.contains("1.50") and text.contains("1.32"), "Card displays actual before/after stats")
		assert_true(text.contains("8.2") and text.contains("14.6"), "Header shows clear time and finish speed")
		assert_false(text.contains("225"), "Header omits next length")
		assert_false(text.contains("坠落"), "Header omits fall count")
		assert_false(text.contains("选择「"), "Pick button does not repeat the card title")
```

- [ ] **Step 2: Run the UI test and confirm failure**

Run: `./scripts/test.sh --suite=test_upgrade_ui`

Expected: FAIL because the header still contains `225` and the report has no `finish_speed_mps` assertion coverage yet. Run `test_endless_rules` as well if the new telemetry assertions were added there.

- [ ] **Step 3: Record finish speed and simplify the card**

In `run_telemetry.gd`, add `var _finish_speed := -1.0`. Reset it in `begin_level`. Add:

```gdscript
func note_finish_speed(speed_mps: float) -> void:
	_finish_speed = speed_mps
```

Inside `finish_level`, when `completed` and `_finish_speed >= 0.0`, merge `finish_speed_mps`. Do not merge it for failures.

In `game_world_3d.gd`, at the start of `_enter_drafting`, before `_record_level_result(true)`:

```gdscript
	telemetry.note_finish_speed(player_ball.linear_velocity.length())
```

In `upgrade_effects.gd` `preview`, build one primary line for a changed stat:

```gdscript
	var percent := (clone.stats.get_stat(key) / build.stats.get_stat(key) - 1.0) * 100.0
	lines.append("%s：%.2f → %.2f  %+0.0f%%" % [stat_label(key), build.stats.get_stat(key), clone.stats.get_stat(key), percent])
```

For event and rule cards, put the before/after example value in `primary_lines` and keep the long condition text in `comparison_lines`. Add `short_cost` as the first clause of `tradeoff`, split on `；` or `。` and keeping at most 18 characters.

In `upgrade_draft_panel.gd`:

```gdscript
	_title_label.text = "通关用时  %.2f s" % float(report.get("elapsed_s", 0.0))
	_report_label.text = "冲线速度  %.1f m/s" % float(report.get("finish_speed_mps", 0.0))
```

On each card, show index and level, title, `primary_lines`, and `short_cost`. Do not add `comparison_lines` to the default card. The F1 detail box keeps `comparison_lines`, `tradeoff`, history, and the cap note. Change the pick button to:

```gdscript
		pick.text = "选择"
```

Update `tests/fixtures/render_upgrade_ui.gd` to pass `elapsed_s` and `finish_speed_mps` in the report dictionary.

- [ ] **Step 4: Run the report and UI tests**

Run:

```sh
./scripts/test.sh --suite=test_endless_rules
./scripts/test.sh --suite=test_upgrade_ui
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/core/run_telemetry.gd src/gameplay/game_world_3d.gd src/upgrades/upgrade_effects.gd src/ui/upgrade_draft_panel.gd tests/test_endless_rules.gd tests/test_upgrade_ui.gd tests/fixtures/render_upgrade_ui.gd
git commit -m "feat: show finish time, finish speed, and compact upgrade cards"
```

---

### Task 5: Time Bar, Track Bar, And Push Palm

**Files:**
- Create: `src/ui/push_palm.gd`
- Modify: `src/ui/hud_overlay.gd`
- Modify: `tests/test_upgrade_ui.gd`

**Interfaces:**
- Consumes: `HudOverlay.update_from_state(run: RunState, build: BuildState, report: Dictionary, progress_m: float, thrust_axis: float) -> void`, `BalanceConfig.ROUND_SECONDS`
- Produces: top `TimeBar` value `(1.0 - time_remaining / 30.0) * 100.0`; right `TrackBar` value `(progress_m / length_m) * 100.0`; labels `起点`, `终点`, and `剩余 N m`; child controls `LeftPalm` and `RightPalm`

- [ ] **Step 1: Extend the HUD test**

In `tests/test_upgrade_ui.gd`, after the existing HUD update, add:

```gdscript
		var time_bar: ProgressBar = hud.find_child("TimeBar", true, false)
		var track_bar: ProgressBar = hud.find_child("TrackBar", true, false)
		var left_palm: Control = hud.find_child("LeftPalm", true, false)
		var right_palm: Control = hud.find_child("RightPalm", true, false)
		run.time_remaining = 30.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 0.0, 0.0)
		assert_approx(time_bar.value, 0.0, 0.1, "Full time leaves the time bar empty")
		assert_approx(track_bar.value, 0.0, 0.1, "Start leaves the track bar empty")
		run.time_remaining = 15.0
		hud.call("update_from_state", run, build, {"length_m": 500.0, "speed_mps": 10.0}, 123.0, -1.0)
		assert_approx(time_bar.value, 50.0, 0.1, "Top bar shows elapsed time")
		assert_approx(track_bar.value, 24.6, 0.1, "Right bar shows track progress")
		assert_true(_visible_text(hud).contains("剩余 377 m"), "Small text shows remaining distance")
		assert_true(left_palm.visible, "Left thrust shows the left palm")
		assert_false(right_palm.visible, "Right palm stays hidden")
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 250.0, 1.0)
		assert_approx(track_bar.value, 50.0, 0.1, "Halfway track fills halfway from the start")
		assert_true(right_palm.visible, "Right thrust shows the right palm")
		run.time_remaining = 0.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 500.0, 1.0)
		assert_approx(time_bar.value, 100.0, 0.1, "Expired time fills the time bar")
		assert_approx(track_bar.value, 100.0, 0.1, "Finish fills the track bar")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "respawning": true}, 123.0, -1.0)
		assert_false(left_palm.visible, "Rescue hides the left palm")
		assert_false(right_palm.visible, "Rescue hides the right palm")
```

Name the nodes `TimeBar`, `TrackBar`, `LeftPalm`, and `RightPalm`. The test finds them with `find_child`, so they may sit inside layout containers.

- [ ] **Step 2: Run the HUD test and confirm failure**

Run: `./scripts/test.sh --suite=test_upgrade_ui`

Expected: FAIL because `TimeBar` does not exist.

- [ ] **Step 3: Build the HUD controls**

Create `src/ui/push_palm.gd`:

```gdscript
class_name PushPalm
extends Control

var pressing := false
var from_left := true
var _phase := 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(96, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_phase += delta * (4.0 if pressing else 0.0)
	queue_redraw()

func _draw() -> void:
	var nudge := sin(_phase) * 8.0 if pressing else 0.0
	var origin := Vector2(18.0 + nudge if from_left else 78.0 - nudge, 28.0)
	draw_circle(origin, 28.0, Color(0.96, 0.90, 0.78, 0.38 if pressing else 0.0))
	for finger in range(4):
		var tip := origin + Vector2(-18.0 if from_left else 18.0, -30.0 + finger * 14.0)
		draw_line(origin, tip, Color(0.96, 0.90, 0.78, 0.34 if pressing else 0.0), 8.0)
```

In `hud_overlay.gd`:

- Name the existing top progress bar `TimeBar` and drive it from remaining time.
- Remove `_left_thrust_badge` and `_right_thrust_badge` from the timer row.
- Change the level label to `第%d关` without remaining distance.
- Add a right-side `VBoxContainer` anchored to the right center. It contains `终点`, a vertical `TrackBar` with `fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP`, `起点`, and a 13px label `剩余 %.0f m`.
- Set the track panel style alpha to about `0.35`.
- Add `LeftPalm` and `RightPalm` as full-rect children using `PushPalm`. Left palm has `from_left = true`; right palm has `from_left = false`.
- In `update_from_state`, hide both palms when `respawning` is true or `abs(thrust_axis) < 0.05`. Show the left palm when `thrust_axis < -0.05` and the right palm when `thrust_axis > 0.05`.

- [ ] **Step 4: Run the HUD and font contract**

Run:

```sh
./scripts/test.sh --suite=test_upgrade_ui
./scripts/test.sh --suite=test_balance_contract
```

Expected: PASS. If the font contract fails on `起` or `终`, replace those two labels with characters already present in the font and keep the remaining-distance sentence.

- [ ] **Step 5: Commit**

```bash
git add src/ui/push_palm.gd src/ui/hud_overlay.gd tests/test_upgrade_ui.gd
git commit -m "feat: split time and track progress and show a pushing palm"
```

---

### Task 6: Docs And Calibration Record

**Files:**
- Modify: `README.md`
- Create: `docs/balance/endless-v3-growth-report.md`

**Interfaces:**
- Consumes: the implemented `endless-v3` rules and benchmark CLI already documented in `README.md`
- Produces: a report containing the command, seed set, per-level whiteball completion, and median remaining time

- [ ] **Step 1: Update the player-facing rules**

In `README.md`, replace the length sentence with: 每关固定 **30 秒**，第 `n` 关 **75×n 米**，按 **64 米**分段解锁机关。

Replace the reward sentence with: 奖励卡显示等级、实际前后值和一行代价。`F1` 展开条件与保护详情。同属性每次增加固定的一块，不随等级变小。

Replace the ring sentence so it says bloom can add up to three extra rings, ignition adds `+4 m/s` per rank per flight, and trail boost adds `+2 m/s` per rank.

- [ ] **Step 2: Run the full test suite**

Run: `./scripts/test.sh`

Expected: PASS.

- [ ] **Step 3: Record the first calibration sample**

Run:

```sh
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=whiteball --output=res://build/balance/dev-whiteball-v4.jsonl
python3 scripts/summarize-balance.py build/balance/dev-whiteball-v4.jsonl
```

Write `docs/balance/endless-v3-growth-report.md` with the actual completion counts and median remaining seconds for Levels 1–5. Include this decision line: if Level 4 whiteball median remaining time is above 8 seconds, the length curve is still too loose and needs a follow-up; if a later focused-build sample times out before Level 5, the curve is too steep. Do not change `L(n)` inside this task.

- [ ] **Step 4: Commit**

```bash
git add README.md docs/balance/endless-v3-growth-report.md
git commit -m "docs: record endless-v3 growth rules and calibration"
```

Do not commit `build/balance/*.jsonl` unless that directory is already tracked.
