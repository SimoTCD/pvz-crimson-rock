extends Node2D

## 植物实体（路线图 B1 + 第 16 轮的行为分派）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 记住自己用的是哪份 `PlantData`、站在哪个格位；
##   2. 持有生命值，并用 `core/damage.gd` 结算受到的伤害（3.1 / 3.3）；
##   3. 生命值降到 0 或以下时发出 `died` 并自己消失（格位的释放由种植管理器负责）；
##   4. **按数据里的行为开关装配子系统**（第 16 轮新增，见下）；
##   5. 自己实现两个"只是本地计时器"的行为：**武装状态机**与**产阳光**。
##
## ── 行为分派：为什么是"开关 + 通用行为模块"，而不是"每种植物一个类"──
##   设计文档要求"不把具体植物硬编码进玩法脚本"（PROJECT_RULES 的架构一节）。
##   做法分两层：
##     - **通用行为**写在 `gameplay/plant_behaviors/*.gd` 里，**只认数据、不认植物 id**；
##     - **每株植物用哪几套**由 `PlantData.behaviors` 声明（**数据**，不是代码），
##       且**开关名 = 行为脚本的文件名**（见 `core/data/plant_data.gd` 的注释）。
##   于是"再加一株会平射的植物"只改 `.tres`；只有"结构上全新的行为"才加一个模块。
##
## ── 两个内建行为为什么不各开一个文件 ────────────────────────
##   `sun_produce`（向日葵）与"武装状态机"（土豆地雷）都只是**本地的整数计时器**，
##   十几行就写完了；为了它们各开一个文件反而让"这个植物会做什么"分散在两处。
##   判据：行为是否只依赖自己的数据与计时器 -> 内建；是否要与别的系统打交道
##   （子弹、僵尸、范围）-> 独立模块。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   - 不处理融合（C 阶段：融合是种植流程的分支，不是植物自己的事）；
##   - 不认识关卡与 UI；
##   - 不认识具体僵尸：行为模块通过战斗场景拿 `ZombieManager` / `ProjectileManager`
##     （见 `find_zombie_manager()` 的注释），本类只负责把 `tick()` 转下去。
##
## 表现层：挂一个 `gameplay/placeholder_visual.gd` 占位图形（12.6），
## 尺寸取自 `data.box_size()`。真实美术接入时只换这一个子节点（G1）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Damage = preload("res://core/damage.gd")
const EntityStatus = preload("res://core/entity_status.gd")
## 从任意节点找到战斗场景里的管理器（第 16 轮抽出的统一实现）
const BattleScene = preload("res://gameplay/battle_scene.gd")

## 死亡时发出（参数是自己）。种植管理器收到后释放格位。
## 注意：本节点随后会 queue_free()，因此接收方必须在这一帧内读走需要的东西。
signal died(plant)

## 行为模块所在的目录（**开关名 = 文件名**）
const BEHAVIOR_DIR := "res://gameplay/plant_behaviors/"

## 这一株植物用的数据（PlantData）
var data: Resource = null
## 所在格位（地格坐标，见 1.1.1）
var cell := Vector2i(-1, -1)

var health: int = 0
var max_health: int = 0

## **已武装**（土豆地雷）：种下后经过 `data.activation_delay_cs` 变为 true。
## 没有武装概念的植物一开始就是 true。
var armed: bool = true
## 武装完成的剩余厘秒（仅调试显示用）
var arm_remaining_cs: int = 0

## 已经对范围内生效过（保证"种下即生效"与"被啃食触发"不会重复生效）
var exploded: bool = false

## 已装配的行为模块
var _behaviors: Array = []
## 阳光产出的计时器（厘秒）
var _sun_timer_cs: int = 0
## 阳光系统（产阳光用；由种植管理器注入，可为 null）
var _sun_energy = null

var _visual = null


## 由种植管理器在 add_child() **之前**调用。
func setup(plant_data: Resource, cell_xy: Vector2i) -> void:
	data = plant_data
	cell = cell_xy
	max_health = data.health if data != null else 0
	health = max_health
	_build_visual()
	_setup_behaviors()


