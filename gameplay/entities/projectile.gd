extends Node2D

## 子弹实体（路线图 D4；第 17 轮按业主的模型重做）。
##
## ── 第 17 轮的核心改动：子弹**自己**定义伤害与命中效应 ────────
##   业主原话：
##   > 子弹的伤害可以由子弹本身决定。一颗子弹在被发射时，如果没有被指定伤害，
##   > 那么子弹造成自己原本的伤害（由子弹实例自己去定义）……
##   > 如果有指定，那么覆写。
##
##   落地点：本实体持有一份 `core/data/bullet_data.gd`，
##   伤害、命中状态、命中后做什么全部读它。
##   发射者（植物）只提供 **速度**、**出生位置** 与 **前缘方向**。
##
##   `spec` 字典里可以带 `"damages"` 来**覆写**子弹自带的伤害
##   （业主允许，但原则上不要这么做）。
##
## ── 命中后的顺序（有意如此）─────────────────────────────────
##   1. 先把"被命中的那个目标"的信息交给 `core/effects.gd`；
##   2. 由它先结算伤害、再赋予状态（基础伤害 -> 直接状态 -> 其它效应如爆炸）；
##   3. 最后按 `on_hit` 决定自己是否消失。
##   这样"命中 -> 造成什么"只有一份实现，子弹与爆炸共用。
##
## ── 飞行与命中判定（第 22 轮：加了"飞行方向"与"两个初速度 + 重力"）──
##   两条弹道，由 `spec` 里有没有 `gravity_px_per_cs2` 自动选择：
##
##   **① 平射（没有重力）** —— 默认，行为与第 21 轮**逐字不变**：
##     - 沿**所在行**向右飞（敌人从右边来，植物朝右打）；
##     - 每步按 `speed_px_per_cs` × 厘秒数前进；
##     - 用**扫掠**判定（把目标矩形按自己的半宽向外扩张，再判断本步的 x 位移区间
##       是否与它相交），避免单步位移大于目标宽度时"穿过"敌人而不命中。
##
##   **② 投掷（有重力，第 22 轮新增）** —— 抛物线：
##     - 初速度是**两个方向的向量**（`velocity_px_per_cs`），重力是常量；
##     - 坐标用**闭式解**算（`x = x0 + vx·t`、`y = y0 + vy·t + g·t²/2`），
##       **不逐帧积分** —— 逐帧积分会把每步的小数舍去，几百步之后落点就偏了；
##       闭式解与"物理步 = 1 厘秒"配合，可以让子弹**精确落在落点上**；
##     - ⚠ **第 25 轮起，抛物线的高度是"假想 z 轴"**（见 `_ground_y` 的说明）：
##       画出来的 y 只是 `发射点 y − 高度`，而**命中判定与它无关** ——
##       命中只看"目标在不在同一条**地面线**上"（`ground_line_y()`）。
##       第 22~24 轮是按"子弹当前的 y"判的，于是弧线**真的**从上一行的 y 穿过去，
##       把上一行的僵尸打死了（业主实测报的 bug；一行 32 像素高、弧顶却有 56 像素）。
##     - 子弹的**视觉大小恒定**（`box_size` 是常量，不随高度变化；业主明确要求）。
##     - 到达规定飞行时间（= 落到落点）时自动消失，不需要"地面"实体。
##
##   ⚠ "飞行方向"是**初速度向量**本身（第 22 轮的统一做法）：
##     平射时 `vx = speed`、`vy = 0`（脚本用 `speed_px_per_cs` 这一个标量表达），
##     投掷时两个分量都由 `core/projectile_ballistics.gd` 算出来。
##     于是"斜向 / 向上发射"将来只需要给一个不同的初速度向量，本文件不用再改。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Effects = preload("res://core/effects.gd")
const DamageTypes = preload("res://core/damage_types.gd")
## 伤害来源的清单（第 34 轮）：平射 / 投掷都是"有方向的远程攻击"
const Damage = preload("res://core/damage.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")

## 打中了某个目标（参数：自己、目标）
signal hit(projectile, target)
## 命中的**全部结算结果**（参数：自己、`core/effects.gd` 返回的结果数组）。
## 供调试读数与自测使用——自测要能验证"这一发打出了什么"。
signal resolved(projectile, results: Array)

## 缺省飞行速度（**虚拟像素 / 厘秒**）。约 3 格/秒。
## 由 `PlantData.bullet_speed_px_per_cs` 覆写（0 = 用本值）。
const DEFAULT_SPEED_PX_PER_CS := 0.96
## 弹体尺寸的缺省值（虚拟像素）。由 `BulletData.body_size` 覆写。
const DEFAULT_SIZE := Vector2(6, 6)

