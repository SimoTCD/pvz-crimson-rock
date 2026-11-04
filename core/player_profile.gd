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
## 第 58 轮：**玩法功能**的记号清单（铲子 / 割草机 / 叶绿素 / 奇兵栏 / 货币 / 图鉴 / 融合）
const Unlocks = preload("res://core/unlocks.gd")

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

## **上一次退出选关界面时所在的大场景**（第 62 轮新增，业主明确要求"选关界面应
## 记忆玩家上一次退出该界面时的场景并回到该场景，而非总是回到'教程'这个大场景"）。
## 形状：大场景的 `id`（`String`，如 `"tutorial"`；空串 = 没存过 -> 回落缺省场景）。
## —— 与 `last_seed_selection` 同思路：这是"这个玩家的习惯"而非"这一局的设置"，
##    因此住在玩家档案里、跟着存档走。读取方见 `ui/level_select_panel.gd`。
var last_level_select_scene: String = ""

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
## ## ⚠⚠ **第 58 轮：空字典不再是"全部已解锁"** ──────────────────────
##   业主要求：*"当一个新存档被创建时，玩家应当是除了豌豆射手之外，什么东西都没有
##   解锁的：所有植物（豌豆射手除外）都未解锁。"*
##
##   这与第 44 轮的缺省**正好相反**（那时缺省必须是"全都解锁"，否则所有玩家会突然少掉
##   植物 —— 那时游戏里也确实还没有任何解锁入口）。现在解锁入口由**关卡通关奖励**提供
##   （`core/data/level_reward.gd`），"空 = 全部已解锁"这个历史包袱可以撤掉了。
##
##   新的判据靠 `unlock_rules_version`：
##     * **0（旧存档）**：空字典 = 全部已解锁（第 44~57 轮的语义，逐字兼容旧档）；
##     * **1（新存档）**：名单即一切，空字典 = **一株都没解锁**。
##   旧存档**不会**因为这次改动突然少掉植物 —— 它仍然是"全解锁"，
##   而新档案按业主的要求只有豌豆射手。
var unlocked_plants: Dictionary = {}

## **解锁规则的版本**（第 58 轮新增；0 = 旧语义"空 = 全部解锁"，1 = 新语义"名单即一切"）。
##
## ⚠ 这是**迁移开关**，不是玩法参数：它只被 `is_plant_unlocked()` /
##   `is_perk_unlocked()` 读一次，用来区分"这一份档案是旧存档还是新档案"。
##   旧存档保持 0（= 全解锁，玩家不会因为升级游戏而丢掉已有的植物）。
@export var unlock_rules_version: int = 0

## 新规则下的版本号（第 58 轮）
const UNLOCK_RULES_PROGRESSIVE := 1

## 新存档里**唯一**解锁的那株植物（业主第 58 轮：*"除了豌豆射手之外，什么东西都没有解锁"*）。
const STARTER_PLANT_ID := &"peashooter"


## **玩家解锁了这一株吗**（**唯一**判据；`LevelData._is_plant_unlocked()` 调它）。
##
## 语义见 `unlocked_plants` 的说明：`unlock_rules_version` 为 0（旧存档）时，
## 空字典 = 全部已解锁；为 1（新存档）时名单即一切。
func is_plant_unlocked(plant_id) -> bool:
	if unlock_rules_version < UNLOCK_RULES_PROGRESSIVE:
		if unlocked_plants.is_empty():
			return true
		return bool(unlocked_plants.get(String(plant_id), false))
	return bool(unlocked_plants.get(String(plant_id), false))


## 解锁 / 锁定一株植物。**返回是否真的改动了**（已经解锁时再解锁返回 false）——
## `core/progression.gd` 用它判断"这次是不是新解锁的"（用来决定要不要弹解锁提示）。
func set_plant_unlocked(plant_id, value: bool) -> bool:
	var id_text := String(plant_id)
	if id_text == "":
		return false
	var was := bool(unlocked_plants.get(id_text, false))
	if value == was:
		return false
	if value:
		unlocked_plants[id_text] = true
	else:
		unlocked_plants.erase(id_text)
	return true


## 把"全部已解锁"这个缺省表达出来（**第 58 轮起它同时把规则切回旧语义**）。
##
## ⚠ 只有两个调用方：调试用的 `unlock_everything()` 与将来的"全解锁"作弊开关。
##   正常玩法**不应该**调它 —— 新存档的植物解锁应当由关卡奖励一笔一笔加。
func unlock_all_plants() -> void:
	unlocked_plants.clear()
	unlock_rules_version = 0


