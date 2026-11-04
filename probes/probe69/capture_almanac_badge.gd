extends SceneTree

## **图鉴费用徽章（改到左上角 + 叶绿素紫色）**的截图取证（第 69 轮；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`**）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_badge.gd
## 产物：
##   `probes/probe69/round69_almanac_badge_plants.png` —— 常规植物（黄色阳光徽章）
##   `probes/probe69/round69_almanac_badge_special.png` —— 奇兵植物（**紫色**叶绿素徽章）
##
## 它验的是业主第 69 轮的需求 8：
##   *"植物（不论是普通植物、融合植物、还是奇兵植物）的费用都应当显示在左上角，
##    而不是目前的右下角。叶绿素费用显示为紫色圆圈，而不是绿色圆圈。"*

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")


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

	panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame

	# ① 常规植物（阳光 = 黄色）
	panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	await _snap("round69_almanac_badge_plants.png")

	# ② 奇兵植物（叶绿素 = **紫色**）
	panel.select_tab(Almanac.TAB_PLANT_SPECIAL)
	await process_frame
	await _snap("round69_almanac_badge_special.png")


func _snap(out_name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		print("[badge-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return
	img.save_png("res://probes/probe69/" + out_name)
	print("[badge-cap] saved %s" % out_name)
