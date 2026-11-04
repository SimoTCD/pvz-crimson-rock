extends Control

## **主菜单**（第 33 轮新增，路线图 F3）。
##
## ── 布局按业主第 33 轮手绘的草图（原话要点）──────────────────
##   * 左上角**蓝色**：用户信息 + 版本信息，"用户可以在此管理存档"；
##   * 左下角**绿色**：商店、图鉴等；
##   * 右上角**红色**：设置、退出游戏；
##   * 右下角**黄色**：各游戏模式，**从上到下依次是 生存 / 小游戏 / 挑战 / 冒险**，
##     其中**冒险的按钮最大**；
##   * 最初只解锁**冒险**；
##   * 冒险按钮的文案：没玩过 -> "**开始冒险**"（跳到第一关）；
##     玩过 -> "**继续冒险**"并**告诉玩家当前进度**（直接继续）。
##
##   ⚠ 业主明确："草图仅供参考，不应是最终效果的实际呈现" —— 因此这里只保证
##   **四块区域的位置与主次关系**与草图一致，具体色值/圆角/字号都属于可调项
##   （全部集中在下面的常量里，见 `docs/STYLE_GUIDE.md` 第 6.8 节）。
##
## ── 它不做什么 ──────────────────────────────────────────────
##   不认识存档、不认识关卡表：所有文案与"能不能点"都由调用方（`scenes/main.gd`）
##   算好后通过 `refresh()` 塞进来。这样"菜单长什么样"与"进度怎么算"彻底分开。
##
## 实现约定：不使用 class_name，一律通过
##   const MainMenu = preload("res://ui/main_menu.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const TextMetrics = preload("res://core/text_metrics.gd")
## **文字打印的唯一实现**（第 41 轮）：底部提示的绘制走它
const TextDraw = preload("res://core/text_draw.gd")
## **会自己淡出的提示**（第 41 轮）：保持 2.5 秒 + 匀速淡出 0.5 秒
const FadingMessage = preload("res://core/fading_message.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## 警告文本的 `\n` / `\\` 转义（第 40 轮）
const TextEscapes = preload("res://core/text_escapes.gd")
## 确认弹窗里按钮的皮肤（与设置面板同一套）
const UiTheme = preload("res://ui/ui_theme.gd")
## **玩家档案**（第 58 轮：左下角「图鉴」按钮要不要出现，看档案里的功能解锁）
const ProfileManager = preload("res://core/profile_manager.gd")
## **玩法功能记号**（第 58 轮：图鉴 / 商店 / 货币 ……）
const Unlocks = preload("res://core/unlocks.gd")

## 玩家点了某个按钮（参数见下面的 `ACTION_*`）
signal action_requested(action: StringName)

const ACTION_ADVENTURE := &"adventure"
const ACTION_SETTINGS := &"settings"
## **切换语言**（第 39 轮）：按钮的文本是 `中/En`（翻译键 `ui.language.button`），
## 做的事是"换到下一个语言"——**不是**中英对调，见 `core/locales.gd`。
const ACTION_LANGUAGE := &"language"
## 玩家点了"退出"（**第 40 轮起只弹二次确认**，不真的退出）
const ACTION_QUIT := &"quit"
## 玩家在二次确认里点了"确认退出"（第 40 轮）——**只有这个是"真的退出"**
const ACTION_QUIT_CONFIRMED := &"quit_confirmed"
const ACTION_PROFILES := &"profiles"
const ACTION_SHOP := &"shop"
const ACTION_ALMANAC := &"almanac"
const ACTION_ACHIEVEMENT := &"achievement"
const ACTION_SURVIVAL := &"survival"
const ACTION_MINIGAME := &"minigame"
const ACTION_CHALLENGE := &"challenge"

## ── 布局（虚拟像素；480×270 的画布）──────────────────────────
const MARGIN := 8.0
## 左上角的"玩家卡"（用户信息 + 版本）
const CARD_RECT := Rect2(8.0, 8.0, 168.0, 26.0)
## 右上角两个红色按钮的尺寸与间距
const SMALL_BUTTON := Vector2(30.0, 20.0)
const SMALL_GAP := 4.0
## 左下角四个绿色按钮（一排方块）
const SQUARE_SIZE := Vector2(28.0, 28.0)
const SQUARE_GAP := 4.0
## 右侧黄色模式按钮：三个普通 + 一个大的（冒险）
const MODE_WIDTH := 176.0
const MODE_HEIGHT := 20.0
const MODE_GAP := 4.0
const MODE_TOP := 40.0
## 冒险按钮（最大的那个）的尺寸与距屏幕下边缘的位置
const ADVENTURE_SIZE := Vector2(176.0, 44.0)
const ADVENTURE_BOTTOM := 10.0

## ── 配色 ────────────────────────────────────────────────────
const COLOR_CARD := Color(0.18, 0.42, 0.82, 0.97)          ## 蓝：用户/版本
const COLOR_CARD_HOVER := Color(0.24, 0.50, 0.90, 0.97)
const COLOR_GREEN := Color(0.22, 0.68, 0.38, 0.97)         ## 绿：商店/图鉴…
const COLOR_GREEN_HOVER := Color(0.28, 0.78, 0.44, 0.97)
const COLOR_RED := Color(0.78, 0.22, 0.22, 0.97)           ## 红：设置/退出
const COLOR_RED_HOVER := Color(0.88, 0.28, 0.28, 0.97)
## **切换语言**那个按钮（第 39 轮）：刻意**不用**草图上那四种颜色 ——
## 它不是"设置"或"退出"那一类动作，而是一个随时可点的工具按钮；
## 灰蓝与四个区域的色系都不撞，玩家一眼能把它与旁边两个红按钮区分开。
const COLOR_LANG := Color(0.28, 0.40, 0.62, 0.97)
const COLOR_LANG_HOVER := Color(0.35, 0.49, 0.74, 0.97)
const COLOR_YELLOW := Color(0.95, 0.80, 0.18, 0.97)        ## 黄：四个模式
const COLOR_YELLOW_HOVER := Color(1.0, 0.87, 0.30, 0.97)
const COLOR_LOCKED := Color(0.32, 0.30, 0.22, 0.90)        ## 未解锁：暗黄灰
const COLOR_BORDER := Color(0.04, 0.07, 0.04, 0.98)
const COLOR_TEXT := Color(1, 1, 1, 1)
const COLOR_TEXT_DARK := Color(0.08, 0.07, 0.02, 1)
const COLOR_TEXT_DIM := Color(0.80, 0.80, 0.78, 1)
const COLOR_MESSAGE := Color(1.0, 0.85, 0.40, 1.0)

## ⚠ 第 41 轮起**不再用这个常量**：提示改走 `core/fading_message.gd` 的统一规则
##   （保持 2.5 秒 + 匀速淡出 0.5 秒），而且那个规则用的是**厘秒**而不是帧。
##   保留这一行只是为了让"改过什么"一眼可见；确认无人引用后可以删掉。
const MESSAGE_CS := 180

## ── "确认退出"弹窗（第 40 轮）────────────────────────────────
##
## 业主要求："退出游戏时应加弹窗提示二次确认"。
## 本工程的界面全是手绘，因此按第 37 轮定下的结构做（见 HANDOFF 4.21）：
## **覆盖层必须是后加入的子节点** —— 底板与文字由一个 `mouse_filter = IGNORE` 的
## 子节点自己画，按钮与"挡输入"由另一个 `STOP` 的子节点负责。
const CONFIRM_SIZE := Vector2(196.0, 84.0)
const CONFIRM_PADDING := 8.0
const CONFIRM_BUTTON_HEIGHT := 18.0

var _screen_ui = null
## 每个按钮：{"rect": Rect2, "label": String, "sub": String, "action": StringName,
##           "enabled": bool, "color": Color, "hover": Color, "font": int, "sub_font": int}
var _buttons: Array = []
var _hover: int = -1
## 玩家卡上的两行字
var _player_line: String = ""
var _version_line: String = ""
## 底部提示（第 40 轮起支持多行：`\n` 转义 + 自动折行；
## 第 41 轮起是一个**会自己淡出**的提示对象，见 `core/fading_message.gd`）
var _message := FadingMessage.new()
var _message_lines: Array[String] = []
## 上一次 `refresh()` 塞进来的"冒险按钮"三件套。
##
## ⚠ 为什么记下来：`_layout()` 与"GUI 缩放变化"都要重排按钮，而**重排不该改变文案**。
##   以前 `_layout()` 直接调无参的 `rebuild()`，"继续冒险 · 第 1 关"会在窗口一改大小
##   时退回"开始冒险"（第 39 轮顺手修掉）。
var _adventure_label: String = ""
var _adventure_sub: String = ""
var _adventure_enabled: bool = true
## 二次确认弹窗的三个节点（`_confirm` 挡输入 + 承载按钮，`_confirm_frame` 只画底板与文字）
var _confirm: Control = null
var _confirm_frame: Control = null
var _confirm_buttons: Array = []
var _confirm_lines: Array[String] = []
## 菜单里内置按钮用的皮肤（懒建一次，缩放变化时由 `on_gui_scale_changed()` 丢掉重建）
var _theme: Theme = null


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()
	get_viewport().size_changed.connect(_layout)
	set_process(false)
	rebuild()


# ---------------------------------------------------------------------------
# 内容（由 `scenes/main.gd` 填）
# ---------------------------------------------------------------------------

## 重新排按钮与文案。
##
## `adventure` 是调用方算好的字典：
##   `{"label": "开始冒险" / "继续冒险", "sub": "第 1 关 · 已通关 0/1", "enabled": true}`
func refresh(player_line: String, version_line: String, adventure: Dictionary) -> void:
	_player_line = player_line
	_version_line = version_line
	var adventure_label: String = String(adventure.get("label", tr("ui.menu.start_adventure")))
	var adventure_sub: String = String(adventure.get("sub", ""))
	var adventure_enabled: bool = bool(adventure.get("enabled", true))
	_adventure_label = adventure_label
	_adventure_sub = adventure_sub
	_adventure_enabled = adventure_enabled
	rebuild(adventure_label, adventure_sub, adventure_enabled)


## **左下角那几个小方块，按"功能解锁"过滤之后的样子**（第 58 轮新增）。
##
## 业主要求：*"图鉴功能不解锁"* —— 未解锁时主菜单上**不该**出现图鉴入口。
## 这里返回 `[翻译键, 动作]` 的列表；`rebuild()` 直接按它建按钮，
## 因此"哪些方块存在"这件事**只有这一处**。
##
## ⚠ 读的是 `ProfileManager.active()`（当前档案）。主菜单每次 `refresh()` 都会重建，
##   所以玩家在关卡里解锁了图鉴之后回到主菜单，这里会立刻反映出来
##   （`scenes/main.gd::_show_main_menu()` 会调 `_refresh_menu()`）。
func _visible_squares() -> Array:
	var all: Array = [
		["ui.menu.shop", ACTION_SHOP],
		["ui.menu.almanac", ACTION_ALMANAC],
		["ui.menu.achievement", ACTION_ACHIEVEMENT],
		["ui.menu.more", ACTION_SHOP],
	]
	if _is_feature_unlocked(Unlocks.ALMANAC):
		return all
	# 图鉴没解锁 -> 去掉那一格（其余保持原顺序）
	var result: Array = []
	for item in all:
		if String(item[1]) == ACTION_ALMANAC:
			continue
		result.append(item)
	return result


## **某个玩法功能解锁了吗**（当前档案；没有档案时按**未解锁**处理）。
func _is_feature_unlocked(feature_id) -> bool:
	var profile = ProfileManager.active()
	if profile == null:
		return false
	if not profile.has_method("is_feature_unlocked"):
		return false
	return bool(profile.is_feature_unlocked(feature_id))


## 重建按钮表（尺寸随可见范围变化时也要重算）
##
## ── GUI 缩放（第 39 轮）──────────────────────────────────────
##   本界面所有**几何量**（按钮尺寸、间距、边距、按钮内文字的边距）都要乘
##   `ScreenUiLayer.scale_of(_screen_ui)`；字号本来就走 `_screen_ui.font_size()`。
##   于是"用户界面缩放"变大时，按钮与里面的字一起变大，而不是"字撑破按钮"。
func rebuild(adventure_label := "", adventure_sub := "", adventure_enabled := true) -> void:
	var visible_rect := get_viewport().get_visible_rect()
	var size: Vector2 = visible_rect.size
	var k := ScreenUiLayer.scale_of(_screen_ui)
	_buttons.clear()
	# ⚠ 三处都显式标 `int`：三元表达式的一支是无类型引用（`_screen_ui`），
	#   而本工程把"从 Variant 推断类型"当作解析错误。
	var regular: int = 8 if _screen_ui == null else _screen_ui.font_size(8)
	var small: int = 6 if _screen_ui == null else _screen_ui.font_size(6)
	var big: int = 12 if _screen_ui == null else _screen_ui.font_size(12)

	# ── 左上：玩家卡 ──────────────────────────────────────
	_buttons.append(_button(_scaled_rect(CARD_RECT, k), "", "", ACTION_PROFILES, true,
		COLOR_CARD, COLOR_CARD_HOVER, small, small))

	# ── 右上：**语言 / 设置 / 退出**（第 39 轮在设置左侧加了语言按钮）──
	var right := size.x - MARGIN * k
	var small_size := SMALL_BUTTON * k
	var small_gap := SMALL_GAP * k
	var quit_rect := Rect2(Vector2(right - small_size.x, MARGIN * k), small_size)
	var settings_rect := Rect2(
		Vector2(right - small_size.x * 2.0 - small_gap, MARGIN * k), small_size)
	var language_rect := Rect2(
		Vector2(right - small_size.x * 3.0 - small_gap * 2.0, MARGIN * k), small_size)
	# 语言按钮放在**最左**（业主："在设置按钮的左侧"）。文案来自翻译键，
	# 而"点它做什么"是"换到下一个语言"（`GameSettings.toggle_language()`）。
	_buttons.append(_button(language_rect, tr("ui.language.button"), "",
		ACTION_LANGUAGE, true, COLOR_LANG, COLOR_LANG_HOVER, small, small))
	_buttons.append(_button(settings_rect, tr("ui.menu.settings"), "",
		ACTION_SETTINGS, true, COLOR_RED, COLOR_RED_HOVER, small, small))
	_buttons.append(_button(quit_rect, tr("ui.menu.quit"), "",
		ACTION_QUIT, true, COLOR_RED, COLOR_RED_HOVER, small, small))

	# ── 左下：商店 / 图鉴 / 成就 / 更多（占位）─────────────
	# ⚠ **第 58 轮：「图鉴」按钮受功能解锁约束**（业主：*"图鉴功能不解锁"*）。
	#   未解锁时这一格**不建按钮**（而不是建一个灰的）—— 主菜单左下是几个小方块，
	#   少一个会让后面的左移，这与业主"未解锁就当它不存在"的观感一致。
	#   将来若业主要改成"灰着但可见"，改这一处即可（见 `_visible_squares()`）。
	var squares := _visible_squares()
	var square := SQUARE_SIZE * k
	var bottom := size.y - MARGIN * k - square.y
	for index in squares.size():
		var rect := Rect2(Vector2(MARGIN * k + index * (square.x + SQUARE_GAP * k), bottom),
			square)
		_buttons.append(_button(rect, tr(String(squares[index][0])), "",
			squares[index][1], true, COLOR_GREEN, COLOR_GREEN_HOVER, small, small))

	# ── 右侧：四个模式（生存 / 小游戏 / 挑战 / 冒险）────────
	var mode_width := MODE_WIDTH * k
	var mode_height := MODE_HEIGHT * k
	var mode_x := size.x - MARGIN * k - mode_width
	var modes := [
		["ui.menu.survival", ACTION_SURVIVAL],
		["ui.menu.minigame", ACTION_MINIGAME],
		["ui.menu.challenge", ACTION_CHALLENGE],
	]
	for index in modes.size():
		var rect := Rect2(
			Vector2(mode_x, MODE_TOP * k + index * (mode_height + MODE_GAP * k)),
			Vector2(mode_width, mode_height))
		# 未解锁：暗色 + 副标题写"未开放"（点了会有提示，不是静默无效）
		_buttons.append(_button(rect, tr(String(modes[index][0])),
			tr("ui.menu.locked"), modes[index][1], false,
			COLOR_LOCKED, COLOR_LOCKED, regular, small))
	var adventure_size := ADVENTURE_SIZE * k
	var adventure_rect := Rect2(
		Vector2(mode_x, size.y - ADVENTURE_BOTTOM * k - adventure_size.y), adventure_size)
	_buttons.append(_button(adventure_rect,
		adventure_label if adventure_label != "" else tr("ui.menu.start_adventure"),
		adventure_sub, ACTION_ADVENTURE, adventure_enabled,
		COLOR_YELLOW, COLOR_YELLOW_HOVER, big, regular))
	queue_redraw()


## 把一个"设计尺寸"的矩形按 GUI 缩放放大（位置也乘 —— 调用方给的都是左上角锚定的值）
func _scaled_rect(rect: Rect2, k: float) -> Rect2:
	return Rect2(rect.position * k, rect.size * k)


func _button(rect: Rect2, label: String, sub: String, action: StringName, enabled: bool,
		color: Color, hover: Color, font: int, sub_font: int) -> Dictionary:
	return {
		"rect": rect, "label": label, "sub": sub, "action": action, "enabled": enabled,
		"color": color, "hover": hover, "font": font, "sub_font": sub_font,
	}


## 底部提示（"该模式尚未开放" / "已保存" 之类）。
##
## ⚠ 第 41 轮改成与卡槽下方那行提示**同一条规则**（业主："目前的阳光不足、
##   冷却时间未到等其他提示也请一并修改成这个原则"）：保持 2.5 秒 + 匀速淡出 0.5 秒。
##   顺带修掉一个老毛病：原来 `MESSAGE_CS` 是**按帧**减 1 的（每帧一步），
##   在 60 fps 下实际显示 3 秒而不是 1.8 秒 —— 现在走 `FadingMessage` 的**厘秒**。
##
## ⚠ 第 40 轮起支持**多行**（业主："警告文本全部支持多行"）：`\n` 是显式换行，
##   太长会被自动折行（见 `_wrap_message()`）。
func show_message(text: String) -> void:
	_message.show(text)
	_message_lines = _wrap_message(text, _message_max_width())
	# 只在"真的有提示"这段时间里跑 `_process`（省掉空闲时每帧一次回调）
	set_process(true)
	queue_redraw()


## 提示文本允许的最大宽度（屏幕宽的 80%，与"大字号演出"同一套口径）
func _message_max_width() -> float:
	return get_viewport().get_visible_rect().size.x * 0.8


## 按 `\n` 换行 + 按字符折行（第 40 轮；与设置面板的 `_wrap_text()` 同一套做法）
func _wrap_message(text: String, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	var font := Fonts.black()
	var size: int = 8 if _screen_ui == null else _screen_ui.font_size(8)
	for paragraph in TextEscapes.lines(text):
		if paragraph == "":
			lines.append("")
			continue
		if font == null:
			lines.append(paragraph)
			continue
		var line := ""
		for index in paragraph.length():
			var ch := paragraph.substr(index, 1)
			var candidate := line + ch
			if line != "" and TextMetrics.advance_width(font, candidate, size) > max_width:
				lines.append(line)
				line = ch
			else:
				line = candidate
		lines.append(line)
	return lines


# ---------------------------------------------------------------------------
# "确认退出"弹窗（第 40 轮）
# ---------------------------------------------------------------------------

## 玩家点了"退出" -> 弹二次确认（业主要求："退出游戏时应加弹窗提示二次确认"）。
func show_quit_confirm() -> void:
	_close_confirm()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	_confirm_lines = _wrap_message(tr("ui.menu.quit_confirm"),
		CONFIRM_SIZE.x * k - CONFIRM_PADDING * 2.0 * k)
	_confirm = Control.new()
	_confirm.name = "QuitConfirm"
	# 覆盖整屏 + STOP：既挡住"点到菜单按钮"，也挡住"点到外面"（点外面 = 什么都不做）
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.z_index = 200
	add_child(_confirm)
	_confirm_frame = Control.new()
	_confirm_frame.name = "Frame"
	_confirm_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_frame.draw.connect(_draw_confirm_frame)
	_confirm.add_child(_confirm_frame)
	_confirm.add_child(_make_confirm_button(tr("ui.menu.quit_yes"), ACTION_QUIT_CONFIRMED))
	_confirm.add_child(_make_confirm_button(tr("ui.menu.quit_cancel"), &"cancel_quit"))
	_layout_confirm()
	queue_redraw()


## 弹窗里的一个按钮。`action` = `ACTION_QUIT_CONFIRMED` 时"真的退出"，其余只是关掉弹窗。
func _make_confirm_button(label: String, action: StringName) -> Button:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0.0, CONFIRM_BUTTON_HEIGHT * k)
	button.theme = _menu_theme()
	button.pressed.connect(func():
		_close_confirm()
		if action == ACTION_QUIT_CONFIRMED:
			action_requested.emit(ACTION_QUIT_CONFIRMED))
	_confirm_buttons.append(button)
	return button


## 弹窗还开着吗（自测与调用方用）
func is_confirming() -> bool:
	return _confirm != null


func _close_confirm() -> void:
	if _confirm != null:
		_confirm.queue_free()
		_confirm = null
	_confirm_frame = null
	_confirm_buttons.clear()
	_confirm_lines.clear()
	queue_redraw()


## 菜单里的按钮需要一套皮肤（内置 `Button` 默认是引擎灰）——与设置面板共用 `UiTheme`。
## 主题只在缩放变化时重建一次（`_theme` 缓存），不要在每次建按钮时重造。
func _menu_theme() -> Theme:
	if _theme == null:
		var size: int = 8 if _screen_ui == null else _screen_ui.font_size(8)
		_theme = UiTheme.build(size, ScreenUiLayer.scale_of(_screen_ui))
	return _theme


func _confirm_rect() -> Rect2:
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var size := CONFIRM_SIZE * k
	return Rect2(
		Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - size.x) * 0.5),
			roundf(visible_rect.position.y + (visible_rect.size.y - size.y) * 0.5)),
		size)


