-- "Surprise me" (runtime): makes a random planet to start designing from. Each one picks a theme (so its ground, liquid,
-- plants, rocks and enemies belong together), then its own numbers, an ore of its own, a science pack made from it and a
-- technology that uses the pack. A planet is only given to the player if the designer's own checks find no problems and
-- no warnings (notes are fine).

local util = require("util")
local state = require("__planet-workshop__.script.designer.state")
local checks = require("__planet-workshop__.script.designer.checks")

local M = {}

M.TRIES = 40

--- `ground`: tiles to pick 2-4 from; `enemies`: ids to pick from ("" = none); ranges are {low, high}.
local THEMES = {
  {
    key = "green", from = {"nauvis", "gleba"}, asteroids = {nauvis = "nauvis_gleba", gleba = "nauvis_gleba"},
    shapes = {"lakes", "big-lakes", "island", "archipelago", "continents"}, liquids = {"water"},
    ground = {"grass-1", "grass-2", "grass-3", "grass-4", "dirt-1", "dirt-4", "dirt-6", "lowland-olive-blubber"},
    cliffs = {"none", "nauvis"}, plants = {"forest", "gleba-plants"}, rocks = {"rocks", "stromatolites"},
    enemies = {"", "enemy-base", "enemy-base"}, resources = {"iron-ore", "copper-ore", "stone", "coal", "crude-oil", "uranium-ore"},
    gravity = {8, 14}, pressure = {900, 1600}, magnetic = {50, 99}, solar = {70, 130}, day = {5, 14},
    base = "agricultural-science-pack", extra = {"iron-gear-wheel", "copper-cable", "wood"},
  },
  {
    key = "desert", from = {"nauvis"}, asteroids = {nauvis = "nauvis_vulcanus"},
    shapes = {"lakes", "continents", "island"}, liquids = {"water", "oil"},
    ground = {"sand-1", "sand-2", "sand-3", "red-desert-0", "red-desert-1", "red-desert-2", "dirt-1", "dry-dirt"},
    cliffs = {"none", "nauvis"}, plants = {"dry-trees"}, rocks = {"rocks"},
    enemies = {"", "enemy-base", "enemy-base"}, resources = {"iron-ore", "copper-ore", "stone", "coal", "crude-oil", "uranium-ore"},
    gravity = {6, 16}, pressure = {700, 1800}, magnetic = {40, 99}, solar = {130, 260}, day = {6, 20},
    base = "production-science-pack", extra = {"steel-plate", "stone-brick", "electronic-circuit"},
  },
  {
    key = "volcanic", from = {"vulcanus", "nauvis"}, asteroids = {nauvis = "nauvis_vulcanus", vulcanus = "nauvis_vulcanus"},
    shapes = {"lakes", "big-lakes", "archipelago", "continents"}, liquids = {"lava"},
    ground = {"volcanic-ash-dark", "volcanic-ash-light", "volcanic-ash-flats", "volcanic-cracks", "volcanic-cracks-warm",
      "volcanic-folds", "volcanic-jagged-ground"},
    cliffs = {"none", "vulcanus"}, plants = {"dry-trees", "lichen"}, rocks = {"volcanic-rocks"},
    enemies = {"", "demolishers"}, resources = {"iron-ore", "copper-ore", "coal", "calcite", "tungsten-ore", "sulfuric-acid-geyser"},
    gravity = {20, 40}, pressure = {2000, 4000}, magnetic = {10, 40}, solar = {150, 400}, day = {1.5, 5},
    base = "metallurgic-science-pack", extra = {"steel-plate", "stone-brick", "iron-gear-wheel"},
  },
  {
    key = "swamp", from = {"gleba"}, asteroids = {gleba = "nauvis_gleba"},
    shapes = {"lakes", "big-lakes"}, liquids = {"slime"},
    ground = {"lowland-olive-blubber", "lowland-brown-blubber", "lowland-pale-green", "midland-turquoise-bark",
      "midland-cracked-lichen", "highland-dark-rock"},
    cliffs = {"none", "gleba"}, plants = {"gleba-plants"}, rocks = {"stromatolites", "rocks"},
    enemies = {"", "gleba_enemy_base", "gleba_enemy_base"}, resources = {"iron-ore", "copper-ore", "stone", "coal"},
    gravity = {14, 24}, pressure = {1400, 2400}, magnetic = {10, 40}, solar = {40, 80}, day = {7, 15},
    base = "agricultural-science-pack", extra = {"copper-cable", "iron-stick", "stone-brick"},
  },
  {
    key = "ruins", from = {"fulgora"}, asteroids = {fulgora = "nauvis_fulgora"},
    shapes = {"island", "archipelago", "lakes"}, liquids = {"oil"},
    ground = {"fulgoran-sand", "fulgoran-dust", "fulgoran-dunes", "fulgoran-rock", "fulgoran-walls"},
    cliffs = {"none", "fulgora"}, plants = {}, rocks = {"fulgora-rocks", "ruins"},
    enemies = {""}, resources = {"scrap", "iron-ore", "copper-ore", "stone"},
    gravity = {5, 10}, pressure = {600, 1000}, magnetic = {99, 120}, solar = {15, 40}, day = {2, 6},
    base = "electromagnetic-science-pack", extra = {"electronic-circuit", "copper-cable", "steel-plate"}, lightning = true,
  },
  {
    key = "frozen", from = {"aquilo", "nauvis"}, asteroids = {aquilo = "aquilo_solar_system_edge", nauvis = "nauvis_fulgora"},
    shapes = {"island", "archipelago", "lakes"}, liquids = {"ammonia", "water"},
    ground = {"snow-flat", "snow-crests", "snow-lumpy", "snow-patchy", "ice-rough", "ice-smooth"},
    cliffs = {"none"}, plants = {}, rocks = {"icebergs"},
    enemies = {""}, resources = {"iron-ore", "copper-ore", "crude-oil", "lithium-brine", "fluorine-vent"},
    gravity = {10, 18}, pressure = {300, 700}, magnetic = {10, 60}, solar = {10, 50}, day = {10, 30},
    base = "cryogenic-science-pack", extra = {"steel-plate", "copper-plate", "iron-plate"}, freezing = true,
  },
}

