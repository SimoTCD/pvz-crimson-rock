extends Control

## 植物卡槽（seed pack / 种子包）——路线图 B2。
##
## ── 布局（第 15 轮，Project Owner 指定）──────────────────────
##   - **竖排**（默认，也是本期唯一实现）：画面**左侧一竖列**，贴屏幕左边缘；
##   - **第一张卡距屏幕顶端 `CARD_TOP = 32`**：上面那 32 像素留给阳光数与进度条；
##   - 单卡 **48 × 28**（"躺着的矩形"），卡间距 `CARD_GAP`；
##   - **横排只留参数**（`LAYOUT_VERTICAL` / `LAYOUT_HORIZONTAL`），本期不实现；
##   - 卡槽数量**不写死**：取"关卡可用植物数"与"玩家卡槽数"的较小值。
##
## ── 一张卡上画什么 ──────────────────────────────────────────
##   1. 底色 `#50c6aa` + 深色描边（与占位图形同一套审美）；
##   2. 植物名（i18n 键的译文），居中放在**左上方**那块区域；
##   3. **右下角一个黄色小圆**（正式版"阳光"素材的占位符），
##      圆内居中一个**粗体数字** = 阳光消耗：
##      买得起 → 黑色；买不起 → **红色**；
##   4. **冷却遮罩**：黑色 25% 透明，从 12 点方向**顺时针**扫过"剩余冷却"的比例；
##   5. **不可种植遮罩**：整张卡再盖一层黑色 25% 透明（与冷却遮罩**叠加**，因此更暗）。
##
## ── 交互 ────────────────────────────────────────────────────
##   - 点卡牌 → 选中（选中态用亮色粗边框表示）；**不可用的卡点不动**（并显示原因）；
##   - 点草坪 → 由 Battle 转发给 `try_plant(cell)`。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const GameConstants = preload("res://core/game_constants.gd")
const Fonts = preload("res://core/fonts.gd")
const TimeFormat = preload("res://core/time_format.gd")
## 居中绘制要走"按墨迹居中"（第 24 轮）：`get_string_size()` 是取整后的宽度，
## 用它居中会让文字在 4 倍放大下有 0~4 物理像素的来回抖动（见那个文件的文件头）。
const TextMetrics = preload("res://core/text_metrics.gd")

## **选中的卡变了**（第 32 轮新增；参数是新的选中下标，-1 = 没有选中任何卡）。
##
## 用途只有一个：**铲子与选卡互斥**（业主第 32 轮："玩家选择一个植物卡后，
## 铲子会被取消选择"）。战斗层接上它之后，无论玩家是点卡、按数字键、
## 还是刚刚种下/右键取消，铲子那边的状态都自动是对的。
signal selection_changed(index: int)

## 布局方向（本期只实现竖排；横排只留参数，见 11.4）
const LAYOUT_VERTICAL := 0
const LAYOUT_HORIZONTAL := 1

## 单卡尺寸（虚拟像素）：48 宽 × 28 高 = 业主希望的尺寸
const CARD_SIZE := Vector2(48, 28)
## 卡间距
const CARD_GAP := 2.0
## 第一张卡距屏幕顶端（上面留给阳光数与进度条）
const CARD_TOP := 32.0
## 距屏幕左边缘
const CARD_LEFT := 4.0
## 描边宽度（画在卡内，不撑大尺寸）
const BORDER := 2.0

## 卡牌底色（Project Owner 指定 #50c6aa）
const CARD_COLOR := Color("#50c6aa")
const CARD_BORDER_COLOR := Color(0.03, 0.13, 0.11, 0.95)
## 植物名的颜色（在 #50c6aa 上用近黑色，读起来最清楚）
const NAME_COLOR := Color(0.02, 0.12, 0.10)
## 阳光占位圆的颜色（黄色）
const SUN_COLOR := Color("#f5d21a")
const SUN_BORDER_COLOR := Color(0.10, 0.08, 0.02, 0.95)
## 阳光消耗数字：买得起 = 黑，买不起 = 红
const COST_COLOR_OK := Color(0, 0, 0)
const COST_COLOR_POOR := Color("#c62828")
## 两种遮罩的不透明度（业主建议先按 25% 试）
const MASK_ALPHA := 0.25
## 选中态的边框
const SELECTED_COLOR := Color(1, 0.97, 0.55)

