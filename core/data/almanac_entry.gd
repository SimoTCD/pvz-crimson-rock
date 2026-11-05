extends "res://core/data/almanac_brief_data.gd"

## **图鉴条目数据**（第 53 轮新增）。
##
## ── 它装的是什么 ────────────────────────────────────────────
##   植物与僵尸**已经有自己的玩法数据类**（`core/data/plant_data.gd` /
##   `zombie_data.gd`），图鉴直接借用它们，不再复制一份。
##
##   但"场景"与"增益（Perk）"这两类内容目前**没有任何玩法数据**：
##   场景（草坪 / 墓碑 / 潮汐……）是地图与机制，增益是将来要做的被动效果。
##   图鉴仍然要把它们列出来，于是本文件给它们一张**最小的条目表**。
##
##   `res://data/almanac/` 下的每一个 `.tres`（**目录就是登记处**，与
##   `core/content_registry.gd` 同一套做法）都是一个图鉴条目，由 `kind` 决定它
##   属于哪一个类与哪一个标签页。
##
## ── 谁的顺序说了算 ──────────────────────────────────────────
##   同一个 `kind` 内的显示顺序 = `display_order` 升序，相同则按 `id` 字典序。
##   植物 / 僵尸的顺序**不在这里**：它们仍然走 `data/content_order.tres`
##   （第 44 轮定下的唯一显示顺序，图鉴沿用它 —— 见 `core/content_registry.gd`）。
##
## ── 文本一律走国际化键（11.1）────────────────────────────────
##   本文件**不存任何玩家可见的字面文本**，只存键：
##     * `name_key`   —— 条目名（必填）；
##     * `brief_key`  —— 简介（一句）；
##     * `detail_key` —— 详细（一段）；
##     * `story_key`  —— 故事（一段；增益没有故事页签，可以不填）。
##   键都写在 `translations/strings.csv` 里，中英双语由 CSV 保证。
##   `-- --verify` 会逐条检查这四个键是否真的存在（`_check_almanac_entries()`）。
##
## ⚠ 第 70 轮：本类从 `core/data/almanac_brief_data.gd` 继承**图鉴「简介」页的
##   展示字段**（`almanac_brief` / `almanac_features`）——
##   业主要求场景与增益**也能写属性条目与特性**（*"不论植物、僵尸、场景"*），
##   而植物 / 僵尸走的是 `entity_data.gd`（另一条继承线），
##   所以字段定义在**共同基类**里，两边都继承。
##
## 实现约定：不使用 class_name，一律通过
##   const AlmanacEntry = preload("res://core/data/almanac_entry.gd")
## 引用。

## ── 条目大类（= 图鉴里的"小类标签页"的来源）─────────────────
## 场景环境：介绍场景本身（草坪长什么样、有多大……）
const KIND_SCENE_ENVIRONMENT := &"scene_environment"
## 场景机制：介绍场景里的障碍物 / 机制（墓碑、潮汐、小推车……）
const KIND_SCENE_MECHANIC := &"scene_mechanic"
## 增益（Perk）：玩家可以浏览并启用 / 禁用的被动效果
const KIND_PERK := &"perk"

## 全部合法 `kind`（`--verify` 与注册表共用这一条清单）
const ALL_KINDS: Array[StringName] = [
	KIND_SCENE_ENVIRONMENT, KIND_SCENE_MECHANIC, KIND_PERK,
]

## 检查器下拉框用的逗号分隔记号串
const KIND_HINT := "scene_environment,scene_mechanic,perk"

## 占位图形的形状记号（**与 `gameplay/placeholder_visual.gd` 的 `SHAPE_*` 同一套字符串**）。
## 本数据类不认"形状怎么画"，只认"我要画成什么形状"；两个文件靠记号对齐。
const SHAPE_HINT := "rect,circle,star,bamboo"
const SHAPES: Array[StringName] = [&"rect", &"circle", &"star", &"bamboo"]

