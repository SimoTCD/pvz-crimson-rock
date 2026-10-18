extends Node

## **开局动画 "READY... SET... PLANT!"**（第 29 轮新增，路线图 E3 的一部分）。
##
## ── 业主第 29 轮的规格（原文）────────────────────────────────
##   *"首先，当玩家选完植物卡后，游戏会播放一个「READY... SET... PLANT!」的小动画
##   （总共持续大约 1.5 秒，玩家可以跳过该动画），该动画结束后，游戏正式开始。
##   游戏正式开始后，在经过了 next_wave_countdown_first_wave*(1-难度系数) 厘秒之后，
##   进入第一波。"*
##
## ── 演出规格（业主第 29 轮验收后调整，见 `ui/big_text_banner.gd` 的 `SPECS` 表）──
##   * 字号**放大**、字重 **black**、颜色**纯红**、**外描边更粗**；
##   * **没有渐变**：三个词都是**直接出现、直接消失**（硬切）；
##   * `READY` 与 `SET` **一样大**，`PLANT!` **更大**。
##
##   ⚠ 第 41 轮（续 3）起，三个词**各自有一条独立的外观**（`READY` / `SET` / `PLANT`）：
##     本文件只负责"第几个词用哪一条外观、什么时候显示"，具体字号 / 描边 / 颜色 /
##     位置都在 `ui/big_text_banner.gd` 的 `SPECS` 表里改。
##
##   因此本类的时间轴是"离散的"：每个词只在一段固定的厘秒区间里可见，
##   区间之外**根本不显示**（不是透明度渐变）。这样也顺带满足了
##   "突变/消失"的观感要求。
##
##   ⭐ 第 48 轮起，每个词的"显示多久 / 隐藏多久"**各自独立**（业主的规格：
##   ready 显示 45 / 隐藏 20，set 显示 40 / 隐藏 20，plant 显示 70 / 隐藏 0），
##   总时长**由这些数自己推出来**（最后一个词显示结束 = 动画结束），
##   不再有 `TOTAL_CS` 这样的总时长常量。改时长只改下面那两张逐词的表。
##
## ── 玩家怎么跳过（第 31 轮改成"只认鼠标"，第 32 轮修好）──────
##   业主第 31 轮明确：*"把目前的空格键的功能从跳过开场的 ready set plant 动画
##   改成暂停游戏，跳过 ready set plant 动画不再受键盘控制，而是玩家点击屏幕任意位置时跳过。"*
##
##   因此这里**只处理鼠标点击**：屏幕任意位置按左键或右键都跳过。
##   键盘（空格 / 回车 / ESC）不再跳过它 —— 其中空格与 ESC 由 `Battle` 拿去做暂停。
##
##   ⚠ **第 32 轮修的真 bug（业主："点击鼠标可以不让这个动画卡住玩家操作，但是
##     ready set plant 动画本身依然正常播放，没有被跳过"）**：
##     本类原先走 `_unhandled_input`，而 `Battle._input()` 在**点草坪**那条路上会
##     调 `get_viewport().set_input_as_handled()` —— 于是点击**永远传不到这里**，
##     动画照旧播完。现在跳过改由 `Battle._input()` **最前面**统一处理
##     （见 `Battle._skip_ready_animation_if_playing()`），本类的 `_unhandled_input`
##     只作为兜底（万一将来有谁绕开了 Battle 的入口）。
##
##   ⚠ 无头自测里没有输入事件，因此本类在 `--headless` 下**自动跳过**（见 `_ready()`）：
##   否则一局游戏会平白多等 1.5 秒，而且"还没开始"的状态会干扰自测。
##   命令行传 `-- --wait-ready` 可以强制保留这个动画（用来验证它本身）。
##
## 实现约定：不使用 class_name，一律通过
##   const ReadySetPlant = preload("res://gameplay/battle/ready_set_plant.gd")
## 引用。

const BigTextBanner = preload("res://ui/big_text_banner.gd")

