# 内置字体（`res://fonts/`）

这个目录里的字体是**游戏自己的资源**（第 67 轮起）—— 不再从用户系统里找字体，
所以无论玩家设备装没装对应的字体，游戏显示的样子都一样。

## ⚠ 不要手工改这些文件

它们是**裁剪产物**（用 fontTools 从源字体裁出来的最小集合）。
要改字体 / 改字符集 / 换字重，请改 `tools/subset_fonts.py` 里的 `FONTS` 清单，
然后重新跑一次脚本：

```
python tools/subset_fonts.py
```

## 清单

| 文件 | 大小 | 用途 | 授权 |
|---|---|---|---|
| `RobotoSlab-VF.ttf` | 200 KB | 正文西文（可变字重） | Apache-2.0 (Google Fonts / 本机静态实例合成) |
| `HarmonyOSSansSC-Regular.ttf` | 1687 KB | 正文中文（鸿蒙黑体，常规字重） | 免费商用（华为 HarmonyOS Sans，Apache-2.0） |
| `HarmonyOSSansSC-Bold.ttf` | 1666 KB | 正文中文（鸿蒙黑体，粗体字重） | 免费商用（华为 HarmonyOS Sans，Apache-2.0） |
| `HarmonyOSSansSC-Medium.ttf` | 1681 KB | 正文中文（鸿蒙黑体，中黑字重） | 免费商用（华为 HarmonyOS Sans，Apache-2.0） |
| `Cafeteria-Regular.ttf` | 64 KB | cafeteria 样式（西文） | 免费商用字体，授权详见字体自带说明 |
| `Cafeteria-Bold.ttf` | 55 KB | cafeteria 样式（西文加粗） | 免费商用字体，授权详见字体自带说明 |
| `BurbankBigRegular-Light.ttf` | 90 KB | burbank_big 样式（PvZ 标题数字） | EA《植物大战僵尸》美术资源字体 |
| `BurbankBigRegular-Bold.ttf` | 92 KB | burbank_big 样式（PvZ 标题数字加粗） | EA《植物大战僵尸》美术资源字体 |
| `BurbankBigRegular-Black.ttf` | 92 KB | burbank_big 样式（PvZ 标题数字特粗） | EA《植物大战僵尸》美术资源字体 |
| `HouseofTerror-Regular.ttf` | 71 KB | terror 样式（西文） | 免费恐怖风格字体 |
| `TsangerYuMo-W04.ttf` | 273 KB | terror 样式中文（仓耳与墨 W04） | 商业字体（仓耳与墨），需自行确认授权 |
| `JingNanBoBoHei-Bold.ttf` | 350 KB | burbank_big 样式中文（荆南波波黑） | 免费字体（个人/非商用授权） |
| `NotoColorEmoji.ttf` | 156 KB | emoji 样式（彩色图符，如骰子） | SIL OFL 1.1 (Google Fonts) |

## 授权

> ⚠ **逐个确认**：上表里的字体各有各的授权条款，**打包进游戏分发**属于
> 「再分发」，与「本机安装使用」不是一回事。
> 商业字体（仓耳与墨、方正系、EA 的 Burbank 系列等）通常明确限制再分发。
> 本项目是**非商业个人作品**，但若要公开发布，请先逐个确认上表的授权条款。

## 字符集

* `latin` —— ASCII + Latin-1 + 工程用到的符号（给纯西文的显示字体）。
* `game` —— GB2312 全集 + 符号（给只显示固定文案的显示字体）。
* `cjk` —— GB2312 全集 + 工程用到的全部文字（给正文；玩家可自取档案名）。

## 可变字体（Variable Font）

带 `wght` 轴的字体**一个文件就能提供全部字重**，`core/fonts.gd` 用
`FontVariation.variation_opentype` 按需取字面 —— 所以不必为每个字重各放一份文件。

`RobotoSlab-VF.ttf` 是**用本机的 9 个静态字重实例合成**出来的
（`tools/subset_fonts.py` 的 `VARIABLE_SOURCES`），因此本机装不装可变版都无所谓。
