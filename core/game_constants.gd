extends RefCounted

## 全局常量：网格、虚拟画布、画面布局。
##
## 本文件只放"不随游戏进程变化"的数值。运行时状态（阳光、波次等）不放这里。
##
## 坐标约定：
##   所有玩法代码统一使用"虚拟像素"坐标，即虚拟画布内的坐标。
##   Camera2D 对准"庭院中心"（YARD_CENTER），因此无论放大倍数如何，
##   庭院始终位于画面正中。
##
## 参考文档：docs/GAME_DESIGN_DETAILED.md（1.1 ~ 1.5 节）
##
## 实现约定：本文件不使用 class_name。其他脚本一律通过
##   const GameConstants = preload("res://core/game_constants.gd")
## 引用它，以免依赖 .godot 全局类缓存（缓存为空时 class_name 可能尚未注册）。


# ---------------------------------------------------------------------------
# 单元格
# ---------------------------------------------------------------------------

## 单个格子的边长（虚拟像素）。已确认值。
const CELL_SIZE := 32


# ---------------------------------------------------------------------------
# 首批草坪网格
# ---------------------------------------------------------------------------
# 已确认：首批草坪为 5 横行 x 9 竖列，将来最多 6 横行。
# 注意：这两个值只是"默认关卡"的尺寸。GridManager 接受行列数作为构造参数，
# 不允许把 5 / 9 写死进玩法逻辑。

const LAWN_ROWS_DEFAULT := 5
const LAWN_COLS_DEFAULT := 9


# ---------------------------------------------------------------------------
# 虚拟画布与缩放（调试用预设）
# ---------------------------------------------------------------------------
# 实测结论（Godot 4.7，viewport + expand + integer）：
#   放大倍数     = floor(窗口尺寸 / 基准分辨率)
#   可见虚拟范围 = 窗口比例 x 基准分辨率，会随窗口"变大"
#   可见范围多出来的部分由底层背景图补满；黑边无法用背景图覆盖。
#
# 放大倍数与窗口尺寸强相关，因此游戏内切换倍率时由
# ui/debug_overlay.gd 的 _set_zoom_target() 按当前窗口反推基准分辨率，
# 而不是写死几组预设（写死的值在别的机器上可能掉档）。

## 基准分辨率的**预设**（第 14 轮新增）。
##
## 为什么要有这个：Project Owner 想把基准从 448x242 换成 480x270
## （好让竖排植物卡做到 48x28），但要**能方便地切回去对比**，
## 所以分辨率做成"可切换的预设"，而不是写死在代码里。
##
## 约定：
##   - 第一项 = 默认值，与 `project.godot` 里的设置一致；
##   - 下标顺序就是调试键 `F5` 的循环顺序；
##   - 切换只改"基准画布"，`project.godot` 里的值也会被一起改掉
##     （见 ui/debug_overlay.gd 的 `_apply_canvas_preset()`）。
const RESOLUTION_PRESETS: Array[Vector2i] = [
	Vector2i(480, 270),
	Vector2i(448, 242),
]

## 放大倍数判定允许的**溢出量**（物理像素，每边）。
##
## 含义（第 14 轮 Project Owner 要求）：如果某个界面在 X 倍放大后只比屏幕
## 大出这么一点点，就**仍然算作放得下**、允许用 X 倍，而不是退一档。
## 取 4 像素的理由：一个整数倍的画面在边界上差 1~2 像素是常见的舍入/边框
## 现象，4 像素足以覆盖这类情况，又小到肉眼几乎注意不到。
##
## 注意（引擎限制，16.13 有说明）：Godot 的整数缩放模式永远会把**基准画布**
## 缩到"装得下"的整数倍，所以真正会溢出的是**庭院**（以及贴边的 UI），
## 而不是基准画布本身。
const ZOOM_FIT_TOLERANCE_PX := 4


## 当前基准画布尺寸（虚拟像素）。
## **运行期可变**（调试键 F5 切换预设），因此不要把它当成编译期常量用。
static func canvas_size() -> Vector2i:
	return Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))


