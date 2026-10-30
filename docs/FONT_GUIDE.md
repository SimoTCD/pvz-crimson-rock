# 字体管理指南（怎么增加 / 替换 / 裁剪字体）

> **面向谁**：想改游戏字体的开发者（业主 / 贡献者 / AI）。
> 这份文件回答一个问题：**"我想换个字体、给某个样式加个字重、或者让生僻字显示得更好看，
> 要动哪些文件、按什么顺序做？"**
>
> **前置**：本工程从第 67 轮起**字体是内置的**（`res://fonts/`），
> 不再从用户系统里找字体 —— 所以换字体是**改仓库里的文件**，不是改配置。
> 第 68 轮起正文中文是**鸿蒙黑体**（HarmonyOS Sans SC），并且多了一个
> **「系统字体兜底」**机制（生僻字落到玩家自己的系统字体上，不显示豆腐块）。

---

## 0. 三十秒版本

换 / 加一个字体的完整流程：

1. **改清单**：编辑 `tools/subset_fonts.py` 的 `FONTS` 表（源文件 → 输出名 → 字符集）。
2. **跑脚本**：`python tools/subset_fonts.py`
   （产出 `res://fonts/*.ttf`，并顺手修 `.import` 参数）。
3. **改槽位表**：编辑 `core/fonts.gd` 的 `SLOTS`（哪个样式用哪个文件）。
4. **导入资源**：`Godot_v4.7-stable_win64_console.exe --headless --path . --import`
5. **跑自检**：`Godot_v4.7-stable_win64_console.exe --headless --path . -- --verify`
   （它会检查"槽位表引用的文件都在"和"`.tres` 与槽位表一致"）。
6. **看效果**：把改过的样式用到某处，跑一次游戏看。

⚠ **顺序不能乱**：`subset_fonts.py` 生成的 `.ttf` 需要 Godot 导入成资源，
`.tres` 又引用这些资源 —— 所以**第一次加新字体时要跑两遍**（见第 5 节的说明）。

---

## 1. 字体是怎么被用起来的

### 1.1 一句话架构

```
字体样式（default / cafeteria / burbank_big / terror / emoji）
   └─ 槽位链（core/fonts.gd 的 SLOTS）：一串"字体文件槽位"，按优先级排列
        ├─ 可变字体槽   {"file": "…-VF.ttf", "variable": true}    一个文件顶所有字重
        ├─ 静态字体槽   {"files": {"regular": "…", "bold": "…"}}   每个字重一个文件
        └─ 系统兜底槽   {"system_fallback": true}                 读玩家设备的字体
```

Godot 的**逐字回退**：某个字在链上第 1 个字体里没有 → 去第 2 个找 → …… → 链尾。

所以"西文一个字体 + 中文一个字体 + 生僻字走系统"这种组合，
**天然由链实现**，不需要写任何"如果缺字就换字体"的代码。

### 1.2 三种槽位

| 槽位 | 长什么样 | 字重怎么来 | 什么时候用 |
|---|---|---|---|
| **可变字体** | `{"file": "res://fonts/X-VF.ttf", "variable": true}` | `FontVariation.variation_opentype` 调 `wght` 轴，**一个文件顶所有字重** | 源字体本身带 `fvar` 表（如 Roboto Slab 合成版、Noto Color Emoji） |
| **静态字体** | `{"files": {"regular": "…", "bold": "…"}}` | 按目标字重**就近取**一个文件 | 源字体是分字重的静态家族（如鸿蒙黑体、仓耳与墨） |
| **系统兜底** | `{"system_fallback": true}` | `SystemFont.font_weight` | 链尾兜底（见 3.2） |

### 1.3 字重档位名

静态槽位用这五个档位名（`core/fonts.gd` 的 `_STATIC_WEIGHT_VALUES`）：

| 档位名 | 代表字重 |
|---|---|
| `light` | 300 |
| `regular` | 400 |
| `medium` | 500 |
| `bold` | 700 |
| `black` | 900 |

**缺哪档会自动就近取**（`_pick_static_file()`）：
只有 `regular` + `bold` 的家族请求 500 字重时，会拿 **bold**（更接近）而不是 regular。
距离相同时取**较粗**的那档。

---

## 2. 源字体从哪来

### 2.1 查找顺序

`tools/subset_fonts.py` 按这个顺序找源字体（找到就用）：

1. `tools/font_sources/` —— **业主手动放**的（本机没装的字体）。
2. `%LOCALAPPDATA%\Microsoft\Windows\Fonts` —— **业主的用户字体目录**
   （按用户安装的字体在这里，例如**鸿蒙黑体**）。
