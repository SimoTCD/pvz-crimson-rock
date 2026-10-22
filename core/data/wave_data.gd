extends Resource

## **波次数据**（`WaveData`，第 29 轮新增，路线图 E1）。
##
## ── 一个关卡由若干个「波（wave）」组成 ────────────────────────
##   设计文档 8.1：关卡分为若干波，波分为**大波（旗帜波）**与**小波（普通波）**；
##   8.5：波次的基础时间参数有**全局默认值**，关卡可覆写。
##
##   因此"时间参数"在 `LevelData` 上（整关一套，可覆写），
##   而本类只管**这一波出什么**（业主第 29 轮给的出怪规则第 1~8 条）。
##
## ── 每一波会解锁 / 锁定哪些僵尸（业主规则第 3 条）─────────────
##   解锁是**累积**的：`unlock_zombies` 往"已解锁集合"里加，
##   `lock_zombies` 从里面减。只有已解锁的僵尸**才可能被抽中**。
##   ⚠ 这一对列表**每一波都会被处理**，与"这一波有没有覆盖的固定出怪"无关 ——
##     因为"已解锁集合"要带到后面的波去用。
##
## ── 两种"固定出怪"（业主规则第 7、8 条）──────────────────────
##   | 字段 | 含义 | 会不会被预算影响 |
##   |---|---|---|
##   | `extra_spawns` | **额外**的固定出怪：免费的、最先出的 | 不会（不扣点数、不参与抽取） |
##   | `overridden_spawns` | **覆盖的**固定出怪：**整波**就出这些 | 不会（跳过正常的出怪规则） |
##
##   两者的区别是"要不要再按预算出怪"：额外的出怪**照常**继续走正常规则，
##   覆盖的出怪**直接取代**正常规则。
##
## ── `extra_spawns` 的缺省值（业主第 29 轮明确）────────────────
##   *"如果没有，那么这一波会出额外的固定怪……缺省值为：普通波没有；
##   旗帜波为一个旗帜僵尸"*
##
##   实现方式（业主在开工前确认过）：**关卡级**一个字段
##   `LevelData.default_flag_extra_spawns`（缺省 = `[旗帜僵尸 × 1]`），
##   单波可以用本类的 `extra_spawns` 覆写；要表达"这一波旗帜波**不要**额外的旗帜僵尸"
##   就显式写一个空数组 —— 但与"没写"无法区分（GDScript 的 `@export` 分不出来），
##   因此另有一个显式开关 `extra_spawns_overridden`。
##
## ── 固定出怪列表的写法（两种都认）────────────────────────────
##   1. **紧凑写法**（推荐，`.tres` 里最省事）：
##      `{"zombie": ExtResource(".."), "count": 3, "row": 2}`
##      —— `count` 缺省 1、`row` 缺省 -1（= 随机合法行、互相错峰）。
##   2. **等价写法**：`{"spawns": [{"zombie": ..., "row": 2}, ...]}`
##      —— 每一项一只，便于逐只指定行。
##
##   两种都由 `gameplay/battle/wave_spawn_queue.gd` 解析（**唯一**实现处）。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveData = preload("res://core/data/wave_data.gd")
## 引用。

## 难度清单（第 29 轮）："按难度取值 / 按难度生效"的统一实现
const Difficulty = preload("res://core/difficulty.gd")
## **内容注册表**（第 44 轮）：`unlock_zombies` / `lock_zombies` / 固定出怪里的僵尸
## 既可以写资源引用，也可以写 id 字符串，解析一律走它（**唯一**入口）。
const ContentRegistry = preload("res://core/content_registry.gd")

# ---------------------------------------------------------------------------
# 身份
# ---------------------------------------------------------------------------

## 这一波的名字键（**暂时没有玩家可见的名字**，因此缺省为空）。
## 保留它只是为了与其它数据类一致（2.4 的 `name_key` 约定）。
@export var name_key: String = ""
## 设计备注（检查器里可见）
@export_multiline var design_note: String = ""


# ---------------------------------------------------------------------------
# 波的性质（业主规则第 4 条）
# ---------------------------------------------------------------------------

## 这一波是不是**大波（旗帜波）**。缺省 false = 普通波（小波）。
##
## 旗帜波会：播放"一大波僵尸正在接近"的预警动画、并在
## `next_wave_countdown_flag_hint` 厘秒后出怪（业主第 29 轮的规定）。
@export var is_flag_wave: bool = false


