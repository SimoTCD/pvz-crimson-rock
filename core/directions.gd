extends RefCounted

## **方向的唯一表达**（第 26 轮新增）。
##
## ── 业主的规格（原文）────────────────────────────────────────
##   *"水平上（包括但不限于平射子弹的移动，甚至可以包括僵尸的移动，等等）方向（包括斜向）
##   的表达：我建议改成 Vector2。并且，我希望预留一些预定义的字符串字段可以用来表达既定的
##   方向（基础四方向，比如「right」），同时也允许自定义方向（直接写 Vector2）。
##   这样追加植物时，可以直接写预先定义的方向，也可以直接写自定义方向。"*
##
##   因此数据里一个方向可以写成三种形式（`parse()` 全部认）：
##     1. **预定义的名字**（字符串，推荐）：`"right"` / `"up"` / `"up_right"` / `"上"` …
##     2. **自定义向量**：`Vector2(1, -1)`（不必是单位向量，解析时会归一化）
##     3. ⚠ **旧写法**（第 21~25 轮）：整数 `+1` 右 / `-1` 左 / `0` 上 / `2` 下
##        —— 只为不破坏既有 `.tres`（`repeater.tres` 里写着 `[1]`）而保留，
##        **新数据请一律用前两种**。
##
## ── 坐标约定 ────────────────────────────────────────────────
##   与屏幕 / 世界坐标一致：**右 = +x、下 = +y**，因此 `up = (0, -1)`。
##   归一化之后"长度是 1"，所以 `方向 × 速度` 得到的初速度**总大小恒等于速度**
##   （斜向子弹的横向分量因此比正向小，符合直觉）。
##
## ── 这个类不做什么 ──────────────────────────────────────────
##   不认识子弹、也不认识植物：它只做"数据 -> 向量"的换算与打印。
##
## 实现约定：不使用 class_name，一律通过
##   const Directions = preload("res://core/directions.gd")
## 引用。

const RIGHT := Vector2(1, 0)
const LEFT := Vector2(-1, 0)
const UP := Vector2(0, -1)
const DOWN := Vector2(0, 1)
const UP_RIGHT := Vector2(1, -1)
const UP_LEFT := Vector2(-1, -1)
const DOWN_RIGHT := Vector2(1, 1)
const DOWN_LEFT := Vector2(-1, 1)

## **预定义方向名**（数据里写这些字符串即可）。
##
## 规范名用英文小写下划线（与工程其它数据里的记号风格一致）；
## 中文与几个常见别名也一并认，免得手写 `.tres` 时因为记不住拼法而卡住。
## 名字**大小写不敏感**（`parse()` 会先 `to_lower()`）。
const NAMED := {
	# 基础四方向
	"right": RIGHT,
	"left": LEFT,
	"up": UP,
	"down": DOWN,
	# 四个斜向
	"up_right": UP_RIGHT,
	"up_left": UP_LEFT,
	"down_right": DOWN_RIGHT,
	"down_left": DOWN_LEFT,
	# 别名：工程里"前 / 后"就是"右 / 左"（僵尸从右边来）
	"forward": RIGHT,
	"back": LEFT,
	"backward": LEFT,
	# 中文别名
	"上": UP,
	"下": DOWN,
	"左": LEFT,
	"右": RIGHT,
	"左上": UP_LEFT,
	"右上": UP_RIGHT,
	"左下": DOWN_LEFT,
	"右下": DOWN_RIGHT,
}

## **基础四方向的名字**（按 右/左/上/下 的顺序），调试读数与自检用。
const CARDINALS: Array[String] = ["right", "left", "up", "down"]

## 旧写法（整数）-> 向量。见文件头的第 3 条。
const LEGACY_INTS := {
	1: RIGHT,
	-1: LEFT,
	0: UP,
	2: DOWN,
}


## 把**一个方向条目**解析成单位向量；无法解析时返回 `Vector2.ZERO`。
##
## 接受的类型：`String`（预定义名）/ `Vector2` / `Vector2i` / `int`（旧写法）。
## 调用方遇到 `Vector2.ZERO` 应当**跳过这个方向**（并已经有一条警告说明了原因）。
static func parse(entry) -> Vector2:
	if entry is String or entry is StringName:
		var key := String(entry).strip_edges().to_lower()
		if NAMED.has(key):
			# ⚠ 归一化：常量表里写的是"形状"（如 `up_right = (1,-1)`），
			#   而本函数的契约是"返回**单位**向量"（`方向 × 速度` 才是速度）。
			#   漏了这一步的后果是斜向子弹快 √2 倍（本轮自测 A3 当场抓住）。
			return _normalized(NAMED[key])
		push_warning("未知的方向名「%s」；可用的名字见 core/directions.gd 的 NAMED" % key)
		return Vector2.ZERO
	if entry is Vector2:
		return _normalized(entry)
	if entry is Vector2i:
		return _normalized(Vector2(entry))
	if entry is int or entry is float:
		var code := int(entry)
		if LEGACY_INTS.has(code):
			return LEGACY_INTS[code]
		push_warning("未知的方向代号 %d（旧写法只有 +1/-1/0/2）" % code)
		return Vector2.ZERO
	push_warning("无法解析的方向条目：%s（%s）" % [str(entry), type_string(typeof(entry))])
	return Vector2.ZERO


## 解析**一整串**方向条目，丢掉解析不了的（保序）。
static func parse_list(entries) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if entries == null or not (entries is Array):
		return result
	for entry in entries:
		var direction := parse(entry)
		if direction != Vector2.ZERO:
			result.append(direction)
	return result


## 一个向量的**可读名字**（是预定义方向就返回那个名字，否则返回坐标）。
## 调试读数与自检用；**不要**拿它当数据写回 `.tres`（`parse()` 认它，但别名会变）。
##
## 比较用的是**归一化之后**的向量，因此 `(0.7071,-0.7071)` 与常量 `(1,-1)` 会被认为是同一个方向；
## 传进来的向量是斜的（例如 `(0.9,0.44)`）就返回坐标字符串。
static func name_of(direction: Vector2) -> String:
	var unit := direction.normalized()
	for key in NAMED.keys():
		if NAMED[key].normalized().is_equal_approx(unit):
			# 只返回"规范名"（别名不参与，免得读数里出现 forward/右 这种混称）
			if CARDINALS.has(key) or key.begins_with("up_") or key.begins_with("down_"):
				return key
	return "(%.2f,%.2f)" % [direction.x, direction.y]


## 一串方向的可读描述（调试读数用）
static func describe_list(directions: Array) -> String:
	var parts := PackedStringArray()
	for direction in directions:
		if direction is Vector2:
			parts.append(name_of(direction))
		else:
			parts.append(str(direction))
	return "[%s]" % ",".join(parts)


## 是不是"有横向分量向右"（= 朝敌人来的方向）。给"该不该侦测"这类判断用。
static func points_forward(direction: Vector2) -> bool:
	return direction.x > 0.0


static func _normalized(value: Vector2) -> Vector2:
	if value == Vector2.ZERO:
		push_warning("方向向量不能是 (0,0)")
		return Vector2.ZERO
	return value.normalized()
