extends RefCounted

## **玩家已解锁的"功能"的唯一清单**（第 58 轮新增）。
##
## ── 为什么需要它（业主第 58 轮的要求）──────────────────────────
##   业主要求：*"当一个新存档被创建时，玩家应当是除了豌豆射手之外，什么东西都没有解锁的：
##   所有植物（豌豆射手除外）都未解锁。铲子功能不解锁……割草机不解锁……叶绿素功能不解锁……
##   奇兵植物栏都不解锁……货币功能不解锁。图鉴功能不解锁。不解锁融合种植功能。"*
##
##   这些**不是植物**，因此不能塞进 `PlayerProfile.unlocked_plants`（那是"植物 id 名单"）。
##   它们是"玩法功能"，散落在七八个地方被读取：
##
##   | 功能 | 谁读它|
##   |---|---|
##   | 铲子 | `ui/shovel_button.gd` 的可见性 + `battle.gd` 的放置 |
##   | 割草机 | `gameplay/battle/mower_manager.gd` 的建不建 |
##   | 叶绿素 | `ui/plant_food_hud.gd` 的可见性 + 出怪发不发 |
##   | 奇兵植物栏| `ui/seed_pack.gd` 的第二列卡槽 |
##   | 货币 | `ui/level_select_panel.gd` 的金币 / 宝石显示 |
##   | 图鉴 | `ui/main_menu.gd` 的「图鉴」按钮 |
##   | 融合种植 | `gameplay/battle/planting.gd` + 图鉴的融合页签 |
##
##   如果每个读取点各自去问档案的某个布尔字段，那么"解锁了没有"这件事就有**七个出处**。
##   本文件把**七个记号**集中成一份清单，于是：
##   * 新增一个功能 = 在这里加一条（其余代码用 `ALL` 遍历时自动覆盖）；
##   * `--verify` 能逐条核对"关卡奖励里用到的记号都在清单里"；
##   * 界面与玩法都只认 `Unlocks.ALL` 里的记号，写错会在自检时报出来。
##
## ── 语义：**缺省 = 未解锁**（与植物相反！）────────────────────────
##   ⚠ 这是本文件与 `PlayerProfile` 里植物 / 增益解锁**故意相反**的一条：
##     植物的缺省是"空名单 = 全部已解锁"（第 44 轮的历史包袱，见那个文件），
##     而**功能**的缺省必须是"全部未解锁"—— 否则旧存档会在一夜之间丢掉铲子与割草机。
##   因此功能解锁用**显式名单**（`PlayerProfile.unlocked_features`），
##   名单里没有 = 未解锁，**没有"空 = 全部"这种特殊含义**。
##   旧存档迁移见 `PlayerProfile.from_dict()` 的 `migrate_legacy_unlocks()`。
##
## 实现约定：不使用 class_name，一律通过
##   const Unlocks = preload("res://core/unlocks.gd")
## 引用。

# ---------------------------------------------------------------------------
# 功能记号（**唯一出处**）
# ---------------------------------------------------------------------------

## **铲子**（业主第 58 轮：*"铲子功能不解锁（这里需要把铲子做成一个增益放到图鉴里去）"*）。
## 解锁它 = 图鉴里那条「铲子」增益可用 + 战斗中右下角出现铲子按钮。
const SHOVEL := &"shovel"

## **割草机 / 小推车**（业主：*"割草机不解锁（这里需要把割草机做成一个增益放到图鉴里去）"*）。
## 解锁它 = 本关建小推车 + 图鉴里那条「割草机」增益可用。
const MOWER := &"mower"

## **叶绿素系统**（业主：*"叶绿素功能不解锁（玩家拥有的叶绿素数量不显示，而且玩家即使
## 获得叶绿素也不能使用）"*）。
## 解锁它 = 叶绿素 HUD 可见 + 僵尸携带的叶绿素真的会发 + 奇兵植物可以种。
const PLANT_FOOD := &"plant_food"

## **奇兵植物栏**（业主：*"奇兵植物栏都不解锁（当玩家获得第一个奇兵植物时才解锁奇兵植物栏）"*）。
## 解锁它 = 选卡界面出现第二个页签、战斗中右侧多一列奇兵卡槽。
const SPECIAL_PLANTS := &"special_plants"

## **货币**（业主：*"货币功能不解锁"*，对应 `coins and gems`）。
## 解锁它 = 选关界面显示金币 / 宝石数量。
const CURRENCY := &"currency"

## **图鉴**（业主：*"图鉴功能不解锁"*）。
## 解锁它 = 主菜单左下角出现「图鉴」按钮、选关界面出现图鉴按钮。
const ALMANAC := &"almanac"

