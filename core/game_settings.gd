extends RefCounted

## **玩家设置**（第 31 轮新增，F 阶段的骨架部分）。
##
## ── 现在只有一样东西：全局难度 ──────────────────────────────
##   业主第 31 轮的规则（**这是设计规则，不只是实现细节**）：
##
##   > *"游戏预期玩家可以随时在设置里修改全局难度，但在游戏进行期间不能修改，
##   > 修改全局难度会导致最后一次储存的游戏的进度丢失。也就是说，玩家在进入关卡之前，
##   > 这一关的难度就被确定了，不能在游戏过程中改。关卡从设计原则的角度上来讲也不应当覆写难度，
##   > 不过目前测试阶段允许暂时可以让关卡锁定为某个难度（而且，如果将来要出挑战关卡，
##   > 那么挑战关卡也可以就用这个方法锁定以困难难度运行，而不管玩家设置的全局难度是多少）。"*
##
##   落成三条：
##     1. **进关之前定下来**：`global_difficulty` 在关卡开始的那一刻被"抄"进关卡数据，
##        之后**本局不再改**（哪怕玩家中途去设置里改了全局难度）；
##     2. **关卡原则上不覆写难度**：`LevelData.difficulty` 的缺省是 `&"normal"`，
##        运行时会**被全局难度覆盖** —— 除非关卡显式声明"我锁定难度"（见下）；
##     3. **测试期 / 挑战关卡可以锁定**：`LevelData.lock_difficulty = true` 时，
##        关卡的 `difficulty` 说了算，全局难度被忽略。
##
## ── 存档（还没有）──────────────────────────────────────────
##   业主那句"修改全局难度会导致最后一次储存的游戏的进度丢失"要求**存档里记下这个难度**，
##   而存档系统属于 F1（还没做）。因此这里只留一个明确的落点注释：
##   **将来做存档时，`global_difficulty` 必须与"当前进度"一起存**，
##   并且在"读档时发现全局难度与进度里的难度不同"时丢弃该进度。
##
## ── 命令行（测试期用）──────────────────────────────────────
##   `-- --difficulty easy|normal|hard` 可以在一局开始时指定难度，
##   于是**不必改任何 `.tres`** 就能试三档（业主第 31 轮问过"改哪个变量"）。
##
## 实现约定：不使用 class_name，一律通过
##   const GameSettings = preload("res://core/game_settings.gd")
## 引用。

const Difficulty = preload("res://core/difficulty.gd")
## 画面缩放的唯一实现（世界倍率 / 基准画布），第 33 轮抽出
const DisplayScale = preload("res://core/display_scale.gd")
## "自动"画面倍数要回到预设的第一项基准分辨率
const GameConstants = preload("res://core/game_constants.gd")

## 玩家全局难度（设置界面做出之前的唯一入口是命令行 / 这里）
##
## ⚠ 它是 `static`：本工程没有 autoload 单例（沿用"一律 preload"的约定），
##   而"全局设置"按定义要跨场景存活，因此用类的静态变量。
static var global_difficulty: StringName = Difficulty.NORMAL

## ── **本局锁定的难度**（第 32 轮新增，业主的裁定）────────────────
##
## 业主第 32 轮把规则改得更明确：
##
##   > *"一个关卡一旦正式开始，这次关卡的难度在关卡开始的那一刻就会被锁定。
##   > 之后玩家如果再更改全局难度，更改不生效，但存档保留。比如，玩家先在主菜单把
##   > 全局难度改成困难。然后玩家开了一局游戏，保存，退出到标题界面。此时如果玩家把
##   > 全局难度改成普通，那么玩家再次读档时还是困难难度。"*
##
## 落成两条：
##   1. **关卡开始的那一刻**（`Battle._setup_level()`，也就是战斗场景建成、关卡数据
##      读进来的那一刻）调 `begin_run()` 把当时的全局难度**抄进** `run_difficulty`；
##      **重玩本关不重新抄**（同一局沿用锁定的那一档，与"存档里带着难度"一致）；
##   2. 之后无论谁改 `global_difficulty`，本局读到的都还是 `run_difficulty`
##      （读取入口只有 `difficulty_for_run()` / `LevelData.active_difficulty()`）。
##
## ⚠ **将来做存档（F1）时，`run_difficulty` 必须与进度一起存**：
##   读档时若它与进度里记的难度不同，按业主的原规则应当丢弃该进度。
static var run_difficulty: StringName = Difficulty.NORMAL
## 本局是否已经开始（`begin_run()` 置位，`end_run()` 清除）
static var run_active: bool = false

