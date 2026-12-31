-- "Count enemies" (runtime): how many nests a planet really gets. Many enemy mods only nest where the land suits them
-- (cold, warm, dry...), and no rule can tell for every mod, so this makes a piece of the planet on a hidden surface, on
-- the preview's seed, and counts what's there. It takes a few seconds, so it only runs when its button is pressed, and
-- the game makes the land in the background meanwhile.
--
-- ps.count (a player's designer state) = {design = id, running = true} while counting, then {design = id,
-- counts = {[faction id] = {nests = n, others = n}}, territories = n}. Any change to the planet's world clears it.

local state = require("__planet-workshop__.script.designer.state")
local preview = require("__planet-workshop__.script.designer.preview")
local lookup = require("__planet-workshop__.script.lookup")
local factions = require("__planet-workshop__.lib.factions")

local M = {}

M.RADIUS = 14 -- chunks from the landing spot
M.TILES = M.RADIUS * 32 -- (448: what the results say)

function M.surface_name(player_index) return "pw-count-" .. player_index end

local function drop_surface(player_index)
  local surface = game.surfaces[M.surface_name(player_index)]
  if surface then game.delete_surface(surface) end
end

--- Forgets a player's count (the planet changed, or another one is shown).
function M.clear(player_index)
  local ps = storage.designer and storage.designer.players[player_index]
  if not (ps and ps.count) then return end
  ps.count = nil
  drop_surface(player_index)
end

--- Starts counting. Returns false if this planet can't be made or its last surface isn't gone yet.
function M.start(player)
  local design, ps = state.current(player)
  M.clear(player.index)
  if game.surfaces[M.surface_name(player.index)] then return false end -- (deleted at the end of the tick)
  local _, made = preview.evaluate(design, preview.seed(design, ps))
  if not made then return false end
  local surface = game.create_surface(M.surface_name(player.index), made.mgs)
  surface.peaceful_mode = true
  surface.request_to_generate_chunks({0, 0}, M.RADIUS)
  ps.count = {design = design.id, running = true}
  return true
end

local function all_generated(surface)
  for x = -M.RADIUS, M.RADIUS - 1 do
    for y = -M.RADIUS, M.RADIUS - 1 do
      if not surface.is_chunk_generated({x, y}) then return false end
    end
  end
  return true
end

--- Counts what's on the finished surface and removes it.
local function finish(player_index, ps, surface)
  local design
  for _, d in ipairs(storage.designer.designs) do
    if d.id == ps.count.design then design = d end
  end
  local counts = {}
  local area = {{-M.TILES, -M.TILES}, {M.TILES, M.TILES}}
  local known = lookup.factions().factions
  for _, entry in ipairs(design and design.enemies.factions or {}) do
    local f = known[entry.id]
    if f then
      local function count(names) return #names > 0 and surface.count_entities_filtered{name = names, area = area} or 0 end
      counts[entry.id] = {nests = count(f.nests), others = count(f.worms) + count(f.others)}
    elseif entry.id == factions.DEMOLISHERS then
      counts[entry.id] = {territories = #surface.get_territories()}
    end
  end
  ps.count = {design = ps.count.design, counts = counts}
  drop_surface(player_index)
end

--- Every tick: the players whose count just finished.
function M.on_tick()
  local done = {}
  if game.tick % 15 ~= 0 then return done end
  for index, ps in pairs(storage.designer.players) do
    if ps.count and ps.count.running then
      local surface = game.surfaces[M.surface_name(index)]
      if not surface then
        ps.count = nil -- (deleted by someone else)
        done[#done + 1] = index
      elseif all_generated(surface) then
        finish(index, ps, surface)
        done[#done + 1] = index
      end
    end
  end
  return done
end

--- The count for a design, if it's done: {[faction id] = {nests, others} or {territories}}.
function M.result(design, ps)
  local c = ps.count
  return c and not c.running and c.design == design.id and c.counts or nil
end

return M
