extends RefCounted

## **玩家设置**（第 31 轮新增，F 阶段的骨架部分）。
##
## ── 现在只有一样东西：全局难度 ──────────────────────────────
##   业主第 31 轮的规则（**这是设计规则，不只是实现细节**）：
##
##   > *"游戏预期玩家可以随时在设置里修改全局难度，但在游戏进行期间不能修改，
##   > 修改全局难度会导致最后一次储存的游戏的进度丢失。也就是说，玩家在进入关卡之前，
##   > 这一关的难度就被确定了，不能在游戏过程中改。关卡从设计原则的角度上来讲也不应当覆写难度，
##   > 不过目前测试阶段允许暂时可以让关卡锁定为某个难度（而且，如果将来要出挑战关卡，
##   > 那么挑战关卡也可以就用这个方法锁定以困难难度运行，而不管玩家设置的全局难度是多少）。"*
##
##   落成三条：
##     1. **进关之前定下来**：`global_difficulty` 在关卡开始的那一刻被"抄"进关卡数据，
##        之后**本局不再改**（哪怕玩家中途去设置里改了全局难度）；
##     2. **关卡原则上不覆写难度**：`LevelData.difficulty` 的缺省是 `&"normal"`，
##        运行时会**被全局难度覆盖** —— 除非关卡显式声明"我锁定难度"（见下）；
##     3. **测试期 / 挑战关卡可以锁定**：`LevelData.lock_difficulty = true` 时，
##        关卡的 `difficulty` 说了算，全局难度被忽略。
##
## ── 存档（还没有）──────────────────────────────────────────
##   业主那句"修改全局难度会导致最后一次储存的游戏的进度丢失"要求**存档里记下这个难度**，
##   而存档系统属于 F1（还没做）。因此这里只留一个明确的落点注释：
##   **将来做存档时，`global_difficulty` 必须与"当前进度"一起存**，
##   并且在"读档时发现全局难度与进度里的难度不同"时丢弃该进度。
##
## ── 命令行（测试期用）──────────────────────────────────────
##   `-- --difficulty easy|normal|hard` 可以在一局开始时指定难度，
##   于是**不必改任何 `.tres`** 就能试三档（业主第 31 轮问过"改哪个变量"）。
##
## 实现约定：不使用 class_name，一律通过
##   const GameSettings = preload("res://core/game_settings.gd")
## 引用。

const Difficulty = preload("res://core/difficulty.gd")
## 画面缩放的唯一实现（世界倍率 / 基准画布），第 33 轮抽出
const DisplayScale = preload("res://core/display_scale.gd")
## "自动"画面倍数要回到预设的第一项基准分辨率
const GameConstants = preload("res://core/game_constants.gd")
## 语言清单与"把某个语言装上去"（第 39 轮）
const Locales = preload("res://core/locales.gd")

## ── **缺省值表**（第 40 轮新增）────────────────────────────────
##
## 业主第 40 轮要"恢复默认设置"（可以只恢复当前那一页，也可以全部恢复），
## 于是缺省值必须**能被查出来**：以前它们散在每个 `static var` 的声明里，
## 除了"初始值"没有第二处读得到，"恢复默认"根本无从下手。
##
## 现在**缺省值只写在这一处**：下面的 `static var` 初值、`reset_group()`、
## 以及界面上"这一项是多少"都从它取值 —— "声明与恢复用的缺省值不一致"在结构上不可能出现。
##
## 键名 = 玩家档案里 `settings` 字典的键名（`to_dict()` 的输出），
## 因此加设置项时的清单是：① 这里加一行；② `static var` 初值从它取；③ `to_dict()`/`from_dict()`。
const DEFAULTS := {
	# 音频
	"music_volume": 70,
	"music_enabled": true,
	"sfx_volume": 80,
	"sfx_enabled": true,
	# 显示（"显示设置"这一组也是隐藏功能要恢复的那一组）
	"gui_scale_percent": 100,
	"world_zoom": 0,
	"window_mode": WINDOW_MODE_BORDERLESS,
	"window_resolution": "",
	# 语言（第 39 轮）
	"language": Locales.DEFAULT,
	# 玩法显示开关（业主：缺省全关）
	"show_health": false,
	"show_damage_numbers": false,
	"show_card_cooldown": false,
	# 按键提示（第 59 轮）：缺省**开**（业主要"自正式开始游戏起"一直标着）
	"show_key_hints": true,
	# **快捷键的三态**（第 64 轮）：业主要"隐藏 / 禁用"两个维度分开。
	#   0 = 显示且启用（缺省）；1 = 隐藏但启用；2 = 隐藏且禁用。
	# ⚠ 它**取代**了旧的布尔开关 `show_key_hints`（第 59 轮那个）：
	#   旧开关只能管"显示"，管不了"禁用"；新三态两件事都管。
	#   旧字段仍留在表里，是为了让**老存档**读得进来（见 `from_dict()` 的迁移）。
	"key_hints_mode": 0,
	# **允许拖曳操作**（第 64 轮）：缺省**开**（业主："该项默认为开"）。
	# 关掉之后关卡内只能用"点选拿起 -> 点目的地"，拖曳完全不响应。
	"allow_drag_operations": true,
	# 游戏
	"continue_goes_to_level_select": false,
	"global_difficulty": Difficulty.NORMAL,
	"speed_up_multiplier": 1.75,
	# 选卡界面（第 42 轮）：进关时自动重复玩家上一次的选卡，缺省**开**
	"repeat_last_seed_selection": true,
	# 教程关（第 54 轮）：跳过教程关（设置里的开关；实际生效还要业主在首次询问界面
	# 或设置里触发，落点是 PlayerProfile.apply_tutorial_skip()）
	"skip_tutorial": false,
	# 调试（第 55 轮）：内测期"快速档案操作"—— 新建档案免输入、删除档案免确认。
	# ⚠ **刻意不进任何分组**（`GROUPS` 里没有它）："恢复默认"不该把测试者的
	#   调试开关悄悄关掉；它只随 `BetaMode.ENABLED = false` 一起消失（见 core/beta_mode.gd）。
	"debug_quick_profile": false,
}

## ── **设置分组**（第 40 轮：业主的"恢复默认"按页恢复）────────────
##
## 一组的字段一起恢复。页签 -> 分组的映射在 `ui/settings_panel.gd` 里
## （那是界面的事；本文件只知道"分组里有哪些字段"）。
##
## ⚠ `GROUP_DISPLAY` **不含语言**：它是业主那个隐藏功能要恢复的"显示设置"，
##   而"顺手把界面语言也换掉"会让正在找按钮的玩家更懵。语言单独一组。
const GROUP_AUDIO := &"audio"
const GROUP_DISPLAY := &"display"
const GROUP_LANGUAGE := &"language"
const GROUP_GAME := &"game"
const GROUP_ACCESS := &"access"

const GROUPS := {
	GROUP_AUDIO: ["music_volume", "music_enabled", "sfx_volume", "sfx_enabled"],
	GROUP_DISPLAY: ["gui_scale_percent", "world_zoom", "window_mode", "window_resolution"],
	GROUP_LANGUAGE: ["language"],
	GROUP_GAME: ["global_difficulty", "continue_goes_to_level_select", "speed_up_multiplier",
		"repeat_last_seed_selection", "skip_tutorial"],
	GROUP_ACCESS: ["show_health", "show_damage_numbers", "show_card_cooldown",
		"show_key_hints", "key_hints_mode", "allow_drag_operations"],
}

