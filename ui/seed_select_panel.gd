extends Control

## **选卡界面（choose your seeds）**（第 42 轮新增，路线图 B2 / 未定事项 14.4 第 29 项）。
##
## ── 业主第 42 轮的规格（原文要点）────────────────────────────
##   *"然后展示卡片选择界面（布局可以参考官方的植物大战僵尸2的布局……；
##   需要支持切换常规/奇兵植物的选择、一键重选上次的选择[这个可以存储在玩家进度里]、
##   一键清空当前的选择、查看图鉴、查看草坪、暂停游戏）。"*
##
##   *"如果玩家已解锁的常规/奇兵植物数量小于等于玩家初始拥有的常规/奇兵植物卡卡槽数量，
##   那玩家就不用选择常规/奇兵植物卡，而是默认自动全都带上。"*
##   *"如果玩家需要选择，那么系统自动重复玩家上一次的选卡（玩家应当可以在设置里用开关
##   启用或者禁用这个功能，此功能默认开启，如果关闭，那么系统每次都留空……）。"*
##   *"如果两者都小于等于，那就不需要玩家来选择，跳过选择植物卡的阶段，直接继续。"*
##   *"当玩家选择好植物后（点击右下角的开始游戏按钮来确认）（至少选择一种常规植物，
##   不用选满；奇兵植物则可以一个都不选）。"*
##   *"在选择植物界面，已经选中的植物会展示植物名、展示植物范例图形（暂时还没有美术资源，
##   所以空出一块地方就好）、展示植物简介、跳转到图鉴界面查看植物详述。"*
##
## ── 它长什么样（照 PvZ2 的三段式）────────────────────────────
##   ```
##   ┌──────────────────── 面板（472×262，几乎占满 480×270）──────────────────┐
##   │ [常规植物][奇兵植物]    3 / 5                        [图鉴][草坪][暂停] │  <- 标题栏
##   ├────────────────────────────────────────────────────────────────────────┤
##   │ ┌── 预览（104×100）──┐ ┌──────────── 已选中的卡（4 列 × 4 行）───────┐ │
##   │ │ 植物名（粗体）     │ │ [卡][卡][卡][卡]                              │ │
##   │ │ ┌──────────────┐   │ │ [卡][卡][卡][卡]                              │ │
##   │ │ │ （空出来留给  │   │ │ [卡][卡][卡][卡]                              │ │
##   │ │ │   真实美术）  │   │ │ [卡][卡][卡][卡]                              │ │
##   │ │ └──────────────┘   │ └───────────────────────────────────────────────┘ │
##   │ │ 简介（常规字重）   │                                                  │
##   │ └────────────────────┘                                                  │
##   ├────────────────────────────────────────────────────────────────────────┤
##   │ [重选上次][清空]                                        [ 开始游戏 ]     │  <- 动作栏
##   └────────────────────────────────────────────────────────────────────────┘
##   ```
##   左侧那块**空白框**就是业主说的"暂时还没有美术资源，所以空出一块地方就好"。
##
## ── 它不做什么 ──────────────────────────────────────────────
##   不认识存档、不认识关卡表：它只跟**注入进来的数据**打交道
##   （这一关可用的植物、玩家已选的名单、卡槽数），
##   并把结果通过 `lineup_confirmed(plants, specials)` 交给调用方去落盘与进关。
##
## 实现约定：不使用 class_name，一律通过
##   const SeedSelectPanel = preload("res://ui/seed_select_panel.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）：本界面每一行字都走它
const TextDraw = preload("res://core/text_draw.gd")
const TextEscapes = preload("res://core/text_escapes.gd")
## GUI 缩放的唯一入口（第 39/42 轮：几何量写设计像素，绘制时乘倍率）
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## **会自己消失的提示**（第 41 轮）：本界面的"图鉴还没做"等原因共用它
const FadingMessage = preload("res://core/fading_message.gd")
## 植物类型的唯一清单：卡牌底色与"进哪一组"都在它里面
const PlantTypes = preload("res://core/plant_types.gd")
const PlantFoodBank = preload("res://core/plant_food_bank.gd")

# ---------------------------------------------------------------------------
# 信号与动作
# ---------------------------------------------------------------------------

## 玩家点了"开始游戏"（参数是两组植物数据，顺序 = 玩家看到的顺序）。
## 调用方负责把名单写进玩家档案、按它建两列卡槽、然后开始这一局。
signal lineup_confirmed(plants: Array, special_plants: Array)
## 玩家点了某个"外围动作"（暂停 / 查看草坪 / 查看图鉴）——本界面管不了它们，
## 由 `gameplay/battle/level_intro.gd` 接手。
signal action_requested(action: StringName)

const ACTION_PAUSE := &"pause"
const ACTION_VIEW_LAWN := &"view_lawn"
const ACTION_CODEX := &"codex"

## 两个页签（= 两列卡槽的分组，值就是 `PlantTypes.slot_group()` 的返回值）
const TAB_PLANTS := &"ordinary"
const TAB_SPECIAL := &"special"

# ---------------------------------------------------------------------------
# 布局（**设计像素**，第 39 轮口径：绘制/命中时统一乘 GUI 缩放）
# ---------------------------------------------------------------------------

const PANEL_SIZE := Vector2(472.0, 262.0)
const PADDING := 6.0
## 标题栏（页签 + 容量 + 三个外围按钮）的高度
const HEADER_HEIGHT := 20.0
## 标题栏与内容之间的空隙
const HEADER_GAP := 3.0
## 左侧预览块（植物名 + 范例图形 + 简介）
const PREVIEW_SIZE := Vector2(104.0, 118.0)
const PREVIEW_GAP := 5.0
## 卡牌网格：5 列 × 3 行（= 15 张，第 1 关有 10 株普通植物，装得下）
const GRID_COLS := 5
const GRID_ROWS := 3
const CARD_SIZE := Vector2(66.0, 30.0)
const CARD_GAP := 4.0
## 动作栏（底部那两个按钮 + 右下角的"开始游戏"）的高度
const ACTION_HEIGHT := 22.0
const BUTTON_HEIGHT := 18.0
## 悬停某张卡时弹出的"这一株是什么"小框的宽高
const INFO_SIZE := Vector2(122.0, 78.0)
const INFO_GAP := 4.0
const INFO_PADDING := 5.0
const INFO_BUTTON_HEIGHT := 13.0

