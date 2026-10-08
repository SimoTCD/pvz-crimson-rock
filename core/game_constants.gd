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


# ---------------------------------------------------------------------------
# 画面布局（虚拟像素）
# ---------------------------------------------------------------------------
# 横向分区（从左到右）：
#   房屋（会超出画面左边，即"出血"） -> 小推车通道 -> 草坪 -> 迷雾 / 出怪区
#
# 已确认要求：
#   - 草坪位置固定，不随 GUI 内边界移动；
#   - 小推车必须始终可见（因此它紧贴草坪左侧，不与左侧 UI 卡片重叠）；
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

## 庭院（黄框）尺寸：由草坪尺寸 + 四周额外空间派生
const YARD_SIZE := Vector2(
	LAWN_COLS_DEFAULT * CELL_SIZE + YARD_LEFT_EXTRA + YARD_RIGHT_EXTRA,
	LAWN_ROWS_DEFAULT * CELL_SIZE + YARD_TOP_EXTRA + YARD_BOTTOM_EXTRA)

## 庭院中心（虚拟像素）。默认关卡下 Camera2D 对准这里，因此庭院必然居中。
## 取 224 = 基准画布宽 448 的一半，横向落在基准画布的中线上。
## 注意：草坪原点是由**庭院尺寸**反推的（见下），所以改动本值只会整体平移庭院，
## 不影响居中效果；它只决定庭院落在虚拟画布的哪个位置。
const YARD_CENTER := Vector2(224.0, 160.0)

## 草坪左上角（默认关卡）= 由庭院中心与庭院尺寸反推。
## 关键：必须把 YARD_SIZE 整块算进去（含顶部预留区）。
## 旧版写法是"庭院中心 - 草坪尺寸的一半"，漏掉了顶部预留区，
## 于是黄框的几何中心比摄像机中心高 16 虚拟像素 —— 3 倍下就是偏上 48 物理像素。
const LAWN_ORIGIN_X := YARD_CENTER.x - YARD_SIZE.x * 0.5 + YARD_LEFT_EXTRA
const LAWN_ORIGIN_Y := YARD_CENTER.y - YARD_SIZE.y * 0.5 + YARD_TOP_EXTRA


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
const Z_PLANT := 20
const Z_PROJECTILE := 30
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