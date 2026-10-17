extends Resource

## 融合配方（玩法数据，2.3：自定义 Resource + .tres）。
##
## 设计依据：设计文档 5.1 ~ 5.3。
##   把植物 B 种到已有植物 A 的格子上时检查 `(A, B)` 是否命中配方；
##   **配方无序，两个方向等价**（A+B 与 B+A 是同一条配方）。
##
## ── ⚠ 第 45 轮：字段从"资源引用"改成 **id 字符串** ─────────────
##   第 41 轮留下的半成品用 `ExtResource` 直接引用三份 PlantData
##   （`plant_a` / `plant_b` / `result`）。业主第 44 轮的原则是
##   *"如果可以，请尽可能让 tres 文件不要承担包括但不限于一次次地导入
##   ext_resource 这种重复性工作。"* —— 配方里"是哪一株"用 **id** 表达就够了，
##   把它解析成 PlantData 是 `core/fusion.gd` 的事（**唯一解析点**）。
##
##   旧写法**从来没有运行时调用方**（第 41 轮之后从未接入种植流程），因此这里
##   直接改干净、**不留兼容分支**。如果某份 `.tres` 里还写着
##   `plant_a = ExtResource(...)`，引擎会**静默忽略**它（这是本工程反复踩过的那类
##   陷阱），于是 `plant_a_id` 保持空 -> `core/fusion.gd` 扫描时记一条问题，
##   `--verify` 会拦住它（见 `tools/verify_data.gd` 的 `_check_fusion_recipes()`）。
##
## ── 为什么本文件只装"数据"，不装"能不能融合"的判断 ────────────
##   本资源只回答"数据里写了什么"：
##     · `matches()` 只回答"这条配方是否命中（不看顺序）"；
##     · **不判断产物是否已解锁、本关是否禁用**。
##   那些判断（以及"同一对原料有多条配方时选哪一条"的唯一选择点）全部在
##   `core/fusion.gd` 的 `result_for()` 里 —— 种植层 / UI / `--verify` 都不许
##   自己再写一套。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 配方的一端（植物 **id**）。
## ⚠ 第 45 轮起写 id 字符串（`&"peashooter"`），不再写 PlantData 资源引用。
@export var plant_a_id: StringName = &""
## 配方的另一端（植物 **id**）。与 `plant_a_id` **不分先后**（5.1：配方无序）。
@export var plant_b_id: StringName = &""
## 融合产物（植物 **id**；5.2：产物是**全新的植物实例**、满血、占 B 原来的格位）。
@export var result_id: StringName = &""
## 这条配方现在**启用**吗（缺省 true）。
##
## 关掉一条配方只需要把它改成 false（数据还在，不必删文件 / 不必改 `--verify` 的检查）。
## 它只影响"运行时查不查这条"；自检仍然会逐条检查（免得关掉的配方悄悄烂掉）。
@export var enabled: bool = true
## 设计备注（检查器里可见；`.tres` 不能写注释，因此用这个字段记事）。
@export_multiline var design_note: String = ""


## 是否命中本配方（**不看顺序**）。参数是两个 PlantData 的 `id`。
func matches(id_a: StringName, id_b: StringName) -> bool:
	var a := _token(id_a)
	var b := _token(id_b)
	var end_a := _token(plant_a_id)
	var end_b := _token(plant_b_id)
	if a == "" or b == "" or end_a == "" or end_b == "":
		return false
	return (a == end_a and b == end_b) or (a == end_b and b == end_a)


## 两个原料的 id（按数据里写的顺序 —— 注意**不是**先后语义，配方是无序的）。
## 解析成 PlantData 请走 `core/fusion.gd`（那里才认识"在册植物"）。
func ingredient_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	if _token(plant_a_id) != "":
		result.append(plant_a_id)
	if _token(plant_b_id) != "":
		result.append(plant_b_id)
	return result


## 这份配方数据**自身完整**吗（三个 id 都写了）。
## `core/fusion.gd` 的扫描与 `--verify` 共用这一条判据。
func is_complete() -> bool:
	return _token(plant_a_id) != "" and _token(plant_b_id) != "" \
		and _token(result_id) != ""


## 两个 id 组成的**无序键**（`"iceberglettuce|peashooter"` 与反序是同一个键）。
##
## 这是"无序配方"在索引里的唯一表示：`core/fusion.gd` 建索引与查询都用它，
## 因此"正着写 / 反着写都命中"在结构上不可能出错。
## 任一端为空时返回空串（调用方据此把它当"不完整"跳过）。
static func pair_key(id_a: StringName, id_b: StringName) -> String:
	var first := _token(id_a)
	var second := _token(id_b)
	if first == "" or second == "":
		return ""
	# 字典序小者在前：与数据里写的顺序无关，因此 A+B 与 B+A 得到同一个键
	if first > second:
		var swap := first
		first = second
		second = swap
	return first + "|" + second


## 本配方自己的无序键（两端都写了才有意义；否则返回空串）。
func recipe_pair_key() -> String:
	return pair_key(plant_a_id, plant_b_id)


## 把 id 值归一成字符串（认 StringName / String；其它类型返回空串）。
static func _token(value) -> String:
	if value is StringName or value is String:
		return String(value)
	return ""
