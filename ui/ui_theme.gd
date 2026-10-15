extends RefCounted

## **给内置控件用的主题**（第 33 轮新增）。
##
## ── 为什么突然用"内置控件"────────────────────────────────────
##   本工程到第 32 轮为止所有界面都是**手绘**的（`_draw()` + 自己判命中）。
##   那套做法对"几个按钮 + 一行文字"非常好，但常规设置里要**滑块（0~100 任意整数）、
##   下拉框、开关、文本输入** —— 手绘这些不但代码量大，而且键盘/鼠标行为、焦点、
##   无障碍细节全都要自己写一遍，属于"重复造轮子"。
##
##   因此第 33 轮的分工是：
##     * **面板与背景**仍然手绘（`ui/settings_panel.gd` 自己画底板与分隔线）；
##     * **控件本体**用引擎的 `HSlider` / `OptionButton` / `CheckBox` / `LineEdit` / `Button`。
##
##   ⚠ 代价与对策：内置控件默认是引擎灰色皮肤，与本工程的深色配色不一致 ——
##   因此这里**在代码里造一个 `Theme`**，把配色、圆角、字号都改成本工程那一套。
##   好处是"改皮肤只改这一个文件"，而且**不需要美术资源**（12.6 的占位阶段要求）。
##
## ── 字号与世界倍率的关系（重要）──────────────────────────────
##   屏幕 UI 层画在**虚拟画布坐标**里，因此字号在屏幕上要乘世界倍数。
##   `core/game_settings.gd` 的"界面缩放"（百分比）作用在**基准字号**上：
##   本文件给出的字号已经是"基准字号 × 界面缩放"，由调用方通过
##   `ui/screen_ui_layer.gd::font_size()` 算好传进来。
##
## 实现约定：不使用 class_name，一律通过
##   const UiTheme = preload("res://ui/ui_theme.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")

## ── 配色（与手绘的那套保持一致）────────────────────────────
## 面板底 / 描边
const COLOR_PANEL := Color(0.12, 0.14, 0.18, 0.97)
const COLOR_PANEL_BORDER := Color(0.04, 0.07, 0.04, 0.98)
## 普通按钮
const COLOR_BUTTON := Color(0.20, 0.22, 0.26, 0.95)
const COLOR_BUTTON_HOVER := Color(0.30, 0.33, 0.38, 0.95)
const COLOR_BUTTON_PRESSED := Color(0.44, 0.48, 0.53, 0.95)
const COLOR_BUTTON_DISABLED := Color(0.15, 0.16, 0.19, 0.70)
## 高亮（"这个按钮是主行动"）：与卡槽选中色、铲子选中色同一个色系
const COLOR_ACCENT := Color(1.0, 0.97, 0.55, 0.95)
const COLOR_ACCENT_HOVER := Color(1.0, 0.99, 0.72, 0.95)
## 文字
const COLOR_TEXT := Color(0.95, 0.96, 0.98, 1.0)
const COLOR_TEXT_DIM := Color(0.72, 0.75, 0.80, 1.0)
const COLOR_TEXT_DISABLED := Color(0.45, 0.47, 0.52, 1.0)
## 滑块的槽与滑块本身
##
## ⚠ 第 40 轮修的真问题（业主：*"设置中的滑块控件只显示了滑块，没有显示轨道。"*）：
##   槽原来的颜色是 `(0.07, 0.08, 0.10)`，而面板底色是 `(0.12, 0.14, 0.18)` ——
##   两者亮度只差 5%，在 480×270 的画布上**肉眼看不出来**（实机截图里"只有把手、没有轨道"）。
##   现在槽比面板**亮一档**并带描边，与非悬停按钮同色系。
const COLOR_SLIDER_BG := Color(0.26, 0.28, 0.33, 0.95)
const COLOR_SLIDER_FILL := Color(0.62, 1.0, 0.20, 0.95)

## 圆角半径（虚拟像素）
const CORNER := 2


## **造一个主题**。`font_size` 是"已经算好的画布字号"（见文件头）。
##
## `scale` = 当前的**用户界面缩放**倍率（第 39 轮新增）：圆角半径与样式盒的内边距
## 也要跟着放大 —— 否则按钮变大了、圆角还是 2 像素，观感会"糊在一起"。
##
## ⚠ 每次界面缩放变化都要重新造一个并赋给控件树 —— 主题对象是不可变的样式集合，
##   改字号最省事的做法就是重建（代价是几微秒，只在玩家改设置时发生）。
static func build(font_size: int = 8, scale: float = 1.0) -> Theme:
	var theme := Theme.new()
	var size := maxi(4, font_size)
	var k := maxf(0.01, scale)
	theme.default_font_size = size
	# ⚠ 必须**显式**给字体：本工程的语言字体链是 `core/fonts.gd` 在运行时
	#   `Fonts.setup()` 建出来的，内置控件如果只依赖引擎默认字体，
	#   中文可能落到 fallback 上去（字号/基线都不一样）。
	var font := Fonts.regular()
	if font != null:
		theme.default_font = font
	_build_label(theme, size)
	_build_button(theme, size, k)
	_build_check(theme, size, k)
	_build_slider(theme, size, k)
	_build_option(theme, size, k)
	_build_line_edit(theme, size, k)
	_build_panel(theme, k)
	return theme


