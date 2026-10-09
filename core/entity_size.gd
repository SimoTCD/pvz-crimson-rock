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
## ── 存储形式 ────────────────────────────────────────────────
##   存成**整数**（与工程其它枚举一致：数据类用 `@export_enum` 出下拉框，
##   代码里用本文件的枚举常量）。`.tres` 里看到的是序号。
##
## ⚠ 缺省碰撞箱的**数值是占位值**（等 14.2 第 7 项）；MEDIUM 沿用第 12 轮
##   僵尸占位图形的尺寸（18x34），保证观感不跳变。
##
## 实现约定：不使用 class_name，一律通过
##   const EntitySize = preload("res://core/entity_size.gd")
## 引用。

enum { TINY, SMALL, MEDIUM, LARGE, HUGE }

## 等级顺序（从小到大）。遍历 / 校验 / 将来的表格都用它。
const ORDER: Array[int] = [TINY, SMALL, MEDIUM, LARGE, HUGE]

## 英文记号（打印、日志、文件名用；**不要**拿去显示给玩家）
const TOKENS: Array[String] = ["tiny", "small", "medium", "large", "huge"]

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


static func is_valid(size: int) -> bool:
	return ORDER.has(size)


## 该等级的缺省碰撞箱尺寸。非法值一律退回 MEDIUM。
static func default_body_size(size: int) -> Vector2:
	return DEFAULT_BODY_SIZE.get(size, DEFAULT_BODY_SIZE[MEDIUM])


static func name_key(size: int) -> String:
	return NAME_KEYS.get(size, NAME_KEYS[MEDIUM])


## "是否不超过 threshold"——给 chomper 那种"中型或更小"的判定用。
static func is_at_most(size: int, threshold: int) -> bool:
	return size <= threshold


## 调试显示用（英文记号 + 序号），不要用于玩家界面。
static func describe(size: int) -> String:
	if not is_valid(size):
		return "invalid(%d)" % size
	return "%s(%d)" % [TOKENS[size], size]
