-- Sharing a death: one plain line for group chat (/deaths share, Shift-click a row) or a
-- box to copy it from (click a row). And the opt-in killer line on mob and player
-- tooltips.
local _, D = ...

local MAX_CHAT = 255

local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function Ordinal(n)
  local tens, last = n % 100, n % 10
  if tens >= 11 and tens <= 13 then return n .. "th" end
  return n .. (last == 1 and "st" or last == 2 and "nd" or last == 3 and "rd" or "th")
end

-- "Died at level 33 in Duskwood - Raven Hill to Skeletal Raider (Rend), the 3rd time.
-- Ready but unused: Healthstone, Fear. My Healthstone would have saved me."
function D.ShareText(rec, char)
  local text = "Died at level " .. (rec.level or "?") .. " in " .. D.Place(rec)
  if rec.killer then
    text = text .. " to " .. Plain(D.KillerText(rec))
    local times = D.KillerCounts(char or D.Char())[rec.killer]
    if times and times > 1 then text = text .. ", the " .. Ordinal(times) .. " time" end
  end
  text = text .. "."
  if rec.ready and #rec.ready > 0 then
    text = text .. " Ready but unused: " .. D.ReadyText(rec.ready, 4) .. "."
    local v = D.Verdict(rec)
    if v and v.lived then text = text .. " My " .. v.name .. " would have saved me." end
  end
  if #text > MAX_CHAT then text = text:sub(1, MAX_CHAT - 3) .. "..." end
  return text
end

local function GroupChannel()
  local instance = LE_PARTY_CATEGORY_INSTANCE
  if IsInGroup and instance and IsInGroup(instance) then return "INSTANCE_CHAT" end
  if IsInRaid and IsInRaid() then return "RAID" end
  if IsInGroup and IsInGroup() then return "PARTY" end
end

function D.ShareToGroup(rec)
  rec = rec or D.Char().deaths[#D.Char().deaths]
  if not rec then return D.Print("no deaths recorded yet on this character") end
  local channel = GroupChannel()
  if not channel then
    D.Print("not in a group; click a death in " .. D.Slash() .. " to copy it as text")
    return
  end
  local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
  send(D.ShareText(rec), channel)
end

---------------------------------------------------------------------------- copy box
local box

local function Box()
  if box then return box end
  box = CreateFrame("Frame", "MeioDeathsCopy", UIParent, "BackdropTemplate")
  box:SetSize(460, 92)
  box:SetPoint("CENTER", 0, 120)
  box:SetFrameStrata("FULLSCREEN_DIALOG")
  box:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32,
    edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
  box:EnableMouse(true)
  box.title = box:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  box.title:SetPoint("TOP", 0, -14)
  box.title:SetText("Ctrl+C to copy, Esc to close")
  box.edit = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
  box.edit:SetPoint("TOPLEFT", 22, -36)
  box.edit:SetPoint("RIGHT", -18, 0)
  box.edit:SetHeight(22)
  box.edit:SetAutoFocus(true)
  box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
  box.edit:SetScript("OnEnterPressed", function() box:Hide() end)
  -- the text stays what it was: typing would only lose it
  box.edit:SetScript("OnTextChanged", function(self, user)
    if user then self:SetText(box.text or ""); self:HighlightText() end
  end)
  box.close = CreateFrame("Button", nil, box, "UIPanelCloseButton")
  box.close:SetPoint("TOPRIGHT", -2, -2)
  box.hint = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  box.hint:SetPoint("BOTTOM", 0, 14)
  tinsert(UISpecialFrames, "MeioDeathsCopy")
  return box
end

function D.ShowCopy(rec)
  local b = Box()
  b.text = D.ShareText(rec)
  b.hint:SetText(GroupChannel() and "Shift-click a death to post it to your group"
    or "Plain text, for Discord or a guild post")
  b:Show()
  b.edit:SetText(b.text)
  b.edit:SetFocus()
  b.edit:HighlightText()
end

-- a row of the death log: click copies, Shift-click posts to the group
function D.RowClick(rec)
  if not rec then return end
  if IsShiftKeyDown() then return D.ShareToGroup(rec) end
  D.ShowCopy(rec)
end

---------------------------------------------------------------------------- tooltips
local function OnUnitTooltip(tt)
  if tt ~= GameTooltip or not D.db or not D.Option("tooltip") then return end
  local ok, name = pcall(tt.GetUnit, tt)
  name = ok and D.Val(name)
  if type(name) ~= "string" or name == "" then return end
  local times = D.KillerCounts(D.Char())[name]
  if not times then return end
  tt:AddLine(times == 1 and "Killed you once" or ("Killed you " .. times .. " times"),
    1, 0.5, 0.5)
end

D.On("PLAYER_LOGIN", function()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum
    and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
  end
end)