## 调试读数：解锁名单（空 = 全部）
func unlocked_plant_ids() -> Array:
	var result: Array = unlocked_plants.keys()
	result.sort()
	return result


## ── **图鉴的增益（Perk）状态**（第 53 轮新增）───────────────────
##
## 图鉴的第四个分类「增益」里，玩家可以浏览并**启用 / 禁用**已经解锁的增益。
## 增益本体是 `data/almanac/*.tres`（`kind = &"perk"`），而"玩家选了什么"必须
## 跟着存档走，因此住在这里。两个字段与植物解锁是**同一套口径**：
##
##   * `unlocked_perks`：空字典 = **全部已解锁**（目前没有解锁入口，与
##     `unlocked_plants` 完全一样；将来做解锁时往这里写 id 即可）。
##   * `perk_states`：玩家**手动切换过**的状态（`id` -> true / false）。
##     不在表里的条目用数据自己的 `perk_enabled_by_default` —— 于是"玩家没动过"
##     与"玩家主动选成了与缺省值相同"是两件事：前者跟着数据走，后者不受
##     以后改数据缺省值的影响。写入时若与缺省值相同就**删掉覆盖项**
##     （见 `set_perk_enabled()`），避免表里堆满无意义的记录。

## 玩家解锁了哪些增益（`perk id` -> true；**空 = 全部已解锁**，仅旧档案）
var unlocked_perks: Dictionary = {}
## 玩家手动切换过的增益状态（`perk id` -> true / false；不在表里 = 用数据缺省）
var perk_states: Dictionary = {}


# ---------------------------------------------------------------------------
# 第 58 轮：功能 / 僵尸 / 图鉴条目的解锁
# ---------------------------------------------------------------------------
#
# ── 为什么这三组字段的缺省与植物相反 ──────────────────────────────
#   植物在第 44~57 轮用"空名单 = 全部已解锁"（见 `unlocked_plants`），
#   那是因为当时**根本没有解锁入口**。现在有了（关卡通关奖励），
#   所以这三组的缺省必须是**"什么都没有"** —— 新存档就该是空的。
#   ⚠ 旧存档（`unlock_rules_version == 0`）不迁移到"部分解锁"：
#     业主第 58 轮只要求"**新**存档"的状态，旧存档继续全解锁（见下面的
#     `migrate_legacy_unlocks()`），避免升级游戏就把玩家已有的内容清空。

## **玩家已解锁的玩法功能**（`Unlocks` 记号 -> true）。
##
## 清单在 `core/unlocks.gd`（铲子 / 割草机 / 叶绿素 / 奇兵植物栏 / 货币 / 图鉴 / 融合）。
## ⚠ **缺省 = 未解锁**（没有"空 = 全部"这种特殊含义）——见上面的说明。
var unlocked_features: Dictionary = {}

## **玩家可以查看的僵尸**（`僵尸 id` -> true）。
##
## 业主要求：*"当玩家解锁一个新的关卡时，这个新关卡会出的所有种类的僵尸都会被解锁为
## 玩家可查看"；玩家没有解锁可查看的僵尸在图鉴里置灰，不可预览且不可被点击，
## 只让玩家知道"这里有个没被解锁的僵尸"，但玩家不知道具体是什么。"*
##
## ⚠ 注意最后半句：**图鉴不显示未解锁僵尸的名字与预览**，只显示"这里有一个"。
##   因此这一组字段**只被图鉴的置灰判据读**，界面任何地方都不该拿它取名字。
var unlocked_zombies: Dictionary = {}

## **玩家已解锁可查看的图鉴条目**（`data/almanac/*.tres` 的 `id` -> true）。
##
## 覆盖两类：**场景**（场地：草坪 / 房屋 / 雾 / 小推车通道……）与将来可能直接解锁的增益。
## 业主要求：*"已经解锁可查看的场地（未解锁的场地在图鉴里置灰，不可预览且不可被点击，
## 只让玩家知道"这里有个没被解锁的东西"，但玩家不知道具体是什么）"*
var unlocked_almanac_entries: Dictionary = {}


