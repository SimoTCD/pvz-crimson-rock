# 新增内容指南（植物 / 僵尸 / 关卡 / 波次）

> **面向谁**：人类贡献者（含业主）+ AI。
> 这份文件回答一个问题：**"我想加一株植物 / 一只僵尸 / 一个关卡，要动哪些文件、写哪些字段？"**
>
> ## 维护规则（AI 请先读这一段）
>
> 1. 这份文件是**代码的镜像**。任何一轮改动只要**新增 / 删除 / 改名了数据字段、改了缺省值、
>    加了新的行为开关或新的数据目录**，就必须**在那一轮里**把它改到与代码一致 ——
>    这写进了 `docs/PROJECT_RULES.md` 的 **"Keep the living documents current"** 一节
>    （连同 `HANDOFF_PROMPT.md` 与本文件各自的更新时机）。
> 2. **第 6 节的字段总表不要手改**：它由 `tools/update_doc_fields.gd` 从
>    `get_property_list()` 当场读出来生成，跑一次就刷新（命令见第 1 节）。
>    手工编辑会在下次运行时被覆盖。
> 3. 正文（第 2~5 节的步骤与例子）需要人 / AI 判断，因此**没有**自动生成：
>    改字段时请顺手核对"某一步里提到的字段名还对不对"。
> 4. 与代码冲突时**以代码为准**，并立刻回来改这份文件。
> 5. 业主看到的现象、以及"这一轮改了什么"，记录在 `docs/GAME_DESIGN_DETAILED.md`
>    （那份是**设计文档**，这份是**操作手册**；两者不要互相抄）。

---

## 1. 三十秒版本

加一株植物 / 一只僵尸 / 一个关卡都是**三步**：

1. **写数据**：在 `data/<类别>/<id>.tres` 建一个资源（用检查器新建，或照抄同类文件的文本）。
2. **加名字**：在 `translations/strings.csv` 加一行 `name.<类别>.<id>,中文,English`，
   然后**重跑一次导入**（否则游戏里显示的是原始键名）：

   ```
   Godot_v4.7-stable_win64_console.exe --headless --path . --import
   ```

3. **跑自检**（这是唯一"改完数据就能立刻验"的手段）：

   ```
   Godot_v4.7-stable_win64_console.exe --headless --path . -- --verify
   ```

   `--verify` 只读数据、不生成任何节点，**发现问题会逐条打印并以退出码 1 结束**。
   它检查什么见第 7 节。

想要自动刷新第 6 节的字段表：

```
Godot_v4.7-stable_win64_console.exe --headless --path . --script res://tools/update_doc_fields.gd
```

### 手写 `.tres` 的三条铁律

`.tres` 是**文本**格式，可以手改，但下面三类错误都会**悄悄毁掉数据**，
而且**都不会让你在游戏里看到一句"哪里错了"**：

* 第 1、3 类会让**整个文件解析失败** —— 于是"引用它的关卡、关卡表"一起坏掉；
* 第 2 类更阴：它**不报错**，只是把那个字段（以及同一行后面的内容）**静默吞掉**。

第 35 轮业主实测撞上的是第 1 类（`cherrybomb.tres` 里漏了一个逗号，于是三个文件
一起加载不出来，而当时主菜单只给了一句笼统的「找不到关卡表（工程数据有问题）」——
现在它会直接报出**是哪个文件**）：

1. **行尾的逗号**：`Array[Dictionary]([{...}]` 与 `{ "a": 1, "b": 2 }` 里，
   最后一项**不要**逗号，**中间**每一项都要有。
2. **字符串里的双引号必须转义**：`.tres` 的字符串用 `"` 包起来，因此
   `design_note` 里想写引号必须写 `\"`（或干脆用「」）——
   一个没转义的 `"` 会把后面的内容**静默吞掉**（字段看起来"没写"，其实是被吃掉了）。
3. **`[ext_resource]` / `[sub_resource]` 的 `id=` 不能重复**，`ExtResource("..")`
   必须引用一个真的存在的 id。

> 编辑器里改名 / 改字段时**优先用检查器**：手改文本可以，但改完一定要跑 `--verify`。
> 注意检查器不认的错误（例如 `id` 重复）只能在文本里看出来，而 `--verify` 两种都查。

---

## 2. 新增一个植物

**放哪**：`data/plants/<id>.tres`（`id` 与文件名一致是约定；自检不强制，但**行为脚本**
与**翻译键**都按文件名 / id 找，因此不要随心所欲）。

**脚本**：`res://core/data/plant_data.gd`（字段与缺省值见第 6 节）。

**最小例子**（这就是 `peashooter.tres` 的全部，去掉注释）：

```ini
[gd_resource type="Resource" load_steps=3 format=3]

[ext_resource type="Script" path="res://core/data/plant_data.gd" id="1_plant_data"]
[ext_resource type="Resource" path="res://data/bullets/pea.tres" id="2_bullet"]

[resource]
script = ExtResource("1_plant_data")
id = &"peashooter"
name_key = "name.plant.peashooter"
design_note = "……"
sun_cost = 3
cooldown_cs = &"fast"
attack_form = &"straight"
attack_interval_cs = 150
projectile_attack = {
"bullet": ExtResource("2_bullet"),
"directions": ["right"],
"shots_per_direction": [1],
"speed_px_per_cs": 0.96
}
behaviors = Array[StringName]([&"projectile_attack"])
```

**必填 / 最容易漏的三件事**：

| 要写什么 | 为什么 |
| --- | --- |
| `sun_cost` **或** `plant_food_cost` 至少有一个 > 0 | 两个都是 0 会被判成"数据无效、种不下去"（`--verify` 会报） |
| `name_key` 且它在 `strings.csv` 里 | 卡槽 / 图鉴显示的名字；缺了自检会报 |
| `behaviors`（会做事的植物） | 见下：**开关名 = 脚本文件名** |

**可选但推荐：简介**（第 42 轮新增；植物与僵尸都有，因为字段加在基类 `entity_data.gd` 里）：

```ini
description_key = "desc.plant.<id>"
```

它在两处出现：**选卡界面**里悬停 / 选中某一张卡时的简介，以及（僵尸的）**开场展示**时
悬停 / 单击弹出的小框正文。不写就用缺省文案 **"暂无简介"**。
⚠ 写了键却忘了往 `strings.csv` 加那一行，`--verify` 会报（否则屏幕上会显示原始键名）。

**图鉴的「故事」页签**（第 53 轮新增；同样在基类 `entity_data.gd` 里，植物 / 僵尸都有）：

```ini
story_key = "story.plant.<id>"
```

（也可以直接写字面文本 `story = "……"`，但那样只有一种语言；**推荐走 `story_key`**。）

读取的唯一入口是 `EntityData.resolved_story()`，优先级 `story_key` 译文 -> `story` 字面 -> **空串**；
没写就显示图鉴的 **"暂无故事。"**（不报错、不显示键名）。⚠ 写了 `story_key` 却忘了往
`strings.csv` 加那一行，`-- --verify` 会报（否则「故事」页签永远是"暂无故事"）。
它和简介 `description_key` 是**两个独立字段**：简介出现在选卡 / 开场展示，故事只出现在图鉴。

**图鉴「简介」页的属性条目与特性**（第 70 轮新增；植物 / 僵尸 / 场景都有）：

```ini
almanac_brief = {
"explosion_range": "",
"damage": ""
}
almanac_features = Array[String](["ui.almanac.feature.potatomine.arm_time"])
```

* `almanac_brief` 是**一个字典**：**键 = 那一行的属性名**（标题自动从翻译文件取），
  **值留空 = 内容自动读实际数据**。
  ⇒ 一条属性**一行**，**不需要 `ext_resource`、不需要 `sub_resource`**。
  ⚠ `.tres` 的字典语法**条目之间要逗号**（最后一项可以不要）。
* `almanac_features` 是**特性清单**：每条一个**翻译键**，**0..N 条**。
  特性排在属性条目**之后**；**没有声明 ⇒ 一条都没有**（那一整块不显示）。
  它**只影响图鉴显示**，任何玩法逻辑都不读它。
* ⚠ 两个字段都写在**共同基类** `core/data/almanac_brief_data.gd` 里
  （植物 / 僵尸走 `entity_data.gd`，场景 / 增益走 `almanac_entry.gd`，
  两个类**没有共同的祖先**，所以专门建了这个基类）。
* 常用的属性名（`health` / `defenses` / `damage` / `sun_efficiency` /
  `damage_efficiency` / `attack_range` / `explosion_range` / `bite_counter_damage` …）
  标题都是现成的；想自定义标题就在键前面写 `key:` + 翻译键。
* ⚠ 特性与属性的**翻译键都要往 `strings.csv` 加一行** ——
  `-- --verify` 会逐条核对（缺一个报一次）。

**`behaviors` 的约定（很重要）**：开关名就是 `gameplay/plant_behaviors/` 下的**文件名**。
`gameplay/entities/plant.gd` 按名字去 load 同名脚本，因此**加一个新行为不需要改任何分派代码**：

| 开关 | 干什么 |
| --- | --- |
| `projectile_attack` | 按 `attack_interval_cs` 发射 `projectile_attack.bullet`（平射 / 投掷都走它） |
| `explode_on_contact` | 有敌人进入**爆炸范围**（`on_death_effects` 的几何）时触发 |
| `pre_cast` | 收到"要出手了"后先等 `pre_cast_cs` 厘秒，再按 `kill_self_on_pre_cast` 杀死自己 |
| `fuse_on_plant` | 种下即触发引信（樱桃炸弹） |
| `counter_on_bite` | **被僵尸啃食时反击**（第 49 轮；黄油毛茛）：这一口没啃死 -> 立刻把 `bite_counter_bullet` 直接糊到啃它的那只僵尸身上，然后进入 `bite_counter_cooldown_cs` 冷却。**不主动攻击** |

> **第 49 轮起，行为模块还可以实现一个可选的 `on_eaten(source)`**：僵尸每咬一口、且这一口
> 没把植物咬死时，`Plant.take_eaten(source)` 会把它转给所有实现了该方法的模块
> （`source` = 咬它的那只僵尸）。它与 `tick(cs)` 是同一套"有这个方法就调"的约定 ——
> 加一种"被啃时的反应"**不需要改 `Plant` 里的任何分派代码**。
> 冰冻生菜那种"被啃 -> 前摇 -> 自爆"走的是同一条触发路径（`take_eaten` 里的
> `request_pre_cast()`），两者不冲突。

**第 49 轮新增的两个数据入口**（都写在 `PlantData` 上，字段表见第 6 节）：

| 想干什么 | 写什么 | 注意 |
| --- | --- | --- |
| 每次发射有概率换另一颗子弹（玉米投手 25% 改投黄油） | `projectile_attack` 里加 `"alternate_bullet": ExtResource("...")` + `"alternate_chance": 0.25` | 两个键**必须成对**；概率写 **0~1**（写 25 会被夹成 1.0 = 每发都是黄油，`--verify` 会报）；规则唯一实现在 `PlantData.bullet_for_shot(roll)`，平射与投掷共用 |
| 被啃时反击（黄油毛茛） | `behaviors` 里加 `counter_on_bite`；再写 `bite_counter_bullet`（一份 BulletData）+ `bite_counter_cooldown_cs`（厘秒） | 没写子弹 = 不能反击；写了冷却没写子弹 = `--verify` 报"写了一半"；反击是**瞬间命中**，伤害来源 `Damage.SOURCE_DIRECT`（绕过非全身防具） |


**叶绿素效果**同理，但住在 `gameplay/plant_food_behaviors/`（只在叶绿素时间里跑）。
要能被喂，`plant_food_duration_cs > 0` **且** `plant_food_behavior` 写了名字 ——
少一个就当"没有效果"，叶绿素不会被喂、也不会被扣。
**第 50 轮起 5 种，第 56 轮起共 10 种**：

| 想要的效果 | `plant_food_behavior` 写 | 还要写哪些字段 |
| --- | --- | --- |
| 本行匀速齐射 N 颗（豌豆射手） | `&"plant_food_volley"` | `plant_food_shot_count`（颗数）、`plant_food_spread_px`（纵向偏移）、可选 `plant_food_volley_start_cs`（从第几厘秒开始） |
| 在几个时刻各产一次阳光（向日葵） | `&"plant_food_sun"` | `plant_food_sun_times_cs`（**时刻**列表，不是间隔）；每次数量沿用 `sun_produce_amount` |
| 回满血 + 获得护甲（坚果墙 / 高坚果） | `&"plant_food_armor"` | `plant_food_armor`（指向 `data/armors/*.tres` 的一份 ArmorData） |
| 扔一颗地雷土豆、延迟生成新植物（土豆地雷） | `&"plant_food_mine_toss"` | `plant_food_action_cs`（第几厘秒扔）、`plant_food_spawn_delay_cs`（落地后多久生成，厘秒）、`plant_food_impact_haste`（投掷快慢） |
| 并集行爆炸 + 延迟齐射（寒冰射手） | `&"plant_food_freeze_volley"` | `plant_food_action_cs`、`plant_food_volley_start_cs`、`plant_food_shot_count`、`plant_food_effects`（要结算的爆炸） |
| 在第 N 厘秒打一颗指定的子弹（竹筒炮手） | `&"plant_food_delayed_shot"` | `plant_food_action_cs`、`plant_food_bullet`；可选 `plant_food_shot_speed_px_per_cs`（0 = 用普攻速度） |
| 匀速齐射 N 颗 + 末尾再打一颗大的（双发射手） | `&"plant_food_volley_finisher"` | `plant_food_shot_count`、`plant_food_volley_duration_cs`（齐射**只占前多少厘秒**）、`plant_food_action_cs`、`plant_food_bullet` |
| 回满血 + 一场偏心爆炸，范围内全体糊黄油（黄油毛茛） | `&"plant_food_butter_burst"` | `plant_food_action_cs`、`plant_food_effects`（圈出谁被波及的那场爆炸）、`plant_food_bullet`（糊脸用的那颗） |
| 叶绿素时间结束时炸一次全屏（冰冻生菜） | `&"plant_food_screen_burst"` | 只要 `plant_food_effects`；**不要**写 `plant_food_action_cs`（触发点是"时间结束"） |
| 向场上每一个敌人各投掷一颗（卷心菜 / 玉米投手） | `&"plant_food_screen_lob"` | `plant_food_action_cs`、`plant_food_bullet`；命中快慢沿用各自 `projectile_attack.impact_haste` |