## 由种植管理器在 add_child() **之后**调用：注入"阳光系统"这个外部依赖。
##
## 为什么放到 add_child() 之后：产阳光要用 `core/sun_energy.gd`，而它是 Battle
## 建立的东西；种植管理器持有它，因此由它转发。行为模块需要的僵尸 / 子弹管理器
## 通过战斗场景拿（见 `find_*` 系列），这样无头测试里没有完整战斗场景也不会报错。
func attach_sun_energy(sun_energy_ref) -> void:
	_sun_energy = sun_energy_ref


func is_alive() -> bool:
	return health > 0


## 剩余生命值比例（0 ~ 1）。分段外观（D7）与血条都会用到。
func health_ratio() -> float:
	if max_health <= 0:
		return 0.0
	return clampf(float(health) / float(max_health), 0.0, 1.0)


## 受到一次伤害，返回**结算出的伤害**（已过抗性 / 易伤 / 免疫，见 core/damage.gd）。
##
## 注意两点：
##   - 免疫或抗性吃光时返回 0（不会变成治疗）；
##   - 返回值**可能大于剩余生命值**（超杀，例如 285 血挨 10000 点伤害返回 10000）。
##     要判断死没死请用 `is_alive()`，不要拿返回值和血量比较。
##
## `damage_type = &""` 表示"无类型的啃食"：僵尸啃植物不走抗性体系
## （僵尸数据里没有伤害类型字段），空类型在任何抗性表里都查不到 -> 吃满伤害。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0) -> int:
	if not is_alive():
		return 0
	var actual := Damage.resolve(raw_damage, damage_type, resistance_penetration, data)
	if actual <= 0:
		return 0
	health = maxi(0, health - actual)   # 3.1：降至 0 或以下即死亡
	if health <= 0:
		_die()
	return actual


## 治疗（将来的效果与融合可能用到）。
func heal(amount: int) -> void:
	if amount <= 0 or not is_alive():
		return
	health = mini(max_health, health + amount)


## 调试用：直接杀死。
func kill() -> void:
	if not is_alive():
		return
	health = 0
	_die()


# ---------------------------------------------------------------------------
# 推进（由 Battle 每个物理步遍历场上植物调用一次，1 物理步 = 1 厘秒）
# ---------------------------------------------------------------------------

func tick(cs: int = 1) -> void:
	if cs <= 0 or not is_alive() or data == null:
		return
	_tick_arm(cs)
	_tick_sun_produce(cs)
	for behavior in _behaviors:
		if behavior != null and is_instance_valid(behavior):
			behavior.tick(cs)


# ---------------------------------------------------------------------------
# 内建行为：武装状态机（土豆地雷）
# ---------------------------------------------------------------------------

func _tick_arm(cs: int) -> void:
	if armed:
		return
	arm_remaining_cs = maxi(0, arm_remaining_cs - cs)
	if arm_remaining_cs <= 0:
		armed = true
		_sync_armed_visual()


# ---------------------------------------------------------------------------
# 内建行为：产阳光（向日葵）
# ---------------------------------------------------------------------------

func _tick_sun_produce(cs: int) -> void:
	if data.sun_produce_amount <= 0 or data.sun_produce_interval_cs <= 0:
		return
	_sun_timer_cs += cs
	while _sun_timer_cs >= data.sun_produce_interval_cs:
		_sun_timer_cs -= data.sun_produce_interval_cs
		_produce_sun()


## 产一次阳光：把 `sun_produce_amount` 点**阳光进度**加进阳光系统。
##
## 为什么加"进度"而不是直接 `sun += n`：见 `core/data/plant_data.gd` 的
## "阳光产出"一节的完整理由（单位换算 + 溢出结转 + 夜晚速率 0 时的行为）。
## 这里只强调一点：**本函数不碰 `sun`**，阳光的唯一出口是 `core/sun_energy.gd`。
func _produce_sun() -> int:
	if _sun_energy == null or not is_instance_valid(_sun_energy):
		return 0
	return _sun_energy.add_progress(data.sun_produce_amount)


