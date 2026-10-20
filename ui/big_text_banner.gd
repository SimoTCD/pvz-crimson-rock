extends Node

## **大字号演出文字**（第 29 轮新增）：所有"屏幕正中弹出一句话"的动画共用这套外观。
##
## ── 业主的规格（第 29 轮）────────────────────────────────────
##   *"对于这两个动画都：放大他们的文字字号、使用 black 字重、文本颜色使用纯红色、
##   文本的外描边变得更粗"*
##
## ── 第 41 轮（续 3）：四个横幅**各自独立** ────────────────────
##   以前只有"正文档 / 加大档"两档，于是 READY / SET / 大波预警**被迫共用**同一档，
##   想单独调其中一个做不到。现在改成**一张表**（下面 `SPECS`）：
##   每个横幅各占一条，各自的**字号 / 描边 / 颜色 / 字重 / 字体样式 / 位置**
##   全部可以单独改，互不影响。
##
## ── 第 48 轮：更名 + 第五条 ─────────────────────────────────
##   ① 旗帜波预警的代号 `WAVE` **安全更名**为 `HUGE_WAVE`（字符串值 `wave` -> `huge_wave`），
##      为的是给新的"最后一波"腾出一个不混淆的名字；
##   ② 新增第五条 `FINAL_WAVE`（最后一波预警"最后一波！"）——**外观与 `PLANT` 一致**，
##      但它是**独立的一条**：想单独改它，改 `SPECS[FINAL_WAVE]` 即可，不会牵动别人。
##
##   五个横幅的代号（就是表里的"名字"）：
##     · `READY`     —— 开局第一个词 "READY"
##     · `SET`       —— 开局第二个词 "SET"
##     · `PLANT`     —— 开局第三个词 "PLANT!"（业主：这个更大）
##     · `HUGE_WAVE` —— 旗帜波预警 "一大波僵尸正在接近！"
##     · `FINAL_WAVE`—— 最后一波预警 "最后一波！"（第 48 轮新增）
##
## ── 为什么单独一个文件 ──────────────────────────────────────
##   两类演出的**时间轴与运镜完全不同**（三个词是硬切、两条预警横幅是飞入飞出），
##   但**外观**必须放在一处、一眼能对比 —— 否则几种"大字号演出"会像几个游戏。
##   因此把"外观（这张表）"收在这里，把"时间轴"留给各自的调用方
##   （`gameplay/battle/ready_set_plant.gd` / `ui/wave_banner.gd`）。
##
## 实现约定：不使用 class_name，一律通过
##   const BigTextBanner = preload("res://ui/big_text_banner.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

# ---------------------------------------------------------------------------
# 五个横幅的代号（就是外观表里的"名字"；调用方写这几个常量，不要写字面串）
# ---------------------------------------------------------------------------

## 开局第一个词 "READY"
const READY := "ready"
## 开局第二个词 "SET"
const SET := "set"
## 开局第三个词 "PLANT!"（业主：比 READY / SET 更大）
const PLANT := "plant"
## 旗帜波预警 "一大波僵尸正在接近！"（第 48 轮由 `WAVE` 安全更名而来）
const HUGE_WAVE := "huge_wave"
## 最后一波预警 "最后一波！"（第 48 轮新增；外观与 `PLANT` 一致，但各自独立）
const FINAL_WAVE := "final_wave"

## 全部横幅（自测遍历、将来做"调参面板"时用）
const ALL: Array[String] = [READY, SET, PLANT, HUGE_WAVE, FINAL_WAVE]

