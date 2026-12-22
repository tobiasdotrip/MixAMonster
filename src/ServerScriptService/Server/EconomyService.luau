--!strict
-- EconomyService.luau
-- Transactions atomiques BigInt, deduplication requestId (LRU 128), anti-softlock,
-- achats d'oeufs / upgrades / balise meteo, et calcul / tick des revenus.
-- Conforme a docs/CONTRACTS.md §2, §5, §7 et docs/EconomyTables.json.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Genetics = require(Shared:WaitForChild("Genetics"))

type BigIntType = BigInt.BigInt

export type TxResponse = {
	ok: boolean,
	code: string,
	data: any?,
}

type RequestCache = {
	order: { string },
	map: { [string]: TxResponse },
}

local MAX_CACHED_REQUESTS = 128

local EconomyService = {}

local requestCaches: { [number]: RequestCache } = {}
local profileSpendCaches: { [any]: { order: { string }, map: { [string]: { ok: boolean, code: string } } } } = setmetatable({}, { __mode = "k" }) :: any
local eggSeqCounter = 0

local function nextEggInstanceId(userId: number): string
	eggSeqCounter += 1
	return string.format("egg_%d_%d_%04x", userId, eggSeqCounter, math.random(0, 65535))
end

local function getOrCreateCache(userId: number): RequestCache
	local cache = requestCaches[userId]
	if not cache then
		cache = {
			order = {},
			map = {},
		}
		requestCaches[userId] = cache
	end
	return cache
end

local function getCachedResponse(userId: number, requestId: any): TxResponse?
	if typeof(requestId) ~= "string" or #requestId == 0 then
		return nil
	end
	local cache = requestCaches[userId]
	if not cache then
		return nil
	end
	return cache.map[requestId]
end

local function storeCachedResponse(userId: number, requestId: any, response: TxResponse)
	if typeof(requestId) ~= "string" or #requestId == 0 then
		return
	end
	local cache = getOrCreateCache(userId)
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

function EconomyService.clearPlayerCache(userId: number)
	requestCaches[userId] = nil
end

-- Debite atomiquement costStr du solde du joueur si suffisant (deduplique par requestId si fourni).
function EconomyService.trySpend(profile: any, costStr: string, requestId: string?): (boolean, string)
	if typeof(requestId) == "string" and #requestId > 0 then
		local pCache = profileSpendCaches[profile]
		if pCache and pCache.map[requestId] then
			local prev = pCache.map[requestId]
			return prev.ok, prev.code
		end
	end

	local costBig, parseErr = BigInt.tryParse(costStr)
	if not costBig then
		return false, "ERR_INVALID_COST_" .. tostring(parseErr)
	end
	local balanceBig, balErr = BigInt.tryParse(profile.coins)
	if not balanceBig then
		return false, "ERR_INVALID_BALANCE_" .. tostring(balErr)
	end
	if not BigInt.gte(balanceBig, costBig) then
		return false, "ERR_INSUFFICIENT_COINS"
	end
	local nextBal = BigInt.sub(balanceBig, costBig)
	profile.coins = BigInt.toString(nextBal)

	if typeof(requestId) == "string" and #requestId > 0 then
		local pCache = profileSpendCaches[profile]
		if not pCache then
			pCache = { order = {}, map = {} }
			profileSpendCaches[profile] = pCache
		end
		if pCache.map[requestId] == nil then
			table.insert(pCache.order, requestId)
			while #pCache.order > MAX_CACHED_REQUESTS do
				local oldest = table.remove(pCache.order, 1)
				if oldest then
					pCache.map[oldest] = nil
				end
			end
		end
		pCache.map[requestId] = { ok = true, code = "OK" }
	end

	return true, "OK"
end

-- Ajoute un montant BigInt positif au solde et au totalEarned.
function EconomyService.addCoins(profile: any, amountBigInt: BigIntType)
	if BigInt.isZero(amountBigInt) then
		return
	end
	local curCoins = BigInt.fromString(profile.coins)
	local curTotal = BigInt.fromString(profile.totalEarned)
	profile.coins = BigInt.toString(BigInt.add(curCoins, amountBigInt))
	profile.totalEarned = BigInt.toString(BigInt.add(curTotal, amountBigInt))
end

-- Calcule le revenu actif total par seconde en BigInt exact.
function EconomyService.computeTotalIncomePerSec(
	profile: any,
	plotArcActive: boolean?,
	effectiveWeather: string?
): BigIntType
	return Genetics.computeTotalPlotIncomePerSec(profile, {
		plotArcActive = plotArcActive == true,
		effectiveWeather = effectiveWeather or "clear",
	})
