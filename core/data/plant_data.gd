extends "res://core/data/entity_data.gd"

## 植物数据（玩法数据，2.3：自定义 Resource + .tres）。
##
## ── 字段表与缺省值（第 13 轮）────────────────────────────────
##   下面每个 `@export` 后面的值就是**缺省值**。创建新植物时，
##   `.tres` 里**只写需要覆写的字段**：
##     - 绝大部分植物生命值 300 -> 不写 `health`
##     - 坚果墙 4000 -> 写 `health = 4000`
##   完整的字段表（字段 / 类型 / 缺省值 / 含义）见设计文档 2.5。
##
## ⚠ **数值全部未确认**（设计文档 14.2 第 7 项）：缺省值只是一套自洽的占位值。
##
## 身份与防御字段（id / name_key / design_note / resistances / vulnerabilities /
## immunities）继承自 core/data/entity_data.gd。
##
## ── 第 16 轮：植物"会做事"了 ────────────────────────────────
##   本章新增两组字段，配合 `gameplay/entities/plant.gd` 的行为分派使用：
##     1. **行为开关** `behaviors`（见下）；
##     2. **特殊行为的参数**（引爆延迟、冻结时长、日照数值…）。
##   原则仍然是"**不把具体植物硬编码进玩法脚本**"：新植物如果只是换数值，
##   只改 `.tres`；只有出现"结构上全新的行为"时才加一个行为脚本。

# ---------------------------------------------------------------------------
# 种植（阳光与冷却）
# ---------------------------------------------------------------------------

## 阳光消耗（4.1：本作阳光价值为 1，不是原版 PvZ 的 25）。
## 缺省 0 = **未设置**（各植物的消耗差异很大，没有共同值，必须在资源里写）
@export var cost: int = 0
## 种植冷却（**厘秒**；1 物理步 = 1 厘秒，见 4.8）
@export var cooldown_cs: int = 500
## 能否直接用卡牌种植（5.3：`repeater` 只能通过融合获得 -> false）
@export var card_plantable: bool = true


# ---------------------------------------------------------------------------
# 生命与体型
# ---------------------------------------------------------------------------

## 生命值（3.1）。缺省 300：绝大部分植物都是这个值
@export var health: int = 300
## **碰撞箱 / 占位图形尺寸**（虚拟像素）。
## 草坪格子是 32x32，因此 28x28 表示"比格子略小、四周留 2 像素"。
##
## 注意：植物目前**没有"体型"枚举**（第 14 轮只为僵尸引入了体型），
## 直接写尺寸即可；将来若植物也需要体型，可复用 `core/entity_size.gd`。
@export var body_size: Vector2 = Vector2(28, 28)


## 实际使用的碰撞箱 / 占位图形尺寸。植物没有覆写机制，直接返回 `body_size`。
## 提供这个函数是为了让"读取实体尺寸"的代码在植物/僵尸/防具之间写法一致。
func box_size() -> Vector2:
	return body_size


# ---------------------------------------------------------------------------
# 攻击
# ---------------------------------------------------------------------------

## 攻击形态（12.4）= "**伤害被造成的方式**"，与**伤害类型**是两个概念（3.2）。
##   平射 straight / 投掷 lob / 范围穿透 area / 近战 melee / 无 none
##
## 第 16 轮起，取值的**唯一清单**是 `core/attack_form.gd`（玩法脚本也要引用它）。
## ⚠ **顺序与那份清单必须完全一致**（`.tres` 里存的是序号 0 ~ 4），改序要同步改两处。
@export_enum("none", "straight", "lob", "area", "melee") var attack_form: int = 0
## 攻击间隔（**厘秒**）。含义是"两轮攻击之间"的间隔，见 `attack_burst_gap_cs`。
##
## ⚠ 状态会乘它：**寒冷状态下攻击间隔 ×2**（业主第 17 轮确立的规则，
## 见 `core/entity_status.gd` 的 `attack_interval_multiplier()`）。
@export var attack_interval_cs: int = 0
## **前摇**（厘秒）：从"决定要出手"到"真的出手"之间的固定延迟。
##
##   土豆地雷 / 冰冻生菜用它做"碰到敌人后短暂前摇再自爆"（业主定为 0.5 秒 = 50 厘秒）。
##   0 = 没有前摇。
@export var pre_cast_cs: int = 0

## ── 一次攻击打出几发（第 16 轮新增）────────────────────────
## 为什么不写成"双发射手专用代码"：12.4 要求攻击形态可复用，而"连发几颗"是所有
## 平射植物都可能有的属性（原版还有三发射手、机枪射手）。1 = 单发；2 = 双发射手。
@export var attack_burst_count: int = 1
## 连发时**每发之间**的间隔（厘秒）。
@export var attack_burst_gap_cs: int = 0