## 条目 id（snake_case，仅小写字母与数字/下划线；2.1）
@export var id: StringName = &""
## 属于哪一类（取上面的 `KIND_*`；写错会被注册表报出来）
@export_custom(PROPERTY_HINT_ENUM, KIND_HINT) var kind: StringName = KIND_SCENE_ENVIRONMENT
## 条目名的国际化键（必填）
@export var name_key: String = ""
## 简介的国际化键（详情页的「简介」页签）
@export var brief_key: String = ""
## 详细的国际化键（详情页的「详细」页签；场景 / 增益用长文，植物僵尸用数值表）
@export var detail_key: String = ""
## 故事的国际化键（详情页的「故事」页签；增益没有故事页签，可以不填）
@export var story_key: String = ""
## 同一个 `kind` 内的显示顺序（升序；相同则按 `id` 字典序）
@export var display_order: int = 0
## 占位图形的填充色（没有美术资源时，图鉴里的图标就是这些色块）
@export var icon_color: Color = Color(0.85, 0.85, 0.95)
## 占位图形的形状（取 `SHAPE_HINT` 里的记号；写错会退回矩形，不报错）
@export_custom(PROPERTY_HINT_ENUM, SHAPE_HINT) var icon_shape: StringName = &"rect"
## 占位图形的尺寸（虚拟像素；图鉴会把它等比缩放后摆进卡片 / 立绘区）
@export var icon_size: Vector2 = Vector2(40, 40)
## **增益专用**：玩家没有手动切换过时，它是启用还是禁用。
## 只对 `kind = &"perk"` 有意义；其它条目忽略此字段。
@export var perk_enabled_by_default: bool = false
## 设计备注（检查器里可见；`.tres` 不能写注释，因此用这个字段记事）
@export_multiline var design_note: String = ""


## 这个 `kind` 写法合法吗（`--verify` 用；数据写错时注册表也会报）
static func is_valid_kind(value) -> bool:
	if value is StringName or value is String:
		return ALL_KINDS.has(StringName(String(value).strip_edges().to_lower()))
	return false


## 把任意写法归一成合法 `kind`（认不出来时退回"场景环境"）。
##
## ⚠ 归一只是"别让界面崩"，**不掩盖数据错误**：写错的 `kind` 会被
##   `core/almanac_registry.gd` 记一条问题、由 `-- --verify` 报出来。
static func normalize_kind(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ALL_KINDS.has(token):
			return token
	return KIND_SCENE_ENVIRONMENT


## 把任意写法归一成合法的占位形状（认不出来时退回矩形 = 第 46 轮之前的样子）
static func normalize_shape(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if SHAPES.has(token):
			return token
	return &"rect"


## 这一条是不是增益（增益有"启用 / 禁用"状态，其它条目没有）
func is_perk() -> bool:
	return normalize_kind(kind) == KIND_PERK


# ---------------------------------------------------------------------------
# 文本（**唯一**读取入口）
# ---------------------------------------------------------------------------

## 取一条国际化键的译文；键为空 / 没写进 CSV 时返回空串。
##
## ⚠ `tr()` 认不出的键会**原样返回键名**（引擎行为），因此这里额外判一次
##   "译文是不是等于键名" —— 等于就说明这条键没写进 CSV，此时返回空串，
##   由界面层决定用什么兜底（图鉴用的是 `ui.almanac.text_missing`）。
func _text_of(key: String) -> String:
	if key == "":
		return ""
	var translated: String = tr(key)
	if translated == key or translated == "":
		return ""
	return translated


## 条目名（**唯一**入口）
func resolved_name() -> String:
	return _text_of(name_key)


## 简介（**唯一**入口；没写时返回空串）
func resolved_brief() -> String:
	return _text_of(brief_key)


## 详细（**唯一**入口；没写时返回空串）
func resolved_detail() -> String:
	return _text_of(detail_key)


## 故事（**唯一**入口；没写时返回空串，图鉴会显示"暂无故事"）
func resolved_story() -> String:
	return _text_of(story_key)


## 调试读数
func describe() -> String:
	return "almanac entry %s kind=%s order=%d" % [
		String(id), String(normalize_kind(kind)), display_order]
