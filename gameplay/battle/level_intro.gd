extends Node2D

## **关卡开始之前的流程**（第 42 轮新增）—— 业主第 42 轮那一整段演出。
##
## ── 业主的规格（原文要点）────────────────────────────────────
##   *"关卡开始之前的流程的预期是还原原版植物大战僵尸2的方式。镜头先给到草坪的中间
##   偏左一点的位置（展示玩家的房子和战斗场地，目前也就是草坪），同时屏幕下方出现文字
##   （白色字体，黑色描边，字体样式：`STYLE_BURBANK_BIG`）（文字是什么由地图类型决定
##   ……lawn 的文字采用默认值，默认值是：`%s 的房子`，文字中间接受一个字符串变量，
##   该变量即是玩家的名字），然后镜头平滑地平移到右侧（为此，先不让遮盖出怪区域的
##   迷雾区出场，使这关会出现的僵尸可见，按需扩展右侧的迷雾区域），展示这关会出什么
##   僵尸……（鼠标悬停到一个僵尸上期间，或者单击某个僵尸，就可以在这个僵尸身旁或
##   身下合适的、不溢出屏幕外的位置显示一个小框，标题是这个僵尸的名称[bold字重]，
##   下面正文则是这个僵尸的简介[常规字重]，并且给出一个跳转到图鉴的按钮……）
##   同时下面显示的文字（`%s 的房子`）平滑地淡出消失，然后展示卡片选择界面。"*
##
## ── 它把这一整套拆成**四个阶段**（时间轴在那几个常量里）────────
##
##   | 阶段 | 镜头 | 屏幕上有什么 |
##   |---|---|---|
##   | `PHASE_INTRO`  | 从"草坪左侧（看得见房子）"平滑移到"靠近出怪区那一侧" | 底部那句"XX 的房子"淡入并停留 |
##   | `PHASE_LINEUP` | 停在出怪区那一侧 | 僵尸名单已经站好，那句话淡出；悬停 / 单击僵尸弹简介框 |
##   | `PHASE_SELECT` | 停住（= 正式开始游戏时的机位） | 选卡界面（`ui/seed_select_panel.gd`）+ 暂停按钮 |
##   | `PHASE_DONE`   | 交还给战斗层 | 无（READY / SET / PLANT! 由战斗层接管） |
##
##   ⚠ **演出期间玩法是冻结的**（`Battle._tick_cs()` 在 `is_active()` 为 true 时直接返回）：
##     阳光不增长、波次不推进、僵尸不动 —— 因为屏幕右边那排"预告用"的僵尸
##     只是**静态占位图形**（不是 `Zombie` 实体，见下），它们本来也不会动。
##
## ── 为什么僵尸用"静态占位图形"而不是真的生成僵尸 ──────────────
##   真 `Zombie` 实体一进场景就会去问网格、找小推车、按 `move_speed` 往左走，
##   还要接上 `died` / `reached_house` 等一整套玩法信号。而这里要的只是
##   "把这几只长什么样**展示**给玩家看"，因此用 `gameplay/placeholder_visual.gd`
##   摆几块**不动**的图形（真正的僵尸由波次系统在游戏开始之后生成）。
##   好处有三条：不会污染 `ZombieManager` 的名单、不会被植物打死、不需要额外开关。
##
## ── 迷雾（业主："先不让遮盖出怪区域的迷雾区出场"）─────────────
##   本工程**从来没有画过迷雾**（`Battle.fog_layer` 至今是空容器，
##   见 `core/game_constants.gd` 的 `FOG_WIDTH` 注释），因此这一条**天然满足**：
##   演出期间右边的出怪区本来就是敞开的。将来真的做了迷雾时，
##   要做的只有一件事 —— **演出期间把 `Battle.fog_layer` 藏起来**，其余一行都不用改。
##
## ── 建立顺序（⚠ 一个必须遵守的约束）─────────────────────────
##   `Battle._build_nodes()` 里"建到一半"时战斗界面还不全（卡槽、阳光 HUD 都在它后面），
##   而本类要**藏**那些界面。因此本类**不用 `_ready()`**：
##   由 Battle 在 `_build_nodes()` **全部结束之后**显式调 `start()`。
##   （`add_child()` 会立刻触发 `_ready()`，因此不能靠它做这件事。）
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
#           0                 TEXT_FADE_IN_CS      PAN_CS        +HOLD_CS      +FADE_OUT
#           |<--- 镜头平移（PAN_CS）---------------------------------->|
#   文字：                     |<-- 淡入 -->|<---- 停留 ---->|<-- 淡出 -->|
#   僵尸：                                                   |<-- 淡入 -->|
#
# 平移 220 厘秒（2.2 秒）是"看得出在移动、又不用等"的量级；
# 业主的原话是"镜头平滑地平移到右侧"，没有给具体时长。

