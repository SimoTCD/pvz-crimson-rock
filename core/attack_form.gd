extends RefCounted

## 攻击形态（"**伤害被造成的方式**"）的**唯一清单**。
##
## 为什么单独成一个文件：设计文档 12.4 要求"首批只实现平射，但数据结构必须能容纳
## 另外 3 种，避免以后重构"；13 节又要求"清单不得写死在散落的脚本里"。
## 此前这 5 个取值只写在 `core/data/plant_data.gd` 的 `@export_enum` 里，
## 第 16 轮要做攻击分派时，玩法脚本也需要引用它们（分出"平射要不要发射"），
## 因此提升为与 `core/damage_types.gd` / `core/entity_size.gd` 同级的独立清单。
##
## ⚠ **顺序不能改**：`.tres` 里存的是序号（0 ~ 4）。
##   要加新形态一律**追加到末尾**，并同步补 `TOKENS` / `NAME_KEYS` 两张表。
##
## 与**伤害类型**（`core/damage_types.gd`）是两个概念，见设计文档 3.2。
## 例：豌豆射手打出的是"由平射方式造成的、钝击类型的伤害"。
##
## 实现约定：不使用 class_name，一律通过
##   const AttackForm = preload("res://core/attack_form.gd")
## 引用。

enum { NONE, STRAIGHT, LOB, AREA, MELEE }

## 全部取值（校验 / 遍历 / 将来的表格都用它）
const ALL: Array[int] = [NONE, STRAIGHT, LOB, AREA, MELEE]

## 英文记号（打印、日志、`.tres` 下拉框用；**不要**拿去显示给玩家）
const TOKENS: Array[String] = ["none", "straight", "lob", "area", "melee"]

## 玩家可见的名字走国际化键（11.1）
const NAME_KEYS := {
	NONE: "ui.attack_form.none",
	STRAIGHT: "ui.attack_form.straight",
	LOB: "ui.attack_form.lob",
	AREA: "ui.attack_form.area",
	MELEE: "ui.attack_form.melee",
}

## 已**真正实现**的形态。
##
## 用途：`PlantData` 的校验需要区分"这一株是故意不做攻击"和"这一株配了一个
## 还没实现的形态"。
##   第 16 轮：只有平射（`NONE` + `STRAIGHT`）。
##   第 22 轮：加入**投掷**（`LOB`）—— 卷心菜投手落地，弹道在
##   `core/projectile_ballistics.gd` + `Projectile` 的抛物线分支里实现。
## 仍然**未实现**：`AREA`（范围穿透）/ `MELEE`（近战），在路线图 D8 之后。
const IMPLEMENTED: Array[int] = [NONE, STRAIGHT, LOB]


static func is_valid(form: int) -> bool:
	return ALL.has(form)


static func is_implemented(form: int) -> bool:
	return IMPLEMENTED.has(form)


static func name_key(form: int) -> String:
	return NAME_KEYS.get(form, NAME_KEYS[NONE])


## 调试显示用（英文记号），不要用于玩家界面
static func describe(form: int) -> String:
	if not is_valid(form):
		return "invalid(%d)" % form
	return TOKENS[form]
