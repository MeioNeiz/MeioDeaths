-- What you had ready but didn't use: read at PLAYER_DEAD, so a potion drunk in the fight is
-- on cooldown and drops out. Items for everyone, defensives per class. Spell IDs are every
-- rank this client teaches (client SkillLineAbility via MeioDing's SpellData); a rank you
-- know counts, the cooldown is shared.
local _, D = ...

-- label, item IDs (best first)
D.ITEMS = {
  { "Healthstone", { 9421, 19012, 19013, 5510, 19010, 19011, 5509, 19008, 19009, 5511,
    19006, 19007, 5512, 19004, 19005 } },
  { "Healing Potion", { 13446, 3928, 1710, 929, 858, 118 } },
}

-- least each heals on Forever (client SpellEffect: base x (1 - variance / 2)); Forever's
-- Healthstones heal 20% more than Classic's
D.HEALS = {
  [9421] = 1440, [19012] = 1320, [19013] = 1440, [5510] = 960, [19010] = 880, [19011] = 960,
  [5509] = 600, [19008] = 550, [19009] = 600, [5511] = 300, [19006] = 275, [19007] = 300,
  [5512] = 120, [19004] = 110, [19005] = 120,
  [13446] = 1050, [3928] = 700, [1710] = 455, [929] = 280, [858] = 140, [118] = 70,
}

D.SPELLS = {
  WARLOCK = {
    { "Death Coil", { 6789, 17925, 17926 } },
    { "Howl of Terror", { 5484, 17928 } },
    { "Fear", { 5782, 6213, 6215 } },
    { "Shadow Ward", { 6229, 11739, 11740 } },
  },
  MAGE = {
    { "Ice Block", { 11958 } },
    { "Frost Nova", { 122, 865, 6131, 10230 } },
    { "Blink", { 1953 } },
  },
  PRIEST = {
    { "Desperate Prayer", { 13908, 19236, 19238, 19240, 19241, 19242, 19243 } },
    { "Psychic Scream", { 8122, 8124, 10888, 10890 } },
    { "Power Word: Shield", { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 } },
  },
  ROGUE = {
    { "Evasion", { 5277 } },
    { "Vanish", { 1856, 1857 } },
    { "Gouge", { 1776, 1777, 8629, 11285, 11286 } },
    { "Sprint", { 2983, 8696, 11305 } },
  },
  WARRIOR = {
    { "Shield Wall", { 871 } },
    { "Last Stand", { 12975 } },
    { "Retaliation", { 20230 } },
    { "Intimidating Shout", { 5246 } },
  },
  HUNTER = {
    { "Feign Death", { 5384 } },
    { "Deterrence", { 19263 } },
  },
  PALADIN = {
    { "Divine Shield", { 642, 1020 } },
    { "Divine Protection", { 498, 5573 } },
    { "Lay on Hands", { 633, 2800, 10310 } },
    { "Blessing of Protection", { 1022, 5599, 10278 } },
  },
  DRUID = {
    { "Barkskin", { 22812 } },
    { "Frenzied Regeneration", { 22842 } },
  },
}

-- a cooldown no longer than the global one is ready
local GCD = 1.6

local function ItemCooldown(id)
  local fn = C_Container and C_Container.GetItemCooldown or GetItemCooldown
  local start, duration = D.Call(fn, id)
  return start, duration
end

local function SpellCooldown(id)
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = D.Call(C_Spell.GetSpellCooldown, id)
    return D.Field(info, "startTime"), D.Field(info, "duration")
  end
  return D.Call(GetSpellCooldown, id)
end

-- true ready, false on cooldown, nil when the game won't say (secret)
local function IsReady(start, duration, now)
  if start == nil or duration == nil then return nil end
  if start == 0 or duration <= GCD then return true end
  return start + duration - now <= GCD
end

local function Known(id)
  return D.Call(IsPlayerSpell, id) or D.Call(IsSpellKnown, id) or false
end

-- { { name, kind = "item"|"spell", id, count } } for what was ready; nothing held or known
-- is left out, so is anything on cooldown
function D.ReadyNow(class)
  local now, out = D.Clock(), {}
  for _, entry in ipairs(D.ITEMS) do
    local count, best = 0, nil
    for _, id in ipairs(entry[2]) do
      local n = D.Call(C_Item and C_Item.GetItemCount or GetItemCount, id) or 0
      if n > 0 then
        count = count + n
        best = best or id
      end
    end
    local start, duration
    if best then start, duration = ItemCooldown(best) end
    if best and IsReady(start, duration, now) ~= false then
      out[#out + 1] = { name = entry[1], kind = "item", id = best, count = count }
    end
  end
  for _, entry in ipairs(D.SPELLS[class or ""] or {}) do
    local id
    for i = #entry[2], 1, -1 do
      if Known(entry[2][i]) then id = entry[2][i] break end
    end
    local start, duration
    if id then start, duration = SpellCooldown(id) end
    if id and IsReady(start, duration, now) ~= false then
      out[#out + 1] = { name = entry[1], kind = "spell", id = id }
    end
  end
  return out
end

-- "Healthstone, Healing Potion x2, Death Coil"
function D.ReadyText(ready, max)
  local parts = {}
  for i, r in ipairs(ready or {}) do
    if max and i > max then
      parts[#parts + 1] = "+" .. (#ready - max)
      break
    end
    parts[#parts + 1] = r.name .. ((r.count or 0) > 1 and (" x" .. r.count) or "")
  end
  return table.concat(parts, ", ")
end
