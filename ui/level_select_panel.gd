extends Control

## **选关界面**（第 54 轮新增，路线图 F3 的最后一块）。
##
## ── 它是什么 ─────────────────────────────────────────────────
##   业主第 54 轮：*"如果玩家当前的设置是「【继续冒险】按钮的行为是进入选关界面」
##   （而不是直接继续下一关），并且玩家已经解锁了正式冒险关卡……那么玩家在主界面中
##   点击继续冒险按钮时，玩家会进入选关界面。"*
##
##   完整规则见设计文档 **11.14**，要点：
##     · **入口**：主菜单「开始冒险 / 继续冒险」-> `scenes/main.gd` 判断
##       （设置开着 + `PlayerProfile.formal_adventure_unlocked`）后才打开本界面；
##     · **场景（大场景）**：由关卡 id 的命名规范派生（`场景_第几关`，见 2.17）——
##       一个场景 = 选关界面的一页，用**页签**或**左右箭头**切换；
##     · **关卡解锁**：第一关永远能玩，其余要前一关已通关
##       （`CampaignData.is_level_unlocked()`，唯一判据）；
##     · **货币**：金币 / 宝石各有一个"解锁后才显示"的开关（F4 预留字段）。
##
## ⚠ **第 62 轮**：打开时**先回到上次退出时所在的大场景**（业主：*"选关界面应记忆
##   玩家上一次退出该界面时的场景并回到该场景，而非总是回到'教程'这个大场景"*）——
##   记在 `PlayerProfile.last_level_select_scene`，退出（`close_panel()`）时写并落盘；
##   记的找不到 / 没记过才回落到"第一个还有未通关关卡的场景"。
##
## ── 布局（480×270 设计画布）──────────────────────────────────
##   ```
##   ┌──────────────────────────────────────────────────────────┐
##   │ [返回]   冒险模式 · 选关        [金币 12][图鉴][商店][设置] │  <- 顶栏
##   │ ┌────────┬────────┐   （场景页签，等宽弹性）               │
##   │ │  教程  │ 第1场景 │                                       │
##   │ └────────┴────────┘                                       │
##   │  ◀     ①────②────③────④────⑤      ▶   （关卡节点 + 路径） │
##   │              点击关卡开始游戏                              │  <- 底部提示
##   └──────────────────────────────────────────────────────────┘
##   ```
##
## ── 工程约定（与 `ui/almanac_panel.gd` 同一套）──────────────────
##   · 几何量一律写成**设计像素**再乘 `_k()`；字号走 `_screen_ui.font_size()`；
##   · 所有矩形都从 `_xxx_rect()` 出来，**绘制与命中判定共用**（HANDOFF 4.41）；
##   · 整屏 `Control` 必须把自身铺满可见矩形，否则鼠标完全点不动（HANDOFF 4.84）；
##   · 文字走 `core/text_draw.gd`（唯一实现）；提示走 `core/fading_message.gd`；
##   · 按钮只认**左键**（HANDOFF 4.19）；无自然语言字面串（全部 `tr()`）。
##
## 实现约定：不使用 class_name，一律通过
##   const LevelSelectPanel = preload("res://ui/level_select_panel.gd")
## 引用。

## 面板关闭（`scenes/main.gd` 用它把主菜单重新显示出来）
signal closed
## 顶栏上的按钮（参数：`ACTION_*`；关卡节点不走这个信号，见 `level_play_requested`）
signal action_requested(action: StringName)
## 玩家点了一个**已解锁**的关卡节点（参数是 `LevelData` 资源）
signal level_play_requested(level: Resource)

