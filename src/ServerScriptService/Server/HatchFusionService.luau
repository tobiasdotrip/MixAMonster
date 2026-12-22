--!strict
-- HatchFusionService.luau
-- Eclosion d'oeufs, previsualisation exacte et fusion atomique avec verrou par joueur,
-- deduplication requestId, rollback sur erreur, mise a jour du Carnet (codex/lineageLog/clues)
-- et placement automatique anti-interruption de revenus.
-- Conforme a docs/CONTRACTS.md §3, §4, §5 et §7.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Genetics = require(Shared:WaitForChild("Genetics"))

export type ServiceResponse = {
	ok: boolean,
	code: string,
	data: any?,
}

type RequestCache = {
	order: { string },
	map: { [string]: ServiceResponse },
}

local MAX_CACHED_REQUESTS = 128

local HatchFusionService = {}

local inFlightTransactions: { [number]: boolean } = {}
local requestCaches: { [number]: RequestCache } = {}
local creatureSeqCounter = 0

local function nextCreatureId(userId: number): string
	creatureSeqCounter += 1
	return string.format("cr_%d_%04d_%04x", userId, creatureSeqCounter, math.random(0, 65535))
end

local function getCachedResponse(userId: number, requestId: any): ServiceResponse?
	if typeof(requestId) ~= "string" or #requestId == 0 then
		return nil
	end
	local cache = requestCaches[userId]
	if not cache then
		return nil
	end
	return cache.map[requestId]
end

local function storeCachedResponse(userId: number, requestId: any, response: ServiceResponse)
	if typeof(requestId) ~= "string" or #requestId == 0 then
		return
	end
	local cache = requestCaches[userId]
	if not cache then
		cache = { order = {}, map = {} }
		requestCaches[userId] = cache
	end
	if cache.map[requestId] == nil then
		table.insert(cache.order, requestId)
		while #cache.order > MAX_CACHED_REQUESTS do
			local oldest = table.remove(cache.order, 1)
			if oldest then
				cache.map[oldest] = nil
			end
		end
	end
	cache.map[requestId] = response
end

function HatchFusionService.clearPlayerCache(userId: number)
	inFlightTransactions[userId] = nil
	requestCaches[userId] = nil
end

local function findFirstFreePlotSlot(profile: any): number?
	local occupied: { [number]: boolean } = {}
	for _, cr in ipairs(profile.creatures) do
		if cr.slotIndex ~= nil then
			occupied[cr.slotIndex] = true
		end
	end
	for slot = 1, profile.upgrades.plotSlots do
		if not occupied[slot] then
			return slot
		end
	end
	return nil
end

local function countMapKeys(tbl: any): number
	local n = 0
	for _ in pairs(tbl) do
		n += 1
	end
	return n
end

-- Met a jour les indices debloques du Carnet selon les regles de ContentTables.json.
local function refreshCodexClues(profile: any)
	local codex = profile.codex
	local disc = codex.discoveredSpecies
	local clues = codex.clues

	clues.clue_first_hatch = true

	local discCount = countMapKeys(disc)
	if discCount >= 2 then
		clues.clue_rec_pinflamme = true
	end
	if profile.tutorial.firstFusionDone == true then
		clues.clue_arc_electric = true
		clues.clue_blizzard_frozen = true
	end
	if disc.givreau then
		clues.clue_rec_vapeurix = true
	end
	if disc.pinflamme and disc.voltine then
		clues.clue_rec_pyrotonnerre = true
	end
	if disc.ferroc then
		clues.clue_rec_foudroche = true
	end
	if disc.lumelle then
		clues.clue_rec_sylvamp = true
	end
	if disc.sylvamp or disc.vapeurix then
		clues.clue_rec_astralys = true
	end

	-- Compter le nombre total de types de mutations rencontres dans le carnet
	local seenMutations: { [string]: boolean } = {}
	for _, spEntry in pairs(disc) do
		if spEntry.mutationsSeen then
			for mId, flag in pairs(spEntry.mutationsSeen) do
				if flag == true then
					seenMutations[mId] = true
				end
			end
		end
	end
	if countMapKeys(seenMutations) >= 2 then
		clues.clue_multi_mutation = true
	end
