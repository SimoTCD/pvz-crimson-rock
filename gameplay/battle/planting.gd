extends Node

## 种植规则与冷却（路线图 B3 的**规则部分**，与卡槽 UI 无关）。
##
## ── 一条种植请求要过哪几关 ──────────────────────────────────
##   1. 植物数据有效？（`cost > 0`；0 表示"未设置"，见字段表 2.5）
##   2. 目标格在草坪内？
##   3. 目标格**放得下这一株**吗？（第 28 轮起是**分层**判据：同层已有植物就放不下，
##      每格最多 4 株 —— 见 `cell_accepts()`；**融合**将来也在这里分支，见 5.1）
##   4. 该植物不在冷却中？
##   5. 阳光够？
##   全部通过才扣阳光、进冷却、占格、生成植物实体。
##
## ── 失败原因的返回形式 ──────────────────────────────────────
##   `plantability()` 返回的是**国际化键**（11.1），不是给玩家看的文字；
##   由调用方（临时调试选卡器 / 将来的卡槽 UI）用 `tr()` 翻出来显示。
##
## ── 冷却 ────────────────────────────────────────────────────
##   剩余厘秒（1 物理步 = 1 厘秒）。冷却初始为 0（关卡开始时卡都是好的）。
##
##   ⚠ **冷却按「卡槽」记，不按植物 id 记**（第 24 轮改动）。
##     业主原话：*"我希望如果关卡使用固定选卡，或者玩家通过某种方式可以将同一张植物卡
##     携带两次，那么每张卡的冷却时间独立计算。"*
##     因此冷却字典的键是**卡槽序号**（`card_slot`）；同一株植物出现在两张卡上时，
##     种下一张不会让另一张进冷却。
##
##     那"不带卡槽"的调用（调试直接生成、无头自测、将来的脚本效果）怎么办：
##     传 `card_slot = -1`（缺省），这时退化成"按植物 id 记" ——
##     与第 23 轮之前的行为完全一致，于是那些路径一行都不用改。
##
##     键是**字符串**（`"slot:0"` / `"plant:cabbagepult"`）而不是混用 int 与 StringName：
##     混用键在字典里能跑，但 `describe()` 的读数与将来的存档都会变得难以阅读。
##
## 明确**不做**的：不管 UI、不管阳光怎么来、不管融合判定（C 阶段接入）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Plant = preload("res://gameplay/entities/plant.gd")
## 植物分层的清单（第 28 轮）：判据是"这一层空着吗、每格最多 4 株"
const PlantLayers = preload("res://core/plant_layers.gd")

## 种植成功（参数：植物节点、它用的数据）
signal planted(plant, data)

## 失败原因（国际化键，见 docs/GAME_DESIGN_DETAILED.md 11.1）
const KEY_INVALID_PLANT := "ui.planting.invalid_plant"
const KEY_INVALID_CELL := "ui.planting.invalid_cell"
const KEY_CELL_OCCUPIED := "ui.planting.cell_occupied"
const KEY_COOLING := "ui.planting.cooling"
const KEY_NOT_ENOUGH_SUN := "ui.planting.not_enough_sun"

## `card_slot` 的缺省值：**没有卡槽**（按植物 id 记冷却，见文件头）
const NO_CARD_SLOT := -1

var _grid_manager = null
var _plant_layer = null
var _sun_energy = null

## 场上所有活着的植物（死亡时移除）。
## 用它来响应"草坪位置变了"——第 15 轮实测的错位 bug：网格平移后植物还停在旧坐标。
var _plants: Array[Node] = []

## 冷却键 -> 剩余冷却（厘秒）。键见文件头（`"slot:N"` 或 `"plant:id"`）。
var _cooldowns: Dictionary = {}


func setup(grid_manager, plant_layer, sun_energy) -> void:
	_grid_manager = grid_manager
	_plant_layer = plant_layer
	_sun_energy = sun_energy
	# 草坪位置/尺寸变化时（换关卡、运行期切换基准分辨率）让植物重新贴回格位
	if not _grid_manager.layout_changed.is_connected(_on_layout_changed):
		_grid_manager.layout_changed.connect(_on_layout_changed)


