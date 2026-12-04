-- // ----------------------------------------------------------------------------------------------
-- // Author: Sparrow
-- // DateCreated: 01/24/2019 2:27:04 PM
-- // Tabbed cheat panel, attached to the World Tracker (same mechanism as the original mod).
-- // ----------------------------------------------------------------------------------------------
include("Cheat_Menu_Panel_Functions");

local PANEL_WIDTH			= 296;
local TITLE_HEIGHT			= 28;
local BODY_TOP				= 34;
local BODY_BOTTOM_PAD		= 12;
local BUTTON_WIDE			= 280;
local BUTTON_HALF			= 138;
local BUTTON_THIRD			= 90;
local KEY_C					= (Keys ~= nil and Keys.C ~= nil) and Keys.C or 67;

local m_RowIM				= InstanceManager:new("ActionRowInstance", "Row");
local m_ButtonIM			= InstanceManager:new("ActionButtonInstance", "Button");
local m_Tabs				= {};
local m_Buttons				= {};
local m_ActiveTab			= "Empire";
local m_CityList			= {};
local m_CityListDirty		= true;
local m_CivList				= {};
local m_IsLoading			= false;
local m_IsAttached			= false;
local m_TrackerStack		= nil;
local m_PickMode			= nil;
local m_UsedWBMode			= false;
local m_PlotUnits			= {};
local m_SpawnUnits			= {};
local m_SpawnOwners			= {};
local m_SpawnCities			= {};
local m_SettingCustomText	= false;

-- // ----------------------------------------------------------------------------------------------
-- // Layout helpers
-- // ----------------------------------------------------------------------------------------------
local function PlayHover()
	UI.PlaySound("Main_Menu_Mouse_Over");
end
local function AddButtonRow(parent, specs)
	local row = m_RowIM:GetInstance(parent);
	local width = BUTTON_HALF;
	if #specs == 1 then
		width = BUTTON_WIDE;
	elseif #specs >= 3 then
		width = BUTTON_THIRD;
	end
	for _, spec in ipairs(specs) do
		local inst = m_ButtonIM:GetInstance(row.Row);
		inst.Button:SetSizeX(width);
		inst.Button:SetText(Locale.Lookup(spec.Text));
		if spec.Tip ~= nil then
			inst.Button:SetToolTipString(Locale.Lookup(spec.Tip));
		end
		inst.Button:RegisterCallback(Mouse.eLClick, spec.Fn);
		inst.Button:RegisterCallback(Mouse.eMouseEnter, PlayHover);
		if spec.Key ~= nil then
			m_Buttons[spec.Key] = inst.Button;
		end
	end
	row.Row:CalculateSize();
end
local function PopulatePulldown(pulldown, entries, onSelect)
	pulldown:ClearEntries();
	for i, entry in ipairs(entries) do
		local inst = {};
		pulldown:BuildEntry("InstanceOne", inst);
		inst.Button:SetText(entry.Text);
		inst.Button:SetVoids(i, 0);
	end
	pulldown:CalculateInternals();
	pulldown:RegisterSelectionCallback(function(index) onSelect(index); end);
end
local function RefreshTracker()
	if m_TrackerStack ~= nil then
		m_TrackerStack:CalculateSize();
		m_TrackerStack:ReprocessAnchoring();
	end
end
local function ResizePanel()
	for _, tab in pairs(m_Tabs) do
		tab.Buttons:CalculateSize();
		for _, extra in ipairs(tab.Extra or {}) do
			extra:CalculateSize();
		end
		tab.Content:CalculateSize();
	end
	Controls.BodyStack:SetHide(CM.Collapsed);
	Controls.BodyStack:CalculateSize();
	local height = TITLE_HEIGHT + 2;
	if not CM.Collapsed then
		height = BODY_TOP + Controls.BodyStack:GetSizeY() + BODY_BOTTOM_PAD;
	end
	Controls.CheatPanel:SetSizeVal(PANEL_WIDTH, height);
	Controls.PanelBG:SetSizeVal(PANEL_WIDTH - 4, height - 4);
	Controls.CollapseButton:SetText(CM.Collapsed and "+" or "_");
	RefreshTracker();
end
function CM_ResizePanel()
	ResizePanel();
end
local function ToggleCollapsed()
	CM.Collapsed = not CM.Collapsed;
	UI.PlaySound(CM.Collapsed and "Tech_Tray_Slide_Closed" or "Tech_Tray_Slide_Open");
	CM_SaveSetting(CM_PROP.COLLAPSED, CM.Collapsed and 1 or 0);
	ResizePanel();
end

-- // ----------------------------------------------------------------------------------------------
-- // Attach Panel To WorldTracker
-- // ----------------------------------------------------------------------------------------------
function AttachPanelToWorldTracker()
	if m_IsAttached then
		return;
	end
	local worldTrackerPanel = ContextPtr:LookUpControl("/InGame/WorldTracker/PanelStack");
	if worldTrackerPanel == nil then
		print("[CheatMenu] /InGame/WorldTracker/PanelStack not found; will retry");
		return;
	end
	Controls.CheatPanel:ChangeParent(worldTrackerPanel);
	worldTrackerPanel:AddChildAtIndex(Controls.CheatPanel, 1);
	m_TrackerStack = worldTrackerPanel;
	m_IsAttached = true;
	ResizePanel();
	print("[CheatMenu] Panel attached to the World Tracker");
end