## 距离下一次产阳光还有多少厘秒（调试显示 / 断言用）
func sun_produce_remaining_cs() -> int:
	if data == null or data.sun_produce_interval_cs <= 0:
		return 0
	return maxi(0, data.sun_produce_interval_cs - _sun_timer_cs)


# ---------------------------------------------------------------------------
# 范围效果（由行为模块或"被啃食"调用）
# ---------------------------------------------------------------------------

## 对范围内的僵尸生效（伤害 / 冻结，按 `area_effect`），然后按
## `area_consumes_self` 决定是否自毁。返回受影响的僵尸数量。
##
## 由 `plant_behaviors/area_effect.gd` 与 `plant_behaviors/contact_trigger.gd`
## （都通过 `trigger_area_effect()`）以及 `take_eaten()` 调用；
## `exploded` 标志保证只生效一次。
func trigger_area_effect() -> int:
	if exploded or data == null or not data.has_area_effect():
		return 0
	var affected := _area_effect_apply()
	exploded = true
	if data.area_consumes_self and is_alive():
		# 自毁要走正常的死亡路径（发 died -> 释放格位），不能直接 queue_free
		health = 0
		_die()
	return affected


## **被啃食时**的钩子：僵尸每咬一口都会调它（见 `gameplay/entities/zombie.gd` 的 `_eat`）。
##
## 声明了 `eaten_trigger` 行为的植物在这里对范围生效（原版：冰冻生菜被咬到的瞬间
## 冻住僵尸），并按 `area_consumes_self` 决定是否自毁。
## 注意顺序：僵尸先扣血（走 `take_damage`），再调本函数——因此"最后一口咬死它"
## 与"它临死前冻住你"的先后是确定的（先掉血、再生效）。
func take_eaten() -> void:
	if data == null or not data.has_behavior(data.BEHAVIOR_EATEN_TRIGGER):
		return
	if data.eaten_trigger_on_damage:
		trigger_area_effect()
	# 没死的情况：若设计上要求"必须被吃掉才生效"，这里就什么都不做，僵尸继续啃。
	# 死了的情况由 `_die()` 收尾，格位由种植管理器释放。
	if not is_alive() and data.eaten_trigger_on_death:
		trigger_area_effect()


# ---------------------------------------------------------------------------
# 表现与生命周期
# ---------------------------------------------------------------------------

func describe() -> String:
	var id_text := str(data.id) if data != null else "?"
	return "%s @(%d,%d) hp=%d/%d armed=%s" % [
		id_text, cell.x, cell.y, health, max_health, str(armed)]


func describe_behavior() -> String:
	if data == null:
		return "?"
	return data.describe_behavior()


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 名字走国际化键（11.1）；尺寸来自数据（`box_size()`：植物直接读 body_size）
	_visual.configure(PlaceholderVisual.CATEGORY_PLANT, tr(data.name_key), data.box_size())
	add_child(_visual)
	_sync_armed_visual()


## 未武装时把占位图形调暗（土豆地雷"埋着、还没准备好"的视觉提示）。
## 真实美术接入后换成"埋在地里的贴图"（G1）。
func _sync_armed_visual() -> void:
	if _visual == null:
		return
	var base: Color = PlaceholderVisual.style_for(PlaceholderVisual.CATEGORY_PLANT)["color"]
	_visual.fill_color = base if armed else base.darkened(0.55)
	_visual.queue_redraw()


func _die() -> void:
	exploded = true
	died.emit(self)
	# 自己收拾自己；格位的释放由种植管理器在 died 回调里做。
	queue_free()


# ---------------------------------------------------------------------------
# 行为装配
# ---------------------------------------------------------------------------