## **按卡组播种"开局冷却进度"**（第 18 轮新增）。
##
## 业主原话：*"游戏开始时，并不是所有植物都是冷却完成的状态。所有的植物都应该拥有
## 一个新的浮点数变量（缺省值为 0.0），那就是目前已经冷却到的程度。例如 0.5 代表
## 从一半的时间开始冷却，1.0 代表游戏开始时就已经是冷却好的，0.0 代表游戏开始时
## 需要经历一个完整的冷却周期。向日葵的这个变量应该被向日葵自己覆写为 1.0
## （也就是说向日葵开局就能直接种，但豌豆射手还得等 5 秒）。坚果墙、冰冻生菜和
## 土豆地雷的这个变量应当被他们自己覆写为 0.5。所有其他植物都使用缺省值。"*
##
## 实现方式：把"已经走过的那一段"记成**剩余冷却**
## （剩余 = 总时长 × (1 − 进度)），这样冷却系统本身一行都不用改 ——
## 于是"开局进度"与"种下之后的冷却"走的是**同一套**倒计时，
## 卡牌上的秒数显示也自然一致。
##
## 进度为 0（缺省）时不写入字典，与"从未种过"完全等价（缺省即"要等一个整周期"）。
##
## ⚠ 卡槽序号 = **数组下标**（第 24 轮）：调用方给的就是"这一局带了哪几张卡"的**顺序**，
##   而那个顺序正是卡槽的显示顺序 / 冷却的键。因此这里直接用下标当卡槽序号。
func seed_initial_cooldowns(cards: Array) -> void:
	for i in cards.size():
		var data = cards[i]
		if data == null or data.cooldown_cs <= 0:
			continue
		var progress := clampf(float(data.cooldown_initial_progress), 0.0, 1.0)
		var remaining := int(round(float(data.cooldown_cs) * (1.0 - progress)))
		var key := _cooldown_key(data, i)
		if remaining > 0:
			_cooldowns[key] = remaining
		else:
			# 1.0 = 开局就能种：确保字典里没有残留
			_cooldowns.erase(key)


## 冷却的**键**（第 24 轮）：给了卡槽序号就按卡槽记（同类植物的两张卡各自独立），
## 否则按植物 id 记（调试路径 / 无卡槽调用，与第 23 轮之前的行为一致）。
func _cooldown_key(data: Resource, card_slot: int = NO_CARD_SLOT) -> String:
	if card_slot >= 0:
		return "slot:%d" % card_slot
	if data == null:
		return "plant:?"
	return "plant:%s" % str(data.id)


# ---------------------------------------------------------------------------
# 布局变化
# ---------------------------------------------------------------------------

## 网格平移/缩放后，把所有植物重新摆到它们各自格子的中心。
##
## 为什么必须做：植物的 `position` 是"种下那一刻"按格子中心算出来的世界坐标，
## 之后网格再变（切换基准分辨率会改变庭院锚点 → 草坪整体平移）它不会自己更新。
func _on_layout_changed() -> void:
	snap_plants_to_cells()


func snap_plants_to_cells() -> void:
	for plant in _plants:
		if is_instance_valid(plant):
			plant.position = _grid_manager.grid.cell_center(plant.cell.x, plant.cell.y)


# ---------------------------------------------------------------------------
# 冷却
# ---------------------------------------------------------------------------

## 由 Battle 每个物理步调用一次，cs = 1（1 物理步 = 1 厘秒）。
##
## 第 16 轮起它做两件事：
##   1. 推进所有冷却（原有职责）；
##   2. **推进场上所有植物的行为**（攻击 / 产阳光 / 武装 / 范围效果）。
##
## 为什么植物的推进放在这里而不是 Battle 自己遍历：种植管理器是**唯一**知道
## "场上有哪些植物"的对象（`_plants`），让 Battle 再维护一份列表会变成两处状态。
func tick(cs: int = 1) -> void:
	if cs <= 0:
		return
	for plant in _plants.duplicate():
		if is_instance_valid(plant):
			plant.tick(cs)
	if _cooldowns.is_empty():
		return
	for key in _cooldowns.keys():
		var remaining: int = _cooldowns[key] - cs
		if remaining <= 0:
			_cooldowns.erase(key)   # 冷却结束：从字典里去掉，等于 0
		else:
			_cooldowns[key] = remaining


func cooldown_remaining_cs(data: Resource, card_slot: int = NO_CARD_SLOT) -> int:
	if data == null:
		return 0
	return int(_cooldowns.get(_cooldown_key(data, card_slot), 0))


## 冷却进度（0 = 已就绪，1 = 刚开始冷却），供卡槽画遮罩用（B2）。
func cooldown_ratio(data: Resource, card_slot: int = NO_CARD_SLOT) -> float:
	if data == null or data.cooldown_cs <= 0:
		return 0.0
	return clampf(float(cooldown_remaining_cs(data, card_slot)) / float(data.cooldown_cs),
		0.0, 1.0)


func is_off_cooldown(data: Resource, card_slot: int = NO_CARD_SLOT) -> bool:
	return cooldown_remaining_cs(data, card_slot) <= 0


