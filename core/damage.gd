extends RefCounted

## 伤害结算：**唯一**的伤害公式实现。
##
## 设计依据：设计文档 3.3（抗性 / 易伤 / 免疫）+ 第 13 轮 Project Owner 明确的
## **抗性穿透**规则。
##
## ── 公式（第 43 轮：**减算防御 + 乘算抗性/易伤**两段）──────────
##   第一段（减算，第 13 轮确立，第 43 轮只是把字段更名）：
##     有效防御 = max(0, 减算防御 − 抗性穿透)
##     基数     = max(0, 原始伤害 − 有效防御 + 减算脆弱)
##   第二段（乘算，第 43 轮新增）：
##     系数   = max(0.0, 1.0 − max(0.0, 乘算抗性)) × (1.0 + max(0.0, 乘算易伤))
##     实际伤害 = round(基数 × 系数)
##   若目标对该类型**免疫** -> 实际伤害 = 0
##
## ── 第 13 轮的确认结论（第一段仍在用）───────────────────────
##   1. **减算防御与减算脆弱是两个独立属性**（不再用"负防御 = 脆弱"的写法）：
##      钝击防御 5 + 钝击脆弱 5 受到 10 点钝击 -> 10 − 5 + 5 = **10**。
##   2. **抗性穿透**削弱的是对方的**减算防御**：
##      同样情况但攻击带"钝击穿透 2" -> 防御 5−2=3 -> 10 − 3 + 5 = **12**。
##
## ── 第 43 轮：两套"抗性 / 易伤"的区别（业主的规格）──────────
##   业主把旧字段（改名为 defense / weakness）定义为"**减算**：从每一击里减去 / 加上
##   一个固定值"，把新字段 `*_multipliers` 定义为"**乘算**：按百分比减免 / 提高每一击"。
##   两者可以同时存在，先后顺序就是上面的"先减算、再乘算"。
##
##   ⚠ **"多个来源只取最高的那一个"**：因为每种伤害类型在同一份数据里只有一个
##     乘算值，所以"最高者生效"是该存储形式的**天然结果**，不需要额外的取最大逻辑。
##     若将来出现"临时性的额外抗性"（来自状态 / 光环），那时才需要在这里聚合。
##
## ── 一处文档没写、由实现补上的细节 ──────────────────────────
##   穿透超过防御时，`有效防御` 被**夹到 0**（即穿透过量**不会**变成额外伤害）。
##   理由：同类作品的常规做法，且"额外伤害"应当由脆弱或攻击力表达。
##   已登记为 14.2 第 16 项，若业主另有想法只需改这一行。
##
## 实现约定：不使用 class_name，一律通过
##   const Damage = preload("res://core/damage.gd")
## 引用。

# ---------------------------------------------------------------------------
# 伤害的**来源**（第 34 轮新增）
# ---------------------------------------------------------------------------
##
## ── 为什么伤害需要知道"从哪来" ──────────────────────────────
##   业主第 34 轮把防具的防护方向从"左 / 右"改成了"**前 / 后**"：
##   *"一个朝向左的僵尸会向左移动，其「防御前方」的防具会防御从这个僵尸的左边
##   发射而来的平射子弹。"*
##   于是"这件防具挡不挡得住"要由**攻击来源的方向**与**僵尸的朝向**共同决定，
##   而"来源方向"必须由攻击者一路传进来。
##
##   同一轮还有一条只对**范围效应**成立的规则（见 `gameplay/entities/zombie.gd`）：
##   不是防护全身的防具在挨爆炸时会和本体一起承受等量伤害。因此"这是一次范围效应"
##   也是来源信息的一部分。
##
## ── 表示形式 ────────────────────────────────────────────────
##   一张字典，由下面两个工厂函数造出来，随 `take_damage()` 一起传下去：
##
##     {"kind": &"ranged", "dir": Vector2(-1, 0)}   平射 / 投掷的子弹
##     {"kind": &"melee",  "dir": Vector2(-1, 0)}   近战（僵尸啃植物、将来的啃咬僵尸）
##     {"kind": &"area"}                            范围效应（爆炸、将来的光环）
##     {"kind": &"direct"}                          **直击本体**（黄油毛茛的黄油糊脸）
##
##   `dir` 是"**攻击者相对于被打者的方向**"（单位向量，指向攻击者）。
##   ⚠ 传 null（缺省）表示"来源不明"：那时防具**一律参与承伤**
##     （第 17~33 轮的行为）—— 这样所有不传来源的老调用方与自测都逐字不变。
##
##   `kind` 认不出来 / 为空时也走"来源不明"那条路，而**不是**当成范围效应：
##   把未知来源当成范围效应会让"非全身防具不再保护本体"这条规则意外扩散到别处。

