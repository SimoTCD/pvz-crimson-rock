extends RefCounted

## **一个玩家档案**（第 33 轮新增，路线图 F1）。
##
## ── 业主第 33 轮给的模型（原话要点）────────────────────────────
##   *"这里的存档是指**玩家档案**，储存的是玩家进度。一个玩家档案下可以储存**任意数量**的
##   游戏进度。玩家档案数量**不设上限**。"*
##
##   于是本工程分两层，名字沿用业主的叫法：
##
##   | 层 | 是什么 | 存在哪 |
##   |---|---|---|
##   | **玩家档案**（`PlayerProfile`，本文件） | 一个玩家：他的名字 + **他的设置** + **他的全部游戏进度** | `user://saves/profile_<id>.json` |
##   | **游戏进度**（run，本文件里的字典） | "某一关玩到一半 / 玩过了"这一条记录 | 上面那个文件里的 `runs` 数组的一项 |
##
##   ⚠ 业主明确："我倾向于**设置项目记录在玩家进度里**" —— 因此本工程的设置是
##   **每个档案各一份**（`GameSettings` 只是它在内存里的活动副本，落盘由本文件负责）。
##
## ── 一条"游戏进度"里有什么 ──────────────────────────────────
##   ```
##   { "id": "r...", "level_id": "level_1", "level_path": "res://data/levels/level_1.tres",
##     "difficulty": "normal",  # 本局锁定的难度（第 32 轮的规则：进关那一刻定死）
##     "created_at": <unix>, "updated_at": <unix>,
##     "cleared": false,        # 这一条进度是不是已经通关了
##     "play_count": 1 }
##   ```
##   "继续冒险" = **最近更新的那条进度**（`latest_run()`）。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   不认识界面、不认识关卡表（`CampaignData`）、不拼给玩家看的句子
##   （"第 1 关"那种文案由界面层拼，因为那要读关卡表）。
##
## ⚠ 本文件里**不能用 `preload("res://core/player_profile.gd")` 引用自己**（循环引用），
##   因此"新建一个自己"一律写 `new()`（GDScript 4 允许在静态函数里这样调用本类构造）。
##
## 实现约定：不使用 class_name，其它文件一律通过
##   const PlayerProfile = preload("res://core/player_profile.gd")
## 引用。

const SaveStore = preload("res://core/save_store.gd")
## 第 57 轮：存档栏要用"这个档案的难度"决定颜色
const Difficulty = preload("res://core/difficulty.gd")

## 档案文件里的结构版本（与 SaveStore 的 `format` 是两件事：这里是"档案内容"的版本）
const CONTENT_VERSION := 1

## 玩家名字的长度上限（避免有人贴一整篇文本进存档文件）
const MAX_NAME_LENGTH := 12

var id: String = ""
var name: String = ""
var created_at: int = 0
var last_used_at: int = 0
## 这个档案的**玩家设置**（字典，键见 `core/game_settings.gd` 的 `to_dict()`）
var settings: Dictionary = {}
## **全部游戏进度**（数组，顺序 = 创建顺序；最近动过的会被挪到末尾）
var runs: Array = []
## 通关过的关卡（`level_id` -> true）。与 `runs` 分开存，因为"哪一关通关了"是
## 关卡选择 / 进度显示要问的最常见问题，不该每次去遍历全部进度。
var cleared_levels: Dictionary = {}
## **上一次在选卡界面里选了什么**（第 42 轮新增，业主明确要求"这个可以存储在玩家进度里"）。
## 形状：`{"plants": ["sunflower", "peashooter", ...], "special_plants": ["cherrybomb"]}`
## —— 存的是**植物资源的 `id`**（`StringName` 转成 `String`，JSON 只认字符串），
## 因为存 `res://...` 路径会把"数据文件搬家"变成"存档失效"。
##
## ⚠ 它是"这个玩家的习惯"而非"这一局的设置"，因此住在**玩家档案**里
##   （与 `settings` 并列）；"要不要自动重复它"那个开关才是设置
##   （`GameSettings.repeat_last_seed_selection`）。
var last_seed_selection: Dictionary = {}

