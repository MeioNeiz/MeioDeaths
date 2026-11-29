-- MeioDeathsAPI: read-only counts and records for other Meio addons (MeioStats per level,
-- MeioDing on the card, MeioAlts per character). Everything returned is a copy.
-- Counts include RXP's per-level counts from before MeioDeaths was installed.
local _, D = ...

local function Copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = Copy(x) end
  return t
end

local function CharOf(key)
  return D.db and D.db.chars[key or D.CharKey()]
end

-- per level: recorded deaths plus the earlier counts, without double counting the level
-- the import happened at (its earlier count is what RXP had seen until then)
function D.LevelCounts(char)
  local out = {}
  if not char then return out end
  for lvl, n in pairs(char.earlier or {}) do out[lvl] = n end
  for lvl, n in pairs(char.byLevel or {}) do out[lvl] = (out[lvl] or 0) + n end
  return out
end

function D.Total(char)
  if not char then return 0 end
  local n = char.total or 0
  for _, e in pairs(char.earlier or {}) do n = n + e end
  return n
end

local API = { version = 1 }
_G.MeioDeathsAPI = API

-- every death this character (or "Name-Realm") has, including earlier RXP counts
function API.GetCount(charKey) return D.Total(CharOf(charKey)) end

function API.GetCountAtLevel(level, charKey)
  return D.LevelCounts(CharOf(charKey))[level] or 0
end

function API.GetCountsByLevel(charKey) return D.LevelCounts(CharOf(charKey)) end

