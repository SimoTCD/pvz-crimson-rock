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
## 第 57 轮：调试开关是**设备设置**（跟着这台设备走，不跟存档）
const DeviceSettings = preload("res://core/device_settings.gd")
## 第 57 轮：内测模式总开关（调试相关的一行只在它为真时才建）
const BetaMode = preload("res://core/beta_mode.gd")
## 第 57 轮：关卡表（"全解锁存档"要知道有哪些关卡）
const CampaignData = preload("res://core/data/campaign_data.gd")
## 第 57 轮：存档栏那一行的显示内容（名字 + 关卡号 / 周目 / 奖杯）
const ProfileSummary = preload("res://core/profile_summary.gd")
## 提示文本的 `\n` / `\\` 转义（第 40 轮起全工程警告文本的统一约定）
const TextEscapes = preload("res://core/text_escapes.gd")

## 换了当前档案（调用方要重新读设置）
signal profile_changed
## 面板上的动作：`&"continue"`（继续选中的那条进度）/ `&"close"`（关闭面板）
signal action_requested(action: StringName)

const ACTION_CONTINUE := &"continue"
const ACTION_CLOSE := &"close"
## **取用这个档案**（第 59 轮：双击档案行 / 按回车）。
##
## 与 `ACTION_CLOSE` 的区别：它**先选中那个档案**（`ProfileManager.select_profile()`），
## 再让调用方关闭面板 —— 业主的原话：*"双击一个档案应当可以直接选择并取用这个档案，
## 并关闭这个界面"*。
const ACTION_USE_PROFILE := &"use_profile"

## ── 双击判定（第 59 轮）──────────────────────────────────────
## 两次点击之间最多隔这么久（毫秒）算"双击"（系统默认约 500，这里略短一点，手感更跟手）
const DOUBLE_CLICK_MS := 350
## 两次点击的位置差不超过这么多（虚拟像素）才算"同一处"
const DOUBLE_CLICK_DIST := 6.0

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
## ── 第 59 轮：**双击判定**的状态 ──────────────────────────────
## 上一次左键点击的时间（毫秒）与位置（用于判断"这是不是第二下"）
var _last_click_ms: int = -1
var _last_click_pos: Vector2 = Vector2.ZERO
## 上一次双击命中的**档案 id**（双击的两次必须是同一行）
var _last_click_profile: String = ""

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
	# 第 57 轮：调试开关的初始状态（"全解锁存档"按钮跟着它显示/隐藏）
	_refresh_debug_buttons()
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
	# ── 第 57 轮：**调试开关搬到存档管理页面** ──────────────────────
	# 业主要求：*"「调试：快速档案操作」的设置项从设置项中移除。
	# 改为在存档管理页面里新建一个调试开关。如果调试开关开启，那么新建的存档
	# 直接是随机名称（不需要二次确认），删除存档不需要二次确认，并且显示且启用
	# 一个额外的按钮，可以用来新建一个所有内容都已经解锁、所有关卡都已经解锁并
	# 通关了的存档。"*
	# ⚠ 这一行**只在内测版建**（`core/beta_mode.gd::ENABLED`）——
	#   正式版把那个常量改成 false，这一行连同"全解锁存档"按钮一起消失。
	if BetaMode.ENABLED:
		_add_toggle_button("ui.profile.debug_quick", &"debug_quick", false)
		_add_button("ui.profile.debug_unlock_all", &"debug_unlock_all", false)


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


## **一个"开关"按钮**（第 57 轮：存档管理页面里的调试开关）。
##
## 它是**内置控件**而不是手绘：开关需要能点、能显示开/关两种状态，
## 而本工程的手绘开关习惯是"文字 + 配色"（见设置面板的 `_refresh_toggle_look()`）。
## 这里用同样的办法：文字随状态变，靠 `button_pressed` 记真值。
func _add_toggle_button(label_key: String, action: StringName, accent: bool) -> void:
	var button := Button.new()
	button.text = tr(label_key)
	button.toggle_mode = true
	button.button_pressed = GameSettings.debug_quick_profile
	button.custom_minimum_size = Vector2(0.0, 16.0 * _k())
	if accent:
		button.theme_type_variation = &"AccentButton"
	button.focus_mode = Control.FOCUS_NONE
	button.toggled.connect(func(pressed: bool): _on_toggle(action, pressed))
	add_child(button)
	_buttons.append({"node": button, "action": action})


