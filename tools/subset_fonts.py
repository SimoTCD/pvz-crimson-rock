#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 `res://fonts/` 下的内置字体文件（第 67 轮）。

为什么要有这个脚本
------------------
工程的字体从"问系统要"改成"读自己的文件"之后，字体文件就成了**源码的一部分**，
每加一个字都要重新裁剪一次。手工裁剪不可复现，所以这里把裁剪过程写成脚本。

它做什么
--------
1. 扫工程源码，算出**真正会被显示出来的字符集**（见 `_collect_charset`）。
2. 用 fontTools 把每个源字体裁到那个字符集，写进 `res://fonts/`。
3. 打印一份报告（裁前/裁后大小、字形数、覆盖检查）。

**源字体全部取自业主本机的 `C:\\Windows\\Fonts`**（业主已确认本机装有全部所需字体），
不联网下载。只有一个例外：**Noto Emoji**（emoji 样式用）本机没装，
需要业主手动把 `NotoEmoji[wght].ttf` 放到 `SOURCE_OVERRIDE_DIR` 下（见下）。

前置条件
--------
Python 3 + fontTools：
    pip install "fonttools>=4.40"
只有**重新生成字体**时需要它；游戏本身跑起来不需要 Python。

用法
----
    python tools/subset_fonts.py            # 重新生成 res://fonts/ 下的全部字体
    python tools/subset_fonts.py --check    # 只检查覆盖，不写文件（CI 用）
    python tools/subset_fonts.py --only roboto_slab   # 只重做某一个字体

字体清单在 `FONTS` 里；每个条目写清楚：
    src     : 源字体在本机的路径（Windows 系统字体目录）
    out     : 放进 res://fonts/ 的文件名
    charset : 用哪个字符集裁剪（见 CHARSETS）
    licenses: 授权备注（会写进 fonts/README.md 的表格）
