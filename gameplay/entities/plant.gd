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
##   而它由**状态自己**定义（`core/entity_condition.gd` 的 `REMOVED_BY_DAMAGE_TYPES`）。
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
## ── 第 28 轮：分层与"同一格多株"的外观 ──────────────────────
##   1. **占位图形不再一律居中**：位置 = 格中心 + `data.body_offset`
##      （南瓜头只占格子的下 1/4，见 `PlantData.body_offset`）；
##   2. **外轮廓描边色 = 这一株的血条描边色**（业主："测试阶段，植物的外轮廓描边和
##      植物的血量描边应当是同一个颜色"），由 `core/plant_layers.gd` 的层色表给出；
##   3. **同一格多株时由"最先被啃的那一株"统一画整叠血条**（见 `health_label_entries()`）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Damage = preload("res://core/damage.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const EntityCondition = preload("res://core/entity_condition.gd")
const Effects = preload("res://core/effects.gd")
const TimeFormat = preload("res://core/time_format.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")
const HealthLabels = preload("res://ui/creature_health_labels.gd")
const HealthLabelNode = preload("res://ui/creature_health_label_node.gd")
## 一次命中要显示什么（伤害数字 / 免疫提示），见第 20 轮
const HitReport = preload("res://core/hit_report.gd")
## 受击闪烁的计时规则（第 20 轮）
const HitFlash = preload("res://ui/hit_flash.gd")
## 植物分层的唯一清单（第 28 轮）：外轮廓描边色 = 血条描边色 = 由层决定
const PlantLayers = preload("res://core/plant_layers.gd")
## 植物类型的唯一清单（第 34 轮）：奇兵植物的底色 = 叶绿素的黄绿色
const PlantTypes = preload("res://core/plant_types.gd")

## **碾压一次的基础伤害**（第 50 轮新增；业主对坚果墙护甲的那条规则）。
##
## 业主：*"当拥有护甲的坚果墙受到碾压时，坚果墙不会因此直接死亡，而是他的护甲受到
## 1000 点钝击伤害作为代替。"*
##
## ⚠ 本工程目前**没有任何东西能碾压植物**（`EntityCondition.UNCRUSHABLE` 从第 34 轮起
##   只是一个预留状态）。因此本常量与下面的 `crush()` 是**给将来的碾压机制准备的入口**：
##   将来做"巨型僵尸踩过去"时，调用 `plant.crush()` 即可，规则不必再写一遍。
##   放在这里而不是 `PlantData` 里，是因为它是"碾压"这条通用规则的一部分，
##   而不是某一株植物的数据（业主给的两个护甲用的是同一个 1000）。
const CRUSH_DAMAGE_BLUDGEONING := 1000

## **植物护甲实例**（第 50 轮新增）。
##
## ── 为什么需要"实例"而不是直接用资源 ──────────────────────────
##   护甲有**独立生命值**，而 `ArmorData` 是所有同类植物共享的资源
##   （改一处就改了全部），因此授予护甲时按资源里的数值建一份实例。
##   这与僵尸的 `Zombie.ArmorInstance` 是**同一个结构**（第 17 轮建立的写法）。
##
## ── 与僵尸防具的关系（业主的规格）─────────────────────────────
##   业主：*"坚果墙的护甲的机制和僵尸的全身防具是一样的，护甲会保护坚果墙的全身。"*
##   因此它直接复用 `core/data/armor_data.gd` 的字段（生命值 / 减算防御 / 免疫），
##   结算走 `core/damage.gd`（**只有护甲的防御生效**，见 `Plant.take_damage()`），
##   并且按"独立防具"的语义处理溢出（业主："过量的伤害不会转移给坚果墙"）。
class PlantArmor:
	extends RefCounted
	## 对应的防具数据（ArmorData）
	var data: Resource = null
	var health: int = 0
	var max_health: int = 0

	func is_alive() -> bool:
		return health > 0

	## 血条文字（与本体 / 僵尸防具同一个格式）
	func health_text() -> String:
		return "%d/%d" % [health, max_health]

## 死亡时发出（参数是自己）。种植管理器收到后释放格位。
## 注意：本节点随后会 queue_free()，因此接收方必须在这一帧内读走需要的东西。
signal died(plant)

## 受到伤害（参数：植物、结算后的伤害、伤害类型、世界坐标）。
## 第 17 轮的伤害数字显示用它——用信号而不是直接调用 UI，保持实体不知道 UI 存在。
signal damaged(plant, report: Dictionary, world_pos: Vector2)

## **死亡时触发亡语**（参数：植物、死亡时的世界坐标）。
## 亡语的具体内容由数据（`PlantData.on_death_effects`）决定，本信号只报告"发生了"。
signal deathrattle_triggered(plant, world_pos: Vector2)

## 产出了一次阳光（参数：植物、本次数量）。供调试读数与将来的动画使用。
signal sun_produced(plant, amount: int)

## 收到"该出手了"的信号（供调试读数使用）
signal pre_cast_requested(plant)

## 前摇结束但未自爆（预留给将来的"蓄力"类行为）
signal pre_cast_finished(plant)

## **进入了叶绿素时间**（第 34 轮新增；参数：植物）。
##
## 供调试读数与自测使用。效果本身由 `gameplay/plant_food_behaviors/` 里的模块负责，
## 本信号只报告"开始了"（与 `pre_cast_requested` 同一个分工）。
signal plant_food_started(plant)

## 行为模块所在的目录（**开关名 = 文件名**）
const BEHAVIOR_DIR := "res://gameplay/plant_behaviors/"

## **前摇期间渐变到的颜色**（第 28 轮新增；业主："由原本的绿色匀速渐变到黄色"）。
## 只调这一个数就能换颜色（渐变起点永远是这株植物"本来那个颜色"，见 `_base_visual_color()`）。
const PRE_CAST_TINT_COLOR := Color(1.0, 0.90, 0.10)

## 占位图形名字的常规颜色（`PlaceholderVisual.text_color` 的缺省值）。
## 之所以要在这里写一份：叶绿素时间里底色会变成亮白色，白字会看不见。
const TEXT_COLOR_DEFAULT := Color(1, 1, 1)
## **叶绿素时间里名字的颜色**（第 50 轮新增）。
##
## 底色变成亮白之后，原来的白字会与底色糊成一片 —— 因此这一段时间把名字改成深色
## （第 41 轮定过"名字要可读"这条原则）。这是**表现层**的配套改动，
## 业主给的规则只有"底色变亮白"这一条。
const TEXT_COLOR_ON_BRIGHT_BODY := Color(0.06, 0.10, 0.06)

## 这一株植物用的数据（PlantData）
var data: Resource = null
## 所在格位（地格坐标，见 1.1.1）
var cell := Vector2i(-1, -1)

var health: int = 0
var max_health: int = 0

## **这一株身上的护甲**（第 50 轮；`null` = 没有护甲）。
##
## 目前唯一的来源是叶绿素效果（坚果墙 / 高坚果的 `plant_food_armor`），
## 而它**不会随叶绿素时间结束而消失**（业主："坚果墙的护甲不会在坚果墙的叶绿素时间
## 结束后自动消失"）。护甲被打爆之后本字段仍指向那个实例（`health = 0`），
## 于是调试读数与血条都能看出"它曾经有一件护甲、现在碎了"。
var armor = null

## 状态表（`core/entity_condition.gd`）：状态 -> 剩余厘秒
var conditions: Dictionary = EntityCondition.new_conditions()

## **已准备好**（土豆地雷）：种下后经过 `data.activation_delay_cs` 变为 true。
## 没有"准备"概念的植物一开始就是 true。
var armed: bool = true
## 准备完成的剩余厘秒（调试显示与占位图形的倒计时用）
var arm_remaining_cs: int = 0

## **倒计时速度倍率**（第 18 轮新增的设计入口）。
##
## ── 为什么要有它 ────────────────────────────────────────────
##   业主预告了这类效应：*"我可能会设计一个歌手向日葵，当它生产阳光时附近植物的
##   倒计时速度在接下来的 4 秒内 ×2（土豆雷和椰子加农炮这 4 秒可以走 8 秒的准备时间，
##   向日葵这 4 秒可以走 8 秒的生产进度，食人花这 4 秒相当于消化了 8 秒）"*。
##
##   为此**所有**植物的倒计时（准备 / 生产 / 消化 / 前摇……）都必须经过
##   `_tick_countdown()` 这一个入口，倍率才有唯一的作用点。
##   将来"歌唱向日葵"只需要对附近植物调 `apply_countdown_speed(2.0, 400)`，
##   被加速的植物不需要知道是谁在加速它。
##
## ⚠ 它与**状态**是两套东西：寒冷/冻结改的是"攻击间隔 / 移动 / 生产"的**状态倍率**
##   （`core/entity_condition.gd`），而这里是**外部的加速效应**。
##   两者在同一次推进里相乘（见 `_tick_countdown()`）。
var countdown_speed_multiplier: float = 1.0
## 加速的剩余厘秒（见上）。到 0 时倍率自动回到 1.0。
var countdown_speed_remaining_cs: int = 0

## 是否已经触发过"出手"。见 `request_pre_cast()`。
var pre_cast_started: bool = false
## 前摇剩余厘秒
var pre_cast_remaining_cs: int = 0
## 是否已经触发过一次亡语（防止重复结算）
var deathrattle_done: bool = false

## **这一株是不是被铲子铲掉的**（第 32 轮新增）。
##
## 它是**唯一**一条"亡语默认不生效"的死亡路径（业主第 32 轮：
## *"植物在被铲掉时，其死亡时的效果不生效（除非显式设置为 true）"*）——
## 由 `PlantData.deathrattle_on_removed`（缺省 false）决定要不要豁免。
## 其它死因（被啃 / 被打 / 自爆）一律不看这个标记。
var removed_by_shovel: bool = false

## 已装配的行为模块
var _behaviors: Array = []
## **还没入树时攒下来的行为模块**（第 34 轮；入树那一刻立刻挂上，见 `_setup_behaviors()`）
var _pending_behaviors: Array = []
## 已装配的**叶绿素效果**模块（第 34 轮；与 `_behaviors` 分开存，见 `tick()`）
var _plant_food_behaviors: Array = []
## 阳光产出的进度（厘秒）。从"周期的某个进度"开始，见 `_setup_sun_timer()`。
var _sun_progress_cs: int = 0
## 阳光系统（产阳光用；由种植管理器注入，可为 null）
var _sun_energy = null

var _visual = null
## 上一次记录的状态组合（只在变化时刷新颜色）
var _last_condition_signature: String = ""
## 上一次画到名字下面那行字（倒计时）的内容（只在变化时请求重绘，见 `_sync_countdown_visual()`）
var _last_sub_text: String = ""
## 受击闪烁已经过去多少厘秒；**-1 表示当前没有在闪**（第 20 轮）
var _flash_age_cs: int = -1
## 上一次同步时"是否处于叶绿素时间"（第 56 轮；翻转时通知网格重画那一格的底色）
var _last_plant_food_active: bool = false


