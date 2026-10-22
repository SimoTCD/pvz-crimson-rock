extends RefCounted

## **按键提示**（第 59 轮新增）：在按钮上标出"按哪个键能操作它"。
##
## 业主的规格（原文）：
## > *"自正式开始游戏起，应当在所有的地方都加上按键提示（黑色外描边，白色字体，burbank样式，
## > 悬浮在按钮自身的上层）：常规植物卡（数字键12345……，大键盘或小键盘皆可）列表的右边、
## > 奇兵植物卡的左边（QWERT……）、叶绿素按钮的左边（显示F键即可，不用显示鼠标中键，
## > 但是鼠标中键应当依然可以正常工作）、慢动作和倍速按钮的右下角、铲子按钮的右下角。
## > 这些按键提示的字号大小应当可以被分别指定（其中常规植物卡的按键提示的字号共用一个常量，
## > 奇兵植物卡的按键提示的字号共用一个常量，慢动作和倍速按钮的按键提示的字号共用一个常量，
## > 其余各自是一个）。按键提示功能应当可以在设置-辅助功能中开启或关闭。"*
##
## ── 为什么要抽成独立的一个文件 ────────────────────────────────
## 提示要画在**五个不同的地方**（两列植物卡、叶绿素、慢动作/倍速、铲子），
## 而它们分属四个不同的控件文件。若各写一份，就会出现"五份字号规则"、
## "五份描边颜色"—— 那正是本工程最忌讳的散落。
## 因此这里给出**唯一实现**：字号常量、画法、开关判据都在这里，
## 各控件只负责"在什么位置画什么字"。
##
## ── 画法 ──────────────────────────────────────────────────────
## * **字体**：`Fonts.STYLE_BURBANK_BIG`（业主要求的"burbank样式"）；
## * **颜色**：白色字 + **黑色外描边**；
## * **层级**：画在**按钮之上**（各控件在自己的 `_draw()` 末尾调它，
##   那个位置天然在按钮图形之后）。
##
## 实现约定：不使用 class_name，一律通过
##   const KeyHints = preload("res://core/key_hints.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const TextDraw = preload("res://core/text_draw.gd")
const GameSettings = preload("res://core/game_settings.gd")

## ── **字号常量**（第 59 轮：业主要求"可以被分别指定"）────────────
##
## | 用途 | 常量 | 说明 |
## |---|---|---|
## | 常规植物卡 | `SIZE_REGULAR_CARD` | **数字键 1~9**（大键盘 / 小键盘都认） |
## | 奇兵植物卡 | `SIZE_SPECIAL_CARD` | **Q W E R T** |
## | 慢动作 / 倍速 | `SIZE_SPEED` | 两者**共用一个**（业主要求） |
## | 叶绿素 | `SIZE_PLANT_FOOD` | 只显示 `F` |
## | 铲子 | `SIZE_SHOVEL` | `D` |
##
## ⚠ 这些是**设计像素**（会再乘 GUI 缩放，见各控件的 `_fs()` 口径）。
const SIZE_REGULAR_CARD := 8
const SIZE_SPECIAL_CARD := 8
const SIZE_SPEED := 7
const SIZE_PLANT_FOOD := 8
const SIZE_SHOVEL := 8

## 提示文字的**颜色**（白字）与**描边**（黑）
const COLOR_TEXT := Color(1.0, 1.0, 1.0, 1.0)
const COLOR_OUTLINE := Color(0.0, 0.0, 0.0, 0.9)

## ── 键位表 ────────────────────────────────────────────────────

## 常规植物卡的键位（**下标 0 起** = 第 1 张卡）。
## ⚠ 大键盘（`1`~`9`）与小键盘（小键盘 1~9）**都认**（业主明确要求），
##   因此这里只标"1"~"9"，两个键盘共用同一套标法。
const REGULAR_KEYS: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]

## 奇兵植物卡的键位（**下标 0 起** = 第 1 张卡）。
##
## ⚠ **不是连续的 A B C …** —— 必须是 `Q W E R T` 那一段（业主第 59 轮指定的）。
##   ⚠ 因此**不能**用 "KEY_A + 下标" 那种算法换算 —— 那样会撞上 `D`（铲子）、
##   `S`（慢动作）、`V`（倍速）、`F`（叶绿素）这些已经有主的键。
##   换算用 `special_key_code()`（显式查表）。
const SPECIAL_KEYS: Array[String] = ["Q", "W", "E", "R", "T", "Y", "U", "I", "O"]

