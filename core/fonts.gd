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

## 字重（可变字体由系统匹配真正的字面；数值用 CSS 的常用档位）。
##
## ⚠ **第 28 轮起可以按任意字重取字体**（`of_weight()`）——业主说"一些文字的字重太小
## （笔画看上去太细），我想自行尝试修改一些文字的字重"。用法见 `docs/STYLE_GUIDE.md`：
##   ① 想改**某一处**文字的字重：把那处的 `Fonts.regular()` 换成 `Fonts.of_weight(...)`
##      或下面的语义化入口（`medium()` / `semibold()` / `black()` …）；
##   ② 想改**全局**正文的字重：直接改 `WEIGHT_REGULAR` 的数值。
const WEIGHT_LIGHT := 300
const WEIGHT_REGULAR := 400
const WEIGHT_MEDIUM := 500
const WEIGHT_SEMIBOLD := 600
const WEIGHT_BOLD := 700
const WEIGHT_BLACK := 900

static var _regular: SystemFont = null
static var _bold: SystemFont = null
## 按字重缓存的字体（同一个字重只建一次；`_make()` 会为每个家族各建一份并串成回退链）
static var _by_weight: Dictionary = {}
static var _locale: String = ""
static var _families: PackedStringArray = FAMILIES_DEFAULT


## 按当前（或指定）语言建立字体，并把它设为**全局默认字体**。
##
## 由 `scenes/main.gd` 在启动时调用一次；语言变化时可以再调一次。
static func setup(locale: String = "") -> void:
	_locale = locale if locale != "" else TranslationServer.get_locale()
	_families = families_for(_locale)
	_by_weight.clear()
	_regular = _make(WEIGHT_REGULAR)
	_bold = _make(WEIGHT_BOLD)
	_by_weight[WEIGHT_REGULAR] = _regular
	_by_weight[WEIGHT_BOLD] = _bold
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
	return of_weight(WEIGHT_REGULAR)


## 粗体（卡牌上的阳光消耗数字、伤害数字等）
static func bold() -> Font:
	return of_weight(WEIGHT_BOLD)


## 中黑（笔画比常规略粗，用于"字太小看着太细"的地方）
static func medium() -> Font:
	return of_weight(WEIGHT_MEDIUM)


## 半粗
static func semibold() -> Font:
	return of_weight(WEIGHT_SEMIBOLD)


## 极粗（伤害数字这种要"跳出来"的东西）
static func black() -> Font:
	return of_weight(WEIGHT_BLACK)


## **按字重取字体**（第 28 轮新增）。同一个字重只建一次并缓存。
##
## `weight` 用上面的 `WEIGHT_*`（也可以直接给 100~900 的任意值，
## 系统会在可变字体里挑最接近的字面；找不到就退回常规字面）。
static func of_weight(weight: int) -> Font:
	var wanted := clampi(weight, 100, 900)
	if _by_weight.has(wanted):
		return _by_weight[wanted]
	if _families.is_empty():
		setup()
	var font := _make(wanted)
	_by_weight[wanted] = font
	return font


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


## **一行文字想换个字重**：把那一处绘制代码里的 `Fonts.regular()` / `Fonts.bold()`
## 换成 `Fonts.of_weight(600)` 之类即可，其余绘制代码不用动。
## 每个界面的文字在哪个文件的哪一行绘制，见 `docs/STYLE_GUIDE.md` 的对照表。

static func _apply_default(font: Font) -> void:
	var theme := ThemeDB.get_default_theme()
	if theme != null:
		theme.default_font = font
