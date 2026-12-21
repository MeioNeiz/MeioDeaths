-- The /deaths window: deaths per level (chart) and per zone, what was ready but unused,
-- then every kept death, newest first; hover one for its last hits.
local _, D = ...

local WIDTH, HEIGHT, ROWS, ROW_H = 620, 560, 8, 37
local CHART_W, CHART_H = 340, 96
local window, rows, offset = nil, {}, 0

local GOLD, MUTED, BAD = "|cffffd100", "|cff999999", "|cffff8080"

local function Sorted(map)
  local list = {}
  for k, n in pairs(map or {}) do list[#list + 1] = { k, n } end
  table.sort(list, function(a, b)
    if a[2] ~= b[2] then return a[2] > b[2] end
    return tostring(a[1]) < tostring(b[1])
  end)
  return list
end

---------------------------------------------------------------------------- hover
-- the kept deaths at one level or in one zone: killers, the other of zone and level, unused
local function GroupTooltip(self)
  if not D.Option("hover") then return end
  local field, value, total = self.field, self.value, self.total
  if not value or (total or 0) == 0 then return end
  local char = D.Char()
  local other = field == "level" and "zone" or "level"
  local kept, killers, others, unused = 0, {}, {}, {}
  for _, rec in ipairs(char.deaths) do
    if rec[field] == value then
      kept = kept + 1
      if rec.killer then killers[rec.killer] = (killers[rec.killer] or 0) + 1 end
      if rec[other] then others[rec[other]] = (others[rec[other]] or 0) + 1 end
      for _, r in ipairs(rec.ready or {}) do unused[r.name] = (unused[r.name] or 0) + 1 end
    end
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine((field == "level" and "Level " or "") .. value .. ": " .. total
    .. (total == 1 and " death" or " deaths"), 1, 1, 1)
  local function Section(title, map, prefix)
    local list = Sorted(map)
    if #list == 0 then return end
    GameTooltip:AddLine(title)
    for i = 1, math.min(3, #list) do
      GameTooltip:AddDoubleLine("  " .. prefix .. list[i][1], list[i][2], 1, 1, 1, 1, 0.5, 0.5)
    end
  end
  Section("Killed by", killers, "")
  Section(other == "zone" and "Where" or "At", others, other == "level" and "level " or "")
  Section("Ready but unused", unused, "")
  -- RXP's earlier deaths and those past the 200 kept are only counts
  if kept < total then
    GameTooltip:AddLine(kept == 0 and "No details kept for these"
      or ("Details from %d of them"):format(kept), 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

local function Hoverable(f, field)
  f.field = field
  f:SetScript("OnEnter", GroupTooltip)
  f:SetScript("OnLeave", GameTooltip_Hide)
end

---------------------------------------------------------------------------- chart
local function Bar(parent, i)
  parent.bars = parent.bars or {}
  local b = parent.bars[i]
  if b then return b end
  b = parent:CreateTexture(nil, "ARTWORK")
  b.count = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  b.count:SetPoint("BOTTOM", b, "TOP", 0, 1)
  b.label = parent:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  b.label:SetPoint("TOP", parent, "BOTTOMLEFT", 0, -2)
  b.hit = CreateFrame("Frame", nil, parent)
  Hoverable(b.hit, "level")
  parent.bars[i] = b
  return b
end

local function DrawLevels(char)
  local chart = window.levels
  local counts = D.LevelCounts(char)
  local lo, hi, peak, peakLvl = nil, nil, 0, nil
  for lvl, n in pairs(counts) do
    lo, hi = math.min(lo or lvl, lvl), math.max(hi or lvl, lvl)
    if n > peak or n == peak and peakLvl and lvl > peakLvl then peak, peakLvl = n, lvl end
  end
  local current = D.Call(UnitLevel, "player")
  if current and hi then hi = math.max(hi, current) end
  for _, b in ipairs(chart.bars or {}) do
    b:Hide(); b.count:Hide(); b.label:Hide(); b.hit:Hide()
  end
  chart.empty:SetShown(not lo)
  if not lo then return end
  lo = math.max(1, math.min(lo, hi - 9))
  local span = hi - lo + 1
  local slot = CHART_W / span
  local w = math.max(2, math.min(18, slot - 2))
  local labelEvery = span <= 20 and 2 or 5
  for i = 1, span do
    local lvl = lo + i - 1
    local n = counts[lvl] or 0
    local b = Bar(chart, i)
    local x = (i - 0.5) * slot
    local h = n > 0 and math.max(2, n / peak * (CHART_H - 14)) or 1
    b:ClearAllPoints()
    b:SetPoint("BOTTOM", chart, "BOTTOMLEFT", x, 0)
    b:SetSize(w, h)
    -- the whole column, not just the bar: a 1-death bar is a few pixels
    b.hit:ClearAllPoints()
    b.hit:SetPoint("BOTTOM", chart, "BOTTOMLEFT", x, 0)
    b.hit:SetSize(slot, CHART_H)
    b.hit.value, b.hit.total = lvl, n
    b.hit:EnableMouse(D.Option("hover")) -- off: the chart still drags the window
    b.hit:Show()
    if lvl == peakLvl then b:SetColorTexture(1, 0.38, 0.38, 0.95)
    elseif n > 0 then b:SetColorTexture(0.69, 0.56, 1, 0.85)
    else b:SetColorTexture(1, 1, 1, 0.12) end
    b:Show()
    if n > 0 and (n == peak or span <= 30) then
      b.count:SetText(n)
      b.count:Show()
    end
    local ends = lvl == lo or lvl == hi
    if ends or lvl % labelEvery == 0 and lvl - lo >= 2 and hi - lvl >= 2 then
      b.label:SetPoint("TOP", chart, "BOTTOMLEFT", x, -2)
      b.label:SetText(lvl)
      b.label:Show()
    end
  end
end

local function DrawZones(char)
  local list = Sorted(char and char.byZone)
  local box = window.zones
  local top = list[1] and list[1][2] or 1
  for i = 1, 5 do
    local line = box.lines[i]
    local z = list[i]
    if z then
      line.value, line.total = z[1], z[2]
      line:EnableMouse(D.Option("hover"))
      line.name:SetText(z[1])
      line.count:SetText(z[2])
      line.bar:SetWidth(math.max(2, z[2] / top * 150))
      line:Show()
    else
      line:Hide()
    end
  end
  box.empty:SetShown(#list == 0)
end

---------------------------------------------------------------------------- summary
local function Summary(char)
  local total = D.Total(char)
  if total == 0 then return "No deaths recorded yet." end
  local parts = { total .. (total == 1 and " death" or " deaths") }
  local lvl = Sorted(D.LevelCounts(char))[1]
  if lvl and lvl[2] > 1 then parts[#parts + 1] = "most at level " .. lvl[1] .. " (" .. lvl[2]
    .. ")" end
  local zone = Sorted(char.byZone)[1]
  if zone and zone[2] > 1 then parts[#parts + 1] = "in " .. zone[1] .. " (" .. zone[2] .. ")" end
  local text = parts[1]
  if parts[2] then text = text .. ", " .. table.concat(parts, " and ", 2) end
  return text .. "."
end

local function UnusedLine(char)
  local recorded = char and char.total or 0
  if recorded == 0 then
    return MUTED .. "What you had ready but didn't use shows from your next death.|r"
  end
  local list = Sorted(char.unused)
  if #list == 0 then return "Nothing ready was left unused in " .. recorded
    .. (recorded == 1 and " death." or " deaths.") end
  local parts = {}
  for i = 1, math.min(4, #list) do
    parts[#parts + 1] = list[i][1] .. " " .. BAD .. list[i][2] .. "|r"
  end
  return GOLD .. "Ready but unused|r in " .. recorded .. (recorded == 1 and " death: "
    or " deaths: ") .. table.concat(parts, ", ")
end

-- deaths a ready heal would have outlasted, then killers met more than once
local function KillersLine(char)
  local out = {}
  local lived = 0
  for _, rec in ipairs(char and char.deaths or {}) do
    local v = D.Verdict(rec)
    if v and v.lived then lived = lived + 1 end
  end
  if lived > 0 then
    out[1] = GOLD .. "A heal you had would have saved you|r " .. BAD .. lived .. "|r"
      .. (lived == 1 and " time" or " times")
  end
  local list, parts = Sorted(D.KillerCounts(char)), {}
  for i = 1, math.min(3, #list) do
    if list[i][2] < 2 then break end
    parts[#parts + 1] = list[i][1] .. " " .. BAD .. list[i][2] .. "|r"
  end
  if #parts > 0 then
    out[#out + 1] = GOLD .. "Killed you most:|r " .. table.concat(parts, ", ")
  end
  return table.concat(out, "   ")
end

---------------------------------------------------------------------------- list
local function RowTooltip(self)
  local rec = self.rec
  if not rec then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine("Level " .. (rec.level or "?") .. ", " .. D.Place(rec), 1, 1, 1)
  GameTooltip:AddLine(date("%d %b %H:%M", rec.t) .. (rec.x and ("  " .. rec.x .. ", " .. rec.y)
    or ""), 0.6, 0.6, 0.6)
  GameTooltip.meioShiftHint = true -- nothing more on Shift
  -- only the ready list can run long; hit lines stay one per line
  for _, line in ipairs(D.DeathLines(rec)) do
    GameTooltip:AddLine(line, 1, 1, 1, line:find("unused", 1, true) ~= nil
      or line:find("killing blow", 1, true) ~= nil)
  end
  GameTooltip:AddLine("Click: copy as text" .. (IsInGroup and IsInGroup()
    and " - Shift-click: post to group" or ""), 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function Row(i)
  local r = CreateFrame("Button", nil, window.Inset)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", 6, -4 - (i - 1) * ROW_H)
  r:SetPoint("RIGHT", -6, 0)
  r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  r.place = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  r.place:SetPoint("TOPLEFT", 4, -4)
  r.place:SetJustifyH("LEFT")
  r.when = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  r.when:SetPoint("TOPRIGHT", -4, -5)
  r.place:SetPoint("RIGHT", r.when, "LEFT", -6, 0)
  r.place:SetWordWrap(false)
  r.detail = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  r.detail:SetPoint("TOPLEFT", 4, -21)
  r.detail:SetPoint("RIGHT", -4, 0)
  r.detail:SetJustifyH("LEFT")
  r.detail:SetWordWrap(false)
  r:SetScript("OnEnter", RowTooltip)
  r:SetScript("OnLeave", GameTooltip_Hide)
  r:SetScript("OnClick", function(self) D.RowClick(self.rec) end)
  rows[i] = r
  return r
end

local function DrawList(char)
  local deaths = char and char.deaths or {}
  local n = #deaths
  offset = math.max(0, math.min(offset, n - ROWS))
  for i = 1, ROWS do
    local rec = deaths[n - offset - i + 1]
    local r = rows[i] or Row(i)
    r.rec = rec
    if rec then
      r.place:SetText(GOLD .. "Level " .. (rec.level or "?") .. "|r  |cffffffff" .. D.Place(rec)
        .. "|r")
      r.when:SetText(D.Ago(rec.t))
      local detail = D.KillerText(rec)
      if rec.ready and #rec.ready > 0 then
        detail = detail .. MUTED .. " - ready: |r" .. BAD .. D.ReadyText(rec.ready, 3) .. "|r"
      end
      r.detail:SetText(detail)
      r:Show()
    else
      r:Hide()
    end
  end
  window.count:SetText(n > ROWS and ("%d-%d of %d"):format(offset + 1,
    math.min(offset + ROWS, n), n) or "")
  window.empty:SetShown(n == 0)
  window.empty:SetText(D.Total(char) > 0
    and "Details start with your next death.\nThe counts above came from RXP's tracker."
    or "No deaths yet. Each one is written down here, quietly.")
end

function D.RefreshWindow()
  if not window or not window:IsShown() then return end
  local char = D.Char()
  window.summary:SetText(Summary(char))
  window.unused:SetText(UnusedLine(char))
  window.killers:SetText(KillersLine(char))
  DrawLevels(char)
  DrawZones(char)
  DrawList(char)
end

---------------------------------------------------------------------------- frame
local function Heading(parent, text)
  local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  fs:SetText(text)
  return fs
end

local function SavePosition()
  local point, _, rel, x, y = window:GetPoint(1)
  D.db.pos = { point, rel, x, y }
end

local function Create()
  window = CreateFrame("Frame", "MeioDeathsWindow", UIParent, "ButtonFrameTemplate")
  ButtonFrameTemplate_HidePortrait(window)
  local name = D.Call(UnitName, "player")
  if window.SetTitle then window:SetTitle(name and ("Deaths of " .. name) or "Deaths") end
  window:SetSize(WIDTH, HEIGHT)
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", function(self) self:StartMoving() end)
  window:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePosition()
  end)
  tinsert(UISpecialFrames, window:GetName())
  D.PlaceWindow()

  window.summary = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  window.summary:SetPoint("TOPLEFT", 18, -32)
  window.summary:SetPoint("RIGHT", -18, 0)
  window.summary:SetJustifyH("LEFT")

  local lh = Heading(window, "Deaths per level")
  lh:SetPoint("TOPLEFT", 18, -56)
  local chart = CreateFrame("Frame", nil, window)
  chart:SetSize(CHART_W, CHART_H)
  chart:SetPoint("TOPLEFT", lh, "BOTTOMLEFT", 2, -8)
  local axis = chart:CreateTexture(nil, "BACKGROUND")
  axis:SetColorTexture(1, 1, 1, 0.25)
  axis:SetPoint("BOTTOMLEFT", 0, -1)
  axis:SetPoint("BOTTOMRIGHT", 0, -1)
  axis:SetHeight(1)
  chart.empty = chart:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  chart.empty:SetPoint("CENTER")
  chart.empty:SetText("No deaths yet")
  window.levels = chart

  local zh = Heading(window, "Where")
  zh:SetPoint("TOPLEFT", 400, -56)
  local zones = CreateFrame("Frame", nil, window)
  zones:SetPoint("TOPLEFT", zh, "BOTTOMLEFT", 0, -6)
  zones:SetSize(200, CHART_H + 14)
  zones.lines = {}
  for i = 1, 5 do
    local line = CreateFrame("Frame", nil, zones)
    line:SetSize(200, 20)
    line:SetPoint("TOPLEFT", 0, -(i - 1) * 21)
    Hoverable(line, "zone")
    line.bar = line:CreateTexture(nil, "BACKGROUND")
    line.bar:SetPoint("BOTTOMLEFT", 0, 1)
    line.bar:SetHeight(3)
    line.bar:SetColorTexture(0.69, 0.56, 1, 0.7)
    line.name = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    line.name:SetPoint("TOPLEFT", 0, -2)
    line.name:SetPoint("RIGHT", -28, 0)
    line.name:SetJustifyH("LEFT")
    line.name:SetWordWrap(false)
    line.count = line:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    line.count:SetPoint("TOPRIGHT", 0, -2)
    zones.lines[i] = line
  end
  zones.empty = zones:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  zones.empty:SetPoint("TOPLEFT", 0, -2)
  zones.empty:SetWidth(200)
  zones.empty:SetJustifyH("LEFT")
  zones.empty:SetText("Zones show from your next death.")
  window.zones = zones

  window.unused = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.unused:SetPoint("TOPLEFT", 18, -194)
  window.unused:SetPoint("RIGHT", -18, 0)
  window.unused:SetJustifyH("LEFT")
  window.unused:SetWordWrap(false)
  window.killers = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  window.killers:SetPoint("TOPLEFT", 18, -210)
  window.killers:SetPoint("RIGHT", -18, 0)
  window.killers:SetJustifyH("LEFT")
  window.killers:SetWordWrap(false)

  window.Inset:ClearAllPoints()
  window.Inset:SetPoint("TOPLEFT", 8, -228)
  window.Inset:SetPoint("BOTTOMRIGHT", -8, 30)
  window.Inset:EnableMouseWheel(true)
  window.Inset:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, offset - delta)
    D.RefreshWindow()
  end)

  window.empty = window.Inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  window.empty:SetPoint("CENTER")
  window.count = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  window.count:SetPoint("BOTTOMRIGHT", -14, 10)

  local hint = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 14, 10)
  hint:SetText("Hover a death for its last hits, click to copy it. Scroll for older ones.")

  window:SetScript("OnShow", function()
    offset = 0
    D.RefreshWindow()
  end)
  window:Hide()
end

function D.PlaceWindow()
  if not window then return end
  window:ClearAllPoints()
  local pos = D.db.pos --[[@as any]]
  if pos then window:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else window:SetPoint("CENTER") end
end

function D.ToggleWindow()
  if not window then Create() end
  window:SetShown(not window:IsShown())
end

function D.ShowWindow()
  if not window then Create() end
  window:Show()
  D.RefreshWindow()
end
