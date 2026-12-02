# 《给我滚》全界面去文字图标化与赛道正负色系设计规格

日期：2026-12-02  
状态：用户已确认设计，待规格审阅后进入实施计划。  
关联规格：[成长反馈、追赶难度与竞速 UI 设计规格](2026-12-02-growth-feedback-and-race-ui-design.md)

## 1. 背景与目标

当前版本虽然已完成线性成长与基础竞速信息拆分，但在实际游玩视角中仍存在明显的视觉噪音与直觉冲突：

1. **奖励选卡文字过密**：卡面仍保留 `"示例 ·"`、`"变化："`、代价短句、`"数值详情 · F1"` 与 `"选择"` 按钮等大量纯文字，核心属性与数值幅度不够突出。
2. **赛道物品色系反直觉**：正向收益物件混用了绿（加速带）、橙黄（星环）、玫红（弹簧垫）、红白危险纹（助推爆炸桶）；而负面障碍中 3kg 巡逻史莱姆却是亮绿色（与加速带同色），减速粘液是紫色，轻木箱是蓝色，玩家在高速滚动时难以凭直觉选路。
3. **局内进度与状态依赖汉字阅读**：顶部时间栏、右侧跑道条及四角面板包含 `"第X关"`、`"种子"`、`"始点"`、`"终点"`、`"剩余"`、常驻按键说明、构筑长文本及破障/坠落统计。
4. **通关顶部信息缺失且平淡**：缺少下一关长度提示，且通关时间与冲线速度仅以普通两行文字呈现。
5. **推力手掌图形简陋且方位反直觉**：现有 `PushPalm` 仅用圆和直线绘制，且锚定在屏幕边缘、按左键显示在左侧，不符合真实物理「在球体受力侧向目标方向推动」的直觉。

本次优化目标：

- **奖励卡极简化**：只强调「什么属性 + 数值前后对比 + 增幅徽章」，支持整卡点击直选，彻底清理默认卡面冗余文案。
- **赛道色系直觉化**：纯正向帮助统一偏绿色系，负面减速与障碍统一偏红色系，可借力但有偏航风险的混合机制（弹球桩、横风）使用低饱和暖白/杏黄中性色。
- **HUD 与过关抬头去文字图标化**：使用 `gpt-image` 生成风格统一的透明背景图标、游标与手掌贴图，能用图形表达的地方不再堆砌文字。
- **球侧物理推掌反馈**：半透明立体手掌跟随小球屏幕投影，在物理施力侧朝小球方向做循环推压动画。

非目标：

- 不改动任何物理参数、碰撞判定、词条数值公式、关长曲线或计分规则。
- 不改变失败结算页（`RunSummaryPanel`）的详细复盘统计与 `F1` 展开后的深度公式诊断能力。

---

## 2. 视觉资产体系（`gpt-image` 生成规范）

采用混合精修方案：所有高辨识度图标、游标、推力手掌及助推桶涂装通过 `.agents/skills/gpt-image/scripts/generate.py`（`gpt-image-2`）生成；进度条轨道与半透明卡片底板使用 Godot 原生高精度圆角 `StyleBoxFlat` 绘制，保证任意缩放与半透明叠加下边缘锐利、低遮挡。

### 2.1 资产清单与用途

所有 UI 图标与手掌均使用 `--background transparent --format png` 生成，统一为**绘本粘土 / 温润木质玩具微立体风格**，经脚本自动裁切透明留白并缩放至标准尺寸后存入 `assets/ui/`：

