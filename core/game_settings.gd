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

## 玩家可以在设置里调的加速倍率（第 31 轮：加速功能的 n，缺省 1.75）
static var speed_up_multiplier: float = 1.75

## 慢动作倍率（第 31 轮：0.1 倍速；业主说他之后会测这个常量是否合适）
static var slow_motion_multiplier: float = 0.1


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
static func apply_command_line() -> bool:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	var index := args.find("--difficulty")
	if index < 0 or index + 1 >= args.size():
		return false
	var token = args[index + 1]
	if not set_global_difficulty(token):
		push_error("[settings] --difficulty 的值不合法：%s（只有 easy / normal / hard）" % str(token))
		return false
	print("[settings] 全局难度 = %s" % String(global_difficulty))
	return true
