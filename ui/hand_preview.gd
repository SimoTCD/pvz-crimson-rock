extends Control

## **"手上拿着的东西"的指针预览**（第 64 轮新增）。
##
## ── 业主要求（原文）──────────────────────────────────────────
##   *"不论是通过点选还是通过拖曳，玩家的鼠标上/手指上都要出现那个被拿起的
##   植物/铲子/叶绿素作为预览，它跟随玩家的鼠标/手指，直到玩家的'手上'
##   不再拿着任何东西时，这个预览消失。另外，如果玩家是触屏设备（例如手机），
##   那么，如果玩家通过点选的方式来操作，则仅在玩家的手指和屏幕保持接触期间
##   展示预览。预览始终只在玩家有鼠标或者手指接触屏幕期间显示。"*
##
## ── 为什么它必须**只读**"手"，而不自己记一份状态 ─────────────
## "手上拿着什么"的唯一真相是 `gameplay/battle/hand.gd`。本类只订阅它的
## `changed` 信号并重画，因此**不可能**出现"手上拿着豌豆射手、预览却画着
## 坚果墙"这种不一致 —— 这与 `ui/shovel_button.gd` / `ui/plant_food_hud.gd`
## 读同一个 bool 是同一套做法（第 34 轮）。
##
## ── 它画在屏幕 UI 层上（`ui/screen_ui_layer.gd`）─────────────
##   坐标 = 虚拟画布坐标，与其它 HUD 一致；`mouse_filter = IGNORE`
##   （它绝不吃掉点击：点选与拖曳的命中判定都在 `battle.gd` 与卡槽自己那里）。
##
## ── 什么时候显示 ────────────────────────────────────────────
##   两个条件同时成立才画：
##     1. **手上有东西**（`Hand.kind != KIND_NONE`）；
##     2. **玩家有鼠标或者手指正接触屏幕**（见 `set_pointer()`）。
##   电脑上有鼠标 = 条件 2 恒成立，于是"点选拿起 -> 鼠标上出现预览"；
##   手机上没有鼠标，条件 2 只在 `InputEventScreenTouch` 按下期间成立，
##   于是"点选拿起 -> 手指按住期间出现预览"。
##   ⚠ 手上有东西但**还没按鼠标**时，条件 2 在电脑上成立（鼠标在屏上）；
##     在手机上不成立（手指没碰）—— 这正是业主那句"手指和屏幕保持接触期间"。
##
## 实现约定：不使用 class_name，一律通过
##   const HandPreview = preload("res://ui/hand_preview.gd")
##   引用。

const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const Fonts = preload("res://core/fonts.gd")
## 文字打印的唯一实现（第 41 轮）
const TextDraw = preload("res://core/text_draw.gd")
## 植物类型 -> 卡牌底色（第 34 轮；与 `ui/seed_pack.gd` 同一份）
const PlantTypes = preload("res://core/plant_types.gd")
## 叶绿素的唯一颜色出处（第 34 轮）
const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## 铲子按钮的取色与文案（第 32 轮；预览画的就是那个按钮的缩略）
const ShovelButton = preload("res://ui/shovel_button.gd")
## 卡牌几何量（与 `ui/seed_pack.gd` 同一份常量，预览按它等比缩）
const SeedPack = preload("res://ui/seed_pack.gd")

## ── 预览相对指针的偏移（设计像素）────────────────────────────
##
## ⚠ 为什么不画在指针正下方：那样它会**盖住玩家正在瞄准的那一格**，
##   而那一格恰恰是玩家要看的。往右下挪半个预览，就既看得见预览、
##   又看得见落点（业内"拖图标"的常规做法）。
const OFFSET := Vector2(6.0, 4.0)
## 预览整体缩放（相对卡槽本来的尺寸；略小一点，不遮地方）
const SCALE := 0.8
## 预览的半透明底（画在预览后面，让它在任何背景上都读得清）
const COLOR_PLATE := Color(0.04, 0.07, 0.04, 0.55)
## 铲子 / 叶绿素预览的底色（与它们各自的按钮同一套表达）
const COLOR_SHOVEL := ShovelButton.COLOR_IDLE
const COLOR_FOOD := PlantFoodBank.COLOR

## 叶绿素预览的文案键 = `ui/plant_food_hud.gd` 那一行 HUD 用的**同一份**键
## （翻译表改一处，两边一起变）
const KEY_PLANT_FOOD := "ui.hud.plant_food"

var _hand = null
var _bank = null
## 两列卡槽（用来按全局卡槽序号找出这一张卡的数据）
var _packs: Array = []
var _screen_ui = null
## 指针位置（虚拟画布坐标）与"现在有没有鼠标/手指"
var _pointer: Vector2 = Vector2.ZERO
var _pointer_active: bool = false


## 必须在 `add_child()` 之前调用
func setup(screen_ui_layer, hand_ref, food_bank = null, packs: Array = []) -> void:
	_screen_ui = screen_ui_layer
	_hand = hand_ref
	_bank = food_bank
	_packs = packs


func _ready() -> void:
	#⚠ **IGNORE**：预览绝不能吃掉点击 —— 命中判定在 battle.gd 与卡槽那里。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 画在所有 HUD 之上（卡槽 / 铲子 / 叶绿素 / 提示条都比它低）
	z_index = 40
	_layout()
	get_viewport().size_changed.connect(_layout)
	if _hand != null and _hand.has_signal("changed") \
			and not _hand.changed.is_connected(_on_hand_changed):
		_hand.changed.connect(_on_hand_changed)


## 铺满整块可见虚拟范围：预览是"跟着指针走"的，它不需要自己的尺寸，
## 但Control 不铺满时`_draw()` 的绘制范围会被裁掉。
func _layout() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	queue_redraw()


## **玩家有鼠标或者手指正接触屏幕**（由 Battle 在 `_input()` 里推）。
##
## `active = false` 的一段时间里预览完全不画 —— 这就是业主那句
## "预览始终只在玩家有鼠标或者手指接触屏幕期间显示"。
func set_pointer(screen_pos: Vector2, active: bool) -> void:
	_pointer = screen_pos
	_pointer_active = active
	queue_redraw()


## 窗口比例 / GUI 缩放变化后重画（预览的尺寸跟着 `scale_of()` 走）
func on_gui_scale_changed() -> void:
	_layout()


func _on_hand_changed() -> void:
	queue_redraw()


func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _fs(base: int) -> int:
	return base if _screen_ui == null else _screen_ui.font_size(base)


## 现在该画吗？（两个条件，见文件头）
##
## ⚠ **判据是 `has_selection()`，不是它的反面**（第 64 轮实机探针抓到的真 bug）：
##   `Hand.has_selection()` 的语义是"**手上有东西**"（`kind != KIND_NONE`），
##   因此这里必须是 `_hand.has_selection()`。
##   写成 `not _hand.has_selection()` 会让预览**恰好在手空的时候才画** ——
##   与业主要求（*"直到玩家的'手上'不再拿着任何东西时，这个预览消失"*）正好相反。
func _should_draw() -> bool:
	if _hand == null or not _pointer_active:
		return false
	return _hand.has_selection()


func _draw() -> void:
	if not _should_draw():
		return
	var k := _k()
	var origin := _pointer + OFFSET * k
	if _hand.is_card():
		_draw_card_preview(origin, k)
	elif _hand.is_shovel():
		_draw_shovel_preview(origin, k)
	elif _hand.is_plant_food():
		_draw_food_preview(origin, k)


## 找到"拥有手里这张卡"的那一列，并取出它的数据与尺寸。
## 返回 `[数据, 尺寸]`；找不到时返回 `[null, Vector2.ZERO]`。
func _card_preview_source() -> Array:
	if _hand == null or not _hand.is_card():
		return [null, Vector2.ZERO]
	for pack in _packs:
		if pack == null or not is_instance_valid(pack):
			continue
		if not pack.owns_slot(_hand.card_slot):
			continue
		var index: int = pack.local_index_of(_hand.card_slot)
		var data = pack.card_data(index)
		if data == null:
			continue
		return [data, SeedPack.CARD_SIZE * _k()]
	return [null, Vector2.ZERO]


## **植物卡预览**：底色 + 深色描边 + 植物名 + 右下角消耗圆
## （与 `ui/seed_pack.gd::_draw_card()` 的第 1~3 步同一套画法，
##  刻意**不画**冷却/不可用遮罩 —— 手上拿着的东西此刻一定是可用的，
##  而且遮罩跟着卡槽走已经在卡槽上画过了）。
func _draw_card_preview(origin: Vector2, k: float) -> void:
	var found := _card_preview_source()
	var data = found[0]
	if data == null:
		return
	var size: Vector2 = found[1] * SCALE
	var rect := Rect2(origin, size)
	draw_rect(rect.grow(1.0 * k), COLOR_PLATE, true)
	draw_rect(rect, SeedPack.CARD_BORDER_COLOR, true)
	var inner := rect.grow(-SeedPack.BORDER * k)
	draw_rect(inner, PlantTypes.card_color(data.plant_type), true)
	# 植物名（与卡槽同一套字体与位置：左上）
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font != null:
		TextDraw.draw_centered_in(self, font, tr(data.name_key),
			Rect2(inner.position + Vector2(2.0 * k, 1.0 * k),
				Vector2(inner.size.x * 0.68, inner.size.y * 0.7)),
			_fs(int(round(SeedPack.NAME_FONT_SIZE * SCALE))), SeedPack.NAME_COLOR)
	# 右下角消耗圆（普通植物黄圆/奇兵植物紫圆，与卡槽同一份常量）
	var wants_sun: bool = data.has_sun_cost()
	var radius := SeedPack.SUN_RADIUS * k * SCALE
	var center := rect.position + rect.size - Vector2(radius + 1.5 * k, radius + 1.5 * k)
	draw_circle(center, radius, SeedPack.SUN_COLOR if wants_sun \
		else SeedPack.PLANT_FOOD_COST_COLOR)
	var amount: int = data.sun_cost if wants_sun else data.plant_food_cost
	var cost_font := Fonts.black()
	if cost_font != null:
		TextDraw.draw_centered_in_ink(self, cost_font, str(amount),
			Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)),
			_fs(int(round(SeedPack.COST_FONT_SIZE * SCALE))),
			SeedPack.COST_COLOR_POOR if wants_sun else SeedPack.COST_COLOR_PLANT_FOOD,
			0, Color(0, 0, 0, 1), false)


## **铲子预览**：与右下角那个按钮同一套外观（深灰底 + 描边 + 文案），
## 按钮本体在按下瞬间就会变成亮黄（`set_selected()`），预览因此保持"未按下"的样子。
func _draw_shovel_preview(origin: Vector2, k: float) -> void:
	var size := ShovelButton.BUTTON_SIZE * k * SCALE
	var rect := Rect2(origin, size)
	draw_rect(rect.grow(1.0 * k), COLOR_PLATE, true)
	draw_rect(rect, ShovelButton.COLOR_OUTLINE, true)
	draw_rect(rect.grow(-1.0 * k), COLOR_SHOVEL, true)
	_draw_centered_label(tr(ShovelButton.KEY_LABEL), rect,
		_fs(int(round(ShovelButton.FONT_SIZE * SCALE))), ShovelButton.COLOR_GLYPH_IDLE)


## **叶绿素预览**：与右侧那一行 HUD 同一套外观（一个圆点 + 一句`叶绿素 3`）。
func _draw_food_preview(origin: Vector2, k: float) -> void:
	var count: int = _bank.count if _bank != null else 0
	var text := tr(KEY_PLANT_FOOD) % count
	var font := Fonts.black()
	var font_size := _fs(ScreenUiLayer.FONT_SIZE_BODY)
	var text_w: float = 0.0
	if font != null:
		text_w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var dot := 4.0 * k
	var gap := 3.0 * k
	var pad := 2.0 * k
	var size := Vector2(dot * 2.0 + gap + text_w + pad * 2.0, dot * 2.0 + pad * 2.0)
	var rect := Rect2(origin, size)
	draw_rect(rect.grow(1.0 * k), COLOR_PLATE, true)
	# 选中态的亮黄底（与 HUD 那一行点中之后一模一样）
	draw_rect(rect, ShovelButton.COLOR_SELECTED, true)
	var center := Vector2(pad + dot, rect.size.y * 0.5)
	draw_circle(center, dot, ShovelButton.COLOR_OUTLINE)
	draw_circle(center, maxf(0.0, dot - 1.0 * k), COLOR_FOOD)
	if font != null:
		TextDraw.draw(self, font, text,
			Vector2(center.x + dot + gap * 0.5,
				rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5
					+ font.get_ascent(font_size)),
			font_size, ShovelButton.COLOR_GLYPH_SELECTED)


## 在 `rect` 正中画一句字（先描边再字身，与全局同一套）
func _draw_centered_label(text: String, rect: Rect2, font_size: int, color: Color) -> void:
	var font := Fonts.black()
	if font == null:
		return
	TextDraw.draw_centered_in(self, font, text, rect, font_size, color, 0,
		Color(0, 0, 0, 1), false)


## 调试读数
func describe() -> String:
	return "hand preview: active=%s hand=%s pointer=(%.0f,%.0f)" % [
		"yes" if _should_draw() else "no",
		_hand.kind if _hand != null else "?", _pointer.x, _pointer.y]