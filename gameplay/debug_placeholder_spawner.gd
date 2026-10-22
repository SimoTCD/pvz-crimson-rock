extends Node2D

## **临时调试**：按 `F9` 在草坪上摆出一排 / 清掉占位样例。
##
## ⚠ 第 63 轮：按键从 `F3` 改成 `F9`（业主指定）—— `F3` 现在是
##   "波次推进倒计时显隐"（见 `ui/wave_progress_bar.gd`）。
##
## 目的：实机（截图）确认三件事——
##   1. `gameplay/placeholder_visual.gd` 的占位图形规范（12.6）：
##      颜色能否与草坪区分、深色描边是否够明显、中文名是否清晰、名字过长会不会溢出；
##   2. A2 的数据文件（`data/**/*.tres`）能否真的被加载、字段是否正确；
##   3. A3 的国际化（`translations/strings.csv`）能否取到中文名。
##
## 也支持启动参数 `-- --spawn-samples`（放在 `--` 之后作为用户参数），
## 这样无头/截图验证时不需要手动按键。**正式版本删除（路线图 G4）。**

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")

## 样例定义：{category, path, id}。id 同时用来取数据文件与国际化键。
const SAMPLES := [
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "peashooter", "cell": Vector2i(0, 0)},
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "sunflower", "cell": Vector2i(1, 0)},
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "wallnut", "cell": Vector2i(2, 0)},
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "potatomine", "cell": Vector2i(3, 0)},
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "snowpea", "cell": Vector2i(4, 0)},
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "iceberglettuce", "cell": Vector2i(5, 0)},
	{"category": PlaceholderVisual.CATEGORY_PLANT, "dir": "res://data/plants", "id": "repeater", "cell": Vector2i(6, 0)},
	{"category": PlaceholderVisual.CATEGORY_ZOMBIE, "dir": "res://data/zombies", "id": "zombie", "cell": Vector2i(0, 2)},
	{"category": PlaceholderVisual.CATEGORY_ZOMBIE, "dir": "res://data/zombies", "id": "coneheadzombie", "cell": Vector2i(1, 2)},
	{"category": PlaceholderVisual.CATEGORY_ARMOR, "dir": "res://data/armors", "id": "cone", "cell": Vector2i(2, 2)},
	{"category": PlaceholderVisual.CATEGORY_PROJECTILE, "dir": "", "id": "", "cell": Vector2i(3, 2)},
]

var grid = null

var _samples_root: Node2D = null
var _spawned: bool = false


## 由 Battle 在 add_child() 之前调用。
## 参数是 **GridManager**（不是 Grid）：既要它的 `grid` 做坐标换算，
## 也要它的 `layout_changed` 信号来跟着草坪平移。
func setup(grid_manager) -> void:
	grid = grid_manager.grid
	# 草坪位置变化时把样例重新贴回格位（与植物同理）
	if not grid_manager.layout_changed.is_connected(_on_layout_changed):
		grid_manager.layout_changed.connect(_on_layout_changed)


func _on_layout_changed() -> void:
	if _samples_root == null:
		return
	for child in _samples_root.get_children():
		if child.has_meta("cell"):
			var cell: Vector2i = child.get_meta("cell")
			child.position = grid.cell_center(cell.x, cell.y)


func _ready() -> void:
	z_index = 60   # 压在植物/僵尸之上，纯调试展示
	_samples_root = Node2D.new()
	_samples_root.name = "Samples"
	add_child(_samples_root)

## 由 Battle 在**网格配置完成之后**调用（见 battle.gd 的 _ready 顺序）。
##
## 不能让 _ready() 自己摆：_ready() 在 add_child() 时立即执行，那时 Battle 才刚建完
## 网格节点、还没调用 grid_manager.configure()，于是 cell_center() 会按 origin=(0,0)
## 算出错位（实测会把植物摆到屏幕外）。这是实机截图发现的 bug。
func auto_spawn_if_requested() -> void:
	if _auto_spawn_requested():
		_spawn()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	if key_event.physical_keycode == KEY_F9:
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if _spawned:
		_clear()
	else:
		_spawn()


func is_spawned() -> bool:
	return _spawned


# ---------------------------------------------------------------------------
# 摆放 / 清除
# ---------------------------------------------------------------------------

func _spawn() -> void:
	if grid == null or grid.cols <= 0 or grid.rows <= 0:
		push_warning("占位样例：网格还没配置好（需在 grid_manager.configure() 之后调用）")
		return
	_clear()
	for sample in SAMPLES:
		var node := PlaceholderVisual.new()
		node.configure(sample["category"], _label_for(sample), _body_size_for(sample))
		# 记住自己属于哪一格：网格位置变化时要重新贴回去（第 15 轮修的错位 bug）
		node.set_meta("cell", sample["cell"])
		node.position = grid.cell_center(sample["cell"].x, sample["cell"].y)
		_samples_root.add_child(node)
	_spawned = true
	print("[debug] placeholder samples spawned: %d" % SAMPLES.size())


func _clear() -> void:
	for child in _samples_root.get_children():
		child.queue_free()
	_spawned = false


## 样例上要显示的名字：从数据文件取 i18n 键再取译文（A2 + A3 的真实链路）。
func _label_for(sample: Dictionary) -> String:
	var data := _data_for(sample)
	if data == null:
		return ""
	return tr(data.name_key)


## 样例的体型也来自数据（植物/防具的 `body_size`、僵尸的体型枚举 + 覆写）。
## 三种数据的读取方式统一为 `box_size()`。
func _body_size_for(sample: Dictionary) -> Vector2:
	var data := _data_for(sample)
	if data == null:
		return Vector2.ZERO   # 用类别预设（子弹没有数据文件）
	return data.box_size()


func _data_for(sample: Dictionary) -> Resource:
	var dir: String = sample["dir"]
	var id: String = sample["id"]
	if dir == "" or id == "":
		return null
	var path := "%s/%s.tres" % [dir, id]
	if not ResourceLoader.exists(path):
		return null
	return load(path)


func _auto_spawn_requested() -> bool:
	# 也接受用户参数（命令行里放在 `--` 之后），便于截图 / 无头验证
	return OS.get_cmdline_args().has("--spawn-samples") \
		or OS.get_cmdline_user_args().has("--spawn-samples")
