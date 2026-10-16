extends Node2D

## **关卡开始之前的流程**（第 42 轮新增；**第 42 轮续改了开场运镜**）。
##
## ── 业主第 42 轮续对开场的规格（原文）────────────────────────
##   *"开场演出更改：镜头先就在比正常的位置略微偏左一点的位置并停留，
##   然后移动到很右边以便展示当前关卡会出的僵尸并停留，然后略微左移，
##   选卡界面滑入。"*
##
## ── 因此现在是**三段运镜 + 滑入**（时间轴在下面那几个常量里）──────
##
##   | 阶段 | 镜头 | 屏幕上有什么 |
##   |---|---|---|
##   | ① `PHASE_INTRO`  | **停在"正常机位略微偏左"** | 底部那句"XX 的房子"淡入 |
##   | ② `PHASE_LINEUP` | **移到很右边**（让这一关会出的僵尸整个进画面）并停留 | 台词淡出，僵尸淡入 |
##   | ③ `PHASE_SELECT` | **略微左移**（回到正式机位附近） | 选卡界面从右边**滑入**，右侧一段正好罩住僵尸那一列 |
##   | ④ `PHASE_DONE`   | 交还战斗层（正式机位 = 庭院中心） | 无（READY/SET/PLANT! 由战斗层接管） |
##
##   ⚠ **玩法在整段期间完全冻结**：`Battle._tick_cs()` 在 `is_active()` 为 true 时直接返回
##     （阳光不涨、波次不动、僵尸不走）。屏幕右侧那排"预告用"的僵尸只是
##     `gameplay/placeholder_visual.gd` 的**静态占位图形**（不是 `Zombie` 实体）。
##
## ── 僵尸名单的两处展示（业主："开场演出里就在右侧展示一遍，选卡界面的右侧区域
##    继续展示同一批"）──────────────────────────────────────────
##   ① **开场**：`_lineup_layer` 里的静态占位图形（**世界坐标**，随镜头一起动）；
##   ② **选卡界面**：`ui/seed_select_panel.gd` 的右侧那一段自己画（**屏幕坐标**），
##      并且它自己处理"悬停 / 按住看名字与简介"。
##   两处用的是同一份名单（`LevelData.resolved_zombie_roster()`）。
##
## ── 暂停按钮：**全程只有一个**（第 42 轮续）────────────────────
##   业主：*"选卡界面的暂停按钮不工作，并且游戏内的暂停按钮依然可以在选卡界面被看到。
##   因为选卡界面的功能和外观预期都和游戏中的暂停按钮（按 ESC）一样，为此请全程使用
##   同一个在界面右上角的暂停按钮。"*
##
##   因此本类**不再自己画暂停按钮**：右上角那一个由 `ui/speed_controls.gd` 统一负责
##   （`set_compact(true)` = 只显示暂停，`ui/speed_controls.gd` 本来就在最上层、
##   选卡界面盖不住它）。本类只负责"演出期间藏掉别的界面"，**不动它**。
##
## ── 建立顺序（⚠ 一个必须遵守的约束）─────────────────────────
##   `Battle._build_nodes()` 里"建到一半"时战斗界面还不全（卡槽、阳光 HUD 都在它后面），
##   而本类要**藏**那些界面。因此本类**不用 `_ready()`**：
##   由 Battle 在 `_build_nodes()` **全部结束之后**显式调 `start()`，再调 `finish_setup()`。
##
## 实现约定：不使用 class_name，一律通过
##   const LevelIntro = preload("res://gameplay/battle/level_intro.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")
## 地图类型的唯一清单（第 42 轮）：底部那句台词"是什么"由它决定
const MapTypes = preload("res://core/map_types.gd")
const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）
const TextDraw = preload("res://core/text_draw.gd")
const TextEscapes = preload("res://core/text_escapes.gd")
## 玩家设置（第 42 轮）："自动重复上一次的选卡"那个开关在它里面
const GameSettings = preload("res://core/game_settings.gd")
## 玩家档案（第 42 轮）：上一次的选卡存在它里面，记下这一次也走它
const PlayerProfile = preload("res://core/player_profile.gd")
const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## **会自己消失的提示**（第 41 轮）：图鉴占位提示共用它
const FadingMessage = preload("res://core/fading_message.gd")
## 选卡界面（第 42 轮）
const SeedSelectPanel = preload("res://ui/seed_select_panel.gd")

# ---------------------------------------------------------------------------
# 阶段
# ---------------------------------------------------------------------------

const PHASE_NONE := 0
const PHASE_INTRO := 1
const PHASE_LINEUP := 2
const PHASE_SELECT := 3
const PHASE_DONE := 4

# ---------------------------------------------------------------------------
# ⭐ 时间轴（业主想改"演出多快"就改这一段；单位一律厘秒）
# ---------------------------------------------------------------------------
#
#   0        60              180        240       300
#   |  停留  |<-- 移到很右 -->|  停留   |<-- 略左移 + 滑入 -->|
#   台词：  |<-- 淡入 -->|<------ 淡出 ------>|
#   僵尸：                 |<-- 淡入 -->|（一直可见）
#   面板：                                        |<-- 滑入 -->|
#
# 业主这一轮给的三个动作各自都要"停一下"，因此把停留拆成两段。