3. `C:\Windows\Fonts` —— 系统字体目录（例如 Roboto Slab、Burbank Big、仓耳与墨）。

### 2.2 本工程现在用到的源字体

| 输出文件名 | 源文件 | 在本机的哪个目录 |
|---|---|---|
| `RobotoSlab-VF.ttf` | **由 9 个静态实例合成**（见 4.1） | `C:\Windows\Fonts` |
| `HarmonyOSSansSC-{Regular,Bold,Medium}.ttf` | `HarmonyOS_Sans_SC_*.ttf` | **用户字体目录** |
| `Cafeteria-{Regular,Bold}.ttf` | `Cafeteria-*.ttf` | `C:\Windows\Fonts` |
| `BurbankBigRegular-{Light,Bold,Black}.ttf` | `Burbank Big Regular *.ttf` | `C:\Windows\Fonts` |
| `HouseofTerror-Regular.ttf` | `HouseofTerror-Regular.ttf` | `C:\Windows\Fonts` |
| `TsangerYuMo-W04.ttf` | `仓耳与墨W04.ttf` | `C:\Windows\Fonts` |
| `JingNanBoBoHei-Bold.ttf` | `荆南波波黑-Bold.ttf` | `C:\Windows\Fonts` |
| `NotoColorEmoji.ttf` | `NotoColorEmoji.ttf` | `tools/font_sources/`（手动放） |

### 2.3 源字体**不进 git**

`tools/font_sources/` 里的原始字体（动辄 20 MB）被 `.gitignore` 排除，
该目录还放了一个 `.gdignore`（让 Godot 不要把它当资源导入）。

**入库的只有裁剪产物**（`res://fonts/`，合计约 6.3 MB）。

---

## 3. 三种常见改动怎么做

### 3.1 换掉某个样式的字体

例：把正文的中文字体从鸿蒙黑体换成别的。

1. 在 `tools/subset_fonts.py` 的 `FONTS` 里改（或加）源字体条目：

   ```python
   dict(
       key="MyFontSC-Regular",
       out="MyFontSC-Regular.ttf",
       src="MyFont_SC_Regular.ttf",      # 源文件名（放在 font_sources/ 或本机字体目录）
       charset="cjk",                    # 见 4.2 的字符集说明
       licenses="授权备注（会写进 fonts/README.md）",
   ),
   ```

2. 跑 `python tools/subset_fonts.py`。
3. 在 `core/fonts.gd` 的 `SLOTS` 里把对应槽位的路径改成新文件：

   ```gdscript
   {"files": {
       "regular": "res://fonts/MyFontSC-Regular.ttf",
       "bold": "res://fonts/MyFontSC-Bold.ttf",
   }},
   ```

4. `--import` → `--verify`。

⚠ **别忘了 `theme/default_font.tres`**：它是 default 样式的**静态副本**
（编辑器与启动第一帧用）。`--verify` 会抓出不一致 —— 照着它报出来的
`theme = …` / `fonts = …` 两行对齐即可。

### 3.2 让某个样式也走"系统字体兜底"

在那个样式的槽位链**末尾**加：

```gdscript
{"system_fallback": true},
```

**为什么不用 `allow_system_fallback = true`**（那个更省事）：
`FontFile.allow_system_fallback` 是**整个字体**级别的开关 —— 一旦打开，
**任何**缺字都会偷偷落到系统字体，包括那些"本来就该由内置字体负责"的字。
内置字体就只对"它恰好有的字"有效了，外观一致性守不住。

**显式的兜底槽**只在内置字体链**全部落空**时才生效，语义精确得多。

⚠ **emoji 样式不要加兜底槽**：emoji 是彩色字体，正文缺字掉进去会变成彩色方块。

### 3.3 给静态字体加一个字重

例：给鸿蒙黑体加 `Light`（300）：

1. `tools/subset_fonts.py` 的 `FONTS` 加一条 `HarmonyOSSansSC-Light`。
2. 跑脚本。
3. `core/fonts.gd` 的 `SLOTS` 里，在对应的 `"files"` 字典加一行：

   ```gdscript
   {"files": {
       "light": "res://fonts/HarmonyOSSansSC-Light.ttf",
       "regular": "res://fonts/HarmonyOSSansSC-Regular.ttf",
       "bold": "res://fonts/HarmonyOSSansSC-Bold.ttf",
   }},
   ```

   ⚠ **档位名必须用第 1.3 节那五个**（`light` / `regular` / `medium` / `bold` / `black`），
   否则"就近取"会算错距离。

