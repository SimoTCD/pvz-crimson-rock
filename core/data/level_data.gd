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
# 草坪尺寸（1.1：行列数由关卡提供，支持将来的 6 横行）
# ---------------------------------------------------------------------------

## 草坪行数（横向行数）
@export var lawn_rows: int = GameConstants.LAWN_ROWS_DEFAULT
## 草坪列数（竖向列数）
@export var lawn_cols: int = GameConstants.LAWN_COLS_DEFAULT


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
## 它服务的是"开始游戏之前"的关卡介绍（还没做界面），因此**允许为空**
## （为空就是"这一关不做预告"），也允许列得比实际更宽泛。
@export var zombie_roster: Array[Resource] = []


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

