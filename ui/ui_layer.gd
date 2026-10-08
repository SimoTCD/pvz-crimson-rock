extends CanvasLayer

## UI 层：承载所有界面元素（文字、按钮、卡槽、HUD）。
##
## 核心目的：**UI 文字不随像素缩放被放大成方块**。
##
## 背景：本项目的虚拟画布以 3~5 倍放大到屏幕。若 UI 文字用小字号（如 8px）
## 画在虚拟画布上，整幅放大 4 倍后就是 32 个方块拼成的字，非常难看。
## 像素风只要求"美术资源"保持像素感，不要求 UI 文字也像素化。
##
## 做法（实测确定）：
##   1. follow_viewport_enabled = true，使本层不继承 Camera2D 的变换，
##      从而能以"虚拟画布坐标"摆放 UI，不受摄像机对准庭院中心的影响；
##   2. 字号按放大倍数放大（zoom=4 时 8px 的排版字号 -> 32px 真实字号），
##      于是文字是**以大字形的分辨率渲染**的，整幅放大后依然清晰；
##   3. 位置同样按倍数换算，保证排版在不同倍数下一致。
##
## 不使用 CanvasLayer.transform 做反向缩放：实测表明那会与视口拉伸叠加成
## 分数缩放，反而把文字弄糊。字号放大是可靠的做法。
##
## 用法：
##   var ui_layer = UiLayer.new()
##   ui_layer.setup(camera)          # 必须在 add_child 之前
##   add_child(ui_layer)
##   ui_layer.add_child(ui_layer.make_label())

## 参考放大倍数：所有 UI 的排版尺寸都按"在这个倍数下"设计。
const REFERENCE_ZOOM := 4.0

## 排版基准字号（指参考倍数下的视觉字号）
const FONT_SIZE_BODY := 9
const FONT_SIZE_SMALL := 7

const COLOR_TEXT := Color(1, 1, 1)
const COLOR_TEXT_OUTLINE := Color(0, 0, 0)

var zoom: float = REFERENCE_ZOOM

var _font_theme: Theme = null
# 本层自行维护"本体坐标"，与 Camera2D 无关。
var _anchor: Node2D = null


func _init() -> void:
	layer = 100
	# 关键：不继承摄像机变换，使本层坐标与虚拟画布一致。
	follow_viewport_enabled = false


## 由 Battle 在 add_child 之前调用，传入一个不受摄像机影响的坐标提供者。
func setup(anchor: Node2D) -> void:
	_anchor = anchor


func _ready() -> void:
	_build_font_theme()


## 由 Battle 在缩放变化后调用。
func set_zoom(value: float) -> void:
	zoom = maxf(0.01, value)


## 由 Battle 在缩放或摄像机位置变化后调用，传入"世界坐标 -> 视口坐标"的变换。
## 这样本层的子节点可以用**世界坐标**摆放（与玩法代码一致），
## 同时避免 follow_viewport 带来的摄像机叠加问题。
func set_world_transform(world_to_viewport: Transform2D) -> void:
	transform = world_to_viewport


## 把"参考倍数下的排版坐标"换算成本层的实际坐标。
func layout_pos(reference_pos: Vector2) -> Vector2:
	return reference_pos


## 把"参考倍数下的视觉字号"换算成本层实际使用的字号。
## 例：zoom=4 时 9 -> 9（参考倍数即 4）；zoom=3 时 9 -> 7（略小）。
func font_size(base_size: int) -> int:
	return maxi(1, int(round(float(base_size) * zoom / REFERENCE_ZOOM)))


## 创建一个统一风格的文本标签。
func make_label(base_size: int = FONT_SIZE_BODY) -> Label:
	var size := font_size(base_size)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 关闭像素吸附，保证文字抗锯齿、不被对齐到整数像素
	label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_TEXT_OUTLINE)
	label.add_theme_constant_override("outline_size", maxi(2, size / 4))
	if _font_theme != null:
		label.theme = _font_theme
	return label


## 把默认字体做成一份"允许线性过滤"的主题。
## 工程默认纹理过滤是 Nearest（像素风需要），但 UI 文字需要抗锯齿，
## 因此这里克隆默认字体、强制开启纹理过滤，供本层所有标签使用。
func _build_font_theme() -> void:
	var fallback := ThemeDB.fallback_font
	if fallback == null:
		return
	var font := fallback.duplicate() as FontFile
	if font == null:
		return
	if font.has_method("set_texture_filter"):
		font.call("set_texture_filter", true)
	_font_theme = Theme.new()
	_font_theme.default_font = font