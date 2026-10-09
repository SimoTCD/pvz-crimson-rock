extends RefCounted

## 伤害结算：**唯一**的伤害公式实现。
##
## 设计依据：设计文档 3.3（抗性 / 易伤 / 免疫）+ 第 13 轮 Project Owner 明确的
## **抗性穿透**规则。
##
## ── 公式 ────────────────────────────────────────────────────
##   有效抗性 = max(0, 抗性 − 抗性穿透)
##   实际伤害 = max(0, 原始伤害 − 有效抗性 + 易伤)
##   若目标对该类型**免疫** -> 实际伤害 = 0
##
## ── 第 13 轮的确认结论 ──────────────────────────────────────
##   1. **抗性与易伤是两个独立属性**（不再用"负抗性 = 易伤"的写法）：
##      钝击抗性 5 + 钝击易伤 5 受到 10 点钝击 -> 10 − 5 + 5 = **10**。
##   2. **抗性穿透**削弱的是对方的抗性：
##      同样情况但攻击带"钝击抗性穿透 2" -> 抗性 5−2=3 -> 10 − 3 + 5 = **12**。
##
## ── 一处文档没写、由实现补上的细节 ──────────────────────────
##   穿透超过抗性时，`有效抗性` 被**夹到 0**（即穿透过量**不会**变成额外伤害）。
##   理由：同类作品的常规做法，且"额外伤害"应当由易伤或攻击力表达。
##   已登记为 14.2 第 16 项，若业主另有想法只需改这一行。
##
## 实现约定：不使用 class_name，一律通过
##   const Damage = preload("res://core/damage.gd")
## 引用。

## 结算一次伤害。
##
## `defenses` 是任何"带防御属性"的对象（`core/data/entity_data.gd` 及其子类：
## 植物 / 僵尸 / 防具），需要有 resistance_for() / vulnerability_for() / is_immune()。
## 传 null 表示"没有任何防御"，直接吃满伤害。
static func resolve(
		raw_damage: int,
		damage_type: StringName,
		resistance_penetration: int,
		defenses) -> int:
	if raw_damage <= 0:
		return 0
	if defenses == null:
		return raw_damage
	if defenses.is_immune(damage_type):
		return 0
	var effective_resistance: int = maxi(
		0, defenses.resistance_for(damage_type) - maxi(0, resistance_penetration))
	var vulnerability: int = defenses.vulnerability_for(damage_type)
	return maxi(0, raw_damage - effective_resistance + vulnerability)