## 由种植管理器在 add_child() **之前**调用。
func setup(plant_data: Resource, cell_xy: Vector2i) -> void:
	data = plant_data
	cell = cell_xy
	max_health = data.health if data != null else 0
	health = max_health
	conditions = EntityCondition.new_conditions()
	_build_visual()
	_setup_behaviors()


## 由种植管理器在 add_child() **之后**调用：注入"阳光系统"这一外部依赖。
func attach_sun_energy(sun_energy_ref) -> void:
	_sun_energy = sun_energy_ref


func is_alive() -> bool:
	return health > 0


## **入树那一刻把攒着的行为模块挂上**（第 34 轮）。
##
## 为什么不用 `call_deferred`（原来的写法）见 `_setup_behaviors()` 的说明：
## 延迟添加会让**第一个物理步**里 `get_parent()` 为 null，行为那一步整个不生效，
## 而 `fuse_on_plant`（樱桃炸弹种下即点燃引信）正是靠第一步做事的。
##
## `NOTIFICATION_ENTER_TREE` 发生在 `add_child(植物)` 之内、**早于**任何 tick，
## 因此"种下 -> 引信点着"是同一帧的事。
func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_attach_pending_behaviors()


func _attach_pending_behaviors() -> void:
	if _pending_behaviors.is_empty():
		return
	var pending := _pending_behaviors
	_pending_behaviors = []
	for behavior in pending:
		if behavior == null or not is_instance_valid(behavior):
			continue
		if behavior.get_parent() != null:
			continue          # 已经被挂上了（理论上不会走到这里）
		add_child(behavior)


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
	return EntityCondition.can_act(conditions)


# ---------------------------------------------------------------------------
# 第 34 轮新增的三个"这一株现在是什么状态"的判据
# ---------------------------------------------------------------------------
##
## 它们都不自己存布尔量，而是问**状态表**（业主对"无法被铲除"的原话：
## *"这应当是一个状态，而不是植物拥有的一个变量"*）。
## 于是"谁能进这个状态、进多久"全部由 `core/entity_condition.gd` 的规则统一管。

## **它正在引信里吗**（= 前摇已经点着、而且还没死）。
##
## 业主第 34 轮：*"叶绿素不会被喂给正在引信中的植物（比如已经触发引信的土豆地雷、
## 冰冻生菜、樱桃炸弹）"*。因此喂食的判据就是这一条。
##
## ⚠ 判的是 `pre_cast_started`（**已经点着**），不是"有前摇能力"：
##   一颗还没被触发的土豆地雷不在此列（它照常可以被喂 —— 虽然它没有叶绿素效果，
##   因此实际结果仍然是不能喂，但那是另一条判据（`has_plant_food_effect()`）决定的）。
func is_fuse_active() -> bool:
	return pre_cast_started and is_alive()


## **它正在叶绿素时间里吗**
func is_plant_food_active() -> bool:
	return has_condition(EntityCondition.PLANT_FOOD)


## **能不能被铲子铲掉**（第 34 轮新增；判据只有这一处）。
##
## 处于 `EntityCondition.UNSHOVELABLE` 状态的植物铲不动 ——
## 而那个状态目前由 `PlantData.unshovelable_while_fusing` 在引信点着时挂上
## （见 `request_pre_cast()`），樱桃炸弹就是它。
func can_be_shoveled() -> bool:
	return not has_condition(EntityCondition.UNSHOVELABLE)


# ---------------------------------------------------------------------------
# 伤害与状态
# ---------------------------------------------------------------------------

## 受到一次伤害，返回**这次造成（并结算）的伤害**。
##
## ── 返回值的语义（第 20 轮改动，重要）────────────────────────
##   返回**这一击造成的伤害**（= `Damage.resolve()` 的结果，已过抗性 / 易伤），
##   **不再**是"这只植物实际扣掉的生命值"。业主第 20 轮：
##   *"在经过各种加减算等调整后（例如抗性和易伤的作用）实际造成了多少伤害，
##   就应该显示多少伤害，不管该伤害是否溢出、是打在了本体上还是防具上、是否摧毁了防具。"*
##   对植物来说两者在正常情形下相同（植物没有防具），但**超杀**时不同：
##   剩 50 血挨 1800，造成的是 1800。伤害数字要显示 1800。
##
## 注意四点：
##   - **无敌**（`invulnerable`）时伤害被**直接丢弃**：返回 0，**不报告任何东西**
##     （业主第 19 轮已确认那条路径"没有意义"）；
##   - **免疫该伤害类型**时返回 0，但会报一个"免疫"提示（第 20 轮业主新增）；
##   - 抗性吃光时同样返回 0（不会变成治疗）；
##   - 无条件触发**受击闪烁**（只要真的挨了一下，见 `flash_hit()`）。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0) -> int:
	if not is_alive():
		return 0
	# 无敌：伤害被直接丢弃（发生在任何计算之前，因此不存在"溢出"问题）
	if not EntityCondition.can_be_damaged(conditions):
		return 0

	# ── 第 50 轮：**护甲优先代为承受**（业主对坚果墙 / 高坚果的规格）──────
	#
	# 业主：*"当拥有护甲的坚果墙受到攻击时，他的护甲优先代为承受（只有护甲的防御会
	# 生效，坚果墙本体的防御不和护甲的防御叠加生效），且如果这次伤害足以摧毁护甲
	# （导致护甲的生命值降至 0 或更低），那么过量的伤害不会转移给坚果墙。"*
	#
	# 因此这一支里：免疫 / 减算防御 / 乘算抗性**全部只看护甲自己的数据**，
	# 溢出不回流本体（`armor.health` 夹到 0，不回写 `health`）。
	# 它在"无敌"之后：叶绿素时间里植物无敌，护甲自然也不该掉血。
	if armor != null and armor.is_alive():
		return _take_damage_on_armor(raw_damage, damage_type, resistance_penetration)

	# **免疫该伤害类型**（数据层面的抗性，与"无敌"是两回事）：
	# 业主第 20 轮要求给它一个可见提示。
	if data != null and data.is_immune(damage_type):
		_report_hit(HitReport.immune(raw_damage, damage_type))
		flash_hit()
		return 0

	var actual := Damage.resolve(raw_damage, damage_type, resistance_penetration, data)
	# 受击闪烁与伤害显示**无关**：只要真的挨了一下就闪（业主第 20 轮）。
	# 所以它放在 `actual <= 0` 的提前返回**之前** —— 抗性吃光的攻击也算"挨了一下"。
	flash_hit()
	if actual <= 0:
		return 0

	# 关键：让状态系统知道"受到了什么类型的伤害"（解除规则由状态自己定义）
	EntityCondition.on_damage_taken(conditions, damage_type)

	health = maxi(0, health - actual)   # 3.1：降至 0 或以下即死亡
	_report_hit(HitReport.damage(actual, damage_type))
	_refresh_condition_visual()
	# ⚠ **必须单独刷新生命值文字**（第 23 轮修的真 bug）。
	#   以前这里只调 `_refresh_condition_visual()`，而那个函数在**状态没变化时会提前返回**
	#   （它内部按 `EntityCondition.describe()` 做了去重）——
	#   于是"只掉血、不中状态"的攻击（僵尸啃食是最常见的一种）**永远不会重画血条**：
	#   实测 `plant.health` 已经从 4000 掉到 3700，屏幕上一直是 `4000/4000`。
	#   僵尸那边的 `take_damage()` 一直是**直接**调 `_refresh_health_labels()` 的
	#   （见 `gameplay/entities/zombie.gd`），所以只有植物有这个毛病。
	#   教训：**"状态变化"与"数值变化"是两件事，不要挂在同一个去重条件后面。**
	_refresh_health_labels()
	if health <= 0:
		_die()
	return actual


## **护甲代为承受这一击**（第 50 轮；从 `take_damage()` 的唯一护甲分支进来）。
##
## 返回"这一击造成的伤害"（= 对**护甲数据**结算后的数值，与僵尸那边同一口径：
## 玩家看到的伤害数字应当是它，而不是护甲实际掉的血 —— 第 20 轮的规则）。
##
## ⚠ 三点都必须写清：
##   1. **只有护甲的防御生效**：这里只把 `armor.data` 交给 `Damage.resolve()`，
##      本体的 `data` 一个字都不参与（业主原话）；
##   2. **溢出不转移**：`armor.health -= taken` 里 `taken = min(结算值, 剩余生命值)`，
##      本体的 `health` 一行都不改（业主原话）；
##   3. 状态系统仍然要知道"受到了什么伤害"（第 17 轮：伤害不造成/解除状态，
##      但"受到火焰伤害解除寒冷"是**状态自己**的规则）—— 因此照样调
##      `EntityCondition.on_damage_taken()`。
func _take_damage_on_armor(raw_damage: int, damage_type: StringName,
		resistance_penetration: int) -> int:
	var layered := Damage.resolve(
		raw_damage, damage_type, resistance_penetration, armor.data)
	# 受击闪烁与伤害显示无关：只要真的挨了一下就闪（第 20 轮，植物与僵尸一致）
	flash_hit()
	if layered <= 0:
		return 0
	EntityCondition.on_damage_taken(conditions, damage_type)
	var taken: int = mini(layered, armor.health)
	armor.health = maxi(0, armor.health - taken)
	_report_hit(HitReport.damage(layered, damage_type))
	_refresh_condition_visual()
	# 护甲血条是"这一格血条那一叠"的一部分，必须单独请求重画
	# （与第 23 轮修的本体血条同一个理由：状态没变时没人会重画）
	_refresh_health_labels()
	return layered


## **这一株有护甲吗**（还活着的那一种）。调试读数 / 自测 / 将来的 UI 用。
func has_armor() -> bool:
	return armor != null and armor.is_alive()


## **授予护甲**（第 50 轮；唯一的入口是 `plant_food_armor` 效果模块）。
##
## `armor_data` 是 `core/data/armor_data.gd` 的资源（生命值 / 减算防御 / 免疫都在里面）。
## 返回是否真的授予了。
##
## ⚠ 已经有护甲时**重置为满**（而不是叠一件、也不是保持残血）：
##   业主的规格是"获得护甲"，而同一株植物连着被喂两次叶绿素时，
##   "刷新到满"是唯一不会产生两件护甲 / 也不会把残甲留在身上的解释。
##   （这一条是第 50 轮的实现补充，业主尚未逐字确认。）
func grant_armor(armor_data: Resource) -> bool:
	if armor_data == null:
		return false
	var instance := PlantArmor.new()
	instance.data = armor_data
	instance.max_health = maxi(1, int(armor_data.health))
	instance.health = instance.max_health
	armor = instance
	_refresh_health_labels()
	_refresh_condition_visual()
	return true


