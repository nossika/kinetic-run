# 固定遭遇实测（Task 2）

修正起跑相位及爆裂计数后，seed `1001`、居中入场 `12 m/s` 的白板橄榄球打出三连：撞线 **4.367 s / 8.100 m/s**，干净绕行 **5.205 s / 6.088 m/s**。撞线早到 **0.838 s**，出段快 **2.012 m/s**，均无坠落。同条件下圆球撞线也早到 `0.145 s`，滚筒撞线则慢 `0.498 s`。收益依赖该布局的绕行黏液成本，不代表撞击普遍净赚。

旧口径采样与失败位置保留如下，不能与修正后的数据合并；本次可复现配置和复跑数据见「复审修正」。

## 历史条件和口径

- Godot 4.6.2 / Jolt，headless 60 FPS。撞和绕从相同位置与速度进入同一块 `-11°` 路面，在同一 `z=-26` 测点插值记录时间与**沿赛道前向**速度。有效穿线要求球心在路宽以内、距路面 0–3 m；场外越过延长平面不算完成。首次触发真实救援时记为坠落并结束，本地实验时限 8 s（允许一物理步采样误差）。没有手动击倒、引爆、定向抛飞或脚本扣时。
- 最终布局宽 11 m，含一只爆裂怪、三个木瓶及左侧 6 m 长的静态黏液条。种子和稳定 ID 决定巡逻方向；原型固定半程 1.2 m。怪物每跨约 1.15 m 采样一块短时黏液，寿命 1.5 s、单怪最多 4 块。击倒后停止铺设，已铺黏液自然到期；场景/怪物回收清理所属黏液。
- 固定单脉冲侧推：撞 `+0.32` 至 `0.30 s`、绕 `-0.78` 至 `0.45 s`，随后归零。早期中性布局宽 9 m、无静态绕行黏液，绕 `-0.55` 至 `0.40 s`；用作调参对照。除特指 `impact_drive` 对照外无卡牌。自动脉冲不是最终玩家模型。
- 连锁数仅计已处理的玩家归属爆裂中同根派生 `smash` 的去重目标，不计直接撞击，也不把波半径内未产生破障事件的目标算入。JSONL 记录每跑次、输入变化位置、破障根与位置、爆心、测点/坠落位置；失败的 `exit_speed` 为 `null`。下文坐标均为赛道局部 `(x,y,z)`，单位 m。

## 实际运行命令

中性布局（初次运行发现场外越线误判后修正测点并重新采集）：

```sh
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-encounter.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=9 --entry-offset=-0.65 --output=res://build/balance/chain-encounter-slow-left.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=16 --entry-offset=0.65 --output=res://build/balance/chain-encounter-fast-right.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --build=impact_drive --output=res://build/balance/chain-encounter-drive.jsonl
```

最终布局的旧口径（见提交 `1625746`）：

```sh
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-encounter-tuned.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=9 --entry-offset=-0.65 --output=res://build/balance/chain-encounter-tuned-slow-left.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=16 --entry-offset=0.65 --output=res://build/balance/chain-encounter-tuned-fast-right.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --entry-offset=1.35 --output=res://build/balance/chain-encounter-tuned-right.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --entry-offset=-1.05 --output=res://build/balance/chain-encounter-tuned-left.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=rugby --entry-speed=12 --visible=true --output=res://build/balance/chain-encounter-visible.jsonl
```

每条 headless 命令 6 行，54 条受控样本保存在本工作树 `build/balance/` 的对应 JSONL（该目录不进 Git）。可见版以 OpenGL/Metal 成功启动，零键入的一跑完成于 `(0.66,0.63,-26)`，`7.173 s / 6.402 m/s`、三目标；不是自动输入的配对样本。当前 Screen Recording 权限不可用，未实机验证 A/D、方向键、R 或 Tab；这些控件分别使用现有侧推控制器、重建同一案例及切换撞/绕。结果写盘后关闭测试进程。

## 失败、偏线和亏损记录

