extends RefCounted

## **时间显示的统一格式**（第 17 轮新增，业主明确要求"定义成一个函数"）。
##
## ── 规则（业主原话）────────────────────────────────────────
##   > 单位为秒，如果大于等于 10 秒则向上取整到整数，
##   > 如果小于 10 秒则向上取到一位小数。
##
##   即：
##     12.3 秒 -> "13"     （>= 10，向上取整到整数）
##     10.0 秒 -> "10"
##      9.94 秒 -> "10.0"  （< 10，向上取到一位小数）
##      7.5 秒 -> "7.5"
##      0.1 秒 -> "0.1"
##      0    秒 -> "0.0"
##
## ── 为什么"向上取"而不是四舍五入 ─────────────────────────────
##   这个数字是给玩家看的**倒计时**。向上取意味着"显示 3 秒时一定还剩一点时间"，
##   玩家不会遇到"显示 0 秒但还不能用"的观感问题。
##
## ── 会被谁用到（会反复用到，所以抽成函数）────────────────────
##   - 卡牌正中央的剩余冷却秒数（11.4 / 17.x）；
##   - 土豆地雷名字下方的"还需要多久准备好"；
##   - 将来一切"还需要多久"的展示。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。
##
## 注意：本函数只负责**文本**。要不要显示、显示在哪由调用方决定
## （三者各有独立的显示开关，见 `gameplay/battle/battle.gd` 的 UI 开关）。

## 阈值：大于等于这个秒数就按整数显示（业主指定 10）
const INTEGER_THRESHOLD_SECONDS := 10.0


## 把"剩余时间"格式化给玩家看。
##
## `remaining_cs` 是**厘秒**（本作的最小时间单位，见 4.8：1 物理步 = 1 厘秒），
## 因为玩法侧一律用厘秒计时。传 0 或负数得到 "0.0"。
static func format_seconds(remaining_cs: int) -> String:
	return format_seconds_f(float(remaining_cs) / 100.0)


## 同上，但直接收**秒**（浮点）。给"已经是秒"的场合用。
static func format_seconds_f(seconds: float) -> String:
	if seconds <= 0.0:
		return "0.0"
	if seconds >= INTEGER_THRESHOLD_SECONDS:
		# 向上取整到整数：ceil 之后按整数打印（不要带小数点）
		return str(int(ceil(seconds)))
	# 小于阈值：向上取到一位小数。
	# 先乘 10 再 ceil 再除回去，避免 ceil 到整数后打印成 "8" 而不是 "8.0"。
	var tenths := int(ceil(seconds * 10.0))
	return "%.1f" % (float(tenths) / 10.0)


## 调试显示用：把厘秒同时给出"原始厘秒"与"格式化后的秒"，省得来回换算。
static func describe(remaining_cs: int) -> String:
	return "%dcs(%ss)" % [remaining_cs, format_seconds(remaining_cs)]
