# Plan: enemies from other mods (1.1.0 → 1.1.1)

Started from the portal thread "Support other factions or enemy types." (8mobius8, Dec 2026). They named
ZombieHordeFaction, ArmouredBiters and Electric_flying_enemies. We promised a patch for **Monday AWST** (Dec 7).
The goal grew (Dec 6): make **as many enemy mods as possible** work on Planet Workshop planets.

## Contents

1. What we tested, and how
2. Results, mod by mod
3. How enemy mods work: six kinds
4. Bugs found in the current release (1.0.4)
5. The plan, release by release
6. Tests and the compat tool
7. Decided / still open

---

## 1. What we tested, and how

We downloaded 21 enemy mods for Factorio 2.1, plus their dependencies (1.5 GB, in ~/.cache/planet-workshop-compat/mods), and read
their code. Then we loaded each one **headless next to Planet Workshop 1.0.4** with a small probe mod (`pw-survey`,
kept in `tools/compat/`). For each mod the probe:

- lists every entity, of **any** type, whose autoplace names a force other than neutral or player, grouped by
  autoplace control (so each group is a "faction");
- lists nests that have no autoplace, segmented units (demolisher-style enemies), and each planet's enemy controls,
  territory and pollution type;
- for each faction, makes a surface with **a Planet Workshop planet's real map gen** (Verdant from the test planets),
  with that faction's control and entities in place of the vanilla enemies, generates 18 chunks around the centre,
  and **counts what appeared, by name and force**.

## 2. Results, mod by mod

"Generated" = nests and worms that appeared on a Planet Workshop planet in the probe (radius 18 chunks,
frequency/size 3). Vanilla biters for comparison: 844 nests, 641 worms.