## 镜头从"房子那一侧"移到"靠近出怪区那一侧"要多久
const PAN_CS := 220
## 移到位之后先停多久（这段时间里文字还在，玩家先看一眼草坪）
const HOLD_CS := 60
## 文字淡出多久（业主："显示的文字平滑地淡出消失"）
const TEXT_FADE_OUT_CS := 40
## 名单淡入多久（淡入期间就已经可以悬停查看）
const LINEUP_FADE_IN_CS := 40
## 文字从第几厘秒开始淡入（镜头一动起来就开始）
const TEXT_FADE_IN_CS := 24
## 选卡阶段"镜头从出怪区那一侧回到正式机位"的**每步进度**（约 33 步 = 0.33 秒）
const LAWN_PAN_STEP := 0.03

## 镜头平移的缓动曲线（3t² − 2t³：平滑起步 + 平滑收尾；改成 `t` 就是匀速）
static func _ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## 时间轴换算的**唯一**算式（纯静态，自测可以直接喂数字断言）。
##
## 返回 `{"phase": 阶段, "pan_t": 0~1, "text_alpha": 0~1, "lineup_alpha": 0~1}`。
static func timeline_at(cs: int) -> Dictionary:
	var pan_t := 0.0
	if cs >= PAN_CS:
		pan_t = 1.0
	elif cs > 0:
		pan_t = float(cs) / float(PAN_CS)
	var text_alpha := 0.0
	if cs >= TEXT_FADE_IN_CS:
		text_alpha = clampf(float(cs - TEXT_FADE_IN_CS) / float(maxi(1, TEXT_FADE_IN_CS)),
			0.0, 1.0)
	var fade_start := PAN_CS + HOLD_CS
	if cs >= fade_start:
		text_alpha = 1.0 - clampf(float(cs - fade_start) / float(TEXT_FADE_OUT_CS), 0.0, 1.0)
	var lineup_alpha := 0.0
	if cs >= fade_start:
		lineup_alpha = clampf(float(cs - fade_start) / float(LINEUP_FADE_IN_CS), 0.0, 1.0)
	var phase := PHASE_INTRO
	if cs >= fade_start + LINEUP_FADE_IN_CS:
		phase = PHASE_LINEUP
	return {"phase": phase, "pan_t": pan_t, "text_alpha": text_alpha,
		"lineup_alpha": lineup_alpha}


## 整段演出播完需要多少厘秒（`_finish_intro()` 与自测用它）
static func total_cs() -> int:
	return PAN_CS + HOLD_CS + TEXT_FADE_OUT_CS + LINEUP_FADE_IN_CS

# ---------------------------------------------------------------------------
# 僵尸名单的站位（"看上去均匀的随机"）
# ---------------------------------------------------------------------------
#
# ── 业主的规格（原文）────────────────────────────────────────
#   *"（僵尸在右边的站位是看上去均匀的随机——注意是看上去均匀的随机，
#   而不是完全的随机——这是为了让僵尸之间尽可能不互相遮挡，为此你自行确定一个
#   可能合适的僵尸被生成时互相的间距的算法及其数值）"*
#
# ── 做法：**先按网格均匀铺开，再用确定性伪随机洗牌打乱"谁站在哪个格子"** ──
#   1. 每列的水平间距 ≥ 最宽的身宽 + `COLUMN_MIN_GAP`（因此**不会互相遮挡**）；
#   2. 纵向的格子中心就是"草坪的那几行 + 上下各借 `EXTRA_ROWS_EACH_SIDE` 行"；
#   3. 把"列 × 行"的格子按固定顺序列出，用**固定种子**洗牌决定谁站哪个格子
#      —— 于是"间距有保证，而谁站哪看起来是随机的"。
#
#   ⚠ 用固定种子（`LAYOUT_SEED`）而不是 `randi()`：同一个关卡每次进都长一样，
#     自测也才能断言。业主的"随机"要求的是**观感**，不是不可复现。

## 站位洗牌的固定种子（改它就是改"看起来的随机分布"）
const LAYOUT_SEED := 20261015
## 两列之间的**最小**水平空隙（虚拟像素，除了身宽之外还要留这么多）
const COLUMN_MIN_GAP := 4.0
## 最多放几列（再多就往屏幕外去了，宁可让它们往纵向排）
const MAX_COLUMNS := 3
## 纵向借用：把名单往草坪上下各扩这么多行（0 = 只在草坪那几行里排）
const EXTRA_ROWS_EACH_SIDE := 1

