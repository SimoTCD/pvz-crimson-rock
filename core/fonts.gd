extends RefCounted

## 全局字体与**字体样式系统**（第 15 轮引入；第 41 轮改成"样式"结构；
## **第 67 轮改成"读自己的字体文件"**）。
##
## ── 一、什么是"字体样式"（业主第 41 轮给的规格，原文）──────────
##   *"系统预先声明一些字体样式。每种字体样式都是一个会 fallback 的字体家族。
##   每当一处文本被显示在屏幕上时，如果它没有被规定使用什么字体，那么默认使用
##   「default」，也就是默认的字体样式（其字体家族就是现在的默认字体的字体家族）。
##   不同的语言可以显式指定每一个字体样式具体使用什么字体家族（比如繁体中文的字体样式中
##   使用 HarmonyOS Sans TC，而不是 HarmonyOS Sans SC），如果某个语言没有指定某个字体样式
##   使用什么字体家族，默认使用默认语言的字体样式。默认语言定义为简体中文。"*
##
## ── 二、★ 第 67 轮：**字体从"问系统要"改成"读自己的文件"** ──────
##   **改之前**：字体家族名（如 `"Roboto Slab"`）交给 `SystemFont`，
##   由操作系统去找。设备上没装 → 家族链一路往下回滚 → 显示成别的字体。
##   **改之后**：字体文件就在 `res://fonts/` 里（`tools/subset_fonts.py` 生成的裁剪版），
##   由本文件按**文件名**取用。**设备装没装字体都不影响显示**。
##
##   ⚠ **为什么按"文件名"而不是"家族名"**（业主原话）：
##   *"建议读取字体文件的文件名，而不是字体本身的名称，这是因为有些支持可变字重的字体
##   并不需要把每个字重的字体文件都放进去，因为游戏用不到每一个字重。"*
##   → 可变字体（带 `wght` 轴）**一个文件顶所有字重**，由 `FontVariation` 按需调轴；
##     静态字体才需要为用到的每个字重各放一个文件。
##
##   ⚠ **业主还提到找不到"精确指定 W04 字重"的办法**（`仓耳与墨` 一族有 W01~W05）——
##   **按文件名取字体之后这个问题自动消失了**：本机装的是 5 个**独立家族**
##   （`TsangerYuMo W01` ~ `TsangerYuMo W04`），要 W04 就直接指向
##   `res://fonts/TsangerYuMo-W04.ttf`，不需要猜家族名、不需要试探字重。
##
##   ⚠ **第 68 轮：正文中文字体换成「鸿蒙黑体」**（业主原话：
##   *"中文的常规/默认字体应当是鸿蒙黑体（HarmonyOS Sans），简体中文为
##   HarmonyOS Sans SC，而不是思源黑体。…鸿蒙黑体至少要引入 regular 和 bold
##   这两个字重。"*）—— 见 `SLOTS` 里的 `HarmonyOSSansSC-*`。
##   鸿蒙黑体**不是可变字体**（各字重轮廓互不兼容，无法合成），
##   所以按业主要求引入 **regular + bold**（另加 medium，因为工程里用到了 500 字重）。
##
##   ⚠ **第 68 轮：唯一的"读玩家设备"的地方** —— 内置字体链的**末尾**
##   挂了一个**系统字体兜底槽**（`{"system_fallback": true}`）：
##   玩家自取档案名打的**生僻字**（内置字体里没有的那些）由**玩家设备自己的
##   系统字体**画出来，**不显示豆腐块**。详见 `SYSTEM_FALLBACK_FAMILIES`。
##
## ── 三、每个字体样式在哪里定义（一句话：**都在本文件里**）────────
##   | 想知道什么 | 看哪里 |
##   |---|---|
##   | 一共有哪几种字体样式 | `STYLES`（名字清单） |
##   | 某个样式用哪些**字体文件** | `SLOTS`（槽位表，见下） |
##   | 某个样式在某个语言下用哪些槽位 | `SLOTS[样式][语言]`；语言键写 `"*"` = 所有语言共用同一份 |
##   | 缺省样式 / 缺省语言是什么 | `STYLE_DEFAULT`（`default`）/ `DEFAULT_LOCALE`（`zh_CN`） |
##   | 某处文字**用了**哪个样式 | 那一处的绘制：`Fonts.of_style(样式, 字重)`（对照表见 `docs/STYLE_GUIDE.md` 第 2 节）|
##   | `@export_custom(PROPERTY_HINT_ENUM, ...)` 要的提示串 | `STYLE_HINT`（将来给数据字段用） |
##
##   ⚠ `theme/default_font.tres`（`project.godot` 的 `theme/custom_font`）是
##   **`default` 样式在 `zh_CN` 下的静态副本** —— 编辑器与"启动第一帧"要用它
##   （那时 `setup()` 还没跑）。它与 `SLOTS[default]["zh_CN"]` **必须一致**，
##   `-- --verify` 会查这一条（改了一处忘了另一处会当场报出来）。
##
## ── 四、★ 槽位（slot）是什么 ────────────────────────────────────
##   一个**槽位 = 一份"字体文件 + 它提供哪些字重"**。
##   样式 = 一串槽位（按优先级排列，后者是前者的**补字回退**）。
##
##   槽位分三种：
##   * **可变字体槽**（`"variable": true`）—— 一个文件 + 一个 `wght` 轴，
##     **任意字重都由这一个文件提供**（`FontVariation.variation_opentype`）。
##   * **静态字体槽**（`"files"`）—— 每个字重一个文件，槽位自带
##     `light` / `regular` / `medium` / `bold` / `black` 若干档
##     （缺哪档**就近取**，见 `_pick_static_file()`）。
##   * **系统字体兜底槽**（`"system_fallback": true`）—— **没有文件**：
##     它读的是**玩家设备自己的字体**。内置字体全部落空的字（玩家自取档案名
##     打的生僻字）由它接手，**不会显示豆腐块**（业主第 68 轮要求）。
##
##   ⚠ **回退链的作用**：字体 A 里没有的字符，去字体 B 找。
##   所以"西文字体 → 中文字体 → 系统字体"这种组合天然由链实现：
##   `SLOTS[default]["zh_CN"] = [RobotoSlab 槽, 鸿蒙黑体槽, 系统兜底槽]` ——
##   西文字符走 Roboto Slab，汉字走**鸿蒙黑体 HarmonyOS Sans SC**
##   （业主第 68 轮指定），只有内置字体都没有的生僻字才落到系统字体。
##
## ── 五、样式**不**规定字重与字号（业主明确）────────────────────
##   样式只回答"用哪些字体文件"；**字重**是取字体时的第二个参数
##   （`of_style(样式, 字重)`），**字号**由绘制处自己决定。
##
## ── 六、字重 ────────────────────────────────────────────────────
##   * 可变字体：`FontVariation.variation_opentype = {wght 标签: 目标字重}`，
##     取到的是**真正的那一档字面**（不是描粗伪装的）。
##   * 静态字体：按目标字重挑文件（`regular` / `bold` / `black` 三档就近取）。
##
##   ⚠ **踩过的坑**：`variation_opentype` 的键**必须是整数**（`wght` 的 OpenType
##   标签值 `2003265652`），写成字符串 `"wght"` 会**静默失效**（字重不变）。
##
## ── 七、⚠ 原来的"系统字体家族表"去哪了 ────────────────────────
##   第 67 轮之前，字体靠 `FAMILIES`（系统家族名表）+ `SystemFont` 回退链。
##   现在字体内置了，那张表**不再参与运行**，但**按业主要求保留在文件末尾**
##   （`FAMILIES_LEGACY`，注释掉）—— 业主随时可能改回某几个家族，
##   那张表留着就不用重新考古。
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
## ⚠ **为什么它不能混进正文链**：emoji 字体是**彩色位图**字体：
## 正文一旦缺字（例如某个生僻字），掉进 emoji 字体就会变成一个彩色方块，
## 比豆腐块还怪。因此它单开一个样式，**只在这一处显式调用**。
##
## ⚠ **第 67 轮起它也是内置的**（`res://fonts/NotoEmoji-VF.ttf`），
## 所以**所有设备画出的骰子长得一样**（以前 Windows 画 Segoe UI Emoji、
## Android 画 Noto Color Emoji，两边不一样）。
## 找不到任何一家时，`has_char()` 为 false，**调用方应改画矢量图**兜底
## （档案面板的骰子就是这么做的：emoji 画不出来就画手绘骰子）。
const STYLE_EMOJI := &"emoji"

