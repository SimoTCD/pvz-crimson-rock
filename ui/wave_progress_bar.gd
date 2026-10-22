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
## ── 第 62 轮修订（业主实测 1-1 之后的五条）────────────────────
##   ① **填充 = 当前波次 / 总波数**（取代第 60 轮的"已清场波数"）。
##      业主实测原话：*"波次进度条似乎并没有正常工作，我没有看到绿色部分。"*
##      根因：`wave_cleared` 这个信号在正常游玩中**几乎永不触发** ——
##      波次管理器在"本波剩余血量降到初始值 × 难度系数"时就该推进下一波了
##      （`gameplay/battle/wave_director.gd` 的条件 A，业主第 29 轮定的规则），
##      而"整波死光 **且** 队列全部出完"永远赶不在推进之前。无头实测复现：
##      波次 1→2→3 一路在推进，`wave_cleared` 一次都没发，填充一路是 0。
##      现在填充改由 **`wave_started`** 推进（"你已经打到第几波"）：
##      第一波一开始就有 1/N 的绿色，每进一波从右边长出一格，
##      最后一波开始时长满（与"填充朝着旗帜那格 sweeps 过去"的观感一致）。
##      ⚠ `wave_cleared` 信号因此**不再接** —— 它的语义没变，只是不再驱动本控件。
##   ② **旗帜始终朝上朝右**（业主原话）：旗面**始终挂在杆顶**，
##      不再有"杆底不动、旗面先升"的那种分离感。
##   ③ **整组平移**（业主原话："旗帜（连同旗杆一起）只是向上平滑地平移，
##      从在进度条内移到进度条上面一点的距离"）：杆 + 旗做**纯平移**，
##      rise 0 = 整组底端贴在条底（整组都在条内），
##      rise 1 = 整组底端贴在条顶上方 `FLAG_FLOAT_H - FLAG_POLE_H`（整组浮在条上方）。
##   ④ **旗帜波也有刻痕**（业主原话："只是颜色是淡黄色，以和普通波区分"）：
##      淡黄色竖线画在旗帜波那格的中心。
##      ⚠ 为与普通波那道 33% 白**在远处也分得清**，这道取**不透明**的淡黄。
##   ⑤ **升旗改走游戏时间**（本轮自测发现）：规格写的是"`FLAG_RISE_CS`
##      **厘秒**的位移动画"（16.64），而本工程"1 物理步 = 1 厘秒"、倍率乘在
##      累加器上（`Battle._consume_scaled_cs()`）—— 所有按厘秒计时的东西都该
##      随倍率一起缩放。原来的 `_process(delta)` 用的是**真实时间**：1 倍速下
##      两者一致，但 10 倍速下升旗会花 10 个游戏秒才走完，与规格不符。
##      现在升旗挂到 `Battle._tick_cs()` 这唯一推进入口上（`tick(cs)`），
##      倍率 / 慢动作 / 暂停 / 通关界面**全部自动生效**，与波次本身完全同步。
##
## 几个实现裁定（业主没细说，按上面那句话的字面意思办的）────────
##   ① **什么时候显示**：`wave_started(1, …)` 那一刻（第一波开始）。
##   ② **一格一波**：条按总波数等分，第 i 波（从右数）占第 i 格。
##      普通波的刻痕与旗帜波的旗都画在**自己那格的中心**。
##   ③ **旗帜什么时候升**：`wave_deployed(n)` —— 波次管理器在那个信号里
##      报告"僵尸真正开始生成"（旗帜波的预警窗口走完才发它，见
##      `gameplay/battle/wave_director.gd`）。升起是一段 `FLAG_RISE_CS`
##      厘秒的位移动画。
##   ④ 旗帜波那道淡黄刻痕与红旗**同 x**（都标在同一格中心）：旗没升起时
##      杆正好压在刻痕上（杆本身就是更醒目的标记），旗升起后刻痕露出来。
##
## ── 第 63 轮新增：波次推进倒计时读数 ─────────────────────────
##   波次推进改成"单一倒计时"之后（见 `core/data/wave_pacing_data.gd`），
##   **还剩多久推进**成了调试时最想看的一个数，因此本控件在**进度条下方**
##   画一行倒计时读数（剩余 / 总长 + `hurry` / `rush` 两个条件标记）。
##   * **默认显示**（业主第 63 轮：*"倒计时数值默认作为调试信息显示在
##     关卡进度条下方，可被调试键隐藏"*），`F3` 切换显示 / 隐藏；
##   * `]` 把剩余时间**直接设为 1 厘秒**（于是下一步就推进）——
##     由 `WaveDirector.debug_set_advance_countdown()` 落地，波次管理器
##     不需要认识按键；
##   * 两个按键都由**本控件**的 `_unhandled_input()` 收：它挂在
##     `screen_ui_layer` 下（`battle.gd` 里 `screen_ui_layer.add_child()`），
##     又不与 `Battle._handle_ui_input()` 的 S/V/D/F/ESC/空格冲突。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveProgressBar = preload("res://ui/wave_progress_bar.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）：基线、居中、按墨迹算行距都在它里面
const TextDraw = preload("res://core/text_draw.gd")

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## 标题的布局常量（本控件要排在它下面，见 `ui/level_title.gd`）
const LevelTitle = preload("res://ui/level_title.gd")