end

-- Enregistre une decouverte dans codex (discoveredSpecies, discoveredRecipes, lineageLog FIFO 200, clues).
local function recordDiscovery(
	profile: any,
	creature: any,
	now: number,
	recipeId: string?
): (boolean, boolean)
	local codex = profile.codex
	local spId = creature.speciesId
	local isNewSpecies = codex.discoveredSpecies[spId] == nil

	local spEntry = codex.discoveredSpecies[spId]
	if not spEntry then
		spEntry = {
			firstSeenAt = now,
			count = 0,
			mutationsSeen = {},
			sizesSeen = {},
			highestGeneration = creature.generation,
		}
		codex.discoveredSpecies[spId] = spEntry
	end

	spEntry.count += 1
	for _, mId in ipairs(creature.mutations) do
		spEntry.mutationsSeen[mId] = true
	end
	spEntry.sizesSeen[creature.size] = true
	if creature.generation > spEntry.highestGeneration then
		spEntry.highestGeneration = creature.generation
	end

	local isNewRecipe = false
	if recipeId and GameConfig.RECIPES[recipeId] then
		if not codex.discoveredRecipes[recipeId] then
			codex.discoveredRecipes[recipeId] = true
			isNewRecipe = true
		end
	end

	-- Journal de lignee pour les hybrides / creatures remarquables (plafonnement 200 FIFO)
	local spDef = GameConfig.SPECIES[spId]
	local isNotable = (creature.generation >= 2)
		or (#creature.mutations >= 1)
		or (creature.size == "Titanic")
		or (spDef ~= nil and spDef.category ~= "base")

	if isNotable then
		codex.lineageLog[creature.id] = {
			speciesId = spId,
			parentSpecies = table.clone(creature.parentSpecies),
			parentIds = table.clone(creature.parentIds),
			mutations = table.clone(creature.mutations),
			size = creature.size,
			generation = creature.generation,
			createdAt = now,
		}

		-- Enforce FIFO 200 cap
		local entries: { { id: string, createdAt: number } } = {}
		for id, e in pairs(codex.lineageLog) do
			table.insert(entries, { id = id, createdAt = e.createdAt or 0 })
		end
		if #entries > GameConfig.LINEAGE_LOG_MAX then
			table.sort(entries, function(a, b)
				return a.createdAt < b.createdAt
			end)
			local toRemove = #entries - GameConfig.LINEAGE_LOG_MAX
			for i = 1, toRemove do
				codex.lineageLog[entries[i].id] = nil
			end
		end
	end

	if creature.arcCharged == true then
		codex.clues.clue_arc_electric = true
	end
	refreshCodexClues(profile)

	return isNewSpecies, isNewRecipe
end

local function buildAnnouncementIfNotable(
	displayName: string,
	creature: any,
	isNewSpecies: boolean
): (boolean, string?)
	local spDef = GameConfig.SPECIES[creature.speciesId]
	if not spDef then
		return false, nil
	end

	local hasVoid = false
	local hasGalaxy = false
	for _, mId in ipairs(creature.mutations) do
		if mId == "Void" then
			hasVoid = true
		elseif mId == "Galaxy" then
			hasGalaxy = true
		end
	end

	local isHybrid = spDef.category == "hybrid_t1" or spDef.category == "hybrid_t2"
	if hasVoid or hasGalaxy or #creature.mutations >= 3 or (isHybrid and isNewSpecies) or (isHybrid and creature.size == "Titanic") then
		local mutLabels: { string } = {}
		for _, mId in ipairs(creature.mutations) do
			local mDef = GameConfig.MUTATIONS[mId]
			if mDef then
				table.insert(mutLabels, mDef.icon .. " " .. mDef.nameFr)
			end
		end
		local suffix = if #mutLabels > 0 then (" [" .. table.concat(mutLabels, " + ") .. "]") else ""
		local sizePrefix = if creature.size == "Titanic" then "Titanesque " else ""
		local msg = string.format("%s a découvert %s%s%s !", displayName, sizePrefix, spDef.nameFr, suffix)
		return true, msg
	end

	return false, nil
end

-- Eclosion autoritaire d'un oeuf pret.
function HatchFusionService.hatchEgg(
	player: Player,
	profile: any,
	eggInstanceId: string,
	requestId: string?,
	context: any?
): ServiceResponse
	local userId = player.UserId
	local cached = getCachedResponse(userId, requestId)
	if cached then
		return cached
	end

	if typeof(eggInstanceId) ~= "string" or #eggInstanceId == 0 then
		return { ok = false, code = "ERR_INVALID_EGG" }
	end

	if inFlightTransactions[userId] then
		return { ok = false, code = "ERR_BUSY" }
	end
	inFlightTransactions[userId] = true

	local okCall, resultOrErr = pcall(function(): ServiceResponse
		local ctx = context or {}
		local now = (ctx.now or os.time()) :: number
		local effectiveWeather = (ctx.effectiveWeather or "clear") :: string

		local eggIdx: number? = nil
		local eggObj: any = nil
		for i, e in ipairs(profile.pendingEggs) do
			if e.eggInstanceId == eggInstanceId then
				eggIdx = i
				eggObj = e
				break
			end
		end

		if not eggIdx or not eggObj then
			return { ok = false, code = "ERR_EGG_NOT_FOUND" }
		end
		if eggObj.placedInIncubator == nil then
			return { ok = false, code = "ERR_EGG_NOT_INCUBATING" }
		end
		if (eggObj.readyAt or 0) > now then
			return {
				ok = false,
				code = "ERR_EGG_NOT_READY",
				data = { remainingSeconds = eggObj.readyAt - now },
			}
		end

		local incSlot = eggObj.placedInIncubator :: number
		local arcCharged = (eggObj.arcChargedSnapshot == true) or (ctx.arcChargedForIncubator == true)
		local inZone2 = (incSlot == 2)

		local rolled = Genetics.rollHatch(eggObj.eggId, {
			weather = effectiveWeather,
			arcCharged = arcCharged,
			incubatorLevel = profile.upgrades.incubatorLevel,
			inZone2 = inZone2,
			guaranteedSpecies = eggObj.guaranteedSpecies,
		}, ctx.rngFunc)

		-- Snapshot avant mutation pour rollback atomique si erreur interne
		local savedEggs = table.clone(profile.pendingEggs)
		local savedCreatures = table.clone(profile.creatures)
		local savedTutorialStep = profile.tutorial.step

		-- Consommation de l'oeuf
		table.remove(profile.pendingEggs, eggIdx)

		local okMut, mutErr = pcall(function()
			-- Placement automatique sur le premier slot libre ou en inventaire (aucune perte !)
			local freeSlot = findFirstFreePlotSlot(profile)
			local placementStatus = if freeSlot ~= nil then "PLACED_ON_PLOT" else "INVENTORY_PLOT_FULL"

			local newCreature = {
				id = nextCreatureId(userId),
				speciesId = rolled.speciesId,
				mutations = rolled.mutations,
				size = rolled.size,
				generation = 1,
				parentIds = {},
				parentSpecies = {},
				locked = false,
				slotIndex = freeSlot,
				hatchedAt = now,
				originWeather = rolled.originWeather,
				arcCharged = rolled.arcCharged,
			}
			table.insert(profile.creatures, newCreature)

			local isNewSpecies = recordDiscovery(profile, newCreature, now, nil)

			-- Progression tutoriel non bloquante (active automatiquement le 2e oeuf gratuit apres le 1er)
			if profile.tutorial.step == 0 then
				profile.tutorial.step = 1
				for _, pending in ipairs(profile.pendingEggs) do
					if pending.placedInIncubator == nil then
						pending.placedInIncubator = 1
						pending.readyAt = now + 8
						break
					end
				end
			elseif profile.tutorial.step == 1 then
				profile.tutorial.step = 2
			end

			local shouldAnnounce, announcementText = buildAnnouncementIfNotable(player.DisplayName, newCreature, isNewSpecies)

			local resp: ServiceResponse = {
				ok = true,
				code = if placementStatus == "INVENTORY_PLOT_FULL" then "INVENTORY_PLOT_FULL" else "OK",
				data = {
					creature = newCreature,
					placementStatus = placementStatus,
					isNewSpecies = isNewSpecies,
					tutorialStep = profile.tutorial.step,
					shouldAnnounce = shouldAnnounce,
					announcementText = announcementText,
				},
			}
			storeCachedResponse(userId, requestId, resp)
			error({ __hatchResult = resp })
		end)

		if not okMut and typeof(mutErr) == "table" and mutErr.__hatchResult then
			return mutErr.__hatchResult
		end
		-- Rollback complet en cas d'erreur technique
		profile.pendingEggs = savedEggs
		profile.creatures = savedCreatures
		profile.tutorial.step = savedTutorialStep
		return { ok = false, code = "ERR_INTERNAL_ROLLBACK" }
	end)

	inFlightTransactions[userId] = nil
	if not okCall then
		warn("[HatchFusionService] Erreur interne hatchEgg:", tostring(resultOrErr))
		return { ok = false, code = "ERR_INTERNAL" }
	end
	return resultOrErr
end

local function findCreatureAndIndex(profile: any, creatureId: string): (any?, number?)
	for i, cr in ipairs(profile.creatures) do
		if cr.id == creatureId then
			return cr, i
		end
	end
	return nil, nil
end

local function isTraitEligible(parentA: any, parentB: any, trait: string): boolean
	local available = Genetics.getAvailableStabilizeTraits(parentA, parentB)
	for _, t in ipairs(available) do
		if t == trait then
			return true
		end
	end
	return false
end

-- Previsualisation exacte serveur avant confirmation de fusion.
function HatchFusionService.previewFusion(
	_player: Player,
	profile: any,
	parentIdA: string,
	parentIdB: string,
	stabilizedTrait: string?,
	context: any?
): ServiceResponse
	if typeof(parentIdA) ~= "string" or typeof(parentIdB) ~= "string" then
		return { ok = false, code = "ERR_INVALID_PARENTS" }
	end
	if parentIdA == parentIdB then
		return { ok = false, code = "ERR_SAME_PARENT" }
	end

	local parentA = findCreatureAndIndex(profile, parentIdA)
	local parentB = findCreatureAndIndex(profile, parentIdB)
	if not parentA or not parentB then
		return { ok = false, code = "ERR_PARENT_NOT_FOUND" }
	end

	local ctx = context or {}
	local effectiveWeather = (ctx.effectiveWeather or "clear") :: string
	local plotArcActive = ctx.plotArcActive == true

	if stabilizedTrait ~= nil then
		if typeof(stabilizedTrait) ~= "string" then
			return { ok = false, code = "ERR_INVALID_STABILIZED_TRAIT" }
		end
		if profile.upgrades.traitStabilizer ~= true or (profile.upgrades.stabilizerTier or 0) < 1 then
			return { ok = false, code = "ERR_STABILIZER_LOCKED" }
		end
		if not isTraitEligible(parentA, parentB, stabilizedTrait) then
			return { ok = false, code = "ERR_INVALID_STABILIZED_TRAIT" }
		end
	end

	local preview = Genetics.computeFusionPreview(parentA, parentB, {
		isFirstFusion = profile.tutorial.firstFusionDone ~= true,
		weather = effectiveWeather,
		arcCharged = plotArcActive,
		plotArcActive = plotArcActive,
		effectiveWeather = effectiveWeather,
		incubatorLevel = profile.upgrades.incubatorLevel,
		inZone2 = profile.upgrades.dualMutationZone == true,
		stabilizedTrait = stabilizedTrait,
		discoveredSpecies = profile.codex.discoveredSpecies,
		discoveredRecipes = profile.codex.discoveredRecipes,
		profile = profile,
	})

	local lockedParentIds: { string } = {}
	if parentA.locked == true then
		table.insert(lockedParentIds, parentA.id)
	end
	if parentB.locked == true then
		table.insert(lockedParentIds, parentB.id)
	end
	if #lockedParentIds > 0 then
		return {
			ok = true,
			code = "ERR_PARENT_LOCKED",
			data = {
				canFuse = false,
				lockedParentIds = lockedParentIds,
				lockWarning = "Un des parents sélectionnés est verrouillé (favori). Déverrouillez-le avant de fusionner.",
				preview = preview,
			},
		}
	end

	local stabCostBig = BigInt.fromString(preview.stabilizationCost)
	local balBig = BigInt.fromString(profile.coins)
	local canAffordStabilization = BigInt.gte(balBig, stabCostBig)

	return {
		ok = true,
		code = if canAffordStabilization then "OK" else "ERR_INSUFFICIENT_COINS",
		data = {
			canFuse = canAffordStabilization,
			canAffordStabilization = canAffordStabilization,
			lockedParentIds = {},
			preview = preview,
		},
	}
end

-- Fusion atomique de deux parents avec rollback complet en cas d'erreur interne.
function HatchFusionService.fuseCreatures(
	player: Player,
	profile: any,
	parentIdA: string,
	parentIdB: string,
	stabilizedTrait: string?,
	confirmed: boolean,
	requestId: string?,
	context: any?
): ServiceResponse
	local userId = player.UserId
	local cached = getCachedResponse(userId, requestId)
	if cached then
		return cached
	end

	if confirmed ~= true then
		return { ok = false, code = "ERR_CONFIRMATION_REQUIRED" }
	end
	if typeof(parentIdA) ~= "string" or typeof(parentIdB) ~= "string" then
		return { ok = false, code = "ERR_INVALID_PARENTS" }
	end
	if parentIdA == parentIdB then
		return { ok = false, code = "ERR_SAME_PARENT" }
	end

	if inFlightTransactions[userId] then
		return { ok = false, code = "ERR_BUSY" }
	end
	inFlightTransactions[userId] = true

	-- Snapshot pour rollback complet en cas d'exception inattendue
	local snapshotCoins = profile.coins
	local snapshotCreatures = table.clone(profile.creatures)
	local snapshotTutStep = profile.tutorial.step
	local snapshotFirstFusion = profile.tutorial.firstFusionDone

	local okCall, resultOrErr = pcall(function(): ServiceResponse
		local ctx = context or {}
		local now = (ctx.now or os.time()) :: number
		local effectiveWeather = (ctx.effectiveWeather or "clear") :: string
		local plotArcActive = ctx.plotArcActive == true

		local parentA, idxA = findCreatureAndIndex(profile, parentIdA)
		local parentB, idxB = findCreatureAndIndex(profile, parentIdB)
		if not parentA or not parentB or not idxA or not idxB then
			return { ok = false, code = "ERR_PARENT_NOT_FOUND" }
		end
		if parentA.locked == true or parentB.locked == true then
			return { ok = false, code = "ERR_PARENT_LOCKED" }
		end

		local feeBig = BigInt.zero()
		if stabilizedTrait ~= nil then
			if typeof(stabilizedTrait) ~= "string" then
				return { ok = false, code = "ERR_INVALID_STABILIZED_TRAIT" }
			end
			if profile.upgrades.traitStabilizer ~= true or (profile.upgrades.stabilizerTier or 0) < 1 then
				return { ok = false, code = "ERR_STABILIZER_LOCKED" }
			end
			if not isTraitEligible(parentA, parentB, stabilizedTrait) then
				return { ok = false, code = "ERR_INVALID_STABILIZED_TRAIT" }
			end
			local activeInc = Genetics.computeTotalPlotIncomePerSec(profile, {
				plotArcActive = plotArcActive,
				effectiveWeather = effectiveWeather,
			})
			feeBig = Genetics.computeStabilizationFee(profile, activeInc)
			local balBig = BigInt.fromString(profile.coins)
			if not BigInt.gte(balBig, feeBig) then
				return { ok = false, code = "ERR_INSUFFICIENT_COINS" }
			end
		end

		local rolled = Genetics.rollFusion(parentA, parentB, {
			isFirstFusion = profile.tutorial.firstFusionDone ~= true,
			weather = effectiveWeather,
			arcCharged = plotArcActive,
			plotArcActive = plotArcActive,
			effectiveWeather = effectiveWeather,
			incubatorLevel = profile.upgrades.incubatorLevel,
			inZone2 = profile.upgrades.dualMutationZone == true,
			stabilizedTrait = stabilizedTrait,
			discoveredSpecies = profile.codex.discoveredSpecies,
			discoveredRecipes = profile.codex.discoveredRecipes,
			profile = profile,
		}, ctx.rngFunc)

		-- Debit atomique du cout de stabilisation
		if not BigInt.isZero(feeBig) then
			local nextBal = BigInt.sub(BigInt.fromString(profile.coins), feeBig)
			profile.coins = BigInt.toString(nextBal)
		end

		-- Retenir un slot libere par les parents pour garantir la continuite des revenus
		local preferredSlot: number? = parentA.slotIndex or parentB.slotIndex

		-- Consommation atomique des deux parents (retirer l'index le plus eleve en premier)
		if idxA > idxB then
			table.remove(profile.creatures, idxA)
			table.remove(profile.creatures, idxB)
		else
			table.remove(profile.creatures, idxB)
			table.remove(profile.creatures, idxA)
		end

		-- Placement automatique du descendant sur le slot libere ou premier slot libre
		local assignedSlot: number? = nil
		if preferredSlot ~= nil and preferredSlot >= 1 and preferredSlot <= profile.upgrades.plotSlots then
			assignedSlot = preferredSlot
		else
			assignedSlot = findFirstFreePlotSlot(profile)
		end
		local placementStatus = if assignedSlot ~= nil then "PLACED_ON_PLOT" else "INVENTORY_PLOT_FULL"

		local childCreature = {
			id = nextCreatureId(userId),
			speciesId = rolled.speciesId,
			mutations = rolled.mutations,
			size = rolled.size,
			generation = rolled.generation,
			parentIds = rolled.parentIds,
			parentSpecies = rolled.parentSpecies,
			locked = false,
			slotIndex = assignedSlot,
			hatchedAt = now,
			originWeather = rolled.originWeather,
			arcCharged = rolled.arcCharged,
			stabilizedTrait = rolled.stabilizedTrait,
		}
		table.insert(profile.creatures, childCreature)

		local recipeWonId: string? = nil
		if rolled.recipeId then
			local recDef = GameConfig.RECIPES[rolled.recipeId]
			if recDef and recDef.resultSpeciesId == childCreature.speciesId then
				recipeWonId = rolled.recipeId
			end
		end

		if profile.tutorial.firstFusionDone ~= true then
			profile.tutorial.firstFusionDone = true
			if profile.tutorial.step < 3 then
				profile.tutorial.step = 3
			end
		end

		local isNewSpecies, isNewRecipe = recordDiscovery(profile, childCreature, now, recipeWonId)
		local shouldAnnounce, announcementText = buildAnnouncementIfNotable(player.DisplayName, childCreature, isNewSpecies)

		local resp: ServiceResponse = {
			ok = true,
			code = "OK",
			data = {
				creature = childCreature,
				consumedParentIds = { parentIdA, parentIdB },
				placementStatus = placementStatus,
				recipeId = recipeWonId,
				isNewSpecies = isNewSpecies,
				isNewRecipe = isNewRecipe,
				stabilizationFeePaid = BigInt.toString(feeBig),
				coins = profile.coins,
				tutorialStep = profile.tutorial.step,
				shouldAnnounce = shouldAnnounce,
				announcementText = announcementText,
			},
		}
		storeCachedResponse(userId, requestId, resp)
		return resp
	end)

	inFlightTransactions[userId] = nil

	if not okCall then
		-- Rollback complet des parents, du solde et du tutoriel
		profile.coins = snapshotCoins
		profile.creatures = snapshotCreatures
		profile.tutorial.step = snapshotTutStep
		profile.tutorial.firstFusionDone = snapshotFirstFusion
		warn("[HatchFusionService] Rollback fusion suite erreur interne:", tostring(resultOrErr))
		return { ok = false, code = "ERR_INTERNAL_ROLLBACK" }
	end

	return resultOrErr
end

return HatchFusionService
