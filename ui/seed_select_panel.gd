extends Control

## **选卡界面（choose your seeds）**（第 42 轮新增；**第 42 轮续改成 PvZ2 的三段式**；
## **第 43 轮续改了十几处细节**）。
##
## ── 业主第 42 轮续的规格（原文要点）──────────────────────────
##   *"选卡界面应当更还原原版植物大战僵尸2的设计：把屏幕划分成左、中、右三个部分
##   （比例暂定为 15:65:30）。左侧：用于直接展示卡槽现在的状况。这个卡槽就是实际进入
##   游戏之后的卡槽，且现在应当也可以交互——预期为，玩家可以直接点击卡槽来取消选择
##   卡槽中的一个植物（后面的植物向前顺延）。中间：植物卡界面只占据界面的中间部分，
##   中间部分的上面 10% 留空；10%~40% 的区域用来展示玩家最后一次选中的植物
##   （如果玩家不曾选中任何植物，那么缺省值为向日葵）的预览块、名字、简介，
##   以及在图鉴中查看按钮等等；40%~100% 的区域用来展示玩家当前拥有的（已解锁的）
##   常规植物……被当前关卡禁用的植物置灰且有一个锁定图标，但仍然可以交互，
##   点击时不能被携带进入卡槽，但照常能看到这个植物的预览块、名字、简介、
##   从图鉴中查看按钮等等，但简介下面加一行红字提示玩家：「当前关卡不能使用 %s」。
##   右侧：用于展示当前关卡会出的僵尸……鼠标悬停或按住僵尸期间可以查看僵尸的名字和简介。"*
##
##   *"如果玩家没有解锁任何奇兵植物，那么奇兵植物标签页被隐藏；否则奇兵植物标签页
##   总是可查看并选取。"*
##   *"现在请始终禁用悬停/按住期间展示简介面板。"*（针对**植物卡**，见 `SHOW_PLANT_INFO`）
##   *"选卡界面的暂停按钮不工作……请全程使用同一个在界面右上角的暂停按钮。"*
##   （本界面因此**不画暂停按钮**，那个按钮由 `gameplay/battle/battle.gd` 的
##   `ui/speed_controls.gd` 统一画，见那里的 `set_compact()`）
##
## ── 第 43 轮续的六条修订（业主原文）──────────────────────────
##   1. *"奇兵植物的卡槽列表应当和常规植物一样位于左侧，玩家在常规植物和奇兵植物
##      页面之间互相切换时，左侧的卡槽随之在常规植物和奇兵植物的卡槽之间切换。
##      同时，屏幕左上角（植物卡槽上方）那块留白的位置应当可以看到本关开局时玩家拥有
##      的阳光数（如果当前在常规植物页面，左侧是常规植物卡槽）或叶绿素数。"*
##      -> 左侧只画**当前页签**那一叠卡槽；上方那块留白画资源数（阳光 / 叶绿素）。
##   2. *"在选卡界面中的僵尸的悬停提示框应当位于这个僵尸的左方，而非下方。"*
##      -> `zombie_info_rect()`
##   3. *"提示框中僵尸的名字和简介之间的间隔太小。"*
##      -> `ZOMBIE_INFO_TITLE_GAP`
##   4. *"选卡界面的'本关会出的僵尸'列表距离屏幕最上端应当留空（大约10%），
##      以免和暂停按钮互相遮挡。"* -> `ZOMBIE_BLOCK_TOP_RATIO`
##   5. *"预览战场按钮被丢掉了。请在暂停按钮左侧加上预览战场按钮。"*
##      -> **本界面不再画它**（它搬到"暂停按钮左边"，由 `level_intro.gd` 画：
##         面板收起来之后那个按钮还要留在屏幕上，见设计文档 11.13.5）。
##   6. *"植物预览块预期为显示玩家的最后一次操作（任何操作）选中的植物（只有在刚刚
##      进入关卡的时候才会默认显示向日葵），无论玩家是把一个植物携带进了卡槽，
##      还是取消携带，还是点击一个植物但它被发现在本关中不可用，等等。"*
##      -> `note_operation()` 是**唯一**入口，每一次"玩家碰了某一株"都走它。
##
## ── 三段式的坐标（`layout()` 是**纯静态算式**，自测直接喂一个矩形断言）──────
##   ```
##   ┌──────────┬───────────────────────────────────────┬──────────────┐
##   │ 左侧 15% │ 中间 65%                              │ 右侧 20%     │
##   │ ┌──────┐ │  ┌─────────────────────────────────┐  │              │
##   │ │☀ 3   │ │  │ 上 10% 留空（查看图鉴）         │  │ （留空 10%） │
##   │ ├──────┤ │  ├─────────────────────────────────┤  │ 本关会出的   │
##   │ │常规  │ │  │ 10%~40% 预览块（名字 / 空框 /   │  │ 僵尸（悬停 / │
##   │ │卡槽  │ │  │          简介 / 查看图鉴）      │  │ 按住看名字   │
##   │ │5 个  │ │  ├─────────────────────────────────┤  │ 与简介；浮层 │
##   │ │（点  │ │  │ 40%~100% 已解锁的植物卡网格     │  │ 在**左方**） │
##   │ │一下  │ │  │（页签 + 重选上次 / 清空 / 开始）│  │              │
##   │ │取消）│ │  └─────────────────────────────────┘  │              │
##   │ └──────┘ │                                       │              │
##   └──────────┴───────────────────────────────────────┴──────────────┘
##   ```
##   ⚠ 左侧那一叠卡槽**跟着页签走**（常规 5 槽 / 奇兵 3 槽），因此切页签时左边的
##     高度会变 —— 这是业主第 43 轮续明确要求的形状。
##
## ── 它不做什么 ──────────────────────────────────────────────
##   不认识存档、不认识关卡表、不认识"当前关卡会出哪些僵尸"的**推导规则**：
##   三样东西都由调用方（`gameplay/battle/level_intro.gd`）算好后注入。
##
## 实现约定：不使用 class_name，一律通过
##   const SeedSelectPanel = preload("res://ui/seed_select_panel.gd")
## 引用。

const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）：本界面每一行字都走它
const TextDraw = preload("res://core/text_draw.gd")
const TextEscapes = preload("res://core/text_escapes.gd")
## GUI 缩放的唯一入口（第 39/42 轮：几何量写设计像素，绘制时乘倍率）
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## **会自己消失的提示**（第 41 轮）：本界面的"图鉴还没做"等原因共用它
const FadingMessage = preload("res://core/fading_message.gd")
## 植物类型的唯一清单：卡牌底色与"进哪一组"都在它里面
const PlantTypes = preload("res://core/plant_types.gd")
const PlantFoodBank = preload("res://core/plant_food_bank.gd")

# ---------------------------------------------------------------------------
# 信号与动作
# ---------------------------------------------------------------------------

## 玩家点了"开始游戏"（参数是两组植物数据，顺序 = 玩家看到的顺序）。
## 调用方负责把名单写进玩家档案、按它建两列卡槽、然后开始这一局。
signal lineup_confirmed(plants: Array, special_plants: Array)
## 玩家点了某个"外围动作"（查看图鉴）——本界面管不了它们，
## 由 `gameplay/battle/level_intro.gd` 接手。
##
## ⚠ **没有"暂停"**：第 42 轮续起全程共用界面右上角那一个暂停按钮
##   （`ui/speed_controls.gd` 的 `set_compact()`），本界面不画也不管。
## ⚠ **也没有"预览战场"**（第 43 轮续）：它搬到暂停按钮左边、由 `level_intro.gd` 画
##   —— 那里才是"面板收起来之后还要留在屏幕上"的那个位置（见设计文档 11.13.5）。
signal action_requested(action: StringName)

const ACTION_CODEX := &"codex"

## 两个页签（= 两列卡槽的分组，值就是 `PlantTypes.slot_group()` 的返回值）
const TAB_PLANTS := &"ordinary"
const TAB_SPECIAL := &"special"
const TAB_KEYS := {
	TAB_PLANTS: "ui.seedselect.tab.plants",
	TAB_SPECIAL: "ui.seedselect.tab.special",
}

# ---------------------------------------------------------------------------
# ⭐ 一个开关：植物卡的"悬停 / 按住显示简介面板"
# ---------------------------------------------------------------------------
##
## 业主第 42 轮续：*"现在请始终禁用悬停/按住期间展示简介面板。"*
##
## 做成一个常量而不是把代码删掉，是因为他明确说了这是**现在**的界面逻辑调整
## （原话："现在我打算修改选卡界面的界面逻辑，所以现在请始终禁用……"）——
## 留着它，将来想恢复只需要把这一行改成 `true`。
##
## ⚠ 注意它只管**植物卡**：右侧僵尸的悬停 / 按住简介是业主新要求的功能，
##   由 `gameplay/battle/level_intro.gd` 的 `SHOW_ZOMBIE_INFO` 控制。
const SHOW_PLANT_INFO := false

# ---------------------------------------------------------------------------
# 三段式的比例（业主："比例暂定为 15:65:30"）
# ---------------------------------------------------------------------------
#
# ⚠⚠ **右段的常量必须写 `0.20`，不是 `0.30`。**
#   业主给的 "15:65:30" 是**相对关系**的写法，而屏幕宽是 **100%** ——
#   左边 15% + 中间 65% 之后，右边剩下的就是 **20%**。
#   第 42 轮续我照字面把三个常量写成 0.15 / 0.65 / 0.30（合计 **1.10**），
#   于是三段加起来比屏幕还宽 **48 像素**、右段整块跑到屏幕外 ——
#   自测里那条"三段之和 + 两条缝 = 屏宽"当场把它抓了出来。
#
#   要调整时**务必让三个数加起来正好等于 1.0**（自测里有一条断言专门查它）。

