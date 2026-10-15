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

## ── **玩家看到的简介**（第 42 轮新增）────────────────────────
##
## 业主第 42 轮的规格：*"为此你需要为植物和僵尸都加入一个新的变量：简介，
## 字符串型，缺省值为「暂无简介」"*。
##
## 它出现在两个地方（都由界面层取译文）：
##   * **开场展示僵尸**时，鼠标悬停 / 单击某一只弹出的小框里的正文；
##   * **选卡界面**里选中/悬停某一张植物卡时的正文。
##
## ⚠ 与 `name_key` 同一套做法：**玩家可见的文字一律走国际化键**（11.1），
##   因此"一句简介"在这里拆成两个字段：
##     · `description_key` —— 指向 `translations/strings.csv` 的一条译文（**推荐**，
##       写新内容时用它，中英双语由 CSV 保证）；
##     · `description`     —— 直接写一句字面文本（**缺省值**就是业主指定的
##       「暂无简介」）。它是给"还没写译文的占位内容"用的：
##       写作时既可以把中文直接写在 `.tres` 里，也可以留空让下面那个读取入口兜底。
##
##   读取的唯一入口是 `resolved_description()`：**有键就走译文，否则用字面文本**，
##   两者都空才回落到 `DEFAULT_DESCRIPTION`。
@export var description: String = ""

## 简介的国际化键（推荐；空 = 用上面的字面文本）
@export var description_key: String = ""

## 业主指定的缺省简介（`resolved_description()` 的最后兜底）。
##
## ⚠ 它是一个**字面中文**，就写在数据层里 —— 因为它是业主明确规定的缺省文案，
##   而不是界面上的一句话（界面那边读到的是本函数的结果，不再二次 `tr()`）。
##   这样"没写简介"的植物在任何语言下都显示同一句占位文案，
##   不会出现"中文界面显示中文、英文界面显示键名"这种半截状态。
const DEFAULT_DESCRIPTION := "暂无简介"


## **这一份数据最终要显示给玩家的简介**（**唯一**读取入口）。
##
## 优先级：`description_key` 的译文 -> `description` 字面文本 -> `DEFAULT_DESCRIPTION`。
## `tr()` 认不出的键会**原样返回键名**（引擎行为），因此这里额外判一次
## "译文是不是等于键名"，等于就说明这条键没写进 CSV，此时退回字面文本/缺省文案。
func resolved_description() -> String:
	if description_key != "":
		var translated := tr(description_key)
		if translated != description_key and translated != "":
			return translated
	if description != "":
		return description
	return DEFAULT_DESCRIPTION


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