## 开场那一段"略微偏左"停留多久（给台词淡入留时间）
const INTRO_HOLD_CS := 60
## 从"略微偏左"移到"很右边"用多久
const PAN_RIGHT_CS := 120
## 到很右边之后停留多久（这段时间里玩家看这一关会出的僵尸）
const LINEUP_HOLD_CS := 60
## 从"很右边"略微左移 + 选卡界面滑入用多久
const PAN_LEFT_CS := 60
## 台词淡出用多久
const TEXT_FADE_OUT_CS := 40
## 台词从开场起多久开始淡入
const TEXT_FADE_IN_CS := 20
## 僵尸名单从"开始右移"之后多久开始淡入
const LINEUP_FADE_IN_CS := 30

## 开场机位相对"正式机位"的横向偏移（负数 = 偏左）
##
## 业主："镜头先就在比正常的位置略微偏左一点的位置并停留"。
const INTRO_OFFSET_X := -16.0
## "很右边"那个机位**至少**要比正式机位右移这么多（否则三段运镜会退化成"一段都不动"）
const MIN_LINEUP_OFFSET_X := 90.0

## 镜头平移的缓动曲线（3t² − 2t³：平滑起步 + 平滑收尾；改成 `t` 就是匀速）
static func _ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## **整段演出播完需要多少厘秒**
static func total_cs() -> int:
	return INTRO_HOLD_CS + PAN_RIGHT_CS + LINEUP_HOLD_CS + PAN_LEFT_CS


## 时间轴换算的**唯一**算式（纯静态，自测可以直接喂数字断言）。
##
## 返回：
##   `phase`        当前阶段（`PHASE_INTRO` / `PHASE_LINEUP` / `PHASE_SELECT`）
##   `camera_t`     镜头在整条路径上的进度（0 = 略微偏左，1 = 很右边，2 = 略微左移的终点）
##   `text_alpha`   底部台词的透明度
##   `lineup_alpha` 僵尸名单的透明度
##   `slide`        选卡界面的滑入进度（1 = 完全在屏幕右边缘之外，0 = 就位）
static func timeline_at(cs: int) -> Dictionary:
	var t := float(maxi(0, cs))
	var intro_end := float(INTRO_HOLD_CS)
	var right_end := intro_end + float(PAN_RIGHT_CS)
	var lineup_end := right_end + float(LINEUP_HOLD_CS)
	var total := lineup_end + float(PAN_LEFT_CS)
	# ── 镜头 ──────────────────────────────────────────────
	var camera_t := 0.0
	if t <= intro_end:
		camera_t = 0.0
	elif t < right_end:
		camera_t = (t - intro_end) / float(maxi(1, PAN_RIGHT_CS))
	elif t <= lineup_end:
		camera_t = 1.0
	else:
		camera_t = 1.0 + clampf((t - lineup_end) / float(maxi(1, PAN_LEFT_CS)), 0.0, 1.0)
	# ── 台词 ──────────────────────────────────────────────
	var text_alpha := clampf(t / float(maxi(1, TEXT_FADE_IN_CS)), 0.0, 1.0)
	if t > intro_end:
		text_alpha = 1.0 - clampf((t - intro_end) / float(TEXT_FADE_OUT_CS), 0.0, 1.0)
	# ── 僵尸名单 ──────────────────────────────────────────
	var lineup_alpha := 0.0
	if t > intro_end:
		lineup_alpha = clampf((t - intro_end - float(LINEUP_FADE_IN_CS))
			/ float(LINEUP_FADE_IN_CS), 0.0, 1.0)
	# ── 选卡界面滑入 ──────────────────────────────────────
	var slide := 1.0
	if t > lineup_end:
		slide = 1.0 - clampf((t - lineup_end) / float(maxi(1, PAN_LEFT_CS)), 0.0, 1.0)
	# ── 阶段 ──────────────────────────────────────────────
	var phase := PHASE_INTRO
	if t > intro_end:
		phase = PHASE_LINEUP
	if t >= total:
		phase = PHASE_SELECT
		camera_t = 2.0
		slide = 0.0
		lineup_alpha = 1.0
		text_alpha = 0.0
	return {"phase": phase, "camera_t": camera_t, "text_alpha": text_alpha,
		"lineup_alpha": lineup_alpha, "slide": slide}

# ---------------------------------------------------------------------------
# 僵尸名单的站位（"看上去均匀的随机"）
# ---------------------------------------------------------------------------
#
# ── 业主的规格（第 42 轮原文）────────────────────────────────
#   *"僵尸在右边的站位是看上去均匀的随机——注意是看上去均匀的随机，而不是完全的随机——
#   这是为了让僵尸之间尽可能不互相遮挡，为此你自行确定一个可能合适的僵尸被生成时互相的
#   间距的算法及其数值。"*
#
#   做法：先按网格均匀铺开（列间距 >= 身宽 + 空隙、纵向 = 草坪那几行 + 上下各借一行），
#   再用**固定种子**的 Fisher–Yates 洗牌决定"谁站哪个格子"。
#   于是间距有保证（不互相遮挡），而分布看起来是随机的、且每次进关都一样（自测可断言）。