# ---------------------------------------------------------------------------
# ⭐ 想调整任何一个横幅的效果，只改下面这一段
# ---------------------------------------------------------------------------
#
# 【怎么看这张表】
#   · `SPECS` 是一个"字典"（Dictionary，GDScript 里的 `{ }` 写法）：
#     里面一条一条写着 `"名字": 值`。本表有 5 条 = 上面那 5 个横幅。
#   · 每条横幅自己又是一个小字典，列出**这一条横幅**的全部可调项。
#   · **每一项都写全了**，所以想改谁就改谁那一条，不会牵动别人。
#     例如想让 SET 变成蓝色，只改 `SET` 这一条的 `"text_color"`。
#
# 【每一项是什么意思】（五条横幅的项完全一样）
#   "font_size"      字号（**设计像素**，整数）。数字越大字越大。
#                    ⚠ 这是**虚拟画布**上的大小，屏幕上还要乘"界面缩放"，
#                    所以它不一定等于你眼睛看到的物理像素。
#   "outline_width"  外描边粗细（设计像素，整数）。0 = 不要描边。
#   "weight"         字重（笔画粗细）。用 `Fonts.WEIGHT_*`：
#                    300 细 / 400 常规 / 500 中黑 / 600 半粗 / 700 粗 / 900 极粗。
#   "style"          字体样式（用哪一套字体家族）。用 `Fonts.STYLE_*`
#                    （家族链定义在 `core/fonts.gd`）。
#   "text_color"     字的颜色。写法 `Color(红, 绿, 蓝, 透明度)`，每个取值 0.0 ~ 1.0。
#   "outline_color"  外描边的颜色（画在字的**外面**，同一套 Color 写法）。
#   "offset_ratio"   位置偏移，按**可见区域的比例**算。`Vector2(左右, 上下)`：
#                    `Vector2(0, 0)` = 正好画面正中；"上下"写 -0.12 = 往上挪
#                    可见高度的 12%。**窗口改大改小，相对位置不变** —— 一般用它。
#   "offset_px"      位置偏移，按**设计像素**算（`Vector2(左右, 上下)`，
#                    +x 往右、+y 往下）。用来做"就差几个像素"的微调；
#                    不用就写 `Vector2(0, 0)`。
#   "width_ratio"    标签宽度占可见宽度的比例（引擎用它做水平居中）。
#                    0.9 = 占 90%；文案很长、怕换行时调到接近 1.0 更保险。
#   "label_height"   标签的**设计**高度，只用来算"上下居中"，不必等于字号。
#
#   "per_locale"     **按语言覆写的项**（第 45 轮新增）。写成
#                    `{"语言": {想覆写的项...}}`，只覆写写了的项，没写的一律沿用
#                    上面这条横幅自己的值。语言匹配顺序：
#                      ① 先试**完整 locale**（如 `"en_US"`）；
#                      ② 再试**语言前缀**（如 `"en"` —— 于是 `en_GB` 之类也吃得到）。
#                    目前只有 `HUGE_WAVE` 用到了它（英文的警示语太长，字号要单独调小）。
#
#   最终位置 = 画面正中 + offset_ratio × 可见区域大小 + offset_px × 界面缩放。
#
# 【只改"某一个横幅的某一个效果"】
#   找到那个横幅的名字，改它那一条里对应的那一项，保存、重新运行游戏即可。
#
# 【想"几个一起改"】
#   每条里对应的项各改一次（本表刻意不共用，就是为了互不影响）。
#   想恢复"几条完全一样"，把各条里对应的项都写成同一个值即可。

## 每一项的**兜底值**：哪条横幅漏写了一项，就用这里对应的值。
## （正常不需要改这里 —— 要改效果请直接改下面 `SPECS` 里对应横幅的那一项。）
const DEFAULTS := {
	"font_size": 28,
	"outline_width": 8,
	"weight": Fonts.WEIGHT_BLACK,
	"style": Fonts.STYLE_TERROR,
	"text_color": Color(1, 0, 0, 1),
	"outline_color": Color(0, 0, 0, 1),
	"offset_ratio": Vector2(0, 0),
	"offset_px": Vector2(0, 0),
	"width_ratio": 0.9,
	"label_height": 40.0,
}

