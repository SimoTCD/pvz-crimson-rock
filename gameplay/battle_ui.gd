extends Node2D

## **玩法显示层的总开关 + 伤害数字的绘制**（第 17 轮新增）。
##
## ── 它管什么 ────────────────────────────────────────────────
##   业主第 17 轮要求三个"可以按键显示 / 隐藏"的显示功能：
##     1. 生物的**生命值**（`ui/creature_health_labels.gd` 负责画，本类管开关）；
##     2. **伤害数字**（本类既管开关、也负责画）；
##     3. 植物卡牌上的**剩余冷却秒数**（`ui/seed_pack.gd` 负责画，本类管开关）。
##   三个开关集中在一个地方，按键也在一个地方，避免"三个文件各记一个 bool"。
##
## ── 为什么伤害数字画在世界坐标里 ────────────────────────────
##   它从生物身上"跳出"，理应跟着世界一起被整数倍放大（像素风的要求），
##   而且它的位置来自世界坐标。因此本节点挂在**战斗场景**上（不是 UI 层），
##   用 `_draw()` + `draw_string_outline` 画——外描边也是业主明确要求的。
##
## ── 生命值与冷却秒数为什么不由本类画 ────────────────────────
##   生命值挂在各个生物自己的节点上（要跟着实体走）；
##   冷却秒数画在卡牌正中心（`ui/seed_pack.gd` 已经在画卡牌了）。
##   本类只提供开关与按键，画法在各自的文件里，但**开关只有一份**。
##
## ── 临时性 ──────────────────────────────────────────────────
##   "按键切换显示"本身是调试设施（G4 阶段会连同 `ui/debug_overlay.gd` 一起处理）。
##   但**显示功能本身不是调试**：生命值 / 伤害数字 / 冷却秒数都是正式 UI，
##   只是现在用按键控制显隐。实现时请注意这个区别。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Fonts = preload("res://core/fonts.gd")
const DamageTypes = preload("res://core/damage_types.gd")
## 爆炸的**唯一结算入口**（第 41 轮：调试图形要读它记下的"最近发生了哪些爆炸"）
const Effects = preload("res://core/effects.gd")
## **文字打印的唯一实现**（第 41 轮）：按墨迹居中、先描边再字身、`snap` 都在它里面
const TextDraw = preload("res://core/text_draw.gd")
## 一次命中要显示什么（伤害数字 / 免疫提示），见第 20 轮
const HitReport = preload("res://core/hit_report.gd")

## **显示开关发生了变化**（参数：变的是哪一个，取值见下面的 `FIELD_*`）。
##
## 第 24 轮新增。业主报的真 bug：*"植物的血量显示依然只会在血量被刷新时被刷新，
## 而不是每次按 F9 切换显示/隐藏时也刷新。"*
## 根因是"血条显隐与名字让位都是**绘制时现算**的"——这个设计本身是对的
## （不可能出现半截状态），但 `_draw()` 只在 `queue_redraw()` 之后才跑，
## 而翻一个 bool 不会让任何节点重画。所以开关变化必须**主动通知**一遍。
##
## 由 `gameplay/battle/battle.gd` 接住：它遍历场上所有生物调 `refresh_display()`。
signal display_changed(field: StringName)

## `display_changed` 的三个取值（= 下面三个开关的属性名）
const FIELD_HEALTH := &"show_health"
const FIELD_DAMAGE_NUMBERS := &"show_damage_numbers"
const FIELD_CARD_COOLDOWN := &"show_card_cooldown"

## 一个伤害数字从出现到完全消失的总时长（厘秒）。
## 业主要求：先保持 1 秒，然后在下一秒内匀速渐变到完全透明。
const HOLD_CS := 100
const FADE_CS := 100
## 数字往上飘的距离与"跳出"的初始横向随机范围（虚拟像素）
const RISE_PX := 14.0
const SPREAD_PX := 4.0
## 伤害数字的**屏幕**目标字号（物理像素）。
##
## 本数字画在**世界坐标**里（要跟着世界一起缩放），因此实际写的虚拟字号要
## 除以世界倍数才能让屏幕上看起来是这个大小 —— 见 `_scaled_font_size()`。
## 取 14 是业主要求的"bold 字形"，比调试读数（屏幕 5 号）明显更大、便于读。
const SCREEN_FONT_SIZE := 14
## 伤害数字的描边宽度（外描边，业主指定黑色）
const OUTLINE_WIDTH := 2
## 伤害数字的描边色（业主指定黑色外描边）
const OUTLINE_COLOR := Color("#000000")

