extends Resource

## 关卡数据（玩法数据，2.3：自定义 Resource + .tres）。
##
## 设计依据：1.1（草坪行列数由地图/关卡数据提供，不写死）、
## 4.5（阳光参数：关卡可以完全不配置任一项，直接用全局默认值）、
## 8.5（波次参数同理）。
##
## ── 字段表与缺省值（第 13 轮）────────────────────────────────
##   与植物/僵尸一样：`@export` 后面的值就是**缺省值**，`.tres` 里只写需要覆写的字段。
##   缺省值直接引用全局默认值的出处（GameConstants / SunEnergy），因此不会两处不一致。
##
##   历史：第 12 轮曾用 `-1 = 未配置` 的哨兵值来实现"关卡可以完全不配置"，
##   第 13 轮统一改成缺省值机制后，哨兵值已**取消**。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const GameConstants = preload("res://core/game_constants.gd")
const SunEnergy = preload("res://core/sun_energy.gd")
## **地图类型**的唯一清单（第 42 轮）：行列数与开场文字都由它给缺省值
const MapTypes = preload("res://core/map_types.gd")
## **出怪队列**（第 42 轮）：开场那份"这一关会出哪些僵尸"的名单要按
## "波次累积解锁"的规则推导，而那条规则**只有一份实现**（先解锁、后锁定、按 id 去重），
## 因此这里直接复用它，而不是把规则抄一遍（抄一遍就会与真的出怪分叉）。
const WaveSpawnQueue = preload("res://gameplay/battle/wave_spawn_queue.gd")
## 难度清单（第 29 轮）：关卡可以逐档覆写难度系数
const Difficulty = preload("res://core/difficulty.gd")
## 取整模式的唯一清单（第 34 轮）：使用次数修正里的"倍率运算怎么取整"
const Rounding = preload("res://core/rounding.gd")
## **波次推进的时间参数**（第 63 轮）：三级覆盖的合并与缺省值都在它那里
const WavePacingData = preload("res://core/data/wave_pacing_data.gd")
## 玩家设置（第 31 轮）："玩家在进关前选的全局难度"是他的设置，不是关卡数据
const GameSettings = preload("res://core/game_settings.gd")
## **内容注册表**（第 44 轮）：`data/plants` / `data/zombies` 里的在册内容与显示顺序
## 都由它回答。关卡里那些"写 id 字符串"的字段（禁用名单、开场名单）靠它解析成资源。
const ContentRegistry = preload("res://core/content_registry.gd")
## 植物类型（第 44 轮）：`available_plant_list()` 要用它排除"不能被携带"的融合植物
const PlantTypes = preload("res://core/plant_types.gd")
## 通关奖励的数据类（第 58 轮：`first_clear_rewards` 的元素类型）
const LevelReward = preload("res://core/data/level_reward.gd")
## 功能记号清单（第 58 轮：奖励里 `kind = feature` 的 id 合法性判据）
const Unlocks = preload("res://core/unlocks.gd")


# ---------------------------------------------------------------------------
# 身份
# ---------------------------------------------------------------------------

## 生成点数预算系数的**缺省值**（业主规则第 5 条：三个难度的缺省值都为 1.0）。
const SPAWN_BUDGET_FACTOR_DEFAULT := 1.0

## 「波次加速推进（hurry）判据是否把**僵尸防具**的生命值算进去」的**缺省值**
## （第 66 轮新增）。
##
## ⚠ **缺省 = 不计入**（`false`）：只计算僵尸**本体**的生命值，
##   防具（路障 / 铁桶 / 撑杆…）的血量**一概不算**。
##   业主第 66 轮的规格：*"默认情况下，只计算僵尸本体的血量，
##   不计算僵尸的防具的血量"*。
##
## ⚠ **这个常量是缺省值的唯一出处**：把它改成 `true`，所有**没有显式覆写**
##   该字段的关卡就都改成"计入防具血量"。业主明确说了
##   *"这个缺省值用一个常量来控制，因为以后我可能会把这个缺省值从 false 改成 true"*。
##
## ⚠ 口径提醒：**分子与分母必须用同一个口径**。不计入防具时，
##   分子 = 这批僵尸**目前**的本体血量之和，分母 = 它们**被生成时**的本体血量之和
##   —— 两边都不含防具（详见 `gameplay/battle/wave_director.gd::_health_ratio_reached()`）。
const DEFAULT_COUNT_ARMOR_HEALTH_IN_HURRY := false

## 资源 ID（2.1）
@export var id: StringName = &""
## 关卡名走国际化键（11.1）
@export var name_key: String = ""
## **本关是否用自定义名称覆盖关卡名的显示**（第 60 轮新增，缺省 `false`）。
##
## 业主第 60 轮的规格：*"关卡可以显式指定是否用自定义的名称覆盖显示的名称
## （自定义的名称原则上应当受语言文件的控制）（缺省值为 false）
## （若为 true，覆盖整个关卡名称的显示）"*。
##
##   * `false`（缺省）—— 关卡名按模式规则生成（冒险模式 `第 %s 关` /
##     `Level %s`，其余模式显示原始 id，见 `ui/level_title.gd::display_name()`）；
##   * `true`         —— **整段覆盖**成 `name_key` 在语言文件里的译文
##     （于是"这个关卡叫什么都行"由数据 + 语言文件决定，代码里没有第二套规则）。
##
## ⚠ `name_key` 为空时这一条**不生效**（没有可覆盖的译文），自动退回上面的
##   模式规则 —— 与 `@export` 其它字段一样"没写就是没写"，不会报错。
@export var custom_name: bool = false
## 设计备注（检查器里可见）
@export_multiline var design_note: String = ""


# ---------------------------------------------------------------------------
# 地图类型（第 42 轮新增：**行列数与开场文字的缺省值都来自它**）
# ---------------------------------------------------------------------------
##
## 业主第 42 轮的规格：*"为此需要声明一个适用于 level 的新变量：地图类型 `map_type`。
## 目前暂时只枚举 `lawn` 这一种类型。缺省值为 `"lawn"`……为此请允许地图类型指定缺省的
## 行数和列数，lawn 为默认的 5 横行、9 竖列，这样只需要在关卡中声明一个地图类型，
## 即可自动指定合适的行列数，不需要再显式设置。"*
##
## 因此新写一个关卡时**一个字都不用写**：`map_type` 缺省就是 `lawn`，
## 而草坪的 5 行 9 列由 `core/map_types.gd` 的 `SIZES` 给。
##
## ⚠ 用 `@export_custom` + `PROPERTY_HINT_ENUM` 而不是 `@export_enum`：
##   与 `difficulty` / `plant_type` / `size` 三处写法保持一致
##   （`@export_enum` 不接受 `StringName` 变量）。
@export_custom(PROPERTY_HINT_ENUM, MapTypes.HINT) var map_type: StringName = MapTypes.DEFAULT


# ---------------------------------------------------------------------------
# 草坪尺寸（1.1：行列数由关卡提供，支持将来的 6 横行）
# ---------------------------------------------------------------------------
##
## ⚠ **第 42 轮：两个字段的缺省值由 5 / 9 改成 0**，语义随之变成
##   "0 = 没有显式指定，用地图类型的行列数"（见 `resolved_lawn_rows()`）。
##   旧 `.tres` 里写着的 `lawn_rows = 5` / `lawn_cols = 9` **照旧正确**
##   （5 与 9 恰好就是草坪地图的缺省值），因此这是一次**不会改变任何既有行为**的改动。

