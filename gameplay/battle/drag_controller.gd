extends RefCounted

## **拖曳操作的状态机**（第 64 轮新增）。
##
## ── 它解决什么问题 ──────────────────────────────────────────
## 业主要求：*"玩家既可以先点选拿起一个植物卡/铲子/叶绿素，再点击目的地；
## 也可以直接用鼠标（PC端）或手指（移动端）按住，通过拖曳的方式，
## 将其直接拖曳到目的地，然后松手"*。
##
## 而"拿起到手上"这件事**已经有一份实现**了（`gameplay/battle/hand.gd`，
## 第 34 轮把卡/铲子/叶绿素收成同一个对象的互斥状态）。因此本文件
## **一行手的状态都不改**，它只回答另一个问题：
##
##   *"玩家这次是不是在'拖'？以及拖的是**哪一个来源**？"*
##
## ── 为什么要有移动阈值（业主在澄清时亲自选了这一条）────────────
## 卡槽是`Control`，它自己的 `_gui_input()` 在**左键按下**那一刻就会
## "点中卡牌"（`ui/seed_pack.gd::_on_card_clicked()`）。如果拖曳也监听
## 同一次按下，两者就会在同一次按下里同时动手（一次拿起、一次拖走），
## 于是"再点一次同一张卡 = 取消选中"这条第19 轮的规则会被打乱。
##
## 移动阈值把两种手势彻底分开：
##
##   | 手势 |判定 | 走哪条路 |
##   |---|---|---|
##   | 点一下（原地按下并松开） | 位移 <= 阈值 | **点选**（与本功能之前逐像素一致） |
##   | 按住拖到别处再松开 | 位移 > 阈值 | **拖曳**（本文件 + Battle 的落点分派） |
##
## 于是"按下"这一刻不需要抢占卡槽的事件（阈值未到时我们根本不管），
## `hand.gd` 与`ui/seed_pack.gd` 的既有行为**一字未改**。
##
## ── 与"手"的关系：一个刻意的例外 ─────────────────────────────
## 业主对"拖到不合法的地方怎么办"的裁定是：
## *"走相同的逻辑（该提示玩家为什么操作失败就提示玩家，不该提示就不提示；
## 无论是否提示，让玩家的'手'把这个东西'放回去'）"*，并在澄清时选了
## **"一律放回 + 同点选提示"**。
##
## 因此**只有拖曳落点这一处**会在分派之后无条件`_clear_hand()`，
## 即使"种植物失败时卡牌保持选中"（第 23 轮规则）。点选那条路一个字都不改。
##
## 实现约定：不使用 class_name，一律通过
##   const DragController = preload("res://gameplay/battle/drag_controller.gd")
##   引用。

## GUI 缩放的唯一读法（第 39 轮：拖曳阈值也要跟着界面缩放走）
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

## ── 按下时命中的"合法来源" ─────────────────────────────────
const SOURCE_NONE := 0
## 一张植物卡（**两列都算**：常规植物卡与奇兵植物卡）
const SOURCE_CARD := 1
## 铲子按钮
const SOURCE_SHOVEL := 2
## 叶绿素 HUD 那一行
const SOURCE_PLANT_FOOD := 3

## ── 移动阈值（设计像素，第 64 轮：业主在澄清时选了"加移动阈值"）──
##
## 6 个设计像素 =卡槽厚度（`CARD_SIZE.y = 28`）的约 1/5：
## 足够小，玩家想拖就一定拖得动；足够大，手抖一下不会被当成拖曳。
const THRESHOLD_DESIGN_PX := 6.0

## 按下时命中的来源（`SOURCE_*`）
var kind: int = SOURCE_NONE
## 命中的是哪一列卡槽（`SOURCE_CARD` 时有效；两列都是`ui/seed_pack.gd`）
var pack = null
## 本列里的第几张卡（`SOURCE_CARD` 时有效）
var index: int = -1
## 按下那一刻的位置（虚拟画布坐标，与 GUI 事件同一套坐标系）
var press_pos: Vector2 = Vector2.ZERO
## 最近一次指针位置（拖曳时用它算位移）
var pointer_pos: Vector2 = Vector2.ZERO
## 指针现在是不是还按着
var contact: bool = false
## 位移是否已经超过阈值
var dragging: bool = false
##
## **"拿起"这一步被推迟到松手**（`SOURCE_*` 为真时才有意义）。
##
## 业主第 19 轮的规则是"再次点选同一张卡 = 取消选中"。玩家按下时如果
## 手里**已经**拿着这一张，那么这一次按下就应该是"准备拖它"，
## 而不是"把它放下" —— 所以这一次按下**什么都不做**，把动作推迟到松手。
var deferred_toggle: bool = false

var _screen_ui = null


## 必须在 `add_child` 无关的位置先调（Battle 在 `_setup_*` 里建它）
func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


## **移动阈值**（设计像素 -> 画布像素，跟 GUI 缩放走）
func threshold() -> float:
	return THRESHOLD_DESIGN_PX * ScreenUiLayer.scale_of(_screen_ui)


## 记一次"按下"。返回是否值得开始跟踪（`kind = SOURCE_NONE` 时为 false）。
##
## `deferred_toggle` 由调用方（Battle）决定：它需要先看一眼"手里是不是
## 已经拿着这一个"，因此这个判断留在有手与卡槽上下文的那一层。
func begin(pos: Vector2, source_kind: int, source_pack = null,
		source_index: int = -1, defer_toggle: bool = false) -> bool:
	if source_kind == SOURCE_NONE:
		reset()
		return false
	kind = source_kind
	pack = source_pack
	index = source_index
	press_pos = pos
	pointer_pos = pos
	contact = true
	dragging = false
	deferred_toggle = defer_toggle
	return true


## 记一次移动。返回"这次移动之后是否**已经**进入拖曳态"。
##
## ⚠ **只在已经 `begin()` 过并且手指/鼠标还按着时**才有意义；
##   否则一律返回false（= 不影响点选路径）。
func update_motion(pos: Vector2) -> bool:
	if kind == SOURCE_NONE:
		return false
	pointer_pos = pos
	contact = true
	if dragging:
		return true
	if pos.distance_to(press_pos) > threshold():
		dragging = true
		return true
	return false


## 松手。返回一份"这次手势的结论"，字段与常量见下面各处注释。
##
## 返回的字典：
##   * `dragging` (bool) —— 是不是一次拖曳（false = 一次普通点选）；
##   * `kind` / `pack` / `index` —— 来源（与成员同名）；
##   * `deferred_toggle` (bool) —— 调用方是否需要在**此刻**执行"拿起/取消"；
##   * `pos` (Vector2) —— 松开时的位置（虚拟画布坐标）。
func release(pos: Vector2) -> Dictionary:
	var result := {
		"dragging": dragging,
		"kind": kind,
		"pack": pack,
		"index": index,
		"deferred_toggle": deferred_toggle,
		"pos": pos,
	}
	reset()
	return result


## 彻底回到"没有按下"的状态。
func reset() -> void:
	kind = SOURCE_NONE
	pack = null
	index = -1
	press_pos = Vector2.ZERO
	pointer_pos = Vector2.ZERO
	contact = false
	dragging = false
	deferred_toggle = false


## 正在跟踪一次按下吗（= 手指/鼠标还按在某个合法来源上）
func is_tracking() -> bool:
	return kind != SOURCE_NONE


## 调试读数
func describe() -> String:
	return "drag: kind=%d index=%d dragging=%s contact=%s deferred=%s" % [
		kind, index, "yes" if dragging else "no",
		"yes" if contact else "no", "yes" if deferred_toggle else "no"]