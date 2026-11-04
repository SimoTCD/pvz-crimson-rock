extends SceneTree

## **图鉴「标签」栏目排序**的截图取证（第 69 轮新增；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`**）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_tags.gd
## 产物：
##   `probes/probe69/round69_almanac_tags_potatomine.png` —— 土豆地雷（陷阱型 + 爆炸 + 根茎）
##   `probes/probe69/round69_almanac_tags_cherrybomb.png` —— 樱桃炸弹（**没有**分工标签）
##
## 它验的是业主第 69 轮的新需求 5：
##   *"植物的类型标签总是显示在标签栏目里的最前面。如果同一个植物有多个类型标签，
##   按字母顺序排序。然后再显示其他的标签，按 id 的英文字母顺序排序。"*
##   以及：*"植物可以没有分工标签，如果没有分工标签就不显示分工标签。"*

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

	# ① 土豆地雷（常规植物，陷阱型 + 爆炸 + 根茎）
	if await _open_by_id(panel, "potatomine", Almanac.TAB_PLANT_ORDINARY):
		# 切到「详细」页（标签在那一行）
		panel.set_detail_tab(Almanac.DETAIL_DETAIL)
		await _snap("round69_almanac_tags_potatomine.png")

	# ② 樱桃炸弹（奇兵植物，**没有**分工标签）
	if await _open_by_id(panel, "cherrybomb", Almanac.TAB_PLANT_SPECIAL):
		panel.set_detail_tab(Almanac.DETAIL_DETAIL)
		await _snap("round69_almanac_tags_cherrybomb.png")


## 切到指定小类，找到指定 id 的植物并打开它的详情。
func _open_by_id(panel, plant_id: String, tab_id) -> bool:
	panel.select_tab(tab_id)
	await process_frame
	var entries: Array = panel.current_entries()
	for i in entries.size():
		if String(entries[i].id) == plant_id:
			panel.open_detail(i)
			await process_frame
			return true
	print("[tag-cap] FAIL 找不到 %s" % plant_id)
	return false


func _snap(out_name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		print("[tag-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return
	img.save_png("res://probes/probe69/" + out_name)
	print("[tag-cap] saved %s" % out_name)
