extends Control

## **玩家档案与进度管理面板**（第 33 轮新增，路线图 F1 的界面部分；
## 第 55 轮大改：左下角那套"输入框 + 小按钮"换成三个按钮 + 三个模态弹窗）。
##
## 对应业主草图上左上角那块"蓝色区域"：*"用户可以在此管理存档"*。
##
## ── 两层结构（按业主第 33 轮的模型）──────────────────────────
##   左边 = **玩家档案**（不设上限）：点一下切换、可以新建/改名/删除；
##   右边 = **当前档案下的游戏进度**（任意数量）：点一下选中，可以继续/删除。
##
## ── 第 55 轮：档案三操作改为"按钮 + 模态弹窗"──────────────────
##   业主原话：*"左下角的按钮和输入框应当删去，并改为：【新建】【重命名】【删除】"*，
##   三个操作各自弹窗（都有确认 / 取消，Enter = 确认、Esc = 取消）：
##
##   | 操作 | 弹窗 | 特别之处 |
##   |---|---|---|
##   | 新建 | 起名弹窗 | 旁边有**骰子按钮**（🎲）：随机抽一个"形容词 + 的 + 名词"名字 |
##   | 重命名 | 起名弹窗 | 预填当前名字；**重名判断排除自己**（改成同名 = 无事发生） |
##   | 删除 | 确认弹窗 | 警告"此操作不可逆"（二次确认） |
##
##   另外两条规则：
##   * **重名**（新建或改名时与现有档案撞名）：点确定时不直接拒绝，而是再弹一个
##     "你希望把档案重命名成 %s 吗？"（`%s` = 原名 + " (2)" 这样的建议名）；
##   * **最后一个档案不能删**：删除键置灰，点它只提示"无法删除最后一个档案"。
##
##   ⚠ **内测调试开关**（`GameSettings.debug_quick_profile`，设置面板里那一行，
##      只有 `core/beta_mode.gd::ENABLED` 为真时才出现）：开着的时候**新建免弹窗**
##      （直接随机建一个不重名的档案）、**删除免二次确认**（直接删）。
##
## ── 它自己对 `ProfileManager` 说话（不再转一手）──────────────
##   这是整个工程里**唯一**允许直接改档案的地方（其它地方只读）。
##   理由：把"改了档案之后要刷新哪些东西"这件事收在一个界面里，
##   比让 `scenes/main.gd` 替它逐个调用要清楚；而 Main 只需要接两个信号：
##   `profile_changed`（换档案了 -> 重新读设置）与 `action_requested`（继续玩 / 关闭）。
##
## 实现约定：不使用 class_name，一律通过
##   const ProfilePanel = preload("res://ui/profile_panel.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const TextMetrics = preload("res://core/text_metrics.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const UiTheme = preload("res://ui/ui_theme.gd")
const ProfileManager = preload("res://core/profile_manager.gd")
const PlayerProfile = preload("res://core/player_profile.gd")
const Difficulty = preload("res://core/difficulty.gd")
## 第 55 轮：随机名字（骰子按钮）与淡出提示
const RandomNames = preload("res://core/random_names.gd")
const FadingMessage = preload("res://core/fading_message.gd")
const GameSettings = preload("res://core/game_settings.gd")
## 提示文本的 `\n` / `\\` 转义（第 40 轮起全工程警告文本的统一约定）
const TextEscapes = preload("res://core/text_escapes.gd")

## 换了当前档案（调用方要重新读设置）
signal profile_changed
## 面板上的动作：`&"continue"`（继续选中的那条进度）/ `&"close"`（关闭面板）
signal action_requested(action: StringName)

const ACTION_CONTINUE := &"continue"
const ACTION_CLOSE := &"close"

## ── 弹窗种类（第 55 轮）──────────────────────────────────────
const DIALOG_NEW := 1          ## 起名（新建档案）
const DIALOG_RENAME := 2       ## 起名（重命名档案）
const DIALOG_DELETE := 3       ## 删除确认
const DIALOG_CONFLICT := 4     ## 重名确认（"你希望把档案重命名成 %s 吗？"）

## ── 布局（虚拟像素）──────────────────────────────────────────
const PANEL_SIZE := Vector2(432.0, 236.0)
const PADDING := 8.0
const TITLE_HEIGHT := 18.0
const ROW_HEIGHT := 15.0
const LIST_TOP := 26.0
## 左右两列的宽度（中间留 6 像素缝）
const COLUMN_GAP := 8.0

## ── 弹窗尺寸（第 55 轮，虚拟像素）────────────────────────────
const NAME_DIALOG_SIZE := Vector2(208.0, 86.0)
const DELETE_DIALOG_SIZE := Vector2(232.0, 88.0)
const CONFLICT_DIALOG_SIZE := Vector2(248.0, 96.0)
const DIALOG_PADDING := 8.0
const DIALOG_BUTTON_HEIGHT := 16.0
## 起名弹窗的按钮排：[🎲][确定][取消]；删除 / 重名弹窗是 [确定][取消]
const DICE_BUTTON_WIDTH := 30.0
const OK_BUTTON_WIDTH := 56.0
const CANCEL_BUTTON_WIDTH := 56.0
const DIALOG_BUTTON_GAP := 6.0
## **骰子字符**（U+1F3B2）：用来问 emoji 字体"你画得出这个字形吗"
const DICE_CHAR := 0x1F3B2
## 弹窗背后再压一层遮罩（比面板的 `COLOR_SCRIM` 更深），让底下的行列"退后"
const DIALOG_SCRIM := Color(0, 0, 0, 0.5)

