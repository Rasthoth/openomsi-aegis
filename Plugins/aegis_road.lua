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
  TRIES = 3,       -- turning did not help so often: hide it
  AGAIN = 30,      -- s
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
    S.rows[#S.rows + 1] = { ids = { math.tointeger(tonumber(k)), math.tointeger(tonumber(id)) }, x = tonumber(x), y = tonumber(y), cx = tonumber(cx), cy = tonumber(cy), turn = turn == "1", n = 0, at = -99 }
  end
end

-- the object if it stands where the map has it: id, x, y, heading. nothing if its tile is away or we moved it already
local function there(r)
  local function ok(x, y) return x and y and (x - r.x) ^ 2 + (y - r.y) ^ 2 < CFG.SPOT ^ 2 end
  for _, o in ipairs(call("scene.objects", r.x, r.y, 5) or {}) do
    if (o.id == r.ids[1] or o.id == r.ids[2]) and ok(o.x, o.y) then return o.id, o.x, o.y, o.heading end
  end
  for _, id in ipairs(r.ids) do
    local x, y, _, h = call("map.object", id)
    if type(x) == "table" then x, y, h = x.x, x.y, x.heading end
    if ok(x, y) then return id, x, y, h end
  end
end

local function tick()
  local t = call("util.now") or 0
  local i = call("map.info")
  local map = type(i) == "table" and i.path
  if not map then return end
  read(map, t)
  if #S.rows == 0 then return end
  local bx, by = call("body_frame", 0)
  if not bx then return end
  for _, r in ipairs(S.rows) do
    if (r.x - bx) ^ 2 + (r.y - by) ^ 2 > CFG.NEAR ^ 2 then r.n = 0
    elseif t >= r.at then
      local id, x, y, h = there(r)
      if id and h then
        r.n = r.n + 1
        if r.turn and r.n <= CFG.TRIES then
          local a = math.rad(h)
          local c, s = math.cos(a), math.sin(a)
          call("object.place", id, { x = x + 2 * (r.cx * c + r.cy * s), y = y + 2 * (r.cy * c - r.cx * s), heading = (h + 180) % 360 })
          log(string.format("object %d at %.1f %.1f has invisible parts on the road, turned around", id, x, y))
        else
          call("object.hide", id, true)
          r.at = t + CFG.AGAIN
          log(string.format("object %d at %.1f %.1f has invisible parts on the road, hidden", id, x, y))
        end
      end
    end
  end
end

local bad = 0
call("every", 1, function()
  if bad > 5 then return end
  local ok, err = pcall(tick)
  if not ok then bad = bad + 1; log("error: " .. tostring(err)) end
end)
log("ready")
