# Firing Range + Warm Up (Plutonium BO2)

A custom multiplayer map for Plutonium Black Ops II with a built-in aim trainer called **Warm Up**: strafing bots, timed runs, personal bests and a live pace bar.

Everything runs through normal Plutonium mod files (a map zone, GSC scripts and menu Lua). No DLLs and no injection.

## Install

1. Download `firing_range.zip` from the [latest release](../../releases/latest) and extract it.
2. Drag the `firing_range` folder into:
   ```
   %LOCALAPPDATA%\Plutonium\storage\t6\mods\
   ```
   Paste that path into the File Explorer address bar. Create the `mods` folder if it isn't there. If you have an older `firing_range` folder, delete it first.
3. Optional: to use the custom bot names, drag `bots.txt` into `%LOCALAPPDATA%\Plutonium\storage\t6\`. If you already have a `bots.txt` there, it holds your own bot names for every mode, so keep yours or merge them.

## Play

1. Start Plutonium BO2 **Multiplayer**.
2. Open the **Mods** menu and load **firing_range**.
3. Press **FIRING RANGE** in the main menu. The map always loads in Team Deathmatch.

In game:

| Action | How |
|---|---|
| Full Warm Up menu | Pause menu > **WARM UP** |
| Quick menu | **Aim + Melee** |
| Start or restart a run | Hold **Use** (it also takes you back to the spawn) |
| Map brightness | Pause menu > **EXPOSURE** |
| Exact mouse sensitivity | Options > Controls > Look > **RAW SENSITIVITY** (0.01 steps) |

To go back to the normal game, leave the map and unload the mod. Settings the map changes (brightness, sky, bot behaviour, cheats) are restored when you return to the main menu.

## Warm Up features

- **Runs:** freeplay or timed runs, with an optional 3 second countdown. Each length keeps its own personal best.
- **Bots:** 1 to 10 bots with set health or unlimited health, and a respawn delay. They can use the near, middle or far third of the spawn area.
- **Bot styles:**
  - **Linear:** side to side.
  - **Random:** changes direction at random.
  - **Reactive:** also dodges when you aim at it.
  - **Free Roam:** moves all over the spawn area.
  - **Static:** stands still on a random spot and comes back somewhere new after each kill.
- **Movement extras:** speed, strafe length, direction changes, jumping, crouching, and whether bots face you or where they run.
- **Feedback:**
  - Hitmarkers and damage numbers.
  - The game's own kill feed.
  - Hit and kill sounds.
  - A PB pace bar that shows whether you are ahead of or behind your best run.
- **Stack counter:**
  - A plain kill counter, with or without a red outline.
  - Or a stacking score popup (+100, +200, +300...) as long as each kill comes within 1.4 seconds of the last. **OEM+** uses the game's own score popup.
- **Ammo:** normal, bottomless clip or infinite reserve. All snipers have 99-round magazines, so you can reload-cancel without running dry.
- **Handling:** Competitive adds Toughness, fast weapon swaps and unlimited sprint.
- **Stats:** score, accuracy, kills, time to kill and personal bests.

Bots need free player slots, so play in your own game, not on a full server.

## Repository

`firing_range/` holds the mod's scripts and menus exactly as they sit in the installed folder. The map zones (`firing_range.ff`, `mod.ff`, `at_aimtrainer.all.sabl`) are too large for the repo and are only in the release download.