const Fonts = preload("res://core/fonts.gd")
const TextDraw = preload("res://core/text_draw.gd")
const TextMetrics = preload("res://core/text_metrics.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const FadingMessage = preload("res://core/fading_message.gd")
const CampaignData = preload("res://core/data/campaign_data.gd")
## **玩法功能记号**（第 58 轮：货币 / 图鉴按钮要不要出现）
const Unlocks = preload("res://core/unlocks.gd")
## 第 62 轮：退出时把"上次所在的大场景"写进档案并落盘
const ProfileManager = preload("res://core/profile_manager.gd")

const ACTION_BACK := &"back"
const ACTION_SETTINGS := &"settings"
const ACTION_ALMANAC := &"almanac"
const ACTION_SHOP := &"shop"

# ---------------------------------------------------------------------------
# 布局（**设计像素**，使用时一律乘 `_k()`）
# ---------------------------------------------------------------------------

## 面板距屏幕边缘的留白
const MARGIN := 4.0
## 顶栏（返回 / 标题 / 货币 / 按钮）
const TOP_HEIGHT := 20.0
const BUTTON_SIZE := Vector2(30.0, 16.0)
const BUTTON_GAP := 3.0
## 货币小签（金币 / 宝石）：最小宽度，文字更宽时按文字撑开
const CHIP_SIZE := Vector2(44.0, 14.0)
const CHIP_GAP := 3.0
## 场景页签行
const TAB_HEIGHT := 16.0
const TAB_GAP := 3.0
## 关卡节点：一排最多几个（多余的换行）；节点之间的路径间距
const NODE_COLS := 6
const NODE_SIZE := Vector2(46.0, 42.0)
const NODE_GAP := Vector2(12.0, 10.0)
## 场景切换箭头（屏幕左右边缘）
const ARROW_SIZE := Vector2(12.0, 26.0)

# ---------------------------------------------------------------------------
# 配色
# ---------------------------------------------------------------------------
## 背景：深草坪绿（与图鉴列表页的深青同一思路——内容卡片是浅色，底板压深）
const COLOR_BOARD := Color(0.10, 0.26, 0.12)
const COLOR_BOARD_EDGE := Color(0.05, 0.15, 0.06)
## 关卡节点
const COLOR_NODE := Color(0.91, 0.87, 0.72)
const COLOR_NODE_CLEARED := Color(0.62, 0.82, 0.50)
const COLOR_NODE_LOCKED := Color(0.34, 0.36, 0.33)
const COLOR_NODE_HOVER := Color(1.0, 0.96, 0.82)
## 节点之间的路径线
const COLOR_PATH := Color(0.72, 0.66, 0.42, 0.9)
## 通用描边 / 文字
const COLOR_BORDER := Color(0.05, 0.09, 0.04, 0.95)
const COLOR_TEXT_DARK := Color(0.10, 0.09, 0.04, 1)
const COLOR_TEXT_DIM := Color(0.62, 0.63, 0.58, 1)
const COLOR_TEXT_LIGHT := Color(0.97, 0.96, 0.90, 1)
## 强调（当前关卡的描边环 / 已通关徽章 / 未解锁徽章）
const COLOR_ACCENT := Color(1.0, 0.85, 0.25, 1)
const COLOR_OK := Color(0.30, 0.62, 0.24, 1)
const COLOR_LOCKED := Color(0.80, 0.34, 0.26, 1)
## 顶栏按钮 / 页签
const COLOR_BUTTON := Color(0.26, 0.34, 0.44, 0.97)
const COLOR_BUTTON_HOVER := Color(0.34, 0.44, 0.56, 0.97)
const COLOR_TAB := Color(0.20, 0.30, 0.22, 0.97)
const COLOR_TAB_ACTIVE := Color(0.46, 0.62, 0.34, 0.97)
## 货币小签
const COLOR_COIN := Color(0.88, 0.72, 0.26, 0.97)
const COLOR_GEM := Color(0.52, 0.74, 0.95, 0.97)

var _screen_ui = null
var _campaign = null
var _profile = null

var _open: bool = false
## 当前场景在 `scene_ids_in_order()` 里的下标
var _scene_index: int = 0
## 鼠标悬停的热区 id（`""` = 没有）
var _hover_id: String = ""
## 当前所有可点击热区：`[{id: String, rect: Rect2, enabled: bool}]`
var _hotspots: Array = []
## 底部提示（与主菜单同一套规则：保持 2.5 秒 + 匀速淡出 0.5 秒）
var _message := FadingMessage.new()
var _message_lines: Array[String] = []


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	focus_mode = Control.FOCUS_ALL
	# ⚠ **必须把自身铺满可见矩形**：`Control` 的鼠标命中按它自己的 `size` 判定，
	#   不设 size 时它只有 (0,0) —— 画面画得出来、鼠标却完全点不动（HANDOFF 4.84）。
	_sync_bounds()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)


func _sync_bounds() -> void:
	var rect := _visible_rect()
	position = rect.position
	size = rect.size


# ---------------------------------------------------------------------------
# 打开 / 关闭 / 重排
# ---------------------------------------------------------------------------

## 打开选关界面。`campaign` = `CampaignData`；`profile` = `PlayerProfile`（可空）。
func open(campaign, profile) -> void:
	_campaign = campaign
	_profile = profile
	if _campaign == null:
		return
	# 第 62 轮起：先看档案里记的"上次退出时所在的大场景"（业主要求记忆它），
	# 记的找不到 / 没记过才回落到"第一个还有未通关关卡的场景"
	_scene_index = _remembered_scene_index()
	_hover_id = ""
	_open = true
	visible = true
	grab_focus()
	_refresh()


func close_panel() -> void:
	if not _open:
		return
	# 第 62 轮：退出这一刻记下当时所在的大场景（业主要求"记忆玩家上一次退出
	# 该界面时的场景"）。放在闸门之后 —— 没开着的时候调 close_panel() 不算退出
	_remember_scene()
	_open = false
	visible = false
	_hover_id = ""
	_hotspots.clear()
	set_process(false)
	queue_redraw()
	closed.emit()


func is_open() -> bool:
	return _open


## 用户界面缩放 / 可见范围变化后重排（不重建任何数据，只是重算几何）
func rebuild_for_scale() -> void:
	if not _open:
		return
	_refresh()


func on_gui_scale_changed() -> void:
	rebuild_for_scale()


func _on_viewport_resized() -> void:
	rebuild_for_scale()


## 统一的重排入口：铺满可见矩形 + 重算热区
func _refresh() -> void:
	if not is_inside_tree():
		return
	_sync_bounds()
	_rebuild_hotspots()
	queue_redraw()


# ---------------------------------------------------------------------------
# 场景与关卡（数据 -> 这一页画什么）
# ---------------------------------------------------------------------------

## 本表出现过的所有场景 id（按第一次出现的顺序）
func scene_ids() -> Array:
	if _campaign == null:
		return []
	return _campaign.scene_ids_in_order()


func scene_count() -> int:
	return scene_ids().size()


func current_scene_index() -> int:
	return clampi(_scene_index, 0, maxi(0, scene_count() - 1))


## 当前场景包含哪些关（按表内顺序）
func current_levels() -> Array:
	var ids := scene_ids()
	if ids.is_empty():
		return []
	return _campaign.levels_of_scene(String(ids[current_scene_index()]))

## 打开时默认停在哪个场景：第一个"还有未通关关卡"的场景（全通关 -> 第一个）。
func _default_scene_index() -> int:
	var ids := scene_ids()
	for index in ids.size():
		var levels: Array = _campaign.levels_of_scene(String(ids[index]))
		for level in levels:
			if not _is_cleared(level):
				return index
	return 0


