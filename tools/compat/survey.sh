#!/bin/bash
# Enemy-mod probe: loads Planet Workshop + the pw-survey probe mod + the given mods (nothing else) headless, and
# prints what pw-survey found: every faction (autoplace control -> force), and how many of its nests and worms
# generate on a Planet Workshop planet (Verdant, or PLANET=/path/planet.json).
# Usage: tools/compat/survey.sh <label> <mod> [<mod> ...]     (mods must be in $PW_COMPAT_DIR/mods: see get_mods.sh)
# Output: $PW_COMPAT_DIR/survey-<label>.txt (the SURVEY lines) and any load error. Never touches ~/.factorio.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DIR="${PW_COMPAT_DIR:-$HOME/.cache/planet-workshop-compat}"
FACTORIO="${FACTORIO:-/mnt/GamingSSD/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio}"
label=$1; shift
W="$DIR/work-$label"; \rm -rf "$W"; mkdir -p "$W/mods" "$W/write"
ln -s "$ROOT/planet-workshop" "$W/mods/planet-workshop"
ln -s "$ROOT/tools/compat/pw-survey" "$W/mods/pw-survey"
mkdir -p "$W/mods/pw-codes"; \cp -f "$ROOT/tests/pw-codes/"* "$W/mods/pw-codes/"
python3 "$ROOT/tools/make_code.py" "${PLANET:-$ROOT/tests/planets/verdant.json}" --lua "$W/mods/pw-codes/codes.lua" >/dev/null
list='{"name":"base","enabled":true},{"name":"space-age","enabled":true},{"name":"quality","enabled":true},{"name":"elevated-rails","enabled":true},{"name":"planet-workshop","enabled":true},{"name":"pw-codes","enabled":true},{"name":"pw-survey","enabled":true}'
for m in "$@"; do
  z=$(ls "$DIR/mods/${m}_"[0-9]*.zip 2>/dev/null | head -1)
  [ -n "$z" ] || { echo "not downloaded: $m (run get_mods.sh $m)"; exit 2; }
  ln -s "$z" "$W/mods/$(basename "$z")"
  list="$list,{\"name\":\"$m\",\"enabled\":true}"
done
echo "{\"mods\":[$list]}" > "$W/mods/mod-list.json"
printf '[path]\nread-data=__PATH__system-read-data__\nwrite-data=%s\n' "$W/write" > "$W/config.ini"
timeout 900 "$FACTORIO" -c "$W/config.ini" --mod-directory "$W/mods" --create "$W/s.zip" > "$W/log.txt" 2>&1
status=$?
grep -E "^SURVEY" "$W/log.txt" > "$DIR/survey-$label.txt"
echo "$label: exit $status, $(grep -c '^SURVEY faction' "$DIR/survey-$label.txt") factions -> $DIR/survey-$label.txt"
grep -E -A8 "Error while|Failed to load|non-recoverable" "$W/log.txt" | head -20
[ -n "$KEEP" ] || \rm -rf "$W"
exit $status
