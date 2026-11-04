extends RefCounted

## **玩家进度的推进规则**（第 58 轮新增）：谁在什么时刻解锁什么。
##
## ── 它解决什么问题 ──────────────────────────────────────────────
##   业主第 58 轮一次性引入了**七种解锁**（植物 / 功能 / 增益 / 僵尸 / 图鉴条目 / 正式冒险 /
##   货币），而它们分别由三个不同的时机触发：
##
##   | 时机 | 触发什么 | 落点 |
##   |---|---|---|
##   | **新建存档** | 只有豌豆射手 + 什么都不解锁 | `PlayerProfile.create()` |
##   | **解锁一关**（不是通关） | 该关会出的**全部僵尸**、该关的**场景** | `on_level_unlocked()` |
##   | **通关一关** | 关卡数据里写的**通关奖励** | `on_level_cleared()` |
##
##   如果这三条各写一遍"读档案 -> 改字段 -> 落盘"，那么"解锁了什么"就有三个出处，
##   而业主的规则是**跨三条**的（例如"僵尸在解锁关卡时解锁，但植物在通关时解锁"）。
##   本文件把它们收成**三个入口 + 一份清单**，于是：
##   * 界面与玩法只调本文件，不直接改档案字段；
##   * `--verify` 能拿 `ALL_FEATURES` 逐条核对；
##   * 将来加"升级解锁"之类的第四种时机，只需再加一个入口。
##
## ## 明确不做的事 ────────────────────────────────────────────────
##   本文件**不认识关卡表**（`CampaignData`）与档案（`PlayerProfile`）：两者都由调用方传入，
##   因此它可以被无头自测直接调用（传假档案 / 假关卡数据）。
##
## 实现约定：不使用 class_name，一律通过
##   const Progression = preload("res://core/progression.gd")
## 引用。

const Unlocks = preload("res://core/unlocks.gd")
const LevelReward = preload("res://core/data/level_reward.gd")
const ContentRegistry = preload("res://core/content_registry.gd")
const AlmanacRegistry = preload("res://core/almanac_registry.gd")

## 全部功能记号（`--verify` 遍历它；见 `core/unlocks.gd::ALL`）
const ALL_FEATURES: Array[StringName] = Unlocks.ALL