## ── 星星自转速度（第 47 轮新增）───────────────────────────────
##
## 业主第 47 轮要求"星星自转"，并且给了一个区间："约 1.2~1.8 度/厘秒"。
##
## 取 **1.5 度/厘秒**（区间中位数）的理由：
##   * 物理步 = 1 厘秒（= 10ms，见 4.8），也就是 **100 步/秒** -> 150°/秒，
##     **转一圈 2.4 秒** —— 肉眼既看得出"它在转"，又不会被当成频闪；
##   * 6×6 的小子弹上，再快（例如 3°/厘秒 = 一圈 1.2 秒）会把五角星的角糊成一团，
##     反而失去"这是颗星星"的辨识度；
##   * 再慢（例如 0.6°/厘秒 = 一圈 6 秒）在飞行的那一两秒里几乎看不出转动，
##     等于白做自转。
##
## ⚠ 它只影响**占位图形的 rotation**，不参与任何命中判定（纯表现）。
const STAR_SPIN_DEG_PER_CS := 1.5
## 命中判定允许的**纵向容差**（虚拟像素，第 22 轮新增）。
##
## 含义：子弹只有落在"这一行"的纵向范围内才算命中——判据是
## `|子弹的 y - 目标的 y| <= row_tolerance_px`。
##
## 为什么需要它：投掷子弹的 y 是**真的在变**的（抛物线），而僵尸的碰撞箱
## （115 高）比一行（32）高得多，所以"只看横向扫掠 + 碰撞箱重叠"会让飞在半空的
## 子弹打到地面的僵尸（115/2 = 57.5 的容差足够跨到邻行去）。
## ⚠ 因此这里**不看碰撞箱高度**，只用一个小容差：取 12（< 半行 16），
##   于是同行僵尸（y 差 0）在容差内，邻行僵尸（y 差 32）不在。
##   平射子弹的 y 从不变化，而目标本来就由管理器按行筛过，因此本字段对它无影响。
const DEFAULT_ROW_TOLERANCE_PX := 12.0

## 平射"飞得多远就再也打不到东西了"的纵向余量（虚拟像素，第 26 轮新增）。
##
## 只用在**纵向**越界判定上（横向沿用第 19 轮的"越过草坪右边缘即销毁"，有意的没变）：
## 斜向子弹会飞出草坪的上下边界，而僵尸的碰撞箱最高 56 像素、行中心一定在草坪内，
## 因此超出一格（32）之后它不可能再与任何目标相交。加这个余量而不是"立刻销毁"，
## 是为了不误杀"贴着上边界那一行、身体还露在草坪外一点"的目标。
const STRAIGHT_CULL_MARGIN_PX := 32.0

## 这一发用的子弹数据（`BulletData`）
var bullet_data: Resource = null
## **本发实际使用的伤害列表**（缺省 = 子弹自带的；被 `spec` 覆写时用覆写的）
var damages: Array[Dictionary] = []
## 命中后要赋予**被命中者**的状态（来自子弹数据）
var on_hit_conditions: Array[Dictionary] = []
## 命中后的其它效应（目前只有爆炸；来自子弹数据）
var on_hit_effects: Array[Dictionary] = []

var speed_px_per_cs: float = DEFAULT_SPEED_PX_PER_CS
var box_size: Vector2 = DEFAULT_SIZE

## ── 占位形状（第 47 轮新增）─────────────────────────────────
## 来自子弹数据的 `shape`（rect / circle / star / bamboo，见
## `core/data/bullet_data.gd` 的 `SHAPE_*`），只交给占位图形决定"画成什么样"。
var shape: StringName = &"rect"
## 占位图形当前的**自转角**（度）。
##
##   * `star`：每步累加 `STAR_SPIN_DEG_PER_CS`（自转）；
##   * `bamboo`：恒等于 `velocity_px_per_cs.angle()`（笋尖朝飞行方向）；
##   * 其它形状：恒为 0（矩形 / 圆转不转看起来一样，因此不动它）。
##
## 它写在**视觉子节点的 `rotation_degrees`** 上（节点自身的 rotation 负责朝向 /
## 自转，见 `gameplay/placeholder_visual.gd` 的形状说明），不旋转子弹实体本身 ——
## 子弹实体的 `position` 是逻辑坐标，少一个会随旋转变化的量更不容易出错。
var _visual_rotation_deg: float = 0.0

