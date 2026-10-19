extends RefCounted

## **植物类型（plant type）的唯一清单**（第 34 轮新增）。
##
## ── 业主给的规格（原文，第 34 轮）────────────────────────────
##   业主给出了一张《植物类别》表，三种类型以**植物卡的底色**区分：
##
##   | 类型 | 底色 | 消耗 | 选卡界面 | 受冷却限制 | 受每关使用次数限制 |
##   |---|---|---|---|---|---|
##   | 普通 ordinary | 蓝绿色（就是目前卡牌的默认色 `#50c6aa`） | 仅阳光 | 能且只能进**普通植物卡槽** | 是 | 否 |
##   | 融合 fusional | 紫色（暂用 `#d060e0`） | 仅阳光 | **不能被携带**（只能用普通植物融合种出来） | 是 | 否 |
##   | 奇兵 special | 黄绿色（**与叶绿素同色**） | 仅叶绿素 | 能且只能进**奇兵植物卡槽** | 否 | 是 |
##
##   ⚠ 表里带星号的那几列是**设计原则**，不是技术限制。业主明确：
##   *"例如，普通植物的设计原则是：只消耗阳光来种植，种植不消耗叶绿素。但从技术实现的
##   层面上，如果你为一个普通植物既指定阳光消耗又指定叶绿素消耗，那么它就又需要消耗
##   指定数量的阳光，又需要消耗指定数量的叶绿素来种植。"*
##   因此本文件只提供**缺省值**（底色的缺省、可自由种植的缺省），
##   而"要花什么、受不受冷却 / 次数限制"永远由植物数据自己说了算
##   （`sun_cost` / `plant_food_cost` / `cooldown_cs` / `use_limit_per_level`）。
##
## ── 它取代了 `PlantData.card_plantable`（第 34 轮删除）──────────
##   第 13~33 轮用一个布尔量表达"能不能直接种"（`repeater` 写 false）。
##   现在那件事由**类型**表达：融合植物不可携带，其余两种各自进自己的卡槽。
##   于是"把双发射手改成普通植物"只需要把 `plant_type` 改一个词，
##   不必再去想"card_plantable 该写什么、会不会和类型打架"。
##
## ── 存储形式 ────────────────────────────────────────────────
##   `.tres` 里写**字符串** `&"ordinary"` / `&"fusional"` / `&"special"`
##   （业主：*"我希望这个变量用枚举的方式，同时支持输入字符串和整数，
##   并且实例中优先使用字符串（更直观），就像目前支持 attack_form = &"straight" 一样。"*）。
##   整数仍然认（`LEGACY_INTS`），但新数据一律写字符串。
##
## 实现约定：不使用 class_name，一律通过
##   const PlantTypes = preload("res://core/plant_types.gd")
## 引用。

## 叶绿素的颜色（奇兵植物卡的底色**就是它**：业主："黄绿色（使用和叶绿素一样的黄绿色）"）。
## ⚠ 单一来源：`ui/plant_food_hud.gd` 的数量文字也引用这里，
##   因此"改一次叶绿素颜色"两处同时变。
const PLANT_FOOD_COLOR := Color(0.62, 1.0, 0.20)

## **叶绿素时间里植物本体的底色**（第 50 轮新增）。
##
## 业主第 50 轮的规格：*"该植物的底色由常规的青色变为亮白色。"*
## ⚠ 它与上面的 `PLANT_FOOD_COLOR`（奇兵卡底色 / 叶绿素数量文字的黄绿色）**不是同一件事**：
##   第 34 轮的植物本体用的是 `PLANT_FOOD_COLOR`，第 50 轮业主要求改成**亮白色**。
##   两者都留在本文件里，是因为它们回答的都是"叶绿素这个资源长什么样"，
##   但一个是"资源 / 卡牌"的颜色、一个是"正在享用它的植物"的颜色，
##   将来业主若想让它们再次一致，改这两个常量即可。
const PLANT_FOOD_BODY_COLOR := Color(1.0, 1.0, 1.0)

## 普通植物（**缺省类型**）：只花阳光、受冷却限制、进普通卡槽
const ORDINARY := &"ordinary"
## 融合植物：只花阳光、受冷却限制、**不能被携带**（只能靠融合种出来）
const FUSIONAL := &"fusional"
## 奇兵植物：只花叶绿素、**不受冷却限制**、受每关使用次数限制、进奇兵卡槽
const SPECIAL := &"special"

## 全部类型（顺序 = 下拉框顺序 = 表格顺序）
const ALL: Array[StringName] = [ORDINARY, FUSIONAL, SPECIAL]

## `free_planting` 的"未声明"取值（见 `PlantData.free_planting`）
const FREE_PLANTING_AUTO := -1
const FREE_PLANTING_NO := 0
const FREE_PLANTING_YES := 1
## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串）
const FREE_PLANTING_HINT := "auto,no,yes"

