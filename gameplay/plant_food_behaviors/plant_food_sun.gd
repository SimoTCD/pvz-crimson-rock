extends Node

## **叶绿素效果：定时产阳光**（第 50 轮新增；向日葵）。
##
## ── 业主第 50 轮的规格（原文）────────────────────────────────
##   *"向日葵（sunflower）：当它被给予 plant food 时，它进入持续 75 厘秒的叶绿素时间，
##   期间，它会在第 40 厘秒时和第 60 厘秒时各产出一个阳光（直接加到玩家的 sun bank 里），
##   这两次生产阳光的行为都不影响它正常的生产阳光的进度和周期。"*
##
## ── 三件事各自落在哪 ────────────────────────────────────────
##   1. **时刻**：`PlantData.plant_food_sun_times_cs`（向日葵写 `[40, 60]`）——
##      是"进入叶绿素时间后的第几厘秒"，不是间隔；
##   2. **每次几个**：沿用 `PlantData.sun_produce_amount`（向日葵 = 1）。
##      ⚠ 这与它**平时的产量是同一个字段**，不是第二份数值；
##   3. **不影响正常周期**：`Plant.tick()` 在叶绿素时间里**整块跳过**
##      `_tick_sun_produce()`，因此 `_sun_progress_cs` 原封不动；
##      本模块只调 `produce_sun()`（唯一加阳光的出口），
##      不会碰那个进度计时器 —— 于是"叶绿素期间产两次"与"平时的周期"
##      在结构上不可能互相影响。
##
## ── 一次也不漏 ──────────────────────────────────────────────
##   每个物理步把"已经过去多少厘秒"与列表里的下一个时刻比较，
##   并用 `while` 把"这一步跨过的所有时刻"都补上（快进时 cs 可能 > 1）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 下一次该用列表里的第几项（= 已经触发了几次）
var _next_index: int = 0
## 本次已经产出了几次（调试 / 自测用）
var produced_count: int = 0

var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_next_index = 0
	produced_count = 0


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _plant == null or not is_instance_valid(_plant):
		return
	if not _plant.is_alive():
		return
	_elapsed_cs += cs
	var times: Array = _times()
	while _next_index < times.size() and _elapsed_cs >= int(times[_next_index]):
		_next_index += 1
		# `produce_sun()` 是"阳光进 bank"的唯一出口（见 Plant 里的说明）
		if _plant.produce_sun() > 0:
			produced_count += 1


## 数据里的时刻表（缺省空 = 什么都不做；`--verify` 会拦"选了本效果却没写时刻"）
func _times() -> Array:
	if _plant == null or _plant.data == null:
		return []
	return _plant.data.plant_food_sun_times_cs


## 调试显示用
func describe() -> String:
	return "sun_burst %d/%d at %s" % [
		produced_count, _times().size(), str(_times())]
