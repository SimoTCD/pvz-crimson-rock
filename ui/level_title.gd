extends Control

## **关卡名称 + 难度**（第 60 轮新增）。
##
## ── 业主第 60 轮的规格（原文要点）────────────────────────────
##   * 关卡名称（**白字黑外描边**）与难度（**黑描边**，颜色由难度指定：
##     简单 = 绿、普通 = 黄、困难 = 红）显示在**屏幕上方空白处**、**距上边缘
##     一定距离**、**水平居中**，形如 `第 1-1 关  (简单)`；
##   * **游戏正式开始前隐藏**；正式开始后（READY SET PLANT 播完）一起显示；
##   * 关卡名称文本**由语言文件指定**：
##     - 冒险模式：中文 `第 %s 关`、英文 `Level %s`，`%s` 由关卡 id 生成
##       （`_` → `-`、数字原样保留、`tutorial` → 语言文件指定字符串）；
##     - 关卡可显式指定**用自定义的名称覆盖整个显示**（自定义名称原则上受
##       语言文件控制；缺省 false）—— 对应 `LevelData.custom_name`；
##     - **其余模式**暂用默认规则：**直接把关卡 id 原生地显示**。
##
## ── "是不是冒险模式"怎么判 ──────────────────────────────────
##   看 `Battle.campaign`（`core/data/campaign_data.gd` 的那张关卡表）**是不是
##   被注入了**：主菜单的"开始冒险"会注入它，无头自测 / 调试入口不注入。
##   目前只有冒险模式有关卡表（见 `campaign_data.gd` 文件头），因此
##   "有表" 与 "冒险模式" 当前是同一件事；将来到别的模式也有表时再改这里。
##
## ── 颜色只有一处说了算 ────────────────────────────────────
##   难度的三色取自 `core/difficulty.gd`（`COLOR_EASY/NORMAL/HARD`，
##   第 57 轮业主指定），界面不自己写色值。
##
## 实现约定：不使用 class_name，一律通过
##   const LevelTitle = preload("res://ui/level_title.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）
const TextDraw = preload("res://core/text_draw.gd")
## 按墨迹量宽度（两段文字拼起来要整体居中，见 `_draw()`）
const TextMetrics = preload("res://core/text_metrics.gd")
## GUI 缩放的唯一入口（第 39 轮）
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## 难度的唯一清单（颜色与显示名都在它里面）
const Difficulty = preload("res://core/difficulty.gd")

## 字号（设计像素）。**可调**
const FONT_SIZE := 8
## 外描边宽度（设计像素）。**可调**
const OUTLINE := 2
## 距屏幕上边缘的距离（设计像素）—— 业主的"距上边缘一定距离"。**可调**
##
## ⚠ 不能更小：左上角是阳光 HUD（`ui/sun_hud.gd` 的 `MARGIN = 4`），
##   右上角是三个按钮（预留区 8~26）。本控件画在**中间**，不抢它们的位置。
const TOP_MARGIN := 6.0
## 关卡名与难度名之间的间距（设计像素）—— 规格示例 `第 1-1 关  (简单)` 里
## 那两个空格的视觉等价物。**可调**
const NAME_DIFF_GAP := 5.0
## 本控件下方给别的东西（波次进度条）留的间距（设计像素）。
## 波次条用它 + 上面的 `TOP_MARGIN` + 文字块高度算自己的位置。**可调**
const TITLE_GAP := 3.0

## 关卡名的颜色：**白**（业主指定）
const COLOR_NAME := Color(1, 1, 1)
## 外描边颜色：**黑**（业主指定"黑外描边"）
const COLOR_OUTLINE := Color(0, 0, 0, 1)

## 冒险模式的关卡名格式（业主：中文"第 %s 关"、英文"Level %s"）
const KEY_NAME_FORMAT := "ui.level.name_format"
## 关卡 id 里 `tutorial` 这个词的替换词（业主："tutorial→语言文件指定字符串"）
const KEY_TUTORIAL_WORD := "ui.level.tutorial_word"

## 取不到字体时的行盒兜底（设计像素，按 8 号字估的）
const FALLBACK_LINE_BOX := 12.0

## 屏幕 UI 层（注入；为 null 时按 100% 缩放画）
var _screen_ui = null
## 本关数据（`core/data/level_data.gd`）
var _level = null
## 这一局的关卡表（`core/data/campaign_data.gd`；null = 不是从关卡表进来的）
var _campaign = null
## 关卡名那段（白字）
var _name_text := ""
## 难度那段（难度色）
var _diff_text := ""


## 必须在 add_child() 之前调用。
func setup(level, campaign, screen_ui_layer) -> void:
	_level = level
	_campaign = campaign
	_screen_ui = screen_ui_layer
	_refresh_text()


func _ready() -> void:
	# 不接收鼠标（它是纯显示；点击要穿到底下的东西）
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# **游戏正式开始前隐藏**（`reveal()` 才显示，由 `Battle` 在
	# READY SET PLANT 播完时调，见 `gameplay/battle/battle.gd`）
	visible = false
	get_viewport().size_changed.connect(_layout)
	_layout()


## **游戏正式开始了** -> 把标题显示出来（`Battle._on_ready_set_plant_finished()` 调）。
func reveal() -> void:
	# 难度在这一刻重读一次：它在本局开始时就锁定了（`active_difficulty()`），
	# 但"锁定"发生在 `_setup_level()`，比本控件建出来还早 —— 重新读一次最稳妥。
	_refresh_text()
	visible = true
	queue_redraw()


func is_revealed() -> bool:
	return visible


