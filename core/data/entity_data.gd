extends "res://core/data/almanac_brief_data.gd"

## **所有有生命值的实体的共同字段表**（植物 / 僵尸 / 防具都继承它）。
##
## ── 为什么要有这一层（第 13 轮新增）──────────────────────────
##   设计文档 3.1：植物、僵尸、每件防具都有独立生命值；3.3：三者都可以有
##   抗性 / 易伤 / 免疫。这些字段在三种实体上**含义与缺省值完全相同**，
##   因此放在基类里，不必在三个数据类里各写一遍。
##
##   注意：**数值型的缺省值不放在这里**，因为三种实体的典型值不同
##   （植物生命 300、僵尸本体 200、防具 300），所以 `health` 之类留在各自的子类里。
##
## ── 缺省值机制（第 13 轮）────────────────────────────────────
##   本类的 `@export` 缺省值就是"字段表的缺省值"：
##   `.tres` 里**只写需要覆写的字段**，没写的字段自动等于这里（子类）的缺省值。
##   例：绝大部分植物生命值都是 300，于是 `data/plants/wallnut.tres` 里写了
##   `health = 4000`，而 `peashooter.tres` 里根本不写 `health`。
##
##   ⚠ 第 70 轮：本类还从 `core/data/almanac_brief_data.gd` 继承
##     **图鉴「简介」页的展示字段**（`almanac_brief` / `almanac_features`）。
##
## 实现约定：不使用 class_name，一律通过
##   const EntityData = preload("res://core/data/entity_data.gd")
## 引用；子类用 `extends "res://core/data/entity_data.gd"`。

## `is_immune()` 要用同一个归一化，见那里的说明
const DamageTypes = preload("res://core/damage_types.gd")
## **标签**的唯一清单（第 44 轮）：预定义标签、去重、自定义标签的判定都在它里面
const Tags = preload("res://core/tags.gd")

# ---------------------------------------------------------------------------
# 身份
# ---------------------------------------------------------------------------

## 资源 ID（2.1：snake_case、仅小写字母、数字不得置于首位）
@export var id: StringName = &""
## 中文名走国际化键（11.1：代码里不得出现自然语言字面串）
@export var name_key: String = ""
## 设计备注：在检查器里直接显示，用于标注"哪些数值还没确认"
@export_multiline var design_note: String = ""

## ── **玩家看到的简介**（第 42 轮新增）────────────────────────
##
## 业主第 42 轮的规格：*"为此你需要为植物和僵尸都加入一个新的变量：简介，
## 字符串型，缺省值为「暂无简介」"*。
##
## 它出现在两个地方（都由界面层取译文）：
##   * **开场展示僵尸**时，鼠标悬停 / 单击某一只弹出的小框里的正文；
##   * **选卡界面**里选中/悬停某一张植物卡时的正文。
##
## ⚠ 与 `name_key` 同一套做法：**玩家可见的文字一律走国际化键**（11.1），
##   因此"一句简介"在这里拆成两个字段：
##     · `description_key` —— 指向 `translations/strings.csv` 的一条译文（**推荐**，
##       写新内容时用它，中英双语由 CSV 保证）；
##     · `description`     —— 直接写一句字面文本（**缺省值**就是业主指定的
##       「暂无简介」）。它是给"还没写译文的占位内容"用的：
##       写作时既可以把中文直接写在 `.tres` 里，也可以留空让下面那个读取入口兜底。
##
##   读取的唯一入口是 `resolved_description()`：**有键就走译文，否则用字面文本**，
##   两者都空才回落到 `DEFAULT_DESCRIPTION`。
@export var description: String = ""

## 简介的国际化键（推荐；空 = 用上面的字面文本）
@export var description_key: String = ""

## ── **图鉴里的背景故事**（第 53 轮新增）──────────────────────
##
## 图鉴详情页有四个页签：简介 / 详细 / 融合 / 故事（`ui/almanac_panel.gd`）。
##    * 「简介」用的就是上面的 `description` / `description_key`；
##    * 「详细」由图鉴**从数值字段自动生成**（生命值、攻击形态、伤害……），
##      不需要在这里再写一份；
##    * 「融合」由 `core/fusion.gd` 的配方自动生成；
##    * 「故事」是**纯文字**，因此这里按与简介完全相同的两个字段来表达。
##
## ⚠ 与简介的一处**有意不同**：本字段**没有**中文缺省文案。
##   简介的缺省是业主第 42 轮指定的「暂无简介」（一句中文，任何语言下都显示它）；
##   而故事只是图鉴里的一段可缺省内容，缺省时由界面层显示翻译键
##   `ui.almanac.story_empty`（中英各一份），因此数据层返回空串即可。
@export var story: String = ""

## 故事的国际化键（推荐；空 = 用上面的字面文本）
@export var story_key: String = ""

