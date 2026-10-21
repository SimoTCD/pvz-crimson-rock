extends Control

## **波次进度条**（第 60 轮新增）。
##
## ── 业主第 60 轮的规格（原文要点）────────────────────────────
##   * 第一波开始前（即第一个僵尸生成前）**不显示**；第一波开始后显示在
##     **关卡名称与难度下方**、**水平居中**；
##   * 一个**从右走到左填充**的进度条，**初始空 / 暗色**，填充部分**亮绿色**；
##   * 每个**普通波**标记为**不明显的刻痕**（33% 不透明度白色竖线）；
##   * 每个**旗帜波**标记为**红色旗帜**，**大波真正开始**（僵尸真正生成）时
##     旗帜从"**完全位于进度条内部**"升起为"**浮出进度条**"。
##
## ── 几个实现裁定（业主没细说，按上面那句话的字面意思办的）────────
##   ① **什么时候显示**：`wave_started(1, …)` 那一刻（第一波开始）。
##      对普通波来说那正是第一个僵尸生成的那一刻；旗帜波先预警后出怪，
##      规格的括号"即第一个僵尸生成前"按"第一波开始"理解（预警也是这一波的一部分）。
##   ② **填充的是什么**：**已清场的波数 / 总波数**（`wave_cleared` 推进）。
##      于是第一波刚开场时它是**空的、暗的**（规格："初始空/暗色"），
##      每清一波就从右边长出一格；最后一波清场时正好长满。
##   ③ **一格一波**：条按总波数等分，第 i 波（从右数）占第 i 格。
##      普通波的刻痕与旗帜波的旗都画在**自己那格的中心**。
##   ④ **旗帜什么时候升**：`wave_deployed(n)` —— 波次管理器在那个信号里
##      报告"僵尸真正开始生成"（旗帜波的预警窗口走完才发它，见
##      `gameplay/battle/wave_director.gd`）。升起是一段 `FLAG_RISE_CS`
##      厘秒的位移动画。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveProgressBar = preload("res://ui/wave_progress_bar.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## 标题的布局常量（本控件要排在它下面，见 `ui/level_title.gd`）
const LevelTitle = preload("res://ui/level_title.gd")

## 进度条的宽度（设计像素）。**可调**
const BAR_WIDTH := 140.0
## 进度条的高度（设计像素）。**可调**
const BAR_HEIGHT := 6.0
## 与标题下方的间距（设计像素）。**可调**
const TITLE_GAP := 3.0

## 空 / 暗色时的底色（规格："初始空/暗色"）。**可调**
const COLOR_EMPTY := Color(0.10, 0.12, 0.10, 0.75)
## 填充部分的**亮绿色**（规格指定）。**可调**
const COLOR_FILL := Color(0.36, 0.80, 0.30)
## 进度条的深色描边（12.6：图形一律加深色描边）
const COLOR_BORDER := Color(0.04, 0.07, 0.04, 0.95)
## 普通波刻痕：**33% 不透明白色**竖线（规格指定）
const COLOR_TICK := Color(1, 1, 1, 0.33)
## 旗帜波的**红色旗帜**（规格指定）。**可调**
const COLOR_FLAG := Color("#d42a2a")

## 升旗动画时长（厘秒）。**可调**
const FLAG_RISE_CS := 100.0
## 旗帜升起后旗杆**高出进度条**多少（设计像素）—— 本控件的矩形为此多留
## 这么高，旗才画得下（"浮出进度条"）。**可调**
const FLAG_FLOAT_H := 7.0
## 旗杆宽度 / 旗面宽高（设计像素）。**可调**
const FLAG_POLE_W := 1.0
const FLAG_PENNANT_W := 4.0
const FLAG_PENNANT_H := 2.5

## 屏幕 UI 层（注入；为 null 时按 100% 缩放画）
var _screen_ui = null
## 本关数据（要数 `waves` 才知道总波数与哪些是旗帜波）
var _level = null
## 波次推进（信号来源）
var _wave_director = null
## 总波数
var _wave_count := 0
## **已清场**的波数（填充格数，见文件头裁定 ②）
var _cleared := 0
## 哪些波是旗帜波（1 基，与格号同序）
var _flag_waves: Array[int] = []
## 波号 -> 升旗进度（0 = 完全在进度条里，1 = 完全浮出）
var _flag_rise: Dictionary = {}
## 波号 -> 还在升旗吗（动画中）
var _flag_rising: Dictionary = {}