## 全部已知样式（校验 / 遍历 / 将来的下拉框用）。
const STYLES: Array[StringName] = [STYLE_DEFAULT, STYLE_CAFETERIA, STYLE_BURBANK_BIG,
	STYLE_TERROR, STYLE_EMOJI]
## `@export_custom(PROPERTY_HINT_ENUM, ...)` 要的提示串（加样式时同步加一个）
const STYLE_HINT := "default,cafeteria,burbank_big,terror,emoji"

## **默认语言**（业主指定）：某个语言没有定义某个样式时，用这个语言的那一份。
const DEFAULT_LOCALE := "zh_CN"

# ---------------------------------------------------------------------------
# ★ 槽位表（slot）：样式 → 语言 → 槽位清单
# ---------------------------------------------------------------------------
# 一个槽位描述"**一份字体文件（或一组）+ 它提供哪些字重**"：
#
#   * **可变字体**（带 `wght` 轴）：
#       {"file": "res://fonts/RobotoSlab-VF.ttf", "variable": true}
#     一个文件顶所有字重 —— 取字重靠 `FontVariation.variation_opentype`。
#
#   * **静态字体**（每个字重一个文件）：
#       {"files": {"regular": "…-Regular.ttf",
#                  "bold":   "…-Bold.ttf",
#                  "black":  "…-Black.ttf"}}
#     槽位按目标字重就近取文件（`regular` / `bold` / `black` 三档）。
#
# ⚠ 常量表达式里不能写 `PackedStringArray([...])`（构造函数不算常量），
#   所以这里用普通字符串字面量。
#
# ⚠ **改这里就要同步改 `theme/default_font.tres`**（default 样式那份静态副本），
#   `-- --verify` 会查。
const SLOTS := {
	STYLE_DEFAULT: {
		"zh_CN": [
			# 西文（可变字体：一个文件顶所有字重）
			{"file": "res://fonts/RobotoSlab-VF.ttf", "variable": true},
			# 中文（鸿蒙黑体 HarmonyOS Sans SC，业主第 68 轮指定）—— 汉字走这里。
			# ⚠ 鸿蒙黑体**不是可变字体**，所以按静态字重各一个文件。
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			# ★ 链尾兜底：内置字体没有的字（玩家自取档案名打的生僻字）
			#   → 落到**玩家设备自己的系统字体**，而不是豆腐块。
			{"system_fallback": true},
		],
		"en_US": [
			{"file": "res://fonts/RobotoSlab-VF.ttf", "variable": true},
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			{"system_fallback": true},
		],
	},
	STYLE_CAFETERIA: {
		# 西文用 Cafeteria（较瘦，用于控制西文宽度）；汉字回落到鸿蒙黑体。
		"zh_CN": [
			{"files": {
				"regular": "res://fonts/Cafeteria-Regular.ttf",
				"bold": "res://fonts/Cafeteria-Bold.ttf",
			}},
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			{"system_fallback": true},
		],
		"en_US": [
			{"files": {
				"regular": "res://fonts/Cafeteria-Regular.ttf",
				"bold": "res://fonts/Cafeteria-Bold.ttf",
			}},
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			{"system_fallback": true},
		],
	},
	STYLE_BURBANK_BIG: {
		# ⚠ 业主第 41 轮："目前所有语言里的这个字体样式是相同的字体家族"
		#   -> 用 `"*"` 表达"所有语言共用"。将来某个语言要换，在同一个字典里
		#      加一个该语言自己的键即可。
		"*": [
			# PvZ 那种方块感很强的标题数字（静态字体：三档字重）
			{"files": {
				"regular": "res://fonts/BurbankBigRegular-Light.ttf",
				"bold": "res://fonts/BurbankBigRegular-Bold.ttf",
				"black": "res://fonts/BurbankBigRegular-Black.ttf",
			}},
			# 汉字回落到荆南波波黑（粗圆的黑体，跟 Burbank 的气质配）
			{"file": "res://fonts/JingNanBoBoHei-Bold.ttf", "variable": false},
			# 再兜一层通用的中文字体
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			{"system_fallback": true},
		],
	},
	STYLE_TERROR: {
		"zh_CN": [
			# 恐怖风西文标题（静态字体：只有 Regular 一档）
			{"files": {
				"regular": "res://fonts/HouseofTerror-Regular.ttf",
				"bold": "res://fonts/HouseofTerror-Regular.ttf",
				"black": "res://fonts/HouseofTerror-Regular.ttf",
			}},
			# ⚠ 业主第 67 轮：Terror 的中文字体换成**仓耳与墨 W04**
			#   （原来的方正剪纸简体）。
			#   ⚠ 本机的仓耳与墨是 5 个**独立家族**（W01~W05），
			#     按文件名取字体就能**精确指定 W04**，不用猜家族名。
			{"file": "res://fonts/TsangerYuMo-W04.ttf", "variable": false},
			# 再兜一层通用的中文字体（鸿蒙黑体）
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			{"system_fallback": true},
		],
		"en_US": [
			{"files": {
				"regular": "res://fonts/HouseofTerror-Regular.ttf",
				"bold": "res://fonts/HouseofTerror-Regular.ttf",
				"black": "res://fonts/HouseofTerror-Regular.ttf",
			}},
			{"files": {
				"regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
				"bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
				"medium": "res://fonts/HarmonyOSSansSC-Medium.ttf",
			}},
			{"system_fallback": true},
		],
	},
	# ── emoji（第 55 轮新增）：**所有语言共用一份** ──────────────────
	#
	# ⚠ 只给图符用（目前只有档案面板的骰子按钮 🎲）。
	#   它**绝不能**被并进 `default` 样式（见 STYLE_EMOJI 的注释）：
	#   emoji 是彩色位图字体，正文缺字掉进去会变成彩色方块。
	STYLE_EMOJI: {
		"*": [
			# 彩色图符字体（COLR/CPAL，裁剪后 156KB）
			{"file": "res://fonts/NotoColorEmoji.ttf", "variable": false},
		],
	},
}

