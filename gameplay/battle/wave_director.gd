extends Node

## **波次推进**（第 29 轮新增，路线图 E2 + E3）。
##
## ── 它负责什么 ──────────────────────────────────────────────
##   1. **开局等待**：READY... SET... PLANT! 动画结束后（由 `begin()` 告知），
##      把波次推进倒计时设为 `首波倒计时常量 × (1 − 难度系数)` 厘秒，归零即进入第一波；
##   2. **波次推进倒计时**：每厘秒自减 1；归零时若下一波存在就推进过去
##      （并重置倒计时与两个加速 flag），否则什么都不做；
##   3. **条件加速**（倒计时**可以被条件控制**，但不是立即推进）：
##      这一波生成的僵尸打掉一半以上 -> 压到 `加速推进倒计时上限`；
##      之后场上清空 -> 再压到 `立即推进倒计时上限`；
##      ⚠ 判据的分子分母覆盖**同一批**僵尸（这一波已出场的那些），
##        分母是它们**被生成时**的生命值 —— 见 `_health_ratio_reached()`；
##      ⚠ 第 66 轮：关卡级开关 `LevelData.count_armor_health_in_hurry`
##        决定这个判据**是否计入僵尸防具的生命值**（缺省**不计入**，
##        只算本体）—— 分子与分母用同一个口径。
##   4. **出怪**：进入一波时向 `wave_spawn_queue.gd` 要一份队列，然后按队列里的
##      `delay_cs` 逐个生成僵尸（生成动作交给外面注入的 `spawn_handler`）；
##   5. **旗帜波预警**："一大波僵尸正在接近"的预警窗口
##      （`旗帜波预警时长` 厘秒）**先于**僵尸出场 ——
##      ⚠ 预警窗口期间**波次推进倒计时冻结**（业主第 63 轮裁定）；
##   6. **胜利判定**：最后一波出完且场上一个敌人都不剩 -> `finished("victory")`。
##
## ── 它不负责什么（划清界限）─────────────────────────────────
##   - **不建节点**：真正"生成一只僵尸"由注入的 `spawn_handler` 做
##     （实机是 `ZombieManager.spawn()`，无头自测是一个记录用的替身）。
##     这样"什么时候出怪、出几只、出在哪一行"这套逻辑可以完全无头验证。
##   - **不做失败判定**：僵尸进家的那条路在 `ZombieManager.zombie_reached_house`
##     （7.2 的接入点），属于 E4。
##   - **不画任何东西**：预警横幅由 `ui/wave_banner.gd` 画，本类只发
##     `flag_warning`（旗帜波）与 `final_wave`（最后一波的第一只僵尸落地，第 48 轮）。
##
## ── 时间单位 ────────────────────────────────────────────────
##   全程**厘秒**、全程整数（1 物理步 = 1 厘秒，见 4.8）。
##   乱数只用于"倒计时的随机量"与"出怪的行 / 权重"，
##   全部来自 `level.random_seed` 的固定种子（4.7 第 4 条），因此可复现。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveDirector = preload("res://gameplay/battle/wave_director.gd")
## 引用。

const WaveSpawnQueue = preload("res://gameplay/battle/wave_spawn_queue.gd")

## 阶段（本类是显式的状态机：每个阶段做什么一目了然，也便于调试读数）
##   0 空闲（还没开始）：等 `begin()`
##   1 等首波：倒计时 = `首波倒计时常量 × (1 − 难度系数)`
##   2 旗帜波预警：不能被打断的窗口，窗口到头才出怪（**推进倒计时在此期间冻结**）
##   3 一波进行中：按队列出怪 + 推进倒计时自减 + 条件加速
##   4 全部结束（胜或负）
const PHASE_IDLE := 0
const PHASE_FIRST_WAIT := 1
const PHASE_FLAG_WARNING := 2
const PHASE_IN_WAVE := 3
const PHASE_DONE := 4

## 结束原因
const RESULT_VICTORY := &"victory"
const RESULT_DEFEAT := &"defeat"

## **清场后延迟多久才真的判胜**（第 57 轮；单位厘秒 = 1/100 秒）。
##
## 业主的规格：*"当最后一个僵尸被消灭后，不要立即结束游戏并让玩家获胜，
## 而是等待1秒之后再进行一次检测，如果1秒后场上真的的确没有任何僵尸了，
## 那么才结束游戏并让玩家获胜。"*
##
## ⚠ **1 秒 = 100 厘秒**（本工程 1 物理步 = 1 厘秒，见文件头）。
const VICTORY_DELAY_CS := 100

## 首波倒计时开始了（参数：等待多少厘秒）。调试与自测用。
signal first_wave_scheduled(wait_cs: int)
## 进入了一波（参数：波次序号，**从 1 数起**、是不是旗帜波）。
## 旗帜波在这个信号**之后**还有一个 `next_wave_countdown_flag_hint` 的预警窗口。
signal wave_started(wave_number: int, is_flag: bool)
## 旗帜波的预警窗口开始（参数：多少厘秒之后出怪）。
signal flag_warning(hint_cs: int)
## **最后一波的第一只僵尸真的落地了**（第 48 轮新增，不带参数）。
##
## 业主的规格："当游戏的最后一个波的第一个僵尸被生成的那一刻，播放这个最后一波预警横幅"。
## 本类只发信号（不画任何东西，见文件头）；接线在 `Battle._on_final_wave()`。
##
## ⚠ 判据是"**最后**一波 + **第一只真的生成出来的**僵尸"：
##   · 不是"最后一波开始的那一刻"（业主要的是僵尸落地那一刻）；
##   · 生成失败（`spawn_handler` 返回空）不算落地，因此不会触发它。
signal final_wave
## 一波的僵尸开始出场（参数：波次序号、这一波出多少只）。
## ⚠ 它比 `wave_started` **晚**（普通波晚 0 厘秒、旗帜波晚一个预警窗口）。
signal wave_deployed(wave_number: int, count: int)
## 生成了一只僵尸（参数：僵尸节点、`ZombieData`、行号、是不是"额外的固定出怪"）
signal zombie_spawned(zombie, data, row: int, is_extra: bool)
## 这一波出出来的僵尸被清光了（参数：波次序号）
signal wave_cleared(wave_number: int)
## **玩家拿到了一个叶绿素**（参数：当前总数）
##
## 第 29 轮：携带者死亡时发出。叶绿素的**具体功能本期不实现**（业主明确），
## 因此这里只做"计数 + 通知"。
signal plant_food_gained(total: int)
## 整关结束（参数：`RESULT_VICTORY` / `RESULT_DEFEAT`）
signal finished(result: StringName)