# ---------------------------------------------------------------------------
# 出怪预算（业主规则第 6 条）
# ---------------------------------------------------------------------------

## **这一波的生成点数预算**（缺省 1）。
##
## ⚠ 它可以写成**标量**（三档难度通用）或**三档数组**（业主第 29 轮的要求）：
##
##   `spawn_budget = 2`            -> 简单 / 普通 / 困难 都是 2
##   `spawn_budget = [1, 2, 2]`    -> 简单 1 / 普通 2 / 困难 2
##
## ⚠ 数组的顺序**固定按由易到难**（easy, normal, hard），与 `core/difficulty.gd`
##   的 `ALL` 一致。取值一律走 `budget_for(difficulty)`，不要在别处自己判类型。
##
## 它再与"难度对应的生成点数预算系数"（`LevelData.spawn_budget_factors`）
## **相乘**之后才是系统真正拿到的点数；系统是**直接赋值**成那个乘积
## （上一波的剩余点数**不继承**，业主第 29 轮明确）。
@export var spawn_budget: Variant = 1


## 这一波在 `difficulty` 下的**生成点数预算**（唯一的读取入口）
func budget_for(difficulty) -> int:
	return Difficulty.array_int(spawn_budget, difficulty, 1)


# ---------------------------------------------------------------------------
# 解锁 / 锁定（业主规则第 3 条）
# ---------------------------------------------------------------------------

## 这一波**解锁**哪些僵尸。解锁是累积的（见 `wave_spawn_queue.accumulate_unlocks()`）。
##
## ── 两种写法 ────────────────────────────────────────────────
##
## **① 简单写法**（对所有难度都一样，与旧数据完全兼容）——直接放 `ZombieData`：
## ```
## unlock_zombies = Array[Resource]([ExtResource("201_zombie")])
## ```
##
## **② 按难度写法**（业主第 29 轮的要求："unlock_zombies 也需要能够根据难度来变化"）
## ——每项是一个字典，`difficulties` 列出**这一条在哪些难度下生效**：
## ```
## unlock_zombies = Array[Dictionary]([
##     {"zombie": ExtResource("201_zombie")},
##     {"zombie": ExtResource("203_coneheadzombie"), "difficulties": ["normal", "hard"]},
## ])
## ```
## `difficulties` 不写 = 所有难度都生效；写成 `[]` = 哪个难度都不生效（可疑数据）。
##
## ── 为什么不用"数组套数组" ──────────────────────────────────
##   `unlock_zombies = [[僵尸A], [僵尸A, 僵尸B], [僵尸A, 僵尸B, 僵尸C]]` 这种写法
##   Godot 能存、也能读，但**必须在每一层都写死类型**（`Array[Array[Resource]]`），
##   在 `.tres` 里会变成一大串类型标注，而且同一个僵尸要在三个子数组里各写一遍 ——
##   改一次"把某个僵尸提到第 3 波"要动三处。因此改成上面②那种"每条自带难度标签"，
##   加一个难度、改一条规则的代价都是**一行**。
## ── ⚠ 第 44 轮起**推荐写僵尸 id 字符串**（业主："让 tres 文件不要承担一次次地导入
##    ext_resource 这种重复性工作"）──────────────────────────────
##   上面两种写法里的"僵尸"都可以写成**三种东西**（`spawn_entry_zombie()` 解析）：
##     · `ExtResource("203_coneheadzombie")` —— 资源引用（第 29~43 轮的写法，照旧正确）；
##     · `&"coneheadzombie"`                  —— id 字符串（推荐）；
##     · `{"zombie_id": &"coneheadzombie", "difficulties": [...]}` —— 显式说这是 id。
##   于是新写的关卡文件里**只需要两个 ext_resource**：`level_data.gd` 与 `wave_data.gd`。
@export var unlock_zombies: Array = []
## 这一波**锁定**（从已解锁集合里移除）哪些僵尸。写法与 `unlock_zombies` **完全相同**。
@export var lock_zombies: Array = []


