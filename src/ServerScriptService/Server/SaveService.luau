--!strict
-- SaveService.luau
-- Persistance DataStoreService, migrations idempotentes, gains hors ligne (credit unique)
-- et export propre de l'etat joueur pour le client.
-- Conforme a docs/CONTRACTS.md §4 et §7.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Genetics = require(Shared:WaitForChild("Genetics"))

export type CreatureInstance = {
	id: string,
	speciesId: string,
	mutations: { string },
	size: string,
	generation: number,
	level: number?,
	parentIds: { string },
	parentSpecies: { string },
	locked: boolean,
	slotIndex: number?,
	hatchedAt: number,
	originWeather: string?,
	arcCharged: boolean?,
	stabilizedTrait: string?,
}

export type PendingEgg = {
	eggInstanceId: string,
	eggId: string,
	slotIndex: number?,
	quickSlot: number?,
	duration: number?,
	readyAt: number,
	guaranteedSpecies: string?,
	arcChargedSnapshot: boolean?,
}

export type PlayerProfile = {
	schemaVersion: number,
	coins: string,
	totalEarned: string,
	creatures: { CreatureInstance },
	pendingEggs: { PendingEgg },
	codex: {
		discoveredSpecies: {
			[string]: {
				firstSeenAt: number,
				count: number,
				mutationsSeen: { [string]: boolean },
				sizesSeen: { [string]: boolean },
				highestGeneration: number,
			},
		},
		discoveredRecipes: { [string]: boolean },
		clues: { [string]: boolean },
		lineageLog: {
			[string]: {
				speciesId: string,
				parentSpecies: { string },
				parentIds: { string },
				mutations: { string },
				size: string,
				generation: number,
	level: number?,
				createdAt: number,
			},
		},
	},
	upgrades: {
		plotSlots: number,
		incubatorLevel: number,
		resonanceLevel: number,
		lineageAmpLevel: number,
		dualMutationZone: boolean,
		traitStabilizer: boolean,
		dualClimateIncubator: boolean,
		stabilizerTier: number,
	},
	tutorial: {
		step: number,
		firstFusionDone: boolean,
	},
	settings: {
		muteAnnouncements: boolean,
		fastReveal: boolean,
		reducedMotion: boolean,
	},
	weatherBeaconCooldownUntil: number,
	lastSeenAt: number,
	offlineClaimedAt: number,
}

export type OfflineRewardSummary = {
	elapsedSeconds: number,
	cappedSeconds: number,
	coinsAwarded: string,
	activeIncomePerSec: string,
}

local DATASTORE_NAME = "MixAMonster_PlayerData_v1"
local KEY_PREFIX = "player_"

local SaveService = {}
SaveService.SCHEMA_VERSION = 2

local dataStore: DataStore? = nil
local useMemoryFallback = false
local studioMemoryStore: { [number]: any } = {}
local saveBlockedUsers: { [number]: boolean } = {}

local function isStudioUnpublishedError(errMsg: string): boolean
	local lower = string.lower(errMsg)
	return string.find(lower, "studio access to api services", 1, true) ~= nil
		or string.find(lower, "studio access to apis", 1, true) ~= nil
		or string.find(lower, "studioaccesstoapisnotallowed", 1, true) ~= nil
		or string.find(lower, "api access is not enabled", 1, true) ~= nil
		or string.find(lower, "from studio", 1, true) ~= nil
		or string.find(lower, "must be published", 1, true) ~= nil
		or string.find(lower, "502", 1, true) ~= nil
		or string.find(lower, "403:", 1, true) ~= nil
		or string.find(lower, "http 403", 1, true) ~= nil
end

local function ensureDataStore(): DataStore?
	if useMemoryFallback then
		return nil
	end
	if dataStore then
		return dataStore
	end
	if RunService:IsStudio() and game.GameId == 0 then
		useMemoryFallback = true
		return nil
	end
	local ok, dsOrErr = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and dsOrErr then
		dataStore = dsOrErr
		return dataStore
	end
	local errStr = tostring(dsOrErr)
	if RunService:IsStudio() and isStudioUnpublishedError(errStr) then
		useMemoryFallback = true
		return nil
	end
	warn("[SaveService] Impossible d'initialiser DataStore:", errStr)
	return nil
