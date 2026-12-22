--!strict
-- PlotService.luau
-- Attribution des terrains (1..4), validation stricte de propriete (ERR_NOT_OWNER),
-- placement/deplacement des creatures, calcul geometrique serveur des arcs conducteurs,
-- synchronisation des modeles 3D et inspection en lecture seule des voisins.
-- Conforme a docs/CONTRACTS.md §3.6, §5, §7.1 et §7.2.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Genetics = require(Shared:WaitForChild("Genetics"))
local NetProtocol = require(Shared:WaitForChild("NetProtocol"))

export type ArcState = {
	plotId: number,
	active: boolean,
	creatureAId: string?,
	creatureBId: string?,
	bonusElectricPct: number,
	incubatorInZone: boolean,
	chargedIncubators: { [number]: boolean },
}

export type LocalWeatherEntry = {
	weatherId: string,
	expiresAt: number,
}

local PlotService = {}

local worldDataRef: any = nil
local remotesFolderRef: Folder? = nil
local creatureVisualsMod: any = nil
local triedLoadVisuals = false

local plotOwners: { [number]: number } = {} -- plotIndex -> userId
local playerPlot: { [number]: number } = {} -- userId -> plotIndex
local plotLocalWeather: { [number]: LocalWeatherEntry } = {}
local plotArcStates: { [number]: ArcState } = {}

local spawnedCreatureModels: { [number]: { [string]: Model } } = {}
local spawnedEggModels: { [number]: { [string]: Model } } = {}

local function getCreatureVisuals(): any
	if triedLoadVisuals then
		return creatureVisualsMod
	end
	triedLoadVisuals = true
	local inst = Shared:FindFirstChild("CreatureVisuals")
	if inst and inst:IsA("ModuleScript") then
		local ok, mod = pcall(require, inst)
		if ok then
			creatureVisualsMod = mod
		else
			warn("[PlotService] Echec chargement CreatureVisuals:", tostring(mod))
		end
	end
	return creatureVisualsMod
end

local function makeInactiveArcState(plotIndex: number): ArcState
	return {
		plotId = plotIndex,
		active = false,
		creatureAId = nil,
		creatureBId = nil,
		bonusElectricPct = 0,
		incubatorInZone = false,
		chargedIncubators = {},
	}
end

local function areArcStatesEqual(a: ArcState?, b: ArcState): boolean
	if not a then
		return false
	end
	return a.plotId == b.plotId
		and a.active == b.active
		and a.creatureAId == b.creatureAId
		and a.creatureBId == b.creatureBId
		and a.bonusElectricPct == b.bonusElectricPct
		and a.incubatorInZone == b.incubatorInZone
end

local function broadcastArcState(state: ArcState)
	if not remotesFolderRef then
		return
	end
	local re = remotesFolderRef:FindFirstChild(NetProtocol.RE.ArcState)
	if re and re:IsA("RemoteEvent") then
		re:FireAllClients({
			plotId = state.plotId,
			active = state.active,
			creatureAId = state.creatureAId,
			creatureBId = state.creatureBId,
			bonusElectricPct = state.bonusElectricPct,
			incubatorInZone = state.incubatorInZone,
		})
	end
end

local function getOrCreateDynamicFolder(plotFolder: Folder, name: string): Folder
	local existing = plotFolder:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = plotFolder
	return f
end

local function clearPlotVisuals(plotIndex: number)
	local crMap = spawnedCreatureModels[plotIndex]
	if crMap then
		for _, mdl in pairs(crMap) do
			if mdl and mdl.Parent then
				mdl:Destroy()
			end
		end
	end
	spawnedCreatureModels[plotIndex] = {}

	local eggMap = spawnedEggModels[plotIndex]
	if eggMap then
		for _, mdl in pairs(eggMap) do
			if mdl and mdl.Parent then
				mdl:Destroy()
			end
		end
	end
	spawnedEggModels[plotIndex] = {}
end

function PlotService.init(worldData: any, remotesFolder: Folder?)
	worldDataRef = worldData
	remotesFolderRef = remotesFolder
	for idx = 1, GameConfig.MAX_PLOTS_IN_WORLD do
		plotArcStates[idx] = makeInactiveArcState(idx)
		spawnedCreatureModels[idx] = {}
		spawnedEggModels[idx] = {}
	end
