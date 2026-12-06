# Enemy-mod compatibility probe

Checks how enemy mods from the portal behave on Planet Workshop planets (see docs/enemy-factions-plan.md).
Not part of `tools/run_tests.sh`: it needs the real mods (about 1.5 GB) and takes several minutes.

    python3 -I tools/compat/deps.py ZombieHordeFaction erm_zerg      # the mods plus everything they require
    tools/compat/get_mods.sh $(python3 -I tools/compat/deps.py ZombieHordeFaction)
    tools/compat/survey.sh zombie ZombieHordeFaction                  # -> ~/.cache/planet-workshop-compat/survey-zombie.txt

`pw-survey` (the probe mod) prints `SURVEY` lines: `faction <control> <entity[type,force,mod]...>`,
`generated <control> <name@force=count...>` (18 chunks around the centre of a surface with a Planet Workshop
planet's map gen, that faction's control at 3), `spawner-without-autoplace`, `segmented-unit` and `planet` lines.
Downloads and work folders live in `$PW_COMPAT_DIR` (default `~/.cache/planet-workshop-compat`), never in the repo.