const COLOR_SCRIM := Color(0, 0, 0, 0.66)
const COLOR_BORDER := UiTheme.COLOR_PANEL_BORDER
const COLOR_TITLE := Color(1.0, 0.97, 0.55, 1.0)
const COLOR_ROW := Color(0.17, 0.19, 0.23, 0.98)
const COLOR_ROW_HOVER := Color(0.24, 0.27, 0.32, 0.98)
const COLOR_ROW_SELECTED := Color(0.30, 0.34, 0.40, 0.98)
const COLOR_TEXT := Color(0.95, 0.96, 0.98, 1.0)
const COLOR_TEXT_DIM := Color(0.70, 0.73, 0.78, 1.0)
const COLOR_OK := Color(0.62, 1.0, 0.20, 1.0)
const COLOR_WARN := Color(1.0, 0.55, 0.30, 1.0)
## 置灰（最后一个档案时的删除键）用的调制色
const COLOR_GREYED := Color(0.5, 0.5, 0.5, 1.0)

var _screen_ui = null
var _campaign = null
var _open: bool = false
var _theme: Theme = null

## 当前选中的进度 id（右边的列表）
var _selected_run_id: String = ""
## 删除确认：先点一次"删除进度"，再点一次才真的删（`{"what": "profile"/"run", "id": ...}`）
## ⚠ 第 55 轮起 `"profile"` 这个分支**不再使用**（档案删除走模态弹窗），
##   只服务右边的"删除进度"两步确认。
var _pending_delete: Dictionary = {}
## 悬停行：`{"side": "profile"/"run", "index": 0}`
var _hover: Dictionary = {}

var _profile_rows: Array = []
var _run_rows: Array = []
var _buttons: Array = []

## ── 第 55 轮：模态弹窗的状态 ─────────────────────────────────
var _dialog: Control = null          ## 弹窗覆盖层（整屏 STOP；null = 没有弹窗）
var _dialog_frame: Control = null    ## 画底板与文字的子节点（见 `_draw_dialog_frame()`）
var _dialog_kind: int = 0            ## `DIALOG_*`（0 = 没有弹窗）
var _dialog_buttons: Array = []      ## 弹窗里的内置按钮（确认在 [0]、取消在末尾）
var _dialog_edit: LineEdit = null    ## 起名弹窗的输入框（其余弹窗为 null）
var _dialog_suggestion: String = ""  ## 重名确认弹窗里建议用的名字
var _dialog_origin: int = 0          ## 重名确认是从哪个起名弹窗来的（NEW / RENAME）
## 骰子按钮的**手绘兜底**（这台机器没有能画 🎲 的字体时用它；null = 用 emoji 字体）
var _dice_fallback: Button = null
## 只剩一个档案了吗（删除键置灰 + 点击只提示）
var _last_profile: bool = false
## 淡出提示（第 55 轮："无法删除最后一个档案。"等）
var _message := FadingMessage.new()


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_rebuild_theme()
	get_viewport().size_changed.connect(_layout)


func is_open() -> bool:
	return _open


## **当前选中的那条进度**（没有则 `{}`）。`scenes/main.gd` 用它实现"继续这条进度"。
func selected_run() -> Dictionary:
	var profile = ProfileManager.active()
	if profile == null or _selected_run_id == "":
		return {}
	return profile.run_by_id(_selected_run_id)


## 打开面板。`campaign` 用来把"关卡 id"变成玩家看得懂的名字（可以是 null）。
func open(campaign = null) -> void:
	_campaign = campaign
	_open = true
	visible = true
	_pending_delete = {}
	_close_dialog()
	# 默认选中"最近的那条进度"，玩家一进来就能直接点"继续"
	var profile = ProfileManager.active()
	if profile != null:
		var latest: Dictionary = profile.latest_run()
		_selected_run_id = String(latest.get("id", "")) if not latest.is_empty() else ""
	else:
		_selected_run_id = ""
	_build_controls()
	refresh()
	_layout()


func close_panel() -> void:
	_open = false
	visible = false
	_close_dialog()
	queue_redraw()


func rebuild_for_scale() -> void:
	_rebuild_theme()
	if _open:
		# ⚠ 先记住弹窗状态：`_build_controls()` 会清掉全部弹窗引用（它释放整棵子树）
		var kind := _dialog_kind
		var text := _dialog_edit.text if _dialog_edit != null else ""
		_build_controls()
		refresh()
		_layout()
		# 第 55 轮：弹窗里的控件尺寸也是按建当时的倍率定的，缩放后要重造
		# （保留已输入的文字，见 `_reopen_dialog()`）
		if kind != 0:
			_reopen_dialog(text)


## **用户界面缩放倍率**（第 39 轮：本面板的尺寸、行高、按钮位置都乘它）
func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _rebuild_theme() -> void:
	var base := ScreenUiLayer.FONT_SIZE_BODY
	var size: int = base if _screen_ui == null else _screen_ui.font_size(base)
	_theme = UiTheme.build(size, _k())
	if _theme != null:
		theme = _theme


# ---------------------------------------------------------------------------
# 控件（只有按钮与输入框用内置控件；列表是手绘的）
# ---------------------------------------------------------------------------

func _build_controls() -> void:
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	# ⚠ 弹窗是 `_dialog` 那一棵子树，上面这行已经把它一起释放了，引用必须清掉
	#   （否则 `_close_dialog()` 会对一个已释放的节点调用 `queue_free()`）
	_dialog = null
	_dialog_frame = null
	_dialog_buttons.clear()
	_dialog_edit = null
	_dialog_kind = 0
	_dice_fallback = null
	# 第 55 轮：左下角只剩三个按钮（新建 / 重命名 / 删除），输入框搬进了弹窗
	_add_button("ui.profile.create", &"create_profile", false)
	_add_button("ui.profile.rename", &"rename_profile", false)
	_add_button("ui.profile.delete", &"delete_profile", false)
	_add_button("ui.profile.continue_run", ACTION_CONTINUE, true)
	_add_button("ui.profile.delete_run", &"delete_run", false)
	_add_button("ui.profile.close", ACTION_CLOSE, false)