## 草坪行数。**0 = 用地图类型的缺省行数**（草坪 5）
@export var lawn_rows: int = 0
## 草坪列数。**0 = 用地图类型的缺省列数**（草坪 9）
@export var lawn_cols: int = 0


## **这一关实际用几行**（**唯一**读取入口：`gameplay/battle/battle.gd` 与
## `gameplay/battle/wave_spawn_queue.gd` 都调它，不要直接读 `lawn_rows`）。
func resolved_lawn_rows() -> int:
	if lawn_rows > 0:
		return lawn_rows
	return MapTypes.rows_of(map_type)


## **这一关实际用几列**（见 `resolved_lawn_rows()`）
func resolved_lawn_cols() -> int:
	if lawn_cols > 0:
		return lawn_cols
	return MapTypes.cols_of(map_type)


# ---------------------------------------------------------------------------
# 裸泥土地（第 58 轮新增：教程关只启用中间几行草坪）
# ---------------------------------------------------------------------------
##
## ── 业主要求（原文）──────────────────────────────────────────────
##   *"教程-1 的地图只启用中间 1 行草坪（其余4 行草坪为裸泥土地）……教程-2 的地图只启用
##   中间 3 行草坪（其余2 行草坪为裸泥土地）……教程-3 的地图和教程-2 的地图一样。"*
##
## ## 表达方式：启用**几行居中的**草坪，而不是"哪几行" ──────────────
##   本字段填**行数**，含义是"从正中间往上下各展开"：
##   * 缺省 0 = **全部行都是草坪**（绝大多数关卡的样子，逐字不变）；
##   * 教程-1 写 1 -> 只有正中间那 1 行是草坪（5 行里的第 2 行）；
##   * 教程-2 / 3 写 3 -> 正中间 3 行（索引 1 / 2 / 3）是草坪，上下各 1 行是裸泥土地。
##
## ⚠ **为什么用"几行"而不是"哪几行"**：业主的表述一直是"中间 N 行"，
##   而 5 行草坪的居中集合是唯一的（1 行 -> {2}，3 行 -> {1,2,3}）。
##   写成行号名单会让关卡文件依赖"这一关恰好是 5 行"这个事实，
##   将来做 6 行地图时那份名单会**静默错位**。
##
## ⚠ **奇数行数才成立**：`4` 会得到"上面 2 行、下面 1 行"这种不对称结果。
##   `enabled_row_count()` 不做取整，交由 `--verify` 报出"必须是奇数"。
@export var centered_lawn_rows: int = 0


## **这一关有几行是草坪**（`resolved_lawn_rows()` 与它取**较小值**）。
##
## `centered_lawn_rows <= 0` 时 = 全部行（缺省，行为与第 42 轮之前完全一致）。
func enabled_row_count() -> int:
	var total := resolved_lawn_rows()
	if centered_lawn_rows <= 0:
		return total
	return clampi(centered_lawn_rows, 1, total)


## **第 `row` 行在这一关是不是草坪**（**唯一读取入口**：种植、出怪、开场演出都问它）。
##
## ⚠ **不是草坪的行 = 裸泥土地**：不能种植物、也不会出僵尸（见
##   `WaveSpawnQueue._random_row()` 与 `planting.gd` 的落点）。
##   行号越界一律返回 false（宁可"这一行什么都没有"，也不要让僵尸凭空出现）。
func is_lawn_row(row: int) -> bool:
	var total := resolved_lawn_rows()
	if row < 0 or row >= total:
		return false
	var enabled := enabled_row_count()
	if enabled >= total:
		return true
	# 居中展开：起点 = (总行数 − 启用行数) / 2（**整除**，因此调用方应保证是奇数）
	var start := (total - enabled) / 2
	return row >= start and row < start + enabled


## **这一关全部是草坪的行号**（升序；调试读数与自测用）
func lawn_row_indices() -> Array[int]:
	var result: Array[int] = []
	for row in resolved_lawn_rows():
		if is_lawn_row(row):
			result.append(row)
	return result


# ---------------------------------------------------------------------------
# 叶绿素（第 58 轮新增：教程关的僵尸**不提供**叶绿素）
# ---------------------------------------------------------------------------
##
## ── 业主要求（原文）──────────────────────────────────────────────
##   *"教程-1 的地图只启用中间1 行草坪（其余4 行草坪为裸泥土地），**且僵尸不提供叶绿素**。"*
##   （教程-2 / 教程-3 同样如此。）*"通关1-3解锁叶绿素系统，自此可以有僵尸携带叶绿素。"*
##
## ## 为什么不靠"把每波的 `plant_food_this_wave` 写成 0" ────────────
##   那样做**可行但不防错**：业主后续要给教程关加一波怪时，很容易忘了把叶绿素也写 0，
##   于是玩家在叶绿素系统还没解锁时就拿到了叶绿素（业主明确要求此时"数量不显示、
##   也不能使用"，但玩家会看到僵尸身上闪光这类自相矛盾的反馈）。
##   一个关卡级开关 `suppress_plant_food` 让"本关不发叶绿素"成为**关卡的一个属性**，
##   新加的波次自动继承。
##
## ⚠ **缺省 false = 照常发**（绝大多数关卡的样子，逐字不变）。
@export var suppress_plant_food: bool = false


## **这一关会不会发出叶绿素**（**唯一读取入口**：`WaveDirector._assign_plant_food()` 调它）。
##
## 返回 false 时，本关**所有波次**的叶绿素配额一律为 0（连波次数据里写了的也不发）。
func allows_plant_food() -> bool:
	return not suppress_plant_food


## **开场那一句台词该用哪一条翻译键**（值里带一个 `%s` = 玩家的名字）。
##
## 业主："文字是什么由地图类型决定……lawn 的文字采用默认值，默认值是：`%s 的房子`"。
## 键 -> 译文的查表由界面层做（数据层不调 `tr()`，见 2.4 的 `name_key` 约定）。
func intro_text_key() -> String:
	return MapTypes.intro_text_key(map_type)


# ---------------------------------------------------------------------------
# 阳光参数（4.5 / 4.7）
# ---------------------------------------------------------------------------

## 关卡初始阳光数（4.7 第 3 条：全局默认 5）
@export var initial_sun: int = SunEnergy.DEFAULT_INITIAL_SUN
## 关卡开始时当前阳光进度（4.7 第 2 条：默认 0）
@export var initial_sun_progress: int = SunEnergy.DEFAULT_INITIAL_PROGRESS
## 自然增长速率（每厘秒；白天 +4/厘秒）
@export var sun_rate: int = SunEnergy.RATE_DAY
## 随机种子（4.7 第 4 条：固定种子便于复现）
@export var random_seed: int = SunEnergy.DEFAULT_RANDOM_SEED


# ---------------------------------------------------------------------------
# 卡槽与难度、波次
# ---------------------------------------------------------------------------

