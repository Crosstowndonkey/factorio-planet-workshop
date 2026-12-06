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

return M
