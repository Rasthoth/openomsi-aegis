-- aegis_road.lua - shows invisible obstacles on the road and the way past them
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- some houses have forgotten points without any size far away from them. nobody sees them, but a bus crashes into them.
-- the cockpit finds the ones on a road while it reads the map (ghosts.txt), we draw a red box round them and green lines
-- where the bus gets past, and warn in time. nothing of the map or the bus is changed
-- (the game moves no object that hangs on a road, so we cannot take them away)
-- permissions: storage, world_write, ui, audio
-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["All warning sounds are off"] = "Bütün uyarı sesleri kapalı", ["On"] = "Açık", ["Off"] = "Kapalı", ["Invisible obstacle"] = "Görünmez engel", ["Follow the green lines"] = "Yeşil çizgileri izle", ["Hardly any room, go slowly"] = "Yer çok dar, yavaş git", ["You will get past"] = "Bu yolla geçersin", ["Keep more to the left"] = "Biraz daha sola", ["Keep more to the right"] = "Biraz daha sağa", ["Invisible obstacle on the road"] = "Yolda görünmez engel" },
    de = { ["All warning sounds are off"] = "Alle Warntöne sind aus", ["On"] = "An", ["Off"] = "Aus", ["Invisible obstacle"] = "Unsichtbares Hindernis", ["Follow the green lines"] = "Folge den grünen Linien", ["Hardly any room, go slowly"] = "Kaum Platz, langsam fahren", ["You will get past"] = "So kommst du vorbei", ["Keep more to the left"] = "Weiter links halten", ["Keep more to the right"] = "Weiter rechts halten", ["Invisible obstacle on the road"] = "Unsichtbares Hindernis auf der Straße" },
    pl = { ["All warning sounds are off"] = "Wszystkie dźwięki ostrzeżeń są wyłączone", ["On"] = "Wł.", ["Off"] = "Wył.", ["Invisible obstacle"] = "Niewidzialna przeszkoda", ["Follow the green lines"] = "Jedź po zielonych liniach", ["Hardly any room, go slowly"] = "Bardzo mało miejsca, jedź wolno", ["You will get past"] = "Tak przejedziesz", ["Keep more to the left"] = "Bardziej w lewo", ["Keep more to the right"] = "Bardziej w prawo", ["Invisible obstacle on the road"] = "Niewidzialna przeszkoda na drodze" },
    cs = { ["All warning sounds are off"] = "Všechny varovné zvuky jsou vypnuté", ["On"] = "Zapnuto", ["Off"] = "Vypnuto", ["Invisible obstacle"] = "Neviditelná překážka", ["Follow the green lines"] = "Sledujte zelené čáry", ["Hardly any room, go slowly"] = "Málo místa, jeďte pomalu", ["You will get past"] = "Takto projedete", ["Keep more to the left"] = "Držte se více vlevo", ["Keep more to the right"] = "Držte se více vpravo", ["Invisible obstacle on the road"] = "Neviditelná překážka na silnici" },
    hu = { ["All warning sounds are off"] = "Minden figyelmeztető hang ki van kapcsolva", ["On"] = "Be", ["Off"] = "Ki", ["Invisible obstacle"] = "Láthatatlan akadály", ["Follow the green lines"] = "Kövesd a zöld vonalakat", ["Hardly any room, go slowly"] = "Alig van hely, lassan", ["You will get past"] = "Így elférsz", ["Keep more to the left"] = "Tarts jobban balra", ["Keep more to the right"] = "Tarts jobban jobbra", ["Invisible obstacle on the road"] = "Láthatatlan akadály az úton" },
    fr = { ["All warning sounds are off"] = "Tous les sons d'alerte sont coupés", ["On"] = "Allumé", ["Off"] = "Éteint", ["Invisible obstacle"] = "Obstacle invisible", ["Follow the green lines"] = "Suivez les lignes vertes", ["Hardly any room, go slowly"] = "Très peu de place, roulez lentement", ["You will get past"] = "Vous passez", ["Keep more to the left"] = "Serrez plus à gauche", ["Keep more to the right"] = "Serrez plus à droite", ["Invisible obstacle on the road"] = "Obstacle invisible sur la route" },
    ru = { ["All warning sounds are off"] = "Все звуки предупреждений выключены", ["On"] = "Вкл.", ["Off"] = "Выкл.", ["%s m"] = "%s м", ["Invisible obstacle"] = "Невидимое препятствие", ["Follow the green lines"] = "Следуйте по зелёным линиям", ["Hardly any room, go slowly"] = "Очень мало места, езжайте медленно", ["You will get past"] = "Так вы проедете", ["Keep more to the left"] = "Держитесь левее", ["Keep more to the right"] = "Держитесь правее", ["Invisible obstacle on the road"] = "Невидимое препятствие на дороге" },
  } }
