extends RefCounted

## **状态（condition）** 的唯一清单与唯一结算（第 16 轮建立，第 17 轮按业主规则重写）。
##
## ── 什么是状态（业主确立的术语，第 17 轮）────────────────────
##   1. 一种生物可以同时处于**多个不同**的状态。
##   2. **同一种状态不叠加**：要么处于该状态，要么不处于。没有"层数"。
##   3. 状态**没有等级**，只有**持续时间**（duration）；时间到就自动解除。
##   4. 给一个已经处于某状态的生物再次赋予该状态时，
##      剩余时间取**两者中的较高值**，**不是相加**。
##      例：当前剩余 500 厘秒的寒冷 + 赋予 600 厘秒的寒冷 -> 变为 600，
##      而不是 1100。
##   5. 赋予状态应当是一个**可以反复调用的行为（函数）**，参数包括
##      "给哪个生物 / 什么状态 / 持续多久"。本文件的 `apply()` 就是它，
##      并且**对所有生物通用**（植物、僵尸都是"生物"，见术语规范）。
##   6. 同义说法（都不影响实现）：给 / 给予 / 赋予 / 施加 / 应用 / 添加 某状态。
##
## ── 状态与伤害的关系（**这是第 17 轮最重要的原则之一**）───────
##   **伤害本身不造成、也不解除任何状态。** 是否造成状态由**效应**定义
##   （一次攻击、一颗子弹、一场爆炸……）。
##
##   唯一看起来像例外的是"受到火焰伤害时解除寒冷/冻结" —— 但它的**归属地在这里**：
##   是**状态自己**定义了"我会被火焰伤害解除"。也就是说，
##   `core/damage.gd` 里没有一行"火焰很特别"的代码；它只是把"受到的是火焰伤害"
##   这件事告诉状态系统，由状态系统决定要不要解除自己。见 `on_damage_taken()`。
##   业主明确要求把这条功能写进去（即使当前测试阶段还没有造成火焰伤害的手段）。
##
## ── 存储形式 ────────────────────────────────────────────────
##   一个生物身上挂一张**状态表**（`Dictionary`）：状态 -> 剩余厘秒。
##   只放"正在生效"的状态；解除时把键删掉（而不是留一个 0），
##   这样 `active_ids()` 直接就是答案，不必到处判 `> 0`。
##
## ── 本类不做什么 ────────────────────────────────────────────
##   不认识植物 / 僵尸 / 防具，也不持有任何状态：它只是"状态表 + 规则"的工具箱。
##   持有状态表的是各实体（`gameplay/entities/plant.gd` / `zombie.gd`）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const DamageTypes = preload("res://core/damage_types.gd")

