extends Node

## **通用"前摇"行为**（土豆地雷 / 冰冻生菜；业主第 17 轮）。
##
## 业主原话：**"当有敌人进入爆炸范围时，短暂前摇（暂定为 0.5 秒）后杀死自身
## （动画体现为自爆……）。亡语：制造一场爆炸……"**
##
## ── 本模块只做一件事：推进前摇计时 ──────────────────────────
##   "什么时候开始前摇"由别的行为决定（`explode_on_contact` 或"被啃食"），
##   方法是调用植物的 `request_pre_cast()`。
##   本模块每个物理步把那个计时往前推，时间到了就调
##   `Plant.on_pre_cast_finished()`（缺省行为 = 杀死自身 -> 触发亡语）。
##
## ── 为什么与前摇的"开始"分开 ────────────────────────────────
##   触发条件会越来越多（靠近 / 被啃 / 被打死前一瞬间 / 定时……），
##   而"前摇 -> 出手"这段流程永远一样。把两者拆开，
##   加新触发条件时只需要调用 `request_pre_cast()`，不必复制这段计时逻辑。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 是否已经推进过"前摇已结束"的处理（避免同一帧重复调用）
var _finished_handled: bool = false
var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `projectile_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## 由植物每个物理步调用一次
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _plant == null or not is_instance_valid(_plant):
		return
	if not _plant.pre_cast_started:
		return
	if not _plant.is_alive():
		return
	# 植物自己会处理"时间到 -> 出手"，并把 `pre_cast_remaining_cs` 归零
	_plant.tick_pre_cast(cs)


## 调试显示用
func describe() -> String:
	if _plant == null or not is_instance_valid(_plant):
		return "pre_cast ?"
	return "pre_cast started=%s remaining=%dcs" % [
		str(_plant.pre_cast_started), _plant.pre_cast_remaining_cs]
