extends RefCounted

## **效应（effect）与爆炸（explosion）的统一结算**（第 17 轮新增）。
##
## ── 为什么需要"效应"这个概念 ────────────────────────────────
##   业主第 17 轮确立了一条关键原则：
##   > **伤害本身不造成、也不解除任何状态；是否造成状态由效应本身定义。**
##
##   所以"打中一个敌人"这件事要拆成两半：
##     1. **伤害**：数值 + 伤害类型（`core/damage_types.gd` 的清单）；
##     2. **效应**：这次命中/爆炸到底对哪些生物做了什么（造成状态、爆炸……）。
##   本文件是第 2 半的统一实现。伤害的唯一实现仍然是 `core/damage.gd`。
##
## ── 爆炸（explosion）的定义（业主原话）──────────────────────
##   + 爆炸**只持续一瞬**（因此不需要"持续时间"，只有一次结算）。
##   + 范围可能是**圆形**（指定半径）或**矩形**（指定宽、高）。
##   + 无论哪种，都要指定**中心**。
##
##   本文件提供三种形状（矩形 / 圆形 / 第 47 轮新增的全屏）的命中判定，
##   以及"圆心/中心在实体中心还是格子中心"的选择。
##
## ── 亡语（deathrattle）的落地点 ─────────────────────────────
##   业主：**当一个生物因任何原因死亡时，其亡语效果会被触发。**
##   实现方式：实体死亡时统一调用一次 `plant`/`zombie` 自己的 `_die()`，
##   而 `_die()` 里发 `died` 信号**之前**先把亡语效应结算掉。
##   因此"亡语"是实体生命周期的一部分，不是某种植物的特殊代码。
##   ⚠ 关键推论（业主明确要求）：亡语**必须对"被啃死"与"被打死"同样生效**。
##     土豆地雷的用法就是"被敌人啃死时也要炸"。
##
## ── 范围与"敌方生物" ────────────────────────────────────────
##   爆炸只打**敌方生物**（业主的用词）。目前只有两种生物：
##   植物（我方）与僵尸（敌方），因此"敌方"就是相对施放者的另一侧。
##   实现上不硬编码"僵尸"：调用方传入 `enemies`（一个数组），
##   由调用方决定谁能被打——这样将来有"友方僵尸"或"敌方植物"时不必改本文件。
##
## ── 伤害类型与颜色 ──────────────────────────────────────────
##   爆炸的伤害类型由数据指定（土豆地雷 = 爆炸伤害，冰冻生菜 = 冰霜伤害）。
##   本文件不假设任何类型，也不因类型而附加状态（那是 `conditions` 字段的事）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Damage = preload("res://core/damage.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const EntityCondition = preload("res://core/entity_condition.gd")
const TimeFormat = preload("res://core/time_format.gd")
## 全屏爆炸要用"整个虚拟画布"作矩形（第 47 轮，见 `SHAPE_SCREEN`）
const GameConstants = preload("res://core/game_constants.gd")
## **预制爆炸范围**的唯一查找层（第 47 轮）：spec 写 `"range": &"potatomine"` 时按 id 取
const ExplosionRanges = preload("res://core/explosion_ranges.gd")
## 击退账本的静态中转（第 47 轮）：爆炸把击退交给目标，不关心目标是什么
const Knockback = preload("res://core/knockback.gd")

## 爆炸/范围的形状（**第 28 轮起写成字符串**，业主："能使用字符串就尽可能不要使用数字"）。
##
## `.tres` 里写 **`&"rectangle"`** / `&"circle"`（与 `damage_type` 同一种写法），
## 不再是序号；旧序号（0/1）仍然认（见 `SHAPE_LEGACY_INTS`）。
const SHAPE_RECTANGLE := &"rectangle"
const SHAPE_CIRCLE := &"circle"
## **全屏**（第 47 轮新增，与 `core/data/explosion_range.gd` 的 `SHAPE_SCREEN` 同一个记号）：
## 覆盖**整个虚拟画布**（480×270，见 `GameConstants.canvas_size()`），与爆炸中心在哪无关。
## 它是画布坐标里的一块固定矩形 —— 正式游戏时镜头停在庭院中心（= 画布中心），
## 因此"全屏" = `Rect2(0, 0, 画布宽, 画布高)`，不需要向调用方要视口。
const SHAPE_SCREEN := &"screen"
const SHAPE_ALL: Array[StringName] = [SHAPE_RECTANGLE, SHAPE_CIRCLE, SHAPE_SCREEN]
## **旧写法**（第 17~27 轮）：`.tres` 里存序号
const SHAPE_LEGACY_INTS := {0: SHAPE_RECTANGLE, 1: SHAPE_CIRCLE}
## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串）
const SHAPE_HINT := "rectangle,circle,screen"
## 英文记号（打印 / 文档用）
const SHAPE_TOKENS: Array[String] = ["rectangle", "circle", "screen"]


## **波及哪些行**（第 47 轮新增；与 `core/data/explosion_range.gd` 的 `ROW_*` 同一套值）。
##
## 第 18~46 轮表达这件事的只有布尔量 `same_row_only`（true = 同行 / false = 不限）。
## 第 47 轮业主把"樱桃炸弹要波及同行与上下各一行"写成了规格，布尔量表达不了，
## 于是升级成三值记号；旧字段 `same_row_only` 仍然认（true -> same，false -> any），
## 见 `row_scope_of()` 的取值顺序。
const ROW_SCOPE_SAME := &"same"
const ROW_SCOPE_ADJACENT := &"adjacent"
const ROW_SCOPE_ANY := &"any"
const ROW_SCOPE_ALL: Array[StringName] = [ROW_SCOPE_SAME, ROW_SCOPE_ADJACENT, ROW_SCOPE_ANY]
const ROW_SCOPE_HINT := "same,adjacent,any"

