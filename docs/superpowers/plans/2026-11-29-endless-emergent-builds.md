# 无尽关卡与18个涌现词条 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将当前物理跑酷改为严格30秒、前五关白板可过、以长度递增的无尽关卡，并提供18个可解释且能自然交互的词条。

**Architecture:** 保留现有Godot场景、实体与美术，以持久构筑状态和纯效果计算统一升级/预览；真实接触先归一，再统一结算推进、储能和有来源的物理连锁。赛道拆为确定性的基础计划、独立星环修饰和有界实例化，HUD读取实际计划与统计。各任务按依赖顺序落地，不并行维护两套玩家可见规则。

**Tech Stack:** Godot 4.6+ / GDScript / Jolt Physics / GL Compatibility / 现有TestBase测试框架 / Web导出。

**Spec:** [无尽关卡与物理涌现构筑设计](../specs/2026-11-28-endless-emergent-builds-design.md)，包含§8.4三个新增词条；旧九关规格已废止。

## Global Constraints

- 每关严格30.0秒，不继承、不增加时间；坠落1.2秒拉回等待期间继续计时。
- 关号无设计上限；L(n)=120+20(n-1)（1～5关），之后L(n)=200+25(n-5)，具体长度可按白板验证调整。
- 第六关后仅靠长度增加主难度，不按构筑加难，不随级数提高单位密度、风强度或物体质量。
- 18个通用词条，无职业/核心/套装ID判定；新增三个单级唯一词条，追击环不再产环。
- 原子参数、公式和边界以规格§7～§10为准；同卡S(r)=sqrt(r)，实际零收益退出池。
- 同一真实动作不因多回调重复计奖；允许跨不同目标连锁；每目标每关一次破障奖励。
- 总速度85m/s、每物理步额外自推合计+45m/s、碎片32m/s、卡牌波半径12m是安全保护，必须记录命中。
- 1280×720可读；保留现有形状、双键与鼠标操作、3D选球预览；不添加依赖或新美术。
- 不把自动代理替代真人体验验收；无法完成的人工项目必须在报告中保留。

## Review Focus

- 高速跨越终点但本帧时间恰好归零：应超时；在通行范围外横穿终点平面不能过关（Task 2/4）。
- 升级预览反复切换、属性部分触顶再反向修改：不得改真实状态/RNG，不得产生隐藏数值债务（Task 1/5/11）。
- 同步接触、连锁队列超64事件以及回收实体：不重复计奖、不无限递归、不复活失效对象（Task 6/8）。
- 追击环与普通环同帧被收集、暂停后恢复、救援时仍在空中：追击环不产环，点火不重置，时间不增加（Task 10）。
- 后半程同等选卡次数对照及高关数窗口移动：失败样本不能被统计丢弃，实体与计划缓存不能随总关长无界增长（Task 4/12）。

## Baseline and Execution

2026-11-29，在`2c982c0`上执行Godot 4.6.2 headless基线：7 suites / 2499 assertions / 0 failures。引擎打印一次macOS系统证书读取错误；不是测试断言失败。工作区原先干净，当前在普通checkout的main上，与origin/main一致。

本计划尚未执行。执行时从此基线创建`codex/endless-emergent-builds`分支；是否使用额外worktree与执行方式一并由用户选择。不要在main直接开始大范围实现。没有依赖安装步骤。

本项目各部分共享事件和计划接口，使用一份顺序计划；不把18词条、赛道或UI作为可单独宣告整体完成的子项目。每个任务只提交该任务文件；不自动推送/合并尚未验收的实现。

## File Map and Shared Contracts

