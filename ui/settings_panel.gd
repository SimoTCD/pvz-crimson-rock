extends Control

## **常规设置面板**（第 33 轮新增）。
##
## ── 它是谁的界面 ────────────────────────────────────────────
##   同一份面板被**两处**复用（业主第 33 轮的清单里两处都有"常规设置"）：
##
##   | 谁打开它 | 模式 | 除了设置还有什么 |
##   |---|---|---|
##   | 主菜单的"设置"按钮 | `MODE_MENU` | 难度选择、"继续冒险时是否进入选关"下拉、"关闭" |
##   | 暂停界面 | `MODE_PAUSE` | **重玩当前关卡 / 保存并退出当前关卡 / 回到游戏** |
##
##   ⚠ **游戏选项页两种模式都有**（业主第 46 轮），但其中的**难度那一行只在主菜单建**：
##     局中途改难度对本局无效，因此暂停界面里它**被隐藏、也改不了**
##     （`_difficulty_option` 恒为 `null`，刷新时的 `if != null` 自然跳过）。
##     该页其余项（自动重复选卡 / 倍速）暂停时照常可改：
##     倍速立刻作用于本局（`battle.gd` 的 `FIELD_SPEED`），"自动重复选卡"落盘后下次进关生效。
##     「跳过教程关」与「继续冒险时」两行的可见性另见文件头"第 55 轮"那一节。
##
##   "写一份、用两处"是有意的：设置项一旦有两份实现，迟早出现"暂停里调了音量、
##   主菜单里显示的却是另一个值"。
##
## ── 分类页签（第 38 轮）──────────────────────────────────────
##   设置项越加越多（第 37 轮电脑上已 12 行），一屏竖排会把面板撑到几乎占满画布高度。
##   第 38 轮把设置按类别拆成几页（音频 / 视频 / 游戏 / 辅助功能），一次只显示一页。
##   页签的建法与切换见 `_add_page()` / `_select_tab()`，分类清单见 `TAB_*` 常量。
##
## ── 第 55 轮起，游戏页有两行是**条件可见**的（业主要求"隐藏(并禁用)"）─────
##   * 「跳过教程关」：**正式冒险已解锁**（`set_tutorial_resolved(true)`）或暂停模式
##     -> 整行不建。跳过是单向门，没有"反跳过"；解锁之后再给一个"跳过"按钮没有意义。
##   * 「继续冒险时」：**正式冒险还没解锁** -> 整行不建。进选关界面这条路还没开通，
##     给玩家一个改了没用的设置没有意义。
##   判据统一由调用方在 `open()` **之前**调 `set_tutorial_resolved()` 设好
##   （`scenes/main.gd` 两处 + `ui/game_flow_ui.gd` 暂停一处）。
##   ⚠ "恢复默认"也要守这条：`_fields_of_groups()` 会把没建出来的行一并剔除，
##      免得把玩家看不见的设置悄悄改掉（与难度的第 46 轮规则同一套做法）。
##
## ── 设置项从哪来、改了往哪去 ────────────────────────────────
##   面板**只读写 `core/game_settings.gd`**，自己不落盘（落盘是玩家档案的事，
##   只有 `scenes/main.gd` / `gameplay/battle/battle.gd` 知道档案在哪）。
##   每次改动都会发 `changed(field)`，调用方据此"立刻应用 + 存进档案"。
##
## ── 为什么用引擎控件（滑块/下拉/开关）而不是继续手绘 ─────────
##   见 `ui/ui_theme.gd` 的文件头：滑块要"0~100 的任意整数"、下拉要键盘可选，
##   手绘这些属于重复造轮子。面板底板与标题仍然是手绘的。
##
## 实现约定：不使用 class_name，一律通过
##   const SettingsPanel = preload("res://ui/settings_panel.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
const TextMetrics = preload("res://core/text_metrics.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const UiTheme = preload("res://ui/ui_theme.gd")
const GameSettings = preload("res://core/game_settings.gd")
const Difficulty = preload("res://core/difficulty.gd")
## 语言清单与"语言自称"的翻译键（第 39 轮）
const Locales = preload("res://core/locales.gd")
## 内测模式总开关（第 55 轮：调试开关只在 `ENABLED = true` 时出现）
const BetaMode = preload("res://core/beta_mode.gd")
## 警告文本的 `\n` / `\\` 转义（第 40 轮）
const TextEscapes = preload("res://core/text_escapes.gd")
## 左列卡牌（"界面缩放过大会不会把卡牌切出屏幕"要量它的占地，第 40 轮）
const SeedPack = preload("res://ui/seed_pack.gd")

## 某个设置变了（参数是字段名，见下面的 `FIELD_*`）
signal changed(field: StringName)
## 面板上的"动作按钮"被按了（暂停模式：重玩 / 保存并退出 / 回到游戏；菜单模式：关闭）
signal action_requested(action: StringName)

## 面板模式
const MODE_MENU := 0
const MODE_PAUSE := 1

## 动作
const ACTION_CLOSE := &"close"
const ACTION_RESUME := &"resume"
const ACTION_RESTART := &"restart"
const ACTION_SAVE_QUIT := &"save_quit"

## 字段名（与 `GameSettings` 的键同名，方便调用方直接转发）
const FIELD_MUSIC := &"music_volume"
const FIELD_MUSIC_ENABLED := &"music_enabled"
const FIELD_SFX := &"sfx_volume"
const FIELD_SFX_ENABLED := &"sfx_enabled"
const FIELD_GUI_SCALE := &"gui_scale_percent"
const FIELD_WORLD_ZOOM := &"world_zoom"
## 语言（第 39 轮）。⚠ 面板**不直接写**这个字段：它调 `GameSettings.set_language()`
## （唯一入口，见 `_on_language_selected()`），这里只用来通知调用方"界面要重建"。
const FIELD_LANGUAGE := &"language"
const FIELD_WINDOW_RESOLUTION := &"window_resolution"
const FIELD_WINDOW_MODE := &"window_mode"
const FIELD_SHOW_HEALTH := &"show_health"
const FIELD_SHOW_DAMAGE := &"show_damage_numbers"
const FIELD_SHOW_COOLDOWN := &"show_card_cooldown"
## **按键提示**（第 59 轮）：辅助功能页的一个开关
##
## ⚠ **第 64 轮起它只是"快捷键三态"的兼容入口**（新界面不再有这个开关）——
##   业主要一个能同时管"隐藏"与"禁用"的**下拉菜单**，布尔开关做不到。
##   保留它是为了让**老存档**读得进来（见 `core/game_settings.gd::from_dict()`）。
const FIELD_SHOW_KEY_HINTS := &"show_key_hints"
## **快捷键**（第 64 轮）：辅助功能页的一个**下拉框**，三态。
## 底层是 `GameSettings.key_hints_mode`（int，0/1/2）。
const FIELD_KEY_HINTS_MODE := &"key_hints_mode"
## **允许拖曳操作**（第 64 轮）：辅助功能页的一个**下拉框**，缺省开。
## 底层是 `GameSettings.allow_drag_operations`（bool），下拉里用 1/0 承载
## （与"继续冒险"那一行同一套写法，见 `_apply_choice_value()`）。
const FIELD_ALLOW_DRAG := &"allow_drag_operations"
const FIELD_DIFFICULTY := &"global_difficulty"
const FIELD_CONTINUE_TO_SELECT := &"continue_goes_to_level_select"
## **自动重复上一次的选卡**（第 42 轮）：游戏页里的一个开关，缺省开
const FIELD_REPEAT_SEED_SELECTION := &"repeat_last_seed_selection"
## **跳过教程关**（第 54 轮）：游戏页里的一个**按钮**（第 55 轮从开关改成按钮：
## 点它弹二次确认，见 `_show_skip_tutorial_confirm()`），**只有主菜单模式建这一行**
## （暂停时不建 = 隐藏且不可改，与难度同一套做法；生效落点是档案字段）。
## 教程关一旦被跳过 / 通关，`scenes/main.gd` 会调 `set_tutorial_resolved(true)`，
## 这一行**整行消失**（第 55 轮：隐藏且禁用，见那里的说明）。
const FIELD_SKIP_TUTORIAL := &"skip_tutorial"
## ⚠ **第 57 轮起设置面板里不再有「调试：快速档案操作」**（业主要求把它移到存档管理页面）。
## 因此这个字段常量**只留作历史对照**，设置面板**不再建那一行**；
## 真正读写它的地方是 `ui/profile_panel.gd`（存档管理页面）。
const FIELD_DEBUG_QUICK_PROFILE := &"debug_quick_profile"
## **倍速按钮（`>>`）的倍速**（第 40 轮）
const FIELD_SPEED := &"speed_up_multiplier"
## **"恢复默认"专用**（第 40 轮）：它一次会改动很多字段（界面缩放 / 画面倍数 / 窗口模式 /
## 语言……），逐个发信号会让调用方"应用一半、界面还是旧的"。因此发这**一个**信号，
## 调用方收到后走一遍 `GameSettings.apply_all()` + 重建界面即可。
const FIELD_RESET := &"reset"

## ── 分类页签（第 38 轮）──────────────────────────────────────
##
## 设置项越加越多（第 37 轮电脑上已 12 行），一屏竖排会把面板撑到几乎占满画布高度
## （266 / 270）。第 38 轮把设置项按类别拆成**几页**，一次只显示一页 —— 面板因此
## 能明显变矮，玩家也更容易找。
##
## 分类（业主第 38 轮给的清单）：
##   * `TAB_AUDIO`   音频选项（音乐音量、音效音量）；
##   * `TAB_VIDEO`   视频选项（用户界面缩放、游戏画面缩放、窗口分辨率、全屏模式、语言）；
##   * `TAB_GAME`    游戏选项（难度、继续冒险时进入选关、**倍速按钮的倍速**（第 40 轮））
##                   —— **两种模式都有**（第 46 轮）；其中**难度只有主菜单模式显示**
##                     （暂停时改难度对本局无效，因此在暂停界面里隐藏且不可改）；
##                     「跳过教程关」（第 55 轮起是按钮 + 二次确认）只有主菜单模式显示、
##                     且正式冒险解锁后整行消失；「继续冒险时」在正式冒险**未**解锁时
##                     整行不建。
## ⚠ **第 57 轮：「调试：快速档案操作」已从设置面板移走** ——
##   它现在住在**存档管理页面**（`ui/profile_panel.gd`），业主要求
##   *"从设置项中移除。改为在存档管理页面里新建一个调试开关"*。
##   * `TAB_ACCESS`  辅助功能（生命值显示、伤害显示、植物卡冷却显示 + 隐藏功能提示）。
const TAB_AUDIO := 0
const TAB_VIDEO := 1
const TAB_GAME := 2
const TAB_ACCESS := 3

## 页签 -> `GameSettings` 的分组（第 40 轮："恢复默认"按页恢复要用它）。
##
## ⚠ 视频页 = 显示 + 语言两组：语言那一行确实在这一页里，
##   而隐藏功能要恢复的"显示设置"**不含**语言（见 `GameSettings.GROUP_DISPLAY` 的说明）。
const TAB_GROUPS := {
	TAB_AUDIO: [GameSettings.GROUP_AUDIO],
	TAB_VIDEO: [GameSettings.GROUP_DISPLAY, GameSettings.GROUP_LANGUAGE],
	TAB_GAME: [GameSettings.GROUP_GAME],
	TAB_ACCESS: [GameSettings.GROUP_ACCESS],
}

## ── 布局（虚拟像素）──────────────────────────────────────────
##
## ⚠ 下面的数值都是**设计像素**（= "用户界面缩放 100%" 时的值）。
##   真正渲染时整体乘 `ScreenUiLayer.scale_of(_screen_ui)`（见 `_k()`）——
##   第 39 轮业主的要求：GUI 缩放要缩放**所有** GUI，而不只是文字。
##
## 尺寸按**最高的那一页**定：视频页（电脑）有 5 行（用户界面缩放 / 游戏画面缩放 /
## 窗口分辨率 / 全屏模式 / **语言**），是各页里最多的。
##   页签栏(17) + 视频页 5 行(5×17 + 4×2 = 93) + 动作行(20) + 行距(2×2) = 134；
##   再加标题 18、上下留白 16 -> 168 ≤ 178（10 像素余量）。
##
## ── 第 39 轮：面板改成**更接近黄金比例**的形状（业主的要求）──────
##   * 旧值 `336×158` = 2.13（又扁又宽）；
##   * 新值 `288×178` = **1.618 ≈ 黄金比例**（加高 20、收窄 48）。
const PANEL_SIZE := Vector2(288.0, 178.0)
const PADDING := 8.0
const TITLE_HEIGHT := 18.0
## 左边那列"设置名"的宽度（右列是控件）
const LABEL_WIDTH := 104.0
const ROW_HEIGHT := 17.0
## ── 第 59 轮：下拉框的**宽度分组** ──────────────────────────
##
## 业主要求：*"同一类菜单设置项中的所有下拉菜单框的长度都是取给定值和最长值之间的最大值"*。
## "同一类"= **同一页**（视频页的几个显示类下拉框 / 游戏页的几个行为类下拉框）。
const GROUP_CHOICE_VIDEO := "video"
const GROUP_CHOICE_GAME := "game"
## 第 64 轮：辅助功能页的下拉框分组（目前只有"允许拖曳操作"一个，
##   但按第 59 轮的规矩登记进分组，将来这一页再加下拉框时宽度自动一致）
const GROUP_CHOICE_ACCESS := "access"

## **下拉框的缺省宽度**（第 59 轮：宽度自适应的下限）
##
## 业主要求：*"在任何语言中，同一类菜单设置项中的所有下拉菜单框的长度都是取
## 给定值和最长值之间的最大值"* —— 这个"给定值"就是它。
const CHOICE_WIDTH := 110.0
const ROW_SEPARATION := 2.0

## "继续冒险"行为下拉的取值：0 = 直接游玩下一关（默认），1 = 进入选关界面。
## 第 38 轮从"开关"改成"下拉"（业主的要求），底层仍是 `continue_goes_to_level_select`。
const CONTINUE_OPTIONS: Array[int] = [0, 1]

## "允许拖曳操作"下拉的取值（第 64 轮）：1 = 允许（缺省），0 = 禁用。
## ⚠ 业主要的是**下拉菜单框**而不是开关，因此这里不用 `CheckButton`，
##   底层仍是 bool（见 `_apply_choice_value()`）。
const DRAG_OPTIONS: Array[int] = [1, 0]
## **快捷键三态**（第 64 轮）的三个取值。
##
## ⚠ 顺序 = 显示的顺序，**不要改**：
##   0 = 显示且启用（缺省）/ 1 = 隐藏但启用 / 2 = 隐藏且禁用。
##   取值与 `core/game_settings.gd` 的 `KEY_HINTS_*` 常量一一对应。
const KEY_HINTS_OPTIONS: Array[int] = [
	GameSettings.KEY_HINTS_SHOW_ENABLED,
	GameSettings.KEY_HINTS_HIDE_ENABLED,
	GameSettings.KEY_HINTS_HIDE_DISABLED,
]

## 颜色（与手绘那套一致；面板底板用 UiTheme 的同名常量）
const COLOR_SCRIM := Color(0, 0, 0, 0.62)
const COLOR_BORDER := UiTheme.COLOR_PANEL_BORDER
const COLOR_TITLE := Color(1.0, 0.97, 0.55, 1.0)
const COLOR_VALUE := Color(0.72, 0.75, 0.80, 1.0)

var _screen_ui = null
var _mode: int = MODE_MENU
var _open: bool = false
## 要不要自己画全屏遮罩。
##
## ⚠ 暂停模式下**不要**：那时的面板是挂在 `ui/game_flow_ui.gd` 里面的，而那个界面
##   已经画了一层遮罩与"游戏已暂停"标题 —— 再叠一层会把标题压没、画面也过暗。
##   主菜单模式下它是独立的模态面板，因此自己画遮罩（顺带吃掉"点到面板外面"的点击）。
var _draw_scrim: bool = true
## 正在按程序刷新控件（此时**不要**发 `changed`，否则会与玩家的操作互相打架）
var _refreshing: bool = false
var _theme: Theme = null

var _root_box: VBoxContainer = null
var _title: String = ""

## 每个控件的引用（刷新时用）
var _music_slider: HSlider = null
var _music_check: Button = null
var _music_value: Label = null
var _sfx_slider: HSlider = null
var _sfx_check: Button = null
var _sfx_value: Label = null
var _gui_option: OptionButton = null
var _zoom_option: OptionButton = null
## 语言下拉（第 39 轮）。**两处（主菜单 / 暂停）都有**，因此它建在"视频选项"页
## ——四个页签里只有音频 / 视频 / 辅助功能两处都有，而语言属于显示类设置。
var _language_option: OptionButton = null
## 窗口分辨率（**仅电脑**建这一项，手机上恒为 null）。值列表是**字符串**（"" = 自动）
var _resolution_option: OptionButton = null
var _resolution_options: Array[String] = []
## 全屏模式（**仅电脑**建这一项，手机上恒为 null）
var _window_mode_option: OptionButton = null
var _health_check: Button = null
var _damage_check: Button = null
var _cooldown_check: Button = null
## **按键提示开关**（第 59 轮，辅助功能页）
## **允许拖曳操作下拉**（第 64 轮，辅助功能页；业主要的是下拉框而不是开关）
var _drag_option: OptionButton = null
## **快捷键三态**的下拉框（第 64 轮）
var _key_hints_option: OptionButton = null
var _difficulty_option: OptionButton = null
## "继续冒险"行为下拉（第 38 轮：从开关改成下拉，见 `ui.settings.continue_to_select`）
var _continue_option: OptionButton = null
## **自动重复上一次的选卡**（第 42 轮）：游戏页里的一个开关
var _repeat_seed_check: Button = null
## **跳过教程关**（第 54 轮）：游戏页里的一个**按钮**，**只有主菜单模式建**。
## 它决定"从哪一关开始冒险"，属于流程决定而非本局设置（与难度同理——暂停时不建）。
## 第 55 轮起：正式冒险一旦解锁（`_tutorial_resolved`），这一行**整行不建**
## （业主要求"隐藏(并禁用)"）—— 跳过是单向门，没有"反跳过"这件事。
var _skip_tutorial_button: Button = null
## **调试：快速档案操作**（第 55 轮）：游戏页里的开关，仅内测版 + 主菜单模式才建
##
## ── 第 59 轮：下拉框的**宽度自适应** ───────────────────────────
##
## 业主要求：*"设置界面的选项卡的下拉菜单框在英文下长短不一。应当让其自适应为：
## 在任何语言中，同一类菜单设置项中的所有下拉菜单框的长度都是取给定值和最长值之间的
## 最大值，从而使其在规定右对齐的基础上，左边也可以自然地对齐。"*
##
## 做法：建行时把每个下拉框登记进 `_choice_groups`（页 id -> 该页的下拉框列表），
## 全部建完之后按页算一次统一宽度（= max(缺省宽度, 该页最长选项文字的宽度)），
## 再写回每个下拉框的 `custom_minimum_size`。
##
## ⚠ **"最长"要按当前语言量**（英文的 "Borderless (Recommended)" 明显比中文长）——
##   所以每次重建页面都要重量一次（语言变了也要重算）。
var _choice_groups: Dictionary = {}
var _debug_quick_profile_check: Button = null
var _tutorial_resolved: bool = false

## ── 分类页签（第 38 轮）──────────────────────────────────────
## `_tab_ids` / `_page_boxes` / `_tab_buttons` **同一个下标对应同一页**；
## 页签 id 只有 `TAB_*` 四种，因此两种模式下数组长度都是 4（第 46 轮起暂停也有游戏页）。
var _tab_bar: HBoxContainer = null
var _pages: VBoxContainer = null
var _tab_ids: Array[int] = []
var _tab_buttons: Array[Button] = []
var _page_boxes: Array[VBoxContainer] = []
## 当前选中的页签 id（重建时尽量保留，见 `_select_tab_if_available()`）
var _active_tab: int = TAB_AUDIO

## 已经"提交"（应用 + 落盘）的画面倍数。玩家把一个**可能显得过小**的倍数选进来时，
## 先弹小框问"确认变动 / 撤销变动"；撤销就是回到这个值。
var _world_zoom_committed: int = 0
## 同上，界面缩放（第 40 轮：过大 / 过小都要确认）
var _gui_scale_committed: int = 100
## 倍速滑块的当前值显示（第 40 轮）
var _speed_slider: HSlider = null
var _speed_value: Label = null

## ── 窗口分辨率：拖动窗口边框 -> 记为"自定义"的检测（第 37 轮）──────────
## `_known_window_size` = 上一次**已知**的窗口尺寸（打开面板时先记下，
## 之后只有真的被玩家改大改小才算"自定义"，否则一开面板就会把"自动"覆盖掉）；
## `_resize_pending` + `_resize_settle` 是"等拖拽停下来再提交"的防抖。
const WINDOW_RESIZE_SETTLE_FRAMES := 12
var _known_window_size: Vector2i = Vector2i.ZERO
var _resize_pending: Vector2i = Vector2i.ZERO
var _resize_settle: int = 0

## ── 面板内的小提示框 / 小确认框（第 37 轮）─────────────────────
##
## 本工程的界面全是手绘，没有系统对话框，因此这些事都做成面板内的一个覆盖层：
##   * `POPUP_NOTICE`：只告知（一个"确定"）—— 画面倍数超过设备上限、已自动夹取；
##   * `POPUP_CONFIRM`：要玩家决定（"确认变动" / "撤销变动"，或"恢复默认"的三选一）；
##   * `POPUP_COUNTDOWN`（第 40 轮）：**确认按钮自己带倒计时**，时间到自动确认
##     —— 隐藏功能（长按标题 5 秒）用它，因为那时界面可能已经被切到屏幕外。
const POPUP_NOTICE := 1
const POPUP_CONFIRM := 2
const POPUP_COUNTDOWN := 3
## 小框背后再压一层遮罩（比面板的 `COLOR_SCRIM` 更深），让底下的设置行"退后"
const POPUP_SCRIM := Color(0, 0, 0, 0.45)
var _popup: Control = null
## 小框的**底板与文字**画在这里。
## ⚠ 必须是**后加入的子节点**：面板自己的 `_draw()` 画在所有子控件**之下**，
##   直接画在面板上会被下面那一堆设置行盖住（第 37 轮踩过）。
var _popup_frame: Control = null
var _popup_kind: int = 0
var _popup_message: String = ""
var _popup_lines: Array[String] = []
var _popup_buttons: Array = []
## 待确认的一次"选择"：`{"field": StringName, "value": int, "previous": int}`
##
## ⚠ 第 38 轮的教训：`_open_popup()` 开头会调 `_close_popup()`，而后者清空本字典 ——
##   因此**必须先弹框、后写 pending**（旧顺序让"确认/撤销"拿到空值）。
var _pending_choice: Dictionary = {}

## ── 隐藏功能：长按标题 5 秒（第 40 轮业主的要求）─────────────────
##
## 用途（业主原话）：*"为了防止玩家把某些组件改的过大，导致确认修改的功能超出屏幕/
## 可点击范围"* —— 界面被切到屏幕外时，玩家还有一条"把显示设置恢复默认"的路。
##
## `_title_hold_ms` < 0 = 没在长按；>= 0 = 已经按住的毫秒数。
const TITLE_HOLD_MS := 5000.0
## 倒计时确认框自己等多久（业主："如果玩家 5 秒钟都没有操作，那么游戏自动确认"）
const COUNTDOWN_MS := 5000.0
var _title_hold_ms: float = -1.0
## 倒计时确认框：剩余毫秒 + 到点要做的事
var _popup_countdown_ms: float = 0.0
var _popup_countdown_action: Callable = Callable()
## 倒计时按钮的文字模板键（`%d` = 剩余秒数，向上取整）
var _popup_countdown_key: String = "ui.settings.countdown"

## 标题栏右侧那个"恢复默认"小按钮（第 40 轮）
var _reset_button: Button = null
## 辅助功能页里的"隐藏功能提示"文字（第 40 轮）—— 预先折行好的多行文本
var _hidden_hint_control: Control = null
var _hidden_hint_lines: Array[String] = []


## 必须在 add_child() 之前调用
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	# 只有面板打开时才需要每帧查"窗口有没有被拖动"（见 `_process`）
	set_process(false)
	_rebuild_theme()
	_layout()
	get_viewport().size_changed.connect(_layout)


func is_open() -> bool:
	return _open


func mode() -> int:
	return _mode


## **教程关已经被跳过 / 通关了吗**（第 54 轮；由调用方在打开面板前调）。
##
## 第 55 轮起它同时是**两行的可见性开关**（业主要求"隐藏(并禁用)"）：
##   * `true`（正式冒险已解锁）-> 「跳过教程关」那一行**整行不建**；
##   * `false`（还没解锁）     -> 「继续冒险时」那一行**整行不建**
##     （进选关界面这条路还没开通，给玩家一个改了没用的设置没有意义）。
##
## 因此本函数在面板已打开时若发现值变了，会**重建整棵行树**（`rebuild_for_scale()`）。
func set_tutorial_resolved(value: bool) -> void:
	if value == _tutorial_resolved:
		return
	_tutorial_resolved = value
	if _open:
		rebuild_for_scale()


# ---------------------------------------------------------------------------
# 打开 / 关闭
# ---------------------------------------------------------------------------

## 打开面板。`mode` 决定要不要显示暂停界面的那三个按钮。
func open(panel_mode: int) -> void:
	_mode = panel_mode
	# 暂停模式挂在 `game_flow_ui` 里面，遮罩由那一层画（见 `_draw_scrim` 的说明）
	_draw_scrim = _mode != MODE_PAUSE
	_title = tr("ui.settings.title")
	_close_popup()
	_title_hold_ms = -1.0
	_build_rows()
	refresh_from_settings()
	# 记下"当前的窗口尺寸"，之后只有真的被改大改小才算"自定义"（见 `_process`）
	_known_window_size = _current_window_size()
	_resize_pending = _known_window_size
	_resize_settle = 0
	set_process(true)
	_open = true
	visible = true
	_layout()
	queue_redraw()


func close_panel() -> void:
	_close_popup()
	_title_hold_ms = -1.0
	set_process(false)
	_open = false
	visible = false
	queue_redraw()


## **界面缩放 / 语言变了之后**重新造主题并按新文案重建（由调用方在设置变化后调用）。
##
## ⚠ 第 40 轮修的一个真问题：标题（"常规设置"）原来只在 `open()` 里读一次 `tr()`，
##   于是**换语言之后标题还是旧语言**（业主第 40 轮报的"标题没有被立即更改"）。
##   现在标题也在这里重新读。
func rebuild_for_scale() -> void:
	_title = tr("ui.settings.title")
	_rebuild_theme()
	if _open:
		_build_rows()
		refresh_from_settings()
		_layout()
		queue_redraw()


func _rebuild_theme() -> void:
	var base := ScreenUiLayer.FONT_SIZE_BODY
	# ⚠ 显式标类型：三元表达式的另一支走的是无类型引用（`_screen_ui`），
	#   本工程把"从 Variant 推断类型"当作错误
	var size: int = base if _screen_ui == null else _screen_ui.font_size(base)
	# 主题里的圆角与内边距也跟着 GUI 缩放走（否则按钮变大了、圆角还是 2 像素）
	_theme = UiTheme.build(size, _k())
	_apply_theme()


## **用户界面缩放倍率**（本面板所有几何量的唯一倍率来源，见 `ScreenUiLayer.scale_of()`）
func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _apply_theme() -> void:
	if _theme != null:
		theme = _theme


# ---------------------------------------------------------------------------
# 建行
# ---------------------------------------------------------------------------

func _build_rows() -> void:
	if _root_box != null:
		_root_box.queue_free()
		_root_box = null
	# ⚠ "恢复默认"按钮挂在**面板**上（不在 `_root_box` 里），因此不会跟着上面那行被释放 ——
	#   不显式释放就会每重建一次多一个按钮（叠在同一个位置，点一下触发好几次）。
	if _reset_button != null:
		_reset_button.queue_free()
		_reset_button = null
	_clear_refs()
	# 第 59 轮：下拉框的宽度分组是**每次重建页面重新登记**的
	# （语言变了要重量一次，见 `_apply_choice_group_widths()`）。
	_choice_groups.clear()
	var k := _k()
	_root_box = VBoxContainer.new()
	_root_box.name = "Rows"
	_root_box.add_theme_constant_override("separation", int(round(ROW_SEPARATION * k)))
	add_child(_root_box)
	_apply_theme()

	# 页签栏
	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "Tabs"
	_tab_bar.add_theme_constant_override("separation", maxi(1, int(round(2.0 * k))))
	_tab_bar.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
	_root_box.add_child(_tab_bar)

	# 页容器（只显示当前那一页）
	_pages = VBoxContainer.new()
	_pages.name = "Pages"
	_pages.add_theme_constant_override("separation", int(round(ROW_SEPARATION * k)))
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_box.add_child(_pages)

	# ── 音频页 ────────────────────────────────────────────
	var audio := _add_page(TAB_AUDIO, "ui.settings.tab.audio")
	_add_volume_row(audio, &"music", "ui.settings.music")
	_add_volume_row(audio, &"sfx", "ui.settings.sfx")

	# ── 视频页 ────────────────────────────────────────────
	var video := _add_page(TAB_VIDEO, "ui.settings.tab.video")
	_gui_option = _add_choice_row(video, "ui.settings.gui_scale", GameSettings.GUI_SCALE_OPTIONS,
		func(value: int): _on_gui_scale_selected(value), func(value: int) -> String:
			return "%d%%" % value, GROUP_CHOICE_VIDEO)
	_zoom_option = _add_choice_row(video, "ui.settings.world_zoom", GameSettings.WORLD_ZOOM_OPTIONS,
		func(value: int): _on_world_zoom_selected(value), func(value: int) -> String:
			return _world_zoom_label(value), GROUP_CHOICE_VIDEO)
	# ⚠ **仅电脑**：手机没有"关 / 无边框 / 独占全屏"这三态，也不谈窗口尺寸，不建这两行
	if GameSettings.is_desktop():
		_resolution_option = _add_resolution_row(video, GROUP_CHOICE_VIDEO)
		_window_mode_option = _add_choice_row(video, "ui.settings.window_mode",
			GameSettings.WINDOW_MODE_OPTIONS,
			func(value: int): _on_window_mode_selected(value),
			func(value: int) -> String: return _window_mode_label(value), GROUP_CHOICE_VIDEO)
	# **语言**（第 39 轮）：选项文字是"语言自称"（简体中文 / English），
	# 于是看不懂当前语言的玩家也认得出自己的那一项。
	_language_option = _add_choice_row(video, "ui.settings.language", _language_options(),
		func(value: int): _on_language_selected(value),
		func(value: int) -> String: return _language_label(value), GROUP_CHOICE_VIDEO)

	# ── 游戏选项页（**两种模式都有**，第 46 轮）─────────────────
	var game := _add_page(TAB_GAME, "ui.settings.tab.game")
	# ⚠ **难度只在主菜单模式建这一行**（业主第 46 轮）：局中途改难度对本局无效，
	#   因此暂停界面里它**被隐藏、也改不了**（`_difficulty_option` 保持 null）。
	# ⚠ 第 40 轮修：难度原来用 `Difficulty.describe()`（返回 `easy`/`normal`/`hard`
	#   这种**英文记号**，那是给调试读数用的），于是中文界面里显示 `normal`。
	#   现在走 `display_name()`（国际化键 `ui.difficulty.*`）。
	if _mode == MODE_MENU:
		_difficulty_option = _add_choice_row(game, "ui.settings.difficulty", _difficulty_options(),
			func(value: int): _emit(FIELD_DIFFICULTY), func(value: int) -> String:
				return Difficulty.display_name(Difficulty.ALL[clampi(value, 0, 2)]),
			GROUP_CHOICE_GAME)
	# **"继续冒险时"**（第 55 轮起条件可见）：正式冒险**还没解锁**时这一行**整行不建**
	# （业主要求"隐藏(并禁用)"）—— 进选关界面这条路还没开通（选关界面要求正式冒险已解锁，
	# 见设计文档 11.14），给玩家一个改了没用的设置没有意义。已解锁
	# （`_tutorial_resolved`）时才建，两种模式都建、暂停时也可改（落盘后下次进关生效）。
	if _tutorial_resolved:
		_continue_option = _add_choice_row(game, "ui.settings.continue_to_select",
			CONTINUE_OPTIONS,
			func(value: int): _emit(FIELD_CONTINUE_TO_SELECT),
			func(value: int) -> String: return _continue_label(value), GROUP_CHOICE_GAME)
	# **自动重复上一次的选卡**（第 42 轮业主新增，缺省开）：
	# 放在游戏页（与难度、继续冒险、倍速同一页），因为它是"进关行为的偏好"。
	_repeat_seed_check = _add_toggle_row(game, "ui.settings.repeat_seed_selection",
		FIELD_REPEAT_SEED_SELECTION)
	# **跳过教程关**（第 54 轮；第 55 轮改成按钮 + 条件可见）：
	# 与难度一样**只在主菜单模式建**（暂停时不建 = 隐藏且不可改）—— 它决定
	# "从哪一关开始冒险"，属于流程决定而非本局设置；正式冒险一旦解锁
	# （`_tutorial_resolved`）这一行同样**整行不建**（跳过是单向门，没有"反跳过"）。
	# 第 55 轮起它不再是开关而是**按钮**：点它弹二次确认（见
	# `_show_skip_tutorial_confirm()`），避免"手滑打开、还不知道发生了什么"。
	if _mode == MODE_MENU and not _tutorial_resolved:
		_skip_tutorial_button = _add_button_row(game, "ui.settings.skip_tutorial",
			"ui.settings.skip_tutorial.button",
			Callable(self, "_show_skip_tutorial_confirm"))
	# **倍速按钮的倍速**（第 40 轮业主新增）：固定刻度的滑块
	_speed_slider = _add_speed_row(game)

	# ── 辅助功能页 ────────────────────────────────────────
	var access := _add_page(TAB_ACCESS, "ui.settings.tab.access")
	_health_check = _add_toggle_row(access, "ui.settings.show_health", FIELD_SHOW_HEALTH)
	_damage_check = _add_toggle_row(access, "ui.settings.show_damage", FIELD_SHOW_DAMAGE)
	_cooldown_check = _add_toggle_row(access, "ui.settings.show_cooldown", FIELD_SHOW_COOLDOWN)
	# **快捷键**（第 64 轮）：业主要的是**下拉菜单框**，三个选项 ——
	#   "显示且启用"（缺省）/ "隐藏但启用" / "隐藏且禁用"。
	# ⚠ 它**取代**了第 59 轮那个布尔开关「显示按键提示」——
	#   旧开关只能管"显示"、管不了"禁用"，而业主要的是这两件事**分开**可控。
	#   （旧开关的字段仍留在设置文件里，只为让老存档读得进来。）
	_key_hints_option = _add_choice_row(access, "ui.settings.key_hints", KEY_HINTS_OPTIONS,
		func(value: int): _emit(FIELD_KEY_HINTS_MODE),
		func(value: int) -> String: return _key_hints_label(value), GROUP_CHOICE_ACCESS)
	# **允许拖曳操作**（第 64 轮）：业主要的是**下拉菜单框**（不是开关），
	# 缺省"开"，关掉之后关卡内只能用"点选拿起 -> 点目的地"。
	# 放在辅助功能页：它关掉的是**一种操作方式**（与"按键提示""显示生命值"
	# 同一类"给玩法加/减东西"的开关），而不是画面表现。
	_drag_option = _add_choice_row(access, "ui.settings.allow_drag", DRAG_OPTIONS,
		func(value: int): _emit(FIELD_ALLOW_DRAG),
		func(value: int) -> String: return _drag_label(value), GROUP_CHOICE_ACCESS)
	# ⚠⚠ **第 64 轮：业主要把这段提示字样删去** ——
	#   *"设置界面中，辅助功能下面的提示字样应当被删去（把相关代码注释掉，
	#   不要直接把相关代码彻底删除）。"*
	#   原文（业主第 40 轮）："在合适的位置，通过警告文本将这个隐藏功能告诉玩家"。
	#   ⚠ **按业主要求注释掉、不删除** —— `_add_hidden_hint()` 与它的翻译键
	#     `ui.settings.hidden_hint` 都**原样保留**，将来想恢复只要去掉注释。
	#   ⚠ 同时注释掉的还有 `_add_page(TAB_ACCESS, ...)` 之后那次 `_apply_choice_group_widths()`
	#     的分组登记不受影响（本函数不建任何下拉框，见 `_register_choice_group()`）。
	#_add_hidden_hint(access)

	# 标题栏右侧的"恢复默认"小按钮（第 40 轮）：放在标题那一行，**不占设置行的高度**
	# （面板高度是按最高的那一页算的，多加一行会把面板撑高、把缩放的可用上限压低）。
	_add_reset_button()

	# 动作行（固定在底部）
	if _mode == MODE_MENU:
		_add_action_row([["ui.settings.close", ACTION_CLOSE, false]])
	else:
		_add_action_row([
			["ui.pause.save_quit", ACTION_SAVE_QUIT, false],
			["ui.pause.restart", ACTION_RESTART, false],
			["ui.pause.resume", ACTION_RESUME, true],
		])

	# ⚠ 第 59 轮：**所有行都建完之后**再算下拉框的统一宽度
	#   （必须等全部登记完 —— 分组宽度是"该组里最长的那个"决定的）。
	_apply_choice_group_widths()

	_select_tab_if_available(_active_tab)


## 建一页（一个页签按钮 + 一个页容器），返回该页容器。行控件要加进返回的页里。
func _add_page(tab_id: int, label_key: String) -> VBoxContainer:
	var k := _k()
	var page := VBoxContainer.new()
	page.name = "Page%d" % tab_id
	page.add_theme_constant_override("separation", int(round(ROW_SEPARATION * k)))
	page.visible = false
	_pages.add_child(page)
	_page_boxes.append(page)
	_tab_ids.append(tab_id)

	var button := Button.new()
	button.text = tr(label_key)
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var index := _tab_buttons.size()
	button.pressed.connect(func(): _select_tab(index))
	_tab_bar.add_child(button)
	_tab_buttons.append(button)
	return page


## 切到第 `index` 个页签（`index` 是数组下标，不是 `TAB_*`）
func _select_tab(index: int) -> void:
	if index < 0 or index >= _page_boxes.size():
		return
	_active_tab = _tab_ids[index]
	for i in _page_boxes.size():
		var active := i == index
		_page_boxes[i].visible = active
		var button: Button = _tab_buttons[i]
		button.button_pressed = active
		button.theme_type_variation = &"AccentButton" if active else &""
	_layout()


## 切到某个 `TAB_*`；它不存在时退回第一页（两种模式四个页签都在，实际退不到）
func _select_tab_if_available(tab_id: int) -> void:
	var index := _tab_ids.find(tab_id)
	_select_tab(index if index >= 0 else 0)


func _clear_refs() -> void:
	_music_slider = null
	_music_check = null
	_music_value = null
	_sfx_slider = null
	_sfx_check = null
	_sfx_value = null
	_speed_slider = null
	_speed_value = null
	_gui_option = null
	_zoom_option = null
	_language_option = null
	_resolution_option = null
	_resolution_options.clear()
	_window_mode_option = null
	_health_check = null
	_damage_check = null
	_cooldown_check = null
	_key_hints_option = null
	_drag_option = null
	# 隐藏功能提示是**行里的子控件**（跟着 `_root_box` 一起被释放），引用要清掉
	_hidden_hint_control = null
	_hidden_hint_lines.clear()
	_difficulty_option = null
	_continue_option = null
	_repeat_seed_check = null
	_skip_tutorial_button = null
	_debug_quick_profile_check = null
	_tab_bar = null
	_pages = null
	_tab_ids.clear()
	_tab_buttons.clear()
	_page_boxes.clear()


## 「音乐音量 / 音效音量」一行 = 名字 + 滑块 + 数字 + 开关
func _add_volume_row(parent: VBoxContainer, kind: StringName, label_key: String) -> void:
	var k := _k()
	var row := _make_row(parent, label_key)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	# ⚠ 宽度预算（第 40 轮核对）：面板内宽 = 288 − 两侧 8 = **272**。
	#   本行 = 名字 104 + 滑块 104 + 数字 18 + 开关 26 + 3 个间隔 4 = **264 ≤ 272**（8 像素余量）。
	#   （第 39 轮把面板从 336 收窄到 288 时，这一行原来是 104+120+20+26+12 = 282，
	#     会**溢出内宽 10 像素** —— 左右各 5 像素压到面板留白上，不报错、只是难看。）
	slider.custom_minimum_size = Vector2(104.0 * k, ROW_HEIGHT * k - 3.0 * k)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size = Vector2(18.0 * k, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_color_override("font_color", COLOR_VALUE)
	row.add_child(number)
	var check := _make_toggle(row)

	var field: StringName = FIELD_MUSIC if kind == &"music" else FIELD_SFX
	var enabled_field: StringName = FIELD_MUSIC_ENABLED if kind == &"music" else FIELD_SFX_ENABLED
	slider.value_changed.connect(func(value: float):
		if _refreshing:
			return
		if kind == &"music":
			GameSettings.music_volume = int(round(value))
		else:
			GameSettings.sfx_volume = int(round(value))
		_update_volume_text(number, kind)
		_emit(field))
	check.toggled.connect(func(pressed: bool):
		if _refreshing:
			return
		if kind == &"music":
			GameSettings.music_enabled = pressed
		else:
			GameSettings.sfx_enabled = pressed
		_refresh_toggle_look(check)
		_emit(enabled_field))
	if kind == &"music":
		_music_slider = slider
		_music_check = check
		_music_value = number
	else:
		_sfx_slider = slider
		_sfx_check = check
		_sfx_value = number


## **一个"开关"控件**（用 `Button` 的 toggle 模式，而不是 `CheckBox`）。
##
## ── 为什么不用 `CheckBox`（第 33 轮实机截图实测）────────────────
##   引擎默认皮肤里的 CheckBox 带一个 16×16 的勾选图标，**最小高度被顶到 24 像素**；
##   而本工程的画布只有 270 高，十行设置会被它撑得溢出面板底部
##   （实测：VBox 最小高度 242 > 可用 216，"关闭"按钮被切掉一半）。
##   换成"文字按钮（开 / 关）"之后每行只有 17 像素，而且**状态一眼可见**
##   （黄色 = 开，深灰 = 关），比一个小小的勾选框更明确。
func _make_toggle(row: HBoxContainer) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(26.0 * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(button)
	_refresh_toggle_look(button)
	return button


## 把开关按钮的"文字 + 配色"对齐到它当前的按下状态
func _refresh_toggle_look(button: Button) -> void:
	if button == null:
		return
	button.text = tr("ui.settings.on") if button.button_pressed else tr("ui.settings.off")
	button.theme_type_variation = &"AccentButton" if button.button_pressed else &""


## 一个"开关"行
##
## ⚠ 开关**贴右**（与音量行末尾那个开关对齐）：第一版是左对齐的，实机截图里
##   同一列控件忽左忽右，看着像排版坏了。
func _add_toggle_row(parent: VBoxContainer, label_key: String, field: StringName) -> Button:
	var row := _make_row(parent, label_key)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var check := _make_toggle(row)
	check.toggled.connect(func(pressed: bool):
		if _refreshing:
			return
		match field:
			FIELD_SHOW_HEALTH:
				GameSettings.show_health = pressed
			FIELD_SHOW_DAMAGE:
				GameSettings.show_damage_numbers = pressed
			FIELD_SHOW_COOLDOWN:
				GameSettings.show_card_cooldown = pressed
			FIELD_REPEAT_SEED_SELECTION:
				# 第 42 轮：进关时是否自动重复上一次的选卡（缺省开）
				GameSettings.repeat_last_seed_selection = pressed
			FIELD_DEBUG_QUICK_PROFILE:
				# 第 55 轮：内测期"快速档案操作"（档案面板读它决定要不要弹窗）
				GameSettings.debug_quick_profile = pressed
		_refresh_toggle_look(check)
		_emit(field))
	return check


## 一个"按钮"行（第 55 轮：「跳过教程关」从开关改成按钮时新增）。
##
## 为什么「跳过教程关」要是按钮而不是开关：它是一个**一次性、不可撤销**的动作
## （把教程关全部标记为已通关 + 解锁正式冒险），而开关暗示"可以来回切"。
## 按钮 + 二次确认才符合它的语义。
func _add_button_row(parent: VBoxContainer, label_key: String, button_key: String,
		on_pressed: Callable) -> Button:
	var row := _make_row(parent, label_key)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var button := Button.new()
	button.text = tr(button_key)
	button.custom_minimum_size = Vector2(52.0 * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	# ⚠ FOCUS_NONE：本工程的手绘界面没有焦点框这回事；按钮拿了焦点还会把
	#   Enter / 空格吞掉（弹窗的键盘支持就走不到了，见 `_unhandled_key_input()`）。
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	row.add_child(button)
	return button


## 一个"下拉"行。`options` 是**值**列表；`label_of` 把值转成显示文字。
##
## ⚠ 第 59 轮新增参数 `group_id`：**同一组**（= 同一类菜单设置项）的下拉框
##   最后会被调成**同一个宽度**（见 `_apply_choice_group_widths()`）。
##   传空串 = 不参与分组（自己一个宽度）。
func _add_choice_row(parent: VBoxContainer, label_key: String, options: Array,
		on_change: Callable, label_of: Callable, group_id: String = "") -> OptionButton:
	var row := _make_row(parent, label_key)
	# ⚠ **第 57 轮：下拉框也要贴右**（业主：*"设置菜单中的下拉框选项卡也应当和其他按钮
	#   一样是右对齐的"*）。
	#   开关行早就是贴右的（`_add_toggle_row()` 里那个 `SIZE_EXPAND_FILL` 的 spacer），
	#   下拉框行却没有 —— 于是它紧跟在标签后面，与其它行参差不齐。
	#   这里补上**同一个** spacer，两种行就共用同一套对齐规则。
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(CHOICE_WIDTH * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	option.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(option)
	var texts: Array[String] = []
	for index in options.size():
		var value: int = options[index]
		var text := String(label_of.call(value))
		texts.append(text)
		option.add_item(text, index)
	option.item_selected.connect(func(index: int):
		if _refreshing:
			return
		var value: int = options[clampi(index, 0, options.size() - 1)]
		_apply_choice_value(label_key, value)
		# ⚠ 只在这里发一次：`on_change` 就是"通知调用方"的那一步
		#   （早先的写法在这后面又 `_emit()` 了一次，会重复应用+重复落盘）
		on_change.call(value))
	# 第 59 轮：登记进分组（宽度稍后统一算）
	_register_choice_group(group_id, option, texts)
	return option


## **把一个下拉框登记进它的分组**（第 59 轮）。
func _register_choice_group(group_id: String, option: OptionButton, texts: Array) -> void:
	if group_id == "" or option == null:
		return
	if not _choice_groups.has(group_id):
		_choice_groups[group_id] = []
	var list: Array = _choice_groups[group_id]
	list.append({"option": option, "texts": texts})


## **按分组给每个下拉框算统一宽度**（第 59 轮）。
##
## 宽度 = max(`CHOICE_WIDTH`（缺省值）, **该组每一个下拉框自己的最小宽度**,
## 该组里**最长选项文字**的实际宽度 + 内边距)。
##
## ⚠ **按当前语言量**：英文的 "Borderless (Recommended)" 明显比中文的
##   "无边框（推荐）"长 —— 换语言后要重量一次（`_rebuild_pages()` 每次都会调它）。
## ⚠ 宽度取 **max(缺省值, 该组最长选项)**，因此**同一组里的下拉框一样宽** ——
##   右边缘本来就对齐（`SIZE_SHRINK_END`），左边缘于是也自然对齐了。
## ⚠ 换语言后要重量（英文的选项普遍更长）—— `_build_rows()` 每次重建都会重算。
##
## ⚠⚠ **第 64 轮修的真 bug：`custom_minimum_size` 只是"下限"，不是"定死"**
##   （业主实测：*"英文的视频设置界面就存在这个问题"*）。
##   控件的**实际宽度** = `max(custom_minimum_size, 引擎自己算的最小尺寸)`，
##   而引擎那个最小尺寸是按**当前选中项**的文本算的 ——
##   实测英文视频页：`custom_minimum_size` 全是 122，实际宽度却是
##   **122 / 122 / 122 / 126 / 132**（"语言"那一栏最宽），**参差不齐**。
##
##   ⚠ **为什么不能靠"文字宽度 + 固定余量"估算**：引擎的最小尺寸里还含
##   **箭头图标**与**主题 StyleBox 的左右内边距**，那一部分**不是常数**
##   —— 英文语言项 `Simplified Chinese (简体中文)` 的引擎需求比
##   `_choice_text_width()` 多出 **10 像素**，固定余量补不上。
##
##   **修法**：`_option_engine_width()` **实测** —— 临时把下限清零、
##   逐项 `select()` 过去各量一次 `get_combined_minimum_size()`、取最大值、
##   最后把下限与选中项**原样还原**。于是 `needed` >= 每一栏的真实需求，
##   实际宽度才必然相同。
func _apply_choice_group_widths() -> void:
	for group_id in _choice_groups.keys():
		var list: Array = _choice_groups[group_id]
		var needed := CHOICE_WIDTH * _k()
		for entry in list:
			var option: OptionButton = entry["option"]
			if option == null or not is_instance_valid(option):
				continue
			# ① **引擎自己要求多宽**（装下最宽的那一项）
			needed = maxf(needed, _option_engine_width(option))
			# ② **最长选项文字 + 内边距**（兜底：没有主题字体时量不出引擎值）
			#   ⚠ **直接读控件当前的项**（而不是建行时记下的快照）——
			#     "窗口分辨率"那一列的选项是**后来**才装进去的
			#     （`_rebuild_resolution_options()`），快照那时还是空的。
			for index in option.item_count:
				var w := _choice_text_width(option, option.get_item_text(index))
				needed = maxf(needed, w)
		for entry in list:
			var option2: OptionButton = entry["option"]
			if option2 == null or not is_instance_valid(option2):
				continue
			var current := option2.custom_minimum_size.x
			var height := option2.custom_minimum_size.y
			option2.custom_minimum_size = Vector2(maxf(current, needed), height)


## **这一栏装下"最宽的那一项"至少要多少像素**（第 64 轮）。
##
## 做法是**实测**而不是估算：
##   1. 记下当前的下限与选中项；
##   2. 把 `custom_minimum_size.x` 清零 —— 否则量到的是"下限 vs 引擎"的较大者，
##      拿不到引擎自己要求多少；
##   3. **逐项** `select()` 过去各量一次 `get_combined_minimum_size().x`
##      （⚠ `OptionButton.select()` **不发** `item_selected` 信号，
##      因此不会误触发 `_apply_choice_value()` / 落盘）；
##   4. 取最大值，再把下限与选中项**原样还原**。
func _option_engine_width(option: OptionButton) -> float:
	if option == null or not is_instance_valid(option):
		return 0.0
	var saved_custom: float = option.custom_minimum_size.x
	var saved_index: int = option.selected
	var widest := saved_custom
	option.custom_minimum_size.x = 0.0
	for index in option.item_count:
		option.select(index)
		widest = maxf(widest, option.get_combined_minimum_size().x)
	option.select(saved_index)
	option.custom_minimum_size.x = saved_custom
	return widest


## **一段选项文字在某个下拉框里需要多宽**（第 59 轮）。
##
## = 文字本身的宽度 + 下拉框自身的左右内边距（箭头那一块）。
## 用控件的字体量（`OptionButton` 的主题字体），量出来最准。
func _choice_text_width(option: OptionButton, text: String) -> float:
	if option == null or text == "":
		return 0.0
	var font := option.get_theme_font("font")
	if font == null:
		return 0.0
	var font_size := option.get_theme_font_size("font")
	if font_size <= 0:
		# ⚠ 本面板没有 `_fs()`（那是别的面板的助手）；用 `_text_size()` 兜底。
		font_size = _text_size()
	var text_w := 0.0
	for line in text.split("\n"):
		text_w = maxf(text_w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size).x)
	# 左右各留一点余量（箭头 + 内边距）
	return text_w + 12.0 * _k()


## 一行"**倍速按钮的倍速**"（第 40 轮业主新增）。
##
## 业主："使用有固定刻度的滑块：支持 1.25、1.5、1.75、2.0、2.5、3.0、3.5、4.0 倍"。
## 因此滑块是**整数刻度**（0 … 7），值 = `GameSettings.SPEED_OPTIONS[刻度]`，
## 右边那个数字显示实际的倍率（"2.5 倍"）—— 玩家看到的不是刻度号。
##
## ⚠ 它在**游戏选项页**，两种模式都有（第 46 轮起含暂停）：暂停里改它立刻作用于
##   本局（见 `battle.gd` 的 `FIELD_SPEED`，下一帧的推进就用新倍率）。
func _add_speed_row(parent: VBoxContainer) -> HSlider:
	var k := _k()
	var row := _make_row(parent, "ui.settings.speed_up")
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = GameSettings.SPEED_OPTIONS.size() - 1
	slider.step = 1
	slider.allow_greater = false
	slider.allow_lesser = false
	# ⚠ 宽度预算（同 `_add_volume_row()`）：104 + 100 + 44 + 2 个间隔 4 = **256 ≤ 272**
	slider.custom_minimum_size = Vector2(100.0 * k, ROW_HEIGHT * k - 3.0 * k)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size = Vector2(44.0 * k, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_color_override("font_color", COLOR_VALUE)
	row.add_child(number)
	slider.value_changed.connect(func(value: float):
		if _refreshing:
			return
		var index := int(round(value))
		GameSettings.speed_up_multiplier = GameSettings.speed_option_at(index)
		_refresh_speed_text(number)
		_emit(FIELD_SPEED))
	_speed_value = number
	_refresh_speed_text(number)
	return slider


func _refresh_speed_text(label: Label) -> void:
	if label == null:
		return
	# ⚠ 倍率本身是数字，只有"倍"这个单位要翻译（第 40 轮：设置里的文本都要走多语言）。
	#   格式统一成"至少一位小数"（业主列的是 1.25 / 1.5 / 1.75 / 2.0 / 2.5 / 3.0 / 3.5 / 4.0）：
	#   直接用 `str(2.0)` 会得到 "2"，与业主的写法不一致。
	label.text = tr("ui.settings.speed_up.value") % _speed_text(GameSettings.speed_up_multiplier)


## 倍率 -> 显示文字（"1.75" / "2.0"，至少一位小数、最多两位）
func _speed_text(value: float) -> String:
	var text := String.num(value, 2)
	if text.ends_with("0"):
		text = text.substr(0, text.length() - 0)
	return text


## 辅助功能页底部的"隐藏功能"提示（第 40 轮）。
##
## ⚠ 预先自己折行（`_hidden_hint_lines`）再塞进 `Label.text`：`autowrap` 在
##   "容器宽度还没定"时的最小高度不好预测（第 33 轮量控件最小尺寸的教训），
##   而这里必须**确定**地知道它占几行 —— 面板高度是按最高那一页算的。
## ⚠ **第 64 轮起整段不再被调用**（业主要求把辅助功能页下方这段提示字样删去）。
## 调用点在 `_build_rows()` 里，已按业主要求**注释掉**。
## **代码原样保留**，将来要恢复只需去掉两处注释（这里 + 调用点）。
func _add_hidden_hint(parent: VBoxContainer) -> void:
	var k := _k()
	_hidden_hint_lines = _wrap_text(tr("ui.settings.hidden_hint"))
	var control := Control.new()
	control.name = "HiddenHint"
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.custom_minimum_size = Vector2(0.0, float(_hidden_hint_lines.size())
		* (float(_text_size()) + 3.0) * k + 2.0 * k)
	var label := Label.new()
	label.name = "HiddenHintText"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = "\n".join(_hidden_hint_lines)
	label.add_theme_color_override("font_color", COLOR_VALUE)
	label.add_theme_font_size_override("font_size", _text_size())
	label.add_theme_constant_override("outline_size", 0)
	control.add_child(label)
	parent.add_child(control)
	_hidden_hint_control = control


## 标题栏右侧那个"**恢复默认**"小按钮（第 40 轮业主新增）。
##
## ⚠ 位置：标题那一行（不是设置行）。理由是**面板高度**：面板高度按最高的那一页算，
##   多加一行会把面板撑高，而"用户界面缩放"能到多大正好由面板尺寸决定
##   （见 `_max_fit_scale()`）—— 加一行等于把可用的缩放上限压低一档。
func _add_reset_button() -> void:
	var k := _k()
	var button := Button.new()
	button.name = "ResetDefaults"
	button.text = tr("ui.settings.reset")
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, (TITLE_HEIGHT - 4.0) * k)
	button.pressed.connect(_on_reset_pressed)
	add_child(button)
	_reset_button = button
	_place_reset_button()


## 把"恢复默认"按钮摆到标题栏右侧（窗口尺寸变化 / 重建时都要调）
func _place_reset_button() -> void:
	if _reset_button == null:
		return
	var k := _k()
	var rect := _panel_rect()
	var width := 14.0 * k + _reset_button.get_combined_minimum_size().x
	_reset_button.size = Vector2(width, (TITLE_HEIGHT - 4.0) * k)
	_reset_button.position = Vector2(
		roundf(rect.end.x - PADDING * k - width),
		roundf(rect.position.y + (PADDING - 2.0) * k + 2.0 * k))


## 一行"窗口分辨率"（**仅电脑**）。
##
## ⚠ 与普通 `_add_choice_row` 不同：值是**字符串**（`""` = 自动 / `"1280x720"` / 自定义），
##   而且"自定义"这一项是**按当前窗口尺寸现算**的（玩家拖动窗口边框 -> 记成自定义）。
##
## ⚠ **第 58 轮：这里也要补上贴右的 spacer**（业主：*"视频设置中的窗口设置选项的下拉菜单
##   应当和其他下拉菜单一样保持右对齐"*）。第 57 轮只给 `_add_choice_row()` 补了 spacer，
##   而本函数是**另写的一份**建行代码（值是字符串，不能直接用 `_add_choice_row()`），
##   于是"窗口分辨率"这一行被漏掉 —— 它紧跟在标签后面，与其它行参差不齐。
##   现在两处用**同一个** spacer，对齐规则回到一处。
func _add_resolution_row(parent: VBoxContainer, group_id: String = "") -> OptionButton:
	var row := _make_row(parent, "ui.settings.window_resolution")
	# 与 `_add_choice_row()` 同一个 spacer（见上面的说明）
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(CHOICE_WIDTH * _k(), ROW_HEIGHT * _k() - 3.0 * _k())
	option.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(option)
	option.item_selected.connect(func(index: int):
		if _refreshing:
			return
		var value := _resolution_value_at(index)
		_on_window_resolution_selected(value))
	# 第 59 轮：登记进宽度分组（它的选项文字是**字符串**，与整数那套不同，
	# 但"按最长选项定宽"这条规则一样）。
	_register_choice_group(group_id, option, _resolution_option_texts())
	return option


## **窗口分辨率那一列的选项文字**（第 59 轮：给宽度自适应量长度用）。
##
## ⚠ 直接读 `OptionButton` **已经装进去的项**（`get_item_text()`）——
##   而不是从 `_resolution_options` 反推：那一列还有"自动"与"自定义"两项，
##   它们不在 `_resolution_options` 里（那个数组只存分辨率字符串）。
func _resolution_option_texts() -> Array:
	var result: Array = []
	if _resolution_option == null:
		return result
	for index in _resolution_option.item_count:
		result.append(_resolution_option.get_item_text(index))
	return result


## **"用户界面缩放"被玩家选中某一档**（第 40 轮起会警告过大 / 过小）。
##
## 业主第 40 轮的要求：
##   > *"如果用户选择了一个 gui 缩放档位，并且该档位过小，或者过大（会导致设置面板与
##   > 左侧卡牌切出屏幕），应当警告用户（过小和过大是两个不同的警告文本），
##   > 就像玩家把画面缩放调得过小一样。"*
##
## 判据（与"画面缩放"同一套写法，见 `_max_fit_scale()`）：
##   * `目标 > 上限`            -> **过大**（会切出屏幕）-> 确认框；
##   * `目标 × 2 < 上限`        -> **过小**（可能看不清）-> 确认框；
##   * 其余直接生效。
##
## ⚠ 与"画面缩放"的唯一差别：画面倍数的"上限"是**设备上限**（超了就直接夹取），
##   而界面缩放的上限是**屏幕放不下**（不是不可能，只是难看）—— 因此**不夹取**，
##   只警告 + 让玩家自己确认（他可能就是想让界面大一点）。
func _on_gui_scale_selected(value: int) -> void:
	# ⚠ 走到这里时 `_apply_choice_value()` 已经把 `value` 写进 `GameSettings.gui_scale_percent`
	var previous := _gui_scale_committed
	var cap := _max_fit_scale()
	var target := float(value) / 100.0
	if target > cap:
		# 过大：设置面板与左侧卡牌会被切出屏幕
		GameSettings.gui_scale_percent = previous
		_select_option(_gui_option, GameSettings.GUI_SCALE_OPTIONS, previous)
		_show_confirm(tr("ui.settings.gui_scale.too_large") % [value,
			int(floor(cap * 100.0))] + "\n\n" + tr("ui.settings.hidden_hint"))
		_pending_choice = {"field": FIELD_GUI_SCALE, "value": value, "previous": previous}
		return
	if target * 2.0 < cap:
		# 过小：界面上的字会小到看不清
		GameSettings.gui_scale_percent = previous
		_select_option(_gui_option, GameSettings.GUI_SCALE_OPTIONS, previous)
		_show_confirm(tr("ui.settings.gui_scale.too_small") % [value])
		_pending_choice = {"field": FIELD_GUI_SCALE, "value": value, "previous": previous}
		return
	_gui_scale_committed = value
	_emit(FIELD_GUI_SCALE)


## **当前画布下，"用户界面缩放"最大能到多少还放得下。**
##
## 判据来自业主第 40 轮的原话："过大（会导致设置面板与左侧卡牌切出屏幕）"。
## 因此量两样东西，取**较小**的那个：
##   1. 本面板自己（`PANEL_SIZE`）—— 它必须完整可见，否则玩家没法改回来；
##   2. 左侧那一列卡牌（`SeedPack.column_footprint()`，5 张卡 + 顶部留白）。
##
## ⚠ 用**可见虚拟范围**（= 实机 16:9 窗口下就是 480×270），因此换分辨率 / 换窗口大小时
##   这个上限会自动跟着变 —— 判定与实际"会不会被切"始终一致。
##
## ⚠ 无头下的可见范围是正方形（480×480，见 HANDOFF 4.25），因此无头自测里这个值偏大；
##   自测断言要按设计画布算，不要拿它当"放得下"的依据。
func _max_fit_scale() -> float:
	var canvas := get_viewport().get_visible_rect().size
	var by_panel := minf(canvas.x / PANEL_SIZE.x, canvas.y / PANEL_SIZE.y)
	var footprint := SeedPack.column_footprint()
	var by_cards := minf(canvas.x / maxf(1.0, footprint.x),
		canvas.y / maxf(1.0, footprint.y))
	return maxf(0.1, minf(by_panel, by_cards))


## "画面缩放"被玩家选中某一档。
func _on_world_zoom_selected(value: int) -> void:
	# ⚠ 走到这里时 `_apply_choice_value()` 已经把 `value` 写进 `GameSettings.world_zoom` 了
	if value <= 0:
		_world_zoom_committed = 0
		_emit(FIELD_WORLD_ZOOM)
		return
	var cap := GameSettings.max_world_zoom()
	if value > cap:
		# 设备放不到 -> 自动夹到上限，并告知玩家
		GameSettings.world_zoom = cap
		_world_zoom_committed = cap
		_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, cap)
		_emit(FIELD_WORLD_ZOOM)
		_show_notice(tr("ui.settings.zoom.too_large") % [value, cap])
		return
	if value * 2 < cap:
		# 可能显得过小 -> 先问玩家（确认才改，撤销就回到上一个值）
		var previous := _world_zoom_committed
		GameSettings.world_zoom = previous
		# 下拉框先退回"上一个值"（确认之前，界面显示的应当是**实际**设置）
		_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, previous)
		# ⚠ 第 38 轮修：`_show_confirm()` -> `_open_popup()` 会调 `_close_popup()`，
		#   而后者会把 pending 清空。所以**必须先弹窗、后写 pending**
		#   （旧顺序把 pending 写在前面，导致确认/撤销拿到的都是空的 -> 总是回到"自动"）。
		_show_confirm(tr("ui.settings.zoom.too_small") % [value])
		_pending_choice = {"field": FIELD_WORLD_ZOOM, "value": value, "previous": previous}
		return
	_world_zoom_committed = value
	_emit(FIELD_WORLD_ZOOM)


## "全屏模式"被玩家选中某一档。
func _on_window_mode_selected(value: int) -> void:
	# ⚠ 走到这里时 `value` 已经写进 `GameSettings.window_mode` 了
	if value != GameSettings.WINDOW_MODE_WINDOWED:
		# 切到无边框 / 独占全屏 -> "窗口分辨率"失效，自动变回"自动"
		GameSettings.window_resolution = ""
	_refresh_resolution_selection()
	_emit(FIELD_WINDOW_MODE)
	# ⚠ 第 40 轮：切换窗口模式会**改变窗口尺寸**（见 `GameSettings.apply_window_mode()`），
	#   而 `_process` 的"拖动检测"会把这次变化记成"自定义分辨率"（业主报的现象：
	#   "全屏模式被关闭导致游戏窗口自行变成自定义分辨率"）。因此这里把新尺寸
	#   记成"已知"，拖动检测就不再把它当成玩家的动作。
	_sync_known_window_size()
	_refresh_resolution_selection()


## 把"当前窗口尺寸"记成已知（刚由我们自己改过窗口之后调用）
func _sync_known_window_size() -> void:
	_known_window_size = _current_window_size()
	_resize_pending = _known_window_size
	_resize_settle = 0


## "窗口分辨率"被玩家选中：写进设置并交给调用方应用（自己不动窗口）。
func _on_window_resolution_selected(value: String) -> void:
	GameSettings.window_resolution = value
	_refresh_resolution_selection()
	# 记下"目标尺寸"，免得刚设完就被 `_process` 当成一次拖动、记成自定义
	var size := GameSettings.parse_resolution(value)
	_known_window_size = size if size != Vector2i.ZERO else _current_window_size()
	_resize_pending = _known_window_size
	_resize_settle = 0
	_emit(FIELD_WINDOW_RESOLUTION)


## 一行"动作按钮"（可以放 1~3 个，平均分配宽度）
func _add_action_row(entries: Array) -> void:
	var k := _k()
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, (ROW_HEIGHT + 3.0) * k)
	row.add_theme_constant_override("separation", maxi(1, int(round(4.0 * k))))
	_root_box.add_child(row)
	for entry in entries:
		var label_key: String = entry[0]
		var action: StringName = entry[1]
		var accent: bool = entry[2] if entry.size() > 2 else false
		var button := Button.new()
		button.text = tr(label_key)
		button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if accent:
			button.theme_type_variation = &"AccentButton"
		button.pressed.connect(func(): action_requested.emit(action))
		row.add_child(button)


func _make_row(parent: VBoxContainer, label_key: String) -> HBoxContainer:
	var k := _k()
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * k)
	row.add_theme_constant_override("separation", maxi(1, int(round(4.0 * k))))
	parent.add_child(row)
	var label := Label.new()
	label.text = tr(label_key)
	label.custom_minimum_size = Vector2(LABEL_WIDTH * k, 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row


# ---------------------------------------------------------------------------
# 值与刷新
# ---------------------------------------------------------------------------

func refresh_from_settings() -> void:
	_refreshing = true
	if _music_slider != null:
		_music_slider.value = GameSettings.music_volume
	if _music_check != null:
		_music_check.button_pressed = GameSettings.music_enabled
	if _sfx_slider != null:
		_sfx_slider.value = GameSettings.sfx_volume
	if _sfx_check != null:
		_sfx_check.button_pressed = GameSettings.sfx_enabled
	_update_volume_text(_music_value, &"music")
	_update_volume_text(_sfx_value, &"sfx")
	_select_option(_gui_option, GameSettings.GUI_SCALE_OPTIONS, GameSettings.gui_scale_percent)
	_gui_scale_committed = GameSettings.gui_scale_percent
	_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, GameSettings.world_zoom)
	_world_zoom_committed = GameSettings.world_zoom
	if _speed_slider != null:
		_speed_slider.value = GameSettings.speed_index_of(GameSettings.speed_up_multiplier)
	_refresh_speed_text(_speed_value)
	_refresh_resolution_selection()
	_select_option(_window_mode_option, GameSettings.WINDOW_MODE_OPTIONS, GameSettings.window_mode)
	# 语言（第 39 轮）：下拉的选中项跟着**真值**走（`GameSettings.language`）
	_select_option(_language_option, _language_options(),
		Locales.index_of(GameSettings.language))
	if _health_check != null:
		_health_check.button_pressed = GameSettings.show_health
	if _damage_check != null:
		_damage_check.button_pressed = GameSettings.show_damage_numbers
	if _cooldown_check != null:
		_cooldown_check.button_pressed = GameSettings.show_card_cooldown
	# 快捷键三态（第 64 轮）：下拉的选中项跟着**真值**走
	_select_option(_key_hints_option, KEY_HINTS_OPTIONS, GameSettings.key_hints_mode)
	# 允许拖曳操作（第 64 轮）：下拉的选中项跟着**真值**走
	_select_option(_drag_option, DRAG_OPTIONS,
		1 if GameSettings.allow_drag_operations else 0)
	if _difficulty_option != null:
		_select_option(_difficulty_option, _difficulty_options(),
			Difficulty.index_of(GameSettings.global_difficulty))
	if _continue_option != null:
		_select_option(_continue_option, CONTINUE_OPTIONS,
			1 if GameSettings.continue_goes_to_level_select else 0)
	if _repeat_seed_check != null:
		_repeat_seed_check.button_pressed = GameSettings.repeat_last_seed_selection
	# 「跳过教程关」第 55 轮起是**按钮**（不是开关）：没有"当前值"要同步，
	# 建行时文字就定死了（见 `_add_button_row()`）。
	# 开关按钮的"文字 + 配色"（开 = 黄色 开，关 = 深灰 关）
	for button in [_music_check, _sfx_check, _health_check, _damage_check, _cooldown_check,
			_repeat_seed_check]:
		_refresh_toggle_look(button)
	# ⚠ 关掉"开关"时把滑块也画成灰的（让人一眼看出"这个通道整体静音了"）
	if _music_slider != null and _music_check != null:
		_music_slider.modulate = Color(1, 1, 1, 1) if _music_check.button_pressed \
			else Color(0.6, 0.6, 0.6, 1)
	if _sfx_slider != null and _sfx_check != null:
		_sfx_slider.modulate = Color(1, 1, 1, 1) if _sfx_check.button_pressed \
			else Color(0.6, 0.6, 0.6, 1)
	_refreshing = false


