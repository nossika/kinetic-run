# 物理连锁与随机短岔路 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 实现容易启动的真实物理连锁、允许不平衡的随机短岔路、15 张成长卡及十关以后仍可继续的节奏，并用正常选卡流程验证收益。

**Architecture:** 沿用 `LevelPlan → TrackPopulation → TrackGenerator3D` 的确定性计划与流式实例化，以及 `PhysicsEventGate → PhysicsEffectQueue` 的归属、去重与物理效果结算。新增小型引信状态、路线几何和动态奖励控制器，避免把所有逻辑塞进玩家脚本；先完成单遭遇和单岔路的可玩验证，再扩随机生成、奖励和完整卡池。

**Tech Stack:** Godot 4.6.2 / Jolt、GDScript、现有 `TestBase` 测试运行器与 Python 标定汇总脚本；不新增依赖。

**Spec:** `docs/superpowers/specs/2026-12-03-physical-chain-run-design.md`。设计稿与本计划一起阅读；下文“实施起点”是可调整的工程选择，不冒充已试玩的平衡结论。

## Global Constraints

- 每关固定 30 秒，无加时；撞倒数不计分、不设击杀门槛、不暂停选卡，第 10 关不是结局。
- 白板第一关有机会两三连；只需大致选边，不自动瞄准，不保证每次连锁净赚。
- 岔路尽量随机，不固定两侧职责，允许长度、风险、收益不平衡及某个种子始终存在优选侧。
- 中央是真空隙，无隐形墙、能力门票和专用跳点；有效腾空能力不能仅因经过中央而失效。
- 基础赛道不读取构筑；同种子同关重试恢复相同布局与怪物初态，不要求逐帧物理结果相同。
- 动态奖励在触发时选择合法下游位置，预告后生成，位置不追踪球；无位置时不暗换直接推进。
- 15 张：普通 8、稀有 5、传奇 2；膨胀外壳和两张传奇首轮单取，其余可重复，零有效增量退出池。
- 属性按开局基础值固定加算：质量 +50%、质量 −30%、半径 +50%；质量与尺寸独立，预览与实际裁剪一致。
- 第 6 关结算开始传奇机会，未见过则第 7 关结算保底；拒绝算见过，未持有仍可再抽。
- 暂停原地保存状态；重试回本关初态；救援不能刷新奖励资格或带来免费跨越收益。
- 现有速度、波范围等工程保护继续保留并记录裁剪；不以放大保护阈值代替高速碰撞验证。

## Review Focus

1. 同一物理步内击倒、接触、波传播和引信到期重合：每实体只爆一次，传奇只传一代，环境自爆仍有真实清障但不盗取玩家归属。（任务 1、7）
2. 引信/奖励预告进行到一半暂停、重试、坠落或对象被回收：暂停冻结，重试清空，过期对象不发奖；黏液移除不能留下永久减速。（任务 1、5）
3. 大球、偏置跳板、中央跨越和非水平路面：可视路面与碰撞一致，净空按真实形状检查，救援不把球放入空洞。（任务 3、4）
4. 球已超过奖励候选点、目标在另一分支或接近终点：不在身后、空洞或终点后生成，不持续追踪，不在失败后偷偷补速度。（任务 5、7）
5. 首次选牌、封顶属性、拒绝传奇和本关重试：候选规则可复现，保底不重复刷新，重试统计保留失败尝试。（任务 6、8、9）

## 范围与现状

这是同一玩法闭环，按依赖顺序推进，不并行改动共享的事件和赛道接口。分两道阶段检查：任务 1–3 交付小原型；体验通过后才做任务 4–9。阶段检查要求实际测量和试玩，不是额外的代码审批流程。原型不成立时先改遭遇与几何，不用扩卡池掩盖问题。

已核对的现状：
- `track_chunk_base.gd::_build_split_path()` 是整板加中央隔栏，长 32m；`has_safe_flight_region()` 把中央 `abs(x)<1.6` 判为不安全。
- `level_plan.gd` 每 64m 最多 3 条可随机访问记录，功能块长度由 `LENGTHS` 提供；`track_population.gd` 仍是固定槽位和镜像，旧测试有精确配额断言。
- `bouncer_slime.gd` 有确定性巡逻与受击转刚体行为，但没有转向预告、爆裂或短时黏液。
- 桶爆炸已有特殊自推与残骸速度，不直接复制为新怪物规则；复用波队列，而非复用桶的速度重写。
- `BuildState` 保存实际属性增量；`UpgradeDefinition` 尚无稀有度，抽卡保底把纯属性也当作“可用机制”。
- `run_balance.gd` 的 `run --shape=all` 实际只跑圆球，重试会裁掉 UI 历史；新标定必须修正采样，不能沿用后宣称三球和失败样本齐全。

