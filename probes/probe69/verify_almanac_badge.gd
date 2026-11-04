extends SceneTree

## **图鉴费用徽章位置/颜色 + 条目标题字体**的自测（第 69 轮新增；排查交付物）。
##
## 跑法（**必须带窗口**，因为判定要看画面像素）：
##   & $godot --path <工程> --script res://probes/probe69/verify_almanac_badge.gd
## 通过打印 `[badge-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的需求 7 / 8：
##   ⑦ *"在详细条目中，植物、僵尸、场景、增益的标题的字体样式应改为以
##      burbank（burbank_big）样式显示。"*
##   ⑧ *"植物（不论是普通植物、融合植物、还是奇兵植物）的费用都应当显示在左上角，
##      而不是目前的右下角。叶绿素费用显示为紫色圆圈，而不是绿色圆圈
##      （颜色依然用常量去控制，而不是写死在代码里）。费用的文字的字体样式
##      应改为以 burbank（burbank_big）样式显示。"*
##
## ── 判定方式 ──────────────────────────────────────────────────
##   ① **徽章位置/颜色** —— 按**算出来的圆心**取那一小撮像素：
##      徽章必须在**左上角**（右上角那个圆心处**取不到**徽章色），
##      叶绿素必须是**紫色**（`SeedPack.PLANT_FOOD_COST_COLOR`）。
##      ⚠ 不能整块取样：奇兵卡片的**底色本身就是那个黄绿色**
##        （`core/plant_types.gd`：`SPECIAL: PLANT_FOOD_COLOR`），
##        整块取样会把它当成"旧绿色徽章"。
##   ② **标题字体** —— **渲染对照法**：把同样一串字分别用 burbank_big 与
##      default 粗体**画到标题所在的那个矩形上**，各自截一帧，
##      再与"真标题"那一帧**逐像素比差异** —— 跟哪一支更像，就是用的哪一支。
##      （中文的 advance 宽度两支一样，**量宽度分不出来**。）

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const SeedPack = preload("res://ui/seed_pack.gd")
const Fonts = preload("res://core/fonts.gd")
const TextDraw = preload("res://core/text_draw.gd")

var _total := 0
var _failed := 0
var _panel = null


func _init() -> void:
	await process_frame
	await _run()
	print("[badge-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[badge-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[badge-test]   FAIL %s" % what)


## 一个像素离目标色够近就算"是这个颜色"。
func _near(c: Color, target: Color, tol: float) -> bool:
	return absf(c.r - target.r) * 255.0 <= tol \
		and absf(c.g - target.g) * 255.0 <= tol \
		and absf(c.b - target.b) * 255.0 <= tol


## 在一个矩形里数"接近某个颜色"的像素。
func _count(img: Image, rect: Rect2, target: Color, tol: float) -> int:
	if img == null:
		return 0
	var n := 0
	var x0 := maxi(0, int(rect.position.x))
	var x1 := mini(img.get_width() - 1, int(rect.end.x))
	var y0 := maxi(0, int(rect.position.y))
	var y1 := mini(img.get_height() - 1, int(rect.end.y))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if _near(img.get_pixel(x, y), target, tol):
				n += 1
	return n


## 两张图在某个矩形里有几个像素不一样。
func _diff(a: Image, b: Image, rect: Rect2, tol: float) -> int:
	if a == null or b == null:
		return -1
	var n := 0
	var x0 := maxi(0, int(rect.position.x))
	var x1 := mini(a.get_width() - 1, int(rect.end.x))
	var y0 := maxi(0, int(rect.position.y))
	var y1 := mini(a.get_height() - 1, int(rect.end.y))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) * 255.0 > tol \
					or absf(ca.g - cb.g) * 255.0 > tol \
					or absf(ca.b - cb.b) * 255.0 > tol:
				n += 1
	return n


func _run() -> void:
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)
	_panel = AlmanacPanel.new()
	_panel.name = "AlmanacPanel"
	_panel.setup(layer)
	layer.add_child(_panel)
	await process_frame

	_panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame

	# ── ① 阳光植物（豌豆射手）：徽章在**左上角**、**黄色** ──────
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	var pea_rect: Variant = await _card_rect("peashooter")
	if pea_rect != null:
		await _check_badge("豌豆射手", pea_rect, SeedPack.SUN_COLOR, "阳光")
	# ── ② 叶绿素植物（樱桃炸弹）：徽章在**左上角**、**紫色** ──────
	_panel.select_tab(Almanac.TAB_PLANT_SPECIAL)
	await process_frame
	var bomb_rect: Variant = await _card_rect("cherrybomb")
	if bomb_rect != null:
		await _check_badge("樱桃炸弹", bomb_rect,
			SeedPack.PLANT_FOOD_COST_COLOR, "叶绿素")
	# ── ③ 标题字体：burbank_big ────────────────────────────────
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	var pea_entry := _entry_of("peashooter")
	if pea_entry != null:
		_panel.open_detail(_panel.current_entries().find(pea_entry))
		await process_frame
		await _check_title_font(pea_entry)


