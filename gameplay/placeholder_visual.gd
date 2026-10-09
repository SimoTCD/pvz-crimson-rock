extends Node2D

## 临时占位可视化组件（第 11 轮新增；规则见 docs/GAME_DESIGN_DETAILED.md 12.6）。
##
## 用途：在**不引入任何美术资源**的前提下，用一个"带名字的抽象小图形"代表
## 植物 / 僵尸 / 防具 / 子弹等一切需要美术的东西。
##
## ── 画法（全部落在整数虚拟像素上）────────────────────────────
##   1. 先按 size 画整块**深色描边**；
##   2. 再向内缩 OUTLINE_WIDTH 画**填充色** —— 即描边在矩形**内侧**，
##      于是组件占用的尺寸正好等于 size，不会因为描边把格子撑大；
##   3. 最后在内部居中画名字（中文），文字**同样带深色描边**
##      （否则在草坪 / 庭院的深色背景上看不清）；
##      名字过长时按**逐字换行**拆成多行（中文没有词边界，逐字即可）。
##
## ── 本组件不做什么 ──────────────────────────────────────────
##   不认识植物与僵尸，也不读数据资源：颜色 / 尺寸 / 名字由调用方给出。
##   类别预设只是"省事的默认值"（见 style_for）。
##
## ── 将来怎么替换 ────────────────────────────────────────────
##   真实美术接入后（路线图 G1），实体把本组件换成 Sprite2D / AnimatedSprite2D 即可，
##   实体逻辑只依赖"有个可视节点挂在实体下"，不依赖形状。

const Fonts = preload("res://core/fonts.gd")

## 类别：决定占位图形的默认配色与尺寸
const CATEGORY_PLANT := "plant"
const CATEGORY_ZOMBIE := "zombie"
const CATEGORY_ARMOR := "armor"
const CATEGORY_PROJECTILE := "projectile"
const CATEGORY_OTHER := "other"

## 矩形描边宽度（虚拟像素）
const OUTLINE_WIDTH := 2
## 文字描边宽度（虚拟像素）
const TEXT_OUTLINE := 2
## 文字行距额外增量（虚拟像素）
const LINE_EXTRA := 1.0

## ── 状态色（第 16 轮新增）────────────────────────────────────
## 僵尸处于寒冷 / 冻结状态时，把占位图形的**填充色**换掉——这样实机截图就能看出
## 状态有没有真的生效，不必等真实美术与动画（G2）。
## 三个颜色都与草坪的绿、僵尸的常态红明确区分：
##   寒冷 = 青蓝（"结了一层霜"），冻结 = 近白蓝（"冻透了"）。
## 真实美术接入后这两个常量随占位图形一起删除（G4）。
const CHILLED_COLOR := Color(0.35, 0.70, 0.95)
const FROZEN_COLOR := Color(0.80, 0.92, 1.00)

## 占位图形的尺寸（虚拟像素）。取偶数，保证左右对称落在整数像素上。
var box_size := Vector2(28, 28)
var fill_color := Color(0.30, 0.95, 0.35)
var outline_color := Color(0.04, 0.07, 0.04, 0.95)
var text_color := Color(1, 1, 1)
var text := ""
var font_size := 6
var show_text := true


## 按类别套用预设（颜色 / 字号 / 是否显示名字），并设置名字与**体型**。
##
## `p_size` 一般来自实体的数据字段（例如 `PlantData.body_size`）——
## **体型属于数据，不属于占位图形**：真实美术接入后体型仍然有用（碰撞箱）。
## 传 Vector2.ZERO 表示"用该类别的预设尺寸"（只有临时样例才会这样用）。
func configure(category: String, p_text: String, p_size := Vector2.ZERO) -> void:
	var style := style_for(category)
	box_size = p_size if p_size != Vector2.ZERO else style["size"]
	fill_color = style["color"]
	font_size = style["font_size"]
	show_text = style["show_text"]
	text = p_text
	queue_redraw()


## 改名（例如语言切换后重新取译文）。
func set_text(p_text: String) -> void:
	if text == p_text:
		return
	text = p_text
	queue_redraw()


## 类别预设。颜色刻意与草坪的绿拉开距离（12.6）：植物鲜绿、僵尸红、其他各自一色。
static func style_for(category: String) -> Dictionary:
	match category:
		CATEGORY_PLANT:
			return {
				"size": Vector2(28, 28),
				"color": Color(0.30, 0.95, 0.35),
				"font_size": 6,
				"show_text": true,
			}
		CATEGORY_ZOMBIE:
			# 僵尸比植物**更瘦、更"站立"**（12.6）
			return {
				"size": Vector2(18, 34),
				"color": Color(0.95, 0.25, 0.25),
				"font_size": 6,
				"show_text": true,
			}
		CATEGORY_ARMOR:
			return {
				"size": Vector2(22, 14),
				"color": Color(0.95, 0.60, 0.20),
				"font_size": 5,
				"show_text": true,
			}
		CATEGORY_PROJECTILE:
			return {
				"size": Vector2(6, 6),
				"color": Color(1.0, 0.90, 0.30),
				"font_size": 5,
				"show_text": false,
			}
		_:
			return {
				"size": Vector2(24, 24),
				"color": Color(0.85, 0.85, 0.95),
				"font_size": 6,
				"show_text": true,
			}


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	# 以节点原点为中心，这样实体只要把自己的 position 放在格子中心即可。
	var rect := Rect2(-box_size * 0.5, box_size)
	# 1) 整块描边
	draw_rect(rect, outline_color, true)
	# 2) 向内缩一圈画填充（描边在内侧，总尺寸不变）
	var inner := rect.grow(-float(OUTLINE_WIDTH))
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	draw_rect(inner, fill_color, true)
	# 3) 居中画名字（带描边、必要时换行）
	if show_text and text != "":
		_draw_centered_text(inner)


func _draw_centered_text(area: Rect2) -> void:
	# 第 15 轮起用全局字体（可随语言变化的家族链，见 core/fonts.gd），
	# 而不是引擎内置 fallback —— 这样世界里的占位文字和 UI 文字是同一套字体。
	var font := Fonts.regular()
	if font == null:
		return
	var lines := _wrap_lines(text, font, font_size, area.size.x)
	if lines.is_empty():
		return
	var line_height := font.get_height(font_size) + LINE_EXTRA
	var total_height := line_height * float(lines.size())
	var top := roundf(-total_height * 0.5)
	for i in lines.size():
		var line: String = lines[i]
		var line_width := font.get_string_size(
			line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := Vector2(
			roundf(-line_width * 0.5),
			roundf(top + line_height * float(i) + font.get_ascent(font_size)))
		# 文字描边：先画描边再画字身，保证在任何背景上都看得清（12.6）
		draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, TEXT_OUTLINE, outline_color)
		draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, text_color)


## 逐字换行：中文没有词边界，按"再加一个字会不会超宽"来断行即可。
func _wrap_lines(source: String, font: Font, size: int, max_width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var current := ""
	for i in source.length():
		var ch := source[i]
		var candidate := current + ch
		if current != "" and font.get_string_size(
				candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
			lines.append(current)
			current = ch
		else:
			current = candidate
	if current != "":
		lines.append(current)
	return lines
