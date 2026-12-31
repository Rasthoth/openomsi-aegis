-- aegis_adas2.lua - new driver assist, version with TWO brains: the same fast eyes as aegis_adas1 plus the foresight of the cockpit
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- made by tools/build_adas.py from tools/adas/, edit it there
-- it only decides and tells aegis_adas, which does the sound, the brake and the hud. alone it does nothing
-- the foresight knows the lanes of the map. without it this version does the same as the one with one brain
-- permissions: storage, network_local (this computer only)
local BRAIN = { name = "aegis_adas2", n = 2 }

local abs, atan, cos, floor, huge = math.abs, math.atan, math.cos, math.floor, math.huge
local max, min, pi, rad, sin, sqrt, tan = math.max, math.min, math.pi, math.rad, math.sin, math.sqrt, math.tan
local fmt, concat = string.format, table.concat

local CFG = {
  DT        = 0.05,      -- s between two looks
  RANGE     = 90,        -- m, vehicles and people
  NEAR      = 62,        -- m, solid things
  WIDTH     = 2.55,      -- m, bus body
  MARGIN    = 0.08,      -- m, added on every side
  HORIZON   = 5.0,       -- s, moving things
  SMAX      = 60,        -- m, longest path we look at
  CRAWL     = 1.6,       -- s, in a tight turn at walking speed: sound this long before we touch something that stands
  SLOW      = 25 / 3.6,  -- below this the driver is manoeuvring
  HOLD      = 0.35,      -- s, a level stays at least this long
  SHORT     = 3,         -- m, half length. longer ones dont stay inside their lane in a bend
  OWN_LANE  = 0.5,       -- s, closer than this we dont trust the lane of the other one
  KEEPS     = { 0.4, 0.15, 0.3 },  -- m beside its lane, rad across it, s without a break: it really follows the lane
  BOX_S     = 15,        -- s kept in the black box
  BOX_FILES = 24,        -- oldest one is replaced
  REACT     = 0.9,       -- s, until the driver does something
  SEEN      = 0.4,       -- s, a solid thing must stay in the way this long before we doubt the driver
  LATE      = 0.4,      -- m, he is this much beside the way the road takes after REACT
  PULL_IN   = 45 / 3.6,  -- faster than this nobody pulls into a stop
  STEP_ON   = 0.5,       -- s, that much further somebody walks who goes to the kerb of a stop
  STEP_IN   = 0.5,       -- m/s across our way, faster than this he really walks into the road
  CLOSE     = 0.35,      -- s behind another vehicle, less is far too close
  FAR       = 2.2,       -- s, no sound for a solid thing further away than this
  NARROW    = { 2.2, 5.5, 4, 55 / 3.6 },  -- narrow street: m free on the closer side, m on the other one, s we remember that, m/s where people get no slack any more
  LAST      = 0.95,      -- s, closer than this nobody gets the benefit of the doubt, not even there
  KEY_MARK  = "Ctrl+Shift+F8",
  -- level: 1 light, 2 sound, 3 brake. it is reached when even this is too late: seconds until braking starts, m/s2, seconds to be sure
  LV = { { 1.4, 2.2, 0.20 }, { 1.0, 3.0, 0.12 }, { 0.25, 4.5, 0.08 } },
  AHEAD = { 0.45, 4.0 },   -- the brake for a vehicle that drives in front of us the same way: we are sure of it, so a bit earlier
}

-- the referee of the mixed mode: later and only physics, no thoughts about what the driver wants
local REF = { { 1.1, 2.5 }, { 0.8, 3.4 }, { 0.2, 5.0 } }
-- warning distance of the player: seconds earlier or later for light and sound. the brake keeps its moment
local BASE = { CFG.LV[1][1], CFG.LV[2][1], CFG.FAR }
local function set_shift(s) CFG.LV[1][1], CFG.LV[2][1], CFG.FAR = BASE[1] + s, BASE[2] + s, BASE[3] + s end

local function call(name, ...)
  local f = omsi
  for k in name:gmatch("[^.]+") do f = type(f) == "table" and f[k] or nil end
  if type(f) ~= "function" then return nil end
  local r = table.pack(pcall(f, ...))
  if r[1] then return table.unpack(r, 2, r.n) end
end
-- the game does not know the lever of every bus, some C2 mods have their own
local function indicator()
  local i = call("bus.indicator") or "off"
  if i ~= "off" then return i end
  if (tonumber(call("var", "C2_CP_Blinker_warn")) or 0) >= 0.5 then return "hazard" end
  local p = tonumber(call("var", "C2_CP_Blinkerhebel_pos")) or 0
  return p <= -0.5 and "left" or p >= 0.5 and "right" or "off"
end
local function log(s) call("log", "[" .. BRAIN.name .. "] " .. s) end
local function clamp(v, a, b) return v < a and a or v > b and b or v end
local function wrap(a) return (a + pi) % (2 * pi) - pi end

-- ---- the bus ----
-- all paths live in the bus frame: rear axle at 0,0, x right, y forward, heading clockwise
local BUS = { front = 8.5, rear = -3.5, wb = 5.9, hw = CFG.WIDTH / 2, axle = -2.5, parts = 1, max = rad(42) }
local function use_profile(p)
  local h = type(p) == "table" and p.parts and p.parts[1]
  if not h then return end
  local r = tonumber(p.axle_r) or h.rear + 3.4
  BUS.axle, BUS.wb = r, p.axle_f and p.axle_f - r or 5.9
  BUS.front, BUS.rear = h.front - r, h.rear - r
  local t = p.parts[2]
  BUS.tail = t and { front = t.front, rear = t.rear } or nil
  BUS.file = p.file
end

-- ---- solid things of the map (file made by the cockpit) ----
local PK = {}                                          -- parked cars
local MV = {}                                          -- moving things
local OB = { tiles = {}, kinds = {}, index = {}, near = {}, size = 300, ok = false }

