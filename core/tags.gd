extends RefCounted

## **标签（tags）的唯一清单**（第 44 轮新增）。
##
## ── 业主第 44 轮的规格（原文）────────────────────────────────
##   *"我希望为植物和僵尸都可以拥有一个新变量：标签。标签是一个不允许重复元素的无序
##   集合。标签本身没有任何特殊的游戏规则。没有被显式设置任何标签的植物或僵尸默认为
##   没有任何标签。应当预定义一些标签（把以下标签按字母顺序排列："attacker",
##   "producer", "defender", "supporter", "trap", "pea", "flower", "imp", "leafy",
##   "rhizome", "fruit", "bean", "gargantuar", "nut", "mushroom", "berry", "thorny",
##   "browncollar"。这些标签以后还会扩展，所以请告诉我他们在什么地方定义。另外，
##   其中的 "attacker", "producer", "defender", "supporter", "trap" 是代表"植物分工"
##   的标签……其余标签都是"种族 / 类属"性质的标签），但也允许自定义标签（使用未被预定义
##   的标签时只提出警告，不阻碍游戏进行）。"*
##
## ── 三件事各自落在哪 ────────────────────────────────────────
##   1. **字段**：`EntityData.tags`（植物与僵尸都继承它）；
##   2. **预定义清单**：本文件（业主的五个"分工"标签 + 十三个"种族 / 类属"标签，
##      第 45 轮又按业主在数据里实际用到的五个补进来：special / explosive / icetype /
##      electrictype / cucurbit —— 于是现在是 5 + 18 = 23 个）；
##   3. **校验**：`tools/verify_data.gd` —— 重复元素报**问题**，未预定义的自定义标签
##      报**警告**（业主："只提出警告，不阻碍游戏进行"）。
##
## ── 存放形式与顺序 ──────────────────────────────────────────
##   `.tres` 里写字符串数组：`tags = Array[StringName]([&"attacker", &"pea"])`。
##   它是**无序集合**：`ALL` 只是为了下拉框 / 报错信息 / 文档有一个确定的顺序而排成
##   字母序（业主："把以下标签按字母顺序排列"），**不代表标签之间有优先级**。
##   比较、去重一律走 `normalize()`，不要自己排序或去重（那会写出第二套规则）。
##
## 实现约定：不使用 `class_name`，一律通过
##   const Tags = preload("res://core/tags.gd")
## 引用。

# ---------------------------------------------------------------------------
# 「植物分工」标签（业主点名的五个）
# ---------------------------------------------------------------------------
#
# 业主的定义（原文）：
#   * attacker —— 豌豆射手、卷心菜投手、地刺这种**只要留在场上就会持续发动攻击**的
#     植物（不论攻击方式）；
#   * producer —— 可以生产阳光或叶绿素资源的植物；
#   * defender —— 更适合承受伤害的植物；
#   * supporter —— 辅助植物；
#   * trap      —— 土豆地雷、窝瓜、冰冻生菜这种"虽然会持续留在场上，但被触发后
#     **只生效一次（或有限的次数）**然后就会消失或消灭自己的陷阱类植物"。
#
# ⚠ 它们是**植物的**分工标签。僵尸身上出现分工标签是数据写错了，
#   `--verify` 会报一条警告（但不阻止运行 —— 标签本身不参与任何游戏规则）。

## 持续攻击
const ATTACKER := &"attacker"
## 生产阳光 / 叶绿素
const PRODUCER := &"producer"
## 承受伤害
const DEFENDER := &"defender"
## 辅助
const SUPPORTER := &"supporter"
## 触发一次后消失 / 自我消灭的陷阱
const TRAP := &"trap"

## 全部「植物分工」标签（**字母序**：attacker / defender / producer / supporter / trap）
const ROLE_TAGS: Array[StringName] = [ATTACKER, DEFENDER, PRODUCER, SUPPORTER, TRAP]