end

function PlotService.getPlayerPlotIndex(userId: number): number?
	return playerPlot[userId]
end

function PlotService.getPlotOwnerUserId(plotIndex: number): number?
	return plotOwners[plotIndex]
end

function PlotService.assertOwner(player: Player, targetPlotIndex: number?): (boolean, string, number?)
	local ownedPlot = playerPlot[player.UserId]
	if not ownedPlot then
		return false, "ERR_NO_PLOT_ASSIGNED", nil
	end
	if targetPlotIndex ~= nil and targetPlotIndex ~= ownedPlot then
		return false, "ERR_NOT_OWNER", nil
	end
	return true, "OK", ownedPlot
end

function PlotService.assignPlot(player: Player, profile: any, globalWeather: string?): number?
	local userId = player.UserId
	local existing = playerPlot[userId]
	if existing then
		return existing
	end

	local chosenPlot: number? = nil
	for idx = 1, GameConfig.MAX_PLOTS_IN_WORLD do
		if plotOwners[idx] == nil then
			chosenPlot = idx
			break
		end
	end
	if not chosenPlot then
		return nil
	end

	plotOwners[chosenPlot] = userId
	playerPlot[userId] = chosenPlot
	plotLocalWeather[chosenPlot] = nil
	plotArcStates[chosenPlot] = makeInactiveArcState(chosenPlot)

	if worldDataRef and worldDataRef.plots and worldDataRef.plots[chosenPlot] then
		local pData = worldDataRef.plots[chosenPlot]
		if pData.folder then
			pData.folder:SetAttribute("OwnerUserId", userId)
			pData.folder:SetAttribute("OwnerName", player.DisplayName)
		end
		if pData.signLabel then
			pcall(function()
				pData.signLabel.Text = "Terrain de " .. player.DisplayName
			end)
		end
	end

	local effWeather = PlotService.getEffectiveWeather(chosenPlot, globalWeather or "clear", os.time())
	PlotService.recomputeConductiveArc(chosenPlot, profile, effWeather)
	PlotService.syncPlotVisuals(chosenPlot, profile, effWeather)
	return chosenPlot
end

function PlotService.releasePlot(player: Player)
	local userId = player.UserId
	local plotIndex = playerPlot[userId]
	if not plotIndex then
		return
	end

	clearPlotVisuals(plotIndex)

	if worldDataRef and worldDataRef.plots and worldDataRef.plots[plotIndex] then
		local pData = worldDataRef.plots[plotIndex]
		if pData.folder then
			pData.folder:SetAttribute("OwnerUserId", 0)
			pData.folder:SetAttribute("OwnerName", "")
		end
		if pData.signLabel then
			pcall(function()
				pData.signLabel.Text = "Terrain libre"
			end)
		end
	end

	plotOwners[plotIndex] = nil
	playerPlot[userId] = nil
	plotLocalWeather[plotIndex] = nil
	local cleared = makeInactiveArcState(plotIndex)
	plotArcStates[plotIndex] = cleared
	broadcastArcState(cleared)
end

-- Teleporte l'avatar du joueur vers son terrain si disponible.
function PlotService.teleportPlayerToPlot(player: Player)
	local plotIndex = playerPlot[player.UserId]
	if not plotIndex or not worldDataRef or not worldDataRef.plots then
		return
	end
	local pData = worldDataRef.plots[plotIndex]
	if not pData or not pData.origin then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		local spawnOffset = pData.spawnLocalCFrame
			or CFrame.lookAt(Vector3.new(5.5, 4, 13.5), Vector3.new(-1.5, 2.0, 2.0))
		hrp.CFrame = pData.origin * spawnOffset
	end
end

function PlotService.setLocalWeather(plotIndex: number, weatherId: string, expiresAt: number)
	plotLocalWeather[plotIndex] = {
		weatherId = weatherId,
		expiresAt = expiresAt,
	}
end

function PlotService.getLocalWeatherRemaining(plotIndex: number, nowOverride: number?): number
	local now = nowOverride or os.time()
	local entry = plotLocalWeather[plotIndex]
	if not entry then
		return 0
	end
	if entry.expiresAt <= now then
		plotLocalWeather[plotIndex] = nil
		return 0
	end
	return entry.expiresAt - now
