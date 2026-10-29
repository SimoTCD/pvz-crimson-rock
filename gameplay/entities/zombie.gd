extends Node2D

## 僵尸实体（路线图 D1 + D2；第 17 轮补上**防具**与**状态显示**）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 记住自己用的是哪份 `ZombieData`、在哪一行、当前 x 坐标；
##   2. **沿所在行向左移动**（速度 = `move_speed_px_per_cs` × 状态倍率 × 厘秒数）；
##   3. **啃食**正前方的植物：停下、按啃食间隔反复造成 `eat_damage`（默认穿刺伤害）；
##   4. 持有生命值，用 `core/damage.gd` 结算受到的伤害（3.1 / 3.3）；
##   5. 持有**状态表**（寒冷 / 冻结，规则见 `core/entity_condition.gd`）；
##   6. 持有**防具实例**（第 17 轮）：每件防具各自独立生命值，先扣防具再扣本体；
##   7. 走到**小推车区域的中线**时判定失败（7.2 / 13 节；第 32 轮改判据，见
##      `_check_house_edge()`）。
##
## ── 第 17 轮的三处改动 ──────────────────────────────────────
##   a. **每次受到伤害后**把"受的是什么类型的伤害"告诉状态系统，
##      由状态自己决定要不要解除（"受到火焰伤害时解除寒冷/冻结"落在这里，
##      而不是在 `core/damage.gd` 里写"火焰很特别"）。
##   b. **防具**从"只是数据字段"变成**实例**（`_ArmorInstance`）：有独立血量、
##      先于本体承伤、被打爆后永久丢失（3.6）。首批只做"头盔类、挡所有方向"，
##      但实例上已经保留了 `slot` / `guard_direction` 两个字段的位置，
##      将来做手持防具与方向判定时不必重构。
##   c. **生命值文字**（`ui/creature_health_labels.gd`）：本体一行（黑色外描边）、
##      每件未损毁的防具各一行（**纯蓝外描边**、在本体上方）。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   - 不认识植物**数据**与 UI 布局；它只跟"格位上的一个能 `take_damage()` 的节点"打交道；
##   - 不生成自己（生成由 `gameplay/battle/zombie_manager.gd` 负责）；
##   - 不做"攻击方向"判定（3.5 的手持防具需要它，见上面 b 的说明）。
##
## ── 表现层 ──────────────────────────────────────────────────
##   一个 `gameplay/placeholder_visual.gd` 占位图形（12.6），尺寸取自 `data.box_size()`。
##   真实美术接入时只换这一个子节点（G1）。
##
## ── 碰撞箱与"当前 x 坐标"的关系 ─────────────────────────────
##   `position` 是僵尸的**中心**。`_x` 也存中心 x，因为"向左走"是中心在走。
##   判定"啃到哪一格"用的是**前缘（左边缘）**：前缘进到某个格子才啃得到那格的植物。
##
## ── 关于 `configure_after_add()`（一处必须写清的坑）─────────
##   Godot 里 `add_child()` 会**立刻**触发 `_ready()`，而初始 x 只能由管理器按
##   "网格右边缘"算出来，管理器在 `add_child()` 之前拿不到 `position`。因此僵尸
##   提供两个入口：`setup()` 在 `add_child()` **之前**、`configure_after_add()` 在**之后**。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
## 全局常量（第 31 轮：小推车通道宽度要用它算"房屋边缘"）
const GameConstants = preload("res://core/game_constants.gd")
const Damage = preload("res://core/damage.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const EntityCondition = preload("res://core/entity_condition.gd")
const HealthLabels = preload("res://ui/creature_health_labels.gd")
## 生命值文字的绘制节点（见文件末尾的说明：它单独一个节点，因为真实美术
## 接入后占位图形会被替换掉，而生命值文字要保留）
const HealthLabelNode = preload("res://ui/creature_health_label_node.gd")
## 一次命中要显示什么（伤害数字 / 免疫提示），见第 20 轮
const HitReport = preload("res://core/hit_report.gd")
## 受击闪烁的计时规则（第 20 轮）
const HitFlash = preload("res://ui/hit_flash.gd")
## 植物分层的唯一清单（第 27 轮）：同一格有多株时"先啃谁"（外壳 > 悬浮 > 主要 > 底座）
const PlantLayers = preload("res://core/plant_layers.gd")
## 防具的分类 / 防护方向的清单（第 28 轮起是字符串记号，见 `ArmorInstance`）
const ArmorData = preload("res://core/data/armor_data.gd")
## **击退账本**（第 47 轮）：本实体只负责"记进账本"与"每步把位移加到自己身上"，
## 叠加 / 均速 / 精确余额等规则全部在 `core/knockback.gd` 里。
const Knockback = preload("res://core/knockback.gd")

## 死亡（参数是自己）。管理器收到后从列表里移除。
signal died(zombie)

## 啃食了一口植物（参数：僵尸、被啃的植物节点）。供调试读数与将来的音效用。
signal ate(zombie, plant)

## 走到了草坪最左侧（参数：自己）。管理器收到后先问小推车，再判定失败。
##
## 这就是 7.2 / 13 节要求的"**僵尸触发最左侧 → 先询问小推车是否处理 → 再判定失败**"
## 的接入点：僵尸只负责"报告我过线了"，做什么决定由管理器（战斗流程）来做。
signal reached_left_edge(zombie)

## **前缘越过了小推车区域的**中线** -> 真正进家 -> 判负**（第 31 轮新增，第 32 轮改判据）。
##
## ⚠ 与 `reached_left_edge` 的区别见 `_check_left_edge()` 的说明：
##   前者是"走进小推车区域"（什么都不做，小推车区可通行），本信号才是"进家"。
##   判据本身（"整个身体都走过小推车区的一半"）见 `_check_house_edge()`。
signal reached_house(zombie)

## 一件防具被打爆（参数：僵尸、防具实例）。3.6：被打爆后**永久丢失**。
signal armor_destroyed(zombie, armor_instance)

## 受到伤害（参数：僵尸、结算后的伤害、伤害类型、世界坐标）。
## 第 17 轮的伤害数字显示用它——**用信号而不是直接调用 UI**，
## 这样"僵尸"不必知道"伤害数字存在"（UI 可以由任何人接上，也可以没人接）。
signal damaged(zombie, report: Dictionary, world_pos: Vector2)

## **携带叶绿素的僵尸死亡了**（参数：僵尸、掉出来的叶绿素个数）。
##
## 第 29 轮业主的规格：*"携带着 plant food 的僵尸在死亡后会直接使玩家的
## plant food 数量增加 1"*。一只僵尸最多带一个，因此参数恒为 1
## （保留参数位是为了将来万一要做"大僵尸带两个"时不必改信号签名）。
signal plant_food_dropped(zombie, amount: int)

## 叶绿素闪光的**完整周期**（厘秒）：亮起 + 暗下算一个周期。
##
## 业主：*"携带着 plant food 的僵尸的全身会周期性地柔和地渐变闪烁明显的黄绿色闪光"*。
## 取 100 厘秒 = 1 秒一个来回：既不会快得像故障灯，也不会慢到让人以为它一直亮着。
const PLANT_FOOD_GLOW_PERIOD_CS := 100
## 闪光**最亮**时的不透明度
const PLANT_FOOD_GLOW_PEAK := 1.0
## 闪光**最暗**时的不透明度。
##
## ⚠ 不取 0：业主的措辞是"柔和地渐变闪烁"（一直看得见、只是明暗呼吸），
##   取 0 会变成"一会儿有、一会儿没有"，那是闪烁而不是呼吸。
const PLANT_FOOD_GLOW_FLOOR := 0.35


## **防具实例**（第 17 轮）——一件防具在某个僵尸身上的运行时状态。
##
## 为什么是"实例"而不是直接读 `ZombieData.armors` 里的资源：防具**有独立生命值**，
## 而资源是所有同类僵尸**共享**的（改一处就改了全部）。因此生成僵尸时按
## 资源里的数值建一份实例，血量记在实例上。
##
## ⚠ 3.6 已确认：**一个敌人可携带多件防具**（列表结构），因此本类是列表的元素；
##   首批只实现"先打头盔"（`gameplay/battle/zombie.gd` 的 `take_damage`），
##   但 `slot` 与 `guard_direction` 已经带在实例上，将来加手持防具与方向判定
##   只需要改承伤的选择逻辑，不必动数据结构。
class ArmorInstance:
	extends RefCounted
	## 对应的防具数据（ArmorData）
	var data: Resource = null
	var health: int = 0
	var max_health: int = 0
	## 防具分类（`ArmorData.SLOT_*`：`helmet` / `shield` / `special`；第 28 轮起是字符串）
	var slot: StringName = ArmorData.SLOT_HELMET
	## 防护方向（`ArmorData.GUARD_*`：`none` / `front` / `back` / `top` / `all`）
	var guard_direction: StringName = ArmorData.GUARD_ALL
	## **是否独立于僵尸**（第 43 轮）——生成时就已解析成布尔值
	## （`ArmorData.resolve_independent()`）。独立防具独自承受本次伤害，
	## 足以摧毁它的溢出**不会**转移给本体。见 `Zombie.take_damage()`。
	var independent: bool = false
	## **是否有磁性**（第 43 轮）——纯数据字段，玩法上还没有读取方（磁性植物的
	## 吸附规则尚未实现），先随实例带上，避免将来再做一遍数据迁移。
	var magnetic: bool = false

	func is_alive() -> bool:
		return health > 0

	## 这一件防具是不是独立的（读取入口，见上面 `independent`）
	func is_independent() -> bool:
		return independent

	## 血条文字。业主指定的格式与本体生命值一致：`当前/上限`。
	func health_text() -> String:
		return "%d/%d" % [health, max_health]


## 这一株僵尸用的数据（ZombieData）
var data: Resource = null
## 所在行（地格坐标的 y，见 1.1.1）。僵尸整行只走这一行。
var row: int = -1

## ── 朝向（第 34 轮新增）─────────────────────────────────────
## 业主第 34 轮的原话（这是本节三条规则的唯一依据）：
##   *"僵尸的防具的防御方向中的（固定为）左和（固定为）右应当改为前和后。
##   前和后相对于僵尸的朝向的影响。僵尸的朝向默认为左。僵尸的行走方向就是僵尸的朝向，
##   僵尸的移动速度也默认作用于和僵尸的朝向相同的方向。一个朝向左的僵尸会向左移动，
##   其「防御前方」的防具会防御从这个僵尸的左边发射而来的平射子弹。"*
##
## 因此朝向**同时**决定两件事：
##   1. **往哪走**（`_tick_behavior()` 里 `_x += 朝向 × 步长`）；
##   2. **"前 / 后"是哪一边**（`front_x()` / `back_x()`，以及防具的 `covers()`）。
##
## ⚠ 目前**所有僵尸都朝左**（僵尸从右边出场、往左走），因此这一整节在
##   现有数据上是恒等变换 —— 但"前 / 后"的语义从此有了明确的落点，
##   将来做"朝右走的僵尸"（例如被魅惑的僵尸）时只改这一个字段。
const FACING_LEFT := -1
const FACING_RIGHT := 1

## 朝向（缺省 = 左，业主："僵尸的朝向默认为左"）
var facing: int = FACING_LEFT

var health: int = 0
var max_health: int = 0

## 状态表（`core/entity_condition.gd`）：状态 -> 剩余厘秒。
## 注意"不在表里"就等于"不处于该状态"（到期的状态会被删掉，而不是留 0）。
var conditions: Dictionary = EntityCondition.new_conditions()

## **击退账本**（第 47 轮新增）。业主："击退效果可以叠加。击退需要指定方向
## （必须显式指定）、击退的耗时（不显式设定那就默认为 0 毫秒）、击退的距离
## （不显式设置那就默认为 0 个世界像素）。"
##
## ── 为什么是"账本"而不是两个字段（速度 / 剩余时间）────────────
##   账本里可以同时存在多条击退，`tick()` 返回它们之和 —— 于是"两发竹笋火箭弹
##   几乎同时打中同一只僵尸" = 8 + 8 = 16 像素，而不是后者覆盖前者。
##   规则与"谁来移动"的划分见 `core/knockback.gd` 的文件头。
##
## ── 本实体只做两件事 ────────────────────────────────────────
##   1. `apply_knockback()`：外部力量（爆炸结算 `Knockback.apply()`）的唯一入口；
##   2. `advance()`：每步把账本走出来的位移**加到坐标上**。
##   冻结 / 不能行动**不影响**位移 —— 击退是**外力**，不是"行动"。
var knockback = Knockback.new()

## **防具实例列表**（顺序 = 数据里的顺序，靠前的先承伤）。
## 首批只有一件头盔，所以"第一个活着的防具承伤"就等价于"先打头盔"。
var armors: Array = []

## 已经过线的僵尸不再移动、不再重复发信号（但还站着，直到被打死或被清场）
var crossed_left_edge: bool = false

## 前缘是否已经越过房屋边缘（第 31 轮）。越过之后停下不再前进。
var crossed_house_edge: bool = false

## **它是不是"成功入侵房屋"的那一只**（第 32 轮新增）。
##
## 业主：*"游戏要告诉玩家是哪个僵尸成功走到了房屋跟前（这个涉及到之后的动画演出效果）"* ——
## 因此判负那一刻会给它打上这个标记，占位图形据此画一圈醒目的红框
## （见 `gameplay/placeholder_visual.gd` 的 `house_intruder`），
## 于是"是哪一只"在屏幕上、在信号里、在战斗层的 `house_intruder` 字段里都拿得到。
var house_intruder: bool = false

## **这只僵尸是否携带叶绿素**（第 29 轮）。
##
## 由波次系统在生成那一刻随机指定（业主："这波的随机 X 个僵尸（而不是固定的某几个）"），
## 因此它是**实例**属性而不是 `ZombieData` 的属性（同一波里两只普通僵尸可能一只带、一只不带）。
## 一只僵尸**最多带一个**，所以是布尔值而不是计数。
var carries_plant_food: bool = false

## 闪光已经走了多少厘秒（只有携带者才推进）
var _plant_food_glow_cs: int = 0

var _x: float = 0.0
## 当前正在啃的植物（null = 没在啃，正常前进）
var _target = null
## **上一个啃食目标**所在的那一格（第 27 轮）。
##
## 用途只有一个："**换目标时要不要重新等第一口**"（见 `_switch_target()`）——
## 业主第 27 轮：*"每次换目标都会重新等一次 first_attack_delay_cycles，
## 但前提是目标不位于同一个格子里。"*
## 因此光比较"目标对象是不是同一个"不够（同一格里的两株植物是两个对象），
## 还要记住"上次那株站在哪一格"。
var _bite_cell := Vector2i.ZERO
## 上面那个格子是否有效（还没啃过任何东西时为 false）
var _has_bite_cell: bool = false
## 距离下次啃食还有多少厘秒（**按攻击间隔累计**，见 `_eat()`）
var _eat_timer_cs: int = 0
var _visual = null
## 受击闪烁已经过去多少厘秒；**-1 表示当前没有在闪**（第 20 轮）
var _flash_age_cs: int = -1
## 上一次记录的状态组合（只在变化时刷新占位图形的颜色）
var _last_condition_signature: String = ""


# ---------------------------------------------------------------------------
# 第 43 轮新增的两个运行时状态机（滑板跳跃 / 报纸的三种模式）
# ---------------------------------------------------------------------------

## ── 滑板跳跃状态机（业主第 43 轮对滑板小鬼的规格）─────────────
##
## 四个状态（见文件下方 `is_airborne()` 与 `_tick_skate()` 的完整说明）：
##   NONE    没带滑板 / 滑板已经用掉 -> 普通步行（速度 = move_speed_px_per_cs）
##   RIDING  骑行中：速度 = `skateboard_speed_px_per_cs`，每步检查要不要起跳
##   JUMPING 跳跃中：100 厘秒走完 36 像素，**无视平射子弹**，不啃食
##   RECOVERY 跳跃后恢复：200 厘秒原地不动、不啃食（照常挨打）
##
## ⚠ "还有没有滑板"是**实例的运行时状态**，不回写 `ZombieData.has_skateboard`
##   （数据资源被所有同类僵尸共享，运行时改它 = 改全部）。
const SKATE_NONE := 0
const SKATE_RIDING := 1
const SKATE_JUMPING := 2
const SKATE_RECOVERY := 3

## 当前处于哪个滑板状态（`setup()` 按 `data.has_skateboard` 初始化）
var _skate_state: int = SKATE_NONE
## 当前状态已经走了多少厘秒（跳跃与恢复都用它倒数）
var _skate_elapsed_cs: int = 0

## ── 报纸的三种模式（业主第 43 轮对报纸僵尸的规格）─────────────
##
##   NORMAL    出场即此模式：手持报纸、按 `.tres` 里的 move / eat 数值行动
##   CONFUSED  报纸被打掉后 200 厘秒：**不移动、不攻击**
##   ANGRY     confused 结束后：按 `rage_*` 三个数值行动
##
## ⚠ 这是**僵尸自己的行为模式**，不是 `EntityCondition` 的状态（理由见
##   `core/data/zombie_data.gd` 报纸那一节的说明）。
const RAGE_NORMAL := 0
const RAGE_CONFUSED := 1
const RAGE_ANGRY := 2

var _rage_mode: int = RAGE_NORMAL
## confused 还剩多少厘秒（只有"能行动"时才倒数，于是冻结会连它一起冻住）
var _confused_left_cs: int = 0

# ── 火炭（第 58 轮新增：烧烤僵尸的核心运行时状态）──────────────────
#
# ⚠ **只有 `data.has_braised_coal` 的僵尸才读这两个字段**；其余僵尸恒为
#   "没火炭"，`_tick_behavior()` 里那条分支永远进不去。
#
# 业主要求：*"一旦烧烤僵尸受到任何 cold damage，或者进入 chilled 或 frozen 状态，
# 他的火炭就会被熄灭，火炭熄灭后不会自行复燃……对他造成 fire damage 会使其火炭复燃"*
#
# 于是"火炭亮着"这件事有**三个**入口与**两个**出口，缺一不可：
#   亮：① 出场（`setup()`）；② 受到 `fire` 伤害（`take_damage()` 里复燃）；
#   灭：① 受到任何 `cold` 伤害；② 进入 `chilled` / `frozen` 状态。
# ⚠ "不会自行复燃"= 除了 `fire` 伤害**没有任何**路径会把它点亮 ——
#   因此本文件里**没有**"倒计时结束后自动复燃"那种写法。
var _coal_lit: bool = false
## 火炭攻击的累计时间（与 `_eat_timer_cs` **刻意分开**：
##   火炭熄灭之后 `_eat_timer_cs` 才开始跑，两个计时器不共享）
var _coal_timer_cs: int = 0

## 上一次 `take_damage()` 是否被某件**独立防具**吸收（每次结算开头清零）。
## 唯一读取方是冰豌豆的"不给寒冷"规则，见 `hit_absorbed_by_independent_armor()`。
var _last_hit_absorbed_by_independent_armor: bool = false


## 在 `add_child()` **之前**调用：只记数据与行。
func setup(zombie_data: Resource, row_index: int) -> void:
	data = zombie_data
	row = row_index
	max_health = data.health if data != null else 0
	health = max_health
	conditions = EntityCondition.new_conditions()
	# 第 47 轮：新生成 / 重新初始化的僵尸不带上一轮的击退残留
	knockback.clear()
	# 第 43 轮：两个运行时状态机各自回到起点
	_skate_state = SKATE_RIDING if (data != null and data.has_skateboard) else SKATE_NONE
	_skate_elapsed_cs = 0
	_rage_mode = RAGE_NORMAL
	_confused_left_cs = 0
	# 第 58 轮：火炭**出场时是亮的**（业主："初始时用铁钳拿着烧红的火炭"）
	_coal_lit = data != null and bool(data.has_braised_coal)
	_coal_timer_cs = 0
	_last_hit_absorbed_by_independent_armor = false
	# 报纸被打掉这件事由自己的 `armor_destroyed` 信号驱动（防具在承伤时发它）
	if not armor_destroyed.is_connected(_on_armor_destroyed):
		armor_destroyed.connect(_on_armor_destroyed)
	_build_armors()
	_build_visual()


## 在 `add_child()` **之后**调用：确定初始 x。
func configure_after_add(x: float, row_index: int) -> void:
	row = row_index
	_x = x
	position = Vector2(x, position.y)


## **随草坪一起平移**（第 19 轮）。
##
## 由 `ZombieManager.reflow_to_layout()` 调用（它监听网格的 `layout_changed`）。
##
## ⚠ 为什么必须有这个函数：僵尸的坐标是**绝对像素**，而它的 x 是自己一路走出来的
##   （`_x -= step`），**不**像植物那样每次都能从格位重算。
##   因此基准分辨率 / 放大倍数一变、草坪原点一挪，僵尸就会**留在旧坐标**上
##   —— 症状就是业主报的"页面缩放倍率调整时僵尸的位置会错位"。
##
## 传**位移量**而不是"新坐标"：草坪是刚性平移，僵尸只需平移同样的量，
## 这样"走了多远"这件事不受布局变化影响（见管理器里的说明）。
func translate_with_lawn(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	_x += delta.x
	position = Vector2(_x, position.y + delta.y)
	_refresh_health_labels()


func is_alive() -> bool:
	return health > 0


## **投手算提前量时该用的水平速度**（px/厘秒，**带符号**：向左为负）。
##
## ── 业主第 24 轮给的原版规则（这条函数的唯一依据）─────────────
##   *"如果僵尸被寒冰菇冻结或者被黄油定身，计算时去掉「速度参数」部分。
##   如果僵尸只是被减速或者在啃食，计算方法不变。"*
##
##   翻成本工程的三条：
##     - **完全动不了**（冻结、将来的定身/黄油）-> 0，就当它不会走
##     - **寒冷（只是被减速）** -> **仍然用原速**，不是 ×0.5
##     - **正在啃食（原地不动）** -> **仍然用原速**
##
##   "寒冷照样按原速预判"看起来不准（预判会比它实际走得更远），但那**正是原版**，
##   而且误差有界：普通僵尸 0.068 px/厘秒 × 一次投掷 120 厘秒 ≈ 8 像素，
##   远小于僵尸 18 像素的身宽，所以照样打得到 —— 这也是"原版预判为什么能容忍"的原因。
##
##   ⚠ 因此本函数**不等于** `-速度 × move_speed_multiplier()`（第 23 轮的写法）。
##     那个写法在寒冷时给 ×0.5、在冻结时给 0，与"减速了也照样按原速算"冲突。
##     判据改成"**是不是完全动不了**"（倍率为 0），于是将来加任何"定身"类状态
##     都自动落进第一条，不必回来改这里。
func lead_speed_px_per_cs() -> float:
	if data == null:
		return 0.0
	if EntityCondition.move_speed_multiplier(conditions) <= 0.0:
		return 0.0
	# 第 43 轮：跳跃期间按"跳跃的平均速度"预判（那是最接近它落点的线性近似）；
	# 收势期间原地不动 -> 0。两者都与 `_current_base_move_speed()` 的 0 不同，
	# 因此必须先分出来。
	if _skate_state == SKATE_JUMPING:
		var duration := _skateboard_jump_duration_cs()
		return float(facing) * (_skateboard_jump_distance_px() / float(duration))
	if _skate_state == SKATE_RECOVERY:
		return 0.0
	# 第 34 轮起用**朝向**决定符号（朝左 -> 负；朝右 -> 正）。朝左时与第 16~33 轮的
	# `-move_speed_px_per_cs` 逐字一致。
	return float(facing) * _current_base_move_speed()


func health_ratio() -> float:
	if max_health <= 0:
		return 0.0
	return clampf(float(health) / float(max_health), 0.0, 1.0)


## **只有本体**的当前生命值（**不含任何防具**）（第 66 轮新增）。
##
## ── 它是给谁用的（唯一用途）──────────────────────────────────
##   波次推进的**条件加速（hurry）判据**（8.2.2）：业主第 66 轮新增了一个
##   关卡级开关，决定防具的生命值**是否计入**这个判据。
##   缺省**不计入** —— 那时分子与分母都只算本体，就用本函数。
##
## ⚠ 与 `total_health()` 的区别：那一个是"本体 + **还活着的**防具"，
##   本函数**只有本体**。本体与每件防具**各自独立结算**（3.1）。
## ⚠ 与 `health` 的区别：本函数**就是** `health` 的语义化包装 ——
##   有了它，调用方不必知道"本体血量存在哪个字段里"。
func body_health() -> int:
	return health


## **本体 + 还活着的防具**的当前生命值之和（第 29 轮新增）。
##
## ── 它是给谁用的（唯一用途）──────────────────────────────────
##   波次推进的**条件 1**（8.2）：本波直接生成的敌人的"本体生命值 + 防具生命值之和"
##   降到"初始值 × 难度系数"或更低时就提前进入下一波。
##   业主第 29 轮的措辞是"所有敌人的生命值及其防具的生命值之和"，
##   因此这里把**每件还活着的防具的当前耐久**都算进去。
##
## ⚠ 第 66 轮起**只在关卡开关打开时**才用它（缺省是**不计入**防具）——
##   见 `body_health()` 与 `LevelData.count_armor_health_in_hurry`。
##
## ⚠ 与 `health` 的区别：`health` **只是本体**（3.1：本体与每件防具各自独立结算）。
##   把它们混起来会得出"路障僵尸只有 200 血"这种错数（正确是 200 + 300 = 500，
##   见 8.3 的已确认举例）。
##
## ⚠ 打爆的防具**不再计入**（`is_alive()` 为 false 的防具已经永久丢失，3.6）。
func total_health() -> int:
	var total := health
	for armor in armors:
		if armor.is_alive():
			total += armor.health
	return total


## 当前中心 x
func x() -> float:
	return _x


## 碰撞箱（占位图形尺寸也用它）。僵尸的尺寸来自数据（体型枚举或覆写）。
func box_size() -> Vector2:
	if data == null:
		return Vector2.ZERO
	return data.box_size()


## **前缘**（朝着它行走方向的那一条边）的 x。
##
## ⚠ 第 34 轮起"前 / 后"由**朝向**决定（见 `facing`）：朝左时前缘 = 左边缘，
##   与第 16~33 轮逐字一致（那时写的是 `_x - 半宽`）。
func front_x() -> float:
	return _x + float(facing) * box_size().x * 0.5


## **后缘**（背着它行走方向的那一条边）的 x。
##
## 第 32 轮引入它时是为了判"**整个身体**有没有走过某条线"（房屋判据），
## 第 34 轮起同样跟着朝向走：朝左时后缘 = 右边缘。
func back_x() -> float:
	return _x - float(facing) * box_size().x * 0.5


## 朝向的**单位向量**（防具的"前 / 后"判定要用它，见 `core/data/armor_data.gd`）
func facing_vector() -> Vector2:
	return Vector2(float(facing), 0.0)


## 它是不是在**朝房屋那个方向**走（= 朝左）。
##
## 小推车区域与房屋判据（`_check_left_edge()` / `_check_house_edge()`）都只对
## "朝房屋走过来"的僵尸有意义：一只朝右走的僵尸是往迷雾去，它"越过左边的线"
## 这件事与失败无关。因此两处都用本函数当闸门。
func walks_toward_house() -> bool:
	return facing == FACING_LEFT


## 给 UI / 调试读数用的显示名（走国际化键，11.1）
func display_name() -> String:
	return tr(data.name_key) if data != null else "?"


## 还未被打爆的防具（顺序 = 承伤顺序）
func alive_armors() -> Array:
	var result: Array = []
	for armor in armors:
		if armor.is_alive():
			result.append(armor)
	return result


# ---------------------------------------------------------------------------
# 伤害
# ---------------------------------------------------------------------------

## 受到一次伤害，返回**这次伤害实际从这只僵尸身上扣掉的总量**
## （防具吸收的 + 本体掉的血；已过抗性 / 易伤 / 免疫，见 `core/damage.gd`）。
##
## ── 结算流程（3.5 / 3.6 + 第 18 轮的溢出规则）────────────────
##   0. **无敌**（`invulnerable`）-> 伤害被**直接丢弃**：不结算、不显示数字，
##      也不通知状态系统之外任何人。业主："伤害本身都会被直接丢弃"。
##   1. 按**本体数据**结算一次伤害（抗性 / 易伤 / 免疫是本体各自的属性）。
##   2. **依次**把伤害交给每一件还活着的防具：
##        - 防具的**剩余生命值**就是它能挡住的部分；
##        - 超出防具剩余生命值的部分 = **溢出伤害**，继续处理下一件防具或本体
##          （业主第 18 轮："如果这次伤害经过各种计算后大于该防具的剩余生命值，
##           那么去处理过量伤害转移的流程"）。
##        - 每件防具用**自己的数据**再结算一次抗性 / 易伤 / 免疫（3.6）。
##   3. 剩下的伤害进本体；本体血量归零即死亡。
##
## ── 三点必须写清的语义 ──────────────────────────────────────
##   - 返回值**可能大于剩余生命值**（超杀）。要判断死没死请用 `is_alive()`。
## ── 两点必须写清的语义 ──────────────────────────────────────
##   1. **返回值 = 这一击造成的伤害**（= `Damage.resolve()` 的结果，已过抗性与易伤），
##      **不是**"扣掉的生命值"。第 20 轮业主明确要求屏幕按前者显示：
##      *"不管该伤害是否溢出、是打在了本体上还是防具上、是否摧毁了防具。例如一个
##      路障僵尸被一个土豆地雷击杀时，显示的伤害应该是「-1800」而不是「-500」。"*
##      ⚠ 第 18~19 轮返回的是"承伤前后总耐久之差"（超杀会夹紧成 500）——
##      那个数**仍然有用**（它是真实扣掉的耐久），但**不再用于显示**。
##   2. **免疫该伤害类型**时返回 0，并报一个"免疫"提示（第 20 轮业主新增）。
##      与"无敌"不同：无敌是伤害被直接丢弃、**不报告任何东西**。
##   3. 无论伤害是多少、打在哪，**只要没被无敌丢掉**，就会通知状态系统
##      （`on_damage_taken`）。业主的规则是"受到火焰伤害时解除寒冷/冻结"，
##     而"被打在防具身上"同样是"这个生物受到了火焰伤害"。
##
## ── `source`：这一击从哪来（第 34 轮新增，见 `core/damage.gd`）────
##   它同时决定两件事（业主第 34 轮给的两条规则）：
##     ① **哪些防具参与承伤**：
##        · **范围效应**（爆炸）-> **只有防护全身的防具**替本体抵挡，
##          其余防具与本体**一起承受等量伤害**（见下面的第 2b 步）；
##        · **直击本体**（第 49 轮，黄油毛茛的黄油糊脸）-> 同样**只有防护全身的防具**
##          参与承伤，但非全身防具**完全不参与**（不抵挡、也不陪本体掉血）；
##        · **有方向的攻击**（平射 / 投掷 / 近战）-> 看防具的 `guard_direction`
##          与"攻击者相对我的方向 × 我的朝向"（`ArmorData.covers()`）；
##        · **来源不明**（传 null / 认不出的种类 / 有种类但没有方向）->
##          全部防具都参与承伤 —— 也就是第 17~33 轮的行为，
##          因此所有不传来源的老调用方与自测都逐字不变。
##     ② `is_full_body()` 那一条在"范围效应"与"直击本体"两处用（见 ①）。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0,
		source = null) -> int:
	# 第 43 轮：每一击先清零"本击被独立防具完全吸收"标记（`effects.gd` 冰豌豆
	# "不结冰"规则用），只有下面的独立防具真的挡下伤害时才重新置位。
	_last_hit_absorbed_by_independent_armor = false
	if not is_alive():
		return 0
	# 0) 无敌：伤害被直接丢弃（第 18 轮）。注意它发生在**任何**计算之前，
	#    因此也不存在"溢出伤害"的问题（业主已明确这一点），也不报告任何东西。
	if not EntityCondition.can_be_damaged(conditions):
		return 0

	# 免疫该伤害类型（数据层面的抗性，与"无敌"是两回事）：报"免疫"提示
	if data != null and data.is_immune(damage_type):
		_report_hit(HitReport.immune(raw_damage, damage_type))
		flash_hit()
		return 0

	var actual := Damage.resolve(raw_damage, damage_type, resistance_penetration, data)
	# 受击闪烁与伤害显示**无关**：只要真的挨了一下就闪（业主第 20 轮）
	flash_hit()
	if actual <= 0:
		return 0

	# 1) 状态系统先知道"受到了什么类型的伤害"（解除规则由状态自己定义）
	EntityCondition.on_damage_taken(conditions, damage_type)

	# 1b) 第 58 轮：**火炭对伤害类型的反应**（冷伤害熄灭 / 火伤害复燃）。
	#     ⚠ 放在"状态系统"之后、"防具承伤"之前：规则只关心"挨到了什么类型"，
	#     与这一击最终被哪件防具吸收掉**无关**（业主要求"受到任何 cold damage"
	#     就熄灭 —— 被护甲挡下的冷箭也算"受到了冷伤害"）。
	_update_coal_on_damage(damage_type)

	# 2) 依次经过每一件**参与承伤**的防具，超出其剩余生命值的部分继续往下走
	#
	# 注：这里的各段扣减只用于**记账**（血量 / 防具耐久）。
	# "显示多少"由下面 `_report_hit(HitReport.damage(actual, ...))` 决定，与溢出无关。
	var removed := actual
	# 不参与承伤的防具先记下来 —— **只有范围效应**才让它们"陪本体一起掉血"
	# （第 34 轮业主的规则）。有方向的攻击里，不覆盖该方向的防具就是**完全不参与**：
	# 既不替本体挡，也不会自己掉血（它在那一边，被打的是本体）。
	# ⚠ 第 34 轮自测当场抓到过一次写错：把"不参与承伤"当成"陪葬"，于是从背后打
	#   一只带前方护甲的僵尸时，护甲和本体**各掉 100**。
	var area := Damage.is_area(source)
	var bystanders: Array = []
	for armor_instance in _alive_armors_in_order():
		if not _armor_absorbs(armor_instance, source):
			if area:
				bystanders.append(armor_instance)
			continue
		if removed <= 0:
			continue
		var layered := Damage.resolve(
			removed, damage_type, resistance_penetration, armor_instance.data)
		if layered <= 0:
			continue
		var taken: int = mini(layered, armor_instance.health)
		armor_instance.health -= taken
		if armor_instance.is_independent():
			# 第 43 轮业主规则："独立防具承受本次伤害；足以摧毁它的溢出
			# **不会**转移给僵尸本体。" 因此这里把剩余伤害直接清零并打标记
			# （标记供冰豌豆"打在独立防具上不给本体上寒冷"用），
			# 后续防具与本体都拿不到任何伤害。
			removed = 0
			_last_hit_absorbed_by_independent_armor = true
		else:
			removed -= taken
		if not armor_instance.is_alive():
			armor_destroyed.emit(self, armor_instance)

	# 3) 剩下的进本体
	var body_damage := maxi(0, removed)
	if body_damage > 0:
		health = maxi(0, health - body_damage)   # 3.1：降至 0 或以下即死亡

	# 2b) **范围效应里的"陪葬"防具**（第 34 轮业主的规则）。
	#
	# 业主原话：*"那些不是防护全身的防具在受到范围性效应（比如爆炸）的影响时，
	# 防具会和僵尸本体一起承受等量的伤害。"*
	# 因此它们掉的血**与本体一样多**（`body_damage`），而不是"替本体挡一部分"。
	# 放在这里而不是上面那个循环里，是因为"等量"的参照物正是本体这一击实际掉了多少血
	# —— 本体可能因为抗性少掉一些，那时防具也跟着少掉一些（"等量"就该是同一个数）。
	#
	# ⚠ `bystanders` **只在范围效应里才会被填**（见上面的 `area`），
	#   因此"有方向的攻击"走到这里时它一定是空的。
	for armor_instance in bystanders:
		if not armor_instance.is_alive():
			continue
		armor_instance.health = maxi(0, armor_instance.health - body_damage)
		if not armor_instance.is_alive():
			armor_destroyed.emit(self, armor_instance)

	# 显示用的是"这一击造成的伤害"（业主第 20 轮），不是真实扣掉的耐久
	_report_hit(HitReport.damage(actual, damage_type))
	_refresh_health_labels()
	if health <= 0:
		_die()
	return actual


## **这一件防具参与承伤吗**（第 34 轮新增，规则见 `take_damage()` 的说明）。
##
## 分支的顺序是有意的：先问"来源种类"（范围效应 / 直击本体有自己的规则），
## 再问"有没有方向"，最后才做几何判定。
func _armor_absorbs(armor_instance, source) -> bool:
	var kind := Damage.kind_of(source)
	if kind == &"":
		# 来源不明（含所有不传 source 的老调用方）：全部防具照旧参与承伤
		return true
	if kind == Damage.SOURCE_AREA:
		# 范围效应：**只有防护全身的防具**替本体抵挡
		return ArmorData.is_full_body(armor_instance.guard_direction)
	if kind == Damage.SOURCE_DIRECT:
		# **直击本体**（第 49 轮，黄油毛茛的黄油糊脸）：只有防护全身的防具
		# 才能"尝试为这个僵尸的本体吸收伤害"；其余防具**完全不参与**
		# （它们不是 `area`，因此也不会走 2b 步的"陪葬"）。
		return ArmorData.is_full_body(armor_instance.guard_direction)
	var dir := Damage.direction_of(source)
	if dir == Vector2.ZERO:
		# 有种类但没方向（理论上不该出现）：按"来源不明"处理，比"什么都不挡"安全
		return true
	return ArmorData.covers(armor_instance.guard_direction, dir, facing_vector())


## **赋予状态**（业主说的"可以反复调用的行为"）。
## 规则（不叠加、取较高值、时间到自动解除）全部在 `core/entity_condition.gd`。
## 返回赋予后的剩余厘秒。
func apply_condition(condition: StringName, duration_cs: int) -> int:
	var left := EntityCondition.apply(conditions, condition, duration_cs, self)
	_refresh_condition_visual()
	return left


## 一次性赋予多个状态（一场爆炸常同时给冻结与寒冷，见冰冻生菜）。
func apply_conditions(entries) -> void:
	EntityCondition.apply_many(conditions, entries, self)
	_refresh_condition_visual()


func has_condition(condition: StringName) -> bool:
	return EntityCondition.has(conditions, condition)


## **能不能进行常规行为**（攻击）。冻结 -> 不能。见 `core/entity_condition.gd`。
func can_act() -> bool:
	return EntityCondition.can_act(conditions)


## **接受一次击退**（第 47 轮新增）。
##
## 外部力量（目前只有爆炸结算里的 `Knockback.apply()`）统一从这里进来；
## 本函数只做"记账"，真正的位移发生在 `advance()` 里。
##
## 返回是否真的记进了账本：
##   * 方向为零 -> false（业主："方向必须显式指定"；`Knockback.add()` 会警告）；
##   * 距离 <= 0 -> false（缺省 0 像素 = 不位移，记进去也没有意义）。
##
## ⚠ **不看状态**：与 `apply_condition()` 不同，击退是**外力位移** ——
##   冻结中的僵尸照样会被爆炸推走（业主对竹笋火箭弹的规格里没有"冻结就不推"
##   这个例外；"冻结不能行动"约束的是僵尸自己的行为，不是别人推它）。
func apply_knockback(direction: Vector2, distance_px: float = 0.0,
		duration_cs: int = 0) -> bool:
	return knockback.add(direction, distance_px, duration_cs)


## 调试用：直接杀死
func kill() -> void:
	if not is_alive():
		return
	health = 0
	_die()


# ---------------------------------------------------------------------------
# 推进（由 zombie_manager 每个物理步调用一次，参数是 1 厘秒）
# ---------------------------------------------------------------------------

## 推进 `cs` 厘秒。`grid_host` 需要提供：
##   - `grid.cell_center(x, y)` / `grid.is_valid_cell(x, y)` / `grid.origin`
##   - `get_occupant(x, y)`（某一格的植物，没有则 null）
func advance(cs: int, grid_host) -> void:
	if cs <= 0 or not is_alive():
		return

	# ⚠ 第 58 轮：**进入 chilled / frozen 就熄灭火炭**，每步检查一次。
	#   放在 `_tick_behavior()` **之前**：那样"这一步刚被冻住"就立刻不再攻击，
	#   而不是先用火炭再打一下（业主要求熄灭之后只能啃食）。
	# ⚠ **刻意放在 `grid_host == null` 的早退之前**：熄灭是"这只僵尸自己的状态反应"，
	#   与场上有没有网格无关；而把它放在早退之后会让"没有网格的调用"
	 #   （自测 / 调试推进）永远熄不掉火炭 —— 那是一条只在测试里出现的分歧。
	_update_coal_on_condition()
	if grid_host == null:
		return

	# ⚠ **顺序很重要**（第 16 轮实测出的 bug）：先读"本步生效的状态规则"，
	# 再倒数状态计时器。反过来写会让状态**少生效 1 厘秒**。
	var move_scale := EntityCondition.move_speed_multiplier(conditions)

	if EntityCondition.can_act(conditions):
		_tick_behavior(cs, grid_host, move_scale)

	# **击退位移**（第 47 轮）：外力，与"能不能行动"无关 —— 因此写在
	# `can_act()` 判断**之外**：冻结 / 困惑中的僵尸照样会被爆炸推走。
	# 位移分量直接加在坐标上（x 是中心坐标 `_x`；y 不是"行走"的一部分，
	# 与 `translate_with_lawn()` 同一个做法），最后用 `_apply_position()` 同步节点。
	var knockback_delta: Vector2 = knockback.tick(cs)
	if knockback_delta != Vector2.ZERO:
		_x += knockback_delta.x
		position.y += knockback_delta.y
		_apply_position()

	# 最后才倒数状态（本步已经按上面的倍率结算过了）
	EntityCondition.tick(conditions, cs)
	_refresh_condition_visual()
	# 受击闪烁（第 20 轮）：纯表现，放在最后推进
	_tick_flash(cs)
	# 叶绿素闪光（第 29 轮）：同样是纯表现
	_tick_plant_food_glow(cs)


## **叶绿素携带者的黄绿色呼吸闪光**（第 29 轮）。
##
## ── 为什么放在"推进"里而不是"绘制"里 ────────────────────────
##   与受击闪烁同一个理由：占位图形（以及将来真实美术的着色器）
##   只认一个 0~1 的"闪光量"，**计时规则只有这一份**。
##
## ── 曲线 ────────────────────────────────────────────────────
##   用 `sin` 的**平方**（等价于升余弦）而不是 `sin` 本身：
##   两端速度为 0、中段最快，观感上是"柔和地呼吸"而不是"三角波式地一明一暗"，
##   正对应业主那句"柔和地渐变闪烁"。
func _tick_plant_food_glow(cs: int) -> void:
	if not carries_plant_food:
		return
	if _visual == null:
		return
	_plant_food_glow_cs = (_plant_food_glow_cs + cs) % PLANT_FOOD_GLOW_PERIOD_CS
	var phase := float(_plant_food_glow_cs) / float(PLANT_FOOD_GLOW_PERIOD_CS)
	var wave := sin(phase * TAU)
	var amount := PLANT_FOOD_GLOW_FLOOR + (PLANT_FOOD_GLOW_PEAK - PLANT_FOOD_GLOW_FLOOR) * (wave * wave)
	_set_plant_food_glow(amount)


## 把闪光量写进占位图形（**同一个值就不重画** —— 低端机上这一步是不必要的开销）
func _set_plant_food_glow(amount: float) -> void:
	if _visual == null:
		return
	if is_equal_approx(_visual.plant_food_glow, amount):
		return
	_visual.plant_food_glow = amount
	_visual.queue_redraw()


## **指定这只僵尸是否携带叶绿素**（由波次系统在 `spawn` 之后立刻调用）。
##
## 打开时立刻把闪光量设成峰值，这样"刚出场就看得出它带了东西"，
## 不必等半个周期（1 秒）才亮起来。
func set_carries_plant_food(value: bool) -> void:
	carries_plant_food = value
	_plant_food_glow_cs = int(PLANT_FOOD_GLOW_PERIOD_CS * 0.25)   # 从最亮处开始
	if value:
		_set_plant_food_glow(PLANT_FOOD_GLOW_PEAK)
	else:
		_set_plant_food_glow(0.0)


## 常规行为（僵尸目前有且只有两种额外玩法：滑板跳跃与报纸暴怒，其余 = 攻击/前进）
func _tick_behavior(cs: int, grid_host, move_scale: float) -> void:
	# 0) 报纸僵尸的"困惑"倒计时（第 43 轮）。`advance()` 已经用 `can_act()` 把
	#    "冻结"挡在门外，因此这里的倒计时**冻结时自动暂停** —— 与"冻结暂停一切"一致。
	if _rage_mode == RAGE_CONFUSED:
		_confused_left_cs -= cs
		if _confused_left_cs <= 0:
			_enter_rage_mode(RAGE_ANGRY)

	# 0b) 滑板跳跃 / 收势**独占整段行为**（业主第 43 轮：跳跃与恢复期间不攻击、
	#     不啃食；恢复期间原地不动）。这两段走完才轮得到"啃食 / 前进"。
	if _skate_state == SKATE_JUMPING:
		_tick_skate_jump(cs, grid_host)
		return
	if _skate_state == SKATE_RECOVERY:
		_skate_elapsed_cs += cs
		if _skate_elapsed_cs >= _skateboard_recovery_cs():
			_end_skate_ride()
		return

	# 1) 先看正前方有没有能啃的植物
	var cell := _front_cell(grid_host)
	var target = _blocking_cell_occupant(grid_host)
	if target != _target:
		_switch_target(target, cell)

	# 1b) 还踩着滑板、前方 8 像素内有植物 -> 起跳（第 43 轮业主的规格）。
	#     `拦空` 的植物会拦下这一跳（见 `_try_start_skate_jump()`）。
	if _skate_state == SKATE_RIDING and _try_start_skate_jump(grid_host):
		return

	if _target != null:
		# ⚠ 第 58 轮：**火炭亮着时改按火炭，不做常规啃食**（业主第 58 轮规格）。
		#   火炭熄灭之后自然落回 `_eat()` —— 那是"火炭熄灭后他只能发动正常的和普通
		#   僵尸一样的啃食攻击"这条规则的实现（不需要另开一条分支）。
		if _has_lit_coal():
			_attack_with_coal(cs)
		else:
			_eat(cs)
		return

	# 2) 没有目标就往朝向那一边走
	#
	# ⚠ **第 32 轮修掉的一句致命早退**。原来这里写的是
	#   `if crossed_left_edge: return` —— 那意味着僵尸**一踏进小推车区域就永远停住**。
	#   第 31 轮看不出问题（那时"踏进小推车区"当场就判负了），但第 32 轮业主改成
	#   "小推车区可通行、走到**中线**才算入侵房屋"之后，它就变成了
	#   **游戏再也不可能失败**（僵尸停在通道里不动，`_check_house_edge()` 再也走不到）。
	#   自测当场抓到（B 项：走了 4000 步都没判负）。
	#
	#   真正该停下的条件是 `crossed_house_edge`（已经进家、游戏已经结束）。
	if crossed_house_edge:
		return
	var step := _current_base_move_speed() * move_scale * float(cs)
	# ⚠ 第 34 轮：移动方向 = **朝向**（业主："僵尸的行走方向就是僵尸的朝向，
	#   僵尸的移动速度也默认作用于和僵尸的朝向相同的方向"）。
	#   朝左（缺省）时 `facing = -1`，于是这一行与第 16~33 轮的 `_x -= step` 完全等价。
	_x += float(facing) * step
	_apply_position()
	_check_left_edge(grid_host)
	# ⚠ 房屋检查**必须与草坪检查分开**，而且不能受 `crossed_left_edge` 影响：
	#   小推车被用掉之后，僵尸要能一路走进房屋（那时小推车区不再拦人）。
	_check_house_edge(grid_host)


# ---------------------------------------------------------------------------
# 第 43 轮：滑板跳跃（滑板小鬼）与报纸暴怒（报纸僵尸）
# ---------------------------------------------------------------------------

## **当前的基础移动速度**（像素/厘秒，不含状态倍率）—— 移动步长与投掷预判都用它。
##
## 它把三个"改速度"的东西合成一处（业主第 43 轮）：
##   · 报纸僵尸的**困惑**期：0（"不移动、不攻击"）；
##   · 滑板小鬼**还踩着滑板**时：`skateboard_speed_px_per_cs`（0.133333）；
##   · 报纸僵尸**暴怒**时：`rage_move_speed_px_per_cs`（0.125）；
##   · 其余：数据里的 `move_speed_px_per_cs`（小鬼 / 去掉滑板后 = 0.1）。
##
## ⚠ 跳跃 / 收势期间返回 0：那两段的位置由 `_tick_skate_jump()` 自己按进度推进，
##   本函数只服务于"走路"这一件事。
## ⚠ 状态倍率（寒冷 ×0.5）**不在这里**乘：那是调用方的事
##   （`_tick_behavior()` 乘 `move_scale`，`lead_speed_px_per_cs()` 有自己的规则）。
func _current_base_move_speed() -> float:
	if data == null:
		return 0.0
	if _rage_mode == RAGE_CONFUSED:
		return 0.0
	if _skate_state == SKATE_RIDING:
		return float(data.skateboard_speed_px_per_cs)
	if _skate_state == SKATE_JUMPING or _skate_state == SKATE_RECOVERY:
		return 0.0
	if _rage_mode == RAGE_ANGRY:
		return float(data.rage_move_speed_px_per_cs)
	return float(data.move_speed_px_per_cs)


## **当前这一口的伤害**（业主第 43 轮：报纸僵尸暴怒后啃食伤害 50 -> 75）。
func _current_eat_damage() -> int:
	if data == null:
		return 0
	if _rage_mode == RAGE_ANGRY:
		return int(data.rage_eat_damage)
	return int(data.eat_damage)


## 滑板读数的四个"安全访问器"：数据缺失时回落到业主规格里的缺省值。
## （它们存在的意义：`ZombieData` 的缺省值已经就是规格值，这里再兜一层，
##  于是自测里用手搓的 Resource 也能跑。）
func _skateboard_trigger_gap_px() -> float:
	return float(data.skateboard_trigger_gap_px) if data != null else 16.0


func _skateboard_jump_distance_px() -> float:
	return float(data.skateboard_jump_distance_px) if data != null else 40.0


func _skateboard_jump_duration_cs() -> int:
	return maxi(1, int(data.skateboard_jump_duration_cs)) if data != null else 100


func _skateboard_recovery_cs() -> int:
	return maxi(0, int(data.skateboard_recovery_cs)) if data != null else 200


## **跳跃期间是否"在空中"**（第 43 轮）——平射子弹据此跳过它（见
## `gameplay/entities/projectile.gd`）。收势（RECOVERY）**不算**：那时它在落地、
## 照常挨打（业主："恢复期间没有碰撞箱变化"）。
func is_airborne() -> bool:
	return _skate_state == SKATE_JUMPING


## **这一跳有没有成功起跳**（在 `_tick_behavior()` 里紧跟目标检测之后调用）。
##
## ── 业主第 43 轮对滑板小鬼的规格（本函数逐条对应）────────────
##   1. "当它前方**8 世界像素**内出现（第一个）植物时，它会向前跳跃 36 像素"；
##   2. "如果那一株植物有 `拦空`，则跳跃被拦截，它停在植物前面"；
##   3. "跳跃后失去滑板"（拦截时同样失去 —— 见 `_end_skate_ride()` 的说明）；
##   4. 起跳本身没有前摇（"no windup"），当步就进入跳跃状态（那一厘秒不动）。
##
## ⚠ 触发判据**不能**只看"前缘那一格有没有植物"：8 像素是"还没碰到"的距离，
##   而"前缘那一格有植物"要等前缘**跨进**那一格才算 —— 也就是说按撞格判定时
##   早就已经贴上了（gap <= 0），8 像素这一档永远走不到。因此探针同时看
##   "前缘所在格"与"前缘前方 8 像素所在格"两格（见 `_plant_within_jump_gap()`）。
##
## 返回 true = 本步开始了一次跳跃（调用方应立刻 `return`，别再啃食/走路）。
func _try_start_skate_jump(grid_host) -> bool:
	var plant = _plant_within_jump_gap(grid_host)
	if plant == null:
		return false
	# 拦空（例如高坚果）：跳不过去，被拦下，就地结束骑行 -> 转为普通啃食
	if plant.has_method("air_blocks_jump") and plant.air_blocks_jump():
		_end_skate_ride()
		return false
	_skate_state = SKATE_JUMPING
	_skate_elapsed_cs = 0
	_target = null
	_has_bite_cell = false
	return true


## **前方 `skateboard_trigger_gap_px` 像素内最近的那一株植物**（没有则 null）。
##
## 探两格：僵尸**前缘所在格**，以及"前缘再往前 `trigger` 像素那个点"所在的格。
## 前者覆盖"已经贴上了"（gap <= 0），后者覆盖"还差最多 8 像素"（gap ∈ [0, 8]）——
## 这两种情况的植物恰好落在相邻的两格里，因此两格足够、不会漏。
##
## 同一格里多株时取 gap 最小的一株；再小也要通过 `_plant_gap_if_valid()` 的两条闸门
## （能啃 + 在僵尸中心前方）。
func _plant_within_jump_gap(grid_host):
	if grid_host == null or data == null:
		return null
	var trigger := _skateboard_trigger_gap_px()
	var cells: Array = []
	var front := _front_cell(grid_host)
	if front.x >= 0:
		cells.append(front)
	var probe = grid_host.grid.world_to_cell(
		Vector2(front_x() + float(facing) * trigger, position.y))
	if probe.x >= 0 and not cells.has(probe):
		cells.append(probe)
	var best = null
	var best_gap := INF
	for cell in cells:
		for occupant in _occupants_in_cell(grid_host, cell):
			var gap = _plant_gap_if_valid(occupant)
			if gap == null:
				continue
			if float(gap) < best_gap:
				best_gap = float(gap)
				best = occupant
	if best == null or best_gap > trigger:
		return null
	return best


## 占位物如果"可啃、活着、且在僵尸前方"，返回它与僵尸前缘的距离（世界像素）；
## 否则返回 null。判据与 `_pick_bite_target()` 完全一致（同一套闸门），
## 只是这里不挑优先级、只算距离。
func _plant_gap_if_valid(occupant):
	if occupant == null or not is_instance_valid(occupant):
		return null
	if not occupant.has_method("take_damage"):
		return null
	if occupant.has_method("is_alive") and not occupant.is_alive():
		return null
	if not ("position" in occupant):
		return null
	if not _occupant_is_ahead_of_front(occupant):
		return null
	return _gap_to_front_plant(occupant)


## **僵尸前缘到"前方那一株植物"最近边缘**的世界像素距离。
##
## 正数 = 还没碰到（越小越近）；0 = 刚好贴上；负数 = 植物的边缘已经越过僵尸前缘。
## 判据里的 8 像素是"还没碰上、但已经很近"，因此负数同样应该起跳
## （`_try_start_skate_jump()` 只判上界）。
## 参照点用植物自己的 `position` 与 `box_size()`（植物的中心不一定在格心 —— 见
## `PlantData.body_offset`），这样"宽窄不同的植物谁先被碰到"自动成立。
func _gap_to_front_plant(plant) -> float:
	var half := 0.0
	if plant.has_method("box_size"):
		half = plant.box_size().x * 0.5
	# 植物朝向僵尸的那条边：僵尸朝左时是植物的右边缘（+half），朝右时是左边缘（-half）
	var near_edge := float(plant.position.x) - float(facing) * half
	return float(facing) * (near_edge - front_x())


## **跳跃进行中**：按进度把位置往前推，走满 `skateboard_jump_duration_cs` 换到收势。
##
## ── 为什么按**进度**（而不是"每步一个固定速度"）────────────────
##   业主的规格是"跳跃在 1 秒内向前移动 36 像素"。若写成固定速度
##   `36 / 100` 像素每厘秒，则在"一物理步 > 1 厘秒"的宿主上总距离会**漂**。
##   这里用 "距离 × 本步时间 / 总时长" 逐段累加，于是**无论步长多大，
##   总位移恒等于 36 像素**（最后一步用 `mini(duration, ...)` 夹紧）。
##
## ⚠ 跳跃期间**无视所有平射子弹**是子弹侧的规则（`projectile.gd` 问 `is_airborne()`），
##   这里不做任何拦截。
## ⚠ 寒冷 / 状态倍率**不改变**跳跃距离与时长（业主规格没有这一条；跳跃是"跃过"
##   而不是"走多远"，与移动速度脱钩）。
func _tick_skate_jump(cs: int, grid_host) -> void:
	var duration := _skateboard_jump_duration_cs()
	var before := _skate_elapsed_cs
	var after := mini(duration, before + cs)
	var travelled := _skateboard_jump_distance_px() * float(after - before) / float(duration)
	_x += float(facing) * travelled
	_apply_position()
	# 跳跃同样可能越过小推车区 / 房屋线：照旧走那两条检查（第 43 轮自测覆盖）
	_check_left_edge(grid_host)
	_check_house_edge(grid_host)
	_skate_elapsed_cs = after
	if _skate_elapsed_cs >= duration:
		_skate_state = SKATE_RECOVERY
		_skate_elapsed_cs = 0


## **结束骑行**（起跳成功、被拦空拦下、或收势结束都会调用）。
##
## ⚠ 业主第 43 轮："跳跃后失去滑板"。因此**成功起跳**与**被拦空拦下**都结束骑行
##   —— 后者业主说的是"停在植物前面"，滑板既然没跳成，也就不再骑（见
##   `docs/GAME_DESIGN_DETAILED.md` 的推荐项）。
## ⚠ `ZombieData.has_skateboard` 是**共享资源**，运行时绝不能改它：这里只动实例状态
##   `_skate_state`，于是"这只僵尸的滑板用掉了"不影响同类僵尸。
## 目标与计时器一并清空：跳过的植物不该被回头啃（配合 `_pick_bite_target()` 的
## "只啃前方"过滤），落地后的第一口也按 `first_attack_delay_cycles` 重新等。
func _end_skate_ride() -> void:
	_skate_state = SKATE_NONE
	_skate_elapsed_cs = 0
	_target = null
	_has_bite_cell = false
	_eat_timer_cs = 0


## **报纸僵尸的防具被打爆 -> 进入"困惑"**（第 43 轮）。
##
## 由 `setup()` 连接的 `armor_destroyed` 信号驱动（不是每帧轮询）。
## ⚠ 只在 NORMAL 模式下生效：多次触发（带多件防具的将来）不会重置时长。
func _on_armor_destroyed(_zombie, _armor_instance) -> void:
	if data == null or not data.rage_on_armor_destroyed:
		return
	if _rage_mode != RAGE_NORMAL:
		return
	_enter_rage_mode(RAGE_CONFUSED)


## **切换报纸僵尸的行为模式**（第 43 轮）。三种模式的语义见文件上方那一节。
##
## 进入暴怒时把啃食计时器清零（业主："进入暴怒后重新计时"不是明文，
## 但"困惑 2 秒内不攻击"结束后若沿用困惑前的计时器，第一口会立刻咬出来，
## 与"重新开始"的直觉不符；这里按 `first_attack_delay_cycles` 的同一套规则重置）。
func _enter_rage_mode(mode: int) -> void:
	_rage_mode = mode
	if mode == RAGE_CONFUSED:
		_confused_left_cs = maxi(0, int(data.confused_duration_cs)) if data != null else 0
	elif mode == RAGE_ANGRY:
		_confused_left_cs = 0
		_eat_timer_cs = 0


## **上一次 `take_damage()` 是否被某件独立防具完全吸收**（第 43 轮）。
##
## 唯一读取方是 `core/effects.gd` 的"冰豌豆不给寒冷"规则：打在独立防具上、
## 本体一点伤害都没吃到时，**不**给本体上寒冷（业主的期望：路障僵尸的头盔 ->
## 本体照样结冰；铁栅栏僵尸的栅栏 -> 本体不结冰）。
## 其它目标（植物等）没有本方法，`effects.gd` 用 `has_method` 探测，因此不受影响。
func hit_absorbed_by_independent_armor() -> bool:
	return _last_hit_absorbed_by_independent_armor


## **换目标**（`target` 可能是 null = 目标消失）。
## `cell` 是僵尸**前缘当前**所在的那一格（见 `_front_cell()`）。
##
## ── 什么时候重新等第一口（第 27 轮收紧）──────────────────────
##   业主第 27 轮：*"我希望以啃食作为攻击手段的僵尸每次换目标都会重新等一次
##   first_attack_delay_cycles，但前提是目标不位于同一个格子里。"*
##
##   于是判据从"目标对象变了"改成"**新目标换到了另一格**"：
##     · 换了格（啃死一株、走到下一格）-> 重新等 `_first_bite_offset_cs()`；
##     · **同一格**里换了对象 -> **不重新等**，接着用已经积累的计时器咬。
##
##   后者是为"同一个格子里有多个植物"准备的（业主第 27 轮预告的莲叶 / 南瓜头）：
##   外壳被打爆之后僵尸接着啃同格的下一株，中间**不该**再空等四分之一个周期。
##
##   ⚠ 目标变成 null 时**不清掉** `_bite_cell`：僵尸在没目标时会继续往左走，
##     于是"前缘所在格"会自己变小；只有当它真的走进了另一格、并在那里找到植物时，
##     新目标和记录的格子才会不同 —— 正是我们要的判据。
##     （也意味着"同一格里补种了一株"仍然算同一格，与业主的措辞一致：
##      他判的是"目标位于哪一格"，不是"中间有没有断过"。）
func _switch_target(target, cell: Vector2i) -> void:
	_target = target
	if target == null:
		return
	var same_cell := _has_bite_cell and cell == _bite_cell
	_bite_cell = cell
	_has_bite_cell = true
	if not same_cell:
		# ⚠ 装的不是 0，而是"**还差多少才凑满第一口的周期**"——
		#   见 `_first_bite_offset_cs()`。业主的规格是"检测到可啃的植物之后，
		#   隔 `first_attack_delay_cycles`（缺省 0.25）个啃食周期才咬第一口"。
		_eat_timer_cs = _first_bite_offset_cs()


## 僵尸**前缘**（左边缘）所在的地格坐标；不在草坪内时返回 `(-1,-1)`。
##
## 判定"啃到哪一格"用的是前缘而不是中心（见文件头），因此"换目标时是不是同一格"
## 也用同一个判据 —— 两者必须是同一个格子，否则会出现"啃的是这一格、判断的却是那一格"。
func _front_cell(grid_host) -> Vector2i:
	if grid_host == null:
		return Vector2i(-1, -1)
	return grid_host.grid.world_to_cell(Vector2(front_x(), position.y))


## "换目标时把啃食计时器预置成多少"，等价于"第一口要等多久"。
##
## `_eat()` 的推进方式是"累加到 `eat_interval_cs` 就咬一口"，所以：
##   预置 `interval - delay` -> 再过 `delay` 厘秒就咬第一口 ✓
##   预置 0（第 16~25 轮的做法）-> 要等**整整一个** `interval` 才咬第一口
##
## `delay = first_attack_delay_cycles × 当前啃食间隔`，而"当前啃食间隔"已经含
## 寒冷带来的 ×2（见 `_eat()`），所以这个"第一口延迟"在寒冷时也会一起变长 ——
## 与植物那边（`_arm_first_attack_cooldown()`）的处理完全一致。
##
## ── `first_attack_delay_cycles = 0` 时（业主第 27 轮明确要求）──────
##   业主：*"按理来说，以啃食作为攻击手段的僵尸的 first_attack_delay_cycles 如果是 0，
##   那么它一接触到植物就会立即开始啃食，立即发动第一次攻击。我不知道现在是不是这样的，
##   如果不是，请修改为符合我的预期。"*
##
##   现在**就是这样**：`delay = 0` -> 预置 `interval` -> 同一次 `_eat(cs)` 里
##   `_eat_timer_cs` 立刻 >= `interval`，于是**检测到目标的那一个物理步就咬下去**
##   （不是"下一步"、更不是"等满一个周期"）。第 27 轮自测对此有专门断言。
##
## 倍率 >= 1 时夹到 `interval`（=`delay` 夹到 0），免得出现负的计时器。
func _first_bite_offset_cs() -> int:
	if data == null:
		return 0
	var interval := _current_eat_interval_cs()
	var delay := int(round(float(interval) * maxf(0.0, data.first_attack_delay_cycles)))
	return maxi(0, interval - delay)


## 当前这一口与下一口之间隔多少厘秒（含寒冷带来的 ×2；冻结走不到这里）
##
## 第 43 轮：报纸僵尸暴怒后用 `rage_eat_interval_cs`（50）当基数，
## 其余情况仍是 `eat_interval_cs`。寒冷倍率照常乘在基数上（"攻击间隔 ×2"
## 与"用哪套数值"是两件事）。
func _current_eat_interval_cs() -> int:
	if data == null:
		return 1
	var base: int = maxi(1, int(data.eat_interval_cs))
	if _rage_mode == RAGE_ANGRY:
		base = maxi(1, int(data.rage_eat_interval_cs))
	var interval := base
	var multiplier := EntityCondition.attack_interval_multiplier(conditions)
	if is_finite(multiplier):
		interval = maxi(1, int(round(float(base) * multiplier)))
	return interval


## 当前 x 属于哪一列（用于调试读数与"进入射程"判定）
func cell_x(grid_host) -> int:
	if grid_host == null:
		return -1
	var cell: Vector2i = grid_host.grid.world_to_cell(Vector2(_x, position.y))
	return cell.x


func describe() -> String:
	var id_text := str(data.id) if data != null else "?"
	var armor_text := ""
	for armor in armors:
		armor_text += "%s=%d/%d " % [
			str(armor.data.id) if armor.data != null else "?",
			armor.health, armor.max_health]
	return "%s row=%d x=%.1f hp=%d/%d armors[%s] condition=%s %s" % [
		id_text, row, _x, health, max_health, armor_text.strip_edges(),
		EntityCondition.describe(conditions), knockback.describe()]


# ---------------------------------------------------------------------------
# 内部：生成
# ---------------------------------------------------------------------------

## 按数据里的 `armors` 列表建**实例**（资源是共享的，血量必须记在实例上）。
func _build_armors() -> void:
	armors.clear()
	if data == null:
		return
	for armor_data in data.armors:
		if armor_data == null:
			continue
		var instance := ArmorInstance.new()
		instance.data = armor_data
		instance.max_health = armor_data.health
		instance.health = armor_data.health
		instance.slot = ArmorData.normalize_slot(armor_data.slot)
		instance.guard_direction = ArmorData.normalize_guard(armor_data.guard_direction)
		# 第 43 轮：独立性在生成时解析一次（auto -> 是否防护全身），
		# 这样承伤路径上不必反复问数据资源。
		instance.independent = ArmorData.resolve_independent(
			armor_data.independent, armor_data.guard_direction)
		instance.magnetic = bool(armor_data.magnetic)
		armors.append(instance)


## 第一件"活着"的防具（承伤者）。
##
## 按**承伤顺序**返回还活着的防具（第 18 轮：伤害会依次穿过它们，不再只打第一件）。
##
## 顺序 = `data.armors` 里的顺序（外层防具写在前面）。业主的规则是
## "溢出的伤害转移到**下一个**全身防具"，所以顺序必须稳定、可预期。
##
## 首批只有头盔，而 3.5 已确认"无论从哪个方向攻击路障僵尸，都先打到路障头盔"，
## 所以这里不做方向筛选。
## ⚠ 将来加手持防具时，这里要改成"按 `guard_direction` 与**攻击来源方向**筛选"，
##   3.5 的三种情形（正面 / 背面 / 上方）都落在这个函数里。
func _alive_armors_in_order() -> Array:
	var result: Array = []
	for armor in armors:
		if armor.is_alive():
			result.append(armor)
	return result


func _first_alive_armor():
	var ordered := _alive_armors_in_order()
	return ordered[0] if not ordered.is_empty() else null


# ---------------------------------------------------------------------------
# 内部：移动与边界
# ---------------------------------------------------------------------------

func _apply_position() -> void:
	position = Vector2(_x, position.y)


## **前缘越过了草坪左边缘 -> 报告一次，然后**停下**（等战斗流程决定：小推车 or 失败）。
## **前缘越过了草坪左边缘**，也就是走出了草坪、进入了**小推车区域**（第 31 轮改语义）。
##
## ⚠ 第 31 轮起：**草坪左边缘 != 房屋边缘**。两者之间隔着小推车区域（1 格宽）：
##
## ```
##   房屋(阻挡)   |  小推车区域  |        草坪        |  迷雾
##   x < origin.x | origin.x     | origin.x+32 ...    |
## ```
##
##   因此本函数现在报告的是"**走进小推车区域**"（7.2 的"先问小推车"就发生在这里），
##   而"走进房屋"由 `_check_house_edge()` 单独报告（那才是真正的失败）。
##
##   业主第 31 轮明确：小推车区域**对僵尸可通行、无阻挡**（僵尸要能走进去才会被压死），
##   房屋区域**不可通行、构成阻挡**。
##
## ⚠ **第 32 轮起这个信号不再导致判负**（业主的裁定）：小推车区可以走进去、
##   也可以一路走过去，只有在**整个身体都走过小推车区的一半**之后才算入侵房屋
##   （见 `_check_house_edge()`）。于是"小推车来不及开动、游戏就直接结束"那个
##   真 bug 被彻底去掉：走进小推车区**什么都不会发生**，最多让小推车启动。
func _check_left_edge(grid_host) -> void:
	if crossed_left_edge:
		return
	# 第 34 轮：只对"朝房屋走过来"的僵尸有意义（见 `walks_toward_house()`）
	if not walks_toward_house():
		return
	var lawn_left: float = grid_host.grid.origin.x
	if front_x() <= lawn_left:
		crossed_left_edge = true
		reached_left_edge.emit(self)


## **整个身体都走过了小推车区域的一半 -> 真正入侵房屋**（第 32 轮业主的裁定）。
##
## ── 业主第 32 轮的原话（这是本函数的唯一依据）────────────────
##   *"小推车区应当不阻挡僵尸通行，并且只有当僵尸的整个身体（碰撞箱）都完全走过
##   小推车区的一半（如果它是 32 世界像素宽，那就是它从左往右数的 16 个世界像素）
##   的情况下，这个僵尸才会「成功入侵房屋」，导致玩家游戏失败。"*
##
## ── 翻译成代码 ──────────────────────────────────────────────
##   小推车区域 = `[origin.x − 通道宽, origin.x]`，宽 `MOWER_LANE_WIDTH`（= 32）。
##   僵尸从右往左走，"整个身体都走过中线"= **后缘（右边缘）** 越过中线：
##
##       back_x() <= origin.x − MOWER_LANE_WIDTH × 0.5
##
##   ⚠ 用后缘而不是前缘：业主说的是"**整个**身体（碰撞箱）都完全走过"，
##     前缘过线时身体还搭在右半边（那时小推车完全来得及开动）。
##   ⚠ 每步都要检查，而且**不能**只靠 `crossed_left_edge`：僵尸可能是在小推车
##     已经被用掉之后才走进小推车区域的，那时它必须能继续走到中线。
## 业主：已自行修改此处的数值。
func _check_house_edge(grid_host) -> void:
	if crossed_house_edge:
		return
	# 第 34 轮：只对"朝房屋走过来"的僵尸有意义（见 `walks_toward_house()`）
	if not walks_toward_house():
		return
	var halfway: float = grid_host.grid.origin.x \
		- float(GameConstants.MOWER_LANE_WIDTH) * 0.25
	if back_x() <= halfway:
		crossed_house_edge = true
		reached_house.emit(self)


## **打上"就是它入侵了房屋"的标记**（第 32 轮；由战斗流程在判负时调用）。
##
## 它只改表现（占位图形多画一圈红框），不影响任何玩法数值。
func mark_house_intruder() -> void:
	house_intruder = true
	if _visual != null:
		_visual.house_intruder = true
		_visual.queue_redraw()


# ---------------------------------------------------------------------------
# 内部：攻击（啃食）
# ---------------------------------------------------------------------------

## 前缘所在格子上**最该被啃的**那一株植物。没有则返回 null。
##
## ── 第 27 轮：改成"按啃食优先级挑一株"（为同一格多株植物预留）────
##   取材用 `occupants()`（一格上的**全部**占位物）而不是 `get_occupant()`
##   （只要一个）—— 现在两者返回的东西完全一样（占用表一格一个实体），
##   但业主第 27 轮预告了"同一个格子最多可以种植 4 个植物"，
##   那时**只有这一处与 `GridManager` 要改**，其余代码一行都不用动。
##   优先级清单（外壳 > 悬浮 > 主要 > 底座）在 `core/plant_layers.gd`。
##
##   为什么用 `has_method` 而不是类型判断：保持僵尸对植物类解耦（它只跟
##   "格位上那些能 `take_damage()` 的东西"打交道，见文件头）。
func _blocking_cell_occupant(grid_host):
	if grid_host == null or data == null:
		return null
	var cell := _front_cell(grid_host)
	if cell.x < 0:
		return null
	return _pick_bite_target(_occupants_in_cell(grid_host, cell))


## 某一格上的全部占位物（可能是空的数组）。
##
## 优先问 `occupants()`（第 27 轮新增的接口）；只有老宿主没实现它时才退回
## `get_occupant()` —— 这样"支持多株同格"这件事是**加接口**，不是改所有调用方。
func _occupants_in_cell(grid_host, cell: Vector2i) -> Array:
	if grid_host.has_method("occupants"):
		return grid_host.occupants(cell.x, cell.y)
	var single = grid_host.get_occupant(cell.x, cell.y)
	var result: Array = []
	if single != null:
		result.append(single)
	return result


## 从一格上的若干个占位物里挑出"僵尸先啃哪一个"。
##
## 判据两条（顺序有意）：
##   1. **只认"能被打、而且还活着"的对象**（用 `has_method` 而不是类型判断）。
##      ⚠ **必须判断还活着**（第 16 轮实测出的 bug）：植物被打死后，格位要到
##      `planting` 收到 `died` 回调才会释放；在那之前 `occupants()` 仍会返回
##      那株**已经死了**的植物。若不判断，僵尸会一直"啃"一具尸体而停在原地。
##   2. 活着的候选取**啃食优先级最高**的一株（`PlantLayers`：外壳 > 悬浮 > 主要 > 底座）。
##      现在每格最多一株，因此这一步是恒等变换。
##   3. **只啃"在它前方"的**（第 43 轮新增，判据见 `_occupant_is_ahead_of_front()`）：
##      滑板小鬼跳过的植物可能仍留在"前缘那一格"里，但已经在它**身后** —— 那种
##      不该再啃（否则一跳过去就回头啃，等于没跳）。
func _pick_bite_target(candidates: Array):
	var edible: Array = []
	for occupant in candidates:
		if occupant == null or not is_instance_valid(occupant):
			continue
		if not occupant.has_method("take_damage"):
			continue
		if occupant.has_method("is_alive") and not occupant.is_alive():
			continue
		if not _occupant_is_ahead_of_front(occupant):
			continue
		edible.append(occupant)
	if edible.is_empty():
		return null
	if edible.size() == 1:
		return edible[0]
	var ordered: Array = PlantLayers.sort_by_bite_priority(edible)
	return ordered[0]


## **这个占位物是不是在僵尸前方**（第 43 轮新增，判据见 `_pick_bite_target()`）。
##
## 参照点是**僵尸中心**（`_x`）而不是前缘（`front_x()`），这一点很关键：
## 僵尸"前缘刚跨进某一格"时就停下开啃，而植物中心通常还在前缘**之后**约 25 像素
## （僵尸半宽 9 + 植物半宽 16）。若用前缘当参照，那株正常的植物会被一并筛掉 ——
## 僵尸就永远不啃了。用中心当参照则两边都对：正常啃食时植物中心在前缘前 25 像素、
## 也在僵尸中心之前；被跳过去的植物则被甩到身后若干像素，正好被排除。
##
## 没有 `position` 的占位物（将来可能的非节点对象）一律**不筛**（返回 true），
## 保持"僵尸只跟格子里的东西打交道"的解耦。
func _occupant_is_ahead_of_front(occupant) -> bool:
	if not ("position" in occupant):
		return true
	var occupant_x := float(occupant.position.x)
	return float(facing) * (occupant_x - _x) > 0.0


## 啃食：每 `eat_interval_cs` 咬一口。
##
## **状态的影响按业主第 17 轮的规则**：寒冷让**攻击间隔 ×2**（也就是咬得更慢）。
## 第 16 轮的写法是"给累计时间乘一个 < 1 的倍率"（等价于间隔变长），
## 现在直接乘间隔 —— 这样"攻击间隔 ×2"这条规则在代码里就是字面意思，
## 而且与"移动速度 ×0.5"彻底分开（两者不再共用一个倍率）。
func _eat(cs: int) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = null
		return
	# `attack_interval_multiplier()` 在冻结时返回 INF，但冻结走不到这里
	# （`advance()` 已经用 `can_act()` 拦住了"常规行为"）。仍然显式判一次，
	# 这样将来若有人绕过 `advance()` 直接调 `_eat()` 也不会得到荒谬的间隔。
	var interval := _current_eat_interval_cs()
	_eat_timer_cs += cs
	while _eat_timer_cs >= interval:
		_eat_timer_cs -= interval
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return
		# 啃食伤害的**类型**由僵尸数据给出（业主：僵尸的啃食伤害默认为穿刺伤害）；
		# 第 43 轮起**数值**走 `_current_eat_damage()`（暴怒后 50 -> 75）。
		_target.take_damage(_current_eat_damage(), data.bite_damage_type, 0)
		ate.emit(self, _target)
		# 被啃的植物可能"反咬一口"（亡语：冰冻生菜）
		_take_eaten_reaction(_target)
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return


## 被啃的植物是否要对僵尸做什么（亡语 / 反击）。
##
## 判定交给**植物自己**（`Plant.take_eaten(source)`）：它知道自己的亡语是什么
## （冰冻生菜是"给啃它的敌人一场爆炸"），也知道要不要反击
## （第 49 轮：黄油毛茛"被啃一口 -> 朝这只僵尸脸上糊黄油"）。
##
## ⚠ 第 49 轮起**把"谁咬的"传过去**（`self`）：黄油毛茛的反击必须瞄准**这只**僵尸。
##   `take_eaten()` 的签名保持向后兼容（`source = null`），因此没有反击的植物一行都不用改。
## ⚠ 第 17 轮把"僵尸侧也有一份状态配置"（旧的 `eaten_condition`）**删掉了**：
##   状态是由**效应**（爆炸）造成的，不是僵尸的属性。见
##   `docs/GAME_DESIGN_DETAILED.md` 的"伤害类型本身不附加任何状态"原则。
func _take_eaten_reaction(plant_node) -> void:
	if plant_node == null or not is_instance_valid(plant_node):
		return
	if plant_node.has_method("take_eaten"):
		plant_node.take_eaten(self)


# ---------------------------------------------------------------------------
# 第 58 轮：火炭（烧烤僵尸 Barbecuing Zombie）
# ---------------------------------------------------------------------------
#
# ── 业主要求（原文）────────────────────────────────────────────────
#   *"他是初始时用铁钳拿着烧红的火炭……但是他遇到植物时不会进行常规的啃食攻击，
#   而是把火炭按在植物上，每33厘秒为一个攻击周期，每次攻击造成100点fire damage。
#   但是一旦烧烤僵尸受到任何 cold damage，或者进入 chilled 或 frozen 状态，
#   他的火炭就会被熄灭，火炭熄灭后不会自行复燃，火炭熄灭后他只能发动正常的和普通僵尸
#   一样的啃食攻击。对他造成 fire damage 会使其火炭复燃。"*
#
# ## 四条规则分别落在哪里 ───────────────────────────────────────────
# | 规则 | 落点 |
# |---|---|
# | 出场时火炭是亮的 | `setup()` 里 `_coal_lit = data.has_braised_coal` |
# | 遇植物不啃食、改按火炭 | `_tick_behavior()` 的 `_has_lit_coal()` 分支 |
# | 受到 cold 伤害 / 进入 chilled·frozen -> 熄灭且**不自行复燃** | `_update_coal_on_damage()` + `_update_coal_on_condition()` |
# | 受到 fire 伤害 -> 复燃 | `_update_coal_on_damage()` |
#
# ⚠ **"不自行复燃"是这一节最重要的约束**：全文件里点亮 `_coal_lit` 的地方
#   **只有两处**（`setup()` 的初始点亮、`take_damage()` 里 fire 伤害的复燃），
#   没有任何"过几秒自己烧回来"的路径。

## **这一只是否手持火炭**（数据字段的唯一读取入口）
func _has_coal() -> bool:
	return data != null and bool(data.has_braised_coal)


## **火炭现在是不是亮着的**（攻击分支的唯一判据）
func _has_lit_coal() -> bool:
	return _has_coal() and _coal_lit


## **火炭当前亮着吗**（调试 / 图鉴 / 自测读数用；只读，不改）
func is_coal_lit() -> bool:
	return _has_lit_coal()


## **火炭攻击**：每 `coal_attack_interval_cs` 把火炭按在植物上，造成 `coal_attack_damage`
## 点 `coal_damage_type` 伤害。
##
## ⚠ 与 `_eat()` **刻意平行但不共用**：两者都用"累加到间隔就出手"的写法，
##   但计时器不同（`_coal_timer_cs` vs `_eat_timer_cs`）、伤害类型不同、伤害值不同。
##   合共用一个计时器会让"火炭熄灭后接着啃食"时继承半截进度，手感不可预测。
## ⚠ **寒冷仍然让它变慢**：业主第 17 轮定的"寒冷 = 攻击间隔 ×2"是全局规则，
##   烧烤僵尸不该例外（`_coal_attack_interval_cs()` 与 `_current_eat_interval_cs()`
##   用**同一个**倍率函数，见下面）。
func _attack_with_coal(cs: int) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = null
		return
	var interval := _coal_attack_interval_cs()
	_coal_timer_cs += cs
	while _coal_timer_cs >= interval:
		_coal_timer_cs -= interval
		# ⚠ 火炭可能在**这一次等待期间**被熄灭了（例如被冰豌豆打中）：
		#   那就立刻交还给常规啃食，并且**不消耗**这一拍（业主没有规定这种情况，
		#   少打一下比凭空多打一下更合理 —— 熄灭火炭的那一击本身已经是玩家的回报）。
		if not _has_lit_coal():
			_coal_timer_cs = 0
			return
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return
		_target.take_damage(_coal_damage(), data.coal_damage_type, 0)
		ate.emit(self, _target)
		# 被"烧"的植物可能反咬一口（亡语：冰冻生菜 —— 它能给这只僵尸**降温**，
		# 那是第 17 轮"状态由效应给出"的又一处自然体现）
		_take_eaten_reaction(_target)
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return


## **火炭攻击的间隔**（寒冷 ×2 与常规啃食同一套规则）
func _coal_attack_interval_cs() -> int:
	var base: int = maxi(1, int(data.coal_attack_interval_cs))
	if _is_chilled():
		# ⚠ 与 `_current_eat_interval_cs()` **同一个**倍率常量（`EntityCondition`），
		#   而不是另抄一份 —— "寒冷让攻击变慢"在代码里就只有一处定义。
		base = int(round(float(base) * EntityCondition.CHILLED_ATTACK_INTERVAL_MULTIPLIER))
	return maxi(1, base)


## **火炭攻击的伤害值**
func _coal_damage() -> int:
	return maxi(0, int(data.coal_attack_damage))


## **受到伤害之后更新火炭**（`take_damage()` 的第 3 步调用；**只在真挨了一下时**调）。
##
## 两条规则（业主要求）：
##   * 受到**任何** `cold` 伤害 -> **熄灭**；
##   * 受到 `fire` 伤害 -> **复燃**。
##
## ⚠ 顺序有意：**先熄后点**。若同一击既是 cold 又是 fire（不可能，但数据脏时可能），
##   结果是"亮着" —— 与"火炭被火点着"这个物理直觉一致。
## ⚠ **免疫某类型时 `take_damage()` 会提前 return**，于是那一击**不算**"受到伤害"，
##   火炭也不会熄 —— 这与"被免疫的攻击没有真的打到你"一致。
func _update_coal_on_damage(damage_type: StringName) -> void:
	if not _has_coal():
		return
	var token := DamageTypes.normalize(damage_type)
	if token == DamageTypes.COLD:
		_coal_lit = false
		_coal_timer_cs = 0
	elif token == DamageTypes.FIRE:
		_coal_lit = true


## **进入 chilled / frozen 状态时熄灭火炭**（每步 `advance()` 调一次；**只在状态变化时**做事）。
##
## ⚠ 为什么每步都问而不是只在施加状态的那一刻：状态可能由**效应**（亡语爆炸、
##   冰冻生菜）施加，那条路径**不经过** `take_damage()` 的类型判断，
##   于是"进入 chilled 就熄灭"必须由"持续观察当前状态"来兜住
##   （`EntityCondition` 自己的规则，见 `core/entity_condition.gd`）。
func _update_coal_on_condition() -> void:
	if not _has_coal() or not _coal_lit:
		return
	if _is_chilled():
		_coal_lit = false
		_coal_timer_cs = 0


## **这只僵尸现在处于寒冷 / 冻结吗**（火炭熄灭的两条判据之一）
##
## ⚠ **两个状态都要查**，这是第 58 轮自测当场抓到的错：`CHILLED` 与 `FROZEN` 在
##   `core/entity_condition.gd` 里是**两个独立的状态**（冻结不会自动带上寒冷），
##   只判 `CHILLED` 会让"被冻住但没被冻冷"的烧烤僵尸的火炭**不熄**，
##   而业主要求的原话是"进入 chilled **或** frozen 状态，他的火炭就会被熄灭"。
##
## ⚠ 读的是**状态系统**（`EntityCondition`），因此"寒冷 / 冻结"这两个状态的全部规则
##   ——包括将来可能有的"抗寒冷"—— 只有 `core/entity_condition.gd` 一处定义。
func _is_chilled() -> bool:
	if EntityCondition.has(conditions, EntityCondition.CHILLED):
		return true
	return EntityCondition.has(conditions, EntityCondition.FROZEN)


# ---------------------------------------------------------------------------
# 内部：表现与生命周期
# ---------------------------------------------------------------------------

func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 名字走国际化键（11.1）；尺寸来自数据（`box_size()`：僵尸按体型枚举 / 覆写）
	if data != null:
		_visual.configure(PlaceholderVisual.CATEGORY_ZOMBIE, display_name(), data.box_size())
	add_child(_visual)
	# 生命值文字挂在同一个子节点上：它自己会在 `_draw()` 里调
	# `ui/creature_health_labels.gd` 的绘制函数（见那个文件的说明：
	# 用 `_draw()` 而不是 Label，是为了精确控制"外描边"与跟随世界缩放）。
	_attach_health_labels()
	_refresh_condition_visual()


## 生命值文字的绘制由一个轻量脚本承担（它与占位图形共用同一个节点？
## 不 —— 单独一个子节点更干净：占位图形将来会被真实美术替换掉，
## 而生命值文字要保留）。
func _attach_health_labels() -> void:
	var labels := HealthLabelNode.new()
	labels.name = "HealthLabels"
	labels.z_index = 5
	add_child(labels)


## 刷新占位图形的颜色（业主第 17 轮指定：寒冷 `#639bff`、冻结保持原色）
##
## 第 49 轮起这里还负责"黄油糊脸"的面部黄油（`_visual.buttered`）：
## 僵尸的脸在**朝向那一侧**（缺省朝左），因此把 `facing` 交给占位图形。
func _refresh_condition_visual() -> void:
	if _visual == null:
		return
	var signature := EntityCondition.describe(conditions)
	if signature == _last_condition_signature:
		return
	_last_condition_signature = signature
	_visual.buttered = EntityCondition.has(conditions, EntityCondition.BUTTERED)
	_visual.butter_face_side = float(facing)
	var base: Color = PlaceholderVisual.style_for(
		PlaceholderVisual.CATEGORY_ZOMBIE)["color"]
	_visual.fill_color = HealthLabels.color_for_condition(conditions, base)
	_visual.queue_redraw()
	_refresh_health_labels()


func _refresh_health_labels() -> void:
	var labels := get_node_or_null("HealthLabels")
	if labels != null:
		labels.queue_redraw()


## **立刻重画本只僵尸的全部显示**（第 24 轮新增）。
##
## 与 `Plant.refresh_display()` 完全对称（两者没有共同基类，因此各写一份）：
## 血条的显隐是**绘制时现算**的，所以开关一变就必须有人请求重画，否则要等到
## 下一次"血量变化"才会顺带刷新。详见 `gameplay/entities/plant.gd` 的同名函数。
func refresh_display() -> void:
	_refresh_health_labels()
	if _visual != null:
		_visual.queue_redraw()


## 报告一次命中给 UI（伤害数字 / 免疫提示）。用信号解耦：没人接也没关系。
##
## ⚠ 第 20 轮起信号带的是**报告字典**（`core/hit_report.gd`）而不是"伤害数值"：
## 因为"免疫"也要跳一个东西，而它不是数字。
func _report_hit(report: Dictionary) -> void:
	damaged.emit(self, report, damage_number_origin())


## **受到伤害时闪烁一下**（第 20 轮）。任何"真的挨了一下"的路径都要调它。
##
## 业主："无论伤害显示功能是否开启，它都会短暂地、柔和地闪烁一下。"
## 因此它与 `show_damage_numbers` 完全无关。
func flash_hit() -> void:
	_flash_age_cs = 0
	_apply_flash()


## 推进受击闪烁（由 `advance()` 调用）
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


## 伤害数字出现的世界坐标：身体**上缘再往上一点**，
## 这样数字不会压在生命值文字上（生命值在脚下）。
func damage_number_origin() -> Vector2:
	return position + Vector2(0.0, -box_size().y * 0.5 - 4.0)


## 生命值文字要用的数据（`ui/creature_health_labels.gd` 读它）。
## 返回的数组是**从上到下**：先护甲（蓝描边），最后本体（黑描边）。
func health_label_entries() -> Array:
	var entries: Array = []
	for armor in armors:
		if armor.is_alive():
			entries.append({
				"text": armor.health_text(),
				"outline": HealthLabels.ARMOR_OUTLINE_COLOR,
			})
	entries.append({
		"text": "%d/%d" % [health, max_health],
		"outline": HealthLabels.BODY_OUTLINE_COLOR,
	})
	return entries


func _die() -> void:
	# ⚠ 顺序有意（第 29 轮）：**先**把叶绿素掉出来，**再**发 `died`。
	#   因为 `died` 的接收方（`ZombieManager`）会立刻把这只僵尸从场上摘掉，
	#   而"它带了叶绿素"这件事必须在它还算"这一只"的时候报告出去。
	if carries_plant_food:
		carries_plant_food = false
		plant_food_dropped.emit(self, 1)
	died.emit(self)
	queue_free()