-- // ----------------------------------------------------------------------------------------------
-- // Empire tab (one amount for Gold / Faith / Envoys / Favor / Era Score, with a custom value)
-- // ----------------------------------------------------------------------------------------------
local function UpdateAmountLabels()
	local text = CM_FormatAmount(CM_GetAmount());
	local isCustom = CM_IsCustomAmount();
	Controls.AmountPulldown:GetButton():SetText(isCustom and ("Custom: " .. text) or text);
	Controls.CustomAmountRow:SetHide(not isCustom);
	local labels = {
		Gold		= "[ICON_Gold] +" .. text,
		Faith		= "[ICON_Faith] +" .. text,
		Envoy		= "[ICON_Envoy] +" .. text,
		Favor		= "[ICON_Favor] +" .. text,
		EraPlus		= "Era +" .. text,
		EraMinus	= "Era -" .. text,
	};
	for key, label in pairs(labels) do
		if m_Buttons[key] ~= nil then
			m_Buttons[key]:SetText(label);
		end
	end
	ResizePanel();
end
local function ReadCustomAmount()
	local raw = tostring(Controls.CustomAmountEdit:GetText() or "");
	local digits = string.gsub(raw, "[^%d]", "");
	if digits ~= raw then
		m_SettingCustomText = true;
		Controls.CustomAmountEdit:SetText(digits);
		m_SettingCustomText = false;
	end
	local value = tonumber(digits);
	if value == nil or value < 1 then
		return;
	end
	CM.CustomAmount = math.min(value, CM_MAX_CUSTOM_AMOUNT);
	CM_SaveSetting(CM_PROP.CUSTOM_AMOUNT, CM.CustomAmount);
	UpdateAmountLabels();
end
local function InitAmountPulldown()
	local entries = {};
	for i, value in ipairs(CM.Amounts) do
		entries[i] = { Text = CM_FormatAmount(value) };
	end
	table.insert(entries, { Text = "Custom..." });
	PopulatePulldown(Controls.AmountPulldown, entries, function(index)
		CM.AmountIndex = index;
		CM_SaveSetting(CM_PROP.AMOUNT, index);
		UpdateAmountLabels();
		if CM_IsCustomAmount() then
			pcall(function() Controls.CustomAmountEdit:TakeFocus(); end);
		end
	end);
	Controls.CustomAmountEdit:SetText(tostring(CM.CustomAmount));
	pcall(function()
		Controls.CustomAmountEdit:RegisterStringChangedCallback(function()
			if not m_SettingCustomText then
				ReadCustomAmount();
			end
		end);
	end);
	pcall(function() Controls.CustomAmountEdit:RegisterCommitCallback(ReadCustomAmount); end);
	UpdateAmountLabels();
end
local function UpdateStepperLabels()
	Controls.FoodValue:SetText((CM.FoodAmount > 0 and "+" or "") .. tostring(CM.FoodAmount));
	Controls.ResValue:SetText(tostring(CM.ResourceAmount));
	Controls.OpnValue:SetText(tostring(CM.OpinionAmount));
	if m_Buttons.OpnAdd ~= nil then
		m_Buttons.OpnAdd:SetText("Add +" .. CM.OpinionAmount .. " opinion");
	end
	if m_Buttons.OpnRemove ~= nil then
		m_Buttons.OpnRemove:SetText("Remove " .. CM.OpinionAmount .. " opinion");
	end
	if m_Buttons.SetFood ~= nil then
		m_Buttons.SetFood:SetText("Set " .. (CM.FoodAmount > 0 and "+" or "") .. CM.FoodAmount .. " [ICON_Food]/turn");
	end
	for _, key in ipairs({ "ResBonus", "ResStrategic", "ResLuxury" }) do
		if m_Buttons[key] ~= nil then
			m_Buttons[key]:SetText("+" .. CM.ResourceAmount .. " " .. string.sub(key, 4));
		end
	end
	if m_Buttons.ResSelected ~= nil then
		m_Buttons.ResSelected:SetText("Add +" .. CM.ResourceAmount .. " of selected resource");
	end
end
local function SetupStepper(prefix, field, minValue, maxValue)
	for _, step in ipairs({ { "Minus5", -5 }, { "Minus1", -1 }, { "Plus1", 1 }, { "Plus5", 5 } }) do
		local delta = step[2];
		Controls[prefix .. step[1]]:RegisterCallback(Mouse.eLClick, function()
			CM[field] = math.max(minValue, math.min(maxValue, CM[field] + delta));
			UpdateStepperLabels();
		end);
		Controls[prefix .. step[1]]:RegisterCallback(Mouse.eMouseEnter, PlayHover);
	end
	Controls[prefix .. "Stepper"]:CalculateSize();
	Controls[prefix .. "Stepper"]:ReprocessAnchoring();
end

-- // ----------------------------------------------------------------------------------------------
-- // City tab
-- // ----------------------------------------------------------------------------------------------
function CM_OnTargetCityChanged()
	local pCity = CM_GetTargetCity();
	if pCity == nil then
		Controls.CityPulldown:GetButton():SetText("(no city)");
		Controls.CityInfoLabel:SetText("Click a city on the map, or pick any city above.");
		if CM_OnSpawnChanged ~= nil then
			CM_OnSpawnChanged();
		end
		return;
	end
	Controls.CityPulldown:GetButton():SetText(Locale.Lookup(pCity:GetName()));
	local text = "Owner: " .. CM_GetPlayerName(pCity:GetOwner()) .. "     [ICON_Citizen] " .. tostring(pCity:GetPopulation());
	local food = CM_GetFoodBonus(pCity);
	if food ~= nil and food ~= 0 then
		text = text .. "     cheat [ICON_Food] " .. (food > 0 and "+" or "") .. food;
	end
	Controls.CityInfoLabel:SetText(text);
	if CM_OnSpawnChanged ~= nil then
		CM_OnSpawnChanged();
	end
	ResizePanel();
