--!strict
-- Genetics.luau
-- Calculs genetiques purs et deterministes (eclosions, fusions, probabilites exactes, revenus BigInt).
-- Conforme a docs/CONTRACTS.md §3, §4, §7.1 et docs/EconomyTables.json.

local BigInt = require(script.Parent:WaitForChild("BigInt"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

type BigIntType = BigInt.BigInt

export type RngFunc = () -> number

export type HatchContext = {
	weather: string?,
	arcCharged: boolean?,
	incubatorLevel: number?,
	inZone2: boolean?,
	guaranteedSpecies: string?,
}

export type FusionContext = {
	isFirstFusion: boolean?,
	weather: string?,
	arcCharged: boolean?,
	incubatorLevel: number?,
	inZone2: boolean?,
	stabilizedTrait: string?,
	discoveredSpecies: any?,
	discoveredRecipes: { [string]: boolean }?,
	profile: any?,
	profileUpgrades: any?,
	plotArcActive: boolean?,
	effectiveWeather: string?,
	activeIncomePerSec: BigIntType?,
}

export type IncomeContext = {
	plotArcActive: boolean?,
	effectiveWeather: string?,
	codexSpeciesCount: number?,
	uniquePlotSpeciesCount: number?,
}

local Genetics = {}

-- Denominateur commun exact de tous les multiplicateurs de creature :
-- Golden (2) * Synergy (100) * Size (10) * Generation (100) * ConductiveT2Extra (10) = 2_000_000
local COMMON_CREATURE_DEN = 2_000_000

local function defaultRng(): number
	return math.random()
end

local function rollBps(rngFunc: RngFunc): number
	local r = rngFunc()
	if r < 0 then
		r = 0
	elseif r >= 1 then
		r = 0.999999999
	end
	return math.clamp(math.floor(r * 10000), 0, 9999)
end

local function hasMutation(mutations: { string }?, target: string): boolean
	if not mutations then
		return false
	end
	for _, m in ipairs(mutations) do
		if m == target then
			return true
		end
	end
	return false
end

local function countMapKeys(tbl: any?): number
	if not tbl then
		return 0
	end
	local count = 0
	for _ in pairs(tbl) do
		count += 1
	end
	return count
end

-- Trie et dedoublonne une liste de mutations selon l'ordre canonique (max 5).
function Genetics.sortMutations(mutations: { string }?): { string }
	if not mutations then
		return {}
	end
	local present: { [string]: boolean } = {}
	for _, mId in ipairs(mutations) do
		if GameConfig.MUTATIONS[mId] then
			present[mId] = true
		end
	end
	local sorted: { string } = {}
	for _, canonicalId in ipairs(GameConfig.MUTATION_ORDER) do
		if present[canonicalId] then
			table.insert(sorted, canonicalId)
		end
	end
	return sorted
end

-- Calcule le taux spontane exact (en bps sur 10000) d'une mutation dans le contexte donne.
function Genetics.getSpontaneousMutationRateBps(mutationId: string, context: any?): number
	local mutDef = GameConfig.MUTATIONS[mutationId]
	if not mutDef then
		return 0
	end
	local ctx = context or {}
	local weather = (ctx.weather or "clear") :: string
	local arcCharged = ctx.arcCharged == true
	local inZone2 = ctx.inZone2 == true
	local incLevel = math.clamp(math.floor((ctx.incubatorLevel or 1) :: number), 1, #GameConfig.UPGRADES.incubatorLevel)

	local rate = mutDef.baseBps

	if weather == "storm" or weather == "boreal" then
		rate += mutDef.stormBonusBps
		if arcCharged then
			rate += mutDef.arcBonusBps
		end
	end
	if weather == "blizzard" or weather == "boreal" then
		rate += mutDef.blizzardBonusBps
	end
	if weather == "boreal" then
		rate += mutDef.borealExtraBonusBps
	end
	if inZone2 then
		rate += mutDef.zone2BonusBps
	end

	local incRow = GameConfig.UPGRADES.incubatorLevel[incLevel]
	if incRow then
		if mutDef.incubatorTier == "common" then
			rate += incRow.commonMutBonusBps
		elseif mutDef.incubatorTier == "rare" then
			rate += incRow.rareMutBonusBps
		elseif mutDef.incubatorTier == "void" then
			rate += incRow.voidMutBonusBps
		end
	end

	return math.min(GameConfig.MUTATION_SPONTANEOUS_CAP_BPS, rate)
end

-- Calcule les probabilites exactes d'eclosion pour un oeuf et un contexte.
function Genetics.computeHatchProbabilities(eggId: string, context: HatchContext?)
	local eggDef = GameConfig.EGGS[eggId]
	if not eggDef then
		error("Genetics.computeHatchProbabilities: eggId inconnu: " .. tostring(eggId))
	end
	local ctx = context or {}
	local weather = ctx.weather or "clear"
	local arcCharged = ctx.arcCharged == true
	local inZone2 = ctx.inZone2 == true
	local incLevel = ctx.incubatorLevel or 1

	local speciesOutcomes: { { speciesId: string, weightBps: number, pct: number } } = {}
	if ctx.guaranteedSpecies and GameConfig.SPECIES[ctx.guaranteedSpecies] then
		table.insert(speciesOutcomes, {
			speciesId = ctx.guaranteedSpecies,
			weightBps = 10000,
			pct = 100,
		})
	else
		for _, entry in ipairs(eggDef.pool) do
			table.insert(speciesOutcomes, {
				speciesId = entry.speciesId,
				weightBps = entry.weightBps,
				pct = entry.weightBps / 100,
			})
		end
	end

	local sizeOutcomes: { { sizeId: string, weightBps: number, pct: number } } = {}
	for _, sizeId in ipairs(GameConfig.SIZE_ORDER) do
		local szDef = GameConfig.SIZES[sizeId]
		table.insert(sizeOutcomes, {
			sizeId = sizeId,
			weightBps = szDef.baseBps,
			pct = szDef.baseBps / 100,
		})
	end

	local mutCtx = {
		weather = weather,
		arcCharged = arcCharged,
		incubatorLevel = incLevel,
		inZone2 = inZone2,
	}
	local mutationOutcomes: { { mutationId: string, weightBps: number, pct: number } } = {}
	for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
		local bps = Genetics.getSpontaneousMutationRateBps(mId, mutCtx)
		table.insert(mutationOutcomes, {
			mutationId = mId,
			weightBps = bps,
			pct = bps / 100,
		})
	end

	return {
		eggId = eggId,
		weather = weather,
		arcCharged = arcCharged,
		inZone2 = inZone2,
		species = speciesOutcomes,
		sizes = sizeOutcomes,
		mutations = mutationOutcomes,
	}
end

-- Tire une creature a l'eclosion a partir des probabilites exactes.
function Genetics.rollHatch(eggId: string, context: HatchContext?, rngFunc: RngFunc?)
	local rng = rngFunc or defaultRng
	local probs = Genetics.computeHatchProbabilities(eggId, context)

	-- 1. Tirage exclusif d'espece
	local spRoll = rollBps(rng)
	local spAcc = 0
	local chosenSpecies = probs.species[1].speciesId
	for _, entry in ipairs(probs.species) do
		spAcc += entry.weightBps
		if spRoll < spAcc then
			chosenSpecies = entry.speciesId
			break
		end
	end

	-- 2. Tirages independants de mutations (ordre canonique, sans doublon)
	local mutations: { string } = {}
	for _, mEntry in ipairs(probs.mutations) do
		if rollBps(rng) < mEntry.weightBps then
			table.insert(mutations, mEntry.mutationId)
		end
	end

	-- 3. Tirage exclusif de taille
	local szRoll = rollBps(rng)
	local szAcc = 0
	local chosenSize = "Normal"
	for _, szEntry in ipairs(probs.sizes) do
		szAcc += szEntry.weightBps
		if szRoll < szAcc then
			chosenSize = szEntry.sizeId
			break
		end
	end

	return {
		speciesId = chosenSpecies,
		mutations = mutations,
		size = chosenSize,
		generation = 1,
		originWeather = probs.weather,
		arcCharged = probs.arcCharged,
	}
end

-- ============================================================================
-- Calcul exact des revenus en BigInt (aligne sur EconomyTables.json & economy_sim.py)
-- ============================================================================

-- Retourne (numBig, denSmall) de la contribution de base d'une creature AVANT multiplicateurs globaux.
-- Tous les denominateurs divisent exactement COMMON_CREATURE_DEN = 2_000_000.
local function computeCreatureBaseFraction(creature: any, profile: any?): (BigIntType, number, BigIntType)
	local spDef = GameConfig.SPECIES[creature.speciesId]
	if not spDef then
		return BigInt.zero(), 1, BigInt.zero()
	end

	local num = BigInt.fromString(spDef.baseCoinsPerSec)
	local den = 1

	local muts = Genetics.sortMutations(creature.mutations)
	local mutCount = #muts

	-- 1. Mutations cumulables
	for _, mId in ipairs(muts) do
		local mDef = GameConfig.MUTATIONS[mId]
		if mDef then
			num = BigInt.mulSmall(num, mDef.multNum)
			den *= mDef.multDen
		end
	end

	-- 2. Synergie multi-mutations
	local synBps = GameConfig.MUTATION_SYNERGY_BPS[mutCount] or 10000
	if synBps ~= 10000 then
		num = BigInt.mulSmall(num, math.floor(synBps / 100))
		den *= 100
	end

	-- 3. Taille
	local szDef = GameConfig.SIZES[creature.size or "Normal"] or GameConfig.SIZES.Normal
	if szDef.multNum ~= 1 or szDef.multDen ~= 1 then
		num = BigInt.mulSmall(num, szDef.multNum)
		den *= szDef.multDen
	end

	-- 4. Bonus generation
	local genCfg = GameConfig.GENERATION_BONUS
	local gen = math.max(1, math.floor((creature.generation or 1) :: number))
	local effGen = math.min(gen, genCfg.maxEffectiveGeneration)
	if effGen > 1 then
		num = BigInt.mulSmall(num, genCfg.perGenerationDen + genCfg.perGenerationNum * (effGen - 1))
		den *= genCfg.perGenerationDen
	end

	-- Chaque niveau ajoute 10 % du rendement initial, arrondi à la pièce supérieure.
	local step = BigInt.mulDivCeil(num, 1, den * 10)
	local level = math.clamp(creature.level or 1, 1, GameConfig.MAX_CREATURE_LEVEL)
	if level > 1 then
		num = BigInt.add(num, BigInt.mulSmall(step, (level - 1) * den))
	end

	-- 5. Bonus post-Dc lies a la creature
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	if upgrades then
		-- Post-Dc #1 : dualMutationZone
		if upgrades.dualMutationZone == true then
			local dmz = GameConfig.UPGRADES.dualMutationZone
			if mutCount >= dmz.crossResonanceMinMutations then
				num = BigInt.mulSmall(num, dmz.crossResonanceBaseMultNum)
				den *= dmz.crossResonanceBaseMultDen
				if hasMutation(muts, "Galaxy") then
					num = BigInt.mulSmall(num, dmz.crossResonanceGalaxyExtraMultNum)
					den *= dmz.crossResonanceGalaxyExtraMultDen
				end
				if hasMutation(muts, "Void") then
					num = BigInt.mulSmall(num, dmz.crossResonanceVoidExtraMultNum)
					den *= dmz.crossResonanceVoidExtraMultDen
				end
			end
		end

		-- Post-Dc #2 : traitStabilizer (lignee stabilisee : gen >= 2 et (>= 2 mut ou Titanic))
		local stabTier = math.floor((upgrades.stabilizerTier or 0) :: number)
		if upgrades.traitStabilizer == true and stabTier >= 1 then
			local tsCfg = GameConfig.UPGRADES.traitStabilizer
			local qualifies = (gen >= tsCfg.minGeneration) and (mutCount >= 2 or creature.size == "Titanic")
			if qualifies then
				local clampedTier = math.clamp(stabTier, 1, #tsCfg.tiers)
				local tierRow = tsCfg.tiers[clampedTier]
				num = BigInt.mul(num, BigInt.fromString(tierRow.lineageMultNum))
				local tierDen = tonumber(tierRow.lineageMultDen) or 1
				den *= tierDen
			end
		end

		-- Post-Dc #3 : dualClimateIncubator
		if upgrades.dualClimateIncubator == true then
			local dci = GameConfig.UPGRADES.dualClimateIncubator
			local isT2 = spDef.category == "hybrid_t2"
			local isCond = spDef.isConductive == true
			if isT2 then
				num = BigInt.mulSmall(num, dci.hybridT2MultNum)
				den *= dci.hybridT2MultDen
				local hasHigh = hasMutation(muts, "Galaxy") or hasMutation(muts, "Void")
				local borealSyn = (creature.originWeather == "boreal")
					or (hasMutation(muts, "Frozen") and hasHigh)
					or (hasMutation(muts, "Electric") and hasHigh)
					or (creature.arcCharged == true)
				if borealSyn then
					num = BigInt.mulSmall(num, dci.hybridT2BorealSynergyMultNum)
					den *= dci.hybridT2BorealSynergyMultDen
				end
				if isCond then
					num = BigInt.mulSmall(num, dci.conductiveT2ExtraMultNum)
					den *= dci.conductiveT2ExtraMultDen
				end
			elseif isCond then
				num = BigInt.mulSmall(num, dci.conductiveT1MultNum)
				den *= dci.conductiveT1MultDen
			end
		end
	end

	return num, den, step
end

function Genetics.levelCost(creature: any): BigIntType
	local _, _, step = computeCreatureBaseFraction(creature, nil)
	return BigInt.mulSmall(step, 30 * (creature.level or 1))
end

-- Retourne (gNumBig, gDenSmall) des multiplicateurs globaux du terrain.
local function computeGlobalMultiplierFraction(profile: any?, context: IncomeContext?): (BigIntType, number)
	local num = BigInt.fromNumber(1)
	local den = 1
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local ctx = context or {}

	if upgrades then
		-- 1. resonanceLevel
		local resLvl = math.clamp(math.floor((upgrades.resonanceLevel or 0) :: number), 0, 50)
		local resRow = GameConfig.UPGRADES.resonanceLevel[resLvl]
		if resRow then
			num = BigInt.mul(num, BigInt.fromString(resRow.multNum))
			local rDen = tonumber(resRow.multDen) or 1
			den *= rDen
		end

		-- 2. lineageAmpLevel
		local laLvl = math.clamp(math.floor((upgrades.lineageAmpLevel or 0) :: number), 0, 20)
		if laLvl >= 1 then
			local laRow = GameConfig.UPGRADES.lineageAmpLevel[laLvl]
			if laRow then
				local baseNumBig = BigInt.fromString(laRow.baseMultNum)
				local baseDen = tonumber(laRow.baseMultDen) or 1
				local codexCount = ctx.codexSpeciesCount
				if not codexCount then
					local discovered = if profile and profile.codex then profile.codex.discoveredSpecies else nil
					codexCount = math.max(1, countMapKeys(discovered))
				end
				local uniquePlot = ctx.uniquePlotSpeciesCount
				if not uniquePlot then
					local seen: { [string]: boolean } = {}
					local uniqueCount = 0
					if profile and profile.creatures then
						for _, cr in ipairs(profile.creatures) do
							if cr.slotIndex ~= nil and not seen[cr.speciesId] then
								seen[cr.speciesId] = true
								uniqueCount += 1
							end
						end
					end
					uniquePlot = math.max(1, uniqueCount)
				end

				local formula = GameConfig.UPGRADES.lineageAmpFormula
				local diversityNum = math.max(1, codexCount) * (formula.plotBaseOffset + math.max(1, uniquePlot))
				local divDen = formula.diversityDenominator
				local baseDenBig = BigInt.fromNumber(baseDen)
				local diffBig = BigInt.sub(baseNumBig, baseDenBig)
				local laNumBig = BigInt.add(
					BigInt.fromNumber(divDen * baseDen),
					BigInt.mulSmall(diffBig, diversityNum)
				)
				num = BigInt.mul(num, laNumBig)
				den *= (divDen * baseDen)
			end
		end
	end

	-- 3. Resonance d'arc conducteur globale
	if ctx.plotArcActive == true then
		local weather = ctx.effectiveWeather or "storm"
		if upgrades and upgrades.dualClimateIncubator == true then
			local dci = GameConfig.UPGRADES.dualClimateIncubator
			if weather == "boreal" then
				num = BigInt.mulSmall(num, dci.arcGlobalMultBorealNum)
				den *= dci.arcGlobalMultBorealDen
			else
				num = BigInt.mulSmall(num, dci.arcGlobalMultStormNum)
				den *= dci.arcGlobalMultStormDen
			end
		else
			num = BigInt.mulSmall(num, GameConfig.ARC_PRE_DUAL_CLIMATE_MULT_NUM)
			den *= GameConfig.ARC_PRE_DUAL_CLIMATE_MULT_DEN
		end
	end

	return num, den
end

-- Calcule le revenu individuel par seconde (BigInt exact) d'une creature donnee.
function Genetics.computeCreatureIncomePerSec(creature: any, profile: any?, context: IncomeContext?): BigIntType
	local cNum, cDen = computeCreatureBaseFraction(creature, profile)
	if BigInt.isZero(cNum) then
		return BigInt.zero()
	end
	local gNum, gDen = computeGlobalMultiplierFraction(profile, context)
	local totalNum = BigInt.mul(cNum, gNum)
	local totalDenBig = BigInt.mul(BigInt.fromNumber(cDen), BigInt.fromNumber(gDen))
	local q = BigInt.divMod(totalNum, totalDenBig)
	if BigInt.isZero(q) then
		return BigInt.fromNumber(1)
	end
	return q
end

-- Calcule le revenu actif total par seconde (BigInt exact) de toutes les creatures placees sur le terrain.
function Genetics.computeTotalPlotIncomePerSec(profile: any, context: IncomeContext?): BigIntType
	if not profile or not profile.creatures then
		return BigInt.zero()
	end

	local placedCount = 0
	local uniqueSpecies: { [string]: boolean } = {}
	local uniqueCount = 0
	local sumScaled = BigInt.zero()

	for _, cr in ipairs(profile.creatures) do
		if cr.slotIndex ~= nil then
			placedCount += 1
			if not uniqueSpecies[cr.speciesId] then
				uniqueSpecies[cr.speciesId] = true
				uniqueCount += 1
			end
			local cNum, cDen = computeCreatureBaseFraction(cr, profile)
			local scaleFactor = math.floor(COMMON_CREATURE_DEN / cDen)
			sumScaled = BigInt.add(sumScaled, BigInt.mulSmall(cNum, scaleFactor))
		end
	end

	if placedCount == 0 or BigInt.isZero(sumScaled) then
		return BigInt.zero()
	end

	local mergedCtx: IncomeContext = {
		plotArcActive = if context then context.plotArcActive else false,
		effectiveWeather = if context then context.effectiveWeather else "clear",
		codexSpeciesCount = if context and context.codexSpeciesCount then context.codexSpeciesCount else nil,
		uniquePlotSpeciesCount = math.max(1, uniqueCount),
	}
	local gNum, gDen = computeGlobalMultiplierFraction(profile, mergedCtx)
	local totalNum = BigInt.mul(sumScaled, gNum)
	local totalDenBig = BigInt.mul(BigInt.fromNumber(COMMON_CREATURE_DEN), BigInt.fromNumber(gDen))
	local q = BigInt.divMod(totalNum, totalDenBig)
	if BigInt.isZero(q) then
		return BigInt.fromNumber(1)
	end
	return q
end

-- Calcule le cout exact de stabilisation d'un trait en fusion.
function Genetics.computeStabilizationFee(profile: any?, activeIncomePerSec: BigIntType?): BigIntType
	if not profile or not profile.upgrades then
		return BigInt.zero()
	end
	local upgrades = profile.upgrades
	local stabTier = math.floor((upgrades.stabilizerTier or 0) :: number)
	if upgrades.traitStabilizer ~= true or stabTier < 1 then
		return BigInt.zero()
	end
	local tiers = GameConfig.UPGRADES.traitStabilizer.tiers
	local tierRow = tiers[math.clamp(stabTier, 1, #tiers)]
	local minFee = BigInt.fromString(tierRow.fusionMinFee)
	local income = activeIncomePerSec or Genetics.computeTotalPlotIncomePerSec(profile, nil)
	local dynFee = BigInt.mulSmall(income, tierRow.fusionFeeSecondsOfIncome)
	if BigInt.gt(dynFee, minFee) then
		return dynFee
	end
	return minFee
end

-- Liste des traits stabilisables a partir de deux parents (mutations portees + Titanic si present).
function Genetics.getAvailableStabilizeTraits(parentA: any, parentB: any): { string }
	local traits: { string } = {}
	for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
		if hasMutation(parentA.mutations, mId) or hasMutation(parentB.mutations, mId) then
			table.insert(traits, mId)
		end
	end
	if parentA.size == "Titanic" or parentB.size == "Titanic" then
		table.insert(traits, "Titanic")
	end
	return traits
end

-- ============================================================================
-- Previsualisation exacte et tirage de fusion
-- ============================================================================

function Genetics.computeFusionPreview(parentA: any, parentB: any, context: FusionContext?)
	local ctx = context or {}
	local profile = ctx.profile
	if not profile and ctx.profileUpgrades then
		profile = {
			upgrades = ctx.profileUpgrades,
			codex = {
				discoveredSpecies = ctx.discoveredSpecies or {},
				discoveredRecipes = ctx.discoveredRecipes or {},
			},
			creatures = {},
		}
	end
	local upgrades = if profile and profile.upgrades then profile.upgrades else ctx.profileUpgrades
	local weather = ctx.weather or ctx.effectiveWeather or "clear"
	local arcCharged = (ctx.arcCharged == true) or (ctx.plotArcActive == true)
	local inZone2 = if ctx.inZone2 ~= nil then ctx.inZone2 else (upgrades ~= nil and upgrades.dualMutationZone == true)
	local incLevel = ctx.incubatorLevel or (if upgrades then upgrades.incubatorLevel else 1) or 1
	local discoveredSpecies = ctx.discoveredSpecies or (if profile and profile.codex then profile.codex.discoveredSpecies else {})
	local discoveredRecipes = ctx.discoveredRecipes or (if profile and profile.codex then profile.codex.discoveredRecipes else {})
	local stabilizerUnlocked = (upgrades ~= nil and upgrades.traitStabilizer == true and ((upgrades.stabilizerTier or 0) :: number) >= 1)

	local availableTraits = Genetics.getAvailableStabilizeTraits(parentA, parentB)
	local stabilizedTrait = ctx.stabilizedTrait
	local validStabilized = false
	if stabilizedTrait ~= nil and stabilizerUnlocked then
		for _, t in ipairs(availableTraits) do
			if t == stabilizedTrait then
				validStabilized = true
				break
			end
		end
	end
	local activeStabilizedTrait: string? = if validStabilized then stabilizedTrait else nil

	-- 1. Especes (somme strictement egale a 10000 bps = 100 %)
	local recipe = GameConfig.findRecipe(parentA.speciesId, parentB.speciesId)
	local isFirstFusion = ctx.isFirstFusion == true
	local isFirstFusionGuaranteed = (recipe ~= nil and recipe.firstFusionGuaranteed and isFirstFusion)
	local isKnownRecipe = (recipe ~= nil and discoveredRecipes[recipe.id] == true)

	local speciesOutcomes: { { speciesId: string, weightBps: number, pct: number, isUnknownSilhouette: boolean, isRecipeResult: boolean } } = {}
	if recipe then
		if isFirstFusionGuaranteed then
			table.insert(speciesOutcomes, {
				speciesId = recipe.resultSpeciesId,
				weightBps = 10000,
				pct = 100,
				isUnknownSilhouette = discoveredSpecies[recipe.resultSpeciesId] == nil,
				isRecipeResult = true,
			})
		else
			table.insert(speciesOutcomes, {
				speciesId = recipe.resultSpeciesId,
				weightBps = recipe.targetWeightBps,
				pct = recipe.targetWeightBps / 100,
				isUnknownSilhouette = discoveredSpecies[recipe.resultSpeciesId] == nil,
				isRecipeResult = true,
			})
			table.insert(speciesOutcomes, {
				speciesId = parentA.speciesId,
				weightBps = recipe.parentAWeightBps,
				pct = recipe.parentAWeightBps / 100,
				isUnknownSilhouette = discoveredSpecies[parentA.speciesId] == nil,
				isRecipeResult = false,
			})
			table.insert(speciesOutcomes, {
				speciesId = parentB.speciesId,
				weightBps = recipe.parentBWeightBps,
				pct = recipe.parentBWeightBps / 100,
				isUnknownSilhouette = discoveredSpecies[parentB.speciesId] == nil,
				isRecipeResult = false,
			})
		end
	elseif parentA.speciesId == parentB.speciesId then
		table.insert(speciesOutcomes, {
			speciesId = parentA.speciesId,
			weightBps = 10000,
			pct = 100,
			isUnknownSilhouette = discoveredSpecies[parentA.speciesId] == nil,
			isRecipeResult = false,
		})
	else
		table.insert(speciesOutcomes, {
			speciesId = parentA.speciesId,
			weightBps = 5000,
			pct = 50,
			isUnknownSilhouette = discoveredSpecies[parentA.speciesId] == nil,
			isRecipeResult = false,
		})
		table.insert(speciesOutcomes, {
			speciesId = parentB.speciesId,
			weightBps = 5000,
			pct = 50,
			isUnknownSilhouette = discoveredSpecies[parentB.speciesId] == nil,
			isRecipeResult = false,
		})
	end

	-- 2. Tailles (somme strictement egale a 10000 bps = 100 %)
	local titanicParents = (if parentA.size == "Titanic" then 1 else 0) + (if parentB.size == "Titanic" then 1 else 0)
	local sizeOutcomes: { { sizeId: string, weightBps: number, pct: number } } = {}
	if activeStabilizedTrait == "Titanic" and titanicParents >= 1 then
		table.insert(sizeOutcomes, { sizeId = "Tiny", weightBps = 0, pct = 0 })
		table.insert(sizeOutcomes, { sizeId = "Normal", weightBps = 0, pct = 0 })
		table.insert(sizeOutcomes, { sizeId = "Titanic", weightBps = 10000, pct = 100 })
	else
		local szWeights = GameConfig.SIZE_FUSION_WEIGHTS_BPS[titanicParents]
		for _, szId in ipairs(GameConfig.SIZE_ORDER) do
			local w = szWeights[szId]
			table.insert(sizeOutcomes, {
				sizeId = szId,
				weightBps = w,
				pct = w / 100,
			})
		end
	end

	-- 3. Mutations independantes (regle anti-regression CONTRACTS.md §7.1 #4 : max(heritage, spontane))
	local mutCtx = {
		weather = weather,
		arcCharged = arcCharged,
		incubatorLevel = incLevel,
		inZone2 = inZone2,
	}
	local mutationOutcomes: { { mutationId: string, weightBps: number, pct: number, source: string } } = {}
	for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
		local inA = hasMutation(parentA.mutations, mId)
		local inB = hasMutation(parentB.mutations, mId)
		local spontBps = Genetics.getSpontaneousMutationRateBps(mId, mutCtx)
		local finalBps: number
		local source: string

		if activeStabilizedTrait == mId and (inA or inB) then
			finalBps = 10000
			source = "stabilized"
		else
			local inheritBps = 0
			if inA and inB then
				inheritBps = GameConfig.MUTATION_INHERIT_BOTH_BPS
			elseif inA or inB then
				inheritBps = GameConfig.MUTATION_INHERIT_ONE_BPS
			end
			if inheritBps >= spontBps and inheritBps > 0 then
				finalBps = inheritBps
				source = if (inA and inB) then "inherit_both" else "inherit_one"
			else
				finalBps = spontBps
				source = "spontaneous"
			end
		end

		table.insert(mutationOutcomes, {
			mutationId = mId,
			weightBps = finalBps,
			pct = finalBps / 100,
			source = source,
		})
	end

	-- 4. Generation suivante & cout de stabilisation
	local nextGen = math.max(math.floor((parentA.generation or 1) :: number), math.floor((parentB.generation or 1) :: number)) + 1
	local childArcCharged = arcCharged or (parentA.arcCharged == true) or (parentB.arcCharged == true)

	local incomeCtx: IncomeContext = {
		plotArcActive = ctx.plotArcActive == true,
		effectiveWeather = weather,
	}
	local activeInc = ctx.activeIncomePerSec
	if not activeInc and profile then
		activeInc = Genetics.computeTotalPlotIncomePerSec(profile, incomeCtx)
	end
	local stabCostBig = if activeStabilizedTrait ~= nil then Genetics.computeStabilizationFee(profile, activeInc) else BigInt.zero()

	-- 5. Revenus projetes min / moyen / max en BigInt exact
	local guaranteedMuts: { string } = {}
	local allPossibleMuts: { string } = {}
	for _, mo in ipairs(mutationOutcomes) do
		if mo.weightBps == 10000 then
			table.insert(guaranteedMuts, mo.mutationId)
		end
		if mo.weightBps > 0 then
			table.insert(allPossibleMuts, mo.mutationId)
		end
	end

	local minSize = "Titanic"
	local maxSize = "Tiny"
	for _, so in ipairs(sizeOutcomes) do
		if so.weightBps > 0 then
			if so.sizeId == "Tiny" then
				minSize = "Tiny"
			elseif so.sizeId == "Normal" and minSize == "Titanic" then
				minSize = "Normal"
			end
			if so.sizeId == "Titanic" then
				maxSize = "Titanic"
			elseif so.sizeId == "Normal" and maxSize == "Tiny" then
				maxSize = "Normal"
			end
		end
	end

	local incomeMinBig: BigIntType? = nil
	local incomeMaxBig: BigIntType? = nil
	for _, spo in ipairs(speciesOutcomes) do
		if spo.weightBps > 0 then
			local minCand = Genetics.computeCreatureIncomePerSec({
				speciesId = spo.speciesId,
				mutations = guaranteedMuts,
				size = minSize,
				generation = nextGen,
				originWeather = weather,
				arcCharged = childArcCharged,
			}, profile, incomeCtx)
			if not incomeMinBig or BigInt.compare(minCand, incomeMinBig) < 0 then
				incomeMinBig = minCand
			end

			local maxCand = Genetics.computeCreatureIncomePerSec({
				speciesId = spo.speciesId,
				mutations = allPossibleMuts,
				size = maxSize,
				generation = nextGen,
				originWeather = weather,
				arcCharged = childArcCharged,
			}, profile, incomeCtx)
			if not incomeMaxBig or BigInt.compare(maxCand, incomeMaxBig) > 0 then
				incomeMaxBig = maxCand
			end
		end
	end
	local finalMin = incomeMinBig or BigInt.fromNumber(1)
	local finalMax = incomeMaxBig or finalMin

	-- Calcul de l'esperance mathematique exacte en BigInt (zero debordement float meme au-dela de stabilizerTier 6 / Vg+)
	local gNum, gDen = computeGlobalMultiplierFraction(profile, incomeCtx)
	local WEIGHT_SCALE = 1000000
	local expectedNumSum = BigInt.zero()
	local expectedWeightSum = 0
	for _, spo in ipairs(speciesOutcomes) do
		if spo.weightBps > 0 then
			local pSp = spo.weightBps / 10000
			for _, szo in ipairs(sizeOutcomes) do
				if szo.weightBps > 0 then
					local pSz = szo.weightBps / 10000
					local pSpSz = pSp * pSz
					for mask = 0, 31 do
						local pMask = 1
						local maskMuts: { string } = {}
						for bitIdx = 1, 5 do
							local mo = mutationOutcomes[bitIdx]
							local bitOn = bit32.band(mask, bit32.lshift(1, bitIdx - 1)) ~= 0
							if bitOn then
								if mo.weightBps == 0 then
									pMask = 0
									break
								end
								pMask *= (mo.weightBps / 10000)
								table.insert(maskMuts, mo.mutationId)
							else
								if mo.weightBps == 10000 then
									pMask = 0
									break
								end
								pMask *= ((10000 - mo.weightBps) / 10000)
							end
						end
						if pMask > 0 then
							local wInt = math.floor(pSpSz * pMask * WEIGHT_SCALE + 0.5)
							if wInt > 0 then
								local cNum, cDen = computeCreatureBaseFraction({
									speciesId = spo.speciesId,
									mutations = maskMuts,
									size = szo.sizeId,
									generation = nextGen,
									originWeather = weather,
									arcCharged = childArcCharged,
								}, profile)
								local scaleFactor = math.floor(COMMON_CREATURE_DEN / cDen)
								expectedNumSum = BigInt.add(expectedNumSum, BigInt.mulSmall(BigInt.mulSmall(cNum, scaleFactor), wInt))
								expectedWeightSum += wInt
							end
						end
					end
				end
			end
		end
	end

	local denomWeight = if expectedWeightSum > 0 then expectedWeightSum else WEIGHT_SCALE
	local avgNum = BigInt.mul(expectedNumSum, gNum)
	local avgDen = BigInt.mul(BigInt.mulSmall(BigInt.fromNumber(COMMON_CREATURE_DEN), denomWeight), BigInt.fromNumber(gDen))
	local incomeAvgBig = BigInt.divMod(avgNum, avgDen)
	if BigInt.compare(incomeAvgBig, finalMin) < 0 then
		incomeAvgBig = finalMin
	elseif BigInt.compare(incomeAvgBig, finalMax) > 0 then
		incomeAvgBig = finalMax
	end

	return {
		recipeId = if recipe then recipe.id else nil,
		isRecipe = recipe ~= nil,
		isKnownRecipe = isKnownRecipe,
		isFirstFusionGuaranteed = isFirstFusionGuaranteed,
		hasUnknownSilhouette = (recipe ~= nil and discoveredSpecies[recipe.resultSpeciesId] == nil),
		nextGeneration = nextGen,
		weather = weather,
		arcCharged = childArcCharged,
		speciesOutcomes = speciesOutcomes,
		sizeOutcomes = sizeOutcomes,
		mutationOutcomes = mutationOutcomes,
		availableStabilizeTraits = availableTraits,
		stabilizedTrait = activeStabilizedTrait,
		stabilizationCost = BigInt.toString(stabCostBig),
		incomeMin = BigInt.toString(finalMin),
		incomeAvg = BigInt.toString(incomeAvgBig),
		incomeMax = BigInt.toString(finalMax),
	}
end

-- Execute le tirage de fusion en utilisant strictement les probabilites calculees par computeFusionPreview.
function Genetics.rollFusion(parentA: any, parentB: any, context: FusionContext?, rngFunc: RngFunc?)
	local rng = rngFunc or defaultRng
	local preview = Genetics.computeFusionPreview(parentA, parentB, context)

	-- 1. Espece
	local spRoll = rollBps(rng)
	local spAcc = 0
	local chosenSpecies = preview.speciesOutcomes[1].speciesId
	for _, entry in ipairs(preview.speciesOutcomes) do
		spAcc += entry.weightBps
		if spRoll < spAcc then
			chosenSpecies = entry.speciesId
			break
		end
	end

	-- 2. Mutations independantes (ordre canonique, sans doublon)
	local mutations: { string } = {}
	for _, mo in ipairs(preview.mutationOutcomes) do
		if mo.weightBps >= 10000 or rollBps(rng) < mo.weightBps then
			table.insert(mutations, mo.mutationId)
		end
	end

	-- 3. Taille exclusive
	local szRoll = rollBps(rng)
	local szAcc = 0
	local chosenSize = "Normal"
	for _, so in ipairs(preview.sizeOutcomes) do
		szAcc += so.weightBps
		if szRoll < szAcc then
			chosenSize = so.sizeId
			break
		end
	end

	return {
		speciesId = chosenSpecies,
		mutations = mutations,
		size = chosenSize,
		generation = preview.nextGeneration,
		parentIds = { parentA.id, parentB.id },
		parentSpecies = { parentA.speciesId, parentB.speciesId },
		originWeather = preview.weather,
		arcCharged = preview.arcCharged,
		stabilizedTrait = preview.stabilizedTrait,
		recipeId = preview.recipeId,
	}
end

return table.freeze(Genetics)