1. `res://assets/ui/palm_push_right.png`（`256×256`）：暖奶白半透明立体手掌，掌心向右呈发力推球姿态并带轻柔气浪弧线；左侧施力直接使用，右侧施力通过 `flip_h = true` 镜像复用。
2. `res://assets/ui/icon_timer.png`（`128×128`）：圆润秒表图标，用于局内顶部时间栏与过关顶部通关时间。
3. `res://assets/ui/icon_speed.png`（`128×128`）：翠绿流线速度冲刺图标，用于局内右下角实时速度与过关顶部冲线速度。
4. `res://assets/ui/icon_flag_finish.png`（`128×128`）：黑白格终点旗图标，用于右侧跑道进度条顶端。
5. `res://assets/ui/icon_track_start.png`（`128×128`）：翠绿起点发车标图标，用于右侧跑道进度条底端。
6. `res://assets/ui/icon_ball_marker.png`（`128×128`）：醒目小球游标图标，沿右侧跑道进度条随当前进度自下而上实时移动。
7. `res://assets/ui/icon_next_track.png`（`128×128`）：向前延伸的小跑道路标图标，用于过关顶部展示下一关长度。
8. `res://assets/ui/icon_energy_cell.png`（`128×128`）：琥珀金闪电图标，用于拥有「损耗电容」时的右下角储能条。
9. `res://assets/ui/icon_stat_mass.png`（`128×128`）：重量/配重维度图标（对应 `ballast`、`light_shell`、`heavy_fall`）。
10. `res://assets/ui/icon_stat_boost.png`（`128×128`）：推进/提速维度图标（对应 `landing_drive`、`rebound_drive`、`impact_drive`、`air_ignition`、`external_sail`、`low_drag`）。
11. `res://assets/ui/icon_stat_wave.png`（`128×128`）：震波/弹性/形变维度图标（对应 `landing_wave`、`impact_wave`、`wave_lens`、`elastic_skin`、`wide_shell`）。
12. `res://assets/ui/icon_stat_ring.png`（`128×128`）：星环/操控/储能维度图标（对应 `ring_bloom`、`ring_trail`、`air_steering`、`loss_cell`）。
13. `res://assets/textures/barrel_tailwind_green.png`（`512×512`，不透明贴图）：翡翠绿顺风助推桶贴图（带奶白前向助推箭头环纹），替代 `ExplosiveBarrel` 原有的红白危险条纹贴图。

### 2.2 加载与 Headless 安全边界

新增轻量静态加载器 `src/ui/ui_assets.gd`（`class_name UiAssets`）：

- 内部维护路径到 `Texture2D` 的字典缓存；
- 当 `DisplayServer.get_name() == "headless"` 时直接返回 `null`，不触发无头测试环境下的渲染资源阻塞，所有 UI 控件在纹理为 `null` 时保持布局结构与数据节点正常运作。

---

## 3. 赛道物品正负向色系规范

在 `MaterialLibrary` 中集中定义正、负、中性三套语义色板，并修正底层材质函数的偏色限制：

- `make_jelly_outer_material(color)`：将原先硬编码的深绿描边 `Color(0.10, 0.30, 0.16, 1.0)` 改为基于传入颜色自动计算的同色系深色描边 `color.darkened(0.62)`（`alpha = 1.0`），确保红色果冻/粘液不会带绿边。
- `make_cast_iron_material(tint)`：将原先强制偏蓝灰的下限裁剪（`b >= 0.52, g >= 0.42`）下调至 `0.18`，使暗红铸铁材质能准确呈现深绯红铁质感。

### 3.1 正向帮助色系（偏绿色：翡翠绿 / 薄荷青绿）

- **地面加速带 `BoostPad`**：底板翡翠绿 `Color(0.14, 0.80, 0.44)` + 发光奶白前向箭头纹。
- **空中星环 `AerialBonusRing`**：基础环与繁殖环外圈由橙黄色统一改为明亮翠绿 `Color(0.18, 0.84, 0.48)`，内圈磨砂青绿 `Color(0.52, 0.94, 0.72, 0.88)`；追击环外圈为轻盈薄荷绿 `Color(0.46, 0.92, 0.74)`。
- **弹簧起飞垫 `SpringPad`**：顶垫由玫红色改为弹性嫩绿 `Color(0.20, 0.82, 0.50)` + 奶白向上箭头纹。
- **顺风助推爆炸桶 `ExplosiveBarrel`**：未引爆桶身使用 `TEX_BARREL_TAILWIND_GREEN`（无贴图回退色 `Color(0.18, 0.78, 0.46)`）配奶白箍环；引爆后仍切换为灰黑焦壳 `EMPTY`（`Color(0.28, 0.25, 0.24)`），明确传达「已消耗」。
- **有利风区 `WindZone`（`tailwind` / `updraft`）**：清透薄荷绿流线 `Color(0.42, 0.88, 0.66, 0.42)`。

### 3.2 负面减速与障碍色系（偏红色：珊瑚红 → 砖红 → 深暗绯红）

- **减速粘液区 `SlimeZone`**：由紫色改为粘稠莓果绯红 `Color(0.84, 0.20, 0.26, 0.74)`。
- **巡逻史莱姆 `BouncerSlime`（3kg）**：由亮绿色改为鲜珊瑚红果冻外层 `Color(0.88, 0.24, 0.26)` + 亮绯红内核 `Color(0.98, 0.42, 0.40)`，彻底消除与加速带的同色误导。
- **木箱障碍 `CrateObstacle`**：
  - 500g 轻木箱：由蓝漆木箱改为浅珊瑚红木纹（`TEX_CRATE_BALSA_WOOD` 叠乘 `Color(0.94, 0.44, 0.38)`）；
  - 2kg 重木箱：深砖红木纹 `Color(0.70, 0.18, 0.16)` 配暗红褐箍带 `Color(0.44, 0.14, 0.13)`。
