# 无尽构筑 v1：实施与标定报告

2026-12-01。下文大样本对应审阅前提交`1b0023d`；审阅修复后的小样本另列于文末，不与大样本混算，也不把旧统计当成修复后重跑的结果。运行规则 `endless-v1`，Godot 4.6.2 / Jolt，物理步长1/60秒。

## 结论与交付状态

代码已实现无限增长的关卡、每关固定30秒、18个通用词条、统一物理事件和可解释奖励预览。前5关无构筑的独立验证450场通过448场，各底盘/各关均达到预先设定的成功率≥95%、中位余时≥6秒的诊断目标。

**后期构筑强度仍需迭代。** 独立验证中，随机、重复堆叠、机制优先策略中位通过13.5、15、14关，尚未证明“机制选卡显著优于随机”。三环组合能触发，但未稳定优于等次数外力强化。不能据此宣布平衡性和涌现强度已经验收。

完成了原生1280×720渲染、Web选球→过关→奖励→下一关→超时流程和中文字体复测。两组各3人的真人体验检查尚未进行，音效未做人工听感验收。代码交付与真人体验验收分开。

## 测量方法

- 开发集：1001–1020；冻结规则和控制器后，独立验证集：2001–2030。未用验证集失败回调参数。
- `visible-v2`代理仅观察当前球状态及前方35m内的几何、缓冲桩、重物和逆风区；每6个物理帧选择左/右/松手。分岔和坡道提前10m转向，窄桥提前22m回中。所有选卡策略使用同一操作策略，不看未来随机奖励。
- 白板样本按三种底盘分别独立运行1–5关，不带卡；正常成长每过一关只选一次，第n关开始严格n−1次选卡；交互实验在第10关以等次数固定构筑比较；冻结实验从第9关开始保留8次选卡，不再成长。
- 正常成长与冻结实验上限40关；本批每条跑局都先失败，未因上限截断。失败样本保留实际进度、30秒耗时、0秒余时，全部进入中位数。
- “机制策略”是可审计的固定优先级启发式，不是最优构筑搜索。它偏好碰撞/落地波和推进，却不会主动追逐每个可破坏物或星环。这限制了对机制上限的判断；当前结果不能外推为高手上限或真人成功率。
- 同种子布局和奖励随机流可复现；Jolt接触临界点可能出现运行差异，不承诺轨迹逐位一致。先行橄榄球复测19/20，正式开发集20/20，均保留原始记录。

[原始数据说明](data/README.md) · [源文件指纹与实验配置](data/manifest.json) · [机器可读汇总](data/summary.json)。最终四类实验共3722条关卡记录，另有15条输入迟误样本；早期开发尝试单列，不混入最终统计。

## 前5关：无构筑

表格为独立验证的“通过数/30；中位剩余秒数”，失败以0秒计入。

| 底盘 | 第1关 | 第2关 | 第3关 | 第4关 | 第5关 |
| --- | --- | --- | --- | --- | --- |
| 圆球 | 30/30；21.12 | 30/30；20.20 | 30/30；18.42 | 30/30；17.13 | 30/30；15.90 |
| 橄榄球 | 30/30；15.68 | 30/30；13.88 | 30/30；11.58 | 29/30；8.00 | 30/30；9.50 |
| 圆边滚筒 | 30/30；20.78 | 30/30；19.82 | 30/30；17.84 | 30/30；16.60 | 29/30；15.42 |

开发集300/300通过，各底盘第5关中位余时：圆球15.93、橄榄球7.22、滚筒15.38秒。验证集两次失败均无坠落：2009滚筒第5关到196.34/200m，2018橄榄球第4关到120.07/180m。保留偶发的接触耗速，并未通过补时或赠卡修正失败。

输入迟误检查把代理反应间隔从100ms改为200ms，固定开发种子1001，三底盘共15/15通过，第5关余时分别16.23、12.18、12.52秒。此检查只验证一个场景，不代表全部容错分布。

校准只保留一项场景改动：缓冲桩移到镜像侧道x=±4.3m，数量、质量、后期密度不变，留出中央路线。橄榄球阻尼0.20实验未稳定消除失败，最终保持0.32。逐帧追踪发现旧代理提前22m切入后方分岔，会横穿当前路段的重物；修正代理转向时机后重跑全部四类对照。没有缩短关长或延长时间。

## 同次数交互：第10关

除三环与其对照各3次选卡外，其他各4次。A+B各2级，单项对照4级；报告包含没有优势的组合。