## ── 三个显示开关（业主：各有一个按键可以显示 / 隐藏）──────────
## 缺省全部打开：它们都是要求"给玩家看"的信息，默认可见更符合意图。
##
## ⚠ **改这三个值请走 `set_display()` / `toggle_display()`，不要直接赋值**（第 24 轮）：
##   直接赋值会跳过 `display_changed`，于是画面要等到下一次"血量变化 / 倒计时
##   文本变化"才会顺带刷新 —— 那正是业主报的"按 F9 之后画面不动"。
##   （不用"属性 setter"是因为 GDScript 里成员初值赋值与 setter 的调用顺序
##     在不同版本下有过差异，一个显式函数没有任何歧义。）
var show_health := true
var show_damage_numbers := true
var show_card_cooldown := true

## 伤害数字条目的最大数量（防御性上限：一次大范围爆炸可能一瞬间产生很多条）
const MAX_POPUPS := 64

## ── 第 41 轮：**爆炸覆盖范围**的调试图形 ────────────────────────
##
## 业主：*"我希望增加一个调试功能：当爆炸产生时（樱桃炸弹，土豆地雷，冰冻生菜等等），
## 在屏幕上画一个短暂停留半秒的不透明度为 0.3 的圆形或方形（颜色为这次爆炸的伤害
## 类型的亮色，不造成伤害则使用 typeless damage 的亮色），来展示爆炸会覆盖的范围。"*
##
## 落法：几何与颜色由 `core/effects.gd` 在结算爆炸时记下（那是唯一入口），
## 本类每个物理步取走并画 `DEBUG_SHAPE_CS` 厘秒。
## **画在世界坐标里**（与伤害数字同一个节点）—— 这样图形与草坪、与僵尸必然对齐，
## 玩家才能真的拿它判断"这次爆炸盖没盖到那只僵尸的正中心"。
##
## ⚠ 显示与否**跟随 `F1` 的调试视图**（业主选的）：调试视图关掉时图形一起消失。
##   计时走**游戏时间**（`tick(cs)`），于是慢动作下它按同样的比例"挂得久一点" ——
##   与本工程"所有按厘秒计时的东西一起变慢"的口径一致。
const DEBUG_SHAPE_CS := 50
## 填充的不透明度（业主指定 0.3）
const DEBUG_SHAPE_ALPHA := 0.3
## 边界线的额外不透明度（业主："0.3 填充 + 一圈更实的同色描边"）。
## 取 0.8：足够勾出"边界到底在哪"，又不像实心线那样抢戏。
const DEBUG_SHAPE_OUTLINE_ALPHA := 0.8
const DEBUG_SHAPE_OUTLINE_WIDTH := 1.0

## 正在飞的伤害数字：每项 {text, color, pos, age_cs}
var _popups: Array[Dictionary] = []
## 正在显示的**爆炸覆盖范围**（第 41 轮）：每项
## {shape, rect, center, radius_px, color, age_cs}
var _shapes: Array[Dictionary] = []
## **要不要画爆炸范围**（由 Battle 按 `F1` 的调试视图写入）
var debug_shapes_enabled: bool = false
## 世界倍数（由 Battle 在布局变化时告知），用于把字号换算成"屏幕上看差不多大"
var _zoom: float = 1.0


func _ready() -> void:
	# 画在生物之上（僵尸 z=40、子弹 z=30），这样数字不会被挡住
	z_index = 70


## 由 Battle 在缩放变化时调用。
func set_zoom(value: float) -> void:
	_zoom = maxf(0.01, value)


# ---------------------------------------------------------------------------
# 爆炸覆盖范围的调试图形（第 41 轮）
# ---------------------------------------------------------------------------

## **开 / 关**这个调试显示（由 Battle 在 `F1` 的调试视图变化时调用）。
## 关掉时顺手把正在显示的清空 —— 否则"关掉之后还挂半秒"会让人以为开关没生效。
func set_debug_shapes_enabled(value: bool) -> void:
	if debug_shapes_enabled == value:
		return
	debug_shapes_enabled = value
	if not value:
		_shapes.clear()
	queue_redraw()


