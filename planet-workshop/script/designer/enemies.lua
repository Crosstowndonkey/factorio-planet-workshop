-- Enemy factions in the designer (runtime): their names, the mod each comes from, and the "Add enemies" choices.
-- The factions themselves are found by the loader (lib/factions.lua) and read through script/lookup.lua.

local factions = require("__planet-workshop__.lib.factions")
local lookup = require("__planet-workshop__.script.lookup")

local M = {}

local BASE_MODS = {core = true, base = true, ["space-age"] = true, quality = true, ["elevated-rails"] = true}

local function first_entity(f)
  return f.nests[1] or f.worms[1] or f.others[1]
end

local function created_by(name)
  local proto = name and prototypes.entity[name]
  if not proto then return nil end
  local ok, history = pcall(prototypes.get_history, proto.type, name)
  return ok and history and history.created or nil
end

--- Everything the designer shows about a faction, or nil if it isn't in this game:
--- {id, name = LocalisedString, mod = mod name or nil (base game), icon = entity name or nil, force, extra_mods}.
--- `extra_mods`: for Biters, the other mods whose nests join them (Armoured Biters, Toxic Biters...).
local described = {} -- (worked out once per faction: prototypes never change while a game runs)
local describe
function M.describe(id)
  if described[id] == nil then described[id] = describe(id) or false end
  return described[id] or nil
end

describe = function(id)
  if id == factions.DEMOLISHERS then
    if not (prototypes.entity["small-demolisher"]) then return nil end
    return {id = id, name = {"planet-workshop-designer.enemies-demolishers"}, icon = "small-demolisher", extra_mods = {}}
  end
  local f = lookup.factions().factions[id]
  if not f then return nil end
  local icon = first_entity(f)
  local out = {id = id, icon = icon and prototypes.entity[icon] and icon or nil, force = f.force, extra_mods = {}}
  local kind = factions.kind_of(id)
  if kind then
    out.name = {"planet-workshop-designer.enemies-" .. kind}
    local seen = {}
    for _, group in ipairs{f.nests, f.worms, f.others} do
      for _, name in ipairs(group) do
        local mod = created_by(name)
        if mod and not BASE_MODS[mod] and not seen[mod] then
          seen[mod] = true
          out.extra_mods[#out.extra_mods + 1] = mod
        end
      end
    end
    table.sort(out.extra_mods)
  else
    local mod = created_by(icon)
    out.mod = mod and not BASE_MODS[mod] and mod or nil
    local control = f.control and prototypes.autoplace_control[f.control]
    out.name = control and control.localised_name or (icon and prototypes.entity[icon] and prototypes.entity[icon].localised_name) or id
  end
  return out
end

--- Every territory enemy in this game (demolishers and other mods' giants), weakest first: {name = LocalisedString,
--- unit = entity name, mod = mod name or nil}.
local units
function M.units()
  if units then return units end
  units = {}
  for name, proto in pairs(prototypes.get_entity_filtered{{filter = "type", type = "segmented-unit"}}) do
    local mod = created_by(name)
    units[#units + 1] = {unit = name, name = proto.localised_name, health = proto.get_max_health(),
      mod = mod and not BASE_MODS[mod] and mod or nil}
  end
  table.sort(units, function(a, b)
    if a.health ~= b.health then return a.health < b.health end
    return a.unit < b.unit
  end)
  return units
end

--- Ticks or unticks a territory enemy on the demolishers' entry: weakest first (the first ones live nearest the landing
--- spot), at least one, up to factions.MAX_UNITS. The game's own three are kept as no list at all.
function M.set_unit(entry, unit, on)
  if not entry then return end
  local chosen = {}
  for _, name in ipairs(entry.units or factions.DEFAULT_UNITS) do chosen[name] = true end
  chosen[unit] = on or nil
  local list = {}
  for _, u in ipairs(M.units()) do
    if chosen[u.unit] then list[#list + 1] = u.unit end
    chosen[u.unit] = nil
  end
  for name in pairs(chosen) do list[#list + 1] = name end -- (from a mod this game doesn't have)
  if #list == 0 or #list > factions.MAX_UNITS then return end
  entry.units = not factions.same_list(list, factions.DEFAULT_UNITS) and list or nil
end

--- A mod's title, falling back to its internal name.
function M.mod_title(mod)
  return {"?", {"mod-name." .. mod}, mod}
end

--- The factions a player can add: vanilla first, then the modded ones by mod and name. {describe(...)}.
function M.choices()
  local out = {}
  for _, id in ipairs(factions.VANILLA) do
    local d = M.describe(id)
    if d then out[#out + 1] = d end
  end
  local modded = {}
  for _, id in ipairs(lookup.factions().order) do
    if not factions.kind_of(id) then
      local d = M.describe(id)
      if d then modded[#modded + 1] = d end
    end
  end
  table.sort(modded, function(a, b)
    if (a.mod or "") ~= (b.mod or "") then return (a.mod or "") < (b.mod or "") end
    return a.id < b.id
  end)
  for _, d in ipairs(modded) do out[#out + 1] = d end
  return out
end

--- The mods a planet's factions come from: {name = version} (for the code's `mods` list).
function M.required_mods(list)
  local found = {}
  for _, entry in ipairs(list or {}) do
    local d = type(entry) == "table" and M.describe(entry.id)
    if d and d.mod and script.active_mods[d.mod] then found[d.mod] = script.active_mods[d.mod] end
    for _, unit in ipairs(type(entry) == "table" and entry.units or {}) do
      local mod = created_by(unit)
      if mod and not BASE_MODS[mod] and script.active_mods[mod] then found[mod] = script.active_mods[mod] end
    end
  end
  return found
end

--- The forces a planet's factions place their buildings on (test play makes the tester their enemy).
function M.forces(list)
  local out, seen = {}, {}
  for _, entry in ipairs(list or {}) do
    local f = type(entry) == "table" and lookup.factions().factions[entry.id]
    if f and not seen[f.force] then
      seen[f.force] = true
      out[#out + 1] = f.force
    end
  end
  return out
end

return M