func _layout_confirm() -> void:
	if _confirm == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var screen := get_viewport().get_visible_rect().size
	_confirm.position = Vector2.ZERO
	_confirm.size = screen
	if _confirm_frame != null:
		_confirm_frame.position = Vector2.ZERO
		_confirm_frame.size = screen
		_confirm_frame.queue_redraw()
	var rect := _confirm_rect()
	var count := _confirm_buttons.size()
	if count == 0:
		return
	var gap := 4.0 * k
	var button_width := (rect.size.x - CONFIRM_PADDING * 2.0 * k - gap * float(count - 1)) \
		/ float(count)
	var button_y := rect.position.y + rect.size.y - CONFIRM_PADDING * k \
		- CONFIRM_BUTTON_HEIGHT * k
	for index in count:
		var button: Button = _confirm_buttons[index]
		button.position = Vector2(
			rect.position.x + CONFIRM_PADDING * k + float(index) * (button_width + gap),
			button_y)
		button.size = Vector2(button_width, CONFIRM_BUTTON_HEIGHT * k)


## 画弹窗的遮罩、底板与文字（挂在 `_confirm_frame` 的 `draw` 信号上）
func _draw_confirm_frame() -> void:
	if _confirm_frame == null or _confirm_lines.is_empty():
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	_confirm_frame.draw_rect(Rect2(Vector2.ZERO, _confirm_frame.size),
		Color(0, 0, 0, 0.55), true)
	var rect := _confirm_rect()
	_confirm_frame.draw_rect(rect, Color(0.12, 0.14, 0.18, 0.97), true)
	_confirm_frame.draw_rect(rect, COLOR_BORDER, false, maxf(1.0, 2.0 * k))
	var font := Fonts.black()
	if font == null:
		return
	var size: int = 8 if _screen_ui == null else _screen_ui.font_size(8)
	var y := rect.position.y + CONFIRM_PADDING * k + font.get_ascent(size)
	for line in _confirm_lines:
		var half := TextMetrics.optical_half_width(font, line, size)
		var pos := Vector2(roundf(rect.position.x + rect.size.x * 0.5 - half), roundf(y))
		_confirm_frame.draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			size, 1, COLOR_BORDER)
		_confirm_frame.draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			COLOR_TEXT)
		y += float(size) + 3.0 * k


