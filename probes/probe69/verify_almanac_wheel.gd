extends SceneTree

## **滚轮方案（A / B）+ 列表页跨小类翻页**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_wheel.gd
## 通过打印 `[wheel-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的两条新需求：
##   ① *"用一个常量控制，是（A）（像目前一样）用鼠标滚轮滚动文字，ctrl+鼠标滚轮
##      滚动页签；还是（B）用ctrl+鼠标滚轮滚动文字，鼠标滚轮滚动页签。我发现 B 的
##      实际使用体验会更好一些，所以请把目前的方案从 A 改成 B。无论如何，应当支持
##      用鼠标或触控来拖曳文字来实现滚动文字的操作。"*
##   ② *"在图鉴的类别界面中，如果同一类别下的一个子类别的页面通过鼠标滚轮、
##      左右方向键或 A、D 键滚到了顶/底，那么再往上/下滚的时候，让它滚动到上一个
##      子类别的最后一页/下一个子类别的第一页。如果子类别顶到头/尾，循环滚到另一端。"*
##
## ⚠ 滚轮**无法在无头模式下模拟**（`InputEventMouseButton` 带 `button_index`
##   = WHEEL_UP/DOWN 是能模拟的 —— 但 `_on_wheel()` 是**私有**的，
##   所以这里直接调它，验证它**怎么分配**）。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const ContentRegistry = preload("res://core/content_registry.gd")

var _total := 0
var _failed := 0
var _panel = null