## 把 `unlock_zombies` / `lock_zombies` 解析成"在 `difficulty` 下生效的僵尸列表"。
##
## ── 三种写法都认（第 44 轮起）───────────────────────────────
##   1. **裸 id 字符串 / StringName**：`&"zombie"`（推荐 —— 不需要 ExtResource）；
##   2. **裸资源**：`ExtResource("201_zombie")`（第 29~43 轮的写法，照旧正确）；
##   3. **带难度标签的字典**：`{"zombie": 上面两种之一, "difficulties": ["normal"]}`
##      —— 也可以写成 `{"zombie_id": &"zombie", ...}`。
##
## 并且**跳过坏数据**（认不出的僵尸、`difficulties` 里不含当前难度）。
## 返回 `Array`（元素是 `ZombieData`）。
##
## ⚠ 解析一律走 `ContentRegistry.resolve_zombie()`：它是"资源 / id 两种写法"的
##   **唯一**出口，因此"某一处只认资源、另一处只认 id"这种分叉在结构上不可能出现。
static func resolve_difficulty_list(entries: Array, difficulty) -> Array:
	var result: Array = []
	for entry in entries:
		if entry == null:
			continue
		if entry is Dictionary:
			var item: Dictionary = entry
			var zombie := spawn_entry_zombie(item)
			if zombie == null:
				continue
			if not Difficulty.includes(item.get("difficulties"), difficulty):
				continue
			result.append(zombie)
			continue
		# 简单写法：对所有难度都生效（资源引用或 id 字符串）
		var resolved := ContentRegistry.resolve_zombie(entry)
		if resolved != null:
			result.append(resolved)
	return result


## **从一条"解锁 / 固定出怪"条目里取出僵尸数据**（**唯一**实现）。
##
## 认的键（按优先级）：
##   `zombie`     —— 资源引用**或** id 字符串（第 29~43 轮的键名）；
##   `zombie_id`  —— 显式 id 字符串（第 44 轮新增，推荐：一眼看出这里写的是 id）。
##
## 认不出来时返回 `null`（调用方决定"跳过并报告"还是"报一条问题"）。
static func spawn_entry_zombie(entry) -> Resource:
	if not (entry is Dictionary):
		return ContentRegistry.resolve_zombie(entry)
	var item: Dictionary = entry
	if item.has("zombie"):
		var resolved := ContentRegistry.resolve_zombie(item.get("zombie"))
		if resolved != null:
			return resolved
	return ContentRegistry.resolve_zombie(item.get("zombie_id"))



# ---------------------------------------------------------------------------
# 波次推进的时间参数覆盖（第 63 轮新增：**优先级最高的一级**）
# ---------------------------------------------------------------------------
##
## ── 三级覆盖（业主第 63 轮要求）────────────────────────────────
##   `默认值`（`core/data/wave_pacing_data.gd`）
##   < `LevelData.wave_pacing`（本关**每一波**）
##   < **本字段**（**只这一波**）。
##
## 三级都是**部分覆盖**：只写要改的那几项，其余照旧往下找。
## 合并由 `WavePacingData.resolve()`（唯一实现）完成，
## `LevelData.resolved_wave_pacing(wave)` 是读取入口。
##
## ⚠ 它**不覆盖**难度系数（那是 `LevelData.difficulty_factors` 的事）与
##   出怪预算（`spawn_budget` / `spawn_budget_factors`）—— 那两个与时间无关。
@export var wave_pacing: Resource = null


# ---------------------------------------------------------------------------
# 叶绿素（plant food，第 29 轮业主新增需求）
# ---------------------------------------------------------------------------

## **这一波共有几只僵尸携带叶绿素**（缺省 0）。
##
## ── 业主第 29 轮的规格（原文要点）────────────────────────────
##   * 可以按难度变化，写法与 `spawn_budget` 一样（标量或三档数组）；
##   * 若这一波有 X 只（X > 0）僵尸携带，则这波的**随机 X 只**（不是固定的某几只）
##     在生成时携带一个叶绿素；
##   * **多余的叶绿素会额外加到下一波**（例如这一波只出了 1 只僵尸却要带 2 个，
##     剩下 1 个留给下一波）；
##   * 一只僵尸**只可能带一个**（所以"是否携带"是布尔值）；
##   * 携带者的**死亡**会直接让玩家的叶绿素 +1；
##   * 叶绿素的**具体功能本期不实现**，只做"计数 + 显示 + 视觉提示"。
##
## ⚠ 空数组 `[]` 是合法数据（= 各难度都用缺省 0），与"没写"等价。
##
## ⚠ **第 41 轮更名**：业主："我希望在代码中将关卡中的 `plant_food_per_wave`
##   安全更名为 `plant_food_this_wave`。" —— 因为它说的是**这一波**（this wave），
##   而不是"每一波平均多少"。旧名字**不再被识别**（`.tres` 里还写着旧名字的话，
##   那个字段会被静默忽略、叶绿素变成 0），所以：
##     ① 全部 `.tres` 与文档已同步更名；
##     ② `-- --verify` 多了一条检查，专门扫 `data/levels/*.tres` 里的旧名字。
@export var plant_food_this_wave: Variant = 0


