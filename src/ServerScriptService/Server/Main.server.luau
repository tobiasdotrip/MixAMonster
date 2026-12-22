--!strict
-- Main.server.luau
-- Point d'entree serveur autoritaire de MixAMonster :
-- Remotes, construction monde, meteo globale cyclique + balises locales,
-- gestionnaires RemoteFunction, cycle PlayerAdded/PlayerRemoving/BindToClose
-- et boucle mutualisee de revenus (1 tick/s pour tout le serveur).
-- Aucun code de debug ni raccourci de triche.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetProtocol = require(Shared:WaitForChild("NetProtocol"))

local ServerFolder = script.Parent
local SaveService = require(ServerFolder:WaitForChild("SaveService"))
local EconomyService = require(ServerFolder:WaitForChild("EconomyService"))
local PlotService = require(ServerFolder:WaitForChild("PlotService"))
local HatchFusionService = require(ServerFolder:WaitForChild("HatchFusionService"))

type PlayerProfile = SaveService.PlayerProfile

-- ============================================================================
-- 1. Initialisation Remotes & Monde
-- ============================================================================

local remotesFolder = NetProtocol.ensureRemotes()
local RE_StateDelta = NetProtocol.getRE(remotesFolder, NetProtocol.RE.StateDelta)
local RE_Announcement = NetProtocol.getRE(remotesFolder, NetProtocol.RE.Announcement)
local RE_OfflineReward = NetProtocol.getRE(remotesFolder, NetProtocol.RE.OfflineReward)

local worldData: any = nil
do
	local worldBuilderInst = ServerFolder:FindFirstChild("WorldBuilder")
	if worldBuilderInst and worldBuilderInst:IsA("ModuleScript") then
		local okReq, wbMod = pcall(require, worldBuilderInst)
		if okReq and typeof(wbMod) == "table" and typeof(wbMod.buildWorld) == "function" then
			local okBuild, built = pcall(wbMod.buildWorld)
			if okBuild then
				worldData = built
			else
				warn("[Main] Erreur WorldBuilder.buildWorld:", tostring(built))
			end
		elseif not okReq then
			warn("[Main] Erreur require WorldBuilder:", tostring(wbMod))
		end
	end
end

PlotService.init(worldData, remotesFolder)

-- ============================================================================
-- 2. Etat serveur (meteo globale & sessions joueurs)
-- ============================================================================

local weatherCycleIndex = 1
local globalWeather = GameConfig.WEATHER_CYCLE[1].weatherId
local globalWeatherEndsAt = os.time() + GameConfig.WEATHER_CYCLE[1].durationSeconds
workspace:SetAttribute("GlobalWeather", globalWeather)

local playerProfiles: { [number]: PlayerProfile } = {}
local playerSaveBlocked: { [number]: boolean } = {}
local pendingOfflineRewards: { [number]: SaveService.OfflineRewardSummary } = {}
local lastAutosaveAt: { [number]: number } = {}
local loadingPlayers: { [number]: boolean } = {}

local AUTOSAVE_INTERVAL_SECONDS = 120

local function getProfileByUserId(userId: number): PlayerProfile?
	return playerProfiles[userId]
end

local function waitForPlayerProfile(player: Player): PlayerProfile?
	local userId = player.UserId
	local prof = playerProfiles[userId]
	if prof then
		return prof
	end
	local deadline = os.clock() + 5
	while loadingPlayers[userId] and os.clock() < deadline and player.Parent do
		task.wait(0.05)
		prof = playerProfiles[userId]
		if prof then
			return prof
		end
	end
	return playerProfiles[userId]
end

local function getPlayerContext(player: Player, now: number)
	local userId = player.UserId
	local plotIndex = PlotService.getPlayerPlotIndex(userId)
	local effWeather = if plotIndex
		then PlotService.getEffectiveWeather(plotIndex, globalWeather, now)
		else globalWeather
	local localRem = if plotIndex then PlotService.getLocalWeatherRemaining(plotIndex, now) else 0
	local arcState = if plotIndex then PlotService.getArcState(plotIndex) else nil
	local plotArcActive = arcState ~= nil and arcState.active == true
	return plotIndex, effWeather, localRem, arcState, plotArcActive
end