新增文件：
- `src/core/balance_config.gd`：规则版本、距离公式常量、物理边界及试验参数。
- `src/core/build_state.gd`：底盘、等级、实际属性增量历史；可复制的构筑快照。
- `src/core/run_telemetry.gd`：逐关数据和带来源的实际收益；只保存有限滚动事件，聚合记录不重复保存每帧。
- `src/upgrades/upgrade_effects.gd`：纯公式、能力标签、预览结果，供运行与UI共用。
- `src/track/level_plan.gd`：精确长度与按需生成的区块/槽位记录。
- `src/track/track_population.gd`：从现有生成器提取实体槽位与布置，接受配额，停止自主按等级加密。
- `src/core/physics_event_gate.gd`：事件去重、接触资格、稳定ID来源归属。
- `src/core/loss_cell.gd`：电容容量、每目标尝试与同帧旧余额释放/新充能。
- `src/gameplay/physics_effect_queue.gd`：按步自推汇总、按帧64项的衍生波队列与实际收据。
- `tests/fixtures/physics_fixture.gd`：可复用的受控碰撞/落地/环接触测试环境。
- `tests/test_endless_rules.gd`、`test_level_plan.gd`、`test_streaming_track.gd`、`test_upgrade_state.gd`、`test_physics_events.gd`、`test_loss_cell.gd`、`test_ring_upgrades.gd`、`test_upgrade_ui.gd`：对应行为契约。
- `tests/benchmarks/run_balance.gd`、`balance_agent.gd`、`scripts/benchmark.sh`：与单元测试分离的真实物理基准。

保留并修改`StatSheet`、`RunState`、`PhysicsEventContext`、`PhysicsSynergyBus`、`UpgradeDefinition/Catalog`、`PlayerBall3D`、`GameWorld3D`、赛道实体与现有UI；不用新框架重写已有美术代码。

Dictionary是显式边界数据，不允许下游自行猜字段：
- `UpgradePreview`：`id:String, title:String, level_before:int, level_after:int, eligible:bool, reason:String, actual_stat_deltas:Dictionary, primary_lines:Array[String], tradeoff:String, example:Dictionary, capabilities:Array[String]`。
- `ChunkRecord`：`index:int, id:String, type:String, entry_z:float, length:float, exit_z:float, slots:Array[Dictionary]`；slot含稳定`id/type/local_pos`及场景配置。
- `EffectIntent`：`kind:String, source_id:String, root_event_id:String, entity_id:String, impulse_ns:float, position:Vector3, radius:float, event_context:PhysicsEventContext`；非相关字段使用默认值。
- `EffectReceipt`：`source_id:String, requested_delta_v:float, applied_delta_v:float, clipped_delta_v:float, cancelled_reason:String`。
- `LevelReport`：`level:int, length_m:float, elapsed_s:float, remaining_s:float, completed:bool, progress_m:float, falls:int, event_counts:Dictionary, receipts:Dictionary, rule_version:String`；没有bonus_time字段。

### 初始可调参数（实施者决定，未宣称已平衡）

三个新增词条此前留作待标定：先用`RING_BLOOM_CHANCE=0.50`（每个独立合法额外环槽位）、`AIR_IGNITION_DELAY=0.80s`、`AIR_IGNITION_DELTA_V=4m/s`、`TRAIL_LIFETIME=2.50s`。追击环前方距离`clamp(v_forward*0.60,8,24)m`，按同一次采样的飞行趋势选择可追赶安全位置；参数均集中在BalanceConfig，实测修改须记录。星环繁殖可能在某关未额外生成环，UI不得保证固定数量。

初始窗口前方240m、后方80m，另加包含最后安全复位点的区块；距候选回收对象的所有活跃交互/波范围外才可回收。窗口常量可按性能验证修改，不能裁掉合法复位点或引入重生刷奖。

---

### Task 1: 可信底盘与可定位的测试入口

**Files:** 修改`src/core/stat_sheet.gd`、`src/core/physics_synergy_bus.gd`、`src/core/starter_ball_catalog.gd`、`tests/test_core_stats.gd`、`tests/run_tests.gd`、`scripts/test.sh`；创建`src/core/balance_config.gd`。

**Interfaces:** `StatSheet.reset_modifiers() -> void`仅清修饰，新增`reset_all() -> void`清底盘；`copy_sheet() -> StatSheet`深复制。`BalanceConfig.RULE_VERSION:String`与规格所列常量。测试runner新增`--suite=<basename>`参数，仍保留无参数全量运行。