const NAME_FONT_SIZE := 6
const COST_FONT_SIZE := 7
## 卡牌正中央"剩余冷却秒数"的字号与描边（第 17 轮）
##
## 字号刻意**小于**植物名（`NAME_FONT_SIZE` = 6）：业主的要求是"打印在**正中心**"，
## 而这个数字经常是 "18.5" 这么宽，用 9 号会横穿整张卡、把植物名盖住。
## 7 号既能看清、又只在中间占一小块（实测：名字在上半、数字在下半，互不遮挡）。
const COOLDOWN_FONT_SIZE := 7
## 黑色**外**描边的宽度（虚拟像素）。业主明确要求"黑色外描边（而非内描边）"，
## `draw_string_outline` 正是向外扩张的描边。
const COOLDOWN_OUTLINE := 2
const COOLDOWN_OUTLINE_COLOR := Color("#000000")
const COOLDOWN_TEXT_COLOR := Color("#ffffff")
## 冷却数字所在区域的**高度比例**与**竖直偏移**：
## 取卡片下半部（这样与画在上半部的植物名不重叠）。
const COOLDOWN_AREA_HEIGHT_RATIO := 0.52
## 阳光圆的半径与距卡牌右下角的边距
const SUN_RADIUS := 5.0
const SUN_MARGIN := 3.0

var layout := LAYOUT_VERTICAL
## 玩家能带几张（来自 GameConstants.CARD_SLOTS_DEFAULT，升级后可变大）
var slots: int = GameConstants.CARD_SLOTS_DEFAULT

var _planting = null
var _level = null
var _sun_energy = null
## 玩法显示层（第 17 轮）：卡牌上的"剩余冷却秒数"要读它的开关
var _battle_ui = null

var _selected_index := -1
var _message := ""


## 由 Battle 在 add_child() 之前调用。
func setup(planting, level, sun_energy) -> void:
	_planting = planting
	_level = level
	_sun_energy = sun_energy


## 由 Battle 注入玩法显示层（第 17 轮）。
func setup_battle_ui(battle_ui) -> void:
	_battle_ui = battle_ui


## 卡牌正中央要不要显示剩余冷却秒数（业主第 17 轮要求的显示开关）
func _show_cooldown_seconds() -> bool:
	if _battle_ui == null:
		return false
	return bool(_battle_ui.show_card_cooldown)


func _ready() -> void:
	# 只在自己的矩形范围内接收鼠标（点草坪的点击由 Battle 的 _input 先处理掉）
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()


func _process(_delta: float) -> void:
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# 数据
# ---------------------------------------------------------------------------

## 本关卡可用的植物（长度不限）
func available_count() -> int:
	if _level == null:
		return 0
	return _level.available_plants.size()


## 画出来的卡牌数量 = min(可用植物数, 卡槽数)。
##
## 注意：**不是**"可用植物数"本身——玩家只能带 N 张（初始 5）。
## "玩家怎么挑这 N 张"属于卡牌选择界面（未定事项 14.4 第 29 项），
## 在做出来之前先取前 N 张。
func card_count() -> int:
	return mini(available_count(), maxi(0, slots))


func card_data(index: int) -> Resource:
	if _level == null or index < 0 or index >= card_count():
		return null
	return _level.available_plants[index]


## 本局实际带在卡槽里的植物数据（顺序 = 显示顺序）。
##
## 给"开局冷却进度"用（第 18 轮，见 `gameplay/battle/planting.gd` 的
## `seed_initial_cooldowns()`）：那边需要"这一局到底带了哪几张卡"，
## 而那件事只有卡槽知道（取关卡的前 N 张）。把取法收在这里，
## 免得调用方自己拼一遍 `for i in card_count()`。
func card_datas() -> Array:
	var result: Array = []
	for i in card_count():
		var data := card_data(i)
		if data != null:
			result.append(data)
	return result