## 命令行 `-- --difficulty` 覆盖之前的难度值（`&""` = 没被覆盖过）。
##
## 只在"**存档里该写哪一档**"这一件事上有用：测试用的难度不该污染玩家的设置。
static var _saved_difficulty: StringName = &""

## 玩家可以在设置里调的加速倍率（第 31 轮：加速功能的 n，缺省 1.75）
static var speed_up_multiplier: float = 1.75

## 慢动作倍率（第 31 轮：0.1 倍速；业主说他之后会测这个常量是否合适）
static var slow_motion_multiplier: float = 0.1


# ---------------------------------------------------------------------------
# 玩家可调设置（第 33 轮新增：暂停界面 / 主菜单的"常规设置"）
# ---------------------------------------------------------------------------
#
# ── 为什么都放在这里 ────────────────────────────────────────
#   第 31 轮起 `GameSettings` 就是"玩家设置"的家（那时只有难度与两个倍率）。
#   第 33 轮把业主列出的常规设置全部收进来，好处有三个：
#     1. **唯一来源**：界面读写的是同一份值，不存在"设置界面显示了 A、游戏用的是 B"；
#     2. **落盘只有一处**：`to_dict()/from_dict()` 与玩家档案对接（业主："设置项目
#        记录在玩家进度里"）；
#     3. **自测不用碰界面**：改设置 = 改静态变量，断言游戏行为即可。
#
# ── 缺省值 ──────────────────────────────────────────────────
#   ⚠ 三个显示开关的缺省是 **false（全关）** —— 业主要求"默认全关，玩家可以自己去
#     设置里打开"。它们同时是 F9 / F10 / F11 那三个调试开关的**同一个值**
#     （快捷键与设置界面读写同一份状态，见 `gameplay/battle_ui.gd`）。
#   音量缺省给 70 / 80（不是 100）：本工程还没有音频资源，等接进来时
#   "没调过设置"的玩家听到的就已经是一个合理的音量。

## ── 音频 ────────────────────────────────────────────────────
## 两条总线（第 33 轮业主批准"现在就建总线并接上"）：
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"
## 音乐音量（0~100 的整数）与开关
static var music_volume: int = 70
static var music_enabled: bool = true
## 音效音量（0~100 的整数）与开关
static var sfx_volume: int = 80
static var sfx_enabled: bool = true

## ── 显示 ────────────────────────────────────────────────────
## 界面缩放（百分比）。影响 HUD 字号与设置界面自身的字号。
## ⚠ 与"画面放大倍数"是**两件事**：这个只动 UI 的大小，不动世界。
static var gui_scale_percent: int = 100
## 画面放大倍数：`0` = **自动**（基准分辨率用预设的第一项，倍数交给窗口）；
## 3 / 4 / 5 = 强制按这个整数倍显示（见 `core/display_scale.gd`）。
static var world_zoom: int = 0
## 可选的界面缩放档位（百分比）
const GUI_SCALE_OPTIONS: Array[int] = [75, 100, 125, 150, 200]
## 可选的画面放大档位（0 = 自动）
const WORLD_ZOOM_OPTIONS: Array[int] = [0, 3, 4, 5]

## ── 玩法显示开关（缺省全关）────────────────────────────────
## 与 `BattleUi.show_health` / `show_damage_numbers` / `show_card_cooldown` 一一对应
static var show_health: bool = false
static var show_damage_numbers: bool = false
static var show_card_cooldown: bool = false