- [ ] 写失败用例`test_base_overrides_survive_upgrade_rebuild`：base mass=3.2/radius=.70/bounce=.70/damp=.24，应用不修改这些值的卡，重复重算仍相同；`reset_all()`后才回默认值。另验证三个形状跨种子模板固定、涂装仍可变化。
- [ ] 用当前headless命令确认此回归失败原因是base被清除，不是无法加载脚本。为runner过滤加入未知suite非零退出检查。
- [ ] 实现上述接口与固定底盘模板；更新bus新局清理调用，修改测试入口使`./scripts/test.sh --suite=test_core_stats`可用。Godot日志默认写`build/logs/`，导入失败不能再用`|| true`吞掉。保留旧卡到Task 5完成，不在本任务混入新抽卡语义。
- [ ] 运行`./scripts/test.sh --suite=test_core_stats`及`./scripts/test.sh`；期望0 failures。记录新增断言数与基线变化。
- [ ] 提交：`fix: preserve starter ball stats when rebuilding upgrades`。

### Task 2: 严格30秒与无尽关卡状态

**Files:** 修改`src/core/run_state.gd`、`src/gameplay/game_world_3d.gd`、`src/core/physics_synergy_bus.gd`、`src/upgrades/upgrade_catalog.gd`、`src/track/entities/aerial_bonus_ring.gd`、`src/track/track_generator_3d.gd`、受影响旧测试；创建`src/core/run_telemetry.gd`、`tests/test_endless_rules.gd`。

**Interfaces:** `RunState.target_length_for_level(level:int)->float`使用新曲线；删除`add_bonus_time`及MAX_LEVEL_TIME。`RunTelemetry.begin_level(level:int,length_m:float)->void`、`record_event(name:String,source_id:String)->void`、`record_receipt(receipt:Dictionary)->void`、`finish_level(completed:bool,elapsed_s:float,progress_m:float)->Dictionary`。`GameWorld3D`统一在模拟步中扣时间后决定胜负。

- [ ] 写失败测试：`[L(1),L(5),L(10),L(50)]=[120,200,325,1325]`；level 9/49/99过线均能继续；剩余0.01秒跨越终点且delta=.02时失败；同一环重复触发不增加时间；暂停不推进；坠落等待照常扣时。
- [ ] 运行`./scripts/test.sh --suite=test_endless_rules`确认旧曲线/加时/过线优先级断言失败。
- [ ] 移除所有加时信号/字段/调用，临时从旧池移除`smash_chrono`直到Task 5整体替换。环信号改为`ring_collected(ring:AerialBonusRing)`，世界收集事件只统计。过线信号变成待判断标记，不直接绕过计时。接入无副作用统计，每关只结算一次报告。
- [ ] 运行相关新旧suite与全量；将旧“环+0.8s”“45秒上限”断言改为新契约，不放宽其他几何/物理断言。
- [ ] 提交：`feat: enforce thirty second endless rounds`。

### Task 3: 精确长度与基础关卡计划

**Files:** 创建`src/track/level_plan.gd`、`src/track/track_population.gd`、`tests/test_level_plan.gd`；修改`src/track/track_generator_3d.gd`、`src/track/track_chunk_base.gd`、`src/track/entities/track_entity_factory.gd`、`tests/test_track_generator.gd`。

**Interfaces:** `LevelPlan.create(level:int,run_seed:int)->LevelPlan`（static）；属性`level,run_seed,total_length,start_z,finish_z`（start_z=-1.5，finish_z=start_z-total_length，进度=start_z-current_local_z）；`chunk_at(index:int)->Dictionary`、`records_in_range(from_m:float,to_m:float)->Array[Dictionary]`、`get_opportunities()->Dictionary`。`TrackPopulation.populate(chunk:TrackChunkBase,record:Dictionary)->Array[Node3D]`。`TrackChunkBase.build_safe_straight(entry_z:float,length_m:float)->void`负责可变长无危险补段。