| 构筑 | 开发集通过/20 | 开发中位余时 | 验证集通过/30 | 验证中位余时 |
| --- | --- | --- | --- | --- |
| 配重块×4 | 20 | 7.68s | 27 | 7.50s |
| 破障喷口×4 | 19 | 8.14s | 28 | 8.39s |
| 配重块×2＋破障喷口×2 | 19 | 7.69s | 28 | 7.72s |
| 高弹外皮×4 | 18 | 7.05s | 29 | 7.73s |
| 落地折射×4 | 20 | 9.39s | 28 | 9.46s |
| 高弹外皮×2＋落地折射×2 | 19 | 9.84s | 27 | 9.88s |
| 破障震波×4 | 20 | 7.71s | 29 | 7.86s |
| 破障震波×2＋破障喷口×2 | 20 | 7.96s | 30 | 8.26s |
| 星环繁殖＋滞空点火＋追星尾迹 | 20 | 7.87s | 29 | 7.76s |
| 借力帆×3 | 20 | 7.60s | 30 | 8.01s |

这些是描述性结果，尚未做显著性推断。加重没有改善固定冲量推进：相同冲量下质量增加会降低速度收益，符合预览的代价说明。高弹＋落地折射的余时略高，但验证成功率更低；波＋推进在该操作策略下有小幅改善，尚不足以证明稳定强连锁。

验证集三环组合实际收集23个基础环、4个繁殖环、13个追击环；点火累计兑现108m/s额外推进，繁殖环8m/s、追击环26m/s。这里的累计推进是多次瞬时增速的和，**不是最终速度或节省时间**。追击环不产环的规则由实际链路回归测试验证；这批样本没有显示该组合稳定优于3级借力帆。

## 正常成长与冻结构筑

| 策略 | 开发中位已过关数 | 验证中位已过关数 | 验证初始连续余时≥6s关数 |
| --- | --- | --- | --- |
| 随机合格选卡 | 14 | 13.5 | 10 |
| 偏好重复堆叠 | 14.5 | 15 | 11 |
| 机制优先 | 13.5 | 14 | 10 |

全部正常成长2168条样本的选卡次数合法，没有越级赠卡。上表“连续宽松关数”包含教学关，不能解释为强组合形成后的红利期。

冻结8张构筑为破障震波、破障喷口、震地膜、落地折射、高弹外皮、三环词条各一次。第9关起不再选卡，开发中位再过5.5关、验证再过5关；初始连续余时≥6秒仅2.5/1.5关。**没有达到“有效强组合形成后约5–10关仍宽松”的调参参考**；这组固定构筑本身也未被证明是强组合，不以动态放宽难度补齐指标。

验证集正常成长中，机制策略记录1644次有效落地、463次破障、80次反弹、144个追击环；随机策略为1414、454、51、68。机制策略确实更多兑现落地折射和追击环，但中位通过关数优势仍小。事件数量受跑局长度影响，不是独立的强度证明。逐关实际推进、裁剪和事件记录均在原始JSONL中。

## 安全保护与运行验证

最终四类样本中，队列峰值5，未触发12m波半径、85m/s总速或每步+45m/s自推裁剪；碎片32m/s保护共7次（开发正常成长2次、验证正常成长5次）。样本未触发的保护不能视作无效：专门的边界测试覆盖64事件预算、跨帧队列、速度裁剪、半径上限、目标回收和取消记录。

- 全量测试：`./scripts/test.sh`，16 suites / 28686 assertions / 0 failures（审阅修复后）。日志中的macOS系统证书读取错误为现有环境问题；脚本遇到GDScript运行时错误会失败，不能靠退出码0掩盖异常。
- 原生渲染：1280×720，18词条完整结算、三选一/单选/详情滚动、满构筑HUD均检查。见[奖励卡](screenshots/draft-three.png)、[数值详情](screenshots/draft-details.png)、[HUD](screenshots/hud-full-build.png)、[结算](screenshots/summary.png)。
- Web：匹配4.6.2模板导出成功；实测选球、第一关、奖励、下一关和超时结算，F1详情展开期间倒计时不变；采集的控制台没有error/warn。旧字体缺字在网页复测中暴露，已改用附带OFL许可的Noto Sans SC子集；对全部源码中文字符做覆盖测试，并重新在Web检查“橄榄球、追星尾迹”等文字。
- 导出时Godot尝试保存沙箱外的编辑器偏好被拒绝，但导出包成功生成并通过上述网页运行验证。
- 稳定安全飞行、坠落抑制、同帧基础环/追击环收集、暂停TTL和救援清理由真实运行链路测试覆盖；没有为了基准移除坠落惩罚。
- 真人两组各3人、人工音效听感：**未完成**。后续重点应是让玩家主动利用场景形成强组合，并确认复杂公式能否被奖励预览有效解释，而不是先加更多词条。

## 复现