## 状态 ID。用 StringName 而不是序号：状态会陆续增加，
## 用名字才能保证旧数据（`.tres` / 存档）不会因为序号变化而指错状态。
const CHILLED := &"chilled"   ## 寒冷
const FROZEN := &"frozen"     ## 冻结
const INVULNERABLE := &"invulnerable"   ## 无敌（第 18 轮新增）
## **无法被铲除**（第 34 轮新增）。
##
## 业主第 34 轮（樱桃炸弹）：*"在被种植后，立即进入无敌状态和无法被铲除状态
## （处于无法被铲除状态的植物是无法被铲除的。这应当是一个状态，而不是植物拥有的
## 一个变量）"*。
##
## 之所以强调"应当是状态"：状态是**通用**机制 —— 它天然带持续时间、天然出现在
## 调试读数里、将来任何效应都能给任何生物挂上它（例如"被冰冻的植物铲不动"）。
## 判据的唯一落点是 `gameplay/entities/plant.gd` 的 `can_be_shoveled()`。
const UNSHOVELABLE := &"unshovelable"
## **无法被碾压**（第 34 轮新增）。
##
## 业主第 34 轮：*"处于叶绿素时间内，一个植物处于无敌状态和无法被碾压状态
## （为此需要创建一个新的状态：无法被碾压。暂时不会有任何效果可以碾压植物，
## 所以这个状态可以暂时不产生任何实际作用；但以后会有碾压的）"*。
##
## ⚠ 因此它现在**没有任何效果**，这是**按业主的话有意为之**：它只是把
##   "碾压"这条规则的位置先占住。将来做碾压（例如巨型僵尸踩过去）时，
##   判据写成"`has(conditions, UNCRUSHABLE)` 就跳过"，而挂状态的那一侧一行都不用改。
const UNCRUSHABLE := &"uncrushable"
## **叶绿素时间**（第 34 轮新增）。
##
## 业主第 34 轮：把叶绿素喂给一个植物会让它"立即进入叶绿素时间"，
## 而*"叶绿素时间持续多久（默认值为 0 厘秒）以及具体产生什么效果由这个植物本身决定"*。
##
## 把它做成**状态**（而不是植物自己的一个整数计时器）有三个好处：
##   1. 时长由 `EntityCondition.apply()` 的唯一规则负责倒数、到期自动删除；
##   2. 调试读数里直接看得见（`plant_food:150`）；
##   3. 无色底色变化、周期冻结、无法被碾压三条规则全都只判"在不在这个状态里"。
## 时长本身来自 `PlantData.plant_food_duration_cs`（缺省 0 = 不能被喂）。
const PLANT_FOOD := &"plant_food"
## **浮空**（第 43 轮新增）。
##
## 业主第 43 轮：*"需要一个新的状态：浮空。这个状态暂时不会有任何效果，
## 但是之后会用来判断一些其他的东西，所以需要先创建它。"*
##
## ⚠ 因此它现在**没有任何效果**，这是**按业主的话有意为之**：它只是把
##   "浮空"这条规则的位置先占住（与第 34 轮的 `uncrushable` 同一套做法）。
##   将来判"能不能被某类攻击打到 / 能不能踩过某物"时读它即可，
##   而挂状态的那一侧一行都不用改。
##
## ⚠ 与**滑板小鬼的跳跃**是两回事：跳跃期间的"不可被平射命中"由
##   `Zombie.is_airborne()` 决定（那是跳跃状态机的一部分，不是这个状态）。
##   将来若要把"跳跃期间"也登记成一个状态，再让 `is_airborne()` 去读它即可。
const FLOATING := &"floating"
## **黄油糊脸**（第 49 轮新增）。
##
## 业主第 49 轮：*"「黄油糊脸」是一个状态（condition），英文名为 buttered，
## 陷入 buttered 状态的实体（植物/僵尸）的「面部区域」会显示一块黏在脸上的黄油
## 作为外观上的提示。buttered 状态和冻结状态的影响是一样的：陷入 buttered 状态的
## 实体无法进行通常的行为（攻击、生产等等），无法移动（移动速度归零），且其攻击和
## 生产等的周期会在陷入该状态期间被冻结（周期的进度会被保留）。buttered 状态和
## 冻结状态的区别是，火焰伤害不会移除 buttered 状态。"*
##
## 因此它复用冻结的**全部**行为规则（`can_act()` / 三个倍率函数），
## 但**不**出现在 `REMOVED_BY_DAMAGE_TYPES` 里 —— 这就是两者唯一的差别：
## 受到火焰伤害时寒冷 / 冻结会被解除，黄油糊脸不会。
##
## 外观（面部一小块黄油）在 `gameplay/placeholder_visual.gd` 里画，
## 由实体的 `_refresh_condition_visual()` 每步同步一个布尔量。
const BUTTERED := &"buttered"

## 全部已知状态（校验 / 遍历 / 调试用）
const ALL: Array[StringName] = [
	CHILLED, FROZEN, INVULNERABLE, UNSHOVELABLE, UNCRUSHABLE, PLANT_FOOD, FLOATING,
	BUTTERED,
]

## 英文记号（打印、`.tres` 下拉框用；**不要**显示给玩家）
const TOKENS := {
	CHILLED: "chilled",
	FROZEN: "frozen",
	INVULNERABLE: "invulnerable",
	UNSHOVELABLE: "unshovelable",
	UNCRUSHABLE: "uncrushable",
	PLANT_FOOD: "plant_food",
	FLOATING: "floating",
	BUTTERED: "buttered",
}

## 玩家可见的名字走国际化键（11.1）
const NAME_KEYS := {
	CHILLED: "name.condition.chilled",
	FROZEN: "name.condition.frozen",
	INVULNERABLE: "name.condition.invulnerable",
	UNSHOVELABLE: "name.condition.unshovelable",
	UNCRUSHABLE: "name.condition.uncrushable",
	PLANT_FOOD: "name.condition.plant_food",
	FLOATING: "name.condition.floating",
	BUTTERED: "name.condition.buttered",
}


