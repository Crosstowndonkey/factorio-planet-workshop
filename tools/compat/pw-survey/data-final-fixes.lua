-- Enemy-mod probe (tools/compat, not part of the mod): collects every entity whose autoplace names a force other than
-- neutral or player, every unit-spawner and segmented unit, and each planet's enemy controls, after all mods ran.
local out = {entities = {}, controls = {}, planets = {}}
local function keys(t) local k = {} for n in pairs(t or {}) do k[#k + 1] = n end table.sort(k) return k end
for ptype, protos in pairs(data.raw) do
  for name, p in pairs(ptype ~= "planet" and ptype ~= "tile" and ptype ~= "decorative" and protos or {}) do
    local a = type(p) == "table" and type(p.autoplace) == "table" and p.autoplace or nil
    if (a and a.force and a.force ~= "neutral" and a.force ~= "player") or ptype == "unit-spawner" or ptype == "segmented-unit" or ptype == "spider-unit" then
      out.entities[name] = {
        type = ptype, force = a and a.force, control = a and a.control,
        expr = a and a.probability_expression and tostring(a.probability_expression):sub(1, 300) or nil,
        tile_restriction = a and a.tile_restriction and #a.tile_restriction or nil,
        absorbs = keys(p.absorptions_per_second), has_autoplace = a ~= nil,
        units = p.result_units and #p.result_units or nil,
        mod = nil,
      }
    end
  end
end
for name, c in pairs(data.raw["autoplace-control"]) do
  if c.category == "enemy" then out.controls[name] = true end
end
for name, pl in pairs(data.raw.planet) do
  local mgs = pl.map_gen_settings or {}
  local enemy_controls = {}
  for c in pairs(mgs.autoplace_controls or {}) do if out.controls[c] then enemy_controls[#enemy_controls + 1] = c end end
  table.sort(enemy_controls)
  out.planets[name] = {pollutant = pl.pollutant_type, enemy_controls = enemy_controls,
    territory = mgs.territory_settings and mgs.territory_settings.units or nil}
end
data:extend{{type = "mod-data", name = "pw-survey", data = out}}
