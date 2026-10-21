extends RefCounted

## **出怪队列的生成**（第 29 轮新增，路线图 E1）。
##
## ── 这个文件是"每波出哪些僵尸、各出多少、什么时候出"的唯一实现 ────
##
## 业主第 29 轮给出的完整规则（逐条对应到下面的代码）：
##
##   1. 如果有额外的固定出怪，先进行额外的固定出怪；
##   2. 如果有覆盖的固定出怪，直接用覆盖的固定出怪，并跳过下述所有步骤；
##   3. 系统拥有等同于「这一波的生成点数预算 × 当前难度对应的生成点数预算系数」
##      的生成点数（**直接赋值**，上一波的剩余点数不继承）。不是整数时按小数部分
##      的概率取整（6.1 -> 10% 变 7、90% 变 6）；
##   4. 把已解锁的所有僵尸放进一个列表；
##   5. 循环：随机抽取一种僵尸（概率 = 它的 `spawn_weight` ÷ 列表权重之和）。
##      本关不采用无限制出怪时，只从"剩余点数足以支付 `spawn_cost`"的僵尸里抽。
##      抽之前先检查：如果无法合法地抽到任何僵尸，这一次什么也不出，
##      并结束循环（**不能死锁、不能崩**）；
##   6. 如果点数 <= 0，结束循环；
##   7. 预算 -= 抽到的僵尸的 `spawn_cost`（**可以扣成负数**）；
##   8. 把抽到的僵尸放到随机一个合法行。**本波已经出过僵尸**就与上一只错开一段时间：
##      间隔 = `rand(ROW_GAP) + ROW_GAP_MIN` **加上**上一只的间隔时间。
##      ⚠ 第 32 轮起错峰**作用于整波的所有僵尸**（不再只看"同一行"），见 `_next_delay()`。
##
##   循环结束后剩余的生成点数**丢弃**，不留给下一波。
##
## ── 输出 ────────────────────────────────────────────────────
##   一个**队列**（数组），每项是一只僵尸以及它"在本波开始后第几厘秒出场"：
##     `{"data": ZombieData, "row": int, "delay_cs": int, "is_extra": bool}`
##   队列**已按 `delay_cs` 升序排好**（延迟相同的按入队顺序，保证可复现）。
##   调用方（`wave_director.gd`）只需按延迟依次生成即可。
##
## ── 为什么"生成"与"决定出什么"要分开 ────────────────────────
##   本文件**不建任何节点、不认识战斗场景**（纯计算 + 一个 RNG）。
##   于是无头自测可以直接调它并断言队列内容（业主第 29 轮给的极简例子
##   就是靠这个入口逐条验证的），而实机只需要"按队列生成"这一步。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveSpawnQueue = preload("res://gameplay/battle/wave_spawn_queue.gd")
## 引用。

const WaveData = preload("res://core/data/wave_data.gd")
## 难度清单（第 29 轮）：解锁/锁定可以按难度生效，取值也按难度来
const Difficulty = preload("res://core/difficulty.gd")

## **整波错峰**的基础间隔下限与上限（厘秒）。
##
## 业主规则第 8 条：`rand(76) + 25` 厘秒，即 `[25, 100]` 的整数；
## **业主第 31 轮自行改成了下面这两个数**（`50` / `500`），第 32 轮明确"请保持这个数值"。
##
## ⚠ **第 32 轮改了作用范围**（业主：*"我希望同一波的错峰出怪机制（ROW_GAP 等）现在
## 不只应用于同一行的多只僵尸之间，而是应用于一整波的所有僵尸之间"*）：
## 这两个常量现在描述的是**整波任意相邻两只僵尸**之间的间隔，
## 而不再是"同一行的第 n 只"。名字保留（业主就是这么称呼它的）。
const ROW_GAP_MIN_CS := 50
const ROW_GAP_RANDOM_MAX := 500

## **整波错峰的累加值**存在字典里的键。
##
## 为什么要用字典：GDScript 的 `int` 是**值传递**，而错峰要"每出一只就累加"，
## 于是把那一份累加状态放进一个字典（引用传递），在 `build()` 里建一次、
## 一路传给所有入队点 —— 这样"整波一条链"天然成立，也不会有人漏传。
const STAGGER_TOTAL := "total"


