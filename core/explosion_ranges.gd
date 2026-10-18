extends RefCounted

## **预制爆炸范围的唯一查找层**（第 47 轮新增）。
##
## ── 它回答什么问题 ──────────────────────────────────────────
##   爆炸 spec 里写 `"range": &"potatomine"` 时，"这种范围长什么样"从哪里来？
##   答案只有一处：本文件扫 `data/explosions/` 目录，把每个 `.tres` 按 `id` 登记。
##   `core/effects.gd` 的 `explosion_footprint()` 是**唯一的读取方**；
##   `--verify` 也调本文件做"数据 -> 运行时"的端到端核对。
##
## ── 为什么单独一层（而不是让 `Effects` 直接用 `load()`）─────────
##   * 爆炸会被大量复用（一场战斗里几十次），每次 `load()` 都要走 ResourceLoader
##     缓存查找，虽然不慢，但把"id -> 资源"这一步收在一处更容易做**校验**
##     （缺文件 / id 与文件名不一致 / 字段填错，全都在这里有话说）；
##   * 与 `core/fusion.gd` / `core/content_registry.gd` 同一套写法：
##     **全是静态函数**、扫描结果缓存在静态变量里、`reload()` 给自测用。
##
## ── 扫描顺序 ────────────────────────────────────────────────
##   文件先 `sort()`，索引按文件顺序追加 —— 于是任何机器上的结果都一样。
##
## ── 缺一份会怎样（运行时口径）────────────────────────────────
##   返回 null + 记一条 `runtime_note()`；**调用方（Effects）退回显式字段**，
##   于是数据写错时"爆炸仍然按它显式写的那一套几何炸开"，而不是静默变成 0 尺寸。
##   数据缺失属于**工程错误**，`-- --verify` 会把它报成问题（见 `problems()`）。
##
## 实现约定：不使用 class_name，一律
##   `const ExplosionRanges = preload("res://core/explosion_ranges.gd")`。

## 爆炸范围数据类（字段形状与 `describe()` 都在它里面）
const ExplosionRange = preload("res://core/data/explosion_range.gd")

## 预制爆炸范围所在的目录（**目录就是登记处**，与 `data/fusion_recipes/` 同一个思路）
const RANGE_DIR := "res://data/explosions"

## 扫描缓存
static var _ranges: Array = []
## id -> 资源
static var _by_id: Dictionary = {}
static var _scanned: bool = false
## 扫描时发现的问题（`--verify` 读它；运行时只当警告）
static var _scan_problems: Array[String] = []
## 查询时发现的问题（例如 spec 引用了一个不存在的 id）
static var _runtime_notes: Array[String] = []
static var _noted: Dictionary = {}


# ---------------------------------------------------------------------------
# 扫描
# ---------------------------------------------------------------------------

## 扫一遍目录（进程内只做一次）。数据改动后自测可以显式调 `reload()`。
static func ensure_scanned() -> void:
	if _scanned:
		return
	_scanned = true
	_scan_problems.clear()
	_runtime_notes.clear()
	_noted.clear()
	_ranges.clear()
	_by_id.clear()
	_scan_ranges()


