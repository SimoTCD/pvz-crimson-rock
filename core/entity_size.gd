extends RefCounted

## 实体**体型**（第 14 轮新增，Project Owner 确认）。
##
## ── 体型是什么、不是什么 ────────────────────────────────────
##   体型**本身不附带任何特殊规则**。它只提供两件事：
##     1. **碰撞箱（判定箱）的缺省尺寸**——实体可以自己覆写这个尺寸；
##     2. 一个可供别的机制读取的"大小"等级。例（Project Owner 给的例子）：
##        chomper 对僵尸发起近战攻击时，若目标是**中型或更小**，就直接吞噬（秒杀）
##        而不是造成伤害，随后 chomper 进入消化状态，**消化耗时取决于目标的体型**。
##
## ── 枚举与扩展 ──────────────────────────────────────────────
##   等级：微型 Tiny < 小型 Small < 中型 Medium < 大型 Large < 巨型 Huge。
##   **先列 5 种，不写死上限**：将来要加等级，就在枚举末尾追加，
##   并同步补上 `TOKENS` / `NAME_KEYS` / `DEFAULT_BODY_SIZE` 三张表。
##   判定"某等级或更小"一律用 `is_at_most()`，不要写魔法数字比较。
##
## ── 存储形式（第 28 轮改成字符串）────────────────────────────
##   存成**字符串记号**（`&"medium"`），与 `damage_type` / `condition` 同一种写法。
##   业主第 28 轮：*"能使用字符串（更直观）就尽可能不要使用数字（在不看定义的情况下，
##   天知道你是怎么编码的）。"* 因此顺序不再有含义，加新等级只要追加一个常量。
##   ⚠ 旧的**序号写法**仍然认（见 `LEGACY_INTS`），只是不推荐。
##
## ⚠ 缺省碰撞箱的**数值是占位值**（等 14.2 第 7 项）；MEDIUM 沿用第 12 轮
##   僵尸占位图形的尺寸（18x34），保证观感不跳变。
##
## 实现约定：不使用 class_name，一律通过
##   const EntitySize = preload("res://core/entity_size.gd")
## 引用。

const TINY := &"tiny"
const SMALL := &"small"
const MEDIUM := &"medium"
const LARGE := &"large"
const HUGE := &"huge"

## 等级顺序（从小到大）。遍历 / 校验 / 将来的表格都用它。
const ORDER: Array[StringName] = [TINY, SMALL, MEDIUM, LARGE, HUGE]

## **旧写法**（第 14~27 轮）：`.tres` 里存序号。只为不破坏既有数据而保留。
const LEGACY_INTS := {
	0: TINY,
	1: SMALL,
	2: MEDIUM,
	3: LARGE,
	4: HUGE,
}

## 英文记号（打印、日志、文件名用；**不要**拿去显示给玩家）
const TOKENS: Array[String] = ["tiny", "small", "medium", "large", "huge"]

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串）
const HINT := "tiny,small,medium,large,huge"

## 体型的显示名走国际化键（11.1）
const NAME_KEYS := {
	TINY: "ui.size.tiny",
	SMALL: "ui.size.small",
	MEDIUM: "ui.size.medium",
	LARGE: "ui.size.large",
	HUGE: "ui.size.huge",
}

## 各体型的**缺省**碰撞箱 / 占位图形尺寸（虚拟像素）。
## 取偶数，保证左右对称地落在整数像素上（1.8 的像素完美要求）。
const DEFAULT_BODY_SIZE := {
	TINY: Vector2(10, 18),
	SMALL: Vector2(14, 26),
	MEDIUM: Vector2(18, 34),
	LARGE: Vector2(24, 44),
	HUGE: Vector2(32, 56),
}


## 把"数据里写的值"归一成清单里的记号（字符串推荐 / 旧序号兼容 / 认不出 -> MEDIUM）
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ORDER.has(token):
			return token
		return MEDIUM
	if value is int or value is float:
		return LEGACY_INTS.get(int(value), MEDIUM)
	return MEDIUM


static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ORDER.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return LEGACY_INTS.has(int(value))
	return false


## 该等级的缺省碰撞箱尺寸。非法值一律退回 MEDIUM。
static func default_body_size(value) -> Vector2:
	return DEFAULT_BODY_SIZE.get(normalize(value), DEFAULT_BODY_SIZE[MEDIUM])


static func name_key(value) -> String:
	return NAME_KEYS.get(normalize(value), NAME_KEYS[MEDIUM])


## "是否不超过 threshold"——给 chomper 那种"中型或更小"的判定用。
## 判据是**清单里的先后顺序**（不再是比较序号），因此加新等级只要插进 `ORDER` 即可。
static func is_at_most(value, threshold) -> bool:
	var a := ORDER.find(normalize(value))
	var b := ORDER.find(normalize(threshold))
	return a >= 0 and b >= 0 and a <= b


## 调试显示用（英文记号），不要用于玩家界面。
static func describe(value) -> String:
	if not is_valid(value):
		return "invalid(%s)" % str(value)
	return String(normalize(value))