# ---------------------------------------------------------------------------
# 「种族 / 类属」标签（业主点名的十三个）
# ---------------------------------------------------------------------------
#
# 这些标签**没有任何游戏规则**（业主："标签本身没有任何特殊的游戏规则"）：
# 它们只是分类，供将来的图鉴筛选、关卡筛选、成就之类使用。

## 豌豆类
const PEA := &"pea"
## 花类
const FLOWER := &"flower"
## 小鬼（僵尸）
const IMP := &"imp"
## 多叶 / 叶菜类
const LEAFY := &"leafy"
## 根茎类
const RHIZOME := &"rhizome"
## 果实类
const FRUIT := &"fruit"
## 豆类
const BEAN := &"bean"
## 巨人（僵尸）
const GARGANTUAR := &"gargantuar"
## 坚果类
const NUT := &"nut"
## 蘑菇类
const MUSHROOM := &"mushroom"
## 浆果类
const BERRY := &"berry"
## 带刺类
const THORNY := &"thorny"
## 棕色衣领（普通僵尸家族）
const BROWNCOLLAR := &"browncollar"

# ── 第 45 轮补登记的五个（业主在 data/plants 里自行用上了，`--verify` 当时报了 10 条
#    "未预定义标签"警告）。它们的含义由业主的数据用法推出来，这里只做登记：
## 奇兵（与 `PlantTypes.SPECIAL` 同名的"类型"标签；樱桃炸弹 / 毁灭菇用它）
const SPECIAL := &"special"
## 爆炸物（樱桃炸弹 / 土豆地雷 / 毁灭菇 / 寒冰菇 / 竹笋 / 冰冻生菜）
const EXPLOSIVE := &"explosive"
## 冰属性（寒冰射手 / 寒冰菇 / 冰冻生菜）
const ICETYPE := &"icetype"
## 电属性（闪电芦苇）
const ELECTRICTYPE := &"electrictype"
## 瓜类（南瓜头 / 窝瓜）
const CUCURBIT := &"cucurbit"
## **持炭者**（第 58 轮：烧烤僵尸 Barbecuing Zombie）。
## ⚠ 它**不是**一个"种族 / 类属"（不进 `CATEGORY_TAGS`）—— 烧烤僵尸仍然是僵尸，
##   只是手里多了一件东西。因此它只登记为预定义标签，让 `--verify` 不再报
##   "未预定义标签"警告；界面上不拿它做分组（见 `CATEGORY_TAGS` 的说明）。
const COALCARRIER := &"coalcarrier"

## 全部「种族 / 类属」标签（**字母序**）
const CATEGORY_TAGS: Array[StringName] = [
	BEAN, BERRY, BROWNCOLLAR, CUCURBIT, ELECTRICTYPE, EXPLOSIVE, FLOWER, FRUIT,
	GARGANTUAR, ICETYPE, IMP, LEAFY, MUSHROOM, NUT, PEA, RHIZOME, SPECIAL, THORNY,
]


# ---------------------------------------------------------------------------
# 全部预定义标签
# ---------------------------------------------------------------------------

## **预定义标签的全集**（**字母序** —— 业主："把以下标签按字母顺序排列"）。
##
##    attacker / bean / berry / browncollar / cucurbit / defender / electrictype /
##    explosive / flower / fruit / gargantuar / icetype / imp / leafy / mushroom /
##    nut / pea / producer / rhizome / special / supporter / thorny / trap
##
## ⚠ 以后加标签**只改这一个数组**（外加下面 `ALL_KEYS` 那种命名键的表如果需要文案）。
##   清单一变，`--verify` 的"未预定义标签 -> 警告"和文档里的表就一起跟上。
const ALL: Array[StringName] = [
	ATTACKER,
	BEAN,
	BERRY,
	BROWNCOLLAR,
	COALCARRIER,
	CUCURBIT,
	DEFENDER,
	ELECTRICTYPE,
	EXPLOSIVE,
	FLOWER,
	FRUIT,
	GARGANTUAR,
	ICETYPE,
	IMP,
	LEAFY,
	MUSHROOM,
	NUT,
	PEA,
	PRODUCER,
	RHIZOME,
	SPECIAL,
	SUPPORTER,
	THORNY,
	TRAP,
]

