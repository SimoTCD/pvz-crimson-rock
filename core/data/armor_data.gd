extends "res://core/data/entity_data.gd"

## 防具数据（玩法数据，2.3：自定义 Resource + .tres）。
##
## 设计依据：设计文档 3.5（命中判定）、3.6（防具结构）、3.7（分段外观）。
##
## ── 字段表与缺省值（第 13 轮）────────────────────────────────
##   下面每个 `@export` 后面的值就是**缺省值**；`.tres` 里只写需要覆写的字段。
##   完整字段表见设计文档 2.7。
##
## ⚠ **数值未确认**（设计文档 14.2 第 14 项：路障头盔的抗性/免疫数值）。
##
## 身份与防御字段（含**减算防御 / 减算脆弱 / 乘算抗性 / 乘算易伤 / 免疫**）
## 继承自 core/data/entity_data.gd。

## **`is_immune()` 要用的伤害类型归一化与"全防具缺省免疫毒素 / 心灵"两个记号。**
##
## 第 43 轮的规格：*"所有防具默认免疫毒素与心灵伤害（除非防具显式设置了伤害免疫）"*。
## 本文件用**并集**实现它（见 `is_immune()`）：显式写的免疫项只会**追加**，
## 永远不会把"毒素 / 心灵"这两条缺省抹掉 —— 这正是业主那句"除非"想要的效果
## （他担心的是"写了数组就把缺省覆盖没了"）。
##
## ⚠ `DamageTypes` 这个常量**继承自 `core/data/entity_data.gd`**（父类已 preload），
##   这里**不要**再声明一次 —— 同名成员会报 "already exists in parent class"。

## 防具分类（3.6：至少区分头盔与手持物/盾牌，另有特殊类）
##
## ⚠ **本字段不决定防具能防护哪个方向**（业主第 18 轮明确）：
##   *"防具的类型不应定义防具可以防护的方向。防具可以防护的方向应当由这个防具本身
##   来定义（如果这个防具本身没有定义它防护的方向，那么缺省值为全身）。
##   如果一个防具没有定义它的类型，那么缺省值为头盔类型。"*
##   也就是说：分类只是"这算头盔还是手持物"，防护方向完全看下面的
##   `guard_direction`。路障头盔就是"头盔分类 + 防护全身"这个反直觉但已确认的组合。
##
## ⚠ **第 28 轮起 `.tres` 里写字符串**（`&"helmet"`），不再是序号（旧序号仍然认）。
const SLOT_HELMET := &"helmet"
const SLOT_SHIELD := &"shield"
const SLOT_SPECIAL := &"special"
const SLOT_ALL: Array[StringName] = [SLOT_HELMET, SLOT_SHIELD, SLOT_SPECIAL]
const SLOT_LEGACY_INTS := {0: SLOT_HELMET, 1: SLOT_SHIELD, 2: SLOT_SPECIAL}
const SLOT_HINT := "helmet,shield,special"

## 防护方向（3.5：由"防具自身规则 + 攻击者 + 攻击来源方向"共同决定）
##
## ── ⚠ 第 34 轮：`left` / `right` 改成了 `front` / `back` ────────
##   业主第 34 轮的原话：*"僵尸的防具的防御方向中的（固定为）左和（固定为）右
##   应当改为前和后。前和后相对于僵尸的朝向的影响。僵尸的朝向默认为左。
##   僵尸的行走方向就是僵尸的朝向，僵尸的移动速度也默认作用于和僵尸的朝向相同的方向。
##   一个朝向左的僵尸会向左移动，其「防御前方」的防具会防御从这个僵尸的左边
##   发射而来的平射子弹。"*
##
##   于是"前 / 后"是**相对僵尸朝向**的（见 `Zombie.facing`），
##   判据落在 `covers()` 里。**旧数据里的 `left` / `right` 仍然认**
##   （按"朝向缺省是左"折算：left -> front、right -> back），
##   因为那正是它们在改名前唯一可能有过的含义。
##
## ⚠ 一个方向到底算不算"前"由**被打者自己**回答：`Zombie.take_damage()` 把
##   "攻击者相对于我"的方向向量交给 `covers()`，与朝向点积之后才知道答案。
##   本文件因此**不认识僵尸**，只做纯几何。
const GUARD_NONE := &"none"
const GUARD_FRONT := &"front"
const GUARD_BACK := &"back"
const GUARD_TOP := &"top"
const GUARD_ALL := &"all"
const GUARD_ALL_VALUES: Array[StringName] = [
	GUARD_NONE, GUARD_FRONT, GUARD_BACK, GUARD_TOP, GUARD_ALL,
]
## 旧写法：序号 1 = 左、2 = 右（第 27 轮及以前）。第 34 轮起它们按名字折算成前 / 后。
const GUARD_LEGACY_INTS := {
	0: GUARD_NONE, 1: GUARD_FRONT, 2: GUARD_BACK, 3: GUARD_TOP, 4: GUARD_ALL,
}
## 改名前的字符串记号（第 28~33 轮）→ 第 34 轮的新记号。
## "朝向缺省是左"意味着 old left = front、old right = back（见上面的原话）。
const GUARD_RENAMED_STRINGS := {
	&"left": GUARD_FRONT,
	&"right": GUARD_BACK,
}
const GUARD_HINT := "none,front,back,top,all"