⚠ 所有"时刻"字段都是**厘秒**（界面显示秒）：25 秒 = **2500**。
⚠ 新加一种效果 = 加一个 `.gd` + 在 `PlantData.PLANT_FOOD_BEHAVIOR_TOKENS` 里登记
（`--verify` 会拦"名字不在清单里"与"脚本不存在"）；**不要**在 `Plant` 里加 `if id == ...`。
⚠ **"打一发"只有一份实现**：`plant_food_behaviors/single_shot_runner.gd`
（出弹点 / 方向 / 速度 / 纵向偏移），齐射与单发都调它 —— 新效果要打子弹就复用它，
不要自己再写一遍"从哪发、往哪发"。
"齐射"这种会被两株植物共用的部分请复用 `plant_food_behaviors/volley_runner.gd`。
完整规则见设计文档 **6.2.6 / 16.55 / 16.56**。

**冷却**（`cooldown_cs`）有两种写法，**推荐写常量名**：

| 写法 | 含义 |
| --- | --- |
| `cooldown_cs = &"none"` | 0 厘秒 = **不受冷却限制**（奇兵植物的设计原则） |
| `cooldown_cs = &"fast"` | 500 厘秒（5 秒） |
| `cooldown_cs = &"medium"` / `&"slow"` / `&"very_slow"` | 1000 / 2000 / 4000 厘秒 |
| `cooldown_cs = 750` | 自定义：就用 750 厘秒 |

这五个常量的**唯一真值表**是 `core/cooldowns.gd`；要"整体调快游戏节奏"只改那里一处。
（检查器里这个字段是下拉框；要填自定义数字就把 `.tres` 的文本直接改成数字，
或者把字段的值类型切成整数。写错的记号会被 `--verify` 报出来，运行时按 `none` 处理。）

**植物类型**（`plant_type`）决定卡牌底色与"进哪一列卡槽"，见 `core/plant_types.gd`：

| `plant_type` | 底色 | 能被携带吗 | 出现在选卡界面的哪里 |
| --- | --- | --- | --- |
| `ordinary`（**缺省**） | 蓝绿 | ✅ | **左侧常规卡槽** + 常规页的卡网格 |
| `special` | 黄绿（= 叶绿素色） | ✅ | **左侧奇兵卡槽**（切到"奇兵植物"页时）+ 奇兵页的卡网格 |
| `fusional` | 紫 | ❌ **不能被携带** | **哪一列都不会出现**（只能靠普通植物融合种出来） |

"要花什么、受不受冷却与次数限制"**不由类型决定**，仍由上面那些字段各写各的。

> ### ⚠ 第 43 轮续踩过的坑：新植物"写好了却不在选卡界面里"
>
> 业主新增高坚果（`tallnut`）之后报"它没有出现在选卡界面"。根因是它的
> `plant_type` 写成了 **`fusional`** —— 而融合植物按设计**不能被携带**，
> 因此两列卡槽都不会出现它（双发射手就是这样被有意排除的）。
>
> **两道门都要过**，缺一个都会"看不见"：
>
> | 门 | 在哪 | 怎么检查 |
> | --- | --- | --- |
> | ① **类型能被携带** | `data/plants/<id>.tres` 的 `plant_type` | 只有 `ordinary` / `special` 会进卡槽；**`fusional` 永远不进**（它只能融合出来） |
> | ② **这一关的名单里有它** | `data/levels/<关卡>.tres` 的 `available_plants` | 不在名单里 = 这一关看不到它（"已解锁"这件事现在就是这份名单） |
>
> 两道门都过了还是看不到，就跑 **`-- --verify`**：
> 它现在会拦住"`available_plants` 里出现融合植物"这一类（第 43 轮续新增的检查），
> 也会报"名字键不在 `strings.csv` 里""消耗全是 0 所以种不下去"这些同类的静默错误。
>
> ⚠ **第 44 轮起第 ② 道门变了**：关卡不再需要写 `available_plants`（**留空 = 全部在册植物**），
> 关卡只写 `banned_plants` / `banned_zombies`。因此新植物只要：目录里有它、类型不是
> `fusional`、没有被这一关写进 `banned_plants`、并且玩家已解锁 —— 它就会出现。
> 上面的方框是第 43 轮那一版规则的历史记录，读"为什么看不见"时请以本节第 9.1 节为准。

---

## 3. 新增一个僵尸

**放哪**：`data/zombies/<id>.tres`，脚本 `res://core/data/zombie_data.gd`。
**最小的僵尸**就是只写 `id` / `name_key` / `spawn_cost`（`zombie.tres` 正是如此，
它同时是"`.tres` 只写覆写值"这条约定的回归样本）。

**要带防具**（路障、铁桶、手持盾牌……）：先建一个 `data/armors/<id>.tres`
（脚本 `res://core/data/armor_data.gd`），再把它放进僵尸的 `armors` 数组：

```ini
[ext_resource type="Resource" path="res://data/armors/cone.tres" id="2_armor"]
...
armors = Array[Resource]([ExtResource("2_armor")])
```

**防具的 `guard_direction` 是相对僵尸朝向的**（第 35 轮改名，`front` / `back`
是相对朝向的前后，不是屏幕左右）：`none` / `front` / `back` / `top` / `all`（缺省 `all` = 全身）。
`slot`（`helmet` / `shield` / `special`）**不**决定防护方向，那是两个独立字段。
⚠ "防护全身"的防具会**替本体抵挡**（含溢出转移）；**不是全身**的防具在
**范围效应**（爆炸）里与本体一起承受等量伤害（第 34 轮确立，见设计文档 3.12）。

> **同一份 `ArmorData` 也被"植物护甲"复用**（第 50 轮）：坚果墙 / 高坚果的叶绿素效果
> 引用 `data/armors/wallnut_plant_food.tres` / `tallnut_plant_food.tres`。
> 植物护甲**不看** `independent` / `magnetic` / `slot`，并且**溢出一律不转移**、
> 被碾压时改由护甲承受 1000 钝击（规则在 `Plant.take_damage()` 与 `Plant.crush()`，
> 不在数据里）。新增一份植物护甲只需要写 `id` / `name_key` / `health` / `defenses`。

**体型**：`size` 是记号（`tiny`/`small`/`medium`/`large`/`huge`），碰撞箱由
`core/entity_size.gd` 的表格决定；要精确覆盖就写 `body_size_override`。

**简介**（第 42 轮）：`description_key = "desc.zombie.<id>"` 就是**开场展示**时
悬停 / 单击那个小框里的正文（见上面"新增一个植物"里的说明）。

**故事**（第 53 轮）：`story_key = "story.zombie.<id>"` 是图鉴「故事」页签的正文，规则与植物
完全相同（`resolved_story()`；缺省"暂无故事。"）。

**BOSS 分组**（第 53 轮）：写 `is_boss = true` 就会从图鉴的「常规僵尸」移到「BOSS」页签。
⚠ 它**只影响图鉴分组，不参与任何玩法规则**（没有专属血量 / 抗性 / 出场规则）；缺省 false
= 常规僵尸。将来做真正的 BOSS 时，这个字段同时给图鉴与玩法判断用，**仍然只有这一处**。

### 3.1 ★ 第 58 轮：火炭（烧烤僵尸 Barbecuing Zombie）

业主要求的新机制（设计文档 **11.15**）：*速度 0.1、生命 350、cold damage weakness 0.5
（受到 1.5 倍 cold 伤害）、初始时用铁钳拿着烧红的火炭；遇到植物时**不进行常规啃食**，
而是把火炭按在植物上，每 33 厘秒一次、每次 100 点 fire damage；**一旦受到任何 cold 伤害，
或者进入 chilled 或 frozen 状态，火炭就会熄灭，熄灭后不会自行复燃**，熄灭后只能发动
和普通僵尸一样的啃食；**受到 fire 伤害会使火炭复燃**。*

**数据**（`data/zombies/barbecuingzombie.tres`）：

```ini
health = 350
move_speed_px_per_cs = 0.1
has_braised_coal = true          # 这一只是否手持火炭（缺省 false = 普通僵尸）
coal_attack_interval_cs = 33     # 火炭攻击间隔（厘秒）
coal_attack_damage = 100         # 每次伤害
coal_damage_type = &"fire"       # 伤害类型（也决定"什么伤害会复燃"）
coal_reach_px = 8.0              # 遇到植物的判定距离（占位值，业主未给）
vulnerability_multipliers = {&"cold": 0.5}   # cold damage weakness 0.5
```

⚠ **"cold damage weakness 0.5"用 `vulnerability_multipliers` 表达**，不是 `weaknesses`：
前者的语义是"提高每一击的百分比"（0.5 = ×1.5），后者是"从每一击里**加上**一个固定值"。
判据在 `core/damage.gd` 的第二段乘算。

⚠ **啃食一整套用缺省值**（业主要求"和普通僵尸一样"）—— 火炭亮着时根本不会去啃。

**代码落点**（`gameplay/entities/zombie.gd` 的"火炭"一节）：

| 规则 | 落点 |
| --- | --- |
| 出场时火炭是亮的 | `setup()` 里 `_coal_lit = data.has_braised_coal` |
| 遇植物不啃食、改按火炭 | `_tick_behavior()` 的 `_has_lit_coal()` 分支 |
| cold 伤害 / chilled·frozen -> 熄灭且**不自行复燃** | `_update_coal_on_damage()` + `_update_coal_on_condition()` |
| fire 伤害 -> 复燃 | `_update_coal_on_damage()` |

⚠ **"不自行复燃"是最重要的约束**：全文件里点亮 `_coal_lit` 的地方**只有两处**
（出场、fire 伤害复燃），没有任何"过几秒自己烧回来"的路径。

⚠ **`chilled` 与 `frozen` 是两个独立状态**（冻结**不会**自动带上寒冷）——
  熄灭判据必须两个都查。这是第 58 轮自测当场抓到的错（只判 `CHILLED` 会让
  "被冻住但没被冻冷"的烧烤僵尸火炭不熄）。

⚠ `_update_coal_on_condition()` 刻意放在 `advance()` 里 **`grid_host == null` 早退之前**：
熄灭是"这只僵尸自己的状态反应"，与场上有没有网格无关。

⚠ **暂不引入美术素材**，外观照旧由 `PlaceholderVisual` 画成体型 `medium` 的占位块
（业主原话："外观可以不用管"）。

---

## 4. 新增一个关卡

**三步**：

1. `data/levels/<id>.tres`（脚本 `res://core/data/level_data.gd`）：
   只写"本关真正关心的"字段，其余走缺省值。
   - ⚠ **文件名（去扩展名）必须等于 `id`，且 `name_key` 必须是 `name.level.<id>`** ——
     第 54 轮业主确立的命名规范（设计文档 **2.17**），`--verify` 会查；
   - **`id` 的形状**（冒险模式关卡，含教程关）：`场景_第几关`，**序号从 1 数起**。
     正式关 `1_1` / `1_2` / …、教程关 `tutorial_1` / …、测试关 `test_1` / …；
     "场景" = 选关界面的一页（显示名走翻译键 `name.scene.<场景>`）。
     其他模式的命名规则业主说暂不确立；
   - **`map_type`**（第 42 轮）：缺省 `&"lawn"`。**只声明它就够了** ——
     草坪的 **5 行 9 列**由 `core/map_types.gd` 给（`lawn_rows` / `lawn_cols` 的缺省值
     是 `0` = "用地图类型给的行列数"，**不要**再显式写一遍）。
     想做一张 6 横行的草坪关就显式写 `lawn_rows = 6`。
   - `available_plants`：本关**能出现的植物**（顺序 = 卡槽顺序）。它是**唯一**的名单，
     Battle 按 `plant_type` 把它过滤成左列（普通）与右列（奇兵）；`fusional` 两边都不进。
     **第 44 轮起留空 = 全部在册植物**（教程关想限定植物时才写白名单）。
   - `waves`：一串 `WaveData` **子资源**（见下）。
   - **`zombie_lineup`**（第 42 轮）：**开场演出要展示哪些僵尸、各展示几个**
     （`[{"zombie_id": &"zombie", "count": 3}]`，`count` 缺省 1；第 44 轮起推荐写 id 字符串）。
     **留空 = 自动读"这一关会解锁的所有僵尸"每种一只**，因此绝大多数关卡一个字都不用写。
     要"什么都不展示"就写 `zombie_lineup_overridden = true` + 留空。
   - **`banned_plants`**（第 42 轮续）：**这一关禁止玩家携带的植物**
     （推荐写 id 字符串 `["tanglekelp"]`，缺省空 = 不禁用任何植物）。
     被禁用的植物在选卡界面里**置灰 + 一个小锁**，点它**不会进卡槽**（有一句提示），
     但玩家**照旧看得到**它的预览块 / 名字 / 简介 / 查看图鉴按钮，
     并且简介下面多一行红字 "当前关卡不能使用 %s"。
   - 出怪时间 / 难度系数 / 初始阳光等都有缺省值，缺省值见第 6 节的 `LevelData`。