## ★ **系统字体兜底槽**（第 68 轮新增）：链尾的 `{"system_fallback": true}`。
##
## 业主第 68 轮的原话：
##   *"如果玩家打出生僻字显示豆腐块，那么请尽可能让这个字或包含豆腐块的整个字符串
##   （哪个方便就做哪个）显示成玩家的设备的系统字体（不装在这个游戏项目里面，
##   直接从玩家的设备里读字体），而不是变成豆腐块。"*
##
## ## 它是怎么工作的
##   内置字体链的**末尾**挂一个 `SystemFont`（家族名见 `SYSTEM_FALLBACK_FAMILIES`）。
##   Godot 逐字回退：某个字在内置字体里没有 → 顺着链往下找 → 找到 `SystemFont`
##   → **用玩家设备自己的字体**画出来。
##
## ## ⚠ 为什么不用 `allow_system_fallback = true`（那更省事）
##   `FontFile.allow_system_fallback` 是**整个字体**级别的开关：一旦打开，
##   **任何**缺字都会偷偷落到系统字体 —— 包括那些"本来就该由内置字体负责"的字。
##   那样一来，内置字体就只对"它恰好有的字"有效，外观一致性就守不住了。
##   **显式的兜底槽**只在内置字体链**全部落空**时才生效，语义精确得多。
##
## ## ⚠ 为什么不用"整串换字体"
##   Godot 的逐字回退是**按字符**走的，天然就是"这个字用系统字体、
##   那几个字用内置字体"。要"整串换字体"得自己拆字符串重新绘制，
##   反而更麻烦 —— 而且业主说了"哪个方便就做哪个"。
##
## ## 兜底的家族名（按优先级）
##   覆盖 Windows / macOS / Android / Linux 上常见的中文字体。
##   最后那个 `"sans-serif"` 是各平台都有的**通用无衬线别名**，
##   几乎保证能兜住 —— 也就是说"生僻字显示豆腐块"这件事实际上不会发生。
const SYSTEM_FALLBACK_FAMILIES := [
	"HarmonyOS Sans SC",    # 华为鸿蒙黑体（业主本机有；Android 上部分设备也有）
	"Microsoft YaHei UI",   # Windows 中文默认
	"PingFang SC",          # macOS / iOS 中文默认
	"Noto Sans CJK SC",     # Android / Linux 常见
	"Heiti SC",             # macOS 旧名
	"SimHei",               # Windows 旧名
	"sans-serif",           # ★ 各平台通用别名（最后的保底）
]