-- text in the current language, extra values go into it like string.format
local function T(key, ...)
  local s = I18N.t[I18N.cur]
  s = s and s[key] or key
  if select("#", ...) > 0 then return string.format(s, ...) end
  return s
end
-- decimal sign of the language
function I18N.num(s)
  local d = I18N.dec[I18N.cur]
  if d == "." then return s end
  return (string.gsub(s, "%.", d))
end
-- change the language, true if it is a new one
function I18N.set(code)
  if type(code) ~= "string" or code == I18N.cur or I18N.name[code] == nil then return false end
  I18N.cur = code
  return true
end
-- language of the game, english if we dont have it
function I18N.of_game()
  if not omsi or type(omsi.game) ~= "table" or type(omsi.game.settings) ~= "function" then return "en" end
  local ok, s = pcall(omsi.game.settings)
  if not ok or type(s) ~= "table" then return "en" end
  for _, v in ipairs({ s.ui_language or "", s.language or "" }) do
    local c = I18N.game[string.upper(string.sub(tostring(v), 1, 3))] or string.lower(string.sub(tostring(v), 1, 2))
    if I18N.name[c] ~= nil and v ~= "" then return c end
  end
  return "en"
end
-- message from aegis_settings, true if the language changed
function I18N.hear(topic, data)
  return topic == "aegis_lang" and type(data) == "table" and I18N.set(data.lang)
end
I18N.set(I18N.of_game())
-- lang:end
-- keys:begin (made by tools/build_lang.py, edit tools/keys.lua instead)
-- every shortcut goes through HK.add, so the player can change it in the settings menu (aegis_settings.lua)
local HK = { list = {}, hold = -1, changed = nil }
-- "Ctrl+KeyR" -> "Ctrl+R", the way people read it
HK.sign = { Minus = "-", Equal = "=", BracketLeft = "[", BracketRight = "]", Semicolon = ";", Quote = "'", Comma = ",",
  Period = ".", Slash = "/", Backslash = "\\", Backquote = "`", IntlBackslash = "<", Enter = "Enter", ArrowUp = "↑",
  ArrowDown = "↓", ArrowLeft = "←", ArrowRight = "→", NumpadAdd = "Num +", NumpadSubtract = "Num -", NumpadMultiply = "Num *",
  NumpadDivide = "Num /", NumpadDecimal = "Num .", NumpadEnter = "Num Enter", PageUp = "Page Up", PageDown = "Page Down" }
function HK.label(key)
  if type(key) ~= "string" or key == "" then return "–" end
  local mods, name = string.match(key, "^(.*%+)([^%+]+)$")
  name = name or key
  name = HK.sign[name] or string.gsub(string.gsub(string.gsub(name, "^Key(%u)$", "%1"), "^Digit(%d)$", "%1"), "^Numpad(%d)$", "Num %1")
  return (mods or "") .. name
end
-- label of one action of this plugin
function HK.of(id)
  for _, a in ipairs(HK.list) do
    if a.id == id then return HK.label(a.key) end
  end
  return "–"
end
function HK.now()
  local ok, t = pcall(function() return omsi.util.now() end)
  return ok and tonumber(t) or 0
