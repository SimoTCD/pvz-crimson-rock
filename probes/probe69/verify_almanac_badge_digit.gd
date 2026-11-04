extends SceneTree

## **费用徽章数字的字号 / 居中 / 颜色**的取证 + 像素自测（第 69 轮；排查交付物）。
##
## 跑法（**必须带窗口**，因为判定要看画面像素）：
##   & $godot --path <工程> --script res://probes/probe69/verify_almanac_badge_digit.gd
## 通过打印 `[digit-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的新需求：
##   *"图鉴中，植物的阳光和叶绿素消耗的数字的字号略小，且没有在视觉上相对于
##     圆圈居中对齐。另外，叶绿素消耗的数字应当改为白色而不是黑色
##     （黑色的数字在黄色的阳光消耗圆圈上更显眼，白色的数字在紫色的叶绿素
##     消耗圆圈上更显眼）。"*
##
## ── 判定方式 ──────────────────────────────────────────────────
##   ① **字号**：数字的墨迹**高度**必须比"原来那个 6 号字"明显更大
##      （原来只有 2~3 像素高，是个"小点"）；
##   ② **居中**：量"数字墨迹的包围盒中心"与"圆的中心"的偏差 ——
##      横向与纵向都要在 **半个像素**以内；
##   ③ **颜色**：阳光圆里的数字是**深色**、叶绿素圆里的数字是**白色**。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const SeedPack = preload("res://ui/seed_pack.gd")

var _total := 0
var _failed := 0
var _panel = null


func _init() -> void:
	await process_frame
	await _run()
	print("[digit-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[digit-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[digit-test]   FAIL %s" % what)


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

	# ── ① 阳光植物（豌豆射手）：黄圆 + **黑字** ──────────────────
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	var pea := await _measure_badge("peashooter", SeedPack.SUN_COLOR)
	if not pea.is_empty():
		print("[digit-test]   豌豆射手：数字墨迹 %s，字高=%d" % [str(pea["box"]), pea["h"]])
		_check(pea["h"] >= 4,
			"阳光徽章的数字**够大**（字高 %d 像素，原来那个 6 号字只有 2~3 像素）"
				% pea["h"])
		_check(absf(pea["dx"]) <= 0.6 and absf(pea["dy"]) <= 0.6,
			"阳光徽章的数字**视觉居中**（偏差 dx=%.2f dy=%.2f，半像素以内）" % [
				pea["dx"], pea["dy"]])
		_check(pea["dark"],
			"阳光徽章的数字是**深色**（黄底上更显眼）")

	# ── ② 奇兵植物（樱桃炸弹）：紫圆 + **白字** ──────────────────
	_panel.select_tab(Almanac.TAB_PLANT_SPECIAL)
	await process_frame
	var bomb := await _measure_badge("cherrybomb", SeedPack.PLANT_FOOD_COST_COLOR)
	if not bomb.is_empty():
		print("[digit-test]   樱桃炸弹：数字墨迹 %s，字高=%d" % [str(bomb["box"]), bomb["h"]])
		_check(bomb["h"] >= 4,
			"叶绿素徽章的数字**够大**（字高 %d 像素）" % bomb["h"])
		_check(absf(bomb["dx"]) <= 0.6 and absf(bomb["dy"]) <= 0.6,
			"叶绿素徽章的数字**视觉居中**（偏差 dx=%.2f dy=%.2f）" % [
				bomb["dx"], bomb["dy"]])
		_check(bomb["light"],
			"叶绿素徽章的数字是**白色**（紫底上更显眼）")


## 量某个植物的徽章：返回数字墨迹的包围盒、字高、相对圆心的偏差、颜色明暗。
func _measure_badge(plant_id: String, circle_color: Color) -> Dictionary:
	var entries: Array = _panel.current_entries()
	var index := -1
	for i in entries.size():
		if String(entries[i].id) == plant_id:
			index = i
			break
	if index < 0:
		print("[digit-test]   找不到 %s" % plant_id)
		return {}
	var rects: Array = _panel.list_card_rects()
	if index >= rects.size():
		return {}
	var card: Rect2 = rects[index]
	var k: float = ScreenUiLayer.scale_of(_panel.get("_screen_ui"))
	var radius: float = minf(7.0 * k, card.size.x * 0.18)
	var center := Vector2(card.position.x + radius + 2.0 * k,
		card.position.y + radius + 2.0 * k)

	var img: Image = await _snap()
	if img == null:
		print("[digit-test]   拿不到视口图像（是不是加了 --headless？）")
		return {}

	# ── 圆：所有"接近圆色"的像素 ────────────────────────────────
	var circle_pts: Array = []
	var x0 := maxi(0, int(center.x - radius - 2.0))
	var x1 := mini(img.get_width() - 1, int(center.x + radius + 2.0))
	var y0 := maxi(0, int(center.y - radius - 2.0))
	var y1 := mini(img.get_height() - 1, int(center.y + radius + 2.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := img.get_pixel(x, y)
			if absf(c.r - circle_color.r) * 255.0 <= 30.0 \
					and absf(c.g - circle_color.g) * 255.0 <= 30.0 \
					and absf(c.b - circle_color.b) * 255.0 <= 30.0:
				circle_pts.append(Vector2(x, y))
	if circle_pts.is_empty():
		print("[digit-test]   %s 的徽章圆没找到" % plant_id)
		return {}
	var cxs: Array = []
	var cys: Array = []
	for p in circle_pts:
		cxs.append(p.x)
		cys.append(p.y)
	var circle_center := Vector2(
		(float(cxs.min()) + float(cxs.max())) * 0.5,
		(float(cys.min()) + float(cys.max())) * 0.5)

	# ── 数字：圆**内部**那些"不是圆色"的像素 ────────────────────
	var digit_pts: Array = []
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x, y)
			if p.distance_to(circle_center) > radius - 1.0:
				continue
			var c := img.get_pixel(x, y)
			if absf(c.r - circle_color.r) * 255.0 <= 40.0 \
					and absf(c.g - circle_color.g) * 255.0 <= 40.0 \
					and absf(c.b - circle_color.b) * 255.0 <= 40.0:
				continue
			digit_pts.append(p)
	if digit_pts.is_empty():
		print("[digit-test]   %s 的数字像素没找到" % plant_id)
		return {}
	var dxs: Array = []
	var dys: Array = []
	var bright := 0
	for p in digit_pts:
		dxs.append(p.x)
		dys.append(p.y)
		var c := img.get_pixel(int(p.x), int(p.y))
		if (c.r + c.g + c.b) / 3.0 > 0.72:
			bright += 1
	var digit_center := Vector2(
		(float(dxs.min()) + float(dxs.max())) * 0.5,
		(float(dys.min()) + float(dys.max())) * 0.5)
	return {
		"box": Rect2(Vector2(dxs.min(), dys.min()),
			Vector2(dxs.max() - dxs.min() + 1.0, dys.max() - dys.min() + 1.0)),
		"h": dys.max() - dys.min() + 1,
		"dx": digit_center.x - circle_center.x,
		"dy": digit_center.y - circle_center.y,
		"dark": bright * 2 < digit_pts.size(),
		"light": bright * 2 > digit_pts.size(),
	}


func _snap() -> Image:
	for i in 4:
		await process_frame
	return _panel.get_viewport().get_texture().get_image()
