extends RefCounted

## **植物分层（同一个格子里的多株植物）的唯一清单**（第 27 轮新增，第 28 轮改成字符串）。
##
## ── 业主的规格（原文，第 27 轮）────────────────────────────────
##   *"顺带一提以后我可能会出莲叶、南瓜头等植物（南瓜头是一个 4000 血量的防御植物，
##   可以被和其他植物种植在同一个格子里。同一个格子理论上最多可以种植 4 个植物，
##   僵尸的啃食的攻击优先级顺序是：外壳[如南瓜头] > 悬浮[如咖啡豆] > 主要[如普通的植物]
##   > 底座[如莲叶]）。需要考虑到同一个格子里有多个植物的功能。"*
##
##   因此"层"（layer）是植物的一条**身份**属性，它决定三件事：
##     1. **能不能同格共存**：每层最多一株、一格最多 4 株；
##     2. **僵尸先啃谁**：见下面的 `BITE_ORDER`；
##     3. **谁画在上面**（第 30 轮）：先被啃的在最上层、同层则后种的在最上层
##        —— 见本文件末尾的 `display_rank()` / `apply_display_stack()`。
##
## ── 存储形式（第 28 轮改成字符串）────────────────────────────
##   `.tres` 里写 **`&"shell"`**，不再写序号（业主："能使用字符串就尽可能不要
##   使用数字"）。**啃食优先级由 `BITE_ORDER` 这张表决定**，因此加新层只要
##   在表里找对位置，不会因为"序号变了"而让旧数据指向另一层。
##
## ── 每个层用来画什么颜色（第 28 轮新增）──────────────────────
##   同一格有多个植物时，血条要按层用不同颜色的描边区分（业主第 28 轮指定），
##   而"植物的外轮廓描边 = 它的血条描边"（**测试阶段**的要求，见
##   `HEALTH_OUTLINE_COLORS` 与 `health_outline_color()`）。
##   ⚠ 颜色都写成**常量**，业主改颜色只改这一个文件（不散落在绘制代码里）。
##
## 实现约定：不使用 class_name，一律通过
##   const PlantLayers = preload("res://core/plant_layers.gd")
## 引用。

## 外壳（南瓜头）：包在别的植物**外面**，僵尸**最先**啃到它。
const SHELL := &"shell"
## 悬浮（咖啡豆）：种在主要植物**之上**（原版是"种在别的植物上面"）。
const SUSPENDED := &"suspended"
## 主要（普通植物）：**缺省层** —— 不写 `plant_layer` 的植物都在这里。
const MAIN := &"main"
## 底座（莲叶）：垫在别的植物**下面**，僵尸**最后**才啃到它。
const BASE := &"base"

## **啃食优先级**（从先到后）：外壳 > 悬浮 > 主要 > 底座。
## 这张表就是"僵尸先啃谁"的唯一定义（`sort_by_bite_priority()` 用它排序）。
const BITE_ORDER: Array[StringName] = [SHELL, SUSPENDED, MAIN, BASE]

## 全部层（= `BITE_ORDER`，保留这个名字是为了和别的清单文件的写法一致）
const ALL: Array[StringName] = [SHELL, SUSPENDED, MAIN, BASE]

## **旧写法**（第 27 轮）：`.tres` 里存序号（0 外壳 / 1 悬浮 / 2 主要 / 3 底座）。
## 只为不破坏可能已经写好的数据而保留；新数据请一律写字符串。
const LEGACY_INTS := {
	0: SHELL,
	1: SUSPENDED,
	2: MAIN,
	3: BASE,
}

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串；顺序 = `BITE_ORDER`）
const HINT := "shell,suspended,main,base"

## **同一个格子里最多几株植物**（业主："同一个格子理论上最多可以种植 4 个植物"）。
## = 层数：每层最多一株。
const MAX_PER_CELL := 4

## ── 血条描边色（业主第 28 轮指定）────────────────────────────
##   外壳 = 纯蓝、底座 = 暗黄、悬浮 = 灰青、主要 = 黑。
##
## ⚠ 这里的"纯蓝"与僵尸**防具**血条的纯蓝是同一个颜色（业主就是这么指定的），
##   定义在 `ui/creature_health_labels.gd` 的 `ARMOR_OUTLINE_COLOR` ——
##   两处都指向同一个色值 `#0000ff`，改颜色时**两个文件都要改**（或者改这里之后再同步）。
##
## ⚠ 测试阶段还要求"植物的**外轮廓描边**与它的血条描边同色"，
##   因此本表同时被占位图形那一侧读取（见 `gameplay/entities/plant.gd` 的
##   `_sync_armed_visual()`），植物数据的 `plant_layer` 就是它的键。
const HEALTH_OUTLINE_COLORS := {
	SHELL: Color("#0000ff"),      ## 外壳：纯蓝
	SUSPENDED: Color("#7f9c9c"),  ## 悬浮：灰青
	MAIN: Color("#000000"),       ## 主要：黑（与普通植物的血条一致）
	BASE: Color("#b8860b"),       ## 底座：暗黄
}


## 把"数据里写的值"归一成清单里的记号（字符串推荐 / 旧序号兼容 / 认不出 -> MAIN）
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ALL.has(token):
			return token
		return MAIN
	if value is int or value is float:
		return LEGACY_INTS.get(int(value), MAIN)
	return MAIN