end
local function RefreshCityList()
	m_CityList = CM_BuildCityList();
	m_CityListDirty = false;
	local entries = {};
	for i, city in ipairs(m_CityList) do
		entries[i] = { Text = city.Text };
	end
	PopulatePulldown(Controls.CityPulldown, entries, function(index)
		local city = m_CityList[index];
		if city ~= nil then
			CM_SetTargetCity(city.Owner, city.ID);
		end
	end);
	CM_OnTargetCityChanged();
end
local function CycleCity(direction)
	if m_CityListDirty or #m_CityList == 0 then
		RefreshCityList();
	end
	local count = #m_CityList;
	if count == 0 then
		return;
	end
	local pCity = CM_GetTargetCity();
	local current = 0;
	if pCity ~= nil then
		for i, city in ipairs(m_CityList) do
			if city.Owner == pCity:GetOwner() and city.ID == pCity:GetID() then
				current = i;
				break;
			end
		end
	end
	local nextIndex;
	if current == 0 then
		nextIndex = (direction > 0) and 1 or count;
	else
		nextIndex = ((current - 1 + direction) % count) + 1;
	end
	CM_SetTargetCity(m_CityList[nextIndex].Owner, m_CityList[nextIndex].ID);
end

-- // ----------------------------------------------------------------------------------------------
-- // Units tab (target unit + tile picker)
-- // ----------------------------------------------------------------------------------------------
function CM_OnTargetUnitChanged()
	local pUnit = CM_GetTargetUnit();
	if pUnit == nil then
		Controls.UnitInfoLabel:SetText("Target: none - select a unit, or pick any unit from a tile.");
		Controls.UnitPulldown:GetButton():SetText("(pick a tile)");
		return;
	end
	local text = "Target: " .. CM_GetUnitLabel(pUnit);
	pcall(function()
		local maxDamage = pUnit:GetMaxDamage();
		if maxDamage ~= nil and maxDamage > 0 then
			text = text .. "   HP " .. (maxDamage - pUnit:GetDamage()) .. "/" .. maxDamage;
		end
	end);
	Controls.UnitInfoLabel:SetText(text);
	Controls.UnitPulldown:GetButton():SetText(CM_GetUnitLabel(pUnit));
	ResizePanel();
