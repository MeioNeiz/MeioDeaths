-- One record per death. PLAYER_DEAD writes it at once from what we saw ourselves (hits from
-- UNIT_COMBAT, enemies targeting you, your last hostile target); the game's death recap
-- replaces killer and hits when it arrives for this death. The combat log is restricted
-- for addons on this client, so UNIT_COMBAT (no source, amounts may be secret) is the
-- fallback for hits.
--   rec = { t, level, zone, sub, mapID, x, y, killer, spell, how = "recap"|"nearby"|
--     "target", hits = { { ago, spell, source, amount, overkill, school, hp, env } },
--     hitsFrom = "recap"|"seen", attackers = { name = n }, ready = D.ReadyNow(),
--     pet = { name, dead, hp }, recap = id, back = "corpse"|"spirit"|"res", dead = secs }
local _, D = ...

local HITS, HIT_WINDOW, RECENT_TARGET = 5, 20, 30

local SCHOOLS = { [1] = "Physical", [2] = "Holy", [4] = "Fire", [8] = "Nature",
  [16] = "Frost", [32] = "Shadow", [64] = "Arcane" }

local function SchoolName(mask)
  if not mask then return nil end
  if SCHOOLS[mask] then return SCHOOLS[mask] end
  for bit, name in pairs(SCHOOLS) do
    if mask % (bit * 2) >= bit then return name end
  end
end
D.SchoolName = SchoolName

local seen = {}      -- last hits from UNIT_COMBAT, oldest first
local lastHostile    -- { name, at }
local pending        -- the record of the death we are still in
local spiritHealer   -- talked to the spirit healer since dying

local function HealthPct(unit)
  local hp, max = D.Call(UnitHealth, unit), D.Call(UnitHealthMax, unit)
  if hp and max and max > 0 then return math.floor(hp / max * 100 + 0.5) end
end

D.On("UNIT_COMBAT", function(unit, event, _, amount, schoolMask)
  if unit ~= "player" or event ~= "WOUND" then return end
  seen[#seen + 1] = { at = D.Clock(), amount = D.Val(amount), school = D.Val(schoolMask),
    hp = HealthPct("player") }
  if #seen > 12 then table.remove(seen, 1) end
end)

local function NoteTarget()
  if not D.Call(UnitExists, "target") or D.Call(UnitIsDead, "target") then return end
  if not D.Call(UnitCanAttack, "player", "target") then return end
  local name = D.Call(UnitName, "target")
  if name then lastHostile = { name = name, at = D.Clock() } end
end
D.On("PLAYER_TARGET_CHANGED", NoteTarget)
D.On("PLAYER_REGEN_DISABLED", NoteTarget)

-- enemies fighting you when you died: nameplates (and your target) aimed at you or with
-- you on their threat list
local function Attackers()
  local out, n, first = {}, 0, nil
  local units = { "target" }
  for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
  local counted = {}
  for _, unit in ipairs(units) do
    if D.Call(UnitExists, unit) and D.Call(UnitCanAttack, "player", unit)
      and not D.Call(UnitIsDead, unit) then
      local onMe = D.Call(UnitIsUnit, unit .. "target", "player")
        or D.Call(UnitThreatSituation, "player", unit) ~= nil
      local guid = D.Call(UnitGUID, unit) or unit
      local name = onMe and not counted[guid] and D.Call(UnitName, unit)
      if name then
        counted[guid] = true
        out[name] = (out[name] or 0) + 1
        n = n + 1
        first = first or name
      end
    end
  end
  return n > 0 and out or nil, first
end

local function SeenHits(clock)
  local hits = {}
  for i = #seen, 1, -1 do
    local h = seen[i]
    local ago = clock - h.at
    if ago > HIT_WINDOW or #hits >= HITS then break end
    hits[#hits + 1] = { ago = math.floor(ago * 10 + 0.5) / 10, amount = h.amount,
      school = SchoolName(h.school), hp = h.hp }
  end
  return hits
end

