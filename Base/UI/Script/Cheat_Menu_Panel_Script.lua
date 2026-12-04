-- // ----------------------------------------------------------------------------------------------
-- // Author: Sparrow
-- // DateCreated: 01/24/2019 2:27:04 PM
-- // Gameplay context: every function that changes game state lives here and is exposed to the
-- // UI through ExposedMembers.MOD_CheatMenu. City functions take (ownerID, cityID) so they work
-- // on any city, including AI-owned ones.
-- // ----------------------------------------------------------------------------------------------

local iPlayer;
local iCity;
local m_ReactorBuildingIndex = nil;

-- // ----------------------------------------------------------------------------------------------
-- // Helpers
-- // ----------------------------------------------------------------------------------------------
local function Log(message)
	print("[CheatMenu] " .. tostring(message));
end
local function GetCity(ownerID, cityID)
	if ownerID == nil or cityID == nil then
		ownerID, cityID = iPlayer, iCity;
	end
	if ownerID == nil or cityID == nil or Players[ownerID] == nil then
		return nil;
	end
	return Players[ownerID]:GetCities():FindID(cityID);
end
local function TryCall(obj, method, args)
	if obj == nil or obj[method] == nil then
		Log("API not available: " .. tostring(method));
		return false;
	end
	local unpackArgs = table.unpack or unpack;
	local ok, err = pcall(obj[method], obj, unpackArgs(args));
	if not ok then
		Log(tostring(method) .. " failed: " .. tostring(err));
	end
	return ok;
end
local function Check(obj, method, arg)
	if obj == nil or obj[method] == nil then
		return false;
	end
	local ok, value = pcall(obj[method], obj, arg);
	return ok and value == true;
end
local function CallFirstThatChanges(candidates, args, readFn)
	local unpackArgs = table.unpack or unpack;
	local before = readFn();
	for _, c in ipairs(candidates) do
		local obj, method, label = c[1], c[2], c[3];
		local fn = nil;
		if obj ~= nil then
			pcall(function() fn = obj[method]; end);
		end
		if fn ~= nil then
			local ok, err = pcall(fn, obj, unpackArgs(args));
			if not ok then
				Log(label .. " failed: " .. tostring(err));
			else
				local after = readFn();
				if before == nil or after == nil or after ~= before then
					return label, after;
				end
				Log(label .. " ran, but the value stayed at " .. tostring(before));
			end
		end
	end
	return nil, readFn();
end
local function GetUnitInfo(pUnit)
	local unitType = (pUnit.GetType ~= nil) and pUnit:GetType() or pUnit:GetUnitType();
	return GameInfo.Units[unitType];
end
local function IsMajorPlayer(pPlayer)
	local ok, isMajor = pcall(function() return pPlayer:IsMajor(); end);
	return ok and isMajor == true;
end

-- // ----------------------------------------------------------------------------------------------
-- // Empire
-- // ----------------------------------------------------------------------------------------------
local function GetEraScore(playerID)
	local ok, value = pcall(function() return Game.GetEras():GetPlayerCurrentScore(playerID); end);
	return ok and value or nil;
end
function ChangeEraScore(playerID, amount)
	playerID = playerID or Game.GetLocalPlayer();
	amount = amount or 10;
	local result = { Before = GetEraScore(playerID) };
	local pEras = (Game.GetEras ~= nil) and Game.GetEras() or nil;
	if pEras ~= nil and pEras.ChangePlayerEraScore ~= nil then
		result.Called = TryCall(pEras, "ChangePlayerEraScore", { playerID, amount });
	elseif Game.ChangePlayerEraScore ~= nil then
		result.Called = pcall(Game.ChangePlayerEraScore, playerID, amount);
	else
		Log("ChangeEraScore: no era score API available");
	end
	result.After = GetEraScore(playerID);
	Log("ChangeEraScore " .. playerID .. " by " .. amount .. ": " .. tostring(result.Before) .. " -> " .. tostring(result.After));
	return result;
end
function ChangeEraScoreBack(playerID, amount)
	return ChangeEraScore(playerID, -(amount or 10));
end
function ChangeGold(playerID, pNewGold)
	local pPlayer = Players[playerID]
	local pTreasury = pPlayer:GetTreasury()
	pTreasury:ChangeGoldBalance(pNewGold)
end
function CompleteAllResearch(playerID)
	playerID = playerID or Game.GetLocalPlayer();
	local pTechs = Players[playerID]:GetTechs()
	for kTech in GameInfo.Technologies() do
		pTechs:SetResearchProgress(kTech.Index, pTechs:GetResearchCost(kTech.Index))
	end
end
function CompleteAllCivic(playerID)
	playerID = playerID or Game.GetLocalPlayer();
	local pCulture = Players[playerID]:GetCulture()
	for kCivic in GameInfo.Civics() do
		pCulture:SetCulturalProgress(kCivic.Index, pCulture:GetCultureCost(kCivic.Index))
	end
end
function CompleteResearch(playerID, pResearchComplete)
	local pPlayer = Players[playerID]
	local pResearch = pPlayer:GetTechs()
	pResearch:ChangeCurrentResearchProgress(pResearchComplete)
end
function CompleteCivic(playerID, pCivicComplete)
	local pPlayer = Players[playerID]
	local pCivics = pPlayer:GetCulture()
	pCivics:ChangeCurrentCulturalProgress(pCivicComplete)
end
function ChangeFaith(playerID, pNewReligion)
	local pPlayer = Players[playerID]
	local pReligion = pPlayer:GetReligion()
	pReligion:ChangeFaithBalance(pNewReligion)
end
function ChangeEnvoy(playerID, pNewEnvoy)
	local pPlayer = Players[playerID]
	local pEnvoy = pPlayer:GetInfluence()
	pEnvoy:ChangeTokensToGive(pNewEnvoy)
end
local function GetFavor(pPlayer)
	local getters = {
		function() return pPlayer:GetFavor(); end,
		function() return pPlayer:GetDiplomacy():GetFavor(); end,
		function() return pPlayer:GetDiplomaticFavor(); end,
	};
	for _, getter in ipairs(getters) do
		local ok, value = pcall(getter);
		if ok and type(value) == "number" then
			return value;
		end
	end
	return nil;
end
local m_FavorApiDumped = false;
function ChangeDiplomaticFavor(playerID, pNewFavor)
	local pPlayer = Players[playerID];
	local result = { Method = nil };
	if pPlayer == nil then
		return result;
	end
	local pDiplo = nil;
	pcall(function() pDiplo = pPlayer:GetDiplomacy(); end);
	result.Before = GetFavor(pPlayer);
	local candidates = {
		{ pPlayer,	"ChangeDiplomaticFavor",	"Player:ChangeDiplomaticFavor" },
		{ pPlayer,	"ChangeFavor",				"Player:ChangeFavor" },
		{ pDiplo,	"ChangeFavor",				"PlayerDiplomacy:ChangeFavor" },
		{ pDiplo,	"ChangeDiplomaticFavor",	"PlayerDiplomacy:ChangeDiplomaticFavor" },
		{ pPlayer,	"AddFavor",					"Player:AddFavor" },
		{ pDiplo,	"AddFavor",					"PlayerDiplomacy:AddFavor" },
	};
	result.Method, result.After = CallFirstThatChanges(candidates, { pNewFavor }, function() return GetFavor(pPlayer); end);
	if result.Method == nil and not m_FavorApiDumped then
		m_FavorApiDumped = true;
		CM_LogMethods("script Player (favor)", pPlayer, "favor");
		CM_LogMethods("script PlayerDiplomacy (favor)", pDiplo, "favor");
		CM_LogMethods("script Game (favor)", Game, "favor");
	end
	Log("ChangeDiplomaticFavor " .. playerID .. " by " .. tostring(pNewFavor) .. " via " .. tostring(result.Method) .. ": " .. tostring(result.Before) .. " -> " .. tostring(result.After));
	return result;
end
function ChangeGovPoints(playerID, pNewGP)
	local pPlayer = Players[playerID];
	pPlayer:GetGovernors():ChangeGovernorPoints(pNewGP);
