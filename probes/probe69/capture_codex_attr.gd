extends SceneTree

## **图鉴「简介」页属性条目**的截图取证（第 69 轮新增；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`**）：
##   & $godot --path <工程> --script res://probes/probe69/capture_codex_attr.gd
## 产物：
##   `probes/probe69/round69_codex_attr_peashooter.png` —— 攻击型（豌豆射手）
##   `probes/probe69/round69_codex_attr_snowpea.png`    —— **显式指定 + 假属性**（寒冰射手）
##
## 它验的是业主第 69 轮的新需求 3 / 4：
##   *"植物的简介界面被预期为展示出它的部分属性条目……"*

const CodexPanel = preload("res://ui/codex_panel.gd")
const Codex = preload("res://core/codex.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")


func _init() -> void:
	await process_frame
	await _run()
	quit()


func _run() -> void:
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)
	var panel = CodexPanel.new()
	panel.name = "CodexPanel"
	panel.setup(layer)
	layer.add_child(panel)
	await process_frame

	panel.open(Codex.CATEGORY_PLANTS)
	await process_frame

	# ① 攻击型（豌豆射手）：用**缺省**（按类型标签）
	if await _open(panel, "peashooter", Codex.TAB_PLANT_ORDINARY):
		await _snap("round69_codex_attr_peashooter.png")
	# ② 显式指定 + 假属性（寒冰射手）：「攻击节奏 · 中（1.5 秒）」
	if await _open(panel, "snowpea", Codex.TAB_PLANT_ORDINARY):
		await _snap("round69_codex_attr_snowpea.png")


func _open(panel, plant_id: String, tab_id) -> bool:
	panel.select_tab(tab_id)
	await process_frame
	var entries: Array = panel.current_entries()
	for i in entries.size():
		if String(entries[i].id) == plant_id:
			panel.open_detail(i)
			await process_frame
			# 停在「简介」页
			panel.set_detail_tab(Codex.DETAIL_BRIEF)
			await process_frame
			return true
	print("[attr-cap] FAIL 找不到 %s" % plant_id)
	return false


func _snap(out_name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		print("[attr-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return
	img.save_png("res://probes/probe69/" + out_name)
	print("[attr-cap] saved %s" % out_name)