**中性布局**（速度 / 入场横偏）：

- `12/0`：圆球撞 `4.502 vs 1.963 s`，爆心 `(0.61,0.66,-11.11)`，终点 `(1.43,0.55,-26)`。橄榄球绕线误撞，错过测点 `(-6.74,-6.60,-26)` 后跌至 `(-6.94,-8.27,-27.27)`；滚筒绕线也误撞，爆心 `(1.01,0.66,-10.94)`，结束 `(-1.95,0.57,-26)`。
- `9/-0.65`：三种撞线均为三连却亏时。圆球 `3.870 vs 2.300 s`，撞线终点 `(-1.31,0.55,-26)`；橄榄球 `5.684 vs 2.817 s`，终点 `(-1.35,0.65,-26)`；滚筒 `3.620 vs 2.333 s`，终点 `(-1.79,0.56,-26)`。
- `16/+0.65`：圆球撞线左偏到期爆炸 `(-1.39,0.66,-11.80)`，球从右侧跌落 `(6.33,-8.06,-20.38)`；橄榄球爆心 `(-1.54,0.66,-11.49)`、跌落 `(7.85,-8.19,-19.51)`。三个绕线全误撞：圆球爆心 `(0.83,0.66,-10.92)`、终点 `(-2.82,0.55,-26)`；橄榄球爆心 `(0.85,0.66,-10.97)`、终点 `(0.03,0.59,-26)`；滚筒爆心 `(0.71,0.66,-11.08)`、终点 `(1.77,0.56,-26)`。
- `12/0`、一张 `impact_drive`：圆球撞仍亏时 `3.091 vs 1.963 s`，撞线终点 `(1.08,0.55,-26)`；橄榄球绕线误撞，错过测点 `(-5.13,0.24,-26)`，跌落 `(-7.35,-8.20,-42.55)`；滚筒绕线误撞，爆心 `(1.01,0.66,-10.94)`、终点 `(-2.61,0.61,-26)`。

**最终布局**：

- `12/0`：圆球撞三连却慢 `4.502 vs 4.039 s`，爆心 `(0.61,0.66,-11.11)`、终点 `(1.43,0.55,-26)`；滚筒撞三连却慢 `4.916 vs 4.333 s`，爆心 `(0.80,0.66,-10.98)`、终点 `(-0.21,0.65,-26)`。旧口径的橄榄球结果为 `4.399 vs 5.229 s`。
- `9/-0.65`：圆球撞三连却慢 `6.657 vs 4.600 s`，终点 `(-1.26,0.55,-26)`；橄榄球撞三连后 `8.017 s` 超时于 `(-0.89,0.55,-19.89)`，干净绕行 `6.035 s`；滚筒绕行无误撞，但出界于 `(-6.57,-1.78,-26)`，跌落 `(-7.12,-7.99,-30.14)`。
- `16/+0.65`：圆球撞线爆心 `(-1.39,0.66,-11.80)`，球跌落 `(6.89,-8.00,-25.76)`；橄榄球撞线爆心 `(-1.54,0.66,-11.49)`，球跌落 `(8.69,-8.13,-20.49)`。三个绕行全误撞：圆球爆心 `(0.92,0.66,-10.97)`、终点 `(-4.00,0.55,-26)`；橄榄球爆心 `(0.97,0.66,-10.92)`、跌落 `(-8.61,-8.21,-17.25)`；滚筒爆心 `(0.81,0.66,-10.96)`、终点 `(0.30,0.58,-26)`。滚筒撞虽先到，不用这对误撞数据作净收益证据。
- `12/+1.35`：圆球、橄榄球撞线漏怪，只直接撞瓶，分别首次撞瓶于 `(2.26,0.55,-11.41)`、`(2.32,0.78,-11.41)`。滚筒撞线爆心偏至 `(-0.84,0.66,-9.75)`，仅两目标，另一个为球直接撞中。绕行均误撞：圆球爆心 `(0.83,0.66,-11.00)`、终点 `(-3.01,0.55,-26)`；橄榄球爆心 `(0.79,0.66,-10.99)`、超时于 `(0.05,0.58,-20.69)`；滚筒爆心 `(0.63,0.66,-11.11)`、终点 `(0.25,0.58,-26)`。
- `12/-1.05`：三种撞线均用到期爆裂打出三连却亏时。圆球 `5.690 vs 4.039 s`，终点 `(-2.63,0.55,-26)`；橄榄球 `6.824 vs 5.227 s`，终点 `(-3.61,0.61,-26)`；滚筒 `5.124 vs 4.333 s`，终点 `(0.04,0.58,-26)`。