- [ ] 写失败测试：100种子×1～10关，计划总长严格等于L(n)，相邻exit_z=entry_z，完整跳台/落地点不被截断；level6与level50每100m配比相同，仅末段余数可差1；不出现跨缝刚体重叠；同种子无论请求chunk顺序如何结果相同。
- [ ] 运行`./scripts/test.sh --suite=test_level_plan`确认缺少计划接口；保留原生成器几何回归。
- [ ] 实现固定长度片段的懒计划：按可寻址的100m预算段生成有完整连接的块序列，完整预算段固定最多4条记录（3个完整功能块加安全补段），不足100m的终段只放得下的完整块并补齐；稳定chunk索引由预算段和段内槽号派生，不为查询远处遍历全部前段；等级1～5使用规格教学约束。七块长仍为26/30/24/32/28/26/30m，必要时跨预算段计配额，不切功能块。从原`_populate_*`提取现有槽位资产，取消level密度增长/无限概率加风。每slot分配稳定ID；新方法不使用已持有卡。
- [ ] 运行计划、track_generator、entities suite及全量；输出各关实际长度与资源计数快照，期望与计划一致。
- [ ] 提交：`feat: plan exact length tracks with fixed resource density`。

### Task 4: 有界赛道实例化与可靠终点

**Files:** 修改`src/track/track_generator_3d.gd`、`src/gameplay/game_world_3d.gd`、`src/gameplay/player_ball_3d.gd`、`tests/test_track_generator.gd`、`tests/test_game_loop.gd`；创建`tests/test_streaming_track.gd`。

**Interfaces:** `TrackGenerator3D.generate_track(level:int,run_seed:int)->Dictionary`保留方法名但统一接收原始run_seed，并持有`plan:LevelPlan`；世界与所有测试调用同步改为传run_state.run_seed，不再在调用前derive_track_seed，防二次派生与预览不一致；`update_window(progress_m:float,safe_progress_m:float)->void`；`has_safe_flight_region(local_pos:Vector3)->bool`；`crosses_finish(previous_local:Vector3,current_local:Vector3,ball_radius:float)->bool`。`active_chunks/entities`只代表当前窗口，测试不得假定为整个关卡。

- [ ] 写失败测试：相同高关计划，先访问近处再远处与直接访问远处布局一致；1,000,000关启动不生成百万级节点；固定窗口active count有界；最后安全复位区块保留；移出再进入区域不重生已消费目标；85m/s扫掠穿越有限终点范围能判定，在范围外不能通过。
- [ ] 运行`./scripts/test.sh --suite=test_streaming_track`记录当前一次性生成/无限横向过线的问题。
- [ ] 用Task 3按需records管理实例，采用240m/80m初始窗口；维护已访问进度与消费ID，保留复位锚点和活跃物理影响。无合法承重面时不更新安全锚点，防把缺口中心当复位点。终点平面与实际通行边界采用扫掠检测，所有完成路径都回到Task 2的计时判断。
- [ ] 运行streaming、ball、game_loop与全量；检查启动内存/节点数量随总关长基本不变，实际窗口扩展正常。
- [ ] 提交：`feat: stream endless tracks and validate finish crossings`。

### Task 5: 18词条数据、持久增量、抽卡与预览

**Files:** 创建`src/core/build_state.gd`、`src/upgrades/upgrade_effects.gd`、`tests/test_upgrade_state.gd`；修改`src/core/stat_sheet.gd`、`src/core/physics_synergy_bus.gd`、`src/upgrades/upgrade_definition.gd`、`src/upgrades/upgrade_catalog.gd`、`src/gameplay/game_world_3d.gd`、现有upgrade/core/game_loop测试。

**Interfaces:** `BuildState.set_starter(def:StarterBallDefinition)->void`、`get_level(id:String)->int`、`apply_upgrade(def:UpgradeDefinition)->Dictionary`、`copy_state()->BuildState`、`rebuild_stats()->void`；持有`stats:StatSheet, levels:Dictionary, history:Array[Dictionary]`。`UpgradeEffects.preview(def:UpgradeDefinition,build:BuildState,opportunities:Dictionary)->Dictionary`、`evaluate_event(def:UpgradeDefinition,rank:int,ctx:PhysicsEventContext,stats:StatSheet)->Array[Dictionary]`。`UpgradeCatalog.roll_draft_choices(rng:RandomNumberGenerator,count:int,build:BuildState,opportunities:Dictionary)->Array[UpgradeDefinition]`。

