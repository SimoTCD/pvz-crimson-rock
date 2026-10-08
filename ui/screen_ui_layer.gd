extends CanvasLayer

## 屏幕 UI 层：固定在画面上、不随镜头移动的界面元素（HUD、按钮、调试读数）。
##
## ── 清晰度原理（当前采用的方案）──────────────────────────────
## UI 文字**不使用 SubViewport**，而是直接画在本 CanvasLayer 上，并：
##   1. 字号按放大倍数放大（zoom=4 时用 32px 而不是 8px）；
##   2. 关闭该字体的最近邻过滤（工程默认纹理过滤是 Nearest，那是给美术资源用的）。
##
## 这样字体是以"大字号"栅格化的，再随虚拟画布整幅放大，边缘保持清晰。
##
## 实测历史（避免重复踩坑）：
##   - 用 SubViewport 把 HUD 画在高分辨率画布上、再作为纹理贴出 —— 实测**更糊**，
##     因为纹理在合成时又经过一次过滤。该方案已废弃。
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

## 参考倍数下的排版字号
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


## 参考字号 -> 实际字号（虚拟画布内的字号，会随整幅放大）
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


## 默认字体克隆一份并开启纹理过滤（工程默认是 Nearest，那是给美术资源用的）。
func _build_font() -> void:
	var fallback := ThemeDB.fallback_font
	if fallback == null:
		return
	_font = fallback.duplicate() as FontFile
	if _font != null and _font.has_method("set_texture_filter"):
		_font.call("set_texture_filter", true)