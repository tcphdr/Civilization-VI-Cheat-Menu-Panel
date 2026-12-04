-- // ----------------------------------------------------------------------------------------------
-- // Author: Sparrow
-- // DateCreated: 01/24/2019 2:27:04 PM
-- // UI context: wrappers for every cheat (validation + status text), target pickers, automation
-- // and hotkey routing. Included by Cheat_Panel_World_Tracker.lua.
-- // ----------------------------------------------------------------------------------------------
include("Civ6Common");
include("InstanceManager");
include("SupportFunctions");
include("PopupDialog");
include("AnimSidePanelSupport");

local playerID 						= Game.GetLocalPlayer();
local pPlayer 						= Players[playerID];
local pNewGP 						= 1;
local pNewPopulation				= 1;
local pNewLoyalty					= 100;
local pGoldMore						= 100000;

CM_MAX_CUSTOM_AMOUNT = 999999999;
CM = {
	PlayerID		= playerID,
	Amounts			= { 1, 5, 10, 15, 20, 25, 50, 100, 1000, 10000, 100000, 1000000 },
	AmountIndex		= 9,
	CustomAmount	= 500,
	TargetOwner		= nil,
	TargetCity		= nil,
	DiploActor		= nil,
	DiploTarget		= nil,
	AutoNuke		= false,
	NukeThresholds	= { 5, 10, 15, 20 },
	NukeThreshold	= 5,
	AutoRepair		= false,
	AutoHeal		= false,
	Hidden			= false,
	Collapsed		= false,
	ResourceAmount	= 3,
	ResourceType	= nil,
	FoodAmount		= 5,
	OpinionAmount	= 10,
	SpawnUnitType	= nil,
	SpawnOwner		= nil,
	SpawnCity		= nil,
	AllianceType	= nil,
	TargetUnitOwner	= nil,
	TargetUnitID	= nil,
	AutoPromote		= false,
	GameReady		= false,
};
CM_PROP = {
	AMOUNT			= "CHEATMENU_AMOUNT_INDEX_V2",
	CUSTOM_AMOUNT	= "CHEATMENU_CUSTOM_AMOUNT",
	AUTO_PROMOTE	= "CHEATMENU_AUTO_PROMOTE",
	AUTO_NUKE		= "CHEATMENU_AUTO_NUKE",
	NUKE_THRESHOLD	= "CHEATMENU_NUKE_THRESHOLD",
	AUTO_REPAIR		= "CHEATMENU_AUTO_REPAIR",
	AUTO_HEAL		= "CHEATMENU_AUTO_HEAL",
	COLLAPSED		= "CHEATMENU_COLLAPSED",
};

-- // ----------------------------------------------------------------------------------------------
-- // HELPERS
-- // ----------------------------------------------------------------------------------------------
function CM_CanCheat()
	return pPlayer ~= nil and pPlayer:IsHuman() and not GameConfiguration.IsNetworkMultiplayer();
end
function CM_Status(text)
	if Controls.StatusLabel ~= nil then
		Controls.StatusLabel:SetText(text or "");
	end
	if CM_ResizePanel ~= nil then
		CM_ResizePanel();
	end
end
function CM_Call(fnName, ...)
	local api = ExposedMembers.MOD_CheatMenu;
	if api == nil or api[fnName] == nil then
		print("[CheatMenu] Gameplay function not loaded: " .. tostring(fnName));
		CM_Status("Cheat backend not loaded: " .. tostring(fnName));
		return nil;
	end
	return api[fnName](...);
end
function CM_FormatAmount(value)
	local text = tostring(math.floor(value));
	local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse();
	return (formatted:gsub("^,", ""));
end
function CM_IsCustomAmount()
	return CM.AmountIndex == #CM.Amounts + 1;
end
function CM_GetAmount()
	if CM_IsCustomAmount() then
		return math.max(1, math.min(CM_MAX_CUSTOM_AMOUNT, math.floor(CM.CustomAmount or 1)));
	end
	return CM.Amounts[CM.AmountIndex] or CM.Amounts[1];
end
function CM_GetPlayerName(id)
	if id == playerID then
		return "You";
	end
	local pConfig = PlayerConfigurations[id];
	if pConfig == nil then
		return "Player " .. tostring(id);
	end
	return Locale.Lookup(pConfig:GetCivilizationShortDescription());
end
function CM_GetAlivePlayers()
	local list = {};
	if PlayerManager ~= nil and PlayerManager.GetAlive ~= nil then
		for _, p in ipairs(PlayerManager.GetAlive()) do
			table.insert(list, p);
		end
	else
		for i = 0, 63 do
			local p = Players[i];
			if p ~= nil and p:IsAlive() then
				table.insert(list, p);
			end
		end
	end
	return list;
end
function CM_BuildCityList()
	local list = {};
	for _, p in ipairs(CM_GetAlivePlayers()) do
		if not p:IsBarbarian() then
			local id = p:GetID();
			local ownerName = CM_GetPlayerName(id);
			for _, pCity in p:GetCities():Members() do
				local cityName = Locale.Lookup(pCity:GetName());
				table.insert(list, { Owner = id, ID = pCity:GetID(), Name = cityName, OwnerName = ownerName, Text = cityName .. "  (" .. ownerName .. ")" });
			end
		end
	end
	table.sort(list, function(a, b)
		local aMine, bMine = (a.Owner == playerID), (b.Owner == playerID);
		if aMine ~= bMine then
			return aMine;
		end
		if a.OwnerName ~= b.OwnerName then
			return a.OwnerName < b.OwnerName;
		end
		return a.Name < b.Name;
	end);
	return list;
end
function CM_BuildCivList()
	local list = {};
	local pLocalDiplo = pPlayer:GetDiplomacy();
	for _, p in ipairs(CM_GetAlivePlayers()) do
		if not p:IsBarbarian() then
			local id = p:GetID();
			local name = CM_GetPlayerName(id);
			local isMajor = p:IsMajor();
			local text = name;
			if not isMajor then
				text = text .. " (City-State)";
			end
			if id ~= playerID and not pLocalDiplo:HasMet(id) then
				text = text .. " (unmet)";
			end
			table.insert(list, { ID = id, Name = name, Text = text, Major = isMajor });
		end
	end
	table.sort(list, function(a, b)
		if (a.ID == playerID) ~= (b.ID == playerID) then
			return a.ID == playerID;
		end
		if a.Major ~= b.Major then
			return a.Major;
		end
		return a.Name < b.Name;
	end);
	return list;
end
function CM_GetRelationshipText(actorID, targetID)
	if actorID == nil or targetID == nil or actorID == targetID then
		return "";
	end
	local ok, text = pcall(function()
		local dActor = Players[actorID]:GetDiplomacy();
		if not dActor:HasMet(targetID) then
			return "Have not met";
		end
		if dActor:IsAtWarWith(targetID) then
			return "At war";
		end
		local pAiPlayer, otherID = Players[actorID], targetID;
		if pAiPlayer:IsHuman() then
			pAiPlayer, otherID = Players[targetID], actorID;
		end
		local pAi = pAiPlayer:GetDiplomaticAI();
		local kState = GameInfo.DiplomaticStates[pAi:GetDiplomaticStateIndex(otherID)];
		local text = (kState ~= nil) and Locale.Lookup(kState.Name) or "Unknown";
		local allianceType = CM_GetAllianceTypeName(actorID, targetID);
		if allianceType ~= nil then
			text = text .. ", " .. Locale.Lookup(GameInfo.Alliances[allianceType].Name);
		end
		local api = ExposedMembers.MOD_CheatMenu;
		local okScore, score = pcall(function() return (api ~= nil and api.GetOpinionScore ~= nil) and api.GetOpinionScore(pAiPlayer:GetID(), otherID) or pAi:GetDiplomaticScore(otherID); end);
		if okScore and score ~= nil then
			text = text .. "  (score " .. tostring(score) .. ")";
		end
		local okBonus, bonus = pcall(function() return (api ~= nil and api.GetCheatOpinionTotal ~= nil) and api.GetCheatOpinionTotal(pAiPlayer:GetID(), otherID) or nil; end);
		if okBonus and bonus ~= nil and bonus ~= 0 then
			text = text .. "  cheat " .. (bonus > 0 and "+" or "") .. tostring(bonus);
		end
		return text;
	end);
	return ok and ("Relationship: " .. tostring(text)) or "";
