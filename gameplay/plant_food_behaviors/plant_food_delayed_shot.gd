extends Node

## **叶绿素效果：在某一刻打一发指定的子弹**（第 56 轮新增；竹筒炮手 / 双发射手）。
##
## ── 业主第 56 轮的两条规格 ────────────────────────────────────
##   **竹筒炮手**：*"当它被给予 plant food 时，它进入持续 100 厘秒的叶绿素时间。
##   在叶绿素时间的第 75 厘秒，竹筒炮手会向前发射一颗高爆竹筒火箭弹
##   （he_bamboo_rocket），"speed_px_per_cs": 1.92（除此之外都使用和普攻相同的
##   发射参数）。"*
##
##   **双发射手**：*"在叶绿素时间的第 225 厘秒，双发射手会射出一颗大豌豆
##   （big_pea）（都使用和普攻相同的发射参数）。"*
##
## ── 两者为什么是同一个行为 ────────────────────────────────────
##   剥掉植物名字之后，它们是**同一句话**：*"在叶绿素时间的第 N 厘秒，朝前打一发
##   这颗子弹"*。差别只有三处，而且**全部是数据**：
##     · 时刻（第 75 / 225 厘秒）    -> `plant_food_action_cs`
##     · 哪颗子弹（高爆火箭弹 / 大豌豆）-> `plant_food_bullet`
##     · 速度是否覆写（1.92 / 用普攻的）-> `plant_food_shot_speed_px_per_cs`
##   其余（方向、出弹点、"普攻的发射参数"）一律**不写**在这里 ——
##   它们由 `single_shot_runner.gd` 从 `PlantData` 读，与豌豆射手的齐射**同一份实现**。
##
## ## 双发射手为什么不是"齐射 + 一颗"
##   它的 20 颗豌豆是**匀速齐射**（与豌豆射手同一份 `VolleyRunner`），
##   那 1 颗大豌豆是**定时单发**。两件事的计时方式完全不同
##   （"按比例累计该发几颗" vs "到那一刻发一发"），因此本模块**只管后者**；
##   前者由 `plant_food_volley_finisher.gd` 把 `VolleyRunner` 与本模块**组合**起来
##   —— 两株植物因此都不需要"自己写一遍齐射"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const SingleShotRunner = preload("res://gameplay/plant_food_behaviors/single_shot_runner.gd")

## **定时那一发**（时刻 / 子弹 / 速度全部在 `begin()` 里从数据读一次）
var _shooter = SingleShotRunner.new()

var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `projectile_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**
func begin() -> void:
	_ensure_plant()
	# 三项参数全部**缺省即零**：没写就用植物数据里的值，没数据就是 0。
	#   时刻 = `plant_food_action_cs`（竹筒炮手 75 / 双发射手 225）
	#   子弹 = `plant_food_bullet`（null = 用植物自己那份）
	#   速度 = `plant_food_shot_speed_px_per_cs`（<= 0 = 用植物平时的速度）
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		_shooter.configure(null, 0, null, 0.0, 0.0)
		_shooter.begin()
		return
	var data = _plant.data
	_shooter.configure(_plant, int(data.plant_food_action_cs), data.plant_food_bullet,
		float(data.plant_food_shot_speed_px_per_cs))
	_shooter.begin()


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	_shooter.tick(cs)


## 那一发真的打出去了吗（调试 / 自测用）
func shots_fired() -> int:
	return _shooter.shots_fired


## 调试显示用
func describe() -> String:
	return "delayed_" + _shooter.describe()