未验证真人可读性、长期收益或三球通关率，不能据此推断胜率。下一步优先验证真实侧推可读性、放宽撞击有效角并减少侧向跌落；用干净绕行重新对照，不用增加破障数或进一步拖慢绕行代替净收益。

## 回归验证

- TDD 红测：在已批准的 Task 1 基线加测试后执行 `./scripts/test.sh --suite=test_chain_reactions`，4 项行为断言失败：固定遭遇尚不可用、缺少临时寿命、重叠区域过期未释放、回收最后一块仍残留减速登记。无脚本错误。
- `./scripts/test.sh --suite=test_chain_reactions --suite=test_physics_events --suite=test_game_loop`：4 套件 1,274 条断言、零失败，包含固定初态/重试、实际 Jolt 区域重叠与清理、巡逻黏液限额和击倒后自然过期。
- `./scripts/test.sh`：17 套件 58,159 条断言、零失败。

## 复审修正：统一起跑与爆裂因果

布局 ID `encounter-v1-slime-bypass`：几何沿用 `1625746` 的最终布局。甲板中心 `(0,-0.3,-13)`、尺寸 `(11,0.6,32)`、俯角 `-11°`，起终 `z=0/-26`；绕行黏液中心 `(-3.1,0.12,-14)`、尺寸 `4.5 × 6`；怪物起点 `(1.45,0.68,-8)`，沿 X 巡逻、半程 1.2 m；木瓶中心 `(0.9,0.79,-11.2)`、`(1.65,0.79,-12.4)`、`(2.4,0.79,-11.6)`。历史中性布局可按同一摆位去掉绕行黏液、把甲板及测点宽改为 9 m、把绕行输入改为 `-0.55 / 0.40 s` 重建。

测量 ID `parked-launch-burst-id-v2`：每次自动跑均从物理帧边界建场；场景经一个停驻求解步，再在 `t=0` 从真实入场位置和速度采样、施加第一次输入。下一个 `1/60 s` 采样已包含该输入和 Jolt 位移。每条 JSONL 保存两种 ID、`t=0` 输入和 `first_step`。连锁计数需要同时匹配**已处理的爆裂事件 ID**和玩家根，不回填爆裂前的同根破障，也不接收爆裂后仅碰巧同根的破障。爆裂事件 ID 只附加到原型波上下文，不改变 Task 1 的归属判定。

本次实际运行：

```sh
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-encounter-v2.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=9 --entry-offset=-0.65 --output=res://build/balance/chain-encounter-v2-slow-left.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=16 --entry-offset=0.65 --output=res://build/balance/chain-encounter-v2-fast-right.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --entry-offset=1.35 --output=res://build/balance/chain-encounter-v2-right.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --entry-offset=-1.05 --output=res://build/balance/chain-encounter-v2-left.jsonl
```

30 条复跑样本均保存在上述 JSONL，首采样均在输入 `t=0` 的设定入场点，第一求解步为 `1/60 s`。居中橄榄球实际爆心 `(-0.22,0.66,-11.59)`，三瓶都带爆裂事件 ID。其余失利与偏线：

