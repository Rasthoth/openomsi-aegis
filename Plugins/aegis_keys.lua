-- aegis_keys.lua - shortcut list card, display only. the keys are changed in aegis_settings.lua
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- key: Alt+H opens/closes it (ignored while typing), never takes focus
-- the list comes from the plugins themselves, so it always shows the keys that really work
-- permission: ui

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["Shortcuts"] = "Kısayollar", ["Only in the Cobra 2024"] = "Araca özel (Cobra 2024)", ["%d more have no key, see the settings menu"] = "%d işlevin tuşu yok, ayar menüsünden verebilirsin", ["Close with %s"] = "%s ile kapat", ["Can be dragged"] = "Sürüklenebilir", ["Cockpit and dispatch radio"] = "Kokpit ve telsiz", ["Driver assistants"] = "Sürüş asistanları", ["Climate control"] = "İklimlendirme", ["Radio and music"] = "Radyo ve müzik", ["Warning sounds"] = "Uyarı sesleri", ["Windscreen defroster"] = "Ön cam buğu çözücü", ["Driver window heating"] = "Şoför camı ısıtması", ["This list of shortcuts"] = "Bu kısayol listesi" },
    de = { ["Shortcuts"] = "Tastenkürzel", ["Only in the Cobra 2024"] = "Nur im Cobra 2024", ["%d more have no key, see the settings menu"] = "%d weitere ohne Taste, siehe Einstellungsmenü", ["Close with %s"] = "Schließen mit %s", ["Can be dragged"] = "Verschiebbar", ["Cockpit and dispatch radio"] = "Cockpit und Funk", ["Driver assistants"] = "Fahrassistenten", ["Climate control"] = "Klimatisierung", ["Radio and music"] = "Radio und Musik", ["Warning sounds"] = "Warntöne", ["Windscreen defroster"] = "Frontscheibenheizung", ["Driver window heating"] = "Fahrerfensterheizung", ["This list of shortcuts"] = "Diese Liste der Tasten" },
    pl = { ["Shortcuts"] = "Skróty", ["Only in the Cobra 2024"] = "Tylko w Cobra 2024", ["%d more have no key, see the settings menu"] = "%d kolejnych bez klawisza, zob. menu ustawień", ["Close with %s"] = "Zamknij: %s", ["Can be dragged"] = "Można przesuwać", ["Cockpit and dispatch radio"] = "Kokpit i radiotelefon", ["Driver assistants"] = "Asystenci jazdy", ["Climate control"] = "Klimatyzacja", ["Radio and music"] = "Radio i muzyka", ["Warning sounds"] = "Dźwięki ostrzeżeń", ["Windscreen defroster"] = "Nawiew szyby przedniej", ["Driver window heating"] = "Ogrzewanie szyby kierowcy", ["This list of shortcuts"] = "Ta lista skrótów" },
    cs = { ["Shortcuts"] = "Zkratky", ["Only in the Cobra 2024"] = "Jen ve voze Cobra 2024", ["%d more have no key, see the settings menu"] = "%d dalších bez klávesy, viz menu nastavení", ["Close with %s"] = "Zavřít: %s", ["Can be dragged"] = "Lze přesunout", ["Cockpit and dispatch radio"] = "Kokpit a vysílačka", ["Driver assistants"] = "Asistenti řízení", ["Climate control"] = "Klimatizace", ["Radio and music"] = "Rádio a hudba", ["Warning sounds"] = "Varovné zvuky", ["Windscreen defroster"] = "Odmrazování čelního skla", ["Driver window heating"] = "Vyhřívání okna řidiče", ["This list of shortcuts"] = "Tento seznam zkratek" },
    hu = { ["Shortcuts"] = "Gyorsbillentyűk", ["Only in the Cobra 2024"] = "Csak a Cobra 2024-ben", ["%d more have no key, see the settings menu"] = "További %d billentyű nélkül, lásd a beállítómenüt", ["Close with %s"] = "Bezárás: %s", ["Can be dragged"] = "Húzható", ["Cockpit and dispatch radio"] = "Műszerfal és rádió", ["Driver assistants"] = "Vezetéstámogatók", ["Climate control"] = "Klímavezérlés", ["Radio and music"] = "Rádió és zene", ["Warning sounds"] = "Figyelmeztető hangok", ["Windscreen defroster"] = "Szélvédő páramentesítő", ["Driver window heating"] = "Vezetőablak fűtés", ["This list of shortcuts"] = "Ez a billentyűlista" },
    fr = { ["Shortcuts"] = "Raccourcis", ["Only in the Cobra 2024"] = "Seulement dans la Cobra 2024", ["%d more have no key, see the settings menu"] = "%d autres sans touche, voir le menu des réglages", ["Close with %s"] = "Fermer : %s", ["Can be dragged"] = "Déplaçable", ["Cockpit and dispatch radio"] = "Cockpit et radio", ["Driver assistants"] = "Aides à la conduite", ["Climate control"] = "Climatisation", ["Radio and music"] = "Radio et musique", ["Warning sounds"] = "Sons d'alerte", ["Windscreen defroster"] = "Dégivrage du pare-brise", ["Driver window heating"] = "Chauffage vitre conducteur", ["This list of shortcuts"] = "Cette liste de raccourcis" },
    ru = { ["Shortcuts"] = "Клавиши", ["Only in the Cobra 2024"] = "Только в Cobra 2024", ["%d more have no key, see the settings menu"] = "Ещё %d без клавиши, см. меню настроек", ["Close with %s"] = "Закрыть: %s", ["Can be dragged"] = "Можно перетащить", ["Cockpit and dispatch radio"] = "Кокпит и рация", ["Driver assistants"] = "Помощники водителя", ["Climate control"] = "Климат-контроль", ["Radio and music"] = "Радио и музыка", ["Warning sounds"] = "Звуки предупреждений", ["Windscreen defroster"] = "Обогрев лобового стекла", ["Driver window heating"] = "Обогрев окна водителя", ["This list of shortcuts"] = "Этот список клавиш" },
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

