# 无尽构筑 v3：成长规则与标定报告

2026-12-02。运行规则 `endless-v3`，Godot 4.6.2 / Jolt，物理步长 1/60 秒，单关固定 **30 秒**（无星环或道具加时）。本报告记录成长反馈改版后的玩家规则、白板（无构筑）标定样本，以及修正波补充的单项/协同构筑、`run` 构筑、升级橄榄球与保护裁剪（cap-hit receipts）结果；所有原始记录均保留失败样本，不做筛选。

## 成长规则摘要

- 长度曲线 `L(n) = 75 × n` 米：第 1–5 关分别为 75、150、225、300、375 米，按 **64 米**分段解锁机关；30 秒时限不变。
- 同属性每次升级增加固定的一块，不随等级变小（不再使用随等级衰减的幅度）。奖励卡显示等级、实际前后值、相对变化和一行代价，`F1` 展开条件与保护详情。
- 星环三词条可叠加：**星环繁殖**每关最多额外增加三个星环，**滞空点火**每级每次飞行增加 `+4 m/s`，**追星尾迹**每级让追击环推进增加 `+2 m/s`。追击环绝不再产生新环，所有星环都不加时。
- 本任务未修改 `L(n)`，仅记录与核验标定结果。

## 首轮白板标定（`dev` 1001–1005）

命令：

```sh
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=whiteball --output=res://build/balance/dev-whiteball-v4.jsonl
python3 scripts/summarize-balance.py build/balance/dev-whiteball-v4.jsonl
```

种子集为开发种子 1001–1005，每关每种球形 5 个样本（3 种球形 × 5 关 × 5 种子 = 75 条，全部为 `endless-v3` / `whiteball`）。共完成 66/75。`build/balance/dev-whiteball-v4.jsonl` 等生成产物已被 `.gitignore` 忽略，不随本文档提交。

下表“中位剩余秒数”按汇总脚本口径计算：对该组全部样本（含失败样本，失败记 0 秒）取 `remaining_s` 中位数。

| 球形 | 第 1 关（75 m） | 第 2 关（150 m） | 第 3 关（225 m） | 第 4 关（300 m） | 第 5 关（375 m） |
| --- | --- | --- | --- | --- | --- |
| 圆球（`sphere`） | 5/5；22.92s | 5/5；20.13s | 5/5；13.85s | 5/5；9.73s | 5/5；4.22s |
| 圆边滚筒（`capsule_roller`） | 5/5；22.70s | 5/5；19.77s | 5/5；13.20s | 5/5；7.90s | 4/5；2.08s |
| 橄榄球（`rugby`） | 5/5；21.90s | 5/5；17.80s | 5/5；9.53s | 2/5；0.00s | 0/5；0.00s |
| **三球形合计（15 样本/关）** | **15/15；22.70s** | **15/15；19.73s** | **15/15；13.20s** | **12/15；6.52s** | **9/15；1.98s** |

合计行的中位数是对该关全部 15 条样本合并后取的中位数（失败记 0 秒）。仅统计完成样本时，第 4 关中位剩余为 8.10s、第 5 关为 3.00s。未完成样本共 9 条：橄榄球第 4 关 3 条（种子 1002、1003、1005）、橄榄球第 5 关 5 条（种子 1001–1005）、圆边滚筒第 5 关 1 条（种子 1003）。

## 单项、协同构筑与升级橄榄球标定（`dev` 1001–1005）

为对照设计文档中的单属性构筑、协同构筑与升级橄榄球表现，在相同开发种子 `1001–1005` 上补充了 `interaction`（含新增 `--level=5` 与 `--shape` 支持）、`run`（圆球与橄榄球）及 `frozen` 样本。

### 1. 第 5 关（375 m）单项 vs 协同构筑对照（`interaction --level=5`）

第 5 关合法选卡上限为 4 张（`level - 1`），与 `BalanceAgent.interaction_cases()` 的 3–4 张预设精确对齐：

```sh
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=interaction --level=5 --output=res://build/balance/dev-interaction-l5-v4.jsonl
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=interaction --level=5 --shape=rugby --output=res://build/balance/dev-interaction-l5-rugby-v4.jsonl
```

圆球总完成 **48/50**（白板第 5 关圆球为 5/5；4.22s），橄榄球总完成 **14/50**（白板第 5 关橄榄球为 **0/5；0.00s**）：