## **打开时停在哪里**（第 62 轮）：档案里记的"上次退出时所在的大场景"。
##
## 业主要求：*"选关界面应记忆玩家上一次退出该界面时的场景并回到该场景，
## 而非总是回到'教程'这个大场景。"*
##
## 判据：记的场景 id 在**当前这张表的 `scene_ids_in_order()` 里还找得到**就用它
## （下标 = 它排第几）；否则（没记过 / 场景被内容更新删了 / 档案为空）回落
## `_default_scene_index()`。为什么不校验"这个场景的关卡是否都通关了"：
## 业主说的是"回到**上次退出的场景**"，那就是字面意思 —— 玩家自己会看到
## 满屏已通关徽章，那是他的选择，不是本界面该替他改的。
func _remembered_scene_index() -> int:
	if _profile == null:
		return _default_scene_index()
	if not _profile.has_method("last_level_select_scene_id"):
		return _default_scene_index()
	var remembered := String(_profile.last_level_select_scene_id())
	if remembered == "":
		return _default_scene_index()
	var ids := scene_ids()
	for index in ids.size():
		if String(ids[index]) == remembered:
			return index
	return _default_scene_index()


## **退出时记下当前所在的大场景**（第 62 轮；`close_panel()` 调）。
##
## 写进档案（`PlayerProfile.last_level_select_scene`）并**立即落盘** ——
## 退出路径有两条，其中"回主菜单"那条（`scenes/main.gd` 的 `_return_to_menu()`）
## 自己不会再存档，因此这里不能只改内存。落盘用 `ProfileManager.save_active()`
## 而不是 `_profile.save()`：它走"当前活动档案"这条唯一通路，与主菜单别的
## 存档点（选卡确认 / 关卡结算等）同一套口径。
func _remember_scene() -> void:
	if _profile == null:
		return
	if not _profile.has_method("set_last_level_select_scene"):
		return
	_profile.set_last_level_select_scene(current_scene_id())
	ProfileManager.save_active()


## 切到第 `index` 个场景（夹取到合法范围）
func select_scene(index: int) -> void:
	var wanted := clampi(index, 0, maxi(0, scene_count() - 1))
	if wanted == _scene_index:
		return
	_scene_index = wanted
	_hover_id = ""
	_refresh()


## 切换场景（`delta` = ±1；到头夹取）
func change_scene(delta: int) -> void:
	select_scene(current_scene_index() + delta)


## 这一关通关过了吗（档案为空 = 都没通关）
func _is_cleared(level: Resource) -> bool:
	if _profile == null or level == null:
		return false
	if not _profile.has_method("is_cleared"):
		return false
	return bool(_profile.is_cleared(level.id))


## 这一关现在能玩吗（**唯一**判据在 `CampaignData.is_level_unlocked()`）。
## 没有档案信息时按"全部视为已解锁"算（与 `LevelData.available_plant_list()` 同口径）。
func _is_unlocked(level: Resource) -> bool:
	if _campaign == null or level == null:
		return false
	return _campaign.is_level_unlocked(level.id, _profile)


## **当前该玩的关**（第一个未通关的；全通关 -> 第一关）—— 节点上"当前"徽章用它
func _current_level_id() -> StringName:
	if _campaign == null or _profile == null:
		return &""
	var level: Resource = _campaign.first_uncleared_level(_profile)
	return level.id if level != null else &""


## 一个关卡节点的完整状态（绘制与提示共用）
func _level_state(level: Resource) -> Dictionary:
	var cleared := _is_cleared(level)
	var unlocked := _is_unlocked(level)
	return {
		"cleared": cleared,
		"unlocked": unlocked,
		"current": not cleared and unlocked and level != null \
			and level.id == _current_level_id(),
	}


# ---------------------------------------------------------------------------
# 状态查询（自测 / 调试读数用）
# ---------------------------------------------------------------------------

func current_scene_id() -> String:
	var ids := scene_ids()
	if ids.is_empty():
		return ""
	return String(ids[current_scene_index()])


func hotspot_ids() -> Array:
	var result: Array = []
	for item in _hotspots:
		result.append(item["id"])
	return result


func hotspot_rect(id_text: String) -> Rect2:
	for item in _hotspots:
		if item["id"] == id_text:
			return item["rect"]
	return Rect2()


func describe() -> String:
	return "level select open=%s scene=%d/%d levels=%d" % [
		str(_open), current_scene_index() + 1, scene_count(), current_levels().size()]


# ---------------------------------------------------------------------------
# 几何（全部是**唯一**的几何入口：绘制与命中判定都调它们，见工程约定 4.41）
# ---------------------------------------------------------------------------

func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


## 字号：设计字号 -> 画布字号（GUI 缩放由屏幕 UI 层统一负责）
func _fs(base_size: int) -> int:
	if _screen_ui == null:
		return base_size
	return _screen_ui.font_size(base_size)


func _visible_rect() -> Rect2:
	var viewport := get_viewport()
	if viewport == null:
		return Rect2(0.0, 0.0, 480.0, 270.0)
	return viewport.get_visible_rect()


func _board_rect() -> Rect2:
	var rect := _visible_rect()
	var margin := MARGIN * _k()
	return Rect2(rect.position + Vector2(margin, margin),
		rect.size - Vector2(margin * 2.0, margin * 2.0))


## 顶栏（一整行）
func _top_bar_rect() -> Rect2:
	var board := _board_rect()
	return Rect2(board.position, Vector2(board.size.x, TOP_HEIGHT * _k()))