end
local function PopulateUnitsOnPlot(pPlot)
	m_PlotUnits = {};
	local ok, units = pcall(function() return Units.GetUnitsInPlot(pPlot); end);
	if ok and units ~= nil then
		for _, pUnit in ipairs(units) do
			table.insert(m_PlotUnits, { Owner = pUnit:GetOwner(), ID = pUnit:GetID(), Text = CM_GetUnitLabel(pUnit) });
		end
	end
	local entries = {};
	for i, unit in ipairs(m_PlotUnits) do
		entries[i] = { Text = unit.Text };
	end
	PopulatePulldown(Controls.UnitPulldown, entries, function(index)
		local unit = m_PlotUnits[index];
		if unit ~= nil then
			CM_SetTargetUnit(unit.Owner, unit.ID);
		end
	end);
	if #m_PlotUnits == 0 then
		CM_Status("No units on tile " .. pPlot:GetX() .. "," .. pPlot:GetY());
		CM_OnTargetUnitChanged();
		return;
	end
	CM_SetTargetUnit(m_PlotUnits[1].Owner, m_PlotUnits[1].ID);
	CM_Status("Tile " .. pPlot:GetX() .. "," .. pPlot:GetY() .. ": " .. #m_PlotUnits .. " unit(s)" .. (#m_PlotUnits > 1 and " - choose one in the Unit list" or ""));
end
local function EndPick()
	m_PickMode = nil;
	if m_UsedWBMode then
		pcall(function() UI.SetInterfaceMode(InterfaceModeTypes.SELECTION); end);
		m_UsedWBMode = false;
	end
end
local function OnTilePicked(plotID)
	if m_PickMode == nil then
		return;
	end
	local mode = m_PickMode;
	EndPick();
	local pPlot = (plotID ~= nil and plotID >= 0) and Map.GetPlotByIndex(plotID) or nil;
	if pPlot == nil then
		CM_Status("No tile under the cursor - try again");
		return;
	end
	if mode == "TELEPORT" then
		CM_TeleportTargetUnit(pPlot:GetX(), pPlot:GetY());
	else
		PopulateUnitsOnPlot(pPlot);
	end
	ResizePanel();
end
local function BeginPick(mode)
	if m_PickMode == mode then
		EndPick();
		CM_Status("Tile picking cancelled");
		return;
	end
	if mode == "TELEPORT" and CM_GetTargetUnit() == nil then
		CM_Status("Pick or select the unit to teleport first");
		return;
	end
	m_PickMode = mode;
	pcall(function() UI.DeselectAllUnits(); end);
	pcall(function() UI.DeselectAllCities(); end);
	if InterfaceModeTypes ~= nil and InterfaceModeTypes.WB_SELECT_PLOT ~= nil then
		m_UsedWBMode = pcall(function() UI.SetInterfaceMode(InterfaceModeTypes.WB_SELECT_PLOT); end);
	end
	CM_Status(mode == "TELEPORT" and "Click the destination tile on the map (Esc or right-click to cancel)" or "Click a tile on the map to list its units (Esc or right-click to cancel)");
end
function PickUnitTile()
	BeginPick("UNIT");
end
function TeleportPick()
	BeginPick("TELEPORT");
end
function UseSelectedUnit()
	local pUnit = UI.GetHeadSelectedUnit();
	if pUnit == nil then
		CM_Status("No unit is selected on the map");
		return;
	end
	CM_SetTargetUnit(pUnit:GetOwner(), pUnit:GetID());
end
local function RefreshSpawnCities()
	m_SpawnCities = CM_BuildCityListFor(CM_GetSpawnOwner());
	PopulatePulldown(Controls.SpawnCityPulldown, m_SpawnCities, function(index)
		CM.SpawnCity = m_SpawnCities[index].ID;
		CM_OnSpawnChanged();
	end);
end
function CM_OnSpawnChanged()
	local pCity, ownerID = CM_GetSpawnCity();
	Controls.SpawnOwnerPulldown:GetButton():SetText(CM_GetPlayerName(ownerID));
	if pCity == nil then
		Controls.SpawnCityPulldown:GetButton():SetText("(no cities)");
		Controls.SpawnInfoLabel:SetText(CM_GetPlayerName(ownerID) .. " has no cities to spawn a unit in.");
	else
		Controls.SpawnCityPulldown:GetButton():SetText(Locale.Lookup(pCity:GetName()));
		Controls.SpawnInfoLabel:SetText("Spawns next to " .. Locale.Lookup(pCity:GetName()) .. ", owned by " .. CM_GetPlayerName(ownerID));
	end
	ResizePanel();
end
local function RefreshSpawnOwners()
	m_SpawnOwners = {};
	for _, civ in ipairs(CM_BuildCivList()) do
		table.insert(m_SpawnOwners, { ID = civ.ID, Text = civ.Text });
	end
	PopulatePulldown(Controls.SpawnOwnerPulldown, m_SpawnOwners, function(index)
		CM.SpawnOwner = m_SpawnOwners[index].ID;
		CM.SpawnCity = nil;
		RefreshSpawnCities();
		CM_OnSpawnChanged();
	end);
	RefreshSpawnCities();
end
local function InitSpawnPulldowns()
	m_SpawnUnits = CM_BuildUnitTypeList();
	PopulatePulldown(Controls.SpawnUnitPulldown, m_SpawnUnits, function(index)
		CM.SpawnUnitType = m_SpawnUnits[index].Type;
		Controls.SpawnUnitPulldown:GetButton():SetText(m_SpawnUnits[index].Text);
	end);
	Controls.SpawnUnitPulldown:GetButton():SetText("(pick a unit type)");
	RefreshSpawnOwners();
end
function OnWBSelectPlot(plotID, plotEdge, bLeftButton)
	if bLeftButton == false then
		return;
	end
	OnTilePicked(plotID);
end

-- // ----------------------------------------------------------------------------------------------
-- // Diplomacy tab
-- // ----------------------------------------------------------------------------------------------
function CM_OnDiploChanged()
	local function NameOf(id)
		for _, civ in ipairs(m_CivList) do
			if civ.ID == id then
				return civ.Text;
			end
		end
		return "(pick a civ)";
	end
	Controls.DiploActorPulldown:GetButton():SetText(NameOf(CM.DiploActor));
	Controls.DiploTargetPulldown:GetButton():SetText(NameOf(CM.DiploTarget));
	Controls.DiploInfoLabel:SetText(CM_GetRelationshipText(CM.DiploActor, CM.DiploTarget));
	ResizePanel();
end
local function RefreshCivLists()
	m_CivList = CM_BuildCivList();
	local entries = {};
	for i, civ in ipairs(m_CivList) do
		entries[i] = { Text = civ.Text };
	end
	PopulatePulldown(Controls.DiploActorPulldown, entries, function(index)
		CM.DiploActor = m_CivList[index].ID;
		CM_OnDiploChanged();
	end);
	PopulatePulldown(Controls.DiploTargetPulldown, entries, function(index)
		CM.DiploTarget = m_CivList[index].ID;
		CM_OnDiploChanged();
	end);
	if CM.DiploTarget == nil then
		CM.DiploTarget = CM.PlayerID;
	end
	if CM.DiploActor == nil then
		for _, civ in ipairs(m_CivList) do
			if civ.ID ~= CM.PlayerID and civ.Major then
				CM.DiploActor = civ.ID;
				break;
			end
		end
	end
	CM_OnDiploChanged();
end
local function InitAlliancePulldown()
	local types = {};
	if GameInfo.Alliances ~= nil then
		for kAlliance in GameInfo.Alliances() do
			table.insert(types, { Type = kAlliance.AllianceType, Text = Locale.Lookup(kAlliance.Name) });
		end
	end
	if #types == 0 then
		Controls.AllianceRow:SetHide(true);
		return;
	end
	table.insert(types, { Type = "REMOVE", Text = "(Remove alliance)" });
	table.insert(types, { Type = "PERMANENT_ON", Text = "(Make alliance permanent)" });
	table.insert(types, { Type = "PERMANENT_OFF", Text = "(Make alliance non-permanent)" });
	PopulatePulldown(Controls.AlliancePulldown, types, function(index)
		CM.AllianceType = types[index].Type;
		Controls.AlliancePulldown:GetButton():SetText(types[index].Text);
	end);
	CM.AllianceType = types[1].Type;
	Controls.AlliancePulldown:GetButton():SetText(types[1].Text);
end

-- // ----------------------------------------------------------------------------------------------
-- // Resources tab
-- // ----------------------------------------------------------------------------------------------
local m_ResourceList = {};
function CM_OnResourcesChanged()
	local entry = nil;
	for _, item in ipairs(m_ResourceList) do
		if item.Type == CM.ResourceType then
			entry = item;
			break;
		end
	end
	if entry == nil then
		Controls.ResourceInfoLabel:SetText("Pick a resource to see how many you have.");
	else
		Controls.ResourcePulldown:GetButton():SetText(entry.Text);
		local amount = CM_GetResourceAmount(entry.Type);
		Controls.ResourceInfoLabel:SetText("You have: " .. (amount ~= nil and tostring(amount) or "?") .. " " .. entry.Name .. " (" .. entry.Class .. ")");
	end
	ResizePanel();
end
local function InitResourcePulldown()
	m_ResourceList = CM_BuildResourceList();
	PopulatePulldown(Controls.ResourcePulldown, m_ResourceList, function(index)
		CM.ResourceType = m_ResourceList[index].Type;
		CM_OnResourcesChanged();
	end);
	if CM.ResourceType == nil then
		Controls.ResourcePulldown:GetButton():SetText("(pick a resource)");
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // Auto tab
-- // ----------------------------------------------------------------------------------------------
function CM_RefreshAuto()
	if m_Buttons.AutoNuke ~= nil then
		m_Buttons.AutoNuke:SetText("Auto-recommission reactors: " .. (CM.AutoNuke and "ON" or "OFF"));
	end
	if m_Buttons.NukeThreshold ~= nil then
		m_Buttons.NukeThreshold:SetText("Recommission at reactor age: " .. tostring(CM.NukeThreshold) .. " turns");
	end
	if m_Buttons.AutoRepair ~= nil then
		m_Buttons.AutoRepair:SetText("Auto-repair pillaged (my cities): " .. (CM.AutoRepair and "ON" or "OFF"));
	end
	if m_Buttons.AutoPromote ~= nil then
		m_Buttons.AutoPromote:SetText("Auto max-promote new units & spies: " .. (CM.AutoPromote and "ON" or "OFF"));
	end
	if m_Buttons.AutoHeal ~= nil then
		m_Buttons.AutoHeal:SetText("Auto-heal units: " .. (CM.AutoHeal and "ON" or "OFF"));
	end
	Controls.ReactorInfoLabel:SetText(CM_GetReactorSummary());
	if m_ActiveTab == "Auto" then
		ResizePanel();
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // Tabs
-- // ----------------------------------------------------------------------------------------------
local function SelectTab(name)
	m_ActiveTab = name;
	for tabName, tab in pairs(m_Tabs) do
		tab.Content:SetHide(tabName ~= name);
		if tab.Button.SetSelected ~= nil then
			tab.Button:SetSelected(tabName == name);
		end
	end
	if name == "City" then
		if m_CityListDirty then
			RefreshCityList();
		else
			CM_OnTargetCityChanged();
		end
	elseif name == "Diplomacy" then
		RefreshCivLists();
	elseif name == "Auto" then
		CM_RefreshAuto();
	elseif name == "Resources" then
		CM_OnResourcesChanged();
	elseif name == "Units" then
		RefreshSpawnOwners();
		CM_OnTargetUnitChanged();
		CM_OnSpawnChanged();
	end
	ResizePanel();
end
local function BuildTabs()
	AddButtonRow(Controls.EmpireButtons, {
		{ Key = "Gold",		Text = "[ICON_Gold] Gold",		Tip = "Add the selected amount of Gold",	Fn = ChangeGold },
		{ Key = "Faith",	Text = "[ICON_Faith] Faith",	Tip = "Add the selected amount of Faith",	Fn = ChangeFaith },
	});
	AddButtonRow(Controls.EmpireButtons, {
		{ Key = "Envoy",	Text = "[ICON_Envoy] Envoys",	Tip = "Add the selected amount of Envoys",				Fn = ChangeEnvoy },
		{ Key = "Favor",	Text = "[ICON_Favor] Favor",	Tip = "Add the selected amount of Diplomatic Favor",	Fn = ChangeDiplomaticFavor },
	});
	AddButtonRow(Controls.EmpireButtons, {
		{ Text = "[ICON_Science] Finish Tech",		Tip = "LOC_CHEAT_MENU_SCIENCE",	Fn = CompleteResearch },
		{ Text = "[ICON_Culture] Finish Civic",		Tip = "LOC_CHEAT_MENU_CULTURE",	Fn = CompleteCivic },
	});
	AddButtonRow(Controls.EmpireButtons, {
		{ Text = "[ICON_Science] All Techs",		Tip = "LOC_CHEAT_MENU_AllTECH_TOOLTIP",		Fn = CompleteAllResearch },
		{ Text = "[ICON_Culture] All Civics",		Tip = "LOC_CHEAT_MENU_AllCIVIC_TOOLTIP",	Fn = CompleteAllCivic },
	});
	AddButtonRow(Controls.EmpireButtons, {
		{ Key = "EraPlus",	Text = "Era +",		Tip = "Add the selected amount of Era Score",		Fn = ChangeEraScore },
		{ Key = "EraMinus",	Text = "Era -",		Tip = "Remove the selected amount of Era Score",	Fn = ChangeEraScoreBack },
	});
	AddButtonRow(Controls.EmpireButtons, {
		{ Text = "+1 Governor",		Tip = "LOC_CHEAT_MENU_GOVPOINTS",	Fn = ChangeGovPoints },
		{ Text = "Observer",		Tip = "LOC_CHEAT_MENU_OBVS",		Fn = RevealAll },
	});
	AddButtonRow(Controls.CityButtons, {
		{ Text = "Use Selected",	Tip = "Target the city currently selected on the map",	Fn = UseSelectedCity },
		{ Text = "Look At City",	Tip = "Move the camera to the target city",				Fn = LookAtTargetCity },
	});
	AddButtonRow(Controls.CityButtons, {
		{ Text = "[ICON_Production] Finish Build",	Tip = "Complete the target city's current production",	Fn = CompleteProduction },
		{ Text = "[ICON_Citizen] +1 Pop",			Tip = "Add 1 population to the target city",			Fn = ChangePopulation },
	});
	AddButtonRow(Controls.CityButtons, {
		{ Text = "Full Loyalty",	Tip = "Add +100 loyalty to the target city",	Fn = ChangeCityLoyalty },
		{ Text = "Repair Walls",	Tip = "LOC_CHEAT_MENU_CITYHEAL",				Fn = RestoreCityHealth },
	});
	AddButtonRow(Controls.CityButtons, {
		{ Text = "Repair Pillaged",	Tip = "Repair pillaged buildings, districts and tile improvements",	Fn = RepairCity },
		{ Text = "Raze City",		Tip = "LOC_CHEAT_MENU_DESTROY",										Fn = DestroyCity },
	});
	AddButtonRow(Controls.CityButtons, {
		{ Text = "Capture",		Tip = "Transfer the target city to you",													Fn = CaptureCity },
		{ Text = "Liberate",	Tip = "Return the target city to its previous (or original) owner, if they are still alive",	Fn = LiberateCity },
	});
	AddButtonRow(Controls.CityButtons, {
		{ Text = "Make Free City",	Tip = "Turn the target city into a Free City",															Fn = MakeFreeCity },
		{ Text = "Pillage",			Tip = "Set the city's walls and garrison to 0 HP and pillage its districts, buildings and tile improvements",	Fn = PillageTargetCity },
	});
	AddButtonRow(Controls.CityFoodButtons, {
		{ Key = "SetFood",	Text = "Set +5 [ICON_Food]/turn",	Tip = "Give the target city a permanent food bonus (or penalty) of exactly this amount per turn",	Fn = SetFoodBonus },
		{ Text = "Clear Food Bonus",	Tip = "Remove the target city's cheat food bonus",	Fn = ClearFoodBonus },
	});
	AddButtonRow(Controls.UnitPickButtons, {
		{ Text = "Pick Unit Tile",	Tip = "Click this, then click any tile on the map to target a unit there (yours, AI or city-state)",	Fn = PickUnitTile },
		{ Text = "Use Selected",	Tip = "Target the unit currently selected on the map",													Fn = UseSelectedUnit },
	});
	AddButtonRow(Controls.UnitButtons, {
		{ Text = "Restore Moves",	Tip = "LOC_CHEAT_MENU_MOVES",	Fn = UnitMovementChange },
		{ Text = "+5 Moves",		Tip = "LOC_CHEAT_MENU_MOVE",	Fn = UnitAddMovement },
	});
	AddButtonRow(Controls.UnitButtons, {
		{ Text = "Heal",			Tip = "LOC_CHEAT_MENU_HEAL",	Fn = UnitHealChange },
		{ Text = "Promote",			Tip = "LOC_CHEAT_MENU_XP",		Fn = UnitPromote },
	});
	AddButtonRow(Controls.UnitButtons, {
		{ Text = "Corps",			Tip = "LOC_FORM_CORPS",				Fn = UnitFormCorps },
		{ Text = "Army",			Tip = "LOC_FORM_ARMY",				Fn = UnitFormArmy },
		{ Text = "Duplicate",		Tip = "Duplicate the target unit, including its experience and promotions",	Fn = OnDuplicate },
	});
	AddButtonRow(Controls.UnitButtons, {
		{ Text = "Max Promote",	Tip = "Give the target unit every promotion in its promotion tree",				Fn = UnitMaxPromote },
		{ Text = "Delete",		Tip = "Delete the target unit (any owner)",											Fn = DeleteTargetUnit },
		{ Text = "Teleport",	Tip = "Click this, then click the destination tile to move the target unit there",	Fn = TeleportPick },
	});
	AddButtonRow(Controls.SpawnButtons, {
		{ Text = "Spawn unit",	Tip = "Create the unit type chosen above next to the chosen city, owned by the civ chosen in 'For'",	Fn = SpawnSelectedUnit },
	});
	AddButtonRow(Controls.DiploButtons, {
		{ Text = "Meet",		Tip = "Both civs meet each other",	Fn = DiploMeet },
		{ Text = "Embassy",		Tip = "Both civs get an embassy",	Fn = DiploEmbassy },
		{ Text = "Delegation",	Tip = "Both civs get a delegation",	Fn = DiploDelegation },
	});
	AddButtonRow(Controls.DiploButtons, {
		{ Text = "Declare War",	Tip = "'Civ' declares war on 'With'",	Fn = DiploWar },
		{ Text = "Make Peace",	Tip = "'Civ' makes peace with 'With'",	Fn = DiploPeace },
	});
	AddButtonRow(Controls.DiploButtons, {
		{ Text = "Friendship",	Tip = "Declare friendship between both civs",									Fn = DiploFriend },
		{ Text = "Apply Alliance",	Tip = "Form an alliance of the type chosen above (replaces an existing one), remove it, or switch its permanence on or off",	Fn = DiploAlly },
	});
	AddButtonRow(Controls.DiploButtons, {
		{ Text = "Unite My Friends & Allies",	Tip = "Every civ you are friends or allied with declares friendship with every other one",	Fn = UniteFriendsNow },
	});
	AddButtonRow(Controls.DiploOpinionButtons, {
		{ Key = "OpnAdd",		Text = "Add opinion",		Tip = "Add the amount above to the AI's opinion of you, as a 'Cheat Menu' reason. The game never removes these, so lower it again with Remove.",	Fn = DiploOpinionAdd },
		{ Key = "OpnRemove",	Text = "Remove opinion",	Tip = "Lower the AI's opinion of you by the amount above (adds a negative 'Cheat Menu' reason)",	Fn = DiploOpinionRemove },
	});
	AddButtonRow(Controls.DiploOpinionButtons, {
		{ Text = "Friendly",	Tip = "Make peace if at war and end declared friendship (unless allied), then add the opinion needed to bring the AI's score into the Friendly range. The mood changes on the AI's turn.",	Fn = DiploFriendly },
		{ Text = "Neutral",		Tip = "Same as Friendly, but adds the opinion needed for the Neutral range",	Fn = DiploNeutral },
	});
	AddButtonRow(Controls.DiploOpinionButtons, {
		{ Text = "Unfriendly",			Tip = "Same as Friendly, but adds the opinion needed for the Unfriendly range (stays above the point where the AI would denounce you)",	Fn = DiploUnfriendly },
		{ Text = "Declare Friendship",	Tip = "Declare friendship between both civs",	Fn = DiploFriend },
	});
	AddButtonRow(Controls.DiploOpinionButtons, {
		{ Text = "Dump diplomacy data to Lua.log",	Tip = "Write the game's diplomacy tables, related settings and the selected AI's live reasons to Lua.log for debugging",	Fn = DiploDumpData },
	});
	AddButtonRow(Controls.ResClassButtons, {
		{ Key = "ResBonus",		Text = "+3 Bonus",		Tip = "Add the amount above of every bonus resource",		Fn = AddBonusResources },
		{ Key = "ResStrategic",	Text = "+3 Strategic",	Tip = "Add the amount above of every strategic resource",	Fn = AddStrategicResources },
		{ Key = "ResLuxury",	Text = "+3 Luxury",		Tip = "Add the amount above of every luxury resource",		Fn = AddLuxuryResources },
	});
	AddButtonRow(Controls.ResButtons, {
		{ Key = "ResSelected",	Text = "Add selected resource",	Tip = "Add the amount above of the resource chosen in the list",	Fn = AddSelectedResource },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Key = "AutoNuke",			Text = "Auto-recommission reactors",	Tip = "Each turn, recommission any of your nuclear reactors that reached the age below",	Fn = ToggleAutoNuke },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Key = "NukeThreshold",	Text = "Recommission at reactor age",	Tip = "Click to cycle 5 / 10 / 15 / 20 turns",	Fn = CycleNukeThreshold },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Text = "Recommission all reactors now",	Fn = RecommissionReactorsNow },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Key = "AutoRepair",		Text = "Auto-repair pillaged",	Tip = "Each turn, repair pillaged buildings, districts and improvements in your cities",	Fn = ToggleAutoRepair },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Text = "Repair all my cities now",	Fn = RepairAllMyCitiesNow },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Text = "Max-promote all combat units & spies",	Tip = "Give every combat unit and spy you own all promotions in its tree",	Fn = PromoteAllMaxNow },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Key = "AutoPromote",	Text = "Auto max-promote new units",	Tip = "Newly created combat units and spies get every promotion automatically",	Fn = ToggleAutoPromote },
	});
	AddButtonRow(Controls.AutoButtons, {
		{ Key = "AutoHeal",	Text = "Auto-heal units",	Tip = "Your units are healed to full whenever they take damage (combat, radiation/fallout, storms, attrition) and at the start of each of your turns",	Fn = ToggleAutoHeal },
		{ Text = "Heal all units",	Tip = "Heal every damaged unit you own to full health now",	Fn = HealAllMyUnitsNow },
	});
