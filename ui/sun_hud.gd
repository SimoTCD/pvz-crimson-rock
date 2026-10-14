extends Control

## 阳光 HUD：阳光数 + 进度条（调试期还显示内部数值）。
##
## ── 显示规则（4.1）──────────────────────────────────────────
##   sun           -> 显示具体数字（玩家实际用来种植的资源）
##   当前进度 / 进度上限 -> 成品中**不显示数字，只显示进度条**：
##                          空槽灰色、实槽黄色、有边框（已确认的外观规则）
##   本文件在调试期额外显示内部数值（进度 / 上限 / 速率 / 已产出次数 / 种子），
##   用 F2 开关。**正式版本必须把这一块与调试按键一起删掉。**
##
## ── 位置（临时）────────────────────────────────────────────
##   屏幕**左上角**（第 11 轮调整：调试读数已挪到右下角，左上角留给阳光与卡槽）。
##   14.1 第 1 项"各区域精确像素坐标（含 HUD）"尚未确定，因此仍是临时位置；
##   但**方位**已按设计确定：阳光在左上角，竖排卡槽在阳光**下方**、
##   横排卡槽在阳光**右方**（见 11.4）。
##   本控件挂在 ui/screen_ui_layer.gd 上，因此坐标 = 虚拟画布坐标，且悬浮于世界之上。
##
## ── 调试按键（本任务临时）──────────────────────────────────
##   F2   显示 / 隐藏阳光内部数值
##   Z    手动加进度（一次 +1 秒的自然增长量 = rate x 100 厘秒）
##   X    立即触发一次阳光（走真实流程，含重新摇上限）
##
## 实现约定：不使用 class_name，一律通过 preload 引用其他脚本。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 阳光数的显示文本的**国际化键**（11.1：代码里不得出现自然语言字面串）。
## 译文形如 "阳光 %d"，因此用 `%` 填入数量。
const KEY_SUN := "ui.hud.sun"

## 进度条外观（4.1：空槽灰色、实槽黄色、有边框）
const COLOR_SLOT_EMPTY := Color(0.30, 0.30, 0.34)
const COLOR_SLOT_FILL := Color(1.0, 0.85, 0.18)
const COLOR_FRAME := Color(0.92, 0.92, 0.92)

## 进度条尺寸（虚拟像素）
const BAR_SIZE := Vector2(72.0, 7.0)
## 距屏幕边缘的边距（虚拟像素）
const MARGIN := 4.0
## 行间距（虚拟像素）
const GAP := 1.0

## 阳光系统（core/sun_energy.gd），由 Battle 注入
var sun_energy = null

## 是否显示内部数值（调试期默认显示，符合"调试期具体数字和进度条都要显示"）
var show_numbers: bool = true

var _screen_ui = null
var _count_label: Label = null
var _numbers_label: Label = null
var _bar_pos := Vector2.ZERO


## 必须在 add_child() 之前调用（_ready() 里要用到 _screen_ui）。
func setup(energy, screen_ui_layer) -> void:
	sun_energy = energy
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_count_label = _screen_ui.make_label()
	_count_label.name = "SunCount"
	add_child(_count_label)

	_numbers_label = _screen_ui.make_label(ScreenUiLayer.FONT_SIZE_SMALL)
	_numbers_label.name = "SunNumbers"
	_numbers_label.visible = show_numbers
	add_child(_numbers_label)

	_layout()


func _process(_delta: float) -> void:
	if sun_energy == null or _count_label == null:
		return
	var count_text := tr(KEY_SUN) % sun_energy.sun
	if _count_label.text != count_text:
		_count_label.text = count_text
	if show_numbers:
		var numbers_text := "进度 %d/%d  速率 +%d/厘秒  已产出 %d  种子 %d" % [
			sun_energy.progress, sun_energy.progress_max,
			sun_energy.rate, sun_energy.produced, sun_energy.random_seed,
		]
		if _numbers_label.text != numbers_text:
			_numbers_label.text = numbers_text
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# 布局（屏幕左下角，随可见虚拟范围变化）
# ---------------------------------------------------------------------------

func _layout() -> void:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var count_h := _count_label.get_minimum_size().y
	_bar_pos = Vector2(0.0, roundf(count_h + GAP * k))
	var total_h := _bar_pos.y + BAR_SIZE.y * k
	var total_w := maxf(BAR_SIZE.x * k, _count_label.get_minimum_size().x)
	if _numbers_label.visible:
		_numbers_label.position = Vector2(0.0, roundf(total_h + GAP * k))
		total_h = _numbers_label.position.y + _numbers_label.get_minimum_size().y
		total_w = maxf(total_w, _numbers_label.get_minimum_size().x)
	size = Vector2(roundf(total_w), roundf(total_h))

	# 位置：屏幕**左上角**。可见虚拟范围会随窗口比例与基准分辨率变化
	#（甚至可能出现负的原点），所以取"可见矩形的左上角 + 边距"，不写死坐标。
	# 绘制位置取整，保证像素完美（见 scenes/main.gd 的说明）。
	var visible_rect := get_viewport().get_visible_rect()
	position = Vector2(
		roundf(visible_rect.position.x + MARGIN * k),
		roundf(visible_rect.position.y + MARGIN * k))


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()
	queue_redraw()


func _draw() -> void:
	if sun_energy == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var rect := Rect2(_bar_pos, BAR_SIZE * k)
	# 空槽（灰色）
	draw_rect(rect, COLOR_SLOT_EMPTY, true)
	# 实槽（黄色）：从左边按比例填充
	var filled := floorf(BAR_SIZE.x * k * sun_energy.progress_ratio())
	if filled > 0.0:
		draw_rect(Rect2(_bar_pos, Vector2(filled, BAR_SIZE.y * k)), COLOR_SLOT_FILL, true)
	# 边框
	draw_rect(rect, COLOR_FRAME, false, maxf(1.0, k))


# ---------------------------------------------------------------------------
# 调试按键（临时）
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if sun_energy == null:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	match key_event.physical_keycode:
		KEY_F2:
			show_numbers = not show_numbers
			_numbers_label.visible = show_numbers
			get_viewport().set_input_as_handled()
		KEY_Z:
			# 一次加"1 秒的自然增长量"：速率 4/厘秒 -> +400
			sun_energy.debug_add_progress(maxi(1, sun_energy.rate) * 100)
			get_viewport().set_input_as_handled()
		KEY_X:
			sun_energy.debug_trigger_sun()
			get_viewport().set_input_as_handled()
