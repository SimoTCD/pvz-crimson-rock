extends Node

## **两条波次预警横幅**（共用同一套运镜，第 48 轮起本类服务两条）：
##   · "一大波僵尸正在接近！"（**旗帜波**，第 29 轮新增）
##   · "最后一波！"（**最后一波**，第 48 轮新增）
##
## ── 业主第 29 轮的规格（原文）────────────────────────────────
##   *"进入旗帜波时，游戏会播放一个「一大波僵尸正在接近」的预警动画
##   （动画持续大约 5 秒，**不可被跳过**），且在动画开始被播放的第一帧同时进行一个
##   next_wave_countdown_flag_hint 厘秒的额外倒计时，不论该预警动画是否被播放完毕，
##   旗帜波的僵尸都会在这个 next_wave_countdown_flag_hint 厘秒的倒计时到时后立即生成。"*
##
## ── 业主第 48 轮新增的"最后一波"横幅（原文）──────────────────
##   *"它和「一大波僵尸正在接近」的旗帜波预警横幅使用一样的动画
##   （在淡入的同时从屏幕左侧向右滑入屏幕到中间，停留，然后在淡出的同时向右滑出屏幕，
##   然后消失），但动画时间更短。"*
##
##   因此本类现在是**两条横幅共用的一个控件**：`setup()` 时告诉它"你演哪一条
##   （外观代号 + 文案键 + 动画总时长）"，运镜与逐帧推进完全共用一份代码
##   （`motion_at()` 是唯一的算式）。`Battle` 建了**两个**实例：
##     · `wave_banner`       —— 旗帜波：`HUGE_WAVE` 外观、飘 `ANIMATION_CS`（500）；
##     · `final_wave_banner` —— 最后一波：`FINAL_WAVE` 外观、飘 `FINAL_WAVE_ANIMATION_CS`（300）。
##
## ── 演出规格（业主第 29 轮验收后调整，见 `ui/big_text_banner.gd` 的 `SPECS` 表）──
##   * 字号**放大**、字重 **black**、颜色**纯红**、**外描边更粗**；
##   * 运镜改成业主指定的分段：**极快地从屏幕左边一边淡入一边飞入正中 -> 停留
##     -> 极快地一边飞向屏幕右边一边消失**；
##   * ⚠ 业主明确否掉了上一版"缓缓上升"的做法（*"目前的缓缓上升不够平滑且太机械了"*），
##     因此本类**没有**任何纵向位移，只有横向位移 + 淡入淡出，用缓动曲线而不是匀速。
##
## ── 横幅的"外观"在哪 ────────────────────────────────────────
##   字号 / 描边 / 颜色 / 字体 / **上下位置**都在 `ui/big_text_banner.gd` 的
##   `SPECS` 表里（`HUGE_WAVE` / `FINAL_WAVE` 各占一条；本文件只管"时间轴与运镜"）。
##   以前那个 `_vertical_offset()` 已搬进表里的 `"offset_ratio"`。
##
## ── "横幅"与"倒计时"是**两件事**，本类只管横幅 ──────────────
##   横幅（本类）：飘各自的 `animation_cs`。
##   倒计时：`gameplay/battle/wave_director.gd`（`next_wave_countdown_flag_hint`
##   厘秒之后真的生成僵尸）。两者**同时开始、互不等待** —— 业主明确
##   *"不论该动画是否被播放完毕，旗帜波的僵尸都会在这个倒计时到时后立即生成"*。
##   （最后一波没有"出怪倒计时"：它是**第一只僵尸落地的那一刻**才播，
##     见 `wave_director.gd` 的 `final_wave` 信号。）
##
## 实现约定：不使用 class_name，一律通过
##   const WaveBanner = preload("res://ui/wave_banner.gd")
## 引用。

const BigTextBanner = preload("res://ui/big_text_banner.gd")

