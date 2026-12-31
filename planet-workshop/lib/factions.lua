-- Enemy factions: the groups of enemy nests, worms and other buildings that map generation places, from the base
-- game and from any other mod. Plain data and the data-stage scan; the designer reads the scan's result at runtime
-- (the "planet-workshop-factions" mod-data, see prototypes/build.lua).
--
-- A faction is every entity, of any type, whose autoplace puts it on a force other than neutral or player, grouped
-- by its autoplace control: Biters = everything on "enemy-base" (vanilla nests, and those other mods add to it, like
-- Armoured Biters' or Toxic Biters'), Pentapods = "gleba_enemy_base", and each mod with its own control (Zombie
-- Horde's "zombie_base", Frost Biters' "frost_enemy_base", ERM's races...) is a faction of its own. Grouping by
-- control, not force: Frost, Explosive and Fulgoran enemies all use force "enemy". Entities with no control are
-- grouped by force ("force:<name>"). Demolishers aren't nests: they guard territories (lib/mapgen.lua).
--
-- An entity whose probability is literally 0 is left out (Bob's Enemies and ERM place those by script), and so is a
-- faction left with nothing to place. Works in both stages (no game API needed).

local M = {}

M.MAX = 4 -- factions per planet
M.BITERS, M.PENTAPODS, M.DEMOLISHERS = "enemy-base", "gleba_enemy_base", "demolishers"

--- Territory enemies: the game's own, and how many kinds a planet may have (the game's rule for how far out each kind
--- lives knows five steps, so more would never appear).
M.DEFAULT_UNITS = {"small-demolisher", "medium-demolisher", "big-demolisher"}
M.MAX_UNITS = 5

function M.same_list(a, b)
  if #a ~= #b then return false end
  for i, v in ipairs(a) do if b[i] ~= v then return false end end
  return true
end

--- The old single choice ("kind", codes from 1.0.x) and the faction each one is.
M.KIND_IDS = {biters = M.BITERS, pentapods = M.PENTAPODS, demolishers = M.DEMOLISHERS}
M.VANILLA = {M.BITERS, M.PENTAPODS, M.DEMOLISHERS}

--- The old "kind" a faction id stands for, or nil for a modded faction.
function M.kind_of(id)
  for kind, fid in pairs(M.KIND_IDS) do
    if fid == id then return kind end
  end
  return nil
end

--- The closest old "kind" for a list of factions. Codes still carry it, so older versions of the mod load a new code
--- with the first faction's vanilla kind, or biters for a modded faction.
function M.closest_kind(list)
  local first = list and list[1]
  if not first then return "none" end
  return M.kind_of(first.id) or "biters"
end

--- A faction id as codes may hold it (an autoplace control name, "force:<name>" or "demolishers"), or nil.
function M.valid_id(value)
  if type(value) ~= "string" or #value == 0 or #value > 100 or not value:match("^[%w%-_:%.]+$") then return nil end
  return value
end

local function zero(expression)
  return expression == 0 or (type(expression) == "string" and expression:match("^%s*0%s*$") ~= nil)
end

-- Prototype types that have an autoplace but are never enemies.
local NOT_ENTITIES = {tile = true, ["optimized-decorative"] = true, ["legacy-decorative"] = true}

--- Data stage: every faction in this game, after all mods ran. Returns
--- {factions = {[id] = {id, control, force, nests = {names}, worms = {names}, others = {names}, pollutant}},
---  order = {ids, vanilla first}}.
function M.scan_data()
  local by_id = {}
  for ptype, protos in pairs(data.raw) do
    if not NOT_ENTITIES[ptype] then
      for name, proto in pairs(protos) do
        local a = type(proto) == "table" and type(proto.autoplace) == "table" and proto.autoplace or nil
        local force = a and a.force
        if force and force ~= "neutral" and force ~= "player" and not zero(a.probability_expression) then
          local id = type(a.control) == "string" and a.control ~= "" and a.control or ("force:" .. force)
          local f = by_id[id]
          if not f then
            f = {id = id, control = id:sub(1, 6) ~= "force:" and id or nil, force = force, nests = {}, worms = {},
              others = {}, absorbs = {}}
            by_id[id] = f
          end
          local list = ptype == "unit-spawner" and f.nests or (ptype == "turret" and f.worms or f.others)
          list[#list + 1] = name
          if ptype == "unit-spawner" then
            for pollutant in pairs(proto.absorptions_per_second or {}) do
              f.absorbs[pollutant] = (f.absorbs[pollutant] or 0) + 1
            end
          end
        end
      end
    end
  end
  local out = {factions = {}, order = {}}
  for id, f in pairs(by_id) do
    table.sort(f.nests)
    table.sort(f.worms)
    table.sort(f.others)
    -- the pollution most of its nests absorb (the one that draws its attacks)
    local best, best_n = nil, 0
    local names = {}
    for pollutant in pairs(f.absorbs) do names[#names + 1] = pollutant end
    table.sort(names)
    for _, pollutant in ipairs(names) do
      if f.absorbs[pollutant] > best_n then best, best_n = pollutant, f.absorbs[pollutant] end
    end
    f.pollutant, f.absorbs = best, nil
    out.factions[id] = f
    out.order[#out.order + 1] = id
  end
  local rank = {[M.BITERS] = 1, [M.PENTAPODS] = 2}
  table.sort(out.order, function(a, b)
    local ra, rb = rank[a] or 9, rank[b] or 9
    if ra ~= rb then return ra < rb end
    return a < b
  end)
  return out
end

return M