## 进度条的宽度（设计像素）。**可调**
const BAR_WIDTH := 140.0
## 进度条的高度（设计像素）。**可调**
const BAR_HEIGHT := 6.0
## 与标题下方的间距（设计像素）。**可调**
const TITLE_GAP := 2.0

## 空 / 暗色时的底色（规格："初始空/暗色"）。**可调**
const COLOR_EMPTY := Color(0.10, 0.12, 0.10, 0.75)
## 填充部分的**亮绿色**（规格指定）。**可调**
const COLOR_FILL := Color(0.36, 0.80, 0.30)
## 进度条的深色描边（12.6：图形一律加深色描边）
const COLOR_BORDER := Color(0.04, 0.07, 0.04, 0.95)
## 普通波刻痕：**33% 不透明白色**竖线（规格指定）
const COLOR_TICK := Color(1, 1, 1, 0.25)
## 旗帜波（大波）刻痕：**淡黄色**（第 62 轮业主要求"只是颜色是淡黄色，
## 以和普通波区分"）。**可调**
const COLOR_TICK_FLAG := Color(1.0, 0.92, 0.55, 0.33)
## 旗帜波的**红色旗帜**（规格指定）。**可调**
const COLOR_FLAG := Color("#e04020")

## 升旗动画时长（厘秒）。**可调**
const FLAG_RISE_CS := 100.0
## 旗杆高度（设计像素）—— **与进度条同高**，于是未升起时整组（杆 + 旗）
## 正好藏在条内。**可调**
const FLAG_POLE_H := 6.0
## 旗帜升起后**整组底端距条顶**留多少（设计像素）—— 由本控件的矩形
## 上方那一段预留高度抠出来：条顶上方一共预留 `FLAG_FLOAT_H`，
## 杆占 `FLAG_POLE_H`，剩下这段就是"浮在条上方"的间隙。**可调**
const FLAG_FLOAT_H := 8.0
## 旗杆宽度 / 旗面宽高（设计像素）。**可调**
const FLAG_POLE_W := 1.0
const FLAG_PENNANT_W := 4.0
const FLAG_PENNANT_H := 2.5

## ── 倒计时读数（第 63 轮新增）────────────────────────────────
## 读数的基准字号（设计像素）：取 `ScreenUiLayer.FONT_SIZE_SMALL` 那一档
## （比正文小、比右下角调试读数大 —— 它要常驻可见，不能像调试读数那么小）。
const COUNTDOWN_FONT_SIZE := ScreenUiLayer.FONT_SIZE_SMALL
## 读数与进度条底边之间的间距（设计像素）。**可调**
const COUNTDOWN_GAP := 1.0
## 读数预留的高度（设计像素）—— 本控件的矩形要多出这一截，
## 否则读数会画到控件外面被裁掉。**可调**
const COUNTDOWN_H := 6.0
## 读数的字色。**可调**（沿用进度条描边的深色系，保证压在草坪上也读得清）
const COLOR_COUNTDOWN := Color(1, 1, 1, 0.9)

## 屏幕 UI 层（注入；为 null 时按 100% 缩放画）
var _screen_ui = null
## 本关数据（要数 `waves` 才知道总波数与哪些是旗帜波）
var _level = null
## 波次推进（信号来源）
var _wave_director = null
## 总波数
var _wave_count := 0
## **已经打到第几波**（1 基；填充格数，见文件头裁定 ①；0 = 还没开始）
var _reached := 0
## 哪些波是旗帜波（1 基，与格号同序）
var _flag_waves: Array[int] = []
## 波号 -> 升旗进度（0 = 完全在进度条里，1 = 完全浮出）
var _flag_rise: Dictionary = {}
## 波号 -> 还在升旗吗（动画中）
var _flag_rising: Dictionary = {}
## **倒计时读数显示着吗**（第 63 轮新增；缺省true = 显示，`F3` 切换）
var _countdown_visible := true


