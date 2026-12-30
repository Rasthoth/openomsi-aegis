-- aegis_kerb.lua - the tyre rubs along the stop's kerb or climbs it, instead of being thrown back by it
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- the game copies OMSI 2 there: a tyre that touches a kerb at a small angle goes back as fast as it came, 16 times a second.
-- we keep the speed towards the kerb small as long as the tyre is at it, then there is nothing left to throw back.
-- who steers at the kerb gets up there, nobody is led along it like on a rail
-- no keys, no picture. crashes and everything away from a kerb stay as they are
-- permissions: vehicle_write, storage
local CFG = {
  ON      = true,
  MAX_KMH = 40, MIN_KMH = 1.0,
  SOFT    = 0.03,     -- m/s, that fast the tyre may still go against the kerb or away from it
  DEEP    = 0.5,      -- and that much more per metre it is over the edge, so it does not creep up the kerb
  SOFTMAX = 0.12,
  CLIMB   = 1.5,      -- degrees, who steers at the kerb more than this wants up there: the tyre climbs it
  TOP     = 0.25,     -- m, higher than this no tyre climbs
  BACK    = 0.05,     -- m/s away from the kerb at the start of a step while it climbs, 0.005 when the tyres slide or the game is slower than its physics
  EDGE    = 0.03,     -- m, we start that much before the tyre touches
  LOW     = 0.045,    -- m, lower is no kerb for the game
  HIGH    = 0.40,
  CRASH   = 1.5,      -- s hands off after a real crash
  STEP    = 1 / 60,   -- s, the game's physics step
  LOG     = 60,       -- lines per session
}
local abs, max, min, sqrt, exp, atan, tan, rad, fmt = math.abs, math.max, math.min, math.sqrt, math.exp, math.atan, math.tan, math.rad, string.format
local S = { front = nil, rear = nil, tyre = {}, lines = 0, look = -9, busy = -9, n = 0, most = 0, dir = {} }

local function call(name, ...)
  local f = omsi
  for k in name:gmatch("[^.]+") do f = type(f) == "table" and f[k] or nil end
  if type(f) ~= "function" then return nil end
  local r = table.pack(pcall(f, ...))
  if r[1] then return table.unpack(r, 2, r.n) end
end
local function note(s)
  if S.lines >= CFG.LOG then return end
  S.lines = S.lines + 1
  call("files.append", "events.txt", fmt("%.1f  %s\n", call("util.now") or 0, s))
end

-- how far to the side the kerb's edge is at this place along the bus, nil when there is none from the tyre's inner side to reach
-- side: 1 right, -1 left
local function edge(f, along, side, reach)
  local bx, by = f.x + f.fx * along, f.y + f.fy * along
  local function z(o) return call("map.ground", bx + f.rx * o * side, by + f.ry * o * side) end
  local w = S.tyre[along] or S.tyre[along > 0 and S.front or S.rear]
  local i, o = w[1], w[2] + reach
  local a, b = z(i), z(o)
  if not (a and b) or b - a < CFG.LOW or b - a > CFG.HIGH then return nil end
  local mid = a + (b - a) / 2
  for _ = 1, 8 do                                                      -- down to 2 mm
    local m = (i + o) / 2
    if (z(m) or a) > mid then o = m else i = m end
  end
  return (i + o) / 2, b - a
end
-- the kerb at an axle: how fast the tyre may go there and how much the bus points at the kerb (tangent)
local function kerb(f, along, side, t)
  local d, high = edge(f, along, side, 0.12)
  local out = S.tyre[along][2]
  if not d or d > out + CFG.EDGE or d < (out + S.tyre[along][1]) / 2 then return nil end      -- its middle is up there already, the game lets go
  local c = S.dir[along]
  if not c or c.side ~= side or t - c.t > 0.1 then                     -- the direction changes slowly
    local a, b = edge(f, along + 0.6, side, 0.3), edge(f, along - 0.6, side, 0.3)
    c = { t = t, side = side, k = a and b and (b - a) / 1.2 or a and (d - a) / 0.6 or b and (b - d) / 0.6 or 0 }
    S.dir[along] = c
  end
  return min(CFG.SOFTMAX, CFG.SOFT + CFG.DEEP * max(0, out - d)), c.k, high, out - d
end
-- the wished side speed of an axle: v is what it has, fwd the speed ahead, ask what the steering wants (tangent)
local function soft(v, lim, k, fwd, ask, high)
  local c, want = v + fwd * k, fwd * (ask + k)                         -- the same, but straight at the kerb
  -- the game only looks at the speed at the start of its step. without any speed towards the kerb it throws nothing back,
  -- and in the rest of the step the tyres roll on to where they point: up the kerb
  if want > fwd * tan(rad(CFG.CLIMB)) and high <= CFG.TOP then
    if c > 0 then S.up = true; return -(((S.pace or 1) > 1.15 or c < want - 0.1) and 0.005 or CFG.BACK) - fwd * k end
    return v
  end
  if c > lim then return lim - fwd * k elseif c < min(-lim, want * 1.1) then return min(-lim, want) - fwd * k end
  return v
end

