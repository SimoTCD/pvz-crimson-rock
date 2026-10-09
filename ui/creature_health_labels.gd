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


## 绘制一组血条。
##
## `entries` 是**从上到下**排好序的数组，每项形如：
##   {"text": "200/200", "outline": Color(...)}
## 因此调用方决定"有几条、谁在上面"（护甲行由僵尸自己放在最前面）。
##
## `foot_y` 是"脚部"的 y（相对本节点的局部坐标，一般就是实体碰撞箱的下缘）。
## 本函数会从 `foot_y - BOTTOM_GAP` 往上依次摆放各行。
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
		var width := font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var pos := Vector2(
			roundf(-width * 0.5),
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
