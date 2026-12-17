-- Aim Trainer LUI menus (Plutonium T6 multiplayer), built into the firing_range map mod
--
--   LUI.createMenu.aimtrainer           tabbed menu (Pause menu > AIM TRAINER): RUN, BOTS, SETTINGS, STATS
--   LUI.createMenu.aimtrainer_results   scorecard, opened by GSC after a run
--
-- One drill: enemy bots strafing in the map's bot spawn area. All settings are at_* dvars
-- shared with the GSC scripts. Selectors and sliders write their dvar the moment they change,
-- and the GSC live editor picks that up within 0.1 s: the zone markers and the bots move while
-- the menu is still open. Commands go to GSC with Engine.SendMenuResponse(controller,
-- "aimtrainer", <command>) and arrive there as the "menuresponse" notify. Values are saved
-- with "seta" so they persist.

CoD.AimTrainer = {}
CoD.AimTrainer.Version = "4.1.0-fr"
CoD.AimTrainer.CurrentTabIndex = nil
CoD.AimTrainer.Cyan = { r = 0.35, g = 0.9, b = 1 }

-- tells GSC that the LUI menus are loaded (results go to the popup instead of the HUD card)
Engine.Exec(0, "set at_lui " .. CoD.AimTrainer.Version)

CoD.AimTrainer.ConfigDvars = {
	"at_cfg_ver",
	"at_duration", "at_countdown",
	"at_bot_count", "at_bot_health", "at_bot_delay", "at_bot_zone",
	"at_bot_move", "at_bot_speed", "at_bot_width", "at_bot_switch", "at_bot_antimirror",
	"at_bot_jump", "at_bot_crouch", "at_bot_turn",
	"at_ammo", "at_handling", "at_hitmarker", "at_dmgnums", "at_sounds", "at_arena_markers", "at_pause_timer",
	"at_killfeed", "at_stack", "at_pace", "fr_exposure"
}
CoD.AimTrainer.HealthLabels = { "1 HP", "50 HP", "100 HP", "250 HP", "500 HP", "750 HP", "1000 HP", "UNLIMITED" }
CoD.AimTrainer.LengthLabels = { "30 SECONDS", "60 SECONDS", "FREEPLAY" }
-- personal bests per run length and bot health (at_pb_<length>_<health>), the best timed
-- run's score once a second for the PB pace bar (at_pace_<length>_<health>), and the older
-- single best per health (at_pb_bots<health>, carried over to 60 seconds by GSC)
for h = 0, #CoD.AimTrainer.HealthLabels - 1 do
	table.insert(CoD.AimTrainer.ConfigDvars, "at_pb_bots" .. h)
	for l = 0, 2 do
		table.insert(CoD.AimTrainer.ConfigDvars, "at_pb_" .. l .. "_" .. h)
	end
	for l = 0, 1 do
		table.insert(CoD.AimTrainer.ConfigDvars, "at_pace_" .. l .. "_" .. h)
	end
end

-- ---------------------------------------------------------------- helpers

CoD.AimTrainer.Dvar = function (name)
	return UIExpression.DvarString(nil, name)
end

CoD.AimTrainer.Send = function (controller, command)
	Engine.SendMenuResponse(controller, "aimtrainer", command)
end

CoD.AimTrainer.Snapshot = function ()
	local snap = {}
	local list = CoD.AimTrainer.ConfigDvars
	for i = 1, #list do
		snap[list[i]] = CoD.AimTrainer.Dvar(list[i])
	end
	return snap
end

CoD.AimTrainer.Changed = function (snap)
	if snap == nil then
		return true
	end
	local list = CoD.AimTrainer.ConfigDvars
	for i = 1, #list do
		if snap[list[i]] ~= CoD.AimTrainer.Dvar(list[i]) then
			return true
		end
	end
	return false
end

