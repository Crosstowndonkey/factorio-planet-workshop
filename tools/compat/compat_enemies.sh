#!/bin/bash
# Enemy-mod compatibility check: for each real enemy mod in the table below, loads Planet Workshop + that mod (and
# what it requires) + a planet with that mod's faction, headless, and prints one line: did the game load, which
# factions were found, and what generated on the planet. Run before each release (not part of run_tests.sh: it needs
# the downloaded mods, see get_mods.sh, and takes several minutes).
# Usage: tools/compat/compat_enemies.sh [label ...]      (default: every row) -> also $PW_COMPAT_DIR/compat-<label>.txt
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DIR="${PW_COMPAT_DIR:-$HOME/.cache/planet-workshop-compat}"
FACTORIO="${FACTORIO:-/mnt/GamingSSD/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
# label | mods (their required mods are added) | the planet's factions (ids, each at 200%) | more "enemies" fields (JSON)
TABLE='
zombie|ZombieHordeFaction|zombie_base
armoured|ArmouredBiters|enemy-base
fulgoran|Electric_flying_enemies|electric_enemies
frost|Cold_biters|frost_enemy_base
explosive|Explosive_biters|hot_enemy_base
toxic|Toxic_biters|enemy-base
arachnids|Arachnids_enemy|enemy-base
5dim|5dim_enemies|enemy-base
bobs|bobenemies|enemy-base
erm-zerg|erm_zerg|enemy_erm_zerg-enemy-base
erm-toss|erm_toss|enemy_erm_toss-enemy-base
erm-redarmy|erm_redarmy|enemy_erm_redarmy-enemy-base
erm-biters|enemyracemanager|enemy-base
silbas|silbas-replicators|replicator_nests
rampant|RampantFixed|enemy-base
bigmonsters|Big-Monsters|enemy-base
behemoth|behemoth-enemies|demolishers
behemoth-only|behemoth-enemies||{"factions":[{"id":"demolishers","amount":6,"units":["behemoth-demolisher"]}]}
bigmonsters-events|Big-Monsters|enemy-base|{"big_monsters":true}
erm-off|erm_zerg|enemy_erm_zerg-enemy-base|{"erm":false}
phoenix|phoenix|enemy-base
mixed|ZombieHordeFaction Cold_biters erm_zerg|zombie_base,frost_enemy_base,enemy_erm_zerg-enemy-base,enemy-base
'
WANT=" $* "
echo "$TABLE" | while IFS='|' read -r label mods ids more; do
  [ -z "$label" ] && continue
  [ "$WANT" != "  " ] && [[ "$WANT" != *" $label "* ]] && continue
  W="$DIR/work-compat-$label"; \rm -rf "$W"; mkdir -p "$W/mods" "$W/write"
  ln -s "$ROOT/planet-workshop" "$W/mods/planet-workshop"
  ln -s "$ROOT/tools/compat/pw-compat" "$W/mods/pw-compat"
  mkdir -p "$W/mods/pw-codes"; \cp -f "$ROOT/tests/pw-codes/"* "$W/mods/pw-codes/"
  python3 -I - "$ROOT/tests/planets/verdant.json" "$ids" "$W/planet.json" "${more:-{\}}" <<'PY'
import json, sys
p = json.load(open(sys.argv[1])); p["id"] = "comp0001"; p["name"] = "Compat"
p["enemies"] = {"factions": [{"id": i, "amount": 2} for i in sys.argv[2].split(",") if i]}
p["enemies"].update(json.loads(sys.argv[4]))
json.dump(p, open(sys.argv[3], "w"))
PY
  python3 "$ROOT/tools/make_code.py" "$W/planet.json" --lua "$W/mods/pw-codes/codes.lua" > /dev/null
  # the mods and everything they require, from the downloaded zips' info.json
  all=$(python3 -I - "$DIR/mods" $mods <<'PY'
import json, re, sys, zipfile, glob, os
d = sys.argv[1]; todo = sys.argv[2:]; seen = []
builtin = {"base", "space-age", "quality", "elevated-rails", "recycler", "core"}
while todo:
    n = todo.pop(0)
    if n in seen or n in builtin: continue
    zs = sorted(glob.glob(os.path.join(d, n + "_[0-9]*.zip")))
    if not zs: print("MISSING:" + n); continue
    seen.append(n)
    z = zipfile.ZipFile(zs[-1]); info = [f for f in z.namelist() if f.endswith("/info.json") and f.count("/") == 1][0]
    for dep in json.loads(z.read(info)).get("dependencies", []):
        dep = dep.strip()
        if dep[:1] in "!?(": continue
        todo.append(re.split(r"\s*[<>=]", dep.lstrip("~+ ").strip())[0].strip())
print(" ".join(seen))
PY
)
  if [[ "$all" == *MISSING:* ]]; then echo "$label: not downloaded ($all)"; continue; fi
  list='{"name":"base","enabled":true},{"name":"space-age","enabled":true},{"name":"quality","enabled":true},{"name":"elevated-rails","enabled":true},{"name":"recycler","enabled":true},{"name":"planet-workshop","enabled":true},{"name":"pw-codes","enabled":true},{"name":"pw-compat","enabled":true}'
  for m in $all; do
    z=$(ls "$DIR/mods/${m}_"[0-9]*.zip | tail -1)
    ln -s "$z" "$W/mods/$(basename "$z")"
    list="$list,{\"name\":\"$m\",\"enabled\":true}"
  done
  echo "{\"mods\":[$list]}" > "$W/mods/mod-list.json"
  printf '[path]\nread-data=__PATH__system-read-data__\nwrite-data=%s\n' "$W/write" > "$W/config.ini"
  timeout 900 "$FACTORIO" -c "$W/config.ini" --mod-directory "$W/mods" --create "$W/s.zip" > "$W/log.txt" 2>&1
  status=$?
  grep -E "^COMPAT" "$W/log.txt" > "$DIR/compat-$label.txt"
  if grep -q "^COMPAT planet" "$W/log.txt"; then
    echo "$label: LOADS | $(grep '^COMPAT planet' "$W/log.txt" | cut -d' ' -f3-) | problems: $(grep -c '^COMPAT problem' "$W/log.txt")"
  else
    echo "$label: FAILED (exit $status)"; grep -E -A6 "Error while|Failed to load|non-recoverable|Error" "$W/log.txt" | head -12
  fi
  [ -n "$KEEP" ] || \rm -rf "$W"
done
