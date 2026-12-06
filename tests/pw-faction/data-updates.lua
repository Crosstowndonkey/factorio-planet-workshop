-- Like Bob's Enemies, 5Dim's New Enemies and Toxic Biters: takes away the autoplace of things Planet Workshop planets
-- list (the behemoth worm, a forest tree and a Nauvis decorative), here AFTER Planet Workshop built its planets in its
-- own data-updates. Factorio refuses to start when a planet lists something that can't be autoplaced, so Planet
-- Workshop must leave them out. (Vanilla planets that list them are fixed here too, as a real mod has to.)
local GONE = {
  {"turret", "behemoth-worm-turret", "entity"},
  {"tree", "tree-01", "entity"},
}
local nauvis = data.raw.planet.nauvis.map_gen_settings.autoplace_settings
local decoratives = {}
for name in pairs(nauvis.decorative and nauvis.decorative.settings or {}) do decoratives[#decoratives + 1] = name end
table.sort(decoratives)
GONE[#GONE + 1] = {"optimized-decorative", decoratives[1], "decorative"}
for _, g in ipairs(GONE) do
  data.raw[g[1]][g[2]].autoplace = nil
  for name, planet in pairs(data.raw.planet) do
    local s = planet.map_gen_settings and planet.map_gen_settings.autoplace_settings
    if name:sub(1, 3) ~= "pw-" and s and s[g[3]] and s[g[3]].settings then s[g[3]].settings[g[2]] = nil end
  end
end
data:extend{{type = "mod-data", name = "pw-faction-removed", data = {entities = {"behemoth-worm-turret", "tree-01"},
  decorative = decoratives[1]}}}
