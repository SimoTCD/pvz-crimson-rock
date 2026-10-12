extends RefCounted

## **"从任意节点找到战斗场景里的管理器"** 的唯一实现（第 16 轮新增）。
##
## ── 为什么需要它 ────────────────────────────────────────────
##   战斗场景的层次是 `main.tscn` 的根 `Main` -> 子节点 `Battle`（`gameplay/battle/battle.gd`），
##   而 `planting` / `sun_energy` / `zombie_manager` 这些都在 `Battle` 上。
##   需要它们的代码分布在两处，而且都是"离得很远"的节点：
##     - `gameplay/entities/plant.gd` 的行为模块（豌豆射手要发射子弹、
##       冰冻生菜要冻结僵尸）；
##     - `gameplay/debug_zombie_spawner.gd`（攻击演示要直接种植物）。
##   把引用一层层传下去会让 `planting` 凭空多出两个与它无关的依赖
##   （PROJECT_RULES："不要引入不必要的复杂度"），因此改成**按需查找**。
##
## ── 第 16 轮踩到的两个坑（这就是本文件存在的理由）─────────────
##   1. **只查 `current_scene` 不够**：`--script` 模式（无头自测）下它可能是 null，
##      或者指向别的节点；更常见的是像上面那样，"根节点上没有这个属性"。
##      症状是**安静地什么都不做**（豌豆射手一枪不发、攻击演示一株植物都不种），
##      没有任何报错——这类 bug 极难查。
##   2. **裸 `Node2D.new()` 放不住 `set()` 加的属性**（详见 `find_owner` 的注释），
##      因此无头测试里的"替身战斗场景"必须是**带脚本的类**，把要查的属性声明出来。
##
## ── 为什么**不能**按属性名查找（第 16 轮实测，重要）──────────
##   最初的做法是"找第一个拥有 `zombie_manager` 属性的节点"，**这是错的**：
##   `gameplay/battle/projectile_manager.gd` 为了找目标，自己也持有
##   `var zombie_manager = null`。于是搜索会命中 **ProjectileManager**，
##   把它当成僵尸管理器 —— 症状是豌豆射手调用不存在的
##   `leftmost_x_in_row()`，3020 条 SCRIPT ERROR，一枪不发。
##
##   因此判据改成"**具不具备这套接口**"（`has_method`），见 `CAPABILITIES`：
##   僵尸管理器必须有 `zombies_in_row` / `leftmost_x_in_row` / `spawn`；
##   子弹管理器必须有 `fire` / `projectiles`；以此类推。
##   接口判据也顺带把"找错对象"变成"找不到"（返回 null，行为安静不动），
##   比"找错对象、随后在别处炸出几千条错误"好查得多。
##
## ── 查找顺序（**顺序本身是有含义的，第 16 轮踩过坑**）──────
##   1. `get_tree().current_scene` 起做**深度优先**子树搜索；
##   2. 从调用者沿**父节点链**往上找；
##   3. 从 `get_tree().root` 起做一次深度优先子树搜索（兜底）。
##
##   ⚠ 第 1 步必须是"深度优先搜索整个当前场景"，**不能**只判断根节点，
##     也**不能**把它排在父链查找之后。反例（第 16 轮实际发生过）：
##     `Battle` 节点同时持有 `zombie_manager` / `projectile_manager` / `grid_manager`，
##     所以"沿父链找第一个拥有该属性的节点"在 `Battle` 处就返回了，
##     于是三个管理器全都变成 `Battle` 自己——同样是"一枪不发且没有报错"。
##     正确做法是先从"当前场景"往下钻，找到真正具备该接口的那个子节点。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 这些属性只要有一个非 null，就认为"这个节点属于战斗场景"
const BATTLE_MARKERS: Array[String] = ["zombie_manager", "planting"]


