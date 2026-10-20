extends Node

## **叶绿素效果：匀速齐射 + 末尾再打一颗大的**（第 56 轮新增；双发射手）。
##
## ── 业主第 56 轮的规格（原文）───────────────────────────────
##   *"当它被给予 plant food 时，它进入持续 250 厘秒的叶绿素时间。在叶绿素时间的
##   前 150 厘秒期间，双发射手会在本行匀速射出 20 颗豌豆（和豌豆射手的叶绿素效果
##   一样有 ±2 像素的纵向随机偏移，不足以换行）。在叶绿素时间的第 225 厘秒，
##   双发射手会射出一颗大豌豆（big_pea）（都使用和普攻相同的发射参数）。"*
##
## ── 为什么它是"两件事的组合"，而不是新的一套射击 ──────────────
##   前 150 厘秒的 20 颗是**匀速齐射**，与豌豆射手**完全同一件事**
##   （同一份 `VolleyRunner`、同一套"按时间比例累计该发几颗"的算法）；
##   第 225 厘秒的 1 颗是**定时单发**，与竹筒炮手**完全同一件事**
##   （同一份 `SingleShotRunner`）。因此本模块**只是把两个现成的计时器并排推进**，
##   本身不含任何"怎么瞄准 / 怎么算落点 / 怎么算间隔"的逻辑。
##   这与第 50 轮 `plant_food_freeze_volley`（爆炸 + 齐射）是同一个组合思路。
##
## ## 两段计时互不干扰
##   齐射的 150 厘秒**由数据给**（`plant_food_volley_duration_cs`），
##   而不是"一直到叶绿素时间结束"—— 因为业主明确只让前 150 厘秒齐射，
##   而叶绿素时间一共 250 厘秒。若沿用豌豆射手那条"齐射铺满整个叶绿素时间"的缺省，
##   20 颗豌豆会被摊到 250 厘秒上，与规格不符。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const VolleyRunner = preload("res://gameplay/plant_food_behaviors/volley_runner.gd")
const SingleShotRunner = preload("res://gameplay/plant_food_behaviors/single_shot_runner.gd")

## 前一段：**匀速齐射**（与豌豆射手 / 寒冰射手同一份实现）
var _volley = VolleyRunner.new()
## 后一段：**定时单发**（与竹筒炮手同一份实现）
var _finisher = SingleShotRunner.new()

var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**
func begin() -> void:
	_ensure_plant()
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		_volley.configure(null)
		_volley.begin()
		_finisher.configure(null, 0, null, 0.0, 0.0)
		_finisher.begin()
		return
	var data = _plant.data
	# 齐射段：起点缺省（= `plant_food_volley_start_cs`，双发射手不写 = 0），
	# 时长读 `plant_food_volley_duration_cs`（双发射手 = 150），
	# 颗数与偏移与豌豆射手一样从数据读（20 颗 / ±2 像素）。
	_volley.configure(_plant, -1, int(data.plant_food_volley_duration_cs))
	_volley.begin()
	# 单发段：第 225 厘秒打一颗 `plant_food_bullet`（大豌豆），速度用普攻的。
	_finisher.configure(_plant, int(data.plant_food_action_cs), data.plant_food_bullet,
		float(data.plant_food_shot_speed_px_per_cs))
	_finisher.begin()


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	_volley.tick(cs)
	_finisher.tick(cs)


## 齐射段一共打了几颗（调试 / 自测用）
func volley_shots_fired() -> int:
	return _volley.shots_fired


## 末尾那一发打出去了吗（调试 / 自测用）
func finisher_shots_fired() -> int:
	return _finisher.shots_fired


## 调试显示用
func describe() -> String:
	return "volley_finisher[%s | %s]" % [_volley.describe(), _finisher.describe()]