extends RefCounted

## 实体**状态**（僵尸的寒冷 / 冻结）与状态效果的**唯一清单 + 唯一结算**。
##
## ── 为什么要单独一个文件 ────────────────────────────────────
##   1. "寒冷"与"冻结"到底是**状态**还是**伤害类型**，是本轮必须一次说清的概念
##      （设计文档 14.2 第 11 项把它列为未定）：
##        - **状态**是"这个实体现在处于什么情况"——减速、停住、以后可能还有燃烧 / 中毒；
##        - **伤害**是"这一次挨了多少点、属于哪一类"。
##      两者互相独立：一发子弹可以既造成寒冷伤害、又附加寒冷状态，也可以只做其中一件。
##      因此状态清单放这里，伤害类型清单放 `core/damage_types.gd`，**不混在一起**。
##   2. 减速倍率、冻结行为这类规则必须有**唯一实现**，否则每种植物都会抄一遍
##      （原版 PvZ 的经典数值是"寒冷 = 速度减半"，见下）。
##
## ── 模型（第 16 轮确定，按 Project Owner"先按原版经典行为"的指示）──────
##   每个实体身上有一个状态表：
##     一个**较强状态**（冻结）的剩余厘秒数；
##     一个**较弱状态**（寒冷）的剩余厘秒数。
##   取"较强"的那个生效，两者的剩余时间**各自独立倒数**（原版行为：冻结结束后
##   如果寒冷还没走完，僵尸会先"退化成减速"而不是立刻恢复全速）。
##   同类状态再施加时**取较长的剩余时间**（不叠加、不刷新成更短）。
##
## ── 本类不做什么 ────────────────────────────────────────────
##   不认识僵尸与植物，也不持有任何状态：它只是"状态表 + 规则"的工具箱。
##   持有状态的是 `gameplay/entities/zombie.gd`。
##
## 实现约定：不使用 class_name，一律通过
##   const EntityStatus = preload("res://core/entity_status.gd")
## 引用。

enum { NONE, CHILLED, FROZEN }

## 状态令牌（打印、`.tres`、存档里用；不要拿去显示给玩家）
const TOKENS := {
	NONE: "none",
	CHILLED: "chilled",
	FROZEN: "frozen",
}

## 玩家可见的名字走国际化键（11.1）
const NAME_KEYS := {
	NONE: "ui.status.none",
	CHILLED: "ui.status.chilled",
	FROZEN: "ui.status.frozen",
}

## **寒冷**的减速倍率：移动速度与啃食速度都乘这个数。
##
## 0.5 = "减半"，是原版 PvZ 的经典数值（寒冷状态让僵尸的一切动作慢一半）。
## ⚠ 业主尚未确认本作的数值（14.2 第 12 项），改这里就等于改所有植物。
const CHILLED_SPEED_MULTIPLIER := 0.5

## **冻结**时是否完全停住。true = 移动与啃食都停（原版行为）。
## 若将来要"冻结只是很强的减速"，把这里改成 false 并调整下面的倍率即可。
const FROZEN_STOPS_COMPLETELY := true

## 冻结时的速度倍率。0 = 完全停住（原版行为）。
## 若把 `FROZEN_STOPS_COMPLETELY` 改成 false，就改这个值（例如 0.25 = 只剩四分之一速度）。
const FROZEN_SPEED_MULTIPLIER := 0.0


# ---------------------------------------------------------------------------
# 状态表：一个实体身上"冻结剩余"与"寒冷剩余"两个整数
# ---------------------------------------------------------------------------

## 返回一张空状态表。`gameplay/entities/zombie.gd` 的 `_status` 就是它。
static func new_status() -> Dictionary:
	return {
		FROZEN: 0,
		CHILLED: 0,
	}


## 施加一个状态，持续 `duration_cs` 厘秒。
##
## 规则：**取较长的剩余时间**。理由（原版行为）：连续被冰冻生菜命中的僵尸
## 不应该因为"后一次持续时间更短"而提前解冻；反过来，被短时间命中也不该缩短
## 已有的长时间效果。
static func apply(status: Dictionary, kind: int, duration_cs: int) -> void:
	if duration_cs <= 0:
		return
	if kind != CHILLED and kind != FROZEN:
		return
	status[kind] = maxi(int(status.get(kind, 0)), duration_cs)


## 推进 `cs` 厘秒。两种状态**各自独立**倒数（见文件头"模型"一节）。
static func tick(status: Dictionary, cs: int) -> void:
	if cs <= 0:
		return
	for kind in [CHILLED, FROZEN]:
		var remaining := int(status.get(kind, 0))
		if remaining > 0:
			status[kind] = maxi(0, remaining - cs)


## 当前**生效**的状态（冻结优先于寒冷）。
static func active(status: Dictionary) -> int:
	if int(status.get(FROZEN, 0)) > 0:
		return FROZEN
	if int(status.get(CHILLED, 0)) > 0:
		return CHILLED
	return NONE


## 当前是否完全不能行动（冻结 = 停住）。
static func is_stopped(status: Dictionary) -> bool:
	return active(status) == FROZEN and FROZEN_STOPS_COMPLETELY


## 行动速度的倍率（1.0 = 正常）。移动与啃食都乘它。
static func speed_multiplier(status: Dictionary) -> float:
	match active(status):
		FROZEN:
			if FROZEN_STOPS_COMPLETELY:
				return 0.0
			return FROZEN_SPEED_MULTIPLIER
		CHILLED:
			return CHILLED_SPEED_MULTIPLIER
		_:
			return 1.0


## 剩余时间（调试显示 / 断言用）
static func remaining(status: Dictionary, kind: int) -> int:
	return int(status.get(kind, 0))


static func name_key(kind: int) -> String:
	return NAME_KEYS.get(kind, NAME_KEYS[NONE])


## 调试显示用（英文记号 + 剩余厘秒），不要用于玩家界面
static func describe(status: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in [FROZEN, CHILLED]:
		var remaining_cs: int = int(status.get(kind, 0))
		if remaining_cs > 0:
			parts.append("%s:%d" % [TOKENS[kind], remaining_cs])
	if parts.is_empty():
		return TOKENS[NONE]
	return ",".join(parts)