2. **波次**：每一波是一个 `WaveData` 子资源（脚本 `res://core/data/wave_data.gd`），
   写在同一个 `.tres` 的 `[sub_resource]` 里：

   ```ini
   [sub_resource type="Resource" id="WaveData_w1"]
   script = ExtResource("2_wave_data")   # 关卡的 ext_resource 里要有 wave_data.gd
   design_note = "第 1 波：小波"
   spawn_budget = [1, 2, 2]              # 标量 = 三档通用；数组 = 由易到难
   plant_food_this_wave = [0, 1, 1]
   unlock_zombies = [&"zombie"]          # 第 44 轮起推荐写 id 字符串
   ```
   几件常被问的事：
   - `unlock_zombies` **累积**生效（这一波解锁的，后面几波一直有效），
     也可以写成"带难度标签"的字典（见 `wave_data.gd` 文件头）。
   - `extra_spawns` = 免费的额外固定出怪（旗帜波缺省出一只旗帜僵尸，
     由 `LevelData.default_flag_extra_spawns` 给；要"明确不要"就写
     `extra_spawns_overridden = true` + 空数组）。
   - `overridden_spawns` = 这一波**只**出这些（跳过正常的预算出怪）。
   - 预算会乘上关卡的 `spawn_budget_factors`（按难度）之后才是真正拿到的点数。
3. **注册进关卡表**：把新关卡加进 `data/campaigns/adventure.tres` 的 `levels` 数组，
   **顺序 = 玩家看到的顺序**：

   ```ini
   [ext_resource type="Resource" path="res://data/levels/tutorial_1.tres" id="2_tutorial_1"]
   ...
   levels = Array[Resource]([ExtResource("2_tutorial_1")])
   ```
   - 同一场景的关卡必须是**连续的一段**，序号从 1 连续编到 N（`--verify` 会查）；
   - `tutorial_levels` = 最前面几关是教程关（**这些关的场景必须叫 `tutorial`**）；
     通关最后一把教程关 = 解锁正式冒险与选关界面（设计文档 **11.14**）；
   - 测试关（`test_N`）**不要**注册进冒险关卡表。

⚠ 忘了第 3 步 = 新关卡谁也进不去；`--verify` 会检查"关卡表里的关卡都能加载"。

### 4.1 ★ 第 58 轮：关卡的**通关奖励**（解锁什么由关卡文件自己定义）

业主要求（设计文档 **11.15**）：*"在每个关卡通关的时候，让关卡文件去定义玩家首次通关这个
关卡后可以解锁 / 获得什么东西，以及除了首次之后的每次通关这个关卡后可以解锁 / 获得什么东西。"*

**写法（推荐 id 字符串，不需要导入任何资源）**：

```gdscript
# data/levels/1_1.tres
first_clear_reward_ids = ["iceberglettuce"]   # 首次通关：解锁冰冻生菜
repeat_clear_reward_ids = []                  # 之后每次通关：留空
```

三条必须知道的规则：

| 规则 | 说明 |
| --- | --- |
| **首次与重复互斥** | 首次通关**只**给 `first_clear`，**不叠加** `repeat` |
| **都是"解锁"，不是"发放"** | 目前只支持解锁植物 / 功能 / 增益；金币宝石是 F4 预留字段 |
| **僵尸不在这里** | 僵尸是"**解锁关卡**时"就解锁为可查看的（见 4.3），与通关奖励是两件事 |

`kind` 由 id 自动推断（`core/data/level_data.gd::_reward_from_id()`）：
功能记号 → `feature`；在册植物 → `plant`；其余 → `perk`。
需要显式指定种类时用资源写法（元素是 `LevelReward`）：

```gdscript
[ext_resource type="Resource" path="res://data/rewards/r_snowpea.tres" id="3_r_snowpea"]
first_clear_rewards = Array[Resource]([ExtResource("3_r_snowpea")])
```

**七种"功能"记号**（`core/unlocks.gd::ALL`，**唯一出处**）：

| 记号 | 业主要求的名字 | 解锁之后 |
| --- | --- | --- |
| `shovel` | 铲子 | 右下角出现铲子按钮；同时点亮图鉴「铲子」增益 |
| `mower` | 割草机 | 每关建小推车；同时点亮图鉴「割草机」增益 |
| `plant_food` | 叶绿素 | 叶绿素 HUD 可见、僵尸携带的叶绿素会发、可以种奇兵植物 |
| `special_plants` | 奇兵植物栏 | 选卡界面出现第二个页签、战场上多一列卡槽 |
| `currency` | 货币 | 选关界面显示金币 / 宝石 |
| `almanac` | 图鉴 | 主菜单与选关界面出现图鉴按钮 |
| `fusion` | 融合种植 | 可以融合种植；**图鉴里的融合页签同时变为可查看** |

⚠ `feature` 与 `perk` 怎么选：**铲子 / 割草机 / 叶绿素这类"既是功能又是图鉴增益"的**
写 `feature`（会自动连带点亮对应增益，见 `core/unlocks.gd::FEATURE_PERK_IDS`）；
只有"纯增益、不是玩法功能"的才写 `perk`。

### 4.2 ★ 第 58 轮：只有中间几行草坪（裸泥土地）

教程关只启用**中间几行**草坪，其余是**裸泥土地**——既不能种植物，也不会出僵尸：

```gdscript
centered_lawn_rows = 3   # 5 行草坪里只有索引 1/2/3 是草坪（教程-1 写 1）
```

- **写"几行"而不是"哪几行"**：业主要求的表述一直是"中间 N 行"，而 5 行草坪的
  居中集合是唯一的；写成行号名单会在将来做 6 行地图时**静默错位**。
- **必须是奇数**（`4` 会得到"上面 2 行、下面 1 行"这种不对称结果）——
  `--verify` 会报出来。
- 缺省 `0` = 全部行都是草坪（绝大多数关卡的样子，逐字不变）。
- 唯一读取入口：`LevelData.is_lawn_row()`。种植（`planting.gd`）、出怪
  （`wave_spawn_queue.gd`）、自测都问它。
- **第 61 轮起它有视觉表现**：被禁用的行在画面上是**泥土棕 `#80684b`**
  （格线描边 `#6a5a40`，与泥土色接近），作为"这一行不能种植"的提示
  （`ui/debug_paint.gd` 的 `COLOR_DIRT` / `COLOR_DIRT_STROKE`，见设计文档 **16.65**）。
  于是"某一关只开几行"在屏幕上**一眼可见** —— 调这个字段时留意观感。

### 4.3 ★ 第 58 轮：僵尸与场地在**解锁关卡**时就解锁

业主要求：*"当玩家解锁一个新的关卡时，这个新关卡会出的所有种类的僵尸都会被解锁为
玩家可查看"*；场地（场景）同理。

- **判据 = `LevelData.spawnable_zombies()`**（在册 ∧ 未被本关禁用），
  也就是"这一关允许谁出场"—— 被本关禁用的那些**不会出**，因此不解锁。
- 落点：`core/progression.gd::on_level_unlocked()`，由战斗层在关卡开始时调用。
- ⚠ **第一关永远是可玩的**（`CampaignData.is_level_unlocked()` 的既有规则），
  因此它**从来没有触发过** `on_level_unlocked()` ——
  `on_level_cleared()` 里额外兜底一次，否则新玩家通关教程-1 之后图鉴里仍然一只僵尸都看不到。

### 4.4 ★ 第 58 轮：僵尸出场顺序与"本关不发叶绿素"

- **僵尸出场**用 `banned_zombies` 表达（"这一关不要谁"），波次用 `unlock_zombies`
  表达"第几波开始出谁"。第 58 轮业主指定的顺序见设计文档 **11.15** 的表。
- **本关不发叶绿素**用关卡级开关表达，**不要**逐波写 `plant_food_this_wave = 0`：

  ```gdscript
  suppress_plant_food = true   # 本关所有波次一律不发叶绿素
  ```

  为什么不用逐波写 0：业主后续给关卡加一波怪时很容易忘了把叶绿素也写 0，
  于是玩家在叶绿素系统还没解锁时就拿到了叶绿素。关卡级开关让"本关不发"
  成为**关卡的一个属性**，新加的波次自动继承。

### 4.5 ★ 第 60 轮：关卡在屏幕上**显示成什么名字**

战斗中屏幕上方那行 `第 1-1 关  (普通)` 的**关卡名**由三个规则依次决定
（实现 `ui/level_title.gd::display_name()`，设计文档 **16.64** ②）：

| 优先级 | 写法 | 屏幕上显示 |
|---|---|---|
| 1 | `custom_name = true` + `name_key = "<你自己的键>"` | **整段覆盖** = `name_key` 在 `translations/strings.csv` 里的译文 |
| 2 | 什么都不写（冒险模式） | `第 %s 关`（中）/ `Level %s`（英），`%s` 由 `id` 生成：`_` → `-`、数字原样、`tutorial` → `教程` / `Tutorial` |
| 3 | 非冒险模式（调试 / 直开） | 原始 `id` 原样显示 |

- **`custom_name = true` 但 `name_key` 是空串**：这一条**不生效**，自动退回第 2 条
  （不会报错，与其它字段一样"没写就是没写"）；
- 自定义键名**自己起**（不用遵守 `name.level.<id>` 那套），但**必须写进
  `translations/strings.csv` 的中英两列**，否则那一列语言显示键名本身；
- ⚠ `name_key` 在**规则 2** 下仍是 `name.level.<id>`（第 54 轮命名规范要查它），
  只是那时它**不参与**屏幕显示 —— 别为了显示效果去改 `name_key`，用 `custom_name`。

### 4.6 ★ 第 62 轮：波次进度条与选关界面记忆 —— **关卡作者什么都不用做**

两处第 62 轮改的都是**表现层**，与关卡数据完全解耦，写 `.tres` 时不必理会：

- **波次进度条**（`ui/wave_progress_bar.gd`）：填充改由 `wave_started` 驱动
  （第 60 轮挂在 `wave_cleared` 上，而那个信号在正常游玩中几乎不触发，
  业主实测 1-1 看不到绿色，第 62 轮已修）。总波数与旗帜波位置**照旧从
  `waves` 数组读**：`is_flag_wave = true` 的波自动有红旗 + 淡黄刻痕，
  普通波自动有 33% 白刻痕 —— 与之前逐字一致，**没有新字段、没有新写法**。
- **选关界面记忆上次退出的场景**（`ui/level_select_panel.gd` +
  `core/player_profile.gd::last_level_select_scene`）：这是**档案字段**，
  不是关卡 / 场景数据。场景表（`CampaignData` 的场景列表）增删场景时，
  旧档案里失效的场景 id 会**自动回落缺省场景**，不需要数据迁移。

### `.tres` 里的 id 编号约定

同一份 `.tres` 里会有多个 `[ext_resource]`，**id 只是文件内部的别名**，
但本工程沿用一套好认的编号（`--verify` 不强制，人看着方便）：

| 用在哪 | 建议的 id |
| --- | --- |
| 脚本 | `1_level_data` / `2_wave_data` / `1_plant_data` / `1_zombie_data` … |
| 植物引用（关卡里） | `101_card`、`102_card` … |
| 僵尸引用（关卡 / 波次里） | `201_zombie`、`203_coneheadzombie` … |
| 其它被引用的资源 | `2_bullet` / `2_armor` 之类，跟着脚本后面排 |

---

## 5. 顺带：子弹、融合配方与预制爆炸范围

- **子弹** `data/bullets/<id>.tres`（脚本 `res://core/data/bullet_data.gd`）：
  伤害写在 `damages` 数组里（一项一种伤害），命中行为由 `on_hit`
  （`vanish` 消失 / `pierce` 穿透 / `explode` 爆炸）与 `on_hit_effects` 决定。
  植物发什么子弹由植物自己的 `projectile_attack.bullet` 指定（不写 = 缺省豌豆）。
  **占位形状**（第 47 轮）由 `shape` 决定：`rect`（缺省）/ `circle` / `star` / `bamboo`
  （星星每步自转、竹笋朝速度方向，见设计文档 **2.5.2**）。⚠ 写错一个字母会**静默退回矩形**，
  `-- --verify` 会报出来。
  - **命中状态**（第 49 轮起效应类型写作 `"type": "condition"`；旧写法 `status` 已被
    `--verify` 拦截）：例如
    `{"type": "condition", "condition": &"buttered", "duration_cs": 600, "skip_if_armor_absorbed": true}`。
    `skip_if_armor_absorbed` 的含义：这一击若被**独立防具**完全吸收（本体没吃到伤害），
    就不给本体上这个状态（冰豌豆的寒冷、黄油的黄油糊脸都用它）。
  - **第 49 轮的两个新子弹**：玉米粒 `kernel`（5×5、`#f6ee44`、20 钝击、无穿透、命中消失）
    与黄油 `butter`（8×10、`#f8e8aa`、50 钝击、无穿透、命中消失、给 6 秒 `buttered`）。
    黄油有两个来源：玉米投手 25% 概率**投掷**它（普通远程命中）；黄油毛茛被啃时**直接命中**
    啃它的僵尸（`Damage.SOURCE_DIRECT`，绕过非全身防具）。
  - ⚠ **第 55 轮起子弹的 `name_key` 必须在 `strings.csv` 里**（此前只查"非空"）：
    键写 `name.bullet.<id>`（例如 `name.bullet.big_pea`）。它会显示在图鉴的数值表里，
    键不在翻译表里 -> 屏幕上直接显示原始键名。`-- --verify` 会报出来。
  - ⚠ **复制一份已有子弹来改数值时，务必改掉 `id` 与 `name_key`**：
    业主第 55 轮复制 `pea.tres` 做出"大豌豆"时漏改了 `id`，于是两份文件的 id 都是 `pea`
    -> `-- --verify` 报"子弹 id 重复：pea"。命名原则与关卡一样（见第 4 节）：
    **文件名 == id == `name_key` 在 `name.bullet.` 之后的部分**。
  - **第 55 轮业主手写的三份子弹**（只有数值区别、没有行为区别）：
    `big_pea`（160 钝击、10×10、圆形）、`big_cabbage`（100 钝击、12×12）、
    `he_bamboo_rocket`（200 穿刺 + 爆炸）。⚠ 它们**目前还没有植物引用**（占位数据）。

