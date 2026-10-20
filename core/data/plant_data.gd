extends "res://core/data/entity_data.gd"

## 植物类型的唯一清单（第 34 轮）。
##
## ⚠ **它必须声明在文件最前面**：下面的 `@export var plant_type` 与
##   `@export var free_planting` 的**缺省值**直接引用它的常量，
##   而那些缺省值在脚本初始化时就要算出来。
const PlantTypes = preload("res://core/plant_types.gd")

## 冷却时间的**常量表**（第 35 轮）。
##
## 与 `PlantTypes` 同理，它必须声明在最前面：下面的 `cooldown_cs` 缺省值直接引用它。
const Cooldowns = preload("res://core/cooldowns.gd")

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
# 植物类型（第 34 轮新增；它取代了第 13~33 轮的 `card_plantable`）
# ---------------------------------------------------------------------------
##
## 三种类型、各自的底色、以及"能不能被携带 / 要不要受冷却与次数限制"的
## 设计原则全部在 `core/plant_types.gd`。本字段只负责**这一株是哪一类**。
##
## 业主第 34 轮：*"现有的植物就可以轻易地被改动类型（比如目前的双发射手就应该是
## 融合植物，但之后如果我需要，我可以随时把他改成普通植物）"*——
## 因此它是数据上的一个词，改类型只改 `.tres`，没有任何代码分支认识具体植物。

## 植物类型（`core/plant_types.gd` 的记号：`&"ordinary"` / `&"fusional"` / `&"special"`）。
## 缺省 = **普通植物**（不写它的植物就是普通植物，行为与第 33 轮之前一致）。
@export_custom(PROPERTY_HINT_ENUM, "ordinary,fusional,special") var plant_type: StringName = PlantTypes.ORDINARY


# ---------------------------------------------------------------------------
# 种植（阳光、叶绿素、冷却、每关次数）
# ---------------------------------------------------------------------------

## **阳光消耗**（4.1：本作阳光价值为 1，不是原版 PvZ 的 25）。
## 缺省 0 = **不消耗阳光**（各植物的消耗差异很大，没有共同值，必须在资源里写）。
##
## ⚠ **第 34 轮从 `cost` 改名为 `sun_cost`**（业主：*"这可能意味着你需要把目前的植物的
## `cost` 变量安全地更名为 `sun_cost`。"*）。理由与叶绿素有关：现在有两种资源，
## 一个叫 `cost` 的字段没法说清"它花的是哪一种"。
##
## ⚠ "0 阳光"现在是**合法**的（樱桃炸弹只花叶绿素、不花阳光），
##   因此"这个植物数据有效吗"不再看这一个字段，而是看
##   `is_valid_for_planting()`（阳光与叶绿素至少有一种大于 0）。
@export var sun_cost: int = 0
## **叶绿素消耗**（第 34 轮新增）。
##
## 业主：奇兵植物"仅叶绿素"——而按他给的同一条原则，**技术上一个植物可以两种都要**：
## *"如果你为一个普通植物既指定阳光消耗又指定叶绿素消耗，那么它就又需要消耗指定数量的
## 阳光，又需要消耗指定数量的叶绿素来种植。"*
## 因此这里只读数值，不做任何"类型必须只花某一种"的判断。
##
## 缺省 0 = 不消耗叶绿素。
@export var plant_food_cost: int = 0
## 种植冷却（**厘秒**；1 物理步 = 1 厘秒，见 4.8）。
##
## ── ⚠ 第 34 轮：缺省值从 **500** 改成 **0** ────────────────────
##   业主：*"冷却时间如果不显式填写，那么默认值为 0。……为 0 的冷却时间代表
##   不受冷却时间的限制。"*
##
##   ⚠ **既有植物里凡是没有显式写冷却、而又期望"5 秒冷却"的，都已在第 34 轮
##     的 `.tres` 里补上冷却值**（豌豆射手 / 双发射手 / 寒冰射手 / 向日葵 /
##     卷心菜投手 / 星星果 / 三线射手）—— 也就是说那次改的是**缺省值**，
##     不是任何一株既有植物的实际冷却（安全迁移，见 16.34）。
##
## ── ⚠ 第 35 轮：可以写**数字**，也可以写**常量名** ──────────────
##   业主：*"冷却时间既可以填写一个既定的数值（以厘秒为单位）来支持自定义的
##   冷却时间，也可以填写一个字符串（若如此做，使用这个字符串对应的常量）来使用
##   通过设计原则预定义的常量……这样未来如果要大改游戏节奏，那么只需要修改
##   这个常量的定义，不需要把每个植物都重新改一遍。"*
##
##     `cooldown_cs = 750`      自定义节奏：就用 750 厘秒
##     `cooldown_cs = &"fast"`  **推荐**：用 `core/cooldowns.gd` 里的 FAST
##
##   五个常量：`none` = 0（不受冷却限制）/ `fast` = 500 / `medium` = 1000 /
##   `slow` = 2000 / `very_slow` = 4000。**唯一真值表**在 `core/cooldowns.gd`，
##   本字段只是"哪一档"。
##
##   ⚠ 字段类型是 `Variant`（**有意如此**）：只有它才能同时装下数字与字符串。
##     读取一律走 `resolved_cooldown_cs()`，**不要**直接读这个字段
##     （直接读会拿到 `StringName`，比较大小会直接报错）。
@export_custom(PROPERTY_HINT_ENUM, "none,fast,medium,slow,very_slow") var cooldown_cs: Variant = Cooldowns.DEFAULT_TOKEN


## **实际生效的冷却**（厘秒；0 = 不受冷却限制）。
##
## 本工程里"读冷却"的地方**只有这一个入口**（`Planting` 的三处、调试读数、`--verify`）：
## 于是"数字 / 常量名"的差别只在这个函数里被消化一次，
## 玩法代码看到的一律是整数厘秒（第 35 轮）。
func resolved_cooldown_cs() -> int:
	return Cooldowns.resolve(cooldown_cs)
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
## 现在的覆写：向日葵 1.0；坚果墙 / 冰冻生菜 / 土豆地雷 / 南瓜头 0.5。
@export_range(0.0, 1.0, 0.01) var cooldown_initial_progress: float = 0.0
## **每关使用次数限制**（第 34 轮新增）。
##
## ── 业主给的三个取值 ────────────────────────────────────────
##   `-1`（**缺省**）= **不受限制**，这一关可以种任意次；
##   `0`            = 这一关至多使用 **0** 次 —— 也就是说**默认状态下不能使用**，
##                    除非关卡通过"额外使用次数"给了它次数（见 `LevelData`）；
##   `> 0`          = 这一关至多使用这么多次。
##
## ⚠ 它不是"冷却"的替代品：冷却管"两次之间要等多久"，本字段管"一局一共几次"。
##   奇兵植物按业主的表"不受冷却时间限制、受每关使用次数限制"，
##   于是樱桃炸弹写的是 `cooldown_cs = &"none"` + `use_limit_per_level = 1`。
##
## ⚠ **关卡可以在它之上做修正**（乘倍率、加额外次数、按难度分化），
##   算式与缺省值见 `LevelData.resolved_plant_use_limit()`；**不受限制的植物
##   不参与任何修正**（业主："这不应影响不受使用次数限制的植物。"）。
@export var use_limit_per_level: int = -1
## **可自由种植**（第 34 轮新增）。
##
## 业主：*"请为植物增加一项新的布尔值型变量：可自由种植。如果这个变量没有被一株植物
## 显式声明，那么默认值为：奇兵植物为 true，非奇兵植物为 false。可自由种植为 true 的
## 植物可以在任何地形上被种植，无论那个地形是什么，也无论上面是否已经有其他植物。"*
##
## ── 为什么是三态而不是布尔量 ────────────────────────────────
##   业主要的是"**没有显式声明**时按类型取缺省"。而 Godot 的 `@export var x: bool`
##   **无法区分"没写"与"写了 false"**（两者读出来都是 false）。
##   因此这里用一个三态整数，下拉框里就是业主需要的那三个选项：
##
##     `auto`（= -1，缺省）= 没声明 -> 按植物类型取缺省（奇兵 true、其余 false）
##     `no`  （=  0）      = 显式声明"不能自由种植"
##     `yes` （=  1）      = 显式声明"可以自由种植"
##
##   读取一律走 `is_free_planting()`，**不要**直接读这个整数。
##   （判据的唯一落点是 `gameplay/battle/planting.gd` 的 `cell_accepts()`。）
@export_custom(PROPERTY_HINT_ENUM, "auto,no,yes") var free_planting: int = PlantTypes.FREE_PLANTING_AUTO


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

