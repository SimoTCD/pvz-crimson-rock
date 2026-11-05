extends RefCounted

## **数据与接线的自检入口**（第 21 轮新增）。
##
## ── 它是什么 ────────────────────────────────────────────────
##   给游戏加一个命令行开关，让**游戏自己**跑一遍检查然后退出：
##
##     Godot_v4.7-stable_win64_console.exe --headless --path <工程> -- --verify
##
##   发现任何问题就逐条打印、并以**非零退出码**结束；全通过则打印一行 OK、退出码 0。
##   业主第 21 轮批准："关于「--verify 式的入口」：我同意做。请做它。"
##
## ── 它检查什么 / 不检查什么（有意划清界限）──────────────────
##   ✅ **数据与接线**：资源能不能加载、字段是否自洽、行为开关有没有同名脚本、
##      伤害类型 / 状态 / 攻击形态是否在清单里、翻译键是否齐全、关卡引用的植物是否可用。
##      —— 这些是"改完数据就能立刻验"的东西，也是第 19 轮那个静默 bug 的藏身处。
##   ❌ **玩法逻辑**（打不打得到、伤害算得对不对、时序对不对）。
##      那些要靠无头断言脚本，不放进游戏本体。
##
##   攻击形态的检查**按形态分别做**：平射查 `directions` 那一套，投掷查
##   `target_mode` / 倍率那一套（第 22 轮新增）。两者不能混着查 ——
##   投掷根本没有 `directions`，照搬平射的检查会报出假问题。
##
## ── 为什么可以留在正式版本里 ────────────────────────────────
##   它**只读数据、不生成任何节点、不改任何状态**，而且只在显式传 `--verify` 时运行。
##   因此不违反"G4 移除调试代码"（那条针对的是调试按键与调试叠层）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const DamageTypes = preload("res://core/damage_types.gd")
const EntityCondition = preload("res://core/entity_condition.gd")
const AttackForm = preload("res://core/attack_form.gd")
const BulletData = preload("res://core/data/bullet_data.gd")
const PlantData = preload("res://core/data/plant_data.gd")
const Effects = preload("res://core/effects.gd")
## 方向的唯一表达（第 26 轮）：校验时要把 `directions` 解析出来看有没有重复/写错
const Directions = preload("res://core/directions.gd")
## 植物分层的唯一清单（第 27 轮）：层序号与"边路补偿"是否有意义
const PlantLayers = preload("res://core/plant_layers.gd")
## 体型的清单（第 28 轮起僵尸的 `size` 是字符串记号）
const EntitySize = preload("res://core/entity_size.gd")
## 防具的分类 / 防护方向的清单（第 28 轮起是字符串记号）
const ArmorData = preload("res://core/data/armor_data.gd")
## 难度清单（第 29 轮）：关卡里的 difficulty / 两个系数表都要对得上它
const Difficulty = preload("res://core/difficulty.gd")
## 波次数据（第 29 轮）：固定出怪条目的形状与校验函数在它里面
const WaveData = preload("res://core/data/wave_data.gd")
## **波次推进的时间参数**（第 63 轮）：三级覆盖的合并与缺省值都在它里面
const WavePacingData = preload("res://core/data/wave_pacing_data.gd")
## 出怪队列（第 29 轮）：干跑时要调**真实的**解锁累积函数
const WaveSpawnQueue = preload("res://gameplay/battle/wave_spawn_queue.gd")
## 关卡表（第 33 轮）：主菜单的冒险模式按它排关卡顺序
const CampaignData = preload("res://core/data/campaign_data.gd")
## 取整模式的清单（第 34 轮）：使用次数修正里的"倍率运算怎么取整"
const Rounding = preload("res://core/rounding.gd")
const Cooldowns = preload("res://core/cooldowns.gd")
## 第 41 轮：字体样式系统的检查要用它（样式清单、家族链、缺省语言）
const Fonts = preload("res://core/fonts.gd")
## 第 41 轮：叶绿素那句提示的键写在它里面
const PlantFoodBank = preload("res://core/plant_food_bank.gd")
## 植物类型的清单（第 34 轮）：ordinary / fusional / special
const PlantTypes = preload("res://core/plant_types.gd")
## **地图类型**的清单（第 42 轮）：关卡的行列数与开场文字都由它给缺省值
const MapTypes = preload("res://core/map_types.gd")
## **内容注册表**（第 44 轮）：`data/plants` / `data/zombies` 的在册内容与显示顺序
const ContentRegistry = preload("res://core/content_registry.gd")
## **显示顺序表**（第 44 轮）：改「三线射手排在星星果前面」就改那个文件
const ContentOrder = preload("res://core/data/content_order.gd")
## **融合系统**（第 45 轮）：配方目录 + "这一对 id 能出什么产物"的唯一查找层
const Fusion = preload("res://core/fusion.gd")
## **标签**的清单（第 44 轮）：预定义标签、自定义标签的判定
const Tags = preload("res://core/tags.gd")
## **预制爆炸范围**的注册表（第 47 轮）：`data/explosions/` 的六份范围要逐项核对
const ExplosionRanges = preload("res://core/explosion_ranges.gd")
## **图鉴**（第 53 轮）：条目数据类 / 注册表 / 读取模型
const AlmanacEntry = preload("res://core/data/almanac_entry.gd")
const AlmanacRegistry = preload("res://core/almanac_registry.gd")
const Almanac = preload("res://core/almanac.gd")

## 玩家可见文案要走国际化（11.1）。数据里的名字键都在这一列。
const STRINGS_CSV := "res://translations/strings.csv"

var _problems: Array[String] = []
## **警告**（第 44 轮新增）：打印出来但**不影响退出码**的提醒。
##
## 业主第 44 轮：*「也允许自定义标签（使用未被预定义的标签时只提出警告，不阻碍游戏
## 进行）」* —— 于是本工程第一次有了「不是问题的问题」。它们照样打印（否则写了自定义
## 标签的人永远不知道有这么一份预定义清单），但不让 `--verify` 失败。
var _warnings: Array[String] = []
var _checks_run: int = 0


## 请求过 `--verify` 吗（`main.gd` 用它决定"检查完就退出，不进战斗"）
static func is_requested() -> bool:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	return args.has("--verify")


## 跑全部检查。
##
## 返回**问题条数**（0 = 全通过）。调用方据此决定退出码。
static func run() -> int:
	var verifier := new()
	verifier._run_all()
	return verifier._report()


func _run_all() -> void:
	var translations := _load_translation_keys()
	# ⚠ 第 35 轮：**第一条**就是"全工程每个 .tres / .tscn 都加载得出来吗"。
	#   放在最前面有两个理由：① 它报的是"根因"，先看到根因才看得懂后面那些连锁症状；
	#   ② 下面每一个 `_collect_resources()` 都建立在"文件加载得出来"之上。
	_check_all_resources_load()	# 第二条：**文本层面**的 `.tres` / `.tscn` 门禁（裸引号）——
	# 它要在"加载得出来"之外单独查，因为裸引号**不会**让文件加载失败（只会吞字段）。
	_check_tres_quotes()
	var plants: Array = []
	var zombies: Array = []
	var armors: Array = []
	var bullets: Array = []
	_collect_resources("res://data/plants", "plant", plants)
	_collect_resources("res://data/zombies", "zombie", zombies)
	_collect_resources("res://data/armors", "armor", armors)
	_collect_resources("res://data/bullets", "bullet", bullets)

	# 顺序有意：先"每个文件都加载得出来"，再逐类深入检查
	for bullet in bullets:
		_check_bullet(bullet, translations)
	for plant in plants:
		_check_plant(plant, translations)
	for zombie in zombies:
		_check_zombie(zombie, armors, translations)
	for armor in armors:
		_check_armor(armor, translations)
	_check_bullet_ids(bullets)
	# 第 44 轮新增：内容注册表（在册 / 显示顺序 / 扫描问题）
	_check_content_registry()
	# 第 45 轮新增：融合配方（无序配方 / 三个 id 都在册 / 与运行时入口一致）
	_check_fusion_recipes()
	# 第 53 轮新增：图鉴（场景 / 增益条目 + 四大类模型 + 故事键）
	_check_almanac(translations)
	# 第 47 轮新增：预制爆炸范围（六份业主规格 + 植物 / 子弹引用的范围都存在）
	_check_explosion_ranges(plants, bullets)
	_check_levels(plants)
	_check_campaigns()
	# 第 54 轮新增：关卡 id 命名规范（文件名 / id / name_key 三者一致 + 场景_序号）
	_check_level_id_naming(translations)
	_check_translations(translations)
	_check_code_translation_keys(translations)
	_check_resource_ids()
	# 第 41 轮新增的两条
	_check_font_styles()
	_check_retired_field_names()
	# 第 42 轮续新增的一条
	_check_seed_select_layout()
	# 第 58 轮新增：解锁体系（功能清单与关卡奖励表必须自洽）
	_check_unlocks()


## ── 第 58 轮：**解锁体系**的自检 ──────────────────────────────────
##
## 为什么必须查（业主第 58 轮一次性引入七种功能解锁 + 关卡奖励表）：
##   * **奖励里的 id 解析不出来** = 那一格解锁**永远不会发生**，而且**运行时没有任何报错**
##     （`Progression._apply_reward()` 认不出就跳过）—— 这与第 35 轮"业主少写一个逗号"
##     是同一类事故，只是更隐蔽：它不会让关卡加载失败，只会让一个解锁**静默失效**。
##   * **`centered_lawn_rows` 是偶数** = 上下不对称的裸泥土地（业主要的是"中间 N 行"）。
##   * **写了功能记号但图鉴里没有对应增益** = 铲子能用了，图鉴里那条还是灰的。
##   * **同一关的 `first_clear` 与 `repeat` 同时给了 `currency`** = 重复刷币的形状。
func _check_unlocks() -> void:
	_checks_run += 1
	var Unlocks = load("res://core/unlocks.gd")
	var ContentRegistry = load("res://core/content_registry.gd")
	var AlmanacRegistry = load("res://core/almanac_registry.gd")

	# ① 每个功能记号在 `FEATURE_PERK_IDS` 里有对应增益的，那条增益**必须在册**
	for feature_value in Unlocks.ALL:
		var perk_id: String = String(Unlocks.perk_id_of(feature_value))
		if perk_id == "":
			continue
		if AlmanacRegistry.by_id(perk_id) == null:
			_problem("功能 %s 声明的图鉴增益「%s」不在 data/almanac/ 里（解锁它时图鉴不会跟着亮）"
				% [String(feature_value), perk_id])
	# ② 每个功能记号都有玩家可见的名字（`NAME_KEYS` + 翻译键）
	var translations := _load_translation_keys()
	for feature_value in Unlocks.ALL:
		var key := String(Unlocks.name_key(feature_value))
		if key == "":
			_problem("功能 %s 没有 name_key（界面无法显示它的名字）" % String(feature_value))
			continue
		if not translations.has(key):
			_problem("功能 %s 的名字键 %s 不在 translations/strings.csv 里"
				% [String(feature_value), key])

	# ③ 每一关的奖励：id 必须解析得出来；`centered_lawn_rows` 必须是奇数
	#
	# ⚠ 遍历方式与 `_check_campaigns()` **刻意不同**：那里逐个 `load()` 文件，
	#   这里直接扫 `res://data/levels/` —— 因为**奖励是关卡的字段**，
	#   关卡**不在任何关卡表里**（`test_1` 就是这种）时也该被检查到。
	var dir := DirAccess.open("res://data/levels")
	if dir == null:
		_problem("目录不存在：res://data/levels")
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var level = load("res://data/levels/" + file_name)
		if level == null:
			continue      # 加载失败已由 `_check_all_resources_load()` 报过
		var level_id := String(level.id)
		var centered := int(level.centered_lawn_rows)
		# 奇数才对应"从正中间往上下各展开"
		if centered > 0 and centered % 2 == 0:
			_problem("关卡 %s 的 centered_lawn_rows = %d 必须是**奇数**"
				% [level_id, centered])
		if centered > level.resolved_lawn_rows():
			_problem("关卡 %s 的 centered_lawn_rows = %d 超过本关总行数 %d"
				% [level_id, centered, level.resolved_lawn_rows()])
		_check_reward_ids(level.resolved_first_clear_rewards(), level_id, "first_clear",
			Unlocks, ContentRegistry, AlmanacRegistry)
		_check_reward_ids(level.resolved_repeat_clear_rewards(), level_id, "repeat_clear",
			Unlocks, ContentRegistry, AlmanacRegistry)


## 逐条核对一个关卡的奖励表（`_check_unlocks()` 的逐条落点）
func _check_reward_ids(rewards: Array, level_id: String, which: String,
		Unlocks, ContentRegistry, AlmanacRegistry) -> void:
	for reward in rewards:
		if reward == null:
			_problem("关卡 %s 的 %s 奖励里有 null" % [level_id, which])
			continue
		if not reward.is_applicable():
			_problem("关卡 %s 的 %s 奖励「%s」不适用（`target_id` 为空，或 kind=feature "
				% [level_id, which, String(reward.target_id)]
				+ "但那个记号不是合法功能）")
			continue
		var id_text := String(reward.target_id).strip_edges()
		match reward.kind_of():
			"plant":
				if ContentRegistry.resolve_plant(StringName(id_text)) == null:
					_problem("关卡 %s 的 %s 奖励要解锁植物「%s」，但它不在 data/plants/ 里"
						% [level_id, which, id_text])
			"feature":
				if not Unlocks.is_valid(id_text):
					_problem("关卡 %s 的 %s 奖励要解锁功能「%s」，但它不在 core/unlocks.gd::ALL 里"
						% [level_id, which, id_text])
			"perk":
				# 功能记号被当成增益是允许的（`_apply_reward()` 会纠正），
				# 因此只有"既不是功能、也不在册"才报。
				if Unlocks.is_valid(id_text):
					continue
				if AlmanacRegistry.by_id(id_text) == null:
					_problem("关卡 %s 的 %s 奖励要解锁增益「%s」，但它既不是功能记号、"
						% [level_id, which, id_text]
						+ "也不在 data/almanac/ 里")


## **选卡界面的三段比例自检**（第 42 轮续新增）。
##
## ── 为什么必须查 ────────────────────────────────────────────
##   业主给的是 *"比例暂定为 15:65:30"* —— 那是**相对关系**的写法，而这个比例
##   是相对**整屏宽**的（右段剩下的是 20%）。第 42 轮续我照字面把三个常量写成
##   0.15 / 0.65 / **0.30**（合计 **1.10**），于是"三段加起来比屏幕还宽 48 像素、
##   右段整块跑到屏幕外"，而**运行时不会有任何报错** —— 只是右段画到了屏幕之外。
##
##   这是一条"改一个常量就可能踩到、而且没有任何症状"的检查，因此放进 `--verify`：
##   三个比例必须加起来正好等于 1.0。
func _check_seed_select_layout() -> void:
	_checks_run += 1
	var path := "res://ui/seed_select_panel.gd"
	if not ResourceLoader.exists(path):
		_problem("找不到 %s（选卡界面的比例自检没法跑）" % path)
		return
	var script = load(path)
	if script == null:
		_problem("加载不了 %s" % path)
		return
	var total: float = float(script.RATIO_LEFT) + float(script.RATIO_MIDDLE) \
		+ float(script.RATIO_RIGHT)
	if absf(total - 1.0) > 0.0001:
		_problem("%s：三段比例之和 = %.4f（应为 1.0）—— " % [path, total]
			+ "左 %s / 中 %s / 右 %s。⚠ 业主写的是 \"15:65:30\"（相对关系），"
			% [str(script.RATIO_LEFT), str(script.RATIO_MIDDLE), str(script.RATIO_RIGHT)]
			+ "右段 = 100% − 左 − 中，改成 0.30 会让三段比屏幕还宽、右段跑到屏幕外")
	# 中间那一段的三块加起来也必须是 1.0（留白 / 预览 / 网格）
	var middle_total: float = float(script.MIDDLE_TOP_BLANK_RATIO) \
		+ float(script.MIDDLE_PREVIEW_RATIO)
	if middle_total >= 1.0:
		_problem("%s：中间那一段的留白 %.2f + 预览 %.2f >= 1.0（网格没有地方放了）"
			% [path, script.MIDDLE_TOP_BLANK_RATIO, script.MIDDLE_PREVIEW_RATIO])
	# **三段错峰滑入的比例**（第 43 轮续）：左段 0 起步、中段 `SLIDE_STEP`、
	# 右段 `2 * SLIDE_STEP`，每段用 `SLIDE_SPAN` 滑完 —— 于是三者必须满足
	# `2 * SLIDE_STEP + SLIDE_SPAN = 1.0`，否则右段要么滑不完、要么滑完之后还空等。
	var slide_total: float = float(script.SLIDE_STEP) * 2.0 + float(script.SLIDE_SPAN)
	if absf(slide_total - 1.0) > 0.0001:
		_problem("%s：错峰滑入的常量之和 = %.4f（应为 1.0）—— "
			% [path, slide_total]
			+ "2 × SLIDE_STEP(%s) + SLIDE_SPAN(%s)；业主的规格是"
			% [str(script.SLIDE_STEP), str(script.SLIDE_SPAN)]
			+ "「左、中、右三段先后错峰从屏幕下方滑入」")


## **`.tres` / `.tscn` 里 `ExtResource` / `SubResource` 的 id 自检**（第 29 轮新增）。
##
## ── 为什么只查"重复" ────────────────────────────────────────
##   "引用了不存在的 id" 引擎自己会报（`Can't load cached ext-resource id: xxx`），
##   而且症状很显眼：**整个资源文件加载失败**。第 29 轮就是这么发现"植物卡全消失"的
##   （见 16.30 ①）——那次是**引用**漏改，不是重复。
##
##   "重复"则是另一类问题：同一个 id 声明两次时，引擎取哪一个是不确定的
##   （取决于实现），而人眼在同一份文件里看到两行 `id="101_card"` 很难发现。
##   因此这里把重复拦在前面。
##
## ⚠ 编号约定（关卡 1+ / 植物 101+ / 僵尸 201+）**不在本检查范围内**：
##   "这个文件该不该出现植物"取决于文件用途，不是格式问题（见 2.1.1）。
func _check_resource_ids() -> void:
	_checks_run += 1
	var dirs := ["res://data", "res://core", "res://gameplay", "res://scenes", "res://ui", "res://theme"]
	var checked := 0
	for root_dir in dirs:
		checked += _check_resource_ids_in(root_dir)
	if checked == 0:
		_problem("没有找到任何 .tres / .tscn 可以检查 id（目录列表过时了？）")


func _check_resource_ids_in(dir_path: String) -> int:
	var total := 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	for file_name in dir.get_files():
		var path := dir_path + "/" + file_name
		if file_name.ends_with(".tres") or file_name.ends_with(".tscn"):
			total += 1
			_check_resource_ids_in_file(path)
		elif dir.dir_exists(file_name) or _is_dir(path):
			total += _check_resource_ids_in(path)
	return total


func _is_dir(path: String) -> bool:
	var dir := DirAccess.open(path)
	return dir != null


func _check_resource_ids_in_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_problem("打不开：%s" % path)
		return
	var seen := {}
	var line_number := 0
	while not file.eof_reached():
		var line := file.get_line()
		line_number += 1
		var match := RegEx.create_from_string('^\\[(ext|sub)_resource\\b.*\\bid="([^"]+)"').search(line)
		if match == null:
			continue
		var id_text := match.get_string(2)
		if seen.has(id_text):
			_problem("%s 第 %d 行：id「%s」重复声明（第 %d 行已经用过）"
				% [path, line_number, id_text, int(seen[id_text])])
		else:
			seen[id_text] = line_number
	file.close()


# ---------------------------------------------------------------------------
# 收集
# ---------------------------------------------------------------------------

## 某个目录下所有 `.tres` 的加载结果。加载失败**本身就是一条问题**
## （第 19 轮那种"字段被静默吞掉"就藏在这一步后面）。
func _collect_resources(dir_path: String, kind: String, out: Array) -> void:
	_checks_run += 1
	var dir := DirAccess.open(dir_path)
	if dir == null:
		_problem("目录不存在：%s" % dir_path)
		return
	var files := dir.get_files()
	if files.is_empty():
		_problem("%s 目录里没有任何文件（%s）" % [dir_path, kind])
	var count := 0
	for file_name in files:
		if not file_name.ends_with(".tres"):
			continue
		count += 1
		var path := dir_path + "/" + file_name
		# ⚠ 第 35 轮：这里**不再**报告"加载不出来"——
		#   `_check_all_resources_load()` 已经用"根因 / 波及"的方式报过了，
		#   两处都报会让同一个事故看起来像两批问题。这里只负责**跳过**。
		if not ResourceLoader.exists(path):
			continue
		var res := load(path)
		if res == null:
			continue
		out.append(res)
	if count == 0:
		_problem("%s 目录里没有 .tres（%s）" % [dir_path, kind])


## 读 `strings.csv` 的键集合。
##
## ⚠ 为什么直接读 CSV 而不是查 `TranslationServer`：CSV 是**源**，编译出的
##   `.translation` 是产物。检查"键有没有写"应当查源；而且 CSV 检查还能发现
##   "同一键写了两遍"这种产物里看不出来的问题。
func _load_translation_keys() -> Dictionary:
	_checks_run += 1
	var keys := {}
	if not FileAccess.file_exists(STRINGS_CSV):
		_problem("找不到翻译源文件 %s" % STRINGS_CSV)
		return keys
	var file := FileAccess.open(STRINGS_CSV, FileAccess.READ)
	if file == null:
		_problem("翻译源文件打不开：%s" % STRINGS_CSV)
		return keys
	var line_number := 0
	while not file.eof_reached():
		var line := file.get_line()
		line_number += 1
		var trimmed := line.strip_edges()
		if trimmed == "" or line_number == 1:
			continue   # 第 1 行是表头（keys,zh_CN）
		var key := trimmed.split(",")[0].strip_edges()
		if key == "":
			_problem("%s 第 %d 行没有键名" % [STRINGS_CSV, line_number])
			continue
		if keys.has(key):
			_problem("翻译键重复：%s（%s 第 %d 行）" % [key, STRINGS_CSV, line_number])
		keys[key] = true
	file.close()
	if keys.is_empty():
		_problem("%s 里一个键都没有" % STRINGS_CSV)
	return keys


# ---------------------------------------------------------------------------
# 各类资源
# ---------------------------------------------------------------------------