## 文件与接口分工

| 文件 | 职责 |
| --- | --- |
| 新 `src/core/fuse_state.gd` | 单实体引信生效、到期与一次性引爆资格；不负责发奖 |
| 新 `src/track/entities/chain_monster.gd` | 三种怪物共享的巡逻/预告/击倒；爆裂变体先实现 |
| 新 `src/gameplay/chain_reaction_controller.gd` | 登记引信、自然爆炸与传奇传播、统一把爆炸送入现有队列 |
| 新 `src/track/route_geometry.gd` | 路线采样、两条弧形路面、支持面/落点描述 |
| 新 `src/track/encounter_planner.gd` | 基于种子的关系和摆位抽样，有限次合法性重试 |
| 新 `src/gameplay/route_reward_controller.gd` | 固定候选落点选择、预告、短带/环/黏液寿命及清理 |
| 现有 `LevelPlan` / `TrackPopulation` / `TrackGenerator3D` | 携带路线与遭遇描述、生成真实碰撞、稳定 ID、流式回收 |
| 现有卡牌、`BuildState`、`RunState`、`GameWorld3D` | 属性计算、15 卡资格、稀有度抽取与关间保底状态 |
| 现有测试与 benchmark；新三组测试/一个原型 fixture | 状态契约、真实 Jolt 场景、撞/绕与分路对照、正常长局 |

统一坐标：计划中的 `position`/路线点为 track-local（沿用现有槽位）；物理接触与 `PhysicsEventContext.world_pos` 为 world。控制器通过生成器现有转换函数跨越边界，不混用倾斜赛道与世界重力方向。新增测试 suite 必须加入 `tests/run_tests.gd::SUITES` 并由 `run()` 实际调用测试函数。

## Task 1：爆裂怪和单次引爆的真实接触闭环

**Files:** Create `src/core/fuse_state.gd`, `src/track/entities/chain_monster.gd`, `src/gameplay/chain_reaction_controller.gd`, `tests/test_chain_reactions.gd`; Modify `src/core/physics_event_context.gd`, `src/core/physics_event_gate.gd`, `src/gameplay/player_ball_3d.gd`, `src/gameplay/physics_effect_queue.gd`, `src/gameplay/game_world_3d.gd`, `src/track/entities/track_entity_factory.gd`, `src/track/track_generator_3d.gd`, `src/core/balance_config.gd`, `tests/run_tests.gd`。

**Interfaces:** `FuseState.arm(ctx: PhysicsEventContext, delay_s: float) -> bool` 返回是否首次武装；`advance(delta: float) -> bool` 返回是否已到期但不消耗资格；`try_detonate() -> bool` 原子消费资格，接触与到期都调用它，每实体只成功一次。`ChainMonster.configure(spec: Dictionary) -> void` 接收 `variant/patrol_origin/patrol_axis/patrol_half_range/initial_direction`；沿用 `on_ball_physical_impact(impulse_mag: float) -> bool` 和 `apply_shockwave(event: PhysicsEventContext, force: float) -> void`。`ChainReactionController.observe_displacement(body: RigidBody3D, ctx: PhysicsEventContext) -> void` 登记击倒归属，`observe_contact(body: RigidBody3D, other: Node, contact_world: Vector3, tick: int) -> void`、`advance(delta: float) -> void`、`reset_level() -> void` 管理引爆。工厂新增 `create_chain_monster(pos: Vector3, spec: Dictionary) -> ChainMonster`。