## **横幅完全退场了**（第 52 轮新增；自然播完、或 `hide_banner()` 被调用）。
##
## 唯一用途：`Battle` 用它保证「最后一波」横幅在「一大波僵尸正在接近」横幅
## **完全退场之后**才进场 —— 业主第 52 轮：*"final wave 横幅应当在 huge wave 横幅完全
## 退场之后……才进场，而不应和 huge wave 横幅同时播放。"*
##
## ⚠ 不能靠"算一个固定时长差"来做这件事：横幅动画按**真实物理帧**推进，而波次倒计时
##   按**被倍率缩放的厘秒**推进（加速 / 慢动作）。加速时倒计时先走完、大波横幅还在屏幕上，
##   两者就真的会重叠。因此判据必须是"它现在还在不在播"（`is_showing()`），
##   信号只在真正退场时发出。
signal finished

## 旗帜波横幅文案的国际化键
const TEXT_KEY := "ui.wave.flag_warning"
## 最后一波横幅文案的国际化键（第 48 轮新增）
const FINAL_TEXT_KEY := "ui.wave.final_wave"

# ---------------------------------------------------------------------------
# 时间轴与运镜（⭐ 业主想自己调"飞多快 / 停多久"就改这一段）
# ---------------------------------------------------------------------------
#
# 单位一律**厘秒**。三段的边界：
#   0                      SLIDE_IN_CS      +HOLD          ANIMATION_CS
#   |------- 飞入 --------|-- 停留 --------|-- 飞出 ------|
#
# ⚠ 业主的要求是"**极快**地飞入 / 飞出"，因此飞入与飞出只占很短的时间，
#   绝大部分时间停在正中（那才是玩家真正要读的那句话）。
#   两条横幅**切分方式完全相同**，只有"总时长"不同 —— 因此"更短"只会缩短停留段，
#   这正是业主要的"一样的动画、更短的时间"。

## 旗帜波预警**动画**的总时长（厘秒）。业主："动画持续大约 5 秒"。
##
## ⚠ 它与 `LevelData.next_wave_countdown_flag_hint`（僵尸真正出场的倒计时）
##   是**两个不同的量**：业主的规格里两者当前都是 500 厘秒，
##   但语义不同（一个是"横幅飘多久"、一个是"什么时候出怪"），
##   因此这里各自定义、不互相引用。
const ANIMATION_CS := 500
## **最后一波**预警动画的总时长（厘秒，第 48 轮新增）。
##
## 业主第 48 轮："它和旗帜波预警横幅使用一样的动画，但动画时间更短" —— 300 厘秒
## 约为旗帜波的六成。⭐ 想让最后一波更长 / 更短，只改这一个数。
const FINAL_WAVE_ANIMATION_CS := 300
## 飞入时长（从屏幕左边缘之外到正中）。
##
## 取 12 厘秒 = 屏幕 4 倍放大下的 0.048 秒真实时间 —— 真的是"唰"地进来。
const SLIDE_IN_CS := 12
## 飞出时长（从正中到屏幕右边缘之外）
const SLIDE_OUT_CS := 12
## 淡入 / 淡出的时长（比位移略长一点，免得"字还没到位就已经全亮了"）
const FADE_IN_CS := 8
const FADE_OUT_CS := 8

## 停留段（= 中间那段完全静止的时间，由"总时长 − 飞入 − 飞出"推出来）。
##
## 两条横幅各有一个停留段：旗帜波 `hold_cs()` = 476、最后一波 `hold_cs(300)` = 276。
static func hold_cs(animation_cs: int = ANIMATION_CS) -> int:
	return maxi(0, animation_cs - SLIDE_IN_CS - SLIDE_OUT_CS)

## 这个实例演哪一条横幅：**外观代号**（`BigTextBanner.HUGE_WAVE` / `FINAL_WAVE`）
var spec_id: String = BigTextBanner.HUGE_WAVE
## 这个实例显示哪段文案（国际化键）
var text_key: String = TEXT_KEY
## 这个实例的动画总时长（厘秒）
var _animation_cs: int = ANIMATION_CS

var _banner = null
var _label: Label = null
var _age_cs: int = -1     # -1 = 没在显示
var _in_dx: float = 0.0
var _out_dx: float = 0.0


