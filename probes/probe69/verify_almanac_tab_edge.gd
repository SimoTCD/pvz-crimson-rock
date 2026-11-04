extends SceneTree

## 第 70 轮：翻页签**溢出到相邻条目**时落在哪一个页签上。
##
## 业主的更正：
##   *"用 ctrl+{左右键或 AD 键}翻页签时，或用鼠标滚轮翻页签时，如果当前是
##     第一个/最后一个页签，目前向上/向下翻的效果是翻到上一个/下一个植物条目中的
##     相同页签。预期为翻到上一个/下一个植物条目中的最后一个/第一个页签。"*
##
## ⇒ **往下翻（delta = +1）-> 下一个条目的**第一个**页签**；
##   **往上翻（delta = -1）-> 上一个条目的**最后一个**页签**。
##   （第 69 轮原本落在"相同页签"。）
##
## 本探针验三件事：
##   ① **向上**溢出 -> 落在**上一条目**的**最后一个**页签；
##   ② **向下**溢出 -> 落在**下一条目**的**第一个**页签；
##   ③ **鼠标滚轮**翻页签走的是同一条路（行为一致）。

const Almanac = preload("res://core/almanac.gd")
const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _failed := 0
var _passed := 0
var _panel: Control = null


func _init() -> void:
	await process_frame
	await _run()


func _run() -> void:
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)
	await process_frame

	_panel = AlmanacPanel.new()
	_panel.name = "AlmanacPanel"
	_panel.setup(layer)
	layer.add_child(_panel)
	await process_frame

	_panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	_panel.select_tab(Almanac.TAB_PLANT_ORDINARY)
	await process_frame
	# 打开第一条（详情页才有页签可翻）
	_panel.open_detail(0)
	await process_frame
	_check(_current_entry() != null, "已打开第一条普通植物的条目")

	# ── ① 往上翻溢出 -> 上一条目的**最后一个**页签 ──────────────
	# 先落在「简介」（第一个页签），再按 ↑
	_panel.set_detail_tab(Almanac.DETAIL_BRIEF)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"起点在「简介」（第一个页签）")
	var entry_before: Resource = _current_entry()
	_key(KEY_UP)
	await process_frame
	var entry_after: Resource = _current_entry()
	_check(entry_after != entry_before,
		"在第一个页签按 ↑ -> **溢出到了上一条条目**")
	_check(_panel.current_detail_tab() == Almanac.DETAIL_STORY,
		"往上溢出后落在**上一条目的最后一个页签**（期望「故事」，实际「%s」）"
			% _tab_name())

	# ── ② 往下翻溢出 -> 下一条目的**第一个**页签 ──────────────
	# 先落到最后一个页签（「故事」），再按 ↓
	_panel.set_detail_tab(Almanac.DETAIL_STORY)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_STORY,
		"起点在「故事」（最后一个页签）")
	entry_before = _current_entry()
	_key(KEY_DOWN)
	await process_frame
	entry_after = _current_entry()
	_check(entry_after != entry_before,
		"在最后一个页签按 ↓ -> **溢出到了下一条条目**")
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"往下溢出后落在**下一条目的第一个页签**（期望「简介」，实际「%s」）"
			% _tab_name())

	# ── ③ 鼠标滚轮翻页签走的是同一条路 ─────────────────────────
	# 滚轮在方案 B 下 = 翻页签（`WHEEL_MODE_TAB`）。
	_panel.set_detail_tab(Almanac.DETAIL_BRIEF)
	await process_frame
	entry_before = _current_entry()
	_wheel(-1)
	await process_frame
	_check(_current_entry() != entry_before,
		"滚轮向上（在第一个页签）-> **也溢出到了上一条条目**")
	_check(_panel.current_detail_tab() == Almanac.DETAIL_STORY,
		"滚轮向上溢出后落在**上一条目的最后一个页签**（实际「%s」）" % _tab_name())

	_panel.set_detail_tab(Almanac.DETAIL_STORY)
	await process_frame
	entry_before = _current_entry()
	_wheel(1)
	await process_frame
	_check(_current_entry() != entry_before,
		"滚轮向下（在最后一个页签）-> **也溢出到了下一条条目**")
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"滚轮向下溢出后落在**下一条目的第一个页签**（实际「%s」）" % _tab_name())

	# ── ④ **页签没到头时**行为不变（还在同一条条目里切页签）─────
	_panel.set_detail_tab(Almanac.DETAIL_BRIEF)
	await process_frame
	entry_before = _current_entry()
	_key(KEY_DOWN)
	await process_frame
	_check(_current_entry() == entry_before,
		"没到头时按 ↓ **不换条目**（仍在同一条上）")
	_check(_panel.current_detail_tab() == Almanac.DETAIL_DETAIL,
		"没到头时按 ↓ 切到下一个页签（「详细」，实际「%s」）" % _tab_name())

	# ── ⑤ 模型层 `detail_tab_edge()` 本身 ────────────────────────
	_check(Almanac.detail_tab_edge(Almanac.CATEGORY_PLANTS, 1) == Almanac.DETAIL_BRIEF,
		"模型层：delta=+1 -> 第一个页签")
	_check(Almanac.detail_tab_edge(Almanac.CATEGORY_PLANTS, -1) == Almanac.DETAIL_STORY,
		"模型层：delta=-1 -> 最后一个页签")
	_check(Almanac.detail_tab_edge(Almanac.CATEGORY_ZOMBIES, 1) == Almanac.DETAIL_BRIEF,
		"模型层：僵尸的 delta=+1 -> 第一个页签")
	_check(Almanac.detail_tab_edge(Almanac.CATEGORY_ZOMBIES, -1) == Almanac.DETAIL_STORY,
		"模型层：僵尸的 delta=-1 -> 最后一个页签")

	print("[tab-edge-test] %s —— %d 项断言，%d 项失败"
		% ["OK" if _failed == 0 else "FAILED", _passed, _failed])
	quit(1 if _failed > 0 else 0)


## **当前详情页显示的是哪一条**（用公开接口取 —— `_current_entry()` 是私有的）。
func _current_entry() -> Resource:
	var entries: Array = _panel.current_entries()
	var index: int = _panel.current_detail_index()
	if index < 0 or index >= entries.size():
		return null
	return entries[index]


## 当前页签的**中文名**（给报错信息看）。
func _tab_name() -> String:
	match StringName(_panel.current_detail_tab()):
		Almanac.DETAIL_BRIEF:
			return "简介"
		Almanac.DETAIL_DETAIL:
			return "详细"
		Almanac.DETAIL_FUSION:
			return "融合"
		Almanac.DETAIL_STORY:
			return "故事"
	return String(_panel.current_detail_tab())


func _key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)


func _wheel(delta: int) -> void:
	_panel.call("_on_wheel", delta)


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("[tab-edge-test] OK —— " + message)
	else:
		_failed += 1
		print("[tab-edge-test] FAIL —— " + message)
