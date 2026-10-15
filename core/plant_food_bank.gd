extends RefCounted

## **叶绿素（plant food）资源**（第 34 轮新增）。
##
## ── 它是"第二种资源"，与阳光同构 ────────────────────────────
##   业主第 34 轮给了叶绿素两个用途：
##     1. **作为种植奇兵植物时需要消耗的资源**；
##     2. **将其喂给场上的一个植物**，让它产生一次性的效果。
##
##   因此叶绿素不再是"一个只增不减的调试计数器"，而是一份真正的资源。
##   本文件就是它**唯一的记账处**：与 `core/sun_energy.gd` 一样，
##   只有 `gain()` / `spend()` 两个改动入口，谁都不能直接改 `count`。
##
## ── 第 29~33 轮的旧样子（为什么必须搬出来）────────────────────
##   那时计数住在 `gameplay/battle/wave_director.gd` 的 `plant_food` 字段里
##   （因为唯一的来源是"携带叶绿素的僵尸死亡"，而那个事件只有波次管理器知道）。
##   第 34 轮多了两个**消耗方**（种植奇兵植物、喂植物），而那两个都不该认识波次管理器：
##     · `gameplay/battle/planting.gd` 是**与 UI / 波次无关的规则层**；
##     · 喂食的入口在战斗层。
##   于是把计数抽成一个独立对象，由 Battle 建好之后**注入**给两边：
##   波次管理器只负责"加"，种植与喂食只负责"减"，谁都不持有第二份数字。
##
## ── 与阳光的一处有意的不对称 ────────────────────────────────
##   阳光有"进度条 + 自然增长"，叶绿素**只有数量**（它没有自然增长，
##   全部来自携带它的僵尸）。因此这里没有 progress / rate，只有 `count`。
##
## 实现约定：不使用 class_name，一律通过
##   const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## 引用。

## 数量变化时发出（参数：当前总数）。
##
## ⚠ 它是 HUD 的**唯一**数据来源：界面不自己记账，也不去问波次管理器，
##   因此"僵尸掉了一个但屏幕上没变"这种不同步在结构上不可能发生。
signal changed(total: int)

## 开局数量（业主没指定，沿用第 29~33 轮的事实：开局 0 个）
const DEFAULT_COUNT := 0

## **叶绿素的颜色**（黄绿色）。单一来源：
##   · 奇兵植物卡的底色（`core/plant_types.gd` 的 `CARD_COLORS`）；
##   · 屏幕上的数量文字（`ui/plant_food_hud.gd`）；
##   · 空中的"喂食"提示（`ui/seed_pack.gd` 的消耗圆）。
const COLOR := Color(0.62, 1.0, 0.20)

## 当前数量（**只能通过下面三个函数改动**，见文件头）
var count: int = DEFAULT_COUNT

## **"没有叶绿素"的提示文案**的国际化键（第 41 轮）。
##
## 业主：*"如果玩家当前的 plant food 数量 <= 0，那么玩家的「手」应当根本不能选中
## （拿起）plant food，当玩家尝试点击 plant food 时，无法选中 plant food，
## 并提示玩家没有叶绿素。"*
##
## ⚠ 放在这里而不是 `ui/plant_food_hud.gd`：判断"能不能拿起"的是战斗层，
##   显示提示的是 HUD，两边必须用**同一个键**（少一处写错的机会）。
const EMPTY_TEXT_KEY := "ui.hud.plant_food.empty"


## 按关卡 / 存档给的初值配置（缺省 0）。
func configure(initial: int = DEFAULT_COUNT) -> void:
	count = maxi(0, initial)
	changed.emit(count)


## 增加叶绿素（携带者死亡、调试开关、将来的奖励）。
## 返回增加后的总数（便于调用方写断言与打印）。
func gain(amount: int) -> int:
	if amount > 0:
		count += amount
		changed.emit(count)
	return count


## 买得起吗
func can_afford(amount: int) -> bool:
	return count >= amount


## 花费叶绿素。余额不足时**不扣**并返回 false（与 `SunEnergy.spend()` 同一套语义）。
##
## ⚠ 为什么要有返回值而不是"直接扣"：种植与喂食两条路都必须在**扣之前**
##   确认其它条件，否则会出现"叶绿素被扣了、植物却没种下"。
##   把"够不够"与"扣不扣"分成两步，调用方就能先做完全部校验再扣。
func spend(amount: int) -> bool:
	if amount <= 0:
		return true
	if not can_afford(amount):
		return false
	count -= amount
	changed.emit(count)
	return true


## 调试 / 存档用：直接设定数量（**正式玩法里没有任何调用方**）。
func set_count(value: int) -> void:
	var clamped := maxi(0, value)
	if clamped == count:
		return
	count = clamped
	changed.emit(count)


## 调试读数
func describe() -> String:
	return "plant_food=%d" % count
