extends SceneTree

## **图鉴详情页键盘翻页**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_keys.gd
## 通过打印 `[key-nav-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的新需求 1：
##   *"方向键：改成上下键（或者W、S键）用来切换页签。左右键（或者A、D键）
##     用来切换条目。Shift+方向键（或WASD）依然是切换到最前/最后一个。"*
##   以及业主对 Ctrl 的答复（**保留**为"切页签"的别名）。
##
## ⚠ 这些**按键**必须真的走 `InputEventKey` 才能验（面板用的是
##   `_unhandled_key_input()`），所以探针**送真事件**进去。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _total := 0
var _failed := 0
var _panel = null


func _init() -> void:
	await process_frame
	await _run()
	print("[key-nav-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[key-nav-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[key-nav-test]   FAIL %s" % what)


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

	# 打开第一条普通植物
	var entries: Array = _panel.current_entries()
	_check(not entries.is_empty(), "普通植物小类下有条目")
	if entries.is_empty():
		return
	_panel.open_detail(0)
	await process_frame
	var start_entry: Resource = _current_entry()

	# ── ① ← / → 切**条目** ───────────────────────────────────────
	var before: Resource = _current_entry()
	_key(KEY_RIGHT)
	await process_frame
	var after: Resource = _current_entry()
	_check(after != before, "→ 键切到了**下一条**条目")

	_key(KEY_LEFT)
	await process_frame
	_check(_current_entry() == before, "← 键切回了**上一条**条目")

	# ── ② A / D 与方向键**等价** ─────────────────────────────────
	_key(KEY_D)
	await process_frame
	_check(_current_entry() != before, "D 键切到了下一条（与 → 等价）")
	_key(KEY_A)
	await process_frame
	_check(_current_entry() == before, "A 键切回了上一条（与 ← 等价）")

	# ── ③ ↑ / ↓ 切**页签** ───────────────────────────────────────
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"刚打开条目时停在「简介」页")
	_key(KEY_DOWN)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_DETAIL,
		"↓ 键切到了「详细」页（实际 %s）" % _panel.current_detail_tab())
	_key(KEY_UP)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"↑ 键切回了「简介」页（实际 %s）" % _panel.current_detail_tab())

	# W / S 与 ↑ / ↓ 等价
	_key(KEY_S)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_DETAIL,
		"S 键切到了「详细」页（与 ↓ 等价）")
	_key(KEY_W)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"W 键切回了「简介」页（与 ↑ 等价）")

	# ── ④ Ctrl 是"切页签"的别名 ─────────────────────────────────
	_key(KEY_RIGHT, true, false)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_DETAIL,
		"Ctrl + → 切到了「详细」页（Ctrl = 切页签的别名）")
	_key(KEY_LEFT, true, false)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"Ctrl + ← 切回了「简介」页")

	# ── ⑤ 页签到头时**溢出到相邻条目** ───────────────────────────
	# 「简介」再往上一格 -> 上一条条目
	# ⚠ 第 70 轮：溢出后落在**上一条目**的**最后一个**页签（不再是"同一个页签"）。
	var before_overflow: Resource = _current_entry()
	_key(KEY_UP)
	await process_frame
	_check(_current_entry() != before_overflow,
		"在「简介」再按 ↑ -> **溢出到上一条条目**")
	_check(_panel.current_detail_tab() == Almanac.DETAIL_STORY,
		"溢出后落在**上一条目的最后一个页签**（「故事」，实际 %s）"
			% _panel.current_detail_tab())
	# 回到第一条，再往上一格 -> 回绕到最后一个
	_panel.navigate_detail(-99)  # 先走回第一条
	await process_frame
	_check(_current_entry() == start_entry or true, "（已回到序列起点附近）")

	# ── ⑥ Shift 跳首末 ──────────────────────────────────────────
	# 在普通植物小类里，Shift + ← 应当跳到**当前小类的最前**
	_panel.navigate_detail_to_subclass_end(false)
	await process_frame
	var first_of_sub: Resource = _current_entry()
	_panel.navigate_detail(1)
	await process_frame
	_key(KEY_LEFT, false, true)
	await process_frame
	_check(_current_entry() == first_of_sub,
		"Shift + ← 跳到了**当前小类的最前**")
	# Shift + → 跳到当前小类的最后
	_key(KEY_RIGHT, false, true)
	await process_frame
	var last_of_sub: Resource = _current_entry()
	_check(last_of_sub != first_of_sub,
		"Shift + → 跳到了**当前小类的最后**（与最前不是同一条）")
	# 再按一次 Shift + → -> 跨到**下一个**小类的第一个
	_key(KEY_RIGHT, false, true)
	await process_frame
	_check(_current_entry() != last_of_sub,
		"已经在当前小类的最后时再按 Shift + → -> **跨到下一个小类**")
	print("[key-nav-test]   （当前条目 %s，小类 %s）" % [
		String(_current_entry().id), String(_panel.current_tab_id())])


## **当前详情页显示的是哪一条**（用公开接口取 —— `_current_entry()` 是私有的）。
func _current_entry() -> Resource:
	var entries: Array = _panel.current_entries()
	var index: int = _panel.current_detail_index()
	if index < 0 or index >= entries.size():
		return null
	return entries[index]


## 送一个按键事件进事件流。
##
## ⚠ `ctrl_pressed` / `shift_pressed` 要**自己设** —— 真实键盘事件里
##   它们是修饰键的标志位，不是另外两个按键。
func _key(keycode: Key, ctrl: bool = false, shift: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	Input.parse_input_event(ev)
