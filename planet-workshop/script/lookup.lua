-- What exists in this game, for lib/mapgen.lua at runtime (the designer preview). The loader has the same thing
-- built from data.raw (Builder:lookup in prototypes/build.lua); the kit info comes from the
-- "planet-workshop-kit" mod-data that the loader stores.

local kit = require("__planet-workshop__.lib.kit")

local M = {}

local function kit_info()
  local proto = prototypes.mod_data["planet-workshop-kit"]
  return proto and proto.data or {tile_home = {}, reference_colors = {}, styles = {PLANTS = {}, ROCKS = {}}, decoratives = {}}
end

--- True if an entity exists and can be autoplaced (a planet's map settings may only list those).
local function autoplaced(name)
  local e = prototypes.entity[name]
  return e ~= nil and e.autoplace_specification ~= nil
end

--- The enemy factions the loader found (lib/factions.lua): {factions = {[id] = faction}, order = {ids}}. (Read once:
--- reading mod-data copies it, and prototypes never change while a game runs, so every player gets the same.)
local found
function M.factions()
  if not found then
    local proto = prototypes.mod_data["planet-workshop-factions"]
    found = proto and proto.data or {factions = {}, order = {}}
  end
  return found
end

--- A lookup for one planet (its own ores show as the kit's stand-in ores).
function M.for_planet(p)
  local info = kit_info()
  -- Each own ore shows as a stand-in of its base look (the 1st, 2nd... ore with that look), unless this planet is
  -- loaded (its code is in the mod setting): then its real ore exists and is used, so the preview and test play
  -- have the real thing (as it was at the last restart).
  local stand_in, per_base = {}, {}
  for _, ore in ipairs(p.ores or {}) do
    local real = prototypes.entity["pw-" .. p.id .. "-ore-" .. ore.key]
    local real_fluid = real and real.type == "resource" and (real.resource_category or ""):find("fluid") ~= nil
    if real and real.type == "resource" and real_fluid == (ore.kind == "fluid") then
      stand_in[ore.key] = real.name
    else
      per_base[ore.base] = (per_base[ore.base] or 0) + 1
      if per_base[ore.base] <= kit.PREVIEW_ORES then stand_in[ore.key] = kit.preview_ore(ore.base, per_base[ore.base]) end
    end
  end
  return {
    tile = function(name)
      local t = prototypes.tile[name]
      return t and {autoplace = t.autoplace_specification ~= nil, color = t.map_color, fluid = t.fluid ~= nil} or nil
    end,
    tile_home = function(name) return info.tile_home[name] end,
    reference_colors = info.reference_colors,
    resource = function(name)
      local e = prototypes.entity[name]
      if not e or e.type ~= "resource" then return nil end
      return {fluid = (e.resource_category or ""):find("fluid") ~= nil, autoplace = e.autoplace_specification ~= nil}
    end,
    entity = autoplaced,
    segmented = function(name) return prototypes.entity[name] ~= nil and prototypes.entity[name].type == "segmented-unit" end,
    factions = function() return M.factions().factions end,
    cliff = function(name) return prototypes.entity[name] ~= nil and prototypes.entity[name].type == "cliff" end,
    decoratives = function(planet)
      local list = {}
      for _, name in ipairs(info.decoratives[planet] or {}) do
        local d = prototypes.decorative[name]
        if d and d.autoplace_specification then list[#list + 1] = name end
      end
      return list
    end,
    pollutant = function(name) return prototypes.airborne_pollutant[name] ~= nil end,
    style_entities = function(kind, style)
      local list = {}
      for _, name in ipairs(info.styles[kind] and info.styles[kind][style] or {}) do
        if autoplaced(name) then list[#list + 1] = name end
      end
      return list
    end,
    ore_entity = function(key) return stand_in[key] end,
  }
end

return M
