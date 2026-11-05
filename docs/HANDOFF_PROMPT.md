# 交接 Prompt —— 《植物大战僵尸：绯红之岩》(PvZCR)

> 把整份内容（从下面第一行开始）复制到新窗口即可开始。这是一个**长期协作**的项目，
> 请先完整读完再动手。

---

## 0. 你的角色与工作方式

你是这个项目的实现者（coding agent），我是 **Project Owner**。项目已有 **69 轮**迭代历史，
所有已确认的规则、决策理由、踩过的坑都写在 `docs/GAME_DESIGN_DETAILED.md` 里
（**约 12700 行，必须优先读它**，尤其第 2、3、16 节）。
**要动手加东西（植物 / 僵尸 / 关卡）时先读 `docs/ADDING_CONTENT.md`** ——
它是操作手册：字段清单、缺省值、`.tres` 的三条铁律、自检命令。（第 35 轮新增）
**要改文字 / 字体 / 字体样式 / 字重 / 描边 / 颜色 / 提示的停留时间时先读
`docs/STYLE_GUIDE.md`** —— 第 41 轮起它还是"字体样式系统在哪里定义"与
"文字是怎么被打印上去的"的答案（第 2 节）。
**要查任何启动参数 / 命令行开关时先读 `docs/LAUNCH_ARGUMENTS.md`** ——
第 49 轮新建的启动参数手册（**35 项**：引擎参数 / 游戏用户参数 / 工具脚本参数），
每一条都写明"加了会怎样、什么时候有效、会和谁互斥"，还讲清 `--` 前后该写哪一类。

**协作方式（请严格遵守）**：

1. **不确定就问，不要猜**。当我的表述有歧义时，先给方案再问，不要想当然开工。
   第 18 轮我有 4 项要求有歧义，问了之后一次就做对了；
   第 21 轮我问了"`--verify` 是什么意思"，我当场批准了做它。
2. **结论写进设计文档**。每次任务完成后：新增 `### 16.x` 小节（实现与实测）、
   在变更记录表（约 1590 行起）加一行、更新受影响的字段表。
   ⚠ **第 35 轮起还有四份"活文档"必须一起更新**（已写进 `PROJECT_RULES.md` 的
   "Keep the living documents current"）：**本文件**（状态表 / 教训 / 第 8 节下一步）、
   **`docs/ADDING_CONTENT.md`**（字段或目录一变就要改，字段表用
   `--script res://tools/update_doc_fields.gd` 重新生成）、
   **`docs/STYLE_GUIDE.md`**（第 41 轮起：字体样式、文字打印、提示时长、颜色常量一变就要改），
   以及 **`docs/LAUNCH_ARGUMENTS.md`**（第 49 轮新建：**启动参数一变就要同步**，
   否则"加了参数没反应"又得重新翻代码）。
3. **临时调试代码是临时的**。验证脚本放工程根目录（`verify_roundN.gd`），跑完就删。
4. **暂不引入任何美术资源**。现在全是占位图形（带中文名的色块），真实美术是路线图 G1。
5. **一次会话一个任务**（见 `PROJECT_RULES.md`）。我没指定任务时先问我，不要自己挑。
6. **★ 每次汇报都要给我一份「建议测试的项目」**（第 27 轮新增的工作原则，已写进
   `PROJECT_RULES.md` 的 "Every report ends with a test list"）：一行一项、用**玩家**的说法写
   （按哪个键 / 点哪里 / 看什么 / 期望看到什么 / 出问题是什么样），并说明怎么启动。
   无头已经证明过的东西不要推给我；我要判的是**手感、数值与观感**。

## 1. 工程基本信息

| 项 | 值 |
|---|---|
| 根目录 | `E:\Simo\Game Projects\pvz-cr` |
| 引擎 | **Godot 4.7**（`E:\Godot\Godot_v4.7-stable_win64.exe`，无头版 `..._console.exe`） |
| 语言 | **仅 GDScript**。⚠ **禁止 `class_name`**，一律 `const X = preload("res://...")` |
| 平台 | Windows + Android；画布 480×270，整数倍放大；⚠ 第 63 轮起 `F5` 切换分辨率预设的调试键已删除，改用设置界面的「游戏画面缩放」 |
| 时间单位 | **厘秒（cs）**。`physics_ticks_per_second = 100`，**1 物理步 = 1 厘秒**，全程整数 |
| 起步文档 | `docs/GAME_DESIGN_DETAILED.md`（先读）、`docs/ADDING_CONTENT.md`（加植物/僵尸/关卡的操作手册）、`PROJECT_RULES.md`；**改文字 / 字体 / 字体样式 / 字重 / 描边 / 颜色 / 提示时长前先看 `docs/STYLE_GUIDE.md`** |

**数据驱动**：字段定义在 `core/data/*.gd` 的 `@export`；`.tres` 里**只写需要覆写的字段**，
缺省值来自字段表。改数值优先改 `.tres`，不要改代码。

## 2. ⛔ 绝对不要做的事

1. **不要杀进程**：我开着 Godot 编辑器，**绝对不能结束**（更不要按进程名批量杀
   `Get-Process -Name "Godot*" | Stop-Process` —— 那已经杀过我一次）。
   只能结束你自己启动的进程（记下 PID）。
   ⚠ 第 29 轮实测：**编辑器换过进程号**（当时是 `PID 42352`，而且开的是另一个工程），
   所以**不要相信写死的 PID**：先 `Get-CimInstance Win32_Process -Filter "Name LIKE 'Godot%'"`
   看清命令行，凡是带 `--editor` 的一律不动。实机测试请在 `%TEMP%` 里做工程副本再启动。
2. **不要改 `core/damage_types.gd` 的 14 种伤害类型清单**（增/删/改名/排序）。
   这是我明确要求写进文档的原则（3.2.1）。亮色/暗色表**我自己会填**。
3. **不要还原我自己改的数据**。已知我改过：`sun_energy.gd` 的 `DEFAULT_INITIAL_SUN = 3`、
   两个陷阱的爆炸宽度 48→64、植物缺省冷却 7.5s→5s、三个植物 20s 冷却、
   `spawn_weight` 是浮点、僵尸啃食 50/50、寒冰射手 `cost = 6`、
   **樱桃炸弹的爆炸加了一行 `"contact_by_overlap": false`**（第 35 轮，圆心判定）。
   ⚠ **第 35 轮起"5 秒 / 20 秒"这些冷却值写成了常量名**（`&"fast"` / `&"slow"`，
   真值表在 `core/cooldowns.gd`）：那是同一个数值的另一种写法，**不是**把它改回去了。
4. **`.tres`/`.tscn` 字符串内部禁止裸 ASCII 双引号** —— 见 4.1，
   这个 bug 曾让两个植物完全无法种植且**零报错**，而且第 21 轮又差点重犯。
5. **不要把"造成的伤害"与"扣掉的耐久"混回一起**（见 4.6）。

## 3. 常用命令

```powershell
$godot = "E:\Godot\Godot_v4.7-stable_win64_console.exe"
$root  = "E:\Simo\Game Projects\pvz-cr"
# ⚠ 第 42 轮起先设这一行：沙箱里 Godot 写不了 %APPDATA%，不设它会 signal 11 崩（见 4.0）
$env:APPDATA = "$env:TEMP\pvzcr_userdata"

# 语法检查（单文件）—— 每次改完必做
& $godot --headless --path $root --check-only --script res://<路径>.gd

# 重新导入（改了 .tres / 翻译后）
& $godot --headless --path $root --import

# ★ 数据自检（第 21 轮新增，改完数据先跑这个）
& $godot --headless --path $root -- --verify        # 退出码 1 = 有问题

# 跑无头验证脚本（临时放工程根目录）
& $godot --headless --path $root --script res://verify_roundN.gd

# ★ 刷新 docs/ADDING_CONTENT.md 里的字段总表（第 35 轮新增）
#   改了任何 @export 字段 / 缺省值之后都要跑一次
& $godot --headless --path $root --script res://tools/update_doc_fields.gd

# 数据文件格式门禁（防第 19/21 轮那个静默 bug）
#  ⚠ 工程根目录的执行策略会拒绝未签名脚本 -> 复制到 %TEMP% 再跑
& "$env:TEMP\copy\tools\check_tres_quotes.ps1" -Root "$env:TEMP\copy"
```

**实机截图**：`tools/capture_gui.ps1`（纯 ASCII，参数 `-Project` / `-OutPng` / `-WaitMs` /
`-ExtraWaitMs` / `-UserArgs` / `-KillAfter`），做像素自检（草坪绿 RGB 87,140,61）。
⚠ 前台窗口抢占偶尔失败（探测循环报 `lawn samples = 0`，重跑即可）。
**离屏渲染探针必须用 GUI 版 exe**（`E:\Godot\Godot_v4.7-stable_win64.exe`）：
`--headless` 下图像是**全空**的（读回来的像素全是透明 / 黑），量"黄油糊在哪、
占几个像素"这类问题会得到"什么都没画"的假结论（见 4.33 / 4.51）。
⚠ 这里不列全部参数：**完整启动参数表见 `docs/LAUNCH_ARGUMENTS.md`**（第 49 轮新建，35 项），
包括优先级与互斥关系。

## 4. 血泪教训（务必先读，能省你几个小时）

### 4.0 ⚠ **沙箱里跑 Godot 要先改 `APPDATA`**（第 42 轮实测，不定它 Godot 根本起不来）

第 42 轮的工具沙箱**只允许写工程目录**（`E:\Simo\Game Projects\pvz-cr`），而 Godot 启动时
会去 `user://logs/` 写日志 —— 它在 `%APPDATA%\Godot\app_userdata\<工程名>\` 下，
**被沙箱拒绝**。症状是：

```
ERROR: Failed to open 'user://logs/godot2026-....log'.
CrashHandlerException: Program crashed with signal 11
```

**看起来像脚本语法错误（`--check-only` 也报 exit 1），其实是"用户目录不可写"**
（`PROJECT_RULES.md` 的"Verification and safety"早就记过这一条，只是这次是沙箱引起的）。
✅ 修法：把 `APPDATA` 指到一个**可写的临时目录**再跑：

```powershell
$env:APPDATA = "$env:TEMP\pvzcr_userdata"      # 每个新 shell 都要设一次
```

⚠ 另一处更隐蔽的：`--headless --import` 还要写**工程内的 `.godot/`** 缓存 ——
第 42 轮的沙箱连它都拒绝（`Cannot create file 'res://.godot/editor/...'`），
于是**翻译不会重新编译**（新加的键在游戏里显示为键名）。
若遇到这个，就换成"临时工程副本里 import，再把 `translations/strings.*.translation` 拷回来"，
或者让业主放开 `.godot/` 的写权限。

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

### 4.7 `.tres` 里**改了 `ExtResource` 的 id 却漏改引用** = 整个资源文件加载失败

第 29 轮业主自己把 id 改成了前缀式（关卡 1+、植物 101+、僵尸 201+，约定见设计文档 **2.1.1**），
但 `level_1.tres` 里 `zombie_roster` 还写着旧 id，于是：

```
ERROR: Can't load cached ext-resource id: 12_zombie
ERROR: Failed loading resource: res://data/levels/level_1.tres
```

**后果不是"那一项为空"，而是 `load()` 返回 null** —— 于是关卡的一切（植物卡、初始阳光、
草坪尺寸、波次）全部退回字段缺省值，而**游戏照常跑、屏幕上没有任何报错**。
症状与故障点看起来毫无关系（改的是僵尸名单，坏的是植物卡列表）。

**规则**：
1. 改 id 之后**全局搜索** `ExtResource("旧id")`，一处都不能漏；
2. `load()` 返回 null 之后 Godot 的字段访问是**安全的**（给缺省值、不崩），
   所以这类故障只能靠**看启动日志第一屏**或 `-- --verify` 发现；
3. `-- --verify` 现在会查"**同一个文件里 id 重复声明**"；
   查不出"引用了不存在的 id"（那是引擎自己报的，记得看日志）。

### 4.8 闸门要放在"唯一入口"
土豆地雷的"引信"要求"只在准备好时可用"。第 19 轮我在一条触发路径上加了检查，
另一条（"被啃食"）绕过了它 —— 业主实测发现了。修法是把闸门提到唯一入口
`Plant.request_pre_cast()`。**加约束时先找"这件事有几个入口"。**

### 4.9 ★ `reload_current_scene()` 会**当场**把当前场景摘下来（第 32 轮，业主实测闪退）

业主报的原话：*"游戏直接闪退。godot 报错：`Cannot call method 'set_input_as_handled'
on a null value`。报错位于 `battle.gd` 的 604 行。"*

**根因**：Godot 4.7 的 `get_tree().reload_current_scene()` / `change_scene_to_file()`
在**被调用的那一瞬间**就把当前场景从根节点上**摘下来**（真正的 `free` 排在帧末）。
于是调用它之后，那一帧里**任何** `get_viewport()` 都返回 **null** ——
而调用点往往在按钮回调里，回调返回后紧接着就会用到视口（`set_input_as_handled()`、
坐标换算……）。业主的报错行正是那一句。

**规则**：

1. **不要在信号/输入回调里换场景**。改成本工程的写法：战斗层发 `restart_requested`
   信号 -> `scenes/main.gd` **`call_deferred()`** 里换掉战斗场景；
2. **换场景时先 `remove_child()` 再 `queue_free()`**：新旧节点同名（`Battle`）时，
   若旧的还挂在父节点下，Godot 会把新加进来的那个**自动改名**成 `@Battle@2`
   （自测当场抓到：`get_node_or_null("Battle")` 返回 null）；
3. **凡是"可能已经被摘下来"的引用都要判空**（本工程里至少包括 `get_viewport()`）：
   它在引擎里是**合法状态**，不是"不可能发生"；
4. **复现这类问题要"让引擎自己派发输入"**：`Input.parse_input_event(事件)` 走的是
   真实的 `DisplayServer -> Window -> Viewport -> Node._input` 链路，
   而直接调 `battle._input(事件)` 会绕过一部分真实行为。
5. ⚠ **`free()` 之后不能再碰那个对象**（哪怕只是 `get_instance_id()`）——**直接段错误**。
   自测里要对照"新旧"时，请只保存 `int`，或给旧对象打一个 `set_meta()` 标记
   （`get_instance_id()` 在释放后**会被复用**，用它证明"换过了"是不可靠的）。

### 4.10 ★ 改文本文件：**不要用 PowerShell 重写**（第 33 轮，血的教训）

第 33 轮我想"删掉自测脚本里的几行调试输出"，用了

```powershell
$t = [System.IO.File]::ReadAllText($p)
$lines = $t -split "`r`n" | Where-Object { $_ -notmatch "F 调试" }
[System.IO.File]::WriteAllLines((Resolve-Path $p), $lines, (New-Object System.Text.UTF8Encoding($false)))
```

结果**整个文件变成 0 字节**（原因未查明：多半是"读到的内容为空"或路径解析出了岔子）。
更糟的是症状：Godot 跑一个空脚本时会**一直不退出**，于是我看到的是"测试卡住了 10 分钟"，
而不是"文件被清空了" —— 白排查了很久。

✅ **规则**：

1. **改文件只用编辑器工具**（read/write/edit），不要用 shell 重写文本；
2. 非要用 PowerShell 读写**含中文**的文件，必须
   `[System.IO.File]::ReadAllText/WriteAllLines` + 显式 `UTF8Encoding`，
   并且**写之前先确认 `$t` 非空**、**写完立刻验证文件长度与 BOM**；
3. 用 `pwsh` 启动 Godot 跑脚本时，**加超时**并观察输出；"无输出的长时间运行"要先怀疑
   "脚本是空的 / 参数错了"，而不是"游戏逻辑死循环"。

### 4.11 ★ 内置控件（`CheckBox` / `HSlider` / `OptionButton`）的最小尺寸要先量（第 33 轮）

第 33 轮做常规设置时用引擎内置控件（滑块/下拉/勾选框）——它们的**实际最小高度由
主题的图标 + 字体度量决定**，不是你给的 `custom_minimum_size`。实测：

| 控件 | 一行实际占多高 |
|---|---|
| `CheckBox` | **24 像素**（默认勾选图标 16×16 顶上去的） |
| `Button`（我自己的主题） | 17 像素 |
| `HSlider` / `OptionButton` | 17 像素左右 |

十行设置 + 1 行按钮 = **242 像素 > 画的 216 像素可用高度**，于是面板底部溢出屏幕
（"关闭"按钮被切掉一半，只有实机截图能看出来）。

✅ 做法：
1. **先量**：把 `get_combined_minimum_size()` 打到控制台再定面板尺寸（一行 print 省一小时）；
2. 勾选框换成"文字按钮"（`Button` + `toggle_mode`，文字"开/关"）之后每行只有 17 像素，
   而且状态比小勾选框**更醒目**；
3. **画布只有 270 高**：一屏能放几行是硬约束，先算清楚再排。

### 4.12 ★ 设置项与游戏状态"批量同步"会把还没应用的项写坏（第 33 轮）

"进关时把玩家设置应用到这一局"要逐项做（健康 -> 伤害 -> 冷却），而每一项都会触发
`display_changed`；回调里如果**把三项都从游戏状态抄回设置**，那么第一项触发时
"还没应用的那两项"还是**缺省值**，于是被写回玩家设置 + 存进档案 ——
症状是"我明明把伤害显示关掉了，进关之后它自己又打开了"。

✅ **只同步信号里带着的那一项**（`display_changed(field)` 本来就告诉你是哪一项）。
⚠ 这是"批量同步"这一类写法的通病：**凡是"一边逐个应用、一边整批回读"的地方都会这样**。

### 4.13 别的坑（历史遗留）
- `Object.set()/get()` 只作用于**已声明**成员；裸 `Node2D` 放不住临时属性（自测替身要写脚本类）。
  ⚠ **替身里要把"行为模块会读到的成员"全部声明出来**：第 27 轮的假发射者漏了 `conditions`，
  于是行为模块 `_ready()` 里读 `_plant.conditions` 时整块失效 —— **7 条断言全灭、读数全空**，
  而报错信息只说"不能给 Node 上的 conditions 赋值"。
- **"按属性名找一个值"不要走 `find_owner()`**（第 28 轮修的真 bug）：
  `BattleScene.find_value()` 内部原本用 `find_owner()`，而那条路走的是 `CAPABILITIES` 的
  "这个**节点自己**具不具备那几种方法"判据；`sun_energy` 是 **RefCounted（永远不是节点）**，
  于是同名条目让"按属性名兜底"的分支永远走不到 —— `find_value(..., "sun_energy")`
  **从第 17 轮起就一直返回 null**，症状是所有"演示先补阳光"的入口静默失效。
  现在它走专门的 `_property_holder()`（判据 = "属性非 null"）。
- **"每帧可能不同"的颜色/外观必须写在同一个"想要的值"函数里**（第 28 轮修的真 bug）：
  `Plant._refresh_condition_visual()` 的去重字符串 `EntityCondition.describe()` **含剩余时间**，
  所以只要身上有状态在倒数，它**每一步都会调 `_sync_armed_visual()` 重写填充色** ——
  前摇渐变的颜色刚设好就被覆盖回绿色（自测当场抓到）。修法：所有颜色都从
  `_wanted_visual_color()` 出来。
- **"谁画在上面"永远不要依赖节点顺序**（第 30 轮修的真 bug）：
  同一格的两株植物都是植物层的直接子节点、`z_index` 全是 0 时，绘制顺序 = **节点顺序**
  = 谁后 `add_child` 谁在上 —— 于是"先种南瓜头、后种豌豆射手"就变成豌豆射手压住南瓜头，
  与啃食优先级毫无关系。凡是"同一容器里的一叠东西要有确定的叠放次序"，
  就用**明确的 `z_index`**（或 `CanvasItem.move_child`），并且**由唯一入口在状态变化时重算**；
  别指望"加进去的先后"恰好等于你想要的顺序。
- **"上一轮留下的临时工程副本"会污染门禁**（第 30 轮虚惊一次）：
  `tools/check_tres_quotes.ps1` 的参数是 **`-Root`**（不是 `-Project`）；传错时参数被忽略、
  它退回扫描 `%TEMP%`，于是把**上一轮实验留在 `%TEMP%` 的工程副本**当成问题报出来
  （本次报的就是 `%TEMP%\pvzcr-a-stage` / `pvzcr-a-verify` 两份旧副本）。
  跑门禁时**先确认作用目录**（输出的路径应当是工程根目录），并且用完把 `%TEMP%` 副本删掉。
- `planting.plant()` 失败时**只返回 null、不打印任何东西** —— 调试演示要自己报告结果。
- `sun_energy` 是 `RefCounted` 不是节点：要用 `BattleScene.find_value()`（"值能力"查找）。
- 修改含中文的文档/`.csv` 时**不要**用 PowerShell 的 `Get-Content -Raw` / `Set-Content`
  （5.1 会按 ANSI 解码）。用 `[System.IO.File]::ReadAllText/WriteAllText` +
  `New-Object System.Text.UTF8Encoding($false)`，或直接用文件编辑工具。
  ⚠ 用 `-split "\n"` 再 `WriteAllLines` 会产生 `\r\r\n`（我曾弄坏过 3000 行）；
  要用 `ReadAllLines`/`WriteAllLines`。删掉换行后要重新 `-join`，否则会剩空 "[" 块。
  ⚠ **`translations/strings.csv` 带 UTF-8 BOM**（业主加了 `en_US` 列）：文件编辑工具
  写回时**会把 BOM 吃掉**，写完要用
  `[System.IO.File]::WriteAllText($p, $t, (New-Object System.Text.UTF8Encoding($true)))` 补回来。
- **自测里直接 `add_child()` 一个战斗场景时必须同时把它设成 `current_scene`**（第 32 轮踩到）：
  `BattleScene.find_owner()` 的第一步就是"从 `tree.current_scene` 往下深度优先搜索"，
  没设的话植物会搜到**上一次测试留下的空管理器** —— 症状是 `_collect_enemies()` 永远是 0
  （爆炸"看起来没生效"），而且**没有任何报错**。收尾时记得把 `current_scene` 清掉。
- **种植管理器按卡槽记冷却**（`card_slot >= 0` 时键是 `slot:N`，否则是 `plant:<id>`）：
  自测里连着种同一株植物（都传 `-1`）时第二次会被冷却挡住，
  而 `planting.plant()` 失败**只返回 null、不打印任何东西**。要连种就先 `finish_all_cooldowns()`。
- 插入大段中文到文档时，**先 `Test-Path` + 打印行数确认读到了内容**，
  再按**行号**插入；`Replace(anchor, block)` 静默不生效过一次（白忙一轮）。
- 中文全角引号 / `$'...'` 在 PowerShell 命令行里极易被解析器吃掉 ——
  含引号或中文的替换**用文件编辑工具**做，别在 pwsh 里拼字符串。

### 4.14 ★ `add_child.call_deferred()` 会让**第一个物理步**里 `get_parent()` 还是 null（第 34 轮）
`Plant._setup_behaviors()` 第 16 轮起一律用 `add_child.call_deferred(behavior)`，理由
（"`setup()` 在 `add_child(植物)` 之前被调，此时还没进场景树"）**是对的**，但副作用是：
行为模块在 `tick()` 里靠 `get_parent()` 找植物（见 `projectile_attack.gd` 的
`_ensure_plant()`），而**第一个物理步里父节点还是 null**，那一步行为整个不生效。
对豌豆射手只是"晚 1 厘秒开火"，但对第 34 轮的 `fuse_on_plant`（樱桃炸弹**种下即点燃引信**）
就是"引信没点着"（自测当场抓到）。
**修法**：能当场 `add_child` 就当场加，否则先攒进 `_pending_behaviors`，
在 `NOTIFICATION_ENTER_TREE` 里立刻挂上（同一帧、**早于**任何 tick）。
**教训**：任何时候"依赖 `get_parent()` 才能干活"的组件，都不要用延迟添加装配。

### 4.15 带类型的数组字段不接受**字面量数组**（第 34 轮）
`var allowed_types: Array[StringName] = [...]` 这种声明，在调用方写
`pack.allowed_types = [PlantTypes.ORDINARY]` 时会报
*"Invalid assignment ... with value of type 'Array'"* —— GDScript 的**字面量数组是 `Array`**。
要"调用方写起来自然"就把字段声明成无类型的 `Array`（代价是少一层类型检查，写注释说明），
否则就要在**每一个**调用点写 `Array[StringName]([...])`。

### 4.16 `_set()` 与 `Object` 的虚函数重名（第 34 轮）
给一个 `RefCounted` 写 `func _set(new_kind, slot) -> void` 会被引擎拒绝：
*"The function signature doesn't match the parent. Parent signature is `_set(StringName, Variant) -> bool`"*
（`Object._set` 是虚函数）。同类地雷还有 `_get` / `_notification` / `_to_string` / `property_list_changed`。
**自测里那条"信号次数"的断言也顺带提醒了我一件事**：每次改动 `Kind` 都应当**只发一次** `changed`
（toggle 取消也算一次变化）—— 数出来是 9 不是 10，才发现自己数漏了一条路径。

### 4.17 ★ 改完 `translations/strings.csv` 要 `-- --import` 一次（第 34 轮）
`--verify` 读的是 **CSV 源文件**，因此"键写对了"它能立刻确认；但游戏运行时读的是
**编译出来的 `.translation`**。第 34 轮我加完新键直接跑实机截图，奇兵卡上显示的是
**原始键名 `name.plant.cherrybomb`**（其他卡都正常，因为它们的键早就在编译产物里了）。
修法：`& $godot --headless --path $root --import`（会打印编辑器布局日志，属正常）。

### 4.18 ★ 手改 `.tres` 的**行尾逗号**：一个逗号能让主菜单说"找不到关卡表"（第 35 轮）
业主第 35 轮实测报回来的第一句话就是它：*"点击开始冒险时，提示找不到关卡表（工程数据有问题）"*。
根因是他在 `data/plants/cherrybomb.tres` 里手工加了一行 `"contact_by_overlap": false`，
**漏了行尾的逗号** -> 那个文件解析失败 -> `level_1.tres` 引用它 -> `adventure.tres` 引用关卡
-> 三个文件一起加载不出来 -> 主菜单只看到"关卡表加载失败"。

**当时 `--verify` 其实报了三条**，但它们平铺在一起（"植物表加载结果为 null / 关卡表加载结果为 null /
关卡加载结果为 null"），看起来像**三个问题**，而真相是"一个根因 + 两个被牵连"。
第 35 轮的修法有两半：
1. `--verify` 新增一条检查（**每一个 `.tres` / `.tscn` 都加载得出来吗**），并且
   **分清根因与波及**：加载失败的文件若"它引用的东西里没有失败者"，它就是根因
   （纯文本读 `path="res://..."` 判的，不需要理解 `.tres` 语法）；
2. 主菜单点"开始冒险"失败时**直接报出文件名**（`ui.menu.data_error`）。

教训：**改完 `.tres` 一定要跑 `--verify`**；写内联字典 / 数组时，
"最后一项不要逗号、中间每一项都要"这条要当成肌肉记忆（本文件 4.1 说的是引号，
这条说的是逗号，两者都会**让整个文件消失**）。

### 4.19 ★ 给一个已有 UI 加"新的鼠标按键"时，先查它有没有判按键（第 35 轮）
业主第 35 轮要求"按下鼠标滚轮（中键）直接给一格植物应用叶绿素"。落地时发现：
右上角三个按钮 / 铲子按钮 / 叶绿素那一行 HUD 的 `handle_click()` **都没有判按键**
（`ui/speed_controls.gd` / `ui/shovel_button.gd` / `ui/plant_food_hud.gd`）——
于是"中键点在叶绿素那一行上"会先被那一行吃掉，变成"选中叶绿素"，中键的活儿根本轮不到。
（顺带发现老毛病：**右击**那些按钮也会触发它们，而业主第 19 轮的规则是"右击任意位置取消选中"。）
修法是一行：`_handle_ui_input()` 里那段"按钮命中测试"只认 `MOUSE_BUTTON_LEFT`。

教训：新增一种输入入口时，要把**所有**已有的点击消费点过一遍，看它们是不是"什么都吃"。

### 4.20 ★ 平台限定的设置项要"藏界面"与"停应用"两处都做（第 36 轮）
业主第 36 轮加的"窗口显示模式"**仅电脑**。只在界面里隐藏**不够**：
`GameSettings.from_dict()` 仍会读存档、`apply_all()` 仍会在开机与回主菜单时跑 ——
如果 `apply_window_mode()` 不自己判平台，手机端就会去调它。
因此判据 `GameSettings.is_desktop()`（= `OS.has_feature("pc")`）在**两处**各用一次：
`ui/settings_panel.gd::_build_rows()` 决定**建不建这一行**，
`GameSettings.apply_window_mode()` 决定**做不做**。以后再加"仅某平台"的设置项照此办理。

### 4.21 ★ 手绘面板的 `_draw()` 永远画在**所有子控件之下**（第 37 轮）
第 37 轮要在设置面板里弹一个盖住若干行的提示小框。第一版把底板与文字都画进面板自己的
`_draw()`，结果**全被下拉框、按钮盖住** —— 因为 `CanvasItem._draw()` 的绘制顺序是
"父节点先画、子控件后画"，面板的背景/文字再高级也在子节点下面。
正确结构：**覆盖层必须是后加的子节点**。本轮用两个：
`_popup_frame`（`mouse_filter = IGNORE`，连 `draw` 信号到 `_draw_popup_frame`，只画底板+遮罩+文字）
与 `_popup`（`mouse_filter = STOP` + `z_index = 100`，挡输入 + 承载按钮），
两者都在行控件之后 `add_child`，因此天然在最上层。
教训：**要"盖住别人"的手绘内容，就得是一个比它们晚加入的子节点**；别指望 `_draw()` 的层级。

### 4.22 ★ 加一门语言有"第 4 步"，漏了它**没有任何报错**（第 39 轮）

第 39 轮做语言开关时才发现：`translations/strings.en_US.translation` 这个文件**一直存在**
（业主加 `en_US` 列时导入生成的），但 `project.godot` 的
`internationalization/locale/translations` **只登记了 `zh_CN`** —— 于是英文资源从未被加载，
语言一换成 `en_US` 就**整屏显示键名**（`tr()` 找不到译文时返回键名本身）。

✅ **规则**：加语言 = ① `core/locales.gd` 的 `ALL` 加代码；② CSV 加一列并填满；
③ CSV 加 `ui.language.<代码>` 的**母语自称**（两列同值）；④ `--headless --import`
生成 `.translation` **并把 `res://translations/strings.<代码>.translation` 写进
`project.godot` 的 `internationalization/locale/translations`**。
完整清单写在 `core/locales.gd` 的文件头与设计文档 **11.1.1**。

### 4.23 ★ `_refresh_all_labels()` 会把"自己设过字号"的 Label **刷回 8 号**（第 39 轮）

`ui/screen_ui_layer.gd::_refresh_all_labels()` 对屏幕 UI 层里的**每个** `Label` 按
meta `base_font_size`（缺省 = 正文 8）重设字号。而
`ui/big_text_banner.gd::make_text()` 显式设了更大的字号却**没有写那个 meta** ——
症状是"改一下用户界面缩放，`READY` / `PLANT!` / 旗帜波横幅就变小了"。

✅ **规则**：任何**不走 `make_label()`** 的 `Label`，都要自己写 meta：
`base_font_size`（字号）与 `base_outline_size`（描边宽度，见
`ScreenUiLayer._apply_label_size()` 的两种约定）。这一类 bug 只在"改缩放"时才出现。

### 4.24 ★ "缩放所有 GUI"的唯一做法：**一个倍率来源 + 广播重排**（第 39 轮）

第 33~38 轮 `gui_scale` 只乘在字号上，于是"字变大了、按钮与面板没变"（字撑破按钮）。
第 39 轮扩成"缩放所有 GUI"时，正确的结构只有一种：

1. **唯一倍率来源**：`ui/screen_ui_layer.gd::scale_of(screen_ui_layer)`
   （null -> 1.0，因此无头自测能直接实例化组件）。组件**不许**自己读
   `GameSettings.gui_scale_percent`；
2. **组件把几何量写成"设计像素"**（= 100% 时的数值），绘制/布局时乘倍率；字号走
   `font_size(base)`（它已经是"设计字号 × 倍率"）；
3. **重排靠广播**：`set_gui_scale()` 递归调用所有实现了 `on_gui_scale_changed()` 的子节点 ——
   加新组件时**没有一张需要维护的清单**，忘不掉；
4. 内置控件的皮肤（圆角、样式盒内边距）在 `ui/ui_theme.gd::build(size, scale)` 里跟着走。

⚠ **根本约束（业主尚未裁）**：画布只有 480×270，而本工程的界面本来就占掉一大半。
实测（设计画布 480×270）：**125% / 150% 可用**；**175% / 200% 会把设置面板与左侧卡牌列切出屏幕**；
**玩家档案面板（432×236）从 125% 起四边都被切**。第 39 轮**照业主要求实现**、
**不做夹取也不隐藏档位**，把取舍留给业主（设计文档 16.39 ③ / 14.4 第 39 项）。

### 4.25 ★ 无头下的"可见范围"是 **480×480**，量"放得下"要按设计画布 480×270（第 39 轮）

`--headless` 的窗口是正方形（实测 `get_root().get_visible_rect()` = **480×480**），
而 `stretch/aspect = expand` 会把可见虚拟范围按窗口比例拉高 —— 于是同一个面板
在无头下"放得下"、在实机 16:9 窗口下却可能超出。**凡是要判"会不会超出屏幕"，
一律按设计画布 480×270（或 `GameConstants.canvas_size()`）算**，
不要拿无头下 `get_visible_rect()` 的实际值当基准。

### 4.26 ★ `HSlider` 的轨道高度 = **样式盒的 content margin 之和**（第 40 轮，业主报的"滑块没有轨道"）

业主：*"设置中的滑块控件只显示了滑块，没有显示轨道。"* 查明的根因：

* Godot 的 `Slider` 画轨道时用的高度是 **`stylebox->get_minimum_size().height`**，
  而 `StyleBoxFlat.get_minimum_size()` 就是**上下 content margin 之和**；
* 第 33 轮为了"别让槽顶破行高"把那两个 margin 写成了 **0** -> 轨道被画成**零高度**，
  屏幕上只剩把手。**改颜色、加描边都没有用，因为压根没画出来。**

✅ **规则**：给滑块的槽（`slider` / `grabber_area`）**留 3 像素上下的 content margin**
（× GUI 缩放）。把手是**图标**（`grabber` / `grabber_highlight`）：不给就用引擎默认的
16×16，会顶破 17 像素的行高 —— 本轮改成自绘的小圆点。
**取证方式**：实机截图 + 数像素（改前"槽色"只命中 177 个采样点，改后 1051、填充 3716）。

### 4.27 ★ 窗口尺寸是**异步**落定的：改完窗口要**下一帧**再算一次基准画布（第 40 轮）

业主：*"全屏模式被关闭导致游戏窗口自行变成自定义分辨率时，鼠标悬停的位置和游戏里可点击的位置
不一样。"* 本轮查明并修掉的两半：

1. **窗口停在一个"没人指定过"的尺寸上**：本工程启动就是全屏，"上一次的窗口尺寸"并不存在，
   而"窗口分辨率"此时是**自动**（空串）。于是窗口尺寸由引擎/系统随手决定，面板的"拖动检测"
   还会把它记成"自定义"。**修法**：切到"关"且分辨率为自动时，主动选
   `GameSettings.default_windowed_resolution()` = **比屏幕小一级的预设**（见设计文档 11.11.4）。
2. **`DisplayServer.window_set_size()` 不是立刻生效的**（Windows 的窗口管理器稍后才应用），
   而"强制 N 倍"的基准画布是**按当前窗口尺寸反推**的 —— 同一帧里读到的可能还是旧尺寸。
   **修法**：`GameSettings.apply_world_zoom_next_frame()`（隔一帧再算一次）。

⚠ **没查明的部分**：那个"错位"本身**没有复现**（要真的去点、且依赖切换瞬间的时序）。
本轮用**真实光标**实测了切换后的映射：`Viewport.get_mouse_position()` 与
"屏幕坐标经 `get_screen_transform()` 反变换"**完全一致（差 2e-5 像素）**。
**不要声称根因已修掉**（已登记 14.4 第 42 项）。

### 4.28 ★ 可见虚拟范围变了，要靠**唯一入口**广播重排（第 40 轮，业主报的"右上角按钮消失"）

业主：*"调整用户界面缩放和游戏画面缩放时，右上角的按钮有可能会「消失」……"*。
根因：改"游戏画面缩放"会改基准画布 -> `get_visible_rect()` 变了，而第 39 轮只给**一部分**
组件接了 `size_changed`（漏了 `ui/speed_controls.gd` 与 `ui/shovel_button.gd`）——
它们**留着旧坐标**，看起来就是"跑到屏幕外面"。

✅ **规则**：重排的广播放在 `ui/screen_ui_layer.gd::_on_viewport_resized()`（**唯一入口**），
它向所有实现了 `on_gui_scale_changed()` 的子节点广播；组件自己不必记得接信号。
⚠ **实测**：`content_scale_size` 改变时 `Viewport.size_changed` **会**发出、且信号处理里
`get_visible_rect()` 已是新值 —— 因此**不需要每帧轮询**（符合"不要每帧轮询"的性能原则）。

### 4.29 ★ CSV 值里的**裸 ASCII 逗号**会让译文静默只剩前半句（第 40 轮）

`translations/strings.csv` 是逗号分列：英文文案里写一个 `,`（例如
`…(select then click a plant, or middle-click)…`）就会**多出一列**，
`tr()` 只返回逗号前面那半句，而且**没有任何报错**。
✅ 用全角 `，` 或 `—`；自测里有一条"每一行正好 3 列"的断言挡着（第 40 轮靠它抓到 1 处旧账）。

### 4.30 ★ `tr()` 的 `\n` / `\\` **Godot 的 CSV 导入器已经做掉了**（第 40 轮实测）

业主第 40 轮要求"警告文本支持多行：用 `\n` 换行、用 `\\` 输入一个 `\`"。探针实测：

| CSV 单元格 | `tr()` 拿到的字符码 |
|---|---|
| `A\nB` | 65, **10**, 66（已经是真换行） |
| `A\\B` | 65, **92**, 66（一个反斜杠） |
| `A\qB` | 65, 92, 113, 66（认不出的转义**原样保留**） |

因此 `core/text_escapes.gd` 是**幂等的兜底**（自测里有"处理两遍结果一样"的断言），
真正要写的是**渲染端**：折行逻辑必须先按显式换行切段、再按字折行
（`ui/settings_panel.gd::_wrap_text()` / `ui/main_menu.gd::_wrap_message()`）。
⚠ 顺手踩到并修掉的一个观感问题：按字符折行会把"建议不超过 **150%**"切成 `15` / `0%）` ——
现在折行前会把行尾的**数字串整体挪到下一行**。

### 4.31 ★ `queue_free()` 之后 `x != null` **本身就已经是 false**（第 41 轮）

自测里想证明"这个节点真的被释放了"时，**不要写**
`x != null and not is_instance_valid(x)` —— 节点被释放后，那个变量与 `null` 的比较
**已经是 false**，于是这条断言永远不成立（第 41 轮为此白跑两次）。
正确写法：`_ok(not is_instance_valid(x), ...)`。
⚠ 而且 `queue_free()` 是**延迟**释放、删除队列在**空闲帧末尾**才清，
所以紧随其后的那个物理帧里它**仍然有效** —— 按状态循环等
（`while is_instance_valid(x) and n < 10: await process_frame`），别数帧。

### 4.32 ★ 局部变量**不要叫 `size`**（第 41 轮）

`Control` / `Node2D` 都有自己的 `size`。在方法里写 `var size: int = ...` 之后，
同一个方法里**本意是"控件矩形"的 `size.x`** 会被解析成"那个整数的 x"，
报 `Cannot find member "x" in base "int"`（看起来像引擎的怪错，其实是变量遮蔽）。
第 41 轮在 `ui/plant_food_hud.gd::_draw_hint()` 里踩到，改名 `text_size` 即好。
同类地雷：`name` / `position` / `visible` / `text` 也都是常用控件属性名。

### 4.33 ★ 改"文字排版"要用**离屏渲染数像素**来量，不能只看算式（第 41 轮）

业主报"名字的行间距太大"时，`Font.get_height(6)` 说"一行 9 像素"，
而真正画出来的**墨迹只有 5 像素** —— 纸面算式与观感差了一倍（第 41 轮 ③ 的表）。
做法（第 41 轮两个探针都用它）：`SubViewport`（`transparent_bg = true`、
`render_target_update_mode = UPDATE_ALWAYS`）+ 真组件 + 两帧 `RenderingServer.frame_post_draw`
-> `get_texture().get_image()` -> 逐行/逐列统计"接近白色"的像素。
⚠ 两个细节：① 读回来的颜色是**预乘 alpha** 的（要比较 `color × alpha`，否则会以为颜色错了）；
② 两个图形别摆在同一行 / 同一列上，否则量出来的宽度会互相污染（第 41 轮第一次就量错）。
**无头（`--headless`）下图像是全空的**，这类探针必须用 GUI 版 exe 跑。

### 4.34 ★ "按墨迹居中"要按**字形轮廓**，不是"行盒"也不是"纹理盒"（第 41 轮续 2）

业主报"游戏场景中植物卡上 sun / plant food 的字没有居于圆圈正中心"。追下去发现
**"居中"有三种口径，差异肉眼可见**：

1. `TextDraw.baseline_in_rect()` 竖直按 **`font.get_height()` 那个行盒**居中 ——
   行盒把上伸 / 下伸 / 行距都算进去，比数字墨迹高得多，且**上下留白不对称**
   （实测 7 号字：行盒 10 像素、数字墨迹只有约 5.1 像素；数字上方留 3.08、下方只留 1.81），
   于是行盒中心比数字墨迹中心**高**、数字被**摆低 0.633** 虚拟像素（Burbank Big、10 像素消耗圆）；
2. 已有的 `TextMetrics.measure()["ink"]` 是**字形纹理盒**（抗锯齿内边距、且上下不对称），
   比真实墨迹中心低 **0.367** —— 所以"看起来是按墨迹居中"，其实还是偏；
3. **字形矢量轮廓**（`TextServer.font_get_glyph_contours()`）才是零误差的"看起来的中心"。

修法：新增 `TextMetrics.visual_bounds()` + `TextDraw.baseline_in_rect_ink()` /
`draw_centered_in_ink()`；卡牌圆里的数字改走它，并传 **`snap = false`**
（取整最多再引入半个虚拟像素；界面文字是抗锯齿 + 亚像素定位画的，不取整不会糊）。
实测误差：行盒 **+0.633** / 纹理盒 **+0.367** / 轮廓且不取整 **0.000**。

⚠ 只对**内容确定没有下伸部**的字符串（数字、大写）换轮廓口径；正文 / 名字含下伸部，
行盒口径反而更稳（不受个别字符影响）。见设计文档 **16.42**、`STYLE_GUIDE.md` **2.4**。

### 4.35 ★ "可模块化调整"的落地形状：**一张以名字为键的表 + 一个纯静态算式**（第 41 轮续 3）

业主想把四个"大字号演出"横幅（READY / SET / PLANT! / 大波预警）的**字号 / 描边 / 位置**
等效果**完全拆开、各自可调**。旧结构只有"正文档 / 加大档"**两档**，于是 READY / SET /
大波预警被迫**共用**同一档，单独调一个做不到。

✅ **做法**（`ui/big_text_banner.gd`，可当模板抄）：

- 把每个对象的全部可调项写成 **`SPECS` 表**里的一条：`{ 代号: { 字段: 值, ... }, ... }`。
  一条一个对象（这里是四个横幅），**每条都把字段写全**，就天然"互不影响、一眼可对比"。
- 再写一份 `DEFAULTS` 当**漏项兜底**（`DEFAULTS.merged(SPECS[代号], true)`，缺项不崩）。
- 代号用**常量**（`READY` / `SET` / …）而不是裸字符串，并给一个 `ALL` 清单（将来做调参面板）。
- 把"**算位置 / 算颜色**"这类**纯计算**抽成**静态函数**（`layout_for(代号, 可见矩形, 缩放)`），
  它**不碰任何节点** —— 自测可以直接喂一个假尺寸断言，不必截图量像素（同 `motion_at()`）。

⚠ 反面教材：把可调项散成 `FONT_SIZE_NORMAL` / `OUTLINE_WIDTH_LARGE` 这类"档位"常量，
一旦某个对象想单独变一点，就要么再加一档（牵动别人）、要么把值写死在调用方（找不到）。
**"档位"只适合"确实只有几档、且大家共用"的场景。** 见设计文档 **16.43**、`STYLE_GUIDE.md` **6.1**。

### 4.36 ★ 含 `await` 的测试函数**不 `await` 就整段不执行**（第 42 轮，最危险的一种假绿）

无头自测脚本里，凡是**含 `await` 的函数都是"协程"**。从 `_init()` 里像普通函数那样调它：

```gdscript
func _init() -> void:
    await process_frame
    _test_panel_selection()      # ✗ 这是一个协程，这样调它整段不执行
    await _test_panel_selection()  # ✓
```

**后果**：那一小节的断言**一条都没跑**，而汇总行照旧打印
`=== 第 42 轮自测结束：105 通过 / 0 失败 ===` —— 看起来全绿，其实四个小节是空的。
第 42 轮把四个调用补上 `await` 之后，断言数从 **105 涨到 214**（也就是说**一半的测试
从来没跑过**）。这是比"失败"危险得多的一种错，因为它**没有任何症状**。

✅ **规则**：写自测时，**每加一个含 `await` 的测试函数，就在 `_init()` 里 `await` 一次**；
跑完之后**核对断言条数**（第 42 轮就是靠"我明明加了 5 条断言、数字却没动"才发现的）。
⚠ 同类地雷：`await` 一个**没有返回类型标注**的协程函数，拿到的可能是 `null`
（第 42 轮还因此在 `if battle == null: return` 上静默跳过了一整节）。

### 4.37 ★ `CanvasLayer` **不是** `CanvasItem`；而"叠层里的 Label"往往不是它的子节点（第 42 轮）

第 42 轮要"演出期间把右下角那片调试读数藏起来"，写了：

```gdscript
if node is CanvasItem:          # ✗ 调试叠层是 CanvasLayer，这一条把它整块跳过
    node.visible = false
```

`CanvasLayer` 直接继承 `Node`（**不是** `CanvasItem`），所以守卫**静默放行**；
更要命的是那片读数**不是叠层的子节点** —— 它是 `_screen_ui.add_child(_label)`
（挂在屏幕 UI 层上），因此"藏叠层"本来也影响不到它。

✅ **规则**：要藏"一整块调试/演出界面"时，① 判据用 **"有没有 `visible` 属性"**
（`get_property_list()`）而不是 `is CanvasItem`；② **顺着它给出的访问入口把子部件也收掉**
（第 42 轮为此加了 `DebugOverlay.readout_label()`）。
**取证方式**：离屏渲染探针里那片字明明白白还在屏幕上，而 `node.visible` 打印出来已经是 `false`。

### 4.38 ★ 几何量**不许**依赖"当前镜头"（第 42 轮，反馈环）

`level_intro` 要把僵尸名单摆在屏幕右边，于是先算"名单的右边界"、再由它算"镜头该在哪"。
第一版的右边界写成了**读当前镜头**的：

```gdscript
func _lineup_x_right() -> float:
    return _camera.position.x + visible.size.x * 0.5 - 4.0   # ✗
```

而 `_camera.position` 又是由 `lineup_position()`（它调用上面这个函数）算出来的 ——
**一个反馈环**：镜头每帧把自己往左拽一点，最后名单被挤进草坪、还跑出屏幕。
症状在屏幕上很显眼（探针一眼看出），而**算术上完全说得通**。

✅ **规则**：凡是"布局算式"，输入只许是**与镜头无关的量**（草坪矩形、可见矩形、
格子尺寸、身宽）。要表达"相对某个固定机位"，就用那个机位常量（这里是
`gameplay_position()`），**不要读 `_camera.position`**。
第 42 轮为此在自测里加了一条"把镜头挪到 `(-500, 999)`，几何量必须一模一样"的断言。

### 4.39 ★ 先量几何、再定界面；离屏渲染探针一次抓到 5 个 bug（第 42 轮）

第 42 轮的两个新界面（开场演出 / 选卡界面）第一次跑离屏探针就抓到 **5 个真 bug**，
而当时的无头断言**全绿**：

| 现象 | 为什么断言看不见 |
|---|---|
| 标题栏三个按钮整体偏右、"暂停"跑到面板外 | 原来的断言只查"在**屏幕**内"，没查"在**面板**内" |
| 悬停信息块压住第 4 列卡牌 | 两个矩形各自都在屏幕内，**互相压住**看不出来 |
| 名单被挤进草坪（反馈环，见 4.38） | 需要"把镜头挪走再算一次"才会暴露 |
| 提示条被推出面板左边 | 同上：只查了屏幕范围 |
| 调试叠层"以为藏了、字还在"（见 4.37） | 需要**看图**，代码里那一行看起来是对的 |

✅ **做法**：涉及**版面**的新界面，先写一个**离屏渲染探针**
（`SubViewport` + 真场景 + `get_texture().get_image().save_png()`，跑完即删），
把每一屏渲染成 PNG 自己看一眼；**同时**把"相对关系"写成断言
（"按钮必须在**面板**内"、"卡片与信息块不许相交"、"几何量与镜头无关"）。
⚠ 探针有两个必须记住的坑：`_init()` 里 `force_draw()` 之后再 `await frame_post_draw`
读到的是**上一帧**（正确顺序：改状态 -> `await process_frame` -> `await frame_post_draw` -> 读图）；
而且**它没能可靠复现"演出中段"的多帧画面** —— 所以**观感（速度、手感）仍然只能靠业主实机看**。

### 4.40 ★ 业主给的"比例"是**相对关系**，写进代码前先把它们凑成 1（第 42 轮续）

业主：*"把屏幕划分成左、中、右三个部分（比例暂定为 15:65:30）"*。
我照字面把三个常量写成 `0.15 / 0.65 / 0.30` —— **合计 1.10** —— 而那三个数是乘在
**整屏宽**上的，于是三段加起来比屏幕还宽 **48 像素**、右段整块跑到屏幕外，
**运行时不报任何错**（只是画到屏幕之外了）。

✅ **规则**：拿到"a : b : c"这种写法，先做一次归一（`15+65+30 = 110`，
所以右段其实是 `30/110`，或者干脆按"剩下多少"算：`100 − 15 − 65 = 20`），
**并且加一条断言/门禁查"所有比例之和 = 1.0"**（第 42 轮续把它加进了 `--verify`
的第 18 项，因为这是一条"改一个常量就可能踩到、而且没有任何症状"的检查）。

### 4.41 ★ 绘制与命中判定必须共用**同一个**几何入口（第 42 轮续）

选卡界面从右边缘滑入：`set_slide(0.5)` 时绘制算对了偏移（屏幕上的东西右移了 240 像素），
可是 `sections()`（**命中判定**用的那个函数）**不含**偏移 —— 于是"看到的"与"点得到的"
差 240 像素。更早一版还反着来：`_draw()` 里又减了一次偏移，两次互相抵消、**滑入看不出效果**。

✅ **规则**：界面里所有矩形都从**一个**函数出来（这里是 `sections()`），
"偏移 / 滚动 / 缩放"这类整体变换**并进那个函数里**，绘制与命中都调它，
**任何一处都不许自己再算一遍**。

### 4.42 ★ "浮层"要分两趟画（第 42 轮续）

右侧僵尸的"名字 + 简介"浮层"优先放在那一只的**下方**" —— 而下方正是**下一条**的位置。
在同一个 `for` 循环里"画一条、需要时画浮层"，后画的条目会把浮层**盖住**，
屏幕上看就是"悬停完全没反应"（两张截图的字节数一模一样）。

✅ **规则**：凡是要"压在所有同类元素之上"的东西（浮层、提示、选中框），
统一**分两趟**：第一趟画完所有元素，第二趟画浮层。
⚠ 顺带一条同源的坑：在探针里手改内部状态（`panel._hover_zombie = 0`）之后**必须
`queue_redraw()`**，否则帧根本没重画（我为此白看了一张图）。

### 4.43 ★ 任何"按网格几何摆放"的东西都要等 `_apply_layout()`（第 43 轮续）

`Battle._ready()` 的顺序是 `_setup_level() -> _setup_sun() -> _setup_plant_food()
-> _build_nodes() -> _apply_layout()`，而**网格是在最后那一步才 `configure()`**
（`Grid.new()` 默认 **0 行 0 列**）。

`LevelIntro.start()` 在 `_build_nodes()` 的**最后**被调用 —— 那一刻 `lawn_rect()` 是
`(0,0,0,0)`、`_row_centers()` 是空数组，于是开场僵尸名单被摆到了**世界坐标左上角**。
业主看到的现象是 *"本关会出的僵尸展示在草坪上方"*（其实是屏幕左上角），
而代码里"看起来"完全正常。

✅ **规则**：把"按网格几何摆放"的那一半抽成一个钩子（`LevelIntro.on_layout_ready()`），
由 `Battle._ready()` 在 `_apply_layout()` **之后**调一次；此后网格再变时靠
`ZombieManager.reflow_to_layout()` 的**刚性平移**跟上（不要重建）。
⚠ `Battle._ready()` 里本来就有这段注释（"命令行参数触发的动作必须放在 `_apply_layout()`
之后……见 16.11"）—— 这是同一个坑的**第二次发作**，写新代码时先看一眼那儿。

### 4.44 ★ 一个"滑到屏幕外"的界面**仍然是可见的**（第 43 轮续）

业主报 *"开场时，画面因未知原因而变暗了。预期为不应变暗，和实际游戏时亮度相同。"*

根因：选卡界面有一层**全屏 55% 黑**的遮罩，而它在演出期间**已经在场景里**
（只是整块滑到了屏幕外/下方），于是那一层黑**每一帧**都盖在整幅画面上。

✅ **规则**：界面的"可见"与"画在哪"是两件事。凡是**整块界面级别**的覆盖层
（遮罩 / 黑边 / 渐变），都要问一句"它在过渡期间画在哪"，并让它跟着过渡进度淡入淡出
（`SeedSelectPanel.scrim_alpha() = COLOR_SCRIM.a × (1 − slide)`）。
⚠ 用**离屏渲染的整幅均值亮度**当判据最省事：演出期间与正式游玩应当基本相等
（实测 82.6 vs 83.6；旧写法会掉到 40 上下）。

### 4.45 ★ 数据写错、运行时**一句错都不报**：靠 `--verify` 拦住（第 43 轮续）

业主新增高坚果之后报 *"不知道为什么没有出现在选卡界面"*。根因是它的
`plant_type` 写成了 **`fusional`** —— 融合植物按设计**不能被携带**，因此两列卡槽
都不会出现它。`available_plants` 里又明明列着它，于是"名单里有、界面上没有"，
**零报错**。

✅ **规则**：每修好一个"静默的数据错误"，就往 `--verify` 里加一条拦它的检查
（这一轮加了两条：`available_plants` 不许出现融合植物、错峰滑入常量之和 = 1.0）。
⚠ 加完**要当场把错误改回去验一次**（把 `plant_type` 改回 `fusional` -> `--verify`
应当报 1 个问题、退出码 1），否则你不知道这条检查是不是真的会响。

### 4.46 ★ **写了一个入口不等于用上了它**（第 43 轮续）

第 42 轮业主定的"两组都装得下就跳过选卡"规则，代码里**早就写好了**：
`SeedSelectPanel.needs_selection()`（静态判据）+ `Battle.skip_lineup_and_start()`
（自动全带 + 开打）—— 但**没有任何地方调用它们**。第 1 关有 11 株常规植物（> 5 槽），
所以"永远需要玩家挑"，这条规则一整轮都没被暴露；而当时的自测只断言了**静态判据**，
于是它绿了一整轮。

✅ **规则**：像"规则 -> 界面 -> 开打"这种跨三层的规则，断言要打到**最外面那一层**
（这一轮补的断言是"面板**根本没被建出来** + 已经进入游戏 + 卡组自动带上了两组植物"）。
⚠ 接线时顺手抓到的第二个 bug：新加的 `on_layout_ready()` 钩子必须挡一道
`_phase == PHASE_DONE` —— 无头（以及"跳过选卡"那条路）会在 `start()` 里**当场**走完演出，
而钩子是 `Battle._ready()` 在那之后才调的，不挡就会**在游戏开始之后又生成一批名单僵尸**
（场上有两只没人管的僵尸，还会被小推车与波次统计到）。

### 4.95 ★ 第 58 轮：同一个视觉规则散在两份建行代码里 = "改一处"永远漏一处

第 57 轮给设置面板的**下拉框**补了贴右的 spacer，注释写的是"下拉框行补上 spacer"。
第 58 轮业主报"**视频设置里的窗口设置选项**的下拉菜单应当和其他下拉菜单一样保持右对齐"
—— 因为**"窗口分辨率"那一行是另写的一份建行代码**（`_add_resolution_row()`：
它的值是字符串 `"1280x720"` 而不是整数档位，不能直接用 `_add_choice_row()`），
第 57 轮根本没碰它。

> **教训**：写"某类控件要满足某条视觉规则"时，先确认**那类控件是不是只有一份建行代码**。
> 本工程里"下拉行"有两份（普通 / 字符串值），"开关行"与"按钮行"又各有自己的 spacer ——
> 它们**碰巧**长得一样，但没有任何东西保证它们继续一样。
> 更好的做法是抽一个 `_row_trailing_spacer(row)` 出来，让每种行都调它；
> 本轮只做了最小改动（两处共用同一个 spacer 的写法），**没有**抽函数，
> 属于"知道该怎么做、但这轮先不动"的取舍。

### 4.96 ★ 第 58 轮：解锁的缺省语义**反转**了，旧档案必须留在旧语义上

第 44~57 轮，"植物解锁"的缺省是 **"空名单 = 全部已解锁"**。那是个**历史包袱**：
当时游戏里**根本没有解锁入口**，缺省必须是"全都解锁"，否则所有玩家会突然少掉植物。

第 58 轮有了真正的解锁入口（关卡通关奖励），缺省必须改成 **"名单即一切"** ——
否则新存档会一上来就解锁全部 31 株植物，与业主要求的"只有豌豆射手"相反。

**怎么让两种语义共存**：加一个迁移开关 `unlock_rules_version`（`0` = 旧 / `1` = 新）。
旧存档读到缺省 `0`，继续走"空 = 全解锁"；新档案 `create()` 里显式置 `1` + 只放豌豆射手。

> ⚠ **本轮新加的三组名单（功能 / 僵尸 / 图鉴条目）故意不跟植物同口径**：
> 它们的缺省是"**什么都没有**"，**没有**"空 = 全部"这种特殊含义。
> 理由是那三组**只在新规则下存在**（旧档案里本来就不可能有"解锁了几个功能"这个概念），
> 跟着植物的旧包袱走只会让旧档案莫名其妙地"全部解锁"。
> 这个"故意不一致"写在 `core/unlocks.gd` 的文件头与 `core/player_profile.gd` 的字段说明里 ——
> **不一致必须写在注释里**，否则下一个会话一定会把它"统一"回去。

### 4.97 ★ 第 58 轮：`chilled` 与 `frozen` 是**两个独立状态**

写"进入 chilled **或** frozen 状态就熄灭火炭"时，我第一版只判了 `CHILLED`：

```gdscript
func _is_chilled() -> bool:
    return EntityCondition.has(conditions, EntityCondition.CHILLED)   # ❌ 漏了 FROZEN
```

自测立刻抓到：**被冻结的烧烤僵尸火炭不熄**。原因是 `core/entity_condition.gd` 里
`CHILLED` 与 `FROZEN` 是**两个各自独立的状态**（冻结**不会**自动带上寒冷；
`REMOVED_BY_DAMAGE_TYPES` 里火焰伤害同时解除这两个，但那是"解除"不是"连带获得"）。

> **教训**：`EntityCondition` 里的**每个状态都是独立的**，不要假设"A 会带上 B"。
> `move_speed_multiplier()` / `attack_interval_multiplier()` 这类**倍率函数**才会把
> 几个状态**合并**判断（那里写的是 `if has(FROZEN) or has(BUTTERED)`）——
> **要"任一即可"的判据就去问倍率函数，不要自己手写 `has()`**。

### 4.98 ★ 第 58 轮：`_update_coal_on_condition()` 放在 `grid_host == null` 早退**之前**

僵尸的 `advance(cs, grid_host)` 第一行原本是 `if cs <= 0 or not is_alive() or grid_host == null: return`。
我把火炭的状态检查加在它**之后**，于是自测（用 `advance(1, null)` 推进）永远熄不掉火炭。

> **教训**：`advance()` 里那些 `== null` 早退是为**"没有战场"**准备的，
> 而"这只实体自己的状态反应"（火炭熄灭、击退位移）**与战场无关**。
> 判断标准：**这条逻辑需不需要 `grid_host`？** 不需要就放在早退之前。

### 4.99 ★ 第 58 轮：白名单不该成为绕过规则的**后门**

第 44 轮的规则是"所有关卡都能用所有植物，**只要玩家已解锁**且不是融合植物且没被本关禁用"。
关卡里的 `available_plants` 白名单是"**再收窄一点**"，但它原来的实现**完全不过解锁这一关**：

```gdscript
if not available_plants.is_empty():
    return ContentRegistry.resolve_plants(available_plants, "available_plants")   # ❌ 没过滤
```

第 58 轮一启用解锁就暴露了：教程-3 的白名单里写着**寒冰射手**（业主说它要到 1-5 才解锁），
于是新玩家在教程-3 就能拿到寒冰射手。修法是**两条路径共用同一个过滤函数**。

> **教训**：白名单 / 黑名单 / 覆盖表这类"收窄型"配置，实现时**必须**在收窄之后
> **再过一遍全局规则**。收窄只该让规则更严，不该让它失效。
> 这条错误的形状是"配置越具体的地方越容易绕过规则"—— 越显眼的配置越要先怀疑。

### 4.100 ★ 第 58 轮：`Object.get()` 是**字典**方法，对 `PlayerProfile` 调用是运行时错误

`ui/level_select_panel.gd` 的货币小签一直这么写：

```gdscript
if bool(_profile.get("coins_unlocked")):      # ❌ _profile 是 Object，不是 Dictionary
```

GDScript 4 里对 `Object` 调 `.get()` 会**运行时错误**（不是静默返回 null），
所以这段代码以前**根本走不到** —— 它只是恰好被 `_profile == null` 挡住了。

> **教训**：`--verify` 抓不到这类问题（它检查的是数据，不是运行路径）。
> 写"读档案某个字段"时记住本工程的形状：**`PlayerProfile` 是对象，字段用点号**
> （`_profile.coins_unlocked`），**只有 `settings` 那一项是字典**
> （`_profile.settings["global_difficulty"]`）。
> 发现它的契机是：第 58 轮要"货币功能未解锁时不显示"，不得不去读那个字段。

### 4.101 ★★ 第 58 轮：`has_method()` 对 **`@export var` 属性**永远返回 false

业主第 58 轮要求"**教程-2 开始出旗帜僵尸**"。写解锁逻辑时我这样守卫：

```gdscript
if level.has_method("waves"):          # ❌ waves 是 @export var（属性），不是 func
    for wave in level.waves: ...
```

`has_method()` **只认 `func`**。`LevelData.waves` 是 `@export var Array[Resource]`，
于是这一整段被**静默跳过** —— 没有报错、没有警告，旗帜僵尸就是不解锁。
自测断言"教程-2 应解锁旗帜僵尸"失败才暴露出来。

> ⚠ **本工程里 `has_method()` 的正确用法**：它**只用于"不确定对方有没有这个函数"**的
> 鸭子类型场景（`core/fusion.gd` / `battle_scene.gd` 里那些"对方可能是替身"的调用）。
> **凡是本工程自己的数据类**（`LevelData` / `PlantData` / `ZombieData` …），
> 字段就**直接读**，不要 `has_method` 守卫 —— 字段不存在时 GDScript 会报明确的
> "Invalid access"，那比静默跳过好得多。
>
> 对照：本轮 `core/progression.gd` 里 `level.has_method("unlocked_zombies")` /
> `is_zombie_banned()` / `flag_default_extra_spawns()` 都是**方法**，那些 `has_method` 是对的；
> 唯一错的就是 `waves`。

### 4.102 ★★ 第 58 轮：`spawnable_zombies()` 是"**允许**谁出场"，不是"**会出**哪些"

业主第 58 轮："当玩家解锁一个新的关卡时，这个新关卡**会出的**所有种类的僵尸都会被解锁。"

第一版我用 `LevelData.spawnable_zombies()`（= 在册 ∧ 未被 `banned_zombies` 禁掉）。
它回答的是"这一关**允许**谁出场"—— 而**绝大多数关卡根本不写 `banned_zombies`**，
于是它返回**全部九种僵尸**：解锁教程-1 就会把读报僵尸、滑板小鬼、铁桶一次性全部点亮，
与业主要求完全不符。

正确判据是 **`unlocked_zombies()`**（由波次的解锁累积推导）—— 它回答的正是
"这一关**真的会出哪些**"，而且顺带正确处理"简单难度不解锁路障僵尸"那种按难度写法。

> ⚠ **旗帜僵尸是个例外**：它**不出现在 `unlocked_zombies()` 里**（波次从没 `unlock` 过它），
>   它是由**旗帜波的缺额外出怪**带出来的（`LevelData.flag_default_extra_spawns()`，
>   业主第 29 轮定的缺省规则）。因此判据是"**这一关有没有旗帜波**"。
> 这类"由**机制**而不是由**波次数据**带出来的出场"是最容易漏的一类 ——
> 写"这一关会出什么"时，除了 `unlock_zombies` 还要想一遍旗帜波。

### 4.103 ★ 第 58 轮：⚠⚠ **不要在业主真实的 `user://` 目录上做"清空重来"实验**

为了验证"全新存档的初始状态"，我 `rm` 掉了业主本机 `user://saves/` 下的**两个存档**
（`profile_*.json` + `index.json`）。备份命令我写了，但**路径写错了**
（存到了 `/tmp/*.json`，文件名不匹配），所以**恢复不了**。

**性质**：两个都是第 39~57 轮调试期间建的**测试存档**，不是正式存档；
业主下次启动会看到一个**全新的空存档**（只有豌豆射手 —— 恰好就是第 58 轮要的状态）。

> ⚠ **`PROJECT_RULES.md` 的"Verification and safety"已经写了"实验要在临时副本里做"**，
>   我这一轮把它理解成了"改代码要在副本里"，而不是"**动用户数据**也要在副本里"。
>
> **规矩**：要在真实存档目录上做任何删除 / 清空 / 覆盖之前，
> 1. 先 `cp -r` 到一个**路径确定存在**的目录；
> 2. **用 `ls` 确认备份真的在那里且文件数对得上**；
> 3. 再动手。
> 第 2 步是本轮漏掉的 —— `cp` 静默失败（文件名不匹配）而我没检查。

## 5. 当前实现状态

| 系统 | 状态 |
|---|---|
| 分辨率/缩放/庭院布局 | ✅ 含整数倍缩放（原 `F5` 切预设，第 63 轮该调试键已删除，改由设置界面承担）；僵尸与子弹都随布局重排 |
| 数据层（Resource + `.tres`） | ✅ 植物 / 僵尸 / 防具 / 子弹 / 关卡；**`--verify` 可自检** |
| 国际化 | ✅ `translations/strings.csv` → `.translation`；**代码里不得出现自然语言字面串**。**第 39 轮起真的可以切换语言**：`core/locales.gd`（清单 `["zh_CN","en_US"]`）+ `GameSettings.set_language()` / `toggle_language()`（唯一入口）；**两个界面入口** = 主菜单右上角的 `中/En` 按钮（在设置按钮左侧）+ 设置面板**视频选项**页的语言下拉（选项是语言自称）。⚠ 加语言有"第 4 步"（`project.godot` 登记），见 **4.22** 与设计文档 11.1.1 |
| **用户界面缩放（第 39 轮）** | ✅ 从"只缩放文字"扩成"**缩放所有屏幕 UI**"：唯一倍率 `ui/screen_ui_layer.gd::scale_of()` + `on_gui_scale_changed()` 广播；覆盖主菜单 / 设置面板 / 档案面板 / 三态界面 / **两列卡牌** / 阳光与叶绿素 HUD / 右上角三按钮 / 铲子 / 大字号演出 / 调试叠层，主题的圆角与内边距也跟着走。**不覆盖**画在世界坐标里的血条与伤害数字。⚠ **125%/150% 可用，175%/200% 会把面板与卡牌切出屏幕**（表见设计文档 11.10.3，取舍待业主裁 —— 14.4 第 39 项）。见 **4.24** |
| 植物（7 株）+ 行为分派 | ✅ 开关名 = `gameplay/plant_behaviors/<名字>.gd`；**现有 5 个开关**（第 34 轮加了 `fuse_on_plant`，第 49 轮加了 `counter_on_bite`）。**另有后期新增**：卷心菜投手（第 22 轮，投掷）、星星果 / 三线射手（第 27 轮，多方向与三行 + 边路补偿）、**南瓜头（第 28 轮，外壳植物）**、**樱桃炸弹（第 34 轮，第一株奇兵植物）**；**第 49 轮再实装两株：玉米投手（投掷 + 25% 改投黄油）/ 黄油毛茛（被啃反击）**（第 44 轮的 15 株 `[T]` 占位植物仍在位） |
| **植物类型（第 34 轮）** | ✅ 三种：普通 / 融合 / 奇兵（`core/plant_types.gd`）。**只有两件事由类型直接决定**：卡牌底色 + 进哪一个卡槽（融合植物哪一列都不进）。`card_plantable` 已删除；`cost` 改名 `sun_cost`；`cooldown_cs` 缺省值改成 0（既有七株已显式写上冷却）。见设计文档 **2.15** |
| **冷却常量名（第 35 轮）** | ✅ `cooldown_cs` 可以写**数字**（自定义节奏）或**常量名**（`&"none"` / `&"fast"` = 500 / `&"medium"` = 1000 / `&"slow"` = 2000 / `&"very_slow"` = 4000），真值表在 `core/cooldowns.gd`——**要整体调节奏只改那一处**。11 株既有植物已改成常量名（数值与第 34 轮逐字相同）。读取的唯一入口是 `PlantData.resolved_cooldown_cs()` |
| **字体样式系统（第 41 轮）** | ✅ **全部样式都声明在 `core/fonts.gd`**：`STYLES` / `FAMILIES`（`{样式: {语言: 家族链}}`，语言键 `"*"` = 所有语言共用）/ `DEFAULT_LOCALE = zh_CN`（业主指定的默认语言）/ `STYLE_HINT`。取字体走五步查找（精确语言 -> `"*"` -> 前缀语言 -> **默认语言那一份** -> 兜底）。**样式不规定字重与字号**：`Fonts.of_style(样式, 字重)`。三个样式 = `default`（没规定字体的文字都用它，靠 `ThemeDB` 的默认字体生效）、**`burbank_big`**（卡牌上的阳光 / 叶绿素数值，粗体）与 **`terror`**（恐怖风；两个"大字号演出"：开局 READY/SET/PLANT! 与大波僵尸来袭预警，见 `ui/big_text_banner.gd` 的 `FONT_STYLE`）。`--verify` 新增两条门禁（不许掉到最后兜底、`theme/default_font.tres` 必须等于 `default@zh_CN`）。见设计文档 **11.6.1 / 16.41 ①**、`STYLE_GUIDE.md` **2.1** |
| **文字打印的唯一实现（第 41 轮）** | ✅ `core/text_draw.gd`：`draw()` / `baseline_in_rect()` / `baseline_centered_on()` / `baseline_left_aligned()` / `baseline_right_aligned()` / `draw_block_centered()` / `wrap_lines()`，参数表在 `STYLE_GUIDE.md` **2.4**。**世界里与卡牌上的字已全部搬过去**；**行距**从"`get_height` + 1"（6 号字 = 10 像素）改成**按墨迹算**（= 7 像素，两行之间只空 2），旋钮是 `INK_RATIO` / `LINE_GAP`。⚠ 还剩 6 个引擎界面文件的 15 处单行绘制没搬（要实机逐屏验收，14.4 第 45 项）。**第 41 轮续 2**：新增 **`baseline_in_rect_ink()` / `draw_centered_in_ink()`**（按**字形轮廓**居中，而不是行盒）—— 卡牌圆里的阳光 / 叶绿素数字用它 + `snap = false`，修掉"数字看着偏低、不在圆心"（见 **4.34** 与设计文档 **16.42**） |
| **第 43 轮：五个新僵尸 + 滑板跳跃 + 报纸暴怒 + 防具新字段 + 伤害双层体系（2026-10-16）** | ✅ 新增僵尸：`bucketheadzombie/imp/skateboardimp/screendoorzombie/newspaperzombie`（共 5 个）及对应 4 种防具（`bucket/sportshelmet/screendoor/newspaper`）。**伤害体系**：`resistances/vulnerabilities` 安全更名为 `defenses/weaknesses`（减算），新增 `resistance_multipliers/vulnerability_multipliers`（乘算）两段公式。防具加**`independent` 三态**（auto/no/yes，缺省按是否防护全身取：全身→false、非全身→true）、**`magnetic`**（预留）；防具免疫改成**并集**（保留毒素+心灵默认免疫）。新增**滑板小鬼**：前方 8 像素内有植物 → 跳 36 像素（跳 100 厘秒、恢复 200 厘秒，跳跃期间无视平射子弹，拦空植物会拦下）；**报纸僵尸**：报纸被打爆 → 困惑 2 秒 → 暴怒（速度↑、啃食↑、间隔↓）。新增 `EntityCondition.FLOATING`（空壳）、`PlantData.air_block`（仅高坚果 true）；冰豌豆新增 `skip_if_armor_absorbed`，打在**独立防具**上且本体未受伤时**不给本体上寒冷**。`--verify` 全过（118 项），临时自测 88 项全过。 |
| **第 43 轮续：开场演出与选卡界面的一批修订（2026-10-16）** | ✅ **开场**：第一段停留 60→**150 厘秒**、台词改成 **burbank bold**；开场那批僵尸改成**真 `Zombie` 实体**（`Battle.spawn_lineup_zombie()`）、站位限制在**迷雾区那一条**里（不再往草坪上下借行）、**开场前就生成**、正式开始游戏时由 `Battle.dismiss_lineup_zombies()` **瞬间收掉**（`ZombieManager.remove_instantly()`）+ 迷雾出现（`Battle.set_fog_shown()`；⚠ **迷雾本体还没做**，见 14.4 第 51 项）；第三段的左移幅度改成**只回 24 像素**（`SELECT_PULLBACK_X`）。**选卡界面**：三段**从屏幕下方错峰滑入**（左→中→右，`SLIDE_STEP 0.28`/`SLIDE_SPAN 0.44`）；左侧那一列**跟着页签切换**（常规 5 槽 / 奇兵 3 槽共用同一位置）；左上角那块留白显示**本关开局时的阳光 / 叶绿素**；右侧僵尸区整块**距顶端留 10%**、悬停浮层改到那一只的**左方**、名字与简介间隔 2→7；**全屏遮罩不再在演出期间变暗**（`scrim_alpha()`）；**"预览战场"按钮补回来了**（在暂停按钮左边，由 `level_intro.gd` 画，收面板之后仍在，点击由 `Battle._input()` 转发）。**预览块 = 玩家最后一次操作涉及的植物**（`note_operation()`，成败无关）。⚠ 顺手接上了**第 42 轮那条"两组都装得下就跳过选卡"的规则**（原来 `needs_selection()` / `skip_lineup_and_start()` 是死代码，见 4.46）。⚠ 两个新钩子/常量要记住：`LevelIntro.on_layout_ready()`（见 4.43）与 `SeedSelectPanel.section_slide_offset()`。`--verify` **18 项**（新增"`available_plants` 不许出现融合植物"与"错峰滑入常量之和 = 1.0"两条）。详见设计文档 **11.13.8 / 16.47**。 |
| **会自己消失的提示（第 41 轮）** | ✅ `core/fading_message.gd`：保持 **2.5 秒** + 匀速淡出 **0.5 秒**（业主指定），走界面自己的真实时间；配色也集中在这里。已接三处：卡槽下方"为什么不能种"（**以前会一直挂着**）、叶绿素"没有叶绿素"、主菜单"尚未开放"。顺手修掉主菜单那条提示原来**按帧**减 1 的老毛病 |
| **爆炸范围的调试图形（第 41 轮）** | ✅ 记账在 `core/effects.gd::resolve_explosion()`（**唯一入口**；`take_recent_explosions()` 取出即清空），画在 `gameplay/battle_ui.gd`（世界坐标）：**0.3 填充 + 一圈 0.8 的描边**、停留 **50 厘秒**、颜色 = **这次爆炸的伤害类型亮色**（不造成伤害则用**无类型**的亮色），**跟随 `F1` 的调试视图**（**"完整"与"仅布局"两种模式都画**，只有"关闭"不画）。离屏渲染实测：圆心 alpha 0.298、直径 98 像素、矩形 65×33。见 `STYLE_GUIDE.md` **6.14** |
| **叶绿素（第 34 轮；第 50 轮扩到六株；第 56 轮扩到 11 株）** | ✅ 两个用途（种奇兵植物 / 喂植物）+ 叶绿素时间（无敌 + 无法被碾压 + **所在格的底色亮白**（第 56 轮从"本体变白"改成"格子变白"，本体与文字**保持原色**）+ **周期冻结且进度保留**）+ 玩家的"手"（卡 / 铲子 / 叶绿素共用一个状态）+ **十一个效果**：第 50 轮的六个（豌豆射手 1.5 秒 30 颗 ±2 像素 / 向日葵 75 厘秒第 40、60 厘秒各 1 阳光**不碰平时周期** / 坚果墙与高坚果 50 厘秒回满 + 护甲 1500、2500 且**不随叶绿素消失** / 土豆地雷 75 厘秒立即准备好 + 第 25 厘秒扔地雷土豆 + 落地 25 秒后生成新地雷 / 寒冰射手 200 厘秒第 25 厘秒"当格 + 前方 468 像素"并集行爆炸 + 第 50 厘秒起 30 颗冰豌豆）+ 第 56 轮的六个（竹筒炮手 100 厘秒第 75 厘秒高爆火箭弹速度 1.92 / 黄油毛茛 75 厘秒回满 + 第 50 厘秒偏心爆炸范围内全体糊黄油 / 双发射手 250 厘秒前 150 厘秒 20 颗豌豆 + 第 225 厘秒大豌豆 / 冰冻生菜 50 厘秒**时间结束那一刻**全屏爆炸 20 冷伤 + 4 秒冻结 + 8 秒寒冷 / 卷心菜与玉米投手 50 厘秒第 25 厘秒**向每一个敌人各投一颗**）。记账处是 `core/plant_food_bank.gd`；**第 50 轮把"不能重复喂"提前到候选集**（第二次喂一个都不扣）。**第 35 轮加了第二个入口：鼠标中键直接喂**（不经过手，也不改变手里的东西）。**第 56 轮**把"打一发"抽成 `single_shot_runner.gd`（齐射与三种单发共用）、把"直接糊脸"抽成 `Effects.resolve_direct_hit()`（被啃反击与叶绿素范围糊脸共用），并给 `--verify` 加了五种新效果的必填参数检查。**第 41 轮加了闸门**：数量 `<= 0` 时"手"**根本不能拿起它**（`Battle.toggle_plant_food()` 是唯一闸门），点它只提示"没有叶绿素"；而且数量回到 0 的那一刻**自动收起**手里正拿着的叶绿素（`plant_food_bank.changed`）。见 **6.2 / 6.3 / 6.2.6 / 6.2.7** |
| **每关使用次数（第 34 轮）** | ✅ 植物写基础值、关卡写三个修正变量（额外次数 / 倍率 / 取整模式，都能按难度分化），算式 `取整(基础×倍率)+额外次数`、唯一实现 `LevelData.resolved_plant_use_limit()`，**不受限制的植物不参与修正**。见 **2.16** |
| **玩家的"手"（第 34 轮）** | ✅ `gameplay/battle/hand.gd`：**手只有一个字段**，因此"同时只有一个东西被选中"在结构上不可能被违反；两列卡槽 / 铲子按钮 / 叶绿素 HUD 都只是视图（把点击交给手、收到 `changed` 后重画自己）。"暂停不取消选择"因此天然成立 |
| **同一格多株植物（分层）** | ✅ 第 28 轮实现：一格最多 4 株、每层一株（外壳 > 悬浮 > 主要 > 底座，见 `core/plant_layers.gd`）；血条按啃食顺序叠着显示、分层描边色。**第 30 轮补上显示层序**：先被啃的画在最上层、同层里后种的在上（`PlantLayers.display_rank()`，由 `GridManager.occupy()` 每次占位变化时重算 —— 修复"后种的压在先种的上面"）。**莲叶（底座层）仍未做**（水路没做） |
| **发射形式** | ✅ 由 `PlantData.projectile_attack` 声明（方向 / 目标行 / 逐方向侦测 / 每方向几颗与间隔 / 速度 / 子弹 / 边路补偿）；投掷的假想 z 轴与平射的二维弹道都已实现 |
| **数据可读性** | ✅ 第 28 轮起 `.tres` 里的枚举类字段写**字符串记号**（`&"straight"` / `&"shell"` / `&"rectangle"`…），旧序号仍然认；写错会被 `--verify` 抓住 |
| 僵尸 + 防具 + 状态（condition） | ✅ 含**防具溢出伤害**、**8 种状态**（`chilled` / `frozen` / `invulnerable` / `unshovelable` / `uncrushable` / `plant_food` / `floating` / **`buttered`（第 49 轮）**）、受击闪烁。状态规则的唯一实现在 `core/entity_condition.gd`（第 49 轮由 `core/entity_status.gd` 更名而来，见 **4.62**） |
| 子弹 | ✅ 伤害与命中效应定义在 `BulletData`；**只会朝右飞**（见第 8 节） |
| 爆炸/效应 | ✅ `core/effects.gd`：圆形/矩形 + 中心 + 同排筛选 + **两种命中判据**（缺省"碰撞箱重叠"；`contact_by_overlap: false` = "中心点落在范围内"，樱桃炸弹用它）。**第 41 轮起每次结算都会记下覆盖范围**，供世界坐标里的调试图形画半秒（见上面那一行与 `STYLE_GUIDE.md` 6.14） |
| 阳光 | ✅ "直接加阳光"（向日葵 15 秒周期 / 1 阳光 / 初始进度 0.5） |
| 显示 | ✅ 生命值文字、伤害数字、免疫提示、受击闪烁、卡牌冷却秒数、倒计时、按键清单 |
| 交互 | ✅ 点卡选中/toggle、右键取消、数字键选卡、点草坪种植、`-` 一键冷却、**鼠标中键直接喂叶绿素**（第 35 轮）。⚠ 右上角三个按钮 / 铲子按钮 / 叶绿素那一行**只认左键**（第 35 轮，见 4.19） |
| **波次系统（E1~E3，第 29 轮）** | ✅ 数据（`WaveData`）/ 出怪队列 / 推进判定 / 出怪生成 / 旗帜波预警 / 开场动画；**可按难度取值**（预算 / 解锁 / 叶绿素）；叶绿素计数与携带者闪光。见设计文档 **8.5~8.7**、**2.12 / 2.13**、**16.28 / 16.30** |
| **胜负判定 / 小推车 / 失败流程（E4）** | ✅ **小推车**（三态：待机绿 `#55ddaa` / 警戒橘黄 `#f0b818` / 启动红 `#f42004`；压死沿线僵尸；用掉不再恢复）；✅ **失败流程**（"僵尸吃掉了你的脑子！" + 重玩 / 退出；**失败不消耗资源**）；✅ **判负判据（第 32 轮改）**：**僵尸整个身体走过小推车区中线**才算入侵房屋，**与小推车在不在无关**；小推车区**可通行**（走进去什么都不会发生，最多让车启动）；判负时**记下是哪一只**（`Battle.house_intruder` + 它身上画一圈红框）。✅ **重玩本关**（第 32 轮修掉闪退：不再用 `reload_current_scene()`，见 **4.9**）。见设计文档 **第 6/7 节** 与 **16.31 / 16.32** |
| **暂停 / 变速 / 慢动作（E5）** | ✅ 右上角三个按钮 + `S` / `V` / `ESC`（或空格）；慢动作 0.1× 优先于加速 1.75×；见 **12.7** |
| **铲子（B5）** | ✅ **第 32 轮已实现**：右下角按钮 + `D`、与选卡互斥、右键 / 点不合法位置 / 再点按钮取消、点植物直接铲除（一格多株时铲掉**最先被吃掉的**）、**不花阳光 / 无冷却 / 不返还**、**被铲掉时亡语默认不生效**（`PlantData.deathrattle_on_removed`）。见设计文档 **6.1** 与 **16.32 ⑤** |
| **主菜单 / 存档 / 常规设置（F1 + F3）** | ✅ **第 33 轮做完**：主菜单（左上玩家+版本卡 / 左下商店图鉴等占位 / 右上**语言+设置+退出**（语言按钮第 39 轮加，在设置左侧；**退出第 40 轮起有二次确认**）/ 右下 生存·小游戏·挑战·**冒险最大**）；**玩家档案**（数量不设上限、一个档案下进度任意多、设置按档案存、改动立刻落盘、坏文件兜底，存 `user://saves/`）；**开始 / 继续冒险** + 通关记进度 + "下一关"；**常规设置面板**（音乐/音效音量 + 开关、**用户界面缩放**（第 40 轮起过大 / 过小会警告）、**游戏画面缩放**、**窗口分辨率（仅电脑，第 37 轮）**、**全屏模式（仅电脑，第 36 轮）**、**语言（第 39 轮）**、**倍速按钮的倍速（第 40 轮，固定刻度滑块）**、血量/伤害/冷却三个显示开关、难度、继续冒险进入选关；**恢复默认设置（第 40 轮，本页 / 全部 / 取消）**；**隐藏功能：长按标题 5 秒 -> 倒计时自动确认恢复显示设置（第 40 轮）**；暂停那一屏额外有重玩 / 退出关卡 / 回到游戏）；**Music/SFX 两条音频总线**已建好并接上。⚠ **第 37 轮**：缩放档位补齐（界面类加 50% / 175%、画面类加 1/2/6 倍）、两项改名、加窗口分辨率、加面板内"缩放过大/过小"提示框，并修掉 `base_canvas_for_zoom()` 的掉档 bug。⚠ **第 38 轮**：拆成四个分类页签。⚠ **第 39 轮**：面板改成 **288×178（黄金比例）**、加语言行、GUI 缩放缩放所有组件。⚠ **第 40 轮**：滑块轨道修好（见 4.26）、难度与缩放档位的多语言补齐、恢复默认与隐藏功能、退出二次确认、警告文本支持 `\n` 多行。⚠ **第 46 轮**：**「游戏选项」页两处都有**（暂停里也有），只把**难度**留在主菜单（暂停时那一行整行不建 = 隐藏且不可改，"恢复默认"也跳过它）。⚠ **第 55 轮**：**玩家档案面板的三个操作改成按钮 + 模态弹窗**（新建 / 重命名 / 删除，输入框搬进弹窗；起名弹窗带**骰子**随机名、重名弹建议名、最后一个档案删除键置灰；见 **11.15**）；**教程关询问可取消**（× / Esc）；**内测调试开关**（`core/beta_mode.gd`）；设置面板**两行条件可见**（「继续冒险时」未解锁时不显示、「跳过教程关」已解锁时不显示，且后者改成按钮 + 二次确认）。见设计文档 **10.3 / 11.8 / 11.10 / 11.11 / 11.8.2 / 11.15 / 16.33 / 16.36 / 16.37 / 16.38 / 16.39 / 16.40 / 16.51 / 16.60 / 16.61** |
| **关卡开始之前的流程（第 42 轮）** | ✅ **做完**：`core/map_types.gd`（地图类型 `lawn` = 5×9 + 开场台词键；`LevelData.map_type` 缺省 lawn，`lawn_rows`/`lawn_cols` 缺省值改成 **0 = 用地图类型**）、植物/僵尸的**简介**（`entity_data.gd` 的 `description_key` / `description` / `resolved_description()`）、`LevelData.zombie_lineup`（留空则按波次解锁推导）、**开场演出**`gameplay/battle/level_intro.gd`、**选卡界面**`ui/seed_select_panel.gd`、**玩法冻结的唯一闸门** `Battle._tick_cs()` 开头的 `prebattle_active()`。规则见设计文档 **11.12 / 11.13**，实现与实测见 **16.44** |
| **第 42 轮续的六项修订** | ✅ **做完**：① **开场运镜改成三段**（略微偏左停留 → 很右边展示僵尸并停留 → 略微左移 + 选卡界面滑入；300 厘秒，`camera_t` 0/1/2 各段缓动）② **选卡界面改成 PvZ2 的三段式**（左 15% = **可交互的真实卡槽**，点一下取消那一株、后面顺延 —— ⚠ **第 47 轮起左列换成真实战斗 UI**，见 11.13.10；中 65% = 上 10% 留空 / 10~40% 预览块（缺省**向日葵**）/ 40~100% 已解锁植物网格；右 20% = 本关会出的僵尸，**悬停或按住**看名字与简介）③ **奇兵页签**：没有解锁任何奇兵植物时隐藏，否则总是可查看可选取 ④ **跳过选卡的条件**改成"两组都 ≤ 对应卡槽数"⑤ **植物卡的悬停/按住简介面板一律禁用**（`SHOW_PLANT_INFO = false`，一行可恢复）⑥ **全程共用右上角那一个暂停按钮** + 暂停时选卡界面让位（修掉"暂停设置界面点不动"）。另有 `LevelData.banned_plants`（关卡禁用携带的植物：置灰 + 小锁 + 仍可交互 + 红字"当前关卡不能使用 %s"）。规则见 **11.13.1 / 11.13.1.1 / 11.13.4 / 11.13.7**，实现与实测见 **16.45** |
| **融合系统** | ✅ **第 45 轮已实装**（路线图 C 阶段）：`core/fusion.gd`（唯一查找层）+ `data/fusion_recipes/*.tres`（三条：豌豆+冰冻生菜=寒冰射手 / 豌豆+豌豆=双发射手 / 坚果墙+坚果墙=高坚果）+ `Planting` 三处落点 + `Plant.leave_scene_as_fusion_material()`（B **不算死亡**、不结算亡语）。融合植物仍然**不能被携带**（两列卡槽都不进），但现在可以真的种出来了。规则见设计文档 **5.1~5.4**；⚠ **"同一对原料多产物 + 图鉴启用哪一种"仍未做**（业主："先不做、尽量别设计这种东西"） |
| **选关界面（第 54 轮）** | ✅ **做完**：准入 = 设置「继续冒险时 -> 进入选关界面」开着 **且** `PlayerProfile.formal_adventure_unlocked`（通关教程关最后一把 / 跳过教程）；界面 = 顶栏（返回 / 标题 / 货币小签 / 图鉴 / 商店 / 设置）+ 场景页签 + 场景箭头 + 关卡节点（已通关 / 当前 / 未解锁）；同轮实装**教程关询问界面**（第一次进冒险时问「玩教程关 / 跳过教程」）与 3+2 个占位关卡；关卡 id 命名规范见设计文档 **2.17**，规则见 **11.14** |
| **图鉴（第 53 轮）** | ✅ **做完**：三层视图（总览 2×2 大卡 -> 分类列表（**横向等宽弹性**小类标签 + 6×2 卡片网格 + 分页）-> 详情页）；四大类 = **植物**（常规 / 融合 / 奇兵，复用 `ContentRegistry`，顺序走 `data/content_order.tres`）/ **僵尸**（常规 / BOSS = `ZombieData.is_boss`，BOSS 目前为空）/ **场景**（环境 2 + 机制 4）/ **增益**（4 条，一个列表）；详情页右栏四页签 **简介 / 详细 / 融合 / 故事**（场景 3 个、增益 2 个；「详细」的数值表由 `core/almanac.gd` 从数据字段生成，「融合」只列启用中的配方）；左栏立绘有 idle 呼吸动画（只重画子控件 `_portrait_layer`）。**左右两条橙色翻页箭头只切换"当前标签页里的上一条 / 下一条"**（业主专门强调，不是切页签）。增益可在列表行内 / 详情页左栏**启用 / 禁用**，状态写进 `PlayerProfile.perk_states`（**与数据缺省值相同时删掉覆盖项**；`unlocked_perks` 空 = 全部解锁）——⚠ **增益只是占位数据、尚未接入任何玩法**。入口：主菜单左下角绿色「图鉴」按钮；`-- --almanac` 启动即打开；选卡界面的「查看图鉴」改成**覆盖式图鉴**（`z_index = 30`、打开期间 `set_paused(true)` 冻住时间轴、关闭恢复，选卡状态原样保留）。数据：新 `core/data/almanac_entry.gd` + `core/almanac_registry.gd`（`data/almanac/` **目录即登记处**）+ `core/almanac.gd`（唯一读取模型）+ `ui/almanac_panel.gd`；植物僵尸新增 `story` / `story_key` / `resolved_story()`。`-- --verify` 新增 `_check_almanac()`（**22 项全过**）。规则见设计文档 **16.58**，加条目见 **ADDING_CONTENT.md 9.10** |
| **预制爆炸范围 / 子弹占位形状 / 击退（第 47 轮）** | ✅ **做完**：`data/explosions/` 六份范围（土豆地雷 / 樱桃炸弹 / 末日菇 / 行 / 列 / 全屏）+ `core/explosion_ranges.gd` + `Effects.resolved_range()`（预制范围 + 显式字段逐项覆盖）；土豆地雷 / 冰冻生菜 / 樱桃炸弹 / 竹笋火箭弹的爆炸全部改用它。`BulletData.shape` = `rect/circle/star/bamboo`（星星自转、竹笋朝速度方向）+ 竹筒炮手的 `bamboo_rocket.tres`（100 穿刺 + 50 爆炸 + 40ms/8px 击退）。`core/knockback.gd` 击退账本（可叠加、冻结也推）。规则见设计文档 **2.18 / 2.5.2 / 3.13 / 3.14**，实现与实测见 **16.52** |
| **选卡左列直接复用战斗 UI（第 47 轮）** | ✅ **做完**：左侧 15% 不再由选卡界面自绘，而是 `Battle.sun_hud` / `seed_pack` / `special_pack` / `plant_food_hud` **同一批节点**（面板 `z_index = -1`、点击走 `Battle._input` 转发）；页签切换 = **旧列逐卡错峰滑出 -> 新列逐卡错峰滑入**；预览战场 / 开始游戏时左列不滑走；从奇兵页开始时在 1.5 秒过渡里自动换回常规页，开局那一刻四件 UI 精确回到正式坐标。规则见设计文档 **11.13.10**，实测见 **16.52 ⑤** |
| **选卡左列的空卡槽 / 局前一律可用 / 描边变细（第 51 轮）** | ✅ **做完**：① **空卡槽**由真卡槽自己画（`SeedPack.slot_count()` = 局前 `maxi(card_count(), slots)` / 战斗 `card_count()`），常规 5 / 奇兵 3 由 `LevelIntro._push_lineup_to_packs()` 从 `_slots` 传入 `set_prebattle_lineup(plants, slot_limit)`；空槽不进命中判定、不占冷却 / 次数账户，开局 `clear_prebattle()` 后自然消失（没有第二处"收空槽"的代码）。② **局前一律可用**：`cost_text_color()`（阳光数字恒黑）/ `card_available()`（恒 true），冷却轮辐 / `×N` / 不可种植遮罩都不画。③ **描边**：`BORDER` 2.0 -> **1.5**、`CIRCLE_BORDER = 0.8`、选中态拆出 `SELECTED_BORDER = 2.0`（不变）；中间网格 `SeedSelectPanel.CARD_BORDER / CIRCLE_BORDER = 0.8`。④ `_carried_explicit`：空名单也是权威值，修掉"没带奇兵却凭空出现奇兵卡"。规则见设计文档 **11.9.1**，实测见 **16.56** |
| **五个大字号演出横幅** | ✅ **第 41 轮（续 3）起各横幅各自独立**，**第 48 轮扩到五个**（READY / SET / PLANT! / 大波预警 `huge_wave` / **最后一波 `final_wave`**；旧代号 `WAVE` 已安全改名 `HUGE_WAVE`）：外观全在 `ui/big_text_banner.gd` 的 **`SPECS` 表**（一条横幅一行，字段 = 字号 / 描边 / 颜色 / 字重 / 字体样式 / 位置 …），互不影响；位置也进表（`offset_ratio` 可见区域比例 + `offset_px` 设计像素）。开场 READY/SET/PLANT 仍是**硬切**，第 48 轮起**逐词时长**（`WORD_SHOW_CS=[45,45,70]` / `WORD_HIDE_CS=[20,20,0]`，`TOTAL_CS` 已删、总时长 `total_cs()`=200 自动推导）；两个横幅共用 `ui/wave_banner.gd`（巨型波 500 厘秒 / 最后一波 300 厘秒，`motion_at()` + `hold_cs()`），最后一波由 `wave_director.gd` 的 `final_wave` 信号在**最后一波第一个僵尸生成时**触发（`battle.gd::_on_final_wave()`）。**第 52 轮**：最后一波横幅会**等巨型波横幅完全退场**才进场（`wave_banner.finished` + `_final_wave_pending`）—— 因为波次倒计时按被倍率缩放的厘秒走、横幅动画按真实物理帧走，加速时两者会重叠（见 4.77 / 16.57 ②）。定位算式是纯静态 `BigTextBanner.layout_for()`。可调项速查表见 `docs/STYLE_GUIDE.md` **6.1 / 6.2 / 6.3**，设计记录见 16.43 |
| **第 58 轮：解锁体系 / 关卡奖励 / 教程关改造 / 烧烤僵尸（2026-10-21）** | ✅ **做完**：① **功能解锁清单 `core/unlocks.gd`（新文件）** = 七个记号（`shovel` / `mower` / `plant_food` / `special_plants` / `currency` / `almanac` / `fusion`），**唯一出处**；档案侧三组新名单（`unlocked_features` / `unlocked_zombies` / `unlocked_almanac_entries`），**缺省 = 什么都没有**（与植物的缺省相反，见 **4.96**）。② **新存档只有豌豆射手**（`unlock_rules_version = 1`）；旧档案保持 `0` = "空名单 = 全部已解锁"，因此**升级不会让玩家突然少掉植物**。③ **关卡文件自己定义通关奖励**（`core/data/level_reward.gd` 新数据类 + `LevelData` 四个新字段，推荐写 `first_clear_reward_ids` 这样的 **id 字符串**）；业主给的首通奖励表已逐条写进 11 个 `.tres`。④ **图鉴四类都按解锁置灰**（`core/almanac.gd::entry_locked()` / `tab_locked()` / `entry_display_name()` / `entry_preview_allowed()`）；僵尸与场地**不显示名字也不画预览**，整页没解锁的标签页也置灰不可点（判据在 `_hit_test()` 的 `enabled` 上，只有一处）。⑤ **教程关只启用中间几行草坪**（`LevelData.centered_lawn_rows`，新字段）+ **本关不发叶绿素**（`LevelData.suppress_plant_food`，新字段）。⑥ **关卡表 5 关 -> 11 关**（3 教程 + `1_1`~`1_8`）。⑦ **新僵尸 烧烤僵尸 Barbecuing Zombie**（火炭状态机，见 **4.97**）。⑧ 存档 `settings` **只保留难度**，存量数据已在读档时丢弃（`PlayerProfile.only_difficulty_settings()`）。⑨ 设置面板"窗口分辨率"下拉补上贴右 spacer（第 57 轮漏了，见 **4.95**）。**验证**：`-- --verify` **45 项通过 / 0 警告**；临时自测 80+ 项与烧烤僵尸专项 23 项**全过**。规则见设计文档 **16.63** |
| **新增内容的手册（第 35 轮）** | ✅ `docs/ADDING_CONTENT.md`：怎么加植物 / 僵尸 / 关卡（含波次与关卡表注册）、字段总表（由 `tools/update_doc_fields.gd` **自动生成**）、`.tres` 的三条铁律、自检能抓什么 |
| **第 49 轮：状态更名 condition / buttered / 玉米投手 / 黄油毛茛 / 启动参数手册（2026-10-19）** | ✅ **做完**：① **实体"状态"的英文统一更名为 condition**：`core/entity_status.gd` -> `core/entity_condition.gd`、`EntityStatus` -> `EntityCondition`、`Plant/Zombie.status` -> `.conditions`、`apply_status(es)` -> `apply_condition(s)`、`has_status` -> `has_condition`、`_refresh_status_visual` -> `_refresh_condition_visual`、`on_hit_statuses` -> `on_hit_conditions`、`status_effects()` -> `condition_effects()`、数据键 `statuses` -> `conditions`、效应类型 `status` -> `condition`；`--verify` 新增"旧名字 `statuses` / `status` -> **明确报错**"的负向拦截（防静默失效）。② 新状态 **`buttered`（黄油糊脸）**：与冻结**完全一样**（不能行动、移动 ×0、生产进度 ×0、攻击间隔 ×∞、周期进度保留），唯一区别是**火焰伤害不解除**；外观 = 占位图形上缘一块 `#f8e8aa` 的黄油（植物居中、僵尸朝向前方）。③ **玉米投手**（`kernelpult`）：与卷心菜投手行为完全一样（投掷 / 300 厘秒 / 只打自己这一行 / 预判），阳光消耗 3、每次发射 **25%** 改投黄油（随机规则唯一实现 `PlantData.bullet_for_shot(roll)`，平射与投掷共用）。④ **黄油毛茛**（`buttercup`）：被僵尸啃食**且这一口没啃死** -> **立即瞬间反击**糊黄油（不生成飞行子弹；伤害来源 `Damage.SOURCE_DIRECT`，只有防护全身的防具参与承伤，非全身防具不挡也不陪本体掉血），冷却 **150 厘秒**、不主动攻击（`gameplay/plant_behaviors/counter_on_bite.gd` + `Zombie._eat()` -> `Plant.take_eaten(self)` -> 行为模块可选 `on_eaten(source)`）。⑤ 新子弹 `data/bullets/kernel.tres`（20 钝击 / 5×5）与 `butter.tres`（50 钝击 + 6 秒 `buttered` / 8×10）；两株新植物已登记进 `data/content_order.tres`。⑥ 新文档 **`docs/LAUNCH_ARGUMENTS.md`（35 项启动参数）**；根目录 5 个 `probe*` 文件夹搬进 `probes/`（`.import` 缓存删除后由 `--import` 重建）。⑦ 滑板小鬼**检查结论**：冻结 / buttered 期间不能起跳、跳到一半被冻住则**暂停在原位**（唯一闸门 `EntityCondition.can_act()`），**本轮没改滑板代码、只加回归断言**。**验证**：`-- --verify` **21 项通过**；临时自测 `verify_round49.gd` **144 项断言全过、0 失败** + 真实 Battle 集成自测 `verify_round49_battle.gd` **16 项断言全过**（真实种植玉米投手 / 投掷子弹真的在 kernel 与 butter 间切换 / 黄油命中给 buttered / 黄油毛茛被真实啃食后反击并使僵尸停步），两份临时脚本收尾删除；离屏渲染探针确认植物黄油 bbox 居中、僵尸黄油在朝向左半侧，玉米粒与黄油色块像素数正常；**最终门禁已复跑**：`--check-only` 96 个脚本 0 问题、`check_tres_quotes.ps1` 66 份 0 问题、搬进 `probes/` 的 `probe_damage/verify_damage_numbers.gd` 在新路径下 19 项断言全过。见设计文档 **16.54**，教训 **4.62 ~ 4.67** |

**调试按键**（屏幕右下角有清单，`ui/debug_overlay.gd::_key_legend()` 集中维护；
⚠ **第 63 轮调整过**，见下方"第 63 轮"说明）：
`ESC`/空格 暂停、`F1` 调试视图（**第 41 轮起还包括"爆炸覆盖范围"的半透明圆 / 方，见 16.41 ⑥**）、`S` 慢动作、`V` 加速、`D` 铲子、`F` 叶绿素、`F2` 阳光数值、
`F3` 波次推进倒计时读数显隐、`]` 倒计时压到 1 厘秒、
`-`/`=`/`Backspace` 僵尸调试、`F9` 占位样例、`J`/`K`/`L` 放大倍数、`C` 一键冷却、
`1`~`9` 快速选卡、`Z`/`X` 阳光调试、鼠标左键（种植/使用工具）、鼠标右键（取消选中）、
**鼠标中键（直接喂叶绿素，第 35 轮）**。
> ⚠ **第 63 轮的按键改动**（业主指定）：**删除** `F5`（分辨率预设，改由设置界面的
> 「游戏画面缩放」承担）、`F10`、`F11`，以及当时作为显示开关的 `F9`；
> **迁移** `-`（一键冷却）→ `C`、`F3`（占位样例）→ `F9`、`F6`（每行一只普通僵尸，**且不再清场**）→ `-`、`F7`（普通 + 路障一对）→ `=`；
> **新增** `Backspace`（直接杀死场上所有僵尸，走 `Zombie.kill()` 以保证波次名单不留脏引用）。
> 三个显示开关（生命值 / 伤害数字 / 卡牌冷却）**仍在设置界面里**，玩家不会因此失去该功能。
命令行（游戏参数写在 `--` 之后；**完整参数表见 `docs/LAUNCH_ARGUMENTS.md`（第 49 轮新建，35 项）**，
含优先级 / 互斥关系与速查表）：`-- --verify`（数据自检）、**`-- --almanac`**（启动即打开图鉴，验收 / 截图用；与 `--verify` 同时写时 `--verify` 先赢）、**`-- --wave-demo`**（加速波次）、**`-- --flag-demo`**（加速到旗帜波预警）、**`-- --quit-after-cs <厘秒>`**（跑够物理步就退出）、**`-- --wait-intro`**（无头下保留开场演出）、**`-- --wait-ready`**（无头下保留 READY/SET/PLANT! 动画）、**`--write-movie` + `--fixed-fps 100`**（逐帧存 PNG，验演出动画用，见 16.30 ⑥）、`-- --spawn-zombies`、**`-- --spawn-zombie=ID`**（每行放一只指定种类的僵尸，ID = `data/zombies/` 文件名）、**`-- --spawn-samples`**（草坪上摆 11 个占位图形样例，等价于 `F3`）、`-- --attack-demo`、
`-- --stage-demo`（含路障僵尸）、**`-- --stage-demo-slow`**（配合 `--stage-demo`：保留土豆地雷 15 秒准备）、`-- --lob-demo`、`-- --bite-demo`、
**`-- --demo-plant`**（把左列每张卡各往第 0 行种一株）、
`-- --new-plants-demo`（第 27 轮：三线射手摆在第 0 行演示边路补偿 + 星星果演示五颗星）、
`-- --pumpkin-demo`（第 28 轮：**同一格里**的豌豆射手 + 南瓜头，演示分层种植规则、
两行血条与"僵尸先啃外壳"；**第 30 轮起摆两格** —— (2,2) 正序、(4,2) **反序**（先南瓜头、
后豌豆射手），两格的 `z_index` 读数会打出来对照）、
**`-- --round43-demo`**（第 43 轮五个新僵尸的验收场景）、**`-- --difficulty <easy|normal|hard>`**（临时改本局难度、不写回存档）、`-- --demo-report`。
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
- **演出类改动用 `--write-movie` 逐帧验**（第 29 轮新增，见设计文档 16.30 ⑥）：
  `--write-movie <路径>.png --fixed-fps 100` 会把每一帧存成 PNG，配
  `-- --quit-after-cs <厘秒>` 让游戏自己退出；于是"第几厘秒显示什么"可以**数**出来。
  ⚠ 但**不要用"按颜色数像素"去量文字的位置** —— 抗锯齿会让边缘像素的颜色连续变化，
  量出来的边界会随阈值漂移（第 29 轮为此白跑了几次）。要验运动就把算式抽成纯函数再断言。

## 7. 早期几轮做完的事（**历史**；最新状态看第 8 节与设计文档 16.27）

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

> **最近一轮是第 70 轮（2026-11-06）**（设计文档 **16.73**；交付状态见**第 29 节**）。
> 第 70 轮做了五件事：① 图鉴一词的英文统一为 **almanac**；② 翻页签溢出到相邻条目时
> 落在**端点页签**；③ 图鉴「简介」页新增**「特性」**项目（植物 / 僵尸 / 场景都有，
> 0..N 条，只影响显示）；④ **简化 `.tres` 里写假属性的语法**（一个字典 `almanac_brief`
> + 一个数组 `almanac_features`，**不需要 `ext_resource` / `sub_resource`**）；
> ⑤ 给**全部 16 株已实装植物**写出简介内容与特性（业主给了 4 个范例）。
> ⚠ 附带修了一个**老问题**：翻译文件里 **43 行英文译文被逗号截断**
> （Godot 的 CSV 导入器按逗号硬切，只有加引号的字段才整体读入 —— 见 **16.73 ⑧③**）。
> ⚠ 下面这段是**第 64 轮**的原始记录（拖曳操作那一轮），**保留作参考**。业主要求给关卡内的
> **拖曳操作** + 一个**「允许拖曳操作」设置** + **手上东西的指针预览**：
> ① ★★ **拖曳操作**（植物卡 / 铲子 / 叶绿素 全支持，**常规卡与奇兵卡都包括**）：
>    新文件 `gameplay/battle/drag_controller.gd` 是一个**与"手"完全解耦**的状态机
>    —— 它只回答"这次是不是在拖、拖的是哪个来源"，**一行手的状态都不写**；
>    `gameplay/battle/hand.gd`（第 34 轮那份"拿起到手上"的逻辑）**本轮一字未改**，
>    业主那句"不要和这个逻辑产生冲突也不要删掉/拆毁"在结构上就得到了保证；
> ② ★★ **移动阈值做手势分离**（业主澄清时亲自选的）：`THRESHOLD_DESIGN_PX = 6.0`
>    （随 GUI 缩放走）—— 位移 <= 阈值 = **纯点选**（走 `ui/seed_pack.gd` 既有
>    `_gui_input()`，逐像素不变）；位移 > 阈值 = 拖曳接管；
> ③ ★★ **按下即"拿起"、松手才分派**：`_drag_begin()` 命中来源后若手上还没拿着它，
>    就立刻走**与点击完全同一个入口**（`SeedPack.press_card()` / `Hand.toggle_shovel()` /
>    `Hand.toggle_plant_food()`）拿起来 —— 可用性校验、"再点一次 = 取消"、不可用提示
>    因此与点选**一模一样**；手上**已经**拿着该来源时按下它不立刻 toggle
>    （**推迟到松手**），否则"点选拿起后再按住拖"会先把它取消；
> ④ ★★ **失败一律放回 + 提示与点选完全一致**（业主裁定）：拖曳落点分派后
>    **无条件 `_clear_hand()`** —— 这是拖曳与点选**唯一**的行为差异（点选仍保留
>    第 23 轮"种失败保持选中"）；拖到草坪外 / 屏幕外**不提示**但同样放回；
> ⑤ ★★ **设置项「允许拖曳操作」**（业主指定：辅助功能页 + **下拉菜单框** + **缺省开**）：
>    `core/game_settings.gd::allow_drag_operations`（五处接线，走设备设置落盘）+
>    `ui/settings_panel.gd` 辅助功能页 `OptionButton`（`FIELD_ALLOW_DRAG` / `DRAG_OPTIONS`）；
>    关闭后**只能使用点选操作**；
> ⑥ ★★ **指针预览**（业主给了完整规格）：新文件 `ui/hand_preview.gd`（`MOUSE_FILTER_IGNORE`，
>    `z_index = 40`，建在 `game_flow_ui` 之前）—— 点选与拖曳**都**跟随鼠标/手指；
>    手上没东西即消失；**触屏设备上点选时仅在手指接触屏幕期间显示**
>    （`InputEventScreenTouch` 松开即 `present = false`）；它**只读** `Hand`。
> ⑦ ★★ **追加需求：「快捷键」三态下拉**（业主要求：*"增加一个下拉菜单框选项：快捷键。
>    它用来控制关卡内显示在屏幕上的快捷键是否隐藏、是否禁用。它给出一个下拉菜单框：
>    显示且启用（默认）；隐藏但启用；隐藏且禁用。"*）：
>    `core/game_settings.gd::key_hints_mode`（**int 0/1/2**）；**显示**与**生效是两个
>    独立维度（`core/key_hints.gd::visible()` / `shortcuts_enabled()`），
>    "隐藏但启用"这一档就是"提示不画、键照常能用"；生效维度拦下**六个**响应点
>    （数字键 / 字母键 / `D` / `F` / `S` / `V`），**暂停（`ESC`/空格）不受影响**。
>    ⚠ 它**取代**了第 59 轮那个布尔开关「显示按键提示」（旧开关管不了"禁用"），
>    旧字段仍在存档里只为**老存档迁移**（`false` -> "隐藏但启用"）。
> ⑧ ★★ **业主要求把当轮全部重跑一遍 + 追加四件新事 + 修两条真 bug**（见 **16.67 ⑬**）：
>    **(a) 快捷键隐藏/禁用在四个按钮上不生效** —— 根因是 `KeyHints.visible()`
>    虽每帧现读却**没人重画**（`CanvasItem` 不重画画面就不更新），
>    而 `_on_settings_changed()` 里**没有** `FIELD_KEY_HINTS_MODE` 分支；
>    修法 = `Battle._refresh_key_hints()` 点名重画那五处 + 补分支。
>    **(b) 同页下拉框参差不齐**（实测 `custom_minimum_size` 全 122、实际
>    `size.x` 122/122/122/126/132）—— `custom_minimum_size` 只是**下限**；
>    修法 = `_option_engine_width()` **实测**引擎最小尺寸，且**必须**在 `_layout()` 里再算一次。
>    **(c) 指针预览改画植物占位图形**（复用 `gameplay/placeholder_visual.gd` 真节点）。
>    **(d) 辅助功能页提示字样按业主要求"注释掉不删除"**。
>    **(e) 选卡界面完全不能使用叶绿素**（闸门提到三按钮最前 + `toggle_plant_food()` 唯一闸门）。
>    **(f) 关卡正式开始前一律不显示快捷键**（`KeyHints.bind_battle()` 问
>    `Battle.prebattle_active()`；只管显示不管生效）。
> ⚠ **验证状态**：⚠ 上一轮我误报"本机没有 Godot"（找错地方了）—— Godot 4.7 实际在
>   **`E://Godot//`**（`Godot_v4.7-stable_win64_console.exe`），**本轮全部结论都出自真实运行**：
>   **全工程 128 个脚本 `--check-only` 0 问题**、`-- --verify` **59 项通过**、
>   无头冒烟退出码 0、引号门禁 0 问题、**两个临时实机探针 59 + 46 项断言 / 0 失败**。
> 接手时先读 **16.67 / `gameplay/battle/drag_controller.gd` / `ui/hand_preview.gd` /
> `gameplay/battle/battle.gd` 的第 64 轮专区 / `ui/seed_pack.gd` 的两个新公开入口 /
> `core/key_hints.gd` 的 `visible()` / `shortcuts_enabled()`**。
>
> **第 64 轮之后最该做的三件事**（按重要性）：
> 0. **实机验收第二批那六条**（探针已覆盖逻辑，但**观感与手感只能人判**）：
>    ① 设置改「快捷键」后回关卡，**四个按钮的提示要立刻消失**（不是要等某个事件）；
>    ② 英文（或任何语言）下打开设置 → 视频页**五个下拉框一样宽**；
>    ③ 辅助功能页下方**不再有那段提示字样**；
>    ④ 拿起一张植物卡 → 预览是**植物的方块图形**（带名字），不是卡牌外观；
>    ⑤ 选卡界面点那枚**叶绿素图标毫无反应**（按 `F`、拖它也一样），正式开打后恢复；
>    ⑥ 开场演出与选卡界面期间**看不到任何快捷键提示**，READY SET PLANT 之后才出现。
> 1. **实机验收拖曳**（判手感；探针已覆盖逻辑，但**手感只能人判**）：
>    进 1-1 —— 按住任意植物卡拖到草坪空格子松手应直接种下；
>    拖到**已有植物**的格子应给出与点选**相同**的提示、且**手被放回**（卡不再高亮）；
>    拖到草坪外松手应**不提示**、手被放回；拖铲子到有植物的格子应铲掉；
>    拖叶绿素到有植物的格子应喂食。
> 2. **验收设置与预览**：设置 -> 辅助功能 -> 「允许拖曳操作」设为**关**后，
>    按住卡片拖动应**完全无反应**（只能点选）；设回**开**后恢复拖曳。
>    点选拿起卡片后鼠标上应出现该卡的预览，手上清空后预览消失。
> 3. **验收「快捷键」三态**（新增）：设置 -> 辅助功能 -> 「快捷键」——
>    选**"显示且启用"**：卡上照旧有 `1 2 3` / `Q W E R` 提示，按数字键能选卡；
>    选**"隐藏但启用"**：提示**不见了**，但按数字键**仍然能选卡**；
>    选**"隐藏且禁用"**：提示不见，且按数字键 / `Q W E R` / `D` / `F` / `S` / `V`
>    **全部没反应**（但 `ESC` 暂停**照常**）。
>
> **第 62 轮（2026-10-22）**（设计文档 **16.66**）。业主**实机打完 1-1** 后提了
> **五项 UI 修订 + 一项时间基准修正**，全部落地，离屏截图探针 **27/18/28 三批断言全过**
> （证据图 `probes/round62_*.png` 三张，逐张目检通过）：
> ① **波次进度条不填充（没有绿色）根因找到并修复**：填充原先挂在 `wave_cleared` 上，
>    而该信号**几乎不触发**（僵尸被豌豆射死不发它）——改由 `wave_started` 驱动，
>    清一波立刻长一格；
> ② **旗帜恒朝上朝右 + 旗+杆整组向上平移**：`_draw_flag` 的 rise 插值改为**纯平移**
>    （旗面与杆的相对位置锁死），升到位后整组**浮出条顶约 2 像素**；
> ③ **旗帜波刻痕改为不透明淡黄 `#ffeb8c`**（`COLOR_TICK_FLAG`，与红旗同 x，旗升起后才露出；
>    原先 33% 白刻痕混在红旗根部看不清）；
> ④ **提示框上下内边距分离可调**：`ui/level_tip.gd` 的 `PAD_Y` 拆成 `PAD_TOP` / `PAD_BOTTOM`
>    （各 4.0，按实测顶距排、**不做居中对称**）；
> ⑤ **选关界面记忆上次退出的场景**：`core/player_profile.gd` 新增 `last_level_select_scene`
>    （带闸门，只记"真正进过的"），`ui/level_select_panel.gd` 三态回落：
>    本次会话 > 档案记忆 > 默认；
> ⑥ **升旗动画从真实时间改为游戏时间**：改挂 `Battle._tick_cs()`（100 厘秒 = 10 个物理步），
>    十倍速下与游戏内其它动画同步（`create_timer` 那套同时退役）。
> ⚠ **本轮最重要新教训**：`--script` 模式下 `SceneTree` 自定义主循环
> **从不驱动 `create_timer`**（`await create_timer(0.5)` **0ms 触发**，最小复现见 4.111）——
> 探针里等时间一律改用 `physics_frame` 计数。
> 接手时先读 **16.66 / `ui/wave_progress_bar.gd` / `ui/level_tip.gd` /
> `core/player_profile.gd` / `gameplay/battle/battle.gd` 的 `_tick_cs()` 接线**。
>
> **第 62 轮之后最该做的三件事**（按重要性）：
> 1. **实机验收这五项修订**（判观感）：进 **1-1** —— 第一波开始后进度条应从右往左
>    变绿（每清一波长一格，第 6 波满格）；第 6 波僵尸真正出现时红旗**朝上朝右**、
>    升到位后**浮出条顶约 2 像素**、条顶边框上方能看到**淡黄刻痕**；不能种 / 不能选 /
>    没有叶绿素时底部黑条的奶白字上下边距应大致相等（各 4px）；
>    从任意关卡退出后再进选关界面，应停留在**上次退出的那个场景**。
> 2. **实机验收泥土行**（第 61 轮遗留，判观感）：进**教程-1** —— 只有中间一行是
>    草皮绿，其余四行应是泥土棕（`#80684b`）且格线与泥土色接近（隐约可见，
>    不再有深绿格线）；1-1 五行全绿（第 62 轮已离屏复验逐像素一致）；
>    教程-2/3 应是中间三行绿、上下两行泥土棕。
> 3. **给增益设计并接入玩法**（14.4 第 72 项，老话题）：4 条增益仍是占位数据。
>
> 其余老话题（~~选关界面~~ **第 54 轮已完成**、~~档案面板弹窗~~ **第 55 轮已完成**、
> ~~图鉴滚动~~ **第 57 轮已完成**、~~按键提示~~ **第 59 轮已完成**、
> ~~关卡内提示~~ / ~~关卡名称与难度~~ / ~~波次进度条~~ **第 60 轮已完成**、
> ~~裸泥土地行的可视化~~ **第 61 轮已完成**、
> ~~进度条填充~~ / ~~旗帜朝向~~ / ~~旗帜波刻痕~~ / ~~提示框边距~~ /
> ~~选关场景记忆~~ **第 62 轮已完成**，从这里划掉）：
> 补条目内容：BOSS 条目（`is_boss = true`，不改代码）、场景条目（`data/almanac/*.tres`）；
> 迷雾本体（`fog_layer` 还是空容器）、融合"多产物"、植物悬停简介
> （`SHOW_PLANT_INFO = false`）、调试叠层遮挡伤害数字（14.4 第 53 项）、
> **冒险模式的开场演出**（业主要求教程询问出现在它之后）。
> ★ **第 64 轮已完成、可以从这里划掉**：~~关卡内拖曳操作（植物卡/铲子/叶绿素）~~
> （**含常规卡与奇兵卡**）、~~「允许拖曳操作」设置（辅助功能页下拉框，缺省开）~~、
> ~~手上东西的指针预览（点选与拖曳都跟随指针，触屏仅接触期间显示）~~。

> ---
>
> **第 61 轮（2026-10-22）**（设计文档 **16.65**）。业主要求把草坪中
> **被禁用的横行**（`centered_lawn_rows` 之外的行 —— 不能种植物、也不会出僵尸，
> 判据是 `LevelData.is_lawn_row()`）画成**泥土棕 `#80684b`**，且**描边与土地色更接近
> （`#6a5a40`）**，作为"该地块上不能种植植物"的视觉提示。落地两处：
> ① `ui/debug_paint.gd`（它虽名为调试可视化，实为当前草坪的**唯一视觉表现**，
>    美术接入前由它画分区与网格）新增 `COLOR_DIRT` / `COLOR_DIRT_STROKE` 两个常量，
>    草坪底色与格线描边改为**逐行**决定；② `gameplay/battle/battle.gd` 在
>    `add_child(debug_paint)` **之前**把 `level` 传进 `setup(grid, level)`
>    （判据仍是**唯一入口** `is_lawn_row()`，与种植 / 出怪同一问；`level == null`
>    或对象没有 `is_lawn_row` 时全部行按草坪画，缺省行为与之前逐字一致）。
> ③ **观感兼容**：全部行都是草坪的关卡（1-1 等）**逐像素不变**（逐行分段首尾相接，
>    有像素断言）。
> 接手时先读 **16.65 / `ui/debug_paint.gd` / `gameplay/battle/battle.gd` 的接线处**。
>
> **第 61 轮之后最该做的三件事**（按重要性）：
> 1. **实机验收泥土行**（判观感）：进**教程-1** —— 只有中间一行是草皮绿，其余四行应是
>    泥土棕（`#80684b`）且格线与泥土色接近（隐约可见，不再有深绿格线）；
>    进 **1-1** —— 五行全是草皮绿、与第 61 轮之前逐像素一致（泥土色只会出现在
>    `centered_lawn_rows` 被关小的关卡）；教程-2/3 应是中间三行绿、上下两行泥土棕。
> 2. **给增益设计并接入玩法**（14.4 第 72 项，老话题）：4 条增益仍是占位数据。
> 3. **补条目内容**：BOSS 条目（`is_boss = true`，不改代码）、场景条目（`data/almanac/*.tres`）。
>
> 其余老话题（~~选关界面~~ **第 54 轮已完成**、~~档案面板弹窗~~ **第 55 轮已完成**、
> ~~图鉴滚动~~ **第 57 轮已完成**、~~按键提示~~ **第 59 轮已完成**、
> ~~关卡内提示~~ / ~~关卡名称与难度~~ / ~~波次进度条~~ **第 60 轮已完成**、
> ~~裸泥土地行的可视化~~ **第 61 轮已完成**，从这里划掉）：
> 迷雾本体（`fog_layer` 还是空容器）、融合"多产物"、植物悬停简介
> （`SHOW_PLANT_INFO = false`）、调试叠层遮挡伤害数字（14.4 第 53 项）、
> **冒险模式的开场演出**（业主要求教程询问出现在它之后）。
>
> ---
>
> **第 60 轮（2026-10-22）**（设计文档 **16.64**）。业主这一轮给了**两项 UI 功能**
> （路线图 B2 的显示部分），三个新控件全部**纯代码绘制**、都不用 `class_name`：
> ① **关卡内提示**（新文件 `ui/level_tip.gd`）：纯黑 50% 不透明度整屏宽底条贴底
>    （高度 = 文字块 + 上下各 `PAD_Y = 3`，业主原话"由你暂定、你写好注释即可"）；
>    文字**完全不透明、居中**、burbank big 7 号、`#f4e4b4`、**纯黑外描边**；
>    `\n` 手动换行 + 自动换行全走 `core/text_draw.gd`；可指定**闪烁**（基础色↔纯白
>    匀速均匀**三角波**，周期 **150 厘秒**，缺省不闪）；持续时间缺省 **500 厘秒**、
>    `dismiss_early` 缺省 **false**；**同一时间只显示一条**，新提示完全取代旧提示；
>    **第 41 轮 `FadingMessage` 的提示整体退役** —— `seed_pack.gd` 的"为什么不能种"与
>    `plant_food_hud.gd` 的"没有叶绿素"全部改走它（文案键一字未动，共 **−167 行**）；
> ② **关卡名称 + 难度 + 波次进度条**（新文件 `ui/level_title.gd` / `ui/wave_progress_bar.gd`）：
>    标题**上方居中**、**READY SET PLANT 播完后才显示**；关卡名**白字黑描边** + 难度
>    **难度色黑描边**（绿/黄/红唯一出处 `core/difficulty.gd`）；命名三模式
>    （`custom_name` 整段覆盖 / 冒险 `第 %s 关`·`Level %s` / 其余模式显原始 id，
>    `%s` = `id_token()`：`_`→`-`、数字原样、`tutorial`→语言文件指定词）；
>    波次条第一波开始后才出现、排在标题下方、**从右往左填充**（填充 = 已清场波数/总波数）、
>    普通波 **33% 白刻痕**、旗帜波 **红旗**在 `wave_deployed`（僵尸真正生成）时
>    **100 厘秒**从条内升旗浮出条外。
> ③ 四个提前消失时机（"手"选取任何可用物 / 种植 / 喂叶绿素 / 铲除）全部收敛到
>    `Battle._dismiss_level_tip()` 一个入口，且**只对声明了 `dismiss_early` 的提示生效**。
> 接手时先读 **16.64 / `ui/level_tip.gd` / `ui/level_title.gd` / `ui/wave_progress_bar.gd`**。
>
> **第 60 轮之后最该做的三件事**（按重要性）：
> 1. **实机验收这两项**（判观感与手感）：① 不能种 / 不能选 / 没有叶绿素时，屏幕底部应出现
>    黑底条 + 奶白字（5 秒后消失；这期间选卡 / 种植 / 喂叶绿素 / 铲掉植物都应立刻收起它）；
>    ② 进第 1-1 关：READY SET PLANT 播完前**不应**看到标题，播完后上方居中显示
>    `第 1-1 关  (普通)`（普通 = 黄）；第一波开始后标题下方出现波次条，清一波从右长一格，
>    第 6 波（旗帜波）僵尸真正出现时红旗升起；
> 2. **给增益设计并接入玩法**（14.4 第 72 项，老话题）：4 条增益仍是占位数据。
> 3. **补条目内容**：BOSS 条目（`is_boss = true`，不改代码）、场景条目（`data/almanac/*.tres`）。
>
> 其余老话题（~~选关界面~~ **第 54 轮已完成**、~~档案面板弹窗~~ **第 55 轮已完成**、
> ~~图鉴滚动~~ **第 57 轮已完成**、~~按键提示~~ **第 59 轮已完成**、
> ~~关卡内提示~~ / ~~关卡名称与难度~~ / ~~波次进度条~~ **第 60 轮已完成**，从这里划掉）：
> 迷雾本体（`fog_layer` 还是空容器）、融合"多产物"、植物悬停简介
> （`SHOW_PLANT_INFO = false`）、调试叠层遮挡伤害数字（14.4 第 53 项）、
> **冒险模式的开场演出**（业主要求教程询问出现在它之后）。

> ---
>
> **第 51 轮（2026-10-19）**（设计文档 **16.56**；规则见 **11.9.1**）。
> 业主给了 **3 件事**，都已做完：① 选卡界面左侧板块用**空卡槽**提示玩家拥有的常规 / 奇兵
> 卡槽数量，空槽随选卡界面退场（`SeedPack.slot_count()`，见 **4.73**）；② 开局前左侧所有植物卡
> **一律显示为可用**（不置灰、阳光数字不变红，见 **4.74**）；③ 所有植物卡及其阳光 / 叶绿素
> 消耗圆的**黑色描边略微变细**（`BORDER` 1.5 / `CIRCLE_BORDER` 0.8，选中态拆出
> `SELECTED_BORDER` 不变，见 **4.75**）。顺带用 `_carried_explicit` 修掉"没带奇兵植物、
> 开局后右列却凭空出现奇兵卡"（见 **4.76**）。
>
> **第 51 轮之后最该做的三件事**（当时列的；其中"图鉴"已在第 53 轮做完，下面只剩老话题）：
> 1. **实机验收空卡槽与描边**：从主菜单进第 1 关的选卡界面 —— 常规页只带 4 株时看第 5 个
>    空槽、切到奇兵页看 3 个空槽；再确认所有卡牌与消耗圆的黑边"细了但不虚"（125% / 150%
>    界面缩放各看一次）。判的是观感，不是断言。
> 2. **选关界面**（老话题）：选关目前仍是 `ui.menu.level_select_soon` 的如实提示
>    （**图鉴已在第 53 轮做完**）。
> 3. **迷雾本体**（老话题）：`fog_layer` 还是空容器，开场名单僵尸与"正式开始游戏时瞬间收掉"
>    那条链早已就位，往 `fog_layer` 里放图形即可，不需要改调用方。
>
> ---
>
> **第 49 轮（2026-10-19）**（设计文档 **16.54**；状态系统的规则见 **3.9**）。
> 业主给了 **5 件事**，都已做完：① 实体"状态"的英文统一更名为 **condition**（文件 / 标识符 /
> 数据键 / 效应类型四层一起改，旧名字由 `--verify` **负向拦截**，见 **4.62**）；② 新状态
> **`buttered`（黄油糊脸）**：影响与冻结完全相同，唯一区别是**火焰伤害不解除**（见 **4.63**）；
> ③ 新植物 **玉米投手**（投掷 + 每次发射 25% 改投黄油，规则唯一实现 `PlantData.bullet_for_shot()`，
> 见 **4.65**）；④ 新植物 **黄油毛茛**（被啃反击、瞬间命中、冷却 150 厘秒，伤害来源
> `Damage.SOURCE_DIRECT`，见 **4.64 / 4.66**）；⑤ 顺手新建 **`docs/LAUNCH_ARGUMENTS.md`**
> （35 项启动参数）。另外把根目录 5 个 `probe*` 文件夹搬进 `probes/`，并**只加回归断言、
> 不改代码**地确认了滑板小鬼的跳跃与状态闸门（见 **4.67**）。
>
> ---
>
> **更早的轮次：第 42 轮（含"续"）**（设计文档 **16.44 / 16.45**；规则 **11.12 / 11.13**）。
> 业主给了**一件事**（关卡开始之前的流程）**+ 验收后的六项修订**，都已做完：
>
> ① **地图类型**（`core/map_types.gd`）：`lawn` = 5 行 9 列 + 开场台词键；
>    `LevelData.map_type` 缺省 `lawn`，而 `lawn_rows`/`lawn_cols` 的缺省值改成
>    **0 = 用地图类型给的行列数**（读取唯一入口 `resolved_lawn_rows()`/`resolved_lawn_cols()`）。
> ② **简介**（`entity_data.gd`，植物与僵尸都有）：`description_key` / `description`
>    / `resolved_description()`，兜底业主指定的"暂无简介"。
> ③ **开场僵尸名单**：`zombie_lineup`（留空 = 按波次解锁推导，复用
>    `WaveSpawnQueue.accumulate_unlocks()`）+ 固定种子洗牌的站位算法。
> ④ **开场演出**（三段运镜 300 厘秒 + 选卡界面滑入）：`level_intro.gd`。
> ⑤ **选卡界面**（PvZ2 三段式）：`ui/seed_select_panel.gd`。
> ⑥ **关卡禁用携带的植物**：`LevelData.banned_plants`。
> ⑦ **全程一个暂停按钮**：右上角那一个（`ui/speed_controls.gd`），选卡界面不再自画。
>
> 接手时先读 **16.45 / 16.44 / 11.13 / 4.36 ~ 4.40**（后几条是本轮抓到的工程教训，
> 其中 4.36 那条"含 `await` 的测试函数不 await 就整段不执行"最值得先看）。
>
> ⚠ 第 42 轮留下**待业主裁的**：14.4 第 46 项（卡槽数量上限、两列是否共用名额、
> 选卡界面将来要不要分页）、第 48 项（**开场演出的三段时长与新机位**，用
> `-- --wait-intro` 看）、第 49 项（**植物卡的悬停简介什么时候恢复**，
> 现在是 `SHOW_PLANT_INFO = false`）。前几轮的：第 43~45 项、第 39~42 项、第 35 轮那两条。
>
> **第 42 轮当时建议的三件事**（其中"融合系统"已在第 45 轮实装；另两件仍是老话题）：
> 1. **选关界面**（`ui.menu.level_select_soon` 还在给如实提示）—— 选卡界面既然做完了，
>    选关界面就是流程上唯一还缺的一环（`CampaignData` 早就把关卡顺序准备好了）。
> 2. **融合系统（C 阶段）**：融合植物现在**两列卡槽都不进、也没有任何途径种出来**。
>    C1~C4 的步骤与验收方式见设计文档 17.2 的 C 阶段表。
> 3. **把剩下的 15 处 `draw_string*` 搬到 `TextDraw`**（14.4 第 45 项，机械改动，
>    但需要在实机逐屏验收暂停界面 / 档案面板 / 设置面板）。
>
> ---
>
> **第 41 轮**（见设计文档 **16.41**）。业主给了 **6 件事**：
> ① ★ **字体样式系统**（规格见 `STYLE_GUIDE.md` 2.1）：**全部样式都定义在 `core/fonts.gd`**
>    的 `SLOTS`（`{样式: {语言: 字体文件槽位}}`，`"*"` = 所有语言共用）；默认语言 = `zh_CN`，
>    某个语言没定义某个样式就用**默认语言那一份**；样式**不规定字重与字号**。
>    新增 `burbank_big`（Burbank 三支 -> Roboto Slab -> Roboto -> Arial -> 汉字兜底），
>    用在**卡牌上的阳光 / 叶绿素数值**上（粗体）。
> ② ★ **文字打印的唯一实现 `core/text_draw.gd`**（"告诉我它在哪、参数怎么填" ->
>    `STYLE_GUIDE.md` 2.4）。世界里与卡牌上的字已全部搬过去；**还剩 6 个引擎界面文件的
>    15 处单行绘制没搬**（要实机逐屏验收，14.4 第 45 项 —— 业主没要求，可下一轮顺手做）。
> ③ ★ **名字的行距**：离屏渲染实测 `get_height(6)` = 9 像素、汉字**墨迹只有 5 像素**，
>    旧行距 10 像素 -> 现在 `TextDraw.line_advance()` = **7 像素**（见 16.41 ③ 的表）。
> ④ ★ **会自己消失的提示**：`core/fading_message.gd`（保持 2.5 秒 + 淡出 0.5 秒），
>    卡槽提示 / 叶绿素提示 / 主菜单提示三处共用。
> ⑤ ★ **叶绿素为 0 时"手"根本不能拿起它**（唯一闸门 `Battle.toggle_plant_food()`），
>    点它只显示"没有叶绿素"；数量回到 0 会自动收起手里的。
> ⑥ ★ **爆炸范围的调试图形**（0.3 填充 + 0.8 描边、停留 50 厘秒、颜色按伤害类型、
>    跟随 `F1`）。另外把 `plant_food_per_wave` **更名**成 `plant_food_this_wave`
>    （`--verify` 新增 `RETIRED_FIELD_NAMES` 门禁）。
> 接手时先读 **16.41 / 11.6.1 / 4.31 ~ 4.33 / `STYLE_GUIDE.md` 2.1~2.4 与 6.14**。
>
> ⚠ 第 41 轮留下**待业主裁的**：14.4 第 43 项（`burbank_big` 下 `"10"` 墨迹 9 像素、
> 而消耗圆直径只有 10 —— 要不要缩小字号 / 放大圆）、第 44 项（叶绿素为 0 时那一行要不要变灰）、
> 第 45 项（剩下的 15 处文字要不要也搬到 `TextDraw`）；以及第 35 轮那两条（相邻行爆炸的
> `|dx| ≤ 35.8`、中键喂食不改变手里的东西）与第 40 轮的四条（14.4 第 39~42 项）。
>
> **第 41 轮之后最该做的三件事（顺序与第 37~40 轮末的建议相同）**：
> 1. **选关界面 + "choose your seed"（选卡）游戏准备界面** —— 业主第 33 轮就指定了做它，
>    第 34 / 35 / 39 / 40 / 41 轮都被插队。落点见设计文档 11.4 / 14.4 第 29 项；
>    "继续冒险进入选关"那个设置现在会给**如实提示**（`ui.menu.level_select_soon`）。
> 2. **奇兵卡槽与选卡界面的衔接**：现在两列卡槽**各自**取"这一列的卡数与卡槽数的较小值"，
>    真正的"玩家怎么挑卡"、两列是否共用名额，都等选卡界面一起定（14.4 第 36 项）。
> 3. **融合系统（C 阶段）**：融合植物现在"不能被携带"，但**还没有任何途径种出来**。
>    C1~C4 的步骤与验收方式见设计文档 17.2 的 C 阶段表。
>
> ⚠ 第 35 轮留下的两处**等业主定夺**（不要自己改）：
> ① 相邻行的爆炸覆盖只有 `|dx| ≤ 35.8` 像素（圆心判定的必然结果，见 16.35 ④）；
> ② 中键喂食**不改变手里的东西**（业主要求"直接"，我按"瞬时动作"实现）。
>
> **第 40 轮**（见设计文档 **16.40**）：业主一口气给了 **8 件事**（3 个 bug + 5 个功能），
> 都落在设置界面与窗口行为上 ——
> ① **界面缩放的过大 / 过小警告**（两个文案、都是确认框；上限 = `min(设置面板, 左侧卡牌列)`
>    在当前可见范围下的值，480×270 下 = 150%）；② **多语言补齐**（难度原来显示 `normal`
>    这种英文记号；"画面缩放"下拉里是裸中文）；③ **恢复默认设置**（本页 / 全部 / 取消）+
>    ④ **隐藏功能**（**长按标题 5 秒** -> 带倒计时的确认框 -> 5 秒不操作自动恢复显示设置，
>    这是"界面被放得太大、点不到按钮"时的唯一自救通道）；⑤ **退出游戏二次确认**；
>    ⑥ **滑块只有把手没有轨道**（根因见 **4.26**）；⑦ **改缩放后右上角按钮"消失"**（见 **4.28**）；
>    ⑧ **警告文本支持 `\n` 多行**（见 **4.30**）。另外把"全屏关掉后鼠标错位"按业主给的兜底
>    方案处理了（见 **4.27**，但**根因未复现、不要声称已修掉**）。
> 接手时先读 **16.40 / 11.10.4 / 11.11 / 4.26 ~ 4.30**。
>
> ⚠ 第 40 轮留下**待业主裁的**：14.4 第 39 项（175% / 200% 缩放档位要不要保留）、
> 第 40 项（世界坐标里的血条/伤害数字要不要也跟 GUI 缩放）、第 41 项（语言按钮配色）、
> 第 42 项（全屏关掉后的鼠标错位：**如果再遇到，请记录分辨率 / 是否刚切过全屏 / 错位方向**）。
>
> ⚠ **设置面板的高度是硬预算**：面板高度按最高的那一页算，而"界面缩放能到多大"正好由面板尺寸
> 决定（`_max_fit_scale()`）—— **加一行设置会把可用的缩放上限压低一档**，所以"恢复默认"按钮
> 放在标题栏而不是单独一行。加行之前先算一遍（画布只有 270 高）。
> ⚠ **无头下可见范围是 480×480**，判"放得下"要按设计画布 480×270（见 **4.25**）。
>
> **第 40 轮之后最该做的三件事（顺序与第 37~39 轮末的建议相同）**：
> 1. **选关界面 + "choose your seed"（选卡）游戏准备界面** —— 业主第 33 轮就指定了做它，
>    第 34 / 35 / 39 / 40 轮都被插队。落点见设计文档 11.4 / 14.4 第 29 项；
>    "继续冒险进入选关"那个设置现在会给**如实提示**（`ui.menu.level_select_soon`）。
> 2. **奇兵卡槽与选卡界面的衔接**：现在两列卡槽**各自**取"这一列的卡数与卡槽数的较小值"，
>    真正的"玩家怎么挑卡"、两列是否共用名额，都等选卡界面一起定（14.4 第 36 项）。
> 3. **融合系统（C 阶段）**：融合植物现在"不能被携带"，但**还没有任何途径种出来**。
>    C1~C4 的步骤与验收方式见设计文档 17.2 的 C 阶段表。
>
> ⚠ 第 35 轮留下的两处**等业主定夺**（不要自己改）：
> ① 相邻行的爆炸覆盖只有 `|dx| ≤ 35.8` 像素（圆心判定的必然结果，见 16.35 ④）；
> ② 中键喂食**不改变手里的东西**（业主要求"直接"，我按"瞬时动作"实现）。

> **第 28 轮**（见设计文档 **16.27**）完成了：投掷（第 22 轮）、
> 斜向与多方向（第 26/27 轮）、星星果与三线射手（第 27 轮，含边路补偿且两颗错开）、
> **同一格多株植物 + 南瓜头**（第 28 轮）、`.tres` 里枚举类字段改成字符串（第 28 轮）、
> 前摇渐变 / 中文按键提示 / 子弹显示层级 / 文字与描边指南（第 28 轮）。

### ★ 第 29 轮完成了 E1 ~ E3 —— 波次已经能真的跑起来

> **第 29 轮**（见设计文档 **16.28**）。波次系统已并入正式代码：
> `core/difficulty.gd` / `core/data/wave_data.gd` / `gameplay/battle/wave_spawn_queue.gd`
> / `gameplay/battle/wave_director.gd` / `gameplay/battle/ready_set_plant.gd`
> / `ui/wave_banner.gd` / `data/zombies/flagzombie.tres`。
> **业主在开工前给了完整规定**（出怪机制、三档难度系数、旗帜僵尸），
> 结论记在 **8.5 / 8.6 / 8.7**，实现与实测记在 **16.28**。
> ⚠ 业主举例里的两处概率与算法穷举结果不同 —— **实现照规则文字**，对账见 16.28 ②。
>
> **第 29 轮的追加批次**（业主验收后的要求，见设计文档 **16.30**）：
> ① **"所有植物卡都消失"的真 bug** —— 根因是 `.tres` 里一处 `ExtResource` 引用漏改
>    （整个关卡资源加载失败 -> `level` 为 null -> 卡槽一张卡都取不到）；
>    教训写进 **4.7**。
> ② **`ExtResource` 编号前缀约定**（关卡 1+ / 植物 101+ / 僵尸 201+，99 种上限）-> **2.1.1**，
>    **以后生成关卡时按这个来**。
> ③ **按难度取值**：数值用"标量或三档数组"、解锁用"每项自带难度名单" -> **2.12**。
> ④ **叶绿素计数**（每波随机 X 只携带、溢出顺延、死亡 +1、右侧 HUD、携带者黄绿闪光）-> **2.13**；
>    具体功能业主明确本期不做。
> ⑤ **两个大字号演出重做**（black / 纯红 / 粗描边 / 硬切 / 飞入飞出）—— 可调项速查表在
>    **`docs/STYLE_GUIDE.md` 第 6 节**。

### ★ 第 40 轮：缩放警告 / 倍速刻度 / 恢复默认与隐藏功能 / 退出确认 / 滑块轨道 / 全屏兜底

> **第 40 轮**（见设计文档 **16.40**）。业主一口气给了 8 件事（3 个 bug + 5 个功能），
> 全在设置界面与窗口行为上。
>
> ① **界面缩放的过大 / 过小警告**：上限 = `min(设置面板 288×178, 左侧卡牌列 52×180)`
>    在当前**可见虚拟范围**下的较小值（480×270 下 = **150%**）；两条警告文案不同、都是
>    **确认框**；`_pending_zoom` 推广成按字段分派的 `_pending_choice`。
> ② **多语言补齐**：难度原来用 `Difficulty.describe()`（返回 `easy`/`normal`/`hard`，
>    那个函数的注释本来就写着"不要用于玩家界面"）-> 新增 `Difficulty.display_name()`；
>    "游戏画面缩放"下拉里的裸中文（`自动`/`%d 倍`）改成翻译键。
> ③ **恢复默认设置**：`GameSettings.DEFAULTS` 成为**唯一缺省值表**（所有 `static var`
>    初值从它取，自测断言"声明 == 表"）+ `GROUPS` 分组 + `reset_groups()` / `reset_all()`；
>    标题栏右侧"恢复默认"按钮（**不占设置行** —— 面板高度决定缩放上限）；弹窗三选一。
> ④ **隐藏功能（防砖化通道）**：**长按标题 5 秒** -> 带 5 秒倒计时的确认框 -> 不操作就自动
>    恢复**显示设置**（界面缩放 / 画面倍数 / 全屏模式 / 窗口分辨率，**不含语言**）；
>    提示写在辅助功能页底 + "过大"警告里。
> ⑤ **退出游戏二次确认**：`ACTION_QUIT` 只弹窗，`ACTION_QUIT_CONFIRMED` 才真退出。
> ⑥ **滑块只有把手、没有轨道**（真 bug）：根因见 **4.26**（轨道高度 = 样式盒上下 margin 之和，
>    而第 33 轮写成了 0），修法是给 3 像素 margin + 提亮槽色 + 自绘小圆点把手。
> ⑦ **改缩放后右上角按钮"消失"**（真 bug）：重排广播提到 `ui/screen_ui_layer.gd` 的**唯一入口**
>    （见 **4.28**），并加了"可见范围变化后仍贴边"的回归断言。
> ⑧ **警告文本支持 `\n` 多行**（见 **4.30**），顺手修掉"折行把 150% 从中间断开"。
> ⑨ **关掉全屏的兜底**：切到"关"且分辨率为自动时主动选**比屏幕小一级的预设**，
>    并在**下一帧**按落定尺寸重算基准画布（见 **4.27**；**根因未复现**）。
>
> **实测**：`verify_round40.gd` **141 项断言全过、0 失败**（跑完即删）；
> `--verify` **14 项**通过；**84 个脚本** `--check-only` 0 问题；引号门禁 26 份通过；
> **实机窗口截图 7 张**（音频页看轨道与填充、游戏页看难度与倍速、视频页、恢复默认弹窗、
> 过大多行警告、倒计时弹窗、退出确认）；另外用**真实光标**测了窗口模式的鼠标映射
> （Godot 自己的鼠标坐标与"屏幕坐标反变换"完全一致，差 2e-5 像素）。

### ★ 第 39 轮：语言开关 / 设置面板改黄金比例 / GUI 缩放缩放所有 GUI

> **第 39 轮**（见设计文档 **16.39**）。业主给了四件事，都落在"界面"上。
>
> ① **语言开关（两个入口、一个入口函数）**：新增 `core/locales.gd`
>    （`ALL = ["zh_CN","en_US"]` / 归一化 / `next_of()` / `apply()`）与
>    `GameSettings.language` + `set_language()` / `toggle_language()` / `apply_language()`。
>    **主菜单右上角**在设置按钮左侧加了 `中/En` 按钮（文案 `tr("ui.language.button")`，
>    两份 CSV 同值；配色是**灰蓝** `COLOR_LANG`，见 14.4 第 41 项）；
>    **设置面板的视频选项页**加了"语言"下拉（选项是**语言自称** `简体中文` / `English`）。
>    ⚠ **不是中英对调**：`toggle_language()` 取 `Locales.ALL` 里的下一个，加语言时不用改。
>    ⚠ `Locales.apply()` = `TranslationServer.set_locale()` + `Fonts.setup()`（字体链按语言选），
>    且**语言没变时不重建字体**（`apply_all()` 每次回主菜单都会跑）。
>    ⚠ 顺手抓到"加语言漏了第 4 步"：`project.godot` 只登记了 `zh_CN`，
>    `strings.en_US.translation` 一直没被加载（会**整屏显示键名**）—— 见 **4.22**。
> ② **设置面板改成黄金比例**：`PANEL_SIZE` `336×158 -> 288×178`（宽高比 2.13 -> **1.618**）；
>    高度按最高的视频页（现在 5 行）算。见 11.10.2。
> ③ ★ **GUI 缩放从"只缩放文字"扩成"缩放所有屏幕 UI"**：唯一倍率
>    `ui/screen_ui_layer.gd::scale_of()`；组件把几何量写成**设计像素**再乘它；
>    `set_gui_scale()` **递归广播** `on_gui_scale_changed()`（**没有需要维护的组件清单**）；
>    `ui/ui_theme.gd` 的圆角与样式盒内边距也跟着倍率。**不覆盖**画在世界坐标里的
>    血条与伤害数字（像素美术那一侧）。见 **4.24** 与 11.10。
> ④ **顺手修掉三个老毛病**：大字号演出的标签被 `_refresh_all_labels()` 刷回 8 号字
>    （缺 `base_font_size` meta，见 **4.23**）、主菜单"继续冒险"文案在窗口改变大小时
>    退回"开始冒险"、HUD 标签描边宽度不跟缩放。
>
> **实测**：`verify_round39.gd` **167 项断言全过、0 失败**（跑完即删；含"语言按钮在设置按钮左侧"、
> 面板逐页逐档位的"内容装得下"、每个按钮的"文字宽度 ≤ 按钮宽 − 4"、九个组件在 200% 下都 ×2
> 且仍贴边、真实战斗场景的卡槽与暂停设置面板）；`--verify` **14 项**通过；
> 17 个改动脚本 `--check-only` 全过；**实机窗口截图 5 张**（主菜单 100% / 设置面板 125% 与 150% /
> 战斗 150% / 档案面板 125%）。
> ⚠ **实测结论（业主待裁，14.4 第 39 项）**：`125% / 150% 可用`；
> **`175% / 200%` 会把设置面板与左侧卡牌列切出屏幕**；**玩家档案面板从 125% 起四边都被切**。

### ★ 第 37 轮：缩放档位 / 窗口分辨率 / 面板内提示框

> **第 37 轮**（见设计文档 **16.37**）。业主给了四件事，它们都落在**同一份常规设置面板**上。
>
> ① **补齐缩放档位**：用户界面缩放加 **50% / 175%**；游戏画面缩放加 **1 / 2 / 6 倍**
>    （`WORLD_ZOOM_OPTIONS = [0,1,2,3,4,5,6]`，旧值只有 `[0,3,4,5]`）。
> ② **两项改名**：`界面缩放 -> 用户界面缩放`、`画面放大 -> 游戏画面缩放`；
>    `窗口显示模式 -> 全屏模式`，且"窗口"档改名"**关**"（翻译键 `ui.settings.*` 同步）。
> ③ **新增"窗口分辨率"（仅电脑）**：`GameSettings.window_resolution` 存 `"宽x高"`（空串 = 自动）；
>    预设 960×540 ~ 3840×2160 + 自定义；**只在"全屏模式 = 关"时可调**（其余置灰）；
>    玩家**拖动窗口边框**停下 12 帧后记为"自定义"（`_process` 防抖）；切全屏自动变回"自动"。
> ④ **画面缩放"过大 / 过小"的提示**：上限 = `DisplayScale.max_zoom_for_window()`；
>    超过上限 -> 自动夹取 + 弹"确定"告知框；`目标 × 2 < 上限` -> 弹"确认变动 / 撤销变动"确认框；
>    **两个小框都画在设置面板内**（结构见下）。
>
> **⑤ 面板 `_draw()` 画在所有子控件之下**（本轮踩到的结构坑，见 **4.21**）：
> "盖在设置行之上"的小框**不能**用面板自己的 `_draw()` 画，否则会被下拉框盖住。
> 正确做法是两个**后加的子节点**：`_popup_frame`（`mouse_filter = IGNORE`，只负责画底板与文字）
> 与 `_popup`（`mouse_filter = STOP` + `z_index = 100`，挡输入 + 承载按钮）。
>
> **⑥ 修掉一个真 bug**：`DisplayScale.base_canvas_for_zoom()` 原来的算式只在 `zoom >= 4` 时成立，
> 新增 1 / 2 倍后立刻暴露"掉一档"；宽度用 `round()` 向上取偶又让 720p/900p 的 3 倍掉到 2 倍。
> 改成"高度夹到 `floor(窗口高/zoom)`、宽度向下取偶再夹到 `floor(窗口宽/zoom)`"，
> **1012 组实测全部精确命中**。
>
> **⑦ 布局**：电脑菜单模式变 **12 行**，`ROW_SEPARATION` `3 -> 2`、`PANEL_SIZE` `336×258 -> 336×266`。
>
> **实测**：`--verify` **14 项**通过；五个改动脚本 `--check-only` 全过；
> `-- --quit-after-cs 50` 冒烟正常；`-- --import` 0 条 SCRIPT ERROR。

### ★ 第 36 轮：窗口显示模式（仅电脑）

> **第 36 轮**（见设计文档 **16.36**）。业主要求在常规设置（主菜单与暂停界面**两处**）
> 加一个下拉：**窗口 / 无边框 / 独占全屏**，缺省**无边框**，且**仅电脑生效**。
>
> ① 值放 `GameSettings.window_mode`，用**三个语义记号**（不是 `DisplayServer` 枚举），
>    翻成引擎枚举只在 `_display_window_mode()` 里做一次；缺省 `BORDERLESS` 与
>    `project.godot` 的 `window/size/mode=3` 一致。
> ② **仅电脑落在两处**（见 **4.20**）：面板 `is_desktop()` 为 false 时不建这一行；
>    `apply_window_mode()` 为 false 时直接返回。
> ③ `apply_all()` 里 `apply_window_mode()` **排在 `apply_world_zoom()` 之前**
>    （切窗口模式会改窗口尺寸，画面放大是从窗口尺寸反推的）；设置变化时同理先应用
>    窗口模式再重算画面放大；**已经就是那个模式时不动**。
> ④ 面板菜单模式在电脑上变成 11 行，`PANEL_SIZE` `336×250 -> 336×258`。
>
> **实测**：`--verify` **14 项**通过（覆盖新翻译键 `ui.settings.window_mode*`）；
> 无头临时脚本断言往返、越界夹取、两种模式都建出该项、内容不溢出。

### ★ 第 35 轮：修掉"找不到关卡表" / 中键喂叶绿素 / 冷却常量名 / 两份活文档

> **第 35 轮**（见设计文档 **16.35**）。业主这一轮的第一句话是实测反馈：
> *"我没有进行任何实测。原因：点击开始冒险时，提示找不到关卡表（工程数据有问题）。"*
> 因此本轮**先修那个坑**，再做他给的四件事。
>
> ① **根因 = 一个逗号**：他在 `cherrybomb.tres` 里加了 `"contact_by_overlap": false`
>    但漏了行尾的逗号（见 **4.18**）。修法不只是补逗号：`--verify` 新增一条
>    **"每一个 `.tres` / `.tscn` 都加载得出来吗"**，并且**分清根因与波及**；
>    主菜单点"开始冒险"失败时**直接报出文件名**（不再是一句"工程数据有问题"）。
>    这条新检查覆盖了以前**没人查**的目录（例如 `data/fusion_recipes`）。
> ② **鼠标中键直接喂叶绿素**：不必先选中叶绿素，**也不改变手里的东西**；
>    与左键那条路共用 `_feed_plant_food()`（规则只有一份）。
>    ⚠ 副作用（必须知道）：右上角三个按钮 / 铲子按钮 / 叶绿素那一行从此**只认左键**
>    ——它们的 `handle_click()` 原来**不判按键**，中键会被它们吃掉（见 **4.19**）。
> ③ **冷却写成常量名**：新增 `core/cooldowns.gd`（`none` = 0 / `fast` = 500 /
>    `medium` = 1000 / `slow` = 2000 / `very_slow` = 4000）。字段可以写数字（自定义）
>    也可以写记号；**11 株既有植物全部改成记号**，数值与第 34 轮**逐字相同**（有断言）。
>    读取的唯一入口是 `PlantData.resolved_cooldown_cs()`。
> ④ **樱桃炸弹改成圆心判定**：业主自己加了 `"contact_by_overlap": false`，并说明
>    "爆炸得覆盖到僵尸的**正中心**"。实测边界：同行 dx ≤ 48 命中；上下相邻行
>    dy = 32 时还要 |dx| ≤ 35.8；**隔两行（dy = 64）永远打不到**。
> ⑤ **两份"活文档"**：新增 `docs/ADDING_CONTENT.md`（怎么加植物 / 僵尸 / 关卡、
>    字段总表、`.tres` 三条铁律、自检能抓什么），字段总表由
>    `tools/update_doc_fields.gd` 从 `get_property_list()` **自动生成**；
>    `PROJECT_RULES.md` 新增 "Keep the living documents current" 一节，
>    规定"与本文件 + ADDING_CONTENT 冲突的一轮不算做完"。
>
> **实测**：`verify_round35.gd` **149 项断言全过**（含**业主走的那条路**：主菜单 ->
> "开始冒险" -> 真的建出战斗场景并读到第 1 关；以及真实战斗场景里"中键喂出 30 颗豌豆"、
> "冷却常量走完整条链"、编译后的 `.translation` 里新键真的翻得出来）；
> `--verify` **14 项**通过（新增 2 条检查：全工程资源可加载且分清根因/波及、`.tres` 裸引号门禁）；
> **四轮负面对照**（错记号 / 坏文件 / 裸引号 / 业主那个逗号）全部当场抓出，
> 其中"逗号"那一轮报成的正是"**1 个根因 + 2 个波及**"。

### ★ 第 34 轮：植物类型 / 叶绿素的完整机制 / 樱桃炸弹 / 防具的"前·后"

> **第 34 轮**（见设计文档 **16.34**）。业主给了《植物类别》表 + 叶绿素的完整规格 +
> 一株新植物 + 三条防具规则，并明确"这两个机制的设计是互相包含的"。
>
> ① **植物类型三种**（新增 `core/plant_types.gd`）：普通 / 融合 / 奇兵，以**卡牌底色**区分。
>    落地时**只有两件事由类型直接决定**（底色 + 进哪一个卡槽），因为业主明确
>    "表里带星号的列只是**设计原则**，不是技术限制"。**`card_plantable` 已删除**。
> ② **两个缺省值的安全迁移**：`cost` -> **`sun_cost`**；`cooldown_cs` 缺省 **500 -> 0**，
>    因此**原来靠缺省拿 5 秒冷却的七株植物都显式写上 500**（改的是缺省值，不是行为）；
>    "数据是否有效"改看**两种消耗至少有一种**。
> ③ **叶绿素实现**：记账处 `core/plant_food_bank.gd`；两个用途（种奇兵植物 / 喂植物）；
>    **叶绿素时间** = `plant_food` 状态 + 无敌 + 无法被碾压 + 底色**亮白**（第 50 轮从黄绿改来；见 16.55 ⑦）+
>    **周期冻结且进度保留**（用"整块跳过"而不是"倍率乘 0"，否则进度会丢）；
>    第一个效果 `plant_food_volley`（豌豆射手 1.5 秒 **30 颗**、**±2 像素**、按时间比例匀速）。
>    ⚠ 第 50 轮又实装了另外五株（向日葵 / 坚果墙 / 高坚果 / 土豆地雷 / 寒冰射手），
>    见下面的第 13 节与设计文档 **6.2.6 / 16.55**。
> ④ **玩家的"手"**（新增 `gameplay/battle/hand.gd`）：卡 / 铲子 / 叶绿素共用一个状态对象，
>    "同时只有一个被选中"因此在结构上不可能被违反；顺手删掉散在卡槽与战斗层两处的
>    选中状态与两条互斥回调（那是"两两互斥要写 6 条规则"的根源）。
> ⑤ **两列卡槽**（`ui/seed_pack.gd` 泛化）：左普通 / 右奇兵，融合植物两列都不出现；
>    **卡槽序号用基数错开**（0 / 100），因此"冷却与使用次数按卡槽记账"依然成立。
> ⑥ **每关使用次数**：植物写基础值 + 关卡写三个修正变量（额外次数 / 倍率 / 取整模式，
>    可按难度分化），`取整(基础×倍率)+额外次数`，**不受限制的植物不参与修正**。
> ⑦ **樱桃炸弹**：第一株奇兵植物（不花阳光、2 叶绿素、无冷却、每关 1 次、**可自由种植**）；
>    **种下即点燃引信**（新行为开关 `fuse_on_plant`）+ **无法被铲除**（新状态）+ 0.5 秒前摇 +
>    半径 48 像素的**跨行**圆形爆炸 1800。
> ⑧ **防具的"前 / 后"**（相对僵尸朝向）+ **范围效应对防具的结算**（只有防护全身的替本体抵挡，
>    其余与本体一起承受等量伤害）。
>
> **实测**：`verify_round34.gd` **357 项断言全过**、0 条 SCRIPT ERROR；`--verify` **12 项**
> 通过（新增 4 条检查）；**故意埋错两轮共 6 个问题全部当场抓出**；引号门禁 26 份通过；
> 79 个脚本语法检查 0 问题；实机窗口截图确认两列卡槽的底色 / 紫圆白字 / `×N` 剩余次数 /
> 叶绿素那一行的选中态。**修掉 3 个真问题**（"陪葬"误用、延迟装配让第一步失效、
> 我自己写的 `.tres` 引号），教训写进 **4.14 ~ 4.17**。

### ★ 第 33 轮：主菜单 / 玩家档案与存档 / 常规设置

> **第 33 轮**（见设计文档 **16.33**，规则见 **10.3 / 11.8**）。业主给了主菜单手绘草图 +
> 两份清单（主菜单要什么 / 暂停界面要什么），我按"先问清再动手"确认了 6 件事后开工：
>
> ① **范围**：本轮做"主菜单壳 + 暂停设置 + 最小存档 + 开始/继续冒险 + 难度选择入口"，
>    **选关界面与 choose your seed 界面留到下一轮**。
> ② **存档模型**（业主澄清）：**玩家档案**（数量不设上限）+ 每个档案下**任意数量**的
>    游戏进度；存在设备上常见的安全位置（本工程用 `user://`）；**设置记在玩家档案里**。
> ③ **音频**：现在就建 `Music` / `SFX` 两条总线并接上（暂时没有音频资源）。
> ④ **缩放两个都做**：界面缩放（只动 UI）与画面放大（整个世界）各一个下拉。
> ⑤ **三个显示开关默认全关**；⚠ **第 63 轮起调试键 `F9`/`F10`/`F11` 已删除**（`F9` 改作占位样例），只由设置界面控制，与设置共用同一份状态。
> ⑥ **"继续冒险进入选关"本轮先不锁**（业主要求将来自动解锁，但先不锁）。
>
> **实测**：`verify_round33.gd` **124 项**断言全过；`verify_round33b.gd` **27 项**
> 第 32 轮回归断言全过；`--verify` **12 项**通过；引号门禁 25 份通过；
> 76 个脚本语法检查 0 问题；实机窗口截图逐张确认四个界面。
> **本轮修掉 4 个真 bug**（显示开关被批量同步写坏 / 引擎 CheckBox 最小高度撑破面板 /
> 主菜单按钮副标题跑出按钮 / 档案面板按钮漏翻译键），教训写进 **4.10 ~ 4.12**。

### ★ 第 32 轮：铲子 / 小推车区通行性 / 整波错峰 / 难度锁定 / 修掉重玩闪退

> **最新一轮是第 32 轮**（见设计文档 **16.32**）。业主第 31 轮验收后报了**一个闪退**并提了**五条新需求**：
>
> ① ★ **"重玩本关"闪退**（业主给了报错行号）：根因是 `reload_current_scene()` 会当场
>    把当前场景摘下来 -> `get_viewport()` 变 null -> `set_input_as_handled()` 报错退出。
>    **教训写进 4.9**（含"换来换去时同名节点会被改名"与"`free()` 之后不能碰旧对象"）。
> ② ★ **小推车区可通行 + 房屋判据改成"整个身体走过小推车区的一半"**；
>    同时删掉第 31 轮"走进通道 -> 问车 -> 车管不了就判负"那一环
>    （它会让**同时进通道的第二只僵尸**当场判负 = 业主看到的"车来不及开动游戏就结束"）。
>    ⚠ 顺带抓到一个**致命早退**：`Zombie._tick_behavior()` 里"一进通道就永远停住"，
>    改了判据之后它变成**游戏再也不可能失败**（自测当场抓到）。
>    判负时**要告诉玩家是哪一只**（信号 + `Battle.house_intruder` + 一只红框）。
> ③ **整波错峰**：`ROW_GAP` 从"同一行"改成"**一整波的所有僵尸**"（业主自定 `[50, 500]`，
>    要求保持）。
> ④ **难度在关卡开始的那一刻锁定**（`GameSettings.begin_run()`，幂等 ->
>    重玩沿用同一档；改全局难度对本局不生效但存档保留）。
> ⑤ **铲子（B5）做完**：右下角按钮 + `D`、与选卡互斥、右键 / 点不合法位置 / 再点按钮取消、
>    点植物直接铲除（一格多株时铲掉**最先被吃掉的**）、**不花阳光 / 无冷却 / 不返还**、
>    **被铲掉时亡语默认不生效**（新增 `PlantData.deathrattle_on_removed`，缺省 false）。
> ⑥ 顺手修掉三处遗留：`battle.gd` 里重复了一整块 UI 建节点代码（屏幕上真的有两个
>    `GameFlowUi`）、`debug_overlay.gd` 里永远走不到的 `ESC -> 退出游戏` 死代码与旧提示文案、
>    以及 `ui.debug.legend.1` 的 `ESC: 退出` 文案（现在是暂停）。
>
> **实测**：`verify_round32.gd` **95 项断言全过、0 失败、0 条 SCRIPT ERROR**；
> `--verify` 10 项通过；引号门禁 24 份通过；65 个脚本语法检查 0 问题；
> 实机（窗口模式）逐像素确认铲子按钮两个状态与失败界面上的入侵者红框。

### ★ 第 31 轮：小推车 / 失败流程 / 慢动作·加速·暂停 / 全局难度

> **最新一轮是第 31 轮**（见设计文档 **16.31**）。做完了 **E4 的大部分**与 **E5 的全部**：
> **小推车**（`gameplay/entities/lawn_mower.gd` + `gameplay/battle/mower_manager.gd`，
> 规则见重写的 **第 7 节**）、**失败流程**（"僵尸吃掉了你的脑子！" + 重玩 / 退出）、
> **暂停 / 慢动作 / 加速**（**12.7**，右上角三个按钮 + `S` / `V` / `ESC`），
> 以及**全局难度**（`core/game_settings.gd`；关卡原则上不覆写难度）。
>
> ⚠ **倍率不用 `Engine.time_scale`** —— 本工程 1 物理步 = 1 厘秒，改成在
> `Battle._consume_scaled_cs()` 的累加器上乘倍率（见 12.7 与 16.31 ①）。
> ⚠ **`ESC` 不再是"退出游戏"而是"暂停"**；**空格**也是暂停；
> **跳过开场动画改成"点屏幕任意位置"**。
> ⚠ 第 31 轮抓到 **4 个真 bug**，其中三个很值得读（**16.31 ③**）：
> ① 占位图形**忘了 `add_child()`** —— 对象存在、属性全对、屏幕上什么都没有；
> ② 在网格 `configure()` **之前**摆位置 —— 小推车被放到屏幕外（与第 12 轮同根因）；
> ③ 冲刺**只在终点判碰撞** —— 大步长会**隧穿**僵尸。
> ⚠ **测试方法**上的一条经验（**16.31 ④**）：**不要用"按颜色数像素"量位置**
> （抗锯齿会让边界随阈值漂移）；要验运动就把算式抽成纯函数再断言。
>
> **第 31 轮起允许提交 git**（业主授权"对游戏做出更改后提交"），已按批次提交。

### ★ 第 30 轮：修掉一个真 bug —— 同一格多株植物的**显示层序**

> **最新一轮是第 30 轮**（见设计文档 **16.29**）。业主实测报的：
> *"如果先种南瓜头、再种一个植物，那么后者会看上去显示在南瓜头的上层。"*
> 根因：第 28 轮只做了"能不能同格共存"（每层一株）与"僵尸先啃谁"（`BITE_ORDER`），
> **显示顺序从来没人管** —— 几株植物都是植物层的直接子节点、`z_index` 全是 0，
> 而 `z_index` 相同时绘制顺序由**节点顺序**决定，于是**谁后种谁在上面**。
>
> 业主给的规则：**先被啃的在最上层；同一层里后种的在上**。
> 落点是 `core/plant_layers.gd::display_rank()`（两个键压成一个整数，越大越靠上：
> 外壳 12 / 悬浮 8 / 主要 4 / 底座 0）+ `apply_display_stack()`，
> 由 `GridManager.occupy()` / `remove_occupant()` 在占位变化时重算整格
> （**唯一落点**：正式种植与调试直接生成都经过 `occupy()`）。
> 植物相对 `z_index` 最多 15 -> 20+15=35，仍低于僵尸(40)。
>
> 实测 **20 项断言全过、0 失败、0 条 SCRIPT ERROR**；`--pumpkin-demo` 现在摆
> **正序 + 反序两格**（反序 = 业主报的那种顺序），两格的 `z_index` 读数完全一致。
> **这不改变下一个阶段** —— 仍然是下面的 **E4 ~ E6**。

### ★ 下一个阶段：**E 阶段剩下的 E4 ~ E6**

E1~E3 已完成（波次数据 / 出怪队列 / 推进判定 / 出怪生成），E 阶段还剩三步：

| 步骤 | 目标 | 验收方式 | 开工前需确认 |
|---|---|---|---|
| **E4 ✅ 已完成（第 31~32 轮）** | **胜负判定**：✅ 清场通关（✅ 已随 E2 一起做了：最后一波清场 -> `wave_director.finished("victory")`）；✅ 僵尸**成功入侵房屋** -> 判负（第 32 轮改判据：**整个身体走过小推车区中线**，与小推车无关）；✅ 失败 / 重试流程（**不消耗资源**，玩家自选重开或退回主菜单） | ✅ headless 两种结局都验过（`verify_round32.gd` 的 A / B 组） | ~~14.4 第 33 项~~ **已裁决（第 32 轮）** |
| **E5 ✅ 已完成（第 31 轮）** | **暂停 / 变速 / 慢动作**（12.3 的核心便利功能） | 实机按键验证；注意与 `_physics_process` 驱动的时间基准一致 | ✅ 倍速档位已定（加速 1.75 / 慢动作 0.1） |
| **E6 ⚠ 大部分已完成（第 31~32 轮）** | **难度选择**：系数已集中到 `core/difficulty.gd` + `LevelData.difficulty`（✅），难度**在开局锁定**（✅ 第 32 轮），**还差"玩家在哪里选"** | 改难度 -> 首波等待与出怪预算同步变化；开局后改全局难度 -> 本局不变 | 难度选择界面的形态 |

**E4 的接入点已经就位**：`ZombieManager.zombie_reached_house` 信号（7.2 的"先问小推车、
再判失败"那条路）、`WaveDirector.report_defeat()`、`WaveDirector.finished` 信号。

**下面这张表是原任务书里的 E 阶段全表**（供对照；E1~E3 已完成，业主给定值见 8.5 / 8.7）：

| 步骤 | 目标 | 验收方式 | 开工前需确认 |
|---|---|---|---|
| **E1 ✅** | **波次数据 + 出怪队列** | headless 逐条对账 + `--verify` | 14.3 第 19 项（已确认） |
| **E2 ✅** | **波次推进判定** | headless 两种条件分别隔离构造 | 14.3 第 21 项（已确认） |
| **E3 ✅** | **出怪生成** | 实机看到成波僵尸出场 | —— |
| **E4** | **胜负判定** | headless 两种结局 | **14.4 第 33 项** |
| **E5** | **暂停 / 变速 / 慢动作** | 实机按键验证 | 可用倍速档位 |
| **E6** | **难度选择** | 改难度 -> 行为同步变化 | 难度选择界面的形态 |

**开工前仍需问清的一件**：~~失败与重试流程（14.4 第 33 项）~~ **第 32 轮已裁决**（失败不消耗
资源、玩家自选重开或退回主菜单）。
（波次默认时间与难度系数**已经在第 29 轮确认**，难度锁定规则**第 32 轮确认**，不必再问。）

**已有的接入点**（不用重新设计）：
`gameplay/battle/zombie_manager.gd`（`spawn()` / `zombie_reached_house` 信号 /
`mower_handler` 那套"先问小推车再判定失败"的流程已经就位）、
`core/data/level_data.gd`（`waves` 波次表、`wave_pacing` 波次推进参数资源、难度与阳光参数都在这；**波次推进的七个时间参数**第 63 轮起收进独立资源 `core/data/wave_pacing_data.gd`，由 `WavePacingData.resolve()` 做三级合并 —— 见设计文档 **8.5**；⚠ **第 66 轮新增** `count_armor_health_in_hurry`（bool，**关卡级**：hurry 判据是否计入僵尸防具的生命值，**缺省 false = 不计入**，缺省值由常量 `LevelData.DEFAULT_COUNT_ARMOR_HEALTH_IN_HURRY` 统一控制 —— 见设计文档 **8.2.2**）；**波次系统本身**见 `gameplay/battle/wave_spawn_queue.gd` 与 `gameplay/battle/wave_director.gd`）、
`gameplay/debug_zombie_spawner.gd`（**G4 阶段删掉**；它现在只管 `-`/`=`/`Backspace` 手动放僵尸与 `--wave-demo` / `--flag-demo` 的加速时间表 —— 正常情况下波次系统自己会出怪）。

### 其余的待办（按优先级）

| 优先级 | 事项 |
|---|---|
| 中 | **融合系统**（第 5 节 / 路线图 C 阶段）：业主把它定为"核心特色、风险前置"，但项目实际先做了 D 与 E 的前置；C1~C4 四步在 17.2 的 C 阶段那张表里 |
| 中 | **莲叶（底座层）**：数值已定（1 阳光、冷却与开局冷却同向日葵、`plant_layer = &"base"`），但业主说"水路还没有做所以莲叶可以暂时不用做" |
| 中 | **分段外观**（路线图 D7 / `segments` 字段仍在，未实现阈值切换） |
| 中 | 把 `--verify` 接进构建流程（现在手动跑）；把 `tools/check_tres_quotes.ps1` 也挂上 |
| 低 | 叶绿素、存档（F 阶段） |

**动手前请先**：读 `docs/GAME_DESIGN_DETAILED.md` 的第 2、3、16 节（字段表与既有决策）、
**16.27 / 16.28**（最近两轮）、第 17.2 节的 **E 阶段**表与第 14 节未定事项；
要改文字 / 字重 / 描边 / 颜色则先看 **`docs/STYLE_GUIDE.md`**。
若我这次没指定任务，请先问我要做哪一项。

---

（以上为交接内容。若你已读完，请先用一两句话向我确认你理解的关键约束
——尤其是"禁止 `class_name`"、"厘秒 = 1 物理步"、"绝对不要杀 PID 7160"、
"`.tres` 里禁止裸引号（用 `「」`）"、"`Dictionary.get()` 要显式标类型"这五条——
并说明你打算怎么开始 **E 阶段剩下的 E4**，然后再动手。）


## 9. 第 44 轮（2026-10-16）的补充教训与下一步

### 4.47 ★★ PowerShell 的文本管道会毁掉 UTF-8 源文件（第 44 轮）

`(Get-Content x.gd -Raw) -replace 'a','b' | Set-Content x.gd` 把
`core/content_registry.gd` 里 **136 个汉字全部写成了 `?`**，Godot 读文件时报
`Unicode parsing error: Byte 3f is not a correct continuation byte`，
而**读文件也失败了**（`read` 工具直接拒绝：invalid UTF-8）。

**结论：批量修改工程源文件一律用 Python（显式 `encoding='utf-8'` / `newline=''`）
或逐个用编辑工具；不要用 PowerShell 的文本管道改 `.gd` / `.tres` / `.csv` / `.md`。**
（PowerShell 仍然适合"跑命令、看状态、拼路径"。）

### 4.48 ★★ 静态函数里不能调 `tr()`，成员变量不能与函数同名（第 44 轮）

两个都是**解析错误**，而且都会顺着依赖链把**整个战斗场景**拖下水：

* `core/tags.gd` 第一版在 `static func display_name()` 里写了 `tr(key)` ——
  `Cannot call non-static function "tr()" from the static function`。
  静态函数里要翻译得走 `TranslationServer.translate(key)`。
* `core/data/content_order.gd` 里 `@export var plant_order` 与
  `static func plant_order()` **同名** —— 同样是解析错误。改名成
  `plant_ids_in_order()` / `zombie_ids_in_order()`。

⚠ 症状是"启动时一堆 `Compile Error: Failed to compile depended scripts`"，
而根因往往只在**一个**文件里。`--check-only --script res://<那个文件>` 能直接指出行号。

### 4.49 ★★ "镜像动画"不需要第二个参数（第 44 轮）

业主：*"预览战场时或开始游戏时，选择植物界面会按照和入场完全镜像的顺序和相同的速度退场"*。

我第一版给 `SeedSelectPanel.layout()` 加了一个 `reversed` 开关，把段号倒过来传 ——
结果**镜像变成了同序**（左段先退场）。正确做法是：**把同一个进度往回走**。
入场的窗口是 左 `[0, 0.44]`、中 `[0.28, 0.72]`、右 `[0.56, 1.0]`，于是进度从 1 走到 0 时
右段自然先退场、左段最后，而且每段窗口长度相同（速度相同）。

⚠ **自测当时没抓到它**：那条断言只问了"右段比左段更靠下"，而"更靠下"在两种映射下都能
成立（一个问的是"谁在退场"，另一个问的是"谁先退场"）。是**离屏截图**一眼看出来的。
教训：涉及"顺序"的断言必须写**明确的相对关系 + 数值量级**（例如"右段的位移 > 20 像素且
左段的位移 ≈ 0"），不能只断言"谁更大"。

### 4.50 ★ 内容的三层：在册 / 顺序 / 可用（第 44 轮）

* **在册** = `data/plants`、`data/zombies` 目录（`core/content_registry.gd` 扫描）；
* **顺序** = `data/content_order.tres`（唯一的显示顺序，卡网格 / 出怪预览 / 将来的图鉴共用）；
* **可用** = `LevelData.available_plant_list()`（在册 ∧ 已解锁 ∧ 非融合），
  关卡只写"禁用谁"（`banned_plants` / `banned_zombies`，写 **id 字符串**）。

因此第 44 轮起：**加一株植物 = 写一个 `.tres` + 在顺序表里加一行 + 补两条翻译**，
关卡文件一个字都不用动。详见 **ADDING_CONTENT.md 第 9 节**。

### 第 44 轮交付状态

| 项 | 状态 |
|---|---|
| 内容注册表 / 显示顺序 / 标签 / 解锁 / 15 株 [T] 占位植物 | ✅ 完成（`--verify` 19 项通过；自测 346 项断言 0 失败） |
| 选卡界面：滚动（滚轮 + 拖曳 + 遮罩 + 滚动条）/ 查看图鉴移预览块右下 / 开始游戏移右段底部 / 三处名字用 burbank | ✅ 完成（离屏截图逐张看过） |
| 点中间卡片不再取消携带 | ✅ 完成（`toggle_plant()` 已删除；只有"清空"与"点左侧已携带的卡槽"能取消） |
| 暂停时选卡界面不消失（只变暗 + 不可点） | ✅ 完成（截图 07 可见：面板仍在，被暂停遮罩压暗） |
| 预览战场 / 开始游戏的退场动画（镜像 + 同速） | ✅ 完成（90 厘秒；截图 06 可见右段先走） |
| 演出机位不裁切草坪（"场景一样大"） | ✅ 完成（`camera_x_bounds()`；截图 04 可见整座庭院） |
| 文字换行：不在单词内断行 + 避头尾 | ✅ 完成（`core/text_draw.gd`，57 项专项断言 0 失败 + 本轮 6 项冒烟） |
| 英文 `elite` -> `special` | ✅ 完成（`ui.seedselect.tab.special` / `no_special` 两条译文） |
| 植物伤害数字有时不显示 | ✅ 完成（**两条真根因**：外壳植物的数字算在格子中心、被这一格的名字与血条文字压住；`Planting.register_external_plant()` 漏发 `planted`，于是调试演示里直接摆出来的植物**一个数字都不跳**）。自测 19 项断言 0 失败、修复前同一份自测 4 项失败。详见设计文档 **16.49**。⚠ 遗留一条**待业主决定**：调试叠层的读数缺省开着、盖住草坪右半边（植物与僵尸一视同仁），临时按 `F1` 规避 |

### 下一步（接手的人从这里开始）

1. **迷雾本体**还没做（`fog_layer` 是空容器，只有调试视图把那一带涂成深紫）——
   第 43/44 轮的"开场名单僵尸在迷雾区里、正式开始游戏时被瞬间收掉"这条链已经就位，
   往 `fog_layer` 里放图形即可，不需要改任何调用方。
2. **图鉴**：业主第 44 轮明确"内容的显示顺序也决定着将来图鉴里植物和僵尸被展示的顺序"——
   现在那份顺序在 `data/content_order.tres`，图鉴直接用 `ContentRegistry.plants()`
   / `zombies()` 就是对的顺序。
3. **解锁系统**：`PlayerProfile.unlocked_plants` 的接口已经就位（空 = 全部已解锁）。
   ⚠ 从"空"变成"非空"的那一次会静默锁掉其余所有植物，因此第一次做解锁时应当先
   `unlock_all_plants()` 再逐个写（见该字段的注释）。
4. 老话题：植物的悬停简介（`SHOW_PLANT_INFO = false`）、E4 的胜负与存档收尾。


### 4.51 ★ 离屏探针的三条"会骗过你"的坑（第 44 轮）

排查"伤害数字有时不显示"时，三条坑都得出过**错误结论**，记下来：

1. **用 1 倍渲染看世界里的 UI 会失真**：伤害数字的字号 = `round(14 / 屏幕倍数)`
   （`battle_ui._scaled_font_size()`），4 倍下只有 **4 虚拟像素**；SubViewport 按 1 倍渲染
   得到的是"字号 14、又大又清楚"的假象 —— 于是"数字到底有没有画出来"这个判断从一开始就错了。
   **探针必须按真实显示配置渲染**（1920×1080 窗口 + 480×270 基准画布 + 整数拉伸）。
2. **等待"游戏真正开始"不能用空闲帧、也不能只看某一个节点**：
   1 物理步 = 1 厘秒，空闲帧速率与它无关（等 200 空闲帧可能只推进 120 厘秒，`READY/SET/PLANT`
   的红色大字还盖在画面正中）；而 `ready_set_plant` 在某些时序下**一开始就是 null**。
   正确判据是 `battle.prebattle_active()` 变 false —— 否则游戏停在 `prebattle`，
   `_tick_cs()` 整个不推进，你会把"根本没在跑"误判成"功能没实现"。
3. **8 位量化会让"淡出尾部"两张图一个像素都不差**：A/B 对比只取"年龄 <= 100 的**不透明帧**"
   （业主的规格是"先 1 秒不透明、再 1 秒淡出"），否则会拿到一堆**假阳性**。

⚠ 另外：**"有时"要用负向对照钉住**。这一轮的自测里有一条专门断言"**旧写法**算出来的位置
确实落在血条那一叠里" —— 它在修复前**必须失败**（实测 4 项失败），否则那条断言证明不了任何事。


## 10. 第 45 轮（2026-10-18）的补充教训与交付状态

### 4.52 ★★ "动画在跑"与"动画跑完了"是两个状态，不能拿后者当绘制判据（第 45 轮真 bug）

业主：*"再次点击「预览战场」以回到选卡界面时，三个板块的动画没有和预期一样正常回来。"*

根因：`ui/seed_select_panel.gd` 的 `_draw()` 第一行是 `if _collapsed: return`。而
`_collapsed` 的语义是"**动画已经跑完、完全在屏外**"（`set_collapsed(true)` 才设，滑回 0 才清），
它在"滑回来"的**整段**里都是 true → 重新进场时**父控件一个像素都不画**（三段底板 / 卡槽 /
页签 / 预览块 / 开始按钮全没了），只有三个子 `CanvasItem` 在画。

修法：绘制判据改成**连续量** —— `draws_content() = (_slide < 1.0)`；`_collapsed` 的语义保持不变
（第 44 轮自测依赖"滑到 0 才落定"）。

教训：凡是"全局可见性 / 已落定"的布尔标志，在**动画中间态**都会给出错误答案。
**绘制 / 命中用进度，落定用标志** —— 两件事分开写。

### 4.53 ★★ 融合 = "消耗 A 的卡 + 原地变形 B"，而 **B 不算死亡**

业主第 45 轮的规格里最容易写错的一条是：*"B 的类似于土豆地雷、冰冻生菜这种的死亡效果
不会触发"*。落地要点（都在 `gameplay/battle/planting.gd` / `plant.gd`）：

* **三个落点**：`plantability()`（融合时**不能**报"格子已占"）→ `plant()`（判定 + 扣账 +
  变形）→ `fusion_preview()`（"这一次种植在这一格会不会融合"的**唯一**判定）。
  配方与"产物能不能用"的判断在 `core/fusion.gd`；**种植层不查配方表**。
* **扣账顺序**：先按普通种植的同一套顺序扣 A 的阳光 / 叶绿素 / 冷却 / 次数，**再**变形
  （两步之间没有任何可失败点，因此不会出现"扣了但没融合"）。C 不扣任何东西。
* **B 的退场必须绕开 `_die()`**：走 `Plant.leave_scene_as_fusion_material()` ——
  不发 `died`、不结算亡语、不碰 `deathrattle_done`；格位由种植管理器手工摘除。
* **C 必须补发 `planted` 信号**：否则第 44 轮那条"绕过种植流程生成的植物挨打不跳伤害数字"
  的老 bug 会原样复发（C 的 `setup()` 是全新的，`_plants` / 格位 / `damaged` 接线都要补）。
* `plant()` 的返回值语义要写清：**返回"真的种到场上的那一株"**（融合时是新的 C），
  因为卡槽 UI 靠"非 null"才取消选中。

### 4.54 ★ 倍速这类"同比例"需求，用**派生**常量而不是第二个数字（第 45 轮）

业主：*"我希望将其速度变为现在的 2 倍"*。正确写法是把退场/重新进场的时长写成
`PANEL_SLIDE_CS := PAN_LEFT_CS / 2`（入场时间轴仍用 `PAN_LEFT_CS`），而不是"入场 90、
退场也写 45" —— 后者一旦业主再调整入场时长，两条线就会悄悄分叉。
同理，"退场与重新进场速度相同"仍然由**同一个常量**保证。

### 4.55 ★ 实现正确 ≠ 默认配置下看得见：先量几何（第 45 轮）

"开始游戏"的 1.5 秒过渡里有"镜头移回正式机位"，机制与单元断言（注入非零起点、逐厘秒
`_ease`）全部正确，但**默认 480×270 + 第 1 关下 `select_position == gameplay_position`**
（镜头夹取余量只有 ±32 像素）—— 过渡的镜头段是 **0 位移**。同样地，"预览战场"的镜头平移
在默认分辨率下也一直是 0。

教训：功能"做完了"与"在业主默认配置下看得出来"是两件事。**先算默认几何**，若发现退化，
如实报告并给出可选方案（本轮登记为设计文档 14.4 第 57 项），不要假装它动了。

### 4.56 ★ 负面对照的临时数据要在**最终门禁之前**清干净（第 45 轮）

为了证明 `--verify` 的新检查有效，本轮在 `data/fusion_recipes/` 里临时放过三种坏配方
（拼错 id / 重复启用 / 旧 `ExtResource` 写法），跑完各自删掉。⚠ 这些文件**如果没删**，
最终 `--verify` 就会在别人的工作区里报警 —— 而且看起来像是真实数据坏了。
结论：**最终门禁（`--verify` / 冒烟 / check-only）必须在"清理临时数据之后"再完整跑一遍**。

### 第 45 轮交付状态

| 项 | 状态 |
|---|---|
| 植物融合种植（3 条配方：snowpea / repeater / tallnut） | ✅ 完成（`core/fusion.gd` + `FusionRecipe` id 化 + `Planting` 三处落点 + `Plant.leave_scene_as_fusion_material()`；`--verify` 20 项；集成自测 162 断言 / 0 失败） |
| 选卡界面"重新进场不回来" | ✅ 完成（真根因 = 绘制判据用了 `_collapsed`；改成 `draws_content()`；截图 02 三段都在） |
| 退场 / 重新进场 2 倍速（最初入场不变） | ✅ 完成（`PANEL_SLIDE_CS = PAN_LEFT_CS / 2` = 45 厘秒；镜像顺序逐帧偏差 0.0000 px） |
| "开始游戏"确认后的 1~2 秒可跳过过渡 | ✅ 完成（`PHASE_STARTING` / 1.5 秒；面板滑走 -> 镜头回位 + 名单僵尸淡出 -> 才播 READY；真实流程自测 33 断言 / 0 失败） |
| 4 个横幅的样式可按语言指定 + 英文大波横幅缩小 | ✅ 完成（`per_locale` 机制；英文 `wave` 28 -> 24，实测宽 432 -> 370） |
| 坚果墙 / 高坚果 10 点穿刺防御 | ✅ 完成（纯数据 `defenses = {puncturing: 10}`；僵尸一口 50 穿刺 -> 实际 40） |
| 顺带：两株新植物翻译键 / 5 个新标签 / `_pumpkin_demo()` 过时假设 | ✅ 完成（`--verify` 的 10 条未预定义标签警告与 4 条缺翻译问题清零） |

### 下一步（接手的人从这里开始）

1. **迷雾本体**还没做（老话题；过渡做完之后"名单僵尸淡出后收掉"已经比原来自然）。
2. **融合的"同一对原料多产物 + 图鉴启用哪一种"**：数据形状已允许，唯一扩展点是
   `core/fusion.gd::result_for()` 的候选选择段（业主明确"先不做、尽量别设计这种东西"）。
3. **图鉴**：显示顺序在 `data/content_order.tres`，`ContentRegistry.plants()` / `zombies()`
   就是正确顺序；融合配方也可以作为图鉴的一类条目（`Fusion.all_recipes()`）。
4. **选卡机位是否要真的动**（设计文档 14.4 第 57 项）：默认几何下"选卡 == 正式机位"，
   预览 / 开始时的镜头运镜看不见。
5. 老话题：植物悬停简介（`SHOW_PLANT_INFO = false`）、调试叠层与伤害数字的遮挡
   （业主说"等确定移除调试模式后再移除"，14.4 第 53 项）、E4 的胜负与存档收尾。

## 11. 第 47 轮（2026-10-18）的补充教训与交付状态

> 第 46 轮是"暂停界面的设置面板也有游戏选项页"的小改（规则见设计文档 **11.8.2** 与 **16.51**），
> 本节只记第 47 轮 —— 业主这一轮给了 **4 件事**：预制爆炸范围 + 子弹占位形状与竹笋火箭弹 +
> 击退 + 选卡左列直接复用战斗 UI。

### 4.57 ★★ "预制数据 + 显式覆盖"的合并**只能有一处**（第 47 轮）

业主：*"把所有爆炸都改为使用「预制爆炸范围」，但同时爆炸也应当支持像现在这样通过显式设置
来自定义范围。"* 落地时唯一正确的形状是：

* 数据类只装"这一层真正共享的东西"（`ExplosionRange` = 几何 + 波及行，**不含**中心 / 伤害 /
  伤害类型 / 效果）；
* 合并规则写进**一个函数**：`core/effects.gd::resolved_range(spec)`（预制范围提供缺省 ->
  spec 显式字段逐项覆盖 -> 旧字段 `same_row_only` 兼容）；
* **触发判定与结算都从它取几何**（`Plant.is_enemy_in_effect_range()` 与
  `resolve_explosion()`）—— 第 17 轮踩过"引爆了却没打到"的坑，根因就是两处各算一套。

⚠ 反过来做（每个调用点自己 merge）一定会分叉。`--verify` 的爆炸校验也**调用同一个函数**
取几何，于是"自检"与"运行时"不可能不一致。

### 4.58 ★★ 数据表示从数字改成字符串之后，**所有 `int(...)` 转换点都要重搜一遍**（第 47 轮）

`Plant._spec_reaches_enemy()` 里有一行从第 17 轮留下来的
`Effects.select_targets(int(footprint["shape"]), ...)`。形状自第 28 轮起改成字符串记号，
于是 `int(&"circle") = 0`，而 0 又被归一成"矩形" —— **圆形爆炸的触发判定一直按矩形算**，
从第 28 轮到第 46 轮没有任何症状（唯一圆形爆炸是"种下即引爆"的樱桃炸弹，走不到触发几何）。

教训：**改数据表示（枚举 -> 字符串）时，除了改字段与常量，还要 grep 所有"把值当另一种类型用"
的地方**（`int(` / `float(` / `str(` / 字符串比较）。这类 bug 不会崩、不会 log，只会让某条
分支永远走另一条路。

### 4.59 ★★ "直接复用同一个组件"要给它一个**模式**，不是复制一份画法（第 47 轮）

业主：*"直接使用和实际进入关卡时的同一个卡槽和阳光（同一批节点、同一套外观/位置/行为）"*。
落地形状：

* `SeedPack` / `SunHud` / `PlantFoodHud` 各加一个**只服务于关卡开始之前**的模式
  （显示名单 / 点卡 = 请求移除 / 临时停靠 / 逐卡错峰 / 滑动量），**正式战斗的缺省值不变**；
  位置常量仍然只有组件自己知道（`LevelIntro` 与面板**一行坐标都不写**）。
* 面板的 `z_index` 必须**低于**真实 UI（`PANEL_Z_INDEX = -1`）：它画一块全屏遮罩 + 三段底板，
  在上面就会把左侧那 15% 整块盖住 —— 玩家看到的会是"仿制品"，而不是同一批节点。
* **面板铺满整屏 + `MOUSE_FILTER_STOP` 会吃掉左列的点击**（GUI 只把事件交给最上面那棵树）。
  解法不是把面板改成 `IGNORE`（那样中间 / 右侧的点击也会漏），而是走既有的
  "`Battle._input` -> `LevelIntro.handle_screen_click()`"转发（与"预览战场"按钮 / 铲子 /
  叶绿素 HUD 同一套）。
* "**局前模式只由演出层写入**"：`_prepare_prebattle_hidden()` / `_begin_prebattle_left()` /
  `_end_prebattle_left()` 是唯一写入点，组件不认识"现在是不是局前"。

### 4.60 ★ "逐卡错峰"的终点必须**精确钉到 1.0**（第 47 轮）

逐卡错峰的进度是浮点累加（`1/26` 这类步长），最后一步不一定恰好到 1.0；而这条需求的不变量
是"**战斗开始那一刻四件 UI 与正式战斗逐像素一致**"。因此 `set_prebattle_reveal()` /
`set_prebattle_slide()` 都用**精确比较**（`==`）而不是 `is_equal_approx`，并在越界时显式
`= 1.0`。`is_equal_approx` 会把约 1e-5 的残量判等，于是"收尾设回 1.0"被跳过，屏幕上留下
不到 1 像素但**确实存在**的偏移 —— 肉眼看不见，不变量已经破了。

### 4.61 ★ 要给"可叠加的位移"，用**账本**而不是"一个速度 + 一个计时器"（第 47 轮）

业主：*"击退效果可以叠加。"* 如果实体上只放 `knockback_velocity` / `knockback_left_cs` 两个
字段，后一次击退必然覆盖前一次。正确形状是 `core/knockback.gd` 的**列表**：每条各走各的进度，
`tick()` 返回本步位移之和；"匀速 + 最后一步走精确余额"也在同一次 `tick()` 里保证
（自测能写 `4 步累计 == 8.0` 的等号）。同理，**击退是外力**，要放在 `can_act()` 判断之外 ——
冻结中的僵尸照样会被推走。

### 第 47 轮交付状态

| 项 | 状态 |
|---|---|
| 预制爆炸范围（六份：土豆地雷 / 樱桃炸弹 / 末日菇 / 行 / 列 / 全屏） | ✅ 完成（`core/data/explosion_range.gd` + `core/explosion_ranges.gd` + `data/explosions/*.tres`；`Effects.resolved_range()` 是唯一合并点；行波及 `same/adjacent/any`） |
| 现有爆炸改用预制范围（土豆地雷 / 冰冻生菜 / 樱桃炸弹） | ✅ 完成（前两者 `range = potatomine`；樱桃炸弹 `range = cherrybomb`，半径 48→50、显式 adjacent、`contact_by_overlap = false` 保持） |
| 爆炸仍支持显式自定义范围 | ✅ 完成（显式 `shape/width_px/height_px/radius_px/row_scope` 逐项覆盖；旧 `same_row_only` 仍认） |
| 子弹占位形状（豌豆/冰豌豆=圆、卷心菜=矩形、星星=五角星自转、竹笋=笋形） | ✅ 完成（`BulletData.shape` + `PlaceholderVisual` 四分支；星星 1.5 度/厘秒；竹笋朝速度方向） |
| 竹筒炮手的竹笋火箭弹 | ✅ 完成（`bamboo_rocket.tres`：100 穿刺 + `potatomine` 范围 50 爆炸 + 40ms/8px 击退；`bambooshoots.tres` 换弹 + 描述更新） |
| 击退函数（方向必填 / 距离缺省 0 / 耗时缺省 0 = 瞬时 / 可叠加） | ✅ 完成（`core/knockback.gd` + `Zombie.apply_knockback()`；爆炸 spec 的 `knockbacks` + `&"travel"` 解析） |
| 选卡左上角阳光 + 左侧卡槽 = 战斗同款组件 | ✅ 完成（`Battle.sun_hud` / `seed_pack` / `special_pack` / `plant_food_hud` 同一批节点；面板不再自绘左列） |
| 预览战场 / 开始游戏时左列不滑走 | ✅ 完成（面板只滑中/右段；截图 05 可见） |
| 奇兵页开始游戏时左列换回常规卡槽 + 阳光 | ✅ 完成（`PHASE_STARTING` 里自动换回；`_start_now()` 前四件 UI 精确回正式坐标） |
| 页签切换的依序错峰动画 | ✅ 完成（旧列逐卡滑出 -> 新列逐卡滑入；20 + 26 厘秒；可打断；截图 02/03） |
| 验证 | ✅ Lead 集成自测 **99 断言 / 0 失败**；三个 teammate 73 / 102 / 123 断言全过；`--verify` **21 项**；`--check-only` 15 脚本；`check_tres_quotes.ps1` OK；冒烟 0 SCRIPT ERROR；离屏截图 8 张逐张看过 |

### 下一步（接手的人从这里开始）

1. **末日菇的爆炸**（设计文档 14.4 第 58 项）：范围已备好，只差亡语数据与业主给的数值。
2. **竹笋火箭弹 / 子弹形状的视觉参数**（14.4 第 60 项）：业主说"你决定"，实机可能还要微调
   （星星转速、竹笋胖瘦、面积）。
3. **击退的竖直分量**（14.4 第 59 项）：没有内容使用，且"竖直位移与行"的关系未定义。
4. **选卡阶段要不要看到阳光 HUD 的调试读数**（14.4 第 61 项）：现在为了不横穿预览块而临时收起。
5. 老话题：迷雾本体、融合"多产物 + 图鉴启用"、图鉴、选卡机位是否真的动（14.4 第 57 项）、
   植物悬停简介（`SHOW_PLANT_INFO = false`）、调试叠层与伤害数字的遮挡（14.4 第 53 项）。

## 12. 第 49 轮（2026-10-19）的交付状态

> 业主这一轮给了 **5 件事**：**状态英文更名 condition / 新状态 buttered / 玉米投手 /
> 黄油毛茛 / 启动参数的清点与成文**。设计记录见设计文档 **16.54**，状态系统的规则见 **3.9**；
> 本轮的工程教训见下面的 **4.62 ~ 4.67**（与第 9~11 节同一种写法：先记教训，再列交付与下一步）。

### 4.62 ★★ 更名"状态"要**四层一起改**；`.tres` 里的旧键会被**静默忽略**（第 49 轮）

业主这一轮要求把实体"状态"的英文从 `status` 统一改成 **condition**（中文说法不变）。
"改名"看起来最安全，实际有四层，漏掉任何一层都**不会有任何报错**：

| 层 | 旧 -> 新 |
|---|---|
| 文件 / 类 | `core/entity_status.gd` -> `core/entity_condition.gd`；`EntityStatus` -> `EntityCondition` |
| 实体 API | `Plant/Zombie.status` -> `.conditions`；`apply_status(es)` -> `apply_condition(s)`；`has_status` -> `has_condition`；`_refresh_status_visual` -> `_refresh_condition_visual` |
| 数据与效应 | `.tres` 的键 `statuses` -> `conditions`；命中效应类型 `status` -> `condition`；`on_hit_statuses` -> `on_hit_conditions`；`status_effects()` -> `condition_effects()` |
| 文档 | 本文件 / 设计文档 / `ADDING_CONTENT.md` / `STYLE_GUIDE.md` 一起改（见第 0 节） |

**后果**：`.tres` 里的旧键**不会报错** —— 引擎只认 `@export` 声明的属性名，
`statuses = [...]` 那一行被**静默忽略**，于是"这场爆炸本该冻结 6 秒"变成"一个状态都不给"，
屏幕上一句提示都没有（与 4.1 的裸引号、4.18 的漏逗号同一族）。

✅ **正确做法**：更名与**负向拦截**在**同一轮**做 —— `tools/verify_data.gd` 里为
"命中效应类型写成 `status`"与"爆炸里写了 `statuses`"各加一条**明确报错**（指出新名字与后果），
并**当场把错误改回去验一次**（`--verify` 必须真的报出来）。更名完再 grep 一遍旧标识符，
应当是 **0**（`status` 作为英文普通词可以留）。

### 4.63 ★★ "同一种效果 = 同一个分支"：buttered 与 frozen 共用三个倍率函数（第 49 轮）

业主：*"buttered 状态和冻结状态的影响是一样的……区别是火焰伤害不会移除 buttered 状态。"*
落地时最省事、也最不容易分叉的形状是：

* `core/entity_condition.gd` 的 **`can_act()` / `attack_interval_multiplier()` /
  `move_speed_multiplier()` / `production_multiplier()` 里把 `has(FROZEN) or has(BUTTERED)`
  写在同一个条件里** —— 改冻结的规则，黄油糊脸自动跟上；
* **不**给 buttered 新增一套独立常量（`BUTTERED_MOVE_MULTIPLIER` 之类）。那会制造
  "看起来可以分开调、其实业主说必须一样"的**假入口**，而且两套分支迟早会分叉；
* 唯一**有意分家**的东西是"解除条件"：`REMOVED_BY_DAMAGE_TYPES` 里 `CHILLED` / `FROZEN`
  怕火焰，而 **`BUTTERED` 不在这张表里** —— 这就是两者唯一的差别；
* 外观是另一件事：`PlaceholderVisual.buttered` + `butter_face_side` 只回答
  "现在有没有黄油、画在脸的哪一边"，由实体的 `_refresh_condition_visual()` 同步
  （植物居中、僵尸的"脸"在朝向那一侧）。

⚠ 顺带记住：**"行为规则共用"与"外观数据各自表达"是两件事**，不要为了共用分支把长相也塞进去。

### 4.64 ★★ 新增伤害来源种类要同时改**两处清单**，并想清"非全身防具是否陪本体掉血"（第 49 轮）

黄油毛茛的反击要求"绕过所有不是防护全身的防具，只有防护全身的防具才能尝试吸收伤害"。
这不是 `SOURCE_AREA`（范围效应），而是一种新的来源：**`Damage.SOURCE_DIRECT`** +
工厂 `Damage.direct_source()`。

✅ **要改两处**（漏一处都会静默走错分支）：
1. `core/damage.gd`：`SOURCE_*` 常量、`SOURCE_KINDS` 清单、`direct_source()` 工厂。
   `kind_of()` **只认清单里的种类**，写漏了会被当成"来源不明" = **全部**防具参与承伤；
2. `gameplay/entities/zombie.gd` 的 `_armor_absorbs()`：先判来源种类，再判方向。

**关键差别（最容易写错）**：

* `SOURCE_AREA`：非全身防具**不参与承伤，但会"陪本体掉血"** —— `bystanders` 那段
  只在 `Damage.is_area(source)` 为真时才填充；
* `SOURCE_DIRECT`：非全身防具**完全不参与** —— 不替本体挡、**也不陪本体掉血**。
  写成 area 会让铁门 / 报纸这类防具莫名其妙跟着掉血；写成"有方向的攻击"则会让
  "绕过所有不是防护全身的防具"这条规则直接失效。

⚠ 新增种类时还要保住"**来源不明（null）= 全部防具参与承伤**"这条兼容路径：
所有不传 `source` 的老调用方与自测因此逐字不变。

### 4.65 ★★ "每次发射有概率换子弹"要收成**一个纯函数**，判定尺寸取两者较大（第 49 轮）

玉米投手 = 卷心菜投手 + "每次发射有 25% 改成黄油"。这类随机的唯一正确形状是
**一个纯函数**：`PlantData.bullet_for_shot(roll)` ——

* `roll` 由行为模块**每次发射现掷**（`randf()`），平射（`_fire()`）与投掷（`_fire_lobbed()`）
  都调它，因此"一轮里第 1 颗黄油、第 2 颗玉米粒"也是可能的；
* 没有配置 `alternate_bullet` / `alternate_chance` 时原样返回 `bullet()`，
  **既有植物逐字不变**；概率与子弹都从 `projectile_attack` 读，数据只写一次。

⚠ **判定尺寸要取两者较大**：`projectile_attack._bullet_half_size()` 读 `bullet()` 与
`alternate_bullet()` 的体型并取 `max`。否则会出现"**判定说打不到、其实换了大子弹能打到**"
（或相反）的错位 —— 而且只在掷到那一发时偶发，几乎不可能靠试玩抓到。

✅ `--verify` 还要拦两种只写一半的配置（都是**静默失效**）：只写 `alternate_bullet`
不写概率、只写概率不写子弹；另外概率写 25（想写 25%）会被运行时夹到 1.0 = **每发都是黄油**。

### 4.66 ★★ "被啃时触发"的通用钩子：`take_eaten(source = null)` + 可选的 `on_eaten(source)`（第 49 轮）

僵尸啃植物早就有一条"植物被啃了就做点什么"的路（冰冻生菜的亡语），但那条路**不知道是谁咬的**。
黄油毛茛的反击必须瞄准**这只**僵尸，于是要把"谁"传进去 —— 正确形状是：

1. `Zombie._eat()` 里**先结算这一口伤害**，植物还活着时才调 `_take_eaten_reaction(self)`
   （"这一口有没有啃死我"由调用方的顺序保证，`take_eaten()` 里的 `is_alive()` 只是防御）；
2. `Plant.take_eaten(source = null)`：**默认参数保持向后兼容**，先走原来的
   `request_pre_cast()`（亡语那条老路），再把 `source` 转给**每个实现了 `on_eaten()` 的行为模块**
   —— 与 `tick()` 同一套"有这个方法就调"的约定；
3. 新反击 = 新增 `gameplay/plant_behaviors/counter_on_bite.gd` + 数据里写开关 +
   `bite_counter_bullet` / `bite_counter_cooldown_cs`，**`Plant` 的分派表一行都不用改**。

⚠ 行为模块里仍要判"还活着 / 能行动 / 冷却到了"，并且**冷却只在能行动时倒数** ——
否则被冻住的黄油毛茛会在冻结期间悄悄把冷却走完，解冻后立刻连发。

### 4.67 ★★ 滑板小鬼的"状态期间不能跳"来自**唯一闸门** `EntityCondition.can_act()`（第 49 轮）

业主问"冻结 / 黄油糊脸期间滑板小鬼还能起跳吗"。查代码的答案是：**不能**，而且不需要新代码 ——
`Zombie.advance()` 只在 `can_act(conditions)` 为真时才调 `_tick_behavior()`，而滑板的三段状态机
（`SKATE_RIDING` -> `SKATE_JUMPING` -> `SKATE_RECOVERY`）**整段**都在 `_tick_behavior()` 里。于是：

* 冻结 / buttered：不能起跳，也不移动、不啃食；
* **跳到一半**被冻住 / 糊脸：跳跃推进被暂停，位置**停在原地**；解冻后从原进度继续；
* 不要写第二套"冻结时禁止跳跃"的判据 —— 那会与 `can_act()` 分叉（业主改规则时只改一处）。

第 49 轮**没有改滑板代码**，只补了回归断言（冻结 / buttered 时仍是 `SKATE_RIDING` 且 x 不变；
跳跃中冻结 -> 进度保留）。教训：**"某个状态的规则"只允许有一个读取入口**，
查问题时先找那个入口，而不是再加一个 `if`。

### 第 49 轮交付状态

| 项 | 状态 |
|---|---|
| 实体状态英文更名 condition（文件 / 标识符 / 数据键 / 效应类型） | ✅ 完成（`core/entity_status.gd` -> `core/entity_condition.gd`；`Plant` / `Zombie` 的 API 全部改名；`.tres` 的 `statuses` -> `conditions`、效应类型 `status` -> `condition`；`--verify` 新增两条**负向拦截**（旧 `statuses` 键 / 旧 `status` token 会明确报错）。代码里现在只剩这两条"旧名 -> 报错"的拦截本身；实体、行为、数据里旧标识符 = 0） |
| `buttered`（黄油糊脸）状态 | ✅ 完成（`EntityCondition.BUTTERED`；与冻结共用 `can_act()` 与三个倍率分支，只有**解除表**分家（火焰不解除）；占位图形在"面部"画 `#f8e8aa` 黄油，植物居中 / 僵尸朝向前方。自测含"火焰后仍在""与寒冷共存""真实物理步倒数""到期标记消失"） |
| 玉米投手 `kernelpult` | ✅ 完成（`data/plants/kernelpult.tres`：投掷 / 300 厘秒 / 只打自己这一行 / 预判 / 阳光 3；`alternate_bullet = butter` + `alternate_chance = 0.25`；平射与投掷共用 `PlantData.bullet_for_shot(roll)`；`--verify` 检查"两者成对、概率 0~1、两颗弹都有伤害"） |
| 黄油毛茛 `buttercup` | ✅ 完成（`behaviors = [counter_on_bite]` + `bite_counter_bullet = butter` + `bite_counter_cooldown_cs = 150`；`Zombie._eat()` -> `Plant.take_eaten(self)` -> 行为模块 `on_eaten(source)`；瞬间命中、`Damage.SOURCE_DIRECT`；冻结 / buttered 期间不反击且冷却冻结） |
| `kernel.tres` / `butter.tres` | ✅ 完成（玉米粒 20 钝击 / 5×5 / `rect`；黄油 50 钝击 / 8×10 / `rect` + `{"type": "condition", "condition": &"buttered", "duration_cs": 600, "skip_if_armor_absorbed": true}`；两株新植物登记进 `data/content_order.tres`） |
| `docs/LAUNCH_ARGUMENTS.md` | ✅ 完成（35 项启动参数：引擎参数 / 游戏参数 / 工具脚本；含优先级与互斥表、速查表。第 5 节旧清单漏掉的 7 个参数已补上：`--demo-plant` / `--stage-demo-slow` / `--spawn-samples` / `--difficulty` / `--wait-intro` / `--spawn-zombie=ID` / `--round43-demo`） |
| 根目录 `probe*` 搬进 `probes/` | ✅ 完成（`probe_damage` / `probe43` / `probe44` / `probe45` / `probe47`；`.import` 缓存删除后由 `--import` 重建；本轮的新图在 `probes/round49_butter_visual.png`） |
| 滑板小鬼的"状态期间不能跳 / 跳跃中暂停"检查 | ✅ 结论已确认（唯一闸门 `EntityCondition.can_act()`；**本轮没有改滑板代码**，只加回归断言：冻结 / buttered 时仍在 `SKATE_RIDING` 且 x 不变；跳跃中冻结 -> 进度保留、解冻后继续） |
| 验证 | ✅ `-- --verify` **21 项通过**；临时自测 `verify_round49.gd` **144 项断言** + 真实 Battle 集成自测 `verify_round49_battle.gd` **16 项断言**，全部 0 失败（两份都收尾删除）；离屏渲染探针（**必须 GUI 版 exe**）确认植物黄油 bbox 居中、僵尸黄油在朝向左半侧，玉米粒与黄油色块像素数正常；**最终门禁**：`--check-only` 96 个脚本 0 问题、`check_tres_quotes.ps1` 66 份 0 问题、`probes/probe_damage/verify_damage_numbers.gd` 在新路径下 19 项断言全过 |

### 下一步（接手的人从这里开始）

1. **实机验收黄油毛茛 / 玉米投手的手感与视觉**（最重要的一件，尤其**黄油糊脸**的观感）：
   第 1 关默认可以带全部在册植物 —— 在选卡界面的植物网格里翻到 `kernelpult` / `buttercup`
   带上它们，让僵尸去啃黄油毛茛，看"黄油反击 -> 僵尸脸上出现黄油 -> 僵尸停住"这条链。
   ⚠ 本轮**没有专用演示开关**，所以别指望 `--spawn-samples` / `--stage-demo` 直接摆出它们。
2. **待业主裁：黄油毛茛的数值**仍沿用第 44 轮的**占位数据**（1 阳光 / 750 生命 / `slow` 冷却 /
   开局进度 0.5）—— 本轮业主只给了**行为规格 + 反击冷却 150 厘秒**，这些基础数值没有改。
3. **待业主裁：黄油视觉目前是占位色块**（`#f8e8aa` 的一块矩形，植物居中、僵尸朝向前方），
   真实美术是路线图 G1；黄油块的位置 / 大小 / 颜色都是 `gameplay/placeholder_visual.gd` 顶部的
   `BUTTER_*` 常量（`_draw_butter_patch()` 一处画）。
4. **待业主裁：要不要给这两株新植物加专用演示开关 / 图鉴条目** —— 现在验收只能走"选卡界面带上它们"
   这条路；如果业主希望"一条命令就能看效果"，下一个演示开关可以照 `--round43-demo` 的形状加。
5. **图鉴**（老话题）：显示顺序已经在 `data/content_order.tres`（新植物也登记好了），
   图鉴直接用 `ContentRegistry.plants()` / `zombies()` 就是正确顺序。
6. **迷雾本体 / 选关界面**（老话题）：`fog_layer` 仍是空容器（往里面放图形即可，不必改调用方）；
   选关仍是 `ui.menu.level_select_soon` 的如实提示。
7. 其余老话题：融合"多产物 + 图鉴启用"、植物悬停简介（`SHOW_PLANT_INFO = false`）、
   调试叠层与伤害数字的遮挡（14.4 第 53 项）。

---

## 13. 第 50 轮（2026-10-19）的交付状态

> 业主：*"目前，这个项目中，只有一个植物（豌豆射手，peashooter）的叶绿素功能被实装了。
> 我希望你实现一部分植物的叶绿素功能。"* 随后逐株给了**五份规格**（向日葵 / 坚果墙 /
> 高坚果 / 土豆地雷 / 寒冰射手）与四条通则（不能重复喂 / 周期冻结且进度保留 /
> 底色变**亮白色** / "匀速 X 次"一次不漏），并要求**先检查"正在叶绿素时间里的植物能否
> 再次被喂"**。设计记录见 **6.2.6 / 3.6.1 / 16.55**，本轮教训见 **4.68 ~ 4.72**。

### 4.68 ★★ "再加一株植物的叶绿素效果" = 数据字段 + 一个行为模块，**不要**写专用分支（第 50 轮）

这一轮要加五种效果，最省事的写法是"一株一个 `if id == ...`"，但那会让 `Plant` 变成
植物百科。实际采用的结构（也是以后加任何一株该照抄的）：

1. **效果 = `gameplay/plant_food_behaviors/<名字>.gd`**（与普通行为开关同一套约定：
   开关名 = 文件名，`PlantData.plant_food_behavior` 只是指名）；
2. **所有数值 = `PlantData` 的字段**（时长 / 关键时刻 / 齐射起点 / 颗数 / 偏移 /
   生成延迟 / 命中快慢 / 效应列表 / 产阳光时刻 / 护甲资源），代码里**没有"坚果墙专用数值"**；
3. **会被两株植物共用的逻辑必须抽出来**：寒冰射手与豌豆射手都需要"匀速射 30 颗"，
   于是射击计时被抽成 `volley_runner.gd`（RefCounted），`plant_food_volley.gd` 退化成一层壳
   —— 豌豆射手的行为因此**逐字不变**（自测有回归断言钉着）。

⚠ 三处"静默失败"要靠 `--verify` 拦（本轮已加）：选了某种效果却没给它的参数
（护甲为空 / 时刻表为空 / 效应为空）、时刻越界（`action_cs` 或齐射起点 ≥ 时长）、
行为名不在 `PlantData.PLANT_FOOD_BEHAVIOR_TOKENS` 里。
本轮负面对照：埋 5 个数据问题 -> `--verify` 报出 **6 条**（其中一个同时触发两条检查）。

### 4.69 ★★ 植物护甲 = 复用 `ArmorData` + **一条独立承伤分支**（第 50 轮）

业主说"坚果墙的护甲的机制和僵尸的全身防具是一样的"，落地时**没有**另造一个
`PlantArmorData`：仍然是一份 `ArmorData`（生命值 / 减算防御 / 免疫 / 防护方向都只有一套字段），
运行时血量放在 `Plant.PlantArmor` 实例里（与 `Zombie.ArmorInstance` 同构）。

关键差别是**承伤规则**，写在 `Plant.take_damage()` 的护甲分支，只有三句：

* **只把 `armor.data` 交给 `Damage.resolve()`** —— 业主："只有护甲的防御会生效，
  坚果墙本体的防御不和护甲的防御叠加生效"；
* **溢出不回本体** —— `armor.health -= min(结算值, 剩余)`，本体血量一行都不改；
* **排在无敌检查之后** —— 否则"叶绿素时间里护甲掉血"这种自相矛盾的状态就会存在。

⚠ **自测踩过的坑**：叶绿素时间自带 `invulnerable`，护甲测试必须**先把那 50 厘秒走完**
再打（这一条同时顺带证明了"护甲不随叶绿素时间消失"）。第一次跑时 8 条断言全灭，
不是代码 bug，而是测试忘了这条规则。

碾压：业主给的"受到碾压时改由护甲承受 1000 点钝击伤害"落成 `Plant.crush(damage = 1000)`
—— 这是本工程**第一个碾压入口**，也让第 34 轮预留的 `uncrushable` 状态**终于有了读取方**
（叶绿素时间里碾压完全无效）。⚠ 目前仍然**没有任何东西会主动调它**（谁有碾压能力是
14.4 第 35 / 68 项）。

### 4.70 ★★ 比效果窗口"活得更久"的东西不能挂在效果模块上（第 50 轮，地雷土豆）

土豆地雷的叶绿素时间只有 **75 厘秒**，而地雷土豆落地后要等 **25 秒（2500 厘秒）**才生成新地雷
—— 那时 `Plant.tick()` 早就不再推进叶绿素效果模块了，甚至**那株土豆地雷可能已经死了**
（业主的规格里没有"植物死了就不生成"这个条件）。

因此地雷土豆**自己就是那个计时器**：落地后不销毁、隐藏起来继续倒数，由
`ProjectileManager.register_extra()` 逐厘秒推进（它顺带获得"随草坪平移 + 清场时清掉"）。
它是 `gameplay/entities/tossed_object.gd`，**不是 `Projectile`**（业主明确"不是子弹"：
没有命中判定，塞给 `Projectile` 只会逼出一个"什么都别打"的开关）。

教训：**任何"延迟远大于效果窗口"的后果，都要有自己的生命周期载体**，
不要指望触发它的模块还活着。生成新植物走新增的 `Planting.spawn_free_plant()`
（不扣资源 / 不进冷却 / 不计次数，但仍然走同一个 `cell_accepts()` 与同一条"新植物诞生"路径）。

### 4.71 ★ 选格子这种"有判断、没节点"的逻辑写成纯函数（第 50 轮）

土豆地雷的选格子有四条规则（无僵尸 -> 最右列随机；有僵尸 -> 生命值总和最大；
并列最大 -> 最左；再并列 -> 随机），而且是全效果里唯一会出错的部分。
把它写成 `choose_target_cell(legal, zombies, rng)`（**不碰任何节点**、随机数由参数传入），
自测就能用假僵尸把四条规则逐条钉住，不需要真战斗场景，也天然可复现。
合法性判据复用**玩家种植用的同一个** `Planting.cell_accepts()`：不存在"效果能种、玩家不能种"。

### 4.72 ★★ 底色改"亮白"必须同时改文字颜色，并且走同一个去重入口（第 50 轮）

业主第 50 轮把植物本体在叶绿素时间里的颜色从"叶绿素的黄绿色"改成了**亮白色**
（第 34 轮的规格是黄绿）。只改填充色会得到**白底白字**（占位图形的名字本来就是白色）。
因此：

* 新增 `PlantTypes.PLANT_FOOD_BODY_COLOR`（白），**没有动**奇兵卡 / 数量文字的
  `PLANT_FOOD_COLOR`（黄绿）—— 两者从此是两个概念；
* 名字颜色由 `Plant._wanted_text_color()` 回答，并与填充色**一起**写在
  `_sync_armed_visual()` 里 —— 这正是第 28 轮那条教训："任何每帧可能不同的颜色都必须
  从同一个'想要的值'函数出来"，否则会被"状态变了就重写颜色"那条路悄悄覆盖。

离屏渲染探针（**必须 GUI 版 exe**）逐像素确认：常规植物 (76,242,89) 绿、叶绿素时间
纯白 (255,255,255)、地雷土豆圆心 (215,193,139) = `#d7c18b` 且有黑色描边；
图在 `probes/round50_visual.png`。

### 第 50 轮交付状态

| 项 | 状态 |
|---|---|
| 向日葵的叶绿素效果 | ✅ 75 厘秒；第 40 / 60 厘秒各产 1 阳光（`plant_food_sun` + `plant_food_sun_times_cs = [40,60]`）；**不影响**平时生产进度（叶绿素时间里 `_tick_sun_produce()` 被整块跳过，进度原样保留） |
| 坚果墙 / 高坚果的叶绿素效果 | ✅ 50 厘秒；开始即回满 + 护甲（`data/armors/{wallnut,tallnut}_plant_food.tres`：1500 / 2500 生命、穿刺减算防御 10、保护全身）；**护甲不随叶绿素时间消失**；承伤 / 溢出 / 碾压规则见 `Plant.take_damage()` 的护甲分支与 `Plant.crush()` |
| 土豆地雷的叶绿素效果 | ✅ 75 厘秒；开始即准备好；第 25 厘秒选格并扔出地雷土豆（直径 10 的圆 + 黑描边 + `#d7c18b`；弹道与投手同一套，`impact_haste = 1.25` -> 飞行 96 厘秒）；落地 2500 厘秒后在该格生成一株**立刻准备好**的新地雷（格子非法则不生成） |
| 寒冰射手的叶绿素效果 | ✅ 200 厘秒；第 25 厘秒一场"当格 + 正前方 468 像素"的**并集**矩形爆炸（`range = row` 中心右移 234；只影响同行；20 冰霜 + 冻结 200 + 寒冷 600）；第 50 厘秒起 30 颗冰豌豆（与豌豆射手共用 `volley_runner.gd`） |
| 豌豆射手的叶绿素效果 | ✅ 第 34 轮就已实装；本轮只做回归（仍然 150 厘秒 / 30 颗 / ±2 像素） |
| "正在叶绿素时间里的植物不能再次被喂" | ✅ 第 34~49 轮**结论上已成立**（先扣再退），第 50 轮提前到**候选集**：第二次喂**一个都不扣**，`plant_food_feedability()` 直接报 `no_plant_food_target`。同格两株时筛选是逐株的 |
| 叶绿素时间的底色 | ✅ 改成**亮白色**（`PlantTypes.PLANT_FOOD_BODY_COLOR`），名字在亮白底上改深色；奇兵卡 / 数量文字的叶绿素黄绿**没有变** |
| 植物护甲 / 碾压 | ✅ `Plant.PlantArmor` 实例 + `Plant.take_damage()` 护甲分支 + 两行血条 + `Plant.crush(1000)`（第一个碾压入口；`uncrushable` 首次有读取方） |
| `PlantData` 新字段 | ✅ 7 个（`plant_food_action_cs` / `volley_start_cs` / `spawn_delay_cs` / `impact_haste` / `effects` / `sun_times_cs` / `armor`）+ 5 个效果常量与 `PLANT_FOOD_BEHAVIOR_TOKENS`；`ADDING_CONTENT.md` 的字段表已重新生成 |
| 验证 | ✅ `-- --verify` **21 项通过**（负面对照：埋 5 个问题 -> 6 条全部报出）；临时自测 `verify_round50.gd` **169 项断言 / 0 失败**（提交前删除）；离屏探针 `probes/round50_visual.png`；`--check-only` **104 个脚本** 0 问题；引号门禁 **68 份** 0 问题；无头冒烟 `--wait-intro --wait-ready --quit-after-cs 800` 退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收这五株植物的叶绿素效果**（最重要的一件）。实机路径：第 1 关选卡里带上
   向日葵 / 坚果墙 / 土豆地雷 / 寒冰射手（高坚果是融合植物、不能携带，见 5.1），
   打到有叶绿素之后按 `F` 或点右侧那一行，再点它们。判的是**手感与观感**：
   30 颗冰豌豆挤在 1.5 秒里、地雷土豆的抛物线、25 秒后新地雷冒出来的时机、
   护甲只能从血条多一行看出来。
2. **待业主裁：亮白 vs 黄绿**。第 50 轮按业主原话把叶绿素时间的底色实现成**亮白**，
   而第 34 轮的原话是"和叶绿素相同的黄绿色"。若其实想要黄绿，改
   `PlantTypes.PLANT_FOOD_BODY_COLOR` 一个常量即可（卡牌颜色不受影响）。14.4 第 70 项附近有记录。
3. **待业主裁：再次喂食时护甲刷新为满**（我实现的），以及"护甲要不要有外观"、
   "谁有碾压能力"、"效果产物的地雷要不要受每关次数限制" —— 见 14.4 第 66~69 项。
4. **其它植物的叶绿素效果**：按 4.68 的形状加（数据字段 + 一个模块），
   不要改 `Plant` 的分派表；`--verify` 会拦只写一半的数据。
5. **老话题**：碾压规则、迷雾本体 / 选关界面、融合"多产物 + 图鉴启用"、
   植物悬停简介（`SHOW_PLANT_INFO = false`）、调试叠层遮挡伤害数字（14.4 第 53 项）。

---

## 14. 第 51 轮（2026-10-19）的交付状态

> 业主这一轮的三条要求都落在"**选卡左列是真实战斗 UI**"（第 47 轮的结构）上：
> *"让选卡界面左侧板块用空卡槽提示玩家拥有的常规、奇兵卡槽数量，这些空槽随选卡界面退场；
> 开局前左侧所有植物卡一律显示为可用状态（不置灰、阳光数字不变红）；并把所有植物卡及其
> 阳光 / 叶绿素消耗圆的黑色描边略微变细。"*
> 规则见设计文档 **11.9.1**，实现与实测见 **16.56**。

### 4.73 ★★ "只在某个阶段出现的东西" = 一个**判据函数**，不要散在绘制代码里（第 51 轮）

空卡槽要"选卡阶段有、开局后没有"，最省事的写法是在 `_draw()` 里加一句
`if prebattle_edit: 多画几个矩形`，然后在 `clear_prebattle()` 里再写一遍"记得别画"。
第 51 轮没有这么做，而是把"这一列画几个槽"收成一个函数：

```gdscript
func slot_count() -> int:
    if not prebattle_edit:
        return card_count()          # 战斗恒等 —— 空槽在结构上不可能存在
    return maxi(card_count(), maxi(0, slots))
```

然后 `_draw()` / `_column_size()` / `prebattle_item_count()` **全部改走它**。
好处不只是"少写两处 if"：

* **布局与绘制不可能分叉**（列高按卡槽数算，空槽不会被画出列外）；
* **错峰动画自动包含空槽**（条目数 = `slot_count() + 1`）；
* **"开局收起空槽"不需要任何代码** —— `clear_prebattle()` 只关一个 bool，
  `slot_count()` 自己就退回 `card_count()`。

⚠ 反过来（三处各写一遍 `if prebattle_edit`）一定会漏掉其中一处；这一轮的三处里
任何一处漏了，症状都是"空槽留在战斗里"或"空槽在动画中途凭空出现"。

### 4.74 ★ "局前一律可用"要抽成**可被自测直接调用**的函数（第 51 轮）

`_draw_card()` 原来把"买不起变红 / 冷却与次数盖灰"写死在三个分支里。第 51 轮抽成
`cost_text_color(data)` 与 `card_available(index)` 两个方法：绘制处只负责用它们的返回值，
自测直接调它们断言"局前恒黑 / 恒可用、开局后恢复红字"。

这条与第 47 轮的教训同源（**判据放在一个地方，绘制只是消费者**）：如果只在 `_draw()` 里
写 `if prebattle_edit: 不画遮罩`，自测只能靠"渲染一帧再看像素"，而那是既慢又脆的验证方式。

⚠ 另外别忘了**遮罩有三样**：冷却轮辐、右上角 `×N`、不可种植整卡遮罩 —— 少关一样，
玩家仍会觉得"这张卡带不了"。选卡阶段这三样都没有意义（冷却 / 次数 / 资源都还没开始记账），
`×0` 尤其会误导（看起来像"这一关已经用完了"）。

### 4.75 ★ "描边调细"要分清**哪一圈**：黑色 vs 选中态（第 51 轮）

业主说的是"**黑色**描边略微变细"。第 34 轮起选中态那圈亮黄边框**复用了 `BORDER`**，
所以直接改 `BORDER` 会把它一起改细。第 51 轮把选中态拆成 `SELECTED_BORDER = 2.0`，
`BORDER` 才降到 1.5；消耗圆另起 `CIRCLE_BORDER = 0.8`（原来是 `maxf(1.0, k)`）。

⚠ 三处细节：

1. **消耗圆要留下限**：`maxf(0.5, CIRCLE_BORDER * k)`，否则 GUI 缩放 50% 时 0.4 像素的
   描边几乎看不见；
2. **中间网格不是照抄 1.5**：`SeedSelectPanel` 的卡比卡槽卡更大，1 像素已经够重，取 **0.8**；
3. **两个文件各有一套常量**是**有意**的（它们的大小与用途不同），但注释里互相指路 ——
   以后调细/调粗时不要只改一处就以为全改了。

### 4.76 ★ `prebuilt` 为空有**两种含义**，必须用显式标记区分（第 51 轮）

`SeedPack` 的 `prebuilt` 为空既可能是"还没人设过名单"（旧入口：从关卡取前 N 张），
也可能是"玩家这一次一张都没带"（空名单）。第 47 轮起 `prebattle_edit` 让后者在**局前**
成立，但正式战斗里 `_rebuild_cards()` 仍会回退 —— 症状是"没带奇兵植物，开局后右列却
凭空出现关卡里的奇兵植物"，而且那些卡**没有冷却 / 次数账户**（`_seed_card_accounts()`
收到的是空名单），点下去会走到未定义路径。

修法：`set_carried()` 被调用过（**含空数组**）就置 `_carried_explicit = true`，
判据变成 `prebattle_edit or _carried_explicit or not prebuilt.is_empty()`。
⚠ **不要**用 `prebuilt.is_empty()` 去猜意图 —— "空"本身没有意图，只有"谁写的"才有。

### 第 51 轮交付状态

| 项 | 状态 |
|---|---|
| 左侧板块用空卡槽补足到卡槽数 | ✅ `SeedPack.slot_count()`（局前 = `maxi(card_count(), slots)`）；常规 5 / 奇兵 3 由 `LevelIntro._push_lineup_to_packs()` 从 `_slots` 传入 `set_prebattle_lineup(plants, slot_limit)` |
| 空槽随选卡界面退场 | ✅ `clear_prebattle()` 关掉 `prebattle_edit` -> `slot_count()` 退回 `card_count()`；**没有第二处"收空槽"的代码** |
| 空槽不可点 / 不占账户 | ✅ `_card_index_at()` 只认 `i < card_count()`；冷却与次数走 `global_slot()`，空槽不参与 |
| 空槽参与滑入动画 | ✅ `prebattle_item_count() = slot_count() + 1` |
| 局前阳光数字不变红 | ✅ `cost_text_color()` 在 `prebattle_edit` 时恒黑（叶绿素圆本来就恒白） |
| 局前不置灰 | ✅ `card_available()` 在 `prebattle_edit` 时恒 true；冷却轮辐 / `×N` / 不可种植遮罩都不画 |
| 开局恢复可用性规则 | ✅ `clear_prebattle()` 之后立刻走 `Planting.card_ready()` / `cooldown_ratio()` / `uses_remaining()` |
| 卡牌黑描边变细 | ✅ `BORDER` 2.0 -> **1.5**；选中态拆出 `SELECTED_BORDER = 2.0`（不受影响） |
| 消耗圆黑描边变细 | ✅ `CIRCLE_BORDER = 0.8`，`maxf(0.5, 0.8 × k)`（原来是 `maxf(1.0, k)`） |
| 中间网格卡牌 / 消耗圆描边 | ✅ `SeedSelectPanel.CARD_BORDER / CIRCLE_BORDER = 0.8`（网格卡更大，比卡槽卡更细） |
| 空名单不再回退 | ✅ `_carried_explicit`：`set_carried()`（含空数组）之后 `prebuilt` 是权威值 |
| 验证 | ✅ 临时自测 `tmp_round51.gd` **23 项断言 / 0 失败**（跑完即删）；`--check-only` 三个改动脚本通过；`-- --verify` **21 项**通过；无头冒烟 `-- --quit-after-cs 50` 退出码 0、无 `SCRIPT ERROR` |

### 下一步（接手的人从这里开始）

1. **实机验收空卡槽与描边**（最重要的一件）。实机路径：主菜单 -> 开始冒险 -> 第 1 关的
   选卡界面。判的是**观感**：常规页只带 4 株时第 5 个空槽是否明显、切到奇兵页时
   3 个空槽是否都在、空槽会不会被误认为"可点的卡"；以及所有卡牌与消耗圆的黑边是否
   "细了但不虚"（125% / 150% 界面缩放下各看一次）。
2. **待业主裁：空槽的观感**（14.4 第 71 项）—— 现在沿用第 47 轮之前面板自绘空槽的
   "近黑外框 + 灰绿内底"，与真卡同尺寸。要改成虚线框 / 加号 / 更淡只动
   `SeedPack.EMPTY_SLOT_COLOR` 与 `_draw_empty_slot()`。
3. **待业主裁：中间网格描边的比例** —— 1.0 -> 0.8 是按比例估的（网格卡比卡槽卡大）。
   若觉得仍偏粗 / 偏细，只改 `SeedSelectPanel.CARD_BORDER`，左列不受影响。
4. **老话题**：卡槽数量上限 / 两列是否共用名额（14.4 第 46 项）、碾压规则、迷雾本体 /
   选关界面、融合"多产物 + 图鉴启用"、植物悬停简介（`SHOW_PLANT_INFO = false`）、
   调试叠层遮挡伤害数字（14.4 第 53 项）。

## 15. 第 52 轮（2026-10-20）的补充教训与交付状态

> 业主给了三条修改（空卡槽随预览僵尸淡出 / 最后一波横幅让位大波横幅 / READY 前游戏不开始）
> + 一个"另一个 agent 写到一半被中断"的报错（`level_intro.gd` 第 1112 行调用了不存在的
> `_set_empty_slot_alpha()`）。规则见设计文档 **11.9.1 / 11.13.9 / 16.57**。

### 4.77 ★★ "等另一个演出结束"只能用**状态 / 信号**，不能用固定时长（第 52 轮）

最后一波横幅原来在"第一只僵尸落地"那一刻直接播，而大波横幅的动画可能还没播完 —— 业主
看到两条横幅同时出现在屏幕上。排时间轴会发现 1 倍速下两者都是 500 厘秒、**刚好前后脚**，
真正的问题是**两个计时器的口径不同**：

* 波次倒计时：`_tick_cs()` 里的厘秒，**被慢动作 / 加速倍率缩放**；
* 横幅动画：`_physics_process()`，**按真实物理帧走**（横幅自己的表现层，不该跟着游戏变速）。

于是 1.75× 加速时倒计时约 286 帧就走完、横幅还要 500 帧 → 必然重叠。修法只能是
`WaveBanner.finished` 信号 + `Battle._final_wave_pending` 状态，**等它真的退场**再进场。
⚠ 任何"给触发加一个固定延迟"的写法都会在别的倍速下出错（慢动作下时间差甚至是负的）。
同一条教训适用于所有"等某个演出 / 动画结束"的需求。

### 4.78 ★★ 半成品的典型症状：调用不存在的函数；而 `--check-only` **能**抓住它（第 52 轮）

业主报的 `_set_empty_slot_alpha(1.0)` 是另一个 agent 写到一半被中断留下的：调用方写了、
函数没写。**这类错误 `--check-only` 会当场报**（实测：`Function "_nonexistent_function()"
not found in base self`，exit code 1）—— 所以它能落盘只说明那一步没跑。

交付纪律（重申）：**每个改动的 `.gd` 都要 `--check-only`**；另外至少跑一条真实流程
（本轮的 `tmp_r52_test.gd` 就走完"选卡 -> 确认 -> 过渡 -> READY"整条链）。只跑 `--verify`
不够 —— 它只加载数据类，不加载战斗 / 界面脚本。

### 4.79 ★ "一起淡出" = **同一个缓动进度**，不是两个各自计时的动画（第 52 轮）

业主：*"空卡槽应当随着预览僵尸的淡出消失而一起淡出消失。"* 最直接的写法是给空槽也开一个
Tween / 计时器，但那会让两者在中途错开一两帧（而且各自维护终点）。正确写法与第 44 轮
"镜像动画"同源：**只算一个 `eased`**，两个东西都用它 —— 名单僵尸
`lerpf(起点, 0, eased)`、空槽 alpha `lerpf(起点, 0, eased)`。自测因此能断言"两者误差 <= 0.02"，
而不是只能靠肉眼说"看起来差不多"。

### 4.80 ★ "游戏正式开始"的判据只能有**一处**：闸门要**先拉后建**（第 52 轮）

原来 `begin_after_lineup()` 一加 `ReadySetPlant` 节点，`prebattle_active()` 就已经是 false，
`_tick_cs()` 照常推进 —— READY 的 195 厘秒里阳光进度会涨、冷却会走。修法是在 `Battle` 里加
`_ready_animation_pending`，在 `_tick_cs()` 里作为**第二道闸门**；关键是：

* **先拉闸门、再 `add_child()`**：无头 / 快速跳过时 `ReadySetPlant._ready()` 会在 `add_child()`
  里**同步**发 `finished`；先拉后建那一帧就放下了，两种路径都正确。反过来（先建后拉）会
  永远卡在"没开始"。
* **放闸门与 `wave_director.begin()` 同一帧**（`_on_ready_set_plant_finished()` 最前面）：
  业主说的是"动画播完/被跳过之后才正式开始"，因此阳光与波次应当同一刻放开。

### 第 52 轮交付状态

| 项 | 状态 |
|---|---|
| 空卡槽随右侧预览僵尸一起淡出 | ✅ `SeedPack.prebattle_empty_alpha` + `LevelIntro._set_empty_slot_alpha()`；与名单僵尸**共用同一个 `_ease(t)`**（1→0），终点精确钉 0；真卡不透明 |
| 第 1112 行 `_set_empty_slot_alpha(1.0)` 报错 | ✅ 已补函数（并改成"从实际值出发"）；`--check-only` 通过、真实流程自测全程无 SCRIPT ERROR |
| 最后一波横幅等大波横幅完全退场 | ✅ `WaveBanner.finished` + `Battle._final_wave_pending` / `_on_huge_wave_banner_finished()`；大波在播时只等待、不进场；大波未播/已退场时仍在"第一只僵尸落地"那一刻进场 |
| READY 前阳光进度不增长 / 游戏正式开始 | ✅ `Battle._ready_animation_pending` 第二道闸门：READY/SET/PLANT 期间 `_tick_cs()` 整个不推进（阳光 / 冷却 / 植物 / 波次全停），播完或被点击跳过的同一帧才放开；无头自动跳过路径也正确 |
| 验证 | ✅ 临时集成自测 `tmp_r52_test.gd`（真实 battle.tscn）**42 项断言 / 0 失败**（`-- --wait-ready`，验证动画期间冻结 + 手动跳过）与 **36 项断言 / 0 失败**（不带参数，验证无头自动跳过 READY 的路径）；`--check-only` 4 脚本通过；`-- --verify` **21 项**；`-- --quit-after-cs 500` 冒烟 0 SCRIPT ERROR；引号门禁 OK |

### 下一步（接手的人从这里开始）

1. **实机验收**：从主菜单进第 1 关，带 2~3 株常规植物 -> 确认开始游戏：
   ① 空卡槽是否与右侧预览僵尸**同步**变淡；② 大波横幅是否先完整退场、最后一波横幅
   才出现（**开加速 1.75× 再试一次**，那里是原来的重叠场景）；③ READY 播放期间阳光
   进度条是否一动不动，READY 结束 / 点击跳过后才开始涨。
2. **可选**：READY 期间是否要连 `S` / `V` / `D` / `F` 这类快捷键也屏蔽（目前只冻结玩法推进，
   跳过动画仍然是"点屏幕任意位置"）。若业主觉得"动画没播完就能切工具"不对，加一道输入闸门。
3. **可选**：大波横幅退场与最后一波横幅进场之间要不要留一个短间隔（现在是无缝衔接）。
   若要，改 `Battle._on_huge_wave_banner_finished()` 的等待常量即可。
4. 老话题：14.4 第 46 项（卡槽上限 / 名额）、第 71 项（空槽观感）、迷雾本体、选关界面、
   融合"多产物 + 图鉴启用"、植物悬停简介、调试叠层遮挡伤害数字（14.4 第 53 项）。


## 16. 第 53 轮（2026-10-20）的补充教训与交付状态

这一轮只做了一件事：**图鉴**（业主给了五张 PVZ 3: Evolved 的参考图）。下面三条是本轮踩到 /
确认的工程约定，交付状态表在最后。

### 4.81 ★★ 在子控件的 `draw` 信号里**不能**对父控件调 `draw_*()`（第 53 轮）

* **现象**：引擎报 `Drawing is only allowed inside this node's _draw()`，那一块界面直接空白。
* **根因**：图鉴详情页的立绘有 idle 呼吸动画，为了"每帧只重画这一小块"，图形画在独立子控件
  `_portrait_layer` 的 `draw` 信号回调里；回调里如果调 `self._draw_round(...)`
  （内部是 `self.draw_style_box` / `self.draw_circle`），就变成"在 A 的绘制回调里让 B 去画"。
* **解法**：把绘制工具拆成 `_draw_xxx_on(canvas, ...)` 版本（本轮的 `_draw_round_on()` /
  `_draw_shape_on()`），"画在自己身上"的那个重载只是一层薄壳
  （`_draw_round()` = `_draw_round_on(self, ...)`）；子控件回调里一律显式传 `_portrait_layer`。
  `core/text_draw.gd` 的绘制函数第一个参数本来就是 canvas，所以它天然没这个问题。
* **推广**：任何"把绘制拆到子控件 / 另一块画布"的性能优化，都要同时把**绘制工具**改成接受
  canvas 的形态；否则编辑器里不报错、运行时才炸。与 **4.21**（手绘面板的 `_draw()` 永远画在
  所有子控件之下）互补。

### 4.82 ★★ 翻译键缺失时 `%` 格式化会**报错并返回空串**（第 53 轮）

* **现象**：`not all arguments converted during string formatting`，那一行字变成空串，
  控制台刷错误 —— 而这是"少写了一条文案"造成的。
* **根因**：`"模板" % 参数数组` 在**占位符个数少于参数个数**时会报错（不是静默截断）；
  而 `tr(键)` 在键缺失时**原样返回键名**（键名里没有 `%s`），于是"键写漏了"直接升级成
  "格式化失败"的运行时错误。图鉴的键比旧界面多得多（每个条目的名字 / 简介 / 详细 / 故事 +
  页签 + 各种提示），少写一条就会踩。
* **解法**：`core/almanac.gd::format_key(key, values)` —— 先数模板里的 `%s` / `%d` / `%f`
  占位符个数，与参数个数相等才格式化；否则退化成"参数用空格连起来"（宁可显示得难看，
  也不要报错 / 空白）。`_count_placeholders()` 认 `%%`。
* **推广**：凡是"键 + 参数"的文案一律走安全格式化（或同一模式），**不要**在界面里直接写
  `tr(key) % [...]`。`core/text_escapes.gd` 是"转义"的收口，本条是"格式化"的收口，互不替代。

### 4.83 ★ 图鉴的 idle 动画只重画子控件；`-- --almanac` 是验收入口（第 53 轮）

* 图鉴详情页的立绘动画每帧只 `_portrait_layer.queue_redraw()`，整个面板（底色 / 网格 / 文字）
  只在状态变化时重画；不在详情页时 `_process` 关闭。这是工作原则里"低端机流畅"那一节的具体落地。
* **代价与约束**：立绘层的绘制**只能**用 `_draw_xxx_on(_portrait_layer, ...)`（见 4.81）；
  以后给立绘加东西时不要把绘制写回面板的 `_draw()`，否则"每帧只重画一小块"就白做了。
* **验收入口**：`-- --almanac` 启动即打开图鉴（`main.gd::_open_almanac_if_requested()`），
  不用点主菜单；验收截图 / 复现界面问题都用它。与 `--verify` 同时写时 **`--verify` 先赢**
  （自检完就退出）。

### 4.84 ★★ "画得出来" ≠ "点得动"：`Control` 必须铺满可见矩形（第 53 轮，阻断级）

* **现象**：图鉴的画面完全正确，但真实鼠标点大类 / 标签 / 卡片 / 箭头 / 关闭**全部无反应**，
  只有键盘 `ESC` 有效。
* **根因**：`ui/almanac_panel.gd` 是挂在 `CanvasLayer` 下的整屏 `Control`，但从未设置自身 `size`。
  Godot 的鼠标命中按 `Control` **自己的矩形**判定，`size = (0,0)` 时它永远收不到 `_gui_input`。
  `ui/main_menu.gd` / `profile_panel.gd` / `settings_panel.gd` 都有
  `size = get_viewport().get_visible_rect().size`，唯独这个新面板漏了。
* **解法**：`_ready()` 与每次 `_refresh()` 调 `_sync_bounds()`（`position / size = 可见矩形`），
  可见范围变化时也走同一条路。
* **教训**：新做整屏 / 大面板时**第一件事**是铺满可见矩形；并且用
  `get_root().push_input()` 走**真实 GUI 派发**点一遍（只直接调面板方法会全部"通过"——
  第 53 轮的自测断言就是这么全绿的）。

### 4.85 ★★ `Battle._input()` 抢在 GUI 之前：覆盖层必须让行（第 53 轮，阻断级）

* **现象**：选卡界面打开覆盖式图鉴后关不掉（软锁）：点关闭无效（见 4.84），按 `ESC` 打开的是
  **暂停菜单**、再按 `ESC` 回到的仍是图鉴，只能退出关卡。
* **根因**：`Battle._input()` 在 GUI 派发**之前**跑，把 `ESC` / 空格当成"暂停"并
  `set_input_as_handled()`；图鉴的 `_unhandled_key_input` 永远收不到。
* **解法**：`level_intro.gd` 暴露 `is_almanac_open()`；`battle.gd` 在 `_input()` 的**最早处**
  `if _almanac_overlay_open(): return`（`_handle_ui_input()` 里也挡一道做纵深防御）。
  图鉴开着时战斗层**一个事件都不吃** —— 否则中键喂叶绿素、草坪点击还会"穿透"到覆盖层背后。
* **推广**：任何"盖在战斗 UI 之上的整屏覆盖层"都要在 `Battle._input()` 的最早处让行；
  只改 `_handle_ui_input()` 不够（它后面还有别的分支）。

### 第 53 轮交付状态

| 项 | 状态 |
|---|---|
| 三层视图（总览 / 分类列表 / 详情页） | ✅ `ui/almanac_panel.gd`：总览 2×2 大卡、列表 **6×2** 网格 + 分页（多页才画）、详情左栏立绘 + 右栏页签 |
| 四大类与小类标签页 | ✅ 植物（常规 / 融合 / 奇兵）、僵尸（常规 / BOSS）、场景（环境 / 机制）、增益（一个列表）；分组与顺序只在 `core/almanac.gd` 汇编 |
| 详情页四页签 | ✅ 植物 / 僵尸 = 简介 / 详细 / 融合 / 故事；场景 3 个、增益 2 个；「详细」数值表从数据字段生成、「融合」只列启用中的配方 |
| 左右翻页箭头语义 | ✅ 只切换"当前标签页里的上一条 / 下一条"，到两端夹取 + 变灰（业主专门强调，**不是**切页签） |
| 横向等宽弹性小类标签 | ✅ 宽度 = 可用宽度 ÷ 标签数；中英双语都不折行（业主："不能竖排、不能太窄"） |
| 增益启用 / 禁用 + 存档 | ✅ 列表行内 + 详情页左栏两个入口；写 `PlayerProfile.perk_states` / `unlocked_perks`，与数据缺省值相同时删掉覆盖项；⚠ **增益尚未接入玩法** |
| 场景 / 增益数据 | ✅ `core/data/almanac_entry.gd` + `core/almanac_registry.gd` + `data/almanac/*.tres`（10 条 = 环境 2 + 机制 4 + 增益 4）；**目录即登记处**，同类内按 `display_order` |
| 植物 / 僵尸新增字段 | ✅ `EntityData.story` / `story_key` / `resolved_story()`（缺省「暂无故事」）；`ZombieData.is_boss`（只用于图鉴 BOSS 分组，**不参与玩法**） |
| 入口 | ✅ 主菜单左下绿色「图鉴」（`MainMenu.ACTION_ALMANAC`）；`-- --almanac`；选卡界面「查看图鉴」= **覆盖式图鉴**（`z_index = 30`、`set_paused(true)`、关闭恢复、选卡状态保留） |
| 验证 | ✅ `probe_almanac.gd` **468 项断言 / 0 失败**（含 `push_input()` 真实 GUI 派发点击：总览卡→列表→标签→详情→四条页签→箭头→关闭）；离屏渲染 `probe53/` **21 张图逐张看过**（中英 + 150% 缩放；临时图不进提交）；另有 **4 张真实窗口证据图入库** `probes/round53_almanac_{entry,list,detail,overlay}.png`；`--check-only` 12 个相关脚本通过（新增 `battle.gd`）；`-- --verify` **22 项全过**（新增 `_check_almanac()`）；`tools/update_doc_fields.gd` 已重跑（字段总表含 AlmanacEntry / story / is_boss） |
| 真实窗口点按回归（第 53 轮验收后补） | ✅ 独立验收抓到的两个**阻断级缺陷**已修并回归：① `Control` 未设 `size` -> 鼠标完全点不动；② 覆盖式图鉴的 `ESC` 被 `Battle._input()` 抢成暂停 -> 软锁。真实窗口鼠标注入验证：主菜单「图鉴」->「植物」->「关闭」正常；选卡「查看图鉴」-> 点关闭 / 按 `ESC` 都回到选卡。另修「下一页」箭头压住关闭按钮、150% 下卡片名字条偏矮 / 立绘内英文名被拆行 |

### 下一步（接手的人从这里开始）

1. **实机品位验收图鉴（点按链路本轮已回归过，剩下的是观感与手感）**：主菜单左下绿色「图鉴」->
   总览四张大卡 -> 分类列表（切小类标签、翻页）-> 点一张卡进详情（四个页签、左右箭头翻条目、
   `Esc` 返回）；再在选卡界面点「查看图鉴」看覆盖式图鉴（背后的选卡状态原样保留）。
2. **给增益设计并接入玩法**（14.4 第 72 项）：`PlayerProfile.perk_enabled()` 是唯一读取点，
   4 条增益目前一个效果都没接 —— 数值与生效时机请业主定。
3. **补条目内容**：BOSS 条目（给僵尸写 `is_boss = true`，**不改代码**）、场景条目
   （`data/almanac/*.tres` + 四个翻译键，见 `ADDING_CONTENT.md` 9.10）。
4. 老话题：选关界面、迷雾本体、融合"多产物"、植物悬停简介、调试叠层遮挡伤害数字。




## 17. 第 54 轮（2026-10-20）的补充教训与交付状态

> 业主这一轮给了一件大事：**做冒险模式的选关界面**（外加"把 level_1 安全更名为 test_1"、
> "确立关卡 id 命名规范"、"写 3 个教程关 + 前两个正式关的占位数据"三个附带要求）。
> 开工前问清了三件事（都记在这里，免得下轮重问）：
> ① **教程跳过的入口** = 首次进入冒险时弹一个询问界面（看完开场动画之后——开场动画本身
> **还没做**，所以现在立即弹；业主原话："以后再做"），**并且**设置-游戏选项里也有一个
> 「跳过教程关」开关作为后路；② **test_1 不进冒险关卡表**（只作测试数据文件）；
> ③ **货币显示** = 档案里放 `coins` / `gems` + 各自的"解锁后才显示"开关（F4 预留）。

### 4.86 ★★ "跳过"要落成"已通关 + 解锁"两件事，别给下游开特例

业主要求"跳过教程关"与"通关教程关"在解锁正式冒险上等价。最省事的实现不是给
"开始冒险该从哪关开始"加一个 `if 跳过`，而是 `PlayerProfile.apply_tutorial_skip()`
**把每个教程关标记为已通关 + 解锁正式冒险**（`record_clear()` 复用现有机制）。
于是：选关界面里教程关显示为已通关、"继续冒险"直奔第一个正式关、进度统计照常 ——
**下游每一条规则都不需要知道"跳过"的存在**。同理，跳过是**单向门**（教程关已标记通关，
没有"反跳过"），设置里那一行在跳过 / 通关后变成不可点的"开"（`set_tutorial_resolved()`）。

### 4.87 ★★ 自测里的 lambda **按值捕获**局部变量；自测存档目录要每次运行唯一

两个本轮真实踩到的坑（都造成了"假绿"或"假红"，见设计文档 16.59 ④）：
1. `var plays := 0; signal.connect(func(): plays += 1)` 之后 `plays` **仍是 0** ——
   GDScript 的 lambda 捕获局部变量是**按值的副本**。信号计数器一律用单元素数组
   （`plays[0] += 1`）；数组 / 字典之所以"看起来正常"，是因为复制的是**引用**。
2. `ProfileManager.reset_for_test(固定目录)` 在**第二次运行**时会读到上一轮留下的档案
   （已经是"已解锁"状态），于是"新档案"的断言全部失真。自测的存档根目录每次运行都要
   **唯一**（`Time.get_ticks_msec()` 拼路径）。

### 第 54 轮交付状态

| 项 | 状态 |
|---|---|
| 选关界面（顶栏 / 场景页签 / 场景箭头 / 关卡节点三态 / 锁定提示 / 默认场景） | ✅ `ui/level_select_panel.gd`（新文件）；规则见设计文档 **11.14** |
| 准入判据（设置开着 + 正式冒险已解锁）与"未解锁时的如实提示" | ✅ `scenes/main.gd::_start_adventure()` 三叉判据 |
| 教程关询问界面（玩教程关 / 跳过教程 / Esc = 安全默认项） | ✅ `ui/tutorial_prompt.gd`（新文件） |
| 正式冒险解锁（通关最后一把教程 / 首次选跳过 / 设置开关，同一个档案字段） | ✅ `PlayerProfile.formal_adventure_unlocked` + `apply_tutorial_skip()` |
| 设置面板「跳过教程关」（仅主菜单模式 / 单向门 / 恢复默认也跳过） | ✅ `ui/settings_panel.gd` + `GameSettings.skip_tutorial` |
| 关卡 id 命名规范（文件名 == id == name_key 后缀；冒险 id = 场景_序号） | ✅ 设计文档 **2.17** + `--verify` 新增 `_check_level_id_naming()`（6 类问题，负面对照 5 个埋错全抓出） |
| `level_1.tres` -> `test_1.tres`（git mv，内容未动，移出关卡表） | ✅ |
| 5 个占位关卡（tutorial_1/2/3 + 1_1 / 1_2）与关卡表重排（tutorial_levels = 3） | ✅ `data/levels/*.tres` + `data/campaigns/adventure.tres` |
| 档案新字段（正式冒险解锁 + F4 预留的金币 / 宝石四字段，旧存档不坏档） | ✅ `core/player_profile.gd`；规则见设计文档 **10.3** |
| 验证 | ✅ 临时自测 `verify_round54.gd` **92 项断言 / 0 失败**（含真实 main.tscn 五条全流程）；离屏渲染 4 张逐张看过（`probes/round54_*.png`）；`--check-only` **109 脚本 0 问题**；引号门禁 **83 份 0 问题**；`--verify` **33 项通过**；冒烟退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收选关与教程流**（最重要，判观感与手感）：把「继续冒险时」选成「进入选关界面」，
   新档案第一次点「开始冒险」看教程询问；选「玩教程关」打三把教程；通关后回主菜单点
   「继续冒险」进选关，逐项点（页签 / 箭头 / 三种徽章 / 锁定提示 / 顶栏四按钮）；
   再新开一个档案试「跳过教程」那条路。⚠ 教程三关的波次是**占位设计**，等业主自行调整。
2. **给增益设计并接入玩法**（14.4 第 72 项）：4 条增益仍是占位数据，唯一读取点
   `PlayerProfile.perk_enabled()`。
3. **补条目内容**：BOSS 条目（`is_boss = true`，不改代码）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体（`fog_layer` 空容器）、融合"多产物"、植物悬停简介
   （`SHOW_PLANT_INFO = false`）、调试叠层遮挡伤害数字（14.4 第 53 项）、
   **冒险模式的开场演出**（业主要求教程询问出现在它之后，见设计文档 11.14 ④）。

## 18. 第 55 轮（2026-10-20）的补充教训与交付状态

> 业主这一轮给了**五条要求**（档案面板三弹窗 / 骰子随机名 / 重名与最后一个档案 /
> 教程询问可取消 / 内测调试开关），另加"设置面板两行条件可见"。全部已完成。
> 规则见设计文档 **11.15**（档案面板）、**16.60**（实现记录）、**16.61**（内测开关）。

### 4.88 ★★★ `queue_free()` 是**延迟**释放 —— 反复开关同一个弹窗时，"画到别的节点上"

**症状**：Godot 报 *"Drawing is only allowed inside this node's `_draw()`, functions
connected to its `draw` signal, or when it receives NOTIFICATION_DRAW."*，
**离屏渲染时一次报 7 条**，而界面上**看不出任何异常**（图是对的，只是多刷了几条错误）。

**原因**（档案面板是本工程**唯一会连续开关同一个弹窗**的界面，所以只有它会撞上）：

1. 手绘弹窗的做法是"建一个 `Control` 当 frame，把它的 `draw` 信号连到回调里画"；
2. 关闭弹窗时 `frame.queue_free()` —— 但 `queue_free()` **本帧不会真的释放**；
3. 于是**旧 frame 在本帧仍会发出 `draw` 信号** -> 回调 `_draw_dialog_frame()` 执行 ->
   回调里画的是 `_dialog_frame`（**字段已经指向新 frame 了**）->
   Godot 发现"当前正在绘制的节点"（旧 frame）与"被绘制的节点"（新 frame）不是同一个 ->
   报错。

**修法（一行）**：关闭时**先 `remove_child()` 再 `queue_free()`** —— 旧节点立刻离开
场景树，就不会再发 draw 信号：

```gdscript
func _close_dialog() -> void:
    if _dialog != null:
        if _dialog.get_parent() != null:
            _dialog.get_parent().remove_child(_dialog)   # ← 立刻出树
        _dialog.queue_free()
    ...
```

**通用教训**：凡是"**关掉再打开**同一个自绘弹窗"的地方，都要这么写。
本工程的另外两处弹窗（`ui/main_menu.gd` 的退出确认、`ui/settings_panel.gd` 的
恢复默认确认）**不是反复开关**的，所以它们的 `queue_free()` 没问题 —— 但**不要**
因此以为 `queue_free()` 就总是安全的。

**顺带一提**：离屏渲染探针是抓这类"只在运行期出现、界面上看不出来"的问题的**最佳工具**
—— 同一批探针在修之前报 7 条、修之后报 0 条。

### 4.89 ★★ 想要 emoji 就得**显式换字体**，而且**不能混进正文链**

**症状**：界面上出现一个写着 `0x1F3B2` 的方框（那正是 🎲 的 Unicode 码位）——
玩家完全看不懂那是什么。

**原因**：`core/fonts.gd` 的 `_make()` 给每个家族显式设了
`allow_system_fallback = false`，回退顺序**完全由我们决定**（这是第 41 轮定的规矩）。
正文家族链里**没有 emoji 字体**，所以 🎲 谁都画不出来。

**修法**：给 emoji **单开一个字体样式**（`Fonts.STYLE_EMOJI`，见 `core/fonts.gd`），
调用处**显式**换字体：

```gdscript
var emoji_font := Fonts.of_style(Fonts.STYLE_EMOJI)
if emoji_font != null and emoji_font.has_char(0x1F3B2):
    button.add_theme_font_override("font", emoji_font)
else:
    ...  # 一个 emoji 字体都没有 -> 改画矢量图
```

⚠ **绝对不要把 emoji 家族加进 `default` 样式**：emoji 字体是**彩色位图**字体，
正文一旦缺字（生僻字）掉进去就会变成一个彩色方块，比豆腐块还怪。

⚠ **平台差异**（本机实测）：`Segoe UI Emoji` / `Segoe UI Symbol` 在 Windows 上
`has_char(🎲)` = **true**；`Noto Color Emoji` 在本机 = **false**（没装，装了的机器上
有）。因此 `STYLE_EMOJI` 的家族链把五个名字都写上，缺哪个跳哪个；
**仍然一个都没有时，调用方必须改画矢量图**（档案面板的骰子就是这么兜底的）。

### 第 55 轮交付状态

| 项 | 状态 |
|---|---|
| 档案面板左下角改成【新建】【重命名】【删除】三个按钮 + 三个模态弹窗 | ✅ `ui/profile_panel.gd`；规则见设计文档 **11.15** |
| 骰子按钮 + 随机档案名（形容词 + 的 + 名词）+ 重名加「 (2)」 | ✅ `core/random_names.gd`（新文件）+ `ui/profile_panel.gd` |
| 重名不直接拒绝（弹建议名确认）；重命名排除自己 | ✅ `_confirm_name()` / `_confirm_conflict()` |
| 最后一个档案不能删（置灰 + 点击只提示） | ✅ `_last_profile` + `modulate` 置灰（**不用 `disabled`**） |
| 教程询问界面 × 取消按钮 + Esc = 取消 | ✅ `ui/tutorial_prompt.gd` + `scenes/main.gd::_on_tutorial_cancel()` |
| 内测模式总开关（正式版隐藏并禁用） | ✅ `core/beta_mode.gd`（新文件）；规则见 **16.61** |
| 设置面板两行条件可见 + 「跳过教程关」改按钮 + 二次确认 | ✅ `ui/settings_panel.gd` + `ui/game_flow_ui.gd` + `scenes/main.gd` |
| 骰子 emoji 能真的画出来 | ✅ `core/fonts.gd` 新增 `STYLE_EMOJI` + 无 emoji 字体时手绘兜底 |
| `queue_free()` 延迟释放导致的 draw 报错 | ✅ `_close_dialog()` 先 `remove_child()`（离屏渲染 7 条 -> **0 条**） |
| 子弹 id 重复（业主复制文件时漏改） | ✅ `data/bullets/big_pea.tres` 改成 `big_pea` |
| `--verify` 新增"子弹 name_key 必须在翻译表里" | ✅ 负面对照 **2 个埋错全部当场抓出** |
| 顺手修好的老 bug：`skip_tutorial` / `debug_quick_profile` 只写不读 | ✅ `core/game_settings.gd` 的 `from_dict()` |
| 验证 | ✅ 临时自测 `verify_round55.gd` **96 项断言 / 0 失败**；离屏渲染 **8 张**（`probes/round55_*.png`）逐张看过、**0 条 draw 错误**；`--check-only` **111 脚本 0 问题**；引号门禁 **86 份 0 问题**；`--verify` **33 项通过**；冒烟退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收档案面板与教程流**（最重要，判观感与手感）：三个按钮与弹窗、骰子、
   重名确认、最后一个档案置灰、删除警告、教程询问的 × 与 Esc —— 清单见第 8 节第 1 条。
2. **给增益设计并接入玩法**（14.4 第 72 项）：4 条增益仍是占位数据，唯一读取点
   `PlayerProfile.perk_enabled()`。
3. **补条目内容**：BOSS 条目（`is_boss = true`，不改代码）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体（`fog_layer` 空容器）、融合"多产物"、植物悬停简介
   （`SHOW_PLANT_INFO = false`）、调试叠层遮挡伤害数字（14.4 第 53 项）、
   **冒险模式的开场演出**（业主要求教程询问出现在它之后）。

## 19. 第 56 轮（2026-10-20）的补充教训与交付状态

> 业主这一轮给了**六株植物的叶绿素规格**（竹筒炮手 / 黄油毛茛 / 双发射手 /
> 冰冻生菜 / 卷心菜投手 / 玉米投手），另加一条对**叶绿素时间视觉表现**的修正。
> 全部已完成。规则见设计文档 **6.2.7**（新增）、**16.62**（实现记录）。

### 4.90 ★★★ "在叶绿素时间**结束**的那一刻"依赖 `Plant.tick()` 的推进顺序

**症状**：冰冻生菜的叶绿素时间是 50 厘秒，效果是"**时间结束的那一刻**引发一场全屏爆炸"。
最自然的写法是判 `_elapsed_cs >= plant_food_duration_cs` —— 它**碰巧是对的**，
但只因为 `Plant.tick()` 里的顺序恰好是「**先推进效果模块 → 再推进状态表**」：
那 50 厘秒中的最后一步，模块**仍然被推进**，此时 `_elapsed_cs` 刚好等于 50。

**为什么这是个隐患**：若有人为了别的理由把这两步调换（看起来完全无害的整理），
那一步模块**根本不会被调用**，而这之后条件已经过期、模块再也不被推进 ——
**那场全屏爆炸会永远丢一次，而且没有任何报错**。

**规矩**：写"在叶绿素时间结束时"这类效果时，判据就写成上面那一句，
并在 `plant_food_screen_burst.gd` 的文件头与 `Plant.tick()` 里都留一条注记；
**改 `Plant.tick()` 那一段顺序时必须同时想到这个效果**。
（同一条思路也适用于任何"条件到期那一刻"的效果 —— 目前只有这一个。）

### 4.91 ★★★ 齐射"占多长时间"不能靠缺省推：新增 `plant_food_volley_duration_cs`

第 50 轮的两个齐射（豌豆射手 150 厘秒、寒冰射手从第 50 厘秒起铺满剩下的 150 厘秒）
都恰好满足"齐射铺满整个叶绿素时间"，于是那条逻辑没有单独的字段。

业主第 56 轮给双发射手的是"**前 150 厘秒**匀速射出 20 颗"，而它的叶绿素时间
一共 **250** 厘秒 —— 沿用缺省会把 20 颗豌豆摊到 250 厘秒上（间隔从 7.5 变成 12.5 厘秒）。

**规矩**：凡是"**这段时间**里匀速做 X 次"，`X` 与"这段时间"都必须是数据；
缺省只保留在"两者恰好相等"这个历史情形上（并在 `--verify` 里对
"选了 `plant_food_volley_finisher` 却不写该字段"报出来）。

### 4.92 ★★ "向全屏中每个敌人都投掷一颗"必须**逐颗**给地面线

业主对卷心菜投手与玉米投手给的规格是"**向全屏中的每个敌人都投掷一颗**"。
本工程的投掷有一条硬规则：**只打"预期行"（`Projectile.ground_y`）上的敌人**
（这是第 25~26 轮为了让投手不打错行而定的，`projectile.gd::_on_ground_line()`）。

因此"全场每个敌人各一颗"**不能**用"一套弹道打全场"实现 ——
必须为**每颗子弹**单独算出它那只僵尸所在行的行中心 y。
漏掉这一步的症状是：**同行的敌人正常被打，别的行的一个都没中**（不报错）。

### 4.93 ★★ `--verify` 的"每种效果各自参数"要跟着新效果一起加

第 50 轮起 `_check_plant_food()` 就是按"通用区间 + 每种效果各自参数"组织的。
本轮新增五种效果，若不补参数检查，下列数据错误会**静默通过**：
`plant_food_bullet` 漏写（退回普攻的子弹 —— 而那与业主指定的不是同一颗）、
齐射段时长漏写（20 颗被摊慢一倍）、`plant_food_effects` 漏写（爆炸范围为空 = 谁都不打）。

**规矩**：加一个 `plant_food_behaviors/*.gd` 时，同一轮要在
`_check_plant_food()` 的 `match` 里加一支，并在 `PlantData.PLANT_FOOD_BEHAVIOR_TOKENS`
登记。**负面对照**（临时删掉一个必填字段看 `--verify` 是否报出来）是这一轮的标准验收动作。

### 4.94 ★ 用 bash heredoc 改含中文的 `.tres` 会吃掉反斜杠

本轮用 `python3 - << 'PYEOF'` 批量改 `design_note` 时，`\\"` 在传给 Python 的路上
被 bash 吃掉一层，结果 `.tres` 里出现**没转义的 ASCII 双引号** ——
`--verify` 的引号门禁与引擎的 Parse Error 一起报出来（repeater 那个文件直接加载失败）。

**规矩**：改 `.tres` 的 `design_note` **优先用 Edit 工具**（它按字面匹配，不会被 shell 解释）；
必须用脚本时，**在 Python 里写全角「」**而不是 `\"` —— 全角引号在 `.tres` 里不需要转义。
（这条与 4.1 是同一个坑的另一个入口：`.tres` 里的 ASCII 双引号永远是危险字符。）

### 第 56 轮交付状态

| 项 | 状态 |
|---|---|
| 竹筒炮手：100 厘秒，第 75 厘秒打高爆竹筒火箭弹，速度 1.92（其余沿用普攻） | ✅ `plant_food_delayed_shot` + `single_shot_runner.gd` |
| 黄油毛茛：75 厘秒，开始回满血，第 50 厘秒偏心爆炸 + 范围内全体糊黄油 | ✅ `plant_food_butter_burst`（中心 = 右侧第二格，越界夹到最右格） |
| 双发射手：250 厘秒，前 150 厘秒 20 颗豌豆 + 第 225 厘秒一颗大豌豆 | ✅ `plant_food_volley_finisher`（20 颗**一次不漏**） |
| 冰冻生菜：50 厘秒，**时间结束那一刻**全屏爆炸（20 冷伤 + 4 秒冻结 + 8 秒寒冷） | ✅ `plant_food_screen_burst` + `range = screen` |
| 卷心菜投手 / 玉米投手：50 厘秒，第 25 厘秒向**每一个**敌人各投一颗 | ✅ `plant_food_screen_lob`（逐颗地面线） |
| 高爆竹筒火箭弹的爆炸范围（樱桃炸弹型） | ✅ 已核对**本来就正确**（`range = cherrybomb` = 圆形半径 50 + 同行与上下各一行），无需修改 |
| 视觉：格子底色变亮白，**植物占位图形与文字保持原色** | ✅ `GridManager.COLOR_OCCUPIED_PLANT_FOOD`；旧代码**保留为注释** |
| 抽出 `single_shot_runner.gd`（齐射与三种单发共用同一份发射实现） | ✅ `volley_runner.gd` 反过来调它；豌豆射手**仍然正好 30 颗**（探针回归项） |
| 抽出 `Effects.resolve_direct_hit()`（被啃反击与范围糊脸共用） | ✅ `counter_on_bite.gd` 改为调它 |
| 数据：`plant_food_bullet` / `plant_food_shot_speed_px_per_cs` / `plant_food_volley_duration_cs` | ✅ `core/data/plant_data.gd`；`PLANT_FOOD_BEHAVIOR_TOKENS` 5 → **10** |
| `--verify` 扩成"五种新效果各自参数 + 子弹非空 + 齐射时长不越界" | ✅ 负面对照（删掉 `plant_food_bullet`）当场报出 |
| 验证 | ✅ 离屏探针 `probe_round56.gd` **44 项断言 / 0 失败**（输出存 `probes/round56_plant_food_probe.txt`）；`--verify` **33 项通过**；引号门禁 **0 问题**；`--check-only` **0 问题** |

### 下一步（接手的人从这里开始）

1. ⚠ **待业主裁决**：两株投手"向全屏中每个敌人都投掷一颗"，本轮按**字面**实现为
   N 只僵尸 -> N 颗（一只吃一颗）。若业主要的是"一颗溅射全场"，那是**另一套机制**
   （当前投掷是"落点算一次就不再管"），需要先定规格再改。见设计文档 **16.62 ⑥**。
2. **实机验收叶绿素时间的手感**（最重要）：喂食后**格子底色变白而植物不变色**、
   双发射手 20 颗豌豆的疏密、冰冻生菜全屏冻结的观感（清单见本轮报告末尾）。
3. 其余 19 株植物的叶绿素效果由业主按需指定（见设计文档 6.2.6 / 6.2.7）。
4. 老话题（与本轮无关）：增益设计接入玩法（14.4 第 72 项）、BOSS 与场景图鉴条目、
   迷雾本体、融合"多产物"、调试叠层遮挡伤害数字（14.4 第 53 项）。

## 19. 第 57 轮（2026-10-21）的补充教训与交付状态

> 业主这一轮给了**十项要求**（原文见第 8 节）。全部已完成。
> 规则见设计文档 **16.62**（实现记录 + 实测数字）、**11.15**（档案面板，第 55 轮）。

### 4.90 ★★★ 手绘界面想"裁剪"**必须用子控件**，手绘本身裁不了

**症状**：图鉴详情页改成可滚动后，**文字溢出到面板外**，盖住了页签行、标题与关闭按钮。

**原因**：滚动 = 把内容画在**偏移后的位置**，超出可视区的那部分需要**真的裁掉**。
但 `draw_set_transform()` **不能裁** —— 它只是换个原点画，Godot 不会把画到
可视区外的内容裁掉。

**修法**：用一个**子控件**承载正文，并开 `clip_contents = true`：

```gdscript
_detail_body_layer = Control.new()
_detail_body_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
_detail_body_layer.clip_contents = true      # ← 关键
_detail_body_layer.draw.connect(_draw_detail_body_layer)
add_child(_detail_body_layer)
```

**本工程已有同样的做法**：`ui/seed_select_panel.gd` 的 `_card_area` / `_zombie_area`
（第 44 轮加的滚动区）—— 那里的注释已经写明了"手绘是做不到这一点的"。
**先找工程里已有的做法**，不要自己发明。

**顺带一个新问题**：图鉴的绘制函数**一律写死 `self`**（画在面板自己身上）。
正文要画到子控件上时，多加一个"当前画布"字段：

```gdscript
var _canvas: CanvasItem = null
func _target() -> CanvasItem:
    return _canvas if _canvas != null else self
```

绘制正文期间 `_canvas = _detail_body_layer`，画完 `_canvas = null`。
⚠ **别忘了子控件的坐标系以它自己的左上角为原点** —— 正文矩形要减去层的原点。

### 4.91 ★★ 同一个功能的两条路径：**走同一段代码**，别写第二遍

**业主要求**：*"出于相同功能最好不要重复实现的原则，这里建议把这两个地方的
僵尸淡出消失做成同一段代码。"*

**做法**：不是"抽一个公共函数让两处都调"，而是**让第二条路径也走第一条路径**。
本例中"跳过选卡"那条路原本直接调 `_start_now()`（跳过整段过渡），
改成调 `_begin_start_transition()`（= 正常路走的那一段）——
于是淡出逻辑**只有一份**，两条路的行为**逐像素一致**。

**通用套路**：发现两条路径做同一件事时，
1. 找出**已经写好**的那一段（通常是"更完整"的那条路径）；
2. 让另一条路径**改为调用**它，而不是复制一份；
3. 在自测里加一条**静态核对**（读源码、确认那条路径确实调了它）——
   本工程自测里可以 `FileAccess.get_file_as_string()` 读自己的源码来核对。

### 4.92 ★★ 设置项"跟随设备 vs 跟随存档"：拆成两个来源，别硬塞

**业主要求**：*"除'难度'之外的选项都应当改为跟随当前设备（当前设备的通用设置项和存档
储存在一起），而非跟随存档。现在存档不应再承担储存任何除了难度之外的设置项的功能。"*

**做法**（`core/device_settings.gd`，新文件）：

| 关注点 | 唯一实现 |
|---|---|
| 设备设置**存哪** | `user://saves/settings.json`（**与存档同一个目录**、独立文件） |
| 设备设置**有哪些** | `GameSettings.to_device_dict()`（**不含** `global_difficulty`） |
| 存档**存什么** | `GameSettings.to_profile_dict()`（**只有** `global_difficulty`） |
| 读设置 | `GameSettings.from_dict(data, read_difficulty)` —— **新增参数**决定读不读难度 |

⚠ **老存档兼容**：设备设置文件还不存在时，用**当前存档的旧 `settings`** 当初始值
写一份（`DeviceSettings.load_device_settings(fallback)`）——
于是玩家调好的音量不会被打回缺省。

⚠ `load()` 这个名字**会与引擎的 `ResourceLoader.load()` 撞名**（GDScript 里报
"Too few arguments for load() call"）—— 改叫 `load_device_settings()`。

### 4.93 ★ 图鉴的"翻到最前/最后"按钮与翻页箭头**抢位置**

**症状**：两个新按钮画在屏幕边缘，**和翻页箭头完全重叠**（只能看到箭头）。

**修法**：翻页箭头**整体内移**一个按钮的宽度（`_arrow_rect()` 里减掉 `FIRSTLAST_WIDTH`），
把最边缘那两块地方让给新按钮。

⚠ 顺带：业主要求"分别放在向左和向右翻页的**左边和右边**"—— 也就是**外侧**。
读需求时要分清"左边/右边"指的是**相对于翻页按钮**还是**相对于屏幕**。

### 第 57 轮交付状态

| 项 | 状态 |
|---|---|
| 清场后延迟 1 秒再判胜（期间出现僵尸就取消待决） | ✅ `gameplay/battle/wave_director.gd` 的 `VICTORY_DELAY_CS = 100` |
| 跳过选卡时预览僵尸同样淡出（**同一段代码**） | ✅ `gameplay/battle/level_intro.gd` 的 `_start_with()` |
| 设置项跟随设备（除难度外）+ 存档只留难度 | ✅ `core/device_settings.gd`（新文件）+ `core/game_settings.gd` |
| 「调试：快速档案操作」移到存档管理页 + 「新建全解锁存档」按钮 | ✅ `ui/profile_panel.gd` + `core/player_profile.gd::unlock_everything()` |
| 设置面板下拉框右对齐 | ✅ `ui/settings_panel.gd::_add_choice_row()` |
| 空格 / ESC 退出设置页与存档页；主菜单 ESC = 点「退出」 | ✅ `scenes/main.gd::_unhandled_key_input()` |
| 图鉴右键返回上一级 | ✅ `ui/almanac_panel.gd::_gui_input()` |
| 存档栏新格式（关卡号按难度着色 / 周目 / 奖杯） | ✅ `core/profile_summary.gd`（新文件）+ `ui/profile_panel.gd` |
| 图鉴详情页可滚动（滚轮 + 拖曳 + 手指）+ 两端遮罩 | ✅ `ui/almanac_panel.gd`（含 `_detail_body_layer` 裁剪层） |
| 翻页按钮改为"滚动一定范围" + 翻到最前/最后（滑动动画） | ✅ 同上 |
| 难度颜色常量（简单绿 / 普通黄 / 困难红） | ✅ `core/difficulty.gd` 的 `COLOR_EASY/NORMAL/HARD` + `color()` |
| 验证 | ✅ 临时自测 `verify_round57.gd` **60 项 / 0 失败**、`verify_round57_victory.gd` **13 项 / 0 失败**；离屏渲染 **4 张**（`probes/round57_*.png`）逐张看过；`--check-only` **119 脚本 0 问题**；`--verify` **33 项通过**；冒烟退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收这十项**（清单见第 8 节第 1 条）—— 判的是观感与手感。
2. **给增益设计并接入玩法**（14.4 第 72 项）。
3. **补条目内容**：BOSS 条目（`is_boss = true`）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体、融合"多产物"、植物悬停简介、调试叠层遮挡伤害数字、
   **冒险模式的开场演出**。

## 20. 第 59 轮（2026-10-21）的补充教训与交付状态

> 业主这一轮给了**五项要求**（原文见第 8 节）。全部已完成。
> 规则见设计文档 **16.63**。

### 4.94 ★★★ 一个功能要画在**多个地方**时，抽成"唯一实现"而不是各写一份

**本轮的例子**：按键提示要画在**五个地方**（两列植物卡、叶绿素、慢动作/倍速、铲子），
而它们分属**四个不同的控件文件**（`seed_pack.gd` / `plant_food_hud.gd` /
`speed_controls.gd` / `shovel_button.gd`）。

若各写一份，就会散落"五份字号规则""五份描边颜色""五份开关判据"——
那正是本工程最忌讳的散落（第 41 轮的字体样式系统就是为此建的）。

**做法**：新文件 `core/key_hints.gd` 持有**全部**规则：

| 内容 | 位置 |
|---|---|
| 五个字号常量（常规卡 / 奇兵卡 / 慢动作+倍速 / 叶绿素 / 铲子） | `KeyHints.SIZE_*` |
| 键位表（`1`~`9` / `Q W E R T` / `F` / `D` / `S` / `V`） | `KeyHints.REGULAR_KEYS` / `SPECIAL_KEYS` / `*_KEY` |
| 颜色与描边 | `KeyHints.COLOR_TEXT` / `COLOR_OUTLINE` |
| 画法 | `KeyHints.draw_hint(canvas, font, text, rect, align, size, k, offset)` |
| 开关判据 | `KeyHints.enabled()`（唯一读取 `GameSettings.show_key_hints`） |

各控件只负责**"在什么位置画什么字"**。

### 4.95 ★★ 键位表**不是连续的** —— 别用 "KEY_A + 下标" 那种算法

**踩过**：奇兵植物的键位是 `Q W E R T …`（业主指定），我顺手写成
`physical_keycode == KEY_A + index` —— 那样 `D`（第 4 个）就会变成"第 4 张奇兵卡"，
**直接撞上铲子**（`D` = 铲子）、`S`（慢动作）、`V`（倍速）、`F`（叶绿素）。

**修法**：**显式查表**（`KeyHints.special_key_code(letter)`）。

**通用教训**：键位表**只要不是 A B C 连续的**，就不能用算术推。
自测里加一条"这些键**不是**奇兵键"的断言（本轮有四条：`D` / `S` / `V` / `F`）。

### 4.96 ★★ 双击：**工程里没有现成的**，自己实现要判三件事

Godot 的 `InputEventMouseButton` 有 `double_click` 属性，但本工程**不用引擎的**判定
（它依赖系统双击设置，且我们自己的手绘界面是 `Control` 拼的）。

自己实现的判据（本轮 `ui/profile_panel.gd`）：

1. **时间**够近（`DOUBLE_CLICK_MS = 350` 毫秒）；
2. **位置**够近（`DOUBLE_CLICK_DIST = 6` 虚拟像素）；
3. **同一行**（双击的是同一个条目，不是碰巧挨着的两行）。

⚠ 三条**都要**成立 —— 只判时间会把"在两行之间快速点了两下"误判成双击。

### 4.97 ★ 同一组控件要"一样宽"：**先量最长的那个**，再一次统一设

**症状**：设置面板的下拉框在**英文**下长短不一（"Borderless (Recommended)" 明显比
"普通"长），于是右边缘对齐了、左边缘参差不齐。

**做法**（`ui/settings_panel.gd`）：

1. 建行时把每个下拉框**登记**进它的组（`_register_choice_group()`）；
2. **所有行都建完之后**算一次每组的宽度（`_apply_choice_group_widths()`）；
3. 宽度 = `max(缺省值, 该组里最长选项文字的实际宽度 + 内边距)`。

⚠ **按当前语言量**：换语言后要重算（`_build_rows()` 每次重建都会重算）。
⚠ **有的下拉框选项是后来才装进去的**（"窗口分辨率"那一列在 `_rebuild_resolution_options()`
里才装）—— 因此那一处之后**还要再算一次**，否则它按"空列表"算出来的宽度偏小。

### 4.119 ★★★ `CanvasItem` 的绘制命令会**一直留着**，直到有人 `queue_redraw()`（第 69 轮）

**症状**：业主报"退出条目后，介绍文字一直留在屏幕上"。

**根因**：第 57 轮把详情页正文搬进了一个 `clip_contents = true` 的**子控件**
`_detail_body_layer`，绘制期间 `_canvas` 指向那个子控件。
离开详情页时 `_refresh()` 只给它**重排位置**、**不请求重画** ⇒
**上一条植物的简介/故事原样留在屏幕上**，压着列表。

**做法**：离开详情页时把这一层**藏掉**（`visible = false`，与 `_portrait_layer` 同一做法）
**并且** `queue_redraw()` 一次（重画时 `_draw_detail_body_layer()` 因
`_view != VIEW_DETAIL` 提前返回 ⇒ **旧命令被清空**）。

> ⚠ 教训的推广：**凡是把内容画在子控件上的界面，"离开这个视图"时必须
>   **同时**做两件事：藏起来 + 清掉绘制命令。只做一件就会出现"残留"。

### 4.120 ★★★ 在**别人的 draw 信号**里调 `self.draw_*()` 会被引擎**静默丢弃**（第 69 轮）

**症状**：业主报"融合页的配方只剩色块，植物名与图标整块消失"。

**根因**：两个绘制 helper **写死了 `self`**（`_draw_shape()` / `_draw_wrapped_centered()`），
而正文期间绘制目标其实是**裁剪层**。在别人的 draw 信号里调 `self.draw_*()`，
引擎**只报一行** "Drawing is only allowed inside this node's `_draw()`"，
**没有任何其他症状** —— 底色 / `+` / `=` / 标题都正常（它们走了 `_target()`），
**只有图标和名字消失**。

**做法**：绘制一律走 `_target()`（一个"当前画到哪"的开关）。
⚠ 列表页上 `_target()` 恰好等于 `self`，所以对原有调用点无副作用。

### 4.121 ★★★ Godot 的 `_unhandled_key_input` 是**逆树序**分发，且**隐藏节点照样收得到键**（第 69 轮）

**症状**：从**选关界面**打开图鉴，方向键与 ESC 全被选关面板吃掉，图鉴收不到。

**三条实测事实**：

1. `_unhandled_key_input` 按**逆树序**分发（**后加的兄弟先收到**）；
2. **隐藏的节点照样收得到键**；
3. 先收到的那一个若调了 `accept_event()`，后面的**全都收不到**。

`scenes/main.gd` 里 almanac_panel **先加**（:260）、level_select **后加**（:270）
⇒ 选关先收到；而 `_open_almanac()` 只把选关 `visible = false`
（`_open` 仍是 true —— 图鉴关掉后还要把它放回来），
选关的键盘处理**只判 `_open` 不判 `visible`** ⇒ 键被吃掉。

**做法**：**隐藏的面板不该响应输入** ⇒ 三个面板的 `_unhandled_key_input()`
判据都加上 `visible`（`level_select_panel` / `profile_panel` / `settings_panel`）。

### 4.122 ★★ `Array[StringName].sort()` **不是按字母序**（第 69 轮）

它按 `StringName` 的**内部指针 / 散列**排，顺序是**随机**的。
实测 `[special, explosive, fruit]` 排成 `[special, fruit, explosive]`。

✅ 一律用 `sort_custom(func(a, b): return String(a) < String(b))`
（`core/tags.gd` 里有 `_by_string()` 这个比较函数）。
⚠ 写"按字母序排"的自测时**一定要自己算一遍** ——
探针 `probes/probe69/verify_almanac_tags.gd` 就是靠它抓出这个坑的。

### 4.123 ★★ `Input.is_key_pressed()` **读不到** `Input.parse_input_event()` 送进去的合成事件（第 69 轮）

Godot 4.7 实测：送一个 `InputEventKey`（`keycode` 与 `physical_keycode` 都设了）
进去之后，`Input.is_key_pressed(KEY_CTRL)` **仍然是 false**。
⇒ 自测探针**没法**用这条路造"按住 Ctrl"的状态。

✅ 滚轮的修饰键**直接读事件自带的标志位**：
`InputEventMouseButton` 继承自 `InputEventWithModifiers`，
自带 `ctrl_pressed` / `shift_pressed` ⇒ `_on_wheel(delta, ctrl, shift)`。
⚠ **空格不是修饰键**（滚轮事件里没有它的标志位）⇒ 用 `_input()` 自己跟踪
（`_input()` 比 `_unhandled_key_input()` 更早、更全）。

### 4.124 ★★ 无头模式下**拿不到画面**，带窗口跑时**真实鼠标事件会被派发**（第 69 轮）

* `get_viewport().get_texture().get_image()` 在 `--headless` 下返回 **null**
  ⇒ 要看画面**必须带窗口**跑探针（`--script` 不加 `--headless`）；
* **带窗口跑时真实鼠标事件会被派发** ⇒ 鼠标停在卡片上会给那张卡片加一圈
  **悬停高亮**，两次截图的高亮落在不同卡片上 ⇒ **比对结果会飘**
  （实测 603~2505 不等）。
  ✅ 截图前一律 `Input.warp_mouse((3, 3))`，两次的悬停状态完全一致。

### 4.125 ★ 像素栅格是**半像素**的极限（第 69 轮）

徽章上的数字按**墨迹**居中之后，偏差仍是 **0.5 像素**（数字高 5 像素、圆高 10 像素）；
再往下挪 1 像素就变成偏上 0.5 像素 —— 只是换个方向偏。
⇒ **别再微调了**（0.5/10 = 5%，看不出来），把旋钮留着并**把实测值写进注记**。

### 第 59 轮交付状态

| 项 | 状态 |
|---|---|
| 存档栏：周目加括号 / 名字与进度之间留空格 / 奖杯数与图标之间留空格 | ✅ `core/profile_summary.gd` + `ui/profile_panel.gd` |
| 档案页双击取用并关闭 | ✅ `ui/profile_panel.gd`（`_is_double_click()` / `_use_profile()`）+ 新动作 `ACTION_USE_PROFILE` |
| 档案页回车取用并关闭（大键盘 / 小键盘） | ✅ 同上（`_unhandled_key_input()`） |
| 按键提示系统（五处落点 / 字号分组 / 设置开关） | ✅ `core/key_hints.gd`（新文件）+ 四个控件 + `GameSettings.show_key_hints` |
| 奇兵卡的 `Q W E R T` 快捷键（顺带补上） | ✅ `ui/seed_pack.gd::select_by_letter()` + `gameplay/battle/battle.gd::_letter_key_slot()` |
| 设置面板下拉框宽度自适应 | ✅ `ui/settings_panel.gd`（`_choice_groups` / `_apply_choice_group_widths()`） |
| 验证 | ✅ 临时自测 `verify_round59.gd` **45 项断言 / 0 失败**；离屏渲染 **3 张**（`probes/round59_*.png`）逐张看过；`--check-only` **123 脚本 0 问题**；`--verify` **47 项通过**；冒烟退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收这五项**（清单见第 8 节第 1 条）—— 判的是观感与手感。
2. **给增益设计并接入玩法**（14.4 第 72 项）。
3. **补条目内容**：BOSS 条目（`is_boss = true`）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体、融合"多产物"、植物悬停简介、调试叠层遮挡伤害数字、
   **冒险模式的开场演出**。

## 21. 第 60 轮（2026-10-22）的补充教训与交付状态

> 业主这一轮给了**两项 UI 功能**（路线图 B2 的显示部分）。全部已完成。
> 规则见设计文档 **16.64**。

### 4.104 ★★★ 离屏渲染探针：**`--headless` 下图像全空，必须用 GUI 版 exe**

**症状**：按老套路 `Godot --headless --script probe.gd` 跑 SubViewport 截图，
`save_png()` 出来的图**整张全黑 / 全空**（或 4.3x 下直接拿不到纹理），
而同一份脚本在 GUI 窗口下一切正常。

**原因**：离屏渲染走的是 `RenderingServer` 的真实绘制路径，**无头模式不渲染**
（这正是 headless 的本意）。`--headless` 只保证"逻辑 / 信号 / 数据"跑得动。

**结论**：凡是**要看像素**的验证（颜色、描边、位置、遮挡关系）：
- **必须**用 GUI 版可执行文件（本工程是 `E:\Godot\Godot_v4.7-stable_win64.exe`），
  加 `--headless` **不**行；
- 只验证**逻辑 / 状态**的自测才可以用 `--headless`。

### 4.105 ★★ 无头根视口实测 **480×480** —— 布局断言别写死 480×270

**症状**：断言"底条贴在屏幕底边缘（实际 480.00，期望 270.00）"FAIL，
而布局代码本身是对的（`472 + 6 + 2 = 480`）。

**原因**：`project.godot` 里设的是 480×270，但**无头跑起来根视口是 480×480**
（没有窗口时引擎给的是默认 / 兜底尺寸，不读工程的显示设置）。

**修法**：布局断言按 `tip.get_viewport().get_visible_rect()` 的**实际尺寸**算，
不要写死高度。工程自己的 `_layout()` 本来就是按 `get_visible_rect()` 写的
（这正是它对的原因）—— **断言要跟代码用同一个信息源**。

### 4.106 ★★ 读离屏图的时序：改状态 → `await process_frame` → `await RenderingServer.frame_post_draw` → 读图

**症状**：改完状态直接 `get_image()`，读到的是**上一帧**的图（该出现的红旗还没出现）。

**正确顺序**（三行一个不能少）：

```gdscript
# 改状态（visible / 信号 / 字段……）
tip.show_tip("...")
await process_frame                                  # 让 _process / _draw 排队
await RenderingServer.frame_post_draw                # 等这一帧真的画完
var img := viewport.get_texture().get_image()        # 现在读才对
```

⚠ `frame_post_draw` 是 **`RenderingServer`** 的信号，`SceneTree` 上没有
（照抄 `await get_tree().frame_post_draw` 会 parse error）。

### 4.107 ★★ "第 N 波是旗帜波"**必须以关卡数据为准，别假设经典 5 / 10**

**症状**：探针按"经典 PvZ 第 5 / 10 波是旗帜波"写死，结果 `data/levels/1_1.tres`
**只有 6 波、旗帜波是第 6 波** —— 两面旗都不升旗，红旗像素全在条内。

**教训**：本工程的关卡波数是**数据驱动**的（`level.waves[i].is_flag_wave`），
与经典 PvZ 的"5 / 10"没有半点关系。探针 / 自测里凡是涉及"哪一波"，
一律从 `WaveProgressBar.flag_waves()`（或直接读关卡数据）拿，
**代码里第二个写死的数字都是未来的 bug**。

### 4.108 ★ "等一个界面就位"要等**真正代表那一刻的信号 / 状态**，别等一个近似物

**症状**：第一张截图拍到开场演出中段。原因：想等 `ready_set_plant.is_playing() == false`，
而 GUI 版下 `ready_set_plant` 在**建好之前**是 `null`，"是 null 就 break"的循环立即退出。

**做法**：等一个**由需求本身定义**的状态 —— 本题要"READY SET PLANT 播完"，
而那一时刻的**语义等价物**是 `level_title.visible == true`（`reveal()` 就在那一刻调）。
等语义，不等实现细节。

### 4.109 ★ CanvasLayer 里**后 `add_child` 的兄弟画在上层** —— 半透明底条要排在按钮之前

第 60 轮的底条会盖住右下角的铲子按钮。因为 `screen_ui_layer` 是 **CanvasLayer**，
绘制顺序 = 兄弟的 `add_child` 顺序（后画 = 上层）。
于是 `level_tip` 排在**铲子按钮之前**建，铲子永远画在底条之上；
提示本身 `MOUSE_FILTER_IGNORE`，底条区域里的点击照样命中铲子。
（半透明叠层与"要被它盖住的控件"的先后 = 一条 `add_child` 顺序的纪律。）

### 4.110 ★ 提示"什么时候必须消失"要做成**按条声明的数据**，不要全局猜

业主的规格是"有持续时间与**提前消失条件**，缺省提前消失条件 false"。
若做成"全局到点就收"，将来一条**不许提前收**的提示（比如剧情句）就无处安放。
做法：`show_tip(text, duration_cs, flicker, dismiss_early)`，
`request_dismiss()` **只对声明了 `dismiss_early` 的那一条**生效。
四个时机（选取 / 种植 / 喂叶绿素 / 铲除）收敛到 `Battle._dismiss_level_tip()` 一个入口。
⚠ 铲除要与"取消铲子"分开：`_use_shovel()` **真铲掉了东西**才收
（点不合法位置也会走 `_clear_hand()`，但那不是"铲除植物"）。

### 4.111 ★★★ 第 62 轮：`--script` 模式下 `create_timer` **从不倒计时**（0ms 触发）

第 62 轮想让探针"等 0.5 秒再看截图"，写 `await create_timer(0.5)` —— 结果
**0ms 就继续执行了**，截图全是初始帧。最小复现（`tmp_timer_minimal.gd`）：

```gdscript
extends SceneTree
func _initialize():
    var t := Time.get_ticks_msec()
    await create_timer(0.5)
    print("elapsed = ", Time.get_ticks_msec() - t)   # 输出 0，不是 500
```

**与 `--headless` 无关**（GUI 版同样 0ms）：`--script` 走的是 `SceneTree` 自定义主循环，
`create_timer` 挂在场景树上，而这个主循环**不推进定时器**。
✅ 探针里等时间一律改用 **`physics_frame` 计数**（`for i in N: await physics_frame`，
N = 秒数 × `physics_ticks_per_second`）。`--script` 脚本能信的只有 `process_frame` /
`physics_frame` 这两级循环回调。

### 4.112 ★★ 第 62 轮：**探针第一件事就是 `ProfileManager.reset_for_test()`**，否则污染业主存档

第 62 轮第一个探针跑完，业主的 `user://` 存档里多了一份 `tmp_probe_saves` 目录
（`reset_for_test` 写进了真实用户目录，因为那次忘了在脚本最开头调用它）。
`--script` 探针会**真的读写 `user://`**（切场景、读关卡进度、写设置），
与游戏正式运行**完全同一套目录**。
✅ 纪律：**每个 `extends SceneTree` 的探针，第一件事（`_initialize()` 里、
任何 `load()` / 场景实例化之前）就是
`ProfileManager.reset_for_test("user://tmp_probe_saves")`**；
跑完再清理该目录。承 4.103（别在业主真实目录上做"清空重来"实验）——
这条是它的**正面版本**：主动隔离，而不是事后道歉。

### 4.113 ★ 第 62 轮：**未标注类型的对象变量（`var _wp = null`）调方法返回 Variant，`:=` 直接 parse error**

4.5（`Dictionary.get()` 返回 Variant、`:=` 让整行失效）的**同源新长相**：
本轮探针里 `var _wp = null` 先建占位、稍后赋真对象，于是
`var fw := _wp.flag_waves()` 报
"cannot infer type of := ... where the right side is a Variant"——
**未加类型标注的变量，其方法调用一律返回 Variant**，不管它装的是什么。
✅ 两种修法：占位就写类型（`var _wp: WaveProgressBar = null`），
或 `:=` 行显式标类型（`var fw: Array = _wp.flag_waves()`）。
**给引用型成员写 `: Type` 永远不亏**——它同时是文档和编译期检查。


### 4.114 ★★★ 第 67 轮：`FontVariation.variation_opentype` 的键**必须是整数**，字符串会**静默失效**

想给可变字体（带 `wght` 轴）换字重，写成这样：

```gdscript
# ❌ 错：字重纹丝不动，而且**不报任何错**
variation.variation_opentype = {"wght": 700}

# ✅ 对：标签必须是 32 位整数（"wght" 四个 ASCII 码拼成的数值）
const WGHT_AXIS_TAG := 2003265652
variation.variation_opentype = {WGHT_AXIS_TAG: 700}
```

**为什么**：OpenType 的轴标签在字体文件里是 4 字节 tag，Godot 的接口用整数值表示。
传字符串时 Godot **找不到对应的轴**，于是安静地按默认字重渲染 —— 没有警告、没有报错。

**怎么验**（本轮用的方法）：**别看宽度，看墨色像素**。
CJK 是全角等宽的，换字重**宽度不变**；要数渲染出来的黑像素数量：

```gdscript
var count := 0
for y in range(img.get_height()):
    for x in range(img.get_width()):
        if img.get_pixel(x, y).a > 0.5:
            count += 1
```

本轮实测：整数键下 `wght=100/400/700/900` 的墨色像素 **196 / 236 / 363 / 422**
单调递增；字符串键下**恒定不变**。

### 4.115 ★★★ 第 67 轮：字体导入的 `allow_system_fallback` 默认是 `true` —— 那等于"回滚"换个地方发生

Godot 导入 `.ttf` 时生成的 `.import` 里，`allow_system_fallback=true` 是**默认值**。
它的含义是：**这个字体里没有的字符，Godot 会去操作系统里找**。

所以如果只是把字体文件放进游戏、却没关掉这个开关，
"设备没装字体就换一副脸"的老毛病**依然存在** —— 只是从"家族链回滚"
变成了"Godot 自己去系统里翻"。

**正确做法**：把 `fonts/*.ttf.import` 里的 `allow_system_fallback` 改成 `false`。
`tools/subset_fonts.py` 的 `_patch_import_params()` 会自动做这件事
（跑脚本时顺便改 `.import`）。

⚠ 另外 `hinting` 默认是 `3`（Full），像素风小字号下会糊，
本工程统一改成 `1`（Light）。

### 4.116 ★ 第 67 轮：`load()` 拿到的 `FontFile` 是**共享实例**，改了会污染所有使用者

`load("res://fonts/X.ttf")` 返回的 `FontFile` **全工程共用一个**。
直接给它设 `fallbacks` 或 `variation_opentype`，
会让**所有用到这个字体的样式**一起被改掉（不同样式的回退链互相串台）。

**正确做法**：每个使用者自己包一层 `FontVariation`：

```gdscript
var variation := FontVariation.new()
variation.base_font = _load_file(path)      # 共享实例，只读
variation.variation_opentype = {WGHT_AXIS_TAG: weight}   # 状态在 wrapper 上
variation.fallbacks = [next_variation]
```

`core/fonts.gd` 的 `_slot_font()` 就是这么做的。

### 第 60 轮交付状态

| 项 | 状态 |
|---|---|
| 关卡内提示（黑 50% 底条 / 奶白字 / 换行 / 闪烁 / 500 厘秒 / 单条取代） | ✅ `ui/level_tip.gd`（新文件） |
| 四个提前消失时机（选取 / 种植 / 喂叶绿素 / 铲除） | ✅ `gameplay/battle/battle.gd::_dismiss_level_tip()` 五处接线，只收 `dismiss_early = true` 的 |
| 第 41 轮 `FadingMessage` 提示整体退役 | ✅ `ui/seed_pack.gd` / `ui/plant_food_hud.gd` 共 **−167 行**（文案键未动） |
| 关卡名称 + 难度（上方居中 / READY 播完后显示 / 白字黑描边 + 难度色） | ✅ `ui/level_title.gd`（新文件）+ `core/difficulty.gd` 取色 |
| 命名三模式（custom_name 覆盖 / 冒险 `第 %s 关`·`Level %s` / 其余显原始 id） | ✅ `LevelTitle.display_name()` / `id_token()` + `LevelData.custom_name` + 两个新翻译键（已 `--import`） |
| 波次进度条（标题下方 / 从右往左填 / 33% 白刻痕 / 红旗 `wave_deployed` 升旗） | ✅ `ui/wave_progress_bar.gd`（新文件），总波数与旗帜波全从关卡数据读 |
| 验证 | ✅ 临时自测 `verify_round60.gd` **65 项断言 / 0 失败**；离屏探针 **9 项像素断言 / 0 失败** + **4 张证据图**（`probes/round60_*.png`）逐张看过；`--check-only` **126 脚本 0 问题**；`--verify` **47 项通过**；冒烟退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收这两项**（清单见第 8 节第 1 条）—— 判的是观感与手感。
2. **给增益设计并接入玩法**（14.4 第 72 项）。
3. **补条目内容**：BOSS 条目（`is_boss = true`）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体、融合"多产物"、植物悬停简介、调试叠层遮挡伤害数字、
   **冒险模式的开场演出**。


### 4.117 ★★★ 第 68 轮：验证「系统字体兜底有没有生效」**必须先关掉 `allow_system_fallback`**

想验证"内置字体缺字时会不会落到系统字体"，如果直接拿一个
`load_dynamic_font()` 出来的 `FontFile` 去测，会得到**误导性的结论**：

```gdscript
var ff := FontFile.new()
ff.load_dynamic_font("某个只含常用字的字体.ttf")
# ⚠ 这里 ff.allow_system_fallback 默认是 **true**！
#    于是「内置直连」也能画出生僻字 → 看起来"兜底没用"（其实是你自己开了全局回退）
```

**正确做法**（本轮踩过）：

```gdscript
ff.allow_system_fallback = false      # ← 关键：模拟工程 .import 里的设置
```

工程的 `.import` 里已经是 `false`（见 4.115），所以**在工程里跑**时天然是对的 ——
但**临时探针**里用 `load_dynamic_font()` 造出来的 `FontFile` 默认是 `true`，
不显式关掉就会误判。

⚠ **判据**：关掉之后，"内置直连"的 `has_char('龘')` 是 **false**，
"内置链 + 系统兜底"的是 **true** —— 两者不同才说明兜底真的在工作。

### 4.118 ★ 第 68 轮：`fontTools.varLib` 合成可变字体**要求各 master 轮廓逐点兼容**

想把一个分字重的静态家族（如鸿蒙黑体的 6 个字重）合成成一个可变字体时，
`varLib` 要求各 master 的**轮廓拓扑完全一致**（点数、轮廓数都相同），
否则插值会算出坏字形。

**鸿蒙黑体就过不了这一关** —— 差异集中在 `uni1EA0`~`uni1EB6`
（越南语组合附加符号）、`Abreve`、`Aogonek` 这些罕见字形上。

**症状**：`varLib.build()` 抛 `VarLibValidationError`，或者合成出来的字体
在某些字上明显变形。

**正确做法**：**先做兼容预检**再合成（`tools/subset_fonts.py` 的
`_outline_profile()` 就是干这个的）—— 不兼容就**老实按静态字重分文件**，
不要强行合成。

判据函数：比较每个字形的 `(坐标点数, 轮廓数)`。

## 22. 第 61 轮（2026-10-22）的补充教训与交付状态

### 补充教训

- ★ **第 60 轮那三条探针教训（4.104 / 4.106 / 4.108）本轮全部按规程执行，一次通过**：
  离屏像素探针用 **GUI 版 exe** 跑（`--headless` 图像全空，4.104）；
  读图时序"等语义状态 → `await process_frame` → `await RenderingServer.frame_post_draw`
  → 读图"三行一个不能少（4.106）；等"游戏正式开始"等的是 `level_title.visible == true`
  这个**语义等价物**，而不是"动画节点还在不在"这类实现细节（4.108）。
  这三条从"踩坑记录"升级为**可复用规程**；下一轮要看像素，按 4.104（GUI 版 exe）+
  4.106（三行时序）+ 4.108（等语义状态）组织即可，本轮探针的结构
  （实例化真实 `battle.tscn` → 等 `level_title.visible` → 按世界坐标经
  `get_global_transform_with_canvas()` 换算屏幕坐标采样 → 多数决）可以直接沿用
  （脚本本体按惯例提交前删除，只留证据图）。
- 小坑：`var viewport := battle.get_viewport()` 会 **parse error**
  （`battle` 是无类型对象，方法返回值推不出类型）—— 这就是 **4.5** 那条教训的
  另一种长相，显式写 `var viewport: Viewport = battle.get_viewport()` 即可。
- 探针采样点用 `clampi()` 夹在图像范围内之前，先断言"全部采样点都落在画面内"：
  夹取会**静默**取到边缘像素，让断言失去意义（本轮有专门一条）。

### 第 61 轮交付状态

| 项 | 状态 |
|---|---|
| 裸泥土地行底色 = 泥土棕 `#80684b` | ✅ `ui/debug_paint.gd::COLOR_DIRT`（`Color(128/255, 104/255, 75/255)`，与 `Color.html()` 逐位一致） |
| 裸泥土地行描边与土地色更接近 = `#6a5a40` | ✅ `ui/debug_paint.gd::COLOR_DIRT_STROKE`（性质断言：到泥土色距离 0.0123 << 草坪描边的 0.0820） |
| 判据不另立（与种植 / 出怪同一问） | ✅ `LevelData.is_lawn_row()` 唯一入口；`level == null` / 无 `is_lawn_row` 时全部行按草坪画（向后兼容） |
| 逐行绘制（底色 + 格线描边） | ✅ `_draw_zones()` 逐行填色、`_draw_grid()` 逐行分段；交界线取"下一行"的描边（有像素断言） |
| 观感兼容（全草坪关逐像素不变） | ✅ 逐行分段首尾相接；1-1 逐行底色 / 描边色串断言均为 `GGGGG`（逻辑层）；像素层探针跑教程-1（泥土行真正上屏的那一关） |
| 接线 | ✅ `battle.gd::_build_nodes()` 在 `add_child` 前传 `level`（源码级断言：无遗漏的旧调用形式） |
| 验证 | ✅ 临时自测 `verify_round61.gd` **19 项断言 / 0 失败**；离屏像素探针 **12 项断言 / 0 失败** + **1 张证据图**（`probes/round61_dirt_visual.png`）逐像素看过；`--check-only` **129 脚本 0 问题**；`-- --verify` **47 项通过** |

### 下一步（接手的人从这里开始）

1. **实机验收泥土行**（清单见第 8 节第 1 条）—— 判的是观感：教程-1 四行泥土棕 + 中间一行绿，1-1 五行全绿且与之前一致。
2. **给增益设计并接入玩法**（14.4 第 72 项）。
3. **补条目内容**：BOSS 条目（`is_boss = true`）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体、融合"多产物"、植物悬停简介、调试叠层遮挡伤害数字、
   **冒险模式的开场演出**。

## 23. 第 62 轮（2026-10-22）的补充教训与交付状态

### 补充教训

- ★★★ **`--script` 模式下 `create_timer` 从不倒计时**（0ms 触发，与 `--headless` 无关）——
  本轮最大的时间黑洞：升旗计时器改造最初想用 `create_timer` 等，探针里等 0.5s 直接 0ms
  过了，截图全是初始帧。最小复现 + 修法见 **4.111**（改用 `physics_frame` 计数）。
  推论：`--script` 脚本里**只有 `process_frame` / `physics_frame` 两级循环回调可信**，
  任何"过一会儿再看"都要自己数帧。
- ★★ **探针第一件事必须 `ProfileManager.reset_for_test()`**：本轮有一个探针忘了在最开头
  隔离，往业主真实 `user://` 里写了 `tmp_probe_saves`（已清理）。纪律见 **4.112**。
- ★ **`:=` 推断在"未标注类型的对象变量"上照样翻车**（`var _wp = null` →
  方法返回 Variant → parse error），见 **4.113**；引用型成员一律写 `: Type`。
- ★ **旗杆顶端的几何细节**：`wave_progress_bar` 的旗杆在 rise=0 时**顶端正落在条顶边框行**
  （控件顶 +8）—— 断言"条上方没有红旗"时，区域边界必须取在**边框行之上一行**，
  否则杆顶 1 行会被误算（本轮截图 ② 因此挂过一次，28/28 复跑通过）。
  这条已写进设计文档 16.66 与 STYLE_GUIDE 6.22。
- 离屏截图三件套（GUI 版 exe + `SubViewport` 480×270 + `frame_post_draw` 两帧）
  本轮直接复用第 61 轮结构，零改动通过；**`--verify` 47 项 / 冒烟退出码 0 /
  `--check-only` 全量 131 脚本（含 5 个 tmp 探针）0 问题**。

### 第 62 轮交付状态

| 项 | 状态 |
|---|---|
| 进度条填充改 `wave_started` 驱动（`wave_cleared` 几乎不触发） | ✅ `ui/wave_progress_bar.gd::_on_wave_started`（接线移出 + 注释写明语义：本波开始即填充） |
| 旗帜恒朝上朝右 + 旗+杆整组纯平移 | ✅ `_draw_flag()` 重写：旗面与杆相对位置锁死，`bottom = lerpf(...)` 只做整组 y 平移；升到位整组浮出条顶 2 像素 |
| 旗帜波刻痕 = 不透明淡黄 `#ffeb8c` | ✅ `COLOR_TICK_FLAG`（`Color(1.0, 235/255, 140/255)`），与红旗同 x；33% 白刻痕保留给普通波 |
| 提示框上下内边距分离可调 | ✅ `ui/level_tip.gd`：`PAD_Y` → `PAD_TOP` / `PAD_BOTTOM`（各 4.0，按实测顶距排、不居中对称），box 高度 = 文字块 + 两者之和 |
| 选关界面记忆上次退出的场景 | ✅ `core/player_profile.gd::last_level_select_scene`（+ 存档迁移缺省）+ `ui/level_select_panel.gd` 三态回落（本次会话 > 档案记忆 > 默认）+ 闸门（只记真正进过的场景） |
| 升旗动画游戏时间化 | ✅ `gameplay/battle/battle.gd::_tick_cs()` 驱动（100 厘秒 = 10 物理步，`FLAG_RISE_CS`），`create_timer` 退役；十倍速下同步 |
| 验证 | ✅ 离屏截图探针 **27 / 18 / 28 三批断言全过** + **3 张证据图**（`probes/round62_tip_box.png` / `round62_wave_bar_mid.png` / `round62_wave_bar_flag.png`）逐张目检；`--check-only` 全量 **0 问题**；`--verify` **47 项通过**；冒烟退出码 0 |

### 下一步（接手的人从这里开始）

1. **实机验收这五项修订 + 泥土行**（清单见第 8 节第 1、2 条）—— 判的是观感。
2. **给增益设计并接入玩法**（14.4 第 72 项）。
3. **补条目内容**：BOSS 条目（`is_boss = true`）、场景条目（`data/almanac/*.tres`）。
4. 老话题：迷雾本体、融合"多产物"、植物悬停简介、调试叠层遮挡伤害数字、
   **冒险模式的开场演出**。

---

## 24. 第 64 轮（2026-10-22）的补充教训与交付状态

> 第 64 轮给关卡内加了 **拖曳操作**，并配了一个 **「允许拖曳操作」设置**
> 与一个 **手上东西的指针预览**。设计文档见 **16.67**。

### 24.1 本轮的三条硬约束（业主明确要求的"不许动"）

1. **`gameplay/battle/hand.gd` 一字未改。** 业主要求那份"拿起到手上"的逻辑
   *"不要和这个逻辑产生冲突也不要删掉/拆毁"*。做法是**架构上隔离**而不是小心绕开：
   新文件 `gameplay/battle/drag_controller.gd` 全程**不碰 `hand.gd` 的任何字段**，
   它只是一台"记路"的机器（从哪个来源按下、指针在哪、位移超没超阈值）。
   真正的拿起/放下永远走 `hand.gd` 既有方法。
2. **点选路径逐像素不变。** 移动阈值（6 设计像素）把两种手势分成互不重叠的两条路：
   位移 <= 阈值走点选（原 `Control._gui_input()` 一字未改），> 阈值才拖曳接管。
3. **拖曳失败必须"放回"。** 拖曳落点分派后**无条件 `_clear_hand()`** ——
   这是拖曳与点选**唯一**的行为差异（点选仍保留第 23 轮"种失败保持选中"）。

### 24.2 两个必须记住的坑

1. ⚠ **GDScript 的 `Vector2` 是值类型，按值传递** —— 在函数里改了坐标**回不到调用方**。
   本轮 `_drag_pointer_down(event, screen_pos)` 因此把落点算成了恒定的 `(0,0)`。
   修法：**改成返回数组** `Array`（`[位置]` 或 `[]`），调用方用 `.is_empty()` 判空。
   凡是"要传坐标回去"的函数，一律**返回数组**，不要靠参数。
2. ⚠ **无类型成员 + `:=` = 解析期报错**（业主实测撞上）：
   `var drag_controller = null` 是 `Variant`，对它调方法再 `:=` 推断就会报
   *"Cannot infer the type of ... because the value doesn't have a set type."*。
   **修法**：新成员一律写**显式类型**（`var x: SomePreloadConst = null`）；
   既有成员那处按本文件口径写显式类型（`var cell: Vector2i = ...`）。
   ⚠ **同类问题常常不止一处** —— 修完第一处，第二处会接着报，先扫一遍。
3. ⚠ **`has_selection()` 的语义是"手上有东西"** —— 写 `not _hand.has_selection()`
   会让"有东西时不画"整个反过来。**先读实现再写调用**。
4. ⚠ **拖曳排在 `_handle_ui_input()` 之前，就必须自己补判模态** ——
   暂停 / 失败 / 通关界面开着时，拖曳本来会被"模态优先"挡住，但**拖曳在它之前**，
   所以挡不住。修法：`_drag_input_allowed()` 里自己判
   `GameSettings.allow_drag_operations` + `prebattle_active()` + `game_flow_ui.is_blocking()`。
   同理，右键 / 中键会把拖曳状态留在半空 —— `_drag_continue()` 遇非左键要
   `drag_controller.reset()` **并放行**该事件。

### 24.3 第 64 轮交付状态

| 项 | 状态 |
|---|---|
| 拖曳操作（植物卡 / 铲子 / 叶绿素，**含奇兵卡**） | ✅ `gameplay/battle/drag_controller.gd`（新，状态机）+ `gameplay/battle/battle.gd` 第 64 轮专区（`_handle_drag_input` / `_drag_begin` / `_drag_continue` / `_finish_drag` / `_drag_apply_at_cell` / `_drag_source_at` / `_drag_toggle_source`）；`hand.gd` **未改** |
| 移动阈值手势分离 | ✅ `THRESHOLD_DESIGN_PX := 6.0`（`drag_controller.gd`），实际像素 = `6.0 * ScreenUiLayer.scale_of()` |
| 按下即拿起 / 推迟 toggle | ✅ `_drag_begin()` 走**与点击同一个入口**（`SeedPack.press_card()` / `Hand.toggle_shovel()` / `Hand.toggle_plant_food()`）；`deferred_toggle` 标志位实现推迟 |
| 失败一律放回 + 提示同点选 | ✅ `_finish_drag()` 落点分派后**无条件 `_clear_hand()`**；提示文案复用点选那一条；`_drag_source_already_held()` 挡住"没真拿起来却分派" |
| 来源覆盖（两列卡槽 + 铲子 + 叶绿素） | ✅ `SeedPack.card_index_at_screen()`（新公开入口，常规列 + 奇兵列都问）/ `ShovelButton.button_rect()` / `PlantFoodHud.row_rect()` |
| 设置「允许拖曳操作」（下拉框，缺省开） | ✅ `core/game_settings.gd::allow_drag_operations`（`DEFAULTS` / `GROUPS[GROUP_ACCESS]` / `static var` / `_apply_field_default()` / `to_device_dict()` / `from_dict()`）+ `ui/settings_panel.gd` 辅助功能页 `OptionButton`（`FIELD_ALLOW_DRAG` / `DRAG_OPTIONS` / `GROUP_CHOICE_ACCESS` / `_drag_label()`）+ `translations/strings.csv` 的 `ui.settings.allow_drag` |
| 指针预览 | ✅ `ui/hand_preview.gd`（新，`MOUSE_FILTER_IGNORE`，`z_index = 40`，建在 `game_flow_ui` 之前）；只读 `Hand`；`set_pointer(pos, present)` 两条件同时成立才画；三种画法（卡 / 铲 / 叶绿素） |
| 指针状态推送 | ✅ `Battle._input()` **最前面** `_track_pointer(event)`（任何 early return 之前推），拖曳路径里**不重复推** |
| 「快捷键」三态下拉（追加需求） | ✅ `core/game_settings.gd::key_hints_mode`（int 0/1/2，缺省 0）；`core/key_hints.gd::visible()`（显示维度）/ `shortcuts_enabled()`（生效维度）；`battle.gd::_shortcuts_enabled()` 拦下六个响应点（数字键 / 字母键 / `D` / `F` / `S` / `V`），**`ESC`/空格暂停不受影响**；`ui/settings_panel.gd` 辅助功能页 `OptionButton`（`FIELD_KEY_HINTS_MODE` / `KEY_HINTS_OPTIONS` / `_key_hints_label()`）+ 四个翻译键；旧布尔开关「显示按键提示」**已移除**（旧字段留在存档里做**老存档迁移**：`false` -> "隐藏但启用"） |
| ★ 快捷键隐藏/禁用**在四个按钮上生效**（第二批修的真 bug） | ✅ 根因 = 没人重画（`CanvasItem` 不重画画面就不更新）；`Battle._refresh_key_hints()` 点名重画那五处 + `_on_settings_changed()` 补 `FIELD_KEY_HINTS_MODE` 分支 |
| ★ 同页下拉框**实际宽度相等**（第二批修的真 bug） | ✅ 根因 = `custom_minimum_size` 只是下限；新增 `_option_engine_width()` **实测**引擎最小尺寸（清零下限 → 逐项 `select()` 各量一次 → 取最大 → 还原），且**必须**在 `_layout()` 里再算一次（`_build_rows()` 那一刻字体未就绪）。实测英文视频页 `size.x` **132/132/132/132/132** |
| ★ 指针预览画**植物占位图形** | ✅ `ui/hand_preview.gd` 持有真的 `gameplay/placeholder_visual.gd` 子节点（`_ready()` 预建、`configure()` 每帧摆位），与场上那株完全一致、美术接入自动跟着换 |
| ★ 辅助功能页提示字样**注释掉不删除** | ✅ `ui/settings_panel.gd` 两处注释（`_build_rows()` 的调用点 + `_add_hidden_hint()` 的文档注释），函数体与翻译键 `ui.settings.hidden_hint` 原样保留 |
| ★ 选卡界面**完全不能使用叶绿素** | ✅ `battle.gd::toggle_plant_food()` 加唯一闸门（点 / 按 `F` / 拖 / 拖曳分派四条路全汇到这里）+ `_handle_ui_input()` 把 `prebattle_active()` 闸门提到三按钮最前（原先漏了后面那行叶绿素 HUD） |
| ★ 关卡正式开始前**一律不显示快捷键** | ✅ `core/key_hints.gd::bind_battle()` + `_battle_started()`；`visible()` 第一道就问 `Battle.prebattle_active()`；`Battle._physics_process()` 比对上一帧、变了就 `_refresh_key_hints()`。⚠ **只管显示不管生效** |
| 验证 | ✅ **全部出自真实运行**（Godot 4.7 在 `E://Godot//`）：**全工程 128 个脚本 `--check-only` 0 问题**、`-- --verify` **59 项通过**、无头冒烟退出码 0、0 条 SCRIPT ERROR、引号门禁 0 问题；**临时实机探针 `verify_round64_tmp.gd` 59 项断言 / 0 失败**（实例化真实 `battle.tscn` + 喂真实 `InputEvent`） |

### 24.4 下一步（接手的人从这里开始）

1. **补跑门禁**（本轮欠账）：`--check-only`（全工程脚本解析 0 问题）、
   `-- --verify`（数据自检）、无头冒烟
   （`--wait-intro --wait-ready --quit-after-cs 800`）退出码 0、0 条 SCRIPT ERROR。
2. **实机验收拖曳**（清单见第 8 节"第 64 轮之后最该做的三件事"第 2 条）。
3. **实机验收设置与预览**（同上第 3 条）。
4. 老话题：给增益设计并接入玩法（14.4 第 72 项）、补条目内容
   （BOSS 条目 / 场景条目）、迷雾本体、融合"多产物"、植物悬停简介、
   **冒险模式的开场演出**。


## 25. 第 67 轮（2026-10-31）：字体内置到游戏

### 25.1 这一轮做了什么

| 项 | 状态 |
|---|---|
| 字体文件内置 | ✅ `res://fonts/` 下 11 个裁剪产物（合计约 5.0 MB），**按文件名**取用，不再问系统要字体 |
| 可变字体 | ✅ `RobotoSlab-VF.ttf`（本机 9 个静态实例用 `fontTools.varLib` **合成**，wght 100~900）—— **一个文件顶所有字重** |
| 正文中文字体 | ✅ **鸿蒙黑体** `HarmonyOSSansSC-{Regular,Medium,Bold}.ttf`（第 68 轮，业主指定；源文件在**用户字体目录**） |
| 静态字体 | ✅ 按用到的字重各存一份（Cafeteria 2 档 / Burbank Big 3 档 / HouseofTerror 1 / 仓耳与墨 W04 1 / 荆南波波黑 1） |
| emoji | ✅ `NotoColorEmoji.ttf`（彩色 COLR，156 KB）—— **骰子在所有设备上长得一样**（以前 Windows / Android 各画各的） |
| 取字体机制 | ✅ `core/fonts.gd` 的 **`SLOTS` 槽位表**取代 `FAMILIES` 家族名表；**五步查找顺序不变**；`families_for()` → `files_for()` |
| 旧家族表 | ✅ **整块保留**在 `core/fonts.gd` 末尾（注释停用为 `FAMILIES_LEGACY`），并标注了几个"名字对不上"的坑 |
| 字体来源 | ✅ **业主本机 `C://Windows//Fonts`**（业主确认本机已装全部所需字体） |
| 重建脚本 | ✅ `tools/subset_fonts.py`（扫源码算真实字符集 → 裁剪 → 顺带合成可变字体 → 顺手修 `.import` 参数） |
| Terror 中文 | ✅ **仓耳与墨 W04**（业主指定的新字体，取代方正剪纸简体）—— 按文件名精确指定，不猜家族名 |
| 默认字体资源 | ✅ `theme/default_font.tres` 改成 `FontVariation` + `fallbacks`（表达"Roboto Slab → 鸿蒙黑体 → 系统兜底"） |
| 自检门禁 | ✅ `--verify` 的字体检查改成：文件**存在** + 链非空 + `.tres` 与 `SLOTS[default][zh_CN]` **一致**（顺着 `base_font`/`fallbacks` 走一遍比对） |
| 验证 | ✅ **全部出自真实运行**：整数轴键下 `wght=100→900` 西文宽度 **315→330**、中文墨色像素 **196→422** 单调递增；`fallbacks` 链渲染「A中」都正常；emoji 样式 `has_char(🎲)=true` 而正文 **false**；`burbank_big` 三档取到三个**不同文件**；像素证据图 `probes/round67_fonts_builtin.png`；`-- --verify` **59 项通过** |

### 25.2 接手的人要注意的三件事

1. **`fonts/` 里的是"生成物"，不是手写文件。**
   要改字体请改 `tools/subset_fonts.py` 的 `FONTS` 清单，然后
   `python tools/subset_fonts.py` 重跑（需要 Python + fontTools）。
   `tools/font_sources/` 放本机没装的源字体（**不进 git**，且有 `.gdignore` 让 Godot 跳过导入）。

2. **三个坑**（详见 4.114 / 4.115 / 4.116）：
   - `variation_opentype` 的键**必须是整数**（`2003265652`），字符串**静默失效**；
   - 字体 `.import` 里 **`allow_system_fallback=false`** —— 不然"回滚"换个地方发生；
   - `load()` 的 `FontFile` 是**共享实例**，每个使用者自己包一层 `FontVariation`。

3. **中文字符集**：正文用的 `HarmonyOSSansSC-*.ttf` 带 **GB2312 全集**（6763 汉字，
   三档各约 1.67 MB），为的是玩家自取档案名时能打出常用字。
   若要缩小体积，改 `tools/subset_fonts.py` 的 `CHARSETS["cjk"]`
   （去掉 `_gb2312()` 就是"仅工程用字"，三档各约 320 KB ——
   但玩家输入的常用字会落到**系统字体**，外观与内置字体不一致）。
4. ★ **改字体先看 `docs/FONT_GUIDE.md`**（第 68 轮新增的专门指南）。


## 26. 第 68 轮（2026-10-31）：鸿蒙黑体 + 生僻字系统兜底 + 字体管理文档

### 26.1 这一轮做了什么

| 项 | 状态 |
|---|---|
| 正文中文字体 | ✅ 从**思源黑体**（Noto Sans SC）换成 **鸿蒙黑体 HarmonyOS Sans SC**（业主指定）。引入 **regular + bold**（业主要求的两个字重）+ **medium**（工程里 `Fonts.medium()` 用到 500 字重） |
| 为何不用可变字体 | ⚠ 实测**鸿蒙黑体各字重轮廓互不兼容**（差异在越南语组合附加符号等罕见字形），`fontTools.varLib` 合成**直接报错** —— 所以按静态字重分文件 |
| 源字体位置 | ⚠ **不在 `C://Windows//Fonts`**，在**用户字体目录** `%LOCALAPPDATA%\Microsoft\Windows\Fonts\`。脚本查找顺序已扩成三处（`font_sources/` → 用户字体目录 → 系统字体目录） |
| ★ 生僻字兜底 | ✅ 内置字体链**末尾**挂**系统字体兜底槽**（`{"system_fallback": true}`）。玩家自取档案名打的生僻字 → **玩家设备自己的系统字体**，**不显示豆腐块**。逐字回退天然实现，**不用改任何绘制代码** |
| 兜底家族名 | `SYSTEM_FALLBACK_FAMILIES`：`HarmonyOS Sans SC` → `Microsoft YaHei UI` → `PingFang SC` → `Noto Sans CJK SC` → `Heiti SC` → `SimHei` → **`sans-serif`**（通用别名，最后保底） |
| ★ 字体管理文档 | ✅ **新增 `docs/FONT_GUIDE.md`** —— 专门讲「怎么增加 / 替换字体」 |
| 静态字重"就近取" | ✅ 修好：原来"精确匹配，缺了退第一档"，现按**代表字重与目标字重的距离**排序（只有 regular/bold 的家族请求 500 字重时现在拿 **bold**）；档位名扩到五档（`light`/`regular`/`medium`/`bold`/`black`） |
| `--verify` 门禁 | ✅ 新增 `Fonts.files_for_weight()`（对标"某字重下真正用哪个文件"）；门禁改为比**常规字重**；另加"两边都要有系统兜底槽"一条 |
| 验证 | ✅ **全部出自真实运行**：像素证据图 `probes/round68_harmony.png`（鸿蒙黑体三档字重）与 `probes/round68_fallback.png`（三行对照：内置链的「龘」= 完整汉字 / 内置直连的「龘」= **十六进制豆腐块**）；`龘` 在所有正文样式下 `has_char=true`、`🎲` 在正文样式下**仍为 false**；`-- --verify` **59 项通过** |

### 26.2 接手的人要注意的三件事

1. **改字体先读 `docs/FONT_GUIDE.md`** —— 里面有完整流程（改清单 → 跑脚本 → 改槽位表 →
   `--import` → `--verify`）、四个字符集的区别、可变字体的合成条件、五个坑。

2. ⚠ **验证"系统兜底有没有生效"必须显式关掉系统回退**：
   字体默认 `allow_system_fallback = true`，开着的话连"内置直连"也能画出生僻字，
   会**误判"兜底没用"**。工程的 `.import` 里已经是 `false`（见 HANDOFF 4.115）。

3. ⚠ **第一次加新字体要跑两遍脚本**：`.ttf` 还没有 `.import` 时脚本改不了参数，
   要先 `--import` 生成 `.import`，再跑脚本，再 `--import`（详见 FONT_GUIDE 5.1）。


---

## 27. ★ 第 69 轮（2026-11-04）：图鉴功能改进 —— **8 条需求的根因与待办**

> ✅ **已全部落地**（2026-11-05，第 29 节有交付状态表）。这一节保留为**根因分析**（仍然值得读）。

> **本轮只梳理需求，一行代码都没改。** 业主要求：*"你这一次先梳理我的需求，暂时不做任何事"*
> —— 于是这一节就是**动手前的施工图**：8 条需求各自的**根因（落到文件+行号）**、
> 业主的 4 条答复、按依赖排好序的**待办清单**、以及探针查出来的**一个既有 bug**。

### 27.1 一句话现状

图鉴（`ui/almanac_panel.gd` 2401 行 + `core/almanac.gd` 807 行）能看能翻，
但**详情页这一层坏得最厉害**：文字会残留、按钮按了没反应、融合配方是空色块。

### 27.2 八条需求的根因（逐条核对到代码）

| # | 业主的需求 | 根因（文件 + 行号） |
|---|---|---|
| 1 | 退出条目后介绍文字没清除（图 1） | `ui/almanac_panel.gd:311` 的 `_refresh()` **从不把 `_detail_body_layer` 置 `visible=false`**。那个裁剪层是第 57 轮加的子 `Control`（`:247-253`），画上去的绘制命令会一直留着 → 上一条植物的简介/故事**原样留在屏幕上**压着列表 |
| 2 | 详情页翻页按钮不工作（图 2） | `:1226-1239` 的 `_activate()` 把箭头接到了**第 57 轮的"滚动正文"**（`_page_scroll`），最左/最右接到了"滚到顶/底"；业主要的是**切换条目**。另外 `navigate_detail()`（`:409-421`）只按**当前小类**夹取，跨不了「常规→融合→奇兵」 |
| 3 | 植物「融合」页配方没显示（图 3） | **数据是对的**（`--verify` 已核对）。是绘制画错了画布：融合正文画在裁剪层里（`_target()` = 裁剪层），但 `_draw_shape()`（`:1389`）与 `_draw_wrapped_centered()`（`:1787`）**写死 `self`** → 在别人的 draw 信号里调 `self.draw_*()` 非法 → **被引擎丢弃**。⭐ 放大截图完全吻合：底色、`+`、`=`、标题都在（都走 `_target()`），**只有图标和名字没了**（走 `self`） |
| 4 | 新的键盘/滚轮翻页 | `:1151-1173` 只认 `KEY_LEFT`/`KEY_RIGHT`（且在详情页是滚正文），**没有** A/D 键、**没有** Ctrl/Shift |
| 5 | 翻页按钮挪到页面下方（图 4） | 四个按钮现在都在**屏幕左右边缘**：`_arrow_rect()`（`:862`）+ `_firstlast_rect()`（`:883`）。底部已有 `_detail_counter_rect()`（`:895`）可并排 |
| 6 | 僵尸/场景不显示「融合」页签 | `core/almanac.gd:401` —— `CATEGORY_PLANTS, CATEGORY_ZOMBIES` **共用一段** → **僵尸现在会显示融合页签**（场景已是 3 个 ✅） |
| 7 | 详细条目标题改 burbank_big | `:1889` 用的是 `STYLE_DEFAULT` 粗体 |
| 8 | 费用徽章左上角/叶绿素紫色/字体 burbank_big | `:1745-1767` 的 `_draw_card_badge()`：位置写死右上角、叶绿素写死 `Color(0.62,1.0,0.20)`（绿）、阳光写死 `Color(1.0,0.80,0.24)`、数字用 default 粗体 |

### 27.3 ★ 探针查出来的**既有 bug**（不在 8 条里，但会挡住需求 4）

**从选关界面打开图鉴时，方向键 / A / D 被选关面板吃掉，图鉴收不到。**

无头探针（在 `%TEMP%` 建临时工程，**没碰工作工程**）实测两条事实：

```
ORDER=HIDDEN,EARLIER,LATER   # 输入分发 = 逆树序（后加的兄弟先收到）；隐藏节点照样收得到
ORDER=LEVEL_SELECT_ACCEPTS   # 先收到的那个 accept_event() 之后，后面的全收不到
```

链条：`scenes/main.gd:260` 先加 almanac_panel、`:270` 后加 level_select → **逆树序 ⇒ 选关先收**；
`_open_almanac()`（`:314-324`）只把选关 `visible = false`、**没置 `_open = false`**；
`ui/level_select_panel.gd:708` 的 `_unhandled_key_input()` **只判 `_open` 不判 `visible`** →
对 LEFT/RIGHT 调 `accept_event()` → **图鉴再也收不到方向键**（ESC 同理，会把选关关掉）。

**修法：** ① `level_select` / `profile_panel` / `settings_panel` 的 `_unhandled_key_input()` 加 `visible` 守卫；
② `main.gd::_open_almanac()` 打开图鉴时关掉底层键盘处理、关闭时恢复。

### 27.4 业主的 4 条答复（2026-11-04，已确认）

| # | 问题 | 答复 |
|---|---|---|
| 1 | 植物融合页签 vs 第 58 轮"未解锁就锁住"的规则 | **永远显示**；未解锁时**置灰、点不动**（Ctrl 翻页跳过、点击给提示"没有解锁植物融合功能"），已解锁则正常。僵尸/场景**永远不显示** |
| 2 | 「翻到最左/最右」按钮 = 整栏首末 还是 Shift 语义？ | **两者改成完全相同**（= Shift+方向键） |
| 3 | 跨小类按什么顺序？ | **按标签页顺序**（常规→融合→奇兵） |
| 4 | 滚轮 vs 第 57 轮"正文可滚动" | 空格/Ctrl/Shift **都没按** → 滚轮**滚正文**；**空格**按住 → 滚轮**翻条目**；Ctrl/Shift 按住 → 按原需求 |

### 27.5 导航模型（落地的唯一依据）

**大类 = 一条按小类标签页顺序排开的扁平序列**，只含**玩家已解锁可查看**的条目：

```
植物：常规植物(可查看的) → 融合植物(可查看的) → 奇兵植物(可查看的)
```

| 输入 | 行为 |
|---|---|
| `A` / `←` / 上一条按钮 | 上一条；到本小类末尾**跨到下一个小类的第一条**；全局末尾回绕到第一条 |
| `D` / `→` / 下一条按钮 | 下一条；到本小类开头**跨到上一个小类的最后一条**；全局开头回绕到最后一条 |
| `Ctrl` + 方向键/A/D | 在 简介/详细/融合(若有)/故事 之间翻；第一页向上翻 → 上一条；最后一页向下翻 → 下一条（**融合页签锁定时跳过**） |
| `Shift` + 方向键/A/D | 跳到**当前小类**的第一/最后一条；已在当前小类首/末 → 跳到**上/下一个小类**的最后/第一条；已在全局首/末 → 回绕 |
| 滚轮（**空格/Ctrl/Shift 都没按**） | **滚动详情页正文**（第 57 轮行为保留） |
| 空格 + 滚轮 | 翻条目（同 A/D 行） |
| Ctrl / Shift + 滚轮 | 同对应行 |

**「翻到最左 / 最右」按钮 = 与 `Shift`+方向键完全相同。**
**以上所有翻页都跳过锁定（不可查看）条目。**

### 27.6 待办清单（按依赖排序；**每完成一项提交一次 git**）

| # | 任务 | 依赖 | 触及文件 |
|---|---|---|---|
| A | **需求 3**：`_draw_shape()` / `_draw_wrapped_centered()` 改用 `_target()` | — | `ui/almanac_panel.gd` |
| B | **需求 1**：离开详情页时隐藏 `_detail_body_layer` | — | `ui/almanac_panel.gd` |
| C | **既有 bug**：隐藏的选关面板仍吃方向键（见 27.3） | — | `ui/level_select_panel.gd`、`scenes/main.gd` |
| D | **需求 6 之一**：`detail_tabs()` 拆开"列出"与"可访问"；僵尸去掉融合页签；同步 `tools/verify_data.gd` 的断言（僵尸 4 → 3） | — | `core/almanac.gd`、`tools/verify_data.gd` |
| E | **需求 4+2 的模型**：`core/almanac.gd` 加"可查看条目扁平序列"；`navigate_detail()` 改跨小类翻条目 | D | `core/almanac.gd`、`ui/almanac_panel.gd` |
| F | **需求 5**：详情页底部一行放「最左/上一条/计数/下一条/最右」，删掉屏幕两侧箭头 | E | `ui/almanac_panel.gd` |
| G | **需求 4 的键盘层**：A/D 键、Ctrl/Shift、滚轮四种分支 | E,F | `ui/almanac_panel.gd` |
| H | **需求 7+8**：标题与费用数字改 `burbank_big`；徽章移到左上角；叶绿素改紫并**引用常量**（`ui/seed_pack.gd:166-170` 已有 `SUN_COLOR` / `PLANT_FOOD_COST_COLOR`；`ui/hand_preview.gd:265` 已有引用先例） | — | `ui/almanac_panel.gd` |
| I | **需求 6 之二**：融合页签锁定时置灰 + 点击提示（新增翻译键 + 图鉴自己的提示条） | D | `ui/almanac_panel.gd`、`translations/strings.csv` |
| J | **文档与证据**：五份活文档同步 + `--check-only` / `-- --verify` / 引号门禁 / 实机截图 | 全部 | `docs/*` |

### 27.7 三个待业主拍板的小决策（不阻塞，按默认做也行）

1. **"第 N / M 个"的分母**：改成**整个大类**的可查看总数（跨小类翻页后更自洽），还是保留"当前小类条数"？
   → **默认：整个大类的可查看总数。**
2. **Ctrl+方向键跨条目时停在哪个页签**：从"故事"按 Ctrl+→ 到下一条，停在"故事"还是回"简介"？
   → **默认：停在同一个页签**（没有该页签的类别回落到最后一个）。
3. **方向键的默认行为**：业主只说了"滚轮没按修饰键时滚正文"——
   → **默认：方向键 / A / D 无修饰键时一律翻条目**（照需求 4 字面），
   正文滚动改由**滚轮**（无修饰键）+ **拖曳**承担。
   ⚠ 这会让第 57 轮"方向键也滚动正文"消失 —— 若业主想保留，请指出。

### 27.8 接手的人要注意的三件事

1. **图鉴的正文画在一个 `clip_contents` 子控件里**（第 57 轮的 `_detail_body_layer`）。
   在里面画东西**必须**走 `_target()`（或 `_draw_round_on(canvas,...)` 这类显式传画布的版本）。
   写死 `self` 会被引擎**静默丢弃**（只报一行错误，画不出来）——
   **需求 3 的融合配方空白就是这么来的**。列表页上 `_target()` 恰好等于 `self`，所以同一个
   helper 在两处表现不同，最容易漏。

2. **`core/almanac.gd` 是图鉴的唯一读取模型**（界面只画、不算）。
   "图鉴里有什么、按什么顺序、现在能不能看"**都必须**在这个文件里回答一次；
   界面不要自己遍历 `.tres`、不要自己判断解锁状态。

3. ⚠ **别把"页签列出来了"与"页签能访问"混成一件事**：
   需求 6 要求植物**永远显示**融合页签（未解锁时置灰不可点、Ctrl 翻页跳过、点击给提示），
   而僵尸/场景**永远不显示**。现在的 `fusion_tab_visible(profile)` 一个函数管了两件事，
   **要拆成两个**（第 58 轮那条"融合页签与融合功能同一个开关"的规则仍然成立，
   只是不再用"藏起来"表达"锁住"）。


---

## 28. ★ 第 69 轮续：业主的 3 项拍板 + 5 条新需求（2026-11-04 深夜）

> ✅ **本节已全部落地** —— 交付状态见 **第 29 节**（2026-11-05）。
> 这一节保留为**施工图**（业主的原话与拍板记录仍然有效）。

> 业主答复了 27.7 的三个小决策，并追加了 **5 条新需求**。本节是**第二轮的施工图**。
> 与第 27 节合起来 = 本轮（69 轮）全部待办。
> ✅ **已全部落地**（2026-11-05，第 29 节有交付状态表）。

### 28.1 业主对 27.7 三个小决策的答复（已确认）

| # | 问题 | 答复 |
|---|---|---|
| 1 | "第 N / M 个"的分母 | ⭐ **用一个常量控制**；**目前先做成"当前小类的条数"**；改那个常量即可切成"整个大类的可查看总数"。⚠ 术语：**大类** = 植物 / 僵尸 / 场景 / 增益；**小类** = 常规植物 / 融合植物 / 奇兵植物（业主确认的理解） |
| 2 | Ctrl+方向键跨条目时停在哪个页签 | ⭐ **停在"最近的"一个页签**（不是固定回简介） |
| 3 | 方向键的默认行为 | 由 28.3 的新需求 1 重新定义（见下）—— **旧需求 4 的方向键语义作废** |

### 28.2 ★ 新需求 1：方向键重新分工（**取代**旧需求 4 的方向键部分）

| 键 | 新行为 | 备注 |
|---|---|---|
| **↑ / ↓**（或 **W / S**） | **切换页签**（简介 / 详细 / 融合(若有) / 故事） | ↑=上一页签，↓=下一页签 |
| **← / →**（或 **A / D**） | **切换条目**（上/下一条植物等） | 与旧需求 2 一致 |
| **Shift + 方向键**（或 Shift+W/A/S/D） | **切换到最前 / 最后一个条目** | 与 Shift 的旧语义一致；`Shift+↑`=最后一个，`Shift+↓`=第一个 |
| **Ctrl + 方向键** | **保留**（= 切页签，作为 ↑/↓ 的别名） | 业主明确"Ctrl 保留" |
| **↑/↓ 到两端时** | **溢出到上/下一个植物**（跨过去停在"最近的"页签 = 28.1 第 2 条） | 业主明确"上下键溢出" |

⚠ **与旧需求 4 的冲突（已由业主裁定）**：旧需求 4 写的是"A/←/→/D = 翻条目、Ctrl = 翻页签"。
**新需求 1 把页签切换挪到了 ↑/↓，←/→ 仍然翻条目** —— 两者的**条目切换**部分不冲突，
**页签切换的主键**从 Ctrl 挪到了 ↑/↓（Ctrl 保留为别名）。
⇒ **实现时不要同时保留两套"方向键=翻条目"和"方向键=翻页签"的判断**，
   一律按 28.2 的表来。

**滚轮**（业主 27.4 第 4 条答复仍然有效，**未被新需求 1 推翻**）：
空格 / Ctrl / Shift **都没按** → 滚轮**滚正文**；**空格**按住 → 滚轮**翻条目**；
Ctrl / Shift 按住 → 翻页签 / 首末。

### 28.3 ★ 新需求 2：融合配方里的植物可点击跳转

- 融合页（`DETAIL_FUSION`）里配方芯片上的植物**可点击** → **跳到那个植物的条目**。
- **前提**：那个植物**已解锁、可以查看**（走 `Almanac.entry_locked()` 判据）。
  不可查看的芯片**不可点**（点了不跳；是否给提示见 28.6 的问题 3）。
- 悬停 / 手指经过 / 按住时**高亮**，**用与其他地方统一的高亮样式**
  （现成口径：`ui/almanac_panel.gd` 里卡片悬停用的 `base.lightened(0.14)`，
   按钮用的 `COLOR_*_HOVER`）。
- 跳转后**落在那个植物的「简介」页**（业主已确认）。

### 28.4 ★ 新需求 3：植物「简介」页展示属性条目（数据驱动）

**这是本轮最大的一块，牵涉一个新的数据类。**

业主原话（要点）：
> *"植物的简介界面被预期为展示出它的部分属性条目。植物的 tres 文件里可以显式指定要
> 展示出哪些属性条目：一个『标题』（必选——可以是读取一个属性，然后通过语言翻译文件
> 自动选取对应的标题；或者是使用一个自定义的标题，然后通过语言翻译文件自动选取对应
> 语言的版本。自定义标题应当可以被轻易地定义，而不是写死在代码里），以及要展现的内容
> （可选——如果没有显式设置或者留空，那么自动读取实际的属性；如果有显示设置，通过语言
> 翻译文件自动选取对应语言的版本）。如果没有任何显式指定，那么使用一个缺省值，由植物的
> 类型标签控制。"*

**结构（业主拍板）**：
- 每一条属性条目 = **标题（必选）** + **内容（可选）**。
- **标题**两种来源：① 读一个属性 → 标题从语言翻译文件自动取；② 自定义标题 → 从翻译文件取。
  ★ 自定义标题**要能被轻易定义，不能写死在代码里** ⇒ 它必须是一个**翻译键**，
  写在 `.tres` 里（不是代码里的字面量）。
- **内容**两种来源：① 留空 / 没显式设置 → **自动读取实际属性值**；② 显式设置 → 从翻译文件取。
- **简介页 = 描述文字 + 其下的属性条目列表**（业主明确"追加在下面"；
  `DETAIL_DETAIL` 页那套完整数值表**保持不变**）。

**类型标签 = 由常量定义的那五个**（业主点名，与 `core/tags.gd` 现有的 `ROLE_TAGS` **完全一致**）：
`attacker` / `producer` / `defender` / `supporter` / `trap`。

**缺省值按类型标签走**（业主："对于不同类型的植物，缺省展示的属性条目是对于这个植物来说
『最重要的』那些属性。例如，攻击型植物展示攻击力等，防御型植物展示生命值和防御、抗性等"）：
⇒ 需要一张 **类型标签 → 缺省属性条目清单** 的常量表（放在 `core/almanac.gd`）。
⚠ **数据现状**（实测）：31 株植物里 **28 株有分工标签**，
**`cherrybomb`（樱桃炸弹）与 `doomshroom`（毁灭菇）没有**（只有 special/explosive/fruit/mushroom），
**`torchwood`（火炬树）有两个**（defender + supporter）——
  所以"多类型标签"的规则必须真的能用上（见 28.6 问题 4）。

### 28.5 ★ 新需求 4：「假属性」与新需求 5：类型标签排最前

**新需求 4（假属性）**：
- 只给图鉴简介页显示用，**不影响任何实际玩法数据**。
- 变量名**前面要有一个一眼看出来的前缀** ⇒ 例如 `fake_xxx`。
- 业主对"载体"的答复（**原话**）：
  > *"我的预期：选一个预定义的字段，也可以选一个特有的字段（设计能预定义就尽可能预定义）。
  > 填写的数值不总整数或浮点数，也可能是一些更自由的（能够通过文件来切换成合适的目标语言）
  > 内容，例如『常规（300）』、『中（1.5 秒）』这样的东西。"*

  ⭐ 解读（三条，落到设计）：
  1. **属性条目可以引用两种字段**：**预定义的**（如 `health` / `sun_cost` / `attack_form`）
     或**特有的**（`fake_` 前缀的那些）。
  2. **"设计能预定义就尽可能预定义"** ⇒ 常用属性**尽量做成预定义字段**
     （代码里有一张"属性名 → 标题键 + 取值方式"的表），**假属性只留给真正算不出来、
     需要手写的那几个**。
  3. ⭐ **值不限于数字** ⇒ 属性条目的"内容"**可以是任意字符串**
     （如 `常规（300）`、`中（1.5 秒）`），**并且要能经翻译文件切换语言**。
     ⇒ **取值方式必须支持"格式化的翻译文本"**：键 + 参数
     （工程已有 `Almanac.format_key()` 这套安全格式化，`core/almanac.gd:680`）。

  ⚠ 由此产生的一个**必须问业主**的点：`常规（300）` / `中（1.5 秒）` 这类文本
  里的**数字**是**跟着实际属性自动变**（`300` = 实际冷却秒数），还是**手写死的**？
  —— 前者需要一个"格式化模板 + 实参数值"的机制（翻译键带 `%s`），
  后者只是一串固定文本。**两者实现差别很大**，见 28.6 问题 1。

**新需求 5（类型标签排最前）**：
- **植物的类型标签永远显示在"标签"栏目的最前面**；
- 同一个植物有多个类型标签时，**按字母顺序**排（`torchwood` = defender + supporter）；
- 其余标签再按 **id 的英文字母顺序**排。
- 例：土豆地雷（`trap` + `explosive` + `rhizome`）→ **陷阱型 · 爆炸 · 根茎**
  （现状 `core/almanac.gd::_tags_text()` 直接按 `.tres` 里的书写顺序输出，**没有排序**）。
- ⚠ 只对**植物**生效（僵尸没有类型标签）；"标签栏目"= 详情页数值表里的 `LABEL_TAGS` 那一行。

### 28.6 还需要业主拍板的 4 个点（不阻塞开工；按括号里的默认做也行）

1. ⭐ **假属性里的数字跟不跟实际数据走？**
   例：`中（1.5 秒）` 里的 `1.5` 是**自动取实际冷却秒数**，还是**手写死**？
   → **默认：自动取**（翻译键带 `%s` 占位符，实参数值传进去）——
   这样改了数值译文自动跟着变，符合"设计能预定义就尽可能预定义"。

2. ⭐ **属性条目的"标题"用哪种形式写进 `.tres`？**
   （a）写**属性名**（`health`）→ 标题由代码表自动映射到翻译键；
   （b）直接写**翻译键**（`ui.almanac.attr.my_cool`）→ 最自由，但要开发者自己查键名。
   → **默认：(a) 为主 + (b) 也支持**（用一个前缀区分，如 `key:` 开头就是翻译键）。

3. **融合配方里"不可查看"的芯片，点击时给不给提示？**
   → **默认：给提示**（"该植物尚未解锁"），与"锁定条目置灰不可点"的既有口径一致。

4. **`cherrybomb` / `doomshroom` 没有分工标签，简介页的属性条目怎么定？**
   （a）没有类型标签 ⇒ 用一份**通用缺省**（如 生命值 / 阳光消耗 / 攻击形态）；
   （b）给它们补上 `trap` 标签（数据改动）⇒ 走 trap 的缺省。
   → **默认：(a)**（不改业主的数据）。

5. **新需求 3 追加的「机制详解」段落**（业主深夜追加）：
   > *"详细页在展示具体[数值表]之外，下面再追加一段文字，用来详细介绍一个植物的机制给
   > 玩家（这只是一段文字，没有实际的游戏效果，由语言翻译文件控制它；你实现这个功能时
   > 先按现在的实际去写，如果我不满意，之后我会自己在语言翻译文件里改它）。"*

   ⇒ **「详细」页 = 数值表 + 其下的机制详解段落**。
   - 文本**完全由翻译文件控制**（每株植物一个键），代码只管读与画。
   - 段落**按植物逐个写**：业主说"先按现在的实际去写" ⇒ 实施时要为**每株植物**
     写一段机制说明（中英双语都要）。
   - **数据驱动**：段落键建议走 `ui.almanac.mech.<plant_id>`（与现有的
     `desc.plant.*` / `story.plant.*` 同一套写法）。
   - ⚠ **僵尸 / 场景要不要也有这段？** —— 业主只说了"一个植物的机制"，
     但代码是共用的 ⇒ **默认：植物、僵尸、场景都有**（缺键就不显示那一段）。

### 28.7 本轮新增的待办（接在第 27 节的清单之后）

| # | 任务 | 依赖 | 触及文件 |
|---|---|---|---|
| K | **新需求 1**：方向键重新分工（↑↓=页签 / ←→=条目 / Shift=首末 / Ctrl=页签别名 / ↑↓两端溢出） | E、G | `ui/almanac_panel.gd` |
| L | **新需求 3**：新数据类（属性条目：标题 + 内容）+ `core/almanac.gd` 的属性表 + 简介页追加属性列表 | D | `core/data/almanac_attribute.gd`（新）、`core/data/plant_data.gd`、`core/almanac.gd`、`ui/almanac_panel.gd` |
| M | **新需求 4**：假属性（`fake_` 前缀字段）+ 格式化翻译文本的取值方式 | L | `core/data/plant_data.gd`、`core/almanac.gd`、`translations/strings.csv` |
| N | **新需求 5**：类型标签排最前 + 其余标签按 id 字母序 | — | `core/almanac.gd` |
| O | **新需求 2**：融合配方芯片可点击跳转（+ 悬停/按住高亮） | E、G | `ui/almanac_panel.gd` |
| P | **「机制详解」段落**（详细页数值表下方）+ 每株植物的机制文本（中英） | L | `core/almanac.gd`、`ui/almanac_panel.gd`、`translations/strings.csv` |
| Q | **第 N / M 个分母的常量**（当前=小类条数；改常量即可切成大类总数） | F | `ui/almanac_panel.gd` |

### 28.8 接手的人要注意的三件事

1. ⭐ **`core/almanac.gd` 是图鉴的唯一读取模型** —— 新需求 2/3/4/5 全是"图鉴里显示什么"的问题，
   **都必须**在 `core/almanac.gd` 里回答一次；`ui/almanac_panel.gd` 只负责画。
   （新需求 2 的"可点击判定"也是模型层的事：它要问 `Almanac.entry_locked()`。）

2. ⭐ **翻译文件是这批需求的另一半**：假属性的值、属性条目的自定义标题、机制详解段落
   **全部**走 `translations/strings.csv`。改完 CSV **必须跑一次 `-- --import`**
   （否则新键在游戏里显示成键名 —— 见 4.17）。

3. ⚠ **别把"字段"与"显示"混在一起**：
   `core/tags.gd` 已有 `ROLE_TAGS`（= 业主点名的五个类型标签），**直接用它**，
   不要在 `core/almanac.gd` 里另写一份 —— 否则"哪些是类型标签"就有了两个出处
   （这正是 `PROJECT_RULES.md` "One source of truth per concern" 要防的事）。

## 29. ★★★ 第 69 轮（2026-11-05）：图鉴八条需求 **全部落地**

> 第 27 节（8 条需求的根因）与第 28 节（业主的 3 项拍板 + 5 条新需求）是这一轮的施工图；
> 本节是**交付状态**。**21 次 git 提交**，工作区干净。

### 29.1 交付状态

| # | 业主的要求 | 落在哪 | 状态 |
|---|---|---|---|
| 1 | 退出条目后**介绍文字残留** | `ui/almanac_panel.gd::_refresh()`（裁剪层 `visible` + `queue_redraw()`） | ✅ `33468ec` |
| 2 | 翻页按钮改成**切换条目**；**翻到最左/最右** = 已解锁可查看的第一个/最后一个 | `core/almanac.gd::navigable_*` + `ui/almanac_panel.gd::navigate_detail()` | ✅ `573ff42` |
| 3 | **融合页配方只显示色块** | `ui/almanac_panel.gd::_draw_shape()` / `_draw_wrapped_centered()` 改走 `_target()` | ✅ `486664a` |
| 4 | **键盘翻页**（方向键 / A D / 滚轮） | `ui/almanac_panel.gd::_unhandled_key_input()` / `_on_wheel()` | ✅ `573ff42` |
| 5 | 翻页按钮**挪到页面下方** | `ui/almanac_panel.gd::_detail_pager_row_rect()` | ✅ `177e41d` |
| 6 | 僵尸 / 场景**不显示**「融合」页签；植物**永远显示** 4 个 | `core/almanac.gd::detail_tabs()` / `detail_tab_locked()` | ✅ `112ed31` |
| 7 | 条目标题改 **burbank_big** | `ui/almanac_panel.gd::_draw_detail_page()` | ✅ `bc1f13d` |
| 8 | 费用徽章**左上角** + 叶绿素**紫色** + **burbank_big** | `ui/almanac_panel.gd::_draw_card_badge()` | ✅ `bc1f13d` |
| 新 1 | 方向键**重新分工** | 同 #4 | ✅ `573ff42` |
| 新 2 | 融合芯片**可点击跳转** + 悬停高亮 | `ui/almanac_panel.gd::_jump_to_fusion_chip()` | ✅ `8b97edc` |
| 新 3 | 「简介」页的**属性条目** | `core/almanac.gd::attribute_entries()` + `core/data/almanac_attribute.gd`（新） | ✅ `c76b67b` |
| 新 4 | **假属性**（`fake_` 前缀） | `core/data/entity_data.gd::fake_attributes` | ✅ `c76b67b` |
| 新 5 | 类型标签**排最前** | `core/tags.gd::display_order()` | ✅ `7ce6111` |
| 追加 | 「详细」页的**机制详解**段落（46 条中英双语） | `core/almanac.gd::entry_mechanics()` | ✅ `9397de7` |
| 数据 | 毁灭菇改成**奇兵植物**（业主的数据改动 + 设计注记同步） | `data/plants/doomshroom.tres` | ✅ `c3df526` |
| 追加 | **滚轮方案 A -> B**（常量控制）；**列表页跨小类翻页**；**费用数字**字号/居中/白色 | `ui/almanac_panel.gd`（`WHEEL_MODE` / `_page_across_subcategories()` / `_draw_card_badge()`） | ✅ `a432c25` |

### 29.2 自测（本轮建的探针全在 `probes/probe69/`）

**13 个探针，合计 190 项断言**，每个都做了**负向对照**（改回去必然失败）：

| 探针 | 断言数 | 验什么 |
|---|---|---|
| `verify_almanac_fusion.gd` | 9 | 融合页正文**画在裁剪层**上 |
| `verify_almanac_tabs.gd` | 18 | 页签「列出来」与「能看」分开 + 锁定态 |
| `verify_almanac_tags.gd` | 37 | 标签排序（**逐株核对 31 株**） |
| `verify_almanac_nav.gd` | 15 | 跨小类导航模型 + 跳过锁定条目 |
| `verify_almanac_keys.gd` | 18 | 方向键 / A D W S / Ctrl / Shift（**送真事件**） |
| `verify_almanac_fusion_chip.gd` | 11 | 融合芯片点击跳转 + 锁定时给提示 |
| `verify_almanac_wheel.gd` | 18 | 滚轮方案 B + 列表页跨小类 |
| `verify_almanac_attr.gd` | 24 | 属性条目 + 假属性 + 机制详解覆盖度 |
| `verify_key_steal.gd` | 8 | **隐藏面板不吞键** |
| `verify_almanac_badge.gd` / `_badge_digit.gd` | 6 + 6 | 徽章位置/颜色/字号/居中 |
| `capture_almanac_*.gd` | （截图） | 实机画面取证 |

### 29.3 下一步（**这一轮没有欠账**）

业主第 69 轮的**全部**需求已落地。下一轮可能的方向（**动手前先问业主**）：

* **机制详解的文本**业主说"如果我不满意，之后我会自己在语言翻译文件里改它" ——
  他可能会来改 CSV；**不要**把文本写进代码；
* **属性条目**同理：业主随时可能给某株植物加 `almanac_attributes` / `fake_attributes`；
* 路线图上的**下一件正事**（与本轮无关）：见 `docs/GAME_DESIGN_DETAILED.md` 的路线图小节。

### 29.4 ⚠ 下一位接手的人请先读这几条

1. **`core/almanac.gd` 是图鉴的唯一读取模型** —— "图鉴里显示什么"全部在那里回答一次，
   `ui/almanac_panel.gd` 只负责画。**别在界面里算**。
2. **本轮那七条教训（4.119 ~ 4.125）** 是这一轮踩出来的，**每一条都有探针佐证** ——
   改图鉴之前先读一遍，能省几个小时。
3. **探针要带窗口跑**（`--script` 不加 `--headless`）才能看画面；
   截图前 `Input.warp_mouse((3,3))` 把悬停状态固定住。
4. **假档案必须在 `panel.open()` 之后才设**（`open()` 第一行就把 `_profile` 冲掉了）；
   **整页都锁定的小类切不过去**（`select_tab()` 会拒绝）。
5. 改完 `translations/strings.csv` **必须** `--headless --import`，
   否则新键在游戏里显示成键名本身。

---

## 30. ★★★ 第 70 轮（2026-11-06）：图鉴「特性」+ 简化的写法 + 全部内容

> 业主本轮提了**五件事**。规则见设计文档 **16.73**；这里记**交接要点**。

### 30.1 五件事与落地位置

| # | 业主的需求 | 落在哪 |
|---|---|---|
| 1 | 图鉴一词的英文统一为 **almanac** | 全工程改名（`codex` → `almanac`） |
| 2 | 翻页签溢出到相邻条目时落在**端点页签** | `core/almanac.gd` + `ui/almanac_panel.gd` |
| 3 | 简介页新增**「特性」**（植物/僵尸/场景，0..N 条，只影响显示） | `core/data/almanac_brief_data.gd` + `core/almanac.gd` + `ui/almanac_panel.gd` |
| 4 | **简化 `.tres` 里写假属性的语法** | `core/data/almanac_brief_data.gd`（旧的 `almanac_attribute.gd` 已删） |
| 5 | 给**全部已实装植物**写出简介内容与特性 | 16 株植物的 `.tres` + `translations/strings.csv` |

### 30.2 ★ 新语法（业主第 4 条要的就是这个）

```ini
almanac_brief = {
"explosion_range": "",
"damage": ""
}
almanac_features = Array[String](["ui.almanac.feature.potatomine.arm_time"])
```

* **一条属性一行**；**没有 `ext_resource`、没有 `sub_resource`**；
* **键** = 属性名（标题自动取）；**值留空** = 内容自动读实际数据；
* **三种键写法**：属性名 / `key:<翻译键>` / `fake_<属性名>`（详见 `core/almanac.gd` 的章节）；
* ⚠ `.tres` 的字典语法**条目之间要逗号**（少一个就是整份文件加载失败）。

### 30.3 ★ 三处"踩过的坑"（改这块之前先读）

1. ⭐ **`Object.get()` 只收一个参数**（`Dictionary.get()` 才收两个）——
   读 `Resource` 上的字段时 `res.get("shape", "")` **直接编译不过**。
2. ⭐ **场景的简介页以前会崩**（`Invalid access to property or key 'health'`）——
   `attribute_value()` 直接访问 `entity.health`，而场景的数据类没这个字段。
   ⇒ 全部改成 `entity.get()` + null 判断（**任何**读数据字段的地方都要这样）。
3. ⭐ **`PlantData` 永远有 `line_shots_for()`** ⇒ 判"是不是投掷型"要看**攻击形态**，
   不能靠"有没有那个方法"。

### 30.4 ★★ 翻译文件的老问题（**写新译文前必读**）

Godot 的 `csv_translation` **按逗号硬切**，只有加了**双引号**的字段才整体读入。
⇒ 凡是**英文句子中间带 ASCII 逗号**的行，**英文译文都被截断**
（中文用全角「，」，不受影响）。本工程原有 **43 行**中招。

* 修法：`tools/fix_csv_quotes.py`（**只动需要动的行**，其余逐字保留）；
* ⚠ **写新译文时**：英文里带逗号就**加双引号**，否则新写的也会被截断；
* ⚠ 改完 `strings.csv` **必须** `--headless --import`（否则显示成键名本身）。

### 30.5 本轮的交付物

| 东西 | 在哪 |
|---|---|
| 新基类（属性条目 + 特性的字段定义） | `core/data/almanac_brief_data.gd` |
| 模型层 | `core/almanac.gd`（`feature_entries()` / `attribute_entries()` / 四个新指标） |
| 界面层 | `ui/almanac_panel.gd`（`_draw_attribute_rows()` / `_draw_feature_rows()`） |
| 内容 | 16 株植物 + 9 只僵尸 + 12 个场景/增益的 `.tres` 与 `translations/strings.csv` |
| 探针 | `probes/probe69/verify_almanac_attr.gd`（44 项断言）/ `capture_almanac_feature.gd`（截图） |
| 工具 | `tools/write_round70_briefs.py` 等四个 + `tools/fix_csv_quotes.py` |

**实测**：`-- --verify` **59 项通过**；`verify_almanac_attr.gd` **44 项断言 0 失败**；
其余 12 个图鉴探针全部通过；五张截图逐张确认。

### 30.6 ⚠ 下一位接手的人请先读这几条

1. **`core/almanac.gd` 仍是图鉴的唯一读取模型** —— 别在界面里算。
2. **业主的四个范例是"逐字"的验收标准**（`verify_almanac_attr.gd` 就在比对它们）——
   改任何一处措辞或数字，那个探针会立刻报出来。
3. **特性是纯显示** —— `almanac_features` 只被数据层与模型层引用，
   `gameplay/` 下**一处都没有**；别把它接到玩法上。
4. **占位的 15 株植物没有简介内容** —— 业主只要求写"已实装功能的"；
   等哪一株实装了，再按同样的写法补上。
5. **基准（"1.0 倍"相对谁）是本工程自己定的** —— 在 `core/almanac.gd` 的
   `BASE_SUN_PER_INTERVAL_CS` / `BASE_SINGLE_HIT_DAMAGE` 两处，**只有那两处**。