## **玩家解锁了哪些植物**（第 44 轮新增；`植物 id` -> true）。
##
## ── 为什么第 44 轮才需要它 ──────────────────────────────────
##   业主第 44 轮：*"原则上，所有关卡都能直接使用所有的植物，**只要玩家已经解锁了
##   这个植物**且这个植物不是融合植物且没有在本关中被禁用。"*
##
##   而在这之前，"玩家解锁了什么"这件事**没有出处** —— 它是靠每个关卡的
##   `available_plants` 间接表达的（那一关列了谁，玩家就能带谁）。第 44 轮把两者拆开：
##     · **解锁**（本字段）：玩家进度的一部分，住在玩家档案里、跟着存档走；
##     · **这一关有哪些**（`LevelData.available_plant_list()`）：由"在册内容 +
##       本字段 + 本关禁用名单"算出来。
##
## ── ⚠ 空字典 = **全部已解锁**（缺省，也是目前唯一会出现的状态）────
##   目前游戏里**还没有**任何"解锁植物"的入口（升级 / 商店 / 关卡奖励都还没做），
##   因此缺省必须是"全都解锁"，否则这一拆分会让所有玩家突然少掉植物。
##   将来做解锁时只需要往这里写 id：`{"peashooter": true}`（一旦非空，
##   判据就变成"名单里有没有它"）。
var unlocked_plants: Dictionary = {}


## **玩家解锁了这一株吗**（**唯一**判据；`LevelData._is_plant_unlocked()` 调它）。
##
## 空字典 = 全部已解锁（见字段说明）。
func is_plant_unlocked(plant_id) -> bool:
	if unlocked_plants.is_empty():
		return true
	return bool(unlocked_plants.get(String(plant_id), false))


## 解锁 / 锁定一株植物（`unlocked_plants` 非空之后才开始按名单判定）。
##
## ⚠ 从"空（= 全部解锁）"变成"非空"的那一次**会静默锁掉其余所有植物** ——
##   这是将来做解锁系统时必须显式处理的迁移（先 `unlock_all_plants()` 铺一遍），
##   因此这里把这个陷阱写在注释里，而不是让调用方自己踩。
func set_plant_unlocked(plant_id, value: bool) -> void:
	var id_text := String(plant_id)
	if id_text == "":
		return
	if value:
		unlocked_plants[id_text] = true
	else:
		unlocked_plants.erase(id_text)


## 把"全部已解锁"这个缺省表达出来（清空名单）
func unlock_all_plants() -> void:
	unlocked_plants.clear()


## 调试读数：解锁名单（空 = 全部）
func unlocked_plant_ids() -> Array:
	var result: Array = unlocked_plants.keys()
	result.sort()
	return result


## ── **图鉴的增益（Perk）状态**（第 53 轮新增）───────────────────
##
## 图鉴的第四个分类「增益」里，玩家可以浏览并**启用 / 禁用**已经解锁的增益。
## 增益本体是 `data/codex/*.tres`（`kind = &"perk"`），而"玩家选了什么"必须
## 跟着存档走，因此住在这里。两个字段与植物解锁是**同一套口径**：
##
##   * `unlocked_perks`：空字典 = **全部已解锁**（目前没有解锁入口，与
##     `unlocked_plants` 完全一样；将来做解锁时往这里写 id 即可）。
##   * `perk_states`：玩家**手动切换过**的状态（`id` -> true / false）。
##     不在表里的条目用数据自己的 `perk_enabled_by_default` —— 于是"玩家没动过"
##     与"玩家主动选成了与缺省值相同"是两件事：前者跟着数据走，后者不受
##     以后改数据缺省值的影响。写入时若与缺省值相同就**删掉覆盖项**
##     （见 `set_perk_enabled()`），避免表里堆满无意义的记录。

## 玩家解锁了哪些增益（`perk id` -> true；**空 = 全部已解锁**）
var unlocked_perks: Dictionary = {}
## 玩家手动切换过的增益状态（`perk id` -> true / false；不在表里 = 用数据缺省）
var perk_states: Dictionary = {}


## ── **正式冒险关卡解锁**（第 54 轮新增）─────────────────────────
##
## 业主要求（第 54 轮）：*"为此需要在玩家档案中新增一个布尔值型变量：已解锁正式冒险关卡。
## 如果玩家不选择跳过教程关而是直接进入教程关，那么玩家直到通关教程关之前都不会解锁
## 正式冒险关卡，因此不能进入选关。"*
##
## 规则（设计文档 11.14）：
##   * 缺省 **false**；
##   * **通关教程关的最后一把**（`CampaignData.is_last_tutorial_level()`，在
##     `battle.gd::_show_victory()` 里挂钩）-> true；
##   * **跳过教程关**（首次进入冒险时的询问界面选「跳过教程」，或设置面板的
##     「跳过教程关」开关，都走 `apply_tutorial_skip()`）-> true；
##   * 只有它为 true 时，「继续冒险」按钮才可能进入**选关界面**（还要玩家设置里
##    打开了「继续冒险时 -> 进入选关界面」，见 `GameSettings.continue_goes_to_level_select`）。
var formal_adventure_unlocked: bool = false