## 旧写法（第 13~33 轮的 `card_plantable`）
##   第 34 轮起用**类型**表达"能不能被携带"，那个布尔量已经**删除**
##   （业主："请你安全地删除 `card_plantable` 这个变量，并加入一个可以用于指定
##   植物类型的变量来替代这个变量"）。`.tres` 里若还留着它，引擎会忽略它，
##   而"能不能被携带"完全由 `plant_type` 决定。

## 旧写法：`.tres` 里存类型序号（0 普通 / 1 融合 / 2 奇兵）。
## 只为不破坏可能已经写好的数据而保留；新数据请一律写字符串。
const LEGACY_INTS := {
	0: ORDINARY,
	1: FUSIONAL,
	2: SPECIAL,
}

## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串；顺序 = `ALL`）
const HINT := "ordinary,fusional,special"

## 英文记号（打印 / 调试用）
const TOKENS := {
	ORDINARY: "ordinary",
	FUSIONAL: "fusional",
	SPECIAL: "special",
}

## 玩家可见的类型名走国际化键（11.1：代码里不得出现自然语言字面串）
const NAME_KEYS := {
	ORDINARY: "ui.plant_type.ordinary",
	FUSIONAL: "ui.plant_type.fusional",
	SPECIAL: "ui.plant_type.special",
}

## **卡牌底色**（业主指定的那张表的"底色"一列）。
##
## ⚠ 普通植物用的就是目前卡牌的默认色（`ui/seed_pack.gd` 第 15 轮定的 `#50c6aa`），
##   因此"这次改动不会让任何既有卡牌换色"。
## ⚠ 奇兵植物用**叶绿素的黄绿色**（上方的 `PLANT_FOOD_COLOR`），
##   那是业主的原话："黄绿色（使用和叶绿素一样的黄绿色）"。
const CARD_COLORS := {
	ORDINARY: Color("#50c6aa"),
	FUSIONAL: Color("#d060e0"),
	SPECIAL: PLANT_FOOD_COLOR,
}


## 把"数据里写的值"归一成清单里的记号（字符串推荐 / 旧序号兼容 / 认不出 -> ORDINARY）
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if ALL.has(token) else ORDINARY
	if value is int or value is float:
		return LEGACY_INTS.get(int(value), ORDINARY)
	return ORDINARY


## 这个值是不是一个合法的类型（`--verify` 会查；数据写错时**不要**静默按普通植物处理）
static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return LEGACY_INTS.has(int(value))
	return false


## 英文记号（调试读数用；不要用于玩家界面）
static func describe(value) -> String:
	if not is_valid(value):
		return "invalid(%s)" % str(value)
	return String(normalize(value))


## 玩家可见的类型名走国际化键
static func name_key(value) -> String:
	return NAME_KEYS.get(normalize(value), "")


## **这个类型的卡牌底色**（业主表里的"底色"一列）。
static func card_color(value) -> Color:
	return CARD_COLORS.get(normalize(value), CARD_COLORS[ORDINARY])


## **能不能被玩家携带进卡槽**。
##
## 业主的表：普通植物"能且只能"进普通卡槽、奇兵植物"能且只能"进奇兵卡槽，
## 而**融合植物"不能被携带"**（但解锁之后可以用普通植物融合的方式种出来）。
## 因此判据就是"不是融合植物"，而"进哪一个卡槽"由 `slot_group()` 回答。
static func is_carriable(value) -> bool:
	return normalize(value) != FUSIONAL


## **这一株进哪一组卡槽**（= `plant_type` 本身）。
##
## 融合植物返回空记号：它不被携带，因此既不属于左边那一列、也不属于右边那一列
## （`ui/seed_pack.gd` 按这个分组过滤本关的 `available_plants`）。
static func slot_group(value) -> StringName:
	var token := normalize(value)
	return token if is_carriable(token) else &""


## **"可自由种植"的缺省值**（业主要求：*"如果这个变量没有被一株植物显式声明，
## 那么默认值为：奇兵植物为 true，非奇兵植物为 false。"*）
static func default_free_planting(value) -> bool:
	return normalize(value) == SPECIAL


## **"受冷却时间限制" / "受每关使用次数限制"的缺省原则**（表里那两列）。
##
## ⚠ 它们只是**说明性**的：实现上冷却读 `cooldown_cs`（0 = 不受限制）、
##   次数读 `use_limit_per_level`（负数 = 不受限制），因此业主完全可以
##   让一个普通植物也受次数限制（表里那几列的原话就是"设计原则，而不是技术限制"）。
static func defaults_to_cooldown_limited(value) -> bool:
	return normalize(value) != SPECIAL


static func defaults_to_use_limited(value) -> bool:
	return normalize(value) == SPECIAL
