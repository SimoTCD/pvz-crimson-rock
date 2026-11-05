extends SceneTree

## **图鉴「简介」页的「特性」段落**截图取证（第 70 轮新增；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`**）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_feature.gd
## 产物：
##   `probes/probe70_almanac_feature_potatomine.png` —— 陷阱型（有 1 条特性）
##   `probes/probe70_almanac_feature_threepeater.png` —— 攻击型（有 2 条特性）
##   `probes/probe70_almanac_feature_wallnut.png`    —— 防御型（**没有**特性）
##   `probes/probe70_almanac_feature_zombie.png`     —— 僵尸的那一条
##   `probes/probe70_almanac_feature_scene.png`      —— 场景的那一条
##
## 它验的是业主第 70 轮的新需求 3：
##   *「不论植物、僵尸、场景，在假属性之后需要显示一个新的项目：
##     『特性』（Feature）。」*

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

	# ① 陷阱型：土豆地雷（1 条特性）
	if await _open(panel, "potatomine", Almanac.TAB_PLANT_ORDINARY):
		await _snap("round70_almanac_feature_potatomine.png")
	# ② 攻击型：三线射手（2 条特性）
	if await _open(panel, "threepeater", Almanac.TAB_PLANT_ORDINARY):
		await _snap("round70_almanac_feature_threepeater.png")
	# ③ 防御型：坚果墙（**没有**特性 ⇒ 那一整块都不该出现）
	if await _open(panel, "wallnut", Almanac.TAB_PLANT_ORDINARY):
		await _snap("round70_almanac_feature_wallnut.png")
	# ④ 僵尸
	panel.open(Almanac.CATEGORY_ZOMBIES)
	await process_frame
	if await _open(panel, "coneheadzombie", Almanac.TAB_ZOMBIE_REGULAR):
		await _snap("round70_almanac_feature_zombie.png")
	# ⑤ 场景
	panel.open(Almanac.CATEGORY_SCENES)
	await process_frame
	if await _open(panel, "lawn", Almanac.TAB_SCENE_ENVIRONMENT):
		await _snap("round70_almanac_feature_scene.png")


func _open(panel, entry_id: String, tab_id) -> bool:
	panel.select_tab(tab_id)
	await process_frame
	var entries: Array = panel.current_entries()
	for i in entries.size():
		if String(entries[i].id) == entry_id:
			panel.open_detail(i)
			await process_frame
			panel.set_detail_tab(Almanac.DETAIL_BRIEF)
			await process_frame
			return true
	print("[feature-cap] FAIL 找不到 %s" % entry_id)
	return false


func _snap(out_name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		print("[feature-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return
	img.save_png("res://probes/probe69/" + out_name)
	print("[feature-cap] saved %s" % out_name)
