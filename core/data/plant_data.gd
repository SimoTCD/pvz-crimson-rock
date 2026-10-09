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
@export var cooldown_cs: int = 750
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
## 伤害类型（**不是**攻击形态），取值见 `core/damage_types.gd`；空 = 无攻击
@export var damage_type: StringName = &""
## 每次攻击的伤害值
@export var damage: int = 0
## 攻击间隔（**厘秒**）。含义是"两轮攻击之间"的间隔，见 `attack_burst_gap_cs`。
@export var attack_interval_cs: int = 0
## **抗性穿透**：攻击时把目标的对应类型抗性削减这么多（第 13 轮新增）。
## 只对 `damage_type` 那一种类型生效；结算公式见 core/damage.gd
@export var resistance_penetration: int = 0

## ── 一次攻击打出几发（第 16 轮新增）────────────────────────
## 为什么不写成"双发射手专用代码"：12.4 要求攻击形态可复用，而"连发几颗"是所有
## 平射植物都可能有的属性（原版还有三发射手、机枪射手）。1 = 单发；2 = 双发射手。
@export var attack_burst_count: int = 1
## 连发时**每发之间**的间隔（厘秒）。
@export var attack_burst_gap_cs: int = 0

## ── 子弹的外观与飞行（第 16 轮新增）────────────────────────
## 子弹没有自己的数据资源（它只是一个"飞行中的伤害包"），尺寸与速度因此挂在发射者身上。
## 子弹尺寸（虚拟像素；`core/game_constants.gd` 的类别预设是 6x6）
@export var projectile_size: Vector2 = Vector2(6, 6)
## 子弹飞行速度（**虚拟像素 / 厘秒**，与僵尸移动同单位，见 4.8）。
## 0 = 用 `gameplay/entities/projectile.gd` 的缺省速度。
@export var projectile_speed_px_per_cs: float = 0.0


# ---------------------------------------------------------------------------
# 行为开关（第 16 轮新增）
# ---------------------------------------------------------------------------
##
## 每个植物用哪几套子系统，由**数据**声明，玩法脚本不认 plant id。
## 取值见下面 4 个常量；未知的取值会被忽略（并在调试读数 / 警告里报告）。
##
## 命名约定（实现细节，但很重要）：**开关名 = `gameplay/plant_behaviors/` 下的文件名**。
## `gameplay/entities/plant.gd` 按开关名去 load 同名脚本，因此"加一个新行为" =
## 加一个 `.gd` + 在 `.tres` 里写上它的名字，**不需要改任何分派代码**。
##
## 这样做的理由：`plant.gd` 只负责"按开关装配子系统"，
## 加一株"会平射的植物"只需要在 `.tres` 里写 `line_attack`，不用碰代码。
@export var behaviors: Array[StringName] = []

## 平射攻击：按 `attack_interval_cs` 发射子弹（`gameplay/plant_behaviors/line_attack.gd`）。
## 需要同时配 `attack_form = straight` 与 `damage_type` / `damage` 才有意义。
const BEHAVIOR_LINE_ATTACK := &"line_attack"
## 延迟后对范围生效（`gameplay/plant_behaviors/area_effect.gd`）：
## 种下后经过 `activation_delay_cs`，按 `area_effect` 对 `area_radius_cells` 格内的僵尸
## 造成伤害 / 冻结，然后按 `area_consumes_self` 决定是否自毁。
## **本开关同时意味着"这个植物有武装状态"**：`activation_delay_cs > 0` 时，
## 在这段时间里它 `armed = false`（土豆地雷未武装时不会被"碰到"触发）。
const BEHAVIOR_AREA_EFFECT := &"area_effect"
## 同行的僵尸靠近时触发（`gameplay/plant_behaviors/contact_trigger.gd`）：
## 前方 `contact_cells` 格内出现僵尸就调用 `trigger_area_effect()`（土豆地雷）。
const BEHAVIOR_CONTACT_TRIGGER := &"contact_trigger"
## 被啃食时触发（`gameplay/plant_behaviors/eaten_trigger.gd`）：
## 僵尸每咬一口都会调一次 `take_eaten()`；由本模块决定"咬哪一口才算触发"
## （见 `eaten_trigger_on_damage` / `eaten_trigger_on_death`）。
const BEHAVIOR_EATEN_TRIGGER := &"eaten_trigger"

## 全部已知开关（校验 / 调试显示用）。
## **必须与 `gameplay/plant_behaviors/` 下的文件一一对应**——自测里有一条断言检查这件事。
const BEHAVIOR_TOKENS: Array[StringName] = [
	BEHAVIOR_LINE_ATTACK,
	BEHAVIOR_AREA_EFFECT,
	BEHAVIOR_CONTACT_TRIGGER,
	BEHAVIOR_EATEN_TRIGGER,
]