func message() -> String:
	return _message.text


## 让调用方（自测）能问"现在有哪些按钮、分别干什么"
func button_actions() -> Array:
	var actions: Array = []
	for item in _buttons:
		actions.append(item["action"])
	return actions


func button_rect(action: StringName) -> Rect2:
	for item in _buttons:
		if item["action"] == action:
			return item["rect"]
	return Rect2()


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var found := _index_at((event as InputEventMouseMotion).position)
		if found != _hover:
			_hover = found
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	var index := _index_at(mouse.position)
	if index < 0:
		return
	var item: Dictionary = _buttons[index]
	# 未解锁的按钮**也要发信号** —— 由调用方给出"该模式尚未开放"的提示。
	# 静默无效的按钮是最糟的交互（玩家不知道是没做还是没点到）。
	action_requested.emit(item["action"])
	accept_event()


func _index_at(pos: Vector2) -> int:
	for index in _buttons.size():
		if (_buttons[index]["rect"] as Rect2).has_point(pos):
			return index
	return -1


func _process(delta: float) -> void:
	# 提示的寿命走真实时间（厘秒）：见 `core/fading_message.gd`
	if not _message.is_visible():
		set_process(false)
		return
	_message.age(delta * 100.0)
	queue_redraw()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _layout() -> void:
	size = get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	# ⚠ 用记住的那三件套重排：重排**不该改变文案**（见 `_adventure_label` 的说明）
	rebuild(_adventure_label, _adventure_sub, _adventure_enabled)


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）。
## 按钮尺寸与间距都要按新倍率重算；确认弹窗里的按钮皮肤与位置也一样。
func on_gui_scale_changed() -> void:
	_theme = null
	_layout()
	# 弹窗里是**内置按钮**：尺寸与皮肤都要按新倍率重造（重建一次最省事）
	if _confirm != null:
		show_quit_confirm()


