extends RefCounted

## 伤害类型的**唯一清单**（第 17 轮按 Project Owner 的正式清单重写）。
##
## ⚠⚠ **除非 Project Owner 明确要求或批准，否则不要更改或增删这个列表。**
##     这条原则由业主指定，已写入设计文档（见 3.2 与 17.x）。
##     所有引用伤害类型的地方都从这里取常量 —— 代码里**不得**出现伤害类型的字面串。
##
## ── 与"攻击形态"的关系（第 13 轮确立，不变）────────────────
##   伤害类型 = "**造成的是哪种**伤害"（D&D 那种分类），本文件管这个。
##   平射 / 投掷 / 近战 / 范围 = "**伤害是怎么送出去的**"（攻击形态），
##   见 `core/attack_form.gd`。两者互相独立、可以任意组合。
##   例：豌豆射手打出的是"**由平射方式造成的**、**钝击类型**的伤害"。
##
## ── 契约（业主指定，实现必须遵守）──────────────────────────
##   1. **伤害本身不造成、也不解除任何状态**（第 17 轮确立）。
##      是否造成状态由**效应本身**定义：一次攻击、一颗子弹、一场爆炸……
##      唯一看起来像例外的"受到火焰伤害时解除寒冷/冻结"，实际上是
##      **由状态自己定义**的（见 `core/entity_condition.gd`），不是火焰伤害的规则。
##   2. **未指定伤害类型的伤害 = 无类型（`TYPELESS`）**。
##      读取伤害类型的代码必须把空值当作 `TYPELESS`，见 `normalize()`。
##   3. 每个类型有两套颜色常量（**亮色 bright / 暗色 dark**），
##      当前全部暂定为纯白 / 纯黑，业主会自行按类型逐一修改。
##      **改颜色只改本文件，不要改别处。**
##
## ── 命名 ────────────────────────────────────────────────────
##   中文名走国际化键（11.1），键的规则与工程其它地方一致：
##   `name.damage_type.<token>`。译文在 `translations/strings.csv`。
##
## ── 存储形式 ────────────────────────────────────────────────
##   数据文件（`.tres`）里存的是 **StringName**（如 `&"bludgeoning"`），
##   不存序号。这样增删类型不会因为"序号变了"而让旧数据静默指错类型。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

# ---------------------------------------------------------------------------
# 伤害类型（**按英文名的字母顺序排列**，业主指定）
# ---------------------------------------------------------------------------

const BLUDGEONING := &"bludgeoning"   ## 钝击
const COLD := &"cold"                 ## 冰霜
const CORROSION := &"corrosion"       ## 腐蚀
const EXPLOSION := &"explosion"       ## 爆炸
const FIRE := &"fire"                 ## 火焰
const FORCE := &"force"               ## 力场
const LIGHTNING := &"lightning"       ## 闪电
const NECROTIC := &"necrotic"         ## 暗蚀
const PUNCTURING := &"puncturing"     ## 穿刺
const POISON := &"poison"             ## 毒素
const PSYCHIC := &"psychic"           ## 心灵
const RADIANT := &"radiant"           ## 光耀
const SONIC := &"sonic"               ## 音波
const TYPELESS := &"typeless"         ## 无类型

## 全部已知类型（校验 / 遍历 / 调试显示用）。**顺序 = 字母顺序**。
const ALL: Array[StringName] = [
	BLUDGEONING,
	COLD,
	CORROSION,
	EXPLOSION,
	FIRE,
	FORCE,
	LIGHTNING,
	NECROTIC,
	PUNCTURING,
	POISON,
	PSYCHIC,
	RADIANT,
	SONIC,
	TYPELESS,
]

## 英文记号（打印、日志、`.tres` 里用；**不要**拿去显示给玩家）
## 之所以与常量值相同也要单列一张表：将来若要"常量名与存储值不同"时不必改调用方，
## 而且 `ALL` 的遍历顺序与显示顺序需要分开控制。
const TOKENS := {
	BLUDGEONING: "bludgeoning",
	COLD: "cold",
	CORROSION: "corrosion",
	EXPLOSION: "explosion",
	FIRE: "fire",
	FORCE: "force",
	LIGHTNING: "lightning",
	NECROTIC: "necrotic",
	PUNCTURING: "puncturing",
	POISON: "poison",
	PSYCHIC: "psychic",
	RADIANT: "radiant",
	SONIC: "sonic",
	TYPELESS: "typeless",
}

## 玩家可见的名字走国际化键（11.1）。键形如 `name.damage_type.fire`。
const NAME_KEYS := {
	BLUDGEONING: "name.damage_type.bludgeoning",
	COLD: "name.damage_type.cold",
	CORROSION: "name.damage_type.corrosion",
	EXPLOSION: "name.damage_type.explosion",
	FIRE: "name.damage_type.fire",
	FORCE: "name.damage_type.force",
	LIGHTNING: "name.damage_type.lightning",
	NECROTIC: "name.damage_type.necrotic",
	PUNCTURING: "name.damage_type.puncturing",
	POISON: "name.damage_type.poison",
	PSYCHIC: "name.damage_type.psychic",
	RADIANT: "name.damage_type.radiant",
	SONIC: "name.damage_type.sonic",
	TYPELESS: "name.damage_type.typeless",
}