## 下拉框 / 提示串（`@export_custom` 要一个逗号分隔的字符串；顺序 = `ALL`）
const HINT := "attacker,bean,berry,browncollar,coalcarrier,cucurbit,defender,electrictype,explosive,flower,fruit,gargantuar,icetype,imp,leafy,mushroom,nut,pea,producer,rhizome,special,supporter,thorny,trap"

## 玩家可见的标签名走国际化键（11.1：代码里不得出现自然语言字面串）。
##
## ⚠ 目前**没有**标签出现在玩家界面上（标签不参与任何游戏规则），因此这些键只服务
##   将来的图鉴筛选与调试读数；`--verify` 只查**已经在用的**那一批（见那里）。
const NAME_KEYS := {
	ATTACKER: "ui.tag.attacker",
	PRODUCER: "ui.tag.producer",
	DEFENDER: "ui.tag.defender",
	SUPPORTER: "ui.tag.supporter",
	TRAP: "ui.tag.trap",
	PEA: "ui.tag.pea",
	FLOWER: "ui.tag.flower",
	IMP: "ui.tag.imp",
	LEAFY: "ui.tag.leafy",
	RHIZOME: "ui.tag.rhizome",
	FRUIT: "ui.tag.fruit",
	BEAN: "ui.tag.bean",
	GARGANTUAR: "ui.tag.gargantuar",
	NUT: "ui.tag.nut",
	MUSHROOM: "ui.tag.mushroom",
	BERRY: "ui.tag.berry",
	THORNY: "ui.tag.thorny",
	BROWNCOLLAR: "ui.tag.browncollar",
	# ── 第 45 轮补登记的五个
	SPECIAL: "ui.tag.special",
	EXPLOSIVE: "ui.tag.explosive",
	ICETYPE: "ui.tag.icetype",
	ELECTRICTYPE: "ui.tag.electrictype",
	CUCURBIT: "ui.tag.cucurbit",
	# ── 第 58 轮：烧烤僵尸的"持炭者"
	COALCARRIER: "ui.tag.coalcarrier",
}


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 这是不是一个**预定义**标签（未预定义的自定义标签是允许的，只是会被警告）
static func is_known(value) -> bool:
	return ALL.has(normalize_token(value))


## 归一一枚标签：转成 `StringName`、去掉首尾空白、转小写。
##
## ⚠ 大小写统一**在这里**做（"Attacker" 与 "attacker" 是同一个标签），
##   否则同一枚标签会以两种写法散在数据里，而"去重"会漏掉它们。
static func normalize_token(value) -> StringName:
	if value is StringName or value is String:
		return StringName(String(value).strip_edges().to_lower())
	return &""


## **把数据里写的一串标签归一成"无序、去重、去掉非法项"的集合**（**唯一**实现）。
##
## 返回 `Array[StringName]`，顺序 = **预定义顺序（`ALL`）在前、自定义标签在后**。
## 排序只是为了让"同一份数据每次读出来一样"（自测可断言、调试读数稳定），
## 与"标签没有优先级"并不矛盾。
static func normalize(values) -> Array[StringName]:
	var result: Array[StringName] = []
	if not (values is Array or values is PackedStringArray):
		return result
	var seen := {}
	for raw in values:
		var token := normalize_token(raw)
		if token == &"" or seen.has(token):
			continue
		seen[token] = true
	for token in ALL:
		if seen.has(token):
			result.append(token)
	var extras: Array[StringName] = []
	for token in seen.keys():
		if not ALL.has(token):
			extras.append(token)
	# ⚠ `Array[StringName].sort()` **不是按字母序**（按内部指针排，顺序随机）——
	#   必须显式按字符串比。详见 `_by_string()` 的说明。
	extras.sort_custom(_by_string)
	result.append_array(extras)
	return result


## 一串标签里的**自定义**（未预定义）标签（`--verify` 用它报警告）
static func unknown(values) -> Array[StringName]:
	var result: Array[StringName] = []
	for token in normalize(values):
		if not ALL.has(token):
			result.append(token)
	return result


