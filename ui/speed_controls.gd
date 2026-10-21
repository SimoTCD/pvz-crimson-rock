extends Control

## **屏幕右上角的三个按钮：慢动作 / 加速 / 暂停**（第 31 轮新增）。
##
## ── 业主的规格（原文要点）────────────────────────────────────
##   * *"屏幕右上角有 3 个按钮，从左到右依次是慢动作、加速和暂停"*；
##   * 慢动作（`S`）：游戏以 **0.1 倍速**进行，**玩家依然可以正常操作**；
##   * 加速（`V`）：游戏以 **n 倍速**进行（n 是设置项，缺省 **1.75**），玩家依然可以正常操作；
##   * **慢动作优先级高于加速**：开着慢动作时加速不生效；关掉慢动作后加速照常生效
##     （"开启慢动作不会导致加速自动被关闭"）；
##   * 暂停（`ESC` 或空格）：整个游戏暂停，玩家不能操作，弹出一个界面。
##
## ── 三个按钮长什么样 ────────────────────────────────────────
##   占位阶段不引入美术（12.6），因此三个按钮都是**带描边的方块 + 一个字符**：
##   `«`（慢动作）、`»`（加速）、`||`（暂停）。**点亮 = 该功能正在生效**。
##
##   ⚠ "按下"与"生效"是两回事，本类把两者**分开显示**：
##     加速按钮的"按下"状态会一直亮，但在慢动作生效期间**加速并没有真的生效** ——
##     这时加速按钮用**暗色**表示"按下了但被慢动作压住"。这样玩家一眼能看懂
##     业主定下的优先级规则（否则他会以为"我按了加速怎么还是慢的"）。
##
## 实现约定：不使用 class_name，一律通过
##   const SpeedControls = preload("res://ui/speed_controls.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const Fonts = preload("res://core/fonts.gd")
## 第 59 轮：按键提示（慢动作 = S / 倍速 = V）
const KeyHints = preload("res://core/key_hints.gd")

## 按钮被点击 / 快捷键被按下时发出（参数：`ACTION_*`）
signal action_requested(action: StringName)

const ACTION_SLOW := &"slow"
const ACTION_FAST := &"fast"
const ACTION_PAUSE := &"pause"

## ── 布局（虚拟像素）──────────────────────────────────────────
##
## ⚠ 这一排按钮就是 `ui/plant_food_hud.gd` 里 `TOP_RESERVED_PX` 预留出来的那块区域：
##   叶绿素计数从这块区域**之下**开始排，两者不会打架。
const BUTTON_SIZE := Vector2(18.0, 18.0)
const BUTTON_GAP := 4.0
const MARGIN := 8.0
## 距屏幕上边缘（= 预留区的顶端）
const TOP := 8.0

## ── 颜色 ────────────────────────────────────────────────────
## 未按下的底色 / 按下的底色 / 按下了但"被更高优先级压住"的底色
const COLOR_IDLE := Color(0.20, 0.22, 0.26, 0.85)
const COLOR_ACTIVE := Color(0.95, 0.78, 0.20, 0.95)
const COLOR_SUPPRESSED := Color(0.52, 0.44, 0.16, 0.85)
## 描边（12.6：占位图形一律加深色描边）
const COLOR_OUTLINE := Color(0.04, 0.07, 0.04, 0.95)
const COLOR_GLYPH := Color(1, 1, 1, 1)

var _screen_ui = null
## 三个按钮的矩形（屏幕/虚拟画布坐标）
var _rects: Array[Rect2] = []
## 是否按下
var slow_pressed: bool = false
var fast_pressed: bool = false
## 当前是否**真的**在生效（由 Battle 告诉它，因为它才知道优先级）
var slow_effective: bool = false
var fast_effective: bool = false
## 暂停中（暂停时三个按钮都不响应，且整体压暗）
var suspended: bool = false
## **精简模式**（第 42 轮）：只显示"暂停"那一个按钮。
##
## ── 什么时候用 ──────────────────────────────────────────────
##   关卡开始之前的演出与选卡界面里，业主的要求是
##   *"整个画面的所有按钮（暂停按钮和查看草坪按钮除外）全部也暂时消失"*。
##   因此那一整段期间**慢动作与加速都要收起来**，而暂停必须留着。
##
##   ⚠ 它只改"画几个 / 点哪几个"：`_rects` 仍然照常算三个按钮的矩形，
##     于是退出精简模式时位置与之前完全一致（不需要额外的重排逻辑）。
var compact: bool = false


## 必须在 add_child() 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	# 它自己画（三个小方块），文字用 Label 会多三个节点、还要处理居中，
	# 而这里的"字形"只是几个符号，直接 `draw_string` 更省。
	z_index = 10
	_layout()
	# ⚠ 第 40 轮：可见虚拟范围一变就要重贴右边缘。屏幕 UI 层已经会广播
	#   `on_gui_scale_changed()`，这里再接一道 `size_changed` 是为了"单独实例化本控件"
	#   （无头自测）时也正确 —— 业主报的"右上角按钮跑到屏幕外"就是漏了这件事。
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	if _screen_ui == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var button_size := BUTTON_SIZE * k
	var gap := BUTTON_GAP * k
	_rects.clear()
	# 从右往左排（暂停在最右），保证不管几个按钮都贴住右边缘
	var total_width := button_size.x * 3.0 + gap * 2.0
	var left := roundf(visible_rect.end.x - MARGIN * k - total_width)
	for index in 3:
		_rects.append(Rect2(
			Vector2(roundf(left + index * (button_size.x + gap)), TOP * k),
			button_size))
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