## 必须在 add_child() 之前调用。
##
## ⚠ 必须在 `wave_director` 建好**之后**调（要接它的三个信号）；
##   而 `begin()` 发生在本控件建好之后，因此第一波的信号不会漏。
func setup(level, wave_director_ref, screen_ui_layer) -> void:
	_level = level
	_wave_director = wave_director_ref
	_screen_ui = screen_ui_layer
	# 总波数与旗帜波位置都从关卡数据来（单一事实来源）
	_wave_count = 0
	_flag_waves = []
	if _wave_director != null and _wave_director.has_method("wave_count"):
		_wave_count = maxi(0, int(_wave_director.wave_count()))
	if _level != null and "waves" in _level:
		var waves: Array = _level.waves
		for index in range(waves.size()):
			var wave = waves[index]
			if wave != null and bool(wave.is_flag_wave):
				_flag_waves.append(index + 1)
	if _wave_director != null:
		if _wave_director.has_signal("wave_started"):
			_wave_director.wave_started.connect(_on_wave_started)
		if _wave_director.has_signal("wave_deployed"):
			_wave_director.wave_deployed.connect(_on_wave_deployed)
		if _wave_director.has_signal("wave_cleared"):
			_wave_director.wave_cleared.connect(_on_wave_cleared)


func _ready() -> void:
	# 不接收鼠标（纯显示）
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# **第一波开始前不显示**（`_on_wave_started()` 里才 `visible = true`）
	visible = false
	get_viewport().size_changed.connect(_layout)
	_layout()


# ---------------------------------------------------------------------------
# 波次信号
# ---------------------------------------------------------------------------

## 一波开始了。第一波开始 = 进度条现形（规格："第一波开始后显示"）。
func _on_wave_started(wave_number: int, _is_flag: bool) -> void:
	if wave_number == 1:
		visible = true
	queue_redraw()


## 一波**真正开始出怪**了（旗帜波的预警窗口走完才发它）-> 这一波的旗帜升起。
func _on_wave_deployed(wave_number: int, _count: int) -> void:
	if _flag_waves.has(wave_number) and not _flag_rising.get(wave_number, false):
		_flag_rising[wave_number] = true
		if not _flag_rise.has(wave_number):
			_flag_rise[wave_number] = 0.0
	queue_redraw()


## 一波清场了 -> 填充向右长出的进度（规格裁定 ②）
func _on_wave_cleared(wave_number: int) -> void:
	_cleared = maxi(_cleared, wave_number)
	queue_redraw()


func _process(delta: float) -> void:
	var any_rising := false
	for key in _flag_rising.keys():
		if not bool(_flag_rising[key]):
			continue
		var wave_number := int(key)
		var rise := clampf(float(_flag_rise.get(wave_number, 0.0))
			+ delta * 100.0 / FLAG_RISE_CS, 0.0, 1.0)
		_flag_rise[wave_number] = rise
		if rise >= 1.0:
			_flag_rising[wave_number] = false
		any_rising = true
	# 只有正在升旗时需要每帧重画（稳态下零开销）
	if any_rising:
		queue_redraw()


# ---------------------------------------------------------------------------
# 布局
# ---------------------------------------------------------------------------

## 进度条矩形在**本控件本地坐标**里的位置（上面 `FLAG_FLOAT_H` 是留给旗的）
func _bar_rect() -> Rect2:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	return Rect2(0.0, FLAG_FLOAT_H * k, BAR_WIDTH * k, BAR_HEIGHT * k)


