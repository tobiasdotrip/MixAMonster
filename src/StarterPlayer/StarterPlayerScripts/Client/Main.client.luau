--!strict
--[[
	Main.client.luau
	Point d'entree client unifie de MixAMonster :
	- Connecte les Remotes (NetProtocol.waitForRemotes) et charge l'etat initial (RF_GetState)
	- Calcule la piste dynamique atteignable (Guidance) et coordonne HUDController,
	  PortraitReveal (RevealOverlay), LabUI, InventoryDexUI, ShopPlotUI et WorldFXController
	- Gere les controles natifs mobiles conflictuels (TouchGui) uniquement pendant les modales
	  et les restaure systematiquement sur toutes les sorties
	- Unifie les interactions 3D (oeufs, creatures, socles, boutique, labo, balise, voisins)
	  et le HUD sans double requete ni double notification
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))
local Guidance = require(SharedFolder:WaitForChild("Guidance"))
local NetProtocol = require(SharedFolder:WaitForChild("NetProtocol"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))

local ClientFolder = script.Parent
local worldPrompt = require(ClientFolder:WaitForChild("WorldPrompt"))
local PortraitReveal = require(ClientFolder:WaitForChild("PortraitReveal"))
local HUDController = require(ClientFolder:WaitForChild("HUDController"))
local LabUI = require(ClientFolder:WaitForChild("LabUI"))
local InventoryDexUI = require(ClientFolder:WaitForChild("InventoryDexUI"))
local ShopPlotUI = require(ClientFolder:WaitForChild("ShopPlotUI"))
local WorldFXController = require(ClientFolder:WaitForChild("WorldFXController"))

----------------------------------------------------------------------
-- Connexion Remotes & generateur de requestId unique
----------------------------------------------------------------------

local remotes = NetProtocol.waitForRemotes(30)

local RF_GetState = NetProtocol.getRF(remotes, NetProtocol.RF.GetState)
local RF_HatchEgg = NetProtocol.getRF(remotes, NetProtocol.RF.HatchEgg)
local RF_LevelUp = NetProtocol.getRF(remotes, NetProtocol.RF.LevelUp)
local RF_PlaceEgg = NetProtocol.getRF(remotes, NetProtocol.RF.PlaceEgg)
local RF_BuyEgg = NetProtocol.getRF(remotes, NetProtocol.RF.BuyEgg)
local RF_PlaceCreature = NetProtocol.getRF(remotes, NetProtocol.RF.PlaceCreature)
local RF_MoveCreatureSlot = NetProtocol.getRF(remotes, NetProtocol.RF.MoveCreatureSlot)
local RF_ToggleLock = NetProtocol.getRF(remotes, NetProtocol.RF.ToggleLock)
local RF_PreviewFusion = NetProtocol.getRF(remotes, NetProtocol.RF.PreviewFusion)
local RF_FuseCreatures = NetProtocol.getRF(remotes, NetProtocol.RF.FuseCreatures)
local RF_BuyUpgrade = NetProtocol.getRF(remotes, NetProtocol.RF.BuyUpgrade)
local RF_ActivateWeatherBeacon = NetProtocol.getRF(remotes, NetProtocol.RF.ActivateWeatherBeacon)
local RF_InspectNeighborPlot = NetProtocol.getRF(remotes, NetProtocol.RF.InspectNeighborPlot)
local RF_UpdateSettings = NetProtocol.getRF(remotes, NetProtocol.RF.UpdateSettings)

local RE_StateDelta = NetProtocol.getRE(remotes, NetProtocol.RE.StateDelta)
local RE_Announcement = NetProtocol.getRE(remotes, NetProtocol.RE.Announcement)
local RE_OfflineReward = NetProtocol.getRE(remotes, NetProtocol.RE.OfflineReward)
local RE_ArcState = NetProtocol.getRE(remotes, NetProtocol.RE.ArcState)

local reqCounter = 0
local function nextRequestId(prefix: string): string
	reqCounter += 1
	return string.format("%s_%d_%d_%04x", prefix, LocalPlayer.UserId, reqCounter, math.random(0, 65535))
end

local ERROR_MESSAGES_FR: { [string]: string } = {
	ERR_INSUFFICIENT_COINS = "Pas assez de pièces !",
	ERR_EGG_BAR_FULL="Tes 5 cases sont pleines.",
	ERR_SLOT_TAKEN="Ce socle est occupé.",
	ERR_EGG_PLACED="Œuf déjà posé.",
	ERR_EGG_NOT_FOUND="Œuf introuvable.",
	ERR_EGG_NOT_READY = "Cet œuf est encore en cours d'incubation.",
	ERR_EGG_NOT_INCUBATING = "Pose cet œuf sur un socle libre.",
	ERR_PARENT_LOCKED = "Un parent est protégé en favori. Retire le cadenas dans le Sac.",
	ERR_CREATURE_LOCKED = "Cette créature est protégée en favori. Retire le cadenas dans le Sac.",
	ERR_SAME_PARENT = "Choisis deux créatures différentes pour fusionner.",
	ERR_STABILIZER_LOCKED = "Débloque d'abord le Stabilisateur (100 Dc) dans Terrain.",
	ERR_INVALID_STABILIZED_TRAIT = "Ce trait ne peut pas être stabilisé pour ces parents.",
	ERR_BUSY = "Action en cours, patiente un instant.",
	ERR_INTERNAL_ROLLBACK = "Incident technique : tes parents et ton solde ont été conservés.",
	ERR_CREATURE_NOT_FOUND = "Créature introuvable dans ta collection.",
	ERR_SLOT_LOCKED = "Cet emplacement n'est pas encore débloqué.",
	ERR_LEVEL_CHANGED="Ce niveau vient de changer.",
	ERR_MAX_LEVEL = "Niveau maximum déjà atteint.",
	ERR_ALREADY_OWNED = "Déjà débloqué.",
	ERR_UPGRADE_REQUIRED = "Débloque d'abord la technologie requise dans Terrain.",
	ERR_COOLDOWN = "La Balise Météo est encore en recharge.",
	ERR_NOT_OWNER = "Action impossible : ce terrain appartient à un voisin.",
	ERR_CONFIRMATION_REQUIRED = "Confirmation requise avant de fusionner.",
	ERR_PROFILE_NOT_LOADED = "Chargement du profil en cours, réessaie dans un instant.",
}

local function translateError(code: any): string
	local s = tostring(code or "ERREUR")
	return ERROR_MESSAGES_FR[s] or ("Action impossible (" .. s .. ")")
end

