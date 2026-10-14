extends Control

## **常规设置面板**（第 33 轮新增）。
##
## ── 它是谁的界面 ────────────────────────────────────────────
##   同一份面板被**两处**复用（业主第 33 轮的清单里两处都有"常规设置"）：
##
##   | 谁打开它 | 模式 | 除了设置还有什么 |
##   |---|---|---|
##   | 主菜单的"设置"按钮 | `MODE_MENU` | 难度选择、"继续冒险时是否进入选关"下拉、"关闭" |
##   | 暂停界面 | `MODE_PAUSE` | **重玩当前关卡 / 保存并退出当前关卡 / 回到游戏** |
##
##   "写一份、用两处"是有意的：设置项一旦有两份实现，迟早出现"暂停里调了音量、
##   主菜单里显示的却是另一个值"。
##
## ── 分类页签（第 38 轮）──────────────────────────────────────
##   设置项越加越多（第 37 轮电脑上已 12 行），一屏竖排会把面板撑到几乎占满画布高度。
##   第 38 轮把设置按类别拆成几页（音频 / 视频 / 游戏 / 辅助功能），一次只显示一页。
##   页签的建法与切换见 `_add_page()` / `_select_tab()`，分类清单见 `TAB_*` 常量。
##
## ── 设置项从哪来、改了往哪去 ────────────────────────────────
##   面板**只读写 `core/game_settings.gd`**，自己不落盘（落盘是玩家档案的事，
##   只有 `scenes/main.gd` / `gameplay/battle/battle.gd` 知道档案在哪）。
##   每次改动都会发 `changed(field)`，调用方据此"立刻应用 + 存进档案"。
##
## ── 为什么用引擎控件（滑块/下拉/开关）而不是继续手绘 ─────────
##   见 `ui/ui_theme.gd` 的文件头：滑块要"0~100 的任意整数"、下拉要键盘可选，
##   手绘这些属于重复造轮子。面板底板与标题仍然是手绘的。
##
## 实现约定：不使用 class_name，一律通过
##   const SettingsPanel = preload("res://ui/settings_panel.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const TextMetrics = preload("res://core/text_metrics.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const UiTheme = preload("res://ui/ui_theme.gd")
const GameSettings = preload("res://core/game_settings.gd")
const Difficulty = preload("res://core/difficulty.gd")
## 语言清单与"语言自称"的翻译键（第 39 轮）
const Locales = preload("res://core/locales.gd")

## 某个设置变了（参数是字段名，见下面的 `FIELD_*`）
signal changed(field: StringName)
## 面板上的"动作按钮"被按了（暂停模式：重玩 / 保存并退出 / 回到游戏；菜单模式：关闭）
signal action_requested(action: StringName)

## 面板模式
const MODE_MENU := 0
const MODE_PAUSE := 1

## 动作
const ACTION_CLOSE := &"close"
const ACTION_RESUME := &"resume"
const ACTION_RESTART := &"restart"
const ACTION_SAVE_QUIT := &"save_quit"

## 字段名（与 `GameSettings` 的键同名，方便调用方直接转发）
const FIELD_MUSIC := &"music_volume"
const FIELD_MUSIC_ENABLED := &"music_enabled"
const FIELD_SFX := &"sfx_volume"
const FIELD_SFX_ENABLED := &"sfx_enabled"
const FIELD_GUI_SCALE := &"gui_scale_percent"
const FIELD_WORLD_ZOOM := &"world_zoom"
## 语言（第 39 轮）。⚠ 面板**不直接写**这个字段：它调 `GameSettings.set_language()`
## （唯一入口，见 `_on_language_selected()`），这里只用来通知调用方"界面要重建"。
const FIELD_LANGUAGE := &"language"
const FIELD_WINDOW_RESOLUTION := &"window_resolution"
const FIELD_WINDOW_MODE := &"window_mode"
const FIELD_SHOW_HEALTH := &"show_health"
const FIELD_SHOW_DAMAGE := &"show_damage_numbers"
const FIELD_SHOW_COOLDOWN := &"show_card_cooldown"
const FIELD_DIFFICULTY := &"global_difficulty"
const FIELD_CONTINUE_TO_SELECT := &"continue_goes_to_level_select"

## ── 分类页签（第 38 轮）──────────────────────────────────────
##
## 设置项越加越多（第 37 轮电脑上已 12 行），一屏竖排会把面板撑到几乎占满画布高度
## （266 / 270）。第 38 轮把设置项按类别拆成**几页**，一次只显示一页 —— 面板因此
## 能明显变矮，玩家也更容易找。
##
## 分类（业主第 38 轮给的清单）：
##   * `TAB_AUDIO`   音频选项（音乐音量、音效音量）；
##   * `TAB_VIDEO`   视频选项（用户界面缩放、游戏画面缩放、窗口分辨率、全屏模式）；
##   * `TAB_GAME`    游戏选项（难度、继续冒险时进入选关）—— **只有主菜单模式有**
##                   （暂停时改难度对本局无效、也没有"继续冒险"按钮）；
##   * `TAB_ACCESS`  辅助功能（生命值显示、伤害显示、植物卡冷却显示）。
const TAB_AUDIO := 0
const TAB_VIDEO := 1
const TAB_GAME := 2
const TAB_ACCESS := 3

## ── 布局（虚拟像素）──────────────────────────────────────────
##
## ⚠ 下面的数值都是**设计像素**（= "用户界面缩放 100%" 时的值）。
##   真正渲染时整体乘 `ScreenUiLayer.scale_of(_screen_ui)`（见 `_k()`）——
##   第 39 轮业主的要求：GUI 缩放要缩放**所有** GUI，而不只是文字。
##
## 尺寸按**最高的那一页**定：视频页（电脑）有 5 行（用户界面缩放 / 游戏画面缩放 /
## 窗口分辨率 / 全屏模式 / **语言**），是各页里最多的。
##   页签栏(17) + 视频页 5 行(5×17 + 4×2 = 93) + 动作行(20) + 行距(2×2) = 134；
##   再加标题 18、上下留白 16 -> 168 ≤ 178（10 像素余量）。
##
## ── 第 39 轮：面板改成**更接近黄金比例**的形状（业主的要求）──────
##   * 旧值 `336×158` = 2.13（又扁又宽）；
##   * 新值 `288×178` = **1.618 ≈ 黄金比例**（加高 20、收窄 48）。
const PANEL_SIZE := Vector2(288.0, 178.0)
const PADDING := 8.0
const TITLE_HEIGHT := 18.0
## 左边那列"设置名"的宽度（右列是控件）
const LABEL_WIDTH := 104.0
const ROW_HEIGHT := 17.0
const ROW_SEPARATION := 2.0

