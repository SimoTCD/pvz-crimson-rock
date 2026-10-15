extends Node

## **大字号演出文字**（第 29 轮新增）：所有"屏幕正中弹出一句话"的动画共用这套外观。
##
## ── 业主的规格（第 29 轮）────────────────────────────────────
##   *"对于这两个动画都：放大他们的文字字号、使用 black 字重、文本颜色使用纯红色、
##   文本的外描边变得更粗"*
##
##   落到代码里就是下面四个 `FONT_*` / `COLOR_*` / `OUTLINE_*` 常量 ——
##   两个动画（开局 READY/SET/PLANT 与旗帜波预警）都从**本文件**读它们，
##   因此"想再调一次外观"只需要改这一个文件（详见 `docs/STYLE_GUIDE.md`）。
##
## ── 为什么单独一个文件 ──────────────────────────────────────
##   两个动画的**时间轴与运镜完全不同**（一个是硬切、一个是飞入飞出），
##   但**外观**（字重/颜色/描边/尺寸档）必须完全一致，否则两种"大字号演出"
##   在同一个屏幕上会像两个游戏。因此把外观与"造标签"这一步收在这里，
##   把时间轴留给各自的调用方。
##
## ── 用法 ────────────────────────────────────────────────────
##   由调用方（`gameplay/battle/ready_set_plant.gd` / `ui/wave_banner.gd`）
##   先 `setup(screen_ui_layer)`，再 `make_text()` 造标签，
##   然后用 `center_position_for()` 算居中位置、用 `apply_style()` 上色。
##
## 实现约定：不使用 class_name，一律通过
##   const BigTextBanner = preload("res://ui/big_text_banner.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

# ---------------------------------------------------------------------------
# 外观（⭐ 业主想自己调"字体 / 字号 / 字重 / 颜色 / 描边"就改这一段）
# ---------------------------------------------------------------------------

## 正文档字号（"尺寸档 0"）：虚拟画布像素。
##
## ⚠ 这个数不是屏幕像素：文字画在虚拟画布坐标系里，最终屏幕大小
##   = 本值 × 世界放大倍数（4 倍时 16 -> 屏幕 64 像素）。见 1.8 / 16.4。
const FONT_SIZE_NORMAL := 16

## 加大档字号（"尺寸档 1"）：给 READY... SET... PLANT! 里的 **PLANT!** 用
## （业主："ready 和 set 的字号一样，plant 的字号更大一些"）。
const FONT_SIZE_LARGE := 24

## 字重：业主指定的 **black（900）**。
##
## 可换的值见 `core/fonts.gd` 的 `WEIGHT_*`：
##   300 细 / 400 常规 / 500 中黑 / 600 半粗 / 700 粗 / 900 极粗。
## 也可以直接写 100~900 的任意数（可变字体会挑最接近的字面）。
const FONT_WEIGHT := Fonts.WEIGHT_BLACK

## **字体样式**：业主指定的 **terror**（恐怖风）。
##
## 样式只回答"用哪些字体家族"，家族链定义在 `core/fonts.gd` 的 `FAMILIES`；
## 这里只写**用哪一个**（想换成别的样式就改这一行）。
const FONT_STYLE := Fonts.STYLE_TERROR

## 文本颜色：业主指定的**纯红**。
const COLOR_TEXT := Color(1, 0, 0, 1)

## 文本的**外描边**颜色（纯黑，与纯红对比最强）。
const COLOR_OUTLINE := Color(0, 0, 0, 1)

## **外描边宽度**（像素）。业主："外描边变得更粗"。
##
## 它按"尺寸档"给两个值：大字号需要更粗的描边才能保持同样的观感比例。
## 想更粗 / 更细就改这两个数（0 = 不要描边）。
const OUTLINE_WIDTH_NORMAL := 2
const OUTLINE_WIDTH_LARGE := 3

## 演出标签的**设计**高度（虚拟像素，100% 时）。它只用来算"纵向居中"，
## 因此不必等于字号 —— 但必须跟着 GUI 缩放走（见 `center_position_for()`）。
const LABEL_HEIGHT := 40.0


## 取某个尺寸档的字号（`tier` = 0 正文 / 1 加大）
static func font_size_for(tier: int) -> int:
	return FONT_SIZE_LARGE if tier > 0 else FONT_SIZE_NORMAL


## 取某个尺寸档的描边宽度
static func outline_width_for(tier: int) -> int:
	return OUTLINE_WIDTH_LARGE if tier > 0 else OUTLINE_WIDTH_NORMAL