## 简介框：宽 / 内边距 / 标题与正文的字号 / 按钮高度
const INFO_WIDTH := 132.0
const INFO_PADDING := 5.0
const INFO_TITLE_FONT := 7
const INFO_BODY_FONT := 6
const INFO_BUTTON_HEIGHT := 13.0
const INFO_BUTTON_FONT := 6
## 简介框与僵尸之间留的空隙（先试着放下面，放不下就放上面 / 右边 / 左边）
const INFO_OFFSET := 8.0
## 底部那句地图台词的边距与字号
const INTRO_TEXT_BOTTOM := 18.0
const INTRO_TEXT_FONT := 14


## **名单里第 `index` 只该站在哪**（纯静态算式：不碰任何节点，自测可直接断言）。
##
## 参数：
##   * `area`    —— 允许站人的矩形（**世界坐标**）。本类用的是
##                  "草坪上下各借一行的外扩矩形"（见 `_lineup_area()`）；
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
	# 3) 列的实际 x：在 `[x_left, x_right]` 里**均匀铺开**（列少时不会挤在一角）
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
## 界面层：底部那句台词 + 简介框 + 图鉴占位提示（**屏幕坐标**）
var _text_layer: Control = null
var _box_layer: Control = null
var _hint_layer: Control = null
## 选卡界面（屏幕坐标）
var _panel = null
## 演出期间那个"暂停"按钮（业主：查看草坪时它要留着）
var _pause_button: Control = null

var _started: bool = false
var _phase: int = PHASE_NONE
var _elapsed_cs: int = 0
## 暂停中（暂停期间时间轴不推进，但玩家可以看简介框 / 点图鉴按钮）
var _paused: bool = false
## "查看草坪"的过渡进度：0 = 出怪区那一侧，1 = 正式机位
var _lawn_t: float = 0.0
var _codex_hint := FadingMessage.new()

## 名单里每一只的：节点 / 数据 / 中心点 / 尺寸
var _lineup: Array = []
## 鼠标悬停 / 单击钉住的那一只（下标；-1 = 没有）
var _hover_index: int = -1
var _pinned_index: int = -1
## 简介框里"跳转到图鉴"那个按钮的矩形（屏幕坐标；空 = 没显示）
var _codex_button_rect := Rect2()


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

## 由 `gameplay/battle/battle.gd` 在 `add_child()` **之前**调用。
##
## `camera` 是战斗场景那台 `Camera2D`（本类直接改它的 `position`，
## 这样"正式开始之后镜头在哪"与"演出结束时镜头在哪"天然是同一个值）。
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
		_camera.position = house_position()
		_camera.make_current()
	_phase = PHASE_INTRO
	_elapsed_cs = 0
	# 无头（`--headless`）下没有鼠标、也没有人看：直接跳到选卡阶段。
	# 传 `-- --wait-intro` 可以强制把演出播完（用来验证它本身，理由同 `ready_set_plant.gd`）。
	if DisplayServer.get_name() == "headless" and not _arg_present("--wait-intro"):
		_finish_intro()
	else:
		_apply_camera(0.0)
		_set_lineup_alpha(0.0)
		_set_text_alpha(0.0)


func _build_screen_layers() -> void:
	# ⚠ 三层都是 `MOUSE_FILTER_IGNORE`：本类自己处理鼠标（在 `_unhandled_input()` 里），
	#   这样"简介框上的图鉴按钮"与"名单上的悬停"不会互相抢事件
	#   （简介框会画在僵尸旁边，两者天然重叠）。
	_text_layer = _make_layer("LevelIntroText")
	_text_layer.draw.connect(_draw_intro_text)
	_box_layer = _make_layer("LevelIntroBox")
	_box_layer.draw.connect(_draw_info_box)
	_hint_layer = _make_layer("LevelIntroHint")
	_hint_layer.draw.connect(_draw_hint)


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
	# 名单 -> "逐只"的列表（`count` = 这一种展示几个）
	var entries: Array = []
	for item in _level.resolved_zombie_roster():
		var zombie: Resource = item.get("zombie")
		if zombie == null:
			continue
		for _i in maxi(1, int(item.get("count", 1))):
			entries.append(zombie)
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


# ---------------------------------------------------------------------------
# 几何（全是纯函数，自测可以直接算）
# ---------------------------------------------------------------------------

## 网格（草坪）的像素矩形
func lawn_rect() -> Rect2:
	if _grid_manager == null or _grid_manager.grid == null:
		return Rect2()
	return Rect2(_grid_manager.grid.origin, _grid_manager.grid.pixel_size())


## 庭院外框（含房屋、小推车通道与右侧出怪区）—— 与摄像机"正式机位"用的是同一个定义
func yard_rect() -> Rect2:
	return GameConstants.yard_rect_for(lawn_rect())


## **正式开始游戏时的机位**（= 庭院中心；`Battle._apply_layout()` 也是这么算的）
func gameplay_position() -> Vector2:
	return yard_rect().get_center()


