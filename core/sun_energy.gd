extends RefCounted

## 阳光资源系统（**纯逻辑**，无场景依赖，可单独测试）。
##
## 规则来源：docs/GAME_DESIGN_DETAILED.md 第 4 节（已全部确认）。
##
## ── 三个数值 ────────────────────────────────────────────────
##   sun           当前阳光数（整数）。玩家实际用于种植的资源，显示在 HUD 上。
##   progress      当前阳光进度（整数）。成品中**不显示数字**，只显示进度条。
##   progress_max  阳光进度上限（整数）。成品中同样只显示进度条。
##
## ── 机制（4.2）──────────────────────────────────────────────
##   1. 每厘秒 progress += rate；
##   2. progress >= progress_max 时：progress **减去** progress_max
##      —— 多余的溢出量**结转到下一轮**，不是清零（4.7 第 1 条）；
##   3. sun += 1，直接进 sun bank，玩家不需要手动收集；
##   4. 按公式摇出**下一轮**的目标间隔与上限，进入下一轮。
##
## ── 时间单位（4.8）──────────────────────────────────────────
##   厘秒（cs）。工程的 physics_ticks_per_second 已改为 100，
##   因此 **1 物理步 = 1 厘秒**，战斗层每个物理步调用 tick(1) 即可。
##   全程整数运算，不受帧率波动影响。
##
## ── 随机（4.7 第 4 条）──────────────────────────────────────
##   固定种子的 RandomNumberGenerator，便于复现。
##   随机成分摇在**目标间隔**上，再乘速率得到上限，因此上限**永远是速率的整数倍**
##   （4.4 关键性质 2）；速率将来被运行时改动也不会出现除不尽的余数。
##
## ── 本类不做什么 ────────────────────────────────────────────
##   不管 HUD、不管植物、不管关卡数据；也不持有"关卡"概念。
##   关卡参数一律通过 configure() 传入，缺省时使用全局默认值（4.5）。
##
## 实现约定：不使用 class_name，一律通过
##   const SunEnergy = preload("res://core/sun_energy.gd")
## 引用。

# ---------------------------------------------------------------------------
# 已确认的参数（4.4 / 4.5 / 4.7）
# ---------------------------------------------------------------------------

## 自然增长速率：白天 +4 / 厘秒（暂定基准值），夜晚 +0。
const RATE_DAY := 4
const RATE_NIGHT := 0

## 第 1 个阳光的固定间隔（厘秒），**不含随机**
const FIRST_INTERVAL_CS := 400
## 其后第 n 次的间隔公式：min(10n + 600, 1200) + rand(301)
const INTERVAL_SLOPE := 10
const INTERVAL_BASE := 600
const INTERVAL_CAP := 1200
## rand(301) 的值域是 0 ~ 300（含两端）
const INTERVAL_RANDOM_MAX := 300

## 关卡默认值：关卡可以完全不配置，直接用这些（4.5 / 4.7）
const DEFAULT_INITIAL_SUN := 3
const DEFAULT_INITIAL_PROGRESS := 0
## 固定随机种子，便于复现（4.7 第 4 条）。
## 注意不能取 0：Godot 的 RandomNumberGenerator 把种子 0 当作"未初始化"。
const DEFAULT_RANDOM_SEED := 20240501


# ---------------------------------------------------------------------------
# 运行时状态
# ---------------------------------------------------------------------------

## 当前阳光数（整数）
var sun: int = DEFAULT_INITIAL_SUN

## 当前阳光进度（整数）
var progress: int = DEFAULT_INITIAL_PROGRESS

## 当前阳光进度上限（整数）。由"目标间隔 x 速率"算出，不是独立配置项（4.5）
var progress_max: int = 0

## 当前这一轮的目标间隔（厘秒，含随机成分）。仅供调试读数使用。
var interval_cs: int = FIRST_INTERVAL_CS

## 自然增长速率（每厘秒）。**运行时可修改**：阳光加速/减速类植物与僵尸走 set_rate()。
var rate: int = RATE_DAY

## 已经产出的阳光数量（= 间隔公式里的 n）
var produced: int = 0

## 本系统使用的随机种子（固定种子 -> 可复现）
var random_seed: int = DEFAULT_RANDOM_SEED

var _rng := RandomNumberGenerator.new()


# ---------------------------------------------------------------------------
# 初始化
# ---------------------------------------------------------------------------

## 按关卡参数初始化。所有参数都有默认值，关卡可以一项都不配置（4.5）。
## 注意：configure() 会重置随机序列，因此同一个种子 + 同一串操作必然得到同一结果。
func configure(
		p_initial_sun: int = DEFAULT_INITIAL_SUN,
		p_initial_progress: int = DEFAULT_INITIAL_PROGRESS,
		p_rate: int = RATE_DAY,
		p_seed: int = DEFAULT_RANDOM_SEED) -> void:
	sun = maxi(0, p_initial_sun)
	progress = maxi(0, p_initial_progress)
	rate = maxi(0, p_rate)
	produced = 0
	random_seed = p_seed
	_rng = RandomNumberGenerator.new()
	_rng.seed = random_seed
	_roll_progress_max()
	# 初始进度可能已经超过第一轮的上限（关卡恰好这么配时），按正常流程结算掉
	_resolve_gains()


# ---------------------------------------------------------------------------
# 推进
# ---------------------------------------------------------------------------

