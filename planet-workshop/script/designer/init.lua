-- The Planet Designer (runtime): started by the Planet Designer scenario (remote "start_designer"). Handles the
-- window's events and actions; the window is script/designer/gui.lua, the preview script/designer/preview.lua and
-- the saved designs script/designer/state.lua.

local util = require("util")
local codes = require("__planet-workshop__.lib.codes")
local spec = require("__planet-workshop__.lib.spec")
local state = require("__planet-workshop__.script.designer.state")
local preview = require("__planet-workshop__.script.designer.preview")
local gui = require("__planet-workshop__.script.designer.gui")
local W = require("__planet-workshop__.script.designer.widgets")
local fluids = require("__planet-workshop__.script.designer.fluids")
local enemies = require("__planet-workshop__.script.designer.enemies")
local production = require("__planet-workshop__.script.designer.production")
local checks = require("__planet-workshop__.script.designer.checks")
local testplay = require("__planet-workshop__.script.designer.testplay")
local startedit = require("__planet-workshop__.script.designer.startedit")
local startarea = require("__planet-workshop__.script.startarea")
local share = require("__planet-workshop__.script.designer.share")
local EXAMPLES = require("__planet-workshop__.script.examples")
local factions = require("__planet-workshop__.lib.factions")
local count = require("__planet-workshop__.script.designer.count")
local surprise = require("__planet-workshop__.script.designer.surprise")

local M = {}

--- Ground tiles offered when "Add ground tile" is pressed (the first one not used yet).
local NEW_GROUND = {"dirt-4", "grass-1", "red-desert-0", "sand-2", "volcanic-ash-dark", "snow-flat", "fulgoran-sand",
  "midland-turquoise-bark"}

function M.setup_player(player)
  if player.controller_type ~= defines.controllers.god then
    local body = player.character
    player.set_controller{type = defines.controllers.god}
    if body and body.valid then body.destroy() end
  end
  -- a quiet room: no minimap, research hint, quickbar or shortcut bar
  local view = player.game_view_settings
  view.show_minimap = false
  view.show_research_info = false
  view.show_quickbar = false
  view.show_shortcut_bar = false
  player.game_view_settings = view
  local _, ps = state.current(player)
  preview.refresh(player)
  gui.build(player)
  if not ps.help_seen then -- the first time: how it all works
    ps.help_seen = true
    gui.show_help(player)
  end
end

function M.start()
  if state.active() then return end
  state.start()
  log("Planet Workshop: Planet Designer started")
  local room = game.surfaces.nauvis -- the designer's own room: an empty lab floor
  room.generate_with_lab_tiles = true
  room.always_day = true
  room.clear(true)
  for _, player in pairs(game.players) do M.setup_player(player) end
end

local function refresh_now(player)
  count.clear(player.index)
  preview.refresh(player)
  gui.build(player)
end

--- Asks for a new preview after a change to the planet's world (what was counted on the old one is forgotten).
local function schedule(player, delay)
  preview.schedule(player.index, delay)
  count.clear(player.index)
end

--- Applies a change to the current planet. `rebuild`: redraw the window (for anything that changes its layout).
function M.set(player, path, value, rebuild)
  local design, ps = state.current(player)
  ps.confirm_delete = nil
  if path == "space.orientation" then value = (value / 360) % 1 end
  local before = state.get(design, path)
  state.set(design, path, value)
  -- an ingredient or result now something else: its temperatures were for the old thing (picking the same thing
  -- again keeps them)
  local row = before ~= value and path:match("^(.+%.%d+)%.name$")
  local entry = row and (path:find("%.ingredients%.%d+%.name$") or path:find("%.results%.%d+%.name$")) and
    state.get(design, row)
  if type(entry) == "table" then entry.temperature, entry.min_temperature, entry.max_temperature = nil, nil, nil end
  if path == "start.radius" and design.start then startarea.trim(design.start) end -- (changes outside it go)
  if state.affects_map(path) then schedule(player, rebuild and 1 or 30) end
  if rebuild then gui.build(player) else gui.update_status(player) end
