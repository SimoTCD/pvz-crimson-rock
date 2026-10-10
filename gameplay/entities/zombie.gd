extends Node2D

## 僵尸实体（路线图 D1 + D2；第 17 轮补上**防具**与**状态显示**）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 记住自己用的是哪份 `ZombieData`、在哪一行、当前 x 坐标；
##   2. **沿所在行向左移动**（速度 = `move_speed_px_per_cs` × 状态倍率 × 厘秒数）；
##   3. **啃食**正前方的植物：停下、按啃食间隔反复造成 `eat_damage`（默认穿刺伤害）；
##   4. 持有生命值，用 `core/damage.gd` 结算受到的伤害（3.1 / 3.3）；
##   5. 持有**状态表**（寒冷 / 冻结，规则见 `core/entity_status.gd`）；
##   6. 持有**防具实例**（第 17 轮）：每件防具各自独立生命值，先扣防具再扣本体；
##   7. 走到草坪最左侧时先问**小推车**，再由管理器判定失败（7.2 / 13 节的预留接口）。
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
const Damage = preload("res://core/damage.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const EntityStatus = preload("res://core/entity_status.gd")
const HealthLabels = preload("res://ui/creature_health_labels.gd")
## 生命值文字的绘制节点（见文件末尾的说明：它单独一个节点，因为真实美术
## 接入后占位图形会被替换掉，而生命值文字要保留）
const HealthLabelNode = preload("res://ui/creature_health_label_node.gd")
## 一次命中要显示什么（伤害数字 / 免疫提示），见第 20 轮
const HitReport = preload("res://core/hit_report.gd")
## 受击闪烁的计时规则（第 20 轮）
const HitFlash = preload("res://ui/hit_flash.gd")

## 死亡（参数是自己）。管理器收到后从列表里移除。
signal died(zombie)

## 啃食了一口植物（参数：僵尸、被啃的植物节点）。供调试读数与将来的音效用。
signal ate(zombie, plant)

## 走到了草坪最左侧（参数：自己）。管理器收到后先问小推车，再判定失败。
##
## 这就是 7.2 / 13 节要求的"**僵尸触发最左侧 → 先询问小推车是否处理 → 再判定失败**"
## 的接入点：僵尸只负责"报告我过线了"，做什么决定由管理器（战斗流程）来做。
signal reached_left_edge(zombie)

## 一件防具被打爆（参数：僵尸、防具实例）。3.6：被打爆后**永久丢失**。
signal armor_destroyed(zombie, armor_instance)

## 受到伤害（参数：僵尸、结算后的伤害、伤害类型、世界坐标）。
## 第 17 轮的伤害数字显示用它——**用信号而不是直接调用 UI**，
## 这样"僵尸"不必知道"伤害数字存在"（UI 可以由任何人接上，也可以没人接）。
signal damaged(zombie, report: Dictionary, world_pos: Vector2)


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
	## 防具分类（ArmorData.slot：0 = helmet / 1 = shield / 2 = special）
	var slot: int = 0
	## 防护方向（ArmorData.guard_direction：0 = none / 1 = left / … / 4 = all）
	var guard_direction: int = 4

	func is_alive() -> bool:
		return health > 0

	## 血条文字。业主指定的格式与本体生命值一致：`当前/上限`。
	func health_text() -> String:
		return "%d/%d" % [health, max_health]


## 这一株僵尸用的数据（ZombieData）
var data: Resource = null
## 所在行（地格坐标的 y，见 1.1.1）。僵尸整行只走这一行。
var row: int = -1

var health: int = 0
var max_health: int = 0

## 状态表（`core/entity_status.gd`）：状态 -> 剩余厘秒。
## 注意"不在表里"就等于"不处于该状态"（到期的状态会被删掉，而不是留 0）。
var status: Dictionary = EntityStatus.new_status()

## **防具实例列表**（顺序 = 数据里的顺序，靠前的先承伤）。
## 首批只有一件头盔，所以"第一个活着的防具承伤"就等价于"先打头盔"。
var armors: Array = []

## 已经过线的僵尸不再移动、不再重复发信号（但还站着，直到被打死或被清场）
var crossed_left_edge: bool = false

var _x: float = 0.0
## 当前正在啃的植物（null = 没在啃，正常前进）
var _target = null
## 距离下次啃食还有多少厘秒（**按攻击间隔累计**，见 `_eat()`）
var _eat_timer_cs: int = 0
var _visual = null
## 受击闪烁已经过去多少厘秒；**-1 表示当前没有在闪**（第 20 轮）
var _flash_age_cs: int = -1
## 上一次记录的状态组合（只在变化时刷新占位图形的颜色）
var _last_status_signature: String = ""


## 在 `add_child()` **之前**调用：只记数据与行。
func setup(zombie_data: Resource, row_index: int) -> void:
	data = zombie_data
	row = row_index
	max_health = data.health if data != null else 0
	health = max_health
	status = EntityStatus.new_status()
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
	if EntityStatus.move_speed_multiplier(status) <= 0.0:
		return 0.0
	return -float(data.move_speed_px_per_cs)


func health_ratio() -> float:
	if max_health <= 0:
		return 0.0
	return clampf(float(health) / float(max_health), 0.0, 1.0)


## 当前中心 x
func x() -> float:
	return _x


## 碰撞箱（占位图形尺寸也用它）。僵尸的尺寸来自数据（体型枚举或覆写）。
func box_size() -> Vector2:
	if data == null:
		return Vector2.ZERO
	return data.box_size()


## 前缘（左边缘）的 x
func front_x() -> float:
	return _x - box_size().x * 0.5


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
##      而"被打在防具身上"同样是"这个生物受到了火焰伤害"。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0) -> int:
	if not is_alive():
		return 0
	# 0) 无敌：伤害被直接丢弃（第 18 轮）。注意它发生在**任何**计算之前，
	#    因此也不存在"溢出伤害"的问题（业主已明确这一点），也不报告任何东西。
	if not EntityStatus.can_be_damaged(status):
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
	EntityStatus.on_damage_taken(status, damage_type)

	# 2) 依次经过每一件活着的防具，超出其剩余生命值的部分继续往下走
	#
	# 注：这里的各段扣减只用于**记账**（血量 / 防具耐久）。
	# "显示多少"由下面 `_report_hit(HitReport.damage(actual, ...))` 决定，与溢出无关。
	var removed := actual
	for armor_instance in _alive_armors_in_order():
		if removed <= 0:
			break
		var layered := Damage.resolve(
			removed, damage_type, resistance_penetration, armor_instance.data)
		if layered <= 0:
			continue
		var taken: int = mini(layered, armor_instance.health)
		armor_instance.health -= taken
		removed -= taken
		if not armor_instance.is_alive():
			armor_destroyed.emit(self, armor_instance)

	# 3) 剩下的进本体
	var body_damage := maxi(0, removed)
	if body_damage > 0:
		health = maxi(0, health - body_damage)   # 3.1：降至 0 或以下即死亡
	# 显示用的是"这一击造成的伤害"（业主第 20 轮），不是真实扣掉的耐久
	_report_hit(HitReport.damage(actual, damage_type))
	_refresh_health_labels()
	if health <= 0:
		_die()
	return actual


## **赋予状态**（业主说的"可以反复调用的行为"）。
## 规则（不叠加、取较高值、时间到自动解除）全部在 `core/entity_status.gd`。
## 返回赋予后的剩余厘秒。
func apply_status(condition: StringName, duration_cs: int) -> int:
	var left := EntityStatus.apply(status, condition, duration_cs, self)
	_refresh_status_visual()
	return left


## 一次性赋予多个状态（一场爆炸常同时给冻结与寒冷，见冰冻生菜）。
func apply_statuses(entries) -> void:
	EntityStatus.apply_many(status, entries, self)
	_refresh_status_visual()


func has_status(condition: StringName) -> bool:
	return EntityStatus.has(status, condition)


## **能不能进行常规行为**（攻击）。冻结 -> 不能。见 `core/entity_status.gd`。
func can_act() -> bool:
	return EntityStatus.can_act(status)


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
	if cs <= 0 or not is_alive() or grid_host == null:
		return

	# ⚠ **顺序很重要**（第 16 轮实测出的 bug）：先读"本步生效的状态规则"，
	# 再倒数状态计时器。反过来写会让状态**少生效 1 厘秒**。
	var move_scale := EntityStatus.move_speed_multiplier(status)

	if EntityStatus.can_act(status):
		_tick_behavior(cs, grid_host, move_scale)

	# 最后才倒数状态（本步已经按上面的倍率结算过了）
	EntityStatus.tick(status, cs)
	_refresh_status_visual()
	# 受击闪烁（第 20 轮）：纯表现，放在最后推进
	_tick_flash(cs)


## 常规行为（僵尸目前有且只有一种：攻击 = 啃食）
func _tick_behavior(cs: int, grid_host, move_scale: float) -> void:
	# 1) 先看正前方有没有能啃的植物
	var target = _blocking_cell_occupant(grid_host)
	if target != _target:
		# 换目标（或目标消失）时重置啃食计时：新目标要重新咬第一口。
		_target = target
		_eat_timer_cs = 0

	if _target != null:
		_eat(cs)
		return

	# 2) 没有目标就向左走
	if crossed_left_edge:
		return
	var step := 0.0
	if data != null:
		step = float(data.move_speed_px_per_cs) * move_scale * float(cs)
	_x -= step
	_apply_position()
	_check_left_edge(grid_host)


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
	return "%s row=%d x=%.1f hp=%d/%d armors[%s] status=%s" % [
		id_text, row, _x, health, max_health, armor_text.strip_edges(),
		EntityStatus.describe(status)]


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
		instance.slot = armor_data.slot
		instance.guard_direction = armor_data.guard_direction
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


## 前缘越过草坪左边缘 -> 报告一次，然后**停下**（等战斗流程决定：小推车 or 失败）。
func _check_left_edge(grid_host) -> void:
	if crossed_left_edge:
		return
	var lawn_left: float = grid_host.grid.origin.x
	if front_x() <= lawn_left:
		crossed_left_edge = true
		reached_left_edge.emit(self)


# ---------------------------------------------------------------------------
# 内部：攻击（啃食）
# ---------------------------------------------------------------------------

## 前缘所在格子上有没有植物。没有则返回 null。
func _blocking_cell_occupant(grid_host):
	if grid_host == null or data == null:
		return null
	var cell: Vector2i = grid_host.grid.world_to_cell(Vector2(front_x(), position.y))
	if cell.x < 0:
		return null
	var occupant = grid_host.get_occupant(cell.x, cell.y)
	if occupant == null:
		return null
	# 只认"能被打、而且还活着"的对象（植物）。
	# 用 has_method 而不是类型判断，保持僵尸对植物类解耦。
	if not occupant.has_method("take_damage"):
		return null
	# ⚠ **必须判断还活着**（第 16 轮实测出的 bug）：植物被打死后，格位要到
	# `planting` 收到 `died` 回调才会释放；在那之前 `get_occupant()` 仍会返回
	# 那株**已经死了**的植物。若不判断，僵尸会一直"啃"一具尸体而停在原地。
	if occupant.has_method("is_alive") and not occupant.is_alive():
		return null
	return occupant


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
	var multiplier := EntityStatus.attack_interval_multiplier(status)
	# `attack_interval_multiplier()` 在冻结时返回 INF，但冻结走不到这里
	# （`advance()` 已经用 `can_act()` 拦住了"常规行为"）。仍然显式判一次，
	# 这样将来若有人绕过 `advance()` 直接调 `_eat()` 也不会得到荒谬的间隔。
	var interval: int = maxi(1, data.eat_interval_cs)
	if is_finite(multiplier):
		interval = maxi(1, int(round(float(data.eat_interval_cs) * multiplier)))
	_eat_timer_cs += cs
	while _eat_timer_cs >= interval:
		_eat_timer_cs -= interval
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return
		# 啃食伤害的**类型**由僵尸数据给出（业主：僵尸的啃食伤害默认为穿刺伤害）
		_target.take_damage(data.eat_damage, data.bite_damage_type, 0)
		ate.emit(self, _target)
		# 被啃的植物可能"反咬一口"（亡语：冰冻生菜）
		_take_eaten_reaction(_target)
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return


## 被啃的植物是否要对僵尸做什么（亡语效果）。
##
## 判定交给**植物自己**（`Plant.take_eaten()`）：它知道自己的亡语是什么
## （冰冻生菜是"给啃它的敌人一场爆炸"）。
## ⚠ 第 17 轮把"僵尸侧也有一份状态配置"（旧的 `eaten_status`）**删掉了**：
##   状态是由**效应**（爆炸）造成的，不是僵尸的属性。见
##   `docs/GAME_DESIGN_DETAILED.md` 的"伤害类型本身不附加任何状态"原则。
func _take_eaten_reaction(plant_node) -> void:
	if plant_node == null or not is_instance_valid(plant_node):
		return
	if plant_node.has_method("take_eaten"):
		plant_node.take_eaten()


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
	_refresh_status_visual()


## 生命值文字的绘制由一个轻量脚本承担（它与占位图形共用同一个节点？
## 不 —— 单独一个子节点更干净：占位图形将来会被真实美术替换掉，
## 而生命值文字要保留）。
func _attach_health_labels() -> void:
	var labels := HealthLabelNode.new()
	labels.name = "HealthLabels"
	labels.z_index = 5
	add_child(labels)


## 刷新占位图形的颜色（业主第 17 轮指定：寒冷 `#639bff`、冻结保持原色）
func _refresh_status_visual() -> void:
	if _visual == null:
		return
	var signature := EntityStatus.describe(status)
	if signature == _last_status_signature:
		return
	_last_status_signature = signature
	var base: Color = PlaceholderVisual.style_for(
		PlaceholderVisual.CATEGORY_ZOMBIE)["color"]
	_visual.fill_color = HealthLabels.color_for_status(status, base)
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
	died.emit(self)
	queue_free()