extends SceneTree

## **「融合」页签锁定态的截图取证**（第 69 轮新增；排查交付物）。
##
## 跑法（**必须带窗口，不能加 `--headless`**）：
##   & $godot --path <工程> --script res://probes/probe69/capture_almanac_fusion_locked.gd
## 产物：
##   `probes/probe69/round69_almanac_fusion_locked.png`   —— 融合功能**没解锁**时
##   `probes/probe69/round69_almanac_fusion_unlocked.png` —— 融合功能**已解锁**时
##
## 它验的是业主第 69 轮对「融合」页签锁定语义的答复：
##   *"永远显示；未解锁时置灰、点不动"*
## ⇒ 两张图里「融合」那个页签**都在**（永远显示 4 个），
##   但没解锁时它**明显更暗**（置灰）。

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
	panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame

	var entries: Array = panel.current_entries()
	var target := -1
	for i in entries.size():
		if String(entries[i].id) == "repeater":
			target = i
			break
	if target < 0:
		print("[lock-cap] FAIL 找不到「双发射手」")
		return
	panel.open_detail(target)
	await process_frame

	# ① 融合功能**没解锁**
	# ⚠ 换完档案后要**强制重画**：面板只在**状态变化**时 `queue_redraw()`，
	#   换 `_profile` 不算状态变化 ⇒ 不重画的话两张图会一模一样。
	var locked_profile := FakeProfile.new()
	locked_profile.fusion_unlocked = false
	panel.set("_profile", locked_profile)
	panel.queue_redraw()
	await _snap("round69_almanac_fusion_locked.png")

	# ② 融合功能**已解锁**
	var open_profile := FakeProfile.new()
	open_profile.fusion_unlocked = true
	panel.set("_profile", open_profile)
	panel.queue_redraw()
	await _snap("round69_almanac_fusion_unlocked.png")


func _snap(out_name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		print("[lock-cap] FAIL 拿不到视口图像（是不是加了 --headless？）")
		return
	img.save_png("res://probes/probe69/" + out_name)
	print("[lock-cap] saved %s" % out_name)


## **一个"只关心融合功能有没有解锁"的假档案**。
class FakeProfile:
	var fusion_unlocked: bool = false

	func is_feature_unlocked(feature_id) -> bool:
		if StringName(String(feature_id)) == Almanac.Unlocks.FUSION:
			return fusion_unlocked
		return true