## **受到一次碾压**（第 50 轮新增的入口；业主对护甲的那条规则）。
##
## ── 业主的规格 ──────────────────────────────────────────────
##   *"当拥有护甲的坚果墙受到碾压时，坚果墙不会因此直接死亡，而是他的护甲受到
##   1000 点钝击伤害作为代替。"*
##
## ── 落地形状 ────────────────────────────────────────────────
##   1. **无法被碾压状态**（叶绿素时间自带）-> 直接忽略（第 34 轮预留的状态到这里
##      终于有了第一个读取方；这是业主第 34 轮"以后会有碾压的"那句话的落点）；
##   2. 有活着的护甲 -> 护甲吃 `damage` 点**钝击**伤害（走护甲自己的防御），
##      **本体不死**；溢出不转移（与普通伤害同一条规则）；
##   3. 没有护甲 -> 植物直接死亡（与其它即死效应一致，走正常死亡路径 -> 亡语结算）。
##
## 返回本体实际受到的碾压伤害（有护甲时为 0；无护甲时 = 这个即死效应造成的死亡）。
## ⚠ 本工程**目前没有任何东西会调它**（碾压机制尚未实现），它是给将来准备的唯一入口。
func crush(damage: int = CRUSH_DAMAGE_BLUDGEONING) -> int:
	if not is_alive():
		return 0
	if has_condition(EntityCondition.UNCRUSHABLE):
		return 0
	if armor != null and armor.is_alive():
		var layered := Damage.resolve(
			damage, DamageTypes.BLUDGEONING, 0, armor.data)
		armor.health = maxi(0, armor.health - mini(layered, armor.health))
		flash_hit()
		_report_hit(HitReport.damage(layered, DamageTypes.BLUDGEONING))
		_refresh_condition_visual()
		_refresh_health_labels()
		return 0
	# 没有护甲：碾压 = 即死（走正常死亡路径，亡语照常结算）
	health = 0
	_die()
	return damage


## **赋予状态**（业主说的"可以反复调用的行为"）。
## 规则（不叠加、取较高值、时间到自动解除）全部在 `core/entity_condition.gd`。
func apply_condition(condition: StringName, duration_cs: int) -> int:
	var left := EntityCondition.apply(conditions, condition, duration_cs, self)
	_refresh_condition_visual()
	return left


func apply_conditions(entries) -> void:
	EntityCondition.apply_many(conditions, entries, self)
	_refresh_condition_visual()


func has_condition(condition: StringName) -> bool:
	return EntityCondition.has(conditions, condition)


## 治疗（将来的效果与融合可能用到）。
func heal(amount: int) -> void:
	if amount <= 0 or not is_alive():
		return
	health = mini(max_health, health + amount)
	# 血量变了就要重画血条（第 24 轮：与 `take_damage()` 同一个理由 ——
	# `_refresh_condition_visual()` 只在**状态**变化时才重画，而治疗不改状态）
	_refresh_health_labels()


## **把生命值恢复到满**（第 50 轮新增；坚果墙 / 高坚果的叶绿素效果用）。
##
## 业主：*"在叶绿素时间开始的那一刻就将它自己的生命值恢复至满"*。
## 用 `heal(+∞)` 也行，但"回满"是一条独立的规则（将来可能有"回满但不能超过上限"、
## "回满并清除某些状态"之类的扩展），因此给它一个明确的入口。
func heal_to_full() -> void:
	if not is_alive():
		return
	health = max_health
	_refresh_health_labels()


## 调试用：直接杀死（会正常触发亡语）。
func kill() -> void:
	if not is_alive():
		return
	health = 0
	_die()


## **被铲子铲除**（第 32 轮新增，玩家用铲子挖掉这一株时唯一的入口）。
##
## ── 与 `kill()` 的区别（这是本函数存在的全部理由）──────────────
##   业主第 32 轮：*"植物在被铲掉时，其死亡时的效果不生效（除非显式设置为 true）。
##   土豆地雷和冰冻生菜被铲掉时死亡效果都不生效。"*
##   因此这里先打上 `removed_by_shovel` 标记，再走**同一条**死亡路径
##   （`_die()` -> 发 `died` -> 种植管理器释放格位 -> 自己 `queue_free()`），
##   只是 `_trigger_deathrattle()` 会因为那个标记 + `deathrattle_on_removed` 而跳过亡语。
##
## ⚠ 不走 `kill()` 再"事后补救"：亡语是在 `_die()` 里结算的，事后补救没有落点。
##   也**不新增第二条死亡路径** —— 4.8 的教训（闸门要放在唯一入口）在这里同样适用：
##   "被铲掉"与"被啃死"除了亡语那一个判据之外必须完全一致。
##
## 返回是否真的铲掉了（已经死了的返回 false）。
##
## ⚠ **第 34 轮加了一道闸门**：处于"无法被铲除"状态时**铲不掉**（业主对樱桃炸弹的
## 要求："处于无法被铲除状态的植物是无法被铲除的"）。闸门放在这里而不是铲子那一侧，
## 是因为"这一株能不能被铲"是**这一株自己的属性**，而铲子只是发起方
## （4.8 的教训：闸门放在唯一入口）。
func dig_up() -> bool:
	if not is_alive():
		return false
	if not can_be_shoveled():
		return false
	removed_by_shovel = true
	health = 0
	_die()
	return true


# ---------------------------------------------------------------------------
# 推进（由 Battle 每个物理步遍历场上植物调用一次，1 物理步 = 1 厘秒）
# ---------------------------------------------------------------------------

func tick(cs: int = 1) -> void:
	if cs <= 0 or not is_alive() or data == null:
		return
	# ── 叶绿素时间：**周期性效应暂时冻结，且进度保留**（第 34 轮）──────────
	#
	# 业主：*"一个植物如果具有周期性的效应，例如豌豆射手的周期性攻击或者向日葵的
	# 周期性生产，那么叶绿素时间内，周期会被暂时冻结，且进度保留。"*
	#
	# 实现方式是"**整块跳过**"而不是"把倍率乘 0"：倍率乘 0 会把进度也一起丢掉
	# （向日葵刚走了一半的周期会归零），而"跳过"意味着 `_sun_progress_cs` /
	# 攻击冷却 / 武装倒计时**原封不动**，叶绿素时间一结束就从原来的地方接着走。
	#
	# ⚠ 唯一的例外是**已经点着的引信**：那是一次不可逆的承诺（前摇走完就自爆），
	#   把它冻住会让这株植物永远停在半途。因此它照常推进。
	#   实际上它不可能与叶绿素时间同时出现（喂食会拒绝引信中的植物），
	#   这条分支只是把"结构上不可能"写成"即使发生也不会卡住"。
	if is_plant_food_active():
		if pre_cast_started:
			tick_pre_cast(cs)
		_tick_plant_food_behaviors(cs)
	else:
		_tick_arm(cs)
		# 产阳光**不受冻结影响会被禁**：冻结时进度计时速度 ×0（业主规则），
		# 由 `_tick_sun_produce()` 内部按状态倍率折算，而不是整块跳过 ——
		# 这样"寒冷减半"与"冻结归零"用的是同一条规则（见 core/entity_condition.gd）。
		_tick_sun_produce(cs)
		for behavior in _behaviors:
			if behavior != null and is_instance_valid(behavior):
				behavior.tick(cs)
	# ⚠ **前摇的配色必须在行为推进之后同步**（第 28 轮）：
	#   前摇计时是 `pre_cast` 行为推进的，早一步取到的就是上一帧的进度。
	_sync_pre_cast_visual()
	EntityCondition.tick(conditions, cs)
	_refresh_condition_visual()
	# 第 56 轮：叶绿素时间开始 / 结束的那一刻，让**所在格的底色**跟着翻一次
	# （格子底色由网格画，网格只认"格子里有没有植物"，见 `_sync_plant_food_cell_visual()`）。
	_sync_plant_food_cell_visual()
	# 每帧同步一次"生命值开关 -> 文字上移"：开关随时可能被按键切换，
	# 而 `is_equal_approx` 的提前返回让常态下这里只是一次比较（见 `_sync_name_offset()`）。
	_sync_name_offset()
	# ⚠ **倒计时那行字要自己请求重绘**（第 19 轮修的真 bug）。
	#   `_refresh_condition_visual()` 只在**状态**变化时才 `queue_redraw()`，
	#   而倒计时是每帧都在变的 —— 于是向日葵的 `(7.5)` 会**永远停在 7.5**
	#   （数值其实在变，只是从来没人让它重画）。
	#   这里按"显示文本是否变化"来请求重绘：文本没变（例如整数秒之间）就什么都不做，
	#   因此常态下每帧只是一次字符串比较。
	_sync_countdown_visual()
	# ⚠ "加速剩余时间"必须**最后**推进。
	#   它决定的是"本步还剩多少加速"，若在 `_tick_arm()` 之前先扣掉，
	#   加速的最后一步就会退化成 ×1（第 18 轮实测：申请 400 厘秒 ×2，
	#   实际只走了 799 而不是 800）。放在最后推进，
	#   则第 400 步仍然享受 ×2，第 401 步才回到 ×1。
	_tick_countdown_speed(cs)
	# 受击闪烁（第 20 轮）：纯表现，放在最后推进
	_tick_flash(cs)


## 倒计时文本变化时请求重绘（见 `tick()` 里的说明）
func _sync_countdown_visual() -> void:
	if _visual == null:
		return
	var current := visual_sub_text()
	if current == _last_sub_text:
		return
	_last_sub_text = current
	_visual.queue_redraw()


# ---------------------------------------------------------------------------
# 内建行为：统一倒计时入口（第 18 轮）
# ---------------------------------------------------------------------------

## **所有倒计时推进的唯一入口**（业主第 18 轮的设计要求）。
##
## 把"本步实际推进了多少厘秒"算出来：只有真正经过这里的计时才会被
## `countdown_speed_multiplier` 加速，将来的"歌唱向日葵"因此只要改倍率即可。
##
## ⚠ **状态倍率不在这里乘**。寒冷 / 冻结对**生产**的影响是
##   `EntityCondition.production_multiplier()`（×0.5 / ×0），由产阳光那一侧自己折算；
##   而对**准备 / 前摇**没有任何状态影响。
##   两套倍率服务的对象不同，混在一起会让"冻结的土豆地雷还能不能准备好"
##   这类问题失去明确答案（当前答案：**能**，冻结不阻止准备完成，只阻止攻击）。
func _tick_countdown(cs: int) -> int:
	return int(round(float(cs) * maxf(0.0, countdown_speed_multiplier)))


## 推进"倒计时加速"自身的剩余时间（由 `tick()` 在**最后**调用，理由见那里）
func _tick_countdown_speed(cs: int) -> void:
	if countdown_speed_remaining_cs <= 0:
		return
	countdown_speed_remaining_cs = maxi(0, countdown_speed_remaining_cs - cs)
	if countdown_speed_remaining_cs <= 0:
		countdown_speed_multiplier = 1.0


