extends Node2D

## 植物实体（路线图 B1；第 16 轮加行为分派，第 17 轮加亡语 / 状态 / 显示）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 记住自己用的是哪份 `PlantData`、站在哪个格位；
##   2. 持有生命值与**状态表**（寒冷 / 冻结），用 `core/damage.gd` 结算受到的伤害；
##   3. 生命值降到 0 或以下时发出 `died` 并自己消失（格位的释放由种植管理器负责）；
##   4. **死亡时结算亡语**（第 17 轮，业主明确要求：亡语对**任何**死因都生效）；
##   5. 按数据里的**行为开关**装配子系统（第 16 轮的机制，第 17 轮沿用）；
##   6. 自己实现两个"只是本地计时器"的行为：**武装状态机**与**产阳光**。
##
## ── 亡语（deathrattle）──────────────────────────────────────
##   业主：**当一个生物因任何原因而死亡时，其亡语效果会被触发。**
##
##   落地点就是本文件的 `_die()`：**所有**死亡路径都走它
##   （`take_damage()` 打到 0、`kill()`、`pre_cast` 的前摇结束），
##   因此"被啃死"与"被炸死/自爆"的亡语行为完全一致 —— 这正是土豆地雷需要的
##   （业主：碰到敌人 -> 前摇 -> 杀死自身 -> 亡语炸开；
##   而如果它在准备好之前就被啃死，亡语同样会炸）。
##
## ── 状态与伤害的关系（第 17 轮原则）─────────────────────────
##   伤害**不造成也不解除**状态。唯一看似例外的是"受到火焰伤害时解除寒冷/冻结"，
##   而它由**状态自己**定义（`core/entity_status.gd` 的 `REMOVED_BY_DAMAGE_TYPES`）。
##   因此本文件里看不到任何 `if damage_type == FIRE` 之类的东西。
##
## ── 行为分派：开关 + 通用行为模块 ───────────────────────────
##   通用行为写在 `gameplay/plant_behaviors/*.gd`，**只认数据、不认植物 id**；
##   每株植物用哪几套由 `PlantData.behaviors` 声明，**开关名 = 行为脚本的文件名**。
##   于是"再加一株会平射的植物"只改 `.tres`；只有"结构上全新的行为"才加一个模块。
##
## ── 表现层 ──────────────────────────────────────────────────
##   两个子节点：
##     - `Visual`（`gameplay/placeholder_visual.gd`）：占位图形，真实美术接入后替换（G1）；
##     - `HealthLabels`（`ui/creature_health_label_node.gd`）：生命值文字，**要保留**。
##   因此两者不共用一个节点。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Damage = preload("res://core/damage.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const EntityStatus = preload("res://core/entity_status.gd")
const Effects = preload("res://core/effects.gd")
const TimeFormat = preload("res://core/time_format.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")
const HealthLabels = preload("res://ui/creature_health_labels.gd")
const HealthLabelNode = preload("res://ui/creature_health_label_node.gd")

## 死亡时发出（参数是自己）。种植管理器收到后释放格位。
## 注意：本节点随后会 queue_free()，因此接收方必须在这一帧内读走需要的东西。
signal died(plant)

## 受到伤害（参数：植物、结算后的伤害、伤害类型、世界坐标）。
## 第 17 轮的伤害数字显示用它——用信号而不是直接调用 UI，保持实体不知道 UI 存在。
signal damaged(plant, amount: int, damage_type: StringName, world_pos: Vector2)

## **死亡时触发亡语**（参数：植物、死亡时的世界坐标）。
## 亡语的具体内容由数据（`PlantData.on_death_effects`）决定，本信号只报告"发生了"。
signal deathrattle_triggered(plant, world_pos: Vector2)

## 产出了一次阳光（参数：植物、本次数量）。供调试读数与将来的动画使用。
signal sun_produced(plant, amount: int)

## 收到"该出手了"的信号（供调试读数使用）
signal pre_cast_requested(plant)

## 前摇结束但未自爆（预留给将来的"蓄力"类行为）
signal pre_cast_finished(plant)

