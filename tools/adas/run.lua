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
