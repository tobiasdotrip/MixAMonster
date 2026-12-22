--!strict
--[[
	Guidance.luau
	Calcul deterministe de la prochaine piste atteignable (Lot 1 & Lot 3).
	Ne modifie aucun tirage serveur : lit uniquement le profil, les creatures possedees,
	les favoris, les oeufs en cours, les prix exacts BigInt, les places libres et la recette epinglee.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local Guidance = {}

export type GuidanceAction = {
	headline: string, -- <= 5 mots pour le bandeau terrain
	ctaLabel: string, -- texte court du bouton principal
	actionType: string, -- "hatch" | "wait_egg" | "fuse" | "buy_egg" | "open_shop" | "place_creature" | "open_inventory" | "open_weather" | "open_codex"
	actionPayload: { [string]: any },
	targetRecipeId: string?,
	targetWorldKey: string?, -- "incubator" | "lab" | "shop" | "beacon" | nil
	sparkleHint: string?, -- courte piste affichee apres une decouverte
	arcLossWarning: string?,
	isWaitState: boolean,
	waitRemainingSec: number,
}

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

local function countPlaced(creatures: { any }): number
	local n = 0
	for _, c in ipairs(creatures) do
		if c.slotIndex ~= nil then
			n += 1
		end
	end
	return n
end

local function findCreaturesBySpecies(creatures: { any }, speciesId: string): ({ any }, { any })
	local unlocked: { any } = {}
	local locked: { any } = {}
	for _, c in ipairs(creatures) do
		if c.speciesId == speciesId then
			if c.locked == true then
				table.insert(locked, c)
			else
				table.insert(unlocked, c)
			end
		end
	end
	return unlocked, locked
end

local function getReadyAndIncubatingEggs(profile: any, nowSec: number): (any?, any?, number, number)
	local readyEgg: any = nil
	local nextIncEgg: any = nil
	local nextRem = math.huge
	local incubatingCount = 0

	for _, egg in ipairs(profile.pendingEggs or {}) do
		if egg.slotIndex ~= nil then
			incubatingCount += 1
			local readyAt = tonumber(egg.readyAt) or 0
			if readyAt <= nowSec then
				if not readyEgg then
					readyEgg = egg
				end
			else
				local rem = math.max(1, readyAt - nowSec)
				if rem < nextRem then
					nextRem = rem
					nextIncEgg = egg
				end
			end
		end
	end

	return readyEgg, nextIncEgg, if nextRem == math.huge then 0 else nextRem, incubatingCount
end

local function freeSlot(profile: any): number?
	for i = 1, profile.upgrades.plotSlots do
		if GameConfig.slotFree(profile, i) then
			return i
		end
	end
	return nil
end

local function eggShortName(eggId: string): string
	if eggId == "egg_meadow" then
		return "Clairière"
	elseif eggId == "egg_storm" then
		return "Orage"
	elseif eggId == "egg_abyss" then
		return "Nébuleuse"
	end
	local def = GameConfig.EGGS[eggId]
	return if def then def.nameFr else eggId
end

-- Verifie si consommer parentAId + parentBId coupe l'arc conducteur (ou prive le terrain d'une paire)
function Guidance.computeArcLossWarning(profile: any, parentAId: string?, parentBId: string?, plotArcActive: boolean?): string?
	if not profile or not parentAId or not parentBId then
		return nil
	end
	local placedConductiveTotal = 0
	local placedConductiveConsumed = 0
	local totalConductive = 0
	local consumedConductive = 0

	for _, c in ipairs(profile.creatures or {}) do
		local sp = GameConfig.SPECIES[c.speciesId]
		if sp and sp.isConductive == true then
			totalConductive += 1
			local isConsumed = (c.id == parentAId or c.id == parentBId)
			if isConsumed then
				consumedConductive += 1
			end
			if c.slotIndex ~= nil then
				placedConductiveTotal += 1
				if isConsumed then
					placedConductiveConsumed += 1
				end
			end
		end
	end

	if consumedConductive == 0 then
		return nil
	end
	-- Note : si le resultat lui-meme est conducteur (foudroche / pyrotonnerre), on passe de 2 -> 1 conducteur
	if plotArcActive == true and placedConductiveConsumed > 0 and (placedConductiveTotal - placedConductiveConsumed) < 2 then
		return "Attention : consommer ce conducteur coupera l'Arc Conducteur actif."
	end
	if placedConductiveTotal >= 2 and placedConductiveConsumed > 0 and (placedConductiveTotal - placedConductiveConsumed) < 2 then
		return "Note : votre paire conductrice sur le terrain sera séparée."
	end
	if totalConductive >= 2 and (totalConductive - consumedConductive) < 2 then
		return "Note : cette fusion réduit votre paire de conducteurs."
	end
	return nil
end

-- Trouve l'oeuf source d'une espece (directement ou via son parent de base)
function Guidance.findSourceEggForSpecies(speciesId: string, discoveredSpecies: { [string]: any }?): string?
	local sp = GameConfig.SPECIES[speciesId]
	if not sp then
		return nil
	end
	if sp.sourceType == "egg" then
		return sp.sourceId
	end
	local rec = GameConfig.RECIPES[sp.sourceId]
	if rec then
		-- Retourne l'oeuf d'un parent manquant en priorite
		local pA = GameConfig.SPECIES[rec.parentA]
		local pB = GameConfig.SPECIES[rec.parentB]
		if pA and pA.sourceType == "egg" then
			return pA.sourceId
		end
		if pB and pB.sourceType == "egg" then
			return pB.sourceId
		end
	end
	return "egg_meadow"
end

-- Calcule l'action concrete pour progresser vers une recette precise (utilise par Carnet + HUD)
function Guidance.getRecipeAction(state: any, recipeId: string): GuidanceAction?
	local profile = state and state.profile
	if not profile then
		return nil
	end
	local rec = GameConfig.RECIPES[recipeId]
	if not rec then
		return nil
	end

	local creatures = profile.creatures or {}
	local coinsBi = parseBig(profile.coins)
	local nowSec = tonumber(state.serverTime) or os.time()
	local _, nextIncEgg, nextRem, incCount = getReadyAndIncubatingEggs(profile, nowSec)
	local incFull = freeSlot(profile) == nil
	local discovered = (profile.codex and profile.codex.discoveredSpecies) or {}

	local spA = GameConfig.SPECIES[rec.parentA]
	local spB = GameConfig.SPECIES[rec.parentB]
	local spRes = GameConfig.SPECIES[rec.resultSpeciesId]
	local resDiscovered = discovered[rec.resultSpeciesId] ~= nil
	local resLabel = if resDiscovered and spRes then spRes.nameFr else "un hybride"

	local unA, lkA = findCreaturesBySpecies(creatures, rec.parentA)
	local unB, lkB = findCreaturesBySpecies(creatures, rec.parentB)

	-- 1. Les deux parents sont possedes et deverrouilles -> Pret a fusionner !
	if #unA >= 1 and #unB >= 1 then
		local pA = unA[1]
		local pB = unB[1]
		local isFirst = (profile.tutorial and profile.tutorial.firstFusionDone ~= true) and rec.firstFusionGuaranteed
		local pct = if isFirst then 100 else math.floor((rec.targetWeightBps or 8000) / 100)
		local arcWarn = Guidance.computeArcLossWarning(profile, pA.id, pB.id, state.myArcActive == true)
		local hint = string.format(
			"%s + %s -> %s (%d %%)",
			if spA then spA.nameFr else rec.parentA,
			if spB then spB.nameFr else rec.parentB,
			resLabel,
			pct
		)
		if rec.id == "rec_pyrotonnerre" then
			hint = string.format("Pinflamme + Voltine (%d %%, consomme Pinflamme)", pct)
		end
		return {
			headline = if isFirst then "Fusion prête" else "Fusion prête",
			ctaLabel = "Au labo",
			actionType = "fuse",
			actionPayload = {
				parentAId = pA.id,
				parentBId = pB.id,
				recipeId = rec.id,
			},
			targetRecipeId = rec.id,
			targetWorldKey = "lab",
			sparkleHint = hint,
			arcLossWarning = arcWarn,
			isWaitState = false,
			waitRemainingSec = 0,
		}
	end

	-- 2. Les deux especes sont possedees mais l'une est verrouillee en favori
	if (#unA + #lkA) >= 1 and (#unB + #lkB) >= 1 then
		local lockedOne = if #unA == 0 then lkA[1] else lkB[1]
		return {
			headline = "Un parent est favori",
			ctaLabel = "Voir le sac",
			actionType = "open_inventory",
			actionPayload = {
				focusCreatureId = lockedOne.id,
				recipeId = rec.id,
			},
			targetRecipeId = rec.id,
			targetWorldKey = nil,
			sparkleHint = "Déverrouille ton favori ou éclore un double pour fusionner.",
			arcLossWarning = nil,
			isWaitState = false,
			waitRemainingSec = 0,
		}
	end

	-- 3. Un parent manque : determiner quel parent et comment l'obtenir
	local missingSpeciesId = if (#unA + #lkA) == 0 then rec.parentA else rec.parentB
	local missingSp = GameConfig.SPECIES[missingSpeciesId]
	if missingSp and missingSp.sourceType == "recipe" then
		-- Il faut d'abord fusionner le parent hybride manquant
		return Guidance.getRecipeAction(state, missingSp.sourceId)
	end

	local eggId = Guidance.findSourceEggForSpecies(missingSpeciesId, discovered) or "egg_meadow"
	local eggDef = GameConfig.EGGS[eggId] or GameConfig.EGGS.egg_meadow
	local eggCostBi = parseBig(eggDef.cost)
	local canAfford = BigInt.gte(coinsBi, eggCostBi)
	local costCompact = BigInt.formatCompactCeil(eggCostBi)
	local shortEgg = eggShortName(eggId)

	if incFull and nextIncEgg then
		return {
			headline = string.format("Éclosion · %d s", nextRem),
			ctaLabel = string.format("En cours · %d s", nextRem),
			actionType = "wait_egg",
			actionPayload = { eggId = eggId, recipeId = rec.id },
			targetRecipeId = rec.id,
			targetWorldKey = "incubator",
			sparkleHint = string.format("Prochaine étape : Œuf de %s (%s) pour %s.", shortEgg, costCompact, resLabel),
			arcLossWarning = nil,
			isWaitState = true,
			waitRemainingSec = nextRem,
		}
	end

	if canAfford then
		local hint = string.format("Tente l'Œuf de %s (%s) pour %s.", shortEgg, costCompact, resLabel)
		if rec.id == "rec_vapeurix" and missingSpeciesId == "braison" then
			hint = "Retrouve Braison dans l'Œuf de Clairière (25) pour tenter Vapeurix."
		elseif rec.id == "rec_foudroche" and missingSpeciesId == "ferroc" then
			hint = "Ferroc éclot dans l'Œuf de Nébuleuse (2.5 K) : paire conductrice ou Foudroche."
		end
		return {
			headline = "Œuf " .. shortEgg .. " disponible",
			ctaLabel = "Œuf " .. shortEgg .. " · " .. costCompact,
			actionType = "open_shop",
			actionPayload = {
				selectEggId = eggId,
				recipeId = rec.id,
			},
			targetRecipeId = rec.id,
			targetWorldKey = "shop",
			sparkleHint = hint,
			arcLossWarning = nil,
			isWaitState = false,
			waitRemainingSec = 0,
		}
	else
		local diffBi = BigInt.sub(eggCostBi, coinsBi)
		local diffCompact = BigInt.formatCompactCeil(diffBi)
		return {
			headline = "Manque " .. diffCompact .. " · " .. shortEgg,
			ctaLabel = "Voir les œufs",
			actionType = "open_shop",
			actionPayload = {
				selectEggId = eggId,
				recipeId = rec.id,
			},
			targetRecipeId = rec.id,
			targetWorldKey = "shop",
			sparkleHint = string.format("Manque %s pièces pour l'Œuf de %s (%s).", diffCompact, shortEgg, costCompact),
			arcLossWarning = nil,
			isWaitState = false,
			waitRemainingSec = 0,
		}
	end
end

-- Calcule la piste principale du joueur a cet instant exact
function Guidance.compute(state: any, pinnedRecipeId: string?): GuidanceAction
	local profile = state and state.profile
	if not profile then
		return {
			headline = "Chargement du terrain",
			ctaLabel = "Patienter",
			actionType = "open_codex",
			actionPayload = {},
			targetRecipeId = nil,
			targetWorldKey = nil,
			sparkleHint = nil,
			arcLossWarning = nil,
			isWaitState = true,
			waitRemainingSec = 0,
		}
	end

	local nowSec = tonumber(state.serverTime) or os.time()
	local creatures = profile.creatures or {}
	local coinsBi = parseBig(profile.coins)
	local cpsBi = parseBig(state.coinsPerSec or "0")
	local tut = profile.tutorial or {}
	local tutStep = tonumber(tut.step) or 3
	local firstFusionDone = tut.firstFusionDone == true
	local discoveredRecipes = (profile.codex and profile.codex.discoveredRecipes) or {}
	local discoveredSpecies = (profile.codex and profile.codex.discoveredSpecies) or {}

	local readyEgg, nextIncEgg, nextRem, incCount = getReadyAndIncubatingEggs(profile, nowSec)
	local placedCount = countPlaced(creatures)
	local maxSlots = (profile.upgrades and profile.upgrades.plotSlots) or 4

	-- 1. Un oeuf est pret a eclore -> priorite absolue !
	if readyEgg then
		local isFirst = (tutStep == 0)
		local isSecond = (tutStep == 1)
		return {
			headline = if isFirst then "Touche l'œuf prêt" elseif isSecond then "2e œuf prêt !" else "Œuf prêt à éclore",
			ctaLabel = "Éclore",
			actionType = "hatch",
			actionPayload = { eggInstanceId = readyEgg.eggInstanceId, eggId = readyEgg.eggId },
			targetRecipeId = if not firstFusionDone then "rec_pinflamme" else nil,
			targetWorldKey = "incubator",
			sparkleHint = nil,
			arcLossWarning = nil,
			isWaitState = false,
			waitRemainingSec = 0,
		}
	end

	if freeSlot(profile) then
		for _, egg in profile.pendingEggs do
			if egg.quickSlot then
				return {
					headline = "Choisis un œuf",
					ctaLabel = "Poser un œuf",
					actionType = "select_egg",
					actionPayload = { quickSlot = egg.quickSlot },
					isWaitState = false,
					waitRemainingSec = 0,
				}
			end
		end
	end

	-- 2. Pendant les 8 s du second oeuf gratuit (step == 1) : laisser le joueur sur le terrain !
	if tutStep == 1 and nextIncEgg then
		return {
			headline = string.format("2e œuf · %d s", nextRem),
			ctaLabel = string.format("2e œuf · %d s", nextRem),
			actionType = "wait_egg",
			actionPayload = { eggInstanceId = nextIncEgg.eggInstanceId },
			targetRecipeId = "rec_pinflamme",
			targetWorldKey = "incubator",
			sparkleHint = "Observe ton compagnon pendant l'incubation.",
			arcLossWarning = nil,
			isWaitState = true,
			waitRemainingSec = nextRem,
		}
	end

	-- 3. Revenu nul hors debut d'eclosion : placer ou filet de secours gratuit
	if BigInt.isZero(cpsBi) and tutStep >= 1 then
		if placedCount == 0 and #creatures > 0 and freeSlot(profile)~=nil then
			return {
				headline = "Place un monstre",
				ctaLabel = "Placer",
				actionType = "place_creature",
				actionPayload = { creatureId = creatures[1].id, slotIndex = freeSlot(profile) },
				targetRecipeId = nil,
				targetWorldKey = nil,
				sparkleHint = "Place un compagnon pour relancer tes pièces.",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		elseif nextIncEgg then
			return {
				headline = string.format("Œuf en cours · %d s", nextRem),
				ctaLabel = string.format("En cours · %d s", nextRem),
				actionType = "wait_egg",
				actionPayload = { eggInstanceId = nextIncEgg.eggInstanceId },
				targetRecipeId = nil,
				targetWorldKey = "incubator",
				sparkleHint = nil,
				arcLossWarning = nil,
				isWaitState = true,
				waitRemainingSec = nextRem,
			}
		elseif BigInt.lt(coinsBi, parseBig(GameConfig.EGGS.egg_meadow.cost)) then
			return {
				headline = "Œuf de secours gratuit",
				ctaLabel = "Œuf gratuit",
				actionType = "buy_egg",
				actionPayload = { eggId = "egg_meadow" },
				targetRecipeId = nil,
				targetWorldKey = "shop",
				sparkleHint = "Repars gratuitement avec un Œuf de Clairière.",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		end
	end

	-- 4. Premiere fusion tutorielle (Brindille + Braison -> Pinflamme)
	if not firstFusionDone then
		local pinAction = Guidance.getRecipeAction(state, "rec_pinflamme")
		if pinAction then
			return pinAction
		end
	end

	-- 5. Recette epinglee par le joueur (si non encore decouverte)
	if pinnedRecipeId and GameConfig.RECIPES[pinnedRecipeId] and not discoveredRecipes[pinnedRecipeId] then
		local pinnedAction = Guidance.getRecipeAction(state, pinnedRecipeId)
		if pinnedAction then
			return pinnedAction
		end
	end

	-- 6. Recette inconnue deja faisable immediatement avec les parents possedes (ex: Pinflamme + Voltine -> Pyrotonnerre)
	local unknownRecipeOrder = {
		"rec_pyrotonnerre",
		"rec_vapeurix",
		"rec_foudroche",
		"rec_sylvamp",
		"rec_astralys",
		"rec_pinflamme",
	}
	for _, recId in ipairs(unknownRecipeOrder) do
		if not discoveredRecipes[recId] then
			local rec = GameConfig.RECIPES[recId]
			if rec then
				local unA = findCreaturesBySpecies(creatures, rec.parentA)
				local unB = findCreaturesBySpecies(creatures, rec.parentB)
				if #unA >= 1 and #unB >= 1 then
					local act = Guidance.getRecipeAction(state, recId)
					if act then
						return act
					end
				end
			end
		end
	end

	-- 7. Si le joueur possede Givreau sans Braison et Vapeurix inconnu -> proposer Oeuf de Clairiere (25)
	if not discoveredRecipes.rec_vapeurix then
		local unG, lkG = findCreaturesBySpecies(creatures, "givreau")
		local unB, lkB = findCreaturesBySpecies(creatures, "braison")
		if (#unG + #lkG) >= 1 and (#unB + #lkB) == 0 then
			local act = Guidance.getRecipeAction(state, "rec_vapeurix")
			if act then
				return act
			end
		end
	end

	-- 8. Apres Pinflamme : si ni Voltine ni Givreau encore decouverts -> proposer l'Oeuf d'Orage (250)
	if not discoveredSpecies.voltine and not discoveredSpecies.givreau then
		local stormDef = GameConfig.EGGS.egg_storm
		local stormCost = parseBig(stormDef.cost)
		local canAfford = BigInt.gte(coinsBi, stormCost)
		local incFull = freeSlot(profile) == nil
		if incFull and nextIncEgg then
			return {
				headline = string.format("Œuf en cours · %d s", nextRem),
				ctaLabel = string.format("En cours · %d s", nextRem),
				actionType = "wait_egg",
				actionPayload = { selectEggId = "egg_storm" },
				targetRecipeId = "rec_pyrotonnerre",
				targetWorldKey = "incubator",
				sparkleHint = "Prochaine piste : Œuf d'Orage (250) pour Voltine ou Givreau.",
				arcLossWarning = nil,
				isWaitState = true,
				waitRemainingSec = nextRem,
			}
		end
		if canAfford then
			return {
				headline = "Œuf d'Orage disponible",
				ctaLabel = "Voir les œufs",
				actionType = "open_shop",
				actionPayload = { selectEggId = "egg_storm" },
				targetRecipeId = "rec_pyrotonnerre",
				targetWorldKey = "shop",
				sparkleHint = "L'Œuf d'Orage (250) débloque Voltine (conducteur) ou Givreau.",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		else
			local diff = BigInt.formatCompactCeil(BigInt.sub(stormCost, coinsBi))
			return {
				headline = "Œuf d'Orage · -" .. diff,
				ctaLabel = "Voir les œufs",
				actionType = "open_shop",
				actionPayload = { selectEggId = "egg_storm" },
				targetRecipeId = "rec_pyrotonnerre",
				targetWorldKey = "shop",
				sparkleHint = "Encore " .. diff .. " pièces pour l'Œuf d'Orage (250).",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		end
	end

	-- 9. Experience electrique si le joueur a au moins 1 conducteur mais pas encore teste l'arc
	local conductiveCount = 0
	local placedConductives = 0
	for _, c in ipairs(creatures) do
		local sp = GameConfig.SPECIES[c.speciesId]
		if sp and sp.isConductive == true then
			conductiveCount += 1
			if c.slotIndex ~= nil then
				placedConductives += 1
			end
		end
	end

	if conductiveCount == 1 then
		-- Explique comment obtenir un 2e conducteur (Orage 250 ou Nebuleuse 2.5K pour Ferroc)
		local abyssCost = parseBig(GameConfig.EGGS.egg_abyss.cost)
		local preferAbyss = BigInt.gte(coinsBi, abyssCost)
		local eggId = if preferAbyss then "egg_abyss" else "egg_storm"
		local costStr = BigInt.formatCompactCeil(parseBig(GameConfig.EGGS[eggId].cost))
		return {
			headline = "Trouve un 2e conducteur",
			ctaLabel = "Œuf " .. eggShortName(eggId) .. " · " .. costStr,
			actionType = "open_shop",
			actionPayload = { selectEggId = eggId },
			targetRecipeId = "rec_foudroche",
			targetWorldKey = "shop",
			sparkleHint = "Un 2e conducteur (Voltine ou Ferroc) forme un Arc Électrique sous Orage.",
			arcLossWarning = nil,
			isWaitState = false,
			waitRemainingSec = 0,
		}
	elseif conductiveCount >= 2 and not state.myArcActive then
		if placedConductives < 2 then
			return {
				headline = "Place 2 conducteurs proches",
				ctaLabel = "Placer la paire",
				actionType = "open_inventory",
				actionPayload = {},
				targetRecipeId = "rec_foudroche",
				targetWorldKey = nil,
				sparkleHint = "Place tes 2 conducteurs près de l’œuf pour l'Arc Électrique.",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		elseif state.effectiveWeather ~= "storm" and state.effectiveWeather ~= "boreal" and BigInt.gte(coinsBi, parseBig("150")) then
			return {
				headline = "Active un Micro-Orage",
				ctaLabel = "Balise Météo",
				actionType = "open_weather",
				actionPayload = {},
				targetRecipeId = if not discoveredRecipes.rec_foudroche then "rec_foudroche" else nil,
				targetWorldKey = "beacon",
				sparkleHint = "Active un Micro-Orage (150) pour relier tes 2 conducteurs !",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		end
	end

	-- 10. Sinon : meilleure recette inconnue restante (par cout croissant d'oeuf)
	local fallbackOrder = {
		"rec_vapeurix",
		"rec_pyrotonnerre",
		"rec_foudroche",
		"rec_sylvamp",
		"rec_astralys",
	}
	for _, recId in ipairs(fallbackOrder) do
		if not discoveredRecipes[recId] then
			local act = Guidance.getRecipeAction(state, recId)
			if act then
				return act
			end
		end
	end

	-- 11. Toutes les recettes decouvertes : mutation manquante ou record reel
	local seenMuts: { [string]: boolean } = {}
	for _, entry in pairs(discoveredSpecies) do
		if entry and entry.mutationsSeen then
			for mId, flag in pairs(entry.mutationsSeen) do
				if flag == true then
					seenMuts[mId] = true
				end
			end
		end
	end
	for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
		if not seenMuts[mId] then
			local mDef = GameConfig.MUTATIONS[mId]
			return {
				headline = "Trait à découvrir : " .. (if mDef then mDef.nameFr else mId),
				ctaLabel = "Voir le Carnet",
				actionType = "open_codex",
				actionPayload = {},
				targetRecipeId = nil,
				targetWorldKey = nil,
				sparkleHint = "Chasse la mutation " .. (if mDef then mDef.nameFr else mId) .. " via météo ou fusions.",
				arcLossWarning = nil,
				isWaitState = false,
				waitRemainingSec = 0,
			}
		end
	end

	-- Record personnel reel (generation max + revenu)
	local bestGen = 1
	for _, c in ipairs(creatures) do
		if (tonumber(c.generation) or 1) > bestGen then
			bestGen = tonumber(c.generation) or 1
		end
	end
	return {
		headline = string.format("Collection 6/6 · G%d", bestGen),
		ctaLabel = "Améliorer terrain",
		actionType = "open_shop",
		actionPayload = { tab = "upgrades" },
		targetRecipeId = nil,
		targetWorldKey = "shop",
		sparkleHint = "Record actuel : +" .. BigInt.formatCompactFloor(cpsBi) .. "/s (G" .. tostring(bestGen) .. ").",
		arcLossWarning = nil,
		isWaitState = false,
		waitRemainingSec = 0,
	}
end

return table.freeze(Guidance)