var level: Resource = null
var grid = null

## 阶段（见上面的 `PHASE_*`）
var phase: int = PHASE_IDLE
## 当前波次下标（**从 0 数起**；-1 = 还没进过任何一波）
var wave_index: int = -1
## 当前这一波的已解锁集合（跨波累积，见 `wave_spawn_queue.accumulate_unlocks()`）
var unlocked: Array = []

## **玩家当前的叶绿素数量**（第 29 轮的字段；第 34 轮起**改由记账处持有**）。
##
## ⚠ 第 29~33 轮这个字段就是叶绿素的唯一出处。第 34 轮叶绿素有了**两个消耗方**
##   （种奇兵植物、喂植物），而它们都不该认识波次管理器，于是计数搬到了
##   `core/plant_food_bank.gd`，由 Battle 建好之后**注入**给这边（见 `plant_food_bank`）。
##
##   本字段因此退化成**没有注入记账处时的兜底**（无头自测、早期脚本）：
##   那时行为与第 29~33 轮逐字一致。**注入之后它恒为 0，没有任何读取方**
##   —— "两份数字"正是要避免的事，见 `plant_food_count()`。
var plant_food: int = 0
## 叶绿素的记账处（第 34 轮注入，见 `core/plant_food_bank.gd`）
var plant_food_bank = null
## **上一波没发完、要顺延到这一波的叶绿素数量**（业主："多余的 plant food 会额外加到下一波"）
var _plant_food_carryover: int = 0


## 注入叶绿素的记账处（由 Battle 在 `setup()` 之后调用）。
func set_plant_food_bank(bank) -> void:
	plant_food_bank = bank


## **玩家现在有几个叶绿素**（唯一读取入口：有记账处就问它，否则用本类的兜底计数）。
func plant_food_count() -> int:
	if plant_food_bank != null:
		return int(plant_food_bank.count)
	return plant_food

## 生成回调：`func(data: Resource, row: int) -> Node`。
## 返回生成出来的僵尸节点（`null` = 生成失败，本类会照常继续）。
var spawn_handler = null

## 当前这一波的出怪队列（见 `wave_spawn_queue.gd`）与"已经出到第几只"
var _queue: Array = []
var _queue_cursor: int = 0
## 当前这一波直接生成的僵尸（**不含衍生物**由 `is_derivative` 判定）。
## 业主用它算"条件加速：剩余生命值之和"的基数。
var _wave_zombies: Array = []
##
## ── 本波"已生成僵尸"的生命值账（第 65 轮修）────────────────────
##
## ⚠ **两个量必须覆盖同一批僵尸**（业主第 65 轮的要求）：
##   · `_wave_generated_health` —— 这批僵尸**被生成时**的生命值之和
##     （本体 + **生成那一刻携带的**防具）；
##   · `_remaining_wave_health()` —— 这批僵尸**目前**的生命值之和。
##   判据 = `目前 ≤ 难度系数 × 被生成时`。
##
## ⚠ **第 65 轮之前这里是错的**：分母用的是 `_planned_total_health()`
##   （**整波计划**的血量，含还没出场的那些），分子却只统计**已出场**的
##   当前血量 —— 两个量覆盖的僵尸集合不一致，于是**第一只僵尸刚落地、
##   满血无损时分子就已经远小于阈值，hurry 被立刻置位**
##   （业主报的现象：*"波次倒计时在场上的僵尸的生命值没有降到难度阈值的
##   比例之下的情况还会进入 hurry"*）。
##
## ⚠ 为什么分母要**逐只累加**而不是"整波计划一次性算"：
##   业主的原话是"这一波生成的所有的僵尸（连同其生成时携带的防具）"——
##   "**这一波生成的**"指**已经出场**的那些，基准就是它们各自的生成时刻。
##   出怪是错峰的（`wave_spawn_queue.gd` 每只隔 50~500 厘秒），
##   整波计划总血量在第一只落地时就已全额计入分母，正好制造了那个 bug。
##
## ⚠ **第 66 轮：分子分母的"是否含防具"由关卡的开关统一决定**
##   （`LevelData.count_armor_health_in_hurry`，缺省**不计入**）：
##   · 不计入（缺省）：分母 = 生成时的**本体**血量之和，分子 = 目前的**本体**血量之和；
##   · 计入：分母 = 生成时的本体 + 防具之和，分子 = 目前的本体 + **还活着的**防具之和。
##   ⚠ 两边**必须**同一口径，否则那个比例没有意义。
var _wave_generated_health: int = 0
## 本波已经经历了多少厘秒（出怪队列的 `delay_cs` 与它比较）
var _wave_elapsed_cs: int = 0
##
## ── 波次推进倒计时（第 63 轮：**本机制的驱动量**）──────────────────
##
## ⚠ 语义：**"距离下一波还有多少厘秒"**。
##   · 游戏正式开始时 = `首波倒计时常量 × (1 − 难度系数)`；
##   · 每进入一波（含第一波）重置为
##     `下一波倒计时基础值 + rand(浮动值上限 + 1) + (本波是旗帜波 ? 旗帜波额外倒计时 : 0)`；
##   · 每个物理步自减 1（**旗帜波预警窗口期间除外**，见 `tick()`）；
##   · 降到 <= 0 时：下一波存在 -> 推进；不存在 -> **什么都不做**
##     （业主原话："如果下一波不存在，倒计时无论是多少都不会推进下一波"）。
##   · 被条件加速时压低（见 `_apply_countdown_cap()`），**不会**被拉高。
var _advance_countdown_cs: int = 0
## 这一次倒计时**刚被重置成多少**（调试读数与"剩余/总量"显示用；`-1` = 没在倒计时）
var _advance_countdown_total_cs: int = -1
##
## ── 两个加速 flag（第 63 轮）────────────────────────────────────
##
## ⚠ **"本波加速推进"**（`hurry`）：本波出的所有僵尸的本体 + 防具总生命值之和
##   降至 `难度系数` 或以下的比例时置位。此后不可撤销（直到进入下一波）。
##   ⚠ 第 66 轮：**"本体 + 防具"是否含防具由关卡开关决定**
##     （`LevelData.count_armor_health_in_hurry`，缺省**不计入** → 只算本体）。
## ⚠ **"本波立即推进"**（`rush`）：**在 hurry 已经成立的前提下**，
##   一旦场上没有任何僵尸就置位。
##   置位时都只把倒计时**压到**对应的上限（`min(剩余, 上限)`），
##   并不是"立刻跳波" —— 真正的推进仍然只由倒计时归零触发。
var _hurry_applied: bool = false
var _rush_applied: bool = false
## 旗帜波预警窗口的**剩余**时长（`-1` = 当前不在预警窗口里）
var _wait_cs: int = -1
## 旗帜波预警窗口的总时长（调试读数用）
var _wait_total_cs: int = 0
## ⚠ **第 65 轮删除**：`_wave_spawned_total` / `_wave_spawned_count`（出怪总数与已出数）。
##   它们**只写不读** —— 调试读数里的 `queue %d/%d` 用的是
##   `_queue_cursor` / `_queue.size()`（同一件事的两个来源），而本轮改动
##   让 `_wave_spawned_count` 彻底失去了它唯一的读者（第一只落地时算初始值那段）。
##   按"过时无用内容可安全删除"的约定一并清掉。
## 已经发过 `wave_cleared` 的那一波（避免重复发）
var _cleared_reported_for: int = -1
## "最后一波的第一只僵尸"有没有报过（一关只报一次，见 `final_wave` 信号）
var _final_wave_announced: bool = false
## **待决胜利的倒计时**（第 57 轮）：清场之后**还要等 1 秒**才真的判胜。
##
## `-1` = 没有待决（正常状态）；`>= 0` = 已经清场，正在等它归零。
## 这段时间里只要场上又出现僵尸，就立刻改回 `-1`（取消待决，继续打）。
var _victory_pending_cs: int = -1
## 结束原因（`phase == PHASE_DONE` 之后有效）
var _result: StringName = &""
## 本关的随机数发生器（固定种子，见文件头）
var _rng := RandomNumberGenerator.new()