# ---------------------------------------------------------------------------
# 画面布局（虚拟像素）
# ---------------------------------------------------------------------------
# 横向分区（从左到右）：
#   房屋（会超出画面左边，即"出血"） -> 小推车通道 -> 草坪 -> 迷雾 / 出怪区
#
# 已确认要求：
#   - 草坪位置固定，不随 GUI 内边界移动；
#   - 小推车必须始终可见（第 14 轮业主给出的解法：改小推车的摆放位置 /
#     视觉面积 / 碰撞箱，让它在被卡槽挡住一半时也能露出一点）；
#   - 左侧植物卡槽是**覆盖在房屋区域上的 UI**，不占布局预算；
#   - 右侧另一组 UI（迷雾、倍速与暂停、铲子、叶绿素、奇兵植物等）尚未实现。
#
# 布局方式：先定"庭院矩形"（黄框，= 整个庭院的范围），再由它反推草坪位置。
# 这样摄像机对准庭院矩形的中心后，整个庭院必然居中。

## 房屋的可见宽度（庭院最左侧那一条）。
## 房屋本身更宽，画到庭院左边之外的部分是"出血"，不参与布局预算。
const HOUSE_VISIBLE_WIDTH := CELL_SIZE
## 小推车通道宽度（1 格）
const MOWER_LANE_WIDTH := CELL_SIZE
## 草坪右侧的迷雾 / 出怪区域宽度
const FOG_WIDTH := 64
## 草坪上方的预留高度（横排卡槽 / 顶部 HUD 用）
const YARD_TOP_AREA := 32

## 庭院（黄框）在草坪四周的额外空间
const YARD_LEFT_EXTRA := HOUSE_VISIBLE_WIDTH + MOWER_LANE_WIDTH
const YARD_RIGHT_EXTRA := FOG_WIDTH
const YARD_TOP_EXTRA := YARD_TOP_AREA
const YARD_BOTTOM_EXTRA := 0

## 庭院（黄框）尺寸：由**默认关卡的草坪尺寸** + 四周额外空间派生。
## 只用于阅读与默认推算；运行时的实际庭院矩形一律走 `yard_rect_for()`。
const YARD_SIZE := Vector2(
	LAWN_COLS_DEFAULT * CELL_SIZE + YARD_LEFT_EXTRA + YARD_RIGHT_EXTRA,
	LAWN_ROWS_DEFAULT * CELL_SIZE + YARD_TOP_EXTRA + YARD_BOTTOM_EXTRA)


## 庭院锚点（= 画布中心）。
##
## 第 14 轮改动：以前是写死的 `YARD_CENTER = (224,160)`（对应 448x242 的画布），
## 现在由**运行时的画布尺寸**算出来，这样切换基准分辨率时庭院会自动重新居中。
## 注意它的作用只是"庭院落在虚拟画布的哪个位置"：摄像机对准庭院矩形的中心，
## 因此无论取什么值，庭院在屏幕上都居中（见 16.9 的不变量）。
static func yard_center_for(canvas: Vector2) -> Vector2:
	return canvas * 0.5


## 当前画布尺寸下的庭院锚点
static func current_yard_center() -> Vector2:
	return yard_center_for(Vector2(canvas_size()))


## 由**实际关卡**的草坪行列数与庭院锚点反推草坪左上角。
##
## 关键：必须把整块庭院尺寸算进去（含顶部预留区）——
## 旧版写法漏掉顶部预留区，导致黄框中心比摄像机中心高 16 虚拟像素（第 8 轮的 bug）。
## 注意参数是**尺寸**（行数、列数），不是地格坐标。
static func lawn_origin_for(rows: int, cols: int, yard_center: Vector2) -> Vector2:
	var yard_size := Vector2(
		cols * CELL_SIZE + YARD_LEFT_EXTRA + YARD_RIGHT_EXTRA,
		rows * CELL_SIZE + YARD_TOP_EXTRA + YARD_BOTTOM_EXTRA)
	return Vector2(
		yard_center.x - yard_size.x * 0.5 + YARD_LEFT_EXTRA,
		yard_center.y - yard_size.y * 0.5 + YARD_TOP_EXTRA)


## 按当前画布尺寸反推草坪左上角（最常用的调用形式）
static func lawn_origin_for_current_canvas(rows: int, cols: int) -> Vector2:
	return lawn_origin_for(rows, cols, current_yard_center())