func _update_volume_text(label: Label, kind: StringName) -> void:
	if label == null:
		return
	var value: int = GameSettings.music_volume if kind == &"music" else GameSettings.sfx_volume
	label.text = str(value)


func _select_option(option: OptionButton, options: Array, value: int) -> void:
	if option == null:
		return
	for index in options.size():
		if int(options[index]) == value:
			option.select(index)
			return


## 重建"窗口分辨率"下拉的选项：自动 + 常见预设 +（当前值不是预设时）自定义。
func _rebuild_resolution_options() -> void:
	if _resolution_option == null:
		return
	_resolution_options.clear()
	_resolution_option.clear()
	_resolution_options.append("")
	_resolution_option.add_item(tr("ui.settings.window_resolution.auto"))
	# ⚠ 第 38 轮：比屏幕还大的预设**直接不列出来**。选了它会把窗口撑到屏幕之外，
	#   画面反而被挤成很小一块（业主实测报的问题）。见 `available_resolution_presets()`。
	for preset in GameSettings.available_resolution_presets():
		var text := GameSettings.resolution_text(preset)
		_resolution_options.append(text)
		_resolution_option.add_item(text)
	var current := GameSettings.window_resolution
	if current != "" and not _resolution_options.has(current):
		_resolution_options.append(current)
		_resolution_option.add_item(tr("ui.settings.window_resolution.custom") % current)