# ---------------------------------------------------------------------------
# 入口
# ---------------------------------------------------------------------------

## 生成 `wave_index` 这一波的出怪队列。
##
## 参数：
##   `level`        关卡数据（`LevelData`）。用来取波次表、难度、无限制出怪开关、
##                  预算系数、以及"旗帜波的缺省额外出怪"。
##   `wave_index`   波次下标（**从 0 数起**；玩家看到的是 +1）。
##   `unlocked`     **本波开始时**已经解锁的僵尸（`Array[Resource]`，`ZombieData`）。
##                  本波自己的解锁/锁定**由本函数处理**（见 `accumulate_unlocks()`），
##                  调用方只需要把它手里的那份集合传进来。
##   `rng`          随机数发生器（`RandomNumberGenerator`）。传 null 时用固定种子
##                  新建一个（便于"只想看一眼结果"的调用方，例如 `--verify`）。
##
## 返回（字典）：
##   `queue`            队列（见文件头）
##   `budget`           系统**实际拿到**的生成点数（已取整）
##   `spent`            实际花掉的点数（可能 > `budget`，只在无限制出怪时）
##   `remaining`        剩下的点数（**会被丢弃**，只是给调试读数看）
##   `overridden`       这一波是不是"覆盖的固定出怪"
##   `unlimited`        本关是不是无限制出怪
##   `unlocked_after`   本波处理完解锁/锁定之后的集合（供下一波使用）
##   `fallback`         是否走了"抽不到任何僵尸"的兜底（等于"这一波正常的出怪一只都没出"）
static func build(level: Resource, wave_index: int, unlocked: Array, rng) -> Dictionary:
	var result := {
		"queue": [],
		"budget": 0,
		"spent": 0,
		"remaining": 0,
		"overridden": false,
		"unlimited": false,
		"unlocked_after": unlocked.duplicate(),
		"fallback": false,
	}
	if level == null:
		return result
	var waves: Array = level.waves
	if wave_index < 0 or wave_index >= waves.size():
		return result
	var wave: Resource = waves[wave_index]
	if wave == null:
		return result

	var generator = rng if rng != null else _make_rng(level)
	var difficulty = level.active_difficulty()
	# 解锁 / 锁定**先于出怪**处理（业主规则第 4 条要用到"本波解锁之后"的集合）
	# ⚠ 解锁/锁定**可以按难度生效**（第 29 轮新增），因此必须把难度一路传下去。
	# ⚠ 第 44 轮：还要把"本关禁用的僵尸"传进去 —— 被禁用的僵尸不进"已解锁集合"，
	#   于是它既不会被抽中，也不会出现在开场预告名单里（那份名单用的是同一个函数）。
	var unlocked_now: Array = accumulate_unlocks(waves, wave_index, unlocked, difficulty,
		_banned_ids(level))

	result["unlocked_after"] = unlocked_now
	result["unlimited"] = bool(level.unlimited_spawning)
	var unlimited: bool = result["unlimited"]

	var queue: Array = []
	# 整波错峰状态（第 32 轮：一条链，见 `STAGGER_TOTAL`）
	var stagger: Dictionary = {}
	var spawn_counter: int = 0      # 入队序号，仅用于同延迟时的稳定排序

	# ── 第 1 步：额外的固定出怪（免费、最先出）────────────────
	var extra: Array = _extra_entries(level, wave)
	_append_entries(queue, extra, level, stagger, generator, spawn_counter, true)
	spawn_counter = queue.size()

	# ── 第 2 步：覆盖的固定出怪 ──────────────────────────────
	if not wave.overridden_spawns.is_empty():
		result["overridden"] = true
		_append_entries(queue, wave.overridden_spawns, level, stagger, generator,
			spawn_counter, false)
		result["queue"] = _sorted(queue)
		return result

	# ── 第 3 步：点数 = 预算 × 难度系数，按小数部分的概率取整 ──
	# ⚠ 预算本身也可以按难度给（`spawn_budget` 是标量或三档数组），
	#   这一步由 `WaveData.budget_for()` 负责，调用方不要自己判类型。
	var exact := float(maxi(0, wave.budget_for(difficulty))) \
		* float(level.spawn_budget_factor(difficulty))
	var budget := _round_by_fraction(exact, generator)
	result["budget"] = budget

	# ── 第 4 步：把已解锁的僵尸放进一个列表 ─────────────────
	var pool: Array = []
	for zombie in unlocked_now:
		if zombie != null:
			pool.append(zombie)

	# ── 第 5~8 步：循环抽怪 ──────────────────────────────────
	var points := budget
	var fallback := true     # "这一波正常的出怪一只都没出"时才保持 true
	while true:
		var candidates: Array = []
		if unlimited:
			candidates = pool.duplicate()
		else:
			# 只抽"剩余点数足以支付"的僵尸
			for zombie in pool:
				if int(zombie.spawn_cost) <= points:
					candidates.append(zombie)
		# 抽之前先检测：一个都抽不到就什么也不出，并结束循环
		# （业主："不要让游戏陷入死锁或崩溃"）
		if candidates.is_empty():
			break
		var picked: Resource = _weighted_pick(candidates, generator)
		if picked == null:
			break
		points -= int(picked.spawn_cost)
		fallback = false
		var row := _random_row(level, generator)
		queue.append({
			"data": picked,
			"row": row,
			"delay_cs": _next_delay(stagger, generator),
			"is_extra": false,
		})
		# 第 6 步：点数 <= 0 就结束（注意它在"扣完第 7 步"之后判断，
		# 因此最后一只僵尸**会**被出出来，点数可以是负数）
		if points <= 0:
			break

	result["spent"] = budget - points
	result["remaining"] = points
	result["fallback"] = fallback
	result["queue"] = _sorted(queue)
	return result


