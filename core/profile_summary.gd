extends RefCounted

## **存档栏那一行的显示内容**（第 57 轮新增）。
##
## 业主的原话：*"存档管理界面中，目前存档名称会显示为存档名+已通关关卡数。
## 我希望将其更改：存档栏中，左对齐的部分显示存档名+已经解锁的冒险模式的最新一关的关卡名
## （教程关为形如"T-1"的形式，正式关卡为形如"1-1"的形式，如果冒险模式的所有关卡已经
## 全部通关则显示"X周目"，其中X为玩家目前冒险模式可以游玩的最高周目数，也就是说玩家在
## 一周目通关后，这里显示"2周目"，哪怕玩家只是通关了一周目但二周目还没开玩），
## 右对齐的部分显示奖杯数/最大奖杯数。所以，现在的一个存档大概会显示为：
## 【玩家名 (1-3)        0/0 🏆】"*
##
## ── 这一层放什么、不放什么 ────────────────────────────────────
## 它只负责**算出该显示什么文字**（不碰画布、不碰颜色）。
## 颜色由调用方按"当前存档的难度"取（`core/difficulty.gd::color()`），
## 画布由 `ui/profile_panel.gd` 负责。
##
## ── 三条规则的精确含义 ────────────────────────────────────────
## 1. **"已经解锁的冒险模式的最新一关"** = 冒险模式里**第一个还没通关**的关
##    （那正是玩家下一步要打的那一关）。若它还没解锁（前面有关卡没通），
##    就退回到**最后一个已解锁**的关。
## 2. **关卡名的格式**：教程关 `tutorial_N` -> `T-N`；正式关 `场景_序号` -> `场景-序号`
##    （例如 `1_3` -> `1-3`）。
## 3. **"X周目"**：X = 玩家**目前可以游玩的最高周目数**。一周目 = 把冒险模式
##    （正式关）从头打通一遍；**打通之后**就进入二周目 —— 所以刚通关一周目的玩家
##    显示的是 **"2周目"**（"可以游玩的最高周目数"），而不是"1周目"。
##
## 实现约定：不使用 class_name，一律通过
##   const ProfileSummary = preload("res://core/profile_summary.gd")
## 引用。

const Almanac = preload("res://core/almanac.gd")
const ContentRegistry = preload("res://core/content_registry.gd")

## **教程关的显示前缀**（业主的规格：教程关是 `T-1` 这种形式）
const TUTORIAL_PREFIX := "T"


## ── 入口 ──────────────────────────────────────────────────────

## **存档栏左对齐那一段**（不含难度着色的部分由调用方拆开画）。
##
## 返回 `{"name": 档案名, "progress": 进度文字}`：
## `progress` 就是要用**难度颜色**画的那一段（`(1-3)` 或 `(2周目)`）。
##
## ⚠ 第 59 轮：**`name` 末尾带一个空格** —— 业主要求
##   *"`(X周目)` 或 `(X-X)` 和玩家的存档名称之前应当有一个空格"*。
##   那个空格放在**名字这一侧**（而不是进度段的前面），因为进度段是要单独
##   用难度颜色画的：空格跟着名字走，颜色切换时它不会跟着变色。
##
## `campaign` = 关卡表（可以为空 -> 只显示档案名）。
## `profile` = 这个档案（`core/player_profile.gd`）。
static func left_text(profile, campaign) -> Dictionary:
	var name_text := ""
	var progress_text := ""
	if profile != null:
		name_text = String(profile.name)
		progress_text = progress_label(profile, campaign)
		if progress_text != "":
			name_text += " "
	return {"name": name_text, "progress": progress_text}


## **进度那一段**（`(1-3)` 或 `(2周目)`；没有可显示的 -> 空串）。
##
## ⚠ 第 59 轮：**周目也要用半角括号括起来**（业主：*"「X周目」也应当有半角括号括起来"*）——
##   于是两种情况的口径统一成 `(X-X)` / `(X周目)`。
static func progress_label(profile, campaign) -> String:
	if profile == null or campaign == null:
		return ""
	# 全部通关 -> 显示"X周目"
	if _all_cleared(profile, campaign):
		return loop_label(profile, campaign)
	# 否则显示"最新已解锁的那一关"
	var level = _latest_unlocked_level(profile, campaign)
	if level == null:
		return ""
	return "(%s)" % level_label(level)