func _add_button(label_key: String, action: StringName, accent: bool) -> void:
	var button := Button.new()
	button.text = tr(label_key)
	button.custom_minimum_size = Vector2(0.0, 16.0 * _k())
	if accent:
		button.theme_type_variation = &"AccentButton"
	# ⚠ 第 55 轮：FOCUS_NONE。本工程的手绘界面没有焦点框这回事；按钮拿了焦点还会
	#   吞掉 Enter / Esc（弹窗的键盘支持就走不到了，见 `_unhandled_key_input()`）。
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func(): _on_action(action))
	add_child(button)
	_buttons.append({"node": button, "action": action})


func _find_button(action: StringName) -> Button:
	for item in _buttons:
		if item["action"] == action:
			return item["node"]
	return null


# ---------------------------------------------------------------------------
# 数据 -> 显示
# ---------------------------------------------------------------------------

## 重新读档案与进度，刷新列表与文案（每次改动之后都要调）
func refresh() -> void:
	_profile_rows.clear()
	_run_rows.clear()
	var profiles := ProfileManager.profiles()
	var active_id := ProfileManager.active_id()
	for entry in profiles:
		_profile_rows.append({
			"id": String(entry["id"]),
			"name": String(entry["name"]),
			"meta": entry,
			"active": String(entry["id"]) == active_id,
		})
	var profile = ProfileManager.active()
	if profile != null:
		for run in profile.runs:
			if not (run is Dictionary):
				continue
			_run_rows.append({"run": run, "selected": String(run.get("id", "")) == _selected_run_id})
	# 最后一个档案：删除键置灰（第 55 轮）。
	# ⚠ 不用 `disabled`：置灰的按钮在引擎里**收不到点击**，而业主要求
	#   "被点击时提示玩家无法删除最后一个档案" —— 所以用 modulate 画灰、保持可点，
	#   点击的兜底在 `_on_action()` 里。
	_last_profile = _profile_rows.size() <= 1
	var delete_profile := _find_button(&"delete_profile")
	if delete_profile != null:
		delete_profile.modulate = COLOR_GREYED if _last_profile else Color(1, 1, 1)
	var continue_button := _find_button(ACTION_CONTINUE)
	if continue_button != null:
		continue_button.disabled = _selected_run_id == ""
	var delete_run := _find_button(&"delete_run")
	if delete_run != null:
		delete_run.disabled = _selected_run_id == ""
		delete_run.text = tr("ui.profile.delete_confirm") \
			if _pending_delete.get("what", "") == "run" else tr("ui.profile.delete_run")
	queue_redraw()


## 全部现有档案的名字（重名判断与骰子去重都用它）
func _profile_names() -> Array:
	var names: Array = []
	for entry in ProfileManager.profiles():
		names.append(String(entry["name"]))
	return names


## 某一关的显示名（没有 campaign 时退回 id）
func _level_name(level_id: String) -> String:
	if _campaign != null:
		var level: Resource = _campaign.level_by_id(StringName(level_id))
		if level != null and level.name_key != "":
			return tr(level.name_key)
	return level_id


## 一条进度的副标题：难度 + 状态 + 时间
func _run_sub_text(run: Dictionary) -> String:
	var difficulty := Difficulty.describe(StringName(String(run.get("difficulty", "normal"))))
	var state := tr("ui.profile.cleared") if bool(run.get("cleared", false)) \
		else tr("ui.profile.in_progress")
	return "%s · %s · %s" % [difficulty, state,
		PlayerProfile.time_text(int(run.get("updated_at", 0)))]


# ---------------------------------------------------------------------------
# 交互：面板上的按钮
# ---------------------------------------------------------------------------

func _on_action(action: StringName) -> void:
	match action:
		&"create_profile":
			# 内测调试开关：开着的时候免弹窗，直接随机建一个不重名的档案
			if GameSettings.debug_quick_profile:
				ProfileManager.create_profile(_random_free_name())
				profile_changed.emit()
				_selected_run_id = ""
				refresh()
				return
			_open_dialog(DIALOG_NEW)
		&"rename_profile":
			# ⚠ 重命名**不享受**调试开关（业主要求调试只省"新建与删除"两步）
			_open_dialog(DIALOG_RENAME)
		&"delete_profile":
			# 最后一个档案：置灰的按钮也要有反馈（业主要求"被点击时提示玩家"）
			if _last_profile:
				_show_message(tr("ui.profile.last_profile"))
				return
			var profile = ProfileManager.active()
			if profile == null:
				return
			# 内测调试开关：免二次确认，直接删
			if GameSettings.debug_quick_profile:
				ProfileManager.remove_profile(profile.id)
				ProfileManager.ensure_active()
				profile_changed.emit()
				_selected_run_id = ""
				refresh()
				return
			_open_dialog(DIALOG_DELETE)
		&"delete_run":
			var profile = ProfileManager.active()
			if profile == null or _selected_run_id == "":
				return
			if _pending_delete.get("what", "") != "run":
				_pending_delete = {"what": "run", "id": _selected_run_id}
				refresh()
				return
			_pending_delete = {}
			profile.remove_run(_selected_run_id)
			ProfileManager.save_active()
			_selected_run_id = ""
			refresh()
		ACTION_CONTINUE:
			action_requested.emit(ACTION_CONTINUE)
		ACTION_CLOSE:
			action_requested.emit(ACTION_CLOSE)