- [ ] 写失败测试：18个唯一ID全部匹配规格；mass=7.9时配重只保存+.1，再减重得到7.8而不是8.0；三种单级词条取得后退出；wave_lens无emits_wave时不可选；100次合法选择后正常有3项不同ID；预览前后构筑、历史与RNG完全不变。
- [ ] 运行`./scripts/test.sh --suite=test_upgrade_state`，确认旧12卡/无限叠乘/旧资格规则不能满足。
- [ ] 按规格表实现18个定义与字段（`max_rank=1`用于新增3卡，0表示无固定等级上限），等级公式和实际增量日志。移除旧过载、双次结算、旧旗标及全部旧卡；bus通过build.stats获取属性。新抽卡先抽可立即工作的保底项，再均匀无放回抽2项并打乱。加入卡池不足时显式继续的世界方法`continue_without_upgrade()->void`，UI在Task 11接入。
- [ ] 为无运行hook的新定义提供纯效果计算并验证样例：m=1.5、rank1固定6Ns→4m/s；m=3→2m/s；落地v_down=8→2.8m/s；反弹v_normal=4→1.8m/s。Task 7接入物理执行，期间游戏基础流程仍可启动。
- [ ] 运行upgrade_state与受影响suite及全量；提交`feat: add atomic upgrade state and contextual drafting`。

### Task 6: 归一物理事件与来源资格

**Files:** 创建`src/core/physics_event_gate.gd`、`tests/fixtures/physics_fixture.gd`、`tests/test_physics_events.gd`；修改`src/core/physics_event_context.gd`、`src/gameplay/player_ball_3d.gd`、`src/track/entities/crate_obstacle.gd`、`wooden_pin.gd`、`bouncer_slime.gd`、`shield_brute.gd`、`aerial_blocker.gd`、`wind_zone.gd`。

**Interfaces:** `PhysicsEventGate.begin_level()->void`、`observe_contact(ctx:PhysicsEventContext)->Array[PhysicsEventContext]`、`observe_support(supported:bool,down_speed:float,delta:float,ctx:PhysicsEventContext)->Array[PhysicsEventContext]`、`mark_environment_displacement(entity_id:String)->void`、`reset_after_rescue()->void`。Context新增规格公共字段和`kind,pre_velocity,post_velocity,air_time,normal_speed,target_delta_v,contact_snapshot_valid`；稳定ID来自ChunkRecord。

- [ ] 写失败测试：同一个真实碰撞经body_entered/integrate/entity三次报告仅一次；同目标多波只破障一次；环境先动不补奖；同帧来源顺序确定；0.39秒腾空不落地奖励，0.40且v_down>=3才成立；护栏v_normal<2.5/无真实离面/地板法线不成立；0.15秒脱离和0.4秒冷却都满足才重触发。
- [ ] 用fixture真实Jolt碰撞验证before/after边界采样：外力/风/脚本推进存在时不把上一帧总速度差直接归给接触。不仅用手工ctx通过单元测试。
- [ ] 实现gate，合并PlayerBall与实体重复通知入口；积分回调只记录原始事实，不直接发卡牌推进。所有实体直接/环境/衍生首次解锁走gate；首次低于1.5m/s的解锁不提前吃掉破障资格，纯环境先动则记录环境锁定。
- [ ] 运行physics_events、entities、ball与全量。快照验证失败须在本任务解决或明确停止依赖快照的电容实现，不能用“不可靠全跳过”宣称功能可用。
- [ ] 提交：`refactor: normalize physics events and reward eligibility`。

### Task 7: 卡牌效果执行与按步收益结算

**Files:** 创建`src/gameplay/physics_effect_queue.gd`；修改`src/core/physics_synergy_bus.gd`、`src/gameplay/game_world_3d.gd`、`src/gameplay/player_ball_3d.gd`、`src/gameplay/lateral_thrust_controller.gd`、`src/track/entities/boost_pad.gd`、`pinball_bumper.gd`、`explosive_barrel.gd`、`aerial_bonus_ring.gd`、`wind_zone.gd`、`tests/test_synergy_and_upgrades.gd`。