---

## 4. 裁剪：字符集与可变字体

### 4.1 可变字体是怎么来的

**可变字体 = 一个文件带 `wght` 轴**，任意字重都由它提供（`FontVariation` 按需调轴）。

两种来源：

| 情况 | 怎么办 |
|---|---|
| 源字体**本来就是**可变字体 | 直接用，脚本会保留 `fvar`/`gvar` 表 |
| 源字体是**分字重的静态家族** | 用 `fontTools.varLib` **合成**（见下） |

**合成的条件**：各字重实例的**轮廓必须逐点兼容**（varLib 靠插值算中间字重）。
脚本会先检查（`_outline_profile()`），不兼容就**直接报错**，不会生成坏文件。

⚠ **鸿蒙黑体各字重不兼容**（差异集中在越南语组合附加符号等罕见字形），
所以它**不能合成**，只能按静态字重分文件 —— 这也是业主要求
「至少引入 regular 和 bold」的原因。

**合成的写法**（在 `tools/subset_fonts.py` 的 `VARIABLE_SOURCES` 里）：

```python
VARIABLE_SOURCES = {
    "RobotoSlab-VF": [
        (100, "RobotoSlab-Thin.ttf"),
        (200, "RobotoSlab-ExtraLight.ttf"),
        # …每一档都要列
        (900, "RobotoSlab-Black.ttf"),
    ],
}
```

### 4.2 字符集（`CHARSETS`）

| 名字 | 内容 | 用在哪 | 体积参考（鸿蒙黑体 Regular） |
|---|---|---|---|
| `latin` | ASCII + Latin-1 + 工程符号 | 纯西文的显示字体 | 54 KB |
| `game` | **仅工程自己用到的字**（扫源码算出来） | 只显示固定文案的显示字体 | 318 KB |
| `cjk` | 工程用字 **+ GB2312 全集**（6763 汉字） | **正文**（玩家可自取档案名） | 1687 KB |
| `emoji` | 一小批图符（骰子等） | emoji 样式 | 156 KB |

⚠ **`cjk` 为什么带 GB2312 全集**：玩家可以自取档案名，
打出来的常用字必须由**内置字体**画（外观才一致）。
GB2312 之外的生僻字由**系统字体兜底**处理（见 3.2），不会显示豆腐块。

字符集是**扫源码自动算出来的**（`_collect_fixed_text_charset()`）：
`translations/strings.csv` 的译文 + 各 `.gd` 里的字符串字面量（去掉注释）。
**加了新文案不用手动维护字符集** —— 重跑脚本就会带上。

### 4.3 授权

每个字体条目的 `licenses` 字段会写进 `fonts/README.md` 的表格。

⚠ **打包进游戏分发属于「再分发」**，与「本机安装使用」不是一回事。
商业字体（仓耳与墨、方正系、EA 的 Burbank 系列）通常明确限制再分发。
本项目是**非商业个人作品**，但若要公开发布，请先逐个确认授权条款。

---

## 5. `.import` 文件的两个参数（**别手工改**）

Godot 导入 `.ttf` 时会生成 `fonts/*.ttf.import`，里面有两个参数**必须**是：

```ini
allow_system_fallback=false   # 不偷偷用系统字体
hinting=1                      # Light（像素风小字号下 Full 会糊）
```

`tools/subset_fonts.py` 的 `_patch_import_params()` 会自动改它们。

⚠ **为什么 `allow_system_fallback` 必须是 `false`**：
它是**整个字体**级别的开关。开着的话，任何缺字都会偷偷落到系统字体 ——
那等于把"家族链回滚"的老毛病换了个地方发生，
内置字体就只对"它恰好有的字"有效了。

⚠ **改了 `.import` 要重跑 `--import`**，否则引擎还在用旧的缓存。

### 5.1 第一次加新字体的顺序（会跑两遍）

新字体第一次进工程时，`.ttf` 还没有 `.import`，所以：

```powershell
# ① 跑脚本生成 .ttf（此时还没有 .import，脚本改不了参数 —— 不报错，跳过即可）
python tools/subset_fonts.py

# ② Godot 导入，生成 .import
Godot_v4.7-stable_win64_console.exe --headless --path . --import

# ③ 再跑一次脚本 —— 这次能改 .import 的参数了
python tools/subset_fonts.py

# ④ 再导入一次，让 Godot 用上新参数
Godot_v4.7-stable_win64_console.exe --headless --path . --import
```