## ── 主菜单的行为开关（第 33 轮）────────────────────────────
## "继续冒险"按钮：false = 直接继续游戏（缺省），true = 进入选关界面。
## ⚠ 业主要求这个设置**将来**要"先通关某个特定关卡才解锁"；第 33 轮他裁定
##   **先不锁**（谁都能改），因此本工程现在不做解锁判定 —— 将来加解锁只改这里。
static var continue_goes_to_level_select: bool = false


## ── 设置 <-> 档案 ───────────────────────────────────────────
##
## 玩家档案（`core/player_profile.gd`）里的 `settings` 就是本函数的输出。
## 读的时候**每一项都做类型夹取**：存档文件是玩家能手工改的文本，
## 一个越界的音量或一个不认识的档位不能让游戏崩或表现异常。
## 把当前设置打包成字典（写进玩家档案的那一份）。**静态**：本类的状态全是静态变量。
static func to_dict() -> Dictionary:
	return {
		"music_volume": music_volume,
		"music_enabled": music_enabled,
		"sfx_volume": sfx_volume,
		"sfx_enabled": sfx_enabled,
		"gui_scale_percent": gui_scale_percent,
		"world_zoom": world_zoom,
		"show_health": show_health,
		"show_damage_numbers": show_damage_numbers,
		"show_card_cooldown": show_card_cooldown,
		"continue_goes_to_level_select": continue_goes_to_level_select,
		# 难度也属于玩家设置（第 31 轮：进关前定下来）
		#
		# ⚠ 被 `-- --difficulty` 覆盖过时写**覆盖之前**的那一档：测试参数不该改玩家的设置。
		"global_difficulty": String(_saved_difficulty if _saved_difficulty != &"" \
			else global_difficulty),
		"speed_up_multiplier": speed_up_multiplier,
		"slow_motion_multiplier": slow_motion_multiplier,
	}


## 从档案里的设置字典恢复（缺项保留当前值 = 缺省值；非法值夹到合法范围）
## 从档案里的设置字典恢复（缺项保留当前值 = 缺省值；非法值夹到合法范围）。**静态**。
static func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	music_volume = clampi(int(data.get("music_volume", music_volume)), 0, 100)
	music_enabled = bool(data.get("music_enabled", music_enabled))
	sfx_volume = clampi(int(data.get("sfx_volume", sfx_volume)), 0, 100)
	sfx_enabled = bool(data.get("sfx_enabled", sfx_enabled))
	gui_scale_percent = _nearest_option(
		int(data.get("gui_scale_percent", gui_scale_percent)), GUI_SCALE_OPTIONS)
	world_zoom = _nearest_option(int(data.get("world_zoom", world_zoom)), WORLD_ZOOM_OPTIONS)
	show_health = bool(data.get("show_health", show_health))
	show_damage_numbers = bool(data.get("show_damage_numbers", show_damage_numbers))
	show_card_cooldown = bool(data.get("show_card_cooldown", show_card_cooldown))
	continue_goes_to_level_select = bool(data.get(
		"continue_goes_to_level_select", continue_goes_to_level_select))
	var difficulty = data.get("global_difficulty", null)
	if difficulty != null and Difficulty.is_valid(difficulty):
		# ⚠ 被命令行覆盖着的时候**不动** `global_difficulty`（本次会话一律用命令行那一档），
		#   但仍要把存档里的值记进 `_saved_difficulty`，好让"存回去"时还是原样。
		if _saved_difficulty != &"":
			_saved_difficulty = Difficulty.normalize(difficulty)
		else:
			global_difficulty = Difficulty.normalize(difficulty)
	speed_up_multiplier = maxf(0.01, float(data.get("speed_up_multiplier", speed_up_multiplier)))
	slow_motion_multiplier = maxf(0.0,
		float(data.get("slow_motion_multiplier", slow_motion_multiplier)))