local function finish()
  if S.n > 0 then note(fmt("%s a kerb, %d corrections, the hardest %.2f m/s at %.0f km/h, %s", S.up and "climbed" or "rubbed along", S.n, S.most, S.kmh or 0, S.at or "?")) end
  S.n, S.most, S.at, S.up = 0, 0, nil, nil
end

local function frame()
  if not CFG.ON or not S.front then return end
  local vx, vy, vz = call("bus.velocity_vector")
  if not vx then S.last = nil; return end
  local v2 = vx * vx + vy * vy
  if v2 > (CFG.MAX_KMH / 3.6) ^ 2 or v2 < (CFG.MIN_KMH / 3.6) ^ 2 then S.last = nil; if S.n > 0 then finish() end return end
  local t = call("util.now")
  local x, y, _, rx, ry, rz, fx, fy, fz, ux, uy, uz = call("body_frame")
  if not x or not t then return end
  local p = S.last
  if p and p.x == x and p.y == y then return end                       -- same physics step as in the last picture
  S.last = { x = x, y = y, fx = fx, fy = fy, fz = fz, rz = rz, t = t }
  if not p or t - p.t > 0.12 or t < (S.crash or -9) + CFG.CRASH then return end
  local fwd = vx * fx + vy * fy
  if fwd <= 0 then return end
  local f = { x = x, y = y, rx = rx, ry = ry, fx = fx, fy = fy }
  -- anything around at all? ten times a second is enough for that
  if t - S.look > 0.1 then
    S.look, S.side = t, nil
    for _, s in ipairs({ 1, -1 }) do
      if edge(f, S.front, s, 0.25) or edge(f, S.rear, s, 0.25) then S.side = s; break end
    end
  end
  local s = S.side
  if not s then if S.n > 0 and t - S.busy > 1 then finish() end return end

  local steps = max(1, math.floor((t - p.t) / CFG.STEP + 0.5))
  S.pace = (S.pace or 1) * 0.95 + steps * 0.05
  if steps > 3 then return end
  local dt = steps * CFG.STEP
  local lat = (vx * rx + vy * ry) * s                                  -- everything towards the kerb is positive from here
  local om = (p.fx * fy - p.fy * fx) / dt                              -- to the left, as the game counts
  local turn = -om * s
  local steer = rad(call("bus.steering_angle") or 0) * s
  local cf, cr = lat + turn * S.front, lat + turn * S.rear
  local hang = 0.26 * exp(-sqrt(v2) / 5)                               -- steeper than this the game drives onto the kerb
  local tf, tr = cf, cr
  local lim, k, h1, o1 = kerb(f, S.front, s, t)
  if lim and abs(steer + atan(k)) < hang then tf = soft(cf, lim, k, fwd, tan(steer), h1) end
  local h2, o2
  lim, k, h2, o2 = kerb(f, S.rear, s, t)
  if lim and abs(k) < hang then tr = soft(cr, lim, k, fwd, 0, h2) end
  if abs(tf - cf) + abs(tr - cr) < 0.01 then return end
  local nturn = (tf - tr) / (S.front - S.rear)
  local nlat = tf - nturn * S.front
  -- the other two turns stay what they were
  local pitch, roll = (fz - p.fz) / dt, -(rz - p.rz) / dt
  local d = (nlat - lat) * s
  if call("bus.set_velocity", { vx + rx * d, vy + ry * d, vz }, { pitch, roll, -nturn * s }) then
    S.n, S.busy, S.kmh = S.n + 1, t, fwd * 3.6
    local a, b = abs(tf - cf), abs(tr - cr)
    if max(a, b) >= S.most then                                        -- where the hardest one was, to look it up on the map
      local front = a >= b
      S.most = max(a, b)
      S.at = fmt("%s tyre %s, kerb %.0f cm high, %.0f cm over its edge, wheel %.0f deg, at %.1f %.1f", front and "front" or "rear", s > 0 and "right" or "left",
        100 * ((front and h1 or h2) or 0), 100 * ((front and o1 or o2) or 0), math.deg(steer), x, y)
    end
  elseif not S.no then S.no = true; note("the game does not let us steer the speed of the bus") end
end

call("on", "frame", frame)
call("on", "vehicle", function() S.last, S.front, S.side = nil, nil, nil end)
call("on", "crash", function() S.crash = call("util.now") end)
call("on", "ai_collision", function() S.crash = call("util.now") end)
call("on", "stop", finish)
call("on", "message", function(_, topic, p)
  if topic ~= "veh_profile" or type(p) ~= "table" then return end
  S.front, S.rear = tonumber(p.axle_f), tonumber(p.axle_r)
  if not (S.front and S.rear) then S.front = nil end
  if not S.front then return end
  local function w(q, i, o)                                            -- inner and outer face of the tyre from the middle
    local a, b = type(q) == "table" and tonumber(q[1]), type(q) == "table" and tonumber(q[2])
    if a and b and b - a > 0.05 and b > 0.7 and b < 1.6 then return { a, b } end
    return { i, o }
  end
  S.tyre = { [S.front] = w(p.tyre_f, 0.90, 1.19), [S.rear] = w(p.tyre_r, 0.60, 1.20) }
  S.dir = {}
end)
