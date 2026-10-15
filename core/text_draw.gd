extends RefCounted

## **把文字画到屏幕上的唯一实现**（第 41 轮新增）。
##
## ── 业主第 41 轮的要求（原文）────────────────────────────────
##   *"目前显示植物和僵尸的名称时，行高比字符实际的视觉高度要大很多，导致字体的
##   「行间距」看上去很大。请缩小之。然后告诉我它是在哪里定义的，具体什么样的代码 /
##   哪行代码是用来把文字打印上去的，其参数又如何填写。如果有必要，可以考虑把文字打印
##   做成一个 function，甚至可以统一甚至重构目前所有文字被打印的方式。"*
##
##   本文件就是那个 function 族：**引擎 `Label` 之外的一切文字绘制都走这里**
##   （`Label` 的界面文字由 `ui/screen_ui_layer.gd::make_label()` 统一，那是另一套，
##   见 `docs/STYLE_GUIDE.md` 第 2 节的两类文字说明）。
##
## ── ★ 怎么用（四个函数，按"我知道什么"挑一个）────────────────
##
##   1. 我已经知道基线画在哪 -> 直接画：
##        `TextDraw.draw(canvas, font, text, Vector2(x, baseline_y), 字号, 字色, 描边宽, 描边色)`
##      参数逐个说明：
##        `canvas`        —— 谁在画（`CanvasItem`：`Node2D` / `Control` 都行；本函数只调它的
##                           `draw_string*`）。自测里传任意 Node2D 即可。
##        `font`          —— 字体，**从 `core/fonts.gd` 取**（`Fonts.regular()` /
##                           `Fonts.of_style(样式, 字重)`）。为 null 时本函数什么都不画。
##        `text`          —— 要画的字符串（空串直接返回）。
##        `baseline_left` —— **基线左端点**（`Vector2`）。⚠ 不是"文字左上角"：
##                           基线是"字母坐的那条线"，`y` 往上 1 个上坡度的位置才是视觉顶端，
##                           所以竖排位置几乎总是要用下面 2/3 的辅助函数算，不要手写。
##        `font_size`     —— 字号（虚拟像素，正整数）。样式**不**规定字号，由调用处决定。
##        `color`         —— 字身颜色（可以带 alpha）。
##        `outline_width` —— **外描边**宽度（虚拟像素）。`0` = 不要描边（本作大部分卡片文字
##                           不要描边，业主第 17 轮实测"不带描边更清晰"）。
##        `outline_color` —— 描边颜色。先画描边再画字身，所以描边在**外侧**。
##
##   2. 我想让一行字在**一个矩形里**看起来正中 -> 先算基线再画：
##        `var pos := TextDraw.baseline_in_rect(font, text, rect, 字号)`
##        `TextDraw.draw(canvas, font, text, pos, 字号, 字色)`
##
##   3. 我想让一行字在**某个点**（圆心 / 世界坐标 / 某个 y）居中：
##        `TextDraw.baseline_centered_on(font, text, center_x, baseline_y, 字号)`
##        `TextDraw.baseline_left_aligned(...)` / `baseline_right_aligned(...)` 同理。
##
##   4. 我要画**多行**（名字换行、警告文本换行）：
##        `TextDraw.draw_block_centered(canvas, font, text, center, 字号, 字色,
##             描边宽, 描边色, 最大宽度, 整体上移量)`
##      —— 它负责逐字换行、按**墨迹**算行距、把整块居中，返回行数。
##
## ── 为什么"按墨迹"（第 24 轮，`core/text_metrics.gd`）─────────
##   `Font.get_string_size()` 返回的是**向上取整**的前进宽度，用它居中会让文字
##   左右跳 0~1 虚拟像素（4 倍放大下 0~4 物理像素）。所以水平方向一律用
##   `TextMetrics.optical_half_width()`（墨迹重心），本文件把它包在三个
##   `baseline_*` 函数里，调用方不必自己管。
##
## ── ★ 行距为什么不能直接用 `Font.get_height()`（第 41 轮实测）──
##   业主报的"行高比字符实际的视觉高度大很多"就是这么来的。实测（默认字体链，6 号字）：
##
##   | 量 | 值 |
##   |---|---|
##   | `font.get_height(6)` | **9 像素**（引擎认为"一行占多高"） |
##   | 一行汉字**实际画出来的墨迹** | **5 像素**（离屏渲染数出来的，见 16.41 ①） |
##   | 旧代码的行距 `get_height(6) + LINE_EXTRA(1)` | **10 像素** -> 两行之间空 5 像素 |
##
##   改成"按墨迹算"之后行距 = `字号 × INK_RATIO + LINE_GAP` = **7 像素**，
##   两行之间只空 2 像素（观感上两行才像"挨着的两行"）。
##
##   ⚠ `Font.get_height()` 里那一截差额是这个字体家族的**行间距（leading）**，
##     单行文字看不出来，多行就全暴露在这儿了。
##
## 实现约定：不使用 class_name，一律通过
##   const TextDraw = preload("res://core/text_draw.gd")
## 引用。