- **球瓶障碍 `WoodenPin`（800g）**：暖浅红陶瓷瓶身 `Color(0.96, 0.56, 0.50)` + 深绯红颈环 `Color(0.80, 0.14, 0.14)`。
- **空中阻挡物 `AerialBlocker`**：
  - 250g 软气球 `soft_balloon`：鲜珊瑚红 `Color(0.92, 0.30, 0.28)`（气球结 `Color(0.78, 0.20, 0.18)`）；
  - 12kg 悬浮铁块 `mag_iron`：暗红铸铁 `Color(0.56, 0.20, 0.20)` + 绯红磁环 `Color(0.92, 0.36, 0.34, 0.76)`。
- **重型壶铃 `ShieldBrute`（20kg）**：深暗绯红铸铁 `Color(0.48, 0.16, 0.16)` + 珊瑚红提手 `Color(0.86, 0.34, 0.30)`。
- **不利风区 `WindZone`（`headwind` / `high_downdraft_left` / `high_downdraft_right`）**：偏红警示气流 `Color(0.92, 0.32, 0.28, 0.40)`。

### 3.3 中性混合机制色系（低饱和奶白 / 暖杏黄）

- **弹球缓冲桩 `PinballBumper`**：奶白立柱 `Color(0.98, 0.95, 0.88)` + 暖杏黄弹力环 `Color(0.94, 0.78, 0.42)`。
- **横向风区 `WindZone`（`cross_left` / `cross_right`）**：柔和淡米白半透明气流 `Color(0.94, 0.90, 0.78, 0.36)`。

---

## 4. 局内 HUD 与球侧推力手掌设计

### 4.1 顶部时间栏（`HudOverlay`）

- 居中放置紧凑圆角卡片（宽约 `360px`），移除右上角种子胶囊与汉字 `"第X关"`：
  - 上排水平居中：左侧轻量关卡角标 `#1`（`14px` 次要墨色）+ `icon_timer.png`（`26×26`）+ `_timer_label`（`28px`，显示 `30.00 s`）；
  - 下排：`TimeBar`（`ProgressBar`，`0..100`，值为 `(1.0 - time_remaining / ROUND_SECONDS) * 100.0`，高 `10px`）；
  - 当 `time_remaining <= 8.0` 秒时，倒计时数字与 `TimeBar` 填充色切换为 `UiTheme.CORAL_ALERT` 红色预警。

### 4.2 右侧半透明跑道进度条（`HudOverlay`）

- 锚定于屏幕右侧垂直居中（`offset_left = -76, offset_right = -16, offset_top = -175, offset_bottom = 175`），底板采用低遮挡半透明样式（背景 alpha `0.36`，边框 alpha `0.32`）：
  - **顶端**：`icon_flag_finish.png`（`28×28`，替代 `"终点"` 文字）；
  - **中段**：竖向轨道容器，内含 `TrackBar`（`FILL_BOTTOM_TO_TOP`，宽 `14px`，高 `210px`，翠绿填充）以及前景叠加的 `TrackBallMarker`（`24×24` 的 `icon_ball_marker.png`，按当前进度比例 `ratio = clampf(progress_m / length_m, 0.0, 1.0)` 动态定位在轨道对应高度）；
  - **底端**：`icon_track_start.png`（`24×24`，替代 `"始点"` 文字）+ 极简剩余米数 `_remaining_label`（`13px`，仅显示如 `377 m`，移除 `"剩余"` 前缀）。

### 4.3 周边极简清理与右下角速度胶囊（`HudOverlay`）

- 移除左下角常驻按键说明、当前构筑长文本面板、质量文字行以及本关破障/坠落计数文字。
- 右下角仅保留紧凑半透明胶囊：
  - 主行：`icon_speed.png`（`24×24`）+ `_speed_label`（`24px`，`14.2 m/s`）；
  - 储能行（仅当 `build.get_level("loss_cell") > 0` 时显示）：`icon_energy_cell.png`（`18×18`）+ 琥珀色 `_cell_bar` + 紧凑数值 `16.2 / 60 J`。

### 4.4 球侧物理施力手掌动画（`PushPalm` & `GameWorld3D`）