## **融合种植**（业主：*"不解锁融合种植功能"*）。
## 解锁它 = 种植时允许触发融合配方 + **图鉴里的融合页签可以被查看**。
## ⚠ 业主要求这两件事**由同一个开关**控制：*"通关 1-5 解锁寒冰射手，并解锁融合种植功能，
##   且图鉴里的融合页面自此可以被查看"* —— 因此本文件**不**再单列一个"融合页签"记号。
const FUSION := &"fusion"


## 全部功能记号（顺序 = 图鉴「增益」页里的展示顺序建议；`--verify` 遍历它）
const ALL: Array[StringName] = [
	SHOVEL,
	MOWER,
	PLANT_FOOD,
	SPECIAL_PLANTS,
	CURRENCY,
	ALMANAC,
	FUSION,
]


## 图鉴「增益」里，**哪个功能记号对应哪一条增益数据**。
##
## ⚠ 业主第 58 轮要求把铲子与割草机**做成增益放进图鉴**（见上面两个记号的说明）。
##   于是"功能解锁"与"增益解锁"必须指向**同一条 `data/almanac/*.tres`**，
##   否则会出现"铲子能用了但图鉴里那条还是灰的"这种自相矛盾。
##
## 键 = 功能记号；值 = `data/almanac/` 下那条增益的 **id**。
## ⚠ **id 不能与场景条目撞名**：`data/almanac/` 的 id 全局唯一（`AlmanacRegistry` 遇到重复
##   会**整条忽略**后加载的那份并记一条问题），因此：
##     · 铲子用 `shovel`（场景里没有同名条目）；
##     · 割草机用 `mower_perk` —— 而**不是** `lawn_mower`，因为 `lawn_mower`
##       已经是一条 `scene_mechanic`（介绍"草坪通道里那台小推车"），它与"割草机这个
##       可解锁功能"是**两件事**：前者是场地介绍，后者是玩法开关。
##     · 叶绿素用 `starting_plant_food`（那条增益本来就存在，语义正好是"开局带叶绿素"）。
## ⚠ 反查方向（"这条增益对应哪个功能"）由 `Unlocks.feature_of_perk()` 提供，
##   那是**唯一**的反查实现，别处不要自己遍历。
const FEATURE_PERK_IDS := {
	SHOVEL: &"shovel",
	MOWER: &"mower_perk",
	PLANT_FOOD: &"starting_plant_food",
}


## 这个值是不是一个合法的功能记号（`--verify` 用；认不出时返回 false，**不**静默兜底）
static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ALL.has(StringName(String(value).strip_edges().to_lower()))
	return false


## 把任意写法归一成合法记号（**认不出时退回缺省 = 未解锁**，因此返回空记号）。
##
## ⚠ 与 `PlantTypes.normalize()` 那一族"退回 ORDINARY"的写法**故意不同**：
##   功能记号认错时**必须**表现得像"没解锁"，绝不能猜成"已解锁"某个功能。
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ALL.has(token):
			return token
	return &""


## 某个功能记号对应的那条**图鉴增益 id**（没有对应关系时返回空记号）
static func perk_id_of(feature_value) -> StringName:
	if value_ok(feature_value):
		return FEATURE_PERK_IDS.get(normalize(feature_value), &"")
	return &""


## 某条**图鉴增益 id** 对应哪个功能记号（不是功能增益时返回空记号）。
##
## 这是 `FEATURE_PERK_IDS` 的**唯一**反查实现 —— 图鉴的置灰判据要靠它
## （"这条增益其实就是铲子功能，那它锁没锁就看铲子解锁了没"）。
static func feature_of_perk(perk_id) -> StringName:
	var id_text := String(perk_id).strip_edges()
	for feature_value in FEATURE_PERK_IDS.keys():
		if String(FEATURE_PERK_IDS[feature_value]) == id_text:
			return normalize(feature_value)
	return &""


## 玩家可见的功能名走国际化键（11.1：代码里不得出现自然语言字面串）。
## 没有对应译文的记号返回空串（界面自己决定兜底文案）。
const NAME_KEYS := {
	SHOVEL: "ui.unlock.shovel",
	MOWER: "ui.unlock.mower",
	PLANT_FOOD: "ui.unlock.plant_food",
	SPECIAL_PLANTS: "ui.unlock.special_plants",
	CURRENCY: "ui.unlock.currency",
	ALMANAC: "ui.unlock.almanac",
	FUSION: "ui.unlock.fusion",
}


static func name_key(feature_value) -> String:
	var token := normalize(feature_value)
	if token == &"":
		return ""
	return NAME_KEYS.get(token, "")


## 内部小工具（把 `normalize()` 的结果判成"是个真记号"）
static func value_ok(value) -> bool:
	return normalize(value) != &""


## 调试读数
static func describe() -> String:
	var names := PackedStringArray()
	for token in ALL:
		names.append(String(token))
	return "unlocks: " + ",".join(names)