- `12/0`：滚筒撞三连却慢 `4.909 vs 4.411 s`，爆心 `(0.80,0.66,-10.98)`、撞线终点 `(-0.14,0.62,-26)`。
- `9/-0.65`：圆球撞三连却慢 `7.026 vs 4.584 s`，终点 `(-0.92,0.55,-26)`；橄榄球撞三连后 `8.017 s` 超时于 `(0.11,0.59,-22.70)`；滚筒绕行无误撞，但越线 `(-6.72,-2.78,-26)` 无效，跌落 `(-7.18,-8.12,-29.32)`。
- `16/+0.65`：圆球、橄榄球撞线分别在 `(-1.35,0.66,-12.33)`、`(-1.50,0.66,-11.58)` 偏左爆裂，球跌落于 `(6.92,-8.09,-22.90)`、`(9.42,-8.11,-20.80)`。三种绕行仍误撞，爆心分别 `(0.94,0.66,-10.97)`、`(0.98,0.66,-10.99)`、`(0.84,0.66,-10.93)`；圆球和滚筒结束于 `(-4.94,0.55,-26)`、`(-1.00,0.56,-26)`，橄榄球跌落 `(-8.85,-7.99,-17.47)`。
- `12/+1.35`：圆球和橄榄球漏怪，各自先撞瓶于 `(2.29,0.55,-11.44)`、`(2.32,0.78,-11.42)`。滚筒爆心偏至 `(-0.83,0.66,-9.74)`，仅两派生目标，球于 `(6.69,-2.44,-26)` 无效越线、跌落 `(7.21,-8.20,-30.09)`。三种绕行均误撞，爆心分别 `(0.83,0.66,-10.95)`、`(0.80,0.66,-10.98)`、`(0.65,0.66,-11.11)`；圆球与滚筒终点 `(-3.07,0.55,-26)`、`(0.12,0.60,-26)`，橄榄球超时于 `(-3.17,0.61,-21.90)`。
- `12/-1.05`：三种撞线均为三连却亏时。圆球 `5.692 vs 4.022 s`，撞线终点 `(-2.58,0.55,-26)`；橄榄球 `6.915 vs 5.286 s`，终点 `(-4.71,0.60,-26)`；滚筒 `5.160 vs 4.411 s`，终点 `(-0.21,0.56,-26)`。

复审 TDD：`1625746` 上先跑 `./scripts/test.sh --suite=test_chain_reactions`，27 项行为断言失败、无脚本错误；修复后同命令 1,009 条断言通过，三套件指定回归（加 sanity）1,319 条、`./scripts/test.sh` 58,204 条断言，全为零失败。可见模式手动按键此次未复测。

## Task 3：真实短岔路

固定布局 `fork-v1-fixed-ribbons`：既有 `SplitPath` 仍占 32 m 轴向长度；入口平台占前 5 m，双路在 27 m 处并回宽平台。左右中心线的弯曲幅度分别为 0.95 和 0.74 m；支撑面和可视面共用同一组顶点。中间没有底板、护栏或专用跳点。飞行判定使用双路之间的空间包络，救援另外用真实支撑射线验证全底盘净空，不把飞行区当成地面。

探针沿用统一停驻起跑，`fork_left`/`fork_right` 用现有侧推力跟踪左右 `x=±3.8` 的自动线；`fork_cross` 用明确的偏置入场速度验证自由飞行，而非证明玩家能从静止跳起。12 m/s 时从 `x=-3.65` 以本地初速 `(8.9,10.8,-12)` 起跑；8 m/s 时由更外侧 `x=-4.85` 以 `(8.0,10.8,-8)` 起跑。前 0.82 s 不给横向输入，之后使用右侧自动线。JSONL 记录实际初速、初始质量和半径、卡及等级、输入时序、第一次真实路面接触和是否飞过中央开口。