## 站位洗牌的固定种子（改它就是改"看起来的随机分布"）
const LAYOUT_SEED := 20261015
## 两列之间的**最小**水平空隙（虚拟像素，除了身宽之外还要留这么多）
const COLUMN_MIN_GAP := 4.0
## 最多放几列（再多就往屏幕外去了，宁可让它们往纵向排）
const MAX_COLUMNS := 3
## 纵向借用：把名单往草坪上下各扩这么多行
const EXTRA_ROWS_EACH_SIDE := 1

## 底部台词的字号与距屏幕下边缘的距离
const INTRO_TEXT_BOTTOM := 18.0
const INTRO_TEXT_FONT := 14
## 地图名字（"草坪"）画在台词上方一点，字号小一号
const MAP_NAME_FONT := 7


## **名单里第 `index` 只该站在哪**（纯静态算式：不碰任何节点，自测可直接断言）。
##
## 参数：
##   * `area`    —— 允许站人的矩形（**世界坐标**，本类用的是"草坪上下各借一行的外扩矩形"）；
##   * `centers` —— 纵向可用的那些行的中心 y（**从上到下**）；
##   * `x_left` / `x_right` —— 横向可用范围（世界坐标）；
##   * `sizes`   —— 每只的碰撞箱尺寸（`ZombieData.box_size()`）。
##
## 返回 `Array[Vector2]`（世界坐标的中心点），长度 = `sizes.size()`。
static func slot_positions(area: Rect2, centers: Array, x_left: float, x_right: float,
		sizes: Array) -> Array:
	var count: int = sizes.size()
	var result: Array = []
	if count <= 0:
		return result
	# 1) 横向：列间距 = 最宽的身宽 + 最小空隙（保证不互相遮挡）
	var widest := 1.0
	for size in sizes:
		widest = maxf(widest, float((size as Vector2).x))
	var pitch := widest + COLUMN_MIN_GAP
	var span := maxf(pitch, x_right - x_left)
	var columns := clampi(int(floor(span / pitch)), 1, MAX_COLUMNS)
	columns = mini(columns, count)
	# 2) 纵向：能用的格子中心（落在 `area` 里的那些行）
	var usable: Array = []
	for center in centers:
		var y := float(center)
		if y >= area.position.y and y <= area.end.y:
			usable.append(y)
	if usable.is_empty():
		usable.append(area.get_center().y)
	# 3) 列的实际 x：在 `[x_left, x_right]` 里**均匀铺开**
	var xs: Array = []
	if columns <= 1:
		xs.append(x_left + widest * 0.5)
	else:
		var step := (span - widest) / float(columns - 1)
		for column in columns:
			xs.append(x_left + widest * 0.5 + float(column) * step)
	# 4) 把"列 × 行"的格子按固定顺序列出，再用固定种子洗牌
	var cells: Array = []
	for row in usable.size():
		for column in columns:
			cells.append(Vector2i(column, row))
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	# 5) 前 `count` 个格子就是它们的位置
	for index in count:
		var cell: Vector2i = cells[index % cells.size()]
		result.append(Vector2(float(xs[cell.x]), float(usable[cell.y])))
	return result


var _battle = null
var _level: Resource = null
var _grid_manager = null
var _camera: Camera2D = null
var _screen_ui = null
var _player_name: String = ""
var _slots := {}

## 演出期间被藏起来的那些战斗界面组件（`_hide_combat_ui()` 填，`_restore_combat_ui()` 用）
var _saved_visible: Array = []

## 舞台层：僵尸名单的静态占位图形（**世界坐标**）
var _lineup_layer: Node2D = null
## 界面层：底部那句台词 + 图鉴占位提示（**屏幕坐标**）
var _text_layer: Control = null
var _hint_layer: Control = null
## 选卡界面（屏幕坐标；入场时从右边滑入）
var _panel = null

var _started: bool = false
var _phase: int = PHASE_NONE
var _elapsed_cs: int = 0
## 暂停中（暂停期间时间轴不推进，但玩家可以看名单 / 点图鉴）
var _paused: bool = false
var _codex_hint := FadingMessage.new()

## 名单里每一只的：节点 / 数据 / 中心点 / 尺寸
var _lineup: Array = []


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

## 由 `gameplay/battle/battle.gd` 在 `add_child()` **之前**调用。
func setup(battle, level: Resource, grid_manager, camera: Camera2D, screen_ui_layer,
		player_name: String, slots: Dictionary) -> void:
	_battle = battle
	_level = level
	_grid_manager = grid_manager
	_camera = camera
	_screen_ui = screen_ui_layer
	_player_name = player_name
	_slots = slots


