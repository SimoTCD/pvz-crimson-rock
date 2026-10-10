extends Resource

## **所有有生命值的实体的共同字段表**（植物 / 僵尸 / 防具都继承它）。
##
## ── 为什么要有这一层（第 13 轮新增）──────────────────────────
##   设计文档 3.1：植物、僵尸、每件防具都有独立生命值；3.3：三者都可以有
##   抗性 / 易伤 / 免疫。这些字段在三种实体上**含义与缺省值完全相同**，
##   因此放在基类里，不必在三个数据类里各写一遍。
##
##   注意：**数值型的缺省值不放在这里**，因为三种实体的典型值不同
##   （植物生命 300、僵尸本体 200、防具 300），所以 `health` 之类留在各自的子类里。
##
## ── 缺省值机制（第 13 轮）────────────────────────────────────
##   本类的 `@export` 缺省值就是"字段表的缺省值"：
##   `.tres` 里**只写需要覆写的字段**，没写的字段自动等于这里（子类）的缺省值。
##   例：绝大部分植物生命值都是 300，于是 `data/plants/wallnut.tres` 里写了
##   `health = 4000`，而 `peashooter.tres` 里根本不写 `health`。
##
## 实现约定：不使用 class_name，一律通过
##   const EntityData = preload("res://core/data/entity_data.gd")
## 引用；子类用 `extends "res://core/data/entity_data.gd"`。

## `is_immune()` 要用同一个归一化，见那里的说明
const DamageTypes = preload("res://core/damage_types.gd")

# ---------------------------------------------------------------------------
# 身份
# ---------------------------------------------------------------------------

## 资源 ID（2.1：snake_case、仅小写字母、数字不得置于首位）
@export var id: StringName = &""
## 中文名走国际化键（11.1：代码里不得出现自然语言字面串）
@export var name_key: String = ""
## 设计备注：在检查器里直接显示，用于标注"哪些数值还没确认"
@export_multiline var design_note: String = ""


# ---------------------------------------------------------------------------
# 防御属性（3.3）
# ---------------------------------------------------------------------------

## **伤害抗性**：伤害类型（见 core/damage_types.gd）-> 抗性值，降低受到的该类伤害。
## 与"易伤"是**两个独立属性**（第 13 轮明确），两者可以同时存在、互相抵消。
@export var resistances: Dictionary = {}

## **易伤**：伤害类型 -> 易伤值，增加受到的该类伤害。
## 过去"负数的抗性等价于正数的易伤"的写法**已作废**（第 13 轮）。
@export var vulnerabilities: Dictionary = {}

## **免疫**：完全防止受到这些类型的伤害（3.3：该类型的伤害直接变成 0）
@export var immunities: Array[StringName] = []


# ---------------------------------------------------------------------------
# 查询（伤害结算用，见 core/damage.gd）
# ---------------------------------------------------------------------------

func resistance_for(damage_type: StringName) -> int:
	return int(resistances.get(damage_type, 0))


func vulnerability_for(damage_type: StringName) -> int:
	return int(vulnerabilities.get(damage_type, 0))


func is_immune(damage_type: StringName) -> bool:
	# ⚠ 与 `core/damage.gd` 用**同一个归一化**（第 20 轮）：
	#   否则"数据里写 typeless、调用方传空 StringName"这种不一致会让
	#   免疫**看起来没生效**（`immunities.has()` 是精确匹配）。
	#   归一化对已登记的类型是恒等操作，因此不会改变既有行为。
	return immunities.has(DamageTypes.normalize(damage_type))
