extends Resource

## **一个"游戏模式"的关卡表**（第 33 轮新增，路线图 F1 / E6 的接缝）。
##
## ── 为什么要有它（而不是在代码里写死关卡顺序）────────────────
##   主菜单要回答三个问题，而这三个问题都只跟"关卡顺序"有关：
##     1. "开始冒险"从哪一关开始？ -> `first()`
##     2. 通关之后下一关是哪一关？ -> `next_of_id()`
##     3. 进度显示成"第几关"？     -> `index_of_id() + 1`
##
##   按 `PROJECT_RULES` 的"不得把具体关卡硬编码进玩法脚本"，这些答案必须是**数据**：
##   本文件就是那份数据（`.tres` 里按顺序列出 `LevelData`）。
##   ⚠ 以后加关卡 = 写一个 `data/levels/level_N.tres` + 在 `data/campaigns/adventure.tres`
##     的 `levels` 里加一项，**代码一行都不用改**。
##
## ── 与 5.2 / 12.3 的"模式"是什么关系 ────────────────────────
##   主菜单右下角有四个模式：生存 / 小游戏 / 挑战 / **冒险**（第 33 轮业主给的草图）。
##   目前只有**冒险**有内容，因此只有它有一份 `CampaignData`；
##   将来"生存"（无尽波）与"小游戏"很可能**不是**关卡表（而是另一套规则），
##   所以本文件刻意做成"一条有序关卡表"，**不假装**能描述所有模式。
##
## ── 教程关 ──────────────────────────────────────────────────
##   `tutorial_levels` = 排在**最前面几关是教程关**。业主第 33 轮说"暂定为第一关，
##   因为后续可能会加入教程关"，因此数值留在这里，将来插教程关不必改代码。
##
## 实现约定：不使用 class_name，一律通过
##   const CampaignData = preload("res://core/data/campaign_data.gd")
## 引用。

## **地图类型**（第 58 轮：`scenes_of_level()` 要它把地图类型翻成图鉴场地条目 id）
const MapTypes = preload("res://core/map_types.gd")

## 资源 ID（2.1）
@export var id: StringName = &""
## 名字走国际化键（11.1）
@export var name_key: String = ""
## 设计备注（检查器里可见）
@export_multiline var design_note: String = ""

## **关卡顺序表**（元素是 `LevelData`）。顺序 = 玩家看到的顺序。
@export var levels: Array[Resource] = []
## 最前面几关是**教程关**（0 = 没有教程关）
@export var tutorial_levels: int = 0


## 关卡数量
func level_count() -> int:
	return levels.size()


## 第 `index` 关（越界返回 null）
func level_at(index: int) -> Resource:
	if index < 0 or index >= levels.size():
		return null
	return levels[index]


## 第 `index` 关的 id（越界返回 `&""`）
func level_id_at(index: int) -> StringName:
	var level := level_at(index)
	return level.id if level != null else &""


## **第一关**（"开始冒险"用它；空表返回 null）
func first() -> Resource:
	return level_at(0)


## 某一关 id 在表里的下标（找不到返回 -1）
func index_of_id(level_id: StringName) -> int:
	for index in levels.size():
		var level := levels[index]
		if level != null and level.id == level_id:
			return index
	return -1


## **下一关**（`level_id` 的后面一关；没有下一关返回 null）
func next_of_id(level_id: StringName) -> Resource:
	var index := index_of_id(level_id)
	if index < 0:
		return null
	return level_at(index + 1)


## 到了最后一关吗（`level_id` 找不到时返回 true —— "没有下一关"）
func is_last(level_id: StringName) -> bool:
	var index := index_of_id(level_id)
	return index < 0 or index >= levels.size() - 1


## 第 `index` 关是不是教程关
func is_tutorial(index: int) -> bool:
	return index >= 0 and index < maxi(0, tutorial_levels)


## 关卡 id -> 关卡资源（找不到返回 null）
func level_by_id(level_id: StringName) -> Resource:
	var index := index_of_id(level_id)
	return level_at(index) if index >= 0 else null


# ---------------------------------------------------------------------------
# 教程关与选关界面（第 54 轮新增；规则见设计文档 11.14）
# ---------------------------------------------------------------------------

## **所有教程关的 id**（按顺序；`tutorial_levels` 为 0 时返回空数组）。
##
## 「跳过教程关」要把它们全部标记为已通关（`PlayerProfile.apply_tutorial_skip()`）。
func tutorial_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for index in mini(maxi(0, tutorial_levels), levels.size()):
		var level := level_at(index)
		if level != null:
			result.append(level.id)
	return result


## **第一个非教程关**（没有教程关时 = 第一关；空表返回 null）。
##
## 「跳过教程」之后，"开始冒险"从这里起步。
func first_non_tutorial() -> Resource:
	if tutorial_levels <= 0:
		return first()
	return level_at(mini(tutorial_levels, levels.size() - 1))