func _init() -> void:
	await process_frame
	await _run()
	print("[wheel-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[wheel-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[wheel-test]   FAIL %s" % what)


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
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame

	# ── ① 当前方案是 **B** ───────────────────────────────────────
	_check(_panel.WHEEL_MODE == _panel.WHEEL_MODE_TAB,
		"当前滚轮方案是 **B**（滚轮=翻页签，Ctrl+滚轮=滚文字）")

	# ── ② B 方案：滚轮（无修饰键）= **翻页签** ────────────────────
	_panel.open_detail(0)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"起点在「简介」页")
	_wheel(1)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_DETAIL,
		"**滚轮**（无修饰键）-> 翻到了「详细」页（实际 %s）"
			% _panel.current_detail_tab())
	# 再滚一次 -> 「融合」
	_wheel(1)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_FUSION,
		"再滚一次 -> 「融合」页（实际 %s）" % _panel.current_detail_tab())
	# 往上滚 -> 回「详细」
	_wheel(-1)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_DETAIL,
		"往上滚 -> 回「详细」页（实际 %s）" % _panel.current_detail_tab())

	# ── ③ B 方案：Ctrl + 滚轮 = **滚正文**（不是翻页签）────────────
	# 正文要**够长**才看得出滚动 ⇒ 挑**故事最长**的那一株
	# （业主：*"绝大多数情况下，文字不需要滚动，一屏就能显示完"*）。
	var longest := ""
	var longest_len := 0
	for entry in ContentRegistry.plants():
		var story: String = Almanac.entry_story(Almanac.CATEGORY_PLANTS, entry)
		if story.length() > longest_len:
			longest_len = story.length()
			longest = String(entry.id)
	print("[wheel-test]   故事最长的一株：%s（%d 字）" % [longest, longest_len])
	_check(longest_len > 200, "找得到**够长**的故事来测滚动（%d 字）" % longest_len)
	# ⚠ 480x270 下**所有**文字都一屏放得下（业主：*"绝大多数情况下，文字不需要
	#   滚动，一屏就能显示完"*）⇒ 把 **GUI 缩放调大**，让文字真的溢出，
	#   才能验"Ctrl+滚轮 = 滚正文"这条分支。
	layer.set_gui_scale(3.0)
	await process_frame
	_open_plant(longest)
	await process_frame
	_panel.set_detail_tab(Almanac.DETAIL_STORY)
	await process_frame
	var scroll_max: float = float(_panel.get("_detail_scroll_max"))
	print("[wheel-test]   该条目正文可滚动高度 = %.1f（GUI 缩放 3.0）" % scroll_max)
	_check(scroll_max > 1.0, "放大 GUI 之后正文**确实需要滚动**（%.1f 像素）"
		% scroll_max)
	var tab_before: StringName = _panel.current_detail_tab()
	var scroll_before: float = float(_panel.get("_detail_scroll"))
	# ⚠ 修饰键**直接读事件自带的标志位**（`InputEventMouseButton` 继承自
	#   `InputEventWithModifiers`）⇒ 探针也照做：把标志位传给 `_on_wheel()`。
	#   ⚠ 试过 `Input.parse_input_event()` + `Input.is_key_pressed()`：
	#   **读不到**（Godot 4.7 实测）—— 那条路走不通。
	_wheel(1, true, false)
	await process_frame
	_check(_panel.current_detail_tab() == tab_before,
		"**Ctrl + 滚轮**没有翻页签（仍在 %s）" % tab_before)
	_check(float(_panel.get("_detail_scroll")) != scroll_before,
		"**Ctrl + 滚轮**滚动了正文（%.1f -> %.1f）" % [
			scroll_before, float(_panel.get("_detail_scroll"))])

	layer.set_gui_scale(1.0)
	await process_frame

	# ── ④ 列表页：**跨小类**翻页 ──────────────────────────────────
	# 植物：常规植物（多页）-> 融合植物 -> 奇兵植物
	_panel.back()
	await process_frame
	_check(_panel.current_view() == _panel.VIEW_LIST,
		"回到列表页（实际 %s）" % _panel.current_view())
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	# 常规植物有 3 页（29 株 / 每页 12）
	var pages: int = _panel.page_count()
	print("[wheel-test]   常规植物共 %d 页" % pages)
	_check(pages >= 2, "常规植物不止一页（%d 页）" % pages)
	# 翻到最后一页
	_panel.set_page(pages - 1)
	await process_frame
	_check(_panel.current_page() == pages - 1, "翻到了常规植物的最后一页")
	# 再往下 -> **跨到下一个子类别（融合植物）的第一页**
	_wheel(1)
	await process_frame
	_check(String(_panel.current_tab_id()) == String(Almanac.TAB_PLANT_FUSIONAL),
		"在最后一页再往下滚 -> **跨到了下一个子类别**（实际 %s）"
			% String(_panel.current_tab_id()))
	_check(_panel.current_page() == 0, "跨过去之后停在**第一页**（实际 %d）"
		% _panel.current_page())
	# 反向：从**第一个**子类别（常规植物）的**第一页**往上 -> 跨到上一个
	#      子类别的最后一页 —— 但常规植物是**第一个**子类别 ⇒ **循环**到最后一头
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	_panel.set_page(0)
	await process_frame
	_wheel(-1)
	await process_frame
	print("[wheel-test]   循环后：小类=%s 页码=%d/%d" % [
		String(_panel.current_tab_id()), _panel.current_page(), _panel.page_count()])
	_check(String(_panel.current_tab_id()) == String(Almanac.TAB_PLANT_SPECIAL),
		"在第一个子类别的第一页再往上滚 -> **循环到了最后一个子类别**（实际 %s）"
			% String(_panel.current_tab_id()))
	_check(_panel.current_page() == _panel.page_count() - 1,
		"循环过去之后停在**最后一页**（实际 %d/%d）" % [
			_panel.current_page(), _panel.page_count()])

	# ── ⑤ 左右方向键 / A / D 也**跨小类** ────────────────────────
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	_panel.set_page(_panel.page_count() - 1)
	await process_frame
	_key(KEY_RIGHT)
	await process_frame
	_check(String(_panel.current_tab_id()) == String(Almanac.TAB_PLANT_FUSIONAL),
		"**→ 键**在最后一页也**跨小类**（实际 %s）"
			% String(_panel.current_tab_id()))
	_panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame
	_panel.set_page(0)
	await process_frame
	_key(KEY_LEFT)
	await process_frame
	_check(String(_panel.current_tab_id()) == String(Almanac.TAB_PLANT_ORDINARY),
		"**← 键**在第一页也**跨小类**（实际 %s）"
			% String(_panel.current_tab_id()))


## **打开某一株植物的条目**（当前小类里找；找不到就换小类）。
func _open_plant(plant_id: String) -> void:
	for tab_id in [Almanac.TAB_PLANT_ORDINARY, Almanac.TAB_PLANT_FUSIONAL,
			Almanac.TAB_PLANT_SPECIAL]:
		_panel.select_tab(tab_id)
		for entry in _panel.current_entries():
			if String(entry.id) == plant_id:
				_panel.open_detail(_panel.current_entries().find(entry))
				return


func _wheel(delta: int, ctrl: bool = false, shift: bool = false) -> void:
	_panel.call("_on_wheel", delta, ctrl, shift)


func _key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)


## **按住某个修饰键**（`Input.is_key_pressed()` 读的就是它）。
func _key_down(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)


func _key_up(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = false
	Input.parse_input_event(ev)