## ── **货币（F4 预留，第 54 轮新增）**────────────────────────────
##
## 业主要求（第 54 轮）：选关界面上显示玩家的货币数量，**前提是玩家已经解锁货币系统**。
## 货币系统本身属于路线图 F4（本轮不做），因此这里只放**两个预留字段 + 两个解锁开关**：
## 每项货币都是"解锁之后才显示"。将来做 F4 时直接复用这四个字段，选关界面一行代码
## 都不用改（唯一读取点 = 下面的四个访问器）。
var coins: int = 0
var coins_unlocked: bool = false
var gems: int = 0
var gems_unlocked: bool = false


## 正式冒险关卡解锁了吗（选关界面的准入判据；见上面字段说明）
func is_formal_adventure_unlocked() -> bool:
	return formal_adventure_unlocked


## 解锁正式冒险关卡（幂等）
func unlock_formal_adventure() -> void:
	formal_adventure_unlocked = true


## **跳过教程关**（首次询问界面与设置开关的**同一个落点**）。
##
## 做两件事：
##   ① 把每个教程关标记为**已通关**（`record_clear()`：有未通关的进度就把它标成已通关，
##      没有进度就只记 `cleared_levels`）—— 于是"跳过"之后，选关界面里教程关显示为已通关、
##      "继续冒险"直接奔下一关，**下游每一条规则都不需要为"跳过"开特例**；
##   ② 解锁正式冒险关卡。
##
## `tutorial_ids` 由调用方从 `CampaignData.tutorial_ids()` 取（本文件不认识关卡表）。
func apply_tutorial_skip(tutorial_ids: Array) -> void:
	for level_id in tutorial_ids:
		var id_text := String(level_id)
		if id_text == "":
			continue
		record_clear(StringName(id_text))
	unlock_formal_adventure()


## **把这个档案变成"全解锁"**（第 57 轮：调试开关开启时新建的档案用它）。
##
## 业主要求：*"显示且启用一个额外的按钮，可以用来新建一个所有内容都已经解锁、
## 所有关卡都已经解锁并通关了的存档。"*
##
## 做四件事：
##   ① **植物全解锁**（`unlock_all_plants()`：清空"未解锁名单"= 全部已解锁）；
##   ② **增益全解锁**（`unlock_all_perks()`：同上）；
##   ③ **正式冒险解锁**（`unlock_formal_adventure()`）；
##   ④ **所有关卡标记为已通关**（`level_ids` 是关卡表里的全部关卡 id）。
##
## ⚠ **本函数不认识关卡表**（`level_ids` 由调用方从 `CampaignData` 取）——
##   档案这一层只管"把这些 id 标记成已通关"，不关心关卡从哪来。
## ⚠ **僵尸没有"解锁"概念**（图鉴里的僵尸条目本来就是全部可见的），
##   因此"所有内容都已解锁"指的是植物与增益这两样有解锁名单的东西。
func unlock_everything(level_ids: Array) -> void:
	unlock_all_plants()
	unlock_all_perks()
	unlock_formal_adventure()
	for level_id in level_ids:
		var id_text := String(level_id)
		if id_text == "":
			continue
		record_clear(StringName(id_text))


## **这个档案的难度**（第 57 轮：存档栏要用它决定进度文字的颜色）。
##
## ⚠ 难度**跟着存档走**（业主第 57 轮：*"难度和现在一样保持跟随存档"*），
##   因此它住在 `settings.global_difficulty` 里 —— 那是这个档案**唯一**的设置项。
## ⚠ 读不到 / 不认识时退回**普通难度**（黄），不报错。
func difficulty_for_display() -> StringName:
	var raw = settings.get("global_difficulty", null)
	if raw == null:
		return Difficulty.NORMAL
	return Difficulty.normalize(raw)


## 金币数量（F4 预留；解锁开关见 `coins_unlocked`）
func coin_count() -> int:
	return coins