## **演出一开始给房子那个机位**。
##
## 业主："镜头先给到草坪的中间偏左一点的位置（展示玩家的房子和战斗场地）"。
## 房子在庭院最左边那条（`GameConstants.HOUSE_VISIBLE_WIDTH` 宽，还要往左出血），
## 因此取"房屋可见部分的中心再往右偏一点"：房子完整地出现在画面左侧、
## 草坪占住画面中部与右侧。
func house_position() -> Vector2:
	var lawn := lawn_rect()
	var house_center_x := lawn.position.x - float(GameConstants.MOWER_LANE_WIDTH) \
		- float(GameConstants.HOUSE_VISIBLE_WIDTH) * 0.5
	return Vector2(house_center_x + 14.0, gameplay_position().y)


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


## 名单的横向可用范围：**草坪右边缘之外**（小推车通道与草坪本身要让给玩法）。
## 让开半格是为了"僵尸的前缘不会压到草坪上刚种下的植物"。
func _lineup_x_left() -> float:
	return lawn_rect().end.x + float(GameConstants.CELL_SIZE) * 0.5


## 名单的横向右边界：**可见虚拟范围的右边缘**（再远就出屏了）。
##
## ⚠ 这里刻意**不读** `_camera.position`：`lineup_position()` 要从这个右边界算镜头该在哪，
##   而镜头位置又决定了可见范围 —— 那是一个**反馈环**（第 42 轮实测：镜头被自己越拽越左，
##   最后名单被挤到草坪里、还跑出了屏幕）。因此一律以"正式机位"为基准算。
func _lineup_x_right() -> float:
	if get_viewport() == null:
		return _lineup_x_left() + float(GameConstants.FOG_WIDTH)
	var visible := get_viewport().get_visible_rect()
	return maxf(_lineup_x_left() + 8.0, gameplay_position().x + visible.size.x * 0.5 - 4.0)


## **"靠近出怪区那一侧"的机位**：让整个名单都落在屏幕里。
##
## 算式（纯几何，与当前镜头无关）：名单的可用范围是
## `[草坪右缘 + 半格, 画面右缘]`，把它的**中心**对准画面正中；再夹取，保证
##   ① 不比"正式机位"更靠左（否则草坪会被推出画面）；
##   ② 不比"正式机位"多走半个可见宽度以上（否则房子与小推车全没了）。
func lineup_position() -> Vector2:
	var base := gameplay_position()
	if get_viewport() == null:
		return base
	var visible := get_viewport().get_visible_rect().size
	var span := maxf(0.0, _lineup_x_right() - _lineup_x_left())
	# 名单里最宽的那只（决定右边要留多少）
	var widest := 1.0
	for item in _lineup:
		widest = maxf(widest, float((item["size"] as Vector2).x))
	# 希望：名单整体（含最右边那一只的一半身宽）居中在画面里
	var lineup_center := _lineup_x_left() + span * 0.5
	var wanted_x := lineup_center - visible.x * 0.5 + widest * 0.5 + 6.0
	var min_x := base.x
	var max_x: float = base.x + maxf(24.0, visible.x * 0.5 - float(GameConstants.FOG_WIDTH))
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
		# 最低那一只不能跑到画面下边缘之外（也不让最高的跑出上边缘）
		var lowest: float = bottom + widest * 0.5
		var over: float = lowest - (base.y + visible.y * 0.5 - 4.0)
		if over > 0.0:
			wanted_y = base.y - over
		var highest: float = top - widest * 0.5
		var over_top: float = (base.y - visible.y * 0.5 + 4.0) - highest
		if over_top > 0.0:
			wanted_y = base.y + over_top
	return Vector2(x, wanted_y)


## 名单的第 `index` 只现在该在屏幕上的哪个位置（**屏幕 / 虚拟画布坐标**）
func _screen_center_of(item: Dictionary) -> Vector2:
	var center: Vector2 = item["center"]
	if _camera == null or get_viewport() == null:
		return center
	var visible := get_viewport().get_visible_rect()
	return center - _camera.position + (visible.position + visible.size * 0.5)


# ---------------------------------------------------------------------------
# 每个物理步：推进时间轴与镜头
# ---------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not _started or _phase == PHASE_DONE:
		set_physics_process(false)
		return
	if _paused:
		return
	if _phase == PHASE_SELECT:
		_drive_camera()
		return
	_elapsed_cs += 1
	var state := timeline_at(_elapsed_cs)
	_phase = int(state["phase"])
	_apply_camera(float(state["pan_t"]))
	_set_lineup_alpha(float(state["lineup_alpha"]))
	_set_text_alpha(float(state["text_alpha"]))
	if _phase == PHASE_LINEUP:
		_enter_select()