## 一个随机的、不与任何现有档案重名的名字（调试开关的"直接新建"用）
func _random_free_name() -> String:
	var taken := _profile_names()
	return RandomNames.unique_name(RandomNames.random_name(), taken)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var found := _hit((event as InputEventMouseMotion).position)
		if found != _hover:
			_hover = found
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit := _hit(mouse.position)
	if hit.is_empty():
		return
	accept_event()
	_pending_delete = {}
	if String(hit["side"]) == "profile":
		var entry: Dictionary = _profile_rows[int(hit["index"])]
		if String(entry["id"]) != ProfileManager.active_id():
			ProfileManager.select_profile(String(entry["id"]))
			_selected_run_id = ""
			profile_changed.emit()
		refresh()
		return
	var row: Dictionary = _run_rows[int(hit["index"])]
	_selected_run_id = String(row["run"].get("id", ""))
	refresh()


## 命中哪一行的哪一侧（`{}` = 没命中）
func _hit(pos: Vector2) -> Dictionary:
	for index in _profile_rows.size():
		if _profile_row_rect(index).has_point(pos):
			return {"side": "profile", "index": index}
	for index in _run_rows.size():
		if _run_row_rect(index).has_point(pos):
			return {"side": "run", "index": index}
	return {}


# ---------------------------------------------------------------------------
# 弹窗（第 55 轮）
# ---------------------------------------------------------------------------

## 打开一个弹窗。`suggestion` 只有重名确认用（建议改成的新名字）。
func _open_dialog(kind: int, suggestion := "") -> void:
	_close_dialog()
	_dialog_kind = kind
	_dialog_suggestion = suggestion
	var dialog := Control.new()
	dialog.name = "Dialog"
	# 覆盖整屏 + STOP：既挡住"点到面板里的行"，也挡住"点到外面"（点外面 = 什么都不做）
	dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	dialog.z_index = 200
	add_child(dialog)
	_dialog = dialog
	# 底板与文字由这个子节点自己画（IGNORE 不吃点击，点击由 `_dialog` 统一接住）
	var frame := Control.new()
	frame.name = "Frame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(_draw_dialog_frame)
	dialog.add_child(frame)
	_dialog_frame = frame
	# 起名弹窗才有输入框
	if kind == DIALOG_NEW or kind == DIALOG_RENAME:
		var edit := LineEdit.new()
		edit.name = "NameEdit"
		edit.placeholder_text = tr("ui.profile.name_hint")
		edit.max_length = PlayerProfile.MAX_NAME_LENGTH
		edit.custom_minimum_size = Vector2(0.0, DIALOG_BUTTON_HEIGHT * _k())
		# ⚠ Enter（大键盘 / 小键盘）由 `text_submitted` 接住 —— 输入框拿着焦点时
		#   `_unhandled_key_input()` 收不到它（LineEdit 会吃掉并 accept）。
		edit.text_submitted.connect(func(_text: String): _confirm_dialog())
		dialog.add_child(edit)
		_dialog_edit = edit
		if kind == DIALOG_RENAME:
			var profile = ProfileManager.active()
			if profile != null:
				edit.text = profile.name
	# 按钮排
	if kind == DIALOG_NEW or kind == DIALOG_RENAME:
		var dice_button := _add_dialog_button(tr("ui.profile.dice"), DICE_BUTTON_WIDTH,
			Callable(self, "_roll_dice"))
		# ⚠ 第 55 轮：**骰子图标要能真的画出来**。
		#   按钮的默认字体是正文链（`core/fonts.gd` 的 `default` 样式），
		#   那里**没有** emoji 家族 —— 🎲 会变成一个"缺字框"（画出来是
		#   `0x1F3B2` 这样的十六进制豆腐块，业主完全看不懂那是什么）。
		#   因此这里显式改用 `emoji` 样式（见 `core/fonts.gd::STYLE_EMOJI`）。
		#   ⚠ 若这台机器上**一个 emoji 字体都没有**（`has_char` 为 false），
		#   就把按钮文字清空、改画手绘骰子（`_draw_dice_fallback`）——
		#   宁可画一个方块骰子，也不要给玩家看十六进制。
		var emoji_font := Fonts.of_style(Fonts.STYLE_EMOJI)
		if emoji_font != null and emoji_font.has_char(DICE_CHAR):
			dice_button.add_theme_font_override("font", emoji_font)
		else:
			dice_button.text = ""
			_dice_fallback = dice_button
	_add_dialog_button(tr("ui.profile.ok"), OK_BUTTON_WIDTH, Callable(self, "_confirm_dialog"))
	_add_dialog_button(tr("ui.profile.cancel"), CANCEL_BUTTON_WIDTH,
		Callable(self, "_close_dialog"))
	_layout_dialog()
	if _dialog_edit != null:
		_dialog_edit.grab_focus()