## 三个词的国际化键（顺序 = 出场顺序）
const WORD_KEYS: Array[String] = [
	"ui.lifecycle.ready",
	"ui.lifecycle.set",
	"ui.lifecycle.plant",
]

# ---------------------------------------------------------------------------
# 时间轴（⭐ 业主想改"每个词停留多久 / 词与词之间空多久"就改这一段）
# ---------------------------------------------------------------------------
#
# 单位一律**厘秒**（1 物理步 = 1 厘秒，见 4.8）。
#
# 第 48 轮起，**每个词的显示 / 隐藏时长各自独立**（业主的规格）：
# 不再是"三个词共用一对常量"，而是各写各的。
#
#   0            45          65          105         125                 195
#   |   READY    |           |    SET    |           |      PLANT!       |
#   |<  显示 45  >|< 隐藏 20 >|< 显示 40  >|< 隐藏 20 >|<     显示 70      >|
#
# 总时长 = **最后一个词显示结束的那一刻** = 195 厘秒（见 `total_cs()`）。
# 业主明确："当最后一个词（plant）显示的时间结束后，这个演出动画结束"
# —— 因此最后一个词后面的"隐藏"时长（0）**不计入**总时长。

## 每个词的**显示**时长（下标 = 第几个词，顺序同 `WORD_KEYS`）。
## 业主第 48 轮：ready 45 / set 40 / plant 70。
const WORD_SHOW_CS: Array[int] = [45, 40, 70]
## 每个词的**隐藏**时长（两个词之间的空白；最后一个词的隐藏时长**不计入总时长**）。
## 业主第 48 轮：ready 后 20 / set 后 20 / plant 后 0。
const WORD_HIDE_CS: Array[int] = [20, 20, 0]

## 每个词从第几厘秒开始显示（= 前面所有词的"显示 + 隐藏"之和）
static func word_start_cs(index: int) -> int:
	var start := 0
	for i in maxi(0, index):
		start += _show_cs_of(i) + _hide_cs_of(i)
	return start


## 整个动画的总时长（厘秒）= 最后一个词**显示结束**的那一刻。
##
## ⚠ 这里刻意**不再有** `TOTAL_CS` 常量（业主第 48 轮）：总时长由上面两张表
##   自己推出来，改任何一个词的时长都会自动改总时长。
static func total_cs() -> int:
	var last := WORD_KEYS.size() - 1
	return word_start_cs(last) + _show_cs_of(last)


## 第 `index` 个词的显示时长（越界时按 0 处理，避免手工改表写短了就崩）
static func _show_cs_of(index: int) -> int:
	if index < 0 or index >= WORD_SHOW_CS.size():
		return 0
	return WORD_SHOW_CS[index]


## 第 `index` 个词的隐藏时长（同上）
static func _hide_cs_of(index: int) -> int:
	if index < 0 or index >= WORD_HIDE_CS.size():
		return 0
	return WORD_HIDE_CS[index]

## 每个词用**哪一条外观**（代号见 `ui/big_text_banner.gd` 的 `SPECS` 表）。
##
## `PLANT!` 用 `PLANT` 那一条 —— 业主："ready 和 set 的字号一样，plant 的字号更大一些"。
## ⚠ 三个词现在**各自独立**：想让 SET 和 READY 长得不一样，改表里 `SET` 那一条即可，
##   这里**不用动**（这里只决定"第几个词用哪一条外观"）。
const WORD_IDS: Array[String] = [
	BigTextBanner.READY,
	BigTextBanner.SET,
	BigTextBanner.PLANT,
]

## 动画播放完了（或者是被跳过了）-> 游戏正式开始
signal finished

var _banner = null
var _labels: Array[Label] = []
var _elapsed_cs: int = -1     # -1 = 还没开始
var _skipped: bool = false


## 由 Battle 调用。`screen_ui_layer` 必须是已经建好的屏幕 UI 层。
func setup(screen_ui_layer) -> void:
	_banner = BigTextBanner.new()
	_banner.name = "BigText"
	_banner.setup(screen_ui_layer)
	add_child(_banner)


