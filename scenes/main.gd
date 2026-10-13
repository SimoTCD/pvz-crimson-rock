extends Node2D

## 游戏入口。
##
## 当前阶段只是直接加载战斗场景；后续会在这里接入标题界面 / 关卡选择。
## 之所以单独留一层入口，是为了让后续加菜单时不必改动战斗场景本身。
##
## 实现约定：不使用 class_name，一律通过 preload 引用其他脚本。

const BATTLE_SCENE = preload("res://gameplay/battle/battle.tscn")
const Fonts = preload("res://core/fonts.gd")
## 数据自检入口（第 21 轮）：`-- --verify` 时只检查数据然后退出，不进战斗
const VerifyData = preload("res://tools/verify_data.gd")
## 玩家设置（第 31 轮）：全局难度等。命令行 `-- --difficulty <记号>` 可以覆盖它。
const GameSettings = preload("res://core/game_settings.gd")

var battle: Node2D = null


func _ready() -> void:
	# ⚠ 自检必须放在最前面：它要能在一个"数据坏了"的工程里跑起来
	#   —— 所以不能先 instantiate 战斗场景（那会因数据问题直接崩或刷一屏错误）。
	#   检查完立刻退出，不显示任何东西。
	if VerifyData.is_requested():
		var problems := VerifyData.run()
		get_tree().quit(1 if problems > 0 else 0)
		return
	# 玩家设置要在载入关卡**之前**读：难度必须"进关之前定下来"（第 31 轮）
	GameSettings.apply_command_line()
	_setup_locale()
	_setup_fonts()
	_setup_display()
	battle = BATTLE_SCENE.instantiate()
	battle.name = "Battle"
	add_child(battle)
	_setup_auto_quit()


## **临时调试**（G4 阶段连同其它调试入口一起清理）：
## `-- --quit-after-cs <厘秒>` 让游戏跑够这么多**物理步**之后自己退出
## （1 物理步 = 1 厘秒，见 4.8）。
##
## ── 为什么需要它 ────────────────────────────────────────────
##   波次系统是**按时间推进**的（第 29 轮），而"一局游戏"在实机里没有终点
##   （失败流程属于 E4）。想在命令行里观察"一整关的波次序列"就必须有个
##   能自己停下来的开关 —— 否则只能靠外部超时杀进程，那样读数会被截断。
##
##   ⚠ 用**物理帧计数**而不是墙钟计时：无头下的物理步比实时慢不少
##     （实测约 0.75 倍速），按墙钟算会白等好几倍的时间。
##   ⚠ 它**只**在显式传参时生效；不传时游戏行为一个字节都不变。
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


## 物理步计数：到点就退出（只有 `--quit-after-cs` 生效时才有事可做）
func _physics_process(_delta: float) -> void:
	if _auto_quit_left_cs < 0:
		return
	_auto_quit_left_cs -= 1
	if _auto_quit_left_cs <= 0:
		print("[debug] auto quit now")
		get_tree().quit(0)


## 语言设置。
##
## 11.1 已确认：首批语言只有**简体中文**。工程的 fallback 语言是 en，而我们没有 en 资源，
## 所以这里先把语言固定为 zh_CN —— 否则在英文系统上 `tr()` 会直接返回键名。
## 将来有设置界面时，这里改为读取玩家设置（14.4 第 31 项只影响键的命名，不影响本函数）。
func _setup_locale() -> void:
	TranslationServer.set_locale("zh_CN")


## 全局字体（第 15 轮）。
##
## 第 15 轮起所有文字共用一个**可随语言变化的字体家族链**（简体中文下：
## Roboto Slab → Roboto → HarmonyOS Sans SC → …），详见 core/fonts.gd 与文档 11.6。
## 这里按当前语言建一次并设为默认主题字体；`project.godot` 里的 `gui/theme/custom_font`
## 只是保证"启动瞬间就已经是对的"。
func _setup_fonts() -> void:
	Fonts.setup(TranslationServer.get_locale())


## 显示设置：把根窗口的缩放方式从 VIEWPORT 改成 CANVAS_ITEMS。
##
## ── 为什么必须改（Godot 4.7 实测）─────────────────────────────
## project.godot 里是 window/stretch/mode="viewport"。该模式会把**整幅画面**
## 先渲染进 448x242 的虚拟画布，再整数倍放大到窗口。于是字号 9 的文字是按 9 像素
## 栅格化的，放大 4 倍之后必然发虚 —— 屏幕上看到的只是"小字的放大产物"。
##
## 实测（1920x1080 下 4 倍放大，抓真实窗口截图后逐像素比对）：
##   该模式下最终画面与"448x242 画布 ×4 最近邻放大"**完全相同**
##   （0 / 318240 个像素含更细的细节），可见虚拟画布内的细节上限就是 448x242。
##   因此在该模式下，无论怎么调字号/字体过滤，文字都不可能变清晰。
##
## ── 改成 CANVAS_ITEMS 之后 ──────────────────────────────────
##   - 逻辑画布仍是 448x242（content_scale_size 不变，get_visible_rect() 仍返回
##     448x242），整数倍缩放（scale_mode=integer）与 expand 行为都不变；
##   - 但渲染缓冲变成真正的窗口像素尺寸（例如 1792x968），画布以整数倍变换绘制；
##   - 于是字号 8 的文字会以 8 x 4 = 32 像素栅格化，并 1:1 落到屏幕上 —— 清晰。
##   - UI 坐标、世界坐标、鼠标事件坐标实测都不变（见 design doc 16.4）。
##
## ── 代价（重要）──────────────────────────────────────────────
##   虚拟画布不再充当"整帧缓冲"，所以**美术资源要在屏幕上保持像素完美，
##   绘制位置就必须落在整数虚拟像素上**（世界坐标取整后再画）。
##   当前所有绘制（debug_paint / grid_manager）本来就是整数坐标，不受影响。
##
## 注意：本函数只改运行时的缩放方式，不动 project.godot 的显示配置
## （基准分辨率、整数缩放、expand 全部保持原样）。
func _setup_display() -> void:
	var window := get_window()
	if window == null:
		return
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
