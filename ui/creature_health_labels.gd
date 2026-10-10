extends Node2D

## **生物显示层**（第 17 轮新增）：血条文字与状态染色，植物与僵尸共用同一份实现。
##
## ── 为什么要有这一层 ────────────────────────────────────────
##   业主第 17 轮要求"植物和僵尸都会显示其生命值"，格式 `当前/上限`、白色字 + **黑色外描边**、
##   位置在"脚部"；带护甲的僵尸还要在**本体生命值上方**多一行护甲生命值、**纯蓝描边**。
##   植物与僵尸是两个不同的实体类（`extends Node2D`，没有共同基类），
##   但**显示规范完全一致**，所以把"怎么画"抽到这里唯一一份，
##   实体只负责告诉它"我有哪些血条"。
##
## ── 为什么用 `Node2D._draw()` 而不是 `Label` ─────────────────
##   - 世界里的文字要**跟着实体一起被摄像机整数倍放大**（这是像素风的要求），
##     `Label` 挂在 `CanvasLayer` 上不随世界变换，挂在世界坐标里则要走 Control 布局，
##     对一个"贴在实体脚下的两行小字"来说成本过高；
##   - `_draw()` + `draw_string_outline` 能**精确控制描边是外描边**
##     （业主明确要求"黑色外描边（而非内描边）"）。
##     Godot 的 `draw_string_outline` 就是向外扩张的描边，正是要的效果。
##
## ── 描边颜色的语义 ──────────────────────────────────────────
##   白色字 + 黑色描边 = 本体生命值
##   白色字 + 纯蓝描边（#0000ff）= 护甲生命值（业主指定）
##   两行之间的竖直间距由 `LINE_SPACING` 决定，护甲行在**上方**。
##
## ── 状态染色（业主指定）──────────────────────────────────────
##   处于寒冷状态的生物颜色变为 `#639bff`；冻结状态保持原色。
##   本层提供 `color_for_status()` 给实体的占位图形取色，避免两处写出不同的颜色。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Fonts = preload("res://core/fonts.gd")
const EntityStatus = preload("res://core/entity_status.gd")
## 居中绘制按**墨迹**而不是"取整后的前进宽度"（第 24 轮，见那个文件的文件头）
const TextMetrics = preload("res://core/text_metrics.gd")
## 用 `health_visible()` 查 `show_health` 开关时要走统一的战斗场景查找
const BattleSceneRef = preload("res://gameplay/battle_scene.gd")

## 本体生命值的描边色（业主：黑色外描边）
const BODY_OUTLINE_COLOR := Color("#000000")
## 护甲生命值的描边色（业主：纯蓝色 `#0000ff`）
const ARMOR_OUTLINE_COLOR := Color("#0000ff")
## 生命值文字本体（业主：白色数字）
const TEXT_COLOR := Color("#ffffff")

## 处于**寒冷**状态时占位图形的颜色（业主指定 `#639bff`）
const CHILLED_FILL_COLOR := Color("#639bff")
## 处于**冻结**状态时占位图形的颜色（业主：`具体颜色和目前的颜色一样就好`，
## 即沿用第 16 轮的近白蓝，见 `gameplay/placeholder_visual.gd` 的 FROZEN_COLOR）
const FROZEN_FILL_COLOR := Color(0.80, 0.92, 1.00)

## 字号（虚拟像素）。4 号在 4 倍下约 16 物理像素，能读出 "200/200" 而不糊成一团。
const FONT_SIZE := 4
## 描边宽度（虚拟像素）。外描边，因此文字实际占位会比字身略大。
const OUTLINE_WIDTH := 2
## 相邻两行（护甲行 -> 本体行）的额外间距（虚拟像素）
const LINE_SPACING := 1.0
## 最下面一行与"脚部"的距离（虚拟像素）
const BOTTOM_GAP := 1.0

