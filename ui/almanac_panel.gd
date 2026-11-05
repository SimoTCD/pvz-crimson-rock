extends Control

## **图鉴（Almanac）界面**（第 53 轮新增）。
##
## ── 它长什么样（业主第 53 轮给的五张 PVZ 3: Evolved 参考图）────────
##   三层视图，全部手绘（与 `ui/profile_panel.gd` / `ui/main_menu.gd` 同一套做法）：
##
##   ```
##   ┌─ 总览（参考图 1）──────────────────────────────┐
##   │         [ 郊区图鉴 · 总览 ]（石头标题栏）        │
##   │   ┌────────────┐  ┌────────────┐              │
##   │   │    植物     │  │    僵尸     │              │
##   │   └────────────┘  └────────────┘              │
##   │   ┌────────────┐  ┌────────────┐        [关闭X] │
##   │   │    场景     │  │    增益     │              │
##   │   └────────────┘  └────────────┘              │
##   └────────────────────────────────────────────────┘
##   点一个大类 -> 分类列表页（参考图 2）：横向小类标签 + 卡片网格 + 分页
##   点一张卡片 -> 详情页（参考图 3/4/5）：左侧立绘 + 右侧四页签 + 左右翻页箭头
##   ```
##
## ── 为什么"标签页"是横向的（业主要求，重要）────────────────────
##   官方的图鉴是在屏幕左侧**竖排**标签。我们的游戏要支持中 / 英双语，
##   竖排的英文标签必须旋转 90° 才能塞进去 —— 那既难读又容易在窄条里折行。
##   因此这里把标签做成**横向一排、等宽弹性布局**（宽度 = 可用宽度 ÷ 标签数），
##   英文再长也不会被挤爆；换成第三种更长的语言时也只需要改这一处布局。
##
## ── 三层视图的状态机 ────────────────────────────────────────
##   `_view` = `VIEW_INDEX` / `VIEW_LIST` / `VIEW_DETAIL`。
##   返回键（`ui.almanac.back`）：详情 -> 列表 -> 总览；总览再按返回 = 关闭。
##   详情页左右两侧的**翻页箭头**只切换"当前标签页里的条目"（上一只 / 下一只），
##   **不是**切换标签页 —— 这是业主第 53 轮专门强调的一条。
##
## ── 数据从哪来（界面只画，不算）────────────────────────────────
##   `core/almanac.gd` 是图鉴的**唯一读取模型**：哪些大类、每个大类有哪些标签页、
##   每个条目叫什么 / 简介 / 数值 / 融合配方，全部由它回答。本文件不读 `.tres`、
##   不碰 `ContentRegistry`，也不自己判断"谁属于哪个标签页"。
##
## ── 几何量（重要约定）───────────────────────────────────────
##   画布是 480×270 的虚拟画布，但"用户界面缩放"（`ui/screen_ui_layer.gd`）会
##   把整个 GUI 放大。因此本文件里所有尺寸都写成**设计像素**再乘 `_k()`，
##   字号走 `_screen_ui.font_size()`；布局的主区域用**可见矩形比例**算，
##   于是"网格 / 面板"永远填满屏幕、不会因为缩放跑出屏幕（文字可能在大缩放下
##   变得局促 —— 与工程里其它面板同样的取舍，见设计文档 16.39 / 16.53）。
##
## ── 性能 ────────────────────────────────────────────────────
##   图鉴只在主菜单里打开，**不在战斗里**。详情页的立绘有 idle 动画，
##   但它画在一个子控件 `_portrait_layer` 上：每帧只重画那一小块（几个圆 + 一个
##   形状），整个面板的底色 / 网格 / 文字只在状态变化时重画一次。
##   空闲（不在详情页）时 `_process` 关闭，稳态代价为 0（符合工作原则的性能一节）。
##
## 实现约定：不使用 class_name，一律通过
##   const AlmanacPanel = preload("res://ui/almanac_panel.gd")
## 引用。

## 面板关闭（主菜单用它把主菜单重新显示出来）
signal closed

const Fonts = preload("res://core/fonts.gd")
const TextDraw = preload("res://core/text_draw.gd")
const TextMetrics = preload("res://core/text_metrics.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")
const Almanac = preload("res://core/almanac.gd")
const ContentRegistry = preload("res://core/content_registry.gd")
const ProfileManager = preload("res://core/profile_manager.gd")
## 第 69 轮：**费用徽章的颜色常量**（阳光 / 叶绿素）—— 直接引用选卡界面那一支，
##   不在图鉴里另写一份（`ui/hand_preview.gd` 已有同样的引用先例）。
const SeedPack = preload("res://ui/seed_pack.gd")

# ---------------------------------------------------------------------------
# 视图
# ---------------------------------------------------------------------------

const VIEW_INDEX := &"index"
const VIEW_LIST := &"list"
const VIEW_DETAIL := &"detail"

# ---------------------------------------------------------------------------
# 布局（**设计像素**，使用时一律乘 `_k()`）
# ---------------------------------------------------------------------------

## 面板距屏幕边缘的留白
const MARGIN := 4.0
## 总览页的石头标题栏
const TITLE_HEIGHT := 24.0
const TITLE_WIDTH_RATIO := 0.68
## 总览页四张大卡片的间距与内边距
const CARD_GAP := 10.0
const CARD_INSET := 10.0
## 右下角的关闭按钮 / 左上角的返回按钮
const CLOSE_SIZE := Vector2(58.0, 16.0)
const BACK_SIZE := Vector2(50.0, 16.0)
## 分类列表页：小类标签行 / 卡片网格 / 分页行
const TAB_HEIGHT := 18.0
const TAB_GAP := 3.0
const GRID_COLS := 6
const GRID_ROWS := 2
const GRID_GAP := 4.0
## 增益列表每页几行（增益是"一行一个 + 开关"的列表，不是卡片网格）
const PERK_ROWS_PER_PAGE := 6
## 详情页：左侧立绘区宽度占比 / 两侧面板高度占比 / 翻页箭头
const DETAIL_LEFT_RATIO := 0.33
## 详情页两块面板占可用高度的比例（0.76：给右栏正文留出尽量多的行，同时不挤到
## 底部的"第 N / M 个"指示）
const DETAIL_PANEL_RATIO := 0.76
const DETAIL_TAB_HEIGHT := 16.0
const ARROW_WIDTH := 12.0
const ARROW_HEIGHT := 26.0
## 第 57 轮：拖曳开始生效的最小位移（虚拟像素）—— 小于它算"点击"而不是"拖"
const _DRAG_THRESHOLD := 3.0
## 第 57 轮：**"翻到最前 / 翻到最后"**两个按钮的宽（它们分列在左右翻页箭头的外侧）
const FIRSTLAST_WIDTH := 12.0

## ── 第 69 轮：费用徽章上那个数字的调校（业主新需求）────────────────
##
## 字号（**基准字号**，实际会乘 GUI 缩放）：与选卡界面
## `SeedPack.COST_FONT_SIZE`（= 7）**完全一致** —— 那个是业主认可的。
const BADGE_DIGIT_FONT_SIZE := 7
##
## 数字相对圆心的**微调**（虚拟像素，X / Y）。
##
## ⚠ 数字已经按**墨迹框**居中了（`TextDraw.draw_centered_in_ink`），
##   但字形的"视觉重心"与墨迹框中心**不是一回事** —— "2""3"这类上重下轻的
##   字形尤其明显，看着就是"没正中"。
##   ⇒ 这个偏移是**量出来的**（探针 `probes/probe69/verify_almanac_badge_digit.gd`
##   量"数字墨迹中心"与"圆心"的偏差）：
##   ⚠ **实测**：未微调时 dx = 0.00、dy = **-0.50 像素**（数字偏上半像素）。
##     再往下挪 1.0 像素会变成 dy = +0.50（一样偏，只是反方向）——
##     ⇒ **半个像素就是像素栅格的极限**（数字高 5 像素、圆高 10 像素，
##     0.5/10 = 5%，看不出来）。所以这里**保持 0**，把旋钮留着。
const BADGE_DIGIT_NUDGE := Vector2(0.0, 0.0)

## ── 第 69 轮：滚轮方案（业主新需求，用一个常量控制）────────────────
##
## | 方案 | 什么都不按 | 按住 Ctrl |
## |---|---|---|
## | **A** `WHEEL_MODE_TEXT` | 滚正文 | 翻页签 |
## | **B** `WHEEL_MODE_TAB`  | 翻页签 | 滚正文 |
##
## ⇒ 业主选了 **B**（*"B 的实际使用体验会更好一些"*），所以当前是 B。
##   改回 A 只需要把下面这个常量改成 `WHEEL_MODE_TEXT`。
const WHEEL_MODE_TEXT := 0
const WHEEL_MODE_TAB := 1

## **当前生效的滚轮方案**（改这一个常量就能切换 A / B）。
const WHEEL_MODE := WHEEL_MODE_TAB

# ---------------------------------------------------------------------------
# 配色
# ---------------------------------------------------------------------------
## 总览 / 详情页的米黄底色（参考图 1 的墙面）
const COLOR_BOARD := Color(0.86, 0.73, 0.47)
const COLOR_BOARD_EDGE := Color(0.56, 0.42, 0.22)
## 分类列表页的深青底色（参考图 2）
const COLOR_TEAL := Color(0.13, 0.30, 0.31)
const COLOR_TEAL_LIGHT := Color(0.18, 0.40, 0.41)
## 右侧内容板（参考图 3~5 的米白内容区）
const COLOR_PAPER := Color(0.95, 0.89, 0.73)
const COLOR_PAPER_LIGHT := Color(0.99, 0.96, 0.88)
## 石头标题栏（参考图 1 的石板）
const COLOR_STONE := Color(0.70, 0.72, 0.74)
const COLOR_STONE_DARK := Color(0.52, 0.54, 0.57)
## 通用描边 / 文字
const COLOR_BORDER := Color(0.24, 0.16, 0.07)
const COLOR_BORDER_SOFT := Color(0.40, 0.28, 0.13)
const COLOR_INK := Color(0.20, 0.14, 0.06)
const COLOR_INK_DIM := Color(0.42, 0.33, 0.20)
const COLOR_TEXT_LIGHT := Color(1.0, 0.98, 0.92)
const COLOR_TEXT_SHADOW := Color(0.10, 0.07, 0.03, 0.85)
## 高亮 / 强调（选中页签、悬停边框、翻页箭头）
const COLOR_ACCENT := Color(1.0, 0.86, 0.30)
const COLOR_ARROW := Color(0.98, 0.62, 0.16)
const COLOR_ARROW_OFF := Color(0.58, 0.55, 0.48)
## 关闭 / 返回按钮
const COLOR_BUTTON_RED := Color(0.70, 0.22, 0.16)
const COLOR_BUTTON_RED_HOVER := Color(0.82, 0.30, 0.22)
const COLOR_BUTTON_DARK := Color(0.34, 0.27, 0.16)
const COLOR_BUTTON_DARK_HOVER := Color(0.45, 0.36, 0.22)
## 增益开关
const COLOR_OK := Color(0.42, 0.78, 0.32)

var _screen_ui = null
var _profile = null

var _open: bool = false
var _view: StringName = VIEW_INDEX
var _category: StringName = &""
var _tab_id: StringName = &""
var _page: int = 0
var _detail_index: int = 0
var _detail_tab: StringName = &""
## ── 第 57 轮：**详情页的滚动与翻页动画** ──────────────────────
##
## 业主要求：*"我希望图鉴中的植物、僵尸等等的详细介绍界面都不是以一整页为单位的左右翻页，
## 而是可以使用滚动条（可用鼠标滚轮滚动）+也可用鼠标或手指拖曳。如果没有滚到顶部或底部，
## 那就在最左侧或最右侧加个半透明遮罩来提示玩家可以拖曳/滚动。翻页按钮依然保留，
## 每次点击时滚动一定范围。另外添加"翻到最前"和"翻到最后"按钮，分别放在向左和向右
## 翻页的左边和右边（原本的滚动一定范围的按钮让位）。翻页和翻到最前/后的按钮在被点击后
## 不是生硬地无动画直接翻页，而是快速滑动页面。"*
##
## 状态：
##   * `_detail_scroll` —— 当前滚动偏移（像素，**向下滚为正**）；
##   * `_detail_content_h` —— 当前页签的**内容总高度**（每次重画时重新量）；
##   * `_detail_scroll_max` —— 能滚到的最大偏移（= 内容高度 - 可视高度）；
##   * `_drag_*` —— 拖曳（鼠标或手指）状态；
##   * `_slide_*` —— 翻页**滑动动画**的状态（从哪滑到哪、还剩多少）。
var _detail_scroll: float = 0.0
var _detail_content_h: float = 0.0
var _detail_scroll_max: float = 0.0
## 拖曳：起点位置与起始滚动偏移
var _drag_start: Vector2 = Vector2.ZERO
var _drag_start_scroll: float = 0.0
var _dragging: bool = false
## 滑动动画：起点 / 终点 / 已走时间 / 总时长
var _slide_from: float = 0.0
var _slide_to: float = 0.0
var _slide_elapsed: float = 0.0
var _slide_duration: float = 0.18
var _sliding: bool = false
## 鼠标悬停的热区 id（`""` = 没有）。与 `_hotspots` 里的 id 一一对应。
var _hover_id: String = ""
## 详情页立绘的 idle 计时（秒）
var _idle_t: float = 0.0
## **空格键当前按着吗**（第 69 轮：滚轮"翻条目"分支要用）。
## ⚠ 空格不是修饰键 ⇒ 滚轮事件里没有它的标志位 ⇒ 自己跟踪（见 `_input()`）。
var _key_space: bool = false
## ── 第 69 轮：**图鉴自己的提示条** ──────────────────────────────
##
## 用来告诉玩家"你点了但点不动"（例：融合页签没解锁）。
## 口径与主菜单那套一致（`core/fading_message.gd`）：定住 2.5 秒再淡出 0.5 秒。
var _hint_text: String = ""
## 提示条的年纪（厘秒）
var _hint_age_cs: float = 0.0
## 提示条的定住时长（厘秒）
const HINT_HOLD_CS := 250.0
## 提示条的淡出时长（厘秒）
const HINT_FADE_CS := 50.0
## 当前所有可点击热区：`[{id: String, rect: Rect2, enabled: bool}]`
var _hotspots: Array = []
## 详情页的立绘动画层（只画这一小块，见文件头的性能一节）
var _portrait_layer: Control = null
## ── 第 57 轮：**详情页正文的裁剪层** ──────────────────────────
##
## ⚠ **为什么必须有它**：`Control.clip_contents = true` 才能把"滚出可视区的那部分
##   正文"真的裁掉。手绘是做不到这一点的（`draw_set_transform` 不能裁）——
##   与 `ui/seed_select_panel.gd` 的 `_card_area` 是**同一套做法**（那里也是靠子控件裁剪）。
##
##   不裁的后果（实测）：文字会盖住页签行、标题与关闭按钮。
var _detail_body_layer: Control = null
## ── 第 57 轮：**当前绘制目标** ────────────────────────────────
##
## 图鉴的绘制函数一律写死 `self`（画在面板自己身上）。但第 57 轮的
## **可滚动正文**必须画在 `_detail_body_layer`（那个 `clip_contents = true`
## 的子控件）里 —— 否则手绘裁不掉滚出去的部分。
##
## 因此这里给出一个"当前画到哪"的开关：绘制正文期间把它指向层，
## 画完再指回自己。`self` 永远是面板，只有正文那一小段用得到它。
var _canvas: CanvasItem = null


func setup(screen_ui_layer) -> void:
	_screen_ui = screen_ui_layer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	focus_mode = Control.FOCUS_ALL
	_build_portrait_layer()
	_build_detail_body_layer()
	set_process(false)
	# ⚠ **必须把自身铺满可见矩形**：`Control` 的鼠标命中按它自己的 `size` 判定，
	#   不设 size 时它只有 (0,0) —— 画面画得出来、鼠标却完全点不动。第 53 轮验收
	#   实测的阻断级缺陷就是这一条（其它面板都有同样的 `size = get_visible_rect()`）。
	_sync_bounds()
	# 可见范围一变（改窗口 / 改画面缩放 / 改界面缩放）就重排 —— 与工程里其它面板
	# 一样走这条唯一的兜底路径（见 `ui/screen_ui_layer.gd::_on_viewport_resized()`）。
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)


## 把面板铺满**可见矩形**（见 `_ready()` 的说明：命中判定靠它）
func _sync_bounds() -> void:
	var rect := _visible_rect()
	position = rect.position
	size = rect.size


func _build_portrait_layer() -> void:
	_portrait_layer = Control.new()
	_portrait_layer.name = "Portrait"
	_portrait_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_layer.draw.connect(_draw_portrait_layer)
	add_child(_portrait_layer)


## 第 57 轮：**详情页正文的裁剪层**（`clip_contents = true` 才能裁掉滚出去的部分）。
func _build_detail_body_layer() -> void:
	_detail_body_layer = Control.new()
	_detail_body_layer.name = "DetailBody"
	_detail_body_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_body_layer.clip_contents = true
	_detail_body_layer.draw.connect(_draw_detail_body_layer)
	add_child(_detail_body_layer)


# ---------------------------------------------------------------------------
# 打开 / 关闭 / 重排
# ---------------------------------------------------------------------------

## 打开图鉴。`category` 为空 = 从总览页开始（主菜单的入口就是这样调）。
func open(category := &"") -> void:
	_profile = ProfileManager.active()
	if category != &"":
		open_category(category)
	else:
		_view = VIEW_INDEX
		_category = &""
		_tab_id = &""
		_page = 0
		_detail_index = 0
		_detail_tab = &""
	_hover_id = ""
	_open = true
	visible = true
	grab_focus()
	_refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_hover_id = ""
	_hotspots.clear()
	set_process(false)
	queue_redraw()
	closed.emit()


func is_open() -> bool:
	return _open


## 用户界面缩放 / 可见范围变化后重排（不重建任何数据，只是重算几何）
func rebuild_for_scale() -> void:
	if not _open:
		return
	_refresh()


func on_gui_scale_changed() -> void:
	rebuild_for_scale()


func _on_viewport_resized() -> void:
	rebuild_for_scale()


## 统一的重排入口：重算热区、把立绘层摆好、决定要不要跑 idle 动画
func _refresh() -> void:
	if not is_inside_tree():
		return
	_sync_bounds()
	if _portrait_layer == null:
		return
	var detail := _open and _view == VIEW_DETAIL
	# ⚠ 第 69 轮：提示条在**任何视图**下都要能淡出 ⇒ 只要它还在，
	#   `_process` 就得继续跑（否则切走视图后它会永远停在那儿不消失）。
	set_process(detail or _hint_text != "")
	_portrait_layer.visible = detail
	# ⚠ 第 69 轮修：**正文裁剪层也要跟着详情页一起隐藏**。
	#   业主需求 1：*"退出这个条目并返回上一级时，这些文字并没有被正确的清除，
	#   而是一直留在了屏幕上面"*。
	#   根因：`CanvasItem` 的绘制命令会**一直留着**，直到有人 `queue_redraw()`。
	#   离开详情页时 `_refresh()` 只会给裁剪层重排位置、**不会请求重画**，
	#   于是上一条植物的简介/故事**原样留在屏幕上**压着列表。
	#   ⇒ 离开详情页就把这一层藏掉（与 `_portrait_layer` 同一个做法），
	#     并且让它重画一次 —— 重画时 `_draw_detail_body_layer()` 会因为
	#     `_view != VIEW_DETAIL` 提前返回，**旧命令被清空**。
	#   ⇒ 回到详情页时 `_refresh()` 会再 `queue_redraw()`，正文正常回来。
	if _detail_body_layer != null:
		_detail_body_layer.visible = detail
		if not detail:
			_detail_body_layer.queue_redraw()
	if detail:
		var rect := _portrait_area()
		_portrait_layer.position = rect.position
		_portrait_layer.size = rect.size
		_portrait_layer.queue_redraw()
	# 第 57 轮：正文裁剪层的位置与大小（**在重排时**算好 —— 它是独立的子控件，
	# 不能指望父控件的绘制过程去摆它）
	if detail:
		_sync_detail_body_layer(_detail_body_rect())
		if _detail_body_layer != null:
			_detail_body_layer.queue_redraw()
	_rebuild_hotspots()
	queue_redraw()