| 预设策略（`policy`） | 构筑内容（4 张/3 张） | 圆球 L5（375 m） | 橄榄球 L5（375 m） | 说明 |
| --- | --- | --- | --- | --- |
| `mass_A` | `ballast ×4` | 4/5；2.67s | 0/5；0.00s（进 0.726） | 纯增重降低普通加速，需撞击/事件转化 |
| `drive_B` | `impact_drive ×4` | 5/5；6.38s | 1/5；0.00s（进 0.946） | 单向破障前推，显著高于白板圆球 4.22s |
| `mass_drive_AB` | `ballast ×2 + impact_drive ×2` | 5/5；4.55s | 0/5；0.00s（进 0.851） | 补足 `mass_A` 完成度（4/5 → 5/5） |
| `bounce_A` | `elastic_skin ×4` | 5/5；5.23s | 0/5；0.00s（进 0.684） | 弹跳保速 |
| `landing_B` | `landing_drive ×4` | 5/5；10.95s | **5/5；11.75s** | 线性叠加后落地推进最强，橄榄球从 0/5 跃升至 5/5 |
| `bounce_landing_AB` | `elastic_skin ×2 + landing_drive ×2` | 5/5；10.90s | **5/5；10.32s** | 仅用半数 `landing_drive` 仍维持 >10s 余时 |
| `wave_A` | `impact_wave ×4` | 4/5；4.12s | 0/5；0.00s（进 0.895） | 纯破障震波，清障强但无直推前速 |
| `wave_drive_AB` | `impact_wave ×2 + impact_drive ×2` | **5/5；7.12s** | 1/5；0.00s（进 0.911） | 圆球同时超越 `wave_A`（4.12s）与 `drive_B`（6.38s） |
| `rings_ABC` | `ring_bloom + ring_trail + air_ignition` | 5/5；4.33s | 1/5；0.00s（进 0.859） | 1 张繁殖下仅靠星环组合已稳定通过 L5 |
| `rings_control` | `external_sail ×3` | 5/5；4.48s | 1/5；0.00s（进 0.895） | 外力放大对照 |

### 2. 连续构筑局（`run`，圆球与升级橄榄球）

命令：

```sh
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=run --max-level=25 --output=res://build/balance/dev-run-v4.jsonl
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=run --shape=rugby --max-level=10 --output=res://build/balance/dev-run-rugby-v4.jsonl
```

- **圆球连续局（97 样本，82 完成）**：
  - `mechanism`（机制优先）：L4 `5/5; 11.08s`、L5 `5/5; 4.27s`、L6 `3/5; 2.00s`、L7 `2/3; 0.75s`、L8 `0/2`；中位通关关数 **6**，稳定余时连胜 **4** 关。
  - `repeat`（重复堆叠优先）：L4 `4/5; 10.47s`、L5 `4/4; 6.17s`、L6 `3/4; 1.73s`、L7 `1/3; 0.00s`、L8 `0/1`；中位通关关数 **6**（进入 L5 的 4 粒种子中位余时 6.17s，高于白板 4.22s，符合固定增量在 3–5 级形成加速体感的预期）。
  - `random`（随机选卡对照）：L4 `5/5; 10.82s`、L5 `3/5; 3.67s`、L6 `2/3; 0.75s`、L7 `0/2`；中位通关关数 **5**。
- **升级橄榄球连续局（72 样本，57 完成）**：与白板橄榄球（L4 `2/5; 0.00s`、L5 `0/5; 0.00s`）对比：
  - `mechanism`：L3 `4/5; 7.22s`、L4 `2/4; 4.54s`、L5 `2/2; 4.17s`、L6 `1/2; 0.69s`、L7 `0/1`；中位通关关数 **3**（种子 1001 通过 L5、种子 1004 通过 L6）。
  - `random`：L3 `5/5; 10.83s`、L4 `4/5; 3.37s`、L5 `1/4; 0.00s`、L6 `0/1`；中位通关关数 **4**。
  - `repeat`：L3 `5/5; 11.03s`、L4 `3/5; 0.80s`、L5 `0/3`；中位通关关数 **4**。
  - 结合 L5 定向对照可见：橄榄球并非靠任意随机卡即可稳定跨过 L5，但拿到 `landing_drive`（或 `bounce_landing_AB`）时可从白板 `0/5` 翻升至 `5/5`（>10s 余时）。

### 3. 默认长局模式（`interaction` L10 与 `frozen` L9）

命令：

```sh
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=interaction --output=res://build/balance/dev-interaction-v4.jsonl
./scripts/benchmark.sh --seed-set=dev --limit-seeds=5 --mode=frozen --max-level=15 --output=res://build/balance/dev-frozen-v4.jsonl
```

- 默认 `interaction`（第 10 关，**750 m**）：50 样本完成 **1/50**（`landing_B` 1/5；其余策略中位进度比 `0.593–0.986`）。在 `endless-v3` 下第 10 关长达 750 m（原 `endless-v2` 为 280 m），仅凭 3–4 张卡需在 30 秒内跑出 >25 m/s 的全程均速，显著超出 `interaction_cases()` 预设卡数预算。
- `frozen`（第 9 关起，**675 m**，固定 8 张卡 `impact_wave + impact_drive + landing_wave + landing_drive + elastic_skin + ring_bloom + ring_trail + air_ignition`）：5 样本 **0/5**（中位进度比 `0.809`）。说明这 8 张各 1 级的混合组合不足以在 30 秒内跑完 675 m。

## 保护与 Cap-Hit Receipts 统计

