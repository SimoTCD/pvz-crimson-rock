extends Control

## **常规设置面板**（第 33 轮新增）。
##
## ── 它是谁的界面 ────────────────────────────────────────────
##   同一份面板被**两处**复用（业主第 33 轮的清单里两处都有"常规设置"）：
##
##   | 谁打开它 | 模式 | 除了设置还有什么 |
##   |---|---|---|
##   | 主菜单的"设置"按钮 | `MODE_MENU` | 难度选择、"继续冒险按钮进入选关界面"开关、"关闭" |
##   | 暂停界面 | `MODE_PAUSE` | **重玩当前关卡 / 保存并退出当前关卡 / 回到游戏** |
##
##   "写一份、用两处"是有意的：设置项一旦有两份实现，迟早出现"暂停里调了音量、
##   主菜单里显示的却是另一个值"。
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
const FIELD_SHOW_HEALTH := &"show_health"
const FIELD_SHOW_DAMAGE := &"show_damage_numbers"
const FIELD_SHOW_COOLDOWN := &"show_card_cooldown"
const FIELD_DIFFICULTY := &"global_difficulty"
const FIELD_CONTINUE_TO_SELECT := &"continue_goes_to_level_select"

## ── 布局（虚拟像素）──────────────────────────────────────────
##
## ⚠ 高度是按**最多的那一屏**定的：菜单模式有 9 行设置 + 1 行按钮，共 10 行。
##   第一版写成 214 高，实机截图里最后一行（难度 / 继续冒险 / 关闭）被切在面板外面
##   —— 面板尺寸必须容得下内容，而不是让内容溢出（16.33 记了这次实测）。
const PANEL_SIZE := Vector2(336.0, 250.0)
const PADDING := 8.0
const TITLE_HEIGHT := 18.0
## 左边那列"设置名"的宽度（右列是控件）
const LABEL_WIDTH := 104.0
const ROW_HEIGHT := 17.0
const ROW_SEPARATION := 3.0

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
var _health_check: Button = null
var _damage_check: Button = null
var _cooldown_check: Button = null
var _difficulty_option: OptionButton = null
var _continue_check: Button = null


## 必须在 add_child() 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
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
	_build_rows()
	refresh_from_settings()
	_open = true
	visible = true
	_layout()
	queue_redraw()


func close_panel() -> void:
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
	_theme = UiTheme.build(size)
	_apply_theme()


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
	_root_box = VBoxContainer.new()
	_root_box.name = "Rows"
	_root_box.add_theme_constant_override("separation", int(ROW_SEPARATION))
	add_child(_root_box)
	_apply_theme()

	# ── 音频 ──────────────────────────────────────────────
	_add_volume_row(&"music", "ui.settings.music")
	_add_volume_row(&"sfx", "ui.settings.sfx")
	# ── 显示 ──────────────────────────────────────────────
	_gui_option = _add_choice_row("ui.settings.gui_scale", GameSettings.GUI_SCALE_OPTIONS,
		func(value: int): _emit(FIELD_GUI_SCALE), func(value: int) -> String:
			return "%d%%" % value)
	_zoom_option = _add_choice_row("ui.settings.world_zoom", GameSettings.WORLD_ZOOM_OPTIONS,
		func(value: int): _emit(FIELD_WORLD_ZOOM), func(value: int) -> String:
			return "自动" if value <= 0 else "%d 倍" % value)
	_health_check = _add_toggle_row("ui.settings.show_health", FIELD_SHOW_HEALTH)
	_damage_check = _add_toggle_row("ui.settings.show_damage", FIELD_SHOW_DAMAGE)
	_cooldown_check = _add_toggle_row("ui.settings.show_cooldown", FIELD_SHOW_COOLDOWN)

	if _mode == MODE_MENU:
		_difficulty_option = _add_choice_row("ui.settings.difficulty", _difficulty_options(),
			func(value: int): _emit(FIELD_DIFFICULTY), func(value: int) -> String:
				return Difficulty.describe(Difficulty.ALL[clampi(value, 0, 2)]))
		_continue_check = _add_toggle_row("ui.settings.continue_to_select",
			FIELD_CONTINUE_TO_SELECT)
		_add_action_row([["ui.settings.close", ACTION_CLOSE, false]])
	else:
		_add_action_row([
			["ui.pause.restart", ACTION_RESTART, false],
			["ui.pause.save_quit", ACTION_SAVE_QUIT, false],
			["ui.pause.resume", ACTION_RESUME, true],
		])


func _clear_refs() -> void:
	_music_slider = null
	_music_check = null
	_music_value = null
	_sfx_slider = null
	_sfx_check = null
	_sfx_value = null
	_gui_option = null
	_zoom_option = null
	_health_check = null
	_damage_check = null
	_cooldown_check = null
	_difficulty_option = null
	_continue_check = null


