#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""第 70 轮：给**僵尸**与**场景 / 增益**写「特性」。

第 70 轮新需求 3 原文：*"不论植物、僵尸、场景，在假属性之后需要显示
一个新的项目：'特性'（Feature）。一个植物（或僵尸等）可以拥有 0 个或
任意正整数个特性。没有显式声明特点的植物就是没有任何特性。"*

⇒ 三类都要能写 `almanac_features`。植物那部分见
`tools/write_round70_briefs.py`；这里是僵尸与场景。

用法：python tools/write_round70_features_zombies_scenes.py
"""

import os
import re

ZOMBIE_DIR = "data/zombies"
SCENE_DIR = "data/almanac"

ZOMBIE_FEATURES = {
    "zombie": ["ui.almanac.feature.zombie.ordinary"],
    "coneheadzombie": ["ui.almanac.feature.coneheadzombie.cone"],
    "bucketheadzombie": ["ui.almanac.feature.bucketheadzombie.bucket"],
    "screendoorzombie": ["ui.almanac.feature.screendoorzombie.door"],
    "newspaperzombie": ["ui.almanac.feature.newspaperzombie.rage"],
    "flagzombie": ["ui.almanac.feature.flagzombie.leader"],
    "imp": ["ui.almanac.feature.imp.small"],
    "skateboardimp": ["ui.almanac.feature.skateboardimp.skateboard"],
    "barbecuingzombie": ["ui.almanac.feature.barbecuingzombie.coal"],
}

SCENE_FEATURES = {
    "lawn": ["ui.almanac.feature.lawn.grid"],
    "house": ["ui.almanac.feature.house.lose"],
    "fog": ["ui.almanac.feature.fog.blind"],
    "gravestone": ["ui.almanac.feature.gravestone.block"],
    "tide": ["ui.almanac.feature.tide.cycle"],
    "lawn_mower": ["ui.almanac.feature.lawn_mower.one"],
    "shovel": ["ui.almanac.feature.shovel.remove"],
    "starting_plant_food": ["ui.almanac.feature.starting_plant_food.count"],
    "extra_seed_slot": ["ui.almanac.feature.extra_seed_slot.slot"],
    "extra_starting_sun": ["ui.almanac.feature.extra_starting_sun.sun"],
    "extra_mower": ["ui.almanac.feature.extra_mower.mower"],
    "mower_perk": ["ui.almanac.feature.mower_perk.keep"],
}


def render_features(keys):
    if not keys:
        return None
    return "almanac_features = Array[String]([%s])" % ", ".join('"%s"' % k for k in keys)


def apply_features(path, keys):
    """把 `almanac_features` 插到 `id = ...` 那一行**之后**。"""
    if not os.path.exists(path):
        print("!! 找不到 %s" % path)
        return False
    with open(path, "r", encoding="utf-8") as handle:
        text = handle.read()

    # 先去掉可能已有的（脚本可重复执行）
    text = re.sub(r"^almanac_features = .*\n", "", text, flags=re.M)

    line = render_features(keys)
    if line is None:
        return False

    match = re.search(r"^id = .*\n", text, flags=re.M)
    if not match:
        print("!! %s 里找不到 id 行 —— 跳过。" % path)
        return False
    text = text[:match.end()] + line + "\n" + text[match.end():]

    with open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)
    return True


def main():
    changed = []
    for entry_id, keys in sorted(ZOMBIE_FEATURES.items()):
        if apply_features(os.path.join(ZOMBIE_DIR, "%s.tres" % entry_id), keys):
            changed.append("zombie/" + entry_id)
    for entry_id, keys in sorted(SCENE_FEATURES.items()):
        if apply_features(os.path.join(SCENE_DIR, "almanac_%s.tres" % entry_id), keys):
            changed.append("scene/" + entry_id)

    print("改了 %d 个条目：" % len(changed))
    for name in changed:
        print("  %s" % name)
    print("\n⚠ 改完要跑一次 `godot --headless --import`。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