之后（字体已存在）就只需要 ②→③→④，或者直接改 `.import` 后跑 ④。

---

## 6. 五个必须记住的坑

### 6.1 `variation_opentype` 的键**必须是整数**

```gdscript
# ❌ 错：字重纹丝不动，而且**不报任何错**
variation.variation_opentype = {"wght": 700}

# ✅ 对：标签是 32 位整数（"wght" 四个 ASCII 码拼成的数值）
const WGHT_AXIS_TAG := 2003265652
variation.variation_opentype = {WGHT_AXIS_TAG: 700}
```

字符串键会**静默失效** —— 找不到对应的轴，于是安静地按默认字重渲染。

**怎么验**：别看宽度，看**墨色像素**（CJK 是全角等宽的，换字重宽度不变）：

```gdscript
var count := 0
for y in range(img.get_height()):
    for x in range(img.get_width()):
        if img.get_pixel(x, y).a > 0.5:
            count += 1
```

### 6.2 `load()` 的 `FontFile` 是**共享实例**

`load("res://fonts/X.ttf")` 全工程共用一个。直接改它的 `fallbacks` /
`variation_opentype` 会**污染所有使用者**（不同样式的回退链互相串台）。

**正确做法**：每个使用者自己包一层 `FontVariation`
（`core/fonts.gd` 的 `_slot_font()` 就是这么做的）。

### 6.3 离屏渲染探针的三条硬规矩

* `draw_string` **必须在 `_draw()` 里调**（否则报 "Drawing is only allowed…"）；
  用 `Label` 更省事。
* `SubViewport` 要设 `render_target_update_mode = UPDATE_ALWAYS` 才有画面。
* **`--headless` 用的是 dummy 渲染器，图像全空** —— 截图探针**必须用 GUI 版 exe**。

### 6.4 GDScript 不能用局部变量当类型

```gdscript
var MainMenu := preload("res://ui/main_menu.gd")
var menu: MainMenu = MainMenu.new()     # ❌ Parse Error: Local variable cannot be used as a type
```

要用 `const`：

```gdscript
const MainMenu := preload("res://ui/main_menu.gd")
var menu := MainMenu.new()               # ✅
```

### 6.5 `.import` 的行尾与 `.gitattributes`

Godot 在 Windows 上把 `.import` 写成 CRLF。若按二进制原样入库，
它每重写一次（哪怕内容没变）工作区就多一批无意义 diff。

`.gitattributes` 里让它们**参与行尾归一化**：

```gitattributes
*.import text eol=lf
```

⚠ 另外：**`.gitignore` 忽略一个已被跟踪的目录**会让 `git add -A`
把那些文件**删掉**。要用否定规则保留（`!path`）。

---

## 7. 相关文件速查

| 文件 | 作用 |
|---|---|
| `core/fonts.gd` | **槽位表 `SLOTS`** + 样式清单 + 字重常量 + 系统兜底家族名 |
| `tools/subset_fonts.py` | 字体清单 `FONTS` + 字符集 `CHARSETS` + 可变字体合成 `VARIABLE_SOURCES` |
| `res://fonts/` | 裁剪产物（**生成物**，不要手工改） |
| `res://fonts/README.md` | 字体清单与授权（**生成物**） |
| `theme/default_font.tres` | default 样式的**静态副本**（编辑器 / 启动第一帧用） |
| `theme/system_font_fallback.tres` | 系统字体兜底（`SystemFont` 资源） |
| `tools/verify_data.gd` | 字体自检（文件存在 / 链非空 / `.tres` 与槽位表一致 / 兜底槽两边都有） |
| `docs/STYLE_GUIDE.md` 第 2 节 | 每个样式现在用什么字体、每一处文字用哪个样式 |
| `docs/GAME_DESIGN_DETAILED.md` 16.70 / 16.71 | 第 67 / 68 轮的设计与实测记录 |

---

## 8. 一页速查（贴到工位上）

```powershell
# 换字体：改清单 → 跑脚本 → 改槽位表 → 导入 → 自检
python tools/subset_fonts.py
Godot_v4.7-stable_win64_console.exe --headless --path . --import
Godot_v4.7-stable_win64_console.exe --headless --path . -- --verify

# 只重做一个字体
python tools/subset_fonts.py --only roboto_slab

# 只检查不写文件
python tools/subset_fonts.py --check
```

⚠ **改了 `core/fonts.gd` 的 `SLOTS` 就必须同步 `theme/default_font.tres`**
（`--verify` 会抓出来）。