# ---------------------------------------------------------------------------
# 导航（公开：界面自己用，自测 / 探针也直接调这些）
# ---------------------------------------------------------------------------

## 进入某个大类的分类列表页（停在第一个有条目的标签页、第一页）
func open_category(category_value) -> void:
	if not Almanac.CATEGORIES.has(StringName(category_value)):
		return
	_category = StringName(category_value)
	_tab_id = Almanac.default_tab_id(_category)
	_page = 0
	_detail_index = 0
	_detail_tab = &""
	_view = VIEW_LIST
	_hover_id = ""
	_refresh()


## 切到某个小类标签页（同时回到第一页）
##
## ⚠ **第 58 轮：锁定的那一页切不过去**（业主：*"置灰且不可被点击"*）。
##   正常路径已经被 `_hit_test()` 拦住了（热区 `enabled = false`），
##   但这一层仍要判 —— 因为 `select_tab()` 是**公开方法**（自测 / 键盘导航 / 将来的
##   "自动跳到第一个可用页"都会调它）。`has_method` 守卫：老档案对象没有那条方法时
##   按"不拦"处理。
func select_tab(tab_id) -> void:
	var wanted := StringName(tab_id)
	if wanted == _tab_id:
		return
	if _profile != null and _profile.has_method("is_feature_unlocked"):
		if Almanac.tab_locked(_category, wanted, _profile):
			return
	for tab in Almanac.tabs(_category):
		if tab["id"] == wanted:
			_tab_id = wanted
			_page = 0
			_hover_id = ""
			_refresh()
			return


## 列表翻页（`delta` = ±1；自动夹到合法范围）
func change_page(delta: int) -> void:
	set_page(_page + delta)


## **在列表页翻页，并且**跨小类**（第 69 轮业主新需求）。
##
## 业主：*"在图鉴的类别界面中，如果同一类别（植物、僵尸、场景）下的一个子类别的
## 页面（比如植物是普通植物、融合植物、奇兵植物，僵尸是常规僵尸和 BOSS）通过
## 鼠标滚轮、左右方向键或 A、D 键滚到了顶/底，那么再往上/下滚的时候，让它滚动到
## 上一个子类别的最后一页/下一个子类别的第一页。如果子类别顶到头/尾，循环滚到
## 另一端。"*
##
## ⇒ 三步：
##   ① 当前小类**还有**上一页 / 下一页 -> 正常翻；
##   ② **到头了** -> 跨到**相邻**小类的另一端
##      （往下 -> **下一个**小类的**第一页**；往上 -> **上一个**小类的**最后一页**）；
##   ③ 小类也到头了 -> **循环**到序列的另一头
##      （`posmod()` 自然完成环绕）。
##
## ⚠ 触发方式：**鼠标滚轮**、**左右方向键**、**A / D 键**（都走这一个函数）。
##   分页按钮（「上一页 / 下一页」）**只**在当前小类内翻（它本来就是
##   "翻到最前 / 最后"的语义），不跨小类。
func _page_across_subcategories(delta: int) -> void:
	var tab_ids: Array = []
	for tab in Almanac.tabs(_category):
		tab_ids.append(tab["id"])
	if tab_ids.is_empty():
		return
	var pos := tab_ids.find(StringName(_tab_id))
	if pos < 0:
		pos = 0
	# ① 当前小类还有下一页 / 上一页 -> 正常翻
	if delta > 0 and _page < page_count() - 1:
		change_page(1)
		return
	if delta < 0 and _page > 0:
		change_page(-1)
		return
	# ② 到头了 -> 找相邻小类（`posmod()` 自然完成环绕）
	var step := 1 if delta > 0 else -1
	for i in range(1, tab_ids.size() + 1):
		var scan := posmod(pos + step * i, tab_ids.size())
		var target := StringName(tab_ids[scan])
		if target == _tab_id:
			continue
		var before := _tab_id
		select_tab(target)
		if _tab_id == before:
			# 切不过去（整页锁定）-> 试下一个
			continue
		# 切过去了 -> 定位到那一端：
		#   往下 = **下一个**小类的**第一页**；往上 = **上一个**小类的**最后一页**
		if delta < 0:
			set_page(page_count() - 1)
		else:
			set_page(0)
		return
	# ③ 所有相邻小类都切不过去 -> 循环到序列的另一头
	if delta > 0:
		set_page(0)
	else:
		set_page(page_count() - 1)


func set_page(value: int) -> void:
	var total := page_count()
	var wanted := clampi(value, 0, maxi(0, total - 1))
	if wanted == _page:
		return
	_page = wanted
	_hover_id = ""
	_refresh()


## 打开详情页（`index` = **当前标签页条目列表**里的下标）
func open_detail(index: int) -> void:
	var entries := current_entries()
	if entries.is_empty():
		return
	_detail_index = clampi(index, 0, entries.size() - 1)
	var tabs := Almanac.detail_tabs(_category, _profile)
	_detail_tab = StringName(tabs[0]["id"]) if not tabs.is_empty() else Almanac.DETAIL_BRIEF
	_view = VIEW_DETAIL
	_idle_t = 0.0
	_hover_id = ""
	# 第 57 轮：打开一条新的详情 -> 滚动归零（每条内容各从头看）
	_detail_scroll = 0.0
	_sliding = false
	_refresh()


## **跳到「融合」页里某个芯片对应的植物条目**（第 69 轮新需求 2）。
##
## 业主：*"点击融合配方中的一个植物，可以跳转到对应页面，前提是那个植物已经解锁、
## 可以查看。"* 跳过去之后**停在「简介」页**（业主确认）。
##
## ⚠ 不可查看的芯片**给提示**（"该植物尚未解锁"），**不跳**。
func _jump_to_fusion_chip(plant_id: String) -> void:
	if plant_id == "":
		return
	var plant: Resource = ContentRegistry.plant_by_id(plant_id)
	if plant == null:
		return
	if not _fusion_chip_clickable(plant_id):
		_show_hint(tr("ui.almanac.fusion_chip_locked"))
		return
	# 找到它在哪个小类、那个小类的第几个 —— 然后跳过去
	for tab in Almanac.tabs(Almanac.CATEGORY_PLANTS):
		var tab_entries: Array = tab["entries"]
		var index := tab_entries.find(plant)
		if index < 0:
			continue
		_tab_id = StringName(tab["id"])
		_detail_index = index
		# ⚠ 跳过去**停在「简介」页**（业主确认）
		var tabs := Almanac.detail_tabs(_category, _profile)
		if not tabs.is_empty():
			_detail_tab = StringName(tabs[0]["id"])
		_view = VIEW_DETAIL
		_idle_t = 0.0
		_hover_id = ""
		_detail_scroll = 0.0
		_sliding = false
		_refresh()
		return


## 详情页翻页（`delta` = -1 上一只 / +1 下一只）
##
## ⚠ 第 69 轮：**跨小类**翻条目。
##   业主：*"如果在最后一个条目向下翻，那么直接翻到下一个部分的第一个条目
##   （例如当前正在浏览最后一个常规植物时向下翻到下一个常规植物，
##   那么翻到第一个奇兵植物）。如果在第一个条目向上翻，那么直接翻到
##   最后一个部分的最后一个条目。"*
##
##   判据与顺序都在 `core/almanac.gd::navigable_step()` 里（**唯一读取模型**）——
##   它给的是"可查看条目扁平序列"上的前后一格，**跨小类时自动连续**，
##   并且**跳过锁定（不可查看）的条目**。
##
## ⚠ 跨到别的小类时，**列表页的小类标签页也要跟着切**（否则
##   "第 N / M 个"和缩略图会对不上）。
func navigate_detail(delta: int) -> void:
	var entry := _current_entry()
	if entry == null:
		return
	var target: Variant = Almanac.navigable_step(_category, entry, delta, _profile)
	if target == null or target == entry:
		return
	_goto_detail_entry(target)


## **跳到当前小类的第一个 / 最后一个可查看条目**（Shift + 方向键 /「翻到最左 / 最右」按钮）。
##
## ⚠ 第 69 轮：业主明确说「翻到最左 / 最右」按钮与 **Shift + 方向键**
##   **完全相同**，所以两者走**同一个函数**。
##   判据在 `core/almanac.gd::navigable_subclass_end()`：
##   已经在当前小类端点 -> 跨到相邻小类的另一端；跨到头尾 -> 回绕。
func navigate_detail_to_subclass_end(to_last: bool) -> void:
	var entry := _current_entry()
	if entry == null:
		return
	var target: Variant = Almanac.navigable_subclass_end(
		_category, _tab_id, entry, to_last, _profile)
	if target == null or target == entry:
		return
	_goto_detail_entry(target)


## **跳到某一条详情**（内部用：换条目 + 必要时切小类标签页）。
func _goto_detail_entry(target: Resource) -> void:
	# 找到它属于哪个小类，并把小类标签页切过去
	for tab in Almanac.tabs(_category):
		var tab_entries: Array = tab["entries"]
		var index := tab_entries.find(target)
		if index < 0:
			continue
		_tab_id = StringName(tab["id"])
		_detail_index = index
		_idle_t = 0.0
		# 第 57 轮：换条目 -> 滚动归零（每条内容各从头看）
		_detail_scroll = 0.0
		_sliding = false
		_refresh()
		return


## 切详情页的页签（简介 / 详细 / 融合 / 故事）
##
## ⚠ 第 69 轮：**锁住的页签切不过去**（业主：*"未解锁时置灰、点不动"*）。
##   判据走 `Almanac.detail_tab_locked()`（与"这个页签列不列出来"是两件事）：
##   植物的「融合」页签**永远列出来**，但融合种植功能没解锁时**点不动**。
##   —— 这样就保住了第 58 轮那条"图鉴里的融合页面依然被锁定，无法查看"。
func set_detail_tab(tab_id) -> void:
	var wanted := StringName(tab_id)
	if wanted == _detail_tab:
		return
	# ⚠ 锁住的页签：给提示条递一句话（提示条本身在第 69 轮需求 6 之二里加），
	#   但**绝不切过去**。
	if Almanac.detail_tab_locked(_category, wanted, _profile):
		_show_hint(tr("ui.almanac.fusion_locked_hint"))
		return
	for tab in Almanac.detail_tabs(_category, _profile):
		if tab["id"] == wanted:
			_detail_tab = wanted
			# 第 57 轮：切页签 -> 滚动归零（每个页签各从头看）
			_detail_scroll = 0.0
			_sliding = false
			_refresh()
			return


## 递一条提示（**第 69 轮需求 6 之二**：图鉴自己的提示条）。
##
## 口径与主菜单那套一致（`core/fading_message.gd`：定住 2.5 秒再淡出 0.5 秒）。
func _show_hint(text: String) -> void:
	_hint_text = text
	_hint_age_cs = 0.0
	queue_redraw()


## 返回上一层：详情 -> 列表 -> 总览 -> 关闭
func back() -> void:
	match _view:
		VIEW_DETAIL:
			_view = VIEW_LIST
			_hover_id = ""
			_refresh()
		VIEW_LIST:
			_view = VIEW_INDEX
			_category = &""
			_tab_id = &""
			_page = 0
			_hover_id = ""
			_refresh()
		_:
			close_panel()


## 启用 / 禁用当前这条增益（写进玩家档案并立刻落盘）。
## 返回切换后的状态；当前条目不是增益 / 已锁定时返回 null。
func toggle_current_perk():
	return toggle_perk_at(_detail_index)


## 启用 / 禁用**当前标签页里第 `index` 条**增益（列表页与详情页共用这一个落点）。
## 返回切换后的状态；不是增益 / 已锁定 / 没有档案时返回 null。
func toggle_perk_at(index: int):
	var entries := current_entries()
	if index < 0 or index >= entries.size():
		return null
	var entry: Resource = entries[index]
	if entry == null or Almanac.entry_kind(_category, entry) != Almanac.KIND_PERK:
		return null
	if _profile == null:
		_profile = ProfileManager.active()
	if _profile == null:
		return null
	if Almanac.entry_locked(_category, entry, _profile):
		return null
	var default_value := Almanac.perk_default_enabled(entry)
	var now_enabled: bool = _profile.perk_enabled(entry.id, default_value)
	_profile.set_perk_enabled(entry.id, not now_enabled, default_value)
	ProfileManager.save_active()
	_refresh()
	return not now_enabled


# ---------------------------------------------------------------------------
# 状态查询（自测 / 离屏探针用；也方便调试读数）
# ---------------------------------------------------------------------------

func current_view() -> StringName:
	return _view


func current_category() -> StringName:
	return _category


func current_tab_id() -> StringName:
	return _tab_id


func current_tab_name() -> String:
	for tab in Almanac.tabs(_category):
		if tab["id"] == _tab_id:
			return String(tab["name"])
	return ""


## 当前标签页里的全部条目（**原始数据资源**；顺序 = 图鉴显示顺序）
func current_entries() -> Array:
	return Almanac.entries_of_tab(_category, _tab_id)


## 当前页上有几张卡片（最后一页可能不满）
func page_count() -> int:
	var count := current_entries().size()
	if count <= 0:
		return 1
	return int(ceil(float(count) / float(_page_size())))


func current_page() -> int:
	return _page


func current_detail_index() -> int:
	return _detail_index


func current_detail_tab() -> StringName:
	return _detail_tab


func _current_entry() -> Resource:
	var entries := current_entries()
	if _detail_index < 0 or _detail_index >= entries.size():
		return null
	return entries[_detail_index]


## **当前标签页里的第 `index` 条**（`index` 是**条目列表**的下标，不是页内槽位）。
##
## 第 58 轮新增：建热区时要按"这一条锁没锁"决定它能不能点，
## 而那需要拿到**条目资源本身** —— 此前只有 `_current_entry()`（详情页用，
## 它读的是 `_detail_index`），列表页没有对应的取法。
func _entry_at(index: int) -> Resource:
	var entries := current_entries()
	if index < 0 or index >= entries.size():
		return null
	return entries[index]


## 当前所有可点击热区的 id（自测用）
func hotspot_ids() -> Array:
	var result: Array = []
	for item in _hotspots:
		result.append(item["id"])
	return result


## 某个热区 id 的矩形（找不到返回空 Rect2）
func hotspot_rect(id_text: String) -> Rect2:
	for item in _hotspots:
		if item["id"] == id_text:
			return item["rect"]
	return Rect2()


## 总览页四张大卡片的矩形（自测用）
func index_card_rects() -> Array:
	var result: Array = []
	for index in Almanac.CATEGORIES.size():
		result.append(_index_card_rect(index))
	return result


## 列表页当前这一页的卡片矩形（自测用；增益是"一行一条"的列表）
func list_card_rects() -> Array:
	var result: Array = []
	for slot in _page_indices().size():
		if _category == Almanac.CATEGORY_PERKS:
			result.append(_perk_row_rect(slot))
		else:
			result.append(_card_rect(slot))
	return result


## 详情页四个页签的矩形（自测用）
func detail_tab_rects() -> Array:
	var result: Array = []
	for tab in Almanac.detail_tabs(_category, _profile):
		result.append(_detail_tab_rect(tab["id"]))
	return result


## 详情页底部的翻页按钮：`{"first", "prev", "next", "last"}`（各一个 Rect2）
##
## ⚠ 第 69 轮（需求 5）：这四个按钮从**屏幕左右边缘**挪到了**页面底部**一行。
func arrow_rects() -> Dictionary:
	return _detail_pager_button_rects()


func describe() -> String:
	return "almanac open=%s view=%s category=%s tab=%s page=%d/%d detail=%d/%d" % [
		str(_open), String(_view), String(_category), String(_tab_id),
		_page + 1, page_count(), _detail_index + 1, current_entries().size()]


# ---------------------------------------------------------------------------
# 数据 -> 当前页
# ---------------------------------------------------------------------------

## 当前页要显示的下标列表（最后一页可能不满）
func _page_indices() -> Array:
	var shown := _page_size()
	var start := _page * shown
	var total := current_entries().size()
	var result: Array = []
	for index in range(start, mini(start + shown, total)):
		result.append(index)
	return result


## 每页显示多少条：植物 / 僵尸是 6×2 的卡片网格；增益是 6 行的列表（见 `PERK_ROWS_PER_PAGE`）
func _page_size() -> int:
	if _category == Almanac.CATEGORY_PERKS:
		return PERK_ROWS_PER_PAGE
	return GRID_COLS * GRID_ROWS


# ---------------------------------------------------------------------------
# 几何（全部是**唯一**的几何入口：绘制与命中判定都调它们，见工程约定 4.41）
# ---------------------------------------------------------------------------

func _k() -> float:
	return ScreenUiLayer.scale_of(_screen_ui)


## 字号：设计字号 -> 画布字号（GUI 缩放由屏幕 UI 层统一负责）
func _fs(base_size: int) -> int:
	if _screen_ui == null:
		return base_size
	return _screen_ui.font_size(base_size)


func _visible_rect() -> Rect2:
	var viewport := get_viewport()
	if viewport == null:
		return Rect2(0.0, 0.0, 480.0, 270.0)
	return viewport.get_visible_rect()


func _board_rect() -> Rect2:
	var rect := _visible_rect()
	var margin := MARGIN * _k()
	return Rect2(rect.position + Vector2(margin, margin),
		rect.size - Vector2(margin * 2.0, margin * 2.0))


func _title_rect() -> Rect2:
	var board := _board_rect()
	var width := minf(board.size.x * TITLE_WIDTH_RATIO, 336.0 * _k())
	return Rect2(
		Vector2(roundf(board.position.x + (board.size.x - width) * 0.5),
			board.position.y + 5.0 * _k()),
		Vector2(width, TITLE_HEIGHT * _k()))


func _close_rect() -> Rect2:
	var board := _board_rect()
	var size := CLOSE_SIZE * _k()
	return Rect2(Vector2(board.end.x - size.x - 4.0 * _k(), board.end.y - size.y - 3.0 * _k()),
		size)


func _back_rect() -> Rect2:
	var board := _board_rect()
	var size := BACK_SIZE * _k()
	return Rect2(board.position + Vector2(4.0 * _k(), 3.0 * _k()), size)


## 总览页四张卡片所占的区域（标题栏与关闭按钮之间）
func _index_area() -> Rect2:
	var title := _title_rect()
	var board := _board_rect()
	var top := title.end.y + 10.0 * _k()
	var bottom := _close_rect().position.y - 6.0 * _k()
	var left := board.position.x + CARD_INSET * _k()
	var right := board.end.x - CARD_INSET * _k()
	return Rect2(Vector2(left, top), Vector2(maxf(1.0, right - left), maxf(1.0, bottom - top)))


func _index_card_rect(index: int) -> Rect2:
	var area := _index_area()
	var gap := CARD_GAP * _k()
	var width := (area.size.x - gap) * 0.5
	var height := (area.size.y - gap) * 0.5
	var column := index % 2
	var row := index / 2
	return Rect2(
		Vector2(area.position.x + float(column) * (width + gap),
			area.position.y + float(row) * (height + gap)),
		Vector2(width, height))


## 分类列表页：标题行（返回 / 大类名 / 关闭）
func _list_header_rect() -> Rect2:
	var board := _board_rect()
	return Rect2(Vector2(board.position.x + 56.0 * _k(), board.position.y),
		Vector2(maxf(1.0, board.size.x - 112.0 * _k()), 22.0 * _k()))


