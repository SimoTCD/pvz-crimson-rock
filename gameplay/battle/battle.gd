extends Node2D

## 战斗场景的总控。
##
## 当前阶段已实现：
##   1. 骨架：Camera2D 对准庭院中心、庭院各分区、逻辑网格、各层容器、UI 层、调试叠层；
##   2. 阳光资源系统（core/sun_energy.gd + ui/sun_hud.gd）；
##   3. 关卡数据接入（core/data/level_data.gd）：草坪尺寸与阳光参数全部来自关卡文件。
##
## 尚未实现（后续任务按顺序接入，接入位置已用 SECTION 标出）：
##   - 植物放置 / 卡槽 / 铲子 / 融合
##   - 僵尸与波次
##   - 胜负判定
##   - 存档
##
## 注意：本类不含任何具体植物/僵尸/关卡数据（那些都在 data/**/*.tres 里），
## 符合 PROJECT_RULES 的"不得把具体生物与关卡硬编码进玩法脚本"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用其他脚本。

const GameConstants = preload("res://core/game_constants.gd")
const GridManager = preload("res://gameplay/battle/grid_manager.gd")
const DebugOverlay = preload("res://ui/debug_overlay.gd")
const DebugPaint = preload("res://ui/debug_paint.gd")
const UiLayer = preload("res://ui/ui_layer.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const SunEnergy = preload("res://core/sun_energy.gd")
const SunHud = preload("res://ui/sun_hud.gd")
const Planting = preload("res://gameplay/battle/planting.gd")
const ZombieManager = preload("res://gameplay/battle/zombie_manager.gd")
const ProjectileManager = preload("res://gameplay/battle/projectile_manager.gd")
const BattleUi = preload("res://gameplay/battle_ui.gd")
const DebugPlaceholderSpawner = preload("res://gameplay/debug_placeholder_spawner.gd")
const DebugZombieSpawner = preload("res://gameplay/debug_zombie_spawner.gd")
const SeedPack = preload("res://ui/seed_pack.gd")
## 第 59 轮：按键提示的键位表（奇兵植物的 Q W E R T …）
const KeyHints = preload("res://core/key_hints.gd")
## 波次推进（第 29 轮，路线图 E1~E3）：数据 -> 判定 -> 生成
const WaveDirector = preload("res://gameplay/battle/wave_director.gd")
## 开局动画 "READY... SET... PLANT!"（第 29 轮）
const ReadySetPlant = preload("res://gameplay/battle/ready_set_plant.gd")
## 旗帜波的"一大波僵尸正在接近"横幅（第 29 轮）
const WaveBanner = preload("res://ui/wave_banner.gd")
## 大字号演出横幅的**外观表**（第 48 轮：建"最后一波"横幅时要把外观代号传给它）
const BigTextBanner = preload("res://ui/big_text_banner.gd")
## 叶绿素计数 HUD（第 29 轮）：贴屏幕右侧，给右上角的倍速/暂停按钮留位
const PlantFoodHud = preload("res://ui/plant_food_hud.gd")
## **关卡内提示**（第 60 轮）：屏幕底部一条黑色 50% 底条 + 居中文字。
## 第 41 轮起散在卡槽 / 叶绿素 HUD 里的提示全部换成它（单一一处实现）。
const LevelTip = preload("res://ui/level_tip.gd")
## **关卡名称 + 难度**（第 60 轮）：屏幕上方居中，游戏正式开始后才显示
const LevelTitle = preload("res://ui/level_title.gd")
## **波次进度条**（第 60 轮）：标题下方，第一波开始后才显示
const WaveProgressBar = preload("res://ui/wave_progress_bar.gd")
## 右上角三个按钮：慢动作 / 加速 / 暂停（第 31 轮）
const SpeedControls = preload("res://ui/speed_controls.gd")
## 暂停与失败界面（第 31 轮）
const GameFlowUi = preload("res://ui/game_flow_ui.gd")
## 玩家设置（第 31 轮）：慢动作与加速的倍率来自它
const GameSettings = preload("res://core/game_settings.gd")
## 小推车（第 31 轮，路线图 E4 / 7 节）
const MowerManager = preload("res://gameplay/battle/mower_manager.gd")
## 铲子按钮（第 32 轮，路线图 B5）：右下角，与选卡互斥
const ShovelButton = preload("res://ui/shovel_button.gd")
## 常规设置面板（第 33 轮）：暂停界面里用它，字段名常量也从这里取
const SettingsPanel = preload("res://ui/settings_panel.gd")
## 玩家档案（第 33 轮）：通关时把进度标成"已通关"
const ProfileManager = preload("res://core/profile_manager.gd")
## **玩家的"手"**（第 34 轮）：卡 / 铲子 / 叶绿素互斥的**唯一**状态。
## 第 19~33 轮这三者的选中状态散在卡槽与战斗层两处，靠互相回调维持互斥；
## 第 34 轮加第三种工具时收成了一个对象（见 `gameplay/battle/hand.gd` 的文件头）。
const Hand = preload("res://gameplay/battle/hand.gd")
## **拖曳操作的状态机**（第 64 轮）：按住卡/铲子/叶绿素拖到目的地再松手。
## ⚠ 它**不改"手"**，只判断"这次是不是拖"（见该文件的文件头）。
const DragController = preload("res://gameplay/battle/drag_controller.gd")
## **手上拿着的东西的指针预览**（第 64 轮）：跟随鼠标/手指，
## 只读 `Hand`，因此"手上是什么"永远与预览一致。
const HandPreview = preload("res://ui/hand_preview.gd")
## **叶绿素**的记账处（第 34 轮）：种奇兵植物与喂植物都花它
const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## **玩法功能记号**（第 58 轮：铲子 / 割草机 / 叶绿素 / 奇兵栏 …… 的解锁判据）
const Unlocks = preload("res://core/unlocks.gd")
## **进度推进**（第 58 轮：通关时把"关卡数据定义的奖励"落到档案上）
const Progression = preload("res://core/progression.gd")
## 植物类型的唯一清单（第 34 轮）：两列卡槽各收哪几类由它决定
const PlantTypes = preload("res://core/plant_types.gd")
## **关卡开始之前的流程**（第 42 轮）：开场运镜 / 僵尸名单 / 选卡界面
const LevelIntro = preload("res://gameplay/battle/level_intro.gd")
## 选卡界面（第 42 轮）：`auto_lineup()` / 分组的键名从这里取（**同一份实现**）
const SeedSelectPanel = preload("res://ui/seed_select_panel.gd")
## **内容注册表**（第 44 轮）：关卡里的禁用名单写的是 id，这里解析成资源给界面
const ContentRegistry = preload("res://core/content_registry.gd")

## **玩家请求重玩本关**（第 32 轮新增）。
##
## ⚠ 为什么用信号而不是"自己去重新载入场景"：`get_tree().reload_current_scene()`
##   会在**调用的那一瞬间**把当前场景从树上摘下来（引擎实测，见
##   `_handle_ui_input()` 的说明），于是调用方（本类）紧接着的任何 `get_viewport()`
##   都会返回 null —— 业主实测到的**游戏闪退**就是这个。
##   现在改成"报个信"，由 `scenes/main.gd` 在**延迟调用**里换掉战斗场景：
##   换场景发生在输入处理之外，而且**不碰** SceneTree 的当前场景。
signal restart_requested

## **玩家要求离开这一局**（第 33 轮新增）：`advance = true` 表示"进入下一关"，
## `false` 表示"回主菜单"。由 `scenes/main.gd` 处理（它才知道关卡表与存档）。
signal exit_to_menu_requested(advance: bool)

## **玩家在这一局里改了设置**（第 33 轮新增）：参数是设置字段名。
## `scenes/main.gd` 接上它去落盘（档案在哪只有它知道）。
signal settings_changed(field: StringName)

## 当前关卡的数据文件。
##
## ⚠ 第 33 轮起它是**可注入的**：主菜单/选关界面按玩家选的关卡把它设好，
##   再由 `scenes/main.gd` 在 `add_child()` **之前**写进去（`_ready()` 里才读它）。
##   因此字段名与默认值都保留着 —— 无头自测直接实例化战斗场景时**不设也能跑**。
## 命名约定（2.1）：编号从 1 开始、**不补零**（level_1 / level_2 / … / level_10）。
const DEFAULT_LEVEL_PATH := "res://data/levels/level_1.tres"

## 这一局玩的是哪一关（见 `DEFAULT_LEVEL_PATH` 的说明）
var level_path: String = DEFAULT_LEVEL_PATH
## 这一局属于哪个"模式"的关卡表（`CampaignData`；用来算"有没有下一关"）。
## 为 null 时"通关界面"不会出现"下一关"按钮。
var campaign = null
## **这一局锁定的难度**（来自存档里的那条进度；留空 = 用玩家的全局难度）
##
## ⚠ 业主第 32 轮的规则是"难度在关卡开始的那一刻锁定"，而"继续冒险"要**沿用存档里
##   那一档**（哪怕玩家后来改了全局难度）—— 那个值就存在进度里，由主菜单读出来塞进这里。
var run_difficulty: StringName = &""
## 这一局对应存档里的哪条进度（通关时用它把那条标成已通关；留空 = 自测/调试跑）
var run_id: String = ""

## **玩家的名字**（第 42 轮新增）：开场那句"XX 的房子"要它（见 42 轮的地图类型）。
##
## ⚠ 由 `scenes/main.gd` 在 `add_child()` **之前**注入（档案在它手里）。
##   无头自测直接实例化本场景时留空，那时开场台词会退回"（没有档案）"那一句。
var player_name: String = ""

## **关卡开始之前的流程**（第 42 轮新增）：开场运镜 + 僵尸名单 + 选卡界面。
##
## ⚠ 它在 `_build_nodes()` 里建出来、**在所有界面都建好之后**才 `start()` ——
##   因为它要藏那些界面（见 `level_intro.gd` 的"建立顺序"）。
##   它 `is_active()` 期间 `_tick_cs()` 整个不推进（那是"演出期间玩法冻结"的唯一闸门）。
var level_intro = null
## 玩家在选卡界面确认的名单（等 `ready_set_plant` 播完才用它记账，见 `begin_after_lineup()`）
var _pending_lineup: Dictionary = {}

## **开场演出里那批"站在迷雾区"的僵尸**（第 43 轮续）。
##
## 业主的规格（原文）：*"第二段中本关会出的僵尸……应当展示在迷雾区域内（期间迷雾区域
## 暂无迷雾），并且应当在开场动画之前就已经被生成到场上，等到正式开始游戏、迷雾出现、
## 玩家看不到这些僵尸后再被瞬间直接移除。"*
##
## 因此它们**不是占位图形**，而是真的 `Zombie` 实体（由 `spawn_lineup_zombie()`
## 生成、由 `dismiss_lineup_zombies()` 在正式开始游戏的那一刻瞬间收掉）。
## 演出期间玩法是冻结的（`_tick_cs()` 第一行），所以它们站在那里一动不动。
var _lineup_zombies: Array = []

## **迷雾区现在显不显示**（第 43 轮续）。
##
## 演出与选卡期间业主明确要求"迷雾区域暂无迷雾"（否则那批僵尸看不见），
## 正式开始游戏时迷雾出现 —— 那一刻也正是把它们瞬间收掉的时刻。
var fog_shown: bool = true

## 本关的网格尺寸（**尺寸**，不是地格坐标）。由关卡数据解析而来，见 _setup_level()。
var lawn_rows: int = GameConstants.LAWN_ROWS_DEFAULT
var lawn_cols: int = GameConstants.LAWN_COLS_DEFAULT

## 当前关卡数据（LevelData 资源）
var level: Resource = null

var camera: Camera2D = null
var grid_manager = null
var fog_layer: Node2D = null
var plant_layer: Node2D = null
var projectile_layer: Node2D = null
var zombie_layer: Node2D = null
var sun_layer: Node2D = null
var ui_layer = null
var screen_ui_layer = null
var debug_overlay = null
var debug_paint = null
## 阳光资源系统（纯逻辑，见 core/sun_energy.gd）
var sun_energy = null
## **叶绿素的记账处**（第 34 轮，见 core/plant_food_bank.gd）。
##
## 由本场景建出来，然后**注入**给三个使用方：种植规则（要花它）、
## 波次管理器（僵尸掉落的加它）、HUD（显示它）。三者都不持有第二份数字。
var plant_food_bank = null
## 玩家的"手"（第 34 轮）：卡 / 铲子 / 叶绿素同时只有一个被选中
var hand = null
## 阳光 HUD（挂在屏幕 UI 层上）
var sun_hud = null
## 种植规则与冷却（玩法逻辑，见 gameplay/battle/planting.gd）
var planting = null
## 临时：占位样例生成器（正式版本删除）
var debug_placeholder_spawner = null
## **普通植物卡槽**（种子包）：竖排卡牌 UI，负责选卡与"点地种植"的入口。
##
## ⚠ 第 34 轮起它只是**左列**（普通植物）。字段名保留 `seed_pack` 是为了不牵动
##   一票既有引用（调试生成器、`--demo-plant`、文档），语义与第 15~33 轮一致。
var seed_pack = null
## **奇兵植物卡槽**（第 34 轮）：画面**右侧**、悬浮在迷雾区之上，底色黄绿、消耗叶绿素
var special_pack = null
## 两列卡槽（顺序 = 左、右）。遍历它就能覆盖"玩家能带的所有卡"，
## 而不必在两处各写一遍（见 `_planting_pack_for()`、`_seed_all_card_accounts()`）。
var seed_packs: Array = []
## 僵尸的生成与推进（第 16 轮，见 gameplay/battle/zombie_manager.gd）
var zombie_manager = null
## 子弹的生成与推进（第 16 轮，见 gameplay/battle/projectile_manager.gd）
var projectile_manager = null
## 临时：僵尸调试生成器（正式版本删除）
var debug_zombie_spawner = null
## **玩法显示层的总开关 + 伤害数字**（第 17 轮，见 gameplay/battle_ui.gd）
var battle_ui = null

## **波次推进**（第 29 轮，见 gameplay/battle/wave_director.gd）：
## 开局等待、下一波判定、按队列生成僵尸、最后一波清场判胜。
var wave_director = null
## 开局动画 "READY... SET... PLANT!"（第 29 轮）
var ready_set_plant = null
## **READY... SET... PLANT! 还在播吗**（第 52 轮）。
##
## 业主：*"在 ready set plant 动画被完整播放完毕或被跳过之前（也就是游戏正式开始之前），
## 阳光进度不应增加（即不应让阳光进度自然增长）。游戏应当在 ready set plant 动画被完整
## 播放完毕或被跳过之后才正式开始。"*
##
## 因此它是"玩法是否已经开始"的**第二道闸门**（第一道是 `prebattle_active()` 的
## 开场演出 + 选卡）：
##   * 期间 `_tick_cs()` **整个不推进** —— 阳光进度 / 冷却 / 植物行为 / 波次全停；
##   * 动画自己的 `_physics_process` 不受影响（它要真的播完 / 被点击跳过）；
##   * 播完或跳过后由 `_on_ready_set_plant_finished()` 清掉，同一帧起游戏才算正式开始。
##
## ⚠ 为什么不能只冻结"阳光"：这条规格的措辞是"游戏……才正式开始"，
##   而 `_tick_cs()` 正是"游戏世界往前走"的唯一入口（第 42 轮起把它收成了一处）。
##   只冻结阳光的话，植物冷却会偷偷走、植物会在还没开始时攻击 —— 那更不像"没开始"。
var _ready_animation_pending: bool = false
## 旗帜波的预警横幅（第 29 轮）
var wave_banner = null
## **最后一波**的预警横幅（第 48 轮新增；与旗帜波共用同一个控件类
## `ui/wave_banner.gd`，只是外观代号 / 文案 / 动画时长不同）
var final_wave_banner = null
## **最后一波横幅在等"大波横幅"退场吗**（第 52 轮）。
##
## 业主：*"final wave 横幅应当在 huge wave 横幅完全退场之后、最后一波的第一个僵尸进场时
## 才进场，而不应和 huge wave 横幅同时播放。"*
##
## 触发顺序天然是：最后一波（旗帜波）开始时先播"一大波僵尸"（500 厘秒）-> 出怪倒计时
## 走完、第一只僵尸落地 -> 才轮到"最后一波"横幅。但**两个计时器不同步**：
## 波次倒计时按"被倍率缩放的厘秒"走，横幅动画按真实物理帧走 —— 加速时先走完倒计时，
## 大波横幅还在屏幕上。因此 `final_wave` 信号到来时若大波横幅还在播，就只记一个标记，
## 等它发 `finished` 再真正播（见 `_on_huge_wave_banner_finished()`）。
var _final_wave_pending: bool = false
## 叶绿素计数 HUD（第 29 轮）
var plant_food_hud = null
## **关卡内提示**（第 60 轮）：屏幕底部那条黑色半透明条。
## 关卡内一切提示（为什么不能种 / 没有叶绿素 / …）都走它显示。
var level_tip = null
## **关卡名称 + 难度**（第 60 轮）：屏幕上方居中，READY SET PLANT 播完才显示
var level_title = null
## **波次进度条**（第 60 轮）：标题下方，第一波开始后才显示
var wave_progress = null
## 小推车（第 31 轮，见 gameplay/battle/mower_manager.gd）
var mower_manager = null
## 小推车层（第 29 轮建的空容器，第 31 轮起真的有内容）
var mower_layer: Node2D = null
## 右上角三个按钮（慢动作 / 加速 / 暂停，第 31 轮）
var speed_controls = null
## 暂停 / 失败界面（第 31 轮）
var game_flow_ui = null
## 铲子按钮（第 32 轮，右下角）
var shovel_button = null

## ── 拖曳操作（第 64 轮）─────────────────────────────────────
## 按下 -> 移动 -> 松手这套状态机。⚠ 它**只记"是不是在拖"与"拖的是哪一个来源"**，
## "手上拿着什么"仍然只有 `hand` 一处（见 `gameplay/battle/drag_controller.gd`）。
##
## ⚠ **这里必须写显式类型**（`DragController` / `HandPreview` 是本文件顶部的
##   `preload` 常量，直接可以当类型用）：
##   成员若写成无类型的 `var drag_controller = null`，它就是 **Variant**，
##   于是 `drag_controller.release()` 的返回值也成了 Variant，
##   `var result := drag_controller.release(...)` 这一行就会报
##   *"Cannot infer the type of "result" variable because the value doesn't
##   have a set type."*（第 64 轮真踩过）。
var drag_controller: DragController = null
## 指针预览（跟着鼠标/手指画出手上那件东西）
##
## ⚠ 同上：必须显式标注，否则 `hand_preview.set_pointer()` 的返回值不可推断。
var hand_preview: HandPreview = null
## 上一次已知的指针位置（虚拟画布坐标）。鼠标不动时也要能重画预览，
## 因此它由 `_input()` 每次收到指针事件时更新，而不是每帧去问视口。
var _pointer_screen_pos: Vector2 = Vector2.ZERO
## **"玩家现在有鼠标或者手指正接触屏幕"吗**（预览显示的第二个条件）。
## 电脑上有鼠标 = 恒为 true；手机上只有 `InputEventScreenTouch` 按下期间为 true
## （业主："如果玩家是触屏设备……仅在玩家的手指和屏幕保持接触期间展示预览"）。
var _pointer_present: bool = false
## **上一帧"关卡开始之前的流程还在进行吗"**（第 64 轮）。
##
## 只用来**发现变化的那一下**（变化时要 `_refresh_key_hints()`，见 `_physics_process()`）。
## ⚠ 它**不是**那份状态的真相 —— 真相是 `prebattle_active()`，
##   本字段只是"上一帧的值"，用来做一次廉价的"变了没有"比较。
var _prebattle_hint_suppressed: bool = false

## **第 34 轮起"手里拿着什么"只有这一个出处**（见 `gameplay/battle/hand.gd`）。
##
## ⚠ 第 32 轮的 `shovel_selected` 布尔量与 `_set_shovel_selected()` 都已**删除**：
##   它们曾经是"手"的一部分状态，现在读 `hand.is_shovel()`（见 `is_shovel_selected()`）。
##   留着那份影子状态就又会回到"两处不一致"的老问题上。

## **成功入侵房屋的那一只僵尸**（第 32 轮）。
##
## 业主：*"游戏要告诉玩家是哪个僵尸成功走到了房屋跟前（这个涉及到之后的动画演出效果）"*。
## 判负时记在这里（同时会给那只僵尸打上 `house_intruder` 标记，屏幕上画红框）。
## 它同时是自测的观察点：`battle.house_intruder`（`null` = 还没有人进家）。
var house_intruder = null

## ── 时间倍率状态（第 31 轮）────────────────────────────────
## 慢动作是否**被按下**（⚠ 与"是否生效"不同：慢动作优先于加速，见 `_effective_speed()`）
var slow_motion_on: bool = false
## 加速是否**被按下**（开着慢动作时它被压住，但**不会被自动关掉**）
var fast_forward_on: bool = false
## 时间累加器：把"小数厘秒"攒起来，够 1 厘秒才推进一次（见 `_consume_scaled_cs()`）
var _scaled_cs_accum: float = 0.0


func _ready() -> void:
	_setup_level()
	_setup_sun()
	_setup_plant_food()
	_build_nodes()
	_apply_layout()
	# ⚠ **开场演出的名单要等网格配置好**（第 43 轮续）：`_build_nodes()` 结束时网格还是
	#   0 行 0 列（`_apply_layout()` 才配行列与原点），而名单的站位（迷雾区那一条）
	#   完全建立在"草坪矩形"上。见 `LevelIntro.on_layout_ready()` —— 那里记着
	#   第 42 轮续因此踩到的真 bug（名单被摆到世界坐标左上角 = 业主看到的"草坪上方"）。
	if level_intro != null and is_instance_valid(level_intro) \
			and level_intro.has_method("on_layout_ready"):
		level_intro.on_layout_ready()
	get_viewport().size_changed.connect(_apply_layout)

	# 临时调试：命令行参数触发的动作必须放在 _apply_layout() **之后**
	# （它们要按已配置好的网格算格位中心，见 16.11 记录的 bug）。
	#
	# ⚠ **第 42 轮**：`--demo-plant` 这类演示要"进关就摆一株植物出来看看"，
	#   而第 42 轮起卡组要等玩家在选卡界面确认 —— 无头演示里没有那个界面。
	#   因此这里给演示补一份"按关卡顺序取前 N 张"的卡组（第 34~41 轮的行为），
	#   只影响带 `--demo-plant` 的那一次运行。
	_seed_demo_lineup_if_requested()
	if debug_placeholder_spawner != null:
		debug_placeholder_spawner.auto_spawn_if_requested()
	if seed_pack != null:
		seed_pack.demo_plant_if_requested()
	if debug_zombie_spawner != null:
		debug_zombie_spawner.auto_spawn_if_requested()


## 调试演示（`--demo-plant`）用的"自动卡组"（第 42 轮，见 `_ready()` 的说明）。
##
## ⚠ 第 44 轮：名单改从 `LevelData.available_plant_list()` 取（**留空 = 全部在册植物**），
##   禁用名单（写在 `.tres` 里的是 id）在这一层解析成资源 —— 与
##   `level_intro.gd::banned_plants()` 完全同一套做法。
func _seed_demo_lineup_if_requested() -> void:
	if not _flag_present("--demo-plant"):
		return
	var auto := SeedSelectPanel.auto_lineup(
		level.available_plant_list() if level != null else [],
		ContentRegistry.resolve_plants(level.banned_plants, "banned_plants") \
			if level != null else [])
	var plants: Array = auto.get(SeedSelectPanel.TAB_PLANTS, [])
	var specials: Array = auto.get(SeedSelectPanel.TAB_SPECIAL, [])
	plants = plants.slice(0, GameConstants.CARD_SLOTS_DEFAULT)
	specials = specials.slice(0, GameConstants.SPECIAL_CARD_SLOTS_DEFAULT)
	if seed_pack != null:
		seed_pack.set_carried(plants)
	if special_pack != null:
		special_pack.set_carried(specials)
	_seed_card_accounts(plants, specials)


func _flag_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)


