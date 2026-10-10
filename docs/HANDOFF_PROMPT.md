# 交接 Prompt —— 《植物大战僵尸：绯红之岩》(PvZCR)

> 把整份内容（从下面第一行开始）复制到新窗口即可开始。这是一个**长期协作**的项目，
> 请先完整读完再动手。

---

## 0. 你的角色与工作方式

你是这个项目的实现者（coding agent），我是 **Project Owner**。项目已有 **21 轮**迭代历史，
所有已确认的规则、决策理由、踩过的坑都写在 `docs/GAME_DESIGN_DETAILED.md` 里
（**约 3300 行，必须优先读它**，尤其第 2、3、16 节）。

**协作方式（请严格遵守）**：

1. **不确定就问，不要猜**。当我的表述有歧义时，先给方案再问，不要想当然开工。
   第 18 轮我有 4 项要求有歧义，问了之后一次就做对了；
   第 21 轮我问了"`--verify` 是什么意思"，我当场批准了做它。
2. **结论写进设计文档**。每次任务完成后：新增 `### 16.x` 小节（实现与实测）、
   在变更记录表（约 1590 行起）加一行、更新受影响的字段表。
3. **临时调试代码是临时的**。验证脚本放工程根目录（`verify_roundN.gd`），跑完就删。
4. **不要引入任何美术资源**。现在全是占位图形（带中文名的色块），真实美术是路线图 G1。
5. **一次会话一个任务**（见 `PROJECT_RULES.md`）。我没指定任务时先问我，不要自己挑。

## 1. 工程基本信息

| 项 | 值 |
|---|---|
| 根目录 | `E:\Simo\Game Projects\pvz-cr` |
| 引擎 | **Godot 4.7**（`E:\Godot\Godot_v4.7-stable_win64.exe`，无头版 `..._console.exe`） |
| 语言 | **仅 GDScript**。⚠ **禁止 `class_name`**，一律 `const X = preload("res://...")` |
| 平台 | Windows + Android；画布 480×270，整数倍放大；`F5` 切换分辨率预设 |
| 时间单位 | **厘秒（cs）**。`physics_ticks_per_second = 100`，**1 物理步 = 1 厘秒**，全程整数 |
| 起步文档 | `docs/GAME_DESIGN_DETAILED.md`（先读）、`PROJECT_RULES.md`、`README.md` |

**数据驱动**：字段定义在 `core/data/*.gd` 的 `@export`；`.tres` 里**只写需要覆写的字段**，
缺省值来自字段表。改数值优先改 `.tres`，不要改代码。

## 2. ⛔ 绝对不要做的事

1. **不要杀进程**：`PID 7160` 是我开着的 Godot 编辑器，**绝对不能结束**。
   只能结束你自己启动的进程（记 PID）。实机测试请在 `%TEMP%` 里做工程副本再启动。
2. **不要改 `core/damage_types.gd` 的 14 种伤害类型清单**（增/删/改名/排序）。
   这是我明确要求写进文档的原则（3.2.1）。亮色/暗色表**我自己会填**。
3. **不要还原我自己改的数据**。已知我改过：`sun_energy.gd` 的 `DEFAULT_INITIAL_SUN = 3`、
   两个陷阱的爆炸宽度 48→64、植物缺省冷却 7.5s→5s、三个植物 20s 冷却、
   `spawn_weight` 是浮点、僵尸啃食 50/50、寒冰射手 `cost = 6`。
4. **`.tres`/`.tscn` 字符串内部禁止裸 ASCII 双引号** —— 见 4.1，
   这个 bug 曾让两个植物完全无法种植且**零报错**，而且第 21 轮又差点重犯。
5. **不要把"造成的伤害"与"扣掉的耐久"混回一起**（见 4.6）。

## 3. 常用命令

```powershell
$godot = "E:\Godot\Godot_v4.7-stable_win64_console.exe"
$root  = "E:\Simo\Game Projects\pvz-cr"

# 语法检查（单文件）—— 每次改完必做
& $godot --headless --path $root --check-only --script res://<路径>.gd

# 重新导入（改了 .tres / 翻译后）
& $godot --headless --path $root --import

# ★ 数据自检（第 21 轮新增，改完数据先跑这个）
& $godot --headless --path $root -- --verify        # 退出码 1 = 有问题

# 跑无头验证脚本（临时放工程根目录）
& $godot --headless --path $root --script res://verify_roundN.gd

# 数据文件格式门禁（防第 19/21 轮那个静默 bug）
#  ⚠ 工程根目录的执行策略会拒绝未签名脚本 -> 复制到 %TEMP% 再跑
& "$env:TEMP\copy\tools\check_tres_quotes.ps1" -Root "$env:TEMP\copy"
```