## 行为模块所在的目录（**开关名 = 文件名**）
const BEHAVIOR_DIR := "res://gameplay/plant_behaviors/"

## 这一株植物用的数据（PlantData）
var data: Resource = null
## 所在格位（地格坐标，见 1.1.1）
var cell := Vector2i(-1, -1)

var health: int = 0
var max_health: int = 0

## 状态表（`core/entity_status.gd`）：状态 -> 剩余厘秒
var status: Dictionary = EntityStatus.new_status()

## **已准备好**（土豆地雷）：种下后经过 `data.activation_delay_cs` 变为 true。
## 没有"准备"概念的植物一开始就是 true。
var armed: bool = true
## 准备完成的剩余厘秒（调试显示与占位图形的倒计时用）
var arm_remaining_cs: int = 0

## 是否已经触发过"出手"。见 `request_pre_cast()`。
var pre_cast_started: bool = false
## 前摇剩余厘秒
var pre_cast_remaining_cs: int = 0
## 已经触发过一次亡语（防止重复结算）
var deathrattle_done: bool = false

## 已装配的行为模块
var _behaviors: Array = []
## 阳光产出的进度（厘秒）。从"周期的某个进度"开始，见 `_setup_sun_timer()`。
var _sun_progress_cs: int = 0
## 阳光系统（产阳光用；由种植管理器注入，可为 null）
var _sun_energy = null

var _visual = null
## 上一次记录的状态组合（只在变化时刷新颜色）
var _last_status_signature: String = ""


## 由种植管理器在 add_child() **之前**调用。
func setup(plant_data: Resource, cell_xy: Vector2i) -> void:
	data = plant_data
	cell = cell_xy
	max_health = data.health if data != null else 0
	health = max_health
	status = EntityStatus.new_status()
	_build_visual()
	_setup_behaviors()


## 由种植管理器在 add_child() **之后**调用：注入"阳光系统"这一外部依赖。
func attach_sun_energy(sun_energy_ref) -> void:
	_sun_energy = sun_energy_ref


func is_alive() -> bool:
	return health > 0


## 剩余生命值比例（0 ~ 1）。分段外观（D7）与血条都会用到。
func health_ratio() -> float:
	if max_health <= 0:
		return 0.0
	return clampf(float(health) / float(max_health), 0.0, 1.0)


## 给 UI / 调试读数用的显示名（走国际化键，11.1）
func display_name() -> String:
	return tr(data.name_key) if data != null else "?"


## **能不能进行常规行为**（攻击 / 产阳光之外的一切主动行为）。
## 冻结 -> 不能（业主："也不能进行任何常规行为"）。
func can_act() -> bool:
	return EntityStatus.can_act(status)


# ---------------------------------------------------------------------------
# 伤害与状态
# ---------------------------------------------------------------------------

## 受到一次伤害，返回**结算出的伤害**（已过抗性 / 易伤 / 免疫，见 core/damage.gd）。
##
## 注意两点：
##   - 免疫或抗性吃光时返回 0（不会变成治疗）；
##   - 返回值**可能大于剩余生命值**（超杀）。要判断死没死请用 `is_alive()`。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0) -> int:
	if not is_alive():
		return 0
	var actual := Damage.resolve(raw_damage, damage_type, resistance_penetration, data)
	if actual <= 0:
		return 0

	# 关键：让状态系统知道"受到了什么类型的伤害"（解除规则由状态自己定义）
	EntityStatus.on_damage_taken(status, damage_type)

	health = maxi(0, health - actual)   # 3.1：降至 0 或以下即死亡
	_report_damage(actual, damage_type)
	_refresh_status_visual()
	if health <= 0:
		_die()
	return actual


## **赋予状态**（业主说的"可以反复调用的行为"）。
## 规则（不叠加、取较高值、时间到自动解除）全部在 `core/entity_status.gd`。
func apply_status(condition: StringName, duration_cs: int) -> int:
	var left := EntityStatus.apply(status, condition, duration_cs, self)
	_refresh_status_visual()
	return left


