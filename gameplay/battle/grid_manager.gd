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
## 占用状态存放在以地格坐标 Vector2i(x, y) 为键的字典里，值是该格上的实体引用（可以为 null）。
## 地格坐标的约定：左上角是 (0,0)，x 是"列"向右增加，y 是"行"向下增加（见 core/grid.gd）。
## 之所以不用二维数组：字典天然支持任意行数/列数，不需要"先建满再填"，也不怕越界。
##
## 实现约定：不使用 class_name，一律通过
##   const GridManager = preload("res://gameplay/battle/grid_manager.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")
const Grid = preload("res://core/grid.gd")

## 占用格子的调试显示颜色
## 占用格子的调试显示颜色。用高亮青色，容易被看见（调试用，不是美术）。
const COLOR_OCCUPIED := Color(0.35, 1.0, 1.0, 0.85)

var grid = Grid.new()

var _occupants: Dictionary = {}
var _show_debug: bool = false


## 由 Battle 在运行时调用。**行列数**（不是地格坐标）来自外部，因此支持不同地图尺寸。
## 注意参数顺序是"行 × 列"，与地格坐标 (x, y) 的书写顺序相反。
func configure(rows: int, cols: int, origin: Vector2) -> void:
	grid.configure(rows, cols, origin)
	_occupants.clear()
	queue_redraw()


func set_debug_visible(enabled: bool) -> void:
	_show_debug = enabled
	queue_redraw()


# ---------------------------------------------------------------------------
# 占用查询
# ---------------------------------------------------------------------------

func is_free(x: int, y: int) -> bool:
	return grid.is_valid_cell(x, y) and not _occupants.has(Vector2i(x, y))


func is_occupied(x: int, y: int) -> bool:
	return _occupants.has(Vector2i(x, y))


## 占用某格。返回 false 表示该格非法或已被占用。
func occupy(x: int, y: int, entity: Node = null) -> bool:
	if not grid.is_valid_cell(x, y):
		return false
	var key := Vector2i(x, y)
	if _occupants.has(key):
		return false
	_occupants[key] = entity
	queue_redraw()
	return true


## 释放某格。返回被释放的实体（没有则返回 null）。
func free_cell(x: int, y: int) -> Node:
	var key := Vector2i(x, y)
	if not _occupants.has(key):
		return null
	var entity: Node = _occupants[key]
	_occupants.erase(key)
	queue_redraw()
	return entity


func get_occupant(x: int, y: int) -> Node:
	return _occupants.get(Vector2i(x, y), null)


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
		draw_rect(Rect2(top_left, Vector2(cell, cell)), COLOR_OCCUPIED)