**Interfaces:** `PhysicsSynergyBus.handle_event(ctx:PhysicsEventContext)->Array[Dictionary]`使用Task 5的纯公式；`PhysicsEffectQueue.begin_step(tick:int)->void`、`enqueue(intent:Dictionary)->void`、`flush_forward(ball:PlayerBall3D)->Array[Dictionary]`、`clear(reason:String)->void`。`PlayerBall3D.notify_external_boost(impulse_ns:float,origin:Vector3,entity_id:String="")->void`仅入队，不直接改变速度。

- [ ] 写失败测试：两次30m/s奖励同一步合计只施加45；85总速度保护记录裁剪；各来源实际贡献之和等于真实Δv；同一设施重复接触只拿一次基础收益；借力帆放大风和设施但不放大卡牌推进；膨胀外壳不暗中增加波范围。
- [ ] 运行`./scripts/test.sh --suite=test_synergy_and_upgrades`确认旧dispatch上限/直接施加路径失效。
- [ ] 接入归一事件→纯效果→intent；所有卡牌/设施额外自推在单一世界模拟步结算一次，按比例归因裁剪。对连续风仍施真实力，有利分量乘帆系数；弹簧真实向上作用与脚本附加前推分开采样。基础带/环/桩/桶分别4/2/2/3m/s，桶保留距离衰减，场景基础收益每ID一次。
- [ ] 由build属性读取空中重力和侧推系数，地面重力不变；运行新公式单卡与交互检查。修复新增ID的游戏可见效果，旧卡hook与全局乘区不残留。
- [ ] 运行相关suite及全量；提交`feat: resolve atomic effects with per-step reward accounting`。

### Task 8: 可传播但不可重复的物理连锁

**Files:** 修改`src/core/physics_event_gate.gd`、`src/gameplay/physics_effect_queue.gd`、`src/gameplay/game_world_3d.gd`与所有可受波/触发桶的实体；扩展`tests/test_physics_events.gd`、`tests/test_entities.gd`。

**Interfaces:** gate新增`claim_motion(entity_id:String,root_ctx:PhysicsEventContext,now_s:float)->void`、`get_motion_origin(entity_id:String,now_s:float)->Dictionary`；queue新增`enqueue_wave(intent:Dictionary)->void`、`process_waves(active_entities:Array[Node3D],gate:PhysicsEventGate,budget:int=64)->void`、`pending_count()->int`。实体统一`apply_shockwave(event:PhysicsEventContext,impulse_ns:float)->void`，物理作用事实回gate。

- [ ] 写失败测试：六个不同目标连锁超过旧depth3限制；同一目标不二次领奖；70个排队事件第一帧处理64，后续处理剩余6；回收/换关取消有原因，不复活节点；纯风桶无玩家归属；归属2秒过期或低于1m/s持续0.3秒清除。
- [ ] 运行physics_events和entities，确认旧同步递归和chain_depth不能满足。
- [ ] 改为广度队列；每波/目标一次作用；每目标/关一次奖励。衍生v_hit从本次实际/已排队施加的水平Δv推导，钳制不超过根玩家速度，不复制初始峰速无限传播。真正的物理刚体仍存在，32m/s碎片保护与12m波半径可观测。
- [ ] 运行连锁高密度fixture及全量，检查队列峰值/耗时；提交`feat: propagate bounded physical chains across unique targets`。

### Task 9: 损耗电容的有限目标充能

**Files:** 创建`src/core/loss_cell.gd`、`tests/test_loss_cell.gd`；修改`src/core/physics_synergy_bus.gd`、`src/gameplay/physics_effect_queue.gd`、`src/gameplay/game_world_3d.gd`。

**Interfaces:** `LossCell.set_rank(rank:int)->void`、`release_old_balance(forward_speed:float,mass:float,can_release:bool)->float`返回Δv；`charge_contacts(contexts:Array[PhysicsEventContext],mass:float)->float`返回实际增加J；`reset_level()->void`、`reset_rescue()->void`；属性`energy_j:float,capacity_j:float`。