## 战斗场景各管理器需要的**接口**。用它们而不是属性名来查找（见文件头"为什么不能用属性名"）。
##
## 键 = 判断依据的接口名，值 = 需要同时满足的**属性名**（可为空数组）
const CAPABILITIES := {
	"zombie_manager": {"methods": ["zombies_in_row", "leftmost_x_in_row", "spawn"], "props": []},
	"projectile_manager": {"methods": ["fire", "projectiles"], "props": []},
	## 网格管理器：僵尸找"前方那格有什么"只需要 `get_occupant` + `grid`。
	## 不要把 `occupy` 也列进来——那是种植管理器才需要的写接口，
	## 列进来会平白缩小"什么样的宿主算网格管理器"（第 16 轮踩到：自测的假宿主
	## 只实现了读接口，于是查不到它，地雷与生菜安静地什么都不做）。
	"grid_manager": {"methods": ["get_occupant"], "props": ["grid"]},
	"planting": {"methods": ["plant", "plantability"], "props": []},
	"sun_energy": {"methods": ["can_afford", "spend"], "props": []},
	## 波次推进（第 29 轮）：调试生成器清场时要让它忘掉本波的僵尸名单。
	## 判据用 `tick` + `describe`（都是它独有的方法），不会命中别的管理器。
	"wave_director": {"methods": ["tick", "describe", "forget_spawned"], "props": []},
	## "这个节点是不是战斗场景"：用**同时具备**两个无关管理器接口来判断，
	## 避免被"某个管理器恰好也持有另一个管理器的引用"骗到
	"__battle__": {"methods": ["zombies_in_row", "plant"], "props": []},
}

## **"值能力"**：要找的东西**不是节点**，而是某个节点上的一个属性值（普通 Object）。
##
## 键 = 调用方请求的名字；值 = {"props": [在该节点上要找的属性], "methods": [该值必须具备的方法]}
##
## ⚠ 为什么需要它（第 17 轮踩到的坑）：`sun_energy` 是 `core/sun_energy.gd` 的
##   **RefCounted**，不是节点，所以它自己永远不会出现在场景树里。
##   `Battle` 上有一个 `sun_energy` 属性指向它，而 `Battle` **自己并没有**
##   `can_afford()` —— 于是"按接口在节点里找"永远找不到它，
##   表现为"场景演示拿不到阳光、后面的植物全报 not_enough_sun"，
##   而且**没有任何报错**（`planting.plant()` 失败时只返回 null）。
const VALUE_CAPABILITIES := {
	"sun_energy": {"props": ["sun_energy"], "methods": ["can_afford", "spend"]},
}


## **临时调试**（随本轮调试一起删除）：打印查找过程。


## 找到 `key` 对应的**属性值**（不是节点）。用于 `VALUE_CAPABILITIES` 里登记的东西
## —— 典型例子是 `sun_energy`：它是 RefCounted，只能通过"持有它的那个节点"拿到。
##
## 找不到时返回 null（调用方必须处理）。
static func find_value(from_node, key: String):
	var spec: Dictionary = VALUE_CAPABILITIES.get(key, {})
	if spec.is_empty():
		# 没登记 -> 退回"找持有同名属性的节点，再把属性的值返回"
		var owner_node = _property_holder(from_node, key)
		if owner_node == null:
			return null
		return owner_node.get(key)
	var props: Array = spec.get("props", [])
	var methods: Array = spec.get("methods", [])
	for property_name in props:
		# ⚠ **这里必须用 `_property_holder()`，不能用 `find_owner()`**（第 28 轮修的真 bug）：
		#   `find_owner()` 走的是 `matches()` —— 也就是 `CAPABILITIES[key]` 那套
		#   "这个**节点**本身具不具备这几种方法"的判据。而 `sun_energy` 是
		#   **RefCounted，永远不是一个节点**：`CAPABILITIES` 里那条同名条目
		#   于是让"按属性名兜底"的分支永远走不到，`find_value()` 一直返回 null。
		#   症状：第 17 轮之后所有"演示要先补阳光"的入口都静默失效
		#   （`--stage-demo` 打印 `sun_energy not reachable`、我新加的
		#   `--pumpkin-demo` 因为买不起南瓜头而只种下一株，实测抓到的）。
		var holder = _property_holder(from_node, property_name)
		if holder == null:
			continue
		var value = holder.get(property_name)
		if value == null:
			continue
		if _value_has_methods(value, methods):
			return value
	return null


## 找出"持有某个**非 null** 属性"的节点（与 `find_owner` 同一套搜索顺序，
## 但判据是"属性非 null"，**不看 `CAPABILITIES`**）。
##
## 第 28 轮抽出：给 `find_value()` 用。属性可能是 RefCounted（如 `sun_energy`），
## 因此不能要求"节点自己具备那套方法"。
static func _property_holder(from_node, property_name: String):
	if from_node == null or not is_instance_valid(from_node):
		return null
	if not from_node.is_inside_tree():
		return null
	var tree = from_node.get_tree()
	if tree == null:
		return null
	var found = _search_property(tree.current_scene, property_name)
	if found != null:
		return found
	var node = from_node
	while node != null:
		if node.get(property_name) != null:
			return node
		node = node.get_parent()
	return _search_property(tree.root, property_name)


