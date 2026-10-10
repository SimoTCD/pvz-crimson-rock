extends RefCounted

## **一次命中要给玩家看的东西**（第 20 轮新增）。
##
## ── 为什么要有这一层 ────────────────────────────────────────
##   "生物受到了什么"与"屏幕上要跳什么字"现在是**两个不同的量**：
##
##   | 量 | 含义 | 用途 |
##   |---|---|---|
##   | **扣掉的生命值** | 这只生物的实际耐久减了多少（受超杀夹紧、受防具分担影响） | 血量、胜败、数值平衡 |
##   | **这一击的伤害**（本类） | 经过各种加减算之后**造成了多少伤害** | **只用于显示** |
##
##   业主第 20 轮明确要求屏幕按后者显示：*"在经过各种加减算等调整后（例如抗性和易伤的作用）
##   实际造成了多少伤害，就应该显示多少伤害，不管该伤害是否溢出、是打在了本体上还是防具上、
##   是否摧毁了防具。例如一个路障僵尸被一个土豆地雷击杀时，显示的伤害应该是「-1800」
##   而不是「-500」。"*
##
##   因此第 18~19 轮那套"按承伤前后总耐久之差显示"被**废掉**（那个数仍然用于血量记账）。
##
## ── 两种报告 ────────────────────────────────────────────────
##   `KIND_DAMAGE`：跳一个伤害数字（前面带负号，见 `gameplay/battle_ui.gd`）。
##   `KIND_IMMUNE`：目标**免疫**该伤害类型时，跳一个"免疫"提示（**不带负号**，
##                  文字由语言决定，见 `text_key`）。
##
## ⚠ 与 `invulnerable`（无敌）的区别：
##   无敌是"伤害被直接丢弃"，**不产生任何报告**（业主第 19 轮已确认那条路径没有意义）；
##   而"免疫某伤害类型"是**数据上的抗性**，业主第 20 轮要求给它一个可见提示。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 普通伤害
const KIND_DAMAGE := &"damage"
## 被免疫（伤害类型层面的免疫，见 `core/data/entity_data.gd` 的 `immunities`）
const KIND_IMMUNE := &"immune"

## 免疫提示的**国际化键**。⚠ 不要在代码里硬编码"免疫"这两个字：
## 业主："（由语言来控制，不要硬编码）"。
const IMMUNE_TEXT_KEY := "ui.combat.immune"


## 造一个"伤害"报告。`amount` 是**这一击造成的伤害**（不是扣掉的生命值）。
static func damage(amount: int, damage_type: StringName) -> Dictionary:
	return {
		"kind": KIND_DAMAGE,
		"amount": amount,
		"damage_type": damage_type,
	}


## 造一个"免疫"报告。
##
## `amount` 仍然带着"本来会造成多少"，但显示层**不会**用它 ——
## 保留它是为了让调试读数与将来的统计（"被挡掉了多少伤害"）有据可查。
static func immune(amount: int, damage_type: StringName) -> Dictionary:
	return {
		"kind": KIND_IMMUNE,
		"amount": amount,
		"damage_type": damage_type,
	}


static func is_immune(report: Dictionary) -> bool:
	return report.get("kind", KIND_DAMAGE) == KIND_IMMUNE


## 调试显示用
static func describe(report: Dictionary) -> String:
	if is_immune(report):
		return "immune(blocked %d %s)" % [
			int(report.get("amount", 0)), str(report.get("damage_type", &""))]
	return "%d %s" % [int(report.get("amount", 0)), str(report.get("damage_type", &""))]