end

-- // ----------------------------------------------------------------------------------------------
-- // TARGET CITY (follows map selection, can be overridden from the City tab)
-- // ----------------------------------------------------------------------------------------------
function CM_SetTargetCity(ownerID, cityID)
	CM.TargetOwner, CM.TargetCity = ownerID, cityID;
	if CM_OnTargetCityChanged ~= nil then
		CM_OnTargetCityChanged();
	end
end
function CM_GetTargetCity()
	if CM.TargetOwner ~= nil and CM.TargetCity ~= nil and Players[CM.TargetOwner] ~= nil then
		local pCity = Players[CM.TargetOwner]:GetCities():FindID(CM.TargetCity);
		if pCity ~= nil then
			return pCity;
		end
	end
	return UI.GetHeadSelectedCity();
end
local function WithTargetCity(fn)
	if not CM_CanCheat() then
		return;
	end
	local pCity = CM_GetTargetCity();
	if pCity == nil then
		CM_Status("No target city - click one on the map or pick one in the City tab");
		return;
	end
	fn(pCity, pCity:GetOwner(), pCity:GetID(), Locale.Lookup(pCity:GetName()));
	if CM_OnTargetCityChanged ~= nil then
		CM_OnTargetCityChanged();
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // TARGET UNIT (follows unit selection, or any unit picked from a tile in the Units tab)
-- // ----------------------------------------------------------------------------------------------
function CM_SetTargetUnit(ownerID, unitID)
	CM.TargetUnitOwner, CM.TargetUnitID = ownerID, unitID;
	if CM_OnTargetUnitChanged ~= nil then
		CM_OnTargetUnitChanged();
	end
end
function CM_GetTargetUnit()
	if CM.TargetUnitOwner ~= nil and CM.TargetUnitID ~= nil then
		local pUnit = UnitManager.GetUnit(CM.TargetUnitOwner, CM.TargetUnitID);
		if pUnit ~= nil then
			return pUnit;
		end
	end
	return UI.GetHeadSelectedUnit();
end
function CM_GetUnitLabel(pUnit)
	if pUnit == nil then
		return "(no unit)";
	end
	return Locale.Lookup(pUnit:GetName()) .. " (" .. CM_GetPlayerName(pUnit:GetOwner()) .. ")";
end
local function WithSelectedUnit(fn, label)
	if not CM_CanCheat() then
		return;
	end
	local pUnit = CM_GetTargetUnit();
	if pUnit == nil then
		CM_Status("Select a unit, or pick one from a tile in the Units tab");
		return;
	end
	local unitLabel = CM_GetUnitLabel(pUnit);
	fn(pUnit, pUnit:GetID(), pUnit:GetOwner());
	if pUnit:GetOwner() == playerID then
		pcall(function()
			UI.DeselectUnit(pUnit);
			UI.SelectUnit(pUnit);
		end);
	end
	CM_Status(unitLabel .. ": " .. label);
	if CM_OnTargetUnitChanged ~= nil then
		CM_OnTargetUnitChanged();
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // MENU BUTTON FUNCTIONS - EMPIRE
-- // ----------------------------------------------------------------------------------------------
local function ApplyEraScore(amount)
	if CM_CanCheat() then
		local result = CM_Call("ChangeEraScore", playerID, amount);
		local text = ((amount > 0) and "+" or "-") .. CM_FormatAmount(math.abs(amount)) .. " Era Score";
		if result == nil or (result.Before ~= nil and result.After ~= nil and result.Before == result.After) then
			text = text .. " - the game didn't change it (see Lua.log)";
		elseif result.After ~= nil then
			text = text .. " (now " .. result.After .. ")";
		end
		CM_Status(text);
	end
	RefreshActionPanel();
end
function ChangeEraScore()
	ApplyEraScore(CM_GetAmount());
end
function ChangeEraScoreBack()
	ApplyEraScore(-CM_GetAmount());
end
function ChangeGold()
	if CM_CanCheat() then
		local amount = CM_GetAmount();
		CM_Call("ChangeGold", playerID, amount);
		CM_Status("+" .. CM_FormatAmount(amount) .. " [ICON_Gold] Gold");
	end
end
function ChangeGoldMore()
	if CM_CanCheat() then
		CM_Call("ChangeGold", playerID, pGoldMore);
		CM_Status("+" .. CM_FormatAmount(pGoldMore) .. " [ICON_Gold] Gold");
	end
end
function ChangeFaith()
	if CM_CanCheat() then
		local amount = CM_GetAmount();
		CM_Call("ChangeFaith", playerID, amount);
		CM_Status("+" .. CM_FormatAmount(amount) .. " [ICON_Faith] Faith");
	end
end
function CompleteAllResearch()
	if CM_CanCheat() then
		CM_Call("CompleteAllResearch", playerID);
		CM_Status("All technologies completed");
	end
end
function CompleteAllCivic()
	if CM_CanCheat() then
		CM_Call("CompleteAllCivic", playerID);
		CM_Status("All civics completed");
	end
end
function CompleteResearch()
	if not CM_CanCheat() then
		return;
	end
	local pTechs = pPlayer:GetTechs()
	local pRTech = pTechs:GetResearchingTech()
	if pRTech >= 0 then
		local pResearchComplete = pTechs:GetResearchCost(pRTech) - pTechs:GetResearchProgress(pRTech)
		CM_Call("CompleteResearch", playerID, pResearchComplete);
		CM_Status(Locale.Lookup(GameInfo.Technologies[pRTech].Name) .. " completed");
	else
		CM_Status("No technology is being researched");
	end
end
function CompleteCivic()
	if not CM_CanCheat() then
		return;
	end
	local pCivics = pPlayer:GetCulture()
	local pRCivic = pCivics:GetProgressingCivic()
	if pRCivic >= 0 then
		local pCivicComplete = pCivics:GetCultureCost(pRCivic) - pCivics:GetCulturalProgress(pRCivic)
		CM_Call("CompleteCivic", playerID, pCivicComplete);
		CM_Status(Locale.Lookup(GameInfo.Civics[pRCivic].Name) .. " completed");
	else
		CM_Status("No civic is being progressed");
	end
end
function ChangeEnvoy()
	if CM_CanCheat() then
		local amount = CM_GetAmount();
		CM_Call("ChangeEnvoy", playerID, amount);
		CM_Status("+" .. CM_FormatAmount(amount) .. " [ICON_Envoy] Envoys");
	end
end
function ChangeDiplomaticFavor()
	if not CM_CanCheat() then
		return;
	end
	local amount = CM_GetAmount();
	local result = CM_Call("ChangeDiplomaticFavor", playerID, amount);
	if result == nil then
		return;
	end
	local text = "+" .. CM_FormatAmount(amount) .. " [ICON_Favor] Diplomatic Favor";
	if result.Method == nil then
		text = text .. " - the game has no favor function this mod recognises (the available ones were written to Lua.log)";
	elseif result.After ~= nil then
		text = text .. " (now " .. CM_FormatAmount(result.After) .. ")";
	end
	CM_Status(text);
	RefreshActionPanel();
end
function ChangeGovPoints()
	if CM_CanCheat() then
		CM_Call("ChangeGovPoints", playerID, pNewGP);
		CM_Status("+" .. pNewGP .. " Governor Title");
	end