## 玩家全局难度（设置界面做出之前的唯一入口是命令行 / 这里）
##
## ⚠ 它是 `static`：本工程没有 autoload 单例（沿用"一律 preload"的约定），
##   而"全局设置"按定义要跨场景存活，因此用类的静态变量。
static var global_difficulty: StringName = Difficulty.NORMAL

## ── **本局锁定的难度**（第 32 轮新增，业主的裁定）────────────────
##
## 业主第 32 轮把规则改得更明确：
##
##   > *"一个关卡一旦正式开始，这次关卡的难度在关卡开始的那一刻就会被锁定。
##   > 之后玩家如果再更改全局难度，更改不生效，但存档保留。比如，玩家先在主菜单把
##   > 全局难度改成困难。然后玩家开了一局游戏，保存，退出到标题界面。此时如果玩家把
##   > 全局难度改成普通，那么玩家再次读档时还是困难难度。"*
##
## 落成两条：
##   1. **关卡开始的那一刻**（`Battle._setup_level()`，也就是战斗场景建成、关卡数据
##      读进来的那一刻）调 `begin_run()` 把当时的全局难度**抄进** `run_difficulty`；
##      **重玩本关不重新抄**（同一局沿用锁定的那一档，与"存档里带着难度"一致）；
##   2. 之后无论谁改 `global_difficulty`，本局读到的都还是 `run_difficulty`
##      （读取入口只有 `difficulty_for_run()` / `LevelData.active_difficulty()`）。
##
## ⚠ **将来做存档（F1）时，`run_difficulty` 必须与进度一起存**：
##   读档时若它与进度里记的难度不同，按业主的原规则应当丢弃该进度。
static var run_difficulty: StringName = Difficulty.NORMAL
## 本局是否已经开始（`begin_run()` 置位，`end_run()` 清除）
static var run_active: bool = false

## 命令行 `-- --difficulty` 覆盖之前的难度值（`&""` = 没被覆盖过）。
##
## 只在"**存档里该写哪一档**"这一件事上有用：测试用的难度不该污染玩家的设置。
static var _saved_difficulty: StringName = &""

## 玩家可以在设置里调的加速倍率（第 31 轮：加速功能的 n，缺省 1.75）。
##
## ⚠ **第 40 轮起它只取 `SPEED_OPTIONS` 里的一档**（业主要求"有固定刻度的滑块：
##   1.25 / 1.5 / 1.75 / 2.0 / 2.5 / 3.0 / 3.5 / 4.0"）：读档时**吸附到最近的档位**
##   （旧存档里的 1.8 会变成 1.75），界面也只在档位之间走。
static var speed_up_multiplier: float = float(DEFAULTS["speed_up_multiplier"])

## **倍速按钮（`>>`）的档位**（第 40 轮业主给定，顺序 = 滑块从左到右）
const SPEED_OPTIONS: Array[float] = [1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 3.5, 4.0]


## 把一个倍率**吸附到最近的档位**并返回下标（滑块与读档共用）。
static func speed_index_of(value: float) -> int:
	var best := 0
	var best_distance := INF
	for index in SPEED_OPTIONS.size():
		var distance := absf(SPEED_OPTIONS[index] - value)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


## 档位下标 -> 倍率（越界夹到合法范围）
static func speed_option_at(index: int) -> float:
	return SPEED_OPTIONS[clampi(index, 0, SPEED_OPTIONS.size() - 1)]

## 慢动作倍率（第 31 轮：0.1 倍速；业主说他之后会测这个常量是否合适）
static var slow_motion_multiplier: float = 0.1


# ---------------------------------------------------------------------------
# 玩家可调设置（第 33 轮新增：暂停界面 / 主菜单的"常规设置"）
# ---------------------------------------------------------------------------
#
# ── 为什么都放在这里 ────────────────────────────────────────
#   第 31 轮起 `GameSettings` 就是"玩家设置"的家（那时只有难度与两个倍率）。
#   第 33 轮把业主列出的常规设置全部收进来，好处有三个：
#     1. **唯一来源**：界面读写的是同一份值，不存在"设置界面显示了 A、游戏用的是 B"；
#     2. **落盘只有一处**：`to_dict()/from_dict()` 与玩家档案对接（业主："设置项目
#        记录在玩家进度里"）；
#     3. **自测不用碰界面**：改设置 = 改静态变量，断言游戏行为即可。
#
# ── 缺省值 ──────────────────────────────────────────────────
#   ⚠ 三个显示开关的缺省是 **false（全关）** —— 业主要求"默认全关，玩家可以自己去
#     设置里打开"。它们同时是 F9 / F10 / F11 那三个调试开关的**同一个值**
#     （快捷键与设置界面读写同一份状态，见 `gameplay/battle_ui.gd`）。
#   音量缺省给 70 / 80（不是 100）：本工程还没有音频资源，等接进来时
#   "没调过设置"的玩家听到的就已经是一个合理的音量。

## ── 音频 ────────────────────────────────────────────────────
## 两条总线（第 33 轮业主批准"现在就建总线并接上"）：
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"
## 音乐音量（0~100 的整数）与开关
static var music_volume: int = int(DEFAULTS["music_volume"])
static var music_enabled: bool = bool(DEFAULTS["music_enabled"])
## 音效音量（0~100 的整数）与开关
static var sfx_volume: int = int(DEFAULTS["sfx_volume"])
static var sfx_enabled: bool = bool(DEFAULTS["sfx_enabled"])

## ── 显示 ────────────────────────────────────────────────────
## 用户界面缩放（百分比）。影响 HUD 字号与设置界面自身的字号。
## ⚠ 与"游戏画面缩放"是**两件事**：这个只动 UI 的大小，不动世界。
static var gui_scale_percent: int = int(DEFAULTS["gui_scale_percent"])
## 游戏画面放大倍数：`0` = **自动**（基准分辨率用预设的第一项，倍数交给窗口）；
## 1~6 = 强制按这个整数倍显示（见 `core/display_scale.gd`）。
## ⚠ 超过当前窗口能放到的最大倍数时会被**自动夹到上限**（见 `clamp_world_zoom()`）。
static var world_zoom: int = int(DEFAULTS["world_zoom"])
## 可选的用户界面缩放档位（百分比；第 37 轮补 50 / 175）
const GUI_SCALE_OPTIONS: Array[int] = [50, 75, 100, 125, 150, 175, 200]
## 可选的游戏画面缩放档位（0 = 自动；第 37 轮补 1 / 2 / 6）
const WORLD_ZOOM_OPTIONS: Array[int] = [0, 1, 2, 3, 4, 5, 6]

## ── 全屏模式（第 36 轮新增为"窗口显示模式"，第 37 轮改名；**仅电脑**）──────
##
## 三个语义档位（**不是** `DisplayServer.WindowMode` 的枚举值 —— 存档里存的是这三个
## 记号，这样引擎换了枚举也不影响旧存档）：
##   * `WINDOW_MODE_WINDOWED`     **关**（窗口带边框、可拖动缩放；此时"窗口分辨率"可调）；
##   * `WINDOW_MODE_BORDERLESS`   无边框（`DisplayServer.WINDOW_MODE_FULLSCREEN`，缺省）；
##   * `WINDOW_MODE_EXCLUSIVE`    独占全屏（`WINDOW_MODE_EXCLUSIVE_FULLSCREEN`）。
##
## ⚠ **缺省是"无边框"**：与 `project.godot` 里 `window/size/mode=3`（即 FULLSCREEN）
##   一致，因此"没调过设置"的玩家开局就是无边框全屏。
##
## ⚠ **手机不显示也不能设置**：`is_desktop()` 为 false 时设置面板不建这两行、
##   `apply_window_mode()` 直接返回。
const WINDOW_MODE_WINDOWED := 0
const WINDOW_MODE_BORDERLESS := 1
const WINDOW_MODE_EXCLUSIVE := 2
const WINDOW_MODE_OPTIONS: Array[int] = [WINDOW_MODE_WINDOWED, WINDOW_MODE_BORDERLESS,
	WINDOW_MODE_EXCLUSIVE]
