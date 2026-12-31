-- What other enemy mods can't do on Planet Workshop planets: their own scripts that only run on one vanilla planet.
-- The designer shows a note for each that applies (script/designer/checks.lua). Plain data, both stages.

local M = {}

--- {mod = the mod, faction = the faction id it affects, note = the check's locale key (planet-workshop-check.*)}
M.NOTES = {
  -- its vault guardian and resonance shards are scripts that only run on surfaces named "fulgora"
  {mod = "Electric_flying_enemies", faction = "electric_enemies", note = "compat-fulgoran"},
  -- its own nest factions are swapped in by a script on Nauvis only; other planets get vanilla nests (with its units)
  {mod = "bobenemies", faction = "enemy-base", note = "compat-bobs"},
}

--- Enemy Race Manager's own lists of planets it leaves alone (documented in its planet_modding.md): its AI, and its
--- attacks from other planets. Data stage; does nothing without ERM.
function M.exclude_from_erm(planet_name)
  for _, list in ipairs{"ERM_surface_exclusions", "ERM_interplanetary_attack_exclusions"} do
    local proto = data.raw["mod-data"] and data.raw["mod-data"][list]
    if proto and proto.data then proto.data[planet_name] = true end
  end
end

--- Tells Big Monsters whether its events happen on a planet's surface. By surface, not with its add_planet: that list
--- goes back to its default whenever any setting changes, and is only used with a setting that's off by default.
function M.big_monsters(surface_name, on)
  if remote.interfaces["bigmonster"] then
    remote.call("bigmonster", on and "add_surface" or "exclude_surface", surface_name)
  end
end

return M