```sh
./scripts/test.sh
./scripts/benchmark.sh --seed-set=dev --mode=whiteball --output=res://build/balance/dev-whiteball.jsonl
./scripts/benchmark.sh --seed-set=holdout --mode=interaction --output=res://build/balance/holdout-interaction.jsonl
./scripts/benchmark.sh --seed-set=holdout --mode=run --output=res://build/balance/holdout-run.jsonl
./scripts/benchmark.sh --seed-set=holdout --mode=frozen --output=res://build/balance/holdout-frozen.jsonl
python3 scripts/summarize-balance.py build/balance/holdout-*.jsonl
./scripts/build-web.sh
```

三种底盘的白板测量一次命令全部执行。快速排错可用`--limit-seeds=1 --shape=rugby --trace=true`；`--decision-frames=12`是额外迟误场景。保留`--rugby-damp`仅供重现被否决的开发实验，正式数据没有启用它。

## 执行中的决策记录

以下逐项保留实施期间的判断及代价，便于后续审阅。

- Ruling: Use verified task test logs for ledger instead of rerunning unchanged passing suites solely for bookkeeping — developer requires avoiding unnecessary repeat tests — cost: completion script not used, evidence remains in named logs.
- Ruling: Wait for new rigidbody registration before thrust assertion — old suite assumed execution phase, newly preceding asynchronous suite exposed one-step sampling lag — costs one setup frame, unchanged thresholds.
- Ruling: Replace random population assertions with fixed-slot budget assertions while retaining geometry and rigidbody clearance tests — random high-air clutter/level-driven wind conflicts with fixed budgets — costs removing random sky platform population (geometry assets retained for future authored routes).
- Ruling: Compare jump opportunities including WaveHills crests and RampGap, not spring-pad count alone — equivalent jump budget uses existing geometry — costs different launch feel across geometry, to measure in balance benchmarks.
- Ruling: Move slope stability fixture to level5 object block — heavy obstacles now introduced later and opening launch block can rise in world Y — costs no longer testing descent on arbitrary opening geometry; same physical thresholds retained.
- Ruling: Retired progress watermark plus window-local consumed IDs replaces an ever-growing global consumed-ID set — rear areas keep geometry only when revisited, IDs pruned behind permanent retirement — costs uncollected rewards in retired areas cannot be recovered by backtracking, consistent with forward runner and no respawn farming.
- Ruling: Physically separate simultaneous test generators — their overlapping collision geometry hid gaps and triggered Jolt area overlap errors — costs none to production, signatures remain local and comparable.
- Ruling: Keep transitional dictionary dispatch and depth constant until Tasks7/8 replace live consumers — removing the constant immediately breaks barrel compilation — costs intermediate branch still uses per-dispatch caps/depth limit; must remove in Task8.
- Ruling: Retire old overload/twin/tungsten immunity assertions and obsolete seven-card versus zero-card speed-ratio test — their mechanics are explicitly removed — preserve real collision/sky/floor fixtures with atomic traits or fixed-stat fixtures; equal-card emergent balance comparison remains Task12.
- Ruling: Existing wind fixtures use rank25 external_sail to retain their original 1.75x physical-force conditions — isolates wind application regression from rank1 rebalance — rank1 1.15x independently covered by new formula test.
- Ruling: Test loader rejects non-instantiable scripts — compile errors previously stalled a suite without exiting — costs no game behavior, clearer failure exit.
- Ruling: Reconstruct v_before = solver v_after - total contact impulse/m, without subtracting gravity or using previous-frame fallback — Jolt restitution fixture under constant external force passes before10.659 after-3.1717 and ignores injected999 history — costs translational-only boundary as explicitly specified, rotational work not attributed.
- Ruling: Use actual support contact instead of y-near-floor shortcut; add real floor to old damping fixture — shortcut treated gaps as supported — costs stricter flight classification, covered by sky/gap tests.
- Ruling: Resolve queued effects at the end of step_ball for both world and physical fixtures — a complete simulation step must expose final velocity — costs callers must not separately flush a second simulation step.
- Ruling: Retain real bumper restitution and remove fabricated radial minimum kick — normalized rebound and facility boost now account separately — costs changed bumper feel to validate during calibration.
- Ruling: Migrate entity wave and barrel signals to explicit PhysicsEventContext, including fixture listeners — avoids the old implicit player assignment for environmental explosions — costs internal API migration only.
- Ruling: Share the 64-event budget between native debris contact facts and waves — unbounded contact callbacks would bypass the intended schedule limit — costs later receipt of overflow events; snapshots retained.
- Ruling: Replace legacy minimum wave-edge force with linear zero-edge falloff — explicit design contract takes precedence over old entity behavior — costs slightly weaker distant wave pushes, to calibrate in Task12.
- Ruling: Treat runtime SCRIPT ERROR as test failure in scripts/test.sh — Godot can abort one test function yet return exit0 and print a suite pass — costs formerly hidden fixture errors now fail validation; typed test arrays corrected.
- Ruling: Sweep rings before the player effect settlement — their actual boosts must join other same-step intentions before proportional clipping — costs no extra flush or independent cap budget.
- Ruling: Use authored extra ring positions per launch block with an independent hash stream — preserves base obstacle RNG and bounded streaming — costs one extra candidate per launch block instead of broad arbitrary placement; probability remains tunable.
- Ruling: HUD summarizes three owned traits plus remaining count; full build is shown in scrollable summary — prevents eighteen titles covering gameplay — costs full build is not expanded during racing.
- Ruling: Move the fixed-budget bumper to the optional side lane for all stages — development whiteball failures showed central bumper plus adjacent heavy obstacles trapped simple steering — costs players must deliberately steer to the bumper for rebound builds; quotas and length curve unchanged.
- Ruling: Replace the insufficient 858-glyph font with a bundled Noto Sans SC subset and OFL license — native system fallback concealed missing Web glyphs — costs a small typography change, no runtime font or external dependency. Missing-glyph/corridor regressions RED 9 failures→GREEN50 assertions.
- Ruling: Reject the experimental rugby damping 0.20; keep chassis at the spec's 0.32 — trace shows early lane changes hit current obstacles, and damping did not consistently remove failures — costs the rugby chassis retains greater speed variability.
- Ruling: Use visible-v2 agent, delaying ramp/split lane changes to 10m before entry (narrow bridge stays 22m) — visible-v1 crossed medium obstacles while reacting to a later section — costs benchmark conclusions apply to this explicit controller, not human skill; freeze before holdout and retain development failures.