## ── 抛物线（第 22 轮；`gravity_px_per_cs2 <= 0` 时全部不使用）──
## 两个方向的**初速度**（px/厘秒）。平射时 `y` 恒为 0，`x` 就是 `speed_px_per_cs`。
var velocity_px_per_cs := Vector2.ZERO
## 重力加速度（px/厘秒²；正数 = 向下）。0 = 平射。
var gravity_px_per_cs2: float = 0.0
## 预计飞行时间（厘秒）。> 0 表示"到点了就落地消失"（投掷用）。
var flight_time_cs: int = 0
## 已经飞了多少厘秒（闭式解的时间参数）
var _elapsed_cs: int = 0
## 发射点（闭式解的起点）
var _origin := Vector2.ZERO
## **地面线**（假想地平面上，这颗子弹所在那一行的 y）。
##
## ── 什么是"假想 z 轴"（第 25 轮新增，业主的设计）────────────────
##   业主原话：*"投手的子弹的抛物线实际上是真的沿着 −y 的方向去运动的，导致投手的子弹
##   会击中上面一行的僵尸。预期为，投手的子弹抛物线虽然「看上去」是在沿着 −y 的方向
##   去运动，且不存在近大远小之类的子弹视觉大小变化，但实际上应当是有一个假想的 z 轴
##   去处理「高度」（虽然这的确是个 2d 游戏）。"*
##
##   于是把"位置"拆成两件事：
##     · **地面位置** `(x, ground_y)` —— 逻辑所在处。投掷子弹的 `ground_y` 是**它要打的那一行**
##       的行中心 y，与它的视觉高度无关。**命中判定只用这一对坐标**（x 扫掠 + 是否在同一条地面线上）。
##     · **高度 z** —— `height_px()`，纯表现。`position.y = _origin.y - z`，
##       所以画面上"看着"是沿 −y 运动，但那是 z 的**投影**，不参与任何判定。
##
##   ⚠ 为什么必须这样（这是业主报的真 bug 的根因）：一行高 32 像素，而弧顶是 56 像素
##     —— 抛物线在屏幕上**真的会从上一行的 y 穿过去**。第 22~24 轮用
##     "子弹的 y 与目标的 y 相差在 `row_tolerance_px` 以内"判命中，于是子弹飞到上一行
##     那一段时就把上一行的僵尸打死了（实测确实如此）。
##     高度一旦只由 z 表达，这个问题在结构上就不存在了。
##
##   ⚠ 也没有"近大远小"：`box_size` 是常量，子弹的**视觉大小永远不变**（业主明确要求）。
var _ground_y: float = NAN
## 纵向上"算作同一行"的容差（见 `DEFAULT_ROW_TOLERANCE_PX`）
var row_tolerance_px: float = DEFAULT_ROW_TOLERANCE_PX
var row: int = -1
## 谁发射的（将来的"伤害归属"、成就统计之类会用到；现在只用于"不要把发射者自己炸到"）
var source = null
## 已经命中过几次（`on_hit = PIERCE` 时可能多于 1）
var hits: int = 0

var _x: float = 0.0
var _pierce_left: int = 1
var _dead: bool = false
var _visual = null


## 在 `add_child()` **之前**调用：把"这一发是什么"一次说清。
##
## `spec` 里可以带（全部可选）：
##   - `damages`：**覆写**子弹自带的伤害（业主允许，但原则上别用）；
##   - `speed_px_per_cs`：飞行速度（0 或缺失 = 用 `DEFAULT_SPEED_PX_PER_CS`）；
##   - `source`：发射者；
##   - `velocity_px_per_cs`（Vector2，第 22 轮）：**两个方向的初速度**。
##     给了它就以它为准（平射的两个分量由调用方自己写清）；
##   - `gravity_px_per_cs2`（float，第 22 轮）：重力。> 0 时走**抛物线**那条路；
##   - `flight_time_cs`（int，第 22 轮）：飞行时间；到点即"落地"销毁；
##   - `row_tolerance_px`（float，第 22 轮）：纵向命中容差；
##   - `ground_y`（float，**第 25 轮**）：这颗子弹的**地面线**（假想地平面上它所在那一行的 y）。
##     投掷必须给（见下面"假想 z 轴"）；平射不给，默认用出生点的 y（= 行中心）。
##
## ⚠ 读取 `Vector2` / `float` 这类来自 Dictionary 的值时**必须显式标类型**
##   （见本工程的一条硬规则：`Dictionary.get()` 返回 Variant，`:=` 会让整行失效）。
func setup(row_index: int, data: Resource, spec: Dictionary) -> void:
	row = row_index
	bullet_data = data
	if bullet_data != null:
		damages = bullet_data.normalized_damages()
		on_hit_conditions = bullet_data.condition_effects()
		on_hit_effects = bullet_data.explosion_effects()
		box_size = bullet_data.body_size
		_pierce_left = maxi(1, bullet_data.pierce_count)
		# 第 47 轮：占位形状也由子弹数据决定（写错时 `resolved_shape()` 退回矩形）
		shape = bullet_data.resolved_shape()
	# 覆写（业主允许："如果有指定，那么覆写"）
	if spec.has("damages"):
		damages = _normalize_overridden_damages(spec["damages"])
	var speed := float(spec.get("speed_px_per_cs", 0.0))
	speed_px_per_cs = speed if speed > 0.0 else DEFAULT_SPEED_PX_PER_CS
	# 初速度向量：调用方给了就用它，否则由"单值速度"推出平射的向量
	var given_velocity: Vector2 = spec.get("velocity_px_per_cs", Vector2.ZERO)
	if given_velocity != Vector2.ZERO:
		velocity_px_per_cs = given_velocity
	else:
		velocity_px_per_cs = Vector2(speed_px_per_cs, 0.0)
	gravity_px_per_cs2 = float(spec.get("gravity_px_per_cs2", 0.0))
	flight_time_cs = int(spec.get("flight_time_cs", 0))
	row_tolerance_px = float(spec.get("row_tolerance_px", DEFAULT_ROW_TOLERANCE_PX))
	_ground_y = float(spec.get("ground_y", NAN))
	source = spec.get("source", null)
	_build_visual()