## **给这株植物的倒计时加速**（未来的"歌唱向日葵"用；现在只有自测在用）。
##
## `multiplier` 是倍率（2.0 = 走两倍快），`duration_cs` 是持续多久。
## 重复调用取**较高倍率**、持续时间同样取较长值（与状态的规则一致，
## 免得同一个效应叠加出"×4 走 1 秒"这种不可预期的结果）。
func apply_countdown_speed(multiplier: float, duration_cs: int) -> void:
	if multiplier <= 0.0 or duration_cs <= 0:
		return
	countdown_speed_multiplier = maxf(countdown_speed_multiplier, multiplier)
	countdown_speed_remaining_cs = maxi(countdown_speed_remaining_cs, duration_cs)


# ---------------------------------------------------------------------------
# 内建行为：武装状态机（土豆地雷"15 秒后准备完毕"）
# ---------------------------------------------------------------------------

func _tick_arm(cs: int) -> void:
	if armed:
		return
	arm_remaining_cs = maxi(0, arm_remaining_cs - _tick_countdown(cs))
	if arm_remaining_cs <= 0:
		armed = true
		_sync_armed_visual()
		_refresh_health_labels()


## **立刻准备好**（第 50 轮新增；土豆地雷的叶绿素效果用）。
##
## 业主对土豆地雷：*"在叶绿素时间开始的那一刻，土豆地雷会立即准备完毕。"*
## 以及"以此法生成的土豆地雷在被生成后会立刻准备完毕"。
##
## ⚠ 它只做"从没准备好变成准备好"这一件事，**不碰任何别的状态**
##   （与 `_tick_arm()` 走完之后的结果逐字相同：`armed = true`、倒计时归零、重画）。
func arm_immediately() -> void:
	if armed and arm_remaining_cs == 0:
		return
	armed = true
	arm_remaining_cs = 0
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
##
## 推进量经过**两层**倍率，顺序是先"外部加速"再"状态倍率"：
##   1. `_tick_countdown()` —— 第 18 轮的统一倒计时入口
##      （未来的"歌唱向日葵"让它 4 秒走 8 秒的生产进度）；
##   2. `EntityCondition.production_multiplier()` —— 寒冷 ×0.5、冻结 ×0。
## 两者相乘，因此"被加速的冻结向日葵"仍然是 0（冻结优先，符合直觉）。
func _tick_sun_produce(cs: int) -> void:
	if data == null or not data.produces_sun():
		return
	var accelerated := _tick_countdown(cs)
	var scale := EntityCondition.production_multiplier(conditions)
	var effective := int(round(float(accelerated) * scale))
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
##
## ⚠ 第 50 轮把它变成**公开入口**并加了 `amount` 参数：向日葵的叶绿素效果
##   （`plant_food_sun`）要在第 40 / 60 厘秒各产一次阳光，而它必须走**同一个**
##   `sun_energy.gain()` —— 于是"产阳光"只有这一份实现，不另开一条加阳光的路。
##   （`amount < 0` = 用数据里的 `sun_produce_amount`，即原来的行为。）
func produce_sun(amount: int = -1) -> int:
	var value: int = amount
	if value < 0:
		value = data.sun_produce_amount if data != null else 0
	if value <= 0:
		return 0
	if _sun_energy == null or not is_instance_valid(_sun_energy):
		return 0
	_sun_energy.gain(value)
	sun_produced.emit(self, value)
	return value


## 原来的私有入口（保留名字，内部转给公开的 `produce_sun()`）
func _produce_sun() -> int:
	return produce_sun()


## 距离下一次产阳光还有多少厘秒（调试显示 / 断言用）
func sun_produce_remaining_cs() -> int:
	if data == null or data.sun_produce_interval_cs <= 0:
		return 0
	return maxi(0, data.sun_produce_interval_cs - _sun_progress_cs)


# ---------------------------------------------------------------------------
# 叶绿素时间（plant food）—— 第 34 轮新增
# ---------------------------------------------------------------------------
##
## ── 谁调 `start_plant_food()` ────────────────────────────────
##   `gameplay/battle/planting.gd` 的 `feed_plant_food(cell)`（**唯一**入口）。
##   它负责"选格子 / 扣叶绿素 / 拒绝引信中的植物"，本文件只负责
##   "让这一株进入叶绿素时间、把它该有的状态挂上、把效果跑起来"。
##
## ── 为什么时长由数据给、效果由行为给 ────────────────────────
##   业主："叶绿素时间持续多久（默认值为 0 厘秒）以及具体产生什么效果由这个植物本身
##   决定（如果这个植物没有写，那就是叶绿素不会被喂给这个植物，叶绿素不消耗，
##   且不产生任何效果）。" —— 于是判据是 `PlantData.has_plant_food_effect()`，
##   而"效果"与普通行为同一套约定：取值 = `gameplay/plant_food_behaviors/` 下的文件名。

## **这一株能被喂叶绿素吗**（纯数据判据，见 `PlantData.has_plant_food_effect()`）。
func has_plant_food_effect() -> bool:
	return data != null and data.has_plant_food_effect()


## **进入叶绿素时间**。返回是否真的进去了（没进去 = 调用方**不应该扣叶绿素**）。
##
## ── 三条拒绝理由（每一条都对应业主的一句规格）──────────────
##   1. 这个植物没有叶绿素效果 -> 不能被喂（业主："如果这个植物没有写，那就是
##      叶绿素不会被喂给这个植物，叶绿素不消耗，且不产生任何效果"）；
##   2. **它正在引信里** -> 不能被喂（业主："叶绿素不会被喂给正在引信中的植物"）；
##   3. 它已经在叶绿素时间里 -> 不叠加（业主没写这种情况；不叠加与"状态不叠加"
##      这条通则一致，而且能避免"两次齐射交织在一起"这种说不清的表现）。
##
## ── 挂哪三个状态 ────────────────────────────────────────────
##   业主：*"处于叶绿素时间内，一个植物处于无敌状态和无法被碾压状态"* ——
##   因此除了 `plant_food` 这个"计时器状态"本身，还挂上 `invulnerable` 与
##   `uncrushable`，**时长完全相同**。三者都由 `EntityCondition` 逐厘秒倒数，
##   于是"叶绿素时间结束"与"无敌结束"天然是同一时刻，不会有两套计时对不上。
func start_plant_food() -> bool:
	if not is_alive() or not has_plant_food_effect():
		return false
	if is_fuse_active() or is_plant_food_active():
		return false
	var duration := maxi(1, data.plant_food_duration_cs)
	# ⚠ 顺序有意：**先装配效果、装配失败就什么都不挂**（于是调用方不会扣叶绿素、
	#   玩家看不到"进了叶绿素时间但什么也没发生"）。
	#   否则"数据写的效果脚本找不到"会变成"叶绿素被扣了、白白浪费"。
	if not _setup_plant_food_behaviors():
		return false
	apply_condition(EntityCondition.PLANT_FOOD, duration)
	apply_condition(EntityCondition.INVULNERABLE, duration)
	apply_condition(EntityCondition.UNCRUSHABLE, duration)
	for behavior in _plant_food_behaviors:
		if behavior != null and is_instance_valid(behavior) and behavior.has_method("begin"):
			behavior.begin()
	plant_food_started.emit(self)
	return true


## 叶绿素时间还剩多少厘秒（调试 / 自测用；不在其中时返回 0）
func plant_food_remaining_cs() -> int:
	return EntityCondition.remaining(conditions, EntityCondition.PLANT_FOOD)


## 长度 = `data.plant_food_duration_cs`（供调试读数算"走了多少"）
func plant_food_total_cs() -> int:
	return data.plant_food_duration_cs if data != null else 0


## 装配叶绿素效果模块（**第一次被喂的时候才装**，见 `PlantData.plant_food_behavior`）。
##
## ── 为什么延迟到这一刻 ──────────────────────────────────────
##   绝大多数植物没有叶绿素效果，开局就给它们各建一个空节点是白花的开销；
##   而且"被喂"这件事发生在植物**已经进树之后**，因此这里可以**直接**
##   `add_child()`（不必用 `call_deferred` 去绕第 16 轮那个"setup 早于入树"的坑）。
##
## 返回"现在至少有一个可用的效果模块"（**调用方不许在 false 时扣叶绿素**，
## 见 `start_plant_food()` 的说明）。
func _setup_plant_food_behaviors() -> bool:
	if not _plant_food_behaviors.is_empty():
		return true
	if data == null or data.plant_food_behavior == &"":
		return false
	# ⚠ 必须显式标类型：`data` 是 Resource（无类型成员），返回值是 Variant，
	#   而本工程把"从 Variant 推断类型"当作错误（HANDOFF 4.5）。
	var path: String = data.plant_food_behavior_path()
	if not ResourceLoader.exists(path):
		push_warning("植物 %s 声明了叶绿素效果行为 %s，但找不到 %s" % [
			str(data.id), str(data.plant_food_behavior), path])
		return false
	var script: GDScript = load(path)
	var behavior = script.new()
	behavior.name = String(data.plant_food_behavior)
	add_child(behavior)
	_plant_food_behaviors.append(behavior)
	return true


## 推进叶绿素效果模块（由 `tick()` 在"处于叶绿素时间里"那一支调用）
func _tick_plant_food_behaviors(cs: int) -> void:
	for behavior in _plant_food_behaviors:
		if behavior != null and is_instance_valid(behavior):
			behavior.tick(cs)


## **已装配的叶绿素效果模块**（只读；调试读数与自测用）。
##
## 正常玩法里没有人需要它 —— 但"叶绿素效果到底有没有装、装了几个"是自测必须能问的，
## 而 `_plant_food_behaviors` 是私有约定。因此给一个明确的只读入口。
func plant_food_modules() -> Array:
	return _plant_food_behaviors


## 调试显示用：叶绿素效果的一句话
func describe_plant_food() -> String:
	if not has_plant_food_effect():
		return "none"
	var parts := PackedStringArray()
	parts.append("%s %.1fs" % [
		str(data.plant_food_behavior),
		float(data.plant_food_duration_cs) / 100.0])
	if is_plant_food_active():
		parts.append("active %dcs" % plant_food_remaining_cs())
	for behavior in _plant_food_behaviors:
		if behavior != null and is_instance_valid(behavior) and behavior.has_method("describe"):
			parts.append(String(behavior.describe()))
	return " ".join(parts)


# ---------------------------------------------------------------------------
# 前摇与亡语
# ---------------------------------------------------------------------------