## 本关**可用**的植物卡（元素是 PlantData）。
##
## ── ⚠ **第 44 轮：语义变成"可选的白名单覆盖"**（业主的规格）────────
##   业主：*"关卡应当仅能显式设置「本关禁用哪些植物」，而不必每一个关卡 tres 文件里
##   都需要把所有可用的植物都声明、注册 / 导入一遍，最后还要再写一遍 available_plants。
##   ……原则上，所有关卡都能直接使用所有的植物，只要玩家已经解锁了这个植物且这个植物
##   不是融合植物且没有在本关中被禁用。"*
##
##   于是：
##     · **留空（缺省，绝大多数关卡的样子）= 本关可用全部植物** —— 判据是
##       "在册（`res://data/plants/` 里有它）∧ 玩家已解锁 ∧ 不是融合植物"，
##       再由 `banned_plants` 减掉本关禁用的那些；
##     · **非空 = 显式白名单**（旧关卡文件照旧正确）：这一关只提供名单里的这些植物。
##       想"这一关只能带 3 株"又懒得把其余全列进禁用名单时，用它。
##
##   ⚠ 唯一读取入口是 `available_plant_list()` —— 界面与调试入口都不要直接读本字段，
##     否则"留空 = 全部"这条规则会被抄成不同的样子。
@export var available_plants: Array[Resource] = []

## **本关禁止玩家携带的植物**（第 42 轮续新增；元素是 `PlantData` 或**植物 id**）。
##
## 业主第 42 轮续的规格：*"关卡可以显式禁止玩家将某些植物携带入本关，
## 缺省为不禁用任何植物。被当前关卡禁用的植物置灰且有一个锁定图标，
## 但仍然可以交互，点击时不能被携带进入卡槽，但照常能看到这个植物的预览块、
## 名字、简介、从图鉴中查看按钮等等，但简介下面加一行红字提示玩家：
## 当前关卡不能使用 %s。"*
##
## ── ⚠ **第 44 轮起推荐写 id 字符串**（业主："让 tres 文件不要承担一次次地导入
##    ext_resource 这种重复性工作"）────────────────────────────
##      `banned_plants = ["wallnut", "cherrybomb"]`
##    两种写法都认（`core/content_registry.gd::resolve_plant()`）：
##      · **id 字符串**（推荐）—— 一份关卡文件里只剩两个 ext_resource（它自己的脚本）；
##      · **资源引用**（第 42~43 轮的写法）—— 照旧正确，不必改。
##
## ⚠ 它与"未解锁"是**两件事**，因此两者用完全不同的表达：
##   · **未解锁** = 玩家档案里没有它 —— 玩家根本看不到这张卡；
##   · **被这一关禁用** = 玩家解锁了、图鉴里查得到，只是**这一关不许带**
##     —— 卡片置灰 + 锁图标 + 一行红字说明。
##
## ⚠ 留空 = 不禁用任何植物（缺省，也是绝大多数关卡的样子）。
@export var banned_plants: Array = []

## **本关禁止出现的僵尸**（第 44 轮新增；元素是 `ZombieData` 或**僵尸 id**）。
##
## 业主第 44 轮：*"僵尸同理，最好不要还需要再写一遍 zombie_roster"* —— 于是与植物
## 对称：**在册的僵尸默认都可以出现在任何一关**，关卡只写"本关不要谁"：
##
##     banned_zombies = ["bucketheadzombie", "imp", "skateboardimp"]
##
## 判据（全部在 `resolved_zombie_roster()` 与 `spawnable_zombies()` 的唯一实现里）：
##   * **开场预告名单**（选卡界面右侧、开场迷雾区里那批）不包含被禁用的僵尸；
##   * **实际出怪**也不包含它们 —— 即使某一波写了解锁它（`WaveSpawnQueue` 在
##     "已解锁集合"上再过一遍这张禁用名单，见那里的 `banned_ids` 参数）。
##
## ⚠ 留空 = 不禁用任何僵尸。
@export var banned_zombies: Array = []


## 这一关禁用携带这一株吗（**唯一**读取入口：选卡界面与 `--verify` 都调它）。
##
## `plant` 可以是 `PlantData` 资源，也可以是 id 字符串 —— 判据一律走 **id**
## （第 44 轮改）：资源引用与 id 指向同一株时必须得到同一个答案，
## 而"按资源身份比较"在两种写法混用时就不再成立了。
func is_plant_banned(plant) -> bool:
	var id_text := _id_token(plant)
	if id_text == "":
		return false
	for entry in banned_plants:
		if _id_token(entry) == id_text:
			return true
	return false


## 被本关禁用的植物 id 名单（`--verify` 与调试读数用）
func banned_plant_ids() -> Array[String]:
	var result: Array[String] = []
	for entry in banned_plants:
		var id_text := _id_token(entry)
		if id_text != "" and not result.has(id_text):
			result.append(id_text)
	return result


## 这一关禁用这一只僵尸吗（见 `banned_zombies`）
func is_zombie_banned(zombie) -> bool:
	var id_text := _id_token(zombie)
	if id_text == "":
		return false
	for entry in banned_zombies:
		if _id_token(entry) == id_text:
			return true
	return false


## 被本关禁用的僵尸 id 名单（`WaveSpawnQueue` 与 `--verify` 用）
func banned_zombie_ids() -> Array[String]:
	var result: Array[String] = []
	for entry in banned_zombies:
		var id_text := _id_token(entry)
		if id_text != "" and not result.has(id_text):
			result.append(id_text)
	return result


## **把"资源或 id 字符串"归一成 id 字符串**（认不出的返回空串）。
##
## ⚠ 认不出时**不报错也不猜**：`--verify` 会把"名单里有认不出的项"报成问题
##   （见 `tools/verify_data.gd`），运行时则按"这一项没写"处理 ——
##   本工程的老规矩：不能因为一条脏数据就让整关卡住。
func _id_token(value) -> String:
	if value == null:
		return ""
	if value is StringName or value is String:
		return String(value)
	if value is Resource:
		return String(value.id) if "id" in value else ""
	return ""


## **本关真正可用的植物**（**唯一**读取入口：选卡界面、调试入口、`--verify` 都调它）。
##
## ── 两种取值（见 `available_plants` 的说明）───────────────────
##   1. 写了 `available_plants` -> 就用它（**保持 .tres 里的顺序**，旧关卡行为不变）；
##   2. 留空 -> **全部在册植物**，按**显示顺序**（`data/content_order.tres`），
##      过滤掉"不能被携带"的融合植物与"玩家还没解锁"的植物。
##
## ## ⚠ 第 58 轮：**白名单也要过"玩家解锁"这一关** ──────────────────
##   业主要求：*"当一个新存档被创建时，玩家应当是除了豌豆射手之外，什么东西都没有
##   解锁的：所有植物（豌豆射手除外）都未解锁。"*
##   若白名单**绕过**解锁判定，那么教程关 3 那种"显式列出五株植物"的写法会让玩家
##   提前拿到寒冰射手 —— 白名单成了绕过解锁的后门。
##   因此两条路径**共用同一个过滤函数**，白名单只是"再收窄一点"，不是"豁免"。
##   （第 44~57 轮看不出这个问题，那时根本没有解锁入口。）
##
## ⚠ **被本关禁用的植物仍然在这个名单里**（它们要显示成置灰 + 锁图标，还能看简介）。
##   "能不能带"由 `is_plant_banned()` 单独回答 —— 与第 42 轮续的语义完全一致。
##
## ⚠ `profile` 留空 = **全部视为已解锁**（无头自测 / 调试演示走这条路）。
##   运行时由 `gameplay/battle/level_intro.gd` 把玩家档案传进来。
func available_plant_list(profile = null) -> Array:
	var result: Array = []
	if not available_plants.is_empty():
		# ⚠ 第 58 轮：白名单**同样**过滤掉"玩家没解锁的"与"融合植物"
		for plant in ContentRegistry.resolve_plants(available_plants, "available_plants"):
			if plant == null:
				continue
			if not PlantTypes.is_carriable(plant.plant_type):
				continue
			if not _is_plant_unlocked(plant, profile):
				continue
			result.append(plant)
		return result
	for plant in ContentRegistry.plants():
		if plant == null:
			continue
		if not PlantTypes.is_carriable(plant.plant_type):
			continue
		if not _is_plant_unlocked(plant, profile):
			continue
		result.append(plant)
	return result