## **显示顺序**（第 69 轮新增）：玩家在图鉴「标签」栏目里看到的排列。
##
## 业主的要求：
##   *"植物的类型标签总是显示在标签栏目里的最前面。如果同一个植物有多个
##   类型标签，按字母顺序排序。然后再显示其他的标签，按 id 的英文字母顺序
##   排序。"*
##
## ⇒ **分工标签（`ROLE_TAGS`）在前**，彼此**按字母序**；
##   **其余标签在后**，彼此**按 id 的字母序**。
##
## 例：土豆地雷（`trap` + `explosive` + `rhizome`）→ **陷阱型 · 爆炸 · 根茎**。
##   火炬树（`defender` + `supporter`）→ **防御型 · 辅助型**（两个都是分工标签，按字母序）。
##
## ⚠ **没有分工标签的植物就是"不显示分工标签"**（不是显示成空）——
##   这一句是业主第 69 轮的原话：*"植物可以没有分工标签，如果没有分工标签
##   就不显示分工标签"*。
##   `cherrybomb` / `doomshroom` 就是这种情况（它们只有 `special` / `explosive`
##   这类**非分工**标签）。
##
## ⚠ 与 `normalize()` 的区别：`normalize()` 给的是**数据层**的稳定顺序
##   （预定义在前、自定义在后），那是给自测断言与调试读数用的；
##   本函数给的是**玩家看到的顺序**（分工标签在前）。
static func display_order(values) -> Array[StringName]:
	var tokens := normalize(values)
	var roles: Array[StringName] = []
	var others: Array[StringName] = []
	for token in tokens:
		if ROLE_TAGS.has(token):
			roles.append(token)
		else:
			others.append(token)
	roles.sort_custom(_by_string)
	others.sort_custom(_by_string)
	var result: Array[StringName] = []
	result.append_array(roles)
	result.append_array(others)
	return result


## **按字符串比较两个记号**（给 `Array[StringName]` 排序用的比较函数）。
##
## ⚠⚠ **踩过的坑**：`Array[StringName].sort()` **不是按字母序排的** ——
##   它按 `StringName` 的**内部指针/散列**排，顺序是随机的（实测
##   `[special, explosive, fruit]` 排成 `[special, fruit, explosive]`）。
##   ⇒ 必须用 `sort_custom()` 显式按 `String()` 比较。
static func _by_string(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)


## 这一串标签里有没有**重复元素**（业主："标签是一个不允许重复元素的无序集合"）。
##
## ⚠ 判定用"归一之后的数量"，因此 `["pea", "Pea"]` 也算重复 —— 它们本来就是同一个标签。
static func has_duplicates(values) -> bool:
	if not (values is Array or values is PackedStringArray):
		return false
	var seen := {}
	for raw in values:
		var token := normalize_token(raw)
		if token == &"":
			continue
		if seen.has(token):
			return true
		seen[token] = true
	return false


## 玩家可见的标签名（走翻译键；没有键时返回标签本身 —— 那是调试读数，不是界面文案）
##
## ⚠ 本函数是**静态**的，因此不能调 `tr()`（那是 `Object` 的方法，静态函数里没有
##   `self`）—— 必须走 `TranslationServer.translate()`。这是 GDScript 4 的一个真陷阱：
##   写 `tr(key)` 会**解析失败**（`Cannot call non-static function "tr()" from the
##   static function`），而它挂在 `EntityData` 的依赖链上，会让**整个战斗场景加载不出来**。
static func display_name(value) -> String:
	var token := normalize_token(value)
	var key: String = NAME_KEYS.get(token, "")
	if key == "":
		return String(token)
	var translated := TranslationServer.translate(key)
	return String(token) if translated == key else translated


## 英文记号（调试读数用）
static func describe(values) -> String:
	var parts := PackedStringArray()
	for token in normalize(values):
		parts.append(String(token))
	return "[%s]" % ",".join(parts)
