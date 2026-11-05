# 文字 · 字体 · 描边 · 颜色 —— 调整指南

> 业主第 28 轮的问题：
> *"请告诉我目前游戏内的文字都是在哪里定义的，以及应当如何让文字以指定字重（regular，bold……）
> 的方式展现，以及修改文字或是目前游戏内各组件的描边（切换内描边/外描边，把描边的颜色和粗细
> 进行调整），因为我发现一些文字的字重太小（换言之，笔画看上去太细），我想自行尝试修改一些
> 文字的字重；以及一些组件（比如植物子弹）的描边太粗使其看上去太笨重……"*
>
> 这份文件就是那个答案：**"我想改 X，应该动哪里"** 的速查表。
> 所有可调的值都是**常量**（写在文件顶部，一处一值），改完直接跑起来看即可。

---

## 1. 游戏内的文字在哪里定义

三层，从上到下：

| 层 | 位置 | 说明 |
|---|---|---|
| **译文** | `translations/strings.csv` | 唯一的文案来源。第一列是键，后面**每门语言一列**：`keys,zh_CN,en_US`（第 39 轮起英语是完整的一列）。改文案**只改这里** |
| **编译产物** | `translations/strings.<语言>.translation` | 引擎用的二进制产物，**不要手改**；改完 CSV 跑一次 `--import` 会重新生成 |
| **代码引用** | 各处 `tr("键名")` | 代码里**不得出现自然语言字面串**（11.1 的硬规则） |

于是"改一句界面上的中文"= 在 `strings.csv` 里找到那一行的键、改 `zh_CN` 那一列、跑 `--import`。

> **第 39 轮起有语言开关**（主菜单右上角 `中/En` + 设置面板的视频选项页）：
> 语言清单只有一处（`core/locales.gd::ALL`），"加一门新语言要改四处"的清单在
> 设计文档 **11.1.1**；⚠ **漏掉 `project.godot` 的登记会让整屏显示键名**。
> 界面上与语言有关的三个键：`ui.language.button`（= `中/En`）、
> `ui.language.zh_CN`（= `简体中文`）、`ui.language.en_US`（= `English`）——
> 后两个是**语言自称**，**两列填同一个值**。

常用键（对照关系）：

| 界面上的文字 | 键 |
|---|---|
| 阳光数（`阳光 3`） | `ui.hud.sun` |
| 植物 / 僵尸 / 子弹 / 防具 / 关卡名 | `name.plant.*` / `name.zombie.*` / `name.bullet.*` / `name.armor.*` / `name.level.*` |
| 卡槽下方的失败原因 | `ui.planting.*`（`invalid_plant` / `invalid_cell` / `cell_occupied` / `cooling` / `not_enough_sun`） |
| 伤害数字上的"免疫" | `ui.combat.immune` |
| 右下角**调试按键提示**（第 28 轮改成中文） | `ui.debug.legend.1` ~ `.4`（另有 `.5` ~ `.7` 分别是选卡 / 铲子 / 叶绿素）+ `ui.wave.legend` |

---

## 2. 字体、字体样式与字重

### 2.1 ★ 字体样式系统（第 41 轮新增）：**每个样式在哪里定义**

业主第 41 轮的规格：*"系统预先声明一些字体样式。每种字体样式都是一个会 fallback 的字体家族。
每当一处文本被显示在屏幕上时，如果它没有被规定使用什么字体，那么默认使用「default」……
不同的语言可以显式指定每一个字体样式具体使用什么字体家族……如果某个语言没有指定某个
字体样式使用什么字体家族，默认使用默认语言的字体样式。默认语言定义为简体中文。"*

**全部字体样式都定义在 `core/fonts.gd` 一个文件里**，就下面这张表：

| 想知道什么 | 看 `core/fonts.gd` 的哪里 |
|---|---|
| 一共有哪几种样式 | `STYLES`（名字清单）与 `SLOTS`（每个样式的**字体文件**槽位表） |
| 某个样式在某个语言下用哪些字体文件 | `SLOTS[样式][语言]`；语言键写 `"*"` = **所有语言共用同一份** |
| 缺省样式 / 缺省语言 | `STYLE_DEFAULT`（`default`）/ `DEFAULT_LOCALE`（`zh_CN`，业主指定） |
| 某处文字**用了**哪个样式 | 那一处的绘制代码：`Fonts.of_style(样式, 字重)`（见 2.3 的对照表） |
| 数据字段要下的拉提示串 | `STYLE_HINT`（`"default,cafeteria,burbank_big,terror,emoji"`） |

**取字体时的查找顺序**（`Fonts.files_for()`，五步，缺一不可）：

1. `SLOTS[样式][这个语言]`（精确匹配，例如 `"en_US"`）；
2. `SLOTS[样式]["*"]`（"所有语言共用同一份"的写法）；
3. `SLOTS[样式][前缀相同的语言]`（`"en"` 与 `"en_US"` 互相认）；
4. `SLOTS[样式][DEFAULT_LOCALE]` —— 这就是"某个语言没定义就用**默认语言**那一份"；
5. **default 样式**（最后兜底，正常永远走不到；`-- --verify` 会查这一条）。

> ⚠ **"没规定字体的文字用 default"是靠 `Fonts.setup()` 把 default 样式装进引擎默认主题
> 实现的**（`ThemeDB.get_default_theme().default_font`）。因此引擎 `Label` 只要不写字体覆盖，
> 拿到的就是 default 样式。
>
> ⚠ `theme/default_font.tres`（`project.godot` 的 `theme/custom_font`）是
> **`default` 样式在 `zh_CN` 下的静态副本**：编辑器和"启动第一帧"要用它（那时 `setup()`
> 还没跑）。它与 `SLOTS[default]["zh_CN"]` **必须一致**，`-- --verify` 现在会查。

### 2.1.1 ★ 第 67 轮起：**字体内置在游戏里**（不再问系统要）

**改之前**：字体靠系统家族名（`SystemFont` + 家族链）。设备上没装对应字体 →
**家族链一路往下回滚** → 显示成完全不同的字体（Windows 上是 Roboto Slab，
一台没装的机器上可能变成 Arial，中文变成宋体）。

**改之后**：字体文件就在 `res://fonts/` 里（`tools/subset_fonts.py` 生成的裁剪版，
合计约 6.3 MB），由 `core/fonts.gd` 按**文件名**取用。
**无论玩家设备装没装字体，游戏显示的样子完全一样。**

| 想知道什么 | 看哪里 |
|---|---|
| 字体文件有哪些 | `res://fonts/`（清单与授权见 `fonts/README.md`） |
| 怎么重新生成 | `python tools/subset_fonts.py`（需要 Python + fontTools） |
| 字体文件从哪来 | **业主本机的字体**（系统字体目录 + 用户字体目录），见脚本的 `FONTS` 清单 |
| **怎么增加 / 替换字体** | ★ **`docs/FONT_GUIDE.md`**（专门讲这个的指南） |
| 旧的"系统字体名表" | `core/fonts.gd` 末尾的 `FAMILIES_LEGACY`（**已注释停用**，保留备查） |

> ⚠ **为什么按"文件名"而不是"家族名"**（业主原话）：
> *"建议读取字体文件的文件名，而不是字体本身的名称，这是因为有些支持可变字重的字体
> 并不需要把每个字重的字体文件都放进去，因为游戏用不到每一个字重。"*
>
> → 带 `wght` 轴的**可变字体一个文件顶所有字重**（`RobotoSlab-VF.ttf`），
> 由 `FontVariation.variation_opentype` 按需取字面；
> 静态字体才需要为用到的每个字重各放一个文件（鸿蒙黑体三档、Cafeteria 两档、
> Burbank 三档）。
>
> → **业主"找不到精确指定 W04 字重"的问题因此自动解决**：本机的仓耳与墨是 5 个
> **独立家族**（`TsangerYuMo W01` ~ `W05`），要 W04 就直接指向
> `res://fonts/TsangerYuMo-W04.ttf` —— 不猜家族名、不试探字重。

> ⚠ **三个必须记住的坑**：
> 1. `FontVariation.variation_opentype` 的键**必须是整数**（`wght` 标签 = `2003265652`）。
>    写成字符串 `"wght"` 会**静默失效** —— 字重纹丝不动，也不报错。
> 2. 字体的 `.import` 里 **`allow_system_fallback=false`** —— 这是"内置字体
>    不偷偷用系统字体"的保证（**唯一例外是链尾那个显式的系统兜底槽**，见 2.1.2）。
> 3. `load()` 拿到的 `FontFile` 是**共享实例**：直接改它的 `fallbacks` /
>    `variation_opentype` 会波及所有使用者。`core/fonts.gd` 的做法是
>    **每个使用者自己包一层 `FontVariation`**。

**现在有五个样式**：

| 样式 | 现在的字体文件链（`zh_CN`） | 谁在用 |
|---|---|---|
| `default` | `RobotoSlab-VF.ttf`（西文，**可变字重**） → `HarmonyOSSansSC-{Regular,Medium,Bold}.ttf`（中文，**鸿蒙黑体**） → **系统兜底** | **所有**没有规定字体的文字 |
| `cafeteria`（业主新增，`STYLE_CAFETERIA`） | `Cafeteria-Regular/Bold.ttf`（西文） → `HarmonyOSSansSC-*.ttf`（中文） → **系统兜底** | ⚠ **目前还没有界面使用它**。业主的原话是用在"需要控制西文字符宽度的地方"；要用时把某处的 `Fonts.of_style(...)` 换成 `STYLE_CAFETERIA` 即可 |
| `burbank_big` | `BurbankBigRegular-Light/Bold/Black.ttf`（PvZ 方块数字） → `JingNanBoBoHei-Bold.ttf`（荆南波波黑，汉字） → `HarmonyOSSansSC-*.ttf` → **系统兜底**。**所有语言共用这一份** | 卡牌上的**阳光 / 叶绿素数值**（业主指定，粗体）；**关卡开场那句"XX 的房子"**（第 42 轮，**常规字重**，白字黑描边）；**图鉴的标题 / 大类名**（第 53 轮，粗体） |
| `terror` | `HouseofTerror-Regular.ttf`（西文） → `TsangerYuMo-W04.ttf`（**仓耳与墨 W04**，汉字） → `HarmonyOSSansSC-*.ttf` → **系统兜底** | 两个**大字号演出**：开局 **READY / SET / PLANT!** 与**大波僵尸来袭**预警（业主指定，见第 6 节） |
| `emoji`（`STYLE_EMOJI`，第 55 轮新增） | `NotoColorEmoji.ttf`（彩色图符）。**所有语言共用这一份** | ⚠ **只给图符用**（目前只有档案面板的骰子按钮 🎲）。**绝不能混进正文链** —— emoji 字体是**彩色**字体，正文一旦缺字掉进去会变成一个彩色方块，比豆腐块还怪。⚠ **emoji 样式没有系统兜底槽**（正文链有）—— emoji 字体缺字就是缺字 |

> ★ **第 67 轮的一个额外好处**：emoji 样式也是内置的，所以**骰子在所有设备上长得一样**。
> 以前 Windows 画 Segoe UI Emoji、Android 画 Noto Color Emoji，两边不一样。
>
> ★ **Terror 的中文字体已按业主的计划换成「仓耳与墨 W04」**（第 67 轮），
> 原来的「方正剪纸简体」不再使用。

### 2.1.2 ★ 第 68 轮：正文中文字体换成**鸿蒙黑体**，并加**系统字体兜底**

#### ① 正文中文 = 鸿蒙黑体（HarmonyOS Sans SC）

业主原话：*"中文的常规/默认字体应当是鸿蒙黑体（HarmonyOS Sans），
简体中文为 HarmonyOS Sans SC，而不是思源黑体。…鸿蒙黑体至少要引入 regular 和 bold
这两个字重。"*

| 项 | 情况 |
|---|---|
| 引入的字重 | **regular + bold**（业主要求）+ **medium**（工程里 `Fonts.medium()` 用到 500 字重） |
| 为什么不能合成可变字体 | 鸿蒙黑体各字重的**轮廓互不兼容**（差异集中在越南语组合附加符号等罕见字形），`fontTools.varLib` 合成会报错 |
| 源文件在哪 | **用户字体目录** `%LOCALAPPDATA%\Microsoft\Windows\Fonts\HarmonyOS_Sans_SC_*.ttf`（它是按用户安装的，不在 `C:\Windows\Fonts`） |
| 体积 | 三档各约 1.67 MB（带 GB2312 全集 6763 汉字） |

> ⚠ **为什么带 GB2312 全集**：玩家可以自取档案名，打出来的**常用字**必须由
> 内置字体画（外观才一致）。GB2312 之外的**生僻字**由下面的系统兜底处理。

#### ② ★ 生僻字 → **玩家设备的系统字体**（不显示豆腐块）

业主原话：*"如果玩家打出生僻字显示豆腐块，那么请尽可能让这个字或包含豆腐块的
整个字符串（哪个方便就做哪个）显示成玩家的设备的系统字体（不装在这个游戏项目里面，
直接从玩家的设备里读字体），而不是变成豆腐块。"*

**做法**：内置字体链的**末尾**挂一个**系统字体兜底槽**
（`{"system_fallback": true}` → `core/fonts.gd` 的 `SYSTEM_FALLBACK_FAMILIES`）。
Godot 逐字回退：内置字体里没有的字 → 顺着链往下 → 落到系统字体。

**为什么不用 `allow_system_fallback = true`**（那更省事）：
它是**整个字体**级别的开关 —— 一旦打开，**任何**缺字都会偷偷落到系统字体，
包括那些"本来就该由内置字体负责"的字。内置字体就只对"它恰好有的字"有效了。
**显式的兜底槽**只在内置字体链**全部落空**时才生效，语义精确得多。

**为什么不用"整串换字体"**：Godot 的逐字回退本来就是**按字符**走的，
天然就是"这个字用系统字体、那几个字用内置字体"。要"整串换字体"得自己拆字符串
重新绘制，反而更麻烦 —— 而业主说了"哪个方便就做哪个"。

**兜底的家族名**（`SYSTEM_FALLBACK_FAMILIES`，按优先级）：
`HarmonyOS Sans SC` → `Microsoft YaHei UI` → `PingFang SC` → `Noto Sans CJK SC`
→ `Heiti SC` → `SimHei` → **`sans-serif`**（各平台通用别名，最后的保底）。

> ★ **实测证据**（`probes/round68_fallback.png`，三行对照）：
> ① 游戏实际用的链 = 「中」是**内置鸿蒙黑体**、「龘」是**完整汉字**；
> ② 纯系统字体 = 「中」「龘」都是系统字体；
> ③ 内置鸿蒙**直连**（无兜底）= 「龘」变成**十六进制豆腐块**。
> → 证明兜底槽确实把生僻字从豆腐块救回来了。

### 2.2 样式**不**规定字重与字号（业主明确）

样式只回答"用哪些字体文件"；**字重**是取字体时的第二个参数，**字号**由绘制处自己决定：

| 概念 | 在哪里 | 怎么改 |
|---|---|---|
| **字体文件链** | `fonts.gd` 的 `SLOTS`（按样式 × 语言） | 加/删/调顺序即可 |
| **全局默认字体** | `fonts.gd::setup()`（启动时由 `Locales.apply()` 调一次） | 一般不用动 |
| **字重常量** | `fonts.gd` 的 `WEIGHT_LIGHT/REGULAR/MEDIUM/SEMIBOLD/BOLD/BLACK`（300/400/500/600/700/900） | 想**全局**把正文调粗：把 `WEIGHT_REGULAR` 从 400 改成 500 |
| **按样式 + 字重取字体** | `Fonts.of_style(样式, 字重)`（任意 100~900，按 `"样式\|字重"` 缓存） | 想改**某一处**文字：把那一处的 `Fonts.regular()` 换成 `Fonts.of_style(...)` 或 `Fonts.of_weight(600)` |

语义化入口（都只是 `of_style(default, …)` 的别名，方便读）：`regular()` 400 / `medium()` 500 /
`semibold()` 600 / `bold()` 700 / `black()` 900。

> ⚠ **为什么不用"把常规字面描粗"的办法**：本作的中文走的是**可变字体**
> （`NotoSansSC-VF.ttf`），`variation_opentype` 会取**真正的**那个字重的字面，
> 而 `FontVariation.variation_embolden` 只是把小字糊粗。所以换字重请走 `of_weight()` /
> `of_style()`。
>
> ⚠ **静态字体没有轴可调**（Cafeteria、Burbank、HouseofTerror、仓耳与墨）：
> 它们按字重**各存一个文件**，槽位按目标字重就近取（`≤450` → regular、
> `451~800` → bold、`>800` → black）。想给静态字体加字重档，
> 往 `fonts/` 里加文件、在 `core/fonts.gd` 的槽位表里加一行、再跑一次
> `tools/subset_fonts.py` 即可。

### 2.3 每一处文字分别在哪、用什么字体样式 / 字号