CoD.AimTrainer.SaveOne = function (controller, name)
	local value = CoD.AimTrainer.Dvar(name)
	if value ~= nil and value ~= "" then
		Engine.Exec(controller, "seta " .. name .. " \"" .. value .. "\"")
	end
end

-- current bot health label, for personal bests
CoD.AimTrainer.HealthIndex = function ()
	local h = tonumber(CoD.AimTrainer.Dvar("at_bot_health")) or 2
	if h < 0 or h > #CoD.AimTrainer.HealthLabels - 1 then
		h = 2
	end
	return h
end

-- current run length (0 30 s, 1 60 s, 2 freeplay)
CoD.AimTrainer.LengthIndex = function ()
	local l = tonumber(CoD.AimTrainer.Dvar("at_duration")) or 1
	if l < 0 or l > 2 then
		l = 1
	end
	return l
end

CoD.AimTrainer.Best = function (l, h)
	local v = CoD.AimTrainer.Dvar("at_pb_" .. l .. "_" .. h)
	if v == nil or v == "" then
		v = "0"
	end
	return v
end

-- seta every setting so it is written to the config
CoD.AimTrainer.Persist = function (controller)
	local list = CoD.AimTrainer.ConfigDvars
	for i = 1, #list do
		CoD.AimTrainer.SaveOne(controller, list[i])
	end
end

-- leaving the menu: save, end the live preview, apply what changed
CoD.AimTrainer.Leave = function (menu, controller)
	CoD.AimTrainer.Persist(controller)
	CoD.AimTrainer.Send(controller, "editor_off")
	if CoD.AimTrainer.Changed(menu.snapshot) then
		CoD.AimTrainer.Send(controller, "apply")
		menu.snapshot = CoD.AimTrainer.Snapshot()
	end
end

CoD.AimTrainer.CloseAll = function (menu, event)
	CoD.InGameMenu.BackButtonPressed(menu, event)
end

CoD.AimTrainer.Enum = function (list, controller, label, dvar, hint, choices)
	local selector = list:addDvarLeftRightSelector(controller, label, dvar, hint)
	for i = 1, #choices do
		selector:addChoice(controller, choices[i], i - 1)
	end
	return selector
end

CoD.AimTrainer.Slider = function (list, controller, label, dvar, min, max, step, format, hint)
	local slider = list:addDvarLeftRightSlider(controller, label, dvar, min, max, hint)
	slider:setNumericDisplayFormatString(format)
	slider:setRoundToFraction(step)
	slider:setBarSpeed(step / (max - min))
	return slider
end

CoD.AimTrainer.Action = function (list, label, hint, eventName)
	local button = list:addButton(label, hint)
	button:setActionEventName(eventName)
	return button
end

CoD.AimTrainer.Info = function (list, label)
	local button = list:addButton(label)
	button:disable()
	return button
end

CoD.AimTrainer.NewTab = function (tab)
	local container = LUI.UIContainer.new()
	local list = CoD.Options.CreateButtonList()
	tab.buttonList = list
	container:addElement(list)
	return container, list
end

-- section title inside a tab (a plain text row: the cursor skips it)
CoD.AimTrainer.Header = function (list, text)
	local ok = false
	if pcall ~= nil then
		ok = pcall(function ()
			local row = LUI.UIElement.new()
			row:setLeftRight(true, true, 0, 0)
			row:setTopBottom(true, false, 0, CoD.textSize.Default + 4)
			local label = LUI.UIText.new()
			label:setLeftRight(true, true, 6, 0)
			label:setTopBottom(false, true, -CoD.textSize.Default, 0)
			label:setFont(CoD.fonts.Default)
			label:setAlignment(LUI.Alignment.Left)
			label:setRGB(CoD.AimTrainer.Cyan.r, CoD.AimTrainer.Cyan.g, CoD.AimTrainer.Cyan.b)
			label:setText(text)
			row:addElement(label)
			list:addElement(row)
		end)
	end
	if not ok then
		CoD.AimTrainer.Info(list, "- " .. text .. " -")
	end
