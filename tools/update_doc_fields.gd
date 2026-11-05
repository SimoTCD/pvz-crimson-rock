extends SceneTree

## **把数据类的字段表写回 `docs/ADDING_CONTENT.md`**（第 35 轮新增的文档工具）。
##
## ── 它解决什么问题 ──────────────────────────────────────────
##   `docs/ADDING_CONTENT.md` 是"新增植物 / 僵尸 / 关卡"的手册，里面有一份
##   **字段 / 类型 / 缺省值 / 可选取值**的总表。那份表是**代码的镜像**：
##   只要有人加了一个 `@export` 或改了一个缺省值，它就过时了。
##   手工维护必然忘，因此它由本脚本**生成**：
##
##     Godot_v4.7-stable_win64_console.exe --headless --path <工程> \
##         --script res://tools/update_doc_fields.gd
##
##   脚本会把文档里 `<!-- FIELDS:BEGIN -->` 与 `<!-- FIELDS:END -->` 之间的内容
##   整段替换成**当场从 `get_property_list()` 读出来的**真实字段表，
##   因此"文档里的缺省值"与"代码里的缺省值"在结构上不可能不一致。
##
## ── 它为什么要写文件 ────────────────────────────────────────
##   这是本工程唯一会改 `docs/` 的脚本。用 `ProjectSettings.globalize_path()`
##   拿到绝对路径再写（`res://` 在导出版里是只读的，而本工具只在源工程里跑）。
##
## ── 什么时候跑它（见 docs/PROJECT_RULES.md 的"文档维护"）──────
##   任何**新增/删除/改名数据字段、或改动字段缺省值**的那一轮，都必须跑一次，
##   并在报告里写明"字段表已重新生成"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 文档（绝对路径由 `ProjectSettings.globalize_path()` 求出来）
const DOC_PATH := "res://docs/ADDING_CONTENT.md"
const BEGIN_MARK := "<!-- FIELDS:BEGIN -->"
const END_MARK := "<!-- FIELDS:END -->"
## 生成块的开场白（每次都会被重写，因此只写一次在这里）
const BEGIN_NOTE := "<!-- 本段由 tools/update_doc_fields.gd 生成；手工改动会在下次运行时被覆盖 -->"

## 要列进文档的数据类（顺序 = 文档里的顺序）。
## ⚠ 加新类时**只要在这里加一行**（表头用它的文件名，正文自己会跟着变）。
const CLASSES: Array = [
	["通用字段（所有实体都继承）", "res://core/data/entity_data.gd"],
	["植物 PlantData", "res://core/data/plant_data.gd"],
	["僵尸 ZombieData", "res://core/data/zombie_data.gd"],
	["防具 ArmorData", "res://core/data/armor_data.gd"],
	["子弹 BulletData", "res://core/data/bullet_data.gd"],
	["关卡 LevelData", "res://core/data/level_data.gd"],
	["波次 WaveData", "res://core/data/wave_data.gd"],
	["波次推进参数 WavePacingData（第 63 轮；关卡级与单波级的三级覆盖）", "res://core/data/wave_pacing_data.gd"],
	["关卡表 CampaignData", "res://core/data/campaign_data.gd"],
	["融合配方 FusionRecipe", "res://core/data/fusion_recipe.gd"],
	["预制爆炸范围 ExplosionRange（第 47 轮）", "res://core/data/explosion_range.gd"],
	["图鉴条目 AlmanacEntry（第 53 轮；场景 / 增益）", "res://core/data/almanac_entry.gd"],
	["图鉴简介内容 AlmanacBriefData（第 70 轮；属性条目 + 特性，三类条目共用）", "res://core/data/almanac_brief_data.gd"],
	["通关奖励 LevelReward（第 58 轮）", "res://core/data/level_reward.gd"],
]

## 缺省值里这些"空"的写法统一成中文，读起来比 `[]` / `{}` 清楚
const EMPTY_ARRAY_TEXT := "（空数组）"
const EMPTY_DICT_TEXT := "（空字典）"


