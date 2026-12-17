require("T6.HUD.InGameMenus")
require("T6.UnifiedFriends")
if CoD.isMultiplayer and not CoD.isZombie then
	require("T6.XPBar")
end
CoD.Class = {}

CoD.Class.DisableChooseTeam = function ()
	if CoD.Class.GametypeSettings.allowInGameTeamChange == 1 then
		return false
	end
	if CoD.Class.GametypeSettings.allowSpectating == 1 then
		return false
	end
	return true
end

CoD.Class.DisableChooseClass = function ()
	return CoD.Class.GametypeSettings.disableClassSelection == 1
end

CoD.Class.IsChooseTeamAvailable = function ()
	if CoD.isZombie and CoD.Class.GametypeSettings.teamCount < 2 then
		return false
	end
	if CoD.Class.GametypeSettings.allowInGameTeamChange == 0 and CoD.Class.GametypeSettings.allowSpectating == 0 then
		return false
	end
	return true
end

CoD.Class.AddButton = function (IngameMenuWidget, ButtonName, MenuName, f3_arg3)
	local NewButton = IngameMenuWidget.buttonList:addButton(ButtonName)
	NewButton:setActionEventName(MenuName)
	if f3_arg3 == true then
		NewButton:disable()
	end
	return NewButton
end

CoD.Class.ChooseClassButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:saveState()
	IngameMenuWidget:openMenu("changeclass", ClientInstance.controller)
	IngameMenuWidget:close()
end

CoD.Class.OptionsButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:saveState()
	IngameMenuWidget:openMenu("OptionsMenu", ClientInstance.controller)
	IngameMenuWidget:close()
end

CoD.Class.EndGameButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:openPopup("EndGamePopup", ClientInstance.controller)
end

-- firing_range mod: MAP RESTART (host only) restarts the map with the map_restart command
CoD.Class.MapRestartButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:processEvent({
		name = "button_prompt_back",
		controller = ClientInstance.controller
	})
	Engine.Exec(ClientInstance.controller, "map_restart")
end

-- firing_range mod: HUD ON/OFF hides score, ammo, minimap, team icons etc. (the crosshair stays).
-- The map's script (scripts/mp/firing_range_match.gsc) gets it as a menu response and keeps the
-- player's hud_visible flag off; it also sets fr_hud_hidden, which this label reads.
CoD.Class.HudToggleButtonPressed = function (IngameMenuWidget, ClientInstance)
	Engine.SendMenuResponse(ClientInstance.controller, "firing_range", "toggle_hud")
	IngameMenuWidget:processEvent({
		name = "button_prompt_back",
		controller = ClientInstance.controller
	})
end

-- firing_range mod: EXPOSURE 1..9, DEFAULT (5) = the map's own look. The selector sets fr_exposure, the
-- callback saves it (seta) and the map's script (scripts/mp/firing_range_match.gsc) applies it.
CoD.Class.ExposureChanged = function (choice)
	if choice ~= nil and choice.value ~= nil then
		CoD.Class.SetExposure(choice.value)
	end
end

CoD.Class.ExposureLabel = function (value)
	if value == 5 then
		return "DEFAULT"
	end
	return tostring(value)
end

-- sets the dvar now (Engine.Exec only runs at the end of the frame, too late for the selector,
-- which then fell back to its first choice, 1) and saves it
CoD.Class.SetExposure = function (value)
	Engine.SetDvar("fr_exposure", value)
	Engine.Exec(0, "seta fr_exposure " .. value)
end