func selected_data() -> Resource:
	return card_data(_selected_index)


func selected_index() -> int:
	return _selected_index


func select(index: int) -> void:
	if index < 0 or index >= card_count():
		return
	if _selected_index == index:
		return
	_selected_index = index
	_message = ""
	selection_changed.emit(_selected_index)


func clear_selection() -> void:
	if _selected_index < 0:
		return
	_selected_index = -1
	# ⚠ 第 32 轮：**只在真的变了的时候**发信号（见 `_on_seed_selection_changed()` ——
	#   它靠"参数为 -1 就什么都不做"来避免"选铲子 -> 取消选卡 -> 收起铲子"的循环）。
	selection_changed.emit(-1)


func message() -> String:
	return _message


# ---------------------------------------------------------------------------
# 布局（跟着可见虚拟范围走；切换基准分辨率后会自动重算）
# ---------------------------------------------------------------------------

func _card_rect(index: int) -> Rect2:
	if layout == LAYOUT_HORIZONTAL:
		# 横排（本期不实现，只保证公式在）：卡牌"站着"，向右排
		return Rect2(index * (CARD_SIZE.y + CARD_GAP), 0.0, CARD_SIZE.y, CARD_SIZE.x)
	return Rect2(0.0, index * (CARD_SIZE.y + CARD_GAP), CARD_SIZE.x, CARD_SIZE.y)


func _column_size() -> Vector2:
	var count := card_count()
	if count <= 0:
		return Vector2.ZERO
	if layout == LAYOUT_HORIZONTAL:
		return Vector2(count * (CARD_SIZE.y + CARD_GAP) - CARD_GAP, CARD_SIZE.x)
	return Vector2(CARD_SIZE.x, count * (CARD_SIZE.y + CARD_GAP) - CARD_GAP)


## 贴到"可见虚拟范围"的左上角，第一张卡在 y = CARD_TOP 处。
## 可见范围会随窗口比例与基准分辨率变化，所以每次都重算，不写死坐标。
func _layout() -> void:
	var visible_rect := get_viewport().get_visible_rect()
	size = _column_size() + Vector2(0.0, MESSAGE_AREA_HEIGHT)
	position = visible_rect.position + Vector2(CARD_LEFT, CARD_TOP)


## 卡片区下方留给"失败原因"文字的高度
const MESSAGE_AREA_HEIGHT := 10.0


func _card_index_at(point: Vector2) -> int:
	for i in card_count():
		if _card_rect(i).has_point(point):
			return i
	return -1


# ---------------------------------------------------------------------------
# 交互
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	var index := _card_index_at(mouse_event.position)
	if index < 0:
		return
	_on_card_clicked(index)
	accept_event()


## 卡牌被点击（或按数字键选中）：可用则**切换**选中状态，不可用则只报原因。
##
## ── "再次选中即取消选中"（第 19 轮业主新增）──────────────────
##   业主：*"我期望玩家可以「取消选中当前的植物卡」。如果玩家再次选中一个已经选中的
##   植物卡，或者鼠标右击游戏内的任意位置，那么当前的植物卡会被取消选中。"*
##   因此这里做成 **toggle**。业主还要求"无论通过点击还是按键，都可以正常选择或
##   取消选择植物"，所以数字键走的是同一个函数（见 `select_by_number()`）。
func _on_card_clicked(index: int) -> void:
	var data := card_data(index)
	if data == null:
		return
	# 已经选中的卡再点一次 = 取消选中（在可用性校验**之前**判断：
	# 玩家想放下这张卡时，即使它此刻因为冷却/阳光不可用，也应该能取消选中）
	if index == _selected_index:
		clear_selection()
		_message = ""
		return
	var reason: String = _planting.card_block_reason(data, index)
	if reason != "":
		# 不可用的卡点不动，只把原因显示出来
		_message = tr(reason)
		return
	select(index)


