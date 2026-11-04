extends Node

## 种植规则与冷却（路线图 B3 的**规则部分**，与卡槽 UI 无关）。
##
## ── 一条种植请求要过哪几关 ──────────────────────────────────
##   1. 植物数据有效？（**两种消耗至少有一种**；第 34 轮起不再看 `sun_cost > 0`，
##      因为樱桃炸弹不花阳光、只花叶绿素 —— 见 `PlantData.is_valid_for_planting()`）
##   2. 目标格在草坪内？
##   3. 目标格**放得下这一株**吗？（第 28 轮起是**分层**判据：同层已有植物就放不下，
##      每格最多 4 株 —— 见 `cell_accepts()`）。
##      ⚠ **第 45 轮起这里多了一个分支**：这一格放不下 A、但 A 能和格子上的某一株
##      融合时，这次种植是**合法**的（不报"格子已占"）—— 见 `plantability()` 与
##      `fusion_preview()`。融合不匹配 / 产物被拦时仍按"格子已占"处理。
##   4. 该植物不在冷却中？**这一关的使用次数还没用完**？（第 34 轮新增第 4b 条）
##   5. 阳光 / 叶绿素够？
##   全部通过才扣资源、进冷却、记一次使用、占格、生成植物实体。
##
## ── 失败原因的返回形式 ──────────────────────────────────────
##   `plantability()` 返回的是**国际化键**（11.1），不是给玩家看的文字；
##   由调用方（卡槽 UI / 将来的选卡界面）用 `tr()` 翻出来显示。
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
##   ⚠ `cooldown_cs = 0`（或常量名 `&"none"`）表示**不受冷却限制**
##     （第 34 轮成了缺省值；奇兵植物就是它）。
##     第 35 轮起这个字段还可以写成 `&"fast"` 这样的**常量名**，
##     因此本文件一律通过 `PlantData.resolved_cooldown_cs()` 读它
##     （"数字 / 常量名"的唯一消化点是 `core/cooldowns.gd`）。
##
##     那"不带卡槽"的调用（调试直接生成、无头自测、将来的脚本效果）怎么办：
##     传 `card_slot = -1`（缺省），这时退化成"按植物 id 记" ——
##     与第 23 轮之前的行为完全一致，于是那些路径一行都不用改。
##
##     键是**字符串**（`"slot:0"` / `"plant:cabbagepult"`）而不是混用 int 与 StringName：
##     混用键在字典里能跑，但 `describe()` 的读数与将来的存档都会变得难以阅读。
##
## ── 每关使用次数（第 34 轮新增）──────────────────────────────
##   与冷却**同一个键**（`"slot:N"` / `"plant:id"`），理由与冷却完全一样：
##   "同一株植物带两张卡"时两张卡各自算次数。业主对冷却的要求是
##   *"每张卡的冷却时间独立计算"*，次数没有另说，于是沿用同一条口径
##   （两处用同一个键还有额外的好处：`describe()` 与将来的存档都只需要一套键）。
##
##   生效的上限 = `LevelData.resolved_plant_use_limit(PlantData.use_limit_per_level)`
##   （倍率 -> 取整 -> 加额外次数，**不受限制的植物原样返回 -1**）。
##
## ── 叶绿素的第二个用途：喂植物（第 34 轮新增）────────────────
##   见 `feed_plant_food()`。它同样住在这里，因为"一格里有哪些植物"只有本类与
##   `GridManager` 知道；而"玩家手里是不是举着叶绿素"是 UI 状态，留在 Battle 里。
##
## ── 融合（第 45 轮接入）──────────────────────────────────────
##   业主原话（第 45 轮）：*"当玩家尝试把一个植物A种植在已有另一个植物B的地块上时，
##   如果植物可以形成融合，那么A在卡槽里会被正常消耗（正常消耗阳光、叶绿素、使用次数，
##   正常进行冷却），但是A不会被种植到场上，而是将B立即变形成为另一种植物C
##   （B的类似于土豆地雷、冰冻生菜这种的死亡效果不会触发），前提是A和B可以形成一个
##   融合配方。这就是融合。融合的配方是无序的，正向和逆向都可以。"*
##
##   落点只有三处（都在本文件内，其余文件不认识融合）：
##     · `plantability()`：先问一句"会不会融合"，会 -> 不报"格子已占"；
##     · `plant()`：判定融合 -> 校验 -> 按**普通种植的同一套顺序**扣费/冷却/次数
##       -> `_transform_plant()`（B 退场、C 登场）；
##     · `fusion_preview()`：**判定只有这一处**（配方、产物解锁/禁用、层位放得下）。
##   配方表与"产物能不能用"的判断在 `core/fusion.gd`（唯一查找层）。
##   ⚠ **B 不算死亡**：不发 `died`、不结算亡语（见 `_transform_plant()` 的注释）。
##
##   明确**不做**的：不管 UI、不管阳光怎么来、不自己查配方表。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Plant = preload("res://gameplay/entities/plant.gd")
## 植物分层的清单（第 28 轮）：判据是"这一层空着吗、每格最多 4 株"
const PlantLayers = preload("res://core/plant_layers.gd")
## 植物类型的清单（第 34 轮）：判据是"可自由种植吗"
const PlantTypes = preload("res://core/plant_types.gd")
## 叶绿素的记账处（第 34 轮）：种植奇兵植物与喂植物都花它
const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## **融合系统的唯一查找层**（第 45 轮）：无序配方 + "产物是否解锁 / 本关是否禁用"
const Fusion = preload("res://core/fusion.gd")
## 玩家档案的来源（第 45 轮）：判断"产物 C 解锁了没有"要用它。
## ⚠ 与 `Battle.active_profile()` **同一个来源**（都是 `ProfileManager.active()`），
##   但本文件不依赖 Battle —— 种植规则层不该认识战斗场景。
const ProfileManager = preload("res://core/profile_manager.gd")
## **玩法功能记号**（第 58 轮：融合种植功能没解锁时不能融合）
const Unlocks = preload("res://core/unlocks.gd")