## **一键把所有植物的冷却清空**（第 19 轮业主新增的调试功能）。
##
## 业主原话：*"需要增加一个调试功能，按下某个键可以一键让所有植物瞬间冷却好
## （这是一个瞬时效果，再次种植植物时这个植物依然遵循原本的冷却规则）。"*
##
## 所以它就是"把冷却表清空"：种下之后 `_start_cooldown()` 照常从头计时，
## 规则一行都没改（不存在"被调试改坏的冷却"）。
##
## 返回被清掉的数量（供调试读数与自测断言）。
func finish_all_cooldowns() -> int:
	var cleared := _cooldowns.size()
	_cooldowns.clear()
	return cleared


# ---------------------------------------------------------------------------
# 种植
# ---------------------------------------------------------------------------

## 能不能种？返回 "" 表示可以，否则返回失败原因的国际化键。
func plantability(data: Resource, cell: Vector2i, card_slot: int = NO_CARD_SLOT) -> String:
	if data == null or data.cost <= 0:
		return KEY_INVALID_PLANT
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return KEY_INVALID_CELL
	if not cell_accepts(data, cell):
		return KEY_CELL_OCCUPIED
	return card_block_reason(data, card_slot)


## 这一格**能不能放下**这株植物（第 27 轮抽出的唯一入口；第 28 轮真正用上了）。
##
## ── 判据（第 28 轮起是"分层"的）─────────────────────────────
##   业主第 27 轮：*"同一个格子理论上最多可以种植 4 个植物"*；
##   第 28 轮做了南瓜头（外壳植物）之后这条规则真的生效了：
##     · 每格最多 `PlantLayers.MAX_PER_CELL`（4）株；
##     · **每一层最多一株** —— 同层已经有植物了就放不下（`plant_layer` 的清单
##       与啃食优先级见 `core/plant_layers.gd`）。
##   于是"普通植物 + 南瓜头"可以同格（主要 + 外壳），两株普通植物不行（都是主要）。
##
## ⚠ 判据只有这一个落点：种植流程（`plant()`）、卡槽 UI、失败提示都走它，
##   所以改规则不必碰那三处。
func cell_accepts(data: Resource, cell: Vector2i) -> bool:
	var layer: StringName = PlantLayers.MAIN
	if data != null:
		layer = PlantLayers.normalize(data.plant_layer)
	var occupants: Array = _grid_manager.occupants(cell.x, cell.y)
	if occupants.size() >= PlantLayers.MAX_PER_CELL:
		return false
	for occupant in occupants:
		if PlantLayers.layer_of(occupant) == layer:
			return false
	return true


## **只看卡牌本身**（不看格子）的可用性：返回 "" = 可用，否则是失败原因键。
## 卡槽 UI 用它决定"是否盖一层不可种植遮罩"。
func card_block_reason(data: Resource, card_slot: int = NO_CARD_SLOT) -> String:
	if data == null or data.cost <= 0:
		return KEY_INVALID_PLANT
	if not is_off_cooldown(data, card_slot):
		return KEY_COOLING
	if not _sun_energy.can_afford(data.cost):
		return KEY_NOT_ENOUGH_SUN
	return ""


func card_ready(data: Resource, card_slot: int = NO_CARD_SLOT) -> bool:
	return card_block_reason(data, card_slot) == ""


## 尝试种植。成功返回植物节点，失败返回 null（**不改动任何状态**）。
func plant(data: Resource, cell: Vector2i, card_slot: int = NO_CARD_SLOT) -> Node:
	if plantability(data, cell, card_slot) != "":
		return null

	var plant_instance := Plant.new()
	plant_instance.name = "Plant_%s_%d_%d" % [str(data.id), cell.x, cell.y]
	plant_instance.position = _grid_manager.grid.cell_center(cell.x, cell.y)
	# 与工程既有约定一致：setup() 必须在 add_child() 之前（add_child 会立即触发 _ready）
	plant_instance.setup(data, cell)
	plant_instance.died.connect(_on_plant_died)
	_plant_layer.add_child(plant_instance)
	# 第 16 轮：植物要能产阳光（向日葵），而阳光系统是 Battle 建立的东西。
	# 因此由持有它的本管理器在 add_child() 之后注入（见 Plant.attach_sun_energy 的注释）。
	plant_instance.attach_sun_energy(_sun_energy)
	_plants.append(plant_instance)

	_grid_manager.occupy(cell.x, cell.y, plant_instance)
	_sun_energy.spend(data.cost)
	_start_cooldown(data, card_slot)
	planted.emit(plant_instance, data)
	return plant_instance


func _start_cooldown(data: Resource, card_slot: int = NO_CARD_SLOT) -> void:
	if data.cooldown_cs > 0:
		_cooldowns[_cooldown_key(data, card_slot)] = data.cooldown_cs


