extends RefCounted

## **警告文本的转义符**（第 40 轮新增）。
##
## 业主第 40 轮的要求（原文）：
##   > *"我希望警告文本全部支持多行：在 translation 里支持转义符。用 `\n` 转义符来换行。
##   > 用 `\\` 转义符来输入一个 `\`。"*
##
## ── 实测：Godot 的 CSV 导入器**自己就把这两个转义做掉了**（第 40 轮探针）──
##   在 `translations/strings.csv` 里写：
##
##   | CSV 单元格 | `tr()` 拿到的字符 |
##   |---|---|
##   | `A\nB`   | `A` + **换行** + `B`（3 个字符：65, 10, 66） |
##   | `A\\B`   | `A` + **一个反斜杠** + `B`（3 个字符：65, 92, 66） |
##   | `A\qB`   | `A` + `\` + `q` + `B`（认不出来的转义**原样保留**） |
##
##   因此本文件是**幂等的兜底**：无论文本来自"已经导入的 CSV"（转义已被引擎做掉）、
##   还是来自别处（自测里直接拼的字符串、将来可能换掉的格式），
##   过一遍 `apply()` 都能得到同一份结果。
##
## ── 与"自动折行"的分工 ──────────────────────────────────────
##   本文件只管**显式换行**（作者写死的行）。太长的行会自动折行，那是
##   `ui/settings_panel.gd::_wrap_text()` 的活儿：它先按显式换行切段，再对每段按字符折行。
##
## 实现约定：不使用 class_name，一律通过
##   const TextEscapes = preload("res://core/text_escapes.gd")
## 引用。

## 换行符（与 `\n` 转义等价）
const NEWLINE := "\n"
const BACKSLASH := "\\"


## 把 `\n` 变成真正的换行、`\\` 变成一个反斜杠。**幂等**（已经处理过的文本再过一遍不变）。
##
## 认不出来的转义（`\q` 之类）**原样保留** —— 与 Godot CSV 导入器的行为一致，
## 这样"作者写了什么"在两处都看得出来。
static func apply(text: String) -> String:
	if text == "" or not text.contains(BACKSLASH):
		return text
	var out := ""
	var index := 0
	var length := text.length()
	while index < length:
		var ch := text[index]
		if ch == BACKSLASH and index + 1 < length:
			var next := text[index + 1]
			if next == "n":
				out += NEWLINE
				index += 2
				continue
			if next == BACKSLASH:
				out += BACKSLASH
				index += 2
				continue
		out += ch
		index += 1
	return out


## 处理转义后按行切开（**至少一行**：空串返回 `[""]`）
static func lines(text: String) -> Array[String]:
	var result: Array[String] = []
	for line in apply(text).split(NEWLINE):
		result.append(line)
	if result.is_empty():
		result.append("")
	return result


## 只取第一行（有些地方只能放得下一行，例如状态栏）
static func first_line(text: String) -> String:
	var parts := lines(text)
	return parts[0]


## 调试读数 / 自测
static func describe() -> String:
	return "text escapes: \\n = newline, \\\\ = backslash"
