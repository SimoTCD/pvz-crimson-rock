extends Control

## **关卡内提示**（第 60 轮新增，路线图 B2 的显示部分）。
##
## ── 业主第 60 轮的规格（原文要点）────────────────────────────
##   * 一个**不透明度 50% 的纯黑色长条形矩形**画在屏幕上（UI 层，纯代码绘制，
##     不需要美术素材），**宽度总是覆盖整个屏幕**，位置**尽量靠下、不遮挡画面**；
##   * 矩形上打印**完全不透明、居中对齐**的文字：**burbank big 样式**、
##     **纯黑色外描边**、文本颜色 **`#f4e4b4`**；
##   * 支持**多行文字**（`\n` 手动换行 + 自动换行）；
##   * 可指定文字**闪烁**：颜色在基础色与**纯白**之间**匀速均匀呼吸渐变**，
##     周期 **150 厘秒**；**缺省不闪烁**；
##   * 有**持续时间**与**提前消失条件**；缺省持续时间 **500 厘秒**（5 秒），
##     缺省提前消失条件 **false**；
##   * **同一时间只能显示一条提示**，新提示**直接完全取代**旧提示；
##   * 关卡内现有的所有提示（`ui/seed_pack.gd` 的"为什么不能种"、
##     `ui/plant_food_hud.gd` 的"没有叶绿素"）**全部换成这个样式**；
##   * 且这些提示在以下时机消失：玩家的"手"选取任何可用物（植物卡 / 铲子 /
##     叶绿素）、种植植物、给植物应用叶绿素、铲除植物。
##
## ── "提前消失条件"是什么 ────────────────────────────────────
##   它是一个**按条设置的开关**（`show_tip()` 的 `dismiss_early` 参数）：
##     * `false`（缺省）—— 这条提示只认自己的持续时间，外面发生什么都不提前收；
##     * `true`          —— 上面列出的那些时机一到就消失（由 `Battle` 调
##       `request_dismiss()`，见 `gameplay/battle/battle.gd` 的四个接线点）。
##   于是"什么时候必须收"是**数据（每条提示自己声明）**，不是全局猜的。
##
## ── 为什么时间走 `_process`（真实时间）而不是 `_tick_cs`（游戏时间）──
##   与 `core/fading_message.gd` 同一条理由：提示属于**界面**，暂停 / 慢动作时
##   它照样到点消失（暂停界面一开，底下的提示不该一直亮着）。
##
## ── 尺寸与位置（设计像素，业主可自行调整的都在常量注释里标了"可调"）────
##   高度 = 文字块总高度 + 上 `PAD_TOP` + 下 `PAD_BOTTOM`；位置贴屏幕底边缘之上
##   `BOTTOM_MARGIN`。
##   业主原话："矩形的高度是可变的（具体数值为：文字的总高度，外加上下各若干个
##   实际像素。具体由你暂定一个你认为合适的数值，如果我认为不合适我之后会自己
##   手动调整；你写好注释即可）"。
## ⚠ **第 62 轮**：上下两边距**分离可调**（业主要求"文本顶部到提示框最上方和
##   文本底部到提示框最下方的距离应当分离可调，而不应当是共用同一个常量作为
##   距离"）—— 于是文字按 `PAD_TOP` 从顶边往下排，**不再垂直居中**。
##
## 实现约定：不使用 class_name，一律通过
##   const LevelTip = preload("res://ui/level_tip.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）：换行、行距、按墨迹居中都在它里面
const TextDraw = preload("res://core/text_draw.gd")
## GUI 缩放的唯一入口（第 39 轮：几何量也要跟着它走）
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 底条的颜色：**纯黑 50% 不透明度**（业主指定）
const COLOR_BAR := Color(0, 0, 0, 0.5)
## 文本颜色（业主指定 `#f4e4b4`）
const COLOR_TEXT := Color("#f4e4b4")
## 外描边颜色：**纯黑**（业主指定"纯黑色外描边"）
const COLOR_OUTLINE := Color(0, 0, 0, 1)
## 闪烁时的目标颜色：**纯白**（业主："颜色在基础色与纯白之间……呼吸渐变"）
const COLOR_FLICKER := Color(1, 1, 1, 1)