- **爆炸的命中效应**（子弹或植物亡语里的 `type = "explosion"`）第 47 轮起可以：
  ① 用 `"range": &"<id>"` 引用**预制爆炸范围**（见下一条；`potatomine` / `cherrybomb` /
  `doomshroom` / `row` / `column` / `screen`）；② 用 `"knockbacks": [{direction, distance_px,
  duration_cs}]` 附带**击退**（子弹命中效应里 `direction` 可写 `&"travel"` = 沿这发子弹的
  飞行方向；其它地方必须写 `Vector2`）。规则见设计文档 **2.18 / 3.13 / 3.14**。
- **预制爆炸范围** `data/explosions/<id>.tres`（脚本 `res://core/data/explosion_range.gd`）：
  只写"几何 + 波及行"—— `id` / `shape`（`rectangle` / `circle` / `screen`）/ `width_px` /
  `height_px` / `radius_px`（**存半径**，业主给直径时除以 2）/ `row_scope`
  （`same` / `adjacent` / `any`）/ `design_note`。**文件名约定 = id**。加一份见第 **9.8** 节。
- **融合配方** `data/fusion_recipes/<产物id>.tres`（脚本 `res://core/data/fusion_recipe.gd`）：
  **只写三个 id 字符串** —— `plant_a_id` + `plant_b_id` → `result_id`（外加 `enabled` 与
  `design_note`）。**配方无序**（A+B 与 B+A 是同一条）；**文件名约定 = 产物 id**。
  ⚠ 第 45 轮起融合**已经接入种植流程**（`core/fusion.gd` 是唯一查找层）：
  把卡 A 种在已有植物 B 的格子上、且 `(A, B)` 命中配方时，A 被正常消耗、B 原地变成满血的
  全新产物 C。规则见设计文档 **5.1~5.4**；加一条配方见第 **9.7** 节。
  ⚠ 产物**未解锁**或被本关 `banned_plants` **禁用**时视为不能融合（按"格子已占"处理、0 消耗）。

---

## 5.1 档案面板与档案操作（第 55 轮新增的交互层）

> 这一节讲的是**玩家档案**（存档）相关的界面操作，不涉及任何 `.tres` 数据。

### 5.1.1 三个按钮 + 三个弹窗

档案面板左下角只有三个按钮（**输入框在第 55 轮被搬进了弹窗**）：

| 操作 | 弹窗 | 弹窗里的东西 |
|---|---|---|
| 新建 | 起名弹窗 | 输入框 + [🎲 骰子][确定][取消] |
| 重命名 | 起名弹窗 | 同上，**预填当前档案名** |
| 删除 | 删除确认弹窗 | 不可逆警告 + [确定][取消] |

另有第四种弹窗：**重名确认**（"你希望把档案重命名成 %s 吗？"），由前两种弹窗触发。

**改档案相关的东西时要看的地方**：

| 想改什么 | 去哪 |
|---|---|
| 弹窗的尺寸 / 内边距 / 按钮宽度 | `ui/profile_panel.gd` 的 `NAME_DIALOG_SIZE` / `DELETE_DIALOG_SIZE` / `CONFLICT_DIALOG_SIZE` / `DIALOG_PADDING` / `OK_BUTTON_WIDTH` / `CANCEL_BUTTON_WIDTH` / `DICE_BUTTON_WIDTH` |
| 弹窗的文案 | `translations/strings.csv` 的 `ui.profile.*`（`dialog_title_*` / `conflict` / `delete_warning` / `name_empty` / `last_profile` / `ok` / `cancel` / `dice`） |
| 随机名字的两张词表 | `core/random_names.gd` 的 `ADJECTIVES` / `NOUNS` |
| 重名后缀的格式 | `core/random_names.gd` 的 `unique_name()`（当前是 `" (%d)"`） |
| "最后一个档案不能删"这条规则 | `ui/profile_panel.gd` 的 `_last_profile` |
| 内测调试开关 | `core/beta_mode.gd` 的 `ENABLED`（改成 `false` = 正式版，隐藏并禁用） |
| **调试开关本身在哪** | 第 57 轮起它在**存档管理页面**（`ui/profile_panel.gd`），**不在设置面板里** |
| 「新建全解锁存档」按钮 | `ui/profile_panel.gd` 的 `_create_unlocked_profile()` + `core/player_profile.gd::unlock_everything()` |

### 5.1.2 设置项现在**跟随设备**（除难度外）

第 57 轮起，设置项分成**两个来源**（业主要求）：

| 归属 | 存在哪 | 唯一实现 |
|---|---|---|
| **设备设置**（除难度外的全部） | `user://saves/settings.json` | `core/device_settings.gd`（新文件） |
| **难度** | 玩家档案的 `settings` 字段 | `core/game_settings.gd::to_profile_dict()` |

**加一个新的设置项时**（比如以后加一个"音效品质"）：

1. 在 `core/game_settings.gd` 的 `DEFAULTS` 里加缺省值 + 一个静态变量；
2. 在 `to_device_dict()` 里**加上**它（设备设置走这条）；
3. **不要**加进 `to_profile_dict()`（那里只有难度）；
4. 在 `from_dict()` 里读它（⚠ 它**不**受 `read_difficulty` 影响）；
5. 翻译键写进 `translations/strings.csv`。

⚠ **老存档兼容**：设备设置文件还不存在时，`DeviceSettings.load_device_settings(fallback)`
会用**当前存档的旧 `settings`** 当初始值写一份 —— 玩家调好的音量不会被打回缺省。

⚠ `load()` 这个函数名**会与引擎的 `ResourceLoader.load()` 撞名** ——
新写的静态函数别叫 `load`（本轮踩过，报 "Too few arguments for load() call"）。

### 5.1.3 存档栏那一行显示什么

`core/profile_summary.gd`（新文件）是**唯一实现**：

| 想改什么 | 去哪 |
|---|---|
| 关卡名的显示格式（教程 `T-1` / 正式 `1-1`） | `ProfileSummary.level_label()` |
| "X周目" | `ProfileSummary.loop_label()` / `playable_loop()` |
| 奖杯数 / 最大奖杯数 | `ProfileSummary.trophy_count()` / `trophy_max()` |
| 难度的颜色 | `core/difficulty.gd` 的 `COLOR_EASY` / `COLOR_NORMAL` / `COLOR_HARD` + `color()` |

### 5.1.4 按键提示（第 59 轮新增）

按键提示的**全部规则**在 `core/key_hints.gd`（新文件）—— 提示要画在**五个地方**、
分属**四个控件**，所以那里是**唯一实现**。

| 想改什么 | 去哪 |
|---|---|
| 常规植物卡的提示文字（`1` `2` `3` …） | `KeyHints.REGULAR_KEYS` |
| 奇兵植物卡的提示文字（`Q` `W` `E` `R` `T` …） | `KeyHints.SPECIAL_KEYS` |
| 叶绿素 / 铲子 / 慢动作 / 倍速的键 | `KeyHints.PLANT_FOOD_KEY` / `SHOVEL_KEY` / `SLOW_KEY` / `FAST_KEY` |
| **五组字号**（常规卡 / 奇兵卡 / 慢动作+倍速 / 叶绿素 / 铲子） | `KeyHints.SIZE_*` |
| 颜色与描边 | `KeyHints.COLOR_TEXT` / `COLOR_OUTLINE` |
| 提示画在哪（左边 / 右边 / 右下角） | `KeyHints.ALIGN_LEFT_OF` / `ALIGN_RIGHT_OF` / `ALIGN_BOTTOM_RIGHT` |
| **显示**判据（提示要不要画） | `KeyHints.visible()`（第 64 轮起；三态的第一维） |
| **生效**判据（快捷键还有没有用） | `KeyHints.shortcuts_enabled()`（第 64 轮起；三态的第二维） |
| 设置项本体 | `GameSettings.key_hints_mode`（**设备设置**，缺省 0 = 显示且启用；见 **5.1.7**） |

⚠ **键位表不是连续的** —— 换算必须用 `KeyHints.special_key_code()`（显式查表），
**不能**写 "KEY_A + 下标"（那会撞上 `D` 铲子 / `S` 慢动作 / `V` 倍速 / `F` 叶绿素）。

⚠ **加一个新的"带快捷键的按钮"**时，要做三件事：
① 在 `core/key_hints.gd` 加键位与字号常量；② 在那个控件的 `_draw()` 末尾调
`KeyHints.draw_hint()`；③ 在 `gameplay/battle/battle.gd::_input()` 里接上那个键
—— **并且**在那个键的响应点前面加一道 `_shortcuts_enabled()` 判定，
否则「隐藏且禁用」那一档关不掉它。

### 5.1.5 ⚠ 两条容易踩的坑

1. **复制一份已有 `.tres` 改数值时，务必改掉 `id` 与 `name_key`** ——
   引擎不会报错，但 `-- --verify` 会报"子弹 id 重复"（业主第 55 轮真踩过）。
2. **反复开关同一个自绘弹窗时，关闭要先 `remove_child()` 再 `queue_free()`** ——
   `queue_free()` 是延迟释放，旧节点本帧仍会发 `draw` 信号，于是 Godot 报
   *"Drawing is only allowed inside this node's `_draw()`"*。详见交接文档 **4.88**。

### 5.1.6 「允许拖曳操作」设置项（第 64 轮新增）

关卡内**拖曳操作**（按住植物卡 / 铲子 / 叶绿素拖到目的地松手）可以被玩家关闭，
关闭后**只能使用点选操作**。它是**设备设置**（不在玩家档案里），缺省**开**。

| 想改什么 | 去哪 |
|---|---|
| 缺省值（**开**） | `core/game_settings.gd::DEFAULTS["allow_drag_operations"]` |
| 归属分组（辅助功能页） | `core/game_settings.gd::GROUPS[GROUP_ACCESS]` |
| 运行时读取 | `GameSettings.allow_drag_operations`（`Battle._drag_input_allowed()` 每帧现读） |
| 落盘 | `core/game_settings.gd::to_device_dict()` / `from_dict()`（走 `user://saves/settings.json`） |
| 界面上的下拉框 | `ui/settings_panel.gd::FIELD_ALLOW_DRAG` / `DRAG_OPTIONS` / `_drag_label()` |
| 选项文字 | `translations/strings.csv` 的 `ui.settings.allow_drag`（复用 `ui.settings.on` / `ui.settings.off`） |

⚠ **它用的是下拉菜单框（`OptionButton`），不是开关** —— 业主要的是"下拉菜单框选项"。
加新选项时走 `_add_choice_row()`，别用 `_add_toggle_row()`。

⚠ **关掉这个设置只影响"能不能拖"，不影响"能不能点"** ——
点选路径（`ui/seed_pack.gd` 的 `_gui_input()`）完全独立于拖曳，
关掉后行为与本功能上线前**逐像素一致**。

### 5.1.7 「快捷键」三态设置（第 64 轮新增）

关卡内**屏幕上那行快捷键提示**（`1 2 3` / `Q W E R` / `F` / `D`）能不能看见，
以及那些**快捷键本身**还有没有用，是**两件独立的事**。业主要的是一个下拉框：

| 值 | 含义 | 提示显示 | 快捷键生效 |
|---|---|---|---|
| `0` | **显示且启用**（缺省） | 是 | 是 |
| `1` | 隐藏但启用 | 否 | **是** |
| `2` | 隐藏且禁用 | 否 | **否** |

| 想改什么 | 去哪 |
|---|---|
| 缺省值（**显示且启用**） | `core/game_settings.gd::DEFAULTS["key_hints_mode"]` |
| 三个常量 | `core/game_settings.gd::KEY_HINTS_SHOW_ENABLED` / `KEY_HINTS_HIDE_ENABLED` / `KEY_HINTS_HIDE_DISABLED` |
| 归属分组（辅助功能页） | `core/game_settings.gd::GROUPS[GROUP_ACCESS]` |
| **显示**判据 | `core/key_hints.gd::visible()` |
| **生效**判据 | `core/key_hints.gd::shortcuts_enabled()` |
| 落盘 | `core/game_settings.gd::to_device_dict()` / `from_dict()`（走 `user://saves/settings.json`） |
| 界面上的下拉框 | `ui/settings_panel.gd::FIELD_KEY_HINTS_MODE` / `KEY_HINTS_OPTIONS` / `_key_hints_label()` |
| 选项文字 | `translations/strings.csv` 的 `ui.settings.key_hints.*`（四个键） |

