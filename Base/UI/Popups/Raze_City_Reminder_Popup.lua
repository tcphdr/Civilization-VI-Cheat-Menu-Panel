local g_pSelectedCity;

function OnButton1()
	local tParameters = {};
	tParameters[UnitOperationTypes.PARAM_FLAGS] = 0;
	if (g_pSelectedCity ~= nil and CityManager.CanStartCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters)) then
		UI.DeselectAllCities();
		CityManager.RequestCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters);
	end
	OnClose();
end
function OnButton2()
	local tParameters = {};
	tParameters[UnitOperationTypes.PARAM_FLAGS] = 1;
	if (g_pSelectedCity ~= nil and CityManager.CanStartCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters)) then
		UI.DeselectAllCities();
		CityManager.RequestCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters);
	end
	OnClose();
end
function OnButton3()
	local tParameters = {};
	tParameters[UnitOperationTypes.PARAM_FLAGS] = 2;
	if (g_pSelectedCity ~= nil and CityManager.CanStartCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters)) then
		CityManager.RequestCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters);
	end
	OnClose();
end
function OnButton4()
	if g_pSelectedCity == nil then
		OnClose();
		return;
	end
	local tParameters = {};
	tParameters[UnitOperationTypes.PARAM_FLAGS] = 3;
	if (CityManager.CanStartCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters)) then
		UI.DeselectAllCities();
		CityManager.RequestCommand( g_pSelectedCity, CityCommandTypes.DESTROY, tParameters);
		UI.PlaySound("RAZE_CITY");
	elseif ExposedMembers.MOD_CheatMenu ~= nil and ExposedMembers.MOD_CheatMenu.DestroyCityDirect ~= nil then
		UI.DeselectAllCities();
		ExposedMembers.MOD_CheatMenu.DestroyCityDirect(g_pSelectedCity:GetOwner(), g_pSelectedCity:GetID());
		UI.PlaySound("RAZE_CITY");
	end
	OnClose();
end
function OnClose()
	UIManager:DequeuePopup( ContextPtr );
	ContextPtr:SetHide(true);
end

function ShowRazeCityReminderPopup(pCity)
	local localPlayerID = Game.GetLocalPlayer();
	local localPlayer = Players[localPlayerID];
	if (localPlayer == nil or pCity == nil) then
		return false;
	end
	g_pSelectedCity = pCity;
	local bOwnCity = (pCity:GetOwner() == localPlayerID);
	Controls.PanelHeader:LocalizeAndSetText("LOC_DESTROY_CITY_HEADER");
	Controls.CityHeader:LocalizeAndSetText("LOC_RAZE_CITY_NAME_LABEL");
	Controls.CityName:LocalizeAndSetText(pCity:GetName());
	Controls.CityPopulation:LocalizeAndSetText("LOC_RAZE_CITY_POPULATION_LABEL");
	Controls.NumPeople:SetText(tostring(pCity:GetPopulation()));
	Controls.CityDistricts:LocalizeAndSetText("LOC_DESTROY_CITY_DISTRICTS_LABEL");
	local iNumDistricts = pCity:GetDistricts():GetNumZonedDistrictsRequiringPopulation();
	Controls.NumDistricts:SetText(tostring(iNumDistricts));
	local eOwnerBeforeOccupation = pCity:GetOwnerBeforeOccupation();
	if (bOwnCity and eOwnerBeforeOccupation ~= nil and eOwnerBeforeOccupation >= 0 and localPlayer:GetDiplomacy():CanLiberateCityTo(eOwnerBeforeOccupation)) then
		Controls.Button2:LocalizeAndSetText("LOC_RAZE_CITY_LIBERATE_FOUNDER_BUTTON_LABEL", PlayerConfigurations[eOwnerBeforeOccupation]:GetCivilizationShortDescription());
		Controls.Button2:LocalizeAndSetToolTip("LOC_DESTROY_CITY_LIBERATE_EXPLANATION");
		Controls.Button2:SetHide(false);
	else
		Controls.Button2:SetHide(true);
	end
	Controls.Button3:LocalizeAndSetText("LOC_RAZE_CITY_KEEP_BUTTON_LABEL");
	Controls.Button3:LocalizeAndSetToolTip("LOC_KEEP_CITY_EXPLANATION");
	Controls.Button4:LocalizeAndSetText("LOC_RAZE_CITY_RAZE_BUTTON_LABEL");
	if pCity:IsCapital() then
		Controls.Button4:LocalizeAndSetToolTip("LOC_RAZE_CITY_RAZE_DISABLED_EXPLANATION");
		Controls.Button4:SetDisabled(true);
	else
		Controls.Button4:LocalizeAndSetToolTip("LOC_RAZE_CITY_EXPLANATION");
		Controls.Button4:SetDisabled(false);
	end
	Controls.PopupStack:CalculateSize();
	Controls.PopupStack:ReprocessAnchoring();
	Controls.RazeCityPanel:ReprocessAnchoring();
	ContextPtr:SetHide(false);
	return true;
end
function OnInputHandler( pInputStruct )
	if pInputStruct:GetMessageType() == KeyEvents.KeyUp and pInputStruct:GetKey() == Keys.VK_ESCAPE then
		OnClose();
	end
	return true;
end
function OnShowRazeCityReminderPopup( player, civic )
	if player == Game.GetLocalPlayer() then
		if ShowRazeCityReminderPopup(UI.GetHeadSelectedCity()) then
			UIManager:QueuePopup( ContextPtr, PopupPriority.Current);
		end
	end
end
function OnCheatMenuRazeCity( ownerID, cityID )
	local pOwner = Players[ownerID];
	if pOwner == nil then
		return;
	end
	if ShowRazeCityReminderPopup(pOwner:GetCities():FindID(cityID)) then
		UIManager:QueuePopup( ContextPtr, PopupPriority.Current);
	end
end

function Initialize()
	ContextPtr:SetHide(true)
	ContextPtr:SetInputHandler( OnInputHandler, true );
	Controls.Button1:RegisterCallback(Mouse.eLClick, OnButton1);
	Controls.Button2:RegisterCallback(Mouse.eLClick, OnButton2);
	Controls.Button3:RegisterCallback(Mouse.eLClick, OnButton3);
	Controls.Button4:RegisterCallback(Mouse.eLClick, OnButton4);
	LuaEvents.NotificationPanel_OpenRazeCityChooser.Add(OnShowRazeCityReminderPopup);
	Controls.ModalScreenClose:RegisterCallback(Mouse.eLClick, OnClose);
	LuaEvents.ShowRazeCityReminderPopup.Add(OnShowRazeCityReminderPopup);
	LuaEvents.CheatMenu_ShowRazePopup.Add(OnCheatMenuRazeCity);
	if ( not ExposedMembers.MOD_CheatMenu) then ExposedMembers.MOD_CheatMenu = {}; end
	ExposedMembers.MOD_CheatMenu.DestroyCity = OnShowRazeCityReminderPopup;
	ExposedMembers.MOD_CheatMenu_Initialized = true;
end
Initialize();
