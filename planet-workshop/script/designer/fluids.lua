-- Fluid temperatures in the designer: what temperatures a recipe's fluid can have. Used by the temperature boxes
-- (widgets.lua) and the checks (checks.lua), so both always agree. Runtime only.

local spec = require("__planet-workshop__.lib.spec")

local M = {}

--- A fluid ingredient or result `ref` -> {name = what to call it, low = , high = } (its temperature range; low ==
--- high for a fluid that only ever has one temperature, like crude oil or the planet's own fluids), or nil if it
--- isn't a fluid. `ores`: the planet's own ores (a list of {key, kind, name, base}).
function M.info(ref, ores)
  if type(ref) ~= "string" then return nil end
  if ref:sub(1, 5) == "@ore:" then
    for _, ore in ipairs(ores or {}) do
      if ore.key == ref:sub(6) and ore.kind == "fluid" then
        -- (an own fluid is a copy of a game fluid, with that fluid's one temperature)
        local base = prototypes.fluid[spec.FLUID_BASES[ore.base] or "crude-oil"]
        local t = base and base.default_temperature or 25
        return {name = ore.name or ore.key, low = t, high = t}
      end
    end
    return nil
  end
  if ref:sub(1, 1) == "@" or prototypes.item[ref] then return nil end
  local fluid = prototypes.fluid[ref]
  if not fluid then return nil end
  local low = fluid.default_temperature
  return {name = fluid.localised_name, low = low, high = math.max(low, fluid.max_temperature or low)}
end

--- A temperature typed into a box, kept within what a code may hold (whole degrees), or nil.
function M.typed(text)
  local n = tonumber(text)
  if not n or n ~= n then return nil end
  return math.floor(math.max(spec.TEMPERATURE.low, math.min(spec.TEMPERATURE.high, n)) + 0.5)
end

return M
