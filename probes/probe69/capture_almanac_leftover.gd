extends SceneTree

## **图鉴「退出条目后文字残留」的截图取证 + 像素级自检**（第 69 轮新增；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`** —— 无头模式下视口纹理拿不到）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_leftover.gd
## 产物：
##   `probes/probe69/round69_almanac_leftover_before.png` —— 列表页（**没进过条目**）
##   `probes/probe69/round69_almanac_leftover_after.png`  —— 列表页（**进过条目再退出来**）
##
## ── 它验的是业主第 69 轮需求 1 ───────────────────────────────
##   *"如果你进入了一个植物、僵尸或场景的具体条目，从而屏幕中出现了介绍文字，
##   那么当你退出这个条目并返回上一级时，这些文字并没有被正确的清除，
##   而是一直留在了屏幕上面"*
##
## ── 判别方法：**两张图必须逐像素相同** ───────────────────────
##   流程：开图鉴 -> 植物 -> 记住列表页画面（before）
##        -> 打开「豌豆射手」的详情页（简介页有介绍文字）
##        -> 按返回（back()）-> 记住列表页画面（after）
##   如果退出来之后画面和 before **有任何差别**，就说明有东西没被清掉。
##
##   ⚠ 左栏的立绘层有"呼吸"idle 动画（`sin(_idle_t)`），会一直动 ——
##     所以**只比对右侧正文区**，不看左栏（立绘层本来就在详情页才显示，
##     列表页上它已经被 `_portrait_layer.visible = detail` 藏起来了）。
##   ⚠ 页面切换有滑入动画（`_sliding`），所以每一帧都要多等几帧再截图。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 两张图允许的最大差异像素数（0 = 逐像素完全相同）。
const MAX_DIFF := 0


func _init() -> void:
	await process_frame
	await _run()
	quit()


func _run() -> void:
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)

	var panel = AlmanacPanel.new()
	panel.name = "AlmanacPanel"
	panel.setup(layer)
	layer.add_child(panel)
	await process_frame

	# ── 进图鉴 -> 植物 ──────────────────────────────────────────
	panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	# 找到「豌豆射手」
	var entries: Array = panel.current_entries()
	var target := -1
	for i in entries.size():
		if String(entries[i].id) == "peashooter":
			target = i
			break
	if target < 0:
		print("[leftover-cap] FAIL 列表里找不到「豌豆射手」")
		return

	# ── ① before：列表页（没进过条目）──────────────────────────
	var before := await _snap(panel, "round69_almanac_leftover_before%s.png" % _suffix())

	# ── ② 进条目（简介页有介绍文字）再退出来 ────────────────────
	panel.open_detail(target)
	await process_frame
	# 让正文真的画出来
	for i in 4:
		await process_frame
	var in_detail := await _snap(panel,
		"round69_almanac_leftover_detail%s.png" % _suffix())
	print("[leftover-cap] 详情页截图=%s" % str(in_detail))

	panel.back()
	await process_frame
	for i in 6:
		await process_frame
	var after := await _snap(panel, "round69_almanac_leftover_after%s.png" % _suffix())

	# ── ③ 比对右侧正文区 ───────────────────────────────────────
	var body: Rect2 = panel.call("_detail_body_rect")
	var scale := Vector2(before.get_width(), before.get_height()) / _viewport_size()
	var rect_px := Rect2(
		Vector2(body.position.x * scale.x, body.position.y * scale.y),
		Vector2(body.size.x * scale.x, body.size.y * scale.y))
	print("[leftover-cap] 正文区(像素)=%s" % rect_px)

	var diff := _count_diff(before, after, rect_px)
	print("[leftover-cap] 正文区差异像素=%d" % diff)
	if diff <= MAX_DIFF:
		print("[leftover-cap] OK 退出条目后正文区与「没进过条目」时**逐像素相同**")
	else:
		print("[leftover-cap] FAIL 退出条目后正文区还有 %d 个像素不一样 —— "
			% diff + "说明有东西没被清掉（业主需求 1）")


## 文件名后缀（`-- --suffix=_BROKEN` 用来留档"修之前"的画面）。
func _suffix() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--suffix="):
			return a.trim_prefix("--suffix=")
	return ""


## 截一帧并存盘，返回那张图。
##
## ⚠ **必须先把鼠标挪到同一个位置**再截图：这个脚本是**带窗口**跑的，
##   真实鼠标事件会被 Godot 派发，鼠标停在卡片上会给那张卡片加一圈
##   **悬停高亮**（`COLOR_ACCENT` 描边）—— 于是"进过条目"和"没进过条目"
##   两张图的高亮落在不同卡片上，**比对结果会飘**（实测 603~2505 不等）。
##   把鼠标挪到屏幕左上角（不在任何热区上）⇒ 两次的悬停状态**完全一致**。
func _snap(panel, out_name: String) -> Image:
	Input.warp_mouse(Vector2(3.0, 3.0))
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		print("[leftover-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return null
	var out := out_name
	if not out.begins_with("res://"):
		out = "res://probes/probe69/" + out
	img.save_png(out)
	print("[leftover-cap] saved %s" % out)
	return img


## 数两张图在 `region` 内有多少个不一样的像素。
func _count_diff(a: Image, b: Image, region: Rect2) -> int:
	if a == null or b == null:
		return -1
	var x0 := maxi(0, int(region.position.x))
	var x1 := mini(a.get_width() - 1, int(region.end.x))
	var y0 := maxi(0, int(region.position.y))
	var y1 := mini(a.get_height() - 1, int(region.end.y))
	var n := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)):
				n += 1
	return n


func _viewport_size() -> Vector2:
	var vp := root.get_viewport()
	if vp == null:
		return Vector2(480.0, 270.0)
	return vp.get_visible_rect().size