- **物理施力侧映射规则**：
  - 当向右施力（`right_active == true` 或 `thrust_axis > 0.05`）时，推力从球体左侧向右施加：**显示球体左侧手掌 `LeftPalm`**（掌心朝右）；
  - 当向左施力（`left_active == true` 或 `thrust_axis < -0.05`）时，推力从球体右侧向左施加：**显示球体右侧手掌 `RightPalm`**（水平镜像，掌心朝左）；
  - 当左右同时按住时：**`LeftPalm` 与 `RightPalm` 同时显示**在球体两侧；
  - 当松手或处于坠落拉回状态（`respawning == true`）时：两侧手掌立即隐藏。
- **屏幕坐标实时跟随**：
  - `GameWorld3D._refresh_hud()` 通过 `chase_camera.unproject_position(player_ball.global_position)` 计算球心屏幕坐标 `ball_screen_pos` 及球体屏幕投影半径 `ball_screen_radius`，传入 `hud_overlay`；
  - 若在单元测试中直接调用 `hud.update_from_state(...)` 未提供投影坐标，默认回退至画布中心偏下位置 `Vector2(size.x * 0.5, size.y * 0.62)` 与默认半径 `44.0 px`；
  - `LeftPalm` 位于球心左侧 `ball_screen_pos.x - ball_screen_radius - 8.0 - palm_w`，`RightPalm` 位于球心右侧 `ball_screen_pos.x + ball_screen_radius + 8.0`，并对屏幕安全边距做 `clamp` 防止越界。
- **半透明推压动效**：
  - `PushPalm` 尺寸 `84×84`，基础透明度维持在 `0.50..0.66` 之间；
  - 按住期间以 `5.5 Hz` 循环执行朝向球心的前推位移（峰值 `10 px`）与接触瞬间的轻微弹性形变（`scale` 在 `Vector2(1.0, 1.0)` 与 `Vector2(0.92, 1.07)` 间平滑过渡）。

---

## 5. 过关顶部横幅与极简奖励选卡 UI

### 5.1 过关顶部横幅（`UpgradeDraftPanel`）

`show_choices(cleared_level, previews, next_length_m, report)` 顶部横幅只展示三项信息，全部采用「图标 + 纯数字」无前缀排版：

- **主视觉并列焦点（`28px` 醒目字号 + `28×28` 图标）**：
  - 通关耗时：`[icon_timer]  7.42 s`（读取 `report.get("elapsed_s", 0.0)`）
  - 冲线速度：`[icon_speed]  14.6 m/s`（读取 `report.get("finish_speed_mps", 0.0)`，使用 `SAGE_ACCENT` 绿色高亮）
- **次要辅助胶囊（`16px` 柔和墨色 + `20×20` 图标）**：
  - 下一关长度：`[icon_next_track]  → 150 m`（读取 `next_length_m`，四舍五入为整数米；当 `next_length_m <= 0` 时隐藏该胶囊）
- 不显示坠落次数、剩余时间、种子、关卡口号等其他任何文字。

### 5.2 奖励卡面极简化（`UpgradeEffects` & `UpgradeDraftPanel`）

`UpgradeEffects.preview(...)` 在保留原有字段以兼容底层公式验证的同时，输出面向极简 UI 的结构化展示字段：

- `icon_key`：`"mass" | "boost" | "wave" | "ring"`；
- `metric_label`：2～4 字纯净属性/效果名（不含 `"示例 ·"` 或条件长句）：
  - 属性类：`质量`、`半径`、`弹性`、`阻尼`、`空中重力`、`空中侧推`；
  - 事件/机制类：`落地提速`、`落地冲量`、`反弹提速`、`破障提速`、`破障冲量`、`储能容量`、`场景借力`、`震波半径`、`额外星环`、`腾空提速`、`追击推进`；
- `value_change_text`：纯前后数值与单位对比（如 `1.50 → 1.32 kg`、`4.00 → 8.00 m/s`、`60.0 → 120.0 J`、`0 → 1`、`1.00 → 1.20 ×`；若触发属性上限则附带简短 `（上限）`）；
- `badge_text`：相对变化胶囊文本（如 `-12%`、`+100%`；首级从 0 解锁的机制显示 `NEW`）。

默认卡面布局（宽 `336px`，高 `270px`，比旧版更紧凑利落）：

1. **顶栏**：左上快捷键角标 `1/2/3` + 属性维度图标（`44×44`）+ **词条名称**（`24px`）+ 右侧等级胶囊 `Lv.0 → 1`；
2. **核心数值区（垂直居中放大）**：
   - `metric_label`（`16px` 次要墨色）
   - `value_change_text`（`26px` 主墨色醒目对比）
   - 独立圆角增幅徽章 `badge_text`（`15px` 翠绿高亮底衬）
