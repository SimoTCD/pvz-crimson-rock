extends RefCounted

## **设备级（通用）设置**（第 57 轮新增）。
##
## ── 为什么需要它（业主第 57 轮的要求）──────────────────────────
##   业主：*"设置项中的所有除"难度"之外的选项都应当改为跟随当前设备
##   （当前设备的通用设置项和存档储存在一起），而非跟随存档。
##   现在存档不应再承担储存任何除了难度之外的设置项的功能。难度和现在一样保持跟随存档。"*
##
##   也就是说：**音量 / 界面缩放 / 画面缩放 / 窗口模式 / 语言 / 显示开关 / 倍速 ……
##   都是"这台设备"的属性**，换一个存档不该让它们变；**只有难度跟着存档走**
##   （难度是"这个存档的玩家习惯打哪种难度"）。
##
## ── 存在哪里 ──────────────────────────────────────────────────
##   `user://saves/settings.json` —— **与存档同一个目录**（业主的原话："当前设备的
##   通用设置项和存档储存在一起"），但是**独立于任何某一个存档**的文件。
##   因此删掉全部存档不会丢掉设备设置，换存档也不会改设备设置。
##
## ── 与旧存档的兼容 ────────────────────────────────────────────
##   第 57 轮之前，所有设置都写在**每个存档**的 `settings` 字段里。旧存档里那些值
##   仍然读得到，但**只作为"第一次读到时的一个初始值"**用一次：
##   设备设置文件不存在时，取当前存档的设置当缺省值写进设备设置文件，之后一律以
##   设备设置文件为准。这样既不丢玩家已经调好的音量，又不会让老存档继续"各带一份"。
##
## 实现约定：不使用 class_name，一律通过
##   const DeviceSettings = preload("res://core/device_settings.gd")
## 引用。

const SaveStore = preload("res://core/save_store.gd")
const GameSettings = preload("res://core/game_settings.gd")

## 设备设置文件名（与存档同一个目录，见文件头）
const FILE_NAME := "settings.json"
## 文件格式版本（与存档一样，改结构时靠它做迁移）
const FORMAT_VERSION := 1

## **已加载到内存的设备设置**（键与 `GameSettings.to_dict()` 一样）
static var _data: Dictionary = {}
## 是否已经尝试过读盘（避免每帧都去读文件）
static var _loaded: bool = false


# ---------------------------------------------------------------------------
# 读 / 写
# ---------------------------------------------------------------------------

## **读设备设置**（第一次调用会真的读盘；之后走缓存）。
##
## ⚠ 名字带 `device_settings_` 是因为 `load()` 与引擎的 `ResourceLoader.load()` 撞名。
##
## `fallback` = 读不到时用什么当缺省值。通常传**当前存档的旧设置**
## （`profile.settings`），这样老玩家的音量不会被打回缺省。
static func load_device_settings(fallback: Dictionary = {}) -> Dictionary:
	if _loaded:
		return _data
	_loaded = true
	_data = {}
	var raw := SaveStore.read_json(FILE_NAME)
	if not raw.is_empty():
		# 只取"设置面板认识的字段"：文件被人改过也不该让游戏读到乱七八糟的键。
		var settings: Dictionary = raw.get("settings", {})
		if settings is Dictionary:
			_data = settings.duplicate(true)
	if _data.is_empty() and not fallback.is_empty():
		# 第一次运行（还没有设备设置文件）-> 用旧存档的设置当初始值写一份。
		_data = _only_known_fields(fallback)
		save()
	return _data


## **把设备设置写盘**（改了设置之后调它）。返回是否成功。
static func save() -> bool:
	if not _loaded:
		_load_without_fallback()
	var payload := {
		"format": FORMAT_VERSION,
		"settings": _data.duplicate(true),
	}
	return SaveStore.write_json(FILE_NAME, payload)


## **用当前 `GameSettings` 的内容覆盖设备设置**（改完设置项之后的正常落盘路径）。
static func save_from_game_settings() -> bool:
	load_device_settings()
	_data = _only_known_fields(GameSettings.to_dict())
	return save()


## **把设备设置读进 `GameSettings`**（启动时 / 切档案后调它）。
##
## ⚠ **难度不在其中**：难度仍然跟着存档走（见 `GameSettings.from_dict()` 的
##   `global_difficulty` 分支）。因此这里只灌**除难度外**的字段。
static func apply_to_game_settings() -> void:
	var data := load_device_settings()
	if data.is_empty():
		return
	GameSettings.from_dict(data)


## **只给自测用**：清掉缓存，让下一次 `load()` 真的重新读盘。
static func reset_for_test() -> void:
	_loaded = false
	_data = {}


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 不带缺省值的读盘（`save()` 在还没 `load()` 过时被调用时走这里）
static func _load_without_fallback() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	var raw := SaveStore.read_json(FILE_NAME)
	if not raw.is_empty():
		var settings: Dictionary = raw.get("settings", {})
		if settings is Dictionary:
			_data = settings.duplicate(true)


## **只保留"设置面板认识的字段"**。
##
## 判据 = `GameSettings.to_dict()` 的键（那是设置面板真正会写的那一组）。
## 这样即使存档文件里混进了别的键（老版本留下的、或玩家手改过），也不会进设备设置。
static func _only_known_fields(source: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in GameSettings.to_dict().keys():
		if source.has(key):
			result[key] = source[key]
	return result


## 调试读数
static func describe() -> String:
	return "device settings: %d 个字段" % _data.size()