end

function PlotService.getEffectiveWeather(plotIndex: number, globalWeather: string, nowOverride: number?): string
	local now = nowOverride or os.time()
	local entry = plotLocalWeather[plotIndex]
	if entry then
		if entry.expiresAt > now then
			return entry.weatherId
		else
			plotLocalWeather[plotIndex] = nil
		end
	end
	return globalWeather
end

function PlotService.getArcState(plotIndex: number): ArcState
	return plotArcStates[plotIndex] or makeInactiveArcState(plotIndex)
end

function PlotService.isIncubatorArcCharged(plotIndex: number, incubatorIndex: number): boolean
	local st = plotArcStates[plotIndex]
	if not st or not st.active then
		return false
	end
	return st.chargedIncubators[incubatorIndex] == true
end

-- Calcul geometrique strictement autoritaire des arcs conducteurs.
-- Conditions : meteo effective == "storm" ou "boreal", 2 creatures conductrices placees a distance <= 18 studs
-- (ou <= 22 si au moins une est Titanic), et oeuf a <= 16 studs du milieu du segment.
function PlotService.recomputeConductiveArc(plotIndex: number, profile: any, effectiveWeather: string): ArcState
	local prev = plotArcStates[plotIndex]
	local nextState = makeInactiveArcState(plotIndex)

	if effectiveWeather == "storm" or effectiveWeather == "boreal" then
		local conductivePlaced: { { creature: any, pos: Vector3 } } = {}
		for _, cr in ipairs(profile.creatures) do
			if cr.slotIndex ~= nil then
				local spDef = GameConfig.SPECIES[cr.speciesId]
				local offset = GameConfig.PLOT_SLOT_OFFSETS[cr.slotIndex]
				if spDef and spDef.isConductive == true and offset then
					table.insert(conductivePlaced, {
						creature = cr,
						pos = offset,
					})
				end
			end
		end

		local chargedIncubators: { [number]: boolean } = {}
		local bestPairA: string? = nil
		local bestPairB: string? = nil
		local bestCoversInc = false
		local bestDist = math.huge

		for i = 1, #conductivePlaced - 1 do
			local a = conductivePlaced[i]
			for j = i + 1, #conductivePlaced do
				local b = conductivePlaced[j]
				local dist = (a.pos - b.pos).Magnitude
				local maxDist = GameConfig.ARC_MAX_DISTANCE
				if a.creature.size == "Titanic" or b.creature.size == "Titanic" then
					maxDist += GameConfig.ARC_TITANIC_BONUS
				end
				if dist <= maxDist then
					local mid = (a.pos + b.pos) * 0.5
					local pairCoversInc = false
					for _,egg in profile.pendingEggs do
						local slot = egg.slotIndex
						local pos = slot and GameConfig.PLOT_SLOT_OFFSETS[slot]
						if pos and (mid - pos).Magnitude <= GameConfig.ARC_EGG_RADIUS then
							chargedIncubators[slot] = true
							pairCoversInc = true
						end
					end

					if (pairCoversInc and not bestCoversInc)
						or (pairCoversInc == bestCoversInc and dist < bestDist)
					then
						bestPairA = a.creature.id
						bestPairB = b.creature.id
						bestCoversInc = pairCoversInc
						bestDist = dist
					end
				end
			end
		end

		if bestPairA and bestPairB then
			nextState.active = true
			nextState.creatureAId = bestPairA
			nextState.creatureBId = bestPairB
			nextState.incubatorInZone = bestCoversInc
			nextState.bonusElectricPct = if bestCoversInc then 35 else 0
			nextState.chargedIncubators = chargedIncubators

			-- Persister l'etat charge sur les oeufs actuellement sur un socle sous arc
			if profile.pendingEggs then
				for _, egg in ipairs(profile.pendingEggs) do
					if egg.slotIndex ~= nil and chargedIncubators[egg.slotIndex] == true then
						egg.arcChargedSnapshot = true
					end
				end
			end
		end
	end

	plotArcStates[plotIndex] = nextState
	if not areArcStatesEqual(prev, nextState) then
		broadcastArcState(nextState)
	end
	return nextState