static func _build_label(theme: Theme, size: int) -> void:
	theme.set_font_size("font_size", "Label", size)
	theme.set_color("font_color", "Label", COLOR_TEXT)
	theme.set_color("font_color", "Label", COLOR_TEXT)


static func _build_button(theme: Theme, size: int, k: float) -> void:
	theme.set_font_size("font_size", "Button", size)
	theme.set_color("font_color", "Button", COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", Color(1, 1, 1, 1))
	theme.set_color("font_pressed_color", "Button", Color(0.10, 0.09, 0.03, 1))
	theme.set_color("font_disabled_color", "Button", COLOR_TEXT_DISABLED)
	theme.set_stylebox("normal", "Button", _box(COLOR_BUTTON, k))
	theme.set_stylebox("hover", "Button", _box(COLOR_BUTTON_HOVER, k))
	theme.set_stylebox("pressed", "Button", _box(COLOR_BUTTON_PRESSED, k))
	theme.set_stylebox("disabled", "Button", _box(COLOR_BUTTON_DISABLED, k))
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), k))
	# "主行动"按钮用 `accent` 变体（`theme_type_variation`），例如"继续冒险"
	theme.set_type_variation("AccentButton", "Button")
	theme.set_color("font_color", "AccentButton", Color(0.06, 0.05, 0.02, 1))
	theme.set_color("font_hover_color", "AccentButton", Color(0.06, 0.05, 0.02, 1))
	theme.set_color("font_pressed_color", "AccentButton", Color(0.06, 0.05, 0.02, 1))
	theme.set_color("font_disabled_color", "AccentButton", COLOR_TEXT_DISABLED)
	theme.set_stylebox("normal", "AccentButton", _box(COLOR_ACCENT, k))
	theme.set_stylebox("hover", "AccentButton", _box(COLOR_ACCENT_HOVER, k))
	theme.set_stylebox("pressed", "AccentButton", _box(COLOR_ACCENT_HOVER, k))
	theme.set_stylebox("disabled", "AccentButton", _box(COLOR_BUTTON_DISABLED, k))
	theme.set_stylebox("focus", "AccentButton", _box(Color(0, 0, 0, 0), k))


static func _build_check(theme: Theme, size: int, k: float) -> void:
	theme.set_font_size("font_size", "CheckBox", size)
	theme.set_color("font_color", "CheckBox", COLOR_TEXT)
	theme.set_color("font_hover_color", "CheckBox", Color(1, 1, 1, 1))
	theme.set_color("font_disabled_color", "CheckBox", COLOR_TEXT_DISABLED)
	# 勾选框本体：用 1 像素描边 + 填充色画，与手绘那套一致
	theme.set_stylebox("normal", "CheckBox", _box(COLOR_SLIDER_BG, k))
	theme.set_stylebox("hover", "CheckBox", _box(COLOR_BUTTON_HOVER, k))
	theme.set_stylebox("pressed", "CheckBox", _box(COLOR_SLIDER_FILL, k))
	theme.set_stylebox("checked", "CheckBox", _box(COLOR_SLIDER_FILL, k))
	theme.set_stylebox("checked_hover", "CheckBox", _box(COLOR_ACCENT, k))
	theme.set_stylebox("focus", "CheckBox", _box(Color(0, 0, 0, 0), k))


static func _build_slider(theme: Theme, size: int, k: float) -> void:
	# 槽（轨道）
	#
	# ⚠⚠ 第 40 轮查明的**真正根因**（业主：*"滑块控件只显示了滑块，没有显示轨道。"*）：
	#   Godot 的 `Slider` 画轨道时用的高度是 **`stylebox->get_minimum_size().height`**，
	#   而 `StyleBoxFlat.get_minimum_size()` 就是上下 **content margin 之和**。
	#   第 33 轮为了"别让槽顶破行高"把上下 margin 写成了 0 —— 于是轨道被画成**零高度**，
	#   屏幕上只剩把手（改颜色、加描边都没有用，因为压根没画出来）。
	#   现在给 3 像素（× GUI 缩放）：轨道高 6 像素，居中在行里。
	var track := StyleBoxFlat.new()
	track.bg_color = COLOR_SLIDER_BG
	track.set_corner_radius_all(maxi(1, int(round(float(CORNER) * k))))
	track.set_border_width_all(1)
	track.border_color = COLOR_PANEL_BORDER
	track.content_margin_top = 3.0 * k
	track.content_margin_bottom = 3.0 * k
	# 已填充的那一段（黄绿，从左边到把手）
	var fill := StyleBoxFlat.new()
	fill.bg_color = COLOR_SLIDER_FILL
	fill.set_corner_radius_all(maxi(1, int(round(float(CORNER) * k))))
	fill.content_margin_top = 3.0 * k
	fill.content_margin_bottom = 3.0 * k
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	# ⚠ **把手要看得见，但不要太大**：`grabber` / `grabber_highlight` 是**图标**，
	#   不给就用引擎默认的 16×16 圆点（在 480×270 的画布上偏大，会顶破 17 像素的行高）。
	#   这里给两个小图标：普通态 = 浅灰圆点，悬停/拖动 = 亮黄（与"选中"同一色系）。
	theme.set_icon("grabber", "HSlider", _dot_icon(COLOR_TEXT_DIM, k))
	theme.set_icon("grabber_highlight", "HSlider", _dot_icon(COLOR_ACCENT, k))
	theme.set_constant("center_grabber", "HSlider", 0)
	theme.set_constant("grabber_offset", "HSlider", 0)


