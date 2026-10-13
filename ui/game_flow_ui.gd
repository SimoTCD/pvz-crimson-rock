extends Control

## **胜负界面与暂停界面**（第 31 轮新增，路线图 E4 / E5）。
##
## ── 业主的规格（原文要点）────────────────────────────────────
##
## **失败**：*"一旦有任何僵尸走到房屋区域，游戏结束，显示一个「僵尸吃掉了你的脑子！」
## 的文本动画。然后给玩家按钮，可以返回主菜单或重新开始本关。"*
##
## **暂停**：*"暂停（快捷键：ESC 或空格）为整个游戏暂停。期间玩家不能进行操作，
## 会被锁定在一个弹出界面里。这个界面可以进行一些常规设置（暂时可以不用实现），
## 重玩当前关卡，保存并返回主菜单（目前我们暂时没做出主菜单，所以这个按钮暂时是
## 退出游戏按钮，而不是返回主菜单），或者继续游戏（也可以再按一次 ESC 或空格来继续游戏）。"*
##
## ── 为什么用"手动冻结"而不是 `get_tree().paused = true` ────────
##   见 `gameplay/battle/battle.gd` 的 `_tick_cs()`：整个游戏的时间都由**唯一一处**
##   `_physics_process` 驱动，倍率与暂停都在那里乘/清零。用 `tree.paused` 的话
##   本界面自己也要设 `PROCESS_MODE_ALWAYS`、而且"暂停"与"失败"要各写一套开关；
##   手动冻结只有一条路径，也顺便让"慢动作 0.1 倍"和"暂停 0 倍"共用同一套代码。
##
## ── 界面长什么样（占位阶段）─────────────────────────────────
##   全屏半透明遮罩 + 一句大字 + 竖排按钮。**遮罩挡住整个屏幕**，
##   因此底下的草坪既收不到点击也收不到键盘（Battle 里还有一道状态闸门，见 `is_blocking`）。
##
## 实现约定：不使用 class_name，一律通过
##   const GameFlowUi = preload("res://ui/game_flow_ui.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const Fonts = preload("res://core/fonts.gd")
const BigTextBanner = preload("res://ui/big_text_banner.gd")

## 玩家按了某个按钮（参数：`ACTION_*`）
signal action_requested(action: StringName)

const ACTION_RESUME := &"resume"
const ACTION_RESTART := &"restart"
const ACTION_QUIT := &"quit"

## 界面状态
const STATE_NONE := 0
const STATE_PAUSED := 1
const STATE_DEFEAT := 2

## ── 颜色 ────────────────────────────────────────────────────
const COLOR_SCRIM := Color(0, 0, 0, 0.62)
const COLOR_BUTTON := Color(0.20, 0.22, 0.26, 0.95)
const COLOR_BUTTON_HOVER := Color(0.32, 0.35, 0.40, 0.95)
const COLOR_OUTLINE := Color(0.04, 0.07, 0.04, 0.95)
const COLOR_BUTTON_TEXT := Color(1, 1, 1, 1)
## 失败标题用**与两个演出动画同一套观感**（粗描边、醒目）
const COLOR_DEFEAT_TITLE := Color(0.95, 0.15, 0.10, 1)

## ── 布局（虚拟像素）──────────────────────────────────────────
const BUTTON_SIZE := Vector2(120.0, 18.0)
const BUTTON_GAP := 5.0
const TITLE_FONT_SIZE := 18
const BUTTON_FONT_SIZE := 8

var _screen_ui = null
var _state: int = STATE_NONE
## 按钮的矩形与"这个按钮干什么"
var _buttons: Array = []
## 鼠标悬停在哪一个（用于变色反馈）
var _hover: int = -1
## 当前标题的国际化键
var _title_key: String = "ui.pause.title"


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	# 暂停/失败界面必须**始终处理输入**：虽然本项目不用 `tree.paused`，
	# 但保留 ALWAYS 让"将来若改用 tree.paused"时本界面不会跟着一起冻住。
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func state() -> int:
	return _state


## 这个界面现在是否在**拦住**游戏（Battle 用它决定要不要跳过每步推进与输入）
func is_blocking() -> bool:
	return _state != STATE_NONE


## 显示暂停界面
func show_paused() -> void:
	_open(STATE_PAUSED, [
		[ACTION_RESUME, "ui.pause.resume"],
		[ACTION_RESTART, "ui.pause.restart"],
		[ACTION_QUIT, "ui.pause.quit"],
	])