## 宝石数量（F4 预留；解锁开关见 `gems_unlocked`）
func gem_count() -> int:
	return gems


## 玩家解锁了这一条增益吗（空字典 = 全部已解锁；与 `is_plant_unlocked()` 同口径）
func is_perk_unlocked(perk_id) -> bool:
	if unlocked_perks.is_empty():
		return true
	return bool(unlocked_perks.get(String(perk_id), false))


## 解锁 / 锁定一条增益（`unlocked_perks` 非空之后才开始按名单判定）
func set_perk_unlocked(perk_id, value: bool) -> void:
	var id_text := String(perk_id)
	if id_text == "":
		return
	if value:
		unlocked_perks[id_text] = true
	else:
		unlocked_perks.erase(id_text)


## 把"全部已解锁"这个缺省表达出来（清空名单）
func unlock_all_perks() -> void:
	unlocked_perks.clear()


## **这一条增益现在是启用还是禁用**（图鉴与将来的玩法共用这**一个**判据）。
##
## `default_value` = 数据里的缺省状态（`CodexEntry.perk_enabled_by_default`）：
## 玩家手动切换过就用玩家的选择，否则用缺省值。
func perk_enabled(perk_id, default_value: bool = false) -> bool:
	var id_text := String(perk_id)
	if perk_states.has(id_text):
		return bool(perk_states[id_text])
	return default_value


## 启用 / 禁用一条增益。
##
## `default_value` 同上。⚠ **与缺省值相同时不写入覆盖项**：见字段说明 ——
## 否则"玩家从没动过"与"玩家主动选成缺省值"会混成同一种状态。
func set_perk_enabled(perk_id, value: bool, default_value: bool = false) -> void:
	var id_text := String(perk_id)
	if id_text == "":
		return
	if value == default_value:
		perk_states.erase(id_text)
	else:
		perk_states[id_text] = value


## 调试读数：玩家手动切换过状态的增益 id（排序后）
func perk_state_ids() -> Array:
	var result: Array = perk_states.keys()
	result.sort()
	return result


# ---------------------------------------------------------------------------
# 建 / 读 / 写
# ---------------------------------------------------------------------------

## 新档案（自动起名与时间戳）。`profile_name` 为空时叫「玩家」。
static func create(profile_name := ""):
	var profile = new()
	profile.id = _new_id()
	profile.name = sanitize_name(profile_name)
	if profile.name == "":
		profile.name = "玩家"
	profile.created_at = now_unix()
	profile.last_used_at = profile.created_at
	profile.settings = {}
	profile.runs = []
	profile.cleared_levels = {}
	profile.last_seed_selection = {}
	profile.unlocked_plants = {}
	profile.unlocked_perks = {}
	profile.perk_states = {}
	# 第 54 轮新增：正式冒险解锁 + 货币预留字段（旧存档没有它们 -> 缺省值）
	profile.formal_adventure_unlocked = false
	profile.coins = 0
	profile.coins_unlocked = false
	profile.gems = 0
	profile.gems_unlocked = false
	return profile


## 从 `id` 读一个档案。读不到 / 坏了时返回 **null**（调用方决定怎么办）。
static func load_by_id(profile_id: String):
	var data := SaveStore.read_json(file_name_for(profile_id))
	if data.is_empty():
		return null
	return from_dict(data)