## 玩家解锁了这一株吗（**唯一**判据）。
##
## ⚠ 第 44 轮之前本工程**没有**"植物解锁"这个概念（`available_plants` 同时承担了
##   "这一关有哪些植物"与"玩家解锁了什么"两件事）。第 44 轮把它拆开：
##   "解锁"住在玩家档案里（`PlayerProfile.is_plant_unlocked()`），
##   而"这一关有哪些"由本文件回答。**档案里没有任何解锁记录 = 全部已解锁**
##   （缺省值），因此这一拆分不会让任何玩家少掉一株植物。
func _is_plant_unlocked(plant: Resource, profile) -> bool:
	if profile == null:
		return true
	if not profile.has_method("is_plant_unlocked"):
		return true
	return bool(profile.is_plant_unlocked(plant.id))


## 波次表。设计文档 8.5：波次的基础时间参数有全局默认值，关卡可覆写。
## 元素是 `WaveData`（`core/data/wave_data.gd`，路线图 E1 定义）。
##
## 这一关有几波、每波分别是普通波还是旗帜波、每波出什么，全在这张表里。
##
## ⚠ 第 44 轮业主明确**保留**这个字段（我在开工前问过他，他选的是
##   "保留现状：每个关卡自己写 waves"）—— 因此"新关卡不用写 waves"这件事**不做**：
##   每关仍然自己写这张表（它表达的是这一关的**节奏设计**，不是重复登记）。
##   第 44 轮省掉的是 `available_plants`（可留空）与 `zombie_roster`（已删除），
##   以及那些"为了引用植物 / 僵尸而写的一串 ExtResource"（改成写 id 字符串）。
@export var waves: Array[Resource] = []


# ---------------------------------------------------------------------------
# 通关奖励（第 58 轮新增：**由关卡文件自己定义**玩家解锁了什么）
# ---------------------------------------------------------------------------
##
## ── 业主要求（原文）──────────────────────────────────────────────
##   *"在每个关卡通关的时候，让关卡文件去定义玩家首次通关这个关卡后可以解锁 / 获得什么
##   东西，以及除了首次之后的每次通关这个关卡后可以解锁 / 获得什么东西。"*
##
##   于是解锁表**不是代码**，而是两个数组：元素是 `LevelReward`
##   （`core/data/level_reward.gd`，**本轮新增的数据类**）。
##
## ## 三条规则 ─────────────────────────────────────────────────────
##   1. **首次与重复互斥**：首次通关只给 `first_clear_rewards`；
##      之后每次通关只给 `repeat_clear_rewards`（不叠加，理由见那个数据类的说明）。
##   2. **都是"解锁"，不是"发放"**：业主这一轮列的全部是"解锁 X"，
##      因此本轮不涉及金币 / 宝石的**发放数量**（`PlayerProfile.coins` 仍是 F4 预留字段）。
##      将来要做"通关掉 50 金币"，在这里加一个 `kind = &"currency"` 即可。
##   3. **僵尸不在这里**：业主要求"当玩家**解锁一个新的关卡**时，这个新关卡会出的
##      所有种类的僵尸都会被解锁为玩家可查看"—— 那是**解锁关卡**时发生的（见
##      `core/progression.gd::on_level_unlocked()`），与"通关奖励"是两件事。
##
## ## 例子（`data/levels/tutorial_1.tres` 的实际写法）──────────────
##   ```
##   [ext_resource type="Resource" path="res://data/rewards/r_sunflower.tres" id="3_r1"]
##   ...
##   first_clear_rewards = Array[Resource]([ExtResource("3_r1")])
##   repeat_clear_rewards = Array[Resource]([])
##   ```
##   ⚠ **推荐写 id 字符串**（`reward_ids`），这样关卡文件不需要为奖励导入任何资源：
##   ```
##   first_clear_reward_ids = ["sunflower"]
##   ```
##   两种写法都认，**归一在唯一入口 `resolved_first_clear_rewards()`** 里完成。
@export var first_clear_rewards: Array[Resource] = []

## **之后每次通关这一关**给的东西（见上面的规则 1）
@export var repeat_clear_rewards: Array[Resource] = []

## **首次通关奖励的 id 写法**（第 58 轮推荐：`["sunflower", "mower"]`）。
##
## 与 `first_clear_rewards` **合并**使用（不是替代）：两边的奖励都会给。
## 留空 = 什么都不写（绝大多数关卡的首通奖励都用这个写法，短得多）。
@export var first_clear_reward_ids: Array[String] = []

## **重复通关奖励的 id 写法**（同上）
@export var repeat_clear_reward_ids: Array[String] = []


## **这一关首次通关给的奖励**（**唯一读取入口**：元素是 `LevelReward`）。
##
## 两份来源合并：资源数组（`first_clear_rewards`）+ id 数组（`first_clear_reward_ids`）。
## id 数组在后 —— 于是"同一样东西写了两遍"时后写的覆盖前面的，
## 而且**顺序稳定**（资源在前、id 在后），截图可复现。
func resolved_first_clear_rewards() -> Array:
	return _merge_rewards(first_clear_rewards, first_clear_reward_ids)


## **这一关之后每次通关给的奖励**（唯一读取入口；见上）
func resolved_repeat_clear_rewards() -> Array:
	return _merge_rewards(repeat_clear_rewards, repeat_clear_reward_ids)


## 两份来源合并成一个"奖励数组"。认不出的项**跳过**而不是报错
## （`--verify` 会把"这条奖励的目标解析不出来"报出来，运行时不该因此崩）。
static func _merge_rewards(resources: Array, ids: Array) -> Array:
	var result: Array = []
	for item in resources:
		if item != null:
			result.append(item)
	for token in ids:
		var text := String(token).strip_edges()
		if text == "":
			continue
		result.append(_reward_from_id(text))
	return result