const RATIO_LEFT := 0.15
const RATIO_MIDDLE := 0.65
## 右段 = 100% − 15% − 65%（业主口中的 "30" 是与中间那一段相比的写法）
const RATIO_RIGHT := 0.20
## 中间那一段里"上面留空"的比例（业主："中间部分的上面 10% 留空"）
const MIDDLE_TOP_BLANK_RATIO := 0.10
## 中间那一段里"预览块"占的比例（业主："10%~40% 的区域用来展示……预览块"）
const MIDDLE_PREVIEW_RATIO := 0.30
## 三段之间留一点缝，免得两块的描边贴在一起
const SECTION_GAP := 2.0

# ---------------------------------------------------------------------------
# 三段**错峰**滑入（第 43 轮续）
# ---------------------------------------------------------------------------
#
# 业主：*"所有的选卡组件应当从屏幕下方从左到右先后错峰同时向上滑入屏幕（左侧的阳光数
# 和植物卡槽先滑入，不等它完全滑入，极短延迟后让中间的选卡部分滑入，极短延迟后让
# 右边的出怪展示部分滑入），而不是像现在这样从右向左同时滑入。"*
#
# 于是：三段各自**从屏幕下方**升上来，起步时间依次推后 `SLIDE_STEP`，
# 每段自己用 `SLIDE_SPAN` 走完 —— 因此 `2 * SLIDE_STEP + SLIDE_SPAN` 必须正好是 1.0
# （`-- --verify` 有一条检查专门盯它，与"三段比例之和"同一个道理）。

## 相邻两段之间的起步延迟（占整段滑入的比例；0.28 ≈ 0.25 秒）
const SLIDE_STEP := 0.28
## 每一段自己滑完用掉的比例
const SLIDE_SPAN := 0.44

# ---------------------------------------------------------------------------
# 尺寸（**设计像素**，第 39 轮口径：绘制/命中时统一乘 GUI 缩放）
# ---------------------------------------------------------------------------

## 卡槽里一张卡的尺寸（与游戏里左侧卡槽的观感一致）
const SLOT_SIZE := Vector2(52.0, 26.0)
const SLOT_GAP := 3.0
## 卡槽区距左边缘 / 距上边缘
const SLOT_MARGIN_X := 5.0
const SLOT_TOP := 32.0
## 两列卡槽之间的小标题高度
const SLOT_LABEL_HEIGHT := 11.0
## 卡槽区里"左侧那段的上方留白"占左段高度的比例（= 资源数那一块的高度）
##
## 业主第 43 轮续："屏幕左上角（植物卡槽上方）那块留白的位置应当可以看到本关开局时
## 玩家拥有的阳光数……或叶绿素数。" 因此这块留白**有内容**，不再是空的。
const SLOT_BLOCK_TOP_RATIO := 0.14
## 植物卡网格
const GRID_COLS := 4
const GRID_GAP := 4.0
## 网格里一张卡的尺寸（比卡槽里的大一点，便于看名字）
const CARD_SIZE := Vector2(70.0, 30.0)
## 顶部那一行（页签 + 重选上次 / 清空）与底部那一行（开始游戏）
const TAB_HEIGHT := 18.0
const ACTION_HEIGHT := 20.0
const ACTION_GAP := 4.0
## 预览块（在中间那一段的 10%~40% 里）
const PREVIEW_PADDING := 5.0
const PREVIEW_ART_HEIGHT_RATIO := 0.46
## 右侧僵尸区：一只僵尸占多高 / 名字与简介框
const ZOMBIE_ROW_HEIGHT := 34.0
## 右侧僵尸区**距屏幕顶端的留白比例**（业主第 43 轮续："大约 10%"，
## 免得和右上角的暂停按钮互相遮挡）。整块（小标题 + 条目）都在它之下。
const ZOMBIE_BLOCK_TOP_RATIO := 0.10
## 小标题那一行的高度
const ZOMBIE_HEADER_HEIGHT := 13.0
const ZOMBIE_BOX_PADDING := 4.0
const ZOMBIE_INFO_GAP := 6.0
## 名字与简介之间的间隔（业主第 43 轮续："间隔太小"）
const ZOMBIE_INFO_TITLE_GAP := 7.0
const INFO_BUTTON_HEIGHT := 13.0
## 左上角那个资源图标（阳光 / 叶绿素）的半径
const RESOURCE_ICON_RADIUS := 7.5

## 字号
const TITLE_FONT_SIZE := 8
const TAB_FONT_SIZE := 8
const LABEL_FONT_SIZE := 7
const NAME_FONT_SIZE := 8
const DESC_FONT_SIZE := 6
const WARN_FONT_SIZE := 6
const COST_FONT_SIZE := 7
const SLOT_FONT_SIZE := 6

# ---------------------------------------------------------------------------
# 配色
# ---------------------------------------------------------------------------

const COLOR_SCRIM := Color(0, 0, 0, 0.55)
const COLOR_PANEL := Color(0.13, 0.16, 0.20, 0.98)
const COLOR_PANEL_BORDER := Color(0.04, 0.05, 0.04, 1.0)
const COLOR_SECTION := Color(0.11, 0.14, 0.17, 0.98)
const COLOR_SECTION_EDGE := Color(0.20, 0.42, 0.20, 1.0)
const COLOR_TAB_ACTIVE := Color(0.36, 0.66, 0.30, 1.0)
const COLOR_TAB_IDLE := Color(0.18, 0.26, 0.20, 1.0)
const COLOR_TEXT := Color(1, 1, 1, 1)
const COLOR_TEXT_DIM := Color(0.72, 0.76, 0.74, 1.0)
const COLOR_TEXT_DARK := Color(0.06, 0.08, 0.06, 1.0)
const COLOR_OUTLINE := Color(0.03, 0.05, 0.03, 1.0)
const COLOR_SELECTED := Color(1.0, 0.97, 0.55, 1.0)
const COLOR_DIMMED := Color(0, 0, 0, 0.45)
## 被这一关禁用的植物：整张卡再压一层**偏灰**的遮罩（与"选满了"的纯黑不同）
const COLOR_BANNED_MASK := Color(0.16, 0.17, 0.18, 0.62)
## 锁图标（画一把小锁：一个 U 形锁梁 + 一个方锁体）
const COLOR_LOCK := Color(0.92, 0.92, 0.88, 1.0)
## "当前关卡不能使用 %s"那一行红字
const COLOR_WARN := Color(1.0, 0.32, 0.26, 1.0)
const COLOR_ART_FRAME := Color(0.30, 0.36, 0.34, 1.0)
const COLOR_ART_FILL := Color(0.20, 0.24, 0.23, 1.0)
const COLOR_START := Color(0.24, 0.62, 0.26, 1.0)
const COLOR_START_HOVER := Color(0.32, 0.76, 0.34, 1.0)
const COLOR_START_DISABLED := Color(0.26, 0.28, 0.26, 1.0)
const COLOR_BUTTON := Color(0.24, 0.27, 0.31, 1.0)
const COLOR_BUTTON_HOVER := Color(0.34, 0.38, 0.43, 1.0)
const COLOR_BUTTON_DISABLED := Color(0.18, 0.19, 0.21, 1.0)
const COLOR_SLOT_EMPTY := Color(0.17, 0.20, 0.19, 0.85)
const COLOR_ZOMBIE_ROW := Color(0.15, 0.13, 0.18, 0.92)
const COLOR_ZOMBIE_ROW_HOVER := Color(0.22, 0.19, 0.26, 0.95)
## 阳光 / 叶绿素消耗圆的颜色（与 `ui/seed_pack.gd` 同一套）
const SUN_COLOR := Color("#f5d21a")
## ⚠ 与 `ui/seed_pack.gd` 的 `PLANT_FOOD_COST_COLOR` **必须是同一个值**
const PLANT_FOOD_COST_COLOR := Color("#8b2fd6")
const COST_COLOR_OK := Color(0, 0, 0)
const COST_COLOR_POOR := Color("#c62828")
const COST_COLOR_PLANT_FOOD := Color(1, 1, 1)
const SUN_RADIUS := 5.0
const SUN_MARGIN := 3.0

## 预览块里"缺省展示哪一株"（业主："如果玩家不曾选中任何植物，那么缺省值为向日葵"）
const DEFAULT_PREVIEW_ID := &"sunflower"
const DEFAULT_PREVIEW_PATH := "res://data/plants/sunflower.tres"


# ---------------------------------------------------------------------------
# 状态
# ---------------------------------------------------------------------------

var _screen_ui = null
## 本关**可用**的植物（顺序 = 关卡里 `available_plants` 的顺序）
var _available: Array = []
## 本关**禁用携带**的植物（`LevelData.banned_plants`；元素是植物数据）
var _banned: Array = []
## 本关会出的僵尸名单（`[{"zombie": Resource, "count": N}]`，由调用方注入）
var _zombies: Array = []
## **本关开局时玩家拥有的资源数**（第 43 轮续）：`{TAB_PLANTS: 阳光, TAB_SPECIAL: 叶绿素}`
## —— 由调用方注入（本界面不认识阳光系统），画在左段上方那块留白里。
var _resources: Dictionary = {}
## 玩家**已经选中的**两组（元素是植物数据，顺序 = 加进来的顺序）
var _chosen_plants: Array = []
var _chosen_specials: Array = []
## 两组的卡槽数（常规 5 / 奇兵 3，由调用方注入）
var _slots_plants: int = 1
var _slots_specials: int = 0
## 当前页签
var _tab: StringName = TAB_PLANTS
## 预览块里显示哪一株（= 玩家最后一次操作的植物；没有则缺省向日葵）
var _preview: Resource = null
## 鼠标悬停在哪张卡上（`_hover_index` 在**当前页**的网格里；-1 = 没有）
var _hover_index: int = -1
## 鼠标悬停在哪只僵尸上（下标；-1 = 没有）
var _hover_zombie: int = -1
## **按住**着哪只僵尸（触屏长按 / 鼠标按住期间看简介；-1 = 没有）
var _press_zombie: int = -1
var _pressing: bool = false
## 提示（"至少带一株常规植物"之类），走 `core/fading_message.gd` 的统一寿命
var _toast := FadingMessage.new()
## 整块界面的**滑入进度**：1 = 完全在屏幕右边缘外面，0 = 就位
var _slide: float = 0.0
## 面板当前"收起来了"（查看草坪）：不画、不吃鼠标
var _collapsed: bool = false
## 一个"缺省预览"的兜底资源（向日葵；加载不到就为 null）
var _default_preview: Resource = null


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