end
-- tell the game about the key of an action, the old one stops working
function HK.hook(a)
  a.gen = (a.gen or 0) + 1
  local gen = a.gen
  if a.hid ~= nil and type(omsi.cancel) == "function" then pcall(omsi.cancel, a.hid) end
  a.hid = nil
  if a.key == "" or not omsi or type(omsi.input) ~= "table" or type(omsi.input.hotkey) ~= "function" then return end
  local ok, hid = pcall(omsi.input.hotkey, a.key, function()
    -- old key, or the settings menu is waiting for a new key right now
    if a.gen ~= gen or HK.now() < HK.hold then return end
    a.fn()
  end)
  if ok then
    a.hid = hid
  elseif type(omsi.warn) == "function" then
    pcall(omsi.warn, "[aegis] hotkey failed (" .. a.key .. "): " .. tostring(hid))
  end
end
-- new action: id for the settings file, group (1 cockpit, 2 assistants, 3 climate, 4 music, 5 warning sounds), default key, text, function
function HK.add(id, group, key, text, fn)
  local a = { id = id, group = group, key = key, def = key, text = text, fn = fn }
  HK.list[#HK.list + 1] = a
  HK.hook(a)
end
-- use the keys the player picked, all others go back to the default
function HK.apply(set)
  local new = false
  for _, a in ipairs(HK.list) do
    local k = set[a.id]
    if type(k) ~= "string" then k = a.def end
    if k ~= a.key then
      a.key, new = k, true
      HK.hook(a)
    end
  end
  if new and HK.changed then pcall(HK.changed) end
end
function HK.rows()
  local out = {}
  for i, a in ipairs(HK.list) do
    out[i] = { id = a.id, group = a.group, key = a.key, def = a.def, text = T(a.text) }
  end
  return out
end
-- the settings menu sends the keys every 2 s, the shortcut card only asks. both get our list back
function HK.listen()
  if not omsi or type(omsi.on) ~= "function" then return end
  pcall(omsi.on, "message", function(from, topic, data)
    if topic ~= "aegis_hotkeys" and topic ~= "aegis_hotkeys_ask" then return end
    if topic == "aegis_hotkeys" and type(data) == "table" then
      HK.hold = data.pause == true and HK.now() + 3.0 or -1
      if type(data.set) == "table" then HK.apply(data.set) end
    end
    if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then
      pcall(omsi.plugin.send, from, "aegis_actions", { list = HK.rows() })
    end
  end)
end
-- keys:end
-- sounds:begin (made by tools/build_lang.py, edit tools/sounds.lua instead)
-- every warning sound goes through HK.snd, so the player can switch each of them on the sounds page of the settings menu
HK.snd = { list = {}, by = {}, off = {}, mute = false, file = "sounds.txt" }
-- may this sound be heard
function HK.snd.on(id)
  local s = HK.snd.by[id]
  if HK.snd.mute or s == nil then return not HK.snd.mute end
  return not HK.snd.off[id]
end
-- new sound. part of the page (1 driving, 2 bus, 3 climate, 4 dispatch radio), text and
-- o = { wav, vol: to listen to it, stop: ends it now }
function HK.snd.add(id, part, text, o)
  o.id, o.part, o.text = id, part, text
  HK.snd.list[#HK.snd.list + 1], HK.snd.by[id] = o, o
  HK.add("snd_" .. id, 5, "", text, function()
    HK.snd.set(id, not HK.snd.state(o))
    if type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
      pcall(omsi.ui.toast, HK.snd.mute and T("All warning sounds are off") or HK.snd.state(o) and T("On") or T("Off"), { title = T(text), seconds = 2 })
    end
  end)
end
-- its own switch, no matter if everything is muted
function HK.snd.state(s)
  return not HK.snd.off[s.id]
end
function HK.snd.set(id, on)
  local s = HK.snd.by[id]
  if s == nil then return end
  HK.snd.off[id] = not on or nil
  local out = {}
  for k in pairs(HK.snd.off) do out[#out + 1] = k end
  table.sort(out)
  if type(omsi.files) == "table" and type(omsi.files.write) == "function" then
    pcall(omsi.files.write, HK.snd.file, "off " .. table.concat(out, " ") .. "\n")
  end
  if not on and s.stop then pcall(s.stop) end
end
function HK.snd.listen()
  if not omsi or type(omsi.on) ~= "function" then return end
  if type(omsi.files) == "table" and type(omsi.files.read) == "function" then
    local ok, text = pcall(omsi.files.read, HK.snd.file)
    for id in string.gmatch(ok and type(text) == "string" and string.match(text, "^off([^\r\n]*)") or "", "[%w_]+") do HK.snd.off[id] = true end
  end
  pcall(omsi.on, "message", function(from, topic, data)
    if type(data) ~= "table" then return end
    if topic == "aegis_hotkeys" then
      local mute = data.mute == true
      if mute and not HK.snd.mute then
        for _, s in ipairs(HK.snd.list) do
          if s.stop then pcall(s.stop) end
        end
      end
      HK.snd.mute = mute
    elseif topic == "aegis_sound" and HK.snd.by[data.id] then
      local s = HK.snd.by[data.id]
      if data.play == true then
        if s.wav and type(omsi.audio) == "table" and type(omsi.audio.play) == "function" then pcall(omsi.audio.play, s.wav, { volume = s.vol }) end
        return
      end
      HK.snd.set(data.id, data.on == true)
    else return end
    local out = {}
    for i, s in ipairs(HK.snd.list) do out[i] = { id = s.id, part = s.part, text = T(s.text), on = HK.snd.state(s), wav = s.wav ~= nil } end
    if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then pcall(omsi.plugin.send, from, "aegis_sounds", { list = out }) end
  end)
end
-- sounds:end
local CFG = {
  DRAW  = 140,     -- m, box and lines show up that close
  WARN  = 106,     -- m from the middle of the bus, 100 from its nose: the message
  HALF  = 1.275,   -- half width of the bus. a drive showed: 1.30 m beside its middle is free, 1.28 is a crash
  FREE  = 1.55,    -- m beside the middle of the bus: enough
  PANEL = "aegis_road",
  NOSE  = 6,       -- m from the middle to the nose
  WAV = "aegis_road_ping.wav", VOL = 0.5,
  -- closer than, colour, on and off time of the blinking
  LEVEL = { { 25, "#FF2A2A", 0.2, 0.2 }, { 55, "#FF7A1A", 0.3, 0.3 }, { 999, "#FFC62E", 0.5, 0.5 } }, OK = "#35E07A",
  RED = { 1, 0.1, 0.08, 0.35 }, EDGE = { 1, 0.15, 0.1, 1 }, GREEN = { 0.15, 1, 0.4, 0.9 },
}
local S = { posts = {}, read = -99, said = {}, drawn = {}, panel = nil, beep = -99 }
local sqrt, abs, floor, max = math.sqrt, math.abs, math.floor, math.max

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

-- "AGH2 <map>", then "G <x> <y> <from> <to height> <id>" and its ways "W <blocked> <x> <y> ..."
local function read(map, t)
  if S.map == map and S.known or t - S.read < 5 then return end
  S.read, S.map, S.posts, S.known = t, map, {}, false
  local d = call("files.read", "ghosts.txt")
  if type(d) ~= "string" or d:match("^[^\r\n]*") ~= "AGH2 " .. map then return end
  S.known = true
  for l in d:gmatch("[^\r\n]+") do
    local x, y, lo, hi = l:match("^G (%S+) (%S+) (%S+) (%S+)")
    local shut, rest = l:match("^W (%d) (.*)")
    if x then S.posts[#S.posts + 1] = { x = tonumber(x), y = tonumber(y), lo = tonumber(lo), hi = tonumber(hi), ways = {} }
    elseif shut and #S.posts > 0 then
      local g, w = S.posts[#S.posts], { shut = shut == "1" }
      for a, b in rest:gmatch("(%S+) (%S+)") do w[#w + 1] = { tonumber(a), tonumber(b) } end
      local best = 1e9
      for i = 2, #w - 1 do local q = (w[i][1] - g.x) ^ 2 + (w[i][2] - g.y) ^ 2; if q < best then best, w.at = q, i end end
      if w.at then
        local a, b = w[w.at - 1], w[w.at + 1]
        local n = sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
        w.fx, w.fy = (b[1] - a[1]) / n, (b[2] - a[2]) / n
        w.side = (g.x - w[w.at][1]) * w.fy - (g.y - w[w.at][2]) * w.fx     -- + the obstacle is right of the way
        g.ways[#g.ways + 1] = w
      end
    end
  end
  log(#S.posts .. " invisible obstacles on the roads of this map")
end

-- ---- drawing ----
local function mesh() return { p = {}, i = {} } end
local function quad(m, a, b, c, d)
  local n = #m.p / 3
  for _, q in ipairs({ a, b, c, d }) do m.p[#m.p + 1], m.p[#m.p + 2], m.p[#m.p + 3] = q[1], q[2], q[3] end
  for _, k in ipairs({ 0, 1, 2, 0, 2, 3 }) do m.i[#m.i + 1] = n + k end
end
local function block(m, x0, y0, z0, x1, y1, z1)
  local function v(a, b, c) return { a == 0 and x0 or x1, b == 0 and y0 or y1, c == 0 and z0 or z1 } end
  quad(m, v(0, 0, 0), v(1, 0, 0), v(1, 0, 1), v(0, 0, 1)); quad(m, v(1, 1, 0), v(0, 1, 0), v(0, 1, 1), v(1, 1, 1))
  quad(m, v(0, 1, 0), v(0, 0, 0), v(0, 0, 1), v(0, 1, 1)); quad(m, v(1, 0, 0), v(1, 1, 0), v(1, 1, 1), v(1, 0, 1))
  quad(m, v(0, 0, 1), v(1, 0, 1), v(1, 1, 1), v(0, 1, 1)); quad(m, v(0, 0, 0), v(0, 1, 0), v(1, 1, 0), v(1, 0, 0))
end
local function put(id, g, z, m, color)
  local ok, why = call("mesh.set", id, { positions = m.p, indices = m.i, color = color, frame = "world", origin = { g.x, g.y, z }, two_sided = true })
  if ok == false or why then say("mesh", "mesh.set: " .. tostring(ok) .. " " .. tostring(why)) end
end
local function box(k, g)
  local z = tonumber((call("map.ground", g.x, g.y)))
  if not z then return false end
  local r, top, e = 0.32, max(g.hi + 0.3, 2.6), 0.035
  local m = mesh(); block(m, -r, -r, 0.02, r, r, top); put(k * 10 + 1, g, z, m, CFG.RED)
  m = mesh()
  for _, a in ipairs({ -r, r }) do
    for _, b in ipairs({ -r, r }) do block(m, a - e, b - e, 0, a + e, b + e, top) end
    for _, h in ipairs({ 0.02, top }) do block(m, -r, a - e, h - e, r, a + e, h + e); block(m, a - e, -r, h - e, a + e, r, h + e) end
  end
  put(k * 10 + 2, g, z, m, CFG.EDGE)
  return true
end
-- two lines where the sides of the bus go and arrows between them
local function lines(k, g, w)
  local z0 = tonumber((call("map.ground", g.x, g.y)))
  if not z0 then return false end
  local q = {}
  for i = 1, #w do
    local a, b = w[max(i - 1, 1)], w[math.min(i + 1, #w)]
    local n = max(sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2), 0.01)
    local z = tonumber((call("map.ground", w[i][1], w[i][2])))
    q[i] = z and { x = w[i][1] - g.x, y = w[i][2] - g.y, z = z - z0 + 0.06, fx = (b[1] - a[1]) / n, fy = (b[2] - a[2]) / n }
  end
  local m = mesh()
  local function at(p, side, on) return { p.x + side * p.fy + on * p.fx, p.y - side * p.fx + on * p.fy, p.z } end
  for i = 1, #w do
    local a, b = q[i], q[i + 1]
    if a and b then
      for _, s in ipairs({ -CFG.HALF - 0.12, CFG.HALF }) do quad(m, at(a, s, 0), at(a, s + 0.12, 0), at(b, s + 0.12, 0), at(b, s, 0)) end
    end
    if a and i % 3 == 0 then
      quad(m, at(a, -0.5, -0.35), at(a, 0, 0.15), at(a, 0, 0.45), at(a, -0.5, -0.05)); quad(m, at(a, 0.5, -0.35), at(a, 0, 0.15), at(a, 0, 0.45), at(a, 0.5, -0.05))
    end
  end
  if #m.i == 0 then return false end
  put(k * 10 + 3, g, z0, m, CFG.GREEN)
  return true
end
local function wipe(k)
  local d = S.drawn[k]
  if not d then return end
  S.drawn[k] = nil
  if d.box then call("mesh.remove", k * 10 + 1); call("mesh.remove", k * 10 + 2) end
  if d.way then call("mesh.remove", k * 10 + 3) end
end

-- the big card: triangle that blinks, faster and redder the closer it gets. green and still once the bus gets past
local function card(t, dist, text, icon, good)
  if not dist then
    if S.panel then S.panel = nil; call("ui.remove", CFG.PANEL) end
    return
  end
  local lv = 1
  while dist >= CFG.LEVEL[lv][1] do lv = lv + 1 end
  local l = CFG.LEVEL[lv]
  local color = good and CFG.OK or l[2]
  local lit = good or (t - (S.since or t)) % (l[3] + l[4]) < l[3]
  local shown = T("%s m", tostring(dist > 20 and floor(dist / 5) * 5 or floor(dist)))
  local sig = color .. text .. icon
  if sig ~= S.panel then
    S.panel, S.since, S.lit, S.shown = sig, t, true, shown
    local ok, why = call("ui.set", CFG.PANEL, { anchor = "top", x = 0, y = 96, background = "#14171AE6", padding = 16, radius = 18, children = { { type = "row", align = "center", gap = 18, children = {
      { type = "icon", id = "sign", name = good and "check_circle" or "warning", size = 92, color = color },
      { type = "column", gap = 3, children = {
        { type = "text", text = T("Invisible obstacle"), size = 24, weight = "bold", color = "#FFFFFF", wrap = false },
        { type = "text", id = "dist", text = shown, size = 40, weight = "bold", color = color, wrap = false },
        { type = "row", align = "center", gap = 8, children = {
          { type = "icon", name = icon, size = 24, color = "#FFFFFF" }, { type = "text", text = text, size = 18, weight = "medium", color = "#D5DADF", wrap = false } } } } } } } } })
    if ok == false then say("card", "ui.set: " .. tostring(why)) end
    return
  end
  if shown ~= S.shown then S.shown = shown; call("ui.update", CFG.PANEL, "dist", { text = shown }) end
  if lit ~= S.lit then S.lit = lit; call("ui.update", CFG.PANEL, "sign", { color = lit and color or color .. "28" }) end
end

local function tick()
  local t = call("util.now") or 0
  if t - (S.asked or -9) > 1 then
    S.asked = t
    local i = call("map.info")
    local map = type(i) == "table" and i.path or nil
    if map ~= S.map then for k in pairs(S.drawn) do wipe(k) end end
    if map then read(map, t) else S.map, S.posts, S.known = nil, {}, false end
  end
  local x, y, _, _, _, _, fx, fy
  if #S.posts > 0 then x, y, _, _, _, _, fx, fy = call("body_frame", 0) end
  if not fx then for k in pairs(S.drawn) do wipe(k) end; card(); return end
  local n = max(sqrt(fx * fx + fy * fy), 0.01); fx, fy = fx / n, fy / n
  local v = abs(tonumber((call("bus.velocity"))) or 0)
  local near
  for k, g in ipairs(S.posts) do
    local dx, dy = g.x - x, g.y - y
    if dx * dx + dy * dy > CFG.DRAW ^ 2 then wipe(k)
    else
      local d = S.drawn[k] or { next = -9 }
      S.drawn[k] = d
      local way, turn
      for _, w in ipairs(g.ways) do local c = w.fx * fx + w.fy * fy; if c > (turn or 0.5) then way, turn = w, c end end
      if way ~= d.way or not d.box then
        if t >= d.next then
          d.next = t + 1
          if not d.box then d.box = box(k, g) or nil end
          if way == nil or way.shut then if d.way then call("mesh.remove", k * 10 + 3) end; d.way = way
          elseif way ~= d.way and lines(k, g, way) then d.way = way end
        end
      end
      local ahead, side = dx * fx + dy * fy, dx * fy - dy * fx
      if way and ahead > -4 and ahead < CFG.WARN and (not near or ahead < near.ahead) then
        -- is the bus on this road at all: how far is it from the way
        local off = 1e9
        for i = 2, #way do
          local a, b = way[i - 1], way[i]
          local ex, ey = b[1] - a[1], b[2] - a[2]
          local u = max(0, math.min(1, ((x - a[1]) * ex + (y - a[2]) * ey) / max(ex * ex + ey * ey, 0.01)))
          off = math.min(off, sqrt((a[1] + u * ex - x) ^ 2 + (a[2] + u * ey - y) ^ 2))
        end
        local clear = abs(side) >= CFG.FREE
        -- the lane itself goes past it far enough: only a word if the bus comes too close
        if off < 5 and (abs(way.side) < 2 or ahead < 25 and not clear and off > 0.5) then near = { ahead = ahead, side = side, clear = clear, way = way, on = off < 0.5 } end
      end
    end
  end
  if not near then
    card()
    if t - (S.last or -9) > 3 then S.level = nil end
    return
  end
  S.last = t
  local dist = max(0, near.ahead - CFG.NOSE)
  local left, good = near.way.side > 0, false
  local text, icon = T("Follow the green lines"), "straight"
  if near.way.shut then text = T("Hardly any room, go slowly")
  elseif dist >= CFG.LEVEL[1][1] then icon = left and "turn_slight_left" or "turn_slight_right"
  elseif near.clear and (near.side > 0) == left then text, good = T("You will get past"), true
  elseif not near.on then text, icon = left and T("Keep more to the left") or T("Keep more to the right"), left and "arrow_back" or "arrow_forward" end
  card(t, dist, text, icon, good)
  -- one ping for every new colour, and again and again when the bus is about to hit it
  local lv = 1
  while dist >= CFG.LEVEL[lv][1] do lv = lv + 1 end
  if not S.level then log(string.format("warned %.0f m before it, %.0f km/h, it is %.1f m beside the bus", dist, v, near.side)) end
  local new = not good and lv < (S.level or 9)
  S.level = math.min(lv, S.level or 9)
  if v > 3 and near.ahead > 0 and not good and (new or lv == 1 and not near.on and t - S.beep > 0.8) and HK.snd.on("road") then
    S.beep = t; call("audio.play", CFG.WAV, { volume = CFG.VOL })
  end
end

if omsi and type(omsi.on) == "function" then pcall(omsi.on, "message", function(_, topic, data) if I18N.hear(topic, data) and S.panel then S.panel = "" end end) end
HK.snd.add("road", 1, --[[T]] "Invisible obstacle on the road", { wav = CFG.WAV, vol = CFG.VOL })
HK.snd.listen()
HK.listen()
local bad = 0
call("every", 0.1, function()
  if bad > 5 then return end
  local ok, err = pcall(tick)
  if not ok then bad = bad + 1; log("error: " .. tostring(err)) end
end)
log("ready")