static func _scan_ranges() -> void:
	var dir := DirAccess.open(RANGE_DIR)
	if dir == null:
		_scan_problems.append("目录不存在：%s（一个预制爆炸范围都扫不到）" % RANGE_DIR)
		return
	for file_name in _tres_files():
		var path := RANGE_DIR + "/" + file_name
		if not ResourceLoader.exists(path):
			_scan_problems.append("%s 不存在或不能被加载" % path)
			continue
		var res = load(path)
		if res == null:
			_scan_problems.append("%s 加载失败" % path)
			continue
		if res.get_script() != ExplosionRange:
			_scan_problems.append("%s 的脚本不是 res://core/data/explosion_range.gd"
				% path + "（数据类不对，这一份会被整个忽略）")
			continue
		var range_data: Resource = res
		_ranges.append(range_data)
		if not range_data.is_complete():
			# 字段名写错 / 尺寸没填 / 形状拼错都会落在这里 —— 而这类错误在 `.tres` 里是
			# **静默**的（引擎忽略不认识的属性），因此必须报出来。
			var bad := "%s：范围数据不完整（id=%s，shape=%s，row_scope=%s，width=%.0f height=%.0f radius=%.0f）" % [
				path, str(range_data.id), str(range_data.shape), str(range_data.row_scope),
				float(range_data.width_px), float(range_data.height_px),
				float(range_data.radius_px)]
			_scan_problems.append(bad)
			continue
		var id_text := String(range_data.id)
		if _by_id.has(id_text):
			_scan_problems.append("%s：id `%s` 与其他文件重复（先扫到的那一份生效）"
				% [path, id_text])
			continue
		_by_id[id_text] = range_data
		# 文件名 = id（与 `data/fusion_recipes/` 同一个约定）：名字对不上的风险是
		# "改了 id 忘了改名"，那时按 id 查仍然能查到，只是目录里看起来乱。
		var expected := id_text + ".tres"
		if file_name != expected:
			_scan_problems.append("%s：文件名应当与 id 一致（应为 %s）" % [path, expected])
	if _ranges.is_empty():
		_scan_problems.append("%s 里没有任何可用的 .tres" % RANGE_DIR)


## 某个 `res://` 目录下的 `.tres` 文件名（**已排序**，因此结果与文件系统顺序无关）。
##
## ⚠ 导出后的 PCK 里资源会被重映射成 `x.tres.remap`；这里把 `.remap` 后缀剥掉，
##   因此同一段代码在编辑器里与导出后列出的是同一批文件
##   （与 `core/fusion.gd` / `core/content_registry.gd` 的同一段逻辑一致）。
static func _tres_files() -> PackedStringArray:
	var names := PackedStringArray()
	var dir := DirAccess.open(RANGE_DIR)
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
# 查询
# ---------------------------------------------------------------------------

## 按 id 取一份范围（没有则 null，并记一条运行时说明）。
static func get_range(id) -> Resource:
	ensure_scanned()
	var token := StringName(String(id).strip_edges())
	if token == &"":
		return null
	var found = _by_id.get(String(token), null)
	if found == null:
		_note("引用了不存在的预制爆炸范围 `%s`（已有：%s）"
			% [String(token), ", ".join(ids())])
		return null
	return found


## 有这个 id 吗
static func has(id) -> bool:
	ensure_scanned()
	return _by_id.has(String(String(id).strip_edges()))


## 全部已登记的范围（按文件名排序）
static func all_ranges() -> Array:
	ensure_scanned()
	return _ranges.duplicate()


## 全部已登记的 id（按文件名排序；调试读数与错误信息用）
static func ids() -> Array:
	ensure_scanned()
	var result: Array = []
	for key in _by_id.keys():
		result.append(key)
	result.sort()
	return result


## 丢掉缓存重新扫（自测 / 将来的"热重载数据"用）
static func reload() -> void:
	_scanned = false
	ensure_scanned()


# ---------------------------------------------------------------------------
# 校验信息
# ---------------------------------------------------------------------------

## 扫描时发现的问题（`--verify` 用；运行时为空 = 数据没问题）
static func problems() -> Array[String]:
	ensure_scanned()
	return _scan_problems.duplicate()


## 查询过程中发现的问题（例如 spec 引用了不存在的 id）
static func runtime_notes() -> Array[String]:
	ensure_scanned()
	return _runtime_notes.duplicate()


## 清空运行时说明（自测清场用）
static func clear_runtime_notes() -> void:
	_runtime_notes.clear()
	_noted.clear()


## 记一条运行时说明（同一个问题只记一次，免得一场战斗刷几百条）
static func _note(text: String) -> void:
	if _noted.has(text):
		return
	_noted[text] = true
	_runtime_notes.append(text)
	push_warning("[explosion_ranges] " + text)