static var window_mode: int = int(DEFAULTS["window_mode"])

## ── 窗口分辨率（第 37 轮新增；**仅电脑**，且只在"全屏模式 = 关"时可调）──────
##
## 存的是"宽x高"字符串（如 `"1280x720"`）；**空串 = 自动**（不强制窗口尺寸）。
## 用字符串而不是 `Vector2i`：存档是 JSON，字符串最省事，自定义尺寸也照存。
##
## ⚠ **切到无边框 / 独占全屏时**，这一项失效并**自动变回"自动"**
##   （见 `apply_window_mode()`）—— 全屏下窗口填满屏幕，谈"窗口分辨率"没有意义。
static var window_resolution: String = String(DEFAULTS["window_resolution"])

## 窗口分辨率的**常见预设**（第 37 轮；16:9 为主）。"自动"与"自定义"不在表里：
##   * 自动 = 空串（不强制）；
##   * 自定义 = 玩家拖动窗口边框后的实际尺寸（会被记成 "宽x高"）。
const WINDOW_RESOLUTION_PRESETS: Array[Vector2i] = [
	Vector2i(960, 540),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

## ── 语言（第 39 轮）─────────────────────────────────────────
##
## 存的是 `core/locales.gd` 的语言代码（`"zh_CN"` / `"en_US"`）。
##
## ⚠ 第 39 轮业主的两条要求决定了这里的形状：
##   1. **两个入口共用一个切换入口**：主菜单右上角的 `中/En` 按钮与设置面板里的语言下拉
##      都调下面的 `set_language()`（按钮那一侧走 `toggle_language()`，它只是"算出下一个
##      语言再调 `set_language()`"），因此"哪个语言是当前语言"只有一处真相；
##   2. **不是中英对调的开关**：`toggle_language()` 走的是 `Locales.ALL` 里的**下一个**，
##      加第三门语言时不用改这里（见 `core/locales.gd` 的"加一门新语言要改几处"）。
##
## 缺省 = `Locales.DEFAULT`（简体中文），与第 12 轮以来 `_setup_locale()` 的硬编码一致。
static var language: String = String(DEFAULTS["language"])

## ── 玩法显示开关（缺省全关）────────────────────────────────
## 与 `BattleUi.show_health` / `show_damage_numbers` / `show_card_cooldown` 一一对应
static var show_health: bool = bool(DEFAULTS["show_health"])
static var show_damage_numbers: bool = bool(DEFAULTS["show_damage_numbers"])
static var show_card_cooldown: bool = bool(DEFAULTS["show_card_cooldown"])
## **是否显示按键提示**（第 59 轮：设置 -> 辅助功能 -> 「显示按键提示」）。
##
## 缺省**开**（业主：*"自正式开始游戏起，应当在所有的地方都加上按键提示"*）。
## 唯一读取点是 `core/key_hints.gd::enabled()`。
##
## ⚠ **第 64 轮起它只是"快捷键三态"的兼容入口**（见下面的 `key_hints_mode`）：
##   业主要一个能同时管"隐藏"与"禁用"的**下拉菜单**，布尔开关做不到。
##   本字段**保留**是为了让**老存档**读得进来（`from_dict()` 会把它迁成三态），
##   新代码**一律读 `key_hints_mode`**，不要再读这个。
static var show_key_hints: bool = bool(DEFAULTS["show_key_hints"])

## ── **快捷键的三态**（第 64 轮新增）────────────────────────────
##
## 业主原话：*"在设置界面的辅助功能选项中增加一个下拉菜单框选项：快捷键。
## 它用来控制关卡内显示在屏幕上的快捷键是否隐藏、是否禁用。
## 它给出一个下拉菜单框：显示且启用（默认）；隐藏但启用；隐藏且禁用。"*
##
## 两个维度是**分开**的：
##   * **显示 / 隐藏** —— 屏幕上那行"1 2 3 / Q W E / F / D"的提示要不要画；
##   * **启用 / 禁用** —— 玩家按这些键**还有没有用**（数字键选卡、QWER 选卡、
##     `D` 铲子、`F` 叶绿素、`S` 慢动作、`V` 倍速）。
##
## | 值 | 含义 | 提示显示 | 快捷键生效 |
## |---|---|---|---|
## | `0` | **显示且启用**（缺省） | 是 | 是 |
## | `1` | 隐藏但启用 | 否 | 是 |
## | `2` | 隐藏且禁用 | 否 | 否 |
##
## ⚠ 为什么"隐藏但启用"要单列一档：有的玩家嫌提示碍事，但**还想用快捷键**；
##   也有的玩家完全不想被键盘干扰（无障碍需求），那就两样都关。
##
## 唯一读取点是 `core/key_hints.gd`（显示判据）与
## `gameplay/battle/battle.gd::_shortcuts_enabled()`（生效判据）。
static var key_hints_mode: int = int(DEFAULTS["key_hints_mode"])

## ── 快捷键三态的三个常量（唯一出处）────────────────────────
const KEY_HINTS_SHOW_ENABLED := 0
const KEY_HINTS_HIDE_ENABLED := 1
const KEY_HINTS_HIDE_DISABLED := 2

## ── **是否允许拖曳操作**（第 64 轮新增）───────────────────────
##
## 缺省**开**（业主：*"该项默认为开；玩家可以将其关闭，从而禁用拖曳操作，
## 只能使用点选操作"*）。
##
## 唯一读取点是 `gameplay/battle/battle.gd::_drag_input_allowed()`：
## 关掉之后按下/移动/松开都不进入拖曳状态机，因此"点选拿起 -> 点目的地"
## 那条唯一路径（`gameplay/battle/hand.gd`）完全不受影响。
static var allow_drag_operations: bool = bool(DEFAULTS["allow_drag_operations"])

## ── 主菜单的行为开关（第 33 轮）────────────────────────────
## "继续冒险"按钮：false = 直接继续游戏（缺省），true = 进入选关界面。
## ⚠ 业主要求这个设置**将来**要"先通关某个特定关卡才解锁"；第 33 轮他裁定
##   **先不锁**（谁都能改），因此本工程现在不做解锁判定 —— 将来加解锁只改这里。
static var continue_goes_to_level_select: bool = bool(DEFAULTS["continue_goes_to_level_select"])

## ── **进关时自动重复上一次的选卡**（第 42 轮新增）──────────────
##
## 业主第 42 轮的规格：*"如果玩家需要选择，那么系统自动重复玩家上一次的选卡
## （玩家应当可以在设置里用开关启用或者禁用这个功能，此功能默认开启，
## 如果关闭，那么系统每次都留空，而不是自动重复上一次的选卡）。"*
##
## ── **跳过教程关**（第 54 轮新增）────────────────────────────
##
## 业主第 54 轮：*"如果玩家不选择跳过教程关而是直接进入教程关，那么玩家直到通关教程关
## 之前都不会解锁正式冒险关卡"* —— 而"不跳过"的玩家*"还可以在设置-游戏选项中再跳过
## 教程关"*。这个开关就是那条后路：打开它 = 跳过教程关（把教程关全部标记为已通关 +
## 解锁正式冒险关卡），实际生效由 `scenes/main.gd` 收到设置变化时调用
## `PlayerProfile.apply_tutorial_skip()` 完成（那里才拿得到关卡表）。
static var skip_tutorial: bool = bool(DEFAULTS["skip_tutorial"])
##
## ── **调试：快速档案操作**（第 55 轮新增，仅内测版可见）──────────
##
## 业主第 55 轮：*"目前是内测模式，所以给一个调试开关（正式版中禁用并隐藏这个调试开关），
## 这个调试开关开启期间，新建档案会直接新建一个具有随机不重复名称的新档案而不需要弹窗
## 输入档案名，而删除档案不需要二次确认，直接删除所选档案。"*
##
## 落点：`ui/profile_panel.gd` 读它决定"要不要弹窗"；设置里那一行只在
## `core/beta_mode.gd::ENABLED` 为真时才建（正式版隐藏 = 禁用）。
static var debug_quick_profile: bool = bool(DEFAULTS["debug_quick_profile"])
##
## 缺省 **true**（默认开启）。它**只在"玩家确实需要自己挑"时才有意义**：
## 如果玩家已解锁的卡数不超过卡槽数（自动全带），这条设置根本不参与。
##
## "上一次的选卡"存在**玩家档案**里（`core/player_profile.gd` 的
## `last_seed_selection`），因为它是"这个玩家的习惯"，不是"这一局的设置"
## —— 业主明确要求它能被存进玩家进度里。
static var repeat_last_seed_selection: bool = bool(DEFAULTS["repeat_last_seed_selection"])


# ---------------------------------------------------------------------------
# 恢复默认（第 40 轮：业主的"恢复默认设置"按钮 + 隐藏功能）
# ---------------------------------------------------------------------------

## 某个字段的缺省值（不在表里 -> null）
static func default_of(field: String) -> Variant:
	return DEFAULTS.get(field, null)


## 一个分组里有哪些字段（界面要显示"这一页包含什么"时可以读它）
static func fields_of(group: StringName) -> Array:
	return GROUPS.get(group, [])


## **把若干组设置恢复成缺省值**。
##
## ⚠ 本函数**只改值**：不落盘（那是 `scenes/main.gd` 的事）、不应用（不重建字体 / 不换窗口）、
##   也不重建界面 —— 调用方收到 `changed(FIELD_RESET)` 之后要自己走一遍
##   `GameSettings.apply_all()` 与"重建面板"，因为恢复默认可能同时改动
##   界面缩放、画面倍数、窗口模式、语言这四样**必须重新应用**的东西。
static func reset_groups(groups: Array) -> void:
	var fields: Array = []
	for group in groups:
		fields.append_array(fields_of(group))
	reset_fields(fields)


## **把若干个字段**恢复成缺省值（`reset_groups()` 的"逐字段"版）。
##
## 什么时候用它：调用方要**跳过其中某几项** —— 例如暂停界面的游戏选项页里没有
## 难度那一行（业主第 46 轮：难度只有主菜单能显示与更改），整页 / 全部恢复默认时
## 就不能偷偷把难度改掉，见 `ui/settings_panel.gd::_fields_of_groups()`。
static func reset_fields(fields: Array) -> void:
	for field in fields:
		_apply_field_default(String(field))


## 全部恢复默认
static func reset_all() -> void:
	reset_groups(GROUPS.keys())


## 把**一个**字段写回缺省值（显式 `match`：静态变量是有类型的，Variant 必须显式转换 ——
## 见 HANDOFF 4.5"从 Variant 推断类型是本工程的错误"）
static func _apply_field_default(field: String) -> void:
	if not DEFAULTS.has(field):
		return
	var value = DEFAULTS[field]
	match field:
		"music_volume":
			music_volume = int(value)
		"music_enabled":
			music_enabled = bool(value)
		"sfx_volume":
			sfx_volume = int(value)
		"sfx_enabled":
			sfx_enabled = bool(value)
		"gui_scale_percent":
			gui_scale_percent = int(value)
		"world_zoom":
			world_zoom = int(value)
		"window_mode":
			window_mode = int(value)
		"window_resolution":
			window_resolution = String(value)
		"language":
			language = String(value)
		"show_health":
			show_health = bool(value)
		"show_damage_numbers":
			show_damage_numbers = bool(value)
		"show_card_cooldown":
			show_card_cooldown = bool(value)
		"key_hints_mode":
			key_hints_mode = _clamp_key_hints_mode(int(value))
		"show_key_hints":
			show_key_hints = bool(value)
		"allow_drag_operations":
			allow_drag_operations = bool(value)
		"continue_goes_to_level_select":
			continue_goes_to_level_select = bool(value)
		"repeat_last_seed_selection":
			repeat_last_seed_selection = bool(value)
		"skip_tutorial":
			skip_tutorial = bool(value)
		"debug_quick_profile":
			debug_quick_profile = bool(value)
		"global_difficulty":
			global_difficulty = Difficulty.normalize(value)
		"speed_up_multiplier":
			speed_up_multiplier = float(value)
		_:
			pass


## ── 设置 <-> 设备 / 档案 ─────────────────────────────────────
##
## ⚠ **第 57 轮起分成两份**（业主：*"设置项中的所有除"难度"之外的选项都应当改为
## 跟随当前设备（当前设备的通用设置项和存档储存在一起），而非跟随存档。
## 现在存档不应再承担储存任何除了难度之外的设置项的功能。难度和现在一样保持跟随存档。"*）：
##
## | 归属 | 存哪 | 用哪个函数 |
## |---|---|---|
## | **设备设置**（除难度外的全部） | `user://saves/settings.json`（`core/device_settings.gd`） | `to_device_dict()` |
## | **难度** | 玩家档案的 `settings` 字段 | `to_profile_dict()` |
##
## 读的时候**每一项都做类型夹取**：存档文件是玩家能手工改的文本，
## 一个越界的音量或一个不认识的档位不能让游戏崩或表现异常。
## 把当前设置打包成字典（写进玩家档案的那一份）。**静态**：本类的状态全是静态变量。
##
## ⚠ `to_dict()` **保留** = `to_device_dict()` + 难度（老路径仍然可用；
##   新代码请用两个分开的函数，别再用它）。
static func to_dict() -> Dictionary:
	var result := to_device_dict()
	# 难度也属于玩家设置（第 31 轮：进关前定下来）
	#
	# ⚠ 被 `-- --difficulty` 覆盖过时写**覆盖之前**的那一档：测试参数不该改玩家的设置。
	result["global_difficulty"] = String(_saved_difficulty if _saved_difficulty != &"" \
		else global_difficulty)
	return result


## **设备设置那一份**（第 57 轮）：除难度外的全部设置项。
static func to_device_dict() -> Dictionary:
	return {
		"music_volume": music_volume,
		"music_enabled": music_enabled,
		"sfx_volume": sfx_volume,
		"sfx_enabled": sfx_enabled,
		"gui_scale_percent": gui_scale_percent,
		"world_zoom": world_zoom,
		# 语言（第 39 轮）：存语言代码字符串，加语言时存档格式不变
		"language": language,
		# 全屏模式 / 窗口分辨率（第 36~37 轮；仅电脑，但存档里照样存一份，手机忽略）
		"window_mode": window_mode,
		"window_resolution": window_resolution,
		"show_health": show_health,
		"show_damage_numbers": show_damage_numbers,
		"show_card_cooldown": show_card_cooldown,
		# 按键提示（第 59 轮）—— 第 64 轮起只是三态的兼容字段
		"show_key_hints": show_key_hints,
		# 快捷键三态（第 64 轮）
		"key_hints_mode": key_hints_mode,
		# 允许拖曳操作（第 64 轮）
		"allow_drag_operations": allow_drag_operations,
		"continue_goes_to_level_select": continue_goes_to_level_select,
		# 选卡界面（第 42 轮）：进关时是否自动重复上一次的选卡
		"repeat_last_seed_selection": repeat_last_seed_selection,
		# 教程关（第 54 轮）
		"skip_tutorial": skip_tutorial,
		# 调试（第 55 轮，仅内测版有意义；见 core/beta_mode.gd）
		"debug_quick_profile": debug_quick_profile,
		"speed_up_multiplier": speed_up_multiplier,
		"slow_motion_multiplier": slow_motion_multiplier,
	}


## **存档那一份**（第 57 轮）：**只有难度**。
##
## 业主要求"存档不应再承担储存任何除了难度之外的设置项的功能"——
## 因此存档的 `settings` 字段从第 57 轮起只装难度这一项。
static func to_profile_dict() -> Dictionary:
	return {
		# ⚠ 被 `-- --difficulty` 覆盖过时写**覆盖之前**的那一档：测试参数不该改玩家的设置。
		"global_difficulty": String(_saved_difficulty if _saved_difficulty != &"" \
			else global_difficulty),
	}


## 从设置字典恢复（缺项保留当前值 = 缺省值；非法值夹到合法范围）。**静态**。
##
## ⚠ **第 57 轮新增参数 `read_difficulty`**：
##   业主要求"除难度外的所有设置项都跟随当前设备，只有难度跟随存档"。
##   于是读设置有两个来源：
##     * **设备设置**（`core/device_settings.gd`）-> `read_difficulty = false`
##       （难度**不**从这儿读，它归存档管）；
##     * **存档设置**（旧存档的 `settings` 字段）-> `read_difficulty = true`
##       （难度从这儿读）。
##   旧参数调用（不传）= `read_difficulty = true` = **旧行为**（全读）。
static func from_dict(data: Dictionary, read_difficulty: bool = true) -> void:
	if data.is_empty():
		return
	music_volume = clampi(int(data.get("music_volume", music_volume)), 0, 100)
	music_enabled = bool(data.get("music_enabled", music_enabled))
	sfx_volume = clampi(int(data.get("sfx_volume", sfx_volume)), 0, 100)
	sfx_enabled = bool(data.get("sfx_enabled", sfx_enabled))
	gui_scale_percent = _nearest_option(
		int(data.get("gui_scale_percent", gui_scale_percent)), GUI_SCALE_OPTIONS)
	world_zoom = _nearest_option(int(data.get("world_zoom", world_zoom)), WORLD_ZOOM_OPTIONS)
	# 语言（第 39 轮）：坏值 / 旧存档缺项 -> 保持当前值（= 缺省语言），不会把 tr() 弄坏
	language = Locales.normalize(String(data.get("language", language)))
	window_mode = _nearest_option(int(data.get("window_mode", window_mode)),
		WINDOW_MODE_OPTIONS)
	window_resolution = _sanitize_resolution(String(data.get("window_resolution",
		window_resolution)))
	show_health = bool(data.get("show_health", show_health))
	show_damage_numbers = bool(data.get("show_damage_numbers", show_damage_numbers))
	show_card_cooldown = bool(data.get("show_card_cooldown", show_card_cooldown))
	# 按键提示（第 59 轮）—— 第 64 轮起只是三态的兼容字段
	show_key_hints = bool(data.get("show_key_hints", show_key_hints))
	# 快捷键三态（第 64 轮）
	#
	# ⚠ **老存档迁移**：第 64 轮之前只有布尔开关 `show_key_hints`。
	#   老存档里 `show_key_hints = false` 的意思是"别画提示"，
	#   在新三态里对应 **"隐藏但启用"**（快捷键仍然能用）——
	#   这正是旧玩家原本的体验，因此这样迁，**不改变任何人的行为**。
	#   反过来 `show_key_hints = true` -> "显示且启用"（缺省）。
	# ⚠ 新存档里两个字段都写，因此上面的迁移只在"没有 key_hints_mode"时生效。
	if data.has("key_hints_mode"):
		key_hints_mode = _clamp_key_hints_mode(int(data.get("key_hints_mode", key_hints_mode)))
	else:
		key_hints_mode = KEY_HINTS_SHOW_ENABLED if show_key_hints else KEY_HINTS_HIDE_ENABLED
	# 允许拖曳操作（第 64 轮）
	allow_drag_operations = bool(data.get("allow_drag_operations", allow_drag_operations))
	continue_goes_to_level_select = bool(data.get(
		"continue_goes_to_level_select", continue_goes_to_level_select))
	repeat_last_seed_selection = bool(data.get(
		"repeat_last_seed_selection", repeat_last_seed_selection))
	# 教程关（第 54 轮新增）与调试开关（第 55 轮新增）。
	# ⚠ 第 55 轮修：这两个字段原先**只写不读**（`to_dict()` 有、`from_dict()` 漏了）——
	#   玩家在设置里跳过教程关后退出游戏，再进来"跳过教程关"又变回关着的。
	#   现在补上；旧存档缺这两项时 `data.get(..., 当前值)` 自然保持现状，不会坏档。
	skip_tutorial = bool(data.get("skip_tutorial", skip_tutorial))
	debug_quick_profile = bool(data.get("debug_quick_profile", debug_quick_profile))
	# ⚠ 第 57 轮：**难度只在 `read_difficulty = true` 时才读**。
	#   业主要求"难度保持跟随存档，其余设置跟随设备"—— 于是设备设置走
	#   `read_difficulty = false` 那条路，**不会**把难度覆盖成设备上的那一档。
	var difficulty = data.get("global_difficulty", null)
	if read_difficulty and difficulty != null and Difficulty.is_valid(difficulty):
		# ⚠ 被命令行覆盖着的时候**不动** `global_difficulty`（本次会话一律用命令行那一档），
		#   但仍要把存档里的值记进 `_saved_difficulty`，好让"存回去"时还是原样。
		if _saved_difficulty != &"":
			_saved_difficulty = Difficulty.normalize(difficulty)
		else:
			global_difficulty = Difficulty.normalize(difficulty)
	# 倍速**吸附到最近的档位**（第 40 轮：滑块只有固定刻度，存档里的 1.8 -> 1.75）
	speed_up_multiplier = speed_option_at(
		speed_index_of(float(data.get("speed_up_multiplier", speed_up_multiplier))))
	slow_motion_multiplier = maxf(0.0,
		float(data.get("slow_motion_multiplier", slow_motion_multiplier)))


## 把一个数值吸附到"档位表里最接近的那一档"（非法值 -> 最近的合法档）
static func _nearest_option(value: int, options: Array[int]) -> int:
	var best := value
	var best_distance := 1 << 30
	for option in options:
		var distance := absi(option - value)
		if distance < best_distance:
			best_distance = distance
			best = option
	return best


## 把"快捷键三态"的值夹进合法范围（第 64 轮）。
##
## ⚠ 坏值（存档被手改 / 跨版本）一律退回 **"显示且启用"**（缺省）——
##   而不是"隐藏且禁用"：把功能误关掉比误显示更糟。
static func _clamp_key_hints_mode(value: int) -> int:
	if value < KEY_HINTS_SHOW_ENABLED or value > KEY_HINTS_HIDE_DISABLED:
		return KEY_HINTS_SHOW_ENABLED
	return value


## 把存档里的"窗口分辨率"字符串变合法：空串（自动）原样返回；能解析成合法尺寸、
## 且**不超过当前屏幕**的归一化回 "宽x高"；其它一律退回**自动**（玩家手改坏了、
## 或者换了更小的显示器，就当他没设过）。
static func _sanitize_resolution(text: String) -> String:
	if text.strip_edges() == "":
		return ""
	var size := parse_resolution(text)
	if size == Vector2i.ZERO:
		return ""
	if not resolution_fits_screen(size):
		return ""
	return resolution_text(size)


## **当前屏幕（显示器）的像素尺寸** —— "窗口分辨率"的合法上限。
##
## ⚠ 拿不到屏幕尺寸时（无头自检 / 异常）返回 `Vector2i.ZERO`，调用方据此
##   把"限制"关掉（不能因为拿不到屏幕就禁止一切分辨率）。
static func screen_size() -> Vector2i:
	var screen := DisplayServer.window_get_current_screen()
	if screen < 0:
		screen = 0
	return DisplayServer.screen_get_size(screen)


## 一个窗口分辨率是否**不超过当前屏幕**（宽高都不超过）。
##
## 屏幕尺寸拿不到时一律算"放得下"（见 `screen_size()`）。
static func resolution_fits_screen(size: Vector2i) -> bool:
	if size.x <= 0 or size.y <= 0:
		return false
	var screen := screen_size()
	if screen.x <= 0 or screen.y <= 0:
		return true
	return size.x <= screen.x and size.y <= screen.y


## **当前屏幕放得下的预设分辨率**（第 38 轮）。
##
## 比屏幕还大的档位直接从下拉里**隐藏**：选了它会把窗口撑到屏幕之外，
## 反而让画面被挤到只剩一小块（第 38 轮业主实测报的问题）。
static func available_resolution_presets() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for preset in WINDOW_RESOLUTION_PRESETS:
		if resolution_fits_screen(preset):
			result.append(preset)
	return result


## 解析 "宽x高"（大小写不敏感、允许空格）-> `Vector2i`；非法返回 `Vector2i.ZERO`。
static func parse_resolution(text: String) -> Vector2i:
	var parts := text.strip_edges().to_lower().split("x")
	if parts.size() != 2:
		return Vector2i.ZERO
	var w := parts[0].strip_edges()
	var h := parts[1].strip_edges()
	if not w.is_valid_int() or not h.is_valid_int():
		return Vector2i.ZERO
	var width := int(w)
	var height := int(h)
	# 合理范围：太小没意义，太大防御手改存档（单边上限 16384）
	if width < 32 or height < 32 or width > 16384 or height > 16384:
		return Vector2i.ZERO
	return Vector2i(width, height)


## `Vector2i` -> "宽x高"
static func resolution_text(size: Vector2i) -> String:
	return "%dx%d" % [size.x, size.y]


# ---------------------------------------------------------------------------
# 音频（第 33 轮：业主批准"现在就建总线并接上"）
# ---------------------------------------------------------------------------

## **保证 Music / SFX 两条总线存在**（缺了就建，主总线下的直属子总线）。
##
## ⚠ 为什么在代码里建而不是做一个 `default_bus_layout.tres`：
##   前者**不需要美术/音频资源**、不需要在编辑器里点，而且"缺了就补"是幂等的；
##   本工程还没有任何音频资源，等 G 阶段接进来时，只要把播放器的 `bus` 设成
##   `"Music"` / `"SFX"` 就自动受这里控制。
static func ensure_audio_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")


## 把音乐 / 音效音量**真正应用到引擎**（总线音量 + 静音开关）。
##
## 音量用**线性 -> 分贝**换算（`linear_to_db`）：滑块的 50 听起来就是"一半响"，
## 而不是"一半振幅"（后者听起来只小一点点）。0 直接静音，避免 `linear_to_db(0)` 的 -inf。
static func apply_audio() -> void:
	ensure_audio_buses()
	_apply_bus(BUS_MUSIC, music_volume, music_enabled)
	_apply_bus(BUS_SFX, sfx_volume, sfx_enabled)


static func _apply_bus(bus_name: String, volume: int, enabled: bool) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	var clamped := clampi(volume, 0, 100)
	var silent := not enabled or clamped <= 0
	AudioServer.set_bus_mute(index, silent)
	AudioServer.set_bus_volume_db(index, -80.0 if silent else linear_to_db(float(clamped) / 100.0))


## 当前的总线音量（0~100；静音时也返回设定值，便于自测断言"设了但没响"）
static func bus_volume(bus_name: String) -> float:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return -1.0
	return db_to_linear(AudioServer.get_bus_volume_db(index)) * 100.0


static func bus_muted(bus_name: String) -> bool:
	var index := AudioServer.get_bus_index(bus_name)
	return index >= 0 and AudioServer.is_bus_mute(index)


# ---------------------------------------------------------------------------
# 显示（第 33 轮：界面缩放 + 画面放大倍数）
# ---------------------------------------------------------------------------

## **界面缩放**（只动 UI）：把百分比交给屏幕 UI 层，由它刷新所有 HUD 字号。
## `_screen_ui_layer` 可以是 null（还没建界面时，例如自测直接跑战斗场景）——
## 那样只记下数值，等界面建好了自己会读 `gui_scale_percent`。
static func apply_gui_scale(screen_ui_layer_ref) -> void:
	if screen_ui_layer_ref != null and screen_ui_layer_ref.has_method("set_gui_scale"):
		screen_ui_layer_ref.set_gui_scale(float(gui_scale_percent) / 100.0)


## **游戏画面放大倍数**：0 = 自动（回到预设的第一项基准分辨率），1~6 = 强制那一档。
## 返回实际应用的基准画布尺寸（自测与调试读数用）。
##
## ⚠ 强制档超过当前窗口能放到的上限时会**先夹到上限**（`clamp_world_zoom()`）——
##   这样"设置里显示 4 倍"与"画面上真的是 4 倍"永远一致。
static func apply_world_zoom(viewport_ref) -> Vector2i:
	if viewport_ref == null:
		return Vector2i.ZERO
	clamp_world_zoom()
	if world_zoom <= 0:
		var presets := GameConstants.RESOLUTION_PRESETS
		if presets.is_empty():
			return Vector2i.ZERO
		return DisplayScale.apply_base_canvas(viewport_ref, presets[0])
	return DisplayScale.apply_world_zoom(viewport_ref, world_zoom)


## **当前窗口下"强制画面倍数"能取到的最大值**（自动档不算；见 `display_scale.gd`）。
##
## `window` 不传时取当前窗口尺寸（正常调用都不传）。
static func max_world_zoom(window := Vector2i.ZERO) -> int:
	var actual := window if window != Vector2i.ZERO else DisplayServer.window_get_size()
	return DisplayScale.max_zoom_for_window(actual)


## 把 `world_zoom` 夹进当前窗口允许的范围：> 上限就改成上限。
## 返回**是否夹取过**（调用方据此决定要不要提示玩家）。自动档（<= 0）不动。
static func clamp_world_zoom(window := Vector2i.ZERO) -> bool:
	if world_zoom <= 0:
		return false
	var cap := max_world_zoom(window)
	if world_zoom > cap:
		world_zoom = cap
		return true
	return false


## **是不是电脑平台**（决定"全屏模式 / 窗口分辨率"这两项要不要出现）。
##
## ⚠ 用 `pc` 特征（Windows / macOS / Linux / BSD），而不是"不是什么"——
##   本工程的目标平台是 Windows PC 与 Android（见 `PROJECT_RULES.md`），
##   `OS.has_feature("pc")` 在电脑上为 true、在手机上为 false。
static func is_desktop() -> bool:
	return OS.has_feature("pc")


## **隔一帧再按"真正落定"的窗口尺寸重算一次基准画布**（第 40 轮新增）。
##
## ── 为什么需要它 ────────────────────────────────────────────
##   改窗口模式 / 窗口分辨率时，`DisplayServer.window_set_size()` 是**异步**生效的
##   （Windows 的窗口管理器稍后才把新尺寸应用上去），而"强制 N 倍"的基准画布是
##   **按当前窗口尺寸反推**的（见 `core/display_scale.gd`）。同一帧里读到的可能还是旧尺寸，
##   于是画布按"旧的大窗口"算出来 —— 画布比真实窗口还大时，整数缩放会掉到 1 倍、
##   甚至出现"画面与鼠标位置对不上"。
##
##   因此：改完窗口之后**先应用一次**（即时反馈），再**下一帧补一次**（按落定尺寸修正）。
##   ⚠ 这是第 40 轮业主报的"全屏模式关掉后鼠标悬停位置与可点击位置不一致"的
##     两半修法之一（另一半见 `apply_window_mode()` 的说明：不再让窗口停在一个
##     没人指定过的尺寸上）。
static func apply_world_zoom_next_frame(viewport_ref) -> void:
	if viewport_ref == null:
		return
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree == null:
		apply_world_zoom(viewport_ref)
		return
	tree.create_timer(0.0).timeout.connect(func():
		if is_instance_valid(viewport_ref):
			apply_world_zoom(viewport_ref))


## **全屏模式**：把语义档位翻成 `DisplayServer` 的窗口模式并应用。
##
## ⚠ **只在电脑上生效**：手机没有"关 / 无边框 / 独占全屏"这三态，
##   直接返回（面板也不会建这一项，见 `is_desktop()`）。
## ⚠ **已经就是这个模式时不动**：`apply_all()` 在每次回主菜单都会跑一遍，
##   若每帧重设窗口模式会让玩家手动最大化的窗口被反复还原。
## ⚠ **切到非"关"时把"窗口分辨率"变回自动**（第 37 轮）—— 全屏下窗口填满屏幕，
##   这一项失效；`apply_window_resolution()` 随后会把它当"自动"处理。
##
## ── 第 40 轮：**关掉全屏时主动给窗口定一个"小一级"的分辨率** ──────
##   业主实测报的问题：*"全屏模式被关闭导致游戏窗口自行变成自定义分辨率时，
##   鼠标悬停的位置和游戏里可点击的位置不一样。"* 并要求：
##   *"尝试从根源上修复这个问题，如果无法或难以修复，请让游戏窗口在全屏模式被关闭时
##   自动调整成一个比玩家使用的设备的分辨率要小一级的分辨率（最小为支持的最小分辨率）。"*
##
##   我在这一轮做的事情（诚实记录）：
##     * **查明的部分**：从全屏切回窗口时，窗口尺寸由引擎/系统决定（本工程启动就是全屏，
##       "上一次的窗口尺寸"并不存在），而"窗口分辨率"此时是**自动**（空串）——
##       于是窗口停在一个**没人指定过**的尺寸上，面板的"拖动检测"还会把它记成"自定义"。
##       这一半是能确定修掉的：现在**主动**给一个已知的预设（比屏幕小一级），
##       并把这次变化告诉面板（见 `ui/settings_panel.gd::_sync_known_window_size()`）。
##     * **没查明的部分**："鼠标悬停位置与可点击位置不一致"本身没有稳定复现
##       （它需要真的动鼠标去点，而无头自测里没有鼠标）。因此按业主给的兜底方案执行，
##       并**不再声称**根因已修掉。
static func apply_window_mode() -> void:
	if not is_desktop():
		return
	if window_mode != WINDOW_MODE_WINDOWED:
		window_resolution = ""
	else:
		# **窗口模式**：玩家没指定过尺寸（自动）时，替他选一个"比屏幕小一级"的预设
		# （第 40 轮，见上面的说明）。已经指定过（预设或自定义）就尊重他的选择。
		if window_resolution == "":
			window_resolution = default_windowed_resolution()
	var target := _display_window_mode()
	if DisplayServer.window_get_mode() != target:
		DisplayServer.window_set_mode(target)
	apply_window_resolution()


## **关掉全屏时该用多大的窗口**（第 40 轮业主的兜底方案）：
## 比当前屏幕**小一级**的预设分辨率；屏幕比最小的预设还小时，用最小的那个预设。
##
## 例：设备 1920×1080 -> `1600x900`；设备 2560×1440 -> `1920x1080`；
##     设备 1366×768（比最小预设 960×540 大、但没有任何预设比它更小且更合适）-> `960x540`。
##
## ⚠ 拿不到屏幕尺寸时（无头自测）返回预设里**最小的**那个 —— 宁可窗口小一点，
##   也不要因为"不知道屏幕多大"就把它撑到屏幕外。
static func default_windowed_resolution() -> String:
	var presets := available_resolution_presets()
	if presets.is_empty():
		presets = WINDOW_RESOLUTION_PRESETS
	if presets.is_empty():
		return ""
	var screen := screen_size()
	if screen.x <= 0 or screen.y <= 0:
		return resolution_text(presets[0])
	# 预设是从小到大排的：取"最后一个**严格小于**屏幕的"，就是"小一级"
	var chosen := presets[0]
	for preset in presets:
		if preset.x < screen.x and preset.y < screen.y:
			chosen = preset
	return resolution_text(chosen)


## **窗口分辨率**：仅电脑、仅"全屏模式 = 关"生效；自动（空串）时不强制尺寸。
##
## ⚠ 只在窗口模式下设置：全屏（无论无边框还是独占）下 `DisplayServer.window_set_size()`
##   没有意义，而且会把玩家的设置意外改掉。
static func apply_window_resolution() -> void:
	if not is_desktop():
		return
	if window_mode != WINDOW_MODE_WINDOWED:
		return
	var size := parse_resolution(window_resolution)
	if size == Vector2i.ZERO:
		return
	# ⚠ 超过屏幕的尺寸一律不应用（下拉里已经藏起来了，这里是防手改存档 / 换显示器）
	if not resolution_fits_screen(size):
		return
	if DisplayServer.window_get_size() == size:
		return
	DisplayServer.window_set_size(size)


## 语义档位 -> `DisplayServer.WindowMode`（只有 `apply_window_mode()` 用）
static func _display_window_mode() -> int:
	match window_mode:
		WINDOW_MODE_WINDOWED:
			return DisplayServer.WINDOW_MODE_WINDOWED
		WINDOW_MODE_EXCLUSIVE:
			return DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		_:
			return DisplayServer.WINDOW_MODE_FULLSCREEN


# ---------------------------------------------------------------------------
# 语言（第 39 轮）
# ---------------------------------------------------------------------------

## **切换语言的唯一入口**：写玩家设置 + 真的把语言装上去（`TranslationServer` + 字体链）。
##
## 参数可以是 `"en"` / `"en_US"` / `"EN_us"` 这类写法（归一化在 `Locales` 里），
## 认不出来的代码退回缺省语言。返回**真正生效**的语言代码。
##
## ⚠ 它**只**改语言本身，不刷新界面 —— 界面怎么重画是调用方的事
##   （主菜单要重排按钮、设置面板要用新语言重建行，见 `scenes/main.gd` /
##   `gameplay/battle/battle.gd` 里 `FIELD_LANGUAGE` 那两个分支）。
##   这样分的原因是：本文件没有界面引用（面板与菜单都可能为 null，例如自测）。
static func set_language(code) -> String:
	language = Locales.apply(code)
	return language

## **"换到下一个语言"**（主菜单右上角那个 `中/En` 按钮走它）。
##
## ⚠ 它不是"中英对调"：下一个语言由 `Locales.ALL` 的顺序决定，
##   加第三门语言时这个函数一个字都不用改。
static func toggle_language() -> String:
	return set_language(Locales.next_of(language))

## 把**当前设置里的语言**应用到引擎（启动时、以及从档案读回设置之后调用）。
static func apply_language() -> void:
	language = Locales.apply(language)


## 一次性应用"与界面无关"的设置（启动时、以及设置变化时调用）
static func apply_all(screen_ui_layer_ref = null, viewport_ref = null) -> void:
	# ⚠ 语言排在最前面：字体家族链随语言变（`Locales.apply()` 里会重建字体），
	#   而界面缩放只是改字号 —— 顺序反了会让"切换语言后字号用了旧字体"。
	apply_language()
	apply_audio()
	apply_gui_scale(screen_ui_layer_ref)
	# ⚠ 先定窗口模式（含窗口分辨率）再算画面放大：切换窗口模式 / 分辨率会改变窗口尺寸，
	#   而"强制 1~6 倍"的基准画布是由窗口尺寸反推的（见 `display_scale.gd`）。
	apply_window_mode()
	apply_world_zoom(viewport_ref)
	# ⚠ 第 40 轮：窗口尺寸是**异步**生效的（窗口管理器稍后才应用），
	#   因此下一帧再按"真正落定"的尺寸修正一次基准画布 —— 否则画面与鼠标会错位。
	apply_world_zoom_next_frame(viewport_ref)


## **恢复默认 + 重新应用一切**（第 40 轮"恢复默认设置"的收尾）。
##
## 恢复默认可能同时改动界面缩放、画面倍数、窗口模式、语言这四样**必须重新应用**的东西，
## 因此调用方（主菜单 / 战斗）收到设置面板的 `FIELD_RESET` 之后调这一个函数即可。
static func reset_to_defaults(groups: Array, screen_ui_layer_ref = null,
		viewport_ref = null) -> void:
	reset_groups(groups)
	apply_all(screen_ui_layer_ref, viewport_ref)


## 调试读数
static func describe() -> String:
	return ("settings: music=%d%s sfx=%d%s gui=%d%% world=%s window=%s res=%s "
		+ "health=%s damage=%s cooldown=%s difficulty=%s continue_to_select=%s "
		+ "repeat_seed=%s skip_tutorial=%s debug_profile=%s lang=%s") % [
		music_volume, "" if music_enabled else "(mute)",
		sfx_volume, "" if sfx_enabled else "(mute)",
		gui_scale_percent, "auto" if world_zoom <= 0 else "%dx" % world_zoom,
		["off", "borderless", "exclusive"][clampi(window_mode, 0, 2)],
		"auto" if window_resolution == "" else window_resolution,
		str(show_health), str(show_damage_numbers), str(show_card_cooldown),
		String(global_difficulty), str(continue_goes_to_level_select),
		str(repeat_last_seed_selection), str(skip_tutorial),
		str(debug_quick_profile), language]


## 设置全局难度。只接受合法记号（不合法时返回 false、不改动）。
##
## ⚠ **只能在"进入关卡之前"调用**：本函数不检查当前是否在战斗中
##   （那需要知道战斗场景的状态，属于 UI 流程的事）。
##
## ⚠ 第 32 轮起它**不会影响已经开始的这一局** —— 已经锁定的难度记在
##   `run_difficulty` 里（见那里的说明），本函数只改"下一局用什么难度"。
static func set_global_difficulty(value) -> bool:
	if not Difficulty.is_valid(value):
		return false
	global_difficulty = Difficulty.normalize(value)
	return true


## **关卡开始的那一刻调用它**：把当时的全局难度锁定为本局难度。
##
## ⚠ **幂等**（第 32 轮的一条硬要求）：已经在进行中的一局**不会**被第二次调用
##   改掉难度 —— 这正是"重玩本关沿用同一档难度"与业主那条存档规则的实现方式
##   （重玩会重新走一次 `Battle._setup_level()`，而它必须拿回**同一个**答案）。
##
## 返回本局生效的难度记号。
static func begin_run(difficulty = null) -> StringName:
	if run_active:
		return run_difficulty
	var wanted = global_difficulty if difficulty == null else difficulty
	run_difficulty = Difficulty.normalize(wanted)
	run_active = true
	return run_difficulty


## **本局结束**（返回主菜单 / 关掉这一局时调用）：解除锁定，
## 下一关重新按当时的全局难度开局。
##
## ⚠ 主菜单还没做，因此现在**没有正式调用方**（自测与将来的"返回主菜单"用它）。
##   不调用也不会出错：`begin_run()` 在下一局会照旧返回锁定值。
static func end_run() -> void:
	run_active = false
	run_difficulty = Difficulty.NORMAL


## **本局实际使用的难度**（唯一读取入口；关卡数据请走 `LevelData.active_difficulty()`）。
##
## 已经开局 -> 锁定值（业主："之后玩家如果再更改全局难度，更改不生效"）；
## 还没开局（自检 / 自测 / 将来在主菜单里预览）-> 当前的全局难度。
static func difficulty_for_run() -> StringName:
	if run_active:
		return run_difficulty
	return global_difficulty


## 从命令行读 `--difficulty <记号>`（测试期入口）。返回是否读到了。
##
## 不传时保持缺省（普通难度），因此**不传参数 = 与以前完全一样**。
##
## ⚠ 第 33 轮：它**不会**把测试用的难度写回玩家的存档 —— 本函数会把"命令行之前"
##   的那一档记在 `_saved_difficulty` 里，`to_dict()` 存的是那一份
##   （见 `to_dict()` 的注释）。否则一次 `-- --difficulty hard` 的测试就会**永久**
##   改掉玩家的难度设置，而玩家自己完全不知道。
static func apply_command_line() -> bool:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	var index := args.find("--difficulty")
	if index < 0 or index + 1 >= args.size():
		return false
	var token = args[index + 1]
	if not Difficulty.is_valid(token):
		push_error("[settings] --difficulty 的值不合法：%s（只有 easy / normal / hard）" % str(token))
		return false
	_saved_difficulty = global_difficulty
	global_difficulty = Difficulty.normalize(token)
	print("[settings] 全局难度 = %s（命令行覆盖；不会写回存档）" % String(global_difficulty))
	return true
