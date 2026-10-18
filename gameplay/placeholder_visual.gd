extends Node2D

## 临时占位可视化组件（第 11 轮新增；规则见 docs/GAME_DESIGN_DETAILED.md 12.6）。
##
## 用途：在**不引入任何美术资源**的前提下，用一个"带名字的抽象小图形"代表
## 植物 / 僵尸 / 防具 / 子弹等一切需要美术的东西。
##
## ── 画法（全部落在整数虚拟像素上）────────────────────────────
##   1. 先按 size 画整块**深色描边**；
##   2. 再向内缩 OUTLINE_WIDTH 画**填充色** —— 即描边在矩形**内侧**，
##      于是组件占用的尺寸正好等于 size，不会因为描边把格子撑大；
##   3. 最后在内部居中画名字（中文），文字**同样带深色描边**
##      （否则在草坪 / 庭院的深色背景上看不清）；
##      名字过长时按**逐字换行**拆成多行（中文没有词边界，逐字即可）。
##
## ── 本组件不做什么 ──────────────────────────────────────────
##   不认识植物与僵尸，也不读数据资源：颜色 / 尺寸 / 名字由调用方给出。
##   类别预设只是"省事的默认值"（见 style_for）。
##
## ── 将来怎么替换 ────────────────────────────────────────────
##   真实美术接入后（路线图 G1），实体把本组件换成 Sprite2D / AnimatedSprite2D 即可，
##   实体逻辑只依赖"有个可视节点挂在实体下"，不依赖形状。

const Fonts = preload("res://core/fonts.gd")
## 用 `health_visible()` 查询"生物生命值"显示开关（它同时决定文字要不要上移）
const HealthLabels = preload("res://ui/creature_health_labels.gd")
## **文字打印的唯一实现**（第 41 轮）：换行、行距、按墨迹居中都走它
## （`TextDraw` 里面再用 `core/text_metrics.gd` 的墨迹度量）
const TextDraw = preload("res://core/text_draw.gd")

## 类别：决定占位图形的默认配色与尺寸
const CATEGORY_PLANT := "plant"
const CATEGORY_ZOMBIE := "zombie"
const CATEGORY_ARMOR := "armor"
const CATEGORY_PROJECTILE := "projectile"
const CATEGORY_OTHER := "other"

## ── **占位形状**（第 47 轮新增）──────────────────────────────
##
## ⚠ 这四个记号与 `core/data/bullet_data.gd` 的 `SHAPE_*` 是**同一套字符串**
##   （有意在这边重复定义一份）：本组件不认识"子弹数据"，它只认识"我要画成什么形状"，
##   两边靠记号对齐 —— `Projectile._build_visual()` 把数据里归一后的 shape 原样传进来。
##   谁都没有 `class_name`，因此不引入跨文件常量依赖；写错时 `normalize_shape()`
##   会退回矩形（= 第 46 轮的行为），不会画不出东西。
##
## rect   **缺省**：整块矩形（植物 / 僵尸 / 防具 / 小推车全都在用它，**不能变**）；
## circle 内切圆（描边画在圆内侧，与矩形"描边不撑大组件"的口径一致）；
## star   五角星（内半径 = 外半径 × `STAR_INNER_RADIUS_RATIO`）；
## bamboo 朝**局部 +x** 的笋形（尖在 +box.x/2，底部在 -box.x/2、底宽 box.y）。
##        朝向 / 自转由**节点自身的 rotation** 决定，本组件只按局部坐标画。
const SHAPE_RECT := &"rect"
const SHAPE_CIRCLE := &"circle"
const SHAPE_STAR := &"star"
const SHAPE_BAMBOO := &"bamboo"
const SHAPE_ALL: Array[StringName] = [SHAPE_RECT, SHAPE_CIRCLE, SHAPE_STAR, SHAPE_BAMBOO]

## 五角星的**内半径 / 外半径**。0.45 是五角星的标准比例附近（1 : 0.382 是正五角星，
## 0.45 让五个角略胖一点 —— 6 像素的子弹上太尖的角会看不见）。
const STAR_INNER_RADIUS_RATIO := 0.45
## 圆的分段数。占位图形最大也就 32 像素，24 段已经看不出折线，又不浪费顶点。
const CIRCLE_SEGMENTS := 24