func _check_plant(plant: Resource, translations: Dictionary) -> void:
	var where := "植物 %s" % _id_of(plant)
	_check_tags(plant, where, true)
	# ⚠ 第 34 轮：判据从 `cost > 0` 改成了 `is_valid_for_planting()`。
	#   原因是樱桃炸弹**不花阳光、只花叶绿素**（sun_cost = 0 是合法的），
	#   而"两种资源一个都不花"仍然是数据错误。
	if not plant.is_valid_for_planting():
		_problem("%s：阳光消耗 = %d、叶绿素消耗 = %d（两种都是 0 会被种植规则判为"
			% [where, plant.sun_cost, plant.plant_food_cost] + "「植物数据无效」，无法种植）")
	if plant.name_key == "":
		_problem("%s：没有 name_key" % where)
	elif not translations.has(plant.name_key):
		_problem("%s：name_key「%s」不在 %s 里" % [where, plant.name_key, STRINGS_CSV])
	if plant.health <= 0:
		_problem("%s：health = %d" % [where, plant.health])
	if plant.box_size().x <= 0.0 or plant.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(plant.box_size())])
	# 冷却（第 35 轮）：字段可以写数字，也可以写 core/cooldowns.gd 里的常量名
	# （`&"fast"`）。写错了会**静默回落到 none（= 不受冷却限制）**，
	# 而那正好是"这张卡可以无限种"——最危险的一种静默失败，因此必须查。
	if not Cooldowns.is_valid(plant.cooldown_cs):
		_problem("%s：cooldown_cs = %s 既不是非负的厘秒数，也不在常量清单里"
			% [where, str(plant.cooldown_cs)] + "（none / fast / medium / slow / very_slow）")
	if plant.cooldown_initial_progress < 0.0 or plant.cooldown_initial_progress > 1.0:
		_problem("%s：cooldown_initial_progress = %.2f（应在 0~1）"
			% [where, plant.cooldown_initial_progress])
	# 植物类型（第 34 轮）：写错会静默按"普通植物"处理，而那会改变"能不能被携带"
	if not PlantTypes.is_valid(plant.plant_type):
		_problem("%s：plant_type = %s 不在清单里（ordinary / fusional / special）"
			% [where, str(plant.plant_type)])
	# 可自由种植的三态（第 34 轮）：只认 auto / no / yes
	_check_free_planting(plant, where)
	# 每关使用次数（第 34 轮）：-1 合法（不受限制），但"负数不是 -1"是可疑数据
	if plant.use_limit_per_level < -1:
		_problem("%s：use_limit_per_level = %d（只有 -1 表示「不受限制」，"
			% [where, plant.use_limit_per_level] + "其余负数没有意义）")
	# 叶绿素效果（第 34 轮）：时长为正就必须有行为，行为有名字就必须有同名脚本
	_check_plant_food(plant, where)
	# 植物分层（第 27 轮）：序号必须在清单里（0 外壳 / 1 悬浮 / 2 主要 / 3 底座）。
	# 这一条防的是"`.tres` 里手写了一个不存在的层名"——那会让它既不算任何一层、
	# 又悄悄落进"读不到就按 MAIN 处理"的兜底路径。
	if not PlantLayers.is_valid(plant.plant_layer):
		_problem("%s：plant_layer = %s 不在清单里（shell / suspended / main / base）"
			% [where, str(plant.plant_layer)])
	# 「拦空」（第 43 轮新增的植物字段）：缺省 false，业主指定只有高坚果为 true。
	# 它的作用只有一个 —— 拦下滑板小鬼的跳跃（`Zombie._try_start_skate_jump()`），
	# 因此写反了的两种症状分别是"跳过去了"与"永远跳不过去"，都不报错。
	# ⚠ 将来若再有一株植物要拦空，记得同步下面这一行（与 free_planting 的三态同理）。
	if not _has_property(plant, "air_block"):
		_problem("%s：缺 air_block 字段（第 43 轮「拦空」）" % where)
	elif bool(plant.air_block) != (plant.id == &"tallnut"):
		_problem("%s：air_block = %s（业主第 43 轮：全项目只有高坚果为 true）"
			% [where, str(plant.air_block)])
	# 四份防御字典的键值体检（第 43 轮）
	_check_damage_dicts(plant, where)
	_check_description(plant, where, translations)

	# 攻击形态 / 攻击间隔 / 子弹
	if not AttackForm.is_valid(plant.attack_form):
		_problem("%s：attack_form = %s 不在清单里（none/straight/lob/area/melee）"
			% [where, str(plant.attack_form)])
	_check_attack_form_consistency(plant, where)
	# ⚠ 只有"按间隔出手"的形态才需要攻击间隔。
	#   `area`（范围穿透）是**由爆炸结算的**（土豆地雷 / 冰冻生菜），它没有"每 N 厘秒
	#   发一次"这回事 —— 第 21 轮自检第一版把这两株报成错误，是**检查写错了**，
	#   不是数据错了。以后加新的"非间隔型"形态时记得同步这里。
	if _form_needs_interval(plant.attack_form) and plant.attack_interval_cs <= 0:
		_problem("%s：配了攻击形态 %s 但 attack_interval_cs = 0"
			% [where, AttackForm.describe(plant.attack_form)])
	# 第一次攻击的延迟必须是"0 个周期或更多"（0 = 一进范围就出手，是合法的；
	# 负数没有意义，而且会让冷却变负 -> 表现成"每帧一轮"，子弹无限）
	if plant.first_attack_delay_cycles < 0.0:
		_problem("%s：first_attack_delay_cycles = %.2f（不能为负；0.5 = 缺省，0 = 立刻出手）"
			% [where, plant.first_attack_delay_cycles])
	if plant.has_attack() and plant.bullet() == null:
		_problem("%s：会发射但拿不到任何子弹（连缺省豌豆都不可用）" % where)
	if plant.attack_form == AttackForm.STRAIGHT:
		_check_straight_config(plant, where)
	if plant.attack_form == AttackForm.LOB:
		_check_lob_config(plant, where)
	# 第 49 轮：玉米投手的"每次发射有概率换一颗子弹"
	_check_alternate_bullet(plant, where)
	# 第 49 轮：黄油毛茛的"被啃反击"
	_check_bite_counter(plant, where)

	# 行为开关 -> 同名脚本必须存在
	for token in plant.behaviors:
		var script_path := "res://gameplay/plant_behaviors/%s.gd" % String(token)
		if not ResourceLoader.exists(script_path):
			_problem("%s：行为开关「%s」没有同名脚本 %s" % [where, token, script_path])
	if plant.has_behavior(PlantData.BEHAVIOR_PROJECTILE_ATTACK):
		if plant.attack_form == AttackForm.NONE:
			_problem("%s：声明了 projectile_attack 但 attack_form = none（不会发射任何东西）"
				% where)

	# 亡语 / 种下效应的爆炸参数
	for effect in plant.on_death_effects:
		_check_explosion(effect, "%s 的亡语" % where)
	for effect in plant.on_plant_effects:
		_check_explosion(effect, "%s 的种下效应" % where)
	# 第 50 轮：叶绿素效果里的效应（目前只有寒冰射手的冰冻爆炸）
	for effect in plant.plant_food_effects:
		_check_explosion(effect, "%s 的叶绿素效应" % where)

	# 矛盾组合：没配武装却要求"准备好才亡语"
	if plant.deathrattle_requires_ready and not plant.has_arming():
		_problem("%s：deathrattle_requires_ready = true 但没有 activation_delay_cs"
			% where + "（它永远准备不好，亡语永远不会触发）")


## **"每次发射有概率换一颗子弹"的配置自检**（第 49 轮，玉米投手）。
##
## 写错的两种症状都是静默的：
##   * `alternate_bullet` 写了、`alternate_chance` 忘了写（或为 0）-> 永远投玉米粒；
##   * `alternate_chance` 写了、`alternate_bullet` 忘了写 -> 同样永远投玉米粒；
##   * 概率写成 25（想写 25%）-> 运行时被夹到 1.0 = **每发都是黄油**。
## 因此这里把"两者必须成对、概率在 0~1、弹资源有伤害"钉死。
func _check_alternate_bullet(plant: Resource, where: String) -> void:
	var config: Dictionary = plant.projectile_attack
	var has_key_bullet := config.has("alternate_bullet") and config["alternate_bullet"] != null
	var has_key_chance := config.has("alternate_chance")
	if has_key_bullet != has_key_chance:
		_problem("%s：alternate_bullet 与 alternate_chance 必须成对写"
			% where + "（只写一个等于没有这项功能，而且是静默的）")
	if not has_key_bullet:
		return
	var alternate = config["alternate_bullet"]
	if not (alternate is Resource) or not _has_property(alternate, "damages"):
		_problem("%s：alternate_bullet 必须是一份 BulletData（%s）"
			% [where, str(alternate)])
		return
	if int(alternate.call("total_damage")) <= 0:
		_problem("%s：alternate_bullet「%s」没有任何伤害"
			% [where, str(alternate.get("id"))])
	var chance := float(config["alternate_chance"])
	if chance < 0.0 or chance > 1.0:
		_problem("%s：alternate_chance = %.3f（应在 0~1；写 25 代表 2500%%，"
			% [where, chance] + "会被运行时夹成 1.0 = 每发都是替代子弹）")


## **"被啃反击"的配置自检**（第 49 轮，黄油毛茛）。
##
## 三条：
##   1. 有子弹就应当同时声明 `counter_on_bite` 行为（否则那份子弹永远不会被打出）；
##   2. 有冷却就必须有子弹（否则"写了 150 厘秒"什么都不做）；
##   3. 反击子弹必须是一份有伤害的 BulletData。
func _check_bite_counter(plant: Resource, where: String) -> void:
	var bullet = plant.bite_counter_bullet
	var has_bullet: bool = bullet != null
	if has_bullet and not plant.has_behavior(PlantData.BEHAVIOR_COUNTER_ON_BITE):
		_problem("%s：配了 bite_counter_bullet 但没有 behaviors 里的 counter_on_bite"
			% where + "（反击永远不会发生）")
	if not has_bullet:
		if int(plant.bite_counter_cooldown_cs) > 0:
			_problem("%s：写了 bite_counter_cooldown_cs = %d 但没有 bite_counter_bullet"
				% [where, int(plant.bite_counter_cooldown_cs)] + "（反击永远不会发生）")
		return
	if not (bullet is Resource) or not _has_property(bullet, "damages"):
		_problem("%s：bite_counter_bullet 必须是一份 BulletData（%s）"
			% [where, str(bullet)])
		return
	if int(bullet.call("total_damage")) <= 0:
		_problem("%s：bite_counter_bullet「%s」没有任何伤害"
			% [where, str(bullet.get("id"))])
	if int(plant.bite_counter_cooldown_cs) < 0:
		_problem("%s：bite_counter_cooldown_cs = %d（不能为负）"
			% [where, int(plant.bite_counter_cooldown_cs)])


## 可自由种植的三态（第 34 轮）
func _check_free_planting(plant: Resource, where: String) -> void:
	var value: int = int(plant.free_planting)
	if value != PlantTypes.FREE_PLANTING_AUTO and value != PlantTypes.FREE_PLANTING_NO \
			and value != PlantTypes.FREE_PLANTING_YES:
		_problem("%s：free_planting = %d 不在三态里（auto = -1 / no = 0 / yes = 1）"
			% [where, value])


## **叶绿素效果的自检**（第 34 轮新增；第 50 轮扩成"每种效果各自要的参数"）。
##
## 三条基础（每条都对应业主第 34 轮的一句话）：
##   1. 时长与行为**要么都有、要么都没有** —— 只写一半的数据在运行期表现为
##      "叶绿素喂不下去"，而玩家只会觉得"这个功能坏了"；
##   2. 行为名必须有同名脚本；
##   3. 齐射类效果的颗数与偏移必须非负。
##
## 第 50 轮新增的检查针对的是**同一类静默失败**：选了某种效果、却没给它的参数
## （或者给了越界的时刻），运行时的表现是"叶绿素被扣了，但什么都没发生 / 少做了一件事"：
##   * `plant_food_sun`         -> 时刻表非空、每个时刻落在 (0, 时长) 内、产量 > 0；
##   * `plant_food_armor`       -> 必须引用一份有生命值的 ArmorData；
##   * `plant_food_mine_toss`   -> 关键时刻 / 生成延迟为正、`impact_haste` > 0；
##   * `plant_food_freeze_volley` -> 有时效、关键时刻与齐射起点都落在时长内、颗数 > 0；
##   * `plant_food_delayed_shot` / `plant_food_screen_lob` -> 关键时刻为正、
##     且必须引用一颗 `plant_food_bullet`（没写就是"到点什么也不打"）；
##   * `plant_food_volley_finisher` -> 齐射段时长为正且不越界、颗数 > 0、
##     末尾那一发要有子弹；
##   * `plant_food_butter_burst`  -> 有时效（爆炸范围）+ 关键时刻 + 一颗糊脸的子弹；
##   * `plant_food_screen_burst`   -> 有时效（爆炸范围）；
##   * 通用 -> `plant_food_action_cs` / `plant_food_volley_start_cs` 不得越界，
##     `plant_food_volley_duration_cs` 不得越界。
func _check_plant_food(plant: Resource, where: String) -> void:
	var has_duration: bool = plant.plant_food_duration_cs > 0
	var has_behavior: bool = plant.plant_food_behavior != &""
	if has_duration != has_behavior:
		_problem("%s：叶绿素效果只写了一半（plant_food_duration_cs = %d，"
			% [where, plant.plant_food_duration_cs]
			+ "plant_food_behavior = %s）—— 两者必须同时有或同时没有"
			% str(plant.plant_food_behavior))
	if not has_behavior:
		# 没有叶绿素效果的植物不该带"效果专用参数"（写了也不会有人读，是数据写歪的信号）
		if plant.plant_food_armor != null or not plant.plant_food_effects.is_empty() \
				or not plant.plant_food_sun_times_cs.is_empty() \
				or plant.plant_food_bullet != null \
				or plant.plant_food_volley_duration_cs > 0:
			_warn("%s：没写叶绿素效果，却写了效果专用参数（护甲 / 效应 / 产阳光时刻 / "
				% where + "叶绿素专用子弹 / 齐射段时长）")
		return
	if not PlantData.PLANT_FOOD_BEHAVIOR_TOKENS.has(plant.plant_food_behavior):
		_problem("%s：叶绿素效果行为「%s」不在已登记清单里（%s）—— 新加效果时请同步"
			% [where, plant.plant_food_behavior, str(PlantData.PLANT_FOOD_BEHAVIOR_TOKENS)]
			+ " PlantData.PLANT_FOOD_BEHAVIOR_TOKENS")
	var path: String = plant.plant_food_behavior_path()
	if not ResourceLoader.exists(path):
		_problem("%s：叶绿素效果行为「%s」没有同名脚本 %s"
			% [where, plant.plant_food_behavior, path])
	if plant.plant_food_shot_count < 0:
		_problem("%s：plant_food_shot_count = %d（不能为负）"
			% [where, plant.plant_food_shot_count])
	if plant.plant_food_spread_px < 0.0:
		_problem("%s：plant_food_spread_px = %.1f（不能为负）"
			% [where, plant.plant_food_spread_px])
	# ── 通用区间 ────────────────────────────────────────────────
	var duration: int = plant.plant_food_duration_cs
	if plant.plant_food_action_cs < 0:
		_problem("%s：plant_food_action_cs = %d（不能为负）"
			% [where, plant.plant_food_action_cs])
	elif plant.plant_food_action_cs >= duration:
		_problem("%s：plant_food_action_cs = %d 不小于叶绿素时长 %d（那一刻不会到来）"
			% [where, plant.plant_food_action_cs, duration])
	if plant.plant_food_volley_start_cs < 0:
		_problem("%s：plant_food_volley_start_cs = %d（不能为负）"
			% [where, plant.plant_food_volley_start_cs])
	elif plant.plant_food_volley_start_cs >= duration:
		_problem("%s：plant_food_volley_start_cs = %d 不小于叶绿素时长 %d"
			% [where, plant.plant_food_volley_start_cs, duration]
			+ "（齐射永远不会开始）")
	# 第 56 轮：齐射段自身的时长（0 = 一直到叶绿素时间结束）
	if plant.plant_food_volley_duration_cs < 0:
		_problem("%s：plant_food_volley_duration_cs = %d（不能为负）"
			% [where, plant.plant_food_volley_duration_cs])
	elif plant.plant_food_volley_duration_cs >= duration:
		_problem("%s：plant_food_volley_duration_cs = %d 不小于叶绿素时长 %d"
			% [where, plant.plant_food_volley_duration_cs, duration]
			+ "（齐射段永远走不完）")
	if plant.plant_food_shot_speed_px_per_cs < 0.0:
		_problem("%s：plant_food_shot_speed_px_per_cs = %.2f（不能为负）"
			% [where, plant.plant_food_shot_speed_px_per_cs])
	# ── 逐种效果 ────────────────────────────────────────────────
	match plant.plant_food_behavior:
		PlantData.PLANT_FOOD_BEHAVIOR_SUN:
			_check_plant_food_sun(plant, where, duration)
		PlantData.PLANT_FOOD_BEHAVIOR_ARMOR:
			_check_plant_food_armor(plant, where)
		PlantData.PLANT_FOOD_BEHAVIOR_MINE_TOSS:
			_check_plant_food_mine_toss(plant, where)
		PlantData.PLANT_FOOD_BEHAVIOR_FREEZE_VOLLEY:
			_check_plant_food_freeze_volley(plant, where, duration)
		PlantData.PLANT_FOOD_BEHAVIOR_VOLLEY:
			if plant.plant_food_shots(0) <= 0:
				_problem("%s：齐射类叶绿素效果没有颗数（plant_food_shot_count = %d）"
					% [where, plant.plant_food_shot_count])
		# ── 第 56 轮新增的五种 ───────────────────────────────────
		PlantData.PLANT_FOOD_BEHAVIOR_DELAYED_SHOT:
			_check_plant_food_delayed_shot(plant, where)
		PlantData.PLANT_FOOD_BEHAVIOR_VOLLEY_FINISHER:
			_check_plant_food_volley_finisher(plant, where, duration)
		PlantData.PLANT_FOOD_BEHAVIOR_BUTTER_BURST:
			_check_plant_food_butter_burst(plant, where)
		PlantData.PLANT_FOOD_BEHAVIOR_SCREEN_BURST:
			_check_plant_food_screen_burst(plant, where)
		PlantData.PLANT_FOOD_BEHAVIOR_SCREEN_LOB:
			_check_plant_food_screen_lob(plant, where)


## ── 第 56 轮：五种新叶绿素效果各自的参数检查 ──────────────────────
##
## 它们防的都是**同一类静默失败**：效果装了、时刻到了，但"该打的那颗子弹没写"，
## 于是玩家看到的是"喂了叶绿素，什么也没发生"——而数据自检本该拦住它。

## 「定时打一发」：时刻必须为正，且必须有一颗**专用的**子弹
## （缺省会退回植物自己那份 —— 对竹筒炮手来说那是普攻的竹笋火箭弹，
##   与业主要的"高爆竹筒火箭弹"不是同一颗，属于数据写歪）。
func _check_plant_food_delayed_shot(plant: Resource, where: String) -> void:
	if plant.plant_food_action_cs <= 0:
		_problem("%s：选了叶绿素效果「定时打一发」，但 plant_food_action_cs = 0"
			% where + "（会在进入叶绿素时间的同一刻就打完）")
	_check_plant_food_bullet(plant, where, "定时打一发")


## 「齐射 + 末尾一发」：两段各自的参数都要齐
func _check_plant_food_volley_finisher(plant: Resource, where: String,
		duration: int) -> void:
	if plant.plant_food_volley_duration_cs <= 0:
		_problem("%s：选了叶绿素效果「齐射 + 末尾一发」，但 "
			% where + "plant_food_volley_duration_cs = 0"
			+ "（缺省是「齐射铺满整个叶绿素时间」；若那正是你要的，请确认业主的"
			+ "齐射时长确实等于叶绿素时长 %d）" % duration)
	if plant.plant_food_shots(0) <= 0:
		_problem("%s：选了叶绿素效果「齐射 + 末尾一发」，但 plant_food_shot_count = %d"
			% [where, plant.plant_food_shot_count] + "（齐射段一颗都不打）")
	_check_plant_food_bullet(plant, where, "齐射 + 末尾一发")


## 「回满血 + 偏心爆炸糊黄油」：爆炸范围与糊脸子弹都要有
func _check_plant_food_butter_burst(plant: Resource, where: String) -> void:
	if plant.plant_food_effects.is_empty():
		_problem("%s：选了叶绿素效果「偏心爆炸糊黄油」，但 plant_food_effects 是空的"
			% where + "（爆炸范围由它决定；没有它就不知道该糊谁）")
	if plant.plant_food_action_cs <= 0:
		_problem("%s：选了叶绿素效果「偏心爆炸糊黄油」，但 plant_food_action_cs = 0"
			% where + "（爆炸会在进入叶绿素时间的同一刻发生）")
	_check_plant_food_bullet(plant, where, "偏心爆炸糊黄油")


## 「叶绿素时间结束时炸全屏」：只需要一条爆炸范围
func _check_plant_food_screen_burst(plant: Resource, where: String) -> void:
	if plant.plant_food_effects.is_empty():
		_problem("%s：选了叶绿素效果「结束时全屏爆炸」，但 plant_food_effects 是空的"
			% where + "（爆炸范围与伤害都由它决定）")
	# 触发时刻是"叶绿素时间结束"，因此**不该**再写 plant_food_action_cs：
	# 写了不会出错，但会让人误以为那一刻才是触发点。
	if plant.plant_food_action_cs > 0:
		_warn("%s：选了叶绿素效果「结束时全屏爆炸」，却写了 plant_food_action_cs = %d"
			% [where, plant.plant_food_action_cs]
			+ "（该效果在**叶绿素时间结束的那一刻**触发，这个字段不会被它读）")


## 「向全场每个敌人各投一颗」：时刻 + 专用子弹
func _check_plant_food_screen_lob(plant: Resource, where: String) -> void:
	if plant.plant_food_action_cs <= 0:
		_problem("%s：选了叶绿素效果「向全场投掷」，但 plant_food_action_cs = 0"
			% where + "（会在进入叶绿素时间的同一刻就投完）")
	_check_plant_food_bullet(plant, where, "向全场投掷")


