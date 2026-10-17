extends RefCounted

## **融合系统的唯一查找层**（第 45 轮新增）。
##
## ── 它回答什么问题 ──────────────────────────────────────────
##   给定两株植物（A = 玩家要种下的那一株，B = 格子上已有的那一株），
##   这次种植会不会融合？如果会，产物是哪一株 `PlantData`？
##
##   **唯一入口**：`result_for(id_a, id_b, profile, level)`。
##   种植层（`gameplay/battle/planting.gd`）只调它，不自己查配方表；
##   `--verify` 也调它做"数据 -> 运行时"的端到端核对。
##
## ── 判断顺序（= 设计文档 5.1 + Lead 第 45 轮的裁决）──────────────
##   1. **无序对归一**：A+B 与 B+A 命中同一条配方（5.1 第 1 条）；
##   2. 找**启用中**的命中配方（`FusionRecipe.enabled`）；
##   3. **产物 C 被本关 `banned_plants` 禁用 -> 不能融合**
##      （Lead 裁决：按"这一格已经被占用"处理，**不消耗**阳光/叶绿素/次数/冷却）；
##   4. **产物 C 玩家尚未解锁 -> 不能融合**（同上）；
##      解锁判据与 `LevelData._is_plant_unlocked()` **同一口径**：
##      档案为 null（无头自测 / 没有档案）= **全部已解锁**；
##   5. 都通过 -> 返回产物 `PlantData`（由 `core/content_registry.gd` 解析 id）。
##
## ── "同一对原料能出多种植物"的**唯一选择点**（未来功能）──────────
##   就在 `result_for()` 中间的 `results` 收集那一段：命中多条**产物不同**的启用中
##   配方时，现在**返回 null 并记一条歧义说明**（而不是随便挑一条）。
##   将来做"图鉴里配置启用哪种植物"时，**只需要改那一段的选择规则**
##   （例如按档案里记录的启用 id 过滤），不要把这个判断散到种植层 / UI / 自检里。
##   业主第 45 轮的说明：*"目前先不做这个功能，并且原则上尽可能不要设计这种东西"*。
##
## ── 实现约定 ────────────────────────────────────────────────
##   * 不使用 class_name，一律 `const Fusion = preload("res://core/fusion.gd")`；
##   * 与 `core/content_registry.gd` 同一套：**全是静态函数**，扫描结果缓存在静态
##     变量里（进程内只扫一次）。数据不会被运行时改动，因此缓存是安全的；
##     自测改了数据可以调 `reload()`；
##   * 扫描顺序**一定要确定**：文件先 `sort()`、索引按文件顺序追加 —— 于是
##     "同一对原料有多条配方"时看到的顺序在任何机器上都一样（将来做选择功能
##     也不希望它随文件系统顺序抖动）。

## 在册植物 / "产物在不在册"的唯一来源
const ContentRegistry = preload("res://core/content_registry.gd")
## 配方数据类（字段形状与 `pair_key()` / `matches()` 都在它里面）
const Recipe = preload("res://core/data/fusion_recipe.gd")

## 融合配方所在的目录（**目录就是登记处**，与 `data/plants` 同一个思路）
const RECIPE_DIR := "res://data/fusion_recipes"

## 扫描缓存
static var _recipes: Array = []
## 无序对键（`"iceberglettuce|peashooter"`）-> **启用中**的配方数组（按文件顺序）
static var _by_pair: Dictionary = {}
static var _scanned: bool = false
## 上一次扫描遇到的问题（`--verify` 读它；运行时只当警告）
static var _scan_problems: Array[String] = []
## 运行时（查询时）发现的问题：同一对原料有多条产物不同的配方、产物不在册等。
## 与扫描问题分开存：它们只有真的被查询到才会出现。
static var _runtime_notes: Array[String] = []
static var _noted: Dictionary = {}


# ---------------------------------------------------------------------------
# 扫描
# ---------------------------------------------------------------------------

## 扫一遍配方目录（进程内只做一次）。数据改动后自测可以显式调 `reload()`。
static func ensure_scanned() -> void:
	if _scanned:
		return
	_scanned = true
	_scan_problems.clear()
	_runtime_notes.clear()
	_noted.clear()
	_recipes.clear()
	_by_pair.clear()
	_scan_recipes()


## 丢掉缓存重新扫（自测 / 将来的"热重载数据"用）
static func reload() -> void:
	_scanned = false
	ensure_scanned()