## 业主指定的缺省简介（`resolved_description()` 的最后兜底）。
##
## ⚠ 它是一个**字面中文**，就写在数据层里 —— 因为它是业主明确规定的缺省文案，
##   而不是界面上的一句话（界面那边读到的是本函数的结果，不再二次 `tr()`）。
##   这样"没写简介"的植物在任何语言下都显示同一句占位文案，
##   不会出现"中文界面显示中文、英文界面显示键名"这种半截状态。
const DEFAULT_DESCRIPTION := "暂无简介"


## **这一份数据最终要显示给玩家的简介**（**唯一**读取入口）。
##
## 优先级：`description_key` 的译文 -> `description` 字面文本 -> `DEFAULT_DESCRIPTION`。
## `tr()` 认不出的键会**原样返回键名**（引擎行为），因此这里额外判一次
## "译文是不是等于键名"，等于就说明这条键没写进 CSV，此时退回字面文本/缺省文案。
func resolved_description() -> String:
	if description_key != "":
		var translated := tr(description_key)
		if translated != description_key and translated != "":
			return translated
	if description != "":
		return description
	return DEFAULT_DESCRIPTION


## **这一份数据最终要显示给玩家的背景故事**（**唯一**读取入口；第 53 轮）。
##
## 优先级：`story_key` 的译文 -> `story` 字面文本 -> **空串**（没有故事）。
## 空串的兜底由界面层负责（图鉴显示 `ui.almanac.story_empty`）—— 与简介不同，
## 这里刻意**不给**中文缺省句，见 `story` 字段的说明。
func resolved_story() -> String:
	if story_key != "":
		var translated := tr(story_key)
		if translated != story_key and translated != "":
			return translated
	if story != "":
		return story
	return ""


# ---------------------------------------------------------------------------
# 标签（第 44 轮新增）
# ---------------------------------------------------------------------------
##
## 业主第 44 轮的规格（原文要点）：
##   * *"我希望为植物和僵尸都可以拥有一个新变量：标签。标签是一个不允许重复元素的
##     无序集合。标签本身没有任何特殊的游戏规则。没有被显式设置任何标签的植物或僵尸
##     默认为没有任何标签。"*
##   * 预定义标签见 `core/tags.gd`（"attacker" 等五个是**植物分工**标签，其余是
##     **种族 / 类属**标签）；*"也允许自定义标签（使用未被预定义的标签时只提出警告，
##     不阻碍游戏进行）"*。
##
## ⚠ 三条实现约定：
##   1. **不写 = 没有任何标签**（`@export` 的缺省值就是空数组，不需要额外的开关）；
##   2. **无序集合**：读取一律走 `tag_tokens()`（它去重并归一大小写），
##      不要直接读 `tags` 去比较 —— 否则 `["pea","Pea"]` 与 `["pea"]` 会被当成两份数据；
##   3. **不参与任何玩法规则**：本工程里没有任何逻辑读标签（业主明确："标签本身没有任何
##      特殊的游戏规则"）。它是给界面筛选、图鉴、关卡条件之类**将来**用的分类信息。

## 这一份数据的标签（元素是 `core/tags.gd` 里的预定义标签，或自定义标签）。
## 缺省空 = 没有标签。
@export var tags: Array[StringName] = []


## **归一之后的标签集合**（去重、大小写统一、按"预定义在前 + 自定义在后"排序）。
##
## 这是本工程读取标签的**唯一**入口。
func tag_tokens() -> Array[StringName]:
	return Tags.normalize(tags)


## 有没有某一枚标签（大小写不敏感）
func has_tag(value) -> bool:
	return tag_tokens().has(Tags.normalize_token(value))


## 这一份数据里用到的**自定义**（未预定义）标签 —— 业主允许，`--verify` 只警告
func unknown_tags() -> Array[StringName]:
	return Tags.unknown(tags)


# ---------------------------------------------------------------------------
# 防御属性（3.3）
# ---------------------------------------------------------------------------
##
## ── ⚠ 第 43 轮：**改名 + 新增一层乘算防御** ──────────────────
##   业主第 43 轮的规格把"抗性 / 易伤"拆成了**两套完全不同的东西**：
##
##   1. **减算防御（flat，改名前叫抗性 / 易伤）**：
##      旧字段 `resistances` / `vulnerabilities` 是"从每一击里**减去 / 加上**
##      一个固定值"，这一语义**保留不变**，只把名字安全更名成
##      `defenses`（原抗性）/ `weaknesses`（原易伤）——
##      业主："FIRST safely rename resistance->defense and vulnerability->weakness"。
##      `core/damage.gd` 里它们仍然按 `max(0, 原始 − 防御 + 脆弱)` 的**加减**用。
##
##   2. **乘算抗性 / 易伤（multiplier，第 43 轮新引入）**：
##      `resistance_multipliers`（抗性 = **减免每一击的百分比**，缺省 0.0）
##      与 `vulnerability_multipliers`（易伤 = **提高每一击的百分比**，缺省 0.0）。
##      它们**乘**在减算之后的结果上，见 `core/damage.gd` 的公式。
##
##   ⚠ 同一伤害类型上**只有一档**乘算抗性 / 易伤生效（"多个来源只取最高的那一个"）
##     —— 因为每种类型在字典里只有一个值，这是该存储形式的天然性质，
##     不需要额外的取最大值逻辑。见 `core/damage.gd` 的说明。
##
##   ⚠ 字段名**故意不叫** `resistances` / `vulnerabilities`：那两个名字刚刚退休
##     （见 `RETIRED_FIELD_NAMES`），复用它们会让"旧数据里残留的减算字典"
##     与"新的乘算字典"长得一模一样，静默地把减算值当成乘算值用。