local function PetState()
  if not D.Call(UnitExists, "pet") then return nil end
  return { name = D.Call(UnitName, "pet"), dead = D.Call(UnitIsDead, "pet") or nil,
    hp = HealthPct("pet") }
end

local function Position(mapID)
  if not (mapID and C_Map and C_Map.GetPlayerMapPosition) then return end
  local pos = D.Call(C_Map.GetPlayerMapPosition, mapID, "player")
  if not pos then return end
  local x, y = D.Call(pos.GetXY, pos)
  if x and y then return math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10 end
end

---------------------------------------------------------------------------- recap
local function RecapID()
  local link = C_DeathRecap and D.Call(C_DeathRecap.GetRecapLink)
  return link and tonumber(link:match("death:(%d+)"))
end

local ENV = { DROWNING = "Drowning", FALLING = "Falling", FATIGUE = "Fatigue",
  FIRE = "Fire", LAVA = "Lava", SLIME = "Slime" }

local function RecapHit(e, maxHealth, deathAt)
  local event = D.Field(e, "event") or ""
  local spell, env = D.Field(e, "spellName"), nil
  if event == "SWING_DAMAGE" then
    spell = "Melee"
  elseif event == "ENVIRONMENTAL_DAMAGE" then
    local kind = (D.Field(e, "environmentalType") or ""):upper()
    env = ENV[kind] or "Environment"
    spell = env
  end
  local source = not D.Field(e, "hideCaster") and D.Field(e, "sourceName") or nil
  if source == "" then source = nil end
  local hp = D.Field(e, "currentHP")
  local stamp = D.Field(e, "timestamp")
  return {
    spell = spell, source = source, env = env,
    amount = D.Field(e, "amount"), overkill = D.Field(e, "overkill"),
    school = SchoolName(D.Field(e, "school")),
    hp = hp and maxHealth and maxHealth > 0 and math.floor(hp / maxHealth * 100 + 0.5) or nil,
    ago = stamp and deathAt and math.floor((deathAt - stamp) * 10 + 0.5) / 10 or nil,
  }
end