## "继续冒险"行为下拉的取值：0 = 直接游玩下一关（默认），1 = 进入选关界面。
## 第 38 轮从"开关"改成"下拉"（业主的要求），底层仍是 `continue_goes_to_level_select`。
const CONTINUE_OPTIONS: Array[int] = [0, 1]

## 颜色（与手绘那套一致；面板底板用 UiTheme 的同名常量）
const COLOR_SCRIM := Color(0, 0, 0, 0.62)
const COLOR_BORDER := UiTheme.COLOR_PANEL_BORDER
const COLOR_TITLE := Color(1.0, 0.97, 0.55, 1.0)
const COLOR_VALUE := Color(0.72, 0.75, 0.80, 1.0)

var _screen_ui = null
var _mode: int = MODE_MENU
var _open: bool = false
## 要不要自己画全屏遮罩。
##
## ⚠ 暂停模式下**不要**：那时的面板是挂在 `ui/game_flow_ui.gd` 里面的，而那个界面
##   已经画了一层遮罩与"游戏已暂停"标题 —— 再叠一层会把标题压没、画面也过暗。
##   主菜单模式下它是独立的模态面板，因此自己画遮罩（顺带吃掉"点到面板外面"的点击）。
var _draw_scrim: bool = true
## 正在按程序刷新控件（此时**不要**发 `changed`，否则会与玩家的操作互相打架）
var _refreshing: bool = false
var _theme: Theme = null

var _root_box: VBoxContainer = null
var _title: String = ""

## 每个控件的引用（刷新时用）
var _music_slider: HSlider = null
var _music_check: Button = null
var _music_value: Label = null
var _sfx_slider: HSlider = null
var _sfx_check: Button = null
var _sfx_value: Label = null
var _gui_option: OptionButton = null
var _zoom_option: OptionButton = null
## 语言下拉（第 39 轮）。**两处（主菜单 / 暂停）都有**，因此它建在"视频选项"页
## ——四个页签里只有音频 / 视频 / 辅助功能两处都有，而语言属于显示类设置。
var _language_option: OptionButton = null
## 窗口分辨率（**仅电脑**建这一项，手机上恒为 null）。值列表是**字符串**（"" = 自动）
var _resolution_option: OptionButton = null
var _resolution_options: Array[String] = []
## 全屏模式（**仅电脑**建这一项，手机上恒为 null）
var _window_mode_option: OptionButton = null
var _health_check: Button = null
var _damage_check: Button = null
var _cooldown_check: Button = null
var _difficulty_option: OptionButton = null
## "继续冒险"行为下拉（第 38 轮：从开关改成下拉，见 `ui.settings.continue_to_select`）
var _continue_option: OptionButton = null

## ── 分类页签（第 38 轮）──────────────────────────────────────
## `_tab_ids` / `_page_boxes` / `_tab_buttons` **同一个下标对应同一页**；
## 页签 id 只有 `TAB_*` 四种，但暂停模式没有游戏页，因此数组长度可能小于 4。
var _tab_bar: HBoxContainer = null
var _pages: VBoxContainer = null
var _tab_ids: Array[int] = []
var _tab_buttons: Array[Button] = []
var _page_boxes: Array[VBoxContainer] = []
## 当前选中的页签 id（重建时尽量保留，见 `_select_tab_if_available()`）
var _active_tab: int = TAB_AUDIO

## 已经"提交"（应用 + 落盘）的画面倍数。玩家把一个**可能显得过小**的倍数选进来时，
## 先弹小框问"确认变动 / 撤销变动"；撤销就是回到这个值。
var _world_zoom_committed: int = 0

## ── 窗口分辨率：拖动窗口边框 -> 记为"自定义"的检测（第 37 轮）──────────
## `_known_window_size` = 上一次**已知**的窗口尺寸（打开面板时先记下，
## 之后只有真的被玩家改大改小才算"自定义"，否则一开面板就会把"自动"覆盖掉）；
## `_resize_pending` + `_resize_settle` 是"等拖拽停下来再提交"的防抖。
const WINDOW_RESIZE_SETTLE_FRAMES := 12
var _known_window_size: Vector2i = Vector2i.ZERO
var _resize_pending: Vector2i = Vector2i.ZERO
var _resize_settle: int = 0

## ── 面板内的小提示框 / 小确认框（第 37 轮）─────────────────────
##
## 本工程的界面全是手绘，没有系统对话框，因此这两件事都做成面板内的一个覆盖层：
##   * `POPUP_NOTICE`：只告知（一个"确定"）—— 画面倍数超过设备上限、已自动夹取；
##   * `POPUP_CONFIRM`：要玩家决定（"确认变动" / "撤销变动"）—— 倍数太小。
const POPUP_NOTICE := 1
const POPUP_CONFIRM := 2
## 小框背后再压一层遮罩（比面板的 `COLOR_SCRIM` 更深），让底下的设置行"退后"
const POPUP_SCRIM := Color(0, 0, 0, 0.45)
var _popup: Control = null
## 小框的**底板与文字**画在这里。
## ⚠ 必须是**后加入的子节点**：面板自己的 `_draw()` 画在所有子控件**之下**，
##   直接画在面板上会被下面那一堆设置行盖住（第 37 轮踩过）。
var _popup_frame: Control = null
var _popup_kind: int = 0
var _popup_message: String = ""
var _popup_lines: Array[String] = []
var _popup_buttons: Array = []
## 待确认的画面倍数：`{"value": int, "previous": int}`
var _pending_zoom: Dictionary = {}