## 「音乐音量 / 音效音量」一行 = 名字 + 滑块 + 数字 + 开关
func _add_volume_row(kind: StringName, label_key: String) -> void:
	var row := _make_row(label_key)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.custom_minimum_size = Vector2(120.0, ROW_HEIGHT - 3.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size = Vector2(20.0, 0.0)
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
	button.custom_minimum_size = Vector2(26.0, ROW_HEIGHT - 3.0)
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
func _add_toggle_row(label_key: String, field: StringName) -> Button:
	var row := _make_row(label_key)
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
			FIELD_CONTINUE_TO_SELECT:
				GameSettings.continue_goes_to_level_select = pressed
		_refresh_toggle_look(check)
		_emit(field))
	return check


## 一个"下拉"行。`options` 是**值**列表；`label_of` 把值转成显示文字。
func _add_choice_row(label_key: String, options: Array, on_change: Callable,
		label_of: Callable) -> OptionButton:
	var row := _make_row(label_key)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(110.0, ROW_HEIGHT - 3.0)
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


## 一行"动作按钮"（可以放 1~3 个，平均分配宽度）
func _add_action_row(entries: Array) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT + 3.0)
	row.add_theme_constant_override("separation", 4)
	_root_box.add_child(row)
	for entry in entries:
		var label_key: String = entry[0]
		var action: StringName = entry[1]
		var accent: bool = entry[2] if entry.size() > 2 else false
		var button := Button.new()
		button.text = tr(label_key)
		button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if accent:
			button.theme_type_variation = &"AccentButton"
		button.pressed.connect(func(): action_requested.emit(action))
		row.add_child(button)


func _make_row(label_key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	row.add_theme_constant_override("separation", 4)
	_root_box.add_child(row)
	var label := Label.new()
	label.text = tr(label_key)
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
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
	if _health_check != null:
		_health_check.button_pressed = GameSettings.show_health
	if _damage_check != null:
		_damage_check.button_pressed = GameSettings.show_damage_numbers
	if _cooldown_check != null:
		_cooldown_check.button_pressed = GameSettings.show_card_cooldown
	if _difficulty_option != null:
		_select_option(_difficulty_option, _difficulty_options(),
			Difficulty.index_of(GameSettings.global_difficulty))
	if _continue_check != null:
		_continue_check.button_pressed = GameSettings.continue_goes_to_level_select
	# 开关按钮的"文字 + 配色"（开 = 黄色 开，关 = 深灰 关）
	for button in [_music_check, _sfx_check, _health_check, _damage_check, _cooldown_check,
			_continue_check]:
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


func _difficulty_options() -> Array:
	return [0, 1, 2]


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
		"ui.settings.difficulty":
			GameSettings.global_difficulty = Difficulty.ALL[clampi(value, 0, 2)]


func _emit(field: StringName) -> void:
	changed.emit(field)


# ---------------------------------------------------------------------------
# 布局与绘制
# ---------------------------------------------------------------------------

func _panel_rect() -> Rect2:
	var visible_rect := get_viewport().get_visible_rect()
	return Rect2(
		Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - PANEL_SIZE.x) * 0.5),
			roundf(visible_rect.position.y + (visible_rect.size.y - PANEL_SIZE.y) * 0.5)),
		PANEL_SIZE)


func _layout() -> void:
	if _root_box == null:
		return
	var rect := _panel_rect()
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	_root_box.position = rect.position + Vector2(PADDING, PADDING + TITLE_HEIGHT)
	_root_box.size = Vector2(
		rect.size.x - PADDING * 2.0,
		rect.size.y - PADDING * 2.0 - TITLE_HEIGHT)
	queue_redraw()


func _draw() -> void:
	if not _open:
		return
	var visible_rect := get_viewport().get_visible_rect()
	# 遮罩：既压暗背景，也（配合 `mouse_filter = STOP`）吃掉"点到面板外面"的点击
	if _draw_scrim:
		draw_rect(Rect2(visible_rect.position, visible_rect.size), COLOR_SCRIM, true)
	var rect := _panel_rect()
	draw_rect(rect, UiTheme.COLOR_PANEL, true)
	draw_rect(rect, COLOR_BORDER, false, 1.0)
	var font := Fonts.black()
	if font == null:
		return
	var size: int = 10 if _screen_ui == null else _screen_ui.font_size(10)
	var half := TextMetrics.optical_half_width(font, _title, size)
	var pos := Vector2(
		roundf(rect.position.x + rect.size.x * 0.5 - half),
		roundf(rect.position.y + PADDING + font.get_ascent(size)))
	draw_string_outline(font, pos, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 2, COLOR_BORDER)
	draw_string(font, pos, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COLOR_TITLE)
	# 标题下的分隔线
	var line_y := roundf(rect.position.y + PADDING + TITLE_HEIGHT - 3.0)
	draw_rect(Rect2(rect.position.x + PADDING, line_y, rect.size.x - PADDING * 2.0, 1.0),
		COLOR_BORDER, true)


## 调试读数
func describe() -> String:
	return "settings panel mode=%s open=%s" % [
		"menu" if _mode == MODE_MENU else "pause", str(_open)]
