extends RefCounted

## **图鉴的读取模型：四个大类 / 小类标签页 / 详情页内容**（第 53 轮新增）。
##
## ── 它在整个图鉴里的位置 ────────────────────────────────────
##   ```
##   data/plants, data/zombies ---> core/content_registry.gd --┐
##   data/content_order.tres     ---> （显示顺序）             ├--> core/codex.gd --> ui/codex_panel.gd
##   data/codex/*.tres           ---> core/codex_registry.gd --┘        （只画，不算）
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
##   | 场景 | 场景环境 / 场景机制（= `CodexEntry.kind`） |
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
##   const Codex = preload("res://core/codex.gd")
## 引用。

const ContentRegistry = preload("res://core/content_registry.gd")
const CodexRegistry = preload("res://core/codex_registry.gd")
const CodexEntry = preload("res://core/data/codex_entry.gd")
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
const KIND_SCENE_ENVIRONMENT := CodexEntry.KIND_SCENE_ENVIRONMENT
const KIND_SCENE_MECHANIC := CodexEntry.KIND_SCENE_MECHANIC
const KIND_PERK := CodexEntry.KIND_PERK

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
const TEXT_MISSING_KEY := "ui.codex.text_missing"
const STORY_EMPTY_KEY := "ui.codex.story_empty"
const FUSION_EMPTY_KEY := "ui.codex.fusion_empty"

## ── 「详细」页签数值表的标签键（**唯一出处**）──────────────
## 这些是拼给玩家的标签（"生命值" / "冷却时间"……）。它们不经过 `tr("字面量")`，
## 因此 `--verify` 的代码扫描抓不到，由 `_check_codex()` 逐条核对本清单。
const LABEL_TYPE := "ui.codex.detail.type"
const LABEL_TAGS := "ui.codex.detail.tags"
const LABEL_HEALTH := "ui.codex.detail.health"
const LABEL_SUN_COST := "ui.codex.detail.sun_cost"
const LABEL_PLANT_FOOD_COST := "ui.codex.detail.plant_food_cost"
const LABEL_COOLDOWN := "ui.codex.detail.cooldown"
const LABEL_USE_LIMIT := "ui.codex.detail.use_limit"
const LABEL_ATTACK_FORM := "ui.codex.detail.attack_form"
const LABEL_DAMAGE := "ui.codex.detail.damage"
const LABEL_ATTACK_INTERVAL := "ui.codex.detail.attack_interval"
const LABEL_SIZE := "ui.codex.detail.size"
const LABEL_SPEED := "ui.codex.detail.speed"
const LABEL_EAT_DAMAGE := "ui.codex.detail.eat_damage"
const LABEL_EAT_INTERVAL := "ui.codex.detail.eat_interval"
const LABEL_ARMOR := "ui.codex.detail.armor"
const LABEL_NONE := "ui.codex.detail.none"
const LABEL_SECONDS := "ui.codex.detail.seconds"
const LABEL_CELLS_PER_SECOND := "ui.codex.detail.cells_per_second"
const LABEL_DAMAGE_VALUE := "ui.codex.detail.damage_value"

## 上面全部标签键的清单（`--verify` 用它逐条核对）
const DETAIL_LABEL_KEYS: Array[String] = [
	LABEL_TYPE, LABEL_TAGS, LABEL_HEALTH, LABEL_SUN_COST, LABEL_PLANT_FOOD_COST,
	LABEL_COOLDOWN, LABEL_USE_LIMIT, LABEL_ATTACK_FORM, LABEL_DAMAGE,
	LABEL_ATTACK_INTERVAL, LABEL_SIZE, LABEL_SPEED, LABEL_EAT_DAMAGE,
	LABEL_EAT_INTERVAL, LABEL_ARMOR, LABEL_NONE, LABEL_SECONDS,
	LABEL_CELLS_PER_SECOND, LABEL_DAMAGE_VALUE,
]


# ---------------------------------------------------------------------------
# 大类
# ---------------------------------------------------------------------------