# ---------------------------------------------------------------------------
# 字重
# ---------------------------------------------------------------------------
## 字重（可变字体由轴取真正的字面；数值用 CSS 的常用档位）。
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

## **`wght` 轴的 OpenType 标签值**（"wght" 四个 ASCII 码拼成的 32 位整数）。
##
## ⚠ **必须是整数**：写成字符串 `"wght"` 时 `FontVariation.variation_opentype`
##   **静默失效**（字重纹丝不动，但也不报错）—— 这个坑很难查，务必记住。
const WGHT_AXIS_TAG := 2003265652

# ---------------------------------------------------------------------------
# 运行时状态
# ---------------------------------------------------------------------------

static var _regular: Font = null
static var _bold: Font = null
## 按 **"样式|字重"** 缓存的字体（同一个组合只建一次）
static var _cache: Dictionary = {}
static var _locale: String = ""
## 已加载的字体文件（`res://` 路径 → `FontFile`）。
## ⚠ `load()` 返回的是**共享实例**，直接改它的 `fallbacks` 会影响所有用户；
##   所以这里缓存的是"原始 `FontFile`"，而**每个使用者自己包一层
##   `FontVariation`**（见 `_build()`），状态互不干扰。
static var _files: Dictionary = {}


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
	_cache.clear()
	_regular = of_style(STYLE_DEFAULT, WEIGHT_REGULAR)
	_bold = of_style(STYLE_DEFAULT, WEIGHT_BOLD)
	_apply_default(_regular)
	print("[fonts] locale=%s  default=%s  styles=%s" % [
		_locale, ", ".join(files_for(_locale, STYLE_DEFAULT)), STYLE_HINT])


