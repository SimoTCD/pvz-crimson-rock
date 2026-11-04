extends SceneTree

## **「隐藏的面板吞掉方向键」的无头自测**（第 69 轮新增；属于排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_key_steal.gd
## 通过打印 `[key-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## ── 它验的是业主第 69 轮需求 4 的**前置** ─────────────────────
##   业主要求图鉴详情页能用**方向键 / A / D / Ctrl / Shift**翻页。
##   但从**选关界面**打开图鉴时，方向键根本到不了图鉴 —— 被选关面板吃掉了。
##
##   根因（无头探针实测的两条事实）：
##     ① Godot 的 `_unhandled_key_input` 是**逆树序分发**（后加的兄弟先收到）；
##     ② **隐藏的节点照样收得到键**；
##     ③ 先收到的那一个若调了 `accept_event()`，后面的**全都收不到**。
##   `scenes/main.gd` 里 almanac_panel 先加、level_select 后加 ⇒ 选关先收；
##   而 `_open_almanac()` 只把选关 `visible = false`（`_open` 仍是 true，
##   因为图鉴关掉后还要把它放回来），选关的键盘处理**只判 `_open` 不判 `visible`**
##   ⇒ 对 LEFT/RIGHT 调 `accept_event()` ⇒ **图鉴再也收不到方向键**。
##   （ESC 同理：会把选关关掉，而不是退出图鉴。）
##
## ── 本探针怎么测 ──────────────────────────────────────────────
##   造一棵**和真场景同构**的树：
##     root -> Control(层) -> [ AlmanacPanel(先加), LevelSelectPanel(后加) ]
##   然后模拟"从选关界面打开图鉴"：选关 `visible = false`、图鉴 `open()`，
##   再送一个 KEY_LEFT / KEY_RIGHT 进去，看**图鉴那边有没有收到**。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const LevelSelectPanel = preload("res://ui/level_select_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[key-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[key-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[key-test]   FAIL %s" % what)


func _run() -> void:
	# ── 造一棵和真场景同构的树 ─────────────────────────────────
	# ⚠ **添加顺序必须和 `scenes/main.gd` 一致**：almanac_panel 先加、
	#   level_select 后加 —— 因为 Godot 是**逆树序**分发，谁后加谁先收到。
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)

	var almanac = AlmanacPanel.new()
	almanac.name = "AlmanacPanel"
	almanac.setup(layer)
	layer.add_child(almanac)

	var select_panel = LevelSelectPanel.new()
	select_panel.name = "LevelSelect"
	select_panel.setup(layer)
	layer.add_child(select_panel)

	await process_frame

	# ── 模拟"从选关界面打开图鉴" ───────────────────────────────
	# 真场景 `scenes/main.gd::_open_almanac()` 就是这么做的：
	#   选关 `visible = false`（**`_open` 仍是 true**），图鉴 `open()`。
	# 先真的把选关打开（它需要关卡表），再盖住。
	var campaign: Resource = load("res://data/campaigns/adventure.tres")
	select_panel.open(campaign, null)
	await process_frame
	_check(select_panel.is_open(), "选关面板已打开")
	select_panel.visible = false
	almanac.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	for i in 3:
		await process_frame

	_check(select_panel.visible == false, "选关面板被图鉴盖住了（visible = false）")
	_check(select_panel.is_open(), "选关面板的 `_open` **仍然是 true**（真场景就是这样）")
	_check(almanac.is_open(), "图鉴已打开")

	# ── 送一个方向键进去，看图鉴收不收得到 ─────────────────────
	# 图鉴在**列表页**时 LEFT/RIGHT = 翻页（`change_page`）——
	# 正好可以拿"页码有没有变"当**可观测的接收证据**。
	var page_before: int = almanac.current_page()
	_send_key(KEY_RIGHT)
	await process_frame
	await process_frame
	var page_after: int = almanac.current_page()
	_check(page_after != page_before,
		"方向键**到了图鉴**（列表页页码 %d -> %d）" % [page_before, page_after])

	# 反向检查：选关**不该**再动
	var scene_before: int = select_panel.current_scene_index()
	_send_key(KEY_LEFT)
	await process_frame
	await process_frame
	_check(select_panel.current_scene_index() == scene_before,
		"隐藏的选关面板**没有**响应方向键（场景序号仍是 %d）" % scene_before)

	# ── ESC 也要归图鉴 ─────────────────────────────────────────
	# ESC 在图鉴里 = `back()`：列表页 -> 总览页（**不是**直接关闭）。
	# 真场景里 ESC 应当让**图鉴**退一层，而不是被隐藏的选关面板吃掉
	#（选关吃到 ESC 会 `ACTION_BACK` -> 整个选关界面被关掉，回到主菜单）。
	var view_before: StringName = almanac.current_view()
	_send_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	_check(almanac.current_view() != view_before,
		"ESC **被图鉴收到**了（视图 %s -> %s，而不是被选关吃掉）" % [
			view_before, almanac.current_view()])
	_check(select_panel.is_open(),
		"隐藏的选关面板**没有**被 ESC 关掉（它仍然开着，等图鉴关掉后放回来）")


## 送一个按键事件进事件流。
func _send_key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