- Ruling: Report negative balance findings rather than tune against holdout — independent results do not establish strong-combo dominance or the 5–10 comfortable-stage reference — costs further balance and human-play iteration remains necessary.


## 最终审阅与修复

按执行计划启动了一次独立全分支审阅（gpt-6.2-astra）。审阅返回三项重要问题和一项次要问题后，因工具额度限制中断，未给出完整最终结论。因此这里不声称独立审阅已全部通过。

重要问题均已在同一轮修复中完成：

1. 重开游戏未清空RunTelemetry历史，导致第二局结算混入上一局关数与坠落。现在所有新局入口都清空统计，保持已经绑定的信号对象；四种重开入口与两局结算回归覆盖。
2. 排队超过64个事件的碎片接触，结算时覆盖了发生时的位置/物理帧。现在在观察接触时保存快照，并沿衍生波和爆炸桶传播；跨帧环境归属竞争也按原始帧判断。
3. 衍生碰撞把爆炸桶、空桶和未分类刚体视为可奖励障碍。现在直接接触与衍生接触共用目标分类，桶的物理反应和所属连锁保留，但不发破障奖励。

新增测试先出现21条预期失败，再变绿；修复后全量16组、28686条断言通过。作者另行检查计时优先级、预览复制/饱和增量、队列预算与弱引用回收、追击环禁止递归/暂停/救援，以及窗口与基准记录边界；未替代尚未完成的独立全量审阅。

**延后的小问题：** 卡牌波半径在纯公式层已经裁剪，队列的`radius_clips`无法记录这条提前裁剪路径。实际半径仍受12m保护，但统计口径不完整；上文“半径裁剪0次”应理解为队列记录，不是全部路径的测量。此次正常成长的等级没有接近该上限。

修复可能影响带破障卡的连锁结果，因此大样本明确保留为审阅前基线。修复后用开发种子1001–1002另跑白板、交互、正常成长和冻结构筑，用于运行回归，不据此重估总体成功率或宣称构筑优势。

- Final Ruling: Continue with author checks after reviewer usage-limit failure — received findings are actionable and local checks remain available — cost: no complete independent whole-branch verdict.
- Final minor (deferred): Preserve effective wave-radius safety while deferring accounting for the pure-formula pre-clamp; diagnostic coverage is incomplete.


| 修复后回归模式 | 记录数 | 通过数 | 失败数（保留） |
| --- | --- | --- | --- |
| post-review-frozen | 13 | 11 | 2 |
| post-review-interaction | 20 | 19 | 1 |
| post-review-run | 88 | 82 | 6 |
| post-review-whiteball | 30 | 30 | 0 |

修复后四类基准均正常结束，无GDScript运行错误，选卡次数契约全部满足。最终Web导出再次在浏览器完成选球→第一关→奖励，控制台error/warn为空。

- Final Ruling: Preserve the local feature branch and review workspace — implementation was authorized here, integration was not newly requested and independent review is partial — cost: merge/push and a complete independent audit remain pending.