## **由一个 id 字符串造一条 `LevelReward`**（不认识的 id 造出空 `target_id` 的那条，
## 它会被 `is_applicable()` 判掉并在 `--verify` 里被报出来）。
##
## ⚠ 种类按"这个 id 是什么"推断（植物 / 功能 / 增益），这与业主要求的三类完全对应，
##   且让关卡文件只需要写 `"sunflower"` 而不必写 `{"kind": "plant", "id": ...}`。
static func _reward_from_id(id_text: String):
	var token := StringName(id_text)
	if Unlocks.is_valid(token):
		return _make_reward(LevelReward.KIND_FEATURE, token)
	if ContentRegistry.resolve_plant(token) != null:
		return _make_reward(LevelReward.KIND_PLANT, token)
	# 其余一律先当"增益"—— 图鉴注册表要在 core/progression.gd 才拿得到，
	# 因此这里对"其实是增益"的判断交给那一层（它会重新推断一次并纠正种类）。
	return _make_reward(LevelReward.KIND_PERK, token)


static func _make_reward(kind_value: StringName, id_value: StringName):
	var reward = LevelReward.new()
	reward.kind = kind_value
	reward.target_id = id_value
	return reward



# ---------------------------------------------------------------------------
# 玩家看得到的"本关会出哪些僵尸"（第 29 轮新增，**纯展示**）
# ---------------------------------------------------------------------------
##
## ⚠ **它不定义本关实际会出什么**（业主第 29 轮明确："这个东西只是给玩家看的，
##   它本身不定义本关卡实际上出哪些僵尸"）。实际出怪完全由 `waves` 里
##   每一波的解锁 / 锁定与预算决定（再减去 `banned_zombies`）。
##
## ── ⚠ 第 44 轮：**`zombie_roster` 字段已删除** ────────────────
##   业主第 44 轮：*"僵尸同理，最好不要还需要再写一遍 zombie_roster。"*
##   第 29~43 轮那份"纯展示"名单之所以存在，是因为当时没有"在册内容"这个概念；
##   现在名单**推导得出来**：这一关会解锁的所有僵尸（按显示顺序，每种一只），
##   减去本关禁用的那些。要改"展示哪些、各展示几只"就写 `zombie_lineup`。
##
##   删掉它同时消掉了一类静默事故：`zombie_roster` 与 `waves` 不一致时
##   屏幕上会预告一批根本不会出的僵尸，而没有任何报错。

## **开场要展示的僵尸名单**：每项 `{"zombie": 僵尸, "count": 数量}`。
##
## ── ⚠ 第 44 轮起推荐写 id 字符串（推荐写法，不需要 ExtResource）──
##   ```
##   zombie_lineup = [
##       {"zombie_id": &"zombie", "count": 5},
##       {"zombie_id": &"coneheadzombie", "count": 2},
##   ]
##   ```
##   四种写法都认（`_normalize_lineup()` / `core/content_registry.gd`）：
##     · `{"zombie": <ZombieData 资源>, "count": 3}` —— 第 42 轮的写法，照旧正确；
##     · `{"zombie": &"zombie", "count": 3}`      —— 同一个键里直接写 id；
##     · `{"zombie_id": &"zombie", "count": 3}`   —— 显式说"这是一个 id"（推荐）；
##     · `{"spawns": [...]}` 不适用（那是 `WaveData` 的固定出怪写法）。
##   `count` **缺省 1**。
##
## ⚠ 留空 = **自动推导**（这一关会解锁的僵尸各一只，减去被禁用的），不是"这一关不做预告"。
##   要表达"什么都不展示"请写 `zombie_lineup_overridden = true` + 留空本字段
##   （与 `WaveData.extra_spawns_overridden` 同一套约定：`@export` 分不清
##   "没写"与"写了空数组"）。
@export var zombie_lineup: Array[Dictionary] = []

## 是否**显式**指定了 `zombie_lineup`（true = 就用它，即使它是空的）。
@export var zombie_lineup_overridden: bool = false


## **这一关开场要展示的僵尸名单**（**唯一**读取入口）。
##
## 返回 `Array[Dictionary]`，每项 `{"zombie": ZombieData, "count": >= 1}`，
## 顺序 = 展示顺序（同一行内从左到右）。
##
## ── 取值优先级（第 44 轮简化成两条）─────────────────────────
##   1. `zombie_lineup_overridden` 为 true，或 `zombie_lineup` 非空 -> 用 `zombie_lineup`
##      （两种写法都认；空就是真的不展示）；
##   2. 都没有 -> **读这一关会解锁的所有僵尸**（业主第 42 轮的缺省规则），
##      按**显示顺序**（`data/content_order.tres`）排列，每种一只，
##      并减去 `banned_zombies`。
##
## ⚠ 第 2 条的推导**复用出怪队列的唯一实现** `WaveSpawnQueue.accumulate_unlocks()`
##   （先解锁、后锁定，按 `id` 去重），因此"开场预告的名单"与"真的会出的怪"在
##   **同一个难度**下不可能对不上（再叠上同一张禁用名单）。
func resolved_zombie_roster() -> Array[Dictionary]:
	if zombie_lineup_overridden or not zombie_lineup.is_empty():
		return _normalize_lineup(zombie_lineup)
	var result: Array[Dictionary] = []
	for zombie in unlocked_zombies():
		result.append({"zombie": zombie, "count": 1})
	return result


## **这一关在各个难度下会解锁的全部僵尸**（顺序 = **显示顺序**，按 `id` 去重）。
##
## 用的就是出怪队列的累积规则（先解锁后锁定），因此它与"实际会出什么"一致；
## 再减掉 `banned_zombies`（业主："僵尸同理，关卡只写不要谁"）。
func unlocked_zombies(difficulty = null) -> Array:
	var active = active_difficulty() if difficulty == null else difficulty
	var unlocked := WaveSpawnQueue.accumulate_unlocks(waves, waves.size() - 1, [],
		active, banned_zombie_ids())
	return _in_display_order(unlocked)


## **这一关可能出现的僵尸**（在册 ∧ 没被本关禁用；按显示顺序）。
##
## 与 `unlocked_zombies()` 的区别：本函数**不看波次**，只回答"这一关允许谁出场"。
## 调试生成器（手动摆一只出来看）用它当菜单。
func spawnable_zombies() -> Array:
	var result: Array = []
	for zombie in ContentRegistry.zombies():
		if zombie != null and not is_zombie_banned(zombie):
			result.append(zombie)
	return result


## 把一组僵尸按**显示顺序**（`data/content_order.tres`）排好。
##
## ⚠ 注册表里的顺序就是显示顺序，因此这里只需要"按注册表里的下标排序"；
##   不在册的（理论上不会有）排到最后，按 id 字典序。
func _in_display_order(zombies: Array) -> Array:
	var ranked: Array = []
	for zombie in zombies:
		if zombie != null:
			ranked.append(zombie)
	ranked.sort_custom(func(a, b):
		return ContentRegistry.zombie_index(a.id) < ContentRegistry.zombie_index(b.id))
	return ranked