## 现在正在显示几个爆炸范围（自测用）
func debug_shape_count() -> int:
	return _shapes.size()


## 把刚结算过的爆炸收进来（每个物理步一次）。
##
## ⚠ **无论开不开显示都要取走**：`Effects.take_recent_explosions()` 是"取出并清空"，
##   不取的话记录会一直堆到上限，等玩家按开 `F1` 时会突然冒出 32 个旧爆炸。
func _collect_debug_shapes() -> void:
	var recent := Effects.take_recent_explosions()
	if recent.is_empty():
		return
	if not debug_shapes_enabled:
		return
	for entry in recent:
		if _shapes.size() >= MAX_POPUPS:
			_shapes.pop_front()
		var item: Dictionary = entry.duplicate()
		item["age_cs"] = 0.0
		_shapes.append(item)
	queue_redraw()


func _age_debug_shapes(cs: float) -> void:
	if _shapes.is_empty():
		return
	var kept: Array[Dictionary] = []
	for shape in _shapes:
		shape["age_cs"] = float(shape["age_cs"]) + cs
		if float(shape["age_cs"]) < float(DEBUG_SHAPE_CS):
			kept.append(shape)
	var changed := kept.size() != _shapes.size()
	_shapes = kept
	if changed:
		queue_redraw()


## 画一个爆炸的覆盖范围：**填充 0.3 + 一圈更实的同色描边**（业主选的画法）
func _draw_debug_shapes() -> void:
	for shape in _shapes:
		var color: Color = shape["color"]
		var fill := color
		fill.a = DEBUG_SHAPE_ALPHA
		var outline := color
		outline.a = DEBUG_SHAPE_OUTLINE_ALPHA
		if StringName(shape["shape"]) == Effects.SHAPE_CIRCLE:
			var center: Vector2 = shape["center"]
			var radius: float = float(shape["radius_px"])
			draw_circle(center, radius, fill)
			draw_arc(center, radius, 0.0, TAU, 48, outline,
				DEBUG_SHAPE_OUTLINE_WIDTH, true)
		else:
			var rect: Rect2 = shape["rect"]
			draw_rect(rect, fill, true)
			draw_rect(rect, outline, false, DEBUG_SHAPE_OUTLINE_WIDTH)


# ---------------------------------------------------------------------------
# 显示开关（第 24 轮加了"变化就通知"）
# ---------------------------------------------------------------------------

## 设置一个显示开关。返回**是否真的改变了**。
##
## 只有真的变了才发 `display_changed`（反复设成同一个值不会引起无谓的重画 ——
## 低端机上一个多余的"全场生物重画"是白花的开销）。
##
## `field` 取 `FIELD_HEALTH` / `FIELD_DAMAGE_NUMBERS` / `FIELD_CARD_COOLDOWN`；
## 未知字段一律返回 false（不静默地改到别的东西上）。
func set_display(field: StringName, value: bool) -> bool:
	match field:
		FIELD_HEALTH:
			if show_health == value:
				return false
			show_health = value
		FIELD_DAMAGE_NUMBERS:
			if show_damage_numbers == value:
				return false
			show_damage_numbers = value
		FIELD_CARD_COOLDOWN:
			if show_card_cooldown == value:
				return false
			show_card_cooldown = value
		_:
			push_warning("未知的显示开关：%s" % str(field))
			return false
	display_changed.emit(field)
	return true


## 翻转一个显示开关（F9 / F10 / F11 走它）。返回翻转后的值。
func toggle_display(field: StringName) -> bool:
	var current := bool(get(field))
	set_display(field, not current)
	return bool(get(field))


# ---------------------------------------------------------------------------
# 伤害数字
# ---------------------------------------------------------------------------