## **这颗叶绿素专用子弹必须真的写了**（第 56 轮的公共判据）
func _check_plant_food_bullet(plant: Resource, where: String, label: String) -> void:
	if plant.plant_food_bullet == null:
		_problem("%s：选了叶绿素效果「%s」，但 plant_food_bullet 是空的"
			% [where, label]
			+ "—— 没有它就会退回植物**普攻**用的那颗子弹，与业主指定的那颗不是同一颗")
		return
	if not (plant.plant_food_bullet is Resource):
		_problem("%s：plant_food_bullet 必须是一份 BulletData（实际是 %s）"
			% [where, str(plant.plant_food_bullet)])


## 向日葵的叶绿素效果：时刻表的每一项都要真的会到来
func _check_plant_food_sun(plant: Resource, where: String, duration: int) -> void:
	var times: Array = plant.plant_food_sun_times_cs
	if times.is_empty():
		_problem("%s：选了植物叶绿素效果「产阳光」，但 plant_food_sun_times_cs 是空的"
			% where + "（叶绿素时间会什么都不产）")
	if plant.sun_produce_amount <= 0:
		_problem("%s：产阳光的叶绿素效果，但 sun_produce_amount = %d"
			% [where, plant.sun_produce_amount])
	var previous: int = -1
	for raw in times:
		if not (raw is int) and not (raw is float):
			_problem("%s：plant_food_sun_times_cs 里有一项不是整数（%s）"
				% [where, str(raw)])
			continue
		var value: int = int(raw)
		if value <= 0 or value >= duration:
			_problem("%s：plant_food_sun_times_cs 里的 %d 不在 (0, %d) 内"
				% [where, value, duration])
		if value <= previous:
			_problem("%s：plant_food_sun_times_cs 必须从小到大且不重复（%s）"
				% [where, str(times)])
		previous = value


## 坚果墙 / 高坚果的叶绿素效果：必须有一份能用的护甲数据
func _check_plant_food_armor(plant: Resource, where: String) -> void:
	var armor = plant.plant_food_armor
	if armor == null:
		_problem("%s：选了叶绿素效果「获得护甲」，但 plant_food_armor 是空的"
			% where + "（叶绿素时间只会回满血）")
		return
	if not (armor is Resource) or not _has_property(armor, "health"):
		_problem("%s：plant_food_armor 必须是一份 ArmorData（实际是 %s）"
			% [where, str(armor)])
		return
	if int(armor.health) <= 0:
		_problem("%s：plant_food_armor「%s」的生命值上限是 %d（护甲一出现就是碎的）"
			% [where, str(armor.id), int(armor.health)])


## 土豆地雷的叶绿素效果：投掷与生成延迟都必须真的会发生
func _check_plant_food_mine_toss(plant: Resource, where: String) -> void:
	if plant.plant_food_action_cs <= 0:
		_problem("%s：选了叶绿素效果「扔地雷土豆」，但 plant_food_action_cs = 0"
			% where + "（第 0 厘秒就扔是合法设计；但业主给的规格是第 25 厘秒 ——"
			+ "若确有此意请忽略本提示）")
	if plant.plant_food_spawn_delay_cs <= 0:
		_problem("%s：plant_food_spawn_delay_cs = %d（地雷土豆落地后不会生成新土豆地雷）"
			% [where, plant.plant_food_spawn_delay_cs])
	if plant.plant_food_impact_haste <= 0.0:
		_problem("%s：plant_food_impact_haste = %.2f（必须为正；投掷弹道会除零）"
			% [where, plant.plant_food_impact_haste])


## 寒冰射手的叶绿素效果：爆炸与齐射都要有时效
func _check_plant_food_freeze_volley(plant: Resource, where: String,
		duration: int) -> void:
	if plant.plant_food_effects.is_empty():
		_problem("%s：选了叶绿素效果「冰冻爆炸 + 齐射」，但 plant_food_effects 是空的"
			% where + "（那场冰冻爆炸不会发生）")
	if plant.plant_food_action_cs <= 0:
		_problem("%s：plant_food_action_cs = 0（冰冻爆炸会在进入叶绿素时间的同一刻发生）"
			% where)
	if plant.plant_food_volley_start_cs <= 0:
		_problem("%s：plant_food_volley_start_cs = 0（齐射不会延迟到爆炸之后）" % where)
	if plant.plant_food_volley_start_cs >= duration:
		return          # 通用区间已经报过；这里不再重复
	if plant.plant_food_shots(0) <= 0:
		_problem("%s：plant_food_shot_count = %d（齐射一颗都不打）"
			% [where, plant.plant_food_shot_count])


## 平射形态的配置自洽性
##
## ⚠ **第 26 轮起不再检查"方向支不支持"**：方向现在是任意向量（`core/directions.gd`），
##   上下与斜向都真的能打了，那条"只实现了 ±1"的限制已经消失。
##   改成检查"数据写着的东西有没有被解析出来"（写错名字/写 (0,0) 会被丢掉）。
func _check_straight_config(plant: Resource, where: String) -> void:
	var raw: Array = plant.projectile_attack.get("directions", [])
	var directions: Array = plant.line_directions()
	if not raw.is_empty() and directions.size() < raw.size():
		_problem("%s：directions 有 %d 项，只有 %d 项解析成功（名字写错？写了 (0,0)？）"
			% [where, raw.size(), directions.size()])
	var seen := {}
	for direction in directions:
		var key := "%.3f,%.3f" % [direction.x, direction.y]
		if seen.has(key):
			_problem("%s：directions 里有重复方向 %s" % [where, Directions.name_of(direction)])
		seen[key] = true
	# ⚠ **单位数 = 行数 × 方向数**（第 26 轮：target_rows × directions 的笛卡尔积），
	#   而不是方向数 —— 三线射手写 3 行 1 方向时，这两个数会不一样。
	var unit_count: int = plant.target_row_offsets().size() * directions.size()
	var shots: Array = plant.projectile_attack.get("shots_per_direction", [])
	if shots.size() > 0 and shots.size() != unit_count:
		_problem("%s：shots_per_direction 有 %d 项，单位数（行 %d × 方向 %d）是 %d（必须一一对应）"
			% [where, shots.size(), plant.target_row_offsets().size(),
				directions.size(), unit_count])
	var gaps: Array = plant.projectile_attack.get("shot_gap_cs", [])
	if gaps.size() > 0 and gaps.size() != unit_count:
		_problem("%s：shot_gap_cs 有 %d 项，单位数（行 %d × 方向 %d）是 %d（必须一一对应）"
			% [where, gaps.size(), plant.target_row_offsets().size(),
				directions.size(), unit_count])
	_check_target_rows(plant, where)
	# 矛盾组合（第 27 轮）：开了**边路补偿**却没写 `target_rows` ——
	# 缺省的 `[0]` 永远不会越界（"自己这一行"在任何一行上都合法），
	# 于是这个开关什么都不会做，而写它的人多半以为它生效了。
	if plant.edge_compensation and plant.projectile_attack.get("target_rows", []).is_empty():
		_problem("%s：edge_compensation = true 但没写 target_rows"
			% where + "（缺省的 [0] 永远不会越界，这个开关不会生效）")
	for i in unit_count:
		if plant.line_shots_for(i) < 0:
			_problem("%s：第 %d 个单位的发射颗数为负" % [where, i])
		if plant.line_shot_gap_for(i) < 0:
			_problem("%s：第 %d 个单位的发射间隔为负" % [where, i])


## `target_rows`（"打哪几行"）的自洽性（第 26 轮新增，平射与投掷共用）
func _check_target_rows(plant: Resource, where: String) -> void:
	var rows: Array = plant.target_row_offsets()
	var raw: Array = plant.projectile_attack.get("target_rows", [])
	if not raw.is_empty() and rows.size() < raw.size():
		_problem("%s：target_rows 有 %d 项，只有 %d 项是整数（行偏移必须写成整数）"
			% [where, raw.size(), rows.size()])
	var seen := {}
	for row_delta in rows:
		if seen.has(row_delta):
			_problem("%s：target_rows 里有重复的行偏移 %d" % [where, row_delta])
		seen[row_delta] = true
		# 上界只是"防止打字打出一个荒谬的行号"（例如漏打一个小数点写成 10），
		# 真正的越界行不会有敌人，因此不会报错、只是白打一发。
		if absi(row_delta) > 5:
			_problem("%s：target_rows 里有离谱的行偏移 %d（本作草坪最多 6 行）"
				% [where, row_delta])


## 投掷形态的配置自洽性（第 22 轮新增；第 21 轮只有"声明"没有实现，因此也没有检查）
##
## ⚠ 与平射的检查**有意不同**：投掷**不看** `directions` / `speed_px_per_cs`
##   —— 投掷的"朝哪扔"由 `target_mode` + 落点决定，两个初速度由
##   `core/projectile_ballistics.gd` 按落点算出来（业主："两个方向用一套相同的公式"）。
##   因此把平射那几条检查照搬过来会报出**假问题**（第 21 轮自检第一版就是这个毛病）。
func _check_lob_config(plant: Resource, where: String) -> void:
	# ⚠ 这里的 `plant` 是 `Resource`（不是 `PlantData`），所以 `:=` 推断不出上面那些
	#   访问器的返回类型 —— 必须显式标类型（本工程的一条硬规则）。
	var raw_mode = plant.projectile_attack.get("target_mode", PlantData.LOB_TARGET_ENEMY)
	var mode: StringName = plant.lob_target_mode()
	if not (raw_mode is StringName or raw_mode is String or raw_mode is int or raw_mode is float) \
			or not (mode == PlantData.LOB_TARGET_ENEMY or mode == PlantData.LOB_TARGET_GROUND):
		_problem("%s：投掷的 target_mode = %s（只有 enemy = 锁定敌人 / ground = 地面落点）"
			% [where, str(raw_mode)])
	if plant.lob_locks_per_throw() < 1:
		_problem("%s：投掷的 locks_per_throw < 1（一次一个落点都不锁，永远不发射）" % where)
	if plant.lob_shots_per_lock() < 1:
		_problem("%s：投掷的 shots_per_lock < 1（每个落点一颗都不扔）" % where)
	if plant.lob_shot_gap() < 0:
		_problem("%s：投掷的 shot_gap_cs 为负" % where)
	# 命中快慢必须为正：0 或负数会让 `projectile_ballistics.gd` 退化成"按 1 处理"，
	# 那说明数据写错了（想表达"慢一点"就该写 0.5 而不是 0）
	if plant.lob_impact_haste() <= 0.0:
		_problem("%s：投掷的 impact_haste = %.2f（必须 > 0；1.0 = 平常速度）"
			% [where, plant.lob_impact_haste()])
	# ⚠ 第 22 轮的 `speed_x_multiplier` / `speed_y_multiplier` 已在第 24 轮删除，
	#   因此这里不再需要"新旧键互相冲突"的检查；但仍要拦住**有人把旧键写回来**
	#   （写了不会有任何效果，那比报错更难查）。
	if plant.projectile_attack.has("speed_x_multiplier") \
			or plant.projectile_attack.has("speed_y_multiplier"):
		_problem("%s：投掷写了已删除的旧键 `speed_*_multiplier`" % where
			+ "（第 24 轮起改用 `impact_haste`，写了旧键不会有任何效果）")
	# 矛盾组合：`locks_per_throw` 与 `target_rows` 都写了、但数量对不上
	# （第 26 轮起真正决定"有几个落点"的是 `target_rows`，所以对不上时数据里那句
	#   `locks_per_throw` 是**死代码**，而写它的人多半以为它还在生效）
	var raw_rows: Array = plant.projectile_attack.get("target_rows", [])
	if not raw_rows.is_empty() and plant.lob_locks_per_throw() != raw_rows.size():
		_problem("%s：locks_per_throw = %d 与 target_rows 的 %d 项对不上"
			% [where, plant.lob_locks_per_throw(), raw_rows.size()]
			+ "（第 26 轮起以 target_rows 为准，locks_per_throw 只是兼容字段）")
	_check_target_rows(plant, where)
	# 矛盾组合：多个预期行（= 多个落点），却写成"整轮都砸同一个位置"
	if maxi(1, raw_rows.size()) > 1 and not plant.lob_detect_per_range():
		_problem("%s：投掷有 %d 个预期行（落点），但 detect_per_range = false"
			% [where, maxi(1, raw_rows.size())]
			+ "（多个落点会同时砸向同一个位置；要么改成 true，要么把行减到 1）")


## 攻击形态与配置是否匹配（`projectile_attack.mode` 若写了就必须与 `attack_form` 一致）
##
## 第 28 轮起两者都写字符串记号，因此比较前先各自归一（旧序号写法也照常认）。
func _check_attack_form_consistency(plant: Resource, where: String) -> void:
	var declared = plant.projectile_attack.get("mode", null)
	if declared == null:
		return
	if AttackForm.normalize(declared) != AttackForm.normalize(plant.attack_form):
		_problem("%s：projectile_attack.mode = %s 与 attack_form = %s 不一致（以 attack_form 为准）"
			% [where, str(declared), str(plant.attack_form)])


## 这个攻击形态是不是"按间隔反复出手"的那种（需要 `attack_interval_cs`）。
##
##   straight / lob / melee -> 是（按间隔出手）
##   area                   -> **不是**：它由爆炸结算（见 `PlantData.on_death_effects`），
##                             没有"每 N 厘秒一次"的概念
##   none                   -> 不适用
func _form_needs_interval(form) -> bool:
	var token := AttackForm.normalize(form)
	return token == AttackForm.STRAIGHT or token == AttackForm.LOB or token == AttackForm.MELEE


## ⚠ 第 26 轮删除：以前这里是"只实现了 ±1 两个水平方向"的判据。
##   方向现在由 `core/directions.gd` 解析成任意单位向量，上下与斜向都真的能打，
##   因此**不存在"不支持的方向"**了；数据写错会被"解析失败的条目数"那条检查抓住。


func _check_bullet(bullet: Resource, translations: Dictionary) -> void:
	var where := "子弹 %s" % _id_of(bullet)
	if bullet.name_key == "":
		_problem("%s：没有 name_key" % where)
	elif not translations.has(bullet.name_key):
		# ⚠ 第 55 轮新增：与植物 / 僵尸 / 护甲同一条规矩。
		#   子弹的 name_key 会显示在图鉴里（`core/almanac.gd` 的数值表），
		#   键不在翻译表里 -> 屏幕上直接显示原始键名。
		#   此前这条**没查**，所以第 55 轮三份新子弹（业主手写）能"侥幸通过"。
		_problem("%s：name_key「%s」不在 %s 里（屏幕上会直接显示这个键名）"
			% [where, bullet.name_key, STRINGS_CSV])
	if bullet.damages.is_empty():
		_problem("%s：damages 是空的（命中什么都不会发生）" % where)
	for entry in bullet.damages:
		if not entry.has("amount") or not entry.has("damage_type"):
			_problem("%s：一条伤害缺 amount 或 damage_type：%s" % [where, str(entry)])
			continue
		if int(entry.get("amount", 0)) < 0:
			_problem("%s：伤害为负：%s" % [where, str(entry)])
		var damage_type = entry.get("damage_type", &"")
		if not DamageTypes.is_known(damage_type):
			_problem("%s：伤害类型「%s」不在 14 种清单里" % [where, str(damage_type)])
	if not BulletData.is_valid_on_hit(bullet.on_hit):
		_problem("%s：on_hit = %s 不在清单里（vanish/pierce/explode）"
			% [where, str(bullet.on_hit)])
	# 第 47 轮：占位形状（rect / circle / star / bamboo）。
	# ⚠ 写错一个字母会**静默退回矩形**（`resolved_shape()` 的归一化），
	#   玩家看到的只是"星星还是方块"，不会有任何报错 —— 因此必须在这里拦住。
	if not BulletData.is_valid_shape(bullet.shape):
		_problem("%s：shape = %s 不在 rect / circle / star / bamboo 里（写错会静默退回矩形）"
			% [where, str(bullet.shape)])
	if bullet.box_size().x <= 0.0 or bullet.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(bullet.box_size())])
	for effect in bullet.on_hit_effects:
		var effect_type := str(effect.get("type", ""))
		# 第 49 轮安全更名：效应类型 `status` -> `condition`。旧记号会被静默忽略
		# （没有任何状态被施加），因此这里单独报一条，并明确指出新写法。
		if effect_type == "status":
			_problem("%s：命中效应类型 `status` 已更名为 `condition`（第 49 轮）" % where
				+ "；旧写法会被静默忽略 = 这一条状态永远不生效")
			continue
		if effect_type == "condition":
			var condition = effect.get("condition", &"")
			if not EntityCondition.ALL.has(condition):
				_problem("%s：命中效应给了未知状态「%s」" % [where, str(condition)])
			if int(effect.get("duration_cs", 0)) <= 0:
				_problem("%s：命中效应的状态持续时间 <= 0（等于什么都不做）" % where)
			# 第 43 轮：状态效应多了一个可选开关（冰豌豆的"打在独立防具上不结冰"）。
			# 同时把整条允许的键钉死 —— `.tres` 里**写错的键会被静默忽略**，
			# 而"写了 skip_if_armor_absorbed 却不生效"就是最典型的那种静默失败。
			var known_condition_keys := ["type", "condition", "duration_cs",
				"skip_if_armor_absorbed"]
			for key in effect.keys():
				if not known_condition_keys.has(String(key)):
					_problem("%s：状态效应里的键「%s」不认识（会被静默忽略）"
						% [where, str(key)])
			if effect.has("skip_if_armor_absorbed") \
					and not (effect.get("skip_if_armor_absorbed") is bool):
				_problem("%s：skip_if_armor_absorbed 必须是布尔量" % where)
		elif effect_type == "explosion":
			# 子弹命中效应允许方向记号 &"travel"（`resolve_hit_effects()` 会把它
			# 解析成这发子弹的飞行方向），植物亡语 / 种下效应则没有飞行方向可解析。
			_check_explosion(effect, "%s 的命中效应" % where, true)
		else:
			_problem("%s：命中效应类型「%s」不认识（只有 condition / explosion）"
				% [where, effect_type])


## 子弹 id 唯一（两发子弹同名会让 `PlantData.bullet()` 之外的一切按 id 索引的东西混掉）
func _check_bullet_ids(bullets: Array) -> void:
	_checks_run += 1
	var seen := {}
	for bullet in bullets:
		var id_text := String(_id_of(bullet))
		if seen.has(id_text):
			_problem("子弹 id 重复：%s" % id_text)
		seen[id_text] = true


func _check_zombie(zombie: Resource, armors: Array, translations: Dictionary) -> void:
	var where := "僵尸 %s" % _id_of(zombie)
	_check_tags(zombie, where, false)
	if zombie.health <= 0:
		_problem("%s：health = %d" % [where, zombie.health])
	if zombie.name_key == "":
		_problem("%s：没有 name_key" % where)
	if zombie.spawn_weight <= 0.0:
		_problem("%s：spawn_weight = %.2f（<= 0 永远不会被抽中）"
			% [where, zombie.spawn_weight])
	if zombie.spawn_cost < 0:
		_problem("%s：spawn_cost = %d" % [where, zombie.spawn_cost])
	if zombie.eat_damage < 0 or zombie.eat_interval_cs <= 0:
		_problem("%s：啃食参数非法（damage=%d interval=%d）"
			% [where, zombie.eat_damage, zombie.eat_interval_cs])
	if not DamageTypes.is_known(zombie.bite_damage_type):
		_problem("%s：bite_damage_type「%s」不在 14 种清单里"
			% [where, str(zombie.bite_damage_type)])
	if not EntitySize.is_valid(zombie.size):
		_problem("%s：size = %s 不在清单里（tiny/small/medium/large/huge）"
			% [where, str(zombie.size)])
	if zombie.box_size().x <= 0.0 or zombie.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(zombie.box_size())])
	# 第一次啃食的延迟：与植物同一条规则（负数会让计时器变负 -> 变成"每一帧咬一口"）
	if zombie.first_attack_delay_cycles < 0.0:
		_problem("%s：first_attack_delay_cycles = %.2f（不能为负；缺省 0.25，0 = 立刻咬）"
			% [where, zombie.first_attack_delay_cycles])
	# ⚠ **空 armors 是完全正常的**（普通僵尸不穿防具）。
	#   第 21 轮自检第一版把它报成错误，也是**检查写错了**。
	for armor in zombie.armors:
		if armor == null:
			_problem("%s：armors 里有一项是 null" % where)
	# 名字键也要有译文（第 43 轮补齐：开场僵尸框与图鉴都要显示它）
	if zombie.name_key != "" and not translations.has(zombie.name_key):
		_problem("%s：name_key「%s」不在 %s 里（屏幕上会直接显示这个键名）"
			% [where, zombie.name_key, STRINGS_CSV])
	# 移速 <= 0 = 这只僵尸原地不动（任何数据都没有这个用意；困惑/冻结是运行时状态，
	# 不靠数据里的 0 表达），因此数据里的 0 只会是"写错了"。
	if zombie.move_speed_px_per_cs <= 0.0:
		_problem("%s：move_speed_px_per_cs = %s（原地不动的数据值只会是笔误）"
			% [where, str(zombie.move_speed_px_per_cs)])
	_check_skateboard_consistency(zombie, where)
	_check_rage_consistency(zombie, where)
	_check_damage_dicts(zombie, where)
	_check_description(zombie, where, translations)


## **滑板字段的自检**（第 43 轮）。
##
## 五条正向判据 + 一条反向联动：`has_skateboard = true` 时，触发距离 / 跳跃距离 /
## 跳跃时长 / 恢复时长 / 骑行速度都必须是正数（0 会表现为"看不见的跳跃"
## 或"原地卡住 200 厘秒"），而"不带滑板"的僵尸不需要把这五个字段清零
## （它们是缺省值，写了也不该报错）。
func _check_skateboard_consistency(zombie: Resource, where: String) -> void:
	if not zombie.has_skateboard:
		return
	if zombie.skateboard_speed_px_per_cs <= 0.0:
		_problem("%s：has_skateboard 但 skateboard_speed_px_per_cs = %s"
			% [where, str(zombie.skateboard_speed_px_per_cs)])
	if zombie.skateboard_trigger_gap_px <= 0.0:
		_problem("%s：has_skateboard 但 skateboard_trigger_gap_px = %s（<= 0 永远不触发跳跃）"
			% [where, str(zombie.skateboard_trigger_gap_px)])
	if zombie.skateboard_jump_distance_px <= 0.0:
		_problem("%s：has_skateboard 但 skateboard_jump_distance_px = %s（<= 0 等于没跳）"
			% [where, str(zombie.skateboard_jump_distance_px)])
	if zombie.skateboard_jump_duration_cs <= 0:
		_problem("%s：has_skateboard 但 skateboard_jump_duration_cs = %d（除零 / 不动）"
			% [where, zombie.skateboard_jump_duration_cs])
	if zombie.skateboard_recovery_cs <= 0:
		_problem("%s：has_skateboard 但 skateboard_recovery_cs = %d"
			% [where, zombie.skateboard_recovery_cs])


