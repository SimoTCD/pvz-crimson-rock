extends CanvasLayer

## 屏幕 UI 层：承载"固定在屏幕上、不随镜头移动"的界面元素。
##
## 与 ui/ui_layer.gd 的区别：
##   - ui_layer（世界 UI）：卡片栏、小推车提示等**贴着庭院**的元素，用世界坐标；
##   - screen_ui_layer（屏幕 UI）：HUD、暂停按钮等**固定在屏幕**的元素。
##
## 坐标：虚拟画布坐标（会随像素放大整体放大，因此字号按倍数换算以保证清晰）。
##
## 用法：
##   var screen_ui = ScreenUiLayer.new()
##   screen_ui.setup(ui_layer)     # 复用字号换算规则
##   add_child(screen_ui)

var zoom: float = 1.0

var _ui = null


func _init() -> void:
	# 高于 debug overlay（90），保证 HUD 压在最上面
	layer = 95
	# 不继承摄像机变换：本层的坐标就是画布坐标。
	follow_viewport_enabled = false


## 传入 ui/ui_layer.gd 实例，以复用字体与字号换算。
func setup(ui_layer) -> void:
	_ui = ui_layer


func set_zoom(value: float) -> void:
	zoom = maxf(0.01, value)


## 创建一个统一风格的文本标签。
func make_label(base_size: int = -1) -> Label:
	if _ui == null:
		# 没有 UI 层时的兜底，保证不会崩溃
		var fallback := Label.new()
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return fallback
	return _ui.make_label(_ui.FONT_SIZE_BODY if base_size < 0 else base_size)


## 世界坐标（庭院坐标）-> 屏幕 UI 坐标（虚拟画布坐标）。供需要混用的场合。
func world_to_screen(world_pos: Vector2) -> Vector2:
	return world_pos