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
const EntityStatus = preload("res://core/entity_status.gd")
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

## 玩家可见文案要走国际化（11.1）。数据里的名字键都在这一列。
const STRINGS_CSV := "res://translations/strings.csv"

var _problems: Array[String] = []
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
		_check_bullet(bullet)
	for plant in plants:
		_check_plant(plant, translations)
	for zombie in zombies:
		_check_zombie(zombie, armors)
	for armor in armors:
		_check_armor(armor)
	_check_bullet_ids(bullets)
	_check_levels(plants)
	_check_translations(translations)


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
		if not ResourceLoader.exists(path):
			_problem("%s 无法加载（ResourceLoader.exists 为 false）" % path)
			continue
		var res := load(path)
		if res == null:
			_problem("%s 加载结果为 null" % path)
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
	if plant.cost <= 0:
		_problem("%s：cost = %d（<= 0 会被种植规则判为"
			% [where, plant.cost] + "「植物数据无效」，无法种植）")
	if plant.name_key == "":
		_problem("%s：没有 name_key" % where)
	elif not translations.has(plant.name_key):
		_problem("%s：name_key「%s」不在 %s 里" % [where, plant.name_key, STRINGS_CSV])
	if plant.health <= 0:
		_problem("%s：health = %d" % [where, plant.health])
	if plant.box_size().x <= 0.0 or plant.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(plant.box_size())])
	if plant.cooldown_cs < 0:
		_problem("%s：cooldown_cs = %d" % [where, plant.cooldown_cs])
	if plant.cooldown_initial_progress < 0.0 or plant.cooldown_initial_progress > 1.0:
		_problem("%s：cooldown_initial_progress = %.2f（应在 0~1）"
			% [where, plant.cooldown_initial_progress])
	# 植物分层（第 27 轮）：序号必须在清单里（0 外壳 / 1 悬浮 / 2 主要 / 3 底座）。
	# 这一条防的是"`.tres` 里手写了一个不存在的层名"——那会让它既不算任何一层、
	# 又悄悄落进"读不到就按 MAIN 处理"的兜底路径。
	if not PlantLayers.is_valid(plant.plant_layer):
		_problem("%s：plant_layer = %s 不在清单里（shell / suspended / main / base）"
			% [where, str(plant.plant_layer)])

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

	# 矛盾组合：没配武装却要求"准备好才亡语"
	if plant.deathrattle_requires_ready and not plant.has_arming():
		_problem("%s：deathrattle_requires_ready = true 但没有 activation_delay_cs"
			% where + "（它永远准备不好，亡语永远不会触发）")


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