## **报纸三模式字段的自检**（第 43 轮）。
##
## `rage_on_armor_destroyed = true` 而它**一件防具都不带** = 这只僵尸永远不会进入
## 困惑/暴怒（防具摧毁信号根本没有发信人），是最典型的"写了一半的数据"；
## 其余四条是正向数值判据（0 会让"困惑不移动"与"暴怒不动"长得一模一样，
## 出了问题根本分不清是哪一条）。
func _check_rage_consistency(zombie: Resource, where: String) -> void:
	if zombie.rage_on_armor_destroyed and zombie.armors.is_empty():
		_problem("%s：rage_on_armor_destroyed = true 但没带任何防具"
			+ "（报纸永远不会被打掉，困惑/暴怒永远不会触发）" % where)
	if zombie.confused_duration_cs <= 0:
		_problem("%s：confused_duration_cs = %d（<= 0 时困惑期等于不存在）"
			% [where, zombie.confused_duration_cs])
	if zombie.rage_move_speed_px_per_cs <= 0.0:
		_problem("%s：rage_move_speed_px_per_cs = %s（暴怒期原地不动）"
			% [where, str(zombie.rage_move_speed_px_per_cs)])
	if zombie.rage_eat_damage <= 0:
		_problem("%s：rage_eat_damage = %d（暴怒期啃不动植物）"
			% [where, zombie.rage_eat_damage])
	if zombie.rage_eat_interval_cs <= 0:
		_problem("%s：rage_eat_interval_cs = %d（暴怒期两口之间的间隔）"
			% [where, zombie.rage_eat_interval_cs])


## **简介字段的自检**（第 42 轮新增）。
##
## 业主第 42 轮给植物与僵尸各加了一个"简介"（`description` / `description_key`），
## 它出现在开场的僵尸简介框与选卡界面的植物简介里。两个字段都是**可选**的
## （缺省走 `EntityData.DEFAULT_DESCRIPTION`），因此这里只查"写了键却查不到译文"
## 这一种 —— 那会让屏幕上显示**原始键名**（`desc.plant.foo`），
## 而 `tr()` 认不出键时**不报任何错**（11.5 的老陷阱）。
func _check_description(entity: Resource, where: String, translations: Dictionary) -> void:
	# ⚠ 用 `get_property_list()` 而不是 `"description_key" in entity`：
	#   `in` 走的是 `_get()` / 脚本成员的查找，而这里要的是"这个类**声明**了它吗"
	#   —— 防具之类的数据类没有这两个字段，直接 `entity.description_key` 会报错。
	if not _has_property(entity, "description_key"):
		return
	var key := String(entity.get("description_key"))
	if key == "":
		return
	if not translations.has(key):
		_problem("%s：description_key「%s」不在 %s 里（屏幕上会直接显示这个键名）"
			% [where, key, STRINGS_CSV])


## 某个 Resource **声明**了某个属性吗（见 `_check_description()` 的说明）
func _has_property(entity: Resource, property_name: String) -> bool:
	for prop in entity.get_property_list():
		if String(prop["name"]) == property_name:
			return true
	return false


func _check_armor(armor: Resource, translations: Dictionary) -> void:
	var where := "防具 %s" % _id_of(armor)
	if armor.health <= 0:
		_problem("%s：health = %d" % [where, armor.health])
	if armor.name_key == "":
		_problem("%s：没有 name_key" % where)
	elif not translations.has(armor.name_key):
		# 第 43 轮补齐：僵尸与防具也查译文（此前只有植物查）。
		# 防具名会出现在"分段外观 / 将来的防具提示"里，缺译文 = 屏幕上直接显示键名。
		_problem("%s：name_key「%s」不在 %s 里"
			% [where, armor.name_key, STRINGS_CSV])
	if not ArmorData.is_valid_slot(armor.slot):
		_problem("%s：slot = %s 不在 helmet/shield/special 里" % [where, str(armor.slot)])
	if not ArmorData.is_valid_guard(armor.guard_direction):
		_problem("%s：guard_direction = %s 不在 none/front/back/top/all 里（或旧名 left/right）"
			% [where, str(armor.guard_direction)])
	if armor.box_size().x <= 0.0 or armor.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(armor.box_size())])
	_check_armor_round43(armor, where)
	_check_damage_dicts(armor, where)


## **第 43 轮新增字段的自检**（业主规格的落地检查）。
##
## 逐条：
##   ① `independent` 是三态整数之一（-1/0/1），否则下拉框里会显示成别的值；
##   ② 缺省规则本身没错：`auto` 折算出"防护全身 -> 不独立、其余 -> 独立"；
##   ③ `magnetic` 是布尔量（引擎一般不会让类型错，但字段被删掉会静默成 0）；
##   ④ **每件防具都必须免疫毒素与心灵**（业主第 43 轮的默认规则 ——
##      `ArmorData.is_immune()` 的并集实现若有回归，这一条会当场报错）。
func _check_armor_round43(armor: Resource, where: String) -> void:
	if not _has_property(armor, "independent"):
		_problem("%s：缺 independent 字段（第 43 轮三态：auto/no/yes）" % where)
		return
	if not ArmorData.is_valid_independent(armor.independent):
		_problem("%s：independent = %s 不是三态 auto(-1)/no(0)/yes(1)"
			% [where, str(armor.independent)])
	if not _has_property(armor, "magnetic"):
		_problem("%s：缺 magnetic 字段（第 43 轮「有磁性」）" % where)
	if not armor.is_immune(DamageTypes.POISON):
		_problem("%s：没有免疫毒素（第 43 轮业主：所有防具默认免疫毒素与心灵）" % where)
	if not armor.is_immune(DamageTypes.PSYCHIC):
		_problem("%s：没有免疫心灵（第 43 轮业主：所有防具默认免疫毒素与心灵）" % where)


## **四份防御字典的键值体检**（第 43 轮新增）。
##
## 这四张表的键都是伤害类型，**写错的键不会报错、只会静默不生效**（`get()` 找不到
## 就返回 0）——正是本工程最忌讳的那类事故，因此逐键查清单：
##   · `defenses` / `weaknesses`（减算）：键必须是 14 种之一，值必须是 >= 0 的整数；
##   · `resistance_multipliers` / `vulnerability_multipliers`（乘算）：键同上，
##     值必须是 >= 0 的数字（1.0 = 免伤 / 双倍伤，见 `core/damage.gd` 的公式）；
##   · `immunities`：每一项都必须是已知伤害类型。
func _check_damage_dicts(entity: Resource, where: String) -> void:
	var flat_dicts := {
		"defenses": entity.defenses,
		"weaknesses": entity.weaknesses,
	}
	for dict_name in flat_dicts:
		var table = flat_dicts[dict_name]
		if not table is Dictionary:
			_problem("%s：%s 不是字典" % [where, dict_name])
			continue
		for key in table.keys():
			if not DamageTypes.is_known(key):
				_problem("%s：%s 里有未知伤害类型「%s」（写错的键会静默不生效）"
					% [where, dict_name, str(key)])
			var value = table[key]
			if not (value is int or value is float) or float(value) < 0.0:
				_problem("%s：%s[%s] = %s 不是 >= 0 的数字"
					% [where, dict_name, str(key), str(value)])
	var mult_dicts := {
		"resistance_multipliers": entity.resistance_multipliers,
		"vulnerability_multipliers": entity.vulnerability_multipliers,
	}
	for dict_name in mult_dicts:
		var table = mult_dicts[dict_name]
		if not table is Dictionary:
			_problem("%s：%s 不是字典" % [where, dict_name])
			continue
		for key in table.keys():
			if not DamageTypes.is_known(key):
				_problem("%s：%s 里有未知伤害类型「%s」" % [where, dict_name, str(key)])
			var value = table[key]
			if not (value is int or value is float) or float(value) < 0.0:
				_problem("%s：%s[%s] = %s 不是 >= 0 的比例"
					% [where, dict_name, str(key), str(value)])
	for immunity in entity.immunities:
		if not DamageTypes.is_known(immunity):
			_problem("%s：immunities 里有未知伤害类型「%s」" % [where, str(immunity)])


## ⚠ 第 28 轮删除：分类与防护方向的判据搬到了 `ArmorData.is_valid_slot/is_valid_guard`
##   （数据类自己知道清单长什么样，自检不必再抄一遍 0~2 这种数字）。


## **关卡表（`CampaignData`）的自检**（第 33 轮新增）。
##
## ── 为什么必须查 ────────────────────────────────────────────
##   主菜单的"开始冒险 / 继续冒险"靠**关卡表的顺序**决定去哪一关。表一旦写错，
##   症状是"点了冒险没反应"或"通关之后卡在同一关"，而且**没有任何报错**
##   （`CampaignData.first()` 返回 null 时调用方只能什么都不做）。
##
##   逐条查：表加载得出来、至少有 1 关、每关都加载得出来且 id 合法、
##   id 不重复（进度是按 id 记的，重复会让两条进度混在一起）、
##   `tutorial_levels` 不超过关卡数、以及**每一关都有名字键**（主菜单要显示它）。
func _check_campaigns() -> void:
	_checks_run += 1
	var dir := DirAccess.open("res://data/campaigns")
	if dir == null:
		_problem("目录不存在：res://data/campaigns（主菜单的关卡顺序表放在这里）")
		return
	var count := 0
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		count += 1
		var path := "res://data/campaigns/" + file_name
		var campaign := load(path)
		if campaign == null:
			# 加载失败已经由 `_check_all_resources_load()` 用"根因 / 波及"报过了（第 35 轮）
			continue
		_check_campaign(campaign, path)
	if count == 0:
		_problem("res://data/campaigns 里没有任何 .tres（冒险模式会点不动）")


func _check_campaign(campaign: Resource, path: String) -> void:
	var where := "关卡表 %s" % path
	if campaign.id == &"":
		_problem("%s：没有 id" % where)
	if campaign.name_key == "":
		_problem("%s：没有 name_key" % where)
	var levels: Array = campaign.levels
	if levels.is_empty():
		_problem("%s：levels 是空的（主菜单点'冒险'会没反应）" % where)
		return
	if campaign.tutorial_levels < 0 or campaign.tutorial_levels > levels.size():
		_problem("%s：tutorial_levels = %d 不在 0~%d 之间"
			% [where, campaign.tutorial_levels, levels.size()])
	var seen := {}
	for index in levels.size():
		var level: Resource = levels[index]
		if level == null:
			_problem("%s：第 %d 关是 null" % [where, index + 1])
			continue
		var id_text := String(level.id)
		if id_text == "":
			_problem("%s：第 %d 关没有 id" % [where, index + 1])
		elif seen.has(id_text):
			_problem("%s：关卡 id「%s」重复（第 %d 关与第 %d 关；"
				% [where, id_text, int(seen[id_text]), index + 1]
				+ "进度是按 id 记的，重复会把两条进度混在一起）")
		else:
			seen[id_text] = index + 1
		if level.name_key == "":
			_problem("%s：第 %d 关（%s）没有 name_key（主菜单没法显示它）"
				% [where, index + 1, id_text])
		if level.waves.is_empty():
			_problem("%s：第 %d 关（%s）没有波次表（打不起来）"
				% [where, index + 1, id_text])


## **关卡 id 命名规范**（第 54 轮业主确立，规则见设计文档 2.17）。
##
## 查两类事（都是"写错了运行时完全静默"的那一类）：
##   ① **三者一致**：`.tres` 文件名（去扩展名）== `id` == `name_key` 在
##      `name.level.` 之后的部分。对不上时，`ContentRegistry` 与界面按 id 找得到，
##      但翻译键对不上 -> 卡槽 / 选关界面显示原始键名，没有任何报错；
##   ② **冒险关卡的 id 形状**：`场景_第几关`（教程 `tutorial_N` / 正式 `场景_N` /
##      测试 `test_N`，其他模式暂不确立）—— 序号从 1 开始、同一场景内连续、
##      一个场景在关卡表里占连续的一段、`tutorial_levels` 之前必须全是教程场景。
##      选关界面的"场景页签 / 关卡节点"整个建立在 id 的这个形状上（见
##      `CampaignData.scene_of()`），形状错了界面会静默地少一页 / 多一页。
func _check_level_id_naming(translations: Dictionary) -> void:
	_checks_run += 1
	# ── ① 每个关卡文件：文件名 / id / name_key 三者一致 ──────────
	var dir := DirAccess.open("res://data/levels")
	if dir == null:
		_problem("目录不存在：res://data/levels")
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var path := "res://data/levels/" + file_name
		var level := load(path)
		if level == null:
			continue      # 加载失败已由 `_check_all_resources_load()` 报过
		var base_name := file_name.substr(0, file_name.length() - 5)
		var id_text := String(level.id)
		if base_name != id_text:
			_problem("%s：文件名是「%s」但 id 是「%s」—— 关卡命名规范（设计文档 2.17）"
				% [path, base_name, id_text]
				+ "要求 .tres 文件名、id、name_key 在 name.level. 之后的部分三者一致")
		var wanted_key := "name.level." + id_text
		if String(level.name_key) != wanted_key:
			_problem("%s：name_key 是「%s」，按命名规范应为「%s」"
				% [path, String(level.name_key), wanted_key])
	# ── ② 关卡表里的 id 形状：场景_序号 ─────────────────────────
	var campaigns := DirAccess.open("res://data/campaigns")
	if campaigns == null:
		return
	for file_name in campaigns.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var campaign: Resource = load("res://data/campaigns/" + file_name)
		if campaign == null:
			continue
		var where := "关卡表 data/campaigns/%s" % file_name
		var levels: Array = campaign.levels
		var numbers := {}        ## 场景 id -> {序号: true}
		var scene_order: Array = []     ## 场景按第一次出现的顺序
		var scene_keys_reported := {}   ## 已经报过"缺翻译键"的场景（一个场景只报一次）
		for index in levels.size():
			var level: Resource = levels[index]
			if level == null:
				continue
			var id_text := String(level.id)
			var cut := id_text.rfind("_")
			if cut <= 0 or cut >= id_text.length() - 1:
				_problem("%s：第 %d 关的 id「%s」不是「场景_第几关」的形状"
					% [where, index + 1, id_text]
					+ "（设计文档 2.17：冒险关卡 id = 场景 + 下划线 + 序号，"
					+ "如 1_1 / tutorial_1 / test_1）")
				continue
			var scene := id_text.substr(0, cut)
			var number := id_text.substr(cut + 1)
			if not number.is_valid_int() or int(number) < 1:
				_problem("%s：第 %d 关的 id「%s」里序号部分「%s」不是正整数"
					% [where, index + 1, id_text, number]
					+ "（序号从 1 开始数，见设计文档 2.17）")
				continue
			if not numbers.has(scene):
				numbers[scene] = {}
				scene_order.append(scene)
			elif not scene_order.has(scene):
				_problem("%s：场景「%s」的关卡被第 %d 关（%s）又翻了出来 —— "
					% [where, scene, index + 1, id_text]
					+ "一个场景在关卡表里必须是**连续的一段**（选关界面按场景分页）")
			var seen: Dictionary = numbers[scene]
			if seen.has(number):
				_problem("%s：场景「%s」里序号「%s」重复（第 %d 关，%s）"
					% [where, scene, number, index + 1, id_text])
			else:
				seen[number] = true
			# 场景名的翻译键（选关界面的页签文字；一个场景只报一次）
			var scene_key := "name.scene." + scene
			if not translations.has(scene_key) and not scene_keys_reported.has(scene):
				scene_keys_reported[scene] = true
				_problem("%s：场景「%s」缺翻译键「%s」（选关界面的页签会显示原始键名）"
					% [where, scene, scene_key])
		# 每个场景的序号必须正好是 1..N（不跳号）
		for scene in numbers.keys():
			var seen: Dictionary = numbers[scene]
			for step in range(1, seen.size() + 1):
				if not seen.has(str(step)):
					_problem("%s：场景「%s」缺序号「%d」（序号必须从 1 连续编到 %d）"
						% [where, String(scene), step, seen.size()])
		# tutorial_levels 与"教程场景"必须对得上
		var tutorial_count := int(campaign.tutorial_levels)
		if tutorial_count > 0:
			for index in levels.size():
				var level: Resource = levels[index]
				if level == null:
					continue
				var scene := String(CampaignData.scene_of(level))
				if index < tutorial_count and scene != "tutorial":
					_problem("%s：第 %d 关（%s）在 tutorial_levels = %d 的范围里，"
						% [where, index + 1, String(level.id), tutorial_count]
						+ "但它的场景是「%s」而不是「tutorial」" % scene)
				if index >= tutorial_count and scene == "tutorial":
					_problem("%s：第 %d 关（%s）是教程场景，却在 tutorial_levels = %d "
						% [where, index + 1, String(level.id), tutorial_count]
						+ "的范围**之后**（要么把它算进教程，要么挪出教程场景）")


## 关卡引用的植物必须真的能用（第 19 轮那个 bug 的症状正是"关卡里有 cost<=0 的植物"）
## 第 29 轮起还检查**波次数据**（E1~E3 新增的那一整块）。
func _check_levels(plants: Array) -> void:
	_checks_run += 1
	var dir := DirAccess.open("res://data/levels")
	if dir == null:
		_problem("目录不存在：res://data/levels")
		return
	var by_id := {}
	for plant in plants:
		by_id[String(_id_of(plant))] = plant
	var zombie_ids := _zombie_ids()
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var path := "res://data/levels/" + file_name
		var level := load(path)
		if level == null:
			# 加载失败已经由 `_check_all_resources_load()` 用"根因 / 波及"报过了（第 35 轮）
			continue
		# ⚠ 第 44 轮：**留空是正常的**（业主：「不必每一个关卡 tres 文件里都需要把所有
		#   可用的植物都声明、注册 / 导入一遍，最后还要再写一遍 available_plants」）。
		#   留空 = 本关可用全部在册植物（过滤融合植物与未解锁的），因此这里改查
		#   **真正解析出来的名单**：空名单才是问题（卡槽里一张卡都没有）。
		if level.available_plant_list().is_empty():
			_problem("%s：这一关一株可携带的植物都没有" % path
				+ "（available_plants 留空 = 全部在册植物；若它也是空的，说明"
				+ " data/plants 是空的，或者能带的植物全被 banned_plants 禁了）")
		for plant in level.available_plants:
			if plant == null:
				_problem("%s：available_plants 里有一项是 null" % path)
				continue
			var id_text := String(_id_of(plant))
			if not by_id.has(id_text):
				_problem("%s：引用的植物「%s」不在 data/plants 里" % [path, id_text])
			# ── **融合植物不能被携带**（第 43 轮续新增）───────────────────
			#
			# 业主第 43 轮续的真 bug：他新增了高坚果（`tallnut.tres`），却把
			# `plant_type` 写成了 `fusional`，于是"选卡界面里怎么都找不到它"。
			#
			# 根因：融合植物的设计是*"不能被携带进卡槽，只能用普通植物融合种出来"*
			# （`core/plant_types.gd::is_carriable()`），因此 `slot_group()` 返回空记号、
			# 两列卡槽都不会出现它。而 `available_plants` 的语义是"这一关**能用到**的植物"，
			# 它同时是两列卡槽的唯一来源 —— 往里面写一株融合植物**不会有任何症状**，
			# 只是那一株永远不出现（双发射手就是这样被有意排除在关卡名单之外的）。
			#
			# 这类"数据写错、运行时完全静默"的东西正是 `--verify` 该拦的，因此这里报一条
			# **问题**（不是警告）：要么把它从名单里删掉，要么把类型改成 ordinary / special。
			if not PlantTypes.is_carriable(plant.plant_type):
				_problem("%s：available_plants 里的「%s」是融合植物（plant_type = %s）—— "
					% [path, id_text, PlantTypes.describe(plant.plant_type)]
					+ "融合植物**不能被携带**，因此它永远不会出现在任何卡槽里；"
					+ "要么把它的 plant_type 改成 ordinary / special，要么把它从 available_plants 里删掉")
			if not plant.is_valid_for_planting():
				_problem("%s：植物「%s」的阳光与叶绿素消耗都是 0，"
					% [path, id_text] + "游戏里会报「植物数据无效」、永远种不下去")
		_check_level_waves(level, path, zombie_ids)
		_check_level_plant_use_rules(level, path)
		_check_level_intro(level, path, zombie_ids)


## **每关使用次数修正的自检**（第 34 轮新增）。
##
## 查三件事（它们都属于"写错了也不会报错、只会让数值静默地不对"那一类）：
##   1. 取整模式必须在清单里（写错会静默落到"四舍五入"）；
##   2. 按难度写的数组要么写满三档，要么只写一项 —— 业主第 29 轮的要求是
##      "写数据时请显式写满三个"，缺档会被沿用最后一档（那是兜底，不是意图）；
##   3. 每一项必须是数（数组里混进字符串会让 `Difficulty.array_value()` 静默回退）。
func _check_level_plant_use_rules(level: Resource, path: String) -> void:
	if not Rounding.is_valid(level.plant_use_rounding) \
			and not (level.plant_use_rounding is Array):
		_problem("%s：plant_use_rounding = %s 不在清单里（round / floor / ceil）"
			% [path, str(level.plant_use_rounding)])
	_check_difficulty_array(level.plant_use_extra_uses, path, "plant_use_extra_uses")
	_check_difficulty_array(level.plant_use_multiplier, path, "plant_use_multiplier")
	var rounding = level.plant_use_rounding
	if rounding is Array:
		for entry in rounding:
			if not Rounding.is_valid(entry):
				_problem("%s：plant_use_rounding 数组里有一项 %s 不在清单里"
					% [path, str(entry)])