end

-- Credite dtSeconds secondes de revenu actif et retourne (montantGagne, revenuParSec).
function EconomyService.tickIncome(
	profile: any,
	dtSeconds: number,
	plotArcActive: boolean?,
	effectiveWeather: string?
): (BigIntType, BigIntType)
	local dt = math.max(0, math.floor(dtSeconds))
	local perSec = EconomyService.computeTotalIncomePerSec(profile, plotArcActive, effectiveWeather)
	if dt == 0 or BigInt.isZero(perSec) then
		return BigInt.zero(), perSec
	end
	local earned = BigInt.mulSmall(perSec, dt)
	EconomyService.addCoins(profile, earned)
	return earned, perSec
end

-- Duree effective d'incubation en secondes (amelioration + bonus Tiny sur le terrain).
function EconomyService.getEffectiveHatchSeconds(profile: any, eggId: string, isSafetyFallback: boolean?): number
	local eggDef = GameConfig.EGGS[eggId]
	if not eggDef then
		return 10
	end
	if isSafetyFallback and eggDef.safetyIncubationSeconds then
		return eggDef.safetyIncubationSeconds
	end
	local baseSec = eggDef.incubationSeconds
	local incLvl = math.clamp(math.floor((profile.upgrades.incubatorLevel or 1) :: number), 1, #GameConfig.UPGRADES.incubatorLevel)
	local incBonusPct = GameConfig.UPGRADES.incubatorLevel[incLvl].speedBonusPct

	local tinyCount = 0
	for _, cr in ipairs(profile.creatures) do
		if cr.slotIndex ~= nil and cr.size == "Tiny" then
			tinyCount += 1
		end
	end
	local tinyDef = GameConfig.SIZES.Tiny
	local tinyBonusPct = math.min(tinyDef.hatchSpeedCapPct, tinyCount * tinyDef.hatchSpeedBonusPct)
	local eff = math.floor((baseSec * 100) / (100 + incBonusPct + tinyBonusPct))
	return math.max(3, eff)
end

function EconomyService.levelUp(profile: any, id: string, expected: number): TxResponse
	for _, cr in profile.creatures do
		if cr.id ~= id then
			continue
		end
		local level = cr.level or 1
		if level >= GameConfig.MAX_CREATURE_LEVEL then
			return { ok = false, code = "ERR_MAX_LEVEL" }
		end
		if level ~= expected then
			return { ok = false, code = "ERR_LEVEL_CHANGED" }
		end
		local cost = Genetics.levelCost(cr)
		local paid, code = EconomyService.trySpend(profile, BigInt.toString(cost))
		if not paid then
			return { ok = false, code = code }
		end
		cr.level = level + 1
		return { ok = true, code = "OK", data = { level = cr.level } }
	end
	return { ok = false, code = "ERR_CREATURE_NOT_FOUND" }
end

function EconomyService.placeEgg(profile: any, eggId: string, slot: number, now: number): TxResponse
	if typeof(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > profile.upgrades.plotSlots then
		return { ok = false, code = "ERR_SLOT_LOCKED" }
	end
	for _, egg in profile.pendingEggs do
		if egg.eggInstanceId ~= eggId then
			continue
		end
		if egg.slotIndex then
			return { ok = false, code = "ERR_EGG_PLACED" }
		end
		if not GameConfig.slotFree(profile, slot) then
			return { ok = false, code = "ERR_SLOT_TAKEN" }
		end
		egg.slotIndex = slot
		egg.quickSlot = nil
		egg.readyAt = now + (egg.duration or EconomyService.getEffectiveHatchSeconds(profile, egg.eggId, false))
		for _, waiting in profile.pendingEggs do
			if not waiting.slotIndex and not waiting.quickSlot then
				waiting.quickSlot = GameConfig.freeEggKey(profile.pendingEggs)
			end
		end
		return { ok = true, code = "OK", data = { egg = egg } }
	end
	return { ok = false, code = "ERR_EGG_NOT_FOUND" }
end

-- Achat d'un oeuf (avec filet de securite anti-softlock gratuit sur egg_meadow).
function EconomyService.buyEgg(
	userId: number,
	profile: any,
	eggId: string,
	requestId: string?,
	nowOverride: number?
): TxResponse
	local cached = getCachedResponse(userId, requestId)
	if cached then
		return cached
	end

	if typeof(eggId) ~= "string" or not GameConfig.EGGS[eggId] then
		return { ok = false, code = "ERR_INVALID_EGG" }
	end
	local eggDef = GameConfig.EGGS[eggId]

	local key = GameConfig.freeEggKey(profile.pendingEggs)
	if not key then
		return { ok = false, code = "ERR_EGG_BAR_FULL" }
	end

	-- Filet de securite anti-softlock : 0 creature + 0 oeuf + balance < prix egg_meadow -> gratuit (5s)
	local balBig = BigInt.fromString(profile.coins)
	local costBig = BigInt.fromString(eggDef.cost)
	local isSafetyFree = (eggId == "egg_meadow")
		and (#profile.creatures == 0)
		and (#profile.pendingEggs == 0)
		and (BigInt.compare(balBig, costBig) < 0)

	if not isSafetyFree then
		local paid, errCode = EconomyService.trySpend(profile, eggDef.cost)
		if not paid then
			return { ok = false, code = errCode }
		end
	end

	local duration = EconomyService.getEffectiveHatchSeconds(profile, eggId, isSafetyFree)
	local newEgg = {
		eggInstanceId = nextEggInstanceId(userId),
		eggId = eggId,
		quickSlot = key,
		duration = duration,
		readyAt = 0,
		guaranteedSpecies = nil,
		arcChargedSnapshot = false,
	}
	table.insert(profile.pendingEggs, newEgg)

	local resp: TxResponse = {
		ok = true,
		code = if isSafetyFree then "FREE_SAFETY_EGG" else "OK",
		data = {
			egg = newEgg,
			coins = profile.coins,
			durationSeconds = duration,
			isSafetyFree = isSafetyFree,
		},
	}
	storeCachedResponse(userId, requestId, resp)
	return resp
end

-- Normalisation des identifiants d'upgrades (supporte camelCase et snake_case pour les deblocages post-Dc).
local UPGRADE_ALIASES: { [string]: string } = {
	plotSlots = "plotSlots",
	plot_slots = "plotSlots",
	incubatorLevel = "incubatorLevel",
	incubator_level = "incubatorLevel",
	lineageAmpLevel = "lineageAmpLevel",
	lineage_amp_level = "lineageAmpLevel",
	resonanceLevel = "resonanceLevel",
	resonance_level = "resonanceLevel",
	dualMutationZone = "dualMutationZone",
	dual_mutation_zone = "dualMutationZone",
	traitStabilizer = "traitStabilizer",
	trait_stabilizer = "traitStabilizer",
	stabilizerTier = "stabilizerTier",
	stabilizer_tier = "stabilizerTier",
	dualClimateIncubator = "dualClimateIncubator",
	dual_climate_incubator = "dualClimateIncubator",
}

-- Achat atomique d'une amelioration ou d'un deblocage post-Dc.
function EconomyService.buyUpgrade(
	userId: number,
	profile: any,
	rawUpgradeId: string,
	requestId: string?
): TxResponse
	local cached = getCachedResponse(userId, requestId)
	if cached then
		return cached
	end

	if typeof(rawUpgradeId) ~= "string" then
		return { ok = false, code = "ERR_INVALID_UPGRADE" }
	end
	local upgradeId = UPGRADE_ALIASES[rawUpgradeId]
	if not upgradeId then
		return { ok = false, code = "ERR_INVALID_UPGRADE" }
	end

	local up = profile.upgrades
	local costStr: string? = nil
	local applyFn: (() -> ())? = nil

	if upgradeId == "plotSlots" then
		if up.plotSlots >= GameConfig.MAX_PLOT_SLOTS then
			return { ok = false, code = "ERR_MAX_LEVEL" }
		end
		local nextSlots = up.plotSlots + 1
		for _, row in ipairs(GameConfig.UPGRADES.plotSlots) do
			if row.slotCount == nextSlots then
				costStr = row.cost
				break
			end
		end
		applyFn = function()
			up.plotSlots = nextSlots
		end
	elseif upgradeId == "incubatorLevel" then
		local nextLvl = up.incubatorLevel + 1
		local row = GameConfig.UPGRADES.incubatorLevel[nextLvl]
		if not row then
			return { ok = false, code = "ERR_MAX_LEVEL" }
		end
		costStr = row.cost
		applyFn = function()
			up.incubatorLevel = nextLvl
		end
	elseif upgradeId == "lineageAmpLevel" then
		local nextLvl = up.lineageAmpLevel + 1
		local row = GameConfig.UPGRADES.lineageAmpLevel[nextLvl]
		if not row then
			return { ok = false, code = "ERR_MAX_LEVEL" }
		end
		costStr = row.cost
		applyFn = function()
			up.lineageAmpLevel = nextLvl
		end
	elseif upgradeId == "resonanceLevel" then
		local nextLvl = up.resonanceLevel + 1
		local row = GameConfig.UPGRADES.resonanceLevel[nextLvl]
		if not row then
			return { ok = false, code = "ERR_MAX_LEVEL" }
		end
		costStr = row.cost
		applyFn = function()
			up.resonanceLevel = nextLvl
		end
	elseif upgradeId == "dualMutationZone" then
		if up.dualMutationZone == true then
			return { ok = false, code = "ERR_ALREADY_OWNED" }
		end
		costStr = GameConfig.UPGRADES.dualMutationZone.unlockCost
		applyFn = function()
			up.dualMutationZone = true
		end
	elseif upgradeId == "traitStabilizer" then
		if up.traitStabilizer == true then
			return { ok = false, code = "ERR_ALREADY_OWNED" }
		end
		costStr = GameConfig.UPGRADES.traitStabilizer.unlockCost
		applyFn = function()
			up.traitStabilizer = true
			if (up.stabilizerTier or 0) < 1 then
				up.stabilizerTier = 1
			end
		end
	elseif upgradeId == "stabilizerTier" then
		if up.traitStabilizer ~= true then
			return { ok = false, code = "ERR_UPGRADE_REQUIRED" }
		end
		local nextTier = (up.stabilizerTier or 1) + 1
		local row = GameConfig.UPGRADES.stabilizerTier[nextTier]
		if not row then
			return { ok = false, code = "ERR_MAX_LEVEL" }
		end
		costStr = row.cost
		applyFn = function()
			up.stabilizerTier = nextTier
		end
	elseif upgradeId == "dualClimateIncubator" then
		if up.dualClimateIncubator == true then
			return { ok = false, code = "ERR_ALREADY_OWNED" }
		end
		costStr = GameConfig.UPGRADES.dualClimateIncubator.unlockCost
		applyFn = function()
			up.dualClimateIncubator = true
		end
	end

	if not costStr or not applyFn then
		return { ok = false, code = "ERR_INVALID_UPGRADE" }
	end

	local paid, errCode = EconomyService.trySpend(profile, costStr)
	if not paid then
		return { ok = false, code = errCode }
	end

	applyFn()

	local resp: TxResponse = {
		ok = true,
		code = "OK",
		data = {
			upgradeId = upgradeId,
			upgrades = up,
			coins = profile.coins,
		},
	}
	storeCachedResponse(userId, requestId, resp)
	return resp
end

-- Activation atomique de la Balise Meteo locale sur le terrain du joueur.
function EconomyService.activateWeatherBeacon(
	userId: number,
	profile: any,
	weatherType: string,
	requestId: string?,
	nowOverride: number?
): TxResponse
	local cached = getCachedResponse(userId, requestId)
	if cached then
		return cached
	end

	local now = nowOverride or os.time()
	if typeof(weatherType) ~= "string" then
		return { ok = false, code = "ERR_INVALID_WEATHER" }
	end
	local triggerCfg = GameConfig.UPGRADES.weatherBeacon.triggers[weatherType]
	if not triggerCfg then
		return { ok = false, code = "ERR_INVALID_WEATHER" }
	end

	if triggerCfg.requiresUpgrade == "dualClimateIncubator" and profile.upgrades.dualClimateIncubator ~= true then
		return { ok = false, code = "ERR_UPGRADE_REQUIRED" }
	end

	local cdUntil = profile.weatherBeaconCooldownUntil or 0
	if cdUntil > now then
		return {
			ok = false,
			code = "ERR_COOLDOWN",
			data = {
				remainingSeconds = cdUntil - now,
				cooldownUntil = cdUntil,
			},
		}
	end

	local paid, errCode = EconomyService.trySpend(profile, triggerCfg.cost)
	if not paid then
		return { ok = false, code = errCode }
	end

	local expiresAt = now + triggerCfg.durationSeconds
	local nextCooldownUntil = now + triggerCfg.cooldownSeconds
	profile.weatherBeaconCooldownUntil = nextCooldownUntil

	local resp: TxResponse = {
		ok = true,
		code = "OK",
		data = {
			weatherType = weatherType,
			durationSeconds = triggerCfg.durationSeconds,
			expiresAt = expiresAt,
			cooldownUntil = nextCooldownUntil,
			coins = profile.coins,
		},
	}
	storeCachedResponse(userId, requestId, resp)
	return resp
end

return EconomyService
