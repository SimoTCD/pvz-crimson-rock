extends Node2D

## **生命值文字节点**（第 17 轮新增）：贴在生物身上的"当前/上限"文字。
##
## ── 它为什么是独立节点 ──────────────────────────────────────
##   占位图形（`gameplay/placeholder_visual.gd`）将来会被**真实美术**替换掉（路线图 G1），
##   而生命值文字要**保留**。因此两者不共用一个节点：
##   占位图形是"临时的外观"，生命值是"要留的 UI"。
##
## ── 它怎么知道要画什么 ──────────────────────────────────────
##   父节点（`gameplay/entities/plant.gd` / `zombie.gd`）实现
##   `health_label_entries()` 与 `box_size()`，本节点只负责排版与绘制。
##   于是**植物与僵尸共用同一份画法**（业主的显示规范对两者是同一套）。
##
## ── 绘制要点 ────────────────────────────────────────────────
##   1. 位置在生物的"脚部"（碰撞箱下缘）；
##   2. **外描边**（业主明确要求"黑色外描边（而非内描边）"）：
##      用 `draw_string_outline`，它是向外扩张的描边；
##   3. 护甲行在本体行**上方**，描边为纯蓝 `#0000ff`；
##   4. 显隐由 `gameplay/battle_ui.gd` 的 `show_health` 开关控制（有一个按键切换）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const HealthLabels = preload("res://ui/creature_health_labels.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")


func _draw() -> void:
	if not _is_health_visible():
		return
	var owner_creature := get_parent()
	if owner_creature == null or not owner_creature.has_method("health_label_entries"):
		return
	var entries: Array = owner_creature.health_label_entries()
	if entries.is_empty():
		return
	# "脚部" = 碰撞箱的下缘（+ 占位图形的偏移，第 28 轮：南瓜头只占格子下半截）。
	# 碰撞箱以实体中心为基准（见各实体的 `box_size()` 注释）。
	var foot_y := 14.0
	if owner_creature.has_method("label_foot_offset_y"):
		# 植物提供了"脚在哪"的完整答案（含 `body_offset`）
		foot_y = owner_creature.label_foot_offset_y()
	elif owner_creature.has_method("box_size"):
		foot_y = owner_creature.box_size().y * 0.5
	HealthLabels.draw_health_entries(self, entries, foot_y)


## 生命值显示是否打开（由 `gameplay/battle_ui.gd` 的开关决定）。
##
## 找不到 battle_ui 时**默认显示**（业主要求的功能默认可见；
## 无头测试里没有完整的战斗场景时也应当能画出文字）。
func _is_health_visible() -> bool:
	var battle_ui = BattleScene.find_owner(self, "show_health")
	if battle_ui == null:
		return true
	return bool(battle_ui.show_health)