## 把 `zombie_lineup` 归一成"每项都有 `zombie` 与 `count >= 1`"的形状，
## 并跳过坏数据（认不出的僵尸 / 没有 `count` 之外的坏项）。
##
## ⚠ 归一放在这里而不是界面里：开场演出只想知道"画哪几只、各画几个"，
##   数据脏了不该让屏幕上出现一个空框（`--verify` 会报，但运行时也不能崩）。
##
## ⚠ 第 44 轮起支持 id 写法（`zombie_id` / `zombie` 里直接写字符串），
##   解析一律走 `ContentRegistry.resolve_zombie()`（**唯一**入口）。
static func _normalize_lineup(entries: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var zombie := ContentRegistry.resolve_zombie(item.get("zombie"))
		if zombie == null:
			zombie = ContentRegistry.resolve_zombie(item.get("zombie_id"))
		if zombie == null:
			continue
		var count := 1
		var raw = item.get("count", 1)
		if raw is int or raw is float:
			count = maxi(1, int(raw))
		result.append({"zombie": zombie, "count": count})
	return result



# ---------------------------------------------------------------------------
# 出怪规则（第 29 轮：业主给定的完整关卡出怪机制）
# ---------------------------------------------------------------------------

## 本关是否采用**无限制出怪**（业主规则第 2 条，缺省 false = 不采用）。
##
##   false（缺省）：只会抽到"剩余点数足以支付这个僵尸的 `spawn_cost`"的僵尸；
##   true         ：可以抽到任何已解锁的僵尸，**即使会导致点数用超预算**。
@export var unlimited_spawning: bool = false

## **每个难度对应的"生成点数预算系数"**（业主规则第 5 条，浮点数，三个难度缺省都是 1.0）。
##
## 键是难度记号（`&"easy"` / `&"normal"` / `&"hard"`，见 `core/difficulty.gd`），
## 值是这个难度下"预算要乘多少"。写成 `{&"hard": 1.5}` 就是"困难难度多出 50% 的怪"。
##
## ⚠ 与 `difficulty_factors`（难度**系数**）是**两个不同的东西**：
##   - `difficulty_factors` 决定"难度系数"（影响波次推进的提前量阈值）；
##   - `spawn_budget_factors` 决定"每一波能出多少怪"。
@export var spawn_budget_factors: Dictionary = {}


## 取某个难度下的生成点数预算系数（没写就用缺省的 1.0）。
##
## ⚠ 与 `Difficulty.factor()` 不同：**这里没有"非法难度 -> 兜底值"这一说**，
##   因为系数缺省就是 1.0，非法难度自然会落到它上面。
func spawn_budget_factor(difficulty) -> float:
	var token := Difficulty.normalize(difficulty)
	if spawn_budget_factors.has(token):
		return float(spawn_budget_factors[token])
	return SPAWN_BUDGET_FACTOR_DEFAULT


# ---------------------------------------------------------------------------
# 波次的时间参数（第 63 轮重构：**三级覆盖**，数值搬进 `WavePacingData`）
# ---------------------------------------------------------------------------
##
## ── 机制（第 63 轮业主给定，**基于倒计时控制**，实现见
##    `gameplay/battle/wave_director.gd`）──────────────────────────────
##   1. 选完植物卡后播放 "READY... SET... PLANT!"（约 1.5 秒，可跳过），
##      动画结束后游戏正式开始；
##   2. 再过 `首波倒计时常量 × (1 − 难度系数)` 厘秒进入第一波；
##   3. **进入一波之后**，波次推进倒计时被重置为
##      `下一波倒计时基础值常量 + rand(下一波倒计时浮动值上限常量 + 1)
##        + (当前波是旗帜波 ? 旗帜波额外倒计时常量 : 0)` 厘秒；
##   4. **倒计时每厘秒自减 1**。降到 <= 0 时，若下一波存在就推进到下一波
##      （并重置倒计时与两个 flag），若下一波不存在就什么都不做；
##   5. **条件加速**（倒计时也可以被条件控制，但**不是**立即推进）：
##      · "本波加速推进"：**这一波生成的**所有僵尸（连同其**生成时携带的**防具）的
##        **目前**生命值之和，降至**他们被生成时的**生命值之和 × **难度系数**
##        （或更低比例）以下时置位，并把剩余倒计时压到
##        `min(剩余, 加速推进倒计时上限常量)`（缺省 500）；
##        ⚠ 第 65 轮修正：**分子分母必须覆盖同一批僵尸**。
##          改之前分母取的是"整波**计划**生成"的血量（**含还没出场的**），
##          分子只算"已出场"的当前血量 —— 两者集合不一致，于是第一只僵尸
##          刚落地、满血无损时分子就已经远小于阈值，hurry 被立刻置位
##          （业主报的现象）。现在分母改成**逐只累加"它被生成时的生命值"**。
##        ⚠ 第 66 轮：**防具的血量算不算，由本关的
##          `count_armor_health_in_hurry` 决定**（缺省**不计入** → 只算本体）。
##          分子与分母用**同一个**开关，两边口径必须一致。
##      · 在"本波加速推进"已成立的前提下，"本波立即推进"：场上没有任何僵尸时
##        置位，并把剩余倒计时压到 `min(剩余, 立即推进倒计时上限常量)`（缺省 100）；
##      · 每次推进到下一波时，两个 flag 都重置为 false；
##   6. 最后一波不推进：清场后再等 `清场判胜延迟`（100 厘秒）仍然空场才获胜；
##   7. 旗帜波进入后先走 `旗帜波预警时长`（500 厘秒）的预警窗口，
##      窗口结束才生成僵尸（**不等动画放完**）；
##      ⚠ 预警窗口期间**波次推进倒计时冻结不走**（业主第 63 轮裁定）。
##
## ── 三级覆盖（业主第 63 轮要求）────────────────────────────────
##   `默认值`（`WavePacingData` 的缺省）< `本字段`（本关每一波）< `WaveData.wave_pacing`（只这一波）。
##   三级都是**部分覆盖**：只写要改的那几项，其余照旧。
##   ⚠ 缺省**不是**在 `@export` 上写数值，而是 `WavePacingData.UNSET = -1`
##     （见那个类的文件头：为什么必须是哨兵而不是缺省值）。
##
## ⚠ 第 2 条里那个 `× (1 − 难度系数)` 的读法：业主的原话是
##   "在经过了 `next_wave_countdown_first_wave*(1-难度系数)` 厘秒之后"，
##   因此**难度越高、首波来得越快**（困难 0.666667 -> 只用 1/3 的等待时间）。
##   这与"条件加速里难度越高、阈值越高、越晚加速"是**两个不同方向**的作用，
##   两者都照业主的公式实现，不做"统一"。
##
## ⚠ **第 63 轮删除的旧字段**（它们的功能全部搬进了 `WavePacingData`）：
##   `next_wave_countdown_first_wave` / `next_wave_countdown` /
##   `next_wave_countdown_range_max` / `next_wave_countdown_before_flag` /
##   `next_wave_countdown_min`。
##   ⚠ 其中 **`next_wave_countdown_min`（两波最小间隔）是语义上的删除，不只是搬家**：
##     旧机制里它是"提前推进"这道闸门（离上一波不足 500 厘秒就不许提前）；
##     新机制里"何时推进"完全由倒计时决定，而加速 / 立即推进**本来就会**把倒计时
##     压到 500 / 100 厘秒 —— 保留一道 500 的硬闸门会让"立即推进"永远不成立。
##     它在第 62 轮已被业主手工从 400 改成 500，本轮随机制一起退场。

## **本关每一波**的波次推进时间参数覆盖（缺省 = 全部走 `WavePacingData` 的缺省）。
##
## 写法：在检查器里 New 一个 `WavePacingData`，只填要改的项，其余留空（= -1）。
## 单波覆盖写在那一波的 `WaveData.wave_pacing` 上，优先级更高。
@export var wave_pacing: Resource = null

## **这一波实际生效的波次推进时间参数**（**唯一读取入口**，参数是 `WaveData` 或 null）。
##
## 返回的是一个**字段齐全**的合并结果（默认值 < 本关每波 < 那一波），
## 因此调用方直接读字段即可，**不必**再判断"这一项有没有配置"。
##
## ⚠ 参数是 **`WaveData` 本身**，本函数负责从它上面取 `wave_pacing` ——
##   调用方（`WaveDirector._pacing()`）手里握着的就是波次数据，
##   让它自己再钻一层会把"波次数据"与"波次推进参数"两种东西混起来。
func resolved_wave_pacing(wave = null) -> Resource:
	var single_wave_pacing = null
	if wave != null and is_instance_valid(wave) and "wave_pacing" in wave:
		single_wave_pacing = wave.wave_pacing
	return WavePacingData.resolve(wave_pacing, single_wave_pacing)


# ---------------------------------------------------------------------------
# 波次推进的「条件加速（hurry）」判据口径（第 66 轮新增）
# ---------------------------------------------------------------------------
##
## **本关的 hurry 判据是否把僵尸防具的生命值算进去**（缺省 = 不计入）。
##
## 业主第 66 轮的规格：*"让关卡可以控制僵尸的防具的生命值是否计入这个数值的计算中。
## 缺省值为不计入（也就是说，默认情况下，只计算僵尸本体的血量，不计算僵尸的防具的血量）
## （这个缺省值用一个常量来控制，因为以后我可能会把这个缺省值从 false 改成 true）。"*
##
## ⚠ **缺省值的唯一出处是 `DEFAULT_COUNT_ARMOR_HEALTH_IN_HURRY`**（见文件上方）。
##   `.tres` 里**不写**这一项就是走缺省值 —— 业主第 66 轮明确：
##   *"如果关卡的 tres 文件不显示设置，就使用默认值"*。
##   因此改那个常量就能一次性改掉所有未显式覆写的关卡。
##
## ⚠ **只影响 hurry 判据的分子与分母**，别的地方一概不受影响：
##   · 分子 = 这批僵尸**目前**的生命值之和；
##   · 分母 = 它们**被生成时**的生命值之和。
##   关卡把本项设为 `false` 时，**两边都不含防具**（本体与每件防具各自独立结算，
##   见 `gameplay/entities/zombie.gd`）。
##
## ⚠ **只有关卡级这一层**（业主第 66 轮裁定：*"只在关卡级"*）——
##   不进 `WavePacingData` 的三级覆盖体系（那套是给**时间参数**用的）。
@export var count_armor_health_in_hurry: bool = DEFAULT_COUNT_ARMOR_HEALTH_IN_HURRY


## **本关 hurry 判据的最终口径**（**唯一读取入口**，给 `WaveDirector` 用）。
##
## 返回 `true` = 防具血量**计入**；`false` = 只算本体血量。
##
## ⚠ 为什么要有这个函数而不是让调用方直接读字段：
##   `WaveDirector` 对 `level` 是**鸭子类型**访问（它只要求对方有需要的成员），
##   由本函数统一兜底，调用方不必再判断"这个关卡数据有没有这个字段"。
##   ⚠ 方法名**故意**与字段名不同（`hurry_` 前缀）：GDScript 里
##   同名的成员与方法会解析失败。
func hurry_counts_armor_health() -> bool:
	return count_armor_health_in_hurry


# ---------------------------------------------------------------------------
# 每关使用次数限制的修正（第 34 轮新增）
# ---------------------------------------------------------------------------
##
## ── 业主第 34 轮的规格（原文）────────────────────────────────
##   *"请为关卡设计 3 个新的变量（每个变量都可以接受单一数值，也可以是数组，
##   用来控制这个关卡在不同难度下的分化）：有使用次数限制的植物在这一关会获得的
##   额外使用次数（默认值为 0，允许接受负数，负数意味着使用次数减少而不是增加）。
##   有使用次数限制的植物在这一关的额外使用次数的倍率（默认值为 1.0，浮点数）。
##   倍率运算的取整模式（默认为四舍五入取整。枚举：四舍五入取整，向下取整，
##   向上取整）。先进行倍率运算，再进行额外次数的运算。例如如果一个关卡令植物的
##   可使用次数 +1 和 ×2，那么樱桃炸弹在这一关可以使用 3 次。
##   这不应影响不受使用次数限制的植物。"*
##
## ── 算式（唯一实现 = `resolved_plant_use_limit()`）────────────
##
##     最终次数 = max(0, 取整(基础次数 × 倍率) + 额外次数)
##
##   例：樱桃炸弹基础 1 次，关卡给 +1 与 ×2 -> 取整(1×2) + 1 = **3 次** ✓
##   例：基础 0 次（业主："默认状态下不能使用"），关卡给 +1 -> 0 + 1 = **1 次**
##   例：基础 1 次，关卡给 -1 -> 1 + (-1) = **0 次**（这一关不许用）
##
## ── "单一数值 / 数组"的写法（与 `spawn_budget` 完全同一套）──────
##   `2`          -> 三档难度都是 2
##   `[1, 2, 3]`  -> 简单 1 / 普通 2 / 困难 3（顺序固定按 `Difficulty.ALL`：由易到难）
##   取值规则、缺档时的回退全部复用 `Difficulty.array_value()` / `array_int()`
##   （那是第 29 轮就定下的**唯一**实现，本文件不再抄一份）。
##
## ⚠ **不受使用次数限制的植物（`use_limit_per_level < 0`）不参与任何修正**
##   （业主："这不应影响不受使用次数限制的植物"）—— 这条判断在
##   `resolved_plant_use_limit()` 的**第一行**，因此不存在"某条路径漏了它"。

## 有使用次数限制的植物在这一关获得的**额外使用次数**（可以按难度写数组）。
## 缺省 0。**允许负数**（业主："负数意味着使用次数减少而不是增加"）。
@export var plant_use_extra_uses: Variant = 0

## "基础次数 × 本倍率"才是这一关的次数（可以按难度写数组）。缺省 1.0（浮点数）。
@export var plant_use_multiplier: Variant = 1.0

## 上面那个倍率算完之后**怎么取整**（取值见 `core/rounding.gd`：round / floor / ceil）。
## 缺省 `round`（四舍五入），也可以按难度写一个字符串数组。
@export_custom(PROPERTY_HINT_ENUM, "round,floor,ceil") var plant_use_rounding: Variant = Rounding.ROUND


## 这一关在某个难度下给的**额外使用次数**
func plant_use_extra_uses_for(difficulty) -> int:
	return Difficulty.array_int(plant_use_extra_uses, difficulty, 0)


## 这一关在某个难度下的**使用次数倍率**
func plant_use_multiplier_for(difficulty) -> float:
	return Difficulty.array_value(plant_use_multiplier, difficulty, 1.0)


## 这一关在某个难度下的**取整模式**（允许写成单个记号，也允许按难度写数组）
func plant_use_rounding_for(difficulty) -> StringName:
	var value = plant_use_rounding
	if value is Array or value is PackedStringArray:
		var list: Array = value
		if list.is_empty():
			return Rounding.ROUND
		var index := Difficulty.index_of(difficulty)
		if index < 0:
			index = Difficulty.index_of(Difficulty.NORMAL)
		index = mini(index, list.size() - 1)
		return Rounding.normalize(list[index])
	return Rounding.normalize(value)


## **这一关里某个"基础使用次数"最终是多少次**（**唯一**的实现，见上面那段算式）。
##
## `base_limit` 就是 `PlantData.use_limit_per_level`：
##   `< 0` = 不受限制 -> **原样返回**（不参与任何修正）；
##   `>= 0` = 受限制 -> 走倍率 + 额外次数，并且夹到不低于 0（负数次数没有意义）。
##
## `difficulty` 留空 = 用**这一局锁定的难度**（`active_difficulty()`）——
## 与"难度在关卡开始那一刻锁定"（第 32 轮）同一条规则。
func resolved_plant_use_limit(base_limit: int, difficulty = null) -> int:
	if base_limit < 0:
		return -1
	var active = active_difficulty() if difficulty == null else difficulty
	var scaled := Rounding.apply(
		float(base_limit) * plant_use_multiplier_for(active),
		plant_use_rounding_for(active))
	return maxi(0, scaled + plant_use_extra_uses_for(active))


# ---------------------------------------------------------------------------
# 难度（第 29 轮新增：关卡可以逐档覆写难度系数）
# ---------------------------------------------------------------------------

## 本关**自己声明的难度**（`core/difficulty.gd` 的记号：`&"easy"` / `&"normal"` / `&"hard"`）。
## 缺省 = 普通难度。
##
## ── ⚠ 设计原则：**关卡不应当覆写难度**（第 31 轮业主确立）────────
##   难度是**玩家的全局设置**（`core/game_settings.gd` 的 `global_difficulty`），
##   在**进入关卡之前**定下来，进关之后不能改（改全局难度会让上一局的进度作废）。
##
##   因此这个字段在运行时**会被全局难度覆盖** —— 它只在下面那种
##   "关卡锁定难度"的情况下才说了算。
##
## ⚠ 用 `@export_custom` + `PROPERTY_HINT_ENUM` 而**不是** `@export_enum`：
##   `@export_enum` 不接受 `StringName` 变量（引擎会报
##   "annotation requires a variable of type int / String / …"）。
##   本工程另外两个枚举类字段（`PlantData.attack_form` / `ZombieData.size`）
##   用的也是 `@export_custom`，这样三处写法一致。
@export_custom(PROPERTY_HINT_ENUM, Difficulty.HINT) var difficulty: StringName = Difficulty.NORMAL

## **本关是否锁定难度**（第 31 轮新增，缺省 false）。
##
##   false（缺省）：用玩家的**全局难度**（本关的 `difficulty` 只是占位、会被覆盖）；
##   true         ：用**本关自己写的** `difficulty`，忽略玩家的全局设置。
##
## ── 谁需要它 ────────────────────────────────────────────────
##   ① **测试期**：想固定试某一档，又不想改全局设置；
##   ② **将来的挑战关卡**：业主明确"挑战关卡可以就用这个方法锁定以困难难度运行，
##      而不管玩家设置的全局难度是多少"。
@export var lock_difficulty: bool = false


## **这一局实际使用的难度**（**唯一**读取入口）。
##
## 规则见上面两个字段：没锁定就用玩家的难度，锁定了就用本关写的。
##
## ⚠ 第 32 轮起"玩家的难度"走 `GameSettings.difficulty_for_run()` 而不是直接读
##   `global_difficulty`：关卡开始的那一刻难度就被**锁进本局**了，之后玩家改全局难度
##   对本局不生效（见 `core/game_settings.gd` 的 `run_difficulty`）。
##
## ⚠ 除它之外，**任何代码都不应该直接读 `difficulty`** ——
##   否则"全局难度优先"这条规则会在各处被抄成不同的样子。
func active_difficulty() -> StringName:
	if lock_difficulty:
		return Difficulty.normalize(difficulty)
	return GameSettings.difficulty_for_run()

## **每个难度的难度系数覆写表**（键 = 难度记号，值 = 系数）。
## 缺省为空 = 三档都用 `Difficulty.DEFAULT_FACTORS` 的缺省值
## （简单 0.333333 / 普通 0.5 / 困难 0.666667）。
##
## ⚠ 与 `spawn_budget_factors`（预算系数）不是一回事，见那里的说明。
@export var difficulty_factors: Dictionary = {}


## **本关当前的难度系数**（8.2 条件 1 与出怪预算系数都用它）。
##
## 这是"难度系数"的**唯一读取入口** —— 调用方不要自己去查表，
## 否则"关卡覆写"与"非法难度兜底"这两条规则会在各处被抄成不同的样子。
##
## 第 29 轮之前这里是一个可自由赋值的 `@export var difficulty_factor: float`；
## 现在改成函数，值由 `difficulty` + `difficulty_factors` 推出来。
func current_difficulty_factor() -> float:
	return Difficulty.factor(active_difficulty(), difficulty_factors)


# ---------------------------------------------------------------------------
# 旗帜波的缺省额外出怪（第 29 轮）
# ---------------------------------------------------------------------------

## **旗帜波在没有明确指定"额外出怪"时，默认额外出哪些怪**。
##
## 业主第 29 轮给的缺省规则：*"普通波没有；旗帜波为一个旗帜僵尸"*。
## 因此本字段的缺省值是 `[{"zombie": 旗帜僵尸, "count": 1}]`，
## 由 `_default_flag_extra_spawns()` 实现（**只有一处**，便于将来换成别的怪）。
##
## 关卡可以整关覆写它（例如"本关的旗帜波多出一只路障僵尸"）；
## 单波可以用 `WaveData.extra_spawns_overridden = true` 单独覆盖。
##
## ⚠ 留空 = **用缺省规则**（旗帜僵尸），不是"什么都不要出"。
##   要表达"什么都不要出"请写 `extra_spawns_overridden = true` + 空的 `extra_spawns`。
@export var default_flag_extra_spawns: Array[Dictionary] = []


## 取"旗帜波的缺省额外出怪"（本关没写 -> 业主规定的缺省规则：一只旗帜僵尸）。
##
## 返回的是**条目列表**（`WaveData` 的固定出怪格式），不是资源数组 ——
## 这样"关卡覆写"与"缺省规则"在调用方看来完全一样。
func flag_default_extra_spawns() -> Array:
	if not default_flag_extra_spawns.is_empty():
		return default_flag_extra_spawns
	return _default_flag_extra_spawns()


## 业主规定的缺省值：**一只旗帜僵尸**。
##
## 资源路径写在这里而不是"让 .tres 去引用"，是为了让缺省值在
## "关卡文件里一个字都没写"的情况下也成立（字段缺省值机制的要求）。
static func _default_flag_extra_spawns() -> Array:
	var result: Array = []
	var path := "res://data/zombies/flagzombie.tres"
	if ResourceLoader.exists(path):
		result.append({"zombie": load(path), "count": 1})
	return result