static func from_dict(data: Dictionary):
	var profile = new()
	profile.id = String(data.get("id", ""))
	profile.name = sanitize_name(String(data.get("name", "")))
	if profile.name == "":
		profile.name = "玩家"
	profile.created_at = int(data.get("created_at", now_unix()))
	profile.last_used_at = int(data.get("last_used_at", profile.created_at))
	var raw_settings = data.get("settings", {})
	profile.settings = raw_settings if raw_settings is Dictionary else {}
	var raw_runs = data.get("runs", [])
	profile.runs = []
	if raw_runs is Array:
		for item in raw_runs:
			if item is Dictionary:
				profile.runs.append(_normalize_run(item))
	var raw_cleared = data.get("cleared_levels", {})
	profile.cleared_levels = {}
	if raw_cleared is Dictionary:
		for key in raw_cleared.keys():
			if bool(raw_cleared[key]):
				profile.cleared_levels[String(key)] = true
	profile.last_seed_selection = normalize_seed_selection(data.get("last_seed_selection", {}))
	profile.unlocked_plants = {}
	var raw_unlocked = data.get("unlocked_plants", {})
	if raw_unlocked is Dictionary:
		for key in raw_unlocked.keys():
			if bool(raw_unlocked[key]):
				profile.unlocked_plants[String(key)] = true
	# 图鉴的增益状态（第 53 轮）：两个可选字段，旧存档里没有它们 -> 用缺省
	profile.unlocked_perks = {}
	var raw_perks = data.get("unlocked_perks", {})
	if raw_perks is Dictionary:
		for key in raw_perks.keys():
			if bool(raw_perks[key]):
				profile.unlocked_perks[String(key)] = true
	profile.perk_states = {}
	var raw_perk_states = data.get("perk_states", {})
	if raw_perk_states is Dictionary:
		for key in raw_perk_states.keys():
			# 只认真正的布尔值（JSON 可能给出别的东西）
			var value = raw_perk_states[key]
			if value is bool:
				profile.perk_states[String(key)] = value
	# 第 54 轮新增的四个字段：旧存档里没有 -> 用缺省（不坏档）
	profile.formal_adventure_unlocked = bool(data.get("formal_adventure_unlocked", false))
	profile.coins = int(data.get("coins", 0))
	profile.coins_unlocked = bool(data.get("coins_unlocked", false))
	profile.gems = int(data.get("gems", 0))
	profile.gems_unlocked = bool(data.get("gems_unlocked", false))
	return profile


func to_dict() -> Dictionary:
	var clean_runs: Array = []
	for run in runs:
		if run is Dictionary:
			clean_runs.append(_normalize_run(run))
	return {
		"content": CONTENT_VERSION,
		"id": id,
		"name": name,
		"created_at": created_at,
		"last_used_at": last_used_at,
		"settings": settings,
		"runs": clean_runs,
		"cleared_levels": cleared_levels,
		"last_seed_selection": normalize_seed_selection(last_seed_selection),
		"unlocked_plants": unlocked_plants,
		"unlocked_perks": unlocked_perks,
		"perk_states": perk_states,
		"formal_adventure_unlocked": formal_adventure_unlocked,
		"coins": coins,
		"coins_unlocked": coins_unlocked,
		"gems": gems,
		"gems_unlocked": gems_unlocked,
	}


## 落盘（把"这个档案现在是什么样"整份写下去）
func save() -> bool:
	last_used_at = now_unix()
	return SaveStore.write_json(file_name(), to_dict())


func file_name() -> String:
	return file_name_for(id)


static func file_name_for(profile_id: String) -> String:
	return "profile_%s.json" % profile_id


## 删掉这个档案的文件（索引由 `ProfileManager` 负责）
func delete_file() -> bool:
	return SaveStore.remove(file_name())


# ---------------------------------------------------------------------------
# 名字与时间
# ---------------------------------------------------------------------------

## 名字清洗：去掉首尾空白与换行、把连续空格压成一个、截断长度。
## **空名字返回空串**（由调用方决定兜底叫什么）。
static func sanitize_name(raw: String) -> String:
	var text := raw.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ")
	while text.contains("  "):
		text = text.replace("  ", " ")
	if text.length() > MAX_NAME_LENGTH:
		text = text.substr(0, MAX_NAME_LENGTH)
	return text


static func now_unix() -> int:
	return int(Time.get_unix_time_from_system())


## 时间戳 -> 给玩家看的短文本（本地时间，精确到分钟）。
## 为什么不用 `Time.get_datetime_string_from_unix_time()`：它带 "T" 与秒，行长没必要。
static func time_text(unix_time: int) -> String:
	if unix_time <= 0:
		return "—"
	var d := Time.get_datetime_dict_from_unix_time(unix_time)
	return "%04d-%02d-%02d %02d:%02d" % [
		int(d["year"]), int(d["month"]), int(d["day"]), int(d["hour"]), int(d["minute"])]


# ---------------------------------------------------------------------------
# 游戏进度（runs）
# ---------------------------------------------------------------------------