# ---------------------------------------------------------------------------
# 各状态的数值规则（业主第 17 轮指定）
# ---------------------------------------------------------------------------
##
## 这些是**状态本身的规则**，所以放在本文件（而不是植物/僵尸的数据里）：
## 任何生物处于寒冷，受到的待遇都一模一样。实体数据只负责
## "我能不能被赋予这个状态"（例如将来的冰系僵尸可以免疫寒冷）。

## 寒冷：攻击间隔 ×2（也就是攻击速度减半）
const CHILLED_ATTACK_INTERVAL_MULTIPLIER := 2.0
## 寒冷：移动速度 ×0.5
const CHILLED_MOVE_SPEED_MULTIPLIER := 0.5
## 寒冷：生产阳光的进度计时速度 ×0.5
const CHILLED_PRODUCTION_MULTIPLIER := 0.5

## 冻结：攻击间隔 ×∞ —— 表现为"完全不能进行常规行为"，
## 所以这里不是用一个很大的数，而是靠 `can_act()` 直接拦掉（见下）。
## 冻结：移动速度 ×0
const FROZEN_MOVE_SPEED_MULTIPLIER := 0.0
## 冻结：生产阳光的进度计时速度 ×0
const FROZEN_PRODUCTION_MULTIPLIER := 0.0

## **黄油糊脸**（第 49 轮）：移动速度 ×0、生产进度 ×0。
##
## ⚠ 它**有意复用冻结的两个常量**（业主："buttered 状态和冻结状态的影响是一样的"）：
##   三个倍率函数把 `FROZEN` 与 `BUTTERED` 写在**同一个分支**里，
##   于是将来"冻结规则改了"黄油糊脸自动跟上，两套规则不可能分叉。
##   唯一**不**共用的东西是"解除条件"（见 `REMOVED_BY_DAMAGE_TYPES`）。
##   单独给它两个常量只会制造"看起来可以分开调、其实业主说必须一样"的假入口。

## ⚠ **无敌（invulnerable）没有倍率常量**，因为它不影响移动 / 攻击 / 生产：
##   它只让伤害被丢弃（`can_be_damaged()`）。下面三个倍率函数在"只有无敌"
##   的情况下自然返回 1.0，不需要为它写任何分支 —— 这也正是"无敌不该
##   顺手把别的行为也改掉"的保证。
##
## ⚠ **第 34 轮新增的三个状态同样没有倍率常量**，而且理由各不相同：
##   · `unshovelable`（无法被铲除）只被 `Plant.can_be_shoveled()` 读；
##   · `uncrushable`（无法被碾压）**目前没有任何读取方**（业主明确"暂时可以
##     不产生任何实际作用"），它是给将来的碾压规则预留的位置；
##   · `plant_food`（叶绿素时间）的**效果**是"周期性效应暂时冻结 + 底色变黄绿"，
##     那两件事都由 `gameplay/entities/plant.gd` 自己判，
##     而**不是**通过这里的倍率函数 —— 因为"冻结周期但保留进度"与
##     "把倍率乘 0"是两件不同的事：后者会把进度也一起丢掉。

## **解除条件**：受到这些伤害类型时，该状态立即结束。
##
## ⚠ 这张表是"状态自己"的规则，**不是**伤害类型的规则 ——
##   伤害类型本身没有任何特殊行为（见 `core/damage_types.gd` 的契约）。
##   将来若某个状态怕别的伤害（例如"燃烧遇到冰霜就熄灭"），
##   就在这里给它加一条，而不是去改伤害类型。
##
## ⚠ **`BUTTERED` 有意不在这张表里**（第 49 轮业主的规格）：
##   *"buttered 状态和冻结状态的区别是，火焰伤害不会移除 buttered 状态。"*
##   因此火焰伤害解除 `CHILLED` / `FROZEN`，但黄油糊脸照旧留在脸上。
const REMOVED_BY_DAMAGE_TYPES := {
	CHILLED: [DamageTypes.FIRE],
	FROZEN: [DamageTypes.FIRE],
}


# ---------------------------------------------------------------------------
# 状态表
# ---------------------------------------------------------------------------

## 一张空状态表。实体的 `conditions` 字段就是它。
static func new_conditions() -> Dictionary:
	return {}