## **开场介绍（关卡开始之前的流程）的数据自检**（第 42 轮新增）。
##
## 查四件事，它们都属于"写错了也不会报错、只会在屏幕上表现得很怪"那一类：
##   1. `map_type` 是合法记号 —— 写错会**静默退回草坪**（行数、开场文字全变），
##      而屏幕上只会看到"一段不属于这张地图的台词"；
##   2. `map_type` 认得出时，它的行列数必须能推出来（`SIZES` 表里缺项就查不到）；
##   3. `lawn_rows` / `lawn_cols` 要么是 0（= 用地图类型的缺省值），要么是正数 ——
##      负数会让草坪"一行都没有"；
##   4. **开场僵尸名单推导得出来**：显式写了就查形状（`zombie` 必须在 `data/zombies` 里、
##      `count >= 1`），没写就查"按波次解锁推导"的结果 —— 名单为空说明
##      **这一关一个僵尸都不会出**（与 `_check_level_waves()` 报的是同一类问题，
##      但那条查的是"出怪队列能不能抽到"，这条查的是"开场要展示什么"）。
##
## ⚠ 名单为空**不算错**：`zombie_lineup_overridden = true` + 空数组是合法的
##   （"这一关不做预告"）。只有"既没显式关掉、又推不出任何僵尸"才报。
func _check_level_intro(level: Resource, path: String, zombie_ids: Dictionary) -> void:
	_checks_run += 1
	if not MapTypes.is_valid(level.map_type):
		_problem("%s：map_type = %s 不在清单里（%s）—— 运行时会被静默当成 %s"
			% [path, str(level.map_type), MapTypes.HINT, MapTypes.describe(level.map_type)])
	if level.lawn_rows < 0 or level.lawn_cols < 0:
		_problem("%s：lawn_rows / lawn_cols 不能是负数（0 = 用地图类型的缺省值，实际 %d / %d）"
			% [path, level.lawn_rows, level.lawn_cols])
	var rows: int = level.resolved_lawn_rows()
	var cols: int = level.resolved_lawn_cols()
	if rows < 1 or cols < 1:
		_problem("%s：推不出草坪尺寸（map_type = %s 给了 %d 行 %d 列）"
			% [path, MapTypes.describe(level.map_type), rows, cols])
	if level.zombie_lineup_overridden or not level.zombie_lineup.is_empty():
		for index in level.zombie_lineup.size():
			var problem := WaveData.check_spawn_entry(level.zombie_lineup[index])
			if problem != "":
				_problem("%s：zombie_lineup 第 %d 项：%s" % [path, index + 1, problem])
			# ⚠ 第 44 轮：`zombie_id` / 字符串 id 两种写法都认（解析走唯一入口
			#   `WaveData.spawn_entry_zombie()`），因此这里只判「解不出来」。
			var zombie: Resource = WaveData.spawn_entry_zombie(level.zombie_lineup[index])
			if zombie == null:
				_problem("%s：zombie_lineup 第 %d 项里的僵尸认不出来"
					% [path, index + 1] + "（写 id 字符串或 ZombieData 资源都行）")
			elif not zombie_ids.has(String(_id_of(zombie))):
				_problem("%s：zombie_lineup 第 %d 项引用的僵尸「%s」不在 data/zombies 里"
					% [path, index + 1, String(_id_of(zombie))])
	var lineup: Array = level.resolved_zombie_roster()
	if lineup.is_empty() and not level.zombie_lineup_overridden:
		_problem("%s：开场僵尸名单推不出来（既没有显式 zombie_lineup，波次里也没有解锁任何僵尸）"
			% path)
	# ── 禁止携带的植物（第 42 轮续）──────────────────────────────
	#
	# 判据只看两件事：① 它必须是一个真的植物资源；② 它必须**也在 available_plants 里**
	# （禁用一个"这一关本来就看不到"的植物是没有意义的，多半是复制粘贴写错了）。
	# ⚠ 它**不算**"这一关有几种植物"的减法：被禁用的植物在选卡界面上照旧看得见
	#   （置灰 + 锁图标），只是不能被带进卡槽。
	# ── ⚠ 第 44 轮：两种写法都认（id 字符串 / 资源引用）─────────────────
	#   业主：「让 tres 文件不要承担一次次地导入 ext_resource 这种重复性工作」，
	#   因此新数据一律写 id；而「这个 id 对不对」只有注册表知道。
	#   ⚠ 第 42 轮续那条「禁用的植物必须也在 available_plants 里」**只在显式名单时成立**：
	#     留空时名单是「全部在册植物」，那时任何一株都能被禁用。
	for entry in level.banned_plants:
		if entry == null:
			_problem("%s：banned_plants 里有一项是 null" % path)
			continue
		var id_text := String(entry) if (entry is StringName or entry is String) \
			else String(_id_of(entry))
		if id_text == "" or ContentRegistry.plant_by_id(id_text) == null:
			_problem("%s：banned_plants 里的「%s」不在 data/plants 里"
				% [path, str(entry)] + "（写 id 字符串或资源引用都行，但必须是在册植物）")
			continue
		if not level.available_plants.is_empty() \
				and not _contains_resource(level.available_plants, entry):
			_problem("%s：banned_plants 里的「%s」不在这一关的 available_plants 里"
				% [path, id_text] + "（禁用一个这一关本来就看不到的植物没有意义）")
	# ── 禁止出场的僵尸（第 44 轮新增，与植物对称）─────────────────
	for entry in level.banned_zombies:
		if entry == null:
			_problem("%s：banned_zombies 里有一项是 null" % path)
			continue
		var zombie_id := String(entry) if (entry is StringName or entry is String) \
			else String(_id_of(entry))
		if zombie_id == "" or not zombie_ids.has(zombie_id):
			_problem("%s：banned_zombies 里的「%s」不在 data/zombies 里"
				% [path, str(entry)] + "（写 id 字符串或资源引用都行，但必须是在册僵尸）")


## `data/plants` 里所有植物的 id -> 资源（`banned_plants` 的引用检查用它）
func _plant_ids() -> Dictionary:
	var ids := {}
	var dir := DirAccess.open("res://data/plants")
	if dir == null:
		_problem("目录不存在：res://data/plants")
		return ids
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var res := load("res://data/plants/" + file_name)
		if res != null:
			ids[String(_id_of(res))] = res
	return ids


## `list` 里有没有这一份资源（按**资源本身**比，与运行时同一套判据）
func _contains_resource(list: Array, wanted: Resource) -> bool:
	for entry in list:
		if entry == wanted:
			return true
	return false


## `data/zombies` 里所有僵尸的 id（波次数据只能引用它们）
func _zombie_ids() -> Dictionary:
	var ids := {}
	var dir := DirAccess.open("res://data/zombies")
	if dir == null:
		_problem("目录不存在：res://data/zombies")
		return ids
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var res := load("res://data/zombies/" + file_name)
		if res != null:
			ids[String(_id_of(res))] = res
	return ids


## **波次推进时间参数的自检**（第 63 轮新增）。
##
## ── 查什么 ────────────────────────────────────────────────────
##   ① 关卡级覆盖（`LevelData.wave_pacing`）与每一波的单波覆盖
##      （`WaveData.wave_pacing`）里，**有没有负数**（负数会让倒计时"倒着走"）；
##   ② 覆盖资源**是不是 `WavePacingData`**（挂错类型的资源在引擎里不报错，
##      只会静默取不到字段 —— 那正是"改了却不生效"最难查的一种）；
##   ③ 有没有**填了 `-1` 以外的非数值**（例如写成了 0.5 秒的浮点）——
##      字段是 int，浮点会被截断，作者不会知道自己填错了。
##
## ⚠ **缺省值本身不查**：`WavePacingData.DEFAULTS` 是代码里的唯一出处，
##   它由 `WavePacingData` 自己保证合法（都是非负整数）。
func _check_wave_pacing(level: Resource, path: String) -> void:
	_checks_run += 1
	# ① 关卡级覆盖
	_check_one_pacing(level.get("wave_pacing"), path, "关卡级")
	# ② 每一波的单波覆盖
	var waves: Array = level.waves
	for index in waves.size():
		var wave = waves[index]
		if wave == null:
			continue
		if not ("wave_pacing" in wave):
			continue
		_check_one_pacing(wave.get("wave_pacing"), path,
			"第 %d 波的单波" % (index + 1))


## 查**一份**波次推进参数覆盖（`null` = 这一级没配置，跳过）。
func _check_one_pacing(pacing, path: String, which: String) -> void:
	if pacing == null:
		return
	# ② 类型必须是 WavePacingData（挂错类型 -> 字段读不到 -> 静默失效）
	if not (pacing is Resource) or not (pacing is WavePacingData):
		_problem("%s：%s的波次推进参数覆盖类型不对（应当是 WavePacingData，实际是 %s）"
			% [path, which, str(pacing.get_class())])
		return
	# ① 负数
	var problem: String = String(pacing.check())
	if problem != "":
		_problem("%s：%s的波次推进参数覆盖有问题 —— %s" % [path, which, problem])



##
## ── 为什么必须查（业主第 29 轮明确规定的一条）─────────────────
##   业主规则第 3 条：*"本关卡的每一波分别会解锁或锁定哪些种类的僵尸。只有已经解锁过的
##   僵尸才可能会被选择。（如果关卡没写，那么除非每一波都是覆盖的固定出怪，
##   否则直接报错。）"*
##
##   也就是说"一张波次表却没有任何解锁信息"是**数据错误**，不是"暂时没做"。
##   它会表现为"僵尸永远出不来"（已解锁集合为空 -> 每一次抽取都抽不到任何东西），
##   而且**不报任何运行时错误**（出怪队列有"抽不到就什么都不出"的兜底，见业主第 5 条）。
##   因此这里必须把它拦住。
##
## ── 还查什么 ────────────────────────────────────────────────
##   波次表的每一项在运行时会被读到的地方：难度记号、两道时间的下限、
##   固定出怪条目的形状与行号、解锁/锁定引用的僵尸存不存在、
##   以及"每一波到底能不能出得出僵尸"（用真实的出怪规则干跑一遍）。
func _check_level_waves(level: Resource, path: String, zombie_ids: Dictionary) -> void:
	_checks_run += 1
	var waves: Array = level.waves

	# ── 时间参数：负值会让倒计时变成"倒着走" ───────────────────
	# ⚠ 第 63 轮：这些数字不再是 `LevelData` 上平铺的字段，而是搬进了
	#   `WavePacingData`（三级覆盖：默认值 < 关卡每波 < 单波）。
	#   因此这里查的是**覆盖资源**本身，而不再是关卡上的字段。
	_check_wave_pacing(level, path)

	# ── 难度与两个系数表 ────────────────────────────────────────
	# ⚠ 第 31 轮起：`difficulty` **只在 `lock_difficulty = true` 时才有意义**
	#   （否则它会被玩家的全局难度覆盖）。两种情况都检查：写错了要报，
	#   而"写了却不锁定"也要提醒一句，免得数据作者以为自己改的是这一关的难度。
	if not Difficulty.is_valid(level.difficulty):
		_problem("%s：difficulty = %s 不在清单里（easy / normal / hard）"
			% [path, str(level.difficulty)])
	if not level.lock_difficulty and Difficulty.normalize(level.difficulty) != Difficulty.NORMAL:
		_problem("%s：写了 difficulty = %s 但 lock_difficulty = false -> "
			% [path, String(level.difficulty)]
			+ "运行时会被**玩家的全局难度**覆盖（设计原则：关卡不应当覆写难度；"
			+ "要锁定这一关的难度请把 lock_difficulty 设为 true）")
	# 逐档检查难度系数（三档都要落在 0~1）
	for difficulty in Difficulty.ALL:
		var factor := float(Difficulty.factor(difficulty, level.difficulty_factors))
		if factor <= 0.0 or factor >= 1.0:
			_problem("%s：%s 难度的难度系数 = %.4f（应当在 0~1 之间；0 会让条件 1 立刻成立、"
				% [path, String(difficulty), factor] + "1 会让它永远不成立）")
	for key in level.difficulty_factors:
		if not Difficulty.is_valid(key):
			_problem("%s：difficulty_factors 里有未知难度「%s」" % [path, str(key)])
		elif float(level.difficulty_factors[key]) <= 0.0:
			_problem("%s：difficulty_factors「%s」<= 0（难度系数必须为正）"
				% [path, str(key)])
	for key in level.spawn_budget_factors:
		if not Difficulty.is_valid(key):
			_problem("%s：spawn_budget_factors 里有未知难度「%s」" % [path, str(key)])
		elif float(level.spawn_budget_factors[key]) < 0.0:
			_problem("%s：spawn_budget_factors「%s」< 0（预算不能是负数）"
				% [path, str(key)])

	# ── ⚠ 第 44 轮：`zombie_roster` 字段已**删除** ────────────────
	#   业主：「僵尸同理，最好不要还需要再写一遍 zombie_roster。」
	#   那份「纯展示」名单现在由波次的解锁累积推导，因此它不可能与真实出怪对不上。
	#   这条检查因此没有对象了（开场名单的形状由 `_check_level_intro()` 查）。

	# 没有波次表 = 这一关打不起来（玩家永远等不到敌人）
	if waves.is_empty():
		_problem("%s：waves 是空的（这一关永远不会有僵尸出场）" % path)
		return

	# ── 逐波检查 ────────────────────────────────────────────────
	var any_unlock_or_lock := false
	var any_override := false
	var any_flag := false
	for index in waves.size():
		var wave: Resource = waves[index]
		var where := "%s 第 %d 波" % [path, index + 1]
		if wave == null:
			_problem("%s：是 null" % where)
			continue
		# 预算现在可以是标量或"三档数组"（第 29 轮），因此逐档检查一遍；
		# 只要**有任何一个难度**的预算 < 1 且没有覆盖的固定出怪，就报出来。
		_check_difficulty_array(wave.spawn_budget, where, "spawn_budget")
		_check_difficulty_array(wave.plant_food_this_wave, where, "plant_food_this_wave")
		for difficulty in Difficulty.ALL:
			if wave.budget_for(difficulty) < 1 and wave.overridden_spawns.is_empty():
				_problem("%s：%s 难度下 spawn_budget = %d（< 1，而且没有覆盖的固定出怪 -> "
					% [where, String(difficulty), wave.budget_for(difficulty)]
					+ "这一波一个僵尸都出不来）")
		if wave.is_flag_wave:
			any_flag = true
		if not wave.unlock_zombies.is_empty() or not wave.lock_zombies.is_empty():
			any_unlock_or_lock = true
		if not wave.overridden_spawns.is_empty():
			any_override = true
		for entry in [["extra_spawns", wave.extra_spawns],
				["overridden_spawns", wave.overridden_spawns]]:
			for problem in WaveData.check_spawn_list(entry[1], "%s 的 %s" % [where, entry[0]]):
				_problem(problem)
		_check_wave_spawn_rows(wave.extra_spawns, where, "extra_spawns", level)
		_check_wave_spawn_rows(wave.overridden_spawns, where, "overridden_spawns", level)
		for entry in [["unlock_zombies", wave.unlock_zombies],
				["lock_zombies", wave.lock_zombies]]:
			_check_unlock_list(entry[1], where, entry[0], zombie_ids)
		if not wave.extra_spawns.is_empty() and wave.extra_spawns_overridden:
			# 这不算错：显式覆盖 + 同一个列表只是罗嗦。但"覆盖了却写空"是**有意的**
			# 语义（这一波一个额外的怪都不要），因此这里什么都不报，
			# 只把"写了列表却不覆盖"当成可疑（因为它会**同时**覆盖缺省值 —— 其实等价）
			pass

	# ── 业主第 3 条："如果关卡没写，那么除非每一波都是覆盖的固定出怪，否则直接报错" ──
	#
	# ⚠ 报**一条总账**（而不是让每一波各报一条"抽不出僵尸"）：这两种写法的根因完全一样，
	#   而"抽不出僵尸"会连着刷十来条，业主很难一眼看出是**同一个**原因。
	#   下面的干跑仍然会逐波报明细，所以两边的信息都不缺。
	if not any_unlock_or_lock and not any_override:
		_problem("%s：整张波次表里**没有任何** unlock_zombies / lock_zombies，"
			% path + "也没有任何一波是覆盖的固定出怪 -> 已解锁集合永远是空的，"
			+ "每一波都抽不出僵尸（业主第 29 轮第 3 条：这种情况直接报错）")

	# ── 旗帜波的缺省额外出怪必须真的拿得到 ──────────────────────
	if any_flag:
		var defaults: Array = level.flag_default_extra_spawns()
		if defaults.is_empty():
			_problem("%s：有旗帜波，但 flag_default_extra_spawns() 是空的"
				% path + "（业主的缺省规则是「旗帜波为一个旗帜僵尸」；"
				+ "请检查 data/zombies/flagzombie.tres 是否存在）")
		for problem in WaveData.check_spawn_list(defaults, "%s 的旗帜波缺省额外出怪" % path):
			_problem(problem)

	# ── 干跑：每一波到底能不能出得出僵尸（用**真实的**出怪规则）──
	_check_waves_can_spawn(level, path, waves)


## **"可以是标量、也可以是三档数组"的字段自检**（第 29 轮新增）。
##
## 业主第 29 轮要求 `spawn_budget` / `plant_food_this_wave` / `unlock_zombies`
## 都能按难度变化，并提议用"长度 3 的数组"（顺序 = 由易到难）。
##
## 本函数检查写法本身，返回"这个值合法吗"：
##   * 标量（int/float）-> 合法（对所有难度通用）；
##   * 数组 -> 必须是 1~3 项、每项都得是数；**不足 3 项时提醒写满**
##     （运行时按"缺的档沿用最后一档"处理，能跑，但容易让数据作者看错）；
##   * 其它 -> 报错。
func _check_difficulty_array(value, where: String, field: String) -> bool:
	if value is int or value is float:
		return true
	if not (value is Array or value is PackedInt32Array or value is PackedFloat32Array):
		_problem("%s 的 %s 既不是数也不是数组（实际是 %s）"
			% [where, field, type_string(typeof(value))])
		return false
	var list: Array = value
	if list.is_empty():
		# 空数组：`spawn_budget` 会落回缺省 1、`plant_food_this_wave` 落回 0，
		# 都能跑；但"写了个空数组"几乎一定是手滑，报出来。
		_problem("%s 的 %s 是空数组（要么写一个数，要么写满 [简单, 普通, 困难]）"
			% [where, field])
		return false
	if list.size() > Difficulty.ALL.size():
		_problem("%s 的 %s 有 %d 项，比难度数量（%d）还多 —— 多出来的项永远不会被读到"
			% [where, field, list.size(), Difficulty.ALL.size()])
		return false
	for index in list.size():
		var item = list[index]
		if not (item is int or item is float):
			_problem("%s 的 %s 第 %d 项不是数（实际是 %s）"
				% [where, field, index + 1, type_string(typeof(item))])
			return false
	if list.size() < Difficulty.ALL.size():
		_problem("%s 的 %s 只写了 %d 项（建议写满 %d 项：[简单, 普通, 困难]；"
			% [where, field, list.size(), Difficulty.ALL.size()]
			+ "现在缺的那些档会沿用最后一项）")
	return true


## **解锁 / 锁定列表的自检**（第 29 轮新增；第 44 轮起支持 id 字符串）。
##
## 三种写法都要认（见 `WaveData.unlock_zombies` 的字段说明）：
##   ① 裸 `ZombieData` 或**裸 id 字符串**（`&"zombie"`）：对所有难度生效；
##   ② 字典 `{"zombie": .., "difficulties": ["normal", "hard"]}`：只对名单里的难度生效
##      —— 键也可以写成 `zombie_id`（第 44 轮新增的推荐写法）。
##
## ⚠ 解析一律走 `WaveData.spawn_entry_zombie()`（**唯一**入口），因此"数据里能写什么"
##   与运行时认什么是同一个答案。
func _check_unlock_list(list: Array, where: String, field: String,
		zombie_ids: Dictionary) -> void:
	var seen := {}
	for index in list.size():
		var entry = list[index]
		var zombie: Resource = null
		var difficulties = null
		if entry == null:
			_problem("%s 的 %s 第 %d 项是 null" % [where, field, index + 1])
			continue
		if entry is Dictionary:
			var item: Dictionary = entry
			zombie = WaveData.spawn_entry_zombie(item)
			difficulties = item.get("difficulties")
			if zombie == null:
				_problem("%s 的 %s 第 %d 项缺少 zombie / zombie_id（或它们认不出来）"
					% [where, field, index + 1]
					+ "—— 写 id 字符串（&\"zombie\"）或 ZombieData 资源都行")
				continue
			if difficulties != null:
				if not (difficulties is Array or difficulties is PackedStringArray):
					_problem("%s 的 %s 第 %d 项的 difficulties 不是数组（实际是 %s）"
						% [where, field, index + 1, type_string(typeof(difficulties))])
					continue
				var tokens: Array = difficulties
				if tokens.is_empty():
					_problem("%s 的 %s 第 %d 项写了空的 difficulties 名单 -> "
						% [where, field, index + 1] + "这一条在**任何**难度下都不生效（等于没写）")
					continue
				for token in tokens:
					if not Difficulty.is_valid(token):
						_problem("%s 的 %s 第 %d 项的 difficulties 里有未知难度「%s」"
							% [where, field, index + 1, str(token)])
		else:
			# 简单写法：僵尸资源**或**僵尸 id 字符串（第 44 轮新增）
			zombie = WaveData.spawn_entry_zombie(entry)
			if zombie == null:
				_problem("%s 的 %s 第 %d 项既不是僵尸资源 / id 字符串，也不是字典（实际是 %s）"
					% [where, field, index + 1, type_string(typeof(entry))])
				continue
		var id_text := String(_id_of(zombie))
		if not zombie_ids.has(id_text):
			_problem("%s 的 %s 引用的僵尸「%s」不在 data/zombies 里"
				% [where, field, id_text])
		# 去重按"僵尸 + 难度名单"为键：同一个僵尸在不同难度下各解锁一次是合法的
		var key := id_text + "|" + str(difficulties)
		if seen.has(key):
			_problem("%s 的 %s 里「%s」（同一份难度名单）写了两遍" % [where, field, id_text])
		seen[key] = true