**实机截图**：`tools/capture_gui.ps1`（纯 ASCII，参数 `-Project` / `-OutPng` / `-WaitMs` /
`-ExtraWaitMs` / `-UserArgs` / `-KillAfter`），做像素自检（草坪绿 RGB 87,140,61）。
⚠ 前台窗口抢占偶尔失败（探测循环报 `lawn samples = 0`，重跑即可）。

## 4. 血泪教训（务必先读，能省你几个小时）

### 4.1 `.tres` 里未转义的引号会**静默吞掉后面的属性**
`design_note = "…他说"不要改"…"` -> 解析器在第一个内层引号处结束字符串，**不报错**，
`cost = 1` 被丢掉、`cost` 保持缺省 0 -> 植物"数据无效"、无法种植。
**规则**：`.tres`/`.tscn` 字符串内层引号用全角 `「」` 或 `""`，或 `\"`。
改完数据跑 `tools/check_tres_quotes.ps1`（**第 21 轮它又当场拦下了我新写的三份 `.tres`**）。
**断言要覆盖同一文件里靠后的字段** —— 第 18 轮 132 项断言没抓到，因为检查的字段写在坏行之前。

### 4.2 `extends SceneTree` 的 `_init()` 跑在**场景树初始化之前**
那时 `get_root()` 存在、`add_child()` 也成功，但所有节点 `is_inside_tree()` 都是 **false**，
`BattleScene` 的查找会依约返回 null -> 一大堆毫不相干的断言失败。
**验证脚本开头必须 `await process_frame`。**

### 4.3 `add_child.call_deferred()` 的窗口期
行为模块是延迟挂载的，所以"种下后立刻 `tick()`"那一步行为模块的父节点还是空的。
自测里种完植物要 `await process_frame` 再 tick。

### 4.4 `layout_changed` 是网格**改完之后**才发出的
所以不能"按新原点重算相对坐标"（那退化成恒等变换、什么都不动）。
正确做法：**记住上一次见到的布局（草坪原点），取差值，让实体按位移量平移**
（见 `ZombieManager` / `ProjectileManager` 的 `_last_lawn_origin`）。

### 4.5 `Dictionary.get()` 返回 Variant，`:=` 会让整行失效
本工程把"从 Variant 推断类型"当**错误**。第 21 轮实测后果：`var configured := float(d.get(...))`
**整个函数失效、速度恒为 0**（子弹原地不动）。凡读 `projectile_attack` / 任何 Dictionary 都要
写 `var x: float = float(...)`。同理 `var x := ceil(f)` 也要显式标 `float`。

### 4.6 两个"伤害量"不要混
- **造成的伤害**（`Damage.resolve()` 的结果）-> **只用于显示**（伤害数字）。
- **扣掉的耐久**（承伤前后总耐久之差）-> 血量记账。
`take_damage()` 的返回值是**前者**（第 20 轮业主明确要求），见 `core/hit_report.gd` 与 16.19 ②。

### 4.7 闸门要放在"唯一入口"
土豆地雷的"引信"要求"只在准备好时可用"。第 19 轮我在一条触发路径上加了检查，
另一条（"被啃食"）绕过了它 —— 业主实测发现了。修法是把闸门提到唯一入口
`Plant.request_pre_cast()`。**加约束时先找"这件事有几个入口"。**

### 4.8 别的坑
- `Object.set()/get()` 只作用于**已声明**成员；裸 `Node2D` 放不住临时属性（自测替身要写脚本类）。
- `planting.plant()` 失败时**只返回 null、不打印任何东西** —— 调试演示要自己报告结果。
- `sun_energy` 是 `RefCounted` 不是节点：要用 `BattleScene.find_value()`（"值能力"查找）。
- 修改含中文的文档/`.csv` 时**不要**用 PowerShell 的 `Get-Content -Raw` / `Set-Content`
  （5.1 会按 ANSI 解码）。用 `[System.IO.File]::ReadAllText/WriteAllText` +
  `New-Object System.Text.UTF8Encoding($false)`，或直接用文件编辑工具。
  ⚠ 用 `-split "\n"` 再 `WriteAllLines` 会产生 `\r\r\n`（我曾弄坏过 3000 行）；
  要用 `ReadAllLines`/`WriteAllLines`。删掉换行后要重新 `-join`，否则会剩空 "[" 块。
- 插入大段中文到文档时，**先 `Test-Path` + 打印行数确认读到了内容**，
  再按**行号**插入；`Replace(anchor, block)` 静默不生效过一次（白忙一轮）。