| 文字 | 文件 | 绘制处 | 现在的字体 / 字号 |
|---|---|---|---|
| 生物血条（`200/200`） | `ui/creature_health_labels.gd` | `draw_health_entries()` | `Fonts.regular()`（default），`FONT_SIZE = 4` |
| 占位图形上的**名字** | `gameplay/placeholder_visual.gd` | `_draw_centered_text()` | `Fonts.regular()`，`font_size = 6`（按类别，见 `style_for()`） |
| 名字下的**倒计时**（`(3.5)`） | 同上 | `_draw_sub_text()` | `Fonts.regular()`，`sub_font_size = 5` |
| **伤害数字** / 免疫提示 | `gameplay/battle_ui.gd` | `_draw()` | `Fonts.bold()`，屏幕字号 `SCREEN_FONT_SIZE = 14` |
| **爆炸覆盖范围**的调试图形（不是文字） | 同上 | `_draw_debug_shapes()` | 颜色 = 伤害类型的**亮色**，见 6.14 |
| **卡牌**上的植物名 | `ui/seed_pack.gd` | `_draw_card()` | `Fonts.regular()`，`NAME_FONT_SIZE = 6` |
| 卡牌上的**阳光 / 叶绿素数值** | 同上 | `_draw_card()` | **`Fonts.of_style(STYLE_BURBANK_BIG, WEIGHT_BOLD)`**，`COST_FONT_SIZE = 7`；居中走 `TextDraw.draw_centered_in_ink(..., snap = false)`（**按轮廓墨迹**，见 2.4） |
| 卡牌中央的**冷却秒数** | 同上 | `_draw_cooldown_seconds()` | `Fonts.regular()`，`COOLDOWN_FONT_SIZE = 7` |
| 卡槽下方的**提示**（阳光不足…） | 同上 | `_draw_message()` | `Fonts.regular()`，字号 6（**会自己淡出**，见第 5 节第 5 条） |
| 右侧叶绿素那一行的**提示**（没有叶绿素） | `ui/plant_food_hud.gd` | `_draw_hint()` | `Fonts.regular()`，`HINT_FONT_SIZE = 6`（同样会自己淡出） |
| **阳光 HUD**（`阳光 3` + 进度数字） | `ui/sun_hud.gd` + `ui/screen_ui_layer.gd` | `make_label()` | `FONT_SIZE_BODY = 8` / `FONT_SIZE_SMALL = 6`（引擎 `Label`，字重走主题默认 = `WEIGHT_REGULAR`） |
| 右下角**调试读数** | `ui/debug_overlay.gd` | `_build_text()` | `FONT_SIZE_DEBUG = 5`（同上，`Label`） |
| 主菜单 / 设置面板 / 档案面板 / 暂停界面的按钮与标签 | `ui/main_menu.gd`、`ui/settings_panel.gd`、`ui/profile_panel.gd`、`ui/game_flow_ui.gd`、`ui/speed_controls.gd`、`ui/shovel_button.gd` | 各自的 `_draw()` / `Label` | `Fonts.black()` / `Fonts.regular()` 等，见各文件顶部常量 |
| **关卡开场那句台词**（`XX 的房子`） | `gameplay/battle/level_intro.gd` | `_draw_intro_text()` | **`Fonts.of_style(STYLE_BURBANK_BIG, WEIGHT_BOLD)`**（业主第 43 轮续指定："下面的台词字体应当改为选用 burbank 风格（bold 字重）"；第 42 轮是 `WEIGHT_REGULAR`），字号 `INTRO_TEXT_FONT = 14`，**白字 + 黑描边**（描边 = 2×GUI 缩放），贴屏幕底部 `INTRO_TEXT_BOTTOM = 18` |
| **僵尸简介框**（选卡界面右侧：悬停 / 按住僵尸时弹出） | `ui/seed_select_panel.gd`（⚠ 第 42 轮续起**不在** `level_intro.gd`） | `_draw_zombie_info()` | 标题 = 僵尸名 `_name_font()`（粗体）/ `LABEL_FONT_SIZE`；正文 = 简介 `Fonts.regular()` / `DESC_FONT_SIZE`；框的留白与"名字 ↔ 简介"间隔 = `ZOMBIE_BOX_PADDING` / `ZOMBIE_INFO_TITLE_GAP`（第 43 轮续从 2 调到 7）。⚠ **"查看图鉴"按钮第 44 轮起不在这个框里**，而在预览块右下角（`ALMANAC_BUTTON_WIDTH` / `INFO_BUTTON_HEIGHT`） |
| **选卡界面**（三段式：左卡槽 / 中预览与卡网格 / 右僵尸） | `ui/seed_select_panel.gd` | `_draw_plant_block()` / `_draw_grid()` / `_draw_slots()` / `_draw_zombies()` / `_draw_cost()` / `_draw_button()` | 植物名与僵尸名 `NAME_FONT_SIZE` / `LABEL_FONT_SIZE`（粗体）；卡槽里的小字 `SLOT_FONT_SIZE = 6`；消耗数字 **`of_style(STYLE_BURBANK_BIG, WEIGHT_BOLD)`** / `COST_FONT_SIZE = 7` + `draw_centered_in_ink(snap=false)`；简介与红字 `DESC_FONT_SIZE` / `WARN_FONT_SIZE = 6`；按钮 `TAB_FONT_SIZE = 8` |
| **开场那句地图台词 + 地图名** | `gameplay/battle/level_intro.gd` | `_draw_intro_text()` | 台词 **`of_style(STYLE_BURBANK_BIG, WEIGHT_BOLD)`** / `INTRO_TEXT_FONT = 14`、白字黑描边；上面一小行地图名 `MAP_NAME_FONT = 7`（`Fonts.WEIGHT_BOLD`） |
| **图鉴**（总览 / 分类列表 / 详情页，第 53 轮） | `ui/almanac_panel.gd` | `_draw_index_page()` / `_draw_list_page()` / `_draw_detail_page()` / `_draw_portrait_layer()` | 石质标题与大类名 **`of_style(STYLE_BURBANK_BIG, WEIGHT_BOLD)`**（11 / 10）；条目名与页签 `of_style(STYLE_DEFAULT, WEIGHT_BOLD)`（8 / 7）；正文 `Fonts.regular()`（7 / 6）。**全部走 `core/text_draw.gd`**，没有新增字体样式（详见 6.15） |

> ⚠ **两类文字的实现不同**，这一点很重要：
> - **世界里的字**（血条、名字、倒计时、伤害数字、卡牌）是自己 `_draw()` +
>   **`core/text_draw.gd`** 画的 —— 字号与字重都写在**各自文件的常量**里，
>   改法就是改常量 / 换 `Fonts.*()` 调用；
> - **屏幕上的字**（阳光 HUD、调试读数、设置面板的每一行）是引擎 `Label` —— 字号走
>   `ui/screen_ui_layer.gd` 的 `FONT_SIZE_*` + `make_label()`，描边走主题覆盖
>   （见该文件 `make_label()` 里的 `outline_size` / `font_outline_color`）。
>
> ⚠ 第 42 轮新增的两个界面（**开场演出**与**选卡界面**）也走"世界里的字"那一套：
> 它们都是 `Control` + `_draw()` + `TextDraw`，**不是**引擎 `Label`，
> 因此改字号就是改它们顶部的常量（`INTRO_TEXT_FONT` / `INFO_*` / `NAME_FONT_SIZE`…）。
>
> **第 41 轮的第二类里还有 6 个文件在自己 `draw_string*`**（`game_flow_ui` / `main_menu` /
> `profile_panel` / `speed_controls` / `shovel_button` / `settings_panel`，
> 都是"按钮/标签的单行文字"）。它们**还没搬**到 `TextDraw`，因为搬它们需要在实机逐屏
> 验收，而第 41 轮没法做到。清单与理由见第 5 节第 4 条。

---

## 2.4 ★ 文字是怎么被打印上去的（第 41 轮统一）

业主第 41 轮：*"然后告诉我它是在哪里定义的，具体什么样的代码 / 哪行代码是用来把文字打印
上去的，其参数又如何填写。"* —— 答案就是 **`core/text_draw.gd`：全工程"画字"的唯一实现**
（引擎 `Label` 除外）。一组函数，按"我知道什么"挑一个：

| 我想…… | 用哪个函数 | 参数怎么填 |
|---|---|---|
| 我已经知道**基线**画在哪 | `TextDraw.draw(canvas, font, text, baseline_left, font_size, color, outline_width, outline_color)` | `canvas` = 谁在画（`Node2D`/`Control` 都行）；`baseline_left` = **基线左端点**（不是左上角！）；`outline_width = 0` = 不要描边；描边是**外**描边 |
| 让一行字在**矩形里**看起来正中 | `var pos := TextDraw.baseline_in_rect(font, text, rect, font_size)` 再 `TextDraw.draw(...)` | 竖直用"行盒居中"（第 17 轮口径），水平**按墨迹**居中（第 24 轮） |
| 让一行字在**矩形里**真正**视觉**正中（**圆里的数字**） | `TextDraw.draw_centered_in_ink(canvas, font, text, rect, font_size, color, …, snap)` | 与上一行的区别：**竖直也按"字形轮廓墨迹"居中**（不是"行盒"，因此不受下伸部空档影响）；卡牌圆里的**阳光 / 叶绿素数字**用它，并传 `snap = false`（见下） |
| 让一行字在**某个点**居中 / 左对 / 右对 | `baseline_centered_on` / `baseline_left_aligned` / `baseline_right_aligned` | 右对齐用**前进宽度**（不然数字会离右边缘忽远忽近） |
| 画**多行**（名字换行、警告文本） | `TextDraw.draw_block_centered(canvas, font, text, center, font_size, color, max_width, outline_width, outline_color, lift)` | `center` 是整块的中心；`max_width` 超了就逐字换行；`lift` = 整块上移多少（名字要让开下面那行时用）；**返回值 = 行数** |

> ⚠ **"行盒居中"与"轮廓墨迹居中"是两种口径**（第 41 轮续 2）：
> `baseline_in_rect()` 把 `font.get_height()` 那个"行盒"在矩形里居中 —— 行盒把
> **上伸 / 下伸 / 行距**都算进去，比数字墨迹高得多（实测 Burbank Big 7 号字：行盒
> **10** 像素，数字墨迹只有约 **5.1** 像素），而且**上下留白不对称**（数字上方留 3.08、
> 下方只留 1.81 像素）—— 于是**行盒中心比数字墨迹中心高**，数字被**压低 0.63 虚拟像素**
> （4 倍界面缩放下约 2.5 物理像素）。`baseline_in_rect_ink()` 改用
> **`TextMetrics.visual_bounds()`**（字形**矢量轮廓**的并集，取不到轮廓才退回纹理盒）
> 居中 —— 那才是"看起来的中心"，10 像素的消耗圆里误差为 **0.00**。

> ⚠ `snap` 参数（缺省 `true`）：要不要把坐标落到**整虚拟像素**。会动的文字（伤害数字
> 往上飘）必须传 `false`，否则每步取整会"一顿一顿"（第 19 轮实测）。**圆里的静止数字
> 也建议传 `false`**：那里要的是"正中"，取整最多会再引入半个虚拟像素的偏移；本作用
> 抗锯齿 + 亚像素定位画界面文字（`theme/default_font.tres` 的 `subpixel_positioning`），
> 不取整并不会糊。

### 行距：`TextDraw.LINE_GAP`（业主报的"行间距太大"就在这里）

| 常量 | 现在的值 | 说明 |
|---|---|---|
| `TextDraw.INK_RATIO` | 0.84 | 一行文字的**视觉墨迹高度** ≈ 字号 × 它 |
| `TextDraw.LINE_GAP` | **2.0** | 两行**墨迹之间**留的空隙（虚拟像素）—— **想调行距就改这一个** |
| `TextDraw.line_advance(字号)` | 6 号字 = **7** | = `圆整(字号 × 0.84 + LINE_GAP)` |

**为什么不能直接用 `Font.get_height()`**（第 41 轮离屏渲染实测，默认字体链、6 号字）：

| 量 | 值 |
|---|---|
| `font.get_height(6)` | **9 像素**（引擎认为"一行占多高"） |
| 一行汉字**实际画出来的墨迹** | **5 像素** |
| 旧代码的行距 `get_height(6) + 1` | **10 像素** -> 两行之间**空 5 像素**（业主报的"行间距看上去很大"） |
| 现在 `TextDraw.line_advance(6)` | **7 像素** -> 两行之间**空 2 像素** |

> ⚠ **血条那一叠行不受影响**：它们的行距仍然是 `ui/creature_health_labels.gd` 的
> `LINE_SPACING`（血条是"贴在脚上的一叠行"，与"一株植物的名字换行"是两种排版）。
> 想让血条也走墨迹口径，改那一个常量即可。

---

## 3. 描边：内描边 / 外描边、颜色、粗细

### 3.1 概念

| 类型 | 本作用在哪 | 怎么实现 |
|---|---|---|
| **外描边** | 所有**文字**（血条、名字、伤害数字、调试读数） | `draw_string_outline(...)` —— 引擎的描边是**向外**扩张的，正是"外描边" |
| **内描边** | 所有**方块**（植物 / 僵尸 / 防具 / 子弹的占位图形） | 先按整个矩形填描边色，再 `grow(-宽度)` 填填充色（见 `placeholder_visual.gd::_draw()`） |
| 边框线（卡牌、进度条） | 卡牌 `draw_rect(..., false, BORDER)`；进度条 `draw_rect(rect, COLOR_FRAME, false, 1.0)` | `draw_rect` 的 `filled = false` + 宽度 |

**想"切换内/外"**：
- **方块**：现在描边画在**内侧**（好处：组件占位尺寸不变）。要改成**外侧**，
  把 `placeholder_visual.gd::_draw()` 里的两行换成"先填填充、再用
  `draw_rect(rect.grow(宽), 描边色, false, 宽)` 画外框"——
  代价是组件视觉尺寸会**变大**（可能压到邻格），因此现在没这么做。
- **文字**：Godot 只有向外扩张的描边。想要"内描边"的观感，只能**减小描边宽度**并
  加深颜色对比（例如把 `OUTLINE_WIDTH` 从 2 改成 1），没有直接的引擎开关。

### 3.2 每个组件的描边常量

| 组件 | 文件 | 常量 | 当前值 |
|---|---|---|---|
| 方块描边（植物/僵尸/防具） | `gameplay/placeholder_visual.gd` | `OUTLINE_WIDTH` | **2**（向上取整到内侧） |
| 方块描边（**子弹**） | 同上 | `style_for()` 里的 `"outline_width"` | **1**（第 28 轮业主："子弹描边太粗、看上去太笨重"） |
| 方块描边**颜色**（植物） | `core/plant_layers.gd` | `HEALTH_OUTLINE_COLORS` | 外壳纯蓝 / 悬浮灰青 / 主要黑 / 底座暗黄 |
| 方块描边颜色（僵尸、防具、子弹…） | `gameplay/placeholder_visual.gd` | `outline_color`（缺省 `Color(0.04,0.07,0.04,0.95)`） | 近黑 |
| 方块上的**文字**描边 | 同上 | `TEXT_OUTLINE` + `text_outline_color` | 宽 2 / 近黑（第 28 轮与方块描边拆开，见下） |
| 血条文字描边宽度 | `ui/creature_health_labels.gd` | `OUTLINE_WIDTH` | 2 |
| 血条描边**颜色** | 同上 | `BODY_OUTLINE_COLOR` / `ARMOR_OUTLINE_COLOR` | 黑 `#000000` / 纯蓝 `#0000ff` |
| 伤害数字描边 | `gameplay/battle_ui.gd` | `OUTLINE_WIDTH` / `OUTLINE_COLOR` | 2 / 黑 |
| 卡牌冷却秒数描边 | `ui/seed_pack.gd` | `COOLDOWN_OUTLINE` / `COOLDOWN_OUTLINE_COLOR` | 2 / 黑 |
| 卡牌边框 | 同上 | `BORDER` / `CARD_BORDER_COLOR` | **1.5** / 近黑（第 51 轮 2.0 -> 1.5） |
| 卡牌消耗圆的黑描边 | 同上 | `CIRCLE_BORDER` / `CIRCLE_BORDER_COLOR` | **0.8**（`maxf(0.5, 0.8 × GUI 缩放)`；第 51 轮新增） |
| 卡牌选中态的亮黄边框 | 同上 | `SELECTED_BORDER` / `SELECTED_COLOR` | **2.0** / 亮黄（第 51 轮拆出，不跟黑色描边变细） |
| 选卡界面中间网格的卡牌 / 消耗圆描边 | `ui/seed_select_panel.gd` | `CARD_BORDER` / `CIRCLE_BORDER` | **0.8 / 0.8**（第 51 轮新增；网格卡更大，比卡槽卡更细） |
| 屏幕 `Label`（HUD/调试读数）的描边 | `ui/screen_ui_layer.gd` | `make_label()` 里的 `outline_size = max(1, size/8)`、`COLOR_TEXT_OUTLINE` | 自动 / 黑 |
| **草坪格线**（逐行：草坪行 / 裸泥土地行） | `ui/debug_paint.gd` | `COLOR_LAWN_STROKE` / `COLOR_DIRT_STROKE` | 深绿 `#3d642e` / **泥土系 `#6a5a40`**（第 61 轮新增；宽 1） |

> **第 28 轮的一处拆分**：`placeholder_visual.gd` 原来只有一个 `outline_color`，
> 现在拆成"**方块**描边色 `outline_color`"与"**文字**描边色 `text_outline_color`"。
> 原因是第 28 轮要求"植物的外轮廓描边 = 它的血条描边色"（外壳纯蓝、底座暗黄……），
> 如果共用一个字段，南瓜头上的**名字**也会变成蓝的。两者缺省值相同，不写就没有变化。

### 3.3 颜色的"单一来源"清单