local function safeInvoke(rf: RemoteFunction, ...: any): { [string]: any }
	local args = table.pack(...)
	local ok, result = pcall(function()
		return rf:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		return { ok = false, code = "ERR_NETWORK", error = tostring(result) }
	end
	if type(result) == "table" then
		return result
	end
	return { ok = false, code = "ERR_INVALID_RESPONSE" }
end

local function parseBig(val: any): any
	if type(val) == "table" and val.limbs then
		return val
	elseif type(val) == "string" then
		return BigInt.tryParse(val) or BigInt.zero()
	elseif type(val) == "number" and val >= 0 then
		return BigInt.fromNumber(math.floor(val))
	end
	return BigInt.zero()
end

local function computeCreatureIncomeStr(creature: any, state: any): string
	if not creature or not state or not state.profile then
		return "0"
	end
	local ok, incBi = pcall(Genetics.computeCreatureIncomePerSec, creature, state.profile, {
		effectiveWeather = state.effectiveWeather or "clear",
		plotArcActive = state.myArcActive == true,
	})
	if ok and incBi then
		return BigInt.toString(incBi)
	end
	local sp = GameConfig.SPECIES[creature.speciesId]
	return if sp then sp.baseCoinsPerSec else "1"
end

----------------------------------------------------------------------
-- Etat client normalise
----------------------------------------------------------------------

local clientState: { [string]: any } = {
	carried={},
	profile = nil,
	coinsPerSec = "0",
	nextUpgradeCosts = {},
	effectiveWeather = "clear",
	globalWeather = "clear",
	globalWeatherRemaining = 0,
	localWeatherRemaining = 0,
	plotIndex = nil,
	homePlotIndex = nil,
	plotArcState = nil,
	myArcActive = false,
	neighbors = {},
	serverTime = os.time(),
	pinnedRecipeId = nil,
	guidance = nil,
	isVisitingNeighbor = false,
	visitingPlotIndex = nil,
}

local offlineShown = false
local lastArcToastKey = ""
local lastFocusedCreatureId: string? = nil
local lastFocusedAt = 0

local PLOT_CENTERS: { [number]: Vector3 } = {
	[1] = Vector3.new(0, 0, -96),
	[2] = Vector3.new(96, 0, 0),
	[3] = Vector3.new(0, 0, 96),
	[4] = Vector3.new(-96, 0, 0),
}

local function recomputeGuidance()
	if not clientState.profile then
		return
	end
	-- Si la recette epinglee a ete decouverte, la liberer
	if clientState.pinnedRecipeId then
		local discRec = clientState.profile.codex and clientState.profile.codex.discoveredRecipes
		if discRec and discRec[clientState.pinnedRecipeId] then
			clientState.pinnedRecipeId = nil
		end
	end
	clientState.guidance = Guidance.compute(clientState, clientState.pinnedRecipeId)
end

local function applyFullExportState(raw: { [string]: any })
	if type(raw) ~= "table" then
		return
	end
	local prof = if type(raw.profile) == "table" then raw.profile else raw
	clientState.profile = prof
	clientState.coinsPerSec = tostring(raw.incomePerSec or raw.coinsPerSec or "0")
	clientState.nextUpgradeCosts = raw.nextUpgradeCosts or {}
	clientState.effectiveWeather = tostring(raw.effectiveWeather or raw.weather or "clear")
	clientState.globalWeather = tostring(raw.globalWeather or clientState.effectiveWeather)
	clientState.globalWeatherRemaining = tonumber(raw.globalWeatherRemaining) or 0
	clientState.localWeatherRemaining = tonumber(raw.localWeatherRemaining) or 0
	if raw.plotIndex ~= nil then
		clientState.plotIndex = raw.plotIndex
		clientState.homePlotIndex = raw.plotIndex
	end
	clientState.plotArcState = raw.plotArcState
	clientState.myArcActive = (raw.plotArcState ~= nil and raw.plotArcState.active == true)
	clientState.neighbors = raw.neighbors or {}
	clientState.serverTime = tonumber(raw.serverTime) or os.time()
	recomputeGuidance()
end

----------------------------------------------------------------------
-- Creation de la ScreenGui & gestion des controles tactiles en modale
----------------------------------------------------------------------

local oldGui = PlayerGui:FindFirstChild("MixAMonsterHUD")
if oldGui then
	oldGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MixAMonsterHUD"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
screenGui.Parent = PlayerGui

local worldFX = WorldFXController.new()

local hud: any
local labUI: any
local dexUI: any
local shopUI: any
local revealOverlay: any

local function isAnyModalOpen(): boolean
	return (labUI ~= nil and labUI:isOpen())
		or (dexUI ~= nil and dexUI:isOpen())
		or (shopUI ~= nil and shopUI:isOpen())
		or (revealOverlay ~= nil and revealOverlay:isOpen())
		or (hud ~= nil and typeof(hud.isPopoverOpen) == "function" and hud:isPopoverOpen())
end

local function syncNativeTouchControls()
	local anyOpen = isAnyModalOpen()
	worldPrompt.Enabled = not anyOpen
	if hud and typeof(hud.setHudVisibleForModal) == "function" then
		hud:setHudVisibleForModal(anyOpen)
	end
	local touchGui = PlayerGui:FindFirstChild("TouchGui")
	if touchGui and touchGui:IsA("ScreenGui") then
		touchGui.Enabled = not anyOpen
	end
	if not (dexUI ~= nil and dexUI:isOpen()) then
		worldFX:setConductorPreview(nil)
	end
end

PlayerGui.ChildAdded:Connect(function(child)
	if child.Name == "TouchGui" and child:IsA("ScreenGui") then
		child.Enabled = not isAnyModalOpen()
	end
end)

LocalPlayer.CharacterAdded:Connect(function()
	task.defer(syncNativeTouchControls)
end)

local function refreshAllUI(forceShopRefresh: boolean?)
	if not clientState.profile then
		return
	end
	worldFX:syncCarried(clientState)
	recomputeGuidance()
	revealOverlay:updateEggAction()
	hud:update(clientState)
	worldFX:applyState(clientState)
	labUI:updateState(clientState)
	dexUI:updateState(clientState)
	shopUI:updateState(clientState, forceShopRefresh)
end

local function closeAllModals(except: string?)
	if except ~= "lab" and labUI and labUI:isOpen() then
		labUI:close()
	end
	if except ~= "dex" and dexUI and dexUI:isOpen() then
		dexUI:close()
	end
	if except ~= "shop" and shopUI and shopUI:isOpen() then
		shopUI:close()
	end
	if except ~= "reveal" and revealOverlay and revealOverlay:isOpen() then
		revealOverlay:close()
	end
	if hud then
		if typeof(hud.closeAllPopovers) == "function" then
			hud:closeAllPopovers()
		else
			hud:closeSettings()
		end
	end
	syncNativeTouchControls()
end

local function refreshStateFromServer()
	local resp = safeInvoke(RF_GetState)
	if resp.ok and resp.data then
		applyFullExportState(resp.data)
		refreshAllUI(true)
		if resp.data.offlineReward and not offlineShown then
			offlineShown = true
			hud:showOfflineReward(resp.data.offlineReward)
		end
	end
end

----------------------------------------------------------------------
-- Actions client -> serveur (verrous anti-double-requete)
----------------------------------------------------------------------

local hatchActionBusy = false
local buyActionBusy = false
local lockActionBusy = false
local placeActionBusy = false

local function openBag()
	closeAllModals("dex")
	dexUI:open(clientState, "inventory")
	syncNativeTouchControls()
end

local function enterLab()
	closeAllModals("lab")
	labUI:open(clientState, clientState.carried[1], clientState.carried[2])
	syncNativeTouchControls()
end

local function goToLab()
	local world = Workspace:FindFirstChild("MixAMonsterWorld")
	local console = world and world:FindFirstChild("LabConsole", true)
	local char = LocalPlayer.Character
	if not console or not console:IsA("BasePart") or not char or not char.PrimaryPart then
		return
	end
	closeAllModals(nil)
	if (console.Position - char.PrimaryPart.Position).Magnitude <= 12 then
		enterLab()
		return
	end
	worldFX:_releaseArrivalCamera()
	local point = console.Position + Vector3.new(0, 3, 9)
	char:PivotTo(CFrame.lookAt(point, Vector3.new(console.Position.X, point.Y, console.Position.Z)))
	worldFX.arrivalCamCFrame = CFrame.lookAt(point + Vector3.new(0, 5.5, 13), console.Position + Vector3.yAxis * 1.1)
	worldFX.arrivalCamActive = true
end

local function chooseParents()
	if #clientState.carried == 0 then
		openBag()
	else
		goToLab()
	end
end

local function carry(id: string)
	local carried = clientState.carried
	local idx = table.find(carried, id)
	if idx then
		table.remove(carried, idx)
	elseif #carried < 2 then
		table.insert(carried, id)
	else
		hud:showToast("Repose un monstre d’abord.", Color3.fromHex("F4B83A"))
		return
	end
	closeAllModals(nil)
	hud.eggBar.selected = nil
	worldFX:_releaseArrivalCamera()
	refreshAllUI(false)
end

local function buyLevel(id: string, level: number)
	if buyActionBusy then
		return
	end
	buyActionBusy = true
	local resp = safeInvoke(RF_LevelUp, id, level)
	buyActionBusy = false
	if resp.ok and resp.data then
		applyFullExportState(resp.data.state)
		refreshAllUI(false)
		worldFX:playCreatureReact(id)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("D94E4E"))
	end
