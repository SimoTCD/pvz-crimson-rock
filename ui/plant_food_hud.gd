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
## ── 第 34 轮：它同时是**可选中的"叶绿素工具"** ────────────────
##   业主第 34 轮把叶绿素做成"和植物卡、铲子一样被玩家的**手**所选中的东西"。
##   因此这一行 HUD 不再只是显示：
##     · 点它 = 选中叶绿素（再点一次 = 取消，规则在 `gameplay/battle/hand.gd`）；
##     · 选中时整行点亮（与铲子按钮同一套"按钮会发生变化"的表达）；
##     · 点击的命中判定由 Battle 转交（与右上角三个按钮、铲子按钮同一套做法）。
##
## ── 位置 ────────────────────────────────────────────────────
##   贴**屏幕右侧**，纵向放在**右上角预留区之下** —— 上面那块空白是给
##   慢动作 / 加速 / 暂停三个按钮留的（第 31 轮实现，见 `ui/speed_controls.gd`）。
##
## 实现约定：不使用 class_name，一律通过
##   const PlantFoodHud = preload("res://ui/plant_food_hud.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## 字体（第 41 轮：提示文字要自己画，所以这里也要取字体）
const Fonts = preload("res://core/fonts.gd")
## 第 59 轮：按键提示（叶绿素 = F）
const KeyHints = preload("res://core/key_hints.gd")
## 叶绿素的唯一颜色出处（与奇兵植物卡的底色同源，第 34 轮）
const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## **会自己消失的提示**（第 41 轮）：保持 2.5 秒 + 匀速淡出 0.5 秒
const FadingMessage = preload("res://core/fading_message.gd")
## **文字打印的唯一实现**（第 41 轮）
const TextDraw = preload("res://core/text_draw.gd")

## 数量文本的国际化键（11.1：代码里不得出现自然语言字面串）
const KEY_LABEL := "ui.hud.plant_food"

## 文字颜色：**黄绿色**（与"携带叶绿素的僵尸身上那种闪光"同一个色系，
## 玩家一眼能把"屏幕上的数字"与"身上在闪的僵尸"对上）。
## ⚠ 第 34 轮起取自 `core/plant_food_bank.gd` 的 `COLOR`（单一来源）。
const COLOR_TEXT := PlantFoodBank.COLOR

## ── 布局（虚拟像素）──────────────────────────────────────────
## 距屏幕右边缘的边距
const MARGIN := 4.0
## **右上角给慢动作 / 加速 / 暂停按钮预留的高度**：本控件从这一行之下开始排。
##
## ⚠ 这就是业主那句"需要给右上角的倍速功能和暂停功能提前让出位置"的落点。
##   第 31 轮那三个按钮已经做出来了，在 `ui/speed_controls.gd` 里按这块预留区排。
const TOP_RESERVED_PX := 28.0
## 一行的高度（给控件一个稳定的包围盒，便于贴边布局）
const ROW_HEIGHT := 14.0
## 图标圆点的半径与"圆点 -> 文字"的间距
const DOT_RADIUS := 3.5
const DOT_TEXT_GAP := 3.0

## 圆点描边（12.6：占位图形一律加深色描边）
const COLOR_OUTLINE := Color(0.04, 0.07, 0.04, 0.95)

## ── 第 34 轮：选中态的配色与边距 ────────────────────────────
## 选中时的底色（与铲子按钮的亮黄同一套表达："当前正选中这个东西"）
const COLOR_SELECTED_BG := Color(1.0, 0.97, 0.55, 0.90)
## 选中时文字改成近黑（黄底上的黄绿字读不清）
const COLOR_SELECTED_TEXT := Color(0.06, 0.05, 0.02, 1.0)
## 整行的内边距（让"点得中"的范围比文字略大一点，也给选中底色留出边）
const PAD_X := 2.0
const PAD_Y := 1.0

