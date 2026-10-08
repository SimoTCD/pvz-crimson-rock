extends Control

## 调试可视化：把庭院分区、网格、画布边界画在世界坐标上。
##
## 单独成一个节点（而不是塞在 CanvasLayer 里），因为世界坐标绘制需要与
## 玩法对象共用同一套摄像机变换，这样色块和格子必然对齐。

const GameConstants = preload("res://core/game_constants.gd")

var grid = null

## 由 Battle 在 add_child 之前调用。
func setup(grid_ref) -> void:
	grid = grid_ref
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
	# 草坪
	draw_rect(Rect2(grid.origin, grid.pixel_size()), Color(0.34, 0.55, 0.24))
	# 右侧迷雾 / 出怪区
	draw_rect(Rect2(fog_left, top, GameConstants.FOG_WIDTH, bottom - top), Color(0.18, 0.16, 0.26))
	# 庭院外框（黄框）= 摄像机对准的那一个矩形
	draw_rect(yard, Color(0.90, 0.90, 0.24), false, 1.0)


## 庭院外框（黄框）的世界矩形。
## 与摄像机对准的矩形是同一个：两边都走 GameConstants.yard_rect_for()。
func yard_rect() -> Rect2:
	return GameConstants.yard_rect_for(Rect2(grid.origin, grid.pixel_size()))


func _draw_grid() -> void:
	var cell := 32.0
	var origin: Vector2 = grid.origin
	var end_point: Vector2 = grid.end_point()
	for col in range(grid.cols + 1):
		var x := origin.x + col * cell
		draw_line(Vector2(x, origin.y), Vector2(x, end_point.y), Color(0.24, 0.39, 0.18), 1.0)
	for row in range(grid.rows + 1):
		var y := origin.y + row * cell
		draw_line(Vector2(origin.x, y), Vector2(end_point.x, y), Color(0.24, 0.39, 0.18), 1.0)