## 报告一次**命中**，弹出一个提示（伤害数字或"免疫"）。
##
## `world_pos` 是提示出现的位置（一般取生物身上略偏上的位置）。
## 颜色由**伤害类型**决定（业主：颜色由伤害类型来控制，使用该类型的亮色）。
##
## ── 文本形态 ────────────────────────────────────────────────
##   **伤害**（第 18 轮）：业主 *"伤害数字前面应当加一个负号（即使伤害是 0 也加）"*
##     -> 文本是 `-20`，`amount == 0` 也会弹出来。
##     ⚠ "伤害是 0"与"这次攻击什么也没发生"是两回事：被**无敌**挡下时实体压根不上报
##     （见 `Plant.take_damage()`），所以不会出现满屏的 `-0`。
##
##   **免疫**（第 20 轮）：业主 *"如果伤害显示功能开启，那么头上也应该跳出一个类似于
##     伤害数字的东西，只不过不是伤害数字而是「免疫」/「Immunized」（由语言来控制，
##     不要硬编码）（前面不加 `-` 符号）。"*
##     -> 文本走国际化键 `HitReport.IMMUNE_TEXT_KEY`，**不带负号**；
##        颜色仍然是该伤害类型的亮色，描边仍然是黑色外描边（与伤害数字同一套绘制）。
##
## ── 为什么参数是"报告字典"而不是"伤害数值" ───────────────────
##   伤害数字与"免疫"提示都要走这一条路（位置、上飘、淡出、描边全部共用），
##   只有"文本怎么来"不同。见 `core/hit_report.gd`。
func report_hit(world_pos: Vector2, report: Dictionary) -> void:
	if not show_damage_numbers:
		# 即使不显示也要保持列表整洁：不记录，直接返回
		return
	if _popups.size() >= MAX_POPUPS:
		_popups.pop_front()
	var damage_type: StringName = report.get("damage_type", &"")
	var amount := int(report.get("amount", 0))
	var text := ""
	if HitReport.is_immune(report):
		# 免疫：文案由语言决定，**不要硬编码**
		text = tr(HitReport.IMMUNE_TEXT_KEY)
	else:
		text = "-%d" % amount
	var rng := _spread_for(_popups.size())
	_popups.append({
		"text": text,
		"color": DamageTypes.bright_color(damage_type),
		"pos": world_pos + Vector2(rng, 0.0),
		## 用**浮点**年龄：1 物理步 = 1 厘秒，用整数累加虽然也能走，
		## 但"每步 1/200 的位移"会被 `roundf()` 抹平，看起来一顿一顿的
		## （业主第 18 轮："伤害数字的跳出显得有些卡顿，不够平滑"）。
		"age_cs": 0.0,
	})


## 兼容第 17~19 轮的调用形式（直接给"伤害值 + 类型"）。
##
## 保留它是为了让自测与将来的调试入口不必都知道报告结构；
## 游戏内的调用一律走 `report_hit()`（生物发的是报告字典）。
func report_damage(world_pos: Vector2, amount: int, damage_type: StringName) -> void:
	report_hit(world_pos, HitReport.damage(amount, damage_type))


## 让同一时刻的多个数字不会完全重叠：按序号给一个固定的小偏移。
## 用确定性偏移（而不是随机数）是为了自测可复现——工程既有约定。
func _spread_for(index: int) -> float:
	var slots := 5
	var slot := index % slots
	return (float(slot) / float(slots - 1) - 0.5) * 2.0 * SPREAD_PX


## 推进所有伤害数字与爆炸范围。由 Battle 每个物理步调用一次（1 物理步 = 1 厘秒）。
func tick(cs: int) -> void:
	# 第 41 轮：先收下这一步结算过的爆炸（无论显示开不开都要取走，见那个函数的说明）
	_collect_debug_shapes()
	if cs <= 0:
		return
	_age_debug_shapes(float(cs))
	if _popups.is_empty():
		return
	var kept: Array[Dictionary] = []
	for popup in _popups:
		popup["age_cs"] = float(popup["age_cs"]) + float(cs)
		if float(popup["age_cs"]) < float(HOLD_CS + FADE_CS):
			kept.append(popup)
	var changed := kept.size() != _popups.size()
	_popups = kept
	if changed or not _popups.is_empty():
		queue_redraw()


func popup_count() -> int:
	return _popups.size()


## 第 `index` 个提示的文本（调试与自测用，内容由 `report_hit()` 决定）
func popup_text(index: int) -> String:
	if index < 0 or index >= _popups.size():
		return ""
	return str(_popups[index].get("text", ""))


## 第 `index` 个提示的颜色（调试与自测用）
func popup_color(index: int) -> Color:
	if index < 0 or index >= _popups.size():
		return Color(0, 0, 0, 0)
	return _popups[index].get("color", OUTLINE_COLOR)


func clear_popups() -> void:
	_popups.clear()
	queue_redraw()