- 中文全角引号 / `$'...'` 在 PowerShell 命令行里极易被解析器吃掉 ——
  含引号或中文的替换**用文件编辑工具**做，别在 pwsh 里拼字符串。

## 5. 当前实现状态

| 系统 | 状态 |
|---|---|
| 分辨率/缩放/庭院布局 | ✅ 含整数倍缩放、`F5` 切预设；僵尸与子弹都随布局重排 |
| 数据层（Resource + `.tres`） | ✅ 植物 / 僵尸 / 防具 / 子弹 / 关卡；**`--verify` 可自检** |
| 国际化 | ✅ `translations/strings.csv` → `.translation`；**代码里不得出现自然语言字面串** |
| 植物（7 株）+ 行为分派 | ✅ 开关名 = `gameplay/plant_behaviors/<名字>.gd`；现有 3 个开关 |
| **发射形式** | ✅ 由 `PlantData.projectile_attack` 声明（方向 / 逐方向侦测 / 每方向几颗与间隔 / 速度 / 子弹）；**投掷只声明未实现** |
| 僵尸 + 防具 + 状态 | ✅ 含**防具溢出伤害**、**无敌/寒冷/冻结**三状态、受击闪烁 |
| 子弹 | ✅ 伤害与命中效应定义在 `BulletData`；**只会朝右飞**（见第 8 节） |
| 爆炸/效应 | ✅ `core/effects.gd`：圆形/矩形 + 中心 + 同排筛选 + 碰撞箱重叠 |
| 阳光 | ✅ "直接加阳光"（向日葵 15 秒周期 / 1 阳光 / 初始进度 0.5） |
| 显示 | ✅ 生命值文字、伤害数字、免疫提示、受击闪烁、卡牌冷却秒数、倒计时、按键清单 |
| 交互 | ✅ 点卡选中/toggle、右键取消、数字键选卡、点草坪种植、`-` 一键冷却 |
| **波次系统 / 胜负 / 小推车 / 融合 / 叶绿素 / 铲子** | ❌ **未实现** |

**调试按键**（屏幕右下角有清单，`ui/debug_overlay.gd::_key_legend()` 集中维护）：
`ESC` 退出、`F1` 调试视图、`F2` 阳光数值、`F5` 分辨率、`F6`/`F7` 僵尸调试、
`F9`/`F10`/`F11` 三个显示开关、`J`/`K`/`L` 放大倍数、`-` 一键冷却、
`1`~`9` 快速选卡、`Z`/`X` 阳光调试、鼠标左/右键。
命令行：`-- --verify`（数据自检）、`-- --spawn-zombies`、`-- --attack-demo`、
`-- --stage-demo`（含路障僵尸）、`-- --demo-report`。
（`F8` **不要用** —— 它在 Godot 里是调试器暂停键。）

## 6. 怎么写自测（第 21 轮的教训）

- 脚本放工程根目录、开头 `await process_frame`、跑完删掉。
- **测试替身要写脚本类**（裸 `Node2D` 放不住属性）。
- **同步清场**：`remove_child` + `free`，不要 `queue_free`（延迟释放会污染后面的查找）。
- **按状态推进，不要数帧**。例：与其 `plant.tick(142)`，不如
  "循环 tick 直到 `_burst_left[0] > 0`"；这样与数值无关，永远对。
  第 21 轮我在这上面错了四五次，浪费了大量时间。
- **先摆好局面，再等状态**：如果"等开火"的过程中子弹会打死你的测试目标，
  那后面的断言就会莫名其妙地失败（第 21 轮 3c 就是这样）。
- **断言要覆盖"同一文件里靠后的字段"**，不要只测那个文件的主要用途。
- 每轮都值得写"故意埋错"的负向验证（第 21 轮我埋 4 个问题验证 `--verify` 真的会抓）。

## 7. 第 20~21 轮刚做完的事（最新状态）

### 第 20 轮
- 土豆地雷**引信只在准备好之后可用**（闸门提到 `request_pre_cast()`）。
- 屏幕显示"**这一击造成的伤害**"（1800 打路障僵尸显示 `-1800`，不是 500）；
  新增 `core/hit_report.gd`，`damaged` 信号带**报告字典**。
- **免疫提示**（国际化键 `ui.combat.immune`，不带负号）；与**无敌**区分（无敌不报告任何东西）。
- **受击闪烁**：白遮罩 0 -> 0.333 -> 保持 1 厘秒 -> 0（淡入 2 / 保持 1 / 淡出 4 厘秒，匀速）；
  计时唯一一份在 `ui/hit_flash.gd`（**四个可调常量都在它顶部**）。