end

-- // ----------------------------------------------------------------------------------------------
-- // Panel Control and Checkbox Attach
-- // ----------------------------------------------------------------------------------------------
function UpdateCheatPanel(hideCheatPanel)
	CM.Hidden = hideCheatPanel;
	Controls.CheatPanel:SetHide(hideCheatPanel);
	Controls.ToggleCheatPanel:SetCheck(not hideCheatPanel);
	RefreshTracker();
end
function CM_TogglePanel()
	if GameConfiguration.IsNetworkMultiplayer() then
		return;
	end
	UpdateCheatPanel(not CM.Hidden);
end
function InitDropdown()
	local parent = ContextPtr:LookUpControl("/InGame/WorldTracker/CivicsCheckButton");
	if parent == nil then return end;
	Controls.CheatPanelStack:ChangeParent(parent);
	parent:ReprocessAnchoring();
	Events.LoadGameViewStateDone.Remove(InitDropdown);
end
function OnLoadGameViewStateDone()
	CM.GameReady = true;
	AttachPanelToWorldTracker();
	m_CityListDirty = true;
	if m_ActiveTab == "City" then
		RefreshCityList();
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // Events
-- // ----------------------------------------------------------------------------------------------
function OnCitySelectionChanged(owner, cityID, i, j, k, isSelected, isEditable)
	if isSelected and owner ~= nil and cityID ~= nil then
		CM_SetTargetCity(owner, cityID);
	end
