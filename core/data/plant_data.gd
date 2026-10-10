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
## **开局时这个冷却已经走过了多少**（0.0 ~ 1.0，第 18 轮新增）。
##
## 业主原话：*"游戏开始时，并不是所有植物都是冷却完成的状态。所有的植物都应该拥有
## 一个新的浮点数变量（缺省值为 0.0），那就是目前已经冷却到的程度。例如 0.5 代表
## 从一半的时间开始冷却，1.0 代表游戏开始时就已经是冷却好的，0.0 代表游戏开始时
## 需要经历一个完整的冷却周期。"*
##
##   0.0 = 开局后要等**一整个**冷却周期（缺省）
##   0.5 = 开局时已经走了一半
##   1.0 = 开局就**可以种**
##
## 现在的覆写：向日葵 1.0；坚果墙 / 冰冻生菜 / 土豆地雷 0.5。
@export_range(0.0, 1.0, 0.01) var cooldown_initial_progress: float = 0.0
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
## **第一次攻击的延迟**（单位 = **攻击周期的个数**，缺省 0.5，第 25 轮新增）。
##
## ── 业主的规格（原文）────────────────────────────────────────
##   *"我预期新增一个变量（缺省值为 0.5）用来控制所有射手、投手等「周期性发动攻击」的
##   植物在检测到敌人进入攻击范围后要间隔多久个攻击周期才会攻击这个敌人。
##   卷心菜投手和豌豆射手都使用这个缺省值。"*
##
## ── 它管的是哪一段时间 ──────────────────────────────────────
##   植物从"**这一帧还没有可打的敌人**"变成"**检测到敌人进入攻击范围**"的那一刻起，
##   要先等 `first_attack_delay_cycles × attack_interval_cs` 才发出**这一轮**的第一颗；
##   这一轮打完之后，后续各轮照旧走整整一个 `attack_interval_cs`。
##
##   0.5（缺省）= 检测到敌人后等**半个攻击周期**（豌豆射手 150 厘秒 -> 75 厘秒；
##                卷心菜投手 300 厘秒 -> 150 厘秒）
##   0.0        = 一进范围就立刻出手（**原版 PvZ 的手感**）
##   1.0        = 与"种下就等一整个周期"等价（第 21~24 轮的行为）
##
## ⚠ 它**不是**"开局冷却"：`cooldown_initial_progress` 管的是"卡牌能不能种"，
##   本字段管的是"种下去之后，敌人一进范围要等多久才打第一下"。两者互不相干。
## ⚠ 它**只**影响"第一次"，不会让植物打得更快（后续仍是一个完整周期）。
##
## 实现落在 `gameplay/plant_behaviors/projectile_attack.gd` 的
## `_arm_first_attack_cooldown()`（"没有敌人时"的那条分支装的就是它）。
@export var first_attack_delay_cycles: float = 0.5
## **前摇**（厘秒）：从"决定要出手"到"真的出手"之间的固定延迟。
##
##   土豆地雷 / 冰冻生菜用它做"碰到敌人后短暂前摇再自爆"（业主定为 0.5 秒 = 50 厘秒）。
##   0 = 没有前摇。
@export var pre_cast_cs: int = 0

## ── 一次攻击打出几发（第 21 轮起**由 `projectile_attack` 接管**）──
##
## 这两个字段是**兼容保留**的旧写法（第 16 轮引入）。第 21 轮把它们的内容搬进了
## `projectile_attack`，因为"每方向几颗 / 每颗间隔多久"必须**逐方向**表达
## （双向射手：向前 1 颗、向后 2 颗）。
##
## ⚠ 现在的读取顺序是：`projectile_attack` 里有没有写 → 没写才回退到这两个字段。
##   新数据请一律写 `projectile_attack`；这两个字段只为不破坏既有 `.tres` 而留着。
@export var attack_burst_count: int = 1
## 连发时**每发之间**的间隔（厘秒）。同上，兼容保留。
@export var attack_burst_gap_cs: int = 0