end

local function buildDuplicateHelperInfo(creature: any): (string?, string?, (() -> ())?)
	local profile = clientState.profile
	if not profile or not creature then
		return nil, nil, nil
	end
	-- 1. Verifier si une recette inconnue est desormais prete avec cette creature
	local discRec = (profile.codex and profile.codex.discoveredRecipes) or {}
	for _, recId in ipairs(GameConfig.RECIPE_ORDER) do
		local rec = GameConfig.RECIPES[recId]
		if rec and not discRec[recId] then
			local partnerSpecies: string? = nil
			if rec.parentA == creature.speciesId then
				partnerSpecies = rec.parentB
			elseif rec.parentB == creature.speciesId then
				partnerSpecies = rec.parentA
			end
			if partnerSpecies then
				for _, other in ipairs(profile.creatures or {}) do
					if other.id ~= creature.id and other.speciesId == partnerSpecies and other.locked ~= true then
						local pSp = GameConfig.SPECIES[partnerSpecies]
						local partnerName = if pSp then pSp.nameFr else partnerSpecies
						return "Recette prête avec " .. partnerName,
							"Choisir les parents",
							function()
								chooseParents()
							end
					end
				end
			end
		end
	end

	-- 2. Sinon comparer avec le moins rentable sur le terrain si terrain plein
	if creature.slotIndex == nil then
		local newIncBi = parseBig(computeCreatureIncomeStr(creature, clientState))
		local worst: any = nil
		local worstIncBi: any = nil
		for _, other in ipairs(profile.creatures or {}) do
			if other.slotIndex ~= nil then
				local incBi = parseBig(computeCreatureIncomeStr(other, clientState))
				if not worstIncBi or BigInt.lt(incBi, worstIncBi) then
					worst = other
					worstIncBi = incBi
				end
			end
		end
		if worst and worstIncBi then
			local wSp = GameConfig.SPECIES[worst.speciesId]
			local wName = if wSp then wSp.nameFr else worst.speciesId
			local cmp = if BigInt.gt(newIncBi, worstIncBi) then "Meilleur que " else "Face à "
			local info = string.format(
				"%s%s (#%d · +%s/s)",
				cmp,
				wName,
				tonumber(worst.slotIndex) or 1,
				BigInt.formatCompactFloor(worstIncBi)
			)
			return info, "Gérer la place", function()
				closeAllModals("dex")
				dexUI:open(clientState, "inventory", { focusCreatureId = creature.id })
			end
		end
	end

	return nil, nil, nil
end