## 小类标签行。当前大类只有 1 个标签页时返回空（不画一排只有一个按钮的标签）。
func _tab_rects() -> Array:
	var all_tabs := Almanac.tabs(_category)
	if all_tabs.size() <= 1:
		return []
	var board := _board_rect()
	var count := all_tabs.size()
	var gap := TAB_GAP * _k()
	var left := board.position.x + 4.0 * _k()
	var right := board.end.x - 4.0 * _k()
	var width := (right - left - gap * float(count - 1)) / float(count)
	var y := board.position.y + 25.0 * _k()
	var result: Array = []
	for index in count:
		result.append(Rect2(Vector2(left + float(index) * (width + gap), y),
			Vector2(width, TAB_HEIGHT * _k())))
	return result


func _tab_rect(tab_id) -> Rect2:
	var all_tabs := Almanac.tabs(_category)
	for index in all_tabs.size():
		if all_tabs[index]["id"] == tab_id:
			var rects := _tab_rects()
			if index < rects.size():
				return rects[index]
	return Rect2()


## 列表页的卡片网格区域
func _grid_rect() -> Rect2:
	var board := _board_rect()
	var top := board.position.y + 25.0 * _k()
	if not _tab_rects().is_empty():
		top = board.position.y + (25.0 + TAB_HEIGHT) * _k()
	top += 6.0 * _k()
	var bottom := _pager_row_rect().position.y - 3.0 * _k()
	return Rect2(Vector2(board.position.x + 5.0 * _k(), top),
		Vector2(maxf(1.0, board.size.x - 10.0 * _k()), maxf(1.0, bottom - top)))


func _card_rect(index_in_page: int) -> Rect2:
	var grid := _grid_rect()
	var gap := GRID_GAP * _k()
	var width := (grid.size.x - gap * float(GRID_COLS - 1)) / float(GRID_COLS)
	var height := (grid.size.y - gap * float(GRID_ROWS - 1)) / float(GRID_ROWS)
	var column := index_in_page % GRID_COLS
	var row := index_in_page / GRID_COLS
	return Rect2(Vector2(grid.position.x + float(column) * (width + gap),
		grid.position.y + float(row) * (height + gap)), Vector2(width, height))


## 增益列表里一行条目的矩形（**不是**卡片网格：一行一个，右侧带开关）
func _perk_row_rect(index_in_page: int) -> Rect2:
	var grid := _grid_rect()
	var count := maxi(1, _page_indices().size())
	var gap := GRID_GAP * _k()
	var height := minf(30.0 * _k(),
		(grid.size.y - gap * float(count - 1)) / float(count))
	return Rect2(
		Vector2(grid.position.x, grid.position.y + float(index_in_page) * (height + gap)),
		Vector2(grid.size.x, height))


## 增益列表里某一行的开关按钮
func _perk_toggle_rect(row: Rect2) -> Rect2:
	var k := _k()
	var size := Vector2(66.0 * k, 16.0 * k)
	return Rect2(Vector2(row.end.x - size.x - 6.0 * k,
		row.position.y + (row.size.y - size.y) * 0.5), size)


func _pager_row_rect() -> Rect2:
	var board := _board_rect()
	var height := 16.0 * _k()
	# ⚠ **右端要给"关闭"按钮让位**：两者都在最底下那一行。第 53 轮验收实测：
	#   分页行横跨整宽时，"下一页"箭头会压在关闭按钮上，且两个热区相交、
	#   后加的分页先被命中 —— 点关闭变成了翻页。
	var left := board.position.x + 4.0 * _k()
	var right := _close_rect().position.x - 6.0 * _k()
	return Rect2(Vector2(left, board.end.y - height - 3.0 * _k()),
		Vector2(maxf(1.0, right - left), height))


## 分页按钮：`{"prev": Rect2, "next": Rect2}`
func _pager_button_rects() -> Dictionary:
	var row := _pager_row_rect()
	var size := Vector2(18.0 * _k(), row.size.y)
	return {
		"prev": Rect2(row.position, size),
		"next": Rect2(Vector2(row.end.x - size.x, row.position.y), size),
	}


## 详情页：左侧立绘区（整块面板）
func _detail_left_rect() -> Rect2:
	var board := _board_rect()
	var top := board.position.y + 25.0 * _k()
	var height := minf(board.size.y * DETAIL_PANEL_RATIO, board.end.y - 24.0 * _k() - top)
	var width := board.size.x * DETAIL_LEFT_RATIO
	return Rect2(Vector2(board.position.x + 7.0 * _k(), top), Vector2(width, height))


## 详情页：左侧立绘区里放动画/占位图形的那一块（名字与类型条以外的部分）
func _portrait_area() -> Rect2:
	var left := _detail_left_rect()
	var name_band := 22.0 * _k()
	var bottom_band := 26.0 * _k()
	return Rect2(Vector2(left.position.x + 3.0 * _k(), left.position.y + name_band),
		Vector2(left.size.x - 6.0 * _k(),
			maxf(1.0, left.size.y - name_band - bottom_band)))


## 详情页：右侧内容板
func _detail_right_rect() -> Rect2:
	var board := _board_rect()
	var left := _detail_left_rect()
	var x := left.end.x + 6.0 * _k()
	return Rect2(Vector2(x, left.position.y),
		Vector2(maxf(1.0, board.end.x - 7.0 * _k() - x), left.size.y))


func _detail_tab_rect(tab_id) -> Rect2:
	var right := _detail_right_rect()
	var tabs := Almanac.detail_tabs(_category, _profile)
	if tabs.is_empty():
		return Rect2()
	var gap := 2.0 * _k()
	var pad := 3.0 * _k()
	var width := (right.size.x - pad * 2.0 - gap * float(tabs.size() - 1)) / float(tabs.size())
	for index in tabs.size():
		if tabs[index]["id"] != tab_id:
			continue
		return Rect2(
			Vector2(right.position.x + pad + float(index) * (width + gap),
				right.position.y + pad),
			Vector2(width, DETAIL_TAB_HEIGHT * _k()))
	return Rect2()


## 详情页：右侧内容板里页签下方的正文区
func _detail_body_rect() -> Rect2:
	var right := _detail_right_rect()
	var pad := 5.0 * _k()
	var top := right.position.y + 3.0 * _k() + DETAIL_TAB_HEIGHT * _k() + 4.0 * _k()
	return Rect2(Vector2(right.position.x + pad, top),
		Vector2(right.size.x - pad * 2.0,
			maxf(1.0, right.end.y - pad - top)))


## 详情页底部的"第 N / M 个"位置指示（右端同样给关闭按钮让位，免得文字钻到按钮下面）
##
## ⚠ 第 69 轮（需求 5）：这一行现在**与四个翻页按钮同处一行**（`_detail_pager_row_rect()`），
##   文字画在中间两个按钮之间。
func _detail_counter_rect() -> Rect2:
	var board := _board_rect()
	var right := _close_rect().position.x - 5.0 * _k()
	return Rect2(Vector2(board.position.x, board.end.y - 15.0 * _k()),
		Vector2(maxf(1.0, right - board.position.x), 13.0 * _k()))


# ---------------------------------------------------------------------------
# 第 69 轮：详情页底部的翻页行（需求 5）
# ---------------------------------------------------------------------------
#
# ⚠ 业主第 69 轮需求 5：
#   *"在植物、僵尸、场景的具体条目中，翻页按钮（向左/右翻一页，和翻到最左/右，
#     都是）应当被放在页面下方的部分，就像在所有的植物、僵尸、场景的索引界面中
#     的这些按钮一样放到页面下方。"*
#
# ⇒ 四个按钮（**最前 / 上一条 / 下一条 / 最后**）从**屏幕左右边缘**挪到
#   **页面底部的一行**，与列表页的分页行同一套做法（`_pager_row_rect()`）。
#
# ⚠ 按钮的**行为**也按需求 2 改了：
#   * 「上一条 / 下一条」= **切换条目**（不再是"滚动正文一定范围"）；
#   * 「最前 / 最后」= 与 **Shift + 方向键完全相同**（业主明确这么说）。

## 详情页底部的翻页行（与列表页的分页行同一套位置口径）。
func _detail_pager_row_rect() -> Rect2:
	var board := _board_rect()
	var height := 16.0 * _k()
	# ⚠ 右端给"关闭"按钮让位（与 `_pager_row_rect()` 同一个理由）。
	var left := board.position.x + 4.0 * _k()
	var right := _close_rect().position.x - 6.0 * _k()
	return Rect2(Vector2(left, board.end.y - height - 3.0 * _k()),
		Vector2(maxf(1.0, right - left), height))


## 详情页底部翻页行的四个按钮：
## `{"first": 最前, "prev": 上一条, "next": 下一条, "last": 最后}`
func _detail_pager_button_rects() -> Dictionary:
	var row := _detail_pager_row_rect()
	var k := _k()
	var size := Vector2(18.0 * _k(), row.size.y)
	# 左边两个：最前 / 上一条（**最前**在最外侧）
	var first := Rect2(row.position, size)
	var prev := Rect2(Vector2(row.position.x + size.x + 2.0 * k, row.position.y), size)
	# 右边两个：下一条 / 最后（**最后**在最外侧）
	var next := Rect2(Vector2(row.end.x - size.x * 2.0 - 2.0 * k, row.position.y), size)
	var last := Rect2(Vector2(row.end.x - size.x, row.position.y), size)
	return {"first": first, "prev": prev, "next": next, "last": last}


## 详情页左栏底部的类型条 / 增益开关
func _detail_bottom_bar_rect() -> Rect2:
	var left := _detail_left_rect()
	var bar_height := 18.0 * _k()
	return Rect2(
		Vector2(left.position.x + 8.0 * _k(), left.end.y - bar_height - 5.0 * _k()),
		Vector2(left.size.x - 16.0 * _k(), bar_height))


# ---------------------------------------------------------------------------
# 热区（与绘制共用同一套几何函数）
# ---------------------------------------------------------------------------

func _add_hotspot(id_text: String, rect: Rect2, enabled: bool = true) -> void:
	_hotspots.append({"id": id_text, "rect": rect, "enabled": enabled})


func _rebuild_hotspots() -> void:
	_hotspots.clear()
	if not _open:
		return
	match _view:
		VIEW_INDEX:
			for index in Almanac.CATEGORIES.size():
				_add_hotspot(HID_CATEGORY + String(Almanac.CATEGORIES[index]),
					_index_card_rect(index))
			_add_hotspot(HID_CLOSE, _close_rect())
		VIEW_LIST:
			_add_hotspot(HID_BACK, _back_rect())
			_add_hotspot(HID_CLOSE, _close_rect())
			var tab_rects := _tab_rects()
			var all_tabs := Almanac.tabs(_category)
			for index in mini(tab_rects.size(), all_tabs.size()):
				# ⚠ 第 58 轮：**整页都没解锁的标签页不可点击**（业主：*"如果一个标签页里的
				#   所有植物都没有被解锁，那么这个标签页置灰且不可被点击，但不隐藏"*）。
				#   `enabled = false` 让 `_hit_test()` 跳过它（见 `_add_hotspot()`）。
				var tab_locked := Almanac.tab_locked(_category, all_tabs[index]["id"], _profile)
				_add_hotspot(HID_TAB + String(all_tabs[index]["id"]), tab_rects[index],
					not tab_locked)
			for slot in _page_indices().size():
				var entry_index := int(_page_indices()[slot])
				if _category == Almanac.CATEGORY_PERKS:
					var row := _perk_row_rect(slot)
					_add_hotspot(HID_CARD + str(entry_index), row)
					# 开关比整行"更靠上"：后加的会先被命中（见 `_hit_test()`）
					_add_hotspot(HID_PERK_TOGGLE + str(entry_index),
						_perk_toggle_rect(row))
				else:
					# ⚠ 第 58 轮：**未解锁的条目不可点击**（业主：*"置灰且无法点击查看详述"*）。
					#   注意**只**禁用"打开详情"这一步：条目仍然出现在列表里（不隐藏），
					#   仍然会画出来（画的那一半在 `_draw_entry_card()`）。
					var card_entry := _entry_at(entry_index)
					var card_locked := Almanac.entry_locked(_category, card_entry, _profile)
					_add_hotspot(HID_CARD + str(entry_index), _card_rect(slot), not card_locked)
			if page_count() > 1:
				var pager := _pager_button_rects()
				_add_hotspot(HID_PAGE_PREV, pager["prev"], _page > 0)
				_add_hotspot(HID_PAGE_NEXT, pager["next"], _page < page_count() - 1)
		VIEW_DETAIL:
			_add_hotspot(HID_BACK, _back_rect())
			_add_hotspot(HID_CLOSE, _close_rect())
			for tab in Almanac.detail_tabs(_category, _profile):
				_add_hotspot(HID_DETAIL_TAB + String(tab["id"]),
					_detail_tab_rect(tab["id"]))
			var count := current_entries().size()
			# ⚠ 第 69 轮（需求 5）：四个翻页按钮**挪到页面底部**的翻页行里。
			var pager := _detail_pager_button_rects()
			var has_entries := Almanac.navigable_count(_category, _profile) > 1
			_add_hotspot(HID_ARROW_PREV, pager["prev"], has_entries)
			_add_hotspot(HID_ARROW_NEXT, pager["next"], has_entries)
			_add_hotspot(HID_FIRST, pager["first"], has_entries)
			_add_hotspot(HID_FIRST_LAST, pager["last"], has_entries)
			# ⚠ 第 69 轮（新需求 2）：「融合」页里配方上的植物芯片**可点击**
			#   （跳到那株植物的条目；不可查看的不可点）。
			if _detail_tab == Almanac.DETAIL_FUSION:
				_add_fusion_chip_hotspots()
			var entry := _current_entry()
			if entry != null and Almanac.entry_kind(_category, entry) == Almanac.KIND_PERK:
				var locked: bool = Almanac.entry_locked(_category, entry, _profile)
				_add_hotspot(HID_PERK_TOGGLE_DETAIL, _detail_bottom_bar_rect(), not locked)


## 命中哪个热区（`""` = 没命中）。后加的热区先判（"浮层在上"）。
##
## ⚠ **第 58 轮：`enabled = false` 的热区一律跳过**（业主：置灰且不可点击）。
##   在这里判而不是在每个 `_activate()` 分支里判 —— 于是"置灰 = 点不动"只有**一处**，
##   新增禁用热区时不会漏掉某一处。
func _hit_test(pos: Vector2) -> String:
	for index in range(_hotspots.size() - 1, -1, -1):
		var item: Dictionary = _hotspots[index]
		if not bool(item.get("enabled", true)):
			continue
		if (item["rect"] as Rect2).has_point(pos):
			return String(item["id"])
	return ""


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

## **跟踪"空格键当前按着吗"**（第 69 轮）。
##
## ⚠ 空格**不是修饰键** ⇒ 滚轮事件里没有它的标志位 ⇒ 只能自己跟踪。
##   `_input()` 比 `_unhandled_key_input()` **更早、更全**（它先于 GUI 处理，
##   而且**被聚焦控件吃掉的事件它也看得到**）⇒ 用它最稳。
##
## ⚠ 这里**只记状态、不吃事件**（不调 `accept_event()`）——
##   否则会把别的面板的按键也吞掉。
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.keycode == KEY_SPACE:
			_key_space = key.pressed


func _gui_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		var found := _hit_test((event as InputEventMouseMotion).position)
		if found != _hover_id:
			_hover_id = found
			queue_redraw()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			# ⚠ 修饰键**直接读事件自带的标志位**（见 `_on_wheel()` 的说明）
			_on_wheel(-1, mouse.ctrl_pressed, mouse.shift_pressed)
			accept_event()
			return
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_on_wheel(1, mouse.ctrl_pressed, mouse.shift_pressed)
			accept_event()
			return
		# ⚠ **第 57 轮：鼠标右键 = 返回上一级**（业主：*"我希望在图鉴界面中，
		#   单击鼠标右键和按esc键一样，也可以用来"返回上一级"*"）。
		#   与 `back()` 是**同一个动作**（详情 -> 列表 -> 总览 -> 关闭）。
		# ⚠ **右键不吃掉左键的点击**：右键在弹窗式界面里常常是"取消"的意思，
		#   但它**不应该**抢走左键的命中（`accept_event()` 放在命中判断之后）。
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			back()
			return
		# ── 第 57 轮：**拖曳滚动**（鼠标左键拖 / 手指拖）─────────────
		# 业主要求："可以使用滚动条（可用鼠标滚轮滚动）+也可用鼠标或手指拖曳"。
		# ⚠ **在正文区里**按下才进入拖曳；按下时先记下起点，
		#   移动超过阈值（`_DRAG_THRESHOLD`）才算"拖"（否则就是一次点击）。
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			if _view == VIEW_DETAIL and _detail_body_rect().has_point(mouse.position):
				_dragging = true
				_drag_start = mouse.position
				_drag_start_scroll = _detail_scroll
				_sliding = false
				accept_event()
				return
			var hit := _hit_test(mouse.position)
			if hit == "":
				return
			accept_event()
			_activate(hit)
			return
		# 松开左键 -> 结束拖曳
		if not mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT and _dragging:
			_dragging = false
			accept_event()
			return
		return
	if event is InputEventMouseMotion:
		# 第 57 轮：**拖曳中** -> 按手指/鼠标的移动量滚动
		if _dragging and _view == VIEW_DETAIL:
			var motion := event as InputEventMouseMotion
			var delta := motion.position.y - _drag_start.y
			if absf(delta) >= _DRAG_THRESHOLD:
				_detail_scroll = clampf(_drag_start_scroll - delta, 0.0,
					maxf(0.0, _detail_scroll_max))
				queue_redraw()
			accept_event()
			return
		return
	if event is InputEventScreenDrag:
		# 第 57 轮：**手指拖曳**（触屏）。与鼠标拖曳同一套逻辑。
		if _view == VIEW_DETAIL:
			var drag := event as InputEventScreenDrag
			if not _dragging:
				_dragging = true
				_drag_start = drag.position
				_drag_start_scroll = _detail_scroll
			_detail_scroll = clampf(_drag_start_scroll - (drag.position.y - _drag_start.y),
				0.0, maxf(0.0, _detail_scroll_max))
			queue_redraw()
			accept_event()
			return
		return
	if event is InputEventScreenTouch:
		# 第 57 轮：手指抬起 -> 结束拖曳
		var touch := event as InputEventScreenTouch
		if not touch.pressed and _dragging:
			_dragging = false
			accept_event()
		return


