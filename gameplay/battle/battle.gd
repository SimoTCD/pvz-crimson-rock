extends Node2D

## 战斗场景的总控。
##
## 当前阶段（第 1 个实现任务）只做骨架：
##   1. 建立 Camera2D，使画面永远对准庭院中心；
##   2. 摆放庭院各分区（房屋 / 小推车通道 / 草坪 / 迷雾区）；
##   3. 建立逻辑网格与各层容器；
##   4. 挂上 UI 层（世界 UI + 屏幕 UI）与临时调试叠层。
##
## 已实现：骨架 + 阳光资源系统（core/sun_energy.gd + ui/sun_hud.gd）。
##
## 尚未实现（后续任务按顺序接入，接入位置已用 SECTION 标出）：
##   - 植物放置 / 铲子 / 融合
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
const SunEnergy = preload("res://core/sun_energy.gd")
const SunHud = preload("res://ui/sun_hud.gd")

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
## 阳光资源系统（纯逻辑，见 core/sun_energy.gd）
var sun_energy = null
## 阳光 HUD（挂在屏幕 UI 层上）
var sun_hud = null

## 仅在调试模式下生效：点击格子可以切换占用状态，用于验证网格占用系统。
var _click_debug_enabled: bool = true


func _ready() -> void:
	_setup_sun()
	_build_nodes()
	_apply_layout()
	get_viewport().size_changed.connect(_apply_layout)


## 建立阳光资源系统。
##
## 关卡数据（初始阳光数 / 初始进度 / 自然增长速率 / 随机种子）将来由关卡提供，
## 现在全部使用全局默认值：初始阳光 5、进度 0、白天速率 +4/厘秒、固定种子。
func _setup_sun() -> void:
	sun_energy = SunEnergy.new()
	sun_energy.configure()


func _build_nodes() -> void:
	# Camera2D 对准庭院中心：这样切换放大倍数时是"以庭院为中心缩放"，
	# 而不是固定看向虚拟画布左上角。
	camera = Camera2D.new()
	camera.name = "Camera"
	camera.position = GameConstants.YARD_CENTER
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
	# 高于调试分区绘制，保证点击后的占用标记可见
	grid_manager.z_index = GameConstants.Z_DEBUG_GRID
	add_child(grid_manager)

	# SECTION: 植物层（后续任务在此生成植物）
	plant_layer = Node2D.new()
	plant_layer.name = "PlantLayer"
	plant_layer.z_index = GameConstants.Z_PLANT
	add_child(plant_layer)

	# SECTION: 小推车层（预留，本期不实现任何内容）
	# SECTION: 阳光层（预留：PvZCR 的阳光直接进 bank、不落场，
	# 本容器留给将来可能出现的场上的阳光实体）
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

	# 世界 UI：贴庭院的界面元素（植物卡槽等），用世界坐标
	ui_layer = UiLayer.new()
	ui_layer.name = "UiLayer"
	add_child(ui_layer)

	# 屏幕 UI：固定在画面上的元素（HUD、按钮）。
	# 文字清晰靠根窗口用 CANVAS_ITEMS 缩放（见 scenes/main.gd 的 _setup_display()），
	# 本层不使用 SubViewport。必须在 DebugOverlay 之前创建，因为调试读数挂在它上面。
	screen_ui_layer = ScreenUiLayer.new()
	screen_ui_layer.name = "ScreenUiLayer"
	add_child(screen_ui_layer)

	# 阳光 HUD（阳光数 + 进度条）。挂在屏幕 UI 层上，坐标 = 虚拟画布坐标。
	# 同样必须先在 add_child() 之前 setup()。
	sun_hud = SunHud.new()
	sun_hud.name = "SunHud"
	sun_hud.setup(sun_energy, screen_ui_layer)
	screen_ui_layer.add_child(sun_hud)

	debug_overlay = DebugOverlay.new()
	debug_overlay.name = "DebugOverlay"
	# 注意顺序：必须先在 add_child() 之前 setup()。
	# add_child() 会立即触发子节点的 _ready()，而 _ready() 需要用到 grid 与 UI 层。
	debug_overlay.setup(grid_manager.grid, screen_ui_layer)
	debug_overlay.mode_changed.connect(_on_debug_mode_changed)
	add_child(debug_overlay)


