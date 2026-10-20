extends RefCounted

## 全局字体与**字体样式系统**（第 15 轮引入；第 41 轮改成"样式"结构）。
##
## ── 一、什么是"字体样式"（业主第 41 轮给的规格，原文）──────────
##   *"系统预先声明一些字体样式。每种字体样式都是一个会 fallback 的字体家族。
##   每当一处文本被显示在屏幕上时，如果它没有被规定使用什么字体，那么默认使用
##   「default」，也就是默认的字体样式（其字体家族就是现在的默认字体的字体家族）。
##   不同的语言可以显式指定每一个字体样式具体使用什么字体家族（比如繁体中文的字体样式中
##   使用 HarmonyOS Sans TC，而不是 HarmonyOS Sans SC），如果某个语言没有指定某个字体样式
##   使用什么字体家族，默认使用默认语言的字体样式。默认语言定义为简体中文。"*
##
## ── 二、★ 每个字体样式在哪里定义（一句话：**都在本文件里**）────
##   | 想知道什么 | 看哪里 |
##   |---|---|
##   | 一共有哪几种字体样式 | `STYLES`（名字清单）、`FAMILIES`（每个样式的家族链） |
##   | 某个样式在某个语言下用哪些家族 | `FAMILIES[样式][语言]`；语言键写 `"*"` = 所有语言共用同一份 |
##   | 缺省样式 / 缺省语言是什么 | `STYLE_DEFAULT`（`default`）/ `DEFAULT_LOCALE`（`zh_CN`） |
##   | 某处文字**用了**哪个样式 | 那一处的绘制：`Fonts.of_style(样式, 字重)`（对照表见 `docs/STYLE_GUIDE.md` 第 2 节）|
##   | `@export_custom(PROPERTY_HINT_ENUM, ...)` 要的提示串 | `STYLE_HINT`（将来给数据字段用） |
##
##   ⚠ `theme/default_font.tres`（`project.godot` 的 `theme/custom_font`）是
##   **`default` 样式在 `zh_CN` 下的静态副本** —— 编辑器与"启动第一帧"要用它
##   （那时 `setup()` 还没跑）。它与 `FAMILIES[default]["zh_CN"]` **必须一致**，
##   `-- --verify` 会查这一条（改了一处忘了另一处会当场报出来）。
##
## ── 三、取字体时的查找顺序（`families_for()` 实现，一处都不能少）──
##   1. `FAMILIES[样式][这个语言]`（精确匹配，例如 `"en_US"`）；
##   2. `FAMILIES[样式]["*"]`（"所有语言共用一份"的写法）；
##   3. `FAMILIES[样式][前缀相同的语言]`（`"en"` 与 `"en_US"` 互相认）；
##   4. `FAMILIES[样式][DEFAULT_LOCALE]` —— 这就是业主那句"某个语言没有指定
##      某个字体样式时，用**默认语言**的那一份"；
##   5. `FAMILIES_DEFAULT`（最后兜底，正常永远走不到；`--verify` 会查它）。
##
## ── 四、样式**不**规定字重与字号（业主明确）────────────────────
##   样式只回答"用哪些字体家族"；**字重**是取字体时的第二个参数
##   （`of_style(样式, 字重)`），**字号**由绘制处自己决定。
##   ⚠ 不要往 `FAMILIES` 里塞字重/字号 —— 那会让"给某一处换个字重"变成要改两个地方。
##
## ── 五、为什么用 `SystemFont` + 显式回退链 ────────────────────
##   Godot 的 `SystemFont` 支持 `font_names`（按优先级排的字体名数组），
##   由 TextServer 逐字回退 —— 正好就是"家族链"。本文件再**显式**把相邻两个家族
##   串成 `fallbacks`（并把 `allow_system_fallback` 关掉），于是"回退顺序"完全由
##   我们决定，不受系统默认字体影响。
##
##   ⚠ 现在用的是**本机已安装的系统字体**（业主本机确认装着 Roboto Slab / Roboto /
##   HarmonyOS Sans SC / Burbank 系列）。将来把字体文件**装进游戏**时，改成
##   `FontFile` + `fallbacks` 数组即可，**本文件的对外接口不变**。
##   清单里可以放心写"这台机器上没有的名字"：找不到的名字会被直接跳过，
##   于是同一份代码在 Windows / Android / macOS / Linux 上都能落到合适的字体。
##
## ── 六、字重 ────────────────────────────────────────────────
##   Roboto Slab 与 HarmonyOS Sans SC 都是**可变字体**，所以粗体可以靠
##   `SystemFont.font_weight = 700` 让系统挑真正的粗体字面，
##   而不是用 `FontVariation.variation_embolden` 把常规字面"描粗"（会糊）。
##
## 实现约定：不使用 class_name，一律通过
##   const Fonts = preload("res://core/fonts.gd")
## 引用。