func _resolution_value_at(index: int) -> String:
	if index < 0 or index >= _resolution_options.size():
		return ""
	return _resolution_options[index]


## 把"窗口分辨率"下拉刷新成当前设置：选项、选中项、"能不能改"。
##
## "能不能改" = 只在"全屏模式 = 关"时可用（全屏下置灰）。
func _refresh_resolution_selection() -> void:
	if _resolution_option == null:
		return
	_rebuild_resolution_options()
	var index := _resolution_options.find(GameSettings.window_resolution)
	_resolution_option.select(index if index >= 0 else 0)
	_resolution_option.disabled = GameSettings.window_mode != GameSettings.WINDOW_MODE_WINDOWED
	# ⚠ 第 59 轮：分辨率的选项是**刚刚**才装进去的（上面那行），
	#   因此宽度要在这里**重量一次**（否则它按"空列表"算出来的宽度偏小）。
	_apply_choice_group_widths()


func _difficulty_options() -> Array:
	return [0, 1, 2]


## 语言下拉的"值"= `core/locales.gd` 的 `ALL` 下标（加语言时这个函数不用改）
func _language_options() -> Array:
	var options: Array = []
	for index in Locales.ALL.size():
		options.append(index)
	return options


## 语言下拉里每一项的文字 = **那个语言的自我称呼**（`ui.language.<代码>` 键）。
##
## ⚠ 这一项**不随当前语言变**（两份 CSV 里填的是同一个值）：把"English"翻成"英文"
##   反而让只看得懂英文的玩家找不到它 —— 与主菜单那个 `中/En` 按钮同一个理由。
func _language_label(value: int) -> String:
	return tr(Locales.label_key(Locales.code_at(value)))