func _apply_layout() -> void:
	# 固定布局：各分区位置由 GameConstants 直接给出，与窗口大小无关。
	# 这样"草坪位置固定"这一已确认要求天然成立，也不会因为窗口变化而漂移。
	var lawn_origin := Vector2(GameConstants.LAWN_ORIGIN_X, GameConstants.LAWN_ORIGIN_Y)
	grid_manager.configure(lawn_rows, lawn_cols, lawn_origin)
	_on_debug_mode_changed(debug_overlay.mode if debug_overlay != null else GameConstants.DEBUG_MODE_FULL)

	# 摄像机对准**庭院外框**（黄框）的中心。
	# 庭院矩形与 ui/debug_paint.gd 画的黄框出自同一个函数，因此
	# "画出来的框"与"居中的基准"不可能再对不上（见 GameConstants.yard_rect_for）。
	if camera != null:
		var lawn := Rect2(lawn_origin, grid_manager.grid.pixel_size())
		camera.position = GameConstants.yard_rect_for(lawn).get_center()

	_update_ui_zoom()


func _update_ui_zoom() -> void:
	var viewport := get_viewport()
	var zoom: float = viewport.get_screen_transform().get_scale().x
	if zoom <= 0.0:
		zoom = 1.0
	screen_ui_layer.set_zoom(zoom)
	if debug_overlay != null:
		debug_overlay.set_zoom(zoom)
	if ui_layer != null:
		ui_layer.set_zoom(zoom)
		# 世界 UI 用世界坐标摆放，因此交给它"世界 -> 视口"的变换。
		ui_layer.set_world_transform(viewport.get_canvas_transform())


func _canvas_size() -> Vector2:
	return get_viewport().get_visible_rect().size


## 临时调试交互：点击草坪格子切换占用状态。
func _input(event: InputEvent) -> void:
	if not _click_debug_enabled:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	var world_pos := _event_world_position(mouse_event)
	# 地格坐标 (x, y)：左上角 (0,0)，x 向右增加，y 向下增加（见 core/grid.gd）。
	# 点不中草坪时 world_to_cell() 返回 INVALID_CELL = (-1,-1)。
	var cell: Vector2i = grid_manager.grid.world_to_cell(world_pos)
	# 无论是否点中草坪，都在读数里记一笔：用于确认"程序有没有收到点击"。
	if debug_overlay != null:
		if cell.x < 0:
			debug_overlay.note_click("missed  world(%.0f,%.0f)" % [world_pos.x, world_pos.y])
		else:
			debug_overlay.note_click("cell(%d,%d)" % [cell.x, cell.y])
	if cell.x < 0:
		return
	# 临时行为：点击切换占用状态，供开发者确认占用系统与坐标换算正确。
	if grid_manager.is_occupied(cell.x, cell.y):
		grid_manager.free_cell(cell.x, cell.y)
	else:
		grid_manager.occupy(cell.x, cell.y)
	get_viewport().set_input_as_handled()


## 把鼠标事件的坐标换算成世界坐标。
##
## 实测（Godot 4.7，viewport 拉伸模式，窗口与全屏都验证过）：
##   交付给 _input 的鼠标事件，其 position **已经是虚拟画布坐标**，
##   输入系统已经按画布缩放折算过了（例如 4 倍放大时，物理 864 -> 事件 254）。
##   因此这里**只能做一次** canvas_transform 反变换。
##
## 反例（曾经的 bug）：若再做一次 screen_transform 反变换，坐标会被多除一次缩放，
##   结果永远落在网格外，表现为"点击完全没反应"。
func _event_world_position(mouse_event: InputEventMouseButton) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * mouse_event.position


func _on_debug_mode_changed(new_mode: int) -> void:
	if grid_manager != null:
		grid_manager.set_debug_visible(new_mode != GameConstants.DEBUG_MODE_OFF)
	# 分区色块在"完整"与"仅布局"两种模式下都显示，关闭时隐藏
	if debug_paint != null:
		debug_paint.visible = new_mode != GameConstants.DEBUG_MODE_OFF
		debug_paint.refresh()


func _physics_process(_delta: float) -> void:
	# 阳光进度按物理步推进。
	#
	# 为什么是 tick(1) 而不是用 delta 换算：工程已把 physics_ticks_per_second
	# 从 60 改成 100（已确认决定，见设计文档 4.8），因此 **1 物理步 = 1 厘秒**，
	# 直接用整数 1 累加即可，全程整数运算且不受帧率波动影响。
	if sun_energy != null:
		sun_energy.tick(1)