| 想改什么颜色 | 改哪里 |
|---|---|
| **伤害数字**的颜色（按伤害类型） | `core/damage_types.gd` 的 `BRIGHT_COLORS`（业主自己填的那张表） |
| 寒冷 / 冻结的染色 | `ui/creature_health_labels.gd` 的 `CHILLED_FILL_COLOR` / `FROZEN_FILL_COLOR` |
| **血条**的颜色（本体 / 护甲 / 文字） | 同文件的 `BODY_OUTLINE_COLOR` / `ARMOR_OUTLINE_COLOR` / `TEXT_COLOR` |
| **植物分层**的血条 + 外轮廓色 | `core/plant_layers.gd` 的 `HEALTH_OUTLINE_COLORS` |
| 植物类别底色（所有植物共用的绿） | `gameplay/placeholder_visual.gd::style_for()` 的 `CATEGORY_PLANT` |
| 僵尸 / 防具 / 子弹的底色 | 同上，各自的 `CATEGORY_*` |
| 卡牌底色 / 阳光圆 / 遮罩 | `ui/seed_pack.gd` 顶部的 `CARD_COLOR` 等 |
| 阳光 HUD 进度条 | `ui/sun_hud.gd` 的 `COLOR_SLOT_EMPTY` / `COLOR_SLOT_FILL` / `COLOR_FRAME` |
| 受击闪烁（白色遮罩） | `gameplay/placeholder_visual.gd` 的 `FLASH_COLOR`；**节奏**在 `ui/hit_flash.gd`（4 个时序常量） |
| 前摇渐变的目标色（绿→黄的那个黄） | `gameplay/entities/plant.gd` 的 `PRE_CAST_TINT_COLOR` |
| **爆炸范围调试图形**的颜色（按伤害类型） | `core/damage_types.gd` 的 `BRIGHT_COLORS`（经 `core/effects.gd::debug_color()`）—— 不造成伤害时用**无类型**的亮色 |
| 提示（阳光不足 / 没有叶绿素 / 尚未开放）的颜色 | **关卡内提示**（第 60 轮起）：`ui/level_tip.gd` 的 `COLOR_TEXT` / `COLOR_OUTLINE` / `COLOR_BAR`；**其余界面**的提示：`core/fading_message.gd` 的 `COLOR_TEXT` / `COLOR_OUTLINE`（各自单一来源） |
| **图鉴**的底色 / 石头标题 / 纸张 / 强调色 / 翻页箭头 | `ui/almanac_panel.gd` 顶部的 `COLOR_BOARD` / `COLOR_TEAL` / `COLOR_PAPER` / `COLOR_STONE` / `COLOR_ACCENT` / `COLOR_ARROW` 等（见 6.15） |
| **草坪底色与格线描边**（草坪行 / 裸泥土地行） | `ui/debug_paint.gd` 顶部的 `COLOR_LAWN` / `COLOR_LAWN_STROKE` / `COLOR_DIRT` / `COLOR_DIRT_STROKE`（第 61 轮新增后两个：泥土棕 `#80684b` + 泥土系描边 `#6a5a40`；"哪一行是裸泥土地"的判据在 `LevelData.is_lawn_row()`，可视化不另立判据） |
| **波次进度条**的填充绿 / 普通波刻痕（33% 白）/ **旗帜波刻痕（不透明淡黄）** / 红旗 / 深色描边 | `ui/wave_progress_bar.gd` 顶部的 `COLOR_FILL` / `COLOR_TICK` / **`COLOR_TICK_FLAG`（第 62 轮新增）** / `COLOR_FLAG` / `COLOR_BORDER`（见 6.20） |

---

## 4. 常见诉求 → 改哪里（速查）

| 我想…… | 动这个 |
|---|---|
| 让**所有正文**的文字粗一点 | `core/fonts.gd` 的 `WEIGHT_REGULAR`（400 → 500） |
| 让**某一处**文字粗一点 | 那一处绘制里的 `Fonts.regular()` → `Fonts.of_weight(600)`（或 `Fonts.semibold()`） |
| **多行文字的行距**太松 / 太紧 | `core/text_draw.gd` 的 `LINE_GAP`（现在 2 像素；**只改这一个**，全工程的换行文字一起变） |
| **名字**两行之间还是太挤 | 同上（也可调 `INK_RATIO`，一般不必动） |
| 换**某一处**文字的字体样式 | 那一处的 `Fonts.of_style(样式, 字重)`；样式本身在 `core/fonts.gd` 的 `SLOTS` 里加一行（见 2.1） |
| 加一个**新字体样式** | `core/fonts.gd`：`STYLE_*` 常量 + `STYLES` + `SLOTS` + `STYLE_HINT` 四处（`-- --verify` 会查清单一致） |
| **换掉** `burbank_big` 用的字体文件 | `core/fonts.gd` 的 `SLOTS[burbank_big]["*"]`（所有语言共用那一份） |
| **提示**停留多久 / 淡出多久 | **关卡内提示**（第 60 轮起）：`ui/level_tip.gd` 的 `DEFAULT_DURATION_CS`（500 厘秒，无淡出 —— 到点整条收）；**其余界面**的提示：`core/fading_message.gd` 的 `HOLD_CS` / `FADE_CS`（现在 250 / 50 厘秒） |
| **爆炸范围调试图形**的停留时长 / 不透明度 / 描边 | `gameplay/battle_ui.gd` 的 `DEBUG_SHAPE_CS` / `DEBUG_SHAPE_ALPHA` / `DEBUG_SHAPE_OUTLINE_ALPHA` |
| 让**血条数字**更清楚 | `ui/creature_health_labels.gd` 的 `FONT_SIZE`（4 → 5）与 `OUTLINE_WIDTH` |
| 让**子弹**的描边更细/更粗 | `gameplay/placeholder_visual.gd` 的 `style_for()` → `CATEGORY_PROJECTILE` 的 `outline_width`（现在是 1） |
| 让**所有方块**的描边更细 | 同文件的 `OUTLINE_WIDTH`（缺省值，2） |
| 让**所有方块**的描边改成外描边 | 同文件 `_draw()` 的两行（见 3.1，代价是尺寸变大） |
| 让**伤害数字**更粗更大 | `gameplay/battle_ui.gd` 的 `Fonts.bold()`（可换 `Fonts.black()`）、`SCREEN_FONT_SIZE` |
| 让血条**往上/下挪一点** | `ui/creature_health_labels.gd` 的 `BOTTOM_GAP` / `LINE_SPACING` |
| 让"血量显示打开时名字上移"更多/更少 | 同文件的 `NAME_LIFT_WHEN_HEALTH_VISIBLE` |
| 改**南瓜头**这类植物的色条位置 | `data/plants/*.tres` 的 `body_size` 与 `body_offset` |
| 改**分层**的血条 / 轮廓颜色 | `core/plant_layers.gd` 的 `HEALTH_OUTLINE_COLORS` |
| 改**调试按键提示**的文案 | `translations/strings.csv` 的 `ui.debug.legend.*` |
| **开场那句台词**（`XX 的房子`）的字号 / 位置 / 描边 | `gameplay/battle/level_intro.gd` 的 `INTRO_TEXT_FONT` / `INTRO_TEXT_BOTTOM` / `MAP_NAME_FONT`；**文字内容**在 `translations/strings.csv` 的 `ui.level_intro.*`（由 `core/map_types.gd` 的 `INTRO_TEXT_KEYS` 指过去） |
| 开场演出的**时长 / 节奏** | 同文件的 `INTRO_HOLD_CS` / `PAN_RIGHT_CS` / `LINEUP_HOLD_CS` / `PAN_LEFT_CS` / `TEXT_FADE_IN_CS` / `TEXT_FADE_OUT_CS` / `LINEUP_FADE_IN_CS` |
| 开场演出的**三个机位** | 同文件的 `INTRO_OFFSET_X`（略微偏左）/ `MIN_LINEUP_OFFSET_X`（很右边）/ `select_position()`（略微左移，由"屏幕右边 30% 落在草坪右缘之外"算出来） |
| **僵尸名单的站位密度** | 同文件的 `COLUMN_MIN_GAP` / `MAX_COLUMNS` / `EXTRA_ROWS_EACH_SIDE` / `LAYOUT_SEED` |
| **选卡界面**的三段比例 / 卡槽与卡片尺寸 / 右侧僵尸行 | `ui/seed_select_panel.gd` 的 `RATIO_LEFT` / `RATIO_MIDDLE` / `RATIO_RIGHT`（⚠ **三者之和必须是 1.0**，右段是 **0.20** 不是 0.30）/ `MIDDLE_TOP_BLANK_RATIO` / `MIDDLE_PREVIEW_RATIO` / `SLOT_SIZE` / `CARD_SIZE` / `ZOMBIE_ROW_HEIGHT` |
| **植物卡的悬停简介**要不要显示 | `ui/seed_select_panel.gd` 的 `SHOW_PLANT_INFO`（第 42 轮续**置 false**：业主正在改这一块的逻辑，一行可恢复） |
| **图鉴**的配色 / 尺寸 / 排版 | `ui/almanac_panel.gd` 顶部的 `COLOR_*` 与 `MARGIN` / `TITLE_HEIGHT` / `GRID_COLS` 等常量（见 **6.15**；图鉴没有新增字体样式） |
| 改**草坪 / 裸泥土地**的颜色（哪一行是泥土由关卡数据决定） | `ui/debug_paint.gd` 顶部的四个 `COLOR_*` 常量（第 61 轮；`centered_lawn_rows` 之外的行 = 裸泥土地） |
| 改**波次条**的填充 / 刻痕 / 旗的颜色，或提示框的上下边距 | `ui/wave_progress_bar.gd` 顶部的 `COLOR_*`（`COLOR_TICK_FLAG` = 旗帜波淡黄刻痕，第 62 轮）；`ui/level_tip.gd` 的 `PAD_TOP` / `PAD_BOTTOM`（见 6.20 / 6.22） |
| 改**任何**玩家可见的文案 | 同上（找不到键就在文件里搜中文） |

---

## 5. 五条必须遵守的工程约定

1. **代码里不得出现自然语言字面串**（11.1）：所有玩家可见文字走 `tr("键")`，
   键写进 `translations/strings.csv`。调试读数里的英文技术标记（`base 480x270`）不受此限，
   但**按键提示与提示语**属于玩家可见文字，第 28 轮已全部改成走键。
2. **`.tres` / `.tscn` 的字符串里禁止裸 ASCII 双引号**（2.10.1，第 19 轮那个静默 bug）：
   引用业主原话请用全角 `「」`。改完数据跑
   `tools/check_tres_quotes.ps1`（复制到 `%TEMP%` 再跑，见 `HANDOFF_PROMPT.md` 第 3 节）。
   ⚠ 第 28 轮又踩了一次：`pumpkin.tres` 的 `design_note` 里写了 ASCII 引号，
   结果是**后面的 `cost = 5` 被静默吞掉**、游戏里报"植物数据无效" ——
   由 `-- --verify` 当场抓出来（它会报 `cost = 0`）。
3. **`.tres` 里内联的字典 / 数组，行尾逗号一个都不能漏**（第 35 轮业主实测）：
   `Array[Dictionary]([{ ... }])` 与 `{ "a": 1, "b": 2 }` 里**中间每一项都要有逗号、
   最后一项不要**。漏一个会让**整个文件解析失败**，并顺着"引用链"把关卡与关卡表一起
   拖坏 —— 症状是主菜单点"开始冒险"报「工程数据有问题：……（文件名）」。
   ⚠ 这条与上面第 2 条是**同一类事故的两副面孔**（一个吞字段、一个毁文件），
   而**改完 `.tres` 跑一次 `-- --verify`** 两条都能挡住。
4. ★ **文字怎么画只有一个入口**（第 41 轮）：一切"自己 `_draw()` 画字"的地方都走
   **`core/text_draw.gd`**（见 2.4），字号 / 颜色 / 描边由调用处给，
   **行距 / 换行 / 按墨迹居中都不要在调用处自己算**。
   新写一处文字时：先按 2.3 的表找到"它属于哪一类"，再照那一类的写法抄。
   ⚠ **"矩形内居中"有两个口径**（第 41 轮续 2）：一般文字用 `baseline_in_rect()`（行盒居中）；
   **圆里的数字**（内容已知没有下伸部）用 `baseline_in_rect_ink()` / `draw_centered_in_ink()`
   （轮廓墨迹居中），否则会被**行盒上下不对称的留白**压偏 —— 见 2.4 与下面第 6 条。
   ⚠ 目前**还剩 6 个引擎界面文件**在自己 `draw_string*`（都是按钮/标签的单行文字）：
   `ui/game_flow_ui.gd`、`ui/main_menu.gd`、`ui/profile_panel.gd`、`ui/speed_controls.gd`、
   `ui/shovel_button.gd`、`ui/settings_panel.gd`。它们记在
   设计文档 14.4 第 45 项里，**等哪一轮能实机逐屏验收时再搬**（搬法是机械的：
   `draw_string_outline(...) + draw_string(...)` 两行 -> `TextDraw.draw(...)` 一行）。
5. ★ **玩家提示只能有一个寿命规则**（第 41 轮）：任何"会自己消失的提示"都走
   **`core/fading_message.gd`**（保持 **2.5 秒** + 匀速淡出 **0.5 秒**，业主第 41 轮指定）。
   用法三行：持有 `FadingMessage.new()` -> 要显示时 `show(tr(键))` ->
   自己的 `_process(delta)` 里 `age(delta * 100.0)`；画的时候读
   `is_visible()` / `alpha()` / `text`。配色用它给的两个常量
   （`COLOR_TEXT` / `COLOR_OUTLINE`），**不要在各自的界面里另挑一个黄色**。
   ⚠ 它走的是**界面自己的真实时间**（不是游戏时间）：暂停时提示照样到点消失。
   ⚠ **第 60 轮起分了两支**（业主要了两套不同的提示样式）：
   **关卡内**（战斗中：为什么不能种 / 不能选 / 没有叶绿素）改走
   **`ui/level_tip.gd`**（黑色 50% 底条 + 500 厘秒 + 可提前消失，见 **6.20**）；
   **其余界面**（主菜单 / 档案 / 选卡 / 选关）仍走 `core/fading_message.gd`，
   规则一字未动。两支都遵守"单一来源"：配色 / 时长只在自己文件顶部改。
---

## 6. 「大字号演出」动画：五个横幅（第 29 轮新增；第 48 轮增到五个）

> 业主第 29 轮的需求：*"开局的「ready set plant」动画和「一大波正在接近」的演出效果
> 我感觉不太好"*，并给出了明确规格（放大字号、black 字重、纯红、更粗的描边；
> 三个词硬切、`PLANT!` 更大；横幅改为"极快地从左边飞入 -> 停留 -> 极快飞向右边"）。
>
> ⚠ 这些动画里的每个"横幅"（READY / SET / PLANT! / 大波预警 / **最后一波预警**）
> 第 41 轮（续 3）起外观**各自独立**（见 6.1），第 48 轮起共**五**条
> （新增 `FINAL_WAVE`，并把 `WAVE` 安全更名成 `HUGE_WAVE`）。
>
> **这几个动画的全部可调值都在 `ui/big_text_banner.gd`（外观）与各自的文件（时间轴）里。**

### 6.1 外观：`ui/big_text_banner.gd` 的 `SPECS` 表（五个横幅各自独立）

> ⭐ **第 41 轮（续 3）**：以前只有"正文档 / 加大档"两档，于是 READY / SET / 大波预警
> **被迫共用**同一档，单独调其中一个做不到。现在每个横幅各占 `SPECS` 里的**一条**，
> **字号 / 描边 / 颜色 / 字重 / 字体样式 / 位置**全部可以单独改。
>
> ⭐ **第 48 轮**：① 旗帜波预警的代号 `WAVE` **安全更名**为 `HUGE_WAVE`
> （字符串值 `wave` -> `huge_wave`；它只当表的键用，不进存档与数据文件）；
> ② 新增第五条 `FINAL_WAVE`（"最后一波！"，在**最后一波的第一只僵尸落地**那一刻播），
> 当前数值**与 `PLANT` 逐项一致**（业主："目前先采用和 plant 一致的数值"），但完全独立。

五个横幅的代号与当前值（**要改效果就直接改 `SPECS` 表里对应那一条的对应项**）：

| 代号 | 是哪个横幅 | `font_size` | `outline_width` | `offset_ratio`（位置） |
|---|---|---|---|---|
| `READY` | 开局第 1 个词 | 28 | 7 | `(0, 0)` = 正中 |
| `SET` | 开局第 2 个词 | 28 | 7 | `(0, 0)` = 正中 |
| `PLANT` | 开局第 3 个词（业主：更大） | **36** | 8 | `(0, 0)` = 正中 |
| `HUGE_WAVE` | 旗帜波预警"一大波僵尸正在接近！"（第 48 轮由 `WAVE` 更名） | 28（**英文 20**，见下） | 8（英文 7） | `(0, -0.12)` = 往上挪 12% |
| `FINAL_WAVE` | **最后一波**预警"最后一波！"（第 48 轮新增） | 36（= PLANT） | 8 | `(0, 0)` = 正中 |

每条横幅里可以写的"项"（五条完全一样；缺项会回落到 `DEFAULTS`）：

| 项名 | 意思 | 现在的值 |
|---|---|---|
| `font_size` | 字号（**设计像素**；屏幕上还要 × 界面缩放） | 28 / 28 / 36 / 28 / 36 |
| `outline_width` | 外描边粗细（设计像素，0 = 不要描边） | 7 / 7 / 8 / 8 / 8 |
| `weight` | 字重 | `Fonts.WEIGHT_BLACK`（900）。可换 300/400/500/600/700 |
| `style` | 字体样式（用哪套字体文件） | `Fonts.STYLE_TERROR`（恐怖风，业主指定；字体文件链见第 2 节） |
| `text_color` | 字色（`Color(红,绿,蓝,透明度)`） | 纯红 `Color(1, 0, 0, 1)` |
| `outline_color` | 描边色 | 纯黑 |
| `offset_ratio` | 位置偏移，**按可见区域比例**（窗口改大小，相对位置不变） | READY/SET/PLANT/FINAL_WAVE `(0,0)`；HUGE_WAVE `(0,-0.12)` |
| `offset_px` | 位置偏移，**按设计像素**（微调用） | `(0, 0)` |
| `width_ratio` | 标签宽度占可见宽度比例（居中用） | 0.9 |
| `label_height` | 标签设计高度（只用来算上下居中） | 40.0 |
| `per_locale` | **按语言覆写的项**（第 45 轮新增）。写法 `{"en_US": {想覆写的项...}}`，只覆盖写了的项；语言匹配先试完整 locale 再退到语言前缀（`en_GB` 吃 `en`） | 只有 `HUGE_WAVE` 写了：`{"en_US": {"font_size": 20, "outline_width": 7}}` |