## 关掉二次确认弹窗（调用方在"要离开主菜单"时调，例如进关 / 换语言重建）
func close_confirm() -> void:
	_close_confirm()


func _draw() -> void:
	var font := Fonts.black()
	if font == null:
		return
	for index in _buttons.size():
		_draw_button(_buttons[index], index == _hover, font)
	_draw_card_text(font)
	_draw_message(font)


func _draw_button(item: Dictionary, hovered: bool, font: Font) -> void:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var rect: Rect2 = item["rect"]
	var enabled: bool = item["enabled"]
	var fill: Color = item["hover"] if (hovered and enabled) else item["color"]
	if not enabled and hovered:
		fill = fill.lightened(0.12)     # 未解锁也能看出"鼠标在这里"
	draw_rect(rect, COLOR_BORDER, true)
	var inner := rect.grow(-1.0 * k)
	if inner.size.x > 0.0 and inner.size.y > 0.0:
		draw_rect(inner, fill, true)
	var label: String = item["label"]
	var sub: String = item["sub"]
	var font_size: int = item["font"]
	var sub_font: int = item["sub_font"]
	var text_color := COLOR_TEXT
	# 黄底（模式按钮）用深色字，否则看不清
	if fill.r > 0.6 and fill.g > 0.6 and fill.b < 0.5:
		text_color = COLOR_TEXT_DARK
	if not enabled:
		text_color = COLOR_TEXT_DIM
	# 主标题（有副标题时整体上移，给副标题让位）
	#
	# ⚠ 第 33 轮实机截图修的两处几何：
	#   ① 副标题的基线原来写成 `rect.bottom − 3 + sub_font×0.5`，**跑到了按钮外面**
	#      （"开始冒险"下面那行"第 1 关"压在按钮下边缘上）；
	#   ② 主标题上移量太小，两行会叠在一起。
	#   现在：副标题基线固定在按钮内下缘上方 4 像素（× GUI 缩放），主标题按副标题字号上移。
	var lift := 0.0
	if sub != "":
		lift = float(sub_font) * 0.9
	var sub_baseline := rect.position.y + rect.size.y - 4.0 * k
	if label != "":
		var half := TextMetrics.optical_half_width(font, label, font_size)
		var pos := Vector2(
			roundf(rect.position.x + rect.size.x * 0.5 - half),
			roundf(rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5
				+ font.get_ascent(font_size) - lift))
		draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, maxi(1, int(round(k))), COLOR_BORDER)
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)
	if sub != "":
		var sub_half := TextMetrics.optical_half_width(font, sub, sub_font)
		var sub_pos := Vector2(
			roundf(rect.position.x + rect.size.x * 0.5 - sub_half),
			roundf(sub_baseline))
		draw_string_outline(font, sub_pos, sub, HORIZONTAL_ALIGNMENT_LEFT, -1,
			sub_font, maxi(1, int(round(k))), COLOR_BORDER)
		draw_string(font, sub_pos, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_font, text_color)


