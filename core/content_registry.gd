extends RefCounted

## **内容注册表：全工程"有哪些植物 / 哪些僵尸"的唯一出处**（第 44 轮新增）。
##
## ── 为什么需要它（业主第 44 轮的规格，原文）────────────────────
##   *"关卡应当仅能显式设置「本关禁用哪些植物」，而不必每一个关卡 tres 文件里都需要把
##   所有可用的植物都声明、注册 / 导入一遍，最后还要再写一遍 `available_plants`
##   （僵尸同理，最好不要还需要再写一遍 `zombie_roster`）。否则，未来要添加新的关卡或
##   新的植物时，会非常麻烦。原则上，所有关卡都能直接使用所有的植物，只要玩家已经解锁了
##   这个植物且这个植物不是融合植物且没有在本关中被禁用。"*
##   *"如果可以，请尽可能让 tres 文件不要承担包括但不限于一次次地导入 ext_resource
##   这种重复性工作。"*
##
##   在第 44 轮之前，"这一关有哪些植物"这件事**只能**靠 `data/levels/*.tres` 里那一长串
##   `ExtResource("10x_card")` + 末尾的 `available_plants` 数组来表达。于是每加一株植物
##   都要**回到每一个关卡文件里再登记一遍**，漏一个就静默地"这一关用不到它"。
##
##   现在反过来：**目录就是登记处**。`res://data/plants/` 下的每一个 `.tres` 都在册，
##   关卡只写"本关**禁用**谁"（`LevelData.banned_plants` / `banned_zombies`，写 id 字符串）。
##
## ── 三个概念（不要混）────────────────────────────────────────
##   1. **在册**（本文件）：`data/plants/`、`data/zombies/` 下的**所有**资源。
##      它是"这个游戏里有这么一株 / 这么一只"的唯一答案。
##   2. **显示顺序**（`data/content_order.tres` + `core/data/content_order.gd`）：
##      在册内容要**按什么顺序**排（选卡网格、出怪预览，将来的图鉴都用它）。
##      改顺序**只改那一个文件**，不改任何代码、也不改任何 `.tres` 里的数组。
##   3. **可携带 / 可用**（`LevelData` + `PlayerProfile`）：
##      在册 ∧ 玩家已解锁 ∧ 不是融合植物 —— 见 `LevelData.available_plant_list()`。
##
## ── 为什么不但认资源引用、还认 id 字符串 ──────────────────────
##   业主明确要求 `.tres` 里不要再一遍遍写 `ExtResource`。因此本文件提供
##   `resolve_plant()` / `resolve_zombie()`：**既认资源引用（旧的 `.tres` 照旧能用），
##   也认 id 字符串**（`&"peashooter"`）—— 后者才是新数据的推荐写法，
##   它让一份关卡文件里**只剩下两个 ext_resource**：它自己的两个脚本。
##
## ── 实现约定 ────────────────────────────────────────────────
##   * 不使用 `class_name`，一律 `const ContentRegistry = preload("res://core/content_registry.gd")`。
##   * **全部是静态函数**，扫描结果缓存在静态变量里（进程内只扫一次）。
##     数据不会被运行时改动，因此缓存是安全的；自测里改了数据可以调 `reload()`。
##   * 扫描顺序**一定要确定**：`DirAccess.get_files()` 的顺序取决于文件系统，
##     因此先 `sort()` 再按 `ContentOrder` 重排 —— 否则"同一批数据在别人机器上
##     顺序不一样"，而顺序恰好就是选卡网格的显示顺序。

const ContentOrder = preload("res://core/data/content_order.gd")

## 在册内容所在的目录（**目录就是登记处**，见文件头）
const PLANT_DIR := "res://data/plants"
const ZOMBIE_DIR := "res://data/zombies"

## 扫描缓存
static var _plants: Array = []
static var _zombies: Array = []
static var _plant_by_id: Dictionary = {}
static var _zombie_by_id: Dictionary = {}
static var _scanned: bool = false
## 上一次扫描 / 解析遇到的问题（`--verify` 与自测读它；运行时只当警告）
static var _scan_problems: Array[String] = []


# ---------------------------------------------------------------------------
# 扫描
# ---------------------------------------------------------------------------