end

-- ---------------------------------------------------------------- tabs

CoD.AimTrainer.CreateRunTab = function (tab, controller)
	local container, list = CoD.AimTrainer.NewTab(tab)
	CoD.AimTrainer.Action(list, "START", "Start a run, or start over. In game: hold Use.", "at_start")
	CoD.AimTrainer.Action(list, "STOP", "End the run now and show your score.", "at_stop")
	CoD.AimTrainer.Header(list, "RUN")
	CoD.AimTrainer.Enum(list, controller, "LENGTH", "at_duration", "How long a run lasts. Freeplay runs until you press STOP. Each length keeps its own personal best.", CoD.AimTrainer.LengthLabels)
	CoD.AimTrainer.Enum(list, controller, "COUNTDOWN", "at_countdown", "A 3 second countdown before the run starts.", { "OFF", "ON" })
	return container
end

CoD.AimTrainer.CreateBotsTab = function (tab, controller)
	local container, list = CoD.AimTrainer.NewTab(tab)
	CoD.AimTrainer.Header(list, "BOTS")
	CoD.AimTrainer.Slider(list, controller, "NUMBER OF BOTS", "at_bot_count", 1, 10, 1, "%.0f", "How many bots strafe at once (1 to 10).")
	CoD.AimTrainer.Enum(list, controller, "HEALTH", "at_bot_health", "Damage a bot takes before it goes down. Unlimited: bots never go down and your score is damage x accuracy.", CoD.AimTrainer.HealthLabels)
	CoD.AimTrainer.Slider(list, controller, "RESPAWN DELAY", "at_bot_delay", 0, 5, 0.25, "%.2f", "Seconds a bot stays gone after you take it down.")
	CoD.AimTrainer.Enum(list, controller, "DISTANCE", "at_bot_zone", "Which third of the spawn area the bots use: the near, middle or far part. Red markers show it while this menu is open. FREE ROAM and STATIC use the whole area.", { "CLOSE", "MIDDLE", "FAR" })
	CoD.AimTrainer.Header(list, "MOVEMENT")
	CoD.AimTrainer.Enum(list, controller, "STYLE", "at_bot_move", "LINEAR: side to side, end to end. RANDOM: changes direction at random. REACTIVE: also dodges when you aim at it. FREE ROAM: bots move all around the spawn area. STATIC: bots stand still on random spots of the spawn area and come back on a new random spot when you take them down.", { "LINEAR", "RANDOM", "REACTIVE", "FREE ROAM", "STATIC" })
	CoD.AimTrainer.Slider(list, controller, "SPEED", "at_bot_speed", 60, 320, 10, "%.0f", "Units per second. A player running with an assault rifle is about 190.")
	CoD.AimTrainer.Slider(list, controller, "STRAFE LENGTH", "at_bot_width", 64, 800, 16, "%.0f", "How far a bot goes side to side (not used by FREE ROAM or STATIC).")
	CoD.AimTrainer.Enum(list, controller, "DIRECTION CHANGES", "at_bot_switch", "How often bots turn around (FREE ROAM: how often they pick a new spot). VERY OFTEN adds quick A-D taps.", { "RARE", "NORMAL", "OFTEN", "VERY OFTEN" })
	CoD.AimTrainer.Enum(list, controller, "COUNTER-STRAFE", "at_bot_antimirror", "Bots tend to move the opposite way to your own strafe, which is harder to track.", { "OFF", "ON" })
	CoD.AimTrainer.Header(list, "EXTRA MOVES")
	CoD.AimTrainer.Enum(list, controller, "JUMPING", "at_bot_jump", "How often bots jump while they strafe.", { "OFF", "LOW", "MEDIUM", "HIGH" })
	CoD.AimTrainer.Enum(list, controller, "CROUCHING", "at_bot_crouch", "Bots crouch and stand up while they strafe.", { "OFF", "ON" })
	CoD.AimTrainer.Enum(list, controller, "BOTS LOOK AT", "at_bot_turn", "YOU: bots always face you. WHERE THEY RUN: bots turn toward the way they move.", { "YOU", "WHERE THEY RUN" })
	return container