## 固定出怪条目里的 `row` 必须在草坪范围内
## （运行时会被"跳过并报告"，但那是兜底；数据错应当在这里被拦住）
func _check_wave_spawn_rows(entries: Array, where: String, field: String, level: Resource) -> void:
	var rows := maxi(1, int(level.lawn_rows))
	for index in entries.size():
		var entry = entries[index]
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		if item.has("spawns"):
			var nested = item.get("spawns")
			if nested is Array:
				_check_wave_spawn_rows(nested, where, field, level)
			continue
		if not item.has("row"):
			continue
		var row := int(item.get("row"))
		if row < 0 or row >= rows:
			_problem("%s 的 %s 第 %d 项：row = %d 越界（本关只有 %d 行，0~%d）"
				% [where, field, index + 1, row, rows, rows - 1])


## **干跑一遍出怪规则**：逐波累积解锁集合，检查每一波至少能抽出一种僵尸。
##
## ── 为什么这是必要的（而不是"多余的一层"）──────────────────
##   业主第 5 条要求"抽不到就什么也不出，并且不要让游戏陷入死锁或崩溃" ——
##   因此"抽不到"在运行时**是合法行为、不报错**。后果就是
##   "数据写错"与"这一波设计成空的"在实机里长得一模一样（都是没有僵尸）。
##   自检要替业主把"数据写错"这一类挑出来。
##
## ⚠ 用**固定种子**的 RNG（不是 GameConstants 的随机种子），因此自检结果可复现。
##
## ⚠ **每个难度都干跑一遍**（第 29 轮）：解锁集合与预算现在都能按难度变化，
##   因此"普通难度抽得出、困难难度抽不出"这种数据错误**只有逐档跑才发现得了**。
func _check_waves_can_spawn(level: Resource, path: String, waves: Array) -> void:
	for difficulty in Difficulty.ALL:
		_check_waves_can_spawn_for(level, path, waves, difficulty)


func _check_waves_can_spawn_for(level: Resource, path: String, waves: Array,
		difficulty) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240501
	var unlocked: Array = []
	for index in waves.size():
		var wave: Resource = waves[index]
		if wave == null:
			continue
		# 用**真实的**累积函数（唯一实现处），不要在这里抄一遍解锁规则
		unlocked = WaveSpawnQueue.accumulate_unlocks(waves, index, unlocked, difficulty)
		if not wave.overridden_spawns.is_empty():
			continue      # 覆盖的固定出怪不依赖解锁集合
		# ⚠ 预算也按难度取（`budget_for()` 是唯一入口，不要在这里读裸字段）
		var budget: int = wave.budget_for(difficulty)
		if budget < 1:
			# 上面已经报过"预算 < 1"，这里不必重复
			continue
		var affordable: Array = []
		for zombie in unlocked:
			if zombie == null:
				continue
			if zombie.spawn_weight <= 0.0:
				continue
			if level.unlimited_spawning or int(zombie.spawn_cost) <= budget:
				affordable.append(zombie)
		if affordable.is_empty():
			_problem("%s 第 %d 波（%s 难度）：按当前的解锁集合抽不出任何僵尸"
				% [path, index + 1, String(difficulty)]
				+ "（已解锁 = %s；预算 = %d，要满足每只僵尸的 spawn_cost）"
				% [WaveSpawnQueue.describe_unlocked(unlocked), budget])


## 检查一组效应的爆炸参数（`core/effects.gd` 的约定）。
##
## ── 第 47 轮的两层范围来源 ──────────────────────────────────
##   爆炸的几何现在可以来自**预制爆炸范围**（`"range": &"potatomine"`，
##   见 `data/explosions/`）或**显式字段**（第 17~46 轮的老写法，仍然完整支持）。
##   因此：
##     * 有 range 时**不再要求**显式 shape / 宽高 / 半径（它们由范围提供）；
##       但写了的显式字段仍然逐项覆盖范围，所以照旧校验；
##     * 没有 range 时按老规则要求几何（圆形要半径，矩形要宽高，全屏不需要尺寸）。
##
## `allow_travel` 区分两种数据来源（见 `bullet_data.gd` 的 `on_hit_effects`）：
##   * 植物亡语 / 种下效应：`&"travel"` **不合法**（植物爆炸没有"飞行方向"可解析）；
##   * 子弹命中效应：`&"travel"` 合法（`Effects.resolve_hit_effects()` 会解析它）。
##
## ⚠ range 的**存在性**统一由 `_check_explosion_ranges()` 扫描全部引用后报，
##   这里不再重复报同一条根因（本工程的自检约定：一个根因只报一次）。
func _check_explosion(effect: Dictionary, where: String, allow_travel: bool = false) -> void:
	if str(effect.get("type", "")) != "explosion":
		_problem("%s：效应类型必须是 explosion，实际是「%s」"
			% [where, str(effect.get("type", ""))])
		return
	# ---- 范围来源：预制范围（可选）----
	var has_range := effect.has("range")
	var range_ok := false
	if has_range:
		var raw_range = effect.get("range")
		if not (raw_range is StringName or raw_range is String):
			_problem("%s：range 必须是预制爆炸范围的 id 字符串（实际是 %s）"
				% [where, str(raw_range)])
		else:
			range_ok = ExplosionRanges.has(StringName(String(raw_range).strip_edges()))
			# 不存在不在这里报（由 `_check_explosion_ranges()` 统一报，避免同一个
			# 根因出现两遍）；此处只是不拿它去算几何（否则会退化成 0 尺寸，
			# 进而报出一条"宽或高 <= 0"的假问题）。
	# ---- 显式字段：有 range 时是"逐项覆盖"，没有 range 时是全部来源 ----
	var explicit_shape_ok := true
	if effect.has("shape") and not Effects.is_valid_shape(effect["shape"]):
		_problem("%s：shape = %s 不是 rectangle / circle / screen"
			% [where, str(effect["shape"])])
		explicit_shape_ok = false
	if not Effects.is_valid_center(effect.get("center", Effects.CENTER_CELL)):
		_problem("%s：center = %s 不是「所在格 cell」也不是「实体 creature」"
			% [where, str(effect.get("center"))])
	if effect.has("row_scope") and not Effects.is_valid_row_scope(effect["row_scope"]):
		_problem("%s：row_scope = %s 不在 same / adjacent / any 里（写错会静默变成"
			% [where, str(effect["row_scope"])] + "「任意行」= 不过滤）")
	if effect.has("same_row_only") and not (effect["same_row_only"] is bool):
		_problem("%s：旧字段 same_row_only 必须是布尔量（实际 %s）"
			% [where, str(effect["same_row_only"])])
	if effect.has("row_scope") and effect.has("same_row_only"):
		_warn("%s：同时写了 row_scope 与旧字段 same_row_only（第 47 轮起 row_scope 优先，"
			% where + "same_row_only 不再生效；建议删掉旧字段）")
	var geometry_available := (not has_range) or range_ok
	if geometry_available and explicit_shape_ok:
		# 用**运行时的同一个合并函数**取出实际生效的几何 ——
		# 自检与运行时的取值顺序因此不可能分叉（第 47 轮的核心要求）。
		var resolved := Effects.resolved_range(effect)
		var shape: StringName = resolved["shape"]
		var source_text := "预制范围「%s」" % String(effect.get("range")) if has_range \
			else "显式字段"
		if shape == Effects.SHAPE_CIRCLE:
			if float(resolved["radius_px"]) <= 0.0:
				_problem("%s：圆形爆炸的半径 <= 0（炸不到任何东西；来源：%s）"
					% [where, source_text])
		elif shape == Effects.SHAPE_SCREEN:
			# 全屏固定覆盖整个虚拟画布，不需要显式尺寸（业主："它覆盖全屏"）
			pass
		else:
			if float(resolved["width_px"]) <= 0.0 or float(resolved["height_px"]) <= 0.0:
				_problem("%s：矩形爆炸的宽或高 <= 0（炸不到任何东西；来源：%s）"
					% [where, source_text])
	# ---- 伤害 / 状态（与第 21 轮一致）----
	var damage := int(effect.get("damage", 0))
	if damage < 0:
		_problem("%s：爆炸伤害为负 %d" % [where, damage])
	if damage > 0 and not DamageTypes.is_known(effect.get("damage_type", &"")):
		_problem("%s：爆炸的伤害类型「%s」不在 14 种清单里"
			% [where, str(effect.get("damage_type", &""))])
	# 第 49 轮安全更名：爆炸的 `statuses` -> `conditions`。
	# 旧键会被运行时静默忽略（= 这场爆炸一个状态都不给），因此必须拦住。
	if effect.has("statuses"):
		_problem("%s：字段 `statuses` 已更名为 `conditions`（第 49 轮）" % where
			+ "；旧名字会被静默忽略 = 这场爆炸不会施加任何状态")
	for entry in effect.get("conditions", []):
		var condition = entry.get("condition", &"")
		if not EntityCondition.ALL.has(condition):
			_problem("%s：爆炸给了未知状态「%s」" % [where, str(condition)])
		if int(entry.get("duration_cs", 0)) <= 0:
			_problem("%s：爆炸的状态持续时间 <= 0" % where)
	# ---- 击退（第 47 轮）----
	var knockbacks_raw = effect.get("knockbacks", [])
	if not (knockbacks_raw is Array):
		_problem("%s：knockbacks 必须是数组（实际是 %s）" % [where, str(knockbacks_raw)])
	else:
		for entry in knockbacks_raw:
			_check_knockback(entry, where, allow_travel)


## 一条击退条目的自检（`core/knockback.gd` 的规格）。
##
## 业主第 47 轮：*"击退需要指定方向（必须显示指定）、击退的耗时（不显示设定那就默认为
## 0 毫秒）、击退的距离（不显示设置那就默认为 0 个世界像素）。"*
## 因此：
##   * 方向必须是**非零** Vector2，或者（仅子弹命中效应）`&"travel"` 记号；
##   * 距离必须是 > 0 的数字 —— 0 是缺省值，写出来等于"不击退"，属于写了一半的数据；
##   * 耗时必须是 >= 0 的厘秒数（0 = 瞬时，合法）；
##   * 写错的键会被静默忽略（`.tres` 的老陷阱），因此把允许的键钉死。
func _check_knockback(entry, where: String, allow_travel: bool) -> void:
	if not (entry is Dictionary):
		_problem("%s：knockbacks 的每一项必须是字典（实际是 %s）"
			% [where, str(entry)])
		return
	var context := "%s 的击退" % where
	var raw_direction = entry.get("direction", null)
	if raw_direction is Vector2:
		if raw_direction == Vector2.ZERO:
			_problem("%s：方向是零向量（击退必须显式指定方向）" % context)
	elif raw_direction is StringName or raw_direction is String:
		var token := StringName(String(raw_direction).strip_edges().to_lower())
		if token == Effects.TRAVEL_DIRECTION:
			if not allow_travel:
				_problem("%s：写了方向记号 &\"travel\"，但这里没有「飞行方向」"
					% context + "可以解析（只有子弹命中效应可以写它）")
		else:
			_problem("%s：未知的方向记号「%s」（只有 &\"travel\" 是记号，"
				% [context, str(token)] + "其余请直接写 Vector2）")
	else:
		_problem("%s：方向必须是 Vector2 或（子弹命中效应里的）&\"travel\"（实际是 %s）"
			% [context, str(raw_direction)])
	var raw_distance = entry.get("distance_px", null)
	if not (raw_distance is int or raw_distance is float):
		_problem("%s：distance_px 必须是数字（实际是 %s）" % [context, str(raw_distance)])
	elif float(raw_distance) <= 0.0:
		_problem("%s：distance_px <= 0（缺省 0 = 不击退，写出来没有意义）" % context)
	var raw_duration = entry.get("duration_cs", 0)
	if not (raw_duration is int or raw_duration is float):
		_problem("%s：duration_cs 必须是整数厘秒数（实际是 %s）"
			% [context, str(raw_duration)])
	elif int(raw_duration) < 0:
		_problem("%s：duration_cs 为负 %d（0 = 瞬时是合法的）"
			% [context, int(raw_duration)])
	var known_keys := ["direction", "distance_px", "duration_cs"]
	for key in entry.keys():
		if not known_keys.has(String(key)):
			_problem("%s：键「%s」不认识（会被静默忽略）" % [context, str(key)])


## **预制爆炸范围的端到端自检**（第 47 轮新增）。
##
## ── 为什么必须查 ────────────────────────────────────────────
##   范围数据是**共享**的（土豆地雷 / 冰冻生菜 / 竹笋火箭弹共用 potatomine），
##   改错一个数会同时影响三处，而且 `.tres` 里字段名写错是**静默**的
##   （引擎忽略不认识的属性，尺寸就变成缺省 0 -> "什么都炸不到"）。
##   因此这里做三件事：
##     1. 把注册表的扫描问题（含**文件名 = id**，见 `ExplosionRanges._scan_ranges()`）
##        一条不漏地报出来；
##     2. 逐份核对业主第 47 轮给的形状 / 尺寸 / 波及行（六个数字写死在下面，
##        它们是业主的原话，不是运行时缺省值）；
##     3. 植物与子弹里引用的 range id 必须真的存在。
func _check_explosion_ranges(plants: Array, bullets: Array) -> void:
	_checks_run += 1
	# 先丢掉缓存重新扫：自检必须读**磁盘上的最新数据**（与 `Fusion.reload()` 同理）
	ExplosionRanges.reload()
	for message in ExplosionRanges.problems():
		_problem("预制爆炸范围：%s" % message)
	# 业主第 47 轮逐条给定的六份范围（形状 / 尺寸 / 波及行）。
	# ⚠ 圆形的数字是**半径**（业主说的是直径 100 / 240，数据类存半径）：
	#   50 = 100 / 2，120 = 240 / 2。
	var expected := {
		"potatomine": {
			"shape": &"rectangle", "width_px": 64.0, "height_px": 32.0,
			"radius_px": 0.0, "row_scope": &"same",
		},
		"cherrybomb": {
			"shape": &"circle", "width_px": 0.0, "height_px": 0.0,
			"radius_px": 50.0, "row_scope": &"adjacent",
		},
		"doomshroom": {
			"shape": &"circle", "width_px": 0.0, "height_px": 0.0,
			"radius_px": 120.0, "row_scope": &"any",
		},
		"row": {
			"shape": &"rectangle", "width_px": 500.0, "height_px": 32.0,
			"radius_px": 0.0, "row_scope": &"same",
		},
		"column": {
			"shape": &"rectangle", "width_px": 32.0, "height_px": 500.0,
			"radius_px": 0.0, "row_scope": &"any",
		},
		"screen": {
			"shape": &"screen", "width_px": 0.0, "height_px": 0.0,
			"radius_px": 0.0, "row_scope": &"any",
		},
	}
	var seen := {}
	for range_data in ExplosionRanges.all_ranges():
		var id_text := String(range_data.id)
		seen[id_text] = true
		if not expected.has(id_text):
			# 多出来的范围不是错误（将来会有新范围），但它说明业主清单过时了
			_warn("预制爆炸范围「%s」不在第 47 轮业主给的六份清单里（新范围请同步本检查）"
				% id_text)
			continue
		_check_explosion_range(range_data, expected[id_text])
	for id_text in expected:
		if seen.has(id_text):
			continue
		_problem("缺少预制爆炸范围「%s」（应有 res://data/explosions/%s.tres）"
			% [id_text, id_text])
	# 引用完整性：植物与子弹引用的 range 必须真的存在
	_check_range_references(plants, bullets)


## 一份预制范围与业主规格的逐项核对
func _check_explosion_range(range_data: Resource, expected: Dictionary) -> void:
	var id_text := String(range_data.id)
	var where := "预制爆炸范围「%s」" % id_text
	# 文件名 = id（注册表扫描也会报这一条；这里显式再核一次，让"范围自检"
	# 自己闭环 —— 将来若扫描逻辑重构，这条约定仍然有人守着）
	var file_id := String(range_data.resource_path).get_file().get_basename()
	if file_id != id_text:
		_problem("%s：文件名「%s.tres」与 id 不一致（约定：文件名 = id）"
			% [where, file_id])
	if not (range_data.shape == &"rectangle" or range_data.shape == &"circle"
			or range_data.shape == &"screen"):
		_problem("%s：shape = %s 不在 rectangle / circle / screen 里"
			% [where, str(range_data.shape)])
		return
	var shape: StringName = range_data.shape
	if shape != StringName(expected["shape"]):
		_problem("%s：形状是 %s（业主规格是 %s）"
			% [where, String(shape), String(expected["shape"])])
	if shape == &"circle":
		_check_range_number(range_data.radius_px, expected["radius_px"], where, "radius_px")
	elif shape == &"screen":
		# 全屏不存尺寸（固定等于整个虚拟画布），因此宽高 / 半径 不核对
		pass
	else:
		_check_range_number(range_data.width_px, expected["width_px"], where, "width_px")
		_check_range_number(range_data.height_px, expected["height_px"], where, "height_px")
	if StringName(range_data.row_scope) != StringName(expected["row_scope"]):
		_problem("%s：row_scope 是 %s（业主规格是 %s）"
			% [where, String(range_data.row_scope), String(expected["row_scope"])])
	if String(range_data.design_note).strip_edges() == "":
		_warn("%s：没有 design_note（建议写清这份范围是给谁用的、数字从哪来）" % where)


## 范围数据里的一个数字与业主规格的对比（容差 0.001 —— 只拦真写错的值）
func _check_range_number(actual: float, expected: float, where: String,
		field: String) -> void:
	if absf(actual - expected) > 0.001:
		_problem("%s：%s = %.1f（业主规格是 %.1f）" % [where, field, actual, expected])


## 植物 / 子弹里引用的预制爆炸范围 id 必须都存在（第 47 轮）
func _check_range_references(plants: Array, bullets: Array) -> void:
	for plant in plants:
		var plant_id := String(_id_of(plant))
		_check_effect_range_refs(plant.on_death_effects, "植物 %s 的亡语" % plant_id)
		_check_effect_range_refs(plant.on_plant_effects, "植物 %s 的种下效应" % plant_id)
		# 第 50 轮：叶绿素效果里的爆炸（寒冰射手的行爆炸）也引用预制范围
		_check_effect_range_refs(plant.plant_food_effects, "植物 %s 的叶绿素效应" % plant_id)
	for bullet in bullets:
		_check_effect_range_refs(bullet.on_hit_effects, "子弹 %s 的命中效应" % String(_id_of(bullet)))


## 一组效应里的 `range` 引用检查（非 explosion 效应直接跳过）
func _check_effect_range_refs(effects: Array, where: String) -> void:
	for effect in effects:
		if not (effect is Dictionary):
			continue
		if str(effect.get("type", "")) != "explosion":
			continue
		if not effect.has("range"):
			continue
		var id_text := String(effect.get("range")).strip_edges()
		if id_text == "":
			_problem("%s：range 是空字符串（要么删掉这个字段用显式几何，要么写一个 id）"
				% where)
			continue
		if not ExplosionRanges.has(id_text):
			_problem("%s：引用了不存在的预制爆炸范围「%s」（已有：%s）"
				% [where, id_text, ", ".join(ExplosionRanges.ids())])


## 翻译表的**清单类**键是否齐全。
##
## 这里只查"引擎清单"（伤害类型 / 状态 / 攻击形态 / 子弹命中行为）——
## 它们是**代码里认得的固定集合**，少一个键就会在界面上显示成键名。
## 数据资源自己的 `name_key` 已经在各自的 `_check_*()` 里查过了。
func _check_translations(translations: Dictionary) -> void:
	_checks_run += 1
	if translations.is_empty():
		return   # 前面已经报过"翻译源读不到"
	for damage_type in DamageTypes.ALL:
		_require_key(translations, DamageTypes.name_key(damage_type),
			"伤害类型 %s" % String(damage_type))
	for condition in EntityCondition.ALL:
		_require_key(translations, EntityCondition.name_key(condition),
			"状态 %s" % String(condition))
	for form in AttackForm.ALL:
		_require_key(translations, AttackForm.name_key(form),
			"攻击形态 %s" % AttackForm.describe(form))
	for token in BulletData.ON_HIT_TOKENS:
		_require_key(translations, "ui.bullet.on_hit.%s" % String(token),
			"子弹命中行为 %s" % String(token))
	# 第 41 轮：叶绿素不够时那句提示（键写在 core/plant_food_bank.gd 里，
	# 因此 `_check_code_translation_keys()` 的 `tr("字面量")` 扫描看不到它）
	_require_key(translations, PlantFoodBank.EMPTY_TEXT_KEY, "没有叶绿素的提示")


func _require_key(translations: Dictionary, key: String, what: String) -> void:
	if key == "":
		_problem("%s：清单类名字键为空" % what)
		return
	if not translations.has(key):
		_problem("%s：翻译键「%s」不在 %s 里" % [what, key, STRINGS_CSV])


## **图鉴里全部的条目**（第 70 轮新增；植物 + 僵尸 + 场景 / 增益）。
##
## ⚠ 三类条目的**数据类不一样**（植物/僵尸走 `entity_data.gd`、
##   场景/增益走 `almanac_entry.gd`），但第 70 轮起它们**都继承**
##   `core/data/almanac_brief_data.gd` ⇒ **都有** `almanac_brief_map()`
##   与 `almanac_feature_list()`。
func _all_almanac_entries() -> Array:
	var result: Array = []
	for plant in ContentRegistry.plants():
		result.append(plant)
	for zombie in ContentRegistry.zombies():
		result.append(zombie)
	for entry in AlmanacRegistry.entries():
		result.append(entry)
	return result


## **详情页的页签清单里有没有某一个页签**（第 69 轮新增）。
func _has_detail_tab(tabs: Array, tab_id) -> bool:
	for tab in tabs:
		if String(tab["id"]) == String(tab_id):
			return true
	return false