## 种植成功（参数：植物节点、它用的数据）
signal planted(plant, data)

## **融合成功**（第 45 轮；参数：原来的那一株 B、新的那一株 C、C 的数据）。
## 供自测 / 调试读数使用。正式玩法里没有接收方（卡槽 UI 靠 `plant()` 的返回值）。
signal fused(old_plant, new_plant, new_data)

## 喂叶绿素成功（参数：这一格上的**受惠植物**列表、这一格的坐标）。
## 供调试读数、将来的音效与自测使用。
signal plant_food_fed(plants: Array, cell: Vector2i)

## 失败原因（国际化键，见 docs/GAME_DESIGN_DETAILED.md 11.1）
const KEY_INVALID_PLANT := "ui.planting.invalid_plant"
const KEY_INVALID_CELL := "ui.planting.invalid_cell"
const KEY_CELL_OCCUPIED := "ui.planting.cell_occupied"
const KEY_COOLING := "ui.planting.cooling"
const KEY_NOT_ENOUGH_SUN := "ui.planting.not_enough_sun"
## **这一关的使用次数已经用完**（第 34 轮新增）
const KEY_NO_USES_LEFT := "ui.planting.no_uses_left"
## **叶绿素不足**（第 34 轮新增）
const KEY_NOT_ENOUGH_PLANT_FOOD := "ui.planting.not_enough_plant_food"
## **这一格没有可以喂叶绿素的植物**（第 34 轮新增）
##   三种情形共用它：这一格没有植物 / 这一格的植物都没有叶绿素效果 /
##   它们全都在引信里。对玩家来说这三件事的结论一样（"喂不了"），
##   而"为什么喂不了"属于提示文本的细度问题，等真的有需要再细分。
const KEY_NO_PLANT_FOOD_TARGET := "ui.planting.no_plant_food_target"

## `card_slot` 的缺省值：**没有卡槽**（按植物 id 记冷却 / 次数，见文件头）
const NO_CARD_SLOT := -1

var _grid_manager = null
var _plant_layer = null
var _sun_energy = null
## 这一关的数据（第 34 轮注入）：使用次数修正要从它读。
## 为 null 时所有修正按"关卡字段表的缺省值"处理（倍率 1、额外 0），
## 因此无头自测不注入关卡也能跑。
var _level = null
## 叶绿素的记账处（第 34 轮注入；为 null 时"要花叶绿素的植物"一律种不下去）
var _plant_food = null

## 场上所有活着的植物（死亡时移除）。
## 用它来响应"草坪位置变了"——第 15 轮实测的错位 bug：网格平移后植物还停在旧坐标。
var _plants: Array[Node] = []

## 冷却键 -> 剩余冷却（厘秒）。键见文件头（`"slot:N"` 或 `"plant:id"`）。
var _cooldowns: Dictionary = {}
## 使用次数键 -> 这一关已经用掉几次（第 34 轮）。键与冷却**完全相同**（见文件头）。
var _uses_used: Dictionary = {}


func setup(grid_manager, plant_layer, sun_energy, level = null, plant_food = null) -> void:
	_grid_manager = grid_manager
	_plant_layer = plant_layer
	_sun_energy = sun_energy
	_level = level
	_plant_food = plant_food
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
## ⚠ 卡槽序号 = **数组下标 + 卡槽基数**（第 24 / 34 轮）：调用方给的就是"这一局带了
##   哪几张卡"的**顺序**，而那个顺序正是卡槽的显示顺序 / 冷却的键。
##   第 34 轮起有两列卡槽（左边的普通植物、右边的奇兵植物），
##   因此每列带一个**基数**（`slot_base`），两列的序号不会撞在一起
##   （见 `ui/seed_pack.gd` 的 `SLOT_BASE_LEFT` / `SLOT_BASE_RIGHT`）。
func seed_initial_cooldowns(cards: Array, slot_base: int = 0) -> void:
	for i in cards.size():
		var data = cards[i]
		# ⚠ 第 35 轮：冷却可以写成常量名（`&"fast"`），因此一律走
		#   `resolved_cooldown_cs()` —— 它是"数字 / 常量名"的唯一消化点。
		var total_cs := 0
		if data != null:
			total_cs = int(data.resolved_cooldown_cs())
		if data == null or total_cs <= 0:
			continue
		var progress := clampf(float(data.cooldown_initial_progress), 0.0, 1.0)
		var remaining := int(round(float(total_cs) * (1.0 - progress)))
		var key := _cooldown_key(data, slot_base + i)
		if remaining > 0:
			_cooldowns[key] = remaining
		else:
			# 1.0 = 开局就能种：确保字典里没有残留
			_cooldowns.erase(key)