## **新建一条游戏进度**（"从头开始玩这一关"）并返回它。
##
## ⚠ 同一次会话里反复点"开始冒险"不该堆出十几条进度：因此若**已有一条同一关、
##   同一难度、且还没通关**的进度，就复用它（只更新 `updated_at` 与 `play_count`）。
##   已经通关的那条不会被复用 —— 玩家重玩同一关应该留下一条新进度（旧记录保留）。
func new_run(level_id: StringName, level_path: String, difficulty: StringName) -> Dictionary:
	var existing := find_open_run(level_id, difficulty)
	if not existing.is_empty():
		existing["updated_at"] = now_unix()
		existing["play_count"] = int(existing.get("play_count", 1)) + 1
		_sync_run(existing)
		return existing
	var run := {
		"id": _new_run_id(),
		"level_id": String(level_id),
		"level_path": level_path,
		"difficulty": String(difficulty),
		"created_at": now_unix(),
		"updated_at": now_unix(),
		"cleared": false,
		"play_count": 1,
	}
	runs.append(run)
	return run


## 某条进度被更新了之后把它挪到数组末尾 —— 数组顺序即"最近玩过的在后"，
## 于是 `latest_run()` 就是最后一项，不必每次排序。
func _sync_run(run: Dictionary) -> void:
	var index := runs.find(run)
	if index >= 0 and index != runs.size() - 1:
		runs.remove_at(index)
		runs.append(run)


## **最近更新的那条进度**（"继续冒险"用它）。没有则返回 `{}`。
func latest_run() -> Dictionary:
	for i in range(runs.size() - 1, -1, -1):
		var run = runs[i]
		if run is Dictionary:
			return run
	return {}


## 某一关最近的一条进度（没有则 `{}`）
func latest_run_of_level(level_id: StringName) -> Dictionary:
	for i in range(runs.size() - 1, -1, -1):
		var run = runs[i]
		if run is Dictionary and String(run.get("level_id", "")) == String(level_id):
			return run
	return {}


## 找"同一关 + 同一难度 + 还没通关"的那条进度（给 `new_run()` 复用）
func find_open_run(level_id: StringName, difficulty: StringName) -> Dictionary:
	for run in runs:
		if not (run is Dictionary):
			continue
		if bool(run.get("cleared", false)):
			continue
		if String(run.get("level_id", "")) != String(level_id):
			continue
		if String(run.get("difficulty", "")) != String(difficulty):
			continue
		return run
	return {}


## 按 id 找进度（没有则 `{}`）
func run_by_id(run_id: String) -> Dictionary:
	for run in runs:
		if run is Dictionary and String(run.get("id", "")) == run_id:
			return run
	return {}


## 删掉一条进度（返回是否真的删了）
func remove_run(run_id: String) -> bool:
	for i in runs.size():
		var run = runs[i]
		if run is Dictionary and String(run.get("id", "")) == run_id:
			runs.remove_at(i)
			return true
	return false


## **记一次通关**：把进度标成已通关，并记下"这一关通关过"。
func record_clear(level_id: StringName, run_id := "") -> void:
	var run := run_by_id(run_id) if run_id != "" else latest_run_of_level(level_id)
	if not run.is_empty():
		run["cleared"] = true
		run["updated_at"] = now_unix()
		_sync_run(run)
	cleared_levels[String(level_id)] = true


func is_cleared(level_id: StringName) -> bool:
	return bool(cleared_levels.get(String(level_id), false))


## 通关过的关卡数（进度显示用；⚠ **不是**"玩到第几关"）
func cleared_count() -> int:
	return cleared_levels.size()


# ---------------------------------------------------------------------------
# 上一次的选卡（第 42 轮）
# ---------------------------------------------------------------------------
#
# ── 业主第 42 轮的规格 ──────────────────────────────────────
#   *"一键重选上次的选择[这个可以存储在玩家进度里]"*；
#   *"如果玩家需要选择，那么系统自动重复玩家上一次的选卡（玩家应当可以在设置里
#   用开关启用或者禁用这个功能……）"*。
#
#   因此这里存两份**id 名单**（普通 / 奇兵各一份），而不是资源引用或路径：
#   它是"玩家上次挑了哪几株"，而"这一关能不能用它们"要等进关时才判
#   （见 `gameplay/battle/level_intro.gd` 的过滤规则）。

## 选卡名单里两个分组的键（= 两列卡槽的分组，见 `core/plant_types.gd::slot_group()`）
const SEED_GROUP_PLANTS := "plants"
const SEED_GROUP_SPECIAL := "special_plants"