## 把数据里写的分类归一成上面三个记号（字符串推荐 / 旧序号兼容）
static func normalize_slot(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if SLOT_ALL.has(token) else SLOT_HELMET
	if value is int or value is float:
		return SLOT_LEGACY_INTS.get(int(value), SLOT_HELMET)
	return SLOT_HELMET


static func is_valid_slot(value) -> bool:
	if value is StringName or value is String:
		return SLOT_ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return SLOT_LEGACY_INTS.has(int(value))
	return false


## 把数据里写的防护方向归一成上面五个记号。
##
## 认得出的一律用新记号（`front` / `back`）；改名前的 `left` / `right` 按
## "朝向缺省是左"折算（见 `GUARD_RENAMED_STRINGS`）；其余认不出的落到 `all`
## （与"如果这个防具本身没有定义它防护的方向，那么缺省值为全身"同一条兜底）。
static func normalize_guard(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if GUARD_ALL_VALUES.has(token):
			return token
		return GUARD_RENAMED_STRINGS.get(token, GUARD_ALL)
	if value is int or value is float:
		return GUARD_LEGACY_INTS.get(int(value), GUARD_ALL)
	return GUARD_ALL


static func is_valid_guard(value) -> bool:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return GUARD_ALL_VALUES.has(token) or GUARD_RENAMED_STRINGS.has(token)
	if value is int or value is float:
		return GUARD_LEGACY_INTS.has(int(value))
	return false


# ---------------------------------------------------------------------------
# "这个方向挡不挡得住"（第 34 轮新增）
# ---------------------------------------------------------------------------

## **这件防具挡不挡得住来自 `dir_to_attacker` 方向的攻击**。
##
## 参数：
##   `guard`          防护方向（字符串记号 / 旧序号 / 旧名字都认）；
##   `dir_to_attacker` **从被打者指向攻击者**的单位向量
##                    （零向量 = 方向不明，此时**只有 `all` 挡得住**）；
##   `facing`         被打者的**朝向单位向量**（`Zombie.facing_vector()`）。
##
## ── 每一条判据 ──────────────────────────────────────────────
##   `none`  —— 什么都不挡（"无防护"）。
##   `all`   —— 全挡（业主："如果这个防具本身没有定义它防护的方向，那么缺省值为全身"）。
##   `front` —— 攻击者在**朝向那一侧**：`dir_to_attacker · facing > 0`。
##              业主的原话：*"一个朝向左的僵尸……其「防御前方」的防具会防御
##              从这个僵尸的左边发射而来的平射子弹。"*  朝左时 facing = (-1, 0)，
##              而从左边来的子弹给出的方向正是 (-1, 0)，点积 = 1 > 0 ✓
##   `back`  —— 与上一条相反：`dir_to_attacker · facing < 0`。
##   `top`   —— 攻击者在**上方**（`dir_to_attacker.y < 0`）。本作 y 向下增加，
##              因此"上方"是负 y。这一条目前没有数据用到（特殊防具还没做），
##              但它与 3.5 列出的三种情形（正面 / 背面 / 上方）一一对应。
##
## ⚠ 用的是**严格不等号**：正上方打来的攻击与朝向垂直（点积 0），
##   既不算前方也不算后方 —— 那正是"只防上方"的防具存在的理由。
static func covers(guard, dir_to_attacker: Vector2, facing: Vector2) -> bool:
	match normalize_guard(guard):
		GUARD_ALL:
			return true
		GUARD_NONE:
			return false
		GUARD_TOP:
			return dir_to_attacker.y < 0.0
		GUARD_FRONT:
			return dir_to_attacker.dot(facing) > 0.0
		GUARD_BACK:
			return dir_to_attacker.dot(facing) < 0.0
	return true


## **这件防具是不是"防护全身"**。
##
## ── 它是谁的唯一判据（第 34 轮业主的规则）────────────────────
##   业主：*"那些不是防护全身的防具在受到范围性效应（比如爆炸）的影响时，防具会和
##   僵尸本体一起承受等量的伤害。只有那些防护全身的防具在受到范围性效应的影响时，
##   防具才会为僵尸本体抵挡（不过量的）伤害。"*
##
##   因此 `Zombie.take_damage()` 在"这次伤害来自范围效应"时**只问这一句**：
##   true 的防具走原来的"先扣防具、溢出给本体"；false 的防具不保护本体，
##   而是与本体**一起**承受等量伤害。
##
## ⚠ 这里判的是 `guard_direction == all`，**不是**"类型是头盔" ——
##   业主第 18 轮已经明确"防具的类型不应定义防具可以防护的方向"。
static func is_full_body(guard) -> bool:
	return normalize_guard(guard) == GUARD_ALL


# ---------------------------------------------------------------------------
# "这件防具是不是独立于僵尸"（第 43 轮新增）
# ---------------------------------------------------------------------------
##
## 业主第 43 轮的规格：
##   *"请为防具增加一个新的布尔值型变量「是否独立于僵尸」，缺省值为 false
##   （对于那些并非防护全身的防具，缺省值为 true）。"
##   *"独立于僵尸的防具会单独承受伤害，即使伤害数值超过了该防具的生命值，
##   超出的部分也不会转移到僵尸本体上。"*
##
## ── 为什么是三态而不是布尔量（与 `PlantData.free_planting` 同一套做法）──
##   业主要的是"**没有显式声明**时按是否防护全身取缺省"。而 Godot 的
##   `@export var x: bool` **无法区分"没写"与"写了 false"**（两者读出来都是 false）。
##   因此用一个三态整数，下拉框里就是业主需要的那三个选项：
##
##     `auto`（= -1，缺省）= 没声明 -> 按是否防护全身取缺省（全身 false、其余 true）
##     `no`  （=  0）      = 显式声明"不独立"（溢出伤害照旧转移给本体）
##     `yes` （=  1）      = 显式声明"独立"（超出部分不转移）
##
##   读取一律走 `is_independent()`（实例方法），**不要**直接读这个整数。
const INDEPENDENT_AUTO := -1
const INDEPENDENT_NO := 0
const INDEPENDENT_YES := 1
const INDEPENDENT_HINT := "auto,no,yes"


static func is_valid_independent(value) -> bool:
	if value is int or value is float:
		var code := int(value)
		return code == INDEPENDENT_AUTO or code == INDEPENDENT_NO or code == INDEPENDENT_YES
	return false


## **把"三态 + 防护方向"折成一个布尔量**（缺省判据的唯一落点）。
##   `auto` -> **防护全身 = false、非全身 = true**（业主给的缺省）；
##   显式 `no` / `yes` 就按写下的算。
static func resolve_independent(value, guard) -> bool:
	var code := int(value)
	if code == INDEPENDENT_YES:
		return true
	if code == INDEPENDENT_NO:
		return false
	return not is_full_body(guard)


# ---------------------------------------------------------------------------
# 数值
# ---------------------------------------------------------------------------

## 独立生命值（3.1：降至 0 或以下时防具被摧毁，且**丢失、不再恢复**）
@export var health: int = 300
## **碰撞箱 / 占位图形尺寸**（虚拟像素）。
## 与植物同理：防具目前没有"体型"枚举（第 14 轮只为僵尸引入），直接写尺寸。
@export var body_size: Vector2 = Vector2(22, 14)


## 实际使用的碰撞箱 / 占位图形尺寸（与植物/僵尸的读取方式保持一致）
func box_size() -> Vector2:
	return body_size

## 防具分类，取值见上方 `SLOT_*` 常量（字符串写法，第 28 轮）
@export_custom(PROPERTY_HINT_ENUM, "helmet,shield,special") var slot: StringName = SLOT_HELMET

## 防护方向，取值见上方 `GUARD_*`（**第 34 轮起是前 / 后，不再是左 / 右**）。
##
## **缺省 = `ALL`（防护全身）**（业主第 18 轮确认："如果这个防具本身没有定义它防护的
## 方向，那么缺省值为全身"）。路障头盔就是用它 ——
## 反直觉但业主已明确："路障僵尸头上的路障被预期为……防护全身（而不是只防护上方）"。
##
## 首批只做**头盔**（GUARD_ALL：无论从哪个方向打都先打到它）；
## 手持防具（只防一侧）本期不实现，但字段与判据（`covers()`）都已经就位。
##
## ⚠ 下拉框里没有 `left` / `right` 了：它们是第 28~33 轮的记号，
##   现在按"朝向缺省是左"折算出前 / 后（见 `GUARD_RENAMED_STRINGS`）。
@export_custom(PROPERTY_HINT_ENUM, "none,front,back,top,all") var guard_direction: StringName = GUARD_ALL


# ---------------------------------------------------------------------------
# 第 43 轮新增的两个玩法字段
# ---------------------------------------------------------------------------

## **是否独立于僵尸**（第 43 轮）。三态：`auto`(缺省) / `no` / `yes`。
##
## 判据与理由见 `resolve_independent()`；读取请走实例方法 `is_independent()`。
## 本作里的取值：铁桶 / 运动头盔（防护全身）走缺省 false；
## 铁丝网门（只防前方）走缺省 -> true；报纸（只防前方）走缺省 -> true。
@export_custom(PROPERTY_HINT_ENUM, "auto,no,yes") var independent: int = INDEPENDENT_AUTO

## **是否有磁性**（第 43 轮）。缺省 false。
##
## 业主第 43 轮：*"请为防具增加一个新的布尔值型变量「有磁性」，缺省值为 false。
## 有磁性的防具为：铁丝网门、铁桶。其余防具没有磁性。"*
##
## ⚠ 本期它**没有任何效果**（与第 34 轮的 `uncrushable` 状态同理）：它是给"磁力菇"
##   之类将来的机制预留的位置。把它做成**字段**而不是"什么可以磁性"的硬编码列表，
##   是为了让"哪种防具会被磁力吸走"完全由数据说了算。
@export var magnetic: bool = false


## **这一件防具是不是"独立于僵尸"**（见 `resolve_independent()`）。
func is_independent() -> bool:
	return resolve_independent(independent, guard_direction)


## **防具的免疫**（第 43 轮重写，覆盖基类实现）。
##
## 业主第 43 轮：*"所有防具默认免疫毒素与心灵伤害（除非防具显式设置了伤害免疫）"*。
##
## ── 为什么做成"并集"而不是"覆盖"（一处必须写清的决定）────────
##   业主那句"除非"有两种读法：① 显式写免疫就**整份替换**缺省；② 显式写免疫只是
##   **追加**。假若取①，那么"某件防具写了「免疫火焰」"会**顺手丢掉**毒素 / 心灵免疫
##   —— 那几乎一定是数据作者的疏漏，而症状是"这件防具突然能被毒素打"。
##   本实现取②（并集）：`{毒素, 心灵} ∪ 显式 immunities`，
##   于是业主的"除非"只体现为"显式项一律生效"，缺省项永不被意外抹掉。
##
##   ⚠ `mind`（心灵）在本工程里对应 `DamageTypes.PSYCHIC`（没有单独的 MIND 类型）。
func is_immune(damage_type: StringName) -> bool:
	var normalized := DamageTypes.normalize(damage_type)
	if normalized == DamageTypes.POISON or normalized == DamageTypes.PSYCHIC:
		return true
	return super.is_immune(damage_type)


# ---------------------------------------------------------------------------
# 预留字段（13 节要求留接口，本期不实现）
# ---------------------------------------------------------------------------

## 预留：再生防具（13 节："防具数值结构不应假设破坏即终结"）。本期恒为 false。
@export var regenerates: bool = false

## 分段外观（3.7 / 3.6：按剩余生命值改变贴图，路障与铁桶都如此）。
## 结构等做该机制时定稿（路线图 D7），本期只留字段。
@export var segments: Array[Dictionary] = []
