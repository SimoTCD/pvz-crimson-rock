extends CanvasLayer

## 屏幕 UI 层：固定在画面上、不随镜头移动的界面元素（HUD、按钮、调试读数）。
##
## ── 文字为什么清晰 ──────────────────────────────────────────
## 取决于**根窗口的缩放方式**，见 scenes/main.gd 的 _setup_display()：
##   缩放方式是 CANVAS_ITEMS 时，渲染缓冲是真正的窗口像素尺寸，画布按整数倍绘制，
##   因此字号 8 的文字由引擎以 8 x 世界倍数 像素栅格化后 1:1 落到屏幕上。
##   （若用 stretch/mode="viewport"，整幅画面会先被压进 448x242 的虚拟画布，
##     文字只能在 448x242 上栅格化再放大，必定发虚 —— 实测无解。）
##
## 实测排除过的路线（不要重复）：
##   - SubViewport 承载 HUD 再作为纹理贴出 —— 更糊；
##   - Viewport.oversampling / FontFile.oversampling 手写倍率 —— 在 viewport 模式下无效；
##   - 把 Label 放进虚拟画布且字号不放大 —— 会糊。
##
## ── 坐标 ────────────────────────────────────────────────────
##   本层坐标 = **虚拟画布坐标**（与玩法一致）。位置直接写虚拟坐标。
##   HUD 的位置会随世界倍数一起被放大（这是想要的：HUD 跟着屏幕布局走）。
##
## ── 字号与 GUI 缩放 ─────────────────────────────────────────
##   字的**大小**只由 gui_scale 决定，**与世界倍数无关**。
##   这样世界在 3/4/5 倍之间切换时，文字物理大小保持恒定，不会变成"倍数的平方"。
##   将来做"玩家分别设置世界与 GUI 缩放"时，只需调用 set_gui_scale()。
##
## ── 用法 ────────────────────────────────────────────────────
##   var screen_ui = ScreenUiLayer.new()
##   add_child(screen_ui)
##   var label := screen_ui.make_label()
##   label.position = Vector2(3, 2)
##   screen_ui.add_child(label)

## 基准字号。屏幕上最终字号 = 本值 x 世界倍数 x gui_scale。
## 例：世界 4 倍、gui_scale = 1 时，字号 8 -> 屏幕 32px。
const FONT_SIZE_BODY := 8
const FONT_SIZE_SMALL := 6
## 临时调试读数的基准字号（第 11 轮：按要求比正文再小约 1/3，取整）。
## 只影响 ui/debug_overlay.gd 的读数，不影响 HUD。
const FONT_SIZE_DEBUG := 5

const COLOR_TEXT := Color(1, 1, 1)
const COLOR_TEXT_OUTLINE := Color(0, 0, 0)

## GUI 增量缩放，与世界倍数解耦。
##
## ── 必须理解的根本约束 ──────────────────────────────────────
##   HUD 的文字画在虚拟画布坐标系里，而虚拟画布会被世界倍数整体放大。
##   所以屏幕上的字号 = 基准字号 x 世界倍数 x gui_scale。
##   世界倍数那一项是**无法去掉**的——它就是像素放大的定义；除非把 GUI 挪到
##   不经过虚拟画布的另一套渲染管线（代价很大，且会打破"UI 与世界坐标系一致"）。
##
##   因此本值的作用是：**在不改世界倍数的前提下微调 GUI 大小**。
##   玩家将来若要"世界 3 倍 + GUI 看起来像 4 倍"，就设
##   gui_scale = 4/3 ≈ 1.333，字号会随之放大到等效尺寸。
var gui_scale: float = 1.0


func _init() -> void:
	layer = 95
	follow_viewport_enabled = false


## 设置 GUI 缩放倍率。已存在的标签会立即刷新字号。
func set_gui_scale(value: float) -> void:
	gui_scale = maxf(0.01, value)
	_refresh_all_labels()


## 兼容旧调用名：世界倍数变化时 Battle 会调用它。
## 世界倍数**不影响字号**（只影响 HUD 位置，由坐标系自动处理），因此这里是空操作。
func set_zoom(_world_zoom: float) -> void:
	pass


## 虚拟坐标（与玩法一致，直接写即可）
func px(virtual_pos: Vector2) -> Vector2:
	return virtual_pos


## 基准字号 -> 画布内字号（屏幕上还会再乘世界倍数）。
func font_size(base_size: int) -> int:
	return maxi(1, int(round(float(base_size) * gui_scale)))


## 创建一个统一风格的文本标签。
func make_label(base_size: int = FONT_SIZE_BODY) -> Label:
	var size := font_size(base_size)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 记住基准字号，便于 gui_scale 变化时刷新
	label.set_meta("base_font_size", base_size)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_TEXT_OUTLINE)
	label.add_theme_constant_override("outline_size", maxi(1, size / 8))
	return label


## 缩放变化后刷新一个已存在的标签字号。
##
## 以标签自己记录的基准字号（`make_label()` 写入的 meta）为准，而不是参数默认值：
## 否则用 `make_label(FONT_SIZE_DEBUG)` 建出来的读数会被刷回正文大小。
## 参数只在标签没有记录基准字号时作为兜底。
func refresh_label(label: Label, base_size: int = FONT_SIZE_BODY) -> void:
	if label == null:
		return
	if not label.has_meta("base_font_size"):
		label.set_meta("base_font_size", base_size)
	var base: int = label.get_meta("base_font_size", base_size)
	label.add_theme_font_size_override("font_size", font_size(base))


func _refresh_all_labels() -> void:
	# 递归：HUD 里的文字可能挂在子控件（如 ui/sun_hud.gd 的 Control）下面，
	# 只遍历直接子节点会漏掉它们。
	_refresh_labels_in(self)


func _refresh_labels_in(node: Node) -> void:
	for child in node.get_children():
		if child is Label:
			var label := child as Label
			var base: int = label.get_meta("base_font_size", FONT_SIZE_BODY)
			label.add_theme_font_size_override("font_size", font_size(base))
		_refresh_labels_in(child)