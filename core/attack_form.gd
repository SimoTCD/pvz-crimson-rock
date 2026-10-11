extends RefCounted

## 攻击形态（"**伤害被造成的方式**"）的**唯一清单**。
##
## 为什么单独成一个文件：设计文档 12.4 要求"首批只实现平射，但数据结构必须能容纳
## 另外 3 种，避免以后重构"；13 节又要求"清单不得写死在散落的脚本里"。
## 此前这 5 个取值只写在 `core/data/plant_data.gd` 的 `@export_enum` 里，
## 第 16 轮要做攻击分派时，玩法脚本也需要引用它们（分出"平射要不要发射"），
## 因此提升为与 `core/damage_types.gd` / `core/entity_size.gd` 同级的独立清单。
##
## ── ⚠ 第 28 轮：取值从"序号"改成**字符串记号**（业主的要求）────
##   业主原话：*"我希望植物的 tres 实例当中，能使用字符串（更直观）就尽可能不要使用
##   数字（在不看定义的情况下，天知道你是怎么编码的）。"*
##
##   因此 `.tres` 里现在写的是 **`&"straight"`**（与 `damage_type = &"explosion"`
##   同一种写法），而不是 `1`。**顺序从此不再有任何含义**，
##   将来加新形态只要追加一个常量，不会因为"插在中间"而让旧数据指向别的东西。
##   旧的序号写法**仍然认**（见 `LEGACY_INTS`），只是不推荐。
##
## 与**伤害类型**（`core/damage_types.gd`）是两个概念，见设计文档 3.2。
## 例：豌豆射手打出的是"由平射方式造成的、钝击类型的伤害"。
##
## 实现约定：不使用 class_name，一律通过
##   const AttackForm = preload("res://core/attack_form.gd")
## 引用。

## 不做攻击（纯功能型植物：向日葵、坚果墙、莲叶……）
const NONE := &"none"
## 平射（豌豆射手、双发射手、寒冰射手、星星果、三线射手……）
const STRAIGHT := &"straight"
## 投掷（卷心菜投手，将来的苹果迫击炮……）
const LOB := &"lob"
## 范围穿透（将来的大喷菇、地刺……）
const AREA := &"area"
## 近战（将来的食人花……）
const MELEE := &"melee"

## 全部取值（校验 / 遍历 / 下拉框提示都用它）
const ALL: Array[StringName] = [NONE, STRAIGHT, LOB, AREA, MELEE]

## **旧写法**（第 16~27 轮）：`.tres` 里存的是序号。只为不破坏既有数据而保留 ——
## `.tres` 遇到这个写法会被 `normalize()` 翻译成上面的记号，**新数据请一律写字符串**。
const LEGACY_INTS := {
	0: NONE,
	1: STRAIGHT,
	2: LOB,
	3: AREA,
	4: MELEE,
}

## 玩家可见的名字走国际化键（11.1）
const NAME_KEYS := {
	NONE: "ui.attack_form.none",
	STRAIGHT: "ui.attack_form.straight",
	LOB: "ui.attack_form.lob",
	AREA: "ui.attack_form.area",
	MELEE: "ui.attack_form.melee",
}

## 下拉框/文档用的**逗号分隔记号串**（`@export_custom` 的提示文本要一个字符串）
const HINT := "none,straight,lob,area,melee"

## 已**真正实现**的形态。
##
## 用途：`PlantData` 的校验需要区分"这一株是故意不做攻击"和"这一株配了一个
## 还没实现的形态"。
##   第 16 轮：只有平射（`NONE` + `STRAIGHT`）。
##   第 22 轮：加入**投掷**（`LOB`）—— 卷心菜投手落地，弹道在
##   `core/projectile_ballistics.gd` + `Projectile` 的抛物线分支里实现。
## 仍然**未实现**：`AREA`（范围穿透）/ `MELEE`（近战），在路线图 D8 之后。
const IMPLEMENTED: Array[StringName] = [NONE, STRAIGHT, LOB]


## 把"数据里写的值"归一成清单里的记号。
##
## 接受：`StringName` / `String`（推荐）、**旧的序号 int**（兼容）。
## 认不出来的一律归成 `NONE`（与"没写"等价），由 `--verify` 负责报出来 ——
## 这样坏数据不会让游戏崩，也不会静默地变成另一种攻击形态。
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ALL.has(token):
			return token
		return NONE
	if value is int or value is float:
		return LEGACY_INTS.get(int(value), NONE)
	return NONE


static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return LEGACY_INTS.has(int(value))
	return false


static func is_implemented(value) -> bool:
	return IMPLEMENTED.has(normalize(value))


static func name_key(value) -> String:
	return NAME_KEYS.get(normalize(value), NAME_KEYS[NONE])


## 调试显示用（英文记号），不要用于玩家界面
static func describe(value) -> String:
	if not is_valid(value):
		return "invalid(%s)" % str(value)
	return String(normalize(value))