## **切换语言的唯一入口**（与主菜单右上角的 `中/En` 按钮同一个：
## `GameSettings.set_language()`，见 `core/game_settings.gd`）。
##
## ⚠ 这里**只**通知调用方（`FIELD_LANGUAGE`），自己**不重建**面板：
##   换语言之后页签、行名、动作按钮的 `tr()` 文案都变了，必须整块重建，
##   而"在信号回调里 `queue_free()` 自己这一棵控件树"是危险动作 ——
##   重建由调用方在收到信号后**延迟**做（`scenes/main.gd` / `gameplay/battle/battle.gd`）。
func _on_language_selected(value: int) -> void:
	GameSettings.set_language(Locales.code_at(value))
	_emit(FIELD_LANGUAGE)


## "继续冒险"下拉每一项的文字（值 -> 国际化文案）
func _continue_label(value: int) -> String:
	if value != 0:
		return tr("ui.settings.continue_to_select.select")
	return tr("ui.settings.continue_to_select.direct")


func _field_of_choice(label_key: String) -> StringName:
	match label_key:
		"ui.settings.gui_scale":
			return FIELD_GUI_SCALE
		"ui.settings.world_zoom":
			return FIELD_WORLD_ZOOM
		_:
			return FIELD_DIFFICULTY


func _apply_choice_value(label_key: String, value: int) -> void:
	match label_key:
		"ui.settings.gui_scale":
			GameSettings.gui_scale_percent = value
		"ui.settings.world_zoom":
			GameSettings.world_zoom = value
		"ui.settings.window_mode":
			GameSettings.window_mode = value
		"ui.settings.difficulty":
			GameSettings.global_difficulty = Difficulty.ALL[clampi(value, 0, 2)]
		"ui.settings.continue_to_select":
			# 第 38 轮：底层仍是 bool（值 0 = 直接游玩下一关，1 = 进入选关界面）
			GameSettings.continue_goes_to_level_select = value != 0
		"ui.settings.allow_drag":
			# 第 64 轮：下拉 1/0 -> bool（缺省开；关掉就只剩点选操作）
			GameSettings.allow_drag_operations = value != 0
		"ui.settings.key_hints":
			# 第 64 轮：下拉 0/1/2 -> 三态（显示且启用 / 隐藏但启用 / 隐藏且禁用）
			GameSettings.key_hints_mode = value


