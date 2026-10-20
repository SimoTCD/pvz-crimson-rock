extends Control

## **教程关询问界面**（第 54 轮新增）。
##
## ── 它是什么 ─────────────────────────────────────────────────
##   业主第 54 轮：*"玩家首次进入冒险模式，看完开场动画（以后再做）之后，用一个界面
##   询问玩家是否要玩教程关。如果玩家不跳过教程关而是直接进入教程关，那么玩家直到
##   通关教程关之前都不会解锁正式冒险关卡。"*
##
##   因此：**第一次点「开始冒险」**（档案里一条进度都没有、正式冒险还没解锁）时，
##   `scenes/main.gd` 先弹本界面，玩家三选一：
##     · 「玩教程关」  -> 从 `tutorial_1` 开始（正式冒险保持锁定，通关教程后才解锁）；
##     · 「跳过教程」  -> `PlayerProfile.apply_tutorial_skip()`（教程关全部标记为已通关
##                       + 解锁正式冒险），然后直接从第一个正式关开始；
##     · 「× / Esc」   -> **取消**：什么都不开始，回主菜单（第 55 轮业主新增）。
##
##   ⚠ 业主要求本界面出现在"看完开场动画**之后**"—— 开场动画本身还没做（路线图
##      后续），因此现在点「开始冒险」会**立即**弹本界面。等冒险模式的开场演出做好
##      之后，把弹出时机挪到演出末尾即可（接线只有 `scenes/main.gd` 一处）。
##
##   "改了主意"的玩家还有第二条路：设置面板的「跳过教程关」按钮（见
##   `GameSettings.skip_tutorial`），两者最终都落在地点同一个档案字段上。
##
## ── 工程约定（与 `ui/main_menu.gd` 的退出确认弹窗同一套结构）──────
##   · 覆盖层 = 后加入的子控件画底板 + 另一个 STOP 控件挡输入（HANDOFF 4.21）；
##     本界面是整屏 Control，因此自己画全屏遮罩、按钮命中走 `_xxx_rect()`；
##   · 几何量 = 设计像素 × `_k()`；文字走 `core/text_draw.gd`；按钮只认左键。
##
## 实现约定：不使用 class_name，一律通过
##   const TutorialPrompt = preload("res://ui/tutorial_prompt.gd")
## 引用。

## 玩家选了「玩教程关」
signal play_requested
## 玩家选了「跳过教程」
signal skip_requested
## 玩家选了「× / Esc」（取消：先不开始新的冒险；第 55 轮新增）
signal cancel_requested
## 界面关掉了（`scenes/main.gd` 用它恢复主菜单）
signal closed

const Fonts = preload("res://core/fonts.gd")
const TextDraw = preload("res://core/text_draw.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 弹窗尺寸（设计像素）
const PANEL_SIZE := Vector2(236.0, 108.0)
const PANEL_PADDING := 8.0
const BUTTON_SIZE := Vector2(96.0, 20.0)
const BUTTON_GAP := 8.0
## 右上角「×」取消按钮（第 55 轮）
const CLOSE_SIZE := Vector2(14.0, 12.0)
## `_hover` 指到「×」按钮时用的下标（负数，绝不与两个主按钮的 0 / 1 撞）
const HOVER_CLOSE := -2

## 配色（与选关界面同一族：深色遮罩 + 米黄面板）
const COLOR_SCRIM := Color(0.0, 0.0, 0.0, 0.55)
const COLOR_PANEL := Color(0.93, 0.88, 0.72, 0.98)
const COLOR_PANEL_EDGE := Color(0.35, 0.24, 0.10, 0.98)
const COLOR_TEXT := Color(0.16, 0.12, 0.05, 1)
const COLOR_TEXT_DIM := Color(0.42, 0.34, 0.18, 1)
const COLOR_BUTTON := Color(0.36, 0.55, 0.30, 0.97)
const COLOR_BUTTON_HOVER := Color(0.44, 0.66, 0.36, 0.97)
const COLOR_BUTTON_ALT := Color(0.55, 0.47, 0.30, 0.97)
const COLOR_BUTTON_ALT_HOVER := Color(0.66, 0.56, 0.36, 0.97)

var _screen_ui = null
var _open: bool = false
## 悬停的按钮下标（-1 = 没有；`HOVER_CLOSE` = 右上角「×」）
var _hover: int = -1


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	focus_mode = Control.FOCUS_ALL
	# ⚠ 整屏 Control 必须铺满可见矩形，否则鼠标完全点不动（HANDOFF 4.84）
	_sync_bounds()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)


