--!strict
--[[
	Main.client.luau
	Point d'entrée client de MixAMonster :
	- Attend les Remotes (NetProtocol.waitForRemotes) et charge l'état initial (RF_GetState)
	- Initialise HUDController, LabUI, InventoryDexUI, ShopPlotUI et WorldFXController
	- Connecte RE_StateDelta, RE_Announcement, RE_OfflineReward et RE_ArcState
	- Gère tous les clics & ProximityPrompts dans le monde 3D (œufs, créatures, boutique, labo, balise, voisins)
	- Génère un requestId unique par action joueur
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
local NetProtocol = require(SharedFolder:WaitForChild("NetProtocol"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))

local ClientFolder = script.Parent
local HUDController = require(ClientFolder:WaitForChild("HUDController"))
local LabUI = require(ClientFolder:WaitForChild("LabUI"))
local InventoryDexUI = require(ClientFolder:WaitForChild("InventoryDexUI"))
local ShopPlotUI = require(ClientFolder:WaitForChild("ShopPlotUI"))
local WorldFXController = require(ClientFolder:WaitForChild("WorldFXController"))

----------------------------------------------------------------------
-- Connexion Remotes & générateur de requestId unique
----------------------------------------------------------------------

local remotes = NetProtocol.waitForRemotes(30)

local RF_GetState = NetProtocol.getRF(remotes, NetProtocol.RF.GetState)
local RF_HatchEgg = NetProtocol.getRF(remotes, NetProtocol.RF.HatchEgg)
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
	ERR_INSUFFICIENT_COINS = "Solde insuffisant pour cette action.",
	ERR_INCUBATORS_FULL = "Toutes vos couveuses sont occupées ! Faites éclore un œuf d'abord.",
	ERR_EGG_NOT_READY = "Cet œuf est encore en cours d'incubation.",
	ERR_EGG_NOT_INCUBATING = "Cet œuf attend que la couveuse se libère (éclorez d'abord le premier œuf).",
	ERR_PARENT_LOCKED = "Un parent est verrouillé (favori). Retirez le cadenas dans l'Inventaire.",
	ERR_CREATURE_LOCKED = "Cette créature est verrouillée (favori). Retirez le cadenas dans l'Inventaire.",
	ERR_SAME_PARENT = "Choisissez deux créatures distinctes pour fusionner.",
	ERR_STABILIZER_LOCKED = "Débloquez d'abord le Stabilisateur Génétique (100 Dc) dans Boutique → Terrain.",
	ERR_INVALID_STABILIZED_TRAIT = "Le trait sélectionné ne peut pas être stabilisé pour ces parents.",
	ERR_BUSY = "Une action est déjà en cours, patientez un instant.",
	ERR_INTERNAL_ROLLBACK = "Incident technique : vos parents et votre solde ont été conservés intacts.",
	ERR_CREATURE_NOT_FOUND = "Créature introuvable dans votre collection.",
	ERR_SLOT_LOCKED = "Cet emplacement est verrouillé. Achetez-le dans Boutique → Terrain.",
	ERR_MAX_LEVEL = "Niveau maximum déjà atteint !",
	ERR_ALREADY_OWNED = "Technologie déjà débloquée !",
	ERR_UPGRADE_REQUIRED = "Débloquez d'abord la technologie requise dans l'onglet Terrain.",
	ERR_COOLDOWN = "La Balise Météo est encore en recharge.",
	ERR_NOT_OWNER = "Action impossible : ce terrain appartient à un autre joueur.",
	ERR_CONFIRMATION_REQUIRED = "Confirmation explicite requise avant de fusionner.",
	ERR_PROFILE_NOT_LOADED = "Chargement du profil en cours, réessayez dans un instant.",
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

----------------------------------------------------------------------
-- État client normalisé
----------------------------------------------------------------------

local clientState: { [string]: any } = {
	profile = nil,
	coinsPerSec = "0",
	nextUpgradeCosts = {},
	effectiveWeather = "clear",
	globalWeather = "clear",
	globalWeatherRemaining = 0,
	localWeatherRemaining = 0,
	plotIndex = nil,
	plotArcState = nil,
	myArcActive = false,
	neighbors = {},
	serverTime = os.time(),
}

local offlineShown = false
local lastArcToastActive = false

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
	clientState.plotIndex = raw.plotIndex
	clientState.plotArcState = raw.plotArcState
	clientState.myArcActive = (raw.plotArcState ~= nil and raw.plotArcState.active == true)
	clientState.neighbors = raw.neighbors or {}
	clientState.serverTime = tonumber(raw.serverTime) or os.time()
end

----------------------------------------------------------------------
-- Création de la ScreenGui & initialisation des contrôleurs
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

-- Déclarations anticipées pour coordination modale
local hud: any
local labUI: any
local dexUI: any
local shopUI: any

local function refreshAllUI(forceShopRefresh: boolean?)
	if not clientState.profile then
		return
	end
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
	if hud then
		hud:closeSettings()
	end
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

-- Actions client -> serveur
local function doHatchEgg(eggInstanceId: string)
	local resp = safeInvoke(RF_HatchEgg, eggInstanceId, nextRequestId("hatch"))
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(true)
		local cr = resp.data.creature
		if cr then
			local sp = GameConfig.SPECIES[cr.speciesId]
			local spName = if sp then sp.nameFr else tostring(cr.speciesId)
			local sz = GameConfig.SIZES[cr.size or "Normal"]
			local mutIcons = {}
			for _, mId in ipairs(cr.mutations or {}) do
				local mDef = GameConfig.MUTATIONS[mId]
				if mDef then
					table.insert(mutIcons, mDef.icon .. mDef.nameFr)
				end
			end
			local mutTxt = if #mutIcons > 0 then (" [" .. table.concat(mutIcons, " ") .. "]") else ""
			hud:showToast(
				string.format("🥚 Éclosion : %s (%s)%s !", spName, if sz then sz.nameFr else "Normale", mutTxt),
				Color3.fromHex("#4FBF67")
			)
		end
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
	end
end

local function doQuickHatch()
	local profile = clientState.profile
	if not profile then
		return
	end
	local nowSec = tonumber(clientState.serverTime) or os.time()
	local eggs = profile.pendingEggs or {}
	for _, egg in ipairs(eggs) do
		if egg.placedInIncubator ~= nil and (tonumber(egg.readyAt) or 0) <= nowSec then
			doHatchEgg(egg.eggInstanceId)
			return
		end
	end
	for _, egg in ipairs(eggs) do
		if egg.placedInIncubator ~= nil then
			local rem = math.max(1, (tonumber(egg.readyAt) or nowSec) - nowSec)
			hud:showToast("🥚 Œuf en incubation : prêt dans " .. tostring(rem) .. " s !", Color3.fromHex("#FFAA33"))
			break
		end
	end
	closeAllModals("shop")
	shopUI:open(clientState, "eggs")
end

local buyActionBusy = false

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
		refreshAllUI(true)
		local eggDef = GameConfig.EGGS[eggId]
		if resp.code == "FREE_SAFETY_EGG" or resp.data.isSafetyFree then
			hud:showToast("🛟 Œuf de Clairière gratuit placé en couveuse (5 s) !", Color3.fromHex("#3AD6FF"))
		else
			hud:showToast("🥚 " .. (if eggDef then eggDef.nameFr else eggId) .. " placé en couveuse !", Color3.fromHex("#4FBF67"))
		end
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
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
		hud:showToast("⬆ Amélioration débloquée !", Color3.fromHex("#3AD6FF"))
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
	end
end

local function doActivateBeacon(weatherType: string)
	local resp = safeInvoke(RF_ActivateWeatherBeacon, weatherType, nextRequestId("beacon"))
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(true)
		local wDef = GameConfig.WEATHER[weatherType]
		hud:showToast(
			"📡 Balise Météo activée : " .. (if wDef then wDef.nameFr else weatherType) .. " sur votre terrain !",
			Color3.fromHex(if wDef then wDef.colorHex else "#3AD6FF")
		)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
	end
end

local function doToggleLock(creatureId: string)
	local resp = safeInvoke(RF_ToggleLock, creatureId)
	if resp.ok and resp.data then
		if clientState.profile and clientState.profile.creatures then
			for _, cr in ipairs(clientState.profile.creatures) do
				if cr.id == creatureId then
					cr.locked = resp.data.locked == true
					break
				end
			end
		end
		refreshAllUI(false)
		hud:showToast(
			if resp.data.locked then "🔒 Créature protégée en favori !" else "🔓 Créature déverrouillée.",
			Color3.fromHex("#F59E0B")
		)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
	end
end

local function doPlaceCreature(creatureId: string, slotIndex: number?)
	local resp = safeInvoke(RF_PlaceCreature, creatureId, slotIndex)
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(false)
		hud:showToast(
			if slotIndex then ("📍 Créature placée sur l'emplacement #" .. tostring(slotIndex) .. " !") else "🎒 Créature retirée vers l'inventaire.",
			Color3.fromHex("#4FBF67")
		)
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
	end
end

local function doMoveCreatureSlot(creatureId: string, targetSlot: number)
	local resp = safeInvoke(RF_MoveCreatureSlot, creatureId, targetSlot)
	if resp.ok and resp.data then
		if resp.data.state then
			applyFullExportState(resp.data.state)
		end
		refreshAllUI(false)
		hud:showToast("📍 Créature déplacée vers l'emplacement #" .. tostring(targetSlot) .. " !", Color3.fromHex("#3AD6FF"))
	else
		hud:showToast(translateError(resp.code), Color3.fromHex("#F87171"))
	end
end

local function reapplyReducedMotionOnWorldCreatures(reduced: boolean)
	local world = Workspace:FindFirstChild("MixAMonsterWorld")
	if not world then
		return
	end
	if not clientState.profile then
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
		hud:showToast("⚙ Préférence enregistrée.", Color3.fromHex("#3AD6FF"))
	end
end

local function visitPlot(plotIndex: number, _targetUserId: number?)
	local world = Workspace:FindFirstChild("MixAMonsterWorld")
	local pf = if world then world:FindFirstChild("Plot_" .. tostring(plotIndex)) else nil
	local spawnPt = if pf then pf:FindFirstChild("PlotSpawnPoint") else nil
	local char = LocalPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if spawnPt and spawnPt:IsA("BasePart") and hrp and hrp:IsA("BasePart") then
		hrp.CFrame = spawnPt.CFrame + Vector3.new(0, 4, 0)
		hud:showToast("🏡 Bienvenue sur le Terrain #" .. tostring(plotIndex) .. " !", Color3.fromHex("#6FD8FF"))
	end
end

-- Instanciation des 4 contrôleurs UI
hud = HUDController.new(screenGui, {
	onQuickHatch = doQuickHatch,
	onOpenLab = function()
		closeAllModals("lab")
		labUI:open(clientState)
	end,
	onOpenInventoryDex = function(tabName: string?)
		closeAllModals("dex")
		dexUI:open(clientState, tabName or "inventory")
	end,
	onOpenShop = function(tabName: string?)
		closeAllModals("shop")
		shopUI:open(clientState, tabName or "eggs")
	end,
	onOpenWeather = function()
		closeAllModals("shop")
		shopUI:open(clientState, "weather")
	end,
	onUpdateSetting = doUpdateSetting,
	onOpenLegend = function()
		closeAllModals("shop")
		shopUI:open(clientState, "legend")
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
	onToggleLock = doToggleLock,
	onPlaceCreature = function(creatureId: string)
		local profile = clientState.profile
		if not profile then
			return
		end
		local maxSlots = (profile.upgrades and profile.upgrades.plotSlots) or 4
		local used: { [number]: boolean } = {}
		for _, cr in ipairs(profile.creatures or {}) do
			if cr.slotIndex then
				used[cr.slotIndex] = true
			end
		end
		for s = 1, maxSlots do
			if not used[s] then
				doPlaceCreature(creatureId, s)
				return
			end
		end
		hud:showToast("Tous vos emplacements sont pleins : gérez vos placements dans l'Inventaire.", Color3.fromHex("#F59E0B"))
	end,
	onToast = function(msg: string, col: Color3?)
		hud:showToast(msg, col)
	end,
	onClosed = function() end,
})

dexUI = InventoryDexUI.new(screenGui, {
	onToggleLock = doToggleLock,
	onPlaceCreature = doPlaceCreature,
	onMoveCreatureSlot = doMoveCreatureSlot,
	onInspectNeighbor = function(targetUserId: number)
		return safeInvoke(RF_InspectNeighborPlot, targetUserId)
	end,
	onVisitPlot = visitPlot,
	onAdmireCreature = function(creatureId: string?, plotIndex: number?)
		worldFX:playAdmireSparkles(creatureId, plotIndex)
	end,
	onToast = function(msg: string, col: Color3?)
		hud:showToast(msg, col)
	end,
	onClosed = function() end,
})

shopUI = ShopPlotUI.new(screenGui, {
	onBuyEgg = doBuyEgg,
	onHatchEgg = doHatchEgg,
	onBuyUpgrade = doBuyUpgrade,
	onActivateBeacon = doActivateBeacon,
	onToast = function(msg: string, col: Color3?)
		hud:showToast(msg, col)
	end,
	onClosed = function() end,
})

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

	hud:update(clientState)
	worldFX:applyState(clientState)
	if shopUI:isOpen() then
		shopUI:updateState(clientState, false)
	end
end)

RE_Announcement.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local text = tostring(payload.text or "")
	if text ~= "" then
		hud:showToast("📣 " .. text, Color3.fromHex("#A66BFF"), true)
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
		if nowActive and inZone and not lastArcToastActive then
			hud:showToast("⚡ Arc Conducteur actif sur la couveuse ! Mutation Électrique : 5 % → 50 % !", Color3.fromHex("#FFE14D"))
		elseif nowActive and not inZone and not lastArcToastActive then
			hud:showToast("⚡ Arc Conducteur formé ! Rapprochez les conducteurs de la couveuse pour charger l'œuf.", Color3.fromHex("#FFE14D"))
		end
		lastArcToastActive = nowActive
		hud:update(clientState)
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

local function handleWorldAction(target: Instance)
	local action = target:GetAttribute("WorldAction")
	if type(action) ~= "string" then
		return
	end

	if action == "OpenShop" then
		closeAllModals("shop")
		shopUI:open(clientState, "eggs")
	elseif action == "OpenLab" then
		closeAllModals("lab")
		labUI:open(clientState)
	elseif action == "OpenWeather" then
		closeAllModals("shop")
		shopUI:open(clientState, "weather")
	elseif action == "HatchEgg" or action == "InteractIncubator" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
			return
		end
		-- Si un eggInstanceId précis est sur le modèle cliqué, tente de l'éclore
		local cur: Instance? = target
		local eggInstId: string? = nil
		while cur and cur ~= Workspace do
			local eid = cur:GetAttribute("EggInstanceId")
			if type(eid) == "string" and #eid > 0 then
				eggInstId = eid
				break
			end
			cur = cur.Parent
		end
		if eggInstId then
			doHatchEgg(eggInstId)
		else
			doQuickHatch()
		end
	elseif action == "InspectCreature" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
		else
			closeAllModals("dex")
			dexUI:open(clientState, "inventory")
		end
	elseif action == "InspectPlot" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
		elseif ownerUid == LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:open(clientState, "inventory")
		else
			hud:showToast("🏡 Ce terrain est actuellement libre.", Color3.fromHex("#94A3B8"))
		end
	elseif action == "SelectSlot" then
		local ownerUid = findOwnerUserIdForInstance(target)
		if ownerUid ~= 0 and ownerUid ~= LocalPlayer.UserId then
			closeAllModals("dex")
			dexUI:openNeighborInspection(clientState, ownerUid)
			return
		end
		local unlocked = target:GetAttribute("Unlocked") == true
		if unlocked then
			closeAllModals("dex")
			dexUI:open(clientState, "inventory")
		else
			closeAllModals("shop")
			shopUI:open(clientState, "upgrades")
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

----------------------------------------------------------------------
-- Chargement initial de l'état joueur (avec retry doux si profil en chargement)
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