```sh
./scripts/chain-probe.sh --case=fork --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-fork.jsonl
./scripts/chain-probe.sh --case=fork --seed=1001 --shape=all --entry-speed=8 --output=res://build/balance/chain-fork-slow-adjusted.jsonl
./scripts/chain-probe.sh --case=fork --seed=1001 --shape=all --entry-speed=12 --build=light_shell,impact_drive --output=res://build/balance/chain-fork-light-drive.jsonl
./scripts/chain-probe.sh --case=fork --seed=1001 --shape=all --entry-speed=12 --build=ballast,landing_wave --output=res://build/balance/chain-fork-heavy-land.jsonl
./scripts/chain-probe.sh --case=encounter --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-encounter-task3-regression.jsonl
```

- 白板 12 m/s：9 条 `2.000–2.293 s`，合流前向速度 `11.264–14.407 m/s`。白板 8 m/s：9 条 `2.469–2.956 s`，合流前向速度 `9.928–12.802 m/s`。
- 一张轻质外壳加一张破障喷口、以及一张配重块加一张震地膜：各 9 条，范围分别 `2.000–2.277 s`、`2.000–2.275 s`。空岔路仅比较底盘与落地，不把无障碍时未触发的喷口解释成构筑强度。36 条校准样本全部完成、零坠落，左右各接触指定路，12 条跨越路径均经中央开口后在右侧取得真实接触。之前的 `chain-fork-slow.jsonl` 中三种慢球虽到达合流，却在开口前就越过中心，不能当作真跨越；保留为历史，调整起飞条件后重新验证。
- 可见模式 smoke test：以 Godot 4.6.2 OpenGL/Metal 运行，下述命令正常退出；四个入口开口与汇合台外沿检查点均在初始视锥内。未按键的圆球沿中线跌落于 `(0,-7.99,-19.31)`，`1.450 s`；不是自动路线样本。未验证人工读图、按键选线或真实关卡前一段自然接入的起跳手感。

```sh
"$HOME/Downloads/Godot.app/Contents/MacOS/Godot" --fixed-fps 60 --quit-after 600 --path . -s res://tests/benchmarks/run_chain_probe.gd -- --case=fork --seed=1001 --shape=sphere --entry-speed=12 --visible=true --output=res://build/balance/chain-fork-visible.jsonl
```

TDD 在 `a92cde7` 上先跑 `./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades`，9 项行为失败（旧记录无分支，中央有碰撞体，跨越漏点火，救援重用无效锚点）。修复后运行 `./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades --suite=test_streaming_track --suite=test_track_generator`：5 套件 1,034 条；`./scripts/test.sh`：18 套件 58,295 条，均零失败。真实 Jolt 覆盖最大半径 0.95 m 的三种形状、两路与偏置跨越，中央飞越只点火一次，实际坠落不点火并恢复到有支撑的历史进度；已有遭遇对照仍保留 Task 2 的口径。

阶段判断：自动物理通行、汇合耗时和镜头构图检查已通过；人工可读性和试玩仍待验收，不把局部探针当成长局验证。本任务未实现随机岔路/遭遇、动态奖励或新卡牌。

### Task 3 复审：可达落点与带遭遇的正式路段

岔路空域仍允许中线飞行，但点火时还要用当下速度、世界重力及正常前向驱动估算球下降至路面的时间和位置。由实际静态碰撞射线确认预计落点有支撑，可落对侧路面，也可落汇合台；不假定未来侧推或点火本身会把球送过去。这是固定平面岔路的短时预测，不保证后续转向、阻尼或碰撞不会改变轨迹。包络内但来不及落地时不点火，也不因一次预测失败永久禁止之后已可达的飞行；真坠落、终点外及救援限制保留。

