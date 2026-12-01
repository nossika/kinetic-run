# 原始数据

大样本来自审阅前提交`1b0023d`。`post-review-*`为修复后三类边界错误后的开发种子1001–1002回归，单独汇总，不并入总体。

最终对照使用 `visible-v2` 控制器：开发集1001–1020，独立验证集2001–2030。
`dev-input-delay.jsonl`仅使用种子1001，决策间隔由6帧变成12帧，单列不并入总体。
正常成长每关开始恰有n−1次选卡，固定构筑及交互实验不与其混算。
每个JSONL均保留失败；`summary.json`的中位余时包含失败的0秒。
`manifest.json`记录引擎、规则、种子与相关源文件指纹。

`development-trials/`是调参过程，不是独立验证：
- `dev-whiteball`：中央缓冲桩，visible-v1。
- `dev-corridor`：侧道缓冲桩，visible-v1。
- `dev-corridor-rugby20`：侧道缓冲桩，橄榄球阻尼0.20实验，未采用。
- `dev-rugby-control-v2`：改进转向时机的先行复测，正式全量复测另见主目录。

不要把这些尝试合并扩大最终样本量。物理接触在临界点有运行差异，种子保证布局/抽卡可复现，不承诺物理轨迹逐位一致。

重新汇总：

```sh
python3 scripts/summarize-balance.py docs/balance/data/holdout-*.jsonl > build/balance/holdout-summary.json
```