## 由草坪矩形推导庭院外框（黄框）矩形。
##
## 这里是"庭院范围"的**唯一**定义：
##   - ui/debug_paint.gd 用它画黄框；
##   - gameplay/battle/battle.gd 用它给摄像机定位；
## 两者共用同一个函数，因此"画出来的框"与"居中的基准"不可能再对不上。
##
## 之所以传入草坪矩形而不是用常量：将来关卡换用 6 行草坪时，
## 庭院会自动跟着长大，摄像机也会自动跟着重新居中。
static func yard_rect_for(lawn: Rect2) -> Rect2:
	return Rect2(
		lawn.position.x - YARD_LEFT_EXTRA,
		lawn.position.y - YARD_TOP_EXTRA,
		lawn.size.x + YARD_LEFT_EXTRA + YARD_RIGHT_EXTRA,
		lawn.size.y + YARD_TOP_EXTRA + YARD_BOTTOM_EXTRA)


# ---------------------------------------------------------------------------
# 玩法默认值（与画面无关）
# ---------------------------------------------------------------------------
# 与画面布局无关的全局默认值放这里；关卡/实体自己也能覆写（见各数据类）。

## 玩家**初始**拥有的植物卡槽数量（第 13 轮确认：5 个）。
## 注意：这只是**初始值**——升级道具（10.1 的"额外植物卡槽"）会让它变大，
## 因此任何代码都不得把它当成"上限"来硬编码；卡槽数量上限本身仍是
## 未定事项（14.4 第 29 项）。
const CARD_SLOTS_DEFAULT := 5

## **奇兵植物卡槽的初始数量**（第 42 轮业主给定："玩家初始有 5 个 ordinary seed slot
## （常规植物卡卡槽）和 3 个 special seed slot（奇兵植物卡卡槽）"）。
##
## ⚠ 与 `CARD_SLOTS_DEFAULT` 同一个口径：这是**初始值**，升级后可变大，
##   任何代码都不得把它当上限硬编码（上限仍是 14.4 第 29 项）。
const SPECIAL_CARD_SLOTS_DEFAULT := 3

## **僵尸移动速度的缺省值**（虚拟像素 / 厘秒）。
##
## ⚠ **第 29 轮统一口径**：业主给的数值是 **0.066667**（约 6.7 秒走一格、
##   约 60 秒走完 9 格）。此前 `ZombieData` 的字段缺省值与 `docs` 的字段表
##   曾出现 0.066667 / 0.068 两个值（业主第 29 轮要求"把所有地方都对齐成 0.066667"），
##   现在**唯一出处在这里**：`ZombieData` 的缺省值引用它，旗帜僵尸等
##   "只改速度、其余全用缺省"的数据也因此自动一致。
const ZOMBIE_MOVE_SPEED_DEFAULT := 0.066667


# ---------------------------------------------------------------------------
# 画面层级（z_index）
# ---------------------------------------------------------------------------
# 预留：正式美术资源接入后按此顺序叠放，避免各处随意指定。
# 注意：UI 走 ui/ui_layer.gd 的 CanvasLayer，与这里的 z_index 无关。

const Z_BACKGROUND := -100
const Z_FOG := -50
const Z_LAWN := 0
## 网格占用标记：必须高于调试分区绘制(Z=5)，否则会被分区与调试文字压住
const Z_DEBUG_GRID := 6
const Z_MOWER := 10
## 植物层。**同一格里有多株植物时，各自的 `z_index` 是相对这里的偏移**（0 ~ 15）：
## 由 `core/plant_layers.gd` 的 `display_rank()` 按"先被啃的在上、同层后种的在上"给出
## （第 30 轮），因此两株植物之间最多 +15 -> 植物最高只到 35，仍然**低于僵尸(40)**。
const Z_PLANT := 20
## 子弹层：**必须高于植物与僵尸**（第 28 轮业主的要求）。
##
## ⚠ 第 16~27 轮这里是 30（在植物 20 之上、僵尸 40 之下），理由是"子弹打在僵尸身上时
##   被僵尸挡住，观感更自然"。业主第 28 轮明确要求改掉：
##   *"我注意到有时候子弹会被植物或僵尸遮挡。子弹应当尽可能显示在植物、僵尸等的上层，
##   而不是下层。"* 于是取 45：高于僵尸(40)、低于前景(50)与生物之上的 UI（伤害数字 70）。
const Z_PROJECTILE := 45
const Z_ZOMBIE := 40
const Z_FOREGROUND := 50


# ---------------------------------------------------------------------------
# 调试
# ---------------------------------------------------------------------------

## F1 循环：完整 -> 仅布局 -> 关闭
const DEBUG_MODE_FULL := 0
const DEBUG_MODE_LAYOUT_ONLY := 1
const DEBUG_MODE_OFF := 2
const DEBUG_MODE_COUNT := 3