## 血条显示时，**占位图形的名字与倒计时应当上移多少**（虚拟像素）。
##
## 业主第 18 轮：*"土豆雷的准备剩余时间的显示的位置被显示血量的功能挡住了。
## 我现在希望：当血量显示功能开启期间，植物的名字以及植物上面显示的剩余时间的位置
## 都被上移一些，以防被挡住。血量显示功能关闭期间，移回原位。"*
##
## 取值依据（不是拍脑袋）：血条每行占 `font.get_height(4) + 1` ≈ 6.5 像素、
## 加上 `BOTTOM_GAP`，从脚部往上大约占到 8 像素。取 9.0 留一点空隙。
## 之所以放在本文件：它是**血条的占位高度**决定的，改字号就该同步改它。
const NAME_LIFT_WHEN_HEALTH_VISIBLE := 9.0


## 生命值显示是否打开（由 `gameplay/battle_ui.gd` 的开关决定）。
##
## 为什么放在这里而不是各实体自己判断：这个开关**同时**决定了两件事 ——
##   1. 要不要画血条（`creature_health_label_node.gd`）；
##   2. 植物的名字与倒计时要不要**上移**让位（业主第 18 轮的要求，
##      见 `gameplay/placeholder_visual.gd` 的 `name_offset_y`）。
## 两处必须看到**同一个答案**，否则会出现"血条显示了、名字没让位"这种半截状态。
##
## 找不到 battle_ui 时**默认显示**（业主要求的功能默认可见；
## 无头测试里没有完整战斗场景时也应当能画出文字）。
static func health_visible(node: Node) -> bool:
	var battle_ui = BattleSceneRef.find_owner(node, "show_health")
	if battle_ui == null:
		return true
	return bool(battle_ui.show_health)


## 绘制一组血条。
##
## `entries` 是**从上到下**排好序的数组，每项形如：
##   {"text": "200/200", "outline": Color(...)}
## 因此调用方决定"有几条、谁在上面"（护甲行由僵尸自己放在最前面）。
##
## `foot_y` 是"脚部"的 y（相对本节点的局部坐标，一般就是实体碰撞箱的下缘）。
## 本函数会从 `foot_y - BOTTOM_GAP` 往上依次摆放各行。
##
## 水平方向**按墨迹居中**（第 24 轮）：`"1/4000"` 与 `"34x/4000"` 这类字符串
## 用"取整后的前进宽度"居中会左右偏 0~1 虚拟像素（4 倍放大下 0~4 物理像素），
## 而且**每掉一次血都可能换一个方向偏** —— 看起来就是血条数字在抖。
## 理由与实测数据见 `core/text_metrics.gd`。
static func draw_health_entries(canvas: CanvasItem, entries: Array, foot_y: float) -> void:
	if entries.is_empty():
		return
	var font := Fonts.regular()
	if font == null:
		return
	var line_height := font.get_height(FONT_SIZE) + LINE_SPACING
	# 最后一行贴着脚部，前面的行往上排
	var total := line_height * float(entries.size())
	var top := foot_y - BOTTOM_GAP - total
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var text: String = str(entry.get("text", ""))
		if text == "":
			continue
		var outline: Color = entry.get("outline", BODY_OUTLINE_COLOR)
		var half := TextMetrics.optical_half_width(font, text, FONT_SIZE)
		var pos := Vector2(
			roundf(-half),
			roundf(top + line_height * float(i) + font.get_ascent(FONT_SIZE)))
		# 先描边再字身：`draw_string_outline` 是**向外**扩张的描边，符合"外描边"要求
		canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			FONT_SIZE, OUTLINE_WIDTH, outline)
		canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			FONT_SIZE, TEXT_COLOR)


## 按状态取占位图形的填充色。
##
## 业主只规定了"寒冷变 `#639bff`、冻结保持原色"，但**寒冷与冻结可能同时存在**
## （冰冻生菜的爆炸就是同时给两个状态，见 `data/plants/iceberglettuce.tres`）。
## 此时取**更强**的那个：冻结优先（它才是"当前真正生效"的状态，
## 与 `core/entity_status.gd` 对行为的影响一致）。
static func color_for_status(status_table: Dictionary, base_color: Color) -> Color:
	if EntityStatus.has(status_table, EntityStatus.FROZEN):
		return FROZEN_FILL_COLOR
	if EntityStatus.has(status_table, EntityStatus.CHILLED):
		return CHILLED_FILL_COLOR
	return base_color


## 抖色用（将来的动画）：这里先给出"当前最强状态"的名字，供调试读数使用。
static func status_summary(status_table: Dictionary) -> String:
	return EntityStatus.describe(status_table)
