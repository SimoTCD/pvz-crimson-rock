extends CanvasLayer

## 临时调试叠层（文字读数 + 按键）。
##
## 正式版本应当整体移除或默认关闭
## （docs/GAME_DESIGN_DETAILED.md 12.5：每个实现任务都要带调试开关）。
##
## 分工：
##   - 色块、网格、框线：ui/debug_paint.gd，画在**世界坐标**上；
##   - 文字读数：本层负责，挂在 screen_ui_layer 里（按屏幕尺寸栅格化，清晰）；
##   - 按键：本层负责。
##
## 按键：
##   ESC         退出游戏
##   F1          循环切换调试模式：完整 -> 仅布局 -> 关闭
##   1 / 2 / 3   切换放大倍数：3 倍 / 4 倍 / 5 倍
##
## 第 17 轮：**所有调试按键都会显示在屏幕上**（业主要求），
## 与其它调试文本一起被 F1 隐藏。按键清单集中在 `_key_legend()`，
## 加新按键时**只改那一处**，屏幕上的说明自动跟着变。

const GameConstants = preload("res://core/game_constants.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const TimeFormat = preload("res://core/time_format.gd")
## 一键冷却等调试功能要从场景里找管理器（见 `_finish_all_cooldowns()`）
const BattleScene = preload("res://gameplay/battle_scene.gd")
## 画面缩放的唯一实现（第 33 轮抽出；调试按键与设置界面共用）
const DisplayScale = preload("res://core/display_scale.gd")

## 读数与屏幕边缘的间距（虚拟像素）
const MARGIN := 8.0

var mode: int = GameConstants.DEBUG_MODE_FULL

## 模式变化时发出，供其他系统（如网格调试着色、分区绘制）跟随开关。
signal mode_changed(new_mode: int)

var _grid = null
var _screen_ui = null
var _label: Label = null
var _zoom: float = 1.0
var _zoom_note: String = ""
## 分辨率预设切换的记录（读数里显示上一次切换）
var _preset_note_text: String = ""
var _click_total: int = 0
var _click_note: String = "none"
## 玩法显示层的开关（第 17 轮）：生命值 / 伤害数字 / 卡牌冷却秒数
var _battle_ui = null
## 波次推进（第 29 轮）：读数里显示"第几波 / 还要等多久 / 本波还剩多少血"
var _wave_director = null
## 玩家的"手"（第 34 轮）：读数里显示当前拿着什么
var _hand = null
## 叶绿素的记账处（第 34 轮）：读数里显示数量
var _plant_food_bank = null
## 两列卡槽（第 34 轮）：读数里显示"每张卡还能用几次"
var _seed_packs: Array = []
## 种植规则（第 34 轮）：使用次数的读数由它汇总（见 `_uses_text()`）
var _planting = null


func setup(grid, screen_ui_layer) -> void:
	_grid = grid
	_screen_ui = screen_ui_layer


## **右下角那片读数**（第 42 轮新增的访问入口）。
##
## ⚠ 它是挂在**屏幕 UI 层**上的一个 `Label`，**不是本层的子节点** ——
##   因此 `Battle.debug_overlay.visible = false` **不会**把它藏起来
##   （第 42 轮的开场演出就被这一点坑过：以为藏了叠层，屏幕上那片字照旧）。
##   谁能读到本入口，谁就能真正把它收起来（开场演出用它）。
func readout_label() -> Label:
	return _label


## 由 Battle 注入"玩法显示层"（第 17 轮）。它持有三个显示开关，本层负责按键切换。
func setup_battle_ui(battle_ui) -> void:
	_battle_ui = battle_ui


## 由 Battle 注入"波次推进"（第 29 轮）。它提供 `describe()`（见 `_wave_text()`）。
func setup_wave_director(wave_director) -> void:
	_wave_director = wave_director


func _ready() -> void:
	layer = 90
	# 第 11 轮：读数用更小的字号，并贴到屏幕**右下角**（左上角留给阳光与卡槽）。
	_label = _screen_ui.make_label(ScreenUiLayer.FONT_SIZE_DEBUG)
	_label.name = "Readout"
	_screen_ui.add_child(_label)
	_apply_mode()
	_layout()


## 把读数贴到屏幕右下角。
##
## 可见虚拟范围会随窗口比例变化（expand），因此每帧按当前可见矩形定位，
## 而不是写死坐标。文字是左对齐的，所以按**最小尺寸**把整块的右边、下边贴住边缘。
func _layout() -> void:
	if _label == null:
		return
	var visible_rect := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var label_size := _label.get_minimum_size()
	_label.position = Vector2(
		roundf(visible_rect.end.x - label_size.x - MARGIN * k),
		roundf(visible_rect.end.y - label_size.y - MARGIN * k))


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()


## 由 Battle 在缩放变化时调用。
func set_zoom(value: float) -> void:
	_zoom = maxf(0.01, value)
	_refresh_font()


func _refresh_font() -> void:
	if _label != null and _screen_ui != null:
		_screen_ui.refresh_label(_label, ScreenUiLayer.FONT_SIZE_DEBUG)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	# ⚠ 第 32 轮删掉了这里的 `KEY_ESCAPE -> get_tree().quit()`：
	#   第 31 轮起 `ESC` 的语义已经改成**暂停**（由 `Battle._input()` 处理并吞掉事件），
	#   因此这一条是永远走不到的**死代码**，留着只会让后人以为"ESC 还会退出游戏"。
	#   同时兼容主键盘数字键与小键盘数字键
	match key_event.physical_keycode:
		KEY_F1:
			mode = (mode + 1) % GameConstants.DEBUG_MODE_COUNT
			_apply_mode()
			get_viewport().set_input_as_handled()
		KEY_F5:
			# 第 14 轮：在基准分辨率预设之间循环（480x270 <-> 448x242），
			# 便于实机对比哪种画布更合适。切换会同时重算庭院布局与 UI 缩放。
			_cycle_resolution_preset()
			get_viewport().set_input_as_handled()
		KEY_J:
			# 第 19 轮：放大倍数从数字键 1/2/3 挪到 J/K/L（业主指定），
			# 腾出数字键给"按数字快速选卡"（由 `Battle._input` 处理）。
			_set_zoom_target(3)
			get_viewport().set_input_as_handled()
		KEY_K:
			_set_zoom_target(4)
			get_viewport().set_input_as_handled()
		KEY_L:
			_set_zoom_target(5)
			get_viewport().set_input_as_handled()
		KEY_MINUS, KEY_KP_SUBTRACT:
			# 第 19 轮业主新增：一键让所有植物瞬间冷却好（瞬时效果，规则不变）
			_finish_all_cooldowns()
			get_viewport().set_input_as_handled()
		KEY_F9:
			# 第 18 轮：三个"玩法显示"开关改成**独立按键**（业主指定）。
			# 第 17 轮用的是 F8 循环切换 —— 但 F8 在 Godot 里是**调试器暂停键**，
			# 业主报告"按下 F8 后游戏停止了"，因此整组按键都换掉。
			_toggle_display("show_health")
			get_viewport().set_input_as_handled()
		KEY_F10:
			_toggle_display("show_damage_numbers")
			get_viewport().set_input_as_handled()
		KEY_F11:
			_toggle_display("show_card_cooldown")
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if mode == GameConstants.DEBUG_MODE_OFF or _grid == null:
		return
	if _label != null:
		_label.text = _build_text()
		_layout()


func _base_canvas() -> Vector2i:
	return GameConstants.canvas_size()


func _build_text() -> String:
	var viewport := get_viewport()
	var xform := viewport.get_screen_transform()
	var scale: Vector2 = xform.get_scale()
	var canvas_origin: Vector2 = xform.get_origin()
	var canvas := viewport.get_visible_rect().size
	var window := DisplayServer.window_get_size()
	var occupied := canvas * scale
	var base := _base_canvas()
	var camera := viewport.get_camera_2d()
	var camera_pos := Vector2.ZERO
	if camera != null:
		camera_pos = camera.get_screen_center_position()

	var left_bar := int(round(canvas_origin.x))
	var top_bar := int(round(canvas_origin.y))
	var right_bar := int(round(float(window.x) - canvas_origin.x - occupied.x))
	var bottom_bar := int(round(float(window.y) - canvas_origin.y - occupied.y))
	var bar_ratio := 0.0
	if window.x > 0 and window.y > 0:
		bar_ratio = 1.0 - (occupied.x * occupied.y) / float(window.x * window.y)
	var integral := _is_int(scale.x) and _is_int(scale.y)

	var lines: Array[String] = []
	lines.append("PvZCR debug r8  %s" % _display_toggle_text())
	lines.append("地格坐标(x,y)：左上=(0,0)  右=+x  下=+y")
	lines.append(_hand_text())
	lines.append(_uses_text())
	lines.append("base %dx%d   zoom %.2f (integer=%s)   presets=%s" % [
		base.x, base.y, scale.x, "YES" if integral else "NO", _preset_note()])
	lines.append("visible %.0fx%.0f  occupied %.0fx%.0f @%d,%d  tolerance %dpx" % [
		canvas.x, canvas.y, occupied.x, occupied.y,
		int(canvas_origin.x), int(canvas_origin.y), GameConstants.ZOOM_FIT_TOLERANCE_PX])
	lines.append("window %dx%d  black bars L%d R%d T%d B%d (%.1f%%)" % [
		window.x, window.y, left_bar, right_bar, top_bar, bottom_bar, bar_ratio * 100.0])
	var yard_center := GameConstants.current_yard_center()
	lines.append("camera (%.0f,%.0f)  yard center (%.0f,%.0f)" % [
		camera_pos.x, camera_pos.y, yard_center.x, yard_center.y])
	lines.append("grid %d 列 x %d 行 @32px origin=(%.0f,%.0f)" % [
		_grid.cols, _grid.rows, _grid.origin.x, _grid.origin.y])
	lines.append("mouse %s" % _mouse_cell_text())
	lines.append("clicks %d  last: %s" % [_click_total, _click_note])
	lines.append(_wave_text())
	# 按键清单放在最后：它是"参考信息"，滚上去看的时候不影响前面的实时读数
	lines.append(_key_legend())
	lines.append("==============================================================================")
	return "\n".join(lines)


## 波次读数（第 29 轮）。
##
## ⚠ 这里**不 import** `gameplay/battle/wave_director.gd`：本层只要求"注入的对象有一个
##   返回字符串的 `describe()`"。这样调试叠层与波次实现的耦合只剩一个方法名，
##   将来换实现时本文件一行都不用改。
func _wave_text() -> String:
	if _wave_director == null:
		return "wave: (n/a)"
	if not _wave_director.has_method("describe"):
		return "wave: (no describe())"
	return "wave: %s" % String(_wave_director.describe())


## **玩家的"手" + 叶绿素数量**（第 34 轮新增）。
##
## 与波次读数同一套做法：只要求注入的"手"有一个 `describe()`，
## 因此本层不认识 `gameplay/battle/hand.gd`（也就不必跟着它的改动走）。
## 叶绿素数量问的是**记账处**（`core/plant_food_bank.gd`），不是波次管理器 ——
## 第 34 轮起那才是它的唯一出处。
func _hand_text() -> String:
	var parts := PackedStringArray()
	if _hand != null and _hand.has_method("describe"):
		parts.append(String(_hand.describe()))
	else:
		parts.append("hand: (n/a)")
	if _plant_food_bank != null:
		parts.append("pf=%d" % int(_plant_food_bank.count))
	return "  ".join(parts)


## **每关使用次数**（第 34 轮新增）：只列出"受次数限制"的那些卡，
## 由 `Planting.describe_uses()` 汇总（两列卡槽的卡组都过一遍）。
func _uses_text() -> String:
	if _planting == null or not _planting.has_method("describe_uses"):
		return "uses: (n/a)"
	var parts := PackedStringArray()
	for pack in _seed_packs:
		if pack == null:
			continue
		parts.append(String(_planting.describe_uses(pack.card_datas(), pack.slot_base)))
	return "uses: %s" % "  ".join(parts)


## 由 Battle 注入"玩家的手"、叶绿素记账处、两列卡槽与种植规则（第 34 轮）
##
## 四个都用**接口**（`describe()` / `count` / `card_datas()` / `describe_uses()`），
## 因此本层不认识那四个类 —— 与波次读数同一个理由。
func setup_tools(hand_ref, plant_food_bank_ref, seed_packs_ref, planting_ref) -> void:
	_hand = hand_ref
	_plant_food_bank = plant_food_bank_ref
	_seed_packs = seed_packs_ref
	_planting = planting_ref


## **全部调试按键的清单**（第 17 轮，业主要求显示在屏幕上）。
##
## 集中在一处：加按键时只改这里（+ 在 `strings.csv` 里补一行译文），
## 屏幕上的说明自动跟上，不会出现"代码里加了按键、说明忘了写"的情况。
##
## ⚠ **第 28 轮起文字改成中文**（业主：*"我希望将调试文本中的调试功能按键提示改为中文。"*），
##   并且**走国际化键**（11.1：代码里不得出现自然语言字面串）——
##   于是改文案只改 `translations/strings.csv`，不必动代码。
const LEGEND_KEYS: Array[String] = [
	"ui.debug.legend.1",
	"ui.debug.legend.2",
	"ui.debug.legend.3",
	"ui.debug.legend.4",
	"ui.debug.legend.5",
	"ui.debug.legend.6",
	"ui.debug.legend.7",
	"ui.wave.legend",
]


func _key_legend() -> String:
	var rows := PackedStringArray()
	for key in LEGEND_KEYS:
		rows.append(tr(key))
	return "\n".join(rows)


## 三个"玩法显示"开关的状态（一行短文本）
func _display_toggle_text() -> String:
	if _battle_ui == null:
		return "display: (n/a)"
	return "display health=%s damage=%s cooldown=%s" % [
		_on_off(_battle_ui.show_health),
		_on_off(_battle_ui.show_damage_numbers),
		_on_off(_battle_ui.show_card_cooldown)]


func _on_off(value: bool) -> String:
	return "on" if value else "OFF"


## 切换**一个**显示开关（第 18 轮：由循环改为三个独立按键）。
##
## ── 为什么不再用"循环"（第 17 轮的做法）──────────────────────
##   ① 业主第 18 轮要求"把三个显示开关拆成独立按键"；
##   ② 循环在实践里很难用：想单独关掉血量就得先猜"现在轮到第几个"；
##   ③ 第 17 轮那个循环键是 **F8，而 F8 在 Godot 里是调试器暂停键**，
##      业主报告"按下 F8 后游戏停止了"。换成 F9/F10/F11 也顺便绕开了它。
##
## `field` 是 `gameplay/battle_ui.gd` 上那个开关的属性名。
##
## ⚠ 第 24 轮起走 `BattleUi.toggle_display()` 而不是直接读写属性：
##   那个函数会在值真的变了之后发 `display_changed` 信号，由
##   `gameplay/battle/battle.gd` 让场上**所有生物立刻重画**一遍。
##   直接赋值会跳过这一步 —— 业主报的"按 F9 之后血量不出现、名字也不让位"
##   就是它：血条显隐与名字让位都是绘制时现算的，而翻一个 bool 不会让谁重画。
func _toggle_display(field: String) -> void:
	if _battle_ui == null:
		return
	_battle_ui.toggle_display(StringName(field))
	print("[debug] display toggles -> %s" % _display_toggle_text())


## 一键让所有植物瞬间冷却好（第 19 轮业主新增的调试功能）。
##
## 从场景里找种植管理器（唯一知道"谁在冷却"的对象），调它的 `finish_all_cooldowns()`。
## 这是**瞬时效果**：之后再种植物，冷却照原规则从头开始。
func _finish_all_cooldowns() -> void:
	var planting = BattleScene.find_owner(self, "planting")
	if planting == null or not planting.has_method("finish_all_cooldowns"):
		print("[debug] all cooldowns: planting not found")
		return
	var cleared: int = planting.finish_all_cooldowns()
	print("[debug] all cooldowns finished (%d entries cleared)" % cleared)


func _mouse_cell_text() -> String:
	var viewport := get_viewport()
	var world_pos: Vector2 = viewport.get_canvas_transform().affine_inverse() \
		* _virtual_mouse()
	var cell: Vector2i = _grid.world_to_cell(world_pos)
	if cell.x < 0:
		return "outside lawn  world (%.0f, %.0f)" % [world_pos.x, world_pos.y]
	return "cell x %d, y %d  world (%.0f, %.0f)" % [cell.x, cell.y, world_pos.x, world_pos.y]


## 鼠标当前位置，换算到"虚拟画布坐标"。
## get_mouse_position() 给出的是窗口坐标，需用 screen_transform 反变换。
func _virtual_mouse() -> Vector2:
	var viewport := get_viewport()
	return viewport.get_screen_transform().affine_inverse() * viewport.get_mouse_position()


func _mode_name() -> String:
	match mode:
		GameConstants.DEBUG_MODE_FULL:
			return "full"
		GameConstants.DEBUG_MODE_LAYOUT_ONLY:
			return "layout"
		_:
			return "off"


## 由 Battle 在收到一次点击时调用，用于在读数里显示"程序到底有没有收到点击"。
func note_click(info: String) -> void:
	_click_total += 1
	_click_note = info


func _is_int(value: float) -> bool:
	return absf(value - roundf(value)) < 0.001


func _apply_mode() -> void:
	if _label != null:
		# "仅布局"模式只看区域划分，不显示文字读数
		_label.visible = mode == GameConstants.DEBUG_MODE_FULL
	mode_changed.emit(mode)


## 切换到"目标放大倍数"。
##
## 为什么不是写死基准分辨率：放大倍数 = floor(窗口尺寸 / 基准分辨率)，
## 而窗口尺寸因显示器与窗口模式而异。写死的基准在某些机器上会掉一档。
## 因此这里按当前窗口反推需要的基准高度，并取一个能达到目标倍数的较大值
## （基准越大，画面里的可见范围越大）。达不到目标倍数时不报错，
## 而是取能达到的最大倍数并在读数里提示。
##
## 第 14 轮：判定"放得下"时允许每边最多溢出 ZOOM_FIT_TOLERANCE_PX 物理像素
## （Project Owner 要求：只溢出一点点就仍然允许这个倍数）。
func _set_zoom_target(target_zoom: int) -> void:
	# ⚠ 第 33 轮起算式搬到了 `core/display_scale.gd`（**唯一实现**）：
	#   "画面放大倍数"现在同时是**玩家设置**（暂停 / 主菜单的下拉框），
	#   两边各写一份迟早会出现"按键按到 4 倍、设置里选 4 倍却是别的倍数"。
	var window := DisplayServer.window_get_size()
	var canvas := DisplayScale.apply_world_zoom(get_viewport(), target_zoom, window)
	_zoom_note = "target %dx -> base %dx%d (window %dx%d, tolerance %dpx)" % [
		target_zoom, canvas.x, canvas.y, window.x, window.y,
		GameConstants.ZOOM_FIT_TOLERANCE_PX]
	print("[debug] %s" % _zoom_note)


## 第 14 轮：在 `GameConstants.RESOLUTION_PRESETS` 之间循环切换基准分辨率。
##
## 用途：业主想实机对比 480x270 与 448x242 哪种更合适。
## 切换后 Battle 会收到 viewport 的 size_changed 并重算庭院布局与 UI 缩放
## （因为 lawn_origin_for_current_canvas() 与 yard_center 都读运行时的画布尺寸）。
func _cycle_resolution_preset() -> void:
	var presets := GameConstants.RESOLUTION_PRESETS
	if presets.is_empty():
		return
	var current := _base_canvas()
	var index := 0
	for i in presets.size():
		if presets[i] == current:
			index = i
			break
	var next := presets[(index + 1) % presets.size()]
	_preset_note_text = "%dx%d -> %dx%d" % [current.x, current.y, next.x, next.y]
	_zoom_note = "resolution preset %s" % _preset_note_text
	_set_canvas(next)


func _preset_note() -> String:
	var presets := GameConstants.RESOLUTION_PRESETS
	var parts := PackedStringArray()
	for size in presets:
		parts.append("%dx%d" % [size.x, size.y])
	return "%s%s" % [",".join(parts), "  " + _preset_note_text if _preset_note_text != "" else ""]


func _set_canvas(size: Vector2i) -> void:
	# 运行时切换基准分辨率：需要在下一帧生效，因此用 deferred。
	# 切换后 Battle 会收到 size_changed 并重新计算 UI 缩放。
	ProjectSettings.set_setting("display/window/size/viewport_width", size.x)
	ProjectSettings.set_setting("display/window/size/viewport_height", size.y)
	get_viewport().set_deferred("content_scale_size", size)
	print("[debug] %s" % _zoom_note)