## 必须在 add_child() 之前调用。
##
## ⚠ 必须在 `wave_director` 建好**之后**调（要接它的两个信号）；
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
		# ⚠ 第 62 轮：**不再接 `wave_cleared`**。第 60 轮靠它填充，但那个信号
		#    在正常游玩中几乎不发（波次在半血时就推进了，见文件头修订 ①），
		#    于是进度条全程没有绿色。填充现在跟 `wave_started` 走。


func _ready() -> void:
	# 不接收鼠标（纯显示）
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ⚠ 第 63 轮：**控件本身常驻可见**，进度条的显隐改成在 `_draw()` 里按
	#   `_reached > 0` 决定（`_on_wave_started()` 也不再动`visible`）。
	#   原因：`CanvasItem.visible = false` 会让 Godot **整个跳过 `_draw()`**，
	#   而倒计时读数恰恰要在**第一波之前**就画出来（那段时间最需要看）。
	visible = true
	get_viewport().size_changed.connect(_layout)
	_layout()


# ---------------------------------------------------------------------------
# 波次信号
# ---------------------------------------------------------------------------

## 一波开始了。进度条本体从这一刻起才画出来（规格："第一波开始后显示"）；
## 每一波开始 = 填充长一格（第 62 轮修订 ①："当前波次 / 总波数"）。
##
## ⚠ 第 63 轮起这里**不再改`visible`**（见 `_ready()` 的说明：显隐搬到
##   `_draw()` 里按 `_reached` 判断，好让倒计时读数在第一波之前也能画）。
func _on_wave_started(wave_number: int, _is_flag: bool) -> void:
	_reached = maxi(_reached, wave_number)
	queue_redraw()


## 一波**真正开始出怪**了（旗帜波的预警窗口走完才发它）-> 这一波的旗帜升起。
func _on_wave_deployed(wave_number: int, _count: int) -> void:
	if _flag_waves.has(wave_number) and not _flag_rising.get(wave_number, false):
		_flag_rising[wave_number] = true
		if not _flag_rise.has(wave_number):
			_flag_rise[wave_number] = 0.0
	queue_redraw()


## **按游戏时间推进升旗动画**（第 62 轮修订 ⑤：由 `Battle._tick_cs()` 驱动）。
##
## ⚠ 为什么从 `_process(delta)`（真实时间）搬到 `tick(cs)`（游戏时间）：
##   设计规格是"`FLAG_RISE_CS` **厘秒**的位移动画"（16.64），而本工程
##   "1 物理步 = 1 厘秒"、倍率乘在累加器上（`Battle._consume_scaled_cs()`）——
##   所有按厘秒计时的东西都该随倍率一起缩放。`_process` 用真实 delta，
##   10 倍速下升旗会变成 10 个游戏秒才走完。挂到唯一推进入口后，
##   倍率 / 慢动作 / 暂停 / 通关界面全部自动生效，与波次本身完全同步。
func tick(cs: int) -> void:
	if cs <= 0:
		return
	# 倒计时读数每厘秒都在变 —— 它画不画得出来是另一回事（见 `_draw_countdown()`），
	# 所以这里先按"有读数就重画"处理。
	var any_rising := false
	if not _flag_rising.is_empty():
		for key in _flag_rising.keys():
			if not bool(_flag_rising[key]):
				continue
			var wave_number := int(key)
			var rise := clampf(float(_flag_rise.get(wave_number, 0.0))
				+ float(cs) / FLAG_RISE_CS, 0.0, 1.0)
			_flag_rise[wave_number] = rise
			if rise >= 1.0:
				_flag_rising[wave_number] = false
			any_rising = true
	# 只有正在升旗、或者倒计时读数开着时才需要每帧重画
	#（读数关掉时稳态零开销）
	if any_rising or _shows_countdown():
		queue_redraw()

# ---------------------------------------------------------------------------
# 调试按键（第 63 轮新增）
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	match key_event.physical_keycode:
		KEY_F3:
			toggle_countdown_visible()
			get_viewport().set_input_as_handled()
		KEY_BRACKETRIGHT:
			_debug_countdown_to_one_cs()
			get_viewport().set_input_as_handled()


## **显示 / 隐藏倒计时读数**（`F3`）。
func toggle_countdown_visible() -> bool:
	set_countdown_visible(not _countdown_visible)
	return _countdown_visible


## 设置倒计时读数的显隐。
func set_countdown_visible(value: bool) -> void:
	if _countdown_visible == value:
		return
	_countdown_visible = value
	_layout()
	queue_redraw()


## 倒计时读数现在显示着吗
func is_countdown_visible() -> bool:
	return _countdown_visible