## 收到"该出手了"的信号（由 `explode_on_contact` 等行为模块调用）。
##
## 启动前摇。
##
## 语义：
##   - 第一次调用时启动前摇计时（`data.pre_cast_cs`），返回 true；
##   - 已经启动过则返回 false（不重复启动）。
##
## **前摇期间无敌**（第 18 轮，业主明确要求）：
##   业主原话：*"土豆地雷和冰冻生菜主动自爆的这 0.5 秒前摇期间应当是 invulnerable 的，
##   免疫所有伤害。"* 实现方式就是给植物自己挂上 `invulnerable` 状态
##   （业主："我需要你定义一个新的状态：invulnerable"）——
##   而不是在这里写一个 `is_invulnerable` 布尔量，因为状态是**通用**机制：
##   同一套东西将来也能给别的生物用，而且调试读数、显示开关都天然认得它。
##
##   注意无敌**只免疫伤害**：前摇期间它照样会被冻住、会被施加别的状态，
##   也照样可以被"不造成伤害的即死效应"杀死（见 `EntityCondition.can_be_damaged()`）。
##
## 前摇结束由 `on_pre_cast_finished()` 决定做什么。
##
## ⚠ **第 20 轮：引信只在"已经准备好"之后才可用**。
##   业主：*"土豆地雷的『引信』功能（侦测到敌人进入爆炸范围，短暂前摇后消灭自己，
##   前摇期间无敌）应当仅在其已经准备好的情况下才可用。目前发现土豆地雷在没有准备好的
##   情况下依然有引信功能（不过和预期一样，它此时死亡不引发爆炸）。"*
##
##   因此这里加一道**总闸**。放在这个函数里而不是各个触发点，是因为
##   "该出手了"的**入口只有这一个** —— 所有触发条件（敌人靠近 / 被啃食 /
##   将来的任何新条件）最终都调它，所以闸门只写一处就够。
##   （第 19 轮之前 `explode_on_contact` 自己检查了 `armed`，但"被啃食"那条路径
##     直接调本函数，于是绕过了检查 —— 这就是业主看到的现象。）
##   没有"准备"概念的植物 `armed` 恒为 true，不受影响。
func request_pre_cast() -> bool:
	if pre_cast_started or not is_alive():
		return false
	if not armed:
		return false
	pre_cast_started = true
	pre_cast_remaining_cs = maxi(0, data.pre_cast_cs)
	_apply_pre_cast_invulnerability()
	# 第 34 轮：引信期间"无法被铲除"（由数据决定，目前只有樱桃炸弹写 true）。
	# 时长取"前摇 + 一点余量"，与无敌同一个理由（见 `_apply_pre_cast_invulnerability()`）：
	# 精确等于 `pre_cast_cs` 时最后一步会先过期、再结算自爆，那一步就丢了保护。
	if data.unshovelable_while_fusing:
		apply_condition(EntityCondition.UNSHOVELABLE, maxi(1, data.pre_cast_cs + 1))
	pre_cast_requested.emit(self)
	# 前摇为 0 时立刻结束（不必等一帧）
	if pre_cast_remaining_cs <= 0:
		on_pre_cast_finished()
	return true


## 挂上前摇无敌。持续时间取"前摇 + 一点余量"：
## 每帧推进的顺序是"植物 tick（推进前摇 -> 可能自爆）"，
## 因此精确等于 `pre_cast_cs` 时，最后一个物理步里状态会**先**过期、
## 再结算自爆 —— 那一步就失去了保护。多给 1 厘秒即可覆盖这种边界，
## 而且因为前摇结束会主动移除它，这个余量不会泄漏到死后。
func _apply_pre_cast_invulnerability() -> void:
	apply_condition(EntityCondition.INVULNERABLE, maxi(1, data.pre_cast_cs + 1))


## 移除前摇无敌（只在自己挂过的时候移除）。
##
## ⚠ 第 34 轮加了一道判断：**叶绿素时间自己也挂着 `invulnerable`**，
##   而两者的时长不一定相同（前摇 50 厘秒、叶绿素时间由植物数据给）。
##   若前摇结束时无条件移除，就会把叶绿素时间的无敌一起摘掉 ——
##   于是"本该无敌的那几秒"变成可以挨打。因此叶绿素时间进行中时不移除。
func _remove_pre_cast_invulnerability() -> void:
	if is_plant_food_active():
		return
	if has_condition(EntityCondition.INVULNERABLE):
		EntityCondition.remove(conditions, EntityCondition.INVULNERABLE)
		_refresh_condition_visual()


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
	# 前摇结束就不再需要无敌了（第 18 轮）。放下得早一点没有坏处：
	# 这一帧之后它就死了，而"无敌"本身不该被带进亡语结算。
	_remove_pre_cast_invulnerability()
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


## **有没有敌人进入"我这株植物的效应覆盖范围"**（第 18 轮抽出）。
##
## ── 触发范围由谁决定（业主第 18 轮的裁定）────────────────────
##   业主原话：*"爆炸的触发范围由可以产生爆炸的效应本身来决定。土豆地雷和冰冻生菜是
##   「触发他们效果的范围等同于爆炸的覆盖范围」，可以理解为特例。"*
##
##   所以本函数的规则是：
##     - **缺省**：一场爆炸的触发范围 = 它自己的**覆盖范围**（地雷 / 生菜就是这种情况）；
##     - 若这场爆炸显式写了 `trigger_*` 字段（形状 / 尺寸 / 半径 / 中心），
##       就用那一套几何判定 —— 这就是"可以由这个爆炸本身另行规定"。
##
## ── 多场爆炸用"并集"（业主第 18 轮）────────────────────────
##   业主原话：*"一个植物会产生多场爆炸时，默认按「并集」判定触发，
##   但可以被覆写（可以由这个植物或者这个爆炸本身另行规定）。"*
##   因此这里遍历**所有**爆炸，任意一场够到敌人就算被触发。
##   覆写方式是给某个 spec 加 `"trigger_ignored": true`（这场不参与触发判定）
##   或给它一套 `trigger_*` 几何。
##
## 返回 true 表示"该出手了"。
func is_enemy_in_effect_range() -> bool:
	if data == null or not data.has_on_death_effects():
		return false
	var enemies := _collect_enemies()
	if enemies.is_empty():
		return false
	var center_point := position
	var cell_center := position
	var grid_host = find_grid_host()
	if grid_host != null:
		cell_center = grid_host.grid.cell_center(cell.x, cell.y)
	# 并集：任意一场爆炸够到敌人即触发
	for spec in data.on_death_effects:
		if bool(spec.get("trigger_ignored", false)):
			continue
		if _spec_reaches_enemy(spec, center_point, cell_center, enemies):
			return true
	return false


## 单独一场爆炸的触发判定（几何取自它自己的覆盖范围，或它自己的 `trigger_*` 覆写）
func _spec_reaches_enemy(spec: Dictionary, center_point: Vector2, cell_center: Vector2,
		enemies: Array) -> bool:
	var trigger_spec := _trigger_spec(spec)
	var footprint := Effects.explosion_footprint(trigger_spec, center_point, cell_center)
	var candidates: Array = []
	for enemy in enemies:
		if enemy == self:
			continue
		candidates.append(enemy)
	var by_overlap := bool(trigger_spec.get("contact_by_overlap", true))
	# ⚠ **第 47 轮修掉的一个隐含 bug**：这里以前写的是 `int(footprint["shape"])`。
	#   形状自第 28 轮起是字符串记号，`int(&"circle")` = 0，而 `normalize_shape(0)`
	#   会把它当成 `rectangle` —— 于是"圆形爆炸的触发判定"一直按**矩形**算，
	#   樱桃炸弹的触发范围因此与结算范围不一致（第 17 轮反复强调两者必须同一套几何）。
	#   现在形状原样是 StringName，直接传。
	var hits := Effects.select_targets(
		footprint["shape"], footprint["rect"], footprint["center"],
		float(footprint["radius_px"]), candidates, by_overlap)
	# 行波及走 `row_scope_of()`（第 47 轮）：它已经包含
	# "预制范围 -> 显式字段 -> 旧 same_row_only"的完整取值顺序，
	# 因此 `trigger_spec` 里携带的 range / row_scope / same_row_only 都会被认到。
	hits = Effects.filter_row_scope(hits, footprint["center"],
		Effects.row_scope_of(trigger_spec))
	return not hits.is_empty()


## 从一场爆炸的 spec 里取出"用于**触发判定**的几何"。
##
## 缺省就是这场爆炸自己的几何；若写了 `trigger_*` 覆写字段，
## 则用覆写值替换掉对应的键（业主："可以被覆写"）。
##
## ⚠ **只覆盖写了的那几个字段**（第 47 轮）：没写的继续用 spec 自己的值 ——
##   可能是显式字段，也可能是预制范围（`range`）提供的。第 47 轮以前这里用
##   `spec.get("width_px", 0.0)` 这类兜底，于是"只写 range、不写显式尺寸"的数据
##   一旦用了 `trigger_shape`，宽高就会被**覆盖成 0**，触发判定直接什么都够不到。
##   这类静默失败正是第 47 轮要消灭的，因此改成"存在才覆盖"。
func _trigger_spec(spec: Dictionary) -> Dictionary:
	if not spec.has("trigger_shape") and not spec.has("trigger_width_px") \
			and not spec.has("trigger_height_px") and not spec.has("trigger_radius_px") \
			and not spec.has("trigger_center"):
		return spec
	var result := spec.duplicate()
	if spec.has("trigger_shape"):
		result["shape"] = spec["trigger_shape"]
	if spec.has("trigger_center"):
		result["center"] = spec["trigger_center"]
	if spec.has("trigger_width_px"):
		result["width_px"] = spec["trigger_width_px"]
	if spec.has("trigger_height_px"):
		result["height_px"] = spec["trigger_height_px"]
	if spec.has("trigger_radius_px"):
		result["radius_px"] = spec["trigger_radius_px"]
	return result


## **被啃食时**的钩子：僵尸每咬一口都会调它（见 `gameplay/entities/zombie.gd` 的 `_eat`）。
##
## 第 17 轮：这里**不再直接生效**，而是走与前摇同一条路
## （业主对冰冻生菜的规定是"当有敌人进入爆炸范围时，短暂前摇后杀死自身"）。
## 也就是说"被啃"与"敌人靠近"**都是触发条件**，触发之后的行为完全一样：
## 启动前摇 -> 自爆 -> 亡语炸开。
##
## 触发条件由**行为开关**决定（`explode_on_contact` 或本函数），
## 但"触发后做什么"只有一份实现（`request_pre_cast()`）。
##
## ── 第 49 轮：把"谁咬的我"传进来，并转给需要它的行为模块 ──────
##   黄油毛茛的反击必须瞄准**啃它的那只僵尸**，因此 `source` 是僵尸节点。
##   本函数保持向后兼容（`source = null`）：冰冻生菜之类的老路径不看它、行为也不变。
##   行为模块通过可选的 `on_eaten(source)` 接收这个事件 —— 与 `tick()` 同一套
##   "有这个方法就调"的约定，因此加反击不需要改 `Plant` 的分派表。
##
##   ⚠ **"这一口有没有啃死我"的判断已经在调用方做过**：`Zombie._eat()` 先结算伤害，
##     只有在植物还活着时才会走到这里（见那边的顺序）。因此本函数里再判一次
##     `is_alive()` 是**防御性**的，不是"主要判据"。
func take_eaten(source = null) -> void:
	if data == null or not is_alive():
		return
	if data.has_pre_cast():
		request_pre_cast()
	for behavior in _behaviors:
		if behavior == null or not is_instance_valid(behavior):
			continue
		if behavior.has_method("on_eaten"):
			behavior.on_eaten(source)