end

-- Actions (buttons) ------------------------------------------------------------------------------------------

local ACTIONS = {}

function ACTIONS.new(player, ps)
  table.insert(storage.designer.designs, state.blank(player))
  ps.current = #storage.designer.designs
  refresh_now(player)
end

--- "Surprise me": a random planet, beside the ones already there.
function ACTIONS.surprise(player, ps)
  local design = surprise.make(player)
  if not design then
    player.print({"planet-workshop-designer.surprise-none"})
    return
  end
  table.insert(storage.designer.designs, design)
  ps.current = #storage.designer.designs
  ps.seed = (ps.seed * 48271 + 12345) % 2147483647 -- (another sample world too, or every ore patch is in the same place)
  refresh_now(player)
end

ACTIONS["count-enemies"] = function(player)
  if not count.start(player) then player.print({"planet-workshop-designer.count-not-now"}) end
  gui.build(player)
end

function ACTIONS.copy(player, ps)
  local design = state.current(player)
  local copy = util.table.deepcopy(design)
  if share.foreign(design, player) then -- a copy of someone else's planet is the player's remix
    share.make_remix(copy, player)
  end
  copy._original = nil
  copy.id = state.new_id(player)
  copy.name = (design.name or "Planet") .. " (copy)"
  table.insert(storage.designer.designs, copy)
  ps.current = #storage.designer.designs
  refresh_now(player)
end

function ACTIONS.delete(player, ps)
  if ps.confirm_delete and game.tick - ps.confirm_delete <= 600 then
    ps.confirm_delete = nil
    local gone = ps.current
    -- (not while another player is on that planet, in the start area editor or test playing it)
    for index, other in pairs(storage.designer.players) do
      if index ~= player.index and other.current == gone and (other.editing or other.testing) then
        player.print({"planet-workshop-designer.delete-in-use"})
        gui.build(player)
        return
      end
    end
    table.remove(storage.designer.designs, gone)
    ps.current = math.max(1, gone - 1)
    refresh_now(player)
    -- the planets after it moved up one: every other player stays on the planet they were on
    for index, other in pairs(storage.designer.players) do
      if index ~= player.index then
        local lost = other.current == gone
        if other.current > gone or (lost and gone > 1) then other.current = other.current - 1 end
        local someone = game.get_player(index)
        if someone and someone.gui.screen.pw_designer then
          if lost then refresh_now(someone) else gui.build(someone) end
        end
      end
    end
  else
    ps.confirm_delete = game.tick
    gui.build(player)
  end
end

ACTIONS["add-ground"] = function(player)
  local design = state.current(player)
  local used = {}
  for _, g in ipairs(design.terrain.ground) do used[g.tile] = true end
  for _, tile in ipairs(NEW_GROUND) do
    if not used[tile] and prototypes.tile[tile] then
      table.insert(design.terrain.ground, {tile = tile, share = 1})
      break
    end
  end
  schedule(player, 1)
  gui.build(player)
end

--- The highest number any text in `value` uses with a prefix: 3 for "ore3" or "@ore:ore3".
local function highest_key(value, prefix)
  if type(value) == "string" then
    return tonumber(value:match("^" .. prefix .. "(%d+)$") or value:match("^@%a+:" .. prefix .. "(%d+)$")) or 0
  end
  local high = 0
  if type(value) == "table" then
    for k, v in pairs(value) do
      if k ~= "_original" then high = math.max(high, highest_key(v, prefix)) end
    end
  end
  return high
end

local KEY_PREFIXES = {"ore", "fluid", "recipe", "tech"}

--- Remembers the keys used so far, before something is deleted.
local function remember_keys(design)
  design._keys = design._keys or {}
  for _, prefix in ipairs(KEY_PREFIXES) do
    design._keys[prefix] = math.max(design._keys[prefix] or 0, highest_key(design, prefix))
  end