func setup(level_ref: Resource, grid_ref, spawn_handler_ref = null) -> void:
	level = level_ref
	grid = grid_ref
	spawn_handler = spawn_handler_ref
	var seed_value: int = 20240501
	if level != null and "random_seed" in level:
		seed_value = int(level.random_seed)
	if seed_value == 0:
		seed_value = 20240501      # Godot 把种子 0 当作"未初始化"
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	if not unlocked.is_empty():
		return
	# 第一波之前没有任何僵尸解锁；`wave_spawn_queue` 会按波次表逐波解锁
	unlocked = []


# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

## 开局动画播完了 -> 正式开始（业主："该动画结束后，游戏正式开始"）。
##
## 调用之后立刻进入"等首波"阶段：把波次推进倒计时设为
## `首波倒计时常量 × (1 − 难度系数)` 厘秒。
## 重复调用无效（只在 IDLE 阶段生效）。
func begin() -> void:
	if phase != PHASE_IDLE or level == null:
		return
	phase = PHASE_FIRST_WAIT
	# ⚠ 首波倒计时**不带随机项**（业主第 63 轮的规则里只有"进入一波之后"的
	#   重置公式才有 `rand(...)`），因此这里直接设值而不走 `_reset_advance_countdown()`。
	var wait := _first_wave_wait_cs()
	_set_advance_countdown(wait)
	first_wave_scheduled.emit(wait)


## 首波还要等多少厘秒（业主的公式，见 `level_data.gd` 里的说明）。
##
## ⚠ `1 − 难度系数` 意味着**难度越高、首波来得越快**。这是业主给的公式，
##   照抄，不与"条件加速里难度越高越晚加速"做任何统一。
func _first_wave_wait_cs() -> int:
	if level == null:
		return 0
	# ⚠ 显式标类型：Resource 的成员读出来都是 Variant，
	#   而本工程把"从 Variant 推断类型"当作错误（第 21/29 轮都踩过）。
	var base: float = float(_pacing().first_wave_countdown_cs)
	var factor: float = 1.0 - float(level.current_difficulty_factor())
	return maxi(0, int(round(base * factor)))


## **当前生效的波次推进时间参数**（三级覆盖合并后的结果）。
##
## ⚠ **每一波都重新合并**：单波覆盖（`WaveData.wave_pacing`）必须在这一波
##   开始时生效，而 `current_wave()` 在那一刻才指向新的一波。
func _pacing() -> Resource:
	if level == null:
		return null
	if not level.has_method("resolved_wave_pacing"):
		return null
	return level.resolved_wave_pacing(current_wave())


## **本关的 hurry 判据是否把僵尸防具的生命值算进去**（第 66 轮新增）。
##
## ⚠ **关卡级单层**（业主第 66 轮裁定）：不进 `WavePacingData` 的三级覆盖
##   体系（那套是给**时间参数**用的），只由 `LevelData` 一个字段决定。
##   缺省**不计入**（只算本体血量），缺省值的唯一出处是
##   `LevelData.DEFAULT_COUNT_ARMOR_HEALTH_IN_HURRY`。
##
## ⚠ 鸭子类型兜底：`level` 未必是 `LevelData`（自测替身、老数据），
##   拿不到这个成员时按**缺省**处理（不计入）。
func _counts_armor_health() -> bool:
	if level == null or not level.has_method("hurry_counts_armor_health"):
		return false
	return bool(level.hurry_counts_armor_health())


## 把推进倒计时设成 `total_cs`（同时记下"总量"，供调试读数显示"剩余/总量"）。
func _set_advance_countdown(total_cs: int) -> void:
	_advance_countdown_total_cs = maxi(0, total_cs)
	_advance_countdown_cs = _advance_countdown_total_cs