end
function RevealAll()
	if CM_CanCheat() then
		LuaEvents.ChangeFOW(playerID)
		CM_Call("RevealAll", playerID);
		CM_Status("Map observer toggled");
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // MENU BUTTON FUNCTIONS - CITY (target city)
-- // ----------------------------------------------------------------------------------------------
function CompleteProduction()
	WithTargetCity(function(pCity, owner, id, name)
		local hash = pCity:GetBuildQueue():GetCurrentProductionTypeHash();
		if hash == nil or hash == 0 then
			CM_Status(name .. " isn't producing anything");
			return;
		end
		CM_Call("CompleteProduction", owner, id);
		CM_Status(name .. ": production completed");
	end);
end
function ChangePopulation()
	WithTargetCity(function(pCity, owner, id, name)
		CM_Call("ChangePopulation", owner, id, pNewPopulation);
		CM_Status(name .. ": +" .. pNewPopulation .. " [ICON_Citizen] Population");
	end);
end
function RestoreCityHealth()
	WithTargetCity(function(pCity, owner, id, name)
		CM_Call("RestoreCityHealth", owner, id);
		CM_Status(name .. ": walls and garrison repaired");
	end);
end
function ChangeCityLoyalty()
	WithTargetCity(function(pCity, owner, id, name)
		CM_Call("ChangeCityLoyalty", owner, id, pNewLoyalty);
		CM_Status(name .. ": +" .. pNewLoyalty .. " Loyalty");
	end);
end
function RepairCity()
	WithTargetCity(function(pCity, owner, id, name)
		local count = CM_Call("RepairCity", owner, id) or 0;
		CM_Status(name .. ": repaired " .. count .. " pillaged item(s)");
	end);
end
function DestroyCity()
	WithTargetCity(function(pCity, owner, id, name)
		LuaEvents.CheatMenu_ShowRazePopup(owner, id);
	end);
end
local function TransferTargetCity(newOwnerID, verb)
	WithTargetCity(function(pCity, owner, id, name)
		if newOwnerID == nil then
			return;
		end
		if newOwnerID == owner then
			CM_Status(name .. " already belongs to " .. CM_GetPlayerName(owner));
			return;
		end
		local ok = CM_Call("TransferCityTo", owner, id, newOwnerID);
		CM_Status(name .. (ok and (": " .. verb .. " (now " .. CM_GetPlayerName(newOwnerID) .. ")") or ": transfer failed (see Lua.log)"));
		if ok then
			CM.TargetOwner, CM.TargetCity = nil, nil;
		end
	end);
end
function CaptureCity()
	TransferTargetCity(playerID, "captured");
end
function LiberateCity()
	local pCity = CM_GetTargetCity();
	if pCity == nil then
		CM_Status("No target city");
		return;
	end
	local owner = pCity:GetOwner();
	local candidates = {};
	pcall(function() table.insert(candidates, pCity:GetOwnerBeforeOccupation()); end);
	pcall(function() table.insert(candidates, pCity:GetOriginalOwner()); end);
	for _, candidate in ipairs(candidates) do
		if candidate ~= nil and candidate >= 0 and candidate ~= owner and Players[candidate] ~= nil and Players[candidate]:IsAlive() then
			TransferTargetCity(candidate, "liberated");
			return;
		end
	end
	CM_Status(Locale.Lookup(pCity:GetName()) .. " has no living previous owner to liberate it to");
end
function MakeFreeCity()
	WithTargetCity(function(pCity, owner, id, name)
		local ok = CM_Call("MakeFreeCity", owner, id);
		CM_Status(name .. (ok and ": now a Free City" or ": could not become a Free City (see Lua.log)"));
		if ok then
			CM.TargetOwner, CM.TargetCity = nil, nil;
		end
	end);
end
function PillageTargetCity()
	WithTargetCity(function(pCity, owner, id, name)
		local count = CM_Call("PillageCity", owner, id) or 0;
		CM_Status(name .. ": defenses broken, " .. count .. " item(s) pillaged");
	end);