## 把一个数值吸附到"档位表里最接近的那一档"（非法值 -> 最近的合法档）
static func _nearest_option(value: int, options: Array[int]) -> int:
	var best := value
	var best_distance := 1 << 30
	for option in options:
		var distance := absi(option - value)
		if distance < best_distance:
			best_distance = distance
			best = option
	return best


# ---------------------------------------------------------------------------
# 音频（第 33 轮：业主批准"现在就建总线并接上"）
# ---------------------------------------------------------------------------

## **保证 Music / SFX 两条总线存在**（缺了就建，主总线下的直属子总线）。
##
## ⚠ 为什么在代码里建而不是做一个 `default_bus_layout.tres`：
##   前者**不需要美术/音频资源**、不需要在编辑器里点，而且"缺了就补"是幂等的；
##   本工程还没有任何音频资源，等 G 阶段接进来时，只要把播放器的 `bus` 设成
##   `"Music"` / `"SFX"` 就自动受这里控制。
static func ensure_audio_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")


## 把音乐 / 音效音量**真正应用到引擎**（总线音量 + 静音开关）。
##
## 音量用**线性 -> 分贝**换算（`linear_to_db`）：滑块的 50 听起来就是"一半响"，
## 而不是"一半振幅"（后者听起来只小一点点）。0 直接静音，避免 `linear_to_db(0)` 的 -inf。
static func apply_audio() -> void:
	ensure_audio_buses()
	_apply_bus(BUS_MUSIC, music_volume, music_enabled)
	_apply_bus(BUS_SFX, sfx_volume, sfx_enabled)


static func _apply_bus(bus_name: String, volume: int, enabled: bool) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	var clamped := clampi(volume, 0, 100)
	var silent := not enabled or clamped <= 0
	AudioServer.set_bus_mute(index, silent)
	AudioServer.set_bus_volume_db(index, -80.0 if silent else linear_to_db(float(clamped) / 100.0))


## 当前的总线音量（0~100；静音时也返回设定值，便于自测断言"设了但没响"）
static func bus_volume(bus_name: String) -> float:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return -1.0
	return db_to_linear(AudioServer.get_bus_volume_db(index)) * 100.0


static func bus_muted(bus_name: String) -> bool:
	var index := AudioServer.get_bus_index(bus_name)
	return index >= 0 and AudioServer.is_bus_mute(index)


# ---------------------------------------------------------------------------
# 显示（第 33 轮：界面缩放 + 画面放大倍数）
# ---------------------------------------------------------------------------

## **界面缩放**（只动 UI）：把百分比交给屏幕 UI 层，由它刷新所有 HUD 字号。
## `_screen_ui_layer` 可以是 null（还没建界面时，例如自测直接跑战斗场景）——
## 那样只记下数值，等界面建好了自己会读 `gui_scale_percent`。
static func apply_gui_scale(screen_ui_layer_ref) -> void:
	if screen_ui_layer_ref != null and screen_ui_layer_ref.has_method("set_gui_scale"):
		screen_ui_layer_ref.set_gui_scale(float(gui_scale_percent) / 100.0)


## **画面放大倍数**：0 = 自动（回到预设的第一项基准分辨率），3/4/5 = 强制那一档。
## 返回实际应用的基准画布尺寸（自测与调试读数用）。
static func apply_world_zoom(viewport_ref) -> Vector2i:
	if viewport_ref == null:
		return Vector2i.ZERO
	if world_zoom <= 0:
		var presets := GameConstants.RESOLUTION_PRESETS
		if presets.is_empty():
			return Vector2i.ZERO
		return DisplayScale.apply_base_canvas(viewport_ref, presets[0])
	return DisplayScale.apply_world_zoom(viewport_ref, world_zoom)


## 一次性应用"与界面无关"的设置（启动时、以及设置变化时调用）
static func apply_all(screen_ui_layer_ref = null, viewport_ref = null) -> void:
	apply_audio()
	apply_gui_scale(screen_ui_layer_ref)
	apply_world_zoom(viewport_ref)


## 调试读数
static func describe() -> String:
	return ("settings: music=%d%s sfx=%d%s gui=%d%% world=%s health=%s damage=%s cooldown=%s "
		+ "difficulty=%s continue_to_select=%s") % [
		music_volume, "" if music_enabled else "(mute)",
		sfx_volume, "" if sfx_enabled else "(mute)",
		gui_scale_percent, "auto" if world_zoom <= 0 else "%dx" % world_zoom,
		str(show_health), str(show_damage_numbers), str(show_card_cooldown),
		String(global_difficulty), str(continue_goes_to_level_select)]


## 设置全局难度。只接受合法记号（不合法时返回 false、不改动）。
##
## ⚠ **只能在"进入关卡之前"调用**：本函数不检查当前是否在战斗中
##   （那需要知道战斗场景的状态，属于 UI 流程的事）。
##
## ⚠ 第 32 轮起它**不会影响已经开始的这一局** —— 已经锁定的难度记在
##   `run_difficulty` 里（见那里的说明），本函数只改"下一局用什么难度"。
static func set_global_difficulty(value) -> bool:
	if not Difficulty.is_valid(value):
		return false
	global_difficulty = Difficulty.normalize(value)
	return true


## **关卡开始的那一刻调用它**：把当时的全局难度锁定为本局难度。
##
## ⚠ **幂等**（第 32 轮的一条硬要求）：已经在进行中的一局**不会**被第二次调用
##   改掉难度 —— 这正是"重玩本关沿用同一档难度"与业主那条存档规则的实现方式
##   （重玩会重新走一次 `Battle._setup_level()`，而它必须拿回**同一个**答案）。
##
## 返回本局生效的难度记号。
static func begin_run(difficulty = null) -> StringName:
	if run_active:
		return run_difficulty
	var wanted = global_difficulty if difficulty == null else difficulty
	run_difficulty = Difficulty.normalize(wanted)
	run_active = true
	return run_difficulty


## **本局结束**（返回主菜单 / 关掉这一局时调用）：解除锁定，
## 下一关重新按当时的全局难度开局。
##
## ⚠ 主菜单还没做，因此现在**没有正式调用方**（自测与将来的"返回主菜单"用它）。
##   不调用也不会出错：`begin_run()` 在下一局会照旧返回锁定值。
static func end_run() -> void:
	run_active = false
	run_difficulty = Difficulty.NORMAL


## **本局实际使用的难度**（唯一读取入口；关卡数据请走 `LevelData.active_difficulty()`）。
##
## 已经开局 -> 锁定值（业主："之后玩家如果再更改全局难度，更改不生效"）；
## 还没开局（自检 / 自测 / 将来在主菜单里预览）-> 当前的全局难度。
static func difficulty_for_run() -> StringName:
	if run_active:
		return run_difficulty
	return global_difficulty


## 从命令行读 `--difficulty <记号>`（测试期入口）。返回是否读到了。
##
## 不传时保持缺省（普通难度），因此**不传参数 = 与以前完全一样**。
##
## ⚠ 第 33 轮：它**不会**把测试用的难度写回玩家的存档 —— 本函数会把"命令行之前"
##   的那一档记在 `_saved_difficulty` 里，`to_dict()` 存的是那一份
##   （见 `to_dict()` 的注释）。否则一次 `-- --difficulty hard` 的测试就会**永久**
##   改掉玩家的难度设置，而玩家自己完全不知道。
static func apply_command_line() -> bool:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	var index := args.find("--difficulty")
	if index < 0 or index + 1 >= args.size():
		return false
	var token = args[index + 1]
	if not Difficulty.is_valid(token):
		push_error("[settings] --difficulty 的值不合法：%s（只有 easy / normal / hard）" % str(token))
		return false
	_saved_difficulty = global_difficulty
	global_difficulty = Difficulty.normalize(token)
	print("[settings] 全局难度 = %s（命令行覆盖；不会写回存档）" % String(global_difficulty))
	return true