| Mod | Faction (control → force) | Generated on our planet | Works today (1.0.4)? | With this plan |
|---|---|---|---|---|
| **Zombie Horde - Faction** | `zombie_base` → `zombie` | 1068 zombie nests | no | yes: own faction (1.1.0). The `zombie` force is made by the game when the first of its nests is generated (not at game start, as first thought: checked in the factions suite), so no setup is needed |
| **Armoured Biters**, nest setting on | `enemy-base` → `enemy` | 285 armoured nests next to 531 vanilla ones | no (only vanilla nests are placed) | yes: Biters takes every nest on `enemy-base` (1.1.0) |
| Armoured Biters, default | units in vanilla nests | - | yes | yes |
| **Fulgoran enemies** | `electric_enemies` → `enemy` | 67 robot bases (34 flying, 33 walker) | no | yes, own faction. Vault guardian and resonance shards are scripts that only run on surfaces named "fulgora": they won't happen here (designer note) |
| **Frost Biters** | `frost_enemy_base` → `enemy` | 742 nests, 724 worms (only where temperature < 16) | no | yes, own faction; needs a cool planet (check, 1.1.1) |
| **Explosive Biters** | `hot_enemy_base` → `enemy` | 517 nests, 479 worms (only where temperature > 16) | no | yes, own faction; needs a warm planet |
| **Toxic Biters** | `enemy-base` → `enemy` | 100 toxic nests, 97 worms (only where `aux` > 0.65) | no | yes, through Biters. Its "remove vanilla nests" setting is handled by finding nests at the end of loading |
| **Arachnids (enemy force)** | `enemy-base` → `enemy` | 414 arachnid nests (only where moisture < 0.49) | no | yes, through Biters |
| **5Dim's New Enemies** | `enemy-base` → `enemy` (110 entities) | 5d nests and worms of every type | **crashes** (see 4) | yes, through Biters, once the crash is fixed |
| **Bob's Enemies** | `enemy-base`, but its 30+ spawners have probability `"0"` | vanilla nests only | **crashes** (see 4) | the crash is fixed. Its factions are swapped in by a script **on Nauvis only**, so our planets get vanilla nests (with Bob's units in them). Note in the designer |
| **ERM Zerg** | `enemy_erm_zerg-enemy-base` → `enemy_erm_zerg` | ~1,600 buildings (hives, spires...) | no | yes, own faction; ERM's AI runs on any planet with an `enemy-base`/`enemy_base` control |
| **ERM Protoss** | `enemy_erm_toss-enemy-base` → `enemy_erm_toss` | ~1,500 buildings | no | yes, own faction |
| **ERM Red Army** | `enemy_erm_redarmy-enemy-base` → `enemy_erm_redarmy` | ~2,400 buildings and turrets | no | yes, own faction |
| ERM itself | swaps vanilla biters for its own `enemy--biter-spawner--1`...; moves pentapods to force `enemy_pentapod` | ERM's own biters | **no: Biters places the vanilla names, which ERM has taken out** | yes: Biters = every nest on `enemy-base` |
| **Silba's Replicators** | `replicator_nests` → `replicators` (the core is a **lightning-attractor**, not a spawner) | 10 replicator cores | no | yes, own faction, provided discovery looks at every entity type |
| **Rampant (Fixed)** | none of its own: its AI takes over vanilla nests on any surface with an enabled enemy control, using its "others" planet setting | 1002 nests (Rampant's own variants) | yes | yes |
| **Big Monsters** | none: random monster events, only on planets in its list (`fulgora`, `gleba`, `vulcanus`); adds `mf_*-demolisher` segmented units and two worms on `enemy-base` | vanilla | partly (its worms don't appear) | yes: worms through Biters; opt-in "Big Monsters events" via its remote `add_planet` (1.1.1) |
| **Behemoth Enemies** | adds `behemoth-demolisher`, which its script adds to every surface with territory | - | yes (on demolisher planets) | yes |
| **Phoenix** | flying unit in the vanilla nests | - | yes | yes |
| Carna Assets - Enemies | no autoplace at all (the Carna planet mod places them) | nothing | - | not possible without the Carna mod; leave out |
| Planet Generator: Challenge | an add-on for another planet mod; gives each generated planet its own enemy family | - | - | idea source only (see 5, later) |

**In short:** of the 17 mods that add enemies to planets (the three ERM races counted separately, Carna and
Planet Generator left out), **3 work fully today** (Rampant, Behemoth, Phoenix), Armoured Biters only in its default
mode, and **2 stop the game from loading** (Bob's, 5Dim). After 1.0.5 + 1.1.0, **14 work fully**, Big Monsters' events
follow in 1.1.1 (15), and 2 work partly (Fulgoran without its Fulgora-only scripts, Bob's with vanilla nests).

## 3. How enemy mods work: six kinds

1. **Units in the vanilla nests** (Armoured default, Phoenix, Bob's units). Already work.
2. **New nests on the biter control** `enemy-base` (Armoured nest, Toxic, Arachnids, 5Dim, Big Monsters' worms,
   ERM's own biters). Fixed by "Biters = every nest on `enemy-base` at the end of loading".
3. **A separate faction with its own control** (Zombie Horde, Frost, Explosive, Fulgoran, ERM races, Silba's).
   Found automatically; one row each in the new Enemies list. **Grouped by control, not force**: Frost,
   Explosive and Fulgoran all use force `enemy`.
4. **Territory enemies** (segmented units: vanilla demolishers, Behemoth, Big Monsters' `mf_*`, ERM's nydusworms on
   Char). Pickers in 1.1.1.
5. **AI and event mods** that act on surfaces by script (Rampant, Big Monsters, ERM's AI, Bob's Nauvis factions,
   Fulgoran's vault guardian). Either automatic (Rampant, ERM: they look for an enemy control), opt-in through a
   remote interface (Big Monsters), or impossible (scripts that check the surface name for "nauvis"/"fulgora").
6. **Nests a planet mod places itself** (Carna). No autoplace, so we can't place them. We don't offer
   "nests without autoplace" either: the probe found 860 of them (ERM boss labs, Rampant's variants, Silba's
   evolution stages, Toxic's infected ships), almost all script-only. Placing them would break those mods.

**Noise that reads the land.** Frost (temperature < 16), Explosive (> 16), Toxic (`aux`), Arachnids (moisture) and
optionally Armoured (moisture/temperature) only nest where the planet's noise allows. Our planets do vary these
(Verdant got plenty of each), but a hot planet can end up with **no** Frost nests at all. The only check that's
right for every mod is to **count**: generate a ring of chunks on a hidden scratch surface with the planet's map gen
and count nests per faction, the same thing the probe does (1.1.1, "Count enemies").

## 4. Bugs found in the current release (1.0.4)

1. **CRASH at game load: Bob's Enemies or 5Dim's New Enemies + any Planet Workshop planet with biters.**
   `Error while running setup for space-location prototype "pw-verd0005" (planet): behemoth-worm-turret (entity)
   does not have an autoplace specification.` Those mods remove the vanilla behemoth worm's autoplace, and
   `catalog.ENEMIES.biters` names it in `autoplace_settings`. The player's whole game won't start. Bob's Enemies has
   286k downloads.
   **Fix:** the mapgen lookup only accepts entities (and decoratives) that **have an autoplace**, everywhere
   (enemies, plants, rocks, decorations). That protects us against any mod that removes an autoplace.
2. **Modded nests on `enemy-base` never appear** (Armoured nest, Toxic, Arachnids, 5Dim, ERM's biters): Biters is a
   fixed list of vanilla names. With ERM, a "biters" planet ends up with **no** biters, because ERM removes the
   vanilla nests' autoplace (and with the crash fix above we'd skip them silently).

## 5. The plan, release by release

("1.0.5" below = the crash fix; it ships as part of 1.1.0.)

### The crash fix (ships inside 1.1.0, decided)

- Mapgen lookup: `L.entity(name)` / `L.decorative(name)` return false unless the prototype has an autoplace (data
  stage: `data.raw[...].autoplace`; designer: `autoplace_specification`). Missing ones go through the existing
  `missing` problem. Problem text for this case: "left out: another mod removed its natural placement".
- Test: the fake test mod (6.1) removes `behemoth-worm-turret`'s autoplace; a biters planet must load with a
  problem line. Plus a compat run with Bob's and 5Dim.

### 1.1.0: factions (Monday)

**Part 1: find factions** (`lib/factions.lua`, used by the data stage and the designer)
- Scan **every entity type** (Silba's core is a lightning-attractor) for an autoplace whose force isn't `neutral`
  or `player` (Space Age's `fulgoran-ruin-attractor` is on `player`). Group by control; no control → its own group
  named after the entity's mod.
- Skip entities whose probability expression is literally `"0"` (Bob's: placed by script). A faction left with no
  nests isn't offered.
- Run it **after every other mod**, so its result is what's really there. Data stage: Planet Workshop builds its
  planets in data-updates, so move the enemy part of the build into data-final-fixes (like the temperature
  re-clamp), or depend on nothing and read controls lazily. Runtime: `prototypes.get_entity_filtered` +
  `autoplace_specification`.
- Faction record: `id` = control name (stable, portable), `force`, `nests`, `worms`, `others` (Silba's core),
  `pollutant` (from nests' `absorptions_per_second`), `mod` (get_history), display name = the control's localised
  name, falling back to the mod title.
- Vanilla handling stays: **Biters = the `enemy-base` group** (vanilla, ERM, Armoured, Toxic, 5Dim, Arachnids...),
  **Pentapods** keep their own nest noise (with ERM they're on force `enemy_pentapod`: fine, the force comes from the
  prototype), **Demolishers** keep their territory expression.

**Part 2: planet code** (`spec.lua`, backward compatible)
- New optional `enemies.factions = {{id = "<control>", amount = n}, ...}` (up to 4).
- Still write `enemies.kind`/`amount` = the closest vanilla choice, so **older mod versions load new codes as
  biters**. Old codes become a one-entry list.
- A faction's mod goes into the code's `mods` list (existing `needs-mod` warning). Missing at load → left out with
  a problem line, and the planet still loads (decided).

**Part 3: loader and map gen** (`mapgen.lua`, `build.lua`)
- For each faction: control in `autoplace_controls` (frequency = size = amount, **richness 1**, which Rampant needs
  to be above 0), entities in `autoplace_settings.entity`.
- One `pollutant_type` per planet: the one most factions absorb. Factions that absorb another kind still nest but
  won't be drawn by pollution → warning. Factions that absorb nothing (Silba's) don't count.
- ERM and Rampant need nothing extra: an enabled enemy control is how they find a planet.

**Part 4: designer** (`gui.lua`, `checks.lua`, `share.lua`, locale)
- Enemies section = a list: "Add enemies" dropdown (vanilla first, then by mod), one row per faction (name, "from
  <mod>", amount slider, remove).
- Checks: **pollution-mismatch** (warning); **needs-mod** (as now); **known script limits** (note, from a small
  table in `lib/compat.lua`: Fulgoran's vault guardian is Fulgora-only, Bob's factions are Nauvis-only); the
  existing pentapods-need-slime check stays.
- Preview and test play use the same map gen, so modded nests show up there. Test play: make `pw-test-<player>`
  an enemy of every faction force (the probe showed ERM creates `enemy_erm_*` and `enemy_pentapod` at start; check
  their ceasefire flags).
- Share card: faction names.

### 1.1.1: territory, counts and mod hooks (the week after)

- **Territory pickers:** a "Territory" row picks segmented units from any mod (vanilla, Behemoth, Big Monsters'
  `mf_*`, ERM's nydusworms). Code: `enemies.territory = {units = {...}, amount = n}`. Behemoth's script already adds
  its unit to any planet with territory, so we don't list it twice.
- **Count enemies** (designer button + check): generate a ring at 300-600 tiles on a hidden, peaceful scratch surface
  with the planet's map gen, count nests per faction, and report: "Frost biters: none: this planet is too warm for
  them", "Zombies: about 40 nests per km²". This is the probe's method, so it works for any mod, including noise
  that reads temperature, moisture or `aux`. It's slow (seconds), so it runs only on the button, with "Counting...".
- **Mod hooks** (`lib/compat.lua`, one entry per mod, only when that mod is active):
  - Big Monsters: checkbox "Big Monsters events" → `remote.call("bigmonster", "add_planet", name)` on game start
    and on_configuration_changed (its list lives in its storage).
  - ERM: checkbox "Let ERM's AI run here", default on; off = `data.raw['mod-data']['ERM_surface_exclusions']`
    (ERM's documented opt-out; needs `(?)enemyracemanager` in info.json).
  - Silba's Replicators: works as a faction. Its own per-planet startup setting doesn't know our planets, and
    doesn't need to.
  - Rampant: nothing to do. Its "others" planet setting covers our planets; mention it in the hint.
  - Peaceful Planets (per-planet enemy behaviour): not tested yet. Check it lists our planets.

### Later (ideas, not promised)

- **Planet Workshop as an ERM-style "home planet"**: a faction's planet gets more of it, and attacks other planets
  (ERM's interplanetary attacks already pick from planets with its control: test it).
- **Per-planet enemy strength** (evolution start/speed, like Planet Generator: Challenge's danger levels). That needs
  runtime scripts per surface; check overlap with Rampant/ERM first.
- A portal-page section, "Works with": the table from 2.

## 6. Tests and the compat tool

1. **`tests/pw-faction`** (a fake mod, deterministic, no third-party mods): its own control and force, one nest,
   one worm and one non-spawner entity (a lightning-attractor, like Silba's); one nest on `enemy-base`; a
   probability-`"0"` spawner; it removes `behemoth-worm-turret`'s autoplace (the 1.0.5 crash). Suites: `factions`,
   `codec` (old codes ↔ new codes), `added` (nests generate on the right force), `designer` (add/remove through real
   GUI elements, round trip), `checks`, `existing` (missing faction mod → problem line), fuzz.
2. **`tools/compat/`**: the probe mod (`pw-survey`) plus `survey.sh <label> <mods...>` and `get_mods.sh`
   (downloads with the game's portal login). A `compat_enemies.sh` runs every mod in the table and prints a short
   pass/fail table. Run it before each release; it isn't part of `run_tests.sh` (1.5 GB of mods, several minutes).
3. **One real-game look** (with the developer's OK, real input): Zombie Horde + ERM Zerg in the designer: the list,
   the preview, test play attacks.

## 7. Built (1.1.0, Dec 6)

Built as planned, with these differences:
- No problem line for the behemoth worm with Bob's / 5Dim: the factions are found in data-final-fixes, and an entity
  without an autoplace is never part of one, so it isn't listed at all. The general safety net (anything a planet
  lists that lost its autoplace is left out with "placement-removed") covers trees, rocks, decorations and tiles.
- Planets are still built in data-updates, without enemies; `build.finish_all` (data-final-fixes) finds the factions
  (stored in the "planet-workshop-factions" mod-data for the designer) and adds each planet's enemies.
- Tests: the `factions` suite with the fake mod `tests/pw-faction`; real mods: `tools/compat/compat_enemies.sh`.
- Also fixed: a modded nest in a hand-made start area went back on the neutral force.

## 8. Decided / still open

**Decided (Dec 6):** several factions per planet (up to 4); a missing faction mod = left out with a problem line;
territory pickers in 1.1.1; Claude may download portal mods for this work (into ~/.cache/planet-workshop-compat, never
~/.factorio/mods); the goal is as many enemy mods as possible.

**Decided (Dec 6, second round):**
1. The crash fix ships **inside 1.1.0 on Monday** (no separate 1.0.5).
2. **"Let ERM's AI run here"** checkbox: yes, in 1.1.1, on by default.
3. A short **"Works with"** list on the portal page: yes.
4. `tools/compat/` (the probe and scripts) is committed; the downloaded mods live in
   `~/.cache/planet-workshop-compat/mods`, never in the repo.
