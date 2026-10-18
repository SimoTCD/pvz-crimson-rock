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

## ── 局前模式（第 47 轮：选卡界面直接复用这一个 HUD）────────────
##
## 业主：*"选卡界面左上角的阳光显示……直接使用和实际进入关卡时的同一个卡槽和阳光
## （同一批节点、同一套外观/位置/行为）。"*
##
## 因此 HUD 多了一个**临时**的纵向滑动量：0 = 正式位置（战斗里恒为 0），
## 1 = 整屏之外（选卡面板入场 / 页签切换时逐项错峰滑入滑出）。
## ⚠ **正式位置算法一个字都没改**：它仍然是"可见矩形左上角 + `MARGIN`"，
##   滑动量只是在算完之后叠一个 y 偏移。
var _prebattle_slide: float = 0.0
## 局前模式下要不要收起那行**调试读数**（进度 / 速率 / 种子）。
##
## ⚠ 为什么必须收：选卡界面左侧只有屏宽的 15%（480 画布下 72 像素），而这一行读数
##   宽一百多像素，会横穿中间那一段的预览块。它本来就不是 HUD 的"正式外观"
##   （见本文件头：*"正式版本必须把这一块与调试按键一起删掉"*），因此局前模式不画它。
##   **玩家的 F2 开关没有被改写** —— 退出局前后一切照旧。
var _prebattle_compact: bool = false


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
	_numbers_label.visible = show_numbers and not _prebattle_compact
	add_child(_numbers_label)

	_layout()


func _process(_delta: float) -> void:
	if sun_energy == null or _count_label == null:
		return
	var count_text := tr(KEY_SUN) % sun_energy.sun
	if _count_label.text != count_text:
		_count_label.text = count_text
	# 局前模式会临时收起调试读数（见 `_prebattle_compact` 的说明）；`show_numbers` 本身不被改写
	var numbers_visible: bool = show_numbers and not _prebattle_compact
	if _numbers_label.visible != numbers_visible:
		_numbers_label.visible = numbers_visible
	if numbers_visible:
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
	#
	# ⚠ 第 47 轮：局前模式的滑动量只是**算完之后**叠的 y 偏移（`_prebattle_slide = 0`
	#   时与第 46 轮逐像素一致）—— 正式位置算法本身没有被改。
	var visible_rect := get_viewport().get_visible_rect()
	var slide_dy := _prebattle_slide * visible_rect.size.y
	position = Vector2(
		roundf(visible_rect.position.x + MARGIN * k),
		roundf(visible_rect.position.y + MARGIN * k + slide_dy))


## **局前模式的纵向滑动量**（0 = 正式位置，1 = 整屏之外；由演出层每厘秒推一格）
func set_prebattle_slide(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	# ⚠ 用**精确比较**而不是 `is_equal_approx`：后者对"接近 0 的残量"（约 1e-5）
	#   也判等，于是"收尾时设回 0"会被跳过，屏幕上就留下不到 1 像素但**确实存在**的偏移 ——
	#   而"战斗开始那一刻逐像素一致"这条不变量要求终点必须精确落地。
	if clamped == _prebattle_slide:
		return
	_prebattle_slide = clamped
	_layout()


func prebattle_slide() -> float:
	return _prebattle_slide


## **局前模式要不要收起调试读数那一行**（见 `_prebattle_compact` 的说明）。
func set_prebattle_compact(value: bool) -> void:
	if _prebattle_compact == value:
		return
	_prebattle_compact = value
	if _numbers_label != null:
		_numbers_label.visible = show_numbers and not _prebattle_compact
	_layout()
	queue_redraw()


## **退出局前模式**：回到正式战斗的缺省外观（可见、就位、调试读数照旧跟着 F2）。
func clear_prebattle() -> void:
	_prebattle_slide = 0.0
	_prebattle_compact = false
	if _numbers_label != null:
		_numbers_label.visible = show_numbers
	visible = true
	_layout()
	queue_redraw()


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