## 必须在 add_child() 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	# 只有面板打开时才需要每帧查"窗口有没有被拖动"（见 `_process`）
	set_process(false)
	_rebuild_theme()
	_layout()
	get_viewport().size_changed.connect(_layout)


func is_open() -> bool:
	return _open


func mode() -> int:
	return _mode


# ---------------------------------------------------------------------------
# 打开 / 关闭
# ---------------------------------------------------------------------------

## 打开面板。`mode` 决定要不要显示暂停界面的那三个按钮。
func open(panel_mode: int) -> void:
	_mode = panel_mode
	# 暂停模式挂在 `game_flow_ui` 里面，遮罩由那一层画（见 `_draw_scrim` 的说明）
	_draw_scrim = _mode != MODE_PAUSE
	_title = tr("ui.settings.title")
	_close_popup()
	_build_rows()
	refresh_from_settings()
	# 记下"当前的窗口尺寸"，之后只有真的被改大改小才算"自定义"（见 `_process`）
	_known_window_size = _current_window_size()
	_resize_pending = _known_window_size
	_resize_settle = 0
	set_process(true)
	_open = true
	visible = true
	_layout()
	queue_redraw()


func close_panel() -> void:
	_close_popup()
	set_process(false)
	_open = false
	visible = false
	queue_redraw()


## **界面缩放变了之后**重新造主题并按新字号重建（由调用方在设置变化后调用）
func rebuild_for_scale() -> void:
	_rebuild_theme()
	if _open:
		_build_rows()
		refresh_from_settings()
		_layout()


func _rebuild_theme() -> void:
	var base := ScreenUiLayer.FONT_SIZE_BODY
	# ⚠ 显式标类型：三元表达式的另一支走的是无类型引用（`_screen_ui`），
	#   本工程把"从 Variant 推断类型"当作错误
	var size: int = base if _screen_ui == null else _screen_ui.font_size(base)
	# 主题里的圆角与内边距也跟着 GUI 缩放走（否则按钮变大了、圆角还是 2 像素）
	_theme = UiTheme.build(size, _k())
	_apply_theme()


## **用户界面缩放倍率**（本面板所有几何量的唯一倍率来源，见 `ScreenUiLayer.scale_of()`）
func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _apply_theme() -> void:
	if _theme != null:
		theme = _theme


# ---------------------------------------------------------------------------
# 建行
# ---------------------------------------------------------------------------

func _build_rows() -> void:
	if _root_box != null:
		_root_box.queue_free()
		_root_box = null
	_clear_refs()
	var k := _k()
	_root_box = VBoxContainer.new()
	_root_box.name = "Rows"
	_root_box.add_theme_constant_override("separation", int(round(ROW_SEPARATION * k)))
	add_child(_root_box)
	_apply_theme()

	# 页签栏
	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "Tabs"
	_tab_bar.add_theme_constant_override("separation", maxi(1, int(round(2.0 * k))))
	_tab_bar.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
	_root_box.add_child(_tab_bar)

	# 页容器（只显示当前那一页）
	_pages = VBoxContainer.new()
	_pages.name = "Pages"
	_pages.add_theme_constant_override("separation", int(round(ROW_SEPARATION * k)))
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_box.add_child(_pages)

	# ── 音频页 ────────────────────────────────────────────
	var audio := _add_page(TAB_AUDIO, "ui.settings.tab.audio")
	_add_volume_row(audio, &"music", "ui.settings.music")
	_add_volume_row(audio, &"sfx", "ui.settings.sfx")

	# ── 视频页 ────────────────────────────────────────────
	var video := _add_page(TAB_VIDEO, "ui.settings.tab.video")
	_gui_option = _add_choice_row(video, "ui.settings.gui_scale", GameSettings.GUI_SCALE_OPTIONS,
		func(value: int): _emit(FIELD_GUI_SCALE), func(value: int) -> String:
			return "%d%%" % value)
	_zoom_option = _add_choice_row(video, "ui.settings.world_zoom", GameSettings.WORLD_ZOOM_OPTIONS,
		func(value: int): _on_world_zoom_selected(value), func(value: int) -> String:
			return "自动" if value <= 0 else "%d 倍" % value)
	# ⚠ **仅电脑**：手机没有"关 / 无边框 / 独占全屏"这三态，也不谈窗口尺寸，不建这两行
	if GameSettings.is_desktop():
		_resolution_option = _add_resolution_row(video)
		_window_mode_option = _add_choice_row(video, "ui.settings.window_mode",
			GameSettings.WINDOW_MODE_OPTIONS,
			func(value: int): _on_window_mode_selected(value),
			func(value: int) -> String: return _window_mode_label(value))
	# **语言**（第 39 轮）：选项文字是"语言自称"（简体中文 / English），
	# 于是看不懂当前语言的玩家也认得出自己的那一项。
	_language_option = _add_choice_row(video, "ui.settings.language", _language_options(),
		func(value: int): _on_language_selected(value),
		func(value: int) -> String: return _language_label(value))

	# ── 游戏选项页（**只有主菜单模式**）──────────────────────
	if _mode == MODE_MENU:
		var game := _add_page(TAB_GAME, "ui.settings.tab.game")
		_difficulty_option = _add_choice_row(game, "ui.settings.difficulty", _difficulty_options(),
			func(value: int): _emit(FIELD_DIFFICULTY), func(value: int) -> String:
				return Difficulty.describe(Difficulty.ALL[clampi(value, 0, 2)]))
		_continue_option = _add_choice_row(game, "ui.settings.continue_to_select",
			CONTINUE_OPTIONS,
			func(value: int): _emit(FIELD_CONTINUE_TO_SELECT),
			func(value: int) -> String: return _continue_label(value))

	# ── 辅助功能页 ────────────────────────────────────────
	var access := _add_page(TAB_ACCESS, "ui.settings.tab.access")
	_health_check = _add_toggle_row(access, "ui.settings.show_health", FIELD_SHOW_HEALTH)
	_damage_check = _add_toggle_row(access, "ui.settings.show_damage", FIELD_SHOW_DAMAGE)
	_cooldown_check = _add_toggle_row(access, "ui.settings.show_cooldown", FIELD_SHOW_COOLDOWN)

	# 动作行（固定在底部）
	if _mode == MODE_MENU:
		_add_action_row([["ui.settings.close", ACTION_CLOSE, false]])
	else:
		_add_action_row([
			["ui.pause.restart", ACTION_RESTART, false],
			["ui.pause.save_quit", ACTION_SAVE_QUIT, false],
			["ui.pause.resume", ACTION_RESUME, true],
		])

	_select_tab_if_available(_active_tab)