CoD.Class.AddExposure = function (IngameMenuWidget, LocalClientIndex)
	-- one time: an earlier version saved 1 by mistake, so start from DEFAULT again
	if UIExpression.DvarString(nil, "fr_exposure_v") ~= "2" then
		CoD.Class.SetExposure(5)
		Engine.SetDvar("fr_exposure_v", "2")
		Engine.Exec(0, "seta fr_exposure_v 2")
	end
	local current = UIExpression.DvarInt(nil, "fr_exposure")
	if UIExpression.DvarString(nil, "fr_exposure") == "" or current < 1 or current > 9 then
		CoD.Class.SetExposure(5)
	end
	local ok = false
	if pcall ~= nil then
		ok = pcall(function ()
			local selector = IngameMenuWidget.buttonList:addDvarLeftRightSelector(LocalClientIndex, "EXPOSURE", "fr_exposure", "Increases or decreases brightness of map.")
			for value = 1, 9 do
				selector:addChoice(LocalClientIndex, CoD.Class.ExposureLabel(value), value, nil, CoD.Class.ExposureChanged)
			end
		end)
	end
	if not ok then
		-- fallback: a button that steps through 1..9
		local value = UIExpression.DvarInt(nil, "fr_exposure")
		CoD.Class.AddButton(IngameMenuWidget, "EXPOSURE: " .. CoD.Class.ExposureLabel(value), "bo2kit_exposureStep")
	end
end

CoD.Class.ExposureStepPressed = function (IngameMenuWidget, ClientInstance)
	local value = UIExpression.DvarInt(nil, "fr_exposure") + 1
	if value > 9 then
		value = 1
	end
	CoD.Class.SetExposure(value)
	IngameMenuWidget:processEvent({
		name = "button_prompt_back",
		controller = ClientInstance.controller
	})
end

-- Aim Trainer (built into the firing_range mod): opens its LUI menu (ui_mp/t6/aimtrainer.lua)
CoD.Class.AimTrainerButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:saveState()
	IngameMenuWidget:openMenu("aimtrainer", ClientInstance.controller)
	IngameMenuWidget:close()
end

CoD.Class.ResumeGameButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:processEvent({
		name = "button_prompt_back",
		controller = ClientInstance.controller
	})
end

CoD.Class.ChooseTeamButtonPressed = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:saveState()
	IngameMenuWidget:openMenu("team_marinesopfor", ClientInstance.controller)
	IngameMenuWidget:close()
end

CoD.Class.ButtonPromptFriendsMenu = function (IngameMenuWidget, ClientInstance)
	IngameMenuWidget:saveState()
	local f11_local0 = IngameMenuWidget:openMenu("FriendsList", ClientInstance.controller)
	f11_local0:setPreviousMenu("class")
	IngameMenuWidget:close()
end

CoD.Class.PrepareClassButtonList = function (LocalClientIndex, IngameMenuWidget)
	local f12_local0 = CoD.SplitscreenScaler.new(nil, 1.5)
	f12_local0:setLeftRight(true, false, 0, 0)
	f12_local0:setTopBottom(true, false, 0, 0)
	IngameMenuWidget:addElement(f12_local0)
	IngameMenuWidget.buttonList = CoD.ButtonList.new({
		leftAnchor = true,
		rightAnchor = false,
		left = 0,
		right = CoD.ButtonList.DefaultWidth,
		topAnchor = true,
		bottomAnchor = false,
		top = CoD.Menu.TitleHeight,
		bottom = CoD.Menu.TitleHeight + 720
	})
	f12_local0:addElement(IngameMenuWidget.buttonList)
	if CoD.isZombie ~= true and CoD.AimTrainer ~= nil and UIExpression.DvarString(nil, "mapname") == "firing_range" then
		CoD.Class.AddButton(IngameMenuWidget, "WARM UP", "open_aimTrainer")
	end
	if CoD.isZombie == true then
		if Engine.CanPauseZombiesGame() and CoD.canLeaveGame(LocalClientIndex) then
			CoD.Class.AddButton(IngameMenuWidget, Engine.Localize("MENU_RESUMEGAME_CAPS"), "soloResumeGame")
		end
	else
		if UIExpression.Team(LocalClientIndex, "name") ~= "TEAM_SPECTATOR" and CoD.IsWagerMode() == false then
			CoD.Class.AddButton(IngameMenuWidget, Engine.Localize("MPUI_CHOOSE_CLASS_BUTTON_CAPS"), "open_chooseClass", CoD.Class.DisableChooseClass())
		end
	end
	if UIExpression.IsVisibilityBitSet(LocalClientIndex, CoD.BIT_ROUND_END_KILLCAM) == 0 and UIExpression.IsVisibilityBitSet(LocalClientIndex, CoD.BIT_FINAL_KILLCAM) == 0 and CoD.Class.IsChooseTeamAvailable() then
		CoD.Class.AddButton(IngameMenuWidget, Engine.Localize("MPUI_CHANGE_TEAM_BUTTON_CAPS"), "open_chooseTeam", CoD.Class.DisableChooseTeam())
	end
	CoD.Class.AddButton(IngameMenuWidget, Engine.Localize("MENU_OPTIONS_CAPS"), "open_options")
	if CoD.isZombie == false and CoD.isHost() then
		CoD.Class.AddButton(IngameMenuWidget, "MAP RESTART", "bo2kit_mapRestart")
	end
	if CoD.isZombie == false and UIExpression.DvarString(nil, "mapname") == "firing_range" then
		if UIExpression.DvarInt(nil, "fr_hud_hidden") == 1 then
			CoD.Class.AddButton(IngameMenuWidget, "HUD: OFF", "bo2kit_hudToggle")
		else
			CoD.Class.AddButton(IngameMenuWidget, "HUD: ON", "bo2kit_hudToggle")
		end
		CoD.Class.AddExposure(IngameMenuWidget, LocalClientIndex)
	end
	if CoD.canLeaveGame(LocalClientIndex) then
		if CoD.isHost() then
			CoD.Class.AddButton(IngameMenuWidget, Engine.Localize("MENU_END_GAME_CAPS"), "open_endGamePopup")
		else
			CoD.Class.AddButton(IngameMenuWidget, Engine.Localize("MENU_LEAVE_GAME_CAPS"), "open_endGamePopup")
		end
	end
	if not IngameMenuWidget:restoreState() then
		IngameMenuWidget.buttonList:processEvent({
			name = "gain_focus_skip_disabled"
		})
	end