## **由 Battle 在 `_build_nodes()` 全部结束之后调用**（不是 `_ready()`，见文件头）。
func start() -> void:
	if _started:
		return
	_started = true
	set_physics_process(true)
	_build_screen_layers()
	_build_lineup()
	_hide_combat_ui()
	# 先摆到"演出开始"的机位，避免第一帧闪一下正式机位
	if _camera != null:
		_camera.position = intro_position()
		_camera.make_current()
	_phase = PHASE_INTRO
	_elapsed_cs = 0
	# 无头（`--headless`）下没有鼠标、也没有人看：直接跳到选卡阶段。
	# 传 `-- --wait-intro` 可以强制把演出播完（用来验证它本身，理由同 `ready_set_plant.gd`）。
	if DisplayServer.get_name() == "headless" and not _arg_present("--wait-intro"):
		_finish_intro()
	else:
		_apply_timeline(timeline_at(0))


func _build_screen_layers() -> void:
	# 台词与提示都是 `MOUSE_FILTER_IGNORE`：鼠标交给选卡界面与战斗层，
	# 本类自己不处理输入（开场期间"点屏幕跳过"由 Battle 转发，见 `skip()`）。
	_text_layer = _make_layer("LevelIntroText")
	_text_layer.draw.connect(_draw_intro_text)
	_hint_layer = _make_layer("LevelIntroHint")
	_hint_layer.draw.connect(_draw_hint)
	# ⚠ 选卡界面必须**晚于**上面两层加入：它要盖住台词与提示
	_build_panel()


func _make_layer(node_name: String) -> Control:
	var control := Control.new()
	control.name = node_name
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.z_index = 20
	if _screen_ui != null:
		_screen_ui.add_child(control)
	else:
		add_child(control)
	return control


## 建僵尸名单的舞台（静态占位图形，**世界坐标**）
func _build_lineup() -> void:
	_lineup_layer = Node2D.new()
	_lineup_layer.name = "LineupLayer"
	# 与僵尸层同一个 z_index：它们就是"站在草坪右边的那几只"
	_lineup_layer.z_index = GameConstants.Z_ZOMBIE
	add_child(_lineup_layer)
	if _level == null or _grid_manager == null:
		return
	var entries := lineup_entries()
	if entries.is_empty():
		return
	var sizes: Array = []
	for zombie in entries:
		sizes.append(zombie.box_size())
	var positions := slot_positions(_lineup_area(), _row_centers(), _lineup_x_left(),
		_lineup_x_right(), sizes)
	for index in entries.size():
		var data: Resource = entries[index]
		var center: Vector2 = positions[index] if index < positions.size() \
			else _lineup_area().get_center()
		var visual := PlaceholderVisual.new()
		visual.name = "Lineup%d" % index
		# ⚠ 顺序：`configure()` 必须在 `add_child()` 之前（与战斗里的实体同一个约定）
		visual.configure(PlaceholderVisual.CATEGORY_ZOMBIE, tr(data.name_key),
			data.box_size())
		_lineup_layer.add_child(visual)
		visual.position = center
		_lineup.append({"node": visual, "data": data, "center": center,
			"size": data.box_size()})


## 这一关会出的僵尸名单 -> "逐只"的列表（`count` = 这一种展示几个）
##
## 展开规则只有这一份实现：开场舞台与选卡界面右段都用它，因此两处**永远同一批**。
func lineup_entries() -> Array:
	var entries: Array = []
	if _level == null:
		return entries
	for item in _level.resolved_zombie_roster():
		var zombie: Resource = item.get("zombie")
		if zombie == null:
			continue
		for _i in maxi(1, int(item.get("count", 1))):
			entries.append(zombie)
	return entries


# ---------------------------------------------------------------------------
# 几何（与镜头无关的量都是纯函数，自测可以直接算）
# ---------------------------------------------------------------------------

## 网格（草坪）的像素矩形
func lawn_rect() -> Rect2:
	if _grid_manager == null or _grid_manager.grid == null:
		return Rect2()
	return Rect2(_grid_manager.grid.origin, _grid_manager.grid.pixel_size())


## 庭院外框（含房屋、小推车通道与右侧出怪区）
func yard_rect() -> Rect2:
	return GameConstants.yard_rect_for(lawn_rect())


## **正式开始游戏时的机位**（= 庭院中心）
func gameplay_position() -> Vector2:
	return yard_rect().get_center()


## **开场机位**：业主"镜头先就在比正常的位置略微偏左一点的位置并停留"。
##
## "正常的位置" = 正式机位（庭院中心）。业主现在**不再要求**开场就看见房子，
## 因此这里只是把正式机位往左挪一点点。
func intro_position() -> Vector2:
	var base := gameplay_position()
	return Vector2(base.x + INTRO_OFFSET_X, base.y)


## **选卡阶段的机位**：让右侧那一段（屏幕右边 30%）落在**草坪右边缘之外**。
##
## 于是选卡界面的右段正好罩住"会出僵尸的那一带"，而左 70% 完整露出草坪。
## 它比"很右边"那个机位更靠左 —— 这正是业主说的"然后略微左移"。
func select_position() -> Vector2:
	var base := gameplay_position()
	if get_viewport() == null:
		# 拿不到视口时（自测里直接实例化）退回"略微偏左一点点"
		return Vector2(base.x - 8.0, base.y)
	var visible := get_viewport().get_visible_rect()
	# 选卡界面右段的左边界（比例住在 `ui/seed_select_panel.gd`，这里只取那个数）
	var right_section_start := visible.size.x * (1.0 - SeedSelectPanel.RATIO_RIGHT)
	var wanted := lawn_rect().end.x + 4.0 - right_section_start
	return Vector2(wanted, base.y)