end

function ACTIONS.remove(player, _, tags)
  local design = state.current(player)
  local list = state.get(design, tags.path)
  remember_keys(design)
  if tags.path == "ores" and list and list[tags.index] then -- an ore stops generating with it
    local ref = "@ore:" .. list[tags.index].key
    for i = #design.resources, 1, -1 do
      if design.resources[i].resource == ref then table.remove(design.resources, i) end
    end
  end
  if list and list[tags.index] then table.remove(list, tags.index) end
  schedule(player, 1)
  gui.build(player)
end

function ACTIONS.zoom(player, ps, tags)
  ps.zoom = math.max(1, math.min(#state.ZOOMS, ps.zoom + tags.by))
  gui.build(player)
end

function ACTIONS.reseed(player, ps)
  local design = state.current(player)
  if design.start then
    local tiles, added, removed = startarea.count(design.start)
    if tiles + added + removed > 0 then return end -- (the changes were made on this world)
  end
  ps.seed = (ps.seed * 48271 + 12345) % 2147483647
  if design.start then design.start.seed = ps.seed end
  refresh_now(player)
end

function ACTIONS.walk(player, ps)
  if ps.walking then
    player.teleport({0, 0}, game.surfaces.nauvis)
    ps.walking = false
  else
    local surface = game.surfaces[preview.surface_name(player.index)]
    if surface then
      player.teleport({0, 0}, surface)
      ps.walking = true
    end
  end
  gui.build(player)
end

function ACTIONS.section(player, ps, tags)
  ps.section = tags.key
  gui.build(player)
end

--- Adds a copy of tags.template to the list at tags.path.
function ACTIONS.add(player, _, tags)
  local design = state.current(player)
  local list = state.get(design, tags.path)
  if type(list) ~= "table" then
    list = {}
    state.set(design, tags.path, list)
  end
  table.insert(list, util.table.deepcopy(tags.template))
  if state.affects_map(tags.path) then schedule(player, 1) end
  gui.build(player)
end

--- A new key ("ore1", "ore2"...) for one of the planet's own things. Never one that was used before, even by a thing
--- that's been deleted: a recipe that still names the deleted ore must not find the new one in its place.
local function new_key(design, prefix)
  design._keys = design._keys or {}
  local n = math.min(math.max(design._keys[prefix] or 0, highest_key(design, prefix)) + 1, 1000000000)
  design._keys[prefix] = n
  return prefix .. string.format("%d", n)
end

ACTIONS["add-ore"] = function(player, _, tags)
  local design = state.current(player)
  design.ores = design.ores or {}
  local fluid = tags.kind == "fluid"
  local key = new_key(design, fluid and "fluid" or "ore")
  table.insert(design.ores, {key = key, kind = tags.kind, name = fluid and "New fluid" or "New ore",
    base = fluid and "crude-oil" or "iron-ore", tint = {r = 0.75, g = 0.55, b = 1}, mining_time = 1, stack_size = 50})
  -- it generates on the planet straight away (it can be tuned or removed under Resources)
  table.insert(design.resources, {resource = "@ore:" .. key, frequency = 1, size = 1, richness = 1})
  schedule(player, 1)
  gui.build(player)
end

ACTIONS["add-recipe"] = function(player)
  local design = state.current(player)
  design.recipes = design.recipes or {}
  table.insert(design.recipes, {key = new_key(design, "recipe"), name = "New recipe",
    ingredients = {{name = "iron-plate", amount = 1}}, results = {{name = "iron-gear-wheel", amount = 1}},
    category = "crafting", time = 1, only_here = false, enabled = false})
  gui.build(player)
end

ACTIONS["add-technology"] = function(player)
  local design = state.current(player)
  design.technologies = design.technologies or {}
  table.insert(design.technologies, {key = new_key(design, "tech"), name = "New research",
    prerequisites = {"@discovery"}, count = 500, time = 30,
    ingredients = {{name = design.science and "@pack" or "automation-science-pack", amount = 1}},
    infinite = false, effects = {}})
  gui.build(player)
end

ACTIONS["get-code"] = function(player) gui.show_code(player) end
ACTIONS.help = function(player) gui.show_help(player) end

--- "Same as <planet>": that planet's gravity, pressure, magnetic field, solar power, day length (and freezing,
--- lightning).
ACTIONS["physics-preset"] = function(player, _, tags)
  local planet = prototypes.space_location[tags.planet]
  if not planet then return end
  local props = planet.surface_properties or {}
  local function value(name)
    if props[name] then return props[name] end
    local proto = prototypes.surface_property[name]
    return proto and proto.default_value or 0
  end
  local design = state.current(player)
  local ph = design.physics
  ph.gravity = math.floor(value("gravity") * 10 + 0.5) / 10
  ph.pressure = math.floor(value("pressure") + 0.5)
  ph.magnetic_field = math.floor(value("magnetic-field") + 0.5)
  ph.solar_power = math.floor(value("solar-power") + 0.5)
  ph.day_length = math.max(1, math.floor(value("day-night-cycle") / 3600 * 2 + 0.5) / 2)
  ph.freezing = planet.entities_require_heating == true
  ph.lightning = tags.planet == "fulgora"
  gui.build(player)
end

--- "Add the resources of <planet>": the resources that planet generates (those not added yet).
ACTIONS["resource-preset"] = function(player, _, tags)
  local planet = prototypes.space_location[tags.planet]
  local mgs = planet and planet.map_gen_settings
  if not mgs then return end
  local design = state.current(player)
  local have = {}
  for _, res in ipairs(design.resources) do have[res.resource] = true end
  local names = {}
  local settings = mgs.autoplace_settings and mgs.autoplace_settings.entity and mgs.autoplace_settings.entity.settings or {}
  for name in pairs(settings) do names[#names + 1] = name end
  for name in pairs(mgs.autoplace_controls or {}) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local e = prototypes.entity[name]
    if e and e.type == "resource" and e.autoplace_specification and not have[name] then
      have[name] = true
      table.insert(design.resources, {resource = name, frequency = 1, size = 1, richness = 1})
    end
  end
  schedule(player, 1)
  gui.build(player)
end
ACTIONS["share-picture"] = function(player)
  local file, why = share.picture(player)
  player.print(file and {"planet-workshop-designer.picture-saved", file} or why)
end
ACTIONS["test-start"] = function(player) testplay.request(player) end
ACTIONS["test-stop"] = function(player) testplay.stop(player) end
ACTIONS["start-edit"] = function(player) startedit.request(player) end
ACTIONS["start-save"] = function(player) startedit.finish(player, true) end
ACTIONS["start-cancel"] = function(player) startedit.finish(player, false) end
ACTIONS["brush"] = function(player) startedit.give_brush(player) end
ACTIONS["start-clear"] = function(player, ps)
  local design = state.current(player)
  if not design.start then return end
  if ps.confirm_clear and game.tick - ps.confirm_clear <= 600 then
    design.start.palette, design.start.tiles, design.start.add, design.start.remove = {}, {}, {}, {}
    ps.confirm_clear = nil
    schedule(player, 1)
  else
    ps.confirm_clear = game.tick
  end
  gui.build(player)
end
ACTIONS["import-open"] = function(player) gui.show_import(player) end

--- A planet from a code (cleaned by spec.normalize, so every field is there) in the form the designer edits.
function M.editable(p)
  if not p then return nil end
  p.ore_keys, p.recipe_keys, p.tech_keys = nil, nil, nil
  p.enemies = {factions = p.enemies.factions, erm = p.enemies.erm, big_monsters = p.enemies.big_monsters} -- (`kind` and `amount` are only for older versions: share.for_code)
  for _, res in ipairs(p.resources) do
    if res.starting == "yes" then res.starting = true elseif res.starting == "no" then res.starting = false else res.starting = nil end
  end
  return state.tidy(p)
end

--- True if loading `planet` over the design with the same id would lose changes made here.
local function would_lose(design, planet)
  if design._original and not share.changed(design) then return false end -- (as it came: nothing of the player's)
  -- (through a code and back, so both are in the same shape and numbers are rounded the same way)
  local found = codes.read_all(codes.encode({share.for_code(design)}))
  local as_code = found[1] and M.editable(spec.normalize(found[1].planet, {}))
  return not (as_code and share.same_planet(as_code, planet))
end

--- Keeps a changed design beside the planet that takes its place: a copy with its own id (someone else's planet
--- becomes the player's remix, as when it's shared).
local function keep_changed(design, player)
  if share.foreign(design, player) then share.make_remix(design, player) else design.id = state.new_id(player) end
  design._original = nil
  design.name = (design.name or "Planet") .. " (changed)"
  table.insert(storage.designer.designs, design)
  player.print({"planet-workshop-designer.kept-changed", design.name})
end

--- Adds the planets in a code to the designs (a planet with the same id replaces the old one: it's an update; if
--- the old one had changes, it's kept as a copy). Returns how many were added or updated, and the problems.
function M.import(player, text)
  local found, problems = codes.read_all(text)
  local designs, count = storage.designer.designs, 0
  for _, entry in ipairs(found) do
    local planet = M.editable(spec.normalize(entry.planet, problems))
    if planet then
      share.mark_imported(planet)
      for _, name in ipairs(share.missing_mods(planet)) do
        problems[#problems + 1] = {"planet-workshop-problem.needs-mod", planet.name, name}
      end
      local replaced = false
      for i, d in ipairs(designs) do
        if d.id == planet.id then
          designs[i] = planet
          replaced = true
          state.player(player.index).current = i
          if would_lose(d, planet) then keep_changed(d, player) end
          break
        end
      end
      if not replaced then
        table.insert(designs, planet)
        state.player(player.index).current = #designs
      end
      count = count + 1
    end
  end
  return count, problems
end

--- The example planets that come with the mod (to look at, play, or remix).
ACTIONS.examples = function(player)
  local count, problems = M.import(player, EXAMPLES)
  player.print({"planet-workshop-designer.examples-loaded", count})
  for _, problem in ipairs(problems) do player.print(problem) end
  refresh_now(player)
end

ACTIONS["import-do"] = function(player)
  local window = player.gui.screen[gui.IMPORT]
  local text = window and window.code and window.code.text or ""
  local count, problems = M.import(player, text)
  if count > 0 then
    window.destroy()
    player.print({"planet-workshop-designer.imported", count})
    for _, problem in ipairs(problems) do player.print(problem) end
    refresh_now(player)
  else
    gui.show_import(player, problems[1] or {"planet-workshop-designer.import-nothing"})
  end
end

function ACTIONS.close(player, _, tags)
  if player.gui.screen[tags.window] then player.gui.screen[tags.window].destroy() end
end

function ACTIONS.minimize(player, ps)
  ps.minimized = true
  gui.build(player)
end

function ACTIONS.restore(player, ps)
  ps.minimized = false
  gui.build(player)
end

-- Events --------------------------------------------------------------------------------------------------------

local function ours(event)
  local el = event.element
  if not (state.active() and el and el.valid) then return nil end
  local tags = el.tags
  if not tags or not tags.pw then return nil end
  return el, tags, game.get_player(event.player_index)
end

function M.on_gui_click(event)
  local el, tags, player = ours(event)
  if not el then return end
  local action = ACTIONS[tags.pw]
  if action then
    local ps = state.player(player.index)
    if tags.pw ~= "delete" then ps.confirm_delete = nil end
    if tags.pw ~= "start-clear" then ps.confirm_clear = nil end
    action(player, ps, tags)
  end
end

function M.on_gui_value_changed(event)
  local el, tags, player = ours(event)
  if not el then return end
  local value = el.slider_value
  local caption
  if tags.pw == "amount" then
    value = state.AMOUNTS[math.floor(value + 0.5)]
    caption = string.format("%d%%", math.floor(value * 100 + 0.5))
  elseif tags.pw == "number" then
    value = math.floor(value * 10 + 0.5) / 10
    caption = W.unit_caption(tags.unit, value)
  elseif tags.pw == "tint" then
    local design = state.current(player)
    local tint = spec.color(state.get(design, tags.path)) or {r = 1, g = 1, b = 1}
    tint[tags.channel] = math.floor(value + 0.5) / 255
    state.set(design, tags.path, tint)
    if el.parent.pw_value then el.parent.pw_value.caption = tostring(math.floor(value + 0.5)) end
    local holder = el.parent.parent -- the swatch is in the first row of the sliders' block
    local first = holder and holder.children[1]
    if first and first.pw_swatch then first.pw_swatch.caption = W.swatch_text(tint) end
    return
  else
    return
  end
  if el.parent.pw_value then el.parent.pw_value.caption = caption end
  M.set(player, tags.path, value, false)
end

function M.on_gui_selection_state_changed(event)
  local el, tags, player = ours(event)
  if not el then return end
  local ps = state.player(player.index)
  if tags.pw == "pick" then
    M.set(player, tags.path, tags.values[el.selected_index], true)
  elseif tags.pw == "starting" then
    local choice = gui.STARTING[el.selected_index]
    local value = nil
    if choice == "yes" then value = true elseif choice == "no" then value = false end
    M.set(player, tags.path, value, true)
  elseif tags.pw == "ref-source" then
    local i = el.selected_index
    if i == 1 then
      M.set(player, tags.path, W.GAME_DEFAULT[tags.kind], true)
    else
      M.set(player, tags.path, tags.refs[i - 1], true)
    end
  elseif tags.pw == "effect-type" then
    local kind = production.EFFECTS[el.selected_index]
    local effect = {type = kind}
    if kind == "unlock-recipe" or kind == "change-recipe-productivity" then effect.recipe = "@pack" end
    if kind == "change-recipe-productivity" then effect.change = 0.1 elseif kind ~= "unlock-recipe" then effect.modifier = 0.1 end
    M.set(player, tags.path, effect, true)
  elseif tags.pw == "brush-ore" then
    ps.brush = tags.values[el.selected_index]
  elseif tags.pw == "add-faction" then -- (the first item is "Choose...")
    local id = tags.values[el.selected_index - 1]
    local design = state.current(player)
    if id and #design.enemies.factions < factions.MAX then
      table.insert(design.enemies.factions, {id = id, amount = 1})
      schedule(player, 1)
    end
    gui.build(player)
  elseif tags.pw == "test-pick" then
    testplay.options(ps)[tags.key] = tags.values[el.selected_index]
  elseif tags.pw == "select-design" then
    ps.current = el.selected_index
    ps.confirm_delete = nil
    refresh_now(player)
  end
end

function M.on_gui_checked_state_changed(event)
  local el, tags, player = ours(event)
  if not el then return end
  local design = state.current(player)
  if tags.pw == "check" then
    if tags.path == "look.use_tint" then
      design.look.tint = el.state and {r = 1, g = 1, b = 1} or nil
      gui.build(player)
    else
      M.set(player, tags.path, el.state, true)
    end
  elseif tags.pw == "erm" then -- (on unless switched off, so only "off" is kept)
    if el.state then design.enemies.erm = nil else design.enemies.erm = false end
    gui.build(player)
  elseif tags.pw == "big-monsters" then
    design.enemies.big_monsters = el.state or nil
    gui.build(player)
  elseif tags.pw == "territory-unit" then
    enemies.set_unit(design.enemies.factions[tags.index], tags.unit, el.state)
    schedule(player, 1)
    gui.build(player)
  elseif tags.pw == "science-on" then
    if el.state then
      design.science = {name = (design.name or "Planet") .. " science pack", tint = {r = 0.75, g = 0.55, b = 1},
        base = "automation-science-pack", ingredients = {{name = "iron-plate", amount = 1}}, count = 1, time = 5,
        category = "crafting", only_here = true, spoil_minutes = 0}
    else
      design.science = nil
    end
    gui.build(player)
  elseif tags.pw == "start-on" then
    local ps = state.player(player.index)
    if el.state then
      -- back to the changes made before it was switched off, if any; else a fresh one on the preview's world
      local old = ps.start_off and ps.start_off[design.id]
      design.start = old or {seed = ps.seed, radius = 48, palette = {}, tiles = {}, add = {}, remove = {}}
      if old then ps.start_off[design.id] = nil end
    else
      ps.start_off = ps.start_off or {}
      ps.start_off[design.id] = design.start
      design.start = nil
    end
    schedule(player, 1)
    gui.build(player)
  elseif tags.pw == "share-pick" then
    local ps = state.player(player.index)
    ps.share = ps.share or {}
    ps.share[tags.id] = el.state or nil
    gui.show_code(player)
  elseif tags.pw == "test-check" then
    testplay.options(state.player(player.index))[tags.key] = el.state
  elseif tags.pw == "style" then
    local list = state.get(design, tags.path) or {}
    local kept = {}
    for _, s in ipairs(list) do if s ~= tags.style then kept[#kept + 1] = s end end
    if el.state then kept[#kept + 1] = tags.style end
    M.set(player, tags.path, kept, true)
  end
end

function M.on_gui_elem_changed(event)
  local el, tags, player = ours(event)
  if not el then return end
  local value = el.elem_value
  if tags.pw == "elem" then
    if value then M.set(player, tags.path, value, true) else gui.build(player) end
  elseif tags.pw == "ref-elem" then
    if type(value) == "table" then -- a signal: only items and fluids count
      value = (value.type == nil or value.type == "item" or value.type == "fluid") and value.name or nil
    end
    if value then M.set(player, tags.path, value, true) else gui.build(player) end
  elseif tags.pw == "add-resource" and value then
    local design = state.current(player)
    for _, res in ipairs(design.resources) do
      if res.resource == value then return gui.build(player) end
    end
    table.insert(design.resources, {resource = value, frequency = 1, size = 1, richness = 1})
    schedule(player, 1)
    gui.build(player)
  end
end

function M.on_gui_text_changed(event)
  local el, tags, player = ours(event)
  if not el then return end
  if tags.pw == "text" then
    M.set(player, tags.path, el.text, false)
    if tags.path == "name" then gui.name_changed(player, el.text) end
  elseif tags.pw == "num" then
    local n = tonumber(el.text)
    if n then M.set(player, tags.path, n * (tags.scale or 1), false) end
  elseif tags.pw == "temp" then -- a temperature: empty (or just "-") = none
    M.set(player, tags.path, fluids.typed(el.text), false)
  elseif tags.pw == "brush-amount" then
    state.player(player.index).brush_amount = tonumber(el.text) or 1000
  end
end

function M.on_tick()
  if not state.active() then return end
  local function busy(index) return state.player(index).testing or state.player(index).editing end
  for _, index in ipairs(preview.generate_due()) do -- a preview finished: the checks may have changed
    local player = game.get_player(index)
    if player and player.valid and not busy(index) then
      if state.player(index).section == "checks" then gui.build(player) else gui.update_status(player) end
    end
  end
  for _, index in ipairs(preview.take_due()) do
    local player = game.get_player(index)
    if player and player.valid and not busy(index) then
      preview.refresh(player)
      if player.gui.screen[gui.ROOT] and not gui.has_camera(player) then gui.build(player) else gui.update_status(player) end
    end
  end
  for _, index in ipairs(count.on_tick()) do -- "Count enemies" finished
    local player = game.get_player(index)
    if player and player.valid and not busy(index) and player.gui.screen[gui.ROOT] then
      local section = state.player(index).section
      if section == "enemies" or section == "checks" then gui.build(player) else gui.update_status(player) end
    end
  end
  testplay.on_tick()
  startedit.on_tick()
end

--- Esc (or opening something else) on the guide, Share or Import window closes it.
function M.on_gui_closed(event)
  local el = event.element
  if not (el and el.valid and el.get_mod() == script.mod_name) then return end
  if el.name == gui.HELP or el.name == gui.CODE or el.name == gui.IMPORT then el.destroy() end
end

function M.on_player_selected_area(event)
  if state.active() then startedit.on_selected_area(event, false) end
end

function M.on_player_alt_selected_area(event)
  if state.active() then startedit.on_selected_area(event, true) end
end

function M.on_player_died(event)
  if state.active() then testplay.on_player_died(event) end
end

function M.on_player_respawned(event)
  if state.active() then testplay.on_player_respawned(event) end
end

--- A new screen size or UI scale: the window resizes to fit.
function M.on_display_changed(event)
  if not state.active() then return end
  local player = game.get_player(event.player_index)
  local ps = state.player(event.player_index)
  if player and player.gui.screen[gui.ROOT] and not ps.testing and not ps.editing then gui.build(player) end
end

--- After a mod update: every saved design in the shape this version edits (designs from 1.0.x keep their enemies as
--- one `kind`, and a planet ticked in the Share window may go into a code without being opened first).
function M.on_configuration_changed()
  if not storage.designer then return end
  for _, d in ipairs(storage.designer.designs or {}) do state.tidy(d) end
end

function M.on_player_created(event)
  if state.active() then M.setup_player(game.get_player(event.player_index)) end
end

-- For tests: drive the designer the way the window does.
M.remote = {
  start_designer = M.start,
  designer_set = function(player_index, path, value)
    M.set(game.get_player(player_index), path, value, true)
  end,
  designer_do = function(player_index, action, tags)
    local player = game.get_player(player_index)
    ACTIONS[action](player, state.player(player_index), tags or {})
  end,
  designer_import = function(player_index, text)
    local count = M.import(game.get_player(player_index), text)
    refresh_now(game.get_player(player_index))
    return count
  end,
  designer_code = function(player_index)
    return codes.encode({share.for_code(state.current(game.get_player(player_index)))})
  end,
  designer_designs = function() return storage.designer and storage.designer.designs end,
  -- adds a design exactly as given (not tidied), like one saved by an older version
  designer_put_raw = function(design) table.insert(storage.designer.designs, design) end,
  designer_tab = function(player_index, section) -- a section name, or its number in the sidebar
    state.player(player_index).section = type(section) == "number" and gui.SECTIONS[section] or section
    gui.build(game.get_player(player_index))
  end,
  -- runs a GUI handler on a real element, as if the player had used it
  designer_event = function(handler, event) M[handler](event) end,
  designer_player = function(player_index) return storage.designer and storage.designer.players[player_index] end,
  -- another player's view ({current = n, ...}): tests have only one real player
  designer_set_player = function(player_index, values)
    local ps = state.player(player_index)
    for k, v in pairs(values) do ps[k] = v end
  end,
  designer_checks = function(player_index)
    local player = game.get_player(player_index)
    local design, ps = state.current(player)
    return checks.run(design, ps)
  end,
  designer_pending = function(player_index) return preview.pending(player_index) end, -- is the preview still being made?
  designer_settle = function(player_index) -- finish the preview now (generate it and run the safety net)
    local surface = game.surfaces[preview.surface_name(player_index)]
    surface.request_to_generate_chunks({0, 0}, preview.RADIUS)
    surface.force_generate_chunk_requests()
    if storage.designer.settling then storage.designer.settling[player_index] = nil end
    preview.settle(player_index)
    return state.player(player_index).placed
  end,
  designer_preview_now = function(player_index)
    local player = game.get_player(player_index)
    refresh_now(player)
    return preview.surface_name(player_index)
  end,
}

return M