最终位置 = **画面正中 + `offset_ratio` × 可见区域大小 + `offset_px` × 界面缩放**。
算式抽成了纯静态函数 `BigTextBanner.layout_for(代号, 可见矩形, 缩放)`（见 6.1.1）。

> ⚠ **第 45 轮为什么英文单独调小**：业主说中文的大波横幅字号合适、英文"略大"。
> 实测（`terror` + black，标签宽 = `width_ratio × 480` = **432**）：
> 中文「一大波僵尸正在接近！」@28 = **280 像素**；英文
> "A HUGE WAVE OF ZOMBIES IS APPROACHING!" @28 = **432 像素**（正好顶满，描边还会外溢）；
> 降到 20 号后不再顶满。因此
> `HUGE_WAVE.per_locale.en_US.font_size = 20`，中文仍是 28。想换档只改这一行。

> ⚠ 这些动画**不走** `ui/screen_ui_layer.gd` 的 `make_label()`：
> 那个入口的描边粗细是按字号自动算的、颜色固定白，与本处的规格相冲。
> 因此它们自己配一遍主题覆盖 —— **只有 `ui/big_text_banner.gd` 这一个文件需要改外观**。

### 6.1.1 代码里的三个纯静态函数（自测 / 调参都看这里）

| 函数 | 作用 |
|---|---|
| `BigTextBanner.spec_of(代号)` | 取出某横幅的完整外观（`DEFAULTS` + 该条 + **当前语言**的 `per_locale` 覆写，合并后的字典） |
| `BigTextBanner.spec_for_locale(代号, 语言)` | 同上，但**语言由调用方给**（自测用；`spec_of()` 只是传 `TranslationServer.get_locale()`） |
| `BigTextBanner.locale_override_for(表, 语言)` | `per_locale` 匹配规则的**唯一**实现（先完整 locale、再语言前缀） |
| `BigTextBanner.layout_for(代号, 可见矩形, 缩放)` | 定位的**唯一算式**，返回 `{"size":.., "position":..}`（不碰任何节点，自测直接断言） |
| `BigTextBanner.ALL` | 五个代号的清单（遍历 / 将来做调参面板用；`ready`/`set`/`plant`/`huge_wave`/`final_wave`） |


### 6.2 开场动画的时间轴：`gameplay/battle/ready_set_plant.gd`

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 每个词**显示**多久（**逐词**，不再是共用一个值） | `WORD_SHOW_CS` | `[45, 40, 70]` 厘秒（ready 45 / set 40 / plant 70，业主第 48 轮的规格） |
| 两个词之间**空白**多久（逐词；plant 为 0 = 不隐藏） | `WORD_HIDE_CS` | `[20, 20, 0]` 厘秒 |
| 整个动画多长 | **不用改** —— `total_cs()` 自动推导 | 195 厘秒 = plant 显示结束（45+20+40+20+70）。**旧 `TOTAL_CS` 常量已删除** |
| 哪个词用**哪条外观**（字号 / 描边 / 颜色都在 6.1 的表里） | `WORD_IDS` | `[READY, SET, PLANT]`（第 41 轮续 3 起是代号，不再是"档位"） |
| 每个词显示什么 | `WORD_KEYS` -> `translations/strings.csv` 的 `ui.lifecycle.*` | READY / SET / PLANT! |

⚠ **三个词之间是硬切**（业主：*"三者之间没有渐变，都是直接出现、突变/消失"*）：
`_visible_index_at()` 把"第几厘秒"映射到"显示第几个词或什么都不显示"，
显示区间之间是空白。**不要**在这里加透明度渐变 —— 那是业主明确否掉的。

### 6.3 两个飘字横幅（巨型波 / 最后一波）的时间轴与运镜：`ui/wave_banner.gd`

> ⭐ **第 48 轮起，这一个脚本同时服务两个横幅**：`battle.gd` 里建了两个实例 ——
> `wave_banner`（巨型波预警，`BigTextBanner.HUGE_WAVE`，动画 500 厘秒）与
> `final_wave_banner`（最后一波，`BigTextBanner.FINAL_WAVE`，动画 300 厘秒）。
> 总时长按 `setup()` / `show_banner()` 传入的 `animation_cs` 各自生效；飞入/飞出/淡入淡出是两者共用的。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 巨型波横幅总共飘多久 | `ANIMATION_CS` | 500 厘秒 = 5 秒（业主的规格） |
| **最后一波**横幅总共飘多久 | `FINAL_WAVE_ANIMATION_CS` | 300 厘秒 = 3 秒（业主第 48 轮的规格；比巨型波短） |
| **飞入**多快 | `SLIDE_IN_CS` | 12 厘秒（业主：*"极快速"*；两个横幅共用） |
| **飞出**多快 | `SLIDE_OUT_CS` | 12 厘秒 |
| 淡入 / 淡出多快 | `FADE_IN_CS` / `FADE_OUT_CS` | 8 / 8 厘秒 |
| 停留多久 | 不用改，= 该横幅的总时长 − `SLIDE_IN_CS − SLIDE_OUT_CS`（`hold_cs()` 算） | 巨型波 476 / 最后一波 276 厘秒 |
| 运镜曲线（快慢） | `_ease()` | `3t² − 2t³`（平滑起步与收尾；改成 `t` 就是匀速） |
| 横幅的**上下位置** | 不在这里 —— 见 6.1 的 `SPECS["huge_wave"]["offset_ratio"]` 等 | 画面正中往上 12% |

> 最后一波横幅的**出现时机**：`wave_director.gd` 的 `final_wave` 信号在**最后一波的第一个僵尸真正生成**
> 时发出（`_spawn_entry()` 里拿到有效僵尸节点后、只发一次），`battle.gd::_on_final_wave()` 响应后调
> `final_wave_banner.show_banner()`。文字在 `strings.csv` 的 `ui.wave.final_wave`（`最后一波！` / `FINAL WAVE!`）。
>
> ⚠ **第 52 轮起：最后一波横幅必须等"巨型波"横幅完全退场才进场**（业主：*"final wave 横幅应当在
> huge wave 横幅完全退场之后、最后一波的第一个僵尸进场时才进场，而不应和 huge wave 横幅同时播放。"*）。
> 原因是两个计时器口径不同：波次倒计时按**被倍率缩放的厘秒**走，而横幅动画按**真实物理帧**走 ——
> **加速时倒计时先走完、巨型波横幅还在屏幕上**（1 倍速下两者都是 500 厘秒，只是刚好前后脚）。
> 实现：`wave_banner.finished` 信号 + `battle.gd::_final_wave_pending`。**不要**改成"给 final_wave
> 加一个固定延迟"——不同倍速下的时间差不同，慢动作下甚至是负的；判据必须是"它现在还在不在播"。见设计文档 **16.57 ②**。

> ⚠ 横幅**没有纵向运动**。第 29 轮第一版是"缓缓上升"，业主明确否掉了：
> *"目前的缓缓上升不够平滑且太机械了"*。现在只有横向位移 + 淡入淡出。

### 6.4 叶绿素携带者的闪光：`gameplay/entities/zombie.gd` + `ui/placeholder_visual.gd`

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 闪光的**颜色** | `placeholder_visual.gd` 的 `PLANT_FOOD_GLOW_COLOR` | 黄绿 `(0.62, 1.0, 0.20)` |
| 闪光**最亮**的程度 | 同上 `PLANT_FOOD_GLOW_MAX_ALPHA` | 0.75（1.0 会把僵尸糊成一块黄绿） |
| 闪光的**快慢** | `zombie.gd` 的 `PLANT_FOOD_GLOW_PERIOD_CS` | 100 厘秒一个来回 |
| 闪光的**明暗范围** | `zombie.gd` 的 `PLANT_FOOD_GLOW_PEAK` / `PLANT_FOOD_GLOW_FLOOR` | 1.0 / 0.35（不取 0：那是"闪烁"而不是"呼吸"） |
| 闪光的**曲线** | `zombie.gd::_tick_plant_food_glow()` 的 `wave * wave` | `sin²`（柔和呼吸）；改成 `wave` 就是三角波 |

### 6.5 叶绿素计数 HUD：`ui/plant_food_hud.gd`

> ⚠ 这一行的数值第 31 / 34 轮改过两次（它同时是"可点选的叶绿素工具"），下表是**当前值**
> （第 39 轮核对：与代码一致）。更完整的可调项见 **6.12**。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 贴右边多远 | `MARGIN` | 4 |
| **给右上角按钮预留的高度** | `TOP_RESERVED_PX` | 28（三个按钮就排在它上面） |
| 整行高度 / 圆点大小 | `ROW_HEIGHT` / `DOT_RADIUS` | 14 / 3.5 |
| 圆点颜色 | `COLOR_TEXT`（= `PlantFoodBank.COLOR`，**单一来源**） | 黄绿（与携带者的闪光同色系） |
| 文案 | `translations/strings.csv` 的 `ui.hud.plant_food` | `叶绿素 %d` |

### 6.6 铲子按钮：`ui/shovel_button.gd`（第 32 轮新增）

和右上角那三个按钮（`ui/speed_controls.gd`）是同一套观感：**深色描边 + 纯色填充 + 一个词**。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 按钮大小 | `BUTTON_SIZE` | 30×24（虚拟像素，写得出"铲子"两个字） |
| 距屏幕右下角多远 | `MARGIN` | 8 |
| **未选中的底色** | `COLOR_IDLE` | 深灰 `(0.20,0.22,0.26,0.85)`（与右上角三个按钮一致） |
| **选中（"按钮发生变化"）的底色** | `COLOR_SELECTED` | 亮黄 `(1.0,0.97,0.55,0.95)`（与卡槽的选中边框同色系） |
| 选中/未选中的字色 | `COLOR_GLYPH_SELECTED` / `COLOR_GLYPH_IDLE` | 近黑 / 白（黄底上白字看不清，因此选中时反转） |
| 描边色 | `COLOR_OUTLINE` | 深色 `(0.04,0.07,0.04,0.95)`（与占位图形同一套） |
| 字号 | `FONT_SIZE` | 8 |
| 文案 | `translations/strings.csv` 的 `ui.shovel.label` | `铲子` |

### 6.7 "就是它入侵了房屋"的红框：`gameplay/placeholder_visual.gd`

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 颜色 | `HOUSE_INTRUDER_COLOR` | 亮红 `(1.0, 0.13, 0.08, 1.0)` |
| 画在图形外多远 / 线宽 | `HOUSE_INTRUDER_PADDING` / `HOUSE_INTRUDER_WIDTH` | 3 / 2（虚拟像素） |
| 谁会被标上 | `Zombie.mark_house_intruder()`（由 `Battle._on_zombie_reached_house()` 调） | 判负时的那一只 |

### 6.8 主菜单：`ui/main_menu.gd`（第 33 轮新增）

⚠ 业主说明"草图仅供参考，不应是最终效果的实际呈现" —— **配色与尺寸都在这一个文件顶部的
常量里**，想调观感只改这里。布局（四块区域的位置与主次）见设计文档 **11.8.1**。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 左上"玩家卡"的位置与大小 | `CARD_RECT` | `(8, 8, 168×26)` |
| 右上**三个**小按钮的大小 / 间距 / 边距 | `SMALL_BUTTON` / `SMALL_GAP` / `MARGIN` | 30×20 / 4 / 8（从右往左：退出 / 设置 / **`中/En` 语言**，第 39 轮加） |
| **语言按钮的颜色** | `COLOR_LANG` / `COLOR_LANG_HOVER` | 灰蓝 `(0.28,0.40,0.62)`（**不属于**草图四色，见设计文档 14.4 第 41 项） |
| 语言按钮的**文案** | `translations/strings.csv` 的 `ui.language.button` | `中/En`（两份 CSV 同值） |
| 左下四个方块按钮 | `SQUARE_SIZE` / `SQUARE_GAP` | 28×28 / 4 |
| 右侧三个模式按钮 | `MODE_WIDTH` / `MODE_HEIGHT` / `MODE_GAP` / `MODE_TOP` | 176×20 / 4 / 40 |
| **冒险按钮（最大那个）** | `ADVENTURE_SIZE` / `ADVENTURE_BOTTOM` | 176×**44** / 10（距屏幕下边缘） |
| 蓝区颜色（用户/版本） | `COLOR_CARD` / `COLOR_CARD_HOVER` | `(0.18,0.42,0.82)` / 亮一档 |
| 绿区颜色（商店/图鉴…） | `COLOR_GREEN` / `COLOR_GREEN_HOVER` | `(0.22,0.68,0.38)` |
| 红区颜色（设置/退出） | `COLOR_RED` / `COLOR_RED_HOVER` | `(0.78,0.22,0.22)` |
| 黄区颜色（四个模式） | `COLOR_YELLOW` / `COLOR_YELLOW_HOVER` | `(0.95,0.80,0.18)`（用深色字） |
| **未解锁**模式的颜色 | `COLOR_LOCKED` | 暗黄灰 `(0.32,0.30,0.22)` |
| 提示文字（"尚未开放"）停留多久 | ~~`MESSAGE_CS`~~ **已废弃**（第 41 轮起走 `core/fading_message.gd`：2.5 秒 + 0.5 秒淡出） |
| **退出二次确认弹窗**（第 40 轮） | `CONFIRM_SIZE` / `CONFIRM_PADDING` / `CONFIRM_BUTTON_HEIGHT` | 196×84 / 8 / 18。文案 `ui.menu.quit_confirm`，按钮 `ui.menu.quit_yes` / `ui.menu.quit_cancel`；结构见设计文档 16.40 ④ |

### 6.9 常规设置面板：`ui/settings_panel.gd` + `ui/ui_theme.gd`（第 33 轮新增）

面板**底板**是手绘的（`COLOR_SCRIM` / `PANEL_SIZE` / `ROW_HEIGHT` / `LABEL_WIDTH`），
**控件**是引擎内置的，皮肤由 `ui/ui_theme.gd` 在代码里造（改皮肤只改那一个文件）。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 面板大小 / 行高 / 行距 / 左边那列名字的宽度 | `PANEL_SIZE` / `ROW_HEIGHT` / `ROW_SEPARATION` / `LABEL_WIDTH` | **288×178**（第 39 轮改成黄金比例）/ 17 / 2 / 104 |
| ⚠ **一页最多几行** | 由上面几个值决定（画布只有 **270** 高） | 5 行/页（最高的"视频选项"页：用户界面缩放、游戏画面缩放、窗口分辨率、全屏模式、**语言**；手机少窗口那两项） |
| 分类页签 | `TAB_AUDIO` / `TAB_VIDEO` / `TAB_GAME` / `TAB_ACCESS` | 音频 / 视频（含**语言**）/ 游戏（仅主菜单，第 40 轮起含**倍速**）/ 辅助功能（第 40 轮起含**隐藏功能提示**） |
| 面板内小提示 / 小确认框的宽度、遮罩 | `_popup_width()` / `POPUP_SCRIM` | 面板宽 −24 且 ≤260 / 黑 45% |
| 面板底色 / 描边 / 标题色 | `UiTheme.COLOR_PANEL` / `COLOR_PANEL_BORDER` / `COLOR_TITLE` | 深蓝灰 / 近黑 / 亮黄 |
| 按钮三态（普通/悬停/按下） | `UiTheme.COLOR_BUTTON` / `_HOVER` / `_PRESSED` | 深灰 → 浅灰 → 更浅 |
| **"开"的强调色**（继续游戏、开着的开关、选中的页签、滑块把手悬停） | `UiTheme.COLOR_ACCENT` / `COLOR_ACCENT_HOVER` | 亮黄 `(1.0,0.97,0.55)` |
| **滑块的槽 / 已填充 / 把手** | `UiTheme.COLOR_SLIDER_BG` / `COLOR_SLIDER_FILL` / `_build_slider()` | 亮一档深灰 `(0.26,0.28,0.33)`（⚠ 见下方警告）/ 黄绿；把手是**自绘小圆点**（`_dot_icon()`，默认图标 16×16 会顶破行高） |
| 下拉框（`OptionButton`）与弹出列表 | `_build_option()` 里的几个 `set_stylebox` | 与按钮同一套 |
| 圆角 | `UiTheme.CORNER` | 2（**×GUI 缩放**，见 6.13） |
| **开关**为什么是文字按钮而不是勾选框 | 见 `ui/settings_panel.gd` 的 `_make_toggle()` 注释 | 勾选框最小高 24px 会把面板撑破 |
| **语言**那一行 | `_build_rows()` 里 `_add_choice_row(video, "ui.settings.language", ...)` | 选项文字 = 语言自称；换页签/挪位置只改这一行的 parent |
| **倍速**那一行（第 40 轮） | `_add_speed_row(game)` + `GameSettings.SPEED_OPTIONS` | 固定刻度滑块（0…7 档），右边显示"1.75 倍" |
| **恢复默认**按钮（第 40 轮） | `_add_reset_button()` / `_place_reset_button()` | 标题栏右侧；弹窗 `_on_reset_pressed()` 三选一（`reset_this_page` / `reset_all` / `cancel`） |
| **隐藏功能**的长按与倒计时（第 40 轮） | `TITLE_HOLD_MS` / `COUNTDOWN_MS` / `ui.settings.hidden_*` | 长按标题 5 秒 -> 带倒计时的确认框；提示在辅助功能页底部 + "过大"警告里 |

