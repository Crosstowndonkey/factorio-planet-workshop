local util = require("util")
-- For each enemy control found: a Planet Workshop planet's map gen with only that faction, generated out to R chunks,
-- then counts of what appeared (by name and force). Prints "SURVEY ..." lines.
local R = tonumber(settings.startup["pw-survey-radius"] and settings.startup["pw-survey-radius"].value) or 18
local function P(...) print("SURVEY " .. table.concat({...}, " ")) end
local function forces() local f = {} for n in pairs(game.forces) do f[#f + 1] = n end table.sort(f) return table.concat(f, ",") end

script.on_init(function()
  local d = prototypes.mod_data["pw-survey"].data
  -- group by control
  local groups, order = {}, {}
  for name, e in pairs(d.entities) do
    local hist = prototypes.get_history(e.type, name)
    e.mod = hist and hist.created or "?"
    if e.has_autoplace and e.force and e.force ~= "neutral" then
      local c = e.control or "(none)"
      if not groups[c] then groups[c] = {} order[#order + 1] = c end
      table.insert(groups[c], name)
    end
  end
  table.sort(order)
  P("forces-at-start", forces())
  for _, c in ipairs(order) do
    table.sort(groups[c])
    local parts = {}
    for _, n in ipairs(groups[c]) do local e = d.entities[n]
      parts[#parts + 1] = n .. "[" .. e.type .. "," .. e.force .. "," .. e.mod .. (e.tile_restriction and ",tiles" .. e.tile_restriction or "") .. (#e.absorbs > 0 and ",absorbs=" .. table.concat(e.absorbs, "+") or "") .. "]"
    end
    P("faction", c, table.concat(parts, " "))
    for _, n in ipairs(groups[c]) do if d.entities[n].type == "unit-spawner" then P("  expr", n, (d.entities[n].expr or ""):gsub("%s+", " ")) break end end
  end
  for name, e in pairs(d.entities) do
    if e.type == "unit-spawner" and not e.has_autoplace then P("spawner-without-autoplace", name, e.mod) end
    if e.type == "segmented-unit" then P("segmented-unit", name, e.mod) end
  end
  local pnames = {} for n in pairs(d.planets) do pnames[#pnames + 1] = n end table.sort(pnames)
  for _, n in ipairs(pnames) do local p = d.planets[n]
    P("planet", n, "pollutant=" .. tostring(p.pollutant), "controls=" .. table.concat(p.enemy_controls, ","), p.territory and ("territory=" .. table.concat(p.territory, ",")) or "")
  end

  -- base map gen: the first Planet Workshop planet
  local base
  for n, pl in pairs(game.planets) do if n:sub(1, 3) == "pw-" then base = pl.prototype.map_gen_settings break end end
  if not base then P("NO-PW-PLANET") return end
  local all_enemy = {}
  for _, list in pairs(groups) do for _, n in ipairs(list) do all_enemy[n] = true end end
  for _, c in ipairs(order) do
    local mgs = util.table.deepcopy(base)
    for ctl in pairs(mgs.autoplace_controls or {}) do if d.controls[ctl] then mgs.autoplace_controls[ctl] = nil end end
    local ents = mgs.autoplace_settings and mgs.autoplace_settings.entity and mgs.autoplace_settings.entity.settings or {}
    for n in pairs(ents) do if all_enemy[n] then ents[n] = nil end end
    for _, n in ipairs(groups[c]) do ents[n] = {} end
    if c ~= "(none)" then mgs.autoplace_controls = mgs.autoplace_controls or {} mgs.autoplace_controls[c] = {frequency = 3, size = 3, richness = 1} end
    mgs.seed = 12345
    mgs.territory_settings = nil
    local ok, err = pcall(function()
      local s = game.create_surface("survey-" .. c:gsub("[^%w]", "_"), mgs)
      s.request_to_generate_chunks({0, 0}, R)
      s.force_generate_chunk_requests()
      local counts, keys = {}, {}
      for _, ent in ipairs(s.find_entities_filtered{force = (function() local f = {} for n in pairs(game.forces) do if n ~= "neutral" and n ~= "player" then f[#f+1] = n end end return f end)()}) do
        if ent.force.name ~= "neutral" and ent.force.name ~= "player" then
          local k = ent.name .. "@" .. ent.force.name
          if not counts[k] then counts[k] = 0 keys[#keys + 1] = k end
          counts[k] = counts[k] + 1
        end
      end
      table.sort(keys)
      local parts = {} for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. counts[k] end
      P("generated", c, #parts > 0 and table.concat(parts, " ") or "NOTHING")
      game.delete_surface(s)
    end)
    if not ok then P("ERROR", c, tostring(err):gsub("\n", " ")) end
  end
  P("forces-at-end", forces())
end)