func apply_statuses(entries) -> void:
	EntityStatus.apply_many(status, entries, self)
	_refresh_status_visual()


func has_status(condition: StringName) -> bool:
	return EntityStatus.has(status, condition)


## 治疗（将来的效果与融合可能用到）。
func heal(amount: int) -> void:
	if amount <= 0 or not is_alive():
		return
	health = mini(max_health, health + amount)


## 调试用：直接杀死（会正常触发亡语）。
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
	# 产阳光**不受冻结影响会被禁**：冻结时进度计时速度 ×0（业主规则），
	# 由 `_tick_sun_produce()` 内部按状态倍率折算，而不是整块跳过 ——
	# 这样"寒冷减半"与"冻结归零"用的是同一条规则（见 core/entity_status.gd）。
	_tick_sun_produce(cs)
	for behavior in _behaviors:
		if behavior != null and is_instance_valid(behavior):
			behavior.tick(cs)
	EntityStatus.tick(status, cs)
	_refresh_status_visual()


# ---------------------------------------------------------------------------
# 内建行为：武装状态机（土豆地雷"15 秒后准备完毕"）
# ---------------------------------------------------------------------------

func _tick_arm(cs: int) -> void:
	if armed:
		return
	arm_remaining_cs = maxi(0, arm_remaining_cs - cs)
	if arm_remaining_cs <= 0:
		armed = true
		_sync_armed_visual()
		_refresh_health_labels()


## 距离准备好还有多少厘秒（占位图形的倒计时显示用）
func arm_remaining_display_cs() -> int:
	return arm_remaining_cs


# ---------------------------------------------------------------------------
# 内建行为：产阳光（向日葵）
# ---------------------------------------------------------------------------

## 推进阳光计时。
##
## 业主第 17 轮：**一个完整的生产周期是 15 秒，每次生产 1 阳光**；
## 而且种下**不从周期的 0 开始**，而是从 `sun_produce_initial_progress`（缺省 0.5）
## 开始 —— 于是第一次在 7.5 秒后产出，之后每 15 秒一次。
func _tick_sun_produce(cs: int) -> void:
	if data == null or not data.produces_sun():
		return
	# 状态影响**进度计时的速度**（业主规则）：寒冷 ×0.5、冻结 ×0。
	# 用浮点累加会引入精度问题，因此先把"本步推进的厘秒"取整。
	var scale := EntityStatus.production_multiplier(status)
	var effective := int(round(float(cs) * scale))
	if effective <= 0:
		return
	_sun_progress_cs += effective
	while _sun_progress_cs >= data.sun_produce_interval_cs:
		_sun_progress_cs -= data.sun_produce_interval_cs
		_produce_sun()


## 产一次阳光：**直接加阳光**（业主第 17 轮明确要求）。
##
## 阳光的唯一出口仍然是 `core/sun_energy.gd`（`gain()`）；
## 第 16 轮的"加进度"路径（`add_progress()`）**保留但无人使用**（业主的要求）。
func _produce_sun() -> int:
	if _sun_energy == null or not is_instance_valid(_sun_energy):
		return 0
	_sun_energy.gain(data.sun_produce_amount)
	sun_produced.emit(self, data.sun_produce_amount)
	return data.sun_produce_amount


## 距离下一次产阳光还有多少厘秒（调试显示 / 断言用）
func sun_produce_remaining_cs() -> int:
	if data == null or data.sun_produce_interval_cs <= 0:
		return 0
	return maxi(0, data.sun_produce_interval_cs - _sun_progress_cs)


# ---------------------------------------------------------------------------
# 前摇与亡语
# ---------------------------------------------------------------------------