## **赋予状态**（业主说的"可以反复调用的行为"）。
##
## 参数：状态表 / 状态 ID / 持续厘秒 / （可选）状态表的持有者，仅用于调试打印。
##
## 规则（业主指定）：
##   - 持续时间为 0 或负数 = **什么都不做**（不能"赋予一个 0 秒的状态"，
##     否则状态表里会留下一个立刻该消失的键，到处都要判 `> 0`）；
##   - 未知状态 ID 被忽略（并警告：这通常是数据写错字）；
##   - 同一状态重复赋予 -> 剩余时间取**较高值**。
##
## 返回赋予后的剩余时间（便于调用方写断言与调试读数）。
static func apply(conditions: Dictionary, condition: StringName, duration_cs: int,
		owner = null) -> int:
	if duration_cs <= 0:
		return remaining(conditions, condition)
	if not ALL.has(condition):
		push_warning("赋予未知状态 %s（持有者：%s）；已知状态：%s" % [
			str(condition), str(owner), str(ALL)])
		return 0
	var current := remaining(conditions, condition)
	var next := maxi(current, duration_cs)
	conditions[condition] = next
	return next


## **一次性赋予多个状态**（一场爆炸常常同时给冻结与寒冷，见冰冻生菜）。
## `entries` 形如 `{状态: 厘秒}`，或 `[[状态, 厘秒], ...]`。
static func apply_many(conditions: Dictionary, entries, owner = null) -> void:
	if entries is Dictionary:
		for condition in entries.keys():
			apply(conditions, condition, int(entries[condition]), owner)
		return
	for entry in entries:
		apply(conditions, entry[0], int(entry[1]), owner)


## 直接解除一个状态（不看伤害类型）。返回是否真的解除过。
static func remove(conditions: Dictionary, condition: StringName) -> bool:
	return conditions.erase(condition)


## 清空所有状态。
static func clear(conditions: Dictionary) -> void:
	conditions.clear()


## 推进 `cs` 厘秒。到期的状态**从表里删掉**（见文件头"存储形式"）。
##
## 两种状态各自独立倒数：例如"冻结 6 秒 + 寒冷 12 秒"的组合，
## 冻结结束后会**退化成寒冷**继续 6 秒，而不是立刻恢复常态
## （这正是冰冻生菜想要的效果，业主第 17 轮明确写了预期）。
static func tick(conditions: Dictionary, cs: int) -> void:
	if cs <= 0 or conditions.is_empty():
		return
	for condition in conditions.keys():
		var left := int(conditions[condition]) - cs
		if left <= 0:
			conditions.erase(condition)
		else:
			conditions[condition] = left


## 剩余厘秒（不在该状态时返回 0）
static func remaining(conditions: Dictionary, condition: StringName) -> int:
	return int(conditions.get(condition, 0))


## 是否处于某状态
static func has(conditions: Dictionary, condition: StringName) -> bool:
	return remaining(conditions, condition) > 0


