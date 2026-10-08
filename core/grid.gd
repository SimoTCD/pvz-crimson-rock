extends RefCounted

## 逻辑网格与坐标换算。
##
## 只负责三件事：
##   1. 记住网格尺寸（行数、列数）；
##   2. 记住网格在虚拟画布中的位置（左上角原点）；
##   3. 在 (x, y) 与虚拟像素坐标之间换算。
##
## 本类不持有任何占用状态、不绘制任何东西、不认识植物或僵尸。
## 占用状态见 gameplay/battle/grid_manager.gd。
##
## 地格坐标的约定（已确认，见 docs/GAME_DESIGN_DETAILED.md 1.1.1）：
##   左上角的格子是 (0, 0)；
##   x 是"列"，向右增加（0 .. cols-1）；
##   y 是"行"，向下增加（0 .. rows-1）。
##   于是 5 横行 9 竖列的草坪里：左上角 (0,0)、右上角 (8,0)、
##   左下角 (0,4)、最右下角 (8,4)、最中间 (4,2)。
##   方向与世界像素坐标一致（右 +x、下 +y），只是单位是"格"而不是像素。
##
## 注意区分：网格尺寸的写法是"行 × 列"（5 横行 × 9 竖列 = 5x9），
## 与地格坐标 (x, y) 的书写顺序相反。
##
## 行列数由外部传入，因此同一套代码可以支持 5x9 与将来的 6x9 及其他地图尺寸。
##
## 实现约定：不使用 class_name，一律通过
##   const Grid = preload("res://core/grid.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")

## 落在网格外时的返回值（判断"没点中草坪"用它：x < 0）
const INVALID_CELL := Vector2i(-1, -1)

var rows: int = 0
var cols: int = 0

## 网格左上角（格子 (0,0) 的左上角）在虚拟画布中的位置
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


func is_valid_cell(x: int, y: int) -> bool:
	return x >= 0 and x < cols and y >= 0 and y < rows


## (x, y) -> 该格子左上角的虚拟像素坐标
func cell_to_world(x: int, y: int) -> Vector2:
	var cell := float(GameConstants.CELL_SIZE)
	return Vector2(origin.x + x * cell, origin.y + y * cell)


## (x, y) -> 该格子中心的虚拟像素坐标（放置实体时用这个）
func cell_center(x: int, y: int) -> Vector2:
	var half := float(GameConstants.CELL_SIZE) * 0.5
	return cell_to_world(x, y) + Vector2(half, half)


## 虚拟像素坐标 -> (x, y)。落在网格外时返回 INVALID_CELL = (-1, -1)。
func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local := world_pos - origin
	if local.x < 0.0 or local.y < 0.0:
		return INVALID_CELL
	var cell := float(GameConstants.CELL_SIZE)
	var x := int(local.x / cell)
	var y := int(local.y / cell)
	if not is_valid_cell(x, y):
		return INVALID_CELL
	return Vector2i(x, y)


## 仅供调试叠层显示使用的一句话描述
func describe() -> String:
	return "cols=%d rows=%d cells @%dpx, origin=(%d,%d), size=%dx%d" % [
		cols, rows, GameConstants.CELL_SIZE,
		int(origin.x), int(origin.y),
		int(pixel_size().x), int(pixel_size().y),
	]
