extends Node2D

## 草坪网格的运行时管理者。
##
## 职责：
##   1. 持有 Grid（坐标换算）与"哪些格子被占用"的状态；
##   2. 向外提供查询与占用的接口；
##   3. 调试模式下把占用状态画出来。
##
## 明确不做的事：
##   - 不生成植物或僵尸（那是后续任务）
##   - 不处理鼠标输入与种植规则（那是后续任务）
##   - 不知道阳光、波次、融合的存在
##
## 占用状态存放在以地格坐标 Vector2i(x, y) 为键的字典里。
##
## ── ⚠ 第 28 轮：值从"一个实体"变成"一个实体**数组**"────────────
##   业主第 28 轮要做南瓜头（外壳植物，可以和别的植物种在同一格）：
##   *"同一个格子理论上最多可以种植 4 个植物"*（每层一株，见 `core/plant_layers.gd`）。
##   于是这一格必须能存**多株**，读的一侧统一走 `occupants()`。
##
##   兼容：`get_occupant()` 仍然返回"一个"（最先放进去的那株），
##   `is_occupied()` / `is_free()` 的语义不变（"有没有"），
##   `free_cell()` 仍然能把整格清空（返回最后放进去的那株）。
##
## 地格坐标的约定：左上角是 (0,0)，x 是"列"向右增加，y 是"行"向下增加（见 core/grid.gd）。
## 之所以不用二维数组：字典天然支持任意行数/列数，不需要"先建满再填"，也不怕越界。
##
## 实现约定：不使用 class_name，一律通过
##   const GridManager = preload("res://gameplay/battle/grid_manager.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")
const Grid = preload("res://core/grid.gd")
## 同一格多株植物"谁画在上面"的规则（第 30 轮）定义在它里面，见 `_refresh_display_stack()`
const PlantLayers = preload("res://core/plant_layers.gd")

## 占用格子的调试显示颜色
## 占用格子的调试显示颜色。用高亮青色，容易被看见（调试用，不是美术）。
const COLOR_OCCUPIED := Color(0.35, 1.0, 1.0, 0.85)
## **叶绿素时间里那一格的底色**（第 56 轮新增；业主：*"该植物所在格子的背景底色
## （通常是青色）变为亮白色。"*）。
##
## ⚠ 它是"格子的底色"，**不是**植物本体的颜色 —— 植物的占位图形与文字
## 在叶绿素时间里保持原本的颜色（见 `gameplay/entities/plant.gd` 的
## `_wanted_visual_color()` / `_wanted_text_color()`，第 50 轮那一版已按业主要求注释掉）。
## 透明度沿用 `COLOR_OCCUPIED`，两者只是"同一块底色的两种状态"。
const COLOR_OCCUPIED_PLANT_FOOD := Color(1.0, 1.0, 1.0, 0.85)

## 草坪**位置或尺寸**变了（换关卡、或运行期切换基准分辨率）。
##
## 为什么需要这个信号：贴在格子上的实体（植物等）自己的 `position` 不会自动跟着变。
## 第 15 轮实测过：4 倍下正常、切到 3 倍后植物与草坪错位——根因就是**网格平移了、
## 而植物还停在旧坐标**。所以凡是"按格位摆放"的实体，都要在收到本信号后重新对齐。
signal layout_changed

var grid = Grid.new()

var _occupants: Dictionary = {}
var _show_debug: bool = false


## 由 Battle 在运行时调用。**行列数**（不是地格坐标）来自外部，因此支持不同地图尺寸。
## 注意参数顺序是"行 × 列"，与地格坐标 (x, y) 的书写顺序相反。
##
## 第 15 轮修正：**不再无条件清空占用表**。
## 运行期切换基准分辨率时网格只是整体平移，若在这里清空，场上的植物就"从网格里消失"了
## （实测：切换后同一格可以再种一株，且将来的僵尸啃食会找不到目标）。
## 现在的规则是：**仍然合法的格位保留占用，越界（例如关卡变小）的格位被丢弃**。
## 注意：丢弃越界占用时，那些实体并不会被自动删除——将来做"换关卡"（F 阶段）时
## 需要一个明确的"清场"流程，这里只保证网格自身不会留下非法键。
func configure(rows: int, cols: int, origin: Vector2) -> void:
	grid.configure(rows, cols, origin)
	var stale: Array = []
	for key in _occupants.keys():
		var cell: Vector2i = key
		if not grid.is_valid_cell(cell.x, cell.y):
			stale.append(key)
	for key in stale:
		_occupants.erase(key)
	queue_redraw()
	layout_changed.emit()


func set_debug_visible(enabled: bool) -> void:
	_show_debug = enabled
	queue_redraw()


# ---------------------------------------------------------------------------
# 占用查询
# ---------------------------------------------------------------------------

func is_free(x: int, y: int) -> bool:
	return grid.is_valid_cell(x, y) and occupants(x, y).is_empty()


func is_occupied(x: int, y: int) -> bool:
	return not occupants(x, y).is_empty()


## 占用某格（**追加**一株；第 28 轮起一格可以放多株）。
##
## 返回 false 只有一种情形：格位非法。**"已经被占用"不再是失败** ——
## "这一株能不能放进这一格"是玩法规则，由 `Planting.cell_accepts()` 判断
## （判据是"这一层空着吗"，见 `core/plant_layers.gd`）。
func occupy(x: int, y: int, entity: Node = null) -> bool:
	if not grid.is_valid_cell(x, y):
		return false
	var key := Vector2i(x, y)
	var list: Array = _occupants.get(key, [])
	if entity != null and list.has(entity):
		return true          # 已经在里面了：重复调用是幂等的
	list.append(entity)
	_occupants[key] = list
	_refresh_display_stack(list)
	queue_redraw()
	return true