end

CoD.AimTrainer.CreateSettingsTab = function (tab, controller)
	local container, list = CoD.AimTrainer.NewTab(tab)
	CoD.AimTrainer.Header(list, "WEAPON")
	CoD.AimTrainer.Enum(list, controller, "AMMO", "at_ammo", "BOTTOMLESS CLIP refills your magazine on every shot. INFINITE RESERVE keeps reloads.", { "NORMAL", "BOTTOMLESS CLIP", "INFINITE RESERVE" })
	CoD.AimTrainer.Enum(list, controller, "HANDLING", "at_handling", "COMPETITIVE adds Toughness (no flinch), fast weapon swaps and unlimited sprint.", { "STANDARD", "COMPETITIVE" })
	CoD.AimTrainer.Header(list, "FEEDBACK")
	CoD.AimTrainer.Enum(list, controller, "HITMARKER", "at_hitmarker", "Hitmarker on every hit.", { "OFF", "ON" })
	CoD.AimTrainer.Enum(list, controller, "DAMAGE NUMBERS", "at_dmgnums", "Damage you deal pops up next to the crosshair (red for headshots).", { "OFF", "ON" })
	CoD.AimTrainer.Enum(list, controller, "KILL FEED", "at_killfeed", "Your kills in the game's kill feed, with the bot's name and your weapon.", { "OFF", "ON" })
	CoD.AimTrainer.Enum(list, controller, "STACK COUNTER", "at_stack", "COUNTER: a kill counter top right. RED OUTLINE: the same with a red outline. SCORE POPUP and OEM+ (the game's own score popup): +100, +200, +300... while each kill comes within 1.4 seconds of the last; a slower kill starts over at +100. Up to +15000.", { "OFF", "COUNTER", "COUNTER + RED OUTLINE", "SCORE POPUP", "OEM+" })
	CoD.AimTrainer.Enum(list, controller, "PB PACE", "at_pace", "Timed runs: a bar under the timer shows how far ahead (green) or behind (red) your personal best you are.", { "OFF", "ON" })
	CoD.AimTrainer.Enum(list, controller, "SOUNDS", "at_sounds", "Hit and kill sounds: the trainer's own, or stock BO2 sounds.", { "CUSTOM", "STOCK" })
	CoD.AimTrainer.Enum(list, controller, "ZONE MARKERS", "at_arena_markers", "Green light on you, red lights on the bot zone. MENU ONLY shows them while this menu is open.", { "MENU ONLY", "ALWAYS" })
	list:addSpacer(CoD.CoD9Button.Height / 2)
	CoD.AimTrainer.Action(list, "RESET ALL SETTINGS", "Put every Warm Up setting back to default (personal bests are kept).", "at_defaults")
	return container
end

CoD.AimTrainer.CreateStatsTab = function (tab, controller)
	local container, list = CoD.AimTrainer.NewTab(tab)
	local d = CoD.AimTrainer.Dvar
	CoD.AimTrainer.Header(list, "LAST RUN")
	if d("at_res_score") ~= "" then
		CoD.AimTrainer.Info(list, d("at_res_scenario"))
		CoD.AimTrainer.Info(list, "SCORE " .. d("at_res_score") .. "     ACCURACY " .. d("at_res_acc") .. "%")
		CoD.AimTrainer.Info(list, "HITS " .. d("at_res_hits") .. "     MISSES " .. d("at_res_misses") .. "     KILLS " .. d("at_res_kills"))
		CoD.AimTrainer.Info(list, "AVG TIME TO KILL " .. d("at_res_ttk") .. " MS")
	else
		CoD.AimTrainer.Info(list, "NO RUN YET THIS SESSION")
	end
	local l = CoD.AimTrainer.LengthIndex()
	CoD.AimTrainer.Header(list, "PERSONAL BESTS - " .. CoD.AimTrainer.LengthLabels[l + 1])
	for h = 0, #CoD.AimTrainer.HealthLabels - 1 do
		CoD.AimTrainer.Info(list, CoD.AimTrainer.HealthLabels[h + 1] .. ":  " .. CoD.AimTrainer.Best(l, h))
	end
	return container
