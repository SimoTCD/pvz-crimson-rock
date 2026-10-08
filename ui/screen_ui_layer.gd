extends CanvasLayer

## 屏幕 UI 层：固定在画面上、不随镜头移动的界面元素（HUD、按钮、调试读数）。
##
## ── 清晰度原理 ──────────────────────────────────────────────
## UI 文字**不使用 SubViewport**，就是普通的 Label；文字清晰与否取决于
## **根窗口的缩放方式**，见 scenes/main.gd 的 _setup_display()：
##
##   本层直接画在 CanvasLayer 上，坐标就是虚拟画布坐标；文字最终清晰的原因是
##   缩放方式是 CANVAS_ITEMS：渲染缓冲是真正的窗口像素尺寸，画布按整数倍绘制，
##   因此字号 8 的文字由引擎以 8 x zoom 像素栅格化后 1:1 落到屏幕上。
##   （若改回 stretch/mode="viewport"，整幅画面会先被压进 448x242 的虚拟画布，
##     文字就只能在 448x242 的分辨率上栅格化，再放大必定发虚 —— 实测无解。）
##
## 实测历史（避免重复踩坑）：
##   - 用 SubViewport 把 HUD 画在高分辨率画布上、再作为纹理贴出 —— 实测**更糊**。
##   - 用 Viewport.oversampling / FontFile.oversampling 放大字体栅格化倍率 ——
##     在 viewport 模式下**完全无效**（字体再大也只能被压回 448x242 的画布）。
##   - 直接把 Label 放进虚拟画布、字号不放大 —— 会糊（小字号被放大）。
##
## ── 坐标约定 ────────────────────────────────────────────────
##   本层坐标 = **虚拟画布坐标**（与玩法一致）。文字位置直接写虚拟坐标即可。
##
## ── 用法 ────────────────────────────────────────────────────
##   var screen_ui = ScreenUiLayer.new()
##   add_child(screen_ui)
##   screen_ui.set_zoom(4.0)
##   var label := screen_ui.make_label()
##   label.position = Vector2(3, 2)
##   screen_ui.add_child(label)

## 参考倍数下的排版字号（单位：虚拟像素，最终屏幕上会再乘放大倍数）
const FONT_SIZE_BODY := 8
const FONT_SIZE_SMALL := 6

## 参考放大倍数
const REFERENCE_ZOOM := 4.0

const COLOR_TEXT := Color(1, 1, 1)
const COLOR_TEXT_OUTLINE := Color(0, 0, 0)

var zoom: float = REFERENCE_ZOOM

var _font: FontFile = null


func _init() -> void:
	layer = 95
	follow_viewport_enabled = false


func _ready() -> void:
	_build_font()


## 由 Battle 在缩放变化后调用。字号需要随倍数重算，调用方应重新 make_label 或
## 调用 refresh_label()。
func set_zoom(value: float) -> void:
	zoom = maxf(0.01, value)


## 虚拟坐标（与玩法一致，直接写即可）
func px(virtual_pos: Vector2) -> Vector2:
	return virtual_pos


## 参考字号 -> 实际字号（虚拟画布内的字号；屏幕上会再乘放大倍数）。
## 参考倍数下即为原字号。
func font_size(base_size: int) -> int:
	return maxi(1, int(round(float(base_size) * zoom / REFERENCE_ZOOM)))


## 创建一个统一风格的文本标签。
func make_label(base_size: int = FONT_SIZE_BODY) -> Label:
	var size := font_size(base_size)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_TEXT_OUTLINE)
	label.add_theme_constant_override("outline_size", maxi(1, size / 8))
	return label


## 缩放变化后刷新一个已存在的标签字号。
func refresh_label(label: Label, base_size: int = FONT_SIZE_BODY) -> void:
	if label == null:
		return
	label.add_theme_font_size_override("font_size", font_size(base_size))


## 取一份默认字体的独立副本，供 UI 使用。
##
## 说明（实测结论，避免再做无用功）：
##   - FontFile **没有** set_texture_filter 方法，这里无法（也不需要）单独改字体过滤。
##     文字清晰靠的是"按屏幕尺寸栅格化 + 1:1 绘制"，不是过滤方式。
##   - FontFile.oversampling 保持 0（= 自动）。引擎会自动用根视口的 oversampling
##     （CANVAS_ITEMS 模式下等于整数放大倍数，4 倍时为 4），字号 8 -> 按 32px 栅格化。
##     手动写死这个值反而会在切换倍率时失配。
func _build_font() -> void:
	var fallback := ThemeDB.fallback_font
	if fallback == null:
		return
	_font = fallback.duplicate() as FontFile