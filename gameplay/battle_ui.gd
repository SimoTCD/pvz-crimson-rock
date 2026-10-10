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
var show_health := true
var show_damage_numbers := true
var show_card_cooldown := true

## 伤害数字条目的最大数量（防御性上限：一次大范围爆炸可能一瞬间产生很多条）
const MAX_POPUPS := 64

## 正在飞行的伤害数字：每项 {text, color, pos, age_cs}
var _popups: Array[Dictionary] = []
## 世界倍数（由 Battle 在布局变化时告知），用于把字号换算成"屏幕上看差不多大"
var _zoom: float = 1.0


func _ready() -> void:
	# 画在生物之上（僵尸 z=40、子弹 z=30），这样数字不会被挡住
	z_index = 70


## 由 Battle 在缩放变化时调用。
func set_zoom(value: float) -> void:
	_zoom = maxf(0.01, value)


# ---------------------------------------------------------------------------
# 伤害数字
# ---------------------------------------------------------------------------

## 报告一次"某个生物受到了多少伤害"。由生物的 `take_damage()` 调用。
##
## 报告一次伤害，弹出一个伤害数字。
##
## `world_pos` 是数字出现的位置（一般取生物身上略偏上的位置）。
## 颜色由**伤害类型**决定（业主：颜色由伤害类型来控制，使用该类型的亮色）。
##
## ── 文本形态（第 18 轮）────────────────────────────────────
##   业主：*"伤害数字前面应当加一个负号（即使伤害是 0 也加，
##   虽然原则上不应当造成任何 0 伤害）。"*
##   因此文本是 `-20` 而不是 `20`，并且 `amount == 0` **也会**弹出来。
##   ⚠ 注意"伤害是 0"与"这次攻击什么也没发生"是两回事：
##   被无敌挡下（`invulnerable`）时实体压根不会上报（见 `Plant.take_damage()`），
##   所以不会出现满屏的 `-0`；只有"真的结算出了 0"才会显示。
func report_damage(world_pos: Vector2, amount: int, damage_type: StringName) -> void:
	if not show_damage_numbers:
		# 即使不显示也要保持列表整洁：不记录，直接返回
		return
	if _popups.size() >= MAX_POPUPS:
		_popups.pop_front()
	var rng := _spread_for(_popups.size())
	_popups.append({
		"text": "-%d" % amount,
		"color": DamageTypes.bright_color(damage_type),
		"pos": world_pos + Vector2(rng, 0.0),
		## 用**浮点**年龄：1 物理步 = 1 厘秒，用整数累加虽然也能走，
		## 但"每步 1/200 的位移"会被 `roundf()` 抹平，看起来一顿一顿的
		## （业主第 18 轮："伤害数字的跳出显得有些卡顿，不够平滑"）。
		"age_cs": 0.0,
	})


## 让同一时刻的多个数字不会完全重叠：按序号给一个固定的小偏移。
## 用确定性偏移（而不是随机数）是为了自测可复现——工程既有约定。
func _spread_for(index: int) -> float:
	var slots := 5
	var slot := index % slots
	return (float(slot) / float(slots - 1) - 0.5) * 2.0 * SPREAD_PX


## 推进所有伤害数字。由 Battle 每个物理步调用一次（1 物理步 = 1 厘秒）。
func tick(cs: int) -> void:
	if cs <= 0 or _popups.is_empty():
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


func clear_popups() -> void:
	_popups.clear()
	queue_redraw()


## 调试读数用：三个开关各是什么状态
func describe() -> String:
	return "health=%s damage=%s cooldown=%s popups=%d" % [
		"on" if show_health else "off",
		"on" if show_damage_numbers else "off",
		"on" if show_card_cooldown else "off",
		_popups.size()]


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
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
		var width := font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		# ── 为什么**不**把坐标量化到整像素（第 19 轮改）────────────────
		#   第 18 轮曾把绘制坐标 `roundf()` 到整虚拟像素，理由是"像素风不该有半个像素"。
		#   但那正是"一卡一卡"的来源：整段上升只有 RISE_PX 个整数档位，
		#   在 2 秒 / 120 帧里平均**每 8 帧才动一格**，看上去就是跳。
		#   伤害数字是**浮在世界之上的 UI 叠加层**（`z_index` 很高、不参与像素对齐的
		#   场景拼装），它的平滑比"严格对齐虚拟像素"更重要，因此这里保留浮点坐标：
		#   引擎在 4 倍放大下会把文字画在正确的位置上，视觉上是连续位移。
		#   （真正的像素美术在 G1 接入后仍然走各自的对齐规则，与此无关。）
		var draw_pos := Vector2(
			pos.x - width * 0.5,
			pos.y + font.get_ascent(size))
		# 外描边（业主指定黑色）——先描边再字身，描边颜色带同样的 alpha
		var outline := OUTLINE_COLOR
		outline.a = alpha
		draw_string_outline(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			size, OUTLINE_WIDTH, outline)
		var fill := color
		fill.a = alpha
		draw_string(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fill)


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