⚠ **它取代了第 59 轮的布尔开关「显示按键提示」** —— 旧开关只能管"显示"，
管不了"禁用"。旧字段 `show_key_hints` **仍留在设置文件里**，只为了让
**老存档**读得进来（`from_dict()` 的迁移：`false` -> "隐藏但启用"，
`true` -> "显示且启用"，**不改变任何人的行为**）。

⚠ **暂停（`ESC` / 空格）不受"禁用"影响** —— 那是"暂停"，不是快捷键。

### 5.1.8 ⚠ 加一个"影响界面显示的设置"时要做的事（第 64 轮踩出来的）

第 64 轮业主实测"快捷键的隐藏/禁用设置不生效"，根因不是判据写错，而是
**没人重画**。写新设置时按这四条自查：

1. **`DEFAULTS` / `GROUPS` / `static var` / `_apply_field_default()` /
   `to_device_dict()` / `from_dict()`** —— 六处都要接线，缺一处就不落盘。
2. **判据函数放在"唯一实现"那个文件里**（例：按键提示的一切在
   `core/key_hints.gd`），别在各个控件里各写一份。
3. ⚠ **`Battle._on_settings_changed()` 里必须有一条"重画受影响控件"的分支** ——
   判据哪怕写成"每次 `_draw()` 现读"，**`CanvasItem` 不重画画面就不会更新**。
   现成的入口是 `Battle._refresh_key_hints()`（覆盖那五处）。
4. ⚠ **闸门要放在"唯一入口"上，并确认它盖住了全部调用点** ——
   例：第 42 轮那道 `prebattle_active()` 闸门写在铲子之前，
   漏掉了它后面那行叶绿素 HUD（业主能点到叶绿素图标就是这么来的）。

### 5.1.9 手上东西的指针预览（第 64 轮新增，第 64 轮第二批改过）

玩家手上拿着东西时，那个东西会**跟着鼠标 / 手指**画出来（`ui/hand_preview.gd`，
新文件）。

| 想改什么 | 去哪 |
|---|---|
| 预览长什么样（卡 / 铲子 / 叶绿素三种） | `ui/hand_preview.gd` 的 `_draw_card_preview()` / `_draw_shovel_preview()` / `_draw_food_preview()` |
| 预览相对指针的偏移与缩放 | `ui/hand_preview.gd::OFFSET` / `SCALE` |
| 什么时候显示 | 两个条件同时成立：手上有东西 **且** 玩家有鼠标或手指正接触屏幕（`set_pointer()`） |

⚠ **加新的"手上能拿的东西"时**（比如将来加了手雷），要同步两处：
① `ui/hand_preview.gd` 加一种画法；② `gameplay/battle/battle.gd::_drag_source_at()`
加一种命中来源。**别去改 `hand.gd` 的结构** —— 它是"手上拿着什么"的唯一真相，
新东西应该走 `Hand.select_xxx()` 那套既有方法。

⚠ **第 64 轮第二批**：植物那一支已从"画卡牌外观"改成**画植物占位图形**
（业主要求：*"显示的预览应当是植物的图形……暂时是显示植物的占位图形"*）。
做法是持有一个**真的** `gameplay/placeholder_visual.gd` 子节点
（`_ready()` 预建、平时 `visible = false`、每帧 `configure()` + 摆位），
**不重画一遍** —— 于是预览与场上那株永远一致，美术接入（G1）时自动跟着换。
⚠ 名字与右下角消耗圆**保留**（玩家要认得出"手上是哪一个、还剩多少钱"），
去掉的是**卡面本身**（`PlantTypes.card_color()` 那层纯色卡面）。

---

## 6. 字段总表（**自动生成，别手改**）

<!-- FIELDS:BEGIN -->
<!-- 本段由 tools/update_doc_fields.gd 生成；手工改动会在下次运行时被覆盖 -->

### 通用字段（所有实体都继承）

`res://core/data/entity_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `description` | String | （空字符串） |  |
| `description_key` | String | （空字符串） |  |
| `story` | String | （空字符串） |  |
| `story_key` | String | （空字符串） |  |
| `tags` | Array | （空数组） |  |
| `defenses` | Dictionary | （空字典） |  |
| `weaknesses` | Dictionary | （空字典） |  |
| `resistance_multipliers` | Dictionary | （空字典） |  |
| `vulnerability_multipliers` | Dictionary | （空字典） |  |
| `immunities` | Array | （空数组） |  |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 植物 PlantData

`res://core/data/plant_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `plant_type` | StringName | `&"ordinary"` | 枚举：`ordinary` / `fusional` / `special` |
| `sun_cost` | int | `0` |  |
| `plant_food_cost` | int | `0` |  |
| `cooldown_cs` | 任意（数字或字符串） | `&"none"` | 枚举：`none` / `fast` / `medium` / `slow` / `very_slow` |
| `cooldown_initial_progress` | float | `0.0` | 范围：`0.0,1.0,0.01` |
| `use_limit_per_level` | int | `-1` |  |
| `free_planting` | int | `-1` | 枚举：`auto` / `no` / `yes` |
| `health` | int | `300` |  |
| `body_size` | Vector2 | `(28.0, 28.0)` |  |
| `plant_layer` | StringName | `&"main"` | 枚举：`shell` / `suspended` / `main` / `base` |
| `body_offset` | Vector2 | `(0.0, 0.0)` |  |
| `air_block` | bool | `false` |  |
| `attack_form` | StringName | `&"none"` | 枚举：`none` / `straight` / `lob` / `area` / `melee` |
| `attack_interval_cs` | int | `0` |  |
| `first_attack_delay_cycles` | float | `0.5` |  |
| `edge_compensation` | bool | `false` |  |
| `pre_cast_cs` | int | `0` |  |
| `attack_burst_count` | int | `1` |  |
| `attack_burst_gap_cs` | int | `0` |  |
| `projectile_attack` | Dictionary | （空字典） |  |
| `bite_counter_bullet` | Object | `null` |  |
| `bite_counter_cooldown_cs` | int | `0` |  |
| `bullet_data` | Object | `null` |  |
| `bullet_speed_px_per_cs` | float | `0.0` |  |
| `behaviors` | Array | （空数组） |  |
| `kill_self_on_pre_cast` | bool | `true` |  |
| `activation_delay_cs` | int | `0` |  |
| `deathrattle_requires_ready` | bool | `false` |  |
| `deathrattle_on_removed` | bool | `false` |  |
| `unshovelable_while_fusing` | bool | `false` |  |
| `on_death_effects` | Array | （空数组） |  |
| `on_plant_effects` | Array | （空数组） |  |
| `contact_cells` | int | `1` |  |
| `area_same_row_only` | bool | `false` |  |
| `sun_produce_amount` | int | `0` |  |
| `sun_produce_interval_cs` | int | `0` |  |
| `sun_produce_initial_progress` | float | `0.5` | 范围：`0.0,1.0,0.01` |
| `plant_food_duration_cs` | int | `0` |  |
| `plant_food_behavior` | StringName | `&""` |  |
| `plant_food_shot_count` | int | `0` |  |
| `plant_food_spread_px` | float | `2.0` |  |
| `plant_food_action_cs` | int | `0` |  |
| `plant_food_volley_start_cs` | int | `0` |  |
| `plant_food_spawn_delay_cs` | int | `0` |  |
| `plant_food_impact_haste` | float | `1.0` |  |
| `plant_food_effects` | Array | （空数组） |  |
| `plant_food_sun_times_cs` | Array | （空数组） |  |
| `plant_food_armor` | Object | `null` |  |
| `plant_food_bullet` | Object | `null` |  |
| `plant_food_shot_speed_px_per_cs` | float | `0.0` |  |
| `plant_food_volley_duration_cs` | int | `0` |  |
| `segments` | Array | （空数组） |  |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `description` | String | （空字符串） |  |
| `description_key` | String | （空字符串） |  |
| `story` | String | （空字符串） |  |
| `story_key` | String | （空字符串） |  |
| `tags` | Array | （空数组） |  |
| `defenses` | Dictionary | （空字典） |  |
| `weaknesses` | Dictionary | （空字典） |  |
| `resistance_multipliers` | Dictionary | （空字典） |  |
| `vulnerability_multipliers` | Dictionary | （空字典） |  |
| `immunities` | Array | （空数组） |  |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 僵尸 ZombieData

`res://core/data/zombie_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `health` | int | `200` |  |
| `is_boss` | bool | `false` |  |
| `size` | StringName | `&"medium"` | 枚举：`tiny` / `small` / `medium` / `large` / `huge` |
| `body_size_override` | Vector2 | `(0.0, 0.0)` |  |
| `move_speed_px_per_cs` | float | `0.066667` |  |
| `eat_damage` | int | `50` |  |
| `eat_interval_cs` | int | `50` |  |
| `first_attack_delay_cycles` | float | `0.25` |  |
| `bite_damage_type` | StringName | `&"puncturing"` |  |
| `chilled_speed_multiplier` | float | `0.5` |  |
| `has_skateboard` | bool | `false` |  |
| `skateboard_speed_px_per_cs` | float | `0.133333` |  |
| `skateboard_trigger_gap_px` | float | `8.0` |  |
| `skateboard_jump_distance_px` | float | `36.0` |  |
| `skateboard_jump_duration_cs` | int | `100` |  |
| `skateboard_recovery_cs` | int | `200` |  |
| `rage_on_armor_destroyed` | bool | `false` |  |
| `confused_duration_cs` | int | `200` |  |
| `rage_move_speed_px_per_cs` | float | `0.125` |  |
| `rage_eat_damage` | int | `75` |  |
| `rage_eat_interval_cs` | int | `50` |  |
| `has_braised_coal` | bool | `false` |  |
| `coal_attack_interval_cs` | int | `33` |  |
| `coal_attack_damage` | int | `100` |  |
| `coal_damage_type` | StringName | `&"fire"` | 枚举：`fire` |
| `coal_reach_px` | float | `8.0` |  |
| `spawn_cost` | int | `1` |  |
| `spawn_weight` | float | `1.0` |  |
| `armors` | Array | （空数组） |  |
| `is_derivative` | bool | `false` |  |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `description` | String | （空字符串） |  |
| `description_key` | String | （空字符串） |  |
| `story` | String | （空字符串） |  |
| `story_key` | String | （空字符串） |  |
| `tags` | Array | （空数组） |  |
| `defenses` | Dictionary | （空字典） |  |
| `weaknesses` | Dictionary | （空字典） |  |
| `resistance_multipliers` | Dictionary | （空字典） |  |
| `vulnerability_multipliers` | Dictionary | （空字典） |  |
| `immunities` | Array | （空数组） |  |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 防具 ArmorData

`res://core/data/armor_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `health` | int | `300` |  |
| `body_size` | Vector2 | `(22.0, 14.0)` |  |
| `slot` | StringName | `&"helmet"` | 枚举：`helmet` / `shield` / `special` |
| `guard_direction` | StringName | `&"all"` | 枚举：`none` / `front` / `back` / `top` / `all` |
| `independent` | int | `-1` | 枚举：`auto` / `no` / `yes` |
| `magnetic` | bool | `false` |  |
| `regenerates` | bool | `false` |  |
| `segments` | Array | （空数组） |  |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `description` | String | （空字符串） |  |
| `description_key` | String | （空字符串） |  |
| `story` | String | （空字符串） |  |
| `story_key` | String | （空字符串） |  |
| `tags` | Array | （空数组） |  |
| `defenses` | Dictionary | （空字典） |  |
| `weaknesses` | Dictionary | （空字典） |  |
| `resistance_multipliers` | Dictionary | （空字典） |  |
| `vulnerability_multipliers` | Dictionary | （空字典） |  |
| `immunities` | Array | （空数组） |  |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 子弹 BulletData

`res://core/data/bullet_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `damages` | Array | （空数组） |  |
| `on_hit` | StringName | `&"vanish"` | 枚举：`vanish` / `pierce` / `explode` |
| `pierce_count` | int | `1` |  |
| `on_hit_effects` | Array | （空数组） |  |
| `shape` | StringName | `&"rect"` | 枚举：`rect` / `circle` / `star` / `bamboo` |
| `body_size` | Vector2 | `(6.0, 6.0)` |  |
| `display_color` | Color | `(1.0, 0.9, 0.3, 1.0)` |  |
| `show_name` | bool | `false` |  |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `description` | String | （空字符串） |  |
| `description_key` | String | （空字符串） |  |
| `story` | String | （空字符串） |  |
| `story_key` | String | （空字符串） |  |
| `tags` | Array | （空数组） |  |
| `defenses` | Dictionary | （空字典） |  |
| `weaknesses` | Dictionary | （空字典） |  |
| `resistance_multipliers` | Dictionary | （空字典） |  |
| `vulnerability_multipliers` | Dictionary | （空字典） |  |
| `immunities` | Array | （空数组） |  |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 关卡 LevelData

`res://core/data/level_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `custom_name` | bool | `false` |  |
| `design_note` | String | （空字符串） |  |
| `map_type` | StringName | `&"lawn"` | 枚举：`lawn` |
| `lawn_rows` | int | `0` |  |
| `lawn_cols` | int | `0` |  |
| `centered_lawn_rows` | int | `0` |  |
| `suppress_plant_food` | bool | `false` |  |
| `initial_sun` | int | `3` |  |
| `initial_sun_progress` | int | `0` |  |
| `sun_rate` | int | `4` |  |
| `random_seed` | int | `20240501` |  |
| `available_plants` | Array | （空数组） |  |
| `banned_plants` | Array | （空数组） |  |
| `banned_zombies` | Array | （空数组） |  |
| `waves` | Array | （空数组） |  |
| `first_clear_rewards` | Array | （空数组） |  |
| `repeat_clear_rewards` | Array | （空数组） |  |
| `first_clear_reward_ids` | Array | （空数组） |  |
| `repeat_clear_reward_ids` | Array | （空数组） |  |
| `zombie_lineup` | Array | （空数组） |  |
| `zombie_lineup_overridden` | bool | `false` |  |
| `unlimited_spawning` | bool | `false` |  |
| `spawn_budget_factors` | Dictionary | （空字典） |  |
| `wave_pacing` | Object | `null` |  |
| `count_armor_health_in_hurry` | bool | `false` |  |
| `plant_use_extra_uses` | int | `0` |  |
| `plant_use_multiplier` | float | `1.0` |  |
| `plant_use_rounding` | 任意（数字或字符串） | `&"round"` | 枚举：`round` / `floor` / `ceil` |
| `difficulty` | StringName | `&"normal"` | 枚举：`easy` / `normal` / `hard` |
| `lock_difficulty` | bool | `false` |  |
| `difficulty_factors` | Dictionary | （空字典） |  |
| `default_flag_extra_spawns` | Array | （空数组） |  |

