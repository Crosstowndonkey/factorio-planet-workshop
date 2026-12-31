-- Enemy-mod compatibility check (tools/compat, not part of the mod): the game loaded with Planet Workshop, a real enemy
-- mod and a planet using that mod's faction. Prints "COMPAT ..." lines: the factions found, the planet's problems, and
-- what generated on the planet (enemies by force and name, 10 chunks around the landing spot).
local function P(...) print("COMPAT " .. table.concat({...}, " ")) end

script.on_init(function()
  local found = prototypes.mod_data["planet-workshop-factions"].data
  local ids = {}
  for _, id in ipairs(found.order) do
    local f = found.factions[id]
    ids[#ids + 1] = id .. "(" .. f.force .. ":" .. #f.nests .. "n," .. #f.worms .. "w," .. #f.others .. "o)"
  end
  P("factions", table.concat(ids, " "))
  local report = prototypes.mod_data["planet-workshop-report"].data
  for _, problem in ipairs(report.problems) do P("problem", serpent.line(problem)) end
  for _, entry in ipairs(report.planets) do
    local s = game.planets[entry.planet].create_surface()
    s.request_to_generate_chunks({0, 0}, 10)
    s.force_generate_chunk_requests()
    local by_force, names = {}, {}
    for _, e in pairs(s.find_entities_filtered{area = {{-320, -320}, {320, 320}}}) do
      local f = e.force.name
      if f ~= "neutral" and f ~= "player" and e.type ~= "segmented-unit" and not e.name:find("segment") then
        by_force[f] = (by_force[f] or 0) + 1
        names[e.name] = (names[e.name] or 0) + 1
      end
    end
    local parts, top = {}, {}
    for f, n in pairs(by_force) do parts[#parts + 1] = f .. "=" .. n end
    table.sort(parts)
    for n, c in pairs(names) do top[#top + 1] = {n, c} end
    table.sort(top, function(a, b) return a[2] > b[2] end)
    local tops = {}
    for i = 1, math.min(6, #top) do tops[i] = top[i][1] .. "=" .. top[i][2] end
    local pt = entry.planet and game.planets[entry.planet].prototype.pollutant_type
    local territory = s.map_gen_settings.territory_settings
    if territory then P("territory", table.concat(territory.units, ","), #s.get_territories() .. " territories") end
    local erm = prototypes.mod_data["ERM_surface_exclusions"]
    if erm then P("erm-excluded", tostring(erm.data[entry.planet] == true)) end
    P("planet", entry.name, "pollutant=" .. tostring(pt and pt.name), "forces:", #parts > 0 and table.concat(parts, ",") or "NONE",
      "top:", table.concat(tops, ","))
  end
end)
