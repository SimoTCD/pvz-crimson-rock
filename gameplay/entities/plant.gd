extends Node2D

## 植物实体（路线图 B1）。
##
## 职责：
##   1. 记住自己用的是哪份 `PlantData`、站在哪个格位；
##   2. 持有生命值，并用 `core/damage.gd` 结算受到的伤害（3.1 / 3.3）；
##   3. 生命值降到 0 或以下时发出 `died` 并自己消失（格位的释放由种植管理器负责）。
##
## 明确**不做**的事（留给后续阶段）：
##   - 不处理攻击 / 阳光产出 / 状态（D 阶段）；
##   - 不处理融合（C 阶段：融合是种植流程的分支，不是植物自己的事）；
##   - 不认识关卡与 UI。
##
## 表现层：现在挂一个 `gameplay/placeholder_visual.gd` 占位图形（12.6），
## 尺寸取自 `data.body_size`。真实美术接入时只换这一个子节点（G1）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Damage = preload("res://core/damage.gd")

## 死亡时发出（参数是自己）。种植管理器收到后释放格位。
## 注意：本节点随后会 queue_free()，因此接收方必须在这一帧内读走需要的东西。
signal died(plant)

## 这一株植物用的数据（PlantData）
var data: Resource = null
## 所在格位（地格坐标，见 1.1.1）
var cell := Vector2i(-1, -1)

var health: int = 0
var max_health: int = 0

var _visual = null


## 由种植管理器在 add_child() **之前**调用。
func setup(plant_data: Resource, cell_xy: Vector2i) -> void:
	data = plant_data
	cell = cell_xy
	max_health = data.health if data != null else 0
	health = max_health
	_build_visual()


func is_alive() -> bool:
	return health > 0


## 剩余生命值比例（0 ~ 1）。分段外观（D7）与血条都会用到。
func health_ratio() -> float:
	if max_health <= 0:
		return 0.0
	return clampf(float(health) / float(max_health), 0.0, 1.0)


## 受到一次伤害，返回**结算出的伤害**（已过抗性 / 易伤 / 免疫，见 core/damage.gd）。
##
## 注意两点：
##   - 免疫或抗性吃光时返回 0（不会变成治疗）；
##   - 返回值**可能大于剩余生命值**（超杀，例如 285 血挨 10000 点伤害返回 10000）。
##     要判断死没死请用 `is_alive()`，不要拿返回值和血量比较。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0) -> int:
	if not is_alive():
		return 0
	var actual := Damage.resolve(raw_damage, damage_type, resistance_penetration, data)
	if actual <= 0:
		return 0
	health = maxi(0, health - actual)   # 3.1：降至 0 或以下即死亡
	if health <= 0:
		_die()
	return actual


## 治疗（将来的效果与融合可能用到）。
func heal(amount: int) -> void:
	if amount <= 0 or not is_alive():
		return
	health = mini(max_health, health + amount)


## 调试用：直接杀死。
func kill() -> void:
	if not is_alive():
		return
	health = 0
	_die()


func describe() -> String:
	return "%s @(%d,%d) hp=%d/%d" % [str(data.id) if data != null else "?", cell.x, cell.y, health, max_health]


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 名字走国际化键（11.1）；尺寸来自数据（`box_size()`：植物直接读 body_size）
	_visual.configure(PlaceholderVisual.CATEGORY_PLANT, tr(data.name_key), data.box_size())
	add_child(_visual)


func _die() -> void:
	died.emit(self)
	# 自己收拾自己；格位的释放由种植管理器在 died 回调里做。
	queue_free()
