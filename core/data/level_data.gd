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
## 玩家设置（第 31 轮）："玩家在进关前选的全局难度"是他的设置，不是关卡数据
const GameSettings = preload("res://core/game_settings.gd")


# ---------------------------------------------------------------------------
# 身份
# ---------------------------------------------------------------------------

## 生成点数预算系数的**缺省值**（业主规则第 5 条：三个难度的缺省值都为 1.0）。
const SPAWN_BUDGET_FACTOR_DEFAULT := 1.0

## 资源 ID（2.1）
@export var id: StringName = &""
## 关卡名走国际化键（11.1）
@export var name_key: String = ""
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
## 注意区分两件事：
##   1. 这里列的是"本关能用哪些植物"（长度不限）；
##   2. 玩家**实际携带**几张由**卡槽数量**决定（初始 5 个，见
##      `GameConstants.CARD_SLOTS_DEFAULT`；将来可由升级增加），
##      具体怎么挑（卡牌选择界面）仍属未定事项 14.4 第 29 项。
@export var available_plants: Array[Resource] = []

## **本关禁止玩家携带的植物**（第 42 轮续新增；元素是 `PlantData`）。
##
## 业主第 42 轮续的规格：*"关卡可以显式禁止玩家将某些植物携带入本关，
## 缺省为不禁用任何植物。被当前关卡禁用的植物置灰且有一个锁定图标，
## 但仍然可以交互，点击时不能被携带进入卡槽，但照常能看到这个植物的预览块、
## 名字、简介、从图鉴中查看按钮等等，但简介下面加一行红字提示玩家：
## 当前关卡不能使用 %s。"*
##
## ⚠ 它与"未解锁"是**两件事**，因此两者用完全不同的表达：
##   · **未解锁** = 它根本不在 `available_plants` 里 —— 玩家看不到这张卡；
##   · **被这一关禁用** = 它在 `available_plants` 里（玩家解锁了、图鉴里查得到），
##     只是**这一关不许带** —— 卡片置灰 + 锁图标 + 一行红字说明。
##
## ⚠ 留空 = 不禁用任何植物（缺省，也是绝大多数关卡的样子）。
@export var banned_plants: Array[Resource] = []


## 这一关禁用携带这一株吗（**唯一**读取入口：选卡界面与 `--verify` 都调它）。
##
## 判据用**资源本身**（不是 id）：`available_plants` 与 `banned_plants` 引用的是
## 同一批 `PlantData` 资源实例（`load()` 会命中同一份缓存），因此 `==` 是可靠的。
func is_plant_banned(plant: Resource) -> bool:
	if plant == null or banned_plants.is_empty():
		return false
	for entry in banned_plants:
		if entry == plant:
			return true
	return false

## 波次表。设计文档 8.5：波次的基础时间参数有全局默认值，关卡可覆写。
## 元素是 `WaveData`（`core/data/wave_data.gd`，路线图 E1 定义）。
##
## 这一关有几波、每波分别是普通波还是旗帜波、每波出什么，全在这张表里。
@export var waves: Array[Resource] = []


# ---------------------------------------------------------------------------
# 玩家看得到的"本关会出哪些僵尸"（第 29 轮新增，**纯展示**）
# ---------------------------------------------------------------------------
##
## ⚠ **它不定义本关实际会出什么**（业主第 29 轮明确："这个东西只是给玩家看的，
##   它本身不定义本关卡实际上出哪些僵尸"）。实际出怪完全由 `waves` 里
##   每一波的解锁 / 锁定与预算决定。
##
## 它服务的是"开始游戏之前"的关卡介绍（**第 42 轮做了**：见
## `gameplay/battle/level_intro.gd`），因此**允许为空**
## （为空 = "自动读这一关会解锁的所有僵尸"，见 `resolved_zombie_roster()`），
## 也允许列得比实际更宽泛。
@export var zombie_roster: Array[Resource] = []

## **开场要展示的僵尸名单**：每项 `{"zombie": ZombieData, "count": 数量}`。
##
## 业主第 42 轮的规格：*"关卡可以显式设置：展示哪些僵尸，每种僵尸展示几个。
## 如果关卡不显示设置，缺省值是直接读取这个关卡会解锁的所有僵尸的种类，
## 每种僵尸展示一个。"*
##
## ── 两种写法 ────────────────────────────────────────────────
##   1. **紧凑写法**（推荐，与波次的固定出怪同一套写法）：
##      `[{"zombie": ExtResource("201_zombie"), "count": 3}]`
##      —— `count` **缺省 1**。
##   2. **逐项写法**：`[{"zombie": ...}, {"zombie": ...}]` —— 一种一只。
##
## ⚠ 留空 = **自动推导**（这一关会解锁的僵尸各一只），不是"这一关不做预告"。
##   要表达"什么都不展示"请写 `zombie_lineup_overridden = true` + 留空本字段
##   （与 `WaveData.extra_spawns_overridden` 同一套约定：`@export` 分不清
##   "没写"与"写了空数组"）。
@export var zombie_lineup: Array[Dictionary] = []

## 是否**显式**指定了 `zombie_lineup`（true = 就用它，即使它是空的）。
##
## ⚠ 这也是**兼容开关**：第 29~41 轮那份"纯展示"的名单叫 `zombie_roster`，
##   本字段为 false 时，`resolved_zombie_roster()` 会先看 `zombie_roster`
##   （业主第 29 轮那种"显式列几个"的写法照旧生效），再看波次推导。
@export var zombie_lineup_overridden: bool = false


