# Lists the given portal mods plus every mod they require (for Factorio 2.1), for get_mods.sh.
# Usage: python3 -I tools/compat/deps.py <mod> [<mod> ...]
import json, sys, urllib.request, re
BUILTIN = {'base','space-age','quality','elevated-rails','core'}
todo = list(sys.argv[1:]); seen = set(); out = []
while todo:
    n = todo.pop(0)
    if n in seen or n in BUILTIN: continue
    seen.add(n)
    try: d = json.load(urllib.request.urlopen(f'https://mods.factorio.com/api/mods/{urllib.request.quote(n)}/full'))
    except Exception as e: print('ERR', n, e, file=sys.stderr); continue
    rs = [r for r in d['releases'] if r['info_json'].get('factorio_version') == '2.1']
    if not rs: print('NO 2.1:', n, file=sys.stderr); continue
    out.append(n)
    for dep in rs[-1]['info_json'].get('dependencies', []):
        dep = dep.strip()
        if dep[:1] in '!?(': continue
        dep = dep.lstrip('~+ ').strip()
        name = re.split(r'\s*[<>=]', dep)[0].strip()
        todo.append(name)
print(' '.join(out))