## 在 `add_child()` **之后**调用：定坐标。
func configure_after_add(x: float, y: float) -> void:
	_x = x
	position = Vector2(x, y)
	# 闭式解的起点就是这里（见 `advance()`）
	_origin = Vector2(x, y)
	_elapsed_cs = 0


## **随草坪一起平移**（第 19 轮）。
##
## 由 `ProjectileManager.reflow_to_layout()` 调用（它监听网格的 `layout_changed`）。
##
## ⚠ 与僵尸同理：子弹的 x 是自己一路飞出来的（`_x += speed * cs`），
##   不重新定位就会**留在旧坐标**上 —— 业主报的现象正是
##   "页面缩放倍率调整时，子弹显示的位置不随页面的缩放而变动到合适的位置"。
##
## ⚠ **第 25 轮修正了第 22 轮在这里的一个误判**。
##   第 22 轮写的是"只平移 `position`，不动物理状态"，理由是"改了 `_origin` 会让下一步
##   再加一遍已经走过的位移"。**那个理由是错的**：坐标是**闭式解**（`坐标 = _origin + v·t + g·t²/2`），
##   把 `_origin` 平移 `delta`，`x(t)` 与 `y(t)` 对**所有** `t` 都只是整体平移 `delta`
##   —— 根本不存在"再加一遍"（那是逐帧积分才会有的问题）。
##   照第 22 轮的写法，投掷子弹会在重排后**留在旧坐标上飞完剩下的路**
##   （画面上与它要打的那一行错开 16~64 像素，而它其实还在打那一行）。
##
##   现在改成**刚性平移**：`_origin`、`_ground_y` 一起挪，再用闭式解把 `_x` 与
##   `position` 重新对齐。于是"画在哪""物理在哪""打哪一行"三者始终一致。
func translate_with_lawn(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	if is_lobbed():
		_origin += delta
		if not is_nan(_ground_y):
			# 地面线是世界坐标，必须跟着草坪走，否则重排后会去打原来那一行
			_ground_y += delta.y
		var t := float(_elapsed_cs)
		var arc := _arc_position(t)
		_x = arc.x
		position = arc
		return
	# 平射：`_x` 就是位置，沿用它原来的做法（第 19 轮的行为，不改）
	_x += delta.x
	position = Vector2(_x, position.y + delta.y)


func x() -> float:
	return _x


func is_alive() -> bool:
	return not _dead


## 碰撞箱（占位图形尺寸也用它）
func box_size_or_default() -> Vector2:
	return box_size


## 这一发是不是抛物线（有重力）。管理器据此决定"传哪些目标进来"。
func is_lobbed() -> bool:
	return gravity_px_per_cs2 > 0.0


func _is_spent() -> bool:
	return _dead or _pierce_left <= 0


# ---------------------------------------------------------------------------
# 推进（由 projectile_manager 每个物理步调用一次，参数是 1 厘秒）
# ---------------------------------------------------------------------------

## 推进 `cs` 厘秒，并检测命中。两条弹道（见文件头）：
##
## `targets` 是管理器筛过的敌人列表 —— **两条弹道都拿"场上全部活敌人"**
## （第 26 轮起）：平射会在屏幕平面上真的斜着飞（星星果向上的子弹要能打到上面几行），
## 投掷按"预期行"筛。两边的筛选都**由子弹自己做**，管理器不再按行预筛。
## 每个目标需要有：`is_alive()` / `position` / `box_size()` / `take_damage()`，
## 可选 `apply_condition()`。
##
## `lawn` 是草坪矩形（世界坐标）：平射飞出它就被销毁（投掷不看它，
## 而是在飞行时间走完时**落地销毁**）。
func advance(cs: int, targets: Array, lawn: Rect2) -> void:
	if cs <= 0 or _is_spent():
		return
	# 占位图形的自转 / 朝向（纯表现；放在移动之前也行，只要每步都跟一次）
	_tick_visual_rotation(cs)
	if is_lobbed():
		_advance_arc(cs, targets)
		return
	_advance_straight(cs, targets, lawn)


## 推进占位图形的自转 / 朝向（第 47 轮新增）。
##
## ⚠ **不参与任何判定**：形状与角度纯粹是"画成什么样"。命中仍然由
##   `_first_hit_on_path()` / `_first_hit_swept()` 用 `box_size` 矩形算。
func _tick_visual_rotation(cs: int) -> void:
	if _visual == null:
		return
	match shape:
		PlaceholderVisual.SHAPE_STAR:
			# 取模避免角度无限增长（飞几百秒后浮点精度会掉，虽然本作不会飞那么久）
			_visual_rotation_deg = fmod(
				_visual_rotation_deg + STAR_SPIN_DEG_PER_CS * float(cs), 360.0)
		PlaceholderVisual.SHAPE_BAMBOO:
			# 竹笋的朝向**就是速度方向**：发射时已经正确（见 `_build_visual()`），
			# 这里每步再跟一次，于是将来"会拐弯 / 反弹的竹笋"也自动朝对
			# （现在速度恒定，等于每步写同一个值）。
			if velocity_px_per_cs != Vector2.ZERO:
				_visual_rotation_deg = rad_to_deg(velocity_px_per_cs.angle())
		_:
			return
	_apply_visual_rotation()


## 把 `_visual_rotation_deg` 写进视觉子节点（节点自身的 rotation 才是朝向的唯一落点）
func _apply_visual_rotation() -> void:
	if _visual == null:
		return
	_visual.rotation_degrees = _visual_rotation_deg


## **占位图形当前的自转角度**（度，第 47 轮）。供调试读数与自测使用
## （自测据此断言"星星真的在转""竹笋真的朝速度方向"）。
func visual_rotation_deg() -> float:
	return _visual_rotation_deg


## **占位图形的形状记号**（第 47 轮，自测用；= 子弹数据的 `shape` 归一后的值）
func visual_shape() -> StringName:
	return shape


## 平射：按**初速度向量**直线前进，然后做**二维**扫掠命中判定（第 26 轮改）。
##
## ── 第 26 轮改了什么（业主的规格）────────────────────────────
##   业主：*"平射永远是水平的发射。也就是说，星星果可以打到任意行的敌人，
##   只要他们在合适的位置。"*
##   第 21~25 轮的平射只会动 `x`（`_x += speed * cs`），而且管理器只把**同一行**的僵尸
##   交给它 —— 于是"向上/向下/斜向"根本没法实现。
##   现在平射沿 `velocity_px_per_cs` 走，命中判定是真正的二维线段扫掠，
##   因此**谁挡在弹道上就打谁**（与在哪一行无关）。
##   横向子弹的 y 不变，所以它的行为与第 25 轮**逐字相同**（只是判定换成了二维写法）。
func _advance_straight(cs: int, targets: Array, lawn: Rect2) -> void:
	var from := Vector2(_x, position.y)
	position = from + velocity_px_per_cs * float(cs)
	_x = position.x

	var victim = _first_hit_on_path(targets, from, position)
	if victim != null:
		_apply_hit(victim, targets)
		return

	if _outside_lawn(lawn):
		_destroy()


## 平射是否已经"飞得不可能再打到任何东西了"。
##
## ⚠ **横向沿用第 19 轮的判据**（子弹完全越过草坪右边缘就销毁），
##   这样"刚生成、还没走进草坪的僵尸"不会被隔着边界打到 —— 那条行为有意的没变。
##   纵向是第 26 轮补的（斜向子弹会飞出上下边界）：**只允许超出一格**，
##   因为僵尸的碰撞箱最高 56 像素、行中心一定在草坪内，超出一格之后不可能再相交。
func _outside_lawn(lawn: Rect2) -> bool:
	var half := box_size * 0.5
	if position.x - half.x > lawn.end.x:
		return true
	if position.x + half.x < lawn.position.x:
		return true
	if position.y + half.y < lawn.position.y - STRAIGHT_CULL_MARGIN_PX:
		return true
	if position.y - half.y > lawn.end.y + STRAIGHT_CULL_MARGIN_PX:
		return true
	return false


## 闭式解：飞到第 `t` 厘秒时**画在哪**（= 地面位置再把 z 投影到 y）。
##
## 这是"假想 z 轴"唯一落地的地方：抛物线本来算的是 `z(t)`（高度），
## 画出来的 y 是 `_origin.y − z(t)`。命中判定**不看**这个 y（见 `_first_hit_swept()`）。
func _arc_position(t: float) -> Vector2:
	return Vector2(
		_origin.x + velocity_px_per_cs.x * t,
		_origin.y + velocity_px_per_cs.y * t + 0.5 * gravity_px_per_cs2 * t * t)


## 投掷：按**闭式解**算这一步的坐标，然后判定命中 / 是否落地。
##
## 闭式解（而不是"每步 v += g 再 x += v"）是这里的关键：
## 物理步是整数厘秒，逐帧积分会把 `v·1` 的小数部分反复舍去，
## 飞上一两百步之后落点就明显偏了；闭式解直接按"已经飞了 t 厘秒"算，
## 因此**一定能精确落在落点上**（这是自测里可以断言的事情）。
##
## 顺序（与 `_advance_straight()` 一致）：先移动，再判定命中。
## 命中也要用**扫掠**（在上一位置与本步位置之间判），否则单步位移大于子弹宽度时
## 会"穿过"敌人。⚠ **纵向不参与判定** —— 只要求目标在**同一条地面线**上
## （`ground_line_y()`），否则抛物线飞过上一行那一段时会把上一行的僵尸打死（真 bug）。
func _advance_arc(cs: int, targets: Array) -> void:
	_elapsed_cs += cs
	var x_from := _x
	var arc := _arc_position(float(_elapsed_cs))
	_x = arc.x
	position = arc

	var victim = _first_hit_swept(targets, x_from)
	if victim != null:
		_apply_hit(victim, targets)
		return

	# 飞行时间走完 = 落到落点（原版："高度 > 80 时拍地"；这里用"时间到"等价表达）
	if flight_time_cs > 0 and _elapsed_cs >= flight_time_cs:
		_destroy()


func describe() -> String:
	var text := "row=%d x=%.1f bullet=%s shape=%s rot=%.1f pierce=%d hits=%d" % [
		row, _x, str(bullet_data.id) if bullet_data != null else "?",
		str(shape), _visual_rotation_deg, _pierce_left, hits]
	if is_lobbed():
		text += " z=%.1f vy=%.3f g=%.5f t=%d/%d ground_y=%.1f" % [
			height_px(), velocity_px_per_cs.y, gravity_px_per_cs2,
			_elapsed_cs, flight_time_cs, ground_line_y()]
	return text


## 抛物线当前的**弧高**（相对发射点向上多少像素；非投掷返回 0）。
## 供调试读数与自测使用（自测要能断言"弧线真的起来了"）。
## **假想 z 轴上的高度**（相对发射点，正数 = 向上；非投掷返回 0）。
##
## 这就是"抛物线看起来在往 −y 走"的那个量：画出来的 `position.y = 发射点的 y − height_px()`。
## ⚠ 它**不参与命中判定**（命中只看地面线，见 `_ground_y`）。
## 供调试读数、自测，以及将来的"空中单位 / 飞过矮个子敌人"这类机制使用。
func height_px() -> float:
	if not is_lobbed():
		return 0.0
	return _origin.y - position.y


## 这颗子弹的**地面线**（假想地平面上它所在那一行的 y）。
##
## 投掷由发射者显式给出（`spec.ground_y` = 它要打的那一行的行中心）；
## 平射没给，就用出生点的 y —— 平射的出生点就在行中心上，两者本来就相等。
##
## 命中判定的"是不是同一行"用的**只有它**，与子弹当前画在哪个 y 无关。
func ground_line_y() -> float:
	if not is_nan(_ground_y):
		return _ground_y
	return _origin.y


## 距离落地还剩多少厘秒（非投掷返回 0）
func flight_remaining_cs() -> int:
	return maxi(0, flight_time_cs - _elapsed_cs)


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 把"覆写用的伤害列表"规范化成内部格式（与 `BulletData.normalized_damages()` 同构）。
func _normalize_overridden_damages(entries) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in entries:
		if entry is Dictionary:
			result.append({
				"amount": int(entry.get("amount", 0)),
				"damage_type": entry.get("damage_type", &""),
				"resistance_penetration": int(entry.get("resistance_penetration", 0)),
			})
	return result


func _rect() -> Rect2:
	return Rect2(Vector2(_x - box_size.x * 0.5, position.y - box_size.y * 0.5), box_size)


func _target_rect(target) -> Rect2:
	var size: Vector2 = target.box_size()
	return Rect2(target.position - size * 0.5, size)


## 找出本步**扫掠**过程中相交的敌人里**最靠左**的那个（最深入草坪、最接近发射者）。
##
## 只用于**投掷**（平射走 `_first_hit_on_path()`）。判据两条：
##   **横向**：本步的位移区间（`x_from` -> `_x`）与目标的 x 范围相交，把目标按自己的
##     半宽向外扩张，避免单步位移大于目标宽度时"穿过"敌人。
##   **纵向**：目标必须落在**同一条地面线**上（`_on_ground_line()`）——
##     ⚠ 判的是"目标在不在我方那一行（预期行）"，**不是**"子弹现在画在哪个 y"。
##     后者是第 22~24 轮的写法，会让子弹在抛物线飞到上一行那一段时打死上一行的僵尸
##     （一行只有 32 像素高，而弧顶有 56 像素 —— 抛物线**真的**会从上一行的 y 穿过去）。
func _first_hit_swept(targets: Array, x_from: float):
	var best = null
	var best_x := INF
	var travel_min: float = minf(x_from, _x)
	var travel_max: float = maxf(x_from, _x)
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not target.is_alive():
			continue
		if not _on_ground_line(target):
			continue
		if _swept_overlaps(target, travel_min, travel_max):
			var tx: float = target.position.x
			if tx < best_x:
				best_x = tx
				best = target
	return best


## 找出本步**二维线段**（`from` -> `to`）上**最先**相交的敌人。**只用于平射。**
##
## 第 26 轮新增，取代第 21~25 轮那条"只判横向"的写法。原来那样写是因为
## "子弹与目标都在同一行、都只做水平移动"—— 而第 26 轮起平射会斜着飞，
## 那个前提不再成立。
##
## 取**最早相交**（而不是"最靠左"）才是"谁挡在弹道上"的正确含义：
## 向右飞时最早相交的就是最靠左的那只（与旧行为一致），向左飞时则是最近的那只。
func _first_hit_on_path(targets: Array, from: Vector2, to: Vector2):
	var best = null
	var best_t := INF
	var delta := to - from
	var half := box_size * 0.5
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not target.is_alive():
			continue
		# 第 43 轮：**跳跃中的滑板小鬼无视所有平射子弹**（业主规格）。
		# 用 `has_method` 探测，于是植物 / 小推车等没有这个方法的对象
		# 与第 16~42 轮逐字一致。
		# ⚠ 只有平射走这条路：投掷（`_first_hit_swept()`）**故意不判**
		#   （业主的规格是"平射子弹"，而投掷本来就是用来对付跳跃的）。
		if target.has_method("is_airborne") and target.is_airborne():
			continue
		# 把目标按**自己的半宽/半高**向外扩张 = "子弹是一个有体积的盒子"，
		# 这样"子弹擦着边飞过去"也算命中（与第 21 轮的横向扩张同一个思路，只是补上了纵向）
		var padded := _target_rect(target).grow_individual(half.x, half.y, half.x, half.y)
		var params := _segment_rect_params(from, delta, padded)
		if params.x <= params.y and params.x < best_t:
			best_t = params.x
			best = target
	return best


## 线段是否与矩形相交（**公开**，第 26 轮新增）。
##
## 给 `gameplay/plant_behaviors/projectile_attack.gd` 的"这一发打出去会不会碰到东西"
## 复用**同一套几何** —— 这样"判定说能打到"与"子弹真的打到"永远是同一个数学，
## 不会出现两处规则打架（第 26 轮之前正是两套：侦测按"行 + 左右"，命中按"横向扫掠"）。
static func segment_reaches_rect(from: Vector2, delta: Vector2, rect: Rect2) -> bool:
	var params := _segment_rect_params(from, delta, rect)
	return params.x <= params.y


## 线段与矩形求交（Liang–Barsky 的 slab 法）：返回 `(进入参数, 离开参数)`。
##
## 参数是 0 ~ 1 的比值（相对 `delta`），因此调用方可以直接比较"谁先被碰到"。
## **`x > y` 表示不相交**（用一个不可能的区间表示"没碰到"，省掉一个布尔返回值）。
## `delta` 为零向量时退化成"点是否在矩形内"（静止的子弹照样能命中）。
static func _segment_rect_params(origin: Vector2, delta: Vector2, rect: Rect2) -> Vector2:
	var span := Vector2(0.0, 1.0)
	span = _slab(origin.x, delta.x, rect.position.x, rect.end.x, span)
	if span.x > span.y:
		return span
	return _slab(origin.y, delta.y, rect.position.y, rect.end.y, span)


## 把一条线段在一个轴上的区间与 `[lo, hi]` 求交，返回更新后的 `(进入, 离开)`。
static func _slab(o: float, d: float, lo: float, hi: float, span: Vector2) -> Vector2:
	if is_zero_approx(d):
		# 与该轴平行：只要原点落在带内就"整个区间都在里面"，否则完全不相交
		if o < lo or o > hi:
			return Vector2(1.0, 0.0)
		return span
	var t_lo := (lo - o) / d
	var t_hi := (hi - o) / d
	if t_lo > t_hi:
		var swap := t_lo
		t_lo = t_hi
		t_hi = swap
	var enter := maxf(span.x, t_lo)
	var exit := minf(span.y, t_hi)
	if enter > exit:
		return Vector2(1.0, 0.0)
	return Vector2(enter, exit)


## 目标是否与子弹在同一条地面线上（容差 `row_tolerance_px`）。
##
## 所有生物都以**行中心**定位（见 `Zombie.configure_after_add`），而投掷的 `ground_y`
## 也是行中心，因此同行 = 相差 0（必然通过）、邻行 = 相差 32（必然不通过，
## 因为容差 12 < 半行 16）。
func _on_ground_line(target) -> bool:
	return absf(target.position.y - ground_line_y()) <= row_tolerance_px


## 本步的 x 位移区间是否与目标相交（把目标在 x 方向向外扩张自己的半宽）。
##
## y 方向**不**在这里判（见 `_first_hit_swept()`）——
## 纵向只判"在不在同一条地面线上"，而那是**固定的**，与这一步走到哪无关。
func _swept_overlaps(target, travel_min: float, travel_max: float) -> bool:
	var target_rect := _target_rect(target)
	var half_width: float = box_size.x * 0.5
	var left: float = target_rect.position.x - half_width
	var right: float = target_rect.position.x + target_rect.size.x + half_width
	return travel_max >= left and travel_min <= right


## 命中一个目标：把结算交给 `core/effects.gd`（伤害 -> 状态 -> 其它效应）。
##
## ⚠ 第 34 轮起把**伤害来源**一起交出去：防具的"前 / 后"要由
##   "攻击从哪一边来"与"僵尸的朝向"共同决定（见 `core/damage.gd` 与
##   `core/data/armor_data.gd` 的 `covers()`）。
func _apply_hit(target, targets: Array) -> void:
	# ── 第 47 轮：把**飞行方向**交给效应结算 ──────────────────────
	#   竹笋火箭弹的爆炸 spec 里击退方向写的是 `&"travel"`（"沿子弹飞行方向"），
	#   它需要由**发射这一发的人**翻译成真实向量（`core/effects.gd` 只认 Vector2）。
	var travel_direction := velocity_px_per_cs.normalized()
	var results := Effects.resolve_hit_effects(
		target, target.position, damages, on_hit_conditions, on_hit_effects, targets,
		attack_source(), travel_direction)
	hits += 1
	hit.emit(self, target)
	resolved.emit(self, results)
	_pierce_left -= 1
	if _should_vanish_on_hit():
		_destroy()


## **这一发子弹的伤害来源**（第 34 轮新增）：种类 = 远程，方向 = **它从哪来**。
##
## 方向取"初速度的反方向"，而不是"发射点相对目标的向量"：
##   · 平射向右飞的豌豆给出方向 `(-1, 0)` —— 对一只**朝左**的僵尸来说，
##     那正是"从它左边发射而来"，于是"防御前方"的防具会挡住它
##     （业主原话："一个朝向左的僵尸……其「防御前方」的防具会防御从这个僵尸的
##     左边发射而来的平射子弹"）；
##   · 星星果向左飞的那一颗给出 `(+1, 0)` —— 它确实是**从僵尸背后**打过来的，
##     于是"防御后方"的防具才该挡住它。
##
## 用"相对位置的向量"会在这两种情形下得出一样的答案，但对"打穿多个目标的穿透弹"
## 会失真（第二个目标已经在发射点另一侧了），因此用品速度方向。
##
## ⚠ 初速度为零（理论上不存在：`speed_px_per_cs` 有正的缺省值）时退化成
##   "没有方向"，那时防具按"来源不明"处理（`Zombie._armor_absorbs()`）。
func attack_source() -> Dictionary:
	var dir := -velocity_px_per_cs
	if dir == Vector2.ZERO:
		dir = _origin - position
	return Damage.directional_source(Damage.SOURCE_RANGED, dir)


## 命中后是否消失。第 17 轮只有 `VANISH` 一种在用的行为
## （`PIERCE` / `EXPLODE` 留给将来：前者靠 `pierce_count` 已经能表达，
##  后者应当写成子弹的一个命中效应而不是新行为）。
func _should_vanish_on_hit() -> bool:
	if bullet_data == null:
		return true
	return bullet_data.on_hit == bullet_data.ON_HIT_VANISH or _pierce_left <= 0


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 子弹不显示名字（12.6 的子弹类别预设 show_text = false）。
	# 第 47 轮：形状来自子弹数据（矩形 / 圆 / 星 / 竹笋），缺省矩形 = 老样子。
	_visual.configure(PlaceholderVisual.CATEGORY_PROJECTILE, "", box_size, shape)
	# 颜色来自**子弹数据**（业主已确认：子弹的外观色与伤害类型的颜色是两件事）
	if bullet_data != null:
		_visual.fill_color = bullet_data.display_color
	add_child(_visual)
	# **发射即正确**（第 47 轮）：竹笋的笋尖朝速度方向，不能等第一步才转过来
	# （否则实机上会看到"先朝右、再突然转向"的一帧）。星星从 0° 起转。
	_visual_rotation_deg = 0.0
	if shape == PlaceholderVisual.SHAPE_BAMBOO and velocity_px_per_cs != Vector2.ZERO:
		_visual_rotation_deg = rad_to_deg(velocity_px_per_cs.angle())
	_apply_visual_rotation()


func _destroy() -> void:
	if _dead:
		return
	_dead = true
	queue_free()