## **某个样式在某个语言下用哪些字体文件**（文件头的五步查找）。
##
## `locale` 留空 = 当前语言；`style` 留空 = `default` 样式。
##
## ⚠ 第 67 轮起返回的是**字体文件路径**（不再是系统家族名）。
##
## ⚠ **这是"该样式用到的全部文件"** —— 静态字体槽会把它的**每一档字重**
##   都列出来（因为那个家族有多个文件）。
##   要看"某个字重下**实际**用哪个文件"，用 `files_for_weight()`。
static func files_for(locale: String = "", style: StringName = STYLE_DEFAULT) -> PackedStringArray:
	var wanted_locale := locale if locale != "" else (_locale if _locale != "" else DEFAULT_LOCALE)
	var table: Dictionary = SLOTS.get(style, {})
	if table.is_empty():
		# 未知样式：退化成 default 样式（不静默变成"没有字体"）
		return files_for(wanted_locale, STYLE_DEFAULT)
	# 1) 精确匹配这个语言
	if table.has(wanted_locale):
		return _paths_of(table[wanted_locale])
	# 2) "所有语言共用同一份"
	if table.has("*"):
		return _paths_of(table["*"])
	# 3) 前缀相同的语言（"en" <-> "en_US"）
	var short := wanted_locale.split("_")[0]
	for key in table.keys():
		if String(key).split("_")[0] == short:
			return _paths_of(table[key])
	# 4) **默认语言**的那一份（业主的规格）
	if table.has(DEFAULT_LOCALE):
		return _paths_of(table[DEFAULT_LOCALE])
	var default_short := DEFAULT_LOCALE.split("_")[0]
	for key in table.keys():
		if String(key).split("_")[0] == default_short:
			return _paths_of(table[key])
	# 5) 最后兜底：default 样式
	return files_for(DEFAULT_LOCALE, STYLE_DEFAULT)


## **某个样式在某个语言下、某个字重下**实际会用到哪些**字体文件**。
##
## 与 `files_for()` 的区别：那个函数列出"该样式用到的**全部**文件"
## （静态字体家族有多个字重文件，全都会被列出来）；
## 这个函数只列出**在给定字重下真正会被用到**的那几个
## （与运行时 `_build()` 挑文件的规则一致）。
##
## ⚠ 这才是 `theme/default_font.tres`（"启动第一帧"用的静态副本）该对标的：
##   它是一个**单一字重**（regular）的副本，不是全字重清单。
static func files_for_weight(locale: String = "", style: StringName = STYLE_DEFAULT,
		weight: int = WEIGHT_REGULAR) -> PackedStringArray:
	var wanted_locale := locale if locale != "" else (_locale if _locale != "" else DEFAULT_LOCALE)
	var out := PackedStringArray()
	for slot in _slots_for(wanted_locale, style):
		# 系统字体兜底槽没有文件（读的是玩家设备的字体）
		if slot.get("system_fallback", false):
			continue
		var path := ""
		if slot.has("files"):
			path = _pick_static_file(slot["files"], weight)
		elif slot.has("file"):
			path = String(slot["file"])
		if path != "" and not out.has(path):
			out.append(path)
	return out