## 由 Battle 调用（在 `_ready()` 之前）。
##
## 参数决定"这个实例演哪一条横幅"：
##   · `banner_id`    外观代号（`SPECS` 表里的名字）；
##   · `key`          文案的国际化键；
##   · `animation_cs` 动画总时长。
##
## 缺省的三项 = 旗帜波横幅（于是旧的 `setup(screen_ui_layer)` 调用逐字不变）。
func setup(screen_ui_layer, banner_id: String = BigTextBanner.HUGE_WAVE,
		key: String = TEXT_KEY, animation_cs: int = ANIMATION_CS) -> void:
	spec_id = banner_id
	text_key = key
	_animation_cs = maxi(1, animation_cs)
	_banner = BigTextBanner.new()
	_banner.name = "BigText"
	_banner.setup(screen_ui_layer)
	add_child(_banner)


func _ready() -> void:
	_build_label()
	set_physics_process(false)


func _build_label() -> void:
	if _banner == null:
		return
	_label = _banner.make_text(spec_id)
	_label.name = "BannerText"
	_label.text = tr(text_key)
	# 上下位置由 `SPECS[代号]` 的 `"offset_ratio"` 决定（旗帜波：纵向偏上 12%，
	# 免得压住画面正中将来可能出现的东西；最后一波是 `(0, 0)` = 正中）——
	# 这里只给"哪一条横幅"。
	_label.position = _banner.center_position_for(_label, spec_id)
	_in_dx = _banner.offscreen_left_dx(_label)
	_out_dx = _banner.offscreen_right_dx(_label)


## 显示横幅（**不可跳过**：本类不监听任何输入）。
##
## 参数是**僵尸出场倒计时**（`next_wave_countdown_flag_hint`），
## 用来决定"横幅至少飘多久"；实际时长取它与本实例总时长的较大值。
func show_for(hint_cs: int) -> void:
	if _label == null:
		return
	_age_cs = 0
	_label.text = tr(text_key)
	_label.visible = true
	# ⚠ 必须重算一次：`_ready()` 里算的那一份是在窗口尺寸可能还没稳定时取的
	_label.position = _banner.centered_position_with_dx(_label, _in_dx, spec_id)
	_in_dx = _banner.offscreen_left_dx(_label)
	_out_dx = _banner.offscreen_right_dx(_label)
	set_physics_process(true)


## 显示横幅，飘**本实例自己的**总时长（没有"出怪倒计时"的场合用它）。
##
## 旗帜波的预警横幅走 `show_for(倒计时)`（与出怪倒计时取较大值）；
## **最后一波**走本函数 —— 它的动画在"最后一波的第一只僵尸落地"那一刻开始
## （`Battle._on_final_wave()`），飘满 `FINAL_WAVE_ANIMATION_CS` 就结束。
func show_banner() -> void:
	show_for(_animation_cs)


## 横幅飘多久：以关卡给的预警倒计时为准，但至少要有本实例的总时长
## （业主的规格里旗帜波两者都是 500 厘秒；取较大值保证"大约 5 秒"不会因为
##  关卡把倒计时调短而变成闪一下）。
func duration_for(hint_cs: int) -> int:
	return maxi(_animation_cs, hint_cs)


## 本实例的动画总时长（厘秒）—— 调试读数与自测用
func animation_cs() -> int:
	return _animation_cs


## 提前收掉横幅（自测用；实机靠时长了结）
##
## ⚠ 第 52 轮起：**真的在播的时候**收掉要发 `finished` ——
##   否则"等大波横幅退场再播最后一波"的等待方会永远等不到（例如自测里手动收横幅）。
func hide_banner() -> void:
	var was_showing := _age_cs >= 0
	_age_cs = -1
	if _label != null:
		_label.visible = false
	set_physics_process(false)
	if was_showing:
		finished.emit()


## 还要多久才完全退场（厘秒；没在播时返回 0）。调试 / 自测用。
func remaining_cs() -> int:
	if _age_cs < 0:
		return 0
	return maxi(0, _animation_cs - _age_cs)


func _physics_process(_delta: float) -> void:
	if _age_cs < 0:
		return
	_age_cs += 1
	if _age_cs >= _animation_cs:
		hide_banner()
		return
	_apply_frame()


