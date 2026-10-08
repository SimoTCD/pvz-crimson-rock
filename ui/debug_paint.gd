extends Control

## 调试可视化：把庭院分区、网格、画布边界画在世界坐标上。
##
## 单独成一个节点（而不是塞在 CanvasLayer 里），因为世界坐标绘制需要与
## 玩法对象共用同一套摄像机变换，这样色块和格子必然对齐。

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
	# 黄框标出"基准虚拟画布"的范围（黑边就在它外面）。
	# 注意：expand 策略下实际可见范围可能比基准更大。
	var base := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height")))
	draw_rect(Rect2(Vector2.ZERO, base), Color(1.0, 0.9, 0.2), false, 2.0)


func _draw_zones() -> void:
	var top: float = grid.origin.y - 32.0
	var bottom: float = grid.end_point().y
	var mower_left: float = grid.origin.x - 32.0
	var house_left: float = mower_left + 32.0 - 64.0
	var fog_right: float = grid.end_point().x + 64.0

	# 上方预留区
	draw_rect(Rect2(house_left, top, fog_right - house_left, 32.0), Color(0.22, 0.22, 0.28))
	# 房屋（向左出血，会超出画面）
	draw_rect(Rect2(house_left, top, 64.0, bottom - top), Color(0.36, 0.25, 0.20))
	# 小推车通道
	draw_rect(Rect2(mower_left, top, 32.0, bottom - top), Color(0.47, 0.47, 0.52))
	# 草坪
	draw_rect(Rect2(grid.origin, grid.pixel_size()), Color(0.34, 0.55, 0.24))
	# 右侧迷雾 / 出怪区
	draw_rect(Rect2(grid.end_point().x, top, 64.0, bottom - top), Color(0.18, 0.16, 0.26))
	# 庭院外框
	draw_rect(Rect2(house_left, top, fog_right - house_left, bottom - top),
		Color(0.90, 0.90, 0.24), false, 1.0)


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