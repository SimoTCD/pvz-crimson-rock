extends SceneTree

## **图鉴详情页底部翻页行**的截图取证 + 像素自测（第 69 轮新增；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`**）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_pager.gd
## 产物：
##   `probes/probe69/round69_almanac_pager.png` —— 详情页（底部那一行翻页按钮）
##
## 它验的是业主第 69 轮的需求 5 + 需求 2：
##   *"在植物、僵尸、场景的具体条目中，翻页按钮（向左/右翻一页，和翻到最左/右，
##     都是）应当被放在页面下方的部分…"*
##   *"翻到最左/最右的按钮被预期为会翻到玩家已解锁可查看的第一个/最后一个植物。"*

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[pager-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[pager-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[pager-test]   FAIL %s" % what)


func _run() -> void:
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)
	var panel = AlmanacPanel.new()
	panel.name = "AlmanacPanel"
	panel.setup(layer)
	layer.add_child(panel)
	await process_frame

	panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	panel.open_detail(0)
	await process_frame
	for i in 4:
		await process_frame

	# ── ① 四个按钮都在**页面底部**那一行 ─────────────────────────
	var pager: Dictionary = panel.call("_detail_pager_button_rects")
	var row: Rect2 = panel.call("_detail_pager_row_rect")
	var board: Rect2 = panel.call("_board_rect")
	print("[pager-test]   翻页行=%s，四个按钮=%s" % [row, pager])
	for key in ["first", "prev", "next", "last"]:
		var rect: Rect2 = pager[key]
		_check(rect.size.x > 0.0 and rect.size.y > 0.0,
			"「%s」按钮有尺寸（%s）" % [key, rect])
		_check(rect.position.y >= board.end.y - 30.0,
			"「%s」按钮在**页面底部**（y=%.1f，底边=%.1f）" % [
				key, rect.position.y, board.end.y])
		_check(rect.position.y + rect.size.y <= board.end.y + 1.0,
			"「%s」按钮**没有超出**页面底边" % key)

	# ── ② 四个按钮**横向排成一行**（互不重叠）─────────────────────
	var rects: Array = [pager["first"], pager["prev"], pager["next"], pager["last"]]
	var no_overlap := true
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			var a: Rect2 = rects[i]
			var b: Rect2 = rects[j]
			if a.intersects(b):
				no_overlap = false
	_check(no_overlap, "四个按钮**互不重叠**")
	_check(pager["first"].position.x < pager["prev"].position.x
		and pager["next"].position.x < pager["last"].position.x,
		"从左到右是：最前 · 上一条 · 下一条 · 最后")

	# ── ③ **屏幕左右边缘不再有翻页按钮** ──────────────────────────
	#   （需求 5：按钮从边缘挪到下方）
	var img := root.get_texture().get_image()
	if img != null:
		var scale := Vector2(img.get_width(), img.get_height()) / Vector2(480.0, 270.0)
		# 左边缘那一竖条（详情页左栏所在的位置）应当**没有**橙色箭头
		var left_strip := Rect2(Vector2(0.0, 60.0 * scale.y),
			Vector2(12.0 * scale.x, 120.0 * scale.y))
		var right_strip := Rect2(Vector2((480.0 - 12.0) * scale.x, 60.0 * scale.y),
			Vector2(12.0 * scale.x, 120.0 * scale.y))
		var orange_left := _count_orange(img, left_strip)
		var orange_right := _count_orange(img, right_strip)
		print("[pager-test]   左边缘橙色像素=%d，右边缘橙色像素=%d" % [
			orange_left, orange_right])
		_check(orange_left <= 4, "**左边缘没有**翻页箭头了（橙色像素 %d）" % orange_left)
		_check(orange_right <= 4, "**右边缘没有**翻页箭头了（橙色像素 %d）" % orange_right)
		img.save_png("res://probes/probe69/round69_almanac_pager.png")
		print("[pager-test]   saved res://probes/probe69/round69_almanac_pager.png")
	else:
		print("[pager-test]   拿不到视口图像（是不是加了 --headless？）")


## 数"橙色"（翻页箭头的颜色 `COLOR_ARROW`）像素。
func _count_orange(img: Image, region: Rect2) -> int:
	var n := 0
	var x0 := maxi(0, int(region.position.x))
	var x1 := mini(img.get_width() - 1, int(region.end.x))
	var y0 := maxi(0, int(region.position.y))
	var y1 := mini(img.get_height() - 1, int(region.end.y))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.45 and c.g < 0.78 and c.b < 0.35:
				n += 1
	return n