local function buildExportState(player: Player, profile: PlayerProfile, now: number)
	local plotIndex, effWeather, localRem, arcState, plotArcActive = getPlayerContext(player, now)
	return SaveService.exportCleanState(profile, {
		plotIndex = plotIndex,
		effectiveWeather = effWeather,
		globalWeather = globalWeather,
		globalWeatherRemaining = math.max(0, globalWeatherEndsAt - now),
		localWeatherRemaining = localRem,
		plotArcActive = plotArcActive,
		plotArcState = if arcState
			then {
				plotId = arcState.plotId,
				active = arcState.active,
				creatureAId = arcState.creatureAId,
				creatureBId = arcState.creatureBId,
				bonusElectricPct = arcState.bonusElectricPct,
				incubatorInZone = arcState.incubatorInZone,
			}
			else nil,
		neighbors = PlotService.getAllPlotsSummary(getProfileByUserId, globalWeather, now),
		saveBlocked = playerSaveBlocked[player.UserId] == true,
	})
end

local function pushStateDelta(player: Player, profile: PlayerProfile, now: number)
	local plotIndex, effWeather, localRem, arcState, plotArcActive = getPlayerContext(player, now)
	local perSec = EconomyService.computeTotalIncomePerSec(profile, plotArcActive, effWeather)
	RE_StateDelta:FireClient(player, {
		serverTime = now,
		coins = profile.coins,
		totalEarned = profile.totalEarned,
		incomePerSec = BigInt.toString(perSec),
		weather = effWeather,
		globalWeather = globalWeather,
		globalWeatherRemaining = math.max(0, globalWeatherEndsAt - now),
		localWeatherRemaining = localRem,
		weatherBeaconCooldownUntil = profile.weatherBeaconCooldownUntil,
		plotIndex = plotIndex,
		arcActive = plotArcActive,
		incubatorInZone = arcState ~= nil and arcState.incubatorInZone == true,
		neighbors = PlotService.getAllPlotsSummary(getProfileByUserId, globalWeather, now),
	})
end

local function broadcastAnnouncement(player: Player, text: string, creature: any)
	RE_Announcement:FireAllClients({
		userId = player.UserId,
		displayName = player.DisplayName,
		text = text,
		speciesId = creature.speciesId,
		mutations = creature.mutations,
		size = creature.size,
		timestamp = os.time(),
	})
end

local function refreshPlotAfterMutation(player: Player, profile: PlayerProfile, now: number)
	local plotIndex, effWeather = getPlayerContext(player, now)
	if plotIndex then
		PlotService.recomputeConductiveArc(plotIndex, profile, effWeather)
		PlotService.syncPlotVisuals(plotIndex, profile, effWeather)
	end
end

-- ============================================================================
-- 3. Gestionnaires RemoteFunctions (strictement autoritaires)
-- ============================================================================