## 这一关是**教程关的最后一把**吗（通关它 = 解锁正式冒险关卡）。
##
## ⚠ 判据同时要求 `tutorial_levels > 0`：没有教程关时任何一关都不是"最后一把教程关"。
func is_last_tutorial_level(level_id: StringName) -> bool:
	if tutorial_levels <= 0:
		return false
	var index := index_of_id(level_id)
	return index >= 0 and index == tutorial_levels - 1


## **这一关现在能玩吗**（选关界面与主菜单共用的**唯一**判据）。
##
## 规则：第一关永远能玩；其余要**前一关已通关**。
## `profile` 只要有 `is_cleared(level_id)` 方法就行（鸭子类型；无头自测可以传假档案）。
func is_level_unlocked(level_id: StringName, profile) -> bool:
	var index := index_of_id(level_id)
	if index < 0:
		return false
	if index == 0:
		return true
	var previous := level_at(index - 1)
	if previous == null:
		return true
	if profile == null or not profile.has_method("is_cleared"):
		return true      # 没有档案信息 = 全部视为已解锁（与 `available_plant_list()` 同口径）
	return bool(profile.is_cleared(previous.id))


## **第一个还没通关的关**（跳过教程后"开始冒险"的目标；全通关了 -> 第一关）。
func first_uncleared_level(profile) -> Resource:
	if profile == null or not profile.has_method("is_cleared"):
		return first()
	for level in levels:
		if level != null and not bool(profile.is_cleared(level.id)):
			return level
	return first()


# ---------------------------------------------------------------------------
# 场景（第 58 轮新增：**解锁一关时解锁它会用到的场地**）
# ---------------------------------------------------------------------------
##
## ── 业主要求 ────────────────────────────────────────────────────
##   *"已经解锁可查看的场地（未解锁的场地在图鉴里置灰，不可预览且不可被点击，
##   只让玩家知道"这里有个没被解锁的东西"，但玩家不知道具体是什么）"*
##
##   业主没有单独说场地的解锁时机。判据取**"这一关的地图类型"**：
##   玩家看到"这一关是草坪地图"就等于看到了草坪 —— 于是"解锁一关"与
##   "解锁该关的场地"是同一个时刻（见 `core/progression.gd::on_level_unlocked()`）。
##
## ## 为什么这里只给"草坪"，不给"雾 / 墓碑 / 潮汐" ───────────────────
##   那三者**不是地图类型**，而是**地图里的机制**（`almanac_gravestone` 等条目的 kind
##   是 `scene_mechanic`），它们由关卡的**机制开关**决定，而那套开关（墓碑格、
##   潮汐、雾浓度）**在本工程里还没有数据**。因此现在只有地图类型这一路。
##   ⚠ 将来做完那套开关，这里要扩成"地图类型 + 本关启用的机制"两条，
##     而**调用方（`Progression`）一个字都不用改** —— 它只读这个函数的返回值。
func scenes_of_level(level: Resource) -> Array:
	var result: Array = []
	if level == null:
		return result
	var entry_id := MapTypes.almanac_entry_id(level.map_type)
	if entry_id != &"":
		result.append(String(entry_id))
	return result


# ---------------------------------------------------------------------------
# 关卡 id 的命名规范（第 54 轮业主确立，规则见设计文档 2.17）
#
#   冒险模式关卡（含教程关）的 id = **场景 + 下划线 + 第几关**：
#     · 正式关  "1_1"（第 1 个场景的第 1 关，从 1 数起）
#     · 教程关  "tutorial_1"
#     · 测试关  "test_1"（其他模式的命名规则暂不确立）
#   关卡的 .tres 文件名、以及 name_key 在 "name.level." 之后的部分，都与 id 相同。
# ---------------------------------------------------------------------------

## 这一关属于哪个**场景**（id 最后一个下划线之前的部分；没有下划线 = 整个 id）。
static func scene_of(level: Resource) -> String:
	if level == null:
		return ""
	var id_text := String(level.id)
	var cut := id_text.rfind("_")
	if cut < 0:
		return id_text
	return id_text.substr(0, cut)


## 这一关在场景里的**序号文本**（id 最后一个下划线之后的部分；没有下划线 = 空串）。
static func level_number_of(level: Resource) -> String:
	if level == null:
		return ""
	var id_text := String(level.id)
	var cut := id_text.rfind("_")
	if cut < 0:
		return ""
	return id_text.substr(cut + 1)


## **本表出现过的所有场景 id**（按第一次出现的顺序；选关界面的页签用它）。
func scene_ids_in_order() -> Array[String]:
	var result: Array[String] = []
	for level in levels:
		var scene := scene_of(level)
		if scene != "" and not result.has(scene):
			result.append(scene)
	return result


## 某个场景包含哪些关（按表内顺序；选关界面的一页 = 一个场景）。
func levels_of_scene(scene: String) -> Array:
	var result: Array = []
	for level in levels:
		if level != null and scene_of(level) == scene:
			result.append(level)
	return result


## 调试读数
func describe() -> String:
	var ids := PackedStringArray()
	for level in levels:
		ids.append(String(level.id) if level != null else "null")
	return "campaign %s levels=[%s] tutorial=%d" % [
		String(id), ",".join(ids), tutorial_levels]