## 演出阶段：`t` = 0 在房子那一侧，1 在出怪区那一侧（带缓动）
func _apply_camera(t: float) -> void:
	if _camera == null:
		return
	_camera.position = house_position().lerp(lineup_position(), _ease(t))


## 选卡阶段：镜头在"出怪区那一侧"与"正式机位"之间**平滑**过渡。
##
## 业主第 42 轮的要求是"再点一次，镜头回到之前的位置" —— 因此这里不是瞬移，
## 而是每物理步走一小格（按**固定步长**而不是"每步走剩余距离的百分之几"：
## 后者永远到不了终点，而且实测会让镜头在几百帧里缓慢漂移）。
func _drive_camera() -> void:
	if _camera == null:
		return
	_lawn_t = move_toward(_lawn_t, 1.0, LAWN_PAN_STEP)
	_camera.position = lineup_position().lerp(gameplay_position(), _ease(_lawn_t))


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
# 阶段切换
# ---------------------------------------------------------------------------

## 演出播完了 -> 进选卡阶段
func _enter_select() -> void:
	# ⚠ 先把僵尸简介框收掉：它属于"名单阶段"，进选卡界面之后还挂在屏幕上
	#   就会压住卡牌（第 42 轮的离屏渲染探针当场抓到过）。
	_clear_info_box()
	if _phase == PHASE_SELECT:
		return
	_phase = PHASE_SELECT
	_set_text_alpha(0.0)
	_set_lineup_alpha(1.0)
	_lawn_t = 0.0
	_apply_camera(1.0)
	_build_panel()
	if _panel != null:
		_panel.apply_last_choice(_initial_choice())
		_panel.set_alpha(1.0)
	_build_pause_button()
	_drive_camera()


## 收掉僵尸简介框（钉住的与悬停的一起清，并让画布重画一次）
func _clear_info_box() -> void:
	_pinned_index = -1
	_hover_index = -1
	_codex_button_rect = Rect2()
	if _box_layer != null:
		_box_layer.queue_redraw()


## 跳过整段演出（无头 / 玩家点击屏幕）
func _finish_intro() -> void:
	_elapsed_cs = total_cs()
	_set_text_alpha(0.0)
	_set_lineup_alpha(1.0)
	_enter_select()


## 这一局开局的选卡：按"上一次的选卡"或"留空"决定（业主第 42 轮的规则）。
##
## ── 规则（唯一实现；`ui/seed_select_panel.gd` 不认识存档）────────
##   1. 设置里关掉了"自动重复上一次的选卡" -> **留空**（业主："那么系统每次都留空"）；
##   2. 否则读玩家档案里的上次选卡（**只取 id**），由面板按"这一关有没有这株植物"过滤；
##   3. 面板的"重选上次"按钮走的是同一个入口，因此两条路的结果必然一致。
func _initial_choice() -> Dictionary:
	var profile = _profile()
	if profile == null or not GameSettings.repeat_last_seed_selection:
		return {}
	return _last_choice_of(profile)


## 玩家档案里存的"上一次选卡"（两个分组各一份 id 名单）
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


func _build_panel() -> void:
	if _screen_ui == null or _level == null:
		return
	# ⚠ 顺序：`setup()` 必须在 `add_child()` 之前（它会按类型分组、算"要不要玩家挑"）
	_panel = SeedSelectPanel.new()
	_panel.name = "SeedSelectPanel"
	_panel.setup(_screen_ui, _level.available_plants, _slots)
	_panel.action_requested.connect(_on_panel_action)
	# ⚠ 最后接 `lineup_confirmed`：它的回调会把本类拆掉，接早了会在建完之后立刻触发
	_screen_ui.add_child(_panel)
	_panel.lineup_confirmed.connect(_on_lineup_confirmed)


## 演出期间那个"暂停"按钮（业主："整个画面的所有按钮（暂停按钮和查看草坪按钮除外）
## 全部也暂时消失"）。
##
## ⚠ 它画在**选卡面板让出来的那块矩形**上（`header_button_rects()["pause"]`），
##   因此两个按钮不会叠在一起；而"查看草坪"时选卡面板整个收起来，
##   这个按钮仍然留着（正是业主的要求）。
func _build_pause_button() -> void:
	if _screen_ui == null:
		return
	_pause_button = Control.new()
	_pause_button.name = "IntroHeaderButtons"
	_pause_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_button.z_index = 25
	_pause_button.draw.connect(_draw_header_buttons)
	_screen_ui.add_child(_pause_button)