## 名单允许站人的纵向范围：草坪上下各借 `EXTRA_ROWS_EACH_SIDE` 行
func _lineup_area() -> Rect2:
	var lawn := lawn_rect()
	var extra := float(GameConstants.CELL_SIZE * EXTRA_ROWS_EACH_SIDE)
	return Rect2(lawn.position - Vector2(0.0, extra), lawn.size + Vector2(0.0, extra * 2.0))


## 纵向可用的那些行的中心 y（从上到下：上下借来的行，然后草坪自己的行）
func _row_centers() -> Array:
	var result: Array = []
	if _grid_manager == null or _grid_manager.grid == null:
		return result
	var grid = _grid_manager.grid
	var cell := float(GameConstants.CELL_SIZE)
	for extra in range(EXTRA_ROWS_EACH_SIDE, 0, -1):
		result.append(grid.cell_center(0, 0).y - cell * float(extra))
	for row in grid.rows:
		result.append(grid.cell_center(0, row).y)
	for extra in range(1, EXTRA_ROWS_EACH_SIDE + 1):
		result.append(grid.cell_center(0, grid.rows - 1).y + cell * float(extra))
	return result


## 名单的横向可用范围：**草坪右边缘之外**（草坪本身要让给玩法）
func _lineup_x_left() -> float:
	return lawn_rect().end.x + float(GameConstants.CELL_SIZE) * 0.5


## 名单的横向右边界：以**正式机位**为基准算，**不读当前镜头**
##
## ⚠ 第 42 轮踩过的坑：这里原来读 `_camera.position`，而 `lineup_position()` 又要从
##   这个边界算镜头 —— 一个**反馈环**，镜头被自己越拽越左，最后名单被挤进草坪、
##   还跑出屏幕。凡是布局算式，输入只许是**与镜头无关**的量。
func _lineup_x_right() -> float:
	if get_viewport() == null:
		return _lineup_x_left() + float(GameConstants.FOG_WIDTH)
	var visible := get_viewport().get_visible_rect()
	return maxf(_lineup_x_left() + 8.0,
		gameplay_position().x + visible.size.x * 0.5 - 4.0)


## **"很右边"的机位**：让整个名单都落在屏幕里（业主："移动到很右边以便展示
## 当前关卡会出的僵尸并停留"）。
##
## ⚠ 它必须**严格大于**正式机位（否则"移动到很右边"这一整段就没有位移了）。
##   因此夹取的**下限**取"正式机位 + 一点点"，而不是"正式机位"本身 ——
##   第 42 轮续自测当场抓到过：夹取到 base 之后三段运镜退化成"一段都不动"。
func lineup_position() -> Vector2:
	var base := gameplay_position()
	if get_viewport() == null:
		return Vector2(base.x + MIN_LINEUP_OFFSET_X, base.y)
	var visible := get_viewport().get_visible_rect().size
	var span := maxf(0.0, _lineup_x_right() - _lineup_x_left())
	var widest := 1.0
	for item in _lineup:
		widest = maxf(widest, float((item["size"] as Vector2).x))
	var lineup_center := _lineup_x_left() + span * 0.5
	var wanted_x := lineup_center - visible.x * 0.5 + widest * 0.5 + 6.0
	var min_x := base.x + MIN_LINEUP_OFFSET_X
	var max_x: float = maxf(min_x + 1.0,
		base.x + maxf(24.0, visible.x * 0.5 - float(GameConstants.FOG_WIDTH)))
	var x := clampf(wanted_x, min_x, max_x)
	# 纵向：名单整体超过可见范围时居中（否则维持正式机位的 y）
	var rows := _row_centers()
	var wanted_y := base.y
	if rows.size() >= 2:
		var top: float = minf(float(rows[0]), float(rows[rows.size() - 1]))
		var bottom: float = maxf(float(rows[0]), float(rows[rows.size() - 1]))
		var needed: float = (bottom - top) + widest
		if needed > visible.y - 12.0:
			return Vector2(x, (top + bottom) * 0.5)
		var lowest: float = bottom + widest * 0.5
		var over: float = lowest - (base.y + visible.y * 0.5 - 4.0)
		if over > 0.0:
			wanted_y = base.y - over
		var highest: float = top - widest * 0.5
		var over_top: float = (base.y - visible.y * 0.5 + 4.0) - highest
		if over_top > 0.0:
			wanted_y = base.y + over_top
	return Vector2(x, wanted_y)


## **镜头在整条路径上的位置**（`camera_t`：0 = 略微偏左，1 = 很右边，2 = 略微左移的终点）
##
## 三段各自带缓动：`0 -> 1` 与 `1 -> 2` 各用自己的进度，因此每一段都是"平滑起步 + 平滑收尾"。
func camera_position_for(camera_t: float) -> Vector2:
	var t := clampf(camera_t, 0.0, 2.0)
	if t <= 1.0:
		return intro_position().lerp(lineup_position(), _ease(t))
	return lineup_position().lerp(select_position(), _ease(t - 1.0))