- 真实 Jolt 红测：球在 `0.80 s` 时仍位于有效高度，却只有 `4 m/s` 前向初速，最终掉进同一个缺口。旧代码发一次点火，新代码零次。有效横越同一时间线：`0.250 s` 入缝、`0.800 s` 点火、`0.983 s` 对侧首次接触。有效纵向跨越：`0.017 s` 进入空隙上方、`0.800 s` 点火、`1.050 s` 首次接触汇合台。两种有效飞行均只点火一次。
- 正式生成证据：seed `1001`、第 4 关首个 `SplitPath`（记录 `endless-v3:1001:4:10`，入口本地 `z=-219.5`），保留生成器生成的 9 个遭遇及邻接区块。球只在入口前 `2.5 m` 设置 `12 m/s` 初始条件，之后执行实际 `GameWorld3D.simulate_race_step()`、标准侧推和正式 `ChaseCamera3D`；未移除碰撞体或替换镜头。自动输入为左右目标 `x=±3.8` 的侧推控制，同一地图两侧各跑三球形。
- 6 条正式自动跑全部达到汇合测点，零坠落；圆球左/右 `3.587/2.217 s`，橄榄球 `3.056/2.705 s`，滚筒 `3.710/2.381 s`。计时包含入口前 2.5 m，且带遭遇，不与空岔路耗时直接比较。开口前四个镜头采样时点，汇合台中心均在视锥内且碰撞视线不被遮挡；初次有 `8/9` 个遭遇采样点满足条件，最后为 `9/9`。这只验证视锥与碰撞视线，不证明真人能辨认物体或及时选边。
- 可见模式使用同一正式场景和镜头启动成功。无人输入的圆球在 `1.583 s` 坠落，最后位置 `(-0.08,-8.09,-237.84)`；不是人工选线样本。**真人可读性、手动侧推通过和自然起跳仍未验证**，空岔路探针结果不替代正式试玩。

实际命令：

```sh
./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades
./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades --suite=test_streaming_track --suite=test_track_generator
./scripts/test.sh
./scripts/chain-probe.sh --case=generated_fork --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-fork-generated-review.jsonl
./scripts/chain-probe.sh --case=fork --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-fork-geometry-review.jsonl
"$HOME/Downloads/Godot.app/Contents/MacOS/Godot" --fixed-fps 60 --quit-after 600 --path . -s res://tests/benchmarks/run_chain_probe.gd -- --case=generated_fork --seed=1001 --shape=sphere --entry-speed=12 --visible=true --output=res://build/balance/chain-fork-generated-visible-review.jsonl
```

TDD 红测分别复现落空仍点火、缺少正式生成探针。最终指定回归 5 套件 1,049 条、全量 18 套件 58,310 条断言通过，零失败。原有空岔路的 9 条 12 m/s 样本仍完成。未进入 Task 4。

### Task 3 最终复审：入口前点火

落点检查现在覆盖从当前球位到预测触地的纵向轨迹，而非等球进入岔路才检查。预测跨入当前或下一岔路时，落点必须有真实静态路面支撑；没有经过岔路的飞行仍走原规则。预测沿用当前速度、世界重力与普通前向驱动，不预支点火加速或未来侧推。

- 真实 Jolt 红测（seed `1001`、第 20 关首个岔路、初速本地 `(0, 10.8, -32) m/s`）：`0.80 s` 时距岔路入口还有 `2.030 m`，随后越过入口台、掉入中央空隙并触发救援。旧版发一次点火，新版零次；红测仅点火断言失败。
- 同速对照在 `0.80 s` 时距入口 `10.030 m`，在进入岔路前点火一次并实际接触入口台。原有对岸和汇合台的真实落地对照仍各点火一次。

```sh
./scripts/test.sh --suite=test_route_geometry
./scripts/test.sh --suite=test_route_geometry --suite=test_ring_upgrades --suite=test_streaming_track --suite=test_track_generator
./scripts/test.sh
./scripts/chain-probe.sh --case=generated_fork --seed=1001 --shape=all --entry-speed=12 --output=res://build/balance/chain-fork-generated-approach-review.jsonl
```

指定回归 5 套件 1,058 条、全量 18 套件 58,319 条断言通过，零失败。第 4 关正式生成记录 `endless-v3:1001:4:10` 保留 9 个遭遇，三球形左右 6 次均到达汇合测点，零坠落，耗时 `2.217–3.710 s`。正式探针仍是自动侧推，真人选线、可读性与自然起跳未验证。未进入 Task 4。