## 标题栏那两个"演出期间也要留着"的按钮：暂停 + 查看草坪。
##
## 位置取自选卡面板（`header_button_rects()` / `lawn_button_rect()`），
## 因此面板收起来（查看草坪）之后，玩家仍然点得到"查看草坪"把它叫回来。
func _draw_header_buttons() -> void:
	if _pause_button == null or _panel == null:
		return
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var rects: Dictionary = _panel.header_button_rects()
	var pause_rect: Rect2 = rects["pause"]
	# 面板收起时，"查看草坪"那个按钮要挪到暂停按钮左边一点（否则它跟着面板一起消失）
	var lawn_rect: Rect2 = _panel.lawn_button_rect()
	if _panel.is_collapsed():
		lawn_rect = Rect2(Vector2(pause_rect.position.x - 4.0 * k - lawn_rect.size.x,
			pause_rect.position.y), lawn_rect.size)
	for entry in [[pause_rect, "ui.seedselect.pause"], [lawn_rect, "ui.seedselect.lawn"]]:
		var rect: Rect2 = entry[0]
		_pause_button.draw_rect(rect, Color(0.03, 0.05, 0.03, 1.0), true)
		_pause_button.draw_rect(rect.grow(-1.0 * k), Color(0.24, 0.27, 0.31, 1.0), true)
		TextDraw.draw_centered_in(_pause_button, font, tr(String(entry[1])), rect,
			_font_size(SeedSelectPanel.TAB_FONT_SIZE), Color(1, 1, 1, 1))


# ---------------------------------------------------------------------------
# 玩法冻结与战斗界面的隐藏 / 恢复
# ---------------------------------------------------------------------------

## **演出期间玩法完全冻结**（`Battle` 每个物理步问一次它）。
##
## ⚠ 这也是"阳光不会在演出期间偷偷涨"、"波次不会在选卡时开打"的唯一闸门 ——
##   挂在**唯一**的推进入口（`Battle._tick_cs()`）上，因此不可能有哪条路径绕过去。
func is_active() -> bool:
	return _phase != PHASE_DONE


## 演出期间该显示哪些战斗界面（业主列的"全部暂时消失"）。
##
## ⚠ 只藏"玩法 HUD"：**游戏流程界面（暂停 / 失败 / 通关）不藏** ——
##   藏了就没法暂停了；右上角那三个按钮里也只留暂停（见 `SpeedControls.set_compact()`）。
##
## ⚠ **`debug_overlay` 不在这里藏**：调试叠层是 `Battle._build_nodes()` 的**最后一个**
##   节点（在本类 `start()` 之后才建），那时 `_battle.debug_overlay` 还是 null。
##   它由 `finish_setup()` 负责 —— 这是"建立顺序"这条约束的又一个具体后果。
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
	# 右上角：演出期间只留"暂停"（业主："整个画面的所有按钮（暂停按钮和查看草坪按钮除外）
	# 全部也暂时消失"）
	if _battle.speed_controls != null \
			and _battle.speed_controls.has_method("set_compact"):
		_battle.speed_controls.set_compact(true)
	# 手里拿着的东西先放下：演出期间点草坪不该种下任何东西
	if _battle.hand != null:
		_battle.hand.clear()


## **`Battle._build_nodes()` 全部结束之后**再由 Battle 调一次（见文件头的"建立顺序"）。
##
## 到这一刻，`Battle` 上的引用才是齐的 —— 主要是**调试叠层**（它是最后建的那个节点）。
## 它也要藏：右下角那一大片读数属于"调试用品"，玩家不该在开场看到它，
## 而且它会整个盖住僵尸名单与简介框（第 42 轮的离屏渲染探针里看得非常清楚）。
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
##
## ⚠ 恢复时**同样不能**用 `is CanvasItem` 判（调试叠层是 `CanvasLayer`，
##   见 `finish_setup()`）：直接写 `visible` 属性，两种节点都对。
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
# 鼠标：悬停 / 单击僵尸、简介框上的图鉴按钮、点屏幕跳过演出、暂停按钮
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not _started or _phase == PHASE_DONE:
		return
	# 暂停 / 失败 / 通关界面开着时**一切都不接**（包括"点屏幕跳过演出"）
	if _battle != null and _battle.game_flow_ui != null and _battle.game_flow_ui.is_blocking():
		return
	if event is InputEventMouseMotion:
		if _phase == PHASE_LINEUP:
			_update_hover((event as InputEventMouseMotion).position)
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
		return
	var point := mouse.position
	# 1) 演出期间点屏幕任意位置 = 跳过整段演出（与 READY/SET/PLANT 的跳过同一套习惯）
	if _phase == PHASE_INTRO:
		_finish_intro()
		return
	# 2) 简介框上的"跳转到图鉴"（它在最上层，优先判）
	if _pinned_index >= 0 and _codex_button_rect.has_point(point):
		_request_codex()
		return
	# 3) 常驻的"暂停 / 查看草坪"按钮
	if _header_button_at(point) != &"":
		match _header_button_at(point):
			SeedSelectPanel.ACTION_PAUSE:
				if _battle != null and _battle.has_method("toggle_pause"):
					_battle.toggle_pause()
			SeedSelectPanel.ACTION_VIEW_LAWN:
				_toggle_lawn_view()
		return
	# 4) 名单上的僵尸：单击 = 钉住 / 取消钉住它的简介框
	if _phase == PHASE_LINEUP:
		var index := _zombie_at(point)
		if index >= 0:
			_pinned_index = -1 if _pinned_index == index else index
			_hover_index = index
			queue_redraw()
			return
		if _pinned_index >= 0:
			# 点在空处：收掉钉住的框（与"点不合法位置取消选中"同一套习惯）
			_pinned_index = -1
			queue_redraw()


