# 给我滚

Godot 4.6.2 / Jolt 的 3D 物理跑道游戏。每关固定 **30 秒**，第 `n` 关 **75×n 米**，按 **64 米**分段解锁机关。用左右侧推控制球，借助真实碰撞、跳跃、星环和场景外力赶到终点。

## 玩法

- 每次过关从通用奖励池选一项。18 个词条没有职业或套装限制；简单属性和公共物理事件可以互相作用。
- 三种球形的物理参数固定，种子改变涂装、排列与赛道布局。
- 奖励卡显示等级、实际前后值和一行代价。`F1` 展开条件与保护详情。同属性每次增加固定的一块，不随等级变小。卡池不足时可以直接继续。
- **星环繁殖**每关最多额外增加三个星环，**滞空点火**每级每次飞行增加 `+4 m/s`，**追星尾迹**每级让追击环推进增加 `+2 m/s`。追击环绝不再产生新环，所有星环都不加时。
- **损耗电容**收集首次合格碰撞中损失的部分平动能，在有效落地或反弹时释放。坠落清空储能；拉回等待期间倒计时继续。
- 连锁可以跨越不同目标，每个目标每关只发一次破障奖励。物体继续参与真实物理，不会因发奖直接消失。

| 阶段 | 操作 |
| --- | --- |
| 选球 | 1 / 2 / 3，或鼠标点击；可输入种子 |
| 跑道 | A / ← 左推，D / → 右推，或按住对应半屏；松手停止侧推。左上角暂停，Esc 同样暂停 |
| 奖励 | 左右切换，空格 / 回车选择，1 / 2 / 3 快选，F1 展开详情 |
| 暂停 | 继续游戏（Esc），或重新挑战本关，或回车 / 空格 / R 返回选球 |
| 结算 | 重新挑战本关，或回车 / 空格 / R 返回选球 |

## 开发与验证

导入 `project.godot` 后按 F5 运行。命令支持 `GODOT_BIN=/path/to/Godot`：

```sh
./scripts/test.sh
./scripts/test.sh --suite=test_ring_upgrades
./scripts/benchmark.sh --seed-set=dev --mode=whiteball --output=res://build/balance/dev-whiteball.jsonl
./scripts/benchmark.sh --seed-set=holdout --mode=run --output=res://build/balance/holdout-run.jsonl
./scripts/build-web.sh
```

基准模式包括 `whiteball`（前五关无卡、三种球形）、`interaction`（等选卡次数对照）、`run`（正常逐关选卡）和 `frozen`（固定构筑继续增长）。开发种子为1001–1020，独立验证种子为2001–2030；原始记录保留失败。代理只读近处可见几何、障碍和球的状态，不读取未来随机奖励。

原生 UI 截图验证脚本：`tests/fixtures/render_upgrade_ui.gd`，输出到 `build/screenshots/`。Web 导出需要安装匹配的 Godot 4.6.2 模板。生成目录 `web/` 可通过本地 HTTP 服务启动：

```sh
python3 -m http.server 8000 --directory web
```

## 实现位置

- `src/track/level_plan.gd`：可随机访问的分段计划；`track_generator_3d.gd`：前方生成与后方回收。
- `src/upgrades/upgrade_catalog.gd`：词条定义；`upgrade_effects.gd`：运行时与预览共用公式。
- `src/core/physics_event_gate.gd`：接触资格、归属、冷却与去重。
- `src/gameplay/physics_effect_queue.gd`：跨帧连锁、统一额外推进与贡献记录。
- `src/core/loss_cell.gd`：有限目标充能及受控释放。

设计以[无尽构筑规格](docs/superpowers/specs/2026-11-28-endless-emergent-builds-design.md)与[前段节奏及分段密度规格](docs/superpowers/specs/2026-12-01-early-track-pacing-and-density-design.md)为准；实施记录见[无尽构筑计划](docs/superpowers/plans/2026-11-29-endless-emergent-builds.md)与[前段节奏计划](docs/superpowers/plans/2026-12-01-early-track-pacing-and-density.md)，标定数据见 [v2 节奏与密度报告](docs/balance/endless-v2-pacing-report.md)（历史基线保留于 [v1 数值报告](docs/balance/endless-v1-report.md)）。旧九关设计已被替代。