## **这个玩法功能解锁了吗**（**唯一**判据；界面与玩法都调它）。
##
## ⚠ **缺省 = 未解锁**：这是与植物相反的**故意**设计（见上面那组字段的说明），
##   因此这里**没有**"名单为空 = 全部已解锁"的分支。
##   旧档案靠 `migrate_legacy_unlocks()` 一次性铺满全部功能（见那里）。
func is_feature_unlocked(feature_id) -> bool:
	if unlock_rules_version < UNLOCK_RULES_PROGRESSIVE:
		# 旧档案：还没引入功能解锁时，游戏里这些功能全部是开着的
		return true
	var token := Unlocks.normalize(feature_id)
	if token == &"":
		return false       # 认不出的记号 = 未解锁（绝不猜）
	return bool(unlocked_features.get(String(token), false))


## 解锁一个玩法功能。**返回是否真的改动了**（幂等 —— `core/progression.gd` 靠它
## 判断"这次是不是新解锁的"）。
func unlock_feature(feature_id) -> bool:
	var token := Unlocks.normalize(feature_id)
	if token == &"":
		return false
	var id_text := String(token)
	var was := bool(unlocked_features.get(id_text, false))
	unlocked_features[id_text] = true
	return not was


## 这个僵尸可以查看了吗（图鉴判据；见 `unlocked_zombies` 的说明）
func is_zombie_unlocked(zombie_id) -> bool:
	if unlock_rules_version < UNLOCK_RULES_PROGRESSIVE:
		return true
	return bool(unlocked_zombies.get(String(zombie_id), false))


## 解锁一只僵尸的查看权。**返回是否真的改动了**（幂等）
func set_zombie_unlocked(zombie_id, value: bool = true) -> bool:
	var id_text := String(zombie_id).strip_edges()
	if id_text == "":
		return false
	var was := bool(unlocked_zombies.get(id_text, false))
	if value == was:
		return false
	if value:
		unlocked_zombies[id_text] = true
	else:
		unlocked_zombies.erase(id_text)
	return true


## 这条图鉴条目可以查看了吗（场地 / 增益；见 `unlocked_almanac_entries` 的说明）
func is_almanac_entry_unlocked(entry_id) -> bool:
	if unlock_rules_version < UNLOCK_RULES_PROGRESSIVE:
		return true
	return bool(unlocked_almanac_entries.get(String(entry_id), false))


## 解锁一条图鉴条目的查看权。**返回是否真的改动了**（幂等）
func set_almanac_entry_unlocked(entry_id, value: bool = true) -> bool:
	var id_text := String(entry_id).strip_edges()
	if id_text == "":
		return false
	var was := bool(unlocked_almanac_entries.get(id_text, false))
	if value == was:
		return false
	if value:
		unlocked_almanac_entries[id_text] = true
	else:
		unlocked_almanac_entries.erase(id_text)
	return true


## **旧档案的一次性迁移**（第 58 轮；`from_dict()` 与 `create()` 都调它，幂等）。
##
## 业主要求新存档从零开始，但**不能**让升级前的玩家突然丢掉已有的植物与功能。
## 因此这里把"规则版本为 0"的旧档案原样留在旧语义上：
##   * `is_plant_unlocked` / `is_feature_unlocked` / `is_zombie_unlocked` /
##     `is_almanac_entry_unlocked` 在版本为 0 时一律返回 true（= 全部已解锁）；
##   * 版本**不**被抬高，于是旧档案永远走那条"全解锁"的路。
##
## ⚠ 反过来，**新档案**（`create()`）会显式置 `UNLOCK_RULES_PROGRESSIVE`
##   并只放豌豆射手 —— 那是业主要的状态。
func migrate_legacy_unlocks() -> void:
	if unlock_rules_version >= UNLOCK_RULES_PROGRESSIVE:
		return
	# 旧档案保持 0：不改任何名单（`is_*` 会按"全解锁"处理）
	unlock_rules_version = 0