## 一行文字的视觉墨迹高度 ≈ **字号 × 这个比例**。
##
## 实测依据（16.41 ①）：默认字体链在 6 号字下，汉字墨迹高 5 像素 -> 5 / 6 ≈ 0.83。
## 想"行与行挨得更紧 / 更松"，改的是下面的 `LINE_GAP`，一般不必动它。
const INK_RATIO := 0.84
## 两行**墨迹之间**要留的空隙（虚拟像素）。**这就是业主说的"行间距"**：
## 0 = 两行贴在一起，2 = 现在这样，4 以上又回到"看着很空"。
const LINE_GAP := 2.0

const ALIGN_LEFT := &"left"
const ALIGN_CENTER := &"center"
const ALIGN_RIGHT := &"right"

const TextMetrics = preload("res://core/text_metrics.gd")


# ---------------------------------------------------------------------------
# 度量（"文字占多大"）
# ---------------------------------------------------------------------------

## 一行文字的**视觉墨迹高度**（不是 `Font.get_height()`，见文件头）
static func ink_height(font_size: int) -> float:
	return maxf(1.0, float(font_size) * INK_RATIO)


## **多行文字的行距**（相邻两行基线的间距）= 墨迹高度 + `LINE_GAP`。
##
## ⚠ 这是"行距"的唯一出处：想让所有多行文字更紧/更松，只改 `LINE_GAP`。
static func line_advance(font_size: int) -> float:
	return roundf(ink_height(font_size) + LINE_GAP)


## 一整块的竖直高度（`行数` 行）
static func block_height(font_size: int, line_count: int) -> float:
	return line_advance(font_size) * float(maxi(0, line_count))


# ---------------------------------------------------------------------------
# 算基线（"文字画在哪"）
# ---------------------------------------------------------------------------

## 让一行字的**墨迹**在 `rect` 里水平居中、竖直看起来正中，返回**基线左端点**。
##
## 竖直方向用的是工程既有的口径（第 17 轮定下、第 24 轮核对过）：
## 把 `font.get_height()` 那个"行盒"在矩形里居中 —— 实测它与"墨迹居中"只差约
## 0.5 虚拟像素，而它不受个别字符（例如带下伸部的 `g`）影响，多次重排更稳定。
##
## `snap` = 要不要把结果取整到**整数虚拟像素**（缺省要：像素风里静止的文字
## 落在整像素上更清晰）。⚠ 会动的文字要传 false —— 伤害数字的上升若每步取整会
## "一顿一顿"（第 19 轮实测，见 `gameplay/battle_ui.gd` 的说明）。
static func baseline_in_rect(font: Font, text: String, rect: Rect2, font_size: int,
		snap: bool = true) -> Vector2:
	if font == null:
		return rect.position
	var half := TextMetrics.optical_half_width(font, text, font_size)
	var pos := Vector2(
		rect.position.x + rect.size.x * 0.5 - half,
		rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5
			+ font.get_ascent(font_size))
	return Vector2(roundf(pos.x), roundf(pos.y)) if snap else pos