end

LUI.createMenu.class = function (LocalClientIndex)
	if CoD.Class.GametypeSettings == nil then
		CoD.Class.GametypeSettings = {
			teamCount = Engine.GetGametypeSetting("teamCount"),
			allowSpectating = Engine.GetGametypeSetting("allowSpectating"),
			allowInGameTeamChange = Engine.GetGametypeSetting("allowInGameTeamChange"),
			disableClassSelection = Engine.GetGametypeSetting("disableClassSelection")
		}
	end
	local ClassMenuHeader = "MPUI_PAUSE_MENU"
	if CoD.isZombie == true then
		ClassMenuHeader = "MENU_ZOMBIES_CAPS"
	end
	local IngameMenuWidget = CoD.InGameMenu.New("class", LocalClientIndex, UIExpression.ToUpper(nil, Engine.Localize(ClassMenuHeader)))
	Engine.PlaySound("uin_main_pause")
	IngameMenuWidget:addButtonPrompts()
	CoD.Class.PrepareClassButtonList(LocalClientIndex, IngameMenuWidget)
	IngameMenuWidget:registerEventHandler("open_chooseClass", CoD.Class.ChooseClassButtonPressed)
	IngameMenuWidget:registerEventHandler("open_chooseTeam", CoD.Class.ChooseTeamButtonPressed)
	IngameMenuWidget:registerEventHandler("open_aimTrainer", CoD.Class.AimTrainerButtonPressed)
	IngameMenuWidget:addFriendsButton()
	IngameMenuWidget:registerEventHandler("button_prompt_friends", CoD.Class.ButtonPromptFriendsMenu)
	IngameMenuWidget:registerEventHandler("open_options", CoD.Class.OptionsButtonPressed)
	IngameMenuWidget:registerEventHandler("open_endGamePopup", CoD.Class.EndGameButtonPressed)
	IngameMenuWidget:registerEventHandler("bo2kit_mapRestart", CoD.Class.MapRestartButtonPressed)
	IngameMenuWidget:registerEventHandler("bo2kit_hudToggle", CoD.Class.HudToggleButtonPressed)
	IngameMenuWidget:registerEventHandler("bo2kit_exposureStep", CoD.Class.ExposureStepPressed)
	if CoD.isZombie == true then
		IngameMenuWidget:registerEventHandler("soloResumeGame", CoD.Class.ResumeGameButtonPressed)
	end
	local Mapname = UIExpression.TableLookup(LocalClientIndex, UIExpression.GetCurrentMapTableName(), 0, UIExpression.DvarString(nil, "mapname"), 3)
	local f13_local10 = CoD.SplitscreenScaler.new(nil, CoD.SplitscreenMultiplier)
	f13_local10:setLeftRight(false, true, 0, 0)
	f13_local10:setTopBottom(true, true, CoD.Menu.TitleHeight, -CoD.Menu.TitleHeight)
	IngameMenuWidget:addElement(f13_local10)
	if CoD.isZombie == false and not Engine.IsShoutcaster(LocalClientIndex) then
		local MapnameText = LUI.UIText.new()
		MapnameText:setLeftRight(false, true, -300, 0)
		MapnameText:setTopBottom(true, false, 0, CoD.textSize.Condensed)
		MapnameText:setFont(CoD.fonts.Condensed)
		MapnameText:setAlignment(LUI.Alignment.Left)
		MapnameText:setRGB(CoD.trueOrange.r, CoD.trueOrange.g, CoD.trueOrange.b)
		MapnameText:setText(Engine.Localize(Mapname .. "_CAPS"))
		f13_local10:addElement(MapnameText)
		local LocationText = LUI.UIText.new()
		LocationText:setLeftRight(false, true, -300, 0)
		LocationText:setTopBottom(true, false, CoD.textSize.Condensed, CoD.textSize.Condensed + CoD.textSize.Default)
		LocationText:setFont(CoD.fonts.Default)
		LocationText:setAlignment(LUI.Alignment.Left)
		LocationText:setText(Engine.Localize(Mapname .. "_LOC"))
		f13_local10:addElement(LocationText)
		CoD.Compass.AddInGameMap(f13_local10, LocalClientIndex, {
			leftAnchor = false,
			rightAnchor = true,
			left = -300,
			right = 0,
			topAnchor = true,
			bottomAnchor = false,
			top = CoD.textSize.Condensed + CoD.textSize.Default,
			bottom = CoD.textSize.Condensed + CoD.textSize.Default + 300
		})
		local f13_local15 = CoD.textSize.Condensed + CoD.textSize.Default + 300
		local GametypeText = LUI.UIText.new()
		GametypeText:setLeftRight(false, true, -300, 0)
		GametypeText:setTopBottom(true, false, f13_local15, f13_local15 + CoD.textSize.Condensed)
		GametypeText:setFont(CoD.fonts.Condensed)
		GametypeText:setAlignment(LUI.Alignment.Left)
		GametypeText:setText(UIExpression.GametypeName())
		GametypeText:setRGB(CoD.trueOrange.r, CoD.trueOrange.g, CoD.trueOrange.b)
		f13_local10:addElement(GametypeText)
		local f13_local17 = f13_local15 + CoD.textSize.Condensed
		local GametypeDescription = LUI.UIText.new()
		GametypeDescription:setLeftRight(false, true, -300, 0)
		GametypeDescription:setTopBottom(true, false, f13_local17, f13_local17 + CoD.textSize.Default)
		GametypeDescription:setFont(CoD.fonts.Default)
		GametypeDescription:setAlignment(LUI.Alignment.Left)
		GametypeDescription:setText(UIExpression.GametypeDescription())
		f13_local10:addElement(GametypeDescription)
	end
	if CoD.isZombie == false and not Engine.IsShoutcaster(LocalClientIndex) and UIExpression.IsGuest(LocalClientIndex) == 0 and Engine.GameModeIsMode(CoD.GAMEMODE_PUBLIC_MATCH) == true and CoD.CanRankUp(LocalClientIndex) == true then
		local f13_local14 = -10 - CoD.ButtonPrompt.Height
		local XPBarWidget = LUI.UIElement.new()
		XPBarWidget:setLeftRight(false, false, -(CoD.Menu.Width / 2), CoD.Menu.Width / 2)
		XPBarWidget:setTopBottom(false, true, f13_local14 - 40, f13_local14)
		IngameMenuWidget:addElement(XPBarWidget)
		local f13_local15 = LUI.UIImage.new()
		f13_local15:setLeftRight(true, true, 1, -1)
		f13_local15:setTopBottom(true, true, 1, -1)
		f13_local15:setRGB(0, 0, 0)
		f13_local15:setAlpha(0.6)
		XPBarWidget:addElement(f13_local15)
		XPBarWidget.border = CoD.Border.new(1, 1, 1, 1, 0.1)
		XPBarWidget:addElement(XPBarWidget.border)
		local XPBar = CoD.XPBar.New(nil, LocalClientIndex, CoD.Menu.Width - 20)
		XPBar:setLeftRight(true, true, 10, -10)
		XPBar:setTopBottom(true, true, 0, 0)
		XPBarWidget:addElement(XPBar)
		XPBar:processEvent({
			name = "animate_xp_bar",
			duration = 0
		})
	end
	return IngameMenuWidget
