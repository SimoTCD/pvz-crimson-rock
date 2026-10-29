extends Resource

## **波次推进的时间参数**（`WavePacingData`，第 63 轮新增）。
##
## ── 它是什么 ────────────────────────────────────────────────
##   第 63 轮起，波次推进从"基于条件控制"改成"**基于倒计时控制、倒计时可被条件加速**"，
##   而这条链路上的**全部时间数值都搬进了本类**（以前它们是 `LevelData` 上六个
##   平铺的 `@export int`）。搬进来的理由不是"好看"，而是**覆盖层级**：
##
##       默认值  <  关卡的全关每波覆盖  <  关卡的单波局部覆盖
##
##   一条时间参数现在**可能有三个来源**，而每一级都是一个"部分覆盖"（只写其中几项）。
##   三个平铺字段的写法表达不了这个形状（要么整关都写、要么整波都写），
##   因此每一级覆盖各用一个 `WavePacingData` 实例：
##
##   * `LevelData.wave_pacing`      —— 本关**每一波**都用的覆盖；
##   * `WaveData.wave_pacing`       —— **只这一波**的覆盖（优先级最高）。
##
##   合并由**唯一**实现 `resolve()` 干（静态函数），运行期只读合并后的结果。
##
## ## ⚠ `-1` 是"本级没有配置"（`UNSET`）────────────────────────
##   `@export` 的标量字段分不清"没写"与"写了 0"，而这里必须分得清
##   （业主第 63 轮要求三级优先级）。因此本类用 **`UNSET = -1`** 当哨兵：
##   **所有倒计时本来就是非负数**，因此 `-1` 在语义上完全空闲，可以安全地表示"没写"。
##   ⚠ 代价：`-1` 不能作为合法取值（也不需要 —— 没有任何一条规则要求负倒计时）。
##
## 实现约定：不使用 class_name，一律通过
##   const WavePacingData = preload("res://core/data/wave_pacing_data.gd")
## 引用。
##
## ⚠ **唯一的例外是本文件自己**：`resolve()` 需要 `new()` 出一个本类的实例，
##   而 `class_name` 被工程约定禁掉了（见文件头）。因此这里用
##   **自引用 preload**（常量指向本文件）—— Godot 允许脚本 preload 自己，
##   它拿到的是同一个脚本资源，`Self.new()` 就是本类实例。
const Self = preload("res://core/data/wave_pacing_data.gd")

## **"本级没有配置这个字段"** 的哨兵值（见文件头）。
const UNSET := -1

## ── 默认值（**唯一**出处，`resolve()` 与文档都以它为准）──────────────
##
## ⚠ 不要把这些数字抄到别处（文档表格、测试断言都以 `DEFAULTS` 为准）。
const DEFAULT_FIRST_WAVE_COUNTDOWN_CS := 3600
const DEFAULT_NEXT_WAVE_COUNTDOWN_BASE_CS := 2800
const DEFAULT_NEXT_WAVE_COUNTDOWN_JITTER_MAX_CS := 400
const DEFAULT_FLAG_WAVE_EXTRA_COUNTDOWN_CS := 1500
const DEFAULT_FLAG_WAVE_HINT_CS := 500
const DEFAULT_HURRY_COUNTDOWN_CAP_CS := 500
const DEFAULT_RUSH_COUNTDOWN_CAP_CS := 100

## 默认值表（键 = 字段名）。`describe_defaults()` 与自测都读它。
const DEFAULTS := {
	"first_wave_countdown_cs": DEFAULT_FIRST_WAVE_COUNTDOWN_CS,
	"next_wave_countdown_base_cs": DEFAULT_NEXT_WAVE_COUNTDOWN_BASE_CS,
	"next_wave_countdown_jitter_max_cs": DEFAULT_NEXT_WAVE_COUNTDOWN_JITTER_MAX_CS,
	"flag_wave_extra_countdown_cs": DEFAULT_FLAG_WAVE_EXTRA_COUNTDOWN_CS,
	"flag_wave_hint_cs": DEFAULT_FLAG_WAVE_HINT_CS,
	"hurry_countdown_cap_cs": DEFAULT_HURRY_COUNTDOWN_CAP_CS,
	"rush_countdown_cap_cs": DEFAULT_RUSH_COUNTDOWN_CAP_CS,
}

## 全部字段名（`--verify` 与自测遍历用；顺序 = 文档表格顺序）
const FIELDS: Array[String] = [
	"first_wave_countdown_cs",
	"next_wave_countdown_base_cs",
	"next_wave_countdown_jitter_max_cs",
	"flag_wave_extra_countdown_cs",
	"flag_wave_hint_cs",
	"hurry_countdown_cap_cs",
	"rush_countdown_cap_cs",
]


# ---------------------------------------------------------------------------
# 字段（**每个的缺省值都是 `UNSET`**，而不是具体数值 —— 见文件头"三级覆盖"）
# ---------------------------------------------------------------------------