> ⚠⚠ **改滑块的槽之前先读 HANDOFF 4.26**：Godot 的 `Slider` 用
> **`stylebox->get_minimum_size().height`** 当轨道高度，而它就是上下 **content margin 之和** ——
> 把 margin 写成 0 会让轨道**零高度**（屏幕上只剩把手，而且没有任何报错）。
> 现在留 `3 × GUI 缩放` 像素。

### 6.10 玩家档案与进度面板：`ui/profile_panel.gd`（第 33 轮新增）

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 面板大小 / 行高 / 两列间距 | `PANEL_SIZE` / `ROW_HEIGHT` / `COLUMN_GAP` | 432×236 / 15 / 8 |
| 列表行底色（普通/悬停/选中） | `COLOR_ROW` / `COLOR_ROW_HOVER` / `COLOR_ROW_SELECTED` | 三级深灰 |
| "当前档案 / 已通关"的强调色 | `COLOR_OK` | 黄绿 `(0.62,1.0,0.20)` |
| 警示文字（删除确认、"还没有进度"） | `COLOR_WARN` | 橘红 `(1.0,0.55,0.30)` |

> ⚠ 这个面板**已经接近满屏**（432×236 / 画布 480×270），而第 39 轮起它也乘 GUI 缩放 ——
> 于是**从 125% 起四边都会被切**（实测见设计文档 11.10.3）。要治本就得**改小它的 `PANEL_SIZE`**，
> 那是业主的设计决定（14.4 第 39 项）。

### 6.11 卡牌与两列卡槽：`ui/seed_pack.gd` + `core/plant_types.gd`（第 34 轮）

**第 34 轮起卡槽分成两列**（左普通 / 右奇兵），但**绘制代码只有一份** ——
下面的常量同时管两列。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| **三种植物类型的卡牌底色** | `PlantTypes.CARD_COLORS`（`core/plant_types.gd`） | 普通 `#50c6aa`（第 15 轮原色）/ 融合 `#d060e0` / 奇兵 = 叶绿素色 |
| **叶绿素的颜色**（奇兵卡底色 + HUD 文字 + 消耗圆） | `PlantFoodBank.COLOR`（`core/plant_food_bank.gd`）**唯一来源** | `(0.62, 1.0, 0.20)` |
| **植物本体在叶绿素时间里的底色**（第 50 轮） | `PlantTypes.PLANT_FOOD_BODY_COLOR`（`core/plant_types.gd`） | **亮白 `#ffffff`**（第 50 轮从"叶绿素的黄绿色"改来） |
| **亮白底上的名字颜色**（第 50 轮） | `Plant.TEXT_COLOR_ON_BRIGHT_BODY`（`gameplay/entities/plant.gd`） | 近黑的深绿 `(0.06, 0.10, 0.06)`；没有叶绿素时是 `TEXT_COLOR_DEFAULT`（白） |
| 单卡尺寸 / 间距 / 左列起始 y | `CARD_SIZE` / `CARD_GAP` / `CARD_TOP` | 48×28 / 2 / 32 |
| **右列**（奇兵）距右边缘与起始 y | `RIGHT_MARGIN` / `RIGHT_TOP` | 4 / 46（要在右上角三按钮 + 叶绿素那一行**之下**） |
| 阳光圆（黄） / 叶绿素圆（紫） | `SUN_COLOR` / `PLANT_FOOD_COST_COLOR` / `SUN_RADIUS` / `SUN_MARGIN` | `#f5d21a` / `#8b2fd6` / 5 / 3 |
| 消耗数字颜色 | `COST_COLOR_OK` / `COST_COLOR_POOR` / `COST_COLOR_PLANT_FOOD` | 黑 / 红 / **白**（业主指定叶绿素恒白） |
| **剩余次数 `×N`**（右上角小字） | `USES_FONT_SIZE` / `USES_COLOR` / `USES_OUTLINE` | 6 / 深紫 / 1 |
| **卡牌黑描边宽度**（第 51 轮 2.0 -> 1.5） | `BORDER` | **1.5**（设计像素，乘 GUI 缩放） |
| **消耗圆黑描边宽度**（第 51 轮新增） | `CIRCLE_BORDER` | **0.8**（`maxf(0.5, CIRCLE_BORDER * k)`，下限 0.5） |
| **选中态亮黄边框宽度**（第 51 轮从 `BORDER` 拆出） | `SELECTED_BORDER` | **2.0**（不跟黑色描边一起变细） |
| **空卡槽**的内底色（第 51 轮，仅局前） | `EMPTY_SLOT_COLOR` | 灰绿 `(0.17, 0.20, 0.19, 0.85)`；外框用 `CARD_BORDER_COLOR`，尺寸 = 真卡 |
| **中间网格卡牌 / 消耗圆描边**（第 51 轮新增，`ui/seed_select_panel.gd`） | `CARD_BORDER` / `CIRCLE_BORDER` | **0.8 / 0.8**（网格卡更大，比卡槽卡更细） |
| 冷却秒数 / 两种遮罩 | `COOLDOWN_*` / `MASK_ALPHA` | 见文件头（与第 17 轮相同） |
| 两列的卡槽序号基数 | `SLOT_BASE_LEFT` / `SLOT_BASE_RIGHT` | 0 / 100 |

> ⚠ 上表的尺寸/间距**都是设计像素**：第 39 轮起它们会乘"用户界面缩放"（见 **6.13**），
> 卡牌里的三个字号也一样。`ui/seed_pack.gd` 因此需要注入"屏幕 UI 层"
> （`setup(..., screen_ui_ref)`，由 `battle.gd::_make_seed_pack()` 传）。

> **第 51 轮：选卡阶段的空卡槽与"一律可用"**
> * **空卡槽**只在局前出现（`SeedPack.slot_count()` = 局前 `maxi(card_count(), slots)` /
>   战斗 `card_count()`），画法 = `CARD_BORDER_COLOR` 外框 + `EMPTY_SLOT_COLOR` 内底，
>   尺寸与真卡完全一致（同一个 `CARD_SIZE × k`）。**它不进命中判定**，点空槽没有反应。
> * **局前所有卡一律"可用"**：`cost_text_color()` 让阳光数字恒黑（叶绿素圆本来就恒白）、
>   `card_available()` 恒 true，因此冷却轮辐 / `×N` / 不可种植遮罩都不画。
>   开局 `clear_prebattle()` 之后三处立刻恢复原规则（见设计文档 **11.9.1**）。
> * **描边**：`BORDER` = 1.5（黑色卡框）、`CIRCLE_BORDER` = 0.8（消耗圆）、
>   `SELECTED_BORDER` = 2.0（选中态亮黄，**不跟着变细**）。中间网格那一份在
>   `ui/seed_select_panel.gd`（`CARD_BORDER` / `CIRCLE_BORDER` = 0.8，网格卡更大所以更细）。

> ⚠ **两列的序号必须错开**（冷却与每关使用次数都按 `"slot:N"` 记账）。
> ⚠ 调试读数（F1 可关）画在右下角，会压在奇兵卡槽那一片上 —— 卡牌本身画在它**之上**
> （后 `add_child`），因此不影响可读性与点击，但视觉上比较挤。

### 6.12 叶绿素那一行（可点的"工具"）：`ui/plant_food_hud.gd`（第 34 轮）

它**既是 HUD 又是一个可被选中的工具**（业主：叶绿素和植物卡、铲子是同一套逻辑）。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 文字/圆点的颜色 | `COLOR_TEXT`（= `PlantFoodBank.COLOR`，**单一来源**） | 黄绿 `(0.62,1.0,0.20)` |
| 位置（右侧 / 给右上角按钮让出的高度） | `MARGIN` / `TOP_RESERVED_PX` / `ROW_HEIGHT` | 4 / 28 / 14 |
| **选中时的底色与字色** | `COLOR_SELECTED_BG` / `COLOR_SELECTED_TEXT` | 亮黄（与铲子按钮同一套）/ 近黑 |
| 点得中的范围比文字大多少 | `PAD_X` / `PAD_Y` | 2 / 1 |

### 6.13 GUI 缩放：**哪些数值是"设计像素"**（第 39 轮）

第 39 轮起"用户界面缩放"缩放**所有屏幕 UI**（不再只是文字，见设计文档 **11.10**）。
改任何界面数值之前先记住这条口径：

| 数值 | 写法 | 谁会乘倍率 |
|---|---|---|
| 上面各节列出的**尺寸 / 间距 / 边距 / 行高** | 直接写**设计像素**（= 100% 时的数值） | 绘制/布局处 `× ScreenUiLayer.scale_of(_screen_ui)` |
| **字号** | 直接写设计字号 | `_screen_ui.font_size(设计字号)`（引擎 `Label` 由 `make_label()` / `_apply_label_size()` 负责） |
| **内置控件的皮肤**（圆角、样式盒内边距） | `ui/ui_theme.gd` 里的 `CORNER` / 3.0 / 1.0 | `UiTheme.build(字号, 倍率)` 里乘 |
| **画在世界坐标里的文字**（血条、伤害数字） | 不乘 | 它们是像素美术那一侧（14.4 第 40 项） |

**加一个新组件时要做的两件事**：
1. 用 `ScreenUiLayer.scale_of(_screen_ui)` 换算几何量（**不要**自己读 `GameSettings.gui_scale_percent`）；
2. 实现 `func on_gui_scale_changed() -> void:`（在里面重排 + `queue_redraw()`）——
   `set_gui_scale()` 会**递归广播**它，**没有需要维护的组件清单**（见 HANDOFF 4.24）。

> ⚠ 若组件里有**自己设过字号**的 `Label`（不走 `make_label()`），必须写 meta
> `base_font_size`（否则会被 `_refresh_all_labels()` 刷回正文 8 号，见 HANDOFF 4.23）。

### 6.14 爆炸覆盖范围的**调试图形**：`ui/effects` + `gameplay/battle_ui.gd`（第 41 轮）

业主第 41 轮：*"我希望增加一个调试功能：当爆炸产生时（樱桃炸弹，土豆地雷，冰冻生菜等等），
在屏幕上画一个短暂停留半秒的不透明度为 0.3 的圆形或方形（颜色为这次爆炸的伤害类型的亮色，
不造成伤害则使用 typeless damage 的亮色），来展示爆炸会覆盖的范围。"*

**它画的是"爆炸会打到哪儿"**，因此是**世界坐标**里的图形（随摄像机一起放大），
于是玩家能真的拿它判断"这一炸盖没盖到那只僵尸的正中心"。

| 我想改…… | 动这个常量 | 现在的值 |
|---|---|---|
| 停留多久 | `gameplay/battle_ui.gd` 的 `DEBUG_SHAPE_CS` | 50 厘秒（半秒，业主指定） |
| 填充的不透明度 | 同上 `DEBUG_SHAPE_ALPHA` | 0.3（业主指定） |
| 边界线的额外不透明度 / 宽度 | 同上 `DEBUG_SHAPE_OUTLINE_ALPHA` / `DEBUG_SHAPE_OUTLINE_WIDTH` | 0.8 / 1（业主选的"0.3 填充 + 一圈更实的同色描边"） |
| **颜色** | `core/damage_types.gd` 的 `BRIGHT_COLORS`（经 `core/effects.gd::debug_color()`） | 按**这次爆炸的伤害类型**取亮色；**不造成伤害**时取**无类型**的亮色（业主指定） |
| 什么时候显示 | `F1` 的调试视图（`Battle._on_debug_mode_changed()`） | **"完整"与"仅布局"两种模式都画**，只有"关闭"才不画（与分区色块同一口径） |
| 记哪些爆炸 | `core/effects.gd` 的 `resolve_explosion()`（**唯一入口**） | 每一次结算都记一笔几何 + 颜色，由叠层取走 |

> ⚠ **"记账"在 `core/effects.gd`、"画"在 `gameplay/battle_ui.gd`**：前者是纯规则层
> （不认识摄像机），后者才在世界坐标里。取走用的是 `Effects.take_recent_explosions()`
> （**取出即清空**），所以不会同一个爆炸画两次，也不会在按开 `F1` 时突然冒出旧账。
>
> 离屏渲染实测（第 41 轮探针）：圆心处 alpha = **0.298 ≈ 0.3**、颜色 = 爆炸伤害亮色 ×
> alpha；穿过圆心的横向宽度 **98 像素**（= 2×48 + 1 像素描边）；矩形 **65×33**
> （数据里是 64×32）；不造成伤害的那一场是**白**（无类型亮色）。


### 6.15 图鉴：`ui/almanac_panel.gd`（第 53 轮）

图鉴是**整块手绘**的界面（与主菜单 / 档案面板同一套做法）：颜色、尺寸、字体全部集中在一个
文件里，文字一律走 `core/text_draw.gd`。**没有新增字体样式**。

**(a) 颜色（文件顶部的 `COLOR_*`）**

| 想改什么 | 常量 | 现在的值 |
|---|---|---|
| 总览 / 详情页的米黄底 | `COLOR_BOARD` / `COLOR_BOARD_EDGE` | `(0.86,0.73,0.47)` / 深一档的木框色 |
| 分类列表页的深青底 | `COLOR_TEAL` / `COLOR_TEAL_LIGHT` | `(0.13,0.30,0.31)` / `(0.18,0.40,0.41)` |
| 右侧内容板（米白纸） | `COLOR_PAPER` / `COLOR_PAPER_LIGHT` | `(0.95,0.89,0.73)` / `(0.99,0.96,0.88)` |
| 石头标题栏 | `COLOR_STONE` / `COLOR_STONE_DARK` | `(0.70,0.72,0.74)` / `(0.52,0.54,0.57)` |
| 描边 / 文字 | `COLOR_BORDER` / `COLOR_BORDER_SOFT` / `COLOR_INK` / `COLOR_INK_DIM` / `COLOR_TEXT_LIGHT` / `COLOR_TEXT_SHADOW` | 深棕描边 + 米白字 + 文字投影（浅底上改用 `COLOR_INK`） |
| 高亮 / 选中（页签、悬停边框、选中卡） | `COLOR_ACCENT` | 亮黄 `(1.0,0.86,0.30)` |
| 翻页箭头（可点 / 到端变灰） | `COLOR_ARROW` / `COLOR_ARROW_OFF` | 橙 `(0.98,0.62,0.16)` / 灰 `(0.58,0.55,0.48)` |
| 关闭 / 返回按钮（普通 + 悬停） | `COLOR_BUTTON_RED(_HOVER)` / `COLOR_BUTTON_DARK(_HOVER)` | 红 / 深褐两套 |
| 增益开关的"已启用" | `COLOR_OK` | 绿 `(0.42,0.78,0.32)`（禁用是灰） |

> ⚠ **条目自己的主题色不在这个文件里**：大类主题色 / 图标在 `core/almanac.gd` 的
> `category_color()` / `category_icon()`，详情页左栏的 accent 在 `AlmanacPanel._detail_accent()`。
> 改"植物卡片是什么绿"请动 `core/almanac.gd`（它是唯一出处，界面不再挑色）。

**(b) 尺寸（文件顶部；全部是设计像素，使用时乘 `_k()`）**

| 想改什么 | 常量 | 现在的值 |
|---|---|---|
| 面板距屏幕边缘的留白 | `MARGIN` | 4 |
| 石质标题栏（总览） | `TITLE_HEIGHT` / `TITLE_WIDTH_RATIO` | 24 / 0.68（再夹到 ≤ 336） |
| 总览 2×2 大卡片的间距 / 内缩 | `CARD_GAP` / `CARD_INSET` | 10 / 10 |
| 关闭 / 返回按钮 | `CLOSE_SIZE` / `BACK_SIZE` | 58×16 / 50×16 |
| 小类标签行 | `TAB_HEIGHT` / `TAB_GAP` | 18 / 3（宽度 = 可用宽度 ÷ 标签数） |
| 卡片网格 | `GRID_COLS` / `GRID_ROWS` / `GRID_GAP` | **6 × 2**（12 条/页）/ 4 |
| 增益列表每页几行 | `PERK_ROWS_PER_PAGE` | 6 |
| 详情页左栏宽度 / 两块面板高度 | `DETAIL_LEFT_RATIO` / `DETAIL_PANEL_RATIO` | 0.33 / 0.76 |
| 详情页页签行 | `DETAIL_TAB_HEIGHT` | 16 |
| 详情页翻页箭头 | `ARROW_WIDTH` / `ARROW_HEIGHT` | 12 / 26（贴在屏幕左右边缘） |

> 规则：**几何只在 `_xxx_rect()` 里算**（`_board_rect()` / `_tab_rects()` / `_card_rect()` /
> `_detail_left_rect()` …）；绘制与命中判定共用同一批矩形（本工程 4.41 的约定）。
> 改布局 = 改常量 + 对应的 `_xxx_rect()`，**不要**在绘制代码里写死像素。

**(c) 排版（文字）**

* **大标题 / 大类名**：`Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)`，11 / 10 号，
  浅底上用深字、深底上用米白字 + 深色描边。