- [ ] **1. 写失败用例。** 新 suite 覆盖 `test_contact_and_timeout_detonate_once`（两个条件同帧，爆炸数 `assert_eq(count, 1)`）、`test_floor_rail_player_do_not_detonate`（只有摩擦/护栏/玩家接触时 `assert_eq(count, 0)`，到期后为 1）、`test_environment_chain_has_no_player_reward`（爆炸发生、奖励数为 0）。用 `PhysicsDirectBodyState3D` 取得真实接触位置，Jolt fixture 断言爆心靠近接触而非球心；断言从击倒到爆炸前没有朝目标重写线速度。
- [ ] **2. 注册并运行红测试。** `./scripts/test.sh --suite=test_chain_reactions`；确认因缺少新行为失败，不把未注册 suite 或脚本语法错误当作有效红测试。
- [ ] **3. 实现巡逻、预告和引信。** 新怪物复用现有黏土材质/形体手法；种子控制方向与范围，击倒后停止巡逻，真实冲量决定飞行。转向先预告，再反向；不读玩家位置临时改变巡逻。实施起点：预告 0.25s、引信延时 0.65s，写入 `BalanceConfig`，均待任务 2 调整；击倒阈值先沿用现有 slime 阈值。使用物理步时钟。怪物天然引信可由环境击倒启动，但奖励归属仍过现有 gate；排除触发击倒的原始接触，下一合格接触才能引爆。统一登记爆炸后再入队，接触与延时共享一次性标记。爆炸先只清路，不复制桶的自动前推和残骸定向速度。
- [ ] **4. 接入生命周期并验证。** 暂停不推进巡逻、预告和引信；新关/重试清理，流式回收解除弱引用。同一怪物自然爆炸不因重复碰撞重置；真实风力不得被错误认定为玩家击倒。运行 `./scripts/test.sh --suite=test_chain_reactions --suite=test_physics_events --suite=test_game_loop`，预期 `TEST SUMMARY: PASS` 且无脚本错误。
- [ ] **5. 提交本任务文件。** `git commit -m "feat: add physical burst monsters and single-use fuses"`；暂存仅本任务改动。

## Task 2：固定遭遇与“撞是否净赚”的原型测点

**Files:** Create `tests/fixtures/chain_run_fixture.gd`, `tests/benchmarks/run_chain_probe.gd`, `scripts/chain-probe.sh`; Modify `src/core/run_telemetry.gd`, `src/track/entities/chain_monster.gd`, `src/track/entities/slime_zone.gd`, `tests/test_chain_reactions.gd`; Create `docs/balance/physical-chain-prototype-report.md`（运行后写证据）。

**Interfaces:** `ChainRunFixture.setup_case(case_id: String, seed_value: int, shape: String, build_ids: Array[String], entry_speed: float) -> void`，`sample_result() -> Dictionary` 返回 `case_id/seed/shape/build_ids/entry_speed/completed/elapsed_s/exit_speed/falls/unique_chain_targets`。初始 case 为 `encounter_hit`、`encounter_bypass`；任务 3 加分路 case。`SlimeZone.advance_lifetime(delta: float) -> void`，静态黏液默认无限寿命；临时黏液移除时撤销对仍在其中球的减速登记。

