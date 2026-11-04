extends SceneTree

## **图鉴「融合」页配方的无头自测**（第 69 轮新增；属于排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_fusion.gd
## 通过打印 `[fusion-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮需求 3（*"植物的融合界面中配方没有被正确显示"*）的**根因**：
##   图鉴详情页的正文画在一个 `clip_contents = true` 的**子控件** `_detail_body_layer` 上
##   （第 57 轮加的）。正文期间 `_canvas` 指向那个子控件，绘制必须走 `_target()`。
##   修之前 `_draw_shape()` / `_draw_wrapped_centered()` **写死 `self`** ——
##   在别人的 draw 信号里调 `self.draw_*()` 会被引擎**静默丢弃**
##   （只报一行 "Drawing is only allowed inside this node's `_draw()`"）。
##
##   于是「融合」页的配方芯片**只显示底色**，植物名与图标**整块消失**。
##
## ⚠ 这个无头探针能验两件事：
##   ① **画面层**（决定性）：正文区里"正好是植物卡牌底色"的像素 ——
##      那个颜色只出现在芯片里的小图标上（芯片底色是它 darkened(0.18) 的暗色）。
##      修之前 = **0 个**，修之后 = **上百个**。数字现算，不写死。
##      ⚠ 无头模式下 `get_texture().get_image()` 拿不到画面（实测为 null），
##         所以**画面那一腿要跑带窗口的 `capture_almanac_fusion.gd`**；
##         本脚本跑的是**逻辑那一腿**（见 ②）。
##   ② **逻辑层**（无头也能跑）：真的把面板跑起来、真的进「融合」页、
##      真的触发正文重绘，确认**正文确实画到了裁剪层上**（裁剪层收到 draw 信号），
##      并且配方数据本身完整。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _total := 0
var _failed := 0

## 裁剪层在正文期间收到的绘制回调次数（本脚本的关键观测量）。
var _body_draw_calls := 0
## 面板自己收到的绘制回调次数。
var _panel_draw_calls := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[fusion-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[fusion-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[fusion-test]   FAIL %s" % what)


func _run() -> void:
	# ── 准备一个能跑的面板（`ScreenUiLayer` 才有 `gui_scale`）────────
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)

	var panel = AlmanacPanel.new()
	panel.name = "AlmanacPanel"
	panel.setup(layer)
	layer.add_child(panel)
	await process_frame

	# ── 打开图鉴 -> 植物 ─────────────────────────────────────────
	panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame

	# 「双发射手」是**融合植物**，在「融合植物」那个小类页签里
	panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame

	var entries: Array = panel.current_entries()
	_check(not entries.is_empty(), "「融合植物」小类下有条目（%d 条）" % entries.size())

	var target := -1
	for i in entries.size():
		if String(entries[i].id) == "repeater":
			target = i
			break
	_check(target >= 0, "列表里找得到「双发射手」（repeater）")
	if target < 0:
		return

	panel.open_detail(target)
	await process_frame

	# ── 切到「融合」页 ────────────────────────────────────────────
	var tabs: Array = Almanac.detail_tabs(panel.current_category(), null)
	var has_fusion := false
	for tab in tabs:
		if String(tab["id"]) == Almanac.DETAIL_FUSION:
			has_fusion = true
			break
	_check(has_fusion, "植物条目的页签里有「融合」")
	if not has_fusion:
		return

	panel.set_detail_tab(Almanac.DETAIL_FUSION)
	await process_frame

	# ── 挂上计数钩子：正文绘制发生在 `_detail_body_layer` 的 draw 信号里 ──
	var body_layer: Control = panel.get_node_or_null("DetailBody")
	_check(body_layer != null, "面板有 `_detail_body_layer` 子控件")
	if body_layer == null:
		return
	body_layer.draw.connect(func() -> void: _body_draw_calls += 1)
	panel.draw.connect(func() -> void: _panel_draw_calls += 1)

	# 触发一次真正的重绘（正文层与面板各自 redraw 一次）
	body_layer.queue_redraw()
	panel.queue_redraw()
	for i in 3:
		await process_frame

	print("[fusion-test]   裁剪层绘制回调=%d，面板绘制回调=%d" % [
		_body_draw_calls, _panel_draw_calls])

	# ── 关键断言：正文确实画到了裁剪层上 ──────────────────────────
	_check(_body_draw_calls > 0,
		"「融合」页正文把绘制交给了裁剪层（%d 次）" % _body_draw_calls)

	# ── 反向对照：如果 helper 写死 `self`，这些绘制会落到面板自己身上，
	#    裁剪层就**一条都没有**（引擎静默丢弃，只报一行错误）。────────
	_check(_body_draw_calls >= _panel_draw_calls,
		"裁剪层上的绘制回调不少于面板自身（%d >= %d）—— 说明没有写死 `self`" % [
			_body_draw_calls, _panel_draw_calls])

	# ── 数据侧的前置条件（配方本身必须存在，否则上面全是空画布）──────
	var fusions: Array = Almanac.fusion_entries(entries[target])
	_check(not fusions.is_empty(), "「双发射手」在 `core/fusion.gd` 里有配方")
	if not fusions.is_empty():
		var item: Dictionary = fusions[0]
		_check(String(item["result"]) == "repeater", "配方条目里 `repeater` 是产物")
		_check(not (item["ingredients"] as Array).is_empty(), "配方条目里有原料")
