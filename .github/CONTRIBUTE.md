# How the Modifier Categories mod works

## The main constraint: no game code is replaced

Normally a ModLoader mod changes game behaviour with a **script extension**: it subclasses a game script and replaces its functions. Here that wasn't possible:

- **Script hooks don't work:** they need the game's script source, and the game only ships compiled scripts.
- **Extensions of `class_name` scripts break the game:**
  - The functions that matter live in scripts with a global class name: `Ingredient.addModifier`, `RunData.isMultiModifierEnabled`, and the tooltip code.
  - An extension takes over the script's path, and every script compiled afterwards fails with `Could not find class ...`.
  - Extending `ScoringCalculator` is known to crash the game this way. Extending `SauceCardV2` for the tooltips failed the same way, so that approach was dropped.

So **the mod replaces no game function.** 
It changes behaviour in three places through things the game already exposes: a pantry flag, a signal, and resource data.

## Hook 1: turning on stacking (the game's own switch)

`Ingredient.addModifier()` already checks `RunData.isMultiModifierEnabled()`, which reads the current pantry's `supportsMultiModifier` field. 
When it's true, the new modifier is added alongside the others; when it's false, it replaces the old one.

The Sorted Pantry (`sorted_pantry_res.gd`) is a subclass of the Overloaded Pantry's script. 
It's registered through the official mod API (`SushiaModContent.registerDeck`) with `supportsMultiModifier = true`. 

It also declares a new property, `enforceModifierCategories = true`. 
The game ignores it. 
My code reads it to decide whether the category rule is on. 
`Categories.is_active()` checks "is a run active, and does its pantry have this flag?", so any pantry can opt in, including pantries added by other mods.

## Hook 2: enforcing the rule (the `updated` signal)

**This is the key trick.** 
Every ingredient emits an `updated` signal whenever its modifiers change:
- `addModifier()` emits it at the end;
- assigning `ingredient.modifiers = [...]` emits it from the property's setter.

Every way the game adds a modifier (sauces, events, rewards, tools, starting decks) goes through one of those two.

The mod adds a small node, `category_enforcer.gd`, as a child of its mod entry point (`mod_main.gd`). 
The node:
1. Watches for a new run: it compares `RunData.getData()` each frame.
2. Connects to each ingredient in the run's master deck. It does this when the run starts, whenever the game emits `onMasterDeckChanged`, and in a fallback sweep every 0.5 seconds. 
   Each ingredient's `updated` signal gets connected to a handler.
3. In the handler, if the rule is on and the ingredient has two or more modifiers, it calls `resolve()`. 
   That walks the modifiers from newest to oldest, keeps the first one seen in each category, and writes the result back.

Signals fire synchronously, so the game's flow looks like this:
```
sauce used → addModifier(Aged) → [Spicy, Aged] → updated.emit()
                                                    └→ handler: Heat clash → [Aged]
→ the game continues and only ever sees [Aged]
```

The clash is removed before any game code reads the modifiers. 
Writing the list back emits `updated` again; the handler runs again, finds nothing to fix, and stops.

### Implementation details that matter:

- **Covers the whole round:** the round deck, hand and discard pile use the same ingredient objects as the master deck, so watching the master deck covers them.
- **No memory leak:** the handler is bound to a *weak reference* to the ingredient. 
  Binding the ingredient itself to its own signal would create a reference cycle, and the ingredient would never be freed.
- **Loaded saves are fixed:** the sweep also runs `enforce()` on every ingredient, so clashes that already exist get resolved.

**Known gap:** during scoring the game works on temporary copies of ingredients. If a modifier lands on a copy mid-scoring (Mutated spreading, for example), the real ingredient is fixed straight away, but the copy can hold both modifiers until that make finishes.

## Hook 3: tooltip text (swapping description data)

Both tooltips show translated description text:

- sauces: `Tr.tra(sauce.description)`
- modifier tags on an ingredient: `Tr.tra(mod.getDescription(ingredient))`

The tooltip code is in `class_name` scripts, so it can't be extended. 
But `tr()` has a useful property: **text that isn't a translation key comes back unchanged.**

So `category_text.gd` changes the *data*:
- **While the rule is on:**
  - Each categorised modifier's `description` (normally a key such as `MODIFIER_SPICY_DESC`) is replaced by its already-translated text plus `"\nCategory: Heat"`.
  - Each sauce that adds one fixed modifier gets the same treatment. 
    Its modifier is found through the sauce's `modifier` property, or a small table for Cryo Ponzu and Refreeze.
  - The original keys are stored.
- **When the rule turns off** (another pantry, the main menu, run ended), the original keys are put back.
- **If the player changes language,** the text is rebuilt.

The tooltip code runs unchanged and displays the swapped text. 
Mutated builds its description with its own `tr(description) + bonus`, so it keeps its live bonus line. 
Saves aren't affected, because sauces and ingredients store their resources by path, not by content.

**This is the one place the mod overwrites normal state:** it edits shared game resources in memory while the rule is on. 
That's why the text appears in every tooltip during a Sorted run (inventory, shop, rewards) and nowhere else.