const TITLE_FONT_SIZE := 8
const TAB_FONT_SIZE := 8
const LABEL_FONT_SIZE := 7
const NAME_FONT_SIZE := 8
const DESC_FONT_SIZE := 6
const COST_FONT_SIZE := 7

# ---------------------------------------------------------------------------
# 配色
# ---------------------------------------------------------------------------

const COLOR_SCRIM := Color(0, 0, 0, 0.55)
const COLOR_PANEL := Color(0.13, 0.16, 0.20, 0.98)
const COLOR_PANEL_BORDER := Color(0.04, 0.05, 0.04, 1.0)
## 标题栏底色（PvZ2 那种"深绿木板"）
const COLOR_HEADER := Color(0.20, 0.42, 0.20, 1.0)
const COLOR_TAB_ACTIVE := Color(0.36, 0.66, 0.30, 1.0)
const COLOR_TAB_IDLE := Color(0.18, 0.26, 0.20, 1.0)
const COLOR_TEXT := Color(1, 1, 1, 1)
const COLOR_TEXT_DIM := Color(0.72, 0.76, 0.74, 1.0)
const COLOR_TEXT_DARK := Color(0.06, 0.08, 0.06, 1.0)
const COLOR_OUTLINE := Color(0.03, 0.05, 0.03, 1.0)
## "选中的卡"的外框（与卡槽的选中态同色系）
const COLOR_SELECTED := Color(1.0, 0.97, 0.55, 1.0)
## "已经选满了"时，没被选中的卡压暗多少
const COLOR_DIMMED := Color(0, 0, 0, 0.45)
## 预览里那块"留给真实美术"的空框
const COLOR_ART_FRAME := Color(0.30, 0.36, 0.34, 1.0)
const COLOR_ART_FILL := Color(0.20, 0.24, 0.23, 1.0)
## "开始游戏"按钮
const COLOR_START := Color(0.24, 0.62, 0.26, 1.0)
const COLOR_START_HOVER := Color(0.32, 0.76, 0.34, 1.0)
const COLOR_START_DISABLED := Color(0.26, 0.28, 0.26, 1.0)
## 普通按钮
const COLOR_BUTTON := Color(0.24, 0.27, 0.31, 1.0)
const COLOR_BUTTON_HOVER := Color(0.34, 0.38, 0.43, 1.0)
const COLOR_BUTTON_DISABLED := Color(0.18, 0.19, 0.21, 1.0)
## 阳光 / 叶绿素消耗圆的颜色（与 `ui/seed_pack.gd` 同一套）
const SUN_COLOR := Color("#f5d21a")
## 叶绿素圆的颜色（紫色）—— 奇兵植物用。
## ⚠ 与 `ui/seed_pack.gd` 的 `PLANT_FOOD_COST_COLOR` **必须是同一个值**：
##   两处画的是"同一种植物卡上的同一种消耗"，颜色不一致会显得像两个游戏。
##   （两处都不引用 `PlantFoodBank.COLOR`：那个黄绿色是**卡牌底色**，
##     拿它当消耗圆的底色会让白字看不清 —— 业主第 34 轮正是为此单独指定了紫色。）
const PLANT_FOOD_COST_COLOR := Color("#8b2fd6")
const COST_COLOR_OK := Color(0, 0, 0)
const COST_COLOR_POOR := Color("#c62828")
const COST_COLOR_PLANT_FOOD := Color(1, 1, 1)
const SUN_RADIUS := 5.0
const SUN_MARGIN := 3.0

## 一次最多显示几张卡（4×4；再多就只能靠"上一页/下一页"了，本期不做）
const GRID_CAPACITY := GRID_COLS * GRID_ROWS


var _screen_ui = null
## 本关**可用**的植物（顺序 = 关卡里 `available_plants` 的顺序）
var _available: Array = []
## 玩家**已经选中的**两组（元素是植物数据，顺序 = 加进来的顺序）
var _chosen_plants: Array = []
var _chosen_specials: Array = []
## 两组的卡槽数（普通 5 / 奇兵 3，由调用方注入）
var _slots_plants: int = 1
var _slots_specials: int = 1
## 玩家这一局**需不需要自己选**（两组都不需要时调用方根本不建本面板，见 `needs_selection()`）
var _needs_plants: bool = true
var _needs_specials: bool = true
## 当前页签
var _tab: StringName = TAB_PLANTS
## 鼠标悬停的卡（`_hover_group` + `_hover_id`；没有则 id 为空串）
var _hover_group: StringName = &""
var _hover_id: String = ""
## 鼠标悬停的那张卡在**当前页**里的下标（-1 = 没悬停；简介小框跟着它走）
var _hover_index: int = -1
## 预览里显示哪一株（悬停优先，否则是最近一次改动的那一株）
var _preview: Resource = null
var _preview_group: StringName = TAB_PLANTS
## 左上角那个"这一页还能选几张"的读数由 `_label_at()` 现算，不缓存
var _toast := FadingMessage.new()
## 整体不透明度（进场面板淡入 / "查看草坪"时淡出用）
var _alpha: float = 1.0
## 面板当前"收起来了"（查看草坪）：不画、不吃鼠标
var _collapsed: bool = false


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