## 扫一遍两个目录（进程内只做一次）。数据改动后自测可以显式调 `reload()`。
static func ensure_scanned() -> void:
	if _scanned:
		return
	_scanned = true
	_scan_problems.clear()
	_plants = _scan_dir(PLANT_DIR, "植物")
	_zombies = _scan_dir(ZOMBIE_DIR, "僵尸")
	_plants = _in_display_order(_plants, ContentOrder.plant_ids_in_order())
	_zombies = _in_display_order(_zombies, ContentOrder.zombie_ids_in_order())
	_plant_by_id = _index_by_id(_plants)
	_zombie_by_id = _index_by_id(_zombies)


## 丢掉缓存重新扫（自测 / 将来的"热重载数据"用）
static func reload() -> void:
	_scanned = false
	ensure_scanned()


## 扫描某个目录里的所有 `.tres`（加载失败的**跳过**并且记一条问题 ——
## "文件为什么加载不出来"由 `--verify` 的 `_check_all_resources_load()` 报根因，这里不重复报）。
static func _scan_dir(dir_path: String, what: String) -> Array:
	var out: Array = []
	if DirAccess.open(dir_path) == null:
		_scan_problems.append("目录不存在：%s（%s一个都扫不到）" % [dir_path, what])
		return out
	for file_name in _tres_files_in(dir_path):
		var path := dir_path + "/" + file_name
		if not ResourceLoader.exists(path):
			_scan_problems.append("%s 不存在或不能被加载" % path)
			continue
		var res := load(path)
		if res == null:
			_scan_problems.append("%s 加载失败" % path)
			continue
		out.append(res)
	if out.is_empty():
		_scan_problems.append("%s 里没有任何可用的 .tres" % dir_path)
	return out


## 某个 `res://` 目录下的 `.tres` 文件名（**已排序**，因此结果与文件系统顺序无关）。
##
## ⚠ 导出后的 PCK 里，资源会被重映射成 `x.tres.remap`；这里把 `.remap` 后缀剥掉，
##   因此同一段代码在编辑器里与导出后列出的是同一批文件。
static func _tres_files_in(dir_path: String) -> PackedStringArray:
	var names := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return names
	for raw in dir.get_files():
		var file_name: String = raw
		if file_name.ends_with(".remap"):
			file_name = file_name.substr(0, file_name.length() - ".remap".length())
		if not file_name.ends_with(".tres"):
			continue
		if names.has(file_name):
			continue
		names.append(file_name)
	names.sort()
	return names


## 按"显示顺序表"重排；**没登记在顺序表里的追加到末尾**（按 id 字典序）。
##
## ⚠ 这是"新加一株植物忘了登记顺序"时的兜底：它仍然会出现（不会静默消失），
##   只是排在最后。`--verify` 会为这种情况报一条**警告**，提醒把它填进顺序表。
static func _in_display_order(items: Array, order: Array) -> Array:
	var rank := {}
	for index in order.size():
		var token := String(order[index])
		if not rank.has(token):
			rank[token] = index
	var listed: Array = []
	var unlisted: Array = []
	for item in items:
		if rank.has(_id_of(item)):
			listed.append(item)
		else:
			unlisted.append(item)
	listed.sort_custom(func(a, b): return int(rank[_id_of(a)]) < int(rank[_id_of(b)]))
	unlisted.sort_custom(func(a, b): return _id_of(a) < _id_of(b))
	return listed + unlisted


static func _index_by_id(items: Array) -> Dictionary:
	var result := {}
	for item in items:
		var id_text := _id_of(item)
		if id_text != "" and not result.has(id_text):
			result[id_text] = item
	return result


static func _id_of(res: Resource) -> String:
	if res == null:
		return ""
	if "id" in res:
		return String(res.id)
	return ""


# ---------------------------------------------------------------------------
# 读
# ---------------------------------------------------------------------------

## 全部在册植物（**顺序 = 显示顺序**；选卡网格 / 图鉴都用它）
static func plants() -> Array:
	ensure_scanned()
	return _plants


## 全部在册僵尸（**顺序 = 显示顺序**；出怪预览 / 图鉴都用它）
static func zombies() -> Array:
	ensure_scanned()
	return _zombies


## 在册植物 / 僵尸的 id 名单（顺序同上）
static func plant_ids() -> Array:
	ensure_scanned()
	return _ids_of(_plants)