## 叶绿素（`F`）与铲子（`D`）的键位
const PLANT_FOOD_KEY := "F"
const SHOVEL_KEY := "D"
## 慢动作（`S`）与倍速（`V`）的键位
const SLOW_KEY := "S"
const FAST_KEY := "V"


## ── 入口 ──────────────────────────────────────────────────────

## **战斗层引用**（可空；由 `Battle._build_nodes()` 注入，`bind_battle()`）。
##
## ⚠ **为什么提示显示要问战斗层**：业主第 64 轮追加要求 ——
##   *"游戏开始前，所有上述快捷键应当一律隐藏（即使玩家设置了显示快捷键），
##   快捷键应当只从关卡正式开始起开始被展示。"*
##   "关卡正式开始没有开始"这件事的**唯一真相**是 `Battle.prebattle_active()`
##   （开场演出 + 选卡界面那整段），因此提示的显隐也必须问它 ——
##   **不要在这里自己记一份"到点了没"**，那份状态一定会和战斗层走散。
static var _battle = null


## 由 `Battle._build_nodes()` 注入自己（只用来问 `prebattle_active()`）。
static func bind_battle(battle_ref) -> void:
	_battle = battle_ref


## **关卡正式开始了吗**（`battle_ref` 没接时按"已经正式开始"算）。
##
## 没有战斗层时（主菜单 / 无头自测直接实例化某个控件）返回 true ——
## 那种场景下"局前"这个概念根本不存在，按已开始处理才合理。
static func _battle_started() -> bool:
	if _battle == null or not is_instance_valid(_battle):
		return true
	if not _battle.has_method("prebattle_active"):
		return true
	return not bool(_battle.prebattle_active())


## **屏幕上那行提示要不要画**（第 64 轮：三态的第一维）。
##
## | `key_hints_mode` | 含义 | 本函数 |
## |---|---|---|
## | 0 | 显示且启用（缺省） | **true** |
## | 1 | 隐藏但启用 | false |
## | 2 | 隐藏且禁用 | false |
##
## ⚠ 与 `shortcuts_enabled()` 是**两个独立的维度** ——
##   "隐藏但启用"这一档就是"提示不画、但键还能用"。
## ⚠ **关卡正式开始之前一律 false**（业主第 64 轮追加要求，见 `_battle_started()`）：
##   即使玩家设成"显示且启用"，开场演出与选卡界面期间也不画 ——
##   因为那些时段玩家根本还没开始操作，看"按 1 选卡"没有意义。
static func visible() -> bool:
	if not _battle_started():
		return false
	return GameSettings.key_hints_mode != GameSettings.KEY_HINTS_HIDE_ENABLED \
		and GameSettings.key_hints_mode != GameSettings.KEY_HINTS_HIDE_DISABLED


## **快捷键本身还有没有用**（第 64 轮：三态的第二维）。
##
## | `key_hints_mode` | 含义 | 本函数 |
## |---|---|---|
## | 0 | 显示且启用（缺省） | **true** |
## | 1 | 隐藏但启用 | **true** |
## | 2 | 隐藏且禁用 | **false** |
##
## 唯一读取点是 `gameplay/battle/battle.gd::_shortcuts_enabled()`：
## 关掉之后 `1 2 3` / `Q W E R` / `D` / `F` / `S` / `V` **全部不响应**
## （`ESC` / 空格 暂停**不受影响** —— 那是"暂停"，不是快捷键）。
static func shortcuts_enabled() -> bool:
	return GameSettings.key_hints_mode != GameSettings.KEY_HINTS_HIDE_DISABLED


## **按键提示功能开着吗**（第 59 轮留下的旧入口）。
##
## ⚠ 第 64 轮起它**等价于 `visible()`**（"画不画提示"这件事）。
##   旧代码（`ui/seed_pack.gd`）调它，新代码请直接调 `visible()`。
##   ⚠ 它**不**代表"快捷键有没有用" —— 那是 `shortcuts_enabled()`。
static func enabled() -> bool:
	return visible()