## "允许拖曳操作"下拉里每一项的文字（第 64 轮）。
##
## ⚠ 复用**开关那一套文案**（`ui.settings.on` / `ui.settings.off`）——
##   同一页的其它四行都是"开/关"，这里用同一组键，玩家不必读第二套措辞。
func _drag_label(value: int) -> String:
	return tr("ui.settings.on") if value != 0 else tr("ui.settings.off")


## "快捷键"下拉里每一项的文字（第 64 轮）。
##
## 三个选项是业主指定的原文措辞：
##   * "显示且启用"（缺省）/ "隐藏但启用" / "隐藏且禁用"。
##
## ⚠ **"隐藏但启用"与"隐藏且禁用"是两件不同的事** ——
##   前者只是不画提示、键照常能用；后者连键也不响应。
##   因此文案必须把"启用 / 禁用"这两个词都写出来，不能都写成"隐藏"。
func _key_hints_label(value: int) -> String:
	match value:
		GameSettings.KEY_HINTS_SHOW_ENABLED:
			return tr("ui.settings.key_hints.show_enabled")
		GameSettings.KEY_HINTS_HIDE_ENABLED:
			return tr("ui.settings.key_hints.hide_enabled")
		GameSettings.KEY_HINTS_HIDE_DISABLED:
			return tr("ui.settings.key_hints.hide_disabled")
	return tr("ui.settings.key_hints.show_enabled")