static func zombie_ids() -> Array:
	ensure_scanned()
	return _ids_of(_zombies)


static func _ids_of(items: Array) -> Array:
	var result: Array = []
	for item in items:
		result.append(_id_of(item))
	return result


## 按 id 找一株植物（不在册返回 null）
static func plant_by_id(id_value) -> Resource:
	ensure_scanned()
	return _plant_by_id.get(_token(id_value))


## 按 id 找一只僵尸（不在册返回 null）
static func zombie_by_id(id_value) -> Resource:
	ensure_scanned()
	return _zombie_by_id.get(_token(id_value))


## 这一株在显示顺序里的下标（不在册返回 -1）。
##
## ⚠ 排序用它，因此**不要**在别处自己算"谁在前"（那会写出第二套顺序规则）。
static func plant_index(id_value) -> int:
	ensure_scanned()
	var id_text := _token(id_value)
	for index in _plants.size():
		if _id_of(_plants[index]) == id_text:
			return index
	return -1


static func zombie_index(id_value) -> int:
	ensure_scanned()
	var id_text := _token(id_value)
	for index in _zombies.size():
		if _id_of(_zombies[index]) == id_text:
			return index
	return -1


## **把一份数据里写的"植物"解析成资源**（**唯一**入口）。
##
## 认三种写法：
##   * `null` / 空 -> null；
##   * **资源引用**（旧的 `.tres` 这么写，照旧正确）；
##   * **id 字符串 / StringName**（`&"peashooter"`，新数据的推荐写法 —— 不需要 ExtResource）。
static func resolve_plant(value) -> Resource:
	if value == null:
		return null
	if value is Resource:
		return value
	return plant_by_id(value)


## 把一份数据里写的"僵尸"解析成资源（写法与 `resolve_plant()` 完全相同）
static func resolve_zombie(value) -> Resource:
	if value == null:
		return null
	if value is Resource:
		return value
	return zombie_by_id(value)


## **把一串"植物"（可能是资源、可能是 id）解析成资源数组**（跳过解析不出来的）。
##
## `what` 只用于**问题描述**（"第 3 项"这种），因此调用方能把错指向具体位置。
static func resolve_plants(values: Array, what: String = "") -> Array:
	var result: Array = []
	for index in values.size():
		var res := resolve_plant(values[index])
		if res == null:
			_note_unresolved(values[index], what, index, "植物")
			continue
		result.append(res)
	return result


static func resolve_zombies(values: Array, what: String = "") -> Array:
	var result: Array = []
	for index in values.size():
		var res := resolve_zombie(values[index])
		if res == null:
			_note_unresolved(values[index], what, index, "僵尸")
			continue
		result.append(res)
	return result


static func _note_unresolved(value, what: String, index: int, kind: String) -> void:
	var where := what if what != "" else "名单"
	_scan_problems.append("%s 第 %d 项：认不出这个%s（既不是资源引用，也不在册）：%s"
		% [where, index + 1, kind, str(value)])


## 扫描 / 解析过程中攒下的问题（`--verify` 与自测读它）。
## ⚠ 返回的是**副本**：调用方不该改它。
static func scan_problems() -> Array[String]:
	ensure_scanned()
	return _scan_problems.duplicate()


## 清掉攒下的问题（`--verify` 在开始跑之前调一次，免得读到上一次的）
static func clear_problems() -> void:
	_scan_problems.clear()


## 这个值是不是一个"在册的"id（`--verify` 用它区分"认不出"与"不在册"）
static func has_plant(id_value) -> bool:
	return plant_by_id(id_value) != null


static func has_zombie(id_value) -> bool:
	return zombie_by_id(id_value) != null


## 归一成 id 记号（`String` / `StringName` -> `String`；其它类型返回空串）
static func _token(value) -> String:
	if value is StringName or value is String:
		return String(value)
	if value is Resource:
		return _id_of(value)
	return ""


## 调试读数
static func describe() -> String:
	ensure_scanned()
	return "content: plants=%d zombies=%d order=%s problems=%d" % [
		_plants.size(), _zombies.size(),
		"ok" if not ContentOrder.plant_ids_in_order().is_empty() else "empty",
		_scan_problems.size()]