## **关卡的显示名**（教程关 `T-1`；正式关 `1-3`）。
static func level_label(level) -> String:
	if level == null:
		return ""
	var id_text := String(level.id)
	var cut := id_text.rfind("_")
	if cut < 0:
		return id_text
	var scene := id_text.substr(0, cut)
	var number := id_text.substr(cut + 1)
	# 教程关：场景部分是 "tutorial" -> 显示成 "T"
	if scene == "tutorial":
		scene = TUTORIAL_PREFIX
	return "%s-%s" % [scene, number]


## **周目文字**（`(2周目)`）。
##
## ⚠ 第 59 轮：**带半角括号**（业主要求，与 `(1-3)` 的口径统一）。
##
## X = **玩家目前可以游玩的最高周目数** = 已通关的周目数 + 1
## （还没通关 = 1 周目；刚通关一周目 = 2 周目 —— 业主要的就是后者）。
static func loop_label(profile, campaign) -> String:
	return "(%d周目)" % playable_loop(profile, campaign)


## **玩家目前可以游玩的最高周目数**（还没通关 = 1）。
##
## ⚠ 目前的实现：**冒险模式（正式关）的通关次数**。
##   一周目 = 把所有正式关打通一遍；打通之后"可以玩的最高周目数"变成 2。
##   档案里的 `cleared_levels` 只记"这一关通没通过"（不分周目），
##   所以在"能分周目记录"之前，这里用**已通关的正式关数量**推算：
##   全通关 = 1 周目已过 -> 现在能玩 2 周目。
static func playable_loop(profile, campaign) -> int:
	if profile == null or campaign == null:
		return 1
	if not _all_cleared(profile, campaign):
		return 1
	return 2


## **奖杯数**（玩家已拿到的）。
##
## 业主要求右对齐显示"奖杯数/最大奖杯数" —— 奖杯系统**尚未实装**（成就功能
## 在主菜单里还是占位）。因此这里的判据是**图鉴里已解锁的条目数**：
## 每解锁一个图鉴条目 = 拿一枚奖杯。这是最贴近"奖杯"含义、且**现在就有意义**的
## 口径（玩家解锁了植物 / 僵尸 / 场景 / 增益 = 收集进度）。
static func trophy_count(profile) -> int:
	if profile == null:
		return 0
	var count := 0
	# 植物：图鉴里已解锁的（`unlock_all_plants()` = 全部解锁 = 空名单）
	var unlocked := 0
	if profile.has_method("unlocked_plant_ids"):
		var ids: Array = profile.unlocked_plant_ids()
		unlocked = maxi(0, ContentRegistry.plant_ids().size() - ids.size())
	count += unlocked
	# 增益：同上（`unlocked_perks` 是字典，**空 = 全部已解锁**）
	var perks_total := Almanac.category_total(Almanac.CATEGORY_PERKS)
	if perks_total > 0:
		var locked_perks := 0
		if "unlocked_perks" in profile:
			var perks: Dictionary = profile.unlocked_perks
			# 非空名单 = "只解锁了这些"，其余算没解锁
			if not perks.is_empty():
				locked_perks = maxi(0, perks_total - perks.size())
		count += locked_perks
	return count


## **最大奖杯数**（全部条目都解锁 = 满杯）。
static func trophy_max() -> int:
	return ContentRegistry.plant_ids().size() \
		+ Almanac.category_total(Almanac.CATEGORY_PERKS)


## **右对齐那一段**（`0/0` —— 奖杯数 / 最大奖杯数）。
static func right_text(profile) -> String:
	return "%d/%d" % [trophy_count(profile), trophy_max()]


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 冒险模式（**正式关**，不含教程关）是不是全通关了。
static func _all_cleared(profile, campaign) -> bool:
	var total := 0
	for index in campaign.level_count():
		var level = campaign.level_at(index)
		if level == null:
			continue
		if campaign.is_tutorial(index):
			continue
		total += 1
		if not profile.is_cleared(level.id):
			return false
	return total > 0


## **最新已解锁的那一关**（第一个未通关的；若它没解锁则取最后一个已解锁的）。
static func _latest_unlocked_level(profile, campaign):
	var first_uncleared = null
	var last_unlocked = null
	for index in campaign.level_count():
		var level = campaign.level_at(index)
		if level == null:
			continue
		var cleared: bool = profile.is_cleared(level.id)
		if not cleared and first_uncleared == null:
			first_uncleared = level
		if cleared:
			last_unlocked = level
	# 优先"第一个未通关的"（那正是玩家下一步要打的）
	if first_uncleared != null:
		return first_uncleared
	return last_unlocked