## **在某个矩形旁边画一个按键提示**（通用落点）。
##
## `canvas` = 画到哪（各控件传自己）；`font` = 用哪个字体（传 null = 本类自己取）；
## `text` = 提示文字（例如 `"1"` / `"Q"` / `"F"`）。
##
## `align` 决定提示**相对 `anchor_rect` 的位置**：
## * `ALIGN_LEFT_OF` —— 画在矩形**左边**（奇兵卡、叶绿素用这个）；
## * `ALIGN_RIGHT_OF` —— 画在矩形**右边**（常规植物卡用这个）；
## * `ALIGN_BOTTOM_RIGHT` —— 画在矩形的**右下角**（慢动作/倍速、铲子用这个）。
##
## `offset` = 额外的间距（虚拟像素）。
## `k` = **GUI 缩放倍率**（各控件的 `_k()`；描边宽度按它取整）。
static func draw_hint(canvas: CanvasItem, font: Font, text: String, anchor_rect: Rect2,
		align: int, size: int, k: float = 1.0,
		offset: Vector2 = Vector2.ZERO) -> void:
	if canvas == null or text == "" or not enabled():
		return
	var draw_font := font
	if draw_font == null:
		draw_font = Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if draw_font == null:
		return
	var text_size := draw_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var pos := Vector2.ZERO
	match align:
		ALIGN_LEFT_OF:
			# 画在矩形左边（文字右边缘贴着矩形的左边缘）
			pos = Vector2(anchor_rect.position.x - text_size.x - offset.x,
				anchor_rect.get_center().y - text_size.y * 0.5)
		ALIGN_RIGHT_OF:
			# 画在矩形右边（文字左边缘贴着矩形的右边缘）
			pos = Vector2(anchor_rect.end.x + offset.x,
				anchor_rect.get_center().y - text_size.y * 0.5)
		ALIGN_BOTTOM_RIGHT:
			# 画在矩形的**右下角**（贴着右下，向上排）
			pos = Vector2(anchor_rect.end.x - text_size.x - offset.x,
				anchor_rect.end.y - text_size.y - offset.y)
		_:
			pos = anchor_rect.position
	# 描边宽度 = 1 虚拟像素（与工程其它描边同一口径）
	var outline := maxi(1, int(round(k)))
	TextDraw.draw(canvas, draw_font, text, pos, size, COLOR_TEXT, outline, COLOR_OUTLINE)


## 提示的**三种对齐方式**
const ALIGN_LEFT_OF := 0
const ALIGN_RIGHT_OF := 1
const ALIGN_BOTTOM_RIGHT := 2


## **常规植物卡第 `index` 张的提示文字**（`"1"` / `"2"` ……）。
##
## ⚠ 卡槽比键位多时返回空串（没有对应的键就不画提示）。
static func regular_card_key(index: int) -> String:
	if index < 0 or index >= REGULAR_KEYS.size():
		return ""
	return REGULAR_KEYS[index]


## **奇兵植物卡第 `index` 张的提示文字**（`"Q"` / `"W"` ……）。
static func special_card_key(index: int) -> String:
	if index < 0 or index >= SPECIAL_KEYS.size():
		return ""
	return SPECIAL_KEYS[index]


## **某个字母对应的物理键码**（`"Q"` -> `KEY_Q`；不认识返回 0）。
##
## ⚠ **显式查表**，不是 "KEY_A + 下标" —— 键位表是 `Q W E R T …`，
##   那种算法会撞上 `D` / `S` / `V` / `F` 这些已经有主的键。
static func special_key_code(letter: String) -> int:
	match letter:
		"Q": return KEY_Q
		"W": return KEY_W
		"E": return KEY_E
		"R": return KEY_R
		"T": return KEY_T
		"Y": return KEY_Y
		"U": return KEY_U
		"I": return KEY_I
		"O": return KEY_O
		_:
			return 0


## **某个物理键码对应第几张奇兵卡**（1 起；不是奇兵键时返回 0）。
static func special_slot_of_key(physical_keycode: int) -> int:
	for index in SPECIAL_KEYS.size():
		if special_key_code(SPECIAL_KEYS[index]) == physical_keycode:
			return index + 1
	return 0