## 由 `gameplay/battle/level_intro.gd` 在 `add_child()` **之前**调用。
##
## `available` 是本关可用的植物（关卡数据里的那一份，**不要**在这里过滤，
## 本类会按类型自己分组）；`slots` 是字典 `{TAB_PLANTS: 5, TAB_SPECIAL: 3}`；
## `banned` 是本关禁用携带的植物（可以不传）；
## `zombies` 是本关会出的僵尸名单（`[{"zombie":..,"count":N}]`，可以不传）；
## `resources` 是两组各自"开局时玩家拥有的资源数"（第 43 轮续，可以不传）。
func setup(screen_ui_layer, available: Array, slots: Dictionary,
		banned: Array = [], zombies: Array = [], resources: Dictionary = {}) -> void:
	_screen_ui = screen_ui_layer
	_available = available
	_banned = banned
	_zombies = zombies
	_resources = resources
	_slots_plants = maxi(1, int(slots.get(TAB_PLANTS, 1)))
	_slots_specials = maxi(0, int(slots.get(TAB_SPECIAL, 0)))
	if ResourceLoader.exists(DEFAULT_PREVIEW_PATH):
		_default_preview = load(DEFAULT_PREVIEW_PATH)
	# 缺省预览：业主指定的向日葵（若这一关连它都没有，就退回这一页的第一株）
	_preview = _default_preview
	if _preview == null:
		var list := group_plants(TAB_PLANTS)
		if not list.is_empty():
			_preview = list[0]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 有奇兵植物就默认停在常规页；没有就停在奇兵页（那时常规页也没东西可选）
	_tab = TAB_PLANTS if has_tab(TAB_PLANTS) else TAB_SPECIAL
	_layout()
	# ⚠ 第 40 轮的教训（HANDOFF 4.28）：可见虚拟范围一变就要重排，而且
	#   屏幕 UI 层已经会广播 `on_gui_scale_changed()` —— 组件不必自己接信号，
	#   但"单独实例化本控件"（无头自测）时也需要正确，因此这里接一道兜底。
	if get_viewport() != null:
		get_viewport().size_changed.connect(_layout)


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）
func on_gui_scale_changed() -> void:
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# ⭐ 三段式的**唯一**几何算式（纯静态，自测直接喂一个矩形断言）
# ---------------------------------------------------------------------------

## 把屏幕切成左 / 中 / 右三段，并算出中间那一段里的四个纵向分区。
##
## `progress` = 三段错峰滑入的进度（0 = 三段都还在屏幕下方，1 = 全部就位）。
##
## 返回：
##   `left` / `middle` / `right` —— 三段各自的矩形（**屏幕坐标**，**已含滑入偏移**）
##   `middle_blank`  —— 中间那一段"上面 10% 留空"的那一块
##   `middle_preview`—— 10%~40%：预览块
##   `middle_grid`   —— 40%~100%：植物卡网格（含顶部页签行与底部动作行）
##
## ⚠ 比例只在这一处；`SECTION_GAP` 从两段之间扣掉（描边不贴在一起）。
##
## ⚠⚠ **滑入偏移必须在这里加**（第 42 轮续的教训）：绘制与命中判定都走本函数，
##    因此"看到的"与"点得到的"永远一致。第 42 轮续的探针实测过反面教材 ——
##    偏移只在绘制里减，`set_slide(0.5)` 之后屏幕上已经移了 240 像素、命中判定还停在原地。
static func layout(bounds: Rect2, scale: float, progress: float = 1.0) -> Dictionary:
	var k := maxf(0.01, scale)
	var gap := SECTION_GAP * k
	# ⚠ 比例算的是**整屏宽**，而两段之间那条缝要从两侧的段里各扣掉一半 ——
	#   否则"三段之和 + 两条缝"会**超过屏宽**（第 42 轮续自测当场抓到：
	#   523.6 > 480，右段整块跑到屏幕外面）。
	var left_w := bounds.size.x * RATIO_LEFT - gap * 0.5
	var middle_w := bounds.size.x * RATIO_MIDDLE - gap
	var right_w := bounds.size.x * RATIO_RIGHT - gap * 0.5
	# 三段**各自**从屏幕下方滑上来（左 -> 中 -> 右，依次推后 `SLIDE_STEP`）
	var height := bounds.size.y
	var left := Rect2(Vector2(bounds.position.x,
		bounds.position.y + section_slide_offset(progress, 0, height)),
		Vector2(left_w, height))
	var middle := Rect2(Vector2(left.end.x + gap,
		bounds.position.y + section_slide_offset(progress, 1, height)),
		Vector2(middle_w, height))
	var right := Rect2(Vector2(middle.end.x + gap,
		bounds.position.y + section_slide_offset(progress, 2, height)),
		Vector2(right_w, height))
	var blank_h := middle.size.y * MIDDLE_TOP_BLANK_RATIO
	var preview_h := middle.size.y * MIDDLE_PREVIEW_RATIO
	var blank := Rect2(Vector2(middle.position.x, middle.position.y),
		Vector2(middle.size.x, blank_h))
	var preview := Rect2(Vector2(middle.position.x, blank.end.y),
		Vector2(middle.size.x, preview_h))
	var grid := Rect2(Vector2(middle.position.x, preview.end.y),
		Vector2(middle.size.x, maxf(0.0, middle.end.y - preview.end.y)))
	return {
		"left": left, "middle": middle, "right": right,
		"middle_blank": blank, "middle_preview": preview, "middle_grid": grid,
	}


## **第 `index` 段（0 左 / 1 中 / 2 右）现在应当向下偏移多少像素**（纯静态，可断言）。
##
## `progress` = 整段滑入的进度（0 = 刚开始，1 = 全部就位）；`height` = 屏幕高。
##
## 三段**依次起步**（错峰 `SLIDE_STEP`）、每段自己用 `SLIDE_SPAN` 走完，并且各自
## **缓出**（起步快、收尾稳住）—— 业主："从屏幕下方从左到右先后错峰同时向上滑入屏幕"。
static func section_slide_offset(progress: float, index: int, height: float) -> float:
	var start := float(maxi(0, index)) * SLIDE_STEP
	var local := clampf((clampf(progress, 0.0, 1.0) - start)
		/ maxf(0.0001, SLIDE_SPAN), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - local, 3.0)
	return height * (1.0 - eased)


func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


func _fs(base: int) -> int:
	return base if _screen_ui == null else _screen_ui.font_size(base)


## 现在的三段矩形（**含错峰滑入的偏移**）。
##
## ⚠ **必须带上滑入偏移**：绘制与命中判定都走这一个入口，否则"滑入过程中看到的"与
##   "点得到的"会差一个偏移量（第 42 轮续的探针实测：`set_slide(0.5)` 之后
##   `sections()` 还停在 73，而屏幕上的东西已经移了 240 像素）。
##   修法就是"把进度喂给唯一的几何算式 `layout()`"。
func sections() -> Dictionary:
	return layout(visible_bounds(), _k(), 1.0 - _slide)


## 本界面覆盖的矩形：**整屏**（滑入时三段是从屏幕下方升上来的）
func visible_bounds() -> Rect2:
	var rect := get_viewport().get_visible_rect()
	if rect.size.x <= 0.0:
		rect = Rect2(Vector2.ZERO, Vector2(480.0, 270.0))
	return rect


# ---------------------------------------------------------------------------
# 玩家需要自己选吗（**唯一**判据，调用方与自测都问它）
# ---------------------------------------------------------------------------

## 这一关有几种植物属于 `group` 那一组（**被禁用的也算**：它们看得见、只是不能带）
func group_size(group: StringName) -> int:
	var count := 0
	for plant in _available:
		if plant != null and PlantTypes.slot_group(plant.plant_type) == group:
			count += 1
	return count


## 这一组**能带**的植物（= 已解锁且没被这一关禁用）
func carriable_of(group: StringName) -> Array:
	var result: Array = []
	for plant in group_plants(group):
		if not is_banned(plant):
			result.append(plant)
	return result


## 这一组里所有可选的植物（顺序 = 关卡顺序；**含被禁用的**）
func group_plants(group: StringName) -> Array:
	var result: Array = []
	for plant in _available:
		if plant != null and PlantTypes.slot_group(plant.plant_type) == group:
			result.append(plant)
	return result


## 这一株被当前关卡禁用携带吗
func is_banned(plant: Resource) -> bool:
	if plant == null or _banned.is_empty():
		return false
	for entry in _banned:
		if entry == plant:
			return true
	return false


## **这一页要不要显示**（业主第 42 轮续："如果玩家没有解锁任何奇兵植物，
## 那么奇兵植物标签页被隐藏；否则奇兵植物标签页总是可查看并选取"）。
##
## 也就是：**判据只看"这一组有没有植物"**，与卡槽数、与"能不能带"都无关 ——
## 一株奇兵植物都没有时页签才隐藏。
func has_tab(group: StringName) -> bool:
	if group == TAB_PLANTS:
		return group_size(TAB_PLANTS) > 0
	return group_size(TAB_SPECIAL) > 0