## 行过滤的容差（世界像素）。本作地格高 32（`GameConstants.CELL_SIZE`）：
##   * same     = |dy| < **16**（半格）：行中心相差 0 才算同行，差半格以上就不算；
##   * adjacent = |dy| < **48**（1.5 格）：同行 0 + 上下各一行 32 都算，隔一行 64 不算。
## ⚠ 用 `<` 而不是 `<=`：32 的双倍（64，即隔一行）必须被排除，而 32 本身必须保留。
##   写 `<= 48` 不会错（48 不是任何行中心的差值），但 `< 48` 与业主"半格 / 1.5 格"
##   的措辞逐字一致，也把"容差 = 半格"的边界说清楚（dy = 16 恰好不是同一行）。
##
## 缺省行高：与 `core/game_constants.gd` 的 `CELL_SIZE` 一致。三个常量从同一个数派生，
## 于是改行高时"容差"与 `filter_row_scope()` 的缺省参数一起变，不会出现
## "容差是 16 但行高是 40"这种自相矛盾。
const ROW_HEIGHT_PX := 32.0
const SAME_ROW_TOLERANCE_PX := ROW_HEIGHT_PX * 0.5
const ADJACENT_ROW_TOLERANCE_PX := ROW_HEIGHT_PX * 1.5

## **中心**指的是什么（同样在第 28 轮改成字符串）。
##
## 两种都可能用得上，因此做成开关而不是写死：
##   - `&"cell"` 格子中心：土豆地雷 / 冰冻生菜的爆炸是"以该植物所在格的中心为中心"（业主原话）；
##   - `&"creature"` 实体中心：将来"以自己身体为中心"的效果（例如自爆僵尸）用这个。
const CENTER_CELL := &"cell"
const CENTER_CREATURE := &"creature"
const CENTER_ALL: Array[StringName] = [CENTER_CELL, CENTER_CREATURE]
const CENTER_LEGACY_INTS := {0: CENTER_CELL, 1: CENTER_CREATURE}
const CENTER_HINT := "cell,creature"
const CENTER_TOKENS: Array[String] = ["cell", "creature"]