func _init() -> void:
	await process_frame
	var generated := _generate()
	var doc_path := ProjectSettings.globalize_path(DOC_PATH)
	if not FileAccess.file_exists(doc_path):
		push_error("[doc_fields] 找不到 %s（先创建它，或在里面放上 FIELDS 标记）" % DOC_PATH)
		quit(1)
		return
	var file := FileAccess.open(doc_path, FileAccess.READ)
	if file == null:
		push_error("[doc_fields] 打不开 %s" % DOC_PATH)
		quit(1)
		return
	var text := file.get_as_text()
	file.close()

	var begin_index := text.find(BEGIN_MARK)
	var end_index := text.find(END_MARK)
	if begin_index < 0 or end_index < 0 or end_index < begin_index:
		push_error("[doc_fields] %s 里找不到成对的 %s / %s" % [DOC_PATH, BEGIN_MARK, END_MARK])
		quit(1)
		return

	# 保持文件自己的换行风格（本工程的文档是 CRLF）
	var eol := "\r\n" if text.contains("\r\n") else "\n"
	var block := BEGIN_MARK + eol + BEGIN_NOTE + eol + eol \
		+ generated.replace("\n", eol).rstrip(eol) + eol + eol
	var updated := text.substr(0, begin_index) + block + text.substr(end_index)

	var out := FileAccess.open(doc_path, FileAccess.WRITE)
	if out == null:
		push_error("[doc_fields] 写不进 %s（权限？）" % DOC_PATH)
		quit(1)
		return
	out.store_string(updated)
	out.close()
	print("[doc_fields] 已更新 %s（%d 个类）" % [DOC_PATH, CLASSES.size()])
	quit()


## 生成整段 markdown（表格 + 小节标题）
func _generate() -> String:
	var parts := PackedStringArray()
	for entry in CLASSES:
		var title := String(entry[0])
		var path := String(entry[1])
		if not ResourceLoader.exists(path):
			parts.append("### %s（缺文件：`%s`）" % [title, path])
			parts.append("")
			continue
		parts.append("### %s" % title)
		parts.append("")
		parts.append("`%s`" % path)
		parts.append("")
		parts.append("| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |")
		parts.append("| --- | --- | --- | --- |")
		var script = load(path)
		var inst = script.new()
		for prop in inst.get_property_list():
			var usage: int = int(prop["usage"])
			if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
				continue
			if usage & PROPERTY_USAGE_GROUP or usage & PROPERTY_USAGE_CATEGORY:
				continue
			parts.append("| `%s` | %s | %s | %s |" % [
				String(prop["name"]),
				_type_text(int(prop["type"])),
				_value_text(inst.get(String(prop["name"]))),
				_hint_text(int(prop["hint"]), String(prop["hint_string"]))])
		parts.append("")
	return "\n".join(parts)


## 类型名。
## ⚠ `Variant` 字段（装得下数字也装得下字符串的那种，例如 `cooldown_cs`）在
##   `get_property_list()` 里的 type 是 `TYPE_NIL`，直接打出来是 "Nil" —— 那会让人
##   以为"这个字段没类型"。因此在文档里统一显示成"任意（数字或字符串）"。
func _type_text(type_id: int) -> String:
	if type_id == TYPE_NIL:
		return "任意（数字或字符串）"
	return type_string(type_id)


## 缺省值的显示文本
func _value_text(value) -> String:
	if value is Array and (value as Array).is_empty():
		return EMPTY_ARRAY_TEXT
	if value is Dictionary and (value as Dictionary).is_empty():
		return EMPTY_DICT_TEXT
	if value is String and String(value) == "":
		return "（空字符串）"
	if value == null:
		return "`null`"
	var text := str(value)
	if value is String and not String(value).is_empty():
		# 字符串要加引号，否则表格里看不出它是字符串还是记号
		if value is StringName:
			return "`&\"%s\"`" % text
		return "`\"%s\"`" % text
	if value is StringName:
		return "`&\"%s\"`" % text
	return "`%s`" % text.replace("\n", " ")


## "可选取值 / 单位"那一列
func _hint_text(hint: int, hint_string: String) -> String:
	if hint == PROPERTY_HINT_ENUM:
		return "枚举：`" + hint_string.replace(",", "` / `") + "`"
	if hint == PROPERTY_HINT_RANGE:
		return "范围：`" + hint_string + "`"
	return ""