## 进入一波时**重置**推进倒计时（业主第 63 轮的公式）：
## `下一波倒计时基础值 + rand(浮动值上限 + 1) + (本波是旗帜波 ? 旗帜波额外倒计时 : 0)`
##
## ⚠ 随机项在**进入这一波时抽一次**并固定下来（不是每一步重抽），
##   否则倒计时永远归零不了。
func _reset_advance_countdown(is_flag_wave: bool) -> void:
	var pacing := _pacing()
	if pacing == null:
		return
	var base: int = maxi(0, int(pacing.next_wave_countdown_base_cs))
	var jitter_max: int = maxi(0, int(pacing.next_wave_countdown_jitter_max_cs))
	var flag_extra: int = maxi(0, int(pacing.flag_wave_extra_countdown_cs))
	var total := base + _rng.randi_range(0, jitter_max)
	if is_flag_wave:
		total += flag_extra
	_set_advance_countdown(total)


## **把剩余倒计时压到不超过 `cap_cs`**（条件加速的唯一动作）。
##
## ⚠ 用 `min` 而不是直接赋值：条件可能在倒计时已经很短的时候才成立
##   （例如一波里最后一个僵尸刚死），那时**不应该**把它**拉长**到 500 / 100。
func _apply_countdown_cap(cap_cs: int) -> void:
	var cap := maxi(0, cap_cs)
	if _advance_countdown_cs > cap:
		_advance_countdown_cs = cap


## 每个物理步调用一次（由 `Battle._physics_process()`）。
func tick(cs: int = 1) -> void:
	if cs <= 0 or phase == PHASE_IDLE or phase == PHASE_DONE:
		return

	# ── 旗帜波预警窗口 ────────────────────────────────────────
	# ⚠ **波次推进倒计时在这个窗口里冻结**（业主第 63 轮裁定）：
	#   预警是"这一波正在开始"的动画，不是"等待下一波"的时间 ——
	#   它若照走，就会在僵尸还没出场时把"距离下一波"偷偷吃掉 500 厘秒。
	if phase == PHASE_FLAG_WARNING:
		_tick_flag_warning(cs)
		return

	# ── 等首波：只有一个动作 —— 推进倒计时在走 ────────────────
	if phase == PHASE_FIRST_WAIT:
		_advance_countdown_cs -= cs
		if _advance_countdown_cs <= 0:
			_start_wave(0)
		return

	if phase == PHASE_IN_WAVE:
		_tick_wave(cs)


## 旗帜波预警窗口的每一步：**只**把预警倒计时走完，不碰推进倒计时。
func _tick_flag_warning(cs: int) -> void:
	var remaining := _wait_cs - cs
	if remaining > 0:
		_wait_cs = remaining
		return
	_wait_cs = -1
	_deploy_current_wave()


## 一波进行中的每一步：
##   1. 按队列把到时间的僵尸生成出来；
##   2. 推进倒计时自减；
##   3. 条件加速（血量阈值 -> rush flag -> 清空场上的第二级）；
##   4. 倒计时归零且下一波存在 -> 推进；
##   5. 最后一波没有第 4 步，改为判胜。
func _tick_wave(cs: int) -> void:
	_deploy_due_entries()
	_wave_elapsed_cs += cs
	_prune_wave_zombies()
	_report_cleared_if_any()

	# ── 最后一波：推进倒计时**照走但永不推进**（业主第 63 轮：
	#    "如果下一波不存在，倒计时无论是多少都不会推进下一波"），
	#    胜负只由清场判定。
	if _is_last_wave():
		_advance_countdown_cs -= cs
		_tick_victory(cs)
		return

	# ── 条件加速（只影响倒计时，不直接跳波）────────────────────
	_apply_wave_acceleration()

	# ── 推进倒计时自减 + 归零判定 ─────────────────────────────
	_advance_countdown_cs -= cs
	if _advance_countdown_cs <= 0:
		_advance_to_next_wave()


## **两级条件加速**（业主第 63 轮）：
##   ① "本波加速推进"（hurry）：本波出的所有僵尸的本体 + 防具总生命值之和
##      降至 `难度系数` 或以下的比例 -> 置位，倒计时压到 `加速推进倒计时上限`；
##      ⚠ 第 66 轮：这个"本体 + 防具"**是否含防具由关卡开关决定**
##        （缺省**不含** -> 只算本体，见 `_counts_armor_health()`）；
##   ② "本波立即推进"（rush）：**在 hurry 已成立的前提下**场上没有任何僵尸
##      -> 置位，倒计时再压到 `立即推进倒计时上限`。
##
## ⚠ 两条都只**压低**倒计时（`_apply_countdown_cap()` 用 `min`），
##   真正的"推进"永远只发生在 `_tick_wave()` 末尾的"倒计时 <= 0"那一步 ——
##   因此业主那句"提前到来，但（最多 500 厘秒后）不是立即到来"逐字成立。
func _apply_wave_acceleration() -> void:
	var pacing := _pacing()
	if pacing == null:
		return
	if not _hurry_applied and _health_ratio_reached():
		_hurry_applied = true
		_apply_countdown_cap(int(pacing.hurry_countdown_cap_cs))
	if _hurry_applied and not _rush_applied and _is_field_empty():
		_rush_applied = true
		_apply_countdown_cap(int(pacing.rush_countdown_cap_cs))


## 最后一波的判胜（清场后再等 `VICTORY_DELAY_CS` 复查一次）。
##
## ⚠ **第 57 轮：清场后不立刻结束，而是等 1 秒再复查**（业主原话：
##    *"当游戏进行到最后一波后，当最后一个僵尸被消灭后，不要立即结束游戏并让玩家获胜，
##    而是等待1秒之后再进行一次检测，如果1秒后场上真的的确没有任何僵尸了，
##    那么才结束游戏并让玩家获胜。"*）。
##    为什么需要这 1 秒：可能有僵尸**正在死亡的动画里**、或者是"漏网的一只"
##    （例如被弹射、被打飞、还没登记进本波名单的衍生物）。立刻判胜会让玩家
##    看到"明明还有一只僵尸，却已经结算通关了"。
##    实现：`_victory_pending_cs` 记着"还差多少厘秒才复查"；这段时间里
##    **每一步都重新看一次场上** —— 一旦又出现僵尸就取消待决（继续打），
##    熬满 1 秒且仍然空场才真正 `_finish(RESULT_VICTORY)`。
func _tick_victory(cs: int) -> void:
	if _is_field_empty():
		if _victory_pending_cs < 0:
			# 第一次清场 -> 开始 1 秒的待决窗口
			_victory_pending_cs = VICTORY_DELAY_CS
		else:
			_victory_pending_cs -= cs
			if _victory_pending_cs <= 0:
				# 熬满了 1 秒，此刻仍然空场 -> 真的结束
				_victory_pending_cs = -1
				_finish(RESULT_VICTORY)
	else:
		# 又出现僵尸了（漏网的那只 / 衍生物）-> 取消待决，继续打
		_victory_pending_cs = -1