## **开出这一局的"使用次数账户"**（第 34 轮新增）。
##
## 与 `seed_initial_cooldowns()` 同一套：每张卡一个账户（键 = 卡槽），
## 一开始"已用 0 次"。因此它其实只是把计数器建出来，让 `describe()` / 调试读数
## 从第一帧起就能列出"这一关每种植物能种几次、还能种几次"。
##
## ⚠ 也**必须**给"不受限制"的植物建账户吗？不必 —— `uses_remaining()` 对
##   `limit < 0` 直接返回 -1（不受限制），不需要字典里有一项。
##   因此这里只为"受限制"的卡建账户（业主的表：奇兵植物受次数限制）。
func seed_use_limits(cards: Array, slot_base: int = 0) -> void:
	for i in cards.size():
		var data = cards[i]
		if data == null:
			continue
		if effective_use_limit(data, slot_base + i) < 0:
			continue
		var key := _cooldown_key(data, slot_base + i)
		if not _uses_used.has(key):
			_uses_used[key] = 0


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
	if data == null:
		return 0.0
	var total_cs := int(data.resolved_cooldown_cs())
	if total_cs <= 0:
		return 0.0
	return clampf(float(cooldown_remaining_cs(data, card_slot)) / float(total_cs),
		0.0, 1.0)


func is_off_cooldown(data: Resource, card_slot: int = NO_CARD_SLOT) -> bool:
	return cooldown_remaining_cs(data, card_slot) <= 0


# ---------------------------------------------------------------------------
# 每关使用次数（第 34 轮新增）
# ---------------------------------------------------------------------------
##
## 键与冷却**完全相同**（见文件头），因此"同一株植物的两张卡各自算次数"。
##
## "这一关的上限是多少"只有一个实现（`LevelData.resolved_plant_use_limit()`），
## 本文件只负责"数用了几次、还剩几次"。

## **这一关这一张卡能种几次**（`-1` = 不受限制）。
##
## 数据里写的是 `PlantData.use_limit_per_level`（基础值），
## 关卡可以在它之上做"乘倍率 + 加额外次数"的修正（按难度分化）——
## 而**不受限制（负数）的植物不参与任何修正**（业主："这不应影响不受使用次数限制的植物"）。
func effective_use_limit(data: Resource, card_slot: int = NO_CARD_SLOT) -> int:
	if data == null:
		return -1
	var base: int = int(data.use_limit_per_level)
	if _level == null:
		# 没注入关卡（无头单测 / 调试直接生成）：按字段表缺省值（倍率 1、额外 0）处理，
		# 因此结果就是基础值 —— 不引入任何隐藏的魔法。
		return base
	return int(_level.resolved_plant_use_limit(base))


## 这一关这一张卡**已经用掉几次**
func uses_used(data: Resource, card_slot: int = NO_CARD_SLOT) -> int:
	if data == null:
		return 0
	return int(_uses_used.get(_cooldown_key(data, card_slot), 0))


## **还能种几次**：`-1` = 不受限制；`0` = 这一关不能再种了。
func uses_remaining(data: Resource, card_slot: int = NO_CARD_SLOT) -> int:
	var limit := effective_use_limit(data, card_slot)
	if limit < 0:
		return -1
	return maxi(0, limit - uses_used(data, card_slot))


## 还有次数吗（不受限制时恒为 true）
func has_uses_left(data: Resource, card_slot: int = NO_CARD_SLOT) -> bool:
	var remaining := uses_remaining(data, card_slot)
	return remaining != 0


## **把某一株的使用次数补满 / 清空**（调试用；正式玩法里没有调用方）。
## 与 `finish_all_cooldowns()` 同一类：它是**瞬时效果**，不改规则本身。
func reset_all_uses() -> int:
	var cleared := _uses_used.size()
	_uses_used.clear()
	return cleared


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
##
## ⚠ **第 45 轮：融合分支必须先于"格子已占"的失败判定**。
##   这一格虽然按分层规则放不下 A，但如果 A 能和格子上的某一株融合，这次种植
##   就是**合法**的，于是继续往下查卡牌本身（冷却 / 次数 / 资源够不够）。
##   配方不匹配、产物被本关禁用、产物未解锁、或者替换后 C 的层位放不下时，
##   `fusion_preview()` 返回空 -> 仍然报 `KEY_CELL_OCCUPIED`（Lead 的裁决：
##   那几种情形一律按"这一格已经被占用"处理，且**不消耗任何东西**）。
func plantability(data: Resource, cell: Vector2i, card_slot: int = NO_CARD_SLOT) -> String:
	if data == null or not data.is_valid_for_planting():
		return KEY_INVALID_PLANT
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return KEY_INVALID_CELL
	# ⚠ 第 58 轮：**裸泥土地上不能种植物**（业主：*"教程-1 的地图只启用中间1 行草坪
	#   （其余4 行草坪为裸泥土地）"*）。
	#   判据 = `LevelData.is_lawn_row()`（唯一读取入口），放在"格子是否合法"之后、
	#   "这一格放不放得下"之前 —— 于是点裸泥土地与点网格外**同一条反馈**
	#   （`KEY_INVALID_CELL`），不需要新增一条文案键。
	#   ⚠ `_level == null`（自测的替身关卡 / 无头自检）时不拦：
	#     那时没有"裸泥土地"这个概念，第 42 轮之前的行为逐字不变。
	if _level != null and _level.has_method("is_lawn_row") \
			and not bool(_level.is_lawn_row(cell.y)):
		return KEY_INVALID_CELL
	if not cell_accepts(data, cell):
		if fusion_preview(data, cell).is_empty():
			return KEY_CELL_OCCUPIED
	return card_block_reason(data, card_slot)


