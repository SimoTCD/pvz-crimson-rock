extends RefCounted

## **文字度量**（第 24 轮新增）：回答一个问题 —— **把一行字画在哪，才算「看起来」居中？**
##
## 所有"居中画一行字"的地方都走这里，于是"哪些字看起来偏了"只有一处要修。
##
## ── 为什么不能直接用 `Font.get_string_size()` ────────────────
##   业主第 24 轮：*"可能是因为目前使用的字体不是等宽字体，阳光消耗的文字和倒计时的
##   文字似乎并不总是能正确的居中对齐（尤其是在有数字 1 的情况下）。你会发现倒计时的
##   文字的括号总是因文字宽度的变化而'忽近忽远'。我期望在不使用等宽字体的情况下
##   让文字也是可以在视觉观感上居中对齐。"*
##
##   实测（`--headless` 探针，数据见设计文档 16.24）有两个独立的原因：
##
##   **① `get_string_size()` 返回的是「向上取整」之后的宽度。**
##     引擎内部是 `ceil(前进宽度)`，因此：
##       `"4"`   真实前进宽度 4.063 -> 报成 5.0
##       `"7.5"` 真实前进宽度 9.234 -> 报成 10.0
##       `"13"`  真实前进宽度 6.672 -> 报成 7.0
##     用这个数算左边界，误差在 0~1 虚拟像素之间**来回跳**（不是固定偏一个方向）。
##     在 4 倍放大下就是 0~4 物理像素的抖动 —— 这正是"忽近忽远"的直接原因。
##
##   **② 「前进宽度」不等于「墨迹」。**
##     字形两侧有边距（side bearing），墨迹的重心与前进方框的中心不重合，
##     而**比例字体下每个字符串的偏差都不一样**。业主张口就点出了"数字 1"：
##     Roboto Slab 的**数字是比例宽度**（实测 size 6：`0` 前进 3.42、`1` 前进 2.47），
##     所以含 1 的字符串本来就更窄，前进方框与墨迹的差不齐就更显眼。
##
##   修法：**按墨迹居中**。墨迹边界由引擎的字形包围盒算出
##   （`TextServer.font_get_glyph_offset()` + `font_get_glyph_size()`）。
##
## ── 误差有多大（实测，size 7 常规字重，单位 = 虚拟像素）──────
##   字符串        「前进宽度」居中误差   「墨迹」居中误差
##   `"4"`             −0.500                −0.031
##   `"8"`             +0.000                +0.070
##   `"18.5"`          −0.281                +0.156
##   `"(7.5)"`         −0.250                −0.117
##   -> 修好①+②之后，"同一个位置上的不同字符串"之间的**不一致**从
##      约 0.5~0.9 虚拟像素降到约 0.1~0.2（4 倍放大下 0.4~0.8 物理像素，肉眼不可辨）。
##
## ⚠ 剩下的那 0.1~0.2 像素来自字号极小时字形包围盒里的**固定内边距**占了大头
##   （size 4 的一个数字前进只有 2.3 像素，包围盒却有 5 像素宽）。
##   除非改用美术字，否则无法再往下压 —— 已经远小于一个物理像素。
##
## ── 代价与缓存 ──────────────────────────────────────────────
##   取墨迹要让引擎对这段文字**做一次排版**。引擎内部自己有排版缓存，
##   本文件再加一层字典缓存（键 = 字体实例 + 字号 + 文本），
##   于是"同一个 `(7.5)` 每帧都画"这件事在稳态下只是一次字典查找 ——
##   对低端机友好（见 PROJECT_RULES 的"低端机流畅"原则）。
##   缓存有硬上限，超了整体清空：这些字符串都很短，重建很便宜。
##
## 实现约定：不使用 class_name，一律通过
##   const TextMetrics = preload("res://core/text_metrics.gd")
## 引用。

## 缓存的最大条目数（超过就整体清空）。
##
## 取值依据：本作同时出现在屏幕上的**不同**文字串数量很少（植物名、阳光消耗、
## 冷却秒数、血条、倒计时），几百条足够覆盖"一个关卡里出现过的所有数值"。
const CACHE_LIMIT := 512