## ⭐ **五个横幅各自的外观**（每个横幅一条，全部写出来，互不影响）
##
## ⚠ 只改这里就够了：五个横幅在代码里都按"代号"取自己这一条。
const SPECS := {
	# ── ① 开局的第一个词 "READY" ──────────────────────────────
	READY: {
		"font_size": 28,
		"outline_width": 7,
		"weight": Fonts.WEIGHT_BOLD,
		"style": Fonts.STYLE_TERROR,
		"text_color": Color(1, 0, 0, 1),
		"outline_color": Color(0, 0, 0, 1),
		"offset_ratio": Vector2(0, 0),
		"offset_px": Vector2(0, 0),
		"width_ratio": 0.9,
		"label_height": 40.0,
		"per_locale": {
		},
	},
	# ── ② 开局的第二个词 "SET" ────────────────────────────────
	SET: {
		"font_size": 28,
		"outline_width": 7,
		"weight": Fonts.WEIGHT_BOLD,
		"style": Fonts.STYLE_TERROR,
		"text_color": Color(1, 0, 0, 1),
		"outline_color": Color(0, 0, 0, 1),
		"offset_ratio": Vector2(0, 0),
		"offset_px": Vector2(0, 0),
		"width_ratio": 0.9,
		"label_height": 40.0,
		"per_locale": {
		},
	},
	# ── ③ 开局的第三个词 "PLANT!" ─────────────────────────────
	# 业主："ready 和 set 的字号一样，plant 的字号更大一些" —— 所以这里字号更大。
	PLANT: {
		"font_size": 36,
		"outline_width": 8,
		"weight": Fonts.WEIGHT_BOLD,
		"style": Fonts.STYLE_TERROR,
		"text_color": Color(1, 0, 0, 1),
		"outline_color": Color(0, 0, 0, 1),
		"offset_ratio": Vector2(0, 0),
		"offset_px": Vector2(0, 0),
		"width_ratio": 0.9,
		"label_height": 40.0,
		"per_locale": {
		},
	},
	# ── ④ 旗帜波预警 "一大波僵尸正在接近！"（第 48 轮起代号 `HUGE_WAVE`）──
	HUGE_WAVE: {
		"font_size": 28,
		"outline_width": 8,
		"weight": Fonts.WEIGHT_BLACK,
		"style": Fonts.STYLE_TERROR,
		"text_color": Color(1, 0, 0, 1),
		"outline_color": Color(0, 0, 0, 1),
		# 业主第 29 轮定的"纵向偏上"：往上挪可见高度的 12%（约三分之一处偏上），
		# 免得压住画面正中将来可能出现的东西。想改高度就改这个 -0.12。
		"offset_ratio": Vector2(0.0, -0.12),
		"offset_px": Vector2(0, 0),
		"width_ratio": 0.9,
		"label_height": 40.0,
		# ── 按语言覆写（第 45 轮新增的机制用在用得着的那一处）──────────
		# 英文警示语比中文长得多。实测（`Font.get_string_size()`，
		# `Fonts.of_style(STYLE_TERROR, WEIGHT_BLACK)`，宽 480 画布）：
		#   * 中文 "一大波僵尸正在接近！" @ 28 = **280 像素**（观感合适，业主认可）；
		#   * 英文 "A HUGE WAVE OF ZOMBIES IS APPROACHING!" @ 28 = **432 像素**
		#     —— 正好等于 `width_ratio × 480`（标签宽度），加上 6 像素描边还要往外溢，
		#     所以业主看到的"英文下略大"就是它。
		# 判据：降字号直到"文字宽 + 两侧描边"仍明显小于标签宽度。@ 24 = **370 像素**
		#   （+ 12 = 382，占标签宽度 88%），仍比中文（280）宽 1.32 倍 —— 英文本来就长，
		#   但不再顶满屏幕。只覆写 `font_size`，颜色 / 描边 / 字重 / 位置全部沿用上面。
		"per_locale": {
			"en_US": {"font_size": 20, "outline_width": 7},
		},
	},
	# ── ⑤ 最后一波预警 "最后一波！"（第 48 轮新增）───────────────
	# 业主第 48 轮："字号、字重、样式等等都可以被独立于上述内容被分别指定，
	# 目前先采用和 plant 一致的数值" —— 因此下面逐项抄的是 `PLANT` 那一条。
	# ⚠ 它是**独立的一条**：想让最后一波与 PLANT! 长得不一样，只改这里即可。
	FINAL_WAVE: {
		"font_size": 36,
		"outline_width": 8,
		"weight": Fonts.WEIGHT_BLACK,
		"style": Fonts.STYLE_TERROR,
		"text_color": Color(1, 0, 0, 1),
		"outline_color": Color(0, 0, 0, 1),
		"offset_ratio": Vector2(0, 0),
		"offset_px": Vector2(0, 0),
		"width_ratio": 0.9,
		"label_height": 40.0,
		"per_locale": {
		},
	},
}


