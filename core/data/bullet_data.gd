extends "res://core/data/entity_data.gd"

## **子弹数据**（第 17 轮新增，业主明确要求"子弹的行为由子弹本身定义"）。
##
## ── 职责划分（业主第 17 轮确立，务必遵守）────────────────────
##   **植物**只负责"发射一颗子弹"，以及"什么情况下发射、射速、子弹的初速度与弹道"。
##   **子弹**自己定义"伤害是什么、命中后造成哪些效应、长什么样子"。
##
##   因此：**豌豆射手与寒冰射手的行为代码完全相同**，唯一区别是它们射出的
##   `bullet_data` 不同（一个 `pea_bullet.tres`、一个 `ice_pea_bullet.tres`）。
##   这也意味着"再加一株会平射的植物"= 加一份 `.tres`，一行代码都不用改。
##
## ── 伤害的两条规则（业主指定）──────────────────────────────
##   1. **子弹可以自带伤害**（`damages`）。发射时如果调用方**没有指定**伤害，
##      子弹造成自己原本的伤害；有指定则**覆写**。
##      原则上：设计植物时**尽量不让植物覆写子弹的伤害**，直接用子弹默认值。
##   2. **一颗子弹可以造成不止一种伤害，但原则上不要这么做** ——
##      设计原则是"一颗子弹尽可能只造成一种伤害"。
##      `damages` 做成**数组**就是为了容纳"多种伤害"这种可能性，
##      但现有内容里每条都只有一项。
##
## ── 伤害不附加状态（业主指定的设计原则）──────────────────────
##   子弹**可以**附加状态，但那是通过 `effects`（效应）显式声明的，
##   与"伤害类型"无关。`core/damage_types.gd` 里没有任何"某类型附带某状态"的规则，
##   唯一看似例外的是"受到火焰伤害时解除寒冷/冻结"，而它由**状态自己**定义
##   （见 `core/entity_condition.gd` 的 `REMOVED_BY_DAMAGE_TYPES`）。
##
## ── 命中后做什么 ────────────────────────────────────────────
##   目前只有 `on_hit` 一种行为（命中一个敌人后消失）。将来要加"穿透多个敌人"、
##   "命中后爆炸"时，在这里加枚举值并同步 `TOKENS`。
##
## 身份字段（id / name_key / design_note）与防御字段继承自
## `core/data/entity_data.gd`（子弹自己也会被打掉时用得上防御字段，本期不用）。

## 命中后的行为（**第 28 轮起写成字符串**，业主："能使用字符串就尽可能不要使用数字"）。
##
## `.tres` 里写 **`&"vanish"`**（与 `damage_type` 同一种写法），不再是序号；
## 旧序号（0/1/2）仍然认（见 `LEGACY_INTS`）。加新行为只要追加一个常量。
const ON_HIT_VANISH := &"vanish"
const ON_HIT_PIERCE := &"pierce"
const ON_HIT_EXPLODE := &"explode"

## 全部取值（校验 / 遍历用）
const ON_HIT_ALL: Array[StringName] = [ON_HIT_VANISH, ON_HIT_PIERCE, ON_HIT_EXPLODE]

## 英文记号（`translations/strings.csv` 里的键名也用它拼：`ui.bullet.on_hit.<token>`）
const ON_HIT_TOKENS: Array[String] = ["vanish", "pierce", "explode"]

## **旧写法**（第 17~27 轮）：`.tres` 里存序号。只为不破坏既有数据而保留。
const ON_HIT_LEGACY_INTS := {0: ON_HIT_VANISH, 1: ON_HIT_PIERCE, 2: ON_HIT_EXPLODE}

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串）
const ON_HIT_HINT := "vanish,pierce,explode"