## **这个植物怎么发射子弹**（第 21 轮新增；业主："植物自己定义自己发射什么子弹"）。
##
## ── 为什么要有它（业主第 21 轮的原话）────────────────────────
##   *"我希望的是，植物自己定义自己发射什么子弹（缺省为豌豆）。对于发射子弹的植物，
##   以下内容（但不限于以下内容）我预期为应当由这个植物本身去定义：这个植物多久发射
##   一次子弹 / 这个植物发射的子弹是什么 / 子弹发射的形式 / 如果是平射：{一共朝几个方向
##   发射子弹，分别是什么方向。如果方向为多个方向，是否分别为多个方向分别侦测敌人。
##   每次朝每个方向分别发射几颗子弹，如果为 2 颗或以上，那么每颗子弹的发射间隔是多少。
##   子弹的速度（每次发射的所有子弹共用一个速度即可）。} / 如果是投掷：{一次锁定几个
##   落点（落点可以是一个敌人，也可以是地面上的一点）投掷子弹。如果有不止一个攻击范围，
##   是否为每个攻击范围分别侦测敌人。每次朝每个落点分别投掷几颗子弹，如果为 2 颗或以上，
##   那么每颗子弹的投掷间隔是多少。子弹的横坐标初速度倍率（缺省值为 1），纵坐标初速度
##   倍率（缺省值为 1）。}"*
##
## ── 为什么用"两种形态的结构"而不是一棵通用树 ─────────────────
##   平射与投掷的**概念不同**（方向 vs 落点、速度 vs 两个初速度倍率），
##   硬塞进一个结构会逼出很多"只在某形态下有意义"的字段。
##   因此按 `attack_form` 选择读哪一份 —— 这也正是 `attack_form` 字段的用途。
##   缺省值都是"最朴素的那一种"（向前 1 个方向、每方向 1 颗、间隔 0、速度倍率 1），
##   所以**不写这个字段的植物 = 现在的豌豆射手**，不必为每株植物重复一遍。
##
## 顶层键（两种形态共用）：
##   mode(int)        取值见 `core/attack_form.gd`（`straight` / `lob`）
##   bullet(Resource) **发射哪颗子弹**。⚠ 留空时用 `BulletData.default_bullet()`
##                    （普通豌豆）—— 业主："缺省为豌豆"
##   speed_px_per_cs(float) 这个植物发射的子弹速度（每次发射的所有子弹共用一个）
##   start_offset_px(float) 发射点相对植物中心的偏移（沿发射方向；缺省会按体型算）
##
## 平射（`attack_form == straight`）额外读这些键：
##   detect_per_direction(bool) 是否**分别**为每个方向侦测敌人。缺省 true。
##      true  = 双向射手：前面有敌人就向前打、后面有敌人就向后打，各自独立
##      false = 星星果：只要**任意**方向能打到敌人，就同时朝所有方向发射
##   directions(Array[int]) 朝哪几个方向发射：+1 = 右（前）、-1 = 左（后）、
##      0 = 上、2 = 下。⚠ 本期只实现**水平**两个方向（+1 / -1）；
##      上下与斜向需要给子弹加"飞行角度"，属于未实现（见 16.20 的待办）。
##   shots_per_direction(Array[int]) **每个方向**每次发射几颗（缺省 1）
##   shot_gap_cs(Array[int]) **每个方向**每颗之间的间隔（厘秒；缺省 0 = 同一帧全部发出）
##
## 投掷（`attack_form == lob`）额外读这些键。**第 22 轮实现，第 23 轮整理语义**：
##   target_mode(int) 落点怎么来：0 = 锁定**敌人**（朝它的身体中心扔，缺省）、
##      1 = 落在**地面**的一点（取"默认落点距离"上的那一点）
##   locks_per_throw(int) 一次锁定几个落点（缺省 1）
##   detect_per_range(bool) 有不止一个攻击范围时，是否**分别为每个范围**侦测敌人
##   shots_per_lock(int) 每个落点投掷几颗（缺省 1）
##   shot_gap_cs(int) 每颗之间的投掷间隔（厘秒）
##   impact_haste(float) **命中快慢**（缺省 1.0，第 23 轮新增）：
##      > 1 = 更快命中（"力气更大 / 有推进药"）、< 1 = 更慢命中（"空气阻力更小"），
##      **落点始终精确**。见 `lob_impact_haste()` 与 `core/projectile_ballistics.gd`。
##   lead_moving_target(bool) 是否**预判**运动中的目标（缺省 true，第 23 轮新增）。
##      预判 = 朝"敌人届时会走到的位置"扔；两个取值都**不是追踪**。
##   throw_when_no_target(bool) 没有敌人时要不要也扔一颗（缺省 false）
##
##   ⚠ 第 22 轮的 `speed_x_multiplier` / `speed_y_multiplier` **已在第 24 轮删除**
##     （业主第 23 轮就已授权："我允许你将这两个变量删除"）。它们的语义完全被
##     `impact_haste` 覆盖，而第 24 轮同时把飞行时间改成了**常量**、
##     弧高改成**常量**，那两个"倍率"连落脚的算式都没有了。
##
##   公式与常量**只有一处实现**：`core/projectile_ballistics.gd`。
@export var projectile_attack: Dictionary = {}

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
## 见下面"行为开关"一节：`projectile_attack` 表示"按 `attack_interval_cs` 发射子弹"，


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
## （`gameplay/plant_behaviors/projectile_attack.gd`）。
##
## ⚠ 本行为**只负责发射**，看到的是"我该发子弹了"；
##   伤害与命中效应全在子弹里（业主第 17 轮确立的职责划分）。
##   因此豌豆射手与寒冰射手的这个开关完全一样，区别只在 `bullet_data`。
## `bullet()` 的缺省值要用到子弹类（缺省豌豆），见那里
const BulletData = preload("res://core/data/bullet_data.gd")
## 攻击形态的唯一清单（第 22 轮起本文件也用它做"调试描述"的分派，
## 免得把 `1` / `2` 这种序号散落在代码里）
const AttackForm = preload("res://core/attack_form.gd")

