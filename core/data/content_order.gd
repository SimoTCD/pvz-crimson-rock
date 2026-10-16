extends Resource

## **内容的显示顺序**（第 44 轮新增；业主问"顺序是在哪里被定义的"的答案就是这里）。
##
## ── 业主第 44 轮的规格（原文）────────────────────────────────
##   *"我想知道可供选择的植物和出怪预览中的僵尸被显示的顺序是在哪里被定义的
##   （例如，我应该怎么调整三线射手，让它是在星星果的前面而不是后面；注意这只是个
##   举例说明，我的需求不是让你把三线射手移动到星星果前面）。这个顺序应当也决定着
##   未来图鉴中植物和僵尸被展示的顺序。"*
##
## ── 因此顺序**只有这一处**，而且它是**数据**（`data/content_order.tres`）──
##   两份**有序 id 名单**（`plant_order` / `zombie_order`）。谁读它：
##     1. `core/content_registry.gd` —— 把 `data/plants`、`data/zombies` 扫出来的
##        在册内容按这两份名单重排，于是"注册表的顺序" = "这里写的顺序"；
##     2. 选卡界面的植物卡网格（`ui/seed_select_panel.gd`）与出怪预览
##        （`LevelData.resolved_zombie_roster()` 过滤后按注册表顺序排）；
##     3. **将来的图鉴**（业主明确要求用同一套顺序）。
##
##   ⚠ 于是"把三线射手挪到星星果前面"这件事**只改这一个文件的一行**：
##     把 `&"threepeater"` 那一行往上挪（`Array[StringName]` 的顺序就是显示顺序）。
##     不需要动任何 `.tres` 数据（植物的 `id` 与 `name_key` 都不用改），
##     也不需要动任何代码。
##
## ── 没登记在名单里的内容怎么办（**不会消失**）────────────────
##   追加到末尾，按 id 字典序排。于是"新加一株植物、忘了登记顺序"只会让它排在最后，
##   而不是静默地从界面上消失 —— `-- --verify` 会为这种情况报一条**警告**。
##
## ── 为什么不做成"按文件名 / 按 id 排序"自动顺序 ───────────────
##   那样"把三线射手提到星星果前面"就只能靠**改名字**，而名字是数据身份
##   （第 2.1 节：`id` 一改，存档里的选卡记录、融合配方、关卡禁用名单全都跟着失效）。
##   显式写一份顺序表是唯一"改顺序只改顺序"的做法。

## 植物卡网格 / 图鉴里植物的显示顺序（元素是 `PlantData.id`）
@export var plant_order: Array[StringName] = []
## 出怪预览 / 图鉴里僵尸的显示顺序（元素是 `ZombieData.id`）
@export var zombie_order: Array[StringName] = []
## 设计备注（检查器里可见）
@export_multiline var design_note: String = ""


## 显示顺序表是从哪个文件读的（**唯一**出处：`core/content_registry.gd` 用它）。
## 写在这里而不是注册表里，是为了让"顺序表在哪"这件事与"顺序是什么"挨着。
const DEFAULT_PATH := "res://data/content_order.tres"

## 进程内缓存（这份数据在运行期不会变）
static var _cached: Resource = null


## **读顺序表**（读不到时返回一份空表 —— 那时注册表会退化成"按文件名字典序"，
## 屏幕上不会缺东西，只是顺序不是设计者想要的那个）。
static func load_order() -> Resource:
	if _cached != null and is_instance_valid(_cached):
		return _cached
	if ResourceLoader.exists(DEFAULT_PATH):
		_cached = load(DEFAULT_PATH)
	return _cached


## 植物顺序（`Array[StringName]`；没有顺序表时为空）
##
## ⚠ 函数名**不能**叫 `plant_order()`：那会与上面的 `@export var plant_order` 撞名
##   （GDScript 里"成员变量与函数同名"是**解析错误**，而且它会让整条依赖链上的
##   场景加载不出来 —— 这是本轮真的踩到过的一次）。
static func plant_ids_in_order() -> Array:
	var order := load_order()
	return order.plant_order if order != null else []


## 僵尸顺序（理由同 `plant_ids_in_order()`）
static func zombie_ids_in_order() -> Array:
	var order := load_order()
	return order.zombie_order if order != null else []
