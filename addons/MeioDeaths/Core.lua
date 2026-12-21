-- MeioDeaths: a quiet log of every death, read later in /deaths. Record.lua writes a record
-- at PLAYER_DEAD (and upgrades it when the game's death recap arrives), Ready.lua lists
-- what was ready but unused, API.lua is the read-only MeioDeathsAPI, Window.lua draws /deaths.
--   MeioDeathsDB = { options, pos, chars = { ["Name-Realm"] = char } }
--   char = { class, total, byLevel = { [lvl] = n }, byZone = { [zone] = n },
--     unused = { [name] = n }, earlier = { [lvl] = n } (RXP's counts from before us),
--     raw = { [lvl] = n } (PLAYER_DEAD events, both of Forever's double), rxp = 2 once
--     imported, deaths = { newest last, at most KEEP } }
local addonName, D = ...
MeioDeaths = D

D.TITLE = "MeioDeaths"
D.KEEP = 200

-- scenarios swap in fixed clocks
function D.Now() return time() end
function D.Clock() return GetTime() end

function D.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffb090ff" .. D.TITLE .. ":|r " .. msg)
end

-- Every game read goes through these two: on this client unit names, amounts and cooldowns
-- can be secret values (can't be compared, stored or concatenated), and a restricted call
-- can throw. A secret or failed read comes back nil.
local canaccess = canaccessvalue or function() return true end
function D.Val(v)
  if v == nil then return nil end
  local ok, yes = pcall(canaccess, v)
  if ok and yes then return v end
end

function D.Call(fn, ...)
  if type(fn) ~= "function" then return end
  local ok, a, b, c, d = pcall(fn, ...)
  if not ok then return end
  return D.Val(a), D.Val(b), D.Val(c), D.Val(d)
end

function D.Field(t, key)
  if type(t) ~= "table" then return nil end
  local ok, v = pcall(function() return t[key] end)
  if ok then return D.Val(v) end
end

local events = CreateFrame("Frame")
local handlers = {}
function D.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    events:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end
events:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do fn(...) end
end)

D.OPTIONS = {
  chat = { label = "one chat line when you die", default = false },
  tooltip = { label = "killer on tooltips", default = false },
  hover = { label = "killers on the chart", default = false },
}

function D.Option(key)
  local v = D.db and D.db.options[key]
  if v == nil then return D.OPTIONS[key].default end
  return v
end

function D.SetOption(key, on)
  D.db.options[key] = on
  if D.RefreshWindow then D.RefreshWindow() end
end

function D.CharKey(name, realm)
  name = name or D.Call(UnitName, "player") or "?"
  realm = realm or D.Call(GetNormalizedRealmName) or D.Call(GetRealmName) or "?"
  return name .. "-" .. realm:gsub("%s", "")
end

function D.Char(key)
  key = key or D.CharKey()
  local c = D.db.chars[key]
  if not c then
    c = { total = 0, byLevel = {}, byZone = {}, unused = {}, deaths = {}, raw = {} }
    D.db.chars[key] = c
  end
  return c
end

local function Uncount(char, rec)
  local function Down(t, k)
    if k and t[k] then t[k] = t[k] > 1 and t[k] - 1 or nil end
  end
  char.total = math.max(0, (char.total or 1) - 1)
  Down(char.byLevel, rec.level)
  Down(char.byZone, rec.zone)
  for _, r in ipairs(rec.ready or {}) do Down(char.unused, r.name) end
end

-- 0.1.0 saved both of Forever's double PLAYER_DEAD (the second without the recap, with the
-- way back): fold each pair into one record and count the death once
function D.FoldDoubles(char)
  if char.raw then return end
  char.raw = {}
  for lvl, n in pairs(char.byLevel or {}) do char.raw[lvl] = n end
  local kept = {}
  for _, rec in ipairs(char.deaths or {}) do
    local prev = kept[#kept]
    if prev and not prev.back and rec.t and prev.t and rec.t - prev.t <= 10 then
      if rec.recap and not prev.recap then
        prev.hits, prev.hitsFrom, prev.recap = rec.hits, rec.hitsFrom, rec.recap
        prev.killer, prev.spell, prev.how = rec.killer, rec.spell, rec.how
      elseif not prev.killer then
        prev.killer, prev.how = rec.killer, rec.how
      end
      prev.attackers = prev.attackers or rec.attackers
      prev.back, prev.dead = rec.back, rec.dead
      Uncount(char, rec)
    else
      kept[#kept + 1] = rec
    end
  end
  char.deaths = kept
end

D.On("ADDON_LOADED", function(name)
  if name ~= addonName then return end
  MeioDeathsDB = MeioDeathsDB or {}
  D.db = MeioDeathsDB
  D.db.options = D.db.options or {}
  D.db.chars = D.db.chars or {}
  for _, char in pairs(D.db.chars) do D.FoldDoubles(char) end
end)

-- RXP counts deaths per level; take them once so the chart starts with the deaths from
-- before MeioDeaths was installed (no details, just counts)
local function RXPLevels()
  local data = RXPCTrackingData
  if type(data) ~= "table" or type(data.profiles) ~= "table" then return end
  local name, realm = D.Call(UnitName, "player"), D.Call(GetRealmName)
  if not name then return end
  local keys = type(data.profileKeys) == "table" and data.profileKeys or {}
  local profile = realm and (keys[name .. " " .. realm] or keys[name .. " - " .. realm])
  -- Forever's realm reads differ (RXP saved "Logjammer", GetRealmName can be empty or the
  -- server's name); RXPCTrackingData is per character, so one key with our name is ours
  if not profile then
    for k, v in pairs(keys) do
      if type(k) == "string" and k:sub(1, #name + 1) == name .. " " then
        if profile then return end
        profile = v
      end
    end
  end
  local p = profile and data.profiles[profile]
  return type(p) == "table" and type(p.levels) == "table" and p.levels or nil
end

-- RXP kept counting after we were installed: take off the deaths we recorded (raw, as RXP
-- counts Forever's double event too). Retried each login until RXP's data is found.
function D.ImportEarlier(char)
  if char.rxp then return end
  if char.imported and char.earlier then
    char.rxp, char.imported = 2, nil
    return
  end
  local levels = RXPLevels()
  if not levels then return end
  char.rxp, char.imported = 2, nil
  local earlier, n = {}, 0
  for lvl, rec in pairs(levels) do
    local count = type(rec) == "table" and tonumber(rec.deaths)
    if type(lvl) == "number" and count then
      count = count - (char.raw[lvl] or 0)
      if count > 0 then earlier[lvl], n = count, n + count end
    end
  end
  if n > 0 then char.earlier = earlier end
end

D.On("PLAYER_LOGIN", function()
  local char = D.Char()
  char.class = select(2, D.Call(UnitClass, "player")) or char.class
  D.ImportEarlier(char)
end)

---------------------------------------------------------------------------- slash
local function Cmd(text) return "|cffffd100" .. text .. "|r" end
local function OnOff(on) return on and "|cff80ff80on|r" or "|cffff8080off|r" end
local function Now(key) return " (now " .. (D.Option(key) and "on" or "off") .. ")" end

-- "/deaths" unless another addon has it (Death Tracker Forever does): two owners of one
-- command leave it to load order which one runs
local SHORT, LONG = "/deaths", "/meiodeaths"
local slash = SHORT
function D.Slash(rest) return rest and (slash .. " " .. rest) or slash end

local HELP = {
  { "", "open the death log" },
  { "last", "the last death in chat: killer, last hits, what was ready" },
  { "share", "post your last death to group chat" },
  { "chat on||off", function() return "one chat line when you die" .. Now("chat") end },
  { "tooltip on||off", function()
    return "\"Killed you N times\" on the killer's tooltip" .. Now("tooltip") end },
  { "hover on||off", function()
    return "point at a level or zone in the log for who killed you there" .. Now("hover") end },
  { "reset", "put the window back in the middle" },
}

local function Help()
  D.Print("a quiet log of your deaths: killer, last hits, what you had ready")
  for _, h in ipairs(HELP) do
    local text = h[2]
    if type(text) == "function" then text = text() end
    local word = h[1] --[[@as string]]
    local cmd = word == "" and D.Slash() or D.Slash(word)
    DEFAULT_CHAT_FRAME:AddMessage("  " .. Cmd(cmd) .. " - " .. text)
  end
  DEFAULT_CHAT_FRAME:AddMessage("  Settings: Esc > Options > AddOns > " .. D.TITLE .. " ("
    .. Cmd(D.Slash("settings")) .. ")")
end

local function OptionCmd(key, word, typed)
  local on
  if word == "on" then on = true
  elseif word == "off" then on = false
  elseif word == "" then on = not D.Option(key)
  else
    D.Print('unknown command "' .. typed .. '"')
    return Help()
  end
  D.SetOption(key, on)
  D.Print(D.OPTIONS[key].label .. " " .. OnOff(on))
end

function D.ResetPosition()
  D.db.pos = nil
  if D.PlaceWindow then D.PlaceWindow() end
  D.Print("window moved back to the middle")
end

local commands = {
  help = Help,
  ["?"] = Help,
  last = function() D.PrintLast() end,
  share = function() D.ShareToGroup() end,
  chat = function(rest) return OptionCmd("chat", rest:lower(), "chat " .. rest) end,
  tooltip = function(rest) return OptionCmd("tooltip", rest:lower(), "tooltip " .. rest) end,
  hover = function(rest) return OptionCmd("hover", rest:lower(), "hover " .. rest) end,
  reset = function() D.ResetPosition() end,
  settings = function() D.OpenSettings() end,
  options = function() D.OpenSettings() end,
}

local function Slash(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "" then return D.ToggleWindow() end
  local fn = commands[cmd]
  if fn then return fn(rest) end
  D.Print('unknown command "' .. cmd .. '"')
  Help()
end

local function TakenElsewhere(word)
  for key in pairs(SlashCmdList) do
    if key ~= "MEIODEATHS" then
      local i = 1
      while _G["SLASH_" .. key .. i] do
        local s = _G["SLASH_" .. key .. i]
        if type(s) == "string" and s:lower() == word then return true end
        i = i + 1
      end
    end
  end
  return false
end

-- addons that load before us have their commands by now; Ace addons add theirs at login
local function ClaimShort()
  if not TakenElsewhere(SHORT) then return end
  slash = LONG
  SLASH_MEIODEATHS2 = nil
  if hash_SlashCmdList and hash_SlashCmdList[SHORT:upper()] == Slash then
    hash_SlashCmdList[SHORT:upper()] = nil
  end
end

SLASH_MEIODEATHS1 = LONG
SLASH_MEIODEATHS2 = SHORT
SlashCmdList.MEIODEATHS = Slash
ClaimShort()
D.On("PLAYER_LOGIN", function() C_Timer.After(0, ClaimShort) end)

function MeioDeaths_OnAddonCompartmentClick() D.ToggleWindow() end
