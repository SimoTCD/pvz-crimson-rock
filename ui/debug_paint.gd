extends Control

## 调试可视化：把庭院分区、网格、画布边界画在世界坐标上。
##
## 单独成一个节点（而不是塞在 CanvasLayer 里），因为世界坐标绘制需要与
## 玩法对象共用同一套摄像机变换，这样色块和格子必然对齐。
##
## ── 第 61 轮：裸泥土地的可视化 ──────────────────────────────
##   教程关只启用中间几行草坪（`LevelData.centered_lawn_rows`），其余行是
##   **裸泥土地**（不能种植物、也不会出僵尸，判据是 `LevelData.is_lawn_row()`）。
##   业主要求给这些行一个一眼可见的提示：**泥土棕的底色（#80684b）+
##   与泥土色接近的描边（#6a5a40）**，与草皮绿的草坪行明确区分开。
##   因此草坪底色与格线描边都改成**逐行**决定；全部行都是草坪时与
##   第 61 轮之前逐像素一致（分段首尾相接，见 `_draw_grid()` 的说明）。

const GameConstants = preload("res://core/game_constants.gd")

## 草坪行（启用中的行）的底色：草皮绿
const COLOR_LAWN := Color(0.34, 0.55, 0.24)
## 草坪行格线的描边色：深绿
const COLOR_LAWN_STROKE := Color(0.24, 0.39, 0.18)
## **裸泥土地行**（被禁用的行）的底色：泥土棕 **#80684b**（第 61 轮业主要求）
const COLOR_DIRT := Color(128.0 / 255.0, 104.0 / 255.0, 75.0 / 255.0)
## **裸泥土地行**格线的描边色：**#6a5a40**，与泥土色接近（第 61 轮业主要求）
const COLOR_DIRT_STROKE := Color(106.0 / 255.0, 90.0 / 255.0, 64.0 / 255.0)

var grid = null
## **关卡数据**（第 61 轮新增）：回答"哪一行是草坪"的唯一入口
## （`LevelData.is_lawn_row()`，种植与出怪问的也是它）。
## `null` = 全部行都是草坪 —— 缺省行为与第 61 轮之前逐字一致。
var level = null


## 由 Battle 在 add_child 之前调用。
## `level_ref` 可省：不传（或传 null）时全部行都按草坪行画。
func setup(grid_ref, level_ref = null) -> void:
	grid = grid_ref
	level = level_ref
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5
	# 覆盖范围给足，实际绘制由世界坐标决定；Control 本身不裁剪子绘制。
	size = Vector2(4000, 4000)


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if grid == null:
		return
	_draw_canvas_frame()
	_draw_zones()
	_draw_grid()


func _draw_canvas_frame() -> void:
	# 蓝框标出"基准虚拟画布"的范围（黑边就在它外面）。
	# 注意：expand 策略下实际可见范围可能比基准更大。
	# 颜色特意与庭院黄框区分：黄框代表庭院，蓝框代表基准画布，两者不是一回事。
	var base := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height")))
	draw_rect(Rect2(Vector2.ZERO, base), Color(0.25, 0.65, 1.0), false, 2.0)