# ---------------------------------------------------------------------------
# 阳光产出（向日葵，第 16 轮实现）
# ---------------------------------------------------------------------------
##
## ⚠ **机制仍然是未定事项**（路线图 D5 / 14.2 第 7 项）。第 16 轮按业主的指示
##   "先按原版 PvZ 的经典行为做一版"，并**改造进本作的能量条机制**（见 4.2）：
##
##   本作取消了"场上掉落阳光实体 + 玩家手动点击收集"。向日葵因此走
##   **直接加阳光进度**这条路（`core/sun_energy.gd` 的 `add_progress()`），
##   而不是直接 `sun += n`。这样做的好处（也是选它的理由）：
##     1. **不必引入新单位**：本作阳光的价值是 1，原版的一次产出是 25，
##        直接加 1 会让向日葵的输出被压缩成 1/25；改成"加进度"就可以用
##        "25 点进度"精确表达原版那一次的份量；
##     2. **与 4.9 一致**：进度满了自动 `progress -= progress_max` 并 `sun += 1`，
##        溢出结转、重新摇上限，全部由既有系统处理，向日葵不碰 `sun`；
##     3. **速率影响自动生效**：将来"夜晚速率 0"时，向日葵照样能产阳光
##        （它给的是进度，不乘速率），这与原版"夜晚向日葵仍然有用"一致。
##
##   另一条被否掉的路：直接 `sun += 1`（每个植物自带一个"多久给 1 个阳光"的计时器）。
##   被否的原因：它绕过了 4.4 的"上限永远是速率的整数倍"这一关键性质，
##   会让"夜晚阳光速率 0"的关卡里向日葵变成唯一的阳光来源，
##   从而把关卡难度完全交给向日葵的数值来定——那是一个独立的设计决定，
##   不该由实现顺手决定。已登记为待业主确认（见 16.15）。
##
## 数值换算（业主 14.2 第 7 项待确认）：原版 PvZ2 向日葵 = 每 24 秒产出 25 阳光。
## 本作取 **`sun_produce_amount` = 25 点进度**、**`sun_produce_interval_cs` = 2400**（24 秒）。
## 在缺省的白天速率 +4/厘秒 下，这相当于每轮把进度条推进 25 点
## （= 自然增长 6.25 秒的份量）。

## 每次产出往阳光进度里加多少点。0 = 不产阳光。
@export var sun_produce_amount: int = 0
## 产出间隔（**厘秒**）。0 = 不产阳光。
@export var sun_produce_interval_cs: int = 0
## **第一次**产出是否要等一个完整间隔。
##
## 原版 PvZ 里向日葵种下后要等一个完整周期才产第一次阳光；本作先保持原版行为
## （true）。若业主希望向日葵"种下就能立刻回本"，把这里改成 false 即可。
@export var sun_first_produce_immediate: bool = false


# ---------------------------------------------------------------------------
# 状态机与范围效果（土豆地雷 / 冰冻生菜，第 16 轮新增）
# ---------------------------------------------------------------------------
##
## ⚠ 具体状态与触发方式仍是未定事项（14.2 第 10 / 11 项）。第 16 轮按业主的指示
##   "先按原版 PvZ 的经典行为做一版"，并把"哪些是参照原版、哪些是本作待定"
##   写在每个 `.tres` 的 `design_note` 里。

## 从"种下"到"首次生效 / 武装完成"的延迟（**厘秒**）。
##
## 两个用途，同名的理由见下：
##   - `area_effect` 行为用它做"种下后多久生效"：土豆地雷 1400（14 秒）、
##     冰冻生菜 0（种下即生效）；
##   - 同一个值也被 `contact_trigger` 用作"武装耗时"（原版土豆地雷的"从土里钻出来"）。
##
## 为什么让两者共用：原版土豆地雷的"钻出来"与"可以引爆"本来就是同一件事的两面
## （它钻出来就是为了能炸）。若将来需要两者不等（例如"钻出来很快、但还要再等一会儿
## 才真正能炸"），拆成两个字段即可。
@export var activation_delay_cs: int = 0