## 排在标题下面、水平居中；矩形多出 `FLAG_FLOAT_H` 一截给"浮出"的旗。
func _layout() -> void:
	if not is_inside_tree():
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var total_h := (BAR_HEIGHT + FLAG_FLOAT_H) * k
	# 顶边 = 标题底边 + 间距（标题的占位高度由它自己的 `block_height()` 说）
	var top := visible_rect.position.y \
		+ (LevelTitle.TOP_MARGIN + LevelTitle.block_height() + TITLE_GAP) * k
	position = Vector2(
		roundf(visible_rect.get_center().x - BAR_WIDTH * k * 0.5),
		roundf(top))
	size = Vector2(roundf(BAR_WIDTH * k), roundf(total_h))
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not visible or _wave_count <= 0:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var bar := _bar_rect()
	# 1) 底：先铺一圈深色当描边，再往里填"空 / 暗色"
	var inner := bar.grow(-maxf(0.5, 1.0 * k))
	draw_rect(bar, COLOR_BORDER, true)
	draw_rect(inner, COLOR_EMPTY, true)
	# 2) 填充：从**右**往**左**长（每格一波，已清几波填几格）
	var cell_w := inner.size.x / float(_wave_count)
	var fill_w := cell_w * float(mini(_cleared, _wave_count))
	if fill_w > 0.0:
		draw_rect(Rect2(inner.end.x - fill_w, inner.position.y, fill_w, inner.size.y),
			COLOR_FILL, true)
	# 3) 普通波刻痕：33% 白竖线，画在**自己那格的中心**（从右数第 i 格）
	var tick_w := maxf(1.0, 1.0 * k)
	for wave_number in range(1, _wave_count + 1):
		if _flag_waves.has(wave_number):
			continue      # 旗帜波画旗，不画刻痕
		var cx := inner.end.x - (float(wave_number) - 0.5) * cell_w
		draw_line(Vector2(cx, inner.position.y), Vector2(cx, inner.end.y),
			COLOR_TICK, tick_w)
	# 4) 旗帜波的红旗（画在最上层，压着填充也看得见）
	for wave_number in _flag_waves:
		var cx := inner.end.x - (float(wave_number) - 0.5) * cell_w
		_draw_flag(cx, bar, float(_flag_rise.get(wave_number, 0.0)), k)


## **画一面旗**（`rise` = 0 完全在进度条里，1 完全浮出；中间值是升旗动画）。
##
## 几何：旗杆底端从"条底"（rise 0）升到"条顶"（rise 1），杆顶随之从条顶
## 升到条顶上方 `FLAG_FLOAT_H`；旗面挂在杆顶，rise 0 时落在条的**中下部**
## （于是整面旗都在条内），rise 1 时随杆顶一起浮在条上方。
func _draw_flag(cx: float, bar: Rect2, rise: float, k: float) -> void:
	var pole_bottom: float = lerpf(bar.end.y, bar.position.y, rise)
	var pole_top: float = lerpf(bar.end.y - bar.size.y,
		bar.position.y - FLAG_FLOAT_H * k, rise)
	# 旗面：rise 0 时压到条的中部（在条内），rise 1 时回到杆顶
	var pennant_top: float = pole_top + (1.0 - rise) * bar.size.y * 0.5
	var pole_w := maxf(1.0, FLAG_POLE_W * k)
	draw_rect(Rect2(Vector2(cx, pole_top), Vector2(pole_w, pole_bottom - pole_top)),
		COLOR_FLAG, true)
	draw_rect(Rect2(Vector2(cx + pole_w, pennant_top),
		Vector2(maxf(1.0, FLAG_PENNANT_W * k), maxf(1.0, FLAG_PENNANT_H * k))),
		COLOR_FLAG, true)


# ---------------------------------------------------------------------------
# 自测 / 调试读数
# ---------------------------------------------------------------------------

## 总波数
func wave_count() -> int:
	return _wave_count


## 已清场的波数（= 填充格数）
func cleared_count() -> int:
	return _cleared


## 填充比例（0~1）
func fill_ratio() -> float:
	if _wave_count <= 0:
		return 0.0
	return float(mini(_cleared, _wave_count)) / float(_wave_count)


## 哪些波是旗帜波（1 基）
func flag_waves() -> Array[int]:
	return _flag_waves.duplicate()


## 某一波旗帜的升旗进度（0~1；没升旗的波返回 0）
func flag_rise(wave_number: int) -> float:
	return float(_flag_rise.get(wave_number, 0.0))


## 第 `wave_number` 波的标记中心在本控件本地坐标里的 x（自测用）
func marker_x(wave_number: int) -> float:
	if _wave_count <= 0:
		return 0.0
	var inner := _bar_rect().grow(-maxf(0.5, 1.0 * ScreenUiLayer.scale_of(_screen_ui)))
	return inner.end.x - (float(wave_number) - 0.5) * (inner.size.x / float(_wave_count))


## 调试读数
func describe() -> String:
	return "wavebar=%d/%d shown=%s flags=%s" % [
		_cleared, _wave_count, str(visible), str(_flag_waves)]