## 当前生效的状态列表（顺序 = `ALL` 的顺序，便于稳定打印与断言）
static func active_ids(conditions: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = []
	for condition in ALL:
		if has(conditions, condition):
			result.append(condition)
	return result


# ---------------------------------------------------------------------------
# 状态对行为的影响
# ---------------------------------------------------------------------------

## **能不能进行常规行为**（业主："常规行为包括但不限于攻击，目前只有攻击这一种"；
## 僵尸的啃食、植物发射子弹都算攻击）。
##
## 冻结 -> 不能（业主："也不能进行任何常规行为"）。
## **黄油糊脸 -> 不能**（第 49 轮：影响与冻结相同）。
## 寒冷 -> 能，但攻击间隔翻倍（用 `attack_interval_multiplier()`）。
## 无敌 -> **能**（无敌只免疫伤害，不禁止行动）。
static func can_act(conditions: Dictionary) -> bool:
	return not has(conditions, FROZEN) and not has(conditions, BUTTERED)


## **能不能受到伤害**。无敌 -> 不能（业主第 18 轮）。
##
## ── 语义（业主原话）────────────────────────────────────────
##   "处于 invulnerable 状态的生物免疫一切类型的伤害（但依然可以被那些
##     不造成伤害的即死效应杀死，例如土豆地雷和冰冻生菜都可以对自己造成即死；
##     也依然可以被伤害之外的效应所影响，例如一个 invulnerable 的僵尸可以被
##     冰冻生菜冻住，只是不会受到冰霜伤害）。"
##
## 因此本函数只影响**伤害**：状态照常可以赋予、即死照常生效、移动照常、行动照常。
##
## ⚠ 与"抗性 / 易伤 / 免疫某个类型"的区别：
##   - 那三者是**伤害类型层面**的（一只僵尸可以免疫火焰但被钝击打死）；
##   - 无敌是**伤害这个行为本身**被丢弃 —— 任何类型、任何数值都不结算，
##     也不会有溢出伤害（业主：对溢出伤害的判定与计算发生在抗性/易伤/免疫之后，
##     而无敌让伤害在更早的地方就被丢掉了）。
static func can_be_damaged(conditions: Dictionary) -> bool:
	return not has(conditions, INVULNERABLE)


## **攻击间隔的倍率**（≥ 1.0）。调用方把 `attack_interval_cs` 乘上它。
##
## 寒冷 -> 2.0（业主："攻击间隔 ×2"）；冻结 / 黄油糊脸 -> 不适用
## （`can_act()` 已经拦住，但这里仍返回一个很大的数，方便"连间隔也不用算"的调用方直接相乘）。
static func attack_interval_multiplier(conditions: Dictionary) -> float:
	if has(conditions, FROZEN) or has(conditions, BUTTERED):
		return INF
	if has(conditions, CHILLED):
		return CHILLED_ATTACK_INTERVAL_MULTIPLIER
	return 1.0


## **移动速度的倍率**。寒冷 -> 0.5；冻结 / 黄油糊脸 -> 0；常态 -> 1.0。
static func move_speed_multiplier(conditions: Dictionary) -> float:
	if has(conditions, FROZEN) or has(conditions, BUTTERED):
		return FROZEN_MOVE_SPEED_MULTIPLIER
	if has(conditions, CHILLED):
		return CHILLED_MOVE_SPEED_MULTIPLIER
	return 1.0


## **生产阳光的进度计时速度倍率**。寒冷 -> 0.5；冻结 / 黄油糊脸 -> 0；常态 -> 1.0。
##
## 注意它与移动速度是**两个独立的东西**（数值目前恰好都是 0.5 / 0，
## 但是两套规则，将来可能分道扬镳：比如"冰冻的生菜不再产阳光但还能被推走"）。
static func production_multiplier(conditions: Dictionary) -> float:
	if has(conditions, FROZEN) or has(conditions, BUTTERED):
		return FROZEN_PRODUCTION_MULTIPLIER
	if has(conditions, CHILLED):
		return CHILLED_PRODUCTION_MULTIPLIER
	return 1.0


# ---------------------------------------------------------------------------
# 伤害与状态的交互（"解除"由状态自己定义）
# ---------------------------------------------------------------------------

## 受到一次伤害后，按**状态自己的规则**决定要不要解除。
##
## 这就是"受到火焰伤害时解除寒冷/冻结"的落地点：
## `core/damage.gd` 只负责算伤害，算完把"受的是什么类型的伤害"告诉这里；
## 至于"哪些状态怕哪种伤害"，是 `REMOVED_BY_DAMAGE_TYPES` 这张表的事。
##
## 返回被解除掉的状态列表（供调试读数与断言使用；空数组表示什么都没解除）。
static func on_damage_taken(conditions: Dictionary, damage_type: StringName) -> Array[StringName]:
	var removed: Array[StringName] = []
	if conditions.is_empty():
		return removed
	var normalized := DamageTypes.normalize(damage_type)
	for condition in conditions.keys():
		var triggers: Array = REMOVED_BY_DAMAGE_TYPES.get(condition, [])
		if triggers.has(normalized):
			removed.append(condition)
	for condition in removed:
		conditions.erase(condition)
	return removed


# ---------------------------------------------------------------------------
# 显示
# ---------------------------------------------------------------------------

static func name_key(condition: StringName) -> String:
	return NAME_KEYS.get(condition, "")


## 调试显示用，形如 `frozen:600,chilled:1200`；没有状态时返回 `none`。
## 不要用于玩家界面。
static func describe(conditions: Dictionary) -> String:
	var parts := PackedStringArray()
	for condition in ALL:
		var left := remaining(conditions, condition)
		if left > 0:
			parts.append("%s:%d" % [TOKENS[condition], left])
	if parts.is_empty():
		return "none"
	return ",".join(parts)