end
function OnUnitSelectionChanged(owner, unitID, i, j, k, isSelected, isEditable)
	if isSelected and owner ~= nil and unitID ~= nil and m_PickMode == nil then
		CM_SetTargetUnit(owner, unitID);
	end
end
function OnCityListChanged()
	m_CityListDirty = true;
	if not m_IsLoading and m_ActiveTab == "City" and not CM.Hidden then
		RefreshCityList();
	end
end
function OnCityPopulationChanged(owner, cityID)
	if m_ActiveTab == "City" then
		local pCity = CM_GetTargetCity();
		if pCity ~= nil and pCity:GetOwner() == owner and pCity:GetID() == cityID then
			CM_OnTargetCityChanged();
		end
	end
end
function OnTurnBegin()
	AttachPanelToWorldTracker();
	OnLocalPlayerTurnBegin();
	if m_ActiveTab == "Diplomacy" then
		CM_OnDiploChanged();
	elseif m_ActiveTab == "Auto" then
		CM_RefreshAuto();
	end
end
local function IsToggleCombo(pInputStruct)
	if pInputStruct:GetKey() ~= KEY_C then
		return false;
	end
	if pInputStruct.IsShiftDown == nil or pInputStruct.IsControlDown == nil then
		return false;
	end
	return pInputStruct:IsShiftDown() and pInputStruct:IsControlDown();
