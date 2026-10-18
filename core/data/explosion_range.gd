extends Resource

## **爆炸范围（预制范围）的数据类**（第 47 轮新增）。
##
## ── 业主的规格（第 47 轮原文）────────────────────────────────
##   *"我希望你预定义以下爆炸的范围，并将现有的实例（土豆地雷、冰冻生菜、樱桃炸弹）
##   以及新实例（竹筒炮手的子弹——竹笋火箭弹）的所有爆炸都改为使用「预制爆炸范围」，
##   但同时爆炸也应当支持像现在这样通过显式设置来自定义范围。"*
##   *"爆炸范围只规定爆炸的范围（包括波及行的限制），不规定爆炸的源点（中心）、
##   是否有友伤（缺省为没有友伤，即只伤害敌人）、伤害、伤害类型、额外效果等等。"*
##
## ── 因此本类只装"几何 + 波及行"这两件事 ──────────────────────
##   * `shape`      形状：`&"rectangle"` / `&"circle"` / `&"screen"`（全屏）；
##   * `width_px` / `height_px`   矩形尺寸（`shape = rectangle` 或 `screen` 时用）；
##   * `radius_px`  圆半径（`shape = circle` 时用；数据里给的是半径，**不是**直径）；
##   * `row_scope`  波及哪些行：`&"same"` = 只波及同行 / `&"adjacent"` = 同行 + 上下各一行 /
##                  `&"any"` = 任意行。
##
##   **中心 / 友伤 / 伤害 / 伤害类型 / 额外效果一律不在本类里** —— 它们属于"哪一场爆炸"，
##   不属于"这种范围长什么样"。因此同一份 `data/explosions/potatomine.tres`
##   可以被土豆地雷的亡语、竹笋火箭弹命中后的爆炸、以及将来任何一场爆炸共用。
##
## ── 为什么 `shape` 也是字符串而不是枚举 ───────────────────────
##   与 `core/effects.gd` 的 `SHAPE_*`、`core/damage_types.gd` 同一套口径
##   （业主第 28 轮："能使用字符串就尽可能不要使用数字"）。
##   ⚠ 本类的 `shape` **直接就是 `Effects.SHAPE_*` 的三个记号**（含第 47 轮新增的
##     `screen`），不另造一套；`Effects.normalize_shape()` 认它。
##
## ── 六个预定义范围（业主逐条给的尺寸）──────────────────────────
##   | id | 形状 | 尺寸 | 波及行 | 谁在用 |
##   |---|---|---|---|---|
##   | `potatomine`   | 矩形 | 64 × 32  | 同行 | 土豆地雷 / 冰冻生菜 / **竹笋火箭弹的爆炸** |
##   | `cherrybomb`   | 圆形 | 直径 100（半径 50） | 同行 + 上下各一行 | 樱桃炸弹 |
##   | `doomshroom`   | 圆形 | 直径 240（半径 120） | 任意行 | 末日菇（本作尚未实装，先把范围备好） |
##   | `row`          | 矩形 | 500 × 32 | 同行 | 预留（"覆盖一整行"） |
##   | `column`       | 矩形 | 32 × 500 | 任意行 | 预留（"覆盖一整列"） |
##   | `screen`       | 全屏 | 整个 480×270 画布 | 任意行 | 预留（"覆盖全屏"） |
##
## ⚠ **半径 vs 直径**：业主说的是"直径 100 / 240 个世界像素"，而本类存的是**半径**
##   （与 `core/effects.gd` 的 `radius_px` 同一口径，绘制 / 命中判定都用半径）。
##   因此数据里写 `radius_px = 50.0` / `120.0`，`design_note` 里写明"直径"。
##
## ── 身份字段 ────────────────────────────────────────────────
##   `id` 是**引用名**：爆炸 spec 里写 `"range": &"potatomine"` 时按它查
##   （见 `core/explosion_ranges.gd`）。文件名 = id 是约定（`--verify` 会查），
##   与 `data/fusion_recipes/` 同一个思路。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 形状记号（**与 `core/effects.gd` 的 `SHAPE_*` 是同一套值**，见那边的说明）
const SHAPE_RECTANGLE := &"rectangle"
const SHAPE_CIRCLE := &"circle"
## **全屏**（第 47 轮新增）：覆盖整个虚拟画布（480×270），与爆炸中心在哪无关。
## 它是**画布坐标**里的一块固定矩形 —— 正式游戏时镜头就停在庭院中心（= 画布中心），
## 因此"全屏" = `Rect2(0, 0, 画布宽, 画布高)`，不需要向调用方要视口。
const SHAPE_SCREEN := &"screen"
const SHAPE_ALL: Array[StringName] = [SHAPE_RECTANGLE, SHAPE_CIRCLE, SHAPE_SCREEN]

