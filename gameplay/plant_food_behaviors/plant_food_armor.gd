extends Node

## **叶绿素效果：回满血 + 获得护甲**（第 50 轮新增；坚果墙 / 高坚果）。
##
## ── 业主第 50 轮的规格（原文，坚果墙）────────────────────────
##   *"当它被给予 plant food 时，它进入持续 50 厘秒的叶绿素时间，并在叶绿素时间
##   开始的那一刻就将它自己的生命值恢复至满，并且获得护甲。坚果墙的护甲的机制和
##   僵尸的全身防具是一样的，护甲会保护坚果墙的全身。坚果墙的护甲不会在坚果墙的
##   叶绿素时间结束后自动消失。护甲的生命值和生命值上限都是 1500，且对穿刺伤害
##   拥有 10 防御。当拥有护甲的坚果墙受到碾压时，坚果墙不会因此直接死亡，而是他的
##   护甲受到 1000 点钝击伤害作为代替。当拥有护甲的坚果墙受到攻击时，他的护甲优先
##   代为承受（只有护甲的防御会生效，坚果墙本体的防御不和护甲的防御叠加生效），
##   且如果这次伤害足以摧毁护甲（导致护甲的生命值降至 0 或更低），那么过量的伤害
##   不会转移给坚果墙。"*
##   高坚果只有两个数字不同：生命值 / 上限 **2500**，其余相同。
##
## ── 本模块只做"开始那一刻"的两件事 ───────────────────────────
##   1. `Plant.heal_to_full()` —— 回满；
##   2. `Plant.grant_armor(data.plant_food_armor)` —— 获得一份护甲实例。
##
##   其余全部是**通用机制**，因此一行代码都不在这里：
##     · "护甲优先承伤 / 只有护甲防御生效 / 溢出不转移" -> `Plant.take_damage()`
##       的护甲分支（与僵尸的独立防具同一条规则）；
##     · "碾压时改由护甲承受 1000 钝击" -> `Plant.crush()`（业主要求的唯一入口）；
##     · "护甲不会随叶绿素时间结束消失" -> 因为它是植物身上的实例，
##       压根没有"到期"这件事（叶绿素时间只挂状态，状态到期不会碰它）；
##     · 生命值 / 防御 / 名字全部来自 `data/armors/*.tres`（**没有"坚果墙专用"的代码**）。
##
## ── 为什么最后一项要写成"实例" ──────────────────────────────
##   `ArmorData` 是共享资源，生命值必须记在实例上（与僵尸的 `ArmorInstance` 同一个理由）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 本次叶绿素时间开始时授予的护甲数据（调试 / 自测用；没有则为 null）
var granted_armor = null

var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**（业主："在叶绿素时间开始的那一刻"）
func begin() -> void:
	_ensure_plant()
	granted_armor = null
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		return
	_plant.heal_to_full()
	var armor_data = _plant.data.plant_food_armor
	if armor_data != null and _plant.grant_armor(armor_data):
		granted_armor = armor_data


## 本效果没有周期性动作（一次性效果，全部在 `begin()` 里做完）
func tick(_cs: int) -> void:
	pass


## 调试显示用
func describe() -> String:
	if granted_armor == null:
		return "armor none"
	return "armor %s hp=%d" % [str(granted_armor.id), int(granted_armor.health)]
