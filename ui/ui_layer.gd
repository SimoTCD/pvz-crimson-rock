extends CanvasLayer

## 世界 UI 层：贴着"庭院"摆放的界面元素（植物卡槽、格子浮层等）。
##
## 坐标 = **世界（庭院）坐标**，与玩法对象一致。
## 因此本层必须跟随 Camera2D：Battle 每次重新布局后调用
## set_world_transform(get_canvas_transform())，本层即可自动对上世界。
##
## 注意：不使用 follow_viewport_enabled。
## 实测该属性会让 CanvasLayer 继承摄像机变换，导致 UI 位置错乱；
## 显式设置 transform 的行为是确定的。

var zoom: float = 1.0


func _init() -> void:
	layer = 100
	follow_viewport_enabled = false


## 由 Battle 在缩放或摄像机位置变化后调用。
func set_world_transform(world_to_viewport: Transform2D) -> void:
	transform = world_to_viewport


func set_zoom(value: float) -> void:
	zoom = maxf(0.01, value)