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
	battle = BATTLE_SCENE.instantiate()
	battle.name = "Battle"
	add_child(battle)