NetProtocol.getRF(remotesFolder, NetProtocol.RF.GetState).OnServerInvoke = function(player: Player)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	local now = os.time()
	local state = buildExportState(player, profile, now)

	-- Livrer une seule fois le recapitulatif hors ligne si present
	local userId = player.UserId
	local offlineSummary = pendingOfflineRewards[userId]
	if offlineSummary then
		pendingOfflineRewards[userId] = nil
		state.offlineReward = offlineSummary
		RE_OfflineReward:FireClient(player, offlineSummary)
	end

	return {
		ok = true,
		code = "OK",
		data = state,
	}
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.HatchEgg).OnServerInvoke = function(player: Player, eggInstanceId: any, requestId: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(eggInstanceId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_EGG" }
	end
	local reqId: string? = if typeof(requestId) == "string" then requestId else nil
	local now = os.time()
	local plotIndex, effWeather = getPlayerContext(player, now)

	-- Verifier si cet oeuf est actuellement charge par l'arc conducteur
	local arcForInc = false
	if plotIndex then
		for _, egg in ipairs(profile.pendingEggs) do
			if egg.eggInstanceId == eggInstanceId and egg.slotIndex ~= nil then
				arcForInc = PlotService.isIncubatorArcCharged(plotIndex, egg.slotIndex)
				break
			end
		end
	end

	local resp = HatchFusionService.hatchEgg(player, profile, eggInstanceId, reqId, {
		now = now,
		effectiveWeather = effWeather,
		arcChargedForIncubator = arcForInc,
	})
	if resp.ok then
		refreshPlotAfterMutation(player, profile, now)
		pushStateDelta(player, profile, now)
		if resp.data and resp.data.shouldAnnounce and resp.data.announcementText and not resp.data.replayed then
			broadcastAnnouncement(player, resp.data.announcementText, resp.data.creature)
			resp.data.shouldAnnounce = false
		end
		if resp.data then
			resp.data.state = buildExportState(player, profile, now)
		end
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.BuyEgg).OnServerInvoke = function(player: Player, eggId: any, requestId: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(eggId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_EGG" }
	end
	local reqId: string? = if typeof(requestId) == "string" then requestId else nil
	local now = os.time()

	local resp = EconomyService.buyEgg(player.UserId, profile, eggId, reqId, now)
	if resp.ok then
		pushStateDelta(player, profile, now)
		if resp.data then
			resp.data.state = buildExportState(player, profile, now)
		end
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.PlaceEgg).OnServerInvoke = function(
	player: Player,
	eggId: any,
	slot: any
)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(eggId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_EGG" }
	end
	local now = os.time()
	local resp = EconomyService.placeEgg(profile, eggId, slot, now)
	if resp.ok then
		refreshPlotAfterMutation(player, profile, now)
		pushStateDelta(player, profile, now)
		resp.data.state = buildExportState(player, profile, now)
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.LevelUp).OnServerInvoke = function(player:Player,id:any,expected:any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(id) ~= "string" or typeof(expected) ~= "number" then
		return { ok = false, code = "ERR_CREATURE_NOT_FOUND" }
	end
	local now = os.time()
	local resp = EconomyService.levelUp(profile, id, expected)
	if resp.ok then
		refreshPlotAfterMutation(player, profile, now)
		pushStateDelta(player, profile, now)
		resp.data.state = buildExportState(player, profile, now)
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.PlaceCreature).OnServerInvoke = function(player: Player, creatureId: any, slotIndex: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(creatureId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_CREATURE" }
	end
	if slotIndex ~= nil and typeof(slotIndex) ~= "number" then
		return { ok = false, code = "ERR_INVALID_SLOT" }
	end
	local now = os.time()
	local _, effWeather = getPlayerContext(player, now)

	local resp = PlotService.placeCreature(player, profile, creatureId, slotIndex, effWeather)
	if resp.ok then
		pushStateDelta(player, profile, now)
		if resp.data then
			resp.data.state = buildExportState(player, profile, now)
		end
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.MoveCreatureSlot).OnServerInvoke = function(player: Player, creatureId: any, targetSlotIndex: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(creatureId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_CREATURE" }
	end
	if typeof(targetSlotIndex) ~= "number" then
		return { ok = false, code = "ERR_INVALID_SLOT" }
	end
	local now = os.time()
	local _, effWeather = getPlayerContext(player, now)

	local resp = PlotService.moveCreatureSlot(player, profile, creatureId, targetSlotIndex, effWeather)
	if resp.ok then
		pushStateDelta(player, profile, now)
		if resp.data then
			resp.data.state = buildExportState(player, profile, now)
		end
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.ToggleLock).OnServerInvoke = function(player: Player, creatureId: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(creatureId) ~= "string" or #creatureId == 0 then
		return { ok = false, code = "ERR_INVALID_CREATURE" }
	end

	for _, cr in ipairs(profile.creatures) do
		if cr.id == creatureId then
			cr.locked = not (cr.locked == true)
			local now = os.time()
			refreshPlotAfterMutation(player, profile, now)
			return {
				ok = true,
				code = "OK",
				data = {
					creatureId = cr.id,
					locked = cr.locked,
				},
			}
		end
	end

	return { ok = false, code = "ERR_CREATURE_NOT_FOUND" }
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.PreviewFusion).OnServerInvoke = function(player: Player, parentIdA: any, parentIdB: any, stabilizedTrait: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(parentIdA) ~= "string" or typeof(parentIdB) ~= "string" then
		return { ok = false, code = "ERR_INVALID_PARENTS" }
	end
	local stab: string? = if typeof(stabilizedTrait) == "string" and #stabilizedTrait > 0 then stabilizedTrait else nil
	local now = os.time()
	local _, effWeather, _, _, plotArcActive = getPlayerContext(player, now)

	return HatchFusionService.previewFusion(player, profile, parentIdA, parentIdB, stab, {
		effectiveWeather = effWeather,
		plotArcActive = plotArcActive,
	})
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.FuseCreatures).OnServerInvoke = function(
	player: Player,
	parentIdA: any,
	parentIdB: any,
	stabilizedTrait: any,
	confirmed: any,
	requestId: any
)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(parentIdA) ~= "string" or typeof(parentIdB) ~= "string" then
		return { ok = false, code = "ERR_INVALID_PARENTS" }
	end
	local stab: string? = if typeof(stabilizedTrait) == "string" and #stabilizedTrait > 0 then stabilizedTrait else nil
	local isConfirmed = confirmed == true
	local reqId: string? = if typeof(requestId) == "string" then requestId else nil
	local now = os.time()
	local _, effWeather, _, _, plotArcActive = getPlayerContext(player, now)

	local resp = HatchFusionService.fuseCreatures(player, profile, parentIdA, parentIdB, stab, isConfirmed, reqId, {
		now = now,
		effectiveWeather = effWeather,
		plotArcActive = plotArcActive,
	})
	if resp.ok then
		refreshPlotAfterMutation(player, profile, now)
		pushStateDelta(player, profile, now)
		if resp.data and resp.data.shouldAnnounce and resp.data.announcementText and not resp.data.replayed then
			broadcastAnnouncement(player, resp.data.announcementText, resp.data.creature)
			resp.data.shouldAnnounce = false
		end
		if resp.data then
			resp.data.state = buildExportState(player, profile, now)
		end
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.BuyUpgrade).OnServerInvoke = function(player: Player, upgradeId: any, requestId: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(upgradeId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_UPGRADE" }
	end
	local reqId: string? = if typeof(requestId) == "string" then requestId else nil
	local now = os.time()

	local resp = EconomyService.buyUpgrade(player.UserId, profile, upgradeId, reqId)
	if resp.ok then
		refreshPlotAfterMutation(player, profile, now)
		pushStateDelta(player, profile, now)
		if resp.data then
			resp.data.state = buildExportState(player, profile, now)
		end
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.ActivateWeatherBeacon).OnServerInvoke = function(player: Player, weatherType: any, requestId: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(weatherType) ~= "string" then
		return { ok = false, code = "ERR_INVALID_WEATHER" }
	end
	local plotIndex = PlotService.getPlayerPlotIndex(player.UserId)
	if not plotIndex then
		return { ok = false, code = "ERR_NO_PLOT_ASSIGNED" }
	end
	local reqId: string? = if typeof(requestId) == "string" then requestId else nil
	local now = os.time()

	local resp = EconomyService.activateWeatherBeacon(player.UserId, profile, weatherType, reqId, now)
	if resp.ok and resp.data then
		PlotService.setLocalWeather(plotIndex, resp.data.weatherType, resp.data.expiresAt)
		refreshPlotAfterMutation(player, profile, now)
		pushStateDelta(player, profile, now)
		resp.data.state = buildExportState(player, profile, now)
	end
	return resp
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.InspectNeighborPlot).OnServerInvoke = function(player: Player, targetUserId: any)
	if typeof(targetUserId) ~= "number" then
		return { ok = false, code = "ERR_INVALID_TARGET" }
	end
	return PlotService.inspectNeighborPlot(player, targetUserId, getProfileByUserId, globalWeather, os.time())
end

NetProtocol.getRF(remotesFolder, NetProtocol.RF.UpdateSettings).OnServerInvoke = function(player: Player, settingsPatch: any)
	local profile = waitForPlayerProfile(player)
	if not profile then
		return { ok = false, code = "ERR_PROFILE_NOT_LOADED" }
	end
	if typeof(settingsPatch) ~= "table" then
		return { ok = false, code = "ERR_INVALID_SETTINGS" }
	end

	if typeof(settingsPatch.muteAnnouncements) == "boolean" then
		profile.settings.muteAnnouncements = settingsPatch.muteAnnouncements
	end
	if typeof(settingsPatch.fastReveal) == "boolean" then
		profile.settings.fastReveal = settingsPatch.fastReveal
	end
	if typeof(settingsPatch.reducedMotion) == "boolean" then
		local prev = profile.settings.reducedMotion
		profile.settings.reducedMotion = settingsPatch.reducedMotion
		if prev ~= profile.settings.reducedMotion then
			refreshPlotAfterMutation(player, profile, os.time())
		end
	end

	return {
		ok = true,
		code = "OK",
		data = {
			settings = {
				muteAnnouncements = profile.settings.muteAnnouncements,
				fastReveal = profile.settings.fastReveal,
				reducedMotion = profile.settings.reducedMotion,
			},
		},
	}
end

-- ============================================================================
-- 4. Cycle de vie des joueurs (PlayerAdded / PlayerRemoving / BindToClose)
-- ============================================================================

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	if playerProfiles[userId] or loadingPlayers[userId] then
		return
	end
	loadingPlayers[userId] = true

	local profile, saveBlocked = SaveService.loadProfile(player)
	loadingPlayers[userId] = nil

	if not player.Parent then
		SaveService.clearRuntimeFlags(userId)
		return
	end

	local now = os.time()
	local offlineSummary = SaveService.computeAndApplyOfflineReward(profile, now)
	if offlineSummary then
		pendingOfflineRewards[userId] = offlineSummary
	end

	playerProfiles[userId] = profile
	playerSaveBlocked[userId] = saveBlocked
	lastAutosaveAt[userId] = now

	PlotService.assignPlot(player, profile, globalWeather)

	player.CharacterAdded:Connect(function()
		task.defer(function()
			if player.Parent then
				PlotService.teleportPlayerToPlot(player)
			end
		end)
	end)
	if player.Character then
		task.defer(function()
			if player.Parent then
				PlotService.teleportPlayerToPlot(player)
			end
		end)
	end
end

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	local profile = playerProfiles[userId]
	if profile then
		SaveService.saveProfile(player, profile, false)
	end

	PlotService.releasePlot(player)
	EconomyService.clearPlayerCache(userId)
	HatchFusionService.clearPlayerCache(userId)
	SaveService.clearRuntimeFlags(userId)

	playerProfiles[userId] = nil
	playerSaveBlocked[userId] = nil
	pendingOfflineRewards[userId] = nil
	lastAutosaveAt[userId] = nil
	loadingPlayers[userId] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, existingPlayer in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, existingPlayer)
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = playerProfiles[player.UserId]
		if profile then
			pcall(function()
				SaveService.saveProfile(player, profile, true)
			end)
		end
	end
end)

-- ============================================================================
-- 5. Boucle serveur mutualisee (1 tick/s : meteo + arcs + revenus + autosave)
-- ============================================================================

task.spawn(function()
	while true do
		task.wait(1)
		local now = os.time()

		-- 1. Meteo globale cyclique (clear -> storm -> clear -> blizzard)
		if now >= globalWeatherEndsAt then
			weatherCycleIndex = (weatherCycleIndex % #GameConfig.WEATHER_CYCLE) + 1
			local phase = GameConfig.WEATHER_CYCLE[weatherCycleIndex]
			globalWeather = phase.weatherId
			globalWeatherEndsAt = now + phase.durationSeconds
			workspace:SetAttribute("GlobalWeather", globalWeather)
		end

		-- 2. Tick mutualise pour tous les joueurs connectes (0 thread par creature)
		for _, player in ipairs(Players:GetPlayers()) do
			local userId = player.UserId
			local profile = playerProfiles[userId]
			if profile then
				local plotIndex = PlotService.getPlayerPlotIndex(userId)
				local effWeather = if plotIndex
					then PlotService.getEffectiveWeather(plotIndex, globalWeather, now)
					else globalWeather
				local arcActive = false
				if plotIndex then
					local arcState = PlotService.recomputeConductiveArc(plotIndex, profile, effWeather)
					arcActive = arcState.active == true
				end

				EconomyService.tickIncome(profile, 1, arcActive, effWeather)
				pushStateDelta(player, profile, now)

				-- Sauvegarde periodique echelonnee
				local lastSave = lastAutosaveAt[userId] or now
				if now - lastSave >= AUTOSAVE_INTERVAL_SECONDS then
					lastAutosaveAt[userId] = now
					task.spawn(function()
						if playerProfiles[userId] == profile then
							SaveService.saveProfile(player, profile, false)
						end
					end)
				end
			end
		end
	end
end)