func _back_rect() -> Rect2:
	var board := _board_rect()
	var size := BUTTON_SIZE * _k()
	return Rect2(board.position + Vector2(0.0, (TOP_HEIGHT * _k() - size.y) * 0.5), size)


## 顶栏右侧一排按钮：[设置] [商店] [图鉴]（从右往左）
func _right_button_rects() -> Array:
	var board := _board_rect()
	var k := _k()
	var size := BUTTON_SIZE * k
	var gap := BUTTON_GAP * k
	var y := board.position.y + (TOP_HEIGHT * k - size.y) * 0.5
	var result: Array = []
	# 顺序 = 从左到右：图鉴 / 商店 / 设置（设置贴最右，与主菜单一致）
	#
	# ⚠ **第 58 轮：图鉴按钮受功能解锁约束**（业主：*"图鉴功能不解锁"*，
	#   它要到通关教程-3 才解锁）。未解锁时这一格**不出现**，其余按钮左移
	#   —— 与主菜单左下角那格的处理**同一套口径**（见 `ui/main_menu.gd::_visible_squares()`）。
	var actions: Array = [ACTION_SETTINGS, ACTION_SHOP, ACTION_ALMANAC]
	if not _feature_unlocked(Unlocks.ALMANAC):
		actions.erase(ACTION_ALMANAC)
	var x := board.end.x - size.x
	for action in actions:
		result.append({"action": action, "rect": Rect2(Vector2(x, y), size)})
		x -= size.x + gap
	result.reverse()      # 现在是从左到右：图鉴 / 商店 / 设置
	return result


## **某个玩法功能解锁了吗**（当前档案；没有档案 / 旧档案对象时按"已解锁"处理）
func _feature_unlocked(feature_id) -> bool:
	if _profile == null:
		return true
	if not _profile.has_method("is_feature_unlocked"):
		return true
	return bool(_profile.is_feature_unlocked(feature_id))


## 货币小签（只有解锁了的才出现；排在右侧按钮的左边）
##
## ## ⚠ 第 58 轮：改读**功能解锁**，并且修掉一个一直存在的类型错误 ──────
##   业主要求：*"货币功能不解锁"*，而**解锁货币功能**发生在通关**教程-3**之后
##   （见 `data/levels/tutorial_3.tres` 的 `first_clear_reward_ids`）。
##
##   原来的写法有两处问题，第 58 轮一并修掉：
##     ① **类型错误**：`_profile` 是 `PlayerProfile` **对象**（不是字典），
##        而 `_profile.get("coins_unlocked")` 是**字典**方法 ——
##        在 GDScript 里对 Object 调 `.get()` 会**运行时错误**，
##        也就是说这一段代码以前根本走不到（`_profile == null` 之外的情形）。
##        正确的读法是**字段**：`_profile.coins_unlocked`。
##     ② **判据过时**：即便能跑，它读的是 F4 预留字段（第 54 轮），
##        而业主第 58 轮把"货币"归进了**玩法功能解锁**（`core/unlocks.gd::CURRENCY`），
##        那是唯一与关卡奖励接得上的开关。
##   于是现在**两个条件都要满足**：功能已解锁（业主第 58 轮）**且**
##   各自的预留开关为真（第 54 轮 F4 的接口，等 F4 做出来时直接生效）。
func _currency_rects() -> Array:
	var k := _k()
	var result: Array = []
	if _profile == null:
		return result
	# ⚠ 没有 `is_feature_unlocked` 方法时（无头自测的替身档案）按"已解锁"处理，
	#   与 `core/almanac.gd::entry_locked()` 同一口径。
	var feature_on := true
	if _profile.has_method("is_feature_unlocked"):
		feature_on = bool(_profile.is_feature_unlocked(Unlocks.CURRENCY))
	if not feature_on:
		return result
	var chips: Array = []
	if bool(_profile.coins_unlocked):
		chips.append({"key": "coins", "text": tr("ui.levelselect.coins") % int(_profile.coins)})
	if bool(_profile.gems_unlocked):
		chips.append({"key": "gems", "text": tr("ui.levelselect.gems") % int(_profile.gems)})
	if chips.is_empty():
		return result
	var board := _board_rect()
	var buttons := _right_button_rects()
	# ⚠ 显式标 float：三元的一支是 Variant（Dictionary 取值），`:=` 推断不出来
	var right_edge: float = buttons[0]["rect"].position.x - CHIP_GAP * k \
		if not buttons.is_empty() else board.end.x
	var font := Fonts.black()
	var y := board.position.y + (TOP_HEIGHT * k - CHIP_SIZE.y * k) * 0.5
	# 从右往左排，算出总宽后再整体右对齐到 right_edge
	var widths: Array = []
	var total := 0.0
	for chip in chips:
		var width: float = CHIP_SIZE.x * k
		if font != null:
			width = maxf(width, TextMetrics.advance_width(font, String(chip["text"]), _fs(6)) + 8.0 * k)
		widths.append(width)
		total += width + CHIP_GAP * k
	total -= CHIP_GAP * k
	var x := right_edge - total
	for index in chips.size():
		var width: float = widths[index]
		result.append({"key": String(chips[index]["key"]), "text": String(chips[index]["text"]),
			"rect": Rect2(Vector2(x, y), Vector2(width, CHIP_SIZE.y * k))})
		x += width + CHIP_GAP * k
	return result


