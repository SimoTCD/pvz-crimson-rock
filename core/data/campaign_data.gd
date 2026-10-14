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


## 调试读数
func describe() -> String:
	var ids := PackedStringArray()
	for level in levels:
		ids.append(String(level.id) if level != null else "null")
	return "campaign %s levels=[%s] tutorial=%d" % [
		String(id), ",".join(ids), tutorial_levels]