# ---------------------------------------------------------------------------
# 样式的名字与语言
# ---------------------------------------------------------------------------

## **缺省字体样式**：任何没有规定字体的文字都用它（业主的规格）。
const STYLE_DEFAULT := &"default"
## **burbank_big**（第 41 轮新增）：PvZ 系列那种方块感很强的标题字体，
## 用在**卡牌上的阳光 / 叶绿素数值**上（业主指定）。
const STYLE_BURBANK_BIG := &"burbank_big"
## **terror**（恐怖风标题字体）：用在**开局 READY/SET/PLANT!** 与
## **大波僵尸来袭预警**这两种"大字号演出"上（见 `ui/big_text_banner.gd`）。
const STYLE_TERROR := &"terror"
## 因为西文比中文更占空间，所以需要用一种更“瘦”的西文字体，
## Cafeteria，用在一些需要控制西文字的宽度的地方。
const STYLE_CAFETERIA := &"cafeteria"

## **emoji 字体**（第 55 轮新增）：只给**图符**用（目前只有档案面板的骰子按钮 🎲）。
##
## ⚠ **为什么它不能混进正文家族链**：`core/fonts.gd` 的 `_make()` 给每个家族
##   显式关掉了 `allow_system_fallback`，回退顺序完全由我们决定。emoji 字体
##   （Segoe UI Emoji 等）是**彩色位图**字体：正文一旦缺字（例如某个生僻字），
##   掉进 emoji 字体就会变成一个彩色方块，比豆腐块还怪。因此它单开一个样式，
##   **只在这一处显式调用**。
##
## ⚠ **平台差异**（实测，见设计文档 16.60 ③）：
##   * Windows：家族名 `Segoe UI Emoji` / `Segoe UI Symbol` 能画出 🎲（本机实测）；
##   * Android / Linux：通常没有这两个家族名，需要 `Noto Color Emoji`
##     （本机没装，故 `has_char` 为 false —— 但**装了的那台机器上是有的**，
##     所以这里把几个家族名都写上，缺哪个就跳哪个）。
##   找不到任何一家时，`has_char()` 为 false，**调用方应改画矢量图**兜底
##   （档案面板的骰子就是这么做的：emoji 画不出来就画手绘骰子）。
const STYLE_EMOJI := &"emoji"

## 全部已知样式（校验 / 遍历 / 将来的下拉框用）。
const STYLES: Array[StringName] = [STYLE_DEFAULT, STYLE_CAFETERIA, STYLE_BURBANK_BIG,
	STYLE_TERROR, STYLE_EMOJI]
## `@export_custom(PROPERTY_HINT_ENUM, ...)` 要的提示串（加样式时同步加一个）
const STYLE_HINT := "default,cafeteria,burbank_big,terror,emoji"

## **默认语言**（业主指定）：某个语言没有定义某个样式时，用这个语言的那一份。
const DEFAULT_LOCALE := "zh_CN"