## 标题（顶栏正中）：模式名 · 选关
func _title_rect() -> Rect2:
	var bar := _top_bar_rect()
	var back := _back_rect()
	var buttons := _right_button_rects()
	var left := back.end.x + 6.0 * _k()
	# ⚠ 显式标 float：三元的一支是 Variant（Dictionary 取值），`:=` 推断不出来
	var right: float = buttons[0]["rect"].position.x - 6.0 * _k() \
		if not buttons.is_empty() else bar.end.x
	return Rect2(Vector2(left, bar.position.y),
		Vector2(maxf(1.0, right - left), bar.size.y))


## 场景页签行（等宽弹性；只有 1 个场景时不画）
func _tab_rects() -> Array:
	var ids := scene_ids()
	if ids.size() <= 1:
		return []
	var board := _board_rect()
	var k := _k()
	var count := ids.size()
	var gap := TAB_GAP * k
	var left := board.position.x
	var width := (board.size.x - gap * float(count - 1)) / float(count)
	var y := board.position.y + TOP_HEIGHT * k + 3.0 * k
	var result: Array = []
	for index in count:
		result.append({"scene": String(ids[index]),
			"rect": Rect2(Vector2(left + float(index) * (width + gap), y),
				Vector2(width, TAB_HEIGHT * k))})
	return result


## 关卡节点区（页签行下方 -> 底部提示上方）
func _level_area_rect() -> Rect2:
	var board := _board_rect()
	var k := _k()
	var tabs := _tab_rects()
	var top: float = board.position.y + TOP_HEIGHT * k + 3.0 * k
	if not tabs.is_empty():
		top = board.position.y + (TOP_HEIGHT + 3.0 + TAB_HEIGHT) * k
	top += 6.0 * k
	var bottom := board.end.y - 12.0 * k
	return Rect2(Vector2(board.position.x, top),
		Vector2(board.size.x, maxf(1.0, bottom - top)))


## 第 `index_in_scene` 个关卡节点的矩形（一排最多 `NODE_COLS` 个，居中排布）
func _level_node_rect(index_in_scene: int) -> Rect2:
	var area := _level_area_rect()
	var k := _k()
	var levels := current_levels()
	var count := maxi(1, levels.size())
	var rows := int(ceil(float(count) / float(NODE_COLS)))
	var per_row := mini(NODE_COLS, count)
	var row := index_in_scene / NODE_COLS
	var column := index_in_scene % NODE_COLS
	var row_count := mini(per_row, count - row * NODE_COLS)
	var node := NODE_SIZE * k
	var gap := NODE_GAP * k
	var row_width := float(row_count) * node.x + float(maxi(0, row_count - 1)) * gap.x
	var left := area.position.x + (area.size.x - row_width) * 0.5
	var row_height := (area.size.y - gap.y * float(maxi(0, rows - 1))) / float(rows)
	var y := area.position.y + float(row) * (row_height + gap.y) \
		+ (row_height - node.y) * 0.5
	var x := left + float(column) * (node.x + gap.x)
	return Rect2(Vector2(x, y), node)


## 场景切换箭头（屏幕左右边缘；只有 1 个场景时不画）
func _arrow_rects() -> Dictionary:
	var ids := scene_ids()
	if ids.size() <= 1:
		return {"prev": Rect2(), "next": Rect2()}
	var area := _level_area_rect()
	var k := _k()
	var size := ARROW_SIZE * k
	var y := area.position.y + (area.size.y - size.y) * 0.5
	return {
		"prev": Rect2(Vector2(area.position.x, y), size),
		"next": Rect2(Vector2(area.end.x - size.x, y), size),
	}


## 底部提示行
func _hint_rect() -> Rect2:
	var board := _board_rect()
	var k := _k()
	return Rect2(Vector2(board.position.x, board.end.y - 12.0 * k),
		Vector2(board.size.x, 12.0 * k))


# ---------------------------------------------------------------------------
# 热区（绘制与命中共用同一批矩形）
# ---------------------------------------------------------------------------

## 热区 id 的前缀（写成常量：避免 `substr("level:".length())` 里恰好含 `tr(`
## 被 `--verify` 的翻译键扫描误判，见 `ui/almanac_panel.gd` 同一条注释）
const HID_TAB := "tab:"
const HID_LEVEL := "level:"
const HID_SCENE_PREV := "scene:prev"
const HID_SCENE_NEXT := "scene:next"
const HID_BACK := "back"
const HID_SETTINGS := "settings"
const HID_SHOP := "shop"
const HID_ALMANAC := "almanac"
const HID_COINS := "coins"
const HID_GEMS := "gems"


func _add_hotspot(id_text: String, rect: Rect2, enabled: bool = true) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	_hotspots.append({"id": id_text, "rect": rect, "enabled": enabled})


func _rebuild_hotspots() -> void:
	_hotspots.clear()
	if not _open:
		return
	# 关卡节点先加（层在最底）；箭头 / 页签 / 顶栏按钮后加（层在上）。
	# ⚠ 锁定的关卡**也占一个可点热区**：点它弹"先通过前面的关卡"提示 ——
	#   静默无效的按钮是最糟的交互（与主菜单未解锁模式按钮同一套做法）。
	var levels := current_levels()
	for index in levels.size():
		var level: Resource = levels[index]
		if level == null:
			continue
		_add_hotspot(HID_LEVEL + String(level.id), _level_node_rect(index))
	var arrows := _arrow_rects()
	if arrows["prev"].size.x > 0.0:
		_add_hotspot(HID_SCENE_PREV, arrows["prev"], current_scene_index() > 0)
		_add_hotspot(HID_SCENE_NEXT, arrows["next"], current_scene_index() < scene_count() - 1)
	for tab in _tab_rects():
		_add_hotspot(HID_TAB + String(tab["scene"]), tab["rect"])
	_add_hotspot(HID_BACK, _back_rect())
	for chip in _currency_rects():
		_add_hotspot(String(chip["key"]), chip["rect"], false)     # 货币只是读数，不可点
	for item in _right_button_rects():
		_add_hotspot(String(item["action"]), item["rect"])


