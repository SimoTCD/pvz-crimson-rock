extends Node

## **叶绿素效果：扔出一颗地雷土豆**（第 50 轮新增；土豆地雷）。
##
## ── 业主第 50 轮的规格（原文，逐条对应到代码）────────────────
##   *"当它被给予 plant food 时，它进入持续 75 厘秒的叶绿素时间。在叶绿素时间开始
##   的那一刻，土豆地雷会立即准备完毕。"*
##     -> `begin()` 里调 `Plant.arm_immediately()`。
##
##   *"在叶绿素时间期间，土豆地雷会在叶绿素时间的第 25 厘秒进行一次如下行为：
##   遍历场上的每一个格子是否可以合法地种植土豆地雷。如果没有合法的格子，那么什么都
##   不做。"*
##     -> `_tick()` 里到达 `plant_food_action_cs` 时调 `choose_target_cell()`；
##        判据是 `Planting.cell_accepts()`（"这一格放得下这一株吗"的唯一入口）。
##
##   *"否则，选择一个合法的格子（选择的原则是：如果场上没有僵尸，那么土豆地雷会随机
##   选择场上的一个合法的格子，优先选择尽可能靠右的格子；否则，土豆地雷会选择
##   「上面的僵尸的本体连同他们装备着的防具的生命值之和」最大的格子，如果有多个格子
##   并列最大那么就选取其中最靠左的，如果有多个格子并列最靠左那就随机选择其中一个）"*
##     -> `choose_target_cell()`（纯函数式，不碰任何节点，因此自测可以直接喂假数据）。
##
##   *"并立即朝那个格子的正中心投掷一颗地雷土豆……（地雷土豆不是子弹，它不会击中僵尸）"*
##     -> 生成 `gameplay/entities/tossed_object.gd`（不是 `Projectile`）。
##        弹道用 `core/projectile_ballistics.gd` 的 `lobbed_spec()` ——
##        与卷心菜投手**同一套**公式，只是 `impact_haste` 取业主给的参考值（1.25）。
##
##   *"一颗地雷土豆在落地后会立即消失，并在延迟 25 秒后在那个格子上生成……
##   一个新的土豆地雷（如果那个格子届时已经变得不合法，那就不生成新的土豆地雷）。
##   以此法生成的土豆地雷在被生成后会立刻准备完毕，除此之外都和正常的土豆地雷相同。"*
##     -> 全部在 `TossedObject` 里（它是那个 25 秒计时器本身），
##        本模块不参与"25 秒之后"的事 —— 因为那时叶绿素时间早结束了。
##
## ── 为什么"选格子"是一个不碰节点的函数 ──────────────────────
##   它是本效果里唯一有判断逻辑的部分（右/左/随机/血量总和），
##   而"场上有什么"随时会变。把它写成"吃两份纯数据（合法格子列表、僵尸列表）"
##   的函数，自测就能用假僵尸把四条规则逐条钉住，不需要真战斗场景。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const TossedObject = preload("res://gameplay/entities/tossed_object.gd")
const ProjectileBallistics = preload("res://core/projectile_ballistics.gd")

## 乱数种子的固定盐（同一格、同一局的"随机"可复现；与齐射同一个做法）
const RNG_SALT := 20240502

## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 关键时刻的"扔"做过了没有
var _thrown: bool = false
## 本效果一共扔了几颗（调试 / 自测用）
var throw_count: int = 0
## 上一次选中的格子（-1,-1 = 没选 / 没有合法格子）
var last_target_cell := Vector2i(-1, -1)
## 最近一次扔出去的地雷土豆（自测用）
var last_tossed = null

var _plant = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_thrown = false
	throw_count = 0
	last_target_cell = Vector2i(-1, -1)
	last_tossed = null
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed_for_plant()
	# 业主："在叶绿素时间开始的那一刻，土豆地雷会立即准备完毕。"
	if _plant != null and is_instance_valid(_plant) \
			and _plant.has_method("arm_immediately"):
		_plant.arm_immediately()


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _thrown or _plant == null or not is_instance_valid(_plant):
		return
	if not _plant.is_alive():
		return
	_elapsed_cs += cs
	var action_cs: int = int(_plant.data.plant_food_action_cs)
	if _elapsed_cs < action_cs:
		return
	_thrown = true
	_do_throw()


## 时刻到了：选格子 + 扔
func _do_throw() -> void:
	var grid_host = _plant.find_grid_host()
	var planting = _plant.find_planting()
	if grid_host == null or planting == null:
		return
	var legal := legal_cells(grid_host.grid, planting)
	if legal.is_empty():
		return          # 业主："如果没有合法的格子，那么什么都不做"
	var target: Vector2i = choose_target_cell(legal, _zombies(), _rng)
	last_target_cell = target
	if target.x < 0:
		return
	_throw_at(target, grid_host, planting)


# ---------------------------------------------------------------------------
# 选格子（**纯函数式**：不碰节点，自测可直接喂假数据）
# ---------------------------------------------------------------------------

## **场上所有"可以合法地种植这一株"的格子**（按行优先顺序：先 y 后 x）。
##
## 判据只有一处：`Planting.cell_accepts()` —— 与玩家种植时**完全同一条规则**
## （可自由种植 / 分层 / 每格最多 4 株）。因此"土豆地雷能种的地方"与
## "玩家能种土豆地雷的地方"在结构上不可能出现分歧。
func legal_cells(grid, planting) -> Array:
	var result: Array = []
	if grid == null or planting == null or _plant == null or _plant.data == null:
		return result
	for y in grid.rows:
		for x in grid.cols:
			var cell := Vector2i(x, y)
			if planting.cell_accepts(_plant.data, cell):
				result.append(cell)
	return result


