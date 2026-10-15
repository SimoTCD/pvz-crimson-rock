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
##
## ── 第 39 轮：GUI 缩放不再只作用于**文字**，而是作用于**整个屏幕 UI** ──
##   第 33~38 轮 `gui_scale` 只影响字号（`font_size()` / `make_label()`），
##   于是玩家把"用户界面缩放"调大时，文字变大而**面板、按钮、卡牌不变** ——
##   症状是字撑破按钮、行与行挤在一起。业主第 39 轮明确要求它缩放"所有 GUI"。
##
##   现在它是**整个屏幕 UI 的统一倍率**：尺寸、间距、边距、字号一起变。
##   两条约定（照做就不会漏、也不会两处写法不一致）：
##     1. 组件里**不要**自己读 `GameSettings.gui_scale_percent`，一律用下面的
##        `scale_of()`（`screen_ui_layer` 为 null 时返回 1.0，因此自测能直接
##        实例化组件而不必先搭一个 UI 层）；
##     2. 组件把几何量写成"**设计像素**"（= 100% 时的数值）再乘倍率，
##        并且实现 `on_gui_scale_changed()` —— `set_gui_scale()` 会**递归广播**它，
##        组件在那里重排自己（有这个方法就会被调到，没有也不会报错）。
##
##   ⚠ **面包屑**：画布只有 480×270，而本工程的界面本来就占掉一大半
##     （设置面板 288×178、档案面板 432×236）。倍率一大就**必然**超出一屏 ——
##     哪些档位还放得下见设计文档 16.39 的实测表。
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

## GUI 增量缩放（第 33 轮引入，第 39 轮扩成"缩放整个屏幕 UI"）。
##
## ── 必须理解的根本约束 ──────────────────────────────────────
##   HUD 的文字画在虚拟画布坐标系里，而虚拟画布会被世界倍数整体放大。
##   所以屏幕上的字号 = 基准字号 x 世界倍数 x gui_scale。
##   世界倍数那一项是**无法去掉**的——它就是像素放大的定义；除非把 GUI 挪到
##   不经过虚拟画布的另一套渲染管线（代价很大，且会打破"UI 与世界坐标系一致"）。
##
##   因此本值的作用是：**在不改世界倍数的前提下调整 GUI 大小**。
##   玩家若要"世界 3 倍 + GUI 看起来像 4 倍"，就设 gui_scale = 4/3 ≈ 1.333。
##
## ⚠ 第 39 轮起它同时作用于**几何**（尺寸/间距/边距）：见文件头"第 39 轮"那一节。
var gui_scale: float = 1.0


func _init() -> void:
	layer = 95
	follow_viewport_enabled = false


## **GUI 缩放倍率的唯一读法**（组件用它换算自己的几何量）。
##
## `screen_ui_layer` 允许为 null（自测里直接实例化组件），那时返回 1.0 = 不缩放。
static func scale_of(screen_ui_layer) -> float:
	if screen_ui_layer == null:
		return 1.0
	return maxf(0.01, float(screen_ui_layer.gui_scale))


## 把一个"设计像素"长度换算成画布像素（`screen_ui_layer` 为 null 时不缩放）
static func s(screen_ui_layer, value: float) -> float:
	return value * scale_of(screen_ui_layer)


## `Vector2` 版本（尺寸与偏移都能用）
static func sv(screen_ui_layer, value: Vector2) -> Vector2:
	return value * scale_of(screen_ui_layer)


## 设置 GUI 缩放倍率。已存在的标签会立即刷新字号，**所有子组件**会收到
## `on_gui_scale_changed()` 回调（它们在那里重排自己的尺寸与位置）。
func set_gui_scale(value: float) -> void:
	gui_scale = maxf(0.01, value)
	_refresh_all_labels()
	_broadcast_scale_changed(self)


## 把"GUI 缩放变了"通知给整棵子树（只调实现了 `on_gui_scale_changed()` 的节点）。
##
## ⚠ 用"有没有这个方法"而不是写一张组件清单：加一个新组件时，
##   只要它实现了这个方法就自动跟上，忘不掉（见文件头的两条约定）。
func _broadcast_scale_changed(node: Node) -> void:
	for child in node.get_children():
		if child.has_method("on_gui_scale_changed"):
			child.on_gui_scale_changed()
		_broadcast_scale_changed(child)