## 这一格**能不能放下**这株植物（第 27 轮抽出的唯一入口；第 28 轮真正用上了）。
##
## ── 判据（第 28 轮起是"分层"的；第 34 轮最前面多了"可自由种植"）──
##   **第 34 轮第一闸**：`PlantData.is_free_planting()` 为 true 的植物
##   **在任何地形上都能种，也无论上面是否已经有别的植物**（业主的原话）——
##   因此它**直接通过**，连"每格最多 4 株"都不看。樱桃炸弹就是它。
##
##   其余植物按第 28 轮的规则：
##     · 每格最多 `PlantLayers.MAX_PER_CELL`（4）株；
##     · **每一层最多一株** —— 同层已经有植物了就放不下（`plant_layer` 的清单
##       与啃食优先级见 `core/plant_layers.gd`）。
##   于是"普通植物 + 南瓜头"可以同格（主要 + 外壳），两株普通植物不行（都是主要）。
##
## ⚠ 判据只有这一个落点：种植流程（`plant()`）、卡槽 UI、失败提示都走它，
##   所以改规则不必碰那三处。
func cell_accepts(data: Resource, cell: Vector2i) -> bool:
	if data != null and data.is_free_planting():
		return true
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
##
## 检查顺序（第 34 轮）：数据有效 -> 冷却 -> **每关次数** -> 资源够不够。
## 把次数放在资源之前，是因为"这一关不许再用了"是**规则性**的（玩家再等多久都没用），
## 而"阳光不够"是**暂时**的 —— 先报前者对玩家更有用。
func card_block_reason(data: Resource, card_slot: int = NO_CARD_SLOT) -> String:
	if data == null or not data.is_valid_for_planting():
		return KEY_INVALID_PLANT
	if not is_off_cooldown(data, card_slot):
		return KEY_COOLING
	if not has_uses_left(data, card_slot):
		return KEY_NO_USES_LEFT
	if not _can_afford(data):
		return _afford_failure_key(data)
	return ""


## **两种资源够不够**（第 34 轮：阳光与叶绿素可以同时要）。
func _can_afford(data: Resource) -> bool:
	if data.has_sun_cost() and (_sun_energy == null or not _sun_energy.can_afford(data.sun_cost)):
		return false
	if data.has_plant_food_cost() \
			and (_plant_food == null or not _plant_food.can_afford(data.plant_food_cost)):
		return false
	return true


## 买不起时该报哪一个键（只报**真的缺的那一种**）
func _afford_failure_key(data: Resource) -> String:
	if data.has_sun_cost() and (_sun_energy == null or not _sun_energy.can_afford(data.sun_cost)):
		return KEY_NOT_ENOUGH_SUN
	return KEY_NOT_ENOUGH_PLANT_FOOD


func card_ready(data: Resource, card_slot: int = NO_CARD_SLOT) -> bool:
	return card_block_reason(data, card_slot) == ""


## 尝试种植。**成功时返回"真的种到场上的那一株"**，失败返回 null（不改动任何状态）。
##
## ⚠ **第 45 轮：返回值语义**（卡槽 UI 依赖它 —— `ui/seed_pack.gd::try_plant()`
##   只在非 null 时才取消选中）：
##     · 普通种植 -> 返回**新建的 A**（与第 13~44 轮一致）；
##     · 融合     -> 返回**新的产物 C**（A 被消耗掉、不在场上）；
##     · 失败     -> null。
##   因此"非 null = 这一次种植成功（该扣的都扣了）"这条语义没有变。
##
## ── 扣费顺序（第 34 轮）────────────────────────────────────
##   两种资源**都先扣阳光再扣叶绿素**，而且两次扣费都在**所有校验通过之后**
##   （`plantability()` 已经把"够不够"查过了）。第二次扣费万一失败（理论
##   不可能：同一步里没有别人花叶绿素）就**把阳光退回去** —— 宁可多写三行，
##   也不要留下"阳光扣了、植物没种下"这种玩家看得见的账目错乱。
##
## ── 融合的顺序（第 45 轮）──────────────────────────────────
##   先判定"这一格会不会融合"，会则走 `_plant_by_fusion()`：**先按普通种植的
##   同一套顺序**扣费 / 冷却 / 记次数（记的是 A 的账），然后才让 B 退场、C 登场
##   （C 的任何资源 / 冷却都不扣）。两步之间没有任何可失败点，因此不会出现
##   "扣了 A 的资源但没融合"。
func plant(data: Resource, cell: Vector2i, card_slot: int = NO_CARD_SLOT) -> Node:
	if plantability(data, cell, card_slot) != "":
		return null

	var fusion := fusion_preview(data, cell)
	if not fusion.is_empty():
		return _plant_by_fusion(data, cell, card_slot, fusion)

	var plant_instance := _create_plant(data, cell)
	# 两种资源（第 34 轮：奇兵植物只花叶绿素，樱桃炸弹就是这样）
	_spend_costs(data)
	_start_cooldown(data, card_slot)
	_record_use(data, card_slot)
	_grid_manager.occupy(cell.x, cell.y, plant_instance)
	planted.emit(plant_instance, data)
	return plant_instance