## **减算防御**（原名"抗性"）：伤害类型 -> 从每一击里**减去**的值。缺省 0 = 不减。
## 与 `weaknesses` 是两个独立属性（第 13 轮明确），两者可以同时存在、互相抵消。
@export var defenses: Dictionary = {}

## **减算脆弱**（原名"易伤"）：伤害类型 -> 加到每一击上的值。缺省 0 = 不加。
## 过去"负数的抗性等价于正数的易伤"的写法**已作废**（第 13 轮）。
@export var weaknesses: Dictionary = {}

## **乘算抗性**（第 43 轮）：伤害类型 -> **减免比例**（0.5 = 受到半额伤害）。
##
##   缺省 **0.0** = 不减免。取值应当落在 0.0 ~ 1.0（1.0 = 完全免疫该类型）。
##   ⚠ 它是**乘**在减算结果上的，不是"减去一个值"，见 `core/damage.gd`。
@export var resistance_multipliers: Dictionary = {}

## **乘算易伤**（第 43 轮）：伤害类型 -> **提高比例**（0.5 = 受到 150% 伤害）。
##
##   缺省 **0.0** = 不提高。报纸防具对穿刺写 0.5（+50%）、对火焰写 1.0（+100%）。
@export var vulnerability_multipliers: Dictionary = {}

## **免疫**：完全防止受到这些类型的伤害（3.3：该类型的伤害直接变成 0）
@export var immunities: Array[StringName] = []


# ---------------------------------------------------------------------------
# 查询（伤害结算用，见 core/damage.gd）
# ---------------------------------------------------------------------------

## 减算防御值（原名 `resistance_for`）
func defense_for(damage_type: StringName) -> int:
	return int(defenses.get(damage_type, 0))


## 减算脆弱值（原名 `vulnerability_for`）
func weakness_for(damage_type: StringName) -> int:
	return int(weaknesses.get(damage_type, 0))


## **乘算抗性**（第 43 轮）：0.0 = 不减免；1.0 = 完全免伤。
func resistance_multiplier_for(damage_type: StringName) -> float:
	return float(resistance_multipliers.get(damage_type, 0.0))


## **乘算易伤**（第 43 轮）：0.0 = 不提高；0.5 = 受到 150% 伤害。
func vulnerability_multiplier_for(damage_type: StringName) -> float:
	return float(vulnerability_multipliers.get(damage_type, 0.0))


func is_immune(damage_type: StringName) -> bool:
	# ⚠ 与 `core/damage.gd` 用**同一个归一化**（第 20 轮）：
	#   否则"数据里写 typeless、调用方传空 StringName"这种不一致会让
	#   免疫**看起来没生效**（`immunities.has()` 是精确匹配）。
	#   归一化对已登记的类型是恒等操作，因此不会改变既有行为。
	return immunities.has(DamageTypes.normalize(damage_type))


# ---------------------------------------------------------------------------
# 第 70 轮新需求 2 / 3：图鉴「简介」页的**属性条目**与**特性**
# ---------------------------------------------------------------------------
#
# ⚠ **这两个字段不在本文件里** —— 它们定义在 `core/data/almanac_brief_data.gd`
#   （图鉴展示内容的**唯一定义处**），本类继承它。
#   为什么那样放：植物 / 僵尸走 `entity_data.gd`，而**场景 / 增益**走
#   `almanac_entry.gd` —— 两个类**没有共同的祖先**，但第 70 轮的新需求
#   （业主：*"不论植物、僵尸、场景……"*）要求**三类都有**这两个字段。
#   放进共同基类 ⇒ 只写一遍，改一处就够。
#
# ── 第 70 轮为什么改成「一个字典」──────────────────────────────
#   第 69 轮的属性条目是一个**独立的 Resource 类**（`core/data/almanac_attribute.gd`），
#   于是每写一条属性，`.tres` 里要动**三个地方**：
#     ① `[ext_resource]` 指向那个脚本；
#     ② `[sub_resource]` 写一条 `{title, content}`；
#     ③ `[resource]` 里写 `almanac_attributes = Array[Resource]([SubResource(...)])`，
#        假属性还要**再加一个** `fake_attributes = {...}` 字典。
#   对 project owner（设计者）来说这非常不友好 —— 改一条属性要改三个地方。
#   第 70 轮起**全部合并进一个字典** `almanac_brief`（见基类里的完整说明）：
#   写一条属性只要**一行**，**没有 ext_resource、没有 sub_resource**。

