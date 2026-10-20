extends Control

## **暂停 / 失败 / 通关界面**（第 31 轮新增，第 33 轮扩成三个状态）。
##
## ── 三个状态 ────────────────────────────────────────────────
##
## | 状态 | 什么时候 | 界面长什么样 |
## |---|---|---|
## | `STATE_PAUSED` | 玩家按 `ESC` / 空格 / 点右上角暂停 | 遮罩 + "游戏已暂停" + **常规设置面板**（面板自带"重玩当前关卡 / 保存并退出当前关卡 / 回到游戏"） |
## | `STATE_DEFEAT` | 僵尸成功入侵房屋（7.4） | 遮罩 + "僵尸吃掉了你的脑子！" + 重玩 / 返回主菜单 |
## | `STATE_VICTORY` | 最后一波清场（8.4） | 遮罩 + "关卡完成！" + （有下一关时）下一关 / 重玩本关 / 返回主菜单 |
##
## ── 为什么暂停那一屏改用"内置控件面板"──────────────────────
##   第 33 轮业主给暂停界面加了**常规设置**（音量滑块、下拉框、开关）——
##   手绘滑块/下拉不划算（见 `ui/settings_panel.gd` 的文件头）。
##   因此暂停这一屏由 `ui/settings_panel.gd` 自己画按钮与控件，
##   本类只负责"遮罩 + 标题 + 状态"，以及把面板的动作转发成 `action_requested`。
##   失败 / 通关两屏仍然是手绘按钮（第 31 轮的做法，业主已经验收过观感）。
##
## ── 鼠标事件为什么在暂停时不"吃掉"────────────────────────────
##   `Battle._handle_ui_input()` 会把鼠标事件交给本界面。暂停时里面是**真控件**，
##   它们要靠 GUI 系统（`_gui_input`）才能收到点击；如果本界面先把事件标记成
##   "已处理"，控件就永远收不到。因此约定：
##
##     * `consumes_mouse()` 为 true（失败 / 通关，手绘按钮）-> 事件交给 `handle_click()`；
##     * 为 false（暂停）-> **不要消费**，让 GUI 把事件派给设置面板里的控件。
##
##   两种情况都**不会漏到草坪上**：本类与设置面板都是全屏的
##   `MOUSE_FILTER_STOP` 控件，点在空白处会被它们吃掉。
##
## 实现约定：不使用 class_name，一律通过
##   const GameFlowUi = preload("res://ui/game_flow_ui.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const Fonts = preload("res://core/fonts.gd")
const BigTextBanner = preload("res://ui/big_text_banner.gd")
## 第 55 轮：暂停界面开设置面板前要问一句"教程关解决了吗"（决定两行的可见性）
const ProfileManager = preload("res://core/profile_manager.gd")
## 暂停那一屏的常规设置（第 33 轮）
const SettingsPanel = preload("res://ui/settings_panel.gd")

## 玩家按了某个按钮（参数：`ACTION_*`）
signal action_requested(action: StringName)
## 玩家在设置面板里改了某项设置（参数：字段名；本类只转发，应用与落盘是调用方的事）
signal settings_changed(field: StringName)

const ACTION_RESUME := &"resume"
const ACTION_RESTART := &"restart"
## 保存并退出当前关卡 -> 回主菜单（第 33 轮）
const ACTION_SAVE_QUIT := &"save_quit"
## 返回主菜单（不额外保存；进度在进关时就已记下）
const ACTION_MENU := &"menu"
## 进入下一关（只有通关界面会出现）
const ACTION_NEXT_LEVEL := &"next_level"

## 界面状态
const STATE_NONE := 0
const STATE_PAUSED := 1
const STATE_DEFEAT := 2
const STATE_VICTORY := 3

## ── 颜色 ────────────────────────────────────────────────────
const COLOR_SCRIM := Color(0, 0, 0, 0.62)
const COLOR_BUTTON := Color(0.20, 0.22, 0.26, 0.95)
const COLOR_BUTTON_HOVER := Color(0.32, 0.35, 0.40, 0.95)
const COLOR_OUTLINE := Color(0.04, 0.07, 0.04, 0.95)
const COLOR_BUTTON_TEXT := Color(1, 1, 1, 1)
## 失败标题用**与两个演出动画同一套观感**（粗描边、醒目）
const COLOR_DEFEAT_TITLE := Color(0.95, 0.15, 0.10, 1)
## 通关标题用金色（与卡槽选中、铲子选中同一个色系）
const COLOR_VICTORY_TITLE := Color(1.0, 0.86, 0.25, 1)

## ── 布局（虚拟像素）──────────────────────────────────────────
const BUTTON_SIZE := Vector2(120.0, 18.0)
const BUTTON_GAP := 5.0
const TITLE_FONT_SIZE := 18
const BUTTON_FONT_SIZE := 8
## 副标题（进度摘要 / 提示）的字号与距标题的距离
const SUB_FONT_SIZE := 8
const SUB_GAP := 8.0