## 建一株**全新的**植物实例：命名 -> `setup()` -> 接 `died` -> 入树 -> 注入阳光系统。
##
## 只做"造一株新植物"这一件事：**不扣任何资源、不占格位、不发 `planted`**
## （那几件事的先后顺序在普通种植与融合里不同，由调用方按各自的顺序做）。
## 它是"新植物实体怎么诞生"的**唯一实现** —— 融合产物 C 必须与普通种下的植物
## 在结构上完全一致（5.3：融合植物本质上仍是普通植物）。
func _create_plant(data: Resource, cell: Vector2i) -> Node:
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
	return plant_instance


## **不花任何资源、不进冷却、不计使用次数地在某一格生成一株植物**（第 50 轮新增）。
##
## ── 谁会用 ────────────────────────────────────────────────
##   土豆地雷的叶绿素效果：地雷土豆落地 25 秒后"在那个格子上生成一个新的土豆地雷"
##   （业主第 50 轮）。那株地雷是**效果产物**，不是玩家种的，因此不应该扣阳光 /
##   叶绿素、不应该让卡牌进冷却、也不应该消耗这一关的使用次数。
##
## ── 为什么必须在本文件里 ────────────────────────────────────
##   "格位规则"与"植物实体的诞生"都只有本文件知道（`_create_plant()` / `occupy()` /
##   `_plants` / `planted` 信号）。效果那一侧只拿得到 `Plant.find_planting()`，
##   因此这里给出一个**明确的、只做这一件事**的公共入口。
##
## 返回新植物；**格位不合法 / 放不下时返回 null**（业主："如果那个格子届时已经变得
## 不合法，那就不生成新的土豆地雷"）。
## ⚠ 合法性用的是与玩家种植**同一个** `cell_accepts()`：不存在"效果能种、玩家不能种"
##   这一类分叉。
func spawn_free_plant(data: Resource, cell: Vector2i) -> Node:
	if data == null or _grid_manager == null:
		return null
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return null
	if not cell_accepts(data, cell):
		return null
	var plant_instance := _create_plant(data, cell)
	_grid_manager.occupy(cell.x, cell.y, plant_instance)
	# 与普通种植一样补发 `planted`：Battle 靠它把 `damaged` 接到伤害数字上
	# （第 44 轮那个"绕过种植流程生成的植物挨打不跳数字"的真 bug）。
	planted.emit(plant_instance, data)
	return plant_instance


# ---------------------------------------------------------------------------
# 融合（第 45 轮；设计文档 5.1 ~ 5.3）
# ---------------------------------------------------------------------------
##
## 三段职责划分（不要混）：
##   `core/fusion.gd`            ：配方表 + "这一对 id 能出什么产物"
##                                 （含产物被本关禁用 / 玩家未解锁的判断）；
##   本文件的 `fusion_preview()` ：**这一次种植在这一格上会不会融合**
##                                 （挑哪一株 B、替换后 C 的层位放不放得下）；
##   本文件的 `plant()` / `_transform_plant()`：扣 A 的账、B 退场、C 登场。

## **这一次种植会不会融合**：会 -> 返回 `{"target": 格子上的那一株 B, "result": 产物 C 的数据}`，
## 不会 -> 返回空字典 `{}`。
##
## ── 谁会用到它 ──────────────────────────────────────────────
##   `plantability()`（决定"格子已占"该不该报）、`plant()`（真正执行）、
##   自测 / 将来的 UI 提示。**判定只有这一处**，调用方不会各写一套。
##
## ── 怎么判 ──────────────────────────────────────────────────
##   1. 只在"这一格按分层规则放不下 A"时才考虑融合（`cell_accepts()` 为 true 时
##      走普通种植 —— 例如可自由种植的樱桃炸弹；见下面"优先级"的说明）；
##   2. 在 `occupants()` 里**按确定顺序**（= 种植顺序，由 `GridManager` 保证）
##      找第一株满足下面两条的植物：
##        a. `core/fusion.gd` 的 `result_for()` 给出产物（配方命中 + 产物未被本关
##           禁用 + 玩家已解锁）；
##        b. 把这一株摘掉之后，产物 C 的层位放得下（`_cell_accepts_after_replacing()`）；
##   3. 一株都找不到 -> 不能融合（调用方按"格子已占"处理，**不消耗任何东西**）。
##
## ⚠ **一格多株**（南瓜头外壳 + 里面那一株）时只替换**与 A 匹配的那一株**，外壳不动。
## ⚠ **优先级**：可自由种植的植物（奇兵植物的缺省）本来就"无论格子是否被占都能种"，
##   因此它们**永远走普通种植**、不会触发融合 —— 这是有意的（否则"能自由种下"
##   与"被融合掉"会互相打架）；而且目前没有任何可自由种植的植物出现在配方里。
func fusion_preview(data: Resource, cell: Vector2i) -> Dictionary:
	if data == null or _grid_manager == null:
		return {}
	# ⚠ **第 58 轮：融合种植功能没解锁时，一律不能融合**（业主：*"不解锁融合种植功能"*，
	#   它要到通关 1-5 才解锁）。判据放在**最前面**—— 早于任何配方查询，
	#   于是未解锁时既不会命中配方、也不会消耗阳光 / 叶绿素 / 次数 / 冷却
	#   （调用方看到空预览，按"这一格已经被占用"处理，与配方不命中的结果完全一致）。
	#   ⚠ 没有 `is_feature_unlocked` 方法时（无头自测的替身档案）按"已解锁"处理，
	#   与 `core/almanac.gd::entry_locked()` 同一口径。
	var profile = _active_profile()
	if profile != null and profile.has_method("is_feature_unlocked") \
			and not bool(profile.is_feature_unlocked(Unlocks.FUSION)):
		return {}
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return {}
	if cell_accepts(data, cell):
		return {}      # 这一格本来就放得下 A：按普通种植走
	for occupant in _grid_manager.occupants(cell.x, cell.y):
		if occupant == null or not is_instance_valid(occupant):
			continue
		if occupant.has_method("is_alive") and not occupant.is_alive():
			continue
		var occupant_data = occupant.get("data")
		if occupant_data == null:
			continue
		# 产物合法性（配方 / 本关禁用 / 解锁）的唯一判断在 core/fusion.gd
		var result: Resource = Fusion.result_for(data.id, occupant_data.id, profile, _level)
		if result == null:
			continue
		if not _cell_accepts_after_replacing(result, cell, occupant):
			continue
		return {"target": occupant, "result": result}
	return {}