local function doHatchEgg(eggInstanceId: string)
	if hatchActionBusy then
		return
	end
	hatchActionBusy = true

	local eggIdBefore = "egg_meadow"
	if clientState.profile and clientState.profile.pendingEggs then
		for _, e in ipairs(clientState.profile.pendingEggs) do
			if e.eggInstanceId == eggInstanceId then
				eggIdBefore = tostring(e.eggId or "egg_meadow")
				break
			end
		end
	end

	local resp = safeInvoke(RF_HatchEgg, eggInstanceId, nextRequestId("hatch"))
	hatchActionBusy = false

	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(true)
		local cr = resp.data.creature
		if cr then
			if clientState.plotIndex then
				worldFX:playHatchCelebration(clientState.plotIndex, cr.slotIndex)
			end
			local crIncStr = computeCreatureIncomeStr(cr, clientState)
			local isNew = resp.data.isNewSpecies == true
			local compareInfo, dupActionLabel, dupActionCb = nil, nil, nil
			if not isNew then
				compareInfo, dupActionLabel, dupActionCb = buildDuplicateHelperInfo(cr)
			end

			local g = clientState.guidance
			local nextHint = if g then g.sparkleHint else nil
			local trackEgg = g and (g.actionType == "hatch" or g.actionType == "wait_egg")
			local nextActLabel = dupActionLabel
			local nextActCb = dupActionCb
			if g and g.actionType == "fuse" and g.actionPayload then
				nextHint = g.sparkleHint or "Tes deux monstres sont prêts à fusionner !"
				nextActLabel = "Choisir les parents"
				nextActCb = function()
					chooseParents()
				end
			elseif trackEgg then
				nextActLabel = nil
				nextActCb = function()
					local current = clientState.guidance
					if current and current.actionType == "hatch" then
						doHatchEgg(current.actionPayload.eggInstanceId)
					end
				end
			end

			closeAllModals("reveal")
			revealOverlay:showHatch({
				creature = cr,
				eggId = eggIdBefore,
				isNewSpecies = isNew,
				placementStatus = tostring(resp.data.placementStatus or "PLACED_ON_PLOT"),
				creatureIncomePerSec = crIncStr,
				settings = if clientState.profile then clientState.profile.settings else {},
				nextHintText = nextHint,
				nextActionLabel = nextActLabel,
				onNextAction = nextActCb,
				eggState = if trackEgg then clientState else nil,
				compareSlotInfo = compareInfo,
			})
			syncNativeTouchControls()
		end
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

-- Unifie les etats vide / en incubation / pret sans ouvrir la boutique par surprise pendant une incubation !
local function doQuickHatch()
	local profile = clientState.profile
	if not profile then
		return
	end
	local nowSec = tonumber(clientState.serverTime) or os.time()
	local eggs = profile.pendingEggs or {}

	-- 1. Etat PRET -> eclore immediatement
	for _, egg in ipairs(eggs) do
		if egg.slotIndex ~= nil and (tonumber(egg.readyAt) or 0) <= nowSec then
			doHatchEgg(egg.eggInstanceId)
			return
		end
	end

	-- 2. Etat EN INCUBATION -> laisser le joueur sur le terrain !
	for _, egg in ipairs(eggs) do
		if egg.slotIndex ~= nil then
			local rem = math.max(1, (tonumber(egg.readyAt) or nowSec) - nowSec)
			hud:showToast("Œuf en cours : encore " .. tostring(rem) .. " s", Color3.fromHex("#F4B83A"))
			-- Fait reagir le premier compagnon place pour rendre l'attente vivante
			for _, cr in ipairs(profile.creatures or {}) do
				if cr.slotIndex ~= nil then
					worldFX:playCreatureReact(cr.id)
					break
				end
			end
			return
		end
	end

	-- 3. Etat VIDE -> ouvrir la boutique sur l'onglet Oeufs
	closeAllModals("shop")
	shopUI:open(clientState, "eggs")
	syncNativeTouchControls()
end

local function placeEgg(id: string, slot: number)
	if buyActionBusy or isAnyModalOpen() then
		return
	end
	buyActionBusy = true
	local resp = safeInvoke(RF_PlaceEgg, id, slot)
	buyActionBusy = false
	if resp.ok and resp.data and resp.data.state then
		applyFullExportState(resp.data.state)
		refreshAllUI(true)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("D94E4E"))
	end
end

local function doBuyEgg(eggId: string)
	if buyActionBusy then
		return
	end
	buyActionBusy = true
	local resp = safeInvoke(RF_BuyEgg, eggId, nextRequestId("egg"))
	buyActionBusy = false
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		shopUI:close()
		refreshAllUI(true)
		if resp.data.egg and resp.data.egg.quickSlot then
			hud.eggBar:select(resp.data.egg.quickSlot)
		end
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function doBuyUpgrade(upgradeId: string)
	if buyActionBusy then
		return
	end
	buyActionBusy = true
	local resp = safeInvoke(RF_BuyUpgrade, upgradeId, nextRequestId("upg"))
	buyActionBusy = false
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(true)
		hud:showToast("Amélioration débloquée", Color3.fromHex("#2CC9F0"))
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function doActivateBeacon(weatherType: string)
	if buyActionBusy then
		return
	end
	buyActionBusy = true
	local resp = safeInvoke(RF_ActivateWeatherBeacon, weatherType, nextRequestId("beacon"))
	buyActionBusy = false
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(true)
		local wDef = GameConfig.WEATHER[weatherType]
		hud:showToast(
			"Balise activée : " .. (if wDef then wDef.nameFr else weatherType),
			Color3.fromHex(if wDef then wDef.colorHex else "#2CC9F0")
		)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function doToggleLock(creatureId: string)
	if lockActionBusy then
		return
	end
	lockActionBusy = true
	local resp = safeInvoke(RF_ToggleLock, creatureId)
	lockActionBusy = false
	if resp.ok and resp.data then
		local newLocked = resp.data.locked == true
		if clientState.profile and clientState.profile.creatures then
			for _, cr in ipairs(clientState.profile.creatures) do
				if cr.id == creatureId then
					cr.locked = newLocked
					break
				end
			end
		end
		refreshAllUI(false)
		if revealOverlay then
			revealOverlay:updateCreatureLock(creatureId, newLocked)
		end

	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function doPlaceCreature(creatureId: string, slotIndex: number?)
	if placeActionBusy then
		return
	end
	placeActionBusy = true
	local resp = safeInvoke(RF_PlaceCreature, creatureId, slotIndex)
	placeActionBusy = false
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(false)
		if revealOverlay then
			revealOverlay:updateCreaturePlaced(creatureId, resp.data.slotIndex ~= nil)
		end
		hud:showToast(
			if resp.data.slotIndex then ("Placé sur le socle #" .. tostring(resp.data.slotIndex)) else "Rangé dans le sac",
			Color3.fromHex("#3D9E5A")
		)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function doMoveCreatureSlot(creatureId: string, targetSlot: number)
	if placeActionBusy then
		return
	end
	placeActionBusy = true
	local resp = safeInvoke(RF_MoveCreatureSlot, creatureId, targetSlot)
	placeActionBusy = false
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(false)
		hud:showToast("Déplacé vers le socle #" .. tostring(targetSlot), Color3.fromHex("#2CC9F0"))
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function doPlaceOnFirstFreeSlot(creatureId: string)
	local profile = clientState.profile
	if not profile then
		return
	end
	local maxSlots = (profile.upgrades and profile.upgrades.plotSlots) or 4
	for s=1,maxSlots do
		if GameConfig.slotFree(profile,s) then
			doPlaceCreature(creatureId, s)
			return
		end
	end
	hud:showToast("Terrain plein : choisis une place dans le Sac.", Color3.fromHex("#F4B83A"))
	closeAllModals("dex")
	dexUI:open(clientState, "inventory", { focusCreatureId = creatureId })
	syncNativeTouchControls()
