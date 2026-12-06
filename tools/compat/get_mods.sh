#!/bin/bash
# Downloads mods from the Factorio mod portal (newest release for Factorio 2.1) with the game's own portal login
# (~/.factorio/player-data.json). The login is only sent to mods.factorio.com, never printed.
# Usage: tools/compat/get_mods.sh <mod> [<mod> ...]     (add their dependencies: python3 tools/compat/deps.py <mods>)
# Mods go to $PW_COMPAT_DIR/mods (default ~/.cache/planet-workshop-compat/mods), never into the repo or ~/.factorio/mods.
set -e
OUT="${PW_COMPAT_DIR:-$HOME/.cache/planet-workshop-compat}/mods"
mkdir -p "$OUT"
read_login() { python3 -I -c "import json,os;print(json.load(open(os.path.expanduser('~/.factorio/player-data.json')))['$1'])"; }
U=$(read_login service-username); T=$(read_login service-token)
for m in "$@"; do
  read -r path file < <(curl -s "https://mods.factorio.com/api/mods/$m" | python3 -I -c "
import json,sys
d=json.load(sys.stdin); rs=[r for r in d['releases'] if r['info_json'].get('factorio_version')=='2.1'] or d['releases']
print(rs[-1]['download_url'], rs[-1]['file_name'])")
  [ -f "$OUT/$file" ] && { echo "have $file"; continue; }
  code=$(curl -sL -o "$OUT/$file" -w '%{http_code}' --get --data-urlencode "username=$U" --data-urlencode "token=$T" \
    "https://mods.factorio.com$path")
  [ "$code" = 200 ] && echo "got $file" || { echo "FAILED ($code) $file"; \rm -f "$OUT/$file"; }
done