## 条件 A（业主规则原文的直译；第 65 轮按业主澄清改正）。
##
## 判据 = `目前生命值之和 ≤ 难度系数 × 被生成时的生命值之和`，
## **两个量覆盖同一批僵尸**（这一波已经出场的那些）。
##
## ⚠ 第 65 轮之前分子分母覆盖的**僵尸集合不一致**：
##   · 分母 = `_planned_total_health()` = **整波计划**的血量（含还没出场的）；
##   · 分子 = `_remaining_wave_health()` = **已出场**的当前血量。
##   于是一波刚开头、第一只僵尸满血无损时，分子就已经远小于阈值，
##   `hurry` 被**立刻**置位 —— 业主报的现象：
##   *"波次倒计时在场上的僵尸的生命值没有降到难度阈值的比例之下的情况还会进入 hurry"*。
##
## ⚠ 三个必须写清的点：
##   1. **衍生物不计入**（8.2 / 9 节）。判据是数据上的 `is_derivative`
##      （僵尸的 `--- 是否为衍生物`，第 13 轮起就在数据里）。
##   2. **不要求"全部死光"**：只要降到阈值就成立 —— 例如阈值比例 0.5、
##      两个各 500 血的僵尸里死掉一个就满足。
##   3. 阈值可能等于 0（例如难度系数算出 0）：那时"当前总和 <= 0"即成立，
##      也就是"本波的怪全清光了" —— 这是公式的自然结果，不做特判。
##
## ⚠ **第 66 轮：分子分母的"是否含防具"由关卡的开关统一决定**
##   （`LevelData.count_armor_health_in_hurry`，缺省**不计入**）：
##   分子 `_remaining_wave_health()` 与分母 `_wave_generated_health`
##   用**同一个**开关，因此这个比例在两种口径下含义一致 ——
##   都是"这一波打掉了多少比例"。
func _health_ratio_reached() -> bool:
	if _wave_generated_health <= 0:
		# 本波一只怪都没有（例如被覆盖成空表）：没有"剩余生命值"可言，
		# 因此条件 A 不成立（让它靠条件 B 推进，而不是原地卡死）
		return false
	var threshold := int(floor(float(_wave_generated_health)
		* float(level.current_difficulty_factor())))
	return _remaining_wave_health() <= threshold


## 当前这一波**已经出场**的敌人的**当前**生命值之和。
##
## ⚠ 第 65 轮：与 `_wave_generated_health`（分母）覆盖**同一批僵尸** ——
##   分母是它们"被生成时"的值，分子是它们"目前"的值。
##   两者一一对应，比例才有意义。
##
## ⚠ 已死的僵尸已被 `forget_zombie()` 从名单里摘掉，因此**不计入**分子
##   （它们的当前生命值是 0，计不计入都一样）。
##
## ⚠ **第 66 轮：口径随关卡的开关走** ——
##   · 计入防具（`count_armor_health_in_hurry = true`）：读 `total_health()`
##     = 本体 + **还活着的**防具；
##   · **不计入防具（缺省）**：只读**本体**的当前生命值（`body_health()`）。
##   ⚠ 分母（`_generation_health_of()`）用**同一个**开关，
##   否则分子分母口径不一致，比例就没有意义了。
func _remaining_wave_health() -> int:
	var total := 0
	var count_armor := _counts_armor_health()
	for zombie in _wave_zombies:
		if not is_instance_valid(zombie):
			continue
		if count_armor:
			if zombie.has_method("total_health"):
				total += int(zombie.total_health())
		else:
			# 只算本体：`body_health()` = 本体当前生命值（本体与每件防具各自独立结算）。
			# ⚠ 用 `has_method()` 而不是直接读 `health` 字段：鸭子类型下
			#   未必有这个成员，而"本体血量"的语义由 Zombie 自己负责。
			if zombie.has_method("body_health"):
				total += int(zombie.body_health())
	return total


## 场上还有没有敌人（**包括衍生物**，业主："不论是由一波直接生成的敌人，还是衍生物"）。
##
## 判据 = "这一波计划要出的都出完了" 且 "这一波出出来的还一个都没剩"。
## ⚠ **必须两个条件都成立**：只看 `_wave_zombies` 会在"队列还没出完"时
##   误判成清场（大波的第一只刚被打死、后面还有十九只没出）。
func _is_field_empty() -> bool:
	if _queue_cursor < _queue.size():
		return false
	return _wave_zombies.is_empty()


# ---------------------------------------------------------------------------
# 波次切换
# ---------------------------------------------------------------------------