end
function OnInputHandler( pInputStruct )
	local uiMsg = pInputStruct:GetMessageType();
	if m_PickMode ~= nil then
		if uiMsg == MouseEvents.LButtonDown then
			return true;
		elseif uiMsg == MouseEvents.LButtonUp then
			OnTilePicked(UI.GetCursorPlotID());
			return true;
		elseif uiMsg == MouseEvents.RButtonUp or (uiMsg == KeyEvents.KeyUp and pInputStruct:GetKey() == Keys.VK_ESCAPE) then
			EndPick();
			CM_Status("Tile picking cancelled");
			return true;
		end
	end
	if uiMsg == KeyEvents.KeyUp and IsToggleCombo(pInputStruct) then
		CM_TogglePanel();
		return true;
	end
	return false;
end

-- // ----------------------------------------------------------------------------------------------
-- // Init
-- // ----------------------------------------------------------------------------------------------
local function SafeCall(label, fn, ...)
	local ok, err = pcall(fn, ...);
	if not ok then
		print("[CheatMenu] " .. label .. " failed: " .. tostring(err));
	end
	return ok;
end
local function AddEvent(eventName, handler)
	if Events[eventName] ~= nil then
		Events[eventName].Add(handler);
	else
		print("[CheatMenu] Event not available: " .. eventName);
	end