end

local function reapplyReducedMotionOnWorldCreatures(reduced: boolean)
	local world = Workspace:FindFirstChild("MixAMonsterWorld")
	if not world or not clientState.profile then
		return
	end
	local mutMap: { [string]: { string } } = {}
	for _, cr in ipairs(clientState.profile.creatures or {}) do
		mutMap[cr.id] = cr.mutations or {}
	end
	for _, plotIdx in ipairs({ 1, 2, 3, 4 }) do
		local pf = world:FindFirstChild("Plot_" .. tostring(plotIdx))
		local placed = if pf then pf:FindFirstChild("PlacedCreatures") else nil
		if placed then
			for _, mdl in ipairs(placed:GetChildren()) do
				if mdl:IsA("Model") then
					local cid = tostring(mdl:GetAttribute("CreatureId") or mdl.Name)
					local muts = mutMap[cid]
					if muts and #muts > 0 then
						pcall(CreatureVisuals.applyMutationsVisual, mdl, muts, reduced)
					end
				end
			end
		end
	end
end

local function doUpdateSetting(key: string, value: boolean)
	local patch: { [string]: boolean } = {}
	patch[key] = value
	local resp = safeInvoke(RF_UpdateSettings, patch)
	if resp.ok and resp.data and resp.data.settings and clientState.profile then
		clientState.profile.settings = resp.data.settings
		refreshAllUI(false)
		if key == "reducedMotion" then
			reapplyReducedMotionOnWorldCreatures(value)
		end
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#D94E4E"))
	end
end

local function visitPlot(plotIndex: number, _targetUserId: number?)
	local world = Workspace:FindFirstChild("MixAMonsterWorld")
	local pf = if world then world:FindFirstChild("Plot_" .. tostring(plotIndex)) else nil
	local spawnPt = if pf then pf:FindFirstChild("PlotSpawnPoint") else nil
	local char = LocalPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if spawnPt and spawnPt:IsA("BasePart") and hrp and hrp:IsA("BasePart") then
		hrp.CFrame = spawnPt.CFrame + Vector3.new(0, 3.8, 0)
		local isHome = (clientState.homePlotIndex ~= nil and plotIndex == clientState.homePlotIndex)
		clientState.isVisitingNeighbor = not isHome
		clientState.visitingPlotIndex = if isHome then nil else plotIndex
		closeAllModals(nil)
		refreshAllUI(false)
		if isHome then
			worldFX:focusPlotArrival()
			hud:showToast("Retour sur ton terrain", Color3.fromHex("#3D9E5A"))
		else
			hud:showToast("Visite du terrain #" .. tostring(plotIndex), Color3.fromHex("#2CC9F0"))
		end
	end
end

local function doReturnHome()
	if clientState.homePlotIndex then
		visitPlot(clientState.homePlotIndex, LocalPlayer.UserId)
	end
end

local function executeGuidanceAction(act: any)
	if type(act) ~= "table" then
		doQuickHatch()
		return
	end
	local aType = tostring(act.actionType or "")
	local payload = act.actionPayload or {}

	if aType=="select_egg" then
		hud.eggBar:select(payload.quickSlot)
	elseif aType == "hatch" then
		if type(payload.eggInstanceId) == "string" and #payload.eggInstanceId > 0 then
			doHatchEgg(payload.eggInstanceId)
		else
			doQuickHatch()
		end
	elseif aType == "wait_egg" then
		-- Laisse volontairement le joueur sur le terrain !
		local rem = tonumber(act.waitRemainingSec) or 1
		hud:showToast("Œuf en cours : encore " .. tostring(rem) .. " s", Color3.fromHex("#F4B83A"))
		if clientState.profile then
			for _, cr in ipairs(clientState.profile.creatures or {}) do
				if cr.slotIndex ~= nil then
					worldFX:playCreatureReact(cr.id)
					break
				end
			end
		end
	elseif aType == "fuse" then
		chooseParents()
	elseif aType == "buy_egg" then
		doBuyEgg(tostring(payload.eggId or "egg_meadow"))
	elseif aType == "open_shop" then
		closeAllModals("shop")
		shopUI:open(clientState, tostring(payload.tab or "eggs"), {
			selectEggId = payload.selectEggId,
		})
		syncNativeTouchControls()
	elseif aType == "place_creature" then
		if type(payload.creatureId) == "string" then
			doPlaceCreature(payload.creatureId, tonumber(payload.slotIndex) or 1)
		else
			closeAllModals("dex")
			dexUI:open(clientState, "inventory")
			syncNativeTouchControls()
		end
	elseif aType == "open_inventory" then
		closeAllModals("dex")
		dexUI:open(clientState, "inventory", {
			focusCreatureId = payload.focusCreatureId,
		})
		syncNativeTouchControls()
	elseif aType == "open_weather" then
		closeAllModals("shop")
		shopUI:open(clientState, "weather")
		syncNativeTouchControls()
	else
		closeAllModals("dex")
		dexUI:open(clientState, "codex")
		syncNativeTouchControls()
	end
end

local function doPrimaryAction()
	if hud.eggBar.selected then
		openBag()
		return
	end
	if #clientState.carried > 0 then
		goToLab()
		return
	end
	recomputeGuidance()
	executeGuidanceAction(clientState.guidance)
end

----------------------------------------------------------------------
-- Instanciation des 5 controleurs UI
----------------------------------------------------------------------

revealOverlay = PortraitReveal.newRevealOverlay(screenGui, {
	onPlaceCreature = function(creatureId: string)
		doPlaceOnFirstFreeSlot(creatureId)
	end,
	onToggleLock = doToggleLock,
	onOpenInventory = function(focusCreatureId: string?)
		closeAllModals("dex")
		dexUI:open(clientState, "inventory", { focusCreatureId = focusCreatureId })
		syncNativeTouchControls()
	end,
	onOpenLab=chooseParents,
	onContinue = function()
		-- Rend toujours la main directement sur le terrain !
		closeAllModals(nil)
		syncNativeTouchControls()
	end,
	onModalVisibilityChanged = function(_isOpen: boolean)
		syncNativeTouchControls()
	end,
})