## **`]`：把推进倒计时压到 1 厘秒**（下一步就推进）。
##
## ⚠ 走 `WaveDirector.debug_set_advance_countdown()` 而不是自己改状态 ——
##   倒计时的**唯一出处**是波次管理器，本控件只负责收键与显示。
func _debug_countdown_to_one_cs() -> void:
	if _wave_director == null \
			or not _wave_director.has_method("debug_set_advance_countdown"):
		return
	_wave_director.debug_set_advance_countdown(1)
	queue_redraw()


## 这一帧要不要画倒计时读数（`_draw()` 的早退条件之一）。
func _shows_countdown() -> bool:
	return _countdown_visible and _wave_count > 0

# ---------------------------------------------------------------------------
# 布局
# ---------------------------------------------------------------------------

## 进度条矩形在**本控件本地坐标**里的位置（上面 `FLAG_FLOAT_H` 是留给旗的）
func _bar_rect() -> Rect2:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	return Rect2(0.0, FLAG_FLOAT_H * k, BAR_WIDTH * k, BAR_HEIGHT * k)


## 排在标题下面、水平居中；矩形多出 `FLAG_FLOAT_H` 一截给"浮出"的旗，
## 再多出 `COUNTDOWN_H` 一截给倒计时读数（第 63 轮）。
func _layout() -> void:
	if not is_inside_tree():
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var bar_h := (BAR_HEIGHT + FLAG_FLOAT_H) * k
	# 读数开着才多留那一截（关掉时控件精确包住进度条，不留空白）
	var countdown_h := (COUNTDOWN_GAP + COUNTDOWN_H) * k if _shows_countdown() else 0.0
	# 顶边 = 标题底边 + 间距（标题的占位高度由它自己的 `block_height()` 说）
	var top := visible_rect.position.y \
		+ (LevelTitle.TOP_MARGIN + LevelTitle.block_height() + TITLE_GAP) * k
	position = Vector2(
		roundf(visible_rect.get_center().x - BAR_WIDTH * k * 0.5),
		roundf(top))
	size = Vector2(roundf(BAR_WIDTH * k), roundf(bar_h + countdown_h))
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()

# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _wave_count <= 0:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	# ⚠ 开局第一波之前**画进度条本体**是规格要求（"第一波开始后显示"），
	#   但**倒计时读数照画**（第 63 轮）—— `first_wave_countdown_cs`
	#   配错了正是要在这段时间里抓出来。
	if _shows_countdown():
		_draw_countdown(k)
	if _reached <= 0:
		return
	var bar := _bar_rect()
	# 1) 底：先铺一圈深色当描边，再往里填"空 / 暗色"
	var inner := bar.grow(-maxf(0.5, 1.0 * k))
	draw_rect(bar, COLOR_BORDER, true)
	draw_rect(inner, COLOR_EMPTY, true)
	# 2) 填充：从**右**往**左**长（每格一波，打到第几波填几格）
	var cell_w := inner.size.x / float(_wave_count)
	var fill_w := cell_w * float(mini(_reached, _wave_count))
	if fill_w > 0.0:
		draw_rect(Rect2(inner.end.x - fill_w, inner.position.y, fill_w, inner.size.y),
			COLOR_FILL, true)
	# 3) 刻痕：画在**自己那格的中心**（从右数第 i 格）。
	#    普通波 = 33% 白；旗帜波（大波）= 淡黄色（第 62 轮业主要求）
	var tick_w := maxf(1.0, 1.0 * k)
	for wave_number in range(1, _wave_count + 1):
		var cx := inner.end.x - (float(wave_number) - 0.5) * cell_w
		var tick_color: Color = COLOR_TICK_FLAG if _flag_waves.has(wave_number) else COLOR_TICK
		draw_line(Vector2(cx, inner.position.y), Vector2(cx, inner.end.y),
			tick_color, tick_w)
	# 4) 旗帜波的红旗（画在最上层，压着填充也看得见）
	for wave_number in _flag_waves:
		var cx := inner.end.x - (float(wave_number) - 0.5) * cell_w
		_draw_flag(cx, bar, float(_flag_rise.get(wave_number, 0.0)), k)


