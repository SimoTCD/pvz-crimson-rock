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

## Architecture

Prefer data-driven design.

Separate:
- Game data
- Runtime game state
- Permanent player progression
- UI
- Gameplay logic

Avoid hardcoding individual creatures (plants, zombies, etc.), levels, and fusion recipes into unrelated scripts.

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