local function ob_open(map)
  OB.ok, OB.map, OB.tiles, OB.kinds, OB.index, OB.near, OB.x, OB.cap = false, map, {}, {}, {}, {}, nil, nil
  PK.live, PK.gone, PK.places, PK.spot, PK.w, PK.first, PK.t = {}, {}, {}, {}, nil, nil, nil
  local t = call("files.read", "obstacles.txt")
  if type(t) ~= "string" or t:sub(1, 5) ~= "AOB2 " then return end
  local size, name = t:match("^AOB2 (%S+) %d+ %d+ ([^\n]*)")
  if name ~= map then return end
  local d = t:find("\nD\n", 1, true)
  if not d then return end
  for line in t:sub(1, d):gmatch("[^\n]+") do
    local c = line:sub(1, 1)
    if c == "K" then OB.kinds[#OB.kinds + 1] = line   -- read when it is needed first
    elseif c == "I" then
      local x, y, a, n, p = line:match("^I (%S+) (%S+) (%d+) (%d+) (%d+)")
      OB.index[x .. "," .. y] = { tonumber(a), tonumber(n), tonumber(p) }
    elseif c == "P" then
      local a, b = line:match("^P (%S+) (%S+)")
      OB.cap, OB.far = tonumber(a), tonumber(b)
    elseif c == "S" then                               -- the order in which the game loaded its first tiles
      PK.first = {}
      for k in line:gmatch("%-?%d+,%-?%d+") do PK.first[#PK.first + 1] = k end
    end
  end
  OB.size, OB.text, OB.data, OB.ok = tonumber(size), t, d + 3, true
end

local function ob_kind(n)
  local k = OB.kinds[n]
  if type(k) == "string" then
    local line, i = k, 0
    k = { s = {} }
    for v in line:gmatch("%S+", 3) do
      i = i + 1
      if i == 2 then k.r = tonumber(v) elseif i == 3 then k.lo = tonumber(v) elseif i == 4 then k.hi = tonumber(v)
      elseif i > 4 then k.s[i - 4] = tonumber(v) end
    end
    OB.kinds[n] = k
  end
  return k
end

local NONE = {}
local function ob_tile(tx, ty)
  local key = tx .. "," .. ty
  local t = OB.tiles[key]
  if t then return t end
  if OB.busy then OB.more = true; return NONE end      -- one new tile per look, so the game never waits for us
  OB.busy = true
  t = {}
  local w = OB.index[key]
  if w then
    local ox, oy = tx * OB.size, ty * OB.size
    for k, id, x, y, z, h, f, key2 in OB.text:sub(OB.data + w[1], OB.data + w[1] + w[2] - 1):gmatch("(%d+) (%d+) (%S+) (%S+) (%S+) (%S+) (%d)[ %d.]- ?(%d*)\n") do
      f = tonumber(f)
      t[#t + 1] = { k = ob_kind(k + 1), id = tonumber(id), x = ox + x, y = oy + y, z = tonumber(z), h = rad(tonumber(h)),
        abs = f & 1 > 0, known = f & 2 > 0, park = f & 4 > 0, key = tonumber(key2) }
    end
  end
  OB.tiles[key], OB.count = t, (OB.count or 0) + 1
  return t
end

-- which parking places have a car. the game does not tell it, but its rule is known: a tile that comes in fills the places
-- whose number is below a chance, and cars above the limit stay hidden until others go. which ones are hidden depends on the
-- order of the tiles, and that we can only guess. so we play it a few times with other orders and believe a car only when
-- it is there every time
local WORLDS = 5
local function park_places(key)
  local q = PK.places[key]
  if q then return q end
  q = {}
  local w = OB.index[key]
  local at = OB.data + w[1]
  local tx, ty = key:match("(%S+),(%S+)")
  for i = 1, w[3] do
    local e = OB.text:find("\n", at, true)
    local x, y, d, k = OB.text:sub(at, e - 1):match("^%d+ %d+ (%S+) (%S+) %S+ %S+ %d (%S+) (%d+)$")
    q[i], at = { tonumber(d), tonumber(k) }, e + 1
    PK.spot[q[i][2]] = { tx * OB.size + x, ty * OB.size + y }
  end
  PK.places[key] = q
  return q
end
local function park_fill(w, key, area_tiles)
  local cap, q = OB.cap, park_places(key)
  if not w.seen[key] then w.seen[key] = true; w.count, w.sum = w.count + 1, w.sum + #q end
  local area = w.sum / w.count * area_tiles
  local chance = (cap == 0 or area == 0) and 1 or cap < 0 and 0 or cap / area
  local t = {}
  for i = 1, #q do
    if q[i][1] < chance then
      local k = q[i][2]
      t[#t + 1] = k
      if cap == 0 or w.n < cap then w.live[k], w.n = true, w.n + 1 else w.held[k] = true end
    end
  end
  w.tiles[key] = t
end
-- the same number between 0 and 1 for a tile in one world
local function park_noise(i, tx, ty)
  local h = (tx * 73856093 ~ ty * 19349663 ~ i * 83492791) * 2654435761 & 0xffffffff
  return (h ~ h >> 15) % 1000 / 1000
end
local function park_step(x, y)
  local s, R, cap = OB.size, OB.far, OB.cap
  local function dist(key)
    local a, b = key:match("(%S+),(%S+)")
    local tx, ty = tonumber(a), tonumber(b)
    return sqrt(max(tx * s - x, 0, x - tx * s - s) ^ 2 + max(ty * s - y, 0, y - ty * s - s) ^ 2), tx, ty
  end
  local near, changed = {}, false
  for ty = floor((y - R) / s), floor((y + R) / s) do
    for tx = floor((x - R) / s), floor((x + R) / s) do
      local key = tx .. "," .. ty
      local d = OB.index[key] and dist(key)
      if d and d <= R then near[#near + 1] = { d, key, tx, ty } end
    end
  end
  if not PK.w then
    PK.w = {}
    for i = 1, WORLDS do
      local w = { tiles = {}, seen = {}, live = {}, held = {}, n = 0, count = 0, sum = 0 }
      PK.w[i] = w
      local q = {}
      for j, key in ipairs(PK.first or {}) do          -- some are placed at the same time, so neighbours may swap
        local _, tx, ty = dist(key)
        if OB.index[key] then q[#q + 1] = { j + (i > 1 and 4 * park_noise(i, tx, ty) or 0), key } end
      end
      table.sort(q, function(a, b) return a[1] < b[1] end)
      for j = 1, #q do park_fill(w, q[j][2], #q) end
    end
    changed = true
  end
  for i = 1, WORLDS do
    local w, q = PK.w[i], {}
    for j = 1, #near do
      local n = near[j]
      if not w.tiles[n[2]] then q[#q + 1] = { n[1] + (i > 1 and (PK.first and 150 or 600) * park_noise(i, n[3], n[4]) or 0), n[2] } end
    end
    table.sort(q, function(a, b) return a[1] < b[1] end)
    for j = 1, #q do park_fill(w, q[j][2], #near); changed = true end
    local gone = false
    for key, t in pairs(w.tiles) do
      if dist(key) > R + s * 1.5 then
        for j = 1, #t do
          if w.live[t[j]] then w.n = w.n - 1 end
          w.live[t[j]], w.held[t[j]], PK.gone[t[j]] = nil, nil, nil
        end
        w.tiles[key], gone, changed = nil, true, true
      end
    end
    if gone and next(w.held) then                      -- room again, the lowest numbers come out
      local h = {}
      for k in pairs(w.held) do h[#h + 1] = k end
      table.sort(h)
      for j = 1, min(#h, cap - w.n) do w.held[h[j]], w.live[h[j]], w.n = nil, true, w.n + 1 end
    end
  end
  if changed then
    PK.live = {}
    for k in pairs(PK.w[1].live) do
      local all = true
      for i = 2, WORLDS do all = all and PK.w[i].live[k] end
      if all then PK.live[k] = true end
    end
    OB.x = nil
  end
end
-- a parked car can drive off long before we get there. it is in the traffic then and waits some seconds right on its place
local function park_watch()
  local c = {}
  for _, t in pairs(PK.w[1].tiles) do
    for i = 1, #t do if not PK.gone[t[i]] then c[#c + 1] = t[i] end end
  end
  if #c == 0 then return end
  for _, q in ipairs(call("traffic.list", 250) or {}) do
    if q.x and q.y and abs(q.speed or 0) < 4 then
      for i = 1, #c do
        local p = PK.spot[c[i]]
        if (q.x - p[1]) ^ 2 + (q.y - p[2]) ^ 2 < 0.36 then PK.gone[c[i]], OB.x = true, nil; break end
      end
    end
  end
end
-- the same from close by
local function park_left(o, x, y)
  for _, q in pairs(MV) do
    if q.kind == "v" and (q.x - x) ^ 2 + (q.y - y) ^ 2 < 1.4 then PK.gone[o.key] = true; return true end
  end
  return PK.gone[o.key]
end

-- lines around the bus in world coordinates
local function ob_near(x, y, z)
  if OB.x and (x - OB.x) ^ 2 + (y - OB.y) ^ 2 < 64 and OB.age < 2 then return end
  OB.x, OB.y, OB.age, OB.busy, OB.more = x, y, 0, false, false
  if (OB.count or 0) > 40 then OB.tiles, OB.count = {}, 0 end
  local n, R, s = {}, CFG.NEAR, OB.size
  for ty = floor((y - R) / s), floor((y + R) / s) do
    for tx = floor((x - R) / s), floor((x + R) / s) do
      local t = ob_tile(tx, ty)
      for i = 1, #t do
        local o = t[i]
        local k = o.k
        local dx, dy = o.x - x, o.y - y
        if dx * dx + dy * dy < (R + k.r) ^ 2 then
          local ox, oy, oz, h, ok = o.x, o.y, o.z, o.h, true
          if o.park and not PK.live[o.key] then ok = false
          elseif o.known then                          -- the game knows the height better
            local a, b, c, d = call("map.object", o.id)
            if a then ox, oy, oz, h = a, b, c, d and rad(d) or h else ok = false end
          elseif not o.abs then ok = false end
          if ok and o.park and park_left(o, ox, oy) then ok = false end
          local hd = OB.held and OB.held[o]          -- it was hit or proved wrong, dont cry again
          if ok and not hd then
            local c, q, g = cos(h), sin(h), k.s
            for j = 1, #g, 4 do
              local ax, ay = ox + g[j] * c + g[j + 1] * q, oy - g[j] * q + g[j + 1] * c
              local bx, by = ox + g[j + 2] * c + g[j + 3] * q, oy - g[j + 2] * q + g[j + 3] * c
              if (ax + bx - 2 * x) ^ 2 + (ay + by - 2 * y) ^ 2 < 4 * (R + 20) ^ 2 then
                n[#n + 1] = { ax, ay, bx, by, o, oz + k.lo, oz + k.hi }
              end
            end
          end
        end
      end
    end
  end
  OB.near = n
  if OB.more then OB.x = nil end
end

-- ---- moving things ----
local AT_STOP = { waiting = true, to_bus = true }
local SKIP = { riding = true, seated = true, boarding = true, leaving = true }

local function track(kind, id, x, y, h, v, t)
  local key = kind .. id
  local o = MV[key]
  if not o or t - o.t > 0.6 or (x - o.x) ^ 2 + (y - o.y) ^ 2 > 25 then
    o = { key = key, id = id, kind = kind, x = x, y = y, h = h or 0, v = v or 0, w = 0, a = 0, vx = 0, vy = 0, t = t, n = 0, lt = t, lv = v or 0, lh = h or 0, lx = x, ly = y }
    MV[key] = o
  end
  local dt = t - o.lt
  if dt >= 0.09 then                                   -- the game moves its traffic in steps, so look at a longer piece
    local f = o.n == 0 and 1 or 0.45
    if v then
      o.a = o.a + (clamp((v - o.lv) / dt, -8, 4) - o.a) * f
      o.w = o.w + (clamp(wrap(h - o.lh) / dt, -1.2, 1.2) - o.w) * f
    end
    o.vx, o.vy = o.vx + ((x - o.lx) / dt - o.vx) * f, o.vy + ((y - o.ly) / dt - o.vy) * f
    o.lt, o.lv, o.lh, o.lx, o.ly, o.n = t, v or 0, h or 0, x, y, o.n + 1
  end
  o.x, o.y, o.v, o.t = x, y, v or sqrt(o.vx ^ 2 + o.vy ^ 2), t
  if h then o.h = h elseif o.v > 0.3 then o.h = atan(o.vx, o.vy) end
  return o
end

-- ---- paths ----
-- steering over the way: hold it, go on turning, straighten, or steer away as hard as is comfortable
local function make_path(k0, rate, goal, v, smax, ds, tail)
  local p = { n = 0, ds = ds, x = {}, y = {}, c = {}, s = {}, h = {}, tx = {}, ty = {}, tc = {}, ts = {} }
  local x, y, h, k, dir = 0, 0, 0, k0, v < 0 and -1 or 1
  local hx, hy, th, tl
  if tail then th, tl = tail.h, tail.l; hx, hy = tail.hx, tail.hy end
  local m = max(1, floor(ds / 0.5 + 0.5))
  local d, dt = ds / m, ds / m / max(0.8, abs(v))
  for i = 0, floor(smax / ds) do
    if i > 0 then
      for _ = 1, m do
        if rate > 0 then k = k < goal and min(goal, k + rate * dt) or max(goal, k - rate * dt) end
        local mid = h + dir * k * d / 2
        x, y, h = x + dir * sin(mid) * d, y + dir * cos(mid) * d, h + dir * k * d
        if tail then
          local nx, ny = x + sin(h) * tail.b, y + cos(h) * tail.b
          th = th + ((nx - hx) * cos(th) - (ny - hy) * sin(th)) / tl
          hx, hy = nx, ny
        end
      end
    end
    local n = i + 1
    p.n, p.x[n], p.y[n], p.c[n], p.s[n], p.h[n] = n, x, y, cos(h), sin(h), h
    if tail then
      local c, s = cos(th), sin(th)
      p.tx[n], p.ty[n], p.tc[n], p.ts[n] = hx - s * tail.fy, hy - c * tail.fy, c, s
    end
  end
  p.tail = tail
  return p
end

-- a path from points given in the bus frame (the road ahead)
local function path_of(pt, ds, smax, tail)
  local p = { n = 0, ds = ds, x = {}, y = {}, c = {}, s = {}, h = {}, tx = {}, ty = {}, tc = {}, ts = {} }
  local i, left, need = 1, 0, 0
  while i < #pt and p.n * ds <= smax do
    local a, b = pt[i], pt[i + 1]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l = sqrt(dx * dx + dy * dy)
    if l > 1e-6 and need <= left + l then
      local u, n = (need - left) / l, p.n + 1
      local h = atan(dx, dy)
      p.n, p.x[n], p.y[n], p.c[n], p.s[n], p.h[n] = n, a[1] + dx * u, a[2] + dy * u, cos(h), sin(h), h
      need = need + ds
    else left, i = left + l, i + 1 end
  end
  return p.n > 3 and p or nil
end

-- does the line a-b touch the box
local function clip(ax, ay, bx, by, x0, x1, y0, y1)
  local dx, dy, t0, t1 = bx - ax, by - ay, 0, 1
  if dx == 0 then if ax < x0 or ax > x1 then return false end
  else
    local a, b = (x0 - ax) / dx, (x1 - ax) / dx
    if a > b then a, b = b, a end
    if a > t0 then t0 = a end
    if b < t1 then t1 = b end
    if t0 > t1 then return false end
  end
  if dy == 0 then return ay >= y0 and ay <= y1 end
  local a, b = (y0 - ay) / dy, (y1 - ay) / dy
  if a > b then a, b = b, a end
  return max(t0, a) <= min(t1, b)
end

-- first line a path touches: way in m and the line
local function first_hit(p, L, skip, lim)
  local hw = BUS.hw + CFG.MARGIN
  local y0, y1 = BUS.rear - CFG.MARGIN, BUS.front + CFG.MARGIN
  local my, r = (y0 + y1) / 2, sqrt(hw * hw + ((y1 - y0) / 2) ^ 2)
  local T = p.tail
  for i = 1, min(p.n, floor((lim or huge) / p.ds) + 1) do
    local X, Y, c, s = p.x[i], p.y[i], p.c[i], p.s[i]
    local cx, cy = X + s * my, Y + c * my
    for j = 1, #L do
      local q = L[j]
      local a, b, R = q[8] - cx, q[9] - cy, q[10] + r
      if a * a + b * b < R * R and not (skip and skip[q[5]]) then
        local ax, ay, bx, by = q[1] - X, q[2] - Y, q[3] - X, q[4] - Y
        if clip(ax * c - ay * s, ax * s + ay * c, bx * c - by * s, bx * s + by * c, -hw, hw, y0, y1) then return (i - 1) * p.ds, q, i, 1 end
      end
      if T then
        X, Y, c, s = p.tx[i], p.ty[i], p.tc[i], p.ts[i]
        a, b = q[8] - X, q[9] - Y
        R = q[10] + T.r
        if a * a + b * b < R * R and not (skip and skip[q[5]]) then
          local ax, ay, bx, by = q[1] - X, q[2] - Y, q[3] - X, q[4] - Y
          if clip(ax * c - ay * s, ax * s + ay * c, bx * c - by * s, bx * s + by * c, -hw, hw, T.rear, T.front) then return (i - 1) * p.ds, q, i, 2 end
        end
        X, Y, c, s = p.x[i], p.y[i], p.c[i], p.s[i]
      end
    end
  end
end

-- a row of barriers, posts or fence parts beside the road: how flat do we meet it (rad), nil if it is a single thing
local function graze(q, L, h)
  local id, far, fx, fy, n, last = q[5].id, 0, 0, 0, 0, nil
  if not id or q[5].park then return nil end
  for j = 1, #L do
    local w = L[j]
    if w[5].id == id and w[5] ~= last then
      last, n = w[5], n + 1
      local dx, dy = w[8] - q[8], w[9] - q[9]
      local d = dx * dx + dy * dy
      if d > far and d < 200 then far, fx, fy = d, dx, dy end
    end
  end
  if n < 4 or far < 16 then return nil end
  local a = abs(wrap(atan(fx, fy) - h))
  return min(a, pi - a)
end

-- smallest gap between the bus and the lines on the way, m
local function clearance(p, L, way)
  local hw, y0, y1, best, side = BUS.hw, BUS.rear, BUS.front, 9, 0
  local my, r = (y0 + y1) / 2, (y1 - y0) / 2 + 2
  for i = 1, min(p.n, floor(way / p.ds) + 1) do
    local X, Y, c, s = p.x[i], p.y[i], p.c[i], p.s[i]
    for j = 1, #L do
      local q = L[j]
      local a, b, R = q[8] - X - s * my, q[9] - Y - c * my, q[10] + r
      if a * a + b * b < R * R then
        for e = 1, 3, 2 do                             -- ends of the line to the box
          local dx, dy = q[e] - X, q[e + 1] - Y
          local x, y = dx * c - dy * s, dx * s + dy * c
          local gx, gy = max(0, abs(x) - hw), max(0, y - y1, y0 - y)
          local g = sqrt(gx * gx + gy * gy)
          if g < best then best, side = g, x < 0 and -1 or 1 end
        end
        local vx, vy = q[3] - q[1], q[4] - q[2]        -- corners of the box to the line
        local n = vx * vx + vy * vy
        for e = -1, 1, 2 do
          for f = 1, 2 do
            local yy = f == 1 and y0 or y1
            local px, py = X + e * hw * c + yy * s, Y - e * hw * s + yy * c
            local u = n > 0 and clamp(((px - q[1]) * vx + (py - q[2]) * vy) / n, 0, 1) or 0
            local dx, dy = px - q[1] - u * vx, py - q[2] - u * vy
            local g = sqrt(dx * dx + dy * dy)
            if g < best then best, side = g, e end
          end
        end
      end
    end
  end
  return best, side
end

-- do two boxes touch (centre, half sizes, forward direction)
local function boxes(ax, ay, aw, al, as, ac, bx, by, bw, bl, bs, bc)
  local dx, dy = bx - ax, by - ay
  local cc, ss = abs(as * bs + ac * bc), abs(ac * bs - as * bc)
  return abs(dx * as + dy * ac) <= al + bl * cc + bw * ss and abs(dx * ac - dy * as) <= aw + bl * ss + bw * cc
    and abs(dx * bs + dy * bc) <= bl + al * cc + aw * ss and abs(dx * bc - dy * bs) <= bw + al * ss + aw * cc
end

-- way of the bus after t seconds when it brakes with a after d seconds. a0: what it does now
local function way(v, a0, d, a, t)
  local t1 = min(t, d)
  if a0 < 0 and v + a0 * t1 < 0 then return v * v / (-2 * a0), 0 end
  local s, u = v * t1 + a0 * t1 * t1 / 2, v + a0 * t1
  if t <= d then return s, u end
  a = max(a, -a0)
  local t2 = t - d
  if u - a * t2 <= 0 then return s + u * u / (2 * a), 0 end
  return s + u * t2 - a * t2 * t2 / 2, u - a * t2
end

local STEP = 0.125
-- time of contact with a moving thing, nil = none
local function meet(p, o, pos, v, a0, d, a, turning)
  local hw, y1 = BUS.hw + CFG.MARGIN, BUS.front + CFG.MARGIN
  local y0 = BUS.rear
  local my, hl = (y0 + y1) / 2, (y1 - y0) / 2
  local R = sqrt(hw * hw + hl * hl) + o.r
  local T = p.tail
  for k = 1, floor(CFG.HORIZON / STEP) do
    local t = k * STEP
    local s, u = way(v, a0, d, a, t)
    local i = floor(s / p.ds + 0.5) + 1
    if i > p.n then return end
    local x, y, hs, hc = pos(o, t)
    if not x then return end
    local bs, bc = p.s[i], p.c[i]
    local cx, cy = p.x[i] + bs * my, p.y[i] + bc * my
    local dx, dy = x - cx, y - cy
    if u > 0.3 and dx * dx + dy * dy < R * R and boxes(cx, cy, hw, hl, bs, bc, x, y, o.hw, o.hl, hs, hc) then
      -- our braking cant help when something drives into our side or back
      if turning or o.v < 0.3 or dx * bs + dy * bc > hl - 2.5 then return t, s end
      return
    end
    if T and u > 0.3 and turning then
      dx, dy = x - p.tx[i], y - p.ty[i]
      if dx * dx + dy * dy < (T.r + o.r) ^ 2 then
        local m = (T.front + T.rear) / 2
        if boxes(p.tx[i] + p.ts[i] * m, p.ty[i] + p.tc[i] * m, hw, (T.front - T.rear) / 2, p.ts[i], p.tc[i], x, y, o.hw, o.hl, hs, hc) then return t, s end
      end
    end
    if u <= 0 then return end                          -- we stand, nothing more to win
  end
end

-- would only our side touch it, not the front? the player can switch off the brake for that
local function flank(p, o, pos, v, a0)
  local hw, y1 = BUS.hw + CFG.MARGIN, BUS.front + CFG.MARGIN
  local my, hl = (BUS.rear + y1) / 2, (y1 - BUS.rear) / 2
  local fw = not o.ped and o.v > 1 and cos(o.lh0) < -0.5 and BUS.hw - 0.2 or BUS.hw   -- an oncoming one at our corner is still beside us
  local fl, T = 0.3 + p.ds / 2, p.tail                     -- we look in steps, it may be one step deep already
  local fy = BUS.front + 0.1 - fl
  for k = 0, 80 do
    local t = k * 0.03
    local s = way(v, a0, 99, 0, t)
    local i = floor(s / p.ds + 0.5) + 1
    if i > p.n then return false end
    local x, y, hs, hc = pos(o, t)
    if not x then return false end
    local bs, bc = p.s[i], p.c[i]
    if boxes(p.x[i] + bs * my, p.y[i] + bc * my, hw, hl, bs, bc, x, y, o.hw, o.hl, hs, hc) then
      return not boxes(p.x[i] + bs * fy, p.y[i] + bc * fy, fw, fl, bs, bc, x, y, o.hw, o.hl, hs, hc)
    end
    if T then
      local m = (T.front + T.rear) / 2
      if boxes(p.tx[i] + p.ts[i] * m, p.ty[i] + p.tc[i] * m, hw, (T.front - T.rear) / 2, p.ts[i], p.tc[i], x, y, o.hw, o.hl, hs, hc) then return true end
    end
  end
  return false
end
-- the same for a solid thing. going back, the rear end is what comes first
local function flank_line(p, i, q, part, dir)
  if part == 2 then return dir > 0 end
  local X, Y, c, s = p.x[i], p.y[i], p.c[i], p.s[i]
  local ax, ay, bx, by = q[1] - X, q[2] - Y, q[3] - X, q[4] - Y
  local y0, y1 = BUS.front - 0.6 - p.ds, BUS.front + CFG.MARGIN
  if dir < 0 then y0, y1 = BUS.rear - CFG.MARGIN, BUS.rear + 0.6 + p.ds end
  local hw = BUS.hw + CFG.MARGIN
  return not clip(ax * c - ay * s, ax * s + ay * c, bx * c - by * s, bx * s + by * c, -hw, hw, y0, y1)
end

-- we touch it right now
local function touches(p, o)
  local T, my = p.tail, (BUS.front + BUS.rear) / 2
  if boxes(p.s[1] * my, p.c[1] * my, BUS.hw, (BUS.front - BUS.rear) / 2, p.s[1], p.c[1], o.lx0, o.ly0, o.hw, o.hl, o.s, o.c) then return true end
  local m = T and (T.front + T.rear) / 2
  return T and boxes(p.tx[1] + p.ts[1] * m, p.ty[1] + p.tc[1] * m, BUS.hw, (T.front - T.rear) / 2, p.ts[1], p.tc[1], o.lx0, o.ly0, o.hw, o.hl, o.s, o.c) or false
end

-- where a thing will be: straight on, or on its present curve
local function run(o, t)
  if o.v <= 0.05 then return 0 end
  if o.a < -0.4 then local e = min(t, -o.v / o.a); return o.v * e + o.a * e * e / 2 end
  local e = min(t, 2)
  return o.v * t + clamp(o.a, 0, 1.5) * (e * e / 2 + e * (t - e))
end
local function straight(o, t)
  local s = run(o, t)
  return o.lx0 + o.s * s, o.ly0 + o.c * s, o.s, o.c
end
local function curved(o, t)
  local s, k = run(o, t), o.w / max(o.v, 1)
  if abs(k) < 1e-3 then return straight(o, t) end
  local h = o.lh0 + clamp(k * s, -2, 2)
  local g = (o.lh0 + h) / 2
  return o.lx0 + sin(g) * s, o.ly0 + cos(g) * s, sin(h), cos(h)
end

-- it comes towards us and keeps its place beside our way, as on every road with a bend
local function beside(p, o)
  if cos(o.lh0) > -0.5 then return nil end
  local best, at = huge, 1
  for i = 1, p.n do
    local d = (p.x[i] - o.lx0) ^ 2 + (p.y[i] - o.ly0) ^ 2
    if d < best then best, at = d, i end
  end
  local h = p.h[at]
  local e = wrap(o.lh0 - h - pi)
  if abs(e) > 0.35 then return nil end
  local q0 = (p.x[at] - o.lx0) * sin(h) + (p.y[at] - o.ly0) * cos(h)      -- it is before or behind that place
  local lat = (o.lx0 - p.x[at]) * cos(h) - (o.ly0 - p.y[at]) * sin(h)
  return function(q, t)
    local w = run(q, t)
    local f = at - (w + (at == p.n and q0 or 0)) / p.ds
    local i = max(1, floor(f))
    if f > p.n then return straight(q, t) end
    local l = lat - clamp(sin(e) * min(w, 0.8 * q.v), -1.2, 1.2)
    local back = f < 1 and (f - 1) * p.ds or 0
    return p.x[i] + p.c[i] * l + p.s[i] * back, p.y[i] - p.s[i] * l + p.c[i] * back, p.s[i], p.c[i]
  end, e, abs(lat)
end

-- ---- one look ----
local ST = { t = 0, lvl = 0, since = {}, hold = 0, rate = 0, gap = 9, ring = {}, rn = 0, log = {}, ms = 0, msmax = 0, looks = 0 }
local FS = nil                                         -- foresight, only in the version with two brains

-- how much room is there left and right of the bus: the closest thing of the last seconds counts
local ROOM = { { g = 99, t = -99 }, { g = 99, t = -99 } }
local function room(x, g, t)
  local q = ROOM[x < 0 and 1 or 2]
  if g <= q.g or t < q.t or t - q.t > CFG.NARROW[3] then q.g, q.t = g, t end
end
local function free_side(t)
  local l, r = ROOM[1], ROOM[2]
  l, r = t - l.t > CFG.NARROW[3] and 99 or l.g, t - r.t > CFG.NARROW[3] and 99 or r.g
  return min(l, r), max(l, r)
end

-- how far beside our way is a place
local function side_of(p, x, y)
  local best, at = huge, 1
  for i = 1, p.n do
    local d = (p.x[i] - x) ^ 2 + (p.y[i] - y) ^ 2
    if d < best then best, at = d, i end
  end
  return (x - p.x[at]) * p.c[at] - (y - p.y[at]) * p.s[at]
end
-- does what we would touch get less and less. q remembers how much it was a moment ago
local function solving(q, shift)
  q.was = q.was and q.was + (shift - q.was) * 0.15 or shift
  return shift < 0.15 or q.was - shift > 0.06
end

local function look(e)
  local v, dir = e.v, e.v < 0 and -1 or 1
  local sp = abs(v)
  local out = { lvl = 0, gap = 9, side = 0 }
  if sp < 0.4 then return out end
  -- into the bus frame
  local ax, ay = e.x + e.fx * BUS.axle, e.y + e.fy * BUS.axle
  local n = sqrt(e.fx ^ 2 + e.fy ^ 2)
  local S, Co = e.fx / n, e.fy / n
  local head = atan(S, Co)
  local function to(x, y) x, y = x - ax, y - ay; return x * Co - y * S, x * S + y * Co end
  local tail
  if e.tail and BUS.tail then
    local q, B = e.tail, BUS.tail
    local b = BUS.rear - 0.45                          -- joint
    local th = wrap(atan(q.fx, q.fy) - head)
    local ox, oy = to(q.x, q.y)
    local fy = (0 - ox) * sin(th) + (b - oy) * cos(th)     -- joint seen from the rear part
    local r = max(abs(B.front), abs(B.rear)) + 1.5
    tail = { h = th, b = b, hx = 0, hy = b, fy = fy, l = max(3, fy - (B.rear + 3.2)), front = B.front, rear = B.rear - CFG.MARGIN, r = r }
  end
  local kmax = tan(BUS.max) / BUS.wb
  local function curve(d) return clamp(tan(clamp(d, -1.2, 1.2)) / BUS.wb, -kmax, kmax) end
  local k0 = curve(e.steer)
  local helped = ST.helped and e.t < ST.helped           -- we brake ourselves right now, that says nothing about the driver
  local a0 = helped and 0 or clamp(e.a, -7, 1)
  local aw = helped and 0 or clamp(e.aw or e.a, -7, 1)    -- the same for light and sound, see the taps in sense
  local smax = min(CFG.SMAX, sp * 1.7 + sp * sp / 4 + 3)
  local ds = max(0.25, smax / 45)
  local grate = max(0.05, abs(e.rate)) * (1 / BUS.wb) * (1 + (k0 * BUS.wb) ^ 2)
  local turning = abs(k0) > 0.02
  local hold = make_path(k0, 0, k0, v, smax, ds, tail)
  local on = abs(e.rate) > 0.04 and make_path(k0, grate, curve(e.steer + clamp(e.rate * 0.7, -0.5, 0.5)), v, smax, ds, tail) or hold
  local back = abs(e.steer) > 0.008 and make_path(k0, 0.35 / BUS.wb, 0, v, smax, ds, tail) or hold
  local road = FS and FS.road and FS.road(to, ds, smax, tail, dir)
  local lv, why, ref = 0, nil, 0
  local g1, g2 = free_side(e.t)
  local narrow = v > 0 and g1 < CFG.NARROW[1] and g2 < CFG.NARROW[2]
  ST.narrow = narrow
  local function stop_at(L) local s = way(sp, L == CFG.LV[3] and a0 or aw, L[1], L[2], 60); return s + 0.25 end
  local own = a0 < -0.8 and sp * sp / (-2 * a0) + 0.4 or huge   -- the driver stops by himself after this

  -- solid things
  if OB.ok then
    local L, lim = {}, smax + 14
    for i = 1, #OB.near do
      local q = OB.near[i]
      local mx, my = (q[1] + q[3]) / 2, (q[2] + q[4]) / 2
      local cx, cy = to(mx, my)
      local r = sqrt((q[3] - q[1]) ^ 2 + (q[4] - q[2]) ^ 2) / 2
      if cx * cx + cy * cy < (lim + r) ^ 2 and cy * dir > -20 then
        local zr = e.z + e.fz * cy                      -- height of the road there
        if q[6] < zr + 3.0 and q[7] > zr + 0.4 then
          local x0, y0 = to(q[1], q[2])
          local x1, y1 = to(q[3], q[4])
          L[#L + 1] = { x0, y0, x1, y1, q[5], 0, 0, cx, cy, r }
        end
      end
    end
    if v > 0 and abs(e.steer) < 0.35 then
      for i = 1, #L do
        local q = L[i]
        if q[9] > BUS.rear and q[9] < BUS.front + 8 and q[1] * q[3] > 0 then
          local g = min(abs(q[1]), abs(q[3])) - BUS.hw
          if g > 0 then room(q[1], g, e.t) end
        end
      end
    end
    -- what we already touch is either no real obstacle or too late
    local skip = {}
    for _ = 1, 6 do local s0, q = first_hit(hold, L, skip, 0); if not s0 then break end; skip[q[5]] = true end
    local s1, q1, i1, part = first_hit(hold, L, skip)
    if s1 then
      if s1 > 0 and i1 > 1 then s1 = s1 - ds / 2 end
      local lvl, raw = 0, 0
      for i = 1, 3 do if stop_at(CFG.LV[i]) + (i == 3 and 0.8 or 0) >= s1 then lvl = i end end
      if own + 1 < s1 then lvl = 0 end
      raw = lvl
      -- how long is this thing in the way already, and does the driver do nothing about it
      local seen = ST.seen
      if not seen or seen.o ~= q1[5] or e.t - seen.t > 0.25 then seen = { o = q1[5], from = e.t }; ST.seen = seen end
      seen.t = e.t
      local steady = e.t - seen.from >= CFG.SEEN and abs(e.rate) < 0.06
      local shift = 0.5                                  -- m to the side that would be enough
      local leaving = false                              -- the wheel moves away from it right now
      if part == 1 then
        local n = min(i1 + floor(BUS.front / ds), hold.n)
        local lat = (q1[8] - hold.x[n]) * hold.c[n] - (q1[9] - hold.y[n]) * hold.s[n]
        shift = clamp(BUS.hw + CFG.MARGIN + q1[10] - abs(lat), 0.1, 2)
        leaving = e.rate * (lat < 0 and -1 or 1) * dir < -0.02
      end
      local solved = part == 1 and solving(seen, shift)
      local dodge = 2 * sqrt(shift / 1.5)                -- s for it without throwing people around
      local clear = road and road.n * ds > s1 + 1 and FS.near and first_hit(road, L, skip) == nil and not FS.off(road, hold, s1)
      if clear and steady then                           -- by now he should have turned with the road
        local n = min(road.n, hold.n, floor(sp * CFG.REACT / ds) + 1)
        if abs((road.x[n] - hold.x[n]) * hold.c[n] - (road.y[n] - hold.y[n]) * hold.s[n]) > CFG.LATE then clear = false end
      end
      -- a row along the road in an s bend: the wheel says little there, the road says more
      if not clear and road and road.n * ds > s1 + 1 and s1 > 1.2 * sp and first_hit(road, L, skip) == nil and (graze(q1, L, hold.h[i1]) or 9) < 0.5 then clear = true end
      local asleep = steady and not clear and s1 < sp * min(CFG.FAR, CFG.REACT + dodge)
      if lvl >= 2 then
        local slow = sp < CFG.SLOW
        local hits = function(p) return p == hold or first_hit(p, L, skip) ~= nil end
        -- can the driver still steer around it. once he is past it he straightens, what comes far behind it does not count
        local function away(delay, lat, rate)
          local lim_k = min(kmax, lat / max(1, sp * sp))
          for j = 1, slow and 2 or 5 do                -- all the way, half of it, or only straight on
            local g = (j == 1 and -1 or j == 2 and 1 or j == 3 and -0.5 or j == 4 and 0.5 or 0) * lim_k
            if first_hit(make_path(k0, rate / BUS.wb, g, v, max(4, min(smax, s1 + 8)), ds, tail), L, skip, not slow and s1 + max(2, 0.35 * sp) or nil) == nil then return true end
          end
          return false
        end
        local full = clamp(0.3 * sp + sp * sp / 12 + 0.5, 1.1 * sp, 1.65 * sp)     -- he does nothing: from here a full brake just stops us
        if lvl == 3 and (not hits(on) or s1 > max(1.4 * sp, full) or not (asleep and s1 < full) and away(0, 3.5, 0.8)) then lvl = 2 end
        -- he turns away in the last moment: give him the time a harder brake still leaves
        if lvl == 3 and leaving and s1 > 0.15 * sp + sp * sp / 12 + 0.4 and away(0, 3.5, 0.8) then lvl = 2 end
        if lvl == 2 and not (hits(on) and s1 < CFG.FAR * sp and (asleep or slow and s1 < 1.2 * sp + sp * sp / 6 + 0.3 or s1 < 0.9 * sp or not away(0, 2.5, 0.7))) then lvl = 1 end
        -- narrow street: posts and parked cars stand close to every bend. he is getting free of it already, so the sound
        -- waits until shortly before the brake would come
        if lvl == 2 and narrow and solved and s1 > full + (0.35 + CFG.FAR - BASE[3]) * sp and away(0, 2, 0.6) then lvl = 1 end
      end
      if lvl == 1 and sp > CFG.SLOW then lvl = 0 end          -- a wall behind the next bend is normal
      if lvl >= 1 and lvl < 3 and clear then lvl = lvl - 1 end
      if helped and raw >= 1 and lvl == 0 and (on == hold or first_hit(on, L, skip)) then lvl = 1 end   -- keep the brake until the way is free
      if BRAIN.ref and own + 1 >= s1 and (on == hold or first_hit(on, L, skip)) then
        for i = 1, 3 do if stop_at(REF[i]) >= s1 then ref = i end end
        if ref > 1 and (s1 > 2.2 * sp or e.t - seen.from < CFG.SEEN) then ref = 1 end
      end
      if ST.flank and max(lvl, ref) == 3 and flank_line(hold, i1, q1, part, dir) then lvl, ref = min(lvl, 2), min(ref, 2) end
      if lvl > lv then
        lv = lvl
        why = { need = sp * sp / (2 * max(0.3, s1 - 0.7)), kind = q1[5].park and "parked" or "solid", id = q1[5].id, o = q1[5], d = s1, t = s1 / sp, side = q1[8] < 0 and -1 or 1, part = part }
      end
    end
    if sp < CFG.SLOW then out.gap, out.side = clearance(hold, L, min(smax, 2 + sp * 1.5)) end
  end

  -- moving things. free: the lanes say for sure that this one misses us
  local free = {}
  if v > 0 then
    for i = 1, #e.list do
      local o = e.list[i]
      local x, y = to(o.bx, o.by)
      o.lx0, o.ly0, o.lh0 = x, y, wrap(o.h - head)
      o.s, o.c = sin(o.lh0), cos(o.lh0)
      if y > ((o.v < 0.3 or turning and (o.ped or o.v < sp + 2)) and BUS.rear or -4) and x * x + y * y < CFG.RANGE ^ 2 and abs(o.z - e.z - e.fz * y) < 3.5 then
        if not o.ped and o.v > 1 and o.c < -0.9 and y > BUS.rear and y < BUS.front + 3 and abs(e.steer) < 0.35 then
          local g = abs(x) - BUS.hw - o.hw
          if g > -0.1 then room(x, max(0, g), e.t) end     -- one of these just passed us
        end
        local lane = FS and FS.lane and FS.lane(o, to, head)
        local ahead = not o.ped and o.v > 1.5 and o.v < sp and y > BUS.front and abs(o.lh0) < 0.5
        local function lvl_on(p, pos)
          if not meet(p, o, pos, sp, max(a0, aw), 99, 0, turning) then return 0 end
          local r, t0, s0 = 0, nil, nil
          for j = 1, 3 do
            local q = j == 3 and ahead and CFG.AHEAD or CFG.LV[j]
            local t, s = meet(p, o, pos, sp, j == 3 and a0 or aw, q[1], q[2], turning)
            if not t then break end
            r, t0, s0 = j, t, s
          end
          return r, t0, s0
        end
        local a, t, s = lvl_on(hold, straight)
        local ref0 = ref
        if BRAIN.ref and a > 0 and ref < 3 then
          for j = 3, ref + 1, -1 do
            if meet(hold, o, straight, sp, a0, REF[j][1], REF[j][2], turning) and (abs(o.w) <= 0.03 or meet(hold, o, curved, sp, a0, REF[j][1], REF[j][2], turning)) then ref = j; break end
          end
        end
        local b, t2, s2 = a, t, s
        if abs(o.w) > 0.03 and o.v > 0.5 then b, t2, s2 = lvl_on(hold, curved) end
        local lvl = min(a, b)
        if lvl > 0 then
          local pos = beside(hold, o)
          if pos then lvl = min(lvl, (lvl_on(hold, pos))) end
        end
        if lvl == 0 and max(a, b) > 1 and (t or t2) < 1.5 then lvl, t, s = 1, t or t2, s or s2 end
        if lvl == 2 and o.ped and o.v < 0.4 and sp > CFG.SLOW and t > 1.5 then lvl = 1 end   -- stands there, we have time
        -- the driver may be about to end the turn or to go on with it
        if lvl >= 2 and hold ~= back and min(lvl_on(back, straight), (lvl_on(back, curved))) < 2 and (abs(e.steer) < 0.06 or lvl_on(on, straight) < 2) then lvl = 1 end
        if lvl >= 2 and o.ped and hold ~= on and lvl_on(on, straight) < 2 then lvl = 1 end
        -- in a bend our nose points at the pavement. when the way is free once the wheel goes back, a sound does until it gets close
        if lvl == 3 and o.ped and t > 1.1 and abs(e.steer) > 0.06 and hold ~= back and min(lvl_on(back, straight), (lvl_on(back, curved))) < 3 then lvl = 2 end
        -- end of a turn: a car waits there facing us and the driver already takes the wheel back. same thing, the brake waits
        if lvl == 3 and not o.ped and t > 1.1 and cos(o.lh0) < -0.5 and e.steer * e.rate < 0 and abs(e.rate) > 0.02 and hold ~= back and max(lvl_on(back, straight), (lvl_on(back, curved))) == 0 then lvl = 2 end
        -- people stand at the kerb of a stop and we pull in: the driver straightens at the last moment, so only when that is too late
        if lvl >= 2 and o.ped and AT_STOP[o.state or ""] and o.v < 0.6 and sp < CFG.PULL_IN and abs(e.steer) > 0.017 then
          local side = min(kmax, 3 / max(1, sp * sp))
          for sgn = -1, 1, 2 do
            if lvl >= 2 and not meet(make_path(k0, 1.2 / BUS.wb, sgn * side, v, smax, ds, tail), o, straight, sp, a0, 99, 0, turning) then lvl = 1 end
          end
        end
        -- he walks along the kerb to his stop and will wait there. no brake as long as we only hit him when he walks on and on
        if lvl == 3 and o.ped and o.state == "to_bus" and sp < CFG.PULL_IN and abs(o.v * o.s) < CFG.STEP_IN then
          if lvl_on(hold, function(q, u) return straight(q, min(u, CFG.STEP_ON)) end) < 3 then lvl = 2 end
        end
        if lane then
          -- every way it could take. all clear: take the warning back. all of them end in us: warn earlier
          local lo, hi, t3, s3 = 9, 0, nil, nil
          for j = 1, #lane do
            local c, tc, sc = lvl_on(hold, lane[j])
            local d = c
            if road then d, tc, sc = lvl_on(road, lane[j]) end
            lo, hi = min(lo, c, d), max(hi, c, d)
            if tc and (not t3 or tc < t3) then t3, s3 = tc, sc end
          end
          -- it comes towards us in its own lane, or drives beside us and turns with us. the last half second belongs to the eyes
          if lvl == 3 and hi == 0 and (t or 9) > CFG.OWN_LANE and FS.sure(o) and (cos(o.lh0) < -0.5 or cos(o.lh0) > 0.5 and y - o.hl < BUS.front and abs(x) > BUS.hw + o.hw) then lvl = 2 end
          -- both in the same bend: the eyes always see it a bit too straight. it follows its lane exactly and the lane misses us
          if lvl == 3 and hi == 0 and turning and cos(o.lh0) < -0.5 and FS.keeps(o) and not touches(hold, o) then lvl = 2 end
          if lvl < 3 then
            if hi == 0 and lvl > 0 then lvl = FS.sure(o) and 0 or 1
            elseif lo > lvl and t3 then lvl, t, s = t3 < 2.5 and min(lo, 2) or 1, t3, s3 end   -- the brake needs the eyes too
            if hi == 0 and lvl == 0 and FS.sure(o) then free[#free + 1] = o.id end
          end
        elseif road and lvl == 2 and (not o.ped or t > 1.5) and road.n * ds > (s or 0) + 2 and lvl_on(road, straight) == 0 and lvl_on(road, curved) == 0 then lvl = 1 end
        -- narrow street: everything is close there and only the wheel is not turned yet. the brake waits, but never longer than LAST
        local over = o.ped and narrow and y > BUS.front and clamp(BUS.hw + o.hw - abs(side_of(hold, x, y)), 0.1, 2)
        local solved = over and solving(o, over)
        if lvl >= 2 and g1 < CFG.NARROW[1] then
          local left = meet(hold, o, straight, sp, 0, 99, 0, turning) or meet(hold, o, curved, sp, 0, 99, 0, turning)
          if not left or left < CFG.LAST then                     -- too late to wait for anybody
          elseif road and not o.ped and o.c < -0.5 and o.v > 1 and o.hl < CFG.SHORT and abs(e.steer) < 0.2 then
            -- it comes towards us beside the way our lane takes. only with the lanes, without them this is a guess
            local pos, off, lat = beside(road, o)
            if lat then o.lat = (o.lat or lat) + (lat - (o.lat or lat)) * 0.2 end
            local n = min(road.n, hold.n, floor(sp * CFG.REACT / ds) + 1)  -- and we are not the one who leaves the way
            local we = abs((road.x[n] - hold.x[n]) * hold.c[n] - (road.y[n] - hold.y[n]) * hold.s[n])
            local was = o.we or we
            o.we = was + (we - was) * 0.2
            -- little to steer for him and it does not get more
            local ours = we < 0.5 and we - was < 0.08 and 2 * we / max(9, (sp * CFG.REACT) ^ 2) < 0.012
            if pos and ours and o.lat - lat < 0.12 and abs(off) < 0.12 and (narrow or lat - BUS.hw - o.hw < 1.5) and lvl_on(road, pos) == 0 then lvl = left > 1.7 and 1 or 2 end
          elseif o.ped and narrow and sp < CFG.NARROW[4] and abs(o.v * o.s) < 0.3 then
            -- somebody at the edge who does not step in
            if lvl == 3 and left > 1.2 and road and lvl_on(road, straight) == 0 and lvl_on(road, curved) == 0 then lvl = 2 end
            -- we would only brush him: the brake waits as long as a full one still stops us before he is reached
            if lvl == 3 and over and over < 0.45 and left > 0.3 + sp / 12 + 0.6 / sp then lvl = 2 end
            if lvl == 2 and solved and left > 0.75 + sp / 9 + CFG.LV[2][1] - BASE[2] then
              for sgn = -1, 1, 2 do
                if not meet(make_path(k0, 0.6 / BUS.wb, sgn * min(kmax, 2 / max(1, sp * sp)), v, smax, ds, tail), o, straight, sp, 0, 99, 0, turning) then lvl = 1 end
              end
            end
          end
        end
        if helped and lvl == 0 and min(a, b) > 0 then lvl = 1 end
        -- it drives in front of us, much too close: say it, and dont let go of the brake there
        if not o.ped and y > BUS.front and abs(o.lh0) < 0.5 and sp > 2.5 and o.v < sp + 1 then
          local gap = y - o.hl - BUS.front
          local n = min(hold.n, floor(max(0, gap) / ds) + 1)
          local beside = abs((x - hold.x[n]) * hold.c[n] - (y - o.hl - BUS.front - hold.y[n]) * hold.s[n])
          if gap < sp and beside < BUS.hw + o.hw - 0.3 then
            if helped and gap < 0.8 * sp and o.v < sp + 0.3 then lvl = max(lvl, 1) end
            if sp > 7 and gap < CFG.CLOSE * sp then
              o.close = o.close or e.t
              if lvl < 2 and e.t - o.close > 1 then lvl, t, s = 2, gap / sp, max(0, gap) end
            else o.close = nil end
          else o.close = nil end
        end
        if sp < 1.4 and not o.ped then
          local all = lvl
          lvl = min(lvl, 1)                                       -- we crawl, it drives past
          -- it stands there and our side or tail swings into it, slow but sure. what we touch already is too late, let him get free
          if o.v < 0.15 and turning and all >= 1 and not touches(hold, o) then
            local k, q = lvl_on(on, straight)
            if k >= 1 and t and q then
              local c = max(t, q)
              if c < 0.45 then lvl = 3 elseif c < CFG.CRAWL then lvl = 2 end
            end
          end
        end
        if ST.flank and max(lvl, ref0 < 3 and ref or 0) == 3 and flank(hold, o, straight, sp, a0) and flank(hold, o, curved, sp, a0) then
          lvl = min(lvl, 2)                                       -- only beside us and the player wants just the sound there
          if ref0 < 3 then ref = min(ref, 2) end
        end
        if lvl > lv or (lvl == lv and lvl > 0 and (t or 9) < why.t) then
          lv = lvl
          local need = 3
          while lvl == 3 and need < 8 and meet(hold, o, straight, sp, a0, 0.15, need, turning) do need = need + 1.25 end
          why = { need = need, kind = o.ped and "person" or "vehicle", id = o.id, o = o.key, d = s or 0, t = t or 9, side = x < 0 and -1 or 1, risk = FS and FS.risk and FS.risk(o) }
        end
      end
    end
  end
  out.lvl, out.why, out.ref, out.free = lv, why, ref, free
  return out
end

-- a level must be seen for a moment, then it stays for a moment
local function settle(o, t)
  for i = 1, 3 do
    if o.lvl >= i then ST.since[i] = ST.since[i] or t else ST.since[i] = nil end
  end
  local l = 0
  for i = 1, 3 do
    if ST.since[i] and t - ST.since[i] >= CFG.LV[i][3] - (o.why and o.why.risk and 0.06 or 0) - 1e-6 then l = i end
  end
  if l >= ST.lvl then
    if l > 0 then ST.hold = t + CFG.HOLD end
    if l > ST.lvl then ST.why = o.why end
    ST.lvl = l
  elseif t > ST.hold then ST.lvl, ST.hold = l, t + CFG.HOLD end
  if ST.lvl > 0 and o.why and o.lvl >= ST.lvl then ST.why = o.why end
end

-- ---- second brain ----
-- the cockpit tells for every vehicle and for us where the lanes go. it can take back a warning or give it earlier,
-- an emergency (level 3) seen by the eyes always stays
FS = { t = -9, lanes = {}, seq = 0, port = 19870 }

function FS.send(e, map)
  local v = {}
  for i = 1, #e.list do
    local o = e.list[i]
    if not o.ped and #v < 60 then v[#v + 1] = fmt('[%d,%.1f,%.1f,%.1f,%.1f,"%s"]', o.id, o.bx, o.by, o.h * 57.29578, o.v, o.ind or "") end
  end
  FS.seq = FS.seq + 1
  call("send", FS.port, fmt('{"v":1,"src":"fs","seq":%d,"t":"snap","tm":%.2f,"x":%.2f,"y":%.2f,"h":%.2f,"spd":%.2f,"ind":"%s","veh":[%s]}',
    FS.seq, e.t, e.x + e.fx * BUS.axle, e.y + e.fy * BUS.axle, atan(e.fx, e.fy) * 57.29578, e.v, e.ind or "", concat(v, ",")))
end

-- text: "H <time>", then "R x y x y ..." our way and "L <id> x y ..." one possible way of a vehicle.
-- "T x y kind ..." the traffic lights on our way, kind 2 is a helper that is never red
function FS.hear(s, now)
  if type(s) ~= "string" then return end
  -- the cockpit changes this file while we read, the counters at both ends are equal only if the text is whole
  local n = s:match("^S (%d+)\n")
  if not n or n == FS.n or s:match("\nE (%d+)%s*$", -20) ~= n then return end
  FS.n = n
  local t = tonumber(s:match("^S %d+\nH (%S+)"))
  if not t or t == FS.t then return end
  local lanes, way, lights = {}, nil, nil
  for line in s:gmatch("[^\n]+") do
    local c = line:sub(1, 1)
    if c == "T" then
      lights = {}
      for w in line:gmatch("%S+", 2) do lights[#lights + 1] = tonumber(w) end
    elseif c == "R" or c == "L" then
      local pt, id, x = {}, nil, nil
      for w in line:gmatch("%S+", 3) do
        local q = tonumber(w)
        if c == "L" and not id then id = q elseif x then pt[#pt + 1], x = { x, q }, nil else x = q end
      end
      if c == "R" then way = pt elseif #pt > 1 then lanes[id] = lanes[id] or {}; table.insert(lanes[id], pt) end
    end
  end
  FS.t, FS.lanes, FS.way, FS.lights = t, lanes, way, lights
end

-- aegis_adas needs our own way for the traffic light. without a trip there is none while we stand, the last one still fits
function FS.tell(t)
  if FS.way and #FS.way > 1 then
    local p = {}
    for i = 1, #FS.way do p[i * 2 - 1], p[i * 2] = FS.way[i][1], FS.way[i][2] end
    FS.told = t
    call("plugin.send", "aegis_adas", "adas_way", { p = p, l = FS.lights })
  elseif FS.told and t - FS.told > 90 then FS.told = nil; call("plugin.send", "aegis_adas", "adas_way", {}) end
end

function FS.fresh(t) return t - FS.t < 1.2 and t >= FS.t - 0.1 end

-- nearest place on a line of points: segment, part of it, side distance, direction
local function on_line(pt, x, y)
  local best, at, u0, hd = 1e9, nil, 0, 0
  for i = 1, #pt - 1 do
    local a, b = pt[i], pt[i + 1]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local n = dx * dx + dy * dy
    if n > 1e-6 then
      local u = clamp(((x - a[1]) * dx + (y - a[2]) * dy) / n, 0, 1)
      local ex, ey = x - a[1] - u * dx, y - a[2] - u * dy
      local d = ex * ex + ey * ey
      if d < best then best, at, u0, hd = d, i, u, atan(dx, dy) end
    end
  end
  return at, u0, sqrt(best), hd
end

-- where the lanes take a vehicle: a list of position functions, nil if we dont know
function FS.lane(o, to, head)
  local all = not o.ped and FS.fresh(ST.t) and FS.lanes[o.id]
  if not all then o.kept = nil; return nil end
  local out, keeps = {}, true
  for k = 1, #all do
    local at, u, off, hd = on_line(all[k], o.bx, o.by)
    if not at or off > CFG.KEEPS[1] or abs(wrap(hd - o.h)) > CFG.KEEPS[2] then keeps = false end
    if at and off < 1.5 and abs(wrap(hd - o.h)) < 0.6 then
      local pt, n = {}, 0
      local a, b = all[k][at], all[k][at + 1]
      local sx, sy = o.bx - a[1] - u * (b[1] - a[1]), o.by - a[2] - u * (b[2] - a[2])   -- it stays as far beside the line as it is
      local px, py, s = nil, nil, 0
      for i = at, #all[k] do
        local x, y = all[k][i][1], all[k][i][2]
        if i == at then x, y = x + u * (b[1] - x), y + u * (b[2] - y) end
        local f = 1 / (1 + s / 12)
        x, y = to(x + sx * f, y + sy * f)
        if px then s = s + sqrt((x - px) ^ 2 + (y - py) ^ 2) end
        n, pt[n + 1], px, py = n + 1, { x, y, s }, x, y
      end
      if n > 1 then
        out[#out + 1] = function(q, t)
          local w = run(q, t)
          local i = 1
          while i < n - 1 and pt[i + 1][3] < w do i = i + 1 end
          local c, d = pt[i], pt[i + 1]
          local l = d[3] - c[3]
          if l < 1e-3 then return c[1], c[2], q.s, q.c end
          local f, hx, hy = (w - c[3]) / l, (d[1] - c[1]) / l, (d[2] - c[2]) / l
          return c[1] + (d[1] - c[1]) * f, c[2] + (d[2] - c[2]) * f, hx, hy
        end
      end
    end
  end
  o.sure = #out == #all and #out > 0
  o.kept = keeps and (o.kept or ST.t) or nil           -- since then it follows its lane exactly
  return #out > 0 and out or nil
end
-- a long one swings its nose out of the lane in a bend, a 12 m bus hit us like that
function FS.sure(o) return o.sure and o.v < 25 and o.hl < CFG.SHORT end
function FS.keeps(o) return FS.sure(o) and o.kept and ST.t - o.kept >= CFG.KEEPS[3] end

-- our own way along the lanes, in the bus frame
function FS.road(to, ds, smax, tail, dir)
  FS.near = false
  if dir < 0 or not FS.way or #FS.way < 2 or not FS.fresh(ST.t) then return nil end
  local pt = {}
  for i = 1, #FS.way do pt[i] = { to(FS.way[i][1], FS.way[i][2]) } end
  local at, u, off, hd = on_line(pt, 0, 0)
  if not at or off > 2.5 or abs(wrap(hd)) > 0.5 then return nil end
  FS.near = off < 1                                    -- beside the lane the lane says little about us
  local a, b = pt[at], pt[at + 1]
  local sx, sy, s = -(a[1] + u * (b[1] - a[1])), -(a[2] + u * (b[2] - a[2])), 0
  local o = { { 0, 0 } }
  for i = at + 1, #pt do
    s = s + sqrt((pt[i][1] - pt[i - 1][1]) ^ 2 + (pt[i][2] - pt[i - 1][2]) ^ 2) * (i == at + 1 and 1 - u or 1)
    local f = 1 / (1 + (s / 12) ^ 2)
    o[#o + 1] = { pt[i][1] + sx * f, pt[i][2] + sy * f }
  end
  return path_of(o, ds, smax, nil)
end
-- is it too late to hope that the driver follows the road
function FS.off(_, _, s) return s < 1.2 * abs(ST.v or 0) end

-- ---- reading the game ----
local function sense(t)
  if call("has_vehicle") ~= true then return nil end
  local x, y, z, _, _, _, fx, fy, fz = call("body_frame", 0)
  local v = call("bus.velocity")
  local st, smax = call("bus.steering_angle")
  if not (x and fx and v and st) then return nil end
  local thr, brk = call("bus.controls")
  local e = { t = t, x = x, y = y, z = z, fx = fx, fy = fy, fz = fz or 0, v = v / 3.6, steer = rad(st), thr = thr or 0, brk = brk or 0, list = {}, ind = indicator() }
  if smax and smax > 5 then BUS.max = rad(smax) end
  local dt = ST.last and t - ST.last or 0
  if dt > 0 and dt < 0.5 then
    local f = min(1, dt / 0.15)
    ST.rate = ST.rate + ((e.steer - ST.steer) / dt - ST.rate) * f
    ST.a = ST.a + ((abs(e.v) - abs(ST.v)) / dt - ST.a) * f
  else ST.rate, ST.a = 0, 0 end
  ST.last, ST.steer, ST.v, e.rate, e.a = t, e.steer, e.v, ST.rate, ST.a
  -- on the keyboard the brake is all or nothing, people tap it. between two taps the bus rolls, but the driver is braking:
  -- then the average counts for the warnings. the brake itself always looks at the moment
  local tap = ST.tap or { am = 0, t = -9, t0 = -9, t1 = -9 }
  ST.tap = tap
  if ST.helped and t < ST.helped then tap.am, tap.t, tap.t0, tap.t1, tap.on = 0, -9, -9, -9, true
  elseif dt > 0 and dt < 0.5 then
    local on = e.brk > 0.05
    if on and not tap.on then
      if t - tap.t > 1.2 then tap.am, tap.t0 = 0, -9 end
      tap.t1, tap.t0 = tap.t0, t
    end
    if on then tap.t = t end
    tap.on = on
    tap.am = tap.am + (min(0, ST.a) - tap.am) * min(1, dt / 0.8)
    if t - tap.t1 < 2.5 and t - tap.t < 0.6 then e.aw = max(tap.am, -3.5) end
  end
  if BUS.tail then
    local tx, ty, _, _, _, _, gx, gy = call("body_frame", 1)
    if tx and gx then e.tail = { x = tx, y = ty, fx = gx, fy = gy } end
  end
  local L = e.list
  for _, q in ipairs(call("traffic.list", CFG.RANGE) or {}) do
    local b = type(q.bounding_box) == "table" and q.bounding_box or {}
    if q.id and q.x and q.kind ~= "tram_stop" then
      local h = rad(b.heading or q.heading or 0)
      local s, c = sin(h), cos(h)
      local cx, cy = b.cx or 0, b.cy or 0
      local bx, by = q.x + cx * c + cy * s, q.y - cx * s + cy * c
      local o = track("v", q.id, bx, by, h, (q.speed or 0) / 3.6, t)
      o.bx, o.by, o.z, o.hw, o.hl, o.ind, o.wait = bx, by, q.z or z, (b.width or 1.85) / 2, (b.length or 4.6) / 2, q.blinker, q.waiting_for
      if type(o.ind) ~= "string" then o.ind = nil end
      o.r = sqrt(o.hw ^ 2 + o.hl ^ 2)
      L[#L + 1] = o
      if (q.kind == "bus" or q.kind == "timetable_bus") and (bx - x) ^ 2 + (by - y) ^ 2 < 1600 then
        local gx, gy, gz, _, _, _, ux, uy = call("other_body_frame", q.id, 1)
        if gx and ux then
          local p = track("w", q.id, gx, gy, atan(ux, uy), (q.speed or 0) / 3.6, t)
          p.bx, p.by, p.z, p.hw, p.hl, p.r = gx, gy, gz or z, 1.27, 4, 4.2
          L[#L + 1] = p
        end
      end
    end
  end
  for _, q in ipairs(call("people.list", 45) or {}) do
    if q.id and q.x and q.aboard ~= true and not SKIP[q.state or ""] then
      local o = track("p", q.id, q.x, q.y, nil, nil, t)
      o.bx, o.by, o.z, o.hw, o.hl, o.r, o.ped, o.state = q.x, q.y, q.z or z, 0.25, 0.25, 0.36, true, q.state
      L[#L + 1] = o
    end
  end
  return e
end

-- ---- black box ----
local function pack_frame(e)
  local p = { fmt("F %.2f %.2f %.2f %.2f %.4f %.4f %.4f %.3f %.2f %.1f %.2f %.2f %s", e.t, e.x, e.y, e.z, e.fx, e.fy, e.fz, e.v, math.deg(e.steer), math.deg(BUS.max), e.thr, e.brk, e.ind or "off") }
  if e.tail then p[#p + 1] = fmt("T %.2f %.2f %.4f %.4f", e.tail.x, e.tail.y, e.tail.fx, e.tail.fy) end
  for i = 1, #e.list do
    local o = e.list[i]
    if (o.bx - e.x) ^ 2 + (o.by - e.y) ^ 2 < 4900 then
      if o.ped then p[#p + 1] = fmt("P %d %.2f %.2f %.2f %s", o.id, o.bx, o.by, o.z, o.state or "idle")
      elseif o.kind == "v" then p[#p + 1] = fmt("V %d %.2f %.2f %.2f %.1f %.2f %.2f %.2f %s", o.id, o.bx, o.by, o.z, math.deg(o.h), o.v, o.hw * 2, o.hl * 2, o.ind or "off") end
    end
  end
  p[#p + 1] = fmt("A %d", ST.lvl)
  return concat(p, "\n")
end
local function box_write(why)
  if ST.t - (ST.boxed or -99) < 5 then return end
  ST.boxed = ST.t
  ST.boxn = (ST.boxn or tonumber(call("files.read", "box_next.txt") or "") or 0) % CFG.BOX_FILES + 1
  local p, n = { "ABB1 " .. tostring(OB.map), "B " .. fmt("%.3f %.3f %.3f %.3f %s", BUS.front, BUS.rear, BUS.wb, BUS.axle, BUS.tail and fmt("%.3f %.3f", BUS.tail.front, BUS.tail.rear) or "") , "W " .. why }, floor(CFG.BOX_S / CFG.DT)
  local done = {}
  for i = 1, #OB.near do
    local o = OB.near[i][5]
    if not done[o] then done[o] = true; p[#p + 1] = fmt("O %d %.2f %.2f %d", o.id, o.x, o.y, o.park and 1 or 0) end
  end
  for i = 1, n do local s = ST.ring[(ST.rn + i - 1) % n + 1]; if s then p[#p + 1] = s end end
  call("files.write", fmt("box_%02d.txt", ST.boxn), concat(p, "\n") .. "\n")
  call("files.write", "box_next.txt", tostring(ST.boxn))
end
local function note(s)
  log(s)
  local d = call("util.date")
  call("files.append", "events.txt", (type(d) == "string" and d or fmt("%.0f", ST.t)) .. "  " .. s .. "\n")
end

-- where the thing is now, seen from the front of the bus: degrees, left is minus. only for the picture
local function bearing(e, w)
  local x, y
  if w.kind == "solid" or w.kind == "parked" then x, y = w.o and w.o.x, w.o and w.o.y
  else for i = 1, #e.list do local o = e.list[i]; if o.id == w.id and (o.ped == true) == (w.kind == "person") then x, y = o.bx, o.by; break end end end
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  local n, dx, dy = math.sqrt(e.fx ^ 2 + e.fy ^ 2), x - e.x, y - e.y
  if n < 0.1 then return nil end
  local lat, lon = (dx * e.fy - dy * e.fx) / n, (dx * e.fx + dy * e.fy) / n
  if e.v < 0 then return nil end                         -- going back: it is behind us
  return math.deg(math.atan(lat, math.max(2, lon - BUS.front + 2)))
end

-- ---- main loop ----
local function tick()
  local t = call("util.now") or os.clock()
  local c0 = os.clock()
  local e = sense(t)
  ST.t = t
  if not e then ST.lvl, ST.ref, ST.last, ST.since = 0, 0, nil, {}; return end
  OB.age = (OB.age or 0) + CFG.DT
  if t - (ST.map_t or -99) > 10 then
    ST.map_t = t
    local m = call("map.info")
    local name = type(m) == "table" and (m.path or m.name) or nil
    if name and (name ~= OB.map or not OB.ok) then
      ob_open(name)
      if OB.ok then log("obstacles of " .. name .. " are ready") end
      return
    end
    for k, o in pairs(MV) do if t - o.t > 5 then MV[k] = nil end end
  end
  if FS then
    -- ask, and read the answer a bit later. never both in one frame
    if t - (FS.sent or -9) >= 0.2 then FS.sent = t; FS.send(e)
    elseif FS.read ~= FS.sent and t - FS.sent >= 0.08 then FS.read = FS.sent; FS.hear(call("files.read", "hints.txt"), t); FS.tell(t) end
  end
  if OB.ok then
    if OB.cap and t - (PK.t or -9) >= 1 then PK.t = t; park_step(e.x, e.y); park_watch() end
    ob_near(e.x, e.y, e.z)
  end
  local o = look(e)
  local before = ST.lvl
  settle(o, t)
  ST.gap, ST.side = o.gap, o.side
  local r = min(o.ref or 0, ST.ref0 or 0)                -- the referee must see it twice too
  ST.ref0 = o.ref or 0
  if r >= (ST.ref or 0) then ST.ref, ST.reft = r, t elseif t - ST.reft > CFG.HOLD then ST.ref, ST.reft = r, t end
  -- aegis_adas does the sound, the brake and the hud
  local y = ST.lvl > 0 and ST.why or {}
  call("plugin.send", "aegis_adas", "adas_brain", { n = BRAIN.n, lvl = ST.lvl, ref = BRAIN.ref and ST.ref or nil, free = FS and o.free or nil, kind = y.kind, id = y.id, d = y.d, t = y.t, need = y.need, dir = y.kind and bearing(e, y) or nil })
  if ST.lvl >= 2 and before < 2 then
    local w = ST.why or {}
    ST.warned = t
    ST.count = (ST.count or 0) + 1
    note(fmt("level %d: %s %s, %.1f m, %.1f s, %.0f km/h, steering %.0f", ST.lvl, w.kind or "?", tostring(w.id), w.d or 0, w.t or 0, e.v * 3.6, math.deg(e.steer)))
  end
  local n = floor(CFG.BOX_S / CFG.DT)
  ST.rn = ST.rn % n + 1
  ST.ring[ST.rn] = pack_frame(e)
  if ST.box_at and t >= ST.box_at then ST.box_at = nil; box_write("brake") end
  local ms = (os.clock() - c0) * 1000
  ST.ms, ST.looks, ST.msmax = ST.ms + ms, ST.looks + 1, max(ST.msmax, ms)
  if ST.looks >= 6000 then
    log(fmt("last 5 min: %d warnings, %.2f ms per look, max %.1f, foresight %s", ST.count or 0, ST.ms / ST.looks, ST.msmax, FS and (FS.fresh(t) and "yes" or "no") or "-"))
    ST.ms, ST.looks, ST.msmax, ST.count = 0, 0, 0, 0
  end
end

-- a real crash is the best teacher: keep the last seconds and say if we would have warned
local function crashed(what)
  local w = ST.warned and ST.t - ST.warned or 99
  local again = ST.t - (ST.crash_t or -99) < 5            -- the game tells every touch of one long scrape
  ST.crash_t = ST.t
  if again then return end
  note(what .. (w < 8 and fmt(", warned %.1f s before", w) or ", NOT warned"))
  box_write(what)
end

call("on", "message", function(_, topic, data)
  if topic == "veh_profile" then if type(data) == "table" and data.file ~= BUS.file then use_profile(data) end
  elseif topic == "adas_set" and type(data) == "table" then
    set_shift(clamp(tonumber(data.shift) or 0, -0.5, 1))
    ST.flank = data.flank == true
    ST.helped = data.helped and ST.t + 0.6 or nil
  elseif topic == "cockpit" and type(data) == "table" and FS then FS.port = tonumber(data.port) or FS.port
  elseif topic == "adas_box" then ST.box_at = ST.box_at or (ST.t or 0) + 4 + BRAIN.n * 0.3      -- a bit later, so what came after is in it too
  elseif topic == "adas_mark" then note("marked by the driver, level " .. ST.lvl); box_write("mark") end
end)
call("on", "vehicle", function() BUS.file, BUS.tail, ST.last, MV = nil, nil, nil, {} end)
call("on", "crash", function(kj, kmh) if (tonumber(kj) or 0) > 0.5 then crashed(fmt("crash %.0f kJ at %.0f km/h", kj, tonumber(kmh) or 0)) end end)
call("on", "ai_collision", function(id, kj) crashed(fmt("hit vehicle %s, %.0f kJ", tostring(id), tonumber(kj) or 0)) end)
if BRAIN.other then
  call("input.hotkey", CFG.KEY_MARK, function()
    note("marked by the driver, level " .. ST.lvl); box_write("mark")
    call("plugin.send", BRAIN.other, "adas_mark", {})
  end)
end
local bad = 0
call("every", CFG.DT, function()
  if bad > 20 then return end
  local ok, err = pcall(tick)
  if not ok then bad = bad + 1; if bad == 1 or bad == 21 then log("error: " .. tostring(err)) end end
end)
log("ready, aegis_adas does the rest")
