-- Test harness for Planet Workshop (not part of the mod). Run with --test-save and --test-arg <suite>
-- (tools/run_tests.sh does it). Suites:
--   bridge  the test codes (eight planets, a broken code, a too-new code) loaded into a new game: prototypes,
--           Brimstone's world, research, and real assemblers for "made only here"
--   terrain every test planet's generated world: shapes, ground shares, liquids, cliffs, plants, rocks, enemies,
--           picture and sky, and starting resources on several seeds
--   designer the Planet Designer: its window and controls, the preview, codes, import, and that the preview
--           uses exactly the map settings the finished planet gets
--   added   the same codes added to a save that was made without them
--   codec   codes made in game with helpers.encode_string read back by the mod's own decoder
--   startarea a hand-made start area made in the map editor (water, ores, own ore brush, taken away, Cancel)
--   sameworld the preview and a planet surface on the same seed are identical (start areas rely on it)
--   testplay the designer's checks (warnings for unplayable planets) and test play: landing as a character with
--           the planet's physics, coming back, dying
--   factions (with the fake enemy mod tests/pw-faction) enemies from other mods found by their control, on their own
--           forces; things another mod took the autoplace from left out; the designer's Enemies list, codes, test play
local codes = require("__planet-workshop__.lib.codes")
local json = require("__planet-workshop__.lib.json")
local base64 = require("__planet-workshop__.lib.base64")
local inflate = require("__planet-workshop__.lib.inflate")
local startarea = require("__planet-workshop__.script.startarea")

