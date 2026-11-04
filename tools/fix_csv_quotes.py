#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""一次性脚本：修 `translations/strings.csv` 里**英文含逗号没加引号**的行。

## 为什么需要它（第 70 轮发现）

Godot 的 `csv_translation` 导入器**按逗号硬切**，只有加了**双引号**的字段
才会被当成一个整体。实测：

    ui.almanac.attr.defenses,防御,Defense, with a comma
    ⇒ en_US 只拿到 "Defense"，后面的 ", with a comma" 被丢掉。

于是本仓库里凡是**英文句子中间带逗号**的行，**英文译文都是被截断的**
（中文不受影响 —— 中文用的是全角 `，`）。第 70 轮实测 43 行中招，
例如：

    ui.almanac.mech.peashooter 的英文只剩
    "Fires peas in a straight line: one pea every 1.5 seconds"，
    后半句 "each dealing 20 bludgeoning damage ..." 全没了。

## 这个脚本做什么

把**列数 > 3** 的行重新拼回去（多余的那几列本来就是被逗号切开的），
然后**只给这一个字段加双引号**并重写该行。

⚠ **只动需要动的行** —— 列数正好 3 的行**一个字节都不碰**
（这样 git diff 只有 43 行，而不是整个文件重写）。

## 安全性

* 只动**列数 > 3** 的行；
* 中文列**逐字保留**（它从没被切过：实测 43 行的中文列全部以句末标点结尾）；
* 英文列 = 原来那几列用 `,` 重新拼回去（`csv` 模块就是按逗号切的，
  所以拼回去就是原文）；
* ⚠ **引号转义**：字段里的 `"` 要写成 `""`（CSV 标准），否则 Godot 会读错；
* 写回时保持 **UTF-8 BOM**（原文件带 BOM，Godot 的导入器认这个）；
* 换行统一用 `\n`（原文件就是 `\n`）。

## 用法

    python tools/fix_csv_quotes.py            # 只报告，不改
    python tools/fix_csv_quotes.py --apply    # 真改
"""

import csv
import io
import os
import sys

CSV_PATH = "translations/strings.csv"
EXPECTED_HEADER = ["keys", "zh_CN", "en_US"]


def quote_field(text):
    """给一个字段加双引号（内部的 `"` 写成 `""`）。"""
    return '"' + text.replace('"', '""') + '"'


def rebuild_line(row):
    """把一行**逐字**重写成 "key","zh","en" 的形式（只改这一行）。"""
    key = row[0]
    zh = row[1]
    en = ",".join(row[2:])
    return "%s,%s,%s\n" % (quote_field(key), quote_field(zh), quote_field(en))


def main():
    apply = "--apply" in sys.argv
    if not os.path.exists(CSV_PATH):
        print("找不到 %s" % CSV_PATH)
        return 1

    with open(CSV_PATH, "r", encoding="utf-8-sig", newline="") as handle:
        raw = handle.read()

    lines = raw.split("\n")
    reader = csv.reader(io.StringIO(raw))
    rows = list(reader)

    if not rows:
        print("CSV 是空的")
        return 1
    if rows[0] != EXPECTED_HEADER:
        print("⚠ 表头与预期不符：%s（预期 %s）" % (rows[0], EXPECTED_HEADER))

    broken = [r for r in rows[1:] if len(r) != 3]
    print("列数不为 3 的行：%d" % len(broken))
    for row in broken[:8]:
        print("  %s （%d 列）" % (row[0], len(row)))
    if len(broken) > 8:
        print("  …… 还有 %d 行" % (len(broken) - 8))

    if not apply:
        print("\n（只报告，没有改文件。加 --apply 才真的改。）")
        return 0

    # ⚠ **按行号一一对应**：csv.reader 的行号与原始行号一致
    #   （本文件没有嵌入式换行，所以两者相等）。
    out = []
    changed = 0
    for index, line in enumerate(lines):
        if index >= len(rows):
            out.append(line)
            continue
        row = rows[index]
        if len(row) == 3 or len(row) < 3:
            out.append(line)          # ⚠ 原样保留，一个字节都不动
            continue
        out.append(rebuild_line(row).rstrip("\n"))
        changed += 1

    text = "\n".join(out)
    with open(CSV_PATH, "w", encoding="utf-8-sig", newline="") as handle:
        handle.write(text)
    print("\n已修 %d 行（其余行逐字保留）。" % changed)
    print("⚠ 改完要跑一次 `godot --headless --import` 让 .translation 重新生成。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