# ---------------------------------------------------------------------------
# 解锁一个关卡时（业主第 58 轮：僵尸与场地都是"解锁关卡"那一刻解锁的）
# ---------------------------------------------------------------------------
##
## ── 业主要求（原文）──────────────────────────────────────────────
##   僵尸：*"当玩家解锁一个新的关卡时，这个新关卡会出的所有种类的僵尸都会被解锁为
##   玩家可查看"*
##   场地：*"已经解锁可查看的场地（未解锁的场地在图鉴里置灰……）"*
##
## ## 为什么**僵尸**跟着"解锁关卡"而不是"通关" ────────────────────
##   业主要求的是"**当玩家解锁一个新的关卡时**"—— 也就是玩家**看到**这一关会出
##   哪些怪的那一刻（选关界面已经能看到下一关的名字，但还没进去）。
##   若改成"通关才解锁"，玩家在选关界面看到的"下一关"就无法提前预告它的怪，
##   与"图鉴是给玩家做决策用的"这个目的相悖。
##   ⚠ 因此调用点是**关卡从"锁定"变成"可玩"的那一刻**，而不是通关那一刻。
##
## ## 为什么**场地**也是这一层 ────────────────────────────────────
##   业主要求里没有单独说场地的解锁时机，只说"未解锁的场地在图鉴里置灰"。
##   场地是**关卡地图本身**（草坪 / 房屋 / 雾 / 小推车通道），玩家看到"这一关是草坪地图"
##   就等于看到了草坪 —— 因此它与僵尸**同一时机**解锁，判据也同一套（这一关的地图类型）。
##
## `profile` = 玩家档案；`level` = `LevelData`；`campaign` = `CampaignData`（可为 null）。
##
## 返回**这次新解锁了什么**（`{plants:[], features:[], perks:[], zombies:[], scenes:[]}`），
## 供战斗层打印调试读数与将来的"解锁提示"用（幂等：重复调用第二次返回全空数组）。
static func on_level_unlocked(profile, level, campaign = null) -> Dictionary:
	var result := _empty_result()
	if profile == null or level == null:
		return result
	# ① 僵尸：这一关**实际会出的**那些（`unlocked_zombies()` —— 由波次的解锁累积推导）。
	#
	# ⚠ **为什么用 `unlocked_zombies()` 而不是 `spawnable_zombies()`**（第 58 轮自测抓到）：
	#   `spawnable_zombies()` 回答的是"这一关**允许**谁出场"= 在册 ∧ 未被 `banned_zombies` 禁掉。
	#   而**没有写 `banned_zombies` 的关卡**（绝大多数关卡都不写）会让它返回**全部九种僵尸** ——
	#   于是"解锁教程-1"会把读报僵尸、滑板小鬼、铁桶……**一次性全部解锁为可查看**，
	#   与业主"当玩家解锁一个新的关卡时，这个新关卡**会出的**所有种类的僵尸"完全不符。
	#   `unlocked_zombies()` 走的是出怪队列的累积规则（先解锁后锁定、按 id 去重），
	#   它回答的正是"**这一关真的会出哪些**"—— 与业主要的判据一字对应。
	#   ⚠ 它按**这一局的难度**推导（默认 `LevelData.active_difficulty()`），
	#     因此"简单难度不解锁路障僵尸"这类按难度解锁的写法同样正确。
	#
	# 然后**再减一遍** `banned_zombies`：`unlocked_zombies()` 自己已经减过一次，
	# 这里多减一次是为了"波次解锁了但本关禁掉"那种写法也不至于解锁（第 44 轮的语义）。
	if level.has_method("unlocked_zombies"):
		for zombie in level.unlocked_zombies():
			var id_text := _id_of(zombie)
			if id_text == "":
				continue
			if level.has_method("is_zombie_banned") and level.is_zombie_banned(zombie):
				continue
			if profile.set_zombie_unlocked(id_text, true):
				result["zombies"].append(id_text)
	# ①b **旗帜僵尸**：业主第 58 轮"**教程-2开始有旗帜波（大波），并开始出旗帜僵尸**"。
	#
	# ⚠ 它**不出现在 `unlocked_zombies()` 里** —— 波次数据从没有 `unlock` 过它，
	#   它是由**旗帜波的缺额外出怪**带出来的（`LevelData.flag_default_extra_spawns()`，
	#   业主第 29 轮定的缺省规则"旗帜波为一个旗帜僵尸"）。
	#   判据因此是"**这一关有没有旗帜波**"，而不是"波次里有没有解锁它"。
	#   ⚠ 没写 `default_flag_extra_spawns` 时 `flag_default_extra_spawns()` 返回业主的缺省值，
	#     因此这一段对**所有有旗帜波的关卡**都成立（不需要每关重复登记）。
	# ⚠ 直接读 `level.waves` 而**不用 `has_method("waves")`** ——
	#   `waves` 是 `@export var`（**属性**）而不是函数，`has_method()` 对属性**永远返回 false**，
	#   于是这一整段会被静默跳过（`has_method` 只认 `func`）。第 58 轮自测抓到的就是这个。
	#   `null` 保护即可（替身关卡可能没有 waves）。
	for wave in level.waves:
		if wave == null or not bool(wave.is_flag_wave):
			continue
		for entry in level.flag_default_extra_spawns():
			if not (entry is Dictionary):
				continue
			var flag_zombie = ContentRegistry.resolve_zombie(
				entry.get("zombie") if entry.get("zombie") != null else entry.get("zombie_id"))
			var flag_text := _id_of(flag_zombie)
			if flag_text == "" or profile.is_zombie_unlocked(flag_text):
				continue
			if profile.set_zombie_unlocked(flag_text, true):
				result["zombies"].append(flag_text)
	# ② 场地：这一关的**地图类型**对应的图鉴场景条目。
	#   判据 = `MapTypes` 里的 `almanac_entry_id()`（草坪 -> `lawn`）；
	#   认不出地图类型时按"什么都不解锁"处理（不猜）。
	if campaign != null and campaign.has_method("scenes_of_level"):
		for scene_id in campaign.scenes_of_level(level):
			var scene_text := String(scene_id).strip_edges()
			if scene_text != "" and profile.set_almanac_entry_unlocked(scene_text, true):
				result["scenes"].append(scene_text)
	return result