### 波次 WaveData

`res://core/data/wave_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `is_flag_wave` | bool | `false` |  |
| `spawn_budget` | int | `1` |  |
| `unlock_zombies` | Array | （空数组） |  |
| `lock_zombies` | Array | （空数组） |  |
| `wave_pacing` | Object | `null` |  |
| `plant_food_this_wave` | int | `0` |  |
| `overridden_spawns` | Array | （空数组） |  |
| `extra_spawns` | Array | （空数组） |  |
| `extra_spawns_overridden` | bool | `false` |  |

### 波次推进参数 WavePacingData（第 63 轮；关卡级与单波级的三级覆盖）

`res://core/data/wave_pacing_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `first_wave_countdown_cs` | int | `-1` |  |
| `next_wave_countdown_base_cs` | int | `-1` |  |
| `next_wave_countdown_jitter_max_cs` | int | `-1` |  |
| `flag_wave_extra_countdown_cs` | int | `-1` |  |
| `flag_wave_hint_cs` | int | `-1` |  |
| `hurry_countdown_cap_cs` | int | `-1` |  |
| `rush_countdown_cap_cs` | int | `-1` |  |

### 关卡表 CampaignData

`res://core/data/campaign_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `id` | StringName | `&""` |  |
| `name_key` | String | （空字符串） |  |
| `design_note` | String | （空字符串） |  |
| `levels` | Array | （空数组） |  |
| `tutorial_levels` | int | `0` |  |

### 融合配方 FusionRecipe

`res://core/data/fusion_recipe.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `plant_a_id` | StringName | `&""` |  |
| `plant_b_id` | StringName | `&""` |  |
| `result_id` | StringName | `&""` |  |
| `enabled` | bool | `true` |  |
| `design_note` | String | （空字符串） |  |

### 预制爆炸范围 ExplosionRange（第 47 轮）

`res://core/data/explosion_range.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `id` | StringName | `&""` |  |
| `shape` | StringName | `&"rectangle"` | 枚举：`rectangle` / `circle` / `screen` |
| `width_px` | float | `0.0` |  |
| `height_px` | float | `0.0` |  |
| `radius_px` | float | `0.0` |  |
| `row_scope` | StringName | `&"any"` | 枚举：`same` / `adjacent` / `any` |
| `design_note` | String | （空字符串） |  |

### 图鉴条目 AlmanacEntry（第 53 轮；场景 / 增益）

`res://core/data/almanac_entry.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `id` | StringName | `&""` |  |
| `kind` | StringName | `&"scene_environment"` | 枚举：`scene_environment` / `scene_mechanic` / `perk` |
| `name_key` | String | （空字符串） |  |
| `brief_key` | String | （空字符串） |  |
| `detail_key` | String | （空字符串） |  |
| `story_key` | String | （空字符串） |  |
| `display_order` | int | `0` |  |
| `icon_color` | Color | `(0.85, 0.85, 0.95, 1.0)` |  |
| `icon_shape` | StringName | `&"rect"` | 枚举：`rect` / `circle` / `star` / `bamboo` |
| `icon_size` | Vector2 | `(40.0, 40.0)` |  |
| `perk_enabled_by_default` | bool | `false` |  |
| `design_note` | String | （空字符串） |  |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 图鉴简介内容 AlmanacBriefData（第 70 轮；属性条目 + 特性，三类条目共用）

`res://core/data/almanac_brief_data.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `almanac_brief` | Dictionary | （空字典） |  |
| `almanac_features` | Array | （空数组） |  |

### 通关奖励 LevelReward（第 58 轮）

`res://core/data/level_reward.gd`

| 字段 | 类型 | 缺省值 | 可选取值 / 单位 |
| --- | --- | --- | --- |
| `kind` | StringName | `&"plant"` | 枚举：`plant` / `feature` / `perk` |
| `target_id` | StringName | `&""` |  |
| `design_note` | String | （空字符串） |  |

<!-- FIELDS:END -->

---

## 7. `--verify` 能抓到什么（以及它抓不到什么）

跑一次 `-- --verify` 会看到 `[verify] OK —— N 项检查全部通过`，或者一份问题清单。
它覆盖（当前 **22** 项，加检查时这个数字会变）：

- **全工程每一个 `.tres` / `.tscn` 都加载得出来吗**（第 35 轮新增）。
  加载失败会**分清"根因"与"波及"**：先说"这个文件自己有问题"，
  再列出"因为它引用了上面那个坏文件才跟着失败"的。
  于是业主手改一行 `.tres` 漏了逗号时，看到的是**自己改的那个文件名**。
  同一个诊断也被主菜单用上：点"开始冒险"失败时提示里直接带文件名。
- **`.tres` / `.tscn` 字符串里的裸 ASCII 双引号**（第 35 轮新增，判据与
  `tools/check_tres_quotes.ps1` 一致）。⚠ 它**不会**让文件加载失败，只会**静默吞掉**
  后面的内容 —— 因此必须单独查（第 19 轮那个"植物数据无效"就是这么来的）。
- **已经退休的字段名**（第 41 轮新增）：`RETIRED_FIELD_NAMES` 表里的旧名字
  不许再作为属性出现在任何 `.tres` / `.tscn` 里。⚠ 引擎对"不认识的属性名"
  **只会静默忽略** —— 例如第 41 轮把 `plant_food_per_wave` 更名成
  `plant_food_this_wave` 之后，旧名字还写着的话那一波叶绿素会直接变成 0 而没有报错。
- **字体样式系统**（第 41 轮新增，第 67 轮改为内置字体文件）：每个样式都要能解析出字体文件链且**不掉到最后兜底**；链上引用的每个字体文件都要真的存在；
  `theme/default_font.tres` 必须与 `core/fonts.gd` 的 `default@zh_CN` **一致**
  （第 67 轮起是"顺着 `base_font` 与 `fallbacks` 走一遍取出实际引用的字体文件路径"再比对，
  不再比"家族名逐字一致"）。
  ⚠ **要加新的字体时**：`res://fonts/` 里的是**裁剪产物**（不是手写文件）——
  改 `tools/subset_fonts.py` 的 `FONTS` 清单后重跑 `python tools/subset_fonts.py`，
  再在 `core/fonts.gd` 的 `SLOTS` 里登记（`--verify` 会查两边一致）。
  ★ **完整流程见 `docs/FONT_GUIDE.md`**（专门讲字体增改的指南）。
- 每类资源的字段自洽（植物 / 僵尸 / 防具 / 子弹）：数值范围、枚举取值、
  行为开关有没有同名脚本、`name_key` 在不在 `strings.csv` 里、
  `available_plants` 引用的植物是否真的存在……
  ⚠ **子弹的 `name_key` 也在这一条里**（第 55 轮起；此前只查"非空"）。
- 关卡与波次：预算 / 解锁 / 固定出怪的形状、以及**干跑一遍出怪**看这一关能不能真的打完。
- **开场介绍**（第 42 轮新增）：`map_type` 是合法记号（写错会**静默退回草坪**）、
  推得出草坪行列数、`lawn_rows`/`lawn_cols` 不是负数、
  `zombie_lineup` 的形状（每项要有 `zombie`、`count >= 1`、引用的僵尸在 `data/zombies` 里）、
  以及"**开场僵尸名单推得出来**"（既没显式关掉、又推不出任何僵尸 -> 报错）。
- **关卡禁用携带的植物**（第 42 轮续）：`banned_plants` 里每一项必须是 `data/plants` 里的
  真资源，而且必须**也在这一关的 `available_plants` 里**（见第 4 节）。
- **选卡界面三段比例之和 = 1.0**（第 42 轮续）：`ui/seed_select_panel.gd` 的
  `RATIO_LEFT / RATIO_MIDDLE / RATIO_RIGHT` 必须加起来正好是 **1.0**
  —— 业主写的 "15:65:30" 是**相对关系**，右段应当是 **0.20**；
  写成 0.30 会让三段比屏幕还宽、右段整块跑到屏幕外，而**运行时不会报任何错**。
- **`available_plants` 里不许出现融合植物**（第 43 轮续）：融合植物**不能被携带**，
  因此写进关卡名单等于白写（它永远不会出现在任何卡槽里）。
  ⚠ 这条检查就是业主报的"高坚果不在选卡界面里"那件事留下的门禁（见第 2 节的那个方框）。
- **选卡界面错峰滑入的常量之和 = 1.0**（第 43 轮续）：
  `ui/seed_select_panel.gd` 的 `2 × SLIDE_STEP + SLIDE_SPAN` 必须正好 1.0 ——
  否则右段要么滑不完、要么滑完之后还空等（而屏幕上只是"有点怪"）。
- 关卡表：至少有一个模式，`id` / `name_key` / `levels` 都对得上。
- **融合配方**（第 45 轮新增）：目录在不在、三份文件能不能加载、`plant_a_id` / `plant_b_id` /
  `result_id` 三个 id 都**在 `data/plants` 里**、`matches()` 真的**双向等价**、
  文件名 = 产物 id（不一致只警告）、`design_note` 写了没有（只警告）、
  同一对原料没有"重复启用"（只警告）、并且**真的调一次运行时入口** `Fusion.result_for()`
  核对"数据里写的产物"就是"实际会种出来的"。⚠ 旧的 `plant_a = ExtResource(...)` 写法会被
  报成"配方不完整"（引擎对不认识的属性是静默忽略的）。
- **预制爆炸范围**（第 47 轮新增）：六份范围**逐个核对业主给的形状 / 尺寸 / 波及行**
  （`potatomine` 64×32 same、`cherrybomb` 圆半径 50 adjacent、`doomshroom` 圆半径 120 any、
  `row` 500×32 same、`column` 32×500 any、`screen` 全屏）—— 因为这些数字是**共享**的
  （地雷 / 生菜 / 竹笋火箭弹共用 `potatomine`），改错一个数会同时影响三处；
  还查文件名 = id、注册表扫描 0 问题、以及**植物与子弹里引用的 `range` id 都真的存在**。
  ⚠ 爆炸效应校验会走**运行时同一个** `Effects.resolved_range()`，因此"有 range 时用范围几何、
  显式字段逐项覆盖"这条规则不会在自检与运行时之间分叉。
- **子弹占位形状**（第 47 轮）：`shape` 必须是 `rect` / `circle` / `star` / `bamboo` 之一；
  写错会**静默退回矩形**（玩家只看到"星星还是方块"）。
- **爆炸的击退**（第 47 轮）：`knockbacks` 每条必须有**非零方向**（或子弹命中效应里的
  `&"travel"`）、`distance_px > 0`（缺省 0 = 不击退，写出来没有意义）、`duration_cs >= 0`
  （0 = 瞬时，合法）；并且把允许的键钉死（`.tres` 里写错的键会被静默忽略）。
- 翻译：`strings.csv` 里没有重复键；**代码里用到**的每个 `tr("...")` 键都存在。
- **第 49 轮新增的三条**：
  ① 爆炸 / 亡语里的旧字段名 `statuses` 会被报错（**已更名为 `conditions`**；旧名字会被
  `Zombie.take_damage()` / `Effects` 静默忽略 = 一个状态都不施加）；
  ② 子弹命中效应的旧类型名 `status` 会被报错（**已更名为 `condition`**）；
  ③ 玉米投手的 `alternate_bullet` / `alternate_chance` 必须成对、概率在 0~1、替代子弹有伤害；
  黄油毛茛的 `bite_counter_bullet` / `bite_counter_cooldown_cs` 与 `counter_on_bite` 行为要配套
  （写了子弹却没有行为 / 写了冷却却没有子弹都会被报出来）。
- **图鉴**（第 53 轮新增）：`data/almanac/` 的每一条都要有 `id`、合法 `kind`、
  `name_key` / `brief_key` / `detail_key` 三个必填键真的在 `strings.csv` 里；
  场景条目还要有可用的 `story_key`（增益写了 `story_key` 只**警告**"不会被显示"）；
  `icon_size` 必须非零；大类 / 页签名键齐全；再端到端抽查"豌豆射手 / 普通僵尸的数值表 >= 4 行"、
  "双发射手的融合页签找得到作为产物的配方"、"**常规僵尸 + BOSS = 在册僵尸总数**"。
  加条目见 **9.10**。
