extends Node2D

## 战斗场景的总控。
##
## 当前阶段（第 1 个实现任务）只做骨架：
##   1. 建立 Camera2D，使画面永远对准庭院中心；
##   2. 根据实际可见的虚拟画布尺寸摆放庭院各分区；
##   3. 建立逻辑网格与各层容器；
##   4. 挂上 UI 层（文字清晰）与临时调试叠层。
##
## 尚未实现（后续任务按顺序接入，接入位置已用 SECTION 标出）：
##   - 植物放置 / 铲子 / 融合
##   - 阳光资源
##   - 僵尸与波次
##   - 胜负判定
##   - 存档
##
## 注意：本类不含任何具体植物/僵尸/关卡数据，符合 PROJECT_RULES 的"不得把
## 具体生物与关卡硬编码进玩法脚本"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用其他脚本。

const GameConstants = preload("res://core/game_constants.gd")
const GridManager = preload("res://gameplay/battle/grid_manager.gd")
const DebugOverlay = preload("res://ui/debug_overlay.gd")
const DebugPaint = preload("res://ui/debug_paint.gd")
const UiLayer = preload("res://ui/ui_layer.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 本关卡的网格尺寸。将来由关卡数据提供；现在先用首批默认值。
var lawn_rows: int = GameConstants.LAWN_ROWS_DEFAULT
var lawn_cols: int = GameConstants.LAWN_COLS_DEFAULT

var camera: Camera2D = null
var grid_manager = null
var fog_layer: Node2D = null
var plant_layer: Node2D = null
var zombie_layer: Node2D = null
var sun_layer: Node2D = null
var ui_layer = null
var screen_ui_layer = null
var debug_overlay = null
var debug_paint = null

## 仅在调试模式下生效：点击格子可以切换占用状态，用于验证网格占用系统。
var _click_debug_enabled: bool = true


func _ready() -> void:
	_build_nodes()
	_apply_layout()
	get_viewport().size_changed.connect(_apply_layout)


func _build_nodes() -> void:
	# Camera2D 对准庭院中心：这样切换放大倍数时是"以庭院为中心缩放"，
	# 而不是固定看向虚拟画布左上角。
	camera = Camera2D.new()
	camera.name = "Camera"
	camera.position = GameConstants.YARD_CENTER
	camera.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	camera.enabled = true
	add_child(camera)
	camera.make_current()

	# SECTION: 出怪 / 迷雾层（后续任务在此生成迷雾与僵尸出场逻辑）
	fog_layer = Node2D.new()
	fog_layer.name = "FogLayer"
	fog_layer.z_index = GameConstants.Z_FOG
	add_child(fog_layer)

	grid_manager = GridManager.new()
	grid_manager.name = "GridManager"
	grid_manager.z_index = GameConstants.Z_LAWN
	add_child(grid_manager)

	# SECTION: 植物层（后续任务在此生成植物）
	plant_layer = Node2D.new()
	plant_layer.name = "PlantLayer"
	plant_layer.z_index = GameConstants.Z_PLANT
	add_child(plant_layer)

	# SECTION: 小推车层（预留，本期不实现任何内容）
	# SECTION: 阳光层（后续任务在此生成阳光掉落物）
	sun_layer = Node2D.new()
	sun_layer.name = "SunLayer"
	sun_layer.z_index = GameConstants.Z_FOREGROUND
	add_child(sun_layer)

	# SECTION: 僵尸层（后续任务在此生成僵尸）
	zombie_layer = Node2D.new()
	zombie_layer.name = "ZombieLayer"
	zombie_layer.z_index = GameConstants.Z_ZOMBIE
	add_child(zombie_layer)

	# 调试分区绘制：画在世界坐标上，因此与网格、摄像机天然对齐。
	# z_index 取在草坪之上、植物之下，避免遮住后续的植物与僵尸。
	debug_paint = DebugPaint.new()
	debug_paint.name = "DebugPaint"
	debug_paint.setup(grid_manager.grid)
	add_child(debug_paint)

	# UI 层：文字按物理像素渲染，不随像素缩放被放大
	ui_layer = UiLayer.new()
	ui_layer.name = "UiLayer"
	add_child(ui_layer)

	# 屏幕 HUD 层：不随镜头移动，用于固定在画面上的元素（HUD、调试读数）。
	# 必须在 DebugOverlay 之前创建，因为调试读数挂在它上面。
	screen_ui_layer = ScreenUiLayer.new()
	screen_ui_layer.name = "ScreenUiLayer"
	screen_ui_layer.setup(ui_layer)
	add_child(screen_ui_layer)

	debug_overlay = DebugOverlay.new()
	debug_overlay.name = "DebugOverlay"
	# 注意顺序：必须先在 add_child() 之前 setup()。
	# add_child() 会立即触发子节点的 _ready()，而 _ready() 需要用到 grid 与 ui_layer。
	debug_overlay.setup(grid_manager.grid, ui_layer, screen_ui_layer)
	debug_overlay.mode_changed.connect(_on_debug_mode_changed)
	add_child(debug_overlay)


func _apply_layout() -> void:
	# 固定布局：所有分区的位置由 GameConstants 直接给出，与窗口大小无关。
	# 这样"草坪位置固定"这一已确认要求天然成立，也不会因为窗口变化而漂移。
	var lawn_origin := Vector2(GameConstants.LAWN_ORIGIN_X, GameConstants.LAWN_ORIGIN_Y)
	grid_manager.configure(lawn_rows, lawn_cols, lawn_origin)
	_on_debug_mode_changed(debug_overlay.mode)

	# 摄像机对准庭院中心：切换放大倍数时会"以庭院为中心缩放"，
	# 而不是固定看向虚拟画布左上角。
	camera.position = GameConstants.YARD_CENTER

	_update_ui_zoom()


func _update_ui_zoom() -> void:
	var viewport := get_viewport()
	var zoom: float = viewport.get_screen_transform().get_scale().x
	if zoom <= 0.0:
		zoom = 1.0
	ui_layer.set_zoom(zoom)
	screen_ui_layer.set_zoom(zoom)
	debug_overlay.set_zoom(zoom)
	# 世界 UI 用世界坐标摆放（与玩法一致），因此交给它"世界 -> 视口"的变换。
	# 屏幕 UI 不设置变换，坐标即虚拟画布坐标，始终贴在画面左上角。
	ui_layer.set_world_transform(viewport.get_canvas_transform())


func _canvas_size() -> Vector2:
	return get_viewport().get_visible_rect().size


## 临时调试交互：点击草坪格子切换占用状态。
## 用 _input 而不是 _unhandled_input：本阶段没有真正的 UI 按钮需要优先拦截，
## 用 _input 可以避免"事件被某个 Control 吞掉导致点击无效"这类问题。
## 将来实现真正的种植交互时，应改为在 UI 响应之后处理。
func _input(event: InputEvent) -> void:
	if not _click_debug_enabled:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	# 必须使用**事件自带的坐标**（画布坐标），不能用 get_mouse_position()：
	# 后者是当前鼠标位置，与本次点击可能不一致（快速移动、触摸、模拟输入等）。
	var viewport := get_viewport()
	var world_pos: Vector2 = viewport.get_canvas_transform().affine_inverse() \
		* mouse_event.position
	var cell: Vector2i = grid_manager.grid.world_to_cell(world_pos)
	if cell.x < 0:
		return
	# 临时行为：点击切换占用状态，供开发者确认占用系统与坐标换算正确。
	if grid_manager.is_occupied(cell.x, cell.y):
		grid_manager.free_cell(cell.x, cell.y)
	else:
		grid_manager.occupy(cell.x, cell.y)
	get_viewport().set_input_as_handled()


func _on_debug_mode_changed(new_mode: int) -> void:
	grid_manager.set_debug_visible(new_mode != GameConstants.DEBUG_MODE_OFF)
	# 分区色块在"完整"与"仅布局"两种模式下都显示，关闭时隐藏
	if debug_paint != null:
		debug_paint.visible = new_mode != GameConstants.DEBUG_MODE_OFF
		debug_paint.refresh()


func _process(_delta: float) -> void:
	# 当前阶段没有需要每帧更新的战斗逻辑。
	# 保留本函数是为了让后续任务的接入位置明确；若将来仍无内容，可删除。
	pass