func _apply_timeline(state: Dictionary) -> void:
	if _camera != null:
		_camera.position = camera_position_for(float(state["camera_t"]))
	_set_lineup_alpha(float(state["lineup_alpha"]))
	_set_text_alpha(float(state["text_alpha"]))
	if _panel != null:
		_panel.set_slide(float(state["slide"]))


func _set_text_alpha(value: float) -> void:
	if _text_layer != null:
		_text_layer.modulate.a = clampf(value, 0.0, 1.0)


func _set_lineup_alpha(value: float) -> void:
	var alpha := clampf(value, 0.0, 1.0)
	for item in _lineup:
		var visual = item["node"]
		if is_instance_valid(visual):
			visual.modulate.a = alpha


# ---------------------------------------------------------------------------
# 每个物理步：推进时间轴
# ---------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not _started or _phase == PHASE_DONE:
		set_physics_process(false)
		return
	if _paused:
		return
	_elapsed_cs += 1
	var state := timeline_at(_elapsed_cs)
	_phase = int(state["phase"])
	_apply_timeline(state)
	if _phase == PHASE_SELECT:
		_finish_intro()


## 跳过整段演出（无头 / 玩家点击屏幕）-> 直接进选卡阶段
func skip() -> void:
	_finish_intro()


func _finish_intro() -> void:
	_elapsed_cs = total_cs()
	_phase = PHASE_SELECT
	_apply_timeline(timeline_at(total_cs()))
	if _camera != null:
		_camera.position = select_position()
	# 面板就位、可交互
	if _panel != null:
		_panel.set_slide(0.0)


# ---------------------------------------------------------------------------
# 选卡界面
# ---------------------------------------------------------------------------

func _build_panel() -> void:
	if _screen_ui == null or _level == null:
		return
	# ⚠ 顺序：`setup()` 必须在 `add_child()` 之前（它会按类型分组、算"要不要玩家挑"）
	_panel = SeedSelectPanel.new()
	_panel.name = "SeedSelectPanel"
	_panel.setup(_screen_ui, _level.available_plants, _slots, _level.banned_plants,
		_lineup_data())
	_panel.action_requested.connect(_on_panel_action)
	_panel.set_slide(1.0)
	# ⚠ 最后接 `lineup_confirmed`：它的回调会把本类拆掉，接早了会在建完之后立刻触发
	_screen_ui.add_child(_panel)
	_panel.lineup_confirmed.connect(_on_lineup_confirmed)


## 给选卡界面右段用的名单（`[{"zombie":..,"count":N}]`，与开场舞台同一份）
func _lineup_data() -> Array:
	if _level == null:
		return []
	return _level.resolved_zombie_roster()


## 这一局开局的选卡：按"上一次的选卡"或"留空"决定（业主第 42 轮的规则）。
##
## ── 规则（唯一实现；`ui/seed_select_panel.gd` 不认识存档）────────
##   1. 设置里关掉了"自动重复上一次的选卡" -> **留空**（业主："那么系统每次都留空"）；
##   2. 否则读玩家档案里的上次选卡（**只取 id**），由面板过滤"这一关有没有 / 禁没禁用"；
##   3. 面板的"重选上次"按钮走的是同一个入口，因此两条路的结果必然一致。
func _initial_choice() -> Dictionary:
	var profile = _profile()
	if profile == null or not GameSettings.repeat_last_seed_selection:
		return {}
	return _last_choice_of(profile)


func _last_choice_of(profile) -> Dictionary:
	return {
		SeedSelectPanel.TAB_PLANTS: profile.last_seed_ids(
			PlayerProfile.SEED_GROUP_PLANTS),
		SeedSelectPanel.TAB_SPECIAL: profile.last_seed_ids(
			PlayerProfile.SEED_GROUP_SPECIAL),
	}


func _profile():
	if _battle != null and _battle.has_method("active_profile"):
		return _battle.active_profile()
	return null


# ---------------------------------------------------------------------------
# 玩法冻结与战斗界面的隐藏 / 恢复
# ---------------------------------------------------------------------------

## **演出期间玩法完全冻结**（`Battle` 每个物理步问一次它）。
##
## ⚠ 这是"阳光不会在演出期间偷偷涨"、"波次不会在选卡时开打"的唯一闸门 ——
##   挂在**唯一**的推进入口（`Battle._tick_cs()`）上，因此不可能有哪条路径绕过去。
func is_active() -> bool:
	return _phase != PHASE_DONE