## 重新算两段文字（setup / reveal / 语言切换时）
func _refresh_text() -> void:
	if _level == null:
		_name_text = ""
		_diff_text = ""
		return
	_name_text = display_name(_level, _campaign)
	_diff_text = "(%s)" % Difficulty.display_name(_active_difficulty())


## 这一局实际生效的难度（`LevelData.active_difficulty()` 是唯一读取入口；
## 关卡不是 LevelData / 没有那个方法时按普通难度兜底）。
func _active_difficulty():
	if _level != null and _level.has_method("active_difficulty"):
		return _level.active_difficulty()
	return Difficulty.NORMAL


# ---------------------------------------------------------------------------
# 关卡名的生成规则（静态，无头自测直接喂数据断言）
# ---------------------------------------------------------------------------

## **这一关的关卡名显示成什么**（规则见文件头，三种模式按优先级排）：
##   1. 关卡声明了 `custom_name`（且 `name_key` 非空）-> **整段覆盖**成
##      语言文件里那个键的译文（业主："若为true，覆盖整个关卡名称的显示"）；
##   2. 有关卡表（= 冒险模式）-> `第 %s 关` / `Level %s`，`%s` 见 `id_token()`；
##   3. 其余 -> **原始 id 原样显示**（业主的默认规则）。
static func display_name(level, campaign) -> String:
	if level == null:
		return ""
	var id_text := ""
	if "id" in level:
		id_text = String(level.id)
	if id_text == "":
		return ""
	# ① 自定义名称（缺省 false；`name_key` 空着时这条不生效，退回下面的规则）
	var custom := false
	if "custom_name" in level:
		custom = bool(level.custom_name)
	if custom:
		var key := ""
		if "name_key" in level:
			key = String(level.name_key)
		if key != "":
			return TranslationServer.translate(key)
	# ② 冒险模式（本局是从关卡表里进来的）
	if campaign != null:
		return TranslationServer.translate(KEY_NAME_FORMAT) % id_token(id_text)
	# ③ 其余模式：默认规则 = 原始 id 原生显示
	return id_text


## **关卡 id -> 关卡名里的那段文本**（冒险模式的 `%s`）。
##
## 规则（业主第 60 轮）：`_` → `-`、数字原样保留、`tutorial` → 语言文件指定的词。
## 实现 = 按下划线切成段，逐段翻译（只有 `tutorial` 这一段要换词），再用 `-` 接起来。
##   `1_1`        -> `1-1`        （数字原样）
##   `tutorial_1` -> `教程-1`     （zh）/ `Tutorial-1`（en）
static func id_token(id_text: String) -> String:
	if id_text == "":
		return ""
	var parts := id_text.split("_")
	var out := PackedStringArray()
	for part in parts:
		if part == "tutorial":
			out.append(TranslationServer.translate(KEY_TUTORIAL_WORD))
		else:
			# 数字原样保留；其它段（将来真出现了）也原样保留
			out.append(part)
	return "-".join(out)


## **文字块的竖直高度**（设计像素）—— 波次进度条靠它算"标题下面"在哪。
##
## 用字体的**行盒**（`get_height()`）而不是墨迹高：定位要的是"这一行占多少地方"，
## 墨迹高会让下一行/下一个控件贴得太近（第 41 轮那次"行间距太大"的反面教训）。
static func block_height(font_size: int = FONT_SIZE) -> float:
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font == null:
		return FALLBACK_LINE_BOX
	return float(font.get_height(font_size))


# ---------------------------------------------------------------------------
# 布局
# ---------------------------------------------------------------------------

func _font_size() -> int:
	return FONT_SIZE if _screen_ui == null else _screen_ui.font_size(FONT_SIZE)


## 贴到"可见虚拟范围"的顶部中间。
func _layout() -> void:
	if not is_inside_tree():
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	position = Vector2(visible_rect.position.x,
		roundf(visible_rect.position.y + TOP_MARGIN * k))
	size = Vector2(visible_rect.size.x, roundf(block_height(FONT_SIZE) * k))
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _name_text == "" or not visible:
		return
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var font_size := _font_size()
	# 两段文字拼成一行、整体水平居中：各段按**墨迹半宽**算自己那半边的中心
	# （与 `TextDraw.baseline_centered_on()` 同一个口径，见 `core/text_metrics.gd`）
	var name_half := TextMetrics.optical_half_width(font, _name_text, font_size)
	var diff_half := TextMetrics.optical_half_width(font, _diff_text, font_size)
	var half_gap := NAME_DIFF_GAP * k * 0.5
	var center_x := size.x * 0.5
	var name_cx := center_x - (diff_half + half_gap)
	var diff_cx := center_x + (name_half + half_gap)
	# 竖直方向：行盒在本控件矩形里居中（与 `TextDraw.baseline_in_rect()` 同一条口径）
	var baseline_y := (size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	var outline := maxi(1, int(round(OUTLINE * k)))
	# ① 关卡名：白字 + 黑外描边
	TextDraw.draw_centered_on(self, font, _name_text, name_cx, baseline_y,
		font_size, COLOR_NAME, outline, COLOR_OUTLINE)
	# ② 难度：难度色 + 黑外描边（颜色由难度指定，单一出处 `core/difficulty.gd`）
	TextDraw.draw_centered_on(self, font, _diff_text, diff_cx, baseline_y,
		font_size, Difficulty.color(_active_difficulty()), outline, COLOR_OUTLINE)


## 调试读数
func describe() -> String:
	return "title=%s %s shown=%s" % [_name_text, _diff_text, str(visible)]
