extends RefCounted

## **击退账本**（第 47 轮新增）。
##
## ── 业主的规格（第 47 轮原文）────────────────────────────────
##   *"为此，需要定义一个新的函数：击退。击退效果可以叠加。击退需要指定方向
##   （必须显示指定）、击退的耗时（不显示设定那就默认为0毫秒）、击退的距离
##   （不显示设置那就默认为0个世界像素）。"*
##
## ── 一次击退由三个数决定 ────────────────────────────────────
##   1. **方向**（Vector2）：**必须显式给**，零向量 = 无效（`add()` 返回 false 并警告）；
##   2. **耗时**（厘秒）：缺省 **0** = **瞬时**（下一步一次走完全部距离）；
##   3. **距离**（世界像素）：缺省 **0** = 不位移（此时加进去也没有意义，`add()` 直接拒绝）。
##
##   实际位移 = 方向**归一化**后 × 距离；耗时 > 0 时按"每厘秒走剩余距离 / 剩余时间"
##   匀速推进（业主第 47 轮对竹笋火箭弹的规格："在40毫秒内 … 匀速击退8个世界像素"）。
##   每一步用"距离 × 本步时长 / 总时长"，**最后一步走精确余额** —— 于是多次小步累计
##   起来一定正好等于设定的距离（不会因为浮点舍入少走 0.0001 像素，自测能断言等号）。
##
## ── "可以叠加"怎么落地 ──────────────────────────────────────
##   账本里可以同时存在**多条**击退，每条各走各的进度；`tick()` 返回它们的**和**。
##   因此"两发竹笋火箭弹几乎同时打中同一只僵尸"= 8 + 8 = 16 像素，而不是后者覆盖前者。
##   这也是把击退做成"账本"而不是"实体的两个字段（速度 / 剩余时间）"的原因 ——
##   那套写法天然只能记住最后一次。
##
## ── 它不做什么 ──────────────────────────────────────────────
##   * 不认识僵尸、不认识节点：只管"这一厘秒该位移多少"，**谁来移动**由实体决定
##     （`gameplay/entities/zombie.gd` 的 `advance()` 把返回值加到自己的坐标上）；
##   * 不管冻结 / 啃食 / 边界：那是实体自己的规则（击退是**外力位移**，不是"行动"，
##     因此冻结中的僵尸照样会被推走 —— 见 `Zombie.advance()` 的说明）。
##
## ── 为什么需要 `apply()` 这个静态中转 ────────────────────────
##   爆炸结算（`core/effects.gd`）要"把击退给到范围内的目标"，而它只认识"目标"这个
##   抽象对象。有了本函数，爆炸只需要写 `Knockback.apply(target, ...)`，
##   不需要知道"击退存在哪个字段""实体叫什么名字"，也不需要在爆炸里 `has_method` 一遍。
##
## 实现约定：不使用 class_name，一律通过
##   const Knockback = preload("res://core/knockback.gd") 引用。

## 实体接受击退的方法名（`Zombie.apply_knockback()`）。
## 没有这个方法的对象（植物、小推车……）被爆炸波及时**静默跳过** ——
## 它们没有"被推走"这个概念，不是错误。
const APPLY_METHOD := &"apply_knockback"

## 正在生效的击退，每项：
##   {direction: Vector2（已归一化）, distance_px: float, duration_cs: int,
##    elapsed_cs: int, moved_px: float}
var _active: Array[Dictionary] = []
## 累计"被施加过多少次有效击退"（调试读数 / 自测用）
var _applied_count: int = 0


## 加一条击退。返回是否真的加进去了。
##
## `direction` **必须非零**（业主："方向必须显式指定"）；`distance_px <= 0` 视为
## "不击退"（缺省值就是 0，加了也没有任何效果，因此不记进账本）。
func add(direction: Vector2, distance_px: float = 0.0, duration_cs: int = 0) -> bool:
	if direction == Vector2.ZERO:
		push_warning("[knockback] 击退必须显式指定非零方向（这一条被忽略）")
		return false
	if distance_px <= 0.0:
		return false
	_active.append({
		"direction": direction.normalized(),
		"distance_px": distance_px,
		"duration_cs": maxi(0, duration_cs),
		"elapsed_cs": 0,
		"moved_px": 0.0,
	})
	_applied_count += 1
	return true


## 推进 `cs` 厘秒，返回**本步的总位移**（所有生效中的击退之和）。
##
## 没有生效中的击退时返回 `Vector2.ZERO`（调用方据此跳过多余的坐标写入）。
func tick(cs: int) -> Vector2:
	if cs <= 0 or _active.is_empty():
		return Vector2.ZERO
	var total := Vector2.ZERO
	var kept: Array[Dictionary] = []
	for entry in _active:
		var duration := int(entry["duration_cs"])
		var distance := float(entry["distance_px"])
		var elapsed := int(entry["elapsed_cs"])
		var moved := float(entry["moved_px"])
		var step_px := 0.0
		if duration <= 0:
			# 0 毫秒 = 瞬时：下一步一次走完剩余距离
			step_px = distance - moved
			elapsed = 0
		else:
			var step_cs := mini(cs, duration - elapsed)
			if elapsed + step_cs >= duration:
				# 最后一步：走**精确余额**，避免浮点累计误差
				step_px = distance - moved
			else:
				step_px = distance * float(step_cs) / float(duration)
			elapsed += step_cs
		entry["elapsed_cs"] = elapsed
		entry["moved_px"] = moved + step_px
		total += Vector2(entry["direction"]) * step_px
		# 走完了就不再留在账本里（`moved_px >= distance` 用容差判）
		var finished := (duration <= 0) or (elapsed >= duration)
		if not finished or float(entry["moved_px"]) < distance - 0.0001:
			kept.append(entry)
	_active = kept
	return total


## 还有没有生效中的击退
func is_active() -> bool:
	return not _active.is_empty()


## 生效中的条数（"叠加"的直观读数）
func active_count() -> int:
	return _active.size()


## 还剩多少距离要走（所有生效中的击退之和；调试 / 自测用）
func remaining_distance_px() -> float:
	var total := 0.0
	for entry in _active:
		total += float(entry["distance_px"]) - float(entry["moved_px"])
	return total


## 累计被施加过多少次有效击退（自测用）
func applied_count() -> int:
	return _applied_count


## 清空账本（重生 / 换关用）
func clear() -> void:
	_active.clear()


func describe() -> String:
	if _active.is_empty():
		return "knockback: idle (applied=%d)" % _applied_count
	return "knockback: %d active, remaining %.1fpx (applied=%d)" % [
		_active.size(), remaining_distance_px(), _applied_count]


# ---------------------------------------------------------------------------
# 给"爆炸结算"用的静态中转
# ---------------------------------------------------------------------------

## 把一条击退施加到 `target` 上。返回是否真的施加了。
##
## `target` 需要有 `apply_knockback(direction, distance_px, duration_cs)`：
## 目前只有僵尸有（植物没有"被推走"这个概念）。没有这个方法的对象一律静默跳过。
static func apply(target, direction: Vector2, distance_px: float = 0.0,
		duration_cs: int = 0) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_method(APPLY_METHOD):
		return false
	return bool(target.apply_knockback(direction, distance_px, duration_cs))