## 点在了哪个常驻按钮上（`&""` = 都不是）
func _header_button_at(point: Vector2) -> StringName:
	if _pause_button == null or _panel == null:
		return &""
	if _pause_button_rect().has_point(point):
		return SeedSelectPanel.ACTION_PAUSE
	if _lawn_toggle_rect().has_point(point):
		return SeedSelectPanel.ACTION_VIEW_LAWN
	return &""


func _pause_button_rect() -> Rect2:
	if _panel == null:
		return Rect2()
	var rects: Dictionary = _panel.header_button_rects()
	return rects["pause"]


func _lawn_toggle_rect() -> Rect2:
	if _panel == null:
		return Rect2()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var rect: Rect2 = _panel.lawn_button_rect()
	if _panel.is_collapsed():
		var pause := _pause_button_rect()
		return Rect2(Vector2(pause.position.x - 4.0 * k - rect.size.x, pause.position.y),
			rect.size)
	return rect


## 鼠标停在哪一只僵尸上（没有则 -1）。只用**碰撞箱**判，不用字形。
func _zombie_at(screen_point: Vector2) -> int:
	for index in _lineup.size():
		var item: Dictionary = _lineup[index]
		var center := _screen_center_of(item)
		var size: Vector2 = item["size"]
		if Rect2(center - size * 0.5, size).grow(3.0).has_point(screen_point):
			return index
	return -1


func _update_hover(screen_point: Vector2) -> void:
	var index := _zombie_at(screen_point)
	if index == _hover_index:
		return
	_hover_index = index
	if _box_layer != null:
		_box_layer.queue_redraw()


## 现在该显示哪一只的简介框（钉住的优先，其次是悬停的；都没有则 -1）
func info_index() -> int:
	if _pinned_index >= 0:
		return _pinned_index
	return _hover_index


# ---------------------------------------------------------------------------
# 绘制：底部台词 / 简介框 / 图鉴占位提示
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
	#     -> 样式走 `of_style`，白字黑描边走这里的两个颜色参数。
	TextDraw.draw_centered_in(_text_layer, font, text, rect, font_size,
		Color(1, 1, 1, 1), maxi(1, int(round(2.0 * k))), Color(0, 0, 0, 1))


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
	# 玩家名字为空时不要出现" 的房子"这种半截文案
	var name_text := _player_name if _player_name != "" else tr("ui.menu.no_profile")
	return template % name_text


func _draw_info_box() -> void:
	if _box_layer == null:
		return
	_codex_button_rect = Rect2()
	var index := info_index()
	if index < 0 or index >= _lineup.size():
		return
	var font_bold := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	var font_regular := Fonts.regular()
	if font_bold == null or font_regular == null:
		return
	var item: Dictionary = _lineup[index]
	var data: Resource = item["data"]
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var title_size := _font_size(INFO_TITLE_FONT)
	var body_size := _font_size(INFO_BODY_FONT)
	var width := INFO_WIDTH * k
	var padding := INFO_PADDING * k
	var title_height := float(TextDraw.line_advance(title_size))
	var body_lines := _wrap(str(data.resolved_description()), font_regular, body_size,
		width - padding * 2.0)
	var body_height := float(TextDraw.line_advance(body_size)) * float(body_lines.size())
	var height := padding * 2.0 + title_height + 3.0 * k + body_height \
		+ INFO_BUTTON_HEIGHT * k + 3.0 * k
	var rect := _info_rect(item, Vector2(width, height), k)
	# 底板 + 描边
	_box_layer.draw_rect(rect, Color(0.03, 0.05, 0.03, 0.98), true)
	_box_layer.draw_rect(rect.grow(-1.0 * k), Color(0.11, 0.14, 0.17, 0.98), true)
	# 标题（僵尸名，**粗体** —— 业主："标题是这个僵尸的名称[bold字重]"）
	var title_rect := Rect2(rect.position + Vector2(padding, padding),
		Vector2(width - padding * 2.0, title_height))
	TextDraw.draw_centered_in(_box_layer, font_bold, tr(data.name_key), title_rect,
		title_size, Color(1, 1, 1, 1))
	# 正文（简介，**常规字重**）
	var y := title_rect.end.y + 3.0 * k
	var advance := float(TextDraw.line_advance(body_size))
	for line in body_lines:
		TextDraw.draw(_box_layer, font_regular, line,
			Vector2(rect.position.x + padding, roundf(y)), body_size,
			Color(0.86, 0.89, 0.87, 1), 0, Color(0, 0, 0, 0))
		y += advance
	# "跳转到图鉴"按钮
	var button := Rect2(
		Vector2(rect.position.x + padding, rect.end.y - padding - INFO_BUTTON_HEIGHT * k),
		Vector2(width - padding * 2.0, INFO_BUTTON_HEIGHT * k))
	_codex_button_rect = button
	_box_layer.draw_rect(button, Color(0.03, 0.05, 0.03, 1), true)
	_box_layer.draw_rect(button.grow(-1.0 * k), Color(0.24, 0.42, 0.62, 1), true)
	TextDraw.draw_centered_in(_box_layer, font_bold, tr("ui.seedselect.codex"), button,
		_font_size(INFO_BUTTON_FONT), Color(1, 1, 1, 1))


