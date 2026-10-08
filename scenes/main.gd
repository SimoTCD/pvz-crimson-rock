extends Node2D

## 游戏入口。
##
## 当前阶段只是直接加载战斗场景；后续会在这里接入标题界面 / 关卡选择。
## 之所以单独留一层入口，是为了让后续加菜单时不必改动战斗场景本身。
##
## 实现约定：不使用 class_name，一律通过 preload 引用其他脚本。

const BATTLE_SCENE = preload("res://gameplay/battle/battle.tscn")

var battle: Node2D = null


func _ready() -> void:
	_setup_display()
	battle = BATTLE_SCENE.instantiate()
	battle.name = "Battle"
	add_child(battle)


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
