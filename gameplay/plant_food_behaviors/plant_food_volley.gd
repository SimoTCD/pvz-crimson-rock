extends Node

## **叶绿素齐射**（第 34 轮新增；业主为豌豆射手指定的那一种叶绿素效果）。
##
## ── 业主第 34 轮的规格（原文）────────────────────────────────
##   *"把叶绿素喂给豌豆射手，会让豌豆射手进入持续 1.5 秒的叶绿素时间，
##   期间豌豆射手会匀速地在本行射出共计 30 个豌豆（这些豌豆应当被赋予一个随机的
##   上下方向上的很小的像素偏移量，比如可能是 ±2 个像素，使得这些豌豆不会完全
##   连成一条直线，而是有一定的错落，但不应当实际上或看上去足以飘到其他行去）。"*
##
## ── 第 50 轮：射击逻辑搬进 `volley_runner.gd` ──────────────────
##   寒冰射手也需要"在一段时间里匀速射 30 颗"（只是从第 50 厘秒才开始），
##   于是"什么时候该发第几颗"这一整块被抽成 `VolleyRunner`（RefCounted），
##   本文件退化成**行为模块的壳**：拿到植物、配置、逐厘秒推进。
##   两个叶绿素效果共用**同一份**射击实现，不会出现"豌豆射手漏一颗、
##   寒冰射手不少一颗"这种分叉。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const VolleyRunner = preload("res://gameplay/plant_food_behaviors/volley_runner.gd")

var _runner = VolleyRunner.new()
var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `projectile_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**（见 `Plant.start_plant_food()`）。
func begin() -> void:
	_ensure_plant()
	_runner.configure(_plant)
	_runner.begin()


## **由植物每个物理步调用一次**（只在叶绿素时间里 —— `Plant.tick()` 负责那件事）。
func tick(cs: int) -> void:
	_ensure_plant()
	_runner.tick(cs)


## 本次叶绿素效果一共发射了几颗（调试 / 自测用）
func shots_fired() -> int:
	return _runner.shots_fired


## 调试显示用
func describe() -> String:
	return _runner.describe()