- **关卡 id 命名规范**（第 54 轮新增，规则见设计文档 **2.17**）：
  ① 每个 `data/levels/*.tres` 的**文件名（去扩展名）== `id` == `name_key` 在
  `name.level.` 之后的部分**；② 关卡表里的冒险关卡 `id` 必须是 `场景_第几关` 的形状
  （序号是**正整数**）；③ 同一场景内序号从 1 **连续**编到 N（不跳号 / 不重复）；
  ④ 一个场景在关卡表里占**连续的一段**；⑤ `tutorial_levels` 之前的关场景必须叫
  `tutorial`、之后的关不许再是 `tutorial`；⑥ 每个场景都要有 `name.scene.<场景>` 翻译键。
- 资源 `id` 不重复。

它**不**检查玩法逻辑（打不打得到、伤害算得对不对、手感好不好）——
那些要靠无头断言脚本（每轮临时写一个 `verify_roundN.gd`，跑完删掉）与业主实际游玩。

---

## 8. 常见事故速查

| 现象 | 多半是 |
| --- | --- |
| 主菜单点"开始冒险"提示「工程数据有问题：xxx.tres」 | 那个文件解析失败（第 1 节的铁律 1 或 3）。跑 `--verify` 看**根因**那一行 |
| 字段"明明写了却没生效"（例如消耗变成 0） | 铁律 2：字符串里有没转义的 ASCII 引号，把后面吞掉了。跑 `--verify`（它有裸引号门禁） |
| 游戏里显示 `name.plant.foo` 这样的原始键名 | 改了 `strings.csv` 但没跑 `--import` |
| 新植物在检查器里看着对，游戏里"种不下去" | `sun_cost` 与 `plant_food_cost` 都是 0；或 `name_key` 缺失 |
| 新植物的行为一点没跑 | `behaviors` 里的名字与 `gameplay/plant_behaviors/` 下的文件名不一致（拼写 / 少了 `_behavior` 之类） |
| 关卡进不去 | 忘了注册进 `data/campaigns/adventure.tres` 的 `levels` |
| 卡槽里没有新植物 | ① `available_plants` 里没加（这一关看不到它）；② 或它的 `plant_type` 是 **`fusional`** —— 融合植物按设计**不能被携带**，两列卡槽都不会出现它。⚠ 第 43 轮续业主新增的高坚果正是第 ② 种（`--verify` 现在会报这一条，见第 2 节） |
| 新植物的**类型看着对，但界面里根本没有它** | 同上第 ② 条。**自检不查"某一株植物有没有被哪一关用到"**，但会查"关卡名单里有没有融合植物" |
| 开场演出里"本关会出的僵尸"站在草坪上方 / 在屏幕左上角 | 名单的站位是按**草坪矩形**算的，而它必须等 `_apply_layout()`（`Battle._ready()` 的后半段）。第 42 轮续的名单漏了这一步、被摆到世界坐标左上角。修法与钩子见 `LevelIntro.on_layout_ready()` |
| 波次字段"写了没用"（叶绿素变成 0） | 用的是**旧字段名**（第 41 轮把 `plant_food_per_wave` 更名成 `plant_food_this_wave`）。引擎对不认识的属性名静默忽略，`--verify` 有专门一条门禁 |
| 开场那一屏的僵尸名单是空的 | 这一关的波次里没有任何 `unlock_zombies`（或全被 `lock_zombies` 去掉了），于是"读解锁推导"推不出东西。见第 4 节的 `zombie_lineup` |
| 开场台词显示了 `ui.level_intro.xxx` 这种原始键名 | 那个地图类型的开场文字键没写进 `strings.csv`（`core/map_types.gd` 的 `INTRO_TEXT_KEYS`） |
| 关卡里的草坪变成了 0 行 / 僵尸随机到奇怪的行 | 直接读了 `lawn_rows` / `lawn_cols`（第 42 轮起它们的缺省值是 `0` = 用地图类型）。要读 `resolved_lawn_rows()` / `resolved_lawn_cols()` |
| 融合"点了没反应"（植物没种上、格子被占提示） | ① 配方里三个 id 拼错 / 写成旧的 `plant_a = ExtResource(...)`（引擎静默忽略）；② 产物被本关 `banned_plants` 禁用或玩家没解锁 —— 这两种都按"格子已占"处理、**不消耗**；③ 同一对原料有多条"产物不同且都启用"的配方（现在按不能融合处理）。跑 `-- --verify` 能一次看到前两种 |
| 融合产物出现了，但**旧的 B 死了 / 掉叶绿素 / 播了死亡演出** | 不该发生：B 走的是 `Plant.leave_scene_as_fusion_material()`（不算死亡、不结算亡语）。若真看到，检查是不是有人改回 `_die()` |
| 选卡界面"收起面板看战场"之后再点回来，三个板块不见了 / 只有卡片浮着 | 绘制判据用了"动画已经跑完"的标志（`_collapsed`）而不是"当前滑动进度"。第 45 轮修法：`SeedSelectPanel.draws_content()` = `_slide < 1.0`（见设计文档 16.50 ①） |
| 爆炸"范围看着对，但打不到人 / 打到了不该打的" | ① 爆炸 spec 里 `"range"` 的 id 拼错（不报错，会 `push_warning` 并退回显式字段；`--verify` 会报）；② 忘了范围自己带 `row_scope`（`same` = 只同行、`adjacent` = 同行 + 上下各一行、`any` = 任意行）；③ 写了显式 `width_px`/`radius_px`，它们会**逐项覆盖**预制范围 |
| 子弹占位形状"写了 star / bamboo 却还是方块" | `shape` 拼错（只认 `rect` / `circle` / `star` / `bamboo`；写错静默退回矩形）。`--verify` 会报 |
| 竹笋火箭弹"打了但没有击退" | ① 击退方向写了零向量（会被 `push_warning` 跳过）；② 子弹命中效应里写的是 `"travel"` 而不是 `&"travel"`（字符串也认，但必须是**字符串**）；③ `distance_px` 缺省 0 = 不击退 |

## 9. ★ 第 44 轮起：加内容只要三步（**不用再动关卡文件**）

第 44 轮把"这一关有哪些植物 / 僵尸"从**关卡文件**里搬到了**目录**里。因此：

### 9.1 加一株植物

1. **写一个文件**：`data/plants/<id>.tres`（`extends` 用 `core/data/plant_data.gd`）。
   只写你想覆写的字段（其余走 `core/data/plant_data.gd` 的缺省值）。
2. **登记显示顺序**：把 `<id>` 写进 `data/content_order.tres` 的 `plant_order`
   （**位置就是它出现在卡网格 / 图鉴里的位置**）。⚠ 忘了登记不会消失 ——
   它会被追加到末尾，而 `-- --verify` 会报一条**警告**提醒你。
3. **补翻译**：`translations/strings.csv` 加 `name.plant.<id>` 与 `desc.plant.<id>`，
   然后**必须**跑 `--headless --import`（否则屏幕上显示的是键名本身）。

**就这三步。** 关卡文件一个字都不用改：所有关卡默认就能用全部在册植物
（只要玩家解锁了、且它不是融合植物）。要给某一关**禁用**它，就在那一关写
`banned_plants = ["<id>"]`。

⚠ 两道老闸门仍然在，而且仍然是最容易踩的：

* `plant_type` 写 `fusional`（融合植物）-> 它**不会进任何卡槽**（设计如此）；
* `sun_cost` 与 `plant_food_cost` 都是 0 -> `is_valid_for_planting()` 判为无效，
  游戏里会说"植物数据无效"、永远种不下去。

**建议顺手做的第四步**：给它加标签（`tags = Array[StringName]([&"attacker", &"pea"])`）。
标签不参与任何游戏规则，但图鉴筛选之类将来要用；用未预定义的标签 `--verify` 只警告。

### 9.2 加一只僵尸

1. `data/zombies/<id>.tres`；
2. 登记进 `data/content_order.tres` 的 `zombie_order`（决定它出现在"本关会出的僵尸"
   预览与**图鉴**里的位置）；
3. `translations/strings.csv` 加 `name.zombie.<id>` / `desc.zombie.<id>` + `--import`；
4. **要用它，就在某一关的波次里解锁它**：关卡文件的 `waves` 里写
   `unlock_zombies = [&"<id>"]`（第 44 轮起可以直接写 **id 字符串**，
   不需要再写 `ExtResource`）；不想让它出现在某一关就写 `banned_zombies = ["<id>"]`。

### 9.3 加一个关卡

1. `data/levels/<id>.tres`：**最少只要 `id` + `name_key` + `waves`**。
   ⚠ 第 54 轮命名规范（设计文档 **2.17**）：**文件名 == `id` == `name_key` 在
   `name.level.` 之后的部分**；冒险关卡 `id` = `场景_第几关`（正式 `1_1` / 教程
   `tutorial_1` / 测试 `test_1`，序号从 1 数起）。
   ⚠ 不再需要 `available_plants`（留空 = 全部在册植物）、不再需要 `zombie_roster`
   （已删除，开场名单由波次推导）。
   ⚠ 屏幕上那行关卡名**默认由 `id` 生成**（`1_1` -> `第 1-1 关`）；
   要整段换掉就写 `custom_name = true` + 自己的 `name_key`（见 **4.5**）。
2. 把这个关卡加进 `data/campaigns/adventure.tres` 的 `levels`（同一场景连续一段；
   测试关不要加）。
3. `strings.csv` 加 `name.level.<id>`（+ 新场景的话再加 `name.scene.<场景>`）+ `--import`。
   （用了 `custom_name` 的话加的是**你自己那个键**，见 **4.5**。）

### 9.4 id 引用速查（第 44 轮起 `.tres` 里推荐这么写）

```
banned_plants = ["wallnut", "cherrybomb"]          # 元素写 id 字符串
banned_zombies = ["bucketheadzombie"]              # 同上（僵尸）
unlock_zombies = [&"zombie"]                       # 波次里解锁
unlock_zombies = [{"zombie_id": &"coneheadzombie", "difficulties": ["normal", "hard"]}]
zombie_lineup = [{"zombie_id": &"zombie", "count": 5}]   # 开场展示名单
```

**两种写法都认**（id 字符串 / `ExtResource` 资源引用），因此旧文件不必改；
但新文件写 id 可以让关卡 `.tres` 里**只剩下它自己的两个 ext_resource**。

### 9.5 顺序 / 标签 / 解锁分别定义在哪

| 你想改的东西 | 改哪里 |
|---|---|
| 植物在卡网格与图鉴里的**顺序** | `data/content_order.tres` 的 `plant_order`（一行一个 id） |
| 僵尸在出怪预览与图鉴里的**顺序** | 同文件的 `zombie_order` |
| **这一段代码/顺序逻辑**在哪 | `core/content_registry.gd`（扫描 + 按顺序表重排） |
| **预定义标签的清单** | `core/tags.gd` 的 `ALL`（以及 `ROLE_TAGS` / `CATEGORY_TAGS`） |
| 植物的**标签** | 那一株自己的 `.tres`（`tags = ...`） |
| **玩家解锁了什么** | `core/player_profile.gd` 的 `unlocked_plants`（空 = 全部已解锁） |
| 某一关**能带哪些 / 出哪些** | 那一关的 `banned_plants` / `banned_zombies`（以及显式名单 `available_plants`） |
| **融合配方** | `data/fusion_recipes/*.tres`（目录即登记处；查找层 `core/fusion.gd`） |
| **五个横幅（READY/SET/PLANT!/大波僵尸/最后一波）的字号/字重/位置/按语言覆写** | `ui/big_text_banner.gd` 的 `SPECS`（每条横幅一条，`per_locale` 见设计文档 16.43 ⑧；代号 `ready`/`set`/`plant`/`huge_wave`/`final_wave`，第 48 轮起旧 `WAVE` 改名 `HUGE_WAVE`） |

### 9.6 本轮新增的事故速查两行

| 现象 | 原因 / 怎么修 |
|---|---|
| 新加的植物在界面上显示 `name.plant.xxx` 这种键名 | `strings.csv` 改了但**没跑 `--headless --import`**（编译后的 `.translation` 还是旧的） |
| 新加的内容排在列表最后（不是你想要的位置） | 忘了把它写进 `data/content_order.tres`；`-- --verify` 会报警告（不会拦） |

### 9.7 加一条融合配方（第 45 轮起）

1. **写一个文件**：`data/fusion_recipes/<产物id>.tres`（脚本 `res://core/data/fusion_recipe.gd`），
   只写三个 id 字符串：
   ```
   plant_a_id = &"peashooter"
   plant_b_id = &"iceberglettuce"
   result_id = &"snowpea"
   enabled = true
   design_note = "……"
   ```
2. **不用改任何代码、也不用改关卡文件**：目录就是登记处（`core/fusion.gd` 扫描
   `res://data/fusion_recipes/`）。产物 C 自己该怎么获得，由它自己的 `.tres` 决定
   （`plant_type = &"fusional"` 就表示"只能靠融合拿到、不能携带"）。
3. 跑一次 `-- --verify`：它会核对三个 id 都在册、`matches()` 双向等价、文件名 = 产物 id、
   同一对原料没有重复启用，并**真的调一次** `Fusion.result_for()` 核对产物。

### 9.8 加一份预制爆炸范围 / 给爆炸加击退（第 47 轮起）

**加一份范围**：