- [ ] 写失败测试：m=1.5，速度10→8，D=27J，charge=16.2J；同帧两新目标仍16.2，不变32.4；同目标第二次不充；满容时首次尝试仍消耗目标资格；静态墙/地板/桶不充；逆行不释放；同帧释放旧E再充新D，不即时收即放。
- [ ] 运行loss_cell；先确认Task 6的真实快照fixture通过，再接线。
- [ ] 以玩家自身平动能减少定义额外奖励，不声称碰撞双方能量守恒；目标集合独立于破障奖励集合。容量60sqrt(r)，系数.6；释放sqrt(vf²+2E/m)-vf，保留其他分量，落地/反弹同帧只释放一次；换关/救援清零。
- [ ] 运行loss_cell、真实移动箱子与转动碰撞fixture及全量；提交`feat: add collision loss storage and controlled release`。

### Task 10: 星环繁殖、滞空点火与不可递归追击环

**Files:** 修改`src/core/balance_config.gd`、`src/core/physics_event_gate.gd`、`src/core/physics_synergy_bus.gd`、`src/track/level_plan.gd`、`src/track/track_generator_3d.gd`、`src/track/entities/aerial_bonus_ring.gd`、`src/track/entities/track_entity_factory.gd`、`src/gameplay/game_world_3d.gd`；创建`tests/test_ring_upgrades.gd`。

**Interfaces:** `AerialBonusRing.Source {BASE,BLOOM,TRAIL}`；属性`source_kind:int,stable_id:String,lifetime_left:float`；信号沿用Task 2的`ring_collected(ring)`。Plan新增`extra_ring_slots(chunk_index:int)->Array[Dictionary]`；generator新增`apply_ring_bloom(build:BuildState)->void`、`spawn_trail_ring(parent_id:String,ball:PlayerBall3D)->bool`、`clear_temporary_rings()->void`。gate新增`observe_airborne(supported:bool,in_safe_region:bool,delta:float)->bool`返回本次是否到点火阈值；复用Task 6同一腾空周期状态，不能再开一套被同帧重复推进的计时器。

- [ ] 写失败测试：开启bloom前后基础记录/hash相同；同种子同build附加环一致；概率0/1边界；BASE/BLOOM各生成一次TRAIL，TRAIL被穿过绝不再生成；重复回调无作用；无安全位置/终点后不生成；暂停TTL不减少、恢复后过期、救援/换关清理。
- [ ] 写点火测试：连续0.79秒不触发，达到0.80秒一次+4m/s；继续飞/穿环/反弹不重置；稳定承重0.10秒后可开启下一次腾空；接触抖动、救援等待、复位0.5秒抑制期和失去安全飞行区不触发。三单级卡退出池由Task 5覆盖。
- [ ] 运行ring_upgrades确认旧环加时/无来源与缺失动作规则失败；使用计划顶部初始参数实现，新增RNG流仅用于额外环槽位。追击环不依靠chain_depth防繁殖，明确检查Source.TRAIL；先标记parent已尝试，再寻找安全位置，不能失败后每帧不断生成尝试。
- [ ] 高速过环采用球运动扫掠与环区域相交，防帧间穿透；同一根环只一次。将环来源与实际收益接入telemetry，点火不享受帆，所有环依然不加时。
- [ ] 运行ring_upgrades、endless_rules与全量；提交`feat: add ring bloom airborne ignition and one-step ring trails`。

### Task 11: 可比较奖励与实际关卡反馈

**Files:** 修改`src/ui/upgrade_draft_panel.gd`、`src/ui/hud_overlay.gd`、`src/ui/run_summary_panel.gd`、`src/ui/start_screen_panel.gd`、`src/gameplay/game_world_3d.gd`；创建`tests/test_upgrade_ui.gd`。

**Interfaces:** `UpgradeDraftPanel.show_choices(cleared_level:int,previews:Array[Dictionary],next_length_m:float,report:Dictionary)->void`；增加`continue_requested`信号。`HudOverlay.update_from_state(run:RunState,build:BuildState,report:Dictionary,progress_m:float,thrust_axis:float)->void`；`RunSummaryPanel.show_summary(run:RunState,build:BuildState,reports:Array[Dictionary])->void`。