## **代码里 `tr("...")` 用到的翻译键必须真的存在**（第 33 轮新增）。
##
## ── 它防的是什么 ────────────────────────────────────────────
##   界面上写错一个键名**不会有任何报错**，`tr()` 直接把键名原样显示出来 ——
##   第 33 轮实机截图里就抓到一个：玩家档案面板的关闭按钮上写着 `ui.profile.close`
##   （那个键忘了加进 CSV）。这类问题的唯一症状就是"屏幕上出现一个英文点号串"，
##   而它是**静态可查的**，因此放进自检。
##
## ── 覆盖范围与已知盲区 ──────────────────────────────────────
##   扫全部 `.gd` 里的 `tr("字面量")`。用拼接/变量拼出来的键（例如
##   `"ui.bullet.on_hit.%s"`）**扫不到** —— 那类键由各自的清单检查负责
##   （见 `_check_translations()`）。
func _check_code_translation_keys(translations: Dictionary) -> void:
	_checks_run += 1
	if translations.is_empty():
		return      # 前面已经报过"翻译源读不到"
	var regex := RegEx.create_from_string('tr\\(\\s*"([^"]+)"')
	var directory := DirAccess.open("res://")
	if directory == null:
		_problem("打不开工程根目录，无法扫描代码里的翻译键")
		return
	var scanned := 0
	for path in _collect_scripts("res://", directory):
		scanned += 1
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var text := file.get_as_text()
		file.close()
		for line in text.split("\n"):
			# ⚠ 跳过注释行：本文件自己的说明里就写着 `tr("...")` 这种示例，
			#   第一版把示例当成真代码，报了 2 条假问题（自检自己抓到的）。
			if line.strip_edges().begins_with("#"):
				continue
			for found in regex.search_all(line):
				var key := found.get_string(1)
				if key == "" or translations.has(key):
					continue
				_problem("%s：代码里用了翻译键「%s」，但它不在 %s 里"
					% [path, key, STRINGS_CSV])
	if scanned == 0:
		_problem("一个 .gd 都没扫到（扫描逻辑坏了？）")


## 递归收集工程里的所有 `.gd`（跳过 `.godot` 缓存目录与临时验证脚本）
func _collect_scripts(dir_path: String, dir: DirAccess) -> PackedStringArray:
	var result := PackedStringArray()
	for file_name in dir.get_files():
		if file_name.ends_with(".gd"):
			result.append(dir_path.path_join(file_name))
	for sub in dir.get_directories():
		if sub == ".godot" or sub.begins_with("."):
			continue
		var sub_dir := DirAccess.open(dir_path.path_join(sub))
		if sub_dir == null:
			continue
		result.append_array(_collect_scripts(dir_path.path_join(sub), sub_dir))
	return result


# ---------------------------------------------------------------------------
# 全工程资源可加载（第 35 轮新增）
# ---------------------------------------------------------------------------

## 会走一遍的目录（与 `_check_resource_ids()` 的清单**有意相同**：
## 这两个检查都关心"工程里所有的 `.tres` / `.tscn`"）。
const RESOURCE_SCAN_DIRS: Array[String] = [
	"res://data", "res://core", "res://gameplay", "res://scenes", "res://ui", "res://theme",
]