## **移除指定的那一株**（第 28 轮新增：同格多株时必须能只删掉其中一株）。
## 返回是否真的删掉了。
func remove_occupant(x: int, y: int, entity: Node) -> bool:
	var key := Vector2i(x, y)
	if not _occupants.has(key):
		return false
	var list: Array = _occupants[key]
	var index := list.find(entity)
	if index < 0:
		return false
	list.remove_at(index)
	if list.is_empty():
		_occupants.erase(key)
	else:
		_occupants[key] = list
		# 少了一株之后，剩下几株的种植顺序序号要重新数（同层里"谁是最后一个种下的"
		# 可能变了），因此整格重算一次。
		_refresh_display_stack(list)
	queue_redraw()
	return true


## **重算这一格里"谁画在上面"**（第 30 轮新增）。
##
## ── 为什么需要它 ────────────────────────────────────────────
##   第 28 轮实现了"同一格可以有多株植物"，但**显示顺序**当时没管：几株植物都是
##   植物层的直接子节点、`z_index` 全是 0，于是绘制顺序 = 节点顺序 = **谁后种谁在上**
##   —— 与啃食优先级毫无关系。业主第 30 轮实测到这一点：
##   *"如果先种南瓜头、再种一个植物，那么后者会看上去显示在南瓜头的上层。"*
##   要求改成：**先被啃的画在最上层；同一层里后种的画在最上层**。
##
## ── 为什么落在这里 ──────────────────────────────────────────
##   规则本身在 `core/plant_layers.gd`（`display_rank()`），而"这一格现在有哪些株、
##   按什么顺序种的"只有本文件知道（`_occupants` 的数组顺序 = 种植顺序）。
##   于是：**占位表一变就重算一次**（`occupy()` / `remove_occupant()`），
##   调用方（种植流程、调试直接生成）都不需要知道"显示顺序"这回事 ——
##   两条种植路径都经过 `occupy()`，因此不可能有人漏调。
##
## ⚠ 参数就是**本文件维护的那个数组**（顺序 = 种植顺序）。也可以传 `occupants()` 的
##   副本（顺序相同），但直接传它更直白、也少一次数组分配；顺序**必须**是种植顺序，
##   因为"同层里后种的在上"这个键完全依赖它。
func _refresh_display_stack(list: Array) -> void:
	PlantLayers.apply_display_stack(list)


## 释放某格（**清空整格**）。返回最后放进去的那一个（没有则返回 null）。
##
## ⚠ 只想删掉同格里的某一株时请用 `remove_occupant()` —— 本函数的语义是
##   "这一格整个不要了"（清场 / 换关卡）。
func free_cell(x: int, y: int) -> Node:
	var key := Vector2i(x, y)
	if not _occupants.has(key):
		return null
	var list: Array = _occupants[key]
	var last: Node = list[list.size() - 1] if list.size() > 0 else null
	_occupants.erase(key)
	queue_redraw()
	return last


## 某一格上**最先放进去**的那一株（兼容接口）。
##
## ⚠ 一格有多株时它只回答"其中一株"；**要知道全部请用 `occupants()`**，
##   要"僵尸先啃谁"请用 `Zombie._pick_bite_target()` / `core/plant_layers.gd`。
func get_occupant(x: int, y: int) -> Node:
	var list: Array = _occupants.get(Vector2i(x, y), [])
	return list[0] if list.size() > 0 else null


## 某一格上的**全部**占位实体（第 27 轮新增，第 28 轮起真的会有多个）。
##
## 读的一侧**一律用它**：第 28 轮把占用表改成"一格一个数组"时，
## 正是只有本文件要改，调用方（僵尸挑啃食目标、血条叠、种植规则）一行都没动。
func occupants(x: int, y: int) -> Array[Node]:
	var result: Array[Node] = []
	for entity in _occupants.get(Vector2i(x, y), []):
		if entity is Node:
			result.append(entity)
	return result


## 某一格上有几个占位实体（调试 / 自测用）
func occupant_count(x: int, y: int) -> int:
	return occupants(x, y).size()


func occupied_count() -> int:
	return _occupants.size()


# ---------------------------------------------------------------------------
# 绘制（仅调试）
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not _show_debug:
		return
	var cell := float(GameConstants.CELL_SIZE)
	for key in _occupants.keys():
		var cell_xy: Vector2i = key
		var top_left: Vector2 = grid.cell_to_world(cell_xy.x, cell_xy.y)
		# 第 56 轮：这一格里有植物正在叶绿素时间里时，底色改成**亮白色**
		# （业主：*"该植物所在格子的背景底色（通常是青色）变为亮白色。"*）。
		# ⚠ 一格可以有多株植物（分层），只要**有一株**在叶绿素时间就整格变白 ——
		#   底色是"格子"的属性，不是"某一株"的属性。
		draw_rect(Rect2(top_left, Vector2(cell, cell)),
			COLOR_OCCUPIED_PLANT_FOOD if _cell_in_plant_food(cell_xy) else COLOR_OCCUPIED)


## **这一格是否有植物正处于叶绿素时间**（第 56 轮）。
##
## 判据问植物自己（`is_plant_food_active()`，由 `core/entity_condition.gd` 的状态表给出），
## 因此"叶绿素时间"这条规则**只有一份实现**；网格只负责"这一格要不要画成白色"。
## 用 `has_method` 探测，于是将来格子里出现别的东西（墓碑、花盆……）也天然安全。
func _cell_in_plant_food(cell_xy: Vector2i) -> bool:
	for occupant in occupants(cell_xy.x, cell_xy.y):
		if occupant.has_method("is_plant_food_active") and occupant.is_plant_food_active():
			return true
	return false