static func _scan_recipes() -> void:
	var dir := DirAccess.open(RECIPE_DIR)
	if dir == null:
		_scan_problems.append("目录不存在：%s（一条融合配方都扫不到）" % RECIPE_DIR)
		return
	for file_name in _tres_files():
		var path := RECIPE_DIR + "/" + file_name
		if not ResourceLoader.exists(path):
			_scan_problems.append("%s 不存在或不能被加载" % path)
			continue
		var res = load(path)
		if res == null:
			_scan_problems.append("%s 加载失败" % path)
			continue
		if res.get_script() != Recipe:
			_scan_problems.append("%s 的脚本不是 res://core/data/fusion_recipe.gd"
				% path + "（数据类不对，这一份会被整个忽略）")
			continue
		var recipe: Resource = res
		_recipes.append(recipe)
		if not recipe.is_complete():
			# 字段名写错 / 沿用了旧写法（资源引用）都会落在这里 —— 而这类错误
			# 在 `.tres` 里是**静默**的（引擎忽略不认识的属性），因此必须报出来。
			_scan_problems.append("%s：配方不完整（plant_a_id=%s，plant_b_id=%s，result_id=%s）—— 这条配方永远不会命中"
				% [path, str(recipe.plant_a_id), str(recipe.plant_b_id),
					str(recipe.result_id)])
			continue
		if not bool(recipe.enabled):
			continue      # 停用的配方仍然留在 `all_recipes()` 里供自检，只是不入索引
		var key: String = recipe.recipe_pair_key()
		if key == "":
			continue
		var list: Array = _by_pair.get(key, [])
		list.append(recipe)
		_by_pair[key] = list
	if _recipes.is_empty():
		_scan_problems.append("%s 里没有任何可用的 .tres（融合系统一条配方都没有）"
			% RECIPE_DIR)


## 某个 `res://` 目录下的 `.tres` 文件名（**已排序**，因此结果与文件系统顺序无关）。
##
## ⚠ 导出后的 PCK 里资源会被重映射成 `x.tres.remap`；这里把 `.remap` 后缀剥掉，
##   因此同一段代码在编辑器里与导出后列出的是同一批文件
##   （与 `core/content_registry.gd` 的同一段逻辑一致）。
static func _tres_files() -> PackedStringArray:
	var names := PackedStringArray()
	var dir := DirAccess.open(RECIPE_DIR)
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


# ---------------------------------------------------------------------------
# 读
# ---------------------------------------------------------------------------

## 全部配方（**含停用的**；顺序 = 文件名排序。自检用它逐条检查）
static func all_recipes() -> Array:
	ensure_scanned()
	return _recipes.duplicate()


## 命中 `(id_a, id_b)` 的**启用中**配方（顺序确定，按文件名）。
##
## ⚠ 这是"不确定产物时"的候选列表：返回多于一条时**不要**在调用方随便挑，
##   请走 `result_for()`（唯一选择点在那边）。
static func recipes_for(id_a: StringName, id_b: StringName) -> Array:
	ensure_scanned()
	var key: String = Recipe.pair_key(id_a, id_b)
	if key == "":
		return []
	var list: Array = _by_pair.get(key, [])
	if list.is_empty():
		return []
	return list.duplicate()


## **这一次种植的融合产物**（`PlantData`；不能融合时返回 null）。
##
## `profile` 为 null = 没有档案 = 全部已解锁（与 `LevelData._is_plant_unlocked(null)`
## 同一口径）；`level` 为 null = 不检查本关禁用。
##
## 返回 null 的三种原因（调用方**一律**按"不能融合"处理，不要区分）：
##   1. 没有启用的配方命中；
##   2. 产物被本关禁用 / 玩家未解锁；
##   3. 数据有问题（产物不在册 / 同一对原料有多条产物不同的配方）。
static func result_for(id_a: StringName, id_b: StringName,
		profile = null, level = null) -> Resource:
	var candidates := recipes_for(id_a, id_b)
	if candidates.is_empty():
		return null
	# ── 同一对原料有多条配方时的**唯一选择点**（见文件头）──────────────
	#   现在按"产物 id"去重：多条配方产出**同一株**只是数据冗余（自检会给警告），
	#   仍然能融合；产出**不同**的植物则返回 null + 记一条歧义说明 ——
	#   "图鉴里启用哪一种"那个功能还没做（业主第 45 轮：目前先不做）。
	var results := {}      # 产物 id（StringName）-> 命中的第一条配方
	for recipe in candidates:
		var result_id := StringName(str(recipe.result_id))
		if result_id == &"":
			continue
		if not results.has(result_id):
			results[result_id] = recipe
	if results.is_empty():
		_note_once("empty-result:%s" % Recipe.pair_key(id_a, id_b),
			"融合配方 %s：命中的配方没有写产物 id" % _pair_label(id_a, id_b))
		return null
	if results.size() > 1:
		var ids: Array = results.keys()
		ids.sort()
		var texts := PackedStringArray()
		for item in ids:
			texts.append(str(item))
		_note_once("ambiguous:%s" % Recipe.pair_key(id_a, id_b),
			"同一对原料（%s）有 %d 条产物不同的**启用中**融合配方：%s —— "
			% [_pair_label(id_a, id_b), ids.size(), ", ".join(texts)]
			+ "现在按「不能融合」处理（返回 null）。唯一选择点在 Fusion.result_for()；"
			+ "图鉴里配置启用哪种植物的功能还没做（业主第 45 轮：目前先不做，"
			+ "并且原则上尽可能不要设计这种东西）")
		return null
	var result_id: StringName = results.keys()[0]
	var result: Resource = ContentRegistry.plant_by_id(result_id)
	if result == null:
		_note_once("missing:%s" % str(result_id),
			"融合产物「%s」不在册（data/plants 里没有它）—— 这条配方不可能生效"
			% str(result_id))
		return null
	# ── 本关禁用 / 玩家未解锁：**都视为不能融合**（Lead 第 45 轮裁决）──────
	if not _allowed_in_level(result, level):
		return null
	if not _unlocked(result, profile):
		return null
	return result