## 一个槽位清单里涉及哪些**文件路径**（去重，按出现顺序）。
static func _paths_of(slots: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for slot in slots:
		for path in _slot_paths(slot):
			if not out.has(path):
				out.append(path)
	return out


## 一个槽位涉及的文件路径（可变字体一个；静态字体各档全列出来）。
##
## ⚠ **系统字体兜底槽没有文件路径**（它读的是玩家设备上的字体）——
##   所以它不会出现在这个列表里。
static func _slot_paths(slot: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if slot.has("files"):
		for key in ["light", "regular", "medium", "bold", "black"]:
			var path: String = slot["files"].get(key, "")
			if path != "" and not out.has(path):
				out.append(path)
	elif slot.has("file"):
		out.append(String(slot["file"]))
	return out


## 这个样式名认识吗（数据里写错时用；`--verify` 会查）
static func has_style(style: StringName) -> bool:
	return STYLES.has(style)


## **这个样式（在这个语言下）有没有"系统字体兜底槽"**（第 68 轮新增）。
##
## `theme/default_font.tres` 是 default 样式的静态副本，它也得带兜底 ——
## 否则启动第一帧时生僻字会显示豆腐块。`--verify` 用这一条来核对两边。
static func has_system_fallback(locale: String = "", style: StringName = STYLE_DEFAULT) -> bool:
	var wanted_locale := locale if locale != "" else (_locale if _locale != "" else DEFAULT_LOCALE)
	for slot in _slots_for(wanted_locale, style):
		if slot.get("system_fallback", false):
			return true
	return false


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
	var font := _build(wanted_style, wanted_weight)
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
		", ".join(files_for(_locale, STYLE_DEFAULT))]


static func _cache_key(style: StringName, weight: int) -> String:
	return "%s|%d" % [String(style), weight]


# ---------------------------------------------------------------------------
# 构造
# ---------------------------------------------------------------------------

## 按"样式 + 字重"造一条**字体链**。
##
## 链上每个槽位各出一个 `Font`，后一个挂在前一个的 `fallbacks` 上 ——
## 于是"这个字体里没有的字符，去下一个字体找"。
##
## ⚠ **每个槽位都自己包一层 `FontVariation`**：
##   `load()` 拿到的 `FontFile` 是**共享实例**，直接改它的 `fallbacks` /
##   `variation_opentype` 会波及所有使用者（不同样式会互相污染）。
##   包一层 `FontVariation` 之后，每个使用者的状态互不干扰。
static func _build(style: StringName, weight: int) -> Font:
	var table: Dictionary = SLOTS.get(style, SLOTS[STYLE_DEFAULT])
	var slots: Array = _slots_for(_locale, style)

	var chain: Array[Font] = []
	for slot in slots:
		var font := _slot_font(slot, weight)
		if font != null:
			chain.append(font)

	if chain.is_empty():
		# 理论上到不了这里（槽位表里总有 `default` 兜底）；真到了也不能返回 null。
		var fallback := FontVariation.new()
		fallback.base_font = _load_file("res://fonts/HarmonyOSSansSC-Regular.ttf")
		return fallback

	# 显式建立回退链：当前字体缺少字形时，尝试下一个字体。
	for i in range(chain.size() - 1):
		chain[i].fallbacks = [chain[i + 1]]

	return chain[0]


## 某个样式在当前语言下的槽位清单（`files_for()` 的同一套五步查找）。
static func _slots_for(locale: String, style: StringName) -> Array:
	var wanted_locale := locale if locale != "" else (_locale if _locale != "" else DEFAULT_LOCALE)
	var table: Dictionary = SLOTS.get(style, {})
	if table.is_empty():
		table = SLOTS[STYLE_DEFAULT]
	if table.has(wanted_locale):
		return table[wanted_locale]
	if table.has("*"):
		return table["*"]
	var short := wanted_locale.split("_")[0]
	for key in table.keys():
		if String(key).split("_")[0] == short:
			return table[key]
	if table.has(DEFAULT_LOCALE):
		return table[DEFAULT_LOCALE]
	return table.values()[0] if not table.is_empty() else []


## 一个槽位 → 一个 `Font`（已经按字重挑好文件 / 调好轴）。
static func _slot_font(slot: Dictionary, weight: int) -> Font:
	# ── ★ 系统字体兜底槽（第 68 轮新增）────────────────────────────
	#   内置字体全部落空时，生僻字落到**玩家设备自己的系统字体**。
	if slot.get("system_fallback", false):
		return _system_fallback_font(weight)

	var variation := FontVariation.new()

	# ── 静态字体：按字重挑一个文件 ────────────────────────────────
	if slot.has("files"):
		var files: Dictionary = slot["files"]
		if files.is_empty():
			return null
		var path := _pick_static_file(files, weight)
		if path == "":
			return null
		variation.base_font = _load_file(path)
		return variation

	# ── 单文件槽位 ────────────────────────────────────────────────
	var file_path := String(slot.get("file", ""))
	if file_path == "":
		return null
	variation.base_font = _load_file(file_path)
	if slot.get("variable", false):
		# 可变字体：一个文件顶所有字重。
		# ⚠ 键**必须是整数**（`WGHT_AXIS_TAG`），字符串键会静默失效。
		variation.variation_opentype = {WGHT_AXIS_TAG: weight}
	return variation


## ★ **系统字体兜底**（第 68 轮新增）：用**玩家设备自己的字体**画内置字体没有的字。
##
## 返回一个 `SystemFont`（家族名见 `SYSTEM_FALLBACK_FAMILIES`）。
##
## ⚠ `allow_system_fallback = true` 是**必须的**：它让 `SystemFont` 在
##   列出的家族名都找不到时，继续问操作系统"那你有默认字体吗"。
##   有了它，`"sans-serif"` 这个通用别名几乎保证能兜住 ——
##   "生僻字显示豆腐块"这件事实际上不会发生。
##
## ⚠ `font_weight` 也按请求的字重设：这样系统挑出来的那个字面，
##   粗细与整段文字是一致的（不会在粗体行里冒出一个细字）。
static func _system_fallback_font(weight: int) -> Font:
	var system := SystemFont.new()
	system.font_names = PackedStringArray(SYSTEM_FALLBACK_FAMILIES)
	system.font_weight = weight
	system.allow_system_fallback = true
	return system


## 目标字重 → 静态槽位里的档位名（就近取）。
##
##   ≤ 350 → light       351~450 → regular      451~550 → medium
##   551~800 → bold      > 800 → black
##
## ⚠ 中间两档（`medium` / `semibold`）不是所有字体都有 ——
##   缺哪档就**就近退到相邻的档**（见 `_pick_static_file()`）。
static func _static_weight_key(weight: int) -> String:
	if weight <= 350:
		return "light"
	if weight <= 450:
		return "regular"
	if weight <= 550:
		return "medium"
	if weight <= 800:
		return "bold"
	return "black"


## 静态槽位里各档的**代表字重**（用于"就近取档"的距离计算）。
const _STATIC_WEIGHT_VALUES := {
	"light": 300,
	"regular": 400,
	"medium": 500,
	"bold": 700,
	"black": 900,
}


## 从一个静态槽位里挑出**最接近目标字重**的那个文件。
##
## ⚠ 不能简单地"精确匹配，缺了就退第一档" —— 例如只有 regular/bold 两个档时，
##   请求 500 应该拿 **bold**（更接近），而不是 regular。
##   所以这里按**代表字重与目标字重的距离**排序，取最近的一个；
##   距离相同时取**较粗**的那一档（视觉上更接近"要粗一点"的意图）。
static func _pick_static_file(files: Dictionary, weight: int) -> String:
	if files.is_empty():
		return ""
	# 目标字重正好对应某一档 —— 直接用
	var exact := _static_weight_key(weight)
	if files.has(exact):
		return String(files[exact])

	var best_key := ""
	var best_dist := 9999
	var best_value := -1
	for key in files.keys():
		var value: int = _STATIC_WEIGHT_VALUES.get(String(key), 400)
		var dist: int = absi(value - weight)
		if dist < best_dist or (dist == best_dist and value > best_value):
			best_dist = dist
			best_value = value
			best_key = String(key)
	if best_key == "":
		return String(files.values()[0])
	return String(files[best_key])


## 取一个字体文件（`res://` 路径 → `FontFile`），带缓存。
##
## ⚠ 返回的是**共享实例** —— 调用方**不要改它**，需要改状态就自己包一层
##   `FontVariation`（见 `_slot_font()`）。
static func _load_file(path: String) -> Font:
	if _files.has(path):
		return _files[path]
	var res: Resource = load(path)
	if res == null:
		push_warning("[fonts] 字体文件不存在：%s（跑一次 tools/subset_fonts.py）" % path)
		return null
	_files[path] = res
	return res


## **一行文字想换个样式或字重**：把那一处绘制代码里的 `Fonts.regular()` /
## `Fonts.bold()` 换成 `Fonts.of_style(样式, 字重)` 即可，其余绘制代码不用动。
## 每个界面的文字在哪个文件的哪一行绘制，见 `docs/STYLE_GUIDE.md` 的对照表。

static func _apply_default(font: Font) -> void:
	var theme := ThemeDB.get_default_theme()
	if theme != null:
		theme.default_font = font


# ---------------------------------------------------------------------------
# ⚠ 第 67 轮之前用的"系统字体家族表"（已停用，保留备查）
# ---------------------------------------------------------------------------
#
# 下面是**旧实现**的家族名表。它**不再参与运行** —— 字体已经内置到
# `res://fonts/`，取字体走的是上面的 `SLOTS` 槽位表。
#
# ⚠ **为什么留着**：业主明确要求"不要彻底删除原本已经写出来的字体家族"，
#   字体清单业主还会不断调整（例如把某个家族换成另一个）。这张表是
#   **"当时是怎么配的"的完整记录**，需要时可以照着改 `SLOTS`。
#
# ⚠ **注意几个数字对不上的地方**（旧表里写的名字，本机实际装的可能是别名）：
#   * `"Burbank Big Regular"` → 本机是 `Burbank Big Rg Lt`（Light 那一档）
#   * `"Burbank Big"`        → 本机是 `Burbank Big Wd *`（Wide 那一族）
#   * `"仓耳与墨 W04"`         → 本机装的是**独立家族** `TsangerYuMo W04`
#   * `"TsangerYuMo W04"`      → 同上（这两个名字指的是同一个文件）
#
# const FAMILIES_LEGACY := {
# 	STYLE_DEFAULT: {
# 		"zh_CN": [
# 			"Roboto Slab",          # 西文首选（Project Owner 指定）
# 			"Roboto",               # 西文次选
# 			"HarmonyOS Sans SC",    # 中文（鸿蒙黑体，可变字重）
# 			"Noto Sans SC",         # 中文兜底（Android / Linux 常见）
# 			"Noto Sans S Chinese",  # 同上的另一种家族名
# 			"Microsoft YaHei UI",   # Windows 中文兜底
# 			"PingFang SC",          # macOS 中文兜底
# 			"Hiragino Sans GB",     # macOS 中文兜底（旧名）
# 			"Segoe UI",             # Windows 西文兜底
# 			"Arial",
# 			"sans-serif",
# 		],
# 		"en_US": [
# 			"Roboto Slab", "Roboto", "Segoe UI", "Arial",
# 			"Noto Sans SC", "sans-serif",
# 		],
# 	},
# 	STYLE_CAFETERIA: {
# 		"zh_CN": [
# 			"Cafeteria", "Cafeteria Bold", "Roboto Slab", "Roboto",
# 			"华康POP2体Std W9", "华康POP2体W9", "华康POP1体W5", "华康POP1体W5(P)",
# 			"MyuppyGB-Medium",
# 			"HarmonyOS Sans SC", "Noto Sans SC", "Noto Sans S Chinese",
# 			"Microsoft YaHei UI", "PingFang SC", "Hiragino Sans GB",
# 			"Arial", "Segoe UI", "sans-serif",
# 		],
# 		"en_US": [
# 			"Cafeteria", "Cafeteria Bold", "Roboto Slab", "Roboto",
# 			"Arial", "Segoe UI", "Noto Sans SC", "sans-serif",
# 		],
# 	},
# 	STYLE_BURBANK_BIG: {
# 		# ⚠ 业主第 41 轮："目前所有语言里的这个字体样式是相同的字体家族"
# 		"zh_CN": [
# 			"Burbank Big Regular",  # 本机 = Burbank Big Regular Light
# 			"Burbank Big",          # 本机 = Burbank Big Wide（业主指定）
# 			"Burbank Big Rg Bd",
# 			"Burbank Small",        # 本机 = Burbank Small Medium
# 			"Roboto Slab",          # ↓ 一路回滚到基础字体（业主指定）
# 			"Roboto",
# 			"荆南波波黑",
# 			"华康POP2体Std W9",
# 			"阿里妈妈数黑体",
# 			"HarmonyOS Sans SC", "Noto Sans SC", "Noto Sans S Chinese",
# 			"Microsoft YaHei UI", "PingFang SC", "Hiragino Sans GB",
# 			"Segoe UI", "Arial", "sans-serif",
# 		],
# 		"en_US": [
# 			"Burbank Big Regular", "Burbank Big", "Burbank Big Rg Bd",
# 			"Burbank Small", "Roboto Slab", "Roboto", "Arial",
# 			# ↓ 汉字兜底
# 			"HarmonyOS Sans SC", "Noto Sans SC", "sans-serif",
# 		],
# 	},
# 	STYLE_TERROR: {
# 		"zh_CN": [
# 			"HouseofTerror", "House of Terror",
# 			"Roboto Slab", "Roboto",
# 			"仓耳与墨 W04",       # ⚠ 本机实际家族名是 "TsangerYuMo W04"
# 			"TsangerYuMo W04",
# 			"方正剪纸简体",
# 			"HarmonyOS Sans SC", "Noto Sans SC", "Noto Sans S Chinese",
# 			"Microsoft YaHei UI", "PingFang SC", "Hiragino Sans GB",
# 			"Segoe UI", "Arial", "sans-serif",
# 		],
# 		"en_US": [
# 			"HouseofTerror", "House of Terror", "Roboto Slab", "Roboto",
# 			"Segoe UI", "Arial", "Noto Sans SC", "sans-serif",
# 		],
# 	},
# 	STYLE_EMOJI: {
# 		"*": [
# 			"Segoe UI Emoji", "Segoe UI Symbol", "Apple Color Emoji",
# 			"Noto Color Emoji", "Noto Emoji",
# 		],
# 	},
# }
#
# ## 最后兜底（五步都查不到时用；`--verify` 会检查"正常不该走到这里"）。
# const FAMILIES_DEFAULT_LEGACY := [
# 	"Roboto Slab", "Roboto", "Noto Sans SC", "Segoe UI", "Arial", "sans-serif",
# ]