3. **默认卡面移除项**：
   - 移除 `"示例 ·"`、`"变化："` 等前缀文字；
   - 移除 `short_cost` 代价句子与路线触发提示；
   - 移除卡片内的 `"数值详情 · F1"` 按钮与底部 `"选择"` 按钮；
   - **整张卡片支持鼠标悬停高亮与左键点击直接选择**，同时完整保留键盘 `←/→/A/D` 切换、`Enter/Space` 确认、`1/2/3` 快选；
4. **按需详情（`F1`）**：底部仅保留极简小字提示 `1/2/3 或点击选卡 · F1 详情`；按下 `F1` 后卡片展开原有的公式条件、历史实际增量与全局保护说明（`45m/s`、`85m/s`）。

---

## 6. 模块职责与改动边界

- `src/ui/ui_assets.gd`（新增）：UI 透明图标纹理缓存与 Headless 安全加载。
- `assets/ui/*.png` & `assets/textures/barrel_tailwind_green.png`（新增）：由 `gpt-image` 生成并经裁切缩放处理的 13 个视觉资产。
- `src/core/material_library.gd`：新增正/负/中性语义色板常量，修复果冻描边硬编码绿色与铸铁材质蓝色下限问题，接入绿色助推桶贴图。
- `src/track/entities/*.gd`：将加速带、星环、弹簧垫、爆炸桶、风区、粘液区、巡逻史莱姆、轻重木箱、球瓶、气球/悬浮铁块、重型壶铃、弹球桩统一对齐到新色系。
- `src/upgrades/upgrade_effects.gd`：生成纯净 `metric_label`、`value_change_text`、`badge_text` 与 `icon_key`。
- `src/ui/upgrade_draft_panel.gd`：重构图标化过关顶部横幅（耗时 + 冲线速度 + 下一关长度）与极简可点击属性卡面。
- `src/ui/hud_overlay.gd`、`src/ui/push_palm.gd`、`src/gameplay/game_world_3d.gd`：重构去文字化顶部时间栏、带小球游标的右侧半透明跑道条、右下角极简速度/储能胶囊，以及跟随球体屏幕投影的物理施力侧半透明手掌动画。

---

## 7. 测试与验收标准

自动化测试与截图验证需覆盖：

1. **奖励预览与极简卡面测试（`tests/test_upgrade_ui.gd`）**：
   - 验证默认卡面展示属性名称、实际前后数值（如 `1.50 → 1.32`、`4.00 → 8.00`）与增幅徽章（`+100%`、`NEW`），且默认不包含代价长句、保护裁剪长文、`"示例 ·"` 或重复按钮文字；
   - 验证整张卡片点击选择、键盘 `1/2/3` 及 `F1` 展开详情正常工作；
   - 验证过关顶部同时展示通关时间、冲线速度与下一关长度（如 `225 m`），且不展示坠落次数或剩余时间。
2. **局内 HUD 与物理施力侧手掌测试（`tests/test_upgrade_ui.gd`）**：
   - 验证 `TimeBar` 随经过时间增长、`TrackBar` 与 `TrackBallMarker` 随跑道距离进度同步移动；
   - 验证**向右施力（`thrust_axis > 0` / `KEY_RIGHT`）显示左侧手掌 `LeftPalm`（位于球心屏幕坐标左侧）**，**向左施力（`thrust_axis < 0` / `KEY_LEFT`）显示右侧手掌 `RightPalm`（位于球心屏幕坐标右侧）**，左右同按两侧同时显示，松手及 `respawning` 救援时均隐藏；
   - 验证局内 HUD 不再包含种子文本、按键说明长句与坠落/破障文字统计。
3. **赛道物品色系回归测试（`tests/test_entities.gd`）**：
   - 验证全部实体原有物理质量、碰撞层、冲量阈值与持久性测试 100% 继续通过；
   - 新增色系语义检查（在无头模式下直接校验 `MaterialLibrary` 各实体材质/语义色常量与 `WindZone.wind_tint`：正向主色调 `g > r`，负面主色调 `r > g`，巡逻史莱姆不再为绿色，爆炸桶未引爆材质指向绿色助推桶资源）。
4. **原生画面截图验收（`tests/fixtures/render_upgrade_ui.gd`）**：
   - 导出局内 HUD（含推力手掌、右侧跑道条、顶部时间栏）、过关选卡界面及赛道正负色系实景截图至 `build/screenshots/` 并进行视觉核验；
   - `./scripts/test.sh` 全量测试通过。