## 窗口显示模式下拉里每一项的文字（值 -> 国际化文案）
func _window_mode_label(mode: int) -> String:
	match mode:
		GameSettings.WINDOW_MODE_WINDOWED:
			return tr("ui.settings.window_mode.windowed")
		GameSettings.WINDOW_MODE_EXCLUSIVE:
			return tr("ui.settings.window_mode.exclusive")
		_:
			return tr("ui.settings.window_mode.borderless")


## "游戏画面缩放"下拉里每一项的文字（值 -> 国际化文案）。
##
## ⚠ 第 40 轮修：这里原来是**裸中文字面量**（`"自动"` / `"%d 倍"`），
##   在英文界面里会一直显示中文（业主第 40 轮报的"没有做多语言适配"）。
func _world_zoom_label(value: int) -> String:
	if value <= 0:
		return tr("ui.settings.world_zoom.auto")
	return tr("ui.settings.world_zoom.factor") % value


func _emit(field: StringName) -> void:
	changed.emit(field)


# ---------------------------------------------------------------------------
# 窗口分辨率：拖动窗口边框 -> 记为"自定义"
# ---------------------------------------------------------------------------

func _current_window_size() -> Vector2i:
	if GameSettings.is_desktop():
		return DisplayServer.window_get_size()
	return Vector2i.ZERO


