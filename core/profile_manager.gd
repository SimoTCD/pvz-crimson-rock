extends RefCounted

## **玩家档案的管理者**（第 33 轮新增，路线图 F1）。
##
## ── 它管什么 ────────────────────────────────────────────────
##   1. `user://saves/index.json`（**档案索引**）：有哪些档案、当前用的是哪一个；
##   2. 每个档案的内容文件（`profile_<id>.json`，见 `core/player_profile.gd`）；
##   3. **当前档案**（`active()`）—— 设置与"继续冒险"都从它读。
##
## ── 业主第 33 轮的规则 ──────────────────────────────────────
##   * *"玩家档案数量**不设上限**"* -> 本文件里没有任何数量上限，也**不预建固定槽位**；
##   * *"一个玩家档案下可以储存**任意数量**的游戏进度"* -> 见 `PlayerProfile.runs`；
##   * *"存档应当储存在玩家的设备的另外的某处"* -> 见 `core/save_store.gd` 的文件头
##     （`user://`：Windows 上就在 `%APPDATA%\Godot\app_userdata\<项目名>\`）。
##
## ── 第一次运行时怎么办 ──────────────────────────────────────
##   `ensure_active()`：一个档案都没有时**自动建一个叫「玩家」的档案**并设为当前 ——
##   否则主菜单没有进度可读、设置也不知道该存进谁那里。
##   （业主没有禁止自动建档，而且"点开始冒险"也需要一个档案才写得下进度。）
##
## ── 一致性约定（很重要）────────────────────────────────────
##   * **索引与档案文件可能不同步**（例如手工删了某个文件）：`load_all()` 会以
##     "文件真实存在"为准重建索引，因此不会出现"点进去发现档案不见了"；
##   * 所有写操作都**立刻落盘**（一次点击最多写两个小文件），不靠"退出时统一保存"
##     —— 崩溃 / 被杀进程时进度不会丢。
##
## ⚠ 静态状态（`_index` / `_active`）在**同一个进程**里跨场景存活（本工程没有 autoload，
##   沿用"一律 preload + static"的约定）。自测里可以用 `reset_for_test()` 清干净。
##
## 实现约定：不使用 class_name，一律通过
##   const ProfileManager = preload("res://core/profile_manager.gd")
## 引用。

const SaveStore = preload("res://core/save_store.gd")
const PlayerProfile = preload("res://core/player_profile.gd")

## 索引文件名
const INDEX_FILE := "index.json"
## 索引的结构版本
const INDEX_VERSION := 1

## 索引内容：`{"active_id": "...", "profiles": [{"id":.., "name":.., "created_at":.., "last_used_at":..}]}`
static var _index: Dictionary = {}
static var _loaded: bool = false
## 当前档案（PlayerProfile 实例；没有档案时为 null）
static var _active = null


# ---------------------------------------------------------------------------
# 载入
# ---------------------------------------------------------------------------

## 读索引（只在第一次调用时真的读盘；之后走内存）
static func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	SaveStore.ensure_dir()
	var raw := SaveStore.read_json(INDEX_FILE)
	var entries: Array = []
	var raw_profiles = raw.get("profiles", [])
	if raw_profiles is Array:
		for item in raw_profiles:
			if not (item is Dictionary):
				continue
			var entry: Dictionary = item
			var profile_id := String(entry.get("id", ""))
			if profile_id == "":
				continue
			entries.append({
				"id": profile_id,
				"name": String(entry.get("name", "玩家")),
				"created_at": int(entry.get("created_at", 0)),
				"last_used_at": int(entry.get("last_used_at", 0)),
			})
	_index = {
		"version": INDEX_VERSION,
		"active_id": String(raw.get("active_id", "")),
		"profiles": entries,
	}
	# 以"文件真实存在"为准清理索引（手工删过文件 / 上次没写完）
	var alive: Array = []
	for entry in entries:
		if SaveStore.exists(PlayerProfile.file_name_for(String(entry["id"]))):
			alive.append(entry)
	_index["profiles"] = alive
	if _active == null and String(_index["active_id"]) != "":
		_active = PlayerProfile.load_by_id(String(_index["active_id"]))
		if _active == null:
			_index["active_id"] = ""


## 清空内存状态并重新读盘（自测用；正常游戏不需要）
static func reload_all() -> void:
	_loaded = false
	_active = null
	_index = {}
	load_all()


## **自测用**：把存档根目录指到别处 + 清空内存状态
static func reset_for_test(root_path: String) -> void:
	SaveStore.set_root(root_path)
	reload_all()


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 全部档案的**元信息**（id / 名字 / 时间），顺序 = 创建顺序
static func profiles() -> Array:
	load_all()
	return _index.get("profiles", [])


static func profile_count() -> int:
	return profiles().size()


## 某个档案的元信息（没有则 `{}`）
static func meta_of(profile_id: String) -> Dictionary:
	for entry in profiles():
		if String(entry["id"]) == profile_id:
			return entry
	return {}


## **按 id 拿到档案对象**（`PlayerProfile` 实例；没有则 null）。
##
## ⚠ 第 57 轮新增：存档栏要按"**每一个**档案"分别显示它自己的难度颜色与奖杯，
##   而 `profiles()` 给的只是**元信息**（id / 名字 / 时间），拿不到难度。
##   因此这里补一个"按 id 读档案"的口子。
## ⚠ 它会**真的读盘**（每个档案一个文件）—— 存档栏每次重画都调它会略慢，
##   但存档数量不设上限这件事本身说明实际数量很少（读几个 JSON 完全可以接受）。
static func profile_by_id(profile_id: String):
	load_all()
	if profile_id == "":
		return null
	# 已经在内存里就是它（当前档案）
	if _active != null and _active.id == profile_id:
		return _active
	return PlayerProfile.load_by_id(profile_id)