## 把数据里读到的形状归一成已知记号（写错 -> 退回矩形）
static func normalize_shape(value) -> StringName:
	if value is StringName or value is String:
		var token := StringName(String(value).strip_edges().to_lower())
		return token if SHAPE_ALL.has(token) else SHAPE_RECT
	return SHAPE_RECT

## 矩形描边宽度的**缺省值**（虚拟像素）。
##
## ⚠ 第 28 轮起它是"每个类别自己的值"（见 `style_for()` 里的 `outline_width`）：
##   业主：*"一些组件（比如植物子弹）的描边太粗使其看上去太笨重，我希望你将其变细"*
##   —— 6×6 的子弹用 2 像素描边时，里面只剩 2×2 的填充，看上去就是个空心框。
##   现在子弹用 **1**，其它类别仍是 2。改这里就是改"缺省值"，
##   改具体某个类别请看 `style_for()` 里那一行。
const OUTLINE_WIDTH := 2
## 文字描边宽度（虚拟像素）
const TEXT_OUTLINE := 2
## ⚠ 第 41 轮删掉了原来的 `LINE_EXTRA`：行距改成由 `core/text_draw.gd` 统一算
##   （= 字号 × `INK_RATIO` + `LINE_GAP`，见那个文件头的实测表）。
##   想调"名字两行之间有多空"，改的是 `TextDraw.LINE_GAP`，**不是**本文件。

## ── 状态色（第 16 轮新增）────────────────────────────────────
## 僵尸处于寒冷 / 冻结状态时，把占位图形的**填充色**换掉——这样实机截图就能看出
## 状态有没有真的生效，不必等真实美术与动画（G2）。
## 三个颜色都与草坪的绿、僵尸的常态红明确区分：
##   寒冷 = 青蓝（"结了一层霜"），冻结 = 近白蓝（"冻透了"）。
## 真实美术接入后这两个常量随占位图形一起删除（G4）。
const CHILLED_COLOR := Color(0.35, 0.70, 0.95)
const FROZEN_COLOR := Color(0.80, 0.92, 1.00)

## 占位图形的尺寸（虚拟像素）。取偶数，保证左右对称落在整数像素上。
var box_size := Vector2(28, 28)
## 占位图形的形状（取上面的 `SHAPE_*`；第 47 轮新增）。
## 缺省矩形 = 第 46 轮及以前的样子；植物 / 僵尸 / 防具 / 小推车都不写它。
var shape: StringName = SHAPE_RECT
var fill_color := Color(0.30, 0.95, 0.35)
var outline_color := Color(0.04, 0.07, 0.04, 0.95)
## **文字描边的颜色**（第 28 轮拆出来的）。
##
## 为什么要与 `outline_color` 分开：方块的描边按"植物的层"上色（第 28 轮：南瓜头是纯蓝、
## 莲叶是暗黄……见 `core/plant_layers.gd`），而**文字**如果跟着变成蓝色会在色块上发糊。
## 因此两者各有一个字段，缺省值相同（都不写时与第 27 轮完全一致）。
var text_outline_color := Color(0.04, 0.07, 0.04, 0.95)
var text_color := Color(1, 1, 1)
## **方块的描边宽度**（虚拟像素；第 28 轮起按类别给，见 `style_for()`）。
## 描边画在矩形**内侧**，所以加粗描边只会吃掉填充，不会把组件撑大。
var outline_width := OUTLINE_WIDTH
var text := ""
var font_size := 6
var show_text := true

## **受击闪烁的当前不透明度**（0 = 不闪，第 20 轮新增）。
##
## 由实体每帧写入（规则在 `ui/hit_flash.gd`：淡入 -> 保持 1 厘秒 -> 淡出）。
## 本组件只把它当作"盖一层白的不透明度"，不认识计时 —— 见 `_draw_flash_overlay()`。
var flash_amount: float = 0.0