## 命中哪个热区（`""` = 没命中）。后加的热区先判（"浮层在上"）。
func _hit_test(pos: Vector2) -> String:
	for index in range(_hotspots.size() - 1, -1, -1):
		var item: Dictionary = _hotspots[index]
		if (item["rect"] as Rect2).has_point(pos):
			return String(item["id"])
	return ""


## 某个热区现在可点吗（禁用的箭头点了没反应，但不弹提示）
func _hotspot_enabled(id_text: String) -> bool:
	for item in _hotspots:
		if item["id"] == id_text:
			return bool(item["enabled"])
	return false


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		var found := _hit_test((event as InputEventMouseMotion).position)
		if found != _hover_id:
			_hover_id = found
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	# ⚠ 只认左键（HANDOFF 4.19）：右键 / 中键不应误触按钮
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit := _hit_test(mouse.position)
	if hit == "":
		return
	accept_event()
	if not _hotspot_enabled(hit):
		return
	_activate(hit)


## 键盘：Esc = 返回主菜单；左右方向键 = 切换场景
##
## ⚠ 第 69 轮修：**必须判 `visible`**。
##   业主需求 4 要在图鉴详情页用方向键翻条目，而从**选关界面**打开图鉴时，
##   `scenes/main.gd::_open_almanac()` 只是把本面板 `visible = false`
##   （`_open` 仍是 true，因为图鉴关掉后还要把它放回来）。
##
##   ⚠ Godot 的 `_unhandled_key_input` 是**逆树序分发**（后加的兄弟先收到），
##     **隐藏的节点照样收得到键**；而本函数对 LEFT/RIGHT 调了 `accept_event()`，
##     一旦先收到就把事件吃掉 —— 图鉴再也收不到方向键。
##   （`scenes/main.gd` 里 almanac_panel 先加、level_select 后加 ⇒ 选关先收。）
##   ⇒ 隐藏时直接不处理。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			accept_event()
			action_requested.emit(ACTION_BACK)
		KEY_LEFT:
			accept_event()
			change_scene(-1)
		KEY_RIGHT:
			accept_event()
			change_scene(1)


## 执行一个热区动作
func _activate(id_text: String) -> void:
	if id_text == HID_BACK:
		action_requested.emit(ACTION_BACK)
		return
	if id_text == HID_SETTINGS or id_text == HID_SHOP or id_text == HID_ALMANAC:
		action_requested.emit(StringName(id_text))
		return
	if id_text == HID_SCENE_PREV:
		change_scene(-1)
		return
	if id_text == HID_SCENE_NEXT:
		change_scene(1)
		return
	if id_text.begins_with(HID_TAB):
		var wanted := StringName(id_text.substr(HID_TAB.length()))
		var ids := scene_ids()
		for index in ids.size():
			if StringName(String(ids[index])) == wanted:
				select_scene(index)
				return
		return
	if id_text.begins_with(HID_LEVEL):
		_play_level(id_text.substr(HID_LEVEL.length()))
		return


## 点一个关卡节点：已解锁 -> 请求开打；未解锁 -> 提示
func _play_level(level_id: String) -> void:
	if _campaign == null:
		return
	var level: Resource = _campaign.level_by_id(StringName(level_id))
	if level == null:
		return
	if not _is_unlocked(level):
		show_message(tr("ui.levelselect.locked_hint"))
		return
	level_play_requested.emit(level)


# ---------------------------------------------------------------------------
# 底部提示（与主菜单同一套规则）
# ---------------------------------------------------------------------------

func show_message(text: String) -> void:
	if text == "":
		return
	_message.show(text)
	var font := Fonts.black()
	var size := _fs(8)
	_message_lines.clear()
	if font != null:
		# ⚠ 动态键与"前缀 + 变量"的键都走 `TranslationServer.translate()`，
		#   不要写 `tr("前缀" + 变量)` —— `--verify` 的翻译键扫描会把
		#   `tr("前缀"` 当成一条不存在的键误报（见 ui/almanac_panel.gd 同一条约定）。
		for line in TextDraw.wrap_lines(font, text, size, _message_max_width()):
			_message_lines.append(line)
	else:
		_message_lines.append(text)
	set_process(true)
	queue_redraw()


func _message_max_width() -> float:
	return get_viewport().get_visible_rect().size.x * 0.8


func message() -> String:
	return _message.text


func _process(_delta: float) -> void:
	# 提示的寿命走真实时间（厘秒）：见 `core/fading_message.gd`
	if not _message.is_visible():
		set_process(false)
		return
	_message.age(_delta * 100.0)
	queue_redraw()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not _open:
		return
	var k := _k()
	# 底板
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BOARD, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BOARD_EDGE, false, maxf(1.0, 2.0 * k))
	_draw_top_bar()
	_draw_tabs()
	_draw_level_nodes()
	_draw_arrows()
	_draw_hint()
	_draw_message()


