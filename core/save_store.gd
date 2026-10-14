extends RefCounted

## **存档的底层读写**（第 33 轮新增，路线图 F1 的地基）。
##
## ── 存在哪里（业主第 33 轮的要求）────────────────────────────
##   业主：*"玩家档案应当储存在玩家的设备的另外的某处，例如 Windows 则可以储存到某个
##   常用的位置（`C:\Users\用户\AppData` 之类的大部分软件会把档案信息储存到的安全的位置），
##   安卓同理。"*
##
##   本工程用 Godot 的 `user://` —— 它**正是**业主说的那个位置，而且**跨平台同一套代码**：
##
##   | 平台 | `user://` 的实际路径 |
##   |---|---|
##   | Windows | `%APPDATA%\Godot\app_userdata\<项目名>\`（就在 AppData 下） |
##   | Linux | `~/.local/share/godot/app_userdata/<项目名>/` |
##   | Android | 应用私有目录（`/data/data/<包名>/files/`，不 root 拿不到、卸载即清除） |
##   | macOS | `~/Library/Application Support/Godot/app_userdata/<项目名>/` |
##
##   绝对路径随时可以用 `absolute_root()` 问出来（调试读数与"报告 bug"用得上）。
##   **不要把存档写进工程目录**：那样打成的包在别人机器上会写不进去，而且会污染 git。
##
## ── 文件格式 ────────────────────────────────────────────────
##   一律 **UTF-8 JSON**（人能读、出问题能手工救），每个档案一个文件：
##
##   ```
##   user://saves/
##     index.json              # 档案索引（有哪些档案、当前用的是哪个）
##     profile_<id>.json       # 一个档案的全部内容（设置 + 任意数量的游戏进度）
##   ```
##
##   ⚠ 每个文件都带 `"format": 1`。将来改结构时靠它做迁移（第 33 轮只做"认得出就不动、
##     认不出就当作新文件"这一条，够用且绝不会崩）。
##
## ── 写盘为什么"先写临时文件再改名"──────────────────────────
##   直接覆盖写：写到一半断电/被杀进程 = 那个存档**永久损坏**。
##   先写 `<文件>.tmp` 再改名，最坏情况只是丢掉"这一次"的更新，旧存档仍然完整。
##   （改名不是原子操作，但窗口从"整个文件"缩小到"一次 rename"，这是本工程能接受的做法。）
##
## 实现约定：不使用 class_name，一律通过
##   const SaveStore = preload("res://core/save_store.gd")
## 引用。

## 存档根目录（`user://` 下的相对目录）
const DEFAULT_ROOT := "user://saves"
## 当前文件格式版本（写进每个文件，供将来的迁移用）
const FORMAT_VERSION := 1

## 存档根目录的**覆盖**（只有自测在用它：把存档写到别处，
## 免得测试把玩家真正的进度删掉/改坏）
static var _root_override: String = ""


# ---------------------------------------------------------------------------
# 路径
# ---------------------------------------------------------------------------

## 当前存档根目录（正常游戏 = `user://saves`）
static func root() -> String:
	return _root_override if _root_override != "" else DEFAULT_ROOT


## **只给自测用**：把存档根目录临时指到别处（传 "" 恢复默认）。
static func set_root(path: String) -> void:
	_root_override = path
	if _root_override != "":
		ensure_dir()


## 存档根目录的**绝对**路径（报告给玩家 / 调试读数用）
static func absolute_root() -> String:
	return ProjectSettings.globalize_path(root())


## 确保存档目录存在（第一次运行时它还不存在）。返回是否可用。
static func ensure_dir() -> bool:
	var dir := DirAccess.open(root())
	if dir != null:
		return true
	# `user://` 一定存在，因此在它下面递归建目录
	var base := DirAccess.open("user://")
	if base == null:
		push_error("[save] 打不开 user://（存档无法建立）")
		return false
	if base.make_dir_recursive(root().trim_prefix("user://").trim_prefix("/")) != OK:
		# 已经存在时也会返回非 OK，这里再确认一次
		if DirAccess.open(root()) == null:
			push_error("[save] 建不出存档目录：%s" % root())
			return false
	return true


