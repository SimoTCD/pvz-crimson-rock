extends RefCounted

## **叶绿素齐射的计时器**（第 50 轮从 `plant_food_volley.gd` 抽出的纯逻辑部分）。
##
## ── 为什么要抽出来 ──────────────────────────────────────────
##   第 50 轮寒冰射手也需要"在一段时间里匀速射 30 颗"（只是它从第 50 厘秒才开始），
##   而豌豆射手是"一进入叶绿素时间就开始"。两份需求只差**起点**与**时长**，
##   射击本身（发哪颗子弹、往哪飞、随机偏移、缺一颗都不行）**必须只有一份实现**
##   （PROJECT_RULES："同一件事只允许有一个实现"）。
##
##   于是本类只做"什么时候该发第几颗"，发射动作仍由调用方传进来的植物完成
##   （`_fire_one()` 里调用 `plant.find_projectile_manager()`）；
##   两个叶绿素效果模块各自持有**一个** `VolleyRunner` 实例。
##
## ── "匀速"怎么实现 ────────────────────────────────────────
##   不用"每 N 厘秒发一颗"的除法，而是**按时间比例算累计应发数**：
##
##       到此刻为止应发数 = round(总颗数 × 已过的齐射时间 / 齐射总时长)
##
##   于是**任意**时长与颗数都不会漏发、不会多打，最后一个厘秒必然补满，
##   而每一颗之间的间隔自动尽量均匀。业主对这一点的措辞是
##   *"请保证X次被完整的执行，一次也不要漏。为此，这里的「匀速」可以并不是真正意义上的
##   绝对匀速，只需要给玩家呈现出的效果大致是匀速的即可。"*
##
## ── 第 56 轮：真正的"打一发"搬进 `single_shot_runner.gd` ───────
##   业主要三种"在某时刻打一颗特定子弹"的叶绿素效果（竹筒炮手的高爆竹筒火箭弹、
##   双发射手的大豌豆），"出弹点 / 方向 / 速度 / 纵向偏移"这一整套算式因此有了
##   **三个**使用者。它已抽到 `SingleShotRunner.fire_now()`，本文件只保留
##   **"什么时候该发第几颗"**（按时间比例算累计应发数）这一件事。
##   两个齐射类效果与三个单发类效果因此共用同一份发射实现，
##   不会出现"豌豆射手的齐射与竹筒炮手的单发落点算法不一致"这种分叉
##   （PROJECT_RULES："同一件事只允许有一个实现"）。
##
## ── 它自己定义"从哪发、往哪发、发什么" ──────────────────────
##   · **哪一行**：植物自己那一行（`plant.cell.y`）；
##   · **方向 / 子弹 / 速度 / 起点 / 偏移**：全部由 `SingleShotRunner` 处理，
##     参数在下面的 `configure()` 里给（缺省全部从 `PlantData` 读）。
##
## ── 乱数：确定性 ────────────────────────────────────────────
##   纵向偏移是**表现**，但用的是固定种子（由植物所在格位算出），
##   因此同一格、同一局里"第几颗偏多少"是可复现的 —— 自测才能对它写断言。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## **真正的"打一发"**（第 56 轮；出弹点 / 方向 / 速度 / 偏移的唯一实现）
const SingleShotRunner = preload("res://gameplay/plant_food_behaviors/single_shot_runner.gd")

## `PlantData.plant_food_shot_count` 没写时用几颗
const DEFAULT_SHOTS := 30

## 本次叶绿素效果一共发射了几颗（调试 / 自测用）
var shots_fired: int = 0

## **真正的"打一颗"**（第 56 轮；与三个单发类效果共用同一份发射实现）
var _shooter = SingleShotRunner.new()

var _plant = null
## 已经过去了多少厘秒（从叶绿素时间开始算，封顶 = 总时长）
var _elapsed_cs: int = 0
## 齐射从第几厘秒开始（0 = 一进入就开始）
var _start_cs: int = 0
## 齐射本身持续多久（厘秒）
var _duration_cs: int = 1
## 本次齐射一共要打几颗
var _total_shots: int = 0
## 已经打了几颗
var _fired: int = 0


## **配置一次齐射**（由叶绿素效果模块在 `begin()` 里调用）。
##
## 参数留空（`start_cs < 0` / `duration_cs <= 0` / `total_shots < 0` /
## `spread_px < 0`）表示"从植物数据读缺省"：
##   `start_cs`      齐射起点（缺省读 `PlantData.plant_food_volley_start_cs`）
##   `duration_cs`   齐射时长（缺省 = 叶绿素总时长 − 起点）
##   `total_shots`   颗数（缺省读 `PlantData.plant_food_shots(30)`）
##   `spread_px`     纵向偏移上限（缺省读 `PlantData.plant_food_spread_px`）
func configure(plant, start_cs: int = -1, duration_cs: int = -1,
		total_shots: int = -1, spread_px: float = -1.0) -> void:
	_plant = plant
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		_start_cs = 0
		_duration_cs = 1
		_total_shots = 0
		_shooter.configure(null, 0, null, 0.0, 0.0)
		return
	var total_cs: int = maxi(1, int(_plant.data.plant_food_duration_cs))
	_start_cs = maxi(0, start_cs if start_cs >= 0
		else int(_plant.data.plant_food_volley_start_cs))
	_start_cs = mini(_start_cs, total_cs - 1)
	_duration_cs = duration_cs if duration_cs > 0 else total_cs - _start_cs
	_duration_cs = maxi(1, _duration_cs)
	_total_shots = total_shots if total_shots >= 0 \
		else int(_plant.data.plant_food_shots(DEFAULT_SHOTS))
	_total_shots = maxi(0, _total_shots)
	# 齐射**一律用植物自己那份子弹与速度**（null / 0 = 让 SingleShotRunner 读缺省），
	# 纵向偏移按这里解析出的值显式给出（两个缺省来源不同，见上）。
	_shooter.configure(_plant, 0, null, 0.0, spread_px)


## **开始**（每次被喂叶绿素都重来一遍：计时与颗数全部复位）。
func begin() -> void:
	_elapsed_cs = 0
	_fired = 0
	shots_fired = 0
	_shooter.begin()


## **由调用方每个物理步调用一次**（只在叶绿素时间里）。
func tick(cs: int) -> void:
	if cs <= 0 or _total_shots <= 0:
		return
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	_elapsed_cs += cs
	var active_cs: int = _elapsed_cs - _start_cs
	if active_cs <= 0:
		return
	# 封顶：最后一厘秒必然正好发满（业主："一次也不要漏"）
	active_cs = mini(active_cs, _duration_cs)
	var due := int(round(float(_total_shots) * float(active_cs) / float(_duration_cs)))
	due = mini(_total_shots, due)
	while _fired < due:
		_fire_one()
		_fired += 1


## 发射一颗（真正的发射）。
##
## ⚠ 第 56 轮起这一行只做"计数"：**怎么打**全部由 `SingleShotRunner.fire_now()`
##   完成（与竹筒炮手 / 双发射手的单发同一份实现）。它返回"是不是真的打出去"，
##   没有子弹管理器 / 没有子弹数据时安静地返回 false（无头单测里没有战斗场景，
##   这一条让"计时与颗数"仍然可以被独立断言）。
func _fire_one() -> void:
	if _shooter.fire_now():
		shots_fired += 1


## 调试显示用
func describe() -> String:
	return "volley %d/%d in %dcs from %dcs shots=%d" % [
		_fired, _total_shots, _duration_cs, _start_cs, shots_fired]