## **叶绿素携带者的闪光量**（0 = 不亮，1 = 最亮），由实体每帧写入。
##
## 第 29 轮业主的规格：*"携带着 plant food 的僵尸的全身会周期性地柔和地渐变闪烁
## 明显的黄绿色闪光，作为视觉提示。"*
## 计时（周期、曲线）在 `gameplay/entities/zombie.gd`，本组件只负责画。
var plant_food_glow: float = 0.0

## ── **黄油糊脸的面部黄油**（第 49 轮新增）──────────────────────
##
## 业主第 49 轮：*"陷入 buttered 状态的实体（植物/僵尸）的「面部区域」会显示
## 一块黏在脸上的黄油作为外观上的提示。"*
##
## 本组件不认识"条件"，只认识一个布尔量与"脸朝哪一边"：
## 实体在自己的 `_refresh_condition_visual()` 里写这两个字段（条件的唯一真相在
## `core/entity_condition.gd`），于是"什么时候显示"与"画成什么样"彻底分开。
##
## `butter_face_side`：-1 = 脸朝左、+1 = 脸朝右、0 = 居中（植物 / 不分朝向的东西）。
## 黄油画在占位图形**上缘**、向这一侧偏一点 —— 这就是"脸上"在这套占位图形里的表达。
var buttered: bool = false
var butter_face_side: float = 0.0
## 黄油的颜色 = 子弹 `butter.tres` 的外观色 `#f8e8aa`（同一块黄油，颜色只写这一次）。
const BUTTER_COLOR := Color(0.972549, 0.909804, 0.666667)
## 黄油外圈的颜色（暗一点的黄油色，让浅色黄油在浅色实体上也看得清）
const BUTTER_OUTLINE_COLOR := Color(0.478431, 0.372549, 0.109804, 0.95)
## 黄油块相对实体尺寸的比例（宽 / 高），以及"贴在上缘往下多少像素"
const BUTTER_WIDTH_RATIO := 0.5
const BUTTER_HEIGHT_RATIO := 0.22
const BUTTER_MIN_WIDTH := 4.0
const BUTTER_MIN_HEIGHT := 3.0
const BUTTER_MAX_WIDTH := 10.0
const BUTTER_MAX_HEIGHT := 6.0
const BUTTER_TOP_MARGIN := 1.0
const BUTTER_SIDE_RATIO := 0.20

## 闪光的颜色：**明显的黄绿色**（业主指定的观感）
const PLANT_FOOD_GLOW_COLOR := Color(0.62, 1.0, 0.20)

## ── **"就是它入侵了房屋"的标记**（第 32 轮新增）────────────────
##
## 业主：*"游戏要告诉玩家是哪个僵尸成功走到了房屋跟前（这个涉及到之后的动画演出效果）"*。
## 占位阶段用一个**醒目的红框**（画在图形外面、比描边粗）表达，
## 由 `gameplay/entities/zombie.gd` 的 `mark_house_intruder()` 打开。
## 真实美术接入后（G1）换成对那一只的动画/高亮即可，**计时与判定一行都不用改**。
var house_intruder: bool = false
const HOUSE_INTRUDER_COLOR := Color(1.0, 0.13, 0.08, 1.0)
## 红框画在图形外多少像素、线宽多少
const HOUSE_INTRUDER_PADDING := 3.0
const HOUSE_INTRUDER_WIDTH := 2.0

## 闪光叠上去时**最大**的不透明度。
##
## ⚠ 不是 1.0：满不透明会把僵尸变成一整块黄绿色、连名字都盖掉；
##   0.75 既能"明显看得出在闪"，又保留了本来的红色与文字。
const PLANT_FOOD_GLOW_MAX_ALPHA := 0.75

## 遮罩颜色：**白色**（业主："加上一个白色遮罩"）
const FLASH_COLOR := Color(1, 1, 1)