func _add_dialog_button(label: String, width: float, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(width * _k(), DIALOG_BUTTON_HEIGHT * _k())
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	_dialog.add_child(button)
	_dialog_buttons.append(button)
	return button


## 关掉弹窗（连输入框的引用一起清）
##
## ⚠ 第 55 轮修一个隐蔽的 bug：**必须先 `remove_child()` 再 `queue_free()`**。
##   `queue_free()` 是**延迟**释放（旧节点本帧还活着），于是：
##     ① 旧 `_dialog_frame` 在本帧仍会发出 `draw` 信号 ->
##        `_draw_dialog_frame()` 被调用，而此时 `_dialog_frame` **已经指向新 frame**；
##     ② 于是 Godot 报 *"Drawing is only allowed inside this node's `_draw()`"* ——
##        因为此刻"正在绘制"的节点是旧 frame，代码却往新 frame 上画。
##   档案面板是本工程里**唯一会连续开关同一个弹窗**的界面（重名确认就是
##   "起名弹窗 -> 重名弹窗 -> 再起名弹窗"），所以只有这里会撞上。
##   `remove_child()` 立刻把旧节点摘出场景树，它就不会再发 draw 信号了。
func _close_dialog() -> void:
	if _dialog != null:
		if _dialog.get_parent() != null:
			_dialog.get_parent().remove_child(_dialog)
		_dialog.queue_free()
	_dialog = null
	_dialog_frame = null
	_dialog_buttons.clear()
	_dialog_edit = null
	_dialog_kind = 0
	_dialog_suggestion = ""
	_dialog_origin = 0
	_dice_fallback = null
	queue_redraw()


## 缩放 / 语言变化后按原样重开弹窗（保留已输入的文字）
func _reopen_dialog(edit_text: String) -> void:
	var kind := _dialog_kind
	var suggestion := _dialog_suggestion
	var origin := _dialog_origin
	_open_dialog(kind, suggestion)
	_dialog_origin = origin
	if _dialog_edit != null:
		_dialog_edit.text = edit_text
		_dialog_edit.grab_focus()


## 弹窗的底板矩形（屏幕正中；尺寸按种类）
func _dialog_rect() -> Rect2:
	var size := NAME_DIALOG_SIZE
	match _dialog_kind:
		DIALOG_DELETE:
			size = DELETE_DIALOG_SIZE
		DIALOG_CONFLICT:
			size = CONFLICT_DIALOG_SIZE
	var k := _k()
	var pixel := size * k
	var visible := get_viewport().get_visible_rect()
	return Rect2(
		Vector2(
			roundf(visible.position.x + (visible.size.x - pixel.x) * 0.5),
			roundf(visible.position.y + (visible.size.y - pixel.y) * 0.5)),
		pixel)


## 弹窗按钮排的矩形（从左到右；起名弹窗多一颗骰子）
func _dialog_button_rects() -> Array:
	var k := _k()
	var rect := _dialog_rect()
	var widths: Array = [OK_BUTTON_WIDTH, CANCEL_BUTTON_WIDTH]
	if _dialog_kind == DIALOG_NEW or _dialog_kind == DIALOG_RENAME:
		widths = [DICE_BUTTON_WIDTH, OK_BUTTON_WIDTH, CANCEL_BUTTON_WIDTH]
	var total := 0.0
	for width in widths:
		total += float(width)
	total += DIALOG_BUTTON_GAP * float(widths.size() - 1)
	var x := rect.position.x + (rect.size.x - total * k) * 0.5
	var y := rect.end.y - (DIALOG_PADDING + DIALOG_BUTTON_HEIGHT) * k
	var rects: Array = []
	for width in widths:
		rects.append(Rect2(Vector2(x, y), Vector2(float(width) * k, DIALOG_BUTTON_HEIGHT * k)))
		x += (float(width) + DIALOG_BUTTON_GAP) * k
	return rects


## 起名弹窗的输入框矩形
func _dialog_edit_rect() -> Rect2:
	var k := _k()
	var rect := _dialog_rect()
	return Rect2(
		Vector2(rect.position.x + DIALOG_PADDING * k,
			rect.position.y + (DIALOG_PADDING + 20.0) * k),
		Vector2(rect.size.x - DIALOG_PADDING * 2.0 * k, DIALOG_BUTTON_HEIGHT * k))


func _layout_dialog() -> void:
	if _dialog == null:
		return
	var k := _k()
	var screen := get_viewport().get_visible_rect().size
	_dialog.position = Vector2.ZERO
	_dialog.size = screen
	if _dialog_frame != null:
		_dialog_frame.position = Vector2.ZERO
		_dialog_frame.size = screen
		_dialog_frame.queue_redraw()
	if _dialog_edit != null:
		var edit_rect := _dialog_edit_rect()
		_dialog_edit.position = edit_rect.position
		_dialog_edit.size = edit_rect.size
	var rects := _dialog_button_rects()
	for index in mini(rects.size(), _dialog_buttons.size()):
		var button: Button = _dialog_buttons[index]
		var rect: Rect2 = rects[index]
		button.position = rect.position
		button.size = rect.size


## 弹窗的标题键
func _dialog_title_key() -> String:
	match _dialog_kind:
		DIALOG_NEW:
			return "ui.profile.dialog_title_new"
		DIALOG_RENAME:
			return "ui.profile.dialog_title_rename"
		DIALOG_DELETE:
			return "ui.profile.dialog_title_delete"
		DIALOG_CONFLICT:
			return "ui.profile.dialog_title_conflict"
	return ""


## 弹窗的正文（起名弹窗没有正文）
func _dialog_message() -> String:
	match _dialog_kind:
		DIALOG_DELETE:
			var profile = ProfileManager.active()
			var name: String = profile.name if profile != null else ""
			return tr("ui.profile.delete_warning") % name
		DIALOG_CONFLICT:
			return tr("ui.profile.conflict") % _dialog_suggestion
	return ""


## 弹窗的键盘支持：Enter（大键盘 / 小键盘）= 确认，Esc = 取消。
##
## ⚠ 起名弹窗里 Enter 由输入框的 `text_submitted` 先接住（见 `_open_dialog()`），
##   这里兜底的是"输入框没拿到焦点"与删除 / 重名两个没有输入框的弹窗。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or _dialog_kind == 0:
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			accept_event()
			_confirm_dialog()
		KEY_ESCAPE:
			accept_event()
			_close_dialog()


## 弹窗的"确认"按种类分发
func _confirm_dialog() -> void:
	match _dialog_kind:
		DIALOG_NEW, DIALOG_RENAME:
			_confirm_name()
		DIALOG_DELETE:
			_confirm_delete()
		DIALOG_CONFLICT:
			_confirm_conflict()
		_:
			_close_dialog()


## 起名弹窗的确认：空名字 -> 提示；重名 -> 再弹一个重名确认；否则落盘。
func _confirm_name() -> void:
	if _dialog_kind != DIALOG_NEW and _dialog_kind != DIALOG_RENAME:
		return
	var wanted := PlayerProfile.sanitize_name(_dialog_edit.text if _dialog_edit != null else "")
	if wanted == "":
		_show_message(tr("ui.profile.name_empty"))
		return
	var taken := _profile_names()
	# 重命名时排除自己：改成同名 = 无事发生（不该弹"重名"）
	if _dialog_kind == DIALOG_RENAME:
		var profile = ProfileManager.active()
		if profile != null:
			taken.erase(profile.name)
	if taken.has(wanted):
		# 重名：问玩家要不要用"原名 (2)"这样的建议名
		var origin := _dialog_kind
		_open_dialog(DIALOG_CONFLICT, RandomNames.unique_name(wanted, _profile_names()))
		_dialog_origin = origin
		return
	_apply_name(wanted, _dialog_kind)


## 重名确认的"确定"：用建议名落盘（沿用原来的新建 / 重命名语义）
func _confirm_conflict() -> void:
	if _dialog_kind != DIALOG_CONFLICT:
		return
	_apply_name(_dialog_suggestion, _dialog_origin)


## 删除确认的"确定"：删掉当前档案（连它的全部进度），切到剩下的第一个
func _confirm_delete() -> void:
	if _dialog_kind != DIALOG_DELETE:
		return
	var profile = ProfileManager.active()
	_close_dialog()
	if profile == null:
		return
	ProfileManager.remove_profile(profile.id)
	ProfileManager.ensure_active()
	profile_changed.emit()
	_selected_run_id = ""
	refresh()


## 真正落一次名字（新建 -> 建档并切过去；重命名 -> 改当前档案）
func _apply_name(name: String, kind: int) -> void:
	match kind:
		DIALOG_NEW:
			ProfileManager.create_profile(name)
			profile_changed.emit()
		DIALOG_RENAME:
			var profile = ProfileManager.active()
			if profile != null:
				ProfileManager.rename_profile(profile.id, name)
	_close_dialog()
	_selected_run_id = ""
	refresh()


## 骰子按钮：随机一个"形容词 + 的 + 名词"名字（重名自动加 " (2)" 之类）
func _roll_dice() -> void:
	if _dialog_edit == null:
		return
	var taken := _profile_names()
	if _dialog_kind == DIALOG_RENAME:
		var profile = ProfileManager.active()
		if profile != null:
			taken.erase(profile.name)
	_dialog_edit.text = RandomNames.unique_name(RandomNames.random_name(), taken)
	_dialog_edit.grab_focus()


# ---------------------------------------------------------------------------
# 提示（第 55 轮）
# ---------------------------------------------------------------------------

func _show_message(text: String) -> void:
	if text == "":
		return
	_message.show(text)
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	# 提示的寿命走真实时间（厘秒）：见 `core/fading_message.gd`
	if not _message.is_visible():
		set_process(false)
		return
	_message.age(delta * 100.0)
	queue_redraw()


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


func _column_width() -> float:
	var k := _k()
	return (_panel_rect().size.x - PADDING * 2.0 * k - COLUMN_GAP * k) * 0.5


func _profile_row_rect(index: int) -> Rect2:
	var k := _k()
	var rect := _panel_rect()
	var x := rect.position.x + PADDING * k
	var y := rect.position.y + (PADDING + TITLE_HEIGHT + LIST_TOP) * k + index * ROW_HEIGHT * k
	return Rect2(Vector2(x, y), Vector2(_column_width(), (ROW_HEIGHT - 2.0) * k))


func _run_row_rect(index: int) -> Rect2:
	var k := _k()
	var rect := _panel_rect()
	var x := rect.position.x + (PADDING + COLUMN_GAP) * k + _column_width()
	var y := rect.position.y + (PADDING + TITLE_HEIGHT + LIST_TOP) * k + index * ROW_HEIGHT * k
	return Rect2(Vector2(x, y), Vector2(_column_width(), (ROW_HEIGHT - 2.0) * k))


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	rebuild_for_scale()


func _layout() -> void:
	var k := _k()
	var rect := _panel_rect()
	size = get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	var bottom := rect.position.y + rect.size.y - (PADDING + 16.0) * k
	var x := rect.position.x + PADDING * k
	# 左下角一排三个按钮：[新建][重命名][删除]（第 55 轮：输入框搬进弹窗了）
	var profile_actions := [&"create_profile", &"rename_profile", &"delete_profile"]
	var gap := 4.0 * k
	var width := (_column_width() - gap * float(profile_actions.size() - 1)) \
		/ float(profile_actions.size())
	for index in profile_actions.size():
		var button := _find_button(profile_actions[index])
		if button != null:
			button.position = Vector2(x + float(index) * (width + gap), bottom)
			button.size = Vector2(width, 16.0 * k)
	var right_x := rect.position.x + (PADDING + COLUMN_GAP) * k + _column_width()
	var continue_button := _find_button(ACTION_CONTINUE)
	if continue_button != null:
		continue_button.position = Vector2(right_x + _column_width() - 84.0 * k, bottom)
		continue_button.size = Vector2(84.0 * k, 16.0 * k)
	var delete_run := _find_button(&"delete_run")
	if delete_run != null:
		delete_run.position = Vector2(right_x + _column_width() - 84.0 * k, bottom - 18.0 * k)
		delete_run.size = Vector2(84.0 * k, 16.0 * k)
	var close_button := _find_button(ACTION_CLOSE)
	if close_button != null:
		close_button.position = Vector2(rect.position.x + rect.size.x - (PADDING + 40.0) * k,
			rect.position.y + (PADDING - 2.0) * k)
		close_button.size = Vector2(40.0 * k, 16.0 * k)
	_layout_dialog()
	queue_redraw()


func _draw() -> void:
	if not _open:
		return
	var k := _k()
	var visible_rect := get_viewport().get_visible_rect()
	draw_rect(Rect2(visible_rect.position, visible_rect.size), COLOR_SCRIM, true)
	var rect := _panel_rect()
	draw_rect(rect, UiTheme.COLOR_PANEL, true)
	draw_rect(rect, COLOR_BORDER, false, maxf(1.0, k))
	var font := Fonts.black()
	if font == null:
		return
	var small: int = 6 if _screen_ui == null else _screen_ui.font_size(6)
	var title_size: int = 9 if _screen_ui == null else _screen_ui.font_size(9)
	var title := tr("ui.profile.title")
	draw_string_outline(font, rect.position + Vector2(PADDING * k,
		PADDING * k + font.get_ascent(title_size)),
		title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, maxi(1, int(round(2.0 * k))),
		COLOR_BORDER)
	draw_string(font, rect.position + Vector2(PADDING * k,
		PADDING * k + font.get_ascent(title_size)),
		title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, COLOR_TITLE)
	# 左右两列的小标题
	_draw_small(font, small, tr("ui.profile.profiles"),
		Vector2(rect.position.x + PADDING * k,
			rect.position.y + (PADDING + TITLE_HEIGHT) * k + 14.0 * k))
	_draw_small(font, small, tr("ui.profile.runs"),
		Vector2(rect.position.x + (PADDING + COLUMN_GAP) * k + _column_width(),
			rect.position.y + (PADDING + TITLE_HEIGHT) * k + 14.0 * k))
	# 左边的档案行
	for index in _profile_rows.size():
		var entry: Dictionary = _profile_rows[index]
		var selected: bool = bool(entry["active"])
		var hovered: bool = _hover.get("side", "") == "profile" and int(_hover.get("index", -1)) == index
		var fill := COLOR_ROW_SELECTED if selected else (COLOR_ROW_HOVER if hovered else COLOR_ROW)
		var row_rect := _profile_row_rect(index)
		draw_rect(row_rect, fill, true)
		if selected:
			draw_rect(row_rect, COLOR_OK, false, maxf(1.0, k))
		var count := 0
		var profile = ProfileManager.active() if selected else null
		if profile != null:
			count = profile.run_count()
		else:
			count = _run_count_of(String(entry["id"]))
		var text := "%s  (%d)" % [String(entry["name"]), count]
		_draw_row_text(font, small, row_rect, text, COLOR_TEXT if selected else COLOR_TEXT_DIM)
	# 右边的进度行
	for index in _run_rows.size():
		var row: Dictionary = _run_rows[index]
		var run: Dictionary = row["run"]
		var is_selected: bool = String(run.get("id", "")) == _selected_run_id
		var is_hovered: bool = _hover.get("side", "") == "run" \
			and int(_hover.get("index", -1)) == index
		var run_fill := COLOR_ROW_SELECTED if is_selected \
			else (COLOR_ROW_HOVER if is_hovered else COLOR_ROW)
		var run_rect := _run_row_rect(index)
		draw_rect(run_rect, run_fill, true)
		if is_selected:
			draw_rect(run_rect, COLOR_OK, false, maxf(1.0, k))
		var cleared: bool = bool(run.get("cleared", false))
		var title_text := _level_name(String(run.get("level_id", "")))
		_draw_row_text(font, small, run_rect, title_text,
			COLOR_OK if cleared else COLOR_TEXT)
		_draw_small(font, small, _run_sub_text(run),
			Vector2(run_rect.position.x + 4.0 * k, run_rect.position.y + 8.0 * k),
			COLOR_TEXT_DIM)
	if _run_rows.is_empty():
		_draw_small(font, small, tr("ui.profile.no_runs"),
			Vector2(rect.position.x + (PADDING + COLUMN_GAP) * k + _column_width(),
				rect.position.y + (PADDING + TITLE_HEIGHT + LIST_TOP) * k + 4.0 * k),
			COLOR_WARN)
	if _pending_delete.get("what", "") == "run":
		_draw_small(font, small, tr("ui.profile.delete_hint"),
			Vector2(rect.position.x + PADDING * k,
				rect.position.y + rect.size.y - (PADDING + 34.0) * k), COLOR_WARN)
	_draw_message(font, small)


## 画淡出提示（第 55 轮）：居中对齐在**左列**、按钮排上方那一带
## （它是"新建 / 重命名 / 删除"与"最后一个档案"的反馈，画在按钮旁边最直观）。
func _draw_message(font: Font, size: int) -> void:
	if not _message.is_visible():
		return
	var k := _k()
	var rect := _panel_rect()
	var bottom := rect.position.y + rect.size.y - (PADDING + 16.0) * k
	var lines := _wrap_message(_message.text, _column_width() - 8.0 * k)
	var line_height := float(size) + 3.0 * k
	var center_x := rect.position.x + PADDING * k + _column_width() * 0.5
	var alpha: float = _message.alpha()
	# 多行时整块贴在按钮排上方（第一行在最上面）
	var top := bottom - 18.0 * k - line_height * float(maxi(0, lines.size() - 1))
	for index in lines.size():
		var line := String(lines[index])
		if line == "":
			continue
		var half := TextMetrics.optical_half_width(font, line, size)
		var pos := Vector2(roundf(center_x - half), roundf(top + line_height * float(index)))
		var color := Color(FadingMessage.COLOR_TEXT, alpha)
		var outline := Color(FadingMessage.COLOR_OUTLINE, alpha * 0.8)
		draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			maxi(1, int(round(k))), outline)
		draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## 按 `\n` 换行 + 按字符折行（与 `ui/main_menu.gd::_wrap_message()` 同一套做法）