## **记下这一次的选卡**（`plants` / `special_plants` 都是"植物 id 的列表"）。
##
## 传进来的东西一律经过 `normalize_seed_selection()` 归一，因此坏数据进不了存档。
func set_last_seed_selection(plants: Array, special_plants: Array) -> void:
	last_seed_selection = normalize_seed_selection({
		SEED_GROUP_PLANTS: plants,
		SEED_GROUP_SPECIAL: special_plants,
	})


## 上一次选卡里的某一组（返回 `Array[String]`，元素是植物 id；没存过就是空数组）
func last_seed_ids(group: String) -> Array:
	var clean: Dictionary = normalize_seed_selection(last_seed_selection)
	var raw = clean.get(group, [])
	return raw if raw is Array else []


## 存过选卡吗（两组**都**空 = 没存过 —— 玩家可能真的什么都没选，
## 但那种情况在选卡界面上不可能"确认"，因此它等价于"没有历史"）
func has_last_seed_selection() -> bool:
	return not last_seed_ids(SEED_GROUP_PLANTS).is_empty() \
		or not last_seed_ids(SEED_GROUP_SPECIAL).is_empty()


## **把一份选卡名单归一成"一定安全的形状"**（读存档、写存档、界面取用三处共用）。
##
## 判据：两个键一定存在、值一定是**去重后的非空字符串数组**；
## 认不出的键直接丢掉（存档文件是玩家能手改的文本）。
static func normalize_seed_selection(raw) -> Dictionary:
	var result := {SEED_GROUP_PLANTS: [], SEED_GROUP_SPECIAL: []}
	if not (raw is Dictionary):
		return result
	var data: Dictionary = raw
	for group in [SEED_GROUP_PLANTS, SEED_GROUP_SPECIAL]:
		result[group] = _id_list(data.get(group, []))
	return result


## 把一个"可能是任何东西"的值变成"去重后的非空字符串数组"。
##
## ⚠ **必须用 `str()` 而不是 `String()`**：GDScript 4 的 `String(42)` 会报
##   *"Invalid call. Nonexistent 'String' constructor"* 并**整条语句失效**
##   （自测里就是这样：一个数字混进名单，整份名单被清空）。
##   存档文件是玩家能手改的文本，"某一项是数字"是**预期之内**的脏数据。
##
## ⚠ 显式标类型（HANDOFF 4.5）：从 Variant / Dictionary 推断类型在本工程是错误。
static func _id_list(raw) -> Array:
	var result: Array = []
	if not (raw is Array):
		return result
	for item in (raw as Array):
		var text := str(item).strip_edges()
		if text == "" or result.has(text):
			continue
		result.append(text)
	return result


func run_count() -> int:
	return runs.size()


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 一条进度的字段归一（读旧文件时补齐缺的键，且**只保留认识的键**）
static func _normalize_run(raw: Dictionary) -> Dictionary:
	return {
		"id": String(raw.get("id", _new_run_id())),
		"level_id": String(raw.get("level_id", "")),
		"level_path": String(raw.get("level_path", "")),
		"difficulty": String(raw.get("difficulty", "normal")),
		"created_at": int(raw.get("created_at", now_unix())),
		"updated_at": int(raw.get("updated_at", raw.get("created_at", now_unix()))),
		"cleared": bool(raw.get("cleared", false)),
		"play_count": maxi(1, int(raw.get("play_count", 1))),
	}


## **id 生成器**（档案 id 与进度 id 共用同一套规则）。
##
## ⚠ 只用"时间戳"是不够的：自测里连续建两个档案/两条进度时，`now_unix()` 是**同一个值**，
##   于是两条进度拿到同一个 id —— 副作用是"已通关之后重玩会新开一条进度"那条断言失败
##   （新进度看起来还是旧那条）。因此再加一个**进程内的自增序号**：同一进程内绝不重复，
##   跨进程则由时间戳区分（存档是本地文件，不存在跨机器合并的问题）。
static var _seq: int = 0


static func _next_seq() -> int:
	_seq += 1
	return _seq


static func _new_id() -> String:
	return "p%d_%d" % [now_unix(), _next_seq()]


static func _new_run_id() -> String:
	return "r%d_%d" % [now_unix(), _next_seq()]


## 调试读数
func describe() -> String:
	return "profile %s(%s) runs=%d cleared=%d formal=%s coins=%d/%s gems=%d/%s" % [
		name, id, runs.size(), cleared_levels.size(), str(formal_adventure_unlocked),
		coins, str(coins_unlocked), gems, str(gems_unlocked)]