## 开始第 `index` 波。普通波立即出怪；旗帜波先走一个预警窗口。
func _start_wave(index: int) -> void:
	wave_index = index
	_wave_elapsed_cs = 0
	_wave_zombies.clear()
	# 第 65 轮：新一波 -> 分母归零重算（它统计的是"这一波**已出场**僵尸
	# 被生成时的生命值"，因此必须随波次重置）。
	_wave_generated_health = 0
	_cleared_reported_for = -1
	_final_wave_announced = false
	# 第 57 轮：新的一波开始 -> 之前的"待决胜利"作废（那是上一波的状态）。
	_victory_pending_cs = -1
	var wave: Resource = level.waves[index] if index < level.waves.size() else null
	var is_flag: bool = wave != null and wave.is_flag_wave
	wave_started.emit(index + 1, is_flag)
	# 出怪队列在这一刻就算好（它决定"这一波会出多少只"）。
	# ⚠ 队列里的 `delay_cs` 是**从出怪那一刻**起算的，因此旗帜波虽然先播预警、
	#   队列仍然是按预警结束后的那一刻开始计时（与业主"倒计时一到就生成"一致）。
	var built: Dictionary = WaveSpawnQueue.build(level, index, unlocked, _rng)
	_queue = built["queue"]
	unlocked = built["unlocked_after"]
	_queue_cursor = 0
	# 叶绿素（第 29 轮）：上一波没发完的顺延过来，与本波配额一起分配到**随机**几只身上
	_assign_plant_food()

	# ── 第 63 轮：进入一波 -> 重置"波次推进倒计时"────────────────
	#   公式：`下一波倒计时基础值 + rand(浮动值上限 + 1) + (本波是旗帜波 ? 旗帜波额外倒计时 : 0)`
	# ⚠ 随机项在**进入这一波时抽一次**并固定下来（不是每一步重抽），
	#   否则倒计时永远归零不了。
	_reset_advance_countdown(is_flag)
	# ── 第 63 轮：进入新的一波 -> 两个加速 flag 复位 ──────────────
	#   它们是"本波"级别的状态（见 `_apply_wave_acceleration()`）。
	_hurry_applied = false
	_rush_applied = false

	if is_flag:
		# 旗帜波：预警窗口先走，窗口结束才出怪（业主："不论该预警动画是否被播放完毕，
		# 旗帜波的僵尸都会在这个 next_wave_countdown_flag_hint 厘秒的倒计时到时后立即生成"）
		var hint := maxi(0, int(_pacing().flag_wave_hint_cs)) if _pacing() != null else 0
		if hint > 0:
			phase = PHASE_FLAG_WARNING
			_wait_cs = hint
			_wait_total_cs = hint
			flag_warning.emit(hint)
			return
	# 普通波（或预警时长为 0）：立即出怪
	_deploy_current_wave()


## **把这一波的叶绿素分配到随机的几只僵尸身上**（第 29 轮业主的规格）。
##
## ── 规则 ────────────────────────────────────────────────────
##   1. 本波要发的数量 = `上一波没发完的顺延` + `WaveData.plant_food_for(难度)`；
##   2. 从**这一波会出场的全部僵尸**里**随机**挑，而不是固定挑前几只
##      （业主："这波的随机 X 个僵尸（而不是固定的某几个）"）；
##   3. 配额多于僵尸总数时，**多余的留给下一波**（业主："多余的 plant food
##      会额外加到下一波"）；
##   4. 一只僵尸最多带一个 —— 所以这里只做"挑下标"，不去重计数。
##
## ── 为什么在"进入这一波"时就算好，而不是生成那一刻现摇 ──────
##   因为"多余的留给下一波"必须在**这一波开始之前**就知道要留多少。
##   若在生成时现摇，等到发现"僵尸不够发"时这一波已经过去了。
##
## ── 覆盖的固定出怪也算 ──────────────────────────────────────
##   业主没有对"固定出怪"做例外说明，而"随机 X 个僵尸携带"这句话对
##   固定出怪同样成立，因此一视同仁（额外的那只旗帜僵尸也可能被抽中）。
func _assign_plant_food() -> void:
	var wave := current_wave()
	if wave == null:
		return
	# ⚠ 第 58 轮：**关卡可以声明"本关不发叶绿素"**（业主：*"教程-1 的地图只启用中间1 行
	#   草坪（其余4 行草坪为裸泥土地），且僵尸不提供叶绿素。"*）。教程关因此整关不发 ——
	#   而叶绿素系统要到 **1-3** 才解锁（业主：*"通关1-3解锁叶绿素系统，自此可以有
	#   僵尸携带叶绿素"*），在那之前发了也只是玩家看得见却用不了的东西。
	#   ⚠ 判据放在**这里**（发放的那一刻）而不是 `plant_food_for()` 里，
	#     于是波次数据里的 `plant_food_this_wave` 照旧是"这一波本该发多少"，
	 #     关卡开关在它**之上**统一压制 —— 新加的波次自动继承，不用逐波改数据。
	if level != null and level.has_method("allows_plant_food") \
			and not bool(level.allows_plant_food()):
		_plant_food_carryover = 0
		return
	var quota: int = _plant_food_carryover + int(wave.plant_food_for(level.active_difficulty()))
	_plant_food_carryover = 0
	if quota <= 0 or _queue.is_empty():
		_plant_food_carryover = quota
		return
	# 随机挑不重复的下标（部分洗牌：只把前 quota 个位置换成随机的几只）
	var count := mini(quota, _queue.size())
	var indexes: Array[int] = []
	for i in _queue.size():
		indexes.append(i)
	for i in count:
		var swap_with := _rng.randi_range(i, indexes.size() - 1)
		var tmp := indexes[i]
		indexes[i] = indexes[swap_with]
		indexes[swap_with] = tmp
		var entry: Dictionary = _queue[indexes[i]]
		entry["carries_plant_food"] = true
		_queue[indexes[i]] = entry
	_plant_food_carryover = quota - count


## 把当前这一波的僵尸放出来（进入 `PHASE_IN_WAVE`）。
func _deploy_current_wave() -> void:
	phase = PHASE_IN_WAVE
	wave_deployed.emit(wave_index + 1, _queue.size())
	_deploy_due_entries()


## 把队列里"到时间了"的僵尸生成出来（一步可能生成多只）。
##
## ⚠ 不能只生成一只：同一个延迟上可能挤着好几只（大波的额外旗帜僵尸 + 队列本身，
##   或者"同一行错峰"恰好给出同样的延迟）。
func _deploy_due_entries() -> void:
	while _queue_cursor < _queue.size():
		var entry: Dictionary = _queue[_queue_cursor]
		if int(entry["delay_cs"]) > _wave_elapsed_cs:
			return
		_queue_cursor += 1
		_spawn_entry(entry)