## ── **第 70 轮：图鉴改名（`codex` -> `almanac`）的一次性迁移**──────
##
## 业主要求把项目里表示"图鉴"的 `codex` 全部改成 `almanac`。这**动到了两个
## 存在存档里的字符串**，因此旧存档必须迁移，否则玩家的解锁会**悄悄丢掉**：
##
##   ① `unlocked_features` 里的**功能记号**：`"codex"` -> `"almanac"`
##      （`Unlocks.ALMANAC` 的值；旧存档写的是 `"codex"`）。
##      ⚠ 这一条**要紧**：认不出的记号一律当成"没解锁"
##        （见 `Unlocks.normalize()` 的说明）—— 不迁移的话，
##        旧玩家的**图鉴按钮会消失**。
##   ② 存档字段名：`unlocked_codex_entries` -> `unlocked_almanac_entries`
##      （键名改了，旧存档里还是老名字）。
##
## ⚠ **幂等**：迁移后存档里已经没有旧名字了，再跑一次不会出事。
## ⚠ **只补不改**：新字段已经有的内容**一律以新字段为准**
##   （理论上不会出现两者都有的存档，但那样时新字段才是玩家最新的状态）。
func migrate_almanac_rename(data: Dictionary) -> void:
	# ① 功能记号
	if bool(unlocked_features.get("codex", false)):
		unlocked_features["almanac"] = true
	unlocked_features.erase("codex")
	# ② 存档字段名
	var legacy_entries := _true_keys(data.get("unlocked_codex_entries", {}))
	for key in legacy_entries.keys():
		if not bool(unlocked_almanac_entries.get(String(key), false)):
			unlocked_almanac_entries[String(key)] = true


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
## 做六件事：
##   ① **植物全解锁**（`unlock_all_plants()`：清空名单 + 把规则切回旧语义）；
##   ② **增益全解锁**（`unlock_all_perks()`：同上）；
##   ③ **全部玩法功能解锁**（第 58 轮新增：铲子 / 割草机 / 叶绿素 / 奇兵栏 / 货币 / 图鉴 / 融合）；
##   ④ **僵尸全解锁**（第 58 轮：图鉴里每一只都能查看）；
##   ⑤ **图鉴条目全解锁**（第 58 轮：场地全部可查看）；
##   ⑥ **正式冒险解锁 + 所有关卡标记为已通关**（`level_ids` 是关卡表里的全部关卡 id）。
##
## ⚠ **顺序有意**：①② 会把 `unlock_rules_version` 置回 0（旧语义"空 = 全部已解锁"），
##   因此 ③④⑤ 写进名单的内容**实际上不会被读**（旧语义下名单被忽略）——
##   保留它们是为了让这个调试档案的状态在存档文件里**显式可见**
##   （读文件的人一眼看出"这是全解锁档案"，而不是靠"版本为 0"去推断）。
##   若将来把旧语义彻底删掉，这里的 ③④⑤ 就成了真正生效的那一半。
##
## ⚠ **本函数不认识关卡表**（`level_ids` 由调用方从 `CampaignData` 取）——
##   档案这一层只管"把这些 id 标记成已通关"，不关心关卡从哪来。
func unlock_everything(level_ids: Array) -> void:
	unlock_all_plants()
	unlock_all_perks()
	for feature_value in Unlocks.ALL:
		unlocked_features[String(feature_value)] = true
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


## 玩家解锁了这一条增益吗（旧档案 = 全部已解锁；新档案 = 名单即一切）
func is_perk_unlocked(perk_id) -> bool:
	if unlock_rules_version < UNLOCK_RULES_PROGRESSIVE:
		if unlocked_perks.is_empty():
			return true
		return bool(unlocked_perks.get(String(perk_id), false))
	return bool(unlocked_perks.get(String(perk_id), false))


## 解锁 / 锁定一条增益。**返回是否真的改动了**（幂等）
func set_perk_unlocked(perk_id, value: bool) -> bool:
	var id_text := String(perk_id)
	if id_text == "":
		return false
	var was := bool(unlocked_perks.get(id_text, false))
	if value == was:
		return false
	if value:
		unlocked_perks[id_text] = true
	else:
		unlocked_perks.erase(id_text)
	return true


## 把"全部已解锁"这个缺省表达出来（**第 58 轮起它同时把规则切回旧语义**）
func unlock_all_perks() -> void:
	unlocked_perks.clear()
	unlock_rules_version = 0


