#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""第 70 轮：往 `translations/strings.csv` 里加新键。

新键分三组：
  ① **行标题**（属性条目的标题）：`ui.almanac.attr.*`
  ② **值格式**（内容怎么拼）：`ui.almanac.value.*`
  ③ **伤害等级**：`ui.almanac.attr.tier.*`
  ④ **特性文案**：`ui.almanac.feature.<plant>.<slug>`

⚠ **含逗号的字段必须加双引号** —— Godot 的 csv_translation 按逗号硬切
   （详见 `tools/fix_csv_quotes.py` 的说明）。这里统一用 `csv` 模块写，
   引号由它决定，本脚本不手工拼引号。

用法：python tools/add_round70_translations.py
"""

import csv
import io
import os

CSV_PATH = "translations/strings.csv"

# ── ① 行标题 ────────────────────────────────────────────────────────
LABEL_ROWS = [
    ("ui.almanac.attr.sun_efficiency",
     "阳光生产效率",
     "Sun output efficiency"),
    ("ui.almanac.attr.damage_efficiency",
     "对单伤害效率",
     "Single-target damage efficiency"),
    ("ui.almanac.attr.attack_range",
     "攻击范围",
     "Attack range"),
    ("ui.almanac.attr.explosion_range",
     "爆炸范围",
     "Explosion range"),
    ("ui.almanac.attr.feature",
     "特性",
     "Feature"),
    ("ui.almanac.attr.bite_counter_damage",
     "反击伤害",
     "Counter damage"),
    ("ui.almanac.attr.bite_damage",
     "啃食伤害",
     "Bite damage"),
]

# ── ② 值格式（%s 由代码填）────────────────────────────────────────
VALUE_ROWS = [
    ("ui.almanac.value.multiplier",
     "%s 倍",
     "%s×"),
    ("ui.almanac.value.damage_tiered",
     "%s（%s %s）",
     "%s (%s %s)"),
    ("ui.almanac.value.defense",
     "%s伤害 %d",
     "%s damage %d"),
    ("ui.almanac.value.range_front_row",
     "正前方一行",
     "One row ahead"),
    ("ui.almanac.value.range_front_rows",
     "正前方 %s 行",
     "%s rows ahead"),
    ("ui.almanac.value.range_directions",
     "%s 个方向",
     "%s directions"),
    ("ui.almanac.value.range_lob",
     "抛射到前方目标处",
     "Lobbed onto a spot ahead"),
    ("ui.almanac.value.range_area",
     "自身周围一圈",
     "All around itself"),
    ("ui.almanac.value.range_melee",
     "紧贴身前",
     "Right in front of it"),
    ("ui.almanac.value.explosion_rect",
     "宽 %s 格，高 %s 格",
     "%s wide, %s tall"),
    ("ui.almanac.value.explosion_circle",
     "半径 %s 格",
     "Radius of %s tiles"),
    ("ui.almanac.value.explosion_screen",
     "全屏",
     "The whole screen"),
]

# ── ③ 伤害等级（按"相当于几发基准豌豆"分档）──────────────────────
TIER_ROWS = [
    ("ui.almanac.attr.tier.extreme", "极高", "Extreme"),
    ("ui.almanac.attr.tier.very_high", "很高", "Very high"),
    ("ui.almanac.attr.tier.high", "高", "High"),
    ("ui.almanac.attr.tier.medium", "中", "Medium"),
    ("ui.almanac.attr.tier.low", "低", "Low"),
    ("ui.almanac.attr.tier.very_low", "很低", "Very low"),
]

# ── ④ 特性文案（业主第 70 轮范例里的两句话**逐字照抄**）──────────
FEATURE_ROWS = [
    # 土豆地雷 —— 业主原文：「种下后需要准备一段时间」
    ("ui.almanac.feature.potatomine.arm_time",
     "种下后需要准备一段时间",
     "Needs time to arm itself after planting"),
    # 寒冰射手 —— 业主原文：「命中敌人时施加寒冷状态」
    ("ui.almanac.feature.snowpea.chill",
     "命中敌人时施加寒冷状态",
     "Applies a chilled condition to the zombie it hits"),
    # 其余已实装植物（业主：「仿照我的例子写出所有其他已实装功能的植物」）
    ("ui.almanac.feature.peashooter.vanish",
     "豌豆命中一个敌人后就会消失",
     "Each pea vanishes after it hits one zombie"),
    ("ui.almanac.feature.repeater.double_shot",
     "一次攻击连续射出两颗豌豆",
     "Fires two peas in a row with every attack"),
    ("ui.almanac.feature.threepeater.three_rows",
     "一次同时射击三行",
     "Shoots three rows at once"),
    ("ui.almanac.feature.threepeater.edge_compensation",
     "种在边缘行时，越界的射击会打回本行",
     "When planted on an edge row, shots that would leave the lawn are fired at its own row instead"),
    ("ui.almanac.feature.starfruit.five_ways",
     "同时朝五个方向发射",
     "Fires in five directions at once"),
    ("ui.almanac.feature.starfruit.diagonal",
     "斜向的星星会打进相邻行",
     "Its diagonal stars reach the neighbouring rows"),
    ("ui.almanac.feature.bambooshoots.explode",
     "命中后爆炸",
     "Explodes on impact"),
    ("ui.almanac.feature.bambooshoots.slow_reload",
     "装填很慢",
     "Takes a long time to reload"),
    ("ui.almanac.feature.cabbagepult.lob_over",
     "抛射可以越过挡在前面的僵尸",
     "Lobs over whatever blocks the way"),
    ("ui.almanac.feature.kernelpult.butter",
     "有四分之一的机会改投黄油",
     "A one-in-four chance to lob butter instead"),
    ("ui.almanac.feature.buttercup.counter",
     "被僵尸啃到时会立刻反击",
     "Strikes back the instant a zombie bites it"),
    ("ui.almanac.feature.iceberglettuce.freeze",
     "爆炸时会冻结范围内的僵尸",
     "Freezes every zombie caught in the blast"),
    ("ui.almanac.feature.iceberglettuce.no_arm",
     "不需要准备时间，僵尸踩上就炸",
     "Needs no arming time — it detonates the moment a zombie steps on it"),
    ("ui.almanac.feature.cherrybomb.plant_food",
     "消耗 2 叶绿素（不消耗阳光）",
     "Costs 2 plant food instead of sun"),
    ("ui.almanac.feature.cherrybomb.once_per_level",
     "每关只能使用一次",
     "May only be used once per level"),
    ("ui.almanac.feature.cherrybomb.fuse",
     "种下后立刻点燃引信",
     "Lights its fuse the moment it is planted"),
    ("ui.almanac.feature.tallnut.air_block",
     "能挡住从空中扑下来的敌人",
     "Blocks attackers that come at it from the air"),
    ("ui.almanac.feature.pumpkin.needs_company",
     "需要种在其他植物的同一格上",
     "Must be planted on the same tile as another plant"),
    ("ui.almanac.feature.pumpkin.buffer",
     "为身下的植物多挡一层伤害",
     "Adds an extra layer of protection for the plant beneath it"),
]


def render_row(row):
    """把一行渲染成 CSV 文本（**含逗号的字段必须加引号** —— Godot 硬切逗号）。"""
    fields = []
    for value in row:
        text = str(value)
        if "," in text or '"' in text or "\n" in text:
            fields.append('"' + text.replace('"', '""') + '"')
        else:
            fields.append(text)
    return ",".join(fields)


def main():
    if not os.path.exists(CSV_PATH):
        print("找不到 %s" % CSV_PATH)
        return 1

    with open(CSV_PATH, "r", encoding="utf-8-sig", newline="") as handle:
        raw = handle.read()
    rows = list(csv.reader(io.StringIO(raw)))

    existing = set(row[0] for row in rows[1:])
    new_rows = []
    skipped = []
    for row in LABEL_ROWS + VALUE_ROWS + TIER_ROWS + FEATURE_ROWS:
        if row[0] in existing:
            skipped.append(row[0])
            continue
        new_rows.append(list(row))

    if skipped:
        print("已存在（跳过 %d 个）：%s" % (len(skipped), ", ".join(skipped)))
    if not new_rows:
        print("没有新键要加。")
        return 0

    # 插在 `ui.almanac.attr.immunities` 之后（那一段就是"简介页的键"）。
    anchor = None
    for index, row in enumerate(rows):
        if row[0] == "ui.almanac.attr.immunities":
            anchor = index
            break
    if anchor is None:
        print("⚠ 找不到锚点 ui.almanac.attr.immunities —— 追加到文件末尾。")
        anchor = len(rows) - 1

    merged = rows[:anchor + 1] + new_rows + rows[anchor + 1:]

    # ⚠ **不能整份重写** —— 那样会把**已经修好的那些行**的引号又去掉
    #   （`csv.QUOTE_MINIMAL` 只在必要时加引号，而已修的行**需要**引号）。
    # ⇒ 因此这里**只重写新加的那几行**，其余行**逐字保留**。
    with open(CSV_PATH, "r", encoding="utf-8-sig", newline="") as handle:
        lines = handle.read().split("\n")
    out = list(lines)
    for offset, row in enumerate(new_rows):
        out.insert(anchor + 1 + offset, render_row(row))
    with open(CSV_PATH, "w", encoding="utf-8-sig", newline="") as handle:
        handle.write("\n".join(out))

    print("加了 %d 个新键（行 %d 之后）。" % (len(new_rows), anchor + 1))
    print("⚠ 改完要跑一次 `godot --headless --import` 让 .translation 重新生成。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