end

CoD.AimTrainer.TabChanged = function (menu, tab)
	menu.buttonList = menu.tabManager.buttonList
	local child = menu.buttonList:getFirstChild()
	while child ~= nil and not child.m_focusable do
		child = child:getNextSibling()
	end
	if child ~= nil then
		child:processEvent({
			name = "gain_focus"
		})
	end
	CoD.AimTrainer.CurrentTabIndex = tab.tabIndex
end

-- ---------------------------------------------------------------- summary card (right side)

CoD.AimTrainer.AddCard = function (parent, top, title, body, best)
	local card = LUI.UIElement.new()
	card:setLeftRight(false, true, -320, 0)
	card:setTopBottom(true, false, top, top + 104)
	parent:addElement(card)

	local bg = LUI.UIImage.new()
	bg:setLeftRight(true, true, 0, 0)
	bg:setTopBottom(true, true, 0, 0)
	bg:setRGB(0.02, 0.05, 0.08)
	bg:setAlpha(0.75)
	card:addElement(bg)
	card:addElement(CoD.Border.new(1, CoD.AimTrainer.Cyan.r, CoD.AimTrainer.Cyan.g, CoD.AimTrainer.Cyan.b, 0.35))

	local titleText = LUI.UIText.new()
	titleText:setLeftRight(true, true, 12, -12)
	titleText:setTopBottom(true, false, 8, 8 + CoD.textSize.Condensed)
	titleText:setFont(CoD.fonts.Condensed)
	titleText:setAlignment(LUI.Alignment.Left)
	titleText:setRGB(CoD.AimTrainer.Cyan.r, CoD.AimTrainer.Cyan.g, CoD.AimTrainer.Cyan.b)
	titleText:setText(title)
	card:addElement(titleText)

	local bodyText = LUI.UIText.new()
	bodyText:setLeftRight(true, true, 12, -12)
	bodyText:setTopBottom(true, false, 10 + CoD.textSize.Condensed, 10 + CoD.textSize.Condensed + CoD.textSize.Default)
	bodyText:setFont(CoD.fonts.Default)
	bodyText:setAlignment(LUI.Alignment.Left)
	bodyText:setText(body)
	card:addElement(bodyText)

	local bestText = LUI.UIText.new()
	bestText:setLeftRight(true, true, 12, -12)
	bestText:setTopBottom(false, true, -8 - CoD.textSize.Default, -8)
	bestText:setFont(CoD.fonts.Default)
	bestText:setAlignment(LUI.Alignment.Left)
	bestText:setRGB(1, 0.85, 0.2)
	bestText:setText("PERSONAL BEST  " .. best)
	card:addElement(bestText)
end

CoD.AimTrainer.AddCards = function (menu)
	local scaler = CoD.SplitscreenScaler.new(nil, CoD.SplitscreenMultiplier)
	scaler:setLeftRight(false, true, 0, 0)
	scaler:setTopBottom(true, true, CoD.Menu.TitleHeight, -CoD.Menu.TitleHeight)
	menu:addElement(scaler)
	local d = CoD.AimTrainer.Dvar
	local h = CoD.AimTrainer.HealthIndex()
	local l = CoD.AimTrainer.LengthIndex()
	CoD.AimTrainer.AddCard(scaler, 40, "STRAFING BOTS", "Hold Use in game to start over", CoD.AimTrainer.Best(l, h) .. "  (" .. CoD.AimTrainer.LengthLabels[l + 1] .. ", " .. CoD.AimTrainer.HealthLabels[h + 1] .. ")")