## 键 = "字体实例 id|字号|文本"，值 = {"advance": float, "ink": Rect2}
static var _cache: Dictionary = {}

## 键同上，值 = `Rect2`（**字形轮廓**的并集，见 `visual_bounds()`）。
## 单独一份缓存是因为取轮廓比"排列一次"贵，而只有极少数地方（卡牌圆里的数字）要它。
static var _visual_cache: Dictionary = {}


## 一段文字**视觉上居中**时，它应当从中心往左多少像素开始画。
##
## 这就是本文件唯一的对外用途：调用方写
##   `draw_string(font, Vector2(roundf(cx - half), y), text, ...)`
## 就能让**墨迹**居中于 `cx`（而不是让前进方框居中）。
##
## `font` 为 null 时返回 0（调用方本来就要处理 null 字体，不该在这里炸）。
static func optical_half_width(font: Font, text: String, font_size: int) -> float:
	if font == null or text == "":
		return 0.0
	var measured := measure(font, text, font_size)
	var ink: Rect2 = measured["ink"]
	if ink.size.x > 0.0:
		return ink.get_center().x
	# 没有任何墨迹（例如全是空格）：退化成"按前进宽度居中"
	return float(measured["advance"]) * 0.5


## 一段文字的**精确**前进宽度（虚拟像素）。
##
## ⚠ 与 `Font.get_string_size().x` **有意不同**：后者是 `ceil()` 之后的整数
##   （见文件头的原因①）。要"算左边界"一律用本函数。
static func advance_width(font: Font, text: String, font_size: int) -> float:
	if font == null or text == "":
		return 0.0
	return float(measure(font, text, font_size)["advance"])


## 一段文字**真正的视觉墨迹**边界（相对基线左端点），= 各字形**矢量轮廓**的并集。
##
## ── 与 `measure()["ink"]` 的区别（业主第 41 轮报的 bug 的根）──────────
##   `measure()["ink"]` 并起来的是**字形纹理盒**（`font_get_glyph_offset/size`）。
##   纹理盒为了抗锯齿，四周各留了约 1 虚拟像素的内边距，而且**上下不对称**
##   （实测 Burbank Big 7 号字："0" 的纹理盒 y = [-6, +2]，而真实轮廓 y = [-4.92, +0.19]）——
##   于是**纹理盒的中心比真实墨迹中心低约 0.37 虚拟像素**，用它居中会系统性偏。
##   轮廓是**矢量**（`font_get_glyph_contours()`），没有栅格化误差，它才是
##   "看起来的中心"。取不到轮廓（位图字体）时退化成 `measure()["ink"]`，不会更差。
static func visual_bounds(font: Font, text: String, font_size: int) -> Rect2:
	if font == null or text == "":
		return Rect2()
	var key := "%d|%d|%s" % [font.get_instance_id(), font_size, text]
	var cached = _visual_cache.get(key, null)
	if cached != null:
		return cached
	var bounds := _outline_bounds(font, text, font_size)
	if bounds.size.x <= 0.0 and bounds.size.y <= 0.0:
		bounds = measure(font, text, font_size)["ink"]
	if _visual_cache.size() >= CACHE_LIMIT:
		_visual_cache.clear()
	_visual_cache[key] = bounds
	return bounds


## 测量结果（带缓存）：`{"advance": float, "ink": Rect2}`。
##
## `ink` 是**相对绘制原点（基线左端）**的墨迹包围盒；全为空白时是空 Rect2。
static func measure(font: Font, text: String, font_size: int) -> Dictionary:
	if font == null or text == "":
		return {"advance": 0.0, "ink": Rect2()}
	var key := "%d|%d|%s" % [font.get_instance_id(), font_size, text]
	var cached = _cache.get(key, null)
	if cached != null:
		return cached
	var measured := _shape(font, text, font_size)
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[key] = measured
	return measured


## 清空缓存（字体链换了以后调用；自测也用它保证每次都是从零算一次）。
static func clear_cache() -> void:
	_cache.clear()
	_visual_cache.clear()