## **名字下面那一行小字**的内容来源（第 17 轮新增）。
##
## 业主需要土豆地雷在名字下面显示"还需要多久准备好"：`(7.5)` 这样。
## 那行字的内容是**活的**（每帧都可能变），因此不存字符串，
## 而是存一个**返回字符串的 Callable**（由实体提供，例如
## `gameplay/entities/plant.gd` 的 `visual_sub_text()`）。
##
## `Callable()` 为空时表示"没有第二行"。
## 为什么不直接让实体每帧 `set_sub_text()`：那需要实体每帧都碰 UI，
## 而"每帧要画什么"本来就该由绘制方问一次（`_draw()` 里调一次 Callable 最省）。
var sub_text_provider := Callable()
## 第二行的字号（比名字小一号，避免两行挤在一起）
var sub_font_size := 5
## 第二行与占位图形下缘的空隙（虚拟像素）
const SUB_TEXT_BOTTOM_GAP := 2.0
## 有第二行（倒计时）时，**名字**整体上移这么多（虚拟像素），给它腾位置
const SUB_TEXT_NAME_LIFT := 2.0

## **整个文字块额外的竖直偏移**（虚拟像素，负数 = 往上移，第 18 轮新增）。
##
## 业主第 18 轮：*"土豆雷的准备剩余时间的显示的位置被显示血量的功能挡住了。
## 我现在希望：当血量显示功能开启期间，植物的名字以及植物上面显示的剩余时间的位置
## 都被上移一些，以防被挡住。血量显示功能关闭期间，移回原位。"*
##
## 所以它同时作用于**名字**与**名字下面那一行**：两者是一个整体，
## 只移其中一个会出现"名字让开了、倒计时还被挡着"的半截状态。
##
## ⚠ **第 19 轮改成"绘制时现算"**（`name_offset()`）。原因是一个真 bug：
##   第 18 轮是植物每帧把答案**写进**这个变量，而那要求"植物一定在 tick"。
##   实测业主看到的是"生成一个生物时照设置隐藏/显示一次，之后按 F9 就不动了"——
##   也就是这个缓存在某些路径上没有跟上开关。
##   现在 `_draw()` 每次都问一次 `HealthLabels.health_visible(owner)`，
##   与生命值文字**同一个判据、同一帧**，从结构上不可能不同步。
##   （`_draw()` 本来就每帧跑，因此这是一次属性查找，没有额外开销。）
## 这个变量仍然保留：它给非生物的调用方（或测试）一个直接指定的手段。
var name_offset_y: float = 0.0


## 按类别套用预设（颜色 / 字号 / 是否显示名字），并设置名字与**体型**。
##
## `p_size` 一般来自实体的数据字段（例如 `PlantData.body_size`）——
## **体型属于数据，不属于占位图形**：真实美术接入后体型仍然有用（碰撞箱）。
## 传 Vector2.ZERO 表示"用该类别的预设尺寸"（只有临时样例才会这样用）。
##
## `p_shape`（第 47 轮，可选）是占位形状（取 `SHAPE_*`）：只有子弹用得上
## （圆 / 星 / 笋），其它类别不传 = 矩形 = 第 46 轮之前的样子。
func configure(category: String, p_text: String, p_size := Vector2.ZERO,
		p_shape: StringName = SHAPE_RECT) -> void:
	var style := style_for(category)
	box_size = p_size if p_size != Vector2.ZERO else style["size"]
	fill_color = style["color"]
	font_size = style["font_size"]
	show_text = style["show_text"]
	outline_width = int(style.get("outline_width", OUTLINE_WIDTH))
	shape = normalize_shape(p_shape)
	text = p_text
	queue_redraw()


## 改名（例如语言切换后重新取译文）。
func set_text(p_text: String) -> void:
	if text == p_text:
		return
	text = p_text
	queue_redraw()