-- the recap is only ever the latest death's: take it when its ID is new and its hits are
-- from around this death (a death with no recap must not get the previous one's)
function D.ApplyRecap(rec, char)
  if rec.recap or not C_DeathRecap then return false end
  if not D.Call(C_DeathRecap.HasRecapEvents) then return false end
  local id = RecapID()
  if id and id == char.lastRecap then return false end
  local events = D.Call(C_DeathRecap.GetRecapEvents)
  if type(events) ~= "table" or #events == 0 then return false end
  local deathAt
  for _, e in ipairs(events) do
    local stamp = D.Field(e, "timestamp")
    if stamp and (not deathAt or stamp > deathAt) then deathAt = stamp end
  end
  local fresh = deathAt and math.abs(deathAt - rec.t) <= 120
  if deathAt and not fresh then return false end
  if not id and not deathAt then return false end
  local maxHealth = D.Call(C_DeathRecap.GetRecapMaxHealth)
  local hits = {}
  for i = 1, math.min(HITS, #events) do hits[i] = RecapHit(events[i], maxHealth, deathAt) end
  rec.hits, rec.hitsFrom, rec.recap = hits, "recap", id or true
  if id then char.lastRecap = id end
  local blow = hits[1]
  if blow and (blow.source or blow.env) then
    rec.killer, rec.spell, rec.how = blow.source or blow.env, blow.spell, "recap"
  end
  return true
end

---------------------------------------------------------------------------- the death
local listeners = {}
function D.OnDeath(fn) listeners[#listeners + 1] = fn end

local function Count(char, rec)
  char.total = (char.total or 0) + 1
  if rec.level then char.byLevel[rec.level] = (char.byLevel[rec.level] or 0) + 1 end
  if rec.zone then char.byZone[rec.zone] = (char.byZone[rec.zone] or 0) + 1 end
  for _, r in ipairs(rec.ready or {}) do
    char.unused[r.name] = (char.unused[r.name] or 0) + 1
  end
end

local function ChatLine(rec)
  if not D.Option("chat") then return end
  local text = "died to " .. (rec.killer or "something") .. " at level " .. (rec.level or "?")
  local times = rec.killer and D.KillerCounts(D.Char())[rec.killer]
  if times and times > 1 then text = text .. " (" .. times .. " times now)" end
  if rec.ready and #rec.ready > 0 then
    text = text .. " |cff999999- ready: " .. D.ReadyText(rec.ready, 3) .. "|r"
  end
  D.Print(text)
end

local function Finish(rec)
  for _, fn in ipairs(listeners) do pcall(fn, rec) end
  ChatLine(rec)
  if D.RefreshWindow then D.RefreshWindow() end
end

-- Forever fires PLAYER_DEAD twice per death, up to 3 s apart; RXP counts both, so the raw
-- count per level is kept too (D.ImportEarlier subtracts it from RXP's)
local DOUBLE = 10

function D.RecordDeath()
  local char = D.Char()
  local level = D.Call(UnitLevel, "player")
  if level then char.raw[level] = (char.raw[level] or 0) + 1 end
  if pending and not pending.back and D.Now() - pending.t <= DOUBLE then return end
  local clock = D.Clock()
  local mapID = C_Map and D.Call(C_Map.GetBestMapForUnit, "player")
  local rec = {
    t = D.Now(), level = level,
    zone = D.Call(GetRealZoneText) or D.Call(GetZoneText), mapID = mapID,
  }
  local sub = D.Call(GetSubZoneText)
  if sub and sub ~= "" and sub ~= rec.zone then rec.sub = sub end
  rec.x, rec.y = Position(mapID)
  local attackers, first = Attackers()
  rec.attackers = attackers
  rec.hits, rec.hitsFrom = SeenHits(clock), "seen"
  rec.ready = D.ReadyNow(char.class or select(2, D.Call(UnitClass, "player")))
  rec.pet = PetState()
  if first then
    rec.killer, rec.how = first, "nearby"
  elseif lastHostile and clock - lastHostile.at <= RECENT_TARGET then
    rec.killer, rec.how = lastHostile.name, "target"
  end
  Count(char, rec)
  table.insert(char.deaths, rec)
  while #char.deaths > D.KEEP do table.remove(char.deaths, 1) end
  wipe(seen)
  pending, spiritHealer = rec, false

  -- the recap can land a moment after PLAYER_DEAD
  if D.ApplyRecap(rec, char) then return Finish(rec) end
  local tries = { 0.5, 1.5, 3 }
  local function Try(i)
    if D.ApplyRecap(rec, char) or i >= #tries then return Finish(rec) end
    C_Timer.After(tries[i + 1] - tries[i], function() Try(i + 1) end)
  end
  C_Timer.After(tries[1], function() Try(1) end)
  return rec
end

D.On("PLAYER_DEAD", function() D.RecordDeath() end)

---------------------------------------------------------------------------- coming back
local function Back(how)
  if not pending then return end
  pending.back = how
  pending.dead = math.max(0, D.Now() - pending.t)
  pending = nil
  if D.RefreshWindow then D.RefreshWindow() end
end

D.On("CONFIRM_XP_LOSS", function() spiritHealer = true end)

-- PLAYER_ALIVE: released to a ghost, or brought back where you lay (resurrect, soulstone)
D.On("PLAYER_ALIVE", function()
  if pending and not D.Call(UnitIsGhost, "player") and not D.Call(UnitIsDead, "player") then
    Back("res")
  end
end)

D.On("PLAYER_UNGHOST", function() Back(spiritHealer and "spirit" or "corpse") end)

-- a /reload while dead: keep timing the last death
D.On("PLAYER_LOGIN", function()
  if not D.Call(UnitIsDeadOrGhost, "player") then return end
  local deaths = D.Char().deaths
  local last = deaths[#deaths]
  if last and not last.back and D.Now() - last.t < 3600 then pending = last end
end)
