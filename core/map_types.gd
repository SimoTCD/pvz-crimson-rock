extends RefCounted

## **地图类型的唯一清单**（第 42 轮新增）。
##
## ── 业主第 42 轮的规格（原文要点）────────────────────────────
##   *"为此需要声明一个适用于 level 的新变量：地图类型 `map_type`。目前暂时只枚举
##   `lawn` 这一种类型。缺省值为 `"lawn"`……为此请允许地图类型指定缺省的行数和列数，
##   lawn 为默认的 5 横行、9 竖列，这样只需要在关卡中声明一个地图类型，即可自动指定
##   合适的行列数，不需要再显式设置。"*
##
##   *"同时屏幕下方出现文字（白色字体，黑色描边，字体样式：`STYLE_BURBANK_BIG`）
##   ……文字是什么由地图类型决定……lawn 的文字采用默认值，默认值是：`%s 的房子`，
##   文字中间接受一个字符串变量，该变量即是玩家的名字。"*
##
## ── 它解决什么问题 ──────────────────────────────────────────
##   在它之前，"这一关是几张几列"写在 `LevelData.lawn_rows` / `lawn_cols` 上，
##   而"开场那一句台词"根本没有地方可写。两者其实都是**地图类型**的属性
##   （草坪就是 5×9、开口就是"XX 的房子"；将来做夜晚草坪 / 屋顶 / 泳池时，
##   行列数与开场文字都会跟着地图类型一起变）。
##
##   因此本文件是"地图类型"的**唯一**出处：加一种地图 = 在这里加三条表项
##   （行列数 / 名字键 / 开场文字键），**LevelData 与界面一行都不用改**。
##
## ── 缺省行列数怎么落地（⚠ 一处必须理解的设计）────────────────
##   `LevelData.lawn_rows` / `lawn_cols` **仍然存在**，但它们的缺省值改成了 `0`：
##
##     0  = **没有显式指定** -> 用地图类型的行列数（业主："不需要再显式设置"）；
##     >0 = 显式覆写（例如"这一关是 6 行草坪"）。
##
##   为什么不直接删掉这两个字段：① 6 横行地图（1.1 起就预留了）仍然需要按关覆写；
##   ② 已经写好 `lawn_rows = 5` 的旧 `.tres` **照旧正确**（5 恰好等于草坪的缺省值，
##   逐字不变）；③ 换成"删字段 + 只读地图类型"会让"想做一张 6 行的草坪关"
##   变成"必须新增一种地图类型"，那是把一个数字升级成一次架构改动。
##
##   读取的唯一入口是 `LevelData.resolved_lawn_rows()` / `resolved_lawn_cols()`，
##   `gameplay/battle/battle.gd` 不再直接读那两个字段。
##
## 实现约定：不使用 class_name，一律通过
##   const MapTypes = preload("res://core/map_types.gd")
## 引用。

## 草坪行列数的缺省值出处（`GameConstants.LAWN_ROWS_DEFAULT` / `LAWN_COLS_DEFAULT`）。
## ⚠ 本文件**不重写这两个数字**：1.1 起它们的唯一出处就在 `GameConstants`，
##   在这里再写一遍就会出现"两处都说自己是 5×9"的隐患。
const GameConstants = preload("res://core/game_constants.gd")

## 草坪（**目前唯一的地图类型**，也是缺省值）
const LAWN := &"lawn"

## 全部已知地图类型（顺序 = 将来的下拉框顺序 = 文档顺序）
const ALL: Array[StringName] = [LAWN]

## 缺省地图类型（业主："缺省值为 `lawn`"）
const DEFAULT := LAWN

## `LevelData.map_type` 的检查器提示串（加类型时同步加一个）
const HINT := "lawn"

## ── 每种地图类型的行列数 ────────────────────────────────────
##
## 键 = 地图类型记号，值 = `Vector2i(列数, 行数)`。
##
## ⚠ **顺序是"先列后行"**，与 `GameConstants` 里"YARD_SIZE 由 cols × rows 算出来"
##   的写法一致（`Vector2i` 只有 x / y 两个分量，而 x 在本工程处处是"横向"）。
##   调用方请用下面的 `rows_of()` / `cols_of()` 取，**不要**自己记住这个顺序。
const SIZES := {
	LAWN: Vector2i(GameConstants.LAWN_COLS_DEFAULT, GameConstants.LAWN_ROWS_DEFAULT),
}

## ── 每种地图类型的玩家可见名字 ──────────────────────────────
## 走国际化键（11.1：代码里不得出现自然语言字面串）。
const NAME_KEYS := {
	LAWN: "ui.map_type.lawn",
}

