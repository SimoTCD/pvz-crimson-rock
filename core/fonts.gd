extends RefCounted

## 全局字体（第 15 轮新增）。
##
## ── 目标（Project Owner 要求）────────────────────────────────
##   所有文字共用一个**可随语言变化的字体家族链**，缺字时按顺序回退。
##   简体中文下：西文优先 Roboto Slab → Roboto，中文交给 HarmonyOS Sans SC →
##   Noto Sans SC → …（哪一层没有这个字就往下找）。
##
## ── 做法 ────────────────────────────────────────────────────
##   Godot 的 `SystemFont` 支持 `font_names`（按优先级排的字体名数组），
##   由 TextServer 逐字回退——正好就是"家族链"。再开 `allow_system_fallback`
##   让系统在整条链都缺字时兜底（例如生僻字、emoji）。
##
## ⚠ 现在用的是**本机已安装的系统字体**（Project Owner 本机确认装着
##   Roboto Slab / Roboto / HarmonyOS Sans SC）。
##   将来把字体文件**装进游戏**时，改成 `FontFile` + `fallbacks` 数组即可，
##   **本文件的对外接口不变**：`setup()` / `regular()` / `bold()`。
##
## ── 字重 ────────────────────────────────────────────────────
##   Roboto Slab 与 HarmonyOS Sans SC 都是**可变字体**，所以粗体可以靠
##   `SystemFont.font_weight = 700` 让系统挑真正的粗体字面，
##   而不是用 `FontVariation.variation_embolden` 把常规字面"描粗"（会糊）。
##
## 实现约定：不使用 class_name，一律通过
##   const Fonts = preload("res://core/fonts.gd")
## 引用。

## 各语言下的字体家族链（按优先级）。键是 locale，`default` 是兜底。
##
## 清单里可以放心写"这台机器上没有的名字"：找不到的名字会被直接跳过。
## 这样同一份代码在 Windows / Android / macOS / Linux 上都能落到合适的字体。
##
## 注意：常量表达式里不能写 `PackedStringArray([...])`（构造函数不算常量），
## 所以这里用普通数组字面量，运行时再转成 `PackedStringArray`。
const FAMILIES := {
	"zh_CN": [
		"Roboto Slab",          # 西文首选（Project Owner 指定）
		"Roboto",               # 西文次选
		"HarmonyOS Sans SC",    # 中文（鸿蒙黑体，可变字重）
		"Noto Sans SC",         # 中文兜底（Android / Linux 常见）
		"Noto Sans S Chinese",  # 同上的另一种家族名
		"Microsoft YaHei UI",   # Windows 中文兜底
		"PingFang SC",          # macOS 中文兜底
		"Hiragino Sans GB",     # macOS 中文兜底（旧名）
		"Segoe UI",             # Windows 西文兜底
		"Arial",
		"sans-serif",
	],
	"en": [
		"Roboto Slab",
		"Roboto",
		"Segoe UI",
		"Arial",
		"Noto Sans SC",
		"sans-serif",
	],
}
const FAMILIES_DEFAULT := [
	"Roboto Slab",
	"Roboto",
	"Noto Sans SC",
	"Segoe UI",
	"Arial",
	"sans-serif",
]

## 常规字重 / 粗体字重（可变字体由系统匹配）
const WEIGHT_REGULAR := 400
const WEIGHT_BOLD := 700

static var _regular: SystemFont = null
static var _bold: SystemFont = null
static var _locale: String = ""
static var _families: PackedStringArray = FAMILIES_DEFAULT


## 按当前（或指定）语言建立字体，并把它设为**全局默认字体**。
##
## 由 `scenes/main.gd` 在启动时调用一次；语言变化时可以再调一次。
static func setup(locale: String = "") -> void:
	_locale = locale if locale != "" else TranslationServer.get_locale()
	_families = families_for(_locale)
	_regular = _make(WEIGHT_REGULAR)
	_bold = _make(WEIGHT_BOLD)
	_apply_default(_regular)
	print("[fonts] locale=%s families=%s" % [_locale, ", ".join(_families)])


static func families_for(locale: String) -> PackedStringArray:
	if FAMILIES.has(locale):
		return PackedStringArray(FAMILIES[locale])
	# "zh_CN" / "zh_TW" / "zh" 这类前缀也认
	var short := locale.split("_")[0]
	for key in FAMILIES.keys():
		if String(key).split("_")[0] == short:
			return PackedStringArray(FAMILIES[key])
	return PackedStringArray(FAMILIES_DEFAULT)


## 常规字重（正文、卡片上的植物名等）
static func regular() -> Font:
	if _regular == null:
		setup()
	return _regular


## 粗体（卡牌上的阳光消耗数字等）
static func bold() -> Font:
	if _bold == null:
		setup()
	return _bold


static func locale() -> String:
	return _locale


static func _make(weight: int) -> SystemFont:
	var chain: Array[Font] = []

	# 每个字体家族独立创建，避免把字体选择与字形回退混为一谈。
	for family in _families:
		var font := SystemFont.new()
		font.font_names = PackedStringArray([family])
		font.font_weight = weight
		font.allow_system_fallback = false
		# 像素风游戏：关闭抗锯齿会让小字号在 4 倍放大下更"硬"，
		# 但中文在 6~8 号下会糊成一片，因此保留抗锯齿（1.8 已确认：UI 文字不参与像素化）。
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		chain.append(font)

	# 显式建立回退链：当前字体缺少字形时，尝试下一个字体。
	for i in range(chain.size() - 1):
		chain[i].fallbacks = [chain[i + 1]]

	return chain[0] as SystemFont

static func _apply_default(font: Font) -> void:
	var theme := ThemeDB.get_default_theme()
	if theme != null:
		theme.default_font = font