hud = HUDController.new(screenGui, {
	onPrimaryAction = doPrimaryAction,
	onQuickHatch = doQuickHatch,
	onPlaceEgg=placeEgg,
	onHatchEgg=doHatchEgg,
	onSelectEgg=function(id)
		if id then
			if clientState.isVisitingNeighbor then
				doReturnHome()
			end
			worldFX:focusPlotArrival()
		end
		hud:update(clientState)
	end,
	onOpenLab=goToLab,
	onOpenInventoryDex = function(tabName: string?)
		closeAllModals("dex")
		dexUI:open(clientState, tabName or "inventory")
		syncNativeTouchControls()
	end,
	onOpenShop = function(tabName: string?)
		closeAllModals("shop")
		shopUI:open(clientState, tabName or "eggs")
		syncNativeTouchControls()
	end,
	onOpenWeather = function()
		closeAllModals("shop")
		shopUI:open(clientState, "weather")
		syncNativeTouchControls()
	end,
	onUpdateSetting = doUpdateSetting,
	onReturnHome = doReturnHome,
	onModalVisibilityChanged = function(_isOpen: boolean)
		syncNativeTouchControls()
	end,
})


labUI = LabUI.new(screenGui, {
	onPreviewFusion = function(idA: string, idB: string, stabilizedTrait: string?)
		return safeInvoke(RF_PreviewFusion, idA, idB, stabilizedTrait)
	end,
	onFuseCreatures = function(idA: string, idB: string, stabilizedTrait: string?)
		local resp = safeInvoke(RF_FuseCreatures, idA, idB, stabilizedTrait, true, nextRequestId("fuse"))
		if resp.ok and resp.data and resp.data.state then
			applyFullExportState(resp.data.state)
			refreshAllUI(true)
		end
		return resp
	end,
	onFusionCompleted = function(resp: any, parentASnapshot: any, parentBSnapshot: any)
		local cr = resp and resp.data and resp.data.creature
		if not cr then
			syncNativeTouchControls()
			return
		end
		if clientState.plotIndex then
			worldFX:playHatchCelebration(clientState.plotIndex, cr.slotIndex)
		end

		local crIncStr = computeCreatureIncomeStr(cr, clientState)

		-- Calcul des traits herites des parents pour le transfert visuel dans la revelation
		local inherited: { string } = {}
		local parentMutSet: { [string]: boolean } = {}
		if parentASnapshot and parentASnapshot.mutations then
			for _, m in ipairs(parentASnapshot.mutations) do
				parentMutSet[m] = true
			end
		end
		if parentBSnapshot and parentBSnapshot.mutations then
			for _, m in ipairs(parentBSnapshot.mutations) do
				parentMutSet[m] = true
			end
		end
		for _, m in ipairs(cr.mutations or {}) do
			if parentMutSet[m] then
				table.insert(inherited, m)
			end
		end

		recomputeGuidance()
		local g = clientState.guidance
		local nextHint = if g then g.sparkleHint else nil
		local nextActLabel: string? = nil
		local nextActCb: (() -> ())? = nil
		if g and g.actionType == "open_shop" and g.actionPayload then
			nextActLabel = "Voir les œufs"
			nextActCb = function()
				closeAllModals("shop")
				shopUI:open(clientState, "eggs", { selectEggId = g.actionPayload.selectEggId })
				syncNativeTouchControls()
			end
		elseif g and g.actionType == "fuse" and g.actionPayload then
			nextActLabel = "Choisir les parents"
			nextActCb = function()
				chooseParents()
			end
		end

		closeAllModals("reveal")
		revealOverlay:showFusion({
			creature = cr,
			parentA = parentASnapshot,
			parentB = parentBSnapshot,
			inheritedMutations = inherited,
			isNewSpecies = resp.data.isNewSpecies == true,
			isNewRecipe = resp.data.isNewRecipe == true,
			placementStatus = tostring(resp.data.placementStatus or "PLACED_ON_PLOT"),
			creatureIncomePerSec = crIncStr,
			settings = if clientState.profile then clientState.profile.settings else {},
			nextHintText = nextHint,
			nextActionLabel = nextActLabel,
			onNextAction = nextActCb,
		})
		syncNativeTouchControls()
	end,
	onToggleLock = doToggleLock,
	onPlaceCreature = doPlaceOnFirstFreeSlot,
	onToast = function(msg: string, col: Color3?)
		hud:showToast(msg, col)
	end,
	onModalVisibilityChanged = function(_isOpen: boolean)
		syncNativeTouchControls()
	end,
	onClosed = function()
		syncNativeTouchControls()
	end,
})

dexUI = InventoryDexUI.new(screenGui, {
	onToggleLock = doToggleLock,
	onPlaceCreature = doPlaceCreature,
	onMoveCreatureSlot = doMoveCreatureSlot,
	onSendToLab=carry,
	onLevelUp=buyLevel,
	onSelectConductorPreview = function(creatureId: string?)
		if not creatureId or not clientState.profile then
			worldFX:setConductorPreview(nil)
			return
		end
		local slotIdx: number? = nil
		for _, cr in ipairs(clientState.profile.creatures or {}) do
			if cr.id == creatureId then
				slotIdx = cr.slotIndex
				break
			end
		end
		worldFX:setConductorPreview(creatureId, slotIdx)
	end,
	onPinRecipe = function(recipeId: string?)
		if clientState.pinnedRecipeId == recipeId then
			clientState.pinnedRecipeId = nil
			hud:showToast("Piste épinglée retirée", Color3.fromHex("#94A3B8"))
		else
			clientState.pinnedRecipeId = recipeId
			hud:showToast("Recette épinglée en piste", Color3.fromHex("#F4B83A"))
		end
		refreshAllUI(false)
	end,
	onFollowCodexAction = function(actionSpec: any)
		if type(actionSpec) ~= "table" then
			return
		end
		if actionSpec.recipeId and not actionSpec.actionType then
			local recAct = Guidance.getRecipeAction(clientState, tostring(actionSpec.recipeId))
			if recAct then
				executeGuidanceAction(recAct)
			end
			return
		end
		if actionSpec.actionType == "open_shop" then
			closeAllModals("shop")
			shopUI:open(clientState, "eggs", { selectEggId = actionSpec.eggId })
			syncNativeTouchControls()
		elseif actionSpec.actionType == "fuse" or actionSpec.actionType == "open_lab" then
			chooseParents()
		elseif actionSpec.actionType == "open_inventory" then
			dexUI:open(clientState, "inventory", { focusCreatureId = actionSpec.focusCreatureId })
		else
			executeGuidanceAction(actionSpec)
		end
	end,
	onInspectNeighbor = function(targetUserId: number)
		return safeInvoke(RF_InspectNeighborPlot, targetUserId)
	end,
	onVisitPlot = visitPlot,
	onReturnHome = doReturnHome,
	onAdmireCreature = function(creatureId: string?, plotIndex: number?)
		worldFX:playAdmireSparkles(creatureId, plotIndex)
	end,
	onToast = function(msg: string, col: Color3?)
		hud:showToast(msg, col)
	end,
	onModalVisibilityChanged = function(_isOpen: boolean)
		syncNativeTouchControls()
	end,
	onClosed = function()
		worldFX:setConductorPreview(nil)
		syncNativeTouchControls()
	end,
})