const BEHAVIOR_PROJECTILE_ATTACK := &"projectile_attack"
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
	BEHAVIOR_PROJECTILE_ATTACK,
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
## ⚠ **第 18 轮业主收紧了土豆地雷**：它在**没准备好**时死亡**不会**爆炸。
##   那不是一个"能不能被打死"的开关（它一直可以被啃死），
##   而是"亡语要不要等准备好"，见下面的 `deathrattle_requires_ready`。

## **亡语是否要求"已经准备好"**（第 18 轮新增）。
##
## 业主对土豆地雷的规定：
##   *"土豆地雷的功能（检测到爆炸范围内有敌人就自爆）和死亡效果（造成一次爆炸）
##     被预期为只会在土豆地雷已经准备完成的情况下才会生效。
##     土豆地雷在没有准备好的情况下死亡时不会爆炸。"*
##
## 缺省 false = 亡语对**任何**死因、**任何**时刻都生效（第 17 轮确立的"亡语"通则）。
## 只有明确要"没准备好就白死"的植物才把它设为 true。
##
## ⚠ 它只拦**亡语**。"检测到范围内有敌人就自爆"由 `explode_on_contact` 行为负责，
##   那个行为本来就会等 `armed`（见该脚本），两者配合起来正是业主的规格。
@export var deathrattle_requires_ready: bool = false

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
## 判据（第 21 轮改）：有攻击形态、有攻击间隔，并且**发射的子弹拿得到**
## （自己配了 `projectile_attack.bullet`，或者没有配但有 `bullet_data`，
## 或者两者都没有但缺省豌豆可用 —— 业主："缺省为豌豆"）。
func has_attack() -> bool:
	if attack_form == 0 or attack_interval_cs <= 0:
		return false
	return bullet() != null


## 这个植物实际发射的子弹（第 21 轮）。
##
## 读取顺序（业主："植物自己定义自己发射什么子弹（缺省为豌豆）"）：
##   1. `projectile_attack.bullet` —— 新写法，**推荐**
##   2. `bullet_data` —— 第 17~20 轮的写法，兼容保留
##   3. 都没有 -> 缺省豌豆（`BulletData.default_bullet()`）
func bullet() -> Resource:
	var configured = projectile_attack.get("bullet", null)
	if configured != null:
		return configured
	if bullet_data != null:
		return bullet_data
	return BulletData.default_bullet()


