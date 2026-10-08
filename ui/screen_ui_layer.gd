extends CanvasLayer

## 屏幕 UI 层：固定在画面上、不随镜头移动的界面元素（HUD、暂停/倍速、调试读数）。
##
## 清晰度方案（关键）：
##   问题：虚拟画布只有 448x242，会被整数倍放大到屏幕。
##         若把 Label 直接放进虚拟画布，字体就是"先按几像素的字号栅格化、
##         再整幅放大"，边缘必然发虚。
##   做法：HUD 不画在虚拟画布上，而是画在一张**分辨率等于最终屏幕尺寸**的
##         独立画布（SubViewport）里，再作为纹理按 1:1 贴出。
##         这样字体是在接近显示尺寸下栅格化的，因此清晰。
##
## 尺寸约定（务必保持一致）：
##   SubViewport 尺寸 = 虚拟画布尺寸 x zoom   （即最终屏幕上的像素尺寸）
##   Display 贴图尺寸 = 虚拟画布尺寸          （视口坐标；屏幕拉伸会再放大 zoom 倍）
##   HUD 子节点坐标   = 虚拟画布坐标 x zoom   （写坐标时请用 vp() 换算）
##   字号             = 参考字号 x zoom
##
## 用法：
##   var screen_ui = ScreenUiLayer.new()
##   add_child(screen_ui)
##   screen_ui.set_zoom(4.0)
##   var label := screen_ui.make_label()
##   label.position = screen_ui.vp(Vector2(3, 2))
##   screen_ui.hud_root.add_child(label)

## 参考倍数下的排版字号
const FONT_SIZE_BODY := 8
const FONT_SIZE_SMALL := 6

## 参考放大倍数：UI 排版按"在这个倍数下"设计。
const REFERENCE_ZOOM := 4.0

const COLOR_TEXT := Color(1, 1, 1)
const COLOR_TEXT_OUTLINE := Color(0, 0, 0)

var zoom: float = REFERENCE_ZOOM

## HUD 的父节点：把界面元素加到这里（坐标需用 vp() 换算）。
var hud_root: Control = null
var sub_viewport: SubViewport = null

var _font: FontFile = null
var _display: TextureRect = null


func _init() -> void:
	# 高于 debug overlay，保证 HUD 压在最上面
	layer = 95
	follow_viewport_enabled = false


func _ready() -> void:
	_build_font()
	_build_viewport()


## 由 Battle 在缩放变化后调用。
func set_zoom(value: float) -> void:
	zoom = maxf(0.01, value)
	_apply_zoom()


## 虚拟画布坐标 -> HUD 坐标
func vp(virtual_pos: Vector2) -> Vector2:
	return virtual_pos * zoom


## 参考字号 -> 实际字号
func font_size(base_size: int) -> int:
	return maxi(1, int(round(float(base_size) * zoom / REFERENCE_ZOOM)))


## 创建一个统一风格的文本标签。
func make_label(base_size: int = FONT_SIZE_BODY) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size(base_size))
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_TEXT_OUTLINE)
	label.add_theme_constant_override("outline_size", maxi(1, font_size(base_size) / 5))
	return label


func _build_viewport() -> void:
	sub_viewport = SubViewport.new()
	sub_viewport.name = "HudViewport"
	sub_viewport.transparent_bg = true
	sub_viewport.disable_3d = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub_viewport)

	hud_root = Control.new()
	hud_root.name = "HudRoot"
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.position = Vector2.ZERO
	hud_root.size = Vector2(_base_canvas()) * zoom
	sub_viewport.add_child(hud_root)

	_display = TextureRect.new()
	_display.name = "Display"
	_display.texture = sub_viewport.get_texture()
	_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display.position = Vector2.ZERO
	# 用"拉伸贴图"而不是改变尺寸：纹理始终填满指定的矩形。
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_display)

	_apply_zoom()


func _apply_zoom() -> void:
	var base := Vector2(_base_canvas())
	if sub_viewport != null:
		sub_viewport.size = Vector2i(
			maxi(1, int(round(base.x * zoom))), maxi(1, int(round(base.y * zoom))))
	if hud_root != null:
		hud_root.size = base * zoom
	if _display != null:
		# 贴图按"SubViewport 的实际像素尺寸"1:1 贴出。
		# 这样 HUD 的字号(已按 zoom 放大)与虚拟画布的放大倍数正好对齐，
		# 屏幕上的视觉大小 = 参考字号，且是清晰栅格化的。
		_display.size = Vector2(sub_viewport.size)


func _base_canvas() -> Vector2i:
	return Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")),
	)


## 默认字体克隆一份并开启纹理过滤（工程默认是 Nearest，那是给美术资源用的）。
func _build_font() -> void:
	var fallback := ThemeDB.fallback_font
	if fallback == null:
		return
	_font = fallback.duplicate() as FontFile
	if _font != null and _font.has_method("set_texture_filter"):
		_font.call("set_texture_filter", true)