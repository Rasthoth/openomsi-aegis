-- aegis_road.lua - takes invisible things off the road
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- some houses have forgotten points without any size far away from them. nobody sees them, but a bus crashes into them.
-- the cockpit finds the ones on a road, we turn the house around on its own place, then they are behind it.
-- only in the running game, map files are never touched. no keys, no picture
-- permissions: storage, world_write
local CFG = {
  NEAR  = 350,     -- m, that far ahead of the bus we look after it
  SPOT  = 1.5,     -- m, it still stands where the map has it
  LOOK  = 60,      -- m, it is searched that far around its place, turning moves its origin
}
local S = { rows = {}, read = -99, said = {} }

local function log(s) if omsi.log then omsi.log("[aegis_road] " .. s) end end
local function say(k, s) if not S.said[k] then S.said[k] = true; log(s) end end
local function call(name, ...)
  local f = omsi
  for k in name:gmatch("[^.]+") do f = type(f) == "table" and f[k] or nil end
  if type(f) ~= "function" then say(name, name .. " is missing in this version of the game"); return nil end
  local r = table.pack(pcall(f, ...))
  if r[1] then return table.unpack(r, 2, r.n) end
  say(name, name .. ": " .. tostring(r[2]))
end

-- "<key> <id> <x> <y> <middle x> <middle y> <1 turn, 0 hide>", first line is the map
local function read(map, t)
  if S.map == map and #S.rows > 0 or t - S.read < 10 then return end
  S.read, S.map, S.rows = t, map, {}
  local d = call("files.read", "ghosts.txt")
  if type(d) ~= "string" or d:match("^[^\r\n]*") ~= "AGH1 " .. map then return end
  for k, id, x, y, cx, cy, turn in d:gmatch("\n(%d+) (%d+) (%S+) (%S+) (%S+) (%S+) (%d)") do
    S.rows[#S.rows + 1] = { ids = { math.tointeger(tonumber(k)), math.tointeger(tonumber(id)) }, x = tonumber(x), y = tonumber(y), cx = tonumber(cx), cy = tonumber(cy), turn = turn == "1", n = 0 }
  end
end

-- the object in the list of the game. its numbers can be over 2^53, then the list may give them rounded
local function find(r)
  local l = call("scene.objects", r.x, r.y, CFG.LOOK)
  if type(l) ~= "table" then return end
  for _, o in ipairs(l) do
    local id = tonumber(o.id)
    if id and (id == r.ids[2] or math.abs(id - r.ids[1]) <= 2) then return o end
  end
  local near = {}
  for _, o in ipairs(l) do if o.x and (o.x - r.x) ^ 2 + (o.y - r.y) ^ 2 < 1 then near[#near + 1] = tostring(o.id) end end
  say("find" .. r.ids[1], string.format("object %d is not among the %d around its place, there are: %s", r.ids[1], #l, table.concat(near, " ", 1, math.min(#near, 8))))
  local x, y, _, h = call("map.object", r.ids[2])       -- where the map file has it, it does not show whether turning helped
  if type(x) == "table" then x, y, h = x.x, x.y, x.heading end
  return x and h and { id = r.ids[1], x = x, y = y, heading = h }
end

-- the ways to name it, nobody says which one the game takes: as listed, whole, as text, the number of the map file
local function names(r, o)
  local q, had = {}, {}
  for _, v in ipairs({ o.id, r.ids[1], string.format("%d", r.ids[1]), r.ids[2] }) do
    local k = (math.type(v) or "text") .. " " .. (math.type(v) == "float" and string.format("%.0f", v) or tostring(v))
    if not had[k] then had[k] = true; q[#q + 1] = { v = v, k = k } end
  end
  return q
end

local function look(r)
  local o = find(r)
  if not o or not o.x or not o.heading then return end
  if (o.x - r.x) ^ 2 + (o.y - r.y) ^ 2 > CFG.SPOT ^ 2 then
    if r.try then log(string.format("object %d is turned around now (%s)", r.ids[1], r.try.k)); r.way, r.try, r.n = r.try, nil, 0 end
    return
  end
  if r.hidden then return end
  local q = r.way and { r.way } or names(r, o)
  r.n = r.n + 1
  local w = r.turn and q[r.n]
  if w then
    local a = math.rad(o.heading)
    local c, s = math.cos(a), math.sin(a)
    local back = call("object.place", w.v, { x = o.x + 2 * (r.cx * c + r.cy * s), y = o.y + 2 * (r.cy * c - r.cx * s), heading = (o.heading + 180) % 360 })
    r.try = w
    log(string.format("object %d at %.1f %.1f has invisible parts on the road, turning it (%s): %s", r.ids[1], o.x, o.y, w.k, tostring(back)))
  else
    for _, n in ipairs(names(r, o)) do log(string.format("object %d is still there, hiding it (%s): %s", r.ids[1], n.k, tostring((call("object.hide", n.v, true))))) end
    r.hidden, r.way, r.try = true, nil, nil
  end
end

local function tick()
  local i = call("map.info")
  local map = type(i) == "table" and i.path
  if not map then return end
  read(map, call("util.now") or 0)
  if #S.rows == 0 then return end
  local bx, by = call("body_frame", 0)
  if not bx then return end
  for _, r in ipairs(S.rows) do
    if (r.x - bx) ^ 2 + (r.y - by) ^ 2 < CFG.NEAR ^ 2 then look(r) else r.n, r.try, r.hidden = 0, nil, nil end
  end
end

local bad = 0
call("every", 1, function()
  if bad > 5 then return end
  local ok, err = pcall(tick)
  if not ok then bad = bad + 1; log("error: " .. tostring(err)) end
end)
log("ready")
