#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""第 70 轮：给**已实装功能**的植物写「简介页的属性条目」与「特性」。

## 这一轮做了什么

第 70 轮之前，一个植物在图鉴「简介」页要显示哪些东西，得在 `.tres` 里动
**三个地方**（`ext_resource` + `sub_resource` + 两个字段），非常难维护。

第 70 轮起改成**一个字典**（`almanac_brief`）+ **一个数组**（`almanac_features`）：

```ini
almanac_brief = {
"explosion_range": "",
"damage": ""
}
almanac_features = Array[String](["ui.almanac.feature.potatomine.arm_time"])
```

* 字典的**键** = 那一行的**属性名**（标题自动从翻译文件取）；
* 字典的**值** = `""` 表示"内容自动读实际数据"；
* `almanac_features` = 特性清单，每条一个**翻译键**（0..N 条）。

## 本脚本写的 16 株

向日葵 / 土豆地雷 / 寒冰射手 / 坚果墙（业主给了范例的 4 株）
+ 豌豆射手 / 双发射手 / 三线射手 / 星星果 / 卷心菜投手 / 玉米投手 /
  竹筒炮手 / 黄油毛茛 / 樱桃炸弹 / 冰冻生菜 / 高坚果 / 南瓜头

**那 15 株占位植物（未实装功能）不动** —— 业主第 70 轮只要求写
"所有其他**已实装功能**的植物"。