## **把 `removed` 从这一格摘掉之后，`data` 还放得下吗**（融合产物 C 的层位判据）。
##
## ⚠ 与 `cell_accepts()` 是**同一套分层规则**（每格最多 4 株、每层最多一株），
##   只是先假设 `removed` 已经不在格子上。它不是第二套种植规则：
##   两者读的是同一份 `core/plant_layers.gd` 清单。
##
## 它防的是："B 被替换成 C 之后，C 的层位和**另一株**占位物撞车"
## （例如外壳还在、而产物也是外壳）—— 那种情形按"不能融合"处理、不消耗任何东西。
func _cell_accepts_after_replacing(data: Resource, cell: Vector2i, removed: Node) -> bool:
	if data == null:
		return false
	if data.is_free_planting():
		return true
	var layer: StringName = PlantLayers.normalize(data.plant_layer)
	var remaining := 0
	for occupant in _grid_manager.occupants(cell.x, cell.y):
		if occupant == removed or not is_instance_valid(occupant):
			continue
		remaining += 1
		if PlantLayers.layer_of(occupant) == layer:
			return false
	return remaining < PlantLayers.MAX_PER_CELL


## 需要判断"玩家是否解锁了产物 C"时读的档案。
##
## **与 `Battle.active_profile()` 同一个来源**（都是 `ProfileManager.active()`）。
## 返回 null = 没有档案 = **全部已解锁**（与 `LevelData._is_plant_unlocked(null)`
## 同一口径）—— 无头自测 / 调试演示走的正是这条路，**不要把空档案当成全未解锁**。
func _active_profile():
	return ProfileManager.active()


## **执行一次融合**（`plant()` 已经判定过"会融合"且全部校验通过）。
##
## 顺序是有意的：
##   1. 再校验一遍"产物合法 + 层位放得下"（防御性：判定与执行之间没有任何 await，
##      但这两行让本函数单独看也是安全的）；
##   2. 按**普通种植的同一套顺序**扣 A 的阳光 / 叶绿素、进冷却、记次数；
##   3. 才让 B 退场、C 登场（C 不扣任何资源 / 冷却 / 次数，5.2：产物是全新实例）。
##
## 返回新的 C；任何一步不成立时返回 null（此时还**没有**扣任何东西）。
func _plant_by_fusion(data: Resource, cell: Vector2i, card_slot: int,
		fusion: Dictionary) -> Node:
	var old_plant = fusion.get("target")
	var new_data: Resource = fusion.get("result")
	if old_plant == null or not is_instance_valid(old_plant) or new_data == null:
		return null
	if not _cell_accepts_after_replacing(new_data, cell, old_plant):
		return null
	_spend_costs(data)
	_start_cooldown(data, card_slot)
	_record_use(data, card_slot)
	return _transform_plant(old_plant, cell, new_data)