## 由 `gameplay/battle/level_intro.gd` 在 `add_child()` **之前**调用。
##
## `available` 是本关可用的植物（关卡数据里的那一份，**不要**在这里过滤，
## 本类会按类型自己分组）；`slots` 是字典 `{TAB_PLANTS: 5, TAB_SPECIAL: 3}`。
func setup(screen_ui_layer, available: Array, slots: Dictionary) -> void:
	_screen_ui = screen_ui_layer
	_available = available
	_slots_plants = maxi(1, int(slots.get(TAB_PLANTS, 1)))
	_slots_specials = maxi(0, int(slots.get(TAB_SPECIAL, 0)))
	_needs_plants = group_size(TAB_PLANTS) > _slots_plants
	_needs_specials = group_size(TAB_SPECIAL) > _slots_specials


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tab = TAB_PLANTS if _needs_plants else TAB_SPECIAL
	_layout()
	# ⚠ 第 40 轮的教训（HANDOFF 4.28）：可见虚拟范围一变就要重排，而且
	#   屏幕 UI 层已经会广播 `on_gui_scale_changed()` —— 组件不必自己接信号，
	#   但"单独实例化本控件"（无头自测）时也需要正确，因此这里接一道兜底。
	if get_viewport() != null:
		get_viewport().size_changed.connect(_layout)


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# 玩家需要自己选吗（**唯一**判据，调用方与自测都问它）
# ---------------------------------------------------------------------------

## 这一关有几种植物属于 `group` 那一组
func group_size(group: StringName) -> int:
	var count := 0
	for plant in _available:
		if plant != null and PlantTypes.slot_group(plant.plant_type) == group:
			count += 1
	return count


## **这一关需要玩家自己挑卡吗**（两组都不需要 -> 调用方直接跳过选卡阶段）。
##
## 业主的规则：*"如果玩家已解锁的常规/奇兵植物数量小于等于玩家初始拥有的
## 常规/奇兵植物卡卡槽数量，那玩家就不用选择……如果两者都小于等于，
## 那就不需要玩家来选择，跳过选择植物卡的阶段，直接继续。"*
static func needs_selection(available: Array, slots: Dictionary) -> bool:
	var plants := 0
	var specials := 0
	for plant in available:
		if plant == null:
			continue
		var group: StringName = PlantTypes.slot_group(plant.plant_type)
		if group == &"ordinary":
			plants += 1
		elif group == &"special":
			specials += 1
	return plants > int(slots.get(&"ordinary", 0)) or specials > int(slots.get(&"special", 0))


## **不需要玩家挑时，系统自动全带**（业主："而是默认自动全都带上"）。
##
## 返回两组植物数据（顺序 = 关卡里的顺序），交给调用方直接当成本局的携带名单。
static func auto_lineup(available: Array) -> Dictionary:
	var plants: Array = []
	var specials: Array = []
	for plant in available:
		if plant == null:
			continue
		var group: StringName = PlantTypes.slot_group(plant.plant_type)
		if group == &"ordinary":
			plants.append(plant)
		elif group == &"special":
			specials.append(plant)
	return {TAB_PLANTS: plants, TAB_SPECIAL: specials}


# ---------------------------------------------------------------------------
# 选卡（全部改动都经过这几个入口，因此"选满 / 去重"只有一份实现）
# ---------------------------------------------------------------------------

## 这一组现在选了几张
func chosen_of(group: StringName) -> Array:
	return _chosen_specials if group == TAB_SPECIAL else _chosen_plants


## 这一组的卡槽数（上限）
func slots_of(group: StringName) -> int:
	return _slots_specials if group == TAB_SPECIAL else _slots_plants


## 这一组还需要玩家挑吗
func needs_of(group: StringName) -> bool:
	return _needs_specials if group == TAB_SPECIAL else _needs_plants


## 这一组里所有可选的植物（顺序 = 关卡顺序）
func group_plants(group: StringName) -> Array:
	var result: Array = []
	for plant in _available:
		if plant != null and PlantTypes.slot_group(plant.plant_type) == group:
			result.append(plant)
	return result


func contains(group: StringName, plant: Resource) -> bool:
	return chosen_of(group).has(plant)


## 把一株加进这一组。返回是否真的加进去了（选满 / 重复 / 数据为空都返回 false）。
##
## ⚠ 选满时给一句提示（`ui.seedselect.full`）—— 静默无效是最糟的交互
##   （`PROJECT_RULES`：不要让玩家猜"是没点到还是不让选"）。
func add_plant(group: StringName, plant: Resource, silent := false) -> bool:
	if plant == null or contains(group, plant):
		return false
	if chosen_of(group).size() >= slots_of(group):
		if not silent:
			_show_toast(tr("ui.seedselect.full") % tr(plant.name_key))
		return false
	chosen_of(group).append(plant)
	_preview = plant
	_preview_group = group
	if not silent:
		_toast.clear()
	queue_redraw()
	return true


## 把一株从这一组拿掉（不在里面时什么都不做）
func remove_plant(group: StringName, plant: Resource) -> bool:
	if plant == null:
		return false
	var list := chosen_of(group)
	var index := list.find(plant)
	if index < 0:
		return false
	list.remove_at(index)
	if _preview == plant:
		_preview = list[0] if not list.is_empty() else null
	queue_redraw()
	return true


## 点一张卡：已经选中的拿掉，没选中的加进来
func toggle_plant(group: StringName, plant: Resource) -> void:
	if contains(group, plant):
		remove_plant(group, plant)
	else:
		add_plant(group, plant)


## **一键清空当前的选择**（业主的规格：清空的是**两组**还是**当前这一页**？
## 业主原话是"一键清空当前的选择"，因此是**两组一起清** —— 界面上那个按钮的
## 提示文案 `ui.seedselect.clear` 也没有分组含义）。
func clear_all() -> void:
	_chosen_plants.clear()
	_chosen_specials.clear()
	_preview = null
	_toast.clear()
	queue_redraw()