## 载入关卡数据。
##
## 关卡字段表（core/data/level_data.gd）每个字段都有缺省值，且缺省值直接引用
## 全局默认值（GameConstants / SunEnergy），因此"关卡不配置"就等于"用全局默认值"
## （4.5），战斗层不需要再做任何解析。
func _setup_level() -> void:
	level = load(level_path)
	if level == null:
		push_error("关卡数据载入失败：%s" % level_path)
		return
	# 1.1：草坪行列数由关卡数据提供，不写死
	#
	# ⚠ 第 42 轮起走 `resolved_lawn_rows()` / `resolved_lawn_cols()`：
	#   那两个字段的缺省值变成了 0（= "没有显式指定，用**地图类型**的行列数"），
	#   因此这里**不能**再直接读它们（否则会变成一个 0 行的草坪）。
	lawn_rows = maxi(1, level.resolved_lawn_rows())
	lawn_cols = maxi(1, level.resolved_lawn_cols())
	# **难度在"关卡开始的那一刻"锁定**（第 32 轮业主的裁定，见 GameSettings.run_difficulty）。
	#
	# ⚠ 必须在这里（而不是 `wave_director.setup()` 里）：关卡一进来就定下来，
	#   而 `WaveDirector` 要等开场动画结束才 `begin()`；而且**任何**读难度的地方
	#   （首波倒计时、每波预算、旗帜波额外出怪……）都从这里往后。
	# ⚠ `begin_run()` 是幂等的：重玩本关会再走一次本函数，但**不会**重新抄全局难度。
	#
	# ⚠ 第 33 轮起：如果这一局来自存档（`run_difficulty` 非空），锁定的是**存档里那一档**
	#   —— 业主的例子："把全局难度改成普通之后，再次读档时还是困难难度"。
	GameSettings.begin_run(run_difficulty if run_difficulty != &"" \
		else GameSettings.global_difficulty)


## 建立阳光资源系统。
##
## 参数全部来自关卡数据（4.5 / 4.7）：初始阳光数、初始进度、自然增长速率、随机种子。
func _setup_sun() -> void:
	sun_energy = SunEnergy.new()
	if level == null:
		sun_energy.configure()
		return
	sun_energy.configure(
		level.initial_sun, level.initial_sun_progress, level.sun_rate, level.random_seed)


## **建立叶绿素与玩家的"手"**（第 34 轮）。
##
## 开局叶绿素固定为 0（沿用第 29~33 轮的事实）：它全部来自"携带它的僵尸被打死"。
## 关卡数据目前没有"开局叶绿素"这个字段（业主没要求），因此这里不读关卡。
func _setup_plant_food() -> void:
	plant_food_bank = PlantFoodBank.new()
	plant_food_bank.configure()
	hand = Hand.new()
	hand.changed.connect(_on_hand_changed)
	# 第 41 轮：叶绿素**用完的那一刻**要把手里正拿着的叶绿素收起来
	# （业主："数量 <= 0 时手根本不能选中它"；被用光却还举着就是一个漏网状态）
	plant_food_bank.changed.connect(_on_plant_food_changed)


## **叶绿素数量变了**（第 41 轮）。唯一的规则：数量回到 0 时，手里不能还拿着它。
func _on_plant_food_changed(total: int) -> void:
	if total > 0 or hand == null:
		return
	if hand.is_plant_food():
		hand.clear()


## 现在**拿得动**叶绿素吗（数量 > 0）。第 41 轮业主的规格：<= 0 时根本不能选中。
func has_plant_food() -> bool:
	return plant_food_bank != null and plant_food_bank.count > 0