## **在合法格子里选一个**（业主给的四条规则，按顺序）。
##
##   1. 场上**没有僵尸** -> 在"最靠右的那一列"里随机一个
##      （业主："优先选择尽可能靠右的格子"）。
##   2. 有僵尸 -> 取"该格上所有僵尸（本体 + 全部防具）生命值之和"最大的格子；
##   3. 并列最大 -> 取其中**最靠左**的（x 最小）；
##   4. 仍然并列（同一列的不同行）-> **随机**一个。
##
## `zombies` 的每一项需要有 `position`、`health`、`armors`（僵尸实体就满足）。
## `last_target_cell` 之外不产生副作用；随机数从传入的 `rng` 取（可复现）。
func choose_target_cell(legal: Array, zombies: Array, rng) -> Vector2i:
	if legal.is_empty():
		return Vector2i(-1, -1)
	if zombies.is_empty():
		var max_x: int = -2147483648
		for cell in legal:
			max_x = maxi(max_x, int(cell.x))
		var rightmost: Array = []
		for cell in legal:
			if int(cell.x) == max_x:
				rightmost.append(cell)
		return _pick_random(rightmost, rng)
	return _pick_lowest_leftmost(legal, zombies, rng)


## "有僵尸"时的两级筛选（并列最大 -> 并列最左 -> 随机）
func _pick_lowest_leftmost(legal: Array, zombies: Array, rng) -> Vector2i:
	var best_total: int = -2147483648
	var best: Array = []
	for cell in legal:
		var total := cell_health_total(cell, zombies)
		if total > best_total:
			best_total = total
			best = [cell]
		elif total == best_total:
			best.append(cell)
	var min_x: int = 2147483647
	for cell in best:
		min_x = mini(min_x, int(cell.x))
	var leftmost: Array = []
	for cell in best:
		if int(cell.x) == min_x:
			leftmost.append(cell)
	return _pick_random(leftmost, rng)


## 某一格上所有僵尸的"本体 + 防具"生命值之和
func cell_health_total(cell: Vector2i, zombies: Array) -> int:
	var total: int = 0
	for zombie in zombies:
		if zombie == null or not is_instance_valid(zombie):
			continue
		if _cell_of(zombie) != cell:
			continue
		total += int(zombie.health)
		# 防具实例列表（僵尸身上的每一件，含已经碎掉的 —— 碎掉的 health = 0，加不加都一样）
		var armors: Array = zombie.armors if zombie.get("armors") != null else []
		for armor in armors:
			if armor != null and is_instance_valid(armor):
				total += int(armor.health)
	return total


## 僵尸当前在哪一格（**用身体中心**：与 `Plant.zombie_cell()` 同一个口径）。
func _cell_of(zombie) -> Vector2i:
	return _plant.zombie_cell(zombie)


func _pick_random(cells: Array, rng) -> Vector2i:
	if cells.is_empty():
		return Vector2i(-1, -1)
	if cells.size() == 1 or rng == null:
		return cells[0]
	return cells[int(rng.randi_range(0, cells.size() - 1))]


func _zombies() -> Array:
	if _plant == null or not is_instance_valid(_plant):
		return []
	var manager = _plant.find_zombie_manager()
	if manager == null:
		return []
	return manager.zombies()


# ---------------------------------------------------------------------------
# 扔
# ---------------------------------------------------------------------------

## 建一颗地雷土豆并朝 `cell` 的正中心扔过去。
##
## ⚠ 它必须活在**子弹层**里、并且由 `ProjectileManager` 每步推进 ——
##   因为"落地后 25 秒才生成"远远晚于叶绿素时间结束（75 厘秒），
##   本模块到那时早就不再被 `Plant.tick()` 调用了。
func _throw_at(cell: Vector2i, grid_host, planting) -> void:
	var manager = _plant.find_projectile_manager()
	if manager == null or manager.projectile_layer == null:
		return          # 无头单测没有子弹层：安静地不扔（选格子的规则仍可单独断言）
	var grid = grid_host.grid
	var to_point: Vector2 = grid.cell_center(cell.x, cell.y)
	var from_point: Vector2 = _plant.position
	var toss_spec := ProjectileBallistics.lobbed_spec(
		from_point, to_point, float(_plant.data.plant_food_impact_haste))
	var tossed := TossedObject.new()
	throw_count += 1
	tossed.name = "MinePotato_%d" % throw_count
	tossed.setup(from_point, to_point, toss_spec, _plant.data, cell,
		int(_plant.data.plant_food_spawn_delay_cs), planting, grid_host)
	manager.projectile_layer.add_child(tossed)
	# "不是子弹，但需要逐厘秒推进"的唯一登记处（见 ProjectileManager.register_extra）
	if manager.has_method("register_extra"):
		manager.register_extra(tossed)
	last_tossed = tossed


func _seed_for_plant() -> int:
	if _plant == null:
		return RNG_SALT
	var value := absi(int(_plant.cell.x) * 73856093 ^ int(_plant.cell.y) * 19349663)
	value = value ^ RNG_SALT
	return value if value != 0 else RNG_SALT


## 调试显示用
func describe() -> String:
	return "mine_toss thrown=%s count=%d target=(%d,%d)" % [
		str(_thrown), throw_count, last_target_cell.x, last_target_cell.y]
