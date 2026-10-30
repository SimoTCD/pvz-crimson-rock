# Project Rules

## Project
This is a small, non-commercial, offline, single-player 2D tower-defense game inspired by Plants vs. Zombies.

The game is temporarily named *Plants vs. Zombies: Crimson Rock* (referred to as PvZCR for simplicity).

The game is developed with Godot 4.7 and GDScript.

Target platforms:
- Windows PC
- Android

## Development philosophy

The project owner is primarily a game designer rather than a professional programmer.

Prioritize using Chinese when communicating with the project owner.

The programming architecture should therefore prioritize:

* simplicity
* readability
* maintainability
* reliability
* low development cost

Do not introduce unnecessary complexity.

It is not recommended to use C# or C++. Use them only when it is necessary and agreed by the project owner.
Do not introduce external plugins unless explicitly requested.

Prefer GDScript and built-in Godot features.

### Performance: the game must run smoothly on low-end machines

(Added in round 24 at the project owner's request: *"I expect this game to run smoothly
on low-end machines."*)

Target platforms are Windows PC **and Android**, so treat the weakest plausible device as
the baseline, not a high-end desktop. A cheap phone must not get hot or stutter because of
a gameplay feature.

What this means in practice:

* **No per-frame polling when an event will do.** Prefer a signal / a "changed" callback
  over "walk every entity every frame and compare". (Example: the display toggles in
  `gameplay/battle_ui.gd` emit `display_changed` instead of every creature polling the
  flag each frame — the steady-state cost is zero.)
* **Do the expensive math once, at the moment the answer is decided**, not every step.
  (Example: lobbed-projectile ballistics solve the whole trajectory in closed form at
  launch; the flight itself is two multiplications.)
* **Cache what is recomputed from the same inputs.** (Example: `core/text_metrics.gd`
  caches text measurements, so the shaped-text lookup costs one dictionary hit.)
* **Prefer O(1), or O(n) with small constants, over anything with an inner loop.**
* **Do not allocate inside a hot loop** (per physics step, per projectile, per creature):
  no per-step Dictionaries/Arrays unless they are reused.
* If a feature genuinely needs per-step work over every entity, say so explicitly in the
  design doc together with the measured cost.

A feature is not finished until it has been checked against this rule. A screenshot is not
evidence about performance; a measurement is.

## AI development rules

Before making major architectural changes:
- Explain the proposed change.
- Explain which existing systems will be affected.
- Wait for approval if the change is substantial.

For normal implementation tasks:
- Make the smallest reasonable change.
- Do not rewrite unrelated systems.
- Do not delete existing functionality unless explicitly requested.
- Preserve existing behavior unless the task requires changing it.

After making changes:
- Summarize modified files.
- Explain what was changed.
- Explain how the developer should test it.
- Report any assumptions or unresolved issues.
- **List the concrete items the project owner should test** (see "Every report ends with a test
  list" below). This is not optional.

## Architecture

Prefer data-driven design.

Separate:
- Game data
- Runtime game state
- Permanent player progression
- UI
- Gameplay logic

Avoid hardcoding individual creatures (plants, zombies, etc.), levels, and fusion recipes into unrelated scripts.

### One source of truth per concern (added in round 41)

Several concerns in this project have exactly **one** place to change, and adding a second one is a
defect. Before touching any of these, edit the file in the right-hand column — not the call sites:

| Concern | The only place |
| --- | --- |
| **Font styles** (which bundled font files a style falls back through, per language) | `core/fonts.gd` -> `SLOTS` (plus `STYLES` / `STYLE_HINT`); the files themselves live in `res://fonts/`. How to add or replace a font: `docs/FONT_GUIDE.md` |
| **Drawing any text** (wrap, line spacing, ink-centred alignment, outline) | `core/text_draw.gd` (see `docs/STYLE_GUIDE.md` 2.4) |
| **Transient player hints** (how long a hint stays and how it fades) | `core/fading_message.gd`; **in-battle hints** (why-can't-I-plant / no-plant-food, round 60 onward) are `ui/level_tip.gd` |
| **Lawn row and bare-dirt row colours** (fill + grid stroke; *which* row is dirt is `LevelData.is_lawn_row()`, never a second list) | `ui/debug_paint.gd` -> `COLOR_LAWN` / `COLOR_LAWN_STROKE` / `COLOR_DIRT` / `COLOR_DIRT_STROKE` (see `docs/STYLE_GUIDE.md` 3.3 / 6.21) |
| **Wave progress bar colours** (fill green, normal-wave 33% white tick, flag-wave pale-yellow tick, red flag, dark border) | `ui/wave_progress_bar.gd` -> `COLOR_FILL` / `COLOR_TICK` / `COLOR_TICK_FLAG` / `COLOR_FLAG` / `COLOR_BORDER` (round 62; see `docs/STYLE_GUIDE.md` 3.3 / 6.20 / 6.22) |
| **In-battle tip box paddings** (top / bottom, independent; the gap to the screen bottom is `BOTTOM_MARGIN`, a third thing) | `ui/level_tip.gd` -> `PAD_TOP` / `PAD_BOTTOM` (round 62; see `docs/STYLE_GUIDE.md` 6.20 / 6.22) |
| Cooldown tiers (`none` / `fast` / ...) | `core/cooldowns.gd` |
| Damage type list and its bright/dark colours | `core/damage_types.gd` |
| Explosion geometry and hit tests | `core/effects.gd` |
| Values that a level or plant may override | the `@export` field's **default** in `core/data/*.gd`, not the `.tres` files |

Two consequences worth writing down:

- **A style never carries a weight or a size.** `Fonts.of_style(style, weight)` picks the family
  chain, the caller picks the weight and the font size. Putting a weight into `SLOTS` makes
  "change the weight here" a two-place edit.
- **Renaming a data field is not a plain rename.** `.tres` files that still use the old name do not
  error: Godot silently ignores unknown properties, so the value becomes the default. Add the old
  name to `tools/verify_data.gd`'s `RETIRED_FIELD_NAMES` table **in the same round** (that is how
  `plant_food_per_wave` -> `plant_food_this_wave` was made safe in round 41), and update every
  `.tres` plus `docs/ADDING_CONTENT.md`.

## Testing

Every implemented feature must have a simple way to verify that it works.

When fixing a bug:
1. Identify the likely cause.
2. Make the smallest reasonable fix.
3. Explain how to reproduce the bug.
4. Explain how to verify the fix.

## Communication

The developer does not need extensive programming tutorials unless requested.

Use plain language when explaining technical issues.

When technical terminology is necessary, briefly explain what it means in the context of this project.

### Every report ends with a test list

(Added in round 27 at the project owner's request: *"以后汇报工作时请告诉我有哪些东西需要测试，
并且把「每次汇报工作时汇报建议用户测试的具体项目」这个原则写进工作原则文档里。"*)

The project owner is a game designer, not a programmer: they verify the work **by playing the
game**, not by reading diffs. A report that does not say what to try leaves the owner guessing,
and a feature that nobody played is not finished.

Therefore **every work report must end with a list of concrete things the owner can test**:

* one line per item, written in the owner's terms (`按 F5`、`点卡槽`、`种在第 0 行`), not in
  code terms (`_effective_row_offset()`);
* say **how to launch it** (which key, which command-line flag, which file to edit) and
  **what to look at** ("第 0 行应该有两颗豌豆、第 1 行一颗");
* include the **expected result** so a deviation is obvious — and say what a failure would
  look like;
* keep the items the owner genuinely needs to judge: **feel, balance and visual results**.
  Anything already provable headlessly has been proven; do not push that work onto the owner.
* if an item can only be judged in a real window, say so explicitly (`--headless` never draws,
  see the "Verification and safety" section).

The generic verification numbers (assertion counts, `--verify` exit code, gate results) still
belong in the report — but as **supporting evidence**, not as a substitute for the test list.

## Session handoff and context economy

### Write conclusions into the docs, not into the chat

**At the end of every work session, write the conclusions and decisions into
`docs/GAME_DESIGN_DETAILED.md`.** Only the parts worth keeping — but do write them.

Rationale: the conversation history is not a reliable or cheap form of project memory.
It is long, it contains dead ends, and it is expensive to carry into a new session.
The documentation is the project's memory. A new session only needs to read
`GAME_DESIGN_DETAILED.md` (plus `PROJECT_RULES.md` and the code) to be fully productive.

What belongs in `GAME_DESIGN_DETAILED.md` at the end of a session:

- **Confirmed rules and decisions** (with the reason, so they are not re-litigated).
- **Measured facts** from real tests (numbers, not impressions).
- **Approaches that were tried and rejected**, one line each, with the reason.
  This is the highest-value content: it stops the next session from repeating the work.
- **Changes to the implementation state** (section 16).
- **New open questions** for the project owner.

What does **not** belong there:

- Narrated step-by-step history of the session.
- Code that already exists in the repository.
- Anything that is really just chatter.

### Keep each session focused

- **One task per session.** Finish it, write the conclusions to the docs, then start a new
  session for the next task. Do not let unrelated work accumulate in one conversation.
- **Do not paste long logs, screenshots, or file dumps into the conversation.** Write them to
  files and report only the conclusion. Verification output belongs in the terminal and in
  the docs, not in the chat.
- **Report only what changed and why**: files touched, reason, how to verify, assumptions,
  unresolved issues. Do not restate the process.
- **When handing off, hand off by document, not by conversation.** The handoff prompt should
  point at `GAME_DESIGN_DETAILED.md` and the code, not summarize the whole history.

### Verification and safety

- **Prefer headless verification.** Use
  `Godot_v4.7-stable_win64_console.exe --headless --path <project>`. For geometry and numeric
  questions, printing measured values is usually more reliable and cheaper than taking
  screenshots.
- **Do experiments in a temporary copy of the project**, never in the working project.
- **If a GUI instance must be launched**: launch exactly one, remember its PID, set an explicit
  timeout, and kill only that PID. **Never** clean up by process name such as
  `Get-Process -Name "Godot*" | Stop-Process` — this has already killed the project owner's
  running Godot editor once.
- **PowerShell scripts in the project root cannot be run directly** (execution policy rejects
  unsigned scripts). Copy the script to `%TEMP%` first, or run it with `powershell -File`
  from a copy. This applies to `tools/*.ps1`.
- **If Godot's `user://` directory is not writable**, the engine dies with `signal 11`
  right after printing `Failed to open 'user://logs/...'`. `--import` may still succeed, so
  a broken `--check-only` / `--script` run can look like a script error when it is really a
  permissions problem. Check whether the path in the message is writable before debugging code.
- On this machine PowerShell is **5.1**: no ternary operator (`?:`), and never rewrite source
  files containing Chinese text with `Get-Content -Raw` + `Set-Content` (it corrupts them to
  mojibake). Use `[System.IO.File]::WriteAllText($p, $t, (New-Object System.Text.UTF8Encoding($false)))`.

### Documentation hygiene

- `GAME_DESIGN_DETAILED.md` records **confirmed** rules only. Anything not yet decided goes in
  its "open questions" section — never present a guess as a rule.
- Keep a change log at the end of that document; one line per session is enough.

### Keep the living documents current

(Added in round 35 at the project owner's request: *"我预期这个文档可以在每次 AI 更新了别的东西
导致这个文档里的内容失效或过时的时候也被这个 AI 自动更新"*, and *"HANDOFF_PROMPT.md 也期望被你
更新，以及可以被自动更新（修改工作原则文档来让能读到它的 AI 记得去更新它）"*.)

Five documents are part of the deliverable, not notes about it. Each one has an owner, a
trigger, and a rule:

| Document | What it is | It must be updated... |
| --- | --- | --- |
| `docs/GAME_DESIGN_DETAILED.md` | the design record: confirmed rules, measured facts, rejected approaches, open questions | continuously, and at the end of every round (see above) |
| `docs/ADDING_CONTENT.md` | the **operational manual**: how to add a plant / zombie / level, and every data field with its type and default | **in the same round** as any change to a data field, a default value, an enum token, a behaviour token, or a data directory |
| `docs/HANDOFF_PROMPT.md` | the entry point the **next** session reads first: status, lessons, next tasks | **at the end of every round**, before the report is written |
| `docs/STYLE_GUIDE.md` | the "I want to change X, which file do I touch" table for **text / fonts / outlines / colours** | **in the same round** as any change to a font style, a text-drawing entry point, a hint's timing or colours, or a per-component colour/size constant (round 41) |
| `docs/LAUNCH_ARGUMENTS.md` | every launch parameter (engine flags, `--` user arguments, tool-script switches) and what it does (round 49) | **in the same round** as any change to a command-line argument, a demo entry point, or a tool script's parameters |

Rules:

- **A round is not finished while one of these contradicts the code.** When a document and the
  code disagree, the code wins — and the document is corrected **in that same round**, not in a
  later one. Reporting a feature while leaving the manual stale is a defect, not a shortcut.
- **Never hand-edit the generated block** in `docs/ADDING_CONTENT.md` (between
  `<!-- FIELDS:BEGIN -->` and `<!-- FIELDS:END -->`). Regenerate it instead:
  `Godot_v4.7-stable_win64_console.exe --headless --path <project> --script res://tools/update_doc_fields.gd`
- Adding a **new data class** (a new `core/data/*.gd`) or a new directory of behaviour tokens
  means: add it to `tools/update_doc_fields.gd`'s `CLASSES` list, mention it in the manual's
  prose, and list it in `HANDOFF_PROMPT.md`'s status table — all in the same round.
- The task list in `docs/HANDOFF_PROMPT.md` and the roadmap in `docs/GAME_DESIGN_DETAILED.md`
  must agree. Moving an item means updating both.
- New lessons (bugs, gotchas, rejected approaches) go **first** into
  `HANDOFF_PROMPT.md` section 4 with the round number, because that is what the next session
  reads before touching the code.