func _wrap_message(text: String, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	if text == "":
		return lines
	var font := Fonts.black()
	var size: int = 6 if _screen_ui == null else _screen_ui.font_size(6)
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


## 只查某个档案的进度条数（非当前档案时用；读一次文件即可）
func _run_count_of(profile_id: String) -> int:
	var profile = PlayerProfile.load_by_id(profile_id)
	return profile.run_count() if profile != null else 0


func _draw_row_text(font: Font, size: int, rect: Rect2, text: String, color: Color) -> void:
	var k := _k()
	var pos := Vector2(rect.position.x + 4.0 * k,
		rect.position.y + 3.0 * k + font.get_ascent(size))
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		maxi(1, int(round(k))), COLOR_BORDER)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_small(font: Font, size: int, text: String, pos: Vector2,
		color := COLOR_TEXT_DIM) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		maxi(1, int(round(_k()))), COLOR_BORDER)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# ---------------------------------------------------------------------------
# 弹窗的底板与文字（挂在 `_dialog_frame` 的 `draw` 信号上）
# ---------------------------------------------------------------------------

func _draw_dialog_frame() -> void:
	if _dialog_frame == null or _dialog_kind == 0:
		return
	var k := _k()
	_dialog_frame.draw_rect(Rect2(Vector2.ZERO, _dialog_frame.size), DIALOG_SCRIM, true)
	var rect := _dialog_rect()
	_dialog_frame.draw_rect(rect, UiTheme.COLOR_PANEL, true)
	_dialog_frame.draw_rect(rect, COLOR_BORDER, false, maxf(1.0, 2.0 * k))
	var font := Fonts.black()
	if font == null:
		return
	var title_size: int = 9 if _screen_ui == null else _screen_ui.font_size(9)
	var small: int = 6 if _screen_ui == null else _screen_ui.font_size(6)
	# 标题（左上角）
	var title_key := _dialog_title_key()
	if title_key != "":
		var pos := Vector2(rect.position.x + DIALOG_PADDING * k,
			rect.position.y + DIALOG_PADDING * k + font.get_ascent(title_size))
		_dialog_frame.draw_string_outline(font, pos, tr(title_key),
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_size,
			maxi(1, int(round(2.0 * k))), COLOR_BORDER)
		_dialog_frame.draw_string(font, pos, tr(title_key),
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, COLOR_TITLE)
	# 正文（删除 / 重名弹窗；起名弹窗没有）
	var message := _dialog_message()
	if message != "":
		var warn: bool = _dialog_kind == DIALOG_DELETE
		var color := COLOR_WARN if warn else COLOR_TEXT
		var lines := _wrap_message(message, rect.size.x - DIALOG_PADDING * 2.0 * k)
		var line_height := float(small) + 3.0 * k
		var center_x := rect.position.x + rect.size.x * 0.5
		var y := rect.position.y + (DIALOG_PADDING + 20.0) * k + font.get_ascent(small)
		for line in lines:
			if String(line) == "":
				y += line_height
				continue
			var half := TextMetrics.optical_half_width(font, String(line), small)
			var pos := Vector2(roundf(center_x - half), roundf(y))
			_dialog_frame.draw_string_outline(font, pos, String(line),
				HORIZONTAL_ALIGNMENT_LEFT, -1, small, maxi(1, int(round(k))), COLOR_BORDER)
			_dialog_frame.draw_string(font, pos, String(line),
				HORIZONTAL_ALIGNMENT_LEFT, -1, small, color)
			y += line_height
	# 骰子的**手绘兜底**（这台机器没有能画 🎲 的字体时）
	_draw_dice_fallback()