## ── 每种地图类型的开场文字 ──────────────────────────────────
##
## 值是一个"带一个 `%s` 的格式化模板"，那个 `%s` 是**玩家的名字**
## （业主："文字中间接受一个字符串变量，该变量即是玩家的名字"）。
##
## ⚠ 模板本身也是译文（同一条键在两种语言下可以完全不同）：
##   中文 `%s 的房子` / 英文 `%s's House`。
##   要改开场台词**只改 `translations/strings.csv` 里的这一条**，本文件不用动。
const INTRO_TEXT_KEYS := {
	LAWN: "ui.level_intro.house",
}

## ── 兜底：认不出的地图类型 ──────────────────────────────────
## 数据里写错记号时（例如 `&"roof"`），不静默变成"没有地图"，
## 而是**退回缺省类型**（草坪），并由 `--verify` 把错记号报出来。
const FALLBACK_ROWS := GameConstants.LAWN_ROWS_DEFAULT
const FALLBACK_COLS := GameConstants.LAWN_COLS_DEFAULT

## 兜底的名字键（正常永远走不到，因为 `normalize()` 一定会回到 `LAWN`）
const FALLBACK_NAME_KEY := "ui.map_type.lawn"
## 兜底的开场文字键（同上）
const FALLBACK_INTRO_KEY := "ui.level_intro.house"


## 把"数据里写的值"归一成清单里的记号（认不出 -> `LAWN`）。
static func normalize(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if ALL.has(token) else DEFAULT
	return DEFAULT


## 这个值是不是一个**合法**的地图类型（`--verify` 会查；数据写错时不要静默放过）
static func is_valid(value) -> bool:
	if value is StringName or value is String:
		return ALL.has(StringName(String(value).strip_edges().to_lower()))
	return false


## 英文记号（调试读数用；不要用于玩家界面）
static func describe(value) -> String:
	return String(normalize(value))


## 这一种地图类型的**行数**缺省值
static func rows_of(value) -> int:
	return maxi(1, SIZES.get(normalize(value), Vector2i(FALLBACK_COLS, FALLBACK_ROWS)).y)


## 这一种地图类型的**列数**缺省值
static func cols_of(value) -> int:
	return maxi(1, SIZES.get(normalize(value), Vector2i(FALLBACK_COLS, FALLBACK_ROWS)).x)


## 玩家可见的地图类型名（国际化键）
static func name_key(value) -> String:
	return NAME_KEYS.get(normalize(value), FALLBACK_NAME_KEY)


## **开场文字该用哪一条翻译键**（值里带一个 `%s`，由调用方填玩家名字）。
##
## ⚠ 本函数**只回答键名**，不调 `tr()`：数据层不做国际化
##   （与 `name_key` 的既有约定一致，见 2.4）。
static func intro_text_key(value) -> String:
	return INTRO_TEXT_KEYS.get(normalize(value), FALLBACK_INTRO_KEY)


## 这一种地图类型可用的**全部**类型记号（给自检遍历）
static func all() -> Array[StringName]:
	return ALL


# ---------------------------------------------------------------------------
# 图鉴场地（第 58 轮新增：地图类型 <-> 图鉴「场景」条目）
# ---------------------------------------------------------------------------
##
## ── 为什么需要它 ────────────────────────────────────────────────
##   业主要求图鉴里的**场地**按解锁状态置灰：*"已经解锁可查看的场地（未解锁的场地在
##   图鉴里置灰，不可预览且不可被点击……）"*。于是"这一关是哪种地图"必须能翻成
##   "图鉴里对应的那一条场地条目"。
##
##   映射表放在**这里**而不是 `core/almanac.gd` / `core/progression.gd`：
##   `core/almanac.gd` 不该认识地图类型（它是图鉴的读取模型，不是玩法数据），
##   `core/progression.gd` 也不该（它不认识具体是哪种地图）。
##   "地图类型是什么"的家就是本文件 —— 加一种新地图时，**这里加一行**即可。
##
## ⚠ 值 = `data/almanac/` 下那条场地条目的 **id**（不是资源路径 —— 与第 44 轮
##   "`.tres` 不要反复导入 ext_resource"一致），因此**不导入任何资源**。
const ALMANAC_ENTRY_IDS := {
	LAWN: &"lawn",
}


## **这一种地图类型对应哪一条图鉴场地条目**（没有对应关系时返回**空记号**）。
##
## ⚠ 认不出地图类型时返回空记号（而不是退回 LAWN 的那条）——
##   `CampaignData.scenes_of_level()` 拿到空记号就不解锁任何场地，
##   于是"数据写错了"表现为"这一关不解锁场地"，而 `--verify` 会把错记号报出来。
static func almanac_entry_id(value) -> StringName:
	return ALMANAC_ENTRY_IDS.get(normalize(value), &"")