end

-- ---------------------------------------------------------------- main menu

CoD.AimTrainer.Back = function (menu, event)
	CoD.AimTrainer.Leave(menu, event.controller)
	CoD.AimTrainer.CloseAll(menu, event)
end

CoD.AimTrainer.Command = function (menu, event, command, close)
	CoD.AimTrainer.Persist(event.controller)
	if close then
		CoD.AimTrainer.Leave(menu, event.controller)
	end
	CoD.AimTrainer.Send(event.controller, command)
	if close then
		CoD.AimTrainer.CloseAll(menu, event)
	end
end

LUI.createMenu.aimtrainer = function (controller)
	if CoD.Options == nil or CoD.Options.SetupTabManager == nil then
		require("T6.Options")
	end
	local menu = CoD.InGameMenu.New("aimtrainer", controller, "WARM UP")
	menu:setOwner(controller)
	menu.snapshot = CoD.AimTrainer.Snapshot()
	menu:addSelectButton()
	menu:addBackButton()

	-- live preview: GSC shows the zone markers while this menu is open
	CoD.AimTrainer.Send(controller, "editor_on")

	menu:registerEventHandler("button_prompt_back", CoD.AimTrainer.Back)
	menu:registerEventHandler("tab_changed", CoD.AimTrainer.TabChanged)
	menu:registerEventHandler("at_start", function (m, e) CoD.AimTrainer.Command(m, e, "start", true) end)
	menu:registerEventHandler("at_stop", function (m, e) CoD.AimTrainer.Command(m, e, "stop", true) end)
	menu:registerEventHandler("at_defaults", function (m, e) CoD.AimTrainer.Command(m, e, "defaults", true) end)

	local tabs = CoD.Options.SetupTabManager(menu, 800)
	tabs:addTab(controller, "RUN", CoD.AimTrainer.CreateRunTab)
	tabs:addTab(controller, "BOTS", CoD.AimTrainer.CreateBotsTab)
	tabs:addTab(controller, "SETTINGS", CoD.AimTrainer.CreateSettingsTab)
	tabs:addTab(controller, "STATS", CoD.AimTrainer.CreateStatsTab)
	if CoD.AimTrainer.CurrentTabIndex then
		tabs:loadTab(controller, CoD.AimTrainer.CurrentTabIndex)
	else
		tabs:refreshTab(controller)
	end

	CoD.AimTrainer.AddCards(menu)
	return menu
end

-- ---------------------------------------------------------------- results popup

CoD.AimTrainer.AddResultRow = function (parent, index, label, value, highlight)
	local top = 70 + index * (CoD.textSize.Default + 6)
	local labelText = LUI.UIText.new()
	labelText:setLeftRight(true, false, 20, 300)
	labelText:setTopBottom(true, false, top, top + CoD.textSize.Default)
	labelText:setFont(CoD.fonts.Default)
	labelText:setAlignment(LUI.Alignment.Left)
	labelText:setAlpha(0.75)
	labelText:setText(label)
	parent:addElement(labelText)

	local valueText = LUI.UIText.new()
	valueText:setLeftRight(true, false, 300, 520)
	valueText:setTopBottom(true, false, top, top + CoD.textSize.Default)
	valueText:setFont(CoD.fonts.Default)
	valueText:setAlignment(LUI.Alignment.Right)
	if highlight then
		valueText:setRGB(CoD.AimTrainer.Cyan.r, CoD.AimTrainer.Cyan.g, CoD.AimTrainer.Cyan.b)
	end
	valueText:setText(value)
	parent:addElement(valueText)
end