## 演出 / 选卡期间该显示哪些战斗界面（业主列的"全部暂时消失"）。
##
## ⚠ **暂停按钮不动**（第 42 轮续：全程共用界面右上角那一个）：
##   本类只调 `SpeedControls.set_compact(true)` 收起"慢动作 / 加速"两个，
##   暂停那一个照旧在最上层、随时可点。
##
## ⚠ **`debug_overlay` 不在这里藏**：调试叠层是 `Battle._build_nodes()` 的**最后一个**
##   节点（在本类 `start()` 之后才建），那时 `_battle.debug_overlay` 还是 null。
##   它由 `finish_setup()` 负责。
func _hide_combat_ui() -> void:
	_saved_visible.clear()
	if _battle == null:
		return
	var managed: Array = [_battle.sun_hud, _battle.seed_pack, _battle.special_pack,
		_battle.shovel_button, _battle.plant_food_hud]
	for node in managed:
		if node == null or not is_instance_valid(node) or not (node is CanvasItem):
			continue
		_saved_visible.append({"node": node, "visible": (node as CanvasItem).visible})
		(node as CanvasItem).visible = false
	if _battle.speed_controls != null \
			and _battle.speed_controls.has_method("set_compact"):
		_battle.speed_controls.set_compact(true)
	# 手里拿着的东西先放下：演出期间点草坪不该种下任何东西
	if _battle.hand != null:
		_battle.hand.clear()


## **`Battle._build_nodes()` 全部结束之后**再由 Battle 调一次（见文件头的"建立顺序"）。
##
## 到这一刻，`Battle` 上的引用才是齐的 —— 主要是**调试叠层**（它是最后建的那个节点）。
func finish_setup() -> void:
	if not _started or _battle == null:
		return
	var nodes: Array = []
	var overlay = _battle.debug_overlay
	if overlay != null and is_instance_valid(overlay):
		nodes.append(overlay)
		# ⚠ 叠层自己的 `visible` **不够**：那片读数是一个挂在**屏幕 UI 层**上的 `Label`
		#   （不是叠层的子节点），因此必须连它一起收起来 —— 否则"藏了叠层、字还在"。
		if overlay.has_method("readout_label"):
			var readout = overlay.readout_label()
			if readout != null and is_instance_valid(readout):
				nodes.append(readout)
	for node in nodes:
		if not _has_visible_property(node):
			continue
		_saved_visible.append({"node": node, "visible": node.visible})
		node.visible = false


## 这个节点有 `visible` 属性吗（`CanvasItem` 与 `CanvasLayer` 都有，但它们没有共同基类）
func _has_visible_property(node) -> bool:
	for prop in node.get_property_list():
		if String(prop["name"]) == "visible":
			return true
	return false


## 演出结束 -> 把藏起来的界面原样恢复
func _restore_combat_ui() -> void:
	for entry in _saved_visible:
		var node = entry["node"]
		if is_instance_valid(node) and _has_visible_property(node):
			node.visible = bool(entry["visible"])
	_saved_visible.clear()
	if _battle != null and _battle.speed_controls != null \
			and _battle.speed_controls.has_method("set_compact"):
		_battle.speed_controls.set_compact(false)


# ---------------------------------------------------------------------------
# 绘制：底部台词 / 图鉴占位提示
# ---------------------------------------------------------------------------

func _font_size(base: int) -> int:
	return base if _screen_ui == null else _screen_ui.font_size(base)


func _draw_intro_text() -> void:
	if _text_layer == null or _level == null:
		return
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_REGULAR)
	if font == null:
		return
	var visible := get_viewport().get_visible_rect()
	var text := _intro_text()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var font_size := _font_size(INTRO_TEXT_FONT)
	var rect := Rect2(
		Vector2(visible.position.x + 8.0 * k,
			visible.end.y - (INTRO_TEXT_BOTTOM + float(font_size)) * k),
		Vector2(visible.size.x - 16.0 * k, float(font_size) * 2.0 * k))
	# 业主："白色字体，黑色描边，字体样式：STYLE_BURBANK_BIG"
	TextDraw.draw_centered_in(_text_layer, font, text, rect, font_size,
		Color(1, 1, 1, 1), maxi(1, int(round(2.0 * k))), Color(0, 0, 0, 1))
	# 台词上方一小行地图名（"草坪"）—— 由地图类型决定
	var map_font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if map_font == null:
		return
	var name_rect := Rect2(
		Vector2(visible.position.x + 8.0 * k, rect.position.y - 11.0 * k),
		Vector2(visible.size.x - 16.0 * k, 10.0 * k))
	TextDraw.draw_centered_in(_text_layer, map_font, tr(MapTypes.name_key(_level.map_type)),
		name_rect, _font_size(MAP_NAME_FONT), Color(0.92, 0.94, 0.90, 1),
		maxi(1, int(round(k))), Color(0, 0, 0, 1))


## 底部那句台词（**文字是什么由地图类型决定**；`%s` = 玩家的名字）。
##
## ⚠ 键写错时 `tr()` 会**原样返回键名**（11.5 的老陷阱），因此这里判一次
##   "译文是不是等于键名"，等于就退回缺省的那一条键（草坪的台词）。
func _intro_text() -> String:
	if _level == null:
		return ""
	var key: String = _level.intro_text_key()
	var template := tr(key)
	if template == key:
		template = tr(MapTypes.FALLBACK_INTRO_KEY)
	var name_text := _player_name if _player_name != "" else tr("ui.menu.no_profile")
	return template % name_text