### 第 21 轮（最近一轮）
- **`--verify` 数据自检入口**（我批准做的）：`-- --verify` 跑 8 项"数据与接线"检查，
  通过退出码 0、失败列出并退出码 1。实现 `tools/verify_data.gd`，入口在 `scenes/main.gd`。
- **发射形式改为完全由植物自己声明**：`PlantData.projectile_attack` 收拢
  `bullet`（缺省豌豆）/ `speed_px_per_cs` / `start_offset_px` / 平射的
  `directions` + `detect_per_direction` + `shots_per_direction` + `shot_gap_cs` /
  投掷的 7 个键（只声明未实现）。
- `line_attack.gd` **改名为 `projectile_attack.gd`**，按 `attack_form` 分派。
- 旧的 `bullet_data` / `bullet_speed_px_per_cs` / `attack_burst_count` /
  `attack_burst_gap_cs` 降级为**兼容回退**。
- 修掉三个真 bug（见 16.20 ④）：Variant 推断让速度恒为 0；
  一轮打完没重装冷却 -> 每帧一轮、子弹无限；`_has_target(+1)` 误用 `leftmost_x_in_row()`。
- 实测：**60 项断言全过**；`--verify` 在干净工程上退出码 0、在故意埋 4 个问题的副本上退出码 1。

## 8. ★ 下一步该干什么（这是你接手后的第一件事）

**业主已批准的、明确排在最前面的两项**（详见 16.20 ⑥）：

### 任务 A：实现**投掷**形态（lobbed attack）的发射逻辑
- 变量已经声明好了，接手点在 `gameplay/plant_behaviors/projectile_attack.gd::_tick_lobbed()`
  （注释里写清了要补的两件事）。
- 需要的数据都在 `PlantData.projectile_attack`：`target_mode`（0 = 锁定敌人 / 1 = 地面落点）、
  `locks_per_throw`、`detect_per_range`、`shots_per_lock`、`shot_gap_cs`、
  `speed_x_multiplier`、`speed_y_multiplier`。
- **前置改动**：`gameplay/entities/projectile.gd` 现在**只会水平飞**，
  需要给它加"两个方向的初速度 + 重力"（业主："投掷出的子弹被预期使用**一套相同的公式**
  去分别计算横坐标初速度和纵坐标初速度，所以变量本身只通过引入倍率来体现这个子弹是
  很快击中落点还是需要一点时间才能击中落点"）。
- 参考原版：投掷类（卷心菜 / 玉米 / 西瓜）是抛物线，落在落点后再结算伤害。

### 任务 B：让 `directions` 支持**上下与斜向**（星星果的 5 个方向）
- 现在只实现 **±1（水平）**；`0`（上）/ `2`（下）/ 斜向需要给子弹加"飞行角度"。
  自检会主动报"这个方向目前不支持"，不会静默乱飞。
- ⚠ 顺带必须修掉：**`-1` 方向目前只影响"出生点"，子弹本身仍然朝右飞**。
  双向射手要真正可用就得修这一条。

> **A 与 B 指向同一个前置改动：`Projectile` 要支持"飞行方向"与"两个初速度"。**
> 建议先做这个前置改动（并给它写自测），再分别接投掷与斜向。

### 之后（按优先级）
| 优先级 | 事项 |
|---|---|
| 高 | **波次系统 + 胜负判定**（路线图 E1–E4）—— 现在没有"一局游戏" |
| 高 | **小推车**（7 节 / D6 剩余部分）—— 僵尸走到最左端目前只上报失败信号 |
| 中 | 把 `--verify` 接进构建流程（现在手动跑）；把 `tools/check_tres_quotes.ps1` 也挂上 |
| 中 | **融合系统**（第 5 节）与更多植物/僵尸内容 |
| 低 | 叶绿素、铲子、存档 |

**动手前请先**：读 `docs/GAME_DESIGN_DETAILED.md` 的第 2、3、16 节（字段表与既有决策），
以及 16.20（发射形式）与第 17 节路线图的当前进度。若我这次没指定任务，请先问我要做哪一项。

---

（以上为交接内容。若你已读完，请先用一两句话向我确认你理解的关键约束
——尤其是"禁止 `class_name`"、"厘秒 = 1 物理步"、"绝对不要杀 PID 7160"、
"`.tres` 里禁止裸引号"、"`Dictionary.get()` 要显式标类型"这五条——
并说明你打算怎么开始任务 A/B，然后再动手。）