## 收到"该出手了"的信号（由 `explode_on_contact` 等行为模块调用）。
##
## 语义：
##   - 第一次调用时启动前摇计时（`data.pre_cast_cs`），返回 true；
##   - 已经启动过则返回 false（不重复启动）。
##
## 前摇结束后由 `on_pre_cast_finished()` 决定做什么。
func request_pre_cast() -> bool:
	if pre_cast_started or not is_alive():
		return false
	pre_cast_started = true
	pre_cast_remaining_cs = maxi(0, data.pre_cast_cs)
	pre_cast_requested.emit(self)
	# 前摇为 0 时立刻结束（不必等一帧）
	if pre_cast_remaining_cs <= 0:
		on_pre_cast_finished()
	return true


## 由 `plant_behaviors/pre_cast.gd` 每个物理步调用。
func tick_pre_cast(cs: int) -> void:
	if not pre_cast_started or not is_alive():
		return
	if pre_cast_remaining_cs <= 0:
		return
	pre_cast_remaining_cs = maxi(0, pre_cast_remaining_cs - cs)
	if pre_cast_remaining_cs <= 0:
		on_pre_cast_finished()


## 前摇结束：按数据决定做什么。
##
## 业主对土豆地雷 / 冰冻生菜的规定都是"**前摇后杀死自身**"，然后由**亡语**炸开。
## 因此缺省（`kill_self_on_pre_cast = true`）就是自爆；
## 非自爆的用法（蓄力攻击之类）留给将来。
func on_pre_cast_finished() -> void:
	if data == null:
		return
	if data.kill_self_on_pre_cast:
		# 走正常死亡路径 -> 亡语会被 `_die()` 结算
		kill()
		return
	# 非自爆：目前没有别的用法，发个信号让将来的行为模块接手
	pre_cast_finished.emit(self)


## 结算一组效应（`core/effects.gd` 的 `resolve_explosion`）。
##
## `effect_specs` 是数据里的 `Array[Dictionary]`（见 `PlantData.on_death_effects`），
## 每项是一场爆炸。返回结果数组，供调试与自测使用。
##
## 为什么所有爆炸都走这一个入口：业主给了爆炸的正式定义（瞬发、圆形或矩形、要有中心），
## 因此"范围效果"不再是某种植物的专用字段，而是一个可以配置的效应。
func resolve_effects(effect_specs: Array) -> Array:
	var results: Array = []
	if effect_specs.is_empty():
		return results
	var enemies := _collect_enemies()
	var center_point := position
	var cell_center := position
	var grid_host = find_grid_host()
	if grid_host != null:
		cell_center = grid_host.grid.cell_center(cell.x, cell.y)
	for spec in effect_specs:
		var resolved: Dictionary = spec.duplicate()
		# 坐标由实体提供（数据里不必写坐标）
		if not resolved.has("center_point"):
			resolved["center_point"] = center_point
		if not resolved.has("cell_center"):
			resolved["cell_center"] = cell_center
		if not resolved.has("enemies"):
			resolved["enemies"] = enemies
		if not resolved.has("exclude"):
			resolved["exclude"] = [self]
		results.append(Effects.resolve_explosion(resolved))
	return results


## **被啃食时**的钩子：僵尸每咬一口都会调它（见 `gameplay/entities/zombie.gd` 的 `_eat`）。
##
## 第 17 轮：这里**不再直接生效**，而是走与前摇同一条路
## （业主对冰冻生菜的规定是"当有敌人进入爆炸范围时，短暂前摇后杀死自身"）。
## 也就是说"被啃"与"敌人靠近"**都是触发条件**，触发之后的行为完全一样：
## 启动前摇 -> 自爆 -> 亡语炸开。
##
## 触发条件由**行为开关**决定（`explode_on_contact` 或本函数），
## 但"触发后做什么"只有一份实现（`request_pre_cast()`）。
func take_eaten() -> void:
	if data == null or not is_alive():
		return
	if data.has_pre_cast():
		request_pre_cast()


## 找出所有**敌方生物**（目前只有一种敌人：僵尸）。
##
## 为什么不硬编码"僵尸"：术语规范里"敌人 / 敌方生物"是相对概念，
## 而本函数是植物视角的"我的敌人"。将来有"敌方植物"时只改这里。
## ⚠ 调用方（`core/effects.gd`）只负责几何筛选，不判断敌我 ——
##   敌我判断属于本函数这种"站在某一方视角"的代码。
func _collect_enemies() -> Array:
	var zombie_manager = find_zombie_manager()
	if zombie_manager == null:
		return []
	return zombie_manager.zombies()