## 推进 cs 个厘秒。返回本次产出的阳光数量（通常 0，进度条刚满时 1，溢出很大时可能更多）。
func tick(cs: int = 1) -> int:
	if cs <= 0:
		return 0
	progress += rate * cs
	return _resolve_gains()


## 修改自然增长速率（**预留接口**，见 13 节"阳光速率被植物/僵尸影响"）。
##
## 已确认行为（本轮确认）：**不**重算当前这一轮已经摇出的上限，
## 新速率从**下一轮**（下一次产出阳光后重新摇上限时）开始生效。
## 这样"本轮还需要多久"在整轮内保持可预测；否则进度条会在改速率时突然跳。
func set_rate(value: int) -> void:
	rate = maxi(0, value)


## 当前进度的填充比例（0 ~ 1），供进度条绘制使用。
func progress_ratio() -> float:
	if progress_max <= 0:
		return 0.0
	return clampf(float(progress) / float(progress_max), 0.0, 1.0)


## **往进度条里加进度**，并照常结算"满了就产出阳光"（第 16 轮新增）。
##
## 用途：向日葵。它的机制是"每 24 秒产出一次阳光"，而本作取消了场上掉落阳光实体，
## 因此它走这条路：把"一次产出"折算成**进度点数**直接推进度条。
## 完整理由（为什么不直接 `sun += 1`）见 `core/data/plant_data.gd` 的"阳光产出"一节。
##
## 返回本次因此产出（进 bank）的阳光数量，通常是 0，进度条正好满时是 1。
##
## 注意：本函数**不乘速率**。速率只影响自然增长（4.4 的"进度上限 = 目标间隔 x 速率"
## 仍然成立），植物给的是"提前拿到的一小段进度"。这样"夜晚速率 0"的关卡里
## 向日葵照样能产阳光，与原版一致。
func add_progress(amount: int) -> int:
	if amount <= 0:
		return 0
	progress += amount
	return _resolve_gains()


# ---------------------------------------------------------------------------
# 花费（种植 / 铲子 / 将来的其它消耗都走这里）
# ---------------------------------------------------------------------------

## 是否买得起。
func can_afford(amount: int) -> bool:
	return sun >= amount


## 扣除阳光。余额不足时**不扣**并返回 false。
func spend(amount: int) -> bool:
	if amount <= 0:
		return true
	if not can_afford(amount):
		return false
	sun -= amount
	return true


## 增加阳光（返还、奖励等）。
func gain(amount: int) -> void:
	if amount <= 0:
		return
	sun += amount


# ---------------------------------------------------------------------------
# 上限公式（4.4）
# ---------------------------------------------------------------------------

## 目标间隔的**确定部分**（不含随机）。
##   n = 0（还没产出过任何阳光）-> 固定的第 1 个阳光间隔 400 厘秒；
##   n >= 1 -> min(10n + 600, 1200)。
static func interval_base_cs(n: int) -> int:
	if n <= 0:
		return FIRST_INTERVAL_CS
	return mini(INTERVAL_SLOPE * n + INTERVAL_BASE, INTERVAL_CAP)


## 按当前 produced 摇出本轮的目标间隔与上限。
##
## 基础换算（4.4 已确认）：阳光进度上限 = 目标间隔 x 自然增长速率。
## 随机成分摇在**间隔**上（第 10 轮确认），因此上限永远是速率 × 整数。
func _roll_progress_max() -> void:
	var base := interval_base_cs(produced)
	var extra := 0
	if produced > 0:
		# 只有第 1 个阳光不含随机（4.4 关键性质 3）
		extra = _rng.randi_range(0, INTERVAL_RANDOM_MAX)
	interval_cs = base + extra
	progress_max = interval_cs * rate


## 结算"进度是否已满"。返回产出的阳光总数。
##
## 用 while 而不是 if：一次性加了很多进度（调试开关、将来的关卡效果）时，
## 溢出量可能够满好几轮；每产出一个阳光都会重摇上限，因此循环必然收敛。
## 速率 0（夜晚）时上限也是 0，此处必须挡住，否则会死循环。
func _resolve_gains() -> int:
	var gained := 0
	while progress_max > 0 and progress >= progress_max:
		progress -= progress_max
		sun += 1
		produced += 1
		_roll_progress_max()
		gained += 1
	return gained


# ---------------------------------------------------------------------------
# 调试接口（正式版本连同 ui/sun_hud.gd 的调试按键一起移除）
# ---------------------------------------------------------------------------

## 调试：手动增加进度（不改变速率与上限），返回因此产出的阳光数量。
func debug_add_progress(amount: int) -> int:
	if amount <= 0:
		return 0
	progress += amount
	return _resolve_gains()


## 调试：立刻走一次完整的"进度满 -> 产出 1 个阳光 -> 重摇上限"流程。
func debug_trigger_sun() -> int:
	if progress_max <= 0:
		# 速率 0 时正常途径永远不会满，这里补摇一个上限让调试还能用
		_roll_progress_max()
	progress += progress_max
	return _resolve_gains()


## 仅供调试叠层显示使用的一句话描述
func describe() -> String:
	return "sun=%d progress=%d/%d rate=+%d/cs interval=%dcs produced=%d seed=%d" % [
		sun, progress, progress_max, rate, interval_cs, produced, random_seed,
	]
