-- Runs after the other mods' data-updates (and the data-final-fixes of mods that load before this one):
-- the planets' enemies, labs for their packs, and fluid temperatures fitted to what other mods made of the fluids.
local build = require("__planet-workshop__.prototypes.build")
local report = data.raw["mod-data"]["planet-workshop-report"].data

-- Enemies from every mod (found now, so nests other mods added or changed are there, and none that lost its
-- autoplace is listed), and nothing on a planet that another mod has made impossible to place.
build.finish_all(report)

-- Every lab that takes the first vanilla science pack also takes the planets' own packs (labs added by other mods
-- are included).

local function contains(list, value)
  for _, v in ipairs(list) do
    if v == value then return true end
  end
  return false
end

for _, planet in ipairs(report.planets) do
  if planet.pack then
    for _, lab in pairs(data.raw.lab or {}) do
      lab.inputs = lab.inputs or {}
      if contains(lab.inputs, "automation-science-pack") and not contains(lab.inputs, planet.pack) then
        table.insert(lab.inputs, planet.pack)
      end
    end
  end
end

-- Fluid results of the planets' recipes come out at the temperature asked for, fitted to their fluid's range as it
-- is now that the other mods have changed it (Factorio refuses to start with a temperature outside it). A mod whose
-- data-final-fixes runs after this one and narrows a range can still make that happen.
local function planet_of(recipe_name)
  for _, planet in ipairs(report.planets) do
    if recipe_name:sub(1, #planet.planet + 1) == planet.planet .. "-" then return planet.name end
  end
  return "?"
end
for name, recipe in pairs(data.raw.recipe) do
  if name:sub(1, 3) == "pw-" then
    for _, product in ipairs(recipe.results or {}) do
      local fluid = product.type == "fluid" and product.temperature and data.raw.fluid[product.name]
      if fluid then
        local low = fluid.default_temperature
        local high = math.max(low, fluid.max_temperature or low)
        local t = math.max(low, math.min(high, product.temperature))
        if t ~= product.temperature then
          local problem = {"planet-workshop-problem.temperature-clamped", planet_of(name),
            fluid.localised_name or {"fluid-name." .. fluid.name}, product.temperature, t}
          report.problems[#report.problems + 1] = problem
          log("Planet Workshop problem: " .. serpent.line(problem))
        end
        product.temperature = t
      end
    end
  end
end