var _screen_ui = null
var _state: int = STATE_NONE
## 按钮的矩形与"这个按钮干什么"
var _buttons: Array = []
## 鼠标悬停在哪一个（用于变色反馈）
var _hover: int = -1
## 当前标题的国际化键
var _title_key: String = "ui.pause.title"
## 副标题（直接是给玩家看的文字；空 = 不显示）
var _subtitle: String = ""
## 暂停那一屏的常规设置面板
var _settings_panel = null


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	# 暂停/失败/通关界面必须**始终处理输入**：虽然本项目不用 `tree.paused`，
	# 但保留 ALWAYS 让"将来若改用 tree.paused"时本界面不会跟着一起冻住。
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 常规设置面板（挂在暂停这一屏里面，由它自己画按钮与控件）
	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.setup(_screen_ui)
	_settings_panel.changed.connect(_on_settings_changed)
	_settings_panel.action_requested.connect(_on_settings_action)
	add_child(_settings_panel)
	_layout()
	get_viewport().size_changed.connect(_layout)


func state() -> int:
	return _state


## 这个界面现在是否在**拦住**游戏（Battle 用它决定要不要跳过每步推进与输入）
func is_blocking() -> bool:
	return _state != STATE_NONE


## **鼠标事件要不要交给 `handle_click()`**（见文件头的说明）
##
## 失败 / 通关用手绘按钮 -> 要；暂停里面是真控件 -> 不要（否则控件收不到点击）。
func consumes_mouse() -> bool:
	return _state == STATE_DEFEAT or _state == STATE_VICTORY


## 常规设置面板（自测要问"面板开着吗"）
func settings_panel():
	return _settings_panel


## 当前这一屏有没有某个按钮（自测用；例如"只有一关时不该有下一关按钮"）
func has_action(action: StringName) -> bool:
	for entry in _buttons:
		if entry[0] == action:
			return true
	return false


# ---------------------------------------------------------------------------
# 三个状态
# ---------------------------------------------------------------------------

## 显示暂停界面（第 33 轮起：里面是常规设置面板）
func show_paused() -> void:
	_open(STATE_PAUSED, [], "ui.pause.title", "")
	if _settings_panel != null:
		# 第 55 轮：「跳过教程关」那一行只在主菜单模式建；而「继续冒险时」在
		# 正式冒险**未**解锁时也不建 —— 两者都要求打开面板前先设好判据
		var profile = ProfileManager.active()
		_settings_panel.set_tutorial_resolved(
			profile != null and profile.is_formal_adventure_unlocked())
		_settings_panel.open(SettingsPanel.MODE_PAUSE)


## 显示失败界面
func show_defeat(title_key: String = "ui.defeat.title", subtitle := "") -> void:
	if _settings_panel != null:
		_settings_panel.close_panel()
	_open(STATE_DEFEAT, [
		[ACTION_RESTART, "ui.pause.restart"],
		[ACTION_MENU, "ui.flow.back_to_menu"],
	], title_key, subtitle)


## 显示通关界面。
##
## `subtitle` 是给玩家看的进度摘要（由调用方拼好，例如"已通关 1/1 关"）；
## `has_next` 为 false 时不显示"下一关"按钮（本关就是最后一关）。
func show_victory(subtitle := "", has_next := false) -> void:
	if _settings_panel != null:
		_settings_panel.close_panel()
	var buttons: Array = []
	if has_next:
		buttons.append([ACTION_NEXT_LEVEL, "ui.flow.next_level"])
	buttons.append([ACTION_RESTART, "ui.pause.restart"])
	buttons.append([ACTION_MENU, "ui.flow.back_to_menu"])
	_open(STATE_VICTORY, buttons, "ui.victory.title", subtitle)


## 收起来
func close() -> void:
	_state = STATE_NONE
	_title_key = "ui.pause.title"
	_subtitle = ""
	visible = false
	_hover = -1
	if _settings_panel != null:
		_settings_panel.close_panel()
	queue_redraw()


func _open(state_value: int, buttons: Array, title_key: String, subtitle := "") -> void:
	_state = state_value
	_title_key = title_key
	_subtitle = subtitle
	_buttons = buttons
	_hover = -1
	visible = true
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

## 处理一次点击（**只有失败 / 通关两屏会走到这里**，见 `consumes_mouse()`）。
## 返回是否吃掉了这次点击。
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


## 设置面板里的动作 -> 本界面的动作（外面对接的口径只有一套）
func _on_settings_action(action: StringName) -> void:
	action_requested.emit(action)


func _on_settings_changed(field: StringName) -> void:
	settings_changed.emit(field)


# ---------------------------------------------------------------------------
# 布局与绘制
# ---------------------------------------------------------------------------