## 让一行字的**真实视觉墨迹**在 `rect` 里水平、竖直都居中，返回**基线左端点**。
##
## 与 `baseline_in_rect()` 的唯一区别是**竖直口径**：
##   · `baseline_in_rect()` 按"行盒"（`font.get_height()`）居中 —— 行盒把**上伸 / 下伸 /
##     行距**都算进去，比数字墨迹高得多，而且**上下留白不对称**，于是**行盒中心比数字
##     墨迹中心高**、数字被压低（详见下面实测）；
##   · 本函数按**字形矢量轮廓**（`TextMetrics.visual_bounds()`）居中 —— 那才是"看起来的中心"。
##
## ── 为什么需要它（业主第 41 轮报的真实 bug）────────────────────────
##   卡牌圆里的阳光 / 叶绿素数字用 `burbank_big`。这个字体的行盒 / 墨迹比例很差：
##   实测 7 号字 **行盒 10 像素、数字墨迹只有约 5.1 像素**，且数字上方留白 3.08、
##   下方只留 1.81 —— 于是行盒居中会让数字整体**偏低 0.63 虚拟像素**
##   （4 倍界面缩放下约 2.5 物理像素），业主一眼就看出"没有居于对应圆圈的正中心"。
##
## `snap` 见 `baseline_in_rect()`。**圆里的数字建议传 false**：那里要的是"正中"，
## 取整最多还会再引入半个虚拟像素的偏移（4 倍缩放下就是 2 物理像素）。
static func baseline_in_rect_ink(font: Font, text: String, rect: Rect2, font_size: int,
		snap: bool = true) -> Vector2:
	if font == null or text == "":
		return rect.position
	var bounds := TextMetrics.visual_bounds(font, text, font_size)
	if bounds.size.x <= 0.0 and bounds.size.y <= 0.0:
		# 没有墨迹（空串 / 全空白 / 取不到轮廓）：退回行盒居中
		return baseline_in_rect(font, text, rect, font_size, snap)
	var pos := Vector2(
		rect.position.x + rect.size.x * 0.5 - bounds.get_center().x,
		rect.position.y + rect.size.y * 0.5 - bounds.get_center().y)
	return Vector2(roundf(pos.x), roundf(pos.y)) if snap else pos


## 一行字在 `center_x` 处**按墨迹**水平居中，基线放在 `baseline_y`（`snap` 见上）
static func baseline_centered_on(font: Font, text: String, center_x: float,
		baseline_y: float, font_size: int, snap: bool = true) -> Vector2:
	if font == null:
		return Vector2(center_x, baseline_y)
	var half := TextMetrics.optical_half_width(font, text, font_size)
	var pos := Vector2(center_x - half, baseline_y)
	return Vector2(roundf(pos.x), roundf(pos.y)) if snap else pos

## 一行字**左对齐**到 `left_x`（基线左端就是它，因此只是取整）
static func baseline_left_aligned(_font: Font, _text: String, left_x: float,
		baseline_y: float, _font_size: int, snap: bool = true) -> Vector2:
	return Vector2(roundf(left_x), roundf(baseline_y)) if snap else Vector2(left_x, baseline_y)


## 一行字**右对齐**到 `right_x`。
##
## ⚠ 右对齐用的是**前进宽度**（`get_string_size()`）而不是墨迹宽度：右对齐要的是
## "文字占据的横向长度"，用墨迹对齐会让数字离右边缘忽远忽近（第 34 轮实测）。
static func baseline_right_aligned(font: Font, text: String, right_x: float,
		baseline_y: float, font_size: int, snap: bool = true) -> Vector2:
	if font == null:
		return Vector2(right_x, baseline_y)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := Vector2(right_x - width, baseline_y)
	return Vector2(roundf(pos.x), roundf(pos.y)) if snap else pos


# ---------------------------------------------------------------------------
# 画
# ---------------------------------------------------------------------------

## **把一行字画上去**（先描边、再字身）。
##
## 参数见文件头"1. 我已经知道基线画在哪"。`outline_width <= 0` 时不画描边。
static func draw(canvas: CanvasItem, font: Font, text: String, baseline_left: Vector2,
		font_size: int, color: Color, outline_width: int = 0,
		outline_color: Color = Color(0, 0, 0, 1)) -> void:
	if canvas == null or font == null or text == "":
		return
	if outline_width > 0:
		canvas.draw_string_outline(font, baseline_left, text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, outline_width, outline_color)
	canvas.draw_string(font, baseline_left, text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, font_size, color)


