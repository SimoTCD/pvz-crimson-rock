extends RefCounted

## **取整模式的唯一清单**（第 34 轮新增）。
##
## ── 它服务谁 ────────────────────────────────────────────────
##   业主第 34 轮给关卡加了三个"每关使用次数修正"变量，其中第三个是
##   *"倍率运算的取整模式（默认为四舍五入取整。枚举：四舍五入取整，向下取整，向上取整）"*。
##
##   倍率算出来的必然是小数（例如"基础 1 次 × 1.5 = 1.5 次"），
##   而"能种几次"必须是整数，因此需要它。**先做倍率、再做加法**：
##
##     最终次数 = 取整(基础次数 × 倍率) + 额外次数
##
##   业主给的例子：*"如果一个关卡令植物的可使用次数 +1 和 ×2，
##   那么樱桃炸弹在这一关可以使用 3 次"*（基础 1 -> 1×2 = 2 -> 2+1 = 3）。
##
## ── 存储形式 ────────────────────────────────────────────────
##   `.tres` 里写字符串 `&"round"` / `&"floor"` / `&"ceil"`（与工程的其它枚举同一套写法）。
##   整数仍然认（`LEGACY_INTS`），但新数据一律写字符串。
##
## 实现约定：不使用 class_name，一律通过
##   const Rounding = preload("res://core/rounding.gd")
## 引用。

## 四舍五入取整（**缺省**；业主："默认为四舍五入取整"）
const ROUND := &"round"
## 向下取整
const FLOOR := &"floor"
## 向上取整
const CEIL := &"ceil"

## 全部取值（顺序 = 下拉框顺序）
const ALL: Array[StringName] = [ROUND, FLOOR, CEIL]

## 旧写法：`.tres` 里存序号（0 四舍五入 / 1 向下 / 2 向上）
const LEGACY_INTS := {
	0: ROUND,
	1: FLOOR,
	2: CEIL,
}

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串；顺序 = `ALL`）
const HINT := "round,floor,ceil"

## 英文记号（打印 / 调试用）
const TOKENS := {
	ROUND: "round",
	FLOOR: "floor",
	CEIL: "ceil",
}

## 玩家可见的名字走国际化键（11.1）
const NAME_KEYS := {
	ROUND: "ui.rounding.round",
	FLOOR: "ui.rounding.floor",
	CEIL: "ui.rounding.ceil",
}


## 把"数据里写的值"归一成清单里的记号（字符串推荐 / 旧序号兼容 / 认不出 -> ROUND）
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if ALL.has(token) else ROUND
	if value is int or value is float:
		return LEGACY_INTS.get(int(value), ROUND)
	return ROUND


## 这个值是不是一个合法的取整模式（`--verify` 会查）
static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return LEGACY_INTS.has(int(value))
	return false


## 英文记号（调试读数用；不要用于玩家界面）
static func describe(value) -> String:
	if not is_valid(value):
		return "invalid(%s)" % str(value)
	return String(normalize(value))


## 玩家可见的名字走国际化键
static func name_key(value) -> String:
	return NAME_KEYS.get(normalize(value), "")


## **按模式把一个小数取整**（这是本文件唯一真正干活的地方）。
##
## ⚠ 用 `floor` / `ceil` 而不是 `int()`：GDSCRIPT 的 `int()` 是**向零截断**
##   （-1.5 -> -1），而"向下取整"应当给 -2。次数修正允许负数
##   （业主："允许接受负数，负数意味着使用次数减少而不是增加"），因此
##   负数下的差别是真的会发生，不能图省事用 `int()`。
static func apply(value: float, mode) -> int:
	match normalize(mode):
		FLOOR:
			return int(floor(value))
		CEIL:
			return int(ceil(value))
		_:
			return int(round(value))