## **累积解锁**：从第 0 波一路处理到 `wave_index`，返回"这一波开始时"的已解锁集合。
##
## 为什么不能只处理本波：解锁是**跨波累积**的（业主规则第 3 条："只有已经解锁过的
## 僵尸才可能会被选择"）。第 3 波没有写任何东西时，它继承的是第 1、2 波的解锁结果。
##
## 顺序：先解锁、后锁定（同一波里两者都写了时，锁定优先 —— 这符合
## 业主"这一波分别会解锁或锁定哪些种类"的措辞：锁定是"这一波不要它"）。
## 结果按 `id` 去重并保持"首次解锁的顺序"，便于调试读数稳定可复现。
##
## `banned_ids`（第 44 轮新增）= **本关禁用的僵尸 id**（`LevelData.banned_zombies`）：
## 它们**永远不会进这个集合**，因此"本关会出哪些僵尸"这件事只有这一个答案 ——
## 开场预告名单与真实出怪都用它，两处不可能对不上。
static func accumulate_unlocks(waves: Array, wave_index: int, starting: Array,
		difficulty = null, banned_ids: Array = []) -> Array:
	# ⚠ `difficulty` 缺省 null = 用 `Difficulty.NORMAL`（"只想看一眼结果"的调用方，
	#   例如 `--verify` 的干跑）。关卡运行时一律显式传 `level.difficulty`。
	if difficulty == null:
		difficulty = Difficulty.NORMAL
	var banned := {}
	for entry in banned_ids:
		banned[String(entry)] = true
	var unlocked: Array = []
	var seen := {}
	for zombie in starting:
		if zombie != null and not banned.has(String(zombie.id)):
			_add_unique(unlocked, seen, zombie)
	var last: int = mini(wave_index, waves.size() - 1)
	for index in range(0, last + 1):
		var wave: Resource = waves[index]
		if wave == null:
			continue
		# 两种写法（裸资源 / 带难度标签的字典）都由 `resolve_difficulty_list()` 归一，
		# 并且只返回"在这个难度下生效"的那些。
		for zombie in WaveData.resolve_difficulty_list(wave.unlock_zombies, difficulty):
			if banned.has(String(zombie.id)):
				continue
			_add_unique(unlocked, seen, zombie)
		for zombie in WaveData.resolve_difficulty_list(wave.lock_zombies, difficulty):
			var id_text := String(zombie.id)
			if seen.has(id_text):
				seen.erase(id_text)
				unlocked = unlocked.filter(func(item): return String(item.id) != id_text)
	return unlocked


