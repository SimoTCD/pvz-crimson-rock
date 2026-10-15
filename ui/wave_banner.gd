extends Node

## **旗帜波的预警横幅**："一大波僵尸正在接近！"（第 29 轮新增）。
##
## ── 业主第 29 轮的规格（原文）────────────────────────────────
##   *"进入旗帜波时，游戏会播放一个「一大波僵尸正在接近」的预警动画
##   （动画持续大约 5 秒，**不可被跳过**），且在动画开始被播放的第一帧同时进行一个
##   next_wave_countdown_flag_hint 厘秒的额外倒计时，不论该预警动画是否被播放完毕，
##   旗帜波的僵尸都会在这个 next_wave_countdown_flag_hint 厘秒的倒计时到时后立即生成。"*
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
##   `SPECS["wave"]` 那一条里（本文件只管"时间轴与运镜"）。以前那个
##   `_vertical_offset()` 已搬进表里的 `"offset_ratio"`。
##
## ── "横幅"与"倒计时"是**两件事**，本类只管横幅 ──────────────
##   横幅（本类）：飘 `ANIMATION_CS`。
##   倒计时：`gameplay/battle/wave_director.gd`（`next_wave_countdown_flag_hint`
##   厘秒之后真的生成僵尸）。两者**同时开始、互不等待** —— 业主明确
##   *"不论该动画是否被播放完毕，旗帜波的僵尸都会在这个倒计时到时后立即生成"*。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveBanner = preload("res://ui/wave_banner.gd")
## 引用。

const BigTextBanner = preload("res://ui/big_text_banner.gd")

## 横幅文案的国际化键
const TEXT_KEY := "ui.wave.flag_warning"

# ---------------------------------------------------------------------------
# 时间轴与运镜（⭐ 业主想自己调"飞多快 / 停多久"就改这一段）
# ---------------------------------------------------------------------------
#
# 单位一律**厘秒**。三段的边界：
#   0                      IN_CS      IN_CS+HOLD_CS          ANIMATION_CS
#   |------- 飞入 --------|-- 停留 --|------- 飞出 ---------|
#
# ⚠ 业主的要求是"**极快**地飞入 / 飞出"，因此飞入与飞出只占很短的时间，
#   绝大部分时间停在正中（那才是玩家真正要读的那句话）。

## 预警**动画**的总时长（厘秒）。业主："动画持续大约 5 秒"。
##
## ⚠ 它与 `LevelData.next_wave_countdown_flag_hint`（僵尸真正出场的倒计时）
##   是**两个不同的量**：业主的规格里两者当前都是 500 厘秒，
##   但语义不同（一个是"横幅飘多久"、一个是"什么时候出怪"），
##   因此这里各自定义、不互相引用。
const ANIMATION_CS := 500
## 飞入时长（从屏幕左边缘之外到正中）。
##
## 取 12 厘秒 = 屏幕 4 倍放大下的 0.048 秒真实时间 —— 真的是"唰"地进来。
const SLIDE_IN_CS := 12
## 飞出时长（从正中到屏幕右边缘之外）
const SLIDE_OUT_CS := 12
## 淡入 / 淡出的时长（比位移略长一点，免得"字还没到位就已经全亮了"）
const FADE_IN_CS := 8
const FADE_OUT_CS := 8

## 停留段（= 中间那段完全静止的时间，由上面的常量推出来）
static func hold_cs() -> int:
	return maxi(0, ANIMATION_CS - SLIDE_IN_CS - SLIDE_OUT_CS)

var _banner = null
var _label: Label = null
var _age_cs: int = -1     # -1 = 没在显示
var _in_dx: float = 0.0
var _out_dx: float = 0.0


func setup(screen_ui_layer) -> void:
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
	_label = _banner.make_text(BigTextBanner.WAVE)
	_label.name = "FlagWarningText"
	_label.text = tr(TEXT_KEY)
	# 上下位置由 `SPECS["wave"]` 的 `"offset_ratio"` 决定（业主第 29 轮：纵向偏上 12%，
	# 免得压住画面正中将来可能出现的东西）—— 这里只给"哪一条横幅"。
	_label.position = _banner.center_position_for(_label, BigTextBanner.WAVE)
	_in_dx = _banner.offscreen_left_dx(_label)
	_out_dx = _banner.offscreen_right_dx(_label)


## 显示横幅（**不可跳过**：本类不监听任何输入）
##
## 参数是**僵尸出场倒计时**（`next_wave_countdown_flag_hint`），
## 用来决定"横幅至少飘多久"；实际时长取它与 `ANIMATION_CS` 的较大值。
func show_for(hint_cs: int) -> void:
	if _label == null:
		return
	_age_cs = 0
	_label.text = tr(TEXT_KEY)
	_label.visible = true
	# ⚠ 必须重算一次：`_ready()` 里算的那一份是在窗口尺寸可能还没稳定时取的
	_label.position = _banner.centered_position_with_dx(_label, _in_dx, BigTextBanner.WAVE)
	_in_dx = _banner.offscreen_left_dx(_label)
	_out_dx = _banner.offscreen_right_dx(_label)
	set_physics_process(true)


## 横幅飘多久：以关卡给的预警倒计时为准，但至少要有 `ANIMATION_CS`
## （业主的规格里两者都是 500 厘秒；取较大值保证"大约 5 秒"不会因为
##  关卡把倒计时调短而变成闪一下）。
func duration_for(hint_cs: int) -> int:
	return maxi(ANIMATION_CS, hint_cs)


## 提前收掉横幅（自测用；实机靠时长了结）
func hide_banner() -> void:
	_age_cs = -1
	if _label != null:
		_label.visible = false
	set_physics_process(false)


func _physics_process(_delta: float) -> void:
	if _age_cs < 0:
		return
	_age_cs += 1
	if _age_cs >= ANIMATION_CS:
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
	var frame := motion_at(_age_cs)
	_label.position = _banner.centered_position_with_dx(_label, frame.x, BigTextBanner.WAVE)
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
## 三段（边界见文件头的常量）：
##   1. 飞入：`dx` 从 `from_dx`（屏幕左边缘之外）缓动到 0，同时淡入；
##   2. 停留：`dx = 0`、`alpha = 1`（玩家读那句话的时间）；
##   3. 飞出：`dx` 从 0 缓动到 `to_dx`（屏幕右边缘之外），同时淡出。
##
## ⚠ 纵向**完全不动**：业主明确否掉了上一版"缓缓上升"（*"不够平滑且太机械了"*）。
static func motion_at(age_cs: int, from_dx: float = -600.0, to_dx: float = 600.0) -> Vector2:
	if age_cs < 0:
		return Vector2(from_dx, 0.0)
	if age_cs < SLIDE_IN_CS:
		var t := float(age_cs) / float(maxi(1, SLIDE_IN_CS))
		return Vector2(
			lerpf(from_dx, 0.0, _ease(t)),
			clampf(float(age_cs) / float(maxi(1, FADE_IN_CS)), 0.0, 1.0))
	var out_start := ANIMATION_CS - SLIDE_OUT_CS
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
	var base: Vector2 = _banner.center_position_for(_label, BigTextBanner.WAVE)
	return Vector2(_label.position.x - base.x, _label.modulate.a)