## 顶栏：返回 / 标题 / 货币 / 按钮
func _draw_top_bar() -> void:
	var k := _k()
	var bar := _top_bar_rect()
	draw_rect(bar, Color(0.07, 0.19, 0.09, 0.9), true)
	draw_rect(Rect2(Vector2(bar.position.x, bar.end.y - 1.0 * k),
		Vector2(bar.size.x, 1.0 * k)), COLOR_BOARD_EDGE, true)
	var font := Fonts.black()
	if font == null:
		return
	# 返回
	_draw_simple_button(_back_rect(), tr("ui.levelselect.back"), HID_BACK)
	# 标题：模式名 · 选关
	var title := tr("ui.levelselect.title")
	if _campaign != null and _campaign.name_key != "":
		title = "%s · %s" % [tr(_campaign.name_key), title]
	var title_rect := _title_rect()
	var title_font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	TextDraw.draw_centered_on(self, title_font, title,
		title_rect.position.x + title_rect.size.x * 0.5,
		title_rect.position.y + title_rect.size.y * 0.5 + float(_fs(10)) * 0.35,
		_fs(10), COLOR_TEXT_LIGHT, maxi(1, int(round(2.0 * k))), COLOR_BORDER)
	# 货币小签（只有解锁了的才画）
	for chip in _currency_rects():
		var rect: Rect2 = chip["rect"]
		var fill := COLOR_COIN if String(chip["key"]) == HID_COINS else COLOR_GEM
		draw_rect(rect, COLOR_BORDER, true)
		draw_rect(rect.grow(-1.0 * k), fill, true)
		TextDraw.draw_centered_on(self, font, String(chip["text"]),
			rect.position.x + rect.size.x * 0.5,
			rect.position.y + rect.size.y * 0.5 + float(_fs(6)) * 0.35,
			_fs(6), COLOR_TEXT_DARK, maxi(1, int(round(k))), COLOR_BORDER)
	# 右侧按钮
	for item in _right_button_rects():
		var action := String(item["action"])
		var label := tr("ui.levelselect.almanac")
		match action:
			HID_SETTINGS:
				label = tr("ui.levelselect.settings")
			HID_SHOP:
				label = tr("ui.levelselect.shop")
		_draw_simple_button(item["rect"], label, action)


## 一个顶栏小按钮（悬停提亮；文字居中）
func _draw_simple_button(rect: Rect2, label: String, hotspot_id: String) -> void:
	var k := _k()
	var hovered := _hover_id == hotspot_id
	draw_rect(rect, COLOR_BORDER, true)
	draw_rect(rect.grow(-1.0 * k), COLOR_BUTTON_HOVER if hovered else COLOR_BUTTON, true)
	var font := Fonts.black()
	if font == null or label == "":
		return
	TextDraw.draw_centered_on(self, font, label,
		rect.position.x + rect.size.x * 0.5,
		rect.position.y + rect.size.y * 0.5 + float(_fs(6)) * 0.35,
		_fs(6), COLOR_TEXT_LIGHT, maxi(1, int(round(k))), COLOR_BORDER)


## 场景页签行
func _draw_tabs() -> void:
	var k := _k()
	var tabs := _tab_rects()
	if tabs.is_empty():
		return
	var font := Fonts.black()
	if font == null:
		return
	var active := current_scene_index()
	for index in tabs.size():
		var tab: Dictionary = tabs[index]
		var rect: Rect2 = tab["rect"]
		var scene_id := String(tab["scene"])
		var hovered := _hover_id == HID_TAB + scene_id
		var fill := COLOR_TAB_ACTIVE if index == active else COLOR_TAB
		if hovered and index != active:
			fill = fill.lightened(0.12)
		draw_rect(rect, COLOR_BORDER, true)
		draw_rect(rect.grow(-1.0 * k), fill, true)
		# 页签名走 name.scene.<场景 id>（命名规范见设计文档 2.17 / 11.14）。
		# ⚠ 键是"前缀 + 变量"拼出来的，必须走 `TranslationServer.translate()`
		#   （`tr("前缀" + 变量)` 会被 `--verify` 的键扫描误报，见 almanac_panel 的约定）。
		var scene_name := TranslationServer.translate("name.scene." + scene_id)
		TextDraw.draw_centered_on(self, font, scene_name,
			rect.position.x + rect.size.x * 0.5,
			rect.position.y + rect.size.y * 0.5 + float(_fs(6)) * 0.35,
			_fs(6), COLOR_TEXT_LIGHT, maxi(1, int(round(k))), COLOR_BORDER)


## 关卡节点 + 路径线
func _draw_level_nodes() -> void:
	var k := _k()
	var levels := current_levels()
	if levels.is_empty():
		return
	var font := Fonts.black()
	if font == null:
		return
	# 路径线先画（在节点下面）：同一行相邻节点的中心连一条横线
	var rows: Dictionary = {}
	for index in levels.size():
		var rect := _level_node_rect(index)
		var row := index / NODE_COLS
		if not rows.has(row):
			rows[row] = []
		rows[row].append({"rect": rect, "index": index})
	for row in rows.keys():
		var items: Array = rows[row]
		if items.size() < 2:
			continue
		var first: Rect2 = items[0]["rect"]
		var last: Rect2 = items[items.size() - 1]["rect"]
		var y := first.position.y + first.size.y * 0.5
		draw_line(Vector2(first.position.x + first.size.x * 0.5, y),
			Vector2(last.position.x + last.size.x * 0.5, y), COLOR_PATH, maxf(1.0, 2.0 * k))
	# 节点
	for index in levels.size():
		var level: Resource = levels[index]
		if level == null:
			continue
		_draw_level_node(level, _level_node_rect(index), _level_state(level))


