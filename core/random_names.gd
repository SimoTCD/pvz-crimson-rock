extends RefCounted

## **随机档案名生成器**（第 55 轮新增）。
##
## ── 业主第 55 轮的规格（原文）────────────────────────────────
##   *"在确认和取消按钮旁边放一个骰子按钮（显示骰子emoji，行为是随机生成一个名称：
##    随机名称是在两个列表里各随机抽一个单词并拼在一起，第一个列表是随机形容词，
##    第二个列表是随机名词。它用来生成一些类似于"开朗的向日葵"这样的随机名称。
##    随机生成名称时，如果生成的名称和现有某个档案的名称重复，那就在名称后面加
##    " (%d)"，例如" (2)"，来避免重名。"*
##
## ── 为什么只有中文表 ───────────────────────────────────────
##   档案名上限 12 字符（`PlayerProfile.MAX_NAME_LENGTH`）。中文名"开朗的向日葵"
##   只有 6 字符，而等义的英文 "Cheerful Sunflower" 有 18 字符 —— 会被静默截断。
##   因此本文件只维护中文两张表；将来若要支持英文，做法是**换两张更短的英文表**
##   （而不是把中文表翻成长英文），否则 `sanitize_name()` 会把它切烂。
##
## ── 去重规则（`unique_name()`）──────────────────────────────
##   传入"已被占用的名字清单"与一个候选名：没被占用就原样返回；否则依次追加
##   `" (2)"`、`" (3)"`…… 直到没人用。**调用方负责传全量名单**（本函数不读存档）。
##
## 实现约定：不使用 class_name，一律通过
##   const RandomNames = preload("res://core/random_names.gd")
## 引用。

## 随机形容词（第一个列表）
const ADJECTIVES: Array[String] = [
	"开朗", "安静", "勇敢", "温柔", "倔强", "慵懒", "机灵",
	"呆萌", "傲娇", "迷糊", "阳光", "高冷", "热情", "淡定",
	"霸气", "可爱", "神秘", "固执", "洒脱", "单纯", "敏锐",
	"勤奋", "坦率", "认真", "害羞", "潇洒", "顽皮", "淘气",
	"乐天", "悠闲", "内敛", "悠闲", "冷静", "温和", "平静",
]

## 随机名词（第二个列表；主题是植物，与《植物大战僵尸》的世界观一致）
const NOUNS: Array[String] = [
	"豌豆射手", "向日葵", "樱桃炸弹", "坚果墙", "土豆地雷", "寒冰射手", "食人花", "双发射手",
	"小喷菇", "阳光菇", "大喷菇", "噬碑藤", "魅惑菇", "胆小菇", "冰川菇", "末日菇",
	"莲叶", "窝瓜", "三线射手", "缠绕水草", "火爆辣椒", "地棘", "火炬树桩", "高坚果", 
	"海喷菇", "路灯草", "仙人掌", "扇叶草", "双向射手", "星星果", "南瓜头", "磁力菇",
	"卷心菜投手", "花盆", "玉米投手", "咖啡豆", "大蒜", "伞叶", "金盏花", "西瓜投手", 
	"机枪射手", "双胞向日葵", "忧郁菇", "冰瓜投手", "猫尾草", "吸金磁", "钢地刺", "玉米大炮",
	"百变洋芋",
]

## **随机生成一个名字**（形容词 + 的 + 名词，例如"开朗的向日葵"）
static func random_name() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var adjective: String = ADJECTIVES[rng.randi_range(0, ADJECTIVES.size() - 1)]
	var noun: String = NOUNS[rng.randi_range(0, NOUNS.size() - 1)]
	return "%s的%s" % [adjective, noun]


## **把 `wanted` 改成一个不与 `taken` 重名的名字**。
##
## `taken` 是"已被占用的名字"清单（`Array[String]` 或字符串数组都行）。
## 没重名 -> 原样返回；重名 -> 依次试 `wanted (2)`、`wanted (3)`……
static func unique_name(wanted: String, taken: Array) -> String:
	var candidate := wanted
	var suffix := 1
	while _contains(taken, candidate):
		suffix += 1
		candidate = "%s (%d)" % [wanted, suffix]
	return candidate


static func _contains(taken: Array, name: String) -> bool:
	for item in taken:
		if String(item) == name:
			return true
	return false