## 这一波在 `difficulty` 下要发出多少个叶绿素（唯一的读取入口）
func plant_food_for(difficulty) -> int:
	return maxi(0, Difficulty.array_int(plant_food_this_wave, difficulty, 0))


# ---------------------------------------------------------------------------
# 两种固定出怪（业主规则第 7、8 条）
# ---------------------------------------------------------------------------

## **覆盖的固定出怪**：写了它，这一波**只**出这些怪，跳过全部正常出怪规则。
## 空 = 不设（走正常规则）。
@export var overridden_spawns: Array[Dictionary] = []

## **额外的固定出怪**：免费的、最先出的，**加在**正常（或覆盖的）出怪之上。
##
## 缺省值见文件头：普通波 = 空、旗帜波 = `LevelData.default_flag_extra_spawns`。
## 要让某一波"明确地一个额外的怪都不要"，就把 `extra_spawns_overridden` 设为 true
## 并把本字段留空。
@export var extra_spawns: Array[Dictionary] = []

## 是否**显式**指定了这一波的 `extra_spawns`（覆盖旗帜波的缺省值）。
##
## ── 为什么需要这个额外的开关 ────────────────────────────────
##   GDScript 的 `@export` 数组**分不清**"没写"与"写了空数组"：
##   两者读出来都是 `[]`。而业主的规则要求"旗帜波缺省出一个旗帜僵尸，
##   除非明确说明没有"——"明确说明没有"就是这个 `true` + 空数组。
##
##   因此：
##     - false（缺省）= 没写 -> 普通波不额外、旗帜波用关卡的缺省额外怪；
##     - true         = 写死了 -> 就用 `extra_spawns` 里的内容（空就是真的没有）。
@export var extra_spawns_overridden: bool = false


# ---------------------------------------------------------------------------
# 固定出怪条目的校验（**唯一**实现处：`--verify` 与出怪队列都调它）
# ---------------------------------------------------------------------------

## `-1` = "由系统挑一个合法行"（并且要与这一波已经出在这一行的怪错峰）。
const RANDOM_ROW := -1

## 检查一条固定出怪条目。返回**问题描述**（`""` = 没发现问题）。
##
## 判据（尽量宽松、只拦真错）：
##   1. 必须是 Dictionary，且 `zombie` / `zombie_id` 能解析出一只在册僵尸
##      （资源引用与 id 字符串都认，见 `spawn_entry_zombie()`）；
##   2. `count` 若写了必须是 >= 1 的整数；
##   3. `row` 若写了必须是 >= -1 的整数（-1 = 随机行）。
##
## ⚠ 这里**不检查行号是否越界**：越界与否要拿关卡的 `lawn_rows` 比，
##   而那属于"关卡上下文"，不是这一条数据自己能知道的
##   （真正的处理是"跳过这一只并报告"，见 `wave_spawn_queue.gd`）。
static func check_spawn_entry(entry) -> String:
	if not (entry is Dictionary):
		return "固定出怪条目必须是字典，实际是 %s" % str(entry)
	var item: Dictionary = entry
	if spawn_entry_zombie(item) == null:
		if not item.has("zombie") and not item.has("zombie_id"):
			return "固定出怪条目缺少 zombie / zombie_id：%s" % str(item)
		return ("固定出怪条目里的僵尸认不出来（既不是 ZombieData 资源，也不在 data/zombies 里）：%s"
			% str(item))
	if item.has("count"):
		var raw_count = item.get("count")
		if not (raw_count is int or raw_count is float) or int(raw_count) < 1:
			return "固定出怪条目的 count 必须是 >= 1 的整数，实际是 %s" % str(raw_count)
	if item.has("row"):
		var raw_row = item.get("row")
		if not (raw_row is int or raw_row is float) or int(raw_row) < RANDOM_ROW:
			return "固定出怪条目的 row 必须是 >= -1 的整数（-1 = 随机行），实际是 %s" % str(raw_row)
	return ""



## 这一波的固定出怪列表里所有问题的描述（`--verify` 用）
static func check_spawn_list(entries: Array, what: String) -> Array[String]:
	var problems: Array[String] = []
	for index in entries.size():
		var problem := check_spawn_entry(entries[index])
		if problem != "":
			problems.append("%s 第 %d 项：%s" % [what, index + 1, problem])
	return problems