end
function RevealAll(playerID)
	local eObserverID = Game.GetLocalObserver();
	if (eObserverID == PlayerTypes.OBSERVER) then
		PlayerManager.SetLocalObserverTo(playerID);
	else
		PlayerManager.SetLocalObserverTo(PlayerTypes.OBSERVER);
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // Cities (any owner)
-- // ----------------------------------------------------------------------------------------------
function CompleteProduction(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return false;
	end
	pCity:GetBuildQueue():FinishProgress();
	return true;
end
function ChangePopulation(ownerID, cityID, amount)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return false;
	end
	pCity:ChangePopulation(amount or 1);
	return true;
end
function RestoreCityHealth(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return false;
	end
	local pCityDistricts = pCity:GetDistricts();
	if (pCityDistricts ~= nil) then
		local pCityCenter = pCityDistricts:GetDistrictAtLocation(pCity:GetX(), pCity:GetY());
		if (pCityCenter ~= nil) then
			pCityCenter:SetDamage(DefenseTypes.DISTRICT_GARRISON, 0);
			pCityCenter:SetDamage(DefenseTypes.DISTRICT_OUTER, 0);
		end
	end
	return true;
end
function ChangeCityLoyalty(ownerID, cityID, amount)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return false;
	end
	pCity:ChangeLoyalty(amount or 100);
	return true;
end
local function GetCityDistrictList(pCity)
	local list, seen = {}, {};
	local pCityDistricts = pCity:GetDistricts();
	local function Add(pDistrict)
		if pDistrict ~= nil then
			local ok, id = pcall(function() return pDistrict:GetID(); end);
			local key = ok and id or pDistrict;
			if not seen[key] then
				seen[key] = true;
				table.insert(list, pDistrict);
			end
		end
	end
	if pCityDistricts.Members ~= nil then
		pcall(function()
			for _, pDistrict in pCityDistricts:Members() do
				Add(pDistrict);
			end
		end);
	end
	if #list == 0 then
		for row in GameInfo.Districts() do
			local ok, pDistrict = pcall(function() return pCityDistricts:GetDistrict(row.Index); end);
			if ok then
				Add(pDistrict);
			end
		end
	end
	return list;
end
function RepairCity(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return 0;
	end
	local repaired = 0;
	local pBuildings = pCity:GetBuildings();
	for row in GameInfo.Buildings() do
		if pBuildings:HasBuilding(row.Index) and pBuildings:IsPillaged(row.Index) then
			pBuildings:SetPillaged(row.Index, false);
			repaired = repaired + 1;
		end
	end
	local okDistricts, errDistricts = pcall(function()
		for _, pDistrict in ipairs(GetCityDistrictList(pCity)) do
			if pDistrict:IsPillaged() then
				pDistrict:SetPillaged(false);
				repaired = repaired + 1;
			end
		end
	end);
	if not okDistricts then
		Log("RepairCity districts: " .. tostring(errDistricts));
	end
	local okPlots, errPlots = pcall(function()
		for _, plot in pairs(pCity:GetOwnedPlots()) do
			local pPlot = (type(plot) == "number") and Map.GetPlotByIndex(plot) or plot;
			if pPlot ~= nil and pPlot:GetImprovementType() ~= -1 and pPlot:IsImprovementPillaged() then
				ImprovementBuilder.SetImprovementPillaged(pPlot, false);
				repaired = repaired + 1;
			end
		end
	end);
	if not okPlots then
		Log("RepairCity improvements: " .. tostring(errPlots));
	end
	return repaired;
end
function DestroyCityDirect(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return false;
	end
	local ok, err = pcall(CityManager.DestroyCity, pCity);
	if not ok then
		Log("DestroyCity failed: " .. tostring(err));
	end
	return ok;
end
local function FindCityOwnerAt(x, y)
	local ok, pCity = pcall(CityManager.GetCityAt, x, y);
	if ok and pCity ~= nil then
		return pCity:GetOwner();
	end
	return nil;
end
function TransferCityTo(ownerID, cityID, newOwnerID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil or Players[newOwnerID] == nil or ownerID == newOwnerID then
		return false;
	end
	local x, y = pCity:GetX(), pCity:GetY();
	local variants = {};
	if CityTransferTypes ~= nil and CityTransferTypes.BY_GIFT ~= nil then
		table.insert(variants, { newOwnerID, CityTransferTypes.BY_GIFT });
	end
	table.insert(variants, { newOwnerID });
	local unpackArgs = table.unpack or unpack;
	for _, args in ipairs(variants) do
		local ok, err = pcall(CityManager.TransferCity, pCity, unpackArgs(args));
		if not ok then
			Log("TransferCity failed: " .. tostring(err));
		end
		if FindCityOwnerAt(x, y) == newOwnerID then
			return true;
		end
		pCity = GetCity(ownerID, cityID);
		if pCity == nil then
			break;
		end
	end
	return FindCityOwnerAt(x, y) == newOwnerID;
end
function MakeFreeCity(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return false;
	end
	local x, y = pCity:GetX(), pCity:GetY();
	local ok, err = pcall(CityManager.TransferCityToFreeCities, pCity);
	if not ok then
		Log("TransferCityToFreeCities failed: " .. tostring(err));
	end
	local newOwner = FindCityOwnerAt(x, y);
	return newOwner ~= nil and newOwner ~= ownerID;
end
function PillageCity(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil then
		return 0;
	end
	local pillaged = 0;
	local iCityCenter = GameInfo.Districts["DISTRICT_CITY_CENTER"] and GameInfo.Districts["DISTRICT_CITY_CENTER"].Index or -1;
	pcall(function()
		local pCenter = pCity:GetDistricts():GetDistrictAtLocation(pCity:GetX(), pCity:GetY());
		for _, defense in ipairs({ DefenseTypes.DISTRICT_GARRISON, DefenseTypes.DISTRICT_OUTER }) do
			pCenter:SetDamage(defense, pCenter:GetMaxDamage(defense));
		end
	end);
	local pBuildings = pCity:GetBuildings();
	for kBuilding in GameInfo.Buildings() do
		if kBuilding.PrereqDistrict ~= "DISTRICT_CITY_CENTER" and not kBuilding.IsWonder and pBuildings:HasBuilding(kBuilding.Index) and not pBuildings:IsPillaged(kBuilding.Index) then
			if pcall(function() pBuildings:SetPillaged(kBuilding.Index, true); end) then
				pillaged = pillaged + 1;
			end
		end
	end
	pcall(function()
		for _, pDistrict in ipairs(GetCityDistrictList(pCity)) do
			if pDistrict:GetType() ~= iCityCenter and pDistrict:IsComplete() and not pDistrict:IsPillaged() then
				pDistrict:SetPillaged(true);
				pillaged = pillaged + 1;
			end
		end
	end);
	pcall(function()
		for _, plot in pairs(pCity:GetOwnedPlots()) do
			local pPlot = (type(plot) == "number") and Map.GetPlotByIndex(plot) or plot;
			if pPlot ~= nil and pPlot:GetImprovementType() ~= -1 and not pPlot:IsImprovementPillaged() then
				ImprovementBuilder.SetImprovementPillaged(pPlot, true);
				pillaged = pillaged + 1;
			end
		end
	end);
	return pillaged;
end

-- // ----------------------------------------------------------------------------------------------
-- // City food bonus (hidden dummy buildings from Base/Data/CheatMenu_Food.sql, binary-encoded)
-- // ----------------------------------------------------------------------------------------------
local FOOD_BITS = { 1, 2, 4, 8, 16, 32, 64 };
local function HasBit(value, bit)
	return math.floor(value / bit) % 2 == 1;
end
local function SetDummyBuilding(pCity, buildingType, bWanted)
	local kBuilding = GameInfo.Buildings[buildingType];
	if kBuilding == nil then
		return false;
	end
	local pBuildings = pCity:GetBuildings();
	local bHas = pBuildings:HasBuilding(kBuilding.Index);
	if bWanted and not bHas then
		pCity:GetBuildQueue():CreateBuilding(kBuilding.Index);
	elseif not bWanted and bHas then
		pBuildings:RemoveBuilding(kBuilding.Index);
	end
	return true;
end
function GetCityFoodBonus(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil or GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_P1"] == nil then
		return nil;
	end
	local pBuildings = pCity:GetBuildings();
	local total = 0;
	for _, bit in ipairs(FOOD_BITS) do
		if pBuildings:HasBuilding(GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_P" .. bit].Index) then
			total = total + bit;
		end
		if pBuildings:HasBuilding(GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_N" .. bit].Index) then
			total = total - bit;
		end
	end
	return total;
end
function SetCityFoodBonus(ownerID, cityID, value)
	local pCity = GetCity(ownerID, cityID);
	if pCity == nil or GameInfo.Buildings["BUILDING_CHEATMENU_FOOD_P1"] == nil then
		return nil;
	end
	value = math.max(-127, math.min(127, math.floor(value or 0)));
	local positive = (value > 0) and value or 0;
	local negative = (value < 0) and -value or 0;
	for _, bit in ipairs(FOOD_BITS) do
		SetDummyBuilding(pCity, "BUILDING_CHEATMENU_FOOD_P" .. bit, HasBit(positive, bit));
		SetDummyBuilding(pCity, "BUILDING_CHEATMENU_FOOD_N" .. bit, HasBit(negative, bit));
	end
	return GetCityFoodBonus(ownerID, cityID);
end
--function FreeCity(playerID)
--	local pPlayer = Players[playerID]
--	local pCity = pPlayer:GetCities():FindID(iCity)
--	if iPlayer == playerID then
--		if pCity ~= nil then
--			CityManager.TransferCityToFreeCities(pCity);
--		end
--	end
--end

-- // ----------------------------------------------------------------------------------------------
-- // Units
-- // ----------------------------------------------------------------------------------------------
function UnitPromote(playerID, unitID)
	local pUnit = UnitManager.GetUnit(playerID, unitID)
	if pUnit == nil then
		return;
	end
	local pUnitExp = pUnit:GetExperience():GetExperienceForNextLevel();
	if pUnitExp > 0 then
		pUnit:GetExperience():ChangeExperience(pUnitExp);
		UnitManager.ChangeMovesRemaining(pUnit, 1);
	end
end
function UnitMovementChange(playerID, unitID)
	local pUnit = UnitManager.GetUnit(playerID, unitID)
	if (pUnit ~= nil) then
		UnitManager.RestoreMovement(pUnit);
		UnitManager.RestoreUnitAttacks(pUnit);
	end
end
function UnitAddMovement(playerID, unitID)
	local pUnit = UnitManager.GetUnit(playerID, unitID)
	if (pUnit ~= nil) then
		UnitManager.ChangeMovesRemaining(pUnit, 5);
		UnitManager.RestoreUnitAttacks(pUnit);
	end
end
local function GrantPromotion(pExperience, promotionIndex)
	if pExperience:HasPromotion(promotionIndex) then
		return true;
	end
	TryCall(pExperience, "SetPromotion", { promotionIndex });
	if not pExperience:HasPromotion(promotionIndex) then
		TryCall(pExperience, "SetPromotion", { promotionIndex, true });
	end
	return pExperience:HasPromotion(promotionIndex);
end
local function CopyUnitState(pSource, pTarget)
	local pFrom, pTo = pSource:GetExperience(), pTarget:GetExperience();
	local xp = pFrom:GetExperiencePoints() - pTo:GetExperiencePoints();
	if xp > 0 then
		pcall(function() pTo:ChangeExperience(xp); end);
	end
	for kPromotion in GameInfo.UnitPromotions() do
		if pFrom:HasPromotion(kPromotion.Index) then
			GrantPromotion(pTo, kPromotion.Index);
		end
	end
	pcall(function()
		if pSource:GetMilitaryFormation() ~= MilitaryFormationTypes.STANDARD_FORMATION then
			pTarget:SetMilitaryFormation(pSource:GetMilitaryFormation());
		end
	end);
end
function OnDuplicate(playerID, unitId, unitType)
	local pUnit = UnitManager.GetUnit( playerID, unitId );
	if pUnit == nil then
		return false;
	end
	local before = {};
	for _, pExisting in Players[playerID]:GetUnits():Members() do
		before[pExisting:GetID()] = true;
	end
	local pDupe = UnitManager.InitUnitValidAdjacentHex(playerID, unitType, pUnit:GetX(), pUnit:GetY(), 1);
	if pDupe == nil or type(pDupe) ~= "table" then
		pDupe = nil;
		for _, pExisting in Players[playerID]:GetUnits():Members() do
			if not before[pExisting:GetID()] then
				pDupe = pExisting;
			end
		end
	end
	if pDupe ~= nil then
		local ok, err = pcall(CopyUnitState, pUnit, pDupe);
		if not ok then
			Log("Copying promotions to duplicate failed: " .. tostring(err));
		end
	end
	return pDupe ~= nil;
end
local function IsMaxPromotable(kUnit)
	if kUnit == nil or kUnit.PromotionClass == nil then
		return false;
	end
	if string.find(kUnit.PromotionClass, "SPY") ~= nil then
		return true;
	end
	return (kUnit.Combat or 0) > 0 or (kUnit.RangedCombat or 0) > 0 or (kUnit.Bombard or 0) > 0;
end
function PromoteUnitMax(playerID, unitID, bAnyUnit)
	local pUnit = UnitManager.GetUnit(playerID, unitID);
	if pUnit == nil then
		return 0;
	end
	local kUnit = GetUnitInfo(pUnit);
	if kUnit == nil or kUnit.PromotionClass == nil or (not bAnyUnit and not IsMaxPromotable(kUnit)) then
		return 0;
	end
	local pExperience = pUnit:GetExperience();
	local granted = 0;
	for kPromotion in GameInfo.UnitPromotions() do
		if kPromotion.PromotionClass == kUnit.PromotionClass and not pExperience:HasPromotion(kPromotion.Index) then
			if GrantPromotion(pExperience, kPromotion.Index) then
				granted = granted + 1;
			end
		end
	end
	return granted;
end
function PromoteAllMax(playerID)
	local units, granted = 0, 0;
	for _, pUnit in Players[playerID]:GetUnits():Members() do
		local count = PromoteUnitMax(playerID, pUnit:GetID(), false);
		if count > 0 then
			units = units + 1;
			granted = granted + count;
		end
	end
	return { Units = units, Promotions = granted };
end
function DeleteUnit(ownerID, unitID)
	local pUnit = UnitManager.GetUnit(ownerID, unitID);
	if pUnit == nil then
		return false;
	end
	local ok, err = pcall(UnitManager.Kill, pUnit, false);
	if not ok then
		Log("UnitManager.Kill failed: " .. tostring(err));
	end
	return ok and UnitManager.GetUnit(ownerID, unitID) == nil;
end
function TeleportUnit(ownerID, unitID, x, y)
	local pUnit = UnitManager.GetUnit(ownerID, unitID);
	if pUnit == nil then
		return false;
	end
	local ok, err = pcall(UnitManager.PlaceUnit, pUnit, x, y);
	if not ok then
		Log("UnitManager.PlaceUnit failed: " .. tostring(err));
	end
	pUnit = UnitManager.GetUnit(ownerID, unitID);
	return pUnit ~= nil and pUnit:GetX() == x and pUnit:GetY() == y;
end
function SpawnUnit(ownerID, unitType, x, y)
	local pPlayer, kUnit = Players[ownerID], GameInfo.Units[unitType];
	if pPlayer == nil or kUnit == nil then
		return nil;
	end
	local before = {};
	for _, pExisting in pPlayer:GetUnits():Members() do
		before[pExisting:GetID()] = true;
	end
	local ok, err = pcall(function() UnitManager.InitUnitValidAdjacentHex(ownerID, kUnit.UnitType, x, y, 1); end);
	if not ok then
		Log("SpawnUnit " .. tostring(unitType) .. " for " .. ownerID .. " failed: " .. tostring(err));
	end
	for _, pExisting in pPlayer:GetUnits():Members() do
		if not before[pExisting:GetID()] then
			Log("SpawnUnit " .. tostring(unitType) .. " for " .. ownerID .. " at " .. pExisting:GetX() .. "," .. pExisting:GetY());
			return { ID = pExisting:GetID(), X = pExisting:GetX(), Y = pExisting:GetY() };
		end
	end
	Log("SpawnUnit " .. tostring(unitType) .. " for " .. ownerID .. " near " .. x .. "," .. y .. ": no unit was created");
	return { Failed = true };
end
function UnitHealChange(playerID, unitID)
	local pUnit = UnitManager.GetUnit(playerID, unitID)
	if (pUnit ~= nil) then
		pUnit:SetDamage(0);
	end
end
function HealAllUnits(playerID)
	local pPlayer = Players[playerID];
	if pPlayer == nil then
		return 0;
	end
	local healed = 0;
	for _, pUnit in pPlayer:GetUnits():Members() do
		local ok, damage = pcall(function() return pUnit:GetDamage(); end);
		if ok and damage ~= nil and damage > 0 then
			if pcall(function() pUnit:SetDamage(0); end) then
				healed = healed + 1;
			end
		end
	end
	return healed;
end
function UnitFormCorps(playerID, unitID)
	local pUnit = UnitManager.GetUnit(playerID, unitID)
	if (pUnit ~= nil) then
		pUnit:SetMilitaryFormation(MilitaryFormationTypes.CORPS_FORMATION);
	end
end
function UnitFormArmy(playerID, unitID)
	local pUnit = UnitManager.GetUnit(playerID, unitID)
	if (pUnit ~= nil) then
		pUnit:SetMilitaryFormation(MilitaryFormationTypes.ARMY_FORMATION);
	end
end

-- // ----------------------------------------------------------------------------------------------
-- // Diplomacy (actor -> target, any two players)
-- // ----------------------------------------------------------------------------------------------
function DiploAction(actorID, targetID, action, amount)
	local pActor, pTarget = Players[actorID], Players[targetID];
	if pActor == nil or pTarget == nil or actorID == targetID then
		return false;
	end
	local dActor, dTarget = pActor:GetDiplomacy(), pTarget:GetDiplomacy();
	local function Mutual(method)
		TryCall(dActor, method, { targetID, true });
		TryCall(dTarget, method, { actorID, true });
	end
	local function EnsureMet()
		if not Check(dActor, "HasMet", targetID) then
			Mutual("SetHasMet");
		end
	end
	if action == "MEET" then
		Mutual("SetHasMet");
		return Check(dActor, "HasMet", targetID);
	elseif action == "WAR" then
		EnsureMet();
		local variants = {};
		if WarTypes ~= nil and WarTypes.FORMAL_WAR ~= nil then
			table.insert(variants, { targetID, WarTypes.FORMAL_WAR, true });
		end
		table.insert(variants, { targetID, true });
		for _, args in ipairs(variants) do
			TryCall(dActor, "DeclareWarOn", args);
			if Check(dActor, "IsAtWarWith", targetID) then
				return true;
			end
		end
		return false;
	elseif action == "PEACE" then
		TryCall(dActor, "MakePeaceWith", { targetID, true });
		if Check(dActor, "IsAtWarWith", targetID) then
			TryCall(dTarget, "MakePeaceWith", { actorID, true });
		end
		return not Check(dActor, "IsAtWarWith", targetID);
	elseif action == "FRIEND" then
		EnsureMet();
		Mutual("SetHasDeclaredFriendship");
		return Check(dActor, "HasDeclaredFriendship", targetID);
	elseif action == "ALLY" then
		EnsureMet();
		Mutual("SetHasAllied");
		return Check(dActor, "HasAllied", targetID);
	elseif action == "EMBASSY" then
		EnsureMet();
		Mutual("SetHasEmbassyAt");
		return Check(dActor, "HasEmbassyAt", targetID);
	elseif action == "DELEGATION" then
		EnsureMet();
		Mutual("SetHasDelegationAt");
		return Check(dActor, "HasDelegationAt", targetID);
	elseif action == "OPINION" then
		local pAi = (pActor.GetAi_Diplomacy ~= nil) and pActor:GetAi_Diplomacy() or nil;
		return TryCall(pAi, "AdjustBaseDiplomacy", { targetID, amount or 0 });
	end
	return false;
end

local function EnactAgreement(fromID, toID, enums, valueHash, duration, bSkipValidate)
	enums = enums or {};
	local direction = enums.Outgoing or ((DealDirection ~= nil) and DealDirection.OUTGOING or nil);
	local itemType = enums.Agreements or ((DealItemTypes ~= nil) and DealItemTypes.AGREEMENTS or nil);
	local subType = enums.Alliance or ((DealAgreementTypes ~= nil) and DealAgreementTypes.ALLIANCE or nil);
	if DealManager == nil or DealManager.EnactWorkingDeal == nil or direction == nil or itemType == nil or subType == nil then
		Log("EnactAgreement: missing API - DealManager=" .. tostring(DealManager ~= nil) .. ", direction=" .. tostring(direction) .. ", itemType=" .. tostring(itemType) .. ", subType=" .. tostring(subType));
		return false;
	end
	local step = "start";
	local itemCount = nil;
	local ok, err = pcall(function()
		step = "ClearWorkingDeal";
		DealManager.ClearWorkingDeal(direction, fromID, toID);
		step = "GetWorkingDeal";
		local pDeal = DealManager.GetWorkingDeal(direction, fromID, toID);
		if pDeal == nil then
			error("GetWorkingDeal returned nil");
		end
		step = "AddItemOfType";
		local pItem = pDeal:AddItemOfType(itemType, fromID);
		if pItem == nil then
			error("AddItemOfType returned nil");
		end
		step = "SetSubType";
		pItem:SetSubType(subType);
		step = "SetValueType";
		pItem:SetValueType(valueHash);
		pcall(function()
			pItem:SetFromPlayerID(fromID);
			pItem:SetToPlayerID(toID);
		end);
		if duration ~= nil then
			step = "SetDuration";
			pItem:SetDuration(duration);
		end
		step = "SetLocked";
		pItem:SetLocked(true);
		if not bSkipValidate then
			step = "Validate";
			local valid = pDeal:Validate();
			pcall(function() itemCount = pDeal:GetItemCount(); end);
			Log("EnactAgreement " .. fromID .. "->" .. toID .. " type=" .. tostring(valueHash) .. " duration=" .. tostring(duration) .. ": Validate returned " .. tostring(valid) .. ", items=" .. tostring(itemCount));
			if itemCount == 0 then
				return;
			end
		end
		step = "EnactWorkingDeal";
		DealManager.EnactWorkingDeal(fromID, toID);
	end);
	if not ok then
		Log("EnactAgreement failed at " .. step .. ": " .. tostring(err));
		return false;
	end
	return itemCount ~= 0;
end
local function AllianceTypeFromValue(value)
	if value == nil or GameInfo.Alliances == nil then
		return nil;
	end
	for kAlliance in GameInfo.Alliances() do
		if kAlliance.Hash == value or kAlliance.Index == value then
			return kAlliance.AllianceType;
		end
	end
	return nil;
end
local function FindAllianceDeals(aID, bID, enums)
	local found = {};
	if DealManager == nil or DealManager.GetPlayerDeals == nil then
		return found;
	end
	local itemType = enums.Agreements or ((DealItemTypes ~= nil) and DealItemTypes.AGREEMENTS or nil);
	local subType = enums.Alliance or ((DealAgreementTypes ~= nil) and DealAgreementTypes.ALLIANCE or nil);
	local ok, err = pcall(function()
		local deals = DealManager.GetPlayerDeals(aID, bID);
		if deals == nil then
			return;
		end
		for _, pDeal in ipairs(deals) do
			for pItem in pDeal:Items() do
				if pItem:GetType() == itemType and pItem:GetSubType() == subType then
					local entry = { Value = pItem:GetValueType() };
					entry.Type = AllianceTypeFromValue(entry.Value);
					pcall(function() entry.EndTurn = pItem:GetEndTurn(); end);
					table.insert(found, entry);
				end
			end
		end
	end);
	if not ok then
		Log("FindAllianceDeals failed: " .. tostring(err));
	end
	return found;
end
function AllianceState(aID, bID, enums, label)
	local state = { Allied = false, Type = nil, Deals = 0 };
	if Players[aID] == nil or Players[bID] == nil then
		return state;
	end
	state.Allied = Check(Players[aID]:GetDiplomacy(), "HasAllied", bID) == true;
	local deals = FindAllianceDeals(aID, bID, enums or {});
	state.Deals = #deals;
	local parts = {};
	for _, entry in ipairs(deals) do
		state.Type = state.Type or entry.Type;
		table.insert(parts, tostring(entry.Type or entry.Value) .. "(ends " .. tostring(entry.EndTurn) .. ")");
	end
	if label ~= nil then
		Log("AllianceState[" .. label .. "] " .. aID .. "/" .. bID .. ": allied=" .. tostring(state.Allied) .. ", deals=" .. (#parts > 0 and table.concat(parts, ", ") or "none"));
	end
	return state;
end
function CM_ListMethods(obj)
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
		local idx = mt.__index;
		Collect(idx);
		if type(idx) ~= "table" then
			break;
		end
		ok, mt = pcall(getmetatable, idx);
		depth = depth + 1;
	end
	table.sort(names);
	return names;
end
function CM_LogMethods(label, obj, filter)
	if obj == nil then
		print("[CheatMenu] API " .. label .. ": nil");
		return;
	end
	local names = {};
	for _, name in ipairs(CM_ListMethods(obj)) do
		if filter == nil or string.find(string.lower(name), filter) ~= nil then
			table.insert(names, name);
		end
	end
	if #names == 0 then
		print("[CheatMenu] API " .. label .. ": (no members found, type " .. type(obj) .. ")");
		return;
	end
	for i = 1, #names, 15 do
		print("[CheatMenu] API " .. label .. ": " .. table.concat(names, ", ", i, math.min(i + 14, #names)));
	end
end
local m_ApiDumped = false;
function DumpDiplomacyApi(aID, bID, enums)
	if m_ApiDumped or Players[aID] == nil or Players[bID] == nil then
		return;
	end
	m_ApiDumped = true;
	enums = enums or {};
	pcall(function()
		local pPlayer = Players[aID];
		CM_LogMethods("script Player (diplo/alli/deal)", pPlayer, "dipl");
		CM_LogMethods("script Player (alliance)", pPlayer, "alli");
		CM_LogMethods("script PlayerDiplomacy", pPlayer:GetDiplomacy());
		CM_LogMethods("script AiDiplomacy", pPlayer:GetAi_Diplomacy());
		CM_LogMethods("script DealManager", DealManager);
		CM_LogMethods("script Game (alliance)", Game, "alli");
		CM_LogMethods("script Game (diplo)", Game, "dipl");
		local deals = DealManager.GetPlayerDeals(aID, bID);
		if deals ~= nil and deals[1] ~= nil then
			CM_LogMethods("script active Deal", deals[1]);
			for pItem in deals[1]:Items() do
				CM_LogMethods("script active DealItem", pItem);
				break;
			end
		end
		local direction = enums.Outgoing or DealDirection.OUTGOING;
		DealManager.ClearWorkingDeal(direction, aID, bID);
		local pDeal = DealManager.GetWorkingDeal(direction, aID, bID);
		if pDeal ~= nil then
			CM_LogMethods("script working Deal", pDeal);
			local pItem = pDeal:AddItemOfType(enums.Agreements or DealItemTypes.AGREEMENTS, aID);
			CM_LogMethods("script working DealItem", pItem);
		end
		DealManager.ClearWorkingDeal(direction, aID, bID);
	end);
end
function RemoveAlliance(aID, bID, enums, currentValue)
	enums = enums or {};
	if Players[aID] == nil or Players[bID] == nil or aID == bID then
		return { Allied = false, Type = nil, Deals = 0 };
	end
	local dA, dB = Players[aID]:GetDiplomacy(), Players[bID]:GetDiplomacy();
	local function Still()
		return Check(dA, "HasAllied", bID) or Check(dB, "HasAllied", aID);
	end
	Log("RemoveAlliance " .. aID .. "/" .. bID .. ": current type=" .. tostring(AllianceTypeFromValue(currentValue) or currentValue));
	if currentValue ~= nil then
		EnactAgreement(aID, bID, enums, currentValue, 0);
	end
	if Still() then
		Log("RemoveAlliance: the game kept the alliance; it ends when it expires");
	end
	return AllianceState(aID, bID, enums, "after remove");
end
function GetOpinionScore(aiID, otherID)
	local ok, value = pcall(function() return Players[aiID]:GetAi_Diplomacy():GetDiplomaticScore(otherID); end);
	return ok and value or nil;
end
function SetAlliancePermanent(aID, bID, bPermanent)
	if Players[aID] == nil or Players[bID] == nil or aID == bID then
		return false;
	end
	local okA = TryCall(Players[aID]:GetDiplomacy(), "SetPermanentAlliance", { bID, bPermanent == true });
	local okB = TryCall(Players[bID]:GetDiplomacy(), "SetPermanentAlliance", { aID, bPermanent == true });
	Log("SetAlliancePermanent " .. aID .. "/" .. bID .. " = " .. tostring(bPermanent) .. ": ok=" .. tostring(okA and okB) .. ", allied=" .. tostring(Check(Players[aID]:GetDiplomacy(), "HasAllied", bID)));
	return okA and okB;
end
function MakeAlliance(aID, bID, allianceType, enums)
	enums = enums or {};
	local kType = (GameInfo.Alliances ~= nil and allianceType ~= nil) and GameInfo.Alliances[allianceType] or nil;
	if kType == nil or Players[aID] == nil or Players[bID] == nil or aID == bID then
		return { Allied = false, Type = nil, Deals = 0 };
	end
	AllianceState(aID, bID, enums, "before make");
	DiploAction(aID, bID, "FRIEND");
	EnactAgreement(aID, bID, enums, kType.Hash, nil);
	return AllianceState(aID, bID, enums, "after make " .. allianceType);
end
function AllianceStep(actorID, targetID, method, allianceType, enums)
	local pActor, pTarget = Players[actorID], Players[targetID];
	if pActor == nil or pTarget == nil or actorID == targetID then
		return { Ok = false, Allied = false };
	end
	local dActor, dTarget = pActor:GetDiplomacy(), pTarget:GetDiplomacy();
	local kType = (GameInfo.Alliances ~= nil and allianceType ~= nil) and GameInfo.Alliances[allianceType] or nil;
	local ok = false;
	if method == "QUERY" then
		ok = true;
	elseif method == "FRIEND" then
		ok = DiploAction(actorID, targetID, "FRIEND");
	elseif method == "DEAL_MAKE" and kType ~= nil then
		ok = EnactAgreement(actorID, targetID, enums, kType.Hash, nil);
	elseif method == "DEAL_END" and kType ~= nil then
		ok = EnactAgreement(actorID, targetID, enums, kType.Hash, 0);
	elseif method == "SET_FALSE" then
		ok = TryCall(dActor, "SetHasAllied", { targetID, false });
		TryCall(dTarget, "SetHasAllied", { actorID, false });
	elseif method == "SET_TRUE" then
		ok = TryCall(dActor, "SetHasAllied", { targetID, true });
		TryCall(dTarget, "SetHasAllied", { actorID, true });
	elseif method == "SET_TRUE_HASH" and kType ~= nil then
		ok = TryCall(dActor, "SetHasAllied", { targetID, true, kType.Hash });
		TryCall(dTarget, "SetHasAllied", { actorID, true, kType.Hash });
	elseif method == "SET_TRUE_INDEX" and kType ~= nil then
		ok = TryCall(dActor, "SetHasAllied", { targetID, true, kType.Index });
		TryCall(dTarget, "SetHasAllied", { actorID, true, kType.Index });
	end
	local allied = Check(dActor, "HasAllied", targetID);
	if method ~= "QUERY" then
		Log("AllianceStep " .. tostring(method) .. " " .. actorID .. "/" .. targetID .. " type=" .. tostring(allianceType) .. ": ok=" .. tostring(ok) .. ", allied=" .. tostring(allied));
	end
	return { Ok = ok, Allied = allied };
end
function AdjustOpinion(actorID, targetID, amount)
	local pActor = Players[actorID];
	local result = { Before = nil, After = nil, Called = false };
	if pActor == nil or pActor.GetAi_Diplomacy == nil then
		return result;
	end
	local pAi = pActor:GetAi_Diplomacy();
	local function Score()
		local ok, value = pcall(function() return pAi:GetDiplomaticScore(targetID); end);
		return ok and value or nil;
	end
	local function DumpModifiers(label)
		local ok, list = pcall(function() return pAi:GetDiplomaticModifiers(targetID); end);
		if not ok or type(list) ~= "table" then
			Log("AdjustOpinion " .. label .. ": GetDiplomaticModifiers unavailable (" .. tostring(list) .. ")");
			return;
		end
		for i, entry in ipairs(list) do
			local fields = {};
			if type(entry) == "table" then
				for k, v in pairs(entry) do
					table.insert(fields, tostring(k) .. "=" .. tostring(v));
				end
			else
				table.insert(fields, tostring(entry));
			end
			Log("AdjustOpinion " .. label .. " reason " .. i .. ": " .. table.concat(fields, ", "));
		end
	end
	result.Before = Score();
	result.Called = TryCall(pAi, "AdjustBaseDiplomacy", { targetID, amount });
	result.After = Score();
	Log("AdjustOpinion " .. tostring(actorID) .. " -> " .. tostring(targetID) .. " by " .. tostring(amount) .. ": called=" .. tostring(result.Called) .. ", score " .. tostring(result.Before) .. " -> " .. tostring(result.After));
	return result;
end

local RELATION_TARGETS = { NEUTRAL = "DIPLO_STATE_NEUTRAL", UNFRIENDLY = "DIPLO_STATE_UNFRIENDLY" };
local STATE_RANK = { DIPLO_STATE_WAR = 0, DIPLO_STATE_DENOUNCED = 1, DIPLO_STATE_UNFRIENDLY = 2, DIPLO_STATE_NEUTRAL = 3, DIPLO_STATE_FRIENDLY = 4, DIPLO_STATE_DECLARED_FRIEND = 5, DIPLO_STATE_ALLIED = 6 };
local OPINION_BITS = { "P1", "P2", "P4", "P8", "P16", "P32", "P64", "N1", "N2", "N4", "N8", "N16", "N32", "N64" };
local OPINION_ATTACHED = "CHEATMENU_OPINION_ATTACHED_V3";
local OPINION_MAX_SLOT = 31;
local m_StateTransitions = nil;
local m_OthersCache = {};
local OPINION_PREFIX = "BUILDING_CHEATMENU_OPINION_";
local function GetStateType(pAi, otherID)
	local ok, value = pcall(function() return pAi:GetDiplomaticState(otherID); end);
	if not ok or value == nil then
		return nil;
	end
	local kState = GameInfo.DiplomaticStates[value];
	return (kState ~= nil) and kState.StateType or tostring(value);
end
local function GetCapital(playerID)
	local ok, pCity = pcall(function() return Players[playerID]:GetCities():GetCapitalCity(); end);
	return ok and pCity or nil;
end
local function GetHumanID(otherID)
	if otherID ~= nil and Players[otherID] ~= nil and Players[otherID]:IsHuman() then
		return otherID;
	end
	for i = 0, 63 do
		local pPlayer = Players[i];
		if pPlayer ~= nil and pPlayer:IsHuman() and pPlayer:IsAlive() then
			return i;
		end
	end
	return nil;
end
local function SlotPrefix(aiID)
	if aiID == nil or aiID < 0 or aiID > OPINION_MAX_SLOT then
		return nil;
	end
	local prefix = OPINION_PREFIX .. "S" .. aiID .. "_";
	return (GameInfo.Buildings[prefix .. "P1"] ~= nil) and prefix or nil;
end
function GetOpinionBonus(aiID, humanID)
	local prefix = SlotPrefix(aiID);
	humanID = GetHumanID(humanID);
	local pCity = (humanID ~= nil) and GetCapital(humanID) or nil;
	if pCity == nil or prefix == nil then
		return nil;
	end
	local pBuildings = pCity:GetBuildings();
	local total = 0;
	for _, bit in ipairs(FOOD_BITS) do
		if pBuildings:HasBuilding(GameInfo.Buildings[prefix .. "P" .. bit].Index) then
			total = total + bit;
		end
		if pBuildings:HasBuilding(GameInfo.Buildings[prefix .. "N" .. bit].Index) then
			total = total - bit;
		end
	end
	return total;
end
local function EnsureOpinionModifiers(aiID)
	local pPlayer = Players[aiID];
	if pPlayer == nil or pPlayer:IsHuman() or pPlayer:GetProperty(OPINION_ATTACHED) == 1 then
		return;
	end
	local attached = 0;
	for _, bit in ipairs(OPINION_BITS) do
		if TryCall(pPlayer, "AttachModifierByID", { "CHEATMENU_OPINION_S" .. aiID .. "_" .. bit }) then
			attached = attached + 1;
		end
	end
	pPlayer:SetProperty(OPINION_ATTACHED, 1);
	Log("Attached " .. attached .. " cheat opinion reasons (slot " .. aiID .. ") to player " .. aiID);
end
function SetOpinionBonus(aiID, value, humanID)
	local prefix = SlotPrefix(aiID);
	humanID = GetHumanID(humanID);
	local pCity = (humanID ~= nil) and GetCapital(humanID) or nil;
	if pCity == nil or prefix == nil then
		return nil;
	end
	EnsureOpinionModifiers(aiID);
	value = math.max(-127, math.min(127, math.floor(value or 0)));
	local positive = (value > 0) and value or 0;
	local negative = (value < 0) and -value or 0;
	for _, bit in ipairs(FOOD_BITS) do
		SetDummyBuilding(pCity, prefix .. "P" .. bit, HasBit(positive, bit));
		SetDummyBuilding(pCity, prefix .. "N" .. bit, HasBit(negative, bit));
	end
	return GetOpinionBonus(aiID, humanID);
end
local function GetReasonTotals(aiID, otherID)
	local total, ours = 0, nil;
	local ourText = nil;
	pcall(function() ourText = Locale.Lookup("LOC_CHEATMENU_OPINION_REASON"); end);
	local ok = pcall(function()
		for _, entry in ipairs(Players[aiID]:GetAi_Diplomacy():GetDiplomaticModifiers(otherID) or {}) do
			local score = tonumber(entry.Score) or 0;
			total = total + score;
			if ourText ~= nil and entry.Text == ourText then
				ours = (ours or 0) + score;
			end
		end
	end);
	return ok and total or nil, ours;
end
local function LoadStateTransitions()
	if m_StateTransitions ~= nil then
		return m_StateTransitions;
	end
	m_StateTransitions = {};
	pcall(function()
		for row in GameInfo.DiplomaticStateTransitions() do
			table.insert(m_StateTransitions, { From = row.BaseState, To = row.TransitionState, ReqMin = row.RequireTransitionMin, ReqMax = row.RequireTransitionMax });
		end
	end);
	return m_StateTransitions;
end
local function FindTransition(fromState, toState)
	for _, t in ipairs(LoadStateTransitions()) do
		if t.From == fromState and t.To == toState then
			return t;
		end
	end
	return nil;
end
local function NextStateToward(state, target)
	local rank, goal = STATE_RANK[state], STATE_RANK[target];
	if rank == nil or goal == nil or rank == goal then
		return nil;
	end
	local step = (rank > goal) and -1 or 1;
	for name, r in pairs(STATE_RANK) do
		if r == rank + step then
			return name;
		end
	end
	return nil;
end
local function HoldScore(state)
	local low, high = nil, nil;
	for _, t in ipairs(LoadStateTransitions()) do
		if t.From == state and STATE_RANK[t.To] ~= nil then
			if t.ReqMin ~= nil then
				low = (low == nil) and t.ReqMin or math.max(low, t.ReqMin);
			end
			if t.ReqMax ~= nil then
				high = (high == nil) and t.ReqMax or math.min(high, t.ReqMax);
			end
		end
	end
	if low ~= nil and high ~= nil then
		return math.floor((low + high) / 2);
	end
	return (low ~= nil) and (low + 10) or ((high ~= nil) and (high - 10) or 0);
end
function HoldRelationship(aiID, otherID, targetKey)
	local target = RELATION_TARGETS[targetKey];
	if Players[aiID] == nil or Players[otherID] == nil or target == nil or Players[aiID]:IsHuman() then
		return nil;
	end
	local pAi = Players[aiID]:GetAi_Diplomacy();
	if not Players[otherID]:IsHuman() then
		return { State = GetStateType(pAi, otherID), NotHuman = true };
	end
	local result = { State = GetStateType(pAi, otherID), Bonus = GetOpinionBonus(aiID, otherID) };
	if result.Bonus == nil then
		result.NoCapital = true;
		Log("HoldRelationship " .. aiID .. "->" .. otherID .. ": no capital, AI slot above " .. OPINION_MAX_SLOT .. ", or opinion buildings not loaded");
		return result;
	end
	local score = GetOpinionScore(aiID, otherID) or 0;
	local total, ours = GetReasonTotals(aiID, otherID);
	local others;
	if total ~= nil then
		others = total - (ours or 0);
	else
		local turn = Game.GetCurrentGameTurn();
		local key = aiID .. ":" .. otherID;
		local cached = m_OthersCache[key];
		if cached ~= nil and cached.Turn == turn then
			others = cached.Others;
		else
			others = score - result.Bonus;
			m_OthersCache[key] = { Turn = turn, Others = others };
		end
	end
	result.Reached = (result.State == target);
	if result.Reached then
		result.Goal = HoldScore(target);
	else
		result.Next = NextStateToward(result.State, target);
		local t = (result.Next ~= nil) and FindTransition(result.State, result.Next) or nil;
		if t == nil then
			result.Locked = true;
			result.Goal = HoldScore(target);
		elseif t.ReqMin ~= nil then
			result.Goal = t.ReqMin - 3;
		elseif t.ReqMax ~= nil then
			result.Goal = t.ReqMax + 3;
		else
			result.Goal = HoldScore(target);
		end
	end
	result.After = SetOpinionBonus(aiID, result.Goal - others, otherID);
	Log("HoldRelationship " .. aiID .. "->" .. otherID .. " to " .. target .. ": state " .. tostring(result.State) .. ", next " .. tostring(result.Next) .. (result.Locked and " (no score transition - timer locked)" or "") .. ", score " .. tostring(score) .. " (without cheat " .. tostring(others) .. "), listed reasons " .. tostring(total) .. ", cheat reason " .. tostring(result.Bonus) .. " -> " .. tostring(result.After) .. ", aiming for score " .. tostring(result.Goal));
	return result;
end
local function RowText(row)
	local parts = {};
	pcall(function()
		for k, v in pairs(row) do
			if k ~= "Hash" and k ~= "Index" then
				table.insert(parts, tostring(k) .. "=" .. tostring(v));
			end
		end
	end);
	table.sort(parts);
	return table.concat(parts, ", ");
end
local function DumpTable(name, filter)
	local count = 0;
	local ok, err = pcall(function()
		for row in GameInfo[name]() do
			if filter == nil or filter(row) then
				count = count + 1;
				print("[CheatMenu] DB " .. name .. ": " .. RowText(row));
			end
		end
	end);
	if not ok then
		print("[CheatMenu] DB " .. name .. ": unavailable (" .. tostring(err) .. ")");
	end
	return count;
end
local function Matches(value, words)
	value = string.upper(tostring(value or ""));
	for _, word in ipairs(words) do
		if string.find(value, word, 1, true) ~= nil then
			return true;
		end
	end
	return false;
end
function DumpDiplomacyData(aiID, otherID)
	Log("===== Diplomacy data dump =====");
	DumpTable("DiplomaticStates");
	DumpTable("DiplomaticStateTransitions");
	DumpTable("DiplomaticActions");
	DumpTable("Alliances");
	DumpTable("GlobalParameters", function(r) return Matches(r.Name, { "DIPLO", "ALLIANCE", "ALLIED", "FRIEND", "DENOUNC", "GRIEVANCE", "OPINION", "RELATIONSHIP", "WARMONGER", "AGENDA" }); end);
	DumpTable("DynamicModifiers", function(r) return Matches(r.ModifierType, { "DIPLOMACY", "AGENDA" }); end);
	local function OwnSlot(id)
		id = tostring(id or "");
		if string.find(id, "_S%d+_") == nil then
			return true;
		end
		return aiID ~= nil and string.find(id, "_S" .. aiID .. "_", 1, true) ~= nil;
	end
	local simple, agendaSamples = {}, 0;
	DumpTable("Modifiers", function(r)
		local keep = Matches(r.ModifierType, { "DIPLOMACY" }) and (Matches(r.ModifierId, { "STANDARD_DIPLOMACY", "CHEATMENU" }) or not Matches(r.ModifierId, { "AGENDA" })) and OwnSlot(r.ModifierId);
		if not keep and Matches(r.ModifierType, { "DIPLOMACY_SIMPLE" }) and agendaSamples < 4 then
			agendaSamples = agendaSamples + 1;
			keep = true;
		end
		if keep then
			simple[r.ModifierId] = true;
		end
		return keep;
	end);
	DumpTable("ModifierArguments", function(r) return simple[r.ModifierId] == true; end);
	DumpTable("TraitModifiers", function(r) return simple[r.ModifierId] == true; end);
	DumpTable("ModifierStrings", function(r) return simple[r.ModifierId] == true; end);
	DumpTable("TypeTags", function(r) return simple[r.Type] == true; end);
	DumpTable("Types", function(r) return r.Kind == "KIND_REQUIREMENT" and Matches(r.Type, { "PLAYER", "COLLECTION", "PROPERTY", "DIPLO" }); end);
	DumpTable("Requirements", function(r) return Matches(r.RequirementId, { "CHEATMENU" }) and OwnSlot(r.RequirementId); end);
	DumpTable("BuildingModifiers", function(r) return Matches(r.BuildingType, { "CHEATMENU_OPINION" }); end);
	if aiID ~= nil and otherID ~= nil and Players[aiID] ~= nil and not Players[aiID]:IsHuman() then
		local pAi = Players[aiID]:GetAi_Diplomacy();
		Log("Live " .. aiID .. "->" .. otherID .. ": state " .. tostring(GetStateType(pAi, otherID)) .. ", score " .. tostring(GetOpinionScore(aiID, otherID)) .. ", cheat buildings " .. tostring(GetOpinionBonus(aiID, otherID)));
		pcall(function()
			for i, entry in ipairs(pAi:GetDiplomaticModifiers(otherID) or {}) do
				Log("Live reason " .. i .. ": " .. RowText(entry));
			end
		end);
	end
	Log("===== End of diplomacy data dump =====");
end
function ChangeOpinionBonus(aiID, otherID, amount, bSet)
	if Players[aiID] == nil or Players[aiID]:IsHuman() then
		return nil;
	end
	local result = { Before = GetOpinionBonus(aiID, otherID) };
	if result.Before == nil then
		result.NoCapital = true;
		return result;
	end
	result.After = SetOpinionBonus(aiID, bSet and amount or (result.Before + amount), otherID);
	result.Clamped = (result.After ~= (bSet and amount or (result.Before + amount)));
	if otherID ~= nil then
		result.Score = GetOpinionScore(aiID, otherID);
		result.State = GetStateType(Players[aiID]:GetAi_Diplomacy(), otherID);
	end
	Log("ChangeOpinionBonus " .. aiID .. (bSet and " set to " or " by ") .. tostring(amount) .. ": " .. tostring(result.Before) .. " -> " .. tostring(result.After) .. ", score " .. tostring(result.Score) .. ", state " .. tostring(result.State));
	return result;
end
function ClearRelationship(aiID, otherID)
	if Players[aiID] == nil or Players[aiID]:IsHuman() then
		return nil;
	end
	local value = SetOpinionBonus(aiID, 0, otherID);
	Log("ClearRelationship " .. aiID .. ": cheat reason now " .. tostring(value));
	return value;
end
function SetRelationship(actorID, targetID, targetKey)
	local pActor, pTarget = Players[actorID], Players[targetID];
	if pActor == nil or pTarget == nil or actorID == targetID or RELATION_TARGETS[targetKey] == nil then
		return nil;
	end
	local dActor, dTarget = pActor:GetDiplomacy(), pTarget:GetDiplomacy();
	local result = { Allied = Check(dActor, "HasAllied", targetID), Sides = {} };
	if result.Allied then
		if not Check(dActor, "HasDeclaredFriendship", targetID) then
			DiploAction(actorID, targetID, "FRIEND");
			result.Restored = Check(dActor, "HasDeclaredFriendship", targetID);
		end
		result.Friends = Check(dActor, "HasDeclaredFriendship", targetID);
		Log("SetRelationship " .. actorID .. "/" .. targetID .. ": allied, left alone" .. (result.Restored and " (declared friendship restored)" or ""));
		return result;
	end
	if Check(dActor, "IsAtWarWith", targetID) then
		DiploAction(actorID, targetID, "PEACE");
	end
	if Check(dActor, "HasDeclaredFriendship", targetID) then
		TryCall(dActor, "SetHasDeclaredFriendship", { targetID, false });
		TryCall(dTarget, "SetHasDeclaredFriendship", { actorID, false });
	end
	result.Friends = Check(dActor, "HasDeclaredFriendship", targetID);
	for _, pair in ipairs({ { actorID, targetID }, { targetID, actorID } }) do
		if not Players[pair[1]]:IsHuman() then
			local side = HoldRelationship(pair[1], pair[2], targetKey);
			if side ~= nil then
				side.AI, side.Other = pair[1], pair[2];
				table.insert(result.Sides, side);
			end
		end
	end
	return result;
end
local ADD_PREFIX = "CHEATMENU_ADD_G";
local ADD_GENERATIONS = 16;
local ADD_USED = "CHEATMENU_ADD_USED_";
local m_Pending = {};
local function GetPending(aiID, otherID)
	local entry = m_Pending[aiID .. ":" .. otherID];
	return (entry ~= nil and entry.Turn == Game.GetCurrentGameTurn()) and entry.Amount or 0;
end
local function AddPending(aiID, otherID, amount)
	m_Pending[aiID .. ":" .. otherID] = { Turn = Game.GetCurrentGameTurn(), Amount = GetPending(aiID, otherID) + amount };
end
function GetCheatOpinionTotal(aiID, otherID)
	if Players[aiID] == nil or Players[otherID] == nil then
		return nil;
	end
	local _, ours = GetReasonTotals(aiID, otherID);
	return (ours or 0) + GetPending(aiID, otherID);
end
local function CurrentScore(aiID, otherID)
	local score = GetOpinionScore(aiID, otherID);
	if score == nil then
		score = GetReasonTotals(aiID, otherID) or 0;
	end
	return score + GetPending(aiID, otherID);
end
function AddOpinion(aiID, otherID, amount)
	local pPlayer = Players[aiID];
	if pPlayer == nil or pPlayer:IsHuman() or Players[otherID] == nil then
		return nil;
	end
	local result = { Requested = math.floor(amount or 0), Added = 0 };
	local pCity = GetCapital(aiID);
	if pCity == nil or GameInfo.Buildings["BUILDING_" .. ADD_PREFIX .. "1_P1"] == nil then
		result.NoCapital = true;
		return result;
	end
	local sign = (result.Requested < 0) and "N" or "P";
	local remaining = math.abs(result.Requested);
	while remaining > 0 do
		local chunk = math.min(remaining, 127);
		remaining = remaining - chunk;
		for _, bit in ipairs(FOOD_BITS) do
			if HasBit(chunk, bit) then
				local key = sign .. bit;
				local used = pPlayer:GetProperty(ADD_USED .. key) or 0;
				if used >= ADD_GENERATIONS then
					result.Short = (result.Short or 0) + bit;
				else
					local piece = (used + 1) .. "_" .. key;
					TryCall(pPlayer, "AttachModifierByID", { ADD_PREFIX .. piece });
					SetDummyBuilding(pCity, "BUILDING_" .. ADD_PREFIX .. piece, true);
					pPlayer:SetProperty(ADD_USED .. key, used + 1);
					result.Added = result.Added + ((sign == "N") and -bit or bit);
				end
			end
		end
	end
	AddPending(aiID, otherID, result.Added);
	result.Score = CurrentScore(aiID, otherID);
	result.State = GetStateType(pPlayer:GetAi_Diplomacy(), otherID);
	Log("AddOpinion " .. aiID .. "->" .. otherID .. ": requested " .. result.Requested .. ", added " .. result.Added .. (result.Short and (", pool used up for " .. result.Short) or "") .. ", expected score " .. tostring(result.Score) .. ", state " .. tostring(result.State));
	return result;
end
local REACH_TARGETS = { FRIENDLY = "DIPLO_STATE_FRIENDLY", NEUTRAL = "DIPLO_STATE_NEUTRAL", UNFRIENDLY = "DIPLO_STATE_UNFRIENDLY" };
local function StateAtRank(rank)
	for name, r in pairs(STATE_RANK) do
		if r == rank then
			return name;
		end
	end
	return nil;
end
local function GoalScore(state, target)
	local rank, goal = STATE_RANK[state], STATE_RANK[target];
	if rank == nil or goal == nil or rank == goal then
		return HoldScore(target), false;
	end
	local neighbour = StateAtRank(goal + ((rank > goal) and 1 or -1));
	local t = (neighbour ~= nil) and FindTransition(neighbour, target) or nil;
	local locked = FindTransition(state, NextStateToward(state, target) or "") == nil;
	if t == nil then
		return HoldScore(target), locked;
	end
	if t.ReqMin ~= nil then
		return t.ReqMin - 5, locked;
	end
	if t.ReqMax ~= nil then
		return t.ReqMax + 5, locked;
	end
	return HoldScore(target), locked;
end
function ReachRelationship(actorID, targetID, targetKey)
	local pActor, pTarget = Players[actorID], Players[targetID];
	local target = REACH_TARGETS[targetKey];
	if pActor == nil or pTarget == nil or actorID == targetID or target == nil then
		return nil;
	end
	local dActor, dTarget = pActor:GetDiplomacy(), pTarget:GetDiplomacy();
	local result = { Allied = Check(dActor, "HasAllied", targetID), Sides = {} };
	if Check(dActor, "IsAtWarWith", targetID) then
		DiploAction(actorID, targetID, "PEACE");
	end
	if not result.Allied and Check(dActor, "HasDeclaredFriendship", targetID) then
		TryCall(dActor, "SetHasDeclaredFriendship", { targetID, false });
		TryCall(dTarget, "SetHasDeclaredFriendship", { actorID, false });
		result.EndedFriendship = not Check(dActor, "HasDeclaredFriendship", targetID);
	end
	for _, pair in ipairs({ { actorID, targetID }, { targetID, actorID } }) do
		local aiID, otherID = pair[1], pair[2];
		if not Players[aiID]:IsHuman() then
			local side = { AI = aiID, Other = otherID, State = GetStateType(Players[aiID]:GetAi_Diplomacy(), otherID) };
			if not Players[otherID]:IsHuman() then
				side.NotHuman = true;
			else
				side.Before = CurrentScore(aiID, otherID);
				side.Goal, side.Locked = GoalScore(side.State, target);
				side.Reached = (side.State == target);
				local amount = side.Goal - side.Before;
				if math.abs(amount) >= 1 then
					side.Result = AddOpinion(aiID, otherID, amount);
				end
				Log("ReachRelationship " .. aiID .. "->" .. otherID .. " to " .. target .. ": state " .. tostring(side.State) .. ", score " .. tostring(side.Before) .. ", goal " .. tostring(side.Goal) .. (side.Locked and " (state is timer locked)" or ""));
			end
			table.insert(result.Sides, side);
		end
	end
	return result;
end

-- // ----------------------------------------------------------------------------------------------
-- // Resources (stockpile of the given player)
-- // ----------------------------------------------------------------------------------------------
local function GetResourceAmount(pResources, index)
	local ok, value = pcall(function() return pResources:GetResourceAmount(index); end);
	return ok and value or nil;
end
function AddResource(playerID, resourceType, amount)
	local pPlayer, kResource = Players[playerID], GameInfo.Resources[resourceType];
	if pPlayer == nil or kResource == nil then
		return nil;
	end
	local pResources = pPlayer:GetResources();
	local result = { Before = GetResourceAmount(pResources, kResource.Index) };
	result.Called = TryCall(pResources, "ChangeResourceAmount", { kResource.Index, amount });
	result.After = GetResourceAmount(pResources, kResource.Index);
	Log("AddResource " .. resourceType .. " +" .. tostring(amount) .. ": " .. tostring(result.Before) .. " -> " .. tostring(result.After));
	return result;
end
function AddResourceClass(playerID, classType, amount)
	local result = { Total = 0, Changed = 0 };
	for kResource in GameInfo.Resources() do
		if kResource.ResourceClassType == classType then
			result.Total = result.Total + 1;
			local one = AddResource(playerID, kResource.ResourceType, amount);
			if one ~= nil and one.Before ~= nil and one.After ~= nil and one.After ~= one.Before then
				result.Changed = result.Changed + 1;
			end
		end
	end
	return result;
end
function UniteFriends(playerID)
	local dMe = Players[playerID]:GetDiplomacy();
	local friends = {};
	for i = 0, 63 do
		local pOther = Players[i];
		if i ~= playerID and pOther ~= nil and pOther:IsAlive() and IsMajorPlayer(pOther) then
			if Check(dMe, "HasDeclaredFriendship", i) or Check(dMe, "HasAllied", i) then
				table.insert(friends, i);
			end
		end
	end
	local linked = 0;
	for a = 1, #friends do
		for b = a + 1, #friends do
			if DiploAction(friends[a], friends[b], "FRIEND") then
				linked = linked + 1;
			end
		end
	end
	return { Friends = #friends, Pairs = linked };
end

-- // ----------------------------------------------------------------------------------------------
-- // Nuclear reactors (Gathering Storm)
-- // ----------------------------------------------------------------------------------------------
local function GetReactorBuildingIndex()
	if m_ReactorBuildingIndex ~= nil then
		return m_ReactorBuildingIndex;
	end
	m_ReactorBuildingIndex = -1;
	pcall(function()
		for row in GameInfo.Projects_XP2() do
			if row.RequiredBuilding ~= nil and string.find(row.ProjectType, "RECOMMISSION") ~= nil then
				local kBuilding = GameInfo.Buildings[row.RequiredBuilding];
				if kBuilding ~= nil then
					m_ReactorBuildingIndex = kBuilding.Index;
				end
			end
		end
	end);
	if m_ReactorBuildingIndex == -1 and GameInfo.Buildings["BUILDING_POWER_PLANT"] ~= nil then
		m_ReactorBuildingIndex = GameInfo.Buildings["BUILDING_POWER_PLANT"].Index;
	end
	return m_ReactorBuildingIndex;
end
function GetReactors(playerID)
	if Game.GetFalloutManager == nil then
		return nil;
	end
	local kFallout = Game.GetFalloutManager();
	if kFallout == nil or kFallout.GetReactorCount == nil then
		return nil;
	end
	local list, seen = {}, {};
	local count = kFallout:GetReactorCount() or 0;
	for i = 0, count do
		local ok, reactor = pcall(kFallout.GetReactorByIndex, kFallout, i);
		if ok and reactor ~= nil and reactor.CityID ~= nil then
			local key = tostring(reactor.Owner) .. ":" .. tostring(reactor.CityID);
			if not seen[key] and (playerID == nil or reactor.Owner == playerID) then
				seen[key] = true;
				table.insert(list, { Owner = reactor.Owner, CityID = reactor.CityID, Age = reactor.Age or 0 });
			end
		end
	end
	return list;
end
local function GetReactorAge(ownerID, cityID)
	local list = GetReactors(ownerID);
	if list == nil then
		return nil;
	end
	for _, reactor in ipairs(list) do
		if reactor.CityID == cityID then
			return reactor.Age;
		end
	end
	return nil;
end
function ResetReactor(ownerID, cityID)
	local pCity = GetCity(ownerID, cityID);
	local iBuilding = GetReactorBuildingIndex();
	if pCity == nil or iBuilding < 0 then
		return false;
	end
	local pBuildings = pCity:GetBuildings();
	if not pBuildings:HasBuilding(iBuilding) then
		return false;
	end
	local ageBefore = GetReactorAge(ownerID, cityID);
	local ok, err = pcall(function()
		pBuildings:RemoveBuilding(iBuilding);
		pCity:GetBuildQueue():CreateBuilding(iBuilding);
	end);
	if not pBuildings:HasBuilding(iBuilding) then
		pcall(function() pCity:GetBuildQueue():CreateBuilding(iBuilding); end);
	end
	if not ok then
		Log("ResetReactor error: " .. tostring(err));
	end
	local ageAfter = GetReactorAge(ownerID, cityID);
	local present = pBuildings:HasBuilding(iBuilding);
	Log("ResetReactor " .. tostring(pCity:GetName()) .. ": age " .. tostring(ageBefore) .. " -> " .. tostring(ageAfter) .. ", plant present: " .. tostring(present));
	return ok and present and (ageBefore == nil or ageAfter == nil or ageAfter < ageBefore);
end
function RecommissionReactors(playerID, minAge)
	local result = { Supported = true, Checked = 0, Reset = 0, Failed = 0 };
	local list = GetReactors(playerID);
	if list == nil then
		result.Supported = false;
		return result;
	end
	for _, reactor in ipairs(list) do
		result.Checked = result.Checked + 1;
		if reactor.Age >= (minAge or 1) then
			if ResetReactor(reactor.Owner, reactor.CityID) then
				result.Reset = result.Reset + 1;
			else
				result.Failed = result.Failed + 1;
			end
		end
	end
	return result;
end

-- // ----------------------------------------------------------------------------------------------
-- // Settings (saved with the game as player properties)
-- // ----------------------------------------------------------------------------------------------
function SetSetting(playerID, key, value)
	local pPlayer = Players[playerID];
	if pPlayer ~= nil then
		pPlayer:SetProperty(key, value);
	end
end
function SetValues(playerID, cityID)
	iPlayer = playerID
	iCity = cityID
end

-- // ----------------------------------------------------------------------------------------------
-- // Lua Events
-- // ----------------------------------------------------------------------------------------------
function Initialize()
	if Events ~= nil and Events.CitySelectionChanged ~= nil then
		Events.CitySelectionChanged.Add(SetValues)
	end
	if ( not ExposedMembers.MOD_CheatMenu) then ExposedMembers.MOD_CheatMenu = {}; end
	local api = ExposedMembers.MOD_CheatMenu;
	api.ChangeDiplomaticFavor	= ChangeDiplomaticFavor;
	api.ChangeGold				= ChangeGold;
	api.FreeCity				= FreeCity;
	api.ChangeGovPoints			= ChangeGovPoints;
	api.ChangeEraScore			= ChangeEraScore;
	api.ChangeEraScoreBack		= ChangeEraScoreBack;
	api.RevealAll				= RevealAll;
	api.OnDuplicate				= OnDuplicate;
	api.UnitFormCorps			= UnitFormCorps;
	api.UnitFormArmy			= UnitFormArmy;
	api.ChangeEnvoy				= ChangeEnvoy;
	api.ChangeCityLoyalty		= ChangeCityLoyalty;
	api.CompleteProduction		= CompleteProduction;
	api.CompleteAllResearch		= CompleteAllResearch;
	api.CompleteResearch		= CompleteResearch;
	api.CompleteAllCivic		= CompleteAllCivic;
	api.CompleteCivic			= CompleteCivic;
	api.ChangeFaith				= ChangeFaith;
	api.ChangePopulation		= ChangePopulation;
	api.UnitPromote				= UnitPromote;
	api.UnitMovementChange		= UnitMovementChange;
	api.UnitHealChange			= UnitHealChange;
	api.HealAllUnits			= HealAllUnits;
	api.UnitAddMovement			= UnitAddMovement;
	api.RestoreCityHealth		= RestoreCityHealth;
	api.RepairCity				= RepairCity;
	api.DestroyCityDirect		= DestroyCityDirect;
	api.DiploAction				= DiploAction;
	api.GetReactors				= GetReactors;
	api.ResetReactor			= ResetReactor;
	api.RecommissionReactors	= RecommissionReactors;
	api.SetSetting				= SetSetting;
	api.PromoteUnitMax			= PromoteUnitMax;
	api.PromoteAllMax			= PromoteAllMax;
	api.DeleteUnit				= DeleteUnit;
	api.TeleportUnit			= TeleportUnit;
	api.SpawnUnit				= SpawnUnit;
	api.TransferCityTo			= TransferCityTo;
	api.MakeFreeCity			= MakeFreeCity;
	api.PillageCity				= PillageCity;
	api.GetCityFoodBonus		= GetCityFoodBonus;
	api.SetCityFoodBonus		= SetCityFoodBonus;
	api.AllianceStep			= AllianceStep;
	api.AllianceState			= AllianceState;
	api.RemoveAlliance			= RemoveAlliance;
	api.MakeAlliance			= MakeAlliance;
	api.SetAlliancePermanent	= SetAlliancePermanent;
	api.DumpDiplomacyApi		= DumpDiplomacyApi;
	api.GetOpinionScore			= GetOpinionScore;
	api.SetRelationship			= SetRelationship;
	api.HoldRelationship		= HoldRelationship;
	api.ClearRelationship		= ClearRelationship;
	api.DumpDiplomacyData		= DumpDiplomacyData;
	api.GetOpinionBonus			= GetOpinionBonus;
	api.ChangeOpinionBonus		= ChangeOpinionBonus;
	api.AddOpinion				= AddOpinion;
	api.ReachRelationship		= ReachRelationship;
	api.GetCheatOpinionTotal	= GetCheatOpinionTotal;
	api.AddResource				= AddResource;
	api.AddResourceClass		= AddResourceClass;
	api.AdjustOpinion			= AdjustOpinion;
	api.UniteFriends			= UniteFriends;
	ExposedMembers.MOD_CheatMenu_Initialized = true;
	print( "Cheat Menu Initialization Started" );
end

Initialize();