shopUI = ShopPlotUI.new(screenGui, {
	onBuyEgg = doBuyEgg,
	onBuyUpgrade = doBuyUpgrade,
	onActivateBeacon = doActivateBeacon,
	onToast = function(msg: string, col: Color3?)
		hud:showToast(msg, col)
	end,
	onModalVisibilityChanged = function(_isOpen: boolean)
		syncNativeTouchControls()
	end,
	onClosed = function()
		syncNativeTouchControls()
	end,
})

-- Note V3 : Échap est laissé intégralement au menu système Roblox (fermeture via × et boutons dédiés).

----------------------------------------------------------------------
-- Connexion des RemoteEvents serveur -> client
----------------------------------------------------------------------

RE_StateDelta.OnClientEvent:Connect(function(delta: any)
	if type(delta) ~= "table" or not clientState.profile then
		return
	end
	if delta.serverTime then
		clientState.serverTime = delta.serverTime
	end
	if delta.coins then
		clientState.profile.coins = delta.coins
	end
	if delta.totalEarned then
		clientState.profile.totalEarned = delta.totalEarned
	end
	if delta.incomePerSec then
		clientState.coinsPerSec = delta.incomePerSec
	end
	if delta.weather then
		clientState.effectiveWeather = delta.weather
	end
	if delta.globalWeather then
		clientState.globalWeather = delta.globalWeather
	end
	if delta.globalWeatherRemaining ~= nil then
		clientState.globalWeatherRemaining = delta.globalWeatherRemaining
	end
	if delta.localWeatherRemaining ~= nil then
		clientState.localWeatherRemaining = delta.localWeatherRemaining
	end
	if delta.weatherBeaconCooldownUntil ~= nil then
		clientState.profile.weatherBeaconCooldownUntil = delta.weatherBeaconCooldownUntil
	end
	if delta.plotIndex ~= nil then
		clientState.plotIndex = delta.plotIndex
		clientState.homePlotIndex = delta.plotIndex
	end
	if delta.arcActive ~= nil then
		clientState.myArcActive = delta.arcActive == true
	end
	if delta.incubatorInZone ~= nil then
		clientState.plotArcState = clientState.plotArcState or {}
		clientState.plotArcState.incubatorInZone = delta.incubatorInZone == true
	end
	if type(delta.neighbors) == "table" then
		clientState.neighbors = delta.neighbors
	end

	worldFX:syncCarried(clientState)
	recomputeGuidance()
	revealOverlay:updateEggAction()
	hud:update(clientState)
	worldFX:applyState(clientState)
	if shopUI:isOpen() then
		shopUI:updateState(clientState, false)
	end
	if dexUI:isOpen() then
		dexUI:updateState(clientState)
	end
	if labUI:isOpen() then
		labUI:updateState(clientState)
	end
end)

RE_Announcement.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	-- Evite les doubles notifications locales (le joueur voit deja son RevealOverlay)
	if tonumber(payload.userId) == LocalPlayer.UserId then
		return
	end
	local text = tostring(payload.text or "")
	if text ~= "" then
		hud:showToast(text, Color3.fromHex("#A66BFF"), true)
	end
end)

RE_OfflineReward.OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" and not offlineShown then
		offlineShown = true
		hud:showOfflineReward(payload)
	end
end)

RE_ArcState.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	worldFX:onArcState(payload)
	if clientState.plotIndex ~= nil and tonumber(payload.plotId) == tonumber(clientState.plotIndex) then
		local nowActive = payload.active == true
		local inZone = payload.incubatorInZone == true
		clientState.plotArcState = payload
		clientState.myArcActive = nowActive
		local key = tostring(nowActive) .. ":" .. tostring(inZone)
		if nowActive and key ~= lastArcToastKey then
			if inZone then
				local bonusPct = tonumber(payload.bonusElectricPct) or 35
				hud:showToast(
					string.format("⚡ Œuf chargé : Électrique +%d %%", bonusPct),
					Color3.fromHex("#FFE14D")
				)
			else
				hud:showToast(
					"⚡ Paire conductrice reliée : pose un œuf à côté",
					Color3.fromHex("#2CC9F0")
				)
			end
		end
		lastArcToastKey = key
		recomputeGuidance()
		hud:update(clientState)
		if shopUI:isOpen() then
			shopUI:updateState(clientState, false)
		end
	end
end)

----------------------------------------------------------------------
-- Interactions dans le monde 3D (ClickDetectors + ProximityPrompts)
----------------------------------------------------------------------

local function findOwnerUserIdForInstance(inst: Instance): number
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local ownerAttr = cur:GetAttribute("OwnerUserId")
		if type(ownerAttr) == "number" and ownerAttr ~= 0 then
			return ownerAttr
		end
		cur = cur.Parent
	end
	return 0
end

local function findAttributeUpwards(inst: Instance, attrName: string): any
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local v = cur:GetAttribute(attrName)
		if v ~= nil then
			return v
		end
		cur = cur.Parent
	end
	return nil
end