## 类别预设。颜色刻意与草坪的绿拉开距离（12.6）：植物鲜绿、僵尸红、其他各自一色。
static func style_for(category: String) -> Dictionary:
	match category:
		CATEGORY_PLANT:
			return {
				"size": Vector2(28, 28),
				"color": Color(0.30, 0.95, 0.35),
				"font_size": 6,
				"show_text": true,
				"outline_width": OUTLINE_WIDTH,
			}
		CATEGORY_ZOMBIE:
			# 僵尸比植物**更瘦、更"站立"**（12.6）
			return {
				"size": Vector2(18, 34),
				"color": Color(0.95, 0.25, 0.25),
				"font_size": 6,
				"show_text": true,
				"outline_width": OUTLINE_WIDTH,
			}
		CATEGORY_ARMOR:
			return {
				"size": Vector2(22, 14),
				"color": Color(0.95, 0.60, 0.20),
				"font_size": 5,
				"show_text": true,
				"outline_width": OUTLINE_WIDTH,
			}
		CATEGORY_PROJECTILE:
			# 子弹最小（6×6），描边也最细：2 像素会把它画成一个空心框（第 28 轮业主报的）
			return {
				"size": Vector2(6, 6),
				"color": Color(1.0, 0.90, 0.30),
				"font_size": 5,
				"show_text": false,
				"outline_width": 1,
			}
		_:
			return {
				"size": Vector2(24, 24),
				"color": Color(0.85, 0.85, 0.95),
				"font_size": 6,
				"show_text": true,
				"outline_width": OUTLINE_WIDTH,
			}


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _draw() -> void:
	# 以节点原点为中心，这样实体只要把自己的 position 放在格子中心即可。
	var rect := Rect2(-box_size * 0.5, box_size)
	# 文字 / 闪烁用的"内框"（矩形分支里它就是填充区；非矩形分支里它是包围盒）
	var inner := rect.grow(-float(outline_width))
	# 1) 形状（第 47 轮：矩形 / 圆 / 五角星 / 竹笋）
	if shape == SHAPE_RECT:
		# ⚠ **这一段必须与第 46 轮逐像素一致**：植物 / 僵尸 / 防具 / 小推车都在用它，
		#   连 draw_rect 的调用顺序都不能动（描边 -> 填充，描边在内侧）。
		draw_rect(rect, outline_color, true)
		if inner.size.x <= 0.0 or inner.size.y <= 0.0:
			return
		draw_rect(inner, fill_color, true)
	else:
		# 非矩形形状自己负责"描边 + 填充"（描边同样画在内侧，总尺寸不变）。
		_draw_shaped(rect)
		if inner.size.x <= 0.0 or inner.size.y <= 0.0:
			return
	# 2) **受击闪烁**：一层白色遮罩盖在填充之上（第 20 轮）。
	#    画在文字**之前**，这样名字仍然可读（遮罩只压在色块上）。
	#    ⚠ 非矩形形状按**包围盒**画（业主第 47 轮允许：flash / glow 只按包围盒即可）。
	_draw_flash_overlay(inner)
	# 2b) **叶绿素携带者的黄绿色闪光**（第 29 轮）。同样在文字之前。
	_draw_plant_food_glow(inner)
	# 2c) **黄油糊脸的面部黄油**（第 49 轮）。画在闪烁 / 闪光之上、文字之下：
	#     它是"贴上去的一块东西"，不该被闪光盖掉，也不该盖住名字。
	_draw_butter_patch()
	# 3) 居中画名字（带描边、必要时换行），名字下面可能还有一行小字
	if show_text and text != "":
		_draw_centered_text(inner)
	# 4) 名字下面那一行（第 17 轮：土豆地雷的"还需要多久准备好"）
	_draw_sub_text(inner)
	# 5) **"就是它入侵了房屋"的红框**（第 32 轮）—— 画在最后，保证不被任何东西盖住
	_draw_house_intruder_mark(rect)


## 画**非矩形**形状（第 47 轮）。描边一律画在内侧（与矩形的口径一致）：
## 先按外轮廓铺一层描边色，再用"按比例缩向中心"的内轮廓铺填充色。
func _draw_shaped(rect: Rect2) -> void:
	match shape:
		SHAPE_CIRCLE:
			_draw_circle_shape(rect)
		SHAPE_STAR:
			_draw_star_shape(rect)
		SHAPE_BAMBOO:
			_draw_bamboo_shape(rect)
		_:
			# 归一后理论上到不了这里；真到了也要"至少看得见"，因此退回矩形
			draw_rect(rect, outline_color, true)
			var inner := rect.grow(-float(outline_width))
			if inner.size.x > 0.0 and inner.size.y > 0.0:
				draw_rect(inner, fill_color, true)