end
function CM_GetFoodBonus(pCity)
	if pCity == nil or GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_P1"] == nil then
		return nil;
	end
	local pBuildings = pCity:GetBuildings();
	local total = 0;
	for _, bit in ipairs({ 1, 2, 4, 8, 16, 32, 64 }) do
		if pBuildings:HasBuilding(GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_P" .. bit].Index) then
			total = total + bit;
		end
		if pBuildings:HasBuilding(GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_N" .. bit].Index) then
			total = total - bit;
		end
	end
	return total;
end
local function ApplyFoodBonus(value)
	WithTargetCity(function(pCity, owner, id, name)
		if GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_P1"] == nil then
			CM_Status("Food helper buildings are not loaded (check Base/Data/CheatMenu_Food.sql in the modinfo)");
			return;
		end
		local result = CM_Call("SetCityFoodBonus", owner, id, value);
		if result == nil then
			CM_Status(name .. ": food bonus failed (see Lua.log)");
		else
			CM_Status(name .. ": cheat food bonus is now " .. (result > 0 and "+" or "") .. result .. " [ICON_Food] per turn");
		end
	end);
end
function SetFoodBonus()
	ApplyFoodBonus(CM.FoodAmount);
end
function ClearFoodBonus()
	ApplyFoodBonus(0);
end
function LookAtTargetCity()
	local pCity = CM_GetTargetCity();
	if pCity ~= nil then
		UI.LookAtPlot(pCity:GetX(), pCity:GetY());
	else
		CM_Status("No target city");
	end
end
function UseSelectedCity()
	local pCity = UI.GetHeadSelectedCity();
	if pCity == nil then
		CM_Status("No city is selected on the map");
		return;
	end
	CM_SetTargetCity(pCity:GetOwner(), pCity:GetID());
end
--function FreeCity()
--	if pCity ~= nil and pPlayer:IsHuman() then
--		ExposedMembers.MOD_CheatMenu.FreeCity(playerID);
--	end
--end

-- // ----------------------------------------------------------------------------------------------
-- // MENU BUTTON FUNCTIONS - UNITS (selected unit)
-- // ----------------------------------------------------------------------------------------------
function UnitPromote()
	WithSelectedUnit(function(pUnit, unitID, owner) CM_Call("UnitPromote", owner, unitID); end, "promoted");
end
function UnitMovementChange()
	WithSelectedUnit(function(pUnit, unitID, owner) CM_Call("UnitMovementChange", owner, unitID); end, "movement restored");
end
function UnitAddMovement()
	WithSelectedUnit(function(pUnit, unitID, owner) CM_Call("UnitAddMovement", owner, unitID); end, "+5 movement");
end
function UnitHealChange()
	WithSelectedUnit(function(pUnit, unitID, owner) CM_Call("UnitHealChange", owner, unitID); end, "healed");
end
function UnitFormCorps()
	WithSelectedUnit(function(pUnit, unitID, owner) CM_Call("UnitFormCorps", owner, unitID); end, "formed corps/fleet");
end
function UnitFormArmy()
	WithSelectedUnit(function(pUnit, unitID, owner) CM_Call("UnitFormArmy", owner, unitID); end, "formed army/armada");
end
function OnDuplicate()
	WithSelectedUnit(function(pUnit, unitID, owner)
		local unitType = GameInfo.Units[pUnit:GetUnitType()].UnitType;
		CM_Call("OnDuplicate", owner, unitID, unitType);
	end, "duplicated (with promotions)");
end
function UnitMaxPromote()
	if not CM_CanCheat() then
		return;
	end
	local pUnit = CM_GetTargetUnit();
	if pUnit == nil then
		CM_Status("Select a unit, or pick one from a tile in the Units tab");
		return;
	end
	local count = CM_Call("PromoteUnitMax", pUnit:GetOwner(), pUnit:GetID(), true) or 0;
	CM_Status(CM_GetUnitLabel(pUnit) .. ": " .. (count > 0 and ("+" .. count .. " promotions") or "no promotions available"));
end
function DeleteTargetUnit()
	if not CM_CanCheat() then
		return;
	end
	local pUnit = CM_GetTargetUnit();
	if pUnit == nil then
		CM_Status("Select a unit, or pick one from a tile in the Units tab");
		return;
	end
	local unitLabel = CM_GetUnitLabel(pUnit);
	local ok = CM_Call("DeleteUnit", pUnit:GetOwner(), pUnit:GetID());
	CM.TargetUnitOwner, CM.TargetUnitID = nil, nil;
	CM_Status(unitLabel .. (ok and ": deleted" or ": delete failed (see Lua.log)"));
	if CM_OnTargetUnitChanged ~= nil then
		CM_OnTargetUnitChanged();
	end
end
function CM_BuildUnitTypeList()
	local list = {};
	for kUnit in GameInfo.Units() do
		local name = Locale.Lookup(kUnit.Name);
		local tags = {};
		if kUnit.Domain == "DOMAIN_SEA" then
			table.insert(tags, "naval");
		elseif kUnit.Domain == "DOMAIN_AIR" then
			table.insert(tags, "air");
		end
		if kUnit.TraitType ~= nil then
			table.insert(tags, "unique");
		end
		local text = name .. ((#tags > 0) and ("  (" .. table.concat(tags, ", ") .. ")") or "");
		table.insert(list, { Type = kUnit.UnitType, Name = name, Text = text });
	end
	table.sort(list, function(a, b)
		if a.Name ~= b.Name then
			return a.Name < b.Name;
		end
		return a.Type < b.Type;
	end);
	return list;
end
function CM_GetSpawnOwner()
	if CM.SpawnOwner ~= nil and Players[CM.SpawnOwner] ~= nil and Players[CM.SpawnOwner]:IsAlive() then
		return CM.SpawnOwner;
	end
	return playerID;
end
function CM_BuildCityListFor(ownerID)
	local list = {};
	local pOwner = (ownerID ~= nil) and Players[ownerID] or nil;
	if pOwner == nil then
		return list;
	end
	local capitalID = nil;
	pcall(function() capitalID = pOwner:GetCities():GetCapitalCity():GetID(); end);
	for _, pCity in pOwner:GetCities():Members() do
		local name = Locale.Lookup(pCity:GetName());
		table.insert(list, { ID = pCity:GetID(), Name = name, Capital = (pCity:GetID() == capitalID), Text = name .. ((pCity:GetID() == capitalID) and "  (capital)" or "") });
	end
	table.sort(list, function(a, b)
		if a.Capital ~= b.Capital then
			return a.Capital;
		end
		return a.Name < b.Name;
	end);
	return list;
end
function CM_GetSpawnCity()
	local ownerID = CM_GetSpawnOwner();
	local pCities = Players[ownerID]:GetCities();
	local pCity = (CM.SpawnCity ~= nil) and pCities:FindID(CM.SpawnCity) or nil;
	if pCity == nil then
		pcall(function() pCity = pCities:GetCapitalCity(); end);
	end
	if pCity == nil then
		for _, pAny in pCities:Members() do
			pCity = pAny;
			break;
		end
	end
	return pCity, ownerID;
end
function SpawnSelectedUnit()
	if not CM_CanCheat() then
		return;
	end
	if CM.SpawnUnitType == nil or GameInfo.Units[CM.SpawnUnitType] == nil then
		CM_Status("Pick a unit type to spawn first");
		return;
	end
	local pCity, ownerID = CM_GetSpawnCity();
	if pCity == nil then
		CM_Status(CM_GetPlayerName(ownerID) .. " has no cities to spawn a unit in");
		return;
	end
	local unitName = Locale.Lookup(GameInfo.Units[CM.SpawnUnitType].Name);
	local cityName = Locale.Lookup(pCity:GetName());
	local result = CM_Call("SpawnUnit", ownerID, CM.SpawnUnitType, pCity:GetX(), pCity:GetY());
	if result == nil or result.Failed then
		CM_Status(unitName .. " for " .. CM_GetPlayerName(ownerID) .. " at " .. cityName .. ": no room to place it (naval units need a coastal city) - see Lua.log");
		return;
	end
	CM_Status(unitName .. " spawned for " .. CM_GetPlayerName(ownerID) .. " at " .. cityName .. " (" .. result.X .. "," .. result.Y .. ")");
end
function CM_TeleportTargetUnit(x, y)
	local pUnit = CM_GetTargetUnit();
	if pUnit == nil then
		CM_Status("No target unit to teleport");
		return;
	end
	local unitLabel = CM_GetUnitLabel(pUnit);
	local ok = CM_Call("TeleportUnit", pUnit:GetOwner(), pUnit:GetID(), x, y);
	CM_Status(unitLabel .. (ok and (": teleported to " .. x .. "," .. y) or ": teleport failed (see Lua.log)"));
	if CM_OnTargetUnitChanged ~= nil then
		CM_OnTargetUnitChanged();
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // MENU BUTTON FUNCTIONS - DIPLOMACY
-- // ----------------------------------------------------------------------------------------------
local DIPLO_TEXT = {
	MEET		= "met",
	WAR			= "declared war",
	PEACE		= "made peace",
	FRIEND		= "declared friendship",
	ALLY		= "formed alliance",
	EMBASSY		= "embassies exchanged",
	DELEGATION	= "delegations exchanged",
	OPINION		= "opinion adjusted",
};
function CM_DiploAction(action, amount)
	if not CM_CanCheat() then
		return;
	end
	local actorID, targetID = CM.DiploActor, CM.DiploTarget;
	if actorID == nil or targetID == nil then
		CM_Status("Pick two civilizations first");
		return;
	end
	if actorID == targetID then
		CM_Status("Pick two different civilizations");
		return;
	end
	local ok = CM_Call("DiploAction", actorID, targetID, action, amount);
	local text = CM_GetPlayerName(actorID) .. " / " .. CM_GetPlayerName(targetID) .. ": " .. (DIPLO_TEXT[action] or action);
	if not ok then
		text = text .. " - failed (see Lua.log)";
	end
	CM_Status(text);
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
function DiploMeet()			CM_DiploAction("MEET"); end
function DiploWar()				CM_DiploAction("WAR"); end
function DiploPeace()			CM_DiploAction("PEACE"); end
function DiploFriend()			CM_DiploAction("FRIEND"); end
local function GetDealEnums()
	return {
		Outgoing	= (DealDirection ~= nil) and DealDirection.OUTGOING or nil,
		Agreements	= (DealItemTypes ~= nil) and DealItemTypes.AGREEMENTS or nil,
		Alliance	= (DealAgreementTypes ~= nil) and DealAgreementTypes.ALLIANCE or nil,
	};
end
local function GetAllianceState(actorID, targetID, label)
	local api = ExposedMembers.MOD_CheatMenu;
	if api == nil or api.AllianceState == nil then
		return nil;
	end
	local ok, state = pcall(api.AllianceState, actorID, targetID, GetDealEnums(), label);
	return ok and state or nil;
end
local function IsAllied(actorID, targetID)
	local state = GetAllianceState(actorID, targetID);
	return state == nil or state.Allied;
end
function CM_GetAllianceTypeName(actorID, targetID)
	local state = GetAllianceState(actorID, targetID);
	if state ~= nil and not state.Allied then
		return nil;
	end
	if state ~= nil and state.Type ~= nil then
		return state.Type;
	end
	local ok, value = pcall(function() return Players[actorID]:GetDiplomacy():GetAllianceType(targetID); end);
	if not ok or value == nil or value == -1 or GameInfo.Alliances == nil then
		return nil;
	end
	for kAlliance in GameInfo.Alliances() do
		if kAlliance.Hash == value or kAlliance.Index == value then
			return kAlliance.AllianceType;
		end
	end
	return nil;
end
local function AllianceTypeLabel(allianceType)
	if allianceType == nil or GameInfo.Alliances == nil or GameInfo.Alliances[allianceType] == nil then
		return "alliance";
	end
	return Locale.Lookup(GameInfo.Alliances[allianceType].Name);
end
local m_Deferred = {};
local function RunDeferred(fDTime, bForce)
	local due, keep = {}, {};
	for _, entry in ipairs(m_Deferred) do
		entry.Left = entry.Left - (fDTime or 0);
		table.insert((bForce or entry.Left <= 0) and due or keep, entry);
	end
	m_Deferred = keep;
	if #m_Deferred == 0 then
		pcall(function() ContextPtr:ClearUpdate(); end);
	end
	for _, entry in ipairs(due) do
		local ok, err = pcall(entry.Fn);
		if not ok then
			print("[CheatMenu] Deferred check failed: " .. tostring(err));
		end
	end
end
function CM_Defer(seconds, fn)
	table.insert(m_Deferred, { Left = seconds, Fn = fn });
	pcall(function() ContextPtr:SetUpdate(RunDeferred); end);
end
function CM_OnGameCoreEventPublishComplete()
	if #m_Deferred > 0 then
		RunDeferred(0, true);
	end
end
local function GetUIAllianceValue(actorID, targetID)
	local ok, value = pcall(function() return Players[actorID]:GetDiplomacy():GetAllianceType(targetID); end);
	if not ok or value == nil or value == -1 or GameInfo.Alliances == nil then
		return nil;
	end
	for kAlliance in GameInfo.Alliances() do
		if kAlliance.Hash == value or kAlliance.Index == value then
			return kAlliance.Hash;
		end
	end
	return nil;
end
local function GetUIAllianceDetails(actorID, targetID)
	local pDiplo = Players[actorID]:GetDiplomacy();
	local function Get(method)
		local ok, value = pcall(function() return pDiplo[method](pDiplo, targetID); end);
		return ok and tostring(value) or "n/a";
	end
	return "type=" .. Get("GetAllianceType") .. ", level=" .. Get("GetAllianceLevel") .. ", turnsLeft=" .. Get("GetAllianceTurnsUntilExpiration");
end
function CM_OnAllianceEnded(aID, bID, allianceType)
	print("[CheatMenu] Event AllianceEnded " .. tostring(aID) .. "/" .. tostring(bID) .. " type=" .. tostring(allianceType));
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
function CM_OnAllianceAvailable(aID, bID)
	print("[CheatMenu] Event AllianceAvailable " .. tostring(aID) .. "/" .. tostring(bID));
end
local function FinishAllianceCheck(check)
	if check == nil then
		return;
	end
	local state = GetAllianceState(check.Actor, check.Target, "deferred check");
	print("[CheatMenu] UI alliance " .. check.Actor .. "->" .. check.Target .. ": " .. GetUIAllianceDetails(check.Actor, check.Target) .. " | " .. check.Target .. "->" .. check.Actor .. ": " .. GetUIAllianceDetails(check.Target, check.Actor));
	local pairText = CM_GetPlayerName(check.Actor) .. " / " .. CM_GetPlayerName(check.Target) .. ": ";
	local nowType = CM_GetAllianceTypeName(check.Actor, check.Target);
	if state == nil then
		CM_Status(pairText .. "could not read the alliance state");
	elseif check.Wanted == "REMOVE" then
		if state.Allied then
			local okTurns, turns = pcall(function() return Players[check.Actor]:GetDiplomacy():GetAllianceTurnsUntilExpiration(check.Target); end);
			local turnsText = (okTurns and turns ~= nil and turns > 0) and (" - it expires in " .. turns .. " turns") or "";
			CM_Status(pairText .. "the game doesn't let mods end alliances" .. turnsText .. ". Apply another type to switch it instead.");
		else
			CM_Status(pairText .. "alliance removed");
		end
	elseif check.Wanted == "PERMANENT_ON" or check.Wanted == "PERMANENT_OFF" then
		CM_Status(pairText .. "permanence " .. (check.Wanted == "PERMANENT_ON" and "enabled" or "disabled") .. (check.Ok and "" or " - call failed (see Lua.log)"));
	elseif state.Allied and nowType == check.Wanted then
		CM_Status(pairText .. AllianceTypeLabel(check.Wanted) .. " formed");
	elseif state.Allied then
		CM_Status(pairText .. "allied, but as " .. AllianceTypeLabel(nowType) .. " instead of " .. AllianceTypeLabel(check.Wanted) .. " (see Lua.log)");
	else
		CM_Status(pairText .. "the alliance deal did not go through (see Lua.log)");
	end
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
local function ScheduleAllianceCheck(check)
	CM_Defer(0.5, function() FinishAllianceCheck(check); end);
end
function LogAllianceActionTests(actorID, targetID)
	if DiplomacyManager == nil or DiplomacyManager.TestAction == nil or DiplomacyActionTypes == nil then
		return;
	end
	local localID, otherID = playerID, nil;
	if actorID == playerID then
		otherID = targetID;
	elseif targetID == playerID then
		otherID = actorID;
	end
	if otherID == nil then
		return;
	end
	for _, name in ipairs({ "ALLY", "SET_WAR_STATE", "DENOUNCE" }) do
		local ok, value = pcall(function() return DiplomacyManager.TestAction(localID, otherID, DiplomacyActionTypes[name]); end);
		print("[CheatMenu] TestAction " .. name .. " " .. localID .. "->" .. otherID .. ": " .. tostring(ok and value or ("error: " .. tostring(value))));
	end
end
local m_UIApiDumped = false;
function DumpUIDiplomacyApi(actorID, targetID)
	if m_UIApiDumped then
		return;
	end
	m_UIApiDumped = true;
	pcall(function()
		local function ListMethods(obj)
			local names, seen = {}, {};
			local function Collect(t)
				if type(t) ~= "table" then
					return;
				end
				for k, _ in pairs(t) do
					if type(k) == "string" and not seen[k] then
						seen[k] = true;
						table.insert(names, k);
					end
				end
			end
			pcall(Collect, obj);
			local ok, mt = pcall(getmetatable, obj);
			local depth = 0;
			while ok and type(mt) == "table" and depth < 6 do
				Collect(mt.__index);
				if type(mt.__index) ~= "table" then
					break;
				end
				ok, mt = pcall(getmetatable, mt.__index);
				depth = depth + 1;
			end
			table.sort(names);
			return names;
		end
		local function LogMethods(label, obj)
			if obj == nil then
				print("[CheatMenu] API " .. label .. ": nil");
				return;
			end
			local names = ListMethods(obj);
			for i = 1, #names, 15 do
				print("[CheatMenu] API " .. label .. ": " .. table.concat(names, ", ", i, math.min(i + 14, #names)));
			end
		end
		LogMethods("UI PlayerDiplomacy", Players[actorID]:GetDiplomacy());
		LogMethods("UI DiplomaticAI", Players[actorID]:GetDiplomaticAI());
		LogMethods("UI DiplomacyManager", DiplomacyManager);
		LogMethods("UI DealManager", DealManager);
		LogMethods("UI DiplomacyActionTypes", DiplomacyActionTypes);
		LogMethods("UI DealAgreementTypes", DealAgreementTypes);
	end);
end
function DiploAlly()
	if not CM_CanCheat() then
		return;
	end
	local actorID, targetID = CM.DiploActor, CM.DiploTarget;
	if actorID == nil or targetID == nil or actorID == targetID then
		CM_Status("Pick two different civilizations first");
		return;
	end
	local pairText = CM_GetPlayerName(actorID) .. " / " .. CM_GetPlayerName(targetID) .. ": ";
	local wanted = CM.AllianceType;
	if wanted == nil then
		CM_Status("Pick an alliance type first");
		return;
	end
	local check = { Actor = actorID, Target = targetID, Wanted = wanted };
	print("[CheatMenu] UI alliance before " .. wanted .. ": " .. GetUIAllianceDetails(actorID, targetID));
	if wanted == "REMOVE" then
		if not IsAllied(actorID, targetID) then
			CM_Status(pairText .. "not allied");
			return;
		end
		CM_Call("RemoveAlliance", actorID, targetID, GetDealEnums(), GetUIAllianceValue(actorID, targetID) or GetUIAllianceValue(targetID, actorID));
		CM_Status(pairText .. "removing alliance...");
	elseif wanted == "PERMANENT_ON" or wanted == "PERMANENT_OFF" then
		if wanted == "PERMANENT_ON" and not IsAllied(actorID, targetID) then
			CM_Status(pairText .. "form an alliance first, then make it permanent");
			return;
		end
		check.Ok = CM_Call("SetAlliancePermanent", actorID, targetID, wanted == "PERMANENT_ON") == true;
		CM_Status(pairText .. "updating permanence...");
	else
		local current = CM_GetAllianceTypeName(actorID, targetID);
		if current == wanted then
			CM_Status(pairText .. "already in a " .. AllianceTypeLabel(wanted));
			return;
		end
		CM_Call("MakeAlliance", actorID, targetID, wanted, GetDealEnums());
		CM_Status(pairText .. "forming " .. AllianceTypeLabel(wanted) .. "...");
	end
	ScheduleAllianceCheck(check);
end
local RELATION_LABELS = { FRIENDLY = "Friendly", NEUTRAL = "Neutral", UNFRIENDLY = "Unfriendly" };
CM.RelationHolds = {};
local function StateLabel(stateType)
	local kState = (stateType ~= nil) and GameInfo.DiplomaticStates[stateType] or nil;
	return (kState ~= nil) and Locale.Lookup(kState.Name) or tostring(stateType);
end
local function Signed(v)
	return ((v or 0) > 0 and "+" or "") .. tostring(v);
end
local NO_CAPITAL_TEXT = ": has no capital to hold the cheat opinion";
local function DescribeSide(side, target)
	local name = CM_GetPlayerName(side.AI);
	if side.NoCapital then
		return name .. NO_CAPITAL_TEXT;
	elseif side.NotHuman then
		return name .. ": only an AI's opinion of you can be changed";
	end
	local text = name .. ": " .. StateLabel(side.State);
	local added = (side.Result ~= nil) and side.Result.Added or 0;
	if side.Result ~= nil and side.Result.NoCapital then
		return name .. NO_CAPITAL_TEXT;
	end
	if added ~= 0 then
		text = text .. ", added " .. Signed(added) .. " (score " .. tostring(side.Before) .. " -> about " .. tostring(side.Before + added) .. ", aiming for " .. tostring(side.Goal) .. ")";
	else
		text = text .. ", score already near " .. tostring(side.Goal) .. ", nothing added";
	end
	if side.Result ~= nil and side.Result.Short then
		text = text .. ", cheat opinion pool used up (" .. side.Result.Short .. " short)";
	end
	if side.Reached then
		text = text .. "; already " .. RELATION_LABELS[target];
	elseif side.Locked then
		text = text .. "; " .. StateLabel(side.State) .. " ends on the game's timer, then it moves toward " .. RELATION_LABELS[target];
	else
		text = text .. "; moves toward " .. RELATION_LABELS[target] .. " on the AI's turn";
	end
	return text;
end
local function ApplyRelationship(target)
	if not CM_CanCheat() then
		return;
	end
	local actorID, targetID = CM.DiploActor, CM.DiploTarget;
	if actorID == nil or targetID == nil or actorID == targetID then
		CM_Status("Pick two different civilizations first");
		return;
	end
	local pairText = CM_GetPlayerName(actorID) .. " / " .. CM_GetPlayerName(targetID) .. ": ";
	if Players[actorID]:IsHuman() and Players[targetID]:IsHuman() then
		CM_Status(pairText .. "pick at least one AI civ");
		return;
	end
	local result = CM_Call("ReachRelationship", actorID, targetID, target);
	if result == nil then
		CM_Status(pairText .. "failed (see Lua.log)");
		return;
	end
	local parts = {};
	for _, side in ipairs(result.Sides) do
		table.insert(parts, DescribeSide(side, target));
	end
	if result.Allied then
		table.insert(parts, "still allied, so the mood stays Allied until the alliance ends");
	elseif result.EndedFriendship then
		table.insert(parts, "declared friendship ended");
	end
	CM_Status(table.concat(parts, "; "));
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
function DiploFriendly()		ApplyRelationship("FRIENDLY"); end
function DiploNeutral()			ApplyRelationship("NEUTRAL"); end
function DiploUnfriendly()		ApplyRelationship("UNFRIENDLY"); end
function DiploStopHolding()
	local actorID, targetID = CM.DiploActor, CM.DiploTarget;
	if actorID == nil or targetID == nil then
		return;
	end
	for key, hold in pairs(CM.RelationHolds) do
		if (hold.AI == actorID and hold.Other == targetID) or (hold.AI == targetID and hold.Other == actorID) then
			CM.RelationHolds[key] = nil;
		end
	end
	for _, pair in ipairs({ { actorID, targetID }, { targetID, actorID } }) do
		if Players[pair[1]] ~= nil and not Players[pair[1]]:IsHuman() then
			CM_Call("ClearRelationship", pair[1], pair[2]);
		end
	end
	CM_Status(CM_GetPlayerName(actorID) .. " / " .. CM_GetPlayerName(targetID) .. ": cheat reason removed, relationship released");
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
local function ChangeOpinion(direction)
	if not CM_CanCheat() then
		return;
	end
	local actorID, targetID = CM.DiploActor, CM.DiploTarget;
	if actorID == nil or targetID == nil or actorID == targetID then
		CM_Status("Pick two different civilizations first");
		return;
	end
	local amount = direction * CM.OpinionAmount;
	local parts = {};
	for _, pair in ipairs({ { actorID, targetID }, { targetID, actorID } }) do
		local aiID, otherID = pair[1], pair[2];
		if not Players[aiID]:IsHuman() and Players[otherID]:IsHuman() then
			local result = CM_Call("AddOpinion", aiID, otherID, amount);
			local name = CM_GetPlayerName(aiID);
			if result == nil then
				table.insert(parts, name .. ": failed (see Lua.log)");
			elseif result.NoCapital then
				table.insert(parts, name .. NO_CAPITAL_TEXT);
			else
				local text = name .. ": " .. Signed(result.Added) .. " opinion (score about " .. tostring(result.Score) .. ")";
				if result.Short then
					text = text .. ", cheat opinion pool used up (" .. result.Short .. " short)";
				end
				table.insert(parts, text);
			end
		end
	end
	if #parts == 0 then
		CM_Status("Opinion only works for an AI civ's view of you - pick an AI and your civ");
		return;
	end
	CM_Status(table.concat(parts, "; ") .. ". It shows in the reasons list and moves the mood on the AI's turn.");
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
function DiploOpinionAdd()		ChangeOpinion(1); end
function DiploOpinionRemove()	ChangeOpinion(-1); end
function DiploDumpData()
	local aiID, otherID = CM.DiploActor, CM.DiploTarget;
	if aiID ~= nil and Players[aiID] ~= nil and Players[aiID]:IsHuman() then
		aiID, otherID = otherID, aiID;
	end
	CM_Call("DumpDiplomacyData", aiID, otherID);
	CM_Status("Diplomacy data written to Lua.log (lines starting with [CheatMenu] DB / Live)");
end
function CM_RunRelationHolds()
	local parts = {};
	for key, hold in pairs(CM.RelationHolds) do
		local pAI, pOther = Players[hold.AI], Players[hold.Other];
		if pAI == nil or pOther == nil or not pAI:IsAlive() or not pOther:IsAlive() then
			CM.RelationHolds[key] = nil;
		else
			local side = CM_Call("HoldRelationship", hold.AI, hold.Other, hold.Target);
			if side ~= nil then
				side.AI = hold.AI;
				table.insert(parts, DescribeSide(side, hold.Target));
			end
		end
	end
	if #parts > 0 then
		CM_Status(table.concat(parts, "; "));
	end
end
function UniteFriendsNow()
	if not CM_CanCheat() then
		return;
	end
	local result = CM_Call("UniteFriends", playerID);
	if result == nil then
		return;
	end
	if result.Friends < 2 then
		CM_Status("You need at least two friends or allies to unite");
	else
		CM_Status("United " .. result.Friends .. " friends/allies: " .. result.Pairs .. " friendships declared between them");
	end
	if CM_OnDiploChanged ~= nil then
		CM_OnDiploChanged();
	end
end
function DiploEmbassy()			CM_DiploAction("EMBASSY"); end
function DiploDelegation()		CM_DiploAction("DELEGATION"); end

-- // ----------------------------------------------------------------------------------------------
-- // MENU BUTTON FUNCTIONS - RESOURCES (your stockpile)
-- // ----------------------------------------------------------------------------------------------
local RESOURCE_CLASSES = {
	RESOURCECLASS_BONUS		= "Bonus",
	RESOURCECLASS_STRATEGIC	= "Strategic",
	RESOURCECLASS_LUXURY	= "Luxury",
};
function CM_GetResourceAmount(resourceType)
	local kResource = (resourceType ~= nil) and GameInfo.Resources[resourceType] or nil;
	if kResource == nil then
		return nil;
	end
	local ok, value = pcall(function() return pPlayer:GetResources():GetResourceAmount(kResource.Index); end);
	return ok and value or nil;
end
function CM_BuildResourceList()
	local list = {};
	for kResource in GameInfo.Resources() do
		local class = RESOURCE_CLASSES[kResource.ResourceClassType];
		if class ~= nil then
			local name = Locale.Lookup(kResource.Name);
			table.insert(list, { Type = kResource.ResourceType, Class = class, Name = name, Text = "[ICON_" .. kResource.ResourceType .. "] " .. name .. "  (" .. class .. ")" });
		end
	end
	table.sort(list, function(a, b)
		if a.Class ~= b.Class then
			return a.Class > b.Class;
		end
		return a.Name < b.Name;
	end);
	return list;
end
local function RefreshResources()
	if CM_OnResourcesChanged ~= nil then
		CM_OnResourcesChanged();
	end
end
local function AddResourceClass(classType)
	if not CM_CanCheat() then
		return;
	end
	local amount = CM.ResourceAmount;
	local result = CM_Call("AddResourceClass", playerID, classType, amount);
	if result == nil then
		return;
	end
	local label = RESOURCE_CLASSES[classType];
	if result.Changed == 0 then
		CM_Status("+" .. amount .. " each " .. label .. ": the game didn't add any (" .. label .. " resources may not be stockpiled - see Lua.log)");
	else
		CM_Status("+" .. amount .. " each " .. label .. ": " .. result.Changed .. " of " .. result.Total .. " resources increased");
	end
	RefreshResources();
end
function AddBonusResources()		AddResourceClass("RESOURCECLASS_BONUS"); end
function AddStrategicResources()	AddResourceClass("RESOURCECLASS_STRATEGIC"); end
function AddLuxuryResources()		AddResourceClass("RESOURCECLASS_LUXURY"); end
function AddSelectedResource()
	if not CM_CanCheat() then
		return;
	end
	if CM.ResourceType == nil then
		CM_Status("Pick a resource first");
		return;
	end
	local amount = CM.ResourceAmount;
	local result = CM_Call("AddResource", playerID, CM.ResourceType, amount);
	local name = Locale.Lookup(GameInfo.Resources[CM.ResourceType].Name);
	if result == nil then
		CM_Status(name .. ": failed (see Lua.log)");
	elseif result.Before ~= nil and result.After ~= nil and result.After == result.Before then
		CM_Status(name .. ": the game didn't add any (it may not be stockpiled, or you're at the cap)");
	else
		CM_Status(name .. ": +" .. amount .. (result.After ~= nil and (" (now " .. result.After .. ")") or ""));
	end
	RefreshResources();
end

-- // ----------------------------------------------------------------------------------------------
-- // AUTOMATION (runs at the start of each local turn)
-- // ----------------------------------------------------------------------------------------------
function CM_LoadSettings()
	if pPlayer == nil then
		return;
	end
	local function Get(key, default)
		local value = pPlayer:GetProperty(key);
		if value == nil then
			return default;
		end
		return value;
	end
	CM.AmountIndex = Get(CM_PROP.AMOUNT, CM.AmountIndex);
	if CM.Amounts[CM.AmountIndex] == nil and not CM_IsCustomAmount() then
		CM.AmountIndex = 9;
	end
	CM.CustomAmount = Get(CM_PROP.CUSTOM_AMOUNT, CM.CustomAmount);
	CM.AutoNuke = (Get(CM_PROP.AUTO_NUKE, 0) == 1);
	CM.NukeThreshold = Get(CM_PROP.NUKE_THRESHOLD, 5);
	CM.AutoRepair = (Get(CM_PROP.AUTO_REPAIR, 0) == 1);
	CM.AutoHeal = (Get(CM_PROP.AUTO_HEAL, 0) == 1);
	CM.Collapsed = (Get(CM_PROP.COLLAPSED, 0) == 1);
	CM.AutoPromote = (Get(CM_PROP.AUTO_PROMOTE, 0) == 1);
end
function CM_SaveSetting(key, value)
	CM_Call("SetSetting", playerID, key, value);
end
local function RefreshAuto()
	if CM_RefreshAuto ~= nil then
		CM_RefreshAuto();
	end
end
function ToggleAutoNuke()
	CM.AutoNuke = not CM.AutoNuke;
	CM_SaveSetting(CM_PROP.AUTO_NUKE, CM.AutoNuke and 1 or 0);
	CM_Status("Auto-recommission reactors " .. (CM.AutoNuke and "enabled" or "disabled"));
	RefreshAuto();
end
function CycleNukeThreshold()
	local nextIndex = 1;
	for i, value in ipairs(CM.NukeThresholds) do
		if value == CM.NukeThreshold then
			nextIndex = (i % #CM.NukeThresholds) + 1;
			break;
		end
	end
	CM.NukeThreshold = CM.NukeThresholds[nextIndex];
	CM_SaveSetting(CM_PROP.NUKE_THRESHOLD, CM.NukeThreshold);
	RefreshAuto();
end
function ToggleAutoRepair()
	CM.AutoRepair = not CM.AutoRepair;
	CM_SaveSetting(CM_PROP.AUTO_REPAIR, CM.AutoRepair and 1 or 0);
	CM_Status("Auto-repair " .. (CM.AutoRepair and "enabled" or "disabled"));
	RefreshAuto();
end
function CM_RunReactorCheck(minAge, bManual)
	if not CM_CanCheat() then
		return;
	end
	local result = CM_Call("RecommissionReactors", playerID, minAge);
	if result == nil then
		return;
	end
	if not result.Supported then
		if bManual then
			CM_Status("Reactor data unavailable (requires Gathering Storm)");
		end
	elseif result.Checked == 0 then
		if bManual then
			CM_Status("You have no nuclear reactors");
		end
	elseif bManual or result.Reset > 0 or result.Failed > 0 then
		local text = "Reactors recommissioned: " .. result.Reset;
		if result.Failed > 0 then
			text = text .. ", failed: " .. result.Failed .. " (see Lua.log)";
		end
		CM_Status(text);
	end
	RefreshAuto();
end
function RecommissionReactorsNow()
	CM_RunReactorCheck(1, true);
end
function RepairAllMyCities(bQuiet)
	if not CM_CanCheat() then
		return;
	end
	local total = 0;
	for _, pCity in pPlayer:GetCities():Members() do
		total = total + (CM_Call("RepairCity", playerID, pCity:GetID()) or 0);
	end
	if total > 0 or not bQuiet then
		CM_Status("Repaired " .. total .. " pillaged item(s) across your cities");
	end
end
function RepairAllMyCitiesNow()
	RepairAllMyCities(false);
end
function HealAllMyUnits(bQuiet)
	if not CM_CanCheat() then
		return;
	end
	local count = CM_Call("HealAllUnits", playerID) or 0;
	if count > 0 or not bQuiet then
		CM_Status("Healed " .. count .. " damaged unit(s)");
	end
	if count > 0 and CM_OnTargetUnitChanged ~= nil then
		CM_OnTargetUnitChanged();
	end
end
function HealAllMyUnitsNow()
	HealAllMyUnits(false);
end
function ToggleAutoHeal()
	CM.AutoHeal = not CM.AutoHeal;
	CM_SaveSetting(CM_PROP.AUTO_HEAL, CM.AutoHeal and 1 or 0);
	CM_Status("Auto-heal units " .. (CM.AutoHeal and "enabled" or "disabled"));
	if CM.AutoHeal then
		HealAllMyUnits(true);
	end
	RefreshAuto();
end
local m_PendingHeal = {};
local m_HealScheduled = false;
local function FlushPendingHeals()
	m_HealScheduled = false;
	local pending = m_PendingHeal;
	m_PendingHeal = {};
	if not CM.AutoHeal or not CM_CanCheat() then
		return;
	end
	local healed, lastLabel = 0, nil;
	for unitID, _ in pairs(pending) do
		local pUnit = UnitManager.GetUnit(playerID, unitID);
		if pUnit ~= nil and (pUnit:GetDamage() or 0) > 0 then
			lastLabel = CM_GetUnitLabel(pUnit);
			CM_Call("UnitHealChange", playerID, unitID);
			healed = healed + 1;
		end
	end
	if healed == 1 then
		CM_Status("Auto-healed " .. lastLabel);
	elseif healed > 1 then
		CM_Status("Auto-healed " .. healed .. " units");
	end
end
function OnUnitDamageChanged(ownerID, unitID, newDamage, oldDamage)
	if not CM.GameReady or not CM.AutoHeal or ownerID ~= playerID or newDamage == nil or newDamage <= 0 then
		return;
	end
	if oldDamage ~= nil and newDamage <= oldDamage then
		return;
	end
	m_PendingHeal[unitID] = true;
	if not m_HealScheduled then
		m_HealScheduled = true;
		CM_Defer(0.25, FlushPendingHeals);
	end
end
function PromoteAllMaxNow()
	if not CM_CanCheat() then
		return;
	end
	local result = CM_Call("PromoteAllMax", playerID);
	if result ~= nil then
		CM_Status("Max-promoted " .. result.Units .. " unit(s): +" .. result.Promotions .. " promotions");
	end
end
function ToggleAutoPromote()
	CM.AutoPromote = not CM.AutoPromote;
	CM_SaveSetting(CM_PROP.AUTO_PROMOTE, CM.AutoPromote and 1 or 0);
	CM_Status("Auto max-promote new combat units & spies " .. (CM.AutoPromote and "enabled" or "disabled"));
	RefreshAuto();
end
function OnUnitAddedToMap(ownerID, unitID)
	if not CM.GameReady or not CM.AutoPromote or ownerID ~= playerID or not CM_CanCheat() then
		return;
	end
	local count = CM_Call("PromoteUnitMax", ownerID, unitID, false) or 0;
	if count > 0 then
		local pUnit = UnitManager.GetUnit(ownerID, unitID);
		CM_Status("Auto max-promoted " .. CM_GetUnitLabel(pUnit) .. " (+" .. count .. ")");
	end
end
function CM_GetReactorSummary()
	local api = ExposedMembers.MOD_CheatMenu;
	if api == nil or api.GetReactors == nil then
		return "";
	end
	local list = api.GetReactors(playerID);
	if list == nil then
		return "Reactor data unavailable (requires Gathering Storm)";
	end
	if #list == 0 then
		return "Your nuclear reactors: none";
	end
	local oldest = 0;
	for _, reactor in ipairs(list) do
		oldest = math.max(oldest, reactor.Age or 0);
	end
	return "Your nuclear reactors: " .. #list .. "   (oldest: " .. oldest .. " turns)";
end
function OnLocalPlayerTurnBegin()
	if not CM_CanCheat() then
		return;
	end
	if CM.AutoNuke then
		CM_RunReactorCheck(CM.NukeThreshold, false);
	end
	if CM.AutoRepair then
		RepairAllMyCities(true);
	end
	if CM.AutoHeal then
		HealAllMyUnits(true);
	end
	CM_RunRelationHolds();
end

function RefreshActionPanel()
	if pPlayer ~= nil and pPlayer:IsHuman() then
		local UPContextPtr :table = ContextPtr:LookUpControl("/InGame/ActionPanel");
		if UPContextPtr ~= nil then
			UPContextPtr:RequestRefresh();
		end
	end
	ContextPtr:RequestRefresh();
end

-- // ----------------------------------------------------------------------------------------------
-- // HOTKEYS (bind them in Options > Key Bindings > Cheat Menu)
-- // ----------------------------------------------------------------------------------------------
local m_HotkeyMap = nil;
local function BuildHotkeyMap()
	m_HotkeyMap = {};
	local bindings = {
		ToggleMenu					= function() if CM_TogglePanel ~= nil then CM_TogglePanel(); end end,
		ToggleGold					= ChangeGold,
		ToggleGoldMore				= ChangeGoldMore,
		ToggleFaith					= ChangeFaith,
		ToggleCProduction			= CompleteProduction,
		ToggleCCivic				= CompleteCivic,
		ToggleCResearch				= CompleteResearch,
		ToggleEnvoy					= ChangeEnvoy,
		ToggleEra					= ChangeEraScore,
		ToggleObs					= RevealAll,
		ToggleUnitMovementChange	= UnitMovementChange,
		ToggleUnitHealChange		= UnitHealChange,
		ToggleUnitPromote			= UnitPromote,
		ToggleDuplicate				= OnDuplicate,
		ToggleChangePopulation		= ChangePopulation,
		ToggleChangeCityLoyalty		= ChangeCityLoyalty,
		ToggleCompleteAllResearch	= CompleteAllResearch,
		ToggleCompleteAllCivic		= CompleteAllCivic,
		ToggleGovernorpoints		= ChangeGovPoints,
		ToggleDiplomaticFavor		= ChangeDiplomaticFavor,
		Toggle5Movement				= UnitAddMovement,
		ToggleRepairCity			= RepairCity,
	};
	for actionName, fn in pairs(bindings) do
		local actionId = Input.GetActionId(actionName);
		if actionId ~= nil and actionId ~= -1 then
			m_HotkeyMap[actionId] = fn;
		else
			print("[CheatMenu] Hotkey action not registered: " .. actionName);
		end
	end
end
function OnInputActionTriggered( actionId )
	if m_HotkeyMap == nil then
		BuildHotkeyMap();
	end
	local fn = m_HotkeyMap[actionId];
	if fn ~= nil then
		fn();
	end
end
