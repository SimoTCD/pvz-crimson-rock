extends SceneTree

## 第 70 轮：验证**旧存档**在图鉴改名后**不丢解锁**。
##
## 业主要求把项目里表示"图鉴"的 `codex` 改成 `almanac`。这动到了存档里的两个
## 字符串（功能记号 `"codex"` 与字段名 `unlocked_codex_entries`）—— 如果不迁移，
## 旧玩家的**图鉴按钮会消失**、已解锁的场地/增益会**归零**。
##
## 本探针直接拿**真实的旧存档内容**喂给 `PlayerProfile.from_dict()`，
## 检查迁移后：
##   * 功能记号 `almanac` 在（= 图鉴按钮还在）；
##   * 旧的 `codex` 记号不在了（= 不会留下脏数据）；
##   * 旧字段 `unlocked_codex_entries` 里的条目被搬到了新字段；
##   * 再迁移一次（幂等）结果不变。

const PlayerProfile = preload("res://core/player_profile.gd")
const Unlocks = preload("res://core/unlocks.gd")

var _failed := 0
var _passed := 0


func _init() -> void:
	# ── ① 一份"第 70 轮之前"的旧存档 ──────────────────────────────
	# ⚠ 这是从**真实的旧存档**里抄出来的形状：
	#    `unlocked_features` 里写的是 `"codex"`，字段名是 `unlocked_codex_entries`。
	var old_save := {
		"id": "p1792557897_1",
		"name": "旧档",
		"unlock_rules_version": 1,
		"unlocked_plants": {"peashooter": true},
		"unlocked_perks": {"shovel": true},
		"perk_states": {},
		"unlocked_features": {
			"codex": true, "currency": true, "fusion": true,
			"mower": true, "plant_food": true, "shovel": true,
			"special_plants": true,
		},
		"unlocked_zombies": {"zombie": true},
		"unlocked_codex_entries": {"lawn": true, "fog": true},
	}

	var profile: RefCounted = PlayerProfile.from_dict(old_save)

	# ── ② 功能记号：旧的 `codex` 要变成 `almanac` ────────────────
	_check(bool(profile.unlocked_features.get("almanac", false)),
		"旧存档的功能记号 `codex` 已迁移成 `almanac`")
	_check(not profile.unlocked_features.has("codex"),
		"旧记号 `codex` 已从名单里清掉（不留脏数据）")
	_check(profile.is_feature_unlocked(Unlocks.ALMANAC),
		"图鉴功能**仍然是解锁的**（业主的旧存档里它本来就是开的）")
	_check(bool(profile.unlocked_features.get("fusion", false)),
		"别的功能记号没被这次迁移弄丢（fusion 仍在）")

	# ── ③ 存档字段名：旧的 `unlocked_codex_entries` 要被搬过来 ────
	_check(profile.unlocked_almanac_entries.has("lawn"),
		"旧字段里的条目 `lawn` 已搬到新字段")
	_check(profile.unlocked_almanac_entries.has("fog"),
		"旧字段里的条目 `fog` 已搬到新字段")
	_check(profile.is_almanac_entry_unlocked("lawn"),
		"已解锁的场地**仍然可查看**")

	# ── ④ 幂等：再迁移一次，结果不变 ────────────────────────────
	var again: RefCounted = PlayerProfile.from_dict(profile.to_dict())
	_check(bool(again.unlocked_features.get("almanac", false)),
		"再迁移一次：`almanac` 仍在（幂等）")
	_check(again.unlocked_almanac_entries.has("lawn"),
		"再迁移一次：`lawn` 仍在（幂等）")
	_check(not again.unlocked_features.has("codex"),
		"再迁移一次：没有冒出 `codex`（幂等）")

	# ── ⑤ 新存档不该被迁移动到 ──────────────────────────────────
	var fresh: RefCounted = PlayerProfile.from_dict({
		"unlock_rules_version": 1,
		"unlocked_features": {"almanac": true},
		"unlocked_almanac_entries": {"lawn": true},
	})
	_check(bool(fresh.unlocked_features.get("almanac", false)),
		"**新格式**存档照常读入（不被迁移干扰）")
	_check(fresh.unlocked_almanac_entries.has("lawn"),
		"**新格式**存档的条目名单照常读入")

	# ── ⑥ 新写的存档里不该再有旧名字 ────────────────────────────
	var written: Dictionary = profile.to_dict()
	_check(not written.has("unlocked_codex_entries"),
		"写出去的存档**没有**旧字段名 `unlocked_codex_entries`")
	_check(not (written["unlocked_features"] as Dictionary).has("codex"),
		"写出去的功能名单里**没有**旧记号 `codex`")
	_check((written["unlocked_features"] as Dictionary).has("almanac"),
		"写出去的功能名单里有 `almanac`")

	print("[almanac-migrate-test] %s —— %d 项断言，%d 项失败"
		% ["OK" if _failed == 0 else "FAILED", _passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("[almanac-migrate-test] OK —— " + message)
	else:
		_failed += 1
		print("[almanac-migrate-test] FAIL —— " + message)