## 植物死亡：把它自己从格位上摘掉（9 节 / B1 的约定：释放格位由管理器负责）。
##
## ⚠ **第 28 轮起不能清空整格**：同一格里可能还有别的植物（南瓜头 + 里面那一株），
##   因此只移除死掉的那一株（`remove_occupant`），剩下的照旧留在格位上。
func _on_plant_died(plant_node) -> void:
	_grid_manager.remove_occupant(plant_node.cell.x, plant_node.cell.y, plant_node)
	_plants.erase(plant_node)


# ---------------------------------------------------------------------------
# 铲子（第 32 轮，路线图 B5）
# ---------------------------------------------------------------------------

## **铲掉某一格里"最先被啃的那一株"**（业主第 32 轮）。
##
## ── 业主的规格 ──────────────────────────────────────────────
##   *"选中铲子时，玩家点击一个植物可以把这个植物直接铲除（如果一格里有多个植物，
##   那么铲掉的是最先被吃掉的植物）。"*
##   *"使用铲子不花费阳光，铲子也没有冷却时间限制。"*
##
## ── 为什么落在本文件 ────────────────────────────────────────
##   本文件是"植物与格位之间发生了什么"的**规则层**（见文件头），
##   "哪一格上有哪些植物、谁先被啃"只有它和 `GridManager` 知道；
##   而"玩家现在举着铲子没有"属于 UI 状态，留在 `Battle` 里。于是职责是这样切的：
##     `Battle`：玩家点了哪一格、要不要收起铲子；
##     本函数：那一格到底挖掉谁。
##
## ── "最先被吃掉的"用的是哪一套判据 ──────────────────────────
##   与僵尸挑啃食目标**完全同一套**（`core/plant_layers.gd` 的 `BITE_ORDER`：
##   外壳 > 悬浮 > 主要 > 底座）—— 因此"铲掉的那一株"与"僵尸最先啃的那一株"
##   在结构上不可能出现分歧（同层多株时两者都用同一个排序函数）。
##
## ⚠ 铲除**不花阳光、不进冷却**：本函数根本不碰 `_sun_energy` 与 `_cooldowns`。
##
## 返回被铲掉的植物节点；那一格没有可铲的东西时返回 null（什么都不改）。
func remove_plant(cell: Vector2i) -> Node:
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return null
	var candidates: Array = []
	for occupant in _grid_manager.occupants(cell.x, cell.y):
		if occupant == null or not is_instance_valid(occupant):
			continue
		if occupant.has_method("is_alive") and not occupant.is_alive():
			continue
		# 只认"能被铲掉的东西"（将来的花盆 / 墓碑之类若也要能铲，给它们实现 dig_up() 即可）
		if not occupant.has_method("dig_up"):
			continue
		candidates.append(occupant)
	if candidates.is_empty():
		return null
	var ordered: Array = PlantLayers.sort_by_bite_priority(candidates)
	var target: Node = ordered[0]
	if not target.dig_up():
		return null
	# ⚠ 这里**不**自己调 `_on_plant_died()`：`dig_up()` 走的是正常死亡路径，
	#   会发 `died`，而它已经接在本管理器的 `_on_plant_died()` 上（格位由那一侧释放）。
	#   手工再摘一次会让"同一株被移除两次"。
	return target


## 场上活着的植物数量（调试 / 自测用）
func plant_count() -> int:
	return _plants.size()


## 场上活着的植物列表（只读用途；不要改它）
func plants() -> Array[Node]:
	return _plants


## **登记一株"从外部直接生成"的植物**（第 17 轮，临时调试用）。
##
## 为什么需要它：`gameplay/debug_zombie_spawner.gd` 的 `--stage-demo` 要摆一个
## 可复现的特定场景，而走 `plant()` 会受"阳光够不够 / 冷却"影响
## （实测只种下了前两株，后面三株静默失败）。
## 因此那个入口直接建实体，再调本函数把它登记进来，这样
## `plants()` / 布局平移 / 清场都能像正常种下的植物一样对待它。
##
## 正式游戏里**没有任何调用方**：真实放置一律走 `plant()`。
## G4 阶段删除 `debug_zombie_spawner.gd` 时一并删掉本函数。
func register_external_plant(plant) -> void:
	if plant == null or _plants.has(plant):
		return
	if not plant.died.is_connected(_on_plant_died):
		plant.died.connect(_on_plant_died)
	_plants.append(plant)


## 植物层的引用（临时调试用：`--stage-demo` 要往同一个层里加植物）。
func plant_layer():
	return _plant_layer


## 调试显示用
func describe() -> String:
	var parts := PackedStringArray()
	for key in _cooldowns.keys():
		parts.append("%s:%d" % [str(key), int(_cooldowns[key])])
	return "cooldowns{%s}" % ",".join(parts)