# ---------------------------------------------------------------------------
# 表现与生命周期
# ---------------------------------------------------------------------------

func describe() -> String:
	var id_text := str(data.id) if data != null else "?"
	return "%s @(%d,%d) hp=%d/%d ready=%s status=%s" % [
		id_text, cell.x, cell.y, health, max_health, str(armed),
		EntityStatus.describe(status)]


func describe_behavior() -> String:
	if data == null:
		return "?"
	return data.describe_behavior()


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 名字走国际化键（11.1）；尺寸来自数据
	_visual.configure(PlaceholderVisual.CATEGORY_PLANT, display_name(), data.box_size())
	# 名字下面那行"还需要多久准备好"由占位图形自己画（业主第 17 轮的要求）
	_visual.sub_text_provider = Callable(self, "visual_sub_text")
	add_child(_visual)
	# 生命值文字：单独一个节点，因为真实美术接入后占位图形会被替换掉，而它要保留
	var labels := HealthLabelNode.new()
	labels.name = "HealthLabels"
	labels.z_index = 5
	add_child(labels)
	_sync_armed_visual()
	_refresh_status_visual()


## 占位图形"名字下面那行字"的内容（业主第 17 轮）：
## 土豆地雷还没准备好时显示 `(还需要多久)`。
##
## 时间格式用 `core/time_format.gd`（业主："和土豆雷的准备显示时间是一样的，
## 而且之后我还会反复用到这个展示时间的方法，所以建议定义成一个函数"）。
func visual_sub_text() -> String:
	if data == null or armed:
		return ""
	if arm_remaining_cs <= 0:
		return ""
	return "(%s)" % TimeFormat.format_seconds(arm_remaining_cs)


## 未准备好时把占位图形调暗（土豆地雷"埋着、还没准备好"的视觉提示）。
## 真实美术接入后换成"埋在地里的贴图"（G1）。
func _sync_armed_visual() -> void:
	if _visual == null:
		return
	var base: Color = PlaceholderVisual.style_for(PlaceholderVisual.CATEGORY_PLANT)["color"]
	var ready_color := base if armed else base.darkened(0.55)
	# 状态染色叠加在"是否准备好"之上（寒冷 / 冻结优先显示，否则玩家看不出状态）
	_visual.fill_color = HealthLabels.color_for_status(status, ready_color)
	_visual.queue_redraw()


func _refresh_status_visual() -> void:
	if _visual == null:
		return
	var signature := EntityStatus.describe(status)
	if signature == _last_status_signature:
		return
	_last_status_signature = signature
	_sync_armed_visual()
	_refresh_health_labels()


func _refresh_health_labels() -> void:
	var labels := get_node_or_null("HealthLabels")
	if labels != null:
		labels.queue_redraw()


func _report_damage(amount: int, damage_type: StringName) -> void:
	if amount <= 0:
		return
	damaged.emit(self, amount, damage_type, damage_number_origin())


## 伤害数字出现的世界坐标（身体上缘略往上）
func damage_number_origin() -> Vector2:
	var half := 14.0
	if data != null:
		half = data.box_size().y * 0.5
	return position + Vector2(0.0, -half - 4.0)


## 生命值文字要用的数据（`ui/creature_health_label_node.gd` 读它）。
## 植物没有防具，因此只有本体一行。
func health_label_entries() -> Array:
	return [{
		"text": "%d/%d" % [health, max_health],
		"outline": HealthLabels.BODY_OUTLINE_COLOR,
	}]


## 碰撞箱（`ui/creature_health_label_node.gd` 用它算"脚部"）
func box_size() -> Vector2:
	return data.box_size() if data != null else Vector2.ZERO