## ── 第 41 轮：提示（"没有叶绿素"）────────────────────────────
## 提示画在**整行之下**这么多像素处（设计像素），**右对齐**到整行的右边缘 ——
## 这一行本身贴着屏幕右边缘，因此提示只能向左生长（否则会跑出屏幕）。
const HINT_GAP := 1.0
## 提示的字号（设计像素；比正文小一号，与卡槽下方那行提示同级）
const HINT_FONT_SIZE := 6

# ---------------------------------------------------------------------------
# 局前模式（第 47 轮：选卡界面直接复用这一个 HUD）
# ---------------------------------------------------------------------------
#
# 业主：*"选卡界面左上角的阳光显示和左侧卡槽，直接使用和实际进入关卡时的同一个卡槽和
# 阳光（同一批节点、同一套外观/位置/行为）。"*；奇兵页签时左侧要显示**叶绿素**，
# 因此这一行 HUD 需要能临时"停靠"到左上角。
#
# ⚠ 两条边界：
#   1. **正式战斗的位置算法一个字都不改** —— `DOCK_RIGHT` 那一支就是第 34 轮原来的算式；
#   2. 局前模式只由演出层（`gameplay/battle/level_intro.gd`）写入，
#      退出时 `clear_prebattle()` 把它还原成 `DOCK_RIGHT` + 滑动量 0。

## 停靠：贴屏幕**右侧**、在右上角预留区之下（= 正式战斗的位置）
const DOCK_RIGHT := 0
## 停靠：**左上角**（第 47 轮：奇兵页签把叶绿素数挪到左列顶上，与阳光 HUD 同一个位置）
const DOCK_TOP_LEFT := 1

## 局前模式的停靠方式（正式战斗恒为 `DOCK_RIGHT`）
var _prebattle_dock: int = DOCK_RIGHT
## 局前模式的纵向滑动量（0 = 就位，1 = 整屏之外）；正式战斗恒为 0
var _prebattle_slide: float = 0.0

var _screen_ui = null
var _label: Label = null
## 当前显示的数量
var _count: int = 0
## 叶绿素的记账处（第 34 轮注入；为 null 时退化成"只能由 Battle 推数量"）
var _bank = null
## **当前是不是正选中叶绿素**（由 Battle 写入，与 `Hand` 保持一致）
var selected: bool = false
## 整行的矩形（虚拟画布坐标）—— 点击命中判定与自测都用它
var _row_rect: Rect2 = Rect2()
## **会自己淡出的提示**（第 41 轮）：叶绿素为 0 时点它 -> "没有叶绿素"
var _hint := FadingMessage.new()


## 必须在 add_child() 之前调用。
##
## `bank` 可以留空（无头自测 / 只想要一个计数器时）：那时数量由 `set_count()` 推。
func setup(screen_ui_layer, bank = null) -> void:
	_screen_ui = screen_ui_layer
	_bank = bank
	if _bank != null and _bank.has_signal("changed") \
			and not _bank.changed.is_connected(_on_bank_changed):
		_bank.changed.connect(_on_bank_changed)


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


## **显示一句会自己淡出的提示**（第 41 轮）。
##
## `key` 是**国际化键**（代码里不得出现自然语言字面串，见 11.1）。
## 用法见 `gameplay/battle/battle.gd::_show_plant_food_empty()`。
func show_hint(key: String) -> void:
	_hint.show(tr(key))
	queue_redraw()


## 当前提示的文本（调试与自测用；会自己消失，所以过一会儿就变回空串）
func hint() -> String:
	return _hint.text


## 当前提示的不透明度（0 = 正在淡出到透明）
func hint_alpha() -> float:
	return _hint.alpha()


## 推进提示的寿命（第 41 轮）。
##
## ⚠ 走的是**界面自己的真实时间**（厘秒），不是游戏时间 —— 理由见
##   `core/fading_message.gd`：提示属于界面，暂停时照样到点消失。
## 只有"正在显示"时才推进并重画（没有提示时这一步什么都不做，省掉每帧重绘）。
func _process(delta: float) -> void:
	if not _hint.is_visible():
		return
	_hint.age(delta * 100.0)
	queue_redraw()