## **一键重选上次的选择**（`ids` = 玩家档案里存的两组植物 id）。
##
## 返回是否真的恢复了任何东西（`false` = 上一次的选卡在这一关一株都用不上，
## 那时界面会给一句如实的提示，而不是静默什么都不做）。
##
## ⚠ **`ids` 全空 = "没有历史"**（新玩家 / 设置里关掉了自动重复上一次的选卡）：
##   那时只是**留空**，**不报错** —— 业主的规格是"关闭这个功能就每次都留空"，
##   而"留空"不是失败。只有"有历史、但这一关一株都用不上"才提示
##   （`ui.seedselect.empty`）。
##
## ⚠ 顺序**按关卡顺序**（不是按存档顺序）：卡槽里的排列顺序由关卡决定，
##   这样同一个玩家每次看到的顺序都一致。
func apply_last_choice(ids: Dictionary) -> bool:
	clear_all()
	var wanted: Dictionary = {}
	for group in [TAB_PLANTS, TAB_SPECIAL]:
		var list: Array = ids.get(group, [])
		for id_text in list:
			wanted[String(id_text)] = true
	if wanted.is_empty():
		return false
	var restored := false
	for group in [TAB_PLANTS, TAB_SPECIAL]:
		for plant in group_plants(group):
			if not wanted.has(String(plant.id)):
				continue
			if add_plant(group, plant, true):
				restored = true
	if not restored:
		_show_toast(tr("ui.seedselect.empty"))
	queue_redraw()
	return restored


## 玩家确认的名单（`{普通: [植物], 奇兵: [植物]}`）
func chosen_lineup() -> Dictionary:
	return {TAB_PLANTS: _chosen_plants.duplicate(), TAB_SPECIAL: _chosen_specials.duplicate()}


## 现在能不能开始（业主："至少选择一种常规植物，不用选满；奇兵植物则可以一个都不选"）
##
## ⚠ 如果这一关**本来就不需要**玩家挑常规植物（自动全带），那这一条自动成立。
func can_start() -> bool:
	if not _needs_plants:
		return true
	return not _chosen_plants.is_empty()


# ---------------------------------------------------------------------------
# 布局
# ---------------------------------------------------------------------------

func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _fs(base: int) -> int:
	return base if _screen_ui == null else _screen_ui.font_size(base)


## 面板矩形（居中；随可见范围重算，因此换窗口比例 / 换基准分辨率都不会跑偏）
func panel_rect() -> Rect2:
	var visible_rect := get_viewport().get_visible_rect()
	var size := PANEL_SIZE * _k()
	# ⚠ 面板比画布还大时（极小的可见范围）也要贴住左上角，不能变成负坐标
	var width := minf(size.x, visible_rect.size.x)
	var height := minf(size.y, visible_rect.size.y)
	return Rect2(Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - width) * 0.5),
		roundf(visible_rect.position.y + (visible_rect.size.y - height) * 0.5)),
		Vector2(width, height))


## 内容区（标题栏之下、动作栏之上）
func _content_rect() -> Rect2:
	var k := _k()
	var rect := panel_rect()
	return Rect2(
		Vector2(rect.position.x + PADDING * k,
			rect.position.y + HEADER_HEIGHT * k + HEADER_GAP * k),
		Vector2(rect.size.x - PADDING * 2.0 * k,
			rect.size.y - (HEADER_HEIGHT + HEADER_GAP + ACTION_HEIGHT + PADDING * 2.0) * k))


## 预览块（左侧）
func _preview_rect() -> Rect2:
	var content := _content_rect()
	var size := Vector2(minf(PREVIEW_SIZE.x * _k(), content.size.x * 0.4),
		minf(PREVIEW_SIZE.y * _k(), content.size.y))
	return Rect2(content.position, size)


## 卡牌网格左上角（预览块的右侧）
func _grid_origin() -> Vector2:
	var k := _k()
	var preview := _preview_rect()
	return Vector2(preview.end.x + PREVIEW_GAP * k, _content_rect().position.y)


## 某一页第 `index` 张卡的矩形（格子里那些卡）
func card_rect(index: int) -> Rect2:
	var k := _k()
	var origin := _grid_origin()
	var card := CARD_SIZE * k
	var gap := CARD_GAP * k
	var column := index % GRID_COLS
	var row := index / GRID_COLS
	return Rect2(Vector2(roundf(origin.x + float(column) * (card.x + gap)),
		roundf(origin.y + float(row) * (card.y + gap))), card)


## **悬停某张卡时弹出的"这一株是什么"小框**（PvZ2 的做法：小框跟着鼠标那一格走）。
##
## ⚠ 第 42 轮的第一版把这块信息画在**固定**的右侧栏里，离屏渲染探针当场发现
##   它压住了第 4 列卡牌。改成"跟着悬停的卡走"之后，网格就能用满整幅宽度。
##
## 位置：优先放在那张卡的**下方**（卡片是"躺着的"，下面还有空间），
## 放不下就放上方，再不行就夹进面板里 —— 与僵尸简介框同一套"绝不溢出屏幕"的做法。
## 没有任何卡被悬停时（刚进界面 / 刚切页签）退回"第一张卡的下方"，
## 这样玩家一进来就看到一株植物的简介，而不是一块空白。
func info_rect() -> Rect2:
	var k := _k()
	var size := INFO_SIZE * k
	var anchor_index := _hover_index
	if anchor_index < 0:
		anchor_index = 0
	var card := card_rect(anchor_index)
	var panel := panel_rect()
	var gap := INFO_GAP * k
	var below := Rect2(Vector2(card.position.x, card.end.y + gap), size)
	if panel.grow(-PADDING * k).encloses(below):
		return below
	var above := Rect2(Vector2(card.position.x, card.position.y - gap - size.y), size)
	if panel.grow(-PADDING * k).encloses(above):
		return above
	return Rect2(Vector2(
		clampf(below.position.x, panel.position.x + PADDING * k,
			panel.end.x - PADDING * k - size.x),
		clampf(below.position.y, panel.position.y + HEADER_HEIGHT * k,
			panel.end.y - ACTION_HEIGHT * k - size.y)), size)


## 动作栏（底部）里那些按钮的矩形。
##
## 返回的顺序与"画出来的顺序"一致：`last` / `clear` / `start`
## （`start` 单独贴右下角，另外两个从左往右排）。
func action_rects() -> Dictionary:
	var k := _k()
	var rect := panel_rect()
	var height := BUTTON_HEIGHT * k
	var y := roundf(rect.end.y - PADDING * k - height)
	var start_width := 96.0 * k
	var small_width := 62.0 * k
	var gap := 4.0 * k
	return {
		"last": Rect2(Vector2(roundf(rect.position.x + PADDING * k), y),
			Vector2(small_width, height)),
		"clear": Rect2(Vector2(roundf(rect.position.x + PADDING * k + small_width + gap), y),
			Vector2(small_width, height)),
		"start": Rect2(Vector2(roundf(rect.end.x - PADDING * k - start_width), y),
			Vector2(start_width, height)),
	}