- [ ] 写失败测试：预览显示等级/实际增量/代价/示例条件；mass1.5→1.3时固定6Ns=4.00→4.62m/s，单卡效果与运行纯公式相同；卡池不足只显示有效项并允许继续；键盘展开详情可用；HUD剩余距离由actual_length-progress而不是旧目标近似计算。
- [ ] 运行upgrade_ui。文字与布局测试仅验证用户可读数据/输入，不为每个节点样式写实现镜像测试。
- [ ] 接入Task 5预览与telemetry；删除稀有度/核心标签、动能主显示、全局过载乘区及加时文案；新增储能条（仅持卡）、密集连锁合并提示、点火与追击环说明。保持现有主题和3D球预览，不加新风格。
- [ ] 运行UI/game_loop与全量，再以1280×720实际渲染检查长文本、3卡/不足3卡、失败、暂停和键盘导航；记录截图路径。
- [ ] 提交：`feat: show upgrade deltas and meaningful run feedback`。

### Task 12: 完整验证、校准与Web交付

**Files:** 创建`tests/benchmarks/run_balance.gd`、`tests/benchmarks/balance_agent.gd`、`scripts/benchmark.sh`、`docs/balance/endless-v1-report.md`；修改`scripts/build-web.sh`、`README.md`及实际需要校准的`BalanceConfig`/`LevelPlan`；刷新`web/`导出产物。

**Interfaces:** `BalanceAgent.choose_axis(observation:Dictionary)->float`只读当前可见几何与球状态；`choose_upgrade(previews:Array[Dictionary],policy:String,rng:RandomNumberGenerator)->int`支持random/repeat/mechanism。`run_balance.gd`接受`--seed-set=dev|holdout --mode=whiteball|interaction|run|frozen --output=<path>`，输出JSONL与汇总；测试runner不默认执行统计基准。

- [ ] 写数据契约测试：成功和失败样本都写记录；失败进度不能被变成0秒通关；第n关合法选卡数为n-1；同次数A/B/A+B对照；frozen与正常成长分开；使用独立奖励RNG不影响地图。先运行确认缺失，再实现记录与代理。
- [ ] 固定dev种子1001～1020、holdout种子2001～2030；固定圆球无卡完整跑1～5关，再复验其他底盘。目标每关>=95%成功且中位余时>=6秒；失败回放归因后再调长度/模板，不赠卡加时。报告原始数据、引擎版本、rule version。
- [ ] 验证至少三种规格交互及新增环组合；跑random/repeat/mechanism同操作对照与冻结构筑，记录过关数、余时、有效触发、连锁、保护命中。强组合形成后约5～10关余时>=6秒是调参参考，不用动态改难度保证。保留失败和不成立的组合结论。
- [ ] 运行`./scripts/test.sh`；扫描`src/`确认旧卡、加时和九关终局已退出运行逻辑。改build-web日志为可写路径、移除吞导入错误，然后执行`./scripts/build-web.sh`；需要匹配导出模板，缺失时明确报告，不凭空宣称Web完成。
- [ ] 桌面实际渲染与本地Web冒烟：选球→第一关→奖励→下一关→超时；检查三新卡、暂停、音画/输入、Web控制台错误。做人工两组各3人的体验检查；拿不到参与者则在报告明确未完成，代码交付与体验验收状态分开。
- [ ] 更新README和规格中的已标定数值（记录为何调整），完成全分支代码审阅；修复审阅发现后仅重跑受影响测试及必要全量。提交`test: calibrate and document endless build progression`，根据用户后续指令决定合并/推送。

## Self-Review and Coverage

- 规格§1～5：Task 1/2/3/12；§6：Task 3/4；§7：Task 1/5；§8：Task 5/7/9/10；§9～10：Task 6～10；§11：Task 5/11；§12：Task 11；§13：全部接口；§14：各行为测试与Task 12；§15：顺序与最终交付。
- Review Focus五项分别有边界测试，不依赖一句“处理边界情况”。时间从Task 2唯一入口扣；base/overlay RNG、event/receipt schema跨任务一致。
- 计划先引入可测试的纯计算/计划，再接入真实物理与UI；中间提交可启动，但未接线阶段不能当作完成版本。
- 三新增词条的具体数值是实施起点；它们的唯一性、无加时与不可递归规则不是调参选项。
- 不自动创建subagent执行，等待用户选择执行方式；本计划自审已完成，未派额外代理重复审阅。