## 记账处报来了新数量（第 34 轮：HUD 不自己记账）
func _on_bank_changed(total: int) -> void:
	set_count(total)


func count() -> int:
	return _count


## **设置"当前正选中叶绿素吗"**（由 Battle 在 `Hand` 变化时写入）
func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	_refresh_text_color()
	queue_redraw()


## **点到了吗**（与 `ui/shovel_button.gd` / `ui/speed_controls.gd` 同一套做法：
## 战斗层把点击位置转交过来，界面只回答"是不是我的"）。第 34 轮新增。
func handle_click(global_pos: Vector2) -> bool:
	if _row_rect.size.x <= 0.0 or not _row_rect.has_point(global_pos):
		return false
	return true


## 整行的矩形（自测用）
func row_rect() -> Rect2:
	return _row_rect


## 选中态只改文字颜色（底色在 `_draw()` 里画）
func _refresh_text_color() -> void:
	if _label == null:
		return
	_label.add_theme_color_override(
		"font_color", COLOR_SELECTED_TEXT if selected else COLOR_TEXT)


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
##
## ⚠ 第 34 轮：整行多了 `PAD_X` / `PAD_Y` 的内边距（选中底色要留边），
##   并且把整行的矩形记进 `_row_rect`（点击命中判定用它）。
func _layout() -> void:
	if _label == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var visible_rect := get_viewport().get_visible_rect()
	# ⚠ 必须先让 Label 知道自己的可用宽度，`get_minimum_size()` 才可靠
	_label.size = Vector2(0, 0)
	var text_size := _label.get_minimum_size()
	var dot_radius := DOT_RADIUS * k
	var pad_x := PAD_X * k
	var pad_y := PAD_Y * k
	var row_height := ROW_HEIGHT * k
	var content_width := dot_radius * 2.0 + DOT_TEXT_GAP * k + text_size.x
	var row_width := content_width + pad_x * 2.0
	# 第 47 轮：局前模式可以停到左上角（奇兵页签的"叶绿素"就在阳光 HUD 原来的位置）。
	# ⚠ 两个分支的坐标都来自本文件自己的常量；`DOCK_RIGHT` 那一支与第 34 轮逐像素一致。
	var left := 0.0
	var top := 0.0
	if _prebattle_dock == DOCK_TOP_LEFT:
		left = roundf(visible_rect.position.x + MARGIN * k)
		top = roundf(visible_rect.position.y + MARGIN * k)
	else:
		left = roundf(visible_rect.end.x - MARGIN * k - row_width)
		top = roundf(visible_rect.position.y + TOP_RESERVED_PX * k)
	# 局前模式的滑动量只在算完之后叠一个 y 偏移（0 时与第 34 轮逐像素一致）
	top += _prebattle_slide * visible_rect.size.y
	position = Vector2(left, top)
	size = Vector2(row_width, row_height)
	_row_rect = Rect2(position, size)
	_label.position = Vector2(roundf(pad_x + dot_radius * 2.0 + DOT_TEXT_GAP * k), pad_y)
	_label.size = Vector2(text_size.x, row_height - pad_y * 2.0)
	# 选中态可能在"重排"之前就设好了（Battle 先 set_selected 再等布局），
	# 因此这里也把文字颜色对齐一次 —— 幂等，代价是一次 override。
	_refresh_text_color()
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


# ---------------------------------------------------------------------------
# 局前模式（第 47 轮：选卡界面直接复用这一行 HUD）
# ---------------------------------------------------------------------------

## 临时停靠到别处（`DOCK_RIGHT` = 正式战斗位置 / `DOCK_TOP_LEFT` = 左上角）
func set_prebattle_dock(dock: int) -> void:
	if _prebattle_dock == dock:
		return
	_prebattle_dock = dock
	_layout()


func prebattle_dock() -> int:
	return _prebattle_dock