## **手绘骰子**（第 55 轮）：emoji 字体不存在时的兜底图标。
##
## 画一个圆角方块 + 五个点（标准骰子的 5 点面）。画在 `_dialog_frame` 上，
## 因此位置要用按钮的 `position` / `size` 换算到 frame 的坐标系
## （frame 与按钮都是 `_dialog` 的子节点，坐标系相同）。
func _draw_dice_fallback() -> void:
	if _dice_fallback == null or not is_instance_valid(_dice_fallback):
		return
	var k := _k()
	var button := _dice_fallback
	var side := minf(button.size.x, button.size.y) - 4.0 * k
	if side <= 2.0 * k:
		return
	var center := button.position + button.size * 0.5
	var rect := Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side))
	_dialog_frame.draw_rect(rect, COLOR_TEXT, true)
	_dialog_frame.draw_rect(rect, COLOR_BORDER, false, maxf(1.0, k))
	# 五个点：四角 + 正中
	var pip := maxf(1.0, side * 0.16)
	var offset := side * 0.26
	var spots := [
		Vector2(-offset, -offset), Vector2(offset, -offset),
		Vector2(-offset, offset), Vector2(offset, offset), Vector2.ZERO,
	]
	for spot in spots:
		var at: Vector2 = center + (spot as Vector2) - Vector2(pip, pip) * 0.5
		_dialog_frame.draw_rect(Rect2(at, Vector2(pip, pip)), COLOR_BORDER, true)


## 调试读数
func describe() -> String:
	return "profile panel open=%s profiles=%d runs=%d selected=%s dialog=%d" % [
		str(_open), _profile_rows.size(), _run_rows.size(), _selected_run_id, _dialog_kind]