end

-- Synchronise les modeles 3D des creatures et des oeufs dans le dossier du terrain.
function PlotService.syncPlotVisuals(plotIndex: number, profile: any, effectiveWeather: string?)
	if not worldDataRef or not worldDataRef.plots then
		return
	end
	local pData = worldDataRef.plots[plotIndex]
	if not pData or not pData.folder then
		return
	end

	local ownerUserId = plotOwners[plotIndex] or 0
	local visuals = getCreatureVisuals()

	-- Mettre a jour les attributs des socles (verrouille / debloque)
	if pData.slotParts then
		for slotIdx, part in pairs(pData.slotParts) do
			if part and part:IsA("BasePart") then
				part:SetAttribute("Unlocked", slotIdx <= profile.upgrades.plotSlots)
				part:SetAttribute("OwnerUserId", ownerUserId)
			end
		end
	end
	if worldDataRef and typeof(worldDataRef.updatePlotUpgradesVisuals) == "function" then
		pcall(worldDataRef.updatePlotUpgradesVisuals, pData, profile)
	end

	if not visuals then
		return
	end

	local creaturesFolder = getOrCreateDynamicFolder(pData.folder, "PlacedCreatures")
	local eggsFolder = getOrCreateDynamicFolder(pData.folder, "IncubatingEggs")

	-- Reconstruire proprement les modeles de creatures placees
	clearPlotVisuals(plotIndex)

	local crMap = spawnedCreatureModels[plotIndex]
	for _, cr in ipairs(profile.creatures) do
		if cr.slotIndex ~= nil then
			local slotPart = if pData.slotParts then pData.slotParts[cr.slotIndex] else nil
			local offset = GameConfig.PLOT_SLOT_OFFSETS[cr.slotIndex]
			local targetCF: CFrame
			if slotPart and slotPart:IsA("BasePart") then
				targetCF = slotPart.CFrame * CFrame.new(0, slotPart.Size.Y * 0.5, 0)
			elseif pData.origin and offset then
				targetCF = pData.origin * CFrame.new(offset)
			else
				continue
			end

			local visualData = table.clone(cr)
			visualData.ownerUserId = ownerUserId
			visualData.reducedMotion = profile.settings and profile.settings.reducedMotion == true
			local okInc, computedInc = pcall(Genetics.computeCreatureIncomePerSec, cr, profile, {
				effectiveWeather = effectiveWeather or "clear",
				plotArcActive = plotArcStates[plotIndex] ~= nil and plotArcStates[plotIndex].active == true,
			})
			if okInc and computedInc then
				visualData.coinsPerSec = BigInt.toString(computedInc)
			end
			local ok, model = pcall(visuals.createCreatureModel, visualData)
			if ok and model and typeof(model) == "Instance" and model:IsA("Model") then
				model.Name = cr.id
				model:SetAttribute("CreatureId", cr.id)
				model:SetAttribute("SpeciesId", cr.speciesId)
				model:SetAttribute("SlotIndex", cr.slotIndex)
				model:SetAttribute("OwnerUserId", ownerUserId)
				model:PivotTo(targetCF)
				model.Parent = creaturesFolder
				crMap[cr.id] = model
			end
		end
	end

	-- Reconstruire les modeles d'oeufs sur socle
	local eggMap = spawnedEggModels[plotIndex]
	local arcState = plotArcStates[plotIndex]
	for _, egg in ipairs(profile.pendingEggs) do
		if egg.slotIndex ~= nil then
			local incIdx = egg.slotIndex
			local incPart = if pData.slotParts then pData.slotParts[incIdx] else nil
			local offset = GameConfig.PLOT_SLOT_OFFSETS[incIdx]
			local targetCF: CFrame
			if incPart and incPart:IsA("BasePart") then
				targetCF = incPart.CFrame * CFrame.new(0, incPart.Size.Y * 0.5 + 0.2, 0)
			elseif pData.origin and offset then
				targetCF = pData.origin * CFrame.new(offset + Vector3.new(0, 1.5, 0))
			else
				continue
			end

			local isCharged = (egg.arcChargedSnapshot == true)
				or (arcState ~= nil and arcState.active and arcState.chargedIncubators[incIdx] == true)
			local ok, model = pcall(visuals.createEggModel, egg.eggId, isCharged)
			if ok and model and typeof(model) == "Instance" and model:IsA("Model") then
				local eggDef = GameConfig.EGGS[egg.eggId]
				local incDur = egg.duration or eggDef.incubationSeconds
				model.Name = egg.eggInstanceId
				model:SetAttribute("EggInstanceId", egg.eggInstanceId)
				model:SetAttribute("EggId", egg.eggId)
				model:SetAttribute("SlotIndex", incIdx)
				model:SetAttribute("ReadyAt", egg.readyAt)
				model:SetAttribute("IncubationDuration", incDur)
				model:SetAttribute("OwnerUserId", ownerUserId)
				model:SetAttribute("ArcCharged", isCharged)
				model:PivotTo(targetCF)
				model.Parent = eggsFolder
				eggMap[egg.eggInstanceId] = model
			end
		end
	end
