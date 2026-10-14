extends RefCounted

## **画面缩放（基准画布 + 世界倍率）的唯一实现**（第 33 轮抽出）。
##
## ── 为什么要有这个文件（4.8 的老经验：闸门要放在唯一入口）──────
##   "把画面调成 4 倍"这件事以前只有**调试按键**（`J` / `K` / `L`，以及 `F5` 换基准分辨率）
##   在做，实现在 `ui/debug_overlay.gd::_set_zoom_target()` 里。第 33 轮起它变成
##   **玩家设置**（暂停/主菜单的"画面放大倍数"下拉）—— 如果两边各写一份算法，
##   迟早出现"按键能到 4 倍、设置里选 4 倍却是别的倍数"。因此把算式搬到这里，
##   **调试按键与设置界面都调它**。
##
## ── 本工程的缩放是怎么工作的（先读这段再看代码）─────────────────
##   1. 有一个**基准画布**（`display/window/size/viewport_*`，正常是 480×270）；
##   2. 窗口按**整数倍**放大基准画布（`stretch/scale_mode = integer`）；
##   3. 因此"画面上看到几倍"= `floor(窗口尺寸 / 基准画布)`。
##
##   ⚠ 所以"强制 4 倍"**不是**去改窗口，而是**反推一个基准画布**，
##     让第 3 条算出来正好是 4（见 `base_canvas_for_zoom()`）。
##
## ── 为什么基准宽高要从**窗口**反推，而不是从"当前基准"缩小──────
##   第 14 轮实测（写在 `debug_overlay.gd` 里）：用"当前基准"推会导致连续切换倍率时
##   基准被一级一级放大，最后掉档。因此每次都用**窗口尺寸**重新算。
##
## ⚠ 本文件全是静态函数、不建节点；唯一的副作用在 `apply_base_canvas()` 里
##   （写 ProjectSettings + 下一帧改 viewport 的 `content_scale_size`）。
##
## 实现约定：不使用 class_name，一律通过
##   const DisplayScale = preload("res://core/display_scale.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")

## 基准画布的设计比例（16:9）——宽度由高度推出来，保证不同窗口比例下不出现奇怪的画布
const ASPECT := 16.0 / 9.0
## 换基准分辨率时"提前几个像素"给引擎留余量。
##
## ⚠ 2 像素是有来历的：正好卡在整数边界上时，引擎可能因为浮点误差掉一档
##   （第 14 轮实测）。留 2 像素后"想 4 倍就真的 4 倍"。
const EDGE_SLACK_PX := 2


## **给定目标倍数，反推该用多大的基准画布**（纯函数，自测可直接断言）。
##
## `window` 是窗口的物理像素尺寸；`tolerance` 是允许的溢出量（`GameConstants.ZOOM_FIT_TOLERANCE_PX`）。
##
## 规则：
##   1. 先按"窗口能容下 target_zoom 倍 + 容差"算出最大高度；
##   2. 但不能小到装不下**最大庭院**（6 行草坪 + 顶部预留区）—— 否则草坪会被挤出画面，
##      这种情况下**自动降档**（宁可显示得小一点，也不能把草坪切掉）；
##   3. 宽度按 16:9 推、并取偶数（奇数宽度在整数缩放时会左右不对称）。
static func base_canvas_for_zoom(target_zoom: int, window: Vector2i,
		tolerance := GameConstants.ZOOM_FIT_TOLERANCE_PX) -> Vector2i:
	var zoom := maxi(1, target_zoom)
	var new_height := _canvas_height_for(zoom, window, tolerance)
	# 最大庭院：6 行草坪（将来最多 6 行）+ 顶部预留区
	var yard_min_height := 6 * GameConstants.CELL_SIZE + GameConstants.YARD_TOP_AREA
	if new_height < yard_min_height:
		zoom = maxi(1, int((window.y + 2 * tolerance) / yard_min_height))
		new_height = _canvas_height_for(zoom, window, tolerance)
	if new_height < yard_min_height:
		new_height = yard_min_height
	# 宽度按 16:9 推，并**向下**取偶数：
	#   ⚠ 原来用 `round()`（奇数再 +1 向上），在 720p / 900p 的 3 倍下算出的宽度
	#     会比 `floor(窗口宽/3)` 大 1~2 像素，于是 `min(宽倍率, 高倍率)` 掉到 2 倍
	#     （第 37 轮修：新档位才暴露）。向下取整永远不超过 `floor(窗口宽/zoom)`，
	#     倍率因此与高度那一侧一致。奇数宽在整数缩放下会左右不对称，故取偶。
	var new_width := int(floor(float(new_height) * ASPECT))
	var max_width := int(window.x / zoom)
	if new_width % 2 == 1:
		new_width -= 1
	if max_width % 2 == 1:
		max_width -= 1
	new_width = mini(new_width, max_width)
	return Vector2i(maxi(new_width, 2), new_height)