- [ ] **1. 写失败用例。** `test_encounter_fixture_restarts_initial_state` 比较布局和巡逻初态相同；`test_temporary_slime_removal_releases_slowdown` 覆盖球在区域内过期/回收、多区域重叠；清掉一块不能抹掉另一块效果，全部移除后减速计数为 0。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_chain_reactions`，预期新行为失败。
- [ ] **3. 实现固定场景与原型入口。** 一只爆裂怪配两三个可推动目标，旁边保留绕行；固定入场与下游统一测点，统一测失败和坠落。爆裂怪在巡逻时按距离采样留下有限短时黏液，击倒后停止铺设；实施起点寿命 1.5s，并设置实例上限，不能逐帧无界生成。`chain-probe.sh` 沿用 `test.sh` 的 Godot 查找和导入方式，启动 probe；支持 `--case=encounter --seed=1001 --shape=all --entry-speed=12 --output=...`，case 会同时跑撞与绕。输入动作与速度作为实验条件写入结果，不包装成最终玩家模型。
- [ ] **4. 验证与试玩。** 跑 `./scripts/test.sh --suite=test_chain_reactions`，再运行 `./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-encounter.jsonl`。另测偏左/偏右入场和较慢/较快速度；必须是真实 Jolt 连锁，不能直接调用爆炸函数冒充成功。probe 增加 `--visible=true`：启动脚本省略 headless，fixture 带相机/灯光，使用现有侧推输入、R 重置同一案例；复用同一 `setup_case()`，不向正式玩家流程加入调试界面。记录至少一个普通侧推产生两三连且较绕行净赚的案例，也记录炸偏和亏损案例。若只增加破障数，先改接触爆心、布局和绕行成本。
- [ ] **5. 提交并记录证据。** 报告保留运行命令、输入、全部失败样本位置和现象，不给未验证的胜率；`git commit -m "test: add encounter timing probe and temporary slime lifecycle"`。

## Task 3：真实短岔路、自由腾空与安全回收

**Files:** Create `src/track/route_geometry.gd`, `tests/test_route_geometry.gd`; Modify `src/track/track_chunk_base.gd`, `src/track/track_generator_3d.gd`, `src/track/level_plan.gd`, `src/core/physics_event_gate.gd`, `src/gameplay/player_ball_3d.gd`, `tests/fixtures/chain_run_fixture.gd`, `tests/benchmarks/run_chain_probe.gd`, `tests/test_ring_upgrades.gd`, `tests/test_streaming_track.gd`, `tests/run_tests.gd`。

**Interfaces:** `RouteGeometry.sample(branch: Dictionary, distance_m: float) -> Transform3D`；branch 描述为 `id/points: PackedVector3Array/widths: PackedFloat32Array/arc_length`，采样距离沿路面弧长。记录新增 `branches: Array[Dictionary]` 和 `reward_candidates: Array[Dictionary]`，旧记录默认空数组。`TrackChunkBase.build_from_record(record: Dictionary) -> void` 由生成器调用，旧 `build_chunk()` 保留用于旧类型。`RouteGeometry.contains_flight(local_pos: Vector3, record: Dictionary) -> bool` 只描述飞行空间，不冒充地面支撑。

- [ ] **1. 写失败用例。** `test_fork_has_two_surfaces_and_real_gap` 用射线验证两侧支撑且中间无地板/隔栏；`test_central_crossing_keeps_ignition` 断言合格跨越仍触发一次点火；`test_fork_fall_rescue_returns_supported_anchor` 断言救援落点有地面且不前移跳过岔路。大球用最大半径及三种真实碰撞形状跑净空；偏置起跳接可达落点。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades`。
- [ ] **3. 实现一处两条弧形路面。** 沿采样中心线构造连续路面和匹配碰撞，保留入口/出口宽平区；禁止用整板遮住中央。先用单个固定描述验证几何，任务 4 才扩抽样。前后进度用轴向长度，球实际路程用弧长；不破坏 `LevelPlan` 的分段随机访问和末尾不截断功能块规则。把固定类型空中禁区替换为路线几何可达空间，覆盖从入口/斜跳台到另一侧的中央空间；保留落入深渊、终点外和救援时的能力抑制。救援锚点必须来自实际支撑面，不按 `x=0` 放回空隙。
- [ ] **4. 跑真实岔路对照。** probe 增加 `--case=fork`，生成 `fork_left/fork_right/fork_cross`；以白板、轻球喷口、重球震地对照，卡数与初始参数写入结果（仅局部诊断，不用于长局胜率）。命令 `./scripts/chain-probe.sh --case=fork --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-fork.jsonl`。记录正常约 2s、慢球约 3s 的实测分布并调长度；不要求两侧等时或三种球选不同侧。验证入口镜头能看见遭遇和汇合平台，真实跨越不被隐形碰撞挡住。
- [ ] **5. 回归、阶段检查与提交。** `./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades --suite=test_streaming_track --suite=test_track_generator`；旧“中央必须关闭能力”的断言改成上述跨越与真坠落两组，同步迁移整板/中央护栏的旧几何断言。更新原型报告，只有任务 2 撞击收益与任务 3 可读/可走成立才继续扩展；`git commit -m "feat: build real short forks with free aerial crossing"`。

## Task 4：按关系抽样的遭遇和随机岔路

**Files:** Create `src/track/encounter_planner.gd`; Modify `src/track/level_plan.gd`, `src/track/track_population.gd`, `src/track/route_geometry.gd`, `src/track/track_generator_3d.gd`, `src/core/balance_config.gd`, `tests/test_level_plan.gd`, `tests/test_route_geometry.gd`, `tests/test_streaming_track.gd`, `tests/test_track_generator.gd`。

**Interfaces:** `EncounterPlanner.plan(record: Dictionary, level: int, seed_value: int) -> Dictionary` 返回 `branches/slots/reward_candidates/opportunities`，不接收 `BuildState`。`EncounterPlanner.validate(record: Dictionary) -> Array[String]` 返回可通行/净空/落点错误；`RouteGeometry` 供 planner 与实例化共用几何。候选字段统一为 `id/kind/branch_id/position/forward/clearance_radius/chunk_index`，其中 `kind` 为 `ground` 或 `air`，`forward` 是 track-local 单位向量。