## **这一条增益现在是启用还是禁用**（图鉴与将来的玩法共用这**一个**判据）。
##
## `default_value` = 数据里的缺省状态（`AlmanacEntry.perk_enabled_by_default`）：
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
##
## ## ⚠ 第 58 轮：**新档案从"几乎什么都没有"开始** ──────────────────
##   业主要求：*"当一个新存档被创建时，玩家应当是除了豌豆射手之外，什么东西都没有解锁的：
##   所有植物（豌豆射手除外）都未解锁。铲子功能不解锁……割草机不解锁……叶绿素功能不解锁
##   （玩家拥有的叶绿素数量不显示，而且玩家即使获得叶绿素也不能使用）。奇兵植物栏都不解锁
##   （当玩家获得第一个奇兵植物时才解锁奇兵植物栏）。货币功能不解锁。图鉴功能不解锁。
##   不解锁融合种植功能。"*
##
##   于是这里把 `unlock_rules_version` 置为 `UNLOCK_RULES_PROGRESSIVE`（新语义 =
##   "名单即一切"），并只放**豌豆射手**一株植物。三个功能名单
##   （`unlocked_features` / `unlocked_zombies` / `unlocked_almanac_entries`）全部留空 ——
##   它们的缺省就是"什么都没有"，因此**不需要**在这里写任何解锁。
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
	# 第 62 轮：选关界面的"上次所在大场景"（空 = 没存过 -> 界面回落缺省场景）
	profile.last_level_select_scene = ""
	# ⚠ 第 58 轮：**新规则** + 只有豌豆射手（业主原话：除了豌豆射手之外什么都没有解锁）
	profile.unlock_rules_version = UNLOCK_RULES_PROGRESSIVE
	profile.unlocked_plants = {String(STARTER_PLANT_ID): true}
	# 增益：与植物同口径（第 58 轮起新档案**一条增益都没解锁**）。
	# ⚠ 铲子 / 割草机这两条增益由**功能解锁**连带点亮（见 `core/unlocks.gd`
	#   的 `FEATURE_PERK_IDS` 与 `core/progression.gd::_apply_reward()`），
	#   因此这里**不**单独把它们写进来 —— 否则会出现"铲子还不能用，图鉴里却已解锁"的矛盾。
	profile.unlocked_perks = {}
	profile.perk_states = {}
	profile.unlocked_features = {}
	profile.unlocked_zombies = {}
	profile.unlocked_almanac_entries = {}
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
	# ⚠ **第 58 轮：存档里的 `settings` 只保留难度**（业主：*"现在存档不应再承担储存任何
	#   除了难度之外的设置项的功能"*，以及 *"删除目前所有存档中的除'难度'之外的
	#   选项的设置项"*）。
	#
	#   第 57 轮起新写入的档案本来就只写难度（`GameSettings.to_profile_dict()`），
	#   但**第 57 轮之前**写下的老档案里还留着十九项。这一行在**读**的时候把它们丢掉，
	#   于是"下一次这个档案被保存时"磁盘上的文件自然就干净了 ——
	#   不需要写一个单独的迁移脚本，也不会出现"迁移脚本忘了跑"的情况。
	#
	#   ⚠ **难度本身照旧保留**（业主：*"难度和现在一样保持跟随存档"*）。
	#   ⚠ 那些被丢掉的设置**并没有丢**：第 57 轮的 `DeviceSettings.load_device_settings(fallback)`
	#     会用**当前存档的旧 settings** 当初始值写进设备设置文件
	#     （`user://saves/settings.json`），因此玩家已经调好的音量 / 缩放 / 语言不会被打回缺省。
	profile.settings = only_difficulty_settings(profile.settings)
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
	# 第 62 轮：旧存档没有这个字段 -> 空串（= 没存过，界面回落缺省场景）。
	# 只认真正的字符串（存档文件是玩家能手改的文本）。
	var raw_scene = data.get("last_level_select_scene", "")
	profile.last_level_select_scene = raw_scene if raw_scene is String else ""
	# ⚠ 第 58 轮：**先定规则版本，再读名单**（名单怎么解读取决于版本）。
	#   旧档案没有 `unlock_rules_version` 字段 -> 缺省 0 = 旧语义"空 = 全部已解锁"，
	#   因此升级游戏不会让玩家突然少掉植物 / 增益。
	profile.unlock_rules_version = int(data.get("unlock_rules_version", 0))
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
	# 第 58 轮新增的三组解锁名单（旧存档没有 -> 空字典；版本为 0 时"空 = 全部已解锁"）
	profile.unlocked_features = _true_keys(data.get("unlocked_features", {}))
	profile.unlocked_zombies = _true_keys(data.get("unlocked_zombies", {}))
	profile.unlocked_almanac_entries = _true_keys(data.get("unlocked_almanac_entries", {}))
	# 第 70 轮：图鉴改名的**一次性迁移**（见 `migrate_almanac_rename()`）。
	profile.migrate_almanac_rename(data)
	# 旧档案的一次性迁移（幂等；当前实现是"保持旧语义"，见那个函数的说明）
	profile.migrate_legacy_unlocks()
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
		"last_level_select_scene": last_level_select_scene,
		"unlock_rules_version": unlock_rules_version,
		"unlocked_plants": unlocked_plants,
		"unlocked_perks": unlocked_perks,
		"perk_states": perk_states,
		"unlocked_features": unlocked_features,
		"unlocked_zombies": unlocked_zombies,
		"unlocked_almanac_entries": unlocked_almanac_entries,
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