func _build_nodes() -> void:
	# Camera2D 对准庭院中心：这样切换放大倍数时是"以庭院为中心缩放"，
	# 而不是固定看向虚拟画布左上角。
	camera = Camera2D.new()
	camera.name = "Camera"
	camera.position = GameConstants.current_yard_center()
	camera.enabled = true
	add_child(camera)
	camera.make_current()

	# SECTION: 出怪 / 迷雾层（后续任务在此生成迷雾与僵尸出场逻辑）
	fog_layer = Node2D.new()
	fog_layer.name = "FogLayer"
	fog_layer.z_index = GameConstants.Z_FOG
	add_child(fog_layer)

	grid_manager = GridManager.new()
	grid_manager.name = "GridManager"
	# 高于调试分区绘制，保证点击后的占用标记可见
	grid_manager.z_index = GameConstants.Z_DEBUG_GRID
	add_child(grid_manager)

	# SECTION: 植物层（植物实体由 gameplay/battle/planting.gd 生成到这里）
	plant_layer = Node2D.new()
	plant_layer.name = "PlantLayer"
	plant_layer.z_index = GameConstants.Z_PLANT
	add_child(plant_layer)

	# SECTION: 子弹层（第 16 轮：平射子弹由 gameplay/battle/projectile_manager.gd 生成到这里）
	# 层级安排在植物与僵尸**之上**（`Z_PROJECTILE` = 45 > `Z_PLANT` = 20、`Z_ZOMBIE` = 40）：
	# 业主第 28 轮要求"子弹应当尽可能显示在植物、僵尸等的上层，而不是下层"
	# （第 16~27 轮是放在僵尸下面的，见 `GameConstants.Z_PROJECTILE` 的注释）。
	projectile_layer = Node2D.new()
	projectile_layer.name = "ProjectileLayer"
	projectile_layer.z_index = GameConstants.Z_PROJECTILE
	add_child(projectile_layer)

	# SECTION: 小推车层（第 31 轮起真的有内容：一辆小推车）
	# SECTION: 阳光层（预留：PvZCR 的阳光直接进 bank、不落场，
	# 本容器留给将来可能出现的场上的阳光实体）
	sun_layer = Node2D.new()
	sun_layer.name = "SunLayer"
	sun_layer.z_index = GameConstants.Z_FOREGROUND
	add_child(sun_layer)

	# SECTION: 僵尸层（后续任务在此生成僵尸）
	zombie_layer = Node2D.new()
	zombie_layer.name = "ZombieLayer"
	zombie_layer.z_index = GameConstants.Z_ZOMBIE
	add_child(zombie_layer)

	# 调试分区绘制：画在世界坐标上，因此与网格、摄像机天然对齐。
	# z_index 取在草坪之上、植物之下，避免遮住后续的植物与僵尸。
	# ⚠ 第 61 轮起把 `level` 也传进去：草坪的底色与格线描边要**逐行**决定 ——
	#    被禁用的行（裸泥土地，`LevelData.is_lawn_row()` 为 false）画成泥土棕，
	#    作为"这一行不能种植植物"的视觉提示。
	debug_paint = DebugPaint.new()
	debug_paint.name = "DebugPaint"
	debug_paint.setup(grid_manager.grid, level)
	add_child(debug_paint)

	# 世界 UI：贴庭院的界面元素（植物卡槽等），用世界坐标
	ui_layer = UiLayer.new()
	ui_layer.name = "UiLayer"
	add_child(ui_layer)

	# 屏幕 UI：固定在画面上的元素（HUD、按钮）。
	# 文字清晰靠根窗口用 CANVAS_ITEMS 缩放（见 scenes/main.gd 的 _setup_display()），
	# 本层不使用 SubViewport。必须在 DebugOverlay 之前创建，因为调试读数挂在它上面。
	screen_ui_layer = ScreenUiLayer.new()
	screen_ui_layer.name = "ScreenUiLayer"
	add_child(screen_ui_layer)

	# 阳光 HUD（阳光数 + 进度条）。挂在屏幕 UI 层上，坐标 = 虚拟画布坐标。
	# 同样必须先在 add_child() 之前 setup()。
	sun_hud = SunHud.new()
	sun_hud.name = "SunHud"
	sun_hud.setup(sun_energy, screen_ui_layer)
	screen_ui_layer.add_child(sun_hud)

	# SECTION: 关卡名称 / 难度 / 波次进度条 / 关卡内提示（第 60 轮）
	#
	# ⚠ 四个都建在**这里**（而不是等到波次管理器之后）：标题与提示不依赖波次，
	#   而波次进度条虽然要接 `wave_director` 的信号，却可以**先建控件、后接信号**
	#   （`setup()` 在下面波次管理器建好后才调，见那里的顺序说明）。
	# ⚠ **关卡内提示建在铲子按钮之前**：底条会盖住右下角那块区域
	#   （`ui/shovel_button.gd` 的 `MARGIN = 8`），而 CanvasLayer 里**后建的
	#   兄弟画在上层** —— 于是铲子画在底条之上，按钮永远清晰，不会被
	#   半透明黑条糊住。提示本身不吃鼠标（`MOUSE_FILTER_IGNORE`），
	#   底条区域里的点击照样命中铲子。
	level_tip = LevelTip.new()
	level_tip.name = "LevelTip"
	level_tip.setup(screen_ui_layer)
	screen_ui_layer.add_child(level_tip)

	# 关卡名称 + 难度（第 60 轮）：屏幕上方居中。**游戏正式开始前隐藏** ——
	# `reveal()` 由 `_on_ready_set_plant_finished()` 在 READY SET PLANT 播完时调。
	# `campaign` 决定"是不是冒险模式"（命名规则见 `ui/level_title.gd`）。
	level_title = LevelTitle.new()
	level_title.name = "LevelTitle"
	level_title.setup(level, campaign, screen_ui_layer)
	screen_ui_layer.add_child(level_title)

	debug_overlay = DebugOverlay.new()
	debug_overlay.name = "DebugOverlay"
	# 注意顺序：必须先在 add_child() 之前 setup()。
	# add_child() 会立即触发子节点的 _ready()，而 _ready() 需要用到 grid 与 UI 层。
	debug_overlay.setup(grid_manager.grid, screen_ui_layer)
	debug_overlay.mode_changed.connect(_on_debug_mode_changed)
	add_child(debug_overlay)

	# 种植规则（B3 的规则部分）：扣阳光、进冷却、占格、生成植物实体。
	# 它需要 grid_manager / plant_layer / sun_energy，因此放在这三者之后。
	planting = Planting.new()
	planting.name = "Planting"
	# ⚠ 第 34 轮 `setup()` 多了两个参数：关卡（使用次数修正要读它）与叶绿素记账处
	#   （奇兵植物的消耗要花它）。两者都允许为 null，因此无头自测不必准备它们。
	planting.setup(grid_manager, plant_layer, sun_energy, level, plant_food_bank)
	add_child(planting)

	# SECTION: 僵尸与子弹（第 16 轮，路线图 D1 / D4）
	# 顺序说明：僵尸管理器要先于子弹管理器建立（子弹每步都要问它"这一行有哪些僵尸"）；
	# 两者都在 plant_layer 之后（植物的平射行为会去场景里找这两个管理器）。
	zombie_manager = ZombieManager.new()
	zombie_manager.name = "ZombieManager"
	zombie_manager.setup(grid_manager, zombie_layer, sun_energy)
	add_child(zombie_manager)

	projectile_manager = ProjectileManager.new()
	projectile_manager.name = "ProjectileManager"
	projectile_manager.setup(grid_manager, projectile_layer, zombie_manager)
	add_child(projectile_manager)

	# SECTION: 玩法显示层（第 17 轮）
	# 它管三件事：生命值显示、伤害数字、卡牌冷却秒数的**开关**，
	# 并且自己负责**画伤害数字**（画在世界坐标里，所以挂在战斗场景上而不是 UI 层）。
	# 必须在 planting / zombie_manager 之前建立：实体建出来时会去场景里找它
	# （生命值节点每帧问一次 `show_health`）。
	battle_ui = BattleUi.new()
	battle_ui.name = "BattleUi"
	add_child(battle_ui)
	# 把实体的伤害信号接到伤害数字上。
	# ⚠ 这里用 `planting` / `zombie_manager` 的**信号**而不是让实体直接调 UI：
	#   实体不知道 UI 存在，UI 可以由任何人接上，也可以没人接（无头测试就是）。
	#   接线的位置必须在两者都建好之后，因此放在本函数末尾（见下面的连接代码）。

	# SECTION: 临时调试（正式版本删除）
	# 占位样例：F3 摆出 / 清掉，用于确认 12.6 的占位图形规范与 data/ 能否加载。
	debug_placeholder_spawner = DebugPlaceholderSpawner.new()
	debug_placeholder_spawner.name = "DebugPlaceholderSpawner"
	debug_placeholder_spawner.setup(grid_manager)
	add_child(debug_placeholder_spawner)

	# 僵尸调试生成器：F6 放一只僵尸 / 清掉，用于实机确认移动与啃食。
	debug_zombie_spawner = DebugZombieSpawner.new()
	debug_zombie_spawner.name = "DebugZombieSpawner"
	debug_zombie_spawner.setup(grid_manager, zombie_manager, level)
	add_child(debug_zombie_spawner)

	# SECTION: 小推车（第 31 轮，路线图 E4 / 7 节）
	# ⚠ 顺序：它要用 `zombie_manager`（每步问"场上有哪些僵尸"）与 `grid_manager`
	#   （通道位置由网格算出来），因此必须在两者之后。
	# ⚠ **第 58 轮：割草机受功能解锁约束**（业主：*"割草机不解锁（这里需要把割草机
	#   做成一个增益放到图鉴里去）"*）。未解锁时**整块都不建** —— 不只是"不显示"，
	#   而是场上真的没有小推车：于是僵尸走到最左端时 `_on_zombie_reached_house()`
	#   直接判负（业主要的"没有小推车可用"就是这种手感）。
	#   ⚠ 但 `mower_manager` / `zombie_manager.mower_handler` / `mower_layer`
	#   **仍然要存在**（可以是 null），因为僵尸侧每步都会问
	#   `has_mower_for_row()` —— 让那一层用 `has_method` 判空（它本来就是鸭子类型）。
	if _feature_unlocked(Unlocks.MOWER):
		mower_manager = MowerManager.new()
		mower_manager.name = "MowerManager"
		mower_manager.z_index = GameConstants.Z_MOWER
		mower_layer = mower_manager
		mower_manager.setup(grid_manager, mower_layer, zombie_manager)
		add_child(mower_manager)
	# "僵尸走到最左端 -> 先问小推车 -> 再判失败"（7.2 / 13 节的接入点）：
	# 把小推车注册给僵尸管理器，于是 `zombie_reached_house` 只在**小推车管不了**时才发。
	zombie_manager.mower_handler = mower_manager
	zombie_manager.zombie_reached_house.connect(_on_zombie_reached_house)

	# SECTION: 波次推进（第 29 轮，路线图 E1~E3）
	# ⚠ 顺序：它要用 `zombie_manager.spawn()` 作为生成回调，因此必须在僵尸管理器之后；
	#   而 `begin()` 要等开场动画结束，所以真正的"开始"在下面接信号时才发生。
	#   网格在 `_ready()` 里早已 configure 过（GridManager 建好时就配了行列数），
	#   因此这里可以直接读 `grid_manager.grid`。
	wave_director = WaveDirector.new()
	wave_director.name = "WaveDirector"
	wave_director.setup(level, grid_manager.grid, _spawn_wave_zombie)
	wave_director.flag_warning.connect(_on_flag_warning)
	# "最后一波的第一只僵尸落地" -> 播"最后一波！"横幅（第 48 轮）
	wave_director.final_wave.connect(_on_final_wave)
	wave_director.finished.connect(_on_wave_finished)
	# 叶绿素计数（第 29 轮）：波次管理器是唯一的**来源**方，HUD 只显示它报的数
	wave_director.plant_food_gained.connect(_on_plant_food_gained)
	# ⚠ 第 34 轮：计数搬到了记账处（叶绿素有了消耗方），波次管理器只负责"加"
	wave_director.set_plant_food_bank(plant_food_bank)
	add_child(wave_director)

	# **波次进度条**（第 60 轮）：画在屏幕 UI 层上，排在关卡标题下方。
	# ⚠ 必须建在 `wave_director` **之后**：`setup()` 要接它的三个信号
	#   （`wave_started` / `wave_deployed` / `wave_cleared`）。而 `begin()`
	#   要等 READY SET PLANT 播完才发生（见 `_on_ready_set_plant_finished()`），
	#   因此第一波的信号不会被漏掉。
	wave_progress = WaveProgressBar.new()
	wave_progress.name = "WaveProgressBar"
	wave_progress.setup(level, wave_director, screen_ui_layer)
	screen_ui_layer.add_child(wave_progress)

	# **临时调试**（G4 阶段随 `gameplay/debug_zombie_spawner.gd` 一起删除）：
	# `-- --flag-demo` / `-- --wave-demo` 把波次的时间参数改小，
	# 这样实机截图能等到"成波出怪"与"一大波僵尸正在接近"。
	# ⚠ 必须在 `ready_set_plant` 建好**之前**（它的 `_ready()` 里就可能
	#   因为无头 / 快速跳过而当场 `wave_director.begin()`）。
	if debug_zombie_spawner != null:
		debug_zombie_spawner.apply_wave_demo_timings(wave_director, level)

	# 旗帜波的预警横幅（画在屏幕 UI 层上）—— 必须在 `wave_director` **真的发出**
	# `flag_warning` / `final_wave` 信号之前建好，否则第一批预警会没有横幅可显示。
	wave_banner = WaveBanner.new()
	wave_banner.name = "WaveBanner"
	# 缺省的 setup 参数就是"旗帜波"这一条（`HUGE_WAVE` 外观 + 500 厘秒）
	wave_banner.setup(screen_ui_layer)
	screen_ui_layer.add_child(wave_banner)
	# 第 52 轮：大波横幅**完全退场**时通知一声 —— "最后一波"横幅要等它退场才进场
	# （见 `final_wave_banner` 的说明）。连接放在 add_child 之后没有关系：
	# 横幅只在被 `show_for()` 之后才会退场，那时信号早就接好了。
	wave_banner.finished.connect(_on_huge_wave_banner_finished)

	# **最后一波**的预警横幅（第 48 轮新增）：与旗帜波共用 `ui/wave_banner.gd`
	# 这个控件类与同一套运镜，只是三条参数不同 —— 外观 `FINAL_WAVE`（与 PLANT! 一致）、
	# 文案 `ui.wave.final_wave`、动画总时长 300 厘秒（比旗帜波的 500 更短）。
	final_wave_banner = WaveBanner.new()
	final_wave_banner.name = "FinalWaveBanner"
	final_wave_banner.setup(screen_ui_layer, BigTextBanner.FINAL_WAVE,
		WaveBanner.FINAL_TEXT_KEY, WaveBanner.FINAL_WAVE_ANIMATION_CS)
	screen_ui_layer.add_child(final_wave_banner)

	# 开场动画 "READY... SET... PLANT!"（第 29 轮）**不在这里建**：
	# ⚠ 第 42 轮起它要等玩家在选卡界面按下"开始游戏"之后才播（见 `begin_after_lineup()`）。
	#   第 29~41 轮它在 `_build_nodes()` 里就建出来，于是"进关即开播"；
	#   现在提前建它会**当场开始倒计时**，而玩家那时还在看选卡界面。

	# 叶绿素计数 HUD（第 29 轮）：挂在屏幕 UI 层上，贴右侧、避开右上角的预留区
	#
	# ⚠ 第 34 轮起它同时是**可被选中的"叶绿素工具"**：注入记账处（数量由它报），
	#   而"有没有被选中"由 `_on_hand_changed()` 同步（点击由 `_handle_ui_input()` 转交）。
	# ⚠ **第 58 轮：叶绿素 HUD 受功能解锁约束**（业主：*"叶绿素功能不解锁（玩家拥有的
	#   叶绿素数量不显示，而且玩家即使获得叶绿素也不能使用）"*）。
	#   未解锁时**整块不建** —— 因此屏幕上根本没有那一行，数量不会显示。
	#   "也不能使用"由 `hand` 那一条保证（见 `_can_pick_plant_food()`）。
	if _feature_unlocked(Unlocks.PLANT_FOOD):
		plant_food_hud = PlantFoodHud.new()
		plant_food_hud.name = "PlantFoodHud"
		plant_food_hud.setup(screen_ui_layer, plant_food_bank)
		screen_ui_layer.add_child(plant_food_hud)

	# SECTION: 植物卡槽（路线图 B2；第 34 轮拆成两列）
	# 竖排卡牌列，挂在屏幕 UI 层上（坐标 = 虚拟画布坐标，天然悬浮于世界之上）。
	#   · **左列** = 普通植物（第一张卡距屏幕顶端 32 像素，上方留给阳光数）；
	#   · **右列** = 奇兵植物（从 `RIGHT_TOP` 起排，避开右上角按钮与叶绿素 HUD）。
	# 两列**共用**同一个"手"（第 34 轮），因此"同时只有一个东西被选中"天然成立。
	#
	# ⚠ **第 42 轮**：这两列里装什么由**选卡界面**（`gameplay/battle/level_intro.gd`）决定 ——
	#   它在玩家按下"开始游戏"之后调 `begin_after_lineup()`，
	#   把玩家挑好的植物写进 `prebuilt`。在它之前这里建的是**空的**两列
	#   （`slots` 只用来给"没有选卡入口"的自测当裁剪量）。
	seed_pack = _make_seed_pack("SeedPack", SeedPack.SLOT_BASE_LEFT,
		SeedPack.ANCHOR_LEFT, [PlantTypes.ORDINARY], true)
	# ⚠ **第 58 轮：奇兵植物栏受功能解锁约束**（业主：*"奇兵植物栏都不解锁（当玩家获得
	#   第一个奇兵植物时才解锁奇兵植物栏）"*）。
	#   未解锁时**第二列不建**（`special_pack` 保持 null，`seed_packs` 里也没有它）——
	#   于是选卡界面不会有第二个页签、战场上右侧不会出现那列卡槽。
	if _feature_unlocked(Unlocks.SPECIAL_PLANTS):
		special_pack = _make_seed_pack("SpecialPack", SeedPack.SLOT_BASE_RIGHT,
			SeedPack.ANCHOR_RIGHT, [PlantTypes.SPECIAL], false)
		# ⚠ 第 59 轮：奇兵植物列收**字母键**（`Q W E R T …`）——
		#   常规植物列收数字键（`1 2 3 …`），两列各管各的。
		#   键位表与提示文字的唯一实现是 `core/key_hints.gd`。
		if special_pack != null:
			special_pack.letter_keys = true
		seed_packs = [seed_pack, special_pack]
	else:
		seed_packs = [seed_pack]

	# SECTION: 倍率按钮与暂停/失败界面（第 31 轮）
	# ⚠ 挂屏幕 UI 层：坐标 = 虚拟画布坐标，天然悬浮于世界之上。
	#   三个按钮排在**右上角**，位置与 `ui/plant_food_hud.gd` 的 `TOP_RESERVED_PX` 对应。
	speed_controls = SpeedControls.new()
	speed_controls.name = "SpeedControls"
	speed_controls.setup(screen_ui_layer)
	speed_controls.action_requested.connect(_on_speed_action)
	screen_ui_layer.add_child(speed_controls)

	# 铲子按钮（第 32 轮）：**右下角**。与选卡互斥，唯一状态在"手"里（第 34 轮）。
	# ⚠ **第 58 轮：铲子受功能解锁约束**（业主：*"铲子功能不解锁（这里需要把铲子做成
	#   一个增益放到图鉴里去）"*）。未解锁时**按钮不建**，玩家按 D 也选不中它
	#   （后者由 `_on_shovel_action()` 里的同一条判据保证）。
	if _feature_unlocked(Unlocks.SHOVEL):
		shovel_button = ShovelButton.new()
		shovel_button.name = "ShovelButton"
		shovel_button.setup(screen_ui_layer)
		shovel_button.action_requested.connect(_on_shovel_action)
		screen_ui_layer.add_child(shovel_button)
	# ⚠ 第 34 轮：UI 建好之后必须**立刻把选中态同步一遍**。
	#   第 32 轮那版是"谁改了状态谁负责同步"，因此只要有一条路忘了，
	#   屏幕上就会留下"按钮亮着、其实没选中"。现在唯一的写入点是 `hand`，
	#   而 `_on_hand_changed()` 是它的**唯一**订阅者 —— 忘不掉。
	_on_hand_changed()

	# ── 第 64 轮：拖曳操作与指针预览 ────────────────────────
	#
	# ⚠ **两者的建点不同，理由是层叠顺序**：
	#   · `drag_controller` 是纯逻辑（`RefCounted`，不进树），它只需要
	#     `screen_ui_layer` 来读 GUI 缩放（移动阈值跟着缩放走）；
	#   · `hand_preview` **必须建在 `game_flow_ui` 之前** —— 它要盖在卡槽 / 铲子 /
	#     叶绿素 / 提示条**之上**（那是它存在的意义），但必须**在暂停 / 失败 /
	#     设置面板之下**（那些是模态，不能被一个跟随鼠标的预览压住）。
	drag_controller = DragController.new()
	drag_controller.setup(screen_ui_layer)
	hand_preview = HandPreview.new()
	hand_preview.name = "HandPreview"
	hand_preview.setup(screen_ui_layer, hand, plant_food_bank, seed_packs)
	screen_ui_layer.add_child(hand_preview)

	# ⚠ **第 64 轮**：把战斗层自己交给按键提示模块 ——
	#   "关卡正式开始前一律不显示快捷键提示"这条规则的判据是
	#   `prebattle_active()`（开场演出 + 选卡界面那整段），
	#   而那份状态的唯一真相在**本类**，因此由本类注入而不是让它自己记一份
	#   （自己记的那份一定会和这里走散）。
	KeyHints.bind_battle(self)
	_refresh_key_hints()

	# 暂停 / 失败界面：**最后建**，保证它盖在其它所有 UI 之上（z_index = 100）
	game_flow_ui = GameFlowUi.new()
	game_flow_ui.name = "GameFlowUi"
	game_flow_ui.setup(screen_ui_layer)
	game_flow_ui.action_requested.connect(_on_flow_action)
	# 第 33 轮：暂停界面里那张"常规设置"表改了设置 -> 本局立刻生效 + 转发给 Main 落盘
	game_flow_ui.settings_changed.connect(_on_settings_changed)
	screen_ui_layer.add_child(game_flow_ui)

	# SECTION: 开局冷却进度（第 18 轮）与使用次数账户（第 34 轮）
	# ⚠ 第 42 轮起这里**不再记账**：卡组要等玩家在选卡界面确认之后才知道
	#   （见 `begin_after_lineup()`）。第 34~41 轮那种"取关卡前 N 张"的记账
	#   只留给"没有选卡入口"的调试演示（`--demo-plant`）。

	# 把"新生成的实体"接到伤害数字上（信号已在上面说明理由）
	planting.planted.connect(_on_plant_planted)
	zombie_manager.spawned.connect(_on_zombie_spawned)

	# SECTION: 显示开关变化 -> 让场上所有生物立刻重画（第 24 轮）
	# ⚠ 这两个连接必须在 planting / zombie_manager 都建好**之后**（回调要用它们）。
	battle_ui.display_changed.connect(_on_display_changed)

	# **把玩家设置里的三个显示开关应用到这一局**（第 33 轮）。
	#
	# ⚠ 必须在 `display_changed` 接上**之后**（`set_display()` 会发那个信号，
	#   而回调要刷新场上生物）；也必须在 planting / zombie_manager 建好之后。
	# ⚠ 缺省是**全关**（业主第 33 轮："默认全关，玩家可以自己去设置里打开"），
	#   而 `BattleUi` 自己的字段缺省是 true —— 因此这里必须显式同步一次，
	#   否则"设置里显示关着、场上却画着血条"。
	battle_ui.set_display(BattleUi.FIELD_HEALTH, GameSettings.show_health)
	battle_ui.set_display(BattleUi.FIELD_DAMAGE_NUMBERS, GameSettings.show_damage_numbers)
	battle_ui.set_display(BattleUi.FIELD_CARD_COOLDOWN, GameSettings.show_card_cooldown)

	# 调试叠层要显示这三个开关的状态与按键列表（第 17 轮）
	debug_overlay.setup_battle_ui(battle_ui)
	# 调试叠层还要显示波次读数（第 29 轮）
	debug_overlay.setup_wave_director(wave_director)
	# 以及"手里拿着什么 / 叶绿素数量 / 每张卡还能用几次"（第 34 轮）
	debug_overlay.setup_tools(hand, plant_food_bank, seed_packs, planting)

	# SECTION: **关卡开始之前的流程**（第 42 轮，路线图 B2 / 14.4 第 29 项）
	#
	# ⚠ 必须放在**最后**：它要藏那些界面（阳光 HUD / 两列卡槽 / 铲子 / 叶绿素 /
	#   右上角按钮），而它们全都在上面才建好。`level_intro.gd` 因此**不用 `_ready()`**，
	#   而是由这里显式 `start()`（见那个文件的"建立顺序"）。
	# ⚠ 演出期间 `_tick_cs()` 整个不推进（唯一闸门），因此阳光不会偷偷涨、波次不会开打。
	level_intro = LevelIntro.new()
	level_intro.name = "LevelIntro"
	level_intro.setup(self, level, grid_manager, camera, screen_ui_layer, player_name,
		{PlantTypes.ORDINARY: GameConstants.CARD_SLOTS_DEFAULT,
			PlantTypes.SPECIAL: GameConstants.SPECIAL_CARD_SLOTS_DEFAULT})
	add_child(level_intro)
	level_intro.start()
	# ⚠ 再调一次 `finish_setup()`：到这一刻 `Battle` 上的引用才齐（上面那一行是 `_build_nodes()`
	#   的**最后两句**，而 `start()` 里藏界面时 `debug_overlay` 还不存在）。
	level_intro.finish_setup()


# ---------------------------------------------------------------------------
# 卡槽与"手"（第 34 轮抽出）
# ---------------------------------------------------------------------------

## 建一列卡槽。`types` 决定这一列收哪些植物类型，`number_keys` 决定数字键管不管它。
##
## ⚠ 把"建一列"收成一个函数是必要的：两列的差别**只有四个参数**，
##   而绘制、冷却、次数、命中判定全都共用同一份代码（见 `ui/seed_pack.gd`）。
func _make_seed_pack(node_name: String, slot_base: int, anchor: int, types: Array,
		number_keys: bool):
	var pack = SeedPack.new()
	pack.name = node_name
	pack.slot_base = slot_base
	pack.anchor = anchor
	pack.allowed_types = types
	pack.number_keys = number_keys
	# ⚠ 顺序：`slot_base` / `anchor` / `allowed_types` 必须在 `setup()` **之前**设好
	#   （`setup()` 里就会按类型过滤出卡组），而 `setup()` 又必须在 `add_child()` 之前。
	# 第 39 轮多传一个"屏幕 UI 层"：卡牌的尺寸 / 间距 / 字号都要乘 GUI 缩放
	# 第 60 轮再多传一个"关卡内提示"：卡槽那句"为什么不能种"改成显示在
	#   屏幕底部那条黑条里（`ui/level_tip.gd`），不再画在卡槽自己下面。
	pack.setup(planting, level, sun_energy, hand, screen_ui_layer, level_tip)
	# 卡牌上的"剩余冷却秒数"要读显示开关（第 17 轮）
	pack.setup_battle_ui(battle_ui)
	screen_ui_layer.add_child(pack)
	return pack


## **给两列卡槽开出"开局冷却进度"与"使用次数账户"**（第 34 轮；第 42 轮改成显式传卡）。
##
## 顺序有意义：`seed_use_limits()` 里的上限要用到"这一局锁定的难度"
## （`LevelData.resolved_plant_use_limit()` 读 `active_difficulty()`），
## 而难度在 `_setup_level()` 里就已经锁好了。两者都不依赖对方，因此先后无所谓。
##
## ⚠ 第 42 轮起**不再从卡槽里读**：那时玩家还没选卡（两列都是空的），
##   卡组要等 `begin_after_lineup()` 拿到玩家的名单之后才知道。
func _seed_card_accounts(planting_data: Array, special_data: Array) -> void:
	if planting == null:
		return
	planting.seed_initial_cooldowns(planting_data, SeedPack.SLOT_BASE_LEFT)
	planting.seed_use_limits(planting_data, SeedPack.SLOT_BASE_LEFT)
	planting.seed_initial_cooldowns(special_data, SeedPack.SLOT_BASE_RIGHT)
	planting.seed_use_limits(special_data, SeedPack.SLOT_BASE_RIGHT)


# ---------------------------------------------------------------------------
# 关卡开始之前的流程（第 42 轮）
# ---------------------------------------------------------------------------

## **玩家在选卡界面确认了名单**（由 `gameplay/battle/level_intro.gd` 调）。
##
## 做三件事，**顺序有意**：
##   1. 把名单写进两列卡槽（`prebuilt` -> 卡槽从此就画这几张）；
##   2. 按这份名单开"开局冷却进度"与"使用次数账户"（放在这里而不是建场景时，
##      因为那时还不知道玩家会带哪几张）；
##   3. **等 `READY... SET... PLANT!` 播完**才记账 —— 理由见 `_on_ready_set_plant_finished()`：
##      无头 / 快速跳过时那个动画会在 `add_child()` 里**当场**发 `finished`，
##      因此"先接信号、再加节点"，而账单必须在信号之后才算，
##      否则 `seed_use_limits()` 会用掉次数（樱桃炸弹会变成"开局就用完了"）。
func begin_after_lineup(plants: Array, special_plants: Array) -> void:
	# 0. **正式开始游戏**：迷雾出现 + 把开场那批"站在迷雾区"的僵尸瞬间收掉
	#    （第 43 轮续）。顺序有意：先让迷雾出现，再收僵尸 —— 业主的原话是
	#    "等到正式开始游戏、迷雾出现、玩家看不到这些僵尸后再被瞬间直接移除"。
	#    ⚠ 必须在下面任何一件事**之前**：此刻 `prebattle_active()` 已经是 false，
	#      把它们留在场上会让它们参与小推车 / 波次 / 子弹的判定。
	dismiss_lineup_zombies()
	_pending_lineup = {"plants": plants, "special_plants": special_plants}
	if seed_pack != null:
		seed_pack.set_carried(plants)
	if special_pack != null:
		special_pack.set_carried(special_plants)
	# 手里可能还拿着"演出之前"的东西（正常是空的，这里只是保险）
	if hand != null:
		hand.clear()
	# 开场动画（第 29 轮）：播完（或被跳过）才 `wave_director.begin()`。
	#
	# ⚠ 顺序有意：`add_child()` 会**立刻**触发 `_ready()`，而 `_ready()` 里就可能
	#   因为"无头环境自动跳过"而当场发出 `finished`。因此必须**先接信号、再加节点**，
	#   否则无头 / 快速跳过的那一帧会丢掉"开始"这件事（表现是首波永远不来）。
	#
	# ⚠ 第 52 轮：**先把"游戏还没正式开始"的闸门拉上**，再建动画 —— 无头自动跳过时
	#   `finished` 会在 `add_child()` 里同步发出并立刻把闸门放下，因此两种路径都正确。
	#   （若反过来"先 add_child 再拉闸门"，自动跳过那一路会在闸门拉上之前就跑完，
	#     游戏会永远停在"没开始"的状态 —— 那是最糟糕的失败方式。）
	_ready_animation_pending = true
	ready_set_plant = ReadySetPlant.new()
	ready_set_plant.name = "ReadySetPlant"
	ready_set_plant.setup(screen_ui_layer)
	ready_set_plant.finished.connect(_on_ready_set_plant_finished)
	add_child(ready_set_plant)