## 开关被点动（只在调试开关这一处用）
func _on_toggle(action: StringName, pressed: bool) -> void:
	if action == &"debug_quick":
		GameSettings.debug_quick_profile = pressed
		# ⚠ 立刻落盘：调试开关是**设备设置**（第 57 轮），跟着这台设备走。
		DeviceSettings.save_from_game_settings()
		# 开关状态变了，"全解锁存档"按钮的可见性也要跟着变
		_refresh_debug_buttons()
		queue_redraw()


## **刷新调试相关按钮的可见性**（调试开关关着时，"全解锁存档"按钮不显示也不可用）。
func _refresh_debug_buttons() -> void:
	var unlock_button := _find_button(&"debug_unlock_all")
	if unlock_button != null:
		unlock_button.visible = GameSettings.debug_quick_profile
		unlock_button.disabled = not GameSettings.debug_quick_profile
	var toggle_button := _find_button(&"debug_quick")
	if toggle_button != null:
		toggle_button.set_pressed_no_signal(GameSettings.debug_quick_profile)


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
		&"debug_unlock_all":
			_create_unlocked_profile()


## **新建一个"全解锁"存档**（第 57 轮：调试开关开启时才可用）。
##
## 业主要求：*"显示且启用一个额外的按钮，可以用来新建一个所有内容都已经解锁、
## 所有关卡都已经解锁并通关了的存档。"*
##
## 做法：建一个**普通的新档案**（名字随机、不重名），然后调
## `PlayerProfile.unlock_everything()`（植物 + 增益全解锁、正式冒险解锁、
## 所有关卡标记为已通关），最后落盘。
##
## ⚠ 名字沿用"调试模式新建档案"的那一套（随机不重名）—— 它本来就是调试功能。
func _create_unlocked_profile() -> void:
	if not GameSettings.debug_quick_profile:
		return
	var created = ProfileManager.create_profile(_random_free_name())
	if created == null:
		_show_message(tr("ui.profile.debug_create_failed"))
		return
	created.unlock_everything(_all_level_ids())
	ProfileManager.save_active()
	profile_changed.emit()
	_selected_run_id = ""
	refresh()
	_show_message(tr("ui.profile.debug_unlocked_created"))


## **关卡表里的全部关卡 id**（"全解锁存档"要用）。
##
## ⚠ 关卡表读不到时返回空数组 —— 那时存档只是"植物与增益全解锁"，
##   关卡不会变成已通关（而不是崩掉）。
func _all_level_ids() -> Array:
	var campaign = _campaign
	if campaign == null:
		return []
	var result: Array = []
	for index in campaign.level_count():
		var level = campaign.level_at(index)
		if level != null:
			result.append(String(level.id))
	return result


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
		var profile_id := String(entry["id"])
		# ⚠ **第 59 轮：双击 = 直接取用这个档案并关闭面板**
		#   （业主：*"双击一个档案应当可以直接选择并取用这个档案，并关闭这个界面"*）。
		#   判据：与上一下点击**时间够近** + **位置够近** + **同一行**。
		if _is_double_click(mouse.position, profile_id):
			_use_profile(profile_id)
			return
		# 记下这一下（给"双击的第二下"判定用）
		_last_click_ms = Time.get_ticks_msec()
		_last_click_pos = mouse.position
		_last_click_profile = profile_id
		if profile_id != ProfileManager.active_id():
			ProfileManager.select_profile(profile_id)
			_selected_run_id = ""
			profile_changed.emit()
		refresh()
		return
	var row: Dictionary = _run_rows[int(hit["index"])]
	_selected_run_id = String(row["run"].get("id", ""))
	refresh()


## **这一下是不是"双击的第二下"**（第 59 轮）。
##
## 三个条件都要成立：距上一下够近（时间 + 位置）、而且是**同一行**。
func _is_double_click(pos: Vector2, profile_id: String) -> bool:
	if _last_click_ms < 0:
		return false
	if profile_id != _last_click_profile:
		return false
	var now := Time.get_ticks_msec()
	if now - _last_click_ms > DOUBLE_CLICK_MS:
		return false
	if pos.distance_to(_last_click_pos) > DOUBLE_CLICK_DIST * _k():
		return false
	return true


## **取用这个档案**（第 59 轮：双击 / 回车都走这里）。
##
## 做两件事：① 把它设为当前档案（`ProfileManager.select_profile()`）；
## ② 通知调用方**关闭面板**（`ACTION_USE_PROFILE`）。
func _use_profile(profile_id: String) -> void:
	if profile_id == "":
		return
	if profile_id != ProfileManager.active_id():
		ProfileManager.select_profile(profile_id)
		_selected_run_id = ""
		profile_changed.emit()
	_last_click_ms = -1
	_last_click_profile = ""
	action_requested.emit(ACTION_USE_PROFILE)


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
##
## ⚠ 第 69 轮：判据加上 **`visible`** —— Godot 的 `_unhandled_key_input`
##   **逆树序分发**且**隐藏节点照样收得到键**；本面板被图鉴盖住时
##   （`scenes/main.gd::_open_almanac()` 只把它 `visible = false`，
##   `_open` 仍是 true），若不判 `visible`，它会先收到键并 `accept_event()`，
##   把键吃掉（图鉴就收不到了）。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or not visible:
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	# ⚠ 第 59 轮：**没有弹窗时**，回车 = **取用当前选中的档案并关闭面板**
	#   （业主：*"按回车键（大键盘/小键盘上的回车键都可以）应当可以直接取用
	#   当前已经选中的档案，并关闭这个界面"*）。
	#   ⚠ 大键盘（`KEY_ENTER`）与小键盘（`KEY_KP_ENTER`）都认。
	if _dialog_kind == 0:
		if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER \
				or key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
			accept_event()
			_use_profile(ProfileManager.active_id())
			return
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
	# ── 第 57 轮：调试开关 + "全解锁存档"按钮（**在按钮排上面一行**）─────
	# 位置有意：按钮排（新建 / 重命名 / 删除）在最下面一行，调试那一行放在它
	# **上面** —— 调试功能是"平时看不见、开了才用"的东西，不该抢主按钮的位置。
	# 「全解锁存档」按钮**只有调试开关开着时才显示**（`_refresh_debug_buttons()`）。
	var debug_toggle := _find_button(&"debug_quick")
	if debug_toggle != null:
		debug_toggle.position = Vector2(x, bottom - 18.0 * k)
		debug_toggle.size = Vector2(_column_width() * 0.5 - 2.0 * k, 16.0 * k)
	var unlock_button := _find_button(&"debug_unlock_all")
	if unlock_button != null:
		unlock_button.position = Vector2(x + _column_width() * 0.5 + 2.0 * k, bottom - 18.0 * k)
		unlock_button.size = Vector2(_column_width() * 0.5 - 2.0 * k, 16.0 * k)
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
		_draw_profile_row(font, small, row_rect, String(entry["id"]), selected)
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


## **一个档案行**（第 57 轮：改成业主要的新格式）。
##
## 业主的规格：*"存档栏中，左对齐的部分显示存档名+已经解锁的冒险模式的最新一关的关卡名
## （教程关为形如"T-1"的形式，正式关卡为形如"1-1"的形式，如果冒险模式的所有关卡已经
## 全部通关则显示"X周目"……），右对齐的部分显示奖杯数/最大奖杯数。
## 所以，现在的一个存档大概会显示为：【玩家名 (1-3)        0/0 🏆】"*
##
## ⚠ **三段文字、三种颜色**：
##   ① 档案名 —— **默认颜色**（选中的用亮一点的那档）；
##   ② `(1-3)` / `2周目` —— **当前存档的难度对应的颜色**
##      （简单 = 绿 / 普通 = 黄 / 困难 = 红，见 `core/difficulty.gd::COLOR_*`）；
##   ③ `0/0 🏆` —— **默认颜色**，**右对齐**。
func _draw_profile_row(font: Font, size: int, rect: Rect2, profile_id: String,
		selected: bool) -> void:
	var k := _k()
	var profile = _profile_by_id(profile_id)
	var base_color := COLOR_TEXT if selected else COLOR_TEXT_DIM
	var left := ProfileSummary.left_text(profile, _campaign)
	var name_text := String(left["name"])
	var progress_text := String(left["progress"])
	# ── ① 档案名（默认颜色）
	var x := rect.position.x + 4.0 * k
	var y := rect.position.y + 3.0 * k + font.get_ascent(size)
	draw_string_outline(font, Vector2(x, y), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		size, maxi(1, int(round(k))), COLOR_BORDER)
	draw_string(font, Vector2(x, y), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		base_color)
	# ── ② 进度（**难度颜色**）
	if progress_text != "":
		var px := x + TextMetrics.optical_half_width(font, name_text, size) * 2.0
		var difficulty := GameSettings.global_difficulty
		if profile != null and profile.has_method("difficulty_for_display"):
			difficulty = profile.difficulty_for_display()
		var accent := Difficulty.color(difficulty)
		draw_string_outline(font, Vector2(px, y), progress_text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, size, maxi(1, int(round(k))), COLOR_BORDER)
		draw_string(font, Vector2(px, y), progress_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			size, accent)
	# ── ③ 奖杯（默认颜色，**右对齐**）
	# ⚠ 奖杯图标是**手绘**的（宽度 = `_trophy_width()`，emoji 在正文字体下是缺字框），
	#   因此文字与图形之间要**留出图形那么宽**的位置，否则两者会压在一起。
	# ⚠ 第 59 轮：业主要求"奖杯数量和奖杯图标之间也应当留一个空格" ——
	#   因此留白 = **一个空格** + 图形本身的宽度。
	var right_text := ProfileSummary.right_text(profile)
	var half := TextMetrics.optical_half_width(font, right_text, size)
	var trophy_w := _trophy_width()
	var space_w := _trophy_space_width(font, size)
	var rx := rect.end.x - 4.0 * k - trophy_w - space_w - half * 2.0
	draw_string_outline(font, Vector2(rx, y), right_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		size, maxi(1, int(round(k))), COLOR_BORDER)
	draw_string(font, Vector2(rx, y), right_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		base_color)
	_draw_trophy_icon(Vector2(rect.end.x - 4.0 * k - trophy_w, y - font.get_ascent(size) * 0.9),
		base_color)


## **奖杯数字与奖杯图标之间那一个空格的宽度**（第 59 轮）。
##
## 用**当前字体**量一个空格的实际宽度（不同字体的空格宽度不一样，
## 写死一个虚拟像素数会在某些字体下留得太多或太少）。
func _trophy_space_width(font: Font, size: int) -> float:
	if font == null:
		return 2.0 * _k()
	return TextMetrics.optical_half_width(font, " ", size) * 2.0


## **奖杯图形的总宽**（`_draw_trophy_icon()` 画出来的那个宽）。
func _trophy_width() -> float:
	return 10.0 * _k()


## **手绘一个奖杯**（第 57 轮）。
##
## ⚠ 为什么不直接写 "🏆" 文字：emoji 需要 emoji 字体（`core/fonts.gd` 的
##   `STYLE_EMOJI`），而这里画在**档案行的正文**里（用正文字体）——
##   于是它会变成 `0x1F3C6` 这样的缺字框。
##   因此这里手绘：一个杯身 + 两侧把手 + 底座。
func _draw_trophy_icon(top_left: Vector2, color: Color) -> void:
	var k := _k()
	var w := 7.0 * k
	var h := 8.0 * k
	# ⚠ 左侧把手会**向左伸出** 1.5k，因此整体右移 1.5k ——
	#   这样图形实际占的区间正好是 [top_left, top_left + 10k]（= `_trophy_width()`）。
	var origin := top_left + Vector2(1.5 * k, 0.0)
	var cup := Rect2(origin, Vector2(w, h * 0.62))
	draw_rect(cup, color, true)
	# 两侧把手
	draw_rect(Rect2(origin + Vector2(-1.5 * k, 1.0 * k), Vector2(1.5 * k, 2.5 * k)),
		color, true)
	draw_rect(Rect2(origin + Vector2(w, 1.0 * k), Vector2(1.5 * k, 2.5 * k)), color, true)
	# 杯柱 + 底座
	draw_rect(Rect2(origin + Vector2(w * 0.5 - 0.75 * k, h * 0.62),
		Vector2(1.5 * k, h * 0.2)), color, true)
	draw_rect(Rect2(origin + Vector2(w * 0.5 - 2.0 * k, h * 0.82),
		Vector2(4.0 * k, 1.4 * k)), color, true)


## **按 id 找到档案对象**（档案栏里画某一行时要用它的名字 / 难度 / 奖杯）。
func _profile_by_id(profile_id: String):
	for entry in ProfileManager.profiles():
		if String(entry["id"]) == profile_id:
			return ProfileManager.profile_by_id(profile_id)
	return null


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