local CFG = {
  PANEL_ID   = "aegis_keys",
  TOGGLE_KEY = "Alt+KeyH",
  ANCHOR     = "center",
  POS_X      = 0,
  POS_Y      = 0,
  WIDTH      = 460,

  -- colors
  COL_BG     = "#181B1ED8",
  COL_DIV    = "#FFFFFF1A",
  COL_TEXT   = "#F8FAFC",
  COL_SUB    = "#94A3B8",
  COL_MUTED  = "#E2E8F0",
  COL_GREEN  = "#22C55E",
  COL_CYAN   = "#2B8EA6",
  COL_BLUE   = "#0284C7",
  COL_AMBER  = "#F59E0B",
  COL_IDLE   = "#2D333B",
  COL_SLATE  = "#64748B",
}

local ST = {
  has_ui        = true,
  visible       = false,
  ui_err_logged = false,
}

-- sections of the card, the rows come from the plugins
local GROUPS = {
  { title = --[[T]] "Cockpit and dispatch radio", accent = CFG.COL_CYAN },
  { title = --[[T]] "Driver assistants",          accent = CFG.COL_AMBER },
  { title = --[[T]] "Climate control",            accent = CFG.COL_GREEN },
  { title = --[[T]] "Radio and music",            accent = CFG.COL_BLUE },
  { title = --[[T]] "Warning sounds",             accent = CFG.COL_AMBER },
}

-- keys of the plugin that comes with the Cobra 2024, only shown when it is loaded
local COBRA = {
  plugin = "Cobra2024_WeatherControls",
  { key = "Ctrl+Shift+H", desc = --[[T]] "Windscreen defroster" },
  { key = "Ctrl+Shift+J", desc = --[[T]] "Driver window heating" },
}

local ACTIONS = {}   -- plugin name -> its rows

-- check the ui permission
local function check_permissions()
  if not omsi or type(omsi.plugin) ~= "table" or type(omsi.plugin.permissions) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.plugin.permissions)
  if not ok or type(list) ~= "table" then return end
  local granted = {}
  for i = 1, #list do granted[list[i]] = true end
  ST.has_ui = (granted.ui == true)
end

-- is the user typing
local function is_typing()
  if omsi and type(omsi.ui) == "table" and type(omsi.ui.typing) == "function" then
    local ok, t = pcall(omsi.ui.typing)
    if ok and t == true then return true end
  end
  return false
end

-- hide the card
local function hide_panel()
  ST.visible = false
  if ST.has_ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
    pcall(omsi.ui.remove, CFG.PANEL_ID)
  end
end

-- ask the other plugins for their keys
local function ask()
  if type(omsi.plugin) == "table" and type(omsi.plugin.broadcast) == "function" then
    pcall(omsi.plugin.broadcast, "aegis_hotkeys_ask", {})
  end
end