end
local function InitializeControls()
	m_Tabs = {
		Empire		= { Button = Controls.TabEmpire,	Content = Controls.EmpireTab,	Buttons = Controls.EmpireButtons },
		City		= { Button = Controls.TabCity,		Content = Controls.CityTab,		Buttons = Controls.CityButtons,		Extra = { Controls.CityFoodButtons } },
		Units		= { Button = Controls.TabUnits,		Content = Controls.UnitsTab,	Buttons = Controls.UnitButtons,		Extra = { Controls.UnitPickButtons, Controls.SpawnButtons } },
		Diplomacy	= { Button = Controls.TabDiplo,		Content = Controls.DiploTab,	Buttons = Controls.DiploButtons,	Extra = { Controls.DiploOpinionButtons } },
		Resources	= { Button = Controls.TabRes,		Content = Controls.ResTab,		Buttons = Controls.ResClassButtons,	Extra = { Controls.ResButtons } },
		Auto		= { Button = Controls.TabAuto,		Content = Controls.AutoTab,		Buttons = Controls.AutoButtons },
	};
	for tabName, tab in pairs(m_Tabs) do
		local name = tabName;
		tab.Button:RegisterCallback(Mouse.eLClick, function() SelectTab(name); end);
		tab.Button:RegisterCallback(Mouse.eMouseEnter, PlayHover);
	end
	Controls.HeaderTitle:RegisterCallback(Mouse.eLClick, ToggleCollapsed);
	Controls.CollapseButton:RegisterCallback(Mouse.eLClick, ToggleCollapsed);
	Controls.CloseButton:RegisterCallback(Mouse.eLClick, function() UpdateCheatPanel(true); end);
	Controls.CityPrev:RegisterCallback(Mouse.eLClick, function() CycleCity(-1); end);
	Controls.CityNext:RegisterCallback(Mouse.eLClick, function() CycleCity(1); end);
	Controls.ToggleCheatPanel:RegisterCheckHandler(function() UpdateCheatPanel(not CM.Hidden); end);
	Controls.ToggleCheatPanel:SetCheck(true);
end
function Initialize()
	m_IsLoading = true;
	SafeCall("Event hooks", function()
		AddEvent("LoadGameViewStateDone", OnLoadGameViewStateDone);
		AddEvent("LoadGameViewStateDone", InitDropdown);
		AddEvent("InputActionTriggered", OnInputActionTriggered);
		AddEvent("CitySelectionChanged", OnCitySelectionChanged);
		AddEvent("CityAddedToMap", OnCityListChanged);
		AddEvent("CityRemovedFromMap", OnCityListChanged);
		AddEvent("CityPopulationChanged", OnCityPopulationChanged);
		AddEvent("LocalPlayerTurnBegin", OnTurnBegin);
		AddEvent("UnitSelectionChanged", OnUnitSelectionChanged);
		AddEvent("UnitAddedToMap", OnUnitAddedToMap);
		AddEvent("UnitDamageChanged", OnUnitDamageChanged);
		AddEvent("AllianceEnded", CM_OnAllianceEnded);
		AddEvent("AllianceAvailable", CM_OnAllianceAvailable);
		AddEvent("GameCoreEventPublishComplete", CM_OnGameCoreEventPublishComplete);
		LuaEvents.WorldInput_WBSelectPlot.Add(OnWBSelectPlot);
		ContextPtr:SetInputHandler(OnInputHandler, true);
	end);
	SafeCall("Load settings", CM_LoadSettings);
	SafeCall("Controls", InitializeControls);
	SafeCall("Buttons", BuildTabs);
	SafeCall("Amount dropdown", InitAmountPulldown);
	SafeCall("Alliance dropdown", InitAlliancePulldown);
	SafeCall("Resource dropdown", InitResourcePulldown);
	SafeCall("Spawn dropdowns", InitSpawnPulldowns);
	SafeCall("Steppers", function()
		SetupStepper("Food", "FoodAmount", -127, 127);
		SetupStepper("Res", "ResourceAmount", 1, 999);
		SetupStepper("Opn", "OpinionAmount", 1, 127);
		UpdateStepperLabels();
	end);
	SafeCall("Select tab", SelectTab, "Empire");
	if GameConfiguration.IsNetworkMultiplayer() then
		UpdateCheatPanel(true);
		Controls.ToggleCheatPanel:SetHide(true);
	else
		UpdateCheatPanel(false);
	end
	m_IsLoading = false;
end
Initialize();