## 这次种植能不能融合（`result_for()` 的布尔包装；语义完全相同）
static func can_fuse(id_a: StringName, id_b: StringName,
		profile = null, level = null) -> bool:
	return result_for(id_a, id_b, profile, level) != null


## **产物被本关禁用了没有**（没有关卡 / 关卡没有这个接口 = 没禁用）
static func _allowed_in_level(plant: Resource, level) -> bool:
	if level == null:
		return true
	if not level.has_method("is_plant_banned"):
		return true
	return not bool(level.is_plant_banned(plant.id))


## **玩家解锁了这株产物吗**（与 `LevelData._is_plant_unlocked()` 同一口径）。
##
## ⚠ 这是本工程的**第二条**解锁判据（第一条在 `core/data/level_data.gd`）。
##   之所以不直接调那个实例方法：融合可能在没有"关卡实例"的路径上跑
##   （无头自测 / 调试 / 将来的独立融合演示），而两条判据必须字字等价：
##     档案为 null            -> 全部已解锁
##     档案没有该接口          -> 全部已解锁
##     否则                   -> `PlayerProfile.is_plant_unlocked(id)`
##   （`PlayerProfile` 那边"空名单 = 全部已解锁"的缺省已经在它自己的方法里）。
static func _unlocked(plant: Resource, profile) -> bool:
	if profile == null:
		return true
	if not profile.has_method("is_plant_unlocked"):
		return true
	return bool(profile.is_plant_unlocked(plant.id))


# ---------------------------------------------------------------------------
# 问题 / 读数的出口
# ---------------------------------------------------------------------------

## 扫描过程中攒下的问题（`--verify` 读它；运行时只当警告）。
## ⚠ 返回**副本**：调用方不该改它。
static func problems() -> Array[String]:
	ensure_scanned()
	return _scan_problems.duplicate()


## 查询时才发现的问题（歧义配方 / 产物不在册）。同一个键只记一次。
static func runtime_notes() -> Array[String]:
	ensure_scanned()
	return _runtime_notes.duplicate()


## 清掉攒下的问题（`--verify` 在开始跑之前调一次，免得读到上一次的）
static func clear_problems() -> void:
	_scan_problems.clear()
	_runtime_notes.clear()
	_noted.clear()


## 记一条"只记一次"的运行时说明（键相同的后续重复不再记）
static func _note_once(key: String, message: String) -> void:
	if _noted.has(key):
		return
	_noted[key] = true
	_runtime_notes.append(message)


## 一对原料的调试用标签（`"peashooter + iceberglettuce"`，按**归一后**的顺序）
static func _pair_label(id_a: StringName, id_b: StringName) -> String:
	var key: String = Recipe.pair_key(id_a, id_b)
	if key == "":
		return "?"
	return key.replace("|", " + ")


## 调试读数
static func describe() -> String:
	ensure_scanned()
	var enabled := 0
	for key in _by_pair.keys():
		enabled += (_by_pair[key] as Array).size()
	return "fusion: recipes=%d enabled=%d pairs=%d problems=%d notes=%d" % [
		_recipes.size(), enabled, _by_pair.size(),
		_scan_problems.size(), _runtime_notes.size()]
