extends Node2D

## **关卡开始之前的流程**（第 42 轮新增；**第 42 轮续与第 43 轮续改了开场运镜**）。
##
## ── 业主第 42 轮续对开场的规格（原文）────────────────────────
##   *"开场演出更改：镜头先就在比正常的位置略微偏左一点的位置并停留，
##   然后移动到很右边以便展示当前关卡会出的僵尸并停留，然后略微左移，
##   选卡界面滑入。"*
##
## ── 第 43 轮续的四条修订（业主原文）──────────────────────────
##   * 第一段"持续时间应当比现在更长一些"，且台词字体改为 **burbank 风格（bold 字重）**；
##   * 第二段"本关会出的僵尸不应展示在草坪上方，预期为应当展示在迷雾区域内
##     （期间迷雾区域暂无迷雾），并且应当在开场动画之前就已经被生成到场上，
##     等到正式开始游戏、迷雾出现、玩家看不到这些僵尸后再被瞬间直接移除"；
##   * 第三段"镜头只应当略微往左平移一点点，目前往左的幅度过大"；"所有的选卡组件
##     应当从屏幕下方从左到右先后错峰同时向上滑入屏幕"；
##   * *"预览战场按钮被丢掉了。请在暂停按钮左侧加上预览战场按钮。"*
##
## ── 因此现在是**三段运镜 + 错峰滑入**（时间轴在下面那几个常量里）──────
##
##   | 阶段 | 镜头 | 屏幕上有什么 |
##   |---|---|---|
##   | ① `PHASE_INTRO`  | **停在"正常机位略微偏左"**（停留得比较久） | 底部那句"XX 的房子"淡入（burbank bold） |
##   | ② `PHASE_LINEUP` | **移到很右边**（让**迷雾区**落在屏幕约 62% 处）并停留 | 台词淡出，迷雾区里的僵尸淡入 |
##   | ③ `PHASE_SELECT` | **略微左移 24 像素**（`SELECT_PULLBACK_X`） | 选卡界面**从屏幕下方错峰滑入**（左 -> 中 -> 右） |
##   | ④ `PHASE_STARTING`（第 45 轮新增） | **从选卡机位缓动回正式机位**（可跳过） | 选卡界面已滑走；开场名单僵尸**淡出消失** |
##   | ⑤ `PHASE_DONE`   | 交还战斗层（正式机位 = 庭院中心） | 无（READY/SET/PLANT! 由战斗层接管） |
##
##   ── 第 45 轮的两处改动（业主）──────────────────────────────
##   * **退场 / 重新进场改成 2 倍速**：`PANEL_SLIDE_CS = PAN_LEFT_CS / 2`（0.45 秒），
##     最初入场仍用时间轴的 `PAN_LEFT_CS`（0.9 秒）；
##   * **"开始游戏"确认后新增 1.5 秒可跳过的过渡**（`PHASE_STARTING`）：面板滑出完成后
##     镜头从当时的**实际**机位缓动到 `gameplay_position()`、名单僵尸 1 -> 0 淡出，
##     跑完才调 `_start_now()` —— 于是 READY/SET/PLANT! 只在这之后出现。
##     期间玩法仍然冻结；`skip()` 在过渡中 = 立刻结束过渡并开打。
##
##   ⚠ **玩法在整段期间完全冻结**：`Battle._tick_cs()` 在 `is_active()` 为 true 时直接返回
##     （阳光不涨、波次不动、僵尸不走）。`PHASE_STARTING` 也属于"期间"。
##
## ── 开场那批僵尸：**真实实体**（第 43 轮续）──────────────────
##   业主：*"应当在开场动画之前就已经被生成到场上，等到正式开始游戏、迷雾出现、
##   玩家看不到这些僵尸后再被瞬间直接移除。"*
##
##   因此它们是 `Battle.spawn_lineup_zombie()` 生成的**真 `Zombie` 实体**
##   （不是占位图形），站位限制在**迷雾区那一条**里（草坪右边缘之外、庭院右边界之内，
##   纵向只用草坪自己的那几行 —— 不再往草坪上下借行，那是业主这一轮明确否掉的做法）。
##   演出期间迷雾**不显示**（`Battle.set_fog_shown(false)`），正式开始游戏时
##   迷雾出现、它们被瞬间收掉（`Battle.dismiss_lineup_zombies()`）。
##
## ── 僵尸名单的两处展示（业主："开场演出里就在右侧展示一遍，选卡界面的右侧区域
##    继续展示同一批"）──────────────────────────────────────────
##   ① **开场**：世界坐标里那批真僵尸（随镜头一起动）；
##   ② **选卡界面**：`ui/seed_select_panel.gd` 的右侧那一段自己画（**屏幕坐标**），
##      并且它自己处理"悬停 / 按住看名字与简介"。
##   两处用的是同一份名单（`LevelData.resolved_zombie_roster()`）。
##
## ── 暂停按钮与"预览战场"按钮：**都在右上角**（第 42 轮续 / 第 43 轮续）──
##   业主：*"因为选卡界面的功能和外观预期都和游戏中的暂停按钮（按 ESC）一样，
##   为此请全程使用同一个在界面右上角的暂停按钮。"*
##   因此本类**不画暂停按钮**：那一个由 `ui/speed_controls.gd` 统一负责
##   （`set_compact(true)` = 只显示暂停）。本类只画**它左边**的"预览战场"按钮
##   （业主第 43 轮续："请在暂停按钮左侧加上预览战场按钮"）—— 位置由
##   `SpeedControls.pause_rect()` 给，因此两个按钮永远并排。
##
## ── 建立顺序（⚠ 一个必须遵守的约束）─────────────────────────
##   `Battle._build_nodes()` 里"建到一半"时战斗界面还不全（卡槽、阳光 HUD 都在它后面），
##   而本类要**藏**那些界面。因此本类**不用 `_ready()`**：
##   由 Battle 在 `_build_nodes()` **全部结束之后**显式调 `start()`，再调 `finish_setup()`。
##
## 实现约定：不使用 class_name，一律通过
##   const LevelIntro = preload("res://gameplay/battle/level_intro.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")
## 地图类型的唯一清单（第 42 轮）：底部那句台词"是什么"由它决定
const MapTypes = preload("res://core/map_types.gd")
const Fonts = preload("res://core/fonts.gd")
## **文字打印的唯一实现**（第 41 轮）
const TextDraw = preload("res://core/text_draw.gd")
const TextEscapes = preload("res://core/text_escapes.gd")
## 玩家设置（第 42 轮）："自动重复上一次的选卡"那个开关在它里面
const GameSettings = preload("res://core/game_settings.gd")
## 玩家档案（第 42 轮）：上一次的选卡存在它里面，记下这一次也走它
const PlayerProfile = preload("res://core/player_profile.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
## **会自己消失的提示**（第 41 轮）：图鉴占位提示共用它
const FadingMessage = preload("res://core/fading_message.gd")
## 选卡界面（第 42 轮）
const SeedSelectPanel = preload("res://ui/seed_select_panel.gd")
## **内容注册表**（第 44 轮）：关卡里那些"写 id 的名单"（禁用植物 / 禁用僵尸）靠它解析
const ContentRegistry = preload("res://core/content_registry.gd")

# ---------------------------------------------------------------------------
# 阶段
# ---------------------------------------------------------------------------

const PHASE_NONE := 0
const PHASE_INTRO := 1
const PHASE_LINEUP := 2
const PHASE_SELECT := 3
const PHASE_DONE := 4
## **"开始游戏"确认之后的过渡阶段**（第 45 轮新增；值取 5，**既有 0~4 一律不动**）。
##
## 面板滑出动画跑完之后进入本阶段，持续 `START_TRANSITION_CS`：
##   ① 镜头从"过渡开始那一刻的实际机位"缓动到 `gameplay_position()`；
##   ② 开场那批名单僵尸 1 -> 0 淡出；
##   ③ 跑完（或玩家点击跳过）才调 `_start_now()`，于是 READY/SET/PLANT! 只在这之后出现。
## 期间 `is_active()` 仍为 true -> `Battle._tick_cs()` 照旧不推进（玩法冻结）。
const PHASE_STARTING := 5

# ---------------------------------------------------------------------------
# ⭐ 时间轴（业主想改"演出多快"就改这一段；单位一律厘秒）
# ---------------------------------------------------------------------------
#
#   0              150            270      330      420
#   |   停留(久)    |<-- 移到很右 -->|  停留  |<-- 略左移 + 错峰滑入 -->|
#   台词：  |<-- 淡入 -->|<------ 淡出 ------>|
#   僵尸：                 |<-- 淡入 -->|（一直可见）
#   面板：                                        |<-- 左/中/右错峰滑入 -->|
#
# 业主这一轮给的三个动作各自都要"停一下"，因此把停留拆成两段。

## 开场那一段"略微偏左"停留多久（给台词淡入留时间）
##
## ⚠ 第 43 轮续：业主 *"第一段的持续时间应当比现在更长一些"* —— 60 -> 150 厘秒。
const INTRO_HOLD_CS := 150
## 从"略微偏左"移到"很右边"用多久
const PAN_RIGHT_CS := 120
## 到很右边之后停留多久（这段时间里玩家看这一关会出的僵尸）
const LINEUP_HOLD_CS := 60
## 从"很右边"略微左移 + 选卡界面错峰滑入用多久
##
## ⚠ 第 43 轮续：60 -> 90 厘秒。面板改成"左 / 中 / 右三段先后从屏幕下方滑入"，
##   因此需要比"整块一起滑"多一点时间，否则错峰看不出来（业主："极短延迟"）。
const PAN_LEFT_CS := 90
## 台词淡出用多久
const TEXT_FADE_OUT_CS := 40
## 台词从开场起多久开始淡入
const TEXT_FADE_IN_CS := 20
## 僵尸名单从"开始右移"之后多久开始淡入
const LINEUP_FADE_IN_CS := 30

## 开场机位相对"正式机位"的横向偏移（负数 = 偏左）
##
## 业主："镜头先就在比正常的位置略微偏左一点的位置并停留"。
const INTRO_OFFSET_X := -16.0

## **"展示机位"相对正式机位往右挪多少**（像素）。
##
## ── ⚠⚠ 第 44 轮的重大修订：机位**不许把草坪挤出屏幕** ─────────────
##   业主第 44 轮：*"我希望在进入关卡时，场景应当和实际开始游戏后的放大倍率是一样的：
##   正式游戏时场景是多大，展示和预览场景时场景就应该也是多大。"*
##   他随后在选项里明确了现象：**"开场/选卡时草坪被裁切，看起来像被放大"**。
##
##   根因：第 42 轮续那个"移到很右边"的机位是"让迷雾区落在屏幕宽度 62% 处"
##   （旧常量 `LINEUP_STRIP_SCREEN_RATIO = 0.62`），在 480×270 的画布上算出来
##   比正式机位**右移约 200 像素** —— 整整 416 像素宽的庭院因此有半座被推出屏幕。
##   屏幕上看到的"一格 32 像素"没变，但**能看到的内容**只有一半，
##   于是观感就是"被放大了"。
##
##   现在所有演出机位都被夹进 `camera_x_bounds()`（= 整座庭院都能看见的范围），
##   因此屏幕上草坪的可见范围与正式游戏**逐像素相同**，而"三段运镜"仍然存在：
##   偏左 16 -> 偏右 24 -> 回中间偏右一点（幅度小、不裁切）。
##   ⚠ 如果窗口窄到"庭院刚好占满屏幕"，这个夹取会让三段**一动不动** ——
##     那是业主选定的取舍（"不裁切"优先于"运镜幅度"）。
const LINEUP_SHIFT_X := 24.0

## 第三段"略微左移"的幅度（像素）。
##
## ⚠ 第 43 轮续：业主 *"第三段，镜头只应当略微往左平移一点点，目前往左的幅度过大"*。
##   第 42 轮续的 `select_position()` 曾算出"左移 326 像素"，现在它是
##   "展示机位再往左挪 24 像素"（并同样经过 `camera_x_bounds()` 的夹取）。
const SELECT_PULLBACK_X := 24.0

## **选卡界面滑入 / 滑出用多少厘秒**。
##
## ── ⚠⚠ 第 45 轮：退场 / 重新进场改成**入场最后一段的 2 倍速**（业主）──
##   业主第 45 轮原话：*"选卡界面的三个板块的退场动画是正常工作的（只是速度比较慢，
##   我希望将其速度变为现在的2倍）"*，并进一步确认：*"只改退场 + 重新进场（0.45 秒），
##   最初入场保持 0.9 秒"*。
##
##   因此这里从 `PAN_LEFT_CS / 2` **派生**（90 / 2 = 45 厘秒 = 0.45 秒）：
##     * **入场**（第一段滑入）仍然用时间轴里那一段的 `PAN_LEFT_CS`（90 厘秒），不受影响；
##     * **退场 / 重新进场**由 `_step_panel_slide()` 每厘秒推 `1 / PANEL_SLIDE_CS` = 2 倍速。
##
##   ⚠ **不要**直接改 `PAN_LEFT_CS` —— 那会把入场（以及时间轴的总时长）一起改掉。
##   ⚠ "退场与重新进场速度相同"仍然由**同一个常量**保证（业主第 44 轮的要求），
##     而且镜像顺序由 `layout(progress)` 的"进度往回走"天然给出（见那个函数的说明）。
const PANEL_SLIDE_CS := PAN_LEFT_CS / 2

## **"开始游戏"确认之后的过渡时长**（厘秒，第 45 轮新增）。
##
## 业主第 45 轮原话：*"在选卡界面中，玩家确定开始游戏时，留一点时间（可跳过）来演出动画
## 以减轻这里的突兀感。大约留个一两秒钟左右的时间，把镜头移回战场上的正确位置，同时预览
## 僵尸淡出消失，然后才播放 ready set plant。"*
##
## 1.5 秒 = 150 厘秒：面板滑走之后，镜头从**那一刻的实际机位**缓动到正式机位
## （`gameplay_position()`），同时名单僵尸 1 -> 0 淡出；跑完才开打。
## 期间玩家点屏幕任意位置 = 立刻结束过渡（沿用 `Battle._input()` 已有的 skip 路径）。
const START_TRANSITION_CS := 150


## 开场那批僵尸离迷雾区左右边界的空隙（像素）
const LINEUP_MARGIN_X := 2.0

## "预览战场"按钮的尺寸与它离暂停按钮的空隙（**设计像素**）
const PREVIEW_BUTTON_SIZE := Vector2(54.0, 18.0)
const PREVIEW_BUTTON_GAP := 4.0
const PREVIEW_BUTTON_FONT := 8

## "预览战场"镜头平移的**固定步长**（每厘秒走整段路程的比例）。
##
## ⚠ 业主第 42 轮的原话是"镜头平移到和正式开始游戏时一样的位置"，因此不是瞬间切换。
##   0.03 / 厘秒 ≈ 0.33 秒走完（见设计文档 11.13.5）。
const LAWN_PAN_STEP := 0.03

## 镜头平移的缓动曲线（3t² − 2t³：平滑起步 + 平滑收尾；改成 `t` 就是匀速）
static func _ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## **整段演出播完需要多少厘秒**
static func total_cs() -> int:
	return INTRO_HOLD_CS + PAN_RIGHT_CS + LINEUP_HOLD_CS + PAN_LEFT_CS


## 时间轴换算的**唯一**算式（纯静态，自测可以直接喂数字断言）。
##
## 返回：
##   `phase`        当前阶段（`PHASE_INTRO` / `PHASE_LINEUP` / `PHASE_SELECT`）
##   `camera_t`     镜头在整条路径上的进度（0 = 略微偏左，1 = 很右边，2 = 略微左移的终点）
##   `text_alpha`   底部台词的透明度
##   `lineup_alpha` 僵尸名单的透明度
##   `slide`        选卡界面的滑入进度（1 = 完全在屏幕右边缘之外，0 = 就位）
static func timeline_at(cs: int) -> Dictionary:
	var t := float(maxi(0, cs))
	var intro_end := float(INTRO_HOLD_CS)
	var right_end := intro_end + float(PAN_RIGHT_CS)
	var lineup_end := right_end + float(LINEUP_HOLD_CS)
	var total := lineup_end + float(PAN_LEFT_CS)
	# ── 镜头 ──────────────────────────────────────────────
	var camera_t := 0.0
	if t <= intro_end:
		camera_t = 0.0
	elif t < right_end:
		camera_t = (t - intro_end) / float(maxi(1, PAN_RIGHT_CS))
	elif t <= lineup_end:
		camera_t = 1.0
	else:
		camera_t = 1.0 + clampf((t - lineup_end) / float(maxi(1, PAN_LEFT_CS)), 0.0, 1.0)
	# ── 台词 ──────────────────────────────────────────────
	var text_alpha := clampf(t / float(maxi(1, TEXT_FADE_IN_CS)), 0.0, 1.0)
	if t > intro_end:
		text_alpha = 1.0 - clampf((t - intro_end) / float(TEXT_FADE_OUT_CS), 0.0, 1.0)
	# ── 僵尸名单 ──────────────────────────────────────────
	var lineup_alpha := 0.0
	if t > intro_end:
		lineup_alpha = clampf((t - intro_end - float(LINEUP_FADE_IN_CS))
			/ float(LINEUP_FADE_IN_CS), 0.0, 1.0)
	# ── 选卡界面滑入 ──────────────────────────────────────
	var slide := 1.0
	if t > lineup_end:
		slide = 1.0 - clampf((t - lineup_end) / float(maxi(1, PAN_LEFT_CS)), 0.0, 1.0)
	# ── 阶段 ──────────────────────────────────────────────
	var phase := PHASE_INTRO
	if t > intro_end:
		phase = PHASE_LINEUP
	if t >= total:
		phase = PHASE_SELECT
		camera_t = 2.0
		slide = 0.0
		lineup_alpha = 1.0
		text_alpha = 0.0
	return {"phase": phase, "camera_t": camera_t, "text_alpha": text_alpha,
		"lineup_alpha": lineup_alpha, "slide": slide}

# ---------------------------------------------------------------------------
# 僵尸名单的站位（"看上去均匀的随机"）
# ---------------------------------------------------------------------------
#
# ── 业主的规格（第 42 轮原文）────────────────────────────────
#   *"僵尸在右边的站位是看上去均匀的随机——注意是看上去均匀的随机，而不是完全的随机——
#   这是为了让僵尸之间尽可能不互相遮挡，为此你自行确定一个可能合适的僵尸被生成时互相的
#   间距的算法及其数值。"*
#
# ── 第 43 轮续：站位被限制在**迷雾区那一条**里 ─────────────────
#   业主：*"第二段中本关会出的僵尸不应展示在草坪上方，预期为应当展示在迷雾区域内。"*
#
#   于是横向范围 = 草坪右边缘之外、庭院右边界之内（宽 `GameConstants.FOG_WIDTH` = 64），
#   纵向范围 = **草坪自己的那几行**（第 42 轮续曾往草坪上下各借一行，业主这一轮明确否掉）。
#   64 像素只放得下最多 2 列（列间距 = 最宽身宽 + `COLUMN_MIN_GAP`），
#   因此这个棋盘是"5 行 × 最多 2 列"= 最多 10 只不互相遮挡。
#
#   做法：先按网格均匀铺开，再用**固定种子**的 Fisher–Yates 洗牌决定"谁站哪个格子"。
#   于是间距有保证（不互相遮挡），而分布看起来是随机的、且每次进关都一样（自测可断言）。

## 站位洗牌的固定种子（改它就是改"看起来的随机分布"）
const LAYOUT_SEED := 20261015
## 两列之间的**最小**水平空隙（虚拟像素，除了身宽之外还要留这么多）
const COLUMN_MIN_GAP := 4.0
## 最多放几列（再多就往屏幕外去了，宁可让它们往纵向排）
const MAX_COLUMNS := 3

## 底部台词的字号与距屏幕下边缘的距离
const INTRO_TEXT_BOTTOM := 18.0
const INTRO_TEXT_FONT := 14
## 地图名字（"草坪"）画在台词上方一点，字号小一号
const MAP_NAME_FONT := 7


## **名单里第 `index` 只该站在哪**（纯静态算式：不碰任何节点，自测可直接断言）。
##
## 参数：
##   * `area`    —— 允许站人的矩形（**世界坐标**，本类传的是**草坪本身**：
##                  第 43 轮续起名单不再往草坪上下借行）；
##   * `centers` —— 纵向可用的那些行的中心 y（**从上到下**）；
##   * `x_left` / `x_right` —— 横向可用范围（世界坐标，本类传的是**迷雾区那一条**）；
##   * `sizes`   —— 每只的碰撞箱尺寸（`ZombieData.box_size()`）。
##
## 返回 `Array[Vector2]`（世界坐标的中心点），长度 = `sizes.size()`。
static func slot_positions(area: Rect2, centers: Array, x_left: float, x_right: float,
		sizes: Array) -> Array:
	var count: int = sizes.size()
	var result: Array = []
	if count <= 0:
		return result
	# 1) 横向：列间距 = 最宽的身宽 + 最小空隙（保证不互相遮挡）
	var widest := 1.0
	for size in sizes:
		widest = maxf(widest, float((size as Vector2).x))
	var pitch := widest + COLUMN_MIN_GAP
	var span := maxf(pitch, x_right - x_left)
	var columns := clampi(int(floor(span / pitch)), 1, MAX_COLUMNS)
	columns = mini(columns, count)
	# 2) 纵向：能用的格子中心（落在 `area` 里的那些行）
	var usable: Array = []
	for center in centers:
		var y := float(center)
		if y >= area.position.y and y <= area.end.y:
			usable.append(y)
	if usable.is_empty():
		usable.append(area.get_center().y)
	# 3) 列的实际 x：在 `[x_left, x_right]` 里**均匀铺开**
	var xs: Array = []
	if columns <= 1:
		xs.append(x_left + widest * 0.5)
	else:
		var step := (span - widest) / float(columns - 1)
		for column in columns:
			xs.append(x_left + widest * 0.5 + float(column) * step)
	# 4) 把"列 × 行"的格子按固定顺序列出，再用固定种子洗牌
	var cells: Array = []
	for row in usable.size():
		for column in columns:
			cells.append(Vector2i(column, row))
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	# 5) 前 `count` 个格子就是它们的位置
	for index in count:
		var cell: Vector2i = cells[index % cells.size()]
		result.append(Vector2(float(xs[cell.x]), float(usable[cell.y])))
	return result


var _battle = null
var _level: Resource = null
var _grid_manager = null
var _camera: Camera2D = null
var _screen_ui = null
var _player_name: String = ""
var _slots := {}

## 演出期间被藏起来的那些战斗界面组件（`_hide_combat_ui()` 填，`_restore_combat_ui()` 用）
var _saved_visible: Array = []

## 舞台层：开场那批僵尸（**真实实体**，住在战斗层的僵尸层里；本类只持有引用）
## —— 第 43 轮续起不再自己建占位图形（见文件头"开场那批僵尸：真实实体"）。
## 界面层：底部那句台词 + 图鉴占位提示 + 右上角"预览战场"按钮（**屏幕坐标**）
var _text_layer: Control = null
var _hint_layer: Control = null
## 右上角那两个按钮所在的层（"预览战场"按钮就画在这里；z_index 高于选卡界面）
var _button_layer: Control = null
## 选卡界面（屏幕坐标；入场时**从屏幕下方错峰向上滑入**）
var _panel = null

var _started: bool = false
## 名单已经建过了吗（`on_layout_ready()` 只建一次；见那里的说明）
var _lineup_built: bool = false
var _phase: int = PHASE_NONE
var _elapsed_cs: int = 0
## 暂停中（暂停期间时间轴不推进，但玩家可以看名单 / 点图鉴）
var _paused: bool = false
## "预览战场"的镜头平移进度（0 = 选卡机位，1 = 正式开始游戏时的机位）
var _lawn_pan: float = 0.0
## **选卡界面正在滑出（+1）/ 滑回（-1）/ 没在动（0）**（第 44 轮新增）。
##
## 业主：*"预览战场时或开始游戏时，选择植物界面会按照和入场完全镜像的顺序和相同的速度
## 退场；停止预览时，一切以和入场一样的顺序和速度回来。"*
## 因此"收起 / 放回"不再是一次性的 `visible = false`，而是**每厘秒推一格**的动画：
## 本变量就是方向，进度存在面板自己的 `slide()` 里。
var _panel_slide_step: float = 0.0
## **"开始游戏"在等面板滑出动画跑完**（第 44 轮）：非空 = 有一局在等着开打。
##
## 形状：`{"plants": Array, "special_plants": Array, "skipped": bool}` —— 与
## `_start_with()` 的三个参数一一对应。
##
## ⚠ 第 45 轮起它**多活了一个阶段**：面板滑出完成 -> `PHASE_STARTING` 的 1.5 秒过渡
##   期间它仍然非空（过渡跑完才由 `_finish_start_transition()` 取走并开打）。
var _pending_start: Dictionary = {}
## **"开始游戏"过渡已经推进了多少厘秒**（第 45 轮；0 起算，到 `START_TRANSITION_CS` 结束）
var _start_transition_cs: int = 0
## 过渡开始那一刻的**实际**机位（第 45 轮）。
## ⚠ 不假设它等于哪个"设计机位"：玩家可能先点过"预览战场"，镜头也许正停在半路。
var _start_camera_from: Vector2 = Vector2.ZERO
## 过渡开始时名单僵尸的不透明度（同上：从**实际值**出发，而不是假设 1.0）
var _start_lineup_alpha: float = 1.0
## 名单僵尸**当前**的不透明度（`_set_lineup_alpha()` 是唯一写入点）
var _lineup_alpha_now: float = 0.0
var _codex_hint := FadingMessage.new()

## 名单里每一只的：节点 / 数据 / 中心点 / 尺寸
## （`node` 是战斗层那批真僵尸里的一个，由 `Battle.dismiss_lineup_zombies()` 收掉）
var _lineup: Array = []


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

## 由 `gameplay/battle/battle.gd` 在 `add_child()` **之前**调用。
func setup(battle, level: Resource, grid_manager, camera: Camera2D, screen_ui_layer,
		player_name: String, slots: Dictionary) -> void:
	_battle = battle
	_level = level
	_grid_manager = grid_manager
	_camera = camera
	_screen_ui = screen_ui_layer
	_player_name = player_name
	_slots = slots


## **由 Battle 在 `_build_nodes()` 全部结束之后调用**（不是 `_ready()`，见文件头）。
func start() -> void:
	if _started:
		return
	_started = true
	set_physics_process(true)
	# 演出期间迷雾区**不显示**（业主第 43 轮续："期间迷雾区域暂无迷雾"）——
	# 否则那批站在迷雾区里的僵尸根本看不见。
	if _battle != null and _battle.has_method("set_fog_shown"):
		_battle.set_fog_shown(false)
	_build_screen_layers()
	# ⚠ **名单不在这里建**（第 43 轮续）：这一刻网格还没 configure，站位会算错。
	#   由 `Battle._ready()` 在 `_apply_layout()` 之后调 `on_layout_ready()`。
	_hide_combat_ui()
	# 先摆到"演出开始"的机位，避免第一帧闪一下正式机位
	# （⚠ 这一刻草坪也还没 configure，因此 `on_layout_ready()` 会按真实草坪再摆一次）
	if _camera != null:
		_camera.position = intro_position()
		_camera.make_current()
	_phase = PHASE_INTRO
	_elapsed_cs = 0
	# 无头（`--headless`）下没有鼠标、也没有人看：直接跳到选卡阶段。
	# 传 `-- --wait-intro` 可以强制把演出播完（用来验证它本身，理由同 `ready_set_plant.gd`）。
	if DisplayServer.get_name() == "headless" and not _arg_present("--wait-intro"):
		_finish_intro()
	else:
		_apply_timeline(timeline_at(0))


## **网格布局就绪**（由 `Battle._ready()` 在 `_apply_layout()` 之后调用一次，第 43 轮续）。
##
## ── 为什么需要这个钩子（第 43 轮续修的真 bug）────────────────
##   开场那批僵尸的站位完全建立在**草坪矩形**上（迷雾区 = 草坪右边缘之外那一条），
##   而 `Battle._build_nodes()` 结束时网格**还没有 configure**（`Grid.new()` 是 0 行 0 列，
##   `_apply_layout()` 才配行列与原点）。第 42 轮续那一版是在 `start()` 里建名单的，
##   于是 `lawn_rect()` 是 `(0, 0, 0, 0)`、名单被摆到了**世界坐标的左上角** ——
##   玩家看到的现象正是业主这一轮报的"僵尸展示在草坪上方"，而不是在迷雾区里。
##
##   于是现在：`start()` 只做"界面"那一半，名单改到本函数里建（**只建一次**）。
##   此后网格再变（换分辨率 / 放大倍数 / 换窗口比例）时，名单跟着草坪**刚性平移**
##   （`ZombieManager.reflow_to_layout()`），因此不需要重建。
func on_layout_ready() -> void:
	if not _started or _lineup_built or _phase == PHASE_DONE:
		# ⚠ `_phase == PHASE_DONE` 这一条是必需的：无头 / "两组都装得下"那两条路会在
		#   `start()` 里**当场**走完演出并交还控制权，而本函数是 `Battle._ready()`
		#   在那之后才调的 —— 不挡这一道就会在**游戏已经开始之后**又生成一批名单僵尸
		#   （场上有两只没人管的僵尸、还会被小推车与波次统计到）。第 43 轮续自测抓到。
		return
	_lineup_built = true
	_build_lineup()
	# 机位也按**配置好的**草坪重算一次（`start()` 那一刻算出来的是 0 行网格的机位）
	if _phase != PHASE_DONE:
		_apply_timeline(timeline_at(_elapsed_cs))


func _build_screen_layers() -> void:
	# 台词、提示与按钮层都是 `MOUSE_FILTER_IGNORE`：鼠标交给选卡界面与战斗层，
	# 本类自己不收 GUI 事件（开场期间"点屏幕跳过"与"点预览战场按钮"都由 Battle 转发，
	# 见 `skip()` 与 `handle_screen_click()`）。
	_text_layer = _make_layer("LevelIntroText", 20)
	_text_layer.draw.connect(_draw_intro_text)
	_hint_layer = _make_layer("LevelIntroHint", 20)
	_hint_layer.draw.connect(_draw_hint)
	# ⚠ "预览战场"按钮那一层必须**高于**选卡界面（它 z_index = 0）：
	#   面板收起来之后，那个按钮是玩家唯一的回头路（见 `preview_button_rect()`）。
	_button_layer = _make_layer("LevelIntroButtons", 21)
	_button_layer.draw.connect(_draw_preview_button)
	# ⚠ 选卡界面必须**晚于**台词与提示加入：它要盖住那两层（同 z_index 时后加的在上面）
	_build_panel()


func _make_layer(node_name: String, layer_z_index: int) -> Control:
	var control := Control.new()
	control.name = node_name
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.z_index = layer_z_index
	if _screen_ui != null:
		_screen_ui.add_child(control)
	else:
		add_child(control)
	return control


## 建开场那批僵尸：**真 `Zombie` 实体**，站在**迷雾区那一条**上（第 43 轮续）。
##
## ⚠ 它们由战斗层生成（`Battle.spawn_lineup_zombie()`）并住在战斗层的僵尸层里，
##   本类只留引用用来做淡入。因此"谁负责生成 / 谁负责收掉"是清楚的：
##   **本类生成、战斗层在正式开始游戏时瞬间收掉**（见 `Battle.dismiss_lineup_zombies()`）。
##
## ⚠ 顺序：必须在 `Battle._tick_cs()` 开始推进之前建好 —— 本函数由 `start()` 调，
##   而 `start()` 时 `prebattle_active()` 已经是 true，玩法整段冻结。
func _build_lineup() -> void:
	if _level == null or _grid_manager == null or _battle == null:
		return
	if not _battle.has_method("spawn_lineup_zombie"):
		return
	var entries := lineup_entries()
	if entries.is_empty():
		return
	var sizes: Array = []
	for zombie in entries:
		sizes.append(zombie.box_size())
	var positions := slot_positions(_lineup_area(), _row_centers(), _lineup_x_left(),
		_lineup_x_right(), sizes)
	for index in entries.size():
		var data: Resource = entries[index]
		var center: Vector2 = positions[index] if index < positions.size() \
			else _lineup_area().get_center()
		# 站位给的是"迷雾区里的中心点"，而 `ZombieManager.spawn()` 要的是**行号** +
		# 中心 x（行的 y 由网格自己算）—— 因此这里把 y 反查回行号。
		var node = _battle.spawn_lineup_zombie(data, _row_at_y(center.y), center.x)
		if node == null:
			continue
		_lineup.append({"node": node, "data": data, "center": center,
			"size": data.box_size()})
	# 一开始全透明：台词那一段玩家不该看见它们，右移时再淡入
	_set_lineup_alpha(0.0)


## 这一关会出的僵尸名单 -> "逐只"的列表（`count` = 这一种展示几个）
##
## 展开规则只有这一份实现：开场舞台与选卡界面右段都用它，因此两处**永远同一批**。
func lineup_entries() -> Array:
	var entries: Array = []
	if _level == null:
		return entries
	for item in _level.resolved_zombie_roster():
		var zombie: Resource = item.get("zombie")
		if zombie == null:
			continue
		for _i in maxi(1, int(item.get("count", 1))):
			entries.append(zombie)
	return entries


# ---------------------------------------------------------------------------
# 几何（与镜头无关的量都是纯函数，自测可以直接算）
# ---------------------------------------------------------------------------

## 网格（草坪）的像素矩形
func lawn_rect() -> Rect2:
	if _grid_manager == null or _grid_manager.grid == null:
		return Rect2()
	return Rect2(_grid_manager.grid.origin, _grid_manager.grid.pixel_size())


## 庭院外框（含房屋、小推车通道与右侧出怪区）
func yard_rect() -> Rect2:
	return GameConstants.yard_rect_for(lawn_rect())


## **正式开始游戏时的机位**（= 庭院中心）
func gameplay_position() -> Vector2:
	return yard_rect().get_center()


## **开场机位**：业主"镜头先就在比正常的位置略微偏左一点的位置并停留"。
##
## "正常的位置" = 正式机位（庭院中心）。第 44 轮起它还会被 `_clamp_camera_x()` 夹一次
## （保证整座庭院都在屏幕里，见 `LINEUP_SHIFT_X` 那一大段说明）。
func intro_position() -> Vector2:
	var base := gameplay_position()
	return Vector2(_clamp_camera_x(base.x + INTRO_OFFSET_X), base.y)


## **选卡阶段的机位**：业主第 43 轮续 *"第三段，镜头只应当略微往左平移一点点"*。
##
## 它就是"展示机位"**再往左挪 `SELECT_PULLBACK_X` 像素**（24 像素 = 屏宽的 5%），
## 再夹进 `camera_x_bounds()`。
func select_position() -> Vector2:
	var line := lineup_position()
	return Vector2(_clamp_camera_x(line.x - SELECT_PULLBACK_X), line.y)


## 名单允许站人的纵向范围 = **草坪自己**（第 43 轮续起不再往上下借行）
func _lineup_area() -> Rect2:
	return lawn_rect()


## 纵向可用的那些行的中心 y（= 草坪自己的每一行）
func _row_centers() -> Array:
	var result: Array = []
	if _grid_manager == null or _grid_manager.grid == null:
		return result
	var grid = _grid_manager.grid
	for row in grid.rows:
		result.append(grid.cell_center(0, row).y)
	return result


## 某个 y 落在第几行（`ZombieManager.spawn()` 要行号，而站位算式给的是中心点）
func _row_at_y(y: float) -> int:
	var best := 0
	var best_delta := INF
	if _grid_manager == null or _grid_manager.grid == null:
		return best
	var grid = _grid_manager.grid
	for row in grid.rows:
		var delta := absf(grid.cell_center(0, row).y - y)
		if delta < best_delta:
			best_delta = delta
			best = row
	return best


## 名单的横向可用范围：**迷雾区那一条**（草坪右边缘之外、庭院右边界之内）
##
## ⚠ 一律只看**草坪矩形**这一个与镜头无关的量 —— 第 42 轮那个"右边界读当前镜头"
##   造成的反馈环（镜头把自己越拽越左）因此从结构上不可能再出现。
func _lineup_x_left() -> float:
	return lawn_rect().end.x + LINEUP_MARGIN_X


## 迷雾区的右边界（= 庭院右边界）
func _lineup_x_right() -> float:
	return maxf(_lineup_x_left() + 1.0,
		lawn_rect().end.x + float(GameConstants.FOG_WIDTH) - LINEUP_MARGIN_X)


## **"展示机位"**：正式机位往右 `LINEUP_SHIFT_X`，并夹进 `camera_x_bounds()`。
##
## ⚠ 第 44 轮：业主 *"正式游戏时场景是多大，展示和预览场景时场景就应该也是多大"*。
##   因此这里**不再**由"迷雾区落在屏幕的哪个比例"反推机位（那会算出一次 200 像素的
##   右移、把半个庭院推出屏幕）。现在它只是"略微往右挪一点"，而**能不能挪**由
##   `_clamp_camera_x()` 说了算 —— 于是"整座庭院始终可见"这条不变量由**一个函数**保证。
func lineup_position() -> Vector2:
	var base := gameplay_position()
	return Vector2(_clamp_camera_x(base.x + LINEUP_SHIFT_X), base.y)


## **横向机位的允许范围**：整座庭院（黄框，含房屋、草坪与右侧迷雾区）都还在屏幕里的
## 那一段 x。返回 `Vector2(min_x, max_x)`。
##
## ⚠ 这是第 44 轮修"开场时草坪被裁切、看起来像被放大"的**唯一落点**：
##   所有演出机位（`intro_position()` / `lineup_position()` / `select_position()`）
##   都要经过它，因此不可能再有哪一段把庭院推出屏幕。
##
## ⚠ 拿不到视口（自测里单独实例化）时返回"只能停在庭院中心"—— 宁可不动，也不裁切。
func camera_x_bounds() -> Vector2:
	var yard := yard_rect()
	var center := yard.get_center().x
	var viewport := get_viewport()
	if viewport == null:
		return Vector2(center, center)
	var visible := viewport.get_visible_rect().size
	var slack := maxf(0.0, (visible.x - yard.size.x) * 0.5)
	return Vector2(center - slack, center + slack)


## 把一个机位 x 夹进"整座庭院都看得见"的范围（见 `camera_x_bounds()`）
func _clamp_camera_x(x: float) -> float:
	var limits := camera_x_bounds()
	return clampf(x, limits.x, limits.y)


## **镜头在整条路径上的位置**（`camera_t`：0 = 略微偏左，1 = 很右边，2 = 略微左移的终点）
##
## 三段各自带缓动：`0 -> 1` 与 `1 -> 2` 各用自己的进度，因此每一段都是"平滑起步 + 平滑收尾"。
func camera_position_for(camera_t: float) -> Vector2:
	var t := clampf(camera_t, 0.0, 2.0)
	if t <= 1.0:
		return intro_position().lerp(lineup_position(), _ease(t))
	return lineup_position().lerp(select_position(), _ease(t - 1.0))


func _apply_timeline(state: Dictionary) -> void:
	if _camera != null:
		_camera.position = _camera_position(state)
	_set_lineup_alpha(float(state["lineup_alpha"]))
	_set_text_alpha(float(state["text_alpha"]))
	if _panel != null:
		_panel.set_slide(float(state["slide"]))


## **只更新镜头**（选卡阶段用）。
##
## ⚠ 第 44 轮为什么需要它：选卡阶段的面板滑动由 `_step_panel_slide()` 单独驱动
##   （方向存在 `_panel_slide_step` 里），而 `timeline_at(total_cs())["slide"]` 恒为 0 ——
##   调 `_apply_timeline()` 会**每一帧把面板动画重置回"就位"**，退场动画因此一步都走不动。
func _apply_camera(state: Dictionary) -> void:
	if _camera != null:
		_camera.position = _camera_position(state)


## **这一步镜头该在哪**（= 时间轴给的机位，再叠上"预览战场"那一次平移）。
##
## 业主第 42 轮："点一次（预览战场），镜头平移到和正式开始游戏时一样的位置（完整展示战场）……
## 再点一次，镜头回到之前的位置。"因此它是"选卡机位 <-> 正式机位"之间的一段过渡，
## 进度存在 `_lawn_pan` 里、由 `_step_lawn_pan()` 每厘秒推进一点。
func _camera_position(state: Dictionary) -> Vector2:
	var base := camera_position_for(float(state["camera_t"]))
	if _phase == PHASE_SELECT and _lawn_pan > 0.0:
		return base.lerp(gameplay_position(), _ease(_lawn_pan))
	return base


func _set_text_alpha(value: float) -> void:
	if _text_layer != null:
		_text_layer.modulate.a = clampf(value, 0.0, 1.0)


func _set_lineup_alpha(value: float) -> void:
	var alpha := clampf(value, 0.0, 1.0)
	# 第 45 轮：过渡的淡出从"实际值"出发，因此这里顺手记一份当前值。
	_lineup_alpha_now = alpha
	for item in _lineup:
		var visual = item["node"]
		if is_instance_valid(visual):
			visual.modulate.a = alpha


# ---------------------------------------------------------------------------
# 每个物理步：推进时间轴
# ---------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not _started:
		set_physics_process(false)
		return
	if _paused:
		return
	# ── **"开始游戏"之后的过渡**（第 45 轮）：镜头回正式机位 + 名单僵尸淡出 ──
	# ⚠ 必须排在下面"时间轴"那一段**之前**：那一段会把 `_phase` 按时间轴重算成
	#   PHASE_SELECT（时间轴只有 0~4 这几个阶段），从而把过渡一步抹掉。
	if _phase == PHASE_STARTING:
		_step_start_transition()
		return
	# ── 演出已经结束（选卡阶段）──────────────────────────────────
	# 时间轴不再推进；这一步用来推进两件"每厘秒走一点"的事：
	#   ① **选卡界面的滑出 / 滑回**（第 44 轮，业主："用滑入滑出的动画来对抗生硬切换"）；
	#   ② "预览战场"那一次镜头平移（业主第 42 轮："镜头平移到和正式开始游戏时一样的位置"）。
	if _phase == PHASE_SELECT:
		var moved: bool = _step_panel_slide()
		# ⚠ 第 45 轮：刚才那一步可能已经把面板滑到终点并进入了 `PHASE_STARTING`
		#   （"开始游戏"的 1.5 秒过渡）。那一刻的镜头起点已经由
		#   `_begin_start_transition()` 记下，**这一帧不能再被 `_apply_camera()` 覆盖**
		#   （覆盖会把它拽回时间轴算出来的选卡机位，过渡的第一帧就会跳一下）。
		if _phase == PHASE_STARTING:
			return
		if _step_lawn_pan():
			moved = true
		if moved:
			# ⚠ 只更新镜头：面板的滑动进度**不能**被时间轴覆盖（见 `_apply_camera()`）
			_apply_camera(timeline_at(total_cs()))
		return
	if _phase == PHASE_DONE:
		set_physics_process(false)
		return
	_elapsed_cs += 1
	var state := timeline_at(_elapsed_cs)
	_phase = int(state["phase"])
	_apply_timeline(state)
	if _phase == PHASE_SELECT:
		_finish_intro()


## **跳过**（无头 / 玩家点击屏幕）——**按阶段分流**（第 45 轮硬化）。
##
## ── 各阶段跳到哪里 ────────────────────────────────────────────
##   * `PHASE_INTRO` / `PHASE_LINEUP`：跳过整段开场演出 -> 直接进选卡阶段（原语义）；
##   * `PHASE_STARTING`：玩家在"开始游戏"的 1.5 秒过渡里点了一下 = **立刻结束过渡并开打**
##     （业主第 45 轮："留一点时间（**可跳过**）"）。镜头与名单透明度都被钉到终点，
##     然后走和过渡正常跑完**同一条**收尾（`_finish_start_transition()`）；
##   * `PHASE_SELECT` / `PHASE_DONE` / `PHASE_NONE`：**什么都不做**。
##
## ── ⚠ 为什么 PHASE_SELECT 必须"什么都不做"（第 45 轮的硬化要求）────
##   旧写法是"一律 `_finish_intro()`"，而 `_finish_intro()` 会 `_elapsed_cs = total_cs()` +
##   `_apply_timeline(timeline_at(total_cs()))` —— 后者会把**面板的滑动进度重置回 0**
##   （时间轴里选卡阶段的 slide 恒为 0），退场 / 重新进场的动画会当场被拽回原位；
##   并且在"不需要玩家挑卡"的关卡上还会触发 `_auto_start()` **自动开打**。
##   选卡阶段的 skip 本来就是"误调"（`Battle._input()` 只在 `not is_selecting()` 时才转发
##   跳过），因此这里明确挡掉，而不是让它产生副作用。
func skip() -> void:
	match _phase:
		PHASE_STARTING:
			_finish_start_transition()
		PHASE_INTRO, PHASE_LINEUP:
			_finish_intro()
		_:
			# PHASE_SELECT / PHASE_DONE / PHASE_NONE：见上面的说明，故意什么都不做。
			pass


func _finish_intro() -> void:
	if _phase == PHASE_DONE:
		return
	_elapsed_cs = total_cs()
	_phase = PHASE_SELECT
	_apply_timeline(timeline_at(total_cs()))
	# 面板就位、可交互
	if _panel != null:
		_panel.set_slide(0.0)
	if _button_layer != null:
		_button_layer.queue_redraw()
	# **不需要玩家挑卡**（业主第 42 轮的规则：两组都 ≤ 卡槽数）-> 直接开打
	if not needs_selection():
		_auto_start()


## **这一关需要玩家自己挑卡吗**（业主第 42 轮的规则）。
##
## 业主：*"当且仅当常规植物的数量和奇兵植物的数量都小于等于对应的卡槽数的情况下，
## 才会跳过选卡、直接进入游戏。"* 判据的**唯一实现**在
## `ui/seed_select_panel.gd::needs_selection()`（静态函数），这里只转问一次。
##
## ⚠ 第 43 轮续才发现：这条规则第 42 轮**写好了却没接上**（`needs_selection()` 与
##   `Battle.skip_lineup_and_start()` 都是**无人调用**的死代码），于是"两组都装得下"
##   的关卡照样会弹选卡界面。第 1 关有 11 株常规植物（> 5 槽），所以一直没暴露。
##
## ⚠ 第 44 轮：名单改从 `LevelData.available_plant_list()` 取（**留空 = 全部在册植物**），
##   因此"这一关要挑卡吗"的答案也会跟着变（第 1 关现在有 25 株常规植物）。
func needs_selection() -> bool:
	if _level == null:
		return false
	return SeedSelectPanel.needs_selection(available_plants(), _slots)


## **本关可用的植物**（第 44 轮：**唯一**来源是 `LevelData.available_plant_list()`）。
##
## 它由"在册内容 ∧ 玩家已解锁 ∧ 不是融合植物"算出来，并被本关的 `banned_plants` 影响
## **只到"能不能带"那一层**（被禁用的仍然看得见、只是置灰）。
## 把玩家档案传进去是这一条链的唯一入口：解锁状态住在档案里（见 PlayerProfile）。
func available_plants() -> Array:
	if _level == null or not _level.has_method("available_plant_list"):
		return _level.available_plants if _level != null else []
	return _level.available_plant_list(_profile())


## **本关禁用的植物，解析成资源**。
##
## ⚠ 第 44 轮：`.tres` 里现在写的是**植物 id**（业主："让 tres 文件不要承担一次次地导入
##   ext_resource 这种重复性工作"），而选卡界面按**资源身份**判断"这张卡被禁用了吗"。
##   因此在这里解析一次：界面拿到的永远是资源，`.tres` 里永远是 id ——
##   两种写法各自出现在它该出现的地方。
func banned_plants() -> Array:
	if _level == null:
		return []
	return ContentRegistry.resolve_plants(_level.banned_plants, "banned_plants")


## **不需要挑卡时的自动开打**：名单 = 全部可携带的植物（业主："直接继续"）。
##
## 名单只经过 `SeedSelectPanel.auto_lineup()` 这一份实现 —— 与"玩家自己选满"那条路
## 共用同一条收尾（`_start_with()`），因此两条路不可能分叉。
##
## ⚠ 这条路上**没有"玩家档案里记下这一次选卡"**那一步：那是业主那条规则的自然含义
## （他没选，没什么可记的）。
func _auto_start() -> void:
	if _battle == null:
		return
	var auto := SeedSelectPanel.auto_lineup(available_plants(), banned_plants())
	_start_with(auto[SeedSelectPanel.TAB_PLANTS], auto[SeedSelectPanel.TAB_SPECIAL],
		true)


## **"预览战场"的镜头平移**：每厘秒走 `LAWN_PAN_STEP`，返回这一步镜头有没有动。
##
## 目标由面板的状态决定：**正在收起或已经收起** = 看战场（正式机位）、否则 = 选卡机位。
## ⚠ 第 44 轮起"正在收起"也算（`_panel_slide_step > 0`）：否则镜头要等面板动画播完才动，
##   两件事会一前一后地发生，而业主的规格是"点一次（预览战场），镜头平移过去"。
##   ⚠ 反过来"正在**滑回来**"（`_panel_slide_step < 0`）时必须**立刻**算作"没收起"，
##     因此判据是"方向 > 0，或者（没在动 且 已经收起来）"——
##     不能只写 `is_collapsed()`（它在滑回来的第一步还是 true，见 `set_slide()` 的说明）。
func _step_lawn_pan() -> bool:
	if _camera == null or _panel == null:
		return false
	# ⚠ 第 45 轮：**"开始游戏"的退场 / 过渡期间冻结这次平移** ——
	#   业主要求的"把镜头移回战场上的正确位置"改由 `_step_start_transition()` 用 1.5 秒
	#   缓动完成（可跳过）。若不冻结，镜头会在面板滑走的 45 厘秒里先自己跑到正式机位，
	#   过渡一开始它就已经在终点，那 1.5 秒便成了空演。
	if not _pending_start.is_empty() or _phase == PHASE_STARTING:
		return false
	var going_out: bool = _panel_slide_step > 0.0 \
		or (_panel_slide_step == 0.0 and _panel.is_collapsed())
	var target := 1.0 if going_out else 0.0
	if is_equal_approx(_lawn_pan, target):
		return false
	if _lawn_pan < target:
		_lawn_pan = minf(target, _lawn_pan + LAWN_PAN_STEP)
	else:
		_lawn_pan = maxf(target, _lawn_pan - LAWN_PAN_STEP)
	return true


## **推进选卡界面的滑出 / 滑回动画**（第 44 轮）。返回这一步面板有没有动。
##
## ── 业主的规格 ──────────────────────────────────────────────
##   *"预览战场时，选择植物界面会突然消失，停止预览后会突然回来。请用滑入滑出的动画来
##   对抗生硬切换的突兀感。具体来说，预期为：预览战场时或开始游戏时，选择植物界面会按照
##   和入场完全镜像的顺序和相同的速度退场；停止预览时，一切以和入场一样的顺序和速度回来。"*
##
## ── 因此 ────────────────────────────────────────────────────
##   * **速度**：`1 / PANEL_SLIDE_CS` 每厘秒。⚠ 第 45 轮起 `PANEL_SLIDE_CS` 是入场最后
##     一段 `PAN_LEFT_CS` 的**一半**（45 厘秒 = 2 倍速，业主："把它速度变为现在的 2 倍"）；
##     退场与重新进场仍然共用这同一个常量，因此二者速度必然相同；
##   * **顺序**：退场就是把 `_panel.set_slide()` 往回推 —— 入场的窗口是
##     左 [0, 0.44] / 中 [0.28, 0.72] / 右 [0.56, 1.0]，因此进度从 1 走回 0 时
##     **右段先滑出去、左段最后**，正好是镜像（见 `SeedSelectPanel.layout()` 的说明：
##     我第一版加了 `reversed` 开关，结果把镜像变成了同序，已被自测 + 截图删掉）；
##   * **落定**：滑到 1 才 `set_collapsed(true)`（那时才真的 `visible = false`）、
##     滑到 0 才 `set_collapsed(false)`；"开始游戏"那条路在**滑到 1 之后**进入
##     `PHASE_STARTING` 的过渡（第 45 轮；过渡跑完才开打，见 `_begin_start_transition()`）。
func _step_panel_slide() -> bool:
	if _panel == null or is_equal_approx(_panel_slide_step, 0.0):
		return false
	var step := 1.0 / float(maxi(1, PANEL_SLIDE_CS))
	var next := clampf(_panel.slide() + _panel_slide_step * step, 0.0, 1.0)
	_panel.set_slide(next)
	if next >= 1.0 and _panel_slide_step > 0.0:
		_panel_slide_step = 0.0
		_panel.set_collapsed(true)
		if not _pending_start.is_empty():
			# ⚠ 第 45 轮：这里**不再**直接 `_start_with()` -> `_start_now()`。
			#   面板滑走之后还要演 1.5 秒的过渡（镜头回正式机位 + 名单僵尸淡出），
			#   过渡跑完才真正开打 —— 否则业主看到的正是"确认之后画面猛地一跳"。
			_begin_start_transition(_pending_start)
	elif next <= 0.0 and _panel_slide_step < 0.0:
		_panel_slide_step = 0.0
		_panel.set_collapsed(false)
	if _button_layer != null and is_instance_valid(_button_layer):
		_button_layer.queue_redraw()
	return true


# ---------------------------------------------------------------------------
# 「开始游戏」确认之后的过渡（第 45 轮新增）
# ---------------------------------------------------------------------------
#
# 业主第 45 轮原话：
#   *"在选卡界面中，玩家确定开始游戏时，留一点时间（可跳过）来演出动画以减轻这里的
#   突兀感。大约留个一两秒钟左右的时间，把镜头移回战场上的正确位置，同时预览僵尸淡出
#   消失，然后才播放 ready set plant。"*
#
# 旧流程（第 44 轮）：面板滑出完成 -> `_start_with()` 递归 -> `_start_now()`，那里
# **瞬间**把镜头设到 `gameplay_position()`，并立刻 `battle.begin_after_lineup()` 收掉
# 开场名单僵尸、开 READY/SET/PLANT! —— 三件事在同一帧发生，业主报的就是这一下的突兀。
#
# 新流程：面板滑出完成 -> `_begin_start_transition()` -> 每厘秒推进 `_step_start_transition()`
# -> 跑完（或玩家点击跳过）-> `_finish_start_transition()` -> `_start_now()`。
# 于是 READY/SET/PLANT! 只会在过渡**之后**出现。
#
# ⚠ 两处"从实际值出发"是这条流程的关键，不能偷懒写成设计机位 / 1.0：
#   ① 镜头起点 = 过渡开始那一刻的 `_camera.position`（玩家可能先点过"预览战场"）；
#   ② 名单透明度起点 = `_lineup_alpha_now`（正常是 1.0，但淡入淡出的中间态也不该跳变）。
#   为了配合①，`_step_lawn_pan()` 在"开始游戏"的退场期间会**冻结**：那次平移留给本段过渡，
#   否则镜头会在面板滑走的 45 厘秒里先自己跑到终点，这 1.5 秒就成了空演。

## 进入"开始游戏"的过渡（由 `_step_panel_slide()` 在面板滑到终点时调用）。
##
## `pending` 形状与 `_pending_start` 相同（`plants` / `special_plants` / `skipped`）。
func _begin_start_transition(pending: Dictionary) -> void:
	if _phase == PHASE_DONE or _phase == PHASE_STARTING:
		return
	_pending_start = pending
	_phase = PHASE_STARTING
	_start_transition_cs = 0
	_start_camera_from = _camera.position if _camera != null else gameplay_position()
	_start_lineup_alpha = _lineup_alpha_now
	# 面板那层的"预览战场"按钮只在 `PHASE_SELECT` 画：立刻重画一次让它消失
	# （同一帧里 `_step_panel_slide()` 已经请求过一次，这里再保险一次）
	if _button_layer != null and is_instance_valid(_button_layer):
		_button_layer.queue_redraw()


## **过渡的每厘秒一步**：镜头缓动 + 名单僵尸淡出。
##
## ⚠ 全程"厘秒整数"推进（与时间轴 / `_step_panel_slide()` / `_step_lawn_pan()` 同一套风格），
##   不用 Tween / await —— 这样"时长"永远可以直接用常量断言。
func _step_start_transition() -> void:
	if _pending_start.is_empty():
		# 不该发生（进入本阶段前一定 pending 非空）；兜底把阶段拨回去，别卡死在场上
		_phase = PHASE_SELECT
		return
	_start_transition_cs += 1
	var t := clampf(float(_start_transition_cs) / float(maxi(1, START_TRANSITION_CS)),
		0.0, 1.0)
	var eased := _ease(t)
	if _camera != null:
		_camera.position = _start_camera_from.lerp(gameplay_position(), eased)
	_set_lineup_alpha(lerpf(_start_lineup_alpha, 0.0, eased))
	if _start_transition_cs >= START_TRANSITION_CS:
		_finish_start_transition()


## 过渡结束（正常跑完 / 玩家点击跳过）：把镜头与名单透明度**钉到终点**，然后才开打。
##
## ⚠ 正常跑完与"跳过"走**同一条**收尾 —— 因此两条路的最终状态逐像素相同。
func _finish_start_transition() -> void:
	if _phase != PHASE_STARTING:
		return
	_start_transition_cs = START_TRANSITION_CS
	# 终点必须精确：`lerp(从, 到, _ease(1.0))` 在浮点下不一定恰好等于目标值
	if _camera != null:
		_camera.position = gameplay_position()
	_set_lineup_alpha(0.0)
	var pending: Dictionary = _pending_start
	_pending_start = {}
	_start_now(pending["plants"], pending["special_plants"], bool(pending["skipped"]))


# ---------------------------------------------------------------------------
# 选卡界面
# ---------------------------------------------------------------------------

func _build_panel() -> void:
	if _screen_ui == null or _level == null:
		return
	# **不需要玩家挑卡就根本不建它**（业主："跳过选卡、直接进入游戏"）——
	# 建了再藏是两件事，而"屏幕上不出现选卡界面"才是最直白的表达。
	# ⚠ 判据只有一个（`needs_selection()`），因此"建不建"、"跳过时带哪些"、
	#   以及界面内部"要不要至少一株"永远一致。
	if not needs_selection():
		return
	# ⚠ 顺序：`setup()` 必须在 `add_child()` 之前（它会按类型分组、算"要不要玩家挑"）
	_panel = SeedSelectPanel.new()
	_panel.name = "SeedSelectPanel"
	_panel.setup(_screen_ui, available_plants(), _slots, banned_plants(),
		_lineup_data(), _starting_resources())
	_panel.action_requested.connect(_on_panel_action)
	_panel.set_slide(1.0)
	# ⚠ 最后接 `lineup_confirmed`：它的回调会把本类拆掉，接早了会在建完之后立刻触发
	_screen_ui.add_child(_panel)
	_panel.lineup_confirmed.connect(_on_lineup_confirmed)


## 选卡界面左上角要显示的资源数（第 43 轮续）：常规页 = **阳光**、奇兵页 = **叶绿素**。
##
## ⚠ 两个页签的记号与 `PlantTypes.ORDINARY` / `PlantTypes.SPECIAL` 是同一套值
##   （`SeedSelectPanel.TAB_*` 的注释里写了这一条），因此这里直接用页签记号去问战斗层。
func _starting_resources() -> Dictionary:
	var result := {}
	if _battle == null or not _battle.has_method("seed_resource_count"):
		return result
	for group in [SeedSelectPanel.TAB_PLANTS, SeedSelectPanel.TAB_SPECIAL]:
		result[group] = int(_battle.seed_resource_count(group))
	return result


## 给选卡界面右段用的名单（`[{"zombie":..,"count":N}]`，与开场舞台同一份）
func _lineup_data() -> Array:
	if _level == null:
		return []
	return _level.resolved_zombie_roster()


## 这一局开局的选卡：按"上一次的选卡"或"留空"决定（业主第 42 轮的规则）。
##
## ── 规则（唯一实现；`ui/seed_select_panel.gd` 不认识存档）────────
##   1. 设置里关掉了"自动重复上一次的选卡" -> **留空**（业主："那么系统每次都留空"）；
##   2. 否则读玩家档案里的上次选卡（**只取 id**），由面板过滤"这一关有没有 / 禁没禁用"；
##   3. 面板的"重选上次"按钮走的是同一个入口，因此两条路的结果必然一致。
func _initial_choice() -> Dictionary:
	var profile = _profile()
	if profile == null or not GameSettings.repeat_last_seed_selection:
		return {}
	return _last_choice_of(profile)


func _last_choice_of(profile) -> Dictionary:
	return {
		SeedSelectPanel.TAB_PLANTS: profile.last_seed_ids(
			PlayerProfile.SEED_GROUP_PLANTS),
		SeedSelectPanel.TAB_SPECIAL: profile.last_seed_ids(
			PlayerProfile.SEED_GROUP_SPECIAL),
	}


func _profile():
	if _battle != null and _battle.has_method("active_profile"):
		return _battle.active_profile()
	return null


# ---------------------------------------------------------------------------
# 玩法冻结与战斗界面的隐藏 / 恢复
# ---------------------------------------------------------------------------

## **演出期间玩法完全冻结**（`Battle` 每个物理步问一次它）。
##
## ⚠ 这是"阳光不会在演出期间偷偷涨"、"波次不会在选卡时开打"的唯一闸门 ——
##   挂在**唯一**的推进入口（`Battle._tick_cs()`）上，因此不可能有哪条路径绕过去。
func is_active() -> bool:
	return _phase != PHASE_DONE


## 演出 / 选卡期间该显示哪些战斗界面（业主列的"全部暂时消失"）。
##
## ⚠ **暂停按钮不动**（第 42 轮续：全程共用界面右上角那一个）：
##   本类只调 `SpeedControls.set_compact(true)` 收起"慢动作 / 加速"两个，
##   暂停那一个照旧在最上层、随时可点。
##
## ⚠ **`debug_overlay` 不在这里藏**：调试叠层是 `Battle._build_nodes()` 的**最后一个**
##   节点（在本类 `start()` 之后才建），那时 `_battle.debug_overlay` 还是 null。
##   它由 `finish_setup()` 负责。
func _hide_combat_ui() -> void:
	_saved_visible.clear()
	if _battle == null:
		return
	var managed: Array = [_battle.sun_hud, _battle.seed_pack, _battle.special_pack,
		_battle.shovel_button, _battle.plant_food_hud]
	for node in managed:
		if node == null or not is_instance_valid(node) or not (node is CanvasItem):
			continue
		_saved_visible.append({"node": node, "visible": (node as CanvasItem).visible})
		(node as CanvasItem).visible = false
	if _battle.speed_controls != null \
			and _battle.speed_controls.has_method("set_compact"):
		_battle.speed_controls.set_compact(true)
	# 手里拿着的东西先放下：演出期间点草坪不该种下任何东西
	if _battle.hand != null:
		_battle.hand.clear()


## **`Battle._build_nodes()` 全部结束之后**再由 Battle 调一次（见文件头的"建立顺序"）。
##
## 到这一刻，`Battle` 上的引用才是齐的 —— 主要是**调试叠层**（它是最后建的那个节点）。
func finish_setup() -> void:
	if not _started or _battle == null:
		return
	var nodes: Array = []
	var overlay = _battle.debug_overlay
	if overlay != null and is_instance_valid(overlay):
		nodes.append(overlay)
		# ⚠ 叠层自己的 `visible` **不够**：那片读数是一个挂在**屏幕 UI 层**上的 `Label`
		#   （不是叠层的子节点），因此必须连它一起收起来 —— 否则"藏了叠层、字还在"。
		if overlay.has_method("readout_label"):
			var readout = overlay.readout_label()
			if readout != null and is_instance_valid(readout):
				nodes.append(readout)
	for node in nodes:
		if not _has_visible_property(node):
			continue
		_saved_visible.append({"node": node, "visible": node.visible})
		node.visible = false


## 这个节点有 `visible` 属性吗（`CanvasItem` 与 `CanvasLayer` 都有，但它们没有共同基类）
func _has_visible_property(node) -> bool:
	for prop in node.get_property_list():
		if String(prop["name"]) == "visible":
			return true
	return false


## 演出结束 -> 把藏起来的界面原样恢复
func _restore_combat_ui() -> void:
	for entry in _saved_visible:
		var node = entry["node"]
		if is_instance_valid(node) and _has_visible_property(node):
			node.visible = bool(entry["visible"])
	_saved_visible.clear()
	if _battle != null and _battle.speed_controls != null \
			and _battle.speed_controls.has_method("set_compact"):
		_battle.speed_controls.set_compact(false)


# ---------------------------------------------------------------------------
# 绘制：底部台词 / 图鉴占位提示
# ---------------------------------------------------------------------------

func _font_size(base: int) -> int:
	return base if _screen_ui == null else _screen_ui.font_size(base)


func _draw_intro_text() -> void:
	if _text_layer == null or _level == null:
		return
	# 业主第 43 轮续：*"下面的台词字体应当改为选用 burbank 风格（bold 字重）"*
	var font := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var visible := get_viewport().get_visible_rect()
	var text := _intro_text()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var font_size := _font_size(INTRO_TEXT_FONT)
	var rect := Rect2(
		Vector2(visible.position.x + 8.0 * k,
			visible.end.y - (INTRO_TEXT_BOTTOM + float(font_size)) * k),
		Vector2(visible.size.x - 16.0 * k, float(font_size) * 2.0 * k))
	# 业主："白色字体，黑色描边，字体样式：STYLE_BURBANK_BIG（bold 字重）"
	TextDraw.draw_centered_in(_text_layer, font, text, rect, font_size,
		Color(1, 1, 1, 1), maxi(1, int(round(2.0 * k))), Color(0, 0, 0, 1))
	# 台词上方一小行地图名（"草坪"）—— 由地图类型决定
	var map_font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if map_font == null:
		return
	var name_rect := Rect2(
		Vector2(visible.position.x + 8.0 * k, rect.position.y - 11.0 * k),
		Vector2(visible.size.x - 16.0 * k, 10.0 * k))
	TextDraw.draw_centered_in(_text_layer, map_font, tr(MapTypes.name_key(_level.map_type)),
		name_rect, _font_size(MAP_NAME_FONT), Color(0.92, 0.94, 0.90, 1),
		maxi(1, int(round(k))), Color(0, 0, 0, 1))


## 底部那句台词（**文字是什么由地图类型决定**；`%s` = 玩家的名字）。
##
## ⚠ 键写错时 `tr()` 会**原样返回键名**（11.5 的老陷阱），因此这里判一次
##   "译文是不是等于键名"，等于就退回缺省的那一条键（草坪的台词）。
func _intro_text() -> String:
	if _level == null:
		return ""
	var key: String = _level.intro_text_key()
	var template := tr(key)
	if template == key:
		template = tr(MapTypes.FALLBACK_INTRO_KEY)
	var name_text := _player_name if _player_name != "" else tr("ui.menu.no_profile")
	return template % name_text


func _draw_hint() -> void:
	if _hint_layer == null or not _codex_hint.is_visible():
		return
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var visible := get_viewport().get_visible_rect()
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var fill := FadingMessage.COLOR_TEXT
	fill.a *= _codex_hint.alpha()
	var outline := FadingMessage.COLOR_OUTLINE
	outline.a *= _codex_hint.alpha()
	var rect := Rect2(Vector2(visible.position.x + 10.0 * k,
		visible.position.y + visible.size.y * 0.5),
		Vector2(visible.size.x - 20.0 * k, 12.0 * k))
	TextDraw.draw_centered_in(_hint_layer, font, _codex_hint.text, rect, _font_size(7),
		fill, maxi(1, int(round(2.0 * k))), outline)


# ---------------------------------------------------------------------------
# 选卡界面发来的消息
# ---------------------------------------------------------------------------

## 选卡界面发来的消息。
##
## ⚠ **没有"预览战场"**（第 43 轮续）：那个按钮已经搬到**暂停按钮左边**（屏幕级，
##   见 `handle_screen_click()` / `_draw_preview_button()`），因为它必须在**面板收起来
##   之后**依然可点 —— 面板自己画的按钮会跟着面板一起消失（业主报的
##   *"预览战场按钮被丢掉了"* 有一半就是这个原因）。
func _on_panel_action(action: StringName) -> void:
	match action:
		SeedSelectPanel.ACTION_CODEX:
			_request_codex()
		&"last_choice":
			_apply_last_choice()
		_:
			pass


## **一键重选上次的选择**（业主的规格）。名单来自玩家档案，过滤由选卡界面做。
func _apply_last_choice() -> void:
	if _panel == null:
		return
	var profile = _profile()
	_panel.apply_last_choice({} if profile == null else _last_choice_of(profile))


## **预览战场**：点一次收起整个选卡界面（镜头平移到"正式开始游戏时的机位"，
## 完整展示战场）；再点一次复原（业主第 42 轮的原话，见设计文档 11.13.5）。
##
## ⚠ 第 44 轮起它**只是"开始一段动画"**：方向交给 `_panel_slide_step`，
##   面板每厘秒滑一格、滑完才真的 `visible = false`（业主："用滑入滑出的动画来对抗
##   生硬切换的突兀感"）。
func _toggle_lawn_view() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	if not _pending_start.is_empty():
		# 已经在"开始游戏"的退场动画里了：这一下的意义是"我改主意了"——不处理。
		return
	# ⚠ 判据看的是**方向**而不只是"收起来了没有"：动画进行中再点一次就是"掉头"
	#   （业主的规格只说了"点一次收起、再点一次回来"，而"动画中途再点"落到哪一边
	#   必须有个确定的答案 —— 这里取"掉头"，与所有切换按钮的直觉一致）。
	var going_out: bool
	if _panel_slide_step > 0.0:
		going_out = false
	elif _panel_slide_step < 0.0:
		going_out = true
	else:
		going_out = not _panel.is_collapsed()
	_panel_slide_step = 1.0 if going_out else -1.0
	if _button_layer != null:
		_button_layer.queue_redraw()


# ---------------------------------------------------------------------------
# 右上角"预览战场"按钮（第 43 轮续）
# ---------------------------------------------------------------------------
#
# 业主：*"预览战场按钮被丢掉了。请在暂停按钮左侧加上预览战场按钮。"*
#
# 它为什么住在**本类**而不是选卡界面里：它必须在**面板收起来之后**还在屏幕上
# （否则玩家收起面板就回不去了，见 11.13.5）。位置由 `SpeedControls.pause_rect()`
# 给（"暂停按钮在哪"只有那个类知道），因此两个按钮永远并排。

## 这个按钮现在该不该**画在屏幕上**（只在"等玩家选卡"这一段）。
##
## ⚠ **第 44 轮改了语义**：以前它还会在暂停时消失（`and not _paused`），而业主这一轮
##   说 *"暂停游戏时……不应消失，只是设置菜单之外的画面变暗，且无法被点击"* ——
##   那个按钮也是"设置菜单之外的画面"的一部分，因此它照旧画着（被暂停界面的全屏遮罩
##   压暗），只是**点不动**（见 `preview_button_clickable()`）。
func preview_button_visible() -> bool:
	return _phase == PHASE_SELECT


## 这个按钮现在**能不能被点**（暂停中、或已经在"开始游戏"的退场动画里 = 不能）
func preview_button_clickable() -> bool:
	return preview_button_visible() and not _paused and _pending_start.is_empty()


## "预览战场"按钮的矩形（**屏幕/虚拟画布坐标**，紧贴暂停按钮左边）
func preview_button_rect() -> Rect2:
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var size := PREVIEW_BUTTON_SIZE * k
	var pause := Rect2()
	if _battle != null and _battle.speed_controls != null \
			and _battle.speed_controls.has_method("pause_rect"):
		pause = _battle.speed_controls.pause_rect()
	if pause.size.x <= 0.0:
		# 拿不到暂停按钮（自测里单独实例化）时退回"右上角往里一点"
		var visible := get_viewport().get_visible_rect()
		pause = Rect2(Vector2(visible.end.x - (8.0 + 18.0) * k, 8.0 * k),
			Vector2(18.0, 18.0) * k)
	return Rect2(Vector2(pause.position.x - PREVIEW_BUTTON_GAP * k - size.x,
		pause.position.y), size)


## **屏幕级的点击**（由 `Battle` 在演出期间的鼠标那一支转发进来）：
## 返回是否吃掉了这次点击。
func handle_screen_click(position: Vector2) -> bool:
	if not preview_button_clickable():
		return false
	if not preview_button_rect().has_point(position):
		return false
	_toggle_lawn_view()
	return true


func _draw_preview_button() -> void:
	if not preview_button_visible() or _button_layer == null:
		return
	var k := ScreenUiLayer.scale_of(_screen_ui)
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var rect := preview_button_rect()
	var collapsed: bool = _panel != null and _panel.is_collapsed()
	# 与右上角那三个按钮同一套画法（深色小方块 + 深色描边 + 白字），
	# 因此"它和暂停是一排的"这件事一眼看得出来。
	#
	# ⚠ 所有绘制都画在 `_button_layer` 上（本类自己是 `Node2D`，
	#   在本类的 `draw` 里画东西会画到世界坐标去）。
	_button_layer.draw_rect(rect, Color(0.04, 0.07, 0.04, 0.95), true)
	var inner := rect.grow(-1.0 * k)
	if inner.size.x > 0.0 and inner.size.y > 0.0:
		# 收起来时用"高亮"表示"现在是它在生效"（再点一次就复原）
		_button_layer.draw_rect(inner,
			Color(0.20, 0.22, 0.26, 0.85) if not collapsed else Color(0.95, 0.78, 0.20, 0.95),
			true)
	TextDraw.draw_centered_in(_button_layer, font, tr("ui.seedselect.lawn"), rect,
		_font_size(PREVIEW_BUTTON_FONT),
		Color(1, 1, 1, 1) if not collapsed else Color(0.06, 0.08, 0.06, 1.0))


func _on_lineup_confirmed(plants: Array, special_plants: Array) -> void:
	# 1) 记下这一次的选卡（业主："这个可以存储在玩家进度里"）
	var profile = _profile()
	if profile != null and profile.has_method("set_last_seed_selection"):
		profile.set_last_seed_selection(_ids_of(plants), _ids_of(special_plants))
		if _battle != null and _battle.has_method("save_profile"):
			_battle.save_profile()
	# 2) 交给战斗层：建两列卡槽 -> 播 READY/SET/PLANT -> 正式开始
	_start_with(plants, special_plants, false)


## **两条路的共同收尾**（玩家自己选完了 / 系统自动全带）。
##
## `skipped` = 这一次**没有**给玩家看过选卡界面（系统自动全带那条路）。
##
## ── 第 44 轮：先播"滑出去"的动画，滑完才开打 ───────────────────
##   业主：*"预览战场时**或开始游戏时**，选择植物界面会按照和入场完全镜像的顺序和相同的
##   速度退场。"* 因此这里若面板还在屏幕上，就把这次开打**记在 `_pending_start` 里**、
##   让面板按镜像顺序滑下去。
##
## ── 第 45 轮：滑完之后**再演 1.5 秒过渡**才开打 ─────────────────
##   `_step_panel_slide()` 滑到终点时不再递归回本函数，而是 `_begin_start_transition()`；
##   过渡（镜头回正式机位 + 名单僵尸淡出）跑完由 `_finish_start_transition()` 调
##   `_start_now()`。因此业主看到的顺序是：面板滑走 -> 镜头回位 + 僵尸淡出 -> READY/SET/PLANT!。
##
##   期间"演出期间玩法完全冻结"仍然成立：`_phase` 是 `PHASE_SELECT` / `PHASE_STARTING`，
##   `is_active()` 为 true，直到过渡真的跑完。
##
## 顺序有意：先交还镜头与界面，再让战斗层开场 —— 而且 `_phase = PHASE_DONE` 必须在
## `begin_after_lineup()` **之前**（那一刻 `prebattle_active()` 就要变成 false）。
func _start_with(plants: Array, special_plants: Array, skipped: bool) -> void:
	if _phase == PHASE_DONE:
		return
	if _panel != null and is_instance_valid(_panel) and not _panel.is_collapsed():
		_pending_start = {"plants": plants, "special_plants": special_plants,
			"skipped": skipped}
		_panel_slide_step = 1.0
		return
	# 没有面板（这一关不需要挑卡）/ 面板已经收起来 = 没有可演的退场动画，直接开打。
	# ⚠ 正常"点了开始游戏"那条路**不会**走到这里：面板滑到终点后会先进入
	#   `PHASE_STARTING` 过渡（见 `_step_panel_slide()` / `_begin_start_transition()`）。
	_start_now(plants, special_plants, skipped)


## 真正把这一局开起来（面板已经滑走 + 过渡已经跑完 / 本来就没有面板）。
##
## ⚠ 第 45 轮起它的调用时机变了：不再由面板滑完**当场**调用，而是
##   `_finish_start_transition()`（过渡正常跑完 / 被跳过）的最后一步。
##   因此这一刻镜头一般**已经在** `gameplay_position()`；这里仍显式设一次，
##   是为了让"没有过渡的那条路"（自动全带）保持第 44 轮的逐像素行为。
func _start_now(plants: Array, special_plants: Array, skipped: bool) -> void:
	if _phase == PHASE_DONE:
		return
	_phase = PHASE_DONE
	set_physics_process(false)
	if _camera != null:
		_camera.position = gameplay_position()
	_restore_combat_ui()
	_teardown_ui()
	if _battle == null:
		return
	# 两条路在战斗层各自有一个贴切的入口（内部都汇到 `begin_after_lineup()`）
	if skipped and _battle.has_method("skip_lineup_and_start"):
		_battle.skip_lineup_and_start(plants, special_plants)
	elif _battle.has_method("begin_after_lineup"):
		_battle.begin_after_lineup(plants, special_plants)


## 一组植物 -> 一组 id（存进玩家档案的形状）
func _ids_of(plants: Array) -> Array:
	var result: Array = []
	for plant in plants:
		if plant == null:
			continue
		var text := String(plant.id)
		if text != "" and not result.has(text):
			result.append(text)
	return result


## 图鉴还没做：**如实告诉玩家**（业主："一切跳转到图鉴的按钮都可以被点击，
## 但点击后直接诚实地提示玩家图鉴功能还没做"）。
func _request_codex() -> void:
	_codex_hint.show(tr("ui.codex.not_ready"))
	if _hint_layer != null:
		_hint_layer.queue_redraw()
	set_process(true)


func _process(delta: float) -> void:
	if _codex_hint.is_visible():
		_codex_hint.age(delta * 100.0)
		if _hint_layer != null:
			_hint_layer.queue_redraw()
	else:
		set_process(false)


# ---------------------------------------------------------------------------
# 收尾
# ---------------------------------------------------------------------------

## 演出结束：把本类建的那些界面节点收掉（战斗界面由 `_restore_combat_ui()` 恢复）。
##
## ⚠ 开场那批僵尸**不在这里收**：它们是战斗层的实体，由
##   `Battle.begin_after_lineup()` -> `Battle.dismiss_lineup_zombies()` 瞬间收掉
##   （业主："等到正式开始游戏、迷雾出现……后再被瞬间直接移除"）。
##   这里只丢掉引用。
func _teardown_ui() -> void:
	for node in [_text_layer, _hint_layer, _button_layer, _panel]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_text_layer = null
	_hint_layer = null
	_button_layer = null
	_panel = null
	_lineup.clear()


## 由战斗层在暂停 / 恢复时调用（暂停期间时间轴不推进）。
##
## ── ⚠ 第 44 轮：暂停时**什么都不藏**（业主的规格已经变了）──────────
##   第 42 轮续业主报的是"暂停设置界面里的任意组件都无法被点击"，那一轮的修法是
##   "把选卡界面与预览按钮一起藏掉"。第 44 轮他明确改了要求：
##   *"暂停游戏时，选择植物界面会直接消失。预期为不应消失，只是设置菜单之外的画面变暗，
##   且无法被点击。"*
##
##   因此现在只做两件事：
##     ① 把鼠标事件放掉（面板自己 `set_paused()` 把 `mouse_filter` 设成 IGNORE，
##        预览按钮的可点判据里也带着 `not _paused`）；
##     ② 不碰 `visible` —— "变暗"由暂停界面自己的全屏遮罩负责
##        （`ui/game_flow_ui.gd` 的 `COLOR_SCRIM`，`z_index = 100` 盖在选卡界面之上）。
##
##   ⚠ **恢复时也不许无条件把 `visible` 打开**：面板可能正处在"收起看战场"的状态
##     （`is_collapsed()`），那时它本来就该是隐藏的。
func set_paused(value: bool) -> void:
	if _paused == value:
		return
	_paused = value
	if _panel != null and is_instance_valid(_panel):
		if _panel.has_method("set_paused"):
			_panel.set_paused(value)
		else:
			# 兜底（老接口）：至少别让它吃掉点击
			_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE if value \
				else Control.MOUSE_FILTER_STOP
	if _button_layer != null and is_instance_valid(_button_layer):
		_button_layer.visible = true
		_button_layer.queue_redraw()


# ---------------------------------------------------------------------------
# 调试
# ---------------------------------------------------------------------------

## **现在是不是"等玩家选卡"**（自测与调用方用）
func is_selecting() -> bool:
	return _phase == PHASE_SELECT


## **现在是不是"开始游戏"的那 1.5 秒过渡**（第 45 轮；自测与探针用）
func is_starting() -> bool:
	return _phase == PHASE_STARTING


## **"开始游戏"过渡已经推进了多少厘秒**（第 45 轮；自测 / 探针用）
func start_transition_elapsed_cs() -> int:
	return _start_transition_cs


## **名单僵尸当前的不透明度**（第 45 轮：过渡期间应当 1 -> 0；自测用）
func lineup_alpha() -> float:
	return _lineup_alpha_now


## 选卡界面（自测用；没有则 null）
func panel():
	return _panel


## 名单里有几只（自测用）
func lineup_count() -> int:
	return _lineup.size()


## **演出已经播了多少厘秒**（自测 / 离屏探针用；1 物理步 = 1 厘秒）。
##
## 探针要"停在时间轴的某一段上截一张图"，而固定等 N 帧会受节点建立顺序影响，
## 因此读数由本函数给。
func elapsed_cs() -> int:
	return _elapsed_cs


## 名单里每一只的节点（自测用：确认它们是**真 `Zombie` 实体**、站在迷雾区里）
func lineup_nodes() -> Array:
	var result: Array = []
	for item in _lineup:
		result.append(item["node"])
	return result


## 名单每一只的中心点（自测用）
func lineup_centers() -> Array:
	var result: Array = []
	for item in _lineup:
		result.append(item["center"])
	return result


## 名单站人的横向范围（自测用：业主第 43 轮续要求"只在迷雾区里"）
func lineup_x_range() -> Vector2:
	return Vector2(_lineup_x_left(), _lineup_x_right())


## "预览战场"的镜头平移进度（0 = 选卡机位，1 = 正式机位；自测用）
func lawn_pan() -> float:
	return _lawn_pan


## 名字（调试读数用）
func phase_name() -> String:
	match _phase:
		PHASE_INTRO:
			return "intro"
		PHASE_LINEUP:
			return "lineup"
		PHASE_SELECT:
			return "select"
		PHASE_STARTING:
			return "starting"
		PHASE_DONE:
			return "done"
	return "none"


func describe() -> String:
	return ("level intro phase=%s elapsed=%d lineup=%d panel=%s lawn_pan=%.2f"
		+ " start_transition=%d/%d lineup_alpha=%.2f") % [
		phase_name(), _elapsed_cs, _lineup.size(),
		"none" if _panel == null else "built", _lawn_pan,
		_start_transition_cs, START_TRANSITION_CS, _lineup_alpha_now]


func _arg_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)