## 内切圆（第 47 轮）：半径 = 短边的一半，于是圆形子弹和方形子弹占同样大的盒子。
func _draw_circle_shape(rect: Rect2) -> void:
	var radius := minf(rect.size.x, rect.size.y) * 0.5
	if radius <= 0.0:
		return
	draw_circle(Vector2.ZERO, radius, outline_color)
	var fill_radius := radius - float(outline_width)
	if fill_radius > 0.0:
		draw_circle(Vector2.ZERO, fill_radius, fill_color)


## 五角星（第 47 轮）：10 个顶点交替落在"外半径 / 内半径"上，第 0 个点朝正上方。
##
## 为什么第 0 个点朝上：五角星"立着"才是可辨认的星形；如果从 +x 开始画，
## 它看起来就是一个歪掉的星。**自转**由节点的 rotation 负责（见 `Projectile`），
## 本函数每次都画在同一个局部角度上。
func _draw_star_shape(rect: Rect2) -> void:
	var radius := minf(rect.size.x, rect.size.y) * 0.5
	if radius <= 0.0:
		return
	var outer := _star_points(radius)
	draw_colored_polygon(outer, outline_color)
	var fill_radius := radius - float(outline_width)
	if fill_radius > 0.0:
		draw_colored_polygon(_star_points(fill_radius), fill_color)