## 家族链：`{样式: {语言: [家族...]}}`。
##
## * 语言键写**真实语言代码** = 只对这个语言生效（可以覆盖别的语言的定义）；
## * 语言键写 **`"*"`** = 所有语言共用同一份（例如 `burbank_big` 现在就是这样）；
## * 查不到时按文件头的五步顺序回退。
##
## ⚠ 常量表达式里不能写 `PackedStringArray([...])`（构造函数不算常量），
##   所以这里用普通数组字面量，运行时再转成 `PackedStringArray`。
const FAMILIES := {
	STYLE_DEFAULT: {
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
		"en_US": [
			"Roboto Slab",
			"Roboto",
			"Segoe UI",
			"Arial",
			"Noto Sans SC",
			"sans-serif",
		],
	},
	STYLE_CAFETERIA: {
		"zh_CN": [
			"Cafeteria",
			"Cafeteria Bold",
			"Roboto Slab",
			"Roboto",
			"华康POP2体Std W9",
			"华康POP2体W9",
			"华康POP1体W5",
			"华康POP1体W5(P)",
			"MyuppyGB-Medium",
			"HarmonyOS Sans SC",    # 中文（鸿蒙黑体，可变字重）
			"Noto Sans SC",         # 中文兜底（Android / Linux 常见）
			"Noto Sans S Chinese",  # 同上的另一种家族名
			"Microsoft YaHei UI",   # Windows 中文兜底
			"PingFang SC",          # macOS 中文兜底
			"Hiragino Sans GB",     # macOS 中文兜底（旧名）
			"Arial",
			"Segoe UI",             # Windows 西文兜底
			"sans-serif",
		],
		"en_US": [
			"Cafeteria",
			"Cafeteria Bold",
			"Roboto Slab",
			"Roboto",
			"Arial",
			"Segoe UI",
			"Noto Sans SC",
			"sans-serif",
		],
	},
	STYLE_BURBANK_BIG: {
		# ⚠ 业主第 41 轮："目前所有语言里的这个字体样式是相同的字体家族"
		#   -> 用 `"*"` 表达"所有语言共用"。将来某个语言要换（例如繁体中文换
		#      HarmonyOS Sans TC），在同一个字典里加一个该语言自己的键即可。
		"zh_CN": [
			"Burbank Big Regular",  # 本机 = Burbank Big Regular Light
			"Burbank Big",          # 本机 = Burbank Big Wide（业主指定）
			"Burbank Big Rg Bd",
			"Burbank Small",        # 本机 = Burbank Small Medium
			"Roboto Slab",          # ↓ 一路回滚到基础字体（业主指定）
			"Roboto",
			"荆南波波黑",
			"华康POP2体Std W9",
			"阿里妈妈数黑体",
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
		"en_US": [
			"Burbank Big Regular",  # 本机 = Burbank Big Regular Light
			"Burbank Big",          # 本机 = Burbank Big Wide（业主指定）
			"Burbank Big Rg Bd",
			"Burbank Small",        # 本机 = Burbank Small Medium
			"Roboto Slab",          # ↓ 一路回滚到基础字体（业主指定）
			"Roboto",
			"Arial",
			# ↓ 汉字兜底：Burbank 系列**没有汉字**，万一这处文字里混进中文，
			#   这两行保证它不会变成空白/豆腐块（画数字时永远用不到）。
			"HarmonyOS Sans SC",
			"Noto Sans SC",
			"sans-serif",
		],
	},
	STYLE_TERROR: {
		"zh_CN": [
			"HouseofTerror",
			"House of Terror",
			"Roboto Slab",
			"Roboto",
			"仓耳与墨 W04",
			"TsangerYuMo W04",
			"方正剪纸简体",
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
		"en_US": [
			"HouseofTerror",
			"House of Terror",
			"Roboto Slab",
			"Roboto",
			"Segoe UI",
			"Arial",
			"Noto Sans SC",
			"sans-serif",
		],
	},
	# ── emoji（第 55 轮新增）：**所有语言共用一份** ──────────────────
	#
	# ⚠ 只给图符用（目前只有档案面板的骰子按钮 🎲）。
	#   这几家里**只有 emoji 字体才有 pictograph 字形**，因此这个链**只**
	#   在明确调用 `Fonts.of_style(Fonts.STYLE_EMOJI)` 时才生效 ——
	#   它绝不能被并进 `default` 样式（见 STYLE_EMOJI 的注释）。
	#
	# ⚠ `allow_system_fallback` 在 `_make()` 里是关掉的，于是"这台机器上
	#   没装的家族"会被直接跳过（不报错），自然落到下一个 —— 这正是
	#   我们要的跨平台行为：Windows 用 Segoe UI Emoji，Android 用
	#   Noto Color Emoji，macOS 用 Apple Color Emoji。
	STYLE_EMOJI: {
		"*": [
			"Segoe UI Emoji",     # Windows（含彩色字形）
			"Segoe UI Symbol",    # Windows 的符号变体
			"Apple Color Emoji",  # macOS / iOS
			"Noto Color Emoji",   # Android / Linux
			"Noto Emoji",         # Android 的单色变体
		],
	},
}

## 最后兜底（五步都查不到时用；`--verify` 会检查"正常不该走到这里"）。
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
## 按 **"样式|字重"** 缓存的字体（同一个组合只建一次；
## `_make()` 会为该样式的每个家族各建一份并串成回退链）
static var _cache: Dictionary = {}
static var _locale: String = ""
static var _default_families: PackedStringArray = FAMILIES_DEFAULT


# ---------------------------------------------------------------------------
# 建立与查询
# ---------------------------------------------------------------------------

## 按当前（或指定）语言建立字体，并把 **`default` 样式**设为**全局默认字体**。
##
## 由 `scenes/main.gd`（经 `core/locales.gd::apply()`）在启动时调用一次；
## 语言变化时可以再调一次（会清掉按样式/字重的缓存并重建）。
##
## ⚠ "没规定字体的文字用 default"这条规格**就是靠这一行**成立的：
##   `_apply_default()` 把 default 样式装进引擎的默认主题。
static func setup(locale: String = "") -> void:
	_locale = locale if locale != "" else TranslationServer.get_locale()
	_default_families = families_for(_locale, STYLE_DEFAULT)
	_cache.clear()
	_regular = _make(WEIGHT_REGULAR, _default_families)
	_bold = _make(WEIGHT_BOLD, _default_families)
	_cache[_cache_key(STYLE_DEFAULT, WEIGHT_REGULAR)] = _regular
	_cache[_cache_key(STYLE_DEFAULT, WEIGHT_BOLD)] = _bold
	_apply_default(_regular)
	print("[fonts] locale=%s  default=%s  styles=%s" % [
		_locale, ", ".join(_default_families), STYLE_HINT])


## **某个样式在某个语言下用哪些字体家族**（文件头第三节的五步查找）。
##
## `locale` 留空 = 当前语言；`style` 留空 = `default` 样式。
static func families_for(locale: String = "", style: StringName = STYLE_DEFAULT) -> PackedStringArray:
	var wanted_locale := locale if locale != "" else (_locale if _locale != "" else DEFAULT_LOCALE)
	var table: Dictionary = FAMILIES.get(style, {})
	if table.is_empty():
		# 未知样式：退化成 default 样式（不静默变成"没有字体"）
		return families_for(wanted_locale, STYLE_DEFAULT)
	# 1) 精确匹配这个语言
	if table.has(wanted_locale):
		return PackedStringArray(table[wanted_locale])
	# 2) "所有语言共用一份"
	if table.has("*"):
		return PackedStringArray(table["*"])
	# 3) 前缀相同的语言（"en" <-> "en_US"）
	var short := wanted_locale.split("_")[0]
	for key in table.keys():
		if String(key).split("_")[0] == short:
			return PackedStringArray(table[key])
	# 4) **默认语言**的那一份（业主的规格）
	if table.has(DEFAULT_LOCALE):
		return PackedStringArray(table[DEFAULT_LOCALE])
	var default_short := DEFAULT_LOCALE.split("_")[0]
	for key in table.keys():
		if String(key).split("_")[0] == default_short:
			return PackedStringArray(table[key])
	# 5) 最后兜底
	return PackedStringArray(FAMILIES_DEFAULT)


## 这个样式名认识吗（数据里写错时用；`--verify` 会查）
static func has_style(style: StringName) -> bool:
	return STYLES.has(style)


## **按样式 + 字重取字体**（第 41 轮新增；`of_weight()` 是它的 default 样式特例）。
##
## 例：
##   `Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)` —— 卡牌上的消耗数字
##   `Fonts.of_style(Fonts.STYLE_DEFAULT)`                      —— 与 `Fonts.regular()` 等价
##
## 同一个 `(样式, 字重)` 只建一次并缓存（缓存键是 `"样式|字重"`）。
static func of_style(style: StringName, weight: int = WEIGHT_REGULAR) -> Font:
	var wanted_style: StringName = style if has_style(style) else STYLE_DEFAULT
	var wanted_weight := clampi(weight, 100, 900)
	var key := _cache_key(wanted_style, wanted_weight)
	if _cache.has(key):
		return _cache[key]
	if _locale == "":
		# 还没 setup()（自测里直接取字体）：先按缺省语言建一次
		setup()
		if _cache.has(key):
			return _cache[key]
	var font := _make(wanted_weight, families_for(_locale, wanted_style))
	_cache[key] = font
	return font


## **按字重取字体**（第 28 轮新增；= `of_style(default 样式, 字重)`）。
static func of_weight(weight: int) -> Font:
	return of_style(STYLE_DEFAULT, weight)


## 常规字重（正文、卡片上的植物名等）
static func regular() -> Font:
	return of_style(STYLE_DEFAULT, WEIGHT_REGULAR)


## 粗体（卡牌上的阳光消耗数字、伤害数字等）
static func bold() -> Font:
	return of_style(STYLE_DEFAULT, WEIGHT_BOLD)


## 中黑（笔画比常规略粗，用于"字太小看着太细"的地方）
static func medium() -> Font:
	return of_style(STYLE_DEFAULT, WEIGHT_MEDIUM)


## 半粗
static func semibold() -> Font:
	return of_style(STYLE_DEFAULT, WEIGHT_SEMIBOLD)


## 极粗（伤害数字这种要"跳出来"的东西）
static func black() -> Font:
	return of_style(STYLE_DEFAULT, WEIGHT_BLACK)


static func locale() -> String:
	return _locale


## 调试读数用（`--verify` 与调试叠层都会打印它）
static func describe() -> String:
	return "locale=%s styles=%s default=%s" % [
		_locale if _locale != "" else "(unset)",
		STYLE_HINT,
		", ".join(families_for(_locale, STYLE_DEFAULT))]


static func _cache_key(style: StringName, weight: int) -> String:
	return "%s|%d" % [String(style), weight]


## 建立一个"家族链"字体：每个家族独立创建（避免把字体选择与字形回退混为一谈），
## 再按顺序把相邻两个串成 `fallbacks`。
static func _make(weight: int, families: PackedStringArray) -> SystemFont:
	var chain: Array[Font] = []

	for family in families:
		var font := SystemFont.new()
		font.font_names = PackedStringArray([family])
		font.font_weight = weight
		font.allow_system_fallback = false
		# 像素风游戏：关闭抗锯齿会让小字号在 4 倍放大下更"硬"，
		# 但中文在 6~8 号下会糊成一片，因此保留抗锯齿（1.8 已确认：UI 文字不参与像素化）。
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		chain.append(font)

	if chain.is_empty():
		var fallback := SystemFont.new()
		fallback.font_names = PackedStringArray(FAMILIES_DEFAULT)
		fallback.font_weight = weight
		return fallback

	# 显式建立回退链：当前字体缺少字形时，尝试下一个字体。
	for i in range(chain.size() - 1):
		chain[i].fallbacks = [chain[i + 1]]

	return chain[0] as SystemFont


## **一行文字想换个样式或字重**：把那一处绘制代码里的 `Fonts.regular()` /
## `Fonts.bold()` 换成 `Fonts.of_style(样式, 字重)` 即可，其余绘制代码不用动。
## 每个界面的文字在哪个文件的哪一行绘制，见 `docs/STYLE_GUIDE.md` 的对照表。

static func _apply_default(font: Font) -> void:
	var theme := ThemeDB.get_default_theme()
	if theme != null:
		theme.default_font = font