## 由 Battle 每次倍率变化时调用（它才知道优先级规则）
func set_effective(slow: bool, fast: bool) -> void:
	slow_effective = slow
	fast_effective = fast
	queue_redraw()


## 暂停 / 恢复游戏的界面态（暂停时按钮不响应）
func set_suspended(value: bool) -> void:
	suspended = value
	queue_redraw()


## **精简模式**（第 42 轮）：只留"暂停"那一个按钮（见 `compact` 的说明）。
func set_compact(value: bool) -> void:
	if compact == value:
		return
	compact = value
	queue_redraw()


## 鼠标点击：命中哪个按钮就发哪个动作。返回是否吃掉了这次点击。
func handle_click(global_pos: Vector2) -> bool:
	if suspended:
		return false
	for index in _rects.size():
		if index < _first_visible_index():
			continue
		if _rects[index].has_point(global_pos):
			match index:
				0:
					action_requested.emit(ACTION_SLOW)
				1:
					action_requested.emit(ACTION_FAST)
				2:
					action_requested.emit(ACTION_PAUSE)
			return true
	return false


## 第一个**可见**按钮的下标（精简模式 = 2，也就是只有暂停）
func _first_visible_index() -> int:
	return 2 if compact else 0


## **暂停那一个按钮的矩形**（屏幕/虚拟画布坐标）。
##
## ── 为什么要有这个入口（第 43 轮续）────────────────────────────
##   业主：*"预览战场按钮被丢掉了。请在暂停按钮左侧加上预览战场按钮。"*
##   那个按钮**不属于本类**（它管的是"关卡开始之前的流程"，见
##   `gameplay/battle/level_intro.gd`），但它必须**贴着暂停按钮左边**，
##   而"暂停按钮在哪"这件事只有本类知道。因此这里只回答"它在哪"，
##   位置算式仍然只有一份（`_layout()`）。
func pause_rect() -> Rect2:
	if _rects.size() < 3:
		return Rect2()
	return _rects[2]


## 窗口比例变化后重新贴右边缘
func refresh_layout() -> void:
	_layout()


func _draw() -> void:
	if _rects.size() <= _first_visible_index():
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var font := Fonts.black()
	# 字号也走 GUI 缩放（第 39 轮：按钮变大，里面的符号要一起变大）
	var font_size: int = 7 if _screen_ui == null else _screen_ui.font_size(7)
	var glyphs := ["«", "»", "||"]
	var first := _first_visible_index()
	for index in _rects.size():
		if index < first:
			continue
		var rect := _rects[index]
		var fill := COLOR_IDLE
		var pressed := (index == 0 && slow_pressed) || (index == 1 && fast_pressed)
		var effective := (index == 0 && slow_effective) || (index == 1 && fast_effective)
		if pressed:
			fill = COLOR_ACTIVE if effective else COLOR_SUPPRESSED
		if suspended:
			fill = Color(fill.r, fill.g, fill.b, fill.a * 0.45)
		# 描边画在内侧（与占位图形同一套做法，尺寸不会被撑大）
		draw_rect(rect, COLOR_OUTLINE, true)
		var inner := rect.grow(-1.0 * k)
		if inner.size.x > 0.0 && inner.size.y > 0.0:
			draw_rect(inner, fill, true)
		# 字形居中（按墨迹居中，与工程其它文字同一套，见 core/text_metrics.gd 的原则）
		var text_size := font.get_string_size(
			glyphs[index], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pos := Vector2(
			roundf(rect.position.x + (rect.size.x - text_size.x) * 0.5),
			roundf(rect.position.y + (rect.size.y + text_size.y * 0.5) * 0.5))
		draw_string_outline(font, pos, glyphs[index],
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(1, int(round(k))), COLOR_OUTLINE)
		draw_string(font, pos, glyphs[index],
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_GLYPH)
		# ⚠ 第 59 轮：**按键提示**画在按钮的**右下角**（业主要求）。
		#   慢动作 = `S`、倍速 = `V`、暂停 = 无提示（业主要求里只提了前两个）。
		#   ⚠ 两者**共用一个字号常量**（业主要求"慢动作和倍速按钮的按键提示的字号共用一个常量"）。
		var key_text := ""
		if index == 0:
			key_text = KeyHints.SLOW_KEY
		elif index == 1:
			key_text = KeyHints.FAST_KEY
		if key_text != "":
			var hint_size: int = KeyHints.SIZE_SPEED if _screen_ui == null \
				else _screen_ui.font_size(KeyHints.SIZE_SPEED)
			KeyHints.draw_hint(self, null, key_text, rect, KeyHints.ALIGN_BOTTOM_RIGHT,
				hint_size, k, Vector2(0.0, 0.0))


## 调试读数
func describe() -> String:
	return "speed controls: slow=%s/%s fast=%s/%s" % [
		_on_off(slow_pressed), _on_off(slow_effective),
		_on_off(fast_pressed), _on_off(fast_effective)]


func _on_off(value: bool) -> String:
	return "on" if value else "off"