## 一个关卡节点：序号（大）+ 关卡名（小）+ 状态徽章
func _draw_level_node(level: Resource, rect: Rect2, state: Dictionary) -> void:
	var k := _k()
	var cleared: bool = state["cleared"]
	var unlocked: bool = state["unlocked"]
	var is_current: bool = state["current"]
	var hovered := _hover_id == HID_LEVEL + String(level.id)
	var fill := COLOR_NODE
	if cleared:
		fill = COLOR_NODE_CLEARED
	if not unlocked:
		fill = COLOR_NODE_LOCKED
	if hovered and unlocked:
		fill = COLOR_NODE_HOVER
	# "当前"关卡的亮黄描边环（比普通描边粗一圈）
	if is_current:
		draw_rect(rect.grow(2.0 * k), COLOR_ACCENT, false, maxf(1.0, 2.0 * k))
	draw_rect(rect, COLOR_BORDER, true)
	draw_rect(rect.grow(-1.5 * k), fill, true)
	var font := Fonts.black()
	if font == null:
		return
	var text_color := COLOR_TEXT_DARK if unlocked else COLOR_TEXT_DIM
	var center_x := rect.position.x + rect.size.x * 0.5
	# 序号（场景里的第几关，大字号，靠上）
	var number := CampaignData.level_number_of(level)
	if number != "":
		TextDraw.draw_centered_on(self, font, number,
			center_x, rect.position.y + 14.0 * k, _fs(11), text_color,
			maxi(1, int(round(k))), COLOR_BORDER)
	# 关卡名（小字号，放不下就按字折行 —— 名字都在 name.level.* 里）
	var name := tr(level.name_key) if level.name_key != "" else String(level.id)
	var name_lines := TextDraw.wrap_lines(font, name, _fs(6), rect.size.x - 6.0 * k)
	var line_height := TextDraw.line_advance(_fs(6))
	var shown := mini(name_lines.size(), 2)
	var name_top := rect.position.y + 20.0 * k
	for index in shown:
		TextDraw.draw_centered_on(self, font, String(name_lines[index]),
			center_x, name_top + line_height * float(index) + float(_fs(6)) * 0.8,
			_fs(6), text_color, maxi(1, int(round(k))), COLOR_BORDER)
	# 状态徽章（节点底部一条）
	var badge := ""
	var badge_color := COLOR_TEXT_DIM
	if cleared:
		badge = tr("ui.levelselect.cleared")
		badge_color = COLOR_OK
	elif is_current:
		badge = tr("ui.levelselect.current")
		badge_color = COLOR_ACCENT
	elif not unlocked:
		badge = tr("ui.levelselect.locked")
		badge_color = COLOR_LOCKED
	if badge != "":
		TextDraw.draw_centered_on(self, font, badge,
			center_x, rect.end.y - 3.0 * k, _fs(6), badge_color,
			maxi(1, int(round(k))), COLOR_BORDER)


## 场景切换箭头（禁用态画灰）
func _draw_arrows() -> void:
	var k := _k()
	var arrows := _arrow_rects()
	if arrows["prev"].size.x <= 0.0:
		return
	var font := Fonts.black()
	if font == null:
		return
	var enabled_prev := current_scene_index() > 0
	var enabled_next := current_scene_index() < scene_count() - 1
	_draw_arrow(arrows["prev"], true, enabled_prev, _hover_id == HID_SCENE_PREV)
	_draw_arrow(arrows["next"], false, enabled_next, _hover_id == HID_SCENE_NEXT)


func _draw_arrow(rect: Rect2, points_left: bool, enabled: bool, hovered: bool) -> void:
	var k := _k()
	var fill := Color(0.24, 0.36, 0.26, 0.95)
	if not enabled:
		fill = Color(0.30, 0.32, 0.30, 0.6)
	elif hovered:
		fill = fill.lightened(0.18)
	draw_rect(rect, COLOR_BORDER, true)
	draw_rect(rect.grow(-1.0 * k), fill, true)
	# 三角形箭头
	var mid_y := rect.position.y + rect.size.y * 0.5
	var tip := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5)
	var half := rect.size.y * 0.28
	if points_left:
		tip.x = rect.position.x + rect.size.x * 0.34
	else:
		tip.x = rect.end.x - rect.size.x * 0.34
	var base := tip.x + (rect.size.x * 0.30 if points_left else -rect.size.x * 0.30)
	draw_colored_polygon(PackedVector2Array([
		Vector2(tip.x, mid_y),
		Vector2(base, mid_y - half),
		Vector2(base, mid_y + half),
	]), COLOR_TEXT_LIGHT if enabled else COLOR_TEXT_DIM)


## 底部一行操作提示
func _draw_hint() -> void:
	var font := Fonts.black()
	if font == null:
		return
	var rect := _hint_rect()
	TextDraw.draw_centered_on(self, font, tr("ui.levelselect.hint"),
		rect.position.x + rect.size.x * 0.5,
		rect.position.y + rect.size.y * 0.5 + float(_fs(6)) * 0.35,
		_fs(6), COLOR_TEXT_DIM)


## 会自己淡出的提示（"先通过前面的关卡才能玩这一关"）
func _draw_message() -> void:
	if not _message.is_visible() or _message_lines.is_empty():
		return
	var k := _k()
	var font := Fonts.black()
	if font == null:
		return
	var size := _fs(8)
	var line_height := TextDraw.line_advance(size)
	var visible_rect := get_viewport().get_visible_rect()
	var center_x := visible_rect.position.x + visible_rect.size.x * 0.5
	var y := roundf(visible_rect.position.y + visible_rect.size.y * 0.62 \
		- line_height * float(_message_lines.size() - 1) * 0.5)
	var alpha := _message.alpha()
	var fill := COLOR_ACCENT
	fill.a *= alpha
	var outline := COLOR_BORDER
	outline.a *= alpha
	for line in _message_lines:
		TextDraw.draw_centered_on(self, font, String(line), center_x, y, size,
			fill, maxi(1, int(round(2.0 * k))), outline)
		y += line_height