## **这一株属于哪一层**（第 27 轮新增；清单与规则见 `core/plant_layers.gd`）。
##
## 业主第 27 轮的规格：*"同一个格子理论上最多可以种植 4 个植物，僵尸的啃食的
## 攻击优先级顺序是：外壳[如南瓜头] > 悬浮[如咖啡豆] > 主要[如普通的植物]
## > 底座[如莲叶]。"*
##
##   缺省 = **main**（主要），因此**不写这个字段的植物就是普通植物**，行为完全不变。
##   层决定两件事：
##     1. **能不能同格共存**：每层最多一株、一格最多 4 株；
##     2. **僵尸先啃谁**：外壳 > 悬浮 > 主要 > 底座（= `PlantLayers.BITE_ORDER` 的顺序）。
##
## ⚠ **第 28 轮起 `.tres` 里写字符串**（`&"shell"`），不再是序号；优先级表在
##   `core/plant_layers.gd`，改优先级只改那张表。同格多株的实际规则见文档 16.27 ④。
@export_custom(PROPERTY_HINT_ENUM, "shell,suspended,main,base") var plant_layer: StringName = PlantLayers.MAIN

## **占位图形相对格中心的偏移**（虚拟像素，第 28 轮新增）。
##
## 因为南瓜头这类植物"占的形状不是一整个方格"（业主：*"它不要显示成一个完整的占据
## 一整格的正方形，而是一个宽度正常、但高度只占下 1/4 格的矩形"*），
## 所以"画在哪"不能一律用"格子中心"：`body_size` 决定它多大，本字段决定它偏到哪。
##
## 缺省 `(0, 0)` = 居中（所有既有植物都是这样，行为不变）。
## 南瓜头写成"高 8 像素、贴格子下沿"，也就是偏移 `(0, 12)`。
##
## ⚠ 它同时影响**占位图形**与**生命值文字的位置**（血条画在"脚部"，
##   而脚部 = `body_size / 2 + body_offset`），否则血条会画在图形中间。
@export var body_offset: Vector2 = Vector2.ZERO