## **当前档案**（`PlayerProfile` 实例；没有则 null）。
## ⚠ 调用方应该用 `ensure_active()` 保证它非空（除非它自己知道不需要档案，例如 `--verify`）。
static func active():
	load_all()
	return _active


static func active_id() -> String:
	load_all()
	return String(_index.get("active_id", ""))


static func has_profile() -> bool:
	return profile_count() > 0


# ---------------------------------------------------------------------------
# 改
# ---------------------------------------------------------------------------

## **保证有一个当前档案**：没有档案就自动建一个「玩家」，有档案但没选就选第一个。
static func ensure_active():
	load_all()
	if _active != null:
		return _active
	if not has_profile():
		var created = create_profile("")
		if created != null:
			select_profile(created.id)
		return _active
	select_profile(String(profiles()[0]["id"]))
	return _active


## 新建一个档案（自动起名 / 自动设为当前）。返回新档案（失败时 null）。
##
## `profile_name` 为空时按"玩家 N"起名（N = 现有档案数 + 1，重名时往后加）。
static func create_profile(profile_name := ""):
	load_all()
	var wanted := PlayerProfile.sanitize_name(profile_name)
	if wanted == "":
		wanted = _auto_name()
	var profile = PlayerProfile.create(wanted)
	if profile == null:
		return null
	if not profile.save():
		return null
	var entries: Array = _index.get("profiles", [])
	entries.append({
		"id": profile.id,
		"name": profile.name,
		"created_at": profile.created_at,
		"last_used_at": profile.last_used_at,
	})
	_index["profiles"] = entries
	# 新建之后自动切过去（玩家刚建完档案，下一步多半就是玩它）
	_active = profile
	_index["active_id"] = profile.id
	_save_index()
	return _active


## 切换当前档案。返回是否成功。
static func select_profile(profile_id: String) -> bool:
	load_all()
	if meta_of(profile_id).is_empty():
		return false
	var profile = PlayerProfile.load_by_id(profile_id)
	if profile == null:
		return false
	_active = profile
	_index["active_id"] = profile_id
	_touch(profile)
	_save_index()
	return true


## 改名（同时更新索引与档案文件）
static func rename_profile(profile_id: String, new_name: String) -> bool:
	load_all()
	var wanted := PlayerProfile.sanitize_name(new_name)
	if wanted == "":
		return false
	var entries: Array = _index.get("profiles", [])
	for entry in entries:
		if String(entry["id"]) == profile_id:
			entry["name"] = wanted
			_index["profiles"] = entries
			if _active != null and _active.id == profile_id:
				_active.name = wanted
				_active.save()
			_save_index()
			return true
	return false


## **删掉一个档案**（连它的全部游戏进度一起删）。返回是否成功。
##
## 删掉当前档案之后：若还有别的档案就切到第一个，否则把当前档案清空
## （下一次 `ensure_active()` 会再自动建一个）。
static func remove_profile(profile_id: String) -> bool:
	load_all()
	var entries: Array = _index.get("profiles", [])
	var found := false
	var kept: Array = []
	for entry in entries:
		if String(entry["id"]) == profile_id:
			found = true
			continue
		kept.append(entry)
	if not found:
		return false
	# 先删内容文件，再改索引：万一中途失败，索引里还留着它 -> `load_all()` 会清掉
	SaveStore.remove(PlayerProfile.file_name_for(profile_id))
	_index["profiles"] = kept
	if active_id() == profile_id:
		_active = null
		_index["active_id"] = ""
	_save_index()
	if _active == null and not kept.is_empty():
		select_profile(String(kept[0]["id"]))
	return true


## **把当前档案的内容写盘**（设置变了 / 进度变了 / 通关了都调它）。
static func save_active() -> bool:
	load_all()
	if _active == null:
		return false
	var ok: bool = _active.save()
	_touch(_active)
	_save_index()
	return ok


## 当前档案的**元信息**（主菜单那一行"名字 / 进度"用）
static func active_meta() -> Dictionary:
	load_all()
	if _active == null:
		return {}
	var meta := meta_of(_active.id)
	if meta.is_empty():
		meta = {"id": _active.id, "name": _active.name,
			"created_at": _active.created_at, "last_used_at": _active.last_used_at}
	return meta


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 自动起名："玩家 1"、"玩家 2"……（重名就往后找）
static func _auto_name() -> String:
	var index := profile_count() + 1
	var candidate := "玩家 %d" % index
	while _name_taken(candidate):
		index += 1
		candidate = "玩家 %d" % index
	return candidate


static func _name_taken(wanted: String) -> bool:
	for entry in profiles():
		if String(entry["name"]) == wanted:
			return true
	return false


## 更新"最后使用时间"（索引里那一份）
static func _touch(profile) -> void:
	var entries: Array = _index.get("profiles", [])
	for entry in entries:
		if String(entry["id"]) == profile.id:
			entry["name"] = profile.name
			entry["last_used_at"] = profile.last_used_at
	_index["profiles"] = entries


static func _save_index() -> bool:
	return SaveStore.write_json(INDEX_FILE, _index)


## 调试读数
static func describe() -> String:
	load_all()
	var active_name := "（无）"
	if _active != null:
		active_name = _active.name
	return "profiles=%d active=%s root=%s" % [profile_count(), active_name, SaveStore.root()]
