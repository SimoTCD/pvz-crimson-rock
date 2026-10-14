extends RefCounted

## **语言清单 + "把某个语言真正装上去"**（第 39 轮新增）。
##
## ── 为什么单独一个文件 ────────────────────────────────────────
##   第 39 轮业主要求：两个入口（主菜单右上角的 `中/En` 按钮、设置面板里的语言下拉）
##   要指向**同一个**切换语言的入口，而且**不要**做成"中文 <-> 英文"来回拨的开关
##   （将来要支持更多语言）。因此"语言有哪些 / 下一个是哪个 / 怎么装上去"收在本文件，
##   UI 只负责显示与转发。
##
## ── 三件事分得很清（改语言时先看这张表）──────────────────────
##   | 谁 | 负责什么 |
##   |---|---|
##   | `core/locales.gd`（本文件） | **语言清单**、当前语言、下一个语言、把它装上去 |
##   | `core/game_settings.gd` | **玩家选了哪一个**（存档里的 `language` 字段）+ 唯一入口 `set_language()` / `toggle_language()` |
##   | `ui/main_menu.gd` / `ui/settings_panel.gd` | 只显示与转发（不含任何语言知识） |
##
## ── "装上去" = 两件事（都在 `apply()` 里，调用方不会漏掉第二件）──
##   ① `TranslationServer.set_locale()` —— 此后 `tr()` 返回那个语言的文本；
##   ② `Fonts.setup()` —— 字体**家族链**是按语言选的（见 `core/fonts.gd` 的 `FAMILIES`：
##      中文需要中文回退字体，英文链更短），所以换语言必须重建字体。
##
## ⚠ **加一门新语言要改几处**（第 39 轮起）：
##   1. 本文件的 `ALL` 加一个语言代码；
##   2. `translations/strings.csv` 加**一列**（第一行的列名 = 语言代码），并给每个键填值；
##   3. `translations/strings.csv` 里加两个"语言自称"的键：`ui.language.<代码>`
##      （例如 `ui.language.ja_JP` = "日本語"，**两列都填它自己**）；
##   4. 跑一次 `--headless --import` 生成新的 `.translation`，
##      并把 `res://translations/strings.<代码>.translation` 登记进
##      `project.godot` 的 `internationalization/locale/translations`
##      —— ⚠ **漏了第 4 步的症状是"整屏显示键名"**（`tr()` 找不到译文就返回键名本身）。
##
## 实现约定：不使用 class_name，一律通过
##   const Locales = preload("res://core/locales.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")

## 支持的语言（**顺序 = 下拉里的顺序，也是 `中/En` 按钮循环的顺序**）。
## 第一项是缺省语言（与第 12 轮以来的事实一致：工程缺省就是简体中文）。
const ALL: Array[String] = ["zh_CN", "en_US"]
const DEFAULT := "zh_CN"

## 语言自称用的翻译键前缀（`ui.language.zh_CN` = "简体中文" / `ui.language.en_US` = "English"）。
##
## ⚠ 值是**母语自称**（endonym），CSV 里两列填同一个值 —— 这样"看不懂当前语言"的玩家
##   也能在下拉里认出自己的语言（与主菜单那个 `中/En` 按钮同一个理由）。
const LABEL_KEY_PREFIX := "ui.language."


## 这个语言代码支持吗（`en` / `zh` 这种只有语言部分的写法也算）
static func is_valid(code) -> bool:
	return _match(code) != ""


## 把任意写法归一成 `ALL` 里的一项；认不出来时返回 `DEFAULT`。
##
## 认的写法：完整代码（`en_US`）、只有语言（`en`）、大小写不同（`EN_us`）。
static func normalize(code) -> String:
	var found := _match(code)
	return found if found != "" else DEFAULT


## 语言代码在 `ALL` 里的下标（认不出来时返回缺省语言的下标）
static func index_of(code) -> int:
	var index := ALL.find(normalize(code))
	return maxi(0, index)


## 下标 -> 语言代码（越界一律夹到合法范围）—— 给"下拉框的 index"用
static func code_at(index: int) -> String:
	return ALL[clampi(index, 0, ALL.size() - 1)]


## 当前生效的语言（以 `TranslationServer` 为准，因为它才是 `tr()` 读的那一份）
static func current() -> String:
	return normalize(TranslationServer.get_locale())


## **下一个语言**（`ALL` 里循环）。`中/En` 按钮用它 —— 它不假设"只有两种语言"。
static func next_of(code) -> String:
	var index := ALL.find(normalize(code))
	if index < 0:
		return DEFAULT
	return ALL[(index + 1) % ALL.size()]


## 语言自称的翻译键（下拉框里显示的那一项）
static func label_key(code) -> String:
	return LABEL_KEY_PREFIX + normalize(code)


## **把它装上去**（`TranslationServer` + 字体链），返回真正生效的语言代码。
##
## ⚠ 这是本文件唯一的副作用入口；调用方请走 `GameSettings.set_language()`
##   （那里还要写玩家设置），不要绕过它直接 `TranslationServer.set_locale()`。
##
## ⚠ **语言没变时不重建字体**：`GameSettings.apply_all()` 每次回主菜单都会跑一遍，
##   而 `Fonts.setup()` 会为每个字重建一整条 `SystemFont` 回退链（几十个对象）——
##   每帧/每次切界面重来一遍是纯浪费（见 `PROJECT_RULES.md` 的性能一节）。
static func apply(code) -> String:
	var target := normalize(code)
	var changed := TranslationServer.get_locale() != target
	TranslationServer.set_locale(target)
	if changed or Fonts.locale() != target:
		Fonts.setup(target)
	return target


## 代码 -> 完整代码 的模糊匹配（`ALL` 里没有就返回空串）
static func _match(code) -> String:
	var text := String(code).strip_edges()
	if text == "":
		return ""
	for candidate in ALL:
		if candidate == text:
			return candidate
	# 只有语言部分（`en` / `zh`）或大小写不同都认；语言部分按 `_` 切第一段比较
	var short := text.replace("-", "_").split("_")[0].to_lower()
	for candidate in ALL:
		if candidate.split("_")[0].to_lower() == short:
			return candidate
	return ""


## 调试读数
static func describe() -> String:
	return "locales: current=%s all=%s" % [current(), str(ALL)]