- [ ] **1. 写失败用例。** 同种子、不同访问顺序、不同构筑得到相同计划；所有实体 ID 唯一。开发种子内去除镜像和位移后的布局签名仍有多种关系：瓶阵横排/斜列/分簇、箱桶独立、偏置起跳。加入两侧明显不等长/不等收益且 `validate()` 为空的合法 fixture，禁止校验器以“不平衡”拒绝。各路线支撑连续、落点可达、末段不截掉汇合平台。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_level_plan --suite=test_route_geometry`。
- [ ] **3. 替换固定配方。** 按关卡、区块、规则版本派生局部 RNG，分别抽路形、机会关系和摆位，再做净空与反应距离校验；候选失败有限次重抽（实施起点 16 次），最终回退简单可通行几何并记原因，不无限循环。独立抽两边，不命名“战斗侧/安全侧”，不补齐对称奖励。保留现有 64m 随机访问骨架，短岔路的实际轴向长度由记录携带，空余补安全直段；第 4 关起开放分岔，第一关保留可启动连锁的机会。`get_opportunities()` 从有限前段真实计划获得，不继续无条件声称所有能力都有场景；基础计划应提供首次机制可用机会，不以持有卡来改图。规则版本更新为 `physical-chain-v1`。
- [ ] **4. 回归。** `./scripts/test.sh --suite=test_level_plan --suite=test_route_geometry --suite=test_streaming_track --suite=test_track_generator`。迁移旧精确槽位数和左右职责断言为合法性、确定性、非镜像多样性及有界生成；保留终点长度、稳定 ID 和窗口上限测试。未参与调参种子只验通行结构，不根据其收益反复调布局。
- [ ] **5. 提交。** `git commit -m "feat: generate varied encounters and asymmetric random forks"`。

## Task 5：固定落点的动态奖励与另外两种怪物

**Files:** Create `src/gameplay/route_reward_controller.gd`, `tests/test_route_rewards.gd`; Modify `src/track/entities/chain_monster.gd`, `src/track/entities/boost_pad.gd`, `src/track/entities/aerial_bonus_ring.gd`, `src/track/entities/slime_zone.gd`, `src/track/track_generator_3d.gd`, `src/gameplay/game_world_3d.gd`, `src/track/encounter_planner.gd`, `src/core/run_telemetry.gd`, `tests/test_game_loop.gd`, `tests/run_tests.gd`。

**Interfaces:** `RouteRewardController.request(kind: String, source_id: String, branch_id: String, ball_local: Vector3, velocity_local: Vector3, candidates: Array[Dictionary], parameters: Dictionary) -> bool`；返回是否接受并锁定落点，支持 `boost/ring/slime`。`advance(delta: float) -> void`、`reset_level() -> void`、`retire_chunk(chunk_index: int) -> void`；控制器挂在会随世界暂停的节点下。参数含预告、寿命及实际推进值，稳定 ID 由 source ID 和奖励序号派生。

- [ ] **1. 写失败用例。** `test_reward_locks_position_after_request` 在预告期/生成后改变球速度，位置保持相同；`test_reward_rejects_behind_gap_other_branch_and_finish` 返回 false 且球速度不变；`test_reward_lifecycle_pause_retry_retire` 验证寿命冻结、重试清空、回收无悬空回调；同源重复请求只接受一次。倾斜赛道上检查带朝向与真实路面一致。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_route_rewards`。
- [ ] **3. 实现落点选择与实体。** 在触发快照中排除身后/错误分支/净空不足的候选，按速度、预告延迟和可达路径选附近下游点；同分用稳定 ID 排序。只有具备合法地面支撑或已验证起跳—落点关系的候选才能接受，不能只按欧氏距离。加速怪和星环怪分别请求对应机会，使用形体/标识区分，不只换颜色；没有位置记 `reward_no_slot`。复用现有收集扫掠和基础推进机制，固定冲量与质量无关速度源继续区分；重叠带不能通过多个物理回调重复奖励。黏液使用任务 2 生命周期，控制器统一承担动态对象清理。
- [ ] **4. 验证。** `./scripts/test.sh --suite=test_route_rewards --suite=test_entities --suite=test_game_loop --suite=test_streaming_track`。在原型遭遇中人工验证预告看得懂、正常撞法能接到奖励、高速时不会等预告结束才在球后方生成；记录无落点率和实际领取率。
- [ ] **5. 提交。** `git commit -m "feat: add reachable fixed rewards for chain monsters"`。

## Task 6：普通与稀有成长、实际预览和铺路滚筒

**Files:** Modify `src/upgrades/upgrade_definition.gd`, `src/upgrades/upgrade_catalog.gd`, `src/upgrades/upgrade_effects.gd`, `src/core/build_state.gd`, `src/core/stat_sheet.gd`, `src/core/physics_synergy_bus.gd`, `src/gameplay/game_world_3d.gd`, `src/gameplay/route_reward_controller.gd`, `src/ui/upgrade_draft_panel.gd`, `tests/test_upgrade_state.gd`, `tests/test_upgrade_ui.gd`, `tests/test_synergy_and_upgrades.gd`, `tests/test_loss_cell.gd`, `tests/test_route_rewards.gd`。