## **这一关需要玩家自己挑卡吗**（两组都不需要 -> 调用方直接跳过选卡阶段）。
##
## 业主第 42 轮续：*"当且仅当常规植物的数量和奇兵植物的数量都小于等于对应的卡槽数的
## 情况下，才会跳过选卡、直接进入游戏。"*
##
## ⚠ 数量取**已解锁**的（`available_plants` 里属于该组的个数）：
##   被这一关禁用的植物**仍然算进数量**（玩家看得见它们，也就需要自己挑），
##   而"能不能带进卡槽"是另一件事（点它们不生效，见 `add_plant()`）。
static func needs_selection(available: Array, slots: Dictionary) -> bool:
	if not (available is Array):
		return false
	var plants := 0
	var specials := 0
	for plant in available:
		if plant == null:
			continue
		var group: StringName = PlantTypes.slot_group(plant.plant_type)
		if group == &"ordinary":
			plants += 1
		elif group == &"special":
			specials += 1
	return plants > int(slots.get(&"ordinary", 0)) or specials > int(slots.get(&"special", 0))


## **不需要玩家挑时，系统自动全带**（业主："而是默认自动全都带上"）。
##
## 返回两组植物数据（顺序 = 关卡里的顺序；**跳过被禁用的**，因为"全带"必须是带得进去的）。
static func auto_lineup(available: Array, banned: Array = []) -> Dictionary:
	var plants: Array = []
	var specials: Array = []
	for plant in available:
		if plant == null:
			continue
		if _is_in(plant, banned):
			continue
		var group: StringName = PlantTypes.slot_group(plant.plant_type)
		if group == &"ordinary":
			plants.append(plant)
		elif group == &"special":
			specials.append(plant)
	return {TAB_PLANTS: plants, TAB_SPECIAL: specials}


static func _is_in(plant: Resource, list: Array) -> bool:
	for entry in list:
		if entry == plant:
			return true
	return false


# ---------------------------------------------------------------------------
# 选卡（全部改动都经过这几个入口，因此"选满 / 去重"只有一份实现）
# ---------------------------------------------------------------------------

func chosen_of(group: StringName) -> Array:
	return _chosen_specials if group == TAB_SPECIAL else _chosen_plants


func slots_of(group: StringName) -> int:
	return _slots_specials if group == TAB_SPECIAL else _slots_plants


func contains(group: StringName, plant: Resource) -> bool:
	return chosen_of(group).has(plant)


## 把一株加进这一组。返回是否真的加进去了。
##
## 三种情况返回 false（都不改动名单）：
##   * 这一株被**当前关卡禁用**（业主："点击时不能被携带进入卡槽"）——
##     给一句红字级提示，而不是静默无效；
##   * 这一组卡槽满了；
##   * 已经在里面了。
func add_plant(group: StringName, plant: Resource, silent := false) -> bool:
	if plant == null or contains(group, plant):
		return false
	if is_banned(plant):
		if not silent:
			_show_toast(tr("ui.seedselect.banned_hint") % tr(plant.name_key))
		return false
	if chosen_of(group).size() >= slots_of(group):
		if not silent:
			_show_toast(tr("ui.seedselect.full") % tr(plant.name_key))
		return false
	chosen_of(group).append(plant)
	note_operation(plant)
	if not silent:
		_toast.clear()
	return true


## **记一次"玩家的操作碰了某一株植物"** —— 预览块显示的**唯一**入口（第 43 轮续）。
##
## 业主：*"植物预览块预期为显示玩家的最后一次操作（任何操作）选中的植物（只有在刚刚
## 进入关卡的时候才会默认显示向日葵），无论玩家是把一个植物携带进了卡槽，还是取消携带，
## 还是点击一个植物但它被发现在本关中不可用，等等。"*
##
## 因此**成败无关**：只要玩家的这一下指向了某一株（点它 / 点它所在的卡槽），
## 预览块就换成它。于是"点了一株这一关禁用的植物"也会更新预览块 ——
## 那正是业主点名的情况。
##
## ⚠ 只有"进入关卡时"才回到缺省向日葵（`setup()` 里的初值），此后预览块
##   只会被玩家的操作改写（清空 / 重选上次也不重置它）。
func note_operation(plant: Resource) -> void:
	if plant == null or _preview == plant:
		return
	_preview = plant
	queue_redraw()


## 把一株从这一组拿掉（不在里面时什么都不做）。
##
## 业主："玩家可以直接点击卡槽来取消选择卡槽中的一个植物（后面的植物向前顺延）"——
## "向前顺延"由 `Array.remove_at()` 天然满足（后面的元素整体前移一格）。
func remove_plant(group: StringName, plant: Resource) -> bool:
	return remove_at(group, chosen_of(group).find(plant))


## 按**卡槽下标**取消选择（左侧卡槽点击走它；越界返回 false）。
##
## ⚠ 预览块**不在这里**改（第 43 轮续）：业主的规则是"预览块跟着**玩家最后一次操作**
##   走"，而"取消携带"这一下要显示的正是**被拿掉的那一株**（不是"剩下的第一株"）。
##   因此由调用方（`_gui_input()`）在动手之前 `note_operation()`。
func remove_at(group: StringName, index: int) -> bool:
	var list := chosen_of(group)
	if index < 0 or index >= list.size():
		return false
	list.remove_at(index)
	queue_redraw()
	return true


## 点一张卡：已经选中的拿掉，没选中的加进来（被禁用的永远加不进去）
func toggle_plant(group: StringName, plant: Resource) -> void:
	if contains(group, plant):
		remove_plant(group, plant)
	else:
		add_plant(group, plant)


## **一键清空**（两组一起清；业主那句"清空当前的选择"没有分组含义）
func clear_all() -> void:
	_chosen_plants.clear()
	_chosen_specials.clear()
	_toast.clear()
	queue_redraw()


## **一键重选上次的选择**（`ids` = 玩家档案里存的两组植物 id）。
##
## 返回是否真的恢复了任何东西。`ids` 全空 = "没有历史" -> 静默留空、**不报错**
## （业主的规格是"关掉自动重复就每次都留空"，而"留空"不是失败）；
## 只有"有历史、但这一关一株都用不上"才提示（`ui.seedselect.empty`）。
##
## ⚠ 顺序**按关卡顺序**（不是按存档顺序）；**被这一关禁用的会跳过**（带不进去）。
func apply_last_choice(ids: Dictionary) -> bool:
	clear_all()
	var wanted: Dictionary = {}
	for group in [TAB_PLANTS, TAB_SPECIAL]:
		var list: Array = ids.get(group, [])
		for id_text in list:
			wanted[String(id_text)] = true
	if wanted.is_empty():
		return false
	var restored := false
	for group in [TAB_PLANTS, TAB_SPECIAL]:
		for plant in group_plants(group):
			if not wanted.has(String(plant.id)):
				continue
			if add_plant(group, plant, true):
				restored = true
	if not restored:
		_show_toast(tr("ui.seedselect.empty"))
	queue_redraw()
	return restored


## 玩家确认的名单
func chosen_lineup() -> Dictionary:
	return {TAB_PLANTS: _chosen_plants.duplicate(), TAB_SPECIAL: _chosen_specials.duplicate()}


## 现在能不能开始（业主："至少选择一种常规植物，不用选满；奇兵植物则可以一个都不选"）
##
## ⚠ 如果这一关**本来就不需要**玩家挑常规植物（自动全带），那这一条自动成立。
func can_start() -> bool:
	if not _needs_plants():
		return true
	return not _chosen_plants.is_empty()


## 常规那一组需要玩家自己挑吗（= 已解锁的常规植物多于卡槽数）
func _needs_plants() -> bool:
	return group_size(TAB_PLANTS) > _slots_plants


# ---------------------------------------------------------------------------
# 布局（三段式的具体控件矩形）
# ---------------------------------------------------------------------------

## **左侧卡槽那一叠的起点 y** —— 只有**当前页签**那一叠（第 43 轮续）。
##
## 业主：*"奇兵植物的卡槽列表应当和常规植物一样位于左侧，玩家在常规植物和奇兵植物
## 页面之间互相切换时，左侧的卡槽随之在常规植物和奇兵植物的卡槽之间切换。"*
##
## 因此起点的算式里**没有"组"这个变量**：两叠用的是同一个位置，同一时刻只画一叠。
func slot_block_origin() -> Vector2:
	var left: Rect2 = sections()["left"]
	var k := _k()
	var y := left.position.y + left.size.y * SLOT_BLOCK_TOP_RATIO
	return Vector2(left.position.x + SLOT_MARGIN_X * k, roundf(y))


## **左上角那块留白**（= 卡槽上方；业主："可以看到本关开局时玩家拥有的阳光数……
## 或叶绿素数"）。它同时也是卡槽区起点以上的全部空间。
func resource_block_rect() -> Rect2:
	var left: Rect2 = sections()["left"]
	return Rect2(left.position, Vector2(left.size.x, left.size.y * SLOT_BLOCK_TOP_RATIO))


## 左侧卡槽里第 `index` 个槽的矩形（**含滑入偏移**）
func slot_rect(index: int) -> Rect2:
	var k := _k()
	var origin := slot_block_origin()
	var step := SLOT_SIZE.y * k + SLOT_GAP * k
	return Rect2(Vector2(origin.x, roundf(origin.y + SLOT_LABEL_HEIGHT * k
		+ float(index) * step)), SLOT_SIZE * k)


## 左侧那个小标题的矩形（"常规植物 3/5" 之类；跟着当前页签走）
func slot_label_rect() -> Rect2:
	var k := _k()
	var origin := slot_block_origin()
	var left: Rect2 = sections()["left"]
	return Rect2(origin, Vector2(left.size.x - SLOT_MARGIN_X * 2.0 * k,
		SLOT_LABEL_HEIGHT * k))


## 当前页签里显示出来的那些植物（网格里的顺序）
func visible_plants() -> Array:
	var all := group_plants(_tab)
	return all


## 第 `index` 张卡的矩形（**含滑入偏移**）
func card_rect(index: int) -> Rect2:
	var k := _k()
	var grid: Rect2 = sections()["middle_grid"]
	var card := CARD_SIZE * k
	var gap := GRID_GAP * k
	var top := grid.position.y + TAB_HEIGHT * k + 3.0 * k
	var column := index % GRID_COLS
	var row := index / GRID_COLS
	var x := grid.position.x + 4.0 * k + float(column) * (card.x + gap)
	return Rect2(Vector2(roundf(x), roundf(top + float(row) * (card.y + gap))), card)


## 顶部那一行：四个页签位（只有"有植物的组"才画出来）+ 重选上次 / 清空
func tab_rects() -> Dictionary:
	var k := _k()
	var grid: Rect2 = sections()["middle_grid"]
	var y := roundf(grid.position.y + 1.0 * k)
	var width := 74.0 * k
	var height := TAB_HEIGHT * k
	var x := grid.position.x + 4.0 * k
	var result := {}
	result[TAB_PLANTS] = Rect2(Vector2(x, y), Vector2(width, height))
	result[TAB_SPECIAL] = Rect2(Vector2(roundf(x + width + 4.0 * k), y),
		Vector2(width, height))
	# 右侧两个动作按钮贴住这一段的右边
	var small := 56.0 * k
	var gap := 4.0 * k
	var clear_rect := Rect2(Vector2(roundf(grid.end.x - 4.0 * k - small), y),
		Vector2(small, height))
	var last_rect := Rect2(Vector2(roundf(clear_rect.position.x - gap - small), y),
		Vector2(small, height))
	result[&"last"] = last_rect
	result[&"clear"] = clear_rect
	return result


## 底部那一行：开始游戏（贴中间那一段的右下角）
func start_rect() -> Rect2:
	var k := _k()
	var grid: Rect2 = sections()["middle_grid"]
	var width := 110.0 * k
	var height := ACTION_HEIGHT * k
	return Rect2(Vector2(roundf(grid.end.x - 4.0 * k - width),
		roundf(grid.end.y - 4.0 * k - height)), Vector2(width, height))


## **中间那一段右上角那片留白里的按钮**（现在只有"查看图鉴"）。
##
## ⚠ **暂停按钮不在这里**：全程共用界面右上角那一个（`ui/speed_controls.gd`）。
## ⚠ **"预览战场"也不在这里**（第 43 轮续）：业主 *"预览战场按钮被丢掉了。请在暂停按钮
##   左侧加上预览战场按钮。"* —— 它搬到暂停按钮左边、由 `level_intro.gd` 画。
##   理由是可点的时机：面板**收起来之后**那个按钮还必须留在屏幕上（否则玩家回不去），
##   而画在这里的按钮会跟着面板一起消失（见设计文档 11.13.5）。
func header_button_rects() -> Dictionary:
	var k := _k()
	var blank: Rect2 = sections()["middle_blank"]
	var height := TAB_HEIGHT * k
	var y := roundf(blank.position.y + (blank.size.y - height) * 0.5)
	var codex_w := 62.0 * k
	var codex := Rect2(Vector2(roundf(blank.end.x - 4.0 * k - codex_w), y),
		Vector2(codex_w, height))
	return {"codex": codex}


## 预览块（中间那一段的 10%~40%）
func preview_rect() -> Rect2:
	var block: Rect2 = sections()["middle_preview"]
	var k := _k()
	return block.grow(-PREVIEW_PADDING * k)


## **右侧整块（小标题 + 条目）的起点 y**：距屏幕顶端留空 `ZOMBIE_BLOCK_TOP_RATIO`。
##
## 业主第 43 轮续：*"选卡界面的'本关会出的僵尸'列表距离屏幕最上端应当留空（大约10%），
## 以免和暂停按钮互相遮挡。"*
func zombie_block_rect() -> Rect2:
	var right: Rect2 = sections()["right"]
	var k := _k()
	var top := right.position.y + right.size.y * ZOMBIE_BLOCK_TOP_RATIO
	return Rect2(Vector2(right.position.x, top),
		Vector2(right.size.x, right.size.y - right.size.y * ZOMBIE_BLOCK_TOP_RATIO))


## 右侧僵尸区里第 `index` 只的矩形（在小标题之下）
func zombie_rect(index: int) -> Rect2:
	var block := zombie_block_rect()
	var k := _k()
	var step := ZOMBIE_ROW_HEIGHT * k
	return Rect2(
		Vector2(block.position.x + 4.0 * k, roundf(block.position.y
			+ ZOMBIE_HEADER_HEIGHT * k + float(index) * step)),
		Vector2(block.size.x - 8.0 * k, step - 3.0 * k))


## 右侧僵尸的"名字 + 简介"浮层矩形：放在那一只的**左方**。
##
## 业主：*"鼠标悬停或按住僵尸期间可以查看僵尸的名字和简介"*；
## 第 43 轮续：*"在选卡界面中的僵尸的悬停提示框应当位于这个僵尸的左方，而非下方。"*
##
## 因此左方是**首选**位置（右段贴着屏幕右边，左边永远有地方）；纵向以那一只为中心，
## 最后整块夹进屏幕里 —— 浮层画在所有条目之上（见 `_draw_zombies()` 的两趟画法）。
func zombie_info_rect(index: int, size: Vector2) -> Rect2:
	var k := _k()
	var row := zombie_rect(index)
	var gap := ZOMBIE_INFO_GAP * k
	var bounds := visible_bounds().grow(-2.0 * k)
	var left_pos := Vector2(row.position.x - gap - size.x,
		row.get_center().y - size.y * 0.5)
	return Rect2(Vector2(
		clampf(left_pos.x, bounds.position.x,
			maxf(bounds.position.x, bounds.end.x - size.x)),
		clampf(left_pos.y, bounds.position.y,
			maxf(bounds.position.y, bounds.end.y - size.y))), size)


func _layout() -> void:
	if get_viewport() == null:
		return
	var rect := get_viewport().get_visible_rect()
	position = rect.position
	size = rect.size
	queue_redraw()


# ---------------------------------------------------------------------------
# 滑入（开场演出的最后一段）
# ---------------------------------------------------------------------------

## 滑入进度：1 = 三段都还在**屏幕下方**（完全没进来），0 = 就位。
##
## 业主第 43 轮续：*"所有的选卡组件应当从屏幕下方从左到右先后错峰同时向上滑入屏幕。"*
## 因此这里只是"整段进度"这**一个**数，三段各自的位置由
## `layout(..., progress)` -> `section_slide_offset()` 算 —— 错峰只写在一处。
func set_slide(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, _slide):
		return
	_slide = clamped
	queue_redraw()


func slide() -> float:
	return _slide


## **全屏遮罩现在的不透明度**（0 = 完全不遮，也就是"和正式游戏一样的亮度"）。
##
## ⚠ 它**必须**跟着滑入进度走 —— 这就是第 43 轮续修掉的"开场时画面莫名其妙变暗"：
##   选卡界面在开场演出期间就**已经在场景里了**（只是三段都滑在屏幕下方），
##   而第 42 轮续那一版**每一帧**都照画满屏 55% 黑，于是业主看到的正是
##   *"开场时，画面因未知原因而变暗了。预期为不应变暗，和实际游戏时亮度相同。"*
func scrim_alpha() -> float:
	return COLOR_SCRIM.a * clampf(1.0 - _slide, 0.0, 1.0)


# ---------------------------------------------------------------------------
# 交互
# ---------------------------------------------------------------------------

func _plant_at(point: Vector2) -> Resource:
	var list := visible_plants()
	for index in list.size():
		if card_rect(index).has_point(point):
			return list[index]
	return null


func _card_index_at(point: Vector2) -> int:
	var list := visible_plants()
	for index in list.size():
		if card_rect(index).has_point(point):
			return index
	return -1


## 点在了左侧哪个卡槽上（返回 `{"group": .., "index": ..}`；没点到返回 `{}`）。
##
## ⚠ 只认**当前页签**那一叠：第 43 轮续之后左边同时只画一叠，若还把另一组的槽算进来，
##   就会出现"点在一个看不见的槽上"（那些槽的矩形与当前这一叠**完全重合**）。
func _slot_at(point: Vector2) -> Dictionary:
	for index in slots_of(_tab):
		if slot_rect(index).has_point(point):
			return {"group": _tab, "index": index}
	return {}


func _zombie_at(point: Vector2) -> int:
	for index in _zombies.size():
		if zombie_rect(index).has_point(point):
			return index
	return -1


func _gui_input(event: InputEvent) -> void:
	if _collapsed:
		return
	var point := Vector2.ZERO
	if event is InputEventMouseMotion:
		point = (event as InputEventMouseMotion).position
		var index := _card_index_at(point)
		var zombie := _zombie_at(point)
		if index != _hover_index or zombie != _hover_zombie:
			_hover_index = index
			_hover_zombie = zombie
			# ⚠ 植物卡的"悬停显示简介面板"被业主**明确关掉了**（见 `SHOW_PLANT_INFO`）：
			#   悬停只改高亮，不改预览块。僵尸的悬停是**要求的功能**，照常显示。
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	point = mouse.position
	# ── 右键：清空"按住看简介"的状态（与游戏里"右键取消选中"同一套习惯）──
	if mouse.button_index == MOUSE_BUTTON_RIGHT:
		_pressing = false
		_press_zombie = -1
		queue_redraw()
		accept_event()
		return
	if mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mouse.pressed:
		# 松开：结束"按住看僵尸简介"
		if _pressing:
			_pressing = false
			_press_zombie = -1
			queue_redraw()
		return
	# 1) 左侧卡槽：点一下取消选择（后面的顺延）
	var slot := _slot_at(point)
	if not slot.is_empty():
		var group: StringName = slot["group"]
		var index: int = int(slot["index"])
		# 预览块先记下"玩家这一下碰的是哪一株"（哪怕这一下是取消携带）
		var list := chosen_of(group)
		if index >= 0 and index < list.size():
			note_operation(list[index])
		remove_at(group, index)
		accept_event()
		return
	# 2) 顶部那一行：页签 + 重选上次 / 清空
	var tabs := tab_rects()
	for group in [TAB_PLANTS, TAB_SPECIAL]:
		if has_tab(group) and (tabs[group] as Rect2).has_point(point):
			_set_tab(group)
			accept_event()
			return
	if (tabs[&"last"] as Rect2).has_point(point):
		action_requested.emit(&"last_choice")
		accept_event()
		return
	if (tabs[&"clear"] as Rect2).has_point(point):
		clear_all()
		accept_event()
		return
	# 3) 中间留白里的"查看图鉴"（"预览战场"不在这里，见 `header_button_rects()`）
	var header := header_button_rects()
	if header["codex"].has_point(point):
		action_requested.emit(ACTION_CODEX)
		accept_event()
		return
	# 4) 底部"开始游戏"
	if start_rect().has_point(point):
		_confirm()
		accept_event()
		return
	# 5) 右侧僵尸：**按住期间**看名字与简介（触屏长按也是这一条路）
	var zombie := _zombie_at(point)
	if zombie >= 0:
		_pressing = true
		_press_zombie = zombie
		queue_redraw()
		accept_event()
		return
	# 6) 植物卡：预览块先换成它，再加进 / 拿出卡槽
	#
	# ⚠ 顺序有意（第 43 轮续）：`note_operation()` 在 `toggle_plant()` **之前**，
	#   因此"点了一株带不进去的植物（被禁用 / 卡槽满了）"也会更新预览块 ——
	#   业主：*"无论玩家是把一个植物携带进了卡槽，还是取消携带，还是点击一个植物
	#   但它被发现在本关中不可用，等等。"*
	var plant := _plant_at(point)
	if plant != null:
		note_operation(plant)
		toggle_plant(_tab, plant)
		accept_event()
		return


func _set_tab(group: StringName) -> void:
	if _tab == group or not has_tab(group):
		return
	_tab = group
	_hover_index = -1
	queue_redraw()


## 玩家点了"开始游戏"。不满足条件时**只提示、不发信号**（静默无效是最糟的交互）。
func _confirm() -> void:
	if not can_start():
		_show_toast(tr("ui.seedselect.need_plant"))
		return
	var lineup := chosen_lineup()
	lineup_confirmed.emit(lineup[TAB_PLANTS], lineup[TAB_SPECIAL])


## 外部（`level_intro.gd`）用它代玩家点一次"开始游戏"（自测与将来的快捷键）
func confirm_from_outside() -> void:
	_confirm()


## 现在该显示哪只僵尸的简介（**按住优先，其次悬停**；都没有则 -1）
func info_zombie_index() -> int:
	if _pressing and _press_zombie >= 0:
		return _press_zombie
	return _hover_zombie


# ---------------------------------------------------------------------------
# 查看草坪：整块收起来 / 恢复
# ---------------------------------------------------------------------------

## 把整块界面收起来（业主："点一次，暂时收起选卡面板……整个画面的所有按钮
## （暂停按钮和查看草坪按钮除外）全部也暂时消失"）。
##
## ⚠ 收起时 `mouse_filter` 也要放到 `IGNORE`：否则它会继续吃掉战场上的点击。
func set_collapsed(value: bool) -> void:
	if _collapsed == value:
		return
	_collapsed = value
	visible = not value
	mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP
	if value:
		_pressing = false
		_press_zombie = -1
		_hover_zombie = -1
	queue_redraw()


func is_collapsed() -> bool:
	return _collapsed


## 弹出一条提示（`level_intro.gd` 也可以用它，例如"图鉴还没做"）
func show_toast(text: String) -> void:
	_show_toast(text)


# ---------------------------------------------------------------------------
# 提示
# ---------------------------------------------------------------------------

func _show_toast(text: String) -> void:
	_toast.show(text)
	set_process(true)
	queue_redraw()


## 当前提示文本（空 = 没有提示）。调试读数与自测用它。
func toast() -> String:
	return _toast.text


func _process(delta: float) -> void:
	if not _toast.is_visible():
		set_process(false)
		return
	# 提示的寿命走**界面自己的真实时间**（厘秒），见 `core/fading_message.gd`
	_toast.age(delta * 100.0)
	queue_redraw()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------
#
# ⚠ 所有几何量都是**设计像素 × GUI 缩放**；所有文字都走 `core/text_draw.gd`。
# ⚠ 三段是"先算矩形、再按矩形画"，而矩形**已经含错峰滑入的偏移**（`sections()` 里加的）。

func _draw() -> void:
	if _collapsed:
		return
	var k := _k()
	# ⚠ 三段的矩形**已经含滑入偏移**（见 `sections()`），这里不要再减一次 ——
	#   第 42 轮续的探针抓到过"两次偏移互相抵消、滑入看不出效果"。
	var parts := sections()
	# 1) 全屏遮罩（挡住草坪上的点击）
	#
	# ⚠⚠ **它必须跟着滑入一起淡入**（第 43 轮续修的真 bug）。第 42 轮续那一版
	#   在**每一帧**都画满屏 55% 黑，而选卡界面在开场演出期间就已经在场景里了
	#   （只是滑到屏幕外）—— 于是业主看到的是"开场时画面因未知原因变暗了，
	#   预期为不应变暗，和实际游戏时亮度相同"。
	#   现在遮罩的不透明度 = 滑入进度，于是演出期间屏幕亮度**与正式游戏完全一样**。
	var scrim := _fade(COLOR_SCRIM)
	scrim.a = scrim_alpha()
	if scrim.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), scrim, true)
	var font_bold := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	var font_regular := Fonts.regular()
	# 2) 三段底板
	for key in ["left", "middle", "right"]:
		var rect: Rect2 = parts[key]
		draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
		draw_rect(rect.grow(-1.0 * k), _fade(COLOR_SECTION), true)
	# 3) 左：资源数（卡槽上方那块留白）+ 卡槽现状（可点取消）
	_draw_resource_block(font_bold)
	_draw_slots(font_bold, font_regular)
	# 4) 中：页签行 -> 预览块 -> 植物卡网格 -> 开始游戏
	_draw_tabs(font_bold)
	_draw_plant_block(preview_rect(), _preview, font_bold, font_regular, true)
	_draw_grid(font_regular)
	_draw_start(font_bold)
	# 5) 右：本关会出的僵尸（悬停 / 按住看名字与简介）
	_draw_zombies(font_bold, font_regular)
	# 6) 提示（画在最上层）
	_draw_toast(font_bold)


## 把颜色按"整块界面的不透明度"淡化。
##
## ⚠ 本界面**没有** `_alpha` 这种整体淡入（第 42 轮续起改成**滑入**），
##   因此这里只做一层转发，便于将来要加淡入时只改一处。
func _fade(color: Color) -> Color:
	return color


# ---------------------------------------------------------------------------
# 左上角：这份"开局资源数"（阳光 / 叶绿素）
# ---------------------------------------------------------------------------

## 本页签对应的资源数（注入值；没注入时为 0）
func resource_count(group: StringName) -> int:
	return int(_resources.get(group, 0))


## **左上角那块留白**：按当前页签画"阳光数"或"叶绿素数"。
##
## 业主第 43 轮续：*"屏幕左上角（植物卡槽上方）那块留白的位置应当可以看到本关开局时
## 玩家拥有的阳光数（如果当前在常规植物页面，左侧是常规植物卡槽）或叶绿素数
## （如果当前在奇兵植物页面，左侧是奇兵植物卡槽）。"*
##
## 画法与卡牌右下角那个"消耗圆"**完全一致**（黄圆黑字 = 阳光 / 紫圆白字 = 叶绿素，
## 颜色常量也共用），因此玩家不需要学第二套记号。
func _draw_resource_block(font: Font) -> void:
	if font == null:
		return
	var k := _k()
	var rect := resource_block_rect()
	var wants_sun: bool = _tab != TAB_SPECIAL
	var radius := RESOURCE_ICON_RADIUS * k
	var center := Vector2(rect.position.x + rect.size.x * 0.5 - 14.0 * k,
		rect.get_center().y)
	draw_circle(center, radius,
		_fade(SUN_COLOR if wants_sun else PLANT_FOOD_COST_COLOR))
	draw_arc(center, radius, 0.0, TAU, 24, _fade(COLOR_PANEL_BORDER),
		maxf(1.0, k), true)
	# 数量写在圆的**右边**（圆里塞得下的字太小；这一块比卡牌上的消耗圆大）
	var text_rect := Rect2(Vector2(center.x + radius + 2.0 * k, rect.position.y),
		Vector2(maxf(1.0, rect.end.x - center.x - radius - 3.0 * k), rect.size.y))
	# 文案直接复用游戏内阳光 HUD 的那两条键：`阳光 %d` / `叶绿素 %d`（单一来源）
	var key := "ui.hud.plant_food" if not wants_sun else "ui.hud.sun"
	TextDraw.draw(self, font, tr(key) % resource_count(_tab),
		Vector2(text_rect.position.x, roundf(text_rect.position.y
			+ (text_rect.size.y - float(TextDraw.line_advance(_fs(LABEL_FONT_SIZE)))) * 0.5)),
		_fs(LABEL_FONT_SIZE), _fade(COLOR_TEXT), maxi(1, int(round(k))),
		_fade(COLOR_OUTLINE))


# ---------------------------------------------------------------------------
# 左：卡槽现状
# ---------------------------------------------------------------------------

## 左侧那一叠卡槽：**只画当前页签那一组**（第 43 轮续）。
##
## 业主：*"奇兵植物的卡槽列表应当和常规植物一样位于左侧，玩家在常规植物和奇兵植物
## 页面之间互相切换时，左侧的卡槽随之在常规植物和奇兵植物的卡槽之间切换。"*
func _draw_slots(font_bold: Font, font_regular: Font) -> void:
	# 小标题："常规植物 2 / 5" / "奇兵植物 0 / 3"
	var label_rect := slot_label_rect()
	var label := "%s %d / %d" % [tr(String(TAB_KEYS[_tab])),
		chosen_of(_tab).size(), slots_of(_tab)]
	TextDraw.draw_centered_in(self, font_bold, label, label_rect,
		_fs(LABEL_FONT_SIZE), _fade(COLOR_TEXT))
	for index in slots_of(_tab):
		var rect := slot_rect(index)
		var plant: Resource = null
		if index < chosen_of(_tab).size():
			plant = chosen_of(_tab)[index]
		if plant == null:
			# 空槽：只画一个暗色空框
			draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
			draw_rect(rect.grow(-1.0 * _k()), _fade(COLOR_SLOT_EMPTY), true)
			continue
		_draw_card_face(rect, plant, font_regular, false, false)
	# 底部一句提示：点卡槽可以取消
	var left: Rect2 = sections()["left"]
	var hint := Rect2(
		Vector2(left.position.x + 4.0 * _k(), left.end.y - 26.0 * _k()),
		Vector2(left.size.x - 8.0 * _k(), 22.0 * _k()))
	for line in _wrap(tr("ui.seedselect.slot_hint"), font_regular,
			_fs(DESC_FONT_SIZE), hint.size.x):
		TextDraw.draw(self, font_regular, line,
			Vector2(hint.position.x, roundf(hint.position.y)), _fs(DESC_FONT_SIZE),
			_fade(COLOR_TEXT_DIM), 0, Color(0, 0, 0, 0))
		hint.position.y += float(TextDraw.line_advance(_fs(DESC_FONT_SIZE)))


# ---------------------------------------------------------------------------
# 中：页签 / 预览 / 网格 / 开始
# ---------------------------------------------------------------------------

func _draw_tabs(font: Font) -> void:
	if font == null:
		return
	var rects := tab_rects()
	for group in [TAB_PLANTS, TAB_SPECIAL]:
		if not has_tab(group):
			continue
		var rect: Rect2 = rects[group]
		draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
		draw_rect(rect.grow(-1.0 * _k()),
			_fade(COLOR_TAB_ACTIVE if _tab == group else COLOR_TAB_IDLE), true)
		TextDraw.draw_centered_in(self, font, tr(String(TAB_KEYS[group])), rect,
			_fs(TAB_FONT_SIZE), _fade(COLOR_TEXT))
	_draw_button(rects[&"last"], tr("ui.seedselect.last"), font, true)
	_draw_button(rects[&"clear"], tr("ui.seedselect.clear"), font, true)


## 植物卡网格（只画当前页签那一组；**含被禁用的**，它们置灰 + 锁图标）
func _draw_grid(font_regular: Font) -> void:
	var list := visible_plants()
	var chosen := chosen_of(_tab)
	var slots := slots_of(_tab)
	var full: bool = chosen.size() >= slots
	for index in list.size():
		var plant: Resource = list[index]
		var rect := card_rect(index)
		var selected: bool = chosen.has(plant)
		var banned := is_banned(plant)
		var hovered: bool = index == _hover_index
		_draw_card_face(rect, plant, font_regular, selected, hovered)
		# 被这一关禁用：整张卡再压一层偏灰的遮罩 + 一把小锁
		if banned:
			draw_rect(rect.grow(-1.0 * _k()), _fade(COLOR_BANNED_MASK), true)
			_draw_lock(Rect2(rect.position + Vector2(rect.size.x - 12.0 * _k(),
				2.0 * _k()), Vector2(9.0 * _k(), 11.0 * _k())))
		elif full and not selected:
			# 选满之后没被选中的卡压暗（"点不动了"要看得出来）
			draw_rect(rect.grow(-1.0 * _k()), _fade(COLOR_DIMMED), true)


## 一张"植物卡"的脸：类型底色 + 名字 + 消耗圆 + 选中 / 悬停态。
##
## 左卡槽、网格、预览块都用它，因此"卡片长什么样"只有一份实现。
func _draw_card_face(rect: Rect2, plant: Resource, font_regular: Font,
		selected: bool, hovered: bool) -> void:
	if plant == null:
		return
	var k := _k()
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(PlantTypes.card_color(plant.plant_type)), true)
	var name_rect := Rect2(rect.position + Vector2(3.0 * k, 1.0 * k),
		Vector2(rect.size.x - 6.0 * k, rect.size.y - 2.0 * k))
	TextDraw.draw_centered_in(self, font_regular, tr(plant.name_key), name_rect,
		_fs(SLOT_FONT_SIZE if rect.size.y < CARD_SIZE.y * k else NAME_FONT_SIZE),
		_fade(COLOR_TEXT_DARK))
	_draw_cost(rect, plant)
	if selected:
		draw_rect(rect.grow(-0.5 * k), _fade(COLOR_SELECTED), false, maxf(1.0, 2.0 * k))
		draw_rect(Rect2(rect.position + Vector2(2.0 * k, 2.0 * k),
			Vector2(6.0 * k, 6.0 * k)), _fade(COLOR_SELECTED), true)
	elif hovered:
		draw_rect(rect.grow(-0.5 * k), _fade(COLOR_TEXT), false, maxf(1.0, k))


## 卡牌右下角的消耗圆：**阳光**黄色黑字 / **叶绿素**紫色白字
func _draw_cost(rect: Rect2, plant: Resource) -> void:
	var k := _k()
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var radius := SUN_RADIUS * k
	var center := rect.end - Vector2(radius + SUN_MARGIN * k, radius + SUN_MARGIN * k)
	var wants_sun: bool = plant.has_sun_cost()
	var needs_sun: int = plant.sun_cost if wants_sun else 0
	draw_circle(center, radius,
		_fade(SUN_COLOR if wants_sun else PLANT_FOOD_COST_COLOR))
	draw_arc(center, radius, 0.0, TAU, 24, _fade(COLOR_PANEL_BORDER), maxf(1.0, k), true)
	var amount: int = plant.sun_cost if wants_sun else plant.plant_food_cost
	TextDraw.draw_centered_in_ink(self, font, str(amount),
		Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)),
		_fs(COST_FONT_SIZE),
		_fade(COST_COLOR_OK if wants_sun else COST_COLOR_PLANT_FOOD), 0,
		Color(0, 0, 0, 0), false)


## 一把小锁（被这一关禁用的植物上画它）。
##
## 形状：上面一个 U 形锁梁（`draw_arc` 画半圈）+ 下面一个方锁体。占位阶段不引入美术
## （12.6），因此用几个基本图形拼出来即可；真实美术接入后换成一个图标。
func _draw_lock(rect: Rect2) -> void:
	var k := _k()
	var body_h := rect.size.y * 0.55
	var body := Rect2(Vector2(rect.position.x, rect.end.y - body_h),
		Vector2(rect.size.x, body_h))
	# 锁梁：以锁体的上边缘中点为圆心，画上半圈
	var shackle_center := Vector2(rect.get_center().x, body.position.y)
	var radius := rect.size.x * 0.32
	draw_arc(shackle_center, radius, PI, TAU, 12, _fade(COLOR_LOCK), maxf(1.0, 1.5 * k), true)
	draw_rect(body, _fade(COLOR_LOCK), true)
	# 锁孔
	draw_rect(Rect2(Vector2(body.get_center().x - 1.0 * k, body.position.y + body_h * 0.3),
		Vector2(2.0 * k, body_h * 0.4)), _fade(COLOR_PANEL_BORDER), true)


## "开始游戏"按钮
func _draw_start(font: Font) -> void:
	if font == null:
		return
	var rect := start_rect()
	var k := _k()
	var can: bool = can_start()
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(COLOR_START if can else COLOR_START_DISABLED), true)
	TextDraw.draw_centered_in(self, font, tr("ui.seedselect.start"), rect,
		_fs(TAB_FONT_SIZE), _fade(COLOR_TEXT if can else COLOR_TEXT_DIM))


# ---------------------------------------------------------------------------
# 一块"这一株是什么"的信息块（预览块）
# ---------------------------------------------------------------------------

## 植物名（**粗体**）+ 留给真实美术的空框 + 简介（**常规字重**）+ 查看图鉴按钮。
##
## 业主："展示植物名、展示植物范例图形（暂时还没有美术资源，所以空出一块地方就好）、
## 展示植物简介、跳转到图鉴界面查看植物详述"；
## 被这一关禁用时"简介下面加一行红字提示玩家：当前关卡不能使用 %s"。
func _draw_plant_block(rect: Rect2, plant: Resource, font_bold: Font,
		font_regular: Font, show_button: bool) -> void:
	if plant == null or rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return
	var k := _k()
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(Color(0.10, 0.13, 0.12, 1.0)), true)
	var inner := rect.grow(-3.0 * k)
	var button_height := INFO_BUTTON_HEIGHT * k if show_button else 0.0
	# 1) 植物名（粗体）
	var name_rect := Rect2(inner.position, Vector2(inner.size.x, 14.0 * k))
	TextDraw.draw_centered_in(self, font_bold, tr(plant.name_key), name_rect,
		_fs(NAME_FONT_SIZE), _fade(COLOR_TEXT))
	# 2) 左上角那个"范例图形"的空框（宽 34%，右边留给简介）
	var art_width := minf(inner.size.x * 0.34, 96.0 * k)
	var art_height := maxf(20.0 * k, minf(inner.size.y - name_rect.size.y - button_height
		- 6.0 * k, inner.size.y * PREVIEW_ART_HEIGHT_RATIO))
	var art := Rect2(Vector2(inner.position.x, name_rect.end.y + 2.0 * k),
		Vector2(art_width, art_height))
	draw_rect(art, _fade(COLOR_ART_FILL), true)
	draw_rect(art, _fade(COLOR_ART_FRAME), false, maxf(1.0, k))
	var body: Vector2 = plant.box_size()
	var factor: float = minf((art.size.x - 8.0 * k) / maxf(1.0, body.x),
		(art.size.y - 8.0 * k) / maxf(1.0, body.y))
	draw_rect(Rect2(art.get_center() - body * maxf(0.4, factor) * 0.5,
		body * maxf(0.4, factor)), _fade(PlantTypes.card_color(plant.plant_type)), true)
	# 3) 简介（常规字重，多行）—— 画在空框右边
	if font_regular == null:
		return
	var text_x := art.end.x + 4.0 * k
	var text_w := maxf(1.0, inner.end.x - text_x)
	var desc_bottom: float = inner.end.y - button_height - (2.0 * k if show_button else 0.0)
	var y := name_rect.end.y + 2.0 * k
	for line in _wrap(plant.resolved_description(), font_regular, _fs(DESC_FONT_SIZE),
			text_w):
		if y > desc_bottom:
			break
		TextDraw.draw(self, font_regular, line, Vector2(text_x, roundf(y)),
			_fs(DESC_FONT_SIZE), _fade(COLOR_TEXT_DIM), maxi(1, int(round(k))),
			_fade(COLOR_OUTLINE))
		y += float(TextDraw.line_advance(_fs(DESC_FONT_SIZE)))
	# 3b) 被这一关禁用：简介下面一行红字（业主指定的文案）
	if is_banned(plant):
		if y <= desc_bottom:
			TextDraw.draw(self, font_bold, tr("ui.seedselect.banned_hint") % tr(plant.name_key),
				Vector2(text_x, roundf(y)), _fs(WARN_FONT_SIZE), _fade(COLOR_WARN),
				maxi(1, int(round(k))), _fade(COLOR_OUTLINE))
			y += float(TextDraw.line_advance(_fs(WARN_FONT_SIZE)))
	# 4) "查看图鉴"按钮
	if show_button:
		var button := Rect2(
			Vector2(inner.position.x, inner.end.y - button_height),
			Vector2(inner.size.x, button_height))
		draw_rect(button, _fade(COLOR_PANEL_BORDER), true)
		draw_rect(button.grow(-1.0 * k), _fade(Color(0.24, 0.42, 0.62, 1.0)), true)
		TextDraw.draw_centered_in(self, font_bold, tr("ui.seedselect.codex"), button,
			_fs(TAB_FONT_SIZE), _fade(COLOR_TEXT))


# ---------------------------------------------------------------------------
# 右：本关会出的僵尸
# ---------------------------------------------------------------------------

## 一列僵尸条目（名字 + 一个占位方块），鼠标悬停或**按住**期间在其旁边弹名字与简介。
##
## ⚠ **必须分两趟画**：先画完所有条目，再画那个浮层。
##   第 42 轮续的探针抓到过：浮层"优先放在那一只下方"，而下方正是**下一条**的位置，
##   于是在同一次循环里后画的条目把浮层盖住了 —— 屏幕上看就是"悬停没反应"
##   （两张截图的字节数一模一样）。
func _draw_zombies(font_bold: Font, font_regular: Font) -> void:
	var right: Rect2 = sections()["right"]
	if font_bold == null:
		return
	# 小标题画在"整块留白 10% 之下"（业主："列表距离屏幕最上端应当留空（大约10%），
	# 以免和暂停按钮互相遮挡"）
	var block := zombie_block_rect()
	TextDraw.draw_centered_in(self, font_bold, tr("ui.seedselect.zombies"),
		Rect2(Vector2(block.position.x, block.position.y),
			Vector2(block.size.x, ZOMBIE_HEADER_HEIGHT * _k())),
		_fs(LABEL_FONT_SIZE), _fade(COLOR_TEXT))
	var shown: int = 0
	var info := info_zombie_index()
	var inner := right.grow(-2.0 * _k())
	# 第一趟：所有条目
	for index in _zombies.size():
		var zombie: Resource = (_zombies[index] as Dictionary).get("zombie")
		if zombie == null:
			continue
		var rect := zombie_rect(index)
		if not inner.intersects(rect):
			continue
		shown += 1
		var hovered: bool = index == info
		draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
		draw_rect(rect.grow(-1.0 * _k()),
			_fade(COLOR_ZOMBIE_ROW_HOVER if hovered else COLOR_ZOMBIE_ROW), true)
		# 一个"僵尸多大"的小方块（占位美术，真实资源接入后换掉）
		var body: Vector2 = zombie.box_size()
		var box_factor: float = minf((rect.size.y - 6.0 * _k()) / maxf(1.0, body.y), 1.4)
		var shown_size: Vector2 = body * box_factor
		var box := Rect2(Vector2(rect.position.x + 4.0 * _k(),
			rect.get_center().y - shown_size.y * 0.5), shown_size)
		draw_rect(box, _fade(Color(0.95, 0.25, 0.25)), true)
		draw_rect(box, _fade(COLOR_PANEL_BORDER), false, maxf(1.0, _k()))
		var name_rect := Rect2(Vector2(box.end.x + 4.0 * _k(), rect.position.y),
			Vector2(maxf(1.0, rect.end.x - box.end.x - 6.0 * _k()), rect.size.y))
		TextDraw.draw_centered_in(self, font_bold, tr(zombie.name_key), name_rect,
			_fs(LABEL_FONT_SIZE), _fade(COLOR_TEXT))
	if shown == 0:
		TextDraw.draw_centered_in(self, font_bold, tr("ui.seedselect.no_zombies"),
			Rect2(block.position, block.size), _fs(LABEL_FONT_SIZE),
			_fade(COLOR_TEXT_DIM))
		return
	# 第二趟：名字与简介浮层（画在所有条目之上）
	if info >= 0 and info < _zombies.size():
		_draw_zombie_info(info, font_bold, font_regular)


func _draw_zombie_info(index: int, font_bold: Font, font_regular: Font) -> void:
	var item: Dictionary = _zombies[index]
	var zombie: Resource = item.get("zombie")
	if zombie == null or font_regular == null:
		return
	var k := _k()
	var width = zombie_rect(index).size.x
	var padding := ZOMBIE_BOX_PADDING * k
	var title_h := float(TextDraw.line_advance(_fs(LABEL_FONT_SIZE)))
	# ⚠ 名字与简介之间要留出业主第 43 轮续要求的间隔（`ZOMBIE_INFO_TITLE_GAP`）
	var title_gap := ZOMBIE_INFO_TITLE_GAP * k
	var lines := _wrap(str(zombie.resolved_description()), font_regular,
		_fs(DESC_FONT_SIZE), width - padding * 2.0)
	var body_h := float(TextDraw.line_advance(_fs(DESC_FONT_SIZE))) * float(lines.size())
	var size := Vector2(width, padding * 2.0 + title_h + title_gap + body_h)
	var rect := zombie_info_rect(index, size)
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k), _fade(Color(0.09, 0.11, 0.14, 0.99)), true)
	TextDraw.draw_centered_in(self, font_bold, tr(zombie.name_key),
		Rect2(rect.position + Vector2(padding, padding), Vector2(width - padding * 2.0, title_h)),
		_fs(LABEL_FONT_SIZE), _fade(COLOR_TEXT))
	var y := rect.position.y + padding + title_h + title_gap
	for line in lines:
		TextDraw.draw(self, font_regular, line, Vector2(rect.position.x + padding, roundf(y)),
			_fs(DESC_FONT_SIZE), _fade(COLOR_TEXT_DIM), 0, Color(0, 0, 0, 0))
		y += float(TextDraw.line_advance(_fs(DESC_FONT_SIZE)))


# ---------------------------------------------------------------------------
# 通用绘制 / 文本工具
# ---------------------------------------------------------------------------

func _draw_button(rect: Rect2, label: String, font: Font, enabled: bool) -> void:
	if font == null:
		return
	var k := _k()
	draw_rect(rect, _fade(COLOR_PANEL_BORDER), true)
	draw_rect(rect.grow(-1.0 * k),
		_fade((COLOR_BUTTON if enabled else COLOR_BUTTON_DISABLED)), true)
	TextDraw.draw_centered_in(self, font, label, rect, _fs(TAB_FONT_SIZE),
		_fade(COLOR_TEXT if enabled else COLOR_TEXT_DIM))


## 提示条（画在"开始游戏"的上方，水平居中于中间那一段）
func _draw_toast(font: Font) -> void:
	if font == null or not _toast.is_visible():
		return
	var k := _k()
	var grid: Rect2 = sections()["middle_grid"]
	var start := start_rect()
	var box_height := 14.0 * k
	var box := Rect2(
		Vector2(grid.position.x + 4.0 * k, start.position.y - 3.0 * k - box_height),
		Vector2(maxf(1.0, grid.size.x - 8.0 * k), box_height))
	var fill := FadingMessage.COLOR_TEXT
	fill.a *= _toast.alpha()
	var outline := FadingMessage.COLOR_OUTLINE
	outline.a *= _toast.alpha()
	TextDraw.draw_centered_in(self, font, _toast.text, box, _fs(LABEL_FONT_SIZE),
		fill, maxi(1, int(round(2.0 * k))), outline)


## 按宽度逐字折行（本工程的文字都很短，逐字折行够用；行距由 `TextDraw` 决定）
func _wrap(text: String, font: Font, font_size: int, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	for paragraph in TextEscapes.lines(text):
		if paragraph == "":
			continue
		if font == null:
			lines.append(paragraph)
			continue
		var line := ""
		for index in paragraph.length():
			var ch := paragraph.substr(index, 1)
			var candidate := line + ch
			var width: float = font.get_string_size(
				candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			if line != "" and width > max_width:
				lines.append(line)
				line = ch
			else:
				line = candidate
		if line != "":
			lines.append(line)
	return lines


# ---------------------------------------------------------------------------
# 调试读数
# ---------------------------------------------------------------------------

func describe() -> String:
	return ("seed select tab=%s plants=%d/%d special=%d/%d banned=%d zombies=%d "
		+ "sun/leaf=%d/%d can_start=%s slide=%.2f preview=%s") % [
		String(_tab), _chosen_plants.size(), _slots_plants,
		_chosen_specials.size(), _slots_specials, _banned.size(), _zombies.size(),
		resource_count(TAB_PLANTS), resource_count(TAB_SPECIAL),
		str(can_start()), _slide,
		String(_preview.id) if _preview != null else "none"]