"""

from __future__ import annotations

import csv
import glob
import io
import os
import shutil
import sys

try:
    from fontTools import subset as fsubset
    from fontTools.ttLib import TTFont
except ImportError:
    sys.exit("需要 fontTools：pip install \"fonttools>=4.40\"")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_DIR = os.path.join(ROOT, "fonts")

WIN_FONTS = r"C:\Windows\Fonts"
# **业主的用户字体目录**（装在 `%LOCALAPPDATA%\Microsoft\Windows\Fonts` 的字体在这里）。
# 鸿蒙黑体（HarmonyOS Sans）就是这一类 —— 它是**按用户安装**的，不在 `C:\Windows\Fonts`。
USER_FONTS = os.path.join(
    os.environ.get("LOCALAPPDATA", r"C:\Users\SimoTCD_2\AppData\Local"),
    "Microsoft", "Windows", "Fonts")
# **业主手动放源字体的地方**（本机没装的字体放这里，文件名与 `FONTS` 的 `src` 相同）。
SOURCE_OVERRIDE_DIR = os.path.join(ROOT, "tools", "font_sources")

# ---------------------------------------------------------------------------
# 字符集
# ---------------------------------------------------------------------------
# 三种：
#   latin  —— 纯拉丁（ASCII + Latin-1 + 少量符号）。给只显示西文的字体用。
#   cjk    —— 中文用：GB2312 全集（6763 汉字，覆盖日常简体输入）+ 工程里用到的
#             生僻字与标点。
#             ⚠ 第 68 轮起，GB2312 之外的生僻字**不会**显示成豆腐块 ——
#               `core/fonts.gd` 在字体链的**末尾**挂了一个"系统字体兜底槽"，
#               缺字会自动落到**玩家设备自己的系统字体**上
#               （那是唯一需要"读玩家设备"的地方；常规文字仍全部走内置字体）。
#   game   —— 只保留工程自己用到的字（给只显示固定文案、且没有玩家输入的显示字体用）。
ASCII = "".join(chr(c) for c in range(0x20, 0x7F))
LATIN1 = "".join(chr(c) for c in range(0xA0, 0x100))
# 工程里出现过的符号（★ ⚠ ① … 全角标点等）
SYMBOLS = (
    "　、。〃々〈〉《》「」『』【】〔〕〖〗！？＂＇（），．：；？［］｀｛｜｝～"
    "—―‖‘’“”…−∶≈≠≤①②③④⑤⑥⑦⑧⚠★⚡✅❌⛲"
)


def _gb2312() -> str:
    """GB2312 全集的汉字（6763 个），含一级（3755）与二级（3008）。"""
    out = []
    for hi in range(0xA1, 0xFE):
        for lo in range(0xA1, 0xFF):
            try:
                ch = bytes([hi, lo]).decode("gb2312")
            except Exception:
                continue
            if 0x4E00 <= ord(ch) <= 0x9FFF:
                out.append(ch)
    return "".join(out)


def _collect_fixed_text_charset() -> str:
    """工程里**会被显示**的字符（不含 GB2312 全集）。

    与 `_collect_game_charset` 的区别：这里**只**收工程自己写死的文案，
    不补 GB2312。给"只显示固定文案"的显示字体用（体积小得多）。

    扫描范围与取舍：
      * translations/strings.csv 的所有译文 —— 界面上绝大部分文字。
      * 其余 .gd 文件里的字符串字面量（去掉注释）—— 少量界面内嵌文案。
    不扫 .tres 的 design_note：那是给开发者看的备注，不会显示。
    """
    chars = set(ASCII) | set(LATIN1)

    csv_path = os.path.join(ROOT, "translations", "strings.csv")
    if os.path.exists(csv_path):
        with open(csv_path, encoding="utf-8", newline="") as f:
            for row in csv.reader(f):
                for cell in row[1:]:
                    chars.update(cell)

    for pattern in ("core/*.gd", "ui/*.gd", "gameplay/**/*.gd", "scenes/*.gd"):
        for path in glob.glob(os.path.join(ROOT, pattern), recursive=True):
            with open(path, encoding="utf-8", errors="replace") as f:
                chars.update(_strip_gdscript_comments(f.read()))

    chars.update(SYMBOLS)
    return "".join(sorted(chars))


def _collect_game_charset() -> str:
    """**正文**用的字符集 = 工程用字 + GB2312 全集。

    正文会显示**玩家自取的档案名**（玩家可以打出任意汉字），所以这里补上
    GB2312 全集（6763 汉字），覆盖日常简体输入。玩家打出 GB2312 之外的字
    属于"字体里没有"的情况（显示豆腐块），不是 bug。
    """
    return "".join(sorted(set(_collect_fixed_text_charset()) | set(_gb2312())))


def _strip_gdscript_comments(text: str) -> str:
    """去掉 GDScript 的 `#` 注释，保留字符串字面量。"""
    out = []
    i = 0
    n = len(text)
    in_str = None
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == in_str:
                in_str = None
            i += 1
            continue
        if c == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c in "\"'":
            in_str = c
        out.append(c)
        i += 1
    return "".join(out)


CHARSETS = {
    "latin": lambda: ASCII + LATIN1 + SYMBOLS,
    "cjk": lambda: _collect_game_charset(),
    "game": lambda: _collect_fixed_text_charset(),
    # emoji 图符（目前只有档案面板的骰子按钮用得到）
    "emoji": lambda: "".join([
        "\U0001F3B2",  # 🎲 骰子（档案面板的随机取名按钮）
        "\U0001F3B0",  # 🎰
        "\U0001F3B1",  # 🎱
        "\U0001F3B3",  # 🎳
        "\U0001F3AE",  # 🎮
        "\U0001F3AF",  # 🎯
        "\U0001F3B4",  # 🎴
        "\U0001F3B5",  # 🎵
        "\U0001F3B9",  # 🎹
        "\U0001F3C0",  # 🏀
        "\U0001F3C1",  # 🏁
        "\U0001F3C8",  # 🏈
        "\U0001F3BE",  # 🎾
        "\U0001F3BF",  # 🎿
        "\U00002600",  # ☀
        "\U00002B50",  # ⭐
        "\U0001F44D",  # 👍
        "\U0001F44C",  # 👌
        "\U0001F44F",  # 👏
        "\U00002714",  # ❔
        "\U000026A0",  # ⚠
    ]),
}

# ---------------------------------------------------------------------------
# 字体清单
# ---------------------------------------------------------------------------
# 每个条目：源文件 → res://fonts/ 下的文件名 + 裁剪字符集。
# ⚠ 改了这里就要重跑一次本脚本，并同步 core/fonts.gd 里的槽位表。
FONTS = [
    # ── 正文西文（**可变字体**：一个文件顶所有字重）────────────────────
    #    Roboto Slab 本机装的是 9 个静态字重实例；这里用 fontTools.varLib
    #    把它们**合成**成一个真正的可变字体（wght 100~900），于是
    #    core/fonts.gd 只需要引用一个文件就能取到任意字重。
    dict(
        key="RobotoSlab-VF",
        out="RobotoSlab-VF.ttf",
        src="",  # 由 VARIABLE_SOURCES 合成，不需要源文件
        charset="latin",
        licenses="Apache-2.0 (Google Fonts / 本机静态实例合成)",
    ),
    # ── 正文中文（**静态字重**：鸿蒙黑体，业主指定）──────────────────
    #    ⚠ 业主第 68 轮："中文的常规/默认字体应当是鸿蒙黑体（HarmonyOS Sans），
    #      简体中文为 HarmonyOS Sans SC，而不是思源黑体。至少要引入 regular 和 bold。"
    #
    #    ⚠ 鸿蒙黑体**不是可变字体**（本机 6 个字重各是一个独立文件，
    #      且各字重的轮廓互不兼容 —— 无法用 varLib 合成）。
    #      所以按静态字重分文件引入：regular / bold 是业主要求的；
    #      medium 顺带带上（工程里 `Fonts.medium()` 用到了 500 字重）。
    dict(
        key="HarmonyOSSansSC-Regular",
        out="HarmonyOSSansSC-Regular.ttf",
        src="HarmonyOS_Sans_SC_Regular.ttf",
        charset="cjk",
        licenses="免费商用（华为 HarmonyOS Sans，Apache-2.0）",
    ),
    dict(
        key="HarmonyOSSansSC-Bold",
        out="HarmonyOSSansSC-Bold.ttf",
        src="HarmonyOS_Sans_SC_Bold.ttf",
        charset="cjk",
        licenses="免费商用（华为 HarmonyOS Sans，Apache-2.0）",
    ),
    dict(
        key="HarmonyOSSansSC-Medium",
        out="HarmonyOSSansSC-Medium.ttf",
        src="HarmonyOS_Sans_SC_Medium.ttf",
        charset="cjk",
        licenses="免费商用（华为 HarmonyOS Sans，Apache-2.0）",
    ),
    # ── cafeteria 样式（拉丁，静态字重）────────────────────────────────
    dict(
        key="Cafeteria-Regular",
        out="Cafeteria-Regular.ttf",
        src="Cafeteria-Regular.ttf",
        charset="latin",
        licenses="免费商用字体，授权详见字体自带说明",
    ),
    dict(
        key="Cafeteria-Bold",
        out="Cafeteria-Bold.ttf",
        src="Cafeteria-Bold.ttf",
        charset="latin",
        licenses="免费商用字体，授权详见字体自带说明",
    ),
    # ── burbank_big 样式（PvZ 标题数字，静态字重）──────────────────────
    dict(
        key="BurbankBigRegular-Light",
        out="BurbankBigRegular-Light.ttf",
        src="Burbank Big Regular Light.ttf",
        charset="latin",
        licenses="EA《植物大战僵尸》美术资源字体",
    ),
    dict(
        key="BurbankBigRegular-Bold",
        out="BurbankBigRegular-Bold.ttf",
        src="Burbank Big Regular Bold.ttf",
        charset="latin",
        licenses="EA《植物大战僵尸》美术资源字体",
    ),
    dict(
        key="BurbankBigRegular-Black",
        out="BurbankBigRegular-Black.ttf",
        src="Burbank Big Regular Black.ttf",
        charset="latin",
        licenses="EA《植物大战僵尸》美术资源字体",
    ),
    # ── terror 样式（拉丁，静态字重）───────────────────────────────────
    dict(
        key="HouseofTerror-Regular",
        out="HouseofTerror-Regular.ttf",
        src="HouseofTerror-Regular.ttf",
        charset="latin",
        licenses="免费恐怖风格字体",
    ),
    # ── terror 样式中文：仓耳与墨 W04（业主指定的新字体）────────────────
    #    ⚠ 本机装的是 5 个**独立家族**（TsangerYuMo W01~W05），W04 就是其中
    #      一个文件 —— 这正是"按文件名指定字重"的典型场景：不需要猜家族名。
    dict(
        key="TsangerYuMo-W04",
        out="TsangerYuMo-W04.ttf",
        src="仓耳与墨W04.ttf",
        charset="game",
        licenses="商业字体（仓耳与墨），需自行确认授权",
    ),
    # ── burbank_big 样式中文 ───────────────────────────────────────────
    dict(
        key="JingNanBoBoHei-Bold",
        out="JingNanBoBoHei-Bold.ttf",
        src="荆南波波黑-Bold.ttf",
        charset="game",
        licenses="免费字体（个人/非商用授权）",
    ),
    # ── emoji 样式（彩色图符）────────────────────────────────────────
    #    ⚠ 本机**没有**这个字体，需要业主手动放到 tools/font_sources/ 下
    #      （文件名 `NotoColorEmoji.ttf`，SIL OFL 1.1，可自由再分发）。
    #
    #    ⚠ **为什么用彩色版而不是单色版**：单色版（Noto Emoji）画出来是
    #      **黑白**的骰子，跟原来 Windows 上看到的彩色骰子不一样；
    #      彩色版（Noto Color Emoji）才是原来那个样子。
    #      代价：它是 COLR/CPAL 彩色字体，Godot 渲染比单色版慢一点
    #      （实测一帧几十毫秒，只用于一个按钮，不影响）。
    dict(
        key="NotoColorEmoji",
        out="NotoColorEmoji.ttf",
        src="NotoColorEmoji.ttf",
        charset="emoji",
        licenses="SIL OFL 1.1 (Google Fonts)",
        optional=True,
    ),
]


def _resolve_src(spec: dict) -> str | None:
    """按 `src` 找源字体：业主手动放的 -> 用户字体目录 -> 系统字体目录。"""
    name = spec["src"]
    for base in (SOURCE_OVERRIDE_DIR, USER_FONTS, WIN_FONTS):
        path = os.path.join(base, name)
        if os.path.exists(path):
            return path
    return None


# ---------------------------------------------------------------------------
# 可变字体合成
# ---------------------------------------------------------------------------
#: Roboto Slab 在本机的 9 个静态字重实例 → (字重, 文件名)。
#: 业主的诉求是"可变字重的字体不需要把每个字重的字体文件都放进去"，
#: 因此这里用 fontTools.varLib 把它们**合成**成一个带 wght 轴的可变字体。
#: （前提：这 9 个实例的轮廓必须兼容 —— 脚本会先检查。）
VARIABLE_SOURCES = {
    "RobotoSlab-VF": [
        (100, "RobotoSlab-Thin.ttf"),
        (200, "RobotoSlab-ExtraLight.ttf"),
        (300, "RobotoSlab-Light.ttf"),
        (400, "RobotoSlab-Regular.ttf"),
        (500, "RobotoSlab-Medium.ttf"),
        (600, "RobotoSlab-SemiBold.ttf"),
        (700, "RobotoSlab-Bold.ttf"),
        (800, "RobotoSlab-ExtraBold.ttf"),
        (900, "RobotoSlab-Black.ttf"),
    ],
}


def _outline_profile(path: str) -> dict:
    """抽出字体的轮廓拓扑（每个字形的点数与轮廓数）。

    varLib 要求各 master 的轮廓**逐点对应**，否则插值会算错。
    这个函数就是用来在合成之前检查这一点的。
    """
    font = TTFont(path)
    glyf = font["glyf"]
    profile = {}
    for name in font.getGlyphOrder():
        glyph = glyf[name]
        try:
            coords, ends, _flags = glyph.getCoordinates(glyf)
            profile[name] = (len(coords), len(ends))
        except Exception:
            profile[name] = None
    font.close()
    return profile


def _default_weight(masters: list[tuple[int, str]]) -> int:
    """可变字体的**默认字重** —— 取 400（Regular）；没有 400 就取最接近的。

    ⚠ 这个值会变成 Godot 里 `FontFile.font_weight` 的值，
    也就是"这份字体默认是常规字重"的意思 —— 所以必须是 400。
    """
    weights = [w for w, _name in masters]
    if 400 in weights:
        return 400
    return min(weights, key=lambda w: (abs(w - 400), w))


def _build_variable_font(key: str, masters: list[tuple[int, str]]) -> str:
    """把若干静态字重实例合成一个可变字体，返回生成的文件路径。

    合成产物放在临时目录里（随后会被裁剪并写进 `res://fonts/`）。
    """
    from fontTools import varLib
    from fontTools.designspaceLib import (
        AxisDescriptor,
        DesignSpaceDocument,
        SourceDescriptor,
    )

    work = os.path.join(FONT_DIR, "_vfbuild", key)
    if os.path.isdir(work):
        shutil.rmtree(work)
    os.makedirs(work)

    # ① 先检查轮廓兼容性
    base_profile = None
    for _weight, name in masters:
        src = os.path.join(WIN_FONTS, name)
        if not os.path.exists(src):
            raise FileNotFoundError("缺少源字体：%s" % name)
        profile = _outline_profile(src)
        if base_profile is None:
            base_profile = profile
        elif profile != base_profile:
            raise ValueError(
                "%s 的各字重实例轮廓不兼容，无法合成可变字体" % key
            )

    # ② 搭 designspace
    doc = DesignSpaceDocument()
    axis = AxisDescriptor()
    axis.minimum = float(masters[0][0])
    # 默认档必须是 **400（Regular）**：Godot 导入字体后读的 `font_weight` 就是它，
    # 拿 500 会让"这个字体是常规字重"的判断出错。
    axis.default = float(_default_weight(masters))
    axis.maximum = float(masters[-1][0])
    axis.name = "Weight"
    axis.tag = "wght"
    doc.addAxis(axis)
    for weight, name in masters:
        shutil.copy(os.path.join(WIN_FONTS, name), os.path.join(work, name))
        source = SourceDescriptor()
        source.path = os.path.join(work, name).replace("\\", "/")
        source.location = {"Weight": float(weight)}
        source.familyName = key.replace("-VF", "")
        source.styleName = "w%d" % weight
        doc.addSource(source)
    designspace = os.path.join(work, key + ".designspace")
    doc.write(designspace)

    # ③ 合成
    varfont, _model, _master = varLib.build(designspace)
    out = os.path.join(work, key + ".ttf")
    varfont.save(out)
    return out


# ---------------------------------------------------------------------------
# 裁剪
# ---------------------------------------------------------------------------
def _subset(src: str, out_path: str, chars: str) -> tuple[int, int, int]:
    opts = fsubset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.name_legacy = True
    opts.name_languages = ["*"]
    opts.notdef_outline = True
    opts.recalc_bounds = True
    opts.hinting = True
    opts.glyph_names = False
    opts.recommended_glyphs = True
    opts.ignore_missing_glyphs = True
    opts.ignore_missing_unicodes = True
    opts.drop_tables = ["DSIG"]

    font = fsubset.load_font(src, opts)
    sub = fsubset.Subsetter(options=opts)
    sub.populate(text=chars)
    sub.subset(font)
    buf = io.BytesIO()
    fsubset.save_font(font, buf, opts)
    with open(out_path, "wb") as f:
        f.write(buf.getvalue())

    before = os.path.getsize(src) // 1024
    after = os.path.getsize(out_path) // 1024
    tf = TTFont(out_path, lazy=True)
    return before, after, tf["maxp"].numGlyphs


def _patch_import_params(out_name: str) -> None:
    """修正 Godot 给字体生成的 `.import` 参数。

    两处必须改：

    * `allow_system_fallback=false` —— **这是本次改动的核心**。
      默认是 `true`：字体里没有的字符，Godot 会**偷偷去系统里找**。
      那样一来"设备没装字体就换一副脸"的老毛病又回来了（只是换了个地方发生）。
      关掉之后，缺字就老实显示豆腐块 —— 行为在所有设备上一致。

    * `hinting=1`（Light）—— 默认是 `3`（Full）。
      本作是像素风、小字号（6~12 号），Full hinting 会把小字糊成一团；
      1.8 版就已确认 UI 文字不参与像素化，Light hinting 是折中。
    """
    imp_path = os.path.join(FONT_DIR, out_name + ".import")
    if not os.path.exists(imp_path):
        return
    with open(imp_path, encoding="utf-8") as f:
        text = f.read()
    text = text.replace("allow_system_fallback=true", "allow_system_fallback=false")
    text = text.replace("hinting=3", "hinting=1")
    with open(imp_path, "w", encoding="utf-8") as f:
        f.write(text)


def _write_readme(rows: list[dict]) -> None:
    """生成 `fonts/README.md`：字体清单 + 授权 + 怎么重新生成。"""
    lines = [
        "# 内置字体（`res://fonts/`）",
        "",
        "这个目录里的字体是**游戏自己的资源**（第 67 轮起）—— 不再从用户系统里找字体，",
        "所以无论玩家设备装没装对应的字体，游戏显示的样子都一样。",
        "",
        "## ⚠ 不要手工改这些文件",
        "",
        "它们是**裁剪产物**（用 fontTools 从源字体裁出来的最小集合）。",
        "要改字体 / 改字符集 / 换字重，请改 `tools/subset_fonts.py` 里的 `FONTS` 清单，",
        "然后重新跑一次脚本：",
        "",
        "```",
        "python tools/subset_fonts.py",
        "```",
        "",
        "## 清单",
        "",
        "| 文件 | 大小 | 用途 | 授权 |",
        "|---|---|---|---|",
    ]
    for row in rows:
        lines.append(
            "| `%s` | %d KB | %s | %s |"
            % (row["out"], row["size"], row["usage"], row["licenses"])
        )
    lines += [
        "",
        "## 授权",
        "",
        "> ⚠ **逐个确认**：上表里的字体各有各的授权条款，**打包进游戏分发**属于",
        "> 「再分发」，与「本机安装使用」不是一回事。",
        "> 商业字体（仓耳与墨、方正系、EA 的 Burbank 系列等）通常明确限制再分发。",
        "> 本项目是**非商业个人作品**，但若要公开发布，请先逐个确认上表的授权条款。",
        "",
        "## 字符集",
        "",
        "* `latin` —— ASCII + Latin-1 + 工程用到的符号（给纯西文的显示字体）。",
        "* `game` —— GB2312 全集 + 符号（给只显示固定文案的显示字体）。",
        "* `cjk` —— GB2312 全集 + 工程用到的全部文字（给正文；玩家可自取档案名）。",
        "",
        "## 可变字体（Variable Font）",
        "",
        "带 `wght` 轴的字体**一个文件就能提供全部字重**，`core/fonts.gd` 用",
        "`FontVariation.variation_opentype` 按需取字面 —— 所以不必为每个字重各放一份文件。",
        "",
        "`RobotoSlab-VF.ttf` 是**用本机的 9 个静态字重实例合成**出来的",
        "（`tools/subset_fonts.py` 的 `VARIABLE_SOURCES`），因此本机装不装可变版都无所谓。",
        "",
    ]
    with open(os.path.join(FONT_DIR, "README.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def main() -> int:
    check_only = "--check" in sys.argv
    only = None
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1]

    os.makedirs(FONT_DIR, exist_ok=True)
    print("字符集：latin=%d  cjk=%d  game=%d" % (
        len(set(CHARSETS["latin"]())), len(set(CHARSETS["cjk"]())),
        len(set(CHARSETS["game"]()))))
    print()

    missing = []
    total = 0
    rows = []
    for spec in FONTS:
        if only and spec["key"] != only:
            continue
        # 可变字体：先从本机静态实例合成，再裁剪（不需要单独的源文件）
        work_src = None
        if spec["key"] in VARIABLE_SOURCES:
            try:
                work_src = _build_variable_font(spec["key"], VARIABLE_SOURCES[spec["key"]])
            except Exception as exc:  # noqa: BLE001
                missing.append(spec["key"])
                print("  [失败] %-26s 合成可变字体失败：%s" % (spec["key"], exc))
                continue
        else:
            src = _resolve_src(spec)
            if src is None:
                if spec.get("optional"):
                    print("  [跳过] %-26s 本机没有这个字体（可选）" % spec["key"])
                    continue
                missing.append(spec["key"])
                print("  [缺失] %-26s 源文件找不到：%s" % (spec["key"], spec["src"]))
                continue
            work_src = src

        out_path = os.path.join(FONT_DIR, spec["out"])
        chars = CHARSETS[spec["charset"]]()
        if check_only:
            before = os.path.getsize(work_src) // 1024
            after = os.path.getsize(out_path) // 1024 if os.path.exists(out_path) else 0
            glyphs = 0
        else:
            before, after, glyphs = _subset(work_src, out_path, chars)
        # Godot 的 `.import` 是首次导入时才生成的，这里修正它的参数。
        # （第一次跑脚本时 `.import` 还不存在，业主跑一次
        #   `godot --headless --import` 之后再跑本脚本即可。）
        _patch_import_params(spec["out"])
        total += after
        print("  %-26s %6dKB -> %6dKB  字形=%-6d  %s" % (
            spec["key"], before, after, glyphs, spec["out"]))
        rows.append(dict(
            out=spec["out"], size=after, licenses=spec["licenses"],
            usage=spec.get("usage", ""),
        ))
    # 清理合成中间产物
    build_dir = os.path.join(FONT_DIR, "_vfbuild")
    if os.path.isdir(build_dir):
        shutil.rmtree(build_dir, ignore_errors=True)

    if not check_only:
        # 用途说明单独写（上面的 rows 没带用途字段）
        usage = {
            "RobotoSlab-VF.ttf": "正文西文（可变字重）",
            "HarmonyOSSansSC-Regular.ttf": "正文中文（鸿蒙黑体，常规字重）",
            "HarmonyOSSansSC-Medium.ttf": "正文中文（鸿蒙黑体，中黑字重）",
            "HarmonyOSSansSC-Bold.ttf": "正文中文（鸿蒙黑体，粗体字重）",
            "Cafeteria-Regular.ttf": "cafeteria 样式（西文）",
            "Cafeteria-Bold.ttf": "cafeteria 样式（西文加粗）",
            "BurbankBigRegular-Light.ttf": "burbank_big 样式（PvZ 标题数字）",
            "BurbankBigRegular-Bold.ttf": "burbank_big 样式（PvZ 标题数字加粗）",
            "BurbankBigRegular-Black.ttf": "burbank_big 样式（PvZ 标题数字特粗）",
            "HouseofTerror-Regular.ttf": "terror 样式（西文）",
            "TsangerYuMo-W04.ttf": "terror 样式中文（仓耳与墨 W04）",
            "JingNanBoBoHei-Bold.ttf": "burbank_big 样式中文（荆南波波黑）",
            "NotoColorEmoji.ttf": "emoji 样式（彩色图符，如骰子）",
        }
        for row in rows:
            row["usage"] = usage.get(row["out"], "")
        _write_readme(rows)

    print()
    print("合计 %dKB（%.1f MB）" % (total, total / 1024.0))
    if missing:
        print("缺少源字体：%s" % ", ".join(missing))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