## **首波倒计时常量**（厘秒）。实际等待 = 本值 × (1 − 难度系数)。
@export var first_wave_countdown_cs: int = UNSET
## **下一波倒计时基础值**（厘秒）。进入一波后，倒计时重置为
## `本值 + rand(下一波倒计时浮动值上限常量 + 1) + (当前波是旗帜波 ? 旗帜波额外倒计时 : 0)`。
@export var next_wave_countdown_base_cs: int = UNSET
## **下一波倒计时浮动值上限常量**（厘秒）：随机项 = `rand(本值 + 1)`，即 [0, 本值] 的整数。
@export var next_wave_countdown_jitter_max_cs: int = UNSET
## **旗帜波额外倒计时**（厘秒）：当前波是旗帜波时额外加到倒计时上的量。
##
## ⚠ 第 63 轮**语义变了**：以前是 `next_wave_countdown_before_flag = 4300`，
##   意思是"下一波是旗帜波时，把 2800 **整个替换**成 4300"；
##   现在是"在 2800 的**之上加** 1500"，因此
##   **本字段的缺省值从 4300 改成 1500**（4300 = 2800 + 1500，两种写法数值上等价）。
@export var flag_wave_extra_countdown_cs: int = UNSET
## **旗帜波预警时长**（厘秒）：进入旗帜波后，僵尸在预警窗口结束时立刻生成。
@export var flag_wave_hint_cs: int = UNSET
## **加速推进倒计时上限**（厘秒；缺省 500）。
##
## 置位条件（业主第 65 轮澄清）：**这一波生成的**所有僵尸（连同其**生成时携带的**防具）的
## **目前**生命值之和，降至**他们被生成时的**生命值之和 × **难度系数**（或更低比例）以下。
## 置位后把剩余倒计时压到 `min(剩余, 本值)`。
##
## ⚠ **分子分母必须覆盖同一批僵尸**（第 65 轮修正的真 bug）：
##   改之前分母取的是"整波**计划**生成"的血量（**含还没出场的**），分子只算"已出场"的
##   当前血量 —— 两者集合不一致，于是第一只僵尸刚落地、满血无损时分子就已经远小于
##   阈值，条件被立刻满足。
##
## ⚠ 第 66 轮：**"防具血量算不算"由关卡决定** ——
##   `LevelData.count_armor_health_in_hurry`（缺省 **false = 不计入**，
##   只算本体血量）。它**不在本类里**（只有关卡级一层，
##   不进这套三级覆盖 —— 那套是给时间参数用的）。
##   ⚠ 分子与分母用**同一个**开关。
##
## ⚠ 命名说明（业主第 63 轮让我给这两个常量起更好的名字）：
##   它的本质是"**这条规则能把倒计时压到多少**"，是一个**上限（cap）**，
##   而不是"延迟"（延迟听起来像"要等这么久才开始下一波"）。故取 `hurry` / `rush` + `cap`。
@export var hurry_countdown_cap_cs: int = UNSET
## **立即推进倒计时上限**（厘秒；缺省 100）。
##
## 在"本波加速推进"已经成立的前提下，一旦场上没有任何僵尸：
## 置"本波立即推进"flag，并把剩余倒计时压到 `min(剩余, 本值)`。
@export var rush_countdown_cap_cs: int = UNSET


# ---------------------------------------------------------------------------
# 合并（**唯一实现**：`resolve()`）
# ---------------------------------------------------------------------------

## **把三级覆盖合并成一份"每个字段都有值"的结果**（静态，**唯一**实现）。
##
## 优先级（后者覆盖前者）：`默认值` < `level_pacing` < `wave_pacing`。
## 参数可以是 `null` / 类型不对的脏数据 —— 一律当作"这一级没配置"，
## 因此**脏数据不会让整关卡住**（`--verify` 会把非 `UNSET` 的负值报出来）。
static func resolve(level_pacing, wave_pacing) -> Resource:
	var result = Self.new()
	for field_name in FIELDS:
		var value: int = int(DEFAULTS[field_name])
		value = _pick(level_pacing, field_name, value)
		value = _pick(wave_pacing, field_name, value)
		result.set(field_name, value)
	result.resource_name = "resolved"
	return result


## 从**一级覆盖**里取一个字段（没配置就返回 `fallback`）。
static func _pick(source, field_name: String, fallback: int) -> int:
	if source == null or not is_instance_valid(source):
		return fallback
	var raw = source.get(field_name)
	if raw == null:
		return fallback
	var value := int(raw)
	if value == UNSET:
		return fallback
	# ⚠ 负数（不含 UNSET 本身）是脏数据：宁可退回缺省，也不要让倒计时"倒着走"。
	if value < 0:
		push_warning("波次推进参数 %s = %d 是负数（合法取值必须 >= 0），已退回缺省值 %d" % [
			field_name, value, fallback])
		return fallback
	return value


## **本资源自己有没有配置过任何一项**（`--verify` 用来区分"写了覆盖"与"留空"）。
func is_empty() -> bool:
	for field_name in FIELDS:
		if int(get(field_name)) != UNSET:
			return false
	return true


## 全部字段的问题描述（`--verify` 用；`""` = 没问题）。
##
## 只拦**真错**：负数（不含 `UNSET`）。过大的值不拦 —— 业主可能故意把某关的
## 等待时间拉得很长，那不是错误。
func check() -> String:
	for field_name in FIELDS:
		var value := int(get(field_name))
		if value != UNSET and value < 0:
			return "%s = %d（未配置请留空 / 写 -1；合法取值必须 >= 0）" % [field_name, value]
	return ""


## 调试读数（`--verify` 的输出与自测断言用）
func describe() -> String:
	var parts := PackedStringArray()
	for field_name in FIELDS:
		var value := int(get(field_name))
		parts.append("%s=%s" % [field_name, "unset" if value == UNSET else str(value)])
	return "  ".join(parts)


## 合并结果的调试读数（带"这是合并之后的结果"的前缀，便于与上面那份对照）
static func describe_resolved(resolved) -> String:
	if resolved == null:
		return "pacing: (null)"
	return "pacing: %s" % String(resolved.describe())