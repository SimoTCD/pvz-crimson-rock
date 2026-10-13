extends Node2D

## **小推车（lawn mower）**（第 31 轮新增，路线图 E4 / 7 节）。
##
## ── 业主第 31 轮的规格（原文要点）────────────────────────────
##   * 位置：**画面左侧的割草机区域（现在的灰色区域）**，一个割草机，面积**暂时和普通植物一样**；
##   * **三个模式**：待机（绿 `#55ddaa`）/ 警戒（橘黄 `#f0b818`）/ 启动（红 `#f42004`）；
##   * **割草机区域对僵尸可通行、无阻挡**；**房屋区域不可通行、构成阻挡**；
##   * 开局：待机模式，位于该区域**正中间**（⚠ 不一定是中间那一行 —— 6 行地图时
##     它在第 3 行与第 4 行的**中间**，所以纵向位置由"行数的一半"算，不是"某一行"）；
##   * **只要有僵尸在最左的 3 竖列范围内**，就进入警戒模式；
##   * 警戒模式下**实时**找"离房屋最近的僵尸"，实时**极快且平滑**地移动到那一行，
##     但**不移出割草机区域、也不启动**；
##   * 那些僵尸被消灭后（最左 3 列没有僵尸）-> 解除警戒，**极快回到正中间**待机；
##   * **有僵尸走进割草机区域 -> 无论什么模式都立即触发**：变启动模式、极快移到
##     第一个进入区域的僵尸那一行，然后**快速沿这一行从左向右**移动，
##     直到**移出屏幕并消失**，**直接杀死**沿途碰到的所有僵尸（不是造成伤害）；
##   * **一经使用不再恢复**（每关只有一个；"以后可能解锁恢复手段"—— 因此
##     `_used` 之外不写死任何"永远不能再用"的东西，`reset()` 就是那个接口）。
##
## ── 它怎么"直接杀死"僵尸 ────────────────────────────────────
##   压过去时调用僵尸的 `kill()`（走 `Zombie._die()`：发 `died` -> 管理器摘掉它
##   -> 波次系统也把本波名单里的它去掉）。**不造成伤害、不走抗性/防具**，
##   因此"无敌"这类状态也拦不住它（业主的措辞是"直接杀死"）。
##
## ── 坐标约定 ────────────────────────────────────────────────
##   小推车区域的横向范围 = `[草坪左边缘 - 通道宽, 草坪左边缘]`（见 `_lane_rect()`），
##   纵向 = 整条草坪的高度。它**不是网格的一部分**（`Grid` 只管草坪），
##   因此本类直接按像素算，不去占用任何格子。
##
## 实现约定：不使用 class_name，一律通过
##   const LawnMower = preload("res://gameplay/entities/lawn_mower.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")
const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Fonts = preload("res://core/fonts.gd")

## 模式（业主指定的三个）
const MODE_IDLE := 0        ## 待机：绿
const MODE_ALERT := 1       ## 警戒：橘黄
const MODE_RUNNING := 2     ## 启动：红

## ⭐ 三个模式的**颜色常量**（业主亲自指定；想换色只改这三行）
const COLOR_IDLE := Color("#55ddaa")
const COLOR_ALERT := Color("#f0b818")
const COLOR_RUNNING := Color("#f42004")

## 占位外观尺寸：**暂时和普通植物一样**（业主："面积暂时可以就和普通的植物一样"）
const BODY_SIZE := Vector2(28, 28)

## ── 移动（"极快且平滑"）────────────────────────────────────
##
## 用**指数趋近**（每帧按比例靠近目标）而不是匀速或线性插值：
##   * 匀速会有明显的"起步/刹车"；
##   * 线性插值（固定步长）会在接近时抖动；
##   * 指数趋近天然是"越快越接近、永远平滑"，而且**与帧率无关**（用 dt 的指数）。
##
## `CHASE_RATE_PER_CS` 是"每厘秒把剩余距离缩小到原来的几成"。
## 0.22 意味着约 3 厘秒就走过 90% 的距离 —— 观感上就是"唰"地一下到位。
const CHASE_RATE_PER_CS := 0.22
## 小于这个距离就直接吸附（避免无限逼近留下亚像素抖动）
const SNAP_EPSILON_PX := 0.35

## ── 启动之后的冲刺 ──────────────────────────────────────────
## 冲刺速度（虚拟像素 / 厘秒）。业主："快速地沿着这一行从左向右移动"。
## 3.0 px/cs 走完 480 像素只要 160 厘秒（1.6 秒），够快但不至于看不见。
const DASH_SPEED_PX_PER_CS := 3.0
## 判定"沿途碰到"时，僵尸与车中心的纵向距离上限（虚拟像素）。
## 用"半个格子"作为容差：同一行必然命中，相邻行不会误伤。
const HIT_ROW_TOLERANCE_PX := 16.0

signal mode_changed(mode: int)
## 压死了一只僵尸（参数：僵尸节点）
signal zombie_crushed(zombie)
## 冲出了屏幕，小推车消失（本关不再有它）
signal exited()