**Interfaces:** `UpgradeDefinition.rarity: String = "common"`、`base_fraction: float = 0.0`；`BuildState.get_base_stat(key: String) -> float` 返回开局底盘值；`UpgradeEffects.nominal_increment(def: UpgradeDefinition, build: BuildState) -> float`；将 `clipped_increment(def, stats)` 改为 `clipped_increment(def: UpgradeDefinition, build: BuildState) -> float` 并更新所有调用。新增卡 ID `road_roller`。传奇 ID 在任务 7 实现前不进入抽选。

- [ ] **1. 写失败用例。** 对 1.5kg 底盘，两次配重后 `assert_approx(mass, 3.0)`；无关升级/重算不改变基础值；半径 0.55 一次膨胀为 0.825，质量不变，之后不再可选。三种底盘分别验证 ±基础百分比、上下限裁剪和相反升级的实际历史；预览与实际完全一致。`test_landing_rank_keeps_gravity` 断言落地升阶不改变空中重力。`test_road_roller_limits_segment_burst` 同段多目标不连续铺满路线。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_upgrade_state --suite=test_upgrade_ui --suite=test_route_rewards`。
- [ ] **3. 更新属性和 13 张普通/稀有卡。** 名单严格按规格；去掉六张退出卡的抽选入口和其自动生成调用，迁移依赖旧卡的测试/benchmark，不误删仍有效的反弹事件与电容释放。基础空中修正保持各底盘可用，移除抽卡购买依赖。共用预览/资格/应用的真实增量计算，不能修改共享卡定义适配单局基础值。震波范围随自身等级增长并保留 12m 工程上限；实施起点每级 +25% 基础半径，作用仅于该卡。铺路滚筒使用任务 5 请求短带，按稳定 64m segment ID 限制同段连发，首轮一次/段，升级先增强带收益而非增加连发。电容保留现有充放契约，增加充能/释放可见反馈；所有临时带推进纳入真实收益记录。
- [ ] **4. 验证。** `./scripts/test.sh --suite=test_upgrade_state --suite=test_upgrade_ui --suite=test_synergy_and_upgrades --suite=test_loss_cell --suite=test_route_rewards`。运行现有 `tests/fixtures/render_upgrade_ui.gd` 的截图流程，人工检查新卡和裁剪值可读；不把新增等级显示当成有效收益。
- [ ] **5. 提交。** `git commit -m "feat: revise physical upgrades and add road roller rewards"`。

## Task 7：传奇接力与单串星环的交互边界

**Files:** Modify `src/gameplay/chain_reaction_controller.gd`, `src/core/fuse_state.gd`, `src/core/physics_event_context.gd`, `src/gameplay/physics_effect_queue.gd`, `src/gameplay/player_ball_3d.gd`, `src/gameplay/game_world_3d.gd`, `src/gameplay/route_reward_controller.gd`, `src/track/entities/aerial_bonus_ring.gd`, `src/track/track_generator_3d.gd`, `src/upgrades/upgrade_catalog.gd`, `src/upgrades/upgrade_effects.gd`, `tests/test_chain_reactions.gd`, `tests/test_ring_upgrades.gd`, `tests/test_route_rewards.gd`。

**Interfaces:** 新卡 ID `fuse_relay`、`ring_runway`，`max_rank=1`。`PhysicsEventContext` 新增 `relay_root_id: String`、`relay_generation: int = -1`，不借用/覆盖自然归属的 root。`ChainReactionController.set_relay_enabled(enabled: bool) -> void`；`RouteRewardController.request_ring_run(parent_id: String, branch_id: String, ball_local: Vector3, velocity_local: Vector3, candidates: Array[Dictionary], trail_rank: int) -> bool`，返回是否一次性创建合法串环计划。

- [ ] **1. 写失败用例。** 直接撞飞 A→炸飞 B/C，只给一个后继引信，B 后续不能再传；同实体每关不能重新武装；A 是爆裂怪时只爆一次，但周围爆裂怪可以各自自然爆。环境连爆不得启动传奇。星环组合测试：一次普通环只生一串，追击/串环均不再生串，兼有尾迹时不额外生成独立追击环；末端落地清场只触发一次，未穿到末环不得提前获得终点清场。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_chain_reactions --suite=test_ring_upgrades --suite=test_route_rewards`。
- [ ] **3. 实现传奇。** 第一个爆炸只在实际被炸飞且有资格的目标中按稳定 ID 选择一个后继，不能从整个波范围任取静止目标。自然引信与传奇合并到同一单次爆炸，合并保留已赋予的一代传播资格，自然波不能重新取得起始资格。波队列仍保留物理传播、去重、跨帧预算和回收检查。星环新增明确来源 `MONSTER/RUNWAY`，保留原 BASE/TRAIL 语义；所有来源分派改为枚举处理，移除三项数组索引假设。BASE/MONSTER 是普通触发源，RUNWAY/TRAIL 不是。实施起点一串 3 个宽环；尾迹沿用每级 +2m/s 增益增强这串，不另刷一串，具体数量/宽度可在试玩调整。预先选择全串与末端合法落点，不能构成合法串则拒绝并记原因；穿过末环后下一次有效落地清开实际落点，坠落/换关清除待释放状态。
- [ ] **4. 验证与加入卡池。** 上述 suites 全绿后才把两张加入抽选，验证卡池最终 `assert_eq(size, 15)` 和 8/5/2 分类。人工看清接力第一代/第二代及最后落地反馈；高速穿环使用现有扫掠，时间仍不变。
- [ ] **5. 提交。** `git commit -m "feat: add bounded fuse relay and single-chain ring runway"`。