## 画一行**在矩形里居中**的字（= 上面 1 + 2 两件事合起来，最常用的一行）
static func draw_centered_in(canvas: CanvasItem, font: Font, text: String, rect: Rect2,
		font_size: int, color: Color, outline_width: int = 0,
		outline_color: Color = Color(0, 0, 0, 1), snap: bool = true) -> void:
	draw(canvas, font, text, baseline_in_rect(font, text, rect, font_size, snap),
		font_size, color, outline_width, outline_color)


## 画一行**按真实视觉墨迹在矩形里居中**的字（卡牌圆里的阳光 / 叶绿素数字用它）。
##
## 与 `draw_centered_in()` 的区别只在基线怎么算，见 `baseline_in_rect_ink()`。
static func draw_centered_in_ink(canvas: CanvasItem, font: Font, text: String, rect: Rect2,
		font_size: int, color: Color, outline_width: int = 0,
		outline_color: Color = Color(0, 0, 0, 1), snap: bool = true) -> void:
	draw(canvas, font, text, baseline_in_rect_ink(font, text, rect, font_size, snap),
		font_size, color, outline_width, outline_color)


## 画一行**在某个点水平居中**的字（伤害数字、血条、倒计时都是这一类）
static func draw_centered_on(canvas: CanvasItem, font: Font, text: String,
		center_x: float, baseline_y: float, font_size: int, color: Color,
		outline_width: int = 0, outline_color: Color = Color(0, 0, 0, 1),
		snap: bool = true) -> void:
	draw(canvas, font, text,
		baseline_centered_on(font, text, center_x, baseline_y, font_size, snap),
		font_size, color, outline_width, outline_color)


# ---------------------------------------------------------------------------
# 多行
# ---------------------------------------------------------------------------

## 把多行文字**整块**画在 `center` 处（逐字换行 + 按墨迹算行距），返回行数。
##
## 参数：
##   `max_width`  —— 一行最多多宽（虚拟像素）；超过就逐字换行（中文没有词边界）。
##   `lift`       —— 整块额外的上移量（虚拟像素，正数 = 上移）。占位图形
##                   "名字下面还有一行小字"时用它把名字让开（第 17 轮）。
##   `center`     —— 整块的**中心**（不是左上角）。
##
## ⚠ 行数不同时"整块居中"的锚点是块的中心，因此行数变化会让每一行都跟着挪 ——
##   这是有意的（第 17 轮实机截图确认过：以块为中心比"以第一行为锚"更稳）。
static func draw_block_centered(canvas: CanvasItem, font: Font, text: String,
		center: Vector2, font_size: int, color: Color, max_width: float,
		outline_width: int = 0, outline_color: Color = Color(0, 0, 0, 1),
		lift: float = 0.0) -> int:
	if canvas == null or font == null or text == "":
		return 0
	var lines := wrap_lines(font, text, font_size, max_width)
	if lines.is_empty():
		return 0
	var advance := line_advance(font_size)
	var total := advance * float(lines.size())
	var top := roundf(center.y - total * 0.5 - lift)
	for i in lines.size():
		var baseline_y := roundf(top + advance * float(i) + font.get_ascent(font_size))
		draw_centered_on(canvas, font, lines[i], center.x, baseline_y, font_size,
			color, outline_width, outline_color)
	return lines.size()


## 逐字换行：中文没有词边界，按"再加一个字会不会超宽"来断行即可。
## （第 11 轮起就是这条规则；第 41 轮搬进本文件，好让"怎么换行"与"怎么画"在一起。）
static func wrap_lines(font: Font, text: String, font_size: int,
		max_width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	if font == null or text == "":
		return lines
	var current := ""
	for i in text.length():
		var ch := text[i]
		if ch == "\n":
			lines.append(current)
			current = ""
			continue
		var candidate := current + ch
		if current != "" and font.get_string_size(
				candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
			lines.append(current)
			current = ch
		else:
			current = candidate
	if current != "":
		lines.append(current)
	return lines