* **条目名 / 页签 / 按钮 / 开关**：`Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)`（7 / 6 号）。
* **正文**（简介 / 详细 / 故事 / 列表里的一行简介）：`Fonts.regular()`，7 号；辅助小字 6 号。
* **简介页的属性条目与特性**（第 70 轮新增）：
  * 每一条属性 = **标题（粗体，7 号）+ 内容**（正文色，7 号）**同一行**，
    内容跟在标题后面，用**实际墨迹宽度**推进（`TextMetrics.advance_width()`）；
  * **特性** = 一行**加粗小标题「特性」** + 每条特性一行，
    每条前面一个 `·`、整条缩进 10 像素（`10.0 * _k()`）、正文色；
  * **0 条特性 ⇒ 那一整块不画**（连小标题都没有）；
  * 特性**排在所有属性条目的后面**；
  * 行高与属性条目**同一套**（`TextDraw.line_advance()`），
    否则滚到底时最后一行会被裁掉（见 `_feature_list_height()`）。
* 全部文字走 `core/text_draw.gd`：面板里的 `_draw_line()` / `_draw_paragraph()` /
  `_draw_wrapped_centered()` 三个小工具只是 TextDraw 的包装（居中、折行、裁切、行距都在 TextDraw
  里，见 **2.4**）；**不要在面板里自己算行距 / 换行 / 按墨迹居中**（第 5 节第 4 条）。
* **没有新增字体样式**：图鉴用的就是 `default` 与 `burbank_big` 两支。想换家族去改
  `core/fonts.gd`，不要在图鉴里写死字体文件名。
* ⚠ **详情页正文画在裁剪层 `_detail_body_layer` 里** ⇒ 那一段的绘制命令
  **必须走 `_target()`**（写死 `self.draw_line()` 会被引擎**静默丢弃** ——
  第 69 / 70 轮各踩过一次，见 `HANDOFF_PROMPT.md` **4.81**）。

**(d) 小类标签为什么是"横向等宽弹性"（i18n 的理由）**

业主第 53 轮的要求是：**不能竖排、不能太窄。** 官方图鉴的小类标签在屏幕**左侧竖排**，
而本作要支持中 / 英双语 —— 英文的 "Regular Plants" / "Fusion Plants" 竖排必须旋转 90° 才能塞进去，
既难读又会在窄条里折行。因此标签做成**横向一排、宽度 = 可用宽度 ÷ 标签数**（`_tab_rects()`）：
加 / 删小类、或换成第三种更长的语言时，**只需要改这一处布局**。离屏渲染的英文四张图
（总览 / 植物列表 / 僵尸列表 / 僵尸详情）逐张确认过不折行。

**(e) 性能约定（改这一块之前必读）**

详情页立绘的 idle 动画画在**独立子控件 `_portrait_layer`** 上：每帧只重画那一小块
（几个圆 + 一个形状），面板底色 / 网格 / 文字只在状态变化时重画；不在详情页时 `_process` 关闭。
⚠ 立绘层的绘制必须用 `_draw_round_on()` / `_draw_shape_on()` 这种**显式指定 canvas** 的版本
（在子控件的 `draw` 信号里对父控件调 `draw_*()` 会报错，见 `HANDOFF_PROMPT.md` **4.81**）。

⚠ **面板自身必须铺满可见矩形**：图鉴是挂在 `CanvasLayer` 下的整屏 `Control`，`_ready()` 与每次
`_refresh()` 都会调 `_sync_bounds()`（`position / size = get_viewport().get_visible_rect()`）。
`Control` 的鼠标命中按它**自己的 `size`** 判定 —— 漏了这一步会"画面完全正确、鼠标完全点不动"
（第 53 轮验收抓到的阻断级缺陷，见 `HANDOFF_PROMPT.md` **4.84**）。新做整屏面板时先抄这一句。


## 9. 文字的自动换行：不在单词内断行 + 避头尾（第 44 轮）

业主第 44 轮的规格（原文）：

> 打印文字时，注意自动换行的规则。无论当前的用户界面是什么语言，都不应在单词内部自动换行
> （除非这个单词实在是太长，以至于一行塞不下它），标点也要遵循避头尾原则。后置标点包括
> `!),.:;?]}¨·ˇˉ―‖'"…∶、。〃々〉》」』】〕〗！＂＇），．：；？］｀｜｝～`，
> 它们不能因自动换行而被换行到一行的开头。前置标点包括
> `([{·'"〈《「『【〔〖（．［｛`，它们不能因自动换行而被留在一行的结尾。
> 用 `'\n'` 进行的手动强制换行可以不遵循这个规则。

### 9.1 唯一实现

`core/text_draw.gd::wrap_lines(font, text, font_size, max_width) -> PackedStringArray`
（第 41 轮起 `core/text_draw.gd` 就是"文字打印的唯一实现"）。两个标点集合是那里的
`PUNCT_TRAILING` / `PUNCT_LEADING` 两个常量。

⚠ **不要在任何界面里再写一份折行**：`ui/seed_select_panel.gd::_wrap()` 曾经有自己的
逐字折行，第 44 轮改成**转调** `wrap_lines()`（两份实现必然分叉：一处的规则改了、
另一处没改）。

### 9.2 算法要点

1. `\n` 切段，逐段独立换行（**手动换行不受禁则约束**，这是业主明确允许的）。
2. 段内切"断行块"：一个空白块 / 一个东亚字符（汉字、假名、谚文、东亚标点 —— 中文逐字断）/
   一个完整词（ASCII 标点天然粘进前一个词，例如 `world!`）。
   中英混排 `中文abc` -> `中` / `文` / `abc`。
3. 贪心填行，宽度一律用 `font.get_string_size(候选整行, ...)` 量。
4. 溢出时先过禁则：行尾是**前置标点** -> 把后面那一块拖进本行；
   这一块以**后置标点**开头 -> 粘到本行行尾。两条都只"粘"，代价是本行**略超** `max_width`
   （禁则优先于宽度）。
5. 行首且这一块自己就比一行宽 -> 逐字硬拆（业主："除非这个单词实在是太长"）。
6. `．`（U+FF0E）与 `·`（U+00B7）同时在两个集合里：**按后置优先**处理（正式中文避头尾里
   句点属后置）。

### 9.3 名字的字体（第 44 轮）

业主：*"植物卡槽内的植物的名字，预览块内的标题（植物名字），预览出怪（"本关会出的僵尸"）
内僵尸的标题（名字）都使用 burbank 样式。"*

三处一律 `Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)`：

| 位置 | 文件 |
|---|---|
| 游戏内卡槽的卡牌名字 | `ui/seed_pack.gd::_draw_card()` |
| 选卡界面的卡面 / 预览块标题 / 出怪预览僵尸名 | `ui/seed_select_panel.gd`（`NAME_STYLE` / `_name_font()`） |

⚠ 字体样式只回答"用哪些字体家族"（`core/fonts.gd` 的 `FAMILIES`），**不规定字重与字号**
—— 换字体只改那一处。

---

### 6.16 选关界面：`ui/level_select_panel.gd` + 教程询问：`ui/tutorial_prompt.gd`（第 54 轮新增）

两个界面都是**整块手绘**（与主菜单 / 图鉴同一套做法）：颜色、尺寸、字体全部集中在文件顶部，
文字一律走 `core/text_draw.gd`，提示走 `core/fading_message.gd`。**没有新增字体样式**
（标题用 `burbank_big` 粗体，与图鉴标题同一支）。

**(a) 选关界面（`ui/level_select_panel.gd`）**

| 想改什么 | 常量 | 现在的值 |
|---|---|---|
| 背景（深草坪绿） | `COLOR_BOARD` / `COLOR_BOARD_EDGE` | `(0.10,0.26,0.12)` / 深一档 |
| 关卡节点（普通 / 已通关 / 锁定 / 悬停） | `COLOR_NODE` / `COLOR_NODE_CLEARED` / `COLOR_NODE_LOCKED` / `COLOR_NODE_HOVER` | 米黄 `(0.91,0.87,0.72)` / 绿 `(0.62,0.82,0.50)` / 深灰 `(0.34,0.36,0.33)` / 亮米 `(1.0,0.96,0.82)` |
| 节点之间的路径线 | `COLOR_PATH` | `(0.72,0.66,0.42)` 0.9 透明 |
| "当前关卡"的黄环 / 徽章色 | `COLOR_ACCENT` | 亮黄 `(1.0,0.85,0.25)` |
| 已通关 / 未解锁徽章 | `COLOR_OK` / `COLOR_LOCKED` | 绿 `(0.30,0.62,0.24)` / 红 `(0.80,0.34,0.26)` |
| 顶栏按钮 / 场景页签 | `COLOR_BUTTON(_HOVER)` / `COLOR_TAB` / `COLOR_TAB_ACTIVE` | 灰蓝 `(0.26,0.34,0.44)` / 深绿 `(0.20,0.30,0.22)` / 亮绿 `(0.46,0.62,0.34)` |
| 货币小签（金币 / 宝石） | `COLOR_COIN` / `COLOR_GEM` | 金 `(0.88,0.72,0.26)` / 蓝 `(0.52,0.74,0.95)` |
| 尺寸 | `TOP_HEIGHT` / `TAB_HEIGHT` / `NODE_SIZE` / `ARROW_SIZE` / `BUTTON_SIZE` | 20 / 16 / 46×42 / 12×26 / 30×16 |
| 一排最多几个关卡节点 | `NODE_COLS` | 6（多余的换行，整行居中） |

**(b) 教程询问界面（`ui/tutorial_prompt.gd`）**

| 想改什么 | 常量 | 现在的值 |
|---|---|---|
| 弹窗尺寸 / 内边距 / 按钮 | `PANEL_SIZE` / `PANEL_PADDING` / `BUTTON_SIZE` | 236×108 / 8 / 96×20 |
| 遮罩 / 面板 / 按钮 | `COLOR_SCRIM` / `COLOR_PANEL` / `COLOR_BUTTON`（主）/ `COLOR_BUTTON_ALT`（次） | 黑 0.55 / 米黄 `(0.93,0.88,0.72)` / 绿 / 褐 |

> ⚠ 关卡节点的**文字**（序号 / 关卡名 / 徽章）都来自翻译键：`name.level.<id>` 与
> `ui.levelselect.*`；场景页签名 = `name.scene.<场景 id>`（由关卡 id 派生，见设计文档 2.17）。
> ⚠ 货币小签只在 `PlayerProfile.coins_unlocked` / `gems_unlocked` 为真时才画（F4 预留）。

---

### 6.17 档案面板的弹窗与骰子：`ui/profile_panel.gd`（第 55 轮新增）

档案面板的三个模态弹窗（新建 / 重命名 / 删除 + 重名确认）全部是**手绘**（与主菜单 / 图鉴
同一套做法）：颜色、尺寸、字体都集中在 `ui/profile_panel.gd` 的文件顶部。

**(a) 弹窗几何（虚拟像素）**

| 想改什么 | 常量 | 现在的值 |
|---|---|---|
| 起名弹窗（新建 / 重命名）尺寸 | `NAME_DIALOG_SIZE` | 208×86 |
| 删除确认弹窗尺寸 | `DELETE_DIALOG_SIZE` | 232×88 |
| 重名确认弹窗尺寸 | `CONFLICT_DIALOG_SIZE` | 248×96 |
| 弹窗内边距 | `DIALOG_PADDING` | 8 |
| 按钮高度 | `DIALOG_BUTTON_HEIGHT` | 16 |
| 三个按钮的宽度（骰子 / 确定 / 取消） | `DICE_BUTTON_WIDTH` / `OK_BUTTON_WIDTH` / `CANCEL_BUTTON_WIDTH` | 30 / 56 / 56 |
| 按钮之间的间距 | `DIALOG_BUTTON_GAP` | 6 |
| 弹窗背后的遮罩 | `DIALOG_SCRIM` | 黑 0.5 |
| 弹窗底板 / 边框 | `UiTheme.COLOR_PANEL` / `COLOR_BORDER` | 米黄面板 / 深色描边 |
| 置灰（最后一个档案时的删除键） | `COLOR_GREYED` | 灰 `(0.5,0.5,0.5,1)` |

**(b) 骰子图标**

| 想改什么 | 去哪 | 说明 |
|---|---|---|
| 骰子长什么样 | 翻译键 `ui.profile.dice`（值 = `🎲`） | 用 **emoji 字体**绘制 |
| emoji 字体家族链 | `core/fonts.gd` 的 `FAMILIES[STYLE_EMOJI]` | ⚠ **不能混进正文链**（见 2.1 的说明） |
| 一个 emoji 字体都没有时 | `ui/profile_panel.gd` 的 `_draw_dice_fallback()` | **手绘兜底**：圆角方块 + 五个点（米白底 + 深色描边） |

> ⚠ **要显示 emoji 就必须显式换字体**：`core/fonts.gd` 的 `_make()` 给每个家族显式关掉了
> `allow_system_fallback`，正文链里**没有** emoji 家族 —— 不换字体的话 🎲 会被画成
> `0x1F3B2` 这样的缺字框（玩家完全看不懂）。写法见 `ui/profile_panel.gd::_open_dialog()`。

---

### 6.18 图鉴的滚动正文与存档栏的绘制：`ui/almanac_panel.gd` + `ui/profile_panel.gd`（第 57 轮新增）

#### (a) 图鉴详情页的**滚动正文**

| 想改什么 | 去哪 | 说明 |
|---|---|---|
| 滚轮滚一格的距离 | `_scroll_step()` | 12 虚拟像素 |
| 拖曳生效的最小位移 | `_DRAG_THRESHOLD` | 3 虚拟像素（小于它算"点击"） |
| 翻页按钮滚多少 | `_page_scroll()` | **一屏的 80%**（留一点重叠，看得出是"接着往下看"） |
| 滑动动画的时长 | `_slide_duration` | 0.18 秒；缓动 = `_ease_out()`（快出慢入） |
| 两端遮罩的浓淡 | `_draw_edge_fade()` 里的 `max_alpha` | 0.5；**深色**（`COLOR_BORDER`）—— 米色纸上的浅色遮罩看不见 |
| 遮罩多高 | `_draw_scroll_edge_masks()` | 10 虚拟像素 |
| 「翻到最前/最后」按钮的宽 | `FIRSTLAST_WIDTH` | 12 虚拟像素（**翻页箭头要内移这么多**，否则两者重叠） |
| 拖曳阈值 | `_DRAG_THRESHOLD` | 3 虚拟像素 |

> ⚠ **正文必须画在子控件里**（`_detail_body_layer`，`clip_contents = true`）——
>   手绘裁不了（`draw_set_transform` 不能裁），不裁的话文字会盖住页签与关闭按钮。
>   同款做法见 `ui/seed_select_panel.gd` 的 `_card_area`。
>
> ⚠ 图鉴的绘制函数一律写死 `self`；正文期间用 `_canvas` 字段把"当前画布"指向裁剪层
>   （`_target()`）。**子控件的坐标系以它自己的左上角为原点**。

#### (b) 存档栏那一行

| 段 | 内容 | 颜色 | 唯一实现 |
|---|---|---|---|
| 左 | 档案名 | 默认色（选中时亮一点） | `core/profile_summary.gd::left_text()` |
| 左（接着） | `(1-3)` / `(T-1)` / `2周目` | **该存档的难度对应的颜色** | `core/difficulty.gd::color()`（简单绿 / 普通黄 / 困难红） |
| 右 | `0/0` + 奖杯图标 | 默认色，**右对齐** | `ProfileSummary.right_text()` |

| 想改什么 | 去哪 |
|---|---|
| 关卡名的显示格式 | `core/profile_summary.gd::level_label()`（教程 `T-1` / 正式 `1-1`） |
| 奖杯图标的**形状** | `ui/profile_panel.gd::_draw_trophy_icon()`（**手绘**，不是 emoji 文字） |
| 奖杯图标的**宽** | `ui/profile_panel.gd::_trophy_width()`（文字与图形之间的留白） |

> ⚠ **奖杯图标必须手绘**：emoji（U+1F3C6）在**正文字体**下是缺字框
>   （正文链里没有 emoji 家族，见 2.1 的说明）—— 与第 55 轮的骰子是同一个坑。

### 6.19 图鉴的"锁定"视觉与第 58 轮的解锁：`ui/almanac_panel.gd` + `core/almanac.gd`

> 规则见设计文档 **11.16.3**；本节只讲**颜色 / 尺寸 / 透明度**这些"想改 X 去哪"的表。

#### (a) 置灰的三层视觉（**顺序不能换**）

| 层 | 画什么 | 参数 | 唯一实现 |
|---|---|---|---|
| ① 底色 | 条目**类型色**照旧（植物=卡牌底色 / 僵尸红 / 场景青 / 增益金） | `icon["color"].darkened(0.18)` | `_draw_entry_card()` |
| ② 遮罩 | **半透明黑**盖住整张卡 | `Color(0.1, 0.1, 0.1, 0.45)` | 同上（最后画） |
| ③ 文字 | `ui.almanac.locked` 居中，**亮黄** | `COLOR_ACCENT`，字号 `_fs(6)` | 同上 |

> ⚠ 底色**不改成灰色** —— 业主要的是"这里有个没被解锁的东西"，
>   玩家应该看得出"这是一张僵尸卡 / 一张植物卡"，只是点不了、看不出细节。
>   **真正的灰只加在遮罩上。**

#### (b) 锁定标签页（整页都没解锁时）

| 段 | 参数 |
|---|---|
| 底色 | 常态色 `.darkened(0.45)`（选中态不压暗） |
| 文字 | `COLOR_TEXT_LIGHT.darkened(0.45)`（选中态仍是 `COLOR_INK`） |
| 黄线 | **不画**（那条线是"当前页"的标记，锁定页不可能是当前页） |
| 点击 | `_rebuild_hotspots()` 里 `enabled = false` → `_hit_test()` 跳过 |

#### (c) 不显示名字 / 不画预览（僵尸与场地）