## 反推出"基准画布高度"，并**保证** `floor(窗口高 / 高度) == zoom`。
##
## ⚠ 第 37 轮修的 bug（新档位 1 / 2 倍才暴露）：原来只写
##   `int((window.y + 2*tol)/zoom) - slack`，而那个式子只有在 `zoom >= 2*tol/slack`
##   （本工程 = 4）时才成立。1~3 倍时它算出的画布**偏高**，整数缩放于是掉一档
##   （1 倍还算成 0 倍被夹回 1、2 倍实际只有 1 倍）。现在再夹一道
##   `floor(window.y/zoom)` 上限 —— 这是"仍能整除出 zoom 倍的最大高度"，因此
##   既保住了"留一点容差"的意图，又让 1~6 倍每一档都**真的是那个倍数**。
static func _canvas_height_for(zoom: int, window: Vector2i,
		tolerance: int) -> int:
	var height := int((window.y + 2 * tolerance) / zoom) - EDGE_SLACK_PX
	var max_height := int(window.y / zoom)
	return mini(height, max_height)


## **把基准画布应用到运行时**（下一帧生效）。
##
## ⚠ 用 `set_deferred("content_scale_size", ...)`：本函数会在按键 / 下拉框的回调里被调到，
##   而那种时刻改视口尺寸会让引擎在"正在用这个尺寸"的地方读到半新半旧的值。
##   deferred 之后，所有依赖尺寸的东西（庭院布局、UI 缩放）都会收到 `size_changed`
##   并在**同一帧末尾**统一重算。
static func apply_base_canvas(viewport_ref, size: Vector2i) -> Vector2i:
	if viewport_ref == null or size.x <= 0 or size.y <= 0:
		return Vector2i.ZERO
	ProjectSettings.set_setting("display/window/size/viewport_width", size.x)
	ProjectSettings.set_setting("display/window/size/viewport_height", size.y)
	viewport_ref.set_deferred("content_scale_size", size)
	return size


## **给定窗口，最多能放大到几倍**（第 37 轮新增，"画面倍数"的合法上限）。
##
## ── 为什么上限是 `floor(窗口高 / 最大庭院高)` ─────────────────
##   基准画布的**高度下限**是"最大庭院"（6 行草坪 + 顶部预留区，见
##   `base_canvas_for_zoom()` 的降档分支）；而画面上实际倍数 = `floor(窗口高 / 基准高)`。
##   基准高不可能小于"最大庭院"，因此倍数也不可能超过
##   `floor(窗口高 / 最大庭院高)`。所以设备能放到的**最大倍数**就是这个值。
##
## ⚠ 与 `base_canvas_for_zoom()` 的降档判据一致（那个函数在放不下时会降到同一档）。
static func max_zoom_for_window(window: Vector2i) -> int:
	if window.y <= 0:
		return 1
	var yard_min_height := 6 * GameConstants.CELL_SIZE + GameConstants.YARD_TOP_AREA
	return maxi(1, int(window.y / yard_min_height))


## **强制按 `target_zoom` 倍显示**：反推基准画布并应用。返回实际使用的基准画布。
##
## `window` 不传时取当前窗口尺寸（正常调用都不传）。
static func apply_world_zoom(viewport_ref, target_zoom: int, window := Vector2i.ZERO) -> Vector2i:
	if viewport_ref == null:
		return Vector2i.ZERO
	var actual_window := window if window != Vector2i.ZERO else DisplayServer.window_get_size()
	var canvas := base_canvas_for_zoom(target_zoom, actual_window)
	return apply_base_canvas(viewport_ref, canvas)


## **当前画面上实际是几倍**（调试读数与自测用）：`floor(窗口 / 基准画布)`。
static func current_zoom(viewport_ref, window := Vector2i.ZERO) -> int:
	var actual_window := window if window != Vector2i.ZERO else DisplayServer.window_get_size()
	var base := GameConstants.canvas_size()
	if base.x <= 0 or base.y <= 0:
		return 0
	var by_width := int(actual_window.x / base.x)
	var by_height := int(actual_window.y / base.y)
	return maxi(1, mini(by_width, by_height))


## 下拉框要显示的文字（0 = 自动）
static func zoom_label(zoom: int) -> String:
	return "自动" if zoom <= 0 else "%d 倍" % zoom