func _spawn_entry(entry: Dictionary) -> void:
	var data: Resource = entry["data"]
	var row := int(entry["row"])
	var is_extra := bool(entry.get("is_extra", false))
	var carries_plant_food := bool(entry.get("carries_plant_food", false))
	var zombie = null
	if spawn_handler != null:
		zombie = spawn_handler.call(data, row)
	if zombie != null and is_instance_valid(zombie):
		# 最后一波的第一只僵尸落地 -> 通知外面播"最后一波！"预警横幅（第 48 轮）。
		# ⚠ 必须在这里（僵尸**真的生成出来**的那一刻）而不是"最后一波开始的那一刻"——
		#   业主的规格逐字如此；生成失败（回调返回空）不会触发它。
		if _is_last_wave() and not _final_wave_announced:
			_final_wave_announced = true
			final_wave.emit()
		# 叶绿素标记：队列里就算好了"这一只带不带"，生成之后立刻打上去
		if carries_plant_food and zombie.has_method("set_carries_plant_food"):
			zombie.set_carries_plant_food(true)
			if zombie.has_signal("plant_food_dropped") \
					and not zombie.plant_food_dropped.is_connected(_on_plant_food_dropped):
				zombie.plant_food_dropped.connect(_on_plant_food_dropped)
		# 本波直接生成的敌人：只登记**非衍生物**（衍生物不计入条件 1 的统计，8.2）
		if data != null and not bool(data.is_derivative):
			_wave_zombies.append(zombie)
			# 第 65 轮：分母**逐只累加**"它被生成时的生命值"（本体 + 那一刻携带的防具）。
			# ⚠ 为什么不能"整波计划一次性算"：那样算出来的分母含**还没出场**的僵尸，
			#   而分子只统计**已出场**的 —— 两个量覆盖的僵尸集合不一致，
			#   于是第一只僵尸刚落地、满血无损时分子就已经远小于阈值，
			#   `hurry` 被立刻置位（业主报的现象）。
			_wave_generated_health += _generation_health_of(data, _counts_armor_health())
		zombie_spawned.emit(zombie, data, row, is_extra)


## 一只僵尸**被生成时**的生命值。
##
## ⚠ 口径与 `Zombie.total_health()` 在**生成那一刻**完全一致：
##   本体 `max_health` = `data.health`、防具实例 `health` = `armor_data.health`
##   （见 `Zombie.setup()` / `_build_armors()`），所以两者数值相同。
##   用数据算而不是读实例，是为了让"生成时"这个基准**在生成那一刻就被定死**
##   （后来的伤害 / 防具被摧毁都不影响它）。
##
## ⚠ **衍生物不计入**（8.2 / 9 节）：调用方已经过滤过了。
##
## ⚠ **第 66 轮：`count_armor` 决定防具算不算**（关卡级开关，缺省 `false`）：
##   · `true`  = 本体 + **那一刻携带的**全部防具（= `total_health()` 的口径）；
##   · `false` = **只有本体**（= `body_health()` 的口径）。
##   ⚠ 分母与分子（`_remaining_wave_health()`）**必须用同一个口径**，
##     否则那个比例就没有意义了。
static func _generation_health_of(data: Resource, count_armor: bool) -> int:
	if data == null:
		return 0
	var total := int(data.health)
	if count_armor:
		for armor in data.armors:
			if armor != null:
				total += int(armor.health)
	return total


## 携带叶绿素的僵尸死了 -> 玩家的叶绿素 +1（业主："在死亡后会直接使玩家的
## plant food 数量增加 1"）。
##
## ⚠ **第 34 轮起叶绿素有了消耗途径**（种奇兵植物、喂植物），因此"加"这件事
##   交给记账处（`core/plant_food_bank.gd`）—— 本类只负责"谁掉了、掉几个"，
##   不再持有数字。信号仍然发"当前总数"（与第 29 轮的签名一致，
##   因此 HUD 与既有的接线一行都不用改）。
func _on_plant_food_dropped(_zombie, amount: int) -> void:
	_gain_plant_food(maxi(0, amount))


## 加叶绿素并广播总数（见 `_on_plant_food_dropped()` 的说明）
func _gain_plant_food(amount: int) -> void:
	if amount <= 0:
		return
	if plant_food_bank != null:
		plant_food_bank.gain(amount)
		plant_food_gained.emit(plant_food_count())
		return
	plant_food += amount
	plant_food_gained.emit(plant_food)


## ⚠ **第 65 轮删除**：`_planned_total_health()`（整波**计划**生成的生命值总和）。
##
## 它原本当"条件加速"的分母，但那只在"分子也按整波计划算"时才成立；
## 而分子实际统计的是**已出场**僵尸的当前血量 —— 两个量覆盖的僵尸集合不一致，
## 于是 `hurry` 在一波刚开始、第一只僵尸满血无损时就被置位。
## 现在分母改成**逐只累加**"它被生成时的生命值"（见 `_wave_generated_health`），
## 与分子覆盖同一批僵尸，因此这个函数已无读者。


## **推进到下一波**（波次推进倒计时归零时走这里）。
##
## ⚠ 第 63 轮：这是**唯一**会"推进波次"的地方。
##   触发条件只有一个 —— 推进倒计时 <= 0 且下一波存在。
##   条件加速（hurry / rush）只把倒计时**压低**，不直接调用本函数。
func _advance_to_next_wave() -> void:
	var next_index := wave_index + 1
	if next_index >= level.waves.size():
		# 没有下一波了（业主：下一波不存在时，倒计时无论多少都不会推进）
		return
	# 本波的怪清完了，给调试读数一个明确的里程碑
	_report_cleared_if_any()
	_start_wave(next_index)


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 当前波次序号（**从 1 数起**，给玩家 / 调试读数看）；还没进过任何一波时返回 0
func current_wave_number() -> int:
	return wave_index + 1


func wave_count() -> int:
	return level.waves.size() if level != null else 0


func current_wave() -> Resource:
	if level == null or wave_index < 0 or wave_index >= level.waves.size():
		return null
	return level.waves[wave_index]


## 还要等多少厘秒（首波等待 / 旗帜波预警）；不在等待时返回 -1
func wait_remaining_cs() -> int:
	return _wait_cs


## 本波已经经历了多少厘秒
func wave_elapsed_cs() -> int:
	return _wave_elapsed_cs


## **波次推进倒计时的剩余厘秒**（第 63 轮；调试读数与 `]` 键用它）。
##
## ⚠ 语义是"距离下一波还有多少厘秒"，与 `wait_remaining_cs()`（预警窗口）不同。
func advance_countdown_remaining_cs() -> int:
	return _advance_countdown_cs


## **波次推进倒计时的总量**（本次倒计时刚被重置成多少；`-1` = 没在倒计时）
func advance_countdown_total_cs() -> int:
	return _advance_countdown_total_cs


## **"本波加速推进"（hurry）flag 是否已置位**（第 63 轮）
func is_hurry_applied() -> bool:
	return _hurry_applied