| 想改什么 | 去哪 |
|---|---|
| 名字为空串的判据 | `core/almanac.gd::entry_display_name()`（**僵尸 / 场地**锁定时返回 `""`） |
| 不画形状的判据 | `core/almanac.gd::entry_preview_allowed()` |
| 占位形状本身的画法 | `_draw_shape()`（复用 `gameplay/placeholder_visual.gd` 的 `SHAPE_*` 记号） |

> ⚠ **植物锁定时名字照旧显示** —— 业主只对僵尸 / 场地提了"玩家不知道具体是什么"。
>   这个区别写在 `entry_display_name()` 里，改之前先回看设计文档 11.16.3 的表。

#### (d) 第 58 轮新增的两个图鉴增益条目

| 条目 | 文件 | 图标 | 位置 |
|---|---|---|---|
| **铲子** | `data/almanac/almanac_shovel.tres` | `rect`，`Color(0.72, 0.76, 0.82)`，24×20 | `display_order = 10` |
| **割草机** | `data/almanac/almanac_mower_perk.tres` | `rect`，`Color(0.78, 0.30, 0.26)`，28×28 | `display_order = 11` |

⚠ 割草机那条的 id 是 **`mower_perk`** 而不是 `lawn_mower` ——
后者已经是一条 `scene_mechanic`（介绍"草坪通道里那台小推车"这个**场地**），
而 `data/almanac/` 的 id **必须全局唯一**（`AlmanacRegistry` 遇到重复会整条忽略后加载的那份）。
"玩法开关"与"场地介绍"是两件事。

---

### 6.19 按键提示：`core/key_hints.gd`（第 59 轮新增）

按键提示要画在**五个地方**、分属**四个控件**，因此规则**全部**集中在
`core/key_hints.gd`（**唯一实现**）。

| 元素 | 值 | 落点 |
|---|---|---|
| 字体 | `Fonts.STYLE_BURBANK_BIG`（业主要求的"burbank样式"） | `KeyHints.draw_hint()` |
| 颜色 | **白字** + **黑色外描边** | `KeyHints.COLOR_TEXT` / `COLOR_OUTLINE` |
| 描边宽度 | `max(1, round(k))`（1 虚拟像素，与工程其它描边同口径） | `KeyHints.draw_hint()` |
| 层级 | 画在**按钮之上**（各控件在自己的 `_draw()` 末尾调它） | — |

| 位置 | 键位 | 提示画在哪 | 字号常量 |
|---|---|---|---|
| 常规植物卡（左列） | `1` `2` `3` … | 卡的**右边** | `SIZE_REGULAR_CARD` |
| 奇兵植物卡（右列） | `Q` `W` `E` `R` `T` … | 卡的**左边** | `SIZE_SPECIAL_CARD` |
| 叶绿素 | `F` | **左边** | `SIZE_PLANT_FOOD` |
| 慢动作 / 倍速 | `S` / `V` | **右下角** | `SIZE_SPEED`（**共用一个**） |
| 铲子 | `D` | **右下角** | `SIZE_SHOVEL` |

| 想改什么 | 去哪 |
|---|---|
| 某个提示的字号 | `core/key_hints.gd` 的五个 `SIZE_*` 常量（**各管各的**） |
| 某个提示的键位 | `KeyHints.REGULAR_KEYS` / `SPECIAL_KEYS` / `*_KEY` |
| 提示与按钮之间的间距 | 调 `draw_hint()` 的 `offset` 参数（**虚拟像素**） |
| 提示的开关 | `GameSettings.show_key_hints`（设置 -> 辅助功能 -> 「显示按键提示」） |

> ⚠ **右列贴屏幕边缘**，因此奇兵卡的提示只能画在**左边**（往屏幕里放）；
>   左列的常规卡提示画在**右边**（业主要求的"列表的右边"）。
> ⚠ **键位表不是连续的** —— 换算必须用 `KeyHints.special_key_code()`（显式查表），
>   **不能**写 "KEY_A + 下标"（会撞上 `D` 铲子 / `S` 慢动作 / `V` 倍速 / `F` 叶绿素）。

---

### 6.20 关卡内提示 / 关卡标题 / 波次进度条（第 60 轮新增，全部纯代码绘制）

三个新控件都在 `ui/` 下、都**不用 `class_name`**（preload 引用）、都只画在
`screen_ui_layer`（CanvasLayer）里、都 `MOUSE_FILTER_IGNORE`。
颜色 / 尺寸 / 时长全部集中在各自文件顶部的常量里（注释标了**可调**的
就是业主明说"由你暂定、我之后自己调"的那些）。

#### (a) 关卡内提示：`ui/level_tip.gd`

| 元素 | 值 | 常量 |
|---|---|---|
| 底条 | **纯黑 50% 不透明度**，宽 = 整个可见虚拟范围，贴底边缘之上 2 | `COLOR_BAR` / `BOTTOM_MARGIN` |
| 底条高度 | 文字块总高度 + 上 `PAD_TOP` + 下 `PAD_BOTTOM`（第 62 轮起两者**分离可调**，均 4.0；文字按 `PAD_TOP` 从顶边往下排，**不再垂直居中**） | `PAD_TOP` / `PAD_BOTTOM` |
| 文字颜色 | **`#f4e4b4`**（业主指定） | `COLOR_TEXT` |
| 外描边 | **纯黑**，宽 2 | `COLOR_OUTLINE` / `OUTLINE` |
| 字体 | `Fonts.STYLE_BURBANK_BIG` + `WEIGHT_BOLD`，字号 **7** | `FONT_SIZE` |
| 对齐 | **完全不透明、居中**；多行走 `core/text_draw.gd`（`\n` 手动 + 自动换行，最大宽 = 屏宽 − 2×16） | `SIDE_MARGIN` |
| 闪烁 | 缺省**不闪**；开时基础色 ↔ **纯白**匀速均匀**三角波**，周期 **150 厘秒** | `COLOR_FLICKER` / `FLICKER_CYCLE_CS` |
| 持续时间 | 缺省 **500 厘秒**（单条可覆盖；无淡出，到点整条收） | `DEFAULT_DURATION_CS` |
| 时间基准 | `_process`（**真实时间**：暂停 / 慢动作也照常消失） | — |

#### (b) 关卡标题：`ui/level_title.gd`

| 元素 | 值 | 常量 |
|---|---|---|
| 位置 | 屏幕**上方居中**，距上边缘 6（左上是阳光 HUD、右上是三按钮，都不抢） | `TOP_MARGIN` |
| 显示时机 | `visible = false` 起步；READY SET PLANT 播完（`reveal()`）才显示 | — |
| 关卡名 | **白字 + 黑外描边** | `COLOR_NAME` / `COLOR_OUTLINE` / `OUTLINE` |
| 难度 | **黑描边**，颜色 = `core/difficulty.gd` 的 `COLOR_EASY/NORMAL/HARD`（绿 / 黄 / 红） | — |
| 字体 | 同上（burbank big 粗体），字号 **8** | `FONT_SIZE` |
| 两段间距 | 5（规格示例 `第 1-1 关  (简单)` 里那两个空格的视觉等价物） | `NAME_DIFF_GAP` |

文案：冒险中文 `第 %s 关` / 英文 `Level %s`（`ui.level.name_format`）；
`tutorial` → `ui.level.tutorial_word`（`教程` / `Tutorial`）；
`custom_name = true` 的关卡整段覆盖成 `name_key` 的译文。

#### (c) 波次进度条：`ui/wave_progress_bar.gd`

| 元素 | 值 | 常量 |
|---|---|---|
| 位置 | 标题下方 3、水平居中；控件比条本身高 7 一截给"浮出"的旗 | `TITLE_GAP` / `FLAG_FLOAT_H` |
| 尺寸 | 140 × 6 | `BAR_WIDTH` / `BAR_HEIGHT` |
| 空 / 暗底色 | `(0.10, 0.12, 0.10, 0.75)` + 深色描边（12.6：图形一律加深色描边） | `COLOR_EMPTY` / `COLOR_BORDER` |
| 填充 | **亮绿** `(0.36, 0.80, 0.30)`，**从右往左**长；填充 = **当前波次 / 总波数**（第 62 轮起由 `wave_started` 驱动，`wave_cleared` 不再接） | `COLOR_FILL` |
| 普通波刻痕 | **33% 不透明白**竖线，画在自己格中心（规格"不明显"） | `COLOR_TICK` |
| **旗帜波刻痕** | **不透明淡黄** `(1.0, 0.92, 0.55)` 竖线，与红旗**同 x**（同格中心；旗没升起时杆压在它上面，旗升起后露出） | `COLOR_TICK_FLAG` |
| 旗帜波 | **`#d42a2a`** 红旗，**始终朝上朝右**（旗面始终挂在杆顶）；`wave_deployed`（僵尸真正生成）时 **100 厘秒**升旗，**杆+旗整组纯平移**：rise 0 = 整组底端贴条底（整组都在条内），rise 1 = 整组底端贴条顶上方 `FLAG_FLOAT_H - FLAG_POLE_H`（= 2 像素空隙，整组浮在条上方） | `COLOR_FLAG` / `FLAG_RISE_CS` / `FLAG_POLE_H` / `FLAG_FLOAT_H` |
| 升旗的时间基准 | **游戏时间**（`tick(cs)` 由 `Battle._tick_cs()` 驱动，100 厘秒 = 10 个物理步）—— 倍率 / 慢动作 / 暂停 / 通关界面全部自动生效 | — |
| 显示时机 | 第一波开始（`wave_started(1, …)`）后才现形 | — |

#### (d) 想改什么 → 去哪

| 我想…… | 动这个 |
|---|---|
| 底条的颜色 / 不透明度 / 离屏幕底的距离 | `ui/level_tip.gd` 的 `COLOR_BAR` / `BOTTOM_MARGIN` |
| 提示框的**上下内边距**分别调 | `ui/level_tip.gd` 的 `PAD_TOP` / `PAD_BOTTOM`（第 62 轮起分离；文字按 `PAD_TOP` 从顶边排，不居中） |
| 旗帜波那道刻痕的颜色 | `ui/wave_progress_bar.gd` 的 `COLOR_TICK_FLAG`（不透明淡黄；普通波那道 33% 白是 `COLOR_TICK`） |
| 提示文字的颜色 / 字号 / 描边宽度 | 同文件 `COLOR_TEXT` / `FONT_SIZE` / `OUTLINE` |
| 提示显示多久 / 闪多快 | 同文件 `DEFAULT_DURATION_CS` / `FLICKER_CYCLE_CS` |
| 标题离屏幕上边缘多远 / 两段之间多远 | `ui/level_title.gd` 的 `TOP_MARGIN` / `NAME_DIFF_GAP` |
| 波次条的长宽 / 颜色 / 旗子大小与升旗时长 | `ui/wave_progress_bar.gd` 顶部的 `BAR_*` / `COLOR_*` / `FLAG_*` |
| 某一关的关卡名整段换掉 | 那份 `.tres` 的 `custom_name = true` + `name_key`（译文进 `translations/strings.csv`） |

> ⚠ **关卡名与难度的两段拼接**按**墨迹半宽**各算自己半边中心
> （`ui/level_title.gd::_draw()`，与 `core/text_metrics.gd` 同一个口径）——
> 不要按整字宽居中，那样两段之间会出现一大块空白。
> ⚠ **波次条的填充节奏**是"**进一波长一格**"（`wave_started` 驱动，不是随时间推进）。
> ⚠ 第 60 轮它挂在 `wave_cleared` 上，而那个信号在正常游玩中**几乎不触发**
> （波次在半血时就推进了，"整波死光且队列出完"永远赶不在推进之前）——
> 于是进度条全程没有绿色，第 62 轮已改接 `wave_started`。想改成随时间推进
> 属于玩法表现变更，先问业主。

### 6.21 草坪与裸泥土地行的可视化：`ui/debug_paint.gd`（第 61 轮）

⚠ 这个文件虽名为"调试可视化"，实为当前草坪的**唯一视觉表现**
（美术资源未接入，路线图 G1 预留；接入美术时本节整体作废）。
它画庭院分区（房屋 / 小推车通道 / 草坪 / 迷雾）、黄框、基准画布蓝框与网格。

| 元素 | 草坪行（启用中） | **裸泥土地行**（被禁用） | 常量 |
|---|---|---|---|
| 底色 | 草皮绿 `#578c3d` | **泥土棕 `#80684b`**（业主指定） | `COLOR_LAWN` / `COLOR_DIRT` |
| 格线描边（宽 1） | 深绿 `#3d642e` | **泥土系 `#6a5a40`**（业主指定"与土地色更接近"） | `COLOR_LAWN_STROKE` / `COLOR_DIRT_STROKE` |

**哪一行是裸泥土地**不由本文件决定：判据只有一处 —— `LevelData.is_lawn_row()`
（`centered_lawn_rows` 之外的行；种植与出怪问的也是它）。
`Battle` 在 `add_child` 之前把 `level` 传进 `setup(grid, level)`；
`level == null` 或对象没有 `is_lawn_row` 时**全部行按草坪画**（向后兼容）。

> ⚠ **1 像素行边界的取舍**：每行画**自己的上边沿**，因此行 r 与行 r+1 之间的
> 交界线取**下一行**的描边色（泥土-泥土边界 = 泥土描边、草坪-泥土边界 = 草坪描边）。
> 全部行都是草坪的关卡（1-1 等）逐像素不变（分段首尾相接，有像素断言）。

### 6.22 第 62 轮的三处 UI 微调：进度条色位与旗的几何 / 提示框边距分离 / 选关场景记忆

（细节以 `ui/wave_progress_bar.gd` / `ui/level_tip.gd` / `ui/level_select_panel.gd`
的文件头注释为准；这里只记"改哪里、为什么、别改错什么"。）

#### (a) 波次进度条：两个色位 + 旗的几何 + 时间基准（`ui/wave_progress_bar.gd`）

| 元素 | 第 60 轮 | **第 62 轮（现在）** | 常量 |
|---|---|---|---|
| 填充驱动 | `wave_cleared`（**几乎不触发**，条全程无绿） | **`wave_started`**（进一波长一格；最后一波开始时长满） | — |
| 旗帜朝向 | 杆底不动、旗面先升（有分离感） | **始终朝上朝右**，旗面始终挂在杆顶 | — |
| 升旗轨迹 | 旗面相对杆移位 | **杆+旗整组纯平移**；rise 1 时整组底端 = 条顶 − 2 像素（整组浮在条上方） | `FLAG_FLOAT_H` / `FLAG_POLE_H` |
| 旗帜波刻痕 | 无（只有与普通波同款的 33% 白） | **不透明淡黄**，与红旗同 x（远处也分得清） | `COLOR_TICK_FLAG` |
| 升旗时间基准 | `_process(delta)`（真实时间；10 倍速下要 10 个游戏秒才走完） | **游戏时间**（`tick(cs)` ← `Battle._tick_cs()`；100 厘秒 = 10 物理步） | `FLAG_RISE_CS` |

> ⚠ **旗杆顶端的几何细节**（写像素断言时会踩）：rise = 0 时杆顶端正落在
> **条顶边框行**（控件顶 + `FLAG_FLOAT_H` = +8）。所以"条上方没有红旗"这类断言，
> 采样区域必须从**边框行之上一行**起算，否则杆顶 1 行（杆 1px + 旗面 4px）会被误算。
> 第 62 轮截图断言因此挂过一次，复跑通过（见设计文档 16.66 ⑦）。

#### (b) 提示框上下内边距分离（`ui/level_tip.gd`）

第 60 轮 `PAD_Y = 3` 上下共用；业主实测后要求"上下内边距分离可调"。
现在 `PAD_TOP` / `PAD_BOTTOM` 各自独立（均 **4.0**），box 高度 = 文字块 + 两者之和；
文字按 `PAD_TOP` 从顶边往下排 —— **不做居中对称**（业主按"顶距"排的）。
`BOTTOM_MARGIN`（贴屏幕底的距离，6.0）与两者是**三件事**，别混。

#### (c) 选关界面记忆上次退出的场景（`ui/level_select_panel.gd` + `core/player_profile.gd`）

业主要求："选关界面应记忆玩家上一次退出该界面时的场景并回到该场景，
而非总是回到'教程'这个大场景。"
档案新增字段 `last_level_select_scene`（空串 = 没存过，`PlayerProfile` 的
存取方法 `last_level_select_scene_id()` / `set_last_level_select_scene()`）。

- **打开时**（`open()` → `_remembered_scene_index()`）：档案记的场景 id 在
  **当前这张表的 `scene_ids_in_order()` 里还找得到**就用它；否则（没记过 /
  场景被内容更新删了 / 档案为空）回落 `_default_scene_index()`。
  ⚠ 不校验"这个场景的关卡是否都通关了"—— 业主要的是"回到上次退出的场景"，
  满屏已通关徽章是玩家自己的选择。
- **退出时**（`close_panel()` → `_remember_scene()`）：把当前场景写进档案并
  **立即落盘**（`ProfileManager.save_active()`，走"当前活动档案"唯一通路）——
  因为"回主菜单"那条退出路径自己不会再存档。
- 这个字段**不涉关卡数据**：`ADDING_CONTENT.md` 的作者不用管它，
  场景表（`scene_ids_in_order()`）增删场景时，旧档案里失效的 id 会自动回落缺省。

### 6.23 第 64 轮：拖曳操作 / 「允许拖曳操作」设置 / 指针预览

（细节以 `gameplay/battle/drag_controller.gd` / `ui/hand_preview.gd` /
`gameplay/battle/battle.gd` 第 64 轮专区的文件头注释为准；
这里只记"改哪里、为什么、别改错什么"。）

#### (a) 拖曳状态机：**它不碰"手"**（`gameplay/battle/drag_controller.gd`）