func _setup_behaviors() -> void:
	_behaviors.clear()
	if data == null:
		return

	# 武装状态机：`activation_delay_cs > 0` 就表示"这个植物要花时间武装自己"
	armed = true
	arm_remaining_cs = 0
	if data.has_arming():
		armed = false
		arm_remaining_cs = data.activation_delay_cs

	# 阳光产出计时器：第一次是否要等一个完整周期，由数据的
	# `sun_first_produce_immediate` 决定（缺省 false = 等一个完整周期，原版行为）
	_sun_timer_cs = 0
	if data.sun_first_produce_immediate:
		_sun_timer_cs = maxi(0, data.sun_produce_interval_cs)

	# 通用行为模块：**开关名 = 文件名**
	for token in data.behaviors:
		var path: String = BEHAVIOR_DIR + String(token) + ".gd"
		if not ResourceLoader.exists(path):
			push_warning("植物 %s 声明了未知行为开关 %s（找不到 %s）" % [
				str(data.id), str(token), path])
			continue
		var script: GDScript = load(path)
		var behavior = script.new()
		behavior.name = String(token)
		# ⚠ 必须"延迟添加"而**不是**直接 `add_child()`：`setup()` 是在调用方
		#   `add_child(植物)` **之前**被调的（工程既有约定），此时植物还没进场景树，
		#   直接 add_child 会报 "Parent node is busy setting up children"。
		# ⚠ 但**不能假定**调用方会先等一帧：实测（第 16 轮）`setup()` 之后紧跟一句
		#   `plant.tick(...)` 时，延迟添加尚未执行 -> 行为模块的 `_ready()` 没跑 ->
		#   `_plant` 还是 null -> 平射 / 接触触发**安静地什么都不做**
		#   （症状：豌豆射手一枪不发）。因此每个行为模块在 `tick()` 里都会
		#   `_ensure_plant()` 兜一次底（见 `gameplay/plant_behaviors/*.gd`）。
		add_child.call_deferred(behavior)
		_behaviors.append(behavior)


# ---------------------------------------------------------------------------
# 范围效果的实际结算
# ---------------------------------------------------------------------------

## 找出范围内的僵尸并施加效果。返回受影响的数量。
##
## ── 范围的定义（第 16 轮实测修正，重要）────────────────────
##   `PlantData.area_radius_cells` = **允许的格距**（上下左右 + 斜角，跨行）：
##
##     格距 = max(|Δ列|, |Δ行|)   <=   max(1, area_radius_cells)
##
##   为什么有个 `max(1, ...)` 的**下限**：地雷 / 生菜这类"踩上去才炸"的植物，
##   打到的东西**至少**要包括"紧挨着自己那一格"。原因是僵尸的判定用的是**前缘**
##   （见 `gameplay/entities/zombie.gd`），它的身体中心几乎总是落在**相邻格**，
##   所以"只打自己这一格"在实战里等价于"永远打不到任何东西"。
##
##   因此：
##     area_radius_cells = 0 与 1  -> 都打到 3x3（自己这一格 + 周围一圈）
##     area_radius_cells = 2      -> 打到 5x5
##
##   ⚠ 这里改过两次，两次都被无头自测抓到：
##     第一次写成 `|Δ| <= N`，于是 N = 0 时只有"僵尸中心正好落在这一格"才命中
##     -> **土豆地雷永远炸不到东西**；
##     第二次写成 `|Δ| <= N + 1`，于是 N = 1 时范围变成 5x5
##     -> **冰冻生菜冻到了 2 格外的僵尸**。
##   现在这条规则同时满足"地雷炸得到踩上来的僵尸"与"生菜只冻周围 3x3"。
func _area_effect_apply() -> int:
	var zombie_manager = find_zombie_manager()
	if zombie_manager == null:
		return 0
	# 至少 1（见上面的下限说明）
	var reach: int = maxi(1, data.area_radius_cells)
	# 先把范围内的目标收进一个数组，避免同一只僵尸被重复施加
	var targets: Array = []
	for zombie in zombie_manager.zombies():
		if zombie == null or not is_instance_valid(zombie):
			continue
		if not zombie.is_alive():
			continue
		var z_cell: Vector2i = zombie_cell(zombie)
		if z_cell.x < 0:
			continue
		if absi(z_cell.x - cell.x) > reach:
			continue
		if absi(z_cell.y - cell.y) > reach:
			continue
		if data.area_same_row_only and z_cell.y != cell.y:
			continue
		targets.append(zombie)
	var affected := 0
	for zombie in targets:
		if _apply_area_to(zombie):
			affected += 1
	return affected