## **按下数字键选卡**（第 19 轮业主新增）：`slot` 从 **1** 开始（按 1 = 第一张卡）。
##
## 业主原话：*"按下数字键（大键盘和小键盘都可以）就可以快速选取对应的植物
## （按 1 就选第一个植物，按 2 就选第二个植物，以此类推）。按下数字键的行为被预期为
## 和点击是一致的，也就是说无论通过点击还是按键，都可以正常选择或取消选择植物。"*
##
## 因此实现上**直接调 `_on_card_clicked()`** —— 与点击完全同一条路径：
##   ① 不可用的卡会显示原因且不选中（与点击一致）；
##   ② 再次按同一个数字 = 再点一次 = **取消选中**（见 `_on_card_clicked()` 里的 toggle）。
##
## 返回 true 表示"这个按键被消费了"（按键落在卡槽范围内）。
## 返回 false 时调用方**不应该**把它当成别的东西（本作数字键只用于选卡）。
func select_by_number(slot: int) -> bool:
	if slot <= 0 or slot > card_count():
		return false
	_on_card_clicked(slot - 1)
	return true


## 由 Battle 在"点中草坪格子"时调用。
##
## ── 种下之后**自动取消选中**（第 23 轮业主新增）────────────────
##   业主：*"我期望当一株植物被种植下去之后，其卡槽的选中会被自动取消。"*
##   因此种植**成功**之后调 `clear_selection()`。
##
##   ⚠ 只在**成功**时取消：失败（阳光不够 / 冷却中 / 格子被占）时卡牌保持选中，
##     否则玩家每次点错地方都要重新选一次卡，那是倒退。
##   ⚠ 放在这里而不是 `planting.plant()` 里：`planting` 是**与 UI 无关**的规则层
##     （见该文件的文件头），"当前选中的是哪张卡"是卡槽自己的状态。
##
## ── 冷却按**卡槽**记（第 24 轮）──────────────────────────────
##   种植请求要把**选中卡的序号**一起交给规则层，冷却才有"哪一张卡"的概念。
##   于是"同一株植物带两张卡"时两张卡各自进各自的冷却（业主第 24 轮的要求）。
func try_plant(cell: Vector2i) -> bool:
	var data := selected_data()
	if data == null:
		_message = tr("ui.seedpack.no_selection")
		return false
	var slot := _selected_index
	var reason: String = _planting.plantability(data, cell, slot)
	if reason != "":
		_message = tr(reason)
		return false
	var plant: Node = _planting.plant(data, cell, slot)
	if plant == null:
		return false
	_message = ""
	clear_selection()
	return true


# ---------------------------------------------------------------------------
# 调试：`-- --demo-plant`（正式版本删除，G4）
# ---------------------------------------------------------------------------

## 由 Battle 在**网格配置完成之后**调用。
func demo_plant_if_requested() -> void:
	if not _demo_requested():
		return
	# `--stage-demo`（第 17 轮）会自己摆一套特定的场景；两个演示同时跑会互相
	# 覆盖（实测：卡槽演示会把场景演示摆好的植物重新种一遍，截图结果无法解读）。
	# 因此以场景演示为准。
	if _flag_present("--stage-demo"):
		print("[debug] skipped seed pack demo because --stage-demo is active")
		return
	# 调试：先补足阳光（走真实产阳光流程）
	while _sun_energy.sun < 40:
		_sun_energy.debug_trigger_sun()
	var planted := 0
	for i in card_count():
		if _planting.plant(card_data(i), Vector2i(i, 0), i) != null:
			planted += 1
	print("[debug] demo planted %d/%d plants, sun=%d, %s" % [
		planted, card_count(), _sun_energy.sun, _planting.describe()])


func _demo_requested() -> bool:
	return _flag_present("--demo-plant")


func _flag_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	var regular := Fonts.regular()
	var bold := Fonts.bold()
	for i in card_count():
		_draw_card(i, _card_rect(i), regular, bold)
	_draw_message(regular)