func _ready() -> void:
	set_physics_process(true)
	_build_labels()
	_elapsed_cs = 0
	# 无头（`--headless`）时自动跳过：没有输入事件可以"按键跳过"，
	# 而且一局游戏不该因为一个纯表现动画而卡在开始之前。
	# 传 `--wait-ready` 可以强制保留它（用于验证动画本身）。
	if _auto_skip_in_headless() and not _arg_present("--wait-ready"):
		skip()


func _build_labels() -> void:
	if _banner == null:
		return
	for index in WORD_KEYS.size():
		var label: Label = _banner.make_text(WORD_IDS[index])
		label.name = "Word%d" % index
		label.text = tr(WORD_KEYS[index])
		label.position = _banner.center_position_for(label, WORD_IDS[index])
		_labels.append(label)


## 保留这个动画吗（只有 `--wait-ready` 时才保留，见 `_ready()`）
func _auto_skip_in_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _physics_process(_delta: float) -> void:
	if _elapsed_cs < 0:
		return
	_elapsed_cs += 1
	if _elapsed_cs >= total_cs():
		skip()
		return
	_refresh_visible_word()


## 按"第几厘秒"决定显示哪一个词 —— **硬切**，不做任何透明度渐变。
##
## 三个词的区间互不重叠，区间之间是"什么都不显示"的空白：
## 正是业主说的"都是直接出现、突变/消失"。
func _refresh_visible_word() -> void:
	var showing := _visible_index_at(_elapsed_cs)
	for index in _labels.size():
		_labels[index].visible = (index == showing)
		# 位置每帧重算：窗口比例变化（expand）时要保持居中
		_labels[index].position = _banner.center_position_for(_labels[index], WORD_IDS[index])


## 第 `cs` 厘秒时该显示第几个词（没有则返回 -1）。抽成静态函数便于自测直接验时间轴。
##
## ⚠ 第 48 轮起每个词的显示时长**各不相同**（`WORD_SHOW_CS` 一张逐词的表），
##   因此这里不再有"显示时长"这个统一量 —— 只问"这一厘秒落没落在第几个词的区间里"。
static func _visible_index_at(cs: int) -> int:
	for index in WORD_KEYS.size():
		var start := word_start_cs(index)
		if cs >= start and cs < start + _show_cs_of(index):
			return index
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if _elapsed_cs < 0:
		return
	# 第 31 轮：**只认鼠标**（键盘的空格/ESC 已经交给"暂停"了，见文件头）
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed:
			skip()
			# ⚠ 第 32 轮：**不能在这里假设 `get_viewport()` 还活着** ——
			#   业主报的闪退就是"某个流程把当前场景从树上摘下来之后又去调
			#   `get_viewport()`"（见 Battle._handle_ui_input 的说明）。
			#   本节点自己一定在树上，但这条守卫让教训留在代码里。
			var viewport := get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()


## 跳过（或正常播完）：把文字收掉并发信号。重复调用无效。
##
## ⚠ 第 32 轮起是**公开入口**（`Battle` 在"玩家点屏幕任意位置"时直接调它）：
##   走 `_unhandled_input` 的那条路会被"点草坪"的 `set_input_as_handled()` 吃掉，
##   因此不能只靠它（这就是业主看到的"动画没有跳过"）。
func skip() -> void:
	if _elapsed_cs < 0:
		return
	_elapsed_cs = -1
	_skipped = true
	for label in _labels:
		label.visible = false
	finished.emit()
	# 动画结束后本节点没有别的事可做；停掉每物理步的回调更省
	# （PROJECT_RULES 的性能要求）。
	set_physics_process(false)


## 是不是被跳过的（调试读数与自测用）
func was_skipped() -> bool:
	return _skipped


## 还在播吗
func is_playing() -> bool:
	return _elapsed_cs >= 0


## 当前该显示第几个词（-1 = 空白；跳过后返回 -1）
func visible_word_index() -> int:
	if _elapsed_cs < 0:
		return -1
	return _visible_index_at(_elapsed_cs)


func _arg_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)