## **这一株会在空中截停滑板小鬼的跳跃吗**（第 43 轮新增）。
##
## 数据字段是 `PlantData.air_block`（缺省 false；目前只有高坚果是 true），
## 规则（"跳跃被拦截 -> 它停在植物面前"）在 `gameplay/entities/zombie.gd` 的
## 滑板跳跃状态机里，本函数只是**僵尸侧要的那个读取入口** ——
## 僵尸用 `has_method("air_blocks_jump")` 调它，因此对"不是植物的东西"天然安全。
func air_blocks_jump() -> bool:
	return data != null and data.air_block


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
	var armor_text := ""
	if armor != null:
		armor_text = " armor=%s" % armor.health_text()
	return "%s @(%d,%d) hp=%d/%d%s ready=%s condition=%s" % [
		id_text, cell.x, cell.y, health, max_health, armor_text, str(armed),
		EntityCondition.describe(conditions)]


## 调试显示：数据那一侧的行为摘要 + 叶绿素效果（第 34 轮把两者拼在一起）。
## ⚠ 名字保持 `describe_behavior()`：`gameplay/debug_zombie_spawner.gd` 与调试读数
##   都在用它，改签名会牵动一片无关的代码。
func describe_behavior() -> String:
	if data == null:
		return "?"
	var text: String = data.describe_behavior()
	if has_plant_food_effect():
		text += ";pf[%s]" % describe_plant_food()
	return text


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 名字走国际化键（11.1）；尺寸来自数据
	_visual.configure(PlaceholderVisual.CATEGORY_PLANT, display_name(), data.box_size())
	# **位置**：占位图形相对格中心的偏移（第 28 轮；南瓜头贴在格子下沿）
	_visual.position = data.body_offset
	# **外轮廓描边色 = 血条描边色**（第 28 轮业主指定的测试阶段规则），按层取色；
	# 文字描边保持深色（否则南瓜头的蓝色描边会让名字发蓝、不好读）
	_visual.outline_color = PlantLayers.health_outline_color(data.plant_layer)
	# 名字下面那行"还需要多久准备好"由占位图形自己画（业主第 17 轮的要求）
	_visual.sub_text_provider = Callable(self, "visual_sub_text")
	add_child(_visual)
	# 生命值文字：单独一个节点，因为真实美术接入后占位图形会被替换掉，而它要保留
	var labels := HealthLabelNode.new()
	labels.name = "HealthLabels"
	labels.z_index = 5
	add_child(labels)
	_sync_armed_visual()
	_refresh_condition_visual()


## ⚠ **第 19 轮起这里不再需要做任何事**：文字上移改由
## `PlaceholderVisual.name_offset()` 在**绘制时**现算（每帧问一次开关），
## 因此不存在"植物没 tick 就没跟上开关"的问题。
## 保留这个函数只是为了不破坏 `_build_visual()` 的调用顺序与将来的扩展点。
func _sync_name_offset() -> void:
	pass


## 占位图形"名字下面那行字"的内容。
##
## ── 第 18 轮：改成**通用的倒计时显示**（业主要求）──────────────
##   业主原话：*"我希望向日葵的剩余生产倒计时也可以被显示。就和土豆雷的剩余准备
##   倒计时一样。我会经常希望用到这个倒计时显示功能……建议定义成一个函数……
##   那些需要用到倒计时显示功能的植物共享这个功能，就不需要去重复实现同一个功能了。"*
##
##   所以这里不再写"土豆地雷专用"的判断，而是问植物自己：
##   **你有没有正在倒计时的事情？** 答案由 `countdown_entries()` 给出。
##   一株植物可以有多条（例如将来的食人花"还要消化 3 口" + "还要 2 秒嚼完"），
##   但占位图形目前只有**一行**位置，因此显示第一条。
##   （多条并排显示是表现层的事，等真的有植物需要两条时再扩 `PlaceholderVisual`。）
func visual_sub_text() -> String:
	return TimeFormat.format_countdown_list(countdown_remaining_list())


## **这株植物当前正在倒计时的事情的"剩余量"列表**（厘秒，按显示顺序）。
##
## 与 `countdown_entries()` 的分工：那个返回带"含义"标签的完整条目（供调试与自测），
## 这个只返回数字 —— 显示层需要的正是它，而"含义"对玩家是不可见的。
##
## 业主第 19 轮："一个植物可以承载多个倒计时……显示为形如 `(a, b, c)` 的格式。"
## 因此这里是一个**列表**：超级食人花将来会返回 3 个独立消化时间。
func countdown_remaining_list() -> Array:
	var result: Array = []
	for entry in countdown_entries():
		result.append(int(entry.get("remaining", 0)))
	return result


## **这株植物当前正在倒计时的事情**（第 18 轮新增的通用机制）。
##
## 返回一个数组，每项形如：
##   {"kind": &"arm", "remaining": 1234}
## （`remaining` 一律是**厘秒** —— 第 19 轮业主澄清"倒计时总是以时间为单位，
##   呈现给玩家时以秒为单位"，因此这里不再有"单位"这个字段。）
##
## ── 设计要点（业主第 18 轮的原话）──────────────────────────
##   *"尽管倒计时的含义应当由植物本身去定义（比如向日葵的倒计时是还剩多久才进行
##   下一次阳光生产，土豆地雷的倒计时是还剩多久才准备好），但未来预期会加入可以
##   加速不同植物的不同倒计时的效应"*
##
##   因此这里的每个 `kind` 都是"**这株植物自己给这段倒计时起的名字**"，
##   而**推进**它们的地方统一是 `_tick_countdown()`（唯一的速度入口）。
##   `kind` 目前只用于调试读数与自测断言；将来若要做"只加速某一种倒计时"，
##   就在这里按 kind 过滤。
##
## **可以返回多条**（业主第 19 轮给的例子：超级食人花同时吃最多 3 个僵尸，
## 每个僵尸独立计算消化时间）。显示层会用 `TimeFormat.format_countdown_list()`
## 把它们合成 `(a, b, c)`。
##
## 已经完成的事情**不再出现在列表里**（土豆雷准备好之后就不再显示倒计时，
## 向日葵产出的那一瞬间也不显示）—— 这比"显示一个 0"清楚得多。
func countdown_entries() -> Array:
	var result: Array = []
	# 准备倒计时（土豆地雷）：只在"还没准备好"时存在
	if data != null and data.has_arming() and not armed and arm_remaining_cs > 0:
		result.append({"kind": &"arm", "remaining": arm_remaining_cs})
	# 阳光生产倒计时（向日葵）：含义是"还要多久才产出下一次阳光"
	if data != null and data.produces_sun():
		var left := sun_produce_remaining_cs()
		if left > 0:
			result.append({"kind": &"sun_produce", "remaining": left})
	return result


## 未准备好时把占位图形调暗（土豆地雷"埋着、还没准备好"的视觉提示）。
## 真实美术接入后换成"埋在地里的贴图"（G1）。
func _sync_armed_visual() -> void:
	if _visual == null:
		return
	_visual.fill_color = _wanted_visual_color()
	# 第 50 轮：底色的"想要的值"里可能出现亮白色（叶绿素时间），
	# 而名字的常规颜色也是白色 —— 两者一起同步，否则白底白字。
	_visual.text_color = _wanted_text_color()
	_visual.queue_redraw()


## **名字现在该是什么颜色**（第 50 轮抽出；理由见 `TEXT_COLOR_ON_BRIGHT_BODY`）。
##
## 它必须与填充色**一起**在 `_sync_armed_visual()` 里写：
## 叶绿素时间是"条件的组合在变"（剩余时间每步都在变），
## 因此 `_refresh_condition_visual()` 每一步都会走到这里 —— 与填充色同一节奏。
func _wanted_text_color() -> Color:
	# ⚠ **第 56 轮：业主改了叶绿素时间的视觉规则** ——
	#   *"该植物所在格子的背景底色（通常是青色）变为亮白色。
	#     该植物的占位图形和其文本颜色依然保持原本的颜色。"*
	# 因此**名字这一段时间不再变色**：底色变白的是**格子**（由
	# `gameplay/battle/grid_manager.gd` 画，见那里的 `COLOR_OCCUPIED` 一支），
	# 而不是植物本体。下面这段是第 50 轮那版"底色变白 -> 名字改深色"的配套代码，
	# **按业主要求保留为注释**（将来若要让植物本体也变白，这一行取消注释即可）。
	#
	# if is_plant_food_active():
	# 	return TEXT_COLOR_ON_BRIGHT_BODY
	return TEXT_COLOR_DEFAULT


## **这株植物"现在应该是什么颜色"**（第 28 轮抽出）：
##   类别底色 × 是否准备好（调暗）× 状态染色 × **前摇渐变**。
##
## ── 为什么必须收成一个函数（第 28 轮实测踩到的坑）──────────────
##   `_refresh_condition_visual()` 会按 `EntityCondition.describe(conditions)` 去重，
##   而那个字符串**包含状态的剩余时间**（`invulnerable:26`）——所以只要身上有任何一个
##   状态在倒数，它每一步都会认为"状态变了"，于是**每一步都调 `_sync_armed_visual()`
##   把填充色重写一遍**。
##
##   第一版把"前摇渐变的颜色"只写在 `_sync_pre_cast_visual()` 里，于是它刚设好、
##   同一 tick 里就被 `_sync_armed_visual()` 覆盖回绿色（自测当场抓到：进度 0.5 时
##   颜色仍是纯绿）。**结论：任何"每帧可能不同的颜色"都必须是这个函数的输出之一**，
##   否则会被"状态变了就重写颜色"这条路悄悄抹掉。
func _wanted_visual_color() -> Color:
	var base: Color = PlaceholderVisual.style_for(PlaceholderVisual.CATEGORY_PLANT)["color"]
	# **叶绿素时间：底色变成亮白色**（第 50 轮；业主：*"该植物的底色由常规的
	# 青色变为亮白色。"*）。
	#
	# ⚠ 第 34 轮这里用的是 `PlantTypes.PLANT_FOOD_COLOR`（黄绿色，与奇兵卡同色）；
	#   第 50 轮业主把"植物本体在叶绿素时间里"的颜色改成了**亮白色**，
	#   因此现在用的是 `PlantTypes.PLANT_FOOD_BODY_COLOR`。
	#   换的仍然是**底色那一层**（因此"是否准备好"的调暗、状态染色、前摇渐变
	#   照旧叠在它上面）—— 否则被冻住的豌豆射手在叶绿素时间里会看不出被冻住。
	var ready_color := base if armed else base.darkened(0.55)
	# ⚠ **第 56 轮：叶绿素时间不再改变植物本体的底色**（业主：*"该植物所在格子的背景底色
	#   （通常是青色）变为亮白色。该植物的占位图形和其文本颜色依然保持原本的颜色。"*）。
	#   变白的是**它所在那一格的底色**，由 `gameplay/battle/grid_manager.gd` 画
	#   （那一格被占用时平时是青色，叶绿素时间里改成亮白）。
	#
	#   第 50~55 轮的那一版（把植物本体刷成亮白）按业主要求**保留为注释**，
	#   将来若要恢复"本体变白"，取消下面三行的注释即可。
	#
	# if is_plant_food_active():
	# 	ready_color = PlantTypes.PLANT_FOOD_BODY_COLOR if armed \
	# 		else PlantTypes.PLANT_FOOD_BODY_COLOR.darkened(0.55)
	# 状态染色叠在"是否准备好"之上（寒冷 / 冻结优先显示，否则玩家看不出状态）
	var color := HealthLabels.color_for_condition(conditions, ready_color)
	# 前摇期间：从上面那个颜色**匀速**渐变到黄色（业主第 28 轮的要求）
	if data != null and data.pre_cast_cs > 0 and pre_cast_started:
		return color.lerp(PRE_CAST_TINT_COLOR, pre_cast_progress())
	return color