1. **写一个文件**：`data/explosions/<id>.tres`（脚本 `res://core/data/explosion_range.gd`）：
   ```
   id = &"myrange"
   shape = &"rectangle"     # rectangle / circle / screen
   width_px = 64.0          # shape = rectangle 时
   height_px = 32.0
   radius_px = 0.0          # shape = circle 时填**半径**（业主给直径时除以 2）
   row_scope = &"same"      # same / adjacent / any
   design_note = "……"
   ```
   ⚠ 文件名必须 = `id`（`--verify` 会查）；`screen` 不需要尺寸（固定等于整个虚拟画布）。
2. **在爆炸里引用它**（植物亡语 `on_death_effects` 或子弹命中效应 `on_hit_effects`）：
   ```
   "type": "explosion",
   "range": &"myrange",
   "center": &"cell",             # 中心仍然由这场爆炸自己决定
   "damage": 100, "damage_type": &"explosion", "conditions": []
   ```
   显式写 `shape` / `width_px` / `height_px` / `radius_px` / `row_scope` 会**逐项覆盖**范围。
3. 跑一次 `-- --verify`：它会核对六份**业主给定**的范围数字、文件名 = id、以及你引用的
   `range` 真的存在。

**给爆炸加击退**（爆炸 spec 里加一项；`resolve_explosion` 会在伤害 / 状态之后对每个目标施加）：

```
"knockbacks": [{
    "direction": Vector2(1, 0),   # 必填、非零；子弹命中效应里可以写 &"travel"
    "distance_px": 8.0,           # 缺省 0 = 不击退
    "duration_cs": 4,             # 缺省 0 = 瞬时（下一步一次走完）
}]
```

有多条就会**叠加**（同一只僵尸同时被两条推 = 位移相加）。目前只有僵尸实现了
`apply_knockback()`；植物被波及会被静默跳过。

融合的语义（详见设计文档 5.1~5.4）：

* 把卡 A 种在**已有植物 B** 的格子上；`(A.id, B.id)` 命中配方 -> 融合，**配方无序**。
* A **正常消耗**（阳光 / 叶绿素 / 冷却 / 使用次数），但**不会出现在场上**。
* B **原地变成**全新满血产物 C；**B 不算死亡**（不发 `died`、不结算亡语）。
* 产物 **未解锁** 或 **被本关 `banned_plants` 禁用** -> **不能融合**，按"这一格已被占用"
  处理、**什么都不消耗**。
* 一格多株（南瓜头外壳 + 里面那株）时只替换**与 A 匹配的那一株**。
* ⚠ **同一对原料不要写多条"产物不同且都启用"的配方**：运行时按"不能融合"处理
  （"图鉴里配置启用哪一种"的功能还没做），`--verify` 只给警告。

### 9.9 第 49 轮：加"会换子弹 / 会反击"的植物

**① 每次发射有概率换一颗子弹**（玉米投手）：照抄一份投掷（或平射）植物的配置，
把主子弹写在 `projectile_attack.bullet`，然后加两个键：

```ini
projectile_attack = {
  "bullet": ExtResource("2_kernel"),          # 通常投这颗
  "alternate_bullet": ExtResource("3_butter"), # 有概率改投这颗
  "alternate_chance": 0.25,                    # 25%（0~1；写 25 会被夹成 100%）
  ...                                          # 其余投掷/平射键照旧
}
```

规则唯一实现在 `PlantData.bullet_for_shot(roll)`：**每次发射独立掷一次骰子**，
平射与投掷共用。`--verify` 会查"两个键成对、概率 0~1、替代子弹有伤害"。

**② 被啃时反击**（黄油毛茛）：

```ini
behaviors = Array[StringName]([&"counter_on_bite"])
bite_counter_bullet = ExtResource("2_butter")   # 一份 BulletData
bite_counter_cooldown_cs = 150                  # 厘秒
```

* 触发：僵尸咬它一口、**这一口没把它咬死** -> 立刻把 `bite_counter_bullet` **直接命中**
  那只僵尸（瞬间结算，不生成飞行的子弹）。
* 伤害来源是 `Damage.SOURCE_DIRECT`：**只有防护全身的防具参与承伤**，非全身防具完全不参与
  （既不挡、也不陪本体掉血）。
* 冷却期间 / 被冻结 / 被 `buttered` 时不会反击；冻结期间冷却也不倒数（进度保留）。
* **不主动攻击**：所以不需要 `attack_form` / `attack_interval_cs`。
* 需要别的"被啃反应"时，写一个新行为脚本并实现 `on_eaten(source)` 即可（见第 2 节）。

### 9.10 第 53 轮：加一条图鉴条目（场景 / 增益）

**植物与僵尸会自动出现在图鉴里**（目录即登记处，顺序走 `data/content_order.tres`），
**不需要为图鉴再写任何东西**；只有**场景**与**增益**这类"没有玩法数据"的条目要单独写一份。

**放哪**：`data/almanac/<id>.tres`（脚本 `res://core/data/almanac_entry.gd`）。
**目录即登记处** —— `core/almanac_registry.gd` 扫这个目录，**不用在别处登记第二遍**。

**最小例子**（照抄一份现有文件再改字段最省事，例如 `data/almanac/almanac_lawn.tres`）：

```ini
[gd_resource type="Resource" format=3]

[ext_resource type="Script" path="res://core/data/almanac_entry.gd" id="1_almanac_entry"]

[resource]
script = ExtResource("1_almanac_entry")
id = &"tide"
kind = &"scene_mechanic"
name_key = "name.almanac.tide"
brief_key = "brief.almanac.tide"
detail_key = "detail.almanac.tide"
story_key = "story.almanac.tide"
display_order = 3
icon_color = Color(0.25, 0.55, 0.78, 1)
icon_shape = &"circle"
icon_size = Vector2(26, 26)
design_note = "……"
```

> ⚠ `.tres` 里**不能写 `#` 注释**（那会让整个文件解析失败）—— 上面这份只是结构示意，
> 各字段的含义见下面的表；想记事就写在 `design_note` 字段里。

| 字段 | 必填？ | 说明 |
|---|---|---|
| `id` | ✅ | 唯一；重复的会被注册表忽略并报出来 |
| `kind` | ✅ | `scene_environment`（场景环境）/ `scene_mechanic`（场景机制）/ `perk`（增益）—— 决定进哪个大类 / 标签页、详情页有哪几个页签 |
| `name_key` | ✅ | 条目名（图鉴卡片与详情页标题） |
| `brief_key` | ✅ | 详情页「简介」页签 |
| `detail_key` | ✅ | 详情页「详细」页签（场景 / 增益是长文；植物僵尸是自动生成的数值表） |
| `story_key` | 场景要写 | 详情页「故事」页签；**增益没有故事页签**，写了 `--verify` 会警告"不会被显示" |
| `display_order` | 建议写 | 同类内顺序（**与文件名顺序无关**） |
| `icon_color` / `icon_shape` / `icon_size` | 建议写 | 占位图形（形状记号与 `gameplay/placeholder_visual.gd` 同一套） |
| `perk_enabled_by_default` | 只有增益 | 玩家没手动切换过时的缺省状态（true = 已启用） |

**三步**：

1. 新增 / 修改 `data/almanac/<id>.tres`（想加**一条新的**就复制一份现有文件改名）；
2. `translations/strings.csv` 补齐上面那些键（键前缀约定：`name.almanac.*` / `brief.almanac.*` /
   `detail.almanac.*` / `story.almanac.*`），然后**必须**跑 `--headless --import`
   （否则屏幕上显示的是键名本身）；
3. 跑 `-- --verify`：它会逐条检查四个文本键、`kind` 合法、id 唯一、`icon_size` 非零，
   并抽查四类模型（大类 / 页签名字键、植物僵尸数值表、融合、BOSS 分组）。

**不用改代码**：加场景 / 增益条目不需要碰 `core/almanac.gd` 或 `ui/almanac_panel.gd` ——
前者按 `kind` 分组，后者只负责画。

> ⚠ **增益目前只是占位数据，尚未接入任何玩法**：图鉴只负责"浏览 + 启用 / 禁用 + 记住玩家选择"。
> 玩家的选择存在 `PlayerProfile.perk_states`，唯一读取点是 `PlayerProfile.perk_enabled(id, default)`；
> 将来做效果时从它读，不要再开一个状态来源（见设计文档 14.4 第 72 项）。

**加一只 BOSS 僵尸**（图鉴的「BOSS」页签）：

1. 在 `data/zombies/<id>.tres` 里写一行 `is_boss = true`；
2. **不用改代码、也不用改顺序表**（它仍按 `data/content_order.tres` 的僵尸顺序排）；
   `--verify` 会核对"常规僵尸 + BOSS = 在册僵尸数"，页签允许为空，但非 BOSS 不许丢；
3. ⚠ 这个字段目前**只影响图鉴分组**，不参与玩法（见设计文档 14.4 第 73 项）。

**给图鉴加「故事」**：植物 / 僵尸在各自的 `.tres` 里写 `story_key = "story.plant.<id>"` /
`story.zombie.<id>`，补 CSV 并 `--import`（详见第 2 / 3 节）。没写就显示 **"暂无故事。"**。

### 9.11 第 69 轮：给图鉴加「属性条目」与「机制详解」

**这两样都只给图鉴显示用，不影响任何实际玩法数据。**

#### 「属性条目」（简介页：描述文字**下面**的那几行）

每一条 = **标题（必选）** + **内容（可选）**（脚本 `res://core/data/almanac_attribute.gd`）。

**三种写法**（`title` 字段）：

| 写法 | 标题从哪来 | 内容从哪来 |
|---|---|---|
| `title = "health"` | 自动查表（`core/almanac.gd::ATTR_TITLE_KEYS`）-> 翻译键 | **自动**读那个属性的实际值 |
| `title = "key:ui.almanac.attr.my_cool"` | 直接用这个**翻译键**（自定义标题） | 见下 |
| `title = "fake_xxx"` | `ui.almanac.attr.fake_xxx` | `.tres` 里 `fake_attributes` 的那个值 |

**内容**（`content` 字段）：

* **留空** => 自动读实际属性值；
* **写了一个翻译键** => 用那个键的译文；译文里可以带 `%s`，实参数值**自动带进去**
  （所以"中（1.5 秒）"里的 `1.5` 会**跟着实际数据走**）。

**没写 `almanac_attributes` 的话**，按植物的**类型标签**走**缺省**
（`core/almanac.gd::ATTR_DEFAULTS_BY_ROLE`）：

| 类型标签 | 缺省展示 |
|---|---|
| `attacker` 攻击型 | 伤害 / 攻击间隔 / 攻击形态 |
| `producer` 生产型 | 产阳光量 / 产阳光间隔 / 生命值 |
| `defender` 防御型 | 生命值 / 防御 / 抗性 |
| `supporter` 辅助型 | 攻击形态 / 生命值 |
| `trap` 陷阱型 | 攻击形态 / 生命值 |
| **没有分工标签** | **通用缺省**：生命值 / 攻击形态 / 阳光消耗 |

⚠ **一个植物有多个类型标签**时（`torchwood` = defender + supporter），
按 `core/tags.gd` 的 `ROLE_TAGS` 顺序**依次合并**，重复的只留第一个。
⚠ 类型标签清单**只用** `core/tags.gd` 的 `ROLE_TAGS`，**不要在别处另写一份**。

**最小例子**（寒冰射手 `data/plants/snowpea.tres`）：

```ini
[ext_resource type="Script" path="res://core/data/almanac_attribute.gd" id="3_attr"]

[sub_resource type="Resource" id="Resource_attr_snowpea"]
script = ExtResource("3_attr")
title = "fake_attack_interval"

[resource]
script = ExtResource("1_plant_data")
almanac_attributes = Array[Resource]([SubResource("Resource_attr_snowpea")])
fake_attributes = {
"fake_attack_interval": "ui.almanac.attr.fake_pace"
}
```

配合 CSV 里的两条译文（`ui.almanac.attr.fake_attack_interval` = "攻击节奏"、
`ui.almanac.attr.fake_pace` = "中（%s）"），图鉴上就显示成
**「攻击节奏 · 中（1.5 秒）」** —— 那个 `1.5` 是**实际**的攻击间隔。

⚠ **假属性的键必须带 `fake_` 前缀**（业主："变量名前面要有一个一眼看出来的前缀"）。
⚠ 假属性的**值是一个翻译键**（这样能随语言切换）；键不存在时**原样显示**那串字。

#### 「机制详解」（详细页：数值表**下面**的那一段）

* **纯文本**，**完全由翻译文件控制**：键 = **`ui.almanac.mech.<条目 id>`**
  （植物 `ui.almanac.mech.peashooter`、僵尸 `ui.almanac.mech.zombie`、场景 `ui.almanac.mech.lawn`）；
* **没有键就不显示那一段**（缺键不是错误）；
* 植物 / 僵尸 / 场景**都有**这一段；
* ⚠ 写的时候**按现在的实际**写（伤害数值、攻击间隔、爆炸范围都取自 `.tres`），
  业主不满意可以自己改 CSV。

#### 三步

1. 改 `data/plants/<id>.tres`（或 `data/zombies/` / `data/almanac/`）里的
   `almanac_attributes` / `fake_attributes`；
2. `translations/strings.csv` 补齐 `ui.almanac.attr.*` 与 `ui.almanac.mech.*` 的键，
   然后**必须**跑 `--headless --import`；
3. 跑 `-- --verify` 与 `probes/probe69/verify_almanac_attr.gd`。

**不用改代码** —— 属性条目的取值、排序、缺省全在 `core/almanac.gd` 里。