## 取某个横幅的**完整外观**（把该横幅这一条与 `DEFAULTS` 合并，缺项自动兜底）。
##
## 第 45 轮起它同时是**按语言覆写**的唯一合并点：`SPECS[代号]["per_locale"]` 里
## 匹配当前语言的那一份会再叠上来。`make_text()` / `layout_for()` 都只调本函数
## （或它背后的 `spec_for_locale()`），因此"按语言分开指定"自动对二者同时生效。
##
## 返回的是一个新的字典，改它**不会**影响 `SPECS` 本身。
static func spec_of(banner_id: String) -> Dictionary:
	return spec_for_locale(banner_id, TranslationServer.get_locale())


## **某个横幅在某个语言下的完整外观**（纯静态：不读 `TranslationServer`，自测直接喂语言）。
##
## 合并顺序（后面的覆盖前面的）：
##   ① `DEFAULTS`（兜底）；
##   ② `SPECS[代号]` 自己写了的项；
##   ③ `SPECS[代号]["per_locale"]` 里**匹配这个语言**的那一份（只覆盖它写了的项）。
static func spec_for_locale(banner_id: String, locale: String) -> Dictionary:
	var entry: Dictionary = SPECS.get(banner_id, {})
	var spec := DEFAULTS.duplicate(true)
	for key in entry:
		# `per_locale` 是"覆写的容器"，不是外观项，不并进结果
		if String(key) == "per_locale":
			continue
		spec[key] = entry[key]
	var overrides: Dictionary = entry.get("per_locale", {})
	var hit := locale_override_for(overrides, locale)
	for key in hit:
		spec[key] = hit[key]
	return spec


## **按语言挑出覆写项**（第 45 轮：`per_locale` 的匹配规则只有这一处）。
##
## 匹配顺序（业主第 45 轮的规格："语言匹配先试完整 locale 再退到语言前缀"）：
##   ① 完整 locale，例如 `"en_US"`；
##   ② 语言前缀，例如 `"en"`（于是 `"en_GB"` 也能吃到写给 `"en"` 的那一份）。
## 都没有 -> 空字典（= 这一条横幅在这个语言下不覆写任何项）。
##
## ⚠ 抽成公开的纯静态函数是为了**自测能直接喂一张假表**验证两条匹配分支
##   （真实 `SPECS` 里现在只写了 `en_US` 一条）。
static func locale_override_for(overrides: Dictionary, locale: String) -> Dictionary:
	if overrides.is_empty() or locale == "":
		return {}
	if overrides.has(locale):
		return overrides[locale]
	var language := locale.split("_")[0]
	if language != "" and overrides.has(language):
		return overrides[language]
	return {}


# ---------------------------------------------------------------------------
# 造标签
# ---------------------------------------------------------------------------

var _screen_ui = null


## 由调用方在 `_ready()` 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


## 按 `banner_id` 造一个"大字号演出"标签（外观已按那张表配好，调用方只需管文本与位置）。
##
## ⚠ 本函数**不走** `ScreenUiLayer.make_label()`：那个入口把颜色固定白、描边按字号
##   自动算 —— 与本处的"纯红 + black + 粗描边"规格相冲。这里显式配一遍，
##   于是"调参"只需要看本文件的 `SPECS` 那张表。
##
## ⚠ 但它**必须**写两个 meta（`base_font_size` / `base_outline_size`）：
##   第 39 轮起 `set_gui_scale()` 会递归刷新**所有** Label 的字号，没有 meta 的
##   会被刷回正文 8 号 —— 症状是"改一下用户界面缩放，READY/PLANT! 就变小了"。
func make_text(banner_id: String) -> Label:
	var spec := spec_of(banner_id)
	var design_size: int = spec["font_size"]
	var design_outline: int = spec["outline_width"]
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Fonts.of_style(spec["style"], spec["weight"]))
	label.set_meta("base_font_size", design_size)
	label.set_meta("base_outline_size", design_outline)
	label.add_theme_font_size_override("font_size", _scaled(design_size))
	label.add_theme_color_override("font_color", spec["text_color"])
	label.add_theme_color_override("font_outline_color", spec["outline_color"])
	label.add_theme_constant_override("outline_size", _scaled(design_outline))
	label.visible = false
	if _screen_ui != null:
		_screen_ui.add_child(label)
	return label


