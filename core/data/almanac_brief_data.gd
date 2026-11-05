extends Resource

## **图鉴「简介」页的展示内容**（第 70 轮新需求 2 / 3）。
##
## ── 为什么要有这个基类 ────────────────────────────────────────
##   图鉴条目有三族数据类，它们的继承关系是**分开的**：
##     * 植物 / 僵尸 / 防具 / 子弹 → `core/data/entity_data.gd`
##     * 场景 / 增益              → `core/data/almanac_entry.gd`
##   但第 70 轮新需求（属性条目 + 特性）**三类都要有**
##   （业主：*"不论植物、僵尸、场景……"*），所以字段的**唯一定义处**放在这里，
##   两个类都继承它 —— 避免"同一份字段写两遍、改一处漏一处"。
##
## ── `almanac_brief`：属性条目（一个字典）──────────────────────
##   **键 = 这一行的标题写法；值 = 这一行的内容写法。**
##   写一条属性只要**一行**，**不需要 ext_resource / sub_resource**
##   （第 69 轮那套写法要动三个地方，是业主抱怨的根源）。
##
##   ```ini
##   almanac_brief = {
##   "health": "",                                              # 标题自动、内容自动取实际值
##   "key:ui.almanac.brief.my_cool": "ui.almanac.brief.my_cool", # 自定义标题 + 自定义内容
##   "fake_attack_interval": "ui.almanac.attr.fake_pace",         # 假属性：内容里的 %s 取实际值
##   }
##   ```
##   ⚠ 键的三种写法、值的三种写法的完整说明见 `core/almanac.gd` 的同名章节。
##   ⚠ 字典**保持插入顺序**（Godot 4 的 Dictionary 按插入顺序遍历）⇒ 显示顺序 = 书写顺序。
##
## ── `almanac_features`：特性（0..N 条）───────────────────────
##   每条一个**翻译键**；永远排在属性条目的**后面**
##   （业主：*"在假属性之后需要显示一个新的项目：特性"*）。
##   特性**只是写给玩家看的一句话**，不承担任何玩法功能。
##   没有显式声明 ⇒ 没有任何特性。

## 图鉴「简介」页的**属性条目**（第 70 轮新写法：一个字典，见上面的说明）。
@export var almanac_brief: Dictionary = {}

## 图鉴「简介」页的**特性**（第 70 轮新需求；0..N 条，每条一个翻译键）。
@export var almanac_features: Array[String] = []


## **属性条目**（给 `core/almanac.gd` 用；键 = 标题写法，值 = 内容写法）。
func almanac_brief_map() -> Dictionary:
	return almanac_brief


## **特性清单**（给 `core/almanac.gd` 用；每条一个翻译键）。
func almanac_feature_list() -> Array:
	return almanac_features