## 发射位置相对植物中心的偏移（沿发射方向，虚拟像素）。
## 缺省按体型算：从"植物外缘再往外 2 像素"发出，免得子弹一出生就压在植物身上。
func shot_offset_px() -> float:
	var configured: float = float(projectile_attack.get("start_offset_px", -1.0))
	if configured >= 0.0:
		return configured
	return box_size().x * 0.5 + 2.0


## 子弹速度（虚拟像素 / 厘秒）。`projectile_attack` 没写就用旧字段。
## ⚠ 这里必须写 `var configured: float = ...` 而不是 `:=`：
##   `Dictionary.get()` 返回 Variant，而本工程把"从 Variant 推断类型"视为错误 ——
##   第 21 轮实测的后果是**这一行整个失效、速度恒为 0**（子弹原地不动、永远飞不出去）。
##   凡是读 `projectile_attack` 的地方都要显式标类型。
func shot_speed_px_per_cs() -> float:
	var configured: float = float(projectile_attack.get("speed_px_per_cs", 0.0))
	if configured > 0.0:
		return configured
	return bullet_speed_px_per_cs


## 平射：朝哪几个方向发射（+1 = 右/前、-1 = 左/后）。缺省只有前方一个方向。
func line_directions() -> Array:
	var configured: Array = projectile_attack.get("directions", [])
	if configured.is_empty():
		return [1]
	return configured


## 平射：是否**分别**为每个方向侦测敌人（缺省 true）。
##
##   true  = 双向射手：前面有敌人就向前打、后面有敌人就向后打，互不牵连
##   false = 星星果：只要**任意**方向能打到敌人，就同时朝所有方向发射
func line_detect_per_direction() -> bool:
	return bool(projectile_attack.get("detect_per_direction", true))


## 平射：第 `index` 个方向每次发射几颗。
##
## 读取顺序：`projectile_attack.shots_per_direction[index]`
##   -> 旧字段 `attack_burst_count`（兼容第 16~20 轮的数据）
##   -> 1
func line_shots_for(index: int) -> int:
	var configured: Array = projectile_attack.get("shots_per_direction", [])
	if index >= 0 and index < configured.size():
		return maxi(1, int(configured[index]))
	if projectile_attack.has("shots_per_direction"):
		# 明确写了这个数组但这一项没写 -> 该方向不发（业主用它表达"某些方向不发射"）
		return 0
	return maxi(1, attack_burst_count)


## 平射：第 `index` 个方向每颗之间的间隔（厘秒）。
func line_shot_gap_for(index: int) -> int:
	var configured: Array = projectile_attack.get("shot_gap_cs", [])
	if index >= 0 and index < configured.size():
		return maxi(0, int(configured[index]))
	return maxi(0, attack_burst_gap_cs)


# ---------------------------------------------------------------------------
# 投掷（lob）的发射形式（第 22 轮实现；第 21 轮只声明了这些键）
# ---------------------------------------------------------------------------
##
## 与平射一样：**不写就是最朴素的那一种**，所以"只想向前方一个敌人投掷"的植物
## 只需要写 `bullet`，其余全部走缺省。
##
## ⚠ 与平射的"方向"对应，投掷的单位是"**落点**"：
##   `locks_per_throw` 个落点，每个落点 `shots_per_lock` 颗、每颗间隔 `shot_gap_cs`。
##   于是两种形态可以共用同一套"一轮齐射"的调度（见 `projectile_attack.gd`）。

## 落点怎么来：0 = 锁定**敌人**（朝着它的身体中心扔），1 = 落在**地面**上的一点。
## 缺省 0（"向前方的第一个敌人投掷"）。
func lob_target_mode() -> int:
	return int(projectile_attack.get("target_mode", 0))


## 一次锁定几个落点（缺省 1）。
func lob_locks_per_throw() -> int:
	return maxi(1, int(projectile_attack.get("locks_per_throw", 1)))


## 有不止一个攻击范围时，是否**分别为每个范围**侦测敌人（缺省 true）。
## 语义与平射的 `detect_per_direction` 完全对应。
func lob_detect_per_range() -> bool:
	return bool(projectile_attack.get("detect_per_range", true))