## **"本波立即推进"（rush）flag 是否已置位**（第 63 轮）
func is_rush_applied() -> bool:
	return _rush_applied


## **把推进倒计时直接压到 `cs` 厘秒**（第 63 轮，调试键 `]` 用）。
##
## ⚡ 这是**调试专用**的"作弊"入口：它绕过了"只能压低、不能拉长"的规则，
##   直接改写剩余时间（业主的 `]` 键要求："把倒计时剩余时间变为 1 厘秒"）。
##   因此它**不受** `min(剩余, 上限)` 的约束。
func debug_set_advance_countdown(cs: int) -> void:
	_advance_countdown_cs = maxi(0, cs)


## 本波**已出场**敌人的 当前 / 被生成时 生命值（条件 1 的两个量，调试读数用）
##
## ⚠ 第 65 轮：两个量覆盖**同一批僵尸**（已出场的那批），分母是它们
##   "被生成时"的值（逐只累加，见 `_wave_generated_health`）。
## ⚠ 第 66 轮：两个量都随关卡的 `count_armor_health_in_hurry` 走
##   （缺省**不含防具**）—— 因此这个读数在两种口径下都是
##   "当前 / 初始"的同口径对比。
func wave_health() -> Vector2i:
	return Vector2i(_remaining_wave_health(), _wave_generated_health)


## 已经结束了吗
func is_finished() -> bool:
	return phase == PHASE_DONE


## 结束原因（`RESULT_VICTORY` / `RESULT_DEFEAT`；没结束时是空）
func result() -> StringName:
	return _result


## 有没有开始过（`begin()` 之后为 true）
func is_running() -> bool:
	return phase != PHASE_IDLE and phase != PHASE_DONE


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

func _is_last_wave() -> bool:
	return level != null and wave_index >= level.waves.size() - 1


## 把已经无效（被释放）的引用从本波名单里清掉
func _prune_wave_zombies() -> void:
	var alive: Array = []
	for zombie in _wave_zombies:
		if is_instance_valid(zombie):
			alive.append(zombie)
	_wave_zombies = alive


## "这一波的怪清光了"只报一次
func _report_cleared_if_any() -> void:
	if _cleared_reported_for == wave_index:
		return
	if _queue_cursor < _queue.size():
		return
	if not _wave_zombies.is_empty():
		return
	if wave_index < 0:
		return
	_cleared_reported_for = wave_index
	wave_cleared.emit(wave_index + 1)


## 关掉整关（发 `finished`）
func _finish(result: StringName) -> void:
	if phase == PHASE_DONE:
		return
	phase = PHASE_DONE
	_result = result
	finished.emit(result)


## **供 E4 用**：僵尸进了家 -> 判负。
##
## 本类只提供这一个入口，胜负流程本身（重试 / 回放）属于 E4。
func report_defeat() -> void:
	_finish(RESULT_DEFEAT)


## **调试用**（`F6` 清场 / G4 阶段随调试代码一起处理）：
## 外面的"清掉场上所有僵尸"发生之后，让波次把本波名单也忘掉。
##
## 需要它的理由：本波名单存的是**节点引用**，那些节点已经被释放；
## 若不理会，`describe()` 与"条件 1 的剩余生命值"会一直看着一串早已无效的引用
## （虽然 `is_instance_valid` 已经把结果算对了，但读数是脏的）。
## 注意它**不改变**波次进度（不重置倒计时、不跳波）。
func forget_spawned() -> void:
	_wave_zombies.clear()


## 把某一具僵尸从"本波名单"里去掉（参数是僵尸节点）。
##
## ── 谁调它 ──────────────────────────────────────────────────
##   实机由 `Battle._spawn_wave_zombie()` 接住 `Zombie.died` 之后调用；
##   无头自测的替身同样接 `died`（见 `verify_round29.gd`）。
##
## ── 为什么光靠"引用失效"不够（第 29 轮自测当场抓到）────────────
##   `Zombie._die()` 是"先发 `died`、再 `queue_free()`"。而 `queue_free()` 的
##   真正释放发生在**帧末**，`is_instance_valid()` 在那一瞬间仍然为 true；
##   更要紧的是：**测试替身根本不进场景树**（`queue_free()` 对树外节点不会立刻生效）。
##   于是"最后一波清场 -> 胜利"会永远等不到（名单里一直有那具尸体）。
##   因此死亡必须**显式**从名单里摘掉，而不是依赖引用失效。
func forget_zombie(zombie) -> void:
	_wave_zombies.erase(zombie)


# ---------------------------------------------------------------------------
# 调试读数（`ui/debug_overlay.gd` 与 headless 自测都用它）
# ---------------------------------------------------------------------------

func describe() -> String:
	if level == null:
		return "wave: (no level)"
	var phase_name: String = ["idle", "first-wait", "flag-warning", "in-wave", "done"][phase]
	var parts := PackedStringArray()
	parts.append("wave %d/%d %s" % [
		maxi(0, current_wave_number()), wave_count(), phase_name])
	if _wait_cs >= 0:
		parts.append("wait %dcs/%dcs" % [_wait_cs, _wait_total_cs])
	# 第 57 轮：清场后的 1 秒待决窗口（调试读数里能看到"正在等判胜"）。
	if _victory_pending_cs >= 0:
		parts.append("victory-pending %dcs" % _victory_pending_cs)
	if phase == PHASE_IN_WAVE or phase == PHASE_FLAG_WARNING:
		parts.append("elapsed %dcs" % _wave_elapsed_cs)
		parts.append("queue %d/%d" % [_queue_cursor, _queue.size()])
		var health := wave_health()
		parts.append("hp %d/%d" % [health.x, health.y])
	# 第 63 轮：波次推进倒计时（剩余/总量）+ 两个加速 flag
	if _advance_countdown_total_cs >= 0:
		parts.append("next %dcs/%dcs" % [_advance_countdown_cs, _advance_countdown_total_cs])
		if _hurry_applied:
			parts.append("hurry")
		if _rush_applied:
			parts.append("rush")
	parts.append("alive %d" % _wave_zombies.size())
	if phase == PHASE_DONE:
		parts.append("result=%s" % String(_result))
	return "  ".join(parts)
