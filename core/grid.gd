extends RefCounted

## 逻辑网格与坐标换算。
##
## 只负责三件事：
##   1. 记住网格尺寸（行数、列数）；
##   2. 记住网格在虚拟画布中的位置（左上角原点）；
##   3. 在 (行, 列) 与虚拟像素坐标之间换算。
##
## 本类不持有任何占用状态、不绘制任何东西、不认识植物或僵尸。
## 占用状态见 gameplay/battle/grid_manager.gd。
##
## 行列数由外部传入，因此同一套代码可以支持 5x9 与将来的 6x9 及其他地图尺寸。
##
## 实现约定：不使用 class_name，一律通过
##   const Grid = preload("res://core/grid.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")

var rows: int = 0
var cols: int = 0

## 网格左上角（第 0 行第 0 列格子的左上角）在虚拟画布中的位置
var origin: Vector2 = Vector2.ZERO


func configure(p_rows: int, p_cols: int, p_origin: Vector2) -> void:
	rows = maxi(0, p_rows)
	cols = maxi(0, p_cols)
	origin = p_origin


## 网格总像素尺寸
func pixel_size() -> Vector2:
	return Vector2(cols * GameConstants.CELL_SIZE, rows * GameConstants.CELL_SIZE)


## 网格右下角（不含）
func end_point() -> Vector2:
	return origin + pixel_size()


## 格子总数
func cell_count() -> int:
	return rows * cols


func is_valid_cell(row: int, col: int) -> bool:
	return row >= 0 and row < rows and col >= 0 and col < cols


## (行, 列) -> 该格子左上角的虚拟像素坐标
func cell_to_world(row: int, col: int) -> Vector2:
	var cell := float(GameConstants.CELL_SIZE)
	return Vector2(origin.x + col * cell, origin.y + row * cell)


## (行, 列) -> 该格子中心的虚拟像素坐标（放置实体时用这个）
func cell_center(row: int, col: int) -> Vector2:
	var half := float(GameConstants.CELL_SIZE) * 0.5
	return cell_to_world(row, col) + Vector2(half, half)


## 虚拟像素坐标 -> (行, 列)。落在网格外时返回 (-1, -1)。
func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local := world_pos - origin
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var cell := float(GameConstants.CELL_SIZE)
	var col := int(local.x / cell)
	var row := int(local.y / cell)
	if not is_valid_cell(row, col):
		return Vector2i(-1, -1)
	return Vector2i(row, col)


## 仅供调试叠层显示使用的一句话描述
func describe() -> String:
	return "%dx%d cells @%dpx, origin=(%d,%d), size=%dx%d" % [
		cols, rows, GameConstants.CELL_SIZE,
		int(origin.x), int(origin.y),
		int(pixel_size().x), int(pixel_size().y),
	]
