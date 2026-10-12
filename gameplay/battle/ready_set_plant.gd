extends Node

## **开局动画 "READY... SET... PLANT!"**（第 29 轮新增，路线图 E3 的一部分）。
##
## ── 业主第 29 轮的规格（原文）────────────────────────────────
##   *"首先，当玩家选完植物卡后，游戏会播放一个「READY... SET... PLANT!」的小动画
##   （总共持续大约 1.5 秒，玩家可以跳过该动画），该动画结束后，游戏正式开始。
##   游戏正式开始后，在经过了 next_wave_countdown_first_wave*(1-难度系数) 厘秒之后，
##   进入第一波。"*
##
##   因此本类只做一件事：**数满 150 厘秒就发 `finished`**，
##   让 `wave_director.begin()` 从那一刻起开始算首波倒计时。
##
## ── 玩家怎么跳过 ────────────────────────────────────────────
##   鼠标左/右键、空格、回车、ESC 都可以；跳过等于"立刻数满"。
##   ⚠ 无头自测里没有输入事件，因此本类在 `--headless` 下**自动跳过**（见 `_ready()`）：
##   否则一局游戏会平白多等 1.5 秒，而且"还没开始"的状态会干扰自测。
##   命令行传 `-- --wait-ready` 可以强制保留这个动画（用来验证它本身）。
##
## ── 显示 ────────────────────────────────────────────────────
##   文本走国际化键（11.1），用屏幕 UI 层的统一字号（`make_label()`），
##   因此文字与世界倍数解耦、在 3/4/5 倍下物理大小一致。
##
## 实现约定：不使用 class_name，一律通过
##   const ReadySetPlant = preload("res://gameplay/battle/ready_set_plant.gd")
## 引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 三个词的国际化键（顺序 = 出场顺序）
const WORD_KEYS: Array[String] = [
	"ui.lifecycle.ready",
	"ui.lifecycle.set",
	"ui.lifecycle.plant",
]

## 整个动画的总时长（厘秒）。业主："总共持续大约 1.5 秒"。
const TOTAL_CS := 150

## 每个词"淡入"的时长；每个词显示到下一个词出现之前。
## 三个词平均分 150 厘秒 -> 每 50 厘秒换一个词，与"总共 1.5 秒"完全对应。
const WORD_INTERVAL_CS := 50

## 字号用屏幕 UI 层的**正文**大小（比调试读数大，玩家一眼能看到）
const FONT_SIZE := ScreenUiLayer.FONT_SIZE_BODY

## 动画播放完了（或者是被跳过了）-> 游戏正式开始
signal finished

var _screen_ui = null
var _label: Label = null
var _elapsed_cs: int = -1     # -1 = 还没开始
var _skipped: bool = false


## 由 Battle 调用。`screen_ui_layer` 必须是已经建好的屏幕 UI 层
## （本类会把文字标签加进它里面）。
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	set_physics_process(true)
	_build_label()
	_elapsed_cs = 0
	# 无头（`--headless`）时自动跳过：没有输入事件可以"按键跳过"，
	# 而且一局游戏不该因为一个纯表现动画而卡在开始之前。
	# 传 `--wait-ready` 可以强制保留它（用于验证动画本身）。
	if _auto_skip_in_headless() and not _arg_present("--wait-ready"):
		_skip()


func _build_label() -> void:
	if _screen_ui == null:
		return
	_label = _screen_ui.make_label(FONT_SIZE)
	_label.name = "LifecycleText"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.visible = false
	_screen_ui.add_child(_label)
	_center_label()


## 把标签放在画面正中（虚拟画布坐标；可见范围随窗口比例变化，因此每帧按实际值居中）
func _center_label() -> void:
	if _label == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	var size := Vector2(visible_rect.size.x * 0.6, 24.0)
	_label.size = size
	_label.position = Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - size.x) * 0.5),
		roundf(visible_rect.position.y + (visible_rect.size.y - size.y) * 0.5))


## 保留这个动画吗（只有 `--wait-ready` 时才保留，见 `_ready()`）
func _auto_skip_in_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _physics_process(_delta: float) -> void:
	if _elapsed_cs < 0:
		return
	_elapsed_cs += 1
	if _elapsed_cs >= TOTAL_CS:
		_skip()
		return
	_refresh_text()


func _unhandled_input(event: InputEvent) -> void:
	if _elapsed_cs < 0:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		var code := key_event.physical_keycode
		if code == KEY_SPACE or code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_ESCAPE:
			_skip()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed:
			_skip()
			get_viewport().set_input_as_handled()


## 跳过（或正常播完）：把文字收掉并发信号。重复调用无效。
func _skip() -> void:
	if _elapsed_cs < 0:
		return
	_elapsed_cs = -1
	_skipped = true
	if _label != null:
		_label.visible = false
	finished.emit()
	# 动画结束后本节点没有别的事可做；留着一个空节点也无害，
	# 但直接停掉"每物理步"的回调更省（PROJECT_RULES 的性能要求）。
	set_physics_process(false)


## 当前该显示哪个词（第 0 / 1 / 2 个），以及它的透明度
func _refresh_text() -> void:
	if _label == null:
		return
	var index: int = clampi(_elapsed_cs / WORD_INTERVAL_CS, 0, WORD_KEYS.size() - 1)
	_label.text = tr(WORD_KEYS[index])
	# 每个词在自己的那 50 厘秒里做一次短促的淡入 + 轻微放大（纯表现，不影响时序）
	var within: float = float(_elapsed_cs - index * WORD_INTERVAL_CS) / float(WORD_INTERVAL_CS)
	var alpha := clampf(within * 4.0, 0.0, 1.0)
	var scale_amount := 1.0 + 0.25 * (1.0 - alpha)
	_label.visible = true
	_label.modulate = Color(1, 1, 1, alpha)
	_label.pivot_offset = _label.size * 0.5
	_label.scale = Vector2(scale_amount, scale_amount)


## 是不是被跳过的（调试读数与自测用）
func was_skipped() -> bool:
	return _skipped


## 还在播吗
func is_playing() -> bool:
	return _elapsed_cs >= 0


func _arg_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)