## 每个落点投掷几颗（缺省 1）。
func lob_shots_per_lock() -> int:
	return maxi(1, int(projectile_attack.get("shots_per_lock", 1)))


## 每个落点每颗之间的间隔（厘秒；缺省 0 = 同一帧全部发出）。
func lob_shot_gap() -> int:
	return maxi(0, int(projectile_attack.get("shot_gap_cs", 0)))


## **命中快慢**（第 23 轮新增，缺省 1.0）。
##
## 业主第 23 轮："我之所以提出两个倍率变量，单纯是希望「植物可以让自己投掷出的
## 子弹更快/更慢于通常地命中目标」……如果这两个倍率变量没有意义，我允许你将这两个
## 变量删除，然后替换成另一个变量，让子弹可以给玩家「受空气阻力更小的感觉」
## （比如通过更慢命中的方式）或者「力气更大的感觉」（比如通过更快命中的方式）……
## 无论如何，落点必须总是精确的。"
##
##   > 1 = **更快命中**（弧线按同样比例变紧 -> "力气大 / 有推进药"）
##   < 1 = **更慢命中**（弧线被拉长 -> "空气阻力小"）
##   = 1 = 平常速度（缺省）
##
## 它只作用在**飞行时间**上：弧顶高度不变，两个初速度与重力全部按新的飞行时间重算，
## 因此**落点始终精确**。算式与推导在 `core/projectile_ballistics.gd`。
##
## ⚠ 第 22 轮的 `speed_x_multiplier` / `speed_y_multiplier` 已在第 24 轮**删除**
##   （业主第 23 轮就授权了）。没有任何 `.tres` 用过它们，留着只会让
##   "到底听谁的"变成一个新的疑问。
func lob_impact_haste() -> float:
	return float(projectile_attack.get("impact_haste", 1.0))


## 投掷是否**预判运动中的目标**（提前量），缺省 true。
##
## true  = 朝着"敌人届时会走到的位置"扔（见 `projectile_ballistics.lead_point()`）
## false = 朝敌人**当前**位置扔（近距离、慢速目标下两者几乎一样，自测用来对照）
##
## ⚠ 两者都**不是追踪**：落点在发出的那一刻算一次，之后与目标的移动无关
##   （原版："飞行路径在发出时就确定了"）。
func lob_leads_moving_target() -> bool:
	return bool(projectile_attack.get("lead_moving_target", true))


## 没有敌人时要不要也扔一颗（缺省 false = 与平射一致："有敌人才出手"）。
## 写了它就会朝 `core/projectile_ballistics.gd` 的默认落点扔（演示 / 将来的迫击炮用）。
func lob_throws_without_target() -> bool:
	return bool(projectile_attack.get("throw_when_no_target", false))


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
	if has_behavior(BEHAVIOR_PROJECTILE_ATTACK) and attack_form == AttackForm.STRAIGHT:
		# ⚠ 用 `bullet()` 而不是旧字段 `bullet_data`：第 21 轮起子弹写在
		#   `projectile_attack.bullet` 里，只读旧字段会让调试读数显示成 NO_BULLET。
		var straight_count: int = line_shots_for(0)
		parts.append("projectile_attack x%d/%dcs dirs=%s -> %s" % [
			straight_count, attack_interval_cs, str(line_directions()),
			str(bullet().id) if bullet() != null else "NO_BULLET"])
	if has_behavior(BEHAVIOR_PROJECTILE_ATTACK) and attack_form == AttackForm.LOB:
		# 投掷（第 22 轮）：把"落点怎么来 + 倍率"读出来，免得调试时只看到一个空字典
		var target := "enemy" if lob_target_mode() == 0 else "ground"
		parts.append("lob %d lock x%d shot gap=%dcs %s haste=%.2f lead=%s -> %s" % [
			lob_locks_per_throw(), lob_shots_per_lock(), lob_shot_gap(), target,
			lob_impact_haste(), str(lob_leads_moving_target()),
			str(bullet().id) if bullet() != null else "NO_BULLET"])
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