## ── 子弹（第 17 轮重做）────────────────────────────────────
##
## 业主第 17 轮明确了职责划分：**植物只负责发射，子弹自己定义伤害与命中效应**。
## 因此本类**不再**保存"伤害 / 伤害类型 / 抗性穿透 / 附加状态"——
## 那些全部搬到 `core/data/bullet_data.gd`（一份可复用的子弹资源）。
##
## 于是豌豆射手与寒冰射手的**行为代码完全相同**，唯一区别是本字段指向的子弹不同。
## 唯一留在植物这边的是"飞出去的样子"里属于发射者的部分：
## **初速度与弹道**（业主原话："子弹是什么速度、什么弹道轨迹……由寒冰射手植物本身定义"）。
@export var bullet_data: Resource = null
## 子弹飞行速度（**虚拟像素 / 厘秒**，与僵尸移动同单位，见 4.8）。
## 0 = 用 `gameplay/entities/projectile.gd` 的缺省速度。
@export var bullet_speed_px_per_cs: float = 0.0

## ── 平射行为的"武器"开关 ───────────────────────────────────
## 见下面"行为开关"一节：`line_attack` 表示"按 `attack_interval_cs` 发射 `bullet_data`"。


# ---------------------------------------------------------------------------
# 行为开关（第 16 轮新增）
# ---------------------------------------------------------------------------
##
## 每个植物用哪几套子系统，由**数据**声明，玩法脚本不认 plant id。
## 取值见下面的常量；未知的取值会被忽略（并在调试读数 / 警告里报告）。
##
## 命名约定（实现细节，但很重要）：**开关名 = `gameplay/plant_behaviors/` 下的文件名**。
## `gameplay/entities/plant.gd` 按开关名去 load 同名脚本，因此"加一个新行为" =
## 加一个 `.gd` + 在 `.tres` 里写上它的名字，**不需要改任何分派代码**。
##
## 第 17 轮把第 16 轮的 4 个开关精简/改名为 3 个：
##   `area_effect` + `contact_trigger` + `eaten_trigger`（"三套各管一种触发时机"）
##   -> `explode_on_contact`（碰到敌人才炸）+ `pre_cast`（前摇）；
##   而"被啃死也要炸"由**亡语**统一负责，不再需要一个专门的开关
##   （业主要求：亡语对**任何**死因都生效）。
@export var behaviors: Array[StringName] = []

## 平射攻击：按 `attack_interval_cs` 发射 `bullet_data`
## （`gameplay/plant_behaviors/line_attack.gd`）。
##
## ⚠ 本行为**只负责发射**，看到的是"我该发子弹了"；
##   伤害与命中效应全在子弹里（业主第 17 轮确立的职责划分）。
##   因此豌豆射手与寒冰射手的这个开关完全一样，区别只在 `bullet_data`。
const BEHAVIOR_LINE_ATTACK := &"line_attack"
## 有敌人进入**爆炸范围**时触发（`gameplay/plant_behaviors/explode_on_contact.gd`）。
##
## 与 `pre_cast` 配合使用：本开关决定"什么时候算被触发"，
## 触发后由 `pre_cast` 走前摇、再由亡语炸开（土豆地雷 / 冰冻生菜）。
##
## 判定用的是**爆炸效应本身的几何范围**（矩形 / 圆形），不是格子近似。
const BEHAVIOR_EXPLODE_ON_CONTACT := &"explode_on_contact"
## **前摇**：收到"要出手了"的信号后，先等 `pre_cast_cs` 厘秒再真的出手
## （`gameplay/plant_behaviors/pre_cast.gd`）。
##
## 出手 = 杀死自己（`kill_self_on_pre_cast` 为 true 时），于是亡语被触发。
## 业主："短暂前摇（暂定为 0.5 秒）后杀死自身"。
const BEHAVIOR_PRE_CAST := &"pre_cast"

## 全部已知开关（校验 / 调试显示用）。
## **必须与 `gameplay/plant_behaviors/` 下的文件一一对应**——自测里有一条断言检查这件事。
const BEHAVIOR_TOKENS: Array[StringName] = [
	BEHAVIOR_LINE_ATTACK,
	BEHAVIOR_EXPLODE_ON_CONTACT,
	BEHAVIOR_PRE_CAST,
]

## 前摇结束后是否**杀死自己**（业主：土豆地雷与冰冻生菜都是"前摇后杀死自身"，
## 然后由亡语炸开）。false = 前摇结束后做别的事（将来可能的"蓄力攻击"）。
@export var kill_self_on_pre_cast: bool = true