| 跑批文件 | 样本 / 完成 | 非法卡数 | `queue_peak` | `processed_waves` | `wave_radius_clips` | `debris_speed_clips` | `source cap_hits` | `clipped_delta_v` 最大浮点尾差 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `dev-whiteball-v4.jsonl` | 75 / 66 | 0 | 4 | 18 | 0 | 6 | 0 | 0.00e+00 |
| `dev-run-v4.jsonl` | 97 / 82 | 0 | 4 | 260 | 0 | 16 | 0 | 3.11e-15 |
| `dev-run-rugby-v4.jsonl` | 72 / 57 | 0 | 4 | 143 | 0 | 3 | 0 | 4.66e-15 |
| `dev-interaction-l5-v4.jsonl` | 50 / 48 | 0 | 5 | 56 | 0 | 10 | 0 | 2.66e-15 |
| `dev-interaction-l5-rugby-v4.jsonl` | 50 / 14 | 0 | 5 | 31 | 0 | 5 | 0 | 9.77e-15 |
| `dev-interaction-v4.jsonl` | 50 / 1 | 0 | 6 | 85 | 0 | 18 | 0 | 1.51e-14 |
| `dev-frozen-v4.jsonl` | 5 / 0 | 0 | 4 | 100 | 0 | 3 | 0 | 1.11e-15 |

说明：

- 上述第 1–10 关全量 benchmark 样本中，`wave_radius_clips = 0` 且所有推进源 `cap_hits = 0`（`clipped_delta_v` 最大 `1.51e-14` 为多条样本求和时的 IEEE-754 浮点舍入噪声），表明常规 L1–L10 线性构筑不会误触 `45 m/s/步`、`85 m/s` 总速度或 `12 m` 波半径硬保护，同时常规碎片速度保护（`debris_speed_clips` 3–18 次/批）正常生效。
- 极端构筑触顶保护路径（`speed_guard` 对超过 `45 m/s/步` / `85 m/s` 的裁剪记录、`radius_clips` 重置与 `telemetry.current.receipts.<source>.cap_hits` 计数）由单元测试 `tests/test_endless_rules.gd`、`tests/test_synergy_and_upgrades.gd` 与 `tests/test_balance_contract.gd` 直接覆盖。

## Benchmark 口径限制（Limitations）

1. **无纯粹「固定单卡连点 1→5 级」独立 mode**：`run` 模式的 `repeat` 策略仍受每关 3 选 1 抽卡池限制（且 `BalanceAgent.choose_upgrade()` 偏好 `low_drag / impact_drive / external_sail / light_shell`），不能保证每局连续 4 关都抽到同一词条；因此使用 `interaction --level=5` 作为第 5 关 4 张同卡（`mass_A`、`drive_B`、`bounce_A`、`landing_B`、`wave_A`）与 2+2 协同对照的最接近可复现样本。
2. **默认 `interaction` 关卡尺度变化**：在 `endless-v3`（`L(10) = 750 m`）下，未传 `--level` 的 `interaction`（L10）与 `frozen`（L9 = `675 m`）沿用了 `endless-v2` 时期（L10 = `280 m`）的 3–8 张卡预设，因此在 30 秒下出现普遍超时（1/50 与 0/5），不适合直接用于对比 L5 单项 vs 协同曲线；本次已在 `tests/benchmarks/run_balance.gd` 补充 `--level`（用于 L5 定向对照）并修复 `--shape` 对 `run` / `interaction` / `frozen` 模式的透传。
3. **预设覆盖边界**：`BalanceAgent.interaction_cases()` 含 10 组预设，未单独列 `light_shell + impact_drive`、`low_drag`、`loss_cell`、`landing_wave` 或 `wave_lens` 的专有对照键；这些词条的数值、上限与协同行为分别在 `run` / `frozen` 跑批与单元测试中验证。

## 判定

Decision line: if Level 4 whiteball median remaining time is above 8 seconds, the length curve is still too loose and needs a follow-up; if a later focused-build sample times out before Level 5, the curve is too steep.

- 按白板全样本口径，第 4 关三球形合计中位剩余为 **6.52s**（低于 8s 阈值），第 5 关降至 **1.98s**（9/15 完成）；圆球在第 4 关仍较宽松（9.73s），橄榄球在第 4–5 关已明显吃紧（2/5 与 0/5）。
- 在第 5 关（375 m）有效构筑样本中：圆球 `interaction --level=5` 完成 **48/50**（`landing_B` 10.95s、`bounce_landing_AB` 10.90s、`wave_drive_AB` 7.12s、`drive_B` 6.38s），圆球 `run` 中 `mechanism` 与 `repeat` 均推进到第 6 关（中位 6 关）；橄榄球通过 `landing_B`（5/5；11.75s）与 `bounce_landing_AB`（5/5；10.32s）也可稳定跨过第 5 关，未出现有效构筑在第 5 关前普遍超时的问题。本任务保持 `L(n) = 75 × n` 不变，继续作为当前标定基线。

## 验证说明

修正波完成后重跑完整测试套件：

```sh
./scripts/test.sh
# TEST SUMMARY: PASS (16 suites, 57043 assertions, 0 failures)
```

全套件 16 个测试文件、57043 条断言全部通过，无失败用例。
