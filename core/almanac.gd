extends RefCounted

## **图鉴的读取模型：四个大类 / 小类标签页 / 详情页内容**（第 53 轮新增）。
##
## ── 它在整个图鉴里的位置 ────────────────────────────────────
##   ```
##   data/plants, data/zombies ---> core/content_registry.gd --┐
##   data/content_order.tres     ---> （显示顺序）             ├--> core/almanac.gd --> ui/almanac_panel.gd
##   data/almanac/*.tres           ---> core/almanac_registry.gd --┘        （只画，不算）
##   data/fusion_recipes/*.tres  ---> core/fusion.gd ----------┘
##   ```
##   界面**不直接**读数据资源、也不自己算"谁属于哪个页签"：所有"图鉴里有什么、
##   按什么顺序、详情页显示什么"都在本文件里回答一次。
##
## ── 大类 / 小类（业主第 53 轮的规格）────────────────────────
##   | 大类 | 小类标签页 |
##   |---|---|
##   | 植物 | 常规植物 / 融合植物 / 奇兵植物（= `PlantTypes` 的三类） |
##   | 僵尸 | 常规僵尸 / BOSS（= `ZombieData.is_boss`） |
##   | 场景 | 场景环境 / 场景机制（= `AlmanacEntry.kind`） |
##   | 增益 | 已解锁的增益（直接一个列表，没有小类） |
##
##   ⚠ 植物 / 僵尸的顺序**不在这里**：它来自 `data/content_order.tres`
##     （第 44 轮定下的唯一显示顺序，`ContentRegistry.plants()` 已经排好）。
##
## ── 详情页的四个页签由"条目种类"决定 ────────────────────────
##   * 植物 / 僵尸：简介 / 详细 / 融合 / 故事（业主指定的顺序）；
##   * 场景：简介 / 详细 / 故事（没有融合配方）；
##   * 增益：简介 / 详细（没有融合、没有故事；左栏另有启用开关）。
##
## ── 为什么返回"已翻译的字符串"────────────────────────────────
##   本文件是**静态函数**，而 GDScript 的静态函数里不能调 `tr()`（第 44 轮的教训）。
##   因此这里统一走 `TranslationServer.translate()`（`core/tags.gd` 的
##   `display_name()` 已经这么做）。界面拿到的就是可以直接画的字符串。
##
##   代价：**换语言之后必须重建图鉴界面**（它显示的是取译文那一刻的结果）。
##   图鉴只在主菜单里打开，而语言切换会关闭/重建菜单侧的面板（见
##   `scenes/main.gd` 的 `_refresh_after_language_change()`），因此不会出现
##   "图鉴停在旧语言"。
##
## 实现约定：不使用 class_name，一律通过
##   const Almanac = preload("res://core/almanac.gd")
## 引用。

