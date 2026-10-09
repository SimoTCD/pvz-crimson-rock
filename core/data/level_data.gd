extends Resource

## 关卡数据（玩法数据，2.3：自定义 Resource + .tres）。
##
## 设计依据：1.1（草坪行列数由地图/关卡数据提供，不写死）、
## 4.5（阳光参数：关卡可以完全不配置任一项，直接用全局默认值）、
## 8.5（波次参数同理）。
##
## ── 字段表与缺省值（第 13 轮）────────────────────────────────
##   与植物/僵尸一样：`@export` 后面的值就是**缺省值**，`.tres` 里只写需要覆写的字段。
##   缺省值直接引用全局默认值的出处（GameConstants / SunEnergy），因此不会两处不一致。
##
##   历史：第 12 轮曾用 `-1 = 未配置` 的哨兵值来实现"关卡可以完全不配置"，
##   第 13 轮统一改成缺省值机制后，哨兵值已**取消**。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const GameConstants = preload("res://core/game_constants.gd")
const SunEnergy = preload("res://core/sun_energy.gd")


# ---------------------------------------------------------------------------
# 身份
# ---------------------------------------------------------------------------

## 资源 ID（2.1）
@export var id: StringName = &""
## 关卡名走国际化键（11.1）
@export var name_key: String = ""
## 设计备注（检查器里可见）
@export_multiline var design_note: String = ""


# ---------------------------------------------------------------------------
# 草坪尺寸（1.1：行列数由关卡提供，支持将来的 6 横行）
# ---------------------------------------------------------------------------

## 草坪行数（横向行数）
@export var lawn_rows: int = GameConstants.LAWN_ROWS_DEFAULT
## 草坪列数（竖向列数）
@export var lawn_cols: int = GameConstants.LAWN_COLS_DEFAULT


# ---------------------------------------------------------------------------
# 阳光参数（4.5 / 4.7）
# ---------------------------------------------------------------------------

## 关卡初始阳光数（4.7 第 3 条：全局默认 5）
@export var initial_sun: int = SunEnergy.DEFAULT_INITIAL_SUN
## 关卡开始时当前阳光进度（4.7 第 2 条：默认 0）
@export var initial_sun_progress: int = SunEnergy.DEFAULT_INITIAL_PROGRESS
## 自然增长速率（每厘秒；白天 +4/厘秒）
@export var sun_rate: int = SunEnergy.RATE_DAY
## 随机种子（4.7 第 4 条：固定种子便于复现）
@export var random_seed: int = SunEnergy.DEFAULT_RANDOM_SEED


# ---------------------------------------------------------------------------
# 卡槽与难度、波次
# ---------------------------------------------------------------------------

## 本关**可用**的植物卡（元素是 PlantData）。
##
## 注意区分两件事：
##   1. 这里列的是"本关能用哪些植物"（长度不限）；
##   2. 玩家**实际携带**几张由**卡槽数量**决定（初始 5 个，见
##      `GameConstants.CARD_SLOTS_DEFAULT`；将来可由升级增加），
##      具体怎么挑（卡牌选择界面）仍属未定事项 14.4 第 29 项。
@export var available_plants: Array[Resource] = []

## 难度系数（8.2：普通难度 = 0.5，由玩家选择的难度决定，也与关卡有关）。
## 整套难度默认值待路线图 E6 整理（14.3 第 21 项）。
@export var difficulty_factor: float = 0.5

## 波次表。设计文档 8.5：波次的基础时间参数有全局默认值，关卡可覆写。
## WaveData 在路线图 E1 阶段定义，本期只留字段。
@export var waves: Array[Resource] = []