## 五角星的 10 个顶点（`radius` = 外接圆半径）
func _star_points(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	const POINT_COUNT := 10
	for i in POINT_COUNT:
		# -PI/2 = 正上方；奇偶交替取外 / 内半径
		var angle := -PI * 0.5 + TAU * float(i) / float(POINT_COUNT)
		var r := radius if i % 2 == 0 else radius * STAR_INNER_RADIUS_RATIO
		points.append(Vector2(cos(angle), sin(angle)) * r)
	return points


## 竹笋（第 47 轮）：**朝局部 +x** 的尖锐笋形。
##
## 几何（业主的规格）：尖在 `+box.x/2`，底部在 `-box.x/2`、底宽 = `box.y`。
## 朝向由节点 rotation 决定（`Projectile` 把它转成速度方向），因此本函数
## 永远画"朝右"的那一个标准形态 —— 局部坐标与绘制解耦。
func _draw_bamboo_shape(rect: Rect2) -> void:
	var tip := Vector2(rect.end.x, 0.0)
	var base_top := Vector2(rect.position.x, -rect.size.y * 0.5)
	var base_bottom := Vector2(rect.position.x, rect.size.y * 0.5)
	var outer := PackedVector2Array([tip, base_top, base_bottom])
	draw_colored_polygon(outer, outline_color)
	# 填充 = 同样的三角形缩向中心。缩小比例按"短边能容纳多粗的描边"算，
	# 于是 10x8 的竹笋用 1 像素描边时保留绝大部分填充。
	var half_extent := minf(rect.size.x, rect.size.y) * 0.5
	if half_extent <= 0.0:
		return
	var scale := clampf(1.0 - float(outline_width) / half_extent, 0.0, 1.0)
	if scale <= 0.0:
		return
	var inner := PackedVector2Array([
		tip * scale, base_top * scale, base_bottom * scale])
	draw_colored_polygon(inner, fill_color)


## **入侵者的红框**（第 32 轮）。只在 `house_intruder` 为真时画，且**不做任何动画**
## （判负那一刻整个游戏就冻住了，静态的一圈红框反而最清楚）。
func _draw_house_intruder_mark(area: Rect2) -> void:
	if not house_intruder:
		return
	draw_rect(area.grow(HOUSE_INTRUDER_PADDING), HOUSE_INTRUDER_COLOR, false,
		HOUSE_INTRUDER_WIDTH)


## 受击闪烁的白色遮罩（第 20 轮）。
##
## `flash_amount` 由实体每帧写入（0 = 不闪，计时规则见 `ui/hit_flash.gd`）。
## 这里只负责"按这个不透明度盖一层白"，**不认识计时** ——
## 于是将来真实美术接入（G1）时，把这一层换成对 `modulate` / 着色器的设置即可，
## 闪烁的**规则**一行都不用改。
func _draw_flash_overlay(area: Rect2) -> void:
	if flash_amount <= 0.0:
		return
	var tint := FLASH_COLOR
	tint.a = clampf(flash_amount, 0.0, 1.0)
	draw_rect(area, tint, true)


## **叶绿素携带者的黄绿色闪光**（第 29 轮新增）。
##
## `plant_food_glow` 由实体每帧写入（0 = 不亮，计时规则见
## `gameplay/entities/zombie.gd` 的 `_tick_plant_food_glow()`）。
##
## 与受击闪烁同一个思路：**本组件不认识计时**，只按给定的 0~1 盖一层色，
## 于是"闪多快、闪多亮"与"画成什么样"彻底分开（真实美术接入时只改这里）。
##
## 画在**受击闪烁之后、文字之前**：这样"被打了一下"的白色仍然压在最上层可辨认，
## 而名字不会被黄绿色盖住（业主的提示要求是"明显"，但不该牺牲可读性）。
func _draw_plant_food_glow(area: Rect2) -> void:
	if plant_food_glow <= 0.0:
		return
	var tint := PLANT_FOOD_GLOW_COLOR
	tint.a = clampf(plant_food_glow, 0.0, 1.0) * PLANT_FOOD_GLOW_MAX_ALPHA
	draw_rect(area, tint, true)


## **黄油糊脸的面部黄油**（第 49 轮新增）。
##
## 画法（与占位图形同一套"内描边"口径）：
##   1. 先铺一层暗黄油色当描边；
##   2. 再向内缩 1 像素铺 `#f8e8aa` 的黄油本体；
##   3. 位置 = 占位图形**上缘往下 1 像素**，水平方向按 `butter_face_side`
##      向脸那一侧偏一点（植物 = 居中）。
##
## ⚠ 它**不做任何动画**：状态的倒数由 `ui/creature_health_labels.gd` 的文字负责（如果
##   将来要显示），本组件只回答"现在有没有黄油、在哪一边"。
##   真实美术接入后（G1）把这一层换成"脸上的贴图"即可，实体那一侧一行都不用改。
func _draw_butter_patch() -> void:
	if not buttered:
		return
	var width := clampf(box_size.x * BUTTER_WIDTH_RATIO,
		BUTTER_MIN_WIDTH, BUTTER_MAX_WIDTH)
	var height := clampf(box_size.y * BUTTER_HEIGHT_RATIO,
		BUTTER_MIN_HEIGHT, BUTTER_MAX_HEIGHT)
	var center_x := butter_face_side * box_size.x * BUTTER_SIDE_RATIO
	var top := -box_size.y * 0.5 + BUTTER_TOP_MARGIN
	var rect := Rect2(Vector2(center_x - width * 0.5, top), Vector2(width, height))
	draw_rect(rect, BUTTER_OUTLINE_COLOR, true)
	var inner := rect.grow(-1.0)
	if inner.size.x > 0.0 and inner.size.y > 0.0:
		draw_rect(inner, BUTTER_COLOR, true)


## **当前生效的竖直偏移**（绘制时现算，见 `name_offset_y` 的说明）。
##
## 血量显示打开 **且这株生物确实有倒计时** -> 上移（负值）；否则 0（回原位）。
##
## ── 为什么"没有倒计时的植物不让位"（第 24 轮业主的明确要求）────
##   业主原话：*"没有倒计时的植物的名字就在原位就好（因为没有倒计时的植物的名字
##   不会被血量显示的名字遮住）。"*
##
##   几何上也确实如此：血条画在**脚部**（`ui/creature_health_labels.gd` 的
##   `BOTTOM_GAP` 往上），倒计时画在**图形下缘**（`SUB_TEXT_BOTTOM_GAP` 往上），
##   两者会撞；而**名字**画在图形正中，与脚部之间隔着半个体型。
##   实测（体型 28×28 的植物、字号 6 的名字 + 字号 4 的血条）：名字的墨迹到 y≈+2，
##   血条的墨迹从 y≈+7 才开始 —— 中间有 5 像素空档，本来就不重叠。
##   所以对"没有倒计时的植物"上移 9 像素，只会让名字看起来偏离中心。
func name_offset() -> float:
	var owner_creature := get_parent()
	if owner_creature != null and owner_creature.has_method("health_label_entries"):
		if HealthLabels.health_visible(owner_creature) and _has_sub_text():
			return -HealthLabels.NAME_LIFT_WHEN_HEALTH_VISIBLE
		return 0.0
	return name_offset_y


## 画"名字下面那一行"。内容由 `sub_text_provider` 现场取（可能每帧都在变）。
##
## 位置：整块图形的**下缘内侧**、居中；`name_offset()` 会把它与名字**一起**上移，
## 以免被"生物生命值"那行字挡住（第 18 轮，业主的要求）。
##
## 水平方向**按墨迹居中**（第 24 轮）：业主报的"倒计时的括号忽近忽远"就出在这里
## —— `(7.5)` 与 `(1.5)` 这类字符串用"取整后的前进宽度"居中会左右跳 0.5 像素。
## ⚠ 第 41 轮起绘制本身走 `TextDraw`（唯一实现），本函数只负责"画在哪"。
func _draw_sub_text(area: Rect2) -> void:
	if not sub_text_provider.is_valid():
		return
	var content: String = str(sub_text_provider.call())
	if content == "":
		return
	var font := Fonts.regular()
	if font == null:
		return
	# 下缘留 2 像素空隙，避免贴边被裁；`draw_string` 的 y 是**基线**，
	# 所以用"下缘 - 空隙"作为基线即可让它落在最下面一行。
	var baseline := area.end.y - SUB_TEXT_BOTTOM_GAP + name_offset()
	# 水平居中于"本组件自己的中心"（= 局部坐标的 x = 0，占位图形以原点为中心）
	TextDraw.draw_centered_on(self, font, content, 0.0, baseline, sub_font_size,
		text_color, TEXT_OUTLINE, text_outline_color)


## 画**名字**（可能多行）。
##
## ⚠ 第 41 轮把"怎么换行、行距多大、怎么居中"全部交给 `TextDraw.draw_block_centered()`：
##   业主报的"行高比字符实际的视觉高度大很多"根因就是这里原来用
##   `font.get_height(6) + 1 = 10` 像素当行距，而一行汉字的墨迹只有 5 像素
##   （实测见 `core/text_draw.gd` 的文件头与设计文档 16.41 ①）。
func _draw_centered_text(area: Rect2) -> void:
	# 第 15 轮起用全局字体（可随语言变化的家族链，见 core/fonts.gd），
	# 而不是引擎内置 fallback —— 这样世界里的占位文字和 UI 文字是同一套字体。
	var font := Fonts.regular()
	if font == null:
		return
	# 有第二行时把名字整体上移，避免与它重叠（第 17 轮实机截图发现的问题）；
	# `name_offset()` 再叠一层（第 18 轮：给"生命值"让位）。
	# ⚠ 两者的符号约定不同：`name_offset()` 是**负值表示上移**，而
	#   `draw_block_centered()` 的 `lift` 是**正值表示上移**，所以这里是减去它。
	var lift := 0.0
	if _has_sub_text():
		lift = SUB_TEXT_NAME_LIFT
	TextDraw.draw_block_centered(self, font, text, area.get_center(), font_size,
		text_color, area.size.x, TEXT_OUTLINE, text_outline_color,
		lift - name_offset())


## 当前有没有第二行要画（`_draw_centered_text` 用它决定名字要不要上移）
func _has_sub_text() -> bool:
	if not sub_text_provider.is_valid():
		return false
	return str(sub_text_provider.call()) != ""