## 简介框的位置：**僵尸身旁或身下**，而且**绝不溢出屏幕**
## （业主："在这个僵尸身旁或身下合适的、不溢出屏幕外的位置显示一个小框"）。
##
## 尝试顺序：下方 -> 上方 -> 右侧 -> 左侧；四个方向都放不下时夹进屏幕内。
func _info_rect(item: Dictionary, size: Vector2, k: float) -> Rect2:
	var visible := get_viewport().get_visible_rect()
	var center := _screen_center_of(item)
	var body: Vector2 = item["size"]
	var offset := INFO_OFFSET * k
	var candidates: Array = [
		Vector2(center.x - size.x * 0.5, center.y + body.y * 0.5 + offset),
		Vector2(center.x - size.x * 0.5, center.y - body.y * 0.5 - offset - size.y),
		Vector2(center.x + body.x * 0.5 + offset, center.y - size.y * 0.5),
		Vector2(center.x - body.x * 0.5 - offset - size.x, center.y - size.y * 0.5),
	]
	for candidate in candidates:
		var rect := Rect2(candidate, size)
		if visible.encloses(rect):
			return rect
	var fallback: Vector2 = candidates[0]
	return Rect2(Vector2(
		clampf(fallback.x, visible.position.x + 2.0, visible.end.x - size.x - 2.0),
		clampf(fallback.y, visible.position.y + 2.0, visible.end.y - size.y - 2.0)), size)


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


## 按宽度逐字折行（与 `ui/main_menu.gd` / `ui/seed_select_panel.gd` 同一套做法）
func _wrap(text: String, font: Font, font_size: int, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	for paragraph in TextEscapes.lines(text):
		if paragraph == "":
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


# ---------------------------------------------------------------------------
# 选卡界面发来的消息
# ---------------------------------------------------------------------------

func _on_panel_action(action: StringName) -> void:
	match action:
		SeedSelectPanel.ACTION_VIEW_LAWN:
			_toggle_lawn_view()
		SeedSelectPanel.ACTION_CODEX:
			_request_codex()
		SeedSelectPanel.ACTION_PAUSE:
			if _battle != null and _battle.has_method("toggle_pause"):
				_battle.toggle_pause()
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
## 再点一次复原（业主第 42 轮的原话，见文件头）。
func _toggle_lawn_view() -> void:
	if _panel == null:
		return
	_panel.set_collapsed(not _panel.is_collapsed())
	if _pause_button != null:
		_pause_button.queue_redraw()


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
	for node in [_text_layer, _box_layer, _hint_layer, _pause_button, _panel,
			_lineup_layer]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_text_layer = null
	_box_layer = null
	_hint_layer = null
	_pause_button = null
	_panel = null
	_lineup_layer = null
	_lineup.clear()
	_hover_index = -1
	_pinned_index = -1


## 由战斗层在暂停 / 恢复时调用（暂停期间时间轴不推进）
func set_paused(value: bool) -> void:
	_paused = value


## 选卡界面（自测用；没有则 null）
func panel():
	return _panel


## **现在是不是"等玩家选卡"**（自测与调用方用）。
##
## ⚠ 它是 `Battle.prebattle_active()` 之外**另一件事**：那个回答"演出还在不在"，
##   这个回答"选卡界面是不是正等着玩家"（`PHASE_SELECT`）。
func is_selecting() -> bool:
	return _phase == PHASE_SELECT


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
	return "level intro phase=%s elapsed=%d lineup=%d hover=%d pinned=%d panel=%s" % [
		phase_name(), _elapsed_cs, _lineup.size(), _hover_index, _pinned_index,
		"none" if _panel == null else "built"]


func _arg_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)