| 文件 | 角色 | 写不写 `hand.gd` 的状态 |
|---|---|---|
| `gameplay/battle/hand.gd` | "手上拿着什么"的**唯一真相**（第 34 轮） | —— **本轮一字未改** |
| `gameplay/battle/drag_controller.gd` | "是不是在拖 / 拖的是哪个来源" | **不写** |
| `ui/hand_preview.gd` | "把手上那东西画在指针上" | **不写**（只订阅 `changed`） |

业主要求那份"拿起到手上"的逻辑 *"不要和这个逻辑产生冲突也不要删掉/拆毁"*。
做法是**架构上隔离**而不是小心绕开：`drag_controller.gd` 只是一台"记路"的机器
（从哪个来源按下、指针在哪、位移超没超阈值），真正的拿起/放下永远走 `hand.gd`
的公开方法。**新增任何"手势类"功能时都照这个路子走** —— 别在手的状态机上加字段。

#### (b) 移动阈值：两种手势必须分成互不重叠的两条路

`THRESHOLD_DESIGN_PX := 6.0`（**设计像素**，实际 = `6.0 * ScreenUiLayer.scale_of()`）。

| 手势 | 判定 | 走哪条路 |
|---|---|---|
| 点一下 | 位移 <= 阈值 | **点选** —— `Control._gui_input()` 原样，**逐像素不变** |
| 按住拖到别处再松开 | 位移 > 阈值 | **拖曳** —— `drag_controller` + `Battle` 的落点分派 |

⚠ **为什么必须有阈值**：卡槽是 `Control`，它自己的 `_gui_input()` 在**左键按下**
那一刻就会"点中卡牌"。如果拖曳也监听同一次按下，两者会在同一次按下里同时动手，
"再点一次同一张卡 = 取消选中"（第 19 轮）这条规则会被打乱。
有了阈值，"按下"这一刻**不需要抢占**卡槽的事件（阈值未到时根本不管）。

#### (c) 按下即"拿起"、松手才分派 + "推迟 toggle"

- `_drag_begin()` 命中来源后**若手上还没拿着它**，立刻走**与点击完全同一个入口**：
  `SeedPack.press_card(index)` / `Hand.toggle_shovel()` / `Hand.toggle_plant_food()`。
  于是可用性校验、"再选一次 = 取消"、不可用提示**全都与点选一致** ——
  因为走的就是同一条代码路径。**别另写一套校验。**
- **推迟 toggle**：手上**已经**拿着该来源时，按下它**不动它**（否则"点选拿起后再按住拖"
  会先把它取消），toggle **推迟到松手**（`deferred_toggle` 标志位）。

#### (d) 失败一律放回 —— 拖曳与点选唯一的行为差异

拖曳落点分派后**无条件 `_clear_hand()`**（业主裁定："无论是否提示，让玩家的手把
这个东西放回去"）。点选路径仍保留第 23 轮"种植物失败时卡牌保持选中"，**别动**。

| 拖到哪里 | 提示 | 手上的东西 |
|---|---|---|
| 合法格子且成功 | 无 | 放回 |
| 不合法目标 | **与点选完全相同的提示**（复用，别另写） | 放回 |
| 草坪外 / 屏幕外 | **不提示**（与"点草坪外"一致） | 放回 |

落点分派前还有一道 `_drag_source_already_held()` 校验：按下时若因冷却 / 阳光不足
**并没有真拿起来**（只提示了原因），落点分派静默返回 —— 否则会出现"没选中任何植物卡"
这种与玩家操作无关的提示。**该提示在按下那一下已经给过了。**

#### (e) 输入链的位置：拖曳必须排在 `_handle_ui_input()` 之前

```
Battle._input(event)
  ├─ _track_pointer(event)          ← 最前面：任何 early return 之前先推指针状态
  ├─ _handle_drag_input(event)      ← 命中就 return
  ├─ _handle_ui_input(event)        ← 模态 / 倍率 / 右上角按钮 / 铲子 / 叶绿素 HUD
  └─ …（键位 / 局前流程 / 右键取消 / 左键点草坪）
```

两条硬约束：① `_input()` 在 GUI 派发**之前**跑，而 `Control._gui_input()` 在其后 ——
所以拖曳**必须自己命中判定**（`SeedPack.card_index_at_screen()` /
`ShovelButton.button_rect()` / `PlantFoodHud.row_rect()`），不能指望卡槽帮它；
② 拖曳排在 `_handle_ui_input()` **之前**（模态必须优先吃掉事件），因此
**模态判断要自己补一遍**：

```gdscript
func _drag_input_allowed() -> bool:
    if not GameSettings.allow_drag_operations: return false
    if prebattle_active(): return false
    if game_flow_ui != null and game_flow_ui.is_blocking(): return false
    return true
```

⚠ **右键 / 中键会把拖曳状态留在半空** —— `_drag_continue()` 遇非左键要
`drag_controller.reset()` **并放行**该事件（放行才能让右键照常"取消选中"）。

#### (f) 设置项「允许拖曳操作」：下拉框，不是开关

业主要的是**下拉菜单框**，所以用 `OptionButton`（`_add_choice_row()` +
`GROUP_CHOICE_ACCESS` 做同页等宽），**不是** `_add_toggle_row()`。
`core/game_settings.gd` 侧：`DEFAULTS` / `GROUPS[GROUP_ACCESS]` / `static var` /
`_apply_field_default()` / `to_device_dict()` / `from_dict()` **五处都要接线**，
缺一处设置就不落盘。缺省值**开**。

#### (g) 指针预览：两条件同时成立才画

`ui/hand_preview.gd`：`MOUSE_FILTER_IGNORE`（**绝不吃掉点击**）、`z_index = 40`、
建在 `game_flow_ui` **之前**（CanvasLayer 后建的兄弟画在上层 → 盖在 HUD 之上、模态之下）。
显示条件 = **手上有东西**（只读 `Hand`）**且** **玩家有鼠标或手指正接触屏幕**。

- 电脑上有鼠标 → 后者恒成立 → "点选拿起，鼠标上出现预览"；
- 手机上没有鼠标 → 后者只在 `InputEventScreenTouch` 按下期间成立 → 松手即消失。

⚠ 指针状态由 `Battle._input()` **最前面**的 `_track_pointer(event)` 统一推一次
（鼠标移动 / 按键 → `present = true`；`InputEventScreenTouch` 松开 → `false`），
**拖曳路径里不要重复推**（否则会把"手指松开"覆盖回 true）。

### 6.24 「快捷键」三态：显示与生效是**两个独立维度**（第 64 轮）

（细节以 `core/key_hints.gd` / `core/game_settings.gd` /
`gameplay/battle/battle.gd::_shortcuts_enabled()` 的文件头注释为准。）

#### (a) 三态与两个维度

| `key_hints_mode` | 含义 | 屏幕提示 | 快捷键生效 |
|---|---|---|---|
| `0` | **显示且启用**（缺省） | 画 | 有效 |
| `1` | 隐藏但启用 | 不画 | **有效** |
| `2` | 隐藏且禁用 | 不画 | **无效** |

- **显示维度** = `core/key_hints.gd::visible()` —— 管"屏幕上那行提示要不要画"。
- **生效维度** = `core/key_hints.gd::shortcuts_enabled()` —— 管"按这些键还有没有用"。

⚠ **两个维度必须分开**：业主要的是"隐藏**与**禁用"两件事分开可控，
"隐藏但启用"这一档（提示不画、键照常用）就是靠这个分离才存在的。

#### (b) 生效维度拦下哪六个响应点

`gameplay/battle/battle.gd::_shortcuts_enabled()` 是**唯一读取点**，
它拦下**六处**：

| 键 | 作用 | 位置 |
|---|---|---|
| `1`~`9` / 小键盘 `1`~`9` | 选常规植物卡 | `battle.gd` 数字键段 |
| `Q W E R T …` | 选奇兵植物卡 | `battle.gd` 字母键段 |
| `D` | 铲子 | `battle.gd` `_handle_ui_input()` |
| `F` | 叶绿素 | 同上 |
| `S` | 慢动作 | 同上 |
| `V` | 倍速 | 同上 |

⚠ **`ESC` / 空格（暂停）不受它管** —— 那是"暂停"，不是快捷键；
而且没有键盘的玩家会彻底没法暂停。

#### (c) ⚠ **加新成员一律写显式类型**（第 64 轮真踩过）

本工程大量成员写成**无类型**的 `var x = null`（= `Variant`）。于是：

```gdscript
var drag_controller = null          # Variant
var result := drag_controller.release(pos)
# → 解析期报错：Cannot infer the type of "result" variable
```

**修法**：新成员一律写**显式类型**，类型用文件顶部的 `preload` 常量：

```gdscript
const DragController = preload("res://gameplay/battle/drag_controller.gd")
var drag_controller: DragController = null    # ← 这样推断才有类型
```

既有成员那处按**本文件既有的口径**写显式类型
（`var cell: Vector2i = grid_manager.grid.world_to_cell(...)`，
与 `_mid_cell` / 点草坪那两处一模一样）。

⚠ **同类问题常常不止一处** —— 修完第一处，第二处会接着报。
加新成员时顺手扫一遍"对无类型成员调方法再 `:=`"的地方。

#### (d) ⚠ `has_xxx()` 的语义要**先读实现再写调用**

`Hand.has_selection()` 的语义是"**手上有东西**"（`kind != KIND_NONE`），
**不是**"手是空的"。写 `not _hand.has_selection()` 会把语义整个翻过来
（`ui/hand_preview.gd` 第 64 轮踩过：预览恰好在手空时才画）。

### 6.25 第 64 轮第二批：三条容易重复踩的坑

（细节以 `core/key_hints.gd` / `gameplay/battle/battle.gd` /
`ui/settings_panel.gd` / `ui/hand_preview.gd` 的文件头注释为准。）

#### (a) ⚠ "每帧现读"≠"画面会更新" —— 改了设置要**点名重画**

判据写成"每次 `_draw()` 现读"确实天然实时，但 **`CanvasItem` 不重画，
画面就不会更新**。第 64 轮业主实测"隐藏快捷键提示不生效"，根因就在这里：
设置改完 → `_emit(field)` → `Battle._on_settings_changed()`，
而那里**没有**这个字段的分支 → 谁都没被通知 → 提示原封不动留在屏幕上。

- **落点**：`Battle._refresh_key_hints()` — **点名**重画
  `seed_pack` / `special_pack` / `shovel_button` / `plant_food_hud` / `speed_controls`。
- ⚠ **为什么不广播**：`ScreenUiLayer` 的递归广播（`set_gui_scale()` 那一套）
  只对实现了对应回调的节点生效，而按键提示是画在**各控件自己的 `_draw()`
  末尾**的（第 59 轮刻意这么做的）。
- **通则**：加任何"开关影响某个控件的 `_draw()`"的设置时，
  `_on_settings_changed()` 里**必须**有一条"重画它"的分支。

#### (b) ⚠ `custom_minimum_size` 只是**下限**，不是"定死"

控件实际宽度 = `max(custom_minimum_size, 引擎自己算的最小尺寸)`，
而引擎那个值是按**当前选中项**的文本算的。实测英文视频页：
`custom_minimum_size` **五个全是 122**，实际 `size.x` 却是
**122 / 122 / 122 / 126 / 132** —— 参差不齐。

**为什么"文字宽 + 固定余量"补不上**：引擎的最小尺寸里还含**箭头图标**与
**主题 StyleBox 的左右内边距**，那一部分**不是常数**（英文语言项差 10 像素）。

**两条正确做法**：

1. **实测**：`ui/settings_panel.gd::_option_engine_width()` ——
   记下下限与选中项 → 下限清零 → 逐项 `select()` 各量一次
   `get_combined_minimum_size()` → 取最大 → 原样还原。
   ⚠ `OptionButton.select()` **不发** `item_selected`，所以不会误触发落盘。
2. ⚠ **必须在 `_layout()` 里再算一次**：`_build_rows()` 末尾算第一遍时，
   行刚 `add_child` 上去、**主题字体还没在控件上解析完**，量出来偏小。
   `_layout()` 是布局的**收口**，此时字体已就绪。

#### (c) ⚠ 闸门要放在"**唯一入口**"，并确认它**真的盖住了全部调用点**

第 42 轮在 `_handle_ui_input()` 里加的 `if prebattle_active(): return false`
闸门**写在铲子之前**，于是**漏掉了它后面那行叶绿素 HUD** ——
业主实测"选卡界面里叶绿素图标还能点"。闸门"看起来在那儿"，实际只盖了一半。

- **加闸门时**：先搜一遍"这东西能被哪几条路用到"，确认闸门在**每一条**上。
- 第 64 轮的做法：`toggle_plant_food()` 加**唯一闸门**
  （点 HUD / 按 `F` / 拖 HUD / `_drag_toggle_source()` 四条路全汇到这里，
  一行封全），`_handle_ui_input()` 那道只是第二道、只为不让点击被白白吃掉。

#### (d) 预览要画"**那件东西本身**"，就复用**那件东西的节点**

业主要预览画"植物的图形"而不是"卡牌的图形"。做法**不是重画一遍**，而是让
`ui/hand_preview.gd` 持有一个**真的** `gameplay/placeholder_visual.gd` 子节点
（`_ready()` 里**预建**，平时 `visible = false`），每帧 `configure()` + 摆位。

- 好处：预览与场上那株**永远一致**，将来美术接入（G1）时**自动跟着换**，
  不需要第二处修改 —— 这正是本工程"同一件事只画一次"的惯例。

### 6.26 第 69 轮：图鉴的费用徽章 / 条目标题 / 属性条目 / 提示条

**(a) 费用徽章上的那个数字**（图鉴**列表页**的卡片左上角）

| 想改什么 | 常量 / 出处 | 现在的值 |
|---|---|---|
| 徽章**位置** | `ui/almanac_panel.gd::_draw_card_badge()` | 卡片**左上角**（第 69 轮从右上角挪过来） |
| 徽章**圆色** | **引用选卡界面那一支**：`SeedPack.SUN_COLOR`（黄）/ `SeedPack.PLANT_FOOD_COST_COLOR`（紫） | `#f5d21a` / `#8b2fd6` |
| 数字**颜色** | `SeedPack.COST_COLOR_OK`（阳光 = **黑**）/ `SeedPack.COST_COLOR_PLANT_FOOD`（叶绿素 = **白**） | 黑 / 白 |
| 数字**字号** | `BADGE_DIGIT_FONT_SIZE` | 7（= 选卡界面 `SeedPack.COST_FONT_SIZE`） |
| 数字**微调** | `BADGE_DIGIT_NUDGE` | `(0, 0)`（量出来的：半像素就是像素栅格的极限） |

> ⚠ **颜色一律引用 `ui/seed_pack.gd`**，不要在图鉴里第三处写死 ——
>   业主原话：*"颜色依然用常量去控制，而不是写死在代码里"*。

**(b) 条目标题**（详情页左栏顶部那行植物 / 僵尸 / 场景 / 增益名）

* 字体 = `Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)`，
  字号 `_fs(8)`（第 69 轮从 `STYLE_DEFAULT` 改成 burbank_big）；
* 描边 `COLOR_TEXT_SHADOW`、字色 `COLOR_TEXT_LIGHT`。

**(c) 属性条目与机制详解**（第 69 轮新需求 3）

| 想改什么 | 出处 | 说明 |
|---|---|---|
| 「简介」页**属性条目**的排版 | `ui/almanac_panel.gd::_draw_attribute_list()` | 标题用 `font_bold`（`STYLE_DEFAULT` 粗体）、内容用 `font_body`，字号 `_fs(7)`，内容色 `COLOR_INK_DIM` |
| 「详细」页**机制详解**的排版 | `ui/almanac_panel.gd::_draw_mechanics()` | 字号 `_fs(6)`、色 `COLOR_INK_DIM`；上面一条 `COLOR_BORDER_SOFT` 分隔线 |
| **属性条目显示什么** | `core/almanac.gd::attribute_entries()` / `attribute_value()` | **取值与缺省都在模型层**，界面只画 |
| **机制详解的文本** | `translations/strings.csv` 的 `ui.almanac.mech.*` | 纯文本，不在代码里 |

**(d) 图鉴自己的提示条**（第 69 轮：点锁定的东西时给一句话）

| 想改什么 | 出处 | 现在的值 |
|---|---|---|
| 提示**时长** | `HINT_HOLD_CS` / `HINT_FADE_CS` | 250 厘秒定住 + 50 厘秒淡出（与主菜单 `core/fading_message.gd` 同一套） |
| 提示**颜色** | `ui/almanac_panel.gd::_draw_hint()` | 字 `COLOR_TEXT_LIGHT` + 投影 `COLOR_TEXT_SHADOW`，字号 `_fs(8)` |
| 提示**位置** | 同上 | 屏幕**底部**（别挡住正在看的内容） |

> ⚠ 图鉴**没有**用 `core/fading_message.gd` —— 那个对象是 `Resource`，
>   自己不带绘制；图鉴这里是自己画，但**时长口径与它一致**。

**(e) 滚轮方案**（第 69 轮：业主选了 B）

| 想改什么 | 常量 | 现在的值 |
|---|---|---|
| 滚轮 = 翻页签 / 滚正文 | `WHEEL_MODE`（`WHEEL_MODE_TAB` = B / `WHEEL_MODE_TEXT` = A） | **B**（滚轮翻页签，Ctrl+滚轮滚正文） |
| 「第 N / M 个」的**分母口径** | `COUNTER_SCOPE`（`COUNTER_SCOPE_SUBCLASS` / `COUNTER_SCOPE_CATEGORY`） | **当前小类**的条数 |