end

local function findCreatureById(profile: any, creatureId: string): any?
	for _, cr in ipairs(profile.creatures) do
		if cr.id == creatureId then
			return cr
		end
	end
	return nil
end

local function findCreatureOnSlot(profile: any, slotIndex: number): any?
	for _, cr in ipairs(profile.creatures) do
		if cr.slotIndex == slotIndex then
			return cr
		end
	end
	return nil
end

-- Place une creature sur un slot du terrain du joueur ou la retire vers l'inventaire (slotIndex == nil).
function PlotService.placeCreature(
	player: Player,
	profile: any,
	creatureId: string,
	slotIndex: number?,
	effectiveWeather: string,
	targetPlotIndex: number?
)
	local isOwner, ownerErr, plotIndex = PlotService.assertOwner(player, targetPlotIndex)
	if not isOwner or not plotIndex then
		return { ok = false, code = ownerErr }
	end

	if typeof(creatureId) ~= "string" or #creatureId == 0 then
		return { ok = false, code = "ERR_INVALID_CREATURE" }
	end

	local creature = findCreatureById(profile, creatureId)
	if not creature then
		return { ok = false, code = "ERR_CREATURE_NOT_FOUND" }
	end

	if slotIndex == nil then
		creature.slotIndex = nil
	else
		if typeof(slotIndex) ~= "number" or slotIndex ~= math.floor(slotIndex) then
			return { ok = false, code = "ERR_INVALID_SLOT" }
		end
		if slotIndex < 1 or slotIndex > GameConfig.MAX_PLOT_SLOTS then
			return { ok = false, code = "ERR_INVALID_SLOT" }
		end
		if slotIndex > profile.upgrades.plotSlots then
			return { ok = false, code = "ERR_SLOT_LOCKED" }
		end

		if GameConfig.eggOnSlot(profile, slotIndex) then
			return { ok = false, code = "ERR_SLOT_TAKEN" }
		end
		local oldSlot = creature.slotIndex
		local occupant = findCreatureOnSlot(profile, slotIndex)
		if occupant and occupant.id ~= creature.id then
			occupant.slotIndex = oldSlot
		end
		creature.slotIndex = slotIndex
	end

	local arcState = PlotService.recomputeConductiveArc(plotIndex, profile, effectiveWeather)
	PlotService.syncPlotVisuals(plotIndex, profile, effectiveWeather)

	return {
		ok = true,
		code = "OK",
		data = {
			creatureId = creature.id,
			slotIndex = creature.slotIndex,
			arcState = arcState,
		},
	}
end

-- Deplace ou echange une creature vers targetSlotIndex sur le terrain du joueur.
function PlotService.moveCreatureSlot(
	player: Player,
	profile: any,
	creatureId: string,
	targetSlotIndex: number,
	effectiveWeather: string,
	targetPlotIndex: number?
)
	if typeof(targetSlotIndex) ~= "number" then
		return { ok = false, code = "ERR_INVALID_SLOT" }
	end
	return PlotService.placeCreature(player, profile, creatureId, targetSlotIndex, effectiveWeather, targetPlotIndex)
end