## **这一关开场要展示的僵尸名单**（**唯一**读取入口）。
##
## 返回 `Array[Dictionary]`，每项 `{"zombie": ZombieData, "count": >= 1}`，
## 顺序 = 展示顺序（同一行内从左到右）。
##
## ── 取值优先级 ──────────────────────────────────────────────
##   1. `zombie_lineup_overridden` 为 true -> 用 `zombie_lineup`（空就是真的不展示）；
##   2. `zombie_lineup` 非空 -> 用它；
##   3. `zombie_roster` 非空 -> 用它（第 29 轮那份"纯展示"名单，每种一只）；
##   4. 都没有 -> **读这一关会解锁的所有僵尸**（业主第 42 轮的缺省规则），
##      按"首次解锁的顺序"排列，每种一只。
##
## ⚠ 第 4 条的推导**复用出怪队列的唯一实现** `WaveSpawnQueue.accumulate_unlocks()`
##   （先解锁、后锁定，按 `id` 去重、保持首次解锁顺序），因此
##   "开场预告的名单"与"真的会出的怪"在**同一个难度**下不可能对不上。
##   难度取 `active_difficulty()` —— 与出怪、预算、使用次数读的是同一档
##   （第 32 轮："难度在关卡开始的那一刻锁定"）。
func resolved_zombie_roster() -> Array[Dictionary]:
	if zombie_lineup_overridden:
		return _normalize_lineup(zombie_lineup)
	if not zombie_lineup.is_empty():
		return _normalize_lineup(zombie_lineup)
	if not zombie_roster.is_empty():
		var from_roster: Array[Dictionary] = []
		for zombie in zombie_roster:
			if zombie != null:
				from_roster.append({"zombie": zombie, "count": 1})
		return from_roster
	# 缺省规则：这一关会解锁的所有僵尸，每种一只
	var result: Array[Dictionary] = []
	for zombie in unlocked_zombies():
		result.append({"zombie": zombie, "count": 1})
	return result


## **这一关在各个难度下会解锁的全部僵尸**（顺序 = 首次解锁顺序，按 `id` 去重）。
##
## 用的就是出怪队列的累积规则（先解锁后锁定），因此它与"实际会出什么"一致。
func unlocked_zombies(difficulty = null) -> Array:
	var active = active_difficulty() if difficulty == null else difficulty
	return WaveSpawnQueue.accumulate_unlocks(waves, waves.size() - 1, [], active)


## 把 `zombie_lineup` 归一成"每项都有 `zombie` 与 `count >= 1`"的形状，
## 并跳过坏数据（没有 `zombie` 的项）。
##
## ⚠ 归一放在这里而不是界面里：开场演出只想知道"画哪几只、各画几个"，
##   数据脏了不该让屏幕上出现一个空框（`--verify` 会报，但运行时也不能崩）。
static func _normalize_lineup(entries: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var zombie: Resource = item.get("zombie")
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
# 波次的时间参数（第 29 轮业主给定，**关卡可以逐项覆写**）
# ---------------------------------------------------------------------------
##
## ── 机制（业主第 29 轮的原文，实现见 `gameplay/battle/wave_director.gd`）──
##   1. 选完植物卡后播放 "READY... SET... PLANT!"（约 1.5 秒，可跳过），
##      动画结束后游戏正式开始；
##   2. 再过 `next_wave_countdown_first_wave × (1 − 难度系数)` 厘秒进入第一波；
##   3. 若存在下一波：当"本波经历的时间 >= `next_wave_countdown_min`"**且**
##      (A **或** 本波经历的时间 >= B + C) 为真时进入下一波。其中
##        A = 本波**直接生成**的敌人（不含衍生物）及其防具的生命值之和
##            降至"本波开始时的初始值 × 难度系数"或更低；
##        B = `next_wave_countdown`（下一波是旗帜波时改为 `next_wave_countdown_before_flag`）；
##        C = `rand(next_wave_countdown_range_max + 1)`（每波重新抽一次）；
##   4. 若不存在下一波（最后一波）：当且仅当场上没有任何敌人（含衍生物）时获胜；
##   5. 普通波立即生成僵尸；旗帜波先播放"一大波僵尸正在接近"（约 5 秒、不可跳过），
##      并在预警第一帧同时开始 `next_wave_countdown_flag_hint` 厘秒的倒计时，
##      倒计时一到就生成僵尸（**不等动画放完**）。
##
## ⚠ 第 2 条里那个 `× (1 − 难度系数)` 的读法：业主的原话是
##   "在经过了 `next_wave_countdown_first_wave*(1-难度系数)` 厘秒之后"，
##   因此**难度越高、首波来得越快**（困难 0.666667 -> 只用 1/3 的等待时间）。
##   这与"条件 1 里难度越高、阈值越高、越晚提前推进"是**两个不同方向**的作用，
##   两者都照业主的公式实现，不做"统一"。

## 首波出怪倒计时常量（厘秒）。实际等待 = 本值 × (1 − 难度系数)。
@export var next_wave_countdown_first_wave: int = 3600
## 普通波出怪倒计时**基准**（厘秒）。用作条件 2 里的 B。
@export var next_wave_countdown: int = 2800
## 倒计时的**随机范围参数上限**（厘秒）：C = `rand(本值 + 1)`，即 [0, 本值] 的整数。
@export var next_wave_countdown_range_max: int = 400
## **旗帜波之前**的倒计时基准（厘秒）：下一波是旗帜波时用它替换 `next_wave_countdown`。
@export var next_wave_countdown_before_flag: int = 4300
## 出怪倒计时**下限**常量（厘秒）：两波之间的最小间隔（8.2 的"最小间隔时间"）。
@export var next_wave_countdown_min: int = 400
## 旗帜波预警之后多久生成僵尸（厘秒）。与预警动画的时长一致（约 5 秒）。
@export var next_wave_countdown_flag_hint: int = 500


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

