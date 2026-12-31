-- Test helper (not part of the mod): a fake enemy mod, standing in for the real ones Planet Workshop supports
-- (docs/enemy-factions-plan.md). Loaded only by the "factions" suite. It adds:
--   * a faction with its own control and force, like Zombie Horde: a nest drawn by spores, a worm, and a
--     lightning-attractor "core" (Silba's Replicators' core is one), plus a nest with probability "0" (placed by
--     script, like Bob's and ERM's: it must be left out);
--   * a nest on the biters' control "enemy-base", like Armoured Biters' or Toxic Biters' (Biters must include it);
--   * a nest with no control at all, on a force of its own (a faction named after its force).
local util = require("util")

local CONTROL, FORCE = "pw-fake-enemy-base", "pw-fake"

local function spaced(chance, from)
  return "(distance > " .. from .. ") * " .. chance .. " * var('control:" .. CONTROL .. ":size')"
end

local function copy(ptype, name, new_name, autoplace)
  local proto = util.table.deepcopy(data.raw[ptype][name])
  proto.name = new_name
  proto.autoplace = autoplace
  proto.factoriopedia_simulation = nil
  return proto
end

local nest = copy("unit-spawner", "biter-spawner", "pw-fake-nest",
  {control = CONTROL, force = FORCE, order = "b[enemy]-z-a", probability_expression = spaced(0.0004, 120), richness_expression = 1})
nest.absorptions_per_second = {spores = {absolute = 20, proportional = 0.01}}
local scripted = copy("unit-spawner", "biter-spawner", "pw-fake-scripted-nest",
  {control = CONTROL, force = FORCE, order = "b[enemy]-z-b", probability_expression = "0", richness_expression = "0"})
local worm = copy("turret", "small-worm-turret", "pw-fake-worm",
  {control = CONTROL, force = FORCE, order = "b[enemy]-z-c", probability_expression = spaced(0.0003, 120), richness_expression = 1})
local core = copy("lightning-attractor", "lightning-rod", "pw-fake-core",
  {control = CONTROL, force = FORCE, order = "b[enemy]-z-d", probability_expression = spaced(0.0001, 120), richness_expression = 1})
local armoured = copy("unit-spawner", "biter-spawner", "pw-fake-armoured-nest",
  {control = "enemy-base", force = "enemy", order = "b[enemy]-z-e", richness_expression = 1,
    probability_expression = "(distance > 200) * 0.0002 * var('control:enemy-base:size')"})
local lonely = copy("unit-spawner", "biter-spawner", "pw-fake-lonely-nest",
  {force = "pw-fake-lonely", order = "b[enemy]-z-f", probability_expression = "(distance > 120) * 0.0015", richness_expression = 1})

-- A territory enemy, like Behemoth Enemies' behemoth demolisher (stronger than the game's own), and Enemy Race Manager's
-- two lists of planets it leaves alone.
local giant = copy("segmented-unit", "big-demolisher", "pw-fake-giant")
giant.max_health = data.raw["segmented-unit"]["big-demolisher"].max_health * 10
giant.localised_name = "Fake giant"
data:extend{
  giant,
  {type = "mod-data", name = "ERM_surface_exclusions", data = {}},
  {type = "mod-data", name = "ERM_interplanetary_attack_exclusions", data = {}},
}

-- (like Frost Biters on a hot planet: it never finds land it likes)
local picky = copy("unit-spawner", "biter-spawner", "pw-fake-picky-nest",
  {force = "pw-fake-picky", order = "b[enemy]-z-g", probability_expression = "(distance < 0) * 0.1", richness_expression = 1})
data:extend{picky}
data:extend{
  {type = "autoplace-control", name = CONTROL, category = "enemy", richness = true, order = "z-pw-fake"},
  nest, scripted, worm, core, armoured, lonely,
}