## **B 原地变成 C**（5.1 第 3 条 / 5.2）：把 B 摘下来、生成全新的 C。
##
## ── ⚠ B **不算死亡**（本轮最需要写清的一条边界）──────────────
##   业主第 45 轮：*"B的类似于土豆地雷、冰冻生菜这种的死亡效果不会触发"*。
##   因此这里**不发 `died`、不结算亡语**，B 的退场走
##   `Plant.leave_scene_as_fusion_material()`（它与 `_die()` 的边界写在那个函数上）。
##   格位由本函数手工从 `GridManager` 摘除（与死亡路径同一分工：本文件持有网格）。
##
## ── 顺序 ────────────────────────────────────────────────────
##   先摘 B（网格 + `_plants`）再建 C、最后占回同一格：于是 C 是"最后种下的那一株"，
##   `GridManager` 的显示层序（同层里后种的画在上层）在这一格上就是对的。
##
## ── C 的接线（与普通种植逐项一致）──────────────────────────
##   `setup()`（= 满血 + 全新状态）-> 接 `died` -> 入植物层 -> 注入阳光系统 ->
##   进 `_plants` -> `occupy()` -> **补发 `planted`**。
##   ⚠ `planted` 必须补发：`Battle` 靠它把 `damaged` 接到伤害数字上（第 44 轮那条
##     "绕过种植流程生成的植物挨打不跳伤害数字"的 bug 就是从这儿来的）。
func _transform_plant(old_plant: Node, cell: Vector2i, new_data: Resource) -> Node:
	_grid_manager.remove_occupant(cell.x, cell.y, old_plant)
	_plants.erase(old_plant)
	if old_plant.has_method("leave_scene_as_fusion_material"):
		old_plant.leave_scene_as_fusion_material()
	else:
		# 理论上到不了这里（能融合的占位物都是 Plant）；兜底保证它真的会消失
		old_plant.queue_free()
	var new_plant := _create_plant(new_data, cell)
	_grid_manager.occupy(cell.x, cell.y, new_plant)
	planted.emit(new_plant, new_data)
	fused.emit(old_plant, new_plant, new_data)
	return new_plant


## **扣掉这一株的全部消耗**（阳光 + 叶绿素；为 0 的那一种自动跳过）。
func _spend_costs(data: Resource) -> void:
	if data.has_sun_cost() and _sun_energy != null:
		_sun_energy.spend(data.sun_cost)
	if not data.has_plant_food_cost():
		return
	if _plant_food == null:
		return
	if not _plant_food.spend(data.plant_food_cost) and _sun_energy != null:
		# 退回去（见 `plant()` 的说明；实际到不了这里，留着是为了账目永远对得上）
		_sun_energy.gain(data.sun_cost)


## 记一次使用（第 34 轮）。不受次数限制的植物**不记账**（字典里不留垃圾项）。
func _record_use(data: Resource, card_slot: int = NO_CARD_SLOT) -> void:
	if effective_use_limit(data, card_slot) < 0:
		return
	var key := _cooldown_key(data, card_slot)
	_uses_used[key] = int(_uses_used.get(key, 0)) + 1


func _start_cooldown(data: Resource, card_slot: int = NO_CARD_SLOT) -> void:
	var total_cs := int(data.resolved_cooldown_cs())
	if total_cs > 0:
		_cooldowns[_cooldown_key(data, card_slot)] = total_cs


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
## ⚠ 铲除**不花阳光、不进冷却、不消耗使用次数**：本函数根本不碰
##   `_sun_energy` / `_plant_food` / `_cooldowns` / `_uses_used`。
##
## ⚠ **第 34 轮加了一条筛选**：处于"无法被铲除"状态的植物**不在候选里**
##   （见 `Plant.can_be_shoveled()`）。于是"一格里只有一颗正在引信的樱桃炸弹"时
##   铲不动它（`dig_up()` 那边还有第二道闸门，两道都拦得住）。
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
		# "无法被铲除"的植物跳过（第 34 轮，见 `Plant.can_be_shoveled()`）
		if occupant.has_method("can_be_shoveled") and not occupant.can_be_shoveled():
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


# ---------------------------------------------------------------------------
# 叶绿素的第二个用途：喂给场上的一个植物（第 34 轮，路线图 B6）
# ---------------------------------------------------------------------------
##
## ── 业主第 34 轮的规格（逐条对应到下面几行）──────────────────
##   1. *"把叶绿素喂给一个植物会消耗这个叶绿素，来立即让这个植物进入叶绿素时间"*
##      -> 扣 1 个，然后对每株受惠植物调 `Plant.start_plant_food()`；
##   2. *"叶绿素选择的其实不是一个植物，而是一个格子"* +
##      *"如果一个格子上有多个植物，那么这个叶绿素会同时作用于这个格子上的所有植物
##      （仍然只消耗一个叶绿素，而不是为每个植物消耗一个）"*
##      -> 下面遍历**整格**，但只扣一次；
##   3. *"叶绿素不会被喂给正在引信中的植物"* -> 候选里剔除 `is_fuse_active()`；
##   4. *"一个格子上如果有且只有一个植物，并且它正在引信，那么把叶绿素喂给这个格子的
##      操作是无效的，叶绿素不会被消耗"* -> 候选为空时直接返回失败键、**不扣费**；
##   5. *"如果这个植物没有写，那就是叶绿素不会被喂给这个植物，叶绿素不消耗，
##      且不产生任何效果"* -> 候选只收 `has_plant_food_effect()` 的植物
##      （于是"整格都没有效果"= 候选为空 = 不扣费）。