## 本关禁用的僵尸 id（关卡没有那个方法时返回空 —— 自测里的替身关卡就是这样）
static func _banned_ids(level: Resource) -> Array:
	if level == null or not level.has_method("banned_zombie_ids"):
		return []
	return level.banned_zombie_ids()


## 这一只被本关禁用了吗（第 44 轮）：**连"额外的固定出怪"与旗帜僵尸也要拦**，
## 否则"禁用"这件事就会有一条绕过路径（例如某一关禁用了旗帜僵尸，
## 而它的旗帜波仍然按缺省规则免费出一只）。
static func _is_banned(level: Resource, data: Resource) -> bool:
	if level == null or data == null or not level.has_method("is_zombie_banned"):
		return false
	return bool(level.is_zombie_banned(data))



# ---------------------------------------------------------------------------
# 固定出怪列表
# ---------------------------------------------------------------------------

## 取这一波的"额外固定出怪"条目（第 1 步）。
##
## 缺省规则（业主第 29 轮）：普通波没有；旗帜波为一个旗帜僵尸。
## 单波可以用 `extra_spawns_overridden = true` 显式覆盖（空数组 = 真的没有）。
static func _extra_entries(level: Resource, wave: Resource) -> Array:
	if wave.extra_spawns_overridden:
		return wave.extra_spawns
	if not wave.extra_spawns.is_empty():
		return wave.extra_spawns
	if wave.is_flag_wave:
		return level.flag_default_extra_spawns() if level.has_method("flag_default_extra_spawns") else []
	return []


## 把一组固定出怪条目展开成队列项。
##
## 两种写法都认（见 `wave_data.gd` 的文件头）：
##   `{"zombie": .., "count": 3, "row": 2}` 与 `{"spawns": [{...}, {...}]}`
##
## 中途遇到坏数据（不是字典 / 没有 zombie / 行号越界）时**跳过这一只并报告**，
## 不让整波出不来 —— 这与业主"不要让游戏陷入死锁或崩溃"的要求一致。
static func _append_entries(queue: Array, entries: Array, level: Resource,
		stagger: Dictionary, rng, _start_index: int, is_extra: bool) -> void:
	for entry in entries:
		if entry is Dictionary and entry.has("spawns"):
			var nested = entry.get("spawns")
			if nested is Array:
				_append_entries(queue, nested, level, stagger, rng, queue.size(), is_extra)
			else:
				push_error("[wave] 固定出怪的 spawns 不是数组：%s" % str(entry))
			continue
		var problem := WaveData.check_spawn_entry(entry)
		if problem != "":
			push_error("[wave] 固定出怪条目非法，已跳过：%s" % problem)
			continue
		var item: Dictionary = entry
		var data: Resource = WaveData.spawn_entry_zombie(item)
		if data == null:
			push_error("[wave] 固定出怪条目里的僵尸认不出来，已跳过：%s" % str(item))
			continue
		if _is_banned(level, data):
			# 第 44 轮：被本关禁用的僵尸**任何路径都不出场**（见 `_is_banned()`）
			continue
		var count := int(item.get("count", 1))

		for _i in count:
			var row := _resolve_row(level, int(item.get("row", WaveData.RANDOM_ROW)), rng)
			if row < 0:
				push_error("[wave] 固定出怪的行号越界，已跳过：%s" % str(item))
				continue
			queue.append({
				"data": data,
				"row": row,
				"delay_cs": _next_delay(stagger, rng),
				"is_extra": is_extra,
			})


## 条目里的 `row`：`-1`（或没写）= 让系统挑一个合法行，其余原样返回。
static func _resolve_row(level: Resource, row: int, rng) -> int:
	if row == WaveData.RANDOM_ROW:
		return _random_row(level, rng)
	var rows := _row_count(level)
	if row < 0 or row >= rows:
		return -1
	return row