## **前摇期间的配色**：从"本来那个颜色"**匀速**渐变到黄色（第 28 轮新增）。
##
## 业主：*"我希望冰冻生菜和土豆地雷在引信的这 50 厘秒期间，其植物颜色会由原本的绿色
## 匀速渐变到黄色，来作为视觉提示。"*
##
## 颜色本身由 `_wanted_visual_color()` 统一算（见那里的说明：不能单独写一份，
## 否则会被"状态变了就重写颜色"那条路覆盖）。本函数只负责
## "**前摇期间每一步都把颜色对齐到目标值**"，因为前摇的进度每步都在变，
## 而状态没变时没人会重画。
##
## ⚠ 它必须**在行为模块推进之后**调用（`tick()` 里放在行为循环之后）：
##   前摇计时是被 `pre_cast` 行为推进的，早一步取到的就是上一帧的进度。
func _sync_pre_cast_visual() -> void:
	if _visual == null or data == null:
		return
	if not pre_cast_started or data.pre_cast_cs <= 0:
		return
	var wanted := _wanted_visual_color()
	if _visual.fill_color.is_equal_approx(wanted):
		return
	_visual.fill_color = wanted
	_visual.queue_redraw()


## 前摇走了多少（0 = 刚触发、1 = 前摇结束）。没有前摇 / 没被触发时返回 0。
func pre_cast_progress() -> float:
	if data == null or data.pre_cast_cs <= 0 or not pre_cast_started:
		return 0.0
	if pre_cast_remaining_cs <= 0:
		return 1.0
	return clampf(1.0 - float(pre_cast_remaining_cs) / float(data.pre_cast_cs), 0.0, 1.0)


func _refresh_condition_visual() -> void:
	if _visual == null:
		return
	var signature := EntityCondition.describe(conditions)
	if signature == _last_condition_signature:
		return
	_last_condition_signature = signature
	# **黄油糊脸的面部黄油**（第 49 轮）：条件是"每步可能增减"的，因此与填充色
	# 一起在**同一个去重入口**里同步；植物的"脸"朝上、不偏向任何一边。
	_visual.buttered = EntityCondition.has(conditions, EntityCondition.BUTTERED)
	_visual.butter_face_side = 0.0
	_sync_armed_visual()
	_refresh_health_labels()


## **叶绿素时间里"它所在那一格的底色"要变**（第 56 轮新增）。
##
## 业主：*"该植物所在格子的背景底色（通常是青色）变为亮白色。"*
## 那一格的底色是 `gameplay/battle/grid_manager.gd` 画的（被占用的格子平时是青色），
## 而网格**只认"格子里有没有植物"**，不知道"植物此刻在不在叶绿素时间"。
## 因此由本类在**状态翻转的那一刻**通知它重画（"信号优先于每帧轮询"，见 PROJECT_RULES）。
##
## ⚠ 只在**翻转**时通知：叶绿素时间持续期间剩余时间每步都在变，若每步都通知，
##   就是"每帧轮询"的另一种写法。常态下这里只是一次布尔比较。
func _sync_plant_food_cell_visual() -> void:
	var active := is_plant_food_active()
	if active == _last_plant_food_active:
		return
	_last_plant_food_active = active
	var grid_host = find_grid_host()
	if grid_host != null and grid_host.has_method("queue_redraw"):
		grid_host.queue_redraw()


func _refresh_health_labels() -> void:
	var labels := get_node_or_null("HealthLabels")
	if labels != null:
		labels.queue_redraw()


## **立刻重画本株植物的全部显示**（第 24 轮新增）。
##
## ── 它解决什么问题 ──────────────────────────────────────────
##   业主第 24 轮：*"我发现目前的血量显示功能以及 F9 切换依然不正常工作。植物的血量显示
##   依然只会在血量被刷新时被刷新，而不是每次按 F9 切换显示/隐藏时也刷新。另外，
##   按下 F9 切换显示/隐藏时，植物的名字和倒计时会不总是正确地上移或移回原位。"*
##
##   根因：血条的显隐、以及"名字/倒计时要不要给血条让位"，都是**绘制时现算**的
##   （`_draw()` 里问一次开关，见 `ui/creature_health_label_node.gd` 与
##   `gameplay/placeholder_visual.gd` 的 `name_offset()`）—— 这个设计本身是对的
##   （不可能不同步），但它依赖"**有人请求重画**"。而 `_draw()` 只在 `queue_redraw()`
##   之后才会跑：按 F9 只是翻了一个 bool，**没有任何节点被要求重画**，
##   于是屏幕上的东西一动不动，直到下一次"血量变化 / 倒计时文本变化"顺带重画一次。
##
##   所以这里提供"**外部把答案改掉之后，叫它重画一次**"的入口：
##   `gameplay/battle/battle.gd` 在显示开关变化时遍历场上所有生物调它。
##   植物与僵尸各有一份实现（两者没有共同基类）。
func refresh_display() -> void:
	_refresh_health_labels()
	if _visual != null:
		# 占位图形那侧要重画的是**名字与倒计时**（它们按开关让位，见 `name_offset()`）
		_visual.queue_redraw()


## **受到伤害时闪烁一下**（第 20 轮）。任何"真的挨了一下"的路径都要调它。
##
## 业主："无论伤害显示功能是否开启，它都会短暂地、柔和地闪烁一下。"
## 因此它与 `show_damage_numbers` 完全无关。
func flash_hit() -> void:
	_flash_age_cs = 0
	_apply_flash()


## 推进受击闪烁（由 `tick()` 调用）
func _tick_flash(cs: int) -> void:
	if _flash_age_cs < 0:
		return
	_flash_age_cs += cs
	_apply_flash()


## 把当前闪烁不透明度写进占位图形
func _apply_flash() -> void:
	if _visual == null:
		return
	if HitFlash.is_finished(_flash_age_cs):
		_flash_age_cs = -1
		if _visual.flash_amount != 0.0:
			_visual.flash_amount = 0.0
			_visual.queue_redraw()
		return
	var wanted := HitFlash.alpha_at(_flash_age_cs)
	if is_equal_approx(_visual.flash_amount, wanted):
		return
	_visual.flash_amount = wanted
	_visual.queue_redraw()


## 一次"命中"要给玩家看的东西（伤害数字 / 免疫提示）。
##
## ⚠ 第 20 轮起信号带的是**报告字典**（`core/hit_report.gd`）而不是"伤害数值"：
## 因为"免疫"也要跳一个东西，而它不是数字。
func _report_hit(report: Dictionary) -> void:
	damaged.emit(self, report, damage_number_origin())


## 伤害数字出现的世界坐标。
##
## ── 为什么不能只看"自己这一株"（第 44 轮修的真 bug）──────────────
##   业主：*"植物受到伤害时有时不会正确的显示伤害数字，不知道是不是被遮挡的缘故"*。
##
##   旧写法 = `position + body_offset + (0, −体型高/2 − 4)`，也就是"**自己**图形的上缘
##   再往上 4 像素"（第 28 轮为了南瓜头才带上 `body_offset`）。对绝大多数植物
##   （体型 28×28、居中）没问题，但**外壳植物（南瓜头）**的 `body_size = (28, 8)` +
##   `body_offset = (0, 12)`（贴格子下沿）算出来正好是**格子中心** —— 而这一格的
##   中心被三种文字占着：
##     ① 同格里面那株植物的**名字**（占位图形把名字居中在图形中心）；
##     ② 南瓜头自己的**名字**（居中在它那条短条上）；
##     ③ 这一格的**血条文字**（血条由最先被啃的那一株从 `label_foot_offset_y()`
##        也就是南瓜头的**上缘**往上叠，见 `ui/creature_health_labels.gd`）。
##   实测（离屏渲染探针：1920×1080 / 屏幕 4 倍 / 默认调试视图开着）：
##   外壳挨咬时那条 `-50` 与"豌豆射手"、"3250/4000"、"250/300" 叠成一团，
##   看上去就是"植物挨打时数字没显示出来 / 被挡住了"。
##   ⚠ 僵尸那边没这个毛病：僵尸体型 28×48，数字落在 28 像素以上（格子之外）；
##     普通植物落在 18 像素以上，也都躲得开这一格的文字。
##
##   修法：数字放在**这一格全部图形与全部文字之上** ——
##   取 `min(同格每个植物图形的上缘, 这一格血条那一叠的顶)`，再往上 4 像素。
##   单株普通植物的结果与旧写法**逐像素相同**（格中心 −18），因此不影响既有观感。
func damage_number_origin() -> Vector2:
	var top := _shape_top_y()
	var stack := cell_plant_stack()
	for plant in stack:
		if plant == null or not is_instance_valid(plant) or plant == self:
			continue
		if plant.has_method("_shape_top_y"):
			top = minf(top, plant._shape_top_y())
	var labels_top := _health_stack_top_y(stack)
	return position + Vector2(0.0, minf(top, labels_top) - 4.0)


## **这一株占位图形的上缘**（相对实体中心；负 = 在中心上方）。
##
## 单独抽出来是因为 `damage_number_origin()` 要问**同格每一株**的这个值
## （外壳只占格子下半截，只看自己会把数字算到格子中心去）。
func _shape_top_y() -> float:
	return body_offset().y - box_size().y * 0.5