## **玩家不需要自己选卡**（业主第 42 轮："如果两者都小于等于，那就不需要玩家来选择，
## 跳过选择植物卡的阶段，直接继续"）。名单 = 全部可携带的植物。
##
## ⚠ 这条路上**没有选卡界面**，因此也就没有"玩家档案里记下这一次选卡"那一步 ——
## 那是业主那条规则的自然含义（他没选，没什么可记的）。
func skip_lineup_and_start(plants: Array, special_plants: Array) -> void:
	begin_after_lineup(plants, special_plants)


# ---------------------------------------------------------------------------
# 关卡开始之前的流程（第 42 轮）
# ---------------------------------------------------------------------------

## **关卡开始之前的流程还在进行吗**（开场演出 + 选卡界面）。
##
## 它是"演出期间玩法冻结"与"演出期间不接受任何玩法输入"的**唯一**判据：
##   * `_tick_cs()` 在它期间直接返回（阳光 / 波次 / 僵尸全停）；
##   * `_input()` 在它期间只保留"暂停"与"数字键不生效"之外的一切交给出演层。
func prebattle_active() -> bool:
	return level_intro != null and is_instance_valid(level_intro) \
		and level_intro.is_active()


# ---------------------------------------------------------------------------
# 开场演出里的那批僵尸与迷雾（第 43 轮续）
# ---------------------------------------------------------------------------

## **在迷雾区里生成一只"开场名单"僵尸**（由 `gameplay/battle/level_intro.gd` 调）。
##
## `x` 是**中心 x**（世界坐标）—— 由演出层按"迷雾区那一条"算好传进来，
## 因此"站哪"这件事不会在本层再写一遍。
##
## ⚠ 走的是**同一个** `ZombieManager.spawn()`（与波次出怪完全同一条路），
##   因此它们是真的 `Zombie` 实体：有碰撞箱、有防具、有占位图形。
func spawn_lineup_zombie(data: Resource, row: int, x: float):
	if zombie_manager == null:
		return null
	var zombie = zombie_manager.spawn(data, row, x)
	if zombie != null and is_instance_valid(zombie):
		_lineup_zombies.append(zombie)
	return zombie


## **正式开始游戏：迷雾出现，并把开场那批僵尸瞬间收掉**（业主第 43 轮续）。
##
## 返回收掉的只数（调试与自测用）。
func dismiss_lineup_zombies() -> int:
	set_fog_shown(true)
	var count := 0
	for zombie in _lineup_zombies:
		if zombie_manager != null and zombie_manager.has_method("remove_instantly"):
			zombie_manager.remove_instantly(zombie)
			count += 1
		elif is_instance_valid(zombie):
			zombie.queue_free()
			count += 1
	_lineup_zombies.clear()
	return count


## **迷雾区显不显示**（第 43 轮续）。
##
## ⚠ 迷雾本身还没实现（`fog_layer` 是留给它的空容器，见 `_build_nodes()` 的
##   "SECTION: 出怪 / 迷雾层"），因此这个开关现在只切 `fog_layer.visible` ——
##   将来往那一层里放迷雾图形时**不需要改任何调用方**。
func set_fog_shown(value: bool) -> void:
	fog_shown = value
	if fog_layer != null and is_instance_valid(fog_layer):
		fog_layer.visible = value


## **本关开局时玩家拥有的资源数**（第 43 轮续；选卡界面左上角显示它）。
##
## `group` 用 `PlantTypes.ORDINARY` / `PlantTypes.SPECIAL`：常规那一页显示**阳光**、
## 奇兵那一页显示**叶绿素**（业主："屏幕左上角（植物卡槽上方）那块留白的位置应当
## 可以看到本关开局时玩家拥有的阳光数（如果当前在常规植物页面……）或叶绿素数"）。
##
## ⚠ 演出与选卡期间玩法是冻结的，因此"现在的数量"就是"开局的数量"。
func seed_resource_count(group: StringName) -> int:
	if group == PlantTypes.SPECIAL:
		return plant_food_bank.count if plant_food_bank != null else 0
	return sun_energy.sun if sun_energy != null else 0


## **开场演出期间的一次屏幕点击**（第 43 轮续）：转交给演出层（它管着"预览战场"
## 那个与暂停按钮并排的按钮）。返回是否吃掉了这次点击。
func _intro_screen_click(position: Vector2) -> bool:
	if level_intro == null or not is_instance_valid(level_intro):
		return false
	if not level_intro.has_method("handle_screen_click"):
		return false
	return level_intro.handle_screen_click(position)


## 本局的玩家档案（`core/player_profile.gd` 的 `PlayerProfile`；没有则 null）。
##
## ⚠ 选卡界面要知道"上一次选了什么"，而档案住在 `ProfileManager` 里 ——
##   战斗层不持有它，因此这里代问一次（`level_intro.gd` 只调这一个入口）。
##   无头自测直接实例化本场景时 `ProfileManager` 可能没有活动档案，那时返回 null，
##   选卡界面按"没有历史"处理（不会崩）。
func active_profile():
	return ProfileManager.active()


## 把当前档案落盘（选卡界面确认名单之后由 `level_intro.gd` 调）。
func save_profile() -> void:
	ProfileManager.save_active()


## **手里拿着的东西变了**（第 34 轮）：这是全部视图的**唯一**同步点。
##
## `hand.changed` 在本类里只有这一个订阅者，因此"卡槽亮着而铲子也亮着"
## 这种状态在结构上不可能出现 —— 每个视图都只是"重问一次手，然后重画自己"。
##
## ⚠ 第 64 轮起`hand.changed` **多了第二个订阅者**：`ui/hand_preview.gd`
##   （指针预览）。它同样只**读**手、不写手，因此那条"唯一真相"不受影响；
##   之所以让它自己订阅而不是由这里转发，是为了让它在被释放/重建时
##   不会漏掉重画（与 `ui/plant_food_hud.gd` 订阅 `PlantFoodBank` 同一套做法）。
func _on_hand_changed() -> void:
	if shovel_button != null:
		shovel_button.set_selected(hand != null and hand.is_shovel())
	if plant_food_hud != null:
		plant_food_hud.set_selected(hand != null and hand.is_plant_food())
	if debug_overlay != null and hand != null:
		debug_overlay.note_click(hand.describe())
	# 第 60 轮：手里拿了东西（卡 / 铲子 / 叶绿素）-> 关卡内提示提前消失
	# （业主的四个时机之一，见 `ui/level_tip.gd` 文件头）。
	# ⚠ `Hand._apply()` 是幂等的：空手时右键**不**发 `changed`，因此这条
	#   只在"真的选了 / 换了 / 取消了一件东西"时触发，不会误伤。
	_dismiss_level_tip()


## **关卡内提示的提前消失**（第 60 轮业主规定的四个时机共用这一个入口）：
##   ① 玩家的"手"选取任何可用物（`_on_hand_changed()`）；
##   ② 种植植物（`_on_plant_planted()`）；
##   ③ 给植物应用叶绿素（`_feed_plant_food()` 成功时）；
##   ④ 铲除植物（`_use_shovel()` 真铲掉了东西时）。
##
## ⚠ 只对**声明了 `dismiss_early`** 的那一条提示生效（`ui/level_tip.gd`），
##   没声明的一句会显示满自己的持续时间。
func _dismiss_level_tip() -> void:
	if level_tip != null and is_instance_valid(level_tip):
		level_tip.request_dismiss()


## **铲子当前是否被选中**（第 34 轮起它只是"问手"的一种读法）
func is_shovel_selected() -> bool:
	return hand != null and hand.is_shovel()


## **正拿着的是哪一列的那一张卡**（没有拿卡时返回 null）。
## 种植物时用它把点击转交给"拥有这张卡"的那一列。
func _planting_pack_for(slot: int):
	for pack in seed_packs:
		if pack != null and pack.owns_slot(slot):
			return pack
	return null


## 一个"玩法显示"开关变了 -> **立刻**让场上所有生物重画一遍。
##
## ── 为什么需要它（业主第 24 轮报的真 bug）────────────────────
##   业主原话：*"我发现目前的血量显示功能以及 F9 切换依然不正常工作。植物的血量显示
##   依然只会在血量被刷新时被刷新，而不是每次按 F9 切换显示/隐藏时也刷新。另外，
##   按下 F9 切换显示/隐藏时，植物的名字和倒计时会不总是正确地上移或移回原位。"*
##
##   血条的显隐、以及"名字/倒计时要不要给血条让位"，都是**绘制时现算**开关的
##   （见 `ui/creature_health_label_node.gd` 与 `gameplay/placeholder_visual.gd`
##   的 `name_offset()`）—— 这个设计本身是对的（结构上不可能出现"血条显示了、
##   名字没让位"的半截状态）。**但它依赖"有人请求重画"**：
##   `_draw()` 只在 `queue_redraw()` 之后才跑，而按下 F9 只是翻了一个 bool。
##
##   于是这里补上"通知"这一环。它同时也是"生成生物时血量就该显示"的保障：
##   新生物第一次绘制本来就会画血条，所以那条要求不需要额外代码。
##
## ── 为什么不做成"每帧问一次" ────────────────────────────────
##   那样每帧都要遍历所有生物并比较状态 —— 业主明确要求"能在低端机上流畅运行"
##   （见 PROJECT_RULES），而"按键才发生"的事件驱动版本在稳态下是**零开销**。
func _on_display_changed(field: StringName) -> void:
	refresh_all_creature_display()
	# ⚠ 第 33 轮：**只同步"变了的那一项"**（`display_changed` 的参数就是它）。
	#
	#   早先的写法是"把三项都从 `battle_ui` 抄回玩家设置"，那会在**进关时**
	#   出问题：`_build_nodes()` 里逐项把设置应用到这一局（健康->伤害->冷却），
	#   而第一项触发的回调会把**还没应用的那两项的缺省值（true）**抄回玩家设置
	#   —— 于是"我明明把伤害显示关掉了，进关之后它自己又打开了，而且还存进了档案"。
	#   自测当场抓到（F 组："这一局的三个显示开关按设置初始化"）。
	#   逐项同步之后，`BattleUi.set_display()` 成了**唯一落点**，
	#   而快捷键（F9/F10/F11）与设置界面两条路都经过它。
	if battle_ui == null:
		return
	match field:
		BattleUi.FIELD_HEALTH:
			GameSettings.show_health = battle_ui.show_health
		BattleUi.FIELD_DAMAGE_NUMBERS:
			GameSettings.show_damage_numbers = battle_ui.show_damage_numbers
		BattleUi.FIELD_CARD_COOLDOWN:
			GameSettings.show_card_cooldown = battle_ui.show_card_cooldown
		_:
			return
	settings_changed.emit(field)


## 立刻重画场上所有生物的显示（血条 / 名字与倒计时的让位）。
## 返回被刷新的生物数量（调试与自测用）。
func refresh_all_creature_display() -> int:
	var count := 0
	if planting != null:
		for plant in planting.plants():
			if is_instance_valid(plant) and plant.has_method("refresh_display"):
				plant.refresh_display()
				count += 1
	if zombie_manager != null:
		for zombie in zombie_manager.zombies():
			if is_instance_valid(zombie) and zombie.has_method("refresh_display"):
				zombie.refresh_display()
				count += 1
	return count


## 新植物种下：把它的 `damaged` 信号接到伤害数字。
func _on_plant_planted(plant, _data) -> void:
	if plant != null and plant.has_signal("damaged"):
		plant.damaged.connect(_on_creature_damaged)
	# 第 60 轮：种下植物 -> 关卡内提示提前消失（业主的四个时机之二）
	_dismiss_level_tip()


## 新僵尸生成：同上。
func _on_zombie_spawned(zombie, _data) -> void:
	if zombie != null and zombie.has_signal("damaged"):
		zombie.damaged.connect(_on_creature_damaged)


# ---------------------------------------------------------------------------
# 波次（第 29 轮，路线图 E1~E3）
# ---------------------------------------------------------------------------

## 波次管理器要生成一只僵尸时调它（这就是"注入的生成回调"）。
##
## ⚠ 返回值必须是**僵尸节点**（波次管理器要用它统计"本波的敌人还剩多少血"）——
##   `ZombieManager.spawn()` 返回的正是它，直接透传即可。
##
## ⚠ 还要接上 `died`：波次的"最后一波清场 -> 胜利"靠"本波名单里一个都不剩"，
##   而名单必须靠 `died` 维护（见 `WaveDirector.forget_zombie()` 的说明）。
func _spawn_wave_zombie(data: Resource, row: int):
	if zombie_manager == null:
		return null
	var zombie = zombie_manager.spawn(data, row)
	if zombie != null and is_instance_valid(zombie) and wave_director != null:
		if zombie.has_signal("died") and wave_director.has_method("forget_zombie"):
			zombie.died.connect(wave_director.forget_zombie)
	return zombie


## 开场动画播完了（或被玩家跳过）-> 游戏正式开始，首波倒计时开始。
##
## ⚠ **第 42 轮**：卡组的"开局冷却进度"与"使用次数账户"也在这里才结算 ——
##   第 34~41 轮它们在 `_build_nodes()` 里就算好了（那时卡组就是"关卡前 N 张"），
##   现在卡组要等玩家在选卡界面确认（`begin_after_lineup()`）才知道。
##   放在这个回调里是因为无头 / 快速跳过时 `ReadySetPlant` 会在 `add_child()` 里
##   **当场**发 `finished`：先结算再挂节点的话，`seed_use_limits()` 会在
##   "那一刻起就算用过"的语义下把次数算错（樱桃炸弹会变成开局就用完了）。
func _on_ready_set_plant_finished() -> void:
	# 第 52 轮：动画播完 / 被跳过 -> **此刻**游戏才正式开始（下一帧起 `_tick_cs()` 会推进）。
	# ⚠ 必须在本函数**最前面**清掉：下面的 `wave_director.begin()` 之后玩家就能操作，
	#   而"正式开始的同一帧"就该开始走阳光进度。
	_ready_animation_pending = false
	var plants: Array = _pending_lineup.get("plants", [])
	var specials: Array = _pending_lineup.get("special_plants", [])
	_seed_card_accounts(plants, specials)
	_pending_lineup = {}
	# 第 60 轮：**游戏正是从这一刻开始**（业主："正式开始后（READY SET PLANT
	# 播完后）一起显示"）—— 关卡名称与难度在此现身。
	if level_title != null and is_instance_valid(level_title):
		level_title.reveal()
	if wave_director != null:
		wave_director.begin()


## 玩家拿到了一个叶绿素 -> 刷新 HUD（第 29 轮）
func _on_plant_food_gained(total: int) -> void:
	if plant_food_hud != null:
		plant_food_hud.set_count(total)


## 进入旗帜波：播"一大波僵尸正在接近"的横幅。
##
## ⚠ 横幅（预警动画）与"僵尸什么时候出场"是**两件事**（见 `wave_director.gd`）：
##   横幅会飘 `WaveBanner.ANIMATION_CS` 那么久，而僵尸按
##   `next_wave_countdown_flag_hint` 的倒计时出现，两者互不等待。
func _on_flag_warning(hint_cs: int) -> void:
	if wave_banner != null:
		wave_banner.show_for(wave_banner.duration_for(hint_cs))


## **最后一波的第一只僵尸落地了** -> 播"最后一波！"的横幅（第 48 轮）。
##
## 业主的规格："当游戏的最后一个波的第一个僵尸被生成的那一刻，播放这个最后一波预警横幅"。
##
## ── 第 52 轮：**必须等"一大波僵尸"横幅完全退场**（业主）────────────
##   业主：*"final wave 横幅应当在 huge wave 横幅完全退场之后、最后一波的第一个僵尸进场时
##   才进场，而不应和 huge wave 横幅同时播放。"*
##
##   最后一波恰好是旗帜波时，"一大波僵尸正在接近"会在**这一波开始时**先播（500 厘秒），
##   而最后一波横幅在"第一只僵尸落地"时触发 —— 两个计时器一个按真实物理帧（横幅动画）、
##   一个按被倍率缩放的厘秒（波次倒计时），**加速时前者还没播完后者就走完了**，
##   于是两条横幅会同时出现在屏幕上。
##
##   因此这里不直接播，而是先问 `wave_banner.is_showing()`（= 还在播吗）：
##     * 还在播 -> 记一个标记，等它 `finished` 再播（`_on_huge_wave_banner_finished()`）；
##     * 已经退场 / 本关没有大波横幅 -> 立刻播（正常速度下就是"僵尸落地那一刻"）。
##
## ⚠ 与旗帜波的两点不同（沿第 48 轮）：
##   1. **触发时机**：旗帜波是"进入旗帜波的那一刻"（僵尸还没出，先预警）；
##      最后一波是"第一只僵尸**真的落地**的那一刻"（信号来自 `WaveDirector.final_wave`）。
##   2. **时长**：它没有"出怪倒计时"可对齐，直接飘横幅自己的总时长
##      （`WaveBanner.FINAL_WAVE_ANIMATION_CS` = 300 厘秒，比旗帜波的 500 更短）。
##   运镜完全共用 `ui/wave_banner.gd` 的那一套（左入 -> 停留 -> 右出）。
func _on_final_wave() -> void:
	if final_wave_banner == null:
		return
	if wave_banner != null and wave_banner.is_showing():
		# 大波横幅还在屏幕上：等它完全退场（`finished`）再进场。
		_final_wave_pending = true
		return
	_final_wave_pending = false
	final_wave_banner.show_banner()


## **"一大波僵尸"横幅完全退场了**（第 52 轮）—— 如果最后一波横幅在等它，此刻进场。
##
## ⚠ 只在大波横幅**真的播过**之后才会被调到（`WaveBanner.finished` 只在从"在播"变成
##   "没播"时发）。因此"本关没有旗帜波 / 大波横幅早就退场"那些情况下，最后一波横幅
##   仍然按"第一只僵尸落地"立刻播（见 `_on_final_wave()` 里的直接分支）。
func _on_huge_wave_banner_finished() -> void:
	if not _final_wave_pending:
		return
	_final_wave_pending = false
	if final_wave_banner != null:
		final_wave_banner.show_banner()


## **READY... SET... PLANT! 还在播吗**（第 52 轮；自测 / 调试读数用）
func ready_animation_active() -> bool:
	return _ready_animation_pending


## **最后一波横幅是不是在等大波横幅退场**（第 52 轮；自测 / 调试读数用）
func final_wave_banner_pending() -> bool:
	return _final_wave_pending


## 整关结束（第 29 轮只实现**胜利**；失败流程属于 E4）。
func _on_wave_finished(result: StringName) -> void:
	if debug_overlay != null:
		debug_overlay.note_click("wave %s" % String(result))
	print("[wave] finished: %s（第 %d 波，共 %d 波）" % [
		String(result),
		wave_director.current_wave_number(),
		wave_director.wave_count()])
	if result != WaveDirector.RESULT_VICTORY:
		return      # 失败由 `_on_zombie_reached_house()` 走另一条路
	_show_victory()