# ---------------------------------------------------------------------------
# 造标签
# ---------------------------------------------------------------------------

var _screen_ui = null


## 由调用方在 `_ready()` 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


## 造一个"大字号演出"标签（**已经把外观全部配好**，调用方只需管文本与位置）。
##
## `tier`：0 = 正文档、1 = 加大档（只有 PLANT! 用）。
##
## ⚠ 本函数**不走** `ScreenUiLayer.make_label()`：那个入口把字号换算成
##   "基准字号 × gui_scale"、颜色固定白、描边按字号自动算 —— 与本处的
##   "纯红 + black + 粗描边"规格相冲。这里显式配一遍，业主调参时只看本文件。
##
## ⚠ 但它**必须**写两个 meta（`base_font_size` / `base_outline_size`）：
##   第 39 轮起 `set_gui_scale()` 会递归刷新**所有** Label 的字号，没有 meta 的
##   会被刷回正文 8 号 —— 症状是"改一下用户界面缩放，READY/PLANT! 就变小了"。
func make_text(tier: int = 0) -> Label:
	var design_size := font_size_for(tier)
	var design_outline := outline_width_for(tier)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Fonts.of_style(FONT_STYLE, FONT_WEIGHT))
	label.set_meta("base_font_size", design_size)
	label.set_meta("base_outline_size", design_outline)
	label.add_theme_font_size_override("font_size", _scaled(design_size))
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_OUTLINE)
	label.add_theme_constant_override("outline_size", _scaled(design_outline))
	label.visible = false
	if _screen_ui != null:
		_screen_ui.add_child(label)
	return label


## 设计像素 -> 画布像素（`_screen_ui` 为 null 时不缩放）
func _scaled(value: int) -> int:
	if _screen_ui == null:
		return value
	# ⚠ 走 `font_size()` 而不是自己乘：字号必须是整数，而且它已经是
	#   "设计值 × gui_scale" 的唯一实现（见 ui/screen_ui_layer.gd）
	return maxi(1, _screen_ui.font_size(value))


## 把标签摆到画面正中的 `offset_y` 处。
##
## 位置**每帧重算**（可见虚拟范围会随窗口比例变化，见 1.2 的 `expand`），
## 因此窗口一改大小、文字仍然居中。
##
## `width_ratio` = 标签宽度占可见宽度的比例（居中用，越大越不怕长文本换行）。
func center_position_for(label: Label, offset_y: float = 0.0,
		width_ratio: float = 0.9) -> Vector2:
	if label == null:
		return Vector2.ZERO
	var visible_rect := get_viewport().get_visible_rect()
	# 标签高度也要跟着 GUI 缩放走（它决定纵向居中），见 ScreenUiLayer.scale_of()
	var size := Vector2(visible_rect.size.x * width_ratio,
		LABEL_HEIGHT * ScreenUiLayer.scale_of(_screen_ui))
	label.size = size
	return Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - size.x) * 0.5),
		roundf(visible_rect.position.y + (visible_rect.size.y - size.y) * 0.5 + offset_y))


## 把标签摆到"画面正中的基础上再平移 `dx`"的位置（横幅飞入飞出用）。
func centered_position_with_dx(label: Label, dx: float, offset_y: float = 0.0,
		width_ratio: float = 0.9) -> Vector2:
	var base := center_position_for(label, offset_y, width_ratio)
	return Vector2(roundf(base.x + dx), base.y)


## 从屏幕**左边缘之外**进入的起点 dx（相对居中位置）
func offscreen_left_dx(label: Label) -> float:
	if label == null:
		return 0.0
	var visible_rect := get_viewport().get_visible_rect()
	var center := visible_rect.position.x + visible_rect.size.x * 0.5
	# 标签左边缘落到可见区左边缘之外
	return -(center - visible_rect.position.x) - label.size.x * 0.5


## 飞出屏幕**右边缘之外**的终点 dx（相对居中位置）
func offscreen_right_dx(label: Label) -> float:
	if label == null:
		return 0.0
	var visible_rect := get_viewport().get_visible_rect()
	var center := visible_rect.position.x + visible_rect.size.x * 0.5
	return (visible_rect.end.x - center) + label.size.x * 0.5


## 由 Battle 在缩放变化时调用（本类目前不改字号，保留它是为了让
## "将来想按屏幕大小再缩一档"时有唯一入口）。
func set_zoom(_world_zoom: float) -> void:
	pass