func _draw_hint() -> void:
	if _hint_layer == null or not _codex_hint.is_visible():
		return
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var visible := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var fill := FadingMessage.COLOR_TEXT
	fill.a *= _codex_hint.alpha()
	var outline := FadingMessage.COLOR_OUTLINE
	outline.a *= _codex_hint.alpha()
	var rect := Rect2(Vector2(visible.position.x + 10.0 * k,
		visible.position.y + visible.size.y * 0.5),
		Vector2(visible.size.x - 20.0 * k, 12.0 * k))
	TextDraw.draw_centered_in(_hint_layer, font, _codex_hint.text, rect, _font_size(7),
		fill, maxi(1, int(round(2.0 * k))), outline)


# ---------------------------------------------------------------------------
# 选卡界面发来的消息
# ---------------------------------------------------------------------------

func _on_panel_action(action: StringName) -> void:
	match action:
		SeedSelectPanel.ACTION_VIEW_LAWN:
			_toggle_lawn_view()
		SeedSelectPanel.ACTION_CODEX:
			_request_codex()
		&"last_choice":
			_apply_last_choice()
		_:
			pass


## **一键重选上次的选择**（业主的规格）。名单来自玩家档案，过滤由选卡界面做。
func _apply_last_choice() -> void:
	if _panel == null:
		return
	var profile = _profile()
	_panel.apply_last_choice({} if profile == null else _last_choice_of(profile))


## **查看草坪**：点一次收起整个选卡界面、镜头移到"正式开始游戏时的机位"；
## 再点一次复原（业主第 42 轮的原话，见设计文档 11.13.5）。
func _toggle_lawn_view() -> void:
	if _panel == null:
		return
	_panel.set_collapsed(not _panel.is_collapsed())


func _on_lineup_confirmed(plants: Array, special_plants: Array) -> void:
	# 1) 记下这一次的选卡（业主："这个可以存储在玩家进度里"）
	var profile = _profile()
	if profile != null and profile.has_method("set_last_seed_selection"):
		profile.set_last_seed_selection(_ids_of(plants), _ids_of(special_plants))
		if _battle != null and _battle.has_method("save_profile"):
			_battle.save_profile()
	# 2) 把名单交给战斗层：建两列卡槽 -> 播 READY/SET/PLANT -> 正式开始
	_phase = PHASE_DONE
	set_physics_process(false)
	if _camera != null:
		_camera.position = gameplay_position()
	_restore_combat_ui()
	_teardown_ui()
	if _battle != null and _battle.has_method("begin_after_lineup"):
		_battle.begin_after_lineup(plants, special_plants)


## 一组植物 -> 一组 id（存进玩家档案的形状）
func _ids_of(plants: Array) -> Array:
	var result: Array = []
	for plant in plants:
		if plant == null:
			continue
		var text := String(plant.id)
		if text != "" and not result.has(text):
			result.append(text)
	return result


## 图鉴还没做：**如实告诉玩家**（业主："一切跳转到图鉴的按钮都可以被点击，
## 但点击后直接诚实地提示玩家图鉴功能还没做"）。
func _request_codex() -> void:
	_codex_hint.show(tr("ui.codex.not_ready"))
	if _hint_layer != null:
		_hint_layer.queue_redraw()
	set_process(true)


func _process(delta: float) -> void:
	if _codex_hint.is_visible():
		_codex_hint.age(delta * 100.0)
		if _hint_layer != null:
			_hint_layer.queue_redraw()
	else:
		set_process(false)


# ---------------------------------------------------------------------------
# 收尾
# ---------------------------------------------------------------------------

## 演出结束：把本类建的那些界面节点收掉（战斗界面由 `_restore_combat_ui()` 恢复）
func _teardown_ui() -> void:
	for node in [_text_layer, _hint_layer, _panel, _lineup_layer]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_text_layer = null
	_hint_layer = null
	_panel = null
	_lineup_layer = null
	_lineup.clear()


## 由战斗层在暂停 / 恢复时调用（暂停期间时间轴不推进）
##
## ⚠ 第 42 轮续：暂停时**选卡界面也要让位**（业主报的"暂停设置界面里的任意组件
##   都无法被点击"就是它盖在上面）。`visible = false` + `mouse_filter` 一起收，
##   恢复时再放回来。
func set_paused(value: bool) -> void:
	if _paused == value:
		return
	_paused = value
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = not value and not _panel.is_collapsed()
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE if value \
			else Control.MOUSE_FILTER_STOP
		if value:
			_panel.queue_redraw()


# ---------------------------------------------------------------------------
# 调试
# ---------------------------------------------------------------------------

## **现在是不是"等玩家选卡"**（自测与调用方用）
func is_selecting() -> bool:
	return _phase == PHASE_SELECT


## 选卡界面（自测用；没有则 null）
func panel():
	return _panel


## 名单里有几只（自测用）
func lineup_count() -> int:
	return _lineup.size()


## 名字（调试读数用）
func phase_name() -> String:
	match _phase:
		PHASE_INTRO:
			return "intro"
		PHASE_LINEUP:
			return "lineup"
		PHASE_SELECT:
			return "select"
		PHASE_DONE:
			return "done"
	return "none"


func describe() -> String:
	return "level intro phase=%s elapsed=%d lineup=%d panel=%s" % [
		phase_name(), _elapsed_cs, _lineup.size(),
		"none" if _panel == null else "built"]


func _arg_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)