## **拦空**（第 43 轮新增）：这株植物能不能**在空中截停**滑板小鬼的跳跃。
##
## ── 业主第 43 轮的规格（本字段的唯一依据）────────────────────
##   *"请为植物增加一个新的布尔值型变量：拦空，缺省值为 false。"*
##   配合滑板小鬼那条：*"当前方第一株植物距离它不超过 8 世界像素时，它会沿假想的
##   z 轴向前跳跃 36 世界像素（越过植物、不被阻挡），**除非那株植物的「拦空」为
##   true** —— 那样跳跃会被拦截，它停在植物面前。"*
##
##   缺省 **false** = 植物可以被越过（豌豆射手、坚果墙……全部如此，行为不变）；
##   **true** = 滑板小鬼的跳跃被截停，它停在这株植物面前改用普通啃食
##   （目前只有高坚果 `data/plants/tallnut.tres` 写 true）。
##
## ⚠ 三态不必要：业主给的就是"缺省 false"，不存在"按类型取缺省"的需求，
##   因此与 `unshovelable_while_fusing` 一样是普通布尔量。
## ⚠ 读取入口是 `gameplay/entities/plant.gd` 的 `air_blocks_jump()`；
##   僵尸侧用 `has_method()` 解耦（它只跟"格位上能被打的东西"打交道）。
@export var air_block: bool = false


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
## ⚠ **第 28 轮起 `.tres` 里写的是字符串记号**（`&"straight"`），不再是序号 ——
##   业主：*"在不看定义的情况下，天知道你是怎么编码的。"*
##   旧的序号写法仍然认（`AttackForm.LEGACY_INTS`），但新数据一律写字符串。
@export_custom(PROPERTY_HINT_ENUM, "none,straight,lob,area,melee") var attack_form: StringName = AttackForm.NONE
## 攻击间隔（**厘秒**）。含义是"两轮攻击之间"的间隔，见 `attack_burst_gap_cs`。
##
## ⚠ 状态会乘它：**寒冷状态下攻击间隔 ×2**（业主第 17 轮确立的规则，
## 见 `core/entity_condition.gd` 的 `attack_interval_multiplier()`）。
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
## **边路补偿**（第 27 轮新增；业主给"三线射手"指定的额外机制）。
##
## ── 业主的规格（原文）────────────────────────────────────────
##   *"此外，本作中的三线射手有一个额外的机制：边路补偿（如果三线射手被种在最上面
##   一行或者最下面一行，那么他不会少发射一颗豌豆，而是把那颗豌豆发射在同一行。
##   例如，如果三线射手在第一行，那么他每次朝第一行发射两颗豌豆，朝第二行发射一颗豌豆，
##   发射间隔用缺省值。如果三线射手在第 2 行，那么他每次如常朝第 1、2、3 行各发射一颗豌豆）。"*
##
##   true  = `target_rows` 里**越出草坪**的那几行被**夹回最近的一条合法行**
##           （于是"最上面一行打三行"变成"同一行两颗 + 下面一行一颗"，
##           单位数不变、只是一部分落在同一行）；
##   false（缺省）= 越界的行**原样保留**：那一行上没有敌人，于是那一发自然什么都不打
##           （不会崩、也不会乱打别的行）。
##
## 实现落在 `gameplay/plant_behaviors/projectile_attack.gd` 的 `_effective_row_offset()`；
## 平射与投掷**都**认这个开关（将来的苹果迫击炮之类的投手也能用同一条规则）。
@export var edge_compensation: bool = false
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
##   mode(StringName)  取值见 `core/attack_form.gd`（`&"straight"` / `&"lob"`）
##   bullet(Resource) **发射哪颗子弹**。⚠ 留空时用 `BulletData.default_bullet()`
##                    （普通豌豆）—— 业主："缺省为豌豆"
##   speed_px_per_cs(float) 这个植物发射的子弹速度（每次发射的所有子弹共用一个）
##   start_offset_px(float) 发射点相对植物中心的偏移（沿发射方向；缺省会按体型算）
##
## 平射（`attack_form == straight`）额外读这些键：
##   detect_per_direction(bool) 是否**分别**为每个方向侦测敌人。缺省 true。
##      true  = 双向射手：前面有敌人就向前打、后面有敌人就向后打，各自独立
##      false = 星星果：只要**任意**方向能打到敌人，就同时朝所有方向发射
##   directions(Array) 朝哪几个方向发射。每一项可以写成（第 26 轮起，见 `core/directions.gd`）：
##      · **预定义名字**（字符串，推荐）："right" / "left" / "up" / "down" /
##        "up_right" / "up_left" / "down_right" / "down_left"（另有 forward/back 等别名）
##      · **自定义向量**：Vector2(1, -1)（解析时归一化，因此"总速度"不变）
##      · ⚠ 旧写法（第 21~25 轮）：整数 +1 = 右、-1 = 左、0 = 上、2 = 下（兼容保留）
##      缺省 = ["right"]（只向前）。
##   target_rows(Array[int]) **打哪几行**（第 26 轮新增）：相对自己所在行的偏移，
##      0 = 自己这一行、-1 = 上面一行、+1 = 下面一行。缺省 = [0]。
##      ⚠ 平射的"单位"是 **target_rows × directions 的笛卡尔积**（先行后方向），
##      于是"三线射手"= `target_rows = [-1, 0, 1]` + `directions = ["right"]`（三发横向子弹，
##      分别沿三行飞）；而"星星果"= `target_rows = [0]` +
##      `directions = ["up","down","left","right","up_right"]`（五发都从自己这一行射出）。
##   shots_per_direction(Array[int]) **每个单位**每次发射几颗（缺省 1）。
##      ⚠ 下标 = **单位下标**（按"先行后方向"数），不是方向下标 —— 只在两种写法
##        数量不一致时才有区别，见 `line_shots_for()`。
##   shot_gap_cs(Array[int]) **每个单位**每颗之间的间隔（厘秒；缺省 0 = 同一帧全部发出）
##
##   ⚠ **平射与投掷的根本区别**（第 26 轮写进规范，见设计文档 16.25 ①）：
##      · **平射没有 z 轴**：子弹就在屏幕平面上按初速度直线飞，**谁挡在路上就打谁**
##        （命中判定是真正的二维扫掠）—— 所以星星果向上的子弹可以打到上面几行的敌人，
##        只要它们在合适的位置。它的"行"**不是**限制，`target_rows` 只决定"从哪一行射出去"。
##      · **投掷有假想 z 轴**：视觉上的抛物线不参与命中判定，命中只看
##        "目标在不在**预期行**上"（`target_rows` 决定预期行；卷心菜投手的预期行就是自己这一行）。
##        于是投掷**永远不会**误伤别的行，而那正是业主第 25 轮要求的效果。
##
## 投掷（`attack_form == lob`）额外读这些键。**第 22 轮实现，第 23 轮整理语义**：
##   target_mode(StringName) 落点怎么来：`&"enemy"` = 锁定**敌人**（朝它的身体中心扔，缺省）、
##      `&"ground"` = 落在**地面**的一点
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
##   **alternate_bullet(Resource)**（第 49 轮）：**每次攻击时**有概率改用另一颗子弹。
##      典型用法：玉米投手 75% 投玉米粒、25% 改投黄油。
##   **alternate_chance(float)**（第 49 轮）：改用 `alternate_bullet` 的概率（0~1，
##      缺省 0 = 永不改）。两者要一起写；只写一个等于没写（`--verify` 会报）。
##      ⚠ "每一次发射"独立掷一次骰子：一轮里第 1 颗是黄油、第 2 颗是玉米粒也是可能的
##      （业主第 49 轮："每次攻击时……有 25% 的概率改为投掷一块黄油"）。
##      平射与投掷**都认**这两个键（规则只有一份，见 `bullet_for_shot()`）。
##
##   ⚠ 第 22 轮的 `speed_x_multiplier` / `speed_y_multiplier` **已在第 24 轮删除**
##     （业主第 23 轮就已授权："我允许你将这两个变量删除"）。它们的语义完全被
##     `impact_haste` 覆盖，而第 24 轮同时把飞行时间改成了**常量**、
##     弧高改成**常量**，那两个"倍率"连落脚的算式都没有了。
##
##   公式与常量**只有一处实现**：`core/projectile_ballistics.gd`。
@export var projectile_attack: Dictionary = {}

## ── 被啃食时的**反击**（第 49 轮新增，黄油毛茛）──────────────
##
## 业主第 49 轮对黄油毛茛的规格：*"当黄油毛茛被一个僵尸啃食时，如果这次啃食没有
## 杀死黄油毛茛，那么黄油毛茛会立即进行一次反击，向这个僵尸的脸上糊上一块黄油……
## 黄油毛茛的反击冷却时间是 150 厘秒（也就是说当黄油毛茛发动一次反击后，它在接下来的
## 150 厘秒之内不会再次攻击）。黄油毛茛不会主动攻击，它只会在被啃食时反击。"*
##
## 落地形状：**行为开关** `counter_on_bite`（= `gameplay/plant_behaviors/counter_on_bite.gd`）
## 负责"什么时候反击、冷却多久"，这里只放两个数据字段：
##   * `bite_counter_bullet`：反击打出的那颗子弹的数据（黄油毛茛 = `butter.tres`）。
##     它的伤害 / 命中效应 / 外观全部由这份 `BulletData` 决定，代码里没有第二份数值。
##   * `bite_counter_cooldown_cs`：反击之后的冷却（厘秒）。
##
## ⚠ 反击是**瞬间命中**、不生成飞行的子弹：业主的措辞是"向这个僵尸的**脸上**糊上
##   一块黄油"（"直接命中"）。伤害来源种类是 `Damage.SOURCE_DIRECT`（绕过非全身防具），
##   见 `gameplay/plant_behaviors/counter_on_bite.gd`。
## ⚠ `bite_counter_bullet == null` 时**不能反击**（即使数据里写了冷却），
##   判据的唯一入口是 `has_bite_counter()`；`--verify` 会报"写了冷却却没有子弹"。
@export var bite_counter_bullet: Resource = null
## 反击冷却（厘秒）。0 = 每次被啃都能反击（缺省；黄油毛茛 = 150）。
@export var bite_counter_cooldown_cs: int = 0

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
## 方向的唯一表达（第 26 轮）：`directions` 里可以写 "right" / Vector2 / 旧的整数代号
const Directions = preload("res://core/directions.gd")
## 植物分层的唯一清单（第 27 轮）：同一格多株植物时"谁能和谁同格、僵尸先啃谁"
const PlantLayers = preload("res://core/plant_layers.gd")

## ── 投掷的"落点怎么来"（第 28 轮起字符串，清单写在这里）──────
## 只有两种取值，因此不再单独开一个文件；取值与含义见 `lob_target_mode()`。
const LOB_TARGET_ENEMY := &"enemy"
const LOB_TARGET_GROUND := &"ground"
const LOB_TARGET_ALL: Array[StringName] = [LOB_TARGET_ENEMY, LOB_TARGET_GROUND]
## 旧写法（第 22~27 轮）：0 = 敌人 / 1 = 地面
const LOB_TARGET_LEGACY_INTS := {0: LOB_TARGET_ENEMY, 1: LOB_TARGET_GROUND}
## 下拉框提示文本（`@export_custom` 要一个逗号分隔的字符串）
const LOB_TARGET_HINT := "enemy,ground"