# ---------------------------------------------------------------------------
# 通关一关时（奖励由关卡数据定义）
# ---------------------------------------------------------------------------
##
## `first_time` = 这是**第一次**通关这一关吗（`profile.is_cleared()` 在记通关**之前**的答案）。
## 它决定发哪一份奖励（首次 / 重复，二者互斥 —— 见 `LevelReward` 的说明）。
##
## 返回这一趟**实际新解锁了什么**（与 `on_level_unlocked()` 同一形状），
## 于是"解锁提示"这一层将来只要读一个结构。
static func on_level_cleared(profile, level, first_time: bool) -> Dictionary:
	var result := _empty_result()
	if profile == null or level == null:
		return result
	if not level.has_method("resolved_first_clear_rewards"):
		return result
	var rewards: Array = level.resolved_first_clear_rewards() if first_time \
		else level.resolved_repeat_clear_rewards()
	for reward in rewards:
		_apply_reward(profile, reward, result)
	# 僵尸：这一关**实际会出的**那些也在通关这一刻确保解锁一次。
	#
	# ⚠ 为什么已经有 `on_level_unlocked()` 了还要在这里再兜一次：
	#   那一条由"关卡从锁定变成可玩"驱动，而**第一关永远是可玩的**（`CampaignData`
	#   的规则："第一关永远能玩"），因此它**从来没有触发过** `on_level_unlocked()`。
	#   若不在这里兜底，新玩家通关教程-1 之后图鉴里仍然一只僵尸都看不到。
	if level.has_method("unlocked_zombies"):
		for zombie in level.unlocked_zombies():
			var id_text := _id_of(zombie)
			if id_text != "" and profile.set_zombie_unlocked(id_text, true):
				result["zombies"].append(id_text)
	return result


## **把一条奖励落到档案上**（`on_level_cleared()` 的逐条落点）。
##
## ⚠ **幂等**：已经解锁过的东西不再重复写（返回值是"这次是否真的新解锁了"），
##   于是重玩一关不会把解锁提示重复弹一遍。
static func _apply_reward(profile, reward, result: Dictionary) -> void:
	if reward == null:
		return
	if not reward.has_method("is_applicable") or not reward.is_applicable():
		return
	var id_text := String(reward.target_id).strip_edges()
	if id_text == "":
		return
	match reward.kind_of():
		LevelReward.KIND_PLANT:
			if profile.set_plant_unlocked(id_text, true):
				result["plants"].append(id_text)
		LevelReward.KIND_FEATURE:
			# `feature` 会**连带**解锁它对应的那条图鉴增益
			#（铲子 / 割草机 / 叶绿素 —— 业主第 58 轮要求它们"做成一个增益放到图鉴里"）。
			if profile.unlock_feature(id_text):
				result["features"].append(id_text)
			var perk_id := Unlocks.perk_id_of(id_text)
			if perk_id != &"" and profile.set_perk_unlocked(perk_id, true):
				result["perks"].append(String(perk_id))
		LevelReward.KIND_PERK:
			# ⚠ **种类纠正**：这一条是按 id 猜成 `perk` 的，但若它其实是一个
			#   **功能**（关卡文件写 `"mower"`），应当走功能那条路（连带解锁图鉴增益）。
			#   `_reward_from_id()` 已经优先判过功能了，这里再判一次是为了兼容
			#   "资源数组里手工指定了 `kind = perk` 但 target 是功能记号"的写法。
			if Unlocks.is_valid(id_text):
				if profile.unlock_feature(id_text):
					result["features"].append(id_text)
				var perk_id := Unlocks.perk_id_of(id_text)
				if perk_id != &"" and profile.set_perk_unlocked(perk_id, true):
					result["perks"].append(String(perk_id))
				return
			if profile.set_perk_unlocked(id_text, true):
				result["perks"].append(id_text)
		_:
			pass


# ---------------------------------------------------------------------------
# 内部小工具
# ---------------------------------------------------------------------------

static func _empty_result() -> Dictionary:
	return {"plants": [], "features": [], "perks": [], "zombies": [], "scenes": []}


## 资源 / 字符串都能变成 id 字符串（认不出的返回空串）
static func _id_of(value) -> String:
	if value == null:
		return ""
	if value is StringName or value is String:
		return String(value).strip_edges()
	if value is Resource:
		if "id" in value:
			return String(value.id).strip_edges()
	return ""


## **这一关会出的僵尸 id 名单**（`--verify` 核对奖励表时用；界面提示也读它）
static func zombie_ids_of(level) -> Array:
	var result: Array = []
	if level == null or not level.has_method("spawnable_zombies"):
		return result
	for zombie in level.spawnable_zombies():
		var id_text := _id_of(zombie)
		if id_text != "" and not result.has(id_text):
			result.append(id_text)
	return result


## 调试读数
static func describe() -> String:
	return "progression: features=%d" % ALL_FEATURES.size()