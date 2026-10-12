extends Node

## **旗帜波的预警横幅**："一大波僵尸正在接近！"（第 29 轮新增）。
##
## ── 业主第 29 轮的规格（原文）────────────────────────────────
##   *"进入旗帜波时，游戏会播放一个「一大波僵尸正在接近」的预警动画
##   （动画持续大约 5 秒，**不可被跳过**），且在动画开始被播放的第一帧同时进行一个
##   next_wave_countdown_flag_hint 厘秒的额外倒计时，不论该预警动画是否被播放完毕，
##   旗帜波的僵尸都会在这个 next_wave_countdown_flag_hint 厘秒的倒计时到时后立即生成。"*
##
## ── 因此"横幅"与"倒计时"是**两件事**，本类只管横幅 ─────────
##   - 横幅：本类。显示**预警动画**的时长（`ANIMATION_CS`），不可跳过。
##   - 倒计时：`gameplay/battle/wave_director.gd`（`next_wave_countdown_flag_hint`
##     厘秒之后真的生成僵尸）。它与横幅**同时开始**，但**互不等待** ——
##     业主明确"不论动画是否播完，倒计时到了就生成"。
##
##   于是这里的 `show_for()` 收到的时长是**动画**的时长，而不是倒计时的时长；
##   两者当前都取自关卡字段（分别是本类的 `ANIMATION_CS` 与
##   `LevelData.next_wave_countdown_flag_hint`），因此调用方传进来的那个值
##   只用来决定"横幅要飘多久"。
##
## ── 显示 ────────────────────────────────────────────────────
##   文本走国际化键（11.1），用屏幕 UI 层的统一字号（`make_label()`）
##   —— 与世界倍数解耦，3/4/5 倍下物理大小一致。
##
## 实现约定：不使用 class_name，一律通过
##   const WaveBanner = preload("res://ui/wave_banner.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 横幅文案的国际化键
const TEXT_KEY := "ui.wave.flag_warning"

## 预警**动画**的时长（厘秒）。业主："动画持续大约 5 秒"。
##
## ⚠ 它与 `LevelData.next_wave_countdown_flag_hint`（僵尸真正出场的倒计时）
##   是**两个不同的量**：业主的规格里两者当前都是 500 厘秒，
##   但语义不同（一个是"横幅飘多久"、一个是"什么时候出怪"），
##   因此这里各自定义、不互相引用。
const ANIMATION_CS := 500

## 字号用屏幕 UI 层的正文大小
const FONT_SIZE := ScreenUiLayer.FONT_SIZE_BODY

## 横幅上下流动的幅度（虚拟像素）：先上浮一点再停住，纯表现
const RISE_PX := 6.0

var _screen_ui = null
var _label: Label = null
var _age_cs: int = -1     # -1 = 没在显示
## 横幅的**基准位置**（没有上浮时的位置）。
## ⚠ 必须记下来：`_physics_process` 每步都会改 `_label.position.y`，
##   若每次都从"当前位置"再减一次，横幅会一路飘出屏幕。
var _base_position := Vector2.ZERO


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	_build_label()
	set_physics_process(false)


func _build_label() -> void:
	if _screen_ui == null:
		return
	_label = _screen_ui.make_label(FONT_SIZE)
	_label.name = "FlagWarning"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.visible = false
	_screen_ui.add_child(_label)
	_center_label()


## 横幅的位置：画面**横向居中、纵向偏上**（三分之一处），
## 这样不会压住画面正中将来可能出现的东西（例如开场动画）。
func _center_label() -> void:
	if _label == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	var size := Vector2(visible_rect.size.x * 0.8, 24.0)
	_label.size = size
	_base_position = Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - size.x) * 0.5),
		roundf(visible_rect.position.y + visible_rect.size.y * 0.32))
	_label.position = _base_position


## 显示横幅 `duration_cs` 厘秒（**不可跳过**：本类不监听任何输入）
func show_for(_duration_cs: int) -> void:
	if _label == null:
		return
	_age_cs = 0
	_label.text = tr(TEXT_KEY)
	_label.visible = true
	_label.modulate = Color(1, 1, 1, 1)
	_center_label()
	set_physics_process(true)


## 提前收掉横幅（自测用；实机靠时长了结）
func hide_banner() -> void:
	_age_cs = -1
	if _label != null:
		_label.visible = false
	set_physics_process(false)


## 横幅飘多久：以关卡给的预警倒计时为准，但至少要有 `ANIMATION_CS`
## （业主的规格里两者都是 500 厘秒；这里取较大值，保证"大约 5 秒"不会因为
##  关卡把倒计时调短而变成闪一下）。
func duration_for(hint_cs: int) -> int:
	return maxi(ANIMATION_CS, hint_cs)


func _physics_process(_delta: float) -> void:
	if _age_cs < 0:
		return
	_age_cs += 1
	if _age_cs >= ANIMATION_CS:
		hide_banner()
		return
	# 淡入（前 20 厘秒）+ 匀速上浮 `RISE_PX`（从基准位置起算，见 `_base_position`）
	var alpha := clampf(float(_age_cs) / 20.0, 0.0, 1.0)
	var progress := float(_age_cs) / float(ANIMATION_CS)
	_label.modulate = Color(1, 1, 1, alpha)
	_label.position = Vector2(
		_base_position.x, roundf(_base_position.y - RISE_PX * progress))


## 现在在显示吗
func is_showing() -> bool:
	return _age_cs >= 0