local function handleWorldAction(target: Instance)
	-- Empeche tout clic 3D a travers une fenetre ouverte
	if isAnyModalOpen() then
		return
	end

	local action = target:GetAttribute("WorldAction")
	if type(action) ~= "string" then
		return
	end

	if action == "OpenShop" then
		closeAllModals("shop")
		shopUI:open(clientState, "eggs")
		syncNativeTouchControls()
	elseif action == "OpenLab" then
		enterLab()
	elseif action == "OpenWeather" then
		closeAllModals("shop")
		shopUI:open(clientState, "weather")
		syncNativeTouchControls()
	elseif action == "HatchEgg" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
			syncNativeTouchControls()
			return
		end
		local eggInstId = findAttributeUpwards(target, "EggInstanceId")
		if type(eggInstId) == "string" and #eggInstId > 0 then
			-- Verifier si l'oeuf est pret avant d'appeler RF_HatchEgg (evite erreur inutile si en cours)
			local nowSec = tonumber(clientState.serverTime) or os.time()
			local matchedEgg: any = nil
			if clientState.profile and clientState.profile.pendingEggs then
				for _, e in ipairs(clientState.profile.pendingEggs) do
					if e.eggInstanceId == eggInstId then
						matchedEgg = e
						break
					end
				end
			end
			if matchedEgg and matchedEgg.slotIndex ~= nil and (tonumber(matchedEgg.readyAt) or 0) > nowSec then
				local rem = math.max(1, (tonumber(matchedEgg.readyAt) or nowSec) - nowSec)
				hud:showToast("Œuf en cours : encore " .. tostring(rem) .. " s", Color3.fromHex("#F4B83A"))
				return
			end
			doHatchEgg(eggInstId)
		else
			doQuickHatch()
		end
	elseif action == "InspectCreature" then
		local ownerUid = findOwnerUserIdForInstance(target)
		local creatureId = findAttributeUpwards(target, "CreatureId")
		local cidStr = if type(creatureId) == "string" and #creatureId > 0 then creatureId else nil

		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid, cidStr)
			syncNativeTouchControls()
			return
		end

		if cidStr then
			worldFX:playCreatureReact(cidStr)
			worldFX:setFocusedCreature(cidStr)
			local nowClk = os.clock()
			if lastFocusedCreatureId == cidStr and (nowClk - lastFocusedAt) <= 4.0 then
				lastFocusedCreatureId = nil
				closeAllModals("dex")
				dexUI:open(clientState, "inventory", { focusCreatureId = cidStr })
				syncNativeTouchControls()
			else
				lastFocusedCreatureId = cidStr
				lastFocusedAt = nowClk
				-- Verifier si conducteur pour illuminer les socles compatibles en apercu !
				if clientState.profile then
					for _, cr in ipairs(clientState.profile.creatures or {}) do
						if cr.id == cidStr then
							local sp = GameConfig.SPECIES[cr.speciesId]
							if sp and sp.isConductive then
								worldFX:setConductorPreview(cidStr, cr.slotIndex)
							else
								worldFX:setConductorPreview(nil)
							end
							break
						end
					end
				end
			end
		else
			closeAllModals("dex")
			dexUI:open(clientState, "inventory")
			syncNativeTouchControls()
		end
	elseif action == "InspectPlot" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
			syncNativeTouchControls()
		elseif ownerUid == LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:open(clientState, "inventory")
			syncNativeTouchControls()
		else
			hud:showToast("Terrain libre", Color3.fromHex("#94A3B8"))
		end
	elseif action == "SelectSlot" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
			syncNativeTouchControls()
			return
		end
		local slotIdx = tonumber(findAttributeUpwards(target, "SlotIndex"))
		local unlocked = target:GetAttribute("Unlocked") == true
		if unlocked and slotIdx and clientState.profile then
			local egg = GameConfig.eggOnSlot(clientState.profile, slotIdx)
			if egg then
				if egg.readyAt <= clientState.serverTime then
					doHatchEgg(egg.eggInstanceId)
				else
					hud:showToast("Éclosion en cours", Color3.fromHex("F4B83A"))
				end
				return
			end
			if hud.eggBar.selected then
				placeEgg(hud.eggBar.selected, slotIdx)
				return
			end
			-- Si une creature occupe ce socle, la cibler aussi
			local occupantId: string? = nil
			if slotIdx and clientState.profile then
				for _, cr in ipairs(clientState.profile.creatures or {}) do
					if cr.slotIndex == slotIdx then
						occupantId = cr.id
						break
					end
				end
			end
			closeAllModals("dex")
			dexUI:open(clientState, "inventory", {
				targetSlotIndex = slotIdx,
				focusCreatureId = occupantId,
			})
			syncNativeTouchControls()
		else
			closeAllModals("shop")
			shopUI:open(clientState, "upgrades")
			syncNativeTouchControls()
		end
	end
end

local boundClickDetectors: { [ClickDetector]: boolean } = {}
local function bindClickDetector(cd: ClickDetector)
	if boundClickDetectors[cd] then
		return
	end
	boundClickDetectors[cd] = true
	cd.MouseClick:Connect(function()
		local parent = cd.Parent
		if parent then
			handleWorldAction(parent)
		end
	end)
end

local function watchWorldFolder(world: Instance)
	for _, desc in ipairs(world:GetDescendants()) do
		if desc:IsA("ClickDetector") then
			bindClickDetector(desc)
		end
	end
	world.DescendantAdded:Connect(function(desc)
		if desc:IsA("ClickDetector") then
			bindClickDetector(desc)
		end
	end)
end

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, triggeringPlayer: Player)
	if triggeringPlayer ~= LocalPlayer then
		return
	end
	local parent = prompt.Parent
	if parent then
		handleWorldAction(parent)
	end
end)

task.spawn(function()
	local world = Workspace:WaitForChild("MixAMonsterWorld", 30)
	if world then
		watchWorldFolder(world)
	end
end)

-- Detection legere de visite d'un terrain voisin (affiche "Chez moi" dans le HUD)
task.spawn(function()
	while true do
		task.wait(0.6)
		local homeIdx = clientState.homePlotIndex
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if homeIdx and hrp and hrp:IsA("BasePart") then
			local pos = hrp.Position
			local visitingIdx: number? = nil
			for idx, center in pairs(PLOT_CENTERS) do
				if idx ~= homeIdx then
					local dx = math.abs(pos.X - center.X)
					local dz = math.abs(pos.Z - center.Z)
					if dx <= 35 and dz <= 35 then
						visitingIdx = idx
						break
					end
				end
			end
			local nowVisiting = visitingIdx ~= nil
			if nowVisiting ~= clientState.isVisitingNeighbor or visitingIdx ~= clientState.visitingPlotIndex then
				clientState.isVisitingNeighbor = nowVisiting
				clientState.visitingPlotIndex = visitingIdx
				if clientState.profile then
					hud:update(clientState)
				end
			end
		end
	end
end)

----------------------------------------------------------------------
-- Chargement initial de l'etat joueur (avec retry doux si profil en chargement)
----------------------------------------------------------------------

task.spawn(function()
	for _ = 1, 10 do
		local resp = safeInvoke(RF_GetState)
		if resp.ok and resp.data then
			applyFullExportState(resp.data)
			refreshAllUI(true)
			if resp.data.offlineReward and not offlineShown then
				offlineShown = true
				hud:showOfflineReward(resp.data.offlineReward)
			end
			if clientState.profile and clientState.profile.settings and clientState.profile.settings.reducedMotion == true then
				reapplyReducedMotionOnWorldCreatures(true)
			end
			return
		end
		task.wait(0.4)
	end
	refreshStateFromServer()
end)
