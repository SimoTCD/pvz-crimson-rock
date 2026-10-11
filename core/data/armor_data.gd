extends "res://core/data/entity_data.gd"

## 防具数据（玩法数据，2.3：自定义 Resource + .tres）。
##
## 设计依据：设计文档 3.5（命中判定）、3.6（防具结构）、3.7（分段外观）。
##
## ── 字段表与缺省值（第 13 轮）────────────────────────────────
##   下面每个 `@export` 后面的值就是**缺省值**；`.tres` 里只写需要覆写的字段。
##   完整字段表见设计文档 2.7。
##
## ⚠ **数值未确认**（设计文档 14.2 第 14 项：路障头盔的抗性/免疫数值）。
##
## 身份与防御字段（含**抗性 / 易伤 / 免疫**，两者是独立属性）继承自
## core/data/entity_data.gd。

## 防具分类（3.6：至少区分头盔与手持物/盾牌，另有特殊类）
##
## ⚠ **本字段不决定防具能防护哪个方向**（业主第 18 轮明确）：
##   *"防具的类型不应定义防具可以防护的方向。防具可以防护的方向应当由这个防具本身
##   来定义（如果这个防具本身没有定义它防护的方向，那么缺省值为全身）。
##   如果一个防具没有定义它的类型，那么缺省值为头盔类型。"*
##   也就是说：分类只是"这算头盔还是手持物"，防护方向完全看下面的
##   `guard_direction`。路障头盔就是"头盔分类 + 防护全身"这个反直觉但已确认的组合。
##
## ⚠ **第 28 轮起 `.tres` 里写字符串**（`&"helmet"`），不再是序号（旧序号仍然认）。
const SLOT_HELMET := &"helmet"
const SLOT_SHIELD := &"shield"
const SLOT_SPECIAL := &"special"
const SLOT_ALL: Array[StringName] = [SLOT_HELMET, SLOT_SHIELD, SLOT_SPECIAL]
const SLOT_LEGACY_INTS := {0: SLOT_HELMET, 1: SLOT_SHIELD, 2: SLOT_SPECIAL}
const SLOT_HINT := "helmet,shield,special"

## 防护方向（3.5：由"防具自身规则 + 攻击者 + 攻击来源方向"共同决定）
const GUARD_NONE := &"none"
const GUARD_LEFT := &"left"
const GUARD_RIGHT := &"right"
const GUARD_TOP := &"top"
const GUARD_ALL := &"all"
const GUARD_ALL_VALUES: Array[StringName] = [
	GUARD_NONE, GUARD_LEFT, GUARD_RIGHT, GUARD_TOP, GUARD_ALL,
]
const GUARD_LEGACY_INTS := {
	0: GUARD_NONE, 1: GUARD_LEFT, 2: GUARD_RIGHT, 3: GUARD_TOP, 4: GUARD_ALL,
}
const GUARD_HINT := "none,left,right,top,all"


## 把数据里写的分类归一成上面三个记号（字符串推荐 / 旧序号兼容）
static func normalize_slot(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if SLOT_ALL.has(token) else SLOT_HELMET
	if value is int or value is float:
		return SLOT_LEGACY_INTS.get(int(value), SLOT_HELMET)
	return SLOT_HELMET


static func is_valid_slot(value) -> bool:
	if value is StringName or value is String:
		return SLOT_ALL.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return SLOT_LEGACY_INTS.has(int(value))
	return false


## 把数据里写的防护方向归一成上面五个记号
static func normalize_guard(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if GUARD_ALL_VALUES.has(token) else GUARD_ALL
	if value is int or value is float:
		return GUARD_LEGACY_INTS.get(int(value), GUARD_ALL)
	return GUARD_ALL


static func is_valid_guard(value) -> bool:
	if value is StringName or value is String:
		return GUARD_ALL_VALUES.has(StringName(String(value).strip_edges().to_lower()))
	if value is int or value is float:
		return GUARD_LEGACY_INTS.has(int(value))
	return false


# ---------------------------------------------------------------------------
# 数值
# ---------------------------------------------------------------------------

## 独立生命值（3.1：降至 0 或以下时防具被摧毁，且**丢失、不再恢复**）
@export var health: int = 300
## **碰撞箱 / 占位图形尺寸**（虚拟像素）。
## 与植物同理：防具目前没有"体型"枚举（第 14 轮只为僵尸引入），直接写尺寸。
@export var body_size: Vector2 = Vector2(22, 14)


## 实际使用的碰撞箱 / 占位图形尺寸（与植物/僵尸的读取方式保持一致）
func box_size() -> Vector2:
	return body_size

## 防具分类，取值见上方 `SLOT_*` 常量（字符串写法，第 28 轮）
@export_custom(PROPERTY_HINT_ENUM, "helmet,shield,special") var slot: StringName = SLOT_HELMET

## 防护方向，取值见上方 GuardDirection。
##
## **缺省 = `ALL`（防护全身）**（业主第 18 轮确认："如果这个防具本身没有定义它防护的
## 方向，那么缺省值为全身"）。路障头盔就是用它 ——
## 反直觉但业主已明确："路障僵尸头上的路障被预期为……防护全身（而不是只防护上方）"。
##
## 首批只做**头盔**（GUARD_ALL：无论从哪个方向打都先打到它）；
## 手持防具（只防一侧）与特殊防具（只防上方）本期不实现，但字段先留好。
@export_custom(PROPERTY_HINT_ENUM, "none,left,right,top,all") var guard_direction: StringName = GUARD_ALL


# ---------------------------------------------------------------------------
# 预留字段（13 节要求留接口，本期不实现）
# ---------------------------------------------------------------------------

## 预留：再生防具（13 节："防具数值结构不应假设破坏即终结"）。本期恒为 false。
@export var regenerates: bool = false

## 分段外观（3.7 / 3.6：按剩余生命值改变贴图，路障与铁桶都如此）。
## 结构等做该机制时定稿（路线图 D7），本期只留字段。
@export var segments: Array[Dictionary] = []