## The category registry (`modifier_categories.gd`)

This is plain data plus pure functions. Categories come from three sources, in priority order:
1. **Explicit:** `register_vanilla()` assigns the ten vanilla modifiers to Temperature, Seasoning, Heat, Growth and Special. 
   Other mods can call `assign(id, category)`. 
   A hand-assigned category always wins.
2. **Automatic:**
   - Any modifier in `ResourcesDB.allModifiers` without a hand-assigned category is matched against ordered rules. 
     The rules use the formatting tags in its description: `{c:RETRIGGER}`, `{h}`, `{*f}`, `¥` and so on.
   - Those tags are the same in every language, so the result doesn't depend on the player's locale. 
     A test checks that the rules put all ten vanilla modifiers where the hand-made table does.
   - This is how another mod's modifier lands in a category with no change to that mod: one described as `{h}+5 hype{}` goes to Heat.
3. **Fallback:** if no rule matches, the modifier has no category and stacks with everything (Overloaded behaviour). 
   A wrong guess is never worse than vanilla.

The fail-safes:
- **Lazy evaluation:** categories are worked out when they're first read, so modifiers registered by mods that load later are still found.
- **Missing translations:** a modifier whose text isn't loaded yet is retried later instead of being mis-sorted.
- **Logging:** each automatic choice, and each hand-assigned id that no installed mod adds, is logged once.

## Testing

The game is closed source, so tests run headless with GUT against a decompiled copy of the game project. 
`scripts/run-tests.sh` copies the mod into the project as `res://mods-unpacked/ItsKaleb-ModifierCategories` and the repository's `tests/` folder as `res://modcat_tests`, runs GUT, and removes the copies again, so the project is left as it was found (see "Developing" below).

There are 21 tests covering:
- the rule itself;
- the Sorted and Overloaded pantries;
- direct assignment of modifiers, and the sweep fixing existing clashes;
- auto-categorising, phantom ids and missing translations;
- tooltip text applied and restored;
- the test loadout.

## Summary of how it touches the game

| What | How it hooks in | What it changes |
|---|---|---|
| Stacking | Game's `supportsMultiModifier` pantry flag | Nothing; it's a built-in feature |
| One per category | `Ingredient.updated` signal → write back the resolved list | Ingredients' modifier lists, right after each change |
| Tooltip lines | Swaps `description` on modifier and sauce resources | Shared resource text, only while the rule is on |
| Pantry, loadout | Official `SushiaModContent.registerDeck`, `onRunCreated` | Adds content; no vanilla code touched |

## Developing

The mod lives in `mods-unpacked/ItsKaleb-ModifierCategories/` and its tests in `tests/`. 
The scripts in `scripts/` are plain bash (Git Bash on Windows):

| Script | What it does |
|---|---|
| `scripts/build.sh [--debug] [out dir]` | Builds `build/ItsKaleb-ModifierCategories-<version>.zip` from the mod folder (`…-<version>-debug.zip` with `--debug`), then re-opens it and checks it. Uses `zip` if installed, otherwise bsdtar (Windows' built-in `tar.exe`). |
| `scripts/run-tests.sh [--debug] [name filter]` | Runs the GUT tests headless against a decompiled Sushiamo project. With `--debug`, tests the mod as a debug build. Installs GUT into that project first if it has none (needs `curl`). |
| `scripts/dev-install.sh [--debug] [--run]` | Builds (a debug build with `--debug`), then copies the zip into the game's `mods/` folder, removing any other zip of this mod (other versions, and the debug or release variant). `--run` also starts the game. The game must be closed manually to terminate the script. |

Settings, as environment variables:

| Variable | Used by | Default |
|---|---|---|
| `GODOT` | `run-tests.sh` | `godot` on `PATH`, else `.tools/godot/Godot_v4.6.1-stable_win64_console.exe` |
| `SUSHIAMO_PROJECT` | `run-tests.sh` | `decompiled/` (the folder holding the decompiled game's `project.godot`) |
| `SUSHIAMO_GAME_DIR` | `dev-install.sh` | `C:\Program Files (x86)\Steam\steamapps\common\Sushiamo` |

`.tools/`, `decompiled/` and `build/` are gitignored: no game files or build output are ever committed.

### Debug builds

GDScript has no build flags, so `--debug` edits the copy of the mod that gets zipped or tested; the source files never change. The lines it switches are listed in `scripts/debug-flags.sh` (one entry per line: file, committed text, debug text). Today there is one:

| File | Release (committed) | Debug |
|---|---|---|
| `sorted_pantry_res.gd` | `const TEST_LOADOUT := false` | `const TEST_LOADOUT := true` |

With the test loadout on, Sorted Pantry runs start with extra modified cards and one of each modifier sauce, and record no progress.

Keep those lines exactly as committed. A release build fails if any of them differs, so a debug setting can't ship by accident. To add another debug-only switch, add a line in the mod in its release form and a matching entry to `DEBUG_SWITCHES` in `scripts/debug-flags.sh`.