## **通关**（第 33 轮）：记进度 + 弹"关卡完成"界面。
##
## ⚠ 顺序有意：**先记进度（并落盘），再弹界面**。这样即使玩家在界面上直接关掉游戏，
##   存档里也已经记下"这一关通关了"（业主模型里"继续冒险会告诉玩家当前进度"就靠它）。
func _show_victory() -> void:
	var profile = ProfileManager.active()
	var summary := ""
	var has_next := false
	if profile != null and level != null:
		# ⚠ 第 58 轮：**"是不是第一次通关"要在记通关之前问** ——
		#   `record_clear()` 会把 `cleared_levels[这一关]` 置 true，之后再问就永远是 true。
		#   首次 / 重复决定发哪一份奖励（`LevelReward` 的说明：二者互斥）。
		var first_time: bool = not bool(profile.is_cleared(level.id))
		profile.record_clear(level.id, run_id)
		# ── 第 58 轮：**把关卡数据定义的通关奖励落到档案上** ──────────
		#   业主要求：*"让关卡文件去定义玩家首次通关这个关卡后可以解锁 / 获得什么东西，
		#   以及除了首次之后的每次通关这个关卡后可以解锁 / 获得什么东西。"*
		#   规则本体在 `core/progression.gd`（这里只调它并把结果打印成调试读数；
		#   将来的"解锁了什么"提示面板读同一个返回值即可）。
		var unlocked := Progression.on_level_cleared(profile, level, first_time)
		_log_unlocks(level, first_time, unlocked)
		# ── 第 54 轮：通关**教程关的最后一把** -> 解锁正式冒险关卡（含选关界面）──
		#   规则见设计文档 11.14：业主要求"直到通关教程关之前都不会解锁正式冒险关卡"。
		#   判据只有一处（`CampaignData.is_last_tutorial_level()`），与"跳过教程"
		#   （`PlayerProfile.apply_tutorial_skip()`）互为补充，两者都只写同一个字段。
		if campaign != null and campaign.is_last_tutorial_level(level.id) \
				and not profile.is_formal_adventure_unlocked():
			profile.unlock_formal_adventure()
			print("[campaign] 教程关完成：正式冒险关卡已解锁（选关界面准入）")
		ProfileManager.save_active()
	if campaign != null and level != null:
		has_next = campaign.next_of_id(level.id) != null
	if profile != null:
		summary = _victory_summary(profile)
	if game_flow_ui != null:
		game_flow_ui.show_victory(summary, has_next)
	_refresh_speed_ui()


## **把这一趟新解锁的东西打印成一行调试读数**（第 58 轮）。
##
## ⚠ 业主还没要求"解锁提示"界面，因此本轮**只有日志**：把返回的五个数组原样打出来，
##   方便业主在实机窗口里跑一关就看到"到底解锁了什么"。
##   将来做提示面板时，直接读 `Progression.on_level_cleared()` 的同一个返回值即可。
func _log_unlocks(level: Resource, first_time: bool, unlocked: Dictionary) -> void:
	var parts := PackedStringArray()
	for key in ["plants", "features", "perks", "zombies", "scenes"]:
		var items: Array = unlocked.get(key, [])
		if not items.is_empty():
			parts.append("%s=[%s]" % [key, ",".join(PackedStringArray(items))])
	if parts.is_empty():
		return
	print("[unlock] %s %s: %s" % [String(level.id),
		"首次通关" if first_time else "重复通关", " ".join(parts)])


## 通关界面那行进度摘要（"已通关 N/M 关 · 下一关：第 K 关"之类）
func _victory_summary(profile) -> String:
	if level == null:
		return ""
	var total := 1
	var index := 1
	if campaign != null:
		total = maxi(1, campaign.level_count())
		var found: int = campaign.index_of_id(level.id)
		if found >= 0:
			index = found + 1
	return tr("ui.victory.summary") % [profile.cleared_count(), total, index]


## 玩家在设置面板里改了某项设置（第 33 轮）。
##
## ⚠ 本函数只做"**立刻让这一局生效**"那一半；"落盘"由 `scenes/main.gd` 负责
##   （档案在哪只有它知道）。两者通过设置变化信号各管一头，互不依赖。
func _on_settings_changed(field: StringName) -> void:
	match field:
		SettingsPanel.FIELD_SHOW_HEALTH:
			if battle_ui != null:
				battle_ui.set_display(BattleUi.FIELD_HEALTH, GameSettings.show_health)
		SettingsPanel.FIELD_SHOW_DAMAGE:
			if battle_ui != null:
				battle_ui.set_display(BattleUi.FIELD_DAMAGE_NUMBERS,
					GameSettings.show_damage_numbers)
		SettingsPanel.FIELD_SHOW_COOLDOWN:
			if battle_ui != null:
				battle_ui.set_display(BattleUi.FIELD_CARD_COOLDOWN,
					GameSettings.show_card_cooldown)
		SettingsPanel.FIELD_ALLOW_DRAG:
			# 第 64 轮："允许拖曳操作"是**每帧现读**的（`_drag_input_allowed()`），
			# 因此这里不需要应用任何东西。唯一要做的是：**万一玩家正在拖的途中
			# 在暂停界面里把它关掉**，那个"跟踪中"的状态必须立刻作废——
			# 否则松手时还会执行一次已经禁用的拖曳落点分派。
			# ⚠ 不动"手"：业主的规则是这只关掉**拖曳**，点选照旧（还要能点起来）。
			if drag_controller != null:
				drag_controller.reset()
		SettingsPanel.FIELD_KEY_HINTS_MODE:
			# 第 64 轮：「快捷键」三态。判据是**每帧现读**的
			# （`KeyHints.visible()` / `shortcuts_enabled()`），因此这里不需要
			# 应用任何规则 —— 但**必须重画**那些画提示的控件，
			# 否则玩家改完设置、回到关卡，屏幕上的提示**原封不动**
			# （`CanvasItem` 不重画就不更新画面）。
			# ⚠ 不动"手"：这只管"提示显隐"与"快捷键有没有用"，
			#   手上拿着的东西与点选操作都不受影响。
			_refresh_key_hints()
		SettingsPanel.FIELD_GUI_SCALE:
			GameSettings.apply_gui_scale(screen_ui_layer)
			if game_flow_ui != null:
				game_flow_ui.rebuild_settings_for_scale()
		SettingsPanel.FIELD_LANGUAGE:
			# **切换语言**（第 39 轮）：唯一的切换入口（`GameSettings.set_language()`）
			# 已经由面板自己调过了（见 `ui/settings_panel.gd::_on_language_selected()`），
			# 这里只负责**重画这一局的界面**。
			# ⚠ 延迟一帧：本函数在下拉框的 `item_selected` 回调里被调到，
			#   当场重建（`queue_free()`）那一棵控件树是危险动作。
			if game_flow_ui != null:
				game_flow_ui.rebuild_settings_for_scale.call_deferred()
			# 手绘的那些（卡牌名 / 铲子 / HUD 文字）每帧或每次刷新时 `tr()`，自动跟上；
			# 两列卡槽的**位置与尺寸**不受语言影响，不必重排。
		SettingsPanel.FIELD_WORLD_ZOOM:
			GameSettings.apply_world_zoom(get_viewport())
			# ⚠ 第 40 轮：窗口尺寸是异步落定的，下一帧再按真实尺寸修正一次画布
			GameSettings.apply_world_zoom_next_frame(get_viewport())
		SettingsPanel.FIELD_WINDOW_RESOLUTION:
			GameSettings.apply_window_resolution()
			# 换分辨率会改变窗口尺寸 -> "强制 1~6 倍"的基准画布要跟着重算
			GameSettings.apply_world_zoom(get_viewport())
			GameSettings.apply_world_zoom_next_frame(get_viewport())
		SettingsPanel.FIELD_WINDOW_MODE:
			# 切换窗口模式会改变窗口尺寸 -> "强制 1~6 倍"的基准画布要跟着重算
			# （`apply_window_mode()` 内部已含窗口分辨率的应用 / 复原）
			GameSettings.apply_window_mode()
			GameSettings.apply_world_zoom(get_viewport())
			GameSettings.apply_world_zoom_next_frame(get_viewport())
		SettingsPanel.FIELD_SPEED:
			# **倍速按钮的倍速**（第 40 轮）：它只在 `Battle._effective_speed()` 里被读，
			# 下一帧的推进就会用新倍率，因此这里只需要重画右上角的按钮状态。
			_refresh_speed_ui()
		SettingsPanel.FIELD_RESET:
			# **恢复默认**（第 40 轮）：面板已经把值改回缺省了，这里重新应用一切
			# （可能同时改了界面缩放 / 画面倍数 / 窗口模式 / 语言）
			GameSettings.apply_all(screen_ui_layer, get_viewport())
			# 三个显示开关的实际状态也要跟着回到缺省（`BattleUi` 有自己的字段）
			if battle_ui != null:
				battle_ui.set_display(BattleUi.FIELD_HEALTH, GameSettings.show_health)
				battle_ui.set_display(BattleUi.FIELD_DAMAGE_NUMBERS,
					GameSettings.show_damage_numbers)
				battle_ui.set_display(BattleUi.FIELD_CARD_COOLDOWN,
					GameSettings.show_card_cooldown)
			_refresh_speed_ui()
			if game_flow_ui != null:
				game_flow_ui.rebuild_settings_for_scale.call_deferred()
		_:
			pass
	# ⚠ 三个显示开关**不在这里**再发一次：`set_display()` 会发 `display_changed`，
	#   而 `_on_display_changed()` 已经把值同步进设置并转发了（那才是唯一落点）。
	#   其余字段（含第 40 轮的倍速与"恢复默认"）一律在这里转发一次 ——
	#   `scenes/main.gd` 收到之后只做一件事：**把当前设置写回玩家档案**。
	if field == SettingsPanel.FIELD_SHOW_HEALTH \
			or field == SettingsPanel.FIELD_SHOW_DAMAGE \
			or field == SettingsPanel.FIELD_SHOW_COOLDOWN:
		return
	settings_changed.emit(field)


## 任何一个生物受到一次命中 -> 报告给"命中提示"层（伤害数字 / 免疫提示）。
##
## ⚠ 第 20 轮起信号带的是**报告字典**（`core/hit_report.gd`），不是"伤害数值"：
## 因为"免疫"也要跳一个东西，而它不是数字。见 `BattleUi.report_hit()`。
func _on_creature_damaged(_creature, report: Dictionary, world_pos: Vector2) -> void:
	if battle_ui != null:
		battle_ui.report_hit(world_pos, report)


func _apply_layout() -> void:
	# 草坪位置由**实际关卡的行列数**与**当前基准画布尺寸**反推：
	#   - 行列数来自关卡（1.1：不写死），因此换 6 行地图会自动居中；
	#   - 画布尺寸在运行期可切换（F5 换分辨率预设），因此庭院锚点也要跟着变。
	# 位置与窗口大小无关，所以"草坪位置固定"这一已确认要求天然成立，也不会漂移。
	var lawn_origin := GameConstants.lawn_origin_for_current_canvas(lawn_rows, lawn_cols)
	grid_manager.configure(lawn_rows, lawn_cols, lawn_origin)
	_on_debug_mode_changed(debug_overlay.mode if debug_overlay != null else GameConstants.DEBUG_MODE_FULL)

	# 摄像机对准**庭院外框**（黄框）的中心。
	# 庭院矩形与 ui/debug_paint.gd 画的黄框出自同一个函数，因此
	# "画出来的框"与"居中的基准"不可能再对不上（见 GameConstants.yard_rect_for）。
	if camera != null:
		var lawn := Rect2(lawn_origin, grid_manager.grid.pixel_size())
		camera.position = GameConstants.yard_rect_for(lawn).get_center()

	_update_ui_zoom()

	# ⚠ 小推车的位置**必须在这里**才摆（网格刚刚 configure 完，见 MowerManager.on_layout_ready）
	if mower_manager != null:
		mower_manager.on_layout_ready()
	# 贴屏幕右下角的铲子按钮（第 32 轮）：可见范围随窗口比例变化，因此每次重排都要跟着走
	if shovel_button != null:
		shovel_button.refresh_layout()



func _update_ui_zoom() -> void:
	var viewport := get_viewport()
	var zoom: float = viewport.get_screen_transform().get_scale().x
	if zoom <= 0.0:
		zoom = 1.0
	screen_ui_layer.set_zoom(zoom)
	if debug_overlay != null:
		debug_overlay.set_zoom(zoom)
	if battle_ui != null:
		# 伤害数字画在世界坐标里，字号要按世界倍数反算才能在屏幕上大小稳定
		battle_ui.set_zoom(zoom)
	if ui_layer != null:
		ui_layer.set_zoom(zoom)
		# 世界 UI 用世界坐标摆放，因此交给它"世界 -> 视口"的变换。
		ui_layer.set_world_transform(viewport.get_canvas_transform())


func _canvas_size() -> Vector2:
	return get_viewport().get_visible_rect().size


## 鼠标点击草坪 -> 种植；右键 -> 取消选中；数字键 -> 快速选卡（第 19 轮新增后两者）。
##
## 第 13 轮起，这个点击不再是"调试用的占用开关"：它走真正的种植流程
## （gameplay/battle/planting.gd），种的是**卡槽里当前选中的那一株**
## （ui/seed_pack.gd）。点卡牌本身由卡槽自己处理（它盖在屏幕 UI 上）。
## **界面与快捷键的统一入口**（第 31 轮的 UI 优先处理）。
##
## 返回 true = 这次输入已经被界面吃掉，`_input()` 不应再往下处理。
##
## ── 优先级（业主："暂停具有最高的优先级"）────────────────────
##   1. **暂停 / 失败界面**（它是模态的）：进度条上的按钮 -> 然后任何点击都被它吃掉；
##      键盘上 `ESC` / 空格 = 继续游戏（失败界面上不响应，那一局已经结束）。
##   2. **倍率快捷键**：`S` 慢动作、`V` 加速。
##      ⚠ 它们只**切换状态**，暂停时也允许按（按下去只是记下来，恢复后生效）。
##   3. **右上角三个按钮**的点击。
##
## ── 为什么键盘不放在 `_unhandled_input` ─────────────────────
##   本工程的卡槽（`ui/seed_pack.gd`）是 Control，只有拿到焦点才收键盘；
##   而 `Battle._input()` 在最外层，只要窗口有焦点就能收到 —— 快捷键必须放在这里
##   才不会被"谁恰好有焦点"影响（第 19 轮的数字键选卡也是同一个理由）。
func _handle_ui_input(event: InputEvent) -> bool:
	# ⚠ **第 53 轮**：覆盖式图鉴开着时，本函数一个事件都不吃（见 `_almanac_overlay_open()`）
	if _almanac_overlay_open():
		return false
	# ⚠ **第 32 轮的一条硬要求**：把视口**先取下来**再用，而且每次用之前判空。
	#
	#   业主实测到的**闪退**就是这一处：按"重玩本关"时
	#   `game_flow_ui.handle_click()` -> `restart_level()` -> `reload_current_scene()`
	#   会在**调用的那一瞬间**把当前场景从根节点上摘下来，于是紧接着的
	#   `get_viewport()` 返回 **null**，`null.set_input_as_handled()` 报
	#   "Cannot call method 'set_input_as_handled' on a null value" 并让游戏退出。
	#
	#   现在有**两层**保护：
	#     ① 重玩不再重新载入场景（见 `restart_requested` 信号），因此这条路上
	#        视口不会再消失；
	#     ② 这里仍然逐次判空 —— "拿到的引用可能已经被摘下来"是这个引擎里
	#        真实存在的状态，任何一处忘记判空都会变成一次闪退。
	var viewport := get_viewport()

	# ── 1) 模态界面优先 ────────────────────────────────────────
	if game_flow_ui != null and game_flow_ui.is_blocking():
		if event is InputEventMouseButton:
			# ⚠ 第 33 轮：**要看是什么状态**。
			#   失败 / 通关两屏是手绘按钮 -> 事件交给 `handle_click()` 并吃掉；
			#   暂停那一屏里面是**真控件**（滑块/下拉/开关）-> 必须让 GUI 系统去派发，
			#   否则先把事件标记成"已处理"，控件就永远收不到点击。
			#   （两种情况都不会漏到草坪：模态界面与设置面板都是全屏的
			#     `MOUSE_FILTER_STOP` 控件，点在空白处会被它们吃掉。）
			if not game_flow_ui.consumes_mouse():
				return false
			var flow_click := event as InputEventMouseButton
			if flow_click.pressed:
				game_flow_ui.handle_click(flow_click.position)
				# ⚠ 这一行**必须**重新判空（它可能在 `handle_click()` 里被摘掉）
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return true
			return false
		if event is InputEventMouseMotion:
			if not game_flow_ui.consumes_mouse():
				return false
			game_flow_ui.handle_motion((event as InputEventMouseMotion).position)
			return true
		if event is InputEventKey:
			var flow_key := event as InputEventKey
			if !flow_key.pressed || flow_key.echo:
				return true
			if flow_key.physical_keycode == KEY_ESCAPE \
					|| flow_key.physical_keycode == KEY_SPACE:
				toggle_pause()
				if viewport != null:
					viewport.set_input_as_handled()
				return true
			# 其它键在模态界面里一律不往下传
			return true

	# ── 2) 倍率快捷键、铲子与叶绿素的快捷键 ────────────────────
	#
	# ⚠ **第 64 轮：这一整段受"快捷键三态"控制**。
	#   设置 -> 辅助功能 -> 「快捷键」-> 选"隐藏且禁用"时，
	#   `S` / `V` / `D` / `F` **全部不响应**（`ESC` / 空格**不受影响** ——
	#   那是"暂停"，不是快捷键；而且没有键盘就没法暂停了）。
	#   "隐藏但启用"这一档则**照常响应**，只是屏幕上不画提示。
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed && !key_event.echo:
			match key_event.physical_keycode:
				KEY_S:
					if not _shortcuts_enabled():
						return false
					toggle_slow_motion()
					if viewport != null:
						viewport.set_input_as_handled()
					return true
				KEY_V:
					if not _shortcuts_enabled():
						return false
					toggle_fast_forward()
					if viewport != null:
						viewport.set_input_as_handled()
					return true
				KEY_D:
					# 第 32 轮：`D` = 铲子（与点右下角按钮同一条路，见 `_on_shovel_action`）
					if not _shortcuts_enabled():
						return false
					toggle_shovel()
					if viewport != null:
						viewport.set_input_as_handled()
					return true
				KEY_F:
					# 第 34 轮：`F` = 叶绿素（`D` 已经给了铲子；与点叶绿素那行 HUD 同一条路）。
					# `F` 在 Godot 里没有别的含义（F1/F5/F9/F10/F11 都被调试叠层用掉了）。
					if not _shortcuts_enabled():
						return false
					toggle_plant_food()
					if viewport != null:
						viewport.set_input_as_handled()
					return true
				KEY_ESCAPE, KEY_SPACE:
					# ⚠ **暂停不受"快捷键禁用"影响**（见上面那段注释的理由）。
					toggle_pause()
					if viewport != null:
						viewport.set_input_as_handled()
					return true

	# ── 3) 右上角三个按钮 + 右下角的铲子按钮 + 右侧的叶绿素 ───────
	#
	# ⚠ **第 42 轮**：关卡开始之前的流程期间**只留暂停按钮** ——
	#   慢动作 / 加速 / 铲子 / 叶绿素在演出与选卡期间都不该被点到
	#   （业主："整个画面的所有按钮（暂停按钮和查看草坪按钮除外）全部也暂时消失"）。
	#   这几个按钮此刻本来就 `visible = false`（`_hide_combat_ui()` 藏了），
	#   但 `handle_click()` 只判矩形、不判可见性，因此这里必须显式挡一道。
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		# ⚠ 第 35 轮：**这些按钮只认左键**。两个原因：
		#   1. 中键在第 35 轮有了自己的活儿（直接喂叶绿素），不能被"点到哪一行就选中它"截胡；
		#   2. 业主第 19 轮那条规则是"鼠标右击游戏内的**任意位置**取消选中" ——
		#      右击按钮时本来就该取消选中，而不是顺手把暂停键按了。
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if speed_controls != null and speed_controls.handle_click(mouse_event.position):
				if viewport != null:
					viewport.set_input_as_handled()
				return true
			if prebattle_active():
				# 演出 / 选卡期间除了暂停，别的按钮都不响应（它们也看不见）
				# ⚠⚠ **第 64 轮修正**：这道闸门原来写在**铲子之前**，
				#   于是**漏掉了它后面那行叶绿素 HUD** —— 业主实测
				#   *"选卡界面中，奇兵植物页上面的叶绿素图标应当暂时不能被点击"*。
				#   现在把闸门提到**三个按钮的最前面**，语义回到第 42 轮注释的原意
				#   （"除了暂停，别的按钮都不响应"）。
				#   ⚠ 真正的闸门仍在 `toggle_plant_food()` 里（第 64 轮）——
				#   这里只是让这次点击**别被吃掉**，于是它继续往"点草坪"那条路走，
				#   那条路对选卡界面本来也不做任何事。
				return false
			if shovel_button != null and shovel_button.handle_click(mouse_event.position):
				if viewport != null:
					viewport.set_input_as_handled()
				return true
			# 第 34 轮：叶绿素那一行 HUD 也是"一个可点选中的工具"
			# ⚠ 第 64 轮：`toggle_plant_food()` 里另有**唯一闸门**
			#   （选卡界面完全不可用），这里是第二道，只为不让点击被白白吃掉。
			if plant_food_hud != null and plant_food_hud.handle_click(mouse_event.position):
				toggle_plant_food()
				if viewport != null:
					viewport.set_input_as_handled()
				return true
	return false