local STARTS = {"Ab", "Bel", "Cor", "Dra", "El", "Fen", "Gal", "Hal", "Is", "Jor", "Kel", "Lor", "Mar", "Nor", "Or", "Pel",
  "Quen", "Ros", "Sel", "Tar", "Um", "Vel", "Wyn", "Yor", "Zan"}
local MIDDLES = {"a", "e", "i", "o", "u", "an", "ar", "en", "er", "il", "in", "on", "or"}
local ENDS = {"dor", "gard", "ia", "is", "mar", "mere", "na", "os", "ra", "rion", "th", "tis", "us", "vale", "wick"}
local ORE_ENDS = {"ite", "ine", "ium", "ore"}
local ORE_LOOKS = {"iron-ore", "copper-ore", "stone", "coal", "uranium-ore"}
local REWARDS = {"mining-drill-productivity-bonus", "laboratory-speed", "worker-robot-speed", "laboratory-productivity"}

local function pick(rng, list) return list[rng(1, #list)] end

--- `n` different entries of a list, in the list's order.
local function some(rng, list, n)
  local left, chosen = {}, {}
  for i = 1, #list do left[i] = i end
  for _ = 1, math.min(n, #list) do chosen[table.remove(left, rng(1, #left))] = true end
  local out = {}
  for i, v in ipairs(list) do if chosen[i] then out[#out + 1] = v end end
  return out
end

--- A number in {low, high}, to the nearest `step`.
local function between(rng, range, step)
  local v = range[1] + rng() * (range[2] - range[1])
  return math.floor(v / step + 0.5) * step
end

local function amount(rng, low, high) return pick(rng, {table.unpack(state.AMOUNTS, low, high)}) end

--- A bright colour of any hue (r, g, b in 0-1).
local function bright(rng)
  local h = rng() * 6
  local function channel(offset)
    local x = math.abs((h + offset) % 6 - 3) - 1
    return math.floor((0.35 + 0.65 * math.max(0, math.min(1, x))) * 100 + 0.5) / 100
  end
  return {r = channel(0), g = channel(4), b = channel(2)}
end

local function existing(list, kind)
  local out = {}
  for _, name in ipairs(list) do
    if kind[name] then out[#out + 1] = name end
  end
  return out
end

--- One random planet (not checked yet).
local function invent(player, rng)
  local theme = pick(rng, THEMES)
  local d = state.blank(player)
  local word = pick(rng, STARTS) .. pick(rng, MIDDLES)
  d.name = word .. pick(rng, ENDS)
  local ore_name = pick(rng, STARTS) .. pick(rng, MIDDLES) .. pick(rng, ORE_ENDS)
  local tint = bright(rng)

  local t = d.terrain
  t.shape, t.liquid = pick(rng, theme.shapes), pick(rng, theme.liquids)
  t.liquid_amount, t.patch_size = amount(rng, 4, 8), amount(rng, 4, 8)
  t.ground = {}
  for _, tile in ipairs(some(rng, existing(theme.ground, prototypes.tile), rng(2, 4))) do
    t.ground[#t.ground + 1] = {tile = tile, share = rng(1, 4)}
  end
  t.cliffs = {style = pick(rng, theme.cliffs), amount = amount(rng, 4, 8)}
  t.plants = {styles = some(rng, theme.plants, rng(1, 2)), amount = amount(rng, 3, 8)}
  t.rocks = {styles = some(rng, theme.rocks, rng(1, 2)), amount = amount(rng, 4, 8)}

  local from = pick(rng, theme.from)
  d.space = {from = from, length = rng(10, 35) * 1000, distance = rng(10, 50), orientation = rng(0, 359) / 360,
    magnitude = rng(7, 14) / 10, asteroids = theme.asteroids[from]}
  d.physics = {gravity = between(rng, theme.gravity, 1), pressure = between(rng, theme.pressure, 50),
    magnetic_field = between(rng, theme.magnetic, 1), solar_power = between(rng, theme.solar, 5),
    day_length = between(rng, theme.day, 0.5), freezing = theme.freezing == true, lightning = theme.lightning == true}

  local enemy = pick(rng, theme.enemies)
  if enemy ~= "" then d.enemies.factions = {{id = enemy, amount = amount(rng, 3, 8)}} end

  d.ores = {{key = "ore1", kind = "solid", name = ore_name, base = pick(rng, ORE_LOOKS), tint = tint,
    mining_time = rng(2, 5) / 2, stack_size = 50}}
  d.resources = {{resource = "@ore:ore1", frequency = 1, size = 1, richness = amount(rng, 5, 8), starting = true}}
  local resources = existing(theme.resources, prototypes.entity)
  for _, name in ipairs(some(rng, resources, rng(math.min(3, #resources), #resources))) do
    d.resources[#d.resources + 1] = {resource = name, frequency = amount(rng, 5, 8), size = amount(rng, 5, 8),
      richness = amount(rng, 5, 8)}
  end

  local pack_name = d.name .. " science pack"
  d.science = {name = pack_name, tint = tint, base = theme.base, count = 1, time = rng(5, 15), category = "crafting",
    only_here = true, spoil_minutes = 0,
    ingredients = {{name = "@ore:ore1", amount = rng(2, 8)}, {name = pick(rng, theme.extra), amount = rng(1, 3)}}}
  local reward = pick(rng, REWARDS)
  d.technologies = {{key = "tech1", name = d.name .. " studies", prerequisites = {"@discovery"}, count = rng(2, 10) * 100,
    time = 30, ingredients = {{name = "@pack", amount = 1}, {name = "space-science-pack", amount = 1}}, infinite = false,
    effects = {{type = reward, modifier = reward == "laboratory-productivity" and 0.05 or 0.1}}}}
  return d
end

--- A random planet that passes the designer's checks (no problems, no warnings), or nil if none did (another mod has
--- taken away what these planets are made of).
function M.make(player)
  local designer = storage.designer
  designer.counter = designer.counter + 1
  local rng = game.create_random_generator((game.tick * 7919 + designer.counter * 104729 + player.index * 31 +
    game.surfaces[1].map_gen_settings.seed) % 4294967291)
  for _ = 1, 10 do rng() end -- (the first numbers of close seeds are alike)
  for _ = 1, M.TRIES do
    local design = invent(player, rng)
    local n = checks.count(checks.run(design, {seed = 1}))
    if n.problem == 0 and n.warning == 0 then return design end
  end
  return nil
end

return M