func _check_bullet(bullet: Resource) -> void:
	var where := "子弹 %s" % _id_of(bullet)
	if bullet.name_key == "":
		_problem("%s：没有 name_key" % where)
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
	if bullet.box_size().x <= 0.0 or bullet.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(bullet.box_size())])
	for effect in bullet.on_hit_effects:
		var effect_type := str(effect.get("type", ""))
		if effect_type == "status":
			var condition = effect.get("condition", &"")
			if not EntityStatus.ALL.has(condition):
				_problem("%s：命中效应给了未知状态「%s」" % [where, str(condition)])
			if int(effect.get("duration_cs", 0)) <= 0:
				_problem("%s：命中效应的状态持续时间 <= 0（等于什么都不做）" % where)
		elif effect_type == "explosion":
			_check_explosion(effect, "%s 的命中效应" % where)
		else:
			_problem("%s：命中效应类型「%s」不认识（只有 status / explosion）"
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


func _check_zombie(zombie: Resource, armors: Array) -> void:
	var where := "僵尸 %s" % _id_of(zombie)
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


func _check_armor(armor: Resource) -> void:
	var where := "防具 %s" % _id_of(armor)
	if armor.health <= 0:
		_problem("%s：health = %d" % [where, armor.health])
	if armor.name_key == "":
		_problem("%s：没有 name_key" % where)
	if not ArmorData.is_valid_slot(armor.slot):
		_problem("%s：slot = %s 不在 helmet/shield/special 里" % [where, str(armor.slot)])
	if not ArmorData.is_valid_guard(armor.guard_direction):
		_problem("%s：guard_direction = %s 不在 none/left/right/top/all 里"
			% [where, str(armor.guard_direction)])
	if armor.box_size().x <= 0.0 or armor.box_size().y <= 0.0:
		_problem("%s：体型非法 %s" % [where, str(armor.box_size())])


## ⚠ 第 28 轮删除：分类与防护方向的判据搬到了 `ArmorData.is_valid_slot/is_valid_guard`
##   （数据类自己知道清单长什么样，自检不必再抄一遍 0~2 这种数字）。


## 关卡引用的植物必须真的能用（第 19 轮那个 bug 的症状正是"关卡里有 cost<=0 的植物"）
func _check_levels(plants: Array) -> void:
	_checks_run += 1
	var dir := DirAccess.open("res://data/levels")
	if dir == null:
		_problem("目录不存在：res://data/levels")
		return
	var by_id := {}
	for plant in plants:
		by_id[String(_id_of(plant))] = plant
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var path := "res://data/levels/" + file_name
		var level := load(path)
		if level == null:
			_problem("%s 加载结果为 null" % path)
			continue
		if level.available_plants.is_empty():
			_problem("%s：available_plants 是空的（卡槽里一张卡都没有）" % path)
		for plant in level.available_plants:
			if plant == null:
				_problem("%s：available_plants 里有一项是 null" % path)
				continue
			var id_text := String(_id_of(plant))
			if not by_id.has(id_text):
				_problem("%s：引用的植物「%s」不在 data/plants 里" % [path, id_text])
			if plant.cost <= 0:
				_problem("%s：植物「%s」的 cost <= 0，游戏里会报「植物数据无效」"
					% [path, id_text])


## 检查一组效应的爆炸参数（`core/effects.gd` 的约定）
func _check_explosion(effect: Dictionary, where: String) -> void:
	if str(effect.get("type", "")) != "explosion":
		_problem("%s：效应类型必须是 explosion，实际是「%s」"
			% [where, str(effect.get("type", ""))])
		return
	# 第 28 轮起形状与中心都写字符串记号（旧的序号仍然认，因此这里先"认不认得"再"合不合法"）
	if not Effects.is_valid_shape(effect.get("shape", Effects.SHAPE_RECTANGLE)):
		_problem("%s：shape = %s 不是 rectangle 也不是 circle"
			% [where, str(effect.get("shape"))])
		return
	var shape := Effects.normalize_shape(effect.get("shape", Effects.SHAPE_RECTANGLE))
	if not Effects.is_valid_center(effect.get("center", Effects.CENTER_CELL)):
		_problem("%s：center = %s 不是「所在格 cell」也不是「实体 creature」"
			% [where, str(effect.get("center"))])
	if shape == Effects.SHAPE_CIRCLE:
		if float(effect.get("radius_px", 0.0)) <= 0.0:
			_problem("%s：圆形爆炸的半径 <= 0（炸不到任何东西）" % where)
	else:
		if float(effect.get("width_px", 0.0)) <= 0.0 or float(effect.get("height_px", 0.0)) <= 0.0:
			_problem("%s：矩形爆炸的宽或高 <= 0（炸不到任何东西）" % where)
	var damage := int(effect.get("damage", 0))
	if damage < 0:
		_problem("%s：爆炸伤害为负 %d" % [where, damage])
	if damage > 0 and not DamageTypes.is_known(effect.get("damage_type", &"")):
		_problem("%s：爆炸的伤害类型「%s」不在 14 种清单里"
			% [where, str(effect.get("damage_type", &""))])
	for entry in effect.get("statuses", []):
		var condition = entry.get("condition", &"")
		if not EntityStatus.ALL.has(condition):
			_problem("%s：爆炸给了未知状态「%s」" % [where, str(condition)])
		if int(entry.get("duration_cs", 0)) <= 0:
			_problem("%s：爆炸的状态持续时间 <= 0" % where)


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
	for condition in EntityStatus.ALL:
		_require_key(translations, EntityStatus.name_key(condition),
			"状态 %s" % String(condition))
	for form in AttackForm.ALL:
		_require_key(translations, AttackForm.name_key(form),
			"攻击形态 %s" % AttackForm.describe(form))
	for token in BulletData.ON_HIT_TOKENS:
		_require_key(translations, "ui.bullet.on_hit.%s" % String(token),
			"子弹命中行为 %s" % String(token))


func _require_key(translations: Dictionary, key: String, what: String) -> void:
	if key == "":
		_problem("%s：清单类名字键为空" % what)
		return
	if not translations.has(key):
		_problem("%s：翻译键「%s」不在 %s 里" % [what, key, STRINGS_CSV])


# ---------------------------------------------------------------------------
# 报告
# ---------------------------------------------------------------------------

func _problem(message: String) -> void:
	_problems.append(message)


func _report() -> int:
	if _problems.is_empty():
		print("[verify] OK —— %d 项检查全部通过（数据与接线）" % _checks_run)
		return 0
	print("[verify] 发现 %d 个问题（跑了 %d 项检查）：" % [_problems.size(), _checks_run])
	for i in _problems.size():
		print("  %2d) %s" % [i + 1, _problems[i]])
	print("[verify] 数据自检失败。")
	return _problems.size()


func _id_of(res: Resource) -> String:
	if res == null:
		return "?"
	if "id" in res:
		return String(res.id)
	return res.resource_path
