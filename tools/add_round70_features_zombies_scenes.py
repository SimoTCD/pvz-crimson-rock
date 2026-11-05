#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""第 70 轮：往 `translations/strings.csv` 里加**僵尸 / 场景**的特性文案。

第 70 轮新需求 3 原文：*"不论植物、僵尸、场景，在假属性之后需要显示
一个新的项目：'特性'（Feature）"* ⇒ 特性**三类都要有**。

植物那部分见 `tools/add_round70_translations.py`；这里是僵尸与场景的。

文案的事实依据是**已经写好的「机制详解」**（`ui.almanac.mech.*`）——
那几段本来就在讲各条目的独到之处，特性只是把其中最抓眼的一句提炼出来。

用法：python tools/add_round70_features_zombies_scenes.py
"""

import csv
import io
import os

CSV_PATH = "translations/strings.csv"
ANCHOR = "ui.almanac.attr.immunities"

ROWS = [
    # ── 僵尸 ──────────────────────────────────────────────────────
    ("ui.almanac.feature.zombie.ordinary",
     "看见植物就啃，没有别的本事",
     "It chews whatever plant it meets, and that is all"),
    ("ui.almanac.feature.coneheadzombie.cone",
     "头顶的路障会先替它挨伤害",
     "The traffic cone on its head takes the hits first"),
    ("ui.almanac.feature.bucketheadzombie.bucket",
     "铁桶比路障硬得多，需要能打穿护具的手段",
     "A bucket is far tougher than a cone — bring something that pierces armour"),
    ("ui.almanac.feature.screendoorzombie.door",
     "铁栅栏门极硬，普通伤害很难啃动",
     "The screen door is extremely tough — ordinary damage barely dents it"),
    ("ui.almanac.feature.newspaperzombie.rage",
     "报纸被打烂后会暴怒，速度与伤害一起提高",
     "Smash the newspaper and it goes berserk — faster and harder-hitting"),
    ("ui.almanac.feature.flagzombie.leader",
     "它出现就意味着后面跟着一大波",
     "Its arrival means a whole horde is coming behind it"),
    ("ui.almanac.feature.imp.small",
     "体型很小、速度很快，啃食间隔极短",
     "Small, fast, and it bites again almost immediately"),
    ("ui.almanac.feature.skateboardimp.skateboard",
     "滑板是独立防具，打掉之后它就只剩本体",
     "The skateboard is a separate armour — destroy it and only the body is left"),
    ("ui.almanac.feature.barbecuingzombie.coal",
     "会把点燃的煤炭甩向面前的植物，并**怕冷**",
     "It hurls lit coals at the plant ahead — and it is vulnerable to cold"),
    # ── 场景 / 增益 ───────────────────────────────────────────────
    ("ui.almanac.feature.lawn.grid",
     "每格 32 像素，共 5 行 × 9 列",
     "Thirty-two pixels per tile, five rows by nine columns"),
    ("ui.almanac.feature.house.lose",
     "僵尸走到房屋前即判负",
     "A zombie reaching the house ends the level"),
    ("ui.almanac.feature.fog.blind",
     "视野被遮住，看不到远处正在发生什么",
     "The view is obscured — you cannot see what is happening far away"),
    ("ui.almanac.feature.gravestone.block",
     "墓碑本身没法种植，也不能穿过",
     "Gravestones cannot be planted on and cannot be shot through"),
    ("ui.almanac.feature.tide.cycle",
     "水位周期性升降，把种在浅水里的植物淹掉",
     "The water rises and falls on a cycle, drowning what you plant in the shallows"),
    ("ui.almanac.feature.lawn_mower.one",
     "每行只有一辆，用掉就没了",
     "One mower per row, and once it is spent it is gone"),
    ("ui.almanac.feature.shovel.remove",
     "用来铲掉已经种下的植物",
     "Used to dig up a plant you have already placed"),
    ("ui.almanac.feature.starting_plant_food.count",
     "决定开局能带多少叶绿素",
     "Decides how much plant food you start the level with"),
    ("ui.almanac.feature.extra_seed_slot.slot",
     "多一个卡槽，可以多带一株植物",
     "One more seed slot — one more plant to bring"),
    ("ui.almanac.feature.extra_starting_sun.sun",
     "开局多带一些阳光",
     "Start the level with extra sun"),
    ("ui.almanac.feature.extra_mower.mower",
     "多一辆割草机，等于多一次补救的机会",
     "One more mower — one more chance to save the line"),
    ("ui.almanac.feature.mower_perk.keep",
     "开局就带着割草机，而不是从零开始",
     "You begin the level with a mower in hand"),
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
    new_rows = [list(r) for r in ROWS if r[0] not in existing]
    skipped = len(ROWS) - len(new_rows)
    if skipped:
        print("已存在（跳过 %d 个）" % skipped)
    if not new_rows:
        print("没有新键要加。")
        return 0

    anchor = None
    for index, row in enumerate(rows):
        if row[0] == ANCHOR:
            anchor = index
            break
    if anchor is None:
        print("⚠ 找不到锚点 %s" % ANCHOR)
        anchor = len(rows) - 1

    lines = raw.split("\n")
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