## 建一页（一个页签按钮 + 一个页容器），返回该页容器。行控件要加进返回的页里。
func _add_page(tab_id: int, label_key: String) -> VBoxContainer:
	var k := _k()
	var page := VBoxContainer.new()
	page.name = "Page%d" % tab_id
	page.add_theme_constant_override("separation", int(round(ROW_SEPARATION * k)))
	page.visible = false
	_pages.add_child(page)
	_page_boxes.append(page)
	_tab_ids.append(tab_id)

	var button := Button.new()
	button.text = tr(label_key)
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var index := _tab_buttons.size()
	button.pressed.connect(func(): _select_tab(index))
	_tab_bar.add_child(button)
	_tab_buttons.append(button)
	return page


## 切到第 `index` 个页签（`index` 是数组下标，不是 `TAB_*`）
func _select_tab(index: int) -> void:
	if index < 0 or index >= _page_boxes.size():
		return
	_active_tab = _tab_ids[index]
	for i in _page_boxes.size():
		var active := i == index
		_page_boxes[i].visible = active
		var button: Button = _tab_buttons[i]
		button.button_pressed = active
		button.theme_type_variation = &"AccentButton" if active else &""
	_layout()


## 切到某个 `TAB_*`；它不存在（例如暂停模式下的游戏页）时退回第一页
func _select_tab_if_available(tab_id: int) -> void:
	var index := _tab_ids.find(tab_id)
	_select_tab(index if index >= 0 else 0)


func _clear_refs() -> void:
	_music_slider = null
	_music_check = null
	_music_value = null
	_sfx_slider = null
	_sfx_check = null
	_sfx_value = null
	_gui_option = null
	_zoom_option = null
	_language_option = null
	_resolution_option = null
	_resolution_options.clear()
	_window_mode_option = null
	_health_check = null
	_damage_check = null
	_cooldown_check = null
	_difficulty_option = null
	_continue_option = null
	_tab_bar = null
	_pages = null
	_tab_ids.clear()
	_tab_buttons.clear()
	_page_boxes.clear()


