extends RefCounted

## **受击闪烁**（第 20 轮新增）：生物受到伤害时短暂地柔和闪一下白。
##
## ── 业主的规格（第 20 轮原话）────────────────────────────────
##   *"当一个生物（不论是植物还是僵尸）受到一次伤害时，无论伤害显示功能是否开启，
##   它都会短暂地、柔和地闪烁一下（和原版 pvz 一样）（具体来说就是加上一个白色遮罩，
##   在极短的时间内不透明度从 0 匀速变成一个柔和的数值[比如可能是 0.25 或 0.333 或 0.5]，
##   保持 1 厘秒[这里暂时写 1 厘秒，方便我之后看实际动画效果再改]，
##   然后再在极短的时间内匀速变回 0）。"*
##
## ── 为什么抽成独立模块 ──────────────────────────────────────
##   植物与僵尸是两个没有共同基类的实体（都 `extends Node2D`），
##   但"受击闪一下"的表现必须一致。把**计时**放这里唯一一份，
##   实体只负责把自己的占位图形的 `flash_amount` 设成算出来的值。
##
##   占位图形那边（`gameplay/placeholder_visual.gd`）只认一个 0~1 的
##   `flash_amount`，不认识"计时"这回事 —— 这样以后真实美术接入（G1）时，
##   闪烁可以直接挪到 `modulate` / 着色器上，而不必改这里的规则。
##
## ── 三个阶段的时长（业主留下的"之后可调"提示都标在常量上）────
##   淡入 -> 保持 -> 淡出，全部用**厘秒**（本作唯一的时间单位，1 物理步 = 1 厘秒）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 白色遮罩的最高不透明度。业主给的候选是 0.25 / 0.333 / 0.5，
## 取中间的 0.333（"柔和"但看得清）。真正好不好看由业主看实机再定。
const PEAK_ALPHA := 0.333

## 淡入时长（厘秒）。业主说"极短"，这里给 2 厘秒（= 2 物理步，约 1/30 秒）。
const FADE_IN_CS := 2
## 峰值保持时长（厘秒）。业主明确："这里暂时写 1 厘秒"。
const HOLD_CS := 1
## 淡出时长（厘秒）。比淡入略长一点，观感上是"闪一下然后化掉"，而不是硬切。
const FADE_OUT_CS := 4

## 一次闪烁的总时长（厘秒）
const TOTAL_CS := FADE_IN_CS + HOLD_CS + FADE_OUT_CS


## 按"已经过去多少厘秒"算当前遮罩不透明度。
##
## 三个阶段都是**匀速**（业主："匀速变成" / "匀速变回"），所以这里是三段线性。
## `age_cs` 超出总时长时返回 0（= 闪烁已经结束）。
static func alpha_at(age_cs: int) -> float:
	if age_cs <= 0:
		return 0.0
	if age_cs < FADE_IN_CS:
		# 淡入：0 -> PEAK_ALPHA
		return PEAK_ALPHA * (float(age_cs) / float(FADE_IN_CS))
	if age_cs < FADE_IN_CS + HOLD_CS:
		# 保持
		return PEAK_ALPHA
	var fade_age := age_cs - FADE_IN_CS - HOLD_CS
	if fade_age >= FADE_OUT_CS:
		return 0.0
	# 淡出：PEAK_ALPHA -> 0
	return PEAK_ALPHA * (1.0 - float(fade_age) / float(FADE_OUT_CS))


## 闪烁是否已经结束（调用方据此停止推进、把遮罩归零）
static func is_finished(age_cs: int) -> bool:
	return age_cs >= TOTAL_CS


## 调试显示用
static func describe(age_cs: int) -> String:
	return "flash %dcs alpha=%.3f (peak %.3f, total %dcs)" % [
		age_cs, alpha_at(age_cs), PEAK_ALPHA, TOTAL_CS]