## 这个值是不是一个合法的层（`--verify` 会查；数据写错时**不要**静默按 MAIN 处理）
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


## 由英文记号反查（不认识时返回 `&""`）
static func from_token(token: String) -> StringName:
	var wanted := StringName(token.strip_edges().to_lower())
	return wanted if ALL.has(wanted) else &""


## **啃食优先级**：数字小的**先**被啃（= 在 `BITE_ORDER` 里的位置）。
## 认不出来的层按"主要"处理。
static func bite_priority(layer) -> int:
	var index := BITE_ORDER.find(normalize(layer))
	return index if index >= 0 else BITE_ORDER.find(MAIN)


## 该层的血条描边色（也是测试阶段植物外轮廓描边的颜色）
static func health_outline_color(layer) -> Color:
	return HEALTH_OUTLINE_COLORS.get(normalize(layer), HEALTH_OUTLINE_COLORS[MAIN])


## **按"僵尸先啃谁"把一组候选植物排好序**（稳定：同一层的保持原来的相对顺序）。
##
## 候选对象需要有 `data`（`PlantData`），由 `data.plant_layer` 给出它的层；
## 读不到（没有 `data`、或 `data` 不是 `PlantData`）时按 `MAIN` 处理。
##
## ⚠ 用 `sort_custom` + 显式优先级键，而不是 `sort()` 直接比对象：
##   同层两株（将来"融合"或数据写错时可能出现）必须有确定的先后，
##   否则僵尸的啃食目标会随排序实现变化而抖动。
static func sort_by_bite_priority(candidates: Array) -> Array:
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a, b): return priority_of(a) < priority_of(b))
	return sorted


## 某一株植物的啃食优先级（读不到时按 `MAIN`）
static func priority_of(plant) -> int:
	if plant == null or not is_instance_valid(plant):
		return bite_priority(MAIN)
	var data = plant.get("data")
	if data == null:
		return bite_priority(MAIN)
	if "plant_layer" in data:
		return bite_priority(data.plant_layer)
	return bite_priority(MAIN)


## 某一株植物的层（读不到时按 `MAIN`）
static func layer_of(plant) -> StringName:
	if plant == null or not is_instance_valid(plant):
		return MAIN
	var data = plant.get("data")
	if data == null or not ("plant_layer" in data):
		return MAIN
	return normalize(data.plant_layer)


# ---------------------------------------------------------------------------
# 显示层序（第 30 轮）
# ---------------------------------------------------------------------------

## ── 业主的规格（原文，第 30 轮）──────────────────────────────
##   *"当同一格内有多个植物时，这些植物按其被僵尸啃食的优先级的顺序显示
##   （最先被啃食的显示在最上层），同一被啃食的优先级内再按照其被种植的顺序显示
##   （最后种下的显示在最上层）。"*
##
##   于是"谁画在上面"有**两个键**，先比啃食优先级、再比种植顺序：
##     1. `BITE_ORDER` 里越靠前（越先被啃）-> 画得越靠上；
##     2. 同一层里，种得越晚 -> 画得越靠上。
##
## ── 为什么用 `z_index` 而不用 `move_child()` ──────────────────
##   兄弟节点的绘制顺序只在 `z_index` **相同**时才由节点顺序决定，而植物节点下还有
##   子节点（血条文字，将来还会有别的），靠挪节点顺序表达"谁在上面"很脆；
##   `z_index` 是 Godot 为"谁在上"提供的唯一明确机制，且**不影响任何逻辑**
##   （啃食、伤害、血条叠都不看它）。
##
## ⚠ 数值范围：`display_rank()` 的结果是 0 ~ 15，加上植物层的 `Z_PLANT`(20)
##   之后最大值是 35 —— 仍然**小于** `Z_ZOMBIE`(40)，因此第 28 轮的层级结论
##   （植物永远在僵尸之下、子弹永远在最上层）不变。
##
## "同一层的两株至少差多少"：取 `MAX_PER_CELL`，于是**低层的最大号也永远小于
## 高一层的最小号**（4 层各占一段互不交错）。
const DISPLAY_STRIDE := MAX_PER_CELL


## **同一格内某一株植物的显示层序**：数字**越大越靠上**（可直接当 `z_index` 用）。
##
## `order_in_layer` = "它在**自己那一层**里是第几个种下的"（0 = 该层最早那一株）。
static func display_rank(layer, order_in_layer: int = 0) -> int:
	var from_top := BITE_ORDER.size() - 1 - bite_priority(layer)
	return from_top * DISPLAY_STRIDE + clampi(order_in_layer, 0, DISPLAY_STRIDE - 1)


## 给"同一格里的全部占位物"重新分配显示层序。
##
## `occupants` 必须是 **GridManager.occupants() 的顺序 = 种植顺序**（先种的在前）——
## 第二个键"最后种下的在最上层"完全依赖这个前提。
##
## 返回真的被赋值的个数（非 `CanvasItem` 的占位物会被跳过，供自测断言）。
static func apply_display_stack(occupants: Array) -> int:
	var seen := {}          # 层 -> 这一层里已经数过几株（= 同层内的种植顺序）
	var applied := 0
	for occupant in occupants:
		var layer := layer_of(occupant)
		var order := int(seen.get(layer, 0))
		seen[layer] = order + 1
		if occupant is CanvasItem:
			var item := occupant as CanvasItem
			item.z_index = display_rank(layer, order)
			applied += 1
	return applied
