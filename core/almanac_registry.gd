extends RefCounted

## **图鉴注册表：`res://data/almanac/` 下所有"场景 / 增益"条目的唯一出处**（第 53 轮新增）。
##
## ── 为什么需要它 ────────────────────────────────────────────
##   图鉴的四个大类里，**植物与僵尸**已经有 `core/content_registry.gd`
##   （目录即登记处，顺序来自 `data/content_order.tres`）；而**场景与增益**
##   在这一轮之前根本不存在 —— 见 `core/data/almanac_entry.gd` 的文件头。
##
##   本文件就是它们的那一半：扫 `data/almanac/`、按 `kind` 分组、按显示顺序排好。
##   于是"图鉴要显示什么"在 `core/almanac.gd` 里**只有一处**汇编点：
##   植物 / 僵尸问 `ContentRegistry`，场景 / 增益问本文件。
##
## ── 三条约定 ────────────────────────────────────────────────
##   1. **目录即登记处**：加一条场景 / 增益 = 往 `data/almanac/` 放一个 `.tres`，
##      不需要在别处写第二遍。
##   2. **顺序确定**：先按 `display_order` 升序、相同再按 `id` 字典序 ——
##      与文件系统给出的文件名顺序无关（否则同一批数据在不同机器上顺序不同）。
##   3. **静态缓存**：数据在运行期不会变，扫描结果缓存在静态变量里；
##      自测改了数据可以调 `reload()`（与 `ContentRegistry` 同一套做法）。
##
## 实现约定：不使用 class_name，一律通过
##   const AlmanacRegistry = preload("res://core/almanac_registry.gd")
## 引用。

const AlmanacEntry = preload("res://core/data/almanac_entry.gd")

## 图鉴条目所在的目录（**目录就是登记处**）
const DIR := "res://data/almanac"

## 扫描缓存
static var _entries: Array = []
static var _by_id: Dictionary = {}
static var _by_kind: Dictionary = {}
static var _scanned: bool = false
## 上一次扫描遇到的问题（`--verify` 读它；运行时只当警告，界面该显示什么还显示什么）
static var _problems: Array[String] = []


# ---------------------------------------------------------------------------
# 扫描
# ---------------------------------------------------------------------------

## 扫一遍目录（进程内只做一次）。数据改动后自测可以显式调 `reload()`。
static func ensure_scanned() -> void:
	if _scanned:
		return
	_scanned = true
	_problems.clear()
	_entries = []
	_by_id = {}
	_by_kind = {}
	var dir := DirAccess.open(DIR)
	if dir == null:
		_problems.append("目录不存在：%s（图鉴的「场景 / 增益」两页会是空的）" % DIR)
		return
	for file_name in _tres_files_in(DIR):
		var path := DIR + "/" + file_name
		if not ResourceLoader.exists(path):
			_problems.append("%s 不存在或不能被加载" % path)
			continue
		var res = load(path)
		if res == null:
			_problems.append("%s 加载失败" % path)
			continue
		if res.get_script() != AlmanacEntry:
			_problems.append("%s 的脚本不是 res://core/data/almanac_entry.gd"
				% path + "（数据类不对，这一份会被整个忽略）")
			continue
		var entry: Resource = res
		var id_text := String(entry.id).strip_edges()
		if id_text == "":
			_problems.append("%s：没有写 id（这一条永远不会出现在图鉴里）" % path)
			continue
		if _by_id.has(id_text):
			_problems.append("%s：id「%s」与另一份文件重复（后加载的那一条被忽略）"
				% [path, id_text])
			continue
		if not AlmanacEntry.is_valid_kind(entry.kind):
			_problems.append("%s：kind = %s 不在清单里（%s）"
				% [path, str(entry.kind), AlmanacEntry.KIND_HINT])
			continue
		_by_id[id_text] = entry
		_entries.append(entry)
		var kind_token := AlmanacEntry.normalize_kind(entry.kind)
		var list: Array = _by_kind.get(kind_token, [])
		list.append(entry)
		_by_kind[kind_token] = list
	for kind_token in AlmanacEntry.ALL_KINDS:
		var list: Array = _by_kind.get(kind_token, [])
		list.sort_custom(func(a, b):
			var order_a := int(a.display_order)
			var order_b := int(b.display_order)
			if order_a != order_b:
				return order_a < order_b
			return String(a.id) < String(b.id))
		_by_kind[kind_token] = list


## 丢掉缓存重新扫（自测 / 将来的"热重载数据"用）
static func reload() -> void:
	_scanned = false
	ensure_scanned()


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


# ---------------------------------------------------------------------------
# 读
# ---------------------------------------------------------------------------

## 全部在册条目（**顺序 = 扫描顺序**；按 `kind` 取用请走 `entries_of()`）
static func entries() -> Array:
	ensure_scanned()
	return _entries


## 某一类的全部条目（顺序 = `display_order` 升序、相同按 id）
static func entries_of(kind_value) -> Array:
	ensure_scanned()
	return _by_kind.get(AlmanacEntry.normalize_kind(kind_value), [])


## 按 id 找一条（不在册返回 null）
static func by_id(id_value) -> Resource:
	ensure_scanned()
	if id_value is StringName or id_value is String:
		return _by_id.get(String(id_value).strip_edges())
	return null


## 扫描过程中攒下的问题（`--verify` 读它）。
## ⚠ 返回的是**副本**：调用方不该改它。
static func problems() -> Array[String]:
	ensure_scanned()
	return _problems.duplicate()


## 清掉攒下的问题（`--verify` 在开始跑之前调一次，免得读到上一次的）
static func clear_problems() -> void:
	_problems.clear()


## 这一条增益的**缺省启用状态**（玩家没有手动切换过时用它）
static func default_enabled(entry) -> bool:
	if entry == null:
		return false
	return bool(entry.perk_enabled_by_default)


## 调试读数
static func describe() -> String:
	ensure_scanned()
	return "almanac registry: entries=%d env=%d mechanic=%d perk=%d problems=%d" % [
		_entries.size(),
		entries_of(AlmanacEntry.KIND_SCENE_ENVIRONMENT).size(),
		entries_of(AlmanacEntry.KIND_SCENE_MECHANIC).size(),
		entries_of(AlmanacEntry.KIND_PERK).size(),
		_problems.size()]