func _draw_card(index: int, rect: Rect2, regular: Font, bold: Font) -> void:
	var data := card_data(index)
	if data == null:
		return

	# 1) 底色 + 描边（描边画在内侧，避免撑大尺寸）
	draw_rect(rect, CARD_BORDER_COLOR, true)
	var inner := rect.grow(-BORDER)
	draw_rect(inner, CARD_COLOR, true)

	# 2) 植物名：放在左上那块区域（右下角要留给阳光圆）
	var name_rect := Rect2(rect.position + Vector2(3, 2),
		Vector2(rect.size.x - 3 - (SUN_RADIUS * 2.0 + SUN_MARGIN), rect.size.y - 4))
	_draw_centered_text_in(name_rect, tr(data.name_key), regular, NAME_FONT_SIZE, NAME_COLOR)

	# 3) 右下角的阳光占位圆 + 粗体消耗数字
	var circle_center := rect.position + rect.size - Vector2(SUN_RADIUS + SUN_MARGIN, SUN_RADIUS + SUN_MARGIN)
	draw_circle(circle_center, SUN_RADIUS, SUN_COLOR)
	draw_arc(circle_center, SUN_RADIUS, 0.0, TAU, 24, SUN_BORDER_COLOR, 1.0, true)
	var affordable: bool = _sun_energy != null and _sun_energy.can_afford(data.cost)
	var cost_color := COST_COLOR_OK if affordable else COST_COLOR_POOR
	_draw_centered_text_in(Rect2(circle_center - Vector2(SUN_RADIUS, SUN_RADIUS),
		Vector2(SUN_RADIUS * 2.0, SUN_RADIUS * 2.0)), str(data.cost), bold, COST_FONT_SIZE, cost_color)

	# 4) 冷却遮罩：12 点方向起，顺时针扫过"剩余冷却"的比例
	#
	# ⚠ 一律**带着卡槽序号**去问冷却（第 24 轮）：冷却按**卡槽**记录，
	#   因此"同一株植物的两张卡"各自独立冷却（业主第 24 轮的要求）。
	#   同一个植物在两格上出现时，`data` 是同一份资源、只有 `index` 不同 ——
	#   这正是必须把序号传下去的原因。
	var cooldown_ratio: float = _planting.cooldown_ratio(data, index)
	if cooldown_ratio > 0.0:
		_draw_sector_mask(inner, cooldown_ratio, Color(0, 0, 0, MASK_ALPHA))
		# 4b) 剩余冷却的**秒数**（业主第 17 轮）：白色字 + 黑色外描边，画在卡牌正中心。
		#     可以按键隐藏（见 ui/debug_overlay.gd 的 F8）。
		if _show_cooldown_seconds():
			_draw_cooldown_seconds(
				inner, _planting.cooldown_remaining_cs(data, index), regular)

	# 5) 不可种植遮罩：整张卡（与冷却遮罩叠加 → 更暗）
	if not _planting.card_ready(data, index):
		draw_rect(inner, Color(0, 0, 0, MASK_ALPHA), true)

	# 6) 选中态（画在最上层，保证看得见）
	if index == _selected_index:
		draw_rect(rect.grow(-BORDER * 0.5), SELECTED_COLOR, false, BORDER)