## **这一格里"当前/上限"那一叠文字的顶**（相对实体中心）。
##
## 排版规则在 `ui/creature_health_labels.gd`（唯一实现）：基线 = 脚部，
## 每行从基线往上排。这里只**读它的常量**算同一件事，不另写一套排版：
##   * 行数 = 这一格有几株活着的、有数据的植物（> 1 时由最先被啃的那一株一次画完，
##     与 `health_label_entries()` 的判据一致）；
##   * 每行占位 ≈ `NAME_LIFT_WHEN_HEALTH_VISIBLE` —— 那个常量就是从
##     "每行 `font.get_height(4) + 1` + 一点空隙"推出来的（见它的注释），
##     用它偏保守（算出来的顶比实际略高），正是我们要的方向。
func _health_stack_top_y(stack: Array) -> float:
	var entries := 1
	var foot := label_foot_offset_y()
	if stack.size() > 1:
		entries = 0
		for plant in stack:
			if plant != null and is_instance_valid(plant) and plant.data != null:
				entries += 1
		entries = maxi(1, entries)
		var first = stack[0]
		if first != null and is_instance_valid(first) \
				and first.has_method("label_foot_offset_y"):
			# 同格多株时血条由**最先被啃的那一株**统一画（见 health_label_entries()）
			foot = first.label_foot_offset_y()
	return foot - HealthLabels.BOTTOM_GAP \
		- HealthLabels.NAME_LIFT_WHEN_HEALTH_VISIBLE * float(entries)


## 生命值文字要用的数据（`ui/creature_health_label_node.gd` 读它）。
##
## ── 同一格多株时怎么显示（第 28 轮）──────────────────────────
##   业主：*"由于南瓜头会挡住正常的植物的血量显示，所以当同一格有多个植物且血量显示
##   功能开启时，按照和僵尸显示防具血量类似的方式那样去显示多个植物的血量，按照植物
##   被啃食的顺序，外壳植物的血量是纯蓝色描边，底座植物的血量是暗黄色描边，而浮空植物
##   的血量是灰青色描边。"*
##
##   实现方式与僵尸的血条**同构**：僵尸是"一个节点画出 护甲行 + 本体行"，
##   植物这边则是"**由最先被啃的那一株**（`PlantLayers.BITE_ORDER` 的第一个）
##   把整格的植物按啃食顺序一次画完"，其余同格植物返回空数组。
##
##   为什么必须这样分工：血条的排版是"从一个基线往上叠"，如果每株各画各的，
##   南瓜头的基线与里面那株的基线不同（一个在格子下沿、一个在格子中心下方），
##   整叠文字就会错位。只让一株画，基线、行距、顺序就都只有一份。
func health_label_entries() -> Array:
	var stack := cell_plant_stack()
	if stack.size() <= 1:
		return health_entry_rows()
	if stack[0] != self:
		# 同格多株：由最先被啃的那一株统一画（它自己也在 stack 里）
		return []
	var entries: Array = []
	for plant in stack:
		if not is_instance_valid(plant) or plant.data == null:
			continue
		# 第 50 轮：每一株都可能是"本体 + 护甲"两行（坚果墙 / 高坚果被喂过叶绿素）
		entries.append_array(plant.health_entry_rows())
	return entries


## **这一株要画的血条行**（第 50 轮抽出；护甲在前、本体在后 —— 与僵尸同一口径）。
##
## 僵尸那边（`Zombie.health_label_entries()`）的顺序就是"先防具、后本体"，
## 这里照抄，于是"一株带护甲的坚果墙"看起来与"一只带头盔的僵尸"是同一套表达。
func health_entry_rows() -> Array:
	var entries: Array = []
	if armor != null and armor.is_alive():
		entries.append({
			"text": armor.health_text(),
			"outline": HealthLabels.ARMOR_OUTLINE_COLOR,
		})
	entries.append({
		"text": "%d/%d" % [health, max_health],
		"outline": PlantLayers.health_outline_color(data.plant_layer)
			if data != null else HealthLabels.BODY_OUTLINE_COLOR,
	})
	return entries


## **同一格里全部活着的植物**，按"僵尸先啃谁"排好序（第 28 轮）。
##
## 找不到网格宿主（无头单测里的替身植物）时只有自己一个。
func cell_plant_stack() -> Array:
	var result: Array = [self]
	var grid_host = find_grid_host()
	if grid_host == null or cell.x < 0 or not grid_host.has_method("occupants"):
		return result
	var plants: Array = []
	for occupant in grid_host.occupants(cell.x, cell.y):
		if occupant == null or not is_instance_valid(occupant):
			continue
		if not occupant.has_method("health_label_entries"):
			continue          # 不是植物（将来的其它占位物）就不算
		if occupant.has_method("is_alive") and not occupant.is_alive():
			continue
		plants.append(occupant)
	if plants.is_empty():
		return result
	return PlantLayers.sort_by_bite_priority(plants)


## 碰撞箱（`ui/creature_health_label_node.gd` 用它算"脚部"）
func box_size() -> Vector2:
	return data.box_size() if data != null else Vector2.ZERO


## **占位图形相对格中心的偏移**（第 28 轮；南瓜头那种"只占格子下半截"的植物用它）。
## 没有数据时返回零向量。
func body_offset() -> Vector2:
	return data.body_offset if data != null else Vector2.ZERO


## **血条基线的竖直位置**（相对实体中心，正数 = 在中心下方）。
##
## = 碰撞箱下缘 + 占位图形的偏移。抽成一个函数是因为血条那一侧只拿得到
## `box_size()`，而南瓜头的"脚"在格子下沿、不在格子中心 —— 少了偏移量，
## 它的血条会画在图形中间（第 28 轮）。
##
## ── 还有一种情形要处理：形状只占格子的**下半截**（第 28 轮实测）──────
##   南瓜头是"贴在格子下沿的 28×8 短条"，而血条是**从基线往上**排的
##   （见 `ui/creature_health_labels.gd`）。如果基线取它自己的下缘（+16），
##   两行文字会**正好压在那条短条上** —— 实测截图里"南瓜头"三个字与两行血量
##   叠在一起，正是业主想避免的"被挡住"。
##   因此规则是：**形状的上缘落在格子中心以下时，基线取那个上缘**
##   （文字整体退到形状之上）。普通植物（居中、上缘在 -14）不受影响，
##   行为与第 27 轮逐字一致。
func label_foot_offset_y() -> float:
	var half := box_size().y * 0.5
	var offset := body_offset().y
	var top_edge := offset - half
	if top_edge > 0.0:
		return top_edge
	return offset + half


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


## **被融合时的退场**（第 45 轮；设计文档 5.1 第 3 条）。
##
## ── 与 `_die()` 的边界（这一段就是本轮最需要写清的"为什么"）──────
##   业主第 45 轮：*"将B立即变形成为另一种植物C（B的类似于土豆地雷、冰冻生菜这种的
##   死亡效果不会触发）"*。因此**这不是死亡**：
##     · **不发 `died`**（格位由种植管理器在 `_transform_plant()` 里手工摘除，
##       与 `_die()` 分工相同：本文件不持有网格）；
##     · **不结算亡语**（不走 `_trigger_deathrattle()`）；
##     · 不碰 `deathrattle_done` / `removed_by_shovel` / `health` 这些"死亡路径"
##       的标记 —— 于是自测可以断言"B 的 `deathrattle_done` 仍是 false、
##       `is_alive()` 仍是 true"，它只是**从场上消失**了。
##
##   与 `_die()` 一样用 `queue_free()`（本帧末释放），因此同一帧内
##   `is_instance_valid()` 仍为 true —— 这正是"它没有被当成死亡处理"的可见证据。
func leave_scene_as_fusion_material() -> void:
	queue_free()


## 结算亡语（`PlantData.on_death_effects`）。返回结算结果（供自测使用）。
##
## **第 18 轮新增一条门槛**：`deathrattle_requires_ready` 为真的植物，
## **没准备好时死亡就不会爆炸**（业主对土豆地雷的规定：
## *"土豆地雷在没有准备好的情况下死亡时不会爆炸"*）。
## 缺省 false 时与第 17 轮一致 —— 亡语对任何死因、任何时刻都生效。
##
## ⚠ **第 32 轮多了一条豁免**：被铲子铲掉（`removed_by_shovel`）时，
##   除非数据把 `deathrattle_on_removed` 显式设为 true，否则**不结算亡语**（业主裁决）。
func _trigger_deathrattle() -> Array:
	if data == null or not data.has_on_death_effects():
		return []
	if data.deathrattle_requires_ready and not armed:
		return []
	if removed_by_shovel and not data.deathrattle_on_removed:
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
		# ⚠ **能当场 `add_child` 就当场加，否则攒着、入树那一刻立刻挂上**（第 34 轮改）。
		#
		# ── 原来的写法与它的问题 ────────────────────────────────
		#   第 16 轮一律用 `add_child.call_deferred(behavior)`，理由是
		#   "`setup()` 在调用方 `add_child(植物)` **之前**被调，此时植物还没进场景树"。
		#   那个理由对**首次装配**成立（`Planting.plant()` 正是这个顺序）。
		#
		#   但行为模块在 `tick()` 里是靠 `get_parent()` 找到植物的
		#   （见 `projectile_attack.gd` 的 `_ensure_plant()`）—— 而延迟添加意味着
		#   **第一个物理步里 `get_parent()` 还是 null**，于是那一步行为整个不生效。
		#   对豌豆射手只是"晚 1 厘秒开火"，但第 34 轮的 `fuse_on_plant`
		#   （樱桃炸弹种下即点燃引信）正是**靠第一次 tick 做事**的：
		#   自测当场抓到"种下之后引信没点着"。
		#
		#   现在：植物已经在树里就直接加；还没入树（`setup()` 早于 `add_child()`）
		#   就先攒进 `_pending_behaviors`，等 `NOTIFICATION_ENTER_TREE` 一到就挂上
		#   —— 那发生在同一帧、**早于**任何 tick，因此两种顺序都"第一步就生效"。
		if is_inside_tree():
			add_child(behavior)
		else:
			_pending_behaviors.append(behavior)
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


## 战斗场景里的 Planting（第 50 轮新增：土豆地雷的叶绿素效果要
## "这一格能不能种"/"在某格生成一株植物"，而这两件事只有种植管理器知道）。
func find_planting():
	return BattleScene.find_owner(self, "planting")


## **自己所在格的中心**（世界坐标；找不到网格时退回自己的位置）。
##
## 爆炸的中心、投掷的落点、行爆炸的平移都要用到它 —— 抽成一个函数，
## 免得每个叶绿素效果各写一遍 "grid.cell_center(cell.x, cell.y)" 与兜底。
func cell_center() -> Vector2:
	var grid_host = find_grid_host()
	if grid_host == null:
		return position
	return grid_host.grid.cell_center(cell.x, cell.y)


## 当前场景是不是战斗场景（判据见 `gameplay/battle_scene.gd`）
func find_battle():
	return BattleScene.find_battle(self)


## 僵尸当前在哪一格（用身体中心换算）。
func zombie_cell(zombie) -> Vector2i:
	var grid_host = find_grid_host()
	if grid_host == null:
		return Vector2i(-1, -1)
	return grid_host.grid.world_to_cell(zombie.position)
