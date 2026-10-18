extends Node

## **被啃食时反击**行为（第 49 轮新增；黄油毛茛 `buttercup` 是它的第一个使用者）。
##
## ── 业主第 49 轮的规格（本文件的唯一依据）────────────────────
##   *"当黄油毛茛被一个僵尸啃食时，如果这次啃食没有杀死黄油毛茛，那么黄油毛茛会立即
##   进行一次反击，向这个僵尸的脸上糊上一块黄油（黄油会直接命中这个僵尸，绕过所有
##   不是防护全身的防具，只有防护全身的防具才能尝试为这个僵尸的本体吸收伤害）。
##   黄油毛茛的反击冷却时间是 150 厘秒（也就是说当黄油毛茛发动一次反击后，它在接下来的
##   150 厘秒之内不会再次攻击）。黄油毛茛不会主动攻击，它只会在被啃食时反击。"*
##
## ── 本模块做什么（只有三件）──────────────────────────────────
##   1. **接收"被咬了一口"这个事件**：`Plant.take_eaten(source)` 会把所有行为模块里
##      实现了 `on_eaten(source)` 的那些调一遍 —— 与 `tick()` 同一套"有这个方法就调"
##      的约定，因此 `Plant` 不需要认识"反击"这件事。
##   2. **判断能不能反击**：还活着、没被冻结 / 黄油糊脸、不在冷却里、目标有效。
##   3. **结算这一块黄油**：直接对那只僵尸跑一次命中结算（伤害 + 命中效应），
##      伤害来源是 `Damage.direct_source()`（= 绕过非全身防具），然后装上冷却。
##
## ── 为什么是"瞬间命中"而不是生成一颗飞行的子弹 ────────────────
##   业主的措辞是"向这个僵尸的**脸上**糊上一块黄油"、"黄油会**直接命中**这个僵尸"。
##   如果生成一颗普通子弹，它会按"平射 / 投掷"的来源结算（要方向、会被非全身防具挡），
##   那就不是业主描述的"绕过所有不是防护全身的防具"了。因此这里复用
##   **黄油子弹的数据**（伤害 / 命中效应 / 外观色都只有那一份），但走"直击本体"的
##   伤害来源，并且不创建 `Projectile` 节点。
##
## ── 数据在哪 ────────────────────────────────────────────────
##   子弹 = `PlantData.bite_counter_bullet`（缺省 null = 没有反击）
##   冷却 = `PlantData.bite_counter_cooldown_cs`（厘秒）
##   本模块不认植物 id，也不写死 150 —— 换一株植物只改 `.tres`。
##
## 实现约定：不使用 class_name，一律通过 preload 引用（与其它行为模块一致）。

const EntityCondition = preload("res://core/entity_condition.gd")
const Effects = preload("res://core/effects.gd")
const Damage = preload("res://core/damage.gd")

## 距离下一次可以反击还有多少厘秒（调试 / 自测用）
var cooldown_remaining_cs: int = 0
## 一共反击过几次（调试 / 自测用）
var counters: int = 0

var _plant = null


## 父节点就是植物实体。与 `projectile_attack.gd` 一样每次兜一次底：
## `setup()` 早于 `add_child(植物)`，`_ready()` 可能还没跑，不能依赖它。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## 由植物每个物理步调用一次。
##
## ⚠ 冷却**只在植物能行动时倒数**：冻结 / 黄油糊脸期间"攻击与生产的周期被冻结、
##   进度保留"（第 49 轮业主对 buttered 的规格，与冻结相同），反击冷却属于这类周期。
##   因此被冻住的黄油毛茛不会在冻结期间"偷偷把冷却走完"。
func tick(cs: int) -> void:
	if cs <= 0:
		return
	_ensure_plant()
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	if not EntityCondition.can_act(_plant.conditions):
		return
	cooldown_remaining_cs = maxi(0, cooldown_remaining_cs - cs)


## **被啃食时的回调**（由 `Plant.take_eaten(source)` 转发；`source` 是咬它的僵尸）。
func on_eaten(source) -> void:
	_ensure_plant()
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	var data = _plant.data
	if data == null or not data.has_bite_counter():
		return
	if cooldown_remaining_cs > 0:
		return
	# 冻结 / 黄油糊脸时不能进行常规行为（反击也是攻击），因此不反击。
	# ⚠ 这一条**不影响"被咬"本身**：僵尸仍然在啃，只是这一口没有反击。
	if not EntityCondition.can_act(_plant.conditions):
		return
	if source == null or not is_instance_valid(source):
		return
	if source.has_method("is_alive") and not source.is_alive():
		return

	var bullet: Resource = data.bite_counter_bullet
	var hit_point: Vector2 = source.position
	# 伤害 -> 命中效应（黄油糊脸）的顺序与普通子弹命中完全一致，走的是**同一个**
	# `Effects.resolve_hit_effects()`；唯一的区别是伤害来源为"直击本体"。
	Effects.resolve_hit_effects(
		source, hit_point,
		bullet.normalized_damages(),
		bullet.condition_effects(),
		bullet.explosion_effects(),
		[source],
		Damage.direct_source())
	counters += 1
	cooldown_remaining_cs = maxi(0, int(data.bite_counter_cooldown_cs))


## 调试显示用
func describe() -> String:
	return "counter_on_bite cd=%d counters=%d" % [cooldown_remaining_cs, counters]
