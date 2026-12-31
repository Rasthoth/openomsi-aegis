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