func _sync_bounds() -> void:
	var rect := _visible_rect()
	position = rect.position
	size = rect.size


func open() -> void:
	if _open:
		return
	_open = true
	_hover = -1
	visible = true
	grab_focus()
	queue_redraw()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	queue_redraw()
	closed.emit()


func is_open() -> bool:
	return _open


func rebuild_for_scale() -> void:
	if not _open:
		return
	_sync_bounds()
	queue_redraw()


func on_gui_scale_changed() -> void:
	rebuild_for_scale()


func _on_viewport_resized() -> void:
	rebuild_for_scale()


# ---------------------------------------------------------------------------
# 几何（绘制与命中共用）
# ---------------------------------------------------------------------------

func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _fs(base_size: int) -> int:
	if _screen_ui == null:
		return base_size
	return _screen_ui.font_size(base_size)


func _visible_rect() -> Rect2:
	var viewport := get_viewport()
	if viewport == null:
		return Rect2(0.0, 0.0, 480.0, 270.0)
	return viewport.get_visible_rect()


## 弹窗底板（屏幕正中）
func _panel_rect() -> Rect2:
	var rect := _visible_rect()
	var k := _k()
	var size := PANEL_SIZE * k
	return Rect2(
		Vector2(roundf(rect.position.x + (rect.size.x - size.x) * 0.5),
			roundf(rect.position.y + (rect.size.y - size.y) * 0.5)),
		size)


## 右上角的「×」取消按钮（第 55 轮：业主"允许玩家先不开始新的冒险"）
func _close_button_rect() -> Rect2:
	var k := _k()
	var panel := _panel_rect()
	var size := CLOSE_SIZE * k
	return Rect2(
		Vector2(panel.end.x - PANEL_PADDING * k - size.x,
			panel.position.y + PANEL_PADDING * k),
		size)


## 两个按钮：[玩教程关] [跳过教程]（从左到右）
func _button_rects() -> Array:
	var k := _k()
	var panel := _panel_rect()
	var size := BUTTON_SIZE * k
	var gap := BUTTON_GAP * k
	var total := size.x * 2.0 + gap
	var x := panel.position.x + (panel.size.x - total) * 0.5
	var y := panel.end.y - PANEL_PADDING * k - size.y
	return [
		Rect2(Vector2(x, y), size),
		Rect2(Vector2(x + size.x + gap, y), size),
	]


func describe() -> String:
	return "tutorial prompt open=%s" % str(_open)


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		var found := _index_at((event as InputEventMouseMotion).position)
		if found != _hover:
			_hover = found
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	# ⚠ 只认左键（HANDOFF 4.19）
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	var index := _index_at(mouse.position)
	if index == -1:
		return
	accept_event()
	_choose(index)


## 键盘（第 55 轮改）：Esc = **取消**（先不开始新的冒险）；Enter = 确认当前高亮项
## （没有高亮时 = 「玩教程关」，安全的那个默认项）；Tab/左右只在两个主按钮间移动。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			accept_event()
			_choose(HOVER_CLOSE)
		KEY_LEFT, KEY_RIGHT:
			accept_event()
			_hover = 1 - clampi(_hover, 0, 1)
			queue_redraw()
		KEY_ENTER, KEY_KP_ENTER:
			accept_event()
			_choose(clampi(_hover, 0, 1))
		KEY_TAB:
			accept_event()
			_hover = 1 - clampi(_hover, 0, 1)
			queue_redraw()


