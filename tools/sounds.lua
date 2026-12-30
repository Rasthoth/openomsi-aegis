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