## 「音乐音量 / 音效音量」一行 = 名字 + 滑块 + 数字 + 开关
func _add_volume_row(parent: VBoxContainer, kind: StringName, label_key: String) -> void:
	var k := _k()
	var row := _make_row(parent, label_key)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.custom_minimum_size = Vector2(120.0 * k, ROW_HEIGHT * k - 3.0 * k)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size = Vector2(20.0 * k, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_color_override("font_color", COLOR_VALUE)
	row.add_child(number)
	var check := _make_toggle(row)

	var field: StringName = FIELD_MUSIC if kind == &"music" else FIELD_SFX
	var enabled_field: StringName = FIELD_MUSIC_ENABLED if kind == &"music" else FIELD_SFX_ENABLED
	slider.value_changed.connect(func(value: float):
		if _refreshing:
			return
		if kind == &"music":
			GameSettings.music_volume = int(round(value))
		else:
			GameSettings.sfx_volume = int(round(value))
		_update_volume_text(number, kind)
		_emit(field))
	check.toggled.connect(func(pressed: bool):
		if _refreshing:
			return
		if kind == &"music":
			GameSettings.music_enabled = pressed
		else:
			GameSettings.sfx_enabled = pressed
		_refresh_toggle_look(check)
		_emit(enabled_field))
	if kind == &"music":
		_music_slider = slider
		_music_check = check
		_music_value = number
	else:
		_sfx_slider = slider
		_sfx_check = check
		_sfx_value = number


## **一个"开关"控件**（用 `Button` 的 toggle 模式，而不是 `CheckBox`）。
##
## ── 为什么不用 `CheckBox`（第 33 轮实机截图实测）────────────────
##   引擎默认皮肤里的 CheckBox 带一个 16×16 的勾选图标，**最小高度被顶到 24 像素**；
##   而本工程的画布只有 270 高，十行设置会被它撑得溢出面板底部
##   （实测：VBox 最小高度 242 > 可用 216，"关闭"按钮被切掉一半）。
##   换成"文字按钮（开 / 关）"之后每行只有 17 像素，而且**状态一眼可见**
##   （黄色 = 开，深灰 = 关），比一个小小的勾选框更明确。
func _make_toggle(row: HBoxContainer) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(26.0 * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(button)
	_refresh_toggle_look(button)
	return button


## 把开关按钮的"文字 + 配色"对齐到它当前的按下状态
func _refresh_toggle_look(button: Button) -> void:
	if button == null:
		return
	button.text = tr("ui.settings.on") if button.button_pressed else tr("ui.settings.off")
	button.theme_type_variation = &"AccentButton" if button.button_pressed else &""


## 一个"开关"行
##
## ⚠ 开关**贴右**（与音量行末尾那个开关对齐）：第一版是左对齐的，实机截图里
##   同一列控件忽左忽右，看着像排版坏了。
func _add_toggle_row(parent: VBoxContainer, label_key: String, field: StringName) -> Button:
	var row := _make_row(parent, label_key)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var check := _make_toggle(row)
	check.toggled.connect(func(pressed: bool):
		if _refreshing:
			return
		match field:
			FIELD_SHOW_HEALTH:
				GameSettings.show_health = pressed
			FIELD_SHOW_DAMAGE:
				GameSettings.show_damage_numbers = pressed
			FIELD_SHOW_COOLDOWN:
				GameSettings.show_card_cooldown = pressed
		_refresh_toggle_look(check)
		_emit(field))
	return check


## 一个"下拉"行。`options` 是**值**列表；`label_of` 把值转成显示文字。
func _add_choice_row(parent: VBoxContainer, label_key: String, options: Array,
		on_change: Callable, label_of: Callable) -> OptionButton:
	var row := _make_row(parent, label_key)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(110.0 * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	option.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(option)
	for index in options.size():
		var value: int = options[index]
		option.add_item(String(label_of.call(value)), index)
	option.item_selected.connect(func(index: int):
		if _refreshing:
			return
		var value: int = options[clampi(index, 0, options.size() - 1)]
		_apply_choice_value(label_key, value)
		# ⚠ 只在这里发一次：`on_change` 就是"通知调用方"的那一步
		#   （早先的写法在这后面又 `_emit()` 了一次，会重复应用+重复落盘）
		on_change.call(value))
	return option


## 一行"窗口分辨率"（**仅电脑**）。
##
## ⚠ 与普通 `_add_choice_row` 不同：值是**字符串**（`""` = 自动 / `"1280x720"` / 自定义），
##   而且"自定义"这一项是**按当前窗口尺寸现算**的（玩家拖动窗口边框 -> 记成自定义）。
func _add_resolution_row(parent: VBoxContainer) -> OptionButton:
	var row := _make_row(parent, "ui.settings.window_resolution")
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(110.0 * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	option.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(option)
	option.item_selected.connect(func(index: int):
		if _refreshing:
			return
		var value := _resolution_value_at(index)
		_on_window_resolution_selected(value))
	return option


## "画面缩放"被玩家选中某一档。
func _on_world_zoom_selected(value: int) -> void:
	# ⚠ 走到这里时 `_apply_choice_value()` 已经把 `value` 写进 `GameSettings.world_zoom` 了
	if value <= 0:
		_world_zoom_committed = 0
		_emit(FIELD_WORLD_ZOOM)
		return
	var cap := GameSettings.max_world_zoom()
	if value > cap:
		# 设备放不到 -> 自动夹到上限，并告知玩家
		GameSettings.world_zoom = cap
		_world_zoom_committed = cap
		_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, cap)
		_emit(FIELD_WORLD_ZOOM)
		_show_notice(tr("ui.settings.zoom.too_large") % [value, cap])
		return
	if value * 2 < cap:
		# 可能显得过小 -> 先问玩家（确认才改，撤销就回到上一个值）
		var previous := _world_zoom_committed
		GameSettings.world_zoom = previous
		# 下拉框先退回"上一个值"（确认之前，界面显示的应当是**实际**设置）
		_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, previous)
		# ⚠ 第 38 轮修：`_show_confirm()` -> `_open_popup()` 会调 `_close_popup()`，
		#   而后者会把 `_pending_zoom` 清空。所以**必须先弹窗、后写 pending**
		#   （旧顺序把 pending 写在前面，导致确认/撤销拿到的都是空的 -> 总是回到"自动"）。
		_show_confirm(tr("ui.settings.zoom.too_small") % [value])
		_pending_zoom = {"value": value, "previous": previous}
		return
	_world_zoom_committed = value
	_emit(FIELD_WORLD_ZOOM)


## "全屏模式"被玩家选中某一档。
func _on_window_mode_selected(value: int) -> void:
	# ⚠ 走到这里时 `value` 已经写进 `GameSettings.window_mode` 了
	if value != GameSettings.WINDOW_MODE_WINDOWED:
		# 切到无边框 / 独占全屏 -> "窗口分辨率"失效，自动变回"自动"
		GameSettings.window_resolution = ""
	_refresh_resolution_selection()
	_emit(FIELD_WINDOW_MODE)


## "窗口分辨率"被玩家选中：写进设置并交给调用方应用（自己不动窗口）。
func _on_window_resolution_selected(value: String) -> void:
	GameSettings.window_resolution = value
	_refresh_resolution_selection()
	# 记下"目标尺寸"，免得刚设完就被 `_process` 当成一次拖动、记成自定义
	var size := GameSettings.parse_resolution(value)
	_known_window_size = size if size != Vector2i.ZERO else _current_window_size()
	_resize_pending = _known_window_size
	_resize_settle = 0
	_emit(FIELD_WINDOW_RESOLUTION)


## 一行"动作按钮"（可以放 1~3 个，平均分配宽度）
func _add_action_row(entries: Array) -> void:
	var k := _k()
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, (ROW_HEIGHT + 3.0) * k)
	row.add_theme_constant_override("separation", maxi(1, int(round(4.0 * k))))
	_root_box.add_child(row)
	for entry in entries:
		var label_key: String = entry[0]
		var action: StringName = entry[1]
		var accent: bool = entry[2] if entry.size() > 2 else false
		var button := Button.new()
		button.text = tr(label_key)
		button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if accent:
			button.theme_type_variation = &"AccentButton"
		button.pressed.connect(func(): action_requested.emit(action))
		row.add_child(button)


func _make_row(parent: VBoxContainer, label_key: String) -> HBoxContainer:
	var k := _k()
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
	row.add_theme_constant_override("separation", maxi(1, int(round(4.0 * k))))
	parent.add_child(row)
	var label := Label.new()
	label.text = tr(label_key)
	label.custom_minimum_size = Vector2(LABEL_WIDTH * k, 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row


# ---------------------------------------------------------------------------
# 值与刷新
# ---------------------------------------------------------------------------

func refresh_from_settings() -> void:
	_refreshing = true
	if _music_slider != null:
		_music_slider.value = GameSettings.music_volume
	if _music_check != null:
		_music_check.button_pressed = GameSettings.music_enabled
	if _sfx_slider != null:
		_sfx_slider.value = GameSettings.sfx_volume
	if _sfx_check != null:
		_sfx_check.button_pressed = GameSettings.sfx_enabled
	_update_volume_text(_music_value, &"music")
	_update_volume_text(_sfx_value, &"sfx")
	_select_option(_gui_option, GameSettings.GUI_SCALE_OPTIONS, GameSettings.gui_scale_percent)
	_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, GameSettings.world_zoom)
	_world_zoom_committed = GameSettings.world_zoom
	_refresh_resolution_selection()
	_select_option(_window_mode_option, GameSettings.WINDOW_MODE_OPTIONS, GameSettings.window_mode)
	# 语言（第 39 轮）：下拉的选中项跟着**真值**走（`GameSettings.language`）
	_select_option(_language_option, _language_options(),
		Locales.index_of(GameSettings.language))
	if _health_check != null:
		_health_check.button_pressed = GameSettings.show_health
	if _damage_check != null:
		_damage_check.button_pressed = GameSettings.show_damage_numbers
	if _cooldown_check != null:
		_cooldown_check.button_pressed = GameSettings.show_card_cooldown
	if _difficulty_option != null:
		_select_option(_difficulty_option, _difficulty_options(),
			Difficulty.index_of(GameSettings.global_difficulty))
	if _continue_option != null:
		_select_option(_continue_option, CONTINUE_OPTIONS,
			1 if GameSettings.continue_goes_to_level_select else 0)
	# 开关按钮的"文字 + 配色"（开 = 黄色 开，关 = 深灰 关）
	for button in [_music_check, _sfx_check, _health_check, _damage_check, _cooldown_check]:
		_refresh_toggle_look(button)
	# ⚠ 关掉"开关"时把滑块也画成灰的（让人一眼看出"这个通道整体静音了"）
	if _music_slider != null and _music_check != null:
		_music_slider.modulate = Color(1, 1, 1, 1) if _music_check.button_pressed \
			else Color(0.6, 0.6, 0.6, 1)
	if _sfx_slider != null and _sfx_check != null:
		_sfx_slider.modulate = Color(1, 1, 1, 1) if _sfx_check.button_pressed \
			else Color(0.6, 0.6, 0.6, 1)
	_refreshing = false


func _update_volume_text(label: Label, kind: StringName) -> void:
	if label == null:
		return
	var value: int = GameSettings.music_volume if kind == &"music" else GameSettings.sfx_volume
	label.text = str(value)


func _select_option(option: OptionButton, options: Array, value: int) -> void:
	if option == null:
		return
	for index in options.size():
		if int(options[index]) == value:
			option.select(index)
			return


## 重建"窗口分辨率"下拉的选项：自动 + 常见预设 +（当前值不是预设时）自定义。
func _rebuild_resolution_options() -> void:
	if _resolution_option == null:
		return
	_resolution_options.clear()
	_resolution_option.clear()
	_resolution_options.append("")
	_resolution_option.add_item(tr("ui.settings.window_resolution.auto"))
	# ⚠ 第 38 轮：比屏幕还大的预设**直接不列出来**。选了它会把窗口撑到屏幕之外，
	#   画面反而被挤成很小一块（业主实测报的问题）。见 `available_resolution_presets()`。
	for preset in GameSettings.available_resolution_presets():
		var text := GameSettings.resolution_text(preset)
		_resolution_options.append(text)
		_resolution_option.add_item(text)
	var current := GameSettings.window_resolution
	if current != "" and not _resolution_options.has(current):
		_resolution_options.append(current)
		_resolution_option.add_item(tr("ui.settings.window_resolution.custom") % current)


func _resolution_value_at(index: int) -> String:
	if index < 0 or index >= _resolution_options.size():
		return ""
	return _resolution_options[index]


## 把"窗口分辨率"下拉刷新成当前设置：选项、选中项、"能不能改"。
##
## "能不能改" = 只在"全屏模式 = 关"时可用（全屏下置灰）。
func _refresh_resolution_selection() -> void:
	if _resolution_option == null:
		return
	_rebuild_resolution_options()
	var index := _resolution_options.find(GameSettings.window_resolution)
	_resolution_option.select(index if index >= 0 else 0)
	_resolution_option.disabled = GameSettings.window_mode != GameSettings.WINDOW_MODE_WINDOWED


func _difficulty_options() -> Array:
	return [0, 1, 2]


## 语言下拉的"值"= `core/locales.gd` 的 `ALL` 下标（加语言时这个函数不用改）
func _language_options() -> Array:
	var options: Array = []
	for index in Locales.ALL.size():
		options.append(index)
	return options


## 语言下拉里每一项的文字 = **那个语言的自我称呼**（`ui.language.<代码>` 键）。
##
## ⚠ 这一项**不随当前语言变**（两份 CSV 里填的是同一个值）：把"English"翻成"英文"
##   反而让只看得懂英文的玩家找不到它 —— 与主菜单那个 `中/En` 按钮同一个理由。
func _language_label(value: int) -> String:
	return tr(Locales.label_key(Locales.code_at(value)))


## **切换语言的唯一入口**（与主菜单右上角的 `中/En` 按钮同一个：
## `GameSettings.set_language()`，见 `core/game_settings.gd`）。
##
## ⚠ 这里**只**通知调用方（`FIELD_LANGUAGE`），自己**不重建**面板：
##   换语言之后页签、行名、动作按钮的 `tr()` 文案都变了，必须整块重建，
##   而"在信号回调里 `queue_free()` 自己这一棵控件树"是危险动作 ——
##   重建由调用方在收到信号后**延迟**做（`scenes/main.gd` / `gameplay/battle/battle.gd`）。
func _on_language_selected(value: int) -> void:
	GameSettings.set_language(Locales.code_at(value))
	_emit(FIELD_LANGUAGE)


## "继续冒险"下拉每一项的文字（值 -> 国际化文案）
func _continue_label(value: int) -> String:
	if value != 0:
		return tr("ui.settings.continue_to_select.select")
	return tr("ui.settings.continue_to_select.direct")


func _field_of_choice(label_key: String) -> StringName:
	match label_key:
		"ui.settings.gui_scale":
			return FIELD_GUI_SCALE
		"ui.settings.world_zoom":
			return FIELD_WORLD_ZOOM
		_:
			return FIELD_DIFFICULTY


func _apply_choice_value(label_key: String, value: int) -> void:
	match label_key:
		"ui.settings.gui_scale":
			GameSettings.gui_scale_percent = value
		"ui.settings.world_zoom":
			GameSettings.world_zoom = value
		"ui.settings.window_mode":
			GameSettings.window_mode = value
		"ui.settings.difficulty":
			GameSettings.global_difficulty = Difficulty.ALL[clampi(value, 0, 2)]
		"ui.settings.continue_to_select":
			# 第 38 轮：底层仍是 bool（值 0 = 直接游玩下一关，1 = 进入选关界面）
			GameSettings.continue_goes_to_level_select = value != 0


## 窗口显示模式下拉里每一项的文字（值 -> 国际化文案）
func _window_mode_label(mode: int) -> String:
	match mode:
		GameSettings.WINDOW_MODE_WINDOWED:
			return tr("ui.settings.window_mode.windowed")
		GameSettings.WINDOW_MODE_EXCLUSIVE:
			return tr("ui.settings.window_mode.exclusive")
		_:
			return tr("ui.settings.window_mode.borderless")


func _emit(field: StringName) -> void:
	changed.emit(field)


# ---------------------------------------------------------------------------
# 窗口分辨率：拖动窗口边框 -> 记为"自定义"
# ---------------------------------------------------------------------------

func _current_window_size() -> Vector2i:
	if GameSettings.is_desktop():
		return DisplayServer.window_get_size()
	return Vector2i.ZERO


## 每帧查一次"窗口有没有被拖动"。只有**窗口模式 = 关**时才算（全屏时分辨率失效）。
##
## 防抖：尺寸连续变化时不提交，等它**连续 `WINDOW_RESIZE_SETTLE_FRAMES` 帧不变**
## 才把最终尺寸记成"自定义"（否则拖动过程中会疯狂写设置、频繁落盘）。
func _process(_delta: float) -> void:
	if not _open or not GameSettings.is_desktop():
		return
	if GameSettings.window_mode != GameSettings.WINDOW_MODE_WINDOWED:
		return
	var size := DisplayServer.window_get_size()
	if size != _resize_pending:
		_resize_pending = size
		_resize_settle = WINDOW_RESIZE_SETTLE_FRAMES
		return
	if _resize_settle <= 0:
		return
	_resize_settle -= 1
	if _resize_settle == 0 and size != _known_window_size:
		_commit_window_size(size)


func _commit_window_size(size: Vector2i) -> void:
	_known_window_size = size
	# ⚠ 比屏幕还大的尺寸不记成"自定义"（第 38 轮）：那种尺寸会导致画面被挤成一小块
	if not GameSettings.resolution_fits_screen(size):
		return
	var text := GameSettings.resolution_text(size)
	if GameSettings.window_resolution == text:
		return
	GameSettings.window_resolution = text
	_refresh_resolution_selection()
	_emit(FIELD_WINDOW_RESOLUTION)


# ---------------------------------------------------------------------------
# 面板内的小提示框 / 小确认框
# ---------------------------------------------------------------------------

func _show_notice(message: String) -> void:
	_open_popup(POPUP_NOTICE, message, [
		[tr("ui.settings.ok"), Callable(self, "_close_popup")],
	])


func _show_confirm(message: String) -> void:
	_open_popup(POPUP_CONFIRM, message, [
		[tr("ui.settings.confirm"), Callable(self, "_confirm_pending_zoom")],
		[tr("ui.settings.undo"), Callable(self, "_undo_pending_zoom")],
	])


func _open_popup(kind: int, message: String, actions: Array) -> void:
	_close_popup()
	_popup_kind = kind
	_popup_message = message
	_popup_lines = _wrap_text(message)
	_popup = Control.new()
	_popup.name = "Popup"
	# 覆盖整屏 + STOP：既挡住"点到面板外面"，也挡住下面那一堆控件
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.z_index = 100
	add_child(_popup)
	# 底板与文字由这个子节点自己画（见 `_popup_frame` 的说明）；IGNORE 不吃点击，
	# 点击由 `_popup` 统一接住
	_popup_frame = Control.new()
	_popup_frame.name = "Frame"
	_popup_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_frame.draw.connect(_draw_popup_frame)
	_popup.add_child(_popup_frame)
	for entry in actions:
		var button := Button.new()
		button.text = String(entry[0])
		button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
		button.pressed.connect(entry[1])
		_popup.add_child(button)
		_popup_buttons.append(button)
	_apply_theme()
	_layout_popup()
	queue_redraw()


func _close_popup() -> void:
	if _popup != null:
		_popup.queue_free()
		_popup = null
	_popup_frame = null
	_popup_buttons.clear()
	_popup_kind = 0
	_popup_message = ""
	_popup_lines.clear()
	_pending_zoom = {}
	queue_redraw()


func _confirm_pending_zoom() -> void:
	var value := int(_pending_zoom.get("value", 0))
	GameSettings.world_zoom = value
	_world_zoom_committed = value
	_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, value)
	_close_popup()
	_emit(FIELD_WORLD_ZOOM)


