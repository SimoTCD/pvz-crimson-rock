extends RefCounted

## **一条"会自己消失"的界面提示**（第 41 轮新增）。
##
## ── 业主第 41 轮的规格（原文）────────────────────────────────
##   *"选择方案 1，但保持 2.5 秒，然后花费 0.5 秒匀速淡出消失。目前的阳光不足、
##   冷却时间未到等其他提示也请一并修改成这个原则。"*
##
## ── 为什么抽成一个小类 ──────────────────────────────────────
##   第 41 轮之前，"为什么不能种"这类提示（`ui/seed_pack.gd` 的 `_message`）
##   是**一直挂着**的 —— 玩家点一下卡没种下去，那行字就永远留在屏幕上，直到
##   下一次成功种植或选卡。现在同一条规则要服务三处：
##     ① 左侧卡槽下方（阳光不足 / 冷却中 / 格子被占 / 次数用完）；
##     ② 右侧叶绿素那一行下方（没有叶绿素）；
##     ③ 主菜单（"尚未开放"）。
##   每个界面各写一遍计时迟早会不一致，所以**规则只留这一份**。
##
## ── 用它要写三行 ────────────────────────────────────────────
##   ```gdscript
##   var _message := FadingMessage.new()      # ① 持有一个
##   _message.show(tr(reason))                # ② 要显示时 show()（空串 = 立刻清掉）
##   _message.age(delta * 100.0)              # ③ 自己的 _process 里推进（delta 秒 -> 厘秒）
##   ```
##   画的时候用 `is_visible()` / `alpha()` / `text`（见 `ui/seed_pack.gd::_draw_message()`）。
##
## ── 时间口径 ────────────────────────────────────────────────
##   `HOLD_CS` / `FADE_CS` 都按**厘秒**（本工程的统一时间单位），
##   但年龄是**浮点**：按整步累加会让淡出"一顿一顿"（与伤害数字同一个理由，
##   见 `gameplay/battle_ui.gd` 里"为什么不用整数年龄"的说明）。
##
##   ⚠ 它走的是**界面自己的真实时间**（`_process(delta)`），不是游戏时间 ——
##     提示属于界面，暂停游戏时它照样到点消失。这是有意为之：暂停界面一开，
##     底下的提示不该一直亮着。
##
## 实现约定：不使用 class_name，一律通过
##   const FadingMessage = preload("res://core/fading_message.gd")
## 引用。

## **保持完全不透明**多久（厘秒）—— 业主："保持 2.5 秒"
const HOLD_CS := 250.0
## 之后**匀速淡出**多久（厘秒）—— 业主："花费 0.5 秒匀速淡出消失"
const FADE_CS := 50.0
## 一条提示从显示到彻底消失的总时长（厘秒）= 保持 + 淡出
const TOTAL_CS := HOLD_CS + FADE_CS

## 提示的**标准配色**（第 41 轮）：左侧卡槽下方"为什么不能种"、右侧
## "没有叶绿素"、主菜单"尚未开放"都用这一套 —— 免得三处各挑一个黄色。
## 画的时候把 `alpha()` 乘进这两个颜色的 alpha 里即可。
const COLOR_TEXT := Color(1, 0.85, 0.4)
const COLOR_OUTLINE := Color(0, 0, 0, 0.8)

## 当前要显示的文本（空串 = 什么都不画）
var text := ""
## 已经显示了多久（厘秒，浮点）
var age_cs: float = 0.0


## 显示一条提示（**重新计时**）。传空串等价于 `clear()`。
func show(new_text: String) -> void:
	if new_text == "":
		clear()
		return
	text = new_text
	age_cs = 0.0


## 立刻清掉（不等淡出）。成功种植 / 换选一张卡这类"状态变了"的时候用。
func clear() -> void:
	text = ""
	age_cs = 0.0


## 推进时间。`cs` 是**厘秒**（`_process(delta)` 里传 `delta * 100.0`）。
## 到点自动清掉，于是 `is_visible()` 会变回 false。
func age(cs: float) -> void:
	if text == "" or cs <= 0.0:
		return
	age_cs += cs
	if age_cs >= TOTAL_CS:
		clear()


func is_visible() -> bool:
	return text != ""


## 现在的不透明度：1 = 完全不透明（前 `HOLD_CS`），之后线性降到 0。
func alpha() -> float:
	if text == "":
		return 0.0
	if age_cs <= HOLD_CS:
		return 1.0
	return clampf(1.0 - (age_cs - HOLD_CS) / FADE_CS, 0.0, 1.0)


## 调试读数用
func describe() -> String:
	return "msg=%s age=%.0fcs alpha=%.2f" % [text, age_cs, alpha()]