## 递归收集目录下所有 `.tres` / `.tscn` 的路径（静态：`first_broken_resource()` 也要用）
static func _resource_paths_in(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		if file_name.ends_with(".tres") or file_name.ends_with(".tscn"):
			out.append(dir_path.path_join(file_name))
	for sub in dir.get_directories():
		if sub.begins_with("."):
			continue
		_resource_paths_in(dir_path.path_join(sub), out)


## 全工程所有 `.tres` / `.tscn` 的路径
static func all_resource_paths() -> Array[String]:
	var paths: Array[String] = []
	for root_dir in RESOURCE_SCAN_DIRS:
		_resource_paths_in(root_dir, paths)
	paths.sort()
	return paths


## **纯文本**读出一个资源文件引用了哪些别的资源（只认 `path="res://..."`）。
##
## 用它来判"根因 / 波及"：一个加载失败的文件，如果它引用的东西里没有失败者，
## 那它就只能是自己坏了。不需要理解 `.tres` 语法，因此它不会跟着语法一起坏。
static func _referenced_paths(path: String) -> Array[String]:
	var result: Array[String] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return result
	var regex := RegEx.create_from_string('path="(res://[^"]+)"')
	while not file.eof_reached():
		var line := file.get_line()
		for found in regex.search_all(line):
			result.append(found.get_string(1))
	file.close()
	return result


## 加载不出来的文件 + 它们各自引用了谁。返回 `{路径: [引用路径, ...]}`。
static func _failed_resources() -> Dictionary:
	var deps := {}
	for path in all_resource_paths():
		var ok := ResourceLoader.exists(path) and load(path) != null
		if not ok:
			deps[path] = _referenced_paths(path)
	return deps


## 从"失败集合"里挑出**根因**（排过序）。
##
## 单独抽出来是为了让 `_check_all_resources_load()` **不必再加载一遍**
## （加载一个坏文件会往控制台打一串 Parse Error，重复加载只会把真正有用的那行淹掉）。
static func _roots_of(failed: Dictionary) -> Array[String]:
	var roots: Array[String] = []
	for path in failed.keys():
		var is_cascade := false
		for dep in failed[path]:
			if failed.has(dep):
				is_cascade = true
				break
		if not is_cascade:
			roots.append(path)
	roots.sort()
	return roots


## **根因**：加载失败、而且它引用的资源里没有失败者的那些文件（排过序）。
##
## 于是"业主手改一行 `.tres` 少了逗号"这种事故会精确地报出**他改的那个文件**，
## 而不是"植物表、关卡表、关卡顺序表三个文件都坏了"。
static func root_failures() -> Array[String]:
	return _roots_of(_failed_resources())


## 便宜的诊断入口：**第一个坏掉的根因文件**（"" = 全都加载得出来）。
##
## `scenes/main.gd` 在关卡表加载失败时用它 —— 于是玩家（和业主）在主菜单上就能看到
## 「工程数据有问题：res://data/plants/cherrybomb.tres」，而不再是一句笼统的提示。
static func first_broken_resource() -> String:
	var roots := root_failures()
	return roots[0] if not roots.is_empty() else ""


## **每一个 `.tres` / `.tscn` 都加载得出来吗**（第 35 轮新增）。
##
## ── 为什么加这一条 ──────────────────────────────────────────
##   业主第 35 轮实测报的第一个问题就是它：他在 `cherrybomb.tres` 里手工加了一行
##   `"contact_by_overlap": false`，**漏了行尾的逗号**，于是那个文件解析失败；
##   而 `level_1.tres` 引用了它、`adventure.tres` 又引用了 `level_1.tres`，
##   三个文件一起加载不出来 —— 玩家看到的是主菜单点"开始冒险"时一句
##   「找不到关卡表（工程数据有问题）」，**看不出是哪个文件坏了**。
##
##   旧版的 `--verify` 其实也报了这三条（`_collect_resources()` 里那句
##   "加载结果为 null"），但它们**平铺在一起、看起来是三个问题**，
##   而真相是"一个根因 + 两个被牵连"。因此本轮把它做成一个独立的检查，
##   并且**分清根因与波及**（判法见 `root_failures()`）。
##   同类检查从此覆盖**每一个** `.tres` / `.tscn`（旧版只覆盖植物/僵尸/防具/子弹/
##   关卡/关卡表这几类，`data/fusion_recipes` 之类没人查）。
func _check_all_resources_load() -> void:
	_checks_run += 1
	var paths := all_resource_paths()
	if paths.is_empty():
		_problem("全工程找不到任何 .tres / .tscn（目录列表过时了？）")
		return
	var failed := _failed_resources()
	if failed.is_empty():
		return
	var roots := _roots_of(failed)
	for path in roots:
		_problem("%s 加载失败：**这个文件自己有问题（根因）**—— 多半是行尾少了一个逗号、"
			% path + "字符串里有一个没转义的 ASCII 引号、或者字段名拼错了。"
			+ "引擎在控制台打出的 Parse Error 会指出行号。")
	var cascades: Array[String] = []
	for path in failed.keys():
		if not roots.has(path):
			cascades.append(path)
	cascades.sort()
	for path in cascades:
		_problem("%s 加载失败：它引用了一个坏掉的文件，**修好上面的根因后它会自己恢复**"
			% path)


## **`.tres` / `.tscn` 字符串里的裸 ASCII 双引号**（第 35 轮把 `tools/check_tres_quotes.ps1`
## 的判据搬进来，这样跑一次 `--verify` 就能挡住这一类事故）。
##
## ── 它防的是什么（第 19 轮那个"静默吞字段"的 bug）────────────
##   `design_note = "…他说"不要改"…"` —— 解析器在**第一个内层引号**处结束字符串，
##   而**不报任何错**：后面的内容、甚至同一段里的其它属性都会被丢掉
##   （第 19 轮实测：土豆地雷与冰冻生菜的 `cost` 被吞掉，游戏报"植物数据无效"，
##   而所有检查都是绿的）。
##
##   ⚠ 它**与"缺失逗号"是同一类事故的两副面孔**（见 `_check_all_resources_load()`）：
##     一个把字段吞掉、一个让整个文件消失，都是"手改 `.tres`"最容易犯的错。
##     第 35 轮我自己又犯了一次（在樱桃炸弹的注释里写了 `"豁免行"`）——
##     当时**外部脚本**抓到了，而 `--verify` 没抓到，因此这一轮把它并了进来。
##
## 判据（与那个 PowerShell 脚本逐字一致）：
##   只看形如 `键 = "值"` 的行；值必须**同行**以引号收尾；值内部**未转义**的
##   ASCII 双引号 = 问题（`\"` 是合法的转义，不算）。
func _check_tres_quotes() -> void:
	_checks_run += 1
	var checked := 0
	for path in all_resource_paths():
		checked += 1
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			_problem("打不开：%s" % path)
			continue
		var line_number := 0
		while not file.eof_reached():
			var line := file.get_line()
			line_number += 1
			var eq := line.find(" = ")
			if eq <= 0:
				continue
			var value := line.substr(eq + 3)
			if not value.begins_with("\""):
				continue
			if value.length() < 2:
				continue
			if not value.ends_with("\""):
				_problem("%s 第 %d 行：字符串没有在**同一行**收尾（%s）"
					% [path, line_number, line.substr(0, eq)])
				continue
			var inner := value.substr(1, value.length() - 2)
			var count := 0
			var escaped := false
			for i in inner.length():
				var code := inner.unicode_at(i)
				if code == 0x5C:
					escaped = not escaped
					continue
				if code == 0x22 and not escaped:
					count += 1
				escaped = false
			if count > 0:
				_problem("%s 第 %d 行的 %s 里有 %d 个**没转义的 ASCII 双引号**："
					% [path, line_number, line.substr(0, eq), count]
					+ "解析器会在第一个内层引号处结束字符串，把后面的内容静默吞掉。"
					+ "请改成全角「」，或写成 \\\"（`tools/check_tres_quotes.ps1` 查同一件事）")
		file.close()
	if checked == 0:
		_problem("一个 .tres / .tscn 都没扫到（扫描逻辑坏了？）")


# ---------------------------------------------------------------------------
# 第 41 轮新增的两条检查
# ---------------------------------------------------------------------------

## **已经退休的字段名**不许再出现在 `.tres` 里。
##
## ── 它防的是什么 ────────────────────────────────────────────
##   第 41 轮把 `WaveData.plant_food_per_wave` 更名成 `plant_food_this_wave`
##   （业主："安全更名为"）。`.tres` 里**旧名字不会报错**：引擎只认 `@export`
##   声明的属性名，多出来的那行被**静默忽略**，于是"这一波本该带 1 个叶绿素"
##   变成"一个都不带"，而屏幕上没有任何提示 —— 正是本工程最忌讳的那类事故
##   （与 4.1 的裸引号、4.18 的漏逗号同一族）。因此把旧名字钉在这里。
##
## `RETIRED_FIELD_NAMES` 是一张"旧名字 -> 新名字"的表：以后更名时往里加一行即可。
##
## 第 43 轮（业主："FIRST safely rename resistance->defense and vulnerability->weakness"）：
## 两个字典改了名，语义不变（仍然是**减算**）。
## ⚠ 不会误伤第 43 轮新引入的**乘算**字段：`resistance_multipliers` /
##   `vulnerability_multipliers` 不以 `resistances` / `vulnerabilities` 开头。
const RETIRED_FIELD_NAMES := {
	"plant_food_per_wave": "plant_food_this_wave",
	"resistances": "defenses",
	"vulnerabilities": "weaknesses",
	# ── 第 63 轮：波次推进的时间参数**搬进了 `WavePacingData`** ──────
	# ⚠ 这一组不是"改了个名"，而是"从关卡上的平铺字段搬到了
	#   `wave_pacing` 覆盖资源里的同义字段"。因此新名字写成
	#   `wave_pacing 的 <字段名>`，提示作者要改到哪里去。
	# ⚠ `next_wave_countdown_min`（两波最小间隔）是**语义删除**，
	#   新机制里没有对应项 —— 值写"（已删除，新机制不用最小间隔）"。
	"next_wave_countdown_first_wave": "wave_pacing 的 first_wave_countdown_cs",
	"next_wave_countdown": "wave_pacing 的 next_wave_countdown_base_cs",
	"next_wave_countdown_range_max": "wave_pacing 的 next_wave_countdown_jitter_max_cs",
	"next_wave_countdown_before_flag": "wave_pacing 的 flag_wave_extra_countdown_cs",
	"next_wave_countdown_min": "（已删除，新机制不用最小间隔）",
	"next_wave_countdown_flag_hint": "wave_pacing 的 flag_wave_hint_cs",
}


func _check_retired_field_names() -> void:
	_checks_run += 1
	for path in all_resource_paths():
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var line_number := 0
		while not file.eof_reached():
			var line := file.get_line()
			line_number += 1
			var trimmed := line.strip_edges()
			for old_name in RETIRED_FIELD_NAMES.keys():
				if not trimmed.begins_with(String(old_name)):
					continue
				# 只认"这一行是一个属性赋值"的形状（`旧名字 = ...`），
				# 免得把 design_note 里提到旧名字的句子也当成问题
				var rest := trimmed.substr(String(old_name).length()).strip_edges()
				if not rest.begins_with("="):
					continue
				_problem("%s 第 %d 行还写着**已经更名**的字段 `%s` -> 请改成 `%s`"
					% [path, line_number, old_name, RETIRED_FIELD_NAMES[old_name]]
					+ "（旧名字会被引擎静默忽略，那一项于是变成缺省值）")
		file.close()


## **字体样式系统**的自检（第 41 轮；第 67 轮改成"内置字体文件"）。
##
## 查四件事：
##   ① `STYLES` 里每个样式都能解析出**字体文件链**，而且**不会掉到最后兜底**
##      （掉兜底说明"这个样式漏了某个语言的默认语言那一份"，见 `fonts.gd` 的五步顺序）；
##   ② 链上引用的**每一个字体文件都真的存在**（`res://fonts/` 里的裁剪产物）；
##   ③ `theme/default_font.tres`（`project.godot` 的 `custom_font`）与
##      `SLOTS[default][zh_CN]` **一致** —— 它是"启动第一帧"用的静态副本，
##      两处不一致会让"进游戏前后字体不一样"（而且很难查）；
##   ④ 样式清单与提示串（`STYLE_HINT`）一致（将来给数据字段做下拉框时不能缺项）。
##
## ⚠ 第 67 轮起字体是**内置文件**（`res://fonts/`），不再是系统家族名 ——
##   所以这里查的是"文件在不在"，而不是"家族名能不能被系统找到"。
func _check_font_styles() -> void:
	_checks_run += 1
	var hint_items := Fonts.STYLE_HINT.split(",", false)
	if hint_items.size() != Fonts.STYLES.size():
		_problem("字体样式清单与提示串不一致：STYLES=%s，STYLE_HINT=%s"
			% [str(Fonts.STYLES), Fonts.STYLE_HINT])
	for style in Fonts.STYLES:
		for locale in [Fonts.DEFAULT_LOCALE, "en_US", "zh_TW", "ja_JP"]:
			var files := Fonts.files_for(locale, style)
			if files.is_empty():
				_problem("字体样式「%s」在语言 %s 下解析出空字体文件链" % [String(style), locale])
			elif _same_paths(files, _default_slot_paths()) \
					and not _has_own_slots(style, locale):
				_problem("字体样式「%s」在语言 %s 下掉到了最后兜底链 —— "
					% [String(style), locale]
					+ "说明它既没有该语言的定义、也没有 `%s`（默认语言）的定义"
					% Fonts.DEFAULT_LOCALE)
			# ② 链上的每个文件都要真的在
			for path in files:
				if not ResourceLoader.exists(path):
					_problem("字体样式「%s」引用的字体文件不存在：%s\n"
						% [String(style), path]
						+ "      （跑一次 `python tools/subset_fonts.py` 重新生成）")

	# ③ theme/default_font.tres 的静态副本
	var theme_font := load("res://theme/default_font.tres")
	if theme_font == null or not (theme_font is Font):
		_problem("theme/default_font.tres 加载失败或不是字体（它是 default 样式的静态副本）")
		return
	# ⚠ 对标的是**常规字重下真正会用到的文件**（`files_for_weight`），
	#   不是"该样式的全部文件"（`files_for`）——
	#   `.tres` 是**单一字重**的静态副本，而静态字体家族有多个字重文件。
	var expected := Fonts.files_for_weight(
		Fonts.DEFAULT_LOCALE, Fonts.STYLE_DEFAULT, Fonts.WEIGHT_REGULAR)
	var actual := _font_chain_paths(theme_font as Font)
	if not _same_paths(actual, expected):
		_problem("theme/default_font.tres 的字体链与 fonts.gd 的 default@%s（常规字重）不一致：\n"
			% Fonts.DEFAULT_LOCALE
			+ "      theme = %s\n      fonts = %s\n"
			% [", ".join(actual), ", ".join(expected)]
			+ "      两者必须一致（前者是编辑器和启动第一帧用的静态副本）")
	# ③-2 **系统字体兜底槽**（第 68 轮新增）两边都要有
	#   少了它，玩家自取档案名打的生僻字会显示豆腐块而不是系统字体。
	if Fonts.has_system_fallback(Fonts.DEFAULT_LOCALE, Fonts.STYLE_DEFAULT) \
			and not _font_chain_has_system_font(theme_font as Font):
		_problem("theme/default_font.tres 的字体链**缺少系统字体兜底**"
			+ "（default 样式在 fonts.gd 里配了兜底槽，静态副本却没有）—— "
			+ "启动第一帧时生僻字会显示豆腐块")


## 两串路径是不是同一串（顺序也要一样）
func _same_paths(a: PackedStringArray, b: PackedStringArray) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


## 一个字体资源实际引用了哪些**字体文件**（顺着 `base_font` 与 `fallbacks` 往下走）。
##
## ⚠ `FontVariation.base_font` 指向真正的 `FontFile`；`Font.fallbacks` 是回退链。
## ⚠ **只收 `res://fonts/` 下的** —— 系统字体兜底资源（`res://theme/system_font_fallback.tres`）
##   不是内置字体文件，单独用 `_font_chain_has_system_font()` 查。
func _font_chain_paths(font: Font) -> PackedStringArray:
	var out := PackedStringArray()
	_collect_font_paths(font, out)
	return out


func _collect_font_paths(font: Font, out: PackedStringArray) -> void:
	if font == null:
		return
	# ⚠ 字体文件有两种挂法：① 当 `base_font`（通常包一层 `FontVariation`）
	#   ② 直接当 `fallbacks` 里的元素。两种都要认。
	var path := font.resource_path
	if path.begins_with("res://fonts/") and not out.has(path):
		out.append(path)
	var base: Variant = font.get("base_font")
	if base is Font:
		_collect_font_paths(base as Font, out)
	var fallbacks: Variant = font.get("fallbacks")
	if fallbacks is Array:
		for fb in (fallbacks as Array):
			if fb is Font:
				_collect_font_paths(fb as Font, out)


## 这个字体链里**有没有系统字体兜底**（`SystemFont` 资源）。
func _font_chain_has_system_font(font: Font) -> bool:
	if font == null:
		return false
	if font is SystemFont:
		return true
	var fallbacks: Variant = font.get("fallbacks")
	if fallbacks is Array:
		for fb in (fallbacks as Array):
			if fb is Font and _font_chain_has_system_font(fb as Font):
				return true
	return false


## default 样式的兜底链（用来判断"是不是掉到了兜底"）。
func _default_slot_paths() -> PackedStringArray:
	return Fonts.files_for(Fonts.DEFAULT_LOCALE, Fonts.STYLE_DEFAULT)


## 这个样式在查找顺序里**真的有自己的定义**吗（用于区分"命中兜底"与"恰好相同"）
func _has_own_slots(style: StringName, locale: String) -> bool:
	var table: Dictionary = Fonts.SLOTS.get(style, {})
	if table.has(locale) or table.has("*") or table.has(Fonts.DEFAULT_LOCALE):
		return true
	var short := locale.split("_")[0]
	for key in table.keys():
		if String(key).split("_")[0] == short:
			return true
	return false



# ---------------------------------------------------------------------------
# 内容注册表 / 显示顺序 / 标签（第 44 轮新增）
# ---------------------------------------------------------------------------

## **内容注册表自检**：在册内容、显示顺序表、以及扫描过程中攒下的问题。
##
## ── 为什么必须查（这一轮最容易踩的三件事）─────────────────────
##   1. `data/content_order.tres` 里写了一个**不存在**的 id（多半是拼错）—— 它会被
##      静默忽略，而「顺序没变」这件事在屏幕上看不出来；
##   2. 在册内容**没有登记**在顺序表里 —— 它会被追加到末尾（不会消失），但设计者的
##      顺序意图落空了。这是**警告**（业主的文化是「能跑就先跑」）；
##   3. 注册表自己的扫描问题（目录不存在 / 某个 `.tres` 加载失败 / 名单里认不出的项）。
func _check_content_registry() -> void:
	_checks_run += 1
	for message in ContentRegistry.scan_problems():
		_problem("内容注册表：%s" % message)
	var planted := {}
	for plant in ContentRegistry.plants():
		planted[String(_id_of(plant))] = true
	var zombied := {}
	for zombie in ContentRegistry.zombies():
		zombied[String(_id_of(zombie))] = true
	if planted.is_empty():
		_problem("内容注册表：data/plants 里一株植物都没有（选卡界面会是空的）")
	if zombied.is_empty():
		_problem("内容注册表：data/zombies 里一只僵尸都没有（这一关不会有敌人）")
	_check_order_list(ContentOrder.plant_ids_in_order(), planted, "plant_order", "植物")
	_check_order_list(ContentOrder.zombie_ids_in_order(), zombied, "zombie_order", "僵尸")
	_check_order_duplicates(ContentOrder.plant_ids_in_order(), "plant_order")
	_check_order_duplicates(ContentOrder.zombie_ids_in_order(), "zombie_order")


## 顺序表里每一项都必须在册；在册内容最好都登记过
func _check_order_list(order: Array, registered: Dictionary, list_name: String,
		what: String) -> void:
	var seen := {}
	for entry in order:
		var id_text := String(entry)
		if not registered.has(id_text):
			_problem("%s：%s 里的「%s」不在 data/%s 里（拼错了？）"
				% [ContentOrder.DEFAULT_PATH, list_name, id_text,
					"plants" if what == "植物" else "zombies"])
		seen[id_text] = true
	var missing: Array = []
	for id_text in registered.keys():
		if not seen.has(id_text):
			missing.append(id_text)
	missing.sort()
	if not missing.is_empty():
		_warn("%s：%s 有 %d 项没有登记（会被追加到显示顺序的末尾）：%s"
			% [ContentOrder.DEFAULT_PATH, list_name, missing.size(),
				", ".join(PackedStringArray(missing))])


## 顺序表里的重复项（同一个 id 写两遍时，第二处完全不生效）
func _check_order_duplicates(order: Array, list_name: String) -> void:
	var seen := {}
	for entry in order:
		var id_text := String(entry)
		if seen.has(id_text):
			_problem("%s：%s 里的「%s」写了不止一次（后一处不会生效）"
				% [ContentOrder.DEFAULT_PATH, list_name, id_text])
		seen[id_text] = true


## **标签自检**（第 44 轮）：重复元素 = 问题；未预定义的自定义标签 = **警告**。
##
## 业主的规格：*「标签是一个不允许重复元素的无序集合」*、
## *「也允许自定义标签（使用未被预定义的标签时只提出警告，不阻碍游戏进行）」*。
## 因此这两条的严重程度**不一样**，本函数把它们分开报。
##
## `plant` 为 true 时还会提醒「植物分工标签不该出现在僵尸身上」（同样是警告：
## 标签不参与任何游戏规则，写错了只是分类信息不准）。
func _check_tags(entity: Resource, where: String, plant: bool) -> void:
	if Tags.has_duplicates(entity.tags):
		_problem("%s：tags 里有重复元素（标签是无序集合）：%s"
			% [where, Tags.describe(entity.tags)])
	var unknown := Tags.unknown(entity.tags)
	if not unknown.is_empty():
		_warn("%s：用了未预定义的标签 %s（允许，但建议先加进 core/tags.gd 的 ALL）"
			% [where, Tags.describe(unknown)])
	if not plant:
		var roles: Array[StringName] = []
		for token in entity.tag_tokens():
			if Tags.ROLE_TAGS.has(token):
				roles.append(token)
		if not roles.is_empty():
			_warn("%s：僵尸身上出现了「植物分工」标签 %s（那五个标签是植物的分工）"
				% [where, Tags.describe(roles)])

# ---------------------------------------------------------------------------
# 融合配方（第 45 轮新增）
# ---------------------------------------------------------------------------

## **融合配方的自检**。
##
## ── 为什么必须查 ────────────────────────────────────────────
##   融合的整条链路是**数据驱动**的：`.tres` 里写三个 id，运行时由
##   `core/fusion.gd` 解析成 `PlantData`。下面这几类错误**全都不会报运行时错误**：
##     · 字段名写错 / 沿用第 41 轮的旧写法（`plant_a = ExtResource(...)`）
##       -> 引擎**静默忽略**那一行，配方永远不命中；
##     · id 拼错（`peashoter`）-> 产物解析不出来，玩家只看到"融合种不出来"；
##     · 同一对原料有多条**启用中**的配方 -> 现在按"不能融合"处理（返回 null），
##       而屏幕上没有任何提示（甲方第 45 轮：「目前先不做」那个配置功能）。
##   因此这里逐条查：类型、三个 id 都在册、`matches()` 真的无序、文件名 = 产物 id、
##   `design_note` 写了没有、同一对原料没有重复启用，并且**真的调一次运行时唯一入口**
##   `Fusion.result_for()`，核对它返回的产物就是数据里写的那个。
##
## ⚠ 检查对象是 `Fusion.all_recipes()`（**含停用的配方**）：停用只是"运行时不用"，
##   数据本身仍然必须自洽 —— 否则将来一启用就是暗雷。
func _check_fusion_recipes() -> void:
	_checks_run += 1
	# 先丢掉缓存重新扫：自检必须读**磁盘上的最新数据**
	Fusion.reload()
	var recipes: Array = Fusion.all_recipes()
	for message in Fusion.problems():
		_problem("融合配方：%s" % message)
	if DirAccess.open(Fusion.RECIPE_DIR) == null:
		_problem("目录不存在：%s（融合系统一条配方都扫不到）" % Fusion.RECIPE_DIR)
		return
	if recipes.is_empty():
		_problem("%s 里没有任何 .tres（融合系统一条配方都没有）" % Fusion.RECIPE_DIR)
		return
	# 先数一遍"每对原料有几条启用中的配方"：
	#   · 重复启用 = 警告（运行时按设计返回 null，不能误报成问题）；
	#   · 恰好一条时才做"数据 -> 运行时"的端到端核对。
	var pair_counts := {}
	var typed: Array = []
	for recipe in recipes:
		if recipe.get_script() != Fusion.Recipe:
			continue
		typed.append(recipe)
		if not bool(recipe.enabled):
			continue
		var key: String = recipe.recipe_pair_key()
		if key == "":
			continue
		pair_counts[key] = int(pair_counts.get(key, 0)) + 1
	var warned_pairs := {}
	for recipe in typed:
		_check_fusion_recipe(recipe, pair_counts)
	for key in pair_counts.keys():
		if int(pair_counts[key]) <= 1 or warned_pairs.has(key):
			continue
		warned_pairs[key] = true
		_warn("融合配方：同一对原料（%s）有 %d 条**启用中**的配方 —— "
			% [String(key).replace("|", " + "), int(pair_counts[key])]
			+ "现在运行时按「不能融合」处理（`core/fusion.gd::result_for()` 返回 null）；"
			+ "请先只启用一条（图鉴里配置启用哪种植物的功能还没做，见设计文档 14.4 第 24 项）")


## 一条融合配方的逐项检查（`pair_counts` = 无序对 -> 启用中的配方条数）
func _check_fusion_recipe(recipe: Resource, pair_counts: Dictionary) -> void:
	var path := String(recipe.resource_path)
	var where := "融合配方 %s" % path
	if recipe.get_script() != Fusion.Recipe:
		_problem("%s：脚本不是 res://core/data/fusion_recipe.gd（数据类不对，运行时会整个忽略）"
			% where)
		return
	var a_id := String(recipe.plant_a_id)
	var b_id := String(recipe.plant_b_id)
	var result_id := String(recipe.result_id)
	if a_id == "" or b_id == "" or result_id == "":
		# 「配方不完整」已经由 `Fusion.problems()` 报过一条（同一个根因不报两遍）
		return
	for id_text in [a_id, b_id, result_id]:
		if ContentRegistry.plant_by_id(id_text) == null:
			_problem("%s：id「%s」不在 data/plants 里（拼错了？三个字段都必须是在册植物）"
				% [where, id_text])
	# 5.1 第 1 条：**配方无序**，正向与逆向必须等价
	if not recipe.matches(StringName(a_id), StringName(b_id)) \
			or not recipe.matches(StringName(b_id), StringName(a_id)):
		_problem("%s：matches() 不满足「配方无序、正向与逆向等价」" % where)
	# 命名约定（2.1）：文件名 = 产物 id
	if path.get_file().get_basename() != result_id:
		_warn("%s：文件名与产物 id（%s）不一致（约定：融合配方文件名 = 产物 id）"
			% [where, result_id])
	if String(recipe.design_note).strip_edges() == "":
		_warn("%s：没有 design_note（建议写清这条配方为什么存在）" % where)
	var key: String = recipe.recipe_pair_key()
	if key == "" or not bool(recipe.enabled) or int(pair_counts.get(key, 0)) != 1:
		return
	# 端到端：真的调一次运行时唯一入口，确认"数据里写的产物"就是"实际会种出来的"
	var got: Resource = Fusion.result_for(recipe.plant_a_id, recipe.plant_b_id)
	var got_id := String(got.id) if got != null else ""
	if got_id != result_id:
		_problem("%s：Fusion.result_for(%s, %s) 返回的产物是「%s」，"
			% [where, a_id, b_id, got_id] + "与数据里写的 result_id「%s」不一致" % result_id)


# ---------------------------------------------------------------------------
# 图鉴（第 53 轮）
# ---------------------------------------------------------------------------

## **图鉴自检**：`data/almanac/` 的条目、故事键、以及 `core/almanac.gd` 的四类模型。
##
## ── 它防的是什么（都是"运行时不会报错"的那一类）────────────────
##   1. 图鉴条目少写一个键 -> 界面显示兜底文案 / 干脆是空白，玩家看不出是数据缺了；
##   2. `kind` 写错 / id 重复 -> 注册表会忽略整条，图鉴里静默少一个条目；
##   3. 植物 / 僵尸的 `story_key` 指向一条不存在的译文 -> 「故事」页签永远是
##      「暂无故事」，而 `tr()` 不报错；
##   4. 大类 / 页签的名字键缺失 -> 屏幕上出现 `ui.almanac.tab.plants.ordinary` 这种键名。
##
## ⚠ 与所有其它检查一样：**读 CSV 源文件**验键（`translations` 参数），
##   不读 `TranslationServer` —— 后者依赖 `.translation` 是否已经导入过。
func _check_almanac(translations: Dictionary) -> void:
	_checks_run += 1
	# 先丢掉缓存重新扫：自检必须读磁盘上的最新数据
	AlmanacRegistry.reload()
	for message in AlmanacRegistry.problems():
		_problem("图鉴：%s" % message)
	var entries: Array = AlmanacRegistry.entries()
	if entries.is_empty():
		_problem("图鉴：%s 里没有任何 .tres（「场景 / 增益」两页会是空的）"
			% AlmanacRegistry.DIR)
	# ── 1) 场景 / 增益条目：四个文本键 + 图标数据 ──────────────
	for entry in entries:
		var where := "图鉴条目 %s（%s）" % [String(entry.id), String(entry.resource_path)]
		if String(entry.id).strip_edges() == "":
			_problem("%s：没有写 id" % where)
		if not AlmanacEntry.is_valid_kind(entry.kind):
			_problem("%s：kind = %s 不在清单里（%s）"
				% [where, str(entry.kind), AlmanacEntry.KIND_HINT])
		# 名字必填；简介 / 详细必填（详情页的页签就是这两个键）
		_require_key(translations, String(entry.name_key), "%s 的名字" % where)
		_require_key(translations, String(entry.brief_key), "%s 的简介" % where)
		_require_key(translations, String(entry.detail_key), "%s 的详细" % where)
		# 故事：场景必须有（详情页有「故事」页签）；增益**没有**故事页签
		if bool(entry.is_perk()):
			if String(entry.story_key) != "":
				_warn("%s：增益没有「故事」页签，story_key「%s」不会被显示"
					% [where, String(entry.story_key)])
		else:
			if String(entry.story_key) == "":
				_warn("%s：场景条目没有故事（详情页的「故事」页签会显示兜底文案）"
					% where)
			else:
				_require_key(translations, String(entry.story_key), "%s 的故事" % where)
		if entry.icon_size.x <= 0.0 or entry.icon_size.y <= 0.0:
			_problem("%s：icon_size = %s（占位图形会画不出来）"
				% [where, str(entry.icon_size)])
		if int(entry.display_order) < 0:
			_warn("%s：display_order = %d（负数会排到同类条目的最前面）"
				% [where, int(entry.display_order)])
	# ── 2) 植物 / 僵尸的故事键 ─────────────────────────────────
	for plant in ContentRegistry.plants():
		_check_entity_story(plant, "植物", translations)
	for zombie in ContentRegistry.zombies():
		_check_entity_story(zombie, "僵尸", translations)
	# ── 3) 四类模型：页签名 / 每个大类至少有一个可显示条目 ─────
	for category in Almanac.CATEGORIES:
		_require_key(translations, Almanac.category_name_key(category),
			"图鉴大类 %s 的名字" % String(category))
		var tabs: Array = Almanac.tabs(category)
		if tabs.is_empty():
			_problem("图鉴：大类 %s 一个标签页都没有（界面会是空白）" % String(category))
			continue
		var total := 0
		for tab in tabs:
			_require_key(translations, String(tab["name_key"]),
				"图鉴大类 %s 的页签 %s" % [String(category), String(tab["id"])])
			total += (tab["entries"] as Array).size()
		if total == 0:
			_problem("图鉴：大类 %s 一个条目都没有" % String(category))
	# 详情页的四个页签名（植物 / 僵尸用全部四个；场景三个；增益两个）
	for tab_id in [Almanac.DETAIL_BRIEF, Almanac.DETAIL_DETAIL, Almanac.DETAIL_FUSION,
			Almanac.DETAIL_STORY]:
		_require_key(translations, Almanac.detail_tab_name_key(tab_id),
			"图鉴详情页签 %s" % String(tab_id))
	# 「详细」数值表的行标签（它们不经 `tr("字面量")`，代码扫描看不到，见 Almanac 的清单）
	for label_key in Almanac.DETAIL_LABEL_KEYS:
		_require_key(translations, label_key, "图鉴数值表的行标签")
	# ── 第 70 轮：「简介」页那些键（行标题 + 值格式 + 伤害等级）────
	#   同样不经 `tr("字面量")` ⇒ 代码扫描抓不到，必须逐条核对。
	for label_key in Almanac.BRIEF_LABEL_KEYS:
		_require_key(translations, label_key, "图鉴简介页的行标签 / 值格式")
	# ── 第 70 轮：**特性**的翻译键必须真的存在 ──────────────────
	#   特性是**翻译键数组**（`almanac_features`）⇒ 键缺了那条特性就不显示。
	#   这里逐条核对：**缺一个键就报一次**（好定位）。
	for entry in _all_almanac_entries():
		var features: Array = []
		if entry.has_method("almanac_feature_list"):
			features = entry.almanac_feature_list()
		for key in features:
			_require_key(translations, String(key),
				"条目 %s 的特性" % String(entry.id))
	# ── 第 70 轮：**简介条目的行标题键**也要存在 ────────────────
	#   `almanac_brief` 的键是**属性名**（不是翻译键）——
	#   属性名到标题键的映射在 `Almanac.ATTR_TITLE_KEYS` 里。
	for entry in _all_almanac_entries():
		if not entry.has_method("almanac_brief_map"):
			continue
		var brief: Dictionary = entry.almanac_brief_map()
		for raw_key in brief.keys():
			var key := String(raw_key)
			if key.begins_with(Almanac.ATTR_KEY_PREFIX):
				# `key:<翻译键>` —— 自定义标题 ⇒ 那个键必须有译文。
				_require_key(translations, key.substr(Almanac.ATTR_KEY_PREFIX.length()),
					"条目 %s 的自定义标题" % String(entry.id))
				continue
			if key.begins_with(Almanac.ATTR_FAKE_PREFIX):
				# `fake_<属性名>` —— 假属性 ⇒ 标题键是 `ui.almanac.attr.fake_<属性名>`。
				_require_key(translations, Almanac.ATTR_FAKE_TITLE_PREFIX + key,
					"条目 %s 的假属性标题" % String(entry.id))
				continue
			if not Almanac.ATTR_TITLE_KEYS.has(key):
				_problem("条目 %s 的简介行「%s」不是已知的属性名"
					% [String(entry.id), key])
	# 图鉴的「详细」会显示标签名 -> `core/tags.gd` 的显示名键必须真的写了译文
	# （在这些键出现之前，标签以前从不出现在玩家界面上，因此这是第 53 轮新增的要求）
	for token in Tags.ALL:
		_require_key(translations, String(Tags.NAME_KEYS.get(token, "")),
			"标签 %s 的显示名" % String(token))
	# ── 第 69 轮：**「页签列不列出来」与「现在能不能看」是两件事** ──────
	#   植物：**永远**列出 4 个（融合没解锁时那个页签照样在，只是点不动）；
	#   僵尸 / 场景：**永远不列**「融合」（融合只与植物有关）。
	if Almanac.detail_tabs(Almanac.CATEGORY_PLANTS).size() != 4:
		_problem("图鉴：植物详情页应有 4 个页签（简介 / 详细 / 融合 / 故事）")
	if Almanac.detail_tabs(Almanac.CATEGORY_ZOMBIES).size() != 3:
		_problem("图鉴：僵尸详情页应有 3 个页签（简介 / 详细 / 故事 —— 没有融合）")
	if Almanac.detail_tabs(Almanac.CATEGORY_SCENES).size() != 3:
		_problem("图鉴：场景详情页应有 3 个页签（简介 / 详细 / 故事）")
	if Almanac.detail_tabs(Almanac.CATEGORY_PERKS).size() != 2:
		_problem("图鉴：增益详情页应有 2 个页签（简介 / 详细）")
	# 融合页签**永远**在植物的页签里（哪怕没解锁），但**点不动**。
	if not _has_detail_tab(Almanac.detail_tabs(Almanac.CATEGORY_PLANTS), Almanac.DETAIL_FUSION):
		_problem("图鉴：植物详情页应当**永远**列出「融合」页签（没解锁时置灰、点不动）")
	if _has_detail_tab(Almanac.detail_tabs(Almanac.CATEGORY_ZOMBIES), Almanac.DETAIL_FUSION):
		_problem("图鉴：僵尸详情页**不该**有「融合」页签")
	if _has_detail_tab(Almanac.detail_tabs(Almanac.CATEGORY_SCENES), Almanac.DETAIL_FUSION):
		_problem("图鉴：场景详情页**不该**有「融合」页签")
	# 「能不能看」由 `detail_tab_locked()` 回答，与"列不列"分开。
	# ⚠ 这个函数**返回 true = 锁住了**。
	if Almanac.detail_tab_locked(Almanac.CATEGORY_PLANTS, Almanac.DETAIL_FUSION, null):
		_problem("图鉴：没有档案时（= 全部解锁）「融合」页签不该是锁住的")
	if Almanac.detail_tab_locked(Almanac.CATEGORY_PLANTS, Almanac.DETAIL_BRIEF, null):
		_problem("图鉴：「简介」页签永远不该是锁住的")
	if Almanac.detail_tab_locked(Almanac.CATEGORY_ZOMBIES, Almanac.DETAIL_FUSION, null):
		_problem("图鉴：僵尸的「融合」页签（根本不列）不该报成锁住")
	_require_key(translations, "ui.almanac.fusion_locked_hint",
		"「融合」页签没解锁时的提示")
	# ── 4) 数值表 / 融合 / BOSS 分组的行为──端到端抽查 ──────────
	var peashooter: Resource = ContentRegistry.plant_by_id("peashooter")
	if peashooter == null:
		_problem("图鉴：在册植物里没有 peashooter（数值表抽查没法跑）")
	elif Almanac.entry_detail_rows(Almanac.CATEGORY_PLANTS, peashooter).size() < 4:
		_problem("图鉴：豌豆射手的「详细」数值表少于 4 行（数据字段读不到？）")
	var zombie: Resource = ContentRegistry.zombie_by_id("zombie")
	if zombie == null:
		_problem("图鉴：在册僵尸里没有 zombie（数值表抽查没法跑）")
	elif Almanac.entry_detail_rows(Almanac.CATEGORY_ZOMBIES, zombie).size() < 4:
		_problem("图鉴：普通僵尸的「详细」数值表少于 4 行")
	var repeater: Resource = ContentRegistry.plant_by_id("repeater")
	if repeater != null:
		var found_result := false
		for item in Almanac.fusion_entries(repeater):
			if String(item["role"]) == "result":
				found_result = true
		if not found_result:
			_problem("图鉴：双发射手的「融合」页签找不到任何「作为产物」的配方"
				+ "（data/fusion_recipes/repeater.tres 还在吗？）")
	# BOSS 页签现在允许为空（业主："BOSS 暂无，但之后会加"），但**非 BOSS 的僵尸
	# 必须都落在「常规僵尸」里**，否则它们会从图鉴里消失。
	for boss_tab in Almanac.tabs(Almanac.CATEGORY_ZOMBIES):
		if boss_tab["id"] != Almanac.TAB_ZOMBIE_BOSS:
			continue
		var regular_total := 0
		for regular_tab in Almanac.tabs(Almanac.CATEGORY_ZOMBIES):
			if regular_tab["id"] == Almanac.TAB_ZOMBIE_REGULAR:
				regular_total = (regular_tab["entries"] as Array).size()
		var boss_total := (boss_tab["entries"] as Array).size()
		if regular_total + boss_total != ContentRegistry.zombies().size():
			_problem("图鉴：僵尸分组总数（常规 %d + BOSS %d）≠ 在册僵尸数 %d"
				% [regular_total, boss_total, ContentRegistry.zombies().size()])


## 一份植物 / 僵尸数据的**故事键**：写了就必须能在 CSV 里找到。
## 没写只警告（图鉴会显示「暂无故事」，业主允许这样）。
func _check_entity_story(entity: Resource, what: String, translations: Dictionary) -> void:
	var where := "%s %s" % [what, _id_of(entity)]
	if String(entity.story_key) == "":
		_warn("%s：没有 story_key（图鉴的「故事」页签会显示兜底文案）" % where)
		return
	_require_key(translations, String(entity.story_key), "%s 的故事" % where)


# ---------------------------------------------------------------------------
# 报告
# ---------------------------------------------------------------------------

func _problem(message: String) -> void:
	_problems.append(message)


## 记一条**警告**（不影响退出码；见 `_warnings` 的说明）
func _warn(message: String) -> void:
	_warnings.append(message)


func _report() -> int:
	_report_warnings()
	if _problems.is_empty():
		print("[verify] OK —— %d 项检查全部通过（数据与接线）%s"
			% [_checks_run, "" if _warnings.is_empty() else "，另有 %d 条警告"
				% _warnings.size()])
		return 0
	print("[verify] 发现 %d 个问题（跑了 %d 项检查）：" % [_problems.size(), _checks_run])
	for i in _problems.size():
		print("  %2d) %s" % [i + 1, _problems[i]])
	print("[verify] 数据自检失败。")
	return _problems.size()


## 打印所有警告（排在问题之前：警告往往是问题的前兆）
func _report_warnings() -> void:
	if _warnings.is_empty():
		return
	print("[verify] %d 条警告（不阻碍运行，但建议处理）：" % _warnings.size())
	for i in _warnings.size():
		print("  w%d) %s" % [i + 1, _warnings[i]])


func _id_of(res: Resource) -> String:
	if res == null:
		return "?"
	if "id" in res:
		return String(res.id)
	return res.resource_path