## 每帧查一次"窗口有没有被拖动"。只有**窗口模式 = 关**时才算（全屏时分辨率失效）。
##
## 防抖：尺寸连续变化时不提交，等它**连续 `WINDOW_RESIZE_SETTLE_FRAMES` 帧不变**
## 才把最终尺寸记成"自定义"（否则拖动过程中会疯狂写设置、频繁落盘）。
##
## ⚠ 第 40 轮起这里还管两件"与窗口无关"的每帧活儿（都必须在上面那些提前返回**之前**）：
##   ① 弹窗里的**倒计时确认**（隐藏功能）；
##   ② **长按标题**的计时（隐藏功能）。
func _process(delta: float) -> void:
	_tick_countdown(delta)
	_tick_title_hold(delta)
	if not _open or not GameSettings.is_desktop():
		return
	if GameSettings.window_mode != GameSettings.WINDOW_MODE_WINDOWED:
		return
	var size := DisplayServer.window_get_size()
	if size != _resize_pending:
		_resize_pending = size
		_resize_settle = WINDOW_RESIZE_SETTLE_FRAMES
		return
	if _resize_settle <= 0:
		return
	_resize_settle -= 1
	if _resize_settle == 0 and size != _known_window_size:
		_commit_window_size(size)


func _commit_window_size(size: Vector2i) -> void:
	_known_window_size = size
	# ⚠ 比屏幕还大的尺寸不记成"自定义"（第 38 轮）：那种尺寸会导致画面被挤成一小块
	if not GameSettings.resolution_fits_screen(size):
		return
	var text := GameSettings.resolution_text(size)
	if GameSettings.window_resolution == text:
		return
	GameSettings.window_resolution = text
	_refresh_resolution_selection()
	_emit(FIELD_WINDOW_RESOLUTION)


# ---------------------------------------------------------------------------
# 隐藏功能：长按标题 5 秒 -> 倒计时确认 -> 恢复显示设置（第 40 轮）
# ---------------------------------------------------------------------------

## **长按标题的计时**。`_title_hold_ms` >= 0 表示"正按着"。
##
## ⚠ 用**累积时间**而不是"按住时启动一个 Timer 节点"：面板会在重建时
##   `queue_free()` 掉一棵控件树，多一个节点就多一处要照顾的生命周期。
func _tick_title_hold(delta: float) -> void:
	if _title_hold_ms < 0.0:
		return
	_title_hold_ms += delta * 1000.0
	if _title_hold_ms < TITLE_HOLD_MS:
		return
	_title_hold_ms = -1.0
	if _popup != null:
		return      # 已经有框开着就不叠加
	_show_hidden_reset()


## 面板的鼠标输入：只有"按在标题那一行上"才起长按计时（其余位置一律取消）。
##
## ⚠ 设置行是引擎控件，它们自己会吃掉事件，这里收不到 —— 因此**不会**误触发。
func _gui_input(event: InputEvent) -> void:
	if not _open or _popup != null:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if mouse.pressed and _title_rect().has_point(mouse.position):
		_title_hold_ms = 0.0
		return
	_title_hold_ms = -1.0


## 弹窗的键盘支持（第 55 轮）：Enter（大键盘 / 小键盘）= 第一个按钮（确认），
## Esc = 取消（关掉弹窗）。与档案面板的三个弹窗同一套键位。
##
## ⚠ 只有弹窗开着时才动作；设置行本身是鼠标界面（手绘那套传统，见文件头）。
##
## ⚠ 第 69 轮：判据加上 **`visible`** —— Godot 的 `_unhandled_key_input`
##   **逆树序分发**且**隐藏节点照样收得到键**；本面板被图鉴盖住时
##   （`scenes/main.gd::_open_almanac()` 只把它 `visible = false`，
##   `_open` 仍是 true），若不判 `visible`，它会先收到键并 `accept_event()`，
##   把键吃掉（图鉴就收不到了）。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or not visible or _popup == null:
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if not _popup_buttons.is_empty():
				accept_event()
				(_popup_buttons[0] as Button).pressed.emit()
		KEY_ESCAPE:
			accept_event()
			_close_popup()


## 标题那一行（"恢复默认"按钮的左侧、面板顶部那条）的矩形
func _title_rect() -> Rect2:
	var k := _k()
	var rect := _panel_rect()
	var right := rect.end.x - PADDING * k
	if _reset_button != null:
		right = _reset_button.position.x - 2.0 * k
	return Rect2(
		Vector2(rect.position.x + PADDING * k, rect.position.y + (PADDING - 2.0) * k),
		Vector2(maxf(1.0, right - (rect.position.x + PADDING * k)), TITLE_HEIGHT * k))


## **隐藏功能的弹窗**：问一句"要把显示设置恢复为默认吗"，确认按钮带 5 秒倒计时，
## 时间到**自动确认**（业主："如果玩家 5 秒钟都没有操作，那么游戏自动确认"）。
##
## 为什么这个隐藏功能存在（业主原话）：*"为了防止玩家把某些组件改的过大，
## 导致确认修改的功能超出屏幕/可点击范围"* —— 那时玩家点不到任何按钮，
## 只能靠"按住标题 5 秒 + 什么都不做"来自动恢复。
func _show_hidden_reset() -> void:
	_show_countdown(tr("ui.settings.hidden_confirm"),
		Callable(self, "_reset_display_settings"))


## 一个"确认按钮自己倒计时"的弹窗
func _show_countdown(message: String, action: Callable) -> void:
	_open_popup(POPUP_COUNTDOWN, message, [
		[_countdown_button_text(int(COUNTDOWN_MS / 1000.0)), action],
		[tr("ui.settings.cancel"), Callable(self, "_close_popup")],
	])
	_popup_countdown_ms = COUNTDOWN_MS
	_popup_countdown_action = action
	# 打开后立刻刷新一次文字（`_open_popup` 里已经建好按钮）
	_refresh_countdown_text()


func _countdown_button_text(seconds: int) -> String:
	return tr(_popup_countdown_key) % maxi(0, seconds)


func _refresh_countdown_text() -> void:
	if _popup_buttons.is_empty() or _popup_countdown_ms <= 0.0:
		return
	var button: Button = _popup_buttons[0]
	var seconds := int(ceil(_popup_countdown_ms / 1000.0))
	button.text = _countdown_button_text(seconds)


func _tick_countdown(delta: float) -> void:
	if _popup == null or _popup_countdown_ms <= 0.0:
		return
	_popup_countdown_ms -= delta * 1000.0
	if _popup_countdown_ms <= 0.0:
		_popup_countdown_ms = 0.0
		var action := _popup_countdown_action
		_popup_countdown_action = Callable()
		if action.is_valid():
			action.call()
		return
	_refresh_countdown_text()


# ---------------------------------------------------------------------------
# 恢复默认（第 40 轮）
# ---------------------------------------------------------------------------

## 玩家点了标题栏右侧那个"恢复默认"按钮：问他是"只恢复这一页 / 全部恢复 / 取消"。
##
## 业主原话：*"点击这个按钮时，弹窗询问玩家：是仅把 %s（当前的设置页的分类标题）
## 设置恢复为默认，还是把所有设置都恢复为默认，或者取消操作。"*
func _on_reset_pressed() -> void:
	var page_key := _tab_label_key(_active_tab)
	var page_name := tr(page_key) if page_key != "" else tr("ui.settings.title")
	_open_popup(POPUP_CONFIRM, tr("ui.settings.reset_ask") % page_name, [
		[tr("ui.settings.reset_this_page"), Callable(self, "_reset_current_page")],
		[tr("ui.settings.reset_all"), Callable(self, "_reset_all_settings")],
		[tr("ui.settings.cancel"), Callable(self, "_close_popup")],
	])


## 某个页签的**分类标题键**（"恢复默认"的弹窗文案要用它；不存在时返回空串）
func _tab_label_key(tab_id: int) -> String:
	match tab_id:
		TAB_AUDIO:
			return "ui.settings.tab.audio"
		TAB_VIDEO:
			return "ui.settings.tab.video"
		TAB_GAME:
			return "ui.settings.tab.game"
		TAB_ACCESS:
			return "ui.settings.tab.access"
	return ""


## 只把**当前这一页**的设置恢复为默认
func _reset_current_page() -> void:
	var groups: Array = TAB_GROUPS.get(_active_tab, [])
	_apply_reset_fields(_fields_of_groups(groups))


## 分组清单 -> 字段清单，并**剔除"这一行根本没建"的那几项**。
##
## ⚠ 难度（业主第 46 轮）：它在暂停界面里**整行都不显示**，因此任何"恢复默认"
##   （本页 / 全部）都不该偷偷把它改掉 —— 改难度只有主菜单一条路。
## ⚠ 第 55 轮起另外两行也是**条件可见**的（业主要求"隐藏(并禁用)"）：
##   * 「跳过教程关」：正式冒险已解锁（`_tutorial_resolved`）或暂停模式 -> 没建；
##   * 「继续冒险时」：正式冒险还没解锁 -> 没建。
##   看不见的设置同样不许被"恢复默认"偷改，因此一并剔除。
func _fields_of_groups(groups: Array) -> Array:
	# ⚠ 统一转成 `String` 再比：分组表里存的是字符串，而 `FIELD_*` 是 StringName
	var skipped: Array[String] = []
	if _mode == MODE_PAUSE or _tutorial_resolved:
		skipped.append(String(FIELD_SKIP_TUTORIAL))
	if _mode == MODE_PAUSE:
		skipped.append(String(FIELD_DIFFICULTY))
	if not _tutorial_resolved:
		skipped.append(String(FIELD_CONTINUE_TO_SELECT))
	var fields: Array = []
	for group in groups:
		for field in GameSettings.fields_of(group):
			if not skipped.has(String(field)):
				fields.append(field)
	return fields


## 全部恢复默认
func _reset_all_settings() -> void:
	_apply_reset_fields(_fields_of_groups(GameSettings.GROUPS.keys()))


## 隐藏功能用：**只恢复显示设置**（界面缩放 / 画面倍数 / 全屏模式 / 窗口分辨率）
func _reset_display_settings() -> void:
	_apply_reset([GameSettings.GROUP_DISPLAY])


## 走一遍"恢复默认 + 通知调用方"（按**分组**；隐藏功能的"只恢复显示设置"用它）
func _apply_reset(groups: Array) -> void:
	GameSettings.reset_groups(groups)
	_finish_reset()


## 同上，但按**字段**（暂停模式要剔除难度时用它，见 `_fields_of_groups()`）
func _apply_reset_fields(fields: Array) -> void:
	GameSettings.reset_fields(fields)
	_finish_reset()


## "恢复默认"的共同收尾：对齐面板值 + 界面重建 + 通知调用方。
##
## ⚠ 只发**一个** `FIELD_RESET`：恢复默认可能同时改动界面缩放、画面倍数、窗口模式、
##   语言这四样必须重新应用的东西，逐个发信号会让调用方"应用一半、界面还是旧的"。
##   调用方收到之后走一遍 `GameSettings.apply_all()` + 重建面板即可（见 16.40 ⑤）。
func _finish_reset() -> void:
	_close_popup()
	# 面板自己先把"值"对齐（语言 / 缩放 / 下拉的选中项），界面重建由调用方做
	_title = tr("ui.settings.title")
	rebuild_for_scale()
	_emit(FIELD_RESET)


# ---------------------------------------------------------------------------
# 面板内的小提示框 / 小确认框
# ---------------------------------------------------------------------------

func _show_notice(message: String) -> void:
	_open_popup(POPUP_NOTICE, message, [
		[tr("ui.settings.ok"), Callable(self, "_close_popup")],
	])