## **画倒计时读数**（第 63 轮）：进度条**下方**一行，画在 `COUNTDOWN_H` 那一截里。
##
## ⚠ 这里**不 import** `gameplay/battle/wave_director.gd`：本控件只要求注入的
##   波次管理器提供那四个只读查询（`advance_countdown_remaining_cs()` 等），
##   与调试叠层的波次读数同一个理由（耦合只剩方法名）。
func _draw_countdown(k: float) -> void:
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_MEDIUM)
	if font == null:
		return
	var font_size: int = COUNTDOWN_FONT_SIZE if _screen_ui == null \
		else _screen_ui.font_size(COUNTDOWN_FONT_SIZE)
	# 条底之下 `COUNTDOWN_GAP`，再用 `COUNTDOWN_H` 那一截按行盒居中
	var bar := _bar_rect()
	var rect := Rect2(0.0, bar.end.y + COUNTDOWN_GAP * k, size.x, COUNTDOWN_H * k)
	TextDraw.draw_centered_in(self, font, countdown_text(), rect, font_size,
		COLOR_COUNTDOWN)


## **倒计时读数的文本**（自测 / 调试叠层也读它）。
##
## 格式：`12.3s/28.0s hurry` —— 剩余 / 本波总长，两个条件标记按需追加
##（`hurry` = 本波加速推进已成立，`rush` = 本波立即推进已成立）。
## 没有下一波（最后一波）或拿不到倒计时时返回空串（调用方因此不画）。
func countdown_text() -> String:
	if _wave_director == null:
		return ""
	var remaining := _query_int("advance_countdown_remaining_cs", 0)
	var total := _query_int("advance_countdown_total_cs", -1)
	if total < 0:
		return ""
	var parts := PackedStringArray(["%s/%s" % [
		_format_cs(remaining), _format_cs(total)]])
	if _query_flag("is_hurry_applied"):
		parts.append("hurry")
	if _query_flag("is_rush_applied"):
		parts.append("rush")
	return " ".join(parts)


## 厘秒 -> 秒的短文本（`1234` -> `"12.3s"`；负数原样透出便于发现异常）
func _format_cs(cs: int) -> String:
	if cs < 0:
		return str(cs)
	return "%.1fs" % (float(cs) / 100.0)


## 鸭子类型查询：波次管理器没有这个方法时用缺省值（它可能还没建好）
func _query_int(method_name: String, fallback: int) -> int:
	if _wave_director == null or not _wave_director.has_method(method_name):
		return fallback
	return int(_wave_director.call(method_name))


## 鸭子类型查询：布尔标记，缺省 false
func _query_flag(method_name: String) -> bool:
	return _query_int(method_name, 0) != 0


## **画一面旗**（`rise` = 0 完全在进度条里，1 完全浮出；中间值是平移动画）。
##
## ── 第 62 轮的几何（业主原话）────────────────────────────
##   *"旗帜应当始终朝上朝右" —— 旗面**始终挂在杆顶**；
##   *"旗帜（连同旗杆一起）只是向上平滑地平移，从在进度条内移到进度条
##    上面一点的距离" —— 整组（杆 + 旗）做**纯平移**：杆底从条底升到
##    条顶上方一点，旗面与杆的相对位置始终不变。
func _draw_flag(cx: float, bar: Rect2, rise: float, k: float) -> void:
	var pole_h := FLAG_POLE_H * k
	var pole_w := maxf(1.0, FLAG_POLE_W * k)
	var pennant_w := maxf(1.0, FLAG_PENNANT_W * k)
	var pennant_h := maxf(1.0, FLAG_PENNANT_H * k)
	# 整组底端的 y：rise 0 = 条底（整组都在条内，杆与条同高），
	# rise 1 = 条顶上方 (FLAG_FLOAT_H - FLAG_POLE_H)（整组浮在条上方）
	var bottom := lerpf(bar.end.y, bar.position.y - (FLAG_FLOAT_H - FLAG_POLE_H) * k, rise)
	var top := bottom - pole_h
	draw_rect(Rect2(Vector2(cx, top), Vector2(pole_w, pole_h)), COLOR_FLAG, true)
	# 旗面：始终在杆顶（朝上朝右），与杆一起平移
	draw_rect(Rect2(Vector2(cx + pole_w, top), Vector2(pennant_w, pennant_h)),
		COLOR_FLAG, true)


# ---------------------------------------------------------------------------
# 自测 / 调试读数
# ---------------------------------------------------------------------------

## 总波数
func wave_count() -> int:
	return _wave_count


## **已经打到第几波**（= 填充格数；第 62 轮起它取代了"已清场波数"）
func reached_wave() -> int:
	return _reached


## 填充比例（0~1）
func fill_ratio() -> float:
	if _wave_count <= 0:
		return 0.0
	return float(mini(_reached, _wave_count)) / float(_wave_count)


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
	return "wavebar reached=%d/%d shown=%s flags=%s countdown=%s[%s]" % [
		_reached, _wave_count, str(visible), str(_flag_waves),
		str(is_countdown_visible()), countdown_text()]