## **死亡：先结算亡语，再发 `died`**。
##
## 顺序是有意的：
##   1. 亡语爆炸（可能打死正在啃它的僵尸）要在"这株植物还站在格位上"时结算完，
##      这样爆炸的中心、敌人列表都是对的；
##   2. 之后才 `died`（种植管理器据此释放格位）。
## 若反过来，接收方可能已经把格位释放、甚至把植物 `queue_free()` 掉了。
func _die() -> void:
	if not deathrattle_done:
		deathrattle_done = true
		_trigger_deathrattle()
	died.emit(self)
	# 自己收拾自己；格位的释放由种植管理器在 died 回调里做。
	queue_free()


## 结算亡语（`PlantData.on_death_effects`）。返回结算结果（供自测使用）。
func _trigger_deathrattle() -> Array:
	if data == null or not data.has_on_death_effects():
		return []
	var results := resolve_effects(data.on_death_effects)
	deathrattle_triggered.emit(self, position)
	return results


# ---------------------------------------------------------------------------
# 行为装配
# ---------------------------------------------------------------------------

func _setup_behaviors() -> void:
	_behaviors.clear()
	if data == null:
		return

	# 武装状态机：`activation_delay_cs > 0` 就表示"这个植物要花时间准备好"
	armed = true
	arm_remaining_cs = 0
	if data.has_arming():
		armed = false
		arm_remaining_cs = data.activation_delay_cs

	# 阳光计时：从周期的某个进度开始（业主：缺省 0.5 -> 第一次在 7.5 秒后）
	_setup_sun_timer()

	# 种下即生效的效应（将来的樱桃炸弹；冰冻生菜不用它）
	if data.has_on_plant_effects():
		resolve_effects(data.on_plant_effects)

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
		# ⚠ "延迟添加"而不是直接 `add_child()`：`setup()` 是在调用方
		#   `add_child(植物)` **之前**被调的，此时植物还没进场景树。
		#   而每个行为模块在 `tick()` 里都会 `_ensure_plant()` 兜一次底，
		#   所以调用方不必先等一帧（第 16 轮实测过这个坑）。
		add_child.call_deferred(behavior)
		_behaviors.append(behavior)


## 按 `sun_produce_initial_progress` 给产阳光的计时器设一个起点。
##
## 业主第 17 轮：**缺省 0.5**，即"种下时这个周期已经走完一半"，
## 于是向日葵种下后 7.5 秒产出第一次阳光，之后每 15 秒一次。
func _setup_sun_timer() -> void:
	_sun_progress_cs = 0
	if data == null or data.sun_produce_interval_cs <= 0:
		return
	var ratio := clampf(data.sun_produce_initial_progress, 0.0, 1.0)
	_sun_progress_cs = int(round(float(data.sun_produce_interval_cs) * ratio))


# ---------------------------------------------------------------------------
# 外部依赖的查找
# ---------------------------------------------------------------------------
##
## 植物是被"种植管理器"生成的。若为了让冰冻生菜能炸僵尸、让豌豆射手能发射子弹，
## 就把管理器一路塞进种植管理器，那么种植管理器会凭空多出无关依赖
## （PROJECT_RULES："不要引入不必要的复杂度"）。因此改成**按需查找**，
## 实现在 `gameplay/battle_scene.gd`（唯一实现，调试生成器也用它）。
## 无头测试里没有完整战斗场景时返回 null，行为会**安静地什么都不做**。

## 战斗场景里的 ZombieManager（范围效果 / 平射的目标判定用）
##
## 这里**校验接口**而不只是"属性非 null"：属性名对得上但对象不对时，
## 后面会调到一个不存在的方法（第 16 轮实测：3020 条 SCRIPT ERROR 而断言只显示"一枪不发"）。
## 宁可在这里早报一次错。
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


## 僵尸当前在哪一格（用身体中心换算）。
func zombie_cell(zombie) -> Vector2i:
	var grid_host = find_grid_host()
	if grid_host == null:
		return Vector2i(-1, -1)
	return grid_host.grid.world_to_cell(zombie.position)
