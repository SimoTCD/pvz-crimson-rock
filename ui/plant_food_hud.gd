extends Control

## **叶绿素（plant food）计数 HUD**（第 29 轮新增）。
##
## ── 业主第 29 轮的规格 ──────────────────────────────────────
##   * *"plant food 数量显示在屏幕的右侧（需要给右上角的倍速功能和暂停功能提前让出位置）"*；
##   * *"暂时不用实现 plant food 的具体功能"*；
##   * 第 31 轮补充：*"现在你可以用和打印阳光类似的方式去把叶绿素的数量打印在屏幕上，
##     因为 PVZCR 里的叶绿素不止是原版 PVZ2 里的叶绿素，而且还是一种类似于阳光的资源。"*
##
## ── 因此第 31 轮改成"纯文字 + 图标"的一行 ────────────────────
##   与阳光 HUD（`ui/sun_hud.gd`，左上角 `阳光 3`）**同一套写法**：
##   一个图标 + 一句 `叶绿素 3`。业主最初看到"只有一个绿圆点、没有数字"，
##   原因是上一版的 Label 宽度算错、文字被挤出了屏幕右边缘（见 `_layout()` 的注释）。
##
## ── 位置 ────────────────────────────────────────────────────
##   贴**屏幕右侧**，纵向放在**右上角预留区之下** —— 上面那块空白是给
##   慢动作 / 加速 / 暂停三个按钮留的（第 31 轮实现，见 `ui/speed_controls.gd`）。
##
## 实现约定：不使用 class_name，一律通过
##   const PlantFoodHud = preload("res://ui/plant_food_hud.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 数量文本的国际化键（11.1：代码里不得出现自然语言字面串）
const KEY_LABEL := "ui.hud.plant_food"

## 文字颜色：**黄绿色**（与"携带叶绿素的僵尸身上那种闪光"同一个色系，
## 玩家一眼能把"屏幕上的数字"与"身上在闪的僵尸"对上）。
const COLOR_TEXT := Color(0.62, 1.0, 0.20)

## ── 布局（虚拟像素）──────────────────────────────────────────
## 距屏幕右边缘的边距
const MARGIN := 4.0
## **右上角给慢动作 / 加速 / 暂停按钮预留的高度**：本控件从这一行之下开始排。
##
## ⚠ 这就是业主那句"需要给右上角的倍速功能和暂停功能提前让出位置"的落点。
##   第 31 轮那三个按钮已经做出来了，在 `ui/speed_controls.gd` 里按这块预留区排。
const TOP_RESERVED_PX := 20.0
## 一行的高度（给控件一个稳定的包围盒，便于贴边布局）
const ROW_HEIGHT := 14.0
## 图标圆点的半径与"圆点 -> 文字"的间距
const DOT_RADIUS := 3.5
const DOT_TEXT_GAP := 3.0

## 圆点描边（12.6：占位图形一律加深色描边）
const COLOR_OUTLINE := Color(0.04, 0.07, 0.04, 0.95)

var _screen_ui = null
var _label: Label = null
## 当前显示的数量
var _count: int = 0


## 必须在 add_child() 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 用"正文"字号：它是玩家需要经常瞄一眼的资源，不该跟调试读数一样小
	_label = _screen_ui.make_label(ScreenUiLayer.FONT_SIZE_BODY)
	_label.name = "PlantFoodCount"
	# ⚠ 文字颜色改成黄绿（`make_label()` 给的是白色），与携带者的闪光同色系
	_label.add_theme_color_override("font_color", COLOR_TEXT)
	add_child(_label)
	# ⚠ 必须在这里就 refresh 一次：`set_count()` 只在"拿到叶绿素"时才被调用，
	#   而开局是 0 个 —— 不主动刷一次的话，标签的 text 一直是空串，
	#   玩家只会看到一个孤零零的圆点（第 29 轮实机截图当场抓到过这个）。
	refresh()
	# 窗口比例变化后要重新贴右边缘（`expand` 会改变可见宽度，见 1.2）
	get_viewport().size_changed.connect(_layout)


## 设置显示的数量（负数按 0 处理）
func set_count(value: int) -> void:
	_count = maxi(0, value)
	refresh()


func count() -> int:
	return _count


## 立刻按当前数量与窗口尺寸重排文字（数量变化、窗口比例变化时都要调）
func refresh() -> void:
	if _label == null:
		return
	_label.text = tr(KEY_LABEL) % _count
	_layout()


## 贴**屏幕右侧**、纵向从"右上角预留区"之下开始。
##
## ── 第 31 轮修的 bug（业主："右上角只有一个绿色圆点，没有计数"）────
##   上一版把 Label 的 `minimum_size` 当成"文字的宽度"来算左边缘，但
##   `Label.get_minimum_size()` 取的是**按容器约束换行之后**的最小尺寸 ——
##   在"宽度还没设过"的控件里它可能返回一个很窄的值，于是算出来的左边缘
##   落在屏幕外，文字被裁掉，只剩圆点可见。
##
##   现在改成与阳光 HUD 同一套朴素做法：**先拿到真实文字宽度，再靠右对齐**，
##   并且用 `set_anchors_preset` 之外的最简单形式 —— 直接给 `size` 并
##   让 Label 左对齐排在圆点右边。可见宽度每帧按视口算，不写死坐标。
func _layout() -> void:
	if _label == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	# ⚠ 必须先让 Label 知道自己的可用宽度，`get_minimum_size()` 才可靠
	_label.size = Vector2(0, 0)
	var text_size := _label.get_minimum_size()
	var row_width := DOT_RADIUS * 2.0 + DOT_TEXT_GAP + text_size.x
	var left := roundf(visible_rect.end.x - MARGIN - row_width)
	var top := roundf(visible_rect.position.y + TOP_RESERVED_PX)
	position = Vector2(left, top)
	size = Vector2(row_width, ROW_HEIGHT)
	_label.position = Vector2(roundf(DOT_RADIUS * 2.0 + DOT_TEXT_GAP), 0.0)
	_label.size = Vector2(text_size.x, ROW_HEIGHT)
	queue_redraw()


## 圆点自己画（文字用 Label，圆点用 `_draw()`：一个圆没必要单开一个 Control）
func _draw() -> void:
	var center := Vector2(DOT_RADIUS, ROW_HEIGHT * 0.5)
	# 描边画在外圈（12.6：图形要描边），因此先画大一圈的深色、再画填充
	draw_circle(center, DOT_RADIUS, COLOR_OUTLINE)
	draw_circle(center, maxf(0.0, DOT_RADIUS - 1.0), COLOR_TEXT)


## 调试读数用：这一行的文本与屏幕位置
func describe() -> String:
	return "plant_food=%d text=%s pos=(%.0f,%.0f)" % [
		_count, _label.text if _label != null else "?", position.x, position.y]