# ---------------------------------------------------------------------------
# 读
# ---------------------------------------------------------------------------

static func exists(file_name: String) -> bool:
	return FileAccess.file_exists(_path(file_name))


## 读一个 JSON 存档。**任何异常都不会崩、也不会抛**：
##   - 文件不存在 -> 返回 `{}`（调用方按"第一次运行"处理）；
##   - 内容不是合法 JSON / 顶层不是字典 -> 把坏文件改名成 `<名字>.broken` 备份，
##     然后返回 `{}`（宁可从零开始，也不要让玩家卡在打不开的存档上）。
static func read_json(file_name: String) -> Dictionary:
	var path := _path(file_name)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[save] 打不开 %s" % path)
		return {}
	var text := file.get_as_text()
	file.close()
	if text.strip_edges() == "":
		return {}
	# ⚠ 用 `JSON.new().parse()` 而不是 `JSON.parse_string()`：前者返回错误码、
	#   由我们自己处理（备份 + 从零开始），而后者会往控制台刷一条吓人的引擎错误。
	var parser := JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		push_warning("[save] %s 不是合法 JSON（第 %d 行：%s），已备份为 .broken 并从零开始" % [
			path, parser.get_error_line(), parser.get_error_message()])
		_quarantine(file_name)
		return {}
	var data: Dictionary = parser.data
	if int(data.get("format", 0)) > FORMAT_VERSION:
		push_warning("[save] %s 的格式版本 %d 比本版本(%d)新，已备份为 .broken"
			% [path, int(data.get("format", 0)), FORMAT_VERSION])
		_quarantine(file_name)
		return {}
	return data


# ---------------------------------------------------------------------------
# 写
# ---------------------------------------------------------------------------

## 写一个 JSON 存档（先写 `.tmp` 再改名）。返回是否成功。
static func write_json(file_name: String, data: Dictionary) -> bool:
	if not ensure_dir():
		return false
	var payload := data.duplicate(true)
	payload["format"] = FORMAT_VERSION
	var path := _path(file_name)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_error("[save] 写不进 %s" % tmp)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	# ⚠ Windows 上 rename **不能覆盖已存在的文件**，因此先删旧的。
	var dir := DirAccess.open(root())
	if dir == null:
		push_error("[save] 打不开存档目录 %s" % root())
		return false
	if dir.file_exists(file_name):
		dir.remove(file_name)
	if dir.rename(tmp.get_file(), file_name) != OK:
		push_error("[save] 改名失败：%s -> %s" % [tmp, path])
		return false
	return true


## 删掉一个存档文件（不存在也算成功）。返回是否成功。
static func remove(file_name: String) -> bool:
	if not exists(file_name):
		return true
	var dir := DirAccess.open(root())
	if dir == null:
		return false
	return dir.remove(file_name) == OK


## 存档目录里所有 `.json` 的文件名（不含路径）
static func list_json() -> PackedStringArray:
	var result := PackedStringArray()
	var dir := DirAccess.open(root())
	if dir == null:
		return result
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			result.append(file_name)
	return result


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

static func _path(file_name: String) -> String:
	return "%s/%s" % [root(), file_name]


## 把坏文件改名备份（保留证据，不直接删）
static func _quarantine(file_name: String) -> void:
	var dir := DirAccess.open(root())
	if dir == null:
		return
	var target := file_name + ".broken"
	var index := 1
	while dir.file_exists(target):
		target = "%s.broken%d" % [file_name, index]
		index += 1
	dir.rename(file_name, target)


## 调试读数
static func describe() -> String:
	return "save root=%s (%d 个 json)" % [root(), list_json().size()]