-- rows of one section, every action only once
local function rows_of(group)
  local names, out, seen = {}, {}, {}
  ACTIONS.aegis_keys = HK.rows()
  for name in pairs(ACTIONS) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    for _, a in ipairs(ACTIONS[name]) do
      if a.group == group and a.id ~= nil and not seen[a.id] then
        seen[a.id] = true
        out[#out + 1] = a
      end
    end
  end
  return out
end

-- is another plugin loaded
local function loaded(name)
  if type(omsi.plugin) ~= "table" or type(omsi.plugin.list) ~= "function" then return false end
  local ok, list = pcall(omsi.plugin.list)
  if ok and type(list) == "table" then
    for _, n in ipairs(list) do
      if n == name then return true end
    end
  end
  return false
end

-- build the card layout
local function build_spec()
  local own = HK.of("keys_card")
  local children = {
    -- header
    {
      type = "row", align = "between", gap = 6,
      children = {
        { type = "text", text = T("Shortcuts"), size = 12, weight = "bold", color = CFG.COL_TEXT },
        { type = "badge", text = own, color = CFG.COL_CYAN, text_color = CFG.COL_TEXT, weight = "bold" },
      },
    },
  }
  local function title(text, accent)
    children[#children + 1] = { type = "text", text = text, size = 10, weight = "bold", color = accent }
  end
  local function row(key, desc)
    children[#children + 1] = {
      type = "row", align = "between", gap = 8,
      children = {
        { type = "badge", text = key, color = CFG.COL_IDLE, text_color = CFG.COL_TEXT, weight = "bold" },
        { type = "text",  text = desc, size = 11, weight = "regular", color = CFG.COL_MUTED },
      },
    }
  end

  children[#children + 1] = { type = "divider", color = CFG.COL_DIV }
  local free = 0                                         -- actions without a key only get one line at the end
  for g = 1, #GROUPS do
    local rows = {}
    for _, a in ipairs(rows_of(g)) do
      if a.key == "" then free = free + 1 else rows[#rows + 1] = a end
    end
    if #rows > 0 then title(T(GROUPS[g].title), GROUPS[g].accent) end
    for r = 1, #rows do row(HK.label(rows[r].key), tostring(rows[r].text)) end
  end
  if loaded(COBRA.plugin) then
    title(T("Only in the Cobra 2024"), CFG.COL_SLATE)
    for r = 1, #COBRA do row(COBRA[r].key, T(COBRA[r].desc)) end
  end

  children[#children + 1] = { type = "divider", color = CFG.COL_DIV }
  if free > 0 then
    children[#children + 1] = { type = "text", text = T("%d more have no key, see the settings menu", free), size = 10, weight = "regular", color = CFG.COL_MUTED }
  end
  children[#children + 1] = {
    type = "row", align = "between", gap = 6,
    children = {
      { type = "text", text = T("Close with %s", own), size = 10, weight = "regular", color = CFG.COL_SLATE },
      { type = "text", text = T("Can be dragged"), size = 10, weight = "regular", color = CFG.COL_SLATE },
    },
  }

  return {
    anchor     = CFG.ANCHOR,
    x          = CFG.POS_X,
    y          = CFG.POS_Y,
    width      = CFG.WIDTH,
    background = CFG.COL_BG,
    accent     = CFG.COL_CYAN,
    padding    = 10,
    radius     = 10,
    gap        = 5,
    draggable  = true,
    children   = children,
  }
end

-- show the card
local function show_panel()
  if (not ST.has_ui) or (not omsi) or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then
    return
  end
  ST.visible = true
  local ok, res, err = pcall(omsi.ui.set, CFG.PANEL_ID, build_spec())
  if not ok then
    if type(omsi.warn) == "function" then pcall(omsi.warn, "[aegis_keys] ui.set failed: " .. tostring(res)) end
  elseif res == false and (not ST.ui_err_logged) then
    ST.ui_err_logged = true
    if type(omsi.warn) == "function" then pcall(omsi.warn, "[aegis_keys] ui.set refused the panel: " .. tostring(err)) end
  end
end

-- toggle
local function toggle_panel()
  if is_typing() then return end
  if ST.visible then
    hide_panel()
  else
    show_panel()
    ask()
  end
end

-- register everything
local function init()
  check_permissions()

  HK.add("keys_card", 1, CFG.TOGGLE_KEY, --[[T]] "This list of shortcuts", toggle_panel)
  HK.changed = function() if ST.visible then show_panel() end end
  HK.listen()

  if omsi and type(omsi.on) == "function" then
    pcall(omsi.on, "stop", hide_panel)
    pcall(omsi.on, "message", function(from, topic, data)
      if I18N.hear(topic, data) and ST.visible then show_panel() end
      if topic == "aegis_actions" and type(data) == "table" and type(data.list) == "table" then
        ACTIONS[from] = data.list
        if ST.visible then show_panel() end       -- the same table again changes nothing
      elseif topic == "aegis_hotkeys" and ST.visible then
        ask()
      end
    end)
  end

  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[aegis_keys] shortcut card loaded (key: " .. CFG.TOGGLE_KEY .. ")")
  end
end

init()