## 标题栏右侧三个外围按钮的矩形（从右往左：暂停 / 查看草坪 / 查看图鉴）。
##
## ⚠ 右边界必须**从面板右边缘往左**推（`rect.end.x - PADDING`），否则最右边那个
##   按钮会伸到面板外面去（第 42 轮的离屏渲染探针当场抓到这个：三个按钮整体偏了
##   约 66 像素，"暂停"整块跑到屏幕外）。
##
## ⚠ 暂停与查看草坪这两个按钮**由调用方（`level_intro.gd`）画**：它们属于"战斗层的 HUD"，
##   在"查看草坪"（整块面板收起来）时也要留着（业主："整个画面的所有按钮
##   （暂停按钮和查看草坪按钮除外）全部也暂时消失"）。本界面只把它们的矩形**让**出来，
##   免得两个按钮叠在一起。
func header_button_rects() -> Dictionary:
	var k := _k()
	var rect := panel_rect()
	var height := BUTTON_HEIGHT * k
	var y := roundf(rect.position.y + (HEADER_HEIGHT * k - height) * 0.5)
	var pause_width := 44.0 * k
	var lawn_width := 56.0 * k
	var codex_width := 56.0 * k
	var gap := 3.0 * k
	var pause := Rect2(Vector2(roundf(rect.end.x - PADDING * k - pause_width), y),
		Vector2(pause_width, height))
	var lawn := Rect2(Vector2(roundf(pause.position.x - gap - lawn_width), y),
		Vector2(lawn_width, height))
	var codex := Rect2(Vector2(roundf(lawn.position.x - gap - codex_width), y),
		Vector2(codex_width, height))
	return {"pause": pause, "lawn": lawn, "codex": codex}


## "查看草坪"按钮的矩形（标题栏里那个）。
##
## ⚠ 单独给一个入口，是因为**面板收起来之后**调用方还要靠它把面板叫回来
##   （见 `level_intro.gd::_lawn_toggle_rect()`）。
func lawn_button_rect() -> Rect2:
	var rects := header_button_rects()
	return rects["lawn"]


## 两个页签按钮的矩形
func tab_rects() -> Array[Rect2]:
	var k := _k()
	var rect := panel_rect()
	var width := 78.0 * k
	var height := BUTTON_HEIGHT * k
	var y := roundf(rect.position.y + PADDING * k * 0.5
		+ (HEADER_HEIGHT * k - BUTTON_HEIGHT * k) * 0.5)
	var list: Array[Rect2] = []
	list.append(Rect2(Vector2(roundf(rect.position.x + PADDING * k), y), Vector2(width, height)))
	list.append(Rect2(Vector2(roundf(rect.position.x + PADDING * k + width + 4.0 * k), y),
		Vector2(width, height)))
	return list


func _layout() -> void:
	if get_viewport() == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	position = visible_rect.position
	size = visible_rect.size
	queue_redraw()


# ---------------------------------------------------------------------------
# 交互
# ---------------------------------------------------------------------------

## 当前页签里显示出来的那些植物（最多 `GRID_CAPACITY` 张）
func visible_plants() -> Array:
	var all := group_plants(_tab)
	return all.slice(0, mini(all.size(), GRID_CAPACITY))


func _plant_at(point: Vector2) -> Resource:
	var list := visible_plants()
	for index in list.size():
		if card_rect(index).has_point(point):
			return list[index]
	return null


## 点在**第几格**上（-1 = 没点在卡上）。与 `_plant_at()` 同一套判据。
func _card_index_at(point: Vector2) -> int:
	var list := visible_plants()
	for index in list.size():
		if card_rect(index).has_point(point):
			return index
	return -1


func _gui_input(event: InputEvent) -> void:
	if _collapsed:
		return
	if event is InputEventMouseMotion:
		var point := (event as InputEventMouseMotion).position
		var index := _card_index_at(point)
		# ⚠ 显式标 `Resource`：`visible_plants()` 是无类型 `Array`，
		#   从它推断类型是本工程的错误（HANDOFF 4.5）
		var plant: Resource = null
		if index >= 0 and index < visible_plants().size():
			plant = visible_plants()[index]
		var id_text := String(plant.id) if plant != null else ""
		if id_text != _hover_id or index != _hover_index:
			_hover_id = id_text
			_hover_index = index
			_hover_group = _tab if plant != null else &""
			if plant != null:
				_preview = plant
				_preview_group = _tab
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	var point := mouse.position
	# 1) 页签
	var tabs := tab_rects()
	if tabs.size() >= 2:
		if tabs[0].has_point(point) and _needs_plants:
			_set_tab(TAB_PLANTS)
			accept_event()
			return
		if tabs[1].has_point(point) and _needs_specials:
			_set_tab(TAB_SPECIAL)
			accept_event()
			return
	# 2) 标题栏右侧的"查看图鉴 / 查看草坪"（暂停那个矩形留给战斗层，本界面不接）
	var header := header_button_rects()
	if header["codex"].has_point(point):
		action_requested.emit(ACTION_CODEX)
		accept_event()
		return
	if header["lawn"].has_point(point):
		action_requested.emit(ACTION_VIEW_LAWN)
		accept_event()
		return
	# 3) 卡牌格子
	var plant := _plant_at(point)
	if plant != null:
		toggle_plant(_tab, plant)
		accept_event()
		return
	# 4) 动作栏
	var actions := action_rects()
	if actions["start"].has_point(point):
		_confirm()
		accept_event()
		return
	if actions["last"].has_point(point):
		action_requested.emit(&"last_choice")
		accept_event()
		return
	if actions["clear"].has_point(point):
		clear_all()
		accept_event()
		return