func _button_rect(index: int) -> Rect2:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var visible_rect := get_viewport().get_visible_rect()
	var count := _buttons.size()
	var button_size := BUTTON_SIZE * k
	var button_gap := BUTTON_GAP * k
	var total := button_size.y * count + button_gap * maxi(0, count - 1)
	# 竖排居中，整体略低于画面正中（上面留给标题）
	var top := visible_rect.position.y + (visible_rect.size.y - total) * 0.5 + 14.0 * k
	return Rect2(
		Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - button_size.x) * 0.5),
			roundf(top + index * (button_size.y + button_gap))),
		button_size)


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）：
## 失败 / 通关那一屏的按钮与标题都要按新倍率重排。
func on_gui_scale_changed() -> void:
	_layout()


func _layout() -> void:
	# ⚠ 必须铺满可见范围：本控件靠"覆盖全屏 + MOUSE_FILTER_STOP"来吃掉
	#   "点在按钮外面"的点击（否则那些点击会漏到草坪上）。
	var visible_rect := get_viewport().get_visible_rect()
	position = visible_rect.position
	size = visible_rect.size
	queue_redraw()


## 界面缩放变了之后让设置面板按新字号重建（Battle 在设置变化时调）
func rebuild_settings_for_scale() -> void:
	if _settings_panel != null and _settings_panel.is_open():
		_settings_panel.rebuild_for_scale()


func _draw() -> void:
	if !is_blocking():
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	# 字号一律走 `_screen_ui.font_size()`（它 = 设计字号 × 用户界面缩放）
	var title_size_px: int = TITLE_FONT_SIZE if _screen_ui == null \
		else _screen_ui.font_size(TITLE_FONT_SIZE)
	var sub_size_px: int = SUB_FONT_SIZE if _screen_ui == null \
		else _screen_ui.font_size(SUB_FONT_SIZE)
	var button_size_px: int = BUTTON_FONT_SIZE if _screen_ui == null \
		else _screen_ui.font_size(BUTTON_FONT_SIZE)
	var outline := maxi(1, int(round(k)))
	var visible_rect := get_viewport().get_visible_rect()
	# 1) 全屏遮罩：既压暗画面，也把"这里不能操作"表达出来
	draw_rect(Rect2(visible_rect.position, visible_rect.size), COLOR_SCRIM, true)
	# 2) 标题（失败红 / 通关金 / 暂停白）
	#
	# ⚠ 暂停那一屏**不画标题**：它里面是常规设置面板（自己带"常规设置"标题），
	#   而面板底色是 97% 不透明 —— 画了会在面板上方看到一层"游戏已暂停"的鬼影
	#   （第 33 轮实机截图发现）。
	var show_title: bool = _state != STATE_PAUSED
	var title := tr(_title_key)
	var title_font := Fonts.black()
	var title_size := title_font.get_string_size(
		title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size_px)
	var title_color := COLOR_BUTTON_TEXT
	if _state == STATE_DEFEAT:
		title_color = COLOR_DEFEAT_TITLE
	elif _state == STATE_VICTORY:
		title_color = COLOR_VICTORY_TITLE
	var title_pos := Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - title_size.x) * 0.5),
		roundf(visible_rect.position.y + visible_rect.size.y * 0.5 - 24.0 * k))
	if show_title:
		draw_string_outline(title_font, title_pos, title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_size_px, 3 * outline, COLOR_OUTLINE)
		draw_string(title_font, title_pos, title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_size_px, title_color)
	# 2b) 副标题（进度摘要 / 提示）——放在标题下面
	if _subtitle != "":
		var sub_size := title_font.get_string_size(
			_subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size_px)
		var sub_pos := Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - sub_size.x) * 0.5),
			roundf(title_pos.y + (SUB_GAP + TITLE_FONT_SIZE * 0.5) * k))
		draw_string_outline(title_font, sub_pos, _subtitle,
			HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size_px, 2 * outline, COLOR_OUTLINE)
		draw_string(title_font, sub_pos, _subtitle,
			HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size_px, COLOR_BUTTON_TEXT)
	# 3) 按钮（只有失败 / 通关两屏有；暂停那一屏由设置面板自己画）
	var button_font := Fonts.black()
	for index in _buttons.size():
		var rect := _button_rect(index)
		draw_rect(rect, COLOR_OUTLINE, true)
		var inner := rect.grow(-1.0 * k)
		var fill := COLOR_BUTTON_HOVER if index == _hover else COLOR_BUTTON
		if inner.size.x > 0.0 && inner.size.y > 0.0:
			draw_rect(inner, fill, true)
		var label := tr(_buttons[index][1])
		var text_size := button_font.get_string_size(
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, button_size_px)
		var pos := Vector2(
			roundf(rect.position.x + (rect.size.x - text_size.x) * 0.5),
			roundf(rect.position.y + (rect.size.y + text_size.y * 0.5) * 0.5))
		draw_string_outline(button_font, pos, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, button_size_px, outline, COLOR_OUTLINE)
		draw_string(button_font, pos, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, button_size_px, COLOR_BUTTON_TEXT)


func describe() -> String:
	var names := ["none", "paused", "defeat", "victory"]
	return "flow ui: %s%s" % [
		names[clampi(_state, 0, 3)],
		" panel=" + ("open" if _settings_panel != null and _settings_panel.is_open() else "closed")]
