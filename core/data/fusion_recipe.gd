extends Resource

## 融合配方（玩法数据，2.3：自定义 Resource + .tres）。
##
## 设计依据：设计文档 5.1 ~ 5.3。
##   把植物 B 种到已有植物 A 的格子上时检查 `(A, B)` 是否命中配方；
##   **配方无序，两个方向等价**（A+B 与 B+A 是同一条配方）。
##
## 5.3：融合植物本质上仍是普通植物，**不建立独立的融合植物类型**——
## 配方表是唯一真源，"能否直接用卡牌种植"是 PlantData 上的一个属性。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 配方的一端（PlantData 资源）
@export var plant_a: Resource = null
## 配方的另一端（PlantData 资源）。与 plant_a **不分先后**。
@export var plant_b: Resource = null
## 融合产物（PlantData 资源；5.2：产物是**全新的植物实例**、满血、占 A 原来的格位）
@export var result: Resource = null
## 设计备注（检查器里可见）
@export_multiline var design_note: String = ""


## 是否命中本配方（**不看顺序**）。参数是两个 PlantData 的 `id`。
## 注意：这里只回答"配方是否匹配"，**不判断产物是否已解锁**
## （5.1 第 3/4 条：匹配但未解锁时的行为仍未定，见 14.4 第 24 项）。
func matches(id_a: StringName, id_b: StringName) -> bool:
	if plant_a == null or plant_b == null:
		return false
	var a: StringName = plant_a.id
	var b: StringName = plant_b.id
	if a == &"" or b == &"":
		return false
	return (id_a == a and id_b == b) or (id_a == b and id_b == a)