local passed, failed = 0, 0
local function check(name, ok, detail)
  if ok then passed = passed + 1 else failed = failed + 1 end
  print("STA " .. (ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
end
local function info(text) print("STA INFO " .. text) end

local B, F = "pw-brim0001", "pw-frost002"

local function report() return prototypes.mod_data["planet-workshop-report"].data end

local function find_problem(key, planet, thing)
  for _, p in ipairs(report().problems) do
    if p[1] == "planet-workshop-problem." .. key and (planet == nil or p[2] == planet) and (thing == nil or p[3] == thing) then
      return true
    end
  end
  return false
end

local function has_effect(tech, kind, value)
  for _, e in ipairs(prototypes.technology[tech].effects) do
    if e.type == kind and (e.recipe == value or e.space_location == value) then return true end
  end
  return false
end

local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function generate(surface, radius)
  surface.request_to_generate_chunks({0, 0}, radius)
  surface.force_generate_chunk_requests()
end

-- bridge ----------------------------------------------------------------------------------------------------

local function test_prototypes()
  local r = report()
  check("all eight test planets loaded from the codes", #r.planets == 8, #r.planets)
  for _, p in ipairs(r.problems) do info("problem: " .. serpent.line(p)) end
  check("the broken code is reported, not a crash", find_problem("unreadable"))
  check("a planet made with a mod that isn't here says so", find_problem("needs-mod", "Frostbite", "no-such-mod"))
  check("the too-new code is reported", find_problem("newer-format"))
  local brim_problems = 0
  for _, p in ipairs(r.problems) do
    if p[2] == "Brimstone" then brim_problems = brim_problems + 1 end
  end
  check("Brimstone loads with no problems", brim_problems == 0, brim_problems)

  local planet = prototypes.space_location[B]
  check("Brimstone is a planet", planet and planet.type == "planet")
  check("Brimstone is on the star map", game.planets[B] ~= nil)
  check("Brimstone's name comes from the code", planet and planet.localised_name[2] == "Brimstone",
    planet and serpent.line(planet.localised_name))
  local route = prototypes.space_connection[B .. "-route"]
  check("a space route from Nauvis", route and route.from.name == "nauvis" and route.to.name == B)
  check("route length from the code", route and route.length == 12000, route and route.length)

  local ore = B .. "-ore-sulfite"
  check("the custom ore exists", prototypes.entity[ore] and prototypes.entity[ore].type == "resource")
  check("the custom ore item exists", prototypes.item[ore] ~= nil)
  check("the ore mines into its own item", prototypes.entity[ore] and
    prototypes.entity[ore].mineable_properties.products[1].name == ore)
  -- each resource takes a slot of the terrain kit; the planet's map settings hold its amounts
  local controls = planet and planet.map_gen_settings.autoplace_controls or {}
  check("the ore has a kit resource slot (size 1.5 from the code)", controls["pw-k-res-s1"] and
    math.abs(controls["pw-k-res-s1"].size - 1.5) < 0.01, serpent.line(controls["pw-k-res-s1"]))
  check("vanilla iron has the next slot (iron is denser: size 1.25)", controls["pw-k-res-s2"] and
    math.abs(controls["pw-k-res-s2"].size - 1.25) < 0.01, serpent.line(controls["pw-k-res-s2"]))
  check("crude oil has a fluid slot", controls["pw-k-res-g1"] ~= nil)

  local pack = B .. "-pack"
  check("the science pack exists", prototypes.item[pack] ~= nil)
  local recipe = prototypes.recipe[pack]
  local ing = {}
  for _, i in ipairs(recipe and recipe.ingredients or {}) do ing[i.name] = i.amount end
  check("pack recipe = 5 sulfite + 2 iron plates", ing[ore] == 5 and ing["iron-plate"] == 2, serpent.line(ing))
  local cond = recipe and recipe.surface_conditions
  check("pack can only be made on Brimstone", cond and cond[1].property == B .. "-here" and cond[1].min == 1,
    serpent.line(cond))
  for _, lab in ipairs{"lab", "biolab"} do
    local takes = false
    for _, input in ipairs(prototypes.entity[lab].lab_inputs) do
      if input == pack then takes = true end
    end
    check("the " .. lab .. " takes the pack", takes)
  end

  local disc = B .. "-discovery"
  check("discovery technology exists", prototypes.technology[disc] ~= nil)
  check("discovery unlocks the planet", has_effect(disc, "unlock-space-location", B))
  check("discovery unlocks the pack recipe", has_effect(disc, "unlock-recipe", pack))
  check("discovery unlocks the smelting recipe (no tech unlocks it)", has_effect(disc, "unlock-recipe", B .. "-recipe-smelt"))
  check("discovery does not unlock the acid recipe (a tech does)", not has_effect(disc, "unlock-recipe", B .. "-recipe-acid"))
  check("discovery needs space platform thrusters", prototypes.technology[disc].prerequisites["space-platform-thruster"] ~= nil)
  check("planet tech unlocks the acid recipe", has_effect(B .. "-tech-acid", "unlock-recipe", B .. "-recipe-acid"))
  local prod = prototypes.technology[B .. "-tech-prod"]
  check("infinite tech is infinite", prod and prod.max_level == 4294967295, prod and prod.max_level)
  check("infinite tech needs the acid tech", prod and prod.prerequisites[B .. "-tech-acid"] ~= nil)
  local cost = {}
  for _, i in ipairs(prod and prod.research_unit_ingredients or {}) do cost[i.name] = i.amount end
  check("infinite tech costs the pack + space science", cost[pack] == 1 and cost["space-science-pack"] == 1, serpent.line(cost))
  check("acid recipe is only for Brimstone", prototypes.recipe[B .. "-recipe-acid"].surface_conditions ~= nil)
  check("smelting recipe works anywhere", prototypes.recipe[B .. "-recipe-smelt"].surface_conditions == nil)

  -- Glacier: its own fluid resource, a pack made from it that spoils, a recipe using the fluid
  local G = "pw-glac0003"
  check("glacier: its own fluid exists", prototypes.fluid[G .. "-fluid-cryo"] ~= nil)
  local well = prototypes.entity[G .. "-ore-cryo"]
  check("glacier: its well gives that fluid", well and well.mineable_properties.products[1].type == "fluid" and
    well.mineable_properties.products[1].name == G .. "-fluid-cryo", well and serpent.line(well.mineable_properties.products))
  local gpack = prototypes.recipe[G .. "-pack"]
  local fluid_in = false
  for _, i in ipairs(gpack and gpack.ingredients or {}) do
    if i.type == "fluid" and i.name == G .. "-fluid-cryo" then fluid_in = true end
  end
  check("glacier: the pack recipe uses the fluid", fluid_in)
  check("glacier: the pack spoils (30 minutes)", prototypes.item[G .. "-pack"].get_spoil_ticks() == 30 * 3600,
    prototypes.item[G .. "-pack"].get_spoil_ticks())
  check("glacier: brine freezing recipe", prototypes.recipe[G .. "-recipe-freeze"] ~= nil)

  -- Frostbite: full of mistakes, each left out
  check("Frostbite still loads", prototypes.space_location[F] ~= nil)
  check("missing tile reported", find_problem("missing", "Frostbite", "snow-made-up"))
  check("missing resource reported", find_problem("missing", "Frostbite", "unobtainium-ore"))
  check("missing own ore reported", find_problem("missing", "Frostbite", "@ore:nope"))
  check("missing ingredient reported", find_problem("missing", "Frostbite", "unobtainium"))
  check("missing technology reported", find_problem("missing", "Frostbite", "no-such-tech"))
  check("missing pack look reported", find_problem("missing", "Frostbite", "no-such-pack"))
  check("missing route start reported", find_problem("missing", "Frostbite", "no-such-planet"))
  check("non-pack research cost reported", find_problem("not-a-pack", "Frostbite", "iron-plate"))
  check("recipe that makes nothing reported", find_problem("no-results", "Frostbite"))

  -- fluid temperatures
  local function fluids(list)
    local out = {}
    for _, e in ipairs(list) do if e.type == "fluid" then out[#out + 1] = e end end
    return out
  end
  local boil = prototypes.recipe[B .. "-recipe-boil"]
  local hot = boil and fluids(boil.products) or {}
  check("steam results keep their temperatures (500 and 165, not merged)", #hot == 2 and hot[1].name == "steam" and
    hot[1].temperature == 500 and hot[2].temperature == 165 and hot[1].amount == 10 and hot[2].amount == 5,
    boil and serpent.line(boil.products))
  local water = boil and boil.ingredients[1]
  check("a fluid ingredient keeps its temperature range", water and water.minimum_temperature == 15 and
    water.maximum_temperature == 60, water and serpent.line(water))
  local acid = prototypes.recipe[B .. "-recipe-acid"]
  local plain = acid and fluids(acid.products)[1]
  check("a fluid result without a temperature has the fluid's own", plain and (plain.temperature == nil or
    plain.temperature == prototypes.fluid["sulfuric-acid"].default_temperature), plain and serpent.line(plain))
  local plain_in = acid and fluids(acid.ingredients)[1]
  check("...and a fluid ingredient without a range takes any temperature", plain_in and
    (plain_in.minimum_temperature or -math.huge) <= -1e30 and (plain_in.maximum_temperature or math.huge) >= 1e30,
    plain_in and serpent.line(plain_in))
  local toohot = prototypes.recipe[F .. "-recipe-toohot"]
  check("a too-hot result loads (Factorio would refuse it), clamped to the fluid's max", toohot ~= nil and
    fluids(toohot.products)[1].temperature == prototypes.fluid.steam.max_temperature,
    toohot and serpent.line(toohot.products))
  -- (temperature problems name the fluid as players see it: a localised name, so look inside it)
  local function temp_problem(planet, needle)
    for _, p in ipairs(report().problems) do
      if p[1] == "planet-workshop-problem.temperature-clamped" and p[2] == planet and serpent.line(p[3]):find(needle, 1, true) then
        return true
      end
    end
    return false
  end
  check("...and is reported", temp_problem("Frostbite", "fluid-name.steam"))
  local oil = toohot and fluids(toohot.products)[2]
  check("a temperature on a fluid that only has one is reported and dropped", oil and oil.name == "crude-oil" and
    (oil.temperature == nil or oil.temperature == prototypes.fluid["crude-oil"].default_temperature) and
    temp_problem("Frostbite", "fluid-name.crude-oil"), oil and serpent.line(oil))
  local warm = prototypes.recipe[B .. "-recipe-warm"]
  local warm_fluids = warm and fluids(warm.products) or {}
  check("a fluid range raised by a mod loaded later counts (water at 150, not cut to vanilla's 100)",
    prototypes.fluid.water.max_temperature == 200 and warm_fluids[1] and warm_fluids[1].name == "water" and
    warm_fluids[1].temperature == 150, warm and serpent.line(warm.products))
  check("steam with no temperature and steam at its own 15 degrees are one result", #warm_fluids == 2 and
    warm_fluids[2].name == "steam" and warm_fluids[2].amount == 15, warm and serpent.line(warm.products))
  check("a temperature on the planet's own fluid is reported by its own name",
    temp_problem("Glacier", "Cryo brine"), serpent.line(report().problems))
  local backwards = toohot and toohot.ingredients[1]
  check("a range written the wrong way round is turned around", backwards and backwards.minimum_temperature == 100 and
    backwards.maximum_temperature == 600, backwards and serpent.line(backwards))
  check("broken entries reported", find_problem("bad-entry"))
  check("the recipe that makes nothing is left out", prototypes.recipe[F .. "-recipe-nothing"] == nil)
  local froute = prototypes.space_connection[F .. "-route"]
  check("route falls back to Nauvis", froute and froute.from.name == "nauvis")
  check("too-long route is capped", froute and froute.length == 200000, froute and froute.length)
  local fpack = prototypes.recipe[F .. "-pack"]
  check("Frostbite pack keeps its good ingredient", fpack and #fpack.ingredients == 1 and fpack.ingredients[1].name == "copper-plate")
  local fdisc = prototypes.technology[F .. "-discovery"]
  check("bad discovery prerequisite falls back to thrusters", fdisc and fdisc.prerequisites["space-platform-thruster"] ~= nil)
  check("Frostbite discovery costs only real packs", fdisc and #fdisc.research_unit_ingredients == 1)
  local t1 = prototypes.technology[F .. "-tech-t1"]
  check("Frostbite tech made without bad parts", t1 and #t1.effects == 0 and t1.prerequisites[F .. "-discovery"] ~= nil)
end

local function test_world()
  local f = game.forces.player
  local s = game.planets[B].create_surface()
  generate(s, 5)
  local area = {{-160, -160}, {160, 160}}
  local total = s.count_tiles_filtered{area = area}
  local allowed = {"red-desert-0", "sand-1", "water", "deepwater"}
  local good = s.count_tiles_filtered{area = area, name = allowed}
  check("Brimstone's ground is only the chosen tiles", total > 0 and good == total, good .. "/" .. total)
  info("water tiles near the start: " .. s.count_tiles_filtered{area = area, name = {"water", "deepwater"}})
  local ore = B .. "-ore-sulfite"
  -- Ore placement near the landing spot varies with the seed (step 1 will guarantee starting ores), so this
  -- checks a wider area and logs the distances.
  generate(s, 12)
  local sulfite = s.count_entities_filtered{name = ore}
  check("sulfite ore generated", sulfite > 0, sulfite)
  local function nearest(name)
    local best = math.huge
    for _, e in pairs(s.find_entities_filtered{name = name, area = {{-400, -400}, {400, 400}}}) do
      best = math.min(best, math.sqrt(e.position.x ^ 2 + e.position.y ^ 2))
    end
    return best == math.huge and "none" or math.floor(best)
  end
  info("nearest sulfite " .. nearest(ore) .. " tiles from the landing spot, nearest iron " .. nearest("iron-ore") ..
    " (seed " .. s.map_gen_settings.seed .. ")")
  check("iron ore generated", s.count_entities_filtered{name = "iron-ore"} > 0)
  check("no copper (not chosen)", s.count_entities_filtered{name = "copper-ore"} == 0)
  check("no enemies", s.count_entities_filtered{force = "enemy"} == 0)
  check("gravity from the code", s.get_property("gravity") == 12, s.get_property("gravity"))
  check("pressure from the code", s.get_property("pressure") == 1500)
  check("the 'made here' property is set", s.get_property(B .. "-here") == 1)
  check("day length from the code (4 minutes)", s.ticks_per_day == 4 * 3600, s.ticks_per_day)

  local n = game.surfaces.nauvis
  generate(n, 3)
  check("Nauvis has no sulfite ore", n.count_entities_filtered{name = ore} == 0)
  check("Nauvis isn't 'here'", n.get_property(B .. "-here") == 0)

  f.technologies[B .. "-discovery"].researched = true
  check("researching the discovery unlocks the planet", f.is_space_location_unlocked(B))
  check("...and the pack recipe", f.recipes[B .. "-pack"].enabled)

  -- A powered assembler with the ingredients on each surface; after 15 seconds only Brimstone's has made packs.
  local function machine(surface)
    local pos = surface.find_non_colliding_position("assembling-machine-2", {0, 0}, 80, 4)
    local a = surface.create_entity{name = "assembling-machine-2", position = pos, force = f, recipe = B .. "-pack"}
    local eei = surface.create_entity{name = "electric-energy-interface", position = {pos.x + 3, pos.y}, force = f}
    eei.power_production = 1e9 / 60
    eei.electric_buffer_size = 1e10
    surface.create_entity{name = "substation", position = {pos.x, pos.y + 3}, force = f}
    a.insert{name = ore, count = 50}
    a.insert{name = "iron-plate", count = 20}
    return a
  end
  local here, nauvis = machine(s), machine(n)
  -- a chemical plant making the hot steam recipe: the steam really comes out at 500 and 165 degrees
  local cpos = s.find_non_colliding_position("chemical-plant", {20, 0}, 80, 4)
  local chem = s.create_entity{name = "chemical-plant", position = cpos, force = f, recipe = B .. "-recipe-boil"}
  s.create_entity{name = "electric-energy-interface", position = {cpos.x + 3, cpos.y}, force = f}.power_production = 1e9 / 60
  s.create_entity{name = "substation", position = {cpos.x, cpos.y + 3}, force = f}
  chem.insert_fluid{name = "water", amount = 100, temperature = 15}
  return 900, function()
    local temps = {}
    for i = 1, chem.fluids_count do
      local fl = chem.get_fluid(i)
      if fl and fl.name == "steam" then temps[#temps + 1] = math.floor(fl.temperature + 0.5) end
    end
    table.sort(temps)
    check("a real chemical plant makes the steam at 165 and 500 degrees", #temps == 2 and temps[1] == 165 and
      temps[2] == 500, serpent.line(temps) .. " status " .. tostring(chem.status))
    check("the pack is made on Brimstone", here.products_finished > 0, here.products_finished)
    check("the pack is not made on Nauvis", nauvis.products_finished == 0,
      nauvis.products_finished .. " made, status " .. tostring(nauvis.status))
  end
end

-- terrain ---------------------------------------------------------------------------------------------------

local catalog = require("__planet-workshop__.lib.catalog")

local function count(s, filter) return s.count_entities_filtered(filter) end

local function nearest(s, name, radius)
  local best = math.huge
  for _, e in pairs(s.find_entities_filtered{name = name, area = {{-radius, -radius}, {radius, radius}}}) do
    best = math.min(best, math.sqrt(e.position.x ^ 2 + e.position.y ^ 2))
  end
  return best
end

local function share_of(s, area, tile, others)
  local a = s.count_tiles_filtered{area = area, name = tile}
  local all = s.count_tiles_filtered{area = area, name = others}
  return all > 0 and a / all or 0
end

local function planet_surface(id, radius)
  local s = game.planets["pw-" .. id].create_surface()
  generate(s, radius)
  return s
end

local function test_terrain()
  local area = {{-320, -320}, {320, 320}}
  local r = report()
  local looks = {}
  for _, planet in ipairs(r.planets) do looks[planet.id] = planet end
  local function look(id, picture, sky)
    check(id .. ": picture " .. picture, looks[id].picture == picture, looks[id].picture)
    check(id .. ": sky " .. sky, looks[id].sky == sky, looks[id].sky)
  end
  look("brim0001", "nauvis", "nauvis")
  look("glac0003", "aquilo", "aquilo")
  look("cind0004", "vulcanus", "vulcanus")
  look("verd0005", "nauvis", "nauvis")
  look("bloo0006", "gleba", "gleba")
  look("dust0007", "fulgora", "fulgora")
  check("frostbite: chosen picture kept", looks["frost002"].picture == "aquilo")
  -- colour matching on its own (used when no planet owns most of the ground)
  local refs = {nauvis = {0.345, 0.29, 0.198}, vulcanus = {0.354, 0.234, 0.179}, gleba = {0.326, 0.258, 0.199},
    fulgora = {0.398, 0.264, 0.224}, aquilo = {0.454, 0.508, 0.58}}
  check("colour match: snow white is aquilo", catalog.closest_picture({0.75, 0.76, 0.77}, refs) == "aquilo")

  -- Brimstone: lakes, red desert 3 : sand 1, dry trees, rocks, Nauvis cliffs
  local s = planet_surface("brim0001", 10)
  local land = {"red-desert-0", "sand-1"}
  local red = share_of(s, area, "red-desert-0", land)
  check("brimstone: red desert is about 3/4 of the land", red > 0.6 and red < 0.9, string.format("%.2f", red))
  check("brimstone: dry trees grow", count(s, {name = catalog.PLANTS["dry-trees"]}) > 0, count(s, {name = catalog.PLANTS["dry-trees"]}))
  check("brimstone: no forest trees", count(s, {name = catalog.PLANTS.forest}) == 0)
  check("brimstone: rocks", count(s, {name = catalog.ROCKS.rocks}) > 0, count(s, {name = catalog.ROCKS.rocks}))
  check("brimstone: cliffs", count(s, {type = "cliff"}) > 0, count(s, {type = "cliff"}))
  generate(s, 18) -- oil has no starting patch; regular patches start about 450 tiles out
  if count(s, {name = "crude-oil"}) == 0 then generate(s, 28) end -- (on some map seeds the first is further)
  check("brimstone: crude oil further out", count(s, {name = "crude-oil"}) > 0)
  check("brimstone: oil wells don't bring snow", s.count_tiles_filtered{name = {"snow-flat", "snow-lumpy",
    "snow-patchy", "ice-rough"}} == 0)
  check("brimstone: no pollution type (no enemies)", prototypes.space_location["pw-brim0001"].pollutant_type == nil)

  -- Glacier: archipelago in ammonia, snow 2 : ice 1, icebergs, freezing
  s = planet_surface("glac0003", 10)
  local liquid = s.count_tiles_filtered{area = area, name = {"ammoniacal-ocean", "ammoniacal-ocean-2"}}
  local total = s.count_tiles_filtered{area = area}
  info(string.format("glacier: %.0f%% ammonia ocean", 100 * liquid / total))
  check("glacier: ammonia sea between the islands", liquid / total > 0.1 and liquid / total < 0.9)
  local odd = {}
  for _, tile in pairs(s.find_tiles_filtered{area = area, limit = 100,
    -- (Space Age's lithium brine and fluorine vents make lumpy/patchy snow and rough ice around themselves)
    name = {"snow-flat", "ice-smooth", "ammoniacal-ocean", "ammoniacal-ocean-2", "snow-lumpy", "snow-patchy",
      "ice-rough"}, invert = true}) do
    odd[tile.name] = (odd[tile.name] or 0) + 1
  end
  check("glacier: only snow, ice and ammonia", next(odd) == nil, serpent.line(odd))
  local snow = share_of(s, area, "snow-flat", {"snow-flat", "ice-smooth"})
  check("glacier: snow is about 2/3 of the land", snow > 0.5 and snow < 0.82, string.format("%.2f", snow))
  check("glacier: icebergs", count(s, {name = catalog.ROCKS.icebergs}) > 0, count(s, {name = catalog.ROCKS.icebergs}))
  check("glacier: buildings need heating", prototypes.space_location["pw-glac0003"].entities_require_heating == true)
  check("glacier: no cliffs (none chosen)", count(s, {type = "cliff"}) == 0)

  -- Cinder: continents in lava, Vulcanus cliffs, lichen, volcanic rocks, demolishers
  s = planet_surface("cind0004", 12)
  local lava = s.count_tiles_filtered{area = area, name = {"lava", "lava-hot"}}
  info(string.format("cinder: %.0f%% lava", 100 * lava / s.count_tiles_filtered{area = area}))
  check("cinder: lava", lava > 0)
  check("cinder: vulcanus cliffs", count(s, {name = "cliff-vulcanus"}) > 0, count(s, {name = "cliff-vulcanus"}))
  check("cinder: lichen trees", count(s, {name = catalog.PLANTS.lichen}) > 0)
  check("cinder: volcanic rocks", count(s, {name = catalog.ROCKS["volcanic-rocks"]}) > 0)
  check("cinder: tungsten", count(s, {name = "tungsten-ore"}) > 0)
  local territories = #s.get_territories()
  check("cinder: demolisher territories", territories > 0, territories)
  info("cinder: demolishers alive in the generated area: " .. count(s, {type = "segmented-unit"}))

  -- Verdant: island, forests, biters
  s = planet_surface("verd0005", 12)
  check("verdant: forests", count(s, {name = catalog.PLANTS.forest}) > 100, count(s, {name = catalog.PLANTS.forest}))
  local spawners = count(s, {type = "unit-spawner"})
  check("verdant: biter nests", spawners > 0, spawners)
  check("verdant: no nests near the landing spot", nearest(s, "biter-spawner", 400) > 100, nearest(s, "biter-spawner", 400))
  check("verdant: pollution draws attacks", prototypes.space_location["pw-verd0005"].pollutant_type.name == "pollution")
  check("verdant: fish in the water", count(s, {name = "fish"}) > 0)
  check("verdant: decorations", #s.find_decoratives_filtered{area = {{-100, -100}, {100, 100}}} > 0)
  check("verdant: no cliffs (none chosen)", count(s, {type = "cliff"}) == 0)

  -- Bloom: slime lakes, gleba plants, stromatolites, pentapods
  s = planet_surface("bloo0006", 18) -- nests start 300-400 tiles out
  check("bloom: slime", s.count_tiles_filtered{area = area, name = {"wetland-light-green-slime", "gleba-deep-lake"}} > 0)
  check("bloom: gleba plants", count(s, {name = catalog.PLANTS["gleba-plants"]}) > 0)
  check("bloom: stromatolites", count(s, {name = catalog.ROCKS.stromatolites}) > 0)
  local pods = count(s, {name = {"gleba-spawner", "gleba-spawner-small"}})
  check("bloom: pentapod nests (in the swamps)", pods > 0, pods)
  check("bloom: spores draw attacks", prototypes.space_location["pw-bloo0006"].pollutant_type.name == "spores")

  -- Dustbowl: no liquid at all, ruins, scrap
  s = planet_surface("dust0007", 8)
  total = s.count_tiles_filtered{area = {{-256, -256}, {256, 256}}}
  check("dustbowl: no liquid, only its two ground tiles", s.count_tiles_filtered{area = {{-256, -256}, {256, 256}},
    name = {"fulgoran-sand", "fulgoran-dunes"}} == total)
  check("dustbowl: ruins", count(s, {name = catalog.ROCKS.ruins}) > 0, count(s, {name = catalog.ROCKS.ruins}))
  check("dustbowl: scrap", count(s, {name = "scrap"}) > 0)

  -- Pond: our continents shape on a water planet always has a starting pond near the landing spot
  local farthest = 0
  for seed = 1, 4 do
    local mgs = game.planets["pw-pond0008"].create_surface().map_gen_settings
    mgs.seed = seed * 104729
    local test = game.create_surface("pond-seed-" .. seed, mgs)
    generate(test, 3)
    local water = test.find_tiles_filtered{area = {{-96, -96}, {96, 96}}, name = {"water", "deepwater"}}
    local best = math.huge
    for _, tile in pairs(water) do
      best = math.min(best, math.sqrt(tile.position.x ^ 2 + tile.position.y ^ 2))
    end
    farthest = math.max(farthest, best)
    game.delete_surface(test)
  end
  check("pond: water within 80 tiles of the landing spot on 4 seeds", farthest <= 80,
    farthest == math.huge and "none" or math.floor(farthest))

  -- The safety net on a very unlucky seed: no starting geysers or iron anywhere near the landing spot
  local mgs = game.planets["pw-cind0004"].surface.map_gen_settings
  mgs.seed = 31337
  local unlucky = game.create_surface("unlucky", mgs)
  generate(unlucky, 8)
  for _, e in pairs(unlucky.find_entities_filtered{name = {"sulfuric-acid-geyser", "coal"}, area = {{-260, -260}, {260, 260}}}) do
    e.destroy()
  end
  local placed = remote.call("planet-workshop", "ensure_start", unlucky.index, "pw-cind0004")
  check("safety net: places the missing geyser and coal", #placed == 2, serpent.line(placed))
  local wells = unlucky.find_entities_filtered{name = "sulfuric-acid-geyser", area = {{-200, -200}, {200, 200}}}
  check("safety net: a cluster of geysers near the landing spot", #wells >= 3, #wells)
  local wet = 0
  for _, e in pairs(unlucky.find_entities_filtered{name = {"sulfuric-acid-geyser", "coal"}, area = {{-200, -200}, {200, 200}}}) do
    if unlucky.get_tile(e.position.x, e.position.y).prototype.fluid then wet = wet + 1 end
  end
  check("safety net: nothing placed in lava", wet == 0, wet)
  check("safety net: a coal patch near the landing spot", nearest(unlucky, "coal", 200) <= 200)
  check("safety net: does nothing when all is there", #remote.call("planet-workshop", "ensure_start", unlucky.index,
    "pw-cind0004") == 0)
  game.delete_surface(unlucky)

  -- Starting resources on several seeds (with the safety net): all within 200 tiles of the landing spot (fluids:
  -- sparse wells and vents)
  for _, case in ipairs{
    {"brim0001", {"pw-brim0001-ore-sulfite", "iron-ore", "stone"}},
    {"verd0005", {"iron-ore", "copper-ore", "coal", "stone"}},
    {"cind0004", {"tungsten-ore", "calcite", "coal"}, {"sulfuric-acid-geyser"}},
    {"glac0003", {"iron-ore", "copper-ore"}, {"fluorine-vent", "pw-glac0003-ore-cryo"}},
  } do
    local worst, worst_name, worst_fluid, worst_fluid_name = 0, "", 0, ""
    for seed = 1, 4 do
      local mgs = game.planets["pw-" .. case[1]].surface.map_gen_settings
      mgs.seed = seed * 7919
      local test = game.create_surface(case[1] .. "-seed-" .. seed, mgs)
      generate(test, case[3] and 10 or 7)
      -- the safety net, as on a first visit (these test surfaces aren't the planet's own, so call it directly)
      local placed = remote.call("planet-workshop", "ensure_start", test.index, "pw-" .. case[1])
      if #placed > 0 then info(case[1] .. " seed " .. seed .. ": the safety net placed " .. table.concat(placed, ", ")) end
      for _, name in ipairs(case[2]) do
        local d = nearest(test, name, 224)
        if d > worst then worst, worst_name = d, name end
      end
      for _, name in ipairs(case[3] or {}) do
        local d = nearest(test, name, 320)
        if d > worst_fluid then worst_fluid, worst_fluid_name = d, name end
      end
      game.delete_surface(test)
    end
    local function show(d, name) return name .. " " .. (d == math.huge and "none" or math.floor(d)) end
    check(case[1] .. ": starting ores within 200 tiles on 4 seeds", worst <= 200, "farthest: " .. show(worst, worst_name))
    if case[3] then
      check(case[1] .. ": starting wells/vents within 200 tiles on 4 seeds", worst_fluid <= 200,
        "farthest: " .. show(worst_fluid, worst_fluid_name))
    end
  end
end

-- designer ----------------------------------------------------------------------------------------------------

local function R(name, ...) return remote.call("planet-workshop", name, ...) end
local function state_get(t, path)
  for key in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[tonumber(key) or key]
  end
  return t
end
local spec = require("__planet-workshop__.lib.spec")

local function index_of_value(list, value)
  for i, v in ipairs(list) do if v == value then return i end end
  return 1
end

--- Finds a GUI element by its tags (depth first).
local function find(el, test)
  if el.tags and test(el.tags, el) then return el end
  for _, child in ipairs(el.children) do
    local found = find(child, test)
    if found then return found end
  end
  return nil
end

local function root(player) return player.gui.screen.pw_designer end

local function test_designer()
  local player = game.players[1]
  check("there is a player to design with", player ~= nil)
  R("start_designer")
  check("the designer window opens", root(player) ~= nil)
  check("the player flies freely (no body)", player.controller_type == defines.controllers.god)
  local designs = R("designer_designs")
  check("a blank planet to start from", #designs == 1 and designs[1].terrain.ground[1].tile == "sand-1")
  check("a fresh planet id", type(designs[1].id) == "string" and #designs[1].id == 8, designs[1].id)
  local surface = game.surfaces["pw-preview-" .. player.index]
  check("a preview surface", surface ~= nil)
  check("the preview camera is in the window", root(player) and root(player).body.right.camera ~= nil)

  -- every tab builds
  for tab = 1, 15 do
    local ok, err = pcall(R, "designer_tab", player.index, tab)
    check("tab " .. tab .. " builds", ok, err)
  end

  -- use the real controls: shape dropdown, liquid, a ground tile, a slider
  R("designer_tab", player.index, 2)
  local shape = find(root(player), function(t) return t.pw == "pick" and t.path == "terrain.shape" end)
  shape.selected_index = 5 -- continents
  R("designer_event", "on_gui_selection_state_changed", {element = shape, player_index = player.index})
  local liquid = find(root(player), function(t) return t.pw == "pick" and t.path == "terrain.liquid" end)
  liquid.selected_index = 2 -- lava
  R("designer_event", "on_gui_selection_state_changed", {element = liquid, player_index = player.index})
  local tile = find(root(player), function(t) return t.pw == "elem" and t.path == "terrain.ground.1.tile" end)
  tile.elem_value = "volcanic-ash-dark"
  R("designer_event", "on_gui_elem_changed", {element = tile, player_index = player.index})
  local add = find(root(player), function(t) return t.pw == "add-ground" end)
  R("designer_event", "on_gui_click", {element = add, player_index = player.index})
  local share = find(root(player), function(t) return t.pw == "number" and t.path == "terrain.ground.1.share" end)
  share.slider_value = 3
  R("designer_event", "on_gui_value_changed", {element = share, player_index = player.index})
  local d = R("designer_designs")[1]
  check("the controls change the planet", d.terrain.shape == "continents" and d.terrain.liquid == "lava" and
    d.terrain.ground[1].tile == "volcanic-ash-dark" and d.terrain.ground[1].share == 3 and #d.terrain.ground == 2,
    serpent.line(d.terrain))
  check("the slider's label follows it", share.parent.pw_value.caption[2] == "3")

  -- a resource, through the resources tab
  R("designer_tab", player.index, 4)
  local pick = find(root(player), function(t) return t.pw == "add-resource" end)
  pick.elem_value = "iron-ore"
  R("designer_event", "on_gui_elem_changed", {element = pick, player_index = player.index})
  check("a resource added", #R("designer_designs")[1].resources == 1)

  local second = R("designer_designs")[1].terrain.ground[2].tile
  return 600, function()
    local s = game.surfaces["pw-preview-" .. player.index]
    local area = {{-160, -160}, {160, 160}}
    local total = s.count_tiles_filtered{area = area}
    local chosen = s.count_tiles_filtered{area = area, name = {"volcanic-ash-dark", second, "lava", "lava-hot"}}
    check("the preview shows the new ground and lava", total > 0 and chosen == total, chosen .. "/" .. total)
    check("the preview has lava", s.count_tiles_filtered{area = area, name = {"lava", "lava-hot"}} > 0)
    check("the preview has iron near the start", s.count_entities_filtered{name = "iron-ore", area = area} > 0)
    local ash = s.count_tiles_filtered{area = area, name = "volcanic-ash-dark"}
    local other = s.count_tiles_filtered{area = area, name = second}
    info(string.format("preview: ash %.0f%% of the land (share 3 of 4 -> about 75%%)", 100 * ash / math.max(1, ash + other)))

    -- the code holds the planet exactly
    local code = R("designer_code", player.index)
    local pack = codes.decode_body(code:sub(5))
    local design = R("designer_designs")[1]
    local read = pack and pack.planets[1]
    if read then read.mods = nil end -- (the code also says which other mods it uses)
    -- (and the closest single enemy choice, for versions before 1.1: a planet without enemies is "none")
    check("the code carries the old enemy kind for older versions", read and read.enemies.kind == "none" and
      read.enemies.amount == 1, read and serpent.line(read.enemies))
    if read then read.enemies = {factions = read.enemies.factions} end
    check("Get code makes a code that reads back as the same planet", pack and same(read, design),
      pack and serpent.line(pack.planets[1].terrain))
    local count = R("designer_import", player.index, "junk with no code")
    check("importing junk adds nothing", count == 0 and #R("designer_designs") == 1)

    -- the preview uses exactly the map settings the loader gives the finished planet
    local n = R("designer_import", player.index, settings.startup["planet-workshop-planets"].value)
    check("importing the test codes adds their planets", n == 8 and #R("designer_designs") == 9, n)
    for i, design in ipairs(R("designer_designs")) do
      if design.id == "glac0003" then
        local dd = find(root(player), function(t) return t.pw == "select-design" end)
        dd.selected_index = i
        R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = player.index})
      end
    end
    local planet_mgs = prototypes.space_location["pw-glac0003"].map_gen_settings
    local preview_mgs = game.surfaces["pw-preview-" .. player.index].map_gen_settings
    -- (the planet's own ores show as stand-ins in the preview: count them as the same thing)
    local function own(k) return (k:gsub("pw%-glac0003%-ore%-[%w%-]+", "OWN"):gsub("pw%-k%-ore%-[%w%-]+%-%d+", "OWN")) end
    local function keys(t) local r = {} for k in pairs(t or {}) do r[#r + 1] = own(k) end table.sort(r) return table.concat(r, ",") end
    check("preview and planet: same property rules", keys(planet_mgs.property_expression_names) ==
      keys(preview_mgs.property_expression_names))
    local same_values = true
    local preview_props = {}
    for k, v in pairs(preview_mgs.property_expression_names) do preview_props[own(k)] = v end
    for k, v in pairs(planet_mgs.property_expression_names) do
      if preview_props[own(k)] ~= v then same_values = false end
    end
    check("preview and planet: same rule for each property", same_values)
    check("preview and planet: same tiles", keys(planet_mgs.autoplace_settings.tile.settings) ==
      keys(preview_mgs.autoplace_settings.tile.settings))
    check("preview and planet: same entities", keys(planet_mgs.autoplace_settings.entity.settings) ==
      keys(preview_mgs.autoplace_settings.entity.settings))
    local same_controls = true
    for k, v in pairs(planet_mgs.autoplace_controls) do
      local w = preview_mgs.autoplace_controls[k]
      if not w or math.abs(w.size - v.size) > 0.001 or math.abs(w.frequency - v.frequency) > 0.001 then
        same_controls = false
      end
    end
    check("preview and planet: same control values", same_controls)

    -- new, copy, delete (delete needs two clicks)
    R("designer_do", player.index, "new")
    check("New adds a blank planet", #R("designer_designs") == 10)
    R("designer_do", player.index, "copy")
    local all = R("designer_designs")
    check("Copy adds a copy with its own id", #all == 11 and all[11].id ~= all[10].id and all[11].name:find("copy"))
    R("designer_do", player.index, "delete")
    check("one click doesn't delete", #R("designer_designs") == 11)
    R("designer_do", player.index, "delete")
    check("the second click deletes", #R("designer_designs") == 10)
    R("designer_do", player.index, "walk")
    check("Fly around takes the player to the preview", player.surface.name == "pw-preview-" .. player.index)
    R("designer_do", player.index, "walk")
    check("...and back", player.surface.name == "nauvis")
    local ok = pcall(R, "designer_do", player.index, "get-code")
    check("the code window opens", ok and player.gui.screen.pw_designer_code ~= nil)

    -- Production, through the real controls: a planet with its own ore and fluid, pack, recipe and research
    R("designer_do", player.index, "new")
    R("designer_set", player.index, "name", "Roundtrip")
    for _, section in ipairs{"ores", "science", "recipes", "research"} do
      local built, err = pcall(R, "designer_tab", player.index, section)
      check("production section " .. section .. " builds (empty)", built, err)
    end
    R("designer_tab", player.index, "ores")
    R("designer_do", player.index, "add-ore", {kind = "solid"})
    R("designer_do", player.index, "add-ore", {kind = "fluid"})
    local name_field = find(root(player), function(t) return t.pw == "text" and t.path == "ores.1.name" end)
    name_field.text = "Glowstone"
    R("designer_event", "on_gui_text_changed", {element = name_field, player_index = player.index})
    local fluid_look = find(root(player), function(t) return t.pw == "pick" and t.path == "ores.2.base" end)
    fluid_look.selected_index = index_of_value(fluid_look.tags.values, "sulfuric-acid-geyser")
    R("designer_event", "on_gui_selection_state_changed", {element = fluid_look, player_index = player.index})
    local design = R("designer_designs")[#R("designer_designs")]
    check("own ore and fluid added, and to the resources", #design.ores == 2 and #design.resources == 2 and
      design.resources[1].resource == "@ore:ore1" and design.ores[1].name == "Glowstone" and
      design.ores[2].base == "sulfuric-acid-geyser", serpent.line(design.ores))

    R("designer_tab", player.index, "science")
    local on = find(root(player), function(t) return t.pw == "science-on" end)
    on.state = true
    R("designer_event", "on_gui_checked_state_changed", {element = on, player_index = player.index})
    local source = find(root(player), function(t) return t.pw == "ref-source" and t.path == "science.ingredients.1.name" end)
    source.selected_index = 2 -- the planet's own ore
    R("designer_event", "on_gui_selection_state_changed", {element = source, player_index = player.index})
    local spoil = find(root(player), function(t) return t.pw == "number" and t.path == "science.spoil_minutes" end)
    spoil.slider_value = 30
    R("designer_event", "on_gui_value_changed", {element = spoil, player_index = player.index})

    R("designer_tab", player.index, "recipes")
    R("designer_do", player.index, "add-recipe")
    source = find(root(player), function(t) return t.pw == "ref-source" and t.path == "recipes.1.ingredients.1.name" end)
    source.selected_index = 3 -- the planet's own fluid
    R("designer_event", "on_gui_selection_state_changed", {element = source, player_index = player.index})
    local category = find(root(player), function(t) return t.pw == "pick" and t.path == "recipes.1.category" end)
    category.selected_index = index_of_value(category.tags.values, "chemistry")
    R("designer_event", "on_gui_selection_state_changed", {element = category, player_index = player.index})
    local count = find(root(player), function(t) return t.pw == "num" and t.path == "recipes.1.results.1.amount" end)
    count.text = "3"
    R("designer_event", "on_gui_text_changed", {element = count, player_index = player.index})
    -- fluid temperatures: a second result of 500 degree steam, a water ingredient taken at 20-90 degrees, and a
    -- third result that was steam (with a temperature) and became an item
    local function click_add(path)
      local add = find(root(player), function(t) return t.pw == "add" and t.path == path end)
      R("designer_event", "on_gui_click", {element = add, player_index = player.index})
    end
    local function pick(path, signal)
      local button = find(root(player), function(t) return t.pw == "ref-elem" and t.path == path end)
      button.elem_value = signal
      R("designer_event", "on_gui_elem_changed", {element = button, player_index = player.index})
    end
    local function temp(path, text)
      local field = find(root(player), function(t) return t.pw == "temp" and t.path == path end)
      if not field then return false end
      field.text = text
      R("designer_event", "on_gui_text_changed", {element = field, player_index = player.index})
      return true
    end
    check("an item result has no temperature box", not find(root(player), function(t) return t.pw == "temp" end))
    click_add("recipes.1.results")
    pick("recipes.1.results.2.name", {type = "fluid", name = "steam"})
    check("a steam result gets a temperature box", temp("recipes.1.results.2.temperature", "500"))
    check("...but no range boxes (those are for ingredients)",
      not find(root(player), function(t) return t.pw == "temp" and t.path:find("results.2.min") end))
    click_add("recipes.1.ingredients")
    pick("recipes.1.ingredients.2.name", {type = "fluid", name = "water"})
    check("a water ingredient gets range boxes", temp("recipes.1.ingredients.2.min_temperature", "20") and
      temp("recipes.1.ingredients.2.max_temperature", "35"))
    temp("recipes.1.ingredients.2.max_temperature", "")
    check("an emptied box means no limit", R("designer_designs")[#R("designer_designs")].recipes[1].ingredients[2].max_temperature == nil)
    temp("recipes.1.ingredients.2.max_temperature", "90")
    check("the planet's own fluid (one temperature) has no boxes",
      not find(root(player), function(t) return t.pw == "temp" and t.path:find("ingredients.1.") end))
    click_add("recipes.1.results")
    pick("recipes.1.results.3.name", {type = "fluid", name = "steam"})
    temp("recipes.1.results.3.temperature", "300")
    pick("recipes.1.results.3.name", {type = "item", name = "iron-gear-wheel"})
    check("a result changed from steam to an item loses its temperature (and its box)",
      R("designer_designs")[#R("designer_designs")].recipes[1].results[3].temperature == nil and
      not find(root(player), function(t) return t.pw == "temp" and t.path:find("results.3") end))
    local function stored(path)
      return state_get(R("designer_designs")[#R("designer_designs")], path)
    end
    pick("recipes.1.results.2.name", {type = "fluid", name = "steam"}) -- the same fluid again
    check("picking the same fluid again keeps its temperature", stored("recipes.1.results.2.temperature") == 500,
      stored("recipes.1.results.2.temperature"))
    temp("recipes.1.results.2.temperature", "99999999999999999999")
    check("a huge number is kept within what a code can hold", stored("recipes.1.results.2.temperature") == 100000000,
      stored("recipes.1.results.2.temperature"))
    R("designer_tab", player.index, "recipes") -- (the window redraws: the box shows what is stored)
    local huge = find(root(player), function(t) return t.pw == "temp" and t.path == "recipes.1.results.2.temperature" end)
    check("...and the box shows it after a redraw", huge and huge.text == "100000000", huge and huge.text)
    temp("recipes.1.results.2.temperature", "-")
    check("a lone minus sign means no temperature", stored("recipes.1.results.2.temperature") == nil)
    temp("recipes.1.results.2.temperature", "500")
    -- a code from a modded game: crude oil (one temperature here) made at 300 degrees: its box is there to empty
    R("designer_set", player.index, "recipes.1.results.3", {name = "crude-oil", amount = 1, temperature = 300})
    R("designer_tab", player.index, "recipes")
    check("a temperature set on a one-temperature fluid gets a box (so it can be emptied)",
      temp("recipes.1.results.3.temperature", ""))
    check("...and emptying it clears it", stored("recipes.1.results.3.temperature") == nil)
    R("designer_tab", player.index, "recipes")
    check("...after which the box is gone",
      not find(root(player), function(t) return t.pw == "temp" and t.path == "recipes.1.results.3.temperature" end))
    R("designer_set", player.index, "recipes.1.results.3", {name = "iron-gear-wheel", amount = 1})
    R("designer_tab", player.index, "recipes")

    R("designer_tab", player.index, "research")
    R("designer_do", player.index, "add-technology")
    local add_reward = find(root(player), function(t) return t.pw == "add" and t.path == "technologies.1.effects" end)
    R("designer_event", "on_gui_click", {element = add_reward, player_index = player.index})
    source = find(root(player), function(t) return t.pw == "ref-source" and t.path == "technologies.1.effects.1.recipe" end)
    source.selected_index = 3 -- the planet's own recipe (after the pack recipe)
    R("designer_event", "on_gui_selection_state_changed", {element = source, player_index = player.index})
    local add_reward2 = find(root(player), function(t) return t.pw == "add" and t.path == "technologies.1.effects" end)
    R("designer_event", "on_gui_click", {element = add_reward2, player_index = player.index})
    local kind = find(root(player), function(t) return t.pw == "effect-type" and t.path == "technologies.1.effects.2" end)
    kind.selected_index = 3 -- mining productivity
    R("designer_event", "on_gui_selection_state_changed", {element = kind, player_index = player.index})
    local bonus = find(root(player), function(t) return t.pw == "num" and t.path == "technologies.1.effects.2.modifier" end)
    bonus.text = "15"
    R("designer_event", "on_gui_text_changed", {element = bonus, player_index = player.index})

    design = R("designer_designs")[#R("designer_designs")]
    local problems = {}
    local p = spec.normalize(design, problems)
    check("the designed planet has no problems", p and #problems == 0, serpent.line(problems))
    check("pack made from the own ore, spoils in 30 min", p.science and p.science.ingredients[1].name == "@ore:ore1" and
      p.science.spoil_minutes == 30, p.science and serpent.line(p.science.ingredients))
    check("recipe made from the own fluid, in a chemical plant, makes 3", p.recipes[1].ingredients[1].name == "@ore:fluid1" and
      p.recipes[1].category == "chemistry" and p.recipes[1].results[1].amount == 3, serpent.line(p.recipes[1]))
    local r1 = p.recipes[1]
    check("...plus 500 degree steam, from water at 20-90 degrees", r1.results[2] and r1.results[2].name == "steam" and
      r1.results[2].temperature == 500 and r1.ingredients[2] and r1.ingredients[2].min_temperature == 20 and
      r1.ingredients[2].max_temperature == 90, serpent.line(r1))
    local e = p.technologies[1] and p.technologies[1].effects or {}
    check("research unlocks the recipe and gives +15% mining productivity", e[1] and e[1].type == "unlock-recipe" and
      e[1].recipe == "@recipe:recipe1" and e[2] and e[2].type == "mining-drill-productivity-bonus" and
      math.abs(e[2].modifier - 0.15) < 0.001, serpent.line(e))
    R("designer_preview_now", player.index)
    local mgs = game.surfaces["pw-preview-" .. player.index].map_gen_settings
    check("the preview shows the own ore as an iron-ore stand-in",
      mgs.autoplace_settings.entity.settings["pw-k-ore-iron-ore-1"] ~= nil)
    for _, section in ipairs{"ores", "science", "recipes", "research"} do
      local built, err = pcall(R, "designer_tab", player.index, section)
      check("production section " .. section .. " builds (filled in)", built, err)
    end
    -- the code for the roundtrip suite (Get code also saves it to script-output/planet-workshop)
    R("designer_do", player.index, "get-code")
  end
end

-- testplay: checks and test play ----------------------------------------------------------------------------------

local function has_check(list, key, level)
  for _, c in ipairs(list) do
    if c.message[1] == "planet-workshop-check." .. key and (level == nil or c.level == level) then return true end
  end
  return false
end

local function check_keys(list)
  local keys = {}
  for _, c in ipairs(list) do keys[#keys + 1] = c.level .. ":" .. tostring(c.message[1]):gsub("^planet%-workshop%-", "") end
  return table.concat(keys, " ")
end

local function test_testplay()
  local player = game.players[1]
  local P = player.index
  R("start_designer")
  local list = R("designer_checks", P)
  check("a blank planet: warned that it has no resources", has_check(list, "no-resources", "warning"), check_keys(list))
  check("a blank planet: no problems", #list > 0 and list[1].level ~= "problem", check_keys(list))
  check("a blank planet: every building can be built (space-only ones don't count)", not has_check(list, "cant-build"),
    check_keys(list))

  -- an unplayable planet
  R("designer_set", P, "enemies.kind", "pentapods")
  R("designer_set", P, "physics.pressure", 0)
  R("designer_set", P, "terrain.liquid", "lava")
  R("designer_do", P, "add-ore", {kind = "solid"})
  R("designer_do", P, "add-ore", {kind = "fluid"}) -- (fluid1: for a temperature on the planet's own fluid)
  R("designer_set", P, "resources", {})
  R("designer_set", P, "recipes", {
    {key = "r1", name = "Nothing", ingredients = {{name = "iron-plate", amount = 1}}, results = {}, category = "crafting", time = 1},
    {key = "r2", name = "Hot soup", ingredients = {{name = "water", amount = 10}}, results = {{name = "iron-plate", amount = 1}},
      category = "smelting", time = 1},
    {key = "r3", name = "Ghost", ingredients = {{name = "@ore:gone", amount = 1}}, results = {{name = "iron-plate", amount = 1}},
      category = "crafting", time = 1},
    {key = "r4", name = "Sun steam", ingredients = {{name = "water", amount = 1}},
      results = {{name = "steam", amount = 1, temperature = 9000}}, category = "chemistry", time = 1},
    {key = "r5", name = "Picky", ingredients = {{name = "steam", amount = 1, min_temperature = 600}},
      results = {{name = "iron-plate", amount = 1}}, category = "chemistry", time = 1},
    {key = "r6", name = "Lukewarm", ingredients = {{name = "water", amount = 1}}, results = {{name = "steam", amount = 1}},
      category = "chemistry", time = 1},
    {key = "r7", name = "Two steams", ingredients = {{name = "steam", amount = 1, min_temperature = 165},
      {name = "steam", amount = 1, min_temperature = 400}}, results = {{name = "iron-plate", amount = 1}}, category = "chemistry", time = 1},
    {key = "r8", name = "Hot oil", ingredients = {{name = "crude-oil", amount = 1, min_temperature = 100}},
      results = {{name = "iron-plate", amount = 1}}, category = "chemistry", time = 1},
    {key = "r9", name = "Hot own fluid", ingredients = {{name = "iron-plate", amount = 1}},
      results = {{name = "@ore:fluid1", amount = 1, temperature = 300}}, category = "chemistry", time = 1},
  })
  R("designer_set", P, "technologies", {
    {key = "a", name = "Chicken", prerequisites = {"@tech:b"}, count = 10, time = 10, ingredients = {{name = "automation-science-pack", amount = 1}}, effects = {}},
    {key = "b", name = "Egg", prerequisites = {"@tech:a"}, count = 10, time = 10, ingredients = {{name = "iron-plate", amount = 1}}, effects = {}},
  })
  R("designer_set", P, "science", {name = "Odd pack", ingredients = {{name = "@ore:ore1", amount = 1}}, count = 1, time = 5,
    category = "crafting"})
  list = R("designer_checks", P)
  info("checks: " .. check_keys(list))
  check("no air: no rocket silo", has_check(list, "no-rocket-silo", "warning"))
  check("no air: other buildings that can't be built", has_check(list, "cant-build", "note"))
  check("pentapods without slime", has_check(list, "pentapods-need-slime", "warning"))
  check("lava: no water", has_check(list, "no-water", "note"))
  check("an own ore that never generates", has_check(list, "ore-not-generated", "warning"))
  check("no resources at all", has_check(list, "no-resources", "warning"))
  check("a recipe that makes nothing", has_check(list, "makes-nothing", "warning"))
  check("a result hotter than its fluid can be", has_check(list, "temperature-outside", "warning"))
  check("an ingredient range its fluid never reaches", has_check(list, "temperature-never", "warning"))
  check("steam at its normal 15 degrees (no power)", has_check(list, "cold-steam", "note"))
  check("the same fluid twice with different temperatures", has_check(list, "temperature-twice", "note"))
  local always = false
  for _, c in ipairs(list) do
    if c.message[1] == "planet-workshop-check.temperature-never" and serpent.line(c.message):find("degrees-always", 1, true) then always = true end
  end
  check("a one-temperature fluid's range is said as 'always N degrees'", always)
  local own = false
  for _, c in ipairs(list) do
    if c.message[1] == "planet-workshop-check.temperature-outside" and c.message[2] == "Hot own fluid" and c.message[3] == "New fluid" then own = true end
  end
  check("a temperature on the planet's own fluid is warned about, by its name", own)
  -- (vanilla furnaces have no pipes; a mod may add a smelting machine that has, and then there's nothing to warn about)
  local piped_smelter
  for _, e in pairs(prototypes.get_entity_filtered{{filter = "crafting-machine"}}) do
    if #e.fluidbox_prototypes > 0 and (e.crafting_categories or {}).smelting then piped_smelter = e.name end
  end
  check("a fluid in a furnace recipe: warned unless a smelting machine has pipes",
    has_check(list, "fluid-needs-machine", "warning") == (piped_smelter == nil), "piped smelter: " .. tostring(piped_smelter))
  check("a reference to an ore that doesn't exist", has_check(list, "missing-ref", "warning"))
  check("research that needs itself", has_check(list, "research-loop", "warning"))
  check("research with no rewards", has_check(list, "no-rewards", "note"))
  check("research paid in something labs don't take", has_check(list, "not-a-pack", "warning"))
  check("a pack no research uses", has_check(list, "pack-unused", "note"))
  check("problems and warnings come before notes", list[#list].level == "note")
  check("checks point to the section to fix them in", list[1].section ~= nil)
  for _, section in ipairs{"checks", "testplay"} do
    local ok, err = pcall(R, "designer_tab", P, section)
    check("the " .. section .. " section builds", ok, err)
  end
  local ok = pcall(R, "designer_do", P, "get-code")
  check("the code window opens with warnings", ok and player.gui.screen.pw_designer_code ~= nil)
  R("designer_do", P, "close", {window = "pw_designer_code"})

  -- fixed
  R("designer_set", P, "ores.2", nil) -- (the own fluid, only there for its temperature)
  R("designer_set", P, "physics.pressure", 1000)
  R("designer_set", P, "terrain.liquid", "slime")
  R("designer_set", P, "resources", {{resource = "@ore:ore1", frequency = 1, size = 1, richness = 1}})
  R("designer_set", P, "recipes", {})
  R("designer_set", P, "technologies", {
    {key = "a", name = "Chicken", prerequisites = {"@discovery"}, count = 10, time = 10, ingredients = {{name = "@pack", amount = 1}},
      effects = {{type = "laboratory-speed", modifier = 0.1}}},
  })
  list = R("designer_checks", P)
  check("fixed planet: no problems or warnings", #list == 0 or list[1].level == "note", check_keys(list))

  -- made to be a starting planet: what a new game needs
  R("designer_do", P, "new")
  R("designer_set", P, "starting_planet", true)
  R("designer_set", P, "resources", {{resource = "iron-ore", frequency = 1, size = 1, richness = 1},
    {resource = "copper-ore", frequency = 1, size = 1, richness = 1, starting = false}})
  R("designer_set", P, "physics.pressure", 5)
  R("designer_set", P, "physics.freezing", true)
  list = R("designer_checks", P)
  info("starting planet checks: " .. check_keys(list))
  check("starting planet: needs stone, coal and oil", has_check(list, "start-needs") and has_check(list, "start-needs-oil"))
  check("starting planet: copper should be near the start", has_check(list, "start-not-near"))
  check("starting planet: burner buildings need air", has_check(list, "start-burner"))
  check("starting planet: freezing", has_check(list, "start-freezing"))
  R("designer_set", P, "resources", {{resource = "iron-ore"}, {resource = "copper-ore"}, {resource = "stone"},
    {resource = "coal"}, {resource = "crude-oil"}})
  R("designer_set", P, "physics.pressure", 1000)
  R("designer_set", P, "physics.freezing", false)
  list = R("designer_checks", P)
  check("a good starting planet: no warnings", #list == 0 or list[1].level == "note", check_keys(list))
  R("designer_tab", P, "general")
  check("the starting planet switch is in General", find(root(player), function(t) return t.path == "starting_planet" end) ~= nil)
  local code = codes.decode_body(R("designer_code", P):sub(5))
  check("the code says it's made to be a starting planet", code and code.planets[1].starting_planet == true)

  -- a loaded planet's own ores are the real ones in the preview
  R("designer_import", P, settings.startup["planet-workshop-planets"].value)
  for i, d in ipairs(R("designer_designs")) do
    if d.id == "brim0001" then
      local dd = find(root(player), function(t) return t.pw == "select-design" end)
      dd.selected_index = i
      R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
    end
  end
  local mgs = game.surfaces["pw-preview-" .. P].map_gen_settings
  check("a loaded planet's preview has its real ore", mgs.autoplace_settings.entity.settings["pw-brim0001-ore-sulfite"] ~= nil)

  -- a planet to test play: iron, biters, its own physics
  R("designer_do", P, "new")
  R("designer_set", P, "name", "Testbed")
  R("designer_set", P, "resources", {{resource = "iron-ore", frequency = 1, size = 1, richness = 1}})
  R("designer_set", P, "enemies.kind", "biters")
  R("designer_set", P, "physics.gravity", 5)
  R("designer_set", P, "physics.pressure", 800)
  R("designer_set", P, "physics.solar_power", 200)
  R("designer_set", P, "physics.day_length", 10)
  R("designer_do", P, "test-start")
  check("starting right after a change waits for a fresh preview", player.controller_type == defines.controllers.god)

  return 10, function()
    local surface = game.surfaces["pw-preview-" .. P]
    check("test play: the player has a body", player.controller_type == defines.controllers.character and player.character ~= nil)
    check("test play: on the preview planet", player.surface == surface)
    check("test play: the designer window is put away", root(player) == nil)
    check("test play: the way back is on screen", player.gui.top.pw_test_bar ~= nil)
    check("test play: the landing kit", player.character and
      player.character.get_main_inventory().get_item_count("electric-mining-drill") == 20)
    check("test play: its own force, everything researched", player.force.name == "pw-test-" .. P and
      player.force.technologies["automation"].researched)
    check("test play: the planet's gravity", math.abs(surface.get_property("gravity") - 5) < 0.001, surface.get_property("gravity"))
    check("test play: the planet's pressure", math.abs(surface.get_property("pressure") - 800) < 0.001)
    check("test play: solar power", math.abs(surface.solar_power_multiplier - 2) < 0.001, surface.solar_power_multiplier)
    check("test play: day and night", not surface.always_day and surface.ticks_per_day == 36000, surface.ticks_per_day)
    check("test play: enemies are awake", not surface.peaceful_mode)
    check("test play: iron near the landing spot", nearest(surface, "iron-ore", 224) <= 200)
    local built = surface.create_entity{name = "stone-furnace", position = {20, 20}, force = player.force}
    check("test play: buildings can be built", built ~= nil)

    R("designer_do", P, "test-stop")
    check("back: no body", player.controller_type == defines.controllers.god and player.character == nil)
    check("back: in the designer room", player.surface.name == "nauvis" and player.force.name == "player")
    check("back: the window is back", root(player) ~= nil and player.gui.top.pw_test_bar == nil)
    check("back: free crafting is off", not player.cheat_mode)

    -- options: nothing researched, free crafting, no kit; then dying ends it
    R("designer_tab", P, "testplay")
    for key, value in pairs{kit = "none", research = "none"} do
      local dd = find(root(player), function(t) return t.pw == "test-pick" and t.key == key end)
      dd.selected_index = index_of_value(dd.tags.values, value)
      R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
    end
    for key, value in pairs{free_crafting = true, enemies = false} do
      local box = find(root(player), function(t) return t.pw == "test-check" and t.key == key end)
      box.state = value
      R("designer_event", "on_gui_checked_state_changed", {element = box, player_index = P})
    end
    local start = find(root(player), function(t) return t.pw == "test-start" end)
    R("designer_event", "on_gui_click", {element = start, player_index = P})
    return 10, function()
      check("test play again (options)", player.controller_type == defines.controllers.character and player.cheat_mode and
        not player.force.technologies["automation"].researched and
        player.character.get_main_inventory().get_item_count("electric-mining-drill") == 0)
      check("enemies asleep when asked", surface.peaceful_mode)
      R("designer_do", P, "test-stop")
      R("designer_tab", P, "testplay")
      local kit = find(root(player), function(t) return t.pw == "test-pick" and t.key == "kit" end)
      kit.selected_index = index_of_value(kit.tags.values, "newgame")
      R("designer_event", "on_gui_selection_state_changed", {element = kit, player_index = P})
      R("designer_do", P, "test-start")
      return 10, function()
        check("the New game kit", player.character and player.character.get_item_count("burner-mining-drill") == 1 and
          player.character.get_item_count("pistol") == 1 and player.character.get_item_count("electric-mining-drill") == 0)
        player.character.die()
        return 120, function()
        check("dying ends test play", player.controller_type == defines.controllers.god and player.character == nil and
          player.surface.name == "nauvis" and R("designer_player", P).testing == nil, player.controller_type)
        check("dying: the window is back", root(player) ~= nil)
        local placed = R("designer_settle", P)
        check("the preview runs the starting safety net", type(placed) == "table")
        return 1200, function()
          check("no body turns up later", player.character == nil and player.controller_type == defines.controllers.god,
            player.controller_type)
        end
      end
    end
    end
  end
end

-- startarea: a hand-made start area, made with the map editor ----------------------------------------------------

local function test_startarea()
  local player = game.players[1]
  local P = player.index
  player.admin = true
  R("start_designer")
  R("designer_set", P, "name", "Startland")
  R("designer_set", P, "resources", {{resource = "iron-ore", frequency = 1, size = 1, richness = 1}})
  R("designer_set", P, "terrain.plants.styles", {"forest"})
  R("designer_do", P, "add-ore", {kind = "solid"})
  R("designer_tab", P, "start")
  local on = find(root(player), function(t) return t.pw == "start-on" end)
  on.state = true
  R("designer_event", "on_gui_checked_state_changed", {element = on, player_index = P})
  local size = find(root(player), function(t) return t.pw == "pick" and t.path == "start.radius" end)
  size.selected_index = 1 -- 32 tiles
  R("designer_event", "on_gui_selection_state_changed", {element = size, player_index = P})
  local d = R("designer_designs")[1]
  check("a start area is switched on, on the preview's world", d.start and d.start.radius == 32 and
    d.start.seed == R("designer_player", P).seed, d.start and serpent.line(d.start))
  local seed_button = find(root(player), function(t) return t.pw == "reseed" end)
  check("New seed still works with no changes", seed_button and seed_button.enabled)
  local edit = find(root(player), function(t) return t.pw == "start-edit" end)
  R("designer_event", "on_gui_click", {element = edit, player_index = P})

  return 10, function()
    local s = game.surfaces["pw-preview-" .. P]
    check("the map editor opens on the preview", player.controller_type == defines.controllers.editor and player.surface == s,
      player.controller_type)
    check("the editor bar is on screen", player.gui.top.pw_start_bar ~= nil)
    -- changes, as the editor would make them
    local water = {}
    for x = 10, 14 do for y = 10, 14 do water[#water + 1] = {name = "water", position = {x, y}} end end
    s.set_tiles(water)
    s.set_tiles({{name = "sand-1", position = {10, 10}}, {name = "water", position = {10, 10}}})
    for x = -10, -8 do for y = -10, -8 do
      for _, e in pairs(s.find_entities_filtered{position = {x + 0.5, y + 0.5}, radius = 0.6}) do e.destroy() end
      s.create_entity{name = "copper-ore", position = {x + 0.5, y + 0.5}, amount = 777}
    end end
    s.create_entity{name = "wooden-chest", position = {-3.5, 5.5}, force = "player"}
    local gone
    for _, e in pairs(s.find_entities_filtered{area = {{-28, -28}, {28, 28}}, type = {"tree", "resource", "simple-entity"}}) do
      if e.position.x > 0 and e.position.y < 0 then gone = {name = e.name, x = e.position.x, y = e.position.y}; e.destroy(); break end
    end
    info("taken away: " .. serpent.line(gone))
    -- the ore brush for the planet's own ore
    R("designer_do", P, "brush")
    check("the ore brush is in the cursor", player.cursor_stack.valid_for_read and player.cursor_stack.name == "pw-ore-brush")
    R("designer_event", "on_player_selected_area", {item = "pw-ore-brush", player_index = P, surface = s,
      area = {left_top = {x = -20, y = 5}, right_bottom = {x = -16, y = 9}}})
    local stand_in = s.find_entities_filtered{position = {-18.5, 6.5}, radius = 0.5, type = "resource"}[1]
    check("the brush places the planet's own ore", stand_in ~= nil and stand_in.name:find("pw%-k%-ore") ~= nil,
      stand_in and stand_in.name)
    R("designer_do", P, "start-save")
    check("Save: back to the designer", player.controller_type == defines.controllers.god and root(player) ~= nil and
      player.gui.top.pw_start_bar == nil)
    d = R("designer_designs")[1]
    local st = d.start
    local tiles = 0
    for _, run in ipairs(st.tiles) do tiles = tiles + run[3] end
    check("the water is kept (25 tiles)", tiles == 25 and st.palette[1] == "water", tiles .. " " .. serpent.line(st.palette))
    local copper, own, chest = 0, 0, 0
    for _, a in ipairs(st.add) do
      if a.name == "copper-ore" and a.amount == 777 then copper = copper + 1 end
      if a.name == "@ore:ore1" then own = own + 1 end
      if a.name == "wooden-chest" then chest = chest + 1 end
    end
    check("the copper is kept with its amount", copper == 9, copper)
    check("the own ore is kept as the planet's ore", own == 16, own)
    check("buildings aren't kept", chest == 0)
    local removed = false
    for _, r in ipairs(st.remove) do
      if gone and r.name == gone.name and math.abs(r.x - gone.x) < 0.01 and math.abs(r.y - gone.y) < 0.01 then removed = true end
    end
    check("what was taken away is kept", gone == nil or removed)
    seed_button = find(root(player), function(t) return t.pw == "reseed" end)
    check("New seed is locked once there are changes", seed_button and not seed_button.enabled)
    return 5, function()
      R("designer_settle", P)
      s = game.surfaces["pw-preview-" .. P]
      check("the preview shows the changes: water", s.get_tile(12, 12).name == "water")
      check("the preview shows the changes: copper", s.count_entities_filtered{name = "copper-ore", area = {{-10, -10}, {-7, -7}}} == 9)
      check("the preview shows the changes: own ore", s.count_entities_filtered{area = {{-20, 5}, {-16, 9}}, type = "resource"} == 16)
      check("the preview shows the changes: taken away", gone == nil or
        s.count_entities_filtered{name = gone.name, position = {gone.x, gone.y}, radius = 0.01} == 0)
      check("the preview shows the changes: no chest", s.count_entities_filtered{name = "wooden-chest"} == 0)
      local code = R("designer_code", P)
      local pack = codes.decode_body(code:sub(5))
      local problems = {}
      local p = pack and spec.normalize(pack.planets[1], problems)
      check("the code holds the start area", p and p.start and p.start.seed == d.start.seed and #p.start.add == #st.add and
        #problems == 0, serpent.line(problems))
      -- edit again: the changes so far are there; Cancel keeps them as they were
      R("designer_do", P, "start-edit")
      return 10, function()
        s = game.surfaces["pw-preview-" .. P]
        check("editing again shows the changes so far", player.controller_type == defines.controllers.editor and
          s.get_tile(12, 12).name == "water")
        s.set_tiles({{name = "sand-1", position = {12, 12}}})
        R("designer_do", P, "start-cancel")
        local again = R("designer_designs")[1].start
        local t2 = 0
        for _, run in ipairs(again.tiles) do t2 = t2 + run[3] end
        check("Cancel throws away the new change", t2 == 25 and player.controller_type == defines.controllers.god)
        R("designer_do", P, "get-code") -- (for the roundtrip suite)
        -- smaller: changes outside go
        R("designer_set", P, "start.radius", 32)
        R("designer_tab", P, "start")
        check("the start section builds with changes", root(player) ~= nil)
      end
    end
  end
end

-- startplanet: a new game started on Verdant ---------------------------------------------------------------------

-- The Planet Designer scenario's own map is tiny (64 x 64 tiles), like the one this suite runs on (tools/run_tests.sh
-- makes it so). Found by a real-input test of the scenario (1.0.3): the preview took its size from the game's map and
-- never finished; the "How it works" guide was hidden behind the window rebuilt when the screen size became known; a
-- typed name showed in the planet list only after the next rebuild.
local function test_tinymap()
  local player = game.players[1]
  local P = player.index
  check("the game's map is tiny here (as in the scenario)", game.surfaces.nauvis.map_gen_settings.width == 64,
    tostring(game.surfaces.nauvis.map_gen_settings.width))
  R("start_designer")
  local function order()
    local at = {}
    for i, el in ipairs(player.gui.screen.children) do at[el.name] = i end
    return at.pw_designer, at.pw_designer_help
  end
  local main, help = order()
  check("the guide opens in front of the designer", help and main and help > main, tostring(main) .. " / " .. tostring(help))
  R("designer_event", "on_display_changed", {player_index = P}) -- the screen size becomes known just after joining
  -- (bring_to_front changes what is drawn on top but not the order of screen.children, so which window is in front
  -- after a rebuild can't be read here; a real game showed the guide in front with the fix, behind without it)
  check("the guide is still open after the window is rebuilt", player.gui.screen.pw_designer_help ~= nil)
  -- Esc closes the guide (the game sends on_gui_closed for the window the player has open)
  check("the guide is the player's open window (so Esc closes it)", player.opened == player.gui.screen.pw_designer_help)
  R("designer_event", "on_gui_closed", {element = player.gui.screen.pw_designer_help, player_index = P})
  check("... and closing it removes it, leaving the designer", player.gui.screen.pw_designer_help == nil and root(player) ~= nil)
  -- typing a name shows it in the planet list and the starting-planet hint straight away
  local field = find(root(player), function(t) return t.pw == "text" and t.path == "name" end)
  field.text = "Tiny Test"
  R("designer_event", "on_gui_text_changed", {element = field, player_index = P})
  local list = find(root(player), function(t) return t.pw == "select-design" end)
  check("a typed name shows in the planet list at once", list and list.items[list.selected_index] == "Tiny Test",
    list and tostring(list.items[list.selected_index]))
  local hint = root(player).pw_start_hint
  local function find_named(el, name)
    if el.name == name then return el end
    for _, c in pairs(el.children) do local f = find_named(c, name) if f then return f end end
  end
  hint = find_named(root(player), "pw_start_hint")
  check("... and in the starting-planet hint", hint and serpent.line(hint.caption):find("Tiny Test", 1, true) ~= nil,
    hint and serpent.line(hint.caption))
  -- the preview finishes by itself (no designer_settle), on an unlimited surface
  return 1200, function()
    local s = game.surfaces["pw-preview-" .. P]
    check("the preview's surface has no size limit", s.map_gen_settings.width >= 1000000 and s.map_gen_settings.height >= 1000000,
      s.map_gen_settings.width .. " x " .. s.map_gen_settings.height)
    local n = 0
    for x = -7, 6 do for y = -7, 6 do if s.is_chunk_generated({x, y}) then n = n + 1 end end end
    check("the whole preview was generated (196 chunks)", n == 196, n)
    check("the preview finished by itself", R("designer_pending", P) == false)
    local making = find_named(root(player), "pw_making")
    check("... and the window no longer says it's making it", making == nil or not making.visible)
  end
end

local function test_startplanet()
  local V = "pw-verd0005"
  local player = game.players[1]
  info("level: " .. serpent.line(script.level))
  check("the starting planet is known", report().start_planet and report().start_planet.planet == V,
    serpent.line(report().start_planet))
  check("the player starts on Verdant", player.surface.name == V, player.surface.name)
  check("with a body", player.character ~= nil and player.character.surface.name == V)
  local s = game.surfaces[V]
  local spawn = player.force.get_spawn_position(s)
  check("the force's spawn point is on Verdant", s ~= nil and math.abs(player.position.x - spawn.x) < 40 and
    math.abs(player.position.y - spawn.y) < 40, serpent.line(spawn))
  check("Verdant's discovery is researched", player.force.technologies[V .. "-discovery"].researched)
  local crash_here = s.count_entities_filtered{name = "crash-site-spaceship"}
  local crash_nauvis = game.surfaces.nauvis.count_entities_filtered{name = "crash-site-spaceship"}
  info("crash site: Verdant " .. crash_here .. ", Nauvis " .. crash_nauvis)
  check("no crash site left on Nauvis", crash_nauvis == 0)
  check("the starting items", player.get_item_count("burner-mining-drill") >= 1 or
    (player.character and player.character.get_item_count("burner-mining-drill") >= 1), player.get_item_count("pistol"))
  check("iron near the start", nearest(s, "iron-ore", 224) <= 200)
  if player.controller_type == defines.controllers.cutscene then player.exit_cutscene() end
  return 60, function()
    check("the start area is charted", player.force.is_chunk_charted(s, {0, 0}) and player.force.is_chunk_charted(s, {5, 5}))
    check("Nauvis is still there, to fly to later", game.planets.nauvis.surface ~= nil)
    if player.character then player.character.die() end
    return 1200, function()
      check("after dying, the player respawns on Verdant", player.surface.name == V and player.character ~= nil,
        player.surface.name .. " " .. tostring(player.controller_type))
    end
  end
end

-- share: remixes, packs, mods and the share picture -------------------------------------------------------------

local function test_share()
  local player = game.players[1]
  local P = player.index
  R("start_designer")
  R("designer_set", P, "name", "Mine")
  R("designer_set", P, "terrain.ground", {{tile = "volcanic-ash-dark", share = 1}})
  local mine = codes.decode_body(R("designer_code", P):sub(5)).planets[1]
  check("a code lists the other mods it uses", mine.mods and mine.mods["space-age"] ~= nil, serpent.line(mine.mods))

  R("designer_import", P, settings.startup["planet-workshop-planets"].value)
  local brim_index
  for i, d in ipairs(R("designer_designs")) do if d.id == "brim0001" then brim_index = i end end
  local dd = find(root(player), function(t) return t.pw == "select-design" end)
  dd.selected_index = brim_index
  R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
  local brim = R("designer_designs")[brim_index]
  check("an imported planet remembers how it came", brim._original ~= nil and brim.author ~= player.name, brim.author)
  R("designer_tab", P, "general")
  check("General says whose planet it is", find(root(player), function(t, el)
    return el.type == "label" and type(el.caption) == "table" and el.caption[1] == "planet-workshop-designer.imported-banner" end) ~= nil)

  -- unchanged: shared as it is
  R("designer_do", P, "get-code")
  local code = player.gui.screen.pw_designer_code.code.text
  local planet = codes.decode_body(code:sub(5)).planets[1]
  check("an unchanged import is shared as the original", planet.id == "brim0001" and planet.author == brim.author and
    planet._original == nil)
  -- changed: a remix
  local author = brim.author
  R("designer_set", P, "physics.gravity", 3)
  R("designer_do", P, "get-code")
  code = player.gui.screen.pw_designer_code.code.text
  planet = codes.decode_body(code:sub(5)).planets[1]
  check("a changed import is shared as a remix: own id, new author, credit", planet.id ~= "brim0001" and
    planet.author == player.name and planet.credits and planet.credits[1].name == "Brimstone" and
    planet.credits[1].author == author, serpent.line({planet.id, planet.author, planet.credits}))
  check("the designer keeps the remix", R("designer_designs")[brim_index].id == planet.id and
    R("designer_designs")[brim_index]._original == nil)
  check("the Share window says so", find(player.gui.screen.pw_designer_code, function(t, el)
    return el.type == "label" and type(el.caption) == "table" and el.caption[1] == "planet-workshop-designer.now-remix" end) ~= nil)
  local problems = {}
  local p = spec.normalize(planet, problems)
  check("the remix code is a good planet", p and #problems == 0 and p.credits[1].author == author, serpent.line(problems))

  -- a pack: tick two more planets (each tick remakes the Share window)
  for _ = 1, 2 do
    local box = find(player.gui.screen.pw_designer_code, function(t, el) return t.pw == "share-pick" and el.enabled and not el.state end)
    box.state = true
    R("designer_event", "on_gui_checked_state_changed", {element = box, player_index = P})
  end
  code = player.gui.screen.pw_designer_code.code.text
  local pack = codes.decode_body(code:sub(5))
  check("a pack code holds three planets", pack and #pack.planets == 3, pack and #pack.planets)
  local before = #R("designer_designs")
  local n = R("designer_import", P, code)
  check("importing the pack brings all three (as updates of the same planets)", n == 3 and #R("designer_designs") == before, n)

  -- loading a code again never throws away work: a planet changed since then is kept as a copy
  local function named(name)
    local out = {}
    for _, d in ipairs(R("designer_designs")) do if d.name == name then out[#out + 1] = d end end
    return out
  end
  local function pick(name)
    for i, d in ipairs(R("designer_designs")) do
      if d.name == name then
        local list = find(root(player), function(t) return t.pw == "select-design" end)
        list.selected_index = i
        R("designer_event", "on_gui_selection_state_changed", {element = list, player_index = P})
        return
      end
    end
  end
  R("designer_do", P, "examples")
  local total = #R("designer_designs")
  R("designer_do", P, "examples")
  check("the Examples button twice: still one of each", #R("designer_designs") == total, #R("designer_designs") .. " / " .. total)
  pick("Emberfall")
  R("designer_set", P, "physics.gravity", 4)
  R("designer_do", P, "examples")
  local fresh, kept = named("Emberfall")[1], named("Emberfall (changed)")[1]
  check("... after changing one: the changed planet is kept, as a remix", kept and kept.physics.gravity == 4 and
    kept.id ~= fresh.id and kept.author == player.name and kept.credits and kept.credits[#kept.credits].name == "Emberfall",
    kept and serpent.line({kept.id, kept.author, kept.credits}))
  check("... beside a fresh one", fresh and fresh.physics.gravity ~= 4 and #R("designer_designs") == total + 1,
    fresh and fresh.physics.gravity)
  pick("Mine")
  local my_code = R("designer_code", P)
  R("designer_set", P, "physics.gravity", 7)
  R("designer_import", P, my_code)
  local mine_kept = named("Mine (changed)")[1]
  check("an older code of your own planet doesn't replace your changes either", mine_kept and mine_kept.physics.gravity == 7 and
    (mine_kept.author or "") == player.name and #(mine_kept.credits or {}) == 0, mine_kept and serpent.line(mine_kept.credits))

  -- deleting a planet while someone else (player 2) is looking at another one: they stay on theirs
  local function delete_first(their_current)
    R("designer_set_player", 2, {current = their_current})
    local theirs = R("designer_designs")[their_current].id
    R("designer_set_player", P, {current = 1})
    R("designer_do", P, "delete")
    R("designer_do", P, "delete")
    local now = R("designer_designs")[R("designer_player", 2).current]
    return now and now.id == theirs, now and now.name
  end
  R("designer_do", P, "new")
  local stays, name = delete_first(3)
  check("deleting a planet leaves another player on the one they were changing", stays, name)
  local many = #R("designer_designs")
  R("designer_set_player", 2, {current = 1, editing = {tick = 1}})
  R("designer_set_player", P, {current = 1})
  R("designer_do", P, "delete")
  R("designer_do", P, "delete")
  check("a planet someone is editing or test playing can't be deleted", #R("designer_designs") == many, #R("designer_designs"))
  R("designer_set_player", 2, {current = 1, editing = false})

  -- a copy of someone else's planet is a remix
  for i, d in ipairs(R("designer_designs")) do
    if d.id == "verd0005" then
      dd = find(root(player), function(t) return t.pw == "select-design" end)
      dd.selected_index = i
      R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
    end
  end
  R("designer_do", P, "copy")
  local all = R("designer_designs")
  local copy = all[#all]
  check("Copy of someone else's planet credits them", copy.author == player.name and copy.credits and
    copy.credits[1].name == "Verdant" and copy._original == nil, serpent.line(copy.credits))

  -- a planet made with a mod this game doesn't have
  local foreign = codes.decode_body(R("designer_code", P):sub(5)).planets[1]
  foreign.id = "modd0001"
  foreign.name = "Modded"
  foreign.mods = {["no-such-mod"] = "1.0.0"}
  local modcode = codes.encode({foreign})
  R("designer_import", P, modcode)
  local list = R("designer_checks", P)
  check("Checks warn about a mod that isn't here", has_check(list, "needs-mod", "warning"), check_keys(list))

  -- the share picture (headless can't draw, but the card is made and the call works)
  local ok, err = pcall(R, "designer_do", P, "share-picture")
  check("Save share picture works", ok, err)

  -- the planet's description in game says who made it
  local desc = serpent.line(prototypes.space_location["pw-brim0001"].localised_description)
  check("a planet's description says who made it", desc:find("planet-workshop.made-by", 1, true) ~= nil, desc)
end

-- examples: the example planets, in the designer and loaded as real planets ---------------------------------------

local function test_examples()
  local player = game.players[1]
  local P = player.index
  -- loaded from their code (run_tests.sh puts the examples in the setting for this suite)
  check("the three examples load with no problems", #report().planets == 3 and #report().problems == 0,
    serpent.line(report().problems))
  for _, entry in ipairs(report().planets) do
    local s = game.planets[entry.planet].create_surface()
    generate(s, 5)
    local res = s.count_entities_filtered{type = "resource"}
    check(entry.name .. " generates with resources", res > 0, res)
  end
  -- in the designer, through the Examples button
  R("start_designer")
  local button = find(root(player), function(t) return t.pw == "examples" end)
  R("designer_event", "on_gui_click", {element = button, player_index = P})
  local designs = R("designer_designs")
  check("the Examples button loads three planets", #designs == 4, #designs)
  for i = 2, #designs do
    local dd = find(root(player), function(t) return t.pw == "select-design" end)
    dd.selected_index = i
    R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
    local list = R("designer_checks", P)
    info(designs[i].name .. ": " .. check_keys(list))
    for _, c in ipairs(list) do if c.message[1] == "planet-workshop-check.cant-build" then info("  " .. serpent.line(c.message[2])) end end
    check(designs[i].name .. " has no problems or warnings", #list == 0 or list[1].level == "note", check_keys(list))
  end
end

-- fuzz: random and broken planets (tools/fuzz_planets.py) ------------------------------------------------------

local function test_fuzz()
  local r = report()
  info(#r.planets .. " planets loaded, " .. #r.problems .. " problems reported")
  check("fuzz: the game started with all the random codes (no crash while loading)", true)
  check("fuzz: the good ones loaded", #r.planets >= 25, #r.planets)
  check("fuzz: the broken parts were reported", #r.problems >= 20, #r.problems)
  -- every planet's surface: generated, safety net, start area
  local made, failed = 0, 0
  for _, entry in ipairs(r.planets) do
    local ok, err = pcall(function()
      local s = game.planets[entry.planet].create_surface()
      s.request_to_generate_chunks({0, 0}, 2)
      s.force_generate_chunk_requests()
    end)
    if ok then made = made + 1 else failed = failed + 1; info("surface " .. entry.name .. ": " .. tostring(err)) end
  end
  check("fuzz: every planet's surface generates", failed == 0 and made == #r.planets, made .. " made, " .. failed .. " failed")

  -- the designer: import them all, open every section of every planet, run its checks, make its code
  local player = game.players[1]
  local P = player.index
  player.admin = true
  R("start_designer")
  local n = R("designer_import", P, settings.startup["planet-workshop-planets"].value)
  check("fuzz: the designer imports the readable planets", n >= #r.planets, n)
  local designs = R("designer_designs")
  local sections, errors = 0, {}
  for i = 1, #designs do
    R("designer_player", P) -- (keeps the player state made)
    local dd = find(root(player), function(t) return t.pw == "select-design" end)
    dd.selected_index = i
    local ok, err = pcall(R, "designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
    if not ok then errors[#errors + 1] = designs[i].name .. " select: " .. tostring(err) end
    for _, section in ipairs{"general", "terrain", "nature", "resources", "enemies", "start", "physics", "space", "look",
      "ores", "science", "recipes", "research", "checks", "testplay"} do
      local built, err2 = pcall(R, "designer_tab", P, section)
      if built then sections = sections + 1 else errors[#errors + 1] = designs[i].name .. " " .. section .. ": " .. tostring(err2) end
    end
    local ok3, err3 = pcall(R, "designer_checks", P)
    if not ok3 then errors[#errors + 1] = designs[i].name .. " checks: " .. tostring(err3) end
    local ok4, code = pcall(R, "designer_code", P)
    if ok4 then
      local pack = codes.decode_body(code:sub(5))
      local problems = {}
      if not (pack and spec.normalize(pack.planets[1], problems)) then errors[#errors + 1] = designs[i].name .. ": its code doesn't read back" end
    else
      errors[#errors + 1] = designs[i].name .. " code: " .. tostring(code)
    end
    local ok5, err5 = pcall(R, "designer_do", P, "get-code")
    if not ok5 then errors[#errors + 1] = designs[i].name .. " share window: " .. tostring(err5) end
    R("designer_do", P, "close", {window = "pw_designer_code"})
  end
  for k = 1, math.min(#errors, 15) do info("error: " .. errors[k]) end
  check("fuzz: every section of every planet opens, checks run, codes made", #errors == 0,
    #errors .. " errors, " .. sections .. " sections built")
  -- very long texts typed into the designer (its text boxes have no limit; codes cut them)
  R("designer_do", P, "new")
  local long = string.rep("Long words ünïcödé ", 40)
  R("designer_set", P, "name", long)
  R("designer_set", P, "author", long)
  R("designer_set", P, "description", long .. long)
  R("designer_do", P, "add-ore", {kind = "solid"})
  R("designer_set", P, "ores.1.name", long)
  R("designer_set", P, "science", {name = long, ingredients = {{name = "@ore:ore1", amount = 1}}, count = 1, time = 1, category = "crafting"})
  R("designer_do", P, "add-recipe")
  R("designer_set", P, "recipes.1.name", long)
  R("designer_do", P, "add-technology")
  R("designer_set", P, "technologies.1.name", long)
  R("designer_set", P, "credits", {{name = long, author = long}})
  local long_errors = {}
  for _, section in ipairs{"general", "resources", "ores", "science", "recipes", "research", "checks", "testplay"} do
    local ok, err = pcall(R, "designer_tab", P, section)
    if not ok then long_errors[#long_errors + 1] = section .. ": " .. tostring(err) end
  end
  for _, action in ipairs{"get-code", "share-picture"} do
    local ok, err = pcall(R, "designer_do", P, action)
    if not ok then long_errors[#long_errors + 1] = action .. ": " .. tostring(err) end
  end
  check("fuzz: very long names and descriptions don't break the designer", #long_errors == 0, table.concat(long_errors, " | "))
  local long_code = R("designer_code", P)
  local long_pack = codes.decode_body(long_code:sub(5))
  local long_problems = {}
  local long_p = long_pack and spec.normalize(long_pack.planets[1], long_problems)
  check("fuzz: a code cuts long texts to their limits", long_p and #long_p.name <= 40 and #long_p.description <= 500)
  -- and a few test plays and start area edits on the odd ones
  return 5, function()
    local plays = 0
    for i = 2, math.min(#designs, 7) do
      local dd = find(root(player), function(t) return t.pw == "select-design" end)
      dd.selected_index = i
      R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
      R("designer_preview_now", P)
      local ok, err = pcall(function()
        R("designer_settle", P)
        R("designer_do", P, "test-start")
        R("designer_do", P, "test-stop")
      end)
      if ok then plays = plays + 1 else info("test play " .. designs[i].name .. ": " .. tostring(err)) end
    end
    check("fuzz: test play starts and stops on odd planets", plays == math.min(#designs, 7) - 1, plays)
  end
end

-- saveload: a designer game saved in the middle of test play, loaded and carried on ----------------------------

--- (the save is tests/fixtures/designer-0.9.0-test-play.zip: made in a real game, since tests can't save -
--- the designer with the examples and a planet "Saved" with a start area, saved while test playing it)
local function test_save2()
  local player = game.players[1]
  local P = player.index
  local designs = R("designer_designs")
  local saved
  for _, d in ipairs(designs) do if d.name == "Saved" then saved = d end end
  check("load: the designs came back", #designs == 5 and saved ~= nil and saved.start and saved.start.radius == 32, #designs)
  check("load: still test playing on the planet", player.controller_type == defines.controllers.character and
    player.surface.name == "pw-preview-" .. P and player.gui.top.pw_test_bar ~= nil, player.controller_type)
  R("designer_do", P, "test-stop")
  check("load: test play ends", player.controller_type == defines.controllers.god and root(player) ~= nil)
  local ok, err = true, nil
  for _, section in ipairs{"general", "terrain", "start", "ores", "checks", "testplay"} do
    local built, e = pcall(R, "designer_tab", P, section)
    if not built then ok, err = false, section .. ": " .. tostring(e) end
  end
  check("load: the window works", ok, err)
  local pack = codes.decode_body(R("designer_code", P):sub(5))
  check("load: its code reads back", pack and pack.planets[1].name == "Saved")
  return 300, function()
    local s = game.surfaces["pw-preview-" .. P]
    check("load: a fresh preview, with the start area's water", s and s.get_tile(7, 5).name == "water", s and s.get_tile(7, 5).name)
    R("designer_do", P, "start-edit")
    return 10, function()
      check("load: the start area opens in the editor", player.controller_type == defines.controllers.editor)
      R("designer_do", P, "start-cancel")
      check("load: and closes", player.controller_type == defines.controllers.god)
      R("designer_do", P, "test-start")
      return 10, function()
        check("load: test play starts again", player.controller_type == defines.controllers.character)
        R("designer_do", P, "test-stop")
      end
    end
  end
end

-- existing: a save with Brimstone in use, loaded with its code removed / changed / a starting planet set later -----

local function existing_common(phase)
  local player = game.players[1]
  check(phase .. ": the save loads", player ~= nil)
  check(phase .. ": Nauvis is fine", game.surfaces.nauvis ~= nil and player.surface.name == "nauvis", player.surface.name)
  local ok, err = pcall(function()
    for _ = 1, 3 do game.forces.player.chart(game.surfaces.nauvis, {{-32, -32}, {32, 32}}) end
  end)
  check(phase .. ": the game runs", ok, err)
end

local function test_existing_removed()
  existing_common("removed")
  check("removed: no planets loaded", #report().planets == 0)
  check("removed: Brimstone is gone from the star map", game.planets["pw-brim0001"] == nil)
  info("Brimstone's surface after removal: " .. tostring(game.surfaces["pw-brim0001"] and "kept" or "removed"))
  return 120, function() check("removed: the game keeps running", game.tick > 0) end
end

local function test_existing_changed()
  existing_common("changed")
  check("changed: Brimstone still loaded", game.planets["pw-brim0001"] ~= nil)
  local s = game.surfaces["pw-brim0001"]
  check("changed: its surface and buildings are still there", s ~= nil and s.count_entities_filtered{name = "steel-chest"} == 1)
  check("changed: its old ore and pack are gone", prototypes.item["pw-brim0001-ore-sulfite"] == nil and
    prototypes.item["pw-brim0001-pack"] == nil)
  local new = s.create_entity{name = "stone-furnace", position = {20, 20}, force = "player"}
  check("changed: new building there works", new ~= nil)
  return 120, function() check("changed: the game keeps running", game.tick > 0) end
end

local function test_existing_start()
  existing_common("start")
  local state, noted = remote.call("planet-workshop", "start_planet_state")
  check("start: a starting planet set later doesn't move anyone", game.players[1].surface.name == "nauvis")
  check("start: the player is told it's only for new games", noted == "pw-brim0001", serpent.line({state, noted}))
end

-- homestead: a new game on a starting planet with the biggest hand-made start area ---------------------------------

local function test_homestead()
  local H = "pw-homestead1"
  local player = game.players[1]
  local s = game.surfaces[H]
  check("homestead: the player starts there", player.surface.name == H, player.surface.name)
  check("homestead: the planet is the start area's world", s.map_gen_settings.seed == 424242, s.map_gen_settings.seed)
  check("homestead: the lake on the landing spot", s.get_tile(0, 0).name == "deepwater" and s.get_tile(8, 0).name == "water")
  check("homestead: the ring road", s.get_tile(41, 0).name == "concrete")
  check("homestead: the hand-placed ore fields", s.count_entities_filtered{name = "iron-ore", area = {{17, -8}, {33, 8}}} >= 225 and
    s.count_entities_filtered{name = "stone", area = {{-8, -33}, {8, -17}}} >= 225)
  check("homestead: the hand-placed oil well", s.count_entities_filtered{name = "crude-oil", position = {-50.5, 50.5}, radius = 0.1} == 1)
  local here = s.get_tile(player.position.x, player.position.y)
  check("homestead: the player isn't standing in the lake", not here.prototype.fluid, here.name)
  local ship = s.find_entities_filtered{name = "crash-site-spaceship"}[1]
  check("homestead: the crash site is there", ship ~= nil)
  if ship then
    local under = s.get_tile(ship.position.x, ship.position.y)
    check("homestead: the crash site isn't in the lake", not under.prototype.fluid, under.name .. " " .. serpent.line(ship.position))
  end
  if player.character then player.character.die() end
  return 1200, function()
    local at = player.surface.get_tile(player.position.x, player.position.y)
    check("homestead: respawn there, on dry land", player.surface.name == H and player.character ~= nil and not at.prototype.fluid,
      player.surface.name .. " " .. at.name)
  end
end

-- monkey: thousands of random clicks, picks, slides, ticks and typing in the designer window -----------------------

local MONKEY_SKIP = {["test-start"] = true, ["start-edit"] = true, walk = true, minimize = true, restore = true,
  ["test-stop"] = true, ["start-save"] = true, ["start-cancel"] = true, brush = true}

local function all_inputs(el, out)
  if el.tags and el.tags.pw and not MONKEY_SKIP[el.tags.pw] and el.enabled ~= false then out[#out + 1] = el end
  for _, child in ipairs(el.children) do all_inputs(child, out) end
  return out
end

local MONKEY_TEXT = {"", "0", "-5", "3.5", "1e9", "abc", "  ", "Name with ünïcödé", string.rep("x", 300), "12", "."}
local MONKEY_ELEMS = {
  item = {"iron-plate", "automation-science-pack", "space-science-pack", "wood", "ice"},
  entity = {"iron-ore", "coal", "crude-oil", "tungsten-ore", "scrap", "fluorine-vent"},
  tile = {"grass-1", "sand-2", "volcanic-ash-dark", "snow-flat", "midland-turquoise-bark"},
  technology = {"automation", "oil-processing", "rocket-silo"},
  recipe = {"iron-gear-wheel", "plastic-bar", "electronic-circuit"},
}

local function test_monkey()
  local player = game.players[1]
  local P = player.index
  player.admin = true
  R("start_designer")
  R("designer_do", P, "examples")
  local rng = game.create_random_generator(12345 + 41976 * (tonumber(script.test_arg:match("%d+") or "") or 0))
  local errors, actions, rounds = {}, 0, 0
  -- "monkey" does it all; "monkey1" to "monkey4" (other seeds) do a quarter each, so they can run side by side
  local last = script.test_arg == "monkey" and 120 or 30
  local kinds = {}
  local function act()
    local window = root(player)
    if not window then
      R("designer_do", P, "restore")
      window = root(player)
      if not window then return end
    end
    -- sometimes jump to a section or another planet first
    if rng(1, 8) == 1 then
      local sections = {"general", "terrain", "nature", "resources", "enemies", "start", "physics", "space", "look", "ores",
        "science", "recipes", "research", "checks", "testplay"}
      R("designer_tab", P, sections[rng(1, #sections)])
      window = root(player)
    end
    local inputs = all_inputs(window, {})
    for _, name in ipairs{"pw_designer_code", "pw_designer_import"} do
      if player.gui.screen[name] then all_inputs(player.gui.screen[name], inputs) end
    end
    if #inputs == 0 then return end
    -- each kind of control as often as the others (there are far more checkboxes and buttons than sliders)
    local by_type, types = {}, {}
    for _, input in ipairs(inputs) do
      if not by_type[input.type] then by_type[input.type] = {}; types[#types + 1] = input.type end
      table.insert(by_type[input.type], input)
    end
    local pool = by_type[types[rng(1, #types)]]
    local el = pool[rng(1, #pool)]
    local event = {element = el, player_index = P}
    local handler
    if el.type == "button" or el.type == "sprite-button" then
      handler = "on_gui_click"
    elseif el.type == "drop-down" then
      if #el.items == 0 then return end
      el.selected_index = rng(1, #el.items)
      handler = "on_gui_selection_state_changed"
    elseif el.type == "slider" then
      el.slider_value = el.get_slider_minimum() + rng() * (el.get_slider_maximum() - el.get_slider_minimum())
      handler = "on_gui_value_changed"
    elseif el.type == "checkbox" then
      el.state = not el.state
      handler = "on_gui_checked_state_changed"
    elseif el.type == "textfield" or el.type == "text-box" then
      local text = MONKEY_TEXT[rng(1, #MONKEY_TEXT)]
      if el.type == "textfield" and el.numeric then text = tostring(rng(0, 500)) end
      el.text = text
      handler = "on_gui_text_changed"
    elseif el.type == "choose-elem-button" then
      local pool = MONKEY_ELEMS[el.elem_type]
      if el.elem_type == "signal" then
        el.elem_value = {type = "item", name = MONKEY_ELEMS.item[rng(1, #MONKEY_ELEMS.item)]}
      elseif pool then
        el.elem_value = rng(1, 6) == 1 and nil or pool[rng(1, #pool)]
      else
        return
      end
      handler = "on_gui_elem_changed"
    else
      return
    end
    kinds[handler] = (kinds[handler] or 0) + 1
    local what = el.type .. " " .. tostring(el.tags.pw) .. " " .. tostring(el.tags.path or el.tags.key or "")
    local ok, err = pcall(R, "designer_event", handler, event)
    actions = actions + 1
    if not ok and #errors < 20 then errors[#errors + 1] = what .. ": " .. tostring(err) end
  end
  local function round()
    rounds = rounds + 1
    for _ = 1, 60 do act() end
    if rounds < last then return 3, round end
    for k = 1, #errors do info("error: " .. errors[k]) end
    info(actions .. " actions: " .. serpent.line(kinds))
    check("monkey: thousands of random inputs, no errors", #errors == 0 and actions > last * 33, #errors .. " errors in " .. actions)
    local ok, err = pcall(R, "designer_do", P, "get-code")
    check("monkey: the planets still make codes", ok, err)
    local ok2, err2 = pcall(R, "designer_checks", P)
    check("monkey: the checks still run", ok2, err2)
    -- every planet the monkey made still reads back from its code (and all go in a file for "monkeyload")
    local all_codes = {}
    local bad = 0
    for i = 1, #R("designer_designs") do
      local dd = find(root(player), function(t) return t.pw == "select-design" end)
      if dd then
        dd.selected_index = i
        R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
        local one = R("designer_code", P)
        all_codes[#all_codes + 1] = one
        local pack = codes.decode_body(one:sub(5))
        local problems = {}
        if not (pack and spec.normalize(pack.planets[1], problems)) then bad = bad + 1 end
      end
    end
    check("monkey: every planet still makes a good code", bad == 0, bad)
    helpers.write_file("planet-workshop/Monkey-all.txt", table.concat(all_codes, " ") .. "\n", false)
  end
  return 1, round
end

-- keys: the planet's own ores, recipes and technologies never take a deleted one's place
local function test_keys()
  local P = game.players[1].index
  R("start_designer")
  local function design() return R("designer_designs")[1] end
  R("designer_do", P, "add-ore", {kind = "solid"})
  R("designer_do", P, "add-ore", {kind = "solid"})
  check("two ores, two keys", design().ores[1].key == "ore1" and design().ores[2].key == "ore2")
  R("designer_do", P, "add-recipe")
  R("designer_set", P, "recipes.1.ingredients.1.name", "@ore:ore2")
  R("designer_do", P, "remove", {path = "ores", index = 2})
  R("designer_do", P, "add-ore", {kind = "solid"})
  check("a new ore doesn't become the deleted ore a recipe still names", design().ores[2].key == "ore3", design().ores[2].key)
  check("so the checks say the recipe's ore is gone", has_check(R("designer_checks", P), "missing-ref", "warning"))
  -- the same after the planet came back from its code (which holds no memory of deleted things)
  R("designer_set", P, "recipes.1.ingredients.1.name", "@ore:ore7")
  R("designer_import", P, R("designer_code", P))
  local d = design()
  check("importing it back changes nothing", #R("designer_designs") == 1 and d.ores[2].key == "ore3", #R("designer_designs"))
  R("designer_do", P, "add-ore", {kind = "solid"})
  check("nor one only a recipe still names", design().ores[3].key == "ore8", design().ores[3].key)
  R("designer_do", P, "add-ore", {kind = "fluid"})
  check("fluids count on their own", design().ores[4].key == "fluid1", design().ores[4].key)
  R("designer_do", P, "add-technology")
  R("designer_do", P, "add-technology")
  R("designer_set", P, "technologies.1.prerequisites.1", "@tech:tech2")
  R("designer_do", P, "remove", {path = "technologies", index = 2})
  R("designer_do", P, "add-technology")
  check("technologies too", design().technologies[2].key == "tech3", design().technologies[2].key)
  R("designer_do", P, "remove", {path = "recipes", index = 1})
  R("designer_do", P, "add-recipe")
  check("and recipes", design().recipes[1].key == "recipe2", design().recipes[1].key)
end

-- surprise: random planets that pass the checks -------------------------------------------------------------------

local function test_surprise()
  local player = game.players[1]
  local P = player.index
  R("start_designer")
  local before = #R("designer_designs")
  local button = find(root(player), function(t) return t.pw == "surprise" end)
  check("a Surprise me button", button ~= nil)
  R("designer_event", "on_gui_click", {element = button, player_index = P})
  local list = R("designer_designs")
  check("it adds a planet beside the others and shows it", #list == before + 1 and R("designer_player", P).current == #list)
  check("the blank planet is still blank", list[1].name == "New planet" and #list[1].resources == 0)
  local all, bad, ids, names, liquids, kinds = {}, 0, {}, {}, {}, {}
  local distinct = 0
  for i = 1, 60 do
    if i > 1 then R("designer_do", P, "surprise") end
    list = R("designer_designs")
    local d = list[#list]
    for _, c in ipairs(R("designer_checks", P)) do
      if c.level ~= "note" then bad = bad + 1; info(d.name .. ": " .. serpent.line(c)) end
    end
    if not ids[d.id] then distinct = distinct + 1 end
    ids[d.id], names[d.name], liquids[d.terrain.liquid] = true, true, true
    kinds[d.enemies.factions[1] and d.enemies.factions[1].id or "none"] = true
    all[i] = R("designer_code", P)
    local problems = {}
    if not spec.normalize(codes.decode_body(all[i]:sub(5)).planets[1], problems) or #problems > 0 then
      bad = bad + 1
      info(d.name .. ": " .. serpent.line(problems))
    end
  end
  local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
  check("60 random planets: no problems, no warnings", #list == before + 60 and bad == 0, bad)
  check("every one has its own id", distinct == 60, distinct)
  check("they differ: names, liquids and enemies", size(names) >= 50 and size(liquids) >= 5 and size(kinds) == 4,
    size(names) .. " names, " .. size(liquids) .. " liquids, " .. serpent.line(kinds))
  helpers.write_file("planet-workshop/Surprise-all.txt", table.concat(all, " ") .. "\n", false)
  R("designer_settle", P)
  local s = game.surfaces["pw-preview-" .. P]
  check("the preview shows it, with resources", s.count_entities_filtered{type = "resource"} > 0)
end

local function test_surpriseload()
  local r = report()
  for i = 1, math.min(5, #r.problems) do info(serpent.line(r.problems[i])) end
  check("all 60 random planets load without a problem", #r.planets == 60 and #r.problems == 0, #r.planets .. ", " .. #r.problems)
  local failed, empty = 0, 0
  for _, entry in ipairs(r.planets) do
    local ok, err = pcall(function()
      local s = game.planets[entry.planet].create_surface()
      s.request_to_generate_chunks({0, 0}, 2)
      s.force_generate_chunk_requests()
      if s.count_entities_filtered{name = entry.planet .. "-ore-ore1"} == 0 then empty = empty + 1 end
    end)
    if not ok then failed = failed + 1; info(entry.name .. ": " .. tostring(err)) end
  end
  check("every one generates", failed == 0, failed)
  check("every one has its own ore near the landing spot", empty == 0, empty)
end

local function test_monkeyload()
  local r = report()
  info(#r.planets .. " monkey planets loaded, " .. #r.problems .. " problems")
  check("monkeyload: the monkey's planets load (no crash while loading)", #r.planets >= 3, #r.planets)
  local failed = 0
  for _, entry in ipairs(r.planets) do
    local ok, err = pcall(function()
      local s = game.planets[entry.planet].create_surface()
      s.request_to_generate_chunks({0, 0}, 2)
      s.force_generate_chunk_requests()
    end)
    if not ok then failed = failed + 1; info(entry.name .. ": " .. tostring(err)) end
  end
  check("monkeyload: every one generates", failed == 0, failed)
end

-- roundtrip: the planet designed in the designer suite, loaded from its code ------------------------------------

local function test_roundtrip()
  local planet
  for _, entry in ipairs(report().planets) do
    if entry.name == "Roundtrip" then planet = entry end
  end
  check("the designed planet loads from its code", planet ~= nil)
  if not planet then return end
  local P = planet.planet
  check("its own ore", prototypes.item[P .. "-ore-ore1"] ~= nil and prototypes.item[P .. "-ore-ore1"].localised_name[2] == "Glowstone")
  check("its own fluid", prototypes.fluid[P .. "-fluid-fluid1"] ~= nil)
  check("no problems loading it", #report().problems == 0, serpent.line(report().problems))
  local pack = prototypes.recipe[P .. "-pack"]
  check("its pack is made from its ore", pack and pack.ingredients[1].name == P .. "-ore-ore1")
  check("its pack spoils", prototypes.item[P .. "-pack"].get_spoil_ticks() == 30 * 3600)
  local recipe = prototypes.recipe[P .. "-recipe-recipe1"]
  local cats = recipe and recipe.categories or {}
  local chemistry = cats.chemistry ~= nil
  for _, c in pairs(cats) do if c == "chemistry" then chemistry = true end end
  check("its recipe uses its fluid in a chemical plant", recipe and recipe.ingredients[1].name == P .. "-fluid-fluid1" and
    chemistry, serpent.line(cats))
  local tech = prototypes.technology[P .. "-tech-tech1"]
  local unlocks, mining = false, false
  for _, e in ipairs(tech and tech.effects or {}) do
    if e.type == "unlock-recipe" and e.recipe == P .. "-recipe-recipe1" then unlocks = true end
    if e.type == "mining-drill-productivity-bonus" and math.abs(e.modifier - 0.15) < 0.001 then mining = true end
  end
  check("its research unlocks the recipe and gives mining productivity", unlocks and mining)
  local hot, water
  for _, e in ipairs(recipe and recipe.products or {}) do if e.name == "steam" then hot = e end end
  for _, e in ipairs(recipe and recipe.ingredients or {}) do if e.name == "water" then water = e end end
  check("its recipe makes 500 degree steam (temperature through the code)", hot and hot.temperature == 500,
    recipe and serpent.line(recipe.products))
  check("...from water at 20-90 degrees", water and water.minimum_temperature == 20 and water.maximum_temperature == 90,
    water and serpent.line(water))
  local s = game.planets[P].create_surface()
  generate(s, 7)
  check("its ore generates near the landing spot", nearest(s, P .. "-ore-ore1", 224) <= 200)

  -- the hand-made start area made in the startarea suite
  local start
  for _, entry in ipairs(report().planets) do
    if entry.name == "Startland" then start = entry end
  end
  check("the planet with a hand-made start loads", start ~= nil and start.start ~= nil)
  if not (start and start.start) then return end
  local ss = game.planets[start.planet].create_surface()
  check("it generates from the start area's seed", ss.map_gen_settings.seed == start.start.seed, ss.map_gen_settings.seed)
  check("its water is there", ss.get_tile(12, 12).name == "water" and ss.get_tile(10, 14).name == "water")
  check("its copper is there", ss.count_entities_filtered{name = "copper-ore", area = {{-10, -10}, {-7, -7}}} == 9)
  local own = ss.count_entities_filtered{name = start.planet .. "-ore-ore1", area = {{-20, 5}, {-16, 9}}}
  check("its own ore is there (the real one)", own == 16, own)
  local missing = 0
  for _, a in ipairs(start.start.add) do
    local name = a.name:sub(1, 5) == "@ore:" and (start.planet .. "-ore-" .. a.name:sub(6)) or a.name
    if ss.count_entities_filtered{name = name, position = {a.x, a.y}, radius = 0.01} == 0 then missing = missing + 1 end
  end
  check("everything placed is there", missing == 0, missing .. "/" .. #start.start.add)
  local left = 0
  for _, r in ipairs(start.start.remove) do
    if ss.count_entities_filtered{name = r.name, position = {r.x, r.y}, radius = 0.01} > 0 then left = left + 1 end
  end
  check("everything taken away is gone", left == 0, left .. "/" .. #start.start.remove)

  -- the planet's surface is deleted (a mod or the editor does it) and made again: the start area must come back,
  -- although the game gives the new surface the old one's number
  local old_index = ss.index
  game.delete_surface(ss)
  return 5, function()
    local again = game.planets[start.planet].create_surface()
    info("surface number " .. old_index .. ", made again as " .. again.index)
    check("a planet made again keeps the start area's seed", again.map_gen_settings.seed == start.start.seed, again.map_gen_settings.seed)
    check("... and has its water and ore", again.get_tile(12, 12).name == "water" and
      again.count_entities_filtered{name = start.planet .. "-ore-ore1", area = {{-20, 5}, {-16, 9}}} == 16,
      again.get_tile(12, 12).name)
  end
end

-- added -----------------------------------------------------------------------------------------------------

local function test_added()
  check("Brimstone appears in a save made without it", game.planets[B] ~= nil)
  check("its discovery technology is in the tech tree", game.forces.player.technologies[B .. "-discovery"] ~= nil)
  local s = game.planets[B].create_surface()
  generate(s, 12)
  check("its surface generates with its ore", s.count_entities_filtered{name = B .. "-ore-sulfite"} > 0)
  check("the existing Nauvis is untouched (no sulfite ore)", game.surfaces.nauvis.count_entities_filtered{name = B .. "-ore-sulfite"} == 0)
end

-- codec -----------------------------------------------------------------------------------------------------

local function test_codec()
  local planet = {id = "abcd1234", name = "Ünïcode ☃ \"quoted\" \\ test", list = {1, 2.5, -3e5, true, false},
    nested = {deeper = {deepest = "x"}}, empty_text = ""}
  local text = helpers.table_to_json({planets = {planet}})
  local code = helpers.encode_string(text)
  local back, err = codes.decode_body(code)
  check("a code made with helpers.encode_string decodes", back ~= nil, err)
  check("...and comes back exactly the same", back and same(back.planets[1], planet), back and serpent.line(back.planets[1]))
  local found = codes.read_all("junk text " .. codes.PREFIX .. code .. "   " .. codes.PREFIX .. code .. "\nmore junk")
  check("read_all finds several codes among other text", #found == 2, #found)
  -- codes broken over lines (emails wrap at 76 characters; Windows line ends; indented quotes)
  local full = codes.PREFIX .. code
  local function wrap(text, width, sep)
    local parts = {}
    for i = 1, #text, width do parts[#parts + 1] = text:sub(i, i + width - 1) end
    return table.concat(parts, sep)
  end
  found = codes.read_all(wrap(full, 76, "\n"))
  check("a code wrapped every 76 characters is read", #found == 1 and same(found[1].planet, planet), #found)
  found = codes.read_all("Here it is:\r\n  " .. wrap(full, 50, "\r\n  ") .. "\r\nhave fun!")
  check("... and one wrapped with Windows line ends and an indent, inside a message", #found == 1 and same(found[1].planet, planet), #found)
  found = codes.read_all(full .. " and " .. full .. " are mine")
  check("two codes with words between them are both read", #found == 2, #found)
  local damaged = wrap(full, 76, "\n"):sub(1, -20)
  local _, probs = codes.read_all(damaged)
  check("a wrapped code that is cut short is reported, not loaded", #probs == 1, #probs)

  -- A big code, like a planet with a hand-built start area
  local tiles = {}
  for i = 1, 60000 do tiles[i] = {i % 300, math.floor(i / 300), "red-desert-" .. (i % 4)} end
  local rng = game.create_random_generator(42)
  local entities = {}
  for i = 1, 3000 do entities[i] = {name = "stone-wall", x = rng(-200, 200), y = rng(-200, 200)} end
  local big_text = helpers.table_to_json({planets = {{id = "big00001", tiles = tiles, entities = entities}}})
  local big = helpers.encode_string(big_text)
  info("big planet: " .. #big_text .. " characters of data -> a code of " .. (#big + #codes.PREFIX) .. " characters")
  local profiler = helpers.create_profiler()
  local bback, berr = codes.decode_body(big)
  profiler.stop()
  localised_print({"", "STA INFO decoding the big code took ", profiler})
  check("the big code decodes", bback and #bback.planets[1].tiles == 60000 and #bback.planets[1].entities == 3000, berr)
  local t1 = helpers.create_profiler()
  local raw = base64.decode(big)
  t1.stop()
  local t2 = helpers.create_profiler()
  local inflated = inflate.zlib(raw)
  t2.stop()
  local t3 = helpers.create_profiler()
  json.decode(inflated)
  t3.stop()
  localised_print({"", "STA INFO   base64 ", t1, " / inflate ", t2, " / json ", t3})
  check("the big code matches the game's own decoder", helpers.decode_string(big) == big_text)

  -- Damaged codes must fail politely, never crash or hang
  local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local polite, decoded, total = 0, 0, 0
  for i = 1, 400 do
    local pos = rng(1, #code)
    local c = rng(1, 64)
    local damaged = code:sub(1, pos - 1) .. alphabet:sub(c, c) .. code:sub(pos + 1)
    local ok, res, msg = pcall(codes.decode_body, damaged)
    total = total + 1
    if ok and res then decoded = decoded + 1 elseif ok and type(msg) == "string" then polite = polite + 1 end
  end
  for cut = 1, #code - 1, 7 do
    local ok, res, msg = pcall(codes.decode_body, code:sub(1, cut))
    total = total + 1
    if ok and res then decoded = decoded + 1 elseif ok and type(msg) == "string" then polite = polite + 1 end
  end
  info(decoded .. " of " .. total .. " damaged codes still decoded (a changed character can be harmless)")
  check("every damaged or cut code fails politely", polite + decoded == total, (polite + decoded) .. "/" .. total)
  for _, junk in ipairs{"", "A", "AAAA", string.rep("/", 1000), "!!!!", helpers.encode_string("not json at all")} do
    local ok, res, msg = pcall(codes.decode_body, junk)
    check("junk is refused politely: " .. junk:sub(1, 12), ok and res == nil and type(msg) == "string", msg)
  end

  -- long names are cut between letters, never through one (Ж is two bytes, 火 three, 🌋 four)
  for _, letter in ipairs{"Ж", "火", "🌋"} do
    for lead = 0, 3 do
      local p = spec.normalize({id = "long0001", name = string.rep("x", lead) .. string.rep(letter, 40)}, {})
      local rest = p.name:sub(lead + 1)
      check("a long name in " .. letter .. " is cut cleanly (" .. lead .. ")", #p.name <= 40 and #rest > 30 and
        rest == string.rep(letter, #rest / #letter), #p.name .. " bytes")
    end
  end

  -- The JSON reader
  local ok1, v1 = pcall(json.decode, '{"a":[1,2,{"b":null}],"c":"\\u00e9\\n\\ud83d\\ude00","d":-1.5e2}')
  check("JSON reader handles escapes and numbers", ok1 and v1.c == "é\n😀" and v1.d == -150 and v1.a[3].b == nil,
    ok1 and serpent.line(v1) or v1)
  local ok2 = pcall(json.decode, string.rep("[", 200) .. string.rep("]", 200))
  check("JSON reader refuses very deep nesting", not ok2)
  local ok3 = pcall(json.decode, '{"a":1}x')
  check("JSON reader refuses extra text", not ok3)
end

-- Runner ----------------------------------------------------------------------------------------------------

-- factions ---------------------------------------------------------------------------------------------------
-- With the fake enemy mod (tests/pw-faction): enemies from any mod, found by their autoplace control, on Planet
-- Workshop planets; things another mod took the autoplace from left out; the designer's Enemies list.

local function faction_planet_problems(name)
  local list = {}
  for _, p in ipairs(report().problems) do
    if p[2] == name then list[#list + 1] = p end
  end
  return list
end

local function by_force(s, area)
  local n = {}
  for _, e in pairs(s.find_entities_filtered{area = area}) do
    local f = e.force.name
    if f ~= "neutral" and f ~= "player" then n[e.name .. "@" .. f] = (n[e.name .. "@" .. f] or 0) + 1 end
  end
  return n
end

local function test_factions()
  local function pos(list, value) for i, v in ipairs(list or {}) do if v == value then return i end end return nil end
  local found = prototypes.mod_data["planet-workshop-factions"]
  check("the factions found are stored for the designer", found ~= nil)
  local F = found and found.data.factions or {}
  local order = found and found.data.order or {}
  local function has(list, name) for _, n in ipairs(list or {}) do if n == name then return true end end return false end
  check("vanilla first: biters, then pentapods", order[1] == "enemy-base" and order[2] == "gleba_enemy_base", serpent.line(order))
  local biters, fake, lonely = F["enemy-base"], F["pw-fake-enemy-base"], F["force:pw-fake-lonely"]
  check("biters: the vanilla nests", biters and has(biters.nests, "biter-spawner") and has(biters.nests, "spitter-spawner"))
  check("biters: plus another mod's nest on their control (like Armoured Biters)", biters and has(biters.nests, "pw-fake-armoured-nest"))
  check("biters: not the worm another mod took the autoplace from", biters and not has(biters.worms, "behemoth-worm-turret") and
    has(biters.worms, "small-worm-turret"), biters and serpent.line(biters.worms))
  check("biters are drawn by pollution", biters and biters.pollutant == "pollution")
  check("pentapods are drawn by spores", F["gleba_enemy_base"] and F["gleba_enemy_base"].pollutant == "spores")
  check("a modded faction: its own control and force", fake and fake.control == "pw-fake-enemy-base" and fake.force == "pw-fake")
  check("its nest, worm and a building of another type (a lightning attractor)", fake and has(fake.nests, "pw-fake-nest") and
    has(fake.worms, "pw-fake-worm") and has(fake.others, "pw-fake-core"), fake and serpent.line(fake))
  check("not a nest placed only by script (probability 0)", fake and not has(fake.nests, "pw-fake-scripted-nest"))
  check("it is drawn by what its nests absorb (spores)", fake and fake.pollutant == "spores")
  check("a nest without a control: a faction named after its force", lonely and lonely.control == nil and
    has(lonely.nests, "pw-fake-lonely-nest"))
  check("no faction for neutral things (trees, rocks, ruins)", F["force:neutral"] == nil and F["force:player"] == nil)
  local forces = {}
  for name in pairs(game.forces) do forces[#forces + 1] = name end
  table.sort(forces)
  info("forces at the start: " .. table.concat(forces, ", "))

  -- Horde: the fake faction at 200% and biters
  local H = prototypes.space_location["pw-hord0010"]
  check("Horde loaded", H ~= nil)
  local mgs = H and H.map_gen_settings
  local controls = mgs and mgs.autoplace_controls or {}
  local ents = mgs and mgs.autoplace_settings.entity.settings or {}
  check("Horde: the faction's control at its amount (richness 1, which AI mods need)", controls["pw-fake-enemy-base"] and
    math.abs(controls["pw-fake-enemy-base"].size - 2) < 0.01 and math.abs(controls["pw-fake-enemy-base"].frequency - 2) < 0.01 and
    controls["pw-fake-enemy-base"].richness == 1, serpent.line(controls["pw-fake-enemy-base"]))
  check("Horde: the biters' control", controls["enemy-base"] and math.abs(controls["enemy-base"].size - 3) < 0.01)
  check("Horde: the faction's nest, worm and core listed", ents["pw-fake-nest"] and ents["pw-fake-worm"] and ents["pw-fake-core"])
  check("Horde: the extra biter nest listed", ents["pw-fake-armoured-nest"] ~= nil)
  check("Horde: nothing without an autoplace listed", ents["behemoth-worm-turret"] == nil and ents["tree-01"] == nil and
    ents["pw-fake-scripted-nest"] == nil)
  check("Horde: pollution type of the first faction on a tie (spores)", H and H.pollutant_type and H.pollutant_type.name == "spores",
    H and H.pollutant_type and H.pollutant_type.name)
  local removed = prototypes.mod_data["pw-faction-removed"].data
  check("Horde: its forest is there without the tree that lost its autoplace", ents["tree-02"] ~= nil)
  local problems = faction_planet_problems("Horde")
  local removed_lines = 0
  for _, p in ipairs(problems) do if p[1] == "planet-workshop-problem.placement-removed" then removed_lines = removed_lines + 1 end end
  check("Horde: the tree and the decoration that lost their autoplace are reported", removed_lines == 2 and
    find_problem("placement-removed", "Horde", "tree-01") and find_problem("placement-removed", "Horde", removed.decorative),
    serpent.line(problems))
  check("Horde: no decoration without an autoplace", mgs and mgs.autoplace_settings.decorative.settings[removed.decorative] == nil)

  -- Lonely: a no-control faction, a faction that isn't in this game, demolishers, a repeat
  local Lp = prototypes.space_location["pw-lone0011"]
  check("Lonely loaded (a missing faction never stops a planet)", Lp ~= nil)
  check("Lonely: the missing faction is reported", find_problem("faction-missing", "Lonely", "no_such_control"))
  local lents = Lp and Lp.map_gen_settings.autoplace_settings.entity.settings or {}
  check("Lonely: the no-control nest listed", lents["pw-fake-lonely-nest"] ~= nil)
  check("Lonely: factions win over the old kind (no biters)", lents["biter-spawner"] == nil)
  check("Lonely: demolisher territories", Lp and Lp.map_gen_settings.territory_settings ~= nil and
    #Lp.map_gen_settings.territory_settings.units == 3)
  check("Lonely: drawn by pollution (its nests are biter copies)",
    Lp and Lp.pollutant_type and Lp.pollutant_type.name == "pollution")

  -- Verdant (an old code with kind "biters"): loads, gets the biters faction
  local V = prototypes.space_location["pw-verd0005"]
  local vents = V and V.map_gen_settings.autoplace_settings.entity.settings or {}
  check("Verdant: an old biters code loads with the biters faction", vents["biter-spawner"] and vents["pw-fake-armoured-nest"] and
    not vents["behemoth-worm-turret"])
  check("Verdant: no problem about the behemoth worm (it was never listed)", not find_problem("placement-removed", "Verdant",
    "behemoth-worm-turret"))
  local B = prototypes.space_location["pw-bloo0006"]
  local bctl = B and B.map_gen_settings.autoplace_controls or {}
  check("Bloom: pentapods, with their nest noise and the biters' control", bctl["gleba_enemy_base"] and bctl["enemy-base"] and
    B.map_gen_settings.property_expression_names["entity:gleba-spawner:probability"] == "pw_k_gleba_spawner")
  local C = prototypes.space_location["pw-cind0004"]
  check("Cinder: demolishers", C and C.map_gen_settings.territory_settings ~= nil)

  -- the worlds generate, with each faction on its own force
  local hs = planet_surface("hord0010", 12)
  local area = {{-384, -384}, {384, 384}}
  local n = by_force(hs, area)
  info("Horde: " .. serpent.line(n))
  check("Horde generates the faction's nests on its force", (n["pw-fake-nest@pw-fake"] or 0) > 0)
  check("... its worms", (n["pw-fake-worm@pw-fake"] or 0) > 0)
  check("... its cores", (n["pw-fake-core@pw-fake"] or 0) > 0)
  check("... vanilla biters on the enemy force", (n["biter-spawner@enemy"] or 0) + (n["spitter-spawner@enemy"] or 0) +
    (n["small-worm-turret@enemy"] or 0) + (n["medium-worm-turret@enemy"] or 0) > 0)
  check("... never the scripted nest or the removed worm", (n["pw-fake-scripted-nest@pw-fake"] or 0) == 0 and
    (n["behemoth-worm-turret@enemy"] or 0) == 0)
  check("... no tree-01 (it can't be placed any more)", hs.count_entities_filtered{name = "tree-01", area = area} == 0 and
    hs.count_entities_filtered{type = "tree", area = area} > 0)
  check("the faction's force exists once its nests are made", game.forces["pw-fake"] ~= nil)
  local vs = planet_surface("verd0005", 12)
  n = by_force(vs, area)
  info("Verdant: " .. serpent.line(n))
  check("Verdant (biters) generates the other mod's biter nest too", (n["pw-fake-armoured-nest@enemy"] or 0) > 0 and
    (n["biter-spawner@enemy"] or 0) > 0)
  local ls = planet_surface("lone0011", 12)
  n = by_force(ls, area)
  info("Lonely: " .. serpent.line(n))
  check("Lonely generates the no-control nests on their force", (n["pw-fake-lonely-nest@pw-fake-lonely"] or 0) > 0)

  -- The designer: the Enemies list
  local player = game.players[1]
  local P = player.index
  R("start_designer")
  R("designer_tab", P, "enemies")
  local function adder() return find(root(player), function(t) return t.pw == "add-faction" end) end
  local add = adder()
  check("an Add enemies list", add ~= nil and add.selected_index == 1)
  local ids = add and add.tags.values or {}
  check("it offers vanilla first", ids[1] == "enemy-base" and ids[2] == "gleba_enemy_base" and ids[3] == "demolishers", serpent.line(ids))
  check("it offers the modded factions", pos(ids, "pw-fake-enemy-base") ~= nil and pos(ids, "force:pw-fake-lonely") ~= nil)
  local function pick(id)
    local dd = adder()
    dd.selected_index = pos(dd.tags.values, id) + 1
    R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
  end
  pick("pw-fake-enemy-base")
  pick("enemy-base")
  local d = R("designer_designs")[1]
  check("two factions added, in order", #d.enemies.factions == 2 and d.enemies.factions[1].id == "pw-fake-enemy-base" and
    d.enemies.factions[2].id == "enemy-base" and d.enemies.factions[1].amount == 1, serpent.line(d.enemies))
  check("an added faction isn't offered again", pos(adder().tags.values, "enemy-base") == nil)
  local slider = find(root(player), function(t) return t.pw == "amount" and t.path == "enemies.factions.1.amount" end)
  slider.slider_value = 9 -- 300%
  R("designer_event", "on_gui_value_changed", {element = slider, player_index = P})
  check("each faction has its own amount", R("designer_designs")[1].enemies.factions[1].amount == 3)
  local list = R("designer_checks", P)
  check("a warning: one faction isn't drawn by this planet's pollution", has_check(list, "pollution-mismatch", "warning"))
  pick("gleba_enemy_base")
  pick("demolishers")
  check("four factions at most: no more offered", adder() == nil and #R("designer_designs")[1].enemies.factions == 4)
  list = R("designer_checks", P)
  check("pentapods still need swamp", has_check(list, "pentapods-need-slime", "warning"))
  -- remove pentapods and demolishers with their buttons
  for _ = 1, 2 do
    local remove = find(root(player), function(t) return t.pw == "remove" and t.path == "enemies.factions" and t.index == 3 end)
    R("designer_event", "on_gui_click", {element = remove, player_index = P})
  end
  check("removed with the remove buttons", #R("designer_designs")[1].enemies.factions == 2)

  -- the code: factions, the closest old kind, and the mod they come from
  local code = R("designer_code", P)
  local read = codes.decode_body(code:sub(5)).planets[1]
  check("the code holds the factions", read.enemies.factions and #read.enemies.factions == 2 and
    read.enemies.factions[1].id == "pw-fake-enemy-base" and read.enemies.factions[1].amount == 3, serpent.line(read.enemies))
  check("and the closest old kind, so older versions load it (biters, amount of the first)", read.enemies.kind == "biters" and
    read.enemies.amount == 3)
  check("the faction's mod is in the code's mods list", read.mods and read.mods["pw-faction"] ~= nil, serpent.line(read.mods))
  local count = R("designer_import", P, code)
  local back = R("designer_designs")[1]
  check("importing it gives the same factions", count == 1 and #back.enemies.factions == 2 and back.enemies.kind == nil and
    back.enemies.factions[2].id == "enemy-base", serpent.line(back.enemies))
  -- an old code: one kind
  local old = codes.encode({{id = "oldc0001", name = "Old", enemies = {kind = "pentapods", amount = 2}}})
  R("designer_import", P, old)
  local designs = R("designer_designs")
  local imported = designs[#designs]
  check("an old code's kind becomes its faction", #imported.enemies.factions == 1 and imported.enemies.factions[1].id ==
    "gleba_enemy_base" and imported.enemies.factions[1].amount == 2, serpent.line(imported.enemies))
  -- the old way of setting enemies in a design (saved designer games from 1.0.x keep `kind`)
  R("designer_set", P, "enemies.kind", "demolishers")
  check("a design's old kind becomes a faction", #R("designer_designs")[#designs].enemies.factions == 1 and
    R("designer_designs")[#designs].enemies.factions[1].id == "demolishers")
  -- more than four factions: four are kept, and one line says why (not a "broken part" line per extra faction)
  local many_problems = {}
  local many = spec.normalize({id = "many0001", name = "Many", enemies = {factions = {{id = "a"}, {id = "b"}, {id = "b"},
    {id = "c"}, {id = "d"}, {id = "e"}, {id = "f"}}}}, many_problems)
  local too_many, broken = 0, 0
  for _, pr in ipairs(many_problems) do
    if pr[1] == "planet-workshop-problem.too-many-enemies" then too_many = too_many + 1 end
    if pr[1] == "planet-workshop-problem.bad-entry" then broken = broken + 1 end
  end
  check("more than four factions: the first four kept, one too-many line", many and #many.enemies.factions == 4 and
    many.enemies.factions[4].id == "d" and too_many == 1 and broken == 0, serpent.line(many_problems))
  -- a design saved by 1.0.x (enemies as one kind), ticked in the Share window without being opened first
  R("designer_put_raw", {id = "raw00001", name = "Raw", author = player.name, enemies = {kind = "biters", amount = 2}})
  R("designer_do", P, "get-code")
  local raw_box = find(player.gui.screen.pw_designer_code, function(t) return t.pw == "share-pick" and t.id == "raw00001" end)
  raw_box.state = true
  R("designer_event", "on_gui_checked_state_changed", {element = raw_box, player_index = P})
  local raw_code = codes.decode_body(player.gui.screen.pw_designer_code.code.text:sub(5))
  local raw_read
  for _, pl in ipairs(raw_code and raw_code.planets or {}) do if pl.id == "raw00001" then raw_read = pl end end
  check("an old design ticked in Share keeps its enemies in the code", raw_read and raw_read.enemies.factions and
    #raw_read.enemies.factions == 1 and raw_read.enemies.factions[1].id == "enemy-base" and
    raw_read.enemies.factions[1].amount == 2, serpent.line(raw_read and raw_read.enemies))
  raw_box = find(player.gui.screen.pw_designer_code, function(t) return t.pw == "share-pick" and t.id == "raw00001" end)
  raw_box.state = false
  R("designer_event", "on_gui_checked_state_changed", {element = raw_box, player_index = P})
  R("designer_do", P, "close", {window = "pw_designer_code"})
  -- and a mod update turns every saved design into the new shape
  R("designer_put_raw", {id = "raw00002", name = "Raw 2", author = player.name, enemies = {kind = "pentapods", amount = 3}})
  R("designer_event", "on_configuration_changed", {})
  local all_designs = R("designer_designs")
  local raw2 = all_designs[#all_designs]
  check("a mod update converts old designs' enemies", raw2.id == "raw00002" and raw2.enemies.kind == nil and
    #raw2.enemies.factions == 1 and raw2.enemies.factions[1].id == "gleba_enemy_base" and raw2.enemies.factions[1].amount == 3,
    serpent.line(raw2.enemies))
  -- a faction that isn't in this game: the window still builds, the checks say so
  R("designer_set", P, "enemies.factions", {{id = "no_such_control", amount = 1}})
  R("designer_tab", P, "enemies")
  check("a missing faction is shown, not an error", find(root(player), function(t) return t.pw == "remove" and
    t.path == "enemies.factions" end) ~= nil)
  local missing_line = false
  for _, c in ipairs(R("designer_checks", P)) do
    if c.level == "problem" and c.message[1] == "planet-workshop-problem.faction-missing" and c.message[3] == "no_such_control" then
      missing_line = true
    end
  end
  check("a problem for a faction that isn't in this game", missing_line)

  -- Giants: a territory enemy from another mod, ERM kept away, Big Monsters' events on
  local G = prototypes.space_location["pw-gian0012"]
  local units = G and G.map_gen_settings.territory_settings and G.map_gen_settings.territory_settings.units or {}
  check("Giants: only the chosen territory enemy", #units == 1 and units[1] == "pw-fake-giant", serpent.line(units))
  check("Giants: one this game doesn't have is reported", find_problem("missing", "Giants", "no-such-giant"))
  for _, name in ipairs{"ERM_surface_exclusions", "ERM_interplanetary_attack_exclusions"} do
    local excluded = prototypes.mod_data[name].data
    check(name .. ": Giants and no other planet", excluded["pw-gian0012"] == true and table_size(excluded) == 1, serpent.line(excluded))
  end
  storage.bigmonster = {}
  local gs = planet_surface("gian0012", 14)
  check("Giants: Big Monsters is told about its surface, not the others", same(storage.bigmonster, {["pw-gian0012"] = true}),
    serpent.line(storage.bigmonster))
  local giants = gs.count_entities_filtered{name = "pw-fake-giant"}
  check("Giants: the giant lives there", #gs.get_territories() > 0 and giants > 0, #gs.get_territories() .. ", " .. giants)
  R("designer_event", "on_configuration_changed", {})

  -- the designer's switches and the territory picker
  R("designer_set", P, "enemies.factions", {{id = "demolishers", amount = 1}})
  R("designer_tab", P, "enemies")
  local function unit_tick(name) return find(root(player), function(t) return t.pw == "territory-unit" and t.unit == name end) end
  local function tick(el, on)
    el.state = on
    R("designer_event", "on_gui_checked_state_changed", {element = el, player_index = P})
  end
  local function entry() local ds = R("designer_designs") return ds[R("designer_player", P).current].enemies.factions[1] end
  check("the picker offers every territory enemy, the game's three ticked", unit_tick("small-demolisher").state and
    unit_tick("medium-demolisher").state and unit_tick("big-demolisher").state and not unit_tick("pw-fake-giant").state)
  tick(unit_tick("pw-fake-giant"), true)
  check("ticking one adds it, strongest last", same(entry().units, {"small-demolisher", "medium-demolisher", "big-demolisher",
    "pw-fake-giant"}), serpent.line(entry()))
  local mods = codes.decode_body(R("designer_code", P):sub(5)).planets[1]
  check("the code keeps them, and the mod they need", #mods.enemies.factions[1].units == 4 and mods.mods["pw-faction"] ~= nil)
  tick(unit_tick("pw-fake-giant"), false)
  check("back to the game's three: nothing kept in the code", entry().units == nil, serpent.line(entry()))
  tick(unit_tick("small-demolisher"), false)
  tick(unit_tick("medium-demolisher"), false)
  check("the last one can't be unticked", not unit_tick("big-demolisher").enabled and #entry().units == 1)
  check("no switches for mods that aren't here", find(root(player), function(t) return t.pw == "erm" end) == nil)
  R("designer_set", P, "enemies.erm", false)
  R("designer_set", P, "enemies.big_monsters", true)
  local switch = codes.decode_body(R("designer_code", P):sub(5)).planets[1].enemies
  check("the switches go into the code", switch.erm == false and switch.big_monsters == true, serpent.line(switch))
  R("designer_import", P, R("designer_code", P))
  local back2 = R("designer_designs")[R("designer_player", P).current].enemies
  check("and come back from it", back2.erm == false and back2.big_monsters == true, serpent.line(back2))
  tick(find(root(player), function(t) return t.pw == "erm" end), true)
  tick(find(root(player), function(t) return t.pw == "big-monsters" end), false)
  back2 = R("designer_designs")[R("designer_player", P).current].enemies
  check("switched back: nothing kept", back2.erm == nil and back2.big_monsters == nil, serpent.line(back2))

  -- Count enemies (without demolishers at first: they crush nests as they roam)
  local function count_button() return find(root(player), function(t) return t.pw == "count-enemies" end) end
  R("designer_set", P, "enemies.factions", {{id = "pw-fake-enemy-base", amount = 6}, {id = "force:pw-fake-picky", amount = 6}})
  R("designer_set", P, "terrain.shape", "continents")
  R("designer_set", P, "terrain.liquid", "slime")
  R("designer_event", "on_gui_click", {element = count_button(), player_index = P})
  check("counting: the button waits", R("designer_player", P).count.running == true and not count_button().enabled)
  local cs = game.surfaces["pw-count-" .. P]
  cs.force_generate_chunk_requests()
  local expect = cs.count_entities_filtered{name = "pw-fake-nest", area = {{-448, -448}, {448, 448}}}

  local function after_count()
  -- the preview and test play with the fake faction
  R("designer_set", P, "enemies.factions", {{id = "pw-fake-enemy-base", amount = 6}})
  R("designer_set", P, "terrain.shape", "continents")
  R("designer_preview_now", P)
  return 5, function()
    R("designer_settle", P)
    local s = game.surfaces["pw-preview-" .. P]
    local nests = s.count_entities_filtered{name = "pw-fake-nest", force = "pw-fake"}
    check("the preview shows the faction's nests on its force", nests > 0, nests)
    R("designer_do", P, "test-start")
    return 5, function()
      check("test play started", player.controller_type == defines.controllers.character)
      local force, foe = player.force, game.forces["pw-fake"]
      check("test play: the faction and the tester are enemies", not force.get_cease_fire(foe) and not foe.get_cease_fire(force) and
        not force.get_friend(foe) and not foe.get_friend(force))
      R("designer_do", P, "test-stop")
      -- a hand-made start area keeps an enemy on its own faction's force
      local t = game.create_surface("pw-factions-start", {width = 64, height = 64})
      generate(t, 1)
      startarea.apply(t, {seed = 1, radius = 32, palette = {}, tiles = {}, remove = {},
        add = {{name = "pw-fake-nest", x = 10, y = 10, enemy = true}, {name = "biter-spawner", x = -10, y = -10, enemy = true}}},
        function(name) return name end)
      local placed = t.find_entities_filtered{name = "pw-fake-nest"}[1]
      local vanilla = t.find_entities_filtered{name = "biter-spawner"}[1]
      check("start area: a modded nest goes on its faction's force", placed and placed.force.name == "pw-fake",
        placed and placed.force.name)
      check("start area: a biter nest on the enemy force", vanilla and vanilla.force.name == "enemy")
    end
  end
  end
  return 40, function()
    local c = R("designer_player", P).count
    check("counted: the nests that are really there", c and c.counts and expect > 0 and c.counts["pw-fake-enemy-base"].nests == expect,
      serpent.line(c) .. " expected " .. expect)
    check("the hidden copy is gone", game.surfaces["pw-count-" .. P] == nil)
    check("none of a kind: the checks say so", c and c.counts and c.counts["force:pw-fake-picky"].nests == 0 and
      has_check(R("designer_checks", P), "none-found", "warning"))
    R("designer_set", P, "terrain.liquid_amount", 2)
    check("a change to the land forgets the count", R("designer_player", P).count == nil and
      not has_check(R("designer_checks", P), "none-found"))
    R("designer_set", P, "enemies.factions", {{id = "demolishers", amount = 6}, {id = "gleba_enemy_base", amount = 1}})
    R("designer_set", P, "terrain.liquid", "none")
    R("designer_event", "on_gui_click", {element = count_button(), player_index = P})
    game.surfaces["pw-count-" .. P].force_generate_chunk_requests()
    return 40, function()
      c = R("designer_player", P).count
      check("without swamp, pentapods get one warning, not two", not has_check(R("designer_checks", P), "none-found"))
      check("counted: territories", c and c.counts and c.counts["demolishers"].territories > 0, serpent.line(c))
      return 5, function()
        R("designer_event", "on_gui_click", {element = count_button(), player_index = P})
        check("counting again", R("designer_player", P).count.running == true)
        R("designer_do", P, "new")
        check("another planet: the count stops", R("designer_player", P).count == nil)
        R("designer_do", P, "delete")
        R("designer_do", P, "delete")
        return after_count()
      end
    end
  end
end

-- Big Monsters' interface, as far as Planet Workshop uses it
remote.add_interface("bigmonster", {
  add_surface = function(name) if storage.bigmonster then storage.bigmonster[name] = true end end,
  exclude_surface = function(name) if storage.bigmonster then storage.bigmonster[name] = nil end end,
})

local SUITES = {
  bridge = function() test_prototypes(); return test_world() end,
  added = test_added,
  terrain = test_terrain,
  designer = test_designer,
  roundtrip = test_roundtrip,
  codec = test_codec,
  testplay = test_testplay,
  startarea = test_startarea,
  startplanet = test_startplanet,
  tinymap = test_tinymap,
  homestead = test_homestead,
  share = test_share,
  examples = test_examples,
  fuzz = test_fuzz,
  monkey = test_monkey,
  monkeyload = test_monkeyload,
  keys = test_keys,
  surprise = test_surprise,
  surpriseload = test_surpriseload,
  saveload = test_save2,
  factions = test_factions,
  ["existing-removed"] = test_existing_removed,
  ["existing-changed"] = test_existing_changed,
  ["existing-start"] = test_existing_start,
  -- a planet given the preview's seed generates exactly the preview (what hand-made start areas rely on)
  sameworld = function()
    local player = game.players[1]
    local P = player.index
    R("start_designer")
    R("designer_import", P, settings.startup["planet-workshop-planets"].value)
    for i, d in ipairs(R("designer_designs")) do
      if d.id == "brim0001" then
        local dd = find(root(player), function(t) return t.pw == "select-design" end)
        dd.selected_index = i
        R("designer_event", "on_gui_selection_state_changed", {element = dd, player_index = P})
      end
    end
    return 5, function()
      R("designer_settle", P)
      local a = game.surfaces["pw-preview-" .. P]
      local S = a.map_gen_settings.seed
      local mgs = prototypes.space_location["pw-brim0001"].map_gen_settings
      mgs.seed = S
      local b = game.create_surface("cmp", mgs)
      generate(b, 7)
      local area = {{-200, -200}, {200, 200}}
      local diff, total = 0, 0
      for x = -200, 199, 3 do for y = -200, 199, 3 do
        total = total + 1
        if a.get_tile(x, y).name ~= b.get_tile(x, y).name then diff = diff + 1 end
      end end
      check("same seed: tiles identical (a sample every 3 tiles)", diff == 0, diff .. "/" .. total)
      local function ents(s)
        local t = {}
        for _, e in pairs(s.find_entities_filtered{area = area}) do
          if e.type ~= "character" then t[e.name .. string.format("@%.2f,%.2f", e.position.x, e.position.y)] = true end
        end
        return t
      end
      local ea, eb = ents(a), ents(b)
      local na, nb, miss = 0, 0, 0
      local sample = {}
      for k in pairs(ea) do na = na + 1; if not eb[k] then miss = miss + 1; if #sample < 5 then sample[#sample+1] = k end end end
      for k in pairs(eb) do nb = nb + 1 end
      -- (trees and rocks at chunk edges can differ by one or two: where they fit depends on the order chunks are
      -- made in, and the preview makes them in the background; hand-made start areas are well inside)
      local extra = 0
      for k in pairs(eb) do if not ea[k] then extra = extra + 1 end end
      check("same seed: entities identical (all but a few at chunk edges)", miss + extra <= math.max(3, na / 500),
        na .. " vs " .. nb .. ", " .. miss .. " only in the preview, " .. extra .. " only on the planet " .. table.concat(sample, " "))
      local near = 0
      for k in pairs(ea) do
        local x, y = k:match("@([%-%d%.]+),([%-%d%.]+)$")
        if x and tonumber(x) ^ 2 + tonumber(y) ^ 2 <= 100 * 100 and not eb[k] then near = near + 1 end
      end
      check("same seed: everything within 100 tiles identical (where start areas are)", near == 0, near)
      local da, db = #a.find_decoratives_filtered{area = area}, #b.find_decoratives_filtered{area = area}
      check("decorations identical (count)", da == db, da .. " vs " .. db)
    end
  end,
}

-- A suite runs on tick 1; it may return a number of ticks and a function to finish its checks after that.
local later, later_tick

local function finish()
  print(("STA %s: %d passed, %d failed"):format(script.test_arg, passed, failed))
  script.finish_test(failed == 0)
end

script.on_event(defines.events.on_tick, function(e)
  if e.tick == 0 then return end
  if later then
    if e.tick >= later_tick then
      local fn = later
      later = nil
      local ok, wait, more = pcall(fn)
      if not ok then check("suite ran to the end", false, wait) end
      if ok and type(wait) == "number" and more then -- another step
        later, later_tick = more, e.tick + wait
        return
      end
      finish()
    end
    return
  end
  if storage.started then return end
  storage.started = true
  local suite = SUITES[((script.test_arg or ""):gsub("%d+$", ""))] -- (none on the scenario suite's server)
  if not suite then
    print("STA FAIL unknown suite '" .. tostring(script.test_arg) .. "'")
    script.finish_test(false)
    return
  end
  local ok, wait, fn = pcall(suite)
  if not ok then
    check("suite ran to the end", false, wait)
  elseif type(wait) == "number" and fn then
    later, later_tick = fn, e.tick + wait
    return
  end
  finish()
end)
