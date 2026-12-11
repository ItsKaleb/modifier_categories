# License

Modifier Categories is distributed under two licenses:

1. **Part 1 (MIT License)** covers the original work in this repository.
2. **Part 2 (Panello Games Mod Template License)** covers parts derived from the official Sushiamo mod template.

Where the two overlap, Part 2 takes precedence.

---

## Part 1 — MIT License (original Modifier Categories work)

Copyright (c) 2026 ItsKaleb

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

---

## Part 2 — Panello Games Mod Template License (template-derived parts)

Parts of this repository are based on the official Sushiamo mod template:
https://github.com/PanelloGames/SushiamoModTemplate-Official

No file is copied from the template. The parts based on it are:

- the format of `mods-unpacked/ItsKaleb-ModifierCategories/manifest.json`;
- the structure of `mods-unpacked/ItsKaleb-ModifierCategories/mod_main.gd` (the `_init()` / `_ready()` mod lifecycle), which follows the template's examples.

These parts remain under the template's license. Its text is reproduced below without changes, as that license requires.

```
You are granted permission to use, copy, modify, and distribute these files solely for the purpose of creating mods for the game "Sushiamo".
Any modified or distributed versions of these files must retain this original copyright notice and license text.

NON-COMMERCIAL RESTRICTION:
You may NOT use these files, or any modified version of these files, for any commercial purpose. This includes, but is not limited to:
- Selling the mod.
- Locking the mod behind a mandatory paywall, subscription service (such as Patreon or Ko-fi), or early-access tier.
- Using this code in a standalone commercial game.
- Integrating this code into another game.

TERMINATION:
Panello Games reserves the right to revoke this permission at any time, if the modification contains offensive, malicious, or harmful content.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
```

### What this means in practice

- **Modifier Categories as a whole is non-commercial.** The packaged mod (`ItsKaleb-ModifierCategories-*.zip`) must not be sold, paywalled or locked behind early access.
- You may reuse the mod's **original** code under the MIT License (Part 1). This includes the category rule and registry (`modifier_categories.gd`), the enforcer (`category_enforcer.gd`), the tooltip text swap (`category_text.gd`), the Sorted Pantry logic, the scripts in `scripts/`, the tests and the documentation.

---

## Third-party notices

- *Sushiamo*, its code, art and other assets belong to Panello Games. 
- GodotModLoader is MIT-licensed and ships with the game. It isn't included here.
- GUT (Godot Unit Test) is MIT-licensed. It is not included here; `scripts/run-tests.sh` can download it into your local test project.
- Modifier Categories is an unofficial fan mod. Panello Games does not endorse or affiliate with it.