## 把数据里写的"命中后做什么"归一成上面三个记号（字符串推荐 / 旧序号兼容）
static func normalize_on_hit(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ON_HIT_ALL.has(token):
			return token
		return ON_HIT_VANISH
	if value is int or value is float:
		return ON_HIT_LEGACY_INTS.get(int(value), ON_HIT_VANISH)
	return ON_HIT_VANISH


static func is_valid_on_hit(value) -> bool:
	if value is StringName or value is String:
		return ON_HIT_ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return ON_HIT_LEGACY_INTS.has(int(value))
	return false


## 调试显示用的记号
static func describe_on_hit(value) -> String:
	if not is_valid_on_hit(value):
		return "invalid(%s)" % str(value)
	return String(normalize_on_hit(value))


# ---------------------------------------------------------------------------
# 伤害
# ---------------------------------------------------------------------------

## **这一发子弹造成的全部伤害**，每项形如：
##   {"amount": int, "damage_type": StringName, "resistance_penetration": int}
##
## 引擎不校验数组元素的内部结构（`Array[Dictionary]` 只能校验到"是字典"），
## 因此**自测里有一条断言逐项检查**这三个键存在、类型正确、`damage_type` 在清单里。
## 写错字（例如 `damage_type = &"bludgeonin"`）会被那条断言抓住——
## 否则会静默地按"无类型"结算。
@export var damages: Array[Dictionary] = []

## 命中后是否消失（业主：普通豌豆与冰豌豆都是"命中一个敌人后消失"）。
## 这是 `&"vanish"` 的便捷字段：想表达"穿透"时把 `on_hit` 改成 `&"pierce"`，
## 但那时本字段的含义要一起想清楚（见 `on_hit` 的注释）。
@export_custom(PROPERTY_HINT_ENUM, "vanish,pierce,explode") var on_hit: StringName = ON_HIT_VANISH

## 穿透时最多命中几个敌人（`on_hit = PIERCE` 时才有意义；1 = 等同消失）
@export var pierce_count: int = 1


# ---------------------------------------------------------------------------
# 命中后的**效应**（与伤害无关；业主："是否造成状态应当由一个效应本身来定义"）
# ---------------------------------------------------------------------------

## 命中时造成的全部效应。**每项都有 `type`**，其余键由 `type` 决定：
##
##   - 给**被命中者**一个状态：
##       `{"type": "condition", "condition": &"chilled", "duration_cs": 600}`
##     冰豌豆就是这一条（命中后 6 秒寒冷）。
##     可选键 `skip_if_armor_absorbed`（第 43 轮，缺省 false）：这一击若被
##     **独立防具**完全吸收（本体没吃到伤害）就不上这个状态。
##
##   - 在**命中点**炸开一场爆炸（参数与 `core/effects.gd` 的
##     `resolve_explosion` 完全相同）：
##       `{"type": "explosion", "shape": 1, "radius_px": 24.0,
##         "damage": 40, "damage_type": &"explosion"}`
##
## ⚠ 状态名必须是 `core/entity_condition.gd` 里已知的（自测有一条断言检查）。
@export var on_hit_effects: Array[Dictionary] = []


## 只挑出"给状态"的那部分效应，规范化成
## `[{"condition": StringName, "duration_cs": int, "skip_if_armor_absorbed": bool}, ...]`，
## 供命中结算使用。
##
## ── `skip_if_armor_absorbed`（第 43 轮新增）──────────────────
##   冰豌豆用：*"如果这一击打在**独立防具**上、本体一点伤害都没吃到，就不给本体上寒冷"*。
##   它是**每条状态效应自己的开关**（缺省 false = 老行为），因为这是"某一发子弹的
##   特性"而不是"状态本身的特性"。`core/effects.gd` 会先看这个开关，再问目标
##   `hit_absorbed_by_independent_armor()`。
func condition_effects() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in on_hit_effects:
		if str(entry.get("type", "")) != "condition":
			continue
		result.append({
			"condition": entry.get("condition", &""),
			"duration_cs": int(entry.get("duration_cs", 0)),
			"skip_if_armor_absorbed": bool(entry.get("skip_if_armor_absorbed", false)),
		})
	return result


## 只挑出"爆炸"的那部分效应（其余键原样保留，坐标由命中点补上）。
func explosion_effects() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in on_hit_effects:
		if str(entry.get("type", "")) != "explosion":
			continue
		result.append(entry.duplicate())
	return result


# ---------------------------------------------------------------------------
# 外观与飞行（占位图形阶段）
# ---------------------------------------------------------------------------

## ── **占位图形的形状**（第 47 轮新增）──────────────────────────
##
## 业主第 47 轮：*"子弹占位形状"* —— 不同的子弹不该都画成同一个方块：
## 豌豆是圆的、星星是五角星、竹笋火箭弹是朝前飞的笋形。
##
## 四个记号（`.tres` 里写 `shape = &"circle"` 这种形式）：
##   * `rect`   **缺省**：第 46 轮及以前的样子（方块）。不写本字段 = 老行为逐像素一致；
##   * `circle` 内切圆（豌豆 / 冰豌豆）；
##   * `star`   五角星（星星果的星星），并由 `Projectile` 每步自转；
##   * `bamboo` **朝局部 +x 的笋形**（尖朝前），由 `Projectile` 按速度方向转向
##     （竹笋火箭弹）。
##
## ── 为什么是字符串而不是枚举 ────────────────────────────────
##   与 `on_hit` / `damage_type` 同一套口径（业主第 28 轮："能使用字符串就尽可能
##   不要使用数字"）：`.tres` 里自解释，加一种形状只要追加一个常量。
##
## ⚠ 本字段**只管"画成什么样"**，与碰撞箱 / 命中判定无关：判定仍然是
##   `body_size()` 那个矩形（第 21 轮起子弹被当作"有体积的盒子"）。
##   真实美术接入后（G1）它与占位图形一起退休。
const SHAPE_RECT := &"rect"
const SHAPE_CIRCLE := &"circle"
const SHAPE_STAR := &"star"
const SHAPE_BAMBOO := &"bamboo"
const SHAPE_ALL: Array[StringName] = [SHAPE_RECT, SHAPE_CIRCLE, SHAPE_STAR, SHAPE_BAMBOO]

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串）
const SHAPE_HINT := "rect,circle,star,bamboo"


## 把数据里写的形状归一成上面四个记号（写错 -> 退回矩形，与 `on_hit` 的归一同一做法）
static func normalize_shape(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if SHAPE_ALL.has(token) else SHAPE_RECT
	return SHAPE_RECT


## 形状记号是否合法（`--verify` / 自测用；与 `normalize_shape()` 不同，写错要能被抓住）
static func is_valid_shape(value) -> bool:
	if value is StringName or value is String:
		return SHAPE_ALL.has(StringName(String(value).strip_edges().to_lower()))
	return false


## 调试显示用的形状记号
static func describe_shape(value) -> String:
	if not is_valid_shape(value):
		return "invalid(%s)" % str(value)
	return String(normalize_shape(value))


## 占位图形的形状（取上面的 `SHAPE_*`；缺省矩形 = 第 46 轮及以前的样子）。
@export_custom(PROPERTY_HINT_ENUM, SHAPE_HINT) var shape: StringName = SHAPE_RECT

## 归一后的形状记号（运行时的读取入口；写错时退回矩形，见 `normalize_shape()`）
func resolved_shape() -> StringName:
	return normalize_shape(shape)


## 占位图形的尺寸（虚拟像素）。子弹没有真实美术之前，这就是它的"体型"。
@export var body_size: Vector2 = Vector2(6, 6)

## 占位图形的填充色。**这与伤害类型的颜色是两件事**（业主已确认）：
##   本字段决定"这颗子弹长什么样"（例如冰豌豆是浅蓝）；
##   伤害数字的颜色由伤害类型决定（见 `core/damage_types.gd` 的亮色表）。
@export var display_color: Color = Color(1.0, 0.90, 0.30)

## 是否要在占位图形上显示名字（子弹太小，缺省不显示；12.6 的类别预设也是不显示）
@export var show_name: bool = false


## 碰撞箱 / 占位图形尺寸。与植物 / 僵尸一致提供 `box_size()`，
## 让"读取实体尺寸"的代码在各类实体之间写法统一。
func box_size() -> Vector2:
	return body_size


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 子弹自带的**总伤害**（各项相加）。调试读数与"未指定伤害时用自己原本的伤害"用它。
func total_damage() -> int:
	var total := 0
	for entry in damages:
		total += int(entry.get("amount", 0))
	return total


## 子弹自带的**第一种伤害类型**（用于调试读数与旧接口的兼容）。
## 没有任何伤害项时返回空（调用方应当把它当作"无类型"，见 `DamageTypes.normalize()`）。
func primary_damage_type() -> StringName:
	if damages.is_empty():
		return &""
	return damages[0].get("damage_type", &"")


## 把 `damages` 规范化成"一定有三键、类型已归一"的形式，供子弹与自测使用。
##
## 为什么需要它：数据写错时（缺键、类型名拼错）我们**希望被抓住**，
## 因此自测断言用严格模式；而运行时用本函数做一次温和的归一，
## 让子弹至少能正常工作（缺 `amount` = 0 伤害，未知类型 = 无类型）。
func normalized_damages() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in damages:
		result.append({
			"amount": int(entry.get("amount", 0)),
			"damage_type": entry.get("damage_type", &""),
			"resistance_penetration": int(entry.get("resistance_penetration", 0)),
		})
	return result


## 调试显示用
func describe() -> String:
	var parts := PackedStringArray()
	for entry in damages:
		parts.append("%d/%s" % [int(entry.get("amount", 0)), str(entry.get("damage_type", &""))])
	var effect_text := PackedStringArray()
	for entry in on_hit_effects:
		var effect_type := str(entry.get("type", "?"))
		if effect_type == "condition":
			effect_text.append("%s:%d" % [
				str(entry.get("condition", &"")), int(entry.get("duration_cs", 0))])
		else:
			effect_text.append(effect_type)
	var on_hit_token := describe_on_hit(on_hit)
	# 第 47 轮起形状也是"这一发是什么"的一部分（调试读数 / 自测要能看到）
	return "%s shape=%s dmg[%s] on_hit=%s effects[%s]" % [
		str(id), describe_shape(shape), ";".join(parts), on_hit_token,
		";".join(effect_text)]


# ---------------------------------------------------------------------------
# 缺省子弹（第 21 轮）
# ---------------------------------------------------------------------------

## **缺省豌豆**的路径。业主第 21 轮："植物自己定义自己发射什么子弹（**缺省为豌豆**）"。
const DEFAULT_BULLET_PATH := "res://data/bullets/pea.tres"

## 缺省子弹的缓存（只加载一次）
static var _default_bullet: Resource = null


## 取"缺省子弹"= 普通豌豆。
##
## ⚠ 为什么**不是**把豌豆的数值抄一份在这里：那会让"豌豆"有两个定义，
##   改一个忘一个。这里只持有**路径**，数值仍然唯一地住在
##   `data/bullets/pea.tres` 里。
##
## 植物没写 `projectile_attack.bullet`、也没有旧的 `bullet_data` 时用它
## —— 于是"一株只会开枪但没配子弹的植物"会发射普通豌豆，而不是**一枪不发**
## （第 20 轮以前那两种情况都会 push_warning 然后什么都不做）。
static func default_bullet() -> Resource:
	if _default_bullet == null and ResourceLoader.exists(DEFAULT_BULLET_PATH):
		_default_bullet = load(DEFAULT_BULLET_PATH)
	return _default_bullet