func _show_confirm(message: String) -> void:
	_open_popup(POPUP_CONFIRM, message, [
		[tr("ui.settings.confirm"), Callable(self, "_confirm_pending_choice")],
		[tr("ui.settings.undo"), Callable(self, "_undo_pending_choice")],
	])


## **「跳过教程关」的二次确认**（第 55 轮：开关改成按钮之后必须有这一步）。
##
## 确认 -> 把 `GameSettings.skip_tutorial` 置真并发 `FIELD_SKIP_TUTORIAL`；
## 真正"标记教程关已通关 + 解锁正式冒险"由 `scenes/main.gd` 完成
## （那里才拿得到关卡表，见 `main.gd::_apply_tutorial_skip()`）。
## ⚠ 关掉这个开关**不做任何事**：跳过是单向门，没有"反跳过"。
func _show_skip_tutorial_confirm() -> void:
	if _tutorial_resolved:
		return      # 已经解锁了还问什么（正常情况这一行根本不会建）
	_open_popup(POPUP_CONFIRM, tr("ui.settings.skip_tutorial_confirm"), [
		[tr("ui.settings.ok"), Callable(self, "_confirm_skip_tutorial")],
		[tr("ui.settings.cancel"), Callable(self, "_close_popup")],
	])


func _confirm_skip_tutorial() -> void:
	_close_popup()
	GameSettings.skip_tutorial = true
	_emit(FIELD_SKIP_TUTORIAL)


func _open_popup(kind: int, message: String, actions: Array) -> void:
	_close_popup()
	_popup_kind = kind
	_popup_message = message
	_popup_lines = _wrap_text(message)
	_popup = Control.new()
	_popup.name = "Popup"
	# 覆盖整屏 + STOP：既挡住"点到面板外面"，也挡住下面那一堆控件
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.z_index = 100
	add_child(_popup)
	# 底板与文字由这个子节点自己画（见 `_popup_frame` 的说明）；IGNORE 不吃点击，
	# 点击由 `_popup` 统一接住
	_popup_frame = Control.new()
	_popup_frame.name = "Frame"
	_popup_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_frame.draw.connect(_draw_popup_frame)
	_popup.add_child(_popup_frame)
	for entry in actions:
		var button := Button.new()
		button.text = String(entry[0])
		button.custom_minimum_size = Vector2(0.0, ROW_HEIGHT * _k())
		# ⚠ FOCUS_NONE（第 55 轮）：按钮一旦拿到焦点就会吞掉 Enter / 空格，
		#   弹窗的键盘支持（Enter = 确认、Esc = 取消）就走不到了。
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(entry[1])
		_popup.add_child(button)
		_popup_buttons.append(button)
	_apply_theme()
	_layout_popup()
	queue_redraw()


func _close_popup() -> void:
	if _popup != null:
		_popup.queue_free()
		_popup = null
	_popup_frame = null
	_popup_buttons.clear()
	_popup_kind = 0
	_popup_message = ""
	_popup_lines.clear()
	# ⚠ 倒计时也要一起收掉：否则"关了框"之后它还会在 `_process` 里把动作执行掉
	_popup_countdown_ms = 0.0
	_popup_countdown_action = Callable()
	_pending_choice = {}
	queue_redraw()


## **确认一次待定的选择**（第 40 轮起同时服务"画面倍数"与"界面缩放"）
func _confirm_pending_choice() -> void:
	var field: StringName = _pending_choice.get("field", &"")
	var value := int(_pending_choice.get("value", 0))
	match field:
		FIELD_GUI_SCALE:
			GameSettings.gui_scale_percent = value
			_gui_scale_committed = value
			_select_option(_gui_option, GameSettings.GUI_SCALE_OPTIONS, value)
		FIELD_WORLD_ZOOM:
			GameSettings.world_zoom = value
			_world_zoom_committed = value
			_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, value)
		_:
			_close_popup()
			return
	_close_popup()
	_emit(field)


## **撤销**：回到上一个已提交的值
func _undo_pending_choice() -> void:
	var field: StringName = _pending_choice.get("field", &"")
	var previous := int(_pending_choice.get("previous", 0))
	match field:
		FIELD_GUI_SCALE:
			GameSettings.gui_scale_percent = previous
			_select_option(_gui_option, GameSettings.GUI_SCALE_OPTIONS, previous)
		FIELD_WORLD_ZOOM:
			GameSettings.world_zoom = previous
			_select_option(_zoom_option, GameSettings.WORLD_ZOOM_OPTIONS, previous)
		_:
			pass
	_close_popup()


## 按**字符**贪心折行（中文没有空格，按词折行不适用；英文会被必要时从中间断）。
##
## ⚠ 第 40 轮：先按**显式换行**（`\n`，见 `core/text_escapes.gd`）切段，再对每段折行 ——
##   业主："警告文本全部支持多行：在 translation 里支持转义符。用 `\n` 转义符来换行。"
##   空行会保留（它是作者排版的一部分，用来在警告与提示之间留一行）。
func _wrap_text(text: String) -> Array[String]:
	var lines: Array[String] = []
	if text == "":
		return lines
	var font := Fonts.black()
	var size := _text_size()
	var max_width := _popup_width() - 16.0 * _k()
	for paragraph in TextEscapes.lines(text):
		if paragraph == "":
			lines.append("")
			continue
		if font == null:
			lines.append(paragraph)
			continue
		var line := ""
		for index in paragraph.length():
			var ch := paragraph.substr(index, 1)
			var candidate := line + ch
			if line != "" and TextMetrics.advance_width(font, candidate, size) > max_width:
				# ⚠ 第 40 轮：**不要把数字从中间断开** —— 按字符折行会把"建议不超过 150%"
				#   切成 `建议不超过 15` / `0%）`（实机截图里就是这样，很难看）。
				#   折行前先把行尾的数字串整体挪到下一行。
				var carry := ""
				while line.length() > 1 and _is_number_char(line.substr(line.length() - 1, 1)):
					carry = line.substr(line.length() - 1, 1) + carry
					line = line.substr(0, line.length() - 1)
				lines.append(line)
				line = carry + ch
			else:
				line = candidate
		lines.append(line)
	return lines


## 这个字符属于"不该被折行断开的数字串"吗（数字 / 小数点 / 百分号）
func _is_number_char(ch: String) -> bool:
	if ch == "%" or ch == ".":
		return true
	return ch >= "0" and ch <= "9"


## 画提示 / 确认用的字号
func _text_size() -> int:
	return 8 if _screen_ui == null else _screen_ui.font_size(8)


func _popup_width() -> float:
	var rect := _panel_rect()
	return minf(rect.size.x - 24.0 * _k(), 260.0 * _k())


func _popup_rect() -> Rect2:
	return _popup_rect_for(maxi(1, _popup_lines.size()))


func _popup_rect_for(line_count: int) -> Rect2:
	var k := _k()
	var panel := _panel_rect()
	var size := _text_size()
	var width := _popup_width()
	var height := (12.0 + float(line_count) * (float(size) + 3.0 * k) + 6.0
		+ ROW_HEIGHT * k + 8.0 * k)
	return Rect2(
		Vector2(
			roundf(panel.position.x + (panel.size.x - width) * 0.5),
			roundf(panel.position.y + (panel.size.y - height) * 0.5)),
		Vector2(width, height))


func _layout_popup() -> void:
	if _popup == null:
		return
	var k := _k()
	var screen := get_viewport().get_visible_rect().size
	_popup.position = Vector2.ZERO
	_popup.size = screen
	if _popup_frame != null:
		_popup_frame.position = Vector2.ZERO
		_popup_frame.size = screen
		_popup_frame.queue_redraw()
	var count := _popup_buttons.size()
	if count == 0:
		return
	var rect := _popup_rect()
	var gap := 4.0 * k
	var button_width := (rect.size.x - 16.0 * k - gap * float(count - 1)) / float(count)
	var button_y := rect.position.y + rect.size.y - 8.0 * k - ROW_HEIGHT * k
	for index in count:
		var button: Button = _popup_buttons[index]
		button.position = Vector2(
			rect.position.x + 8.0 * k + float(index) * (button_width + gap), button_y)
		button.size = Vector2(button_width, ROW_HEIGHT * k)


# ---------------------------------------------------------------------------
# 布局与绘制
# ---------------------------------------------------------------------------

func _panel_rect() -> Rect2:
	var visible_rect := get_viewport().get_visible_rect()
	var panel := PANEL_SIZE * _k()
	return Rect2(
		Vector2(
			roundf(visible_rect.position.x + (visible_rect.size.x - panel.x) * 0.5),
			roundf(visible_rect.position.y + (visible_rect.size.y - panel.y) * 0.5)),
		panel)


func _layout() -> void:
	if _root_box == null:
		return
	var k := _k()
	var rect := _panel_rect()
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	_root_box.position = rect.position + Vector2(PADDING * k, (PADDING + TITLE_HEIGHT) * k)
	_root_box.size = Vector2(
		rect.size.x - PADDING * 2.0 * k,
		rect.size.y - (PADDING * 2.0 + TITLE_HEIGHT) * k)
	_place_reset_button()
	_layout_popup()
	# ⚠⚠ **第 64 轮：下拉框等宽要在这里**再算一次**（且必须在这里）。
	#
	#   原因：`_option_engine_width()` 量的是 `OptionButton` **自己的最小尺寸**，
	#   而那依赖**主题字体** —— `_build_rows()` 末尾算第一遍时，行刚 `add_child`
	#   上去、主题与字体还没在控件上解析完，量出来的值偏小
	#   （实测：那一遍算出 122，而真实需求是 132，于是英文语言栏被引擎撑到 132，
	#   其它栏停在 122 —— 参差不齐）。
	#   `_layout()` 是布局的**收口**，此时字体已就绪，量出来的是真值。
	#   （实测：在这里重量一次后，五个框的 `custom_minimum_size` 与 `size.x`
	#   全部等于 132，完全一致。）
	#
	# ⚠ 它只改 `custom_minimum_size`，**不会**再次触发 `_layout()`，
	#   因此不存在递归。
	_apply_choice_group_widths()
	queue_redraw()


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）：
## 面板尺寸、行高、控件尺寸与字号全都要按新倍率重建。
func on_gui_scale_changed() -> void:
	rebuild_for_scale()


func _draw() -> void:
	if not _open:
		return
	var k := _k()
	var visible_rect := get_viewport().get_visible_rect()
	# 遮罩：既压暗背景，也（配合 `mouse_filter = STOP`）吃掉"点到面板外面"的点击
	if _draw_scrim:
		draw_rect(Rect2(visible_rect.position, visible_rect.size), COLOR_SCRIM, true)
	var rect := _panel_rect()
	draw_rect(rect, UiTheme.COLOR_PANEL, true)
	draw_rect(rect, COLOR_BORDER, false, maxf(1.0, k))
	var font := Fonts.black()
	if font == null:
		return
	var size: int = 10 if _screen_ui == null else _screen_ui.font_size(10)
	var half := TextMetrics.optical_half_width(font, _title, size)
	var pos := Vector2(
		roundf(rect.position.x + rect.size.x * 0.5 - half),
		roundf(rect.position.y + PADDING * k + font.get_ascent(size)))
	draw_string_outline(font, pos, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		maxi(1, int(round(2.0 * k))), COLOR_BORDER)
	draw_string(font, pos, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COLOR_TITLE)
	# 标题下的分隔线
	var line_y := roundf(rect.position.y + (PADDING + TITLE_HEIGHT) * k - 3.0 * k)
	draw_rect(Rect2(rect.position.x + PADDING * k, line_y,
		rect.size.x - PADDING * 2.0 * k, maxf(1.0, k)), COLOR_BORDER, true)


## 画提示 / 确认小框的遮罩、底板与文字（按钮是 `_popup` 的子节点，自己画自己）。
##
## ⚠ 这是挂在 `_popup_frame` 的 `draw` 信号上的，因此用 `_popup_frame.draw_*()`。
func _draw_popup_frame() -> void:
	if _popup_frame == null or _popup_kind == 0 or _popup_lines.is_empty():
		return
	_popup_frame.draw_rect(Rect2(Vector2.ZERO, _popup_frame.size), POPUP_SCRIM, true)
	var rect := _popup_rect()
	_popup_frame.draw_rect(rect, UiTheme.COLOR_PANEL, true)
	_popup_frame.draw_rect(rect, COLOR_BORDER, false, maxf(1.0, 2.0 * _k()))
	var font := Fonts.black()
	if font == null:
		return
	var size := _text_size()
	var y := rect.position.y + 12.0 * _k() + font.get_ascent(size)
	for line in _popup_lines:
		var half := TextMetrics.optical_half_width(font, line, size)
		var pos := Vector2(roundf(rect.position.x + rect.size.x * 0.5 - half), roundf(y))
		_popup_frame.draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			1, COLOR_BORDER)
		_popup_frame.draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			COLOR_VALUE)
		y += float(size) + 3.0 * _k()


## 调试读数
func describe() -> String:
	return "settings panel mode=%s open=%s" % [
		"menu" if _mode == MODE_MENU else "pause", str(_open)]