-- recorded deaths only (RXP's earlier counts have no zone)
function API.GetCountsByZone(charKey)
  local char = CharOf(charKey)
  return Copy(char and char.byZone or {})
end

-- times each item or spell was ready but unused at a death: { ["Healthstone"] = 9 }
function API.GetUnusedCounts(charKey)
  local char = CharOf(charKey)
  return Copy(char and char.unused or {})
end

-- newest first, at most n (default all kept)
function API.GetDeaths(n, charKey)
  local char, out = CharOf(charKey), {}
  if not char then return out end
  for i = #char.deaths, math.max(1, #char.deaths - (n or #char.deaths) + 1), -1 do
    out[#out + 1] = Copy(char.deaths[i])
  end
  return out
end

-- { ["Name-Realm"] = total } for every character seen on this account
function API.GetCharacters()
  local out = {}
  for key, char in pairs(D.db and D.db.chars or {}) do out[key] = D.Total(char) end
  return out
end

function API.GetCharacterKey() return D.CharKey() end

-- { [killer] = n } over the kept deaths
function API.GetKillers(charKey) return D.KillerCounts(CharOf(charKey)) end

-- fn(record copy) after each death, once the recap is in (or given up on)
function API.RegisterCallback(fn)
  if type(fn) == "function" then D.OnDeath(function(rec) fn(Copy(rec)) end) end
end

---------------------------------------------------------------------------- text
function D.Ago(t)
  local s = math.max(0, D.Now() - (t or 0))
  if s < 60 then return "just now" end
  if s < 3600 then return math.floor(s / 60) .. "m ago" end
  if s < 86400 then return math.floor(s / 3600) .. "h ago" end
  return math.floor(s / 86400) .. "d ago"
end

function D.Duration(sec)
  if not sec then return nil end
  sec = math.floor(sec + 0.5)
  if sec >= 3600 then
    return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor(sec / 60) % 60)
  end
  if sec >= 60 then return ("%dm %02ds"):format(math.floor(sec / 60), sec % 60) end
  return sec .. "s"
end

function D.Place(rec)
  return (rec.zone or "Unknown") .. (rec.sub and (" - " .. rec.sub) or "")
end

function D.KillerText(rec)
  if not rec.killer then return "|cff999999unknown|r" end
  local text = rec.killer
  if rec.spell and rec.spell ~= rec.killer then text = text .. " (" .. rec.spell .. ")" end
  return text
end

-- "Skeletal Raider: Melee 85, 40%" / "Shadow 120"
function D.HitText(h)
  local what = h.spell or h.school or "Hit"
  local text = (h.source and (h.source .. ": ") or "") .. what
  if h.amount then text = text .. " " .. h.amount end
  if h.overkill and h.overkill > 0 then text = text .. " |cffff8080(overkill " .. h.overkill
    .. ")|r" end
  return text
end

local BACK = { corpse = "ran back to your corpse", spirit = "spirit healer",
  res = "resurrected" }
function D.BackText(rec)
  local how = rec.back and BACK[rec.back]
  if not how then return nil end
  local dead = D.Duration(rec.dead)
  return dead and (how .. " after " .. dead) or how
end

local function Add(lines, text) lines[#lines + 1] = text end

function D.KillerCounts(char)
  local out = {}
  for _, rec in ipairs(char and char.deaths or {}) do
    if rec.killer then out[rec.killer] = (out[rec.killer] or 0) + 1 end
  end
  return out
end

-- Would the biggest heal you had ready have outlasted the killing blow? Only with the
-- recap's overkill; a heal counts at its least. { name, heal, over, lived } or nil
function D.Verdict(rec)
  local blow = rec.hitsFrom == "recap" and rec.hits and rec.hits[1]
  local over = blow and blow.overkill
  if not over or over < 0 then return nil end
  local best
  for _, r in ipairs(rec.ready or {}) do
    local heal = r.kind == "item" and D.HEALS[r.id]
    if heal and (not best or heal > best.heal) then best = { name = r.name, heal = heal } end
  end
  if not best then return nil end
  best.over, best.lived = over, best.heal > over
  return best
end

function D.VerdictText(v)
  if v.lived then
    return "|cffff8080Would have lived:|r your " .. v.name .. " heals " .. v.heal
      .. ", the killing blow was " .. v.over .. " over"
  end
  return "|cff999999Your " .. v.name .. " (" .. v.heal .. ") wouldn't have covered the "
    .. "killing blow (" .. v.over .. " over)|r"
end

-- the lines of one death, used by /deaths last and the row tooltip
function D.DeathLines(rec, char)
  local lines = {}
  Add(lines, "Killed by " .. D.KillerText(rec) .. (rec.how == "target"
    and " |cff999999(your target)|r" or rec.how == "nearby" and " |cff999999(fighting you)|r"
    or ""))
  if rec.attackers then
    local parts = {}
    for name, n in pairs(rec.attackers) do parts[#parts + 1] = name .. (n > 1 and (" x" .. n)
      or "") end
    table.sort(parts)
    if #parts > 1 then Add(lines, "Fighting you: " .. table.concat(parts, ", ")) end
  end
  if rec.hits and #rec.hits > 0 then
    Add(lines, rec.hitsFrom == "recap" and "Last hits:" or
      "Last hits |cff999999(seen by MeioDeaths, no recap)|r:")
    for i, h in ipairs(rec.hits) do
      local tail = {}
      if i == 1 and rec.hitsFrom == "recap" then
        tail[1] = "killing blow"
      else
        if h.ago then tail[#tail + 1] = h.ago .. "s before" end
        if h.hp then tail[#tail + 1] = h.hp .. "% health" end
      end
      Add(lines, "  " .. D.HitText(h) .. (#tail > 0 and (" |cff999999" .. table.concat(tail,
        ", ") .. "|r") or ""))
    end
  end
  if rec.ready and #rec.ready > 0 then
    Add(lines, "|cffff8080Ready but unused:|r " .. D.ReadyText(rec.ready))
    local v = D.Verdict(rec)
    if v then Add(lines, D.VerdictText(v)) end
  else
    Add(lines, "|cff999999Nothing ready was left unused.|r")
  end
  if rec.pet then
    Add(lines, "Pet: " .. (rec.pet.name or "pet") .. (rec.pet.dead and " (dead)"
      or rec.pet.hp and (" (" .. rec.pet.hp .. "% health)") or ""))
  end
  local times = rec.killer and D.KillerCounts(char or D.Char())[rec.killer]
  if times and times > 1 then
    Add(lines, "|cff999999" .. rec.killer .. " has killed you " .. times .. " times.|r")
  end
  local back = D.BackText(rec)
  if back then Add(lines, "|cff999999" .. back:gsub("^%l", string.upper) .. "|r") end
  return lines
end

function D.PrintLast()
  local deaths = D.Char().deaths
  local rec = deaths[#deaths]
  if not rec then return D.Print("no deaths recorded yet on this character") end
  D.Print("level " .. (rec.level or "?") .. ", " .. D.Place(rec) .. ", " .. D.Ago(rec.t))
  for _, line in ipairs(D.DeathLines(rec)) do
    DEFAULT_CHAT_FRAME:AddMessage("  " .. line)
  end
end