const ContentRegistry = preload("res://core/content_registry.gd")
const AlmanacRegistry = preload("res://core/almanac_registry.gd")
const AlmanacEntry = preload("res://core/data/almanac_entry.gd")
const EntityData = preload("res://core/data/entity_data.gd")
const Fusion = preload("res://core/fusion.gd")
const PlantTypes = preload("res://core/plant_types.gd")
const Tags = preload("res://core/tags.gd")
const Cooldowns = preload("res://core/cooldowns.gd")
const TimeFormat = preload("res://core/time_format.gd")
const AttackForm = preload("res://core/attack_form.gd")
const EntitySize = preload("res://core/entity_size.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const GameConstants = preload("res://core/game_constants.gd")
## **玩法功能记号**（第 58 轮：图鉴的「铲子 / 割草机 / 叶绿素」三条增益与功能同锁）
const Unlocks = preload("res://core/unlocks.gd")

# ---------------------------------------------------------------------------
# 大类（= 总览页的四个大按钮）
# ---------------------------------------------------------------------------

const CATEGORY_PLANTS := &"plants"
const CATEGORY_ZOMBIES := &"zombies"
const CATEGORY_SCENES := &"scenes"
const CATEGORY_PERKS := &"perks"

## 全部大类（顺序 = 总览页 2×2 卡片的顺序）
const CATEGORIES: Array[StringName] = [
	CATEGORY_PLANTS, CATEGORY_ZOMBIES, CATEGORY_SCENES, CATEGORY_PERKS,
]

# ---------------------------------------------------------------------------
# 条目种类（比大类细一层；决定详情页显示什么）
# ---------------------------------------------------------------------------

const KIND_PLANT := &"plant"
const KIND_ZOMBIE := &"zombie"
const KIND_SCENE_ENVIRONMENT := AlmanacEntry.KIND_SCENE_ENVIRONMENT
const KIND_SCENE_MECHANIC := AlmanacEntry.KIND_SCENE_MECHANIC
const KIND_PERK := AlmanacEntry.KIND_PERK

# ---------------------------------------------------------------------------
# 小类标签页记号
# ---------------------------------------------------------------------------

## 植物：与 `PlantTypes` 的三个类型**同名**（`ordinary` / `fusional` / `special`）
const TAB_PLANT_ORDINARY := &"ordinary"
const TAB_PLANT_FUSIONAL := &"fusional"
const TAB_PLANT_SPECIAL := &"special"
## 僵尸：常规 / BOSS
const TAB_ZOMBIE_REGULAR := &"regular"
const TAB_ZOMBIE_BOSS := &"boss"
## 场景：环境 / 机制
const TAB_SCENE_ENVIRONMENT := &"environment"
const TAB_SCENE_MECHANIC := &"mechanic"
## 增益：只有一个列表
const TAB_PERK_ALL := &"all"

# ---------------------------------------------------------------------------
# 详情页页签记号
# ---------------------------------------------------------------------------

const DETAIL_BRIEF := &"brief"
const DETAIL_DETAIL := &"detail"
const DETAIL_FUSION := &"fusion"
const DETAIL_STORY := &"story"

## 增补：某些条目没有故事 / 融合时说的一句话（界面的兜底文案键）
const TEXT_MISSING_KEY := "ui.almanac.text_missing"
const STORY_EMPTY_KEY := "ui.almanac.story_empty"
const FUSION_EMPTY_KEY := "ui.almanac.fusion_empty"

## ── 「详细」页签数值表的标签键（**唯一出处**）──────────────
## 这些是拼给玩家的标签（"生命值" / "冷却时间"……）。它们不经过 `tr("字面量")`，
## 因此 `--verify` 的代码扫描抓不到，由 `_check_almanac()` 逐条核对本清单。
const LABEL_TYPE := "ui.almanac.detail.type"
const LABEL_TAGS := "ui.almanac.detail.tags"
const LABEL_HEALTH := "ui.almanac.detail.health"
const LABEL_SUN_COST := "ui.almanac.detail.sun_cost"
const LABEL_PLANT_FOOD_COST := "ui.almanac.detail.plant_food_cost"
const LABEL_COOLDOWN := "ui.almanac.detail.cooldown"
const LABEL_USE_LIMIT := "ui.almanac.detail.use_limit"
const LABEL_ATTACK_FORM := "ui.almanac.detail.attack_form"
const LABEL_DAMAGE := "ui.almanac.detail.damage"
const LABEL_ATTACK_INTERVAL := "ui.almanac.detail.attack_interval"
const LABEL_SIZE := "ui.almanac.detail.size"
const LABEL_SPEED := "ui.almanac.detail.speed"
const LABEL_EAT_DAMAGE := "ui.almanac.detail.eat_damage"
const LABEL_EAT_INTERVAL := "ui.almanac.detail.eat_interval"
const LABEL_ARMOR := "ui.almanac.detail.armor"
const LABEL_NONE := "ui.almanac.detail.none"
const LABEL_SECONDS := "ui.almanac.detail.seconds"
const LABEL_CELLS_PER_SECOND := "ui.almanac.detail.cells_per_second"
const LABEL_DAMAGE_VALUE := "ui.almanac.detail.damage_value"
## 第 69 轮新需求 3：**属性条目**自己那几个键（产阳光 / 防御 / 抗性 / 免疫）。
const LABEL_SUN_PRODUCE := "ui.almanac.attr.sun_produce"
const LABEL_SUN_PRODUCE_INTERVAL := "ui.almanac.attr.sun_produce_interval"
const LABEL_DEFENSES := "ui.almanac.attr.defenses"
const LABEL_RESISTANCE := "ui.almanac.attr.resistance"
const LABEL_IMMUNITIES := "ui.almanac.attr.immunities"

## 上面全部标签键的清单（`--verify` 用它逐条核对）
const DETAIL_LABEL_KEYS: Array[String] = [
	LABEL_TYPE, LABEL_TAGS, LABEL_HEALTH, LABEL_SUN_COST, LABEL_PLANT_FOOD_COST,
	LABEL_COOLDOWN, LABEL_USE_LIMIT, LABEL_ATTACK_FORM, LABEL_DAMAGE,
	LABEL_ATTACK_INTERVAL, LABEL_SIZE, LABEL_SPEED, LABEL_EAT_DAMAGE,
	LABEL_EAT_INTERVAL, LABEL_ARMOR, LABEL_NONE, LABEL_SECONDS,
	LABEL_CELLS_PER_SECOND, LABEL_DAMAGE_VALUE,
]


# ---------------------------------------------------------------------------
# 第 69 轮新需求 3 / 4：「简介」页的**属性条目**
# ---------------------------------------------------------------------------
#
# ── 业主拍板的结构 ────────────────────────────────────────────
#   每一条属性条目 = **标题（必选）** + **内容（可选）**。
#   * 标题：① 引用一个**属性**（标题自动从翻译文件取），
#           ② **自定义标题**（`key:` + 翻译键，**不是写死在代码里**）；
#   * 内容：留空 = **自动读实际属性值**；写了 = 一个**翻译键**
#           （译文可带 `%s`，实参数值自动带进去）。
#   * 简介页 = **描述文字 + 其下的属性条目列表**（"详细"页那套数值表不变）。
#
# ── 缺省值按**类型标签**走 ────────────────────────────────────
#   业主：*"对于不同类型的植物，缺省展示的属性条目是对于这个植物来说
#   『最重要的』那些属性。例如，攻击型植物展示攻击力等，防御型植物展示生命值
#   和防御、抗性等"*
#   ⇒ 一张 **类型标签 -> 缺省属性清单** 的表（就在这里）。
#   ⚠ **类型标签清单直接用 `core/tags.gd` 的 `ROLE_TAGS`**（业主点名的五个），
#     不另写一份（否则"哪些是类型标签"就有了两个出处）。

## **自定义标题**的前缀：`key:ui.almanac.attr.my_cool` = 直接用这个翻译键。
const ATTR_KEY_PREFIX := "key:"
## **假属性**的前缀：`fake_xxx`（第 69 轮新需求 4）。
const ATTR_FAKE_PREFIX := "fake_"
## **假属性**的标题键前缀（`fake_xxx` -> `ui.almanac.attr.fake_xxx`，**保留前缀**）。
const ATTR_FAKE_TITLE_PREFIX := "ui.almanac.attr."

## **属性名 -> 标题翻译键**（预定义的那些）。
const ATTR_TITLE_KEYS := {
	"type": LABEL_TYPE,
	"tags": LABEL_TAGS,
	"health": LABEL_HEALTH,
	"sun_cost": LABEL_SUN_COST,
	"plant_food_cost": LABEL_PLANT_FOOD_COST,
	"cooldown": LABEL_COOLDOWN,
	"use_limit": LABEL_USE_LIMIT,
	"attack_form": LABEL_ATTACK_FORM,
	"damage": LABEL_DAMAGE,
	"attack_interval": LABEL_ATTACK_INTERVAL,
	"size": LABEL_SIZE,
	"sun_produce": LABEL_SUN_PRODUCE,
	"sun_produce_interval": LABEL_SUN_PRODUCE_INTERVAL,
	"defenses": LABEL_DEFENSES,
	"resistance": LABEL_RESISTANCE,
	"immunities": LABEL_IMMUNITIES,
}

## **类型标签 -> 缺省展示的属性清单**（业主：按"最重要的那些属性"选）。
##
## ⚠ **多类型标签**（如 `torchwood` = defender + supporter）——
##   按 `Tags.ROLE_TAGS` 的顺序**依次合并**，重复的只留第一个。
const ATTR_DEFAULTS_BY_ROLE := {
	Tags.ATTACKER: ["damage", "attack_interval", "attack_form"],
	Tags.PRODUCER: ["sun_produce", "sun_produce_interval", "health"],
	Tags.DEFENDER: ["health", "defenses", "resistance"],
	Tags.SUPPORTER: ["attack_form", "health"],
	Tags.TRAP: ["attack_form", "health"],
}

## **没有分工标签**时的**通用缺省**（业主第 69 轮拍板：cherrybomb / doomshroom
## 用这一份，**不改业主的数据**）。
const ATTR_DEFAULTS_GENERIC := ["health", "attack_form", "sun_cost"]



# ---------------------------------------------------------------------------
# 大类
# ---------------------------------------------------------------------------

## 大类名的国际化键
static func category_name_key(category_value) -> String:
	match _category(category_value):
		CATEGORY_PLANTS:
			return "ui.almanac.category.plants"
		CATEGORY_ZOMBIES:
			return "ui.almanac.category.zombies"
		CATEGORY_SCENES:
			return "ui.almanac.category.scenes"
		CATEGORY_PERKS:
			return "ui.almanac.category.perks"
	return "ui.almanac.category.plants"


## 大类在总览页上的**主题色**（卡片外框）。与 `ui/main_menu.gd` 的四块色系同一套
## 思路：植物绿、僵尸蓝灰、场景青、增益金 —— 四色互相拉得开。
static func category_color(category_value) -> Color:
	match _category(category_value):
		CATEGORY_PLANTS:
			return Color(0.24, 0.55, 0.26)
		CATEGORY_ZOMBIES:
			return Color(0.33, 0.40, 0.52)
		CATEGORY_SCENES:
			return Color(0.20, 0.48, 0.46)
		CATEGORY_PERKS:
			return Color(0.72, 0.50, 0.14)
	return Color(0.4, 0.4, 0.4)


## 大类的图标（总览页卡片上的占位图形）：`{color, shape, size}`
static func category_icon(category_value) -> Dictionary:
	match _category(category_value):
		CATEGORY_PLANTS:
			return {"color": Color(0.36, 0.86, 0.36), "shape": &"circle",
				"size": Vector2(30, 30)}
		CATEGORY_ZOMBIES:
			return {"color": Color(0.72, 0.30, 0.28), "shape": &"rect",
				"size": Vector2(20, 38)}
		CATEGORY_SCENES:
			return {"color": Color(0.55, 0.78, 0.42), "shape": &"rect",
				"size": Vector2(34, 24)}
		CATEGORY_PERKS:
			return {"color": Color(1.0, 0.86, 0.34), "shape": &"star",
				"size": Vector2(28, 28)}
	return {"color": Color.WHITE, "shape": &"rect", "size": Vector2(24, 24)}


## 总览页四个卡片：`[{id, name, count}]`（count = 这个大类的条目总数）
static func categories() -> Array:
	var result: Array = []
	for category in CATEGORIES:
		result.append({
			"id": category,
			"name": _t(category_name_key(category)),
			"count": category_total(category),
		})
	return result


## 某个大类的条目总数（总览页显示"共 N 个条目"）
static func category_total(category_value) -> int:
	var total := 0
	for tab in tabs(category_value):
		total += int(tab["entries"].size())
	return total


# ---------------------------------------------------------------------------
# 小类标签页
# ---------------------------------------------------------------------------

## 某个大类的全部标签页：`[{id, name, entries}]`。
##
## `entries` 是**原始数据资源**（PlantData / ZombieData / AlmanacEntry），
## 顺序就是图鉴里的显示顺序。界面要显示什么请走 `entry_*()` 那几个函数，
## 不要自己去读资源字段（否则"图鉴的规矩"会散到界面里）。
static func tabs(category_value) -> Array:
	match _category(category_value):
		CATEGORY_PLANTS:
			return _plant_tabs()
		CATEGORY_ZOMBIES:
			return _zombie_tabs()
		CATEGORY_SCENES:
			return _scene_tabs()
		CATEGORY_PERKS:
			return _perk_tabs()
	return []


static func _plant_tabs() -> Array:
	var ordinary: Array = []
	var fusional: Array = []
	var special: Array = []
	for plant in ContentRegistry.plants():
		match PlantTypes.normalize(plant.plant_type):
			PlantTypes.FUSIONAL:
				fusional.append(plant)
			PlantTypes.SPECIAL:
				special.append(plant)
			_:
				ordinary.append(plant)
	return [
		_tab(TAB_PLANT_ORDINARY, "ui.almanac.tab.plants.ordinary", ordinary),
		_tab(TAB_PLANT_FUSIONAL, "ui.almanac.tab.plants.fusional", fusional),
		_tab(TAB_PLANT_SPECIAL, "ui.almanac.tab.plants.special", special),
	]


static func _zombie_tabs() -> Array:
	var regular: Array = []
	var bosses: Array = []
	for zombie in ContentRegistry.zombies():
		if bool(zombie.is_boss):
			bosses.append(zombie)
		else:
			regular.append(zombie)
	return [
		_tab(TAB_ZOMBIE_REGULAR, "ui.almanac.tab.zombies.regular", regular),
		_tab(TAB_ZOMBIE_BOSS, "ui.almanac.tab.zombies.boss", bosses),
	]


static func _scene_tabs() -> Array:
	return [
		_tab(TAB_SCENE_ENVIRONMENT, "ui.almanac.tab.scenes.environment",
			AlmanacRegistry.entries_of(KIND_SCENE_ENVIRONMENT)),
		_tab(TAB_SCENE_MECHANIC, "ui.almanac.tab.scenes.mechanic",
			AlmanacRegistry.entries_of(KIND_SCENE_MECHANIC)),
	]


static func _perk_tabs() -> Array:
	return [
		_tab(TAB_PERK_ALL, "ui.almanac.tab.perks.all",
			AlmanacRegistry.entries_of(KIND_PERK)),
	]


static func _tab(id_value: StringName, name_key: String, entries: Array) -> Dictionary:
	return {"id": id_value, "name_key": name_key, "name": _t(name_key), "entries": entries}


## 某个大类里在指定页签上的条目（顺序 = 显示顺序；未知页签返回空数组）
static func entries_of_tab(category_value, tab_id) -> Array:
	for tab in tabs(category_value):
		if tab["id"] == tab_id:
			return tab["entries"]
	return []


## 某个大类默认停在哪一页：**第一个有条目的页签**（全空时停在第一页）
static func default_tab_id(category_value) -> StringName:
	var all_tabs := tabs(category_value)
	for tab in all_tabs:
		if not (tab["entries"] as Array).is_empty():
			return StringName(tab["id"])
	if all_tabs.is_empty():
		return &""
	return StringName(all_tabs[0]["id"])


# ---------------------------------------------------------------------------
# 第 69 轮：**跨小类的条目导航模型**
# ---------------------------------------------------------------------------
#
# ── 大类 / 小类的定义（业主第 69 轮确认）──────────────────────────
#   **大类** = 植物 / 僵尸 / 场景 / 增益
#   **小类** = 常规植物 / 融合植物 / 奇兵植物（僵尸则是 常规 / BOSS …）
#
# ── 模型 ───────────────────────────────────────────────────────
#   一个大类 = **一条按小类标签页顺序排开的扁平序列**，只含
#   **玩家已解锁、可以查看**的条目：
#
#       植物：常规植物(可查看的) -> 融合植物(可查看的) -> 奇兵植物(可查看的)
#
#   于是"上一条 / 下一条"就是在这条序列上前后挪一格，**跨小类时自动连续**。
#
# ── 为什么在这里算（不在界面里）────────────────────────────────
#   `core/almanac.gd` 是图鉴的**唯一读取模型**（界面只画、不算）。
#   "图鉴里有什么、按什么顺序、现在能不能看"都必须在这里回答一次。

## **一个大类里"可查看"的条目扁平序列**（按小类标签页顺序）。
##
## 返回 `[{tab_id, entry}]`：
##   * `tab_id` —— 这一条属于哪个小类（界面据此切小类标签页）；
##   * `entry`  —— 条目本身。
##
## ⚠ **只含可查看的条目**（`entry_locked()` 为 false 的那些）。
##   业主第 69 轮：*"上述翻页功能都忽略（跳过）不可查看的条目。"*
##
## ⚠ `profile` 为 null 时**全部可查看**（无头自测与调试演示走这条路），
##   与本文件"`profile` 为 null = 全部解锁"的既有约定一致。
static func navigable_entries(category_value, profile = null) -> Array:
	var result: Array = []
	for tab in tabs(category_value):
		for entry in (tab["entries"] as Array):
			if entry_locked(category_value, entry, profile):
				continue
			result.append({"tab_id": tab["id"], "entry": entry})
	return result


## **在"可查看条目扁平序列"里找某一条的下标**（找不到返回 -1）。
static func navigable_index(category_value, entry, profile = null) -> int:
	var list := navigable_entries(category_value, profile)
	for i in list.size():
		if list[i]["entry"] == entry:
			return i
	return -1


## **这一条在扁平序列里的下标**（界面用来算"第 N / M 个"）。
static func navigable_position(category_value, entry, profile = null) -> int:
	return navigable_index(category_value, entry, profile)


## **扁平序列的长度**（= 这个大类里一共有多少条可查看的条目）。
static func navigable_count(category_value, profile = null) -> int:
	return navigable_entries(category_value, profile).size()


## **从某一条出发，往前 / 往后挪 `delta` 格**（跨小类自动连续；到头**回绕**）。
##
## ⚠ **回绕**是业主第 69 轮明确要求的：
##   *"如果在最后一个条目向下翻，那么直接翻到下一个部分的第一个条目"*
##   （"部分"= 小类），
##   *"如果在第一个条目向上翻，那么直接翻到最后一个部分的最后一个条目。"*
##
## 返回 `null` = 这一串里一条可查看的都没有（无从翻起）。
static func navigable_step(category_value, entry, delta: int, profile = null) -> Variant:
	var list := navigable_entries(category_value, profile)
	if list.is_empty():
		return null
	var index := navigable_index(category_value, entry, profile)
	if index < 0:
		# 不在序列里（例：刚解锁 / 刚被锁定）-> 从头（或从尾）算起
		index = 0 if delta >= 0 else list.size() - 1
	else:
		index = posmod(index + delta, list.size())
	return list[index]["entry"]


## **跳到当前小类的第一个 / 最后一个可查看条目**（Shift + 方向键 /「翻到最左 / 最右」按钮）。
##
## 业主第 69 轮的原文：
##   *"直接翻到当前类别中的第一个或最后一个条目。如果已经是当前类别中的第一个 /
##    最后一个条目，那么翻到上一个类别中的最后一个条目 / 下一个类别中的第一个条目。
##    如果已经是第一个类别中的第一个条目 / 最后一个类别中的最后一个条目，
##    那么翻到最后一个类别中的最后一个条目 / 第一个类别中的第一个条目。"*
##
## 拆成三步（`to_last` = true 表示要"最后一个"，否则"第一个"）：
##   ① **已经在当前小类的端点上了** -> 跨到**相邻**小类的**另一端**：
##      要"最后一个" -> **下一个**小类的**第一个**；
##      要"第一个"   -> **上一个**小类的**最后一个**；
##   ② 跨到头尾（小类序列的第一个 / 最后一个）-> **回绕**到另一头：
##      要"最后一个" -> **第一个**小类的**第一个**；
##      要"第一个"   -> **最后一个**小类的**最后一个**；
##   ③ 否则 -> 当前小类的端点。
##
## ⚠ 与 `navigable_step()` 的区别：这个函数**先在当前小类里找端点**，
##   找不到才跨到相邻小类；`navigable_step()` 是在整条扁平序列上挪一格。
##
## 返回 `null` = 这一串里一条可查看的都没有（无从翻起）。
static func navigable_subclass_end(category_value, tab_id, entry, to_last: bool,
		profile = null) -> Variant:
	var list := navigable_entries(category_value, profile)
	if list.is_empty():
		return null
	# 当前小类里的可查看条目（按扁平序列的顺序）
	var same: Array = []
	for item in list:
		if item["tab_id"] == tab_id:
			same.append(item["entry"])
	if not same.is_empty():
		var edge = same[same.size() - 1] if to_last else same[0]
		# ① 已经在端点上了 -> 跨到相邻小类的另一端
		if entry != edge:
			return edge
	# 小类顺序（按标签页顺序）
	var tab_ids: Array = []
	for tab in tabs(category_value):
		tab_ids.append(tab["id"])
	var pos := tab_ids.find(StringName(tab_id))
	if pos < 0:
		pos = 0
	# ① 跨到相邻小类（要"最后一个"就往后找，要"第一个"就往前找）
	var step := 1 if to_last else -1
	for i in range(1, tab_ids.size()):
		var scan := posmod(pos + step * i, tab_ids.size())
		var tid: StringName = tab_ids[scan]
		var sub: Array = []
		for item in list:
			if item["tab_id"] == tid:
				sub.append(item["entry"])
		if sub.is_empty():
			continue
		# 跨过去时取**另一端**（要"最后一个"-> 取第一个；要"第一个"-> 取最后一个）
		return sub[0] if to_last else sub[sub.size() - 1]
	# ② 所有相邻小类都没有可查看的条目 -> 回绕到序列的另一头
	#    （要"最后一个"-> 第一个小类的第一个；要"第一个"-> 最后一个小类的最后一个）
	var other: Resource = list[0]["entry"] if to_last else list[list.size() - 1]["entry"]
	return other


# ---------------------------------------------------------------------------
# 单个条目 -> 界面需要的一切
# ---------------------------------------------------------------------------

## 条目种类（决定详情页的页签与图标类别）
static func entry_kind(category_value, entry) -> StringName:
	if entry == null:
		return &""
	match _category(category_value):
		CATEGORY_PLANTS:
			return KIND_PLANT
		CATEGORY_ZOMBIES:
			return KIND_ZOMBIE
		CATEGORY_SCENES:
			return AlmanacEntry.normalize_kind(entry.kind)
		CATEGORY_PERKS:
			return KIND_PERK
	return &""


## 条目 id（字符串；资源没有 id 时返回空串）
static func entry_id(entry) -> String:
	if entry == null:
		return ""
	return String(entry.id)


## 条目名（已翻译；缺译文时退回 id，绝不把翻译键画到屏幕上）
static func entry_name(category_value, entry) -> String:
	if entry == null:
		return ""
	var id_text := entry_id(entry)
	match entry_kind(category_value, entry):
		KIND_PLANT, KIND_ZOMBIE:
			var name_key: String = entry.name_key
			var translated := _t(name_key)
			return translated if translated != "" else id_text
		_:
			var own_name: String = entry.resolved_name()
			return own_name if own_name != "" else id_text
	return id_text


## **这一条的「机制详解」段落**（第 69 轮新需求 3 追加）。
##
## 业主：*"详细页在展示具体[数值表]之外，下面再追加一段文字，用来详细介绍一个
## 植物的机制给玩家（这只是一段文字，没有实际的游戏效果，由语言翻译文件控制它；
## 你实现这个功能时先按现在的实际去写，如果我不满意，之后我会自己在语言翻译文件
## 里改它）。"*
##
## ⇒ **文本完全由翻译文件控制**：键 = `ui.almanac.mech.<条目 id>`
##   （与现有的 `desc.plant.*` / `story.plant.*` 同一套写法）。
##   **没有键就不显示那一段**（返回空串）。
##
## ⚠ 植物 / 僵尸 / 场景都有这一段（业主只说了植物，但代码是共用的）。
static func entry_mechanics(category_value, entry) -> String:
	if entry == null:
		return ""
	return _t(MECH_KEY_PREFIX + String(entry.id))


## **「机制详解」段落的翻译键前缀**（`ui.almanac.mech.<id>`）。
const MECH_KEY_PREFIX := "ui.almanac.mech."


## 简介（已翻译；没有时返回空串，界面显示 `ui.almanac.text_missing`）
static func entry_brief(category_value, entry) -> String:
	if entry == null:
		return ""
	match entry_kind(category_value, entry):
		KIND_PLANT, KIND_ZOMBIE:
			var text: String = entry.resolved_description()
			return "" if text == EntityData.DEFAULT_DESCRIPTION else text
		_:
			return entry.resolved_brief()


## 故事（已翻译；没有时返回空串，界面显示 `ui.almanac.story_empty`）
static func entry_story(category_value, entry) -> String:
	if entry == null:
		return ""
	if entry_kind(category_value, entry) in [KIND_PLANT, KIND_ZOMBIE]:
		return entry.resolved_story()
	return entry.resolved_story()


## 「详细」页签里**长文**（只有场景 / 增益用；植物僵尸是数值表，见 `entry_detail_rows()`）
static func entry_detail_text(category_value, entry) -> String:
	if entry == null:
		return ""
	if entry_kind(category_value, entry) in [KIND_PLANT, KIND_ZOMBIE]:
		return ""
	return entry.resolved_detail()


## 详情页要显示哪几个页签：`[{id, name}]`
##
## ## ⚠ 第 69 轮：**「列出来」与「现在能不能看」拆成两件事** ──────────────
##   业主第 69 轮的要求（原文口径）：
##     * *"植物总是显示「简介、详细、融合、故事」这 4 个条目"* ——
##       **融合功能没解锁时，那个页签照样列出来**，只是**置灰、点不动**；
##     * *"僵尸和场景都不涉及融合条目"* —— **永远不列**「融合」。
##
##   ⇒ 本函数**只回答"列哪几个"**；"现在能不能看"走 `detail_tab_locked()`。
##     （第 58 轮那条"融合页签与融合功能同一个开关"的规则**仍然成立**，
##      只是不再用"**藏起来**"表达"**锁住**"。）
##
## ⚠ `profile` 参数**保留**（7 个调用点都传它），但本页签**集合已经与档案无关** ——
##   解锁与否只影响"能不能点"，不影响"列不列"。
static func detail_tabs(category_value, profile = null) -> Array:
	var ids: Array = []
	match _category(category_value):
		CATEGORY_PLANTS:
			ids = [DETAIL_BRIEF, DETAIL_DETAIL, DETAIL_FUSION, DETAIL_STORY]
		CATEGORY_ZOMBIES, CATEGORY_SCENES:
			ids = [DETAIL_BRIEF, DETAIL_DETAIL, DETAIL_STORY]
		CATEGORY_PERKS:
			ids = [DETAIL_BRIEF, DETAIL_DETAIL]
	var result: Array = []
	for tab_id in ids:
		result.append({"id": tab_id, "name": _t(detail_tab_name_key(tab_id))})
	return result


## **翻页签溢出到相邻条目时，应该落在哪一个页签上**（第 70 轮）。
##
## ⚠ **业主第 70 轮的更正**：
##   *"用 ctrl+{左右键或 AD 键}翻页签时，或用鼠标滚轮翻页签时，如果当前是
##     第一个/最后一个页签，目前向上/向下翻的效果是翻到上一个/下一个植物条目中的
##     相同页签。预期为翻到上一个/下一个植物条目中的最后一个/第一个页签。"*
##
##   ⇒ **翻到下一个条目 -> 落在它的**第一个**页签**；
##     **翻到上一个条目 -> 落在它的**最后一个**页签**。
##   （原先是"落在相同页签"，那是第 69 轮的做法。）
##
## `delta` = -1（往上翻 / 翻到**上一个**条目）-> 取**最后一个**页签；
## `delta` = +1（往下翻 / 翻到**下一个**条目）-> 取**第一个**页签。
##
## ⚠ 返回的是**能看的**页签（锁住的页签跳过）—— 与 `_step_detail_tab()` 里
##   "跳过锁定页签"的规则一致。
static func detail_tab_edge(category_value, delta: int, profile = null) -> StringName:
	var tabs := detail_tabs(category_value, profile)
	if tabs.is_empty():
		return &""
	if delta > 0:
		# 往下翻 -> 下一个条目的**第一个**页签
		for tab in tabs:
			if not detail_tab_locked(category_value, tab["id"], profile):
				return StringName(tab["id"])
	else:
		# 往上翻 -> 上一个条目的**最后一个**页签
		for i in range(tabs.size() - 1, -1, -1):
			if not detail_tab_locked(category_value, tabs[i]["id"], profile):
				return StringName(tabs[i]["id"])
	# 一个能看的都没有 -> 退回清单里的第一个（界面会自己判能不能切）
	return StringName(tabs[0]["id"])


## **这个详情页页签现在能不能看**（业主第 69 轮：*「列出来」≠「能看」*）。
##
## 只有**植物的「融合」页签**会被锁住（与**融合种植功能**同一个开关，
## 见第 58 轮）。锁住时那个页签**仍然列出来**（`detail_tabs()` 里它在），
## 但界面要**置灰、点不动**。
##
## ⚠ 与 `tab_locked()` 是**两件事**：
##   `tab_locked()` 问的是**小类标签页**（常规 / 融合 / 奇兵植物）整页是否都没解锁；
##   本函数问的是**详情页里的某一个页签**能不能点。
static func detail_tab_locked(category_value, tab_id, profile = null) -> bool:
	if StringName(tab_id) != DETAIL_FUSION:
		return false
	# 只有植物才有融合页签（僵尸 / 场景的 `detail_tabs()` 根本不会列它）。
	if _category(category_value) != CATEGORY_PLANTS:
		return false
	return not fusion_tab_visible(profile)


## **融合页签现在能不能看**（业主第 58 轮：与**融合种植功能**同一个开关）。
##
## `profile` 为 null / 没有 `is_feature_unlocked()` 方法 -> 返回 **true**
## （无头自测与调试演示：那里根本没有"解锁"这回事）。
static func fusion_tab_visible(profile) -> bool:
	if profile == null:
		return true
	if not profile.has_method("is_feature_unlocked"):
		return true
	return bool(profile.is_feature_unlocked(Unlocks.FUSION))


static func detail_tab_name_key(tab_id) -> String:
	match StringName(tab_id):
		DETAIL_BRIEF:
			return "ui.almanac.detail.brief"
		DETAIL_DETAIL:
			return "ui.almanac.detail.detail"
		DETAIL_FUSION:
			return "ui.almanac.detail.fusion"
		DETAIL_STORY:
			return "ui.almanac.detail.story"
	return "ui.almanac.detail.brief"


## 占位图形该按哪一类画（`gameplay/placeholder_visual.gd` 的 `CATEGORY_*` 记号）
static func entry_visual_category(category_value, entry) -> String:
	match entry_kind(category_value, entry):
		KIND_PLANT:
			return "plant"
		KIND_ZOMBIE:
			return "zombie"
	return "other"


## 立绘 / 卡片上占位图形的**原始尺寸**（= 游戏里实体的体型）
static func entry_body_size(category_value, entry) -> Vector2:
	if entry == null:
		return Vector2(28, 28)
	match entry_kind(category_value, entry):
		KIND_PLANT:
			return entry.box_size()
		KIND_ZOMBIE:
			return entry.box_size()
	return entry.icon_size if entry.icon_size != Vector2.ZERO else Vector2(28, 28)


## 卡片 / 立绘的**颜色与形状**：`{color, shape, size}`
static func entry_icon(category_value, entry) -> Dictionary:
	if entry == null:
		return {"color": Color.WHITE, "shape": &"rect", "size": Vector2(24, 24)}
	match entry_kind(category_value, entry):
		KIND_PLANT:
			# 植物用**卡牌底色**（= 植物类型色），与选卡界面同一个出处
			return {"color": PlantTypes.card_color(entry.plant_type), "shape": &"rect",
				"size": entry.box_size()}
		KIND_ZOMBIE:
			return {"color": Color(0.72, 0.30, 0.28), "shape": &"rect",
				"size": entry.box_size()}
		_:
			return {"color": entry.icon_color,
				"shape": AlmanacEntry.normalize_shape(entry.icon_shape),
				"size": entry_body_size(category_value, entry)}
	return {"color": Color.WHITE, "shape": &"rect", "size": Vector2(24, 24)}


## 这一条现在**锁定**了吗（未解锁）。
##
## ## 第 58 轮：四类全部有锁 ───────────────────────────────────────
##   业主要求：
##   * 植物：*"总是只显示玩家已经解锁可用的植物（玩家还没有解锁的植物在图鉴里置灰且
##     无法点击查看详述，但只是置灰，不隐藏）"*
##   * 僵尸：*"玩家没有解锁可查看的僵尸在图鉴里置灰，不可预览且不可被点击，只让玩家
##     知道'这里有个没被解锁的僵尸'，但玩家不知道具体是什么"*
##   * 场地：*"未解锁的场地在图鉴里置灰，不可预览且不可被点击，只让玩家知道'这里有个
##     没被解锁的东西'，但玩家不知道具体是什么"*
##   * 增益：*"未解锁的增益在图鉴里置灰，不可预览且不可被点击"*
##
## ⚠ **置灰 ≠ 隐藏**：条目照旧出现在列表里（`tabs()` 照旧返回全部条目），
##   置灰与不可点击由本函数 + `entry_is_hidden_name()` 负责，
##   因此"这里有个没被解锁的东西"这件事玩家看得到、点不了。
##
## ⚠ **僵尸与场地的名字也要藏起来**（业主要求"玩家不知道具体是什么"）——
##   因此界面画置灰条目时**必须**调 `entry_display_name()` 而不是 `entry_name()`。
##   （植物与增益的名字照旧显示：业主只对僵尸 / 场地提了"不知道具体是什么"。）
##
## ⚠ **增益里"铲子 / 割草机 / 叶绿素"三条**同时受**功能解锁**约束
##   （`Unlocks.feature_of_perk()`）—— 业主要求把它们做成增益，
##   那它们就该与功能**同时**可用，不可能出现"铲子能用了但图鉴里还灰着"。
##
## `profile` 可以为 null（= 没有档案 = 全部解锁，与本文件既有约定一致）。
static func entry_locked(category_value, entry, profile) -> bool:
	if entry == null:
		return false
	if profile == null:
		return false
	if not profile.has_method("is_plant_unlocked"):
		return false
	match entry_kind(category_value, entry):
		KIND_PLANT:
			return not bool(profile.is_plant_unlocked(entry.id))
		KIND_ZOMBIE:
			return not _zombie_unlocked(profile, entry.id)
		KIND_PERK:
			# 铲子 / 割草机 / 叶绿素：先看功能解锁，再看增益自己的名单
			var feature := Unlocks.feature_of_perk(entry_id(entry))
			if feature != &"" and profile.has_method("is_feature_unlocked") \
					and not bool(profile.is_feature_unlocked(feature)):
				return true
			return not bool(profile.is_perk_unlocked(entry.id))
		KIND_SCENE_ENVIRONMENT, KIND_SCENE_MECHANIC:
			return not _scene_unlocked(profile, entry.id)
	return false


## 僵尸可查看吗（`profile` 没有那个方法时按"可查看"处理，兼容旧档案对象）
static func _zombie_unlocked(profile, zombie_id) -> bool:
	if not profile.has_method("is_zombie_unlocked"):
		return true
	return bool(profile.is_zombie_unlocked(zombie_id))


## 场地（场景）可查看吗（同上）
static func _scene_unlocked(profile, entry_id_value) -> bool:
	if not profile.has_method("is_almanac_entry_unlocked"):
		return true
	return bool(profile.is_almanac_entry_unlocked(entry_id_value))


## **这一条在列表里显示的名字**（**界面画卡片时必须用这个**，见 `entry_locked()` 的说明）。
##
## 未解锁的**僵尸与场地**返回空串 —— 界面于是只画一个"没解锁"的占位块，
## 玩家看不到名字、也看不到预览（业主要求"玩家不知道具体是什么"）。
## 已解锁时返回正常名字，与 `entry_name()` 逐字相同。
static func entry_display_name(category_value, entry, profile) -> String:
	if entry_locked(category_value, entry, profile):
		match entry_kind(category_value, entry):
			KIND_ZOMBIE, KIND_SCENE_ENVIRONMENT, KIND_SCENE_MECHANIC:
				return ""
	return entry_name(category_value, entry)


## **未解锁的僵尸 / 场地能不能看预览**（**界面画占位图形时必须用这个**）。
##
## 业主要求"不可预览"：因此未解锁时**不画**那个形状（连剪影都不给），
## 只画一个统一的"未解锁"色块 —— 玩家知道"这里有一个"，但看不出是什么。
static func entry_preview_allowed(category_value, entry, profile) -> bool:
	if entry == null:
		return false
	match entry_kind(category_value, entry):
		KIND_ZOMBIE, KIND_SCENE_ENVIRONMENT, KIND_SCENE_MECHANIC:
			return not entry_locked(category_value, entry, profile)
	return true


## **这个标签页现在点得了吗**（第 58 轮：**整页都没解锁时置灰且不可点击**）。
##
## 业主要求：*"如果一个标签页里的所有植物都没有被解锁，那么这个标签页置灰且不可被点击，
## 但不隐藏"*
##
## ⚠ 判据是"这一页**一条都没解锁**"（不是"这一页是空的"）：一个空标签页
##   （`entries` 为空，例如还没有 BOSS）当然也没有可解锁的东西，
##   于是它会**被置灰** —— 这与业主要求一致（玩家点进去只会看到"空"），
##   而且比"能点进去看到一片空白"更诚实。
static func tab_locked(category_value, tab_id, profile) -> bool:
	var entries := entries_of_tab(category_value, tab_id)
	for entry in entries:
		if not entry_locked(category_value, entry, profile):
			return false
	return true


## **这个大类里有至少一条已解锁的条目吗**（总览页的卡片该不该置灰）。
static func category_locked(category_value, profile) -> bool:
	for tab in tabs(category_value):
		if not tab_locked(category_value, tab["id"], profile):
			return false
	return true


# ---------------------------------------------------------------------------
# 详情页：「详细」数值表（植物 / 僵尸）
# ---------------------------------------------------------------------------

## 数值表：`[{label, value}]`（都已是给玩家看的字符串）。
##
## 只列出**这一份数据真的有**的行（例：不产阳光的植物不显示"阳光消耗"之外的
## 空行；不做攻击的植物不显示伤害）。顺序固定，方便截图对比。
static func entry_detail_rows(category_value, entry) -> Array:
	var rows: Array = []
	if entry == null:
		return rows
	match entry_kind(category_value, entry):
		KIND_PLANT:
			_plant_detail_rows(entry, rows)
		KIND_ZOMBIE:
			_zombie_detail_rows(entry, rows)
	return rows


# ---------------------------------------------------------------------------
# 第 69 轮新需求 3 / 4：「简介」页的**属性条目**
# ---------------------------------------------------------------------------

## **这一条的属性条目**：`[{title, content}]`（都已是给玩家看的字符串）。
##
## ① 这一条**显式指定**了属性条目（`.tres` 里的 `almanac_attributes`）⇒ 用它；
## ② 没指定 ⇒ 按**类型标签**取**缺省**（`ATTR_DEFAULTS_BY_ROLE`）；
## ③ 没有分工标签（`cherrybomb` / `doomshroom`）⇒ 用**通用缺省**
##    （`ATTR_DEFAULTS_GENERIC`，业主第 69 轮拍板：*不改业主的数据*）。
##
## ⚠ 某一项**取不到值**就**不显示那一项**（例：没有伤害的攻击型植物不显示"伤害"）。
static func attribute_entries(category_value, entry, profile = null) -> Array:
	if entry == null:
		return []
	var explicit := _explicit_attribute_entries(category_value, entry, profile)
	if not explicit.is_empty():
		return explicit
	var result: Array = []
	for field in _default_attribute_fields(entry):
		var value := attribute_value(category_value, entry, field)
		if value == "":
			continue
		result.append({"title": _t(String(ATTR_TITLE_KEYS.get(field, ""))),
			"content": value})
	return result


## **这一条**显式指定的那些**属性条目**（`.tres` 里的 `almanac_attributes`）。
##
## ⚠ 每一项的**标题**有两种写法（见 `core/data/almanac_attribute.gd`）：
##   * 属性名（`health`）⇒ 标题自动从翻译文件取，内容自动读实际值；
##   * `key:` + 翻译键 ⇒ 自定义标题（内容留空时没有"实际值"，可不显示）。
## ⚠ **内容**留空 = 自动读实际值；写了 = 一个翻译键（可带 `%s`）。
static func _explicit_attribute_entries(category_value, entry,
		profile) -> Array:
	var result: Array = []
	if not entry.has_method("almanac_attribute_list"):
		return result
	for attribute in entry.almanac_attribute_list():
		if attribute == null:
			continue
		var field := String(attribute.title)
		if field == "":
			continue
		var title := ""
		var actual := ""
		if field.begins_with(ATTR_KEY_PREFIX):
			title = _t(field.substr(ATTR_KEY_PREFIX.length()))
		elif field.begins_with(ATTR_FAKE_PREFIX):
			# ⚠ 标题键**保留 `fake_` 前缀**（`fake_xxx` -> `ui.almanac.attr.fake_xxx`）
			#   —— 与字段名**一一对应**，不会与预定义字段的键撞车。
			title = _t(ATTR_FAKE_TITLE_PREFIX + field)
			# ⚠ 假属性的**内容**就是它自己的值（`.tres` 里写的那个翻译键）。
			actual = _fake_attribute_value(entry, field)
		else:
			title = _t(String(ATTR_TITLE_KEYS.get(field, "")))
			actual = attribute_value(category_value, entry, field)
			if title == "":
				continue
		# ── 内容：显式给了翻译键就用它（`%s` 自动带实际值），
		#    否则用实际值。
		var content_key := String(attribute.content)
		var content := actual
		if content_key != "":
			content = format_text_key(content_key, [actual] if actual != "" else [])
		elif actual == "":
			# 没有内容也没有实际值 -> 这一项没什么可显示的
			continue
		result.append({"title": title, "content": content})
	return result


## **这一条**的**缺省属性清单**（按类型标签；多标签按 `ROLE_TAGS` 顺序合并）。
static func _default_attribute_fields(entry: Resource) -> Array:
	var fields: Array = []
	for role in Tags.ROLE_TAGS:
		if not entry.has_method("has_tag") or not entry.has_tag(role):
			continue
		for field in (ATTR_DEFAULTS_BY_ROLE.get(role, []) as Array):
			if not fields.has(field):
				fields.append(field)
	if fields.is_empty():
		fields.append_array(ATTR_DEFAULTS_GENERIC)
	return fields


## **属性名 -> 它的"实际值"**（给玩家看的字符串；取不到 = 空串）。
##
## ⚠ **这一处是"属性条目"的唯一取值口** —— 显式指定的与缺省的两条路都走它。
static func attribute_value(category_value, entity: Resource, field: String) -> String:
	if entity == null or field == "":
		return ""
	# ── 假属性（`fake_xxx`）：值写在 `.tres` 里，**本身是一个翻译键**
	#    （这样能随语言切换；缺键就原样显示）。
	if field.begins_with(ATTR_FAKE_PREFIX):
		return _fake_attribute_value(entity, field)
	# ⚠ **这一段对植物与僵尸都要能跑** ⇒ 植物专属的字段**先确认存在**再用
	#   （僵尸数据里没有 `attack_form` / `has_sun_cost` 这些 ——
	#    实测：直接访问会刷 "Invalid access to property" 错误）。
	match field:
		"type":
			return _t(PlantTypes.name_key(entity.plant_type))
		"tags":
			return _tags_text(entity)
		"health":
			return str(entity.health)
		"sun_cost":
			if not entity.has_method("has_sun_cost"):
				return ""
			return str(entity.sun_cost) if entity.has_sun_cost() else ""
		"plant_food_cost":
			if not entity.has_method("has_plant_food_cost"):
				return ""
			return str(entity.plant_food_cost) if entity.has_plant_food_cost() else ""
		"cooldown":
			if not entity.has_method("resolved_cooldown_cs"):
				return ""
			var cooldown_cs := int(entity.resolved_cooldown_cs())
			if cooldown_cs <= 0:
				return ""
			var cooldown_name := _t(Cooldowns.name_key(entity.get("cooldown_cs")))
			if cooldown_name == "":
				cooldown_name = _seconds_text(cooldown_cs)
			return cooldown_name
		"use_limit":
			var limit_value = entity.get("use_limit_per_level")
			if limit_value == null or int(limit_value) < 0:
				return ""
			return str(int(limit_value))
		"attack_form":
			var raw_form = entity.get("attack_form")
			if raw_form == null:
				return ""
			var form := AttackForm.normalize(raw_form)
			return _t(AttackForm.name_key(form)) if form != AttackForm.NONE else ""
		"damage":
			if not entity.has_method("bullet"):
				return ""
			var bullet = entity.bullet()
			if bullet == null or bullet.total_damage() <= 0:
				return ""
			return format_key(LABEL_DAMAGE_VALUE, [
				str(bullet.total_damage()),
				_t(DamageTypes.name_key(bullet.primary_damage_type()))])
		"attack_interval":
			var interval = entity.get("attack_interval_cs")
			return _seconds_text(int(interval)) if interval != null and int(interval) > 0 else ""
		"size":
			return _t(EntitySize.name_key(entity.size))
		"sun_produce":
			var produce = entity.get("sun_produce_amount")
			return str(int(produce)) if produce != null and int(produce) > 0 else ""
		"sun_produce_interval":
			var produce_interval = entity.get("sun_produce_interval_cs")
			return _seconds_text(int(produce_interval)) \
				if produce_interval != null and int(produce_interval) > 0 else ""
		"defenses":
			# ⚠ **没有就显示"无"**，不是"不显示这一项" ——
			#   防御型植物的缺省里**就包含**防御 / 抗性（业主："防御型植物展示
			#   生命值和防御、抗性等"）；整项消失会让玩家看不到"它没有防御"。
			return _damage_type_values(entity.defenses) if not entity.defenses.is_empty() \
				else _t(LABEL_NONE)
		"resistance":
			return _damage_type_multipliers(entity.resistance_multipliers) \
				if not entity.resistance_multipliers.is_empty() else _t(LABEL_NONE)
		"immunities":
			var names := PackedStringArray()
			for damage_type in entity.immunities:
				names.append(_t(DamageTypes.name_key(damage_type)))
			return " · ".join(names) if not names.is_empty() else _t(LABEL_NONE)
	return ""


## **假属性的值**（第 69 轮新需求 4）。
##
## ⚠ `.tres` 里写的是一个**翻译键**（这样能随语言切换）；译文里可以带 `%s`，
##   实参数值 = **同名预定义属性**的实际值（`fake_attack_interval` -> `attack_interval`），
##   于是"中（1.5 秒）"里的数字**跟着实际数据走**
##   （业主第 69 轮拍板：*默认自动取*）。
static func _fake_attribute_value(entity: Resource, field: String) -> String:
	if not entity.has_method("fake_attribute"):
		return ""
	var raw := String(entity.fake_attribute(field))
	if raw == "":
		return ""
	var template := _t(raw)
	if template == "":
		# 不是翻译键（键缺失）-> 原样显示（业主：*"可以手写死"*）
		return raw
	var companion := field.substr(ATTR_FAKE_PREFIX.length())
	var arg := attribute_value(CATEGORY_PLANTS, entity, companion)
	if arg == "":
		return template
	return format_text_key(raw, [arg])


## **减算防御**那一栏的文字（`伤害类型: 减免值`）。
static func _damage_type_values(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for damage_type in values.keys():
		var amount := int(values[damage_type])
		if amount == 0:
			continue
		parts.append("%s: %d" % [_t(DamageTypes.name_key(StringName(damage_type))), amount])
	return " · ".join(parts)


## **乘算抗性**那一栏的文字（`伤害类型: 减免比例`）。
static func _damage_type_multipliers(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for damage_type in values.keys():
		var ratio := float(values[damage_type])
		if is_zero_approx(ratio):
			continue
		parts.append("%s: %d%%" % [
			_t(DamageTypes.name_key(StringName(damage_type))),
			int(round(ratio * 100.0))])
	return " · ".join(parts)


static func _plant_detail_rows(plant: Resource, rows: Array) -> void:
	_add_row(rows, LABEL_TYPE,
		_t(PlantTypes.name_key(plant.plant_type)))
	_add_row(rows, LABEL_TAGS, _tags_text(plant))
	_add_row(rows, LABEL_HEALTH, str(plant.health))
	if plant.has_sun_cost():
		_add_row(rows, LABEL_SUN_COST, str(plant.sun_cost))
	if plant.has_plant_food_cost():
		_add_row(rows, LABEL_PLANT_FOOD_COST, str(plant.plant_food_cost))
	var cooldown_cs := int(plant.resolved_cooldown_cs())
	if cooldown_cs > 0:
		# ⚠ 冷却的**显示名**本身就带秒数（`ui.cooldown.fast` = "快（5 秒）"），
		#   这里不要再拼一遍 —— 否则会出现"快（5 秒） · 5.0 秒"。
		var cooldown_name := _t(Cooldowns.name_key(plant.cooldown_cs))
		if cooldown_name == "":
			cooldown_name = _seconds_text(cooldown_cs)
		_add_row(rows, LABEL_COOLDOWN, cooldown_name)
	if int(plant.use_limit_per_level) >= 0:
		_add_row(rows, LABEL_USE_LIMIT, str(plant.use_limit_per_level))
	var form := AttackForm.normalize(plant.attack_form)
	if form != AttackForm.NONE:
		_add_row(rows, LABEL_ATTACK_FORM, _t(AttackForm.name_key(form)))
		var bullet = plant.bullet()
		if bullet != null and bullet.total_damage() > 0:
			_add_row(rows, LABEL_DAMAGE,
				format_key(LABEL_DAMAGE_VALUE, [
					str(bullet.total_damage()),
					_t(DamageTypes.name_key(bullet.primary_damage_type()))]))
	if int(plant.attack_interval_cs) > 0:
		_add_row(rows, LABEL_ATTACK_INTERVAL,
			_seconds_text(plant.attack_interval_cs))


static func _zombie_detail_rows(zombie: Resource, rows: Array) -> void:
	_add_row(rows, LABEL_SIZE, _t(EntitySize.name_key(zombie.size)))
	_add_row(rows, LABEL_TAGS, _tags_text(zombie))
	_add_row(rows, LABEL_HEALTH, str(zombie.health))
	var cell_speed := float(zombie.move_speed_px_per_cs) * 100.0 \
		/ float(GameConstants.CELL_SIZE)
	_add_row(rows, LABEL_SPEED,
		format_key(LABEL_CELLS_PER_SECOND, [String.num(cell_speed, 2)]))
	_add_row(rows, LABEL_EAT_DAMAGE, str(zombie.eat_damage))
	if int(zombie.eat_interval_cs) > 0:
		_add_row(rows, LABEL_EAT_INTERVAL,
			_seconds_text(zombie.eat_interval_cs))
	var armors: PackedStringArray = PackedStringArray()
	for armor in zombie.armors:
		if armor == null:
			continue
		var armor_name := _t(armor.name_key)
		armors.append(armor_name if armor_name != "" else String(armor.id))
	if not armors.is_empty():
		_add_row(rows, LABEL_ARMOR, " · ".join(armors))


## "N 秒"（`TimeFormat` 的格式 + 本工程的翻译键；中英各自的单位写法在 CSV 里）
static func _seconds_text(cs: int) -> String:
	return format_key(LABEL_SECONDS, [TimeFormat.format_seconds(cs)])


## **安全的带参译文**：键缺失 / 译文的占位符个数不对时，退化成"参数用空格连起来"。
##
## ⚠ 为什么必须防（第 53 轮实测）：`"".format()` 的 `%` 运算在"参数个数多于占位符"
##   时会**报错并返回空串**（"not all arguments converted during string formatting"）。
##   图鉴的翻译键比旧界面多得多，少写一条就会在运行时刷错误 —— 因此这里统一收口。
static func format_key(key: String, values: Array) -> String:
	var template := _t(key)
	var placeholders := _count_placeholders(template)
	if template != "" and placeholders == values.size():
		return template % values
	var parts := PackedStringArray()
	for value in values:
		parts.append(str(value))
	return " ".join(parts)


## **带参译文（宽容版）**：占位符个数对不上时**原样返回译文**。
##
## ⚠ 与 `format_key()` 的区别：那个在"对不上"时会退化成"参数用空格连起来"
##   （参数只有一个、且是空串时 ⇒ **返回空串**，整条属性就白写了）。
##   这里要的是"译文里**没有**占位符就原样显示译文"。
static func format_text_key(key: String, values: Array) -> String:
	var template := _t(key)
	if template == "":
		return ""
	if values.is_empty():
		return template
	if _count_placeholders(template) == values.size():
		return template % values
	return template


## 数一数译文里有几个 `%s` / `%d` / `%f` 占位符（`%%` 不算）
static func _count_placeholders(template: String) -> int:
	var count := 0
	var index := 0
	var length := template.length()
	while index < length - 1:
		if template[index] == "%":
			var code := template[index + 1]
			if code == "%":
				index += 2
				continue
			if code == "s" or code == "d" or code == "f" or code == "x":
				count += 1
				index += 2
				continue
		index += 1
	return count


## 标签的显示文本（`attacker · pea` 这种；没有标签时返回"—"）
##
## ⚠ 第 69 轮：**显示顺序**由 `Tags.display_order()` 决定 ——
##   **分工标签在前**（彼此按字母序），**其余标签在后**（按 id 字母序）。
##   例：土豆地雷（`trap` + `explosive` + `rhizome`）→ **陷阱型 · 爆炸 · 根茎**。
##   没有分工标签的植物就**不显示分工标签**（不是显示成空）。
static func _tags_text(entity: Resource) -> String:
	var parts := PackedStringArray()
	for token in Tags.display_order(entity.tags):
		parts.append(Tags.display_name(token))
	if parts.is_empty():
		return _t(LABEL_NONE)
	return " · ".join(parts)


static func _add_row(rows: Array, label_key: String, value: String) -> void:
	rows.append({"label": _t(label_key), "value": value})


# ---------------------------------------------------------------------------
# 详情页：「融合」
# ---------------------------------------------------------------------------

## 与这一条相关的融合配方：`[{role, ingredients, result}]`。
##
## `role`：
##   * `"result"`     —— 这一条是**产物**（"A + B = 这一条"）；
##   * `"ingredient"` —— 这一条是**原料**（"这一条 + X = Y"）。
## `ingredients` / `result` 都是**植物 id**（界面再用 `ContentRegistry` 取名）。
##
## 停用的配方不列举（图鉴展示的是"现在有效的融合方式"）。
static func fusion_entries(entry) -> Array:
	var result: Array = []
	if entry == null:
		return result
	var id_text := String(entry.id)
	for recipe in Fusion.all_recipes():
		if not bool(recipe.enabled):
			continue
		var ids: Array = recipe.ingredient_ids()
		if ids.is_empty():
			continue
		var is_result := String(recipe.result_id) == id_text
		var is_ingredient := ids.has(StringName(id_text))
		if not is_result and not is_ingredient:
			continue
		var role := "result" if is_result else "ingredient"
		result.append({
			"role": role,
			"ingredients": ids,
			"result": String(recipe.result_id),
			"recipe": recipe,
		})
	return result


# ---------------------------------------------------------------------------
# 增益（Perk）
# ---------------------------------------------------------------------------

## 这一条增益的**缺省**启用状态（数据里写的）
static func perk_default_enabled(entry) -> bool:
	return AlmanacRegistry.default_enabled(entry)


## 这一条增益**现在**是启用还是禁用（玩家的选择优先）
static func perk_enabled(entry, profile) -> bool:
	var default_value := perk_default_enabled(entry)
	if profile == null:
		return default_value
	return profile.perk_enabled(entry_id(entry), default_value)


# ---------------------------------------------------------------------------
# 内部小工具
# ---------------------------------------------------------------------------

## 大类记号归一（认不出来时退回植物；界面不会因此崩，数据错误由自检报）
static func _category(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if CATEGORIES.has(token):
			return token
	return CATEGORY_PLANTS


## 取译文（静态函数里不能调 `tr()`，见文件头）。**没写进 CSV 时返回空串** ——
## 界面宁可显示自己的兜底文案，也不要把 `ui.xxx.yyy` 这种键画到屏幕上。
static func _t(key: String) -> String:
	if key == "":
		return ""
	var translated: String = TranslationServer.translate(key)
	if translated == key:
		return ""
	return translated


## 调试读数
static func describe() -> String:
	var parts := PackedStringArray()
	for category in CATEGORIES:
		parts.append("%s=%d" % [String(category), category_total(category)])
	return "almanac: " + " ".join(parts)
