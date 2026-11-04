extends Node2D

## **游戏入口 / 应用外壳**（第 33 轮从"直接进战斗"扩成"主菜单 <-> 战斗"）。
##
## ── 它现在是"场景流程"的唯一负责人──────────────────────────
##   ```
##   启动 -> 读档案与设置 -> 主菜单 --(冒险)--> 战斗 --(通关/失败/保存并退出)--> 主菜单
##                                                    |
##                                                    +--(重玩)--> 新的战斗
##   ```
##
##   为什么把这些放在这里而不是战斗里：战斗场景不知道"玩家还有没有别的关卡"、
##   也不知道"档案存在哪"。**流程与存档属于外壳**，战斗只关心"打这一关"。
##
## ── 与外层的两个约定（都是第 32/33 轮的教训）─────────────────
##   1. **换场景一律用"延迟调用 + 先 remove_child 再 queue_free"**：
##      `reload_current_scene()` 会当场把当前场景摘下来，让 `get_viewport()` 变 null
##      （第 32 轮业主实测的闪退，见 `docs/HANDOFF_PROMPT.md` 第 4.9 条）；
##      而新旧节点同名（`Battle`）时后加进来的会被引擎改名成 `@Battle@2`。
##   2. **战斗场景要注入的信息在 `add_child()` 之前写好**（`_ready()` 里就会读它们）。
##
## 实现约定：不使用 class_name，一律 preload。

const BATTLE_SCENE = preload("res://gameplay/battle/battle.tscn")
## 数据自检入口（第 21 轮）：`-- --verify` 时只检查数据然后退出，不进游戏
const VerifyData = preload("res://tools/verify_data.gd")
## 玩家设置（第 31 轮起；第 33 轮扩成完整的常规设置）
const GameSettings = preload("res://core/game_settings.gd")

## 第 57 轮：**设备级设置**（除难度外的全部设置项跟随当前设备）
const DeviceSettings = preload("res://core/device_settings.gd")
## 玩家档案（第 33 轮）：档案与进度的唯一管理者
const ProfileManager = preload("res://core/profile_manager.gd")
## 关卡表（第 33 轮）：冒险模式的关卡顺序
const CampaignData = preload("res://core/data/campaign_data.gd")
## 难度记号（第 33 轮：主菜单要显示当前难度）
const Difficulty = preload("res://core/difficulty.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const MainMenu = preload("res://ui/main_menu.gd")
const ProfilePanel = preload("res://ui/profile_panel.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")
## **图鉴**（第 53 轮）：主菜单左下角那颗绿色「图鉴」按钮现在真的能打开它了
const AlmanacPanel = preload("res://ui/almanac_panel.gd")
## **选关界面**（第 54 轮）：冒险模式的关卡选择（路线图 F3 的最后一块）
const LevelSelectPanel = preload("res://ui/level_select_panel.gd")
## **教程关询问界面**（第 54 轮）：第一次进入冒险模式时问"要不要玩教程关"
const TutorialPrompt = preload("res://ui/tutorial_prompt.gd")

## 冒险模式的关卡表（第 33 轮只有它一个模式有内容）
const CAMPAIGN_PATH := "res://data/campaigns/adventure.tres"

## 当前战斗场景（没有战斗时为 null）
var battle: Node2D = null
## 菜单用的屏幕 UI 层（刻意放在战斗那层（95）**之下**，免得菜单盖住战斗界面）
var menu_layer = null
var main_menu = null
var profile_panel = null
var menu_settings = null
## **图鉴面板**（第 53 轮）：与主菜单 / 档案面板同住菜单那一层
var almanac_panel = null
## **选关界面**（第 54 轮）：与主菜单同住菜单层；打开时主菜单藏起来
var level_select = null
## **教程关询问界面**（第 54 轮）：第一次点「开始冒险」时弹出
var tutorial_prompt = null
## 冒险模式的关卡表（`CampaignData`）
var campaign: Resource = null
## **关卡表加载失败时，第一个坏掉的根因文件**（第 35 轮；"" = 关卡表是好的）
##
## 业主第 35 轮实测报的第一个问题：他在 `cherrybomb.tres` 里少写了一个逗号，
## 于是关卡表连带加载不出来，而主菜单只给了一句笼统的「找不到关卡表（工程数据有问题）」——
## 玩家（和业主）根本不知道是哪个文件。现在点"开始冒险"会直接报出文件名。
var campaign_error := ""

var _restart_pending: bool = false


func _ready() -> void:
	# ⚠ 自检必须放在最前面：它要能在一个"数据坏了"的工程里跑起来
	#   —— 所以不能先 instantiate 战斗场景（那会因数据问题直接崩或刷一屏错误）。
	#   检查完立刻退出，不显示任何东西。
	if VerifyData.is_requested():
		var problems := VerifyData.run()
		get_tree().quit(1 if problems > 0 else 0)
		return
	_setup_display()
	_load_campaign()
	# 玩家档案：第一次运行时自动建一个（否则设置没地方存、进度也没地方记）
	ProfileManager.ensure_active()
	# ⚠ **第 39 轮调整了这里的顺序**：语言属于玩家设置（存在档案里），
	#   而"把语言装上去"同时要重建**字体家族链**（见 core/locales.gd）——
	#   所以必须**先读档案，再设语言与字体**，否则玩家选的语言要等到下次启动才对。
	_load_settings_from_profile()
	# ⚠ 命令行参数放在"读档案"**之后**：测试期 `-- --difficulty hard` 要能盖过
	#   档案里存的那一档（`GameSettings.apply_command_line()` 会记住原值，
	#   因此**不会**把测试用的难度写回玩家的存档，见该函数的说明）。
	GameSettings.apply_command_line()
	_setup_locale()
	_build_menu_ui()
	GameSettings.apply_all(menu_layer, get_viewport())
	_show_main_menu()
	_setup_auto_quit()
	# 调试 / 验收用：`-- --almanac` 启动即打开图鉴（见 docs/LAUNCH_ARGUMENTS.md）
	_open_almanac_if_requested()


# ---------------------------------------------------------------------------
# 启动时的准备工作（第 33 轮之前就在，顺序保持不变）
# ---------------------------------------------------------------------------

func _load_campaign() -> void:
	campaign_error = ""
	if not ResourceLoader.exists(CAMPAIGN_PATH):
		campaign_error = VerifyData.first_broken_resource()
		push_error("[main] 找不到关卡表：%s" % CAMPAIGN_PATH)
		return
	campaign = load(CAMPAIGN_PATH)
	if campaign == null:
		# 第 35 轮：**问一句"到底哪个文件坏了"**，好让玩家看到的是文件名而不是
		# "工程数据有问题"这种无从下手的提示（诊断只读工程里的 .tres/.tscn）。
		campaign_error = VerifyData.first_broken_resource()
		push_error("[main] 关卡表加载失败：%s" % CAMPAIGN_PATH)
	if campaign_error != "":
		push_error("[main] 第一个坏掉的根因文件：%s" % campaign_error)


## **把设置读进 `GameSettings`**（第 57 轮：设备设置 + 存档里的难度）。
##
## ⚠ **第 57 轮起分成两个来源**（业主要求"除难度外的所有设置项都跟随当前设备，
##   只有难度跟随存档"）：
##   ① **设备设置**（`user://saves/settings.json`）—— 音量 / 缩放 / 语言 / 显示开关 ……
##      ⚠ 读它时**不读难度**（`read_difficulty = false`）；
##   ② **存档的难度**（`profile.settings`）—— 只有 `global_difficulty` 这一项。
##
## ⚠ **顺序有意**：先读设备设置（它把 `global_difficulty` 也带成缺省或设备上的值），
##   再读存档里的难度覆盖上去 —— 于是"难度跟着存档走"这条仍然成立。
##
## ⚠ 老存档兼容：设备设置文件还不存在时，用**当前存档的旧 settings** 当初始值写一份
##   （见 `core/device_settings.gd::load()` 的 `fallback` 参数），
##   于是玩家已经调好的音量不会被打回缺省。
func _load_settings_from_profile() -> void:
	# ① 设备设置（除难度外的一切）
	var profile = ProfileManager.active()
	var legacy: Dictionary = profile.settings if profile != null else {}
	DeviceSettings.load_device_settings(legacy)
	DeviceSettings.apply_to_game_settings()
	# ② 存档里的难度
	if profile != null:
		GameSettings.from_dict(profile.settings, true)


## **把设置写回去**（第 57 轮：设备设置写设备文件，难度写存档）。
##
## ⚠ 两条都要写：改音量 -> 设备文件；改难度 -> 存档。
##   存档那边只写**难度**（`to_profile_dict()`），存档不再承担其余设置项。
func _save_settings() -> void:
	DeviceSettings.save_from_game_settings()
	var profile = ProfileManager.active()
	if profile == null:
		return
	profile.settings = GameSettings.to_profile_dict()
	ProfileManager.save_active()


## 语言设置（**第 39 轮起由玩家设置决定**）。
##
## 11.1 已确认：首批语言只有**简体中文**；第 39 轮起英语（`en_US`）也做完了，
## 玩家可以在主菜单右上角的 `中/En` 按钮或设置面板里切换（见 `core/locales.gd`）。
##
## ⚠ 本函数做两件事，缺一不可：`TranslationServer.set_locale()`（`tr()` 读它）
##   与 `Fonts.setup()`（字体文件链按语言选）—— 两者都在 `Locales.apply()` 里，
##   调用方不会漏掉第二件。
##
## ⚠ 它必须在**任何界面建出来之前**跑（`_ready()` 里的顺序见那里）：
##   字体是全局默认主题的一部分（`Fonts._apply_default()`），跑晚了界面会用旧字体。
func _setup_locale() -> void:
	GameSettings.apply_language()


## 显示设置：把根窗口的缩放方式从 VIEWPORT 改成 CANVAS_ITEMS。
##
## ── 为什么必须改（Godot 4.7 实测）─────────────────────────────
## project.godot 里是 window/stretch/mode="viewport"。该模式会把**整幅画面**
## 先渲染进 448x242 / 480x270 的虚拟画布，再整数倍放大到窗口。于是字号 9 的文字是按
## 9 像素栅格化的，放大 4 倍之后必然发虚。
##
## 改成 CANVAS_ITEMS 之后渲染缓冲变成真正的窗口像素尺寸，字号 8 的文字会以
## 8 x 4 = 32 像素栅格化并 1:1 落到屏幕上 —— 清晰。
## ⚠ 代价：虚拟画布不再充当"整帧缓冲"，因此绘制位置要落在整数虚拟像素上。
func _setup_display() -> void:
	var window := get_window()
	if window == null:
		return
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


## **临时调试**：`-- --quit-after-cs <厘秒>` 让游戏跑够这么多**物理步**之后自己退出。
## ⚠ 只接在自己启动的进程上（见 `docs/HANDOFF_PROMPT.md` 的"不要杀进程"）。
var _auto_quit_left_cs: int = -1


func _setup_auto_quit() -> void:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	var index := args.find("--quit-after-cs")
	if index < 0 or index + 1 >= args.size():
		return
	var limit_cs := int(args[index + 1])
	if limit_cs <= 0:
		return
	_auto_quit_left_cs = limit_cs
	print("[debug] auto quit after %d 厘秒（按物理步计）" % limit_cs)


func _physics_process(_delta: float) -> void:
	if _auto_quit_left_cs < 0:
		return
	_auto_quit_left_cs -= 1
	if _auto_quit_left_cs <= 0:
		print("[debug] auto quit now")
		get_tree().quit(0)


# ---------------------------------------------------------------------------
# 菜单界面
# ---------------------------------------------------------------------------

func _build_menu_ui() -> void:
	menu_layer = ScreenUiLayer.new()
	menu_layer.name = "MenuLayer"
	# ⚠ 刻意比战斗的屏幕 UI 层（95）低：菜单是"外面那一层"，不该盖住战斗界面
	#   （两者不会同时可见，但这样即使出现意外也不会挡住玩家操作）
	menu_layer.layer = 90
	add_child(menu_layer)

	main_menu = MainMenu.new()
	main_menu.name = "MainMenu"
	main_menu.setup(menu_layer)
	main_menu.action_requested.connect(_on_menu_action)
	menu_layer.add_child(main_menu)

	profile_panel = ProfilePanel.new()
	profile_panel.name = "ProfilePanel"
	profile_panel.setup(menu_layer)
	profile_panel.profile_changed.connect(_on_profile_changed)
	profile_panel.action_requested.connect(_on_profile_panel_action)
	menu_layer.add_child(profile_panel)

	menu_settings = SettingsPanel.new()
	menu_settings.name = "MenuSettings"
	menu_settings.setup(menu_layer)
	menu_settings.changed.connect(_on_menu_settings_changed)
	menu_settings.action_requested.connect(_on_menu_settings_action)
	menu_layer.add_child(menu_settings)

	# 图鉴（第 53 轮）：最后加进来 = 画在最上层；它与其它面板一样只在打开时可见
	almanac_panel = AlmanacPanel.new()
	almanac_panel.name = "AlmanacPanel"
	almanac_panel.setup(menu_layer)
	almanac_panel.closed.connect(_on_almanac_closed)
	menu_layer.add_child(almanac_panel)

	# 选关界面（第 54 轮）：与主菜单同层，打开时主菜单藏起来。
	# ⚠ 刻意**不接** `closed` 信号：点关卡开打时 `_start_level()` 也会关面板，
	#   那时不能把主菜单喊出来。"玩家主动返回"一律走 `ACTION_BACK`（返回按钮 / Esc）。
	level_select = LevelSelectPanel.new()
	level_select.name = "LevelSelect"
	level_select.setup(menu_layer)
	level_select.action_requested.connect(_on_level_select_action)
	level_select.level_play_requested.connect(_on_level_select_level_play)
	menu_layer.add_child(level_select)

	# 教程关询问界面（第 54 轮）：整屏弹窗，盖在选关界面 / 主菜单之上。
	# 第 55 轮起三选一：玩教程关 / 跳过教程 / 取消（× 与 Esc）。
	tutorial_prompt = TutorialPrompt.new()
	tutorial_prompt.name = "TutorialPrompt"
	tutorial_prompt.setup(menu_layer)
	tutorial_prompt.play_requested.connect(_on_tutorial_play)
	tutorial_prompt.skip_requested.connect(_on_tutorial_skip)
	tutorial_prompt.cancel_requested.connect(_on_tutorial_cancel)
	menu_layer.add_child(tutorial_prompt)


## 回到主菜单（进入/离开关卡的唯一入口）
func _show_main_menu() -> void:
	_settle_battle()
	# 离开关卡 -> 解除本局难度锁定（下一局重新按玩家设置定，见 8.7）
	GameSettings.end_run()
	if menu_layer != null and menu_layer.get_viewport() != null:
		GameSettings.apply_all(menu_layer, get_viewport())
	# 图鉴是"另一个界面"：回主菜单时一定收起来（它开着时主菜单是藏起来的）
	if almanac_panel != null and almanac_panel.is_open():
		almanac_panel.close_panel()
	if main_menu != null:
		main_menu.visible = true
	if profile_panel != null:
		profile_panel.close_panel()
		profile_panel.rebuild_for_scale()
	if menu_settings != null:
		menu_settings.close_panel()
		menu_settings.rebuild_for_scale()
	# 选关界面 / 教程询问界面（第 54 轮）：回主菜单时一定收起来
	if level_select != null:
		level_select.close_panel()
	if tutorial_prompt != null:
		tutorial_prompt.close_panel()
	_refresh_menu()


## **打开图鉴**（第 53 轮）：主菜单左下角绿色「图鉴」按钮的唯一落点。
## 第 54 轮起，选关界面上也有一个「图鉴」按钮 —— 两者都走这里，
## 因此"把谁藏起来"要按当前可见的是主菜单还是选关界面来定。
##
## 图鉴是整屏界面，因此打开时把下面那一层藏起来（省一次整屏重画，也避免误点）。
func _open_almanac() -> void:
	if almanac_panel == null:
		return
	if main_menu != null and main_menu.visible:
		main_menu.visible = false
	elif level_select != null and level_select.is_open():
		level_select.visible = false
	almanac_panel.open()


## 图鉴关闭了 -> 把下面那一层重新显示出来（主菜单或选关界面）
func _on_almanac_closed() -> void:
	if level_select != null and level_select.is_open():
		level_select.visible = true
		level_select.rebuild_for_scale()
		return
	if main_menu != null:
		main_menu.visible = true
	_refresh_menu()


## `-- --almanac`：启动后直接打开图鉴（验收 / 截图用；见 docs/LAUNCH_ARGUMENTS.md）
func _open_almanac_if_requested() -> void:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	if args.has("--almanac"):
		_open_almanac()


## ── 第 57 轮：**键盘退出**（主菜单 / 设置面板 / 存档管理面板）──────
##
## 业主要求：
##   * *"我希望让主菜单中的设置界面和存档管理界面也可以通过空格键或ESC键退出。"*
##   * *"我希望在主菜单中，当玩家按ESC键时，行为应该和玩家点击退出按钮相同。"*
##
## 判据（**从上到下，谁开着就处理谁**）：
##   ① 弹窗类（教程询问 / 图鉴 / 选关）—— 它们各自已经处理 Esc（见各自的
##      `_unhandled_key_input()`），**这里不插手**（否则会两个地方都退）；
##   ② 设置面板开着 -> 空格 / ESC = 关闭设置面板；
##   ③ 存档管理面板开着 -> 空格 / ESC = 关闭存档管理面板；
##   ④ 其它情况（在主菜单上）-> ESC = **与点击「退出」按钮相同**
##      （即弹二次确认，而不是直接退出游戏 —— 见 `ACTION_QUIT`）。
##
## ⚠ **空格在主菜单上不做事**（业主要求只提到"设置界面和存档管理界面"用空格退出）。
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE, KEY_SPACE:
			_handle_exit_key(key.keycode == KEY_SPACE)
		_:
			pass


## 上面那个键盘处理的**实际动作**（拆出来是为了能直接测）。
##
## `is_space` = 这次按的是空格（空格只在面板里有效，主菜单上不做事）。
func _handle_exit_key(is_space: bool) -> void:
	# ① 弹窗类界面各自处理（它们比面板更"上层"）
	if _overlay_open():
		return
	# ② 设置面板
	if menu_settings != null and menu_settings.is_open():
		menu_settings.close_panel()
		_refresh_menu()
		return
	# ③ 存档管理面板
	if profile_panel != null and profile_panel.is_open():
		profile_panel.close_panel()
		_refresh_menu()
		return
	# ④ 主菜单：ESC = 点「退出」（弹二次确认）
	if is_space:
		return
	if main_menu != null and main_menu.visible:
		main_menu.show_quit_confirm()


## **当前有没有弹窗类界面开着**（教程询问 / 图鉴 / 选关）。
##
## ⚠ 它们各自处理 Esc（返回上一级 / 取消），所以主菜单这一层**必须让路** ——
##   否则在图鉴里按 Esc 会先被这里截走（关掉整个主菜单）。
func _overlay_open() -> bool:
	if tutorial_prompt != null and tutorial_prompt.is_open():
		return true
	if almanac_panel != null and almanac_panel.is_open():
		return true
	if level_select != null and level_select.is_open():
		return true
	return false


## 刷新主菜单上的文案（玩家名 / 进度 / 冒险按钮）
func _refresh_menu() -> void:
	if main_menu == null:
		return
	var profile = ProfileManager.active()
	if profile == null:
		main_menu.refresh(tr("ui.menu.no_profile"), _version_text(), {
			"label": tr("ui.menu.start_adventure"), "sub": "", "enabled": false})
		return
	main_menu.refresh(_player_line(profile), _version_text(), _adventure_button_state(profile))


## 蓝卡上的那一行："名字 · 已通关 N/M 关"
func _player_line(profile) -> String:
	var total := 1
	if campaign != null:
		total = maxi(1, campaign.level_count())
	return tr("ui.menu.player_line") % [profile.name, profile.cleared_count(), total]


## 蓝卡第二行："版本 x.y.z · 点击管理档案"
func _version_text() -> String:
	return tr("ui.menu.version_line") % _version()


func _version() -> String:
	var raw = ProjectSettings.get_setting("application/config/version", "0.0.0")
	return String(raw)


## **冒险按钮现在该是什么样**（文案 + 副标题 + 能不能点）
func _adventure_button_state(profile) -> Dictionary:
	var target := _adventure_target(profile)
	if target.is_empty():
		return {"label": tr("ui.menu.start_adventure"), "sub": "", "enabled": false}
	var level: Resource = target["level"]
	var sub := _level_name(level)
	if not target["run"].is_empty():
		sub = "%s · %s" % [sub, Difficulty.describe(target["difficulty"])]
	# "没玩过冒险"= 一条进度都没有 -> 开始冒险；否则继续冒险（业主第 33 轮的措辞）
	var label := tr("ui.menu.start_adventure") if profile.run_count() == 0 \
		else tr("ui.menu.continue_adventure")
	return {"label": label, "sub": sub, "enabled": true}


## **冒险模式现在该玩哪一关**（主菜单文案与"点击之后做什么"共用这一处）
##
## 规则（业主第 33 轮 + 第 54 轮修订）：
##   * 没玩过 -> **第一个还没通关的关**（新玩家 = 第一关；跳过教程的玩家 = 第一个正式关，
##     因为 `apply_tutorial_skip()` 已把教程关全部标记为已通关）；
##   * 有没通关的进度 -> 继续它；
##   * 最近的进度已通关 -> 往后的第一个**还没通关的**关（跳过教程后，下一关可能
##     已经是通关状态，此时要继续往后找）；已经在最后一关 -> 就在那一关重玩。
func _adventure_target(profile) -> Dictionary:
	if campaign == null or profile == null or campaign.level_count() == 0:
		return {}
	var latest: Dictionary = profile.latest_run()
	if latest.is_empty():
		return {"level": campaign.first_uncleared_level(profile),
			"difficulty": GameSettings.global_difficulty, "run": {}}
	var current_id := StringName(String(latest.get("level_id", "")))
	if bool(latest.get("cleared", false)):
		var next: Resource = campaign.next_of_id(current_id)
		# 跳过教程之后，紧接着的几个关可能已经被标记为已通关 —— 继续往后找
		while next != null and profile.has_method("is_cleared") \
				and bool(profile.is_cleared(next.id)):
			next = campaign.next_of_id(next.id)
		if next != null:
			return {"level": next, "difficulty": GameSettings.global_difficulty, "run": {}}
		return {"level": campaign.level_by_id(current_id),
			"difficulty": StringName(String(latest.get("difficulty", "normal"))),
			"run": latest}
	var level: Resource = campaign.level_by_id(current_id)
	if level == null:
		level = campaign.first_uncleared_level(profile)
	return {"level": level, "difficulty": StringName(String(latest.get("difficulty", "normal"))),
		"run": latest}


## 关卡 id -> 玩家看得懂的名字（走国际化键）
func _level_name(level: Resource) -> String:
	if level == null:
		return ""
	if level.name_key != "":
		return tr(level.name_key)
	return String(level.id)


func _on_menu_action(action: StringName) -> void:
	match action:
		MainMenu.ACTION_ADVENTURE:
			_start_adventure()
		MainMenu.ACTION_SETTINGS:
			if menu_settings != null:
				# 第 55 轮：「跳过教程关」/「继续冒险时」两行的可见性由档案决定
				# （解锁 <-> 没解锁各隐藏一行），必须在 open() **之前**设好
				menu_settings.set_tutorial_resolved(_tutorial_resolved())
				menu_settings.open(SettingsPanel.MODE_MENU)
		MainMenu.ACTION_LANGUAGE:
			_toggle_language()
		MainMenu.ACTION_PROFILES:
			if profile_panel != null:
				profile_panel.open(campaign)
		MainMenu.ACTION_QUIT:
			# **第 40 轮**：点"退出"只弹二次确认（业主："退出游戏时应加弹窗提示二次确认"），
			# 真正退出走下面那个 `ACTION_QUIT_CONFIRMED`
			if main_menu != null:
				main_menu.show_quit_confirm()
		MainMenu.ACTION_QUIT_CONFIRMED:
			get_tree().quit(0)
		MainMenu.ACTION_SURVIVAL, MainMenu.ACTION_MINIGAME, MainMenu.ACTION_CHALLENGE:
			if main_menu != null:
				main_menu.show_message(tr("ui.menu.locked_message"))
		MainMenu.ACTION_SHOP, MainMenu.ACTION_ACHIEVEMENT:
			if main_menu != null:
				main_menu.show_message(tr("ui.menu.coming_soon"))
		MainMenu.ACTION_ALMANAC:
			_open_almanac()
		_:
			pass


## 点"开始冒险 / 继续冒险"
##
## ── 第 54 轮起的完整判据（设计文档 11.14）──────────────────────
##   1. 设置「继续冒险时 -> 进入选关界面」**开着**、且**正式冒险已解锁**
##      （`PlayerProfile.formal_adventure_unlocked`：通关教程关 / 跳过教程）-> **打开选关界面**；
##   2. 否则，如果这是玩家**第一次**进入冒险（一条进度都没有、正式冒险还没解锁）:
##      弹出**教程关询问界面**（玩教程关 / 跳过教程），不直接开打；
##   3. 否则 -> 照旧直接继续（"还没解锁选关"时给一句如实提示，不是静默直接玩）。
func _start_adventure() -> void:
	var profile = ProfileManager.ensure_active()
	if profile == null:
		return
	var target := _adventure_target(profile)
	if target.is_empty():
		if main_menu != null:
			# 第 35 轮：能说出"哪个文件坏了"就说出来（见 `campaign_error` 的说明）。
			if campaign_error != "":
				main_menu.show_message(tr("ui.menu.data_error") % campaign_error)
				push_error("[main] 工程数据有问题：%s 加载失败（跑 --verify 看全部问题）"
					% campaign_error)
			else:
				main_menu.show_message(tr("ui.menu.no_campaign"))
		return
	# ① 选关界面（设置开着 + 正式冒险已解锁）
	if GameSettings.continue_goes_to_level_select and profile.is_formal_adventure_unlocked():
		_open_level_select()
		return
	# ② 第一次进入冒险：问要不要玩教程关（有教程关可问时才问）
	if profile.latest_run().is_empty() and not profile.is_formal_adventure_unlocked() \
			and not GameSettings.skip_tutorial and campaign != null and campaign.tutorial_levels > 0:
		_open_tutorial_prompt()
		return
	# ③ 设置开着但还没解锁选关：如实告诉玩家为什么这次不进选关
	if GameSettings.continue_goes_to_level_select and not profile.is_formal_adventure_unlocked():
		if main_menu != null:
			main_menu.show_message(tr("ui.menu.level_select_locked"))
	_play_target(profile, target)


## **打开选关界面**（第 54 轮）：主菜单藏起来，面板接管。
func _open_level_select() -> void:
	if level_select == null or campaign == null:
		return
	if main_menu != null:
		main_menu.visible = false
		main_menu.close_confirm()
	if almanac_panel != null and almanac_panel.is_open():
		almanac_panel.close_panel()
	level_select.open(campaign, ProfileManager.active())


## 选关界面顶栏上的按钮（返回 / 设置 / 图鉴 / 商店）。
## ⚠ 面板自己的 `closed` 信号**不接**（见 `_build_menu_ui()` 的说明）：
##   所有的"关闭"都收敛到这一个函数里，点关卡开打那条路不会误回主菜单。
func _on_level_select_action(action: StringName) -> void:
	match action:
		LevelSelectPanel.ACTION_BACK:
			_show_main_menu()
		LevelSelectPanel.ACTION_SETTINGS:
			if menu_settings != null:
				# 「跳过教程关」那一行的状态由档案决定（已跳过 / 已通关时不可改）
				menu_settings.set_tutorial_resolved(_tutorial_resolved())
				menu_settings.open(SettingsPanel.MODE_MENU)
		LevelSelectPanel.ACTION_ALMANAC:
			_open_almanac()
		LevelSelectPanel.ACTION_SHOP:
			if level_select != null:
				level_select.show_message(tr("ui.menu.coming_soon"))
		_:
			pass


## 教程关"已经解决"了吗（跳过或通关都算）—— 设置面板那一行的判据
func _tutorial_resolved() -> bool:
	var profile = ProfileManager.active()
	if profile == null:
		return false
	return profile.is_formal_adventure_unlocked()


## 玩家在选关界面点了一个关卡 -> 建进度并开打
func _on_level_select_level_play(level: Resource) -> void:
	var profile = ProfileManager.ensure_active()
	if profile == null or level == null:
		return
	if level_select != null:
		level_select.close_panel()
	_play_level_resource(profile, level)


## 从"一个关卡资源"开打（选关界面与教程询问的"跳过"都走这里）
func _play_level_resource(profile, level: Resource) -> void:
	if profile == null or level == null:
		return
	var run: Dictionary = profile.new_run(level.id, level.resource_path,
		GameSettings.global_difficulty)
	ProfileManager.save_active()
	_play_run(run)


## **打开教程关询问界面**（第 54 轮）：第一次点「开始冒险」时弹。
func _open_tutorial_prompt() -> void:
	if tutorial_prompt == null:
		return
	if main_menu != null:
		main_menu.close_confirm()
	tutorial_prompt.open()


## 玩家选了「玩教程关」-> 从教程关第一把开始
func _on_tutorial_play() -> void:
	var profile = ProfileManager.ensure_active()
	if profile == null:
		return
	if tutorial_prompt != null:
		tutorial_prompt.close_panel()
	var first: Resource = campaign.first() if campaign != null else null
	if first == null:
		_show_main_menu()
		return
	_play_level_resource(profile, first)


## 玩家选了「× / Esc」取消（第 55 轮）：先不开始新的冒险，回主菜单。
##
## 主菜单本来就藏在弹窗下面（打开询问界面时没有藏它），因此这里只需要
## 把弹窗收掉、顺带刷新一次文案（"开始冒险"的按钮文字不会变，但刷新是廉价的）。
func _on_tutorial_cancel() -> void:
	if tutorial_prompt != null:
		tutorial_prompt.close_panel()
	_refresh_menu()


## 玩家选了「跳过教程」（或之后在设置里打开「跳过教程关」）-> 同一个落点：
## 教程关全部标记为已通关 + 解锁正式冒险，然后从第一个正式关开始。
func _on_tutorial_skip() -> void:
	var profile = ProfileManager.ensure_active()
	if profile == null:
		return
	if tutorial_prompt != null:
		tutorial_prompt.close_panel()
	_apply_tutorial_skip(profile)
	var first_formal: Resource = campaign.first_non_tutorial() if campaign != null else null
	if first_formal == null:
		_show_main_menu()
		return
	_play_level_resource(profile, first_formal)


## **跳过教程关**（询问界面与设置开关的同一个落点）。
func _apply_tutorial_skip(profile) -> void:
	if campaign == null:
		return
	profile.apply_tutorial_skip(campaign.tutorial_ids())
	GameSettings.skip_tutorial = true
	ProfileManager.save_active()
	_refresh_menu()


## 按"该玩哪一关"的描述真正进关（必要时先建一条新进度）
func _play_target(profile, target: Dictionary) -> void:
	if target.is_empty():
		return
	var run: Dictionary = target["run"]
	if run.is_empty():
		var level: Resource = target["level"]
		if level == null:
			return
		run = profile.new_run(level.id, level.resource_path, target["difficulty"])
		ProfileManager.save_active()
	_play_run(run)


func _play_run(run: Dictionary) -> void:
	if run.is_empty():
		return
	_start_level(String(run.get("level_path", "")), StringName(String(run.get("difficulty", ""))),
		String(run.get("id", "")))


## **真正进关**：建战斗场景并把"这一关 / 这一局"注入进去。
##
## ⚠ 注入必须在 `add_child()` **之前**（`Battle._ready()` 里就会读它们）。
func _start_level(level_path: String, difficulty: StringName, run_id: String) -> void:
	_settle_battle()
	if level_path == "" or not ResourceLoader.exists(level_path):
		push_error("[main] 关卡文件不存在：%s" % level_path)
		_show_main_menu()
		return
	if main_menu != null:
		main_menu.visible = false
		# 进关前把"确认退出"弹窗收掉（第 40 轮）：它是个全屏 STOP 覆盖层，
		# 留着会挡住战斗界面的点击
		main_menu.close_confirm()
	if almanac_panel != null and almanac_panel.is_open():
		almanac_panel.close_panel()
	if profile_panel != null:
		profile_panel.close_panel()
	if menu_settings != null:
		menu_settings.close_panel()
	# 选关界面 / 教程询问界面（第 54 轮）：进关前一定收干净
	if level_select != null:
		level_select.close_panel()
	if tutorial_prompt != null:
		tutorial_prompt.close_panel()
	battle = BATTLE_SCENE.instantiate()
	battle.name = "Battle"
	battle.level_path = level_path
	battle.run_difficulty = difficulty
	battle.run_id = run_id
	battle.campaign = campaign
	# **玩家的名字**（第 42 轮）：开场那句"XX 的房子"要它（见地图类型）。
	# ⚠ 也必须在 `add_child()` 之前注入 —— `Battle._ready()` 里就会把它交给开场演出。
	var profile = ProfileManager.active()
	if profile != null:
		battle.player_name = profile.name
	battle.restart_requested.connect(_on_battle_restart_requested)
	battle.exit_to_menu_requested.connect(_on_battle_exit_to_menu)
	battle.settings_changed.connect(_on_battle_settings_changed)
	add_child(battle)
	# 战斗场景建好之后才能拿到它自己的屏幕 UI 层：把界面缩放应用上去
	GameSettings.apply_gui_scale(battle.screen_ui_layer)


## 把上一场战斗**退休并释放**（先 `remove_child` 再 `queue_free`，见文件头）
func _settle_battle() -> void:
	if battle == null or not is_instance_valid(battle):
		battle = null
		return
	battle.set_process(false)
	battle.set_physics_process(false)
	battle.set_process_input(false)
	battle.set_process_unhandled_input(false)
	battle.set_process_unhandled_key_input(false)
	if battle is CanvasItem:
		(battle as CanvasItem).visible = false
	remove_child(battle)
	battle.queue_free()
	battle = null


# ---------------------------------------------------------------------------
# 战斗场景发来的消息
# ---------------------------------------------------------------------------

## **重玩本关**（第 32 轮的做法：换掉战斗场景，不碰 SceneTree 的当前场景）
func _on_battle_restart_requested() -> void:
	if _restart_pending:
		return
	_restart_pending = true
	_restart_battle.call_deferred()


func _restart_battle() -> void:
	_restart_pending = false
	if battle == null or not is_instance_valid(battle):
		return
	var level_path: String = battle.level_path
	var difficulty: StringName = battle.run_difficulty
	var run_id: String = battle.run_id
	_start_level(level_path, difficulty, run_id)
	print("[main] 重玩本关：已换上一个新的战斗场景")


## **离开这一局**（`advance = true` 表示去下一关）
func _on_battle_exit_to_menu(advance: bool) -> void:
	var finished_level_id := &""
	if battle != null and is_instance_valid(battle) and battle.level != null:
		finished_level_id = battle.level.id
	if not advance or campaign == null or finished_level_id == &"":
		_show_main_menu()
		return
	var next: Resource = campaign.next_of_id(finished_level_id)
	if next == null:
		_show_main_menu()
		return
	var profile = ProfileManager.ensure_active()
	if profile == null:
		_show_main_menu()
		return
	var run: Dictionary = profile.new_run(next.id, next.resource_path, GameSettings.global_difficulty)
	ProfileManager.save_active()
	_show_main_menu()          # 先把菜单/上一局收拾干净（它会释放旧战斗场景）
	_play_run(run)


## 战斗里改了设置 -> 落盘（应用那半边由战斗自己做了）
func _on_battle_settings_changed(_field: StringName) -> void:
	_save_settings()


## 主菜单里的设置面板改了设置
func _on_menu_settings_changed(field: StringName) -> void:
	match field:
		SettingsPanel.FIELD_GUI_SCALE:
			GameSettings.apply_gui_scale(menu_layer)
			if menu_settings != null:
				menu_settings.rebuild_for_scale()
			if profile_panel != null:
				profile_panel.rebuild_for_scale()
			if almanac_panel != null:
				almanac_panel.rebuild_for_scale()
		SettingsPanel.FIELD_LANGUAGE:
			_refresh_after_language_change()
		SettingsPanel.FIELD_WORLD_ZOOM:
			GameSettings.apply_world_zoom(get_viewport())
			# ⚠ 第 40 轮：窗口尺寸是异步落定的，下一帧再按真实尺寸修正一次画布
			GameSettings.apply_world_zoom_next_frame(get_viewport())
		SettingsPanel.FIELD_WINDOW_RESOLUTION:
			GameSettings.apply_window_resolution()
			# 换分辨率会改变窗口尺寸 -> "强制 1~6 倍"的基准画布要跟着重算
			GameSettings.apply_world_zoom(get_viewport())
			GameSettings.apply_world_zoom_next_frame(get_viewport())
		SettingsPanel.FIELD_WINDOW_MODE:
			# 切换窗口模式会改变窗口尺寸 -> "强制 1~6 倍"的基准画布要跟着重算
			# （`apply_window_mode()` 内部已含窗口分辨率的应用 / 复原）
			GameSettings.apply_window_mode()
			GameSettings.apply_world_zoom(get_viewport())
			GameSettings.apply_world_zoom_next_frame(get_viewport())
		SettingsPanel.FIELD_RESET:
			# **恢复默认**（第 40 轮）：面板已经把值改回缺省了，这里负责"重新应用一切 + 重建界面"
			# （恢复默认可能同时改了界面缩放 / 画面倍数 / 窗口模式 / 语言）
			GameSettings.apply_all(menu_layer, get_viewport())
			_refresh_after_reset()
		SettingsPanel.FIELD_SKIP_TUTORIAL:
			# 第 54 轮：玩家在设置里点「跳过教程关」并二次确认 -> 立刻生效。
			# ⚠ **关掉它不做任何事**：跳过是单向门（教程关已标记为已通关，
			#   没有"反跳过"）。第 55 轮起生效后那一行**整行消失**
			#   （`set_tutorial_resolved(true)` 触发行树重建）。
			if GameSettings.skip_tutorial:
				var profile = ProfileManager.active()
				if profile != null and not profile.is_formal_adventure_unlocked():
					_apply_tutorial_skip(profile)
					if menu_settings != null:
						menu_settings.set_tutorial_resolved(true)
		_:
			pass
	_save_settings()
	_refresh_menu()


## **恢复默认之后重建界面**（第 40 轮）。
##
## 与"换语言"同一套做法（延迟一帧重建，避免在信号回调里 `queue_free()` 掉自己那一棵树）。
func _refresh_after_reset() -> void:
	_refresh_menu()
	if menu_settings != null:
		menu_settings.rebuild_for_scale.call_deferred()
	if profile_panel != null:
		profile_panel.rebuild_for_scale.call_deferred()
	if almanac_panel != null:
		almanac_panel.rebuild_for_scale.call_deferred()
	if level_select != null:
		level_select.rebuild_for_scale.call_deferred()
	if tutorial_prompt != null:
		tutorial_prompt.rebuild_for_scale.call_deferred()


func _on_menu_settings_action(action: StringName) -> void:
	if action == SettingsPanel.ACTION_CLOSE and menu_settings != null:
		menu_settings.close_panel()
		_refresh_menu()


## **切换语言的唯一入口在主菜单这一侧的接线**（第 39 轮）。
##
## 业主的要求：主菜单右上角的 `中/En` 按钮与设置面板里的语言下拉要指向**同一个**入口。
## 那个入口是 `GameSettings.toggle_language()` / `set_language()`（见 `core/game_settings.gd`）；
## 这里只负责"换完之后把界面重画一遍"。
func _toggle_language() -> void:
	GameSettings.toggle_language()
	_refresh_after_language_change()
	_save_settings()


## **换语言之后重画界面**（两个入口共用）。
##
## 为什么必须重画：面板与菜单的字都是 `tr()` 在**建控件时**取的，
## 不重建的话屏幕上还留着旧语言（手绘的那些每帧 `tr()`，会自动跟上）。
## ⚠ 设置面板的重建**延迟一帧**：本函数会在"下拉框的 `item_selected` 回调"里被调到，
##   当场 `queue_free()` 掉那一棵控件树（里面正有那个下拉框）是危险动作。
func _refresh_after_language_change() -> void:
	_refresh_menu()
	if menu_settings != null:
		menu_settings.rebuild_for_scale.call_deferred()
	if profile_panel != null:
		profile_panel.rebuild_for_scale.call_deferred()
	if almanac_panel != null:
		almanac_panel.rebuild_for_scale.call_deferred()
	if level_select != null:
		level_select.rebuild_for_scale.call_deferred()
	if tutorial_prompt != null:
		tutorial_prompt.rebuild_for_scale.call_deferred()


## 档案面板换了当前档案 -> 重新读设置并应用到界面
func _on_profile_changed() -> void:
	_load_settings_from_profile()
	GameSettings.apply_all(menu_layer, get_viewport())
	if menu_settings != null:
		menu_settings.rebuild_for_scale()
	_refresh_menu()


func _on_profile_panel_action(action: StringName) -> void:
	match action:
		ProfilePanel.ACTION_CLOSE:
			if profile_panel != null:
				profile_panel.close_panel()
			_refresh_menu()
		ProfilePanel.ACTION_USE_PROFILE:
			# 第 59 轮：**取用这个档案**（双击档案行 / 按回车）——
			# 档案本身已经被档案面板切好了，这里只负责**关闭面板**。
			if profile_panel != null:
				profile_panel.close_panel()
			_refresh_menu()
		ProfilePanel.ACTION_CONTINUE:
			var run: Dictionary = profile_panel.selected_run() if profile_panel != null else {}
			if run.is_empty():
				return
			if profile_panel != null:
				profile_panel.close_panel()
			_play_run(run)
		_:
			pass


## 调试读数（自测与排查用）
func describe() -> String:
	var battle_text := "none"
	if battle != null and is_instance_valid(battle):
		battle_text = battle.level_path
	return "main: battle=%s campaign=%s menu=%s profiles=%s" % [
		battle_text, str(campaign != null), str(main_menu != null and main_menu.visible),
		ProfileManager.describe()]