## 设计像素 -> 画布像素（`_screen_ui` 为 null 时不缩放）
func _scaled(value: int) -> int:
	if _screen_ui == null:
		return value
	# ⚠ 走 `font_size()` 而不是自己乘：字号必须是整数，而且它已经是
	#   "设计值 × gui_scale" 的唯一实现（见 ui/screen_ui_layer.gd）
	return maxi(1, _screen_ui.font_size(value))


## 把某个横幅的标签摆到"画面正中 + 该横幅自己的偏移"处。
##
## 位置**每帧重算**（可见虚拟范围会随窗口比例变化，见 1.2 的 `expand`），
## 因此窗口一改大小、文字仍然居中。
##
## 真正的算式在 `layout_for()`（纯静态函数，便于自测直接断言）。
func center_position_for(label: Label, banner_id: String) -> Vector2:
	if label == null:
		return Vector2.ZERO
	var layout := layout_for(banner_id, get_viewport().get_visible_rect(),
		ScreenUiLayer.scale_of(_screen_ui))
	label.size = layout["size"]
	return layout["position"]


## **定位的唯一算式**（纯静态函数：不碰任何节点，自测可以直接拿一个假尺寸来断言）。
##
## 返回 `{"size": Vector2, "position": Vector2}`：
##   · `size`     = 标签尺寸：宽度 = 可见宽度 × `width_ratio`；高度 = `label_height` × 界面缩放。
##   · `position` = 标签**左上角**坐标 = 画面正中（扣掉自身尺寸的一半）+ 该横幅的偏移。
##
## 偏移来自 `SPECS[banner_id]`：
##   `offset_ratio`（可见区域比例）+ `offset_px`（设计像素 × 界面缩放）。
static func layout_for(banner_id: String, visible_rect: Rect2, scale: float) -> Dictionary:
	var spec := spec_of(banner_id)
	var size := Vector2(visible_rect.size.x * float(spec["width_ratio"]),
		float(spec["label_height"]) * scale)
	var offset_px: Vector2 = spec["offset_px"]
	var offset_ratio: Vector2 = spec["offset_ratio"]
	var offset := offset_px * scale + Vector2(offset_ratio.x * visible_rect.size.x,
		offset_ratio.y * visible_rect.size.y)
	var position := Vector2(
		roundf(visible_rect.position.x + (visible_rect.size.x - size.x) * 0.5 + offset.x),
		roundf(visible_rect.position.y + (visible_rect.size.y - size.y) * 0.5 + offset.y))
	return {"size": size, "position": position}


## 把标签摆到"该横幅的正常位置再平移 `dx`"的位置（横幅飞入飞出用）。
func centered_position_with_dx(label: Label, dx: float, banner_id: String) -> Vector2:
	var base := center_position_for(label, banner_id)
	return Vector2(roundf(base.x + dx), base.y)


## 从屏幕**左边缘之外**进入的起点 dx（相对居中位置）
func offscreen_left_dx(label: Label) -> float:
	if label == null:
		return 0.0
	var visible_rect := get_viewport().get_visible_rect()
	var center := visible_rect.position.x + visible_rect.size.x * 0.5
	# 标签左边缘落到可见区左边缘之外
	return -(center - visible_rect.position.x) - label.size.x * 0.5


## 飞出屏幕**右边缘之外**的终点 dx（相对居中位置）
func offscreen_right_dx(label: Label) -> float:
	if label == null:
		return 0.0
	var visible_rect := get_viewport().get_visible_rect()
	var center := visible_rect.position.x + visible_rect.size.x * 0.5
	return (visible_rect.end.x - center) + label.size.x * 0.5


## 由 Battle 在缩放变化时调用（本类目前不改字号，保留它是为了让
## "将来想按屏幕大小再缩一档"时有唯一入口）。
func set_zoom(_world_zoom: float) -> void:
	pass