## 滚轮：列表页翻页；**详情页滚动正文**（第 57 轮起）。
##
## ⚠ 第 57 轮：详情页不再用滚轮"切换条目"了 —— 业主要求详细介绍界面
##   **可以滚动**（滚轮 / 拖曳），翻页改由**翻页按钮**负责（并带滑动动画）。
##   切换条目仍然可以用**左右方向键**（见 `_unhandled_key_input()`）。
## 滚轮。
##
## ⚠ 第 69 轮（业主新需求）：**滚轮的分工由一个常量控制** ——
##   两种方案，业主选了 **B**（*"我发现 B 的实际使用体验会更好一些"*）：
##
##   | 方案 | 什么都不按 | 按住 Ctrl |
##   |---|---|---|
##   | **A** | **滚正文** | **翻页签** |
##   | **B**（当前） | **翻页签** | **滚正文** |
##
##   ⇒ `WHEEL_MODE` 就是那个常量：`WHEEL_MODE_TEXT` = A，`WHEEL_MODE_TAB` = B。
##
##   ⚠ **空格 / Shift 两条分支与方案无关**（两种方案下都一样）：
##     **空格** = 翻条目；**Shift** = 跳到当前小类的首 / 末。
##
## ⚠ **拖曳滚动文字**（鼠标或手指）**永远可用** ——
##   业主：*"无论如何，应当支持用鼠标或触控来拖曳文字来实现滚动文字的操作
##   （绝大多数情况下，文字不需要滚动，一屏就能显示完）。"*
##   它走的是 `_gui_input()` 的拖曳分支，**与滚轮方案无关**。
##
## ⚠ 滚轮**向上**（`delta < 0`）= **上一条 / 上一页签 / 最前**；
##   **向下**（`delta > 0`）= **下一条 / 下一页签 / 最后**。
##
## ⚠ **Ctrl / Shift 直接读滚轮事件自带的标志位**
##   （`InputEventMouseButton` 继承自 `InputEventWithModifiers`，
##   自带 `ctrl_pressed` / `shift_pressed`）——
##   ⚠ **不要用 `Input.is_key_pressed()`**：实测（Godot 4.7）它**读不到
##   `Input.parse_input_event()` 送进去的合成事件**，自测探针根本没法测。
##
## ⚠ 第 69 轮**顺带修了一个老 bug**：滚轮滚动正文的**方向是反的** ——
##   `_scroll_by()` 的约定是"**向下为正**"（`_detail_scroll` 越大 = 看得越下面），
##   而原来这里传的是 `-delta` ⇒ **滚轮往下 = 往上滚**，而且**在正文顶部时
##   往下滚什么都不会发生**（被 `clampf()` 夹在 0）。⇒ 改成 `+delta`。
##
## ⚠ 第 69 轮**顺带修了一个老 bug**：滚轮滚动正文的**方向是反的** ——
##   `_scroll_by()` 的约定是"**向下为正**"（`_detail_scroll` 越大 = 看得越下面），
##   而原来这里传的是 `-delta` ⇒ **滚轮往下 = 往上滚**，而且**在正文顶部时
##   往下滚什么都不会发生**（被 `clampf()` 夹在 0）。
##   ⇒ 改成 `+delta`（滚轮往下 = 往下滚）。
func _on_wheel(delta: int, ctrl: bool = false, shift: bool = false) -> void:
	match _view:
		VIEW_LIST:
			# ⚠ 列表页：滚轮 = **翻页**，并且**跨小类**（业主新需求）
			_page_across_subcategories(delta)
		VIEW_DETAIL:
			# ── 修饰键分支（与方案无关）─────────────────────────
			if shift:
				# Shift + 滚轮 = 跳到当前小类的首 / 末（向上=最前，向下=最后）
				navigate_detail_to_subclass_end(delta > 0)
				return
			if _space_held():
				# 空格 + 滚轮 = 翻条目（向上=上一条，向下=下一条）
				navigate_detail(1 if delta > 0 else -1)
				return
			# ── 方案分支（`WHEEL_MODE` 决定）────────────────────
			if WHEEL_MODE == WHEEL_MODE_TAB:
				# **B**：什么都不按 = **翻页签**；Ctrl + 滚轮 = **滚正文**
				if ctrl:
					_scroll_by(float(delta) * _scroll_step())
				else:
					_step_detail_tab(1 if delta > 0 else -1)
				return
			# **A**：什么都不按 = **滚正文**；Ctrl + 滚轮 = **翻页签**
			if ctrl:
				_step_detail_tab(1 if delta > 0 else -1)
			else:
				_scroll_by(float(delta) * _scroll_step())


## **空格键当前按着吗**（滚轮的"翻条目"分支要用）。
##
## ⚠ 空格**不是修饰键** ⇒ 滚轮事件里没有它的标志位 ⇒ 只能**自己跟踪**
##   （`_input()` 里记，见 `_key_space`）。
func _space_held() -> bool:
	return _key_space


## **滚轮滚一格的距离**（虚拟像素）。
func _scroll_step() -> float:
	return 12.0 * _k()


## **把滚动偏移移动 `amount`**（向下为正；会自动夹到合法范围）。
##
## ⚠ 滚动时会**取消进行中的滑动动画**（玩家手动滚 = 他想自己控制）。
func _scroll_by(amount: float) -> void:
	if _view != VIEW_DETAIL:
		return
	_sliding = false
	_detail_scroll = clampf(_detail_scroll + amount, 0.0, maxf(0.0, _detail_scroll_max))
	queue_redraw()


## **开始一次滑动动画**（滚到 `target`）。
##
## ⚠ `target` 会被夹到合法范围；已经在那个位置附近就不动（免得点了没反应）。
func _start_slide_to(target: float) -> void:
	var goal := clampf(target, 0.0, maxf(0.0, _detail_scroll_max))
	if absf(goal - _detail_scroll) < 0.5:
		_detail_scroll = goal
		queue_redraw()
		return
	_slide_from = _detail_scroll
	_slide_to = goal
	_slide_elapsed = 0.0
	_sliding = true
	set_process(true)
	queue_redraw()


## **翻到最前 / 最后**（第 57 轮：新增的两个按钮）。
func _scroll_to_first() -> void:
	_start_slide_to(0.0)


func _scroll_to_last() -> void:
	_start_slide_to(_detail_scroll_max)


## **翻到上/下一条**（左右翻页按钮）：**不是换条目**，而是"滚动一定范围"。
##
## ⚠ 第 57 轮：业主要求"翻页按钮依然保留，每次点击时滚动一定范围"——
##   因此按钮**不再切换条目**（切换条目交给左右方向键与最前/最后按钮之外的场合）。
##   滚动量 = 一屏的 80%（留一点重叠，玩家能看出是"接着往下看"）。
func _page_scroll(delta: int) -> void:
	var body := _detail_body_rect()
	_start_slide_to(_detail_scroll + float(delta) * body.size.y * 0.8)


## 键盘（**第 69 轮重新分工**）。
##
## ⚠ 业主第 69 轮的新需求 1：
##   *"方向键：改成上下键（或者W、S键）用来切换页签。左右键（或者A、D键）
##     用来切换条目。Shift+方向键（或WASD）依然是切换到最前/最后一个。"*
##   以及业主对 Ctrl 的答复：**Ctrl 保留**为"切页签"的别名。
##
## | 输入 | 行为 |
## |---|---|
## | `←` / `A` | **上一条**条目（跨小类时连续） |
## | `→` / `D` | **下一条**条目（跨小类时连续） |
## | `↑` / `W` | **上一个**页签（简介 / 详细 / 融合(若有) / 故事） |
## | `↓` / `S` | **下一个**页签 |
## | `Ctrl` + 上面任意 | **同 ↑ / ↓**（Ctrl 是页签切换的别名） |
## | `Shift` + `←` / `→` / `A` / `D` | 跳到当前小类的**最后一个**条目 |
## | `Shift` + `↑` / `↓` / `W` / `S` | 跳到当前小类的**第一个**条目 |
## | `Esc` | 返回上一层 |
##
## ⚠ **页签切换在两端时的溢出**（业主第 69 轮）：
##   *"如果在第一页（通常是"简介"）向上翻 / 在最后一页（通常是"故事"）向下翻，
##     那么翻到上/下一个植物（或僵尸、场景等）。"*
##   ⇒ `↑` 到头 -> 上一条条目（**停在同一个页签** —— 业主答复："停在最近的"）；
##     `↓` 到头 -> 下一条条目。
##
## ⚠ **锁住的页签要跳过**（业主：*"Ctrl 翻页跳过"*）——
##   「融合」页签没解锁时，`↑` / `↓` 直接跳过它。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE:
		back()
		accept_event()
		return
	# ── 修饰键 ──────────────────────────────────────────────────
	var ctrl := key.ctrl_pressed
	var shift := key.shift_pressed
	# ── 方向：上 / 下 = 切页签；左 / 右 = 切条目 ─────────────────
	# ⚠ `W` / `S` / `A` / `D` 与方向键**等价**（业主新需求 1）。
	match key.keycode:
		KEY_LEFT, KEY_A:
			if _view != VIEW_DETAIL:
				# ⚠ 列表页：左右键**翻页**，并且**跨小类**（业主新需求）。
				#   详情页里左右键才是"切换条目"（新需求 1）。
				if _view == VIEW_LIST:
					_page_across_subcategories(-1)
					accept_event()
				return
			if ctrl:
				# Ctrl + 左 = **上一个页签**（Ctrl 是"切页签"的别名，见上）
				_step_detail_tab(-1)
			elif shift:
				# Shift + 左 = 当前小类的**最前**（第一个）
				navigate_detail_to_subclass_end(false)
			else:
				navigate_detail(-1)
			accept_event()
		KEY_RIGHT, KEY_D:
			if _view != VIEW_DETAIL:
				if _view == VIEW_LIST:
					_page_across_subcategories(1)
					accept_event()
				return
			if ctrl:
				# Ctrl + 右 = **下一个页签**
				_step_detail_tab(1)
			elif shift:
				# Shift + 右 = 当前小类的**最后**（最后一个）
				navigate_detail_to_subclass_end(true)
			else:
				navigate_detail(1)
			accept_event()
		KEY_UP, KEY_W:
			if _view != VIEW_DETAIL:
				return
			if shift:
				# Shift + 上 = 当前小类的**最前**（第一个）
				#   ⚠ 口径统一：**上 / 左 = 最前，下 / 右 = 最后**。
				navigate_detail_to_subclass_end(false)
			else:
				_step_detail_tab(-1)
			accept_event()
		KEY_DOWN, KEY_S:
			if _view != VIEW_DETAIL:
				return
			if shift:
				# Shift + 下 = 当前小类的**最后**（最后一个）
				navigate_detail_to_subclass_end(true)
			else:
				_step_detail_tab(1)
			accept_event()


## **在详情页的页签之间翻一格**（`delta` = -1 上一页 / +1 下一页）。
##
## ⚠ 业主第 69 轮：
##   *"如果在第一页（通常是"简介"）向上翻 / 在最后一页（通常是"故事"）向下翻，
##     那么翻到上/下一个植物（或僵尸、场景等）。"*
##   ⇒ **到头就溢出到相邻条目**。
##
## ⚠ **落在哪一个页签上**（第 70 轮业主更正）：
##   *"……目前向上/向下翻的效果是翻到上一个/下一个植物条目中的相同页签。
##     预期为翻到上一个/下一个植物条目中的最后一个/第一个页签。"*
##   ⇒ **往下翻 -> 下一个条目的第一个页签；往上翻 -> 上一个条目的最后一个页签**
##   （落点由 `Almanac.detail_tab_edge()` 算，见那里的说明）。
##
## ⚠ **锁住的页签要跳过**（业主：*"Ctrl 翻页跳过"*）——
##   「融合」页签没解锁时，`↑` / `↓` 直接跳过它。
func _step_detail_tab(delta: int) -> void:
	var tabs := Almanac.detail_tabs(_category, _profile)
	if tabs.is_empty():
		return
	# ① 当前页签在清单里的下标
	var index := -1
	for i in tabs.size():
		if tabs[i]["id"] == _detail_tab:
			index = i
			break
	if index < 0:
		set_detail_tab(tabs[0]["id"])
		return
	# ② 往目标方向找第一个**能看**的页签
	# ⚠ **不环绕** —— 到了头就该**溢出到相邻条目**（业主第 69 轮），
	#   而不是绕回另一头。所以扫描范围只在"方向那一侧"。
	var step := 1 if delta > 0 else -1
	var scan := index
	for i in tabs.size():
		scan += step
		if scan < 0 or scan >= tabs.size():
			break
		var wanted: StringName = tabs[scan]["id"]
		if Almanac.detail_tab_locked(_category, wanted, _profile):
			continue
		if wanted == _detail_tab:
			continue
		set_detail_tab(wanted)
		return
	# ③ 所有页签都跳过了（只剩当前这一个能看）-> 维持现状
	# ④ **到头了**：溢出到相邻条目
	var entry := _current_entry()
	if entry == null:
		return
	var target: Variant = Almanac.navigable_step(_category, entry, delta, _profile)
	if target == null or target == entry:
		return
	# ⚠ 第 70 轮：溢出后落在**相邻条目的端点页签**上 ——
	#   往下翻 -> 下一个条目的**第一个**页签；
	#   往上翻 -> 上一个条目的**最后一个**页签。
	#   （第 69 轮原本落在"相同页签"，那是业主现在更正掉的。）
	# ⚠ **先算好目标页签再跳条目** —— 跳过去之后 `_detail_tab` 就变了，
	#   算不出"该落到哪一页"了。
	var edge_tab := Almanac.detail_tab_edge(_category, delta, _profile)
	_goto_detail_entry(target)
	set_detail_tab(edge_tab)


## 热区 id 的前缀。
##
## ⚠ 为什么写成常量而不是每处一个 `"category:"` 字面量：`--verify` 会扫描代码里的
##   `tr("…")` 来核对翻译键是否存在，而 `.substr("category:".length())` 这种写法里
##   **恰好含有 `tr("`**（`subs` + `tr(`），会被误判成一条翻译键（第 53 轮实测报了
##   5 条假问题）。收成常量之后既不会误伤，也方便统一改前缀。
const HID_CATEGORY := "category:"
const HID_TAB := "tab:"
const HID_CARD := "card:"
const HID_DETAIL_TAB := "detail_tab:"
const HID_PERK_TOGGLE := "perk_toggle:"
const HID_CLOSE := "close"
const HID_BACK := "back"
const HID_PAGE_PREV := "page:prev"
const HID_PAGE_NEXT := "page:next"
const HID_ARROW_PREV := "arrow:prev"
const HID_ARROW_NEXT := "arrow:next"
## 第 69 轮新需求 2：**融合配方里的植物芯片**（后接植物 id）
const HID_FUSION_CHIP := "fusion_chip:"
## 第 57 轮：**"翻到最前 / 翻到最后"**两个按钮的热区
const HID_FIRST := "first"
const HID_FIRST_LAST := "first_last"
## 详情页左栏开关的热区（没有下标；列表页的开关是 `perk_toggle:<条目下标>`）
const HID_PERK_TOGGLE_DETAIL := "perk_toggle"


## 执行一个热区动作
func _activate(id_text: String) -> void:
	if id_text == HID_CLOSE:
		close_panel()
		return
	if id_text == HID_BACK:
		back()
		return
	if id_text.begins_with(HID_CATEGORY):
		open_category(StringName(id_text.substr(HID_CATEGORY.length())))
		return
	if id_text.begins_with(HID_TAB):
		select_tab(StringName(id_text.substr(HID_TAB.length())))
		return
	if id_text.begins_with(HID_CARD):
		open_detail(int(id_text.substr(HID_CARD.length())))
		return
	if id_text == HID_PAGE_PREV:
		change_page(-1)
		return
	if id_text == HID_PAGE_NEXT:
		change_page(1)
		return
	if id_text.begins_with(HID_DETAIL_TAB):
		set_detail_tab(StringName(id_text.substr(HID_DETAIL_TAB.length())))
		return
	# ⚠ 第 69 轮（新需求 2）：点「融合」页里的植物芯片 -> **跳到那株植物的条目**。
	#   跳过去之后**停在「简介」页**（业主确认）。
	if id_text.begins_with(HID_FUSION_CHIP):
		_jump_to_fusion_chip(String(id_text.substr(HID_FUSION_CHIP.length())))
		return
	# ⚠ 第 69 轮（需求 2）：这四个按钮**切换条目**了（不再是"滚动正文一定范围"）。
	#   「上一条 / 下一条」= 上一条 / 下一条（跨小类时连续）；
	#   「最前 / 最后」= 与 **Shift + 方向键完全相同**（业主明确这么说）。
	if id_text == HID_ARROW_PREV:
		navigate_detail(-1)
		return
	if id_text == HID_ARROW_NEXT:
		navigate_detail(1)
		return
	if id_text == HID_FIRST:
		navigate_detail_to_subclass_end(false)
		return
	if id_text == HID_FIRST_LAST:
		navigate_detail_to_subclass_end(true)
		return
	if id_text == HID_PERK_TOGGLE_DETAIL:
		toggle_perk_at(_detail_index)
		return
	if id_text.begins_with(HID_PERK_TOGGLE):
		toggle_perk_at(int(id_text.substr(HID_PERK_TOGGLE.length())))
		return


func _process(delta: float) -> void:
	# 第 57 轮：**翻页的滑动动画**（业主：*"翻页和翻到最前/后的按钮在被点击后
	#   不是生硬地无动画直接翻页，而是快速滑动页面"*）。
	#   动画跑完之前不接受新的滚动输入（否则两处会互相抢）。
	if _sliding:
		_slide_elapsed += delta
		var t := clampf(_slide_elapsed / maxf(0.01, _slide_duration), 0.0, 1.0)
		_detail_scroll = lerpf(_slide_from, _slide_to, _ease_out(t))
		if t >= 1.0:
			_sliding = false
			_detail_scroll = _slide_to
		queue_redraw()
	# 只有详情页的立绘 idle 需要每帧跑；只重画立绘那一小块
	_idle_t += delta
	if _portrait_layer != null:
		_portrait_layer.queue_redraw()
	# ⚠ 第 69 轮：**提示条也要走时间**（定住 -> 淡出 -> 消失）。
	#   它自己会 `queue_redraw()`，因此**不用**每帧都重画整块面板。
	if _hint_text != "":
		_hint_age_cs += delta * 100.0
		if _hint_age_cs >= HINT_HOLD_CS + HINT_FADE_CS:
			_hint_text = ""
			_hint_age_cs = 0.0
		queue_redraw()


## **翻页滑动动画的缓动**（快出慢入，接近"快速滑动"的手感）。
static func _ease_out(t: float) -> float:
	var inv := 1.0 - t
	return 1.0 - inv * inv * inv


# ---------------------------------------------------------------------------
# 绘制总入口
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not _open:
		return
	# 整块不透明底：图鉴是"另一个界面"，不是半透明浮层
	draw_rect(_visible_rect(), COLOR_BOARD, true)
	match _view:
		VIEW_INDEX:
			_draw_index_page()
		VIEW_LIST:
			_draw_list_page()
		VIEW_DETAIL:
			_draw_detail_page()
			# 第 57 轮：详情页画完之后**重建一次热区** ——
			# "翻到最前 / 翻到最后"两个按钮的**可用性**取决于
			# `_detail_scroll` / `_detail_scroll_max`（它们是在绘制正文时量出来的），
			# 而热区是在绘制**之前**建的。顺序反了就永远是"灰的"。
			_rebuild_hotspots()
	# ⚠ 第 69 轮：**提示条画在最上层**（它要盖住底下的一切）。
	_draw_hint()


## **图鉴的提示条**（第 69 轮需求 6 之二）。
##
## 用来告诉玩家"你点了但点不动"（例：融合页签没解锁）。
## 口径与主菜单那套一致（`core/fading_message.gd` / `ui/main_menu.gd::_draw_message()`）：
## 定住 2.5 秒 -> 淡出 0.5 秒 -> 消失。
func _draw_hint() -> void:
	if _hint_text == "":
		return
	var k := _k()
	var font := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	if font == null:
		return
	var size := _fs(8)
	var visible_rect := get_viewport().get_visible_rect()
	if visible_rect.size.x <= 0.0:
		visible_rect = _visible_rect()
	var center_x := visible_rect.position.x + visible_rect.size.x * 0.5
	# 放在**底部**（正文区的下方），别挡住正在看的内容
	var baseline := visible_rect.position.y + visible_rect.size.y - 14.0 * k
	# 不透明度：定住阶段 1.0，之后线性淡出
	var alpha := 1.0
	if _hint_age_cs > HINT_HOLD_CS:
		alpha = clampf(1.0 - (_hint_age_cs - HINT_HOLD_CS) / HINT_FADE_CS, 0.0, 1.0)
	var fill := COLOR_TEXT_LIGHT
	fill.a *= alpha
	var outline := COLOR_TEXT_SHADOW
	outline.a *= alpha
	TextDraw.draw_centered_on(self, font, _hint_text, center_x, baseline, size,
		fill, maxi(1, int(round(2.0 * k))), outline)


# ---------------------------------------------------------------------------
# 通用绘制小工具
# ---------------------------------------------------------------------------