func _ready() -> void:
	# 可见虚拟范围一变就重排所有子组件（第 40 轮，见 `_on_viewport_resized()`）
	get_viewport().size_changed.connect(_on_viewport_resized)


## **可见虚拟范围变了** -> 重排所有子组件（第 40 轮）。
##
## ── 为什么必须在这里做（业主第 40 轮报的真 bug）────────────────
##   业主：*"调整用户界面缩放和游戏画面缩放时，右上角的按钮有可能会「消失」
##   （可能只是「去了屏幕外面」），需要重新调整这些缩放方可让其重新出现。"*
##
##   根因有两层：
##     1. 改"游戏画面缩放"会改**基准画布**（`content_scale_size`），于是
##        `get_visible_rect()` 变了 —— 所有"贴屏幕边缘"的控件都要按新范围重排；
##     2. 第 39 轮只给**一部分**组件接了 `size_changed`（漏了 `ui/speed_controls.gd`
##        与 `ui/shovel_button.gd`），而那一轮新加的 `_apply_layout()` 也只刷新了铲子 ——
##        于是右上角那三个按钮**留着旧坐标**，看起来就是"跑到屏幕外面去了"。
##
##   第 40 轮把"重排"提到**这一层**（唯一的入口）：范围一变就向所有实现了
##   `on_gui_scale_changed()` 的子节点广播一次（与"界面缩放变化"走同一条路）。
##   组件自己不需要记得接信号，也就不会再漏 —— 这是第 4.8 条"闸门放在唯一入口"。
##
##   ⚠ 为什么用信号而不是每帧比较：实测（`tmp_viewport_probe.gd`，跑完即删）
##     `content_scale_size` 改变时 `Viewport.size_changed` **会**发出，而且在信号处理里
##     `get_visible_rect()` 已经是新值 —— 因此不需要每帧轮询
##     （符合 `PROJECT_RULES.md`"不要每帧轮询"的性能原则）。
func _on_viewport_resized() -> void:
	if not is_inside_tree():
		return
	_broadcast_scale_changed(self)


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
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 记住基准字号，便于 gui_scale 变化时刷新
	label.set_meta("base_font_size", base_size)
	# 描边宽度按"字号 / 8"自动算 —— 这样它天然跟着 GUI 缩放走（见 `_apply_label_size()`）
	label.set_meta("outline_follows_font", true)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_TEXT_OUTLINE)
	_apply_label_size(label, base_size)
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
	_apply_label_size(label, base)


## 把一个标签的字号（与可选的描边宽度）按当前 GUI 缩放刷一遍。
##
## ⚠ 第 39 轮：以前只有 `font_size()` 那一半，因此"大字号演出"（READY / 旗帜波横幅，
##   见 `ui/big_text_banner.gd`）的标签会被 `set_gui_scale()` **刷回正文大小** ——
##   它们在 `make_text()` 里显式设了 16 / 24 号字，却没有写 `base_font_size`。
##   现在两者都走这里：字号看 meta `base_font_size`，描边看下面两种约定之一。
func _apply_label_size(label: Label, base_size: int) -> void:
	if label == null:
		return
	var size := font_size(base_size)
	label.add_theme_font_size_override("font_size", size)
	if bool(label.get_meta("outline_follows_font", false)):
		# 约定一（`make_label()`）：描边 = 字号 / 8
		label.add_theme_constant_override("outline_size", maxi(1, size / 8))
	elif label.has_meta("base_outline_size"):
		# 约定二（`ui/big_text_banner.gd`）：描边有**自己的设计值**，同样按倍率放大
		var base_outline: int = label.get_meta("base_outline_size", 1)
		label.add_theme_constant_override("outline_size",
			maxi(1, int(round(float(base_outline) * gui_scale))))


func _refresh_all_labels() -> void:
	# 递归：HUD 里的文字可能挂在子控件（如 ui/sun_hud.gd 的 Control）下面，
	# 只遍历直接子节点会漏掉它们。
	_refresh_labels_in(self)


func _refresh_labels_in(node: Node) -> void:
	for child in node.get_children():
		if child is Label:
			var label := child as Label
			_apply_label_size(label, label.get_meta("base_font_size", FONT_SIZE_BODY))
		_refresh_labels_in(child)