# ---------------------------------------------------------------------------
# 上一次退出选关界面时所在的大场景（第 62 轮）
# ---------------------------------------------------------------------------
#
# ── 业主第 62 轮的规格 ──────────────────────────────────────
#   *"玩家点击开始冒险/继续冒险按钮后，如果来到的是选关界面，那么选关界面应记忆
#    玩家上一次退出该界面时的场景并回到该场景，而非总是回到'教程'这个大场景。"*
#
#   与选卡（第 42 轮）同一条思路：这是"这个玩家的习惯"，住在档案里跟着存档走；
#   什么时候写则由**界面**决定（`ui/level_select_panel.gd::close_panel()` ——
#   退出那一刻记下当时所在的大场景，不拦任何退出路径）。

## **记下这一次退出选关界面时所在的大场景**（`scene_id` 是大场景的 `id`）。
## 空串 = 没存过（`last_level_select_scene_id()` 返回空串，界面回落缺省场景）。
func set_last_level_select_scene(scene_id: String) -> void:
	last_level_select_scene = scene_id


## 上一次退出选关界面时所在的大场景的 `id`（没存过 = 空串）。
## ⚠ 存的是什么就原样返回什么，**不在这里校验**这个场景还存不存在 ——
##   内容会增删，"上个月存的场景这个月被删了"是预期之内的事；由读取方
##   （`ui/level_select_panel.gd::_remembered_scene_index()`）在找不到时回落缺省。
func last_level_select_scene_id() -> String:
	return last_level_select_scene


func run_count() -> int:
	return runs.size()


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## **只保留难度那一个键**（第 58 轮新增；`from_dict()` 读存档时调用）。
##
## 业主要求：存档不再承担难度之外任何设置项的储存。于是这里把别的一切丢掉。
## 为什么不"读出来之后再慢慢搬"：那些值**已经被** `DeviceSettings` 在
## `scenes/main.gd::_load_settings_from_profile()` 里当作 `fallback` 写进设备设置文件，
## 所以它们有地方可去，不必留在存档里。
##
## ⚠ **认不得的键也一并丢掉**（存档文件是玩家能手改的文本）：判据是
##   "这个键是不是 `global_difficulty`"，而不是"这个键是不是我认识的设置项"——
##   后者会让一个手改出来的 `foo = 1` 永远留在存档里。
static func only_difficulty_settings(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var raw_value = raw.get("global_difficulty", null)
	if raw_value != null and Difficulty.is_valid(raw_value):
		result["global_difficulty"] = String(Difficulty.normalize(raw_value))
	return result


## **把"可能是任何东西"的值变成"值为真的那些键"**（第 58 轮新增，三组解锁名单共用）。
##
## 存档文件是玩家能手改的文本，因此"这一项是数字 / 字符串 / null"都是**预期之内**的脏数据。
## 这里一律只保留 `bool(value)` 为真的键，其余丢掉 —— 与 `from_dict()` 里
## `unlocked_plants` / `unlocked_perks` 的处理**完全同一套**（抽出来是为了三处不各写一遍）。
static func _true_keys(raw) -> Dictionary:
	var result: Dictionary = {}
	if not (raw is Dictionary):
		return result
	for key in (raw as Dictionary).keys():
		if bool((raw as Dictionary)[key]):
			result[String(key)] = true
	return result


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
	return "profile %s(%s) runs=%d cleared=%d rules=v%d plants=%d features=%d zombies=%d almanac=%d formal=%s coins=%d/%s gems=%d/%s" % [
		name, id, runs.size(), cleared_levels.size(), unlock_rules_version,
		unlocked_plants.size(), unlocked_features.size(),
		unlocked_zombies.size(), unlocked_almanac_entries.size(),
		str(formal_adventure_unlocked),
		coins, str(coins_unlocked), gems, str(gems_unlocked)]