func _undo_pending_zoom() -> void:
	var previous := int(_pending_zoom.get("previous", 0))
	GameSettings.world_zoom = previous
	_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, previous)
	_close_popup()


## 按**字符**贪心折行（中文没有空格，按词折行不适用；英文会被必要时从中间断）。
func _wrap_text(text: String) -> Array[String]:
	var lines: Array[String] = []
	if text == "":
		return lines
	var font := Fonts.black()
	if font == null:
		lines.append(text)
		return lines
	var size := _text_size()
	var max_width := _popup_width() - 16.0 * _k()
	var line := ""
	for index in text.length():
		var ch := text.substr(index, 1)
		var candidate := line + ch
		if line != "" and TextMetrics.advance_width(font, candidate, size) > max_width:
			lines.append(line)
			line = ch
		else:
			line = candidate
	if line != "":
		lines.append(line)
	return lines


## 画提示 / 确认用的字号
func _text_size() -> int:
	return 8 if _screen_ui == null else _screen_ui.font_size(8)


func _popup_width() -> float:
	var rect := _panel_rect()
	return minf(rect.size.x - 24.0 * _k(), 260.0 * _k())


func _popup_rect() -> Rect2:
	return _popup_rect_for(maxi(1, _popup_lines.size()))


func _popup_rect_for(line_count: int) -> Rect2:
	var k := _k()
	var panel := _panel_rect()
	var size := _text_size()
	var width := _popup_width()
	var height := (12.0 + float(line_count) * (float(size) + 3.0 * k) + 6.0
		+ ROW_HEIGHT * k + 8.0 * k)
	return Rect2(
		Vector2(
			roundf(panel.position.x + (panel.size.x - width) * 0.5),
			roundf(panel.position.y + (panel.size.y - height) * 0.5)),
		Vector2(width, height))


