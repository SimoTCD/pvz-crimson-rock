extends Control

## 植物卡槽（seed pack / 种子包）——路线图 B2。
##
## ── 一个控件，两列卡槽（第 34 轮泛化）────────────────────────
##   第 15~33 轮它只画"画面左侧那一竖列"。第 34 轮业主给了植物类型，
##   而类型决定"这一株进哪一个卡槽"：
##
##     · **普通植物卡槽**（左侧，原来的那一列）—— 底色蓝绿；
##     · **奇兵植物卡槽**（**画面右侧、悬浮在迷雾区之上**）—— 底色黄绿、
##       消耗画成**紫色的叶绿素圆**（业主："在右下角有一个紫色（而不是黄色）的圆圈，
##       上面以一个白色的居中数字来表示种植该植物所需要花费的叶绿素"）；
##     · **融合植物不能被携带** —— 两列都不出现（只能靠融合种出来）。
##
##   因此本类改成"**一个按类型过滤、可以左右两种锚定方式**的卡槽列"，
##   由 Battle 建两个实例（见 `gameplay/battle/battle.gd`）。
##   绘制、命中判定、冷却遮罩、次数显示全部只有一份实现。
##
## ── 布局（第 15 轮，Project Owner 指定）──────────────────────
##   - **竖排**（默认，也是本期唯一实现）：画面**左侧一竖列**，贴屏幕左边缘；
##   - **第一张卡距屏幕顶端 `CARD_TOP = 32`**：上面那 32 像素留给阳光数与进度条；
##   - 单卡 **48 × 28**（"躺着的矩形"），卡间距 `CARD_GAP`；
##   - **横排只留参数**（`LAYOUT_VERTICAL` / `LAYOUT_HORIZONTAL`），本期不实现；
##   - 卡槽数量**不写死**：取"这一列有几张卡"与"玩家卡槽数"的较小值
##     （⚠ **第 42 轮起多了一条来源**：选卡界面把玩家挑好的卡直接写进 `prebuilt`，
##     那时"带哪几张"就是玩家的决定，本类不再裁剪 —— 见 `prebuilt` 的说明）。
##   - **右侧那一列**从 `RIGHT_TOP` 起排：要在右上角三个按钮与叶绿素 HUD **之下**
##     （业主："需要给右上角的倍速功能和暂停功能提前让出位置"）。
##
## ── 一张卡上画什么 ──────────────────────────────────────────
##   1. **底色 = 这一株的植物类型的颜色**（`core/plant_types.gd` 的 `CARD_COLORS`）
##      + 深色描边；
##   2. 植物名（i18n 键的译文），居中放在**左上方**那块区域；
##   3. **右下角一个小圆**，圆内居中一个**粗体数字** = 消耗：
##      普通植物 = 黄色圆（阳光）+ 黑字（买得起黑、买不起红）；
##      奇兵植物 = **紫色圆（叶绿素）+ 白字**；
##   4. **每关剩余使用次数**（第 34 轮，只有"受次数限制"的卡才画）：
##      卡片**右上角**一个很小的 `×N` —— 否则玩家只知道"这张卡灰了"，
##      却不知道是"这一关用完了"；
##   5. **冷却遮罩**：黑色 25% 透明，从 12 点方向**顺时针**扫过"剩余冷却"的比例；
##   6. **不可种植遮罩**：整张卡再盖一层黑色 25% 透明（与冷却遮罩**叠加**，因此更暗）。
##
## ── 交互 ────────────────────────────────────────────────────
##   - 点卡牌 -> 交给**手**（`gameplay/battle/hand.gd`）选中；**不可用的卡点不动**
##     （并显示原因）；再点一次同一张 = 取消选中（那条规则住在 Hand 里）；
##   - 点草坪 -> 由 Battle 转发给 `try_plant(cell)`。
##
##   ⚠ 第 34 轮起"当前选中的是哪一张"不再存在本类里，而是问 Hand ——
##     于是"卡 / 铲子 / 叶绿素同时只有一个被选中"在结构上不可能被违反
##     （见 `gameplay/battle/hand.gd` 的文件头）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const GameConstants = preload("res://core/game_constants.gd")
const Fonts = preload("res://core/fonts.gd")
## 第 59 轮：按键提示（数字键 / QWER）
const KeyHints = preload("res://core/key_hints.gd")
const TimeFormat = preload("res://core/time_format.gd")
## GUI 缩放的唯一入口（第 39 轮：卡牌尺寸、间距、字号都要跟着它走）
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## 警告文本的 `\n` / `\\` 转义（第 40 轮）
const TextEscapes = preload("res://core/text_escapes.gd")
## **文字打印的唯一实现**（第 41 轮）：按墨迹居中、先描边再字身、行距都在它里面
const TextDraw = preload("res://core/text_draw.gd")
## **会自己消失的提示**（第 41 轮）：保持 2.5 秒 + 匀速淡出 0.5 秒，规则只有一份
const FadingMessage = preload("res://core/fading_message.gd")
## 植物类型的唯一清单（第 34 轮）：底色、可携带性、卡槽分组都在它里面
const PlantTypes = preload("res://core/plant_types.gd")
## 叶绿素的颜色（黄绿色）与"奇兵植物卡消耗圆"的颜色（紫色），第 34 轮
const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## 玩家的"手"（第 34 轮）：卡 / 铲子 / 叶绿素互斥的**唯一**状态。
## ⚠ 本类只在"没有被注入 Hand"时自己建一个（见 `_ensure_hand()`），
##   那样无头自测可以直接实例化本控件而不必先搭出整个战斗场景。
const Hand = preload("res://gameplay/battle/hand.gd")

## 布局方向（本期只实现竖排；横排只留参数，见 11.4）
const LAYOUT_VERTICAL := 0
const LAYOUT_HORIZONTAL := 1

## 卡槽列的锚定方式（第 34 轮）
const ANCHOR_LEFT := 0
const ANCHOR_RIGHT := 1

# ---------------------------------------------------------------------------
# 局前"携带编辑模式"（第 47 轮：选卡界面直接复用战斗里的这一列卡槽）
# ---------------------------------------------------------------------------
#
# ── 业主第 47 轮的原话要点 ──────────────────────────────────
#   *"选卡界面左上角的阳光显示和左侧卡槽，直接使用和实际进入关卡时的同一个卡槽和
#   阳光（同一批节点、同一套外观/位置/行为）。"*
#   *"toggle 常规/奇兵页签时，左侧照旧换成奇兵卡槽 + 叶绿素，但换的过程要有
#   依序错峰滑入滑出的动画。"*
#
# 因此本类多了几件只服务于"关卡开始之前"的能力，**正式战斗时它们全部是缺省值**：
#   1. `prebattle_edit`：显示面板里那份**当前名单**（可以为空），点卡 = 请求移除，
#      不把卡放进"手"（战斗里点卡是"选中去种"，语义完全不同）；
#   2. `prebattle_dock`：把**奇兵那一列**临时停到左列的位置上（页签切换时用）——
#      坐标只从本类自己的 `CARD_LEFT` / `CARD_TOP` 来，别处不许写死新坐标；
#   3. `set_prebattle_reveal()`：逐卡错峰从屏幕下方滑入 / 滑出（入场与页签切换共用）；
#   4. `set_prebattle_empty_alpha()`（第 52 轮）：空卡槽跟着右侧的预览僵尸一起淡出。

## 停靠方式：按自己的 `anchor` 站（= 正式战斗的位置）
const DOCK_OFFICIAL := 0
## 停靠方式：永远站**左列**的位置（第 47 轮：奇兵卡槽在奇兵页签时临时挪到左边）
const DOCK_LEFT_COLUMN := 1

## **局前逐卡错峰**里"一张卡自己走完"占整段的比例。
##
## 第 i 张卡的窗口是 `[i * step, i * step + REVEAL_SPAN]`，其中
## `step = (1 - REVEAL_SPAN) / max(1, 张数 - 1)` —— 于是**最后一张恰好在进度 1.0 收尾**
## （张数怎么变都不会"滑完了还空等"）。退场就是把同一个进度往回走：
## 最后一张先滑走、第一张最后走，正好是入场的镜像（与选卡面板三段滑动的做法一致）。
const REVEAL_SPAN := 0.55

## **局前携带编辑模式**下玩家点了某张已经携带的卡 = 请求把它从名单里拿掉（第 47 轮）。
##
## ⚠ 本类**不认识名单**（名单、预览块、页签都在 `ui/seed_select_panel.gd` 里，那是
##   唯一的数据源），因此这里只报信，由面板决定"从哪一组里移除、预览块改成谁"。
signal prebattle_remove_requested(plant: Resource)

## **全局卡槽序号的基数**（第 34 轮）。
##
## ── 为什么需要它 ────────────────────────────────────────────
##   冷却与使用次数都按"卡槽"记账（第 24 / 34 轮），而两列卡槽各自的数组下标
##   都从 0 开始 —— 不区分就会让"左列第 0 张"和"右列第 0 张"共用同一个账户。
##   基数把两列的序号错开，于是键（`"slot:N"`）天然唯一。
const SLOT_BASE_LEFT := 0
const SLOT_BASE_RIGHT := 100

## 单卡尺寸（虚拟像素）：48 宽 × 28 高 = 业主希望的尺寸
const CARD_SIZE := Vector2(48, 28)
## 卡间距
const CARD_GAP := 2.0
## 第一张卡距屏幕顶端（上面留给阳光数与进度条）
const CARD_TOP := 32.0
## 距屏幕左边缘
const CARD_LEFT := 4.0
## 右列距屏幕**右**边缘的边距
const RIGHT_MARGIN := 4.0
## 右列第一张卡距屏幕顶端的距离。
##
## = 右上角三个按钮（约 8~26）+ 叶绿素 HUD 那一行（28~42）+ 一点间隔。
## 业主说奇兵植物卡"位于画面的右侧（悬浮在战场上灰紫色的迷雾区域之上）"，
## 因此它**不能**压住那两样东西，只能从它们下面开始排。
const RIGHT_TOP := 46.0
## 描边宽度（画在卡内，不撑大尺寸）。
##
## 第 51 轮：2.0 -> **1.5**（业主："所有植物卡……的黑色描边略微变细"）。
const BORDER := 1.5
## **消耗圆**的黑描边宽度（设计像素；第 51 轮与卡牌描边一起调细）。
##
## 以前是 `maxf(1.0, k)`（= 100% 下 1 像素），现在 100% 下 **0.8 像素**、
## 放大后按 GUI 缩放走 —— 仍是"黑色描边"，只是不再显得笨重。
const CIRCLE_BORDER := 0.8

## 植物名的颜色（在亮底色上用近黑色，读起来最清楚）
const NAME_COLOR := Color(0.02, 0.12, 0.10)
## 卡牌描边（画在卡内，不撑大尺寸；与占位图形同一套审美）
const CARD_BORDER_COLOR := Color(0.03, 0.13, 0.11, 0.95)
## **空卡槽**的底色（第 51 轮：选卡阶段用空槽把"还能带几张"画出来）。
##
## 取自第 47 轮之前选卡界面自己画空槽时用的那个灰绿（`COLOR_SLOT_EMPTY`），
## 于是"空槽长什么样"没有因为左列换成真实卡槽而改变。
const EMPTY_SLOT_COLOR := Color(0.17, 0.20, 0.19, 0.85)
## **阳光**圆的颜色（黄色）—— 普通植物用
const SUN_COLOR := Color("#f5d21a")
## **叶绿素**圆的颜色（紫色）—— 奇兵植物用。
## 业主："在右下角有一个紫色（而不是黄色）的圆圈"。
## 紫取得够深，白字压在上面才读得清。
const PLANT_FOOD_COST_COLOR := Color("#8b2fd6")
const CIRCLE_BORDER_COLOR := Color(0.10, 0.08, 0.02, 0.95)
## 圆内数字的颜色：阳光圆 = 买得起黑 / 买不起红；叶绿素圆 = **白**（业主指定）
const COST_COLOR_OK := Color(0, 0, 0)
const COST_COLOR_POOR := Color("#c62828")
const COST_COLOR_PLANT_FOOD := Color(1, 1, 1)
## 两种遮罩的不透明度（业主建议先按 25% 试）
const MASK_ALPHA := 0.25
## 选中态的边框
const SELECTED_COLOR := Color(1, 0.97, 0.55)
## 选中态边框的宽度（第 51 轮抽出：`BORDER` 调细只管**黑色**描边，
## 选中态那圈亮黄保持原宽度 —— 业主这一轮没要求动它）
const SELECTED_BORDER := 2.0

const NAME_FONT_SIZE := 6
const COST_FONT_SIZE := 7
## 卡牌正中央"剩余冷却秒数"的字号与描边（第 17 轮）
##
## 字号刻意**小于**植物名（`NAME_FONT_SIZE` = 6）：业主的要求是"打印在**正中心**"，
## 而这个数字经常是 "18.5" 这么宽，用 9 号会横穿整张卡、把植物名盖住。
## 7 号既能看清、又只在中间占一小块（实测：名字在上半、数字在下半，互不遮挡）。
const COOLDOWN_FONT_SIZE := 7
## 黑色**外**描边的宽度（虚拟像素）。业主明确要求"黑色外描边（而非内描边）"，
## `draw_string_outline` 正是向外扩张的描边。
const COOLDOWN_OUTLINE := 2
const COOLDOWN_OUTLINE_COLOR := Color("#000000")
const COOLDOWN_TEXT_COLOR := Color("#ffffff")
## 冷却数字所在区域的**高度比例**与**竖直偏移**：
## 取卡片下半部（这样与画在上半部的植物名不重叠）。
const COOLDOWN_AREA_HEIGHT_RATIO := 0.52
## 阳光圆的半径与距卡牌右下角的边距
const SUN_RADIUS := 5.0
const SUN_MARGIN := 3.0

## **每关剩余使用次数**那行小字的字号与颜色（第 34 轮）
const USES_FONT_SIZE := 6
const USES_COLOR := Color(0.16, 0.05, 0.20)
const USES_OUTLINE := 1

var layout := LAYOUT_VERTICAL
## 这一列锚在屏幕的哪一边（`ANCHOR_LEFT` / `ANCHOR_RIGHT`）
var anchor: int = ANCHOR_LEFT
## 这一列卡槽的**全局序号基数**（见 `SLOT_BASE_LEFT` / `SLOT_BASE_RIGHT`）
var slot_base: int = SLOT_BASE_LEFT
## 这一列**收哪些植物类型**（缺省 = 只要普通植物，与第 33 轮之前的行为一致）。
##
## ⚠ 类型是**没有静态类型**的 `Array` 而不是 `Array[StringName]`：
##   调用方（`gameplay/battle/battle.gd`）写的是 `[PlantTypes.ORDINARY]` 这种
##   **字面量数组**，而 GDScript 的字面量数组是 `Array`，赋给 `Array[StringName]`
##   会报 "Invalid assignment ... with value of type 'Array'"（第 34 轮实测）。
##   代价是这里少了一层类型检查，换来的是调用方写起来自然。
var allowed_types: Array = [PlantTypes.ORDINARY]
## 数字键 `1`~`9` 能不能选这一列（第 19 轮业主："按 1 就选第一个植物"——
## 那说的是**左边那一列**；右列只能点，因此它的本字段为 false）
var number_keys: bool = true
## **这一列管不管字母键**（第 59 轮：奇兵植物列 = `Q W E R T …`）。
##
## 与 `number_keys` 是**两列各管各的**：左边那列收数字键，右边那列收字母键。
var letter_keys: bool = false
## 玩家能带几张（来自 GameConstants.CARD_SLOTS_DEFAULT，升级后可变大）
##
## ⚠ **第 42 轮起它的角色变了**：选卡界面会把"这一局实际带了哪几张"直接写进
##   `prebuilt`（见那里的说明），那时 `slots` 不再参与裁剪 —— 玩家选了 3 张就是 3 张。
##   它只在**没有选卡界面**的入口（无头自测直接实例化本控件、调试演示）里
##   继续充当"取前 N 张"的裁剪量。
var slots: int = GameConstants.CARD_SLOTS_DEFAULT
## **这一局实际携带的植物**（第 42 轮新增）。
##
## 非空时**就是本列的全部卡**（顺序 = 手上的顺序），本类不再去关卡里筛、也不按 `slots`
## 裁剪 —— 因为"带哪几张"已经是玩家的决定（选卡界面），再裁一次会把他选的最后几张悄悄丢掉。
##
## 空数组（缺省）= 老行为：从关卡的 `available_plants` 里按类型筛、取前 `slots` 张。
var prebuilt: Array = []
## **`set_carried()` 是否被显式调用过**（第 51 轮）。
##
## `prebuilt` 为空有两种含义："还没人设过"（旧入口：从关卡里取前 N 张）与
## "玩家这一次一张都没带"（选卡界面确认的空名单）。以前两者无法区分 —— 于是
## 玩家**一张奇兵植物都没带**时，开局后右列会凭空出现关卡里的奇兵植物
## （那些卡还没有冷却 / 次数账户，因为 `_seed_card_accounts()` 收到的是空名单）。
##
## 本标记把"显式传进来的空名单"也变成权威值：空槽随选卡界面退场之后，
## 战斗里不会冒出玩家没选的卡。
var _carried_explicit: bool = false

## ── 局前携带编辑模式（第 47 轮，见上面那一段说明）──────────────
## 为 true 时：`prebuilt` 就是**全部卡**（即使是空数组也不回退到"关卡前 N 张"），
## 点卡 = 发 `prebattle_remove_requested`、**不**进"手"。
var prebattle_edit: bool = false
## 局前模式下"现在能不能点卡"（页签切换动画期间置 false，见 `set_prebattle_enabled()`）
var prebattle_enabled: bool = true
## 局前模式下停在哪（`DOCK_OFFICIAL` / `DOCK_LEFT_COLUMN`）
var prebattle_dock: int = DOCK_OFFICIAL
## 局前逐卡错峰的**总**进度：1 = 全部就位，0 = 全部在屏幕下方（见 `REVEAL_SPAN`）
var _prebattle_reveal: float = 1.0
## **局前空卡槽的不透明度**（第 52 轮）：1 = 正常，0 = 完全透明。
##
## 业主："开始游戏后，左侧的空卡槽应当和右侧的预览僵尸**同时**淡出。"
## 因此这个值由 `gameplay/battle/level_intro.gd` 在 `PHASE_STARTING` 的过渡里
## 用与名单僵尸**同一个**缓动进度推动（`1 - eased`），而不是各演各的。
##
## ⚠ 它**只影响空卡槽**（`_draw_empty_slot()`）：真实卡牌永远不透明 ——
##   玩家选好的卡不该跟着空槽一起消失。
var prebattle_empty_alpha: float = 1.0

var _planting = null
var _level = null
var _sun_energy = null
## **屏幕 UI 层**（第 39 轮注入）：卡牌的尺寸 / 间距 / 字号都要乘它算出来的 GUI 缩放。
## 为 null 时按 100% 处理（无头自测可以直接实例化本控件）。
var _screen_ui = null
## 玩法显示层（第 17 轮）：卡牌上的"剩余冷却秒数"要读它的开关
var _battle_ui = null
## 玩家的"手"（第 34 轮）：本类不再自己存"选中了哪一张"
var _hand = null
## 这一列实际画出来的卡（= 本关可用植物里**类型对上**的那些）
var _cards: Array = []

## 卡片区下方那一行"为什么不能种 / 选"（第 41 轮：改成会自己消失的提示）
var _message := FadingMessage.new()


## 由 Battle 在 add_child() 之前调用。
##
## `hand_ref` 可以留空（无头自测）：那时本类自己建一个 Hand（见 `_ensure_hand()`）。
## `screen_ui_ref`（第 39 轮）= 屏幕 UI 层，用来算 GUI 缩放；留空 = 按 100% 画。
func setup(planting, level, sun_energy, hand_ref = null, screen_ui_ref = null) -> void:
	_planting = planting
	_level = level
	_sun_energy = sun_energy
	_hand = hand_ref
	_screen_ui = screen_ui_ref
	_ensure_hand()
	_rebuild_cards()


## **一整列卡牌的"占地"**（设计像素；第 40 轮新增）。
##
## 给"用户界面缩放会不会把卡牌切出屏幕"用（见
## `ui/settings_panel.gd::_max_fit_scale()`）：业主第 40 轮的原话是
## "过大（会导致设置面板与左侧卡牌切出屏幕）"。
##
## 含：左侧边距 + 卡片宽、顶部留白 + N 张卡（卡与卡之间有一个 `CARD_GAP`）。
## `slots` 缺省 = 玩家初始卡槽数（5）；实际卡数由关卡决定，这里按**最常用的 5 张**算。
static func column_footprint(slots: int = GameConstants.CARD_SLOTS_DEFAULT) -> Vector2:
	var count := maxi(1, slots)
	return Vector2(
		CARD_LEFT + CARD_SIZE.x,
		CARD_TOP + float(count) * (CARD_SIZE.y + CARD_GAP) - CARD_GAP)


## **用户界面缩放倍率**（本类所有几何量的唯一来源，见 `ScreenUiLayer.scale_of()`）
func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


## 设计像素 -> 画布像素
func _px(value: float) -> float:
	return value * _k()


## 设计字号 -> 画布字号（走 `font_size()`：它是"设计字号 × GUI 缩放"的唯一实现）
func _fs(base: int) -> int:
	return base if _screen_ui == null else _screen_ui.font_size(base)


## **用户界面缩放变了**（由 `ui/screen_ui_layer.gd::set_gui_scale()` 广播）：
## 卡牌变大之后整列要重新贴边、命中判定也要跟着变大（两者都走同一个 `_layout()`）。
func on_gui_scale_changed() -> void:
	_layout()
	queue_redraw()


## 由 Battle 注入玩法显示层（第 17 轮）。
func setup_battle_ui(battle_ui) -> void:
	_battle_ui = battle_ui


## **设定这一列实际携带的卡**（第 42 轮：由选卡界面在玩家按下"开始游戏"之后调）。
##
## ⚠ 必须在本控件 `add_child()` **之后**调（它要重新算卡牌数量与布局）；
##   在 `setup()`（add_child 之前）里也可以直接写 `prebuilt` 字段。
func set_carried(plants_list: Array) -> void:
	prebuilt = plants_list
	# 第 51 轮：显式传进来的名单（**包括空数组**）从此是权威值，见 `_carried_explicit`
	_carried_explicit = true
	_rebuild_cards()
	_layout()
	queue_redraw()


# ---------------------------------------------------------------------------
# 局前携带编辑模式（第 47 轮：选卡界面直接复用这一列卡槽）
# ---------------------------------------------------------------------------

## **进入局前携带编辑模式并显示这份名单**（由 `gameplay/battle/level_intro.gd` 调）。
##
## 名单来自选卡界面（**唯一**数据源），本类只负责画出来；玩家点卡时发
## `prebattle_remove_requested`，**不改**名单、**不**碰"手"。
##
## `slot_limit` = 这一组**拥有的卡槽数**（常规 5 / 奇兵 3）。局前模式会用它补画
## **空卡槽**（第 51 轮），因此必须传进来 —— 两列的 `slots` 缺省值都是 5，
## 奇兵列不传就会多画两个空槽。传负数 = 不改（保持字段现值）。
##
## ⚠ 这里必须**复制**一份：`prebuilt` 会被 `_rebuild_cards()` 再复制一次，但
##   面板的数组是它的活数据，任何一处持有引用都可能让"界面显示的名单"与
##   "玩家实际携带的名单"在某一帧对不上。
func set_prebattle_lineup(plants_list: Array, slot_limit: int = -1) -> void:
	prebattle_edit = true
	prebattle_enabled = true
	# 第 52 轮：新的一次选卡从"空槽完全可见"开始（上一次的淡出不会残留）
	prebattle_empty_alpha = 1.0
	visible = true
	if slot_limit >= 0:
		slots = slot_limit
	set_carried(plants_list.duplicate())


## 局前动画期间**禁止点卡**（业主："换的过程要有依序错峰滑入滑出的动画" ——
## 动画中途点到一张正在飞的卡会把名单改掉，观感与语义都乱）。
func set_prebattle_enabled(value: bool) -> void:
	prebattle_enabled = value


## 现在能不能被局前的那一次点击命中（动画中、非编辑模式都返回 false）
func prebattle_clickable() -> bool:
	return prebattle_edit and prebattle_enabled and visible


## **临时停靠**：`DOCK_LEFT_COLUMN` = 站到左列的位置上（奇兵页签），
## `DOCK_OFFICIAL` = 回到自己的 `anchor`（= 正式战斗的位置）。
##
## ⚠ 位置算式只有本类自己的 `CARD_LEFT` / `CARD_TOP` 与 `RIGHT_MARGIN` / `RIGHT_TOP`
##   两套 —— 调用方（面板 / 演出层）**不许**写死任何新坐标。
func set_prebattle_dock(dock: int) -> void:
	if prebattle_dock == dock:
		return
	prebattle_dock = dock
	_layout()
	queue_redraw()


## **局前逐卡错峰的总进度**：1 = 全部就位、0 = 全部在屏幕下方。
##
## 每张卡自己的窗口由 `reveal_item_progress()` 算（纯静态，可断言）；
## 入场与页签切换都用这**一个**数：把进度往回推就是镜像的滑出。
func set_prebattle_reveal(progress: float) -> void:
	var clamped := clampf(progress, 0.0, 1.0)
	# ⚠ 精确比较（理由同 `ui/sun_hud.gd::set_prebattle_slide()`：收尾必须精确落地）
	if clamped == _prebattle_reveal:
		return
	_prebattle_reveal = clamped
	queue_redraw()


func prebattle_reveal() -> float:
	return _prebattle_reveal


## **设置空卡槽的不透明度**（第 52 轮；由开局过渡每厘秒推进）。
##
## ⚠ 精确比较做幂等判断（理由同 `set_prebattle_reveal()`）：过渡收尾必须精确落到 0，
##   否则最后会留下一点点灰影。
func set_prebattle_empty_alpha(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if clamped == prebattle_empty_alpha:
		return
	prebattle_empty_alpha = clamped
	queue_redraw()


## 空卡槽当前的不透明度（自测 / 探针读这个值）。
func prebattle_empty_slot_alpha() -> float:
	return prebattle_empty_alpha


## **退出局前模式**：一切回到"正式战斗"的缺省状态（可见、按 anchor 站、全部就位）。
##
## ⚠ 卡组**不在这里重建**：名单由 `Battle.begin_after_lineup()` 用 `set_carried()`
##   再写一次（那是"玩家真正带了哪几张"的唯一落点）。这里只负责外观收尾，
##   于是"战斗开始那一刻逐像素与正式战斗一致"这条不变量不与名单逻辑纠缠。
func clear_prebattle() -> void:
	prebattle_edit = false
	prebattle_enabled = true
	prebattle_dock = DOCK_OFFICIAL
	_prebattle_reveal = 1.0
	prebattle_empty_alpha = 1.0
	visible = true
	_layout()
	queue_redraw()


## **局前左列的一次点击**（第 47 轮；由 `Battle._input()` 在演出期间转发进来）。
##
## 为什么不走 `_gui_input()`：选卡面板是一个**铺满整屏**的 `MOUSE_FILTER_STOP` 控件，
## 而 GUI 派发只找"最上面那一棵控件树"—— 左侧这 15% 的点击会被面板先吃掉。
## 因此演出期间统一走"战斗层 `_input` -> 演出层 -> 本类"这条路（与 `shovel_button` /
## `plant_food_hud` 的 `handle_click()` 是同一套既有做法）。
##
## 返回是否吃掉了这次点击。
func handle_prebattle_click(global_pos: Vector2) -> bool:
	if not prebattle_clickable():
		return false
	var local := global_pos - position
	var index := _card_index_at(local)
	if index < 0:
		return false
	var data := card_data(index)
	if data == null:
		return false
	prebattle_remove_requested.emit(data)
	return true


## **局前逐卡错峰的纯算式**（第 47 轮；静态，自测可以直接喂数字断言）。
##
## 返回**第 `index` 张卡自己**在本刻的"就位程度"（0 = 完全在屏幕下方，1 = 到位）。
## `count` 是这一列的**全部条目数**（第 0 个位置留给上方的资源组件 ——
## 阳光 HUD / 叶绿素 HUD 也是"依序错峰"里的一员，见 `level_intro` 的 `_apply_prebattle_left()`）。
##
## ⚠ 缓动取 `1 - (1-t)³`（缓出）：与 `ui/seed_select_panel.gd::section_slide_offset()`
##   同一套手感 —— "起步快、收尾稳"，业主对入场动画的描述就是这个观感。
static func reveal_item_progress(progress: float, index: int, count: int) -> float:
	var total := maxi(1, count)
	var start := 0.0
	var span := 1.0
	if total > 1:
		var step := (1.0 - REVEAL_SPAN) / float(total - 1)
		start = float(maxi(0, index)) * step
		span = REVEAL_SPAN
	var local := clampf((clampf(progress, 0.0, 1.0) - start) / maxf(0.0001, span), 0.0, 1.0)
	return 1.0 - pow(1.0 - local, 3.0)


## **局前模式下一共几个"条目"**（1 个资源组件 + N 个卡槽；错峰算式的 `count`）
##
## ⚠ 第 51 轮起 `N` 是**卡槽数**而不是"已携带的张数"：空卡槽也参加错峰动画，
##   否则"补足到卡槽数"的那几个空槽会在动画中途凭空出现 / 消失。
func prebattle_item_count() -> int:
	return slot_count() + 1


## 没有注入 Hand 时自建一个（**只为了无头自测能独立实例化本控件**）。
func _ensure_hand() -> void:
	if _hand == null:
		_hand = Hand.new()


## 本类持有的"手"（Battle 用它把三个视图（两列卡 + 铲子按钮 + 叶绿素）串起来）。
func hand():
	_ensure_hand()
	return _hand


## 这一列实际画出来的卡。
##
## ── 两个来源（第 42 轮）──────────────────────────────────────
##   1. **显式设过名单**（`set_carried()` / `prebuilt` 非空）-> 就是它
##      （玩家在选卡界面里挑好的那几张，顺序也照它）；
##   2. 否则 -> 从关卡的 `available_plants` 里按 `allowed_types` 筛，
##      并取前 `slots` 张（第 34~41 轮的行为，无头自测与调试入口仍走这条路）。
##
## 融合植物**永远不会**出现在任何一列里（`PlantTypes.is_carriable()` 为 false），
## 因此"双发射手是融合植物"这件事的表现就是"它不再出现在左边的卡槽里"。
func _rebuild_cards() -> void:
	_cards = []
	# ⚠ 第 47 轮：局前携带编辑模式下 `prebuilt` **即使为空也是权威的** ——
	#   玩家在选卡界面把卡全清掉时，左列必须真的空掉，而不是回退到"关卡前 N 张"
	#   （那会凭空冒出他没选的卡）。
	# ⚠ 第 51 轮：`_carried_explicit` 把这条规则**延伸到正式战斗** ——
	#   选卡界面确认的空名单同样不许回退（见那个字段的说明）。
	if prebattle_edit or _carried_explicit or not prebuilt.is_empty():
		_cards = prebuilt.duplicate()
		return
	if _level == null:
		return
	var filtered: Array = []
	for plant in _level.available_plants:
		if plant == null:
			continue
		var group: StringName = PlantTypes.slot_group(plant.plant_type)
		if group == &"":
			continue          # 不能被携带（融合植物）
		if allowed_types.has(group):
			filtered.append(plant)
	_cards = filtered.slice(0, maxi(0, slots))


## 卡牌正中央要不要显示剩余冷却秒数（业主第 17 轮要求的显示开关）
func _show_cooldown_seconds() -> bool:
	if _battle_ui == null:
		return false
	return bool(_battle_ui.show_card_cooldown)


func _ready() -> void:
	# 只在自己的矩形范围内接收鼠标（点草坪的点击由 Battle 的 _input 先处理掉）
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rebuild_cards()
	_layout()


func _process(delta: float) -> void:
	_layout()
	# 提示的寿命走**真实时间**（厘秒），见 `core/fading_message.gd` 的说明。
	# `_delta` 换成 `delta` 是有意的：本函数要推进它。
	_message.age(delta * 100.0)
	queue_redraw()


# ---------------------------------------------------------------------------
# 数据
# ---------------------------------------------------------------------------

## 这一列有几张卡
func available_count() -> int:
	return _cards.size()


## 画出来的卡牌数量。
##
## ⚠ **不是**"这一列有几张卡"：玩家只能带 N 张。
##   * `prebuilt` 非空（第 42 轮）-> 就是它的长度（玩家在选卡界面里已经挑过了，
##     这里**不再**按 `slots` 裁一次，否则他选的最后几张会被悄悄丢掉）；
##   * 否则按 `slots` 裁（第 34~41 轮的行为，见 `_rebuild_cards()`）。
##
## ⚠ 两列的携带名额是**各自独立**的（普通 5 / 奇兵 3，第 42 轮由选卡界面注入）。
func card_count() -> int:
	if prebattle_edit or not prebuilt.is_empty():
		return _cards.size()
	return mini(available_count(), maxi(0, slots))


## **这一列要画几个卡槽**（第 51 轮）。
##
## 局前编辑模式下 = 玩家拥有的卡槽数（`slots`）：名单不足时多出来的几个画成**空卡槽**，
## 于是左侧板块一眼就能看出"还能再带几张"。
##
## ⚠ **正式战斗恒等于 `card_count()`** —— 空槽是选卡阶段专有的提示，
##   开局时 `clear_prebattle()` 把 `prebattle_edit` 关掉，它们就自然消失，
##   不会跟着卡槽留到战斗里。
func slot_count() -> int:
	if not prebattle_edit:
		return card_count()
	return maxi(card_count(), maxi(0, slots))


func card_data(index: int) -> Resource:
	if index < 0 or index >= card_count():
		return null
	return _cards[index]


## 本局实际带在**这一列**里的植物数据（顺序 = 显示顺序）。
##
## 给"开局冷却进度 / 使用次数账户"用（见 `gameplay/battle/planting.gd` 的
## `seed_initial_cooldowns()` 与 `seed_use_limits()`）。
func card_datas() -> Array:
	var result: Array = []
	for i in card_count():
		var data := card_data(i)
		if data != null:
			result.append(data)
	return result


## 本类画出来的**全部**卡（含没进卡槽的那些，供调试显示用）
func all_cards() -> Array:
	return _cards


## 本地下标 -> **全局卡槽序号**（冷却与使用次数的键用的是后者）
func global_slot(index: int) -> int:
	return slot_base + index


## 这个全局序号是不是本列的一张卡
func owns_slot(slot: int) -> bool:
	return slot >= slot_base and slot < slot_base + card_count()


## 全局卡槽序号 -> 本地下标（不认识时返回 -1）
func local_index_of(slot: int) -> int:
	return slot - slot_base if owns_slot(slot) else -1


## 当前**本列**选中的是哪一张（没选中本列的卡时返回 -1）。
## ⚠ 第 34 轮起它只是"问手"的一种读法，本类不再自己存这个状态。
func selected_index() -> int:
	_ensure_hand()
	return local_index_of(_hand.card_slot) if _hand.is_card() else -1


func selected_data() -> Resource:
	return card_data(selected_index())


## 当前显示的提示文本（空串 = 没有提示）。
## ⚠ 第 41 轮起提示会**自己消失**，所以这个函数在 3 秒之后会返回空串
##   （调试读数与自测想知道"刚刚是谁报的错"要看它当时的值）。
func message() -> String:
	return _message.text


## 当前提示的不透明度（0 = 正在淡出到透明）
func message_alpha() -> float:
	return _message.alpha()


# ---------------------------------------------------------------------------
# 选择（第 34 轮起全部转交给"手"）
# ---------------------------------------------------------------------------

## 选中第 `index` 张卡（本地下标）。返回是否真的选中了。
func select(index: int) -> bool:
	if prebattle_edit:
		# 局前模式下"选中一张卡"这个动作不存在（点卡 = 从名单移除，见 `_on_card_clicked`）
		return false
	if index < 0 or index >= card_count():
		return false
	_ensure_hand()
	_message.clear()
	return _hand.select_card(global_slot(index))


## 取消选中（**只在手里拿的是本列的卡时才动手**，否则会把别人的工具收掉）
func clear_selection() -> void:
	_ensure_hand()
	if _hand.is_card() and owns_slot(_hand.card_slot):
		_hand.clear()


## **按下数字键选卡**（第 19 轮业主新增）：`slot` 从 **1** 开始（按 1 = 第一张卡）。
##
## 业主原话：*"按下数字键（大键盘和小键盘都可以）就可以快速选取对应的植物
## （按 1 就选第一个植物，按 2 就选第二个植物，以此类推）。按下数字键的行为被预期为
## 和点击是一致的，也就是说无论通过点击还是按键，都可以正常选择或取消选择植物。"*
##
## 因此实现上**直接调 `_on_card_clicked()`** —— 与点击完全同一条路径。
##
## ⚠ 数字键只服务**普通植物卡槽**那一列（`number_keys`）：业主那句"按 1 就选第一个
##   植物"说的是左边这一列；右列的奇兵植物用鼠标点。
##
## 返回 true 表示"这个按键被消费了"（按键落在卡槽范围内）。
func select_by_number(slot: int) -> bool:
	if not number_keys:
		return false
	if slot <= 0 or slot > card_count():
		return false
	_on_card_clicked(slot - 1)
	return true


## **按字母键选中第 `slot` 张卡**（第 59 轮：奇兵植物的 `Q W E R T …`）。
##
## 与 `select_by_number()` 是**同一套**（都调 `_on_card_clicked()`）——
## 因此"按 Q"与"点一下那张卡"的行为完全一致（选中 / 再按取消）。
##
## ⚠ 字母键只服务**奇兵植物卡槽**那一列（`letter_keys`）—— 与数字键那条一样，
##   两列各管各的键（业主第 59 轮明确：常规植物用数字键、奇兵植物用 QWER）。
##
## 返回 true 表示"这个按键被消费了"。
func select_by_letter(slot: int) -> bool:
	if not letter_keys:
		return false
	if slot <= 0 or slot > card_count():
		return false
	_on_card_clicked(slot - 1)
	return true


# ---------------------------------------------------------------------------
# 布局（跟着可见虚拟范围走；切换基准分辨率后会自动重算）
# ---------------------------------------------------------------------------

func _card_rect(index: int) -> Rect2:
	var card := CARD_SIZE * _k()
	var gap := CARD_GAP * _k()
	if layout == LAYOUT_HORIZONTAL:
		# 横排（本期不实现，只保证公式在）：卡牌"站着"，向右排
		return Rect2(index * (card.y + gap), 0.0, card.y, card.x)
	return Rect2(0.0, index * (card.y + gap), card.x, card.y)


func _column_size() -> Vector2:
	# 第 51 轮：局前模式按**卡槽数**算高度（空槽也占位），战斗里 `slot_count()` == `card_count()`
	var count := slot_count()
	if count <= 0:
		return Vector2.ZERO
	var card := CARD_SIZE * _k()
	var gap := CARD_GAP * _k()
	if layout == LAYOUT_HORIZONTAL:
		return Vector2(count * (card.y + gap) - gap, card.x)
	return Vector2(card.x, count * (card.y + gap) - gap)


## 贴到"可见虚拟范围"的左上角（左列）或右上角（右列）。
## 可见范围会随窗口比例与基准分辨率变化，所以每次都重算，不写死坐标。
func _layout() -> void:
	var visible_rect := get_viewport().get_visible_rect()
	var card := CARD_SIZE * _k()
	size = _column_size() + Vector2(0.0, _px(MESSAGE_AREA_HEIGHT))
	# 第 47 轮：局前模式下可以临时停到**左列**的位置（奇兵页签时奇兵卡槽挪到左边）。
	# ⚠ 位置仍然只从本类的 `CARD_LEFT` / `CARD_TOP` 来 —— 调用方不写死新坐标。
	if prebattle_dock == DOCK_LEFT_COLUMN:
		position = visible_rect.position + Vector2(_px(CARD_LEFT), _px(CARD_TOP))
		return
	if anchor == ANCHOR_RIGHT:
		position = Vector2(
			roundf(visible_rect.end.x - _px(RIGHT_MARGIN) - card.x),
			roundf(visible_rect.position.y + _px(RIGHT_TOP)))
		return
	position = visible_rect.position + Vector2(_px(CARD_LEFT), _px(CARD_TOP))


## 卡片区下方留给"失败原因"文字的高度
const MESSAGE_AREA_HEIGHT := 10.0


## **画这一列的按键提示**（第 59 轮）。
##
## 业主要求：*"常规植物卡（数字键12345……，大键盘或小键盘皆可）列表的右边、
## 奇兵植物卡的左边（QWERT……）"*。
##
## | 这一列 | 键位 | 提示位置 | 字号 |
## |---|---|---|---|
## | 常规植物（左列） | `1` `2` `3` … | 卡的**右边** | `KeyHints.SIZE_REGULAR_CARD` |
## | 奇兵植物（右列） | `Q` `W` `E` … | 卡的**左边** | `KeyHints.SIZE_SPECIAL_CARD` |
##
## ⚠ **只画真的存在的卡**（`card_count()`）—— 局前选卡阶段的空槽不画提示。
## ⚠ 提示画在**本地坐标**（`_card_rect()` 就是本地坐标），因此不用换算屏幕位置。
func _draw_key_hints() -> void:
	if prebattle_edit:
		return
	if not KeyHints.enabled():
		return
	var k := _k()
	var is_special := slot_base == SLOT_BASE_RIGHT
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	for index in card_count():
		var rect := _card_rect(index)
		var text := ""
		var size := 0
		if is_special:
			text = KeyHints.special_card_key(index)
			size = KeyHints.SIZE_SPECIAL_CARD
		else:
			text = KeyHints.regular_card_key(index)
			size = KeyHints.SIZE_REGULAR_CARD
		if text == "":
			continue
		# 常规卡在左列 -> 提示画在**右边**；奇兵卡在右列 -> 提示画在**左边**
		# （右列贴屏幕边缘，提示只能往里放）。
		var align := KeyHints.ALIGN_RIGHT_OF
		if is_special:
			align = KeyHints.ALIGN_LEFT_OF
		KeyHints.draw_hint(self, font, text, rect, align, _fs(size), k,
			Vector2(1.0 * k, 0.0))


func _card_index_at(point: Vector2) -> int:
	for i in card_count():
		if _card_rect(i).has_point(point):
			return i
	return -1


# ---------------------------------------------------------------------------
# 交互
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	var index := _card_index_at(mouse_event.position)
	if index < 0:
		return
	_on_card_clicked(index)
	accept_event()


## 卡牌被点击（或按数字键选中）：可用则**切换**选中状态，不可用则只报原因。
##
## ── "再次选中即取消选中"（第 19 轮业主新增）──────────────────
##   业主：*"我期望玩家可以「取消选中当前的植物卡」。如果玩家再次选中一个已经选中的
##   植物卡，或者鼠标右击游戏内的任意位置，那么当前的植物卡会被取消选中。"*
##   第 34 轮起这条规则住在 `Hand.select_card()` 里（卡 / 铲子 / 叶绿素共用一份）。
func _on_card_clicked(index: int) -> void:
	# ⚠ 第 47 轮：局前携带编辑模式下**绝不**把卡放进"手" —— 那时点卡的含义是
	#   "把这张从名单里拿掉"（走 `handle_prebattle_click()` -> 面板）。
	#   这里再挡一道是因为面板铺满整屏、GUI 派发偶尔仍会落到本控件上（例如面板
	#   正在收起的动画里已经 `visible = false`），那时点一下绝不能凭空选中一张卡。
	if prebattle_edit:
		return
	var data := card_data(index)
	if data == null:
		return
	# 已经选中的卡再点一次 = 取消选中（在可用性校验**之前**判断：
	# 玩家想放下这张卡时，即使它此刻因为冷却/阳光不可用，也应该能取消选中）
	if selected_index() == index:
		clear_selection()
		_message.clear()
		return
	var reason: String = _planting.card_block_reason(data, global_slot(index))
	if reason != "":
		# 不可用的卡点不动，只把原因显示出来（第 41 轮起它会自己淡出消失）
		_message.show(tr(reason))
		return
	select(index)


## 由 Battle 在"点中草坪格子"时调用。
##
## ── 种下之后**自动取消选中**（第 23 轮业主新增）────────────────
##   业主：*"我期望当一株植物被种植下去之后，其卡槽的选中会被自动取消。"*
##   因此种植**成功**之后调 `clear_selection()`。
##
##   ⚠ 只在**成功**时取消：失败（阳光不够 / 冷却中 / 格子被占）时卡牌保持选中，
##     否则玩家每次点错地方都要重新选一次卡，那是倒退。
##   ⚠ 放在这里而不是 `planting.plant()` 里：`planting` 是**与 UI 无关**的规则层
##     （见该文件的文件头），"当前选中的是哪张卡"是手的状态。
##
## ── 冷却 / 次数按**卡槽**记（第 24 / 34 轮）──────────────────
##   种植请求要把**全局卡槽序号**一起交给规则层（`slot_base + 本地下标`），
##   于是"同一株植物带两张卡"时两张卡各自进各自的冷却、各自算各自的次数。
func try_plant(cell: Vector2i) -> bool:
	var index := selected_index()
	var data := card_data(index)
	if data == null:
		_message.show(tr("ui.seedpack.no_selection"))
		return false
	if _planting == null:
		# 没有规则层（无头自测里直接实例化本控件）：什么都不做，也不要崩
		return false
	var slot := global_slot(index)
	var reason: String = _planting.plantability(data, cell, slot)
	if reason != "":
		_message.show(tr(reason))
		return false
	var plant: Node = _planting.plant(data, cell, slot)
	if plant == null:
		return false
	_message.clear()
	clear_selection()
	return true


# ---------------------------------------------------------------------------
# 调试：`-- --demo-plant`（正式版本删除，G4）
# ---------------------------------------------------------------------------

## 由 Battle 在**网格配置完成之后**调用。
##
## ⚠ 只让**左边那一列**跑（`number_keys` 为 true 的那一列）：这个演示的用途是
##   "把卡槽里的植物各摆一株出来看看"，而右列的奇兵植物要花叶绿素、
##   开局根本买不起（只会打印一串失败原因）。
func demo_plant_if_requested() -> void:
	if not _demo_requested() or not number_keys:
		return
	# `--stage-demo`（第 17 轮）会自己摆一套特定的场景；两个演示同时跑会互相
	# 覆盖（实测：卡槽演示会把场景演示摆好的植物重新种一遍，截图结果无法解读）。
	# 因此以场景演示为准。
	if _flag_present("--stage-demo"):
		print("[debug] skipped seed pack demo because --stage-demo is active")
		return
	# 调试：先补足阳光（走真实产阳光流程）
	while _sun_energy.sun < 40:
		_sun_energy.debug_trigger_sun()
	var planted := 0
	for i in card_count():
		if _planting.plant(card_data(i), Vector2i(i, 0), global_slot(i)) != null:
			planted += 1
	print("[debug] demo planted %d/%d plants, sun=%d, %s" % [
		planted, card_count(), _sun_energy.sun, _planting.describe()])


func _demo_requested() -> bool:
	return _flag_present("--demo-plant")


func _flag_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	var regular := Fonts.regular()
	# 卡牌上的**阳光 / 叶绿素数值**用 `burbank_big` 字体样式 + **粗体**（业主第 41 轮指定）。
	# ⚠ 样式只回答"用哪些字体家族"，**不**规定字重与字号：
	#   字重 = 这里的第二个参数，字号仍然是 `COST_FONT_SIZE`。
	#   （`.tres` / 界面里换样式只改这一行；样式本身在 `core/fonts.gd` 的 FAMILIES 里）
	var cost_font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	# ── 局前逐卡错峰（第 47 轮）──────────────────────────────────
	# ⚠ 只有局前那几个入口会把这个进度推离 1.0（正式战斗恒为 1.0，因此下面这一支
	#   在战斗里等价于"每张卡都画在原位"，绘制结果逐像素不变）。
	var items := prebattle_item_count()
	for i in slot_count():
		var shown := 1.0
		if _prebattle_reveal < 1.0:
			# 第 0 个窗口留给上方的资源组件（阳光 / 叶绿素 HUD），卡从第 1 个起
			shown = reveal_item_progress(_prebattle_reveal, i + 1, items)
			if shown <= 0.0:
				continue
		var rect := _card_rect(i)
		if shown < 1.0:
			rect.position.y += _reveal_offset(shown)
		if i < card_count():
			_draw_card(i, rect, regular, cost_font)
		else:
			# 第 51 轮：局前模式下"还没带满"的那几个槽画成空卡槽
			# （`slot_count() > card_count()` 只可能发生在 `prebattle_edit`）
			_draw_empty_slot(rect)
	# ⚠ 第 59 轮：**按键提示**（画在卡牌之上 —— 业主要求"悬浮在按钮自身的上层"）。
	#   常规植物卡（数字键）在**列表的右边**；奇兵植物卡（QWER）在**左边**。
	#   ⚠ 只在**正式战斗**里画（局前选卡阶段不画 —— 那时还没有卡组）。
	_draw_key_hints()
	_draw_message(regular)


## 局前滑入时"藏到屏幕下方"的距离（**画布像素**）：整屏高。
##
## ⚠ 用整屏高而不是卡高：业主对入场动画的描述是"从屏幕下方滑入"（与选卡面板三段
##   同一个观感）。取整屏高意味着进度 0 时卡片**完全在屏幕外**，不会留半张卡在边上。
func _reveal_offset(shown: float) -> float:
	var viewport := get_viewport()
	var height := 270.0
	if viewport != null:
		height = viewport.get_visible_rect().size.y
	return (1.0 - clampf(shown, 0.0, 1.0)) * maxf(0.0, height)


## **空卡槽**（第 51 轮）：选卡阶段用来提示"这一组还有几个槽没带满"。
##
## 外观与第 47 轮之前选卡界面自绘的空槽一致（近黑外框 + 灰绿内底），
## 因此"左列换成真实卡槽"这件事没有改变空槽的观感。
##
## ⚠ 它**不是一张卡**：没有名字、没有消耗圆、不进命中判定、不占冷却 / 次数账户
##   （那些全都走 `card_count()`，而空槽只在 `card_count()` 之外多画几个矩形）。
## ⚠ 只在 `prebattle_edit` 为真时出现（见 `slot_count()`），开局后自然消失。
## ⚠ 第 52 轮：开始游戏的过渡里它的不透明度跟着名单僵尸一起走（`prebattle_empty_alpha`）。
func _draw_empty_slot(rect: Rect2) -> void:
	var alpha := prebattle_empty_alpha
	if alpha <= 0.0:
		return
	var k := _k()
	var border := CARD_BORDER_COLOR
	var fill := EMPTY_SLOT_COLOR
	border.a *= alpha
	fill.a *= alpha
	draw_rect(rect, border, true)
	draw_rect(rect.grow(-BORDER * k), fill, true)


## **消耗数字的颜色**（第 51 轮抽出，`_draw_card()` 与自测共用同一份判据）。
##
## * 阳光圆：买得起黑 / 买不起红；
## * 叶绿素圆：恒白（业主："上面以一个白色的居中数字"）。
##
## ⚠ **选卡阶段一律按"买得起"画**（业主："开局前左侧所有植物卡一律显示为可用状态：
##   不置灰、阳光数字也不变红"）。开局时 `clear_prebattle()` 把 `prebattle_edit` 关掉，
##   这里立刻恢复正常的红 / 黑规则。
func cost_text_color(data: Resource) -> Color:
	if data == null:
		return COST_COLOR_OK
	if not data.has_sun_cost():
		return COST_COLOR_PLANT_FOOD
	if prebattle_edit:
		return COST_COLOR_OK
	var amount: int = data.sun_cost
	var affordable: bool = _sun_energy != null and _sun_energy.can_afford(amount)
	return COST_COLOR_OK if affordable else COST_COLOR_POOR


## **这张卡现在看起来是不是"可用"**（第 51 轮：选卡阶段恒为 true）。
##
## 判据与 `_draw_card()` 第 6 步的遮罩完全一致（"没有 `_planting`" 也算可用 ——
## 那是无头自测里直接实例化本控件的情形）。
func card_available(index: int) -> bool:
	if prebattle_edit:
		return true
	if _planting == null:
		return true
	var data := card_data(index)
	if data == null:
		return false
	return bool(_planting.card_ready(data, global_slot(index)))


func _draw_card(index: int, rect: Rect2, regular: Font, cost_font: Font) -> void:
	var data := card_data(index)
	if data == null:
		return
	var k := _k()
	var base_color := PlantTypes.card_color(data.plant_type)

	# 1) 底色 + 描边（描边画在内侧，避免撑大尺寸）
	draw_rect(rect, CARD_BORDER_COLOR, true)
	var inner := rect.grow(-BORDER * k)
	draw_rect(inner, base_color, true)

	# 2) 植物名：放在左上那块区域（右下角要留给消耗圆、右上角要留给次数）
	#
	# ⚠ 第 44 轮：业主 *"植物卡槽内的植物的名字……都使用 burbank 样式"* ——
	#   因此名字改用 `burbank_big` + 粗体（与右下角那个消耗数字**同一个记号**，
	#   换字体只改 `core/fonts.gd`）。其余文字（剩余次数 / 冷却秒数）仍然是常规字体。
	var sun_radius := SUN_RADIUS * k
	var sun_margin := SUN_MARGIN * k
	var name_rect := Rect2(rect.position + Vector2(3.0 * k, 2.0 * k),
		Vector2(rect.size.x - 3.0 * k - (sun_radius * 2.0 + sun_margin), rect.size.y - 4.0 * k))
	var name_font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	TextDraw.draw_centered_in(self, name_font if name_font != null else regular,
		tr(data.name_key), name_rect, _fs(NAME_FONT_SIZE), NAME_COLOR)

	# 3) 右下角的消耗圆 + 粗体数字
	#
	#    · **普通植物**（要阳光）= 黄圆，数字买得起黑、买不起红；
	#    · **奇兵植物**（要叶绿素）= **紫圆 + 白字**（业主指定）。
	#    一个植物两种资源都要时，圆画的是阳光（叶绿素另有一处显示，见第 4 步）——
	#    这是"技术上一个植物可以两种都要"（业主的话）在界面上的取舍：
	#    卡片太小，画两个圆会挤掉植物名。
	var wants_sun: bool = data.has_sun_cost()
	var circle_center := rect.position + rect.size - Vector2(sun_radius + sun_margin,
		sun_radius + sun_margin)
	var circle_color := SUN_COLOR if wants_sun else PLANT_FOOD_COST_COLOR
	draw_circle(circle_center, sun_radius, circle_color)
	# 第 51 轮：消耗圆的黑描边从 `maxf(1.0, k)` 调细成 `CIRCLE_BORDER * k`
	# （100% 下 0.8 像素；业主："消耗圆的黑色描边略微变细"）。
	draw_arc(circle_center, sun_radius, 0.0, TAU, 24, CIRCLE_BORDER_COLOR,
		maxf(0.5, CIRCLE_BORDER * k), true)
	var amount: int = data.sun_cost if wants_sun else data.plant_food_cost
	var text_color := cost_text_color(data)
	# 数字**按轮廓墨迹**居中，而不是按"行盒"（`draw_centered_in` 是后者）：
	# Burbank Big 的字号盒比数字本身高不少，行盒居中会让数字整体偏低约 0.6 虚拟像素。
	# 且**不取整**（`snap = false`）：圆里要的是"正中"，取整会再引入最多半个虚拟像素的偏。
	TextDraw.draw_centered_in_ink(self, cost_font, str(amount),
		Rect2(circle_center - Vector2(sun_radius, sun_radius),
			Vector2(sun_radius * 2.0, sun_radius * 2.0)),
		_fs(COST_FONT_SIZE), text_color, 0, Color(0, 0, 0, 1), false)

	# 4) 每关剩余使用次数（第 34 轮）：只有"受次数限制"的卡才画
	#
	# ⚠ 第 42 轮：`_planting` 可能为 null（无头自测里直接实例化本控件，
	#   用来验"携带几张卡"这种纯显示逻辑）。那种情况下既不画 `×N`、
	#   也不画冷却遮罩 —— 而不是让 `_draw()` 每帧报一串 SCRIPT ERROR。
	# ⚠ 第 51 轮：选卡阶段一律不画（那时"这一关用了几次"还没有意义，
	#   而"×0"会让玩家误以为这张卡不能带）。
	if _planting != null and not prebattle_edit:
		var limit: int = _planting.effective_use_limit(data, global_slot(index))
		if limit >= 0:
			var remaining: int = _planting.uses_remaining(data, global_slot(index))
			_draw_uses_left(rect, remaining, regular)

	# 5) 冷却遮罩：12 点方向起，顺时针扫过"剩余冷却"的比例
	#
	# ⚠ 一律**带着全局卡槽序号**去问冷却（第 24 轮）：冷却按**卡槽**记录，
	#   因此"同一株植物的两张卡"各自独立冷却（业主第 24 轮的要求）。
	# ⚠ 第 51 轮：选卡阶段不画（开局前不存在冷却，画了就是凭空多一块灰）。
	if _planting != null and not prebattle_edit:
		var cooldown_ratio: float = _planting.cooldown_ratio(data, global_slot(index))
		if cooldown_ratio > 0.0:
			_draw_sector_mask(inner, cooldown_ratio, Color(0, 0, 0, MASK_ALPHA))
			# 5b) 剩余冷却的**秒数**（业主第 17 轮）：白色字 + 黑色外描边，画在卡牌正中心。
			#     可以按键隐藏（见 ui/debug_overlay.gd 的 F10）。
			if _show_cooldown_seconds():
				_draw_cooldown_seconds(
					inner, _planting.cooldown_remaining_cs(data, global_slot(index)), regular)

	# 6) 不可种植遮罩：整张卡（与冷却遮罩叠加 → 更暗）
	#
	# ⚠ 第 34 轮起它同时表达"**这一关的次数用完了**"（`card_block_reason` 的新分支），
	#   而右上角那个 `×N` 告诉玩家"是因为次数"。
	#
	# ⚠ 第 51 轮：**选卡阶段不画它**（业主："开局前左侧所有植物卡一律显示为可用状态：
	#   不置灰"）。那时冷却 / 次数 / 资源都还没开始记账，盖一层灰只会让玩家以为带不了。
	#   开局时 `clear_prebattle()` 把 `prebattle_edit` 关掉，这一支立刻恢复。
	if not card_available(index):
		draw_rect(inner, Color(0, 0, 0, MASK_ALPHA), true)

	# 7) 选中态（画在最上层，保证看得见）—— "选中了哪一张"问的是**手**
	#    ⚠ 第 51 轮：它的宽度不跟 `BORDER` 走（那一圈亮黄是"选中"的记号，
	#      黑色描边变细不该让它也变细），因此单独一个 `SELECTED_BORDER`。
	if selected_index() == index:
		draw_rect(rect.grow(-SELECTED_BORDER * k * 0.5), SELECTED_COLOR, false,
			SELECTED_BORDER * k)


## **右上角画"这一关还剩几次"**（第 34 轮）。
##
## 业主没有指定它长什么样，这里取"卡片右上角一个小小的 `×N`"：
##   · 位置在右上角，与左上角的植物名、右下角的消耗圆都不会挤在一起；
##   · 带黑色外描边，压在亮底色上也读得清（与冷却秒数同一套画法）。
##
## 只有"受次数限制"的卡会画它（`limit >= 0`）：不受限制的植物打一个 `×∞`
## 或 `×-1` 只会让玩家困惑。
func _draw_uses_left(rect: Rect2, remaining: int, font: Font) -> void:
	if font == null:
		return
	var k := _k()
	var content := "×%d" % maxi(0, remaining)
	var size := _fs(USES_FONT_SIZE)
	# 右对齐：用**前进宽度**而不是墨迹宽度 —— 右对齐要的是"文字占据的横向长度"，
	# 而墨迹宽度在比例字体下会更窄，用它对齐会让数字离右边缘忽远忽近。
	var pos := TextDraw.baseline_right_aligned(font, content, rect.end.x - 2.0 * k,
		rect.position.y + 2.0 * k + font.get_ascent(size), size)
	TextDraw.draw(self, font, content, pos, size, USES_COLOR, USES_OUTLINE,
		COOLDOWN_OUTLINE_COLOR)


## 在卡牌中心画"还需要冷却多久"（单位秒）。
##
## 时间格式走 `core/time_format.gd`（业主指定的那条规则：>= 10 秒取整、
## < 10 秒取一位小数；而且明确要求"定义成一个函数"，因为别处也要用）。
##
## 视觉：白色字 + **黑色外描边**（业主指定"而非内描边"），
## 因此用 `draw_string_outline`（它是向外扩张的描边）。
## 位置：卡片**下半部**的居中——植物名已经占了上半部，两者不能挤在一起。
## 水平**按墨迹居中**（第 24 轮，见 `core/text_metrics.gd`）：业主报的
## "倒计时的括号忽近忽远"就是这个位置上的取整宽度 + 比例字体造成的。
func _draw_cooldown_seconds(area: Rect2, remaining_cs: int, font: Font) -> void:
	if font == null or remaining_cs <= 0:
		return
	var content := TimeFormat.format_seconds(remaining_cs)
	var size := _fs(COOLDOWN_FONT_SIZE)
	var band := Rect2(
		area.position.x,
		area.position.y + area.size.y * (1.0 - COOLDOWN_AREA_HEIGHT_RATIO),
		area.size.x,
		area.size.y * COOLDOWN_AREA_HEIGHT_RATIO)
	TextDraw.draw_centered_in(self, font, content, band, size,
		COOLDOWN_TEXT_COLOR, COOLDOWN_OUTLINE, COOLDOWN_OUTLINE_COLOR)


## 卡牌内的"逆时针轮辐"遮罩：从 12 点方向开始，逆时针扫过 ratio 比例的面积。
##
## 做法：从卡牌中心向**矩形边界**发射若干射线（角度均匀采样 + 精确落在边界上），
## 得到一个由"中心 + 边界上的点"组成的扇形多边形。
## 这样扇形的边界天然被卡牌矩形裁掉，不需要额外的裁剪。
func _draw_sector_mask(rect: Rect2, ratio: float, color: Color) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped <= 0.0:
		return
	if clamped >= 1.0:
		draw_rect(rect, color, true)
		return

	var center := rect.get_center()
	var half := rect.size * 0.5
	var start := -PI * 0.5
	var sweep := TAU * clamped
	var steps := maxi(2, int(ceil(sweep / deg_to_rad(3.0))))

	var points := PackedVector2Array()
	points.append(center)

	for i in range(steps + 1):
		var angle := start - sweep * float(i) / float(steps)
		var dir := Vector2(cos(angle), sin(angle))
		points.append(center + _ray_to_rect_edge(dir, half))

	draw_colored_polygon(points, color)


## 从矩形中心沿 dir 射出，返回**恰好落在矩形边界**上的那个点。
func _ray_to_rect_edge(dir: Vector2, half: Vector2) -> Vector2:
	var t := INF
	if absf(dir.x) > 0.0001:
		t = minf(t, half.x / absf(dir.x))
	if absf(dir.y) > 0.0001:
		t = minf(t, half.y / absf(dir.y))
	if t == INF:
		return Vector2.ZERO
	return dir * t


## 卡片区下方显示"为什么不能种 / 不能选"（阳光不足 / 冷却中 / 次数用完 / 该格已被占用 …）
##
## ── 第 41 轮的两处改动（业主的规格）──────────────────────────
##   ① **会自己消失**：保持 2.5 秒 + 匀速淡出 0.5 秒，规则在
##      `core/fading_message.gd`（业主："阳光不足、冷却时间未到等其他提示
##      也请一并修改成这个原则"）。在此之前这行字会一直挂着。
##   ② 绘制走 `TextDraw`（唯一实现），多行的行距也跟着
##      `TextDraw.line_advance()` 走 —— 不再自己写 `size + 2`。
##
## `\n` 显式换行仍然支持（第 40 轮业主："警告文本全部支持多行"）。
func _draw_message(font: Font) -> void:
	if font == null or not _message.is_visible():
		return
	var k := _k()
	var size := _fs(6)
	var alpha := _message.alpha()
	var y := roundf(_column_size().y + 7.0 * k)
	var advance := TextDraw.line_advance(size) * k
	for line in TextEscapes.lines(_message.text):
		var baseline := Vector2(0.0, roundf(y))
		var fill := FadingMessage.COLOR_TEXT
		fill.a *= alpha
		var outline := FadingMessage.COLOR_OUTLINE
		outline.a *= alpha
		TextDraw.draw(self, font, line, baseline, size, fill,
			maxi(1, int(round(2.0 * k))), outline)
		y += advance


## 调试读数
func describe() -> String:
	return "pack anchor=%s base=%d types=%s cards=%d shown=%d hand=%s msg=%s prebattle=%s" % [
		"right" if anchor == ANCHOR_RIGHT else "left", slot_base,
		str(allowed_types), _cards.size(), card_count(),
		hand().describe(), _message.describe(),
		("dock=%s reveal=%.2f enabled=%s" % [
			"left" if prebattle_dock == DOCK_LEFT_COLUMN else "official",
			_prebattle_reveal, str(prebattle_enabled)]) if prebattle_edit else "off"]