## 对这一只僵尸施加范围效果。返回 true 表示"确实影响了它"。
func _apply_area_to(zombie) -> bool:
	var did_something := false
	if data.area_effect == data.AREA_EFFECT_DAMAGE \
			or data.area_effect == data.AREA_EFFECT_DAMAGE_AND_FREEZE:
		if data.damage > 0:
			zombie.take_damage(data.damage, data.damage_type, data.resistance_penetration)
			did_something = true
	if data.area_effect == data.AREA_EFFECT_FREEZE \
			or data.area_effect == data.AREA_EFFECT_DAMAGE_AND_FREEZE:
		if data.freeze_duration_cs > 0 and zombie.has_method("apply_status"):
			zombie.apply_status(EntityStatus.FROZEN, data.freeze_duration_cs)
			did_something = true
	return did_something


## 僵尸当前在哪一格（用身体中心换算）。
## 范围效果必须按"格"判断（冰冻生菜要跨行），不能靠 x 的大小比较。
func zombie_cell(zombie) -> Vector2i:
	var grid_host = find_grid_host()
	if grid_host == null:
		return Vector2i(-1, -1)
	return grid_host.grid.world_to_cell(zombie.position)


# ---------------------------------------------------------------------------
# 外部依赖的查找（为什么不把引用一层层传下来）
# ---------------------------------------------------------------------------
##
## 植物是被"种植管理器"生成的。若为了让冰冻生菜能冻结僵尸、让豌豆射手能发射子弹，
## 就把 ZombieManager / ProjectileManager 一路塞进种植管理器，那么种植管理器会
## 凭空多出两个和它职责无关的依赖（PROJECT_RULES："不要引入不必要的复杂度"）。
##
## 因此改成**按需查找**，实现在 `gameplay/battle_scene.gd`——那是第 16 轮从本文件
## 抽出来的统一实现：调试生成器（`gameplay/debug_zombie_spawner.gd`）也要同一套查找，
## 而它踩过"只查 current_scene 导致在 main.tscn 里找不到 Battle"的坑。
## 无头测试里没有完整战斗场景时这些函数返回 null，行为会**安静地什么都不做**
## （因此这些逻辑的单测要直接调行为模块的接口，而不是绕过它）。

## 战斗场景里的 ZombieManager（范围效果 / 平射的目标判定用）
##
## 这里**校验接口**（`zombies_in_row`）而不只是"属性非 null"：属性名对得上、
## 但对象不是僵尸管理器时，后面会调到一个不存在的方法。第 16 轮实测过这种情形
## （自测的替身场景把一个 manager 挂错了属性），症状是**几千条 SCRIPT ERROR 刷屏**、
## 而断言只显示"一枪不发"。宁可在这里早报一次错。
func find_zombie_manager():
	var manager = BattleScene.find_owner(self, "zombie_manager")
	if manager != null and not manager.has_method("zombies_in_row"):
		push_error("植物 %s 找到的 zombie_manager（%s）没有 zombies_in_row()，请检查战斗场景接线" % [
			str(data.id) if data != null else "?", str(manager)])
		return null
	return manager


## 战斗场景里的 ProjectileManager（平射发射子弹用）
func find_projectile_manager():
	var manager = BattleScene.find_owner(self, "projectile_manager")
	if manager != null and not manager.has_method("fire"):
		push_error("植物 %s 找到的 projectile_manager（%s）没有 fire()，请检查战斗场景接线" % [
			str(data.id) if data != null else "?", str(manager)])
		return null
	return manager


## 战斗场景里的 GridManager（格位换算用）
func find_grid_host():
	return BattleScene.find_owner(self, "grid_manager")


## 当前场景是不是战斗场景（判据见 `gameplay/battle_scene.gd`）
func find_battle():
	return BattleScene.find_battle(self)
