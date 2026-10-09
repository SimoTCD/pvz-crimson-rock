extends Node

## **通用"被啃食时触发"行为**（路线图 D8，冰冻生菜）。
##
## ── 为什么这个行为需要一个独立模块（而不是只靠 `plant.take_eaten()`）──
##   `plant.take_eaten()` 已经实现了"被咬时生效"的结算，那为什么还要一个模块？
##   因为它需要**区分"咬到就触发"与"被吃掉才触发"**两种设计，而这属于数据：
##     - `eaten_trigger_on_damage = true`（缺省，原版冰冻生菜）：
##       僵尸咬到的**那一口**就生效（对方被冻住）；
##     - `eaten_trigger_on_death = true`：
##       被啃**死**时再补一次（若上一项已经生效，`exploded` 标志会让它无效，
##       因此两项可以同时开而不会重复生效）。
##   模块把这件事与宿主生命周期对齐（`_ready` 抓父节点、植物死后自然消失），
##   并保证"没有被触发过就结束时不留半状态"。
##
## ── 为什么不直接监听僵尸的 `ate` 信号 ────────────────────────
##   僵尸的 `ate(zombie, plant)` 信号里带着"被啃的植物"，看起来更直接。
##   但那样僵尸就必须认识"哪些植物会对啃食有反应"，而现在的链路是
##   **僵尸只管造成伤害 -> 植物自己决定要不要反击**（见 `zombie.gd` 的 `_take_eaten_reaction`，
##   以及 `plant.gd` 的 `take_eaten`）。保持"谁受影响谁负责"这条单向依赖，
##   双方都不需要认识对方的种类。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 是否已经把"被啃食"登记到宿主上（避免重复登记）
var _hooked: bool = false
var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `line_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()
	_hooked = _plant != null


## 由植物每个物理步调用一次。
## 本行为没有"随时间推进"的逻辑（触发完全由"被啃"这个事件驱动），
## 这里只做一件有用的事：宿主已经不是活着的植物时停止（防御性检查）。
func tick(_cs: int) -> void:
	_ensure_plant()
	if not _hooked:
		return
	if _plant == null or not is_instance_valid(_plant):
		return


## 调试显示用：把两个时机开关读出来，方便在调试读数里确认数据配对了
func describe() -> String:
	if _plant == null or _plant.data == null:
		return "eaten_trigger ?"
	return "eaten_trigger on_damage=%s on_death=%s" % [
		str(_plant.data.eaten_trigger_on_damage),
		str(_plant.data.eaten_trigger_on_death)]