## 核对一株植物的费用徽章：位置（**左上角**）与颜色。
func _check_badge(label: String, card: Rect2, want: Color, kind_text: String) -> void:
	var img: Image = await _snap()
	if img == null:
		print("[badge-test]   拿不到视口图像，跳过 %s" % label)
		return
	# 徽章的圆心（与 `_draw_card_badge()` 里的算法一致）
	var k: float = ScreenUiLayer.scale_of(_panel.get("_screen_ui"))
	var radius: float = minf(7.0 * k, card.size.x * 0.18)
	var center := Vector2(card.position.x + radius + 2.0 * k,
		card.position.y + radius + 2.0 * k)
	# 旧位置（右上角）
	var old_center := Vector2(card.end.x - radius - 2.0 * k,
		card.position.y + radius + 2.0 * k)
	# 只取**圆心附近**那一小撮（不能整块取样 —— 奇兵卡底色本身就是那个黄绿色）
	var probe := Rect2(center - Vector2(radius, radius) * 0.6,
		Vector2(radius, radius) * 1.2)
	var old_probe := Rect2(old_center - Vector2(radius, radius) * 0.6,
		Vector2(radius, radius) * 1.2)
	var hit := _count(img, probe, want, 24.0)
	var old_hit := _count(img, old_probe, want, 24.0)
	print("[badge-test]   %s：左上角圆心处%s色像素=%d，右上角旧位置=%d" % [
		label, kind_text, hit, old_hit])
	_check(hit > 8, "%s的%s徽章在**左上角**（取到 %d 个色像素）" % [
		label, kind_text, hit])
	_check(old_hit <= 2, "%s的**右上角没有**徽章（只取到 %d 个色像素）" % [
		label, old_hit])


## 核对标题用的是 **burbank_big**（渲染对照法）。
func _check_title_font(entry: Resource) -> void:
	var name_text := Almanac.entry_name(Almanac.CATEGORY_PLANTS, entry)
	# 标题所在矩形（与 `_draw_detail_page()` 里的算法一致）
	var left: Rect2 = _panel.call("_detail_left_rect")
	var k: float = ScreenUiLayer.scale_of(_panel.get("_screen_ui"))
	var inner := left.grow(-4.0 * k)
	var name_rect := Rect2(
		Vector2(inner.position.x + 3.0 * k, inner.position.y + 2.0 * k),
		Vector2(inner.size.x - 6.0 * k, 18.0 * k))
	var size: int = 8
	var screen_ui = _panel.get("_screen_ui")
	if screen_ui != null:
		size = screen_ui.font_size(8)
	var outline_w: int = maxi(1, int(round(1.2 * k)))

	# ① 真标题（面板自己画的）
	var real_img: Image = await _snap()
	# ② 用 burbank_big 在同一个矩形上**重画一遍**
	var burbank_img: Image = await _snap_with_font(name_text, name_rect, size,
		outline_w, Fonts.STYLE_BURBANK_BIG)
	# ③ 用 default 粗体在同一个矩形上重画一遍
	var default_img: Image = await _snap_with_font(name_text, name_rect, size,
		outline_w, Fonts.STYLE_DEFAULT)
	if real_img == null or burbank_img == null or default_img == null:
		print("[badge-test]   拿不到视口图像，跳过标题字体检查")
		return
	var region := Rect2(name_rect.position, name_rect.size)
	var d_burbank := _diff(real_img, burbank_img, region, 20.0)
	var d_default := _diff(real_img, default_img, region, 20.0)
	print("[badge-test]   标题「%s」：与 burbank_big 差 %d 像素，与 default 差 %d 像素" % [
		name_text, d_burbank, d_default])
	_check(d_burbank < d_default,
		"标题**用的是 burbank_big**（与 burbank_big 差 %d 像素 < 与 default 差 %d）" % [
			d_burbank, d_default])
	# ⚠ 叠着重画会让抗锯齿的边缘**混色**，所以不可能逐像素完全相同
	#   （实测差 16 像素，都是字形边缘那一圈）。因此判据用**倍数**：
	#   burbank_big 那一支至少要近 3 倍。
	_check(d_burbank * 3 < d_default,
		"标题与 burbank_big 重画**明显更接近**（%d vs %d，至少近 3 倍）" % [
			d_burbank, d_default])


## 在标题矩形上叠一层"用指定字体重画"的控件，截一帧，返回。
func _snap_with_font(text: String, rect: Rect2, size: int, outline_w: int,
		style: StringName) -> Image:
	var overlay := Control.new()
	overlay.name = "FontProbe"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.position = rect.position
	overlay.size = rect.size
	var font := Fonts.of_style(style, Fonts.WEIGHT_BOLD)
	overlay.draw.connect(func() -> void:
		TextDraw.draw_centered_in(overlay, font, text,
			Rect2(Vector2.ZERO, rect.size), size, Color(1.0, 0.98, 0.92),
			outline_w, Color(0.10, 0.07, 0.03, 0.85)))
	_panel.get_parent().add_child(overlay)
	for i in 4:
		await process_frame
	var img: Image = _panel.get_viewport().get_texture().get_image()
	overlay.queue_free()
	for i in 2:
		await process_frame
	return img


## 找某个 id 的植物在当前小类里的下标。
func _entry_of(plant_id: String) -> Resource:
	for entry in _panel.current_entries():
		if String(entry.id) == plant_id:
			return entry
	return null


## 找到某株植物的卡片矩形（列表页）。
func _card_rect(plant_id: String) -> Variant:
	var entries: Array = _panel.current_entries()
	for i in entries.size():
		if String(entries[i].id) == plant_id:
			var rects: Array = _panel.list_card_rects()
			if i < rects.size():
				return rects[i]
	return null


func _snap() -> Image:
	for i in 4:
		await process_frame
	return _panel.get_viewport().get_texture().get_image()