用法：python tools/write_round70_briefs.py
"""

import os
import re

PLANT_DIR = "data/plants"

# ── 每株植物的（属性行, 特性键）────────────────────────────────────
# 属行的顺序 = 简介页里的显示顺序（字典保持插入顺序）。
BRIEFS = {
    # 业主范例的 4 株 —— 逐字按业主的写法。
    "sunflower": (
        ["sun_efficiency"],
        [],
    ),
    "potatomine": (
        ["explosion_range", "damage"],
        ["ui.almanac.feature.potatomine.arm_time"],
    ),
    "snowpea": (
        ["damage_efficiency", "attack_range"],
        ["ui.almanac.feature.snowpea.chill"],
    ),
    "wallnut": (
        ["health", "defenses"],
        [],
    ),
    # 其余 12 株 —— 仿照业主的范例。
    "peashooter": (
        ["damage_efficiency", "attack_range"],
        ["ui.almanac.feature.peashooter.vanish"],
    ),
    "repeater": (
        ["damage_efficiency", "attack_range"],
        ["ui.almanac.feature.repeater.double_shot"],
    ),
    "threepeater": (
        ["damage_efficiency", "attack_range"],
        [
            "ui.almanac.feature.threepeater.three_rows",
            "ui.almanac.feature.threepeater.edge_compensation",
        ],
    ),
    "starfruit": (
        ["damage_efficiency", "attack_range"],
        [
            "ui.almanac.feature.starfruit.five_ways",
            "ui.almanac.feature.starfruit.diagonal",
        ],
    ),
    "cabbagepult": (
        ["damage_efficiency", "attack_range"],
        ["ui.almanac.feature.cabbagepult.lob_over"],
    ),
    "kernelpult": (
        ["damage_efficiency", "attack_range"],
        ["ui.almanac.feature.kernelpult.butter"],
    ),
    "bambooshoots": (
        ["damage_efficiency", "attack_range"],
        [
            "ui.almanac.feature.bambooshoots.explode",
            "ui.almanac.feature.bambooshoots.slow_reload",
        ],
    ),
    "buttercup": (
        ["health", "defenses", "bite_counter_damage"],
        ["ui.almanac.feature.buttercup.counter"],
    ),
    "cherrybomb": (
        ["explosion_range", "damage"],
        [
            "ui.almanac.feature.cherrybomb.plant_food",
            "ui.almanac.feature.cherrybomb.once_per_level",
            "ui.almanac.feature.cherrybomb.fuse",
        ],
    ),
    "iceberglettuce": (
        ["explosion_range", "damage"],
        [
            "ui.almanac.feature.iceberglettuce.freeze",
            "ui.almanac.feature.iceberglettuce.no_arm",
        ],
    ),
    "tallnut": (
        ["health", "defenses"],
        ["ui.almanac.feature.tallnut.air_block"],
    ),
    "pumpkin": (
        ["health", "defenses"],
        [
            "ui.almanac.feature.pumpkin.needs_company",
            "ui.almanac.feature.pumpkin.buffer",
        ],
    ),
}


def render_brief(fields):
    """把属性行渲染成 `almanac_brief` 的文本块。"""
    # ⚠ Godot 的 `.tres` 字典语法**条目之间要逗号**（最后一项可以不要）。
    lines = ["almanac_brief = {"]
    for index, field in enumerate(fields):
        comma = "," if index < len(fields) - 1 else ""
        lines.append('"%s": ""%s' % (field, comma))
    lines.append("}")
    return "\n".join(lines)


def render_features(keys):
    """把特性渲染成 `almanac_features` 的文本（0 条 => 整行不写）。"""
    if not keys:
        return None
    return "almanac_features = Array[String]([%s])" % ", ".join('"%s"' % k for k in keys)


def strip_old_form(text):
    """去掉第 69 轮那套「三个地方」的写法（只对 snowpea 有用）。

    去掉的东西：
      ① `[ext_resource ... almanac_attribute.gd ...]` 那一行；
      ② `[sub_resource type="Resource" id="Resource_attr_xxx"]` 整块；
      ③ `almanac_attributes = Array[Resource]([...])` 那一行；
      ④ `fake_attributes = { ... }` 整块。
    """
    # ① ext_resource
    text = re.sub(
        r'^\[ext_resource type="Script" path="res://core/data/almanac_attribute\.gd" id="[^"]+"\]\n',
        "",
        text,
        flags=re.M,
    )
    # ② sub_resource 整块
    text = re.sub(
        r"^\[sub_resource type=\"Resource\" id=\"Resource_attr_[^\"]+\"\]\n(?:(?!^\[).*\n)*",
        "",
        text,
        flags=re.M,
    )
    # ③ almanac_attributes
    text = re.sub(
        r'^almanac_attributes = Array\[Resource\]\(\[.*\]\)\n',
        "",
        text,
        flags=re.M,
    )
    # ④ fake_attributes 整块
    text = re.sub(
        r"^fake_attributes = \{\n(?:(?!^\}).*\n)*^\}\n",
        "",
        text,
        flags=re.M,
    )
    return text


def main():
    changed = []
    for plant_id, (fields, features) in sorted(BRIEFS.items()):
        path = os.path.join(PLANT_DIR, "%s.tres" % plant_id)
        if not os.path.exists(path):
            print("!! 找不到 %s" % path)
            continue
        with open(path, "r", encoding="utf-8") as handle:
            text = handle.read()

        text = strip_old_form(text)

        # 去掉可能已有的 almanac_brief / almanac_features（脚本可重复执行）
        text = re.sub(r"^almanac_brief = \{\n(?:(?!^\}).*\n)*^\}\n", "", text, flags=re.M)
        text = re.sub(r"^almanac_features = .*\n", "", text, flags=re.M)

        block = render_brief(fields)
        feature_line = render_features(features)
        if feature_line:
            block += "\n" + feature_line

        # 插在 `tags = ...` 那一行**之后**（分类信息旁边，方便业主翻找）。
        match = re.search(r"^tags = .*\n", text, flags=re.M)
        if not match:
            print("!! %s 里找不到 tags 行 —— 跳过。" % path)
            continue
        insert_at = match.end()
        text = text[:insert_at] + block + "\n" + text[insert_at:]

        with open(path, "w", encoding="utf-8", newline="") as handle:
            handle.write(text)
        changed.append(plant_id)

    print("改了 %d 株植物：" % len(changed))
    for plant_id in changed:
        print("  %s" % plant_id)
    print("\n⚠ 改完要跑一次 `godot --headless --import`。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