## 一个"圆点"图标（给滑块的把手用）。
##
## ⚠ 为什么自己画而不是用引擎默认：默认把手是 16×16 的图标，而本工程的画布只有 480×270、
##   设置行只有 17 像素高 —— 默认把手会顶破行高（第 33 轮 CheckBox 的 24 像素是同一个坑）。
static func _dot_icon(color: Color, k: float) -> ImageTexture:
	var size := maxi(4, int(round(8.0 * k)))
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := (float(size) - 1.0) * 0.5
	var radius := float(size) * 0.5
	for y in size:
		for x in size:
			var dx := float(x) - center
			var dy := float(y) - center
			var distance := sqrt(dx * dx + dy * dy)
			if distance <= radius - 1.0:
				image.set_pixel(x, y, color)
			elif distance <= radius:
				# 边缘一圈按覆盖率混一点深色描边，小尺寸下才不至于糊
				image.set_pixel(x, y, color.lerp(COLOR_PANEL_BORDER, 0.5))
	return ImageTexture.create_from_image(image)


static func _build_option(theme: Theme, size: int, k: float) -> void:
	theme.set_font_size("font_size", "OptionButton", size)
	theme.set_color("font_color", "OptionButton", COLOR_TEXT)
	theme.set_color("font_hover_color", "OptionButton", Color(1, 1, 1, 1))
	theme.set_color("font_pressed_color", "OptionButton", COLOR_TEXT)
	theme.set_color("font_disabled_color", "OptionButton", COLOR_TEXT_DISABLED)
	theme.set_stylebox("normal", "OptionButton", _box(COLOR_BUTTON, k))
	theme.set_stylebox("hover", "OptionButton", _box(COLOR_BUTTON_HOVER, k))
	theme.set_stylebox("pressed", "OptionButton", _box(COLOR_BUTTON_PRESSED, k))
	theme.set_stylebox("disabled", "OptionButton", _box(COLOR_BUTTON_DISABLED, k))
	theme.set_stylebox("focus", "OptionButton", _box(Color(0, 0, 0, 0), k))
	# 下拉出来的列表
	theme.set_stylebox("panel", "PopupMenu", _box(COLOR_PANEL, k))
	theme.set_font_size("font_size", "PopupMenu", size)
	theme.set_color("font_color", "PopupMenu", COLOR_TEXT)
	theme.set_color("font_hover_color", "PopupMenu", Color(0.06, 0.05, 0.02, 1))
	theme.set_stylebox("hover", "PopupMenu", _box(COLOR_ACCENT, k))


static func _build_line_edit(theme: Theme, size: int, k: float) -> void:
	theme.set_font_size("font_size", "LineEdit", size)
	theme.set_color("font_color", "LineEdit", COLOR_TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", COLOR_TEXT_DIM)
	theme.set_color("caret_color", "LineEdit", COLOR_TEXT)
	theme.set_stylebox("normal", "LineEdit", _box(COLOR_SLIDER_BG, k))
	theme.set_stylebox("focus", "LineEdit", _box(COLOR_BUTTON_HOVER, k))


static func _build_panel(theme: Theme, k: float) -> void:
	theme.set_stylebox("panel", "Panel", _box(COLOR_PANEL, k))
	theme.set_stylebox("panel", "PanelContainer", _box(COLOR_PANEL, k))


## 一个"深色描边 + 纯色填充 + 圆角"的样式盒（与手绘那套同一套做法）。
##
## `k` = 用户界面缩放（第 39 轮）：圆角与内边距都跟着放大。
static func _box(fill: Color, k: float = 1.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(maxi(1, int(round(float(CORNER) * k))))
	box.set_border_width_all(1)
	box.border_color = COLOR_PANEL_BORDER
	box.content_margin_left = 3.0 * k
	box.content_margin_right = 3.0 * k
	box.content_margin_top = 1.0 * k
	box.content_margin_bottom = 1.0 * k
	return box