## 把数据里写的形状归一成上面三个记号（字符串推荐 / 旧序号兼容）
static func normalize_shape(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if SHAPE_ALL.has(token) else SHAPE_RECTANGLE
	if value is int or value is float:
		return SHAPE_LEGACY_INTS.get(int(value), SHAPE_RECTANGLE)
	return SHAPE_RECTANGLE


static func is_valid_shape(value) -> bool:
	if value is StringName or value is String:
		return SHAPE_ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return SHAPE_LEGACY_INTS.has(int(value))
	return false


static func normalize_center(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if CENTER_ALL.has(token) else CENTER_CELL
	if value is int or value is float:
		return CENTER_LEGACY_INTS.get(int(value), CENTER_CELL)
	return CENTER_CELL


static func is_valid_center(value) -> bool:
	if value is StringName or value is String:
		return CENTER_ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return CENTER_LEGACY_INTS.has(int(value))
	return false


## 把数据里写的**波及行**归一成上面三个记号（写错 -> `any` = 不过滤，与缺省一致）。
##
## ⚠ 这里没有"旧序号"：第 18~46 轮用的是布尔量 `same_row_only`，它由
##   `row_scope_of()` 在**取 spec 的时候**翻译（true -> same / false -> any），
##   不经过本函数。
static func normalize_row_scope(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if ROW_SCOPE_ALL.has(token) else ROW_SCOPE_ANY
	return ROW_SCOPE_ANY


## 波及行是不是已知记号（`--verify` 用它拦"写错一个字母就静默不过滤"的数据错误）
static func is_valid_row_scope(value) -> bool:
	if value is StringName or value is String:
		return ROW_SCOPE_ALL.has(StringName(String(value).strip_edges().to_lower()))
	return false


# ---------------------------------------------------------------------------
# 范围命中判定
# ---------------------------------------------------------------------------

## 求出一个范围效果的**世界矩形**（矩形 / 全屏形状用；圆形的矩形只是包围盒，不参与判定）。
##
## 参数：
##   `shape` / `center` 见上面的枚举；
##   `center_point` 是实体中心的世界坐标（`Center.CREATURE` 时直接用）；
##   `cell_center` 是"所在格中心"的世界坐标（`Center.CELL` 时用它；
##                 调用方没有格子概念时可以传 `center_point`）。
##
## ⚠ **全屏形状在这里短路**（第 47 轮）：它固定等于整个虚拟画布，
##   与中心 / 宽高**都无关** —— 业主的措辞是"覆盖全屏"，那就不能让它随爆炸中心
##   挪来挪去（否则樱桃炸弹在屏幕左上角爆炸时"全屏"会只盖住左上四分之一）。
static func footprint_rect(shape, center, center_point: Vector2,
		cell_center: Vector2, width_px: float, height_px: float) -> Rect2:
	var normalized_shape := normalize_shape(shape)
	if normalized_shape == SHAPE_SCREEN:
		return Rect2(Vector2.ZERO, Vector2(GameConstants.canvas_size()))
	# 形状与中心都可能是"数据里写的字符串或旧序号"，统一在这里归一（第 28 轮）。
	# 传进来的值在这之后一律是 StringName，下面各函数直接与常量比较即可。
	var origin := cell_center if normalize_center(center) == CENTER_CELL else center_point
	return Rect2(origin - Vector2(width_px, height_px) * 0.5,
		Vector2(width_px, height_px))


## 某个世界坐标是否落在范围内（圆形走距离判定；矩形与全屏都走矩形包含判定）。
##
## 判定用的是**目标的中心点**。占位图形阶段所有生物都以中心定位，
## 用中心点既简单又与"格子游戏"的直觉一致（12.6 的占位图形也都是居中的）。
static func contains_point(shape, rect: Rect2, center_point: Vector2,
		radius_px: float, target_point: Vector2) -> bool:
	if normalize_shape(shape) == SHAPE_CIRCLE:
		return center_point.distance_to(target_point) <= radius_px
	return rect.has_point(target_point)


## 某个**生物**是否与范围重叠（用两个碰撞箱求交，而不是"中心点是否在里面"）。
##
## ── 为什么需要这一种（第 17 轮实测的结论，重要）──────────────
##   业主给的爆炸规格是 **48x32 像素**（宽 1.5 格、高 1 格）。
##   ⚠ 这个尺寸在格子中心对齐时**恰好只覆盖一格**：以格中心为圆心时
##     矩形范围是 x ∈ [中心−24, 中心+24]，而相邻格中心在 ±32
##     （实测：cell(3,2) 中心 192 -> 矩形 168..216；cell(4,2) 中心 224 -> 在外面）。
##
##   于是"按中心点判定"会带来一个反直觉的后果：
##   僵尸的判定用的是**前缘**（它站在相邻格里啃植物时，身体中心离得很远），
##   所以土豆地雷会在"僵尸看起来已经踩上来"的时候还炸不到它。
##
##   对地雷 / 生菜这类"对方碰到我就引爆"的东西，正确的规则是
##   **"只要敌人的碰撞箱与爆炸范围有重叠就算命中"** —— 也就是本函数。
##   业主的原话也正是"处于该范围内的所有敌方生物"：
##   "处于范围内"对一个大体积生物来说就是"占着范围里的一块地方"。
##
##   两种判定都保留：`resolve_explosion()` 的 `contact_by_overlap` 决定用哪一种。
##   需要"中心点判定"的场合（例如"光环只作用于站在正中间的敌人"）仍然可用。
static func overlaps_creature(shape, rect: Rect2, center_point: Vector2,
		radius_px: float, target) -> bool:
	var size: Vector2 = target.box_size()
	var target_rect := Rect2(target.position - size * 0.5, size)
	if normalize_shape(shape) == SHAPE_CIRCLE:
		# 圆与轴对齐矩形求交：把圆心**钳**到矩形上得到最近点，再比距离。
		# 这是"矩形与圆是否相交"的标准做法，不需要逐像素采样。
		var closest := Vector2(
			clampf(center_point.x, target_rect.position.x, target_rect.end.x),
			clampf(center_point.y, target_rect.position.y, target_rect.end.y))
		return center_point.distance_to(closest) <= radius_px
	return rect.intersects(target_rect)


## 从一组候选生物里筛出落在范围内的（**不做任何伤害**，纯粹是几何筛选）。
##
## `targets` 里的每一项需要有 `position`（世界坐标）、`box_size()` 与 `is_alive()`。
## `by_overlap` = true 时用**碰撞箱重叠**判定（地雷 / 生菜要的语义），
## false 时用**中心点**判定。理由见 `overlaps_creature()` 的说明。
## 返回的数组保持原顺序，便于自测写出稳定的断言。
static func select_targets(shape, rect: Rect2, center_point: Vector2,
		radius_px: float, targets: Array, by_overlap: bool = false) -> Array:
	var result: Array = []
	var normalized_shape := normalize_shape(shape)
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not target.is_alive():
			continue
		var hit := false
		if by_overlap and target.has_method("box_size"):
			hit = overlaps_creature(normalized_shape, rect, center_point, radius_px, target)
		else:
			hit = contains_point(
				normalized_shape, rect, center_point, radius_px, target.position)
		if hit:
			result.append(target)
	return result


# ---------------------------------------------------------------------------
# 预制爆炸范围 -> 几何与波及行（第 47 轮新增）
# ---------------------------------------------------------------------------
##
## 业主第 47 轮：*"我希望你预定义以下爆炸的范围，并将现有的实例（土豆地雷、冰冻生菜、
## 樱桃炸弹）以及新实例（竹筒炮手的子弹——竹笋火箭弹）的所有爆炸都改为使用
## 「预制爆炸范围」，但同时爆炸也应当支持像现在这样通过显式设置来自定义范围。"*
##
## 因此一场爆炸的几何有**两个来源**，本节的函数负责把它们合并成唯一一份：
##   * spec["range"] = 预制范围 id（`data/explosions/*.tres`，见 `core/explosion_ranges.gd`）；
##   * spec 里的显式字段（第 17~46 轮的老写法，现在仍然完整支持）。
## ⚠ 取值顺序只写在 `resolved_range()` 一处：触发判定（`Plant.is_enemy_in_effect_range`）
##   与结算（`resolve_explosion`）都从它取几何，否则会出现
##   "引爆了却没打到"或"打到了却没引爆"（第 17 轮踩过这个坑）。

## 取 spec 引用的**预制爆炸范围**（没写 `range` 时返回 null）。
##
## 返回 null 的两种情形要分清（调用方只关心"有没有拿到"）：
##   * **没写** `range`：老写法，用显式字段，不是错误；
##   * **写了但查不到**：`ExplosionRanges.get_range()` 会 `push_warning` 并记一条
##     运行时说明（同一个 id 只记一次，因此不会每场爆炸刷屏），这里**退回显式字段** ——
##     于是数据写错时爆炸仍按显式几何炸开，而不是静默变成 0 尺寸什么都炸不到。
static func range_of(spec: Dictionary) -> Resource:
	var raw = spec.get("range", null)
	if raw == null:
		return null
	if not (raw is StringName or raw is String or raw is int or raw is float):
		push_warning("[effects] range 必须是预制爆炸范围的 id 字符串（实际 %s，已忽略）"
			% str(raw))
		return null
	var token := StringName(String(raw).strip_edges())
	if token == &"":
		return null
	return ExplosionRanges.get_range(token)


## 把"预制范围 + 显式字段"合并成**这份 spec 实际会用的几何与波及行**。
##
## ── 取值顺序（业主："爆炸也应当支持像现在这样通过显式设置来自定义范围"）──
##   1. **预制范围**（spec["range"]）提供缺省值；
##   2. **显式字段逐项覆盖**：`shape` / `width_px` / `height_px` / `radius_px` / `row_scope`；
##   3. 旧字段 `same_row_only` 仍然认（true -> same，false -> any）；
##      它**显式写出时同样覆盖** range 的 row_scope —— 第 18 轮的数据就是靠它。
##
## 返回 `{shape, width_px, height_px, radius_px, row_scope, range_id}`。
## `range_id` 为 `&""` = 这场爆炸没有引用预制范围（调试读数 / 自测用）。
static func resolved_range(spec: Dictionary) -> Dictionary:
	var range_data := range_of(spec)
	var range_id := &""
	if range_data != null:
		range_id = StringName(range_data.id)
	var shape: StringName = SHAPE_RECTANGLE
	if spec.has("shape"):
		shape = normalize_shape(spec["shape"])
	elif range_data != null:
		shape = normalize_shape(range_data.shape)
	var width_px := 0.0
	if spec.has("width_px"):
		width_px = float(spec["width_px"])
	elif range_data != null:
		width_px = float(range_data.width_px)
	var height_px := 0.0
	if spec.has("height_px"):
		height_px = float(spec["height_px"])
	elif range_data != null:
		height_px = float(range_data.height_px)
	var radius_px := 0.0
	if spec.has("radius_px"):
		radius_px = float(spec["radius_px"])
	elif range_data != null:
		radius_px = float(range_data.radius_px)
	var row_scope: StringName = ROW_SCOPE_ANY
	if spec.has("row_scope"):
		row_scope = normalize_row_scope(spec["row_scope"])
	elif spec.has("same_row_only"):
		row_scope = ROW_SCOPE_SAME if bool(spec["same_row_only"]) else ROW_SCOPE_ANY
	elif range_data != null:
		row_scope = normalize_row_scope(range_data.row_scope)
	return {
		"shape": shape,
		"width_px": width_px,
		"height_px": height_px,
		"radius_px": radius_px,
		"row_scope": row_scope,
		"range_id": range_id,
	}


## 这场爆炸**波及哪些行**（`ROW_SCOPE_SAME` / `ADJACENT` / `ANY`）。
##
## 单独暴露成函数是因为"触发判定"（`Plant._spec_reaches_enemy()`）只需要行规则，
## 不需要矩形；而它必须与 `resolve_explosion()` 用**同一个取值顺序**。
static func row_scope_of(spec: Dictionary) -> StringName:
	return StringName(resolved_range(spec)["row_scope"])


## 某场爆炸的**覆盖范围**（第 18 轮：注意命名 —— 爆炸**不一定造成伤害**，
## 所以这里叫"（爆炸）覆盖范围"，业主明确要求不要叫"伤害范围"）。
##
## 返回 `{shape, rect, center, radius_px, center_kind, row_scope, range_id}`，供两处共用：
##   1. `resolve_explosion()` 用它筛目标；
##   2. `Plant.is_enemy_in_effect_range()` 用它做**触发判定**
##      （业主："触发他们效果的范围等同于爆炸的覆盖范围"，对地雷/生菜是特例）。
##
## 抽成一个函数是必要的：触发判定与范围结算**必须用同一套几何**，
## 否则会出现"引爆了却没打到"或"打到了却没引爆"（第 17 轮踩过）。
static func explosion_footprint(spec: Dictionary, center_point: Vector2,
		cell_center: Vector2) -> Dictionary:
	# 几何与波及行都从 `resolved_range()` 取（预制范围 + 显式覆盖的唯一合并点）
	var geometry := resolved_range(spec)
	var shape: StringName = geometry["shape"]
	var center_kind := normalize_center(spec.get("center", CENTER_CELL))
	var width_px := float(geometry["width_px"])
	var height_px := float(geometry["height_px"])
	var radius_px := float(geometry["radius_px"])
	var rect := footprint_rect(shape, center_kind, center_point, cell_center,
		width_px, height_px)
	var origin := cell_center if center_kind == CENTER_CELL else center_point
	if shape == SHAPE_SCREEN:
		# 全屏的"中心"只能是画布中心 —— 没有别的有意义的点（见 `footprint_rect()`）
		origin = rect.get_center()
	return {
		"shape": shape,
		"rect": rect,
		"center": origin,
		"radius_px": radius_px,
		"center_kind": center_kind,
		"row_scope": StringName(geometry["row_scope"]),
		"range_id": StringName(geometry["range_id"]),
	}


## 一场爆炸的**覆盖范围是否够到某个生物**。触发判定与范围结算共用它。
static func covers_creature(spec: Dictionary, center_point: Vector2, cell_center: Vector2,
		target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var footprint := explosion_footprint(spec, center_point, cell_center)
	# 缺省用"碰撞箱重叠"（业主："contact_by_overlap 缺省是，但可以被覆写"）
	var by_overlap := bool(spec.get("contact_by_overlap", true))
	return not select_targets(
		footprint["shape"], footprint["rect"], footprint["center"],
		float(footprint["radius_px"]), [target], by_overlap).is_empty()


## 是否只作用于**与中心同一行**的敌人（第 18~46 轮的判据，兼容包装）。
##
## 业主第 18 轮："我预期这两者的爆炸都只针对同一行的敌人，不同行的敌人即使被覆盖到了
## 也不会受到影响。"（土豆地雷与冰冻生菜都是如此。）
##
## ⚠ 这是**每个效应自己**的规则（放在爆炸的 spec 里），不是植物的属性：
##   同一株植物将来完全可以有"一场只打本行 + 一场打全场"的两场爆炸。
##   第 47 轮起"波及哪几行"升级成三值 `row_scope`（见 `row_scope_of()`），
##   本函数保留为兼容包装：spec 写 `same_row_only = true` 时它就是 true。
static func same_row_only(spec: Dictionary) -> bool:
	return row_scope_of(spec) == ROW_SCOPE_SAME


## 按"只打同行"过滤目标（兼容包装，委托 `filter_row_scope()`）
static func filter_same_row(targets: Array, center_point: Vector2,
		row_height_px: float = ROW_HEIGHT_PX) -> Array:
	return filter_row_scope(targets, center_point, ROW_SCOPE_SAME, row_height_px)


## **行波及的唯一过滤实现**（第 47 轮）。
##
## `scope`：
##   * `same`     -> 只留 |dy| < **半格（16）** 的目标；
##   * `adjacent` -> 只留 |dy| < **1.5 格（48）** 的目标（同行 + 上下各一行）；
##   * `any`      -> 原样返回（不过滤）。
##
## "同一行"的判定用**世界坐标的 y 距离**：本作地格高度是 32 虚拟像素，
## 因此 y 差小于半个格高就认为在同一行（不需要网格管理器，
## 于是自测里不必伪造网格也能验证这条规则）。
## 返回的数组保持原顺序（自测能写出稳定的断言），并顺手丢掉 null / 无效目标。
static func filter_row_scope(targets: Array, center_point: Vector2, scope,
		row_height_px: float = ROW_HEIGHT_PX) -> Array:
	var normalized := normalize_row_scope(scope)
	if normalized == ROW_SCOPE_ANY:
		return targets
	if targets.is_empty():
		return targets
	var tolerance := row_height_px * (0.5 if normalized == ROW_SCOPE_SAME else 1.5)
	var result: Array = []
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if absf(float(target.position.y) - center_point.y) < tolerance:
			result.append(target)
	return result


# ---------------------------------------------------------------------------
# 调试：最近发生的爆炸的覆盖范围（第 41 轮新增）
# ---------------------------------------------------------------------------
##
## 业主第 41 轮：*"我希望增加一个调试功能：当爆炸产生时（樱桃炸弹，土豆地雷，
## 冰冻生菜等等），在屏幕上画一个短暂停留半秒的不透明度为 0.3 的圆形或方形
## （颜色为这次爆炸的伤害类型的亮色，不造成伤害则使用 typeless damage 的亮色），
## 来展示爆炸会覆盖的范围。"*
##
## ── 为什么"记账"在这里、"画"在别处 ──────────────────────────
##   本文件是**纯规则层**：它不知道摄像机、也不知道谁是界面。而调试图形必须与
##   世界坐标同一套变换才能"画在爆炸真的发生的地方"。
##   因此这里只**记下几何与颜色**（`_record_explosion()`），由世界坐标里的
##   调试叠层（`gameplay/battle_ui.gd`）每个物理步**取走**并画 50 厘秒。
##   `take_recent_explosions()` 是"取出并清空"，所以不会一帧一帧地重复画同一个爆炸。
##
## ⚠ 这是**唯一的爆炸入口** `resolve_explosion()` 的副作用。凡是"爆炸"都走它
##   （植物亡语、土豆地雷/冰冻生菜/樱桃炸弹、子弹命中时的爆炸效应），
##   所以不需要在每种植物里各记一笔。

## 未取走的记录最多留几条（防御性上限：一次大范围爆炸 + 自测里连着跑很多场）
const DEBUG_RECENT_LIMIT := 32

## 待取走的爆炸记录（见上面那段说明）
static var _recent: Array[Dictionary] = []


## **取出**自上次调用以来结算过的所有爆炸（并清空）。
##
## 每项：`{shape, rect, center, radius_px, color}`：
##   `shape`      `SHAPE_CIRCLE` / `SHAPE_RECTANGLE`
##   `rect`       矩形的世界矩形（圆心形状时忽略）
##   `center`     圆心（矩形形状时忽略）
##   `radius_px`  半径
##   `color`      这次爆炸读到的**调试颜色**（见 `debug_color()`）
static func take_recent_explosions() -> Array[Dictionary]:
	var taken := _recent
	_recent = []
	return taken


## 现在有几条待取走的记录（自测用）
static func recent_explosion_count() -> int:
	return _recent.size()


## 清空待取走的记录（换关卡 / 自测清场用）
static func clear_recent_explosions() -> void:
	_recent = []


## **这次爆炸该用什么颜色画调试图形**（业主的规格）。
##
## * 造成伤害 -> 该**伤害类型**的亮色（`core/damage_types.gd` 的 `BRIGHT_COLORS`）；
## * **不造成伤害**（`damage <= 0`）-> **无类型**的亮色。
##
## ⚠ 判断的是"这场爆炸**有没有伤害**"，不是"有没有写伤害类型"：
##   冰冻生菜那种"50 点冰霜伤害 + 冻结"用冰霜色，而将来"只上状态、不造成伤害"
##   的爆炸会落到无类型的亮色上 —— 正是业主那句话的意思。
static func debug_color(damage: int, damage_type: StringName) -> Color:
	if damage <= 0:
		return DamageTypes.bright_color(DamageTypes.TYPELESS)
	return DamageTypes.bright_color(damage_type)


## 记一笔（只从 `resolve_explosion()` 调用）
static func _record_explosion(shape: StringName, rect: Rect2, center: Vector2,
		radius_px: float, damage: int, damage_type: StringName) -> void:
	if _recent.size() >= DEBUG_RECENT_LIMIT:
		_recent.pop_front()
	_recent.append({
		"shape": shape,
		"rect": rect,
		"center": center,
		"radius_px": radius_px,
		"color": debug_color(damage, damage_type),
	})


# ---------------------------------------------------------------------------
# 结算
# ---------------------------------------------------------------------------

## 击退方向写 `&"travel"` 时的记号（第 47 轮：竹笋火箭弹"沿飞行方向击退"）。
##
## 它是一个**占位记号**：真实方向只有子弹自己知道，因此必须由
## `resolve_hit_effects(..., travel_direction)` 在结算前解析掉；
## `resolve_explosion()` 只接受 Vector2（见 `explosion_knockbacks()`）。
const TRAVEL_DIRECTION := &"travel"


## 把爆炸 spec 里的 `knockbacks` 解析成**只含 Vector2 方向**的列表。
##
## 条目形如 `{"direction": Vector2, "distance_px": float, "duration_cs": int}`。
## 这里对写错的条目 `push_warning` 并跳过，绝不猜方向：
##   * 不是字典 / 方向不是 Vector2 / 方向是零向量 -> 跳过；
##   * `&"travel"` 也跳过 —— 它必须由 `resolve_hit_effects()` 用
##     `resolve_travel_knockbacks()` 先解析（爆炸自己不知道子弹往哪飞）。
static func explosion_knockbacks(entries) -> Array:
	var result: Array = []
	if not (entries is Array):
		# 数据写错（例如 `knockbacks = 5`）时不要崩：警告并当作"没有击退"
		push_warning("[effects] knockbacks 必须是数组（实际 %s，已忽略）" % str(entries))
		return result
	for entry in entries:
		if not (entry is Dictionary):
			push_warning("[effects] knockbacks 的每一项必须是字典（实际 %s，已跳过）"
				% str(entry))
			continue
		var raw_direction = entry.get("direction", null)
		if not (raw_direction is Vector2):
			push_warning("[effects] 爆炸的击退方向必须是 Vector2"
				+ "（&\"travel\" 只能由 resolve_hit_effects 解析）；已跳过这一条")
			continue
		var direction: Vector2 = raw_direction
		if direction == Vector2.ZERO:
			push_warning("[effects] 爆炸的击退方向是零向量（没有方向，已跳过这一条）")
			continue
		result.append({
			"direction": direction,
			"distance_px": float(entry.get("distance_px", 0.0)),
			"duration_cs": maxi(0, int(entry.get("duration_cs", 0))),
		})
	return result


## 解析 `knockbacks` 里的方向（**子弹命中效应专用**，见 `resolve_hit_effects()`）。
##
## 与 `explosion_knockbacks()` 的区别：这里**允许** `&"travel"`，把它替换成调用方给的
## `travel_direction`（子弹的飞行方向）—— 业主第 47 轮对竹笋火箭弹的规格是
## "在 40 毫秒内沿子弹飞行的方向匀速击退 8 个世界像素"，而"飞行方向"只有子弹知道。
##
## 零向量的两种情形都 `push_warning` 并跳过该条（业主："方向必须显式指定"）：
##   * `&"travel"` 但调用方没给飞行方向（例如子弹速度恰好是 0）；
##   * 显式写了一个零向量。
static func resolve_travel_knockbacks(entries, travel_direction: Vector2) -> Array:
	var resolved: Array = []
	if not (entries is Array):
		push_warning("[effects] knockbacks 必须是数组（实际 %s，已忽略）" % str(entries))
		return resolved
	for entry in entries:
		if not (entry is Dictionary):
			push_warning("[effects] knockbacks 的每一项必须是字典（实际 %s，已跳过）"
				% str(entry))
			continue
		var raw_direction = entry.get("direction", null)
		var direction := Vector2.ZERO
		var is_travel := false
		if raw_direction is Vector2:
			direction = raw_direction
		elif raw_direction is StringName or raw_direction is String:
			var token := StringName(String(raw_direction).strip_edges().to_lower())
			if token != TRAVEL_DIRECTION:
				push_warning("[effects] 未知的击退方向记号「%s」（只有 &\"travel\" 是记号，"
					% str(token) + "其余请直接写 Vector2；已跳过这一条）")
				continue
			is_travel = true
			direction = travel_direction
		else:
			push_warning("[effects] 击退方向必须是 Vector2 或 &\"travel\"（实际 %s，已跳过）"
				% str(raw_direction))
			continue
		if direction == Vector2.ZERO:
			if is_travel:
				push_warning("[effects] 击退方向写的是 &\"travel\"，但调用方没有提供飞行方向"
					+ "（零向量，已跳过这一条）")
			else:
				push_warning("[effects] 爆炸的击退方向是零向量（没有方向，已跳过这一条）")
			continue
		resolved.append({
			"direction": direction,
			"distance_px": float(entry.get("distance_px", 0.0)),
			"duration_cs": maxi(0, int(entry.get("duration_cs", 0))),
		})
	return resolved


## 结算**一场爆炸**。
##
## 参数：
##   `spec` 是一张字典，键与缺省值如下（全部可选，缺省 = "什么都不做"）：
##     **范围来源（第 47 轮两层）**
##     range(StringName)        预制爆炸范围的 id（见 `data/explosions/`）；
##                              缺失 / 不存在时退回显式字段（不存在会 push_warning 一次）
##     shape / width_px / height_px / radius_px / row_scope
##                              逐项**覆盖**预制范围（老写法照旧完整可用）
##     same_row_only(bool)      **旧字段**：true = 只打同行，false = 不限行；
##                              显式写出时同样覆盖 range 的 row_scope
##     center / center_point(Vector2) / cell_center(Vector2)  中心（不属于范围数据）
##     damage(int) / damage_type(StringName) / resistance_penetration(int)
##     conditions(Array)  形如 [{condition, duration_cs}, ...]
##     knockbacks(Array) 形如 [{direction: Vector2, distance_px, duration_cs}, ...]
##                       命中后给每个目标施加击退（叠加由 `core/knockback.gd` 管）
##     enemies(Array)   候选目标（只打这些；调用方负责"谁是敌人"）
##     exclude(Array)   要排除的目标
##     contact_by_overlap(bool)  true = 用**碰撞箱重叠**判定（缺省），
##                              false = 用**中心点**判定。见 `overlaps_creature()`。
##
## 返回一张结果字典：`{"hit", "targets", "details", "rect", "center", "shape",
## "row_scope", "range_id"}`，供调试读数与自测使用。
##
## ── 结算顺序（有意如此）─────────────────────────────────────
##   先算伤害（`core/damage.gd`），再赋予状态，**最后**施加击退（第 47 轮）。
##   理由：状态的赋予是"结果"的一部分，而伤害可能打死目标；
##   先伤害符合"命中 -> 生效"的直觉，也让"被这一击打死的东西不会再获得状态"
##   这句话有确定的含义（目标死了就跳过给状态）。
##   击退放在最后，是把它当成"伤害/状态之后的位移后果"——
##   于是"这一炸打死了它"与"这一炸把它推走"在明细里是两个可分开读的字段。
static func resolve_explosion(spec: Dictionary) -> Dictionary:
	var center_point: Vector2 = spec.get("center_point", Vector2.ZERO)
	var cell_center: Vector2 = spec.get("cell_center", center_point)
	var damage: int = int(spec.get("damage", 0))
	var damage_type: StringName = spec.get("damage_type", &"")
	var penetration: int = int(spec.get("resistance_penetration", 0))
	var conditions: Array = spec.get("conditions", [])
	var enemies: Array = spec.get("enemies", [])
	var exclude: Array = spec.get("exclude", [])
	# 几何 + 波及行都从 `explosion_footprint()` 取（它内部调 `resolved_range()`，
	# 那是"预制范围 + 显式覆盖"的唯一合并点）
	var footprint := explosion_footprint(spec, center_point, cell_center)
	var shape: StringName = footprint["shape"]
	var rect: Rect2 = footprint["rect"]
	var origin: Vector2 = footprint["center"]
	var radius_px := float(footprint["radius_px"])
	var row_scope: StringName = footprint["row_scope"]
	# 击退条目先统一校验一次（不是 Vector2 的直接警告并跳过，见函数说明）
	var knockbacks := explosion_knockbacks(spec.get("knockbacks", []))

	var candidates: Array = []
	for enemy in enemies:
		if exclude.has(enemy):
			continue
		candidates.append(enemy)
	# 缺省用"碰撞箱重叠"：地雷 / 生菜这类范围效果的直觉语义（见 `overlaps_creature()`）
	var by_overlap: bool = bool(spec.get("contact_by_overlap", true))
	var targets := select_targets(shape, rect, origin, radius_px, candidates, by_overlap)
	# 行波及：same / adjacent / any（业主第 18 轮要求地雷与生菜 same；
	# 第 47 轮樱桃炸弹 adjacent；缺省 any = 第 17 轮的直觉）
	targets = filter_row_scope(targets, origin, row_scope)

	var details: Array = []
	for target in targets:
		var dealt := 0
		if damage > 0:
			# 伤害走目标自己的 `take_damage()`（抗性 / 易伤 / 免疫在那边结算）。
			# ⚠ 第 34 轮起带上**伤害来源**：爆炸是"范围效应"，
			#   而"不是防护全身的防具在范围效应里不保护本体"这条规则
			#   由 `Zombie.take_damage()` 按来源种类分派（见 `core/damage.gd`）。
			dealt = target.take_damage(damage, damage_type, penetration,
				Damage.area_source())
		# 状态：目标是"生物"就必须有 `apply_condition`（见术语规范里"生物"的定义）
		if not conditions.is_empty() and target.has_method("apply_condition"):
			for entry in conditions:
				target.apply_condition(
					entry.get("condition", &""), int(entry.get("duration_cs", 0)))
		# 击退：**伤害/状态之后**（见本函数的"结算顺序"）。
		# 没有 `apply_knockback` 的目标（植物等）由 `Knockback.apply()` 静默跳过。
		var knockbacks_applied := 0
		for entry in knockbacks:
			if Knockback.apply(target, entry["direction"],
					float(entry["distance_px"]), int(entry["duration_cs"])):
				knockbacks_applied += 1
		details.append({
			"target": target,
			"damage": dealt,
			"knockbacks": knockbacks_applied,
		})

	# 第 41 轮：记一笔"这场爆炸覆盖了哪儿"，供世界坐标里的调试叠层画半秒
	# （见本文件"调试：最近发生的爆炸"那一节）
	_record_explosion(shape, rect, origin, radius_px, damage, damage_type)

	return {
		"hit": targets.size(),
		"targets": targets,
		"details": details,
		"rect": rect,
		"center": origin,
		"shape": shape,
		"row_scope": row_scope,
		"range_id": StringName(footprint["range_id"]),
	}


## 结算**一次命中时的效应列表**（子弹用）。
##
## `effects` 是数据里的 `Array[Dictionary]`，每项至少要有 `type`（见下面的常量）。
## 目前支持一种：
##   - `{"type": "explosion", ...}`：命中点炸开一场爆炸（参数与 `resolve_explosion` 相同）；
## `direct_conditions` 是"直接给**被命中者**的状态"（冰豌豆的 6 秒寒冷走这条），
## 它与爆炸分开，因为"命中一个目标"和"范围内所有敌人"是两件事。
## 每项来自 `BulletData.condition_effects()`：`{condition, duration_cs,
## skip_if_armor_absorbed}`（第 43 轮的开关见那里的说明）。
##
## `source`（第 34 轮新增）是这次命中的**伤害来源**（见 `core/damage.gd`）：
## 子弹传"平射 / 投掷 + 攻击者相对被打者的方向"，于是防具的前 / 后判定才有依据。
## 留空（null）= 来源不明 -> 防具一律参与承伤（第 17~33 轮的行为）。
##
## `travel_direction`（**第 47 轮新增，可选**）是**这次命中时子弹的飞行方向**。
## 爆炸 spec 的 `knockbacks` 里方向可以写 `&"travel"`（竹笋火箭弹："沿飞行的方向
## 匀速击退"），那是个占位记号 —— 真正的方向只有子弹自己知道，因此由它作为参数传进来，
## 本函数在结算前把记号解析成 Vector2（见 `resolve_travel_knockbacks()`）。
## 缺省零向量 = "不知道飞行方向"：那时 `&"travel"` 会 push_warning 并跳过，
## 绝不会退化成某个猜出来的方向。
##
## ⚠ 由本函数引出的**爆炸**一律是范围效应，因此它们不看 `source`
##   （`resolve_explosion()` 自己传 `area_source()`）。
##
## 返回结果数组（每项是上面两种结算各自的结果字典），供调试与自测。
static func resolve_hit_effects(hit_target, hit_point: Vector2, direct_damages: Array,
		direct_conditions: Array, effects: Array, enemies: Array,
		source = null, travel_direction: Vector2 = Vector2.ZERO) -> Array:
	var results: Array = []

	# 1) 直接伤害（子弹自带的伤害）：**只作用于被命中的那一个目标**
	for entry in direct_damages:
		var amount := int(entry.get("amount", 0))
		if amount <= 0 or hit_target == null:
			continue
		var dealt: int = hit_target.take_damage(
			amount, entry.get("damage_type", &""),
			int(entry.get("resistance_penetration", 0)), source)
		results.append({"kind": "damage", "target": hit_target, "damage": dealt})

	# 2) 直接状态：同样只作用于被命中的那一个目标
	#
	# 第 43 轮：每条状态效应可以带 `skip_if_armor_absorbed`（冰豌豆就是）。
	# 判据问**被打者自己**：`hit_absorbed_by_independent_armor()` 为 true 表示
	# 刚才那一击被它身上某件**独立防具**（例如铁栅栏 / 铁桶）完全吸收、
	# 本体一点伤害都没吃到 —— 那时"命中"这件事对本体的状态系统不算数。
	# 植物没有这个方法（`has_method` 探测），因此它们照旧按老规则上状态。
	for entry in direct_conditions:
		if hit_target == null or not hit_target.has_method("apply_condition"):
			continue
		if bool(entry.get("skip_if_armor_absorbed", false)) \
				and hit_target.has_method("hit_absorbed_by_independent_armor") \
				and hit_target.hit_absorbed_by_independent_armor():
			results.append({
				"kind": "condition_skipped", "target": hit_target,
				"condition": entry.get("condition", &""),
			})
			continue
		var condition: StringName = entry.get("condition", &"")
		var duration := int(entry.get("duration_cs", 0))
		var left: int = hit_target.apply_condition(condition, duration)
		results.append({
			"kind": "condition", "target": hit_target,
			"condition": condition, "duration_cs": duration, "remaining_cs": left,
		})

	# 3) 其它效应（目前只有爆炸）
	for effect in effects:
		var effect_type: String = str(effect.get("type", ""))
		if effect_type != "explosion":
			push_warning("未知的效应类型：%s（已忽略）" % effect_type)
			continue
		var spec: Dictionary = effect.duplicate()
		# 第 47 轮：`&"travel"` 只能在这里解析（爆炸自己不知道子弹往哪飞），
		# 因此**必须在 duplicate 之后、resolve_explosion 之前**把方向换成 Vector2。
		# 不改原数据：`effect.duplicate()` 是浅复制，`knockbacks` 数组会被整段替换。
		if spec.has("knockbacks"):
			spec["knockbacks"] = resolve_travel_knockbacks(
				spec.get("knockbacks", []), travel_direction)
		# 命中点的位置补进去：数据里不必写坐标，坐标来自"打在哪"
		if not spec.has("center_point"):
			spec["center_point"] = hit_point
		if not spec.has("cell_center"):
			spec["cell_center"] = hit_point
		if not spec.has("enemies"):
			spec["enemies"] = enemies
		if not spec.has("exclude"):
			spec["exclude"] = []
		var result := resolve_explosion(spec)
		result["kind"] = "explosion"
		results.append(result)

	return results


# ---------------------------------------------------------------------------
# 「直接命中」（第 56 轮新增；黄油毛茛的反击与它的叶绿素效果共用）
# ---------------------------------------------------------------------------
##
## **"向某只生物脸上糊一块黄油"这类效果的唯一入口**。
##
## ## 它是什么
##   把一颗子弹的**伤害 / 命中状态 / 命中效应**一次性结算到**某一只**目标身上，
##   **中间不生成任何飞行的子弹**。因此它与普通命中唯一的区别是：
##   ① 目标由调用方直接给出（不是"飞过去撞上谁"）；
##   ② 命中点就是目标自己的位置。
##
## ## 为什么值得抽出来（PROJECT_RULES："同一件事只允许有一个实现"）
##   第 49 轮黄油毛茛的**被啃反击**、第 56 轮黄油毛茛**叶绿素时间里的范围糊脸**
##   是同一件事的两处用法（业主对后者原话：*"如同黄油毛茛被啃食时的反击一样"*），
##   两处都要把"子弹数据的三张表 + `Damage.direct_source()`"这套参数原样传给
##   `resolve_hit_effects()`。抄一遍就会漂移 —— 例如将来给 `butter.tres`
##   加一条命中效应时，其中一处漏掉。
##
## `source` 留空（null）时用**直击本体**（`Damage.direct_source()`，
## 绕过所有不是防护全身的防具），那正是"糊脸"的语义；
## 需要别的来源种类时显式传。
static func resolve_direct_hit(hit_target, bullet, source = null) -> Array:
	if hit_target == null or bullet == null:
		return []
	var damage_source = source if source != null else Damage.direct_source()
	return resolve_hit_effects(
		hit_target, hit_target.position,
		bullet.normalized_damages(),
		bullet.condition_effects(),
		bullet.explosion_effects(),
		[hit_target],
		damage_source)


# ---------------------------------------------------------------------------
# 显示
# ---------------------------------------------------------------------------

## 把一场"范围效果"的形状参数说成一句话（调试读数 / 数据 design_note 用）
static func describe_shape(shape, width_px: float, height_px: float,
		radius_px: float) -> String:
	var normalized := normalize_shape(shape)
	if normalized == SHAPE_CIRCLE:
		return "circle r=%.0fpx" % radius_px
	if normalized == SHAPE_SCREEN:
		return "screen %.0fx%.0fpx（整个虚拟画布）" % [
			float(GameConstants.canvas_size().x), float(GameConstants.canvas_size().y)]
	return "rect %.0fx%.0fpx" % [width_px, height_px]


## 状态列表说成一句话
static func describe_conditions(conditions: Array) -> String:
	if conditions.is_empty():
		return "none"
	var parts := PackedStringArray()
	for entry in conditions:
		parts.append("%s %s" % [
			str(entry.get("condition", &"")),
			TimeFormat.format_seconds(int(entry.get("duration_cs", 0)))])
	return ", ".join(parts)