## 左上角那张卡上的两行字（玩家名 + 进度 / 版本）
func _draw_card_text(font: Font) -> void:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var rect := _scaled_rect(CARD_RECT, k)
	var small: int = 6 if _screen_ui == null else _screen_ui.font_size(6)
	var pos_x := roundf(rect.position.x + 4.0 * k)
	if _player_line != "":
		var pos := Vector2(pos_x, roundf(rect.position.y + 4.0 * k + font.get_ascent(small)))
		draw_string_outline(font, pos, _player_line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			small, 1, COLOR_BORDER)
		draw_string(font, pos, _player_line, HORIZONTAL_ALIGNMENT_LEFT, -1, small, COLOR_TEXT)
	if _version_line != "":
		var pos2 := Vector2(pos_x, roundf(rect.position.y + rect.size.y - 3.0 * k))
		draw_string_outline(font, pos2, _version_line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			small, 1, COLOR_BORDER)
		draw_string(font, pos2, _version_line, HORIZONTAL_ALIGNMENT_LEFT, -1, small,
			COLOR_TEXT_DIM)


## 底部提示（第 40 轮起**支持多行**：`\n` 显式换行 + 太长自动折行，居中叠放）
##
## 第 41 轮：文字走 `TextDraw`（唯一实现）、行距走 `TextDraw.line_advance()`、
## 整块按 `FadingMessage.alpha()` 淡出。
func _draw_message(font: Font) -> void:
	if font == null or not _message.is_visible() or _message_lines.is_empty():
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var size: int = 8 if _screen_ui == null else _screen_ui.font_size(8)
	# ⚠ 行距用 `TextDraw.line_advance()`、**不再乘 `k`**：`size` 已经是"乘过倍率的
	#   屏幕字号"，再乘一次会把行距放大成两倍多（第 41 轮顺手修掉的老毛病）。
	var line_height := TextDraw.line_advance(size)
	var visible_rect := get_viewport().get_visible_rect()
	var center_x := visible_rect.position.x + visible_rect.size.x * 0.5
	var y := roundf(visible_rect.position.y + visible_rect.size.y * 0.5
		- line_height * float(_message_lines.size() - 1) * 0.5)
	var alpha := _message.alpha()
	var fill := COLOR_MESSAGE
	fill.a *= alpha
	var outline := COLOR_BORDER
	outline.a *= alpha
	for line in _message_lines:
		TextDraw.draw_centered_on(self, font, line, center_x, y, size,
			fill, maxi(1, int(round(2.0 * k))), outline)
		y += line_height


## 调试读数
func describe() -> String:
	return "main menu buttons=%d player=%s" % [_buttons.size(), _player_line]