## 范围效果允许的**格距**（上下左右 + 斜角，跨行；第 16 轮定稿）。
##
## 命中条件：`max(|Δ列|, |Δ行|) <= max(1, area_radius_cells)`
##
##   0 或 1 -> **3x3**（自己这一格 + 周围一圈）—— 这是下限，见下
##   2      -> 5x5
##
## ⚠ **下限是 1，不是 0**：地雷 / 生菜这类"踩上去才炸"的植物，至少要打到紧挨着
##   自己那一格。因为僵尸的判定用的是**前缘**（见 `gameplay/entities/zombie.gd`），
##   它的身体中心几乎总在相邻格，所以"只打自己这一格"实战里等于"永远打不到东西"。
##   这个坑被无头自测抓到过两次（先写成 `<= N` 导致地雷无效，后写成 `<= N+1`
##   导致 3x3 变成 5x5），最终定成现在这条规则。
##
## 土豆地雷 = 1（3x3），冰冻生菜 = 1（3x3，跨行）。
@export var area_radius_cells: int = 0

## **范围效果**：生效时做什么。取值见下面 4 个常量。
## ⚠ 顺序不能改（`.tres` 存序号）：0 = 无，1 = 造成伤害，2 = 冻结，3 = 两者都做。
@export_enum("none", "damage", "freeze", "damage_and_freeze") var area_effect: int = 0
const AREA_EFFECT_NONE := 0
const AREA_EFFECT_DAMAGE := 1
const AREA_EFFECT_FREEZE := 2
const AREA_EFFECT_DAMAGE_AND_FREEZE := 3

## 生效后是否**自己消失**（土豆地雷 true、冰冻生菜 true）。
@export var area_consumes_self: bool = false

## 是否只对**同一行**的僵尸生效。
##
## 原版行为（这是"参照原版"的一部分）：土豆地雷只炸自己这一行的那一格，
## 冰冻生菜冻结的是**周围 3x3 区域**（跨行）。因此两者都保持 false：
##   土豆地雷靠 `area_radius_cells = 0` 已经只剩自己这一格；
##   冰冻生菜本来就要跨行。
## 想改成"只打同一行"就把它设成 true（会自动与半径取交集）。
@export var area_same_row_only: bool = false

## 范围效果里的**冻结**持续多久（**厘秒**）。0 = 不做冻结。
@export var freeze_duration_cs: int = 0

## ── 被啃食时触发的时机（`eaten_trigger` 行为，冰冻生菜）──────
## 原版冰冻生菜：**被僵尸咬到的瞬间**就把对方冻住。因此缺省是"咬到就触发"。
## 两个开关都保留是因为"被吃时/被吃死后触发"是两种不同的设计
## （例如将来的"爆炸坚果"是**被吃掉后**才炸），实现时不必改代码。
@export var eaten_trigger_on_damage: bool = true
## 被啃**死**时是否也触发（若上面已经为 true，这一项没有额外作用，只是显式表达）
@export var eaten_trigger_on_death: bool = true

## ── `contact_trigger` 行为（土豆地雷）──────────────────────
## 触发条件：同一行**前方 `contact_cells` 格**内出现活着的僵尸。
## 1 = 只认正前方那一格（原版土豆地雷的判据）。
@export var contact_cells: int = 1

## ── 攻击（平射子弹）附加的状态 ─────────────────────────────
## 0 = 无，1 = 寒冷，2 = 冻结。取值见 `core/entity_status.gd`。
## ⚠ 顺序不能改：与 `EntityStatus` 的 { NONE, CHILLED, FROZEN } 一致。
@export_enum("none", "chilled", "frozen") var projectile_status: int = 0
## 附加状态的持续时间（**厘秒**）。0 = 只造成伤害、不附加状态。
@export var projectile_status_duration_cs: int = 0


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


## 攻击是否"配置完整"（有形态、有类型、有伤害）。
##
## 用途：区分"配错了"与"故意不做攻击"。缺任何一项都返回 false，
## 并且**不会**被当成错误（向日葵就是合法的"没有攻击"）。
func has_attack() -> bool:
	return attack_form != 0 and damage_type != &"" and damage > 0


## 会对范围造成效果吗（`area_effect` 配好了）
func has_area_effect() -> bool:
	return area_effect != AREA_EFFECT_NONE


## 这个植物有"武装状态"吗（未武装时 `contact_trigger` 不触发）
func has_arming() -> bool:
	return activation_delay_cs > 0


## 调试显示用的一句话描述
func describe_behavior() -> String:
	var parts := PackedStringArray()
	if has_behavior(BEHAVIOR_LINE_ATTACK):
		parts.append("line_attack x%d/%dcs" % [attack_burst_count, attack_interval_cs])
	if sun_produce_amount > 0 and sun_produce_interval_cs > 0:
		parts.append("sun +%d/%dcs" % [sun_produce_amount, sun_produce_interval_cs])
	if has_arming():
		parts.append("arm %dcs" % activation_delay_cs)
	if has_area_effect():
		parts.append("area r=%d effect=%d freeze=%dcs" % [
			area_radius_cells, area_effect, freeze_duration_cs])
	if parts.is_empty():
		return "none"
	return ",".join(parts)