end

-- Aim Trainer menus (built into the firing_range mod). Guarded so a problem there can never break the pause menu.
if CoD.isZombie ~= true then
	if pcall ~= nil then
		pcall(require, "T6.AimTrainer")
	else
		require("T6.AimTrainer")
	end
end

-- firing_range mod: Options > Controls > Look gets RAW SENSITIVITY (the sensitivity dvar in 0.01 steps;
-- Plutonium's MOUSE SENSITIVITY snaps to 0.5) and RAW INPUT (Plutonium's raw_input) unless that tab
-- already has a raw_input row. Wraps whatever CreateLookTab is loaded (Plutonium's own), so the rest of
-- the menu stays theirs. The same code is in ui/t6/mainlobby.lua and ui_mp/t6/hud/class.lua.
FiringRange_HasDvarRow = function (element, name, depth)
	if element == nil or depth > 6 then
		return false
	end
	if type(element) == "table" then
		for key, value in pairs(element) do
			if value == name and type(key) == "string" then
				return true
			end
		end
	end
	local child = element:getFirstChild()
	while child ~= nil do
		if FiringRange_HasDvarRow(child, name, depth + 1) then
			return true
		end
		child = child:getNextSibling()
	end
	return false
end

FiringRange_AddMouseRows = function (list, controller)
	local ok, found = pcall(FiringRange_HasDvarRow, list, "raw_input", 0)
	if not (ok and found) then
		local raw = list:addDvarLeftRightSelector(controller, "RAW INPUT", "raw_input", "Raw mouse input (no Windows mouse acceleration). Takes effect after you restart the game.")
		raw:addChoice(controller, Engine.Localize("MENU_DISABLED_CAPS"), 0)
		raw:addChoice(controller, Engine.Localize("MENU_ENABLED_CAPS"), 1)
	end
	local sens = list:addDvarLeftRightSlider(controller, "RAW SENSITIVITY", "sensitivity", 0.01, 30, "Exact mouse sensitivity in 0.01 steps (use the left and right arrow keys for small changes).")
	sens:setNumericDisplayFormatString("%.2f")
	sens:setRoundToFraction(0.01)
	sens:setBarSpeed(0.0005)
end

FiringRange_WrapLookTab = function ()
	if CoD.OptionsControls == nil then
		pcall(require, "T6.Menus.OptionsControls")
	end
	if CoD.OptionsControls == nil or CoD.OptionsControls.CreateLookTab == nil or CoD.OptionsControls.FiringRangeWrapped then
		return
	end
	CoD.OptionsControls.FiringRangeWrapped = true
	local original = CoD.OptionsControls.CreateLookTab
	CoD.OptionsControls.CreateLookTab = function (lookTab, localClientIndex)
		local container = original(lookTab, localClientIndex)
		if lookTab ~= nil and lookTab.buttonList ~= nil then
			pcall(FiringRange_AddMouseRows, lookTab.buttonList, localClientIndex)
		end
		return container
	end
end

if CoD.isPC == true and pcall ~= nil then
	pcall(FiringRange_WrapLookTab)
end