## 圆角矩形（PVZ 3 的界面大量使用圆角面板）。`radius` / `border` 都是画布像素。
##
## ⚠ 详情页的立绘层是**独立的子控件**、在它自己的 `draw` 信号里画 —— 那时
##   `self.draw_*()` 是**非法**的（引擎会报 "Drawing is only allowed inside this
##   node's _draw()"）。因此真正的实现是 `_draw_round_on(canvas, ...)`，
##   本函数只是"画在自己身上"的那个常用重载。
func _draw_round(rect: Rect2, fill: Color, radius: float,
		border: Color = Color(0, 0, 0, 0), border_width: float = 0.0) -> void:
	_draw_round_on(_target(), rect, fill, radius, border, border_width)


## **当前该画到哪个画布**（第 57 轮：正文期间 = 裁剪层，其余时候 = 面板自己）。
func _target() -> CanvasItem:
	return _canvas if _canvas != null else self


## 在任意 `CanvasItem` 上画一个圆角矩形（见 `_draw_round()` 的说明）
func _draw_round_on(canvas: CanvasItem, rect: Rect2, fill: Color, radius: float,
		border: Color = Color(0, 0, 0, 0), border_width: float = 0.0) -> void:
	if canvas == null:
		return
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(maxi(0, int(round(radius))))
	if border_width > 0.0 and border.a > 0.0:
		box.set_border_width_all(maxi(1, int(round(border_width))))
		box.border_color = border
	canvas.draw_style_box(box, rect)


## 一行字（`centered` = 在矩形里水平居中；否则左对齐到 `rect.position.x`）
func _draw_line(font: Font, text: String, rect: Rect2, font_size: int, color: Color,
		centered: bool = true, outline_width: int = 0,
		outline_color: Color = COLOR_TEXT_SHADOW) -> void:
	if font == null or text == "":
		return
	var canvas := _target()
	if centered:
		TextDraw.draw_centered_in(canvas, font, text, rect, font_size, color,
			outline_width, outline_color)
	else:
		var baseline := rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5 \
			+ font.get_ascent(font_size)
		TextDraw.draw(canvas, font, text,
			TextDraw.baseline_left_aligned(font, text, rect.position.x, baseline, font_size),
			font_size, color, outline_width, outline_color)


## 多行段落（左对齐 + 自动折行 + 自动裁到 `rect` 里；返回实际画了几行）
## 画一段自动换行的文字。返回**画了几行**。
##
## ⚠ **第 57 轮新增参数 `clip_to_rect`**：详情页的正文现在**可以滚动**了，
##   因此那一处**不能**再按 `rect.size.y` 截断（截断了就滚不到后面的内容）。
##   `clip_to_rect = false` 时**画全部行**（超出部分由调用方用遮罩挡住）。
##   其它调用点保持原样（`true` = 截断 + 省略号）。
func _draw_paragraph(font: Font, text: String, rect: Rect2, font_size: int,
		color: Color, clip_to_rect: bool = true) -> int:
	if font == null or text == "" or rect.size.y <= 0.0:
		return 0
	var lines := TextDraw.wrap_lines(font, text, font_size, rect.size.x)
	if lines.is_empty():
		return 0
	var advance := TextDraw.line_advance(font_size)
	var ascent := font.get_ascent(font_size)
	var max_lines := maxi(0, int(floor(rect.size.y / advance)))
	if max_lines == 0 and clip_to_rect:
		return 0
	var shown := lines.size()
	if clip_to_rect:
		shown = mini(lines.size(), max_lines)
	for index in shown:
		var line := String(lines[index])
		if clip_to_rect and index == shown - 1 and shown < lines.size():
			line += "…"     # 太长时最后一行给个省略号（不滚动的地方仍是这样）
		var baseline := rect.position.y + advance * float(index) + ascent
		TextDraw.draw(_target(), font, line,
			TextDraw.baseline_left_aligned(font, line, rect.position.x, baseline, font_size),
			font_size, color)
	return shown


## 占位形状（与 `gameplay/placeholder_visual.gd` 的四种形状同一套记号）。
## 描边画在内侧，因此图形占用尺寸不超过 `rect`。
##
## ⚠ 第 69 轮修：**必须画到 `_target()`，不能写死 `self`**。
##   详情页正文期间 `_target()` = 裁剪层 `_detail_body_layer`（第 57 轮），
##   在别人的 draw 信号里调 `self.draw_*()` 会被引擎**静默丢弃** ——
##   这正是「融合」页配方只显示色块、不显示植物图标的原因。
##   列表页上 `_target()` 恰好等于 `self`，因此对原有调用点无副作用。
##
## 立绘层在自己的 `draw` 信号里画时，用 `_draw_shape_on(canvas, ...)` 显式指定。
func _draw_shape(rect: Rect2, shape: StringName, fill: Color,
		outline: Color, outline_width: float) -> void:
	_draw_shape_on(_target(), rect, shape, fill, outline, outline_width)


func _draw_shape_on(canvas: CanvasItem, rect: Rect2, shape: StringName, fill: Color,
		outline: Color, outline_width: float) -> void:
	if canvas == null:
		return
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	match StringName(shape):
		&"circle":
			var radius := minf(rect.size.x, rect.size.y) * 0.5
			var center := rect.get_center()
			canvas.draw_circle(center, radius, outline)
			if radius - outline_width > 0.0:
				canvas.draw_circle(center, radius - outline_width, fill)
		&"star":
			var star_radius := minf(rect.size.x, rect.size.y) * 0.5
			var center := rect.get_center()
			canvas.draw_colored_polygon(_star_points(center, star_radius), outline)
			if star_radius - outline_width > 0.0:
				canvas.draw_colored_polygon(
					_star_points(center, star_radius - outline_width), fill)
		&"bamboo":
			var tip := Vector2(rect.end.x, rect.get_center().y)
			var base_top := Vector2(rect.position.x, rect.position.y)
			var base_bottom := Vector2(rect.position.x, rect.end.y)
			canvas.draw_colored_polygon(
				PackedVector2Array([tip, base_top, base_bottom]), outline)
			var shrink := clampf(1.0 - outline_width * 2.0 / maxf(1.0, rect.size.x),
				0.0, 1.0)
			if shrink > 0.0:
				var mid := rect.get_center()
				canvas.draw_colored_polygon(PackedVector2Array([
					mid + (tip - mid) * shrink,
					mid + (base_top - mid) * shrink,
					mid + (base_bottom - mid) * shrink]), fill)
		_:
			canvas.draw_rect(rect, outline, true)
			var inner := rect.grow(-outline_width)
			if inner.size.x > 0.0 and inner.size.y > 0.0:
				canvas.draw_rect(inner, fill, true)