## **选卡界面的覆盖式图鉴开着吗**（第 53 轮）。
##
## ── 为什么战斗层要问这件事 ──────────────────────────────────
##   `Battle._input()` 跑在 GUI 派发**之前**。覆盖式图鉴是挂在屏幕 UI 层上的
##   整屏 `MOUSE_FILTER_STOP` 控件，键鼠本来该由它处理；但本函数先一步把
##   `ESC` / 空格当成"暂停"并 `set_input_as_handled()`，第 53 轮独立验收实测
##   因此图鉴**关不掉**（点关闭被 0×0 尺寸挡住、ESC 打开暂停菜单、再 ESC 回到图鉴）。
##   现在图鉴开着时：`_input()` 直接 return，事件原样交给最上层 GUI。
##
## `level_intro` 是覆盖层的唯一负责人（见 `level_intro.gd::is_almanac_open()`），
## 这里只问一句，不自己记状态。
func _almanac_overlay_open() -> bool:
	if level_intro == null or not is_instance_valid(level_intro):
		return false
	if not level_intro.has_method("is_almanac_open"):
		return false
	return bool(level_intro.is_almanac_open())


func _input(event: InputEvent) -> void:
	# ── 第 64 轮：指针位置跟踪（**最前面**，任何分支都不会跳过它）──────
	#
	# 业主要求预览"跟随玩家的鼠标/手指"，而且**点选与拖曳都要跟**。
	# 因此这里只做一件事：把"指针在哪、现在有没有鼠标/手指"推给
	# `ui/hand_preview.gd`。它不判断要不要拖曳，也不吃掉任何事件。
	#
	#⚠ `present` 的口径就是业主那句"预览始终只在玩家有鼠标或者手指接触
	#   屏幕期间显示"：
	#   · **鼠标**移动 / 按键 -> `true`（电脑上有鼠标就是一直有）；
	#   · **手指**只有 `InputEventScreenTouch` 按下与 `InputEventScreenDrag`
	#     期间才`true`，松开立刻回到 `false`。
	#   ⚠ 必须在**所有 early return 之前**：暂停界面、图鉴、开场动画期间
	#     手上可能还拿着东西，预览也该跟着走。
	_track_pointer(event)

	# ── 0) 开场动画期间：点屏幕**任意位置** = 跳过动画（第 32 轮修好）──────
	#
	# 业主第 31 轮把"跳过开场动画"改成鼠标点击；第 32 轮实测发现**点不动**：
	# 那次点击先被本函数的"点草坪"那条路处理掉并 `set_input_as_handled()`，
	# 于是 `ReadySetPlant._unhandled_input()` 永远收不到它（动画照旧播完，
	# 只是玩家已经能操作了）。
	#
	# 因此跳过必须放在**最前面**，而且**只认鼠标**（空格 / ESC 仍然是暂停）。
	# 这一次点击**只**用来跳过：不种植物、不取消选卡（动画期间游戏还没正式开始）。
	if _skip_ready_animation_if_playing(event):
		return

	# ── 第 53 轮：覆盖式图鉴开着时，键鼠全部让给最上层的图鉴 ─────────
	#   （不能只让 `_handle_ui_input()` 放行：本函数后面还有中键喂叶绿素、草坪点击
	#     等分支，它们会"穿透"到图鉴背后。）
	if _almanac_overlay_open():
		return

	# ── 第 64 轮：拖曳操作（**必须在 `_handle_ui_input()` 之前**）──────
	#
	# ⚠ 顺序是硬要求：按下铲子按钮 / 叶绿素 HUD 时，`_handle_ui_input()` 会
	#   立刻把它们"选中"。若拖曳排在它后面，这一次按下就**同时**被两条路看到，
	#   于是"拖铲子"永远拿不到起点。因此拖曳先问"按下是否落在合法来源上"，
	#   落在上面就**自己走完整个手势**（按下 -> 移动 -> 松手）并吃掉事件。
	#
	# ⚠ 它只拦"落在合法来源上"的按下。点草坪、点空白、点右上角按钮
	#   一律返回 false，原样交给下面既有的路径 —— 点选操作一行未改。
	if _handle_drag_input(event):
		return

	# ── 第 31 轮：暂停 / 失败 / 倍率按钮优先，而且暂停时**封锁一切游戏内输入** ──
	if _handle_ui_input(event):
		return
	if game_flow_ui != null and game_flow_ui.is_blocking():
		# 界面开着时草坪不收任何操作（业主："期间玩家不能进行操作"）
		return

	# ── 中键：**直接**给鼠标下那一格喂叶绿素（第 35 轮业主新增）──────
	#
	# 业主：*"玩家可以通过按下鼠标滚轮（鼠标中键）的方式来直接给一格植物来应用叶绿素。"*
	#
	# "直接"的含义是**不经过手**：不必先选中叶绿素，也不必收起手里正拿着的东西。
	# 因此它与左键那条路（`hand.is_plant_food()`）是**两条入口、同一套规则**：
	# 两边都调 `_feed_plant_food()`，能不能喂由规则层（`Planting.feed_plant_food()`）说了算。
	#
	# ⚠ 三条有意的规矩：
	#   1. **中键不改变手里的东西**（既不选中、也不取消）—— 它是一次瞬时动作，
	#      而"点击不合法区域 / 右击取消选择"是**左键与右键**的规矩（第 19 / 34 轮）；
	#   2. 点不到草坪时什么都不做（只在调试读数里记一笔），**不**当作"取消选择"；
	#   3. 暂停 / 失败 / 通关界面开着时无效 —— 上面那道 `is_blocking()` 已经挡住了。
	if event is InputEventMouseButton:
		var mid_event := event as InputEventMouseButton
		if mid_event.pressed and mid_event.button_index == MOUSE_BUTTON_MIDDLE:
			var mid_world := _event_world_position(mid_event)
			var mid_cell: Vector2i = grid_manager.grid.world_to_cell(mid_world)
			if mid_cell.x < 0:
				if debug_overlay != null:
					debug_overlay.note_click("middle missed world(%.0f,%.0f)"
						% [mid_world.x, mid_world.y])
			else:
				_feed_plant_food(mid_cell, "middle")
			get_viewport().set_input_as_handled()
			return

	# ── 数字键选卡（第 19 轮业主新增）──────────────────────────────
	# 业主："按下数字键（大键盘和小键盘都可以）就可以快速选取对应的植物
	# （按 1 就选第一个植物，按 2 就选第二个植物）。按下数字键的行为被预期为
	# 和点击是一致的，也就是说无论通过点击还是按键，都可以正常选择或取消选择植物。"
	#
	# 因此这里**直接调卡槽的同一个入口** `select_by_number()` —— 与点击共用
	# "规则相同"那条路径（可用性校验、再次按下即取消），不另写一套判断。
	#
	# ⚠ 放在 `Battle._input` 而不是卡槽自己：卡槽是 Control，只有拿到焦点时才收键盘；
	#   而 `Battle._input` 在场景树更外层、只要窗口有焦点就能收到。
	#   注意大键盘与小键盘都要支持（业主明确要求）。
	#
	# ⚠ **第 42 轮**：关卡开始之前的流程期间（演出 / 选卡）不处理数字键 ——
	#   那时两列卡槽是空的（卡组要等玩家确认之后才建）。
	#
	# ⚠ **第 64 轮**：这一段也受"快捷键三态"控制 ——
	#   选"隐藏且禁用"时，数字键与字母键**都不再选卡**。
	#   （`ESC` / 空格不在这一段里，暂停不受影响。）
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and not prebattle_active():
			if not _shortcuts_enabled():
				return
			var slot := _number_key_slot(key_event.physical_keycode)
			if slot > 0 and seed_pack != null:
				seed_pack.select_by_number(slot)
				get_viewport().set_input_as_handled()
				return
			# ⚠ 第 59 轮：**字母键**（奇兵植物的 `Q W E R T …`）。
			#   与数字键**同一套**（都调卡槽的 `select_by_letter()`），
			#   键位表在 `core/key_hints.gd`（与画在卡上的提示**同一份**）。
			var letter_slot := _letter_key_slot(key_event.physical_keycode)
			if letter_slot > 0 and special_pack != null:
				special_pack.select_by_letter(letter_slot)
				get_viewport().set_input_as_handled()
		return

	# ── **第 42 轮**：关卡开始之前的流程期间的鼠标 ────────────────
	#
	# 那段期间屏幕上的一切都由三样东西处理：
	#   · **选卡界面**（`ui/seed_select_panel.gd`，它是 `MOUSE_FILTER_STOP` 的
	#     `Control`，自己收得到点击）；
	#   · **右上角那一个暂停按钮**（`ui/speed_controls.gd`，由上面的
	#     `_handle_ui_input()` 处理）；
	#   · **"预览战场"按钮**（第 43 轮续：它与暂停按钮并排，住在 `level_intro` 里，
	#     因为它管的是"关卡开始之前的流程"，见 `_intro_screen_click()`）。
	# 因此这里只在"开场演出还没进选卡界面"时接一次点击 = 跳过演出；
	# 其余一律不碰（否则会把"点草坪"那套逻辑套到演出上）。
	if prebattle_active():
		if event is InputEventMouseButton:
			var intro_click := event as InputEventMouseButton
			if intro_click.pressed and intro_click.button_index == MOUSE_BUTTON_LEFT:
				# ① 先问"预览战场"那个按钮（它只在选卡阶段可见，因此"跳过演出"
				#    永远不会被它截胡）
				if _intro_screen_click(intro_click.position):
					var button_viewport := get_viewport()
					if button_viewport != null:
						button_viewport.set_input_as_handled()
					return
				# ② 演出期间点屏幕任意位置 = 跳过演出
				if level_intro != null and level_intro.has_method("is_selecting") \
						and not level_intro.is_selecting():
					level_intro.skip()
					var intro_viewport := get_viewport()
					if intro_viewport != null:
						intro_viewport.set_input_as_handled()
		return

	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed:
		return

	# ── 右键取消选中（第 19 轮业主新增）──────────────────────────
	# 业主："鼠标右击游戏内的任意位置，那么当前的植物卡会被取消选中。"
	# "任意位置"= 不做草坪命中判定，收到就取消。
	#
	# ⚠ 第 34 轮起这句话对**手**里的任何东西都成立（业主第 34 轮的设计原则：
	#   "玩家总是可以通过点击一个不合法区域或点鼠标右键来取消选择"），
	#   因此这里只调一次 `hand.clear()`，卡 / 铲子 / 叶绿素一起收起来。
	if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		_clear_hand()
		if debug_overlay != null:
			debug_overlay.note_click("right-click -> deselect")
		get_viewport().set_input_as_handled()
		return

	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	var world_pos := _event_world_position(mouse_event)
	# 地格坐标 (x, y)：左上角 (0,0)，x 向右增加，y 向下增加（见 core/grid.gd）。
	# 点不中草坪时 world_to_cell() 返回 INVALID_CELL = (-1,-1)。
	var cell: Vector2i = grid_manager.grid.world_to_cell(world_pos)
	# 无论是否点中草坪，都在读数里记一笔：用于确认"程序有没有收到点击"。
	if debug_overlay != null:
		if cell.x < 0:
			debug_overlay.note_click("missed  world(%.0f,%.0f)" % [world_pos.x, world_pos.y])
		else:
			debug_overlay.note_click("cell(%d,%d)" % [cell.x, cell.y])
	if cell.x < 0:
		# 业主："点击一个不合法区域……可以取消选择"（点草坪外面也算）。
		# 第 34 轮起它对**手里的一切**成立，因此这里不再逐个工具判断。
		_clear_hand()
		return
	# ── 按"手里拿着什么"分派这次点击（第 34 轮把三条路并排放在这里）──
	#
	# 第 32 轮这里是一个 `if shovel_selected / else 卡槽` 的二分；第 34 轮多了叶绿素，
	# 于是改成按 `hand.kind` 分派 —— 加第四种工具时只多一个分支，不会互相遮挡。
	if hand != null and hand.is_shovel():
		_use_shovel(cell)
		get_viewport().set_input_as_handled()
		return
	if hand != null and hand.is_plant_food():
		_use_plant_food(cell)
		get_viewport().set_input_as_handled()
		return
	# 选中的卡槽 -> 种植（不可用时卡槽自己会记录失败原因）。
	# ⚠ 第 34 轮有两列卡槽，因此先按"手里的全局卡槽序号"找出**拥有这张卡的那一列**。
	var pack = _planting_pack_for(hand.card_slot) if hand != null and hand.is_card() else null
	if pack != null:
		pack.try_plant(cell)
	get_viewport().set_input_as_handled()


## ────────────────────────────────────────────────────────────────
## 第 64 轮：拖曳操作
## ────────────────────────────────────────────────────────────────
##
## 本节把一次"按住 -> 拖 -> 松手"完整走完，返回"这次事件要不要吃掉"。
##
## ── 三种手势怎么分 ────────────────────────────────────────────
##   | 手势 | 谁处理 |
##   |---|---|
##   | 按下**卡/ 铲子 / 叶绿素** | 本节（`_handle_drag_input`）|
##   | 按下之后**移动超过阈值** | 本节 -> 进入拖曳态 |
##   | 松手 | 本节 -> 落点分派（拖曳）或补做"拿起"（点选）|
##   | 按下**别的地方**（草坪 / 空白 / 右上角按钮） | 返回 false，原样交给既有路径 |
##
## ── 为什么要一个移动阈值（业主在澄清时亲自选的方案）────────────
## 卡槽是 `Control`，它自己的 `_gui_input()` 在**左键按下**那一刻就"选中卡牌"
## （`ui/seed_pack.gd::_on_card_clicked()`）。若拖曳也在同一刻动手，
## "再点一次同一张卡 = 取消选中"（第 19 轮）就会被拖曳搅乱。
## 有了阈值：没超过位移就仍按点选处理，超过才接管 —— 两条手势互不重叠。
##
## ── 与"手"的关系：**只读 Hand，从不写它** ─────────────────────
## "拿起"仍然调卡槽自己的 `press_card()`（= `_on_card_clicked()`）、
## `toggle_shovel()`、`toggle_plant_food()` —— 与点击**同一条路**，
## 因此"什么不能拿"（阳光不够 / 冷却中 / 没解锁 / 叶绿素为0）
## 这些规则一个字都不重复实现，也不可能出现两套判断。
##
## ── 拖到不合法的目的地 / 屏幕外 ────────────────────────────────
## 业主要求：*"走相同的逻辑（该提示玩家为什么操作失败就提示玩家，
## 不该提示就不提示；无论是否提示，让玩家的'手'把这个东西'放回去'）"*，
## 并在澄清时选了**"一律放回+ 同点选提示"**。
## 因此落点分派**之后无条件 `_clear_hand()`** ——
## 即使"种植物失败时卡牌保持选中"（第 23 轮）也照样放回。
## 点选那条路一个字未改，仍然保留第 23 轮的行为。
func _handle_drag_input(event: InputEvent) -> bool:
	if not _drag_input_allowed():
		# ⚠ 不允许拖曳时**必须把跟踪状态作废**：玩家可能是在暂停界面里
		#   才把开关关掉的（`_on_settings_changed()` 只处理"正在拖的途中"，
		#   而这里覆盖的是"按下之后、暂停之后才关掉"这一种）。
		#   不作废的话，恢复游戏后第一次松手会执行一次已经禁用的落点分派。
		if drag_controller != null:
			drag_controller.reset()
		return false
	# 已经有一次按下在跟踪中 -> 只处理移动与松手
	if drag_controller != null and drag_controller.is_tracking():
		return _drag_continue(event)
	return _drag_begin(event)


## **这一局允许拖曳吗**（设置 -> 辅助功能 -> 「允许拖曳操作」，缺省开）。
##
## ⚠ 关掉之后本节**整个不参与**：按下卡槽仍然走`Control._gui_input()`
##   的点选路径，"点选拿起 -> 点目的地"完全不受影响（业主：
##   *"玩家可以将其关闭，从而禁用拖曳操作，只能使用点选操作"*）。
func _drag_input_allowed() -> bool:
	if not GameSettings.allow_drag_operations:
		return false
	# 与"点草坪"同一条边界：局前流程（演出 / 选卡）期间不参与
	# （那时"点卡"是从名单里拿掉，不是拿起，见 `prebattle_edit`）。
	if prebattle_active():
		return false
	#⚠ **暂停 / 失败界面开着时也不参与**。这一条必须自己判：
	#   拖曳这一节排在 `_handle_ui_input()` **之前**（见 `_input()` 里的注释），
	#   因此那一句"模态界面优先"已经来不及挡它了 —— 由这里补上同一条判据。
	if game_flow_ui != null and game_flow_ui.is_blocking():
		return false
	return true


## **一次按下的开始**。返回是否吃掉了这次事件。
func _drag_begin(event: InputEvent) -> bool:
	var down := _drag_pointer_down(event)
	if down.is_empty():
		return false
	var screen_pos: Vector2 = down[0]
	var hit := _drag_source_at(screen_pos)
	var kind := int(hit[0])
	if kind == DragController.SOURCE_NONE:
		return false
	var pack = hit[1]
	var index := int(hit[2])
	# ⚠ 手里**已经**拿着这一个时，这一次按下什么都不做，把"拿起 / 取消"
	#   推迟到松手。否则"点选拿起之后再按住它拖"会在按下那一刻先把它取消掉。
	var already_held := _drag_source_already_held(kind, pack, index)
	drag_controller.begin(screen_pos, kind, pack, index, already_held)
	if not already_held:
		# ⚠ 立刻"拿起"（与点击同一个入口）：这样**不移动就松手**与
		#   **点一下**完全等价，而按住开始拖时手上已经有东西可拖。
		_drag_toggle_source(kind, pack, index)
	# ⚠ 指针状态由 `_input()` 开头的 `_track_pointer()` 统一推（它在任何分支之前），
	#   因此这里**不需要**再推一次 —— 两处各推一次会让"手指松开"被覆盖回 true。
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()
	return true


## **移动与松手**。返回是否吃掉了这次事件。
##
## ⚠ 这里**不**再调`_sync_hand_preview()`：指针状态已经由 `_input()` 最前面的
##   `_track_pointer()` 推过一次了（且那一次对"手指松开"是权威的）。
func _drag_continue(event: InputEvent) -> bool:
	if event is InputEventScreenDrag:
		drag_controller.update_motion((event as InputEventScreenDrag).position)
		return true
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			return true
		_finish_drag(touch.position)
		return true
	if event is InputEventMouseMotion:
		drag_controller.update_motion((event as InputEventMouseMotion).position)
		return true
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			# 右键 / 中键在拖曳途中：**作废这次跟踪**，然后放行。
			# ⚠ 放行的理由与既有一致：右键是"取消选中"（第 19 轮）、
			#   中键是"直接喂叶绿素"（第 35 轮），它们在拖曳途中仍然要能用。
			#   而"跟踪中"必须作废 —— 否则下一次左键松开会拿一个已经被
			#   右键取消掉的手去执行落点分派。
			drag_controller.reset()
			return false
		if mouse_button.pressed:
			return true
		_finish_drag(mouse_button.position)
		return true
	return false