# ---------------------------------------------------------------------------
# 颜色常量：亮色 / 暗色（第 17 轮新增）
# ---------------------------------------------------------------------------
##
## ⚠ **目前全部暂定为纯白 / 纯黑**，业主会自行按类型逐个修改。
##   改这里就是改全局 —— 伤害数字、将来的特效与 UI 都读这两张表。
##
## ── 两个颜色各自拿来做什么（当前与预期的用途）────────────────
##   - **亮色 bright**：**伤害数字**的颜色（第 17 轮，业主指定
##     "颜色由伤害类型来控制，使用该伤害类型对应的浅色"）。
##     将来的伤害特效（火花、冰雾…）也应当以它为主色。
##   - **暗色 dark**：留给"需要比亮色更沉"的场合——例如伤害数字的
##     投影/衬底、血条上的分段颜色、状态图标底色。目前还没有使用者，
##     业主下一轮给具体色值后即可直接用上（先定义好，避免到时再翻代码）。
##
## ── 为什么用 `Color` 而不是裸十六进制字符串 ──────────────────
##   引擎的绘制 API 全部收 `Color`。`Color("#ffffff")` 支持十六进制字面量，
##   所以业主在文档/注释里看到的就是 `#rrggbb`，改起来与写十六进制一样方便，
##   又不必在每个使用点做一次解析。
const BRIGHT_DEFAULT := Color("#ffffff")
const DARK_DEFAULT := Color("#000000")
const PHYSICAL_BRIGHT_DEFAULT := Color("#d0d0d0")  ## 物理伤害的默认亮色（钝击/穿刺）
const PHYSICAL_DARK_DEFAULT := Color("#8C8C8C")    ## 物理伤害的默认暗色（钝击/穿刺）

const BRIGHT_COLORS := {
	BLUDGEONING: PHYSICAL_BRIGHT_DEFAULT,
	COLD: Color("#77bbff"),
	CORROSION: Color("#55d44d"),
	EXPLOSION: Color("#f05030"),
	FIRE: Color("#ffa040ff"),
	FORCE: Color("#d03850"),
	LIGHTNING: Color("#a0f8c0"),
	NECROTIC: Color("#a87080"),
	PUNCTURING: PHYSICAL_BRIGHT_DEFAULT,
	POISON: Color("#a050d0"),
	PSYCHIC: Color("#f8c0e0"),
	RADIANT: Color("#fff030"),
	SONIC: Color("#88f8ff"),
	TYPELESS: BRIGHT_DEFAULT,
}

const DARK_COLORS := {
	BLUDGEONING: PHYSICAL_DARK_DEFAULT,
	COLD: DARK_DEFAULT,
	CORROSION: DARK_DEFAULT,
	EXPLOSION: DARK_DEFAULT,
	FIRE: DARK_DEFAULT,
	FORCE: DARK_DEFAULT,
	LIGHTNING: DARK_DEFAULT,
	NECROTIC: DARK_DEFAULT,
	PUNCTURING: PHYSICAL_DARK_DEFAULT,
	POISON: DARK_DEFAULT,
	PSYCHIC: DARK_DEFAULT,
	RADIANT: DARK_DEFAULT,
	SONIC: DARK_DEFAULT,
	TYPELESS: DARK_DEFAULT,
}


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 该类型是否在清单里。数据文件写错字时应当能被发现（自测会查）。
static func is_known(damage_type: StringName) -> bool:
	return ALL.has(damage_type)


## **把"未定义"归一成无类型**（业主指定：未定义伤害类型的伤害 = 无类型伤害）。
##
## 所有读取伤害类型的地方都应当先过这个函数，而不是用 `if damage_type == &""`：
## 这样"空值"与"拼错的类型名"都会被归到无类型，不会静默变成"没有类型概念"的伤害。
static func normalize(damage_type: StringName) -> StringName:
	if damage_type == &"" or not is_known(damage_type):
		return TYPELESS
	return damage_type


## 该类型的**亮色**（伤害数字的颜色）。未知类型退回无类型的亮色。
static func bright_color(damage_type: StringName) -> Color:
	return BRIGHT_COLORS.get(normalize(damage_type), BRIGHT_DEFAULT)


## 该类型的**暗色**。未知类型退回无类型的暗色。
static func dark_color(damage_type: StringName) -> Color:
	return DARK_COLORS.get(normalize(damage_type), DARK_DEFAULT)


## 玩家可见的名字的国际化键
static func name_key(damage_type: StringName) -> String:
	return NAME_KEYS.get(normalize(damage_type), NAME_KEYS[TYPELESS])


## 调试显示用（英文记号），不要用于玩家界面
static func describe(damage_type: StringName) -> String:
	return String(TOKENS.get(normalize(damage_type), TOKENS[TYPELESS]))