func _layout_popup() -> void:
	if _popup == null:
		return
	var k := _k()
	var screen := get_viewport().get_visible_rect().size
	_popup.position = Vector2.ZERO
	_popup.size = screen
	if _popup_frame != null:
		_popup_frame.position = Vector2.ZERO
		_popup_frame.size = screen
		_popup_frame.queue_redraw()
	var count := _popup_buttons.size()
	if count == 0:
		return
	var rect := _popup_rect()
	var gap := 4.0 * k
	var button_width := (rect.size.x - 16.0 * k - gap * float(count - 1)) / float(count)
	var button_y := rect.position.y + rect.size.y - 8.0 * k - ROW_HEIGHT * k
	for index in count:
		var button: Button = _popup_buttons[index]
		button.position = Vector2(
			rect.position.x + 8.0 * k + float(index) * (button_width + gap), button_y)
		button.size = Vector2(button_width, ROW_HEIGHT * k)


# ---------------------------------------------------------------------------
# 布局与绘制
# ---------------------------------------------------------------------------

func _panel_rect() -> Rect2:
	var visible_rect := get_viewport().get_visible_rect()
	var panel := PANEL_SIZE * _k()
	return Rect2(
		Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - panel.x) * 0.5),
			roundf(visible_rect.position.y + (visible_rect.size.y - panel.y) * 0.5)),
		panel)