## **把 1 个叶绿素喂给 `cell` 这一格**。
##
## 返回 "" 表示成功（并已经扣掉 1 个叶绿素），否则返回失败原因的国际化键
## （与 `plantability()` 同一套约定）。**失败时叶绿素一个都不会被扣。**
func feed_plant_food(cell: Vector2i) -> String:
	if _plant_food == null or not _plant_food.can_afford(1):
		return KEY_NOT_ENOUGH_PLANT_FOOD
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return KEY_INVALID_CELL
	var targets := _plant_food_targets(cell)
	if targets.is_empty():
		return KEY_NO_PLANT_FOOD_TARGET
	# ⚠ 扣费放在"确认至少有一株能被喂"之后：否则空手一挥就白扣一个。
	#   而"能不能真的进入叶绿素时间"由 `start_plant_food()` 再判一次
	#   （它可能因为效果脚本找不到而拒绝）—— 那时下面会**把叶绿素退回去**。
	if not _plant_food.spend(1):
		return KEY_NOT_ENOUGH_PLANT_FOOD
	var fed: Array = []
	for plant in targets:
		if plant.start_plant_food():
			fed.append(plant)
	if fed.is_empty():
		# 一株都没成功（例如效果脚本缺失）：把叶绿素还回去，什么都不发生
		_plant_food.gain(1)
		return KEY_NO_PLANT_FOOD_TARGET
	plant_food_fed.emit(fed, cell)
	return ""


## 这一格上**可以受惠于叶绿素**的植物（= 活着的、有叶绿素效果的、**不在引信里的**）。
func _plant_food_targets(cell: Vector2i) -> Array:
	var result: Array = []
	for occupant in _grid_manager.occupants(cell.x, cell.y):
		if occupant == null or not is_instance_valid(occupant):
			continue
		if not occupant.has_method("start_plant_food"):
			continue          # 不是植物（将来的其它占位物）就不算
		if occupant.has_method("is_alive") and not occupant.is_alive():
			continue
		if occupant.has_method("is_fuse_active") and occupant.is_fuse_active():
			continue          # 正在引信中的植物不喂（业主第 3 条）
		# **已经在叶绿素时间里的植物不喂**（第 50 轮补上的闸门）。
		# 业主第 50 轮："该植物无法被再次给予叶绿素，直至其叶绿素时间结束。"
		# ⚠ 第 34~49 轮这条规则其实**已经成立**（`Plant.start_plant_food()` 会拒绝，
		#   调用方随即把叶绿素退回去），但它走的是"先扣一个、再退一个"的路 ——
		#   于是 `plant_food_feedability()`（UI 用它决定要不要接受点击）会误报"可以喂"。
		#   现在把筛选放到**候选集**里：那一格没有任何可喂的植物 -> 直接报
		#   `no_plant_food_target`、**一个叶绿素都不碰**，与业主的措辞完全一致。
		if occupant.has_method("is_plant_food_active") and occupant.is_plant_food_active():
			continue
		if not occupant.has_plant_food_effect():
			continue          # 没写叶绿素效果的植物不喂（业主第 5 条）
		result.append(occupant)
	return result


## 这一格能不能被喂叶绿素（**不改动任何状态**，供 UI 决定"要不要接受这次点击"）。
## 返回 "" = 可以，否则是失败原因键。
func plant_food_feedability(cell: Vector2i) -> String:
	if _plant_food == null or not _plant_food.can_afford(1):
		return KEY_NOT_ENOUGH_PLANT_FOOD
	if not _grid_manager.grid.is_valid_cell(cell.x, cell.y):
		return KEY_INVALID_CELL
	if _plant_food_targets(cell).is_empty():
		return KEY_NO_PLANT_FOOD_TARGET
	return ""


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
	# ⚠ **第 44 轮补上的第二条接线**（真 bug）：这里以前只连了 `died`，**没有发 `planted`**
	#   —— 而"新植物的 `damaged` 要接到伤害数字上"正是 `Battle` 接 `planted` 做的
	#   （见 `Battle._on_plant_planted()`）。于是**绕过种植规则直接生成**的植物
	#   （`--stage-demo` / `--bite-demo` / `--new-plants-demo` / `--lob-demo` 全是这条路）
	#   **挨打时一个伤害数字都不跳**，而同一场演示里的僵尸（走 `spawned`）数字一切正常
	#   —— 与业主报的"植物受到伤害时**有时**不会正确的显示伤害数字"完全一致。
	#   补发 `planted` 之后，本函数才真的做到它注释里承诺的
	#   "与 `planting.plant()` 成功后的结果状态一致"。
	#   （`planted` 目前唯一的接收方是 `Battle`，它只做"接 `damaged`"这一件事。）
	planted.emit(plant, plant.data)


## 植物层的引用（临时调试用：`--stage-demo` 要往同一个层里加植物）。
func plant_layer():
	return _plant_layer


## 调试显示用
func describe() -> String:
	var parts := PackedStringArray()
	for key in _cooldowns.keys():
		parts.append("%s:%d" % [str(key), int(_cooldowns[key])])
	return "cooldowns{%s}" % ",".join(parts)


## 调试显示用：这一关**每张卡还能用几次**（第 34 轮）。
##
## `cards` 是"这一局的卡组"（顺序 = 卡槽顺序），`slot_base` 是这一列的卡槽基数。
## 只列出**受次数限制**的那些（不受限制的植物打出来只会淹没信息）。
func describe_uses(cards: Array, slot_base: int = 0) -> String:
	var parts := PackedStringArray()
	for i in cards.size():
		var data = cards[i]
		if data == null:
			continue
		var limit := effective_use_limit(data, slot_base + i)
		if limit < 0:
			continue
		parts.append("%s %d/%d" % [
			str(data.id), uses_remaining(data, slot_base + i), limit])
	if parts.is_empty():
		return "uses{none limited}"
	return "uses{%s}" % ", ".join(parts)