## 把数据里写的"落点怎么来"归一成上面两个记号（字符串推荐 / 旧序号兼容）
static func normalize_lob_target(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		if LOB_TARGET_ALL.has(token):
			return token
		return LOB_TARGET_ENEMY
	if value is int or value is float:
		return LOB_TARGET_LEGACY_INTS.get(int(value), LOB_TARGET_ENEMY)
	return LOB_TARGET_ENEMY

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
## **种下即点燃引信**（第 34 轮新增，樱桃炸弹）。
##
## `gameplay/plant_behaviors/fuse_on_plant.gd`：种下的那一刻（严格说是它第一次被推进时）
## 立刻调 `Plant.request_pre_cast()`，于是"种下 -> 无敌 -> 前摇 -> 自爆 -> 亡语炸开"
## 整条路与土豆地雷**完全共用**，没有任何第二份自爆逻辑。
##
## ⚠ 与 `explode_on_contact` 的区别是**触发条件**：那个等"敌人进范围"，
##   这个不需要任何敌人（业主：樱桃炸弹"在被种植后，立即……触发引信"）。
const BEHAVIOR_FUSE_ON_PLANT := &"fuse_on_plant"
## **被僵尸啃食时反击**（第 49 轮新增，黄油毛茛）。
##
## `gameplay/plant_behaviors/counter_on_bite.gd`：被啃一口**且没被这一口啃死**时，
## 立刻朝那只僵尸的脸上打出 `bite_counter_bullet`（瞬间命中，绕过非全身防具），
## 之后进入 `bite_counter_cooldown_cs` 的冷却。它**不主动攻击**：
## 没有敌人时什么都不做，因此不需要 `attack_form` / `attack_interval_cs`。
##
## ⚠ 反击的"触发条件"（被啃）来自僵尸那一侧：`Zombie._eat()` 咬完一口之后调
##   `Plant.take_eaten(source)`，植物再把"谁咬的我"转给所有实现了 `on_eaten()` 的行为模块。
##   这与冰冻生菜的"被啃 -> 前摇 -> 自爆"走的是**同一个触发时机**，不是第二套。
const BEHAVIOR_COUNTER_ON_BITE := &"counter_on_bite"

## 全部已知开关（校验 / 调试显示用）。
## **必须与 `gameplay/plant_behaviors/` 下的文件一一对应**——自测里有一条断言检查这件事。
const BEHAVIOR_TOKENS: Array[StringName] = [
	BEHAVIOR_PROJECTILE_ATTACK,
	BEHAVIOR_EXPLODE_ON_CONTACT,
	BEHAVIOR_PRE_CAST,
	BEHAVIOR_FUSE_ON_PLANT,
	BEHAVIOR_COUNTER_ON_BITE,
]

## 叶绿素效果行为所在的目录（**取值名 = 文件名**，与上面同一套约定）。
##
## ⚠ 单独一个目录而不是塞进 `plant_behaviors/`：两者的**运行时机**不同 ——
##   普通行为每个物理步都跑，而叶绿素效果**只在叶绿素时间里**跑
##   （而且那段时间普通行为是被冻结的）。混在一个目录里会让人以为它们同源。
const PLANT_FOOD_BEHAVIOR_DIR := "res://gameplay/plant_food_behaviors/"

## ── 已实现的叶绿素效果行为（第 50 轮把"只有豌豆射手"扩成六株，
##    第 56 轮再扩成十一株）──────────────────────────────────
##
## 判据仍然是"**取值名 = 文件名**"，下面这几个常量只是让 `--verify` 与调试读数
## 不必到处写裸字符串。`PLANT_FOOD_BEHAVIOR_TOKENS` 必须与目录里的文件一一对应
## （自测里有一条断言检查这件事，与普通行为的 `BEHAVIOR_TOKENS` 同一个做法）。
##   1. `plant_food_volley`          匀速齐射（豌豆射手）
##   2. `plant_food_sun`             在给定的几个时刻各产一次阳光（向日葵）
##   3. `plant_food_armor`           立刻回满血 + 获得护甲（坚果墙 / 高坚果）
##   4. `plant_food_mine_toss`       立刻准备好 + 朝一个格子扔出地雷土豆（土豆地雷）
##   5. `plant_food_freeze_volley`   矩形冰冻爆炸 + 延迟齐射（寒冰射手）
##   6. `plant_food_delayed_shot`    在第 N 厘秒打一颗指定子弹（竹筒炮手）
##   7. `plant_food_volley_finisher` 匀速齐射 + 末尾再打一颗大的（双发射手）
##   8. `plant_food_butter_burst`    回满血 + 偏心爆炸，范围内全体糊黄油（黄油毛茛）
##   9. `plant_food_screen_burst`    叶绿素时间结束时炸一次全屏（冰冻生菜）
##  10. `plant_food_screen_lob`      向场上每一个敌人各投掷一颗（卷心菜 / 玉米投手）
const PLANT_FOOD_BEHAVIOR_VOLLEY := &"plant_food_volley"
const PLANT_FOOD_BEHAVIOR_SUN := &"plant_food_sun"
const PLANT_FOOD_BEHAVIOR_ARMOR := &"plant_food_armor"
const PLANT_FOOD_BEHAVIOR_MINE_TOSS := &"plant_food_mine_toss"
const PLANT_FOOD_BEHAVIOR_FREEZE_VOLLEY := &"plant_food_freeze_volley"
const PLANT_FOOD_BEHAVIOR_DELAYED_SHOT := &"plant_food_delayed_shot"
const PLANT_FOOD_BEHAVIOR_VOLLEY_FINISHER := &"plant_food_volley_finisher"
const PLANT_FOOD_BEHAVIOR_BUTTER_BURST := &"plant_food_butter_burst"
const PLANT_FOOD_BEHAVIOR_SCREEN_BURST := &"plant_food_screen_burst"
const PLANT_FOOD_BEHAVIOR_SCREEN_LOB := &"plant_food_screen_lob"

const PLANT_FOOD_BEHAVIOR_TOKENS: Array[StringName] = [
	PLANT_FOOD_BEHAVIOR_VOLLEY,
	PLANT_FOOD_BEHAVIOR_SUN,
	PLANT_FOOD_BEHAVIOR_ARMOR,
	PLANT_FOOD_BEHAVIOR_MINE_TOSS,
	PLANT_FOOD_BEHAVIOR_FREEZE_VOLLEY,
	PLANT_FOOD_BEHAVIOR_DELAYED_SHOT,
	PLANT_FOOD_BEHAVIOR_VOLLEY_FINISHER,
	PLANT_FOOD_BEHAVIOR_BUTTER_BURST,
	PLANT_FOOD_BEHAVIOR_SCREEN_BURST,
	PLANT_FOOD_BEHAVIOR_SCREEN_LOB,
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

## **被铲子铲除时，亡语是否仍然生效**（第 32 轮新增，业主亲自裁决）。
##
## ── 业主第 32 轮的原话（这就是本字段的唯一依据）────────────────
##   *"植物在被铲掉时，其死亡时的效果不生效（除非显式设置为 true）
##   （你可能需要为此给植物新增一个变量）。土豆地雷和冰冻生菜被铲掉时
##   死亡效果都不生效。"*
##
## 缺省 **false** = "被铲掉就安安静静地消失"（土豆地雷不会炸、冰冻生菜不会冻）。
##
## ⚠ **它只影响"被铲子铲除"这一条路径**：被啃死、被打死、自己自爆的亡语
##   一律照旧生效（第 17 轮确立的通则，`deathrattle_requires_ready` 仍然只管"有没有准备好"）。
##   之所以要有一个字段而不是写死"铲掉不触发"，是因为业主留了"除非显式设置为 true"的口子：
##   将来若有"铲掉时会留下点什么"的植物（例如铲掉后留下一滩水），把它设为 true 即可。
##
## 实现落点在 `gameplay/entities/plant.gd` 的 `dig_up()` 与 `_trigger_deathrattle()`。
@export var deathrattle_on_removed: bool = false

## **引信期间是否"无法被铲除"**（第 34 轮新增，缺省 false）。
##
## 业主第 34 轮（樱桃炸弹）：*"在被种植后，立即进入无敌状态和无法被铲除状态……
## 并触发引信"*。
##
## ⚠ "无法被铲除"是一个**状态**（`EntityCondition.UNSHOVELABLE`），
##   本字段只是"引信开始时要不要挂上它"的开关 ——
##   于是规则仍然只有一条（`Plant.can_be_shoveled()` 读状态），
##   而"哪些植物在引信期间锁铲子"完全由数据说了算。
##
##   目前只有樱桃炸弹写 true：它种下即锁、0.5 秒后自爆，
##   那 0.5 秒里被铲掉就等于白花 2 个叶绿素。
##   ⚠ 土豆地雷与冰冻生菜**不写**它（业主只对樱桃炸弹提了这条要求），
##     因此它们在引信期间照旧可以被铲掉。
@export var unshovelable_while_fusing: bool = false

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
##    "conditions": [{"condition": &"chilled", "duration_cs": 1200}]}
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
# 叶绿素时间（plant food）—— 第 34 轮从"预留"变成"实现"
# ---------------------------------------------------------------------------
##
## ── 业主第 34 轮的规格（原文要点）────────────────────────────
##   * *"把叶绿素喂给一个植物会消耗这个叶绿素，来立即让这个植物进入叶绿素时间，
##     并产生一些效果。叶绿素时间持续多久（默认值为 0 厘秒）以及具体产生什么效果
##     由这个植物本身决定（如果这个植物没有写，那就是叶绿素不会被喂给这个植物，
##     叶绿素不消耗，且不产生任何效果）。"*
##   * *"处于叶绿素时间内，一个植物处于无敌状态和无法被碾压状态……并且它下面的
##     青色底色会暂时变为和叶绿素相同的黄绿色，直到叶绿素时间结束。"*
##   * *"一个植物如果具有周期性的效应，例如豌豆射手的周期性攻击或者向日葵的周期性生产，
##     那么叶绿素时间内，周期会被暂时冻结，且进度保留。"*
##
## ── 三件事分别落在哪 ────────────────────────────────────────
##   1. **能不能被喂**（= 有没有叶绿素效果）：`has_plant_food_effect()`，
##      判据是"时长为正"（缺省 0 -> 不能被喂，与业主那句"没有写就不会被喂"一致）；
##   2. **时长**：`plant_food_duration_cs` —— 喂食时按它给植物挂上
##      `EntityCondition.PLANT_FOOD`（同时挂无敌与无法被碾压，见 `Plant.start_plant_food()`）；
##   3. **产生什么效果**：`plant_food_behavior` 这个**行为开关**（取值 = 文件名，
##      住在 `gameplay/plant_food_behaviors/`），与普通行为开关同一套约定。
##      它自己从数据里读它需要的参数（例如齐射的颗数）。
##
##   ⚠ 为什么效果用"行为开关"而不是一个 Resource：与第 16 轮为普通行为定下的
##     理由完全相同 —— "加一个新效果 = 加一个 .gd + 在 .tres 里写上它的名字"，
##     不需要改任何分派代码，也不需要为一棵"通用效果树"设计字段。

## 叶绿素时间的**时长**（厘秒）。缺省 **0 = 这个植物不能被喂叶绿素**。
##
## 豌豆射手 = 150（业主："会让豌豆射手进入持续 1.5 秒的叶绿素时间"）。
@export var plant_food_duration_cs: int = 0
## 叶绿素时间里跑哪个**效果行为**（取值 = `gameplay/plant_food_behaviors/` 下的文件名）。
##
## 留空（缺省）时**这个植物没有叶绿素效果**，即使时长写了也不会被喂
## （见 `has_plant_food_effect()`：两个条件都要满足）。
@export var plant_food_behavior: StringName = &""
## **一次叶绿素效果总共发射几颗子弹**（供齐射类效果读；缺省 0 = 用行为自己的缺省）。
##
## 豌豆射手 = 30（业主："期间豌豆射手会匀速地在本行射出共计 30 个豌豆"）。
@export var plant_food_shot_count: int = 0
## **齐射时每颗子弹在纵向的随机偏移上限**（虚拟像素，缺省 2.0）。
##
## 业主：*"这些豌豆应当被赋予一个随机的上下方向上的很小的像素偏移量，
## 比如可能是 ±2 个像素，使得这些豌豆不会完全连成一条直线，而是有一定的错落，
## 但不应当实际上或看上去足以飘到其他行去。"*
## 一行高 32 像素、半行 16 像素，因此 2 像素远不足以换行 —— 与业主的措辞一致。
@export var plant_food_spread_px: float = 2.0

## **叶绿素效果里"关键动作"发生在第几厘秒**（第 50 轮新增；缺省 0 = 一开始就做）。
##
## 目前两个使用者：
##   * 土豆地雷：第 25 厘秒投掷地雷土豆（业主："在叶绿素时间的第 25 厘秒……"）；
##   * 寒冰射手：第 25 厘秒制造那场矩形冰冻爆炸。
## ⚠ 语义是"**这一次**叶绿素时间开始后的第几厘秒"，与 `pre_cast_cs` 那种"触发后等多久"
##   不是同一个东西（前者是绝对时刻、后者是相对延迟）。
@export var plant_food_action_cs: int = 0

## **齐射从叶绿素时间的第几厘秒开始**（第 50 轮新增；缺省 0 = 一进入就开始）。
##
## 豌豆射手用缺省（30 颗铺满整个 150 厘秒）；寒冰射手写 50
## （业主："从叶绿素时间的第 50 厘秒起直至叶绿素时间结束……匀速射出 30 颗冰豌豆"）。
@export var plant_food_volley_start_cs: int = 0

## **地雷土豆落地后，隔多少厘秒在那个格子上生成新的土豆地雷**（第 50 轮新增）。
##
## 业主："一颗地雷土豆在落地后会立即消失，并在延迟 25 秒后……生成一个新的土豆地雷"。
## 25 秒 = **2500 厘秒**（第 34 轮把时间单位用法重申过：界面显示秒，数据里一律厘秒）。
@export var plant_food_spawn_delay_cs: int = 0

## **叶绿素效果投掷物的"命中快慢"**（第 50 轮新增；缺省 1.0，语义同 `impact_haste`）。
##
## 业主对土豆地雷的地雷土豆：*"初速度比卷心菜投手投掷卷心菜的初速度略微快一点点
## （参考数值：`\"impact_haste\": 1.25`）"*。数值原样落在这里，业主可以自己调。
@export var plant_food_impact_haste: float = 1.0

## **在叶绿素时间里、第 `plant_food_action_cs` 厘秒时结算的效应列表**（第 50 轮新增）。
##
## 结构与 `on_death_effects` / `on_plant_effects` 完全同构（每项是一场爆炸），
## 由 `Plant.resolve_effects()` 结算 —— 因此"伤害 / 状态 / 波及行 / 预制范围"
## 都只有一份实现，寒冰射手的冰冻爆炸只是**一条数据**。
##
## 使用者：寒冰射手（`range = &"row"` 的 500×32 行爆炸 + 20 冰霜伤害 +
## 冻结 2 秒 + 寒冷 6 秒，见 `data/plants/snowpea.tres`）。
## ⚠ 寒冰射手的气场**不是"两场爆炸的并集"**：业主明确"不要将其拆分成两个不同的爆炸，
##   而是合并成一次爆炸"。落地方式是**把行爆炸的中心右移**，让它的最左端与自己那一格
##   的左边缘对齐（详见 `gameplay/plant_food_behaviors/plant_food_freeze_volley.gd`）。
@export var plant_food_effects: Array[Dictionary] = []

## **在叶绿素时间里、指定的几个时刻各产一次阳光**（第 50 轮新增）。
##
## 业主对向日葵：*"期间，它会在第 40 厘秒时和第 60 厘秒时各产出一个阳光
## （直接加到玩家的 sun bank 里），这两次生产阳光的行为都不影响它正常的生产阳光的
## 进度和周期。"* —— 因此这里是"**厘秒时刻**的列表"，而不是"间隔"：
## 写成 `[40, 60]` 就是"进入叶绿素时间后的第 40 / 60 厘秒各产一次"。
## 每次产出几个阳光沿用 `sun_produce_amount`（向日葵 = 1）。
@export var plant_food_sun_times_cs: Array[int] = []

## **叶绿素时间里获得的护甲**（第 50 轮新增；指向一份 `ArmorData`）。
##
## 业主对坚果墙 / 高坚果：*"在叶绿素时间开始的那一刻就将它自己的生命值恢复至满，
## 并且获得护甲。坚果墙的护甲的机制和僵尸的全身防具是一样的，护甲会保护坚果墙的全身。"*
## 两份护甲的数据（生命值 1500 / 2500、对穿刺伤害 10 防御）在 `data/armors/` 里，
## 代码里没有任何"坚果墙专用的数值"。
@export var plant_food_armor: Resource = null


# ---------------------------------------------------------------------------
# 第 56 轮新增的三个字段（"打哪颗子弹 / 打多快 / 齐射多久"）
# ---------------------------------------------------------------------------
##
## 三者的共同点：**都是"某一株植物在叶绿素时间里额外要做的那一下"的参数**。
## 缺省值全部表示"不额外指定"，因此第 34/50 轮那六株植物逐字不变。

## **叶绿素效果里用的那颗子弹**（第 56 轮新增）。
##
## 使用者：
##   * 竹筒炮手   -> `he_bamboo_rocket`（高爆竹筒火箭弹，**打出去**）
##   * 双发射手   -> `big_pea`（大豌豆，**打出去**）
##   * 黄油毛茛   -> `butter`（**不发射**，而是范围内全体**直接命中**，
##     见 `plant_food_butter_burst.gd`）
##   * 卷心菜投手 -> `big_cabbage`；玉米投手 -> `butter`（各投掷一次）
##
## 缺省 **null = 不额外指定**（`plant_food_volley` 那几种效果仍然发植物自己那份，
## 见 `PlantData.bullet()`）。
## ⚠ 它的伤害与命中效应**全部由这颗子弹自己定义**（第 17 轮确立的职责划分），
##   植物这一侧只提供"什么时候打、往哪打、打多快"。
@export var plant_food_bullet: Resource = null

## **那一发的飞行速度**（虚拟像素 / 厘秒；第 56 轮新增）。
##
## 缺省 **0 = 用植物平时的速度**（`shot_speed_px_per_cs()`，也就是普攻的速度）。
## 只有竹筒炮手写它：业主第 56 轮给了 `"speed_px_per_cs": 1.92`
## （它的普攻竹笋火箭弹是 1.44）；业主说"除此之外都使用和普攻相同的发射参数"，
## 因此双发射手的大豌豆**不写**本字段。
@export var plant_food_shot_speed_px_per_cs: float = 0.0

## **齐射段本身持续多久**（厘秒；第 56 轮新增；缺省 **0 = 一直到叶绿素时间结束**）。
##
## 缺省值对得上豌豆射手（30 颗铺满 150 厘秒）与寒冰射手（从第 50 厘秒起
## 铺满剩下的 150 厘秒），但**对不上双发射手**：业主要它"在**前 150 厘秒**期间
## 匀速射出 20 颗"，而它的叶绿素时间一共 250 厘秒 —— 若沿用缺省，
## 20 颗豌豆会被摊到 250 厘秒上，与规格不符。因此它写 `150`。
@export var plant_food_volley_duration_cs: int = 0


# ---------------------------------------------------------------------------
# 预留字段（13 节要求留接口，本期不实现）
# ---------------------------------------------------------------------------

## 分段外观（3.7 的通用机制）：生命值阈值 -> 外观。
## 具体结构等做该机制时定稿（路线图 D7），本期只留字段。
@export var segments: Array[Dictionary] = []


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

## 该植物是否声明了某个行为开关
func has_behavior(token: StringName) -> bool:
	return behaviors.has(token)


# ---------------------------------------------------------------------------
# 查询：类型 / 消耗 / 使用次数 / 可自由种植（第 34 轮）
# ---------------------------------------------------------------------------

## 归一化之后的植物类型（`core/plant_types.gd` 的记号）。
## 读不到 / 写错时按**普通植物**处理，与那个文件的 `normalize()` 一致。
func type_token() -> StringName:
	return PlantTypes.normalize(plant_type)


## **这一株是不是"可自由种植"**（第 34 轮）。
##
## 判据见 `free_planting` 字段：`auto`（缺省）按植物类型取缺省（奇兵 true、其余 false），
## 显式写了 `no` / `yes` 就以写下的为准。
##
## ⚠ **唯一读取入口**是 `gameplay/battle/planting.gd` 的 `cell_accepts()`：
##   "能在任何地形上被种植、也无论上面是否已经有其他植物"这条规则只写在那里。
func is_free_planting() -> bool:
	if free_planting == PlantTypes.FREE_PLANTING_YES:
		return true
	if free_planting == PlantTypes.FREE_PLANTING_NO:
		return false
	return PlantTypes.default_free_planting(plant_type)


## **能不能被玩家携带进卡槽**（业主的表：融合植物不能带，其余两种各自进自己的卡槽）。
func is_carriable() -> bool:
	return PlantTypes.is_carriable(plant_type)


## **这一株进哪一组卡槽**（= 类型记号；融合植物返回空记号 = 不被携带）。
func slot_group() -> StringName:
	return PlantTypes.slot_group(plant_type)


## 要消耗阳光吗
func has_sun_cost() -> bool:
	return sun_cost > 0


## 要消耗叶绿素吗
func has_plant_food_cost() -> bool:
	return plant_food_cost > 0


## **这一份植物数据的消耗配置有效吗**（种植规则的第一个闸门）。
##
## ── ⚠ 第 34 轮改了判据 ──────────────────────────────────────
##   第 13~33 轮看的是 `cost > 0`（0 表示"未设置"）。现在 **0 阳光是合法的**
##   （樱桃炸弹只花叶绿素），因此改成"**两种资源至少要花一种**"。
##
##   于是"忘了写消耗"仍然会被挡住（两种都是 0 -> 无效），
##   而"免费但只花叶绿素的奇兵植物"不再被误判。
func is_valid_for_planting() -> bool:
	return has_sun_cost() or has_plant_food_cost()


## **这一株能不能被喂叶绿素**（业主："如果这个植物没有写，那就是叶绿素不会被喂给
## 这个植物，叶绿素不消耗，且不产生任何效果"）。
##
## 两个条件都要满足：时长为正、且声明了效果行为。
## 写了一半的数据（有时长、没有行为）按"不能被喂"处理 —— 那样至少不会扣掉玩家的
## 叶绿素却什么都不发生。
func has_plant_food_effect() -> bool:
	return plant_food_duration_cs > 0 and plant_food_behavior != &""


## 叶绿素效果行为的脚本路径（`has_plant_food_effect()` 为 false 时仍然会返回一个
## 拼好的路径；调用方应当先问那个函数）。
func plant_food_behavior_path() -> String:
	return PLANT_FOOD_BEHAVIOR_DIR + String(plant_food_behavior) + ".gd"


## **一次叶绿素效果总共发射几颗**（缺省 0 = 让行为自己决定）。
func plant_food_shots(default_count: int = 0) -> int:
	return plant_food_shot_count if plant_food_shot_count > 0 else default_count


## 攻击是否"配置完整"。
##
## 判据（第 21 轮改）：有攻击形态、有攻击间隔，并且**发射的子弹拿得到**
## （自己配了 `projectile_attack.bullet`，或者没有配但有 `bullet_data`，
## 或者两者都没有但缺省豌豆可用 —— 业主："缺省为豌豆"）。
func has_attack() -> bool:
	if attack_form == AttackForm.NONE or attack_interval_cs <= 0:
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


## **这一株有没有"被啃反击"**（第 49 轮；判据的唯一入口）。
##
## 只看"有没有反击用的子弹"：写了冷却却没有子弹等于没有反击，
## `--verify` 会把这种"写了一半的数据"报出来（否则玩家会看到一株什么都不做的植物）。
func has_bite_counter() -> bool:
	return bite_counter_bullet != null


## **每次发射时可以改用的另一颗子弹**（第 49 轮）。没写 / 写错时返回 null。
func alternate_bullet() -> Resource:
	var configured = projectile_attack.get("alternate_bullet", null)
	return configured if configured is Resource else null


## **改用 `alternate_bullet` 的概率**（0~1，缺省 0 = 永不改）。
##
## 夹到 [0, 1]：数据里写 25（想写 25%）不会变成"永远改"，也不会报错 ——
## `--verify` 另外会查 0~1 的取值，因此写错的同时会有提示。
func alternate_chance() -> float:
	return clampf(float(projectile_attack.get("alternate_chance", 0.0)), 0.0, 1.0)


## **这一次发射实际要用哪颗子弹**（第 49 轮；平射与投掷共用的唯一规则）。
##
## `roll` 是 [0, 1) 的随机数，由行为模块每次发射现掷一次（`randf()`）。
## 没有 `alternate_bullet` / 概率为 0 时原样返回 `bullet()` ——
## 因此既有植物的行为**逐字不变**。
func bullet_for_shot(roll: float) -> Resource:
	var alternate: Resource = alternate_bullet()
	if alternate != null and roll < alternate_chance():
		return alternate
	return bullet()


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


## 平射：朝哪几个方向发射（**单位向量**；第 26 轮起由 `core/directions.gd` 解析）。
##
## 数据里可以写预定义名字（`"right"` / `"up"` …）、自定义 `Vector2`，
## 或旧写法的整数（+1/-1/0/2，兼容保留）。缺省只有**前方**一个方向。
## 解析不了或写成 (0,0) 的条目会被**丢掉**（并各有一条警告），
## 因此"写了错的方向"表现为"少打一个方向"，不会乱飞。
func line_directions() -> Array[Vector2]:
	var configured = projectile_attack.get("directions", null)
	if configured == null:
		return [Directions.RIGHT] as Array[Vector2]
	var parsed := Directions.parse_list(configured)
	if parsed.is_empty():
		return [Directions.RIGHT] as Array[Vector2]
	return parsed


## 这个植物**打哪几行**（相对自己所在行的偏移；`0` = 自己这一行）。
##
## 第 26 轮新增。平射与投掷**共用**这一个字段：
##   · 平射：决定"从哪一行把子弹射出去"（三线射手 = `[-1, 0, 1]`）；
##   · 投掷：决定"预期行"（= 只能打到这几行上的敌人；卷心菜投手缺省 `[0]`）。
##
## 缺省 = `[0]`（只有自己这一行），因此不写它的植物行为完全不变。
## 越界的偏移（例如第 0 行的植物写 `-1`）**默认被保留**并照常使用 ——
## 那些行上没有敌人，于是那一发自然什么都不打（不会崩、也不会乱打别的行）。
## 想让它们"夹回草坪里"（业主给三线射手指定的**边路补偿**）就把
## `edge_compensation` 设为 true，见那个字段。
func target_row_offsets() -> Array[int]:
	var configured = projectile_attack.get("target_rows", null)
	var result: Array[int] = []
	if configured is Array:
		for entry in configured:
			if entry is int or entry is float:
				result.append(int(entry))
	if result.is_empty():
		result.append(0)
	return result


## 平射：是否**分别**为每个方向侦测敌人（缺省 true）。
##
##   true  = 双向射手：前面有敌人就向前打、后面有敌人就向后打，互不牵连
##   false = 星星果：只要**任意**方向能打到敌人，就同时朝所有方向发射
func line_detect_per_direction() -> bool:
	return bool(projectile_attack.get("detect_per_direction", true))


## 平射：第 `index` 个**单位**每次发射几颗。
##
## ⚠ 下标是**单位下标**，不是方向下标：单位 = `target_rows × directions` 的笛卡尔积，
## 顺序是"先行后方向"（见 `target_row_offsets()`）。
## 只写 `directions` 而没写 `target_rows` 时，行只有一行，于是单位下标的顺序
## 就是方向下标的顺序 —— 既有数据因此完全不受影响。
##
## ⚠ **第 26 轮改了"数组比单位数短"时的回退**：以前是"这一项没写 -> 该单位**不发**"，
##   现在改成**按 1 处理**。原因是单位数从此是"行数 × 方向数"的乘积，
##   数组写短了**极其容易**是"没跟着加一项"的笔误；而旧回退的表现是
##   **静默地永不发射**（本轮自测当场踩到：三线射手式写了 2 行、数组只写 1 项，
##   结果第二个目标行一颗子弹都不发，屏幕上完全看不出来）。
##   "某些单位不发射"这个表达仍然保留：**显式写 0** 即可（`[1, 0]`）。
##   数组长度对不对由 `--verify` 报出来（"单位数（行 × 方向）是 N"那一条）。
##
## 读取顺序：`projectile_attack.shots_per_direction[index]`
##   -> 旧字段 `attack_burst_count`（兼容第 16~20 轮的数据）
##   -> 1
func line_shots_for(index: int) -> int:
	var configured: Array = projectile_attack.get("shots_per_direction", [])
	if index >= 0 and index < configured.size():
		return maxi(0, int(configured[index]))
	return maxi(1, attack_burst_count)


## 平射：第 `index` 个**单位**每颗之间的间隔（厘秒）。下标含义同上。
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
##   每个落点 `shots_per_lock` 颗、每颗间隔 `shot_gap_cs`。
##   于是两种形态可以共用同一套"一轮齐射"的调度（见 `projectile_attack.gd`）。
##
## ⚠ **第 26 轮起，"有几个落点"由 `target_rows` 决定**（"预期行"）：
##   每一行一个落点，落点在该行上（取那一行最靠左的敌人）。卷心菜投手缺省 `[0]`
##   = 只打自己这一行，因此行为完全不变。
##   `locks_per_throw` 从此是**兼容字段**（第 22 轮的写法"一次锁 N 个敌人"）；
##   两者都写时以 `target_rows` 为准，不一致会被 `--verify` 报出来。

## 落点怎么来（第 28 轮起写成**字符串**）：
##   `&"enemy"` = 锁定**敌人**（朝着它的身体中心扔，缺省）
##   `&"ground"` = 落在**地面**的一点（取"默认落点距离"上的那一点）
##   ⚠ 旧的序号写法（0 = 敌人 / 1 = 地面）仍然认，但新数据一律写字符串。
func lob_target_mode() -> StringName:
	return normalize_lob_target(projectile_attack.get("target_mode", LOB_TARGET_ENEMY))


## 一次锁定几个落点。
##
## ⚠ 第 26 轮起**只作为兼容回退**：真正决定"有几个落点"的是 `target_rows`
## （每一行一个落点）。只有在数据**没写** `target_rows` 时才会用到这个数
## —— 而那时行只有一行，所以它实际上已经不影响任何事了。
## 保留读取是为了让 `--verify` 能检查"两者写了但数量不一致"。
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
	# 植物类型（第 34 轮）：普通植物不打出来（绝大多数都是它，打出来只会淹没信息）
	if type_token() != PlantTypes.ORDINARY:
		var free_text := "free" if is_free_planting() else "fixed"
		parts.append("type=%s/%s" % [PlantTypes.describe(plant_type), free_text])
	# 消耗（第 34 轮起有两种资源；为 0 的那一种不打出来）
	var cost_parts := PackedStringArray()
	if has_sun_cost():
		cost_parts.append("%d sun" % sun_cost)
	if has_plant_food_cost():
		cost_parts.append("%d pf" % plant_food_cost)
	if not cost_parts.is_empty():
		parts.append("cost %s" % ", ".join(cost_parts))
	# 冷却（第 35 轮）：只在"真的要等"时打出来，并打出它写的是哪一档常量
	# （`fast(500cs)`）—— 于是调试读数能直接回答"这张卡为什么在转圈"。
	# ⚠ 不受冷却限制（0）不打出来：绝大多数植物都不写冷却，打出来只会淹没信息。
	if resolved_cooldown_cs() > 0:
		parts.append("cd %s" % Cooldowns.describe(cooldown_cs))
	# 每关次数限制（缺省 -1 = 不受限制，不打出来）
	if use_limit_per_level >= 0:
		parts.append("uses<=%d" % use_limit_per_level)
	# 只在**不是缺省层**时打出来：绝大多数植物都是 main，打出来只会淹没真正有用的信息
	if plant_layer != PlantLayers.MAIN:
		parts.append("layer=%s" % PlantLayers.describe(plant_layer))
	if has_behavior(BEHAVIOR_PROJECTILE_ATTACK) and attack_form == AttackForm.STRAIGHT:
		# ⚠ 用 `bullet()` 而不是旧字段 `bullet_data`：第 21 轮起子弹写在
		#   `projectile_attack.bullet` 里，只读旧字段会让调试读数显示成 NO_BULLET。
		var straight_count: int = line_shots_for(0)
		# 边路补偿只在这个开关打开时才影响读数（`rows` 是**声明**的行，实际打哪几行
		# 取决于植物被种在第几行 —— 那件事在 `projectile_attack.gd` 里现算）
		var edge := " edge" if edge_compensation else ""
		parts.append("straight rows=%s%s dirs=%s x%d/%dcs -> %s%s" % [
			str(target_row_offsets()), edge, Directions.describe_list(line_directions()),
			straight_count, attack_interval_cs,
			str(bullet().id) if bullet() != null else "NO_BULLET",
			_alternate_bullet_text()])
	if has_behavior(BEHAVIOR_PROJECTILE_ATTACK) and attack_form == AttackForm.LOB:
		# 投掷（第 22 轮）：把"落点/预期行怎么来 + 命中快慢"读出来，免得调试时只看到一个空字典
		var target := String(lob_target_mode())
		parts.append("lob rows=%s x%d shot gap=%dcs %s haste=%.2f lead=%s -> %s%s" % [
			str(target_row_offsets()), lob_shots_per_lock(), lob_shot_gap(), target,
			lob_impact_haste(), str(lob_leads_moving_target()),
			str(bullet().id) if bullet() != null else "NO_BULLET",
			_alternate_bullet_text()])
	# 被啃反击（第 49 轮）：只在有它时打出来
	if has_bite_counter():
		parts.append("bite_counter -> %s cd=%dcs" % [
			str(bite_counter_bullet.id), bite_counter_cooldown_cs])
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
	# 叶绿素效果（第 34 轮）：只打出"有"的那种，且带上行为名与时长
	if has_plant_food_effect():
		parts.append("pf %s %dcs x%d" % [
			str(plant_food_behavior), plant_food_duration_cs,
			plant_food_shots(0)])
		# 第 50 轮：把"关键时刻 / 齐射起点 / 投掷参数 / 护甲"也打出来 ——
		# 否则调试读数里六株植物的叶绿素效果看起来全一样。
		if plant_food_action_cs > 0:
			parts.append("pf@%dcs" % plant_food_action_cs)
		if plant_food_volley_start_cs > 0:
			parts.append("pf_volley@%dcs" % plant_food_volley_start_cs)
		if plant_food_spawn_delay_cs > 0:
			parts.append("pf_spawn+%dcs" % plant_food_spawn_delay_cs)
		if not is_equal_approx(plant_food_impact_haste, 1.0):
			parts.append("pf_haste=%.2f" % plant_food_impact_haste)
		if plant_food_armor != null:
			parts.append("pf_armor=%s" % str(plant_food_armor.id))
		if not plant_food_sun_times_cs.is_empty():
			parts.append("pf_sun=%s" % str(plant_food_sun_times_cs))
		if not plant_food_effects.is_empty():
			parts.append("pf_fx x%d" % plant_food_effects.size())
		# 第 56 轮：把"额外打的那颗子弹 / 它的速度 / 齐射段时长"也打出来 ——
		# 否则这一轮新增的五株植物在调试读数里与前六株长得一样。
		if plant_food_bullet != null:
			parts.append("pf_bullet=%s" % str(plant_food_bullet.id))
			if plant_food_shot_speed_px_per_cs > 0.0:
				parts.append("pf_speed=%.2f" % plant_food_shot_speed_px_per_cs)
		if plant_food_volley_duration_cs > 0:
			parts.append("pf_volley_dur=%dcs" % plant_food_volley_duration_cs)
	if parts.is_empty():
		return "none"
	return ",".join(parts)


## 调试读数里"这颗子弹有概率换成另一颗"的附加文字（第 49 轮）。
## 没有换成另一颗的配置时返回空串（既有植物因此逐字不变）。
func _alternate_bullet_text() -> String:
	var alternate: Resource = alternate_bullet()
	if alternate == null:
		return ""
	return " alt=%s@%.0f%%" % [str(alternate.id), alternate_chance() * 100.0]