func _layout() -> void:
	if _root_box == null:
		return
	var k := _k()
	var rect := _panel_rect()
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	_root_box.position = rect.position + Vector2(PADDING * k, (PADDING + TITLE_HEIGHT) * k)
	_root_box.size = Vector2(
		rect.size.x - PADDING * 2.0 * k,
		rect.size.y - (PADDING * 2.0 + TITLE_HEIGHT) * k)
	_layout_popup()
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）：
## 面板尺寸、行高、控件尺寸与字号全都要按新倍率重建。
func on_gui_scale_changed() -> void:
	rebuild_for_scale()


func _draw() -> void:
	if not _open:
		return
	var k := _k()
	var visible_rect := get_viewport().get_visible_rect()
	# 遮罩：既压暗背景，也（配合 `mouse_filter = STOP`）吃掉"点到面板外面"的点击
	if _draw_scrim:
		draw_rect(Rect2(visible_rect.position, visible_rect.size), COLOR_SCRIM, true)
	var rect := _panel_rect()
	draw_rect(rect, UiTheme.COLOR_PANEL, true)
	draw_rect(rect, COLOR_BORDER, false, maxf(1.0, k))
	var font := Fonts.black()
	if font == null:
		return
	var size: int = 10 if _screen_ui == null else _screen_ui.font_size(10)
	var half := TextMetrics.optical_half_width(font, _title, size)
	var pos := Vector2(
		roundf(rect.position.x + rect.size.x * 0.5 - half),
		roundf(rect.position.y + PADDING * k + font.get_ascent(size)))
	draw_string_outline(font, pos, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		maxi(1, int(round(2.0 * k))), COLOR_BORDER)
	draw_string(font, pos, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COLOR_TITLE)
	# 标题下的分隔线
	var line_y := roundf(rect.position.y + (PADDING + TITLE_HEIGHT) * k - 3.0 * k)
	draw_rect(Rect2(rect.position.x + PADDING * k, line_y,
		rect.size.x - PADDING * 2.0 * k, maxf(1.0, k)), COLOR_BORDER, true)


## 画提示 / 确认小框的遮罩、底板与文字（按钮是 `_popup` 的子节点，自己画自己）。
##
## ⚠ 这是挂在 `_popup_frame` 的 `draw` 信号上的，因此用 `_popup_frame.draw_*()`。
func _draw_popup_frame() -> void:
	if _popup_frame == null or _popup_kind == 0 or _popup_lines.is_empty():
		return
	_popup_frame.draw_rect(Rect2(Vector2.ZERO, _popup_frame.size), POPUP_SCRIM, true)
	var rect := _popup_rect()
	_popup_frame.draw_rect(rect, UiTheme.COLOR_PANEL, true)
	_popup_frame.draw_rect(rect, COLOR_BORDER, false, maxf(1.0, 2.0 * _k()))
	var font := Fonts.black()
	if font == null:
		return
	var size := _text_size()
	var y := rect.position.y + 12.0 * _k() + font.get_ascent(size)
	for line in _popup_lines:
		var half := TextMetrics.optical_half_width(font, line, size)
		var pos := Vector2(roundf(rect.position.x + rect.size.x * 0.5 - half), roundf(y))
		_popup_frame.draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			1, COLOR_BORDER)
		_popup_frame.draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			COLOR_VALUE)
		y += float(size) + 3.0 * _k()


## 调试读数
func describe() -> String:
	return "settings panel mode=%s open=%s" % [
		"menu" if _mode == MODE_MENU else "pause", str(_open)]