## 当前模式
var mode: int = MODE_IDLE
## 是否已经被用掉（用掉之后本关不再有它）
var used: bool = false

var _visual = null
## 本关的草坪行数（由 `setup()` 传入；决定"正中间"的纵向位置）
var _rows: int = GameConstants.LAWN_ROWS_DEFAULT
var _grid = null
## 目标纵向位置（实时趋近）
var _target_y: float = 0.0
## 冲刺时的横向速度（> 0 = 向右）
var _dash_vx: float = 0.0
## 是否已经出屏（出屏后停止一切逻辑）
var _gone: bool = false


func _ready() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	_visual.configure(PlaceholderVisual.CATEGORY_OTHER, tr("name.mower.lawn_mower"), BODY_SIZE)
	_visual.fill_color = COLOR_IDLE
	# ⚠ 必须真的挂上去 —— 第 31 轮实测：漏了这一句时 `_visual` 存在、属性全对、
	#   `is_visible_in_tree()` 甚至是 true，但**屏幕上什么都没有**
	#   （游离的 Node2D 不属于任何 CanvasItem 子树，`_draw()` 永远不会被调用）。
	#   这种"对象存在但不渲染"的故障极难从读数上看出来。
	add_child(_visual)


## 由 `MowerManager` 在 add_child() **之前**调用。
##
## `grid_host` 提供 `grid.origin` / `grid.rows` / `grid.cell_center()`。
func setup(grid_host) -> void:
	_grid = grid_host
	if _grid != null:
		_rows = maxi(1, _grid.grid.rows)


## **由管理器每步调用**（参数：本步的厘秒数，1 物理步 = 1 厘秒）。
##
## 三件事：① 平滑趋近目标的纵向位置；② 启动模式下向右冲刺 + 压僵尸；
## ③ 出屏之后自毁。
func tick(cs: int, zombies: Array) -> void:
	if _gone:
		return
	if _visual == null:
		# `_ready()` 还没跑（树上还没挂）—— 无事可做
		return
	if used && mode == MODE_RUNNING:
		_advance_dash(cs, zombies)
		return
	# 待机 / 警戒：纵向平滑趋近，横向固定在通道中心
	_approach_target_y(cs)


## 平滑趋近目标纵向位置（指数趋近，见 `CHASE_RATE_PER_CS` 的说明）
func _approach_target_y(cs: int) -> void:
	var current := position.y
	var delta := _target_y - current
	if absf(delta) <= SNAP_EPSILON_PX:
		position.y = _target_y
		return
	# 每厘秒把剩余距离缩小到 (1 - rate)；用 pow 保证与 cs 无关
	var factor := pow(1.0 - CHASE_RATE_PER_CS, float(cs))
	var step := delta * (1.0 - factor)
	if absf(step) >= absf(delta):
		position.y = _target_y
	else:
		position.y = current + step


## 启动模式：向右冲刺，压掉沿途的僵尸，出屏即消失
##
## ── ⚠ 必须**沿路程分段**判定，不能只在终点判一次（第 31 轮自测抓到的真 bug）──
##   冲刺速度是 `DASH_SPEED_PX_PER_CS`（3 px/厘秒），而**一次 `tick(cs)` 可能推进很多厘秒**
##   （自测里就有 `tick(60)` = 180 像素）。如果只在"移动之后"判一次碰撞，
##   车会**直接跳过**它本该压到的僵尸（隧穿）—— 正是第 31 轮自测发现的：
##   `tick(60)` 时压不到，`for i in 60: tick(1)` 时却能压到。
##
##   修法：把这一步的位移**分成若干小段**，每段不超过"半个车宽"，
##   每小段之后都判一次碰撞。这样无论 `cs` 多大都不会漏
##   （也不会重复杀同一只：`kill()` 之后 `is_alive()` 就是 false 了）。
func _advance_dash(cs: int, zombies: Array) -> void:
	# 先把纵向也吸到目标行（启动瞬间可能还在半路上）
	_approach_target_y(cs)
	var remaining := _dash_vx * float(cs)
	var max_step := maxf(1.0, BODY_SIZE.x * 0.5)
	while remaining > 0.0:
		var step := minf(remaining, max_step)
		position.x += step
		remaining -= step
		_crush_overlapping(zombies)
	var screen_right := _screen_right_x()
	if position.x - BODY_SIZE.x * 0.5 > screen_right:
		_exit()


## 压掉与本车纵向距离在容差内的所有僵尸（**直接杀死**，不造成伤害）
func _crush_overlapping(zombies: Array) -> void:
	for zombie in zombies:
		if zombie == null || !is_instance_valid(zombie):
			continue
		if !zombie.is_alive():
			continue
		# 纵向：**同一行**才算压到（容差半格）。
		#
		# ⚠ 第 31 轮修正：原来比较的是"僵尸的像素 y 与本车的像素 y"，
		#   而**僵尸的 `row` 才是它属于哪一行的唯一真相**（`zombie.position.y`
		#   在自测里可能还没被 `_apply_position()` 写过，实测那会让所有僵尸的 y 都是 0
		#   从而一只都压不到）。改成按 row 算那一行的中心、再比像素距离 ——
		#   两个来源一致时结果相同，不一致时以 row 为准（那才是玩法上的"哪一行"）。
		var row_center := _row_center_y(zombie.row)
		if absf(row_center - position.y) > HIT_ROW_TOLERANCE_PX:
			continue
		# 横向：僵尸的碰撞箱与本车的碰撞箱重叠
		var half_self := BODY_SIZE.x * 0.5
		var half_zombie: float = zombie.box_size().x * 0.5
		if absf(zombie.x() - position.x) > half_self + half_zombie:
			continue
		zombie_crushed.emit(zombie)
		zombie.kill()