# ---------------------------------------------------------------------------
# 行与错峰
# ---------------------------------------------------------------------------

## 本关的草坪行数（关卡推出来的行数，最小 1）
##
## ⚠ 第 42 轮起走 `LevelData.resolved_lawn_rows()`：`lawn_rows` 的缺省值变成了 0
##   （= "没有显式指定，用**地图类型**的行数"），因此**不能**再直接读那个字段
##   —— 否则随机会算出一个不存在的行（`randi_range(0, -1)`）。
##   这里的 `has_method` 守卫只是为了兼容自测里那种"只声明了 `lawn_rows` 的替身关卡"。
static func _row_count(level: Resource) -> int:
	if level == null:
		return 1
	if level.has_method("resolved_lawn_rows"):
		return maxi(1, int(level.resolved_lawn_rows()))
	return maxi(1, int(level.lawn_rows))


## **本关真正能出僵尸的行**（升序；第 58 轮新增）。
##
## ⚠ 教程关只启用**中间几行**草坪，其余是**裸泥土地**（`LevelData.is_lawn_row()`）——
##   裸泥土地上**既不能种植物、也不会出僵尸**（业主第 58 轮的原话只说"其余4 行草坪
##   为裸泥土地"，但"僵尸不会走进一片空地"是同一件事的两面：那一行没有植物，
##   僵尸走过去也没有任何意义）。
##   ⚠ `has_method` 守卫：自测里的替身关卡可能只有 `lawn_rows`，
##   那时退回"全部行都能出怪"（第 42 轮之前的行为，逐字不变）。
static func _spawnable_rows(level: Resource) -> Array[int]:
	var rows := _row_count(level)
	if level == null or not level.has_method("is_lawn_row"):
		var all: Array[int] = []
		for row in rows:
			all.append(row)
		return all
	var result: Array[int] = []
	for row in rows:
		if bool(level.is_lawn_row(row)):
			result.append(row)
	# ⚠ 一行都没有（例如数据写了个大于总行数的 `centered_lawn_rows`）：
	#   退回第 0 行，而不是"这一关一只僵尸都不出"—— 那样玩家会遇到
	#   "永远等不到僵尸、也永远通不了关"的死局。`--verify` 会报那个数据错误。
	if result.is_empty():
		result.append(0)
	return result


## 随机一个**能出僵尸**的行（`randi_range(第一行, 最后一行)`，因为 `_spawnable_rows()`
## 返回的是**连续**的一段 —— 居中展开的定义保证了这一点）。
static func _random_row(level: Resource, rng) -> int:
	var rows := _spawnable_rows(level)
	if rows.size() <= 1:
		return rows[0] if not rows.is_empty() else 0
	return rows[rng.randi_range(0, rows.size() - 1)]


## **整波错峰**（业主规则第 8 条；第 32 轮把作用范围从"同一行"改成"一整波"）。
##
## ── 现在的规则（第 32 轮业主的原文）──────────────────────────
##   *"我希望同一波的错峰出怪机制（ROW_GAP 等）现在不只应用于同一行的多只僵尸之间，
##   而是应用于一整波的所有僵尸之间。"*
##
##   于是**不再分行记账**：整波只有一条累加链，
##   本次延迟 = 累计值，然后累计值 += `randi_range(ROW_GAP_MIN_CS, ROW_GAP_RANDOM_MAX)`。
##   本波的第一只延迟为 0（"第一只立刻出场"），第 n 只的延迟是前面 n−1 段之和 ——
##   因此**任意相邻两只之间**都隔了 `[50, 500]` 厘秒，谁也不会与谁完全重合。
##
## ⚠ 与"分行"相比的**后果**（有意，非 bug）：僵尸不再"同一行才错开"，
##   所以一波的总时长会明显变长（10 只僵尸平均要 2.5 秒一只）。
##   业主第 31 轮亲自把这两个数值改成 50 / 500 并要求保持，因此这里不做任何补偿。
static func _next_delay(stagger: Dictionary, rng) -> int:
	var base: int = int(stagger.get(STAGGER_TOTAL, 0))
	stagger[STAGGER_TOTAL] = base + rng.randi_range(ROW_GAP_MIN_CS, ROW_GAP_RANDOM_MAX)
	return base


