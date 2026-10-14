extends RefCounted

## **冷却时间的常量表**（第 35 轮业主新增）。
##
## ── 业主要的是什么（原话）────────────────────────────────────
##   *"在给植物写 tres 文件时，冷却时间既可以填写一个既定的数值（以厘秒为单位）
##   来支持自定义的冷却时间，也可以填写一个字符串（若如此做，使用这个字符串
##   对应的常量）来使用通过设计原则预定义的常量（none 为 0 厘秒，fast 为 500 厘秒，
##   medium 为 1000 厘秒，slow 为 2000 厘秒，very_slow 为 4000 厘秒）。"
##   *"这样未来如果要大改游戏节奏，那么只需要修改这个常量的定义，
##   不需要把每个植物都重新改一遍。"*
##
## ── 于是它解决的是"游戏节奏"这件事 ──────────────────────────
##   冷却值散落在十几个 `.tres` 里时，"整体调快/调慢"要逐个数着改，
##   而且改完就看不出"哪些植物本来是同一档"。
##   现在它们是**五个有名字的档位**，改一档 = 改本文件的一行常量。
##
## ── 两种写法都认（这是业主明确要求的）────────────────────────
##     `.tres` 里写数字：`cooldown_cs = 750`      -> 直接用这个数（自定义节奏）
##     `.tres` 里写字符串：`cooldown_cs = &"fast"` -> 用 FAST 这个常量（推荐）
##   数字字符串（`"750"`）也认 —— 从 JSON / 表格导入时用得上。
##
## ⚠ **0 = 不受冷却限制**（第 34 轮确立，见 `PlantData.cooldown_cs`）。
##   因此 `none` 不是"冷却很长/很短"，而是"这张卡不进入冷却"。
##
## ⚠ 单位是**厘秒**（1 物理步 = 1 厘秒，见 4.8），与工程里所有时间字段一致。
##
## 实现约定：不使用 class_name，一律通过
##   const Cooldowns = preload("res://core/cooldowns.gd")
## 引用。

## 不受冷却限制（0 厘秒）。奇兵植物按设计原则用它。
const NONE := 0
## 快（5 秒）。豌豆射手 / 双发射手 / 寒冰射手 / 向日葵 / 卷心菜投手 / 星星果 / 三线射手。
const FAST := 500
## 中（10 秒）。本作目前没有植物用它，留给"中等重量的植物"。
const MEDIUM := 1000
## 慢（20 秒）。坚果墙 / 南瓜头 / 土豆地雷 / 冰冻生菜。
const SLOW := 2000
## 很慢（40 秒）。本作目前没有植物用它，留给"毁灭菇"这类大招。
const VERY_SLOW := 4000

## 全部记号（顺序 = 下拉框顺序，也是"由快到慢"的顺序）
const ALL: Array[StringName] = [&"none", &"fast", &"medium", &"slow", &"very_slow"]

## 记号 -> 厘秒。**这是本文件唯一一张真值表**，改节奏只改这里。
const TOKENS := {
	&"none": NONE,
	&"fast": FAST,
	&"medium": MEDIUM,
	&"slow": SLOW,
	&"very_slow": VERY_SLOW,
}

## 缺省记号（= 不受冷却限制）。`PlantData.cooldown_cs` 的缺省值就是它对应的数字。
const DEFAULT_TOKEN := &"none"

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串；顺序 = `ALL`）
const HINT := "none,fast,medium,slow,very_slow"

## 玩家可见的名字走国际化键（11.1）。
## ⚠ 目前**没有界面**显示这些名字（卡牌上的冷却读数是"还剩几秒"，不是档位名）。
##   这张表是为将来的图鉴 / 检查器提示准备的，因此它现在没有对应的翻译键，
##   `--verify` 只查"代码里 tr() 用到的键"，不会因为这里而报错。
const NAME_KEYS := {
	&"none": "ui.cooldown.none",
	&"fast": "ui.cooldown.fast",
	&"medium": "ui.cooldown.medium",
	&"slow": "ui.cooldown.slow",
	&"very_slow": "ui.cooldown.very_slow",
}


## 把"数据里写的值"归一成**厘秒**（这是唯一给玩法用的函数）。
##
##   数字 / 数字字符串 -> 它自己（负数按 0 处理，见 `is_valid()`）
##   已知记号          -> 常量表里的值
##   认不出的字符串    -> 0（`none`），并且 `--verify` 会把它报成问题
##
## ⚠ 认不出时回落到 `none`（= 不受冷却限制）而不是某个中间值：
##   这样"写错了"最坏是"这张卡没有冷却"（明显、好查），
##   而不是"莫名其妙地等 5 秒"（隐蔽）。而且 `--verify` 会当场把它抓出来。
static func resolve(value) -> int:
	if value is int or value is float:
		return maxi(0, int(round(float(value))))
	if value is StringName or value is String:
		var text := String(value).strip_edges()
		if text.is_valid_int():
			return maxi(0, text.to_int())
		var token := StringName(text.to_lower())
		return int(TOKENS.get(token, NONE))
	return NONE


## 这个值是不是一个合法的冷却时间（`--verify` 会查）。
##
## 合法 = 非负的数字 / 数字字符串 / `ALL` 里的记号。
static func is_valid(value) -> bool:
	if value is int or value is float:
		return float(value) >= 0.0
	if value is StringName or value is String:
		var text := String(value).strip_edges()
		if text.is_valid_int():
			return text.to_int() >= 0
		return TOKENS.has(StringName(text.to_lower()))
	return false


## 这个值是不是"用了一个记号"（而不是直接写了数字）。
## 供调试读数与 `--verify` 的提示措辞使用。
static func is_token(value) -> bool:
	if value is StringName or value is String:
		var text := String(value).strip_edges()
		return not text.is_valid_int() and TOKENS.has(StringName(text.to_lower()))
	return false


## 英文记号 / 数字的**统一描述**（调试读数用；不要用于玩家界面）。
##
##   记号  -> `fast(500cs)`
##   数字  -> `750cs`
##   非法  -> `invalid(x)`
static func describe(value) -> String:
	if not is_valid(value):
		return "invalid(%s)" % str(value)
	if is_token(value):
		var token := StringName(String(value).strip_edges().to_lower())
		return "%s(%dcs)" % [String(token), int(TOKENS[token])]
	return "%dcs" % resolve(value)


## 玩家可见的名字走国际化键（目前没有调用方，见 `NAME_KEYS` 的说明）
static func name_key(value) -> String:
	if not is_token(value):
		return ""
	return NAME_KEYS.get(StringName(String(value).strip_edges().to_lower()), "")


## 全部记号各自对应多少厘秒（供文档 / 自测 / 将来的界面列出"档位表"）
static func table() -> Dictionary:
	return TOKENS.duplicate()