func _set_tab(group: StringName) -> void:
	if _tab == group:
		return
	_tab = group
	_hover_id = ""
	_hover_group = &""
	_hover_index = -1
	queue_redraw()


## 玩家点了"开始游戏"。不满足条件时**只提示、不发信号**（静默无效是最糟的交互）。
func _confirm() -> void:
	if not can_start():
		_show_toast(tr("ui.seedselect.need_plant"))
		return
	var lineup := chosen_lineup()
	lineup_confirmed.emit(lineup[TAB_PLANTS], lineup[TAB_SPECIAL])


## 外部（`level_intro.gd`）用它代玩家点一次"开始游戏"（自测与将来的快捷键）
func confirm_from_outside() -> void:
	_confirm()


# ---------------------------------------------------------------------------
# 查看草坪：整块收起来 / 恢复
# ---------------------------------------------------------------------------

## 把整块面板收起来（业主："点一次，暂时收起选卡面板……整个画面的所有按钮
## （暂停按钮和查看草坪按钮除外）全部也暂时消失"）。
##
## ⚠ 收起时 `mouse_filter` 也要放到 `IGNORE`：否则它会继续吃掉战场上的点击。
func set_collapsed(value: bool) -> void:
	if _collapsed == value:
		return
	_collapsed = value
	visible = not value
	mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP
	queue_redraw()


func is_collapsed() -> bool:
	return _collapsed


## 进场淡入 / 淡出用的整体不透明度（1 = 完全不透明）
func set_alpha(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, _alpha):
		return
	_alpha = clamped
	queue_redraw()


func alpha() -> float:
	return _alpha


# ---------------------------------------------------------------------------
# 提示
# ---------------------------------------------------------------------------

func _show_toast(text: String) -> void:
	_toast.show(text)
	set_process(true)
	queue_redraw()


## 当前提示文本（空 = 没有提示）。调试读数与自测用它。
func toast() -> String:
	return _toast.text


func _process(delta: float) -> void:
	if not _toast.is_visible():
		set_process(false)
		return
	# 提示的寿命走**界面自己的真实时间**（厘秒），见 `core/fading_message.gd`
	_toast.age(delta * 100.0)
	queue_redraw()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------
#
# ⚠ 所有几何量都是**设计像素 × GUI 缩放**；所有文字都走 `core/text_draw.gd`
#   （第 41 轮：全工程"画字"的唯一实现，行距与按墨迹居中都不在调用处自己算）。

func _draw() -> void:
	if _collapsed:
		return
	var k := _k()
	var rect := panel_rect()
	# 1) 全屏遮罩（同时挡住草坪上的点击：本控件是 STOP，遮罩之外的点击也被它吃掉）
	draw_rect(Rect2(Vector2.ZERO, size), _fade(COLOR_SCRIM), true)
	# 2) 面板底板 + 描边
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(COLOR_PANEL), true)
	# 3) 标题栏
	var header := Rect2(rect.position + Vector2(k, k),
		Vector2(rect.size.x - 2.0 * k, HEADER_HEIGHT * k - k))
	draw_rect(header, _fade(COLOR_HEADER), true)
	var font_bold := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	var font_regular := Fonts.regular()
	_draw_tabs(header, font_bold)
	_draw_capacity(header)
	_draw_header_buttons(font_bold)
	# 4) 内容区
	_draw_preview(rect_for_preview(), _preview, font_bold, font_regular)
	_draw_grid(font_regular)
	# 4b) 悬停某张卡时弹出的简介小框（画在网格**之后**，因此压在上面）
	_draw_info_popup(font_bold, font_regular)
	# 5) 动作栏
	_draw_actions(font_bold)
	# 6) 提示（画在最上层，压在动作栏上方一点）
	_draw_toast(font_bold)


## 左侧预览块的矩形（= `_preview_rect()`；抽一层是为了让 `_draw_preview()` 能复用）
func rect_for_preview() -> Rect2:
	return _preview_rect()


## 把颜色按"整体不透明度"淡化（进场的淡入用）
func _fade(color: Color) -> Color:
	var result := color
	result.a *= _alpha
	return result


func _draw_tabs(header: Rect2, font: Font) -> void:
	if font == null:
		return
	var k := _k()
	var rects := tab_rects()
	var groups: Array[StringName] = [TAB_PLANTS, TAB_SPECIAL]
	var keys := ["ui.seedselect.tab.plants", "ui.seedselect.tab.special"]
	for index in 2:
		var group: StringName = groups[index]
		if not needs_of(group):
			# 这一组不需要选（自动全带）：页签画成灰的、不可点
			draw_rect(rects[index], _fade(COLOR_BUTTON_DISABLED), true)
		else:
			draw_rect(rects[index],
				_fade(COLOR_TAB_ACTIVE if _tab == group else COLOR_TAB_IDLE), true)
		draw_rect(rects[index], _fade(COLOR_PANEL_BORDER), false, maxf(1.0, k))
		TextDraw.draw_centered_in(self, font, tr(keys[index]), rects[index],
			_fs(TAB_FONT_SIZE), _fade(COLOR_TEXT))


## 标题栏中间那行读数："这一页还能选几张"（`3 / 5`），
## 以及"这一关不需要你选"时的说明（业主："默认自动全都带上"）。
func _draw_capacity(header: Rect2) -> void:
	var k := _k()
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var tabs := tab_rects()
	var left: float = tabs[1].end.x + 8.0 * k
	# 右侧三按钮的左边界（读数不能压到它们）
	var header_buttons := header_button_rects()
	var right: float = (header_buttons["codex"] as Rect2).position.x - 6.0 * k
	if right <= left:
		return
	var rect := Rect2(Vector2(left, header.position.y),
		Vector2(right - left, header.size.y))
	var text := ""
	if not needs_of(_tab):
		text = tr("ui.seedselect.auto_all")
	elif _tab == TAB_SPECIAL and group_size(TAB_SPECIAL) <= 0:
		text = tr("ui.seedselect.no_special")
	else:
		text = tr("ui.seedselect.slots") % [chosen_of(_tab).size(), slots_of(_tab)]
	TextDraw.draw_centered_in(self, font, text, rect, _fs(LABEL_FONT_SIZE),
		_fade(COLOR_TEXT))


