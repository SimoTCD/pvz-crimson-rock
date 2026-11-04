extends Resource

## **一关的通关奖励**（第 58 轮新增）。
##
## ── 为什么需要它（业主第 58 轮的要求）──────────────────────────
##   业主要求：*"在每个关卡通关的时候，让关卡文件去定义玩家首次通关这个关卡后可以
##   解锁 / 获得什么东西，以及除了首次之后的每次通关这个关卡后可以解锁 / 获得什么东西。"*
##
##   关键在于**"让关卡文件去定义"** —— 解锁表不能写死在代码里，否则加一关就要改一处代码，
##   违反 `PROJECT_RULES.md` 的"数据驱动"与"不得把具体关卡硬编码进脚本"。
##   于是奖励是**数据**：一个 `LevelReward` 资源，关卡用两个数组引用它：
##
##   ```gdscript
##   # data/levels/tutorial_1.tres
##   first_clear_rewards = Array[Resource]([ExtResource("3_r_sunflower")])
##   repeat_clear_rewards = Array[Resource]([])
##   ```
##
## ── 一条奖励能表达什么 ──────────────────────────────────────────
##   业主要求的解锁物分三类，本文件用 `kind` 区分：
##
##   | kind | 落点 | 例 |
##   |---|---|---|
##   | `plant` | 玩家档案 `unlocked_plants` | 通关 1-1 解锁冰冻生菜 |
##   | `feature` | 玩家档案 `unlocked_features` | 通关 1-2 解锁割草机 |
##   | `perk` | 玩家档案 `unlocked_perks`（图鉴增益） | 将来"奖励一条增益" |
##
##   ⚠ **`feature` 与 `perk` 的分工**：铲子与割草机这类**既是功能又是图鉴增益**的东西，
##     写 `feature`（见 `core/unlocks.gd::FEATURE_PERK_IDS` —— 它会把同一条图鉴增益
##     一起解锁）。只有"纯增益、不是玩法功能"的东西才写 `perk`。
##
## ## 首次 vs 重复 ─────────────────────────────────────────────────
##   `first_clear_*` = **第一次**通关这一关时给的东西；
##   `repeat_clear_*` = 之后**每一次**通关都给的东西（业主："除了首次之后的每次通关"）。
##   ⚠ 二者是**互斥**的：首次通关**只**给 `first_clear` 那一份，**不再**叠加 `repeat`。
##     理由是业主的措辞"首次……以及除了首次之后的每次……"把两件事分开了；
##     若首次也叠加 repeat，那么"每次通关都拿 coins 50"会让首次变成 100，与他的表不符。
##
## 实现约定：不使用 class_name，一律通过
##   const LevelReward = preload("res://core/data/level_reward.gd")
## 引用。

## 功能记号的清单（第 58 轮新增）。
##
## ⚠ 奖励数据类**不认识玩法系统** —— 它只保存"解锁哪一个"，把 id 解析成"真的解锁了"
##   是 `core/progression.gd` 的事。因此这里只 preload 了"记号合法性"那一张表。
const Unlocks = preload("res://core/unlocks.gd")

## 奖励种类（**唯一出处**；`--verify` 会核对关卡数据里用到的每一个值）
##
## 场景 / 僵尸不在这里：业主要求"僵尸在**解锁关卡**时就解锁为可查看"，
## 那条规则由 `CampaignData` 的"关卡解锁"驱动（见 `core/progression.gd`），
## 与"通关奖励"是**两件事**，因此不混进本类。
const KIND_PLANT := &"plant"
const KIND_FEATURE := &"feature"
const KIND_PERK := &"perk"

const ALL_KINDS: Array[StringName] = [KIND_PLANT, KIND_FEATURE, KIND_PERK]

## 检查器下拉框用的逗号分隔记号串
const KIND_HINT := "plant,feature,perk"


## **这一条奖励是什么种类**（取上面的 `KIND_*`）
@export_custom(PROPERTY_HINT_ENUM, KIND_HINT) var kind: StringName = KIND_PLANT

## **解锁哪一个**：植物 id（`"sunflower"`）/ 功能记号（`"mower"`）/ 增益 id。
##
## ⚠ 写的是 **id 字符串**，不是资源引用 —— 与第 44 轮"`.tres` 不要反复导入 ext_resource"
##   的规矩一致，因此关卡文件里**不需要**为奖励导入任何植物 / 增益资源。
@export var target_id: StringName = &""

## 设计备注（检查器里可见；`.tres` 不能写注释，用这个字段记事）
@export_multiline var design_note: String = ""


# ---------------------------------------------------------------------------
# 归一与判据
# ---------------------------------------------------------------------------

## 把任意写法归一成合法 `kind`（**认不出时退回 `KIND_PLANT`** 并由 `--verify` 报错）。
##
## ⚠ 这里与 `core/unlocks.gd::normalize()` **故意不同**：那条"认不出 = 未解锁"，
##   而本条的 `kind` 认错时退回最常见的 `plant` 是安全的 —— 因为 `apply()` 还要
##   查 `target_id` 是不是真的能解析成那个种类的东西（见 `core/progression.gd`）。
static func normalize_kind(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if ALL_KINDS.has(token):
			return token
	return KIND_PLANT


## 这个 `kind` 写法合法吗（`--verify` 用；数据写错时**不要**静默放过）
static func is_valid_kind(value) -> bool:
	if value is StringName or value is String:
		return ALL_KINDS.has(StringName(String(value).strip_edges().to_lower()))
	return false


## 这一条奖励的 `kind`（归一后；唯一读取入口）
func kind_of() -> StringName:
	return normalize_kind(kind)


## 这一条奖励的 `target_id`（空串 = 没写目标；`apply()` 会跳过并报错）
func target_id_text() -> String:
	return String(target_id).strip_edges()


## **这一条奖励现在可以被应用吗**（缺字段 / 记号非法时返回 false）。
##
## ⚠ `feature` 走 `Unlocks.is_valid()`（功能记号**认错 = 不解锁**，不能猜）；
##   `plant` / `perk` 不在这里校验 —— 它们要问各自的注册表（`ContentRegistry` /
##   `AlmanacRegistry`），那是 `core/progression.gd` 的事（它手上有那两个注册表）。
func is_applicable() -> bool:
	if target_id_text() == "":
		return false
	if kind_of() == KIND_FEATURE:
		return Unlocks.is_valid(target_id_text())
	return true


## 调试读数
func describe() -> String:
	return "reward %s:%s" % [String(kind_of()), target_id_text()]