func _index_at(pos: Vector2) -> int:
	if _close_button_rect().has_point(pos):
		return HOVER_CLOSE
	var rects := _button_rects()
	for index in rects.size():
		if (rects[index] as Rect2).has_point(pos):
			return index
	return -1


## 玩家做了选择：0 = 玩教程关，1 = 跳过教程，`HOVER_CLOSE` = 取消
func _choose(index: int) -> void:
	match index:
		HOVER_CLOSE:
			cancel_requested.emit()
		1:
			skip_requested.emit()
		_:
			play_requested.emit()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not _open:
		return
	var k := _k()
	# 全屏遮罩
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_SCRIM, true)
	var panel := _panel_rect()
	draw_rect(panel, COLOR_PANEL_EDGE, true)
	draw_rect(panel.grow(-1.5 * k), COLOR_PANEL, true)
	var font := Fonts.black()
	if font == null:
		return
	var center_x := panel.position.x + panel.size.x * 0.5
	# 标题
	var title_font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	TextDraw.draw_centered_on(self, title_font, tr("ui.tutorial.title"),
		center_x, panel.position.y + PANEL_PADDING * k + float(_fs(10)),
		_fs(10), COLOR_TEXT, maxi(1, int(round(2.0 * k))), COLOR_PANEL)
	# 说明（多行：`\n` 显式换行 + 自动折行）
	var lines := TextDraw.wrap_lines(font, tr("ui.tutorial.desc"), _fs(7),
		panel.size.x - PANEL_PADDING * 2.0 * k)
	var line_height := TextDraw.line_advance(_fs(7))
	var y := panel.position.y + (PANEL_PADDING + 16.0) * k + float(_fs(7))
	for index in lines.size():
		TextDraw.draw_centered_on(self, font, String(lines[index]), center_x, y,
			_fs(7), COLOR_TEXT_DIM, maxi(1, int(round(k))), COLOR_PANEL)
		y += line_height
	# 两个按钮
	var rects := _button_rects()
	for index in rects.size():
		var rect: Rect2 = rects[index]
		var alt := index == 1
		var fill := COLOR_BUTTON_HOVER if (_hover == index and not alt) \
			else (COLOR_BUTTON_ALT_HOVER if _hover == index else \
			(COLOR_BUTTON_ALT if alt else COLOR_BUTTON))
		draw_rect(rect, COLOR_PANEL_EDGE, true)
		draw_rect(rect.grow(-1.0 * k), fill, true)
		var label := tr("ui.tutorial.play") if index == 0 else tr("ui.tutorial.skip")
		TextDraw.draw_centered_on(self, font, label,
			rect.position.x + rect.size.x * 0.5,
			rect.position.y + rect.size.y * 0.5 + float(_fs(8)) * 0.35,
			_fs(8), COLOR_TEXT, maxi(1, int(round(k))), COLOR_PANEL)
	# 右上角「×」取消按钮（第 55 轮）：悬停时换一档颜色，让玩家看出"这里能点"
	var close_rect := _close_button_rect()
	var close_hovered: bool = _hover == HOVER_CLOSE
	draw_rect(close_rect, COLOR_PANEL_EDGE, true)
	draw_rect(close_rect.grow(-1.0 * k),
		COLOR_BUTTON_ALT_HOVER if close_hovered else COLOR_BUTTON_ALT, true)
	TextDraw.draw_centered_on(self, font, "×",
		close_rect.position.x + close_rect.size.x * 0.5,
		close_rect.position.y + close_rect.size.y * 0.5 + float(_fs(8)) * 0.35,
		_fs(8), COLOR_TEXT, maxi(1, int(round(k))), COLOR_PANEL)