# ---------------------------------------------------------------------------
# 模式切换（由 MowerManager 调）
# ---------------------------------------------------------------------------

## 回到正中间待机（业主："极快速地回到房屋区域正中间待机"）
func go_idle() -> void:
	if used:
		return
	_set_mode(MODE_IDLE)
	_target_y = _lane_center_y()


## 警戒：移动到"离房屋最近的那只僵尸"所在的行（业主："实时"检测 -> 每步都调）
##
## ⚠ 它**不移出小推车区域也不启动**：横向位置永远在通道中心（`_lane_center_x()`）。
func go_alert(target_row: int) -> void:
	if used:
		return
	_set_mode(MODE_ALERT)
	_target_y = _row_center_y(target_row)


## **启动**（业主："有僵尸走到了割草机区域，那么割草机无论处于什么模式，
## 它都会立即被触发"）。
##
## `row` = **第一个进入小推车区域的那只僵尸**所在的行。
## 返回是否真的启动了（已经被用掉时返回 false）。
func launch(row: int) -> bool:
	if used || _gone:
		return false
	used = true
	_set_mode(MODE_RUNNING)
	_target_y = _row_center_y(row)
	# ⚠ 冲刺前先把纵向**吸附**到目标行：不这样做的话，启动后的头几厘秒
	#   还停在旧高度上，会有"压不到那一行的僵尸"的窗口。
	position.y = _target_y
	_dash_vx = DASH_SPEED_PX_PER_CS
	return true


## 出屏：发信号让管理器把自己摘掉（本关不再有它）
func _exit() -> void:
	if _gone:
		return
	_gone = true
	visible = false
	exited.emit()


func is_gone() -> bool:
	return _gone


## **恢复出厂状态**（供 `MowerManager.reset()` 用：重玩本关时把车放回去）。
##
## 业主："割草机一经使用后就不会恢复（除非玩家后期解锁了别的什么增益，
## 但目前先不做割草机恢复的功能，只是不要写死它）" ——
## 因此"能不能恢复"是**管理器决定要不要调本函数**，而不是本类里的一堆硬判断。
func reset() -> void:
	used = false
	_gone = false
	_dash_vx = 0.0
	visible = true
	_set_mode(MODE_IDLE)
	_target_y = _lane_center_y()
	position = Vector2(_lane_center_x(), _target_y)


# ---------------------------------------------------------------------------
# 位置查询
# ---------------------------------------------------------------------------

## 小推车通道的横向中心
func _lane_center_x() -> float:
	if _grid == null:
		return 0.0
	var origin: Vector2 = _grid.grid.origin
	return origin.x - float(GameConstants.MOWER_LANE_WIDTH) * 0.5


## 整条草坪的**纵向中点**。
##
## ⚠ 这就是业主说的"不一定是中间的一行"：6 行时它是第 3、4 行之间的那条缝，
##   而 5 行时正好是第 3 行（下标 2）的中心。
func _lane_center_y() -> float:
	if _grid == null:
		return 0.0
	var origin: Vector2 = _grid.grid.origin
	var height := float(_grid.grid.rows * GameConstants.CELL_SIZE)
	return origin.y + height * 0.5


## 某一行的纵向中心
func _row_center_y(row: int) -> float:
	if _grid == null:
		return 0.0
	return _grid.grid.cell_center(0, clampi(row, 0, _grid.grid.rows - 1)).y


## 屏幕（可见虚拟范围）的右边缘：冲出它就算"移出屏幕"
func _screen_right_x() -> float:
	var viewport := get_viewport()
	if viewport == null:
		return 100000.0
	return viewport.get_visible_rect().end.x


## 调试读数
func describe() -> String:
	var names := ["idle", "alert", "running"]
	return "mower mode=%s used=%s pos=(%.0f,%.0f) target_y=%.0f gone=%s" % [
		names[clampi(mode, 0, 2)], str(used), position.x, position.y,
		_target_y, str(_gone)]


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

func _set_mode(value: int) -> void:
	if mode == value:
		return
	mode = value
	if _visual != null:
		_visual.fill_color = color_for_mode(mode)
		_visual.queue_redraw()
	mode_changed.emit(mode)


## 模式 -> 颜色（业主指定的三个色值）
static func color_for_mode(value: int) -> Color:
	match value:
		MODE_ALERT:
			return COLOR_ALERT
		MODE_RUNNING:
			return COLOR_RUNNING
		_:
			return COLOR_IDLE