## 大类名的国际化键
static func category_name_key(category_value) -> String:
	match _category(category_value):
		CATEGORY_PLANTS:
			return "ui.codex.category.plants"
		CATEGORY_ZOMBIES:
			return "ui.codex.category.zombies"
		CATEGORY_SCENES:
			return "ui.codex.category.scenes"
		CATEGORY_PERKS:
			return "ui.codex.category.perks"
	return "ui.codex.category.plants"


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
## `entries` 是**原始数据资源**（PlantData / ZombieData / CodexEntry），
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
		_tab(TAB_PLANT_ORDINARY, "ui.codex.tab.plants.ordinary", ordinary),
		_tab(TAB_PLANT_FUSIONAL, "ui.codex.tab.plants.fusional", fusional),
		_tab(TAB_PLANT_SPECIAL, "ui.codex.tab.plants.special", special),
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
		_tab(TAB_ZOMBIE_REGULAR, "ui.codex.tab.zombies.regular", regular),
		_tab(TAB_ZOMBIE_BOSS, "ui.codex.tab.zombies.boss", bosses),
	]


static func _scene_tabs() -> Array:
	return [
		_tab(TAB_SCENE_ENVIRONMENT, "ui.codex.tab.scenes.environment",
			CodexRegistry.entries_of(KIND_SCENE_ENVIRONMENT)),
		_tab(TAB_SCENE_MECHANIC, "ui.codex.tab.scenes.mechanic",
			CodexRegistry.entries_of(KIND_SCENE_MECHANIC)),
	]


static func _perk_tabs() -> Array:
	return [
		_tab(TAB_PERK_ALL, "ui.codex.tab.perks.all",
			CodexRegistry.entries_of(KIND_PERK)),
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
			return CodexEntry.normalize_kind(entry.kind)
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


## 简介（已翻译；没有时返回空串，界面显示 `ui.codex.text_missing`）
static func entry_brief(category_value, entry) -> String:
	if entry == null:
		return ""
	match entry_kind(category_value, entry):
		KIND_PLANT, KIND_ZOMBIE:
			var text: String = entry.resolved_description()
			return "" if text == EntityData.DEFAULT_DESCRIPTION else text
		_:
			return entry.resolved_brief()


## 故事（已翻译；没有时返回空串，界面显示 `ui.codex.story_empty`）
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
static func detail_tabs(category_value) -> Array:
	var ids: Array = []
	match _category(category_value):
		CATEGORY_PLANTS, CATEGORY_ZOMBIES:
			ids = [DETAIL_BRIEF, DETAIL_DETAIL, DETAIL_FUSION, DETAIL_STORY]
		CATEGORY_SCENES:
			ids = [DETAIL_BRIEF, DETAIL_DETAIL, DETAIL_STORY]
		CATEGORY_PERKS:
			ids = [DETAIL_BRIEF, DETAIL_DETAIL]
	var result: Array = []
	for tab_id in ids:
		result.append({"id": tab_id, "name": _t(detail_tab_name_key(tab_id))})
	return result


static func detail_tab_name_key(tab_id) -> String:
	match StringName(tab_id):
		DETAIL_BRIEF:
			return "ui.codex.detail.brief"
		DETAIL_DETAIL:
			return "ui.codex.detail.detail"
		DETAIL_FUSION:
			return "ui.codex.detail.fusion"
		DETAIL_STORY:
			return "ui.codex.detail.story"
	return "ui.codex.detail.brief"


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
				"shape": CodexEntry.normalize_shape(entry.icon_shape),
				"size": entry_body_size(category_value, entry)}
	return {"color": Color.WHITE, "shape": &"rect", "size": Vector2(24, 24)}


## 这一条现在**锁定**了吗（未解锁）。
##
## 目前植物与增益都没有解锁入口，缺省全部解锁（见 `core/player_profile.gd`）；
## 僵尸与场景永远不锁。`profile` 可以为 null（= 没有档案 = 全部解锁）。
static func entry_locked(category_value, entry, profile) -> bool:
	if entry == null:
		return false
	if profile == null:
		return false
	match entry_kind(category_value, entry):
		KIND_PLANT:
			return not profile.is_plant_unlocked(entry.id)
		KIND_PERK:
			return not profile.is_perk_unlocked(entry.id)
	return false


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
static func _tags_text(entity: Resource) -> String:
	var parts := PackedStringArray()
	for token in entity.tag_tokens():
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
	return CodexRegistry.default_enabled(entry)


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
	return "codex: " + " ".join(parts)