## 显示失败界面（参数：`ui` 里那句标题的键）
func show_defeat(title_key: String = "ui.defeat.title") -> void:
	_open(STATE_DEFEAT, [
		[ACTION_RESTART, "ui.defeat.restart"],
		[ACTION_QUIT, "ui.defeat.quit"],
	], title_key)


## 收起来
func close() -> void:
	_state = STATE_NONE
	visible = false
	_hover = -1
	queue_redraw()


func _open(state_value: int, buttons: Array, title_key: String = "ui.pause.title") -> void:
	_state = state_value
	_title_key = title_key
	_buttons = buttons
	_hover = -1
	visible = true
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

## 处理一次点击。返回是否**吃掉了**这次点击（吃掉后 Battle 不应再处理它）。
func handle_click(global_pos: Vector2) -> bool:
	if !is_blocking():
		return false
	for index in _buttons.size():
		if _button_rect(index).has_point(global_pos):
			action_requested.emit(_buttons[index][0])
			return true
	return true      # 遮罩本身吃掉点击（"玩家不能进行操作"）


## 鼠标移动：更新悬停
func handle_motion(global_pos: Vector2) -> void:
	if !is_blocking():
		return
	var found := -1
	for index in _buttons.size():
		if _button_rect(index).has_point(global_pos):
			found = index
			break
	if found != _hover:
		_hover = found
		queue_redraw()


# ---------------------------------------------------------------------------
# 布局与绘制
# ---------------------------------------------------------------------------

func _button_rect(index: int) -> Rect2:
	var visible_rect := get_viewport().get_visible_rect()
	var count := _buttons.size()
	var total := BUTTON_SIZE.y * count + BUTTON_GAP * (count - 1)
	# 竖排居中，整体略低于画面正中（上面留给标题）
	var top := visible_rect.position.y + (visible_rect.size.y - total) * 0.5 + 14.0
	return Rect2(
		Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - BUTTON_SIZE.x) * 0.5),
			roundf(top + index * (BUTTON_SIZE.y + BUTTON_GAP))),
		BUTTON_SIZE)


func _layout() -> void:
	# 纯 `_draw()` 界面：没有子节点要摆，只需知道可见矩形（每次重绘现算）
	queue_redraw()


func _draw() -> void:
	if !is_blocking():
		return
	var visible_rect := get_viewport().get_visible_rect()
	# 1) 全屏遮罩：既压暗画面，也把"这里不能操作"表达出来
	draw_rect(Rect2(visible_rect.position, visible_rect.size), COLOR_SCRIM, true)
	# 2) 标题（失败那一条用醒目的红色；暂停用普通白）
	var title := tr(_title_key)
	var title_font := Fonts.black()
	var title_size := title_font.get_string_size(
		title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT_SIZE)
	var title_color := COLOR_DEFEAT_TITLE if _state == STATE_DEFEAT else COLOR_BUTTON_TEXT
	var title_pos := Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - title_size.x) * 0.5),
		roundf(visible_rect.position.y + visible_rect.size.y * 0.5 - 16.0))
	draw_string_outline(title_font, title_pos, title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT_SIZE, 3, COLOR_OUTLINE)
	draw_string(title_font, title_pos, title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT_SIZE, title_color)
	# 3) 按钮
	var button_font := Fonts.black()
	for index in _buttons.size():
		var rect := _button_rect(index)
		draw_rect(rect, COLOR_OUTLINE, true)
		var inner := rect.grow(-1.0)
		var fill := COLOR_BUTTON_HOVER if index == _hover else COLOR_BUTTON
		if inner.size.x > 0.0 && inner.size.y > 0.0:
			draw_rect(inner, fill, true)
		var label := tr(_buttons[index][1])
		var text_size := button_font.get_string_size(
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, BUTTON_FONT_SIZE)
		var pos := Vector2(
			roundf(rect.position.x + (rect.size.x - text_size.x) * 0.5),
			roundf(rect.position.y + (rect.size.y + text_size.y * 0.5) * 0.5))
		draw_string_outline(button_font, pos, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, BUTTON_FONT_SIZE, 1, COLOR_OUTLINE)
		draw_string(button_font, pos, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, BUTTON_FONT_SIZE, COLOR_BUTTON_TEXT)


func describe() -> String:
	var names := ["none", "paused", "defeat"]
	return "flow ui: %s" % names[clampi(_state, 0, 2)]