## 局前模式的纵向滑动量（0 = 就位，1 = 整屏之外）
func set_prebattle_slide(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	# ⚠ 精确比较（理由同 `ui/sun_hud.gd::set_prebattle_slide()`：终点必须精确落地，
	#   否则"接近 0 的残量"会留下一丝偏移）
	if clamped == _prebattle_slide:
		return
	_prebattle_slide = clamped
	_layout()


func prebattle_slide() -> float:
	return _prebattle_slide


## **退出局前模式**：位置回到正式战斗的算式、滑动量归零（看到的状态与战斗里逐像素一致）
func clear_prebattle() -> void:
	_prebattle_dock = DOCK_RIGHT
	_prebattle_slide = 0.0
	visible = true
	_layout()
	queue_redraw()


## 圆点自己画（文字用 Label，圆点用 `_draw()`：一个圆没必要单开一个 Control）
##
## 第 34 轮：选中时先铺一层亮黄底（与铲子按钮"按钮会发生变化"是同一套表达）。
func _draw() -> void:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var dot_radius := DOT_RADIUS * k
	var row_height := ROW_HEIGHT * k
	if selected:
		draw_rect(Rect2(Vector2.ZERO, size), COLOR_SELECTED_BG, true)
	var center := Vector2(PAD_X * k + dot_radius, row_height * 0.5)
	# 描边画在外圈（12.6：图形要描边），因此先画大一圈的深色、再画填充
	draw_circle(center, dot_radius, COLOR_OUTLINE)
	draw_circle(center, maxf(0.0, dot_radius - 1.0 * k), COLOR_TEXT)
	# ⚠ 第 59 轮：**按键提示**（`F`）画在**左边**（业主要求"叶绿素按钮的左边"）。
	#   ⚠ 只显示 `F`，**不显示鼠标中键**（业主明说）—— 但鼠标中键**照常能用**
	#     （那是 `Battle` 里的另一条路，与这个提示无关）。
	KeyHints.draw_hint(self, null, KeyHints.PLANT_FOOD_KEY,
		Rect2(Vector2.ZERO, size), KeyHints.ALIGN_LEFT_OF,
		ScreenUiLayer.FONT_SIZE_BODY if _screen_ui == null
			else _screen_ui.font_size(KeyHints.SIZE_PLANT_FOOD), k,
		Vector2(1.0 * k, 0.0))
	_draw_hint(k, row_height)


## **画那一句会淡出的提示**（第 41 轮）。
##
## 位置：整行**之下** `HINT_GAP` 像素，**右对齐**到整行的右边缘。
## 画在控件矩形之外是允许的（Control 默认不裁剪自己的绘制，见 `clip_contents`）。
func _draw_hint(k: float, row_height: float) -> void:
	if not _hint.is_visible():
		return
	var font := Fonts.regular()
	if font == null:
		return
	# ⚠ 显式标 `int`，并且**不要把局部变量叫 `size`** —— `Control.size` 是
	#   本控件自己的矩形，同名会把 `size.x` 解析成"数字的 x"（第 41 轮踩到过）。
	var text_size: int = HINT_FONT_SIZE if _screen_ui == null \
		else _screen_ui.font_size(HINT_FONT_SIZE)
	var baseline_y := row_height + HINT_GAP * k + font.get_ascent(text_size)
	var alpha := _hint.alpha()
	var fill := FadingMessage.COLOR_TEXT
	fill.a *= alpha
	var outline := FadingMessage.COLOR_OUTLINE
	outline.a *= alpha
	TextDraw.draw(self, font, _hint.text,
		TextDraw.baseline_right_aligned(font, _hint.text, size.x, baseline_y, text_size),
		text_size, fill, maxi(1, int(round(1.0 * k))), outline)


## 调试读数用：这一行的文本与屏幕位置
func describe() -> String:
	return "plant_food=%d text=%s pos=(%.0f,%.0f) selected=%s %s" % [
		_count, _label.text if _label != null else "?", position.x, position.y,
		"on" if selected else "off", _hint.describe()]
