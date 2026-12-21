-- Settings panel (Esc > Options > AddOns > MeioDeaths, or /deaths settings): the chat
-- toggle in the same words as /deaths chat, then the window buttons.
local _, D = ...

local category

local function Register()
  if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory(D.TITLE)
  if Settings.RegisterProxySetting and Settings.CreateCheckbox then
    local setting = Settings.RegisterProxySetting(category, "MEIODEATHS_CHAT",
      Settings.VarType.Boolean, "Chat line on death", D.OPTIONS.chat.default,
      function() return D.Option("chat") end, function(v) D.SetOption("chat", v) end)
    Settings.CreateCheckbox(category, setting, "Off: every death is written down quietly"
      .. " and you read it later in " .. D.Slash() .. ". On: one chat line when you die with the"
      .. " killer and what you had ready (" .. D.Slash("chat on||off") .. ").")
    local tip = Settings.RegisterProxySetting(category, "MEIODEATHS_TOOLTIP",
      Settings.VarType.Boolean, "Killer on tooltips", D.OPTIONS.tooltip.default,
      function() return D.Option("tooltip") end, function(v) D.SetOption("tooltip", v) end)
    Settings.CreateCheckbox(category, tip, "On: a mob or player that has killed you says so"
      .. " on its tooltip, \"Killed you 3 times\" (" .. D.Slash("tooltip on||off") .. ").")
    local hover = Settings.RegisterProxySetting(category, "MEIODEATHS_HOVER",
      Settings.VarType.Boolean, "Killers on the chart", D.OPTIONS.hover.default,
      function() return D.Option("hover") end, function(v) D.SetOption("hover", v) end)
    Settings.CreateCheckbox(category, hover, "On: in the death log, point at a level's bar or"
      .. " a zone for who killed you there most, where, and what you had ready but unused ("
      .. D.Slash("hover on||off") .. ").")
  end
  if layout and CreateSettingsButtonInitializer then
    layout:AddInitializer(CreateSettingsButtonInitializer("Death log", "Open",
      function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        D.ShowWindow()
      end, "Close Settings and open the death log (same as " .. D.Slash() .. ").", true))
    layout:AddInitializer(CreateSettingsButtonInitializer("Window position", "Reset",
      D.ResetPosition, "Put the death log back in the middle of the screen (same as "
      .. D.Slash("reset") .. ").", true))
  end
  Settings.RegisterAddOnCategory(category)
end

D.On("PLAYER_LOGIN", function()
  local ok, err = pcall(Register)
  if not ok then geterrorhandler()(err) end
end)

function D.OpenSettings()
  if category then
    Settings.OpenToCategory(category:GetID())
  else
    D.Print("the Settings panel isn't available; " .. D.Slash("help") .. " lists every command")
  end
end
