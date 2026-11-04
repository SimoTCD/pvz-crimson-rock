extends SceneTree

## **图鉴「融合」页截图取证 + 像素级自检**（第 69 轮新增；属于排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`** —— 无头模式下视口纹理拿不到）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_fusion.gd
## 产物：`probes/probe69/round69_almanac_fusion.png`（图鉴「融合」页的实拍画面）。
##
## ── 它验的是业主第 69 轮需求 3 的**根因** ──────────────────────
##   图鉴详情页的正文画在一个 `clip_contents = true` 的**子控件**
##   `_detail_body_layer` 上（第 57 轮加的）。正文期间 `_canvas` 指向那个子控件，
##   绘制必须走 `_target()`。修之前 `_draw_shape()` / `_draw_wrapped_centered()`
##   **写死 `self`** —— 在别人的 draw 信号里调 `self.draw_*()` 会被引擎
##   **静默丢弃**（只报一行 "Drawing is only allowed inside this node's `_draw()`"）。
##   于是「融合」页的配方芯片**只剩底色**，植物名与图标**整块消失**。
##
## ── 为什么用"数像素"来验 ──────────────────────────────────────
##   `CanvasItem` 没有暴露绘制指令的内省接口（`has_method("get_draw_commands")`
##   实测为 false），所以只能**看画面**。
##   判别器 = **数正文区里"正好是植物卡牌底色"的像素**：
##   那个颜色只出现在芯片里的小图标上（芯片底色是它 `darkened(0.18)` 的暗色）。
##   ⇒ **修之前 = 0 个**（图标被丢弃），**修之后 = 上百个**（图标画出来了）。
##   颜色从 `Almanac.entry_icon()` 现取，不写死数值。
##
## ⚠ 留档对照：`round69_almanac_fusion_BROKEN.png` 是**修之前**的画面
##   （同一个脚本 + `-- --out=round69_almanac_fusion_BROKEN.png` 出来的）。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ContentRegistry = preload("res://core/content_registry.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## 判定"就是这个颜色"的每通道容差。
const COLOR_TOLERANCE := 20.0


func _init() -> void:
	await process_frame
	await _run()
	quit()


func _run() -> void:
	# ── 搭一个能跑的面板 ─────────────────────────────────────────
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)

	var panel = AlmanacPanel.new()
	panel.name = "AlmanacPanel"
	panel.setup(layer)
	layer.add_child(panel)
	await process_frame

	# ── 打开图鉴 -> 植物 -> 「融合植物」-> 「双发射手」-> 「融合」页 ──
	panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame

	var entries: Array = panel.current_entries()
	var target := -1
	for i in entries.size():
		if String(entries[i].id) == "repeater":
			target = i
			break
	if target < 0:
		print("[fusion-cap] FAIL 列表里找不到「双发射手」")
		return
	panel.open_detail(target)
	await process_frame
	panel.set_detail_tab(Almanac.DETAIL_FUSION)
	await process_frame

	# 画几帧，确保正文重绘完成
	for i in 4:
		await process_frame

	# ── 抓帧 ──────────────────────────────────────────────────────
	var img := root.get_texture().get_image()
	if img == null:
		print("[fusion-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return

	var out := "res://probes/probe69/round69_almanac_fusion.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://probes/probe69/" + a.trim_prefix("--out=")
	var err := img.save_png(out)
	if err != OK:
		print("[fusion-cap] FAIL 存图失败 err=%d" % err)
		return
	print("[fusion-cap] saved %s (%dx%d)" % [out, img.get_width(), img.get_height()])

	# ── 像素级自检 ────────────────────────────────────────────────
	# 正文区（芯片画在这里）
	var body: Rect2 = panel.call("_detail_body_rect")
	if body.size.x <= 0.0:
		print("[fusion-cap] FAIL 拿不到正文区矩形")
		return
	var scale := Vector2(img.get_width(), img.get_height()) / _viewport_size()
	var rect_px := Rect2(
		Vector2(body.position.x * scale.x, body.position.y * scale.y),
		Vector2(body.size.x * scale.x, body.size.y * scale.y))
	print("[fusion-cap] 正文区(虚拟)=%s" % body)

	# 配方里出现的每一株植物的卡牌底色 —— 小图标就是用它画的
	var wanted: Array[Color] = []
	for entry in entries:
		var icon: Dictionary = Almanac.entry_icon(Almanac.CATEGORY_PLANTS, entry)
		wanted.append(icon["color"])
	var fusions: Array = Almanac.fusion_entries(entries[target])
	for f in fusions:
		var item: Dictionary = f
		for pid in (item["ingredients"] as Array):
			var plant: Resource = ContentRegistry.plant_by_id(String(pid))
			if plant != null:
				wanted.append(Almanac.entry_icon(Almanac.CATEGORY_PLANTS, plant)["color"])
		var res_plant: Resource = ContentRegistry.plant_by_id(String(item["result"]))
		if res_plant != null:
			wanted.append(Almanac.entry_icon(Almanac.CATEGORY_PLANTS, res_plant)["color"])

	var x0 := maxi(0, int(rect_px.position.x))
	var x1 := mini(img.get_width() - 1, int(rect_px.end.x))
	var y0 := maxi(0, int(rect_px.position.y))
	var y1 := mini(img.get_height() - 1, int(rect_px.end.y))
	var hits := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := img.get_pixel(x, y)
			for w in wanted:
				if absf(c.r - w.r) * 255.0 <= COLOR_TOLERANCE \
						and absf(c.g - w.g) * 255.0 <= COLOR_TOLERANCE \
						and absf(c.b - w.b) * 255.0 <= COLOR_TOLERANCE:
					hits += 1
					break
	print("[fusion-cap] 正文区里「卡牌底色」像素=%d" % hits)
	if hits > 40:
		print("[fusion-cap] OK 融合页里**有**植物图标与名称（%d 个图标像素）" % hits)
	else:
		print("[fusion-cap] FAIL 融合页里**没有**植物图标（只有 %d 个）—— "
			% hits + "这就是业主截图里的「只有色块」现象")


func _viewport_size() -> Vector2:
	var vp := root.get_viewport()
	if vp == null:
		return Vector2(480.0, 270.0)
	return vp.get_visible_rect().size