-- Inspection en lecture seule du terrain et des lignees d'un voisin (jamais de mutation).
function PlotService.inspectNeighborPlot(
	_viewerPlayer: Player,
	targetUserId: number,
	getProfileByUserId: (number) -> any?,
	globalWeather: string,
	nowOverride: number?
)
	if typeof(targetUserId) ~= "number" then
		return { ok = false, code = "ERR_INVALID_TARGET" }
	end
	local targetPlot = playerPlot[targetUserId]
	local targetProfile = getProfileByUserId(targetUserId)
	if not targetPlot or not targetProfile then
		return { ok = false, code = "ERR_NEIGHBOR_NOT_FOUND" }
	end

	local now = nowOverride or os.time()
	local targetPlayer = Players:GetPlayerByUserId(targetUserId)
	local displayName = if targetPlayer then targetPlayer.DisplayName else ("Joueur " .. tostring(targetUserId))
	local effWeather = PlotService.getEffectiveWeather(targetPlot, globalWeather, now)
	local arcState = PlotService.getArcState(targetPlot)

	local placedCreatures = {}
	for _, cr in ipairs(targetProfile.creatures) do
		if cr.slotIndex ~= nil then
			table.insert(placedCreatures, {
				id = cr.id,
				speciesId = cr.speciesId,
				mutations = table.clone(cr.mutations),
				size = cr.size,
				generation = cr.generation,
				parentSpecies = table.clone(cr.parentSpecies),
				slotIndex = cr.slotIndex,
				arcCharged = cr.arcCharged == true,
			})
		end
	end

	local discoveredCount = 0
	for _ in pairs(targetProfile.codex.discoveredSpecies) do
		discoveredCount += 1
	end
	local recipeCount = 0
	for _ in pairs(targetProfile.codex.discoveredRecipes) do
		recipeCount += 1
	end

	local recentLineages = {}
	for crId, entry in pairs(targetProfile.codex.lineageLog) do
		table.insert(recentLineages, {
			id = crId,
			speciesId = entry.speciesId,
			parentSpecies = table.clone(entry.parentSpecies),
			mutations = table.clone(entry.mutations),
			size = entry.size,
			generation = entry.generation,
			createdAt = entry.createdAt,
		})
	end
	table.sort(recentLineages, function(a, b)
		return a.createdAt > b.createdAt
	end)
	while #recentLineages > 20 do
		table.remove(recentLineages)
	end

	return {
		ok = true,
		code = "OK",
		data = {
			readOnly = true,
			userId = targetUserId,
			displayName = displayName,
			plotIndex = targetPlot,
			effectiveWeather = effWeather,
			arcState = {
				plotId = arcState.plotId,
				active = arcState.active,
				creatureAId = arcState.creatureAId,
				creatureBId = arcState.creatureBId,
				bonusElectricPct = arcState.bonusElectricPct,
				incubatorInZone = arcState.incubatorInZone,
			},
			placedCreatures = placedCreatures,
			discoveredSpeciesCount = discoveredCount,
			discoveredRecipesCount = recipeCount,
			recentLineages = recentLineages,
		},
	}
end

-- Resume leger de tous les terrains actifs (envoye dans RF_GetState).
function PlotService.getAllPlotsSummary(
	getProfileByUserId: (number) -> any?,
	globalWeather: string,
	nowOverride: number?
)
	local now = nowOverride or os.time()
	local summary = {}
	for plotIdx = 1, GameConfig.MAX_PLOTS_IN_WORLD do
		local ownerId = plotOwners[plotIdx]
		if ownerId then
			local plr = Players:GetPlayerByUserId(ownerId)
			local prof = getProfileByUserId(ownerId)
			local arc = PlotService.getArcState(plotIdx)
			local effWeather = PlotService.getEffectiveWeather(plotIdx, globalWeather, now)
			local placedCount = 0
			if prof and prof.creatures then
				for _, cr in ipairs(prof.creatures) do
					if cr.slotIndex ~= nil then
						placedCount += 1
					end
				end
			end
			table.insert(summary, {
				plotIndex = plotIdx,
				userId = ownerId,
				displayName = if plr then plr.DisplayName else ("Joueur " .. tostring(ownerId)),
				placedCount = placedCount,
				effectiveWeather = effWeather,
				arcActive = arc.active,
				incubatorInZone = arc.incubatorInZone,
			})
		end
	end
	return summary
end

return PlotService