# ---------------------------------------------------------------------------
# 点数
# ---------------------------------------------------------------------------

## 按**小数部分的概率**取整（业主规则第 3 条）。
##
##   6.1 -> 10% 的概率 7、90% 的概率 6
##   2.6 -> 60% 的概率 3、40% 的概率 2
##   5.0 -> 5（不消耗随机数）
##
## 负数先夹到 0（预算为负没有意义）。
static func _round_by_fraction(value: float, rng) -> int:
	if value <= 0.0:
		return 0
	var whole := int(floor(value))
	var fraction := value - float(whole)
	if fraction <= 0.0:
		return whole
	return whole + (1 if rng.randf() < fraction else 0)


## 按 `spawn_weight` 加权随机取一个。
##
## 概率 = 本项的权重 ÷ 全部候选的权重之和（业主规则第 5 条）。
## 权重之和 <= 0（数据坏了）时退化成"均匀随机"，避免"谁都抽不到"。
static func _weighted_pick(candidates: Array, rng) -> Resource:
	var total := 0.0
	for zombie in candidates:
		total += maxf(0.0, float(zombie.spawn_weight))
	if total <= 0.0:
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	# ⚠ 显式标 float：`rng` 是**无类型参数**，因此 `rng.randf()` 返回 Variant，
	#   而本工程把"从 Variant 推断类型"当作错误（第 21/29 轮都踩过）。
	var roll: float = rng.randf() * total
	var accumulated := 0.0
	for zombie in candidates:
		accumulated += maxf(0.0, float(zombie.spawn_weight))
		if roll < accumulated:
			return zombie
	# 浮点误差兜底：返回最后一项（权重之和理论上已经覆盖了 roll）
	return candidates[candidates.size() - 1]


# ---------------------------------------------------------------------------
# 杂项
# ---------------------------------------------------------------------------

## 队列按 `delay_cs` 升序稳定排序（同延迟保持入队顺序，结果可复现）
static func _sorted(queue: Array) -> Array:
	var sorted := queue.duplicate()
	sorted.sort_custom(func(a, b): return int(a["delay_cs"]) < int(b["delay_cs"]))
	return sorted


## 按 id 去重地往数组里加（保持首次出现的顺序）
static func _add_unique(out: Array, seen: Dictionary, zombie: Resource) -> void:
	var id_text := String(zombie.id)
	if seen.has(id_text):
		return
	seen[id_text] = true
	out.append(zombie)


## 本文件自己用的 RNG（调用方没给时）：用关卡的固定种子，保证可复现（4.7 第 4 条）
static func _make_rng(level: Resource) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var seed_value: int = 20240501
	if level != null and "random_seed" in level:
		seed_value = int(level.random_seed)
	if seed_value == 0:
		seed_value = 20240501     # Godot 把种子 0 当作"未初始化"
	rng.seed = seed_value
	return rng


# ---------------------------------------------------------------------------
# 调试读数
# ---------------------------------------------------------------------------

## 队列的可读描述（headless 验收与调试叠层都用它）
static func describe_queue(queue: Array) -> String:
	if queue.is_empty():
		return "(空)"
	var counts := {}
	var order: Array = []
	for item in queue:
		var id_text: String = String(item["data"].id)
		if not counts.has(id_text):
			counts[id_text] = 0
			order.append(id_text)
		counts[id_text] = int(counts[id_text]) + 1
	var parts := PackedStringArray()
	for id_text in order:
		parts.append("%s x%d" % [id_text, counts[id_text]])
	var delays := PackedStringArray()
	for item in queue:
		delays.append("%s@r%d+%dcs" % [
			String(item["data"].id), int(item["row"]), int(item["delay_cs"])])
	return "%d 只 [%s]  %s" % [queue.size(), ", ".join(parts), " ".join(delays)]


## 解锁集合的可读描述
static func describe_unlocked(unlocked: Array) -> String:
	var parts := PackedStringArray()
	for zombie in unlocked:
		if zombie != null:
			parts.append(String(zombie.id))
	return "[%s]" % ", ".join(parts)