## 波及行的记号
##   * `same`     只波及与中心同一行（世界坐标 y 差 < 半格高 = 16）；
##   * `adjacent` 同行 + 上一行 + 下一行（y 差 < 1.5 格高 = 48）；
##   * `any`      任意行（不做行过滤）。
const ROW_SAME := &"same"
const ROW_ADJACENT := &"adjacent"
const ROW_ANY := &"any"
const ROW_ALL: Array[StringName] = [ROW_SAME, ROW_ADJACENT, ROW_ANY]

## 引用名（= 爆炸 spec 里 `"range"` 写的那个记号；文件名应与它相同）
@export var id: StringName = &""

## 形状（取上面的 `SHAPE_*`）
@export_custom(PROPERTY_HINT_ENUM, "rectangle,circle,screen") var shape: StringName = SHAPE_RECTANGLE

## 矩形尺寸（世界像素）。`shape = rectangle` / `screen` 时有意义。
@export var width_px: float = 0.0
@export var height_px: float = 0.0
## 圆半径（世界像素；业主给的是直径，**填进来时要除以 2**）。
@export var radius_px: float = 0.0
## 波及行（取上面的 `ROW_*`）
@export_custom(PROPERTY_HINT_ENUM, "same,adjacent,any") var row_scope: StringName = ROW_ANY

## 说明：这个范围是给谁用的、尺寸从哪来（数据文件的可读性靠它）
@export_multiline var design_note: String = ""


## 形状是不是已知记号
func has_valid_shape() -> bool:
	return SHAPE_ALL.has(shape)


## 波及行是不是已知记号
func has_valid_row_scope() -> bool:
	return ROW_ALL.has(row_scope)


## 几何部分填全了吗（全屏不需要尺寸：它固定覆盖整个虚拟画布）
func has_valid_geometry() -> bool:
	if shape == SHAPE_CIRCLE:
		return radius_px > 0.0
	if shape == SHAPE_SCREEN:
		return true
	return width_px > 0.0 and height_px > 0.0


## 这份数据能不能用（`--verify` 与运行时都问它）
func is_complete() -> bool:
	return id != &"" and has_valid_shape() and has_valid_row_scope() and has_valid_geometry()


## 一句话描述（调试读数 / `--verify` 输出 / design_note 用）
func describe() -> String:
	var geometry := ""
	match shape:
		SHAPE_CIRCLE:
			geometry = "圆 直径 %.0f（半径 %.0f）" % [radius_px * 2.0, radius_px]
		SHAPE_SCREEN:
			geometry = "全屏"
		_:
			geometry = "矩形 %.0f x %.0f" % [width_px, height_px]
	var rows := ""
	match row_scope:
		ROW_SAME:
			rows = "只波及同行"
		ROW_ADJACENT:
			rows = "波及同行与上下各一行"
		_:
			rows = "波及任意行"
	return "%s：%s，%s" % [str(id), geometry, rows]


## 把数据里读到的形状归一成已知记号（写错时退回矩形，与 `Effects.normalize_shape()` 一致）
static func normalize_shape(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if SHAPE_ALL.has(token) else SHAPE_RECTANGLE
	return SHAPE_RECTANGLE


## 把数据里读到的波及行归一成已知记号（写错时退回"任意行" = 不过滤）
static func normalize_row_scope(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if ROW_ALL.has(token) else ROW_ANY
	return ROW_ANY