func _star_points(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	const POINT_COUNT := 10
	for index in POINT_COUNT:
		var angle := -PI * 0.5 + TAU * float(index) / float(POINT_COUNT)
		var r := radius if index % 2 == 0 else radius * 0.45
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


## 一个"按钮"底板（返回是否悬停，只用于画）
func _draw_button(rect: Rect2, hovered: bool, fill: Color, hover_fill: Color,
		label: String, font: Font, font_size: int, text_color: Color,
		border := COLOR_BORDER) -> void:
	var k := _k()
	var body := hover_fill if hovered else fill
	_draw_round(rect, body, 3.0 * k, border, maxf(1.0, 1.5 * k))
	_draw_line(font, label, rect, font_size, text_color, true,
		maxi(1, int(round(k))), COLOR_TEXT_SHADOW)


## 分类大类的"主题色"稍微压暗后的底色（卡片内板 / 左栏底板用）
func _category_shade(category: StringName) -> Color:
	return Almanac.category_color(category).darkened(0.38)


# ---------------------------------------------------------------------------
# 总览页（参考图 1）
# ---------------------------------------------------------------------------

func _draw_index_page() -> void:
	var k := _k()
	var font_title := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	var font_name := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	var font_body := Fonts.regular()
	# 石质标题栏
	var title := _title_rect()
	_draw_round(title.grow(1.0 * k), COLOR_BORDER, 5.0 * k)
	_draw_round(title, COLOR_STONE, 4.0 * k, COLOR_BORDER, maxf(1.0, 1.5 * k))
	_draw_round(Rect2(title.position + Vector2(3.0 * k, 2.0 * k),
		Vector2(title.size.x - 6.0 * k, title.size.y * 0.34)),
		COLOR_STONE.lightened(0.12), 3.0 * k)
	_draw_line(font_title, tr("ui.almanac.index_title"), title, _fs(11),
		COLOR_TEXT_LIGHT, true, maxi(1, int(round(1.5 * k))), COLOR_BORDER)
	# 四张大卡片
	for index in Almanac.CATEGORIES.size():
		_draw_index_card(Almanac.CATEGORIES[index], _index_card_rect(index), font_name,
			font_body)
	# 关闭
	var hover := _hover_id == HID_CLOSE
	_draw_button(_close_rect(), hover, COLOR_BUTTON_RED, COLOR_BUTTON_RED_HOVER,
		"%s  X" % tr("ui.almanac.close"), font_body, _fs(6), COLOR_TEXT_LIGHT)


## 总览页上的一张大卡片
func _draw_index_card(category: StringName, rect: Rect2, font_name: Font,
		font_body: Font) -> void:
	var k := _k()
	var hovered := _hover_id == HID_CATEGORY + String(category)
	var frame := Almanac.category_color(category)
	if hovered:
		frame = frame.lightened(0.18)
	# 外框（深色描边 + 主题色木框）-> 内板（压暗的主题色）
	_draw_round(rect, COLOR_BORDER, 6.0 * k)
	_draw_round(rect.grow(-1.0 * k), frame, 5.0 * k, COLOR_BORDER, maxf(1.0, 2.0 * k))
	var inner := rect.grow(-6.0 * k)
	_draw_round(inner, _category_shade(category), 4.0 * k, COLOR_BORDER,
		maxf(1.0, 1.5 * k))
	if hovered:
		draw_rect(rect.grow(-2.0 * k), COLOR_ACCENT, false, maxf(1.0, 2.0 * k))
	# 图标：左侧三分之一处
	var icon := Almanac.category_icon(category)
	var icon_box := Vector2(icon["size"]) * k * 1.15
	var icon_center := Vector2(inner.position.x + inner.size.x * 0.26, inner.get_center().y)
	_draw_shape(Rect2(icon_center - icon_box * 0.5, icon_box), StringName(icon["shape"]),
		icon["color"], COLOR_BORDER, maxf(1.0, 2.0 * k))
	# 名字 + 条目数：右侧三分之二
	var text_rect := Rect2(
		Vector2(inner.position.x + inner.size.x * 0.44, inner.position.y),
		Vector2(inner.size.x * 0.54, inner.size.y))
	_draw_line(font_name, _category_name(category), Rect2(
		text_rect.position + Vector2(0.0, text_rect.size.y * 0.20),
		Vector2(text_rect.size.x, text_rect.size.y * 0.42)), _fs(10),
		COLOR_TEXT_LIGHT, true, maxi(1, int(round(1.5 * k))), COLOR_TEXT_SHADOW)
	_draw_line(font_body, Almanac.format_key("ui.almanac.entry_total",
		[Almanac.category_total(category)]),
		Rect2(text_rect.position + Vector2(0.0, text_rect.size.y * 0.62),
			Vector2(text_rect.size.x, text_rect.size.y * 0.26)), _fs(6),
		Color(0.97, 0.93, 0.82), true, maxi(1, int(round(k))), COLOR_TEXT_SHADOW)


func _category_name(category: StringName) -> String:
	return TranslationServer.translate(Almanac.category_name_key(category))


# ---------------------------------------------------------------------------
# 分类列表页（参考图 2）
# ---------------------------------------------------------------------------

func _draw_list_page() -> void:
	var k := _k()
	var font_header := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	var font_body := Fonts.regular()
	var font_bold := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	var board := _board_rect()
	# 深青色底 + 顶部一条更亮的横幅（参考图 2 的上半部分）
	draw_rect(board, COLOR_TEAL, true)
	draw_rect(Rect2(board.position, Vector2(board.size.x, 23.0 * k)),
		COLOR_TEAL_LIGHT, true)
	draw_line(board.position + Vector2(0.0, 23.0 * k),
		board.position + Vector2(board.size.x, 23.0 * k), COLOR_BORDER, maxf(1.0, k))
	# 返回 / 大类名 / 关闭
	_draw_button(_back_rect(), _hover_id == HID_BACK, COLOR_BUTTON_DARK,
		COLOR_BUTTON_DARK_HOVER, "< %s" % tr("ui.almanac.back"), font_body, _fs(6),
		COLOR_TEXT_LIGHT)
	_draw_line(font_header, _category_name(_category), _list_header_rect(), _fs(10),
		COLOR_TEXT_LIGHT, true, maxi(1, int(round(1.5 * k))), COLOR_TEXT_SHADOW)
	_draw_button(_close_rect(), _hover_id == HID_CLOSE, COLOR_BUTTON_RED,
		COLOR_BUTTON_RED_HOVER, "%s  X" % tr("ui.almanac.close"), font_body, _fs(6),
		COLOR_TEXT_LIGHT)
	# 横向小类标签（等宽弹性：宽度 = 可用宽度 / 标签数）
	var all_tabs := Almanac.tabs(_category)
	var tab_rects := _tab_rects()
	for index in mini(all_tabs.size(), tab_rects.size()):
		_draw_tab(all_tabs[index], tab_rects[index], font_bold)
	# 卡片网格 / 空页提示
	var entries := current_entries()
	if entries.is_empty():
		var empty_rect := _grid_rect()
		_draw_line(font_bold, tr("ui.almanac.empty"),
			Rect2(empty_rect.position + Vector2(0.0, empty_rect.size.y * 0.35),
				Vector2(empty_rect.size.x, 16.0 * k)), _fs(8), COLOR_TEXT_LIGHT)
		_draw_line(font_body, tr("ui.almanac.empty_hint"),
			Rect2(empty_rect.position + Vector2(0.0, empty_rect.size.y * 0.35 + 18.0 * k),
				Vector2(empty_rect.size.x, 12.0 * k)), _fs(6),
			COLOR_STONE.lightened(0.2))
	else:
		var page_ids := _page_indices()
		for slot in page_ids.size():
			if _category == Almanac.CATEGORY_PERKS:
				# 增益：一行一个，右侧直接把开关画出来（业主："玩家可以在这里浏览，
				# 以及启用 / 禁用他们已经解锁的增益"）
				_draw_perk_row(int(page_ids[slot]), _perk_row_rect(slot), font_body,
					font_bold)
			else:
				_draw_entry_card(int(page_ids[slot]), _card_rect(slot), font_body,
					font_bold)
	# 分页行（只有一页时也显示"第 1 / 1 页"以外的东西吗？——不显示，省地方）
	if page_count() > 1:
		_draw_pager(font_body, font_bold)


## 一个小类标签（横向，等宽）。选中的那个：亮底 + 深字 + 底部黄线
##
## ⚠ **第 58 轮：整页都没解锁的标签页置灰**（业主：*"那么这个标签页置灰且不可被点击，
##   但不隐藏"*）。置灰 = 底色压暗 + 文字变暗 + 不画那条黄线；**它照旧占一个位置**
##   （不隐藏），只是点不动（`_rebuild_hotspots()` 那边 `enabled = false`）。
func _draw_tab(tab: Dictionary, rect: Rect2, font_bold: Font) -> void:
	var k := _k()
	var active: bool = tab["id"] == _tab_id
	var hovered := _hover_id == HID_TAB + String(tab["id"])
	var locked := Almanac.tab_locked(_category, tab["id"], _profile)
	var fill := COLOR_TEAL_LIGHT
	if active:
		fill = COLOR_PAPER
	elif hovered:
		fill = COLOR_TEAL_LIGHT.lightened(0.12)
	if locked and not active:
		fill = fill.darkened(0.45)
	_draw_round(rect, fill, 3.0 * k, COLOR_BORDER, maxf(1.0, 1.2 * k))
	if active:
		draw_rect(Rect2(Vector2(rect.position.x + 2.0 * k, rect.end.y - 3.0 * k),
			Vector2(rect.size.x - 4.0 * k, 2.0 * k)), COLOR_ACCENT, true)
	# 文字颜色：锁定的那一页用更暗的字（与置灰底色配套）
	var text_color := COLOR_INK if active else COLOR_TEXT_LIGHT
	if locked and not active:
		text_color = COLOR_TEXT_LIGHT.darkened(0.45)
	_draw_line(font_bold, String(tab["name"]), rect, _fs(7),
		text_color, true,
		maxi(1, int(round(k))) if not active else 0, COLOR_TEXT_SHADOW)


## 列表页里的一行增益：图标 + 名字 + 简介 + 右侧启用/禁用开关。
func _draw_perk_row(index: int, rect: Rect2, font_body: Font, font_bold: Font) -> void:
	var k := _k()
	var entries := current_entries()
	if index < 0 or index >= entries.size():
		return
	var entry: Resource = entries[index]
	var hovered := _hover_id == HID_CARD + str(index)
	var locked := Almanac.entry_locked(_category, entry, _profile)
	var base := Color(0.30, 0.26, 0.17)
	if hovered:
		base = base.lightened(0.12)
	_draw_round(rect, base, 3.0 * k, COLOR_BORDER, maxf(1.0, 1.5 * k))
	# 图标（增益的占位形状通常是星形）
	var icon := Almanac.entry_icon(_category, entry)
	var icon_size := minf(rect.size.y * 0.62, 20.0 * k)
	var icon_rect := Rect2(Vector2(rect.position.x + 6.0 * k,
		rect.position.y + (rect.size.y - icon_size) * 0.5),
		Vector2(icon_size, icon_size))
	_draw_shape(icon_rect, StringName(icon["shape"]), icon["color"], COLOR_BORDER,
		maxf(1.0, 1.5 * k))
	# 文本区：右侧给开关留出位置
	var toggle := _perk_toggle_rect(rect)
	var text_left := icon_rect.end.x + 5.0 * k
	var text_width := maxf(1.0, toggle.position.x - text_left - 4.0 * k)
	_draw_line(font_bold, Almanac.entry_name(_category, entry),
		Rect2(Vector2(text_left, rect.position.y + 2.0 * k),
			Vector2(text_width, rect.size.y * 0.45)), _fs(8), COLOR_TEXT_LIGHT,
		false, maxi(1, int(round(k))), COLOR_TEXT_SHADOW)
	var brief := _fit_text(font_body, Almanac.entry_brief(_category, entry), _fs(6),
		text_width)
	_draw_line(font_body, brief,
		Rect2(Vector2(text_left, rect.position.y + rect.size.y * 0.50),
			Vector2(text_width, rect.size.y * 0.38)), _fs(6),
		Color(0.86, 0.82, 0.72), false)
	_draw_perk_state_pill(entry, toggle, font_bold,
		_hover_id == HID_PERK_TOGGLE + str(index))
	if locked:
		_draw_round(rect.grow(-1.0 * k), Color(0.1, 0.1, 0.1, 0.45), 2.0 * k)
		_draw_line(font_bold, tr("ui.almanac.perk.locked"), rect, _fs(7), COLOR_ACCENT)
	elif hovered:
		draw_rect(rect.grow(-1.5 * k), COLOR_ACCENT, false, maxf(1.0, 2.0 * k))


## "启用 / 禁用"开关的底板（列表页与详情页共用这一个画法）
func _draw_perk_state_pill(entry: Resource, rect: Rect2, font_bold: Font,
		hovered: bool = false) -> void:
	var k := _k()
	var enabled := Almanac.perk_enabled(entry, _profile)
	var locked := Almanac.entry_locked(_category, entry, _profile)
	var fill := COLOR_OK.darkened(0.10) if enabled else Color(0.36, 0.34, 0.30)
	if locked:
		fill = Color(0.30, 0.28, 0.25)
	elif hovered:
		fill = fill.lightened(0.14)
	_draw_round(rect, fill, 4.0 * k, COLOR_BORDER, maxf(1.0, 1.5 * k))
	var label := tr("ui.almanac.perk.enabled") if enabled else tr("ui.almanac.perk.disabled")
	if locked:
		label = tr("ui.almanac.perk.locked")
	_draw_line(font_bold, label, rect, _fs(7), COLOR_TEXT_LIGHT, true,
		maxi(1, int(round(k))), COLOR_TEXT_SHADOW)


## 把一段文字裁到 `max_width` 以内（超出时末尾加省略号；给"一行简介"用）
func _fit_text(font: Font, text: String, font_size: int, max_width: float) -> String:
	if font == null or text == "" or max_width <= 0.0:
		return ""
	if TextMetrics.advance_width(font, text, font_size) <= max_width:
		return text
	var cut := text
	while cut.length() > 1 and TextMetrics.advance_width(font, cut, font_size) > max_width:
		cut = cut.substr(0, cut.length() - 1)
	return cut + "…"
func _draw_entry_card(index: int, rect: Rect2, font_body: Font, font_bold: Font) -> void:
	var k := _k()
	var entries := current_entries()
	if index < 0 or index >= entries.size():
		return
	var entry: Resource = entries[index]
	var hovered := _hover_id == HID_CARD + str(index)
	# ⚠ 第 58 轮：**未解锁的条目整体降饱和**（业主：*"在图鉴里置灰"*）。
	#   置灰画在**最上层**（`_draw_round` 盖一层半透明黑），因此这里的底色仍按类型走，
	#   玩家能看出"这是一张僵尸卡 / 一张植物卡"，但看不出细节 —— 这正是业主要的
	#   "只让玩家知道这里有个没被解锁的东西"。
	var locked := Almanac.entry_locked(_category, entry, _profile)
	var icon := Almanac.entry_icon(_category, entry)
	var type_color: Color = icon["color"]
	# 卡片底色 = 条目类型色（植物 = 卡牌底色；僵尸红；场景青；增益金）
	var base: Color = type_color.darkened(0.18)
	if hovered:
		base = base.lightened(0.14)
	_draw_round(rect, base, 3.0 * k, COLOR_BORDER, maxf(1.0, 1.5 * k))
	# 上方的"立绘框"：比卡片**深得多**的一块，让占位图形的本色能读出来
	# （比例 0.56：剩下的 44% 留给名字 —— 两行长名字在 150% GUI 缩放下也放得下）
	var pad := 3.0 * k
	var art_rect := Rect2(rect.position + Vector2(pad, pad),
		Vector2(rect.size.x - pad * 2.0, rect.size.y * 0.56))
	_draw_round(art_rect, type_color.darkened(0.62), 2.0 * k, COLOR_BORDER,
		maxf(1.0, k))
	# 占位图形（等比缩放进立绘框）
	# ⚠ 第 58 轮：**未解锁的僵尸 / 场地不画预览**（业主：*"不可预览"*）——
	#   判据走 `Almanac.entry_preview_allowed()`，那一处是"能不能看剪影"的唯一判据。
	if Almanac.entry_preview_allowed(_category, entry, _profile):
		var body_size: Vector2 = Almanac.entry_body_size(_category, entry)
		var art_center := art_rect.get_center()
		var fit := minf(art_rect.size.x * 0.72 / maxf(1.0, body_size.x),
			art_rect.size.y * 0.82 / maxf(1.0, body_size.y))
		var shape_size: Vector2 = body_size * fit
		_draw_shape(Rect2(art_center - shape_size * 0.5, shape_size),
			StringName(icon["shape"]), type_color, COLOR_BORDER, maxf(1.0, 1.5 * k))
	# 名字（底部两行以内）
	# ⚠ 第 58 轮：**未解锁的僵尸 / 场地连名字都不显示**（业主：*"玩家不知道具体是什么"*）
	#   —— 走 `entry_display_name()`，它对锁定条目返回空串，于是这里是一张**无名的灰卡**。
	var name_rect := Rect2(
		Vector2(rect.position.x + 2.0 * k, art_rect.end.y + 1.0 * k),
		Vector2(rect.size.x - 4.0 * k,
			maxf(1.0, rect.end.y - art_rect.end.y - 2.0 * k)))
	_draw_wrapped_centered(font_bold, Almanac.entry_display_name(_category, entry, _profile),
		name_rect, _fs(7), COLOR_TEXT_LIGHT, 2)
	# 左上角消耗徽章（植物：阳光 / 叶绿素；参考图 2 的代价圆）
	_draw_card_badge(entry, rect, icon, font_bold)
	# 锁定标记
	if locked:
		_draw_round(rect.grow(-1.0 * k), Color(0.1, 0.1, 0.1, 0.45), 2.0 * k)
		_draw_line(font_bold, tr("ui.almanac.locked"), rect, _fs(6), COLOR_ACCENT)
	if hovered:
		draw_rect(rect.grow(-1.5 * k), COLOR_ACCENT, false, maxf(1.0, 2.0 * k))


## 卡片**左上角**的消耗徽章。只有"需要阳光 / 叶绿素"的植物才有 —— 与选卡界面同一套语义。
##
## ⚠ 第 69 轮（业主需求 8）：
##   ① **位置**：从**右上角**挪到**左上角**；
##   ② **颜色**：叶绿素费用圆从**绿色**改成**紫色**；
##   ③ 两个颜色**引用常量**（`ui/seed_pack.gd` 的 `SUN_COLOR` /
##      `PLANT_FOOD_COST_COLOR`）—— 不在图鉴里第三处写死；
##   ④ 数字用 **burbank_big** 粗体（与选卡界面同一支）。
func _draw_card_badge(entry: Resource, card: Rect2, icon: Dictionary,
		font_bold: Font) -> void:
	if Almanac.entry_kind(_category, entry) != Almanac.KIND_PLANT:
		return
	var k := _k()
	var sun_cost := int(entry.sun_cost)
	var food_cost := int(entry.plant_food_cost)
	var text := ""
	var fill := SeedPack.SUN_COLOR
	if sun_cost > 0:
		text = str(sun_cost)
	elif food_cost > 0:
		text = str(food_cost)
		# ⚠ 叶绿素费用是**紫色**（与选卡界面同一支常量，见 `ui/seed_pack.gd`）
		fill = SeedPack.PLANT_FOOD_COST_COLOR
	else:
		return
	var radius := minf(7.0 * k, card.size.x * 0.18)
	# ⚠ **左上角**（业主需求 8：从右上角挪过来）
	var center := Vector2(card.position.x + radius + 2.0 * k,
		card.position.y + radius + 2.0 * k)
	draw_circle(center, radius, COLOR_BORDER)
	draw_circle(center, maxf(1.0, radius - 1.0 * k), fill)
	# ⚠ 数字用 **burbank_big**（业主需求 8：与选卡界面同一支）
	var font_cost := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font_cost == null:
		font_cost = font_bold
	# ⚠ 第 69 轮（业主新需求）改三处：
	#   ① **字号**：`_fs(6)` -> `_fs(7)`。原来的 6 太小了，数字在圆里
	#      只有两三个像素，看着像"一个小点"。`_fs(7)` 与选卡界面的
	#      `SeedPack.COST_FONT_SIZE` **完全一致**（那个是业主认可的）。
	#   ② **视觉居中**：数字按**墨迹**居中（`draw_centered_in_ink`）之后，
	#      还要**额外微调**一点点 —— 字形的"视觉重心"与墨迹框中心有差别
	#      （"2""3"这类上重下轻的字形尤其明显）。
	#      微调量 `BADGE_DIGIT_NUDGE` 是**量出来的**（探针量数字墨迹中心
	#      与圆心的偏差），不是拍脑袋。
	#   ③ **颜色**：阳光 = **黑**（黄底上更显眼），叶绿素 = **白**（紫底上更显眼）
	#      —— 两个颜色都**引用选卡界面的常量**，不另写一份。
	var text_color := SeedPack.COST_COLOR_OK
	if fill == SeedPack.PLANT_FOOD_COST_COLOR:
		text_color = SeedPack.COST_COLOR_PLANT_FOOD
	TextDraw.draw_centered_in_ink(self, font_cost, text,
		Rect2(center - Vector2(radius, radius) + BADGE_DIGIT_NUDGE * k,
			Vector2(radius, radius) * 2.0),
		_fs(BADGE_DIGIT_FONT_SIZE), text_color, 0, Color(0, 0, 0, 0), false)


## 按宽度折行、居中、最多画 `max_lines` 行（超出时最后一行加省略号）
##
## ⚠ 第 69 轮修：**画到 `_target()`，不能写死 `self`**（理由同 `_draw_shape()`）。
##   详情页正文期间 `_target()` = 裁剪层，写死 `self` 会被引擎**静默丢弃** ——
##   这正是「融合」页配方只显示色块、不显示植物名字的原因。
func _draw_wrapped_centered(font: Font, text: String, rect: Rect2, font_size: int,
		color: Color, max_lines: int) -> void:
	if font == null or text == "" or rect.size.y <= 0.0:
		return
	var lines := TextDraw.wrap_lines(font, text, font_size, rect.size.x)
	if lines.is_empty():
		return
	var advance := TextDraw.line_advance(font_size)
	var shown := mini(lines.size(), max_lines)
	# 竖直方向按"画出来的这几行"整体居中
	var top := rect.position.y + (rect.size.y - advance * float(shown)) * 0.5
	var canvas := _target()
	for index in shown:
		var line := String(lines[index])
		if index == shown - 1 and shown < lines.size():
			line += "…"
		var baseline := top + advance * float(index) + font.get_ascent(font_size)
		TextDraw.draw_centered_on(canvas, font, line, rect.get_center().x, baseline,
			font_size, color, maxi(1, int(round(_k()))), COLOR_TEXT_SHADOW)


## 列表页底部的分页行：左箭头 + "第 N / M 页" + 右箭头
func _draw_pager(font_body: Font, font_bold: Font) -> void:
	var k := _k()
	var pager := _pager_button_rects()
	var text_rect := Rect2(
		Vector2(pager["prev"].end.x + 4.0 * k, _pager_row_rect().position.y),
		Vector2(maxf(1.0, pager["next"].position.x - pager["prev"].end.x - 8.0 * k),
			_pager_row_rect().size.y))
	_draw_line(font_body, Almanac.format_key("ui.almanac.page_indicator",
		[_page + 1, page_count()]), text_rect, _fs(6), COLOR_STONE.lightened(0.25))
	_draw_arrow(pager["prev"], true, _hover_id == HID_PAGE_PREV, _page > 0)
	_draw_arrow(pager["next"], false, _hover_id == HID_PAGE_NEXT, _page < page_count() - 1)


## 画一个三角箭头（`left_side` = 尖朝左）。`enabled` = 为 false 时是灰色
func _draw_arrow(rect: Rect2, left_side: bool, hovered: bool, enabled: bool) -> void:
	var fill := COLOR_ARROW if enabled else COLOR_ARROW_OFF
	if hovered and enabled:
		fill = fill.lightened(0.18)
	var center := rect.get_center()
	var half_h := rect.size.y * 0.5
	var half_w := rect.size.x * 0.5
	var tip := center + Vector2(-half_w if left_side else half_w, 0.0)
	var back_a := center + Vector2(half_w if left_side else -half_w, -half_h)
	var back_b := center + Vector2(half_w if left_side else -half_w, half_h)
	draw_colored_polygon(PackedVector2Array([tip, back_a, back_b]), COLOR_BORDER)
	var inset := Vector2(1.5 * _k() * (1.0 if left_side else -1.0), 0.0)
	var shrink := 0.68
	draw_colored_polygon(PackedVector2Array([
		tip + inset,
		center + (back_a - center) * shrink + inset,
		center + (back_b - center) * shrink + inset]), fill)


## **"翻到最前 / 翻到最后"按钮**（第 57 轮新增）。
##
## 画法：一个圆角小方块 + 里面的**双三角**（像"快进到头"）。
## `to_last` = true = 翻到最后（双三角朝右）；false = 翻到最前（朝左）。
##
## ⚠ 第 69 轮（需求 5）：这个按钮**挪到页面底部**的翻页行里，
##   并且行为改成"跳到当前小类的首 / 末"（与 Shift + 方向键完全相同）。
func _draw_firstlast_button(rect: Rect2, to_last: bool, enabled: bool = true) -> void:
	var k := _k()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var id_text := HID_FIRST_LAST if to_last else HID_FIRST
	var hovered: bool = _hover_id == id_text
	var fill := COLOR_ARROW if enabled else COLOR_ARROW_OFF
	if hovered and enabled:
		fill = fill.lightened(0.18)
	_draw_round(rect, COLOR_BORDER, 2.0 * k)
	_draw_round(rect.grow(-1.0 * k), fill, 2.0 * k)
	# 双三角
	var cy := rect.get_center().y
	var w := rect.size.x * 0.16
	var h := rect.size.y * 0.26
	var cx := rect.get_center().x
	for index in 2:
		var offset := (float(index) - 0.5) * w * 1.7
		var dir := 1.0 if to_last else -1.0
		var ax := cx + offset - w * dir
		var bx := cx + offset + w * dir
		draw_colored_polygon(PackedVector2Array([
			Vector2(bx, cy), Vector2(ax, cy - h), Vector2(ax, cy + h)]),
			COLOR_BORDER)


# ---------------------------------------------------------------------------
# 详情页（参考图 3 / 4 / 5）
# ---------------------------------------------------------------------------

func _draw_detail_page() -> void:
	var k := _k()
	var font_title := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	var font_body := Fonts.regular()
	var font_bold := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	# ⚠ 第 69 轮（业主需求 7）：**条目标题**用 burbank_big 样式
	#   （植物 / 僵尸 / 场景 / 增益四种都走它）。
	var font_name := Fonts.of_style(Fonts.STYLE_BURBANK_BIG, Fonts.WEIGHT_BOLD)
	if font_name == null:
		font_name = font_bold
	var entry := _current_entry()
	if entry == null:
		return
	var kind := Almanac.entry_kind(_category, entry)
	var accent := _detail_accent(kind)
	# 顶部：返回 / 类别名 / 关闭
	_draw_button(_back_rect(), _hover_id == HID_BACK, COLOR_BUTTON_DARK,
		COLOR_BUTTON_DARK_HOVER, "< %s" % tr("ui.almanac.back"), font_body, _fs(6),
		COLOR_TEXT_LIGHT)
	_draw_line(font_title, _category_name(_category), _list_header_rect(), _fs(10),
		COLOR_INK, true, 0)
	_draw_button(_close_rect(), _hover_id == HID_CLOSE, COLOR_BUTTON_RED,
		COLOR_BUTTON_RED_HOVER, "%s  X" % tr("ui.almanac.close"), font_body, _fs(6),
		COLOR_TEXT_LIGHT)
	# 左侧立绘面板（实际图形由 `_portrait_layer` 画，见文件头"性能"）
	var left := _detail_left_rect()
	_draw_round(left, COLOR_BORDER, 6.0 * k)
	_draw_round(left.grow(-1.0 * k), accent.darkened(0.30), 5.0 * k, COLOR_BORDER,
		maxf(1.0, 2.0 * k))
	var inner := left.grow(-4.0 * k)
	_draw_round(inner, accent.darkened(0.18), 4.0 * k, COLOR_BORDER, maxf(1.0, k))
	# 名字（左栏顶部）
	# ⚠ 第 69 轮（业主需求 7）：**用 burbank_big 样式**显示
	#   （植物 / 僵尸 / 场景 / 增益**四种**都走这一行）。
	var name_rect := Rect2(Vector2(inner.position.x + 3.0 * k, inner.position.y + 2.0 * k),
		Vector2(inner.size.x - 6.0 * k, 18.0 * k))
	_draw_line(font_name, Almanac.entry_name(_category, entry), name_rect, _fs(8),
		COLOR_TEXT_LIGHT, true, maxi(1, int(round(1.2 * k))), COLOR_TEXT_SHADOW)
	# 左栏底部：类型条（增益则画开关）
	if kind == Almanac.KIND_PERK:
		_draw_perk_toggle(entry, accent, font_bold)
	else:
		var type_text := _detail_type_text(kind, entry)
		var bar := _detail_bottom_bar_rect()
		_draw_round(bar, Color(0.0, 0.0, 0.0, 0.28), 3.0 * k, COLOR_BORDER,
			maxf(1.0, k))
		_draw_line(font_bold, type_text, bar, _fs(6), COLOR_TEXT_LIGHT)
	# 右侧内容板 + 页签
	_draw_right_panel(entry, kind, accent, font_body, font_bold)
	# ⚠ 第 69 轮（需求 5）：四个翻页按钮**挪到页面底部的一行**
	#   （与列表页的分页行同一套做法），不再钉在屏幕左右边缘。
	_draw_detail_pager(font_body)


## **详情页底部的翻页行**（第 69 轮需求 5）。
##
## 从左到右：**最前 · 上一条 ···· 第 N / M 个 ···· 下一条 · 最后**
## ⚠ 按钮行为按需求 2 改了：
##   * 「上一条 / 下一条」= **切换条目**（跨小类时连续）；
##   * 「最前 / 最后」= 与 **Shift + 方向键完全相同**（业主明确这么说）。
func _draw_detail_pager(font_body: Font) -> void:
	var k := _k()
	var pager := _detail_pager_button_rects()
	# ── 「最前 / 最后」两个按钮（双三角）──────────────────────────
	# 可用性：当前条目**不是**当前小类的端点时才有意义
	#（在端点上时按它 = 跨到相邻小类，那条路也归它管）。
	var entry := _current_entry()
	var at_sub_first := false
	var at_sub_last := false
	if entry != null:
		var sub_first: Variant = Almanac.navigable_subclass_end(
			_category, _tab_id, entry, false, _profile)
		var sub_last: Variant = Almanac.navigable_subclass_end(
			_category, _tab_id, entry, true, _profile)
		at_sub_first = sub_first == entry
		at_sub_last = sub_last == entry
	var total := Almanac.navigable_count(_category, _profile)
	var has_entries := total > 1
	_draw_firstlast_button(pager["first"], false, not at_sub_first or has_entries)
	_draw_firstlast_button(pager["last"], true, not at_sub_last or has_entries)
	# ── 「上一条 / 下一条」两个箭头 ──────────────────────────────
	_draw_arrow(pager["prev"], true, _hover_id == HID_ARROW_PREV, has_entries)
	_draw_arrow(pager["next"], false, _hover_id == HID_ARROW_NEXT, has_entries)
	# ── 中间的「第 N / M 个」────────────────────────────────────
	var text_rect := Rect2(
		Vector2(pager["prev"].end.x + 4.0 * k, _detail_pager_row_rect().position.y),
		Vector2(maxf(1.0, pager["next"].position.x - pager["prev"].end.x - 8.0 * k),
			_detail_pager_row_rect().size.y))
	var counter := _counter_position_and_total()
	_draw_line(font_body, "%d / %d" % [counter[0], counter[1]], text_rect, _fs(6),
		COLOR_INK_DIM)


## **当前条目在"可查看条目扁平序列"里的位置**（第 N / M 个的 N）。
##
## ⚠ 第 69 轮（任务 Q）：**分母用常量控制** ——
##   业主原话：*"请在代码里用一个常量来控制。目前先做成「当前小类的条数」。
##   修改这个常量就可以切换回「改成整个大类的可查看总数」。"*
##
## ⇒ `COUNTER_SCOPE` 就是那个常量：
##   * `COUNTER_SCOPE_SUBCLASS`（**当前**）—— 分母 = 当前小类的可查看条目数；
##   * `COUNTER_SCOPE_CATEGORY` —— 分母 = 整个大类（植物 / 僵尸 / 场景 / 增益）
##     的可查看条目数。
const COUNTER_SCOPE_SUBCLASS := 0
const COUNTER_SCOPE_CATEGORY := 1

## **「第 N / M 个」的口径**（改这一个常量就能切换分母）。
const COUNTER_SCOPE := COUNTER_SCOPE_SUBCLASS


## **「第 N / M 个」的 N 与 M**（`{position, total}`，都是从 1 起算的界面口径）。
##
## ⚠ 分子与分母**必须同一个口径**（否则"N / M"会看着像越界）。
func _counter_position_and_total() -> Array:
	var entry := _current_entry()
	if entry == null:
		return [1, 1]
	if COUNTER_SCOPE == COUNTER_SCOPE_CATEGORY:
		var all := Almanac.navigable_entries(_category, _profile)
		for i in all.size():
			if all[i]["entry"] == entry:
				return [i + 1, all.size()]
		return [1, all.size()]
	# 当前小类
	var same: Array = []
	for item in Almanac.navigable_entries(_category, _profile):
		if item["tab_id"] == _tab_id:
			same.append(item["entry"])
	for i in same.size():
		if same[i] == entry:
			return [i + 1, same.size()]
	return [1, maxi(1, same.size())]


## **当前条目在"可查看条目扁平序列"里的位置**（从 0 起算；找不到返回 0）。
func _navigable_position() -> int:
	var entry := _current_entry()
	if entry == null:
		return 0
	return Almanac.navigable_position(_category, entry, _profile)


## 详情页左栏的主题色：植物绿 / 僵尸红蓝 / 场景青 / 增益金
func _detail_accent(kind: StringName) -> Color:
	match kind:
		Almanac.KIND_PLANT:
			return Color(0.30, 0.62, 0.28)
		Almanac.KIND_ZOMBIE:
			return Color(0.45, 0.52, 0.64)
		Almanac.KIND_PERK:
			return Color(0.78, 0.56, 0.18)
	return Color(0.22, 0.52, 0.50)


## 左栏底部的类型条文字
func _detail_type_text(kind: StringName, entry: Resource) -> String:
	match kind:
		Almanac.KIND_PLANT:
			return TranslationServer.translate(
				_string_key_plant_type(entry.plant_type))
		Almanac.KIND_ZOMBIE:
			return tr("ui.almanac.tab.zombies.boss") if bool(entry.is_boss) \
				else tr("ui.almanac.tab.zombies.regular")
		Almanac.KIND_SCENE_MECHANIC:
			return tr("ui.almanac.tab.scenes.mechanic")
		Almanac.KIND_PERK:
			return tr("ui.almanac.category.perks")
	return tr("ui.almanac.tab.scenes.environment")


func _string_key_plant_type(plant_type) -> String:
	var token := String(plant_type)
	match token:
		"fusional":
			return "ui.plant_type.fusional"
		"special":
			return "ui.plant_type.special"
	return "ui.plant_type.ordinary"


## 增益的启用 / 禁用开关（详情页左栏底部；列表页共用 `_draw_perk_state_pill()`）
func _draw_perk_toggle(entry: Resource, _accent: Color, font_bold: Font) -> void:
	_draw_perk_state_pill(entry, _detail_bottom_bar_rect(), font_bold,
		_hover_id == HID_PERK_TOGGLE_DETAIL)


## 右侧内容板：页签 + 当前页签的正文
func _draw_right_panel(entry: Resource, kind: StringName, accent: Color,
		font_body: Font, font_bold: Font) -> void:
	var k := _k()
	var right := _detail_right_rect()
	_draw_round(right, COLOR_BORDER, 6.0 * k)
	_draw_round(right.grow(-1.0 * k), COLOR_PAPER, 5.0 * k, COLOR_BORDER,
		maxf(1.0, 2.0 * k))
	# 页签（横向 4 个 / 3 个 / 2 个，等宽弹性）
	var tabs := Almanac.detail_tabs(_category, _profile)
	for tab in tabs:
		_draw_detail_tab(tab, _detail_tab_rect(tab["id"]), accent, font_bold)
	var body := _detail_body_rect()
	if body.size.x <= 2.0 or body.size.y <= 2.0:
		return
	# 锁定：任何页签都只显示"未解锁"提示
	if Almanac.entry_locked(_category, entry, _profile):
		_draw_line(font_bold, tr("ui.almanac.locked"), body, _fs(8), COLOR_INK_DIM)
		_draw_line(font_body, tr("ui.almanac.locked_hint"),
			Rect2(Vector2(body.position.x, body.position.y + 14.0 * k),
				Vector2(body.size.x, 12.0 * k)), _fs(6), COLOR_INK_DIM, false)
		return
	# ── 第 57 轮：**正文可滚动** ────────────────────────────────
	# 业主要求详细介绍界面"可以滚动（滚轮）+ 可拖曳"，并"在最左侧或最右侧加个
	# 半透明遮罩来提示玩家可以拖曳/滚动"。
	#
	# ⚠ **正文画在 `_detail_body_layer` 这个子控件里**（它 `clip_contents = true`）——
	#   手绘裁不了（`draw_set_transform` 不能裁），不裁的话文字会盖住页签与关闭按钮
	#   （与 `ui/seed_select_panel.gd` 的 `_card_area` 同一套做法）。
	#   这里只**请求它重画**，真正的绘制在 `_draw_detail_body_layer()` 里。
	if _detail_body_layer != null:
		_detail_body_layer.queue_redraw()


## **把正文裁剪层摆到正文区的位置**（第 57 轮）。
func _sync_detail_body_layer(body: Rect2) -> void:
	if _detail_body_layer == null:
		return
	_detail_body_layer.position = body.position
	_detail_body_layer.size = body.size


## **正文裁剪层的绘制回调**（第 57 轮）。
##
## ⚠ 层内坐标以**层的左上角**为原点，因此正文矩形要减去层的原点。
func _draw_detail_body_layer() -> void:
	if _detail_body_layer == null or _view != VIEW_DETAIL:
		return
	var entry := _current_entry()
	if entry == null:
		return
	var kind := Almanac.entry_kind(_category, entry)
	var font_body := Fonts.regular()
	var font_bold := Fonts.of_style(Fonts.STYLE_DEFAULT, Fonts.WEIGHT_BOLD)
	# 层内坐标（层的位置即正文区左上角）
	var local := Rect2(Vector2.ZERO, _detail_body_layer.size)
	# ⚠ 正文期间把"当前画布"指向**裁剪层**（`_target()` 会用它）
	_canvas = _detail_body_layer
	_draw_scrollable_body(entry, kind, local, font_body, font_bold)
	_canvas = null


## **可滚动的正文**（第 57 轮）。
##
## 三步：
##   ① 量出内容总高度（`_measure_detail_content()`）；
##   ② 把正文画在**偏移 `_detail_scroll`** 的位置；
##   ③ 上下两端画半透明遮罩（没到顶 / 没到底时才画）—— 这就是业主要求的
##      "半透明遮罩来提示玩家可以拖曳/滚动"。
func _draw_scrollable_body(entry: Resource, kind: StringName, body: Rect2,
		font_body: Font, font_bold: Font) -> void:
	var content_h := _measure_detail_content(entry, kind, body, font_body, font_bold)
	_detail_content_h = content_h
	_detail_scroll_max = maxf(0.0, content_h - body.size.y)
	# 夹住滚动偏移（内容变短时也要夹，否则会露出空白）
	_detail_scroll = clampf(_detail_scroll, 0.0, _detail_scroll_max)
	# ① 正文（画在偏移后的位置）
	var shifted := Rect2(Vector2(body.position.x, body.position.y - _detail_scroll),
		Vector2(body.size.x, maxf(body.size.y, content_h)))
	_draw_detail_body_content(entry, kind, shifted, font_body, font_bold)
	# ② 两端的半透明遮罩（提示"这边还有内容"）
	_draw_scroll_edge_masks(body)


## **「简介」页描述文字下方的**属性条目列表** + **特性**（第 69 / 70 轮）。
##
## 每一条属性 = **标题 · 内容**（标题加粗，内容跟着正文颜色）。
## ⚠ **画在裁剪层里**（`_target()`）—— 理由同 `_draw_paragraph()`。
## ⚠ `offset` = 描述文字**占掉的行数**（列表紧跟在它下面）。
##
## ⚠ **第 70 轮**：`特性` 排在**所有属性条目之后**（业主：*"在假属性之后
##   需要显示一个新的项目：特性"*）。特性是**一个小标题 + 若干行**，
##   0 条就**整块不出现**（业主：*"没有显式声明特点的植物就是没有任何特性"*）。
func _draw_attribute_list(entry: Resource, kind: StringName, body: Rect2,
		offset: int, font_body: Font, font_bold: Font) -> void:
	var k := _k()
	var advance := TextDraw.line_advance(_fs(7))
	var y := body.position.y + advance * float(offset) + 4.0 * k
	y = _draw_attribute_rows(entry, body, y, advance, font_body, font_bold)
	_draw_feature_rows(entry, body, y, advance, font_body, font_bold)


## **属性条目那几行**（返回**下一行的 y**）。
##
## ⚠ 一行画不下就**停**（后面的滚出去看），与第 69 轮的行为一致。
func _draw_attribute_rows(entry: Resource, body: Rect2, y: float,
		advance: float, font_body: Font, font_bold: Font) -> float:
	var entries := Almanac.attribute_entries(_category, entry, _profile)
	var k := _k()
	for item in entries:
		var title := String(item["title"])
		var content := String(item["content"])
		if title == "" and content == "":
			continue
		if y + advance > body.end.y:
			return y
		var line := Rect2(Vector2(body.position.x, y), Vector2(body.size.x, advance))
		TextDraw.draw(_target(), font_bold, title,
			TextDraw.baseline_left_aligned(font_bold, title, line.position.x,
				line.position.y + font_bold.get_ascent(_fs(7)), _fs(7)),
			_fs(7), COLOR_INK)
		# 内容跟在标题后面（用**实际宽度**推进，不是固定间距）
		var title_width: float = TextMetrics.advance_width(font_bold, title, _fs(7))
		var content_x: float = line.position.x + title_width + 4.0 * k
		if content != "":
			TextDraw.draw(_target(), font_body, content,
				TextDraw.baseline_left_aligned(font_body, content, content_x,
					line.position.y + font_body.get_ascent(_fs(7)), _fs(7)),
				_fs(7), COLOR_INK_DIM)
		y += advance
	return y


## **特性那几行**（第 70 轮新需求 3）。
##
## 版式：**一行加粗的小标题「特性」** + **每条特性一行**（前面带一个 `·`）。
## ⚠ **0 条特性 ⇒ 整块不画**（连小标题都没有）。
func _draw_feature_rows(entry: Resource, body: Rect2, y: float,
		advance: float, font_body: Font, font_bold: Font) -> void:
	var features := Almanac.feature_entries(_category, entry, _profile)
	if features.is_empty():
		return
	var k := _k()
	var title := Almanac.feature_title()
	# 小标题（没有译文就不画标题，但**特性本身照样画**）
	if title != "":
		if y + advance > body.end.y:
			return
		TextDraw.draw(_target(), font_bold, title,
			TextDraw.baseline_left_aligned(font_bold, title, body.position.x,
				y + font_bold.get_ascent(_fs(7)), _fs(7)),
			_fs(7), COLOR_INK)
		y += advance
	# 每条特性一行（缩进 + 一个 `·` 记号）
	var bullet_x := body.position.x + 10.0 * k
	for item in features:
		var content := String(item["content"])
		if content == "":
			continue
		if y + advance > body.end.y:
			return
		TextDraw.draw(_target(), font_body, "·",
			TextDraw.baseline_left_aligned(font_body, "·", body.position.x,
				y + font_body.get_ascent(_fs(7)), _fs(7)),
			_fs(7), COLOR_INK_DIM)
		TextDraw.draw(_target(), font_body, content,
			TextDraw.baseline_left_aligned(font_body, content, bullet_x,
				y + font_body.get_ascent(_fs(7)), _fs(7)),
			_fs(7), COLOR_INK_DIM)
		y += advance


## **正文区里到底画什么**（按当前页签分发）。
##
## ⚠ 这一段是第 57 轮从 `_draw_right_panel()` 里**原样搬出来**的 ——
##   唯一的变化是它收到的 `body` 已经被**滚动偏移**过了。
func _draw_detail_body_content(entry: Resource, kind: StringName, body: Rect2,
		font_body: Font, font_bold: Font) -> void:
	match StringName(_detail_tab):
		Almanac.DETAIL_BRIEF:
			var brief := Almanac.entry_brief(_category, entry)
			if brief == "":
				brief = tr("ui.almanac.text_missing")
			# ⚠ 第 69 轮新需求 3：**描述文字的下面追加属性条目列表**。
			var brief_height := _draw_paragraph(font_body, brief, body, _fs(7),
				COLOR_INK, false)
			_draw_attribute_list(entry, kind, body, brief_height, font_body, font_bold)
		Almanac.DETAIL_DETAIL:
			_draw_detail_content(entry, kind, body, font_body, font_bold)
		Almanac.DETAIL_FUSION:
			_draw_fusion_content(entry, body, font_body, font_bold)
		Almanac.DETAIL_STORY:
			var story := Almanac.entry_story(_category, entry)
			if story == "":
				story = tr("ui.almanac.story_empty")
			_draw_paragraph(font_body, story, body, _fs(7), COLOR_INK, false)


## **量出当前页签的正文总高度**（第 57 轮）。
##
## 判据按页签分：
##   * 简介 / 故事 —— 长文本：按**换行后**的行数 × 行高；
##   * 详细 —— 两列数值表：行数 × 行高（行高与 `_draw_detail_content()` 同款）；
##   * 融合 —— 配方卡片：按配方条数估算。
##
## ⚠ 这些是**估算**（不是精确测量）—— 它只用来判断"能不能滚"与"滚多远"，
##   差一两像素不影响观感（业主要的是"能滚、能提示"）。
func _measure_detail_content(entry: Resource, kind: StringName, body: Rect2,
		font_body: Font, font_bold: Font) -> float:
	var k := _k()
	var advance := TextDraw.line_advance(_fs(7))
	match StringName(_detail_tab):
		Almanac.DETAIL_BRIEF:
			var brief := Almanac.entry_brief(_category, entry)
			if brief == "":
				brief = tr("ui.almanac.text_missing")
			var brief_height := _text_height(font_body, brief, body.size.x, _fs(7))
			# ⚠ 第 69 轮新需求 3：属性条目列表**也在正文高度里**（否则滚不到）。
			return brief_height + _attribute_list_height(entry, body, advance)
		Almanac.DETAIL_STORY:
			var story := Almanac.entry_story(_category, entry)
			if story == "":
				story = tr("ui.almanac.story_empty")
			return _text_height(font_body, story, body.size.x, _fs(7))
		Almanac.DETAIL_DETAIL:
			if kind in [Almanac.KIND_SCENE_ENVIRONMENT, Almanac.KIND_SCENE_MECHANIC]:
				var long_text := Almanac.entry_detail_text(_category, entry)
				if long_text == "":
					long_text = tr("ui.almanac.text_missing")
				return _text_height(font_body, long_text, body.size.x, _fs(7))
			var rows := Almanac.entry_detail_rows(_category, entry)
			var row_count := rows.size()
			if row_count == 0:
				return advance
			var row_height := maxf(9.0 * k,
				minf(13.0 * k, body.size.y / float(maxi(1, row_count))))
			# ⚠ 第 69 轮新需求 3 追加：「机制详解」段落**也在正文高度里**。
			var table_height := float(row_count) * row_height
			return table_height + _mechanics_height(entry, body, advance)
		Almanac.DETAIL_FUSION:
			var fusions := Almanac.fusion_entries(entry)
			if fusions.is_empty():
				return advance
			var chip_height := minf(46.0 * k, body.size.y * 0.42)
			return float(fusions.size()) * (chip_height + 5.0 * k) + advance
	return body.size.y


## **「机制详解」段落占掉的高度**（第 69 轮新需求 3 追加）。
##
## ⚠ 与 `_draw_mechanics()` **同一套行高算法**（`advance` 一行一条），
##   否则滚到底时最后一行会被裁掉。
func _mechanics_height(entry: Resource, body: Rect2, advance: float) -> float:
	var text := Almanac.entry_mechanics(_category, entry)
	if text == "":
		return 0.0
	return _text_height(Fonts.regular(), text, body.size.x, _fs(6)) + 4.0 * _k()


## **属性条目列表 + 特性**占掉的高度（第 69 / 70 轮）。
##
## ⚠ 与 `_draw_attribute_rows()` / `_draw_feature_rows()` **同一套行高算法**
##   （`advance` 一行一条），否则滚到底时最后一行会被裁掉。
func _attribute_list_height(entry: Resource, body: Rect2, advance: float) -> float:
	var count := Almanac.attribute_entries(_category, entry, _profile).size()
	count += _feature_list_height(entry, advance)
	if count == 0:
		return 0.0
	return advance * float(count) + 4.0 * _k()


## **特性那几行**占掉的高度（第 70 轮）。
##
## = 小标题 1 行 + 每条特性 1 行（**0 条 ⇒ 0**）。
func _feature_list_height(entry: Resource, advance: float) -> int:
	var features := Almanac.feature_entries(_category, entry, _profile)
	if features.is_empty():
		return 0
	var lines := features.size()
	if Almanac.feature_title() != "":
		lines += 1
	return lines


## **一段长文本换行后的总高度**。
func _text_height(font: Font, text: String, width: float, font_size: int) -> float:
	if font == null or text == "":
		return 0.0
	var lines := TextDraw.wrap_lines(font, text, font_size, width)
	if lines.is_empty():
		return 0.0
	return float(lines.size()) * TextDraw.line_advance(font_size)


## **上下两端的半透明遮罩**（第 57 轮：业主要求的"提示可以拖曳/滚动"）。
##
## ⚠ **只在真的还有内容的那一端才画**：
##   还没滚到顶 -> 上端画；还没滚到底 -> 下端画。
##   两端都到底时（内容装得下）就**什么都不画**（不打扰玩家）。
func _draw_scroll_edge_masks(body: Rect2) -> void:
	var k := _k()
	var mask_h := 10.0 * k
	if _detail_scroll > 0.5:
		# 上端：从深到浅（提示"上面还有"）
		_draw_edge_fade(Rect2(body.position, Vector2(body.size.x, mask_h)), true)
	if _detail_scroll < _detail_scroll_max - 0.5:
		# 下端：从浅到深（提示"下面还有"）
		_draw_edge_fade(Rect2(Vector2(body.position.x, body.end.y - mask_h),
			Vector2(body.size.x, mask_h)), false)


## **一端的渐变遮罩**（`at_top` = 这一端是上边）。
func _draw_edge_fade(rect: Rect2, at_top: bool) -> void:
	var steps := 8
	var canvas := _target()
	# ⚠ 用**深色**（`COLOR_BORDER`）而不是浅色 —— 米色纸上的浅色遮罩看不见。
	#   最大不透明度 0.5：足够显眼，又不会挡住正文。
	var max_alpha := 0.5
	for step in steps:
		var t := float(step) / float(steps)
		var alpha := max_alpha * (1.0 - t)
		var band := Rect2(Vector2(rect.position.x, rect.position.y + rect.size.y * t),
			Vector2(rect.size.x, rect.size.y / float(steps) + 1.0))
		if not at_top:
			# 下端：顺序反过来（越靠下越深）
			band = Rect2(Vector2(rect.position.x, rect.position.y + rect.size.y * (1.0 - t)),
				Vector2(rect.size.x, rect.size.y / float(steps) + 1.0))
			alpha = max_alpha * t
		canvas.draw_rect(band, Color(COLOR_BORDER, alpha), true)


## 详情页的一个页签
##
## ⚠ 第 69 轮：**锁住的页签要置灰**（业主：*"未解锁时置灰、点不动"*）。
##   判据走 `Almanac.detail_tab_locked()` —— 与"这个页签列不列出来"
##   （`Almanac.detail_tabs()`）是**两件事**。
func _draw_detail_tab(tab: Dictionary, rect: Rect2, accent: Color,
		font_bold: Font) -> void:
	var k := _k()
	if rect.size.x <= 0.0:
		return
	var active: bool = tab["id"] == _detail_tab
	var hovered := _hover_id == HID_DETAIL_TAB + String(tab["id"])
	var locked := Almanac.detail_tab_locked(_category, tab["id"], _profile)
	var fill := COLOR_PAPER.darkened(0.10)
	if active:
		fill = COLOR_PAPER_LIGHT
	elif hovered:
		fill = COLOR_PAPER.darkened(0.03)
	# 锁住的那一页**压暗**（与列表页锁定页签同一套做法，见 `_draw_tab()`）
	if locked and not active:
		fill = fill.darkened(0.45)
	_draw_round(rect, fill, 3.0 * k, COLOR_BORDER_SOFT, maxf(1.0, k))
	if active:
		draw_rect(Rect2(Vector2(rect.position.x + 2.0 * k, rect.end.y - 3.0 * k),
			Vector2(rect.size.x - 4.0 * k, 2.0 * k)), accent, true)
	# 锁住的那一页用更暗的字（与置灰底色配套）
	var text_color := COLOR_INK if active else COLOR_INK_DIM
	if locked and not active:
		text_color = COLOR_INK_DIM.darkened(0.45)
	_draw_line(font_bold, String(tab["name"]), rect, _fs(7), text_color)


## 「详细」页签：植物 / 僵尸显示数值表；场景 / 增益显示长文
func _draw_detail_content(entry: Resource, kind: StringName, body: Rect2,
		font_body: Font, font_bold: Font) -> void:
	var k := _k()
	if kind in [Almanac.KIND_SCENE_ENVIRONMENT, Almanac.KIND_SCENE_MECHANIC]:
		var long_text := Almanac.entry_detail_text(_category, entry)
		if long_text == "":
			long_text = tr("ui.almanac.text_missing")
		_draw_paragraph(font_body, long_text, body, _fs(7), COLOR_INK, false)
		return
	if kind == Almanac.KIND_PERK:
		# 增益：一段效果说明 + 一行"尚未接入玩法"的如实提示
		var perk_text := Almanac.entry_detail_text(_category, entry)
		if perk_text == "":
			perk_text = tr("ui.almanac.text_missing")
		var used := _draw_paragraph(font_body, perk_text, body, _fs(7), COLOR_INK, false)
		var notice := Rect2(
			Vector2(body.position.x, body.position.y
				+ float(used) * TextDraw.line_advance(_fs(7)) + 3.0 * k),
			Vector2(body.size.x, body.size.y))
		if notice.position.y < body.end.y - 6.0 * k:
			_draw_paragraph(font_body, tr("ui.almanac.perk.not_wired"), notice, _fs(6),
				COLOR_BUTTON_RED.darkened(0.05))
		return
	# 植物 / 僵尸：两列数值表
	var rows := Almanac.entry_detail_rows(_category, entry)
	if rows.is_empty():
		_draw_line(font_body, tr("ui.almanac.text_missing"), body, _fs(7), COLOR_INK_DIM)
		return
	var row_count := rows.size()
	var row_height := maxf(9.0 * k,
		minf(13.0 * k, body.size.y / float(maxi(1, row_count))))
	var label_width := body.size.x * 0.36
	for index in row_count:
		var row: Dictionary = rows[index]
		var y := body.position.y + float(index) * row_height
		if y + row_height > body.end.y + 0.5:
			break
		var label_rect := Rect2(Vector2(body.position.x, y),
			Vector2(label_width, row_height))
		var value_rect := Rect2(Vector2(body.position.x + label_width, y),
			Vector2(body.size.x - label_width, row_height))
		_draw_line(font_bold, String(row["label"]), label_rect, _fs(6),
			COLOR_INK_DIM, false)
		_draw_line(font_body, String(row["value"]), value_rect, _fs(7), COLOR_INK, false)
		if index < row_count - 1:
			var line_y := y + row_height - 1.0 * k
			# ⚠ 第 70 轮修：**必须画到 `_target()`**（= 裁剪层）——
			#   这段正文是在 `_detail_body_layer` 的 draw 信号里画的，
			#   写死 `self.draw_line()` 会被引擎**静默丢弃**（见 `_draw_shape()` 的说明）。
			_target().draw_line(Vector2(body.position.x, line_y),
				Vector2(body.end.x, line_y), Color(COLOR_BORDER_SOFT, 0.25),
				maxf(1.0, k))
	# ⚠ 第 69 轮新需求 3 追加：**数值表下面**再来一段「机制详解」。
	#   文本**完全由翻译文件控制**（`ui.almanac.mech.<id>`）；没有键就不显示。
	var table_bottom := body.position.y + float(row_count) * row_height
	_draw_mechanics(entry, Rect2(Vector2(body.position.x, table_bottom + 4.0 * k),
		Vector2(body.size.x, maxf(0.0, body.end.y - table_bottom - 4.0 * k))),
		font_body)


## **「机制详解」段落**（第 69 轮新需求 3 追加）。
##
## 业主：*"详细页在展示具体[数值表]之外，下面再追加一段文字，用来详细介绍一个
## 植物的机制给玩家（这只是一段文字，没有实际的游戏效果，由语言翻译文件控制它）"*
##
## ⚠ 文本来自 `Almanac.entry_mechanics()`（= `ui.almanac.mech.<id>` 的译文）；
##   **没有键就不画**（那一段直接不出现）。
func _draw_mechanics(entry: Resource, rect: Rect2, font_body: Font) -> void:
	if rect.size.y <= 0.0:
		return
	var text := Almanac.entry_mechanics(_category, entry)
	if text == "":
		return
	# 上面先来一条分隔线（与数值表区分开）
	# ⚠ 第 70 轮修：**必须画到 `_target()`**（= 裁剪层），理由同 `_draw_detail_content()`。
	_target().draw_line(Vector2(rect.position.x, rect.position.y - 2.0 * _k()),
		Vector2(rect.end.x, rect.position.y - 2.0 * _k()),
		Color(COLOR_BORDER_SOFT, 0.35), maxf(1.0, _k()))
	_draw_paragraph(font_body, text,
		Rect2(rect.position, rect.size), _fs(6), COLOR_INK_DIM, false)


## 「融合」页签：把 `core/fusion.gd` 的配方画成`[原料] + [原料] = [产物]`
func _draw_fusion_content(entry: Resource, body: Rect2, font_body: Font,
		font_bold: Font) -> void:
	var k := _k()
	var fusions := Almanac.fusion_entries(entry)
	if fusions.is_empty():
		_draw_line(font_body, tr("ui.almanac.fusion_empty"), body, _fs(7), COLOR_INK_DIM)
		return
	var chip_height := minf(46.0 * k, body.size.y * 0.42)
	var gap := 5.0 * k
	var y := body.position.y
	var drawn := 0
	for role in ["result", "ingredient"]:
		var matches: Array = []
		for item in fusions:
			if String(item["role"]) == role:
				matches.append(item)
		if matches.is_empty():
			continue
		var heading_key := "ui.almanac.fusion_heading_result" if role == "result" \
			else "ui.almanac.fusion_heading_ingredient"
		if y + 10.0 * k > body.end.y:
			break
		_draw_line(font_bold, tr(heading_key),
			Rect2(Vector2(body.position.x, y), Vector2(body.size.x, 10.0 * k)),
			_fs(6), COLOR_INK_DIM, false)
		y += 11.0 * k
		for item in matches:
			if y + chip_height > body.end.y + 2.0 * k:
				break
			_draw_fusion_formula(item, Rect2(Vector2(body.position.x, y),
				Vector2(body.size.x, chip_height)), font_body, font_bold)
			y += chip_height + gap
			drawn += 1
	if drawn == 0:
		_draw_line(font_body, tr("ui.almanac.fusion_empty"), body, _fs(7), COLOR_INK_DIM)


## **「融合」页里所有芯片的布局**（第 69 轮新需求 2）。
##
## 返回 `[{plant_id, rect}]` —— `rect` 是**裁剪层内**的坐标
## （与 `_draw_fusion_content()` 画的位置完全一致）。
##
## ⚠ 绘制与热区**必须用同一个布局** —— 否则"看到的"与"点得到的"会错位。
##   所以这里抽出这一个函数，两边共用。
func _fusion_chip_layout(entry: Resource, body: Rect2) -> Array:
	var k := _k()
	var result: Array = []
	var fusions := Almanac.fusion_entries(entry)
	if fusions.is_empty():
		return result
	var chip_height := minf(46.0 * k, body.size.y * 0.42)
	var gap := 5.0 * k
	var y := body.position.y
	for role in ["result", "ingredient"]:
		var matches: Array = []
		for item in fusions:
			if String(item["role"]) == role:
				matches.append(item)
		if matches.is_empty():
			continue
		if y + 10.0 * k > body.end.y:
			break
		y += 11.0 * k
		for item in matches:
			if y + chip_height > body.end.y + 2.0 * k:
				break
			var row := Rect2(Vector2(body.position.x, y), Vector2(body.size.x, chip_height))
			var slots := _fusion_slots(item)
			var chip_rects := _fusion_chip_rects(item, row)
			for index in 3:
				result.append({"plant_id": String(slots[index]),
					"rect": chip_rects[index]})
			y += chip_height + gap
	return result


## **把「融合」页的芯片热区加进去**（第 69 轮新需求 2）。
##
## ⚠ 正文画在**裁剪层**里（层内坐标以层的左上角为原点），
##   而热区是**面板坐标** ⇒ 要加上层的位置。
##   还要算上**滚动偏移**（正文可能被滚过）。
func _add_fusion_chip_hotspots() -> void:
	if _detail_body_layer == null:
		return
	var entry := _current_entry()
	if entry == null:
		return
	var body := Rect2(Vector2.ZERO, _detail_body_layer.size)
	var shifted := Rect2(
		Vector2(body.position.x, body.position.y - _detail_scroll),
		Vector2(body.size.x, maxf(body.size.y, body.size.y)))
	for item in _fusion_chip_layout(entry, shifted):
		var plant_id := String(item["plant_id"])
		if plant_id == "":
			continue
		# ⚠ 不可查看的芯片**不可点**（`enabled = false` 让 `_hit_test()` 跳过它）。
		var clickable := _fusion_chip_clickable(plant_id)
		var local_rect: Rect2 = item["rect"]
		var panel_rect := Rect2(
			local_rect.position + _detail_body_layer.position, local_rect.size)
		_add_hotspot(HID_FUSION_CHIP + plant_id, panel_rect, clickable)


## 一条融合配方的公式行：三个小卡片 + `+` / `=`
func _draw_fusion_formula(item: Dictionary, rect: Rect2, font_body: Font,
		font_bold: Font) -> void:
	var k := _k()
	var slots := _fusion_slots(item)
	var chip_rects := _fusion_chip_rects(item, rect)
	var symbols := [" + ", " = "]
	for index in 3:
		_draw_plant_chip(String(slots[index]), chip_rects[index], index == 2,
			font_body, font_bold)
		if index < 2:
			var gap_rect := Rect2(
				Vector2(chip_rects[index].end.x, rect.position.y),
				Vector2(22.0 * k, rect.size.y))
			_draw_line(font_bold, String(symbols[index]), gap_rect, _fs(8), COLOR_INK)


## **一条配方里的三个槽位**（`[原料1, 原料2, 产物]`；缺的原料是空串）。
func _fusion_slots(item: Dictionary) -> Array:
	var ingredients: Array = item["ingredients"]
	var slots: Array = []
	for ingredient in ingredients:
		slots.append(String(ingredient))
	while slots.size() < 2:
		slots.append("")
	slots.append(String(item["result"]))
	return slots


## **一条配方里三个芯片的矩形**（与 `_draw_fusion_formula()` 同一套算法）。
##
## ⚠ 第 69 轮新需求 2：芯片**可点击**（跳到对应的植物条目），
##   所以热区与绘制**必须用同一个几何** —— 抽成这一个函数，两边共用。
func _fusion_chip_rects(item: Dictionary, rect: Rect2) -> Array:
	var k := _k()
	# 芯片宽度按"整行放得下"算：5 个字符宽的符号 + 3 张卡
	var chip_width := minf(56.0 * k, (rect.size.x - 34.0 * k) / 3.0)
	var total := chip_width * 3.0 + 2.0 * 22.0 * k
	var x := rect.position.x + (rect.size.x - total) * 0.5
	var result: Array = []
	for index in 3:
		result.append(Rect2(Vector2(x, rect.position.y),
			Vector2(chip_width, rect.size.y)))
		x += chip_width
		if index < 2:
			x += 22.0 * k
	return result


## 融合配方里的一株植物小卡（占位图形 + 名字）
##
## ⚠ 第 69 轮新需求 2：**可点击**（跳到那株植物的条目）——
##   前提是那株植物**已解锁、可以查看**（判据走 `Almanac.entry_locked()`）。
##   不可查看的芯片**不可点**（点了给提示）。
##   悬停 / 手指按住时**高亮**，样式与其它地方统一（底色 `lightened(0.14)`）。
func _draw_plant_chip(plant_id: String, rect: Rect2, is_result: bool, font_body: Font,
		font_bold: Font) -> void:
	var k := _k()
	if plant_id == "":
		_draw_round(rect, COLOR_PAPER.darkened(0.12), 3.0 * k, COLOR_BORDER_SOFT,
			maxf(1.0, k))
		_draw_line(font_body, tr("ui.almanac.fusion_unknown"), rect, _fs(6), COLOR_INK_DIM)
		return
	var plant: Resource = ContentRegistry.plant_by_id(plant_id)
	var color := Color(0.5, 0.5, 0.5)
	var shape: StringName = &"rect"
	var body_size := Vector2(20.0, 20.0)
	if plant != null:
		var icon := Almanac.entry_icon(Almanac.CATEGORY_PLANTS, plant)
		color = icon["color"]
		shape = StringName(icon["shape"])
		body_size = Vector2(icon["size"])
	var border := COLOR_BORDER if is_result else COLOR_BORDER_SOFT
	# ⚠ 第 69 轮：**悬停高亮**（与卡片悬停同一套做法：`lightened(0.14)`）
	var chip_fill := color.darkened(0.18)
	var hovered := _hover_id == HID_FUSION_CHIP + plant_id
	if hovered and _fusion_chip_clickable(plant_id):
		chip_fill = chip_fill.lightened(0.14)
	_draw_round(rect, chip_fill, 3.0 * k, border,
		maxf(1.0, 2.0 * k if is_result else 1.2 * k))
	# 小图标
	var icon_box := Vector2(rect.size.x * 0.42, rect.size.y * 0.46)
	var fit := minf(icon_box.x / maxf(1.0, body_size.x),
		icon_box.y / maxf(1.0, body_size.y))
	var shape_size := body_size * fit
	_draw_shape(Rect2(Vector2(rect.get_center().x - shape_size.x * 0.5,
		rect.position.y + 3.0 * k), shape_size), shape, color, COLOR_BORDER,
		maxf(1.0, k))
	var name_rect := Rect2(Vector2(rect.position.x + 1.0 * k, rect.end.y - rect.size.y * 0.38),
		Vector2(rect.size.x - 2.0 * k, rect.size.y * 0.36))
	var name_text := plant_id
	if plant != null:
		name_text = Almanac.entry_name(Almanac.CATEGORY_PLANTS, plant)
	_draw_wrapped_centered(font_bold, name_text, name_rect, _fs(5), COLOR_TEXT_LIGHT, 1)


## **这个融合芯片能不能点**（第 69 轮新需求 2）。
##
## 前提：那株植物**已解锁、可以查看**（`Almanac.entry_locked()` 为 false）。
## 不可查看的芯片**不可点**（点了给提示"该植物尚未解锁"）。
func _fusion_chip_clickable(plant_id: String) -> bool:
	if plant_id == "":
		return false
	var plant: Resource = ContentRegistry.plant_by_id(plant_id)
	if plant == null:
		return false
	return not Almanac.entry_locked(Almanac.CATEGORY_PLANTS, plant, _profile)


# ---------------------------------------------------------------------------
# 详情页左栏的立绘（**独立的子控件**，每帧只重画这一块）
# ---------------------------------------------------------------------------

func _draw_portrait_layer() -> void:
	if not _open or _view != VIEW_DETAIL:
		return
	var entry := _current_entry()
	if entry == null:
		return
	var k := _k()
	var area := Rect2(Vector2.ZERO, _portrait_layer.size)
	if area.size.x <= 2.0 or area.size.y <= 2.0:
		return
	var kind := Almanac.entry_kind(_category, entry)
	var icon := Almanac.entry_icon(_category, entry)
	var accent := _detail_accent(kind)
	var center := Vector2(area.size.x * 0.5, area.size.y * 0.44)
	var ball_radius := minf(area.size.x, area.size.y) * 0.40
	# 放射状的浅色光晕（参考图 3 左栏那一圈绿色放射纹的简化版）
	for ring in 3:
		var ring_radius := ball_radius * (1.0 - float(ring) * 0.17)
		_portrait_layer.draw_circle(center, ring_radius,
			accent.lightened(0.10 + float(ring) * 0.06))
	# 底座（一条深色圆角横条，让"站着"的生物有个落脚点）
	var pedestal := Rect2(Vector2(area.size.x * 0.16, center.y + ball_radius * 0.62),
		Vector2(area.size.x * 0.68, 7.0 * k))
	_draw_round_on(_portrait_layer, pedestal, Color(0.0, 0.0, 0.0, 0.22), 3.0 * k)
	# 生物本体：体形等比缩放到球内，带"呼吸"的 idle 动画
	var body_size: Vector2 = Vector2(icon["size"])
	if kind == Almanac.KIND_PLANT or kind == Almanac.KIND_ZOMBIE:
		body_size = entry.box_size()
	var fit := minf(ball_radius * 1.25 / maxf(1.0, body_size.x),
		ball_radius * 1.25 / maxf(1.0, body_size.y))
	var shape_size := body_size * fit
	var bob := sin(_idle_t * 2.4) * 1.6 * k
	var breathe := 1.0 + sin(_idle_t * 1.2) * 0.025
	shape_size *= breathe
	var shape_rect := Rect2(
		center + Vector2(-shape_size.x * 0.5, -shape_size.y * 0.5 + bob), shape_size)
	# 先画一圈深色描边，再画本体（占位图形"描边在内侧"的口径由形状函数负责）
	_draw_shape_on(_portrait_layer, shape_rect, StringName(icon["shape"]),
		icon["color"], COLOR_BORDER, maxf(1.0, 2.0 * k))
	# 占位图形里写上名字：与游戏里 `gameplay/placeholder_visual.gd` 的占位方块
	# 同一个口径（"这是占位美术"），也让一块纯色不至于看不出是谁。只给植物 / 僵尸写，
	# 场景 / 增益的标题已经在面板顶部了，不必重复。
	#
	# ⚠ **只画得下时才画**（第 53 轮验收：150% GUI 缩放下 "Peashooter" 被逐字拆成
	#   "Peashoote / r"）。做法是先把字号一路降到能一行放下；降到最小还放不下就干脆不写
	#   （名字在上面的标题里已经有了）。
	if (kind == Almanac.KIND_PLANT or kind == Almanac.KIND_ZOMBIE) \
			and shape_size.x >= 26.0 * k and shape_size.y >= 26.0 * k:
		var inside_name := Almanac.entry_name(_category, entry)
		var inside_max_width := shape_size.x * 0.82
		var inside_font := Fonts.regular()
		var inside_size := _fs(6)
		var inside_min := maxi(4, _fs(4))
		while inside_size > inside_min \
				and TextMetrics.advance_width(inside_font, inside_name, inside_size) \
					> inside_max_width:
			inside_size -= 1
		if TextMetrics.advance_width(inside_font, inside_name, inside_size) \
				<= inside_max_width:
			TextDraw.draw_block_centered(_portrait_layer, inside_font, inside_name,
				shape_rect.get_center(), inside_size, COLOR_TEXT_LIGHT, inside_max_width,
				maxi(1, int(round(k))), COLOR_TEXT_SHADOW, 0.0)