func _draw_zones() -> void:
	var yard: Rect2 = yard_rect()
	var top: float = yard.position.y
	var bottom: float = yard.end.y
	# 房屋（庭院内可见的那一条）与小推车通道的分界，由庭院左边界推出
	var house_left: float = yard.position.x
	var mower_left: float = house_left + GameConstants.HOUSE_VISIBLE_WIDTH
	# 右侧迷雾区的左边界 = 庭院右边界减去迷雾区宽度（也就是草坪右边界）
	var fog_left: float = yard.end.x - GameConstants.FOG_WIDTH

	# 上方预留区
	draw_rect(Rect2(house_left, top, yard.size.x, GameConstants.YARD_TOP_AREA), Color(0.22, 0.22, 0.28))
	# 房屋（向左出血；庭院内只看得到最左边这一条）
	draw_rect(Rect2(house_left, top, GameConstants.HOUSE_VISIBLE_WIDTH, bottom - top), Color(0.36, 0.25, 0.20))
	# 小推车通道
	draw_rect(Rect2(mower_left, top, GameConstants.MOWER_LANE_WIDTH, bottom - top), Color(0.47, 0.47, 0.52))
	# 草坪：**逐行**画底色 —— 启用中的行是草皮绿，被禁用的行（裸泥土地）
	# 是泥土棕（第 61 轮业主要求的"不能种植"视觉提示）。
	var cell := float(GameConstants.CELL_SIZE)
	var lawn_width: float = grid.pixel_size().x
	for row in range(grid.rows):
		var row_top: float = grid.origin.y + row * cell
		draw_rect(Rect2(grid.origin.x, row_top, lawn_width, cell), _row_fill_color(row))
	# 右侧迷雾 / 出怪区
	draw_rect(Rect2(fog_left, top, GameConstants.FOG_WIDTH, bottom - top), Color(0.18, 0.16, 0.26))
	# 庭院外框（黄框）= 摄像机对准的那一个矩形
	draw_rect(yard, Color(0.90, 0.90, 0.24), false, 1.0)


## 庭院外框（黄框）的世界矩形。
## 与摄像机对准的矩形是同一个：两边都走 GameConstants.yard_rect_for()。
func yard_rect() -> Rect2:
	return GameConstants.yard_rect_for(Rect2(grid.origin, grid.pixel_size()))


func _draw_grid() -> void:
	var cell := float(GameConstants.CELL_SIZE)
	var origin: Vector2 = grid.origin
	var end_point: Vector2 = grid.end_point()
	# 逐行画：每一行的横线（本行上边沿；末行补下边沿）与本行之内的竖线分段
	# 都用**这一行自己的描边色** —— 草坪行深绿、裸泥土地行与泥土接近的棕。
	# ⚠ 全部行都是草坪时，分段线与整线首尾相接，画面上逐像素一致，
	#   因此这一改不会让任何既有关卡的外观变化。
	for row in range(grid.rows):
		var row_top: float = origin.y + row * cell
		var row_bottom: float = row_top + cell
		var stroke: Color = _row_stroke_color(row)
		# 横线：本行的上边沿（最后一行顺带补下边沿，格数与原来相同）
		draw_line(Vector2(origin.x, row_top), Vector2(end_point.x, row_top), stroke, 1.0)
		if row == grid.rows - 1:
			draw_line(Vector2(origin.x, row_bottom), Vector2(end_point.x, row_bottom), stroke, 1.0)
		# 竖线：按行分段，颜色随行走
		for col in range(grid.cols + 1):
			var x: float = origin.x + col * cell
			draw_line(Vector2(x, row_top), Vector2(x, row_bottom), stroke, 1.0)


# ---------------------------------------------------------------------------
# 逐行判据（第 61 轮：裸泥土地的可视化）
# ---------------------------------------------------------------------------

## 第 `row` 行是不是草坪行（不是的行 = **裸泥土地**）。
##
## 判据只有这一个入口：`LevelData.is_lawn_row()`（种植与出怪问的也是它）。
## `level` 为 null（自测替身 / 无头自检）或没有该方法时按"全部行都是草坪"
## 处理 —— 第 61 轮之前根本没有"裸泥土地"这个概念，行为逐字不变。
func _is_lawn_row(row: int) -> bool:
	if level == null or not level.has_method("is_lawn_row"):
		return true
	return bool(level.is_lawn_row(row))


## 第 `row` 行的底色（草坪绿 / 泥土棕）
func _row_fill_color(row: int) -> Color:
	return COLOR_LAWN if _is_lawn_row(row) else COLOR_DIRT


## 第 `row` 行格线的描边色（草坪深绿 / 接近泥土的棕）
func _row_stroke_color(row: int) -> Color:
	return COLOR_LAWN_STROKE if _is_lawn_row(row) else COLOR_DIRT_STROKE