## **松手**：把这次手势结算掉。
##
## 两种结局（详见 `drag_controller.gd` 的 `release()`）：
##   * `dragging = true`  -> 一次拖曳：按落点分派，然后**一律放回**；
##   * `dragging = false` -> 一次普通点选：把推迟的"拿起 / 取消"补做掉。
func _finish_drag(screen_pos: Vector2) -> void:
	if drag_controller == null:
		return
	var result := drag_controller.release(screen_pos)
	var kind := int(result["kind"])
	var pack = result["pack"]
	var index := int(result["index"])
	if not bool(result["dragging"]):
		# 一次点选：补做"拿起"（或"再点一次 = 取消"）。
		#⚠ 这一句与点击那条路**同一个入口**，因此可用性校验与提示完全一致。
		if bool(result["deferred_toggle"]):
			_drag_toggle_source(kind, pack, index)
		return
	# 一次拖曳：落点分派
	#
	# ⚠ **先确认"手上真的有这个来源"**：按下时`_drag_toggle_source()` 可能
	#   拿不起来（卡在冷却 / 阳光不够 / 叶绿素为 0 —— 那时它只显示一句原因，
	#   与点击完全一致）。这种"按了但没拿起来"的情况**不能**去执行落点分派，
	#   否则`try_plant()` 会报"没有选中任何植物卡"这种**与玩家操作无关**的提示。
	#   静默返回即可 —— 该提示在按下那一下已经给过了。
	if not _drag_source_already_held(kind, pack, index):
		if debug_overlay != null:
			debug_overlay.note_click("drag drop skipped (not held)")
		return
	# ⚠ **显式标注 `Vector2i`**（不要用 `:=`）：`grid_manager` 是无类型成员
	#   （`var grid_manager = null`），因此 `grid_manager.grid.world_to_cell()`
	#   的返回值是 **Variant**，`:=` 无法推断类型 —— Godot 会报
	#   *"Cannot infer the type of "cell" variable because the value doesn't
	#   have a set type."*（第 64 轮真踩过）。
	#   本文件里另外两处同样的调用（`_mid_cell` / 点草坪那处）也是这么写的。
	var cell: Vector2i = grid_manager.grid.world_to_cell(
		get_viewport().get_canvas_transform().affine_inverse() * screen_pos)
	if debug_overlay != null:
		debug_overlay.note_click("drag drop kind=%d cell(%d,%d)" % [
			kind, cell.x, cell.y])
	if cell.x < 0:
		# 拖到了屏幕外 / 草坪外：**不提示**（点选时点草坪外也不提示），
		# 但手必须把东西放回去。
		_clear_hand()
		return
	_drag_apply_at_cell(kind, pack, cell)
	# ⚠ 业主裁定："无论是否提示，让玩家的'手'把这个东西'放回去'"——
	#   这一句是拖曳与点选**唯一**的行为差异（点选时种失败会保持选中，见第 23 轮）。
	_clear_hand()


## **把拖到的那一格交给与点击完全相同的三条路**。
##
## ⚠ 这里按"拖的是哪一个来源"分派（而不是"手上拿着什么"）：
##   两者在拖曳开始时必然一致（`_drag_source_already_held()` 保证了
##   拿着的就是拖的那个），但用来源更直白，也让"拖到不合法格"时
##   提示的来源与玩家按住的那个一致。
func _drag_apply_at_cell(kind: int, pack, cell: Vector2i) -> void:
	match kind:
		DragController.SOURCE_SHOVEL:
			_use_shovel(cell)
		DragController.SOURCE_PLANT_FOOD:
			_use_plant_food(cell)
		DragController.SOURCE_CARD:
			if pack != null and is_instance_valid(pack):
				pack.try_plant(cell)


## **按下时手上是不是已经拿着这一个**（是的话，推迟"拿起/ 取消"到松手）。
func _drag_source_already_held(kind: int, pack, index: int) -> bool:
	if hand == null:
		return false
	match kind:
		DragController.SOURCE_CARD:
			if pack == null:
				return false
			return hand.is_card() and hand.card_slot == pack.global_slot(index)
		DragController.SOURCE_SHOVEL:
			return hand.is_shovel()
		DragController.SOURCE_PLANT_FOOD:
			return hand.is_plant_food()
	return false


## **补做一次"拿起 / 取消"**（推迟到松手的那一步，与点击同一个入口）。
func _drag_toggle_source(kind: int, pack, index: int) -> void:
	match kind:
		DragController.SOURCE_CARD:
			if pack != null:
				pack.press_card(index)
		DragController.SOURCE_SHOVEL:
			toggle_shovel()
		DragController.SOURCE_PLANT_FOOD:
			toggle_plant_food()


## **这次按下落在哪个"可以拖起来的东西"上**。
##
## 返回 `[kind, pack, index]`；`kind = SOURCE_NONE` = 没命中
## （于是这次按下不归拖曳管，原样交给既有点选路径）。
##
## ⚠ 三处命中判定都问**屏幕（虚拟画布）坐标**，与 `_input()` 收到的事件同一套：
##   · 卡槽：`ui/seed_pack.gd::card_index_at_screen()`（两列都问，
##     因此**常规植物卡与奇兵植物卡都能拖**，业主要求两者都包括在内）；
##   · 铲子：`ui/shovel_button.gd::button_rect()`；
##   · 叶绿素：`ui/plant_food_hud.gd::row_rect()`。
##
## ⚠ **顺序**：先问三个 UI 元素，再问草坪。卡槽与按钮都贴在屏幕边缘、
##   在草坪格之外，因此它们与"点草坪"在坐标上天然不重叠。
func _drag_source_at(screen_pos: Vector2) -> Array:
	if shovel_button != null and shovel_button.button_rect().has_point(screen_pos):
		return [DragController.SOURCE_SHOVEL, null, -1]
	if plant_food_hud != null and plant_food_hud.row_rect().has_point(screen_pos):
		return [DragController.SOURCE_PLANT_FOOD, null, -1]
	for pack in seed_packs:
		if pack == null or not is_instance_valid(pack):
			continue
		var index: int = pack.card_index_at_screen(screen_pos)
		if index >= 0:
			return [DragController.SOURCE_CARD, pack, index]
	return [DragController.SOURCE_NONE, null, -1]


## **这次事件是不是"按下"**（鼠标左键或手指触屏）。
##
## 返回 `[屏幕坐标]`（不是按下的那一类事件时返回空数组）。
##
## ⚠ **为什么用数组而不是"把坐标写进参数"**：`Vector2` 是值类型，
##   GDScript 的参数**按值传递** —— 写进参数里的坐标不会回到调用方。
##   （第一版就是这么写的，于是落点恒为 (0,0)。）
##
## ⚠ **只认左键与触屏**（与 `_handle_ui_input()` 同一套口径）：
##   右键是"取消选中"（第 19 轮）、中键是"直接喂叶绿素"（第 35 轮），
##   它们都不是拖曳的起点。
func _drag_pointer_down(event: InputEvent) -> Array:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		return [touch.position] if touch.pressed else []
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if not mouse_button.pressed or mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return []
		return [mouse_button.position]
	return []