end

local function deepCopy(val: any): any
	if typeof(val) ~= "table" then
		return val
	end
	local copy: { [any]: any } = {}
	for k, v in pairs(val) do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function parseBigIntCanonical(val: any, fallback: string): string
	if typeof(val) == "string" then
		local parsed = BigInt.tryParse(val)
		if parsed then
			return BigInt.toString(parsed)
		end
	elseif typeof(val) == "number" then
		if val == val and val ~= math.huge and val ~= -math.huge and val >= 0 then
			local floored = math.floor(val)
			if floored <= 9_007_199_254_740_991 then
				return BigInt.toString(BigInt.fromNumber(floored))
			end
		end
	end
	return fallback
end

local function sanitizeStringArray(arr: any, maxLen: number): { string }
	local out: { string } = {}
	if typeof(arr) ~= "table" then
		return out
	end
	for i = 1, math.min(#arr, maxLen) do
		local item = arr[i]
		if typeof(item) == "string" and #item > 0 then
			table.insert(out, item)
		end
	end
	return out
end

local function clampInt(val: any, minVal: number, maxVal: number, defaultVal: number): number
	if typeof(val) ~= "number" or val ~= val or val == math.huge or val == -math.huge then
		return defaultVal
	end
	return math.clamp(math.floor(val), minVal, maxVal)
end

-- Cree un nouveau profil vierge conforme au tutoriel de depart (2 oeufs gratuits).
function SaveService.createDefaultProfile(nowOverride: number?): PlayerProfile
	local now = nowOverride or os.time()
	return {
		schemaVersion = SaveService.SCHEMA_VERSION,
		coins = "0",
		totalEarned = "0",
		creatures = {},
		pendingEggs = {
			{
				eggInstanceId = "egg_starter_1",
				eggId = "egg_meadow",
				quickSlot = 1,
				duration = 0,
				readyAt = 0,
				guaranteedSpecies = "brindille",
				arcChargedSnapshot = false,
			},
			{
				eggInstanceId = "egg_starter_2",
				eggId = "egg_meadow",
				quickSlot = 2,
				duration = 8,
				readyAt = 0,
				guaranteedSpecies = "braison",
				arcChargedSnapshot = false,
			},
		},
		codex = {
			discoveredSpecies = {},
			discoveredRecipes = {},
			clues = {
				clue_first_hatch = true,
			},
			lineageLog = {},
		},
		upgrades = {
			plotSlots = GameConfig.STARTING_PLOT_SLOTS,
			incubatorLevel = 1,
			resonanceLevel = 0,
			lineageAmpLevel = 0,
			dualMutationZone = false,
			traitStabilizer = false,
			dualClimateIncubator = false,
			stabilizerTier = 0,
		},
		tutorial = {
			step = 0,
			firstFusionDone = false,
		},
		settings = {
			muteAnnouncements = false,
			fastReveal = false,
			reducedMotion = false,
		},
		weatherBeaconCooldownUntil = 0,
		lastSeenAt = now,
		offlineClaimedAt = now,
	}
end

-- Migration idempotente vers schemaVersion = 2 (v0 et v1).
function SaveService.migrateProfile(raw: any, nowOverride: number?): PlayerProfile
	local now = nowOverride or os.time()
	if typeof(raw) ~= "table" then
		return SaveService.createDefaultProfile(now)
	end

	-- Extraction compatible v0 (legacy) et v1
	local rawCoins = if raw.coins ~= nil then raw.coins else raw.money
	local rawTotalEarned = if raw.totalEarned ~= nil then raw.totalEarned else rawCoins
	local coinsStr = parseBigIntCanonical(rawCoins, "0")
	local totalEarnedStr = parseBigIntCanonical(rawTotalEarned, coinsStr)
	-- S'assurer que totalEarned >= coins
	local coinsBig = BigInt.fromString(coinsStr)
	local totalBig = BigInt.fromString(totalEarnedStr)
	if BigInt.gt(coinsBig, totalBig) then
		totalEarnedStr = coinsStr
	end

	-- Upgrades
	local rawUp = if typeof(raw.upgrades) == "table" then raw.upgrades else {}
	local plotSlots = clampInt(
		if rawUp.plotSlots ~= nil then rawUp.plotSlots else raw.unlockedSlots,
		GameConfig.STARTING_PLOT_SLOTS,
		GameConfig.MAX_PLOT_SLOTS,
		GameConfig.STARTING_PLOT_SLOTS
	)
	local incubatorLevel = clampInt(rawUp.incubatorLevel, 1, #GameConfig.UPGRADES.incubatorLevel, 1)
	local resonanceLevel = clampInt(rawUp.resonanceLevel, 0, 50, 0)
	local lineageAmpLevel = clampInt(rawUp.lineageAmpLevel, 0, 20, 0)
	local dualMutationZone = rawUp.dualMutationZone == true
	local traitStabilizer = rawUp.traitStabilizer == true
	local dualClimateIncubator = rawUp.dualClimateIncubator == true
	local stabilizerTier = clampInt(rawUp.stabilizerTier, 0, #GameConfig.UPGRADES.stabilizerTier, 0)
	if traitStabilizer and stabilizerTier < 1 then
		stabilizerTier = 1
	elseif not traitStabilizer then
		stabilizerTier = 0
	end

	-- Creatures (validation stricte, pas de doublons de slot, pas d'arbre recursif)
	local rawCreatures = if typeof(raw.creatures) == "table"
		then raw.creatures
		elseif typeof(raw.monsters) == "table" then raw.monsters
		else {}
	local creatures: { CreatureInstance } = {}
	local usedCreatureIds: { [string]: boolean } = {}
	local occupiedSlots: { [number]: boolean } = {}

	for idx, rawCr in ipairs(rawCreatures) do
		if typeof(rawCr) == "table" then
			local speciesId = rawCr.speciesId
			if typeof(speciesId) == "string" and GameConfig.SPECIES[speciesId] then
				local crId = if typeof(rawCr.id) == "string" and #rawCr.id > 0 then rawCr.id else ("cr_mig_" .. tostring(idx))
				while usedCreatureIds[crId] do
					crId = crId .. "_dup"
				end
				usedCreatureIds[crId] = true

				local muts = Genetics.sortMutations(if typeof(rawCr.mutations) == "table" then rawCr.mutations else {})
				local size = if typeof(rawCr.size) == "string" and GameConfig.SIZES[rawCr.size] then rawCr.size else "Normal"
				local generation = clampInt(rawCr.generation, 1, 1000000, 1)
				local parentIds = sanitizeStringArray(rawCr.parentIds, 2)
				local parentSpecies = sanitizeStringArray(rawCr.parentSpecies, 2)
				local locked = rawCr.locked == true

				local slotIndex: number? = nil
				if typeof(rawCr.slotIndex) == "number" then
					local s = math.floor(rawCr.slotIndex)
					if s >= 1 and s <= plotSlots and not occupiedSlots[s] then
						occupiedSlots[s] = true
						slotIndex = s
					end
				end

				local hatchedAt = clampInt(rawCr.hatchedAt, 0, now + 86400, now)
				local originWeather: string? = if typeof(rawCr.originWeather) == "string" and GameConfig.WEATHER[rawCr.originWeather]
					then rawCr.originWeather
					else "clear"
				local arcCharged: boolean? = rawCr.arcCharged == true
				local stabilizedTrait: string? = if typeof(rawCr.stabilizedTrait) == "string"
					and (GameConfig.MUTATIONS[rawCr.stabilizedTrait] ~= nil or rawCr.stabilizedTrait == "Titanic")
					then rawCr.stabilizedTrait
					else nil

				table.insert(creatures, {
					id = crId,
					speciesId = speciesId,
					mutations = muts,
					size = size,
					generation = generation,
					level = clampInt(rawCr.level,1,GameConfig.MAX_CREATURE_LEVEL,1),
					parentIds = parentIds,
					parentSpecies = parentSpecies,
					locked = locked,
					slotIndex = slotIndex,
					hatchedAt = hatchedAt,
					originWeather = originWeather,
					arcCharged = arcCharged,
					stabilizedTrait = stabilizedTrait,
				})
			end
		end
	end

	-- Oeufs en attente
	local rawEggs = if typeof(raw.pendingEggs) == "table" then raw.pendingEggs else {}
	local pendingEggs: { PendingEgg } = {}
	local usedEggIds: { [string]: boolean } = {}
	for idx, rawEgg in ipairs(rawEggs) do
		if typeof(rawEgg) == "table" and typeof(rawEgg.eggId) == "string" and GameConfig.EGGS[rawEgg.eggId] then
			local eId = if typeof(rawEgg.eggInstanceId) == "string" and #rawEgg.eggInstanceId > 0
				then rawEgg.eggInstanceId
				else ("egg_mig_" .. tostring(idx))
			while usedEggIds[eId] do
				eId = eId .. "_dup"
			end
			usedEggIds[eId] = true

			local slot = rawEgg.slotIndex
			local legacy = rawEgg.placedInIncubator ~= nil
			local readyAt = clampInt(rawEgg.readyAt, 0, now + 86400 * 30, now)
			local duration = clampInt(
				rawEgg.duration,
				0,
				86400 * 30,
				if eId == "egg_starter_2" then 8 else GameConfig.EGGS[rawEgg.eggId].incubationSeconds
			)
			if legacy then
				-- Conserver le temps déjà écoulé et ne jamais expulser une créature.
				duration = math.max(0, readyAt - now)
				slot = nil
				for i = 1, plotSlots do
					if not occupiedSlots[i] then
						slot = i
						break
					end
				end
			end
			local key = nil
			if
				typeof(slot) == "number"
				and slot % 1 == 0
				and slot >= 1
				and slot <= plotSlots
				and not occupiedSlots[slot]
			then
				occupiedSlots[slot] = true
			else
				slot = nil
				readyAt = 0
				key = GameConfig.freeEggKey(pendingEggs)
				local preferred = rawEgg.quickSlot
				if
					typeof(preferred) == "number"
					and preferred % 1 == 0
					and preferred >= 1
					and preferred <= GameConfig.EGG_BAR_SIZE
				then
					for _, pending in pendingEggs do
						if pending.quickSlot == preferred then
							preferred = nil
							break
						end
					end
					key = preferred or key
				end
			end
			local guarSp: string? = if typeof(rawEgg.guaranteedSpecies) == "string" and GameConfig.SPECIES[rawEgg.guaranteedSpecies]
				then rawEgg.guaranteedSpecies
				else nil

			table.insert(pendingEggs, {
				eggInstanceId = eId,
				eggId = rawEgg.eggId,
				slotIndex=slot,
				quickSlot=key,
				duration=duration,
				readyAt = readyAt,
				guaranteedSpecies = guarSp,
				arcChargedSnapshot = rawEgg.arcChargedSnapshot == true,
			})
		end
	end

	-- Codex
	local rawCodex = if typeof(raw.codex) == "table" then raw.codex else {}
	local discoveredSpecies: { [string]: any } = {}
	local rawDisc = if typeof(rawCodex.discoveredSpecies) == "table"
		then rawCodex.discoveredSpecies
		elseif typeof(raw.speciesSeen) == "table" then raw.speciesSeen
		else {}

	for spId, entry in pairs(rawDisc) do
		if typeof(spId) == "string" and GameConfig.SPECIES[spId] then
			if typeof(entry) == "table" then
				local mutsSeen: { [string]: boolean } = {}
				if typeof(entry.mutationsSeen) == "table" then
					for mId, flag in pairs(entry.mutationsSeen) do
						if GameConfig.MUTATIONS[mId] and flag == true then
							mutsSeen[mId] = true
						end
					end
				end
				local sizesSeen: { [string]: boolean } = {}
				if typeof(entry.sizesSeen) == "table" then
					for szId, flag in pairs(entry.sizesSeen) do
						if GameConfig.SIZES[szId] and flag == true then
							sizesSeen[szId] = true
						end
					end
				end
				discoveredSpecies[spId] = {
					firstSeenAt = clampInt(entry.firstSeenAt, 0, now + 86400, now),
					count = clampInt(entry.count, 1, 1000000000, 1),
					mutationsSeen = mutsSeen,
					sizesSeen = sizesSeen,
					highestGeneration = clampInt(entry.highestGeneration, 1, 1000000, 1),
				}
			elseif entry == true then
				-- Format legacy v0 : speciesSeen = { brindille = true }
				discoveredSpecies[spId] = {
					firstSeenAt = now,
					count = 1,
					mutationsSeen = {},
					sizesSeen = { Normal = true },
					highestGeneration = 1,
				}
			end
		end
	end

	-- Completer discoveredSpecies depuis les creatures possedees si absent
	for _, cr in ipairs(creatures) do
		local d = discoveredSpecies[cr.speciesId]
		if not d then
			d = {
				firstSeenAt = cr.hatchedAt,
				count = 1,
				mutationsSeen = {},
				sizesSeen = {},
				highestGeneration = cr.generation,
			}
			discoveredSpecies[cr.speciesId] = d
		end
		for _, mId in ipairs(cr.mutations) do
			d.mutationsSeen[mId] = true
		end
		d.sizesSeen[cr.size] = true
		if cr.generation > d.highestGeneration then
			d.highestGeneration = cr.generation
		end
	end

	local discoveredRecipes: { [string]: boolean } = {}
	if typeof(rawCodex.discoveredRecipes) == "table" then
		for recId, flag in pairs(rawCodex.discoveredRecipes) do
			if GameConfig.RECIPES[recId] and flag == true then
				discoveredRecipes[recId] = true
			end
		end
	end

	local clues: { [string]: boolean } = {}
	if typeof(rawCodex.clues) == "table" then
		for clueId, flag in pairs(rawCodex.clues) do
			if GameConfig.CLUES[clueId] and flag == true then
				clues[clueId] = true
			end
		end
	end
	clues.clue_first_hatch = true

	-- LineageLog (plafonne a 200 entrees FIFO)
	local lineageLog: { [string]: any } = {}
	local lineageEntries: { { id: string, createdAt: number, data: any } } = {}
	if typeof(rawCodex.lineageLog) == "table" then
		for crId, entry in pairs(rawCodex.lineageLog) do
			if typeof(crId) == "string" and typeof(entry) == "table" and GameConfig.SPECIES[entry.speciesId] then
				local createdAt = clampInt(entry.createdAt, 0, now + 86400, now)
				table.insert(lineageEntries, {
					id = crId,
					createdAt = createdAt,
					data = {
						speciesId = entry.speciesId,
						parentSpecies = sanitizeStringArray(entry.parentSpecies, 2),
						parentIds = sanitizeStringArray(entry.parentIds, 2),
						mutations = Genetics.sortMutations(if typeof(entry.mutations) == "table" then entry.mutations else {}),
						size = if typeof(entry.size) == "string" and GameConfig.SIZES[entry.size] then entry.size else "Normal",
						generation = clampInt(entry.generation, 1, 1000000, 1),
						createdAt = createdAt,
					},
				})
			end
		end
	end
	if #lineageEntries > GameConfig.LINEAGE_LOG_MAX then
		table.sort(lineageEntries, function(a, b)
			return a.createdAt > b.createdAt
		end)
	end
	for i = 1, math.min(#lineageEntries, GameConfig.LINEAGE_LOG_MAX) do
		local item = lineageEntries[i]
		lineageLog[item.id] = item.data
	end

	-- Tutoriel & reglages
	local rawTut = if typeof(raw.tutorial) == "table" then raw.tutorial else {}
	local firstFusionDone = rawTut.firstFusionDone == true
	local defaultTutStep = if firstFusionDone then 3 elseif #creatures >= 2 then 2 elseif #creatures == 1 then 1 else 0
	local tutStep = clampInt(rawTut.step, 0, 3, defaultTutStep)
	if firstFusionDone and tutStep < 3 then
		tutStep = 3
	end

	local rawSettings = if typeof(raw.settings) == "table" then raw.settings else {}
	local settings = {
		muteAnnouncements = rawSettings.muteAnnouncements == true,
		fastReveal = rawSettings.fastReveal == true,
		reducedMotion = rawSettings.reducedMotion == true,
	}

	local beaconCd = clampInt(raw.weatherBeaconCooldownUntil, 0, now + 86400, 0)
	local lastSeenAt = clampInt(raw.lastSeenAt, 0, now, now)
	local offlineClaimedAt = clampInt(raw.offlineClaimedAt, 0, now, lastSeenAt)

	return {
		schemaVersion = SaveService.SCHEMA_VERSION,
		coins = coinsStr,
		totalEarned = totalEarnedStr,
		creatures = creatures,
		pendingEggs = pendingEggs,
		codex = {
			discoveredSpecies = discoveredSpecies,
			discoveredRecipes = discoveredRecipes,
			clues = clues,
			lineageLog = lineageLog,
		},
		upgrades = {
			plotSlots = plotSlots,
			incubatorLevel = incubatorLevel,
			resonanceLevel = resonanceLevel,
			lineageAmpLevel = lineageAmpLevel,
			dualMutationZone = dualMutationZone,
			traitStabilizer = traitStabilizer,
			dualClimateIncubator = dualClimateIncubator,
			stabilizerTier = stabilizerTier,
		},
		tutorial = {
			step = tutStep,
			firstFusionDone = firstFusionDone,
		},
		settings = settings,
		weatherBeaconCooldownUntil = beaconCd,
		lastSeenAt = lastSeenAt,
		offlineClaimedAt = offlineClaimedAt,
	}
end

-- Calcule et applique les gains hors ligne UNE SEULE FOIS a partir du temps serveur.
function SaveService.computeAndApplyOfflineReward(profile: PlayerProfile, nowOverride: number?): OfflineRewardSummary?
	local now = nowOverride or os.time()
	local lastMark = math.max(profile.lastSeenAt or now, profile.offlineClaimedAt or 0)
	local elapsed = now - lastMark
	if elapsed < GameConfig.OFFLINE_MIN_SECONDS then
		return nil
	end

	local cappedSeconds = math.min(elapsed, GameConfig.OFFLINE_CAP_SECONDS)
	local activePerSec = Genetics.computeTotalPlotIncomePerSec(profile, {
		plotArcActive = false,
		effectiveWeather = "clear",
	})
	if BigInt.isZero(activePerSec) then
		profile.offlineClaimedAt = now
		profile.lastSeenAt = now
		return nil
	end

	local rawTotal = BigInt.mulSmall(activePerSec, cappedSeconds)
	local reward = BigInt.mulDivFloor(rawTotal, GameConfig.OFFLINE_RATE_NUM, GameConfig.OFFLINE_RATE_DEN)
	profile.offlineClaimedAt = now
	profile.lastSeenAt = now

	if BigInt.isZero(reward) then
		return nil
	end

	local newCoins = BigInt.add(BigInt.fromString(profile.coins), reward)
	local newTotal = BigInt.add(BigInt.fromString(profile.totalEarned), reward)
	profile.coins = BigInt.toString(newCoins)
	profile.totalEarned = BigInt.toString(newTotal)

	return {
		elapsedSeconds = elapsed,
		cappedSeconds = cappedSeconds,
		coinsAwarded = BigInt.toString(reward),
		activeIncomePerSec = BigInt.toString(activePerSec),
	}
end

function SaveService.isSaveBlocked(userId: number): boolean
	return saveBlockedUsers[userId] == true
end

-- Charge le profil joueur. En cas d'erreur DataStore reelle, bloque la sauvegarde pour ne jamais ecraser les donnees cloud.
function SaveService.loadProfile(player: Player): (PlayerProfile, boolean)
	local userId = player.UserId
	local now = os.time()
	saveBlockedUsers[userId] = nil

	local ds = ensureDataStore()
	if not ds then
		if useMemoryFallback then
			local cached = studioMemoryStore[userId]
			if cached then
				return SaveService.migrateProfile(deepCopy(cached), now), false
			end
			local fresh = SaveService.createDefaultProfile(now)
			studioMemoryStore[userId] = deepCopy(fresh)
			return fresh, false
		end
		-- DataStore indisponible en production -> bloquer la sauvegarde pour ne pas ecraser !
		saveBlockedUsers[userId] = true
		warn("[SaveService] DataStore indisponible pour userId=" .. tostring(userId) .. " : sauvegarde bloquee.")
		return SaveService.createDefaultProfile(now), true
	end

	local key = KEY_PREFIX .. tostring(userId)
	local ok, dataOrErr = pcall(function()
		return ds:GetAsync(key)
	end)

	if not ok then
		local errStr = tostring(dataOrErr)
		if RunService:IsStudio() and isStudioUnpublishedError(errStr) then
			useMemoryFallback = true
			local cached = studioMemoryStore[userId]
			if cached then
				return SaveService.migrateProfile(deepCopy(cached), now), false
			end
			local fresh = SaveService.createDefaultProfile(now)
			studioMemoryStore[userId] = deepCopy(fresh)
			return fresh, false
		end
		-- Erreur reelle de lecture : ne JAMAIS ecraser a la deconnexion !
		saveBlockedUsers[userId] = true
		warn("[SaveService] Echec lecture DataStore pour userId=" .. tostring(userId) .. ":", errStr)
		return SaveService.createDefaultProfile(now), true
	end

	if dataOrErr == nil then
		return SaveService.createDefaultProfile(now), false
	end

	if typeof(dataOrErr) ~= "table" then
		-- Donnee corrompue : ne pas ecraser les donnees brutes en base
		saveBlockedUsers[userId] = true
		warn("[SaveService] Donnee sauvegardee corrompue pour userId=" .. tostring(userId) .. " : sauvegarde bloquee.")
		return SaveService.createDefaultProfile(now), true
	end

	-- Detection de corruption partielle critique (ex. solde illisible / NaN / creatures non-table)
	local rawCoins = dataOrErr.coins
	local coinsCorrupt = false
	if rawCoins ~= nil then
		if typeof(rawCoins) == "string" then
			local parsed = BigInt.tryParse(rawCoins)
			if not parsed then
				coinsCorrupt = true
			end
		elseif typeof(rawCoins) == "number" then
			if rawCoins ~= rawCoins or rawCoins == math.huge or rawCoins == -math.huge or rawCoins < 0 then
				coinsCorrupt = true
			end
		else
			coinsCorrupt = true
		end
	end
	local creaturesCorrupt = dataOrErr.creatures ~= nil and typeof(dataOrErr.creatures) ~= "table"
	if coinsCorrupt or creaturesCorrupt then
		saveBlockedUsers[userId] = true
		warn("[SaveService] Table sauvegardee partiellement corrompue pour userId=" .. tostring(userId) .. " : sauvegarde bloquee.")
		return SaveService.createDefaultProfile(now), true
	end

	local profile = SaveService.migrateProfile(dataOrErr, now)
	return profile, false
end

-- Sauvegarde atomique via UpdateAsync (ne fait rien si saveBlocked).
function SaveService.saveProfile(player: Player, profile: PlayerProfile, _isShutdown: boolean?): boolean
	local userId = player.UserId
	if saveBlockedUsers[userId] then
		warn("[SaveService] Sauvegarde ignoree (saveBlocked=true) pour userId=" .. tostring(userId))
		return false
	end

	local now = os.time()
	profile.lastSeenAt = now
	profile.schemaVersion = SaveService.SCHEMA_VERSION

	local ds = ensureDataStore()
	if not ds then
		if useMemoryFallback then
			studioMemoryStore[userId] = deepCopy(profile)
			return true
		end
		return false
	end

	local key = KEY_PREFIX .. tostring(userId)
	local snapshot = deepCopy(profile)
	local ok, err = pcall(function()
		ds:UpdateAsync(key, function(oldData)
			-- Protection supplementaire : si un profil existant avait une version de schema plus recente, ne pas l'ecraser
			if typeof(oldData) == "table" and typeof(oldData.schemaVersion) == "number" and oldData.schemaVersion > SaveService.SCHEMA_VERSION then
				return oldData
			end
			return snapshot
		end)
	end)

	if not ok then
		local errStr = tostring(err)
		if RunService:IsStudio() and isStudioUnpublishedError(errStr) then
			useMemoryFallback = true
			studioMemoryStore[userId] = snapshot
			return true
		end
		warn("[SaveService] Echec sauvegarde DataStore pour userId=" .. tostring(userId) .. ":", errStr)
		return false
	end

	return true
end

function SaveService.clearRuntimeFlags(userId: number)
	saveBlockedUsers[userId] = nil
end

-- Calcule les prochains couts d'upgrades pour affichage client autoritaire.
local function buildNextUpgradeCosts(profile: PlayerProfile): { [string]: string? }
	local up = profile.upgrades
	local costs: { [string]: string? } = {}

	-- plotSlots
	if up.plotSlots < GameConfig.MAX_PLOT_SLOTS then
		local targetSlots = up.plotSlots + 1
		for _, row in ipairs(GameConfig.UPGRADES.plotSlots) do
			if row.slotCount == targetSlots then
				costs.plotSlots = row.cost
				break
			end
		end
	end

	-- incubatorLevel
	local nextInc = GameConfig.UPGRADES.incubatorLevel[up.incubatorLevel + 1]
	if nextInc then
		costs.incubatorLevel = nextInc.cost
	end

	-- lineageAmpLevel
	local nextLa = GameConfig.UPGRADES.lineageAmpLevel[up.lineageAmpLevel + 1]
	if nextLa then
		costs.lineageAmpLevel = nextLa.cost
	end

	-- resonanceLevel
	local nextRes = GameConfig.UPGRADES.resonanceLevel[up.resonanceLevel + 1]
	if nextRes then
		costs.resonanceLevel = nextRes.cost
	end

	-- Post-Dc unlocks
	if not up.dualMutationZone then
		costs.dualMutationZone = GameConfig.UPGRADES.dualMutationZone.unlockCost
	end
	if not up.traitStabilizer then
		costs.traitStabilizer = GameConfig.UPGRADES.traitStabilizer.unlockCost
	elseif up.stabilizerTier < #GameConfig.UPGRADES.stabilizerTier then
		local nextTier = GameConfig.UPGRADES.stabilizerTier[up.stabilizerTier + 1]
		if nextTier then
			costs.stabilizerTier = nextTier.cost
		end
	end
	if not up.dualClimateIncubator then
		costs.dualClimateIncubator = GameConfig.UPGRADES.dualClimateIncubator.unlockCost
	end

	return costs
end

-- Exporte un snapshot propre et autoritaire pour le client (avec incomePerSec calcule serveur).
function SaveService.exportCleanState(profile: PlayerProfile, context: any?): { [string]: any }
	local ctx = context or {}
	local now = os.time()
	local plotArcActive = ctx.plotArcActive == true
	local effectiveWeather = (ctx.effectiveWeather or "clear") :: string

	local incomePerSec = Genetics.computeTotalPlotIncomePerSec(profile, {
		plotArcActive = plotArcActive,
		effectiveWeather = effectiveWeather,
	})
	local stabFee = Genetics.computeStabilizationFee(profile, incomePerSec)

	return {
		schemaVersion = profile.schemaVersion,
		serverTime = now,
		coins = profile.coins,
		totalEarned = profile.totalEarned,
		incomePerSec = BigInt.toString(incomePerSec),
		stabilizationFee = BigInt.toString(stabFee),
		creatures = deepCopy(profile.creatures),
		pendingEggs = deepCopy(profile.pendingEggs),
		codex = deepCopy(profile.codex),
		upgrades = deepCopy(profile.upgrades),
		nextUpgradeCosts = buildNextUpgradeCosts(profile),
		tutorial = deepCopy(profile.tutorial),
		settings = deepCopy(profile.settings),
		weatherBeaconCooldownUntil = profile.weatherBeaconCooldownUntil,
		effectiveWeather = effectiveWeather,
		globalWeather = ctx.globalWeather or "clear",
		globalWeatherRemaining = ctx.globalWeatherRemaining or 0,
		localWeatherRemaining = ctx.localWeatherRemaining or 0,
		plotIndex = ctx.plotIndex,
		plotArcState = ctx.plotArcState,
		neighbors = ctx.neighbors or {},
		saveBlocked = ctx.saveBlocked == true,
	}
end

return SaveService