## 与 `search()` 同构，但判据换成"属性非 null"（见 `_property_holder()`）
static func _search_property(node, property_name: String):
	if node == null or not is_instance_valid(node):
		return null
	for child in node.get_children():
		var found = _search_property(child, property_name)
		if found != null:
			return found
	if node.get(property_name) != null:
		return node
	return null


## 某个属性值是否具备要求的全部方法（值是普通 Object / RefCounted 也能用）
static func _value_has_methods(value, methods: Array) -> bool:
	if value == null or not is_instance_valid(value):
		return false
	if not (value is Object):
		return false
	for method_name in methods:
		if not value.has_method(method_name):
			return false
	return true


## 从 `from_node` 出发找到**具备** `property_name` 对应能力的那个节点。
## 找不到时返回 null（调用方必须处理，不要假定它一定成功）。
##
## ⚠ 实测坑（第 16 轮）：`from_node.get_tree()` 在**节点还没进场景树**时会打印
##   引擎错误 "Parameter data.tree is null" 并返回 null（例如在 `SceneTree._init()`
##   里就调用本函数——那时连根窗口都还没建好，实测 `is_inside_tree()` 为 false）。
##   这里先判断 `is_inside_tree()`，主动处理这种情形，而不是把引擎错误抛到控制台里。
static func find_owner(from_node, property_name: String):
	if from_node == null or not is_instance_valid(from_node):
		return null
	if not from_node.is_inside_tree():
		return null
	var tree = from_node.get_tree()
	if tree == null:
		return null

	# 1) 当前场景里深度优先往下找（**必须先做这一步**，理由见文件头"查找顺序"）
	var found = search(tree.current_scene, property_name)
	if found != null:
		return found

	# 2) 沿父链往上（含自己）
	var node = from_node
	while node != null:
		if matches(node, property_name):
			return node
		node = node.get_parent()

	# 3) 从根节点深度优先搜索（兜底）
	return search(tree.root, property_name)


## 找到"看起来像战斗场景"的节点（同时具备僵尸与种植的接口）。
##
## 与 `find_owner` 的分工：本函数回答"战斗场景在哪"，
## `find_owner` 回答"某个管理器在哪"。植物里的 `find_battle()` 用它。
static func find_battle(from_node):
	if from_node == null or not is_instance_valid(from_node):
		return null
	if not from_node.is_inside_tree():
		return null
	var tree = from_node.get_tree()
	if tree == null:
		return null
	# 当前场景自己就是战斗场景时直接返回（正常游戏里就是这种情形）
	if matches(tree.current_scene, "__battle__"):
		return tree.current_scene
	# 当前场景**下面**才是战斗场景（main.tscn 的结构：Main -> Battle）
	var found = search(tree.current_scene, "__battle__")
	if found != null:
		return found
	var node = from_node
	while node != null:
		if matches(node, "__battle__"):
			return node
		node = node.get_parent()
	return search(tree.root, "__battle__")


## 该节点的能力是否满足 `key` 的要求（见 `CAPABILITIES`）
static func matches(node, key: String) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var spec: Dictionary = CAPABILITIES.get(key, {})
	if spec.is_empty():
		# 未登记的 key：退回"属性名"这种较弱的判据，便于临时扩展
		return node.get(key) != null
	var methods: Array = spec.get("methods", [])
	for method_name in methods:
		if not node.has_method(method_name):
			return false
	var props: Array = spec.get("props", [])
	for property_name in props:
		if node.get(property_name) == null:
			return false
	return true


## 从 `node` 的子节点起（**不含自己**）做深度优先搜索。
##
## ── 为什么"先钻子节点，再判断自己"（第 16 轮踩过坑）──────────
##   战斗场景的层次是 `Main` -> `Battle` -> `ZombieManager` / `ProjectileManager` / …
##   而 `Battle` 也持有这些管理器的引用。若按"先判断自己"的顺序，
##   搜索会在 `Battle` 处就命中并返回 `Battle` 本身，于是管理器全都变成
##   `Battle`——症状是豌豆射手一枪不发，而且**没有任何报错**。
##   先钻子树 = "优先取更深、更具体的那个节点"，正好是我们要的语义。
##
##   叶子节点自然回落到"判断自己"，因此 `FakeBattle` 那种把管理器直接作为成员
##   变量的替身场景仍然工作。
static func search(node, key: String):
	if node == null or not is_instance_valid(node):
		return null
	for child in node.get_children():
		var found = search(child, key)
		if found != null:
			return found
	if matches(node, key):
		return node
	return null