## 把"第几厘秒"映射成"位置 + 透明度"。
##
## 三段：
##   1. 飞入（0 ~ SLIDE_IN_CS）：横向从左边缘外 -> 正中，透明度 0 -> 1；
##   2. 停留（~ hold_cs）：正中、完全不透明；
##   3. 飞出（最后 SLIDE_OUT_CS）：正中 -> 右边缘外，透明度 1 -> 0。
##
## ⚠ 用**平滑缓动**（`smoothstep`）而不是匀速，这正是业主说的
##   "移动的动画要平滑"；纵向**完全不动**（旧版的"缓缓上升"已被否掉）。
func _apply_frame() -> void:
	if _label == null:
		return
	var frame := motion_at(_age_cs, _animation_cs)
	_label.position = _banner.centered_position_with_dx(_label, frame.x, spec_id)
	_label.modulate = Color(1, 1, 1, frame.y)


## **运镜的唯一算式**：把"第几厘秒"映射成"横向位移 + 透明度"。
##
## 抽成纯静态函数（不碰任何节点）有两个好处：
##   1. 自测可以直接断言"第 n 厘秒时位移是多少"，不必截图量像素
##      （抗锯齿的文字边缘用像素量不准，实测过）；
##   2. "什么时候动、动多快"集中在一处，调参与阅读都只看这一个函数。
##
## 返回 `Vector2(dx, alpha)`：`dx` 是**相对画面正中**的横向位移
## （负 = 偏左），`alpha` 是 0~1 的透明度。
##
## 三段（边界由 `animation_cs` 推出来）：
##   1. 飞入：`dx` 从 `from_dx`（屏幕左边缘之外）缓动到 0，同时淡入；
##   2. 停留：`dx = 0`、`alpha = 1`（玩家读那句话的时间）；
##   3. 飞出：`dx` 从 0 缓动到 `to_dx`（屏幕右边缘之外），同时淡出。
##
## ⚠ `animation_cs` 是**本条横幅自己的总时长**（旗帜波 500 / 最后一波 300）：
##   两条横幅共用同一套切分（`SLIDE_IN_CS` / `SLIDE_OUT_CS` / `FADE_*`），
##   因此"更短"只会缩短停留段 —— 这正是业主要的"一样的动画、更短的时间"。
##
## ⚠ 纵向**完全不动**：业主明确否掉了上一版"缓缓上升"（*"不够平滑且太机械了"*）。
static func motion_at(age_cs: int, animation_cs: int = ANIMATION_CS,
		from_dx: float = -600.0, to_dx: float = 600.0) -> Vector2:
	if age_cs < 0:
		return Vector2(from_dx, 0.0)
	if age_cs < SLIDE_IN_CS:
		var t := float(age_cs) / float(maxi(1, SLIDE_IN_CS))
		return Vector2(
			lerpf(from_dx, 0.0, _ease(t)),
			clampf(float(age_cs) / float(maxi(1, FADE_IN_CS)), 0.0, 1.0))
	var out_start := animation_cs - SLIDE_OUT_CS
	if age_cs < out_start:
		return Vector2(0.0, 1.0)
	var t2 := float(age_cs - out_start) / float(maxi(1, SLIDE_OUT_CS))
	return Vector2(
		lerpf(0.0, to_dx, _ease(t2)),
		clampf(1.0 - float(age_cs - out_start) / float(maxi(1, FADE_OUT_CS)), 0.0, 1.0))


## 平滑缓动（3t² − 2t³）：两端速度为 0、中段最快 —— 观感上"顺"而不"机械"。
static func _ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## 现在在显示吗
func is_showing() -> bool:
	return _age_cs >= 0


## 当前的横向位移与透明度（自测直接验运镜用）
func current_dx_and_alpha() -> Vector2:
	if _age_cs < 0 or _label == null:
		return Vector2.ZERO
	var base: Vector2 = _banner.center_position_for(_label, spec_id)
	return Vector2(_label.position.x - base.x, _label.modulate.a)