## 真正的测量：向 TextServer 要一次排版结果，把每个字形的围绕盒并起来。
##
## 为什么不用 `shaped_text_get_size()`：它同样是**向上取整**的（原因①），
## 因此前进宽度只能逐个字形累加 `advance` 得到。
static func _shape(font: Font, text: String, font_size: int) -> Dictionary:
	var ts := TextServerManager.get_primary_interface()
	if ts == null:
		return {"advance": 0.0, "ink": Rect2()}
	var shaped := ts.create_shaped_text()
	ts.shaped_text_add_string(shaped, text, font.get_rids(), font_size)
	var pen := 0.0
	var left := INF
	var right := -INF
	var top := INF
	var bottom := -INF
	for entry in ts.shaped_text_get_glyphs(shaped):
		var glyph: Dictionary = entry
		var rid: RID = glyph.get("font_rid", RID())
		var index := int(glyph.get("index", 0))
		# 字号是 Vector2i（横向排版写 (字号, 0)）—— 这是 TextServer 的签名要求
		var glyph_size := Vector2i(int(glyph.get("font_size", font_size)), 0)
		var origin: Vector2 = Vector2(pen, 0.0) + Vector2(glyph.get("offset", Vector2.ZERO))
		var box := Rect2(
			origin + ts.font_get_glyph_offset(rid, glyph_size, index),
			ts.font_get_glyph_size(rid, glyph_size, index))
		if box.size.x > 0.0:
			left = minf(left, box.position.x)
			right = maxf(right, box.end.x)
			top = minf(top, box.position.y)
			bottom = maxf(bottom, box.end.y)
		pen += float(glyph.get("advance", 0.0))
	ts.free_rid(shaped)
	var ink := Rect2()
	if left != INF:
		ink = Rect2(left, top, right - left, bottom - top)
	return {"advance": pen, "ink": ink}


## 真正的**轮廓**测量：排版一次，把每个字形的矢量轮廓并起来（见 `visual_bounds()`）。
##
## 与 `_shape()` 的差别只有一处：围绕盒换成 `font_get_glyph_contours()` 给出的轮廓点。
## 轮廓点已经是**相对字形原点（含左边距）**、并且以**基线为 y = 0、向上为负**，
## 因此加上 `origin`（笔位置 + 字形 offset）就是相对基线左端点的坐标，与 `_shape()` 同一坐标系。
static func _outline_bounds(font: Font, text: String, font_size: int) -> Rect2:
	var ts := TextServerManager.get_primary_interface()
	if ts == null:
		return Rect2()
	var shaped := ts.create_shaped_text()
	ts.shaped_text_add_string(shaped, text, font.get_rids(), font_size)
	var pen := 0.0
	var left := INF
	var right := -INF
	var top := INF
	var bottom := -INF
	for entry in ts.shaped_text_get_glyphs(shaped):
		var glyph: Dictionary = entry
		var rid: RID = glyph.get("font_rid", RID())
		var index := int(glyph.get("index", 0))
		var glyph_size := int(glyph.get("font_size", font_size))
		var origin: Vector2 = Vector2(pen, 0.0) + Vector2(glyph.get("offset", Vector2.ZERO))
		for contour in _glyph_contours(ts, rid, glyph_size, index):
			for point in contour["points"]:
				var p: Vector3 = point
				left = minf(left, origin.x + p.x)
				right = maxf(right, origin.x + p.x)
				top = minf(top, origin.y + p.y)
				bottom = maxf(bottom, origin.y + p.y)
		pen += float(glyph.get("advance", 0.0))
	ts.free_rid(shaped)
	if left == INF:
		return Rect2()
	return Rect2(left, top, right - left, bottom - top)


## 向 TextServer 要一个字形轮廓的**轮廓清单**（统一成 Array[Dictionary]）。
##
## `font_get_glyph_contours()` 在 4.x 里返回 `Array[Dictionary]`（每个字典一条轮廓，
## 键 `points` 是 `PackedVector3Array`）。这里两种形态都接，免得随引擎小版本变动而炸。
static func _glyph_contours(ts: TextServer, rid: RID, glyph_size: int,
		index: int) -> Array:
	var raw = ts.font_get_glyph_contours(rid, glyph_size, index)
	if raw is Dictionary:
		return [raw]
	if raw is Array:
		return raw
	return []
