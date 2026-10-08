extends CanvasLayer

## 临时调试叠层（文字读数部分）。
##
## 正式版本应当整体移除或默认关闭
## （docs/GAME_DESIGN_DETAILED.md 12.5：每个实现任务都要带调试开关）。
##
## 分工：
##   - 色块、网格、框线：由 ui/debug_paint.gd 画在**世界坐标**上（会被像素放大）；
##   - 文字读数：本层负责，挂在 screen_ui_layer 上（固定在画面，字号随倍数放大）；
##   - 按键：本层负责。
##
## 按键：
##   F1          循环切换调试模式：完整 -> 仅布局 -> 关闭
##   1 / 2 / 3   基准画布 -> 约 3 倍 / 4 倍 / 5 倍放大

const GameConstants = preload("res://core/game_constants.gd")

var mode: int = GameConstants.DEBUG_MODE_FULL

## 模式变化时发出，供其他系统（如网格调试着色、分区绘制）跟随开关。
signal mode_changed(new_mode: int)

var _grid = null
var _ui = null
var _screen_ui = null
var _label: Label = null
var _zoom: float = 1.0


func setup(grid, ui_layer, screen_ui_layer) -> void:
	_grid = grid
	_ui = ui_layer
	_screen_ui = screen_ui_layer


func _ready() -> void:
	layer = 90
	_label = _screen_ui.make_label()
	_label.name = "Readout"
	_label.position = Vector2(3, 2)
	_screen_ui.add_child(_label)
	_apply_mode()


## 由 Battle 在缩放变化时调用。
func set_zoom(value: float) -> void:
	_zoom = maxf(0.01, value)
	if _label != null and _ui != null:
		_label.add_theme_font_size_override("font_size", _ui.font_size(_ui.FONT_SIZE_BODY))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	match key_event.physical_keycode:
		KEY_F1:
			mode = (mode + 1) % GameConstants.DEBUG_MODE_COUNT
			_apply_mode()
			get_viewport().set_input_as_handled()
		KEY_1:
			_set_canvas(GameConstants.CANVAS_ZOOM_3X)
			get_viewport().set_input_as_handled()
		KEY_2:
			_set_canvas(GameConstants.CANVAS_ZOOM_4X)
			get_viewport().set_input_as_handled()
		KEY_3:
			_set_canvas(GameConstants.CANVAS_ZOOM_5X)
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if mode == GameConstants.DEBUG_MODE_OFF or _grid == null:
		return
	if _label != null:
		_label.text = _build_text()


# ---------------------------------------------------------------------------
# 数值
# ---------------------------------------------------------------------------

func _base_canvas() -> Vector2i:
	return Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")),
	)


func _build_text() -> String:
	var viewport := get_viewport()
	var xform := viewport.get_screen_transform()
	var scale: Vector2 = xform.get_scale()
	var canvas_origin: Vector2 = xform.get_origin()
	var canvas := viewport.get_visible_rect().size
	var window := DisplayServer.window_get_size()
	var occupied := canvas * scale
	var base := _base_canvas()
	var camera := viewport.get_camera_2d()
	var camera_pos := Vector2.ZERO
	if camera != null:
		camera_pos = camera.get_screen_center_position()

	var left_bar := int(round(canvas_origin.x))
	var top_bar := int(round(canvas_origin.y))
	var right_bar := int(round(float(window.x) - canvas_origin.x - occupied.x))
	var bottom_bar := int(round(float(window.y) - canvas_origin.y - occupied.y))
	var bar_ratio := 0.0
	if window.x > 0 and window.y > 0:
		bar_ratio = 1.0 - (occupied.x * occupied.y) / float(window.x * window.y)
	var integral := _is_int(scale.x) and _is_int(scale.y)

	var lines: Array[String] = []
	lines.append("PvZCR debug  F1=%s  [1]3x [2]4x [3]5x" % _mode_name())
	lines.append("base %dx%d   zoom %.2f (integer=%s)" % [
		base.x, base.y, scale.x, "YES" if integral else "NO"])
	lines.append("visible %.0fx%.0f  occupied %.0fx%.0f @%d,%d" % [
		canvas.x, canvas.y, occupied.x, occupied.y,
		int(canvas_origin.x), int(canvas_origin.y)])
	lines.append("window %dx%d  black bars L%d R%d T%d B%d (%.1f%%)" % [
		window.x, window.y, left_bar, right_bar, top_bar, bottom_bar, bar_ratio * 100.0])
	lines.append("camera (%.0f,%.0f)  yard center (%.0f,%.0f)" % [
		camera_pos.x, camera_pos.y, GameConstants.YARD_CENTER.x, GameConstants.YARD_CENTER.y])
	lines.append("grid %dx%d @32px origin=(%.0f,%.0f)" % [
		_grid.cols, _grid.rows, _grid.origin.x, _grid.origin.y])
	lines.append("mouse %s" % _mouse_cell_text())
	return "\n".join(lines)


func _mouse_cell_text() -> String:
	# CanvasLayer 不是 CanvasItem，没有 get_global_mouse_position()，
	# 因此用画布变换把鼠标位置换算到世界坐标。
	var viewport := get_viewport()
	var world_pos: Vector2 = viewport.get_canvas_transform().affine_inverse() \
		* viewport.get_mouse_position()
	var cell: Vector2i = _grid.world_to_cell(world_pos)
	if cell.x < 0:
		return "outside lawn  world (%.0f, %.0f)" % [world_pos.x, world_pos.y]
	return "row %d, col %d  world (%.0f, %.0f)" % [cell.x, cell.y, world_pos.x, world_pos.y]


func _mode_name() -> String:
	match mode:
		GameConstants.DEBUG_MODE_FULL:
			return "full"
		GameConstants.DEBUG_MODE_LAYOUT_ONLY:
			return "layout"
		_:
			return "off"


func _is_int(value: float) -> bool:
	return absf(value - roundf(value)) < 0.001


func _apply_mode() -> void:
	if _label != null:
		# "仅布局"模式只看区域划分，不显示文字读数
		_label.visible = mode == GameConstants.DEBUG_MODE_FULL
	mode_changed.emit(mode)


func _set_canvas(size: Vector2i) -> void:
	# 运行时切换基准分辨率：需要在下一帧生效，因此用 deferred。
	# 切换后 Battle 会收到 size_changed 并重新计算 UI 缩放。
	ProjectSettings.set_setting("display/window/size/viewport_width", size.x)
	ProjectSettings.set_setting("display/window/size/viewport_height", size.y)
	get_viewport().set_deferred("content_scale_size", size)
	print("[debug] base canvas -> %d x %d" % [size.x, size.y])