## 字号（设计像素）。**可调**：业主没指定字号，取"比正文大一号"的 7 ——
## 底条是整屏宽的，字号太小会显得空。（卡牌上的植物名也是 6 号 burbank big 粗体）
const FONT_SIZE := 16
## 外描边宽度（设计像素）。与卡牌上的"剩余冷却秒数"同一套口径（`OUTLINE = 2`）。
## **可调**
const OUTLINE := 4
## 文字块**上方**留多少（设计像素）—— 文本顶部到提示框最上方的距离。
## **可调**（第 62 轮起与下边距分离）
const PAD_TOP := 4.0
## 文字块**下方**留多少（设计像素）—— 文本底部到提示框最下方的距离。
## **可调**（第 62 轮起与上边距分离）
const PAD_BOTTOM := 8.0
## 文字区距屏幕**左右**边缘的距离（设计像素）：自动换行的最大宽度由它算出来。
## **可调**
const SIDE_MARGIN := 16.0
## 底条距屏幕**底**边缘的距离（设计像素）—— "尽量靠下"。
## **可调**（再小就贴到屏幕外面去了）
const BOTTOM_MARGIN := 8.0

## **缺省持续时间**（厘秒）：业主指定 500 厘秒 = 5 秒
const DEFAULT_DURATION_CS := 500.0
## **闪烁周期**（厘秒）：业主指定 150 厘秒。一个周期里
## "基础色 -> 白 -> 基础色" 走完（匀速、均匀，见 `_text_color()`）。
const FLICKER_CYCLE_CS := 150.0

## 屏幕 UI 层（注入；为 null 时按 100% 缩放画，无头自测可以直接实例化）
var _screen_ui = null

## 当前提示的文本（空串 = 没有提示）
var _text := ""
## 已经显示了多久（厘秒，浮点；理由同 `core/fading_message.gd`）
var _age_cs := 0.0
## 这一条的持续时间（厘秒）
var _duration_cs := DEFAULT_DURATION_CS
## 这一条要闪烁吗
var _flicker := false
## 这一条允许被外面提前收掉吗（见文件头"提前消失条件"）
var _dismiss_early := false
## 当前文字块的总高度（设计像素；`_layout()` 算，`_draw()` 按 `PAD_TOP` 定位文字）
var _text_height := 0.0


## 必须在 add_child() 之前调用。
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	# 提示不是交互元素：点击要能穿过去（底条会盖住右下角的铲子按钮，
	# 见 `ui/shovel_button.gd` 的 `MARGIN`）
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 可见虚拟范围一变就要重新贴底边（第 40 轮起所有屏幕 UI 组件同一条理由）
	get_viewport().size_changed.connect(_layout)
	_layout()


## **显示一条提示**（新提示直接完全取代旧提示，重新计时）。
##
## `duration_cs` 缺省 500 厘秒；`flicker` 缺省不闪；`dismiss_early` 缺省 false
## （详见文件头）。传空串等价于 `clear()`。
func show_tip(text: String, duration_cs: float = DEFAULT_DURATION_CS, flicker: bool = false,
		dismiss_early: bool = false) -> void:
	if text == "":
		clear()
		return
	_text = text
	_age_cs = 0.0
	_duration_cs = maxf(1.0, duration_cs)
	_flicker = flicker
	_dismiss_early = dismiss_early
	# 行数可能变（-> 底条高度变），因此重新排版
	_layout()
	queue_redraw()


## 立刻清掉（不等持续时间走完）。
func clear() -> void:
	if _text == "" and _age_cs == 0.0:
		return
	_text = ""
	_age_cs = 0.0
	_flicker = false
	_dismiss_early = false
	queue_redraw()


## **外面请求"提前消失"**（由 `Battle` 在四个时机调，见文件头）。
##
## 只对**声明了 `dismiss_early`** 的那一条生效；没声明的一句不动
## （它有自己的持续时间，业主的规格是"缺省提前消失条件 false"）。
func request_dismiss() -> void:
	if _text != "" and _dismiss_early:
		clear()


func is_showing() -> bool:
	return _text != ""


## 当前文本（自测 / 调试读数用）
func text() -> String:
	return _text


## 已经显示了多久（厘秒；自测用）
func age_cs() -> float:
	return _age_cs


## 当前这一条的持续时间（厘秒；自测用）
func duration_cs() -> float:
	return _duration_cs


## 当前这一条允不允许被提前收掉（自测用）
func dismisses_early() -> bool:
	return _dismiss_early


## 当前这一条在闪烁吗（自测用）
func flickering() -> bool:
	return _flicker and _text != ""


func _process(delta: float) -> void:
	if _text == "":
		return
	# delta 秒 -> 厘秒（与 `core/fading_message.gd` 同一个换算）
	_age_cs += delta * 100.0
	if _age_cs >= _duration_cs:
		clear()
		return
	# 只有闪烁需要每帧重画（不闪的文字画一次就够，稳态下零开销）
	if _flicker:
		queue_redraw()


# ---------------------------------------------------------------------------
# 布局
# ---------------------------------------------------------------------------

## 字号（画布像素）：走 `font_size()` 这一唯一换算
func _font_size() -> int:
	return FONT_SIZE if _screen_ui == null else _screen_ui.font_size(FONT_SIZE)


## 自动换行的最大宽度（画布像素）
func _max_text_width() -> float:
	return maxf(1.0, size.x - 2.0 * ScreenUiLayer.scale_of(_screen_ui) * SIDE_MARGIN)


## 重新算底条的位置与高度（可见范围变化 / GUI 缩放变化 / 换了一条提示都要调）。
func _layout() -> void:
	if not is_inside_tree():
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	var font_size := _font_size()
	var text_height := 0.0
	if _text != "" and font != null:
		var lines := TextDraw.wrap_lines(font, _text, font_size, _max_text_width())
		text_height = TextDraw.block_height(font_size, lines.size())
	# 第 62 轮：上 `PAD_TOP` / 下 `PAD_BOTTOM` 分离可调（不再共用同一个常量）
	var height := text_height + (PAD_TOP + PAD_BOTTOM) * k
	# 记下来给 `_draw()` 按顶边距定位文字用（上下边距不等时不能"居中"）
	_text_height = text_height
	# 宽度总是覆盖整个屏幕（取可见虚拟范围的宽度）
	position = Vector2(visible_rect.position.x,
		roundf(visible_rect.end.y - height - BOTTOM_MARGIN * k))
	size = Vector2(visible_rect.size.x, roundf(height))
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _text == "":
		return
	# 1) 黑色 50% 底条（整条就是一个矩形，铺满本控件的矩形）
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BAR, true)
	# 2) 文字：完全不透明、居中对齐、多行（换行与行距都在 TextDraw 里）
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	# 文字块按 `PAD_TOP` 从顶边往下排（第 62 轮：上下边距分离后不再垂直居中，
	# 否则实际顶距会随边距差漂移）
	var text_center := Vector2(size.x * 0.5, PAD_TOP * k + _text_height * 0.5)
	TextDraw.draw_block_centered(self, font, _text, text_center, _font_size(),
		_text_color(), _max_text_width(),
		maxi(1, int(round(OUTLINE * k))), COLOR_OUTLINE)


## **这一帧文本画什么颜色**：缺省 = 基础色；闪烁时在基础色与纯白之间
## 走**匀速均匀的三角波**（一个 150 厘秒周期里"基础 -> 白 -> 基础"）。
func _text_color() -> Color:
	if not _flicker:
		return COLOR_TEXT
	var phase := fmod(_age_cs, FLICKER_CYCLE_CS) / FLICKER_CYCLE_CS
	var t: float = phase * 2.0 if phase < 0.5 else 2.0 - phase * 2.0
	return COLOR_TEXT.lerp(COLOR_FLICKER, t)


## 调试读数
func describe() -> String:
	return "tip=%s age=%.0f/%.0fcs flicker=%s early=%s" % [
		_text, _age_cs, _duration_cs, str(_flicker), str(_dismiss_early)]