## 标题栏右侧的"查看图鉴 / 查看草坪"两个按钮。
##
## ⚠ **暂停按钮不在这里画**：它是战斗层的 HUD，由 `level_intro.gd` 画在同一个矩形上
##   （这样"查看草坪"时它能留下来，符合业主"暂停按钮和查看草坪按钮除外"的要求）。
func _draw_header_buttons(font: Font) -> void:
	if font == null:
		return
	var rects := header_button_rects()
	_draw_button(rects["codex"], tr("ui.seedselect.codex"), font, true)
	_draw_button(rects["lawn"], tr("ui.seedselect.lawn"), font, true)


func _draw_button(rect: Rect2, label: String, font: Font, enabled: bool) -> void:
	if font == null:
		return
	var k := _k()
	var fill := COLOR_BUTTON if enabled else COLOR_BUTTON_DISABLED
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(fill), true)
	TextDraw.draw_centered_in(self, font, label, rect, _fs(TAB_FONT_SIZE),
		_fade(COLOR_TEXT if enabled else COLOR_TEXT_DIM))


## 一块"这一株是什么"的信息块：植物名（**粗体**）+ 留给真实美术的空框 + 简介（**常规字重**）
## + 一个"查看图鉴"按钮。
##
## 业主："已经选中的植物会展示植物名、展示植物范例图形（暂时还没有美术资源，
## 所以空出一块地方就好）、展示植物简介、跳转到图鉴界面查看植物详述。"
##
## 两处都用它：左侧那块**常驻预览**（跟着最近一次操作的植物走）与**悬停卡片时弹出的小框**。
## `show_button` = 要不要在底部画那个"查看图鉴"按钮（弹出的小框里要，常驻预览里不要 ——
## 一块 104 像素宽的方块塞不下它，而"查看图鉴"在标题栏里已经有了）。
func _draw_plant_block(rect: Rect2, plant: Resource, font_bold: Font, font_regular: Font,
		show_button: bool) -> void:
	if plant == null:
		return
	var k := _k()
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(Color(0.10, 0.13, 0.12, 1.0)), true)
	var inner := rect.grow(-3.0 * k)
	var button_height := INFO_BUTTON_HEIGHT * k if show_button else 0.0
	# 1) 植物名（粗体）
	var name_rect := Rect2(inner.position, Vector2(inner.size.x, 13.0 * k))
	TextDraw.draw_centered_in(self, font_bold, tr(plant.name_key), name_rect,
		_fs(NAME_FONT_SIZE), _fade(COLOR_TEXT))
	# 2) 范例图形的**空框**（还没有美术资源 —— 只画一个框 + 这一株的体型比例）
	var art_height := maxf(18.0 * k, (inner.size.y - name_rect.size.y
		- button_height - 8.0 * k) * 0.45)
	var art := Rect2(Vector2(inner.position.x, name_rect.end.y + 2.0 * k),
		Vector2(inner.size.x, art_height))
	draw_rect(art, _fade(COLOR_ART_FILL), true)
	draw_rect(art, _fade(COLOR_ART_FRAME), false, maxf(1.0, k))
	# 框里画一个"这一株有多大"的方块：颜色 = 它的类型底色（真实美术接入后删掉）
	var body: Vector2 = plant.box_size()
	var factor: float = minf((art.size.x - 8.0 * k) / maxf(1.0, body.x),
		(art.size.y - 8.0 * k) / maxf(1.0, body.y))
	var shown: Vector2 = body * maxf(0.5, factor)
	draw_rect(Rect2(art.get_center() - shown * 0.5, shown),
		_fade(PlantTypes.card_color(plant.plant_type)), true)
	# 3) 简介（常规字重，多行）
	if font_regular == null:
		return
	var desc_bottom: float = inner.end.y - button_height - (2.0 * k if show_button else 0.0)
	var desc_rect := Rect2(Vector2(inner.position.x, art.end.y + 2.0 * k),
		Vector2(inner.size.x, maxf(1.0, desc_bottom - art.end.y - 2.0 * k)))
	var lines := _wrap(plant.resolved_description(), font_regular, _fs(DESC_FONT_SIZE),
		desc_rect.size.x)
	var advance := TextDraw.line_advance(_fs(DESC_FONT_SIZE))
	var y := desc_rect.position.y
	for line in lines:
		if y > desc_rect.end.y:
			break
		TextDraw.draw(self, font_regular, line, Vector2(desc_rect.position.x, roundf(y)),
			_fs(DESC_FONT_SIZE), _fade(COLOR_TEXT_DIM), maxi(1, int(round(_k()))),
			_fade(COLOR_OUTLINE))
		y += advance
	# 4) "查看图鉴"按钮（业主："跳转到图鉴界面查看植物详述"）
	if show_button:
		var button := Rect2(
			Vector2(inner.position.x, inner.end.y - button_height),
			Vector2(inner.size.x, button_height))
		draw_rect(button, _fade(COLOR_PANEL_BORDER), true)
		draw_rect(button.grow(-1.0 * k), _fade(Color(0.24, 0.42, 0.62, 1.0)), true)
		TextDraw.draw_centered_in(self, font_bold, tr("ui.seedselect.codex"), button,
			_fs(TAB_FONT_SIZE), _fade(COLOR_TEXT))


## 常驻的预览块（左侧）：显示"最近一次操作的植物"
func _draw_preview(rect: Rect2, plant: Resource, font_bold: Font,
		font_regular: Font) -> void:
	_draw_plant_block(rect, plant, font_bold, font_regular, false)


## 悬停卡片时弹出的小框（跟着那一格走，见 `info_rect()`）
func _draw_info_popup(font_bold: Font, font_regular: Font) -> void:
	if _preview == null or _preview_group != _tab:
		return
	_draw_plant_block(info_rect(), _preview, font_bold, font_regular, true)