LUI.createMenu.aimtrainer_results = function (controller)
	local d = CoD.AimTrainer.Dvar
	local menu = CoD.InGameMenu.New("aimtrainer_results", controller, "RUN COMPLETE")
	menu:setOwner(controller)
	menu:addSelectButton()
	menu:addBackButton()
	Engine.PlaySound("cac_loadout_edit_sel")

	local panel = LUI.UIElement.new()
	panel:setLeftRight(true, false, 0, 540)
	panel:setTopBottom(true, false, CoD.Menu.TitleHeight, CoD.Menu.TitleHeight + 400)
	menu:addElement(panel)

	local bg = LUI.UIImage.new()
	bg:setLeftRight(true, true, 0, 0)
	bg:setTopBottom(true, true, 0, 0)
	bg:setRGB(0.02, 0.05, 0.08)
	bg:setAlpha(0.8)
	panel:addElement(bg)
	panel:addElement(CoD.Border.new(1, CoD.AimTrainer.Cyan.r, CoD.AimTrainer.Cyan.g, CoD.AimTrainer.Cyan.b, 0.35))

	local title = LUI.UIText.new()
	title:setLeftRight(true, false, 20, 520)
	title:setTopBottom(true, false, 12, 12 + CoD.textSize.Big)
	title:setFont(CoD.fonts.Big)
	title:setAlignment(LUI.Alignment.Left)
	title:setRGB(CoD.AimTrainer.Cyan.r, CoD.AimTrainer.Cyan.g, CoD.AimTrainer.Cyan.b)
	title:setText(d("at_res_scenario"))
	panel:addElement(title)

	local row = 0
	local function add(label, value, highlight)
		CoD.AimTrainer.AddResultRow(panel, row, label, value, highlight)
		row = row + 1
	end
	add("SCORE", d("at_res_score"), true)
	add("ACCURACY", d("at_res_acc") .. " %", true)
	add("HITS", d("at_res_hits"), false)
	add("MISSES", d("at_res_misses"), false)
	add("KILLS", d("at_res_kills"), false)
	add("AVG TIME TO KILL", d("at_res_ttk") .. " ms", false)
	add("KILLS PER SECOND", d("at_res_kps"), false)
	add("RUN TIME", d("at_res_time") .. " s", false)
	add("PERSONAL BEST", d("at_res_pb"), false)

	if d("at_res_newpb") == "1" then
		local pb = LUI.UIText.new()
		pb:setLeftRight(true, false, 20, 520)
		pb:setTopBottom(false, true, -12 - CoD.textSize.Condensed, -12)
		pb:setFont(CoD.fonts.Condensed)
		pb:setAlignment(LUI.Alignment.Left)
		pb:setRGB(1, 0.85, 0.2)
		pb:setText("NEW PERSONAL BEST")
		panel:addElement(pb)
	end

	menu.buttonList = CoD.ButtonList.new({
		leftAnchor = true,
		rightAnchor = false,
		left = 0,
		right = CoD.ButtonList.DefaultWidth,
		topAnchor = true,
		bottomAnchor = false,
		top = CoD.Menu.TitleHeight + 420,
		bottom = CoD.Menu.TitleHeight + 420 + 200
	})
	menu:addElement(menu.buttonList)
	menu.buttonList:addButton("RESTART"):setActionEventName("at_results_restart")
	menu.buttonList:addButton("CLOSE"):setActionEventName("at_results_close")

	menu:registerEventHandler("at_results_restart", function (m, e)
		CoD.AimTrainer.Persist(e.controller)
		CoD.AimTrainer.Send(e.controller, "restart")
		CoD.AimTrainer.CloseAll(m, e)
	end)
	menu:registerEventHandler("at_results_close", function (m, e)
		CoD.AimTrainer.Persist(e.controller)
		CoD.AimTrainer.CloseAll(m, e)
	end)
	menu:registerEventHandler("button_prompt_back", function (m, e)
		CoD.AimTrainer.Persist(e.controller)
		CoD.AimTrainer.CloseAll(m, e)
	end)

	menu.buttonList:processEvent({
		name = "gain_focus"
	})
	return menu
end