# ---------------------------------------------------------------------------
# 阳光产出
# ---------------------------------------------------------------------------
##
## ⚠ 第 17 轮**按业主的新机制重做**，字段的语义变了，说明见下面每个字段。
##   旧机制的完整说明保留在 `core/sun_energy.gd` 的 `add_progress()` 注释里
##   （那段注释记录了"为什么第 16 轮曾经选它"），本文件不再展开。
##
## 旧字段 `sun_first_produce_immediate`（第一次是否等满一个周期）已被
## `sun_produce_initial_progress`（**从周期的哪个进度开始**）取代 ——
## 后者更通用：业主的缺省 0.5 表示"先补半格"，1 表示"种下立刻产一次"，
## 0 才是旧的"等满一整个周期"。




# ---------------------------------------------------------------------------
# 状态机与范围效果（土豆地雷 / 冰冻生菜）
# ---------------------------------------------------------------------------
##
## ⚠ 第 17 轮把"范围效果"从一组专用字段（`area_effect` / `freeze_duration_cs`
##   那一套）**重做成了通用的"爆炸效应"**，因为业主给出了爆炸的正式定义：
##     爆炸只持续一瞬；范围可以是圆形（指定半径）或矩形（指定宽、高）；
##     无论哪种都要指定中心。
##   现在一场爆炸的全部参数都写在 `on_death_effects` / `on_plant_effects` 里，
##   由 `core/effects.gd` 统一结算（那是唯一实现）。

## 从"种下"到"武装完成（准备好）"的延迟（**厘秒**）。
##
## 土豆地雷：**15 秒 = 1500**（业主第 17 轮明确："种下后处于准备状态，15 秒后准备完毕"）。
## 其他植物一般不需要武装，保持 0。
##
## ⚠ 这个延迟只表示"准备好"这一件事。**"碰到敌人后短暂前摇再自爆"是另一件事**，
##   用 `pre_cast_cs`（业主暂定 0.5 秒）。第 16 轮曾把两者混在一个字段里，
##   第 17 轮拆开了 —— 因为土豆地雷既有准备时间、又有前摇，是两个独立的计时。
@export var activation_delay_cs: int = 0

## 是否在**未被触发**的情况下也可以被"打成亡语"。
##
## 第 17 轮无需此字段：亡语对**任何**死因都生效（业主要求），
## 而"准备好之前可以被啃死"这件事天然成立（植物一直有生命值，3.1）。
## 保留注释是为了说明"这里曾经需要一个开关，但按新规则不需要了"。

## ── 亡语（deathrattle）────────────────────────────────────
##
## 业主：**当一个生物因任何原因死亡时，其亡语效果会被触发。**
## 因此本字段在 `gameplay/entities/plant.gd` 的 `_die()` 里被结算，
## **对"被啃死""被打死""自己自爆"完全一样**。
##
## 每项形如：
##   {"type": "explosion", "shape": 0, "center": 0,
##    "width_px": 48.0, "height_px": 32.0, "radius_px": 0.0,
##    "damage": 1800, "damage_type": &"explosion", "resistance_penetration": 0,
##    "statuses": [{"condition": &"chilled", "duration_cs": 1200}]}
## 取值含义见 `core/effects.gd`（形状 / 中心的枚举与结算都在那边）。
@export var on_death_effects: Array[Dictionary] = []

## ── 种下即生效的效应（冰冻生菜按下述规则其实走"碰到敌人才自爆"）──
##
## 与 `on_death_effects` 同构，但是"种下的瞬间立刻结算一次"，
## 用于"种下就炸"的植物（将来的樱桃炸弹）。冰冻生菜**不用**它。
@export var on_plant_effects: Array[Dictionary] = []

## ── 触发方式（`explode_on_contact` 行为）────────────────────
##
## "有敌人进入爆炸范围"是触发条件。范围的几何形状**直接取自爆炸效应本身**
## （矩形 / 圆形），因此这里不再有"格距"这种近似参数 ——
## 第 16 轮那套 `area_radius_cells` 是"用格子近似范围"，现在有了正式的范围定义，
## 近似没有必要，而且它曾经因为语义歧义让土豆地雷完全失效（见 16.15 ④）。
##
## `contact_cells` 保留为**兜底**：当植物没有配置任何爆炸效应时（数据还没写好），
## 用"同行前方 N 格内有敌人"这种粗糙判定也能让它工作。
@export var contact_cells: int = 1

## 是否只对**同一行**的敌人生效（在爆炸的几何判定之上再取一次交集）。
## 缺省 false：爆炸是**范围**效果，本来就该跨行（冰冻生菜的 48x32 矩形会碰到上下行）。
@export var area_same_row_only: bool = false