## 按宽度逐字折行（本工程的文字都很短，逐字折行够用；
## ⚠ 与 `ui/main_menu.gd::_wrap_message()` 同一套做法，行距由 `TextDraw` 决定）。
func _wrap(text: String, font: Font, font_size: int, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	for paragraph in TextEscapes.lines(text):
		if paragraph == "":
			continue
		if font == null:
			lines.append(paragraph)
			continue
		var line := ""
		for index in paragraph.length():
			var ch := paragraph.substr(index, 1)
			var candidate := line + ch
			var width: float = font.get_string_size(
				candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			if line != "" and width > max_width:
				lines.append(line)
				line = ch
			else:
				line = candidate
		if line != "":
			lines.append(line)
	return lines


## 卡牌网格：每一张都按"植物类型底色 + 名字 + 消耗圆"画（与 `ui/seed_pack.gd` 同一套观感）。
func _draw_grid(font_regular: Font) -> void:
	var list := visible_plants()
	var k := _k()
	var slots := slots_of(_tab)
	var chosen := chosen_of(_tab)
	var full: bool = chosen.size() >= slots
	for index in list.size():
		var plant: Resource = list[index]
		var rect := card_rect(index)
		var selected: bool = chosen.has(plant)
		draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
		draw_rect(rect.grow(-1.0 * k), _fade(PlantTypes.card_color(plant.plant_type)), true)
		# 名字（左上）
		var name_rect := Rect2(rect.position + Vector2(3.0 * k, 2.0 * k),
			Vector2(rect.size.x - 6.0 * k, rect.size.y - 4.0 * k))
		TextDraw.draw_centered_in(self, font_regular, tr(plant.name_key), name_rect,
			_fs(NAME_FONT_SIZE), _fade(COLOR_TEXT_DARK))
		# 消耗圆（右下角）
		_draw_cost(rect, plant)
		# 选满之后没被选中的卡压暗（"点不动了"要看得出来）
		if full and not selected:
			draw_rect(rect.grow(-1.0 * k), _fade(COLOR_DIMMED), true)
		# 选中的卡：亮黄外框 + 一个勾
		if selected:
			draw_rect(rect.grow(-0.5 * k), _fade(COLOR_SELECTED), false,
				maxf(1.0, 2.0 * k))
			draw_rect(Rect2(rect.position + Vector2(2.0 * k, 2.0 * k),
				Vector2(6.0 * k, 6.0 * k)), _fade(COLOR_SELECTED), true)
		elif _hover_id != "" and String(plant.id) == _hover_id and _hover_group == _tab:
			draw_rect(rect.grow(-0.5 * k), _fade(COLOR_TEXT), false, maxf(1.0, k))


## 卡牌右下角的消耗圆：**阳光**（普通植物）黄色黑字 / **叶绿素**（奇兵植物）紫色白字。
func _draw_cost(rect: Rect2, plant: Resource) -> void:
	var k := _k()
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var radius := SUN_RADIUS * k
	var center := rect.end - Vector2(radius + SUN_MARGIN * k, radius + SUN_MARGIN * k)
	var wants_sun: bool = plant.has_sun_cost()
	draw_circle(center, radius,
		_fade(SUN_COLOR if wants_sun else PLANT_FOOD_COST_COLOR))
	draw_arc(center, radius, 0.0, TAU, 24, _fade(COLOR_PANEL_BORDER), maxf(1.0, k), true)
	var amount: int = plant.sun_cost if wants_sun else plant.plant_food_cost
	TextDraw.draw_centered_in_ink(self, font, str(amount),
		Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)),
		_fs(COST_FONT_SIZE),
		_fade(COST_COLOR_OK if wants_sun else COST_COLOR_PLANT_FOOD), 0,
		Color(0, 0, 0, 0), false)


## 动作栏：左侧"重选上次 / 清空"，右侧"开始游戏"（用**醒目**的绿色）。
func _draw_actions(font: Font) -> void:
	var actions := action_rects()
	_draw_button(actions["last"], tr("ui.seedselect.last"), font, true)
	_draw_button(actions["clear"], tr("ui.seedselect.clear"), font, true)
	var rect: Rect2 = actions["start"]
	var k := _k()
	var can: bool = can_start()
	var fill := COLOR_START if can else COLOR_START_DISABLED
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(fill), true)
	TextDraw.draw_centered_in(self, font, tr("ui.seedselect.start"), rect,
		_fs(TAB_FONT_SIZE), _fade(COLOR_TEXT if can else COLOR_TEXT_DIM))


## 提示（"至少带一株常规植物"之类），走 `core/fading_message.gd` 的统一寿命。
##
## ⚠ 位置：**动作栏正上方、水平居中于面板**（不是"从开始按钮往左推 160 像素"——
##   那会把提示推出面板左边缘外面，离屏渲染探针抓到过）。
func _draw_toast(font: Font) -> void:
	if font == null or not _toast.is_visible():
		return
	var k := _k()
	var panel := panel_rect()
	var actions := action_rects()
	var box_height := 14.0 * k
	var box := Rect2(
		Vector2(panel.position.x + PADDING * k,
			(actions["start"] as Rect2).position.y - 3.0 * k - box_height),
		Vector2(panel.size.x - PADDING * 2.0 * k, box_height))
	var fill := FadingMessage.COLOR_TEXT
	fill.a *= _alpha
	var outline := FadingMessage.COLOR_OUTLINE
	outline.a *= _alpha
	fill.a *= _toast.alpha()
	outline.a *= _toast.alpha()
	TextDraw.draw_centered_in(self, font, _toast.text, box, _fs(LABEL_FONT_SIZE),
		fill, maxi(1, int(round(2.0 * k))), outline)


# ---------------------------------------------------------------------------
# 调试读数
# ---------------------------------------------------------------------------

## 自测与调试用：一句话说明"现在选了什么、能不能开始"
func describe() -> String:
	return "seed select tab=%s plants=%d/%d special=%d/%d can_start=%s preview=%s" % [
		String(_tab), _chosen_plants.size(), _slots_plants,
		_chosen_specials.size(), _slots_specials,
		str(can_start()),
		String(_preview.id) if _preview != null else "none"]