## Task 8：关间出牌、传奇保底与原地继续/重试

**Files:** Modify `src/core/run_state.gd`, `src/upgrades/upgrade_catalog.gd`, `src/upgrades/upgrade_effects.gd`, `src/gameplay/game_world_3d.gd`, `src/core/run_telemetry.gd`, `tests/test_game_loop.gd`, `tests/test_upgrade_state.gd`, `tests/test_upgrade_ui.gd`。

**Interfaces:** `RunState.legendary_seen: bool`、`first_legendary_offered_level: int`、`first_legendary_taken_level: int`；`UpgradeCatalog.roll_draft_choices(rng: RandomNumberGenerator, count: int, build: BuildState, opportunities: Dictionary = {}, cleared_level: int = 1, legendary_seen: bool = false) -> Array[UpgradeDefinition]`。`UpgradeEffects.is_standalone_mechanism(def: UpgradeDefinition, opportunities: Dictionary) -> bool` 排除纯属性，独立于 `works_now()`。

- [ ] **1. 写失败用例。** 首次三选一至少一张当前可用的独立机制，纯属性不能占满三槽；未到时点无传奇；第 7 关结算且从未见过时必有传奇。拒绝后 `legendary_seen=true`，未持有仍 eligible，持有后退出。同种子同 cleared_level 与相同见过状态候选可复现，重试不增加选卡次数、不刷新保底；新局清空状态。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_game_loop --suite=test_upgrade_state`。
- [ ] **3. 实现抽取与记录。** 权重放配置，实施起点普通:稀有:传奇为 8:3:1，前五次结算传奇禁用；第六次允许正常机会，第七次按见过状态替换一槽保证展示，权重待标定。保证最多三张不同卡，封顶/无效退出，卡池不足沿用可继续。展示时写见过，领取时写拿到，二者分开；保底状态不受本关重试影响。选择只改候选概率，不反向调整地图。把动态引信/预告/环状态纳入暂停与重试整体验证。
- [ ] **4. 验证。** `./scripts/test.sh --suite=test_game_loop --suite=test_upgrade_state --suite=test_upgrade_ui --suite=test_chain_reactions --suite=test_route_rewards`。首张机制保证以真实 next-plan 机会为依据，不通过虚构机会让测试通过。
- [ ] **5. 提交。** `git commit -m "feat: add progression-aware drafts and legendary offer guarantee"`。

## Task 9：长度曲线、完整尝试记录与三球长局标定

**Files:** Modify `src/core/balance_config.gd`, `src/core/run_telemetry.gd`, `src/gameplay/game_world_3d.gd`, `tests/benchmarks/run_balance.gd`, `tests/benchmarks/balance_sample.gd`, `tests/benchmarks/balance_agent.gd`, `scripts/summarize-balance.py`, `tests/test_balance_contract.gd`, `tests/test_endless_rules.gd`, `tests/test_game_loop.gd`, `README.md`; Create `docs/balance/physical-chain-run-report.md`。

**Interfaces:** benchmark 新参数 `--retries-per-level=N`，默认 0；`--shape=all` 真正迭代三形状。尝试记录增加 `run_id/shape/policy/attempt_index/retry_budget/reached_level/legendary_offer_level/legendary_taken_level/legendary_used_levels/input_active_s/input_changes`。原始结果逐次写 JSONL，不随 UI history 回滚。长度继续通过 `BalanceConfig.length_for_level(level: int) -> float` 唯一导出。

- [ ] **1. 写失败用例。** `test_retry_preserves_failed_attempt_records` 失败→重试成功两条都存在，首次口径仍失败；`test_run_sampling_covers_three_shapes` 校验 all 的三形状；长度严格增长、30 秒不变、第 10 关后仍继续、终点与计划一致。用合成 benchmark 结果验证“进入 11”指完成 10 后启动 11，与完成 11 分开；早于 6 淘汰也在分母内。
- [ ] **2. 运行红测试。** `./scripts/test.sh --suite=test_balance_contract --suite=test_endless_rules --suite=test_game_loop`。
- [ ] **3. 修正采样流程与长度入口。** 正常 run 通过 `select_draft_upgrade()` / `continue_without_upgrade()` 领取，不直接给 bus 塞卡跳过 RunState；重试使用真实 `retry_current_level()`。删除 frozen/interaction 中已退出卡预设；预设只作同次数对照，不替代 run。先保留早段长度基线，依据任务 2–3 加正常构筑的有效距离拟合连续分段线性曲线，中后段斜率降低；将拐点与斜率集中配置，最终数字和推导写报告。禁止按种子/构筑动态改长度、降低时钟速度或加时间。
- [ ] **4. 建立正式标定口径。** 先写报告的实验协议：首次挑战每关 0 重试；有限重试对照起点为每关最多 2 次，属于实验条件而非游戏限制；按三球形、random/repeat/mechanism 策略分组，未调参种子 2001–2030 留作一次独立评估。记录真人熟练度和实际侧推时长/变化数。规格尚未确定的“较大机会”和“少量操作”不擅自宣告达标；在正式验收前与用户确定目标比例及真人测试口径，代码和局部验证不因此停工。
- [ ] **5. 运行开发标定，再运行独立验证。** 开发命令 `./scripts/benchmark.sh --seed-set=dev --mode=run --shape=all --max-level=15 --retries-per-level=0 --output=res://build/balance/chain-dev-run.jsonl`；独立命令替换为 `--seed-set=holdout` 与对应输出，再以 `--retries-per-level=2` 跑有限重试对照。仅在任务 9 实现新参数后使用这些命令；先少量种子确认输出格式，再跑完整集合。`python3 scripts/summarize-balance.py build/balance/chain-dev-run.jsonl` 应输出三球分组、到达 11 比例、早期淘汰、传奇出现/拿到/实际使用关数、裁剪和生成失败率；保留所有原始失败。
- [ ] **6. 完整回归与人工验收。** `./scripts/test.sh` 预期 `TEST SUMMARY: PASS`，`./scripts/build-web.sh` 使用匹配导出模板完成构建（模板不可用则如实标注未验证，不宣称 Web 通过）。真人验证普通侧推连锁、随机岔路读图、传奇成型后多关使用、暂停和重试；将数值、失败类型和截图/录像位置写报告。独立种子失败不能反复调后仍称“未参与调参”；需要修复则保留原失败结果并另留验证集。
- [ ] **7. 更新说明并提交。** README 改为新卡池、规则版本及实际标定长度；明确旧报告只作历史基线。`git commit -m "feat: calibrate long-run progression with complete retry telemetry"`。

## 执行与交付检查

- 开始实现时先按 worktrees 技能检查当前检出；规划阶段不切分支、不改产品代码。当前设计稿是未跟踪文件，实施前将设计稿和本计划纳入同一工作分支，保留用户已有文件。
- 每任务的提交前先检查实际变更并暂存明确文件，不使用无差别 `git add .`。每个测试步骤以行为断言和真实场景为主，不测试源码字符串或仅复述字段名。
- 覆盖核对：怪物/连锁→1–2；随机场地/短分岔/自由飞越→3–4；动态奖励→5；属性/卡池/升阶→6–7；出牌节奏→8；长局/三球/重试统计→9。暂停和回收跨 1、3、5、8 验证。
- 任务 1–3 后交付可玩原型与实测报告；任务 4–9 后交付完整正常选卡流程与长局报告。没有真人试玩或目标比例尚未确认时，明确标记“自动测试通过、体验/长局验收待完成”，不把代码完成等同玩法目标达成。
