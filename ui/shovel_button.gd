extends Control

## **铲子按钮**（第 32 轮新增，路线图 B5）。
##
## ── 业主第 32 轮的规格（原文要点）────────────────────────────
##   * *"铲子按钮放在右下角"*；
##   * *"铲子的选择和植物卡的选择使用一样的逻辑（快捷键 D）：玩家选择一个植物卡后，
##     铲子会被取消选择。玩家选中铲子后，植物卡会被取消选择。按鼠标右键或点击一个
##     不合法位置可以取消铲子。再次点击铲子按钮也可以取消铲子。"*
##   * *"当前如果正选中的是铲子，铲子的按钮会发生变化，提示玩家当前选中了铲子。"*
##
## ── 本类只负责"长什么样 + 有没有被点到"──────────────────────
##   "选中/取消选中"的**规则**全部在 `gameplay/battle/hand.gd`（玩家的"手"，第 34 轮抽出）：
##   第 32 轮它住在 `gameplay/battle/battle.gd` 的 `_set_shovel_selected()` 里，
##   第 34 轮叶绿素也要"和卡、铲子同一条逻辑"之后，那份状态收成了 Hand 一个对象。
##   本类拿到的只是一个 bool（`set_selected()`），
##   因此不可能出现"按钮说自己选中了、规则层说没有"。
##
## ── 与卡槽同一套交互（第 32 轮业主："使用一样的逻辑"）──────────
##   卡槽是 Control + `_gui_input`；本按钮为了与右上角那三个按钮一致，
##   走的是"战斗层把点击位置转交过来"（`handle_click()`）。
##   两者都是"点一下切换、再点一下取消"，玩家看到的行为完全一样。
##
## 实现约定：不使用 class_name，一律通过
##   const ShovelButton = preload("res://ui/shovel_button.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const Fonts = preload("res://core/fonts.gd")
## 第 59 轮：按键提示（铲子 = D）
const KeyHints = preload("res://core/key_hints.gd")
const TextMetrics = preload("res://core/text_metrics.gd")

## 按钮被点击时发出（参数：`ACTION_*`）
signal action_requested(action: StringName)

const ACTION_TOGGLE := &"toggle"

## 名字走国际化键（11.1：代码里不得出现自然语言字面串）
const KEY_LABEL := "ui.shovel.label"

## ── 布局（虚拟像素）──────────────────────────────────────────
## 与右上角那三个按钮**同样大小**（14×10 太小，写不下两个字，因此这里高一些）。
const BUTTON_SIZE := Vector2(30.0, 24.0)
## 距屏幕右下角的边距
const MARGIN := 8.0

## ── 颜色 ────────────────────────────────────────────────────
## 未选中：与右上角三个按钮同一套"深灰"（它们是一组工具按钮）
const COLOR_IDLE := Color(0.20, 0.22, 0.26, 0.85)
## **选中**：亮黄（与卡槽的"选中边框"同一个色系）—— 这就是业主说的"按钮会发生变化"
const COLOR_SELECTED := Color(1.0, 0.97, 0.55, 0.95)
## 选中时字色改成近黑，否则黄底上的白字看不清
const COLOR_GLYPH_IDLE := Color(1, 1, 1, 1)
const COLOR_GLYPH_SELECTED := Color(0.06, 0.05, 0.02, 1.0)
## 描边（12.6：占位图形一律加深色描边）
const COLOR_OUTLINE := Color(0.04, 0.07, 0.04, 0.95)
const FONT_SIZE := 8

var _screen_ui = null
## 由战斗层写入（"当前正选中铲子吗"）
var selected: bool = false
## 按钮矩形（虚拟画布坐标）
var _rect: Rect2 = Rect2()


## 必须在 add_child() 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	# 它自己画（一个方块 + 两个字），与 `ui/speed_controls.gd` 同一套做法
	z_index = 10
	_layout()
	# ⚠ 第 40 轮：可见虚拟范围一变就要重贴右下角（与 `ui/speed_controls.gd` 同一条理由）
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	if _screen_ui == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var button_size := BUTTON_SIZE * k
	_rect = Rect2(
		Vector2(
			roundf(visible_rect.end.x - MARGIN * k - button_size.x),
			roundf(visible_rect.end.y - MARGIN * k - button_size.y)),
		button_size)
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	queue_redraw()


## 鼠标点击：命中就发 toggle。返回是否吃掉了这次点击。
func handle_click(global_pos: Vector2) -> bool:
	if not _rect.has_point(global_pos):
		return false
	action_requested.emit(ACTION_TOGGLE)
	return true


## 窗口比例变化后重新贴右下角（Battle 在布局变化时会调）
func refresh_layout() -> void:
	_layout()


## 按钮矩形（自测用）
func button_rect() -> Rect2:
	return _rect


func _draw() -> void:
	var rect := _rect
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	# 描边画在内侧（与占位图形同一套做法，尺寸不会被撑大）
	draw_rect(rect, COLOR_OUTLINE, true)
	var inner := rect.grow(-1.0 * k)
	if inner.size.x > 0.0 and inner.size.y > 0.0:
		draw_rect(inner, COLOR_SELECTED if selected else COLOR_IDLE, true)
	var font := Fonts.black()
	if font == null:
		return
	var font_size: int = FONT_SIZE if _screen_ui == null else _screen_ui.font_size(FONT_SIZE)
	var label := tr(KEY_LABEL)
	var half := TextMetrics.optical_half_width(font, label, font_size)
	var pos := Vector2(
		roundf(rect.position.x + rect.size.x * 0.5 - half),
		roundf(rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5
			+ font.get_ascent(font_size)))
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, maxi(1, int(round(k))), COLOR_OUTLINE)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, COLOR_GLYPH_SELECTED if selected else COLOR_GLYPH_IDLE)
	# ⚠ 第 59 轮：**按键提示**（`D`）画在按钮的**右下角**（业主要求）。
	var hint_size: int = KeyHints.SIZE_SHOVEL if _screen_ui == null \
		else _screen_ui.font_size(KeyHints.SIZE_SHOVEL)
	KeyHints.draw_hint(self, null, KeyHints.SHOVEL_KEY, rect, KeyHints.ALIGN_BOTTOM_RIGHT,
		hint_size, k, Vector2(0.0, 0.0))


## 调试读数
func describe() -> String:
	return "shovel button: selected=%s rect=(%.0f,%.0f,%.0fx%.0f)" % [
		"on" if selected else "off",
		_rect.position.x, _rect.position.y, _rect.size.x, _rect.size.y]