## **把指针位置 / 有无鼠标或手指推给预览**（`ui/hand_preview.gd`）。
##
## 只读事件、不改状态、不吃掉事件 —— 它必须能在 `_input()` 的**任何**位置
## 调用（包括那些 early return 之前），因此与拖曳状态机**完全无关**：
## 玩家用**点选**方式操作时，预览同样跟着鼠标走。
func _track_pointer(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_sync_hand_preview((event as InputEventMouseMotion).position, true)
		return
	if event is InputEventMouseButton:
		# 鼠标一直都在屏上，因此"有鼠标"这件事只要动过就是 true。
		#⚠ 按下与松开都算"动过"：玩家第一次操作就是一次点击，
		#   那一次点击之后手上就有东西了，预览必须立刻能画出来。
		_sync_hand_preview((event as InputEventMouseButton).position, true)
		return
	if event is InputEventScreenDrag:
		_sync_hand_preview((event as InputEventScreenDrag).position, true)
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		# ⚠ 手指**松开**时 `present = false`：业主要求触屏设备上
		#   "仅在手指与屏幕保持接触期间展示预览"。
		_sync_hand_preview(touch.position, touch.pressed)


## **把指针状态推给预览**（`ui/hand_preview.gd` 只读"手"，这里只报"指针在哪、
## 有没有鼠标 / 手指"）。
##
##⚠ `present` 的含义就是业主那句"预览始终只在玩家有鼠标或者手指接触屏幕
##   期间显示"：电脑上有鼠标 = 恒为 true；手机上只有手指按着的那一段为 true。
func _sync_hand_preview(screen_pos: Vector2, present: bool) -> void:
	_pointer_screen_pos = screen_pos
	_pointer_present = present
	if hand_preview != null and is_instance_valid(hand_preview):
		hand_preview.set_pointer(screen_pos, present)


## 开场动画还在播吗？是的话，鼠标按下 = 跳过它并吃掉这次输入。返回是否吃掉了。
##
## ⚠ **必须在 `_input()` 的最前面**（理由见那里的注释）：慢一步就会被"点草坪"
##   那条路的 `set_input_as_handled()` 截胡，动画就永远不会被跳过 —— 那正是
##   业主第 32 轮报的现象（"点击鼠标可以不让这个动画卡住玩家操作，但是
##   ready set plant 动画本身依然正常播放，没有被跳过"）。
func _skip_ready_animation_if_playing(event: InputEvent) -> bool:
	if ready_set_plant == null or not ready_set_plant.is_playing():
		return false
	if not (event is InputEventMouseButton):
		return false
	if not (event as InputEventMouseButton).pressed:
		return false
	ready_set_plant.skip()
	if debug_overlay != null:
		debug_overlay.note_click("skip ready-set-plant")
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()
	return true


## **快捷键还有没有用**（第 64 轮：设置 -> 辅助功能 -> 「快捷键」）。
##
## 唯一判据在 `core/key_hints.gd::shortcuts_enabled()`（那里是三态的**唯一出处**）。
## 三态 = 显示且启用（缺省）/ 隐藏但启用 / 隐藏且禁用。
##
## ⚠ **"隐藏但启用"这一档返回 true** —— 提示不画，但键照常能用。
## ⚠ **暂停（`ESC` / 空格）不受它管** —— 那是"暂停"，不是快捷键；
##   而且没有键盘的玩家会彻底没法暂停。
func _shortcuts_enabled() -> bool:
	return KeyHints.shortcuts_enabled()


## 把"数字键"换算成卡槽序号（1 起）；不是数字键时返回 0。
##
## 大键盘（`KEY_1` …）与小键盘（`KEY_KP_1` …）都要认，业主明确要求。
## 只做到 9：本作卡槽数是 5 ~ 6，两位数按键没有意义，也不该占用组合键。
func _number_key_slot(physical_keycode: int) -> int:
	if physical_keycode >= KEY_1 and physical_keycode <= KEY_9:
		return physical_keycode - KEY_1 + 1
	if physical_keycode >= KEY_KP_1 and physical_keycode <= KEY_KP_9:
		return physical_keycode - KEY_KP_1 + 1
	return 0


## 把"字母键"换算成卡槽序号（1 起）；不是字母键时返回 0。
##
## 第 59 轮：奇兵植物用 `Q W E R T …`（与画在卡上的提示**同一份键位表**，
## 见 `core/key_hints.gd::SPECIAL_KEYS`）。
##
## ⚠ 只用**大写字母的物理键位**（`KEY_Q` 等）—— 与数字键那条一样按物理键位判，
##   因此**不区分 Shift**（按下 Shift 也会选中同一张卡）。
func _letter_key_slot(physical_keycode: int) -> int:
	return KeyHints.special_slot_of_key(physical_keycode)


## 把鼠标事件的坐标换算成世界坐标。
##
## 实测（Godot 4.7，viewport 拉伸模式，窗口与全屏都验证过）：
##   交付给 _input 的鼠标事件，其 position **已经是虚拟画布坐标**，
##   输入系统已经按画布缩放折算过了（例如 4 倍放大时，物理 864 -> 事件 254）。
##   因此这里**只能做一次** canvas_transform 反变换。
##
## 反例（曾经的 bug）：若再做一次 screen_transform 反变换，坐标会被多除一次缩放，
##   结果永远落在网格外，表现为"点击完全没反应"。
func _event_world_position(mouse_event: InputEventMouseButton) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * mouse_event.position


func _on_debug_mode_changed(new_mode: int) -> void:
	if grid_manager != null:
		grid_manager.set_debug_visible(new_mode != GameConstants.DEBUG_MODE_OFF)
	# 分区色块在"完整"与"仅布局"两种模式下都显示，关闭时隐藏
	if debug_paint != null:
		debug_paint.visible = new_mode != GameConstants.DEBUG_MODE_OFF
		debug_paint.refresh()
	# 第 41 轮：**爆炸覆盖范围**的调试图形也跟随调试视图（业主选的开关）。
	# 与上面的分区色块同一口径：**"完整"与"仅布局"两种模式下都显示**，只有关闭时隐藏。
	if battle_ui != null:
		battle_ui.set_debug_shapes_enabled(new_mode == GameConstants.DEBUG_MODE_FULL \
			or new_mode == GameConstants.DEBUG_MODE_LAYOUT_ONLY)


func _physics_process(_delta: float) -> void:
	# 第 64 轮：**"关卡正式开始"的那一刻**要重画所有画按键提示的控件。
	#   （判据在 `core/key_hints.gd::visible()` 里现读，但 `CanvasItem` 不重画
	#   就不会更新画面 —— 见 `_refresh_key_hints()` 的说明。）
	if prebattle_active() != _prebattle_hint_suppressed:
		_prebattle_hint_suppressed = prebattle_active()
		_refresh_key_hints()
	# 第 31 轮起，本函数只负责**算出这一步该推进几厘秒**，真正的推进在 `_tick_cs()`。
	# 理由是"慢动作 / 加速 / 暂停"必须作用在**所有**玩法推进上，
	# 而它们只有一个入口才不会漏（见 `_effective_speed()`）。
	var cs := _consume_scaled_cs()
	if cs <= 0:
		return
	_tick_cs(cs)


## **让所有画按键提示的控件重画**（第 64 轮）。
##
## ⚠ **为什么必须有这个函数**：按键提示的显隐是**每次 `_draw()` 现读**
##   `KeyHints.visible()` 的 —— 那一层天然实时；但 **`CanvasItem` 不重画，
##   画面就不会更新**。所以玩家在设置里改完「快捷键」之后，如果没有人数它重画，
##   提示就会**原封不动地留在屏幕上** —— 这正是业主实测"隐藏不生效"的根因。
##
## ⚠ 为什么列全而不是广播：`ui/screen_ui_layer.gd` 的递归广播（`set_gui_scale()`
##   那一套）只对实现了对应回调的节点生效，而提示是画在**各控件自己的 `_draw()`
##   末尾**的（第 59 轮就刻意这么做的，见 `core/key_hints.gd::draw_hint()`）。
##   因此这里是"点名重画那五处"，不是"广播给所有子节点"。
func _refresh_key_hints() -> void:
	for node in [seed_pack, special_pack, shovel_button, plant_food_hud,
			speed_controls]:
		if node == null or not is_instance_valid(node):
			continue
		if node is CanvasItem:
			(node as CanvasItem).queue_redraw()


## **一个物理步里到底推进几厘秒**（第 31 轮：慢动作 / 加速 / 暂停的唯一落点）。
##
## ── 为什么是"自己数"而不是 `Engine.time_scale` ───────────────
##   本工程的时间单位是**厘秒**，而且 `physics_ticks_per_second = 100`
##   （1 物理步 = 1 厘秒，4.8）。`Engine.time_scale` 改的是"物理步多久来一次"，
##   于是**每个物理步仍然是整整 1 厘秒**，慢动作只会让步与步之间隔得更久 ——
##   那不是"游戏内容变慢"，而且调试读数会变得难以解释。
##
##   本工程改成**在累加器上乘倍率**：倍率 0.1 时"每 10 个物理步推进 1 厘秒"，
##   于是所有按厘秒计时/计数的东西（冷却、波次、状态、闪光、小推车、伤害数字）
##   **自动一起变慢**，而整数性质保持不变。
##
## ── 小数怎么处理 ────────────────────────────────────────────
##   累加器把小数攒起来，够 1 厘秒才花掉一次。因此慢动作下**平均**倍率精确，
##   而每一步仍然是整数 —— 不会出现"0.1 厘秒"这种不存在的东西。
func _consume_scaled_cs() -> int:
	var speed := _effective_speed()
	if speed <= 0.0:
		return 0
	_scaled_cs_accum += speed
	var cs := int(floor(_scaled_cs_accum))
	if cs > 0:
		_scaled_cs_accum -= float(cs)
	return cs


## **当前生效的时间倍率**（业主第 31 轮的优先级规则，落在这一处）。
##
##   * 暂停（或失败界面）-> **0**（整个游戏停住，但界面自己照常响应，
##     见 `ui/game_flow_ui.gd` 的 `PROCESS_MODE_ALWAYS`）；
##   * 慢动作 -> `GameSettings.slow_motion_multiplier`（**优先于加速**）；
##   * 加速   -> `GameSettings.speed_up_multiplier`；
##   * 都没有 -> 1.0。
##
## ⚠ 业主明确："开启慢动作不会导致加速自动被关闭，此时如果玩家关闭慢动作，
##   加速功能会如常继续生效" —— 因此两个开关是**独立**的两个 bool，
##   本函数只在**读取时**让慢动作赢。按钮界面上也会把这一点画出来
##   （`ui/speed_controls.gd` 的 `COLOR_SUPPRESSED`）。
func _effective_speed() -> float:
	if game_flow_ui != null and game_flow_ui.is_blocking():
		return 0.0
	if slow_motion_on:
		return maxf(0.0, GameSettings.slow_motion_multiplier)
	if fast_forward_on:
		return maxf(0.0, GameSettings.speed_up_multiplier)
	return 1.0


## 一个物理步里的**推进**（厘秒）。
##
## 一个物理步里的**顺序**是有意的（第 16 轮定下，第 31 轮把小推车插进来）：
##   1. 阳光自然增长（与其它系统无耦合）
##   2. 植物行为（发射子弹、产阳光、武装、范围效果）
##   3. 子弹飞行与命中
##   4. 僵尸移动 / 啃食
##   5. **小推车**（用僵尸**这一步之后的**新位置判断"谁离房屋最近"）
##   6. 波次推进
##   7. 伤害数字的寿命
##
## 为什么"植物先、子弹后"：`planting.tick()` 里推进的植物可能死亡（例如土豆地雷
##   引爆自毁），而它们的行为模块要在同一帧内先完成；子弹在植物之后推进，
##   于是"这一步刚发射的子弹"会在这一步内就前进一小段（观感上更连续）。
## 为什么"子弹先、僵尸后"：同一帧里僵尸先移动的话，子弹的命中判定用的就是
##   僵尸的**新**位置；子弹先走、僵尸后走，则命中用的是僵尸的**旧**位置。
##   两种都能自洽（本例差值 <= 1 像素/步），这里取"子弹先"，因为这样
##   "子弹打中正在啃食的僵尸"不会因为僵尸这一步被冻住而漏判。
func _tick_cs(cs: int) -> void:
	if cs <= 0:
		return
	# **关卡开始之前的流程**（第 42 轮）：演出与选卡期间**整个游戏世界停住**。
	# ⚠ 唯一的闸门（放在唯一推进入口上）：阳光不涨、波次不动、僵尸不走。
	#   界面（暂停 / 选卡）自己有 `_process` / `_physics_process`，不受这里影响。
	if prebattle_active():
		return
	# **READY... SET... PLANT! 期间玩法同样不推进**（第 52 轮，业主的规格）。
	# ⚠ 与上面那道闸门分开写：`prebattle_active()` 是"选卡 / 开场演出"，
	#   这个是"已经开始但开局动画没播完" —— 两者同时为真的情形不存在，
	#   但语义不同（前者时期连面板都在，后者时期战场已经可见）。
	if _ready_animation_pending:
		return
	if sun_energy != null:
		sun_energy.tick(cs)
	if planting != null:
		planting.tick(cs)
	if projectile_manager != null:
		projectile_manager.tick(cs)
	if zombie_manager != null:
		zombie_manager.tick(cs)
	# 小推车放在僵尸**之后**：这一步僵尸先移动，车再按它们的**新**位置判断
	# （业主的规则是"实时检测哪个僵尸离房屋最近"，用最新位置才对）。
	if mower_manager != null:
		mower_manager.tick(cs)
	# 波次推进放在**僵尸之后**：这一步里新生成的僵尸要等到下一步才移动，
	# 而"本波还剩多少血"读到的是这一步结算完的状态（顺序与判定都更直观）。
	if wave_director != null:
		wave_director.tick(cs)
	# 波次进度条的升旗动画跟着波次同一步走（第 62 轮：从 `_process` 真实时间
	# 改为 `tick(cs)` 游戏时间，规格是 100 厘秒，见 `ui/wave_progress_bar.gd`
	# 文件头修订 ⑤）—— 放在波次之后：同一步里 `wave_deployed` 刚把旗标成
	# "正在升"，这里就让它开始走，观感上与出怪同步。
	if wave_progress != null:
		wave_progress.tick(cs)
	if battle_ui != null:
		# 伤害数字的寿命按厘秒推进（第 17 轮：持续 1 秒 + 淡出 1 秒）
		battle_ui.tick(cs)


# ---------------------------------------------------------------------------
# 倍率与暂停（第 31 轮）
# ---------------------------------------------------------------------------

## 切换慢动作（快捷键 `S`）
func toggle_slow_motion() -> void:
	slow_motion_on = !slow_motion_on
	_refresh_speed_ui()


## 切换加速（快捷键 `V`）
func toggle_fast_forward() -> void:
	fast_forward_on = !fast_forward_on
	_refresh_speed_ui()


## 暂停 / 继续（快捷键 `ESC` 或空格）
func toggle_pause() -> void:
	if game_flow_ui == null:
		return
	# 失败界面上按 ESC/空格**不**回到游戏（那一局已经结束了）
	if game_flow_ui.state() == GameFlowUi.STATE_DEFEAT:
		return
	if game_flow_ui.state() == GameFlowUi.STATE_PAUSED:
		game_flow_ui.close()
	else:
		game_flow_ui.show_paused()
	_sync_intro_pause()
	_refresh_speed_ui()


## 把"暂停了没有"告诉关卡开始之前那一层（第 42 轮）。
##
## 演出期间按 `ESC` 时时间轴也要停住（否则玩家一边看选卡一边演出在背后跑完），
## 而它自己**不读** `game_flow_ui`（那是战斗层的状态）—— 因此由这里转达一次。
func _sync_intro_pause() -> void:
	if level_intro != null and is_instance_valid(level_intro) \
			and level_intro.has_method("set_paused"):
		level_intro.set_paused(game_flow_ui != null and game_flow_ui.is_blocking())


## 把"当前生效状态"告诉按钮界面（它才知道该怎么点亮）
func _refresh_speed_ui() -> void:
	if speed_controls == null:
		return
	speed_controls.slow_pressed = slow_motion_on
	speed_controls.fast_pressed = fast_forward_on
	var blocked: bool = game_flow_ui != null && game_flow_ui.is_blocking()
	speed_controls.set_effective(slow_motion_on && !blocked, fast_forward_on && !blocked)
	speed_controls.set_suspended(game_flow_ui != null
		&& game_flow_ui.state() == GameFlowUi.STATE_DEFEAT)


## 三个按钮的点击 / 快捷键都汇到这里
func _on_speed_action(action: StringName) -> void:
	match action:
		SpeedControls.ACTION_SLOW:
			toggle_slow_motion()
		SpeedControls.ACTION_FAST:
			toggle_fast_forward()
		SpeedControls.ACTION_PAUSE:
			toggle_pause()


## 暂停 / 失败 / 通关界面上的按钮（第 33 轮起暂停那一屏的按钮来自设置面板）
func _on_flow_action(action: StringName) -> void:
	match action:
		GameFlowUi.ACTION_RESUME:
			toggle_pause()
		GameFlowUi.ACTION_RESTART:
			restart_level()
		GameFlowUi.ACTION_SAVE_QUIT:
			# "保存并退出当前关卡"：进度在进关时就已记下，这里只把它写盘 + 回主菜单
			ProfileManager.save_active()
			exit_to_menu_requested.emit(false)
		GameFlowUi.ACTION_MENU:
			exit_to_menu_requested.emit(false)
		GameFlowUi.ACTION_NEXT_LEVEL:
			exit_to_menu_requested.emit(true)


## **重玩本关**（业主："重新开始本关" / "重玩当前关卡"）。
##
## ── ⚠ 第 32 轮改了做法（业主实测到的**闪退**）──────────────────
##   第 31 轮用的是 `get_tree().reload_current_scene()`。实测：它在**被调用的那一瞬间**
##   就把当前场景从根节点上摘下来，于是调用方紧接着的 `get_viewport()` 返回 null ——
##   业主的日志正是 `Cannot call method 'set_input_as_handled' on a null value`
##   （`battle.gd` 的模态分支），而游戏随之退出。
##
##   现在改成**报信**：由 `scenes/main.gd` 在**延迟调用**里把战斗场景整个换掉。
##   好处有三条：
##     ① 换场景发生在输入处理之外，不会把"正在处理输入的那个节点"从树上摘下来；
##     ② **不碰** SceneTree 的当前场景（`main.tscn` 一直活着，`current_scene` 不会变成 null）；
##     ③ 中文界面 / 字体 / 显示设置都只初始化一次，不必重跑。
##
## ⚠ 与"重玩不消耗资源"一致（业主第 32 轮裁决）：本函数**不清任何资源、不看阳光**，
##   只是把这一局丢掉重开。
func restart_level() -> void:
	restart_requested.emit()


## **僵尸进家 -> 失败**（7.2 / 13 节的失败流程的最后一环；第 32 轮改了判据来源）。
##
## ⚠ 到这里的那只僵尸是**整个身体走过小推车区中线**的那一只（见
##   `Zombie._check_house_edge()`）—— 与小推车在不在、有没有开动**完全无关**。
##
## 业主第 32 轮：*"游戏要告诉玩家是哪个僵尸成功走到了房屋跟前（这个涉及到之后的
## 动画演出效果）"* —— 因此这里三件事一起做：
##   ① 记进 `house_intruder`（战斗层可以随时问"是谁"）；
##   ② 给那一只打上标记（占位图形会画一圈红框，屏幕上直接看得出是哪一只）；
##   ③ 日志里打一行（含它的行号与坐标，自测与将来做演出的对账都靠它）。
func _on_zombie_reached_house(zombie) -> void:
	if game_flow_ui == null || game_flow_ui.is_blocking():
		return
	house_intruder = zombie
	var who := "?"
	if zombie != null and is_instance_valid(zombie):
		who = zombie.describe()
		if zombie.has_method("mark_house_intruder"):
			zombie.mark_house_intruder()
	print("[flow] 僵尸进家 -> 失败（%s）" % who)
	if wave_director != null:
		wave_director.report_defeat()
	game_flow_ui.show_defeat()
	_refresh_speed_ui()


# ---------------------------------------------------------------------------
# 铲子（第 32 轮，路线图 B5）
# ---------------------------------------------------------------------------
#
# ── 业主第 32 轮给的完整规格（逐条对应到下面几行）──────────────
#   1. "铲子按钮放在右下角" -> `ui/shovel_button.gd`（屏幕右下角）；
#   2. "铲子的选择和植物卡的选择使用一样的逻辑（快捷键 D）" -> `toggle_shovel()`
#      与 `_on_shovel_action()` 共用同一个入口（**都走 `hand`**），键盘与点击同一条路；
#   3. "玩家选择一个植物卡后，铲子会被取消选择。玩家选中铲子后，植物卡会被取消选择"
#      -> 第 34 轮起**不需要任何代码**：手只有一个字段（见 `gameplay/battle/hand.gd`）；
#   4. "按鼠标右键或点击一个不合法位置可以取消铲子" -> `_input()` 的右键分支与
#      "点在草坪外"分支（两处都只调 `_clear_hand()`）；
#   5. "再次点击铲子按钮也可以取消铲子" -> `Hand.select_shovel()` 里的 toggle；
#   6. "当前如果正选中的是铲子，铲子的按钮会发生变化" -> `_on_hand_changed()`
#      唯一地同步 `ShovelButton.selected`（底色由深灰变亮黄）；
#   7. "点击一个植物可以把这个植物直接铲除（如果一格里有多个植物，那么铲掉的是
#      最先被吃掉的植物）" -> `planting.remove_plant(cell)`；
#   8. "植物在被铲掉时，其死亡时的效果不生效（除非显式设置为 true）" ->
#      `Plant.dig_up()` + `PlantData.deathrattle_on_removed`；
#   9. "使用铲子不花费阳光，铲子也没有冷却时间限制" -> 它完全不经过种植规则链。
#
# ── 业主第 34 轮给叶绿素的规格（逐条对应到哪里）────────────────
#   1. "选择叶绿素的逻辑，和选择植物卡、铲子是相同的" -> 同一个 `hand`；
#   2. "同时只会有一个东西能被玩家的「手」所选择" -> 手只有一个字段；
#   3. "玩家总是可以通过点击一个不合法区域或点鼠标右键来取消选择" ->
#      `_clear_hand()`（草坪外点击 / 喂食失败 / 右键）；
#   4. "暂停游戏不会取消玩家的选择" -> 暂停那条路**完全不碰手**
#      （`toggle_pause()` 里没有一行与它有关）；另外 `_effective_speed()` 返回 0
#      只是让游戏时间停住，输入照旧会被处理。
#   5. 喂食本身 -> `planting.feed_plant_food(cell)`（规则层，与铲子同一分工）。
#
# ── 业主第 35 轮：叶绿素的**第二个入口**（鼠标中键）────────────────
#   *"玩家可以通过按下鼠标滚轮（鼠标中键）的方式来直接给一格植物来应用叶绿素。"*
#   -> `_input()` 里"中键"那一段 + `_feed_plant_food()`。
#   ⚠ 它**不经过手**，也不改变手里的东西（见那段注释里的三条规矩）；
#     两条入口共用同一个 `_feed_plant_food()`，因此规则不可能分叉。
#   ⚠ 副作用：右上角三个按钮与叶绿素那一行从此**只认左键**
#     （否则中键点在它们上面会先被它们吃掉，见 `_handle_ui_input()`）。


## 切换铲子（快捷键 `D` / 点右下角按钮 = 同一条路）
func toggle_shovel() -> void:
	if hand == null:
		return
	# ⚠ 第 58 轮：铲子没解锁时**选不中**（按钮不建，但快捷键 `D` 仍会走到这里）。
	if not _feature_unlocked(Unlocks.SHOVEL):
		return
	hand.select_shovel()


## **某个玩法功能解锁了吗**（第 58 轮新增；本关的铲子 / 小推车 / 叶绿素 / 奇兵栏
## 与图鉴、货币、融合都由它判）。
##
## ⚠ **没有档案时按"未解锁"处理**（与 `core/almanac.gd::entry_locked()` 同一口径）：
##   无头自测直接实例化战斗场景时 `ProfileManager` 未必有活动档案，
##   那种情况下"什么都不解锁"最安全（玩家看不到铲子与割草机，
##   但自测可以显式建一个档案来测它们）。
func _feature_unlocked(feature_id) -> bool:
	var profile = active_profile()
	if profile == null:
		return false
	if not profile.has_method("is_feature_unlocked"):
		return false
	return bool(profile.is_feature_unlocked(feature_id))


## 切换叶绿素（快捷键 `F` / 点右侧那一行 = 同一条路）
##
## ── 第 41 轮的闸门（业主的规格）──────────────────────────────
##   *"如果玩家当前的 plant food 数量 <= 0，那么玩家的「手」应当根本不能选中
##   （拿起）plant food，当玩家尝试点击 plant food 时，无法选中 plant food，
##   并提示玩家没有叶绿素。"*
##
##   因此"能不能拿起"这条规则**只写在这里**（快捷键与点击都走本函数）：
##     1. 手里已经拿着它 -> 再按一次是**放下**（即使刚好用完了也必须放得下，
##        否则会出现"举着一个 0"的死状态；`_on_plant_food_changed()` 会主动收，
##        但按下这一下也要有确定的含义）；
##     2. 数量 <= 0 -> **不选中**，只显示一句提示；
##     3. 否则照旧选中。
func toggle_plant_food() -> void:
	if hand == null:
		return
	# ⚠ 第 58 轮：叶绿素系统没解锁时**根本拿不起来**（业主：*"玩家即使获得叶绿素
	#   也不能使用"*）。HUD 那一行本来就不建，但快捷键 `F` 仍会走到这里。
	if not _feature_unlocked(Unlocks.PLANT_FOOD):
		return
	# ⚠ **第 64 轮：选卡界面里完全不能使用叶绿素**（业主要求：*"关卡中的选卡界面中，
	#   奇兵植物页上面的叶绿素图标应当暂时不能被点击，玩家应当在选卡界面中
	#   不能通过任何方式使用叶绿素，直到关卡正式开始时才恢复正常"*）。
	#
	# ⚠ **为什么要挡在这里而不是挡在点击上**：`toggle_plant_food()` 是"使用叶绿素"
	#   的**唯一入口** —— 点那一行 HUD、拖曳那一行 HUD、按快捷键 `F`、
	#   `_drag_toggle_source()` 全部汇到这里。挡在这里，一行就封住**全部四条路**，
	#   不会漏掉某一条（这正是本工程"闸门只放一个入口"的惯例）。
	# ⚠ 选卡界面里那枚图标是**看得见**的（第 47 轮起选卡界面复用战斗 UI 的左列），
	#   但点它**没有任何反应** —— 与业主"暂时不能被点击"一致。
	if prebattle_active():
		return
	if hand.is_plant_food():
		hand.select_plant_food()
		return
	if not has_plant_food():
		_show_plant_food_empty()
		return
	hand.select_plant_food()


## 叶绿素不够时的那一句提示（第 60 轮起改走屏幕底部那条提示黑条，
## 文案的键仍在 `core/plant_food_bank.gd`，单一来源不变）
func _show_plant_food_empty() -> void:
	if level_tip != null and is_instance_valid(level_tip):
		# 与卡槽那句"为什么不能种"同一条规格：5 秒、不闪、可被四个时机提前收掉
		level_tip.show_tip(tr(PlantFoodBank.EMPTY_TEXT_KEY),
			LevelTip.DEFAULT_DURATION_CS, false, true)
	if debug_overlay != null:
		debug_overlay.note_click("plant food empty -> %s" % tr(PlantFoodBank.EMPTY_TEXT_KEY))


## **放下手里的一切**（右键 / 点在草坪外 / 一次无效的操作）。
##
## ⚠ 唯一的"取消选择"入口：第 19 轮（卡）与第 32 轮（铲子）各有自己的取消函数，
##   第 34 轮加了叶绿素之后统一到这里，于是**不可能**出现"取消了卡、忘了收铲子"。
func _clear_hand() -> void:
	if hand != null:
		hand.clear()


## 铲子按钮被点击（参数是 `ACTION_*`）
func _on_shovel_action(action: StringName) -> void:
	if action == ShovelButton.ACTION_TOGGLE:
		toggle_shovel()


## **用铲子挖掉某一格"最先被啃的那一株"**（规则层在 `Planting.remove_plant()`）。
##
## 返回被铲掉的植物（没有可铲的东西时返回 null）。
## 无论成功与否都收起铲子：业主的规则是"点不合法位置取消铲子"，
## 而"铲掉了东西"之后继续举着铲子会与"种下成功后自动取消选中"不一致。
func _use_shovel(cell: Vector2i):
	var removed = null
	if planting != null and planting.has_method("remove_plant"):
		removed = planting.remove_plant(cell)
	if debug_overlay != null:
		debug_overlay.note_click("shovel cell(%d,%d) -> %s" % [
			cell.x, cell.y, "removed" if removed != null else "nothing"])
	# 第 60 轮：真铲掉了东西 -> 关卡内提示提前消失（业主的四个时机之四）。
	# ⚠ 与 `_clear_hand()` 分开写：铲子**没收掉东西**时也会 `_clear_hand()`
	#   （"点不合法位置取消铲子"），但那不该让提示消失 —— 业主列的是"铲除植物"。
	if removed != null:
		_dismiss_level_tip()
	_clear_hand()
	return removed


## **把 1 个叶绿素喂给这一格**（规则层在 `Planting.feed_plant_food()`）。
##
## 返回失败原因的国际化键（"" = 成功）。**失败时叶绿素不会被扣**（规则层保证）。
##
## ── 与"种植物"的一处有意的不对称 ────────────────────────────
##   种植物失败时卡牌**保持选中**（第 23 轮业主："点错地方不用重新选一次"）；
##   而喂叶绿素失败时**收起叶绿素**：业主第 34 轮把叶绿素归入"和铲子、卡一样的
##   逻辑"，而铲子的既有规则是"点不合法位置取消铲子"（第 32 轮）。
##   两者的差别在于"卡"是**要选很多次**的（连续种好几株），
##   而叶绿素与铲子是**一次性动作**。
func _use_plant_food(cell: Vector2i) -> String:
	var reason := _feed_plant_food(cell, "left")
	# 无论成功还是失败都收起叶绿素：它是**一次性动作**（理由见上面那段说明）。
	# ⚠ 中键那条路**不**收起任何东西（见 `_input()` 里中键那一段）。
	_clear_hand()
	return reason


## **真正喂一次叶绿素**（规则层在 `Planting.feed_plant_food()`）。
##
## 返回失败原因的国际化键（"" = 成功，已经扣掉 1 个叶绿素）。
##
## ── 为什么把这一半抽出来（第 35 轮）─────────────────────────
##   业主第 35 轮给叶绿素加了**第二个入口**：鼠标中键直接喂。于是"喂"这件事有了
##   两个触发点 —— 左键（手里举着叶绿素）与中键（直接喂）。两者**规则必须完全相同**，
##   因此规则只留一份实现，差别只在调用方要不要收起手里的东西。
##   `source` 参数只进调试读数，用来区分"这次是中键还是左键"。
func _feed_plant_food(cell: Vector2i, source: String = "left") -> String:
	var reason := ""
	if planting != null and planting.has_method("feed_plant_food"):
		reason = String(planting.feed_plant_food(cell))
	if debug_overlay != null:
		debug_overlay.note_click("plant food(%s) cell(%d,%d) -> %s" % [
			source, cell.x, cell.y, "fed" if reason == "" else reason])
	if reason != "":
		# 无效的喂食：把原因打出来（玩家能在控制台里看到"为什么喂不了"）。
		print("[plantfood] %s @cell(%d,%d)" % [tr(reason), cell.x, cell.y])
		return reason
	# 第 60 轮：喂成功了 -> 关卡内提示提前消失（业主的四个时机之三）
	_dismiss_level_tip()
	return reason