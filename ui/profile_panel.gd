extends Control

## **玩家档案与进度管理面板**（第 33 轮新增，路线图 F1 的界面部分）。
##
## 对应业主草图上左上角那块"蓝色区域"：*"用户可以在此管理存档"*。
##
## ── 两层结构（按业主第 33 轮的模型）──────────────────────────
##   左边 = **玩家档案**（不设上限）：点一下切换、可以新建/改名/删除；
##   右边 = **当前档案下的游戏进度**（任意数量）：点一下选中，可以继续/删除。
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

## 换了当前档案（调用方要重新读设置）
signal profile_changed
## 面板上的动作：`&"continue"`（继续选中的那条进度）/ `&"close"`（关闭面板）
signal action_requested(action: StringName)

const ACTION_CONTINUE := &"continue"
const ACTION_CLOSE := &"close"

## ── 布局（虚拟像素）──────────────────────────────────────────
const PANEL_SIZE := Vector2(432.0, 236.0)
const PADDING := 8.0
const TITLE_HEIGHT := 18.0
const ROW_HEIGHT := 15.0
const LIST_TOP := 26.0
## 左右两列的宽度（中间留 6 像素缝）
const COLUMN_GAP := 8.0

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

var _screen_ui = null
var _campaign = null
var _open: bool = false
var _theme: Theme = null

## 当前选中的进度 id（右边的列表）
var _selected_run_id: String = ""
## 删除确认：先点一次"删除"，再点一次才真的删（`{"what": "profile"/"run", "id": ...}`）
var _pending_delete: Dictionary = {}
## 悬停行：`{"side": "profile"/"run", "index": 0}`
var _hover: Dictionary = {}

var _profile_rows: Array = []
var _run_rows: Array = []
var _name_edit: LineEdit = null
var _buttons: Array = []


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
	queue_redraw()


func rebuild_for_scale() -> void:
	_rebuild_theme()
	if _open:
		_build_controls()
		refresh()
		_layout()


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
# 控件（只有文本框与按钮用内置控件；列表是手绘的）
# ---------------------------------------------------------------------------

func _build_controls() -> void:
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.placeholder_text = tr("ui.profile.name_hint")
	_name_edit.max_length = PlayerProfile.MAX_NAME_LENGTH
	_name_edit.custom_minimum_size = Vector2(96.0 * _k(), 16.0 * _k())
	add_child(_name_edit)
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
	# 按钮的可点状态
	var delete_profile := _find_button(&"delete_profile")
	if delete_profile != null:
		delete_profile.disabled = _profile_rows.size() <= 1
		delete_profile.text = tr("ui.profile.delete_confirm") \
			if _pending_delete.get("what", "") == "profile" else tr("ui.profile.delete")
	var continue_button := _find_button(ACTION_CONTINUE)
	if continue_button != null:
		continue_button.disabled = _selected_run_id == ""
	var delete_run := _find_button(&"delete_run")
	if delete_run != null:
		delete_run.disabled = _selected_run_id == ""
		delete_run.text = tr("ui.profile.delete_confirm") \
			if _pending_delete.get("what", "") == "run" else tr("ui.profile.delete_run")
	queue_redraw()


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
# 交互
# ---------------------------------------------------------------------------

func _on_action(action: StringName) -> void:
	match action:
		&"create_profile":
			var wanted := _name_edit.text if _name_edit != null else ""
			var created = ProfileManager.create_profile(wanted)
			if created != null and _name_edit != null:
				_name_edit.text = ""
			_pending_delete = {}
			profile_changed.emit()
			refresh()
		&"rename_profile":
			var profile = ProfileManager.active()
			if profile != null and _name_edit != null and _name_edit.text.strip_edges() != "":
				ProfileManager.rename_profile(profile.id, _name_edit.text)
				_name_edit.text = ""
				refresh()
		&"delete_profile":
			var profile = ProfileManager.active()
			if profile == null:
				return
			# 两步确认（手绘界面里没有系统对话框，用一个"再点一次"代替）
			if _pending_delete.get("what", "") != "profile":
				_pending_delete = {"what": "profile", "id": profile.id}
				refresh()
				return
			_pending_delete = {}
			ProfileManager.remove_profile(profile.id)
			ProfileManager.ensure_active()
			profile_changed.emit()
			_selected_run_id = ""
			refresh()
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
	if _name_edit != null:
		_name_edit.position = Vector2(x, bottom)
		_name_edit.size = Vector2(_column_width() - 70.0 * k, 16.0 * k)
	var create := _find_button(&"create_profile")
	if create != null:
		create.position = Vector2(x + _column_width() - 68.0 * k, bottom)
		create.size = Vector2(32.0 * k, 16.0 * k)
	var rename_button := _find_button(&"rename_profile")
	if rename_button != null:
		rename_button.position = Vector2(x + _column_width() - 34.0 * k, bottom)
		rename_button.size = Vector2(34.0 * k, 16.0 * k)
	var delete_profile := _find_button(&"delete_profile")
	if delete_profile != null:
		delete_profile.position = Vector2(x, bottom - 18.0 * k)
		delete_profile.size = Vector2(60.0 * k, 16.0 * k)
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
	if _pending_delete.get("what", "") == "profile" or _pending_delete.get("what", "") == "run":
		_draw_small(font, small, tr("ui.profile.delete_hint"),
			Vector2(rect.position.x + PADDING * k,
				rect.position.y + rect.size.y - (PADDING + 34.0) * k), COLOR_WARN)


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


## 调试读数
func describe() -> String:
	return "profile panel open=%s profiles=%d runs=%d selected=%s" % [
		str(_open), _profile_rows.size(), _run_rows.size(), _selected_run_id]