# ---------------------------------------------------------------------------
# 阳光产出（第 17 轮按业主的新机制重做）
# ---------------------------------------------------------------------------
##
## ── 机制（业主第 17 轮明确）────────────────────────────────
##   > 本作中的阳光生产是**直接增加阳光**……我认为只需要设计"每次生产的阳光数量"
##   > （int）这一个数值就好。
##   > 向日葵的生产应当被改成：一个完整的生产周期是 15 秒。每次生产 1 阳光。
##   > 一株向日葵……在被种下后不从这个周期的 0 开始计时，而是从一定进度开始计时
##   > （缺省值为 0.5）。这意味着……第一次被种下后的 7.5 秒生产一次阳光，
##   > 之后每隔 15 秒生产一次阳光。
##
##   因此：`sun_produce_amount` 现在就是"**每次生产几阳光**"（不再是"进度点数"）。
##
## ── 旧机制的去向（业主明确要求"先不让任何东西可以使用它"）────
##   第 16 轮的"往阳光进度条里加进度"（`core/sun_energy.gd` 的 `add_progress()`）
##   **保留但无人使用**（本字段不再驱动它）。旧机制没有被删除，
##   只是没有任何植物再调用它；将来若要用，只需要在新行为里接上。

## **每次生产多少阳光**（业主："直接直观地指定……每次生产多少阳光"）。
## 0 = 不生产阳光。将来的阳光菇会把它从 1 改成 2（长大了）。
@export var sun_produce_amount: int = 0
## 一个**完整生产周期**的长度（**厘秒**）。向日葵 = 1500（15 秒）。
@export var sun_produce_interval_cs: int = 0
## **第一次生产时，周期已经走过了多少**（比例 0 ~ 1）。
##
## 业主第 17 轮：**缺省 0.5**，即种下后先补半格进度，
## 于是向日葵种下后 **7.5 秒**产出第一次阳光，之后每 15 秒一次。
##
## 0 = 从周期的起点开始（要等满一整个周期，第 16 轮的行为）；
## 1 = 种下即立刻生产一次。
@export_range(0.0, 1.0, 0.01) var sun_produce_initial_progress: float = 0.5


# ---------------------------------------------------------------------------
# 预留字段（13 节要求留接口，本期不实现）
# ---------------------------------------------------------------------------

## 分段外观（3.7 的通用机制）：生命值阈值 -> 外观。
## 具体结构等做该机制时定稿（路线图 D7），本期只留字段。
@export var segments: Array[Dictionary] = []

## 叶绿素 plant food 效果（13 节：数据与接口位置）。本期恒为 null。
@export var plant_food_effect: Resource = null


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 该植物是否声明了某个行为开关
func has_behavior(token: StringName) -> bool:
	return behaviors.has(token)


## 攻击是否"配置完整"。
##
## 判据（第 17 轮改）：有攻击形态、有攻击间隔、并且**有子弹**。
## 第 16 轮的判据是"有伤害 / 伤害类型"——那两个字段已经搬到子弹里了
## （业主：植物不覆写子弹的伤害，子弹自己定义伤害）。
func has_attack() -> bool:
	return attack_form != 0 and attack_interval_cs > 0 and bullet_data != null


## 这个植物有"武装状态"吗（未准备好时不会被触发）
func has_arming() -> bool:
	return activation_delay_cs > 0


## 有亡语效果吗（死亡时会结算 `on_death_effects`）
func has_on_death_effects() -> bool:
	return not on_death_effects.is_empty()


## 种下即生效的效应吗
func has_on_plant_effects() -> bool:
	return not on_plant_effects.is_empty()


## 有前摇吗（碰到敌人后先等一会儿再出手）
func has_pre_cast() -> bool:
	return pre_cast_cs > 0


## 会产出阳光吗
func produces_sun() -> bool:
	return sun_produce_amount > 0 and sun_produce_interval_cs > 0


## 调试显示用的一句话描述
func describe_behavior() -> String:
	var parts := PackedStringArray()
	if has_behavior(BEHAVIOR_LINE_ATTACK):
		parts.append("line_attack x%d/%dcs->%s" % [
			attack_burst_count, attack_interval_cs,
			str(bullet_data.id) if bullet_data != null else "NO_BULLET"])
	if produces_sun():
		parts.append("sun +%d/%dcs start=%.2f" % [
			sun_produce_amount, sun_produce_interval_cs, sun_produce_initial_progress])
	if has_arming():
		parts.append("arm %dcs" % activation_delay_cs)
	if has_pre_cast():
		parts.append("pre_cast %dcs" % pre_cast_cs)
	if has_on_plant_effects():
		parts.append("on_plant x%d" % on_plant_effects.size())
	if has_on_death_effects():
		parts.append("on_death(亡语) x%d" % on_death_effects.size())
	if parts.is_empty():
		return "none"
	return ",".join(parts)