## 调试读数用：三个开关各是什么状态
func describe() -> String:
	return "health=%s damage=%s cooldown=%s popups=%d shapes=%d(%s)" % [
		"on" if show_health else "off",
		"on" if show_damage_numbers else "off",
		"on" if show_card_cooldown else "off",
		_popups.size(), _shapes.size(),
		"on" if debug_shapes_enabled else "off"]


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	# 第 41 轮：爆炸范围画在**最下面**（伤害数字压在上面，两者都要看得见）
	if not _shapes.is_empty():
		_draw_debug_shapes()
	if not show_damage_numbers or _popups.is_empty():
		return
	var font := Fonts.bold()
	if font == null:
		return
	var size := _scaled_font_size()
	for popup in _popups:
		var age := float(popup["age_cs"])
		var alpha := _alpha_for_age(age)
		if alpha <= 0.0:
			continue
		# 上升用**先快后慢**（`sqrt`），并贯穿**整个 2 秒寿命**而不是只在前 1 秒：
		#   ① `sqrt` 让"被打了弹一下"的观感成立（匀速上飘像电梯）；
		#   ② 分摊到 2 秒可以让每帧位移更小 —— 第 19 轮业主仍反馈"一卡一卡"，
		#      原因之一是位移集中在 1 秒内、每帧跨度大。详见 `_draw()` 里
		#      "为什么不量化到整像素"的说明。
		var rise := RISE_PX * sqrt(clampf(age / float(HOLD_CS + FADE_CS), 0.0, 1.0))
		var pos: Vector2 = popup["pos"] + Vector2(0.0, -rise)
		var text: String = popup["text"]
		var color: Color = popup["color"]
		# ── 为什么**不**把坐标量化到整像素（第 19 轮改）────────────────
		#   第 18 轮曾把绘制坐标 `roundf()` 到整虚拟像素，理由是"像素风不该有半个像素"。
		#   但那正是"一卡一卡"的来源：整段上升只有 RISE_PX 个整数档位，
		#   在 2 秒 / 120 帧里平均**每 8 帧才动一格**，看上去就是跳。
		#   伤害数字是**浮在世界之上的 UI 叠加层**（`z_index` 很高、不参与像素对齐的
		#   场景拼装），它的平滑比"严格对齐虚拟像素"更重要，因此这里保留浮点坐标：
		#   引擎在 4 倍放大下会把文字画在正确的位置上，视觉上是连续位移。
		#   （真正的像素美术在 G1 接入后仍然走各自的对齐规则，与此无关。）
		#   ⚠ 第 41 轮起绘制走 `TextDraw`（文字打印的唯一实现），
		#     上面这条"不要取整"就落在它的 `snap = false` 参数上。
		# 水平方向按**墨迹**居中（第 24 轮）：`-20` / `-1800` 这类字符串用
		# "取整后的前进宽度"居中会左右差 0~1 像素，跳出来的数字会显得没对齐。
		# 外描边（业主指定黑色）——先描边再字身，描边颜色带同样的 alpha
		var outline := OUTLINE_COLOR
		outline.a = alpha
		var fill := color
		fill.a = alpha
		TextDraw.draw_centered_on(self, font, text, pos.x, pos.y + font.get_ascent(size),
			size, fill, OUTLINE_WIDTH, outline, false)


## 把"屏幕上希望的大小"换算成世界坐标里的字号。
##
## 世界坐标里的东西会被摄像机放大 `_zoom` 倍，所以要得到屏幕上 `SCREEN_FONT_SIZE`
## 像素的字，世界坐标里应当写的字号就是它除以 `_zoom`。
## 下限取 1（字号必须是正整数），上限不设。
func _scaled_font_size() -> int:
	return maxi(1, int(round(float(SCREEN_FONT_SIZE) / maxf(1.0, _zoom))))


## 业主的要求："先持续 1 秒钟，然后在下一秒内匀速渐变至完全透明，然后消失"。
## 因此前 100 厘秒完全不透明，之后 100 厘秒线性降到 0。
##
## 收**浮点**年龄（第 18 轮）：淡出因此是连续变化的，而不是每 1/100 秒跳一格。
func _alpha_for_age(age_cs: float) -> float:
	if age_cs <= float(HOLD_CS):
		return 1.0
	var fade := (age_cs - float(HOLD_CS)) / float(FADE_CS)
	return clampf(1.0 - fade, 0.0, 1.0)
