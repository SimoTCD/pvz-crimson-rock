extends RefCounted

## **玩家的"手"**（第 34 轮新增）。
##
## ── 业主第 34 轮确立的设计原则（原文）────────────────────────
##   *"选择叶绿素的逻辑，和选择植物卡、铲子是相同的。建议现在就确立以下这些设计原则：
##   叶绿素、植物卡（普通或奇兵）、铲子都是被玩家的「手」所选择的，这些东西共用相同的
##   逻辑。同时只会有一个东西能被玩家的「手」所选择。玩家总是可以通过点击一个不合法
##   区域或点鼠标右键来取消选择。暂停游戏不会取消玩家的选择。"*
##
## ── 因此本类是"手"这个概念的**唯一**状态 ────────────────────
##   第 19~33 轮，"手里拿着什么"散在三处：卡槽的 `_selected_index`、
##   战斗层的 `shovel_selected`，以及它们之间靠两个回调互相通知的"互斥"。
##   每加一种工具（这一轮加的是叶绿素）就要在每一处再补一条反向通知 ——
##   三处两两互斥是 6 条规则，四处就是 12 条。
##
##   现在收成一个对象：**手只有一个字段**，因此"同时只会有一个东西被选中"
##   在结构上不可能被违反（不需要任何"记得去取消另一个"的代码）。
##   卡槽、铲子按钮、叶绿素图标都只是**视图**：它们把点击交给 `select_*()`，
##   并在 `changed` 信号之后重画自己。
##
## ── "再选一次 = 取消" 也住在这里 ────────────────────────────
##   业主第 19 轮（卡）与第 32 轮（铲子）都要求"再点一次同一个东西就取消"，
##   第 34 轮又要求叶绿素"和选择植物卡、铲子是相同的逻辑"。
##   因此这条规则写在本类里**一次**，三个工具自动一致。
##
## ── 什么不做 ────────────────────────────────────────────────
##   不认识"这一格能不能种"（那是 `gameplay/battle/planting.gd` 的规则层）、
##   不认识任何控件、也不管暂停（业主："暂停游戏不会取消玩家的选择"——
##   本类根本没有任何"暂停"的概念，因此那句话天然成立）。
##
## 实现约定：不使用 class_name，一律通过
##   const Hand = preload("res://gameplay/battle/hand.gd")
## 引用。

## 手里拿着什么（业主的四种情形：什么都没有 / 植物卡 / 铲子 / 叶绿素）
const KIND_NONE := &"none"
const KIND_CARD := &"card"
const KIND_SHOVEL := &"shovel"
const KIND_PLANT_FOOD := &"plant_food"

## 全部已知取值（校验 / 调试用）
const ALL_KINDS: Array[StringName] = [KIND_NONE, KIND_CARD, KIND_SHOVEL, KIND_PLANT_FOOD]

## 手里的东西变了（选中、换一个、取消都会发）。
##
## ⚠ 视图**不应该**自己判断"该不该点亮"：统一在收到本信号之后
##   重问一次 `is_card()` / `card_slot` / `is_shovel()` / `is_plant_food()`。
##   于是"卡槽亮了而铲子还亮着"这种状态在结构上不可能存在。
signal changed()

## 当前拿着什么（`KIND_*`）
var kind: StringName = KIND_NONE
## 拿着植物卡时，是**哪一张**（全局卡槽序号，见 `ui/seed_pack.gd` 的 `slot_base`）；
## 拿别的（或空手）时恒为 -1
var card_slot: int = -1


# ---------------------------------------------------------------------------
# 选择
# ---------------------------------------------------------------------------
##
## 三个 `select_*()` 的返回值语义统一：**true = 现在手里有这个工具，
## false = 现在空手**（因为"再选一次"会取消）。
## 调用方（`gameplay/battle/battle.gd`）据此决定要不要提示玩家。

## 选择某一张植物卡。`slot` 是**全局卡槽序号**。
func select_card(slot: int) -> bool:
	if kind == KIND_CARD and card_slot == slot:
		return clear()
	_apply(KIND_CARD, slot)
	return true


## 选择铲子
func select_shovel() -> bool:
	if kind == KIND_SHOVEL:
		return clear()
	_apply(KIND_SHOVEL, -1)
	return true


## 选择叶绿素
func select_plant_food() -> bool:
	if kind == KIND_PLANT_FOOD:
		return clear()
	_apply(KIND_PLANT_FOOD, -1)
	return true


## **放下手里的一切**（"点击一个不合法区域或点鼠标右键"走这里）。
## 返回 false（= 现在空手），于是调用方可以把它当成 `select_*()` 的统一返回值用。
func clear() -> bool:
	if kind == KIND_NONE:
		return false
	_apply(KIND_NONE, -1)
	return false


## 唯一的写入点（"同时只有一个"这条规则因此只有一处实现）。
##
## ⚠ 名字**不能**叫 `_set()`：那是 `Object` 的虚函数（`_set(property, value) -> bool`），
##   重名会被引擎报"签名与父类不符"（第 34 轮实测）。
func _apply(new_kind: StringName, slot: int) -> void:
	if kind == new_kind and card_slot == slot:
		return
	kind = new_kind if ALL_KINDS.has(new_kind) else KIND_NONE
	card_slot = slot if kind == KIND_CARD else -1
	changed.emit()


# ---------------------------------------------------------------------------
# 查询（视图只读这些）
# ---------------------------------------------------------------------------

func has_selection() -> bool:
	return kind != KIND_NONE


func is_card() -> bool:
	return kind == KIND_CARD


func is_shovel() -> bool:
	return kind == KIND_SHOVEL


func is_plant_food() -> bool:
	return kind == KIND_PLANT_FOOD


## 这个卡槽是当前选中的那一张吗（卡槽绘制选中边框用；`slot` 是全局卡槽序号）
func is_selected_card(slot: int) -> bool:
	return kind == KIND_CARD and card_slot == slot


## 调试显示用
func describe() -> String:
	match kind:
		KIND_CARD:
			return "hand=card#%d" % card_slot
		KIND_SHOVEL:
			return "hand=shovel"
		KIND_PLANT_FOOD:
			return "hand=plant_food"
	return "hand=empty"
