extends RefCounted

## **难度的唯一清单**（第 29 轮新增，路线图 E6 / 设计文档 14.3 第 21 项）。
##
## ── 业主的规格（原文）────────────────────────────────────────
##   *"游戏设有简单（0, "easy"）、普通（1, "normal"）和困难（2, "hard"）三个难度
##   （枚举常量），原则上在各 .tres 文件中能用字符串就不要用数字，因为字符串更直观。
##   默认状态下，三个难度的难度系数分别是：0.333333、0.5、0.666667。
##   如果使用了不合法（没有预先定义）的难度，那么难度系数缺省值为 0.5。"*
##
## ── 因此本文件是两件事的唯一定义处 ──────────────────────────
##   1. 有哪些难度、它们叫什么（`ALL` / `normalize()` / `is_valid()`）；
##   2. **每个难度的难度系数缺省值**（`DEFAULT_FACTORS`）。
##
##   关卡可以在自己的 `.tres` 里覆写任意一档（`LevelData.difficulty_factors`），
##   没写的档沿用这里的缺省值 —— 与工程其它字段表同一套「缺省值 + 只写覆写」的机制。
##
## ── 存储形式（第 29 轮）──────────────────────────────────────
##   `.tres` 里写**字符串** `&"easy"` / `&"normal"` / `&"hard"`（业主："能用字符串就
##   尽可能不要使用数字"）。旧的序号 `0` / `1` / `2` 仍然认（`LEGACY_INTS`），
##   与 `PlantLayers` / `ArmorData` 等文件的做法一致。
##
## ── "难度系数"到底是什么 ────────────────────────────────────
##   它同时被两处读取（这就是它必须集中在一处的原因）：
##     1. **波次推进的提前量阈值** = 难度系数 × 下一波系数（8.2 条件 1）；
##     2. **每一波生成点数预算的系数**（业主第 29 轮给的出怪规则第 5 条）。
##
## 实现约定：不使用 class_name，一律通过
##   const Difficulty = preload("res://core/difficulty.gd")
## 引用。

## 简单：僵尸更少、推进更快
const EASY := &"easy"
## 普通：**缺省难度**
const NORMAL := &"normal"
## 困难
const HARD := &"hard"

## 全部难度（顺序 = 下拉框顺序 = 由易到难）
const ALL: Array[StringName] = [EASY, NORMAL, HARD]

## ── **难度对应的颜色**（第 57 轮新增）──────────────────────────
##
## 业主：*"已经解锁的冒险模式的最新一关的关卡名或当前周目数以当前的存档的难度
## 所对应的颜色（由常量定义和控制，简单、普通、困难分别是绿、黄、红）显示，
## 其余文本以默认的颜色显示。"*
##
## ⚠ **颜色只有这一处说了算**（本工程"一件事只有一个地方改"的规矩）：
##   界面上不要自己写 `Color(0.4, 0.8, 0.3)`，一律调 `Difficulty.color()`。
const COLOR_EASY := Color(0.42, 0.78, 0.32)
const COLOR_NORMAL := Color(0.98, 0.82, 0.25)
const COLOR_HARD := Color(0.85, 0.30, 0.24)

## 难度 -> 颜色（缺省 = 普通难度的黄）
const COLORS := {
	EASY: COLOR_EASY,
	NORMAL: COLOR_NORMAL,
	HARD: COLOR_HARD,
}

## **这个难度对应的颜色**（不认识 / 缺省时 = 普通难度的黄）。
static func color(value) -> Color:
	return COLORS.get(normalize(value), COLOR_NORMAL)

## **难度系数的缺省值**（业主第 29 轮给定）。
##
## ⚠ 这三个数是**缺省值**，不是"最终平衡值"：关卡可以在 `.tres` 里覆写。
const DEFAULT_EASY := 0.333333
const DEFAULT_NORMAL := 0.5
const DEFAULT_HARD := 0.666667

## 难度 -> 缺省难度系数
const DEFAULT_FACTORS := {
	EASY: DEFAULT_EASY,
	NORMAL: DEFAULT_NORMAL,
	HARD: DEFAULT_HARD,
}

## **不合法（没有预先定义）的难度使用这个系数**（业主："难度系数缺省值为 0.5"）。
## 它恰好等于普通难度的缺省值，但**语义不同**：这个值是"数据坏了"的兜底，
## 而 `DEFAULT_NORMAL` 是"普通难度应该是多少"。
const INVALID_FACTOR := 0.5

## **旧写法**：`.tres` 里存序号（0 简单 / 1 普通 / 2 困难）。
## 只为不破坏可能已经写好的数据而保留；新数据请一律写字符串。
const LEGACY_INTS := {
	0: EASY,
	1: NORMAL,
	2: HARD,
}

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串；顺序 = `ALL`）
const HINT := "easy,normal,hard"


## 把"数据里写的值"归一成清单里的记号。
##
## ⚠ 认不出来时返回 **`NORMAL`**（= 走 `INVALID_FACTOR` 那条路）。
##   为什么不是返回空：调用方几乎总是"想拿一个难度系数"，
##   返回一个能直接用的难度比返回空更安全（空会让系数查找再走一层判空）。
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if ALL.has(token) else NORMAL
	if value is int or value is float:
		return LEGACY_INTS.get(int(value), NORMAL)
	return NORMAL


## 这个值是不是一个合法的难度（`--verify` 会查；数据写错时**不要**静默当成普通难度）
static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return LEGACY_INTS.has(int(value))
	return false


## 英文记号（**只给调试读数用；不要用于玩家界面**，玩家界面请用 `display_name()`）
static func describe(value) -> String:
	if not is_valid(value):
		return "invalid(%s)" % str(value)
	return String(normalize(value))


## **给玩家看的难度名**（走国际化键 `ui.difficulty.*`）。
##
## ⚠ 第 40 轮修的一个真问题：设置面板的"难度"下拉、主菜单的冒险按钮副标题、
##   档案面板的进度副标题原来都用 `describe()` —— 它返回 `easy` / `normal` / `hard`
##   这种**英文记号**，于是中文界面上会看到"第 1 关 · normal"（业主第 40 轮报的
##   "难度的文本没有做多语言适配"就是这个）。`describe()` 的注释本来就写着不要用于玩家界面，
##   只是当初少了一个"给玩家看"的入口。
##
## ⚠ 静态函数里**不能**调 `tr()`（那是 `Object` 的实例方法），因此走
##   `TranslationServer.translate()` —— 与 `tr()` 读的是同一张表。
static func display_name(value) -> String:
	return TranslationServer.translate(name_key(value))


## **难度系数**（这是本文件最常用的函数）。
##
## `value` 是"关卡/设置里写的难度"（字符串推荐、旧序号兼容、也可以是空）。
## `overrides` 是**关卡的覆写表**（`LevelData.difficulty_factors`，键是难度记号）。
##
## 查找顺序（有意如此）：
##   1. 难度不合法 -> `INVALID_FACTOR`（0.5）—— 业主明确规定的兜底；
##   2. 关卡的覆写表里有这一档 -> 用它；
##   3. 否则用 `DEFAULT_FACTORS` 里这一档的缺省值。
static func factor(value, overrides: Dictionary = {}) -> float:
	if not is_valid(value):
		return INVALID_FACTOR
	var token := normalize(value)
	if overrides.has(token):
		return float(overrides[token])
	return float(DEFAULT_FACTORS.get(token, INVALID_FACTOR))


## 难度名走国际化键（11.1：代码里不得出现自然语言字面串）
static func name_key(value) -> String:
	return "ui.difficulty.%s" % String(normalize(value))


## 这个难度在**三档里的下标**（`easy` -> 0、`normal` -> 1、`hard` -> 2）。
##
## 用于"数组形式的按难度取值"（见 `array_value()`）与调试读数。
static func index_of(value) -> int:
	return ALL.find(normalize(value))


## **按难度取一个"可以是标量、也可以是三档数组"的数值**（第 29 轮新增）。
##
## ── 写法（业主第 29 轮的要求："关卡的 spawn_budget 和 unlock_zombies
##    都需要能够根据难度来变化"，并提议用数组）─────────────────
##
##   `2`            -> 三档都是 2（**标量 = 对所有难度通用**）
##   `[1, 2, 2]`    -> 简单 1 / 普通 2 / 困难 2（顺序**固定**按 `ALL`：easy, normal, hard）
##   `[1, 2]`       -> 数据不完整：按"缺的档沿用最后一档"处理（这里 -> 简单 1 / 普通 2 / 困难 2）
##   `[]`           -> 一个都没有：返回 `fallback`
##
## ⚠ 顺序是**由易到难**（与 `ALL` 一致），不是"普通优先"。写数据时请显式写满三个，
##   免得将来加难度档时对不上。
##
## `fallback` 只在"传进来的东西既不是数也不是数组"时用（数据坏了）。
static func array_value(value, difficulty, fallback: float = 0.0) -> float:
	if value is Array or value is PackedInt32Array or value is PackedFloat32Array:
		var list: Array = value
		if list.is_empty():
			return fallback
		var index := index_of(difficulty)
		if index < 0:
			index = ALL.find(NORMAL)
		# 数组比三档短时，"缺的档沿用最后一档"（比"报 0"更符合直觉，且 --verify 会提醒写满）
		index = mini(index, list.size() - 1)
		var item = list[index]
		if item is int or item is float:
			return float(item)
		return fallback
	if value is int or value is float:
		return float(value)
	return fallback


## 同上，但返回整数（预算、叶绿素个数这类）
static func array_int(value, difficulty, fallback: int = 0) -> int:
	return int(round(array_value(value, difficulty, float(fallback))))


## **这个难度在不在名单里**（第 29 轮新增）。
##
## 用于"按难度解锁僵尸"：每个解锁/锁定条目可以带一份 `difficulties` 名单，
## 只有名单里的难度才生效。
##
##   `difficulties` 没写 / 是 null / 不是数组 -> **所有难度都生效**（缺省 = 全难度）
##   `["normal", "hard"]`                     -> 只有普通与困难生效
##   `[]`                                     -> **哪个难度都不生效**（这一条等于没写，
##                                               `--verify` 会把它报成可疑数据）
static func includes(list, difficulty) -> bool:
	if list == null:
		return true
	if not (list is Array or list is PackedStringArray):
		return true
	var entries: Array = list
	if entries.is_empty():
		return false
	var wanted := normalize(difficulty)
	for entry in entries:
		if normalize(entry) == wanted:
			return true
	return false