## 在卡牌中心画"还需要冷却多久"（单位秒）。
##
## 时间格式走 `core/time_format.gd`（业主指定的那条规则：>= 10 秒取整、
## < 10 秒取一位小数；而且明确要求"定义成一个函数"，因为别处也要用）。
##
## 视觉：白色字 + **黑色外描边**（业主指定"而非内描边"），
## 因此用 `draw_string_outline`（它是向外扩张的描边）。
## 位置：卡片**下半部**的居中——植物名已经占了上半部，两者不能挤在一起。
## 水平**按墨迹居中**（第 24 轮，见 `core/text_metrics.gd`）：业主报的
## "倒计时的括号忽近忽远"就是这个位置上的取整宽度 + 比例字体造成的。
func _draw_cooldown_seconds(area: Rect2, remaining_cs: int, font: Font) -> void:
	if font == null or remaining_cs <= 0:
		return
	var content := TimeFormat.format_seconds(remaining_cs)
	var size := COOLDOWN_FONT_SIZE
	var band := Rect2(
		area.position.x,
		area.position.y + area.size.y * (1.0 - COOLDOWN_AREA_HEIGHT_RATIO),
		area.size.x,
		area.size.y * COOLDOWN_AREA_HEIGHT_RATIO)
	var half := TextMetrics.optical_half_width(font, content, size)
	var pos := Vector2(
		roundf(band.position.x + band.size.x * 0.5 - half),
		roundf(band.position.y + (band.size.y - font.get_height(size)) * 0.5
			+ font.get_ascent(size)))
	draw_string_outline(font, pos, content, HORIZONTAL_ALIGNMENT_LEFT, -1,
		size, COOLDOWN_OUTLINE, COOLDOWN_OUTLINE_COLOR)
	draw_string(font, pos, content, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COOLDOWN_TEXT_COLOR)


## 卡牌内的"逆时针轮辐"遮罩：从 12 点方向开始，逆时针扫过 ratio 比例的面积。
##
## 做法：从卡牌中心向**矩形边界**发射若干射线（角度均匀采样 + 精确落在边界上），
## 得到一个由"中心 + 边界上的点"组成的扇形多边形。
## 这样扇形的边界天然被卡牌矩形裁掉，不需要额外的裁剪。
func _draw_sector_mask(rect: Rect2, ratio: float, color: Color) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped <= 0.0:
		return
	if clamped >= 1.0:
		draw_rect(rect, color, true)
		return

	var center := rect.get_center()
	var half := rect.size * 0.5
	var start := -PI * 0.5
	var sweep := TAU * clamped
	var steps := maxi(2, int(ceil(sweep / deg_to_rad(3.0))))

	var points := PackedVector2Array()
	points.append(center)

	for i in range(steps + 1):
		var angle := start - sweep * float(i) / float(steps)
		var dir := Vector2(cos(angle), sin(angle))
		points.append(center + _ray_to_rect_edge(dir, half))

	draw_colored_polygon(points, color)


## 从矩形中心沿 dir 射出，返回**恰好落在矩形边界**上的那个点。
func _ray_to_rect_edge(dir: Vector2, half: Vector2) -> Vector2:
	var t := INF
	if absf(dir.x) > 0.0001:
		t = minf(t, half.x / absf(dir.x))
	if absf(dir.y) > 0.0001:
		t = minf(t, half.y / absf(dir.y))
	if t == INF:
		return Vector2.ZERO
	return dir * t


## 在给定矩形内居中画一行文字
## （文字最初设计时是带描边的，但经过实际测试发现，不带描边更加清晰易读，所以把描边相关内容注释掉了）
##
## 水平方向**按墨迹居中**（第 24 轮）：阳光消耗数字里"1"与"8"的墨迹宽度不同，
## 按取整后的前进宽度居中会让它们在黄圆里左右差 2 物理像素（4 倍放大下），
## 业主报的"尤其是在有数字 1 的情况下"就是这个。理由见 `core/text_metrics.gd`。
func _draw_centered_text_in(rect: Rect2, text: String, font: Font, font_size: int, color: Color) -> void:
	if font == null or text == "":
		return
	var half := TextMetrics.optical_half_width(font, text, font_size)
	var pos := Vector2(
		roundf(rect.position.x + rect.size.x * 0.5 - half),
		roundf(rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5
			+ font.get_ascent(font_size)))
	# draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2,
	# 	Color(0, 0, 0, 0.55))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 卡片区下方显示"为什么不能种"（阳光不足 / 冷却中 / 该格已被占用 …）
func _draw_message(font: Font) -> void:
	if _message == "" or font == null:
		return
	var pos := Vector2(0.0, roundf(_column_size().y + 7.0))
	draw_string_outline(font, pos, _message, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, 2, Color(0, 0, 0, 0.8))
	draw_string(font, pos, _message, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1, 0.85, 0.4))