## 平射 / 投掷的子弹
const SOURCE_RANGED := &"ranged"
## 近战（啃咬之类）
const SOURCE_MELEE := &"melee"
## **范围效应**（爆炸的定义见 `core/effects.gd`：瞬发、圆形或矩形、要有中心）
const SOURCE_AREA := &"area"
## **直击本体**（第 49 轮新增，黄油毛茛的反击）。
##
## 业主第 49 轮：*"黄油会直接命中这个僵尸，绕过所有不是防护全身的防具，只有防护全身的
## 防具才能尝试为这个僵尸的本体吸收伤害。"*
##
## 它与 `SOURCE_AREA` 的相同点：**只有防护全身的防具参与承伤**。
## 与 `SOURCE_AREA` 的差别：非全身防具**完全不参与** —— 既不为本体抵挡、也**不陪本体掉血**
## （范围效应的"陪葬"规则只属于 `SOURCE_AREA`，见 `Zombie.take_damage()` 的 2b 步）。
const SOURCE_DIRECT := &"direct"

## 全部已知的来源种类（校验 / 调试用）
const SOURCE_KINDS: Array[StringName] = [
	SOURCE_RANGED, SOURCE_MELEE, SOURCE_AREA, SOURCE_DIRECT,
]


## 造一份"有方向的"伤害来源（平射 / 近战用）。
##
## `dir` 会被归一化；为零向量时原样保留（表示"方向不明"），
## 那时防具的方向判定会得出"哪一边都不算"，见 `core/data/armor_data.gd` 的 `covers()`。
static func directional_source(kind: StringName, dir: Vector2) -> Dictionary:
	var normalized := dir.normalized() if dir != Vector2.ZERO else Vector2.ZERO
	return {"kind": kind, "dir": normalized}


## 造一份"范围效应"的伤害来源。
##
## 它**没有方向**：范围效应的两条规则（爆炸中心的距离、防具是否全身）都不看攻击者
## 站在哪一边 —— 见业主第 34 轮的原话："那些不是防护全身的防具在受到范围性效应
## （比如爆炸）的影响时，防具会和僵尸本体一起承受等量的伤害。"
static func area_source() -> Dictionary:
	return {"kind": SOURCE_AREA}


## 造一份"直击本体"的伤害来源（第 49 轮，黄油毛茛的反击）。
##
## 语义见 `SOURCE_DIRECT`：只有**防护全身**的防具参与承伤；非全身防具完全不参与
## （不替本体抵挡，也不陪本体掉血）。因此它既不是"有方向的攻击"，也不是"范围效应"。
static func direct_source() -> Dictionary:
	return {"kind": SOURCE_DIRECT}


## 从一份来源里取"种类"（缺省 / 认不出时返回空记号 = 来源不明）
static func kind_of(source) -> StringName:
	if source is Dictionary:
		var kind: StringName = (source as Dictionary).get("kind", &"")
		return kind if SOURCE_KINDS.has(kind) else &""
	return &""


## 从一份来源里取"方向"（来源不明 / 没有方向时返回零向量）
static func direction_of(source) -> Vector2:
	if source is Dictionary:
		var dir: Vector2 = (source as Dictionary).get("dir", Vector2.ZERO)
		return dir
	return Vector2.ZERO


## 这份来源是不是一次范围效应
static func is_area(source) -> bool:
	return kind_of(source) == SOURCE_AREA


## 结算一次伤害。
##
## `defenses` 是任何"带防御属性"的对象（`core/data/entity_data.gd` 及其子类：
## 植物 / 僵尸 / 防具），需要有 defense_for() / weakness_for() /
## resistance_multiplier_for() / vulnerability_multiplier_for() / is_immune()。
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
	# 第一段：减算（防御 − 穿透，夹到 0；再加脆弱，夹到 0）
	var effective_defense: int = maxi(
		0, defenses.defense_for(damage_type) - maxi(0, resistance_penetration))
	var weakness: int = defenses.weakness_for(damage_type)
	var base: int = maxi(0, raw_damage - effective_defense + weakness)
	# 第二段：乘算（抗性减免 × 易伤提高）
	var resistance: float = maxf(0.0, defenses.resistance_multiplier_for(damage_type))
	var vulnerability: float = maxf(0.0, defenses.vulnerability_multiplier_for(damage_type))
	var factor: float = maxf(0.0, 1.0 - resistance) * (1.0 + vulnerability)
	return maxi(0, int(round(float(base) * factor)))
