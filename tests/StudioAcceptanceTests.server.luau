--!strict
--[[
	StudioAcceptanceTests.server.luau
	Script de recette autonome et DETERMINISTE pour Roblox Studio (Agent F — Qualite).
	STRICTEMENT isole dans tests/ — jamais inclus dans src/ ni dans le jeu publie.

	Execution dans Roblox Studio :
	- Generer une place de recette via :
	    python3 tools/build_rbxlx.py --include-tests --output build/MixAMonster_QA.rbxlx
	  ou copier ce Script dans ServerScriptService uniquement pendant la recette.
	- Lancer Play / Run (F5 / F8) et consulter la console Output :
	    [ACCEPTANCE PASS/FAIL] #1..#9 ...
	    [ACCEPTANCE SUMMARY] X/9 PASSED

	Nettoie automatiquement tous ses objets temporaires et terrains mock a la fin.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

-- Attendre brievement que Main.server.luau ait initialise Remotes et MixAMonsterWorld
task.wait(0.8)

local Shared = ReplicatedStorage:WaitForChild("Shared", 15)
local ServerFolder = ServerScriptService:WaitForChild("Server", 15)

local BigInt = require(Shared:WaitForChild("BigInt"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Guidance = require(Shared:WaitForChild("Guidance"))
local Genetics = require(Shared:WaitForChild("Genetics"))
local NetProtocol = require(Shared:WaitForChild("NetProtocol"))
local CreatureVisuals = require(Shared:WaitForChild("CreatureVisuals"))

local SaveService = require(ServerFolder:WaitForChild("SaveService"))
local EconomyService = require(ServerFolder:WaitForChild("EconomyService"))
local PlotService = require(ServerFolder:WaitForChild("PlotService"))
local HatchFusionService = require(ServerFolder:WaitForChild("HatchFusionService"))

-- Si le script est lance en standalone sans Main.server.luau, initialiser le monde proprement
local createdWorldLocally = false
if not Workspace:FindFirstChild("MixAMonsterWorld") then
	local wbInst = ServerFolder:FindFirstChild("WorldBuilder")
	if wbInst and wbInst:IsA("ModuleScript") then
		local WorldBuilder = require(wbInst)
		local worldData = WorldBuilder.buildWorld()
		local remotes = NetProtocol.ensureRemotes()
		PlotService.init(worldData, remotes)
		createdWorldLocally = true
	end
end

-- ============================================================================
-- Helpers deterministes & assertions
-- ============================================================================

local function assertTrue(cond: any, msg: string)
	if not cond then
		error(msg, 2)
	end
end

local function assertEq(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: attendu=%s, obtenu=%s", label, tostring(expected), tostring(actual)), 2)
	end
end

local function makeMockPlayer(userId: number, displayName: string): any
	return {
		UserId = userId,
		Name = displayName,
		DisplayName = displayName,
	}
end

local function deepEqual(a: any, b: any): boolean
	if typeof(a) ~= typeof(b) then
		return false
	end
	if typeof(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k, _ in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function countParticleRates(model: Instance): (number, number)
	local totalRate = 0
	local activeCount = 0
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("ParticleEmitter") then
			if desc.Enabled and desc.Rate > 0 then
				totalRate += desc.Rate
				activeCount += 1
			end
		end
	end
	return totalRate, activeCount
end

local function makeTempFolder(): Folder
	local existing = Workspace:FindFirstChild("_QA_Acceptance_Temp")
	if existing then
		existing:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "_QA_Acceptance_Temp"
	f.Parent = Workspace
	return f
end

local allocatedMockPlayers: { any } = {}
local function registerMockPlayer(plr: any): any
	table.insert(allocatedMockPlayers, plr)
	return plr
end

local function cleanupAllMockPlayers()
	for _, plr in ipairs(allocatedMockPlayers) do
		pcall(PlotService.releasePlot, plr)
		pcall(EconomyService.clearPlayerCache, plr.UserId)
		pcall(HatchFusionService.clearPlayerCache, plr.UserId)
		pcall(SaveService.clearRuntimeFlags, plr.UserId)
	end
	table.clear(allocatedMockPlayers)
	local temp = Workspace:FindFirstChild("_QA_Acceptance_Temp")
	if temp then
		temp:Destroy()
	end
	if createdWorldLocally then
		local world = Workspace:FindFirstChild("MixAMonsterWorld")
		if world then
			world:Destroy()
		end
	end
end

-- ============================================================================
-- PARCOURS 1 : Nouveau joueur (2 oeufs gratuits, < 30 s, 1re fusion garantie)
-- ============================================================================

local function test1_NewPlayer(): string
	local t0 = 1_800_000_000
	local plr = registerMockPlayer(makeMockPlayer(-990001, "QA_NewPlayer"))
	local profile = SaveService.createDefaultProfile(t0)

	assertEq(#profile.pendingEggs, 2, "2 oeufs gratuits au depart")
	assertEq(profile.pendingEggs[1].quickSlot, 1, "Premier œuf en barre")
	assertTrue(EconomyService.placeEgg(profile,"egg_starter_1",1,t0).ok,"Pose du premier œuf")
	assertTrue(profile.pendingEggs[1].readyAt <= t0, "Oeuf 1 pret immediatement (< 30 s)")
	assertEq(profile.pendingEggs[1].guaranteedSpecies, "brindille", "Starter 1 = brindille")
	assertEq(profile.pendingEggs[2].guaranteedSpecies, "braison", "Starter 2 = braison")

	-- Eclosion oeuf 1 a t0 (RNG deterministe)
	local constRng = function()
		return 0.5
	end
	local h1 = HatchFusionService.hatchEgg(plr, profile, profile.pendingEggs[1].eggInstanceId, "qa1_h1", {
		now = t0,
		effectiveWeather = "clear",
		rngFunc = constRng,
	})
	assertTrue(h1.ok, "Eclosion starter 1 reussie: " .. tostring(h1.code))
	assertEq(h1.data.creature.speciesId, "brindille", "1re creature = brindille")
	assertEq(h1.data.creature.slotIndex, 1, "Auto-placee sur slot 1")
	assertEq(profile.tutorial.step, 1, "Tutoriel passe a step=1")

	-- Verifier production > 0 apres 1re eclosion
	local inc1 = EconomyService.computeTotalIncomePerSec(profile, false, "clear")
	assertTrue(BigInt.gt(inc1, BigInt.zero()), "Production > 0 apres 1re eclosion")

	assertEq(#profile.pendingEggs,1,"Deuxième œuf conservé")
	assertEq(profile.pendingEggs[1].slotIndex,nil,"Aucune pose automatique")
	assertTrue(EconomyService.placeEgg(profile,"egg_starter_2",2,t0).ok,"Pose du deuxième œuf")
	local waitSec = profile.pendingEggs[1].readyAt - t0
	assertTrue(waitSec > 0 and waitSec < 30, "Attente oeuf 2 < 30s (" .. tostring(waitSec) .. "s)")

	-- Eclosion oeuf 2 a t0 + 8s
	local t1 = t0 + waitSec
	local h2 = HatchFusionService.hatchEgg(plr, profile, profile.pendingEggs[1].eggInstanceId, "qa1_h2", {
		now = t1,
		effectiveWeather = "clear",
		rngFunc = constRng,
	})
	assertTrue(h2.ok, "Eclosion starter 2 reussie: " .. tostring(h2.code))
	assertEq(h2.data.creature.speciesId, "braison", "2e creature = braison")
	assertEq(h2.data.creature.slotIndex, 2, "Auto-placee sur slot 2")
	assertEq(profile.tutorial.step, 2, "Tutoriel passe a step=2 (Labo)")

	-- Previsualisation 1re fusion Pinflamme garantie 100 %
	local idA = h1.data.creature.id
	local idB = h2.data.creature.id
	local prevResp = HatchFusionService.previewFusion(plr, profile, idA, idB, nil, {
		effectiveWeather = "clear",
		plotArcActive = false,
	})
	assertTrue(prevResp.ok and prevResp.data and prevResp.data.preview, "Preview fusion valide")
	assertTrue(prevResp.data.preview.isFirstFusionGuaranteed == true, "1re fusion marquee garantie")
	assertEq(#prevResp.data.preview.speciesOutcomes, 1, "1 seul resultat garanti (100 %)")
	assertEq(prevResp.data.preview.speciesOutcomes[1].speciesId, "pinflamme", "Resultat = pinflamme")
	assertEq(prevResp.data.preview.speciesOutcomes[1].weightBps, 10000, "Probabilite = 10000 bps (100 %)")

	-- Execution 1re fusion meme avec RNG defavorable (0.9999)
	local fuseResp = HatchFusionService.fuseCreatures(plr, profile, idA, idB, nil, true, "qa1_f1", {
		now = t1 + 5,
		effectiveWeather = "clear",
		plotArcActive = false,
		rngFunc = function()
			return 0.9999
		end,
	})
	assertTrue(fuseResp.ok, "1re fusion reussie: " .. tostring(fuseResp.code))
	assertEq(fuseResp.data.creature.speciesId, "pinflamme", "Descendant garanti = pinflamme")
	assertTrue(profile.tutorial.firstFusionDone == true, "firstFusionDone=true")
	assertEq(profile.tutorial.step, 3, "Tutoriel passe en libre (step=3)")
	assertTrue(profile.codex.discoveredRecipes.rec_pinflamme == true, "Recette rec_pinflamme enregistree")
	assertTrue(profile.codex.clues.clue_arc_electric == true, "Prochaine piste clue_arc_electric visible")
	assertTrue(profile.codex.clues.clue_blizzard_frozen == true, "Prochaine piste clue_blizzard_frozen visible")

	local stranded = SaveService.createDefaultProfile(t0)
	stranded.tutorial.step = 3
	stranded.pendingEggs = {}
	stranded.coins = "0"
	local recovery = Guidance.compute({ profile = stranded, coinsPerSec = "0", serverTime = t0 })
	assertEq(recovery.actionType, "buy_egg", "Terrain vide sans pièces : proposer l'œuf gratuit")
	assertEq(recovery.actionPayload.eggId, "egg_meadow", "Œuf de secours de la Clairière")

	return string.format("2 oeufs -> Pinflamme 100%% garanti, revenu=%s/s, pistes debloquees", BigInt.toString(inc1))
end

-- ============================================================================
-- PARCOURS 2 : Fusion interrompue, double appui ou favori
-- ============================================================================

local function test2_FusionGuardsAndRollback(): string
	local t0 = 1_800_001_000
	local plr = registerMockPlayer(makeMockPlayer(-990002, "QA_FusionGuards"))
	local profile = SaveService.createDefaultProfile(t0)
	profile.pendingEggs = {}
	profile.tutorial.firstFusionDone = true
	profile.tutorial.step = 3
	profile.creatures = {
		{
			id = "qa2_a",
			speciesId = "brindille",
			mutations = { "Golden" },
			size = "Normal",
			generation = 1,
			parentIds = {},
			parentSpecies = {},
			locked = true, -- favori verrouille !
			slotIndex = 1,
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		},
		{
			id = "qa2_b",
			speciesId = "braison",
			mutations = {},
			size = "Normal",
			generation = 1,
			parentIds = {},
			parentSpecies = {},
			locked = false,
			slotIndex = 2,
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		},
	}

	-- 2.1 Parents identiques refuses
	local sameResp = HatchFusionService.fuseCreatures(plr, profile, "qa2_b", "qa2_b", nil, true, "qa2_same", { now = t0 })
	assertTrue(not sameResp.ok and sameResp.code == "ERR_SAME_PARENT", "Parents identiques refuses")

	-- 2.2 Favori verrouille refuse (preview + fuse)
	local prevLock = HatchFusionService.previewFusion(plr, profile, "qa2_a", "qa2_b", nil, {})
	assertEq(prevLock.code, "ERR_PARENT_LOCKED", "Preview signale ERR_PARENT_LOCKED")
	assertEq(prevLock.data.canFuse, false, "Preview canFuse=false")

	local fuseLock = HatchFusionService.fuseCreatures(plr, profile, "qa2_a", "qa2_b", nil, true, "qa2_lock", { now = t0 })
	assertTrue(not fuseLock.ok and fuseLock.code == "ERR_PARENT_LOCKED", "Fusion avec favori refusee")
	assertEq(#profile.creatures, 2, "0 parent perdu apres refus favori")

	-- 2.3 Deverrouillage + confirmation=false refusee
	profile.creatures[1].locked = false
	local noConf = HatchFusionService.fuseCreatures(plr, profile, "qa2_a", "qa2_b", nil, false, "qa2_noconf", { now = t0 })
	assertTrue(not noConf.ok and noConf.code == "ERR_CONFIRMATION_REQUIRED", "Confirmation requise")

	-- 2.4 Erreur interne simulee -> rollback complet (0 parent perdu, 0 descendant)
	local errResp = HatchFusionService.fuseCreatures(plr, profile, "qa2_a", "qa2_b", nil, true, "qa2_crash", {
		now = t0,
		rngFunc = function()
			error("SIMULATED_FUSION_CRASH")
		end,
	})
	assertTrue(not errResp.ok and errResp.code == "ERR_INTERNAL_ROLLBACK", "Rollback declenche sur erreur interne")
	assertEq(#profile.creatures, 2, "Rollback: 2 parents toujours presents")
	assertEq(profile.creatures[1].id, "qa2_a", "Rollback: parent A intact")
	assertEq(profile.creatures[2].id, "qa2_b", "Rollback: parent B intact")

	-- 2.5 Fusion reussie puis double appui (meme requestId rejoue) -> 0 duplication !
	local f1 = HatchFusionService.fuseCreatures(plr, profile, "qa2_a", "qa2_b", nil, true, "qa2_dup_req", {
		now = t0,
		rngFunc = function()
			return 0.1
		end,
	})
	assertTrue(f1.ok, "Fusion nominale reussie")
	assertEq(#profile.creatures, 1, "2 parents consommes -> 1 descendant")
	local childId = f1.data.creature.id

	local f2 = HatchFusionService.fuseCreatures(plr, profile, "qa2_a", "qa2_b", nil, true, "qa2_dup_req", {
		now = t0,
		rngFunc = function()
			return 0.1
		end,
	})
	assertTrue(f2.ok, "Rejeu requestId retourne la reponse mise en cache")
	assertEq(f2.data.creature.id, childId, "Meme creatureId retourne (pas de nouvelle creature)")
	assertEq(#profile.creatures, 1, "0 descendant duplique apres rejeu requestId")

	return "Favori bloque, meme parent refuse, rollback intact, rejeu requestId 0 duplication"
end

-- ============================================================================
-- PARCOURS 3 : Terrain plein (4/4 occupes -> eclosion en inventaire sans perte)
-- ============================================================================

local function test3_PlotFullInventory(): string
	local t0 = 1_800_002_000
	local plr = registerMockPlayer(makeMockPlayer(-990003, "QA_PlotFull"))
	local profile = SaveService.createDefaultProfile(t0)
	profile.upgrades.plotSlots = 4
	profile.creatures = {}
	for slot = 1, 4 do
		table.insert(profile.creatures, {
			id = "qa3_c" .. tostring(slot),
			speciesId = "brindille",
			mutations = {},
			size = "Normal",
			generation = 1,
			parentIds = {},
			parentSpecies = {},
			locked = false,
			slotIndex = slot,
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		})
	end
	profile.pendingEggs = {
		{
			eggInstanceId = "qa3_egg",
			eggId = "egg_storm",
			slotIndex = 3,
			readyAt = t0,
			guaranteedSpecies = "voltine",
			arcChargedSnapshot = false,
		},
	}

	local h = HatchFusionService.hatchEgg(plr, profile, "qa3_egg", "qa3_hatch_full", {
		now = t0,
		effectiveWeather = "clear",
		rngFunc = function()
			return 0.5
		end,
	})
	assertTrue(h.ok, "Eclosion reussie meme terrain plein")
	assertEq(h.code, "INVENTORY_PLOT_FULL", "Code retour INVENTORY_PLOT_FULL")
	assertEq(h.data.placementStatus, "INVENTORY_PLOT_FULL", "placementStatus = INVENTORY_PLOT_FULL")
	assertEq(h.data.creature.slotIndex, nil, "Nouvelle creature placee explicitement en inventaire (slotIndex=nil)")
	assertEq(#profile.creatures, 5, "Aucune creature perdue (4 sur terrain + 1 en inventaire)")

	return "4/4 occupes -> 5e creature en inventaire (INVENTORY_PLOT_FULL), 0 perte"
end

-- ============================================================================
-- PARCOURS 4 : Orage avec et sans conducteurs (geometrie + 5%/15%/50% + persistance)
-- ============================================================================

local function test4_StormAndConductiveArc(): string
	local t0 = 1_800_003_000
	local plr = registerMockPlayer(makeMockPlayer(-990004, "QA_ArcTest"))
	local profile = SaveService.createDefaultProfile(t0)
	profile.creatures = {
		{
			id = "qa4_cond1",
			speciesId = "voltine", -- isConductive = true
			mutations = {},
			size = "Normal",
			generation = 1,
			parentIds = {},
			parentSpecies = {},
			locked = false,
			slotIndex = 1, -- (-7, 0, 7)
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		},
		{
			id = "qa4_cond2",
			speciesId = "ferroc", -- isConductive = true
			mutations = {},
			size = "Normal",
			generation = 1,
			parentIds = {},
			parentSpecies = {},
			locked = false,
			slotIndex = 2, -- (7, 0, 7) -> distance = 14 studs, mid = (0,0,7), dist inc1 = 7 <= 12
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		},
	}
	profile.pendingEggs = {
		{
			eggInstanceId = "qa4_egg",
			eggId = "egg_meadow",
			slotIndex = 3,
			readyAt = t0 + 10,
			guaranteedSpecies = nil,
			arcChargedSnapshot = false,
		},
	}

	local plotIdx = PlotService.assignPlot(plr, profile, "clear")
	assertTrue(plotIdx ~= nil, "Terrain assigne pour test arc")
	local pIdx = plotIdx :: number

	-- 4.1 Sous Calme : aucun arc -> Electric = 5 % (500 bps)
	local arcClear = PlotService.recomputeConductiveArc(pIdx, profile, "clear")
	assertEq(arcClear.active, false, "Arc inactif sous clear")
	assertEq(arcClear.bonusElectricPct, 0, "Bonus arc = 0 sous clear")
	local probClear = Genetics.computeHatchProbabilities("egg_meadow", {
		weather = "clear",
		arcCharged = false,
		incubatorLevel = 1,
	})
	local elecClear = 0
	for _, m in ipairs(probClear.mutations) do
		if m.mutationId == "Electric" then
			elecClear = m.weightBps
		end
	end
	assertEq(elecClear, 500, "Electric sous clear = 5% (500 bps)")

	-- 4.2 Sous Orage SANS 2 conducteurs (retirer cond2 en inventaire) -> Electric = 15 % (1500 bps)
	profile.creatures[2].slotIndex = nil
	local arcOneCond = PlotService.recomputeConductiveArc(pIdx, profile, "storm")
	assertEq(arcOneCond.active, false, "Arc inactif avec 1 seul conducteur sous storm")
	local probStormNoArc = Genetics.computeHatchProbabilities("egg_meadow", {
		weather = "storm",
		arcCharged = false,
		incubatorLevel = 1,
	})
	local elecStormNoArc = 0
	for _, m in ipairs(probStormNoArc.mutations) do
		if m.mutationId == "Electric" then
			elecStormNoArc = m.weightBps
		end
	end
	assertEq(elecStormNoArc, 1500, "Electric sous storm sans arc = 15% (1500 bps)")

	-- 4.3 Sous Orage AVEC 2 conducteurs a 14 studs autour de l’oeuf -> Electric = 50 % (5000 bps) + persistance
	profile.creatures[2].slotIndex = 2
	local arcStorm = PlotService.recomputeConductiveArc(pIdx, profile, "storm")
	assertEq(arcStorm.active, true, "Arc ACTIF avec 2 conducteurs a 14 studs sous storm")
	assertEq(arcStorm.incubatorInZone, true, "Socle 3 dans la zone")
	assertEq(arcStorm.bonusElectricPct, 35, "Bonus arc = +35 %")
	assertEq(PlotService.isIncubatorArcCharged(pIdx, 3), true, "Œuf sur le socle 3 == true")
	assertEq(profile.pendingEggs[1].arcChargedSnapshot, true, "arcChargedSnapshot persiste sur l'oeuf")

	local probStormArc = Genetics.computeHatchProbabilities("egg_meadow", {
		weather = "storm",
		arcCharged = true,
		incubatorLevel = 1,
	})
	local elecStormArc = 0
	for _, m in ipairs(probStormArc.mutations) do
		if m.mutationId == "Electric" then
			elecStormArc = m.weightBps
		end
	end
	assertEq(elecStormArc, 5000, "Electric sous storm + arc = 50% (5000 bps)")

	-- 4.4 Retour au calme : arc coupe mais arcChargedSnapshot reste true sur l'oeuf !
	local arcBackClear = PlotService.recomputeConductiveArc(pIdx, profile, "clear")
	assertEq(arcBackClear.active, false, "Arc desactive au retour au calme")
	assertEq(profile.pendingEggs[1].arcChargedSnapshot, true, "arcChargedSnapshot conserve apres fin d'orage")

	-- 4.5 Regle anti-regression en fusion : 1 parent Electric (35%) sous storm+arc (50%) -> max = 50%
	profile.creatures[1].mutations = { "Electric" }
	local fPrev = Genetics.computeFusionPreview(profile.creatures[1], profile.creatures[2], {
		weather = "storm",
		arcCharged = true,
		plotArcActive = true,
		incubatorLevel = 1,
	})
	local elecFusion = 0
	for _, mo in ipairs(fPrev.mutationOutcomes) do
		if mo.mutationId == "Electric" then
			elecFusion = mo.weightBps
		end
	end
	assertEq(elecFusion, 5000, "Anti-regression fusion: max(35%, 50%) == 50% (5000 bps)")

	PlotService.releasePlot(plr)
	return "clear=5%, storm=15%, storm+arc=50% (14 studs), persistance snapshot OK"
end

-- ============================================================================
-- PARCOURS 5 : 5 mutations cumulees + Titanic + attachments + Hitbox + deplacement
-- ============================================================================

local function test5_FiveMutationsAndTitanic(): string
	local t0 = 1_800_004_000
	local tempFolder = makeTempFolder()
	local allMuts = { "Golden", "Frozen", "Electric", "Galaxy", "Void" }

	for i, expected in ipairs({"5","6","10","16","40"}) do
		local income = Genetics.computeCreatureIncomePerSec({
			speciesId = "brindille", size = "Normal", generation = 1, mutations = {allMuts[i]},
		}, nil, nil)
		assertEq(BigInt.toString(income), expected, "Revenu de Brindille avec " .. allMuts[i])
	end

	local crData = {
		id = "qa5_titan",
		speciesId = "astralys",
		mutations = allMuts,
		size = "Titanic",
		generation = 4,
		parentIds = { "p1", "p2" },
		parentSpecies = { "sylvamp", "vapeurix" },
		locked = false,
		slotIndex = 1,
		hatchedAt = t0,
		originWeather = "boreal",
		arcCharged = true,
		coinsPerSec = "1250000",
		ownerUserId = -990005,
		reducedMotion = false,
	}

	local model = CreatureVisuals.createCreatureModel(crData)
	model.Parent = tempFolder

	-- 5.1 Verifier les 5 attachments contractuels
	local requiredAtts = {
		"RootAttachment",
		"BodyAttachment",
		"HeadAttachment",
		"HornLeftAttachment",
		"HornRightAttachment",
	}
	for _, attName in ipairs(requiredAtts) do
		local found = model:FindFirstChild(attName, true)
		assertTrue(found ~= nil and found:IsA("Attachment"), "Attachment manquant: " .. attName)
	end

	-- 5.2 Verifier Hitbox selectionnable + ClickDetector
	local hitbox = model:FindFirstChild("Hitbox")
	assertTrue(hitbox ~= nil and hitbox:IsA("BasePart"), "Hitbox manquante")
	local hb = hitbox :: BasePart
	assertEq(hb.CanQuery, true, "Hitbox.CanQuery == true")
	local cd = hb:FindFirstChildOfClass("ClickDetector")
	assertTrue(cd ~= nil, "ClickDetector manquant sur Hitbox")

	-- 5.3 Verifier empreinte Titanic <= 6.5 studs (Hitbox X/Z)
	assertTrue(hb.Size.X <= 6.5 and hb.Size.Z <= 6.5,
		string.format("Empreinte Titanic depasse 6.5 studs (X=%.2f, Z=%.2f)", hb.Size.X, hb.Size.Z))

	-- 5.4 Verifier PreserveFace intact (yeux visibles)
	local preserveCount = 0
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc:GetAttribute("PreserveFace") == true then
			preserveCount += 1
			assertTrue(desc.Transparency < 1, "Part PreserveFace invisible: " .. desc.Name)
		end
	end
	assertTrue(preserveCount >= 4, "PreserveFace present (>= 4 parts yeux/reflets)")

	-- 5.5 Verifier budget particules <= 18/s normal et == 0 en reducedMotion
	local rateNormal = countParticleRates(model)
	assertTrue(rateNormal <= 18, string.format("Budget particules normal <= 18/s (obtenu %.1f/s)", rateNormal))

	CreatureVisuals.applyMutationsVisual(model, allMuts, true)
	local rateReduced, activeReduced = countParticleRates(model)
	assertTrue(rateReduced == 0 and activeReduced == 0,
		string.format("reducedMotion=true doit couper 100%% des particules (obtenu %.1f/s sur %d emetteurs)", rateReduced, activeReduced))

	-- 5.6 Deplacement de slot fonctionnel sur terrain joueur
	local plr = registerMockPlayer(makeMockPlayer(-990005, "QA_TitanMove"))
	local profile = SaveService.createDefaultProfile(t0)
	profile.creatures = { crData }
	local plotIdx = PlotService.assignPlot(plr, profile, "clear")
	assertTrue(plotIdx ~= nil, "Terrain assigne pour test deplacement")
	local moveResp = PlotService.moveCreatureSlot(plr, profile, "qa5_titan", 3, "clear")
	assertTrue(moveResp.ok, "Deplacement slot 1 -> 3 reussi: " .. tostring(moveResp.code))
	assertEq(profile.creatures[1].slotIndex, 3, "slotIndex mis a jour a 3")

	PlotService.releasePlot(plr)
	model:Destroy()
	return string.format("5 attachments, Hitbox=%.2fx%.2f<=6.5, PreserveFace=%d, particules=%.0f/s (0 en reduced), slot 1->3 OK",
		hb.Size.X, hb.Size.Z, preserveCount, rateNormal)
end

-- ============================================================================
-- PARCOURS 6 : Deux joueurs (lecture seule voisin OK, modification refusee ERR_NOT_OWNER)
-- ============================================================================

local function test6_MultiplayerOwnership(): string
	local t0 = 1_800_005_000
	local userA = registerMockPlayer(makeMockPlayer(-990006, "QA_PlayerA"))
	local userB = registerMockPlayer(makeMockPlayer(-990007, "QA_PlayerB"))

	local profA = SaveService.createDefaultProfile(t0)
	profA.creatures = {
		{
			id = "qa6_crA",
			speciesId = "brindille",
			mutations = {},
			size = "Normal",
			generation = 1,
			parentIds = {},
			parentSpecies = {},
			locked = false,
			slotIndex = 1,
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		},
	}

	local profB = SaveService.createDefaultProfile(t0)
	profB.creatures = {
		{
			id = "qa6_crB",
			speciesId = "pinflamme",
			mutations = { "Golden" },
			size = "Titanic",
			generation = 2,
			parentIds = { "p1", "p2" },
			parentSpecies = { "brindille", "braison" },
			locked = false,
			slotIndex = 2,
			hatchedAt = t0,
			originWeather = "clear",
			arcCharged = false,
		},
	}
	profB.codex.lineageLog["qa6_crB"] = {
		speciesId = "pinflamme",
		parentSpecies = { "brindille", "braison" },
		parentIds = { "p1", "p2" },
		mutations = { "Golden" },
		size = "Titanic",
		generation = 2,
		createdAt = t0,
	}

	local plotA = PlotService.assignPlot(userA, profA, "clear")
	local plotB = PlotService.assignPlot(userB, profB, "clear")
	assertTrue(plotA ~= nil and plotB ~= nil and plotA ~= plotB, "2 terrains distincts assignes")

	local lookup = function(uid: number)
		if uid == userA.UserId then
			return profA
		elseif uid == userB.UserId then
			return profB
		end
		return nil
	end

	-- 6.1 Inspection voisin autorisee en lecture seule
	local insp = PlotService.inspectNeighborPlot(userA, userB.UserId, lookup, "clear", t0)
	assertTrue(insp.ok and insp.data, "Inspection voisin autorisee")
	assertEq(insp.data.readOnly, true, "Inspection marquee readOnly=true")
	assertEq(insp.data.plotIndex, plotB, "plotIndex voisin exact")
	assertEq(#insp.data.placedCreatures, 1, "1 creature placee visible chez voisin")
	assertEq(insp.data.placedCreatures[1].speciesId, "pinflamme", "Espece voisin exacte")
	assertEq(#insp.data.recentLineages, 1, "Lignee voisin lisible")

	-- 6.2 Toute tentative de modification/deplacement/placement sur le terrain voisin refusee (ERR_NOT_OWNER)
	local badPlace = PlotService.placeCreature(userA, profA, "qa6_crA", 1, "clear", plotB)
	assertTrue(not badPlace.ok and badPlace.code == "ERR_NOT_OWNER", "placeCreature sur terrain voisin -> ERR_NOT_OWNER")

	local badMove = PlotService.moveCreatureSlot(userA, profA, "qa6_crA", 2, "clear", plotB)
	assertTrue(not badMove.ok and badMove.code == "ERR_NOT_OWNER", "moveCreatureSlot sur terrain voisin -> ERR_NOT_OWNER")

	-- Tentative de manipuler la creature du voisin depuis son propre profil
	local badSteal = PlotService.placeCreature(userA, profA, "qa6_crB", 2, "clear")
	assertTrue(not badSteal.ok and badSteal.code == "ERR_CREATURE_NOT_FOUND", "Creature voisin inaccessible")
	assertEq(profB.creatures[1].slotIndex, 2, "Terrain voisin intact (slot=2)")

	PlotService.releasePlot(userA)
	PlotService.releasePlot(userB)
	return string.format("Plot %d & Plot %d isoles, inspection readOnly OK, modifications voisin -> ERR_NOT_OWNER", plotA :: number, plotB :: number)
end

-- ============================================================================
-- PARCOURS 7 : Reconnexion, migration idempotente v0->v2 et gain hors ligne (4h @ 50% unique)
-- ============================================================================

local function test7_MigrationAndOfflineReward(): string
	local t0 = 1_800_010_000
	local plr = registerMockPlayer(makeMockPlayer(-990008, "QA_Offline"))

	-- 7.1 Migration idempotente v0 -> v1
	local rawV0 = {
		money = "0000500",
		unlockedSlots = 6,
		monsters = {
			{
				id = "v0_1",
				speciesId = "pinflamme",
				mutations = { "Electric", "Golden", "Electric" }, -- desordre + doublon
				size = "Normal",
				generation = 2,
				slotIndex = 1,
			},
			{
				id = "v0_1", -- collision ID + slot !
				speciesId = "voltine",
				mutations = {},
				size = "Normal",
				generation = 1,
				slotIndex = 1,
			},
		},
		speciesSeen = { brindille = true, braison = true },
		lastSeenAt = t0 - 18000, -- 5h avant
	}

	local m1 = SaveService.migrateProfile(rawV0, t0)
	local m2 = SaveService.migrateProfile(m1, t0)
	assertEq(m1.schemaVersion, 2, "schemaVersion == 2")
	assertEq(m1.coins, "500", "Coins v0 canoniques")
	assertEq(m1.upgrades.plotSlots, 6, "unlockedSlots migre en plotSlots=6")
	assertEq(#m1.creatures, 2, "2 creatures conservees")
	assertEq(#m1.creatures[1].mutations, 2, "Doublon mutation supprime")
	assertEq(m1.creatures[1].mutations[1], "Golden", "Ordre canonique Golden avant Electric")
	assertEq(m1.creatures[1].mutations[2], "Electric", "Ordre canonique Electric")
	assertEq(m1.creatures[2].slotIndex, nil, "Collision slot resolue sans perdre la creature")
	assertTrue(deepEqual(m1, m2), "Migration strictement idempotente: migrate(migrate(v0)) == migrate(v0)")

	-- 7.2 Protection saveBlocked + sauvegarde & rechargement
	assertEq(SaveService.isSaveBlocked(plr.UserId), false, "saveBlocked=false par defaut")
	local savedOk = SaveService.saveProfile(plr, m1, false)
	assertTrue(savedOk, "Sauvegarde reussie (Studio memory ou DataStore)")
	local reloaded, wasBlocked = SaveService.loadProfile(plr)
	assertEq(wasBlocked, false, "Rechargement sain (saveBlocked=false)")
	assertEq(reloaded.coins, "500", "Coins conserves apres reload")
	assertEq(#reloaded.creatures, 2, "Creatures conservees apres reload")

	-- 7.3 Simulation absence 5h (18000s) -> plafonne exactement a 4h (14400s) @ 50% -> credite 1 SEULE FOIS
	reloaded.lastSeenAt = t0 - 18000
	reloaded.offlineClaimedAt = t0 - 18000
	local expectedPerSec = Genetics.computeTotalPlotIncomePerSec(reloaded, {
		plotArcActive = false,
		effectiveWeather = "clear",
	})
	assertTrue(BigInt.gt(expectedPerSec, BigInt.zero()), "Revenu actif > 0 avant calcul hors ligne")
	local expectedReward = BigInt.mulDivFloor(BigInt.mulSmall(expectedPerSec, 14400), 1, 2)

	local summary1 = SaveService.computeAndApplyOfflineReward(reloaded, t0)
	assertTrue(summary1 ~= nil, "Gain hors ligne credite au 1er appel")
	local s1 = summary1 :: SaveService.OfflineRewardSummary
	assertEq(s1.cappedSeconds, 14400, "Plafonne exactement a 14400s (4h)")
	assertEq(s1.coinsAwarded, BigInt.toString(expectedReward), "Montant exact = 4h @ 50%")

	local coinsAfter1 = reloaded.coins
	local summary2 = SaveService.computeAndApplyOfflineReward(reloaded, t0)
	assertEq(summary2, nil, "2e tentative immediate = nil (0 credite)")
	assertEq(reloaded.coins, coinsAfter1, "Solde inchange apres 2e tentative (anti-double-credit)")

	return string.format("v0->v2 idempotent, 5h->4h@50%%=+%s, 2e tentative=0", s1.coinsAwarded)
end

-- ============================================================================
-- PARCOURS 8 : Profil au-dela de Dc jusqu'a Vg et 1e66+
-- ============================================================================

local function test8_BeyondDcToVgAnd1e66(): string
	local t0 = 1_800_020_000
	local plr = registerMockPlayer(makeMockPlayer(-990009, "QA_PostVg"))

	-- 8.1 Arithmetique exacte BigInt (10^63 - 1) + 1 == 10^63 et transitions
	local n63m1 = BigInt.fromString(string.rep("9", 63))
	local n63 = BigInt.add(n63m1, BigInt.fromNumber(1))
	assertEq(BigInt.toString(n63), "1" .. string.rep("0", 63), "(10^63 - 1) + 1 == 10^63")
	assertEq(BigInt.formatCompactFloor(n63m1), "999 Nod", "10^63-1 -> 999 Nod")
	assertEq(BigInt.formatCompactFloor(n63), "1 Vg", "10^63 -> 1 Vg")

	-- Transitions 999->1 K, 999 No->1 Dc, 999 Dc->1 Ud, 999 Vg->1e66
	assertEq(BigInt.formatCompactFloor(BigInt.fromNumber(999)), "999", "999")
	assertEq(BigInt.formatCompactFloor(BigInt.add(BigInt.fromNumber(999), BigInt.fromNumber(1))), "1 K", "999+1 -> 1 K")

	local no999 = BigInt.fromString("999" .. string.rep("0", 30))
	local no1 = BigInt.fromString("1" .. string.rep("0", 30))
	assertEq(BigInt.formatCompactFloor(no999), "999 No", "999 No")
	assertEq(BigInt.formatCompactFloor(BigInt.add(no999, no1)), "1 Dc", "999 No + 1 No -> 1 Dc")

	local dc999 = BigInt.fromString("999" .. string.rep("0", 33))
	local dc1 = BigInt.fromString("1" .. string.rep("0", 33))
	assertEq(BigInt.formatCompactFloor(dc999), "999 Dc", "999 Dc")
	assertEq(BigInt.formatCompactFloor(BigInt.add(dc999, dc1)), "1 Ud", "999 Dc + 1 Dc -> 1 Ud")

	local vg999 = BigInt.fromString("999" .. string.rep("0", 63))
	local vg1 = BigInt.fromString("1" .. string.rep("0", 63))
	assertEq(BigInt.formatCompactFloor(vg999), "999 Vg", "999 Vg")
	assertEq(BigInt.formatCompactFloor(BigInt.add(vg999, vg1)), "1e66", "999 Vg + 1 Vg -> 1e66")

	-- Rejet invalide
	local badParse = BigInt.tryParse("-100")
	assertEq(badParse, nil, "Montant negatif rejete")
	local badNaN = BigInt.tryParse("NaN")
	assertEq(badNaN, nil, "NaN rejete")

	-- 8.2 Achat exact vs -1 piece a 1 Dc (dualMutationZone)
	local profile = SaveService.createDefaultProfile(t0)
	profile.coins = BigInt.toString(BigInt.sub(dc1, BigInt.fromNumber(1))) -- 1 Dc - 1 piece
	local failBuy = EconomyService.buyUpgrade(plr.UserId, profile, "dualMutationZone", "qa8_dmz_fail")
	assertTrue(not failBuy.ok and failBuy.code == "ERR_INSUFFICIENT_COINS", "Achat a 1 Dc - 1 piece refuse")

	profile.coins = BigInt.toString(dc1) -- exactement 1 Dc
	local okBuy1 = EconomyService.buyUpgrade(plr.UserId, profile, "dualMutationZone", "qa8_dmz_ok")
	assertTrue(okBuy1.ok, "Achat exact dualMutationZone (1 Dc) accepte")
	assertEq(profile.coins, "0", "Solde restant exact = 0")
	assertEq(profile.upgrades.dualMutationZone, true, "dualMutationZone == true")

	-- 8.3 Achat des 2 autres technologies post-Dc (traitStabilizer 100 Dc, dualClimateIncubator 1 Td) + tiers
	profile.coins = "1" .. string.rep("0", 68) -- 1e68
	local okBuy2 = EconomyService.buyUpgrade(plr.UserId, profile, "traitStabilizer", "qa8_ts_ok")
	assertTrue(okBuy2.ok and profile.upgrades.traitStabilizer == true and profile.upgrades.stabilizerTier == 1, "traitStabilizer debloque")

	local okBuy3 = EconomyService.buyUpgrade(plr.UserId, profile, "dualClimateIncubator", "qa8_dci_ok")
	assertTrue(okBuy3.ok and profile.upgrades.dualClimateIncubator == true, "dualClimateIncubator debloque")

	-- Monter stabilizerTier -> 6 et resonanceLevel -> 50
	for tier = 2, 6 do
		local r = EconomyService.buyUpgrade(plr.UserId, profile, "stabilizerTier", "qa8_st_" .. tostring(tier))
		assertTrue(r.ok, "stabilizerTier " .. tostring(tier) .. " achete")
	end
	for lvl = 1, 50 do
		local r = EconomyService.buyUpgrade(plr.UserId, profile, "resonanceLevel", "qa8_res_" .. tostring(lvl))
		assertTrue(r.ok, "resonanceLevel " .. tostring(lvl) .. " achete")
	end

	-- 8.4 Revenus coherents au-dela de Vg + test previewFusion late-game (detecte overflow 2^53)
	profile.creatures = {
		{
			id = "qa8_ast1",
			speciesId = "astralys",
			mutations = { "Golden", "Frozen", "Electric", "Galaxy", "Void" },
			size = "Titanic",
			generation = 50,
			parentIds = { "s1", "v1" },
			parentSpecies = { "sylvamp", "vapeurix" },
			locked = false,
			slotIndex = 1,
			hatchedAt = t0,
			originWeather = "boreal",
			arcCharged = true,
		},
		{
			id = "qa8_pyro1",
			speciesId = "pyrotonnerre",
			mutations = { "Golden", "Frozen", "Electric", "Galaxy", "Void" },
			size = "Titanic",
			generation = 50,
			parentIds = { "p1", "v1" },
			parentSpecies = { "pinflamme", "voltine" },
			locked = false,
			slotIndex = 2,
			hatchedAt = t0,
			originWeather = "boreal",
			arcCharged = true,
		},
	}
	local incomeEndgame = EconomyService.computeTotalIncomePerSec(profile, true, "boreal")
	assertTrue(BigInt.gt(incomeEndgame, BigInt.fromString("1" .. string.rep("0", 54))),
		"Revenu endgame massif coherent (" .. BigInt.formatCompactFloor(incomeEndgame) .. "/s)")

	-- Verifier que previewFusion ne crash pas en post-Dc Tier 6 (bug critique audite par Agent F !)
	local latePreview = HatchFusionService.previewFusion(plr, profile, "qa8_ast1", "qa8_pyro1", "Void", {
		effectiveWeather = "boreal",
		plotArcActive = true,
	})
	assertTrue(latePreview.ok and latePreview.data and latePreview.data.preview ~= nil,
		"previewFusion post-Dc Tier 6 doit reussir sans overflow 2^53")

	-- 8.5 Serialisation / deserialisation au-dela de Vg (1.234567e68) sans perte d'un seul chiffre
	local hugeExact = "123456789012345678901234567890123456789012345678901234567890123456789"
	profile.coins = hugeExact
	profile.totalEarned = hugeExact
	local migratedHuge = SaveService.migrateProfile(profile, t0)
	assertEq(migratedHuge.coins, hugeExact, "Serialisation/migration exacte a 69 chiffres (1e68+) sans perte")

	return string.format("10^63-1+1=1 Vg, 999 Vg->1e66, 3 techs post-Dc OK, revenu=%s/s, 69 chiffres preserves",
		BigInt.formatCompactFloor(incomeEndgame))
end

-- ============================================================================
-- PARCOURS 9 : Performance (4 terrains pleins = 48 creatures) & budget particules / petit ecran
-- ============================================================================

local function test9_PerformanceAndSmallScreen(): string
	local t0 = 1_800_030_000
	local speciesList = GameConfig.SPECIES_ORDER
	local profiles: { any } = {}

	for pIdx = 1, 4 do
		local prof = SaveService.createDefaultProfile(t0)
		prof.upgrades.plotSlots = 12
		prof.upgrades.resonanceLevel = 35
		prof.upgrades.lineageAmpLevel = 15
		prof.upgrades.dualMutationZone = true
		prof.upgrades.traitStabilizer = true
		prof.upgrades.stabilizerTier = 4
		prof.upgrades.dualClimateIncubator = true
		prof.creatures = {}
		for slot = 1, 12 do
			local spId = speciesList[slot]
			table.insert(prof.creatures, {
				id = string.format("qa9_p%d_s%d", pIdx, slot),
				speciesId = spId,
				mutations = if slot % 2 == 0 then { "Golden", "Electric", "Galaxy" } else { "Frozen", "Void" },
				size = if slot % 3 == 0 then "Titanic" else "Normal",
				generation = 10,
				parentIds = {},
				parentSpecies = {},
				locked = false,
				slotIndex = slot,
				hatchedAt = t0,
				originWeather = "boreal",
				arcCharged = true,
			})
			prof.codex.discoveredSpecies[spId] = {
				firstSeenAt = t0,
				count = 1,
				mutationsSeen = { Golden = true, Electric = true },
				sizesSeen = { Normal = true },
				highestGeneration = 10,
			}
		end
		profiles[pIdx] = prof
	end

	-- Mesure sur 20 ticks complets sur 4 terrains pleins (48 creatures)
	local iterations = 20
	local startClock = os.clock()
	for _ = 1, iterations do
		for pIdx = 1, 4 do
			local prof = profiles[pIdx]
			-- Calcul geometrique arc + tick revenus BigInt sur IDs virtuels 101..104 (ne touche pas les vrais terrains 1..4)
			local arcState = PlotService.recomputeConductiveArc(100 + pIdx, prof, "boreal")
			EconomyService.tickIncome(prof, 1, arcState.active == true, "boreal")
		end
	end
	local elapsedMs = (os.clock() - startClock) * 1000
	local avgTickMs = elapsedMs / iterations
	assertTrue(avgTickMs < 25, string.format("Tick serveur 48 creatures trop lent: %.2f ms (>= 25 ms)", avgTickMs))

	-- Verification budget particules <= 18/s et == 0 en reducedMotion
	local tempFolder = makeTempFolder()
	local mdl = CreatureVisuals.createCreatureModel({
		id = "qa9_perf_mdl",
		speciesId = "pyrotonnerre",
		mutations = { "Golden", "Frozen", "Electric", "Galaxy", "Void" },
		size = "Titanic",
		generation = 10,
		reducedMotion = false,
	})
	mdl.Parent = tempFolder
	local rateNormal = countParticleRates(mdl)
	assertTrue(rateNormal <= 18, string.format("Particules 5 mutations = %.1f/s > 18/s", rateNormal))

	CreatureVisuals.applyMutationsVisual(mdl, { "Golden", "Frozen", "Electric", "Galaxy", "Void" }, true)
	local rateReduced = countParticleRates(mdl)
	assertEq(rateReduced, 0, "Particules reducedMotion == 0/s")
	mdl:Destroy()

	print("[ACCEPTANCE CHECKLIST - PETIT ECRAN STUDIO]")
	print("  Verifier dans Roblox Studio (Device Emulator 360x640 Portrait & 640x360 Paysage) :")
	print("  1) TopHUD, ObjectiveBanner et QuickNavBar ne se chevauchent pas.")
	print("  2) Modales Labo, Inventaire/Carnet/Voisins et Boutique restent scrollables sans texte coupe.")
	print("  3) ExactValuePopover (clic solde) et OfflineModal restent entierement dans l'ecran.")

	return string.format("4 terrains / 48 creatures: %.2f ms/tick (< 25 ms), particules=%.0f/s (0 en reduced)", avgTickMs, rateNormal)
end

-- ============================================================================
-- Orchestrateur des 10 parcours
-- ============================================================================

local function testEggBarAndLevels()
	local t=1800010000
	local uid=-990010
	local p=SaveService.createDefaultProfile(t)
	p.coins="1000000"
	p.pendingEggs={}
	for i=1,5 do
		local res=EconomyService.buyEgg(uid,p,"egg_meadow","bar"..i,t)
		assertTrue(res.ok and res.data.egg.quickSlot==i,"Case "..i)
		assertEq(res.data.egg.slotIndex,nil,"Achat sans pose")
	end
	local balance=p.coins
	assertTrue(not EconomyService.buyEgg(uid,p,"egg_meadow","bar6",t).ok and p.coins==balance,"Barre pleine sans débit")
	p=SaveService.migrateProfile(p,t+80)
	local egg=p.pendingEggs[3]
	local id=egg.eggInstanceId
	assertEq(egg.quickSlot,3,"Case conservée")
	assertTrue(not HatchFusionService.hatchEgg({UserId=uid},p,id,"early",{now=t+80}).ok,"Aucune éclosion en barre")
	assertTrue(not EconomyService.placeEgg(p,id,5,t).ok and not EconomyService.placeEgg(p,id,1.5,t).ok,"Socle bloqué ou invalide")
	assertTrue(EconomyService.placeEgg(p,id,4,t+100).ok and egg.readyAt==t+110,"Départ du temps à la pose")
	assertTrue(not EconomyService.placeEgg(p,id,2,t+102).ok and egg.readyAt==t+110,"Pas de déplacement de l’œuf")
	assertTrue(not EconomyService.placeEgg(p,p.pendingEggs[1].eggInstanceId,4,t+101).ok,"Socle réservé")
	p=SaveService.migrateProfile(p,t+105)
	assertEq(p.pendingEggs[3].readyAt,t+110,"Échéance conservée")
	local plr=registerMockPlayer(makeMockPlayer(uid,"QA_Bar"))
	local h=HatchFusionService.hatchEgg(plr,p,id,"barHatch",{now=t+110,effectiveWeather="clear",rngFunc=function() return 0.5 end})
	assertTrue(h.ok and h.data.creature.slotIndex==4,"Éclosion sur le socle choisi")
	assertTrue(not EconomyService.placeEgg(p,p.pendingEggs[1].eggInstanceId,4,t+111).ok,"Monstre protégé")
	local cr=h.data.creature
	local before=Genetics.computeTotalPlotIncomePerSec(p)
	local cost=Genetics.levelCost(cr)
	assertTrue(EconomyService.levelUp(p,cr.id,1).ok,"Achat de niveau")
	assertTrue(not EconomyService.levelUp(p,cr.id,1).ok,"Double clic refusé")
	assertEq(p.coins,BigInt.toString(BigInt.sub(BigInt.fromString(balance),cost)),"Débit unique")
	assertTrue(BigInt.gt(Genetics.computeTotalPlotIncomePerSec(p),before),"Production augmentée")
	assertEq(SaveService.migrateProfile(p,t+111).creatures[1].level,2,"Niveau sauvegardé")
	cr.level=49
	assertTrue(EconomyService.levelUp(p,cr.id,49).ok and cr.level==50,"Niveau 50")
	local final=p.coins
	assertTrue(not EconomyService.levelUp(p,cr.id,50).ok and p.coins==final,"Plafond 50")
	local old=SaveService.migrateProfile({schemaVersion=1,pendingEggs={{eggId="egg_storm",eggInstanceId="legacy",placedInIncubator=1,readyAt=t+21}}},t)
	assertTrue(old.pendingEggs[1].slotIndex~=nil and old.pendingEggs[1].readyAt==t+21,"Migration v1")
	EconomyService.clearPlayerCache(uid)
	return "5 cases, pose, sauvegarde, achat unique et plafond 50"
end

local TESTS = {
	{ num=10,name="Barre d’œufs et niveaux", fn=testEggBarAndLevels },
	{ num = 1, name = "Nouveau joueur (2 oeufs, <30s, Pinflamme 100%, pistes)", fn = test1_NewPlayer },
	{ num = 2, name = "Fusion interrompue, double appui, favori & rollback", fn = test2_FusionGuardsAndRollback },
	{ num = 3, name = "Terrain plein (4/4 -> inventaire sans perte)", fn = test3_PlotFullInventory },
	{ num = 4, name = "Orage avec/sans conducteurs (5%/15%/50% & snapshot)", fn = test4_StormAndConductiveArc },
	{ num = 5, name = "5 mutations cumulees + Titanic + Hitbox + deplacement", fn = test5_FiveMutationsAndTitanic },
	{ num = 6, name = "Deux joueurs (voisin lecture seule vs ERR_NOT_OWNER)", fn = test6_MultiplayerOwnership },
	{ num = 7, name = "Reconnexion, migration v0->v2 & gain hors ligne unique", fn = test7_MigrationAndOfflineReward },
	{ num = 8, name = "Au-dela de Dc jusqu'a Vg et 1e66+ (BigInt & 3 techs)", fn = test8_BeyondDcToVgAnd1e66 },
	{ num = 9, name = "Performance 4 terrains/48 creatures & budget particules", fn = test9_PerformanceAndSmallScreen },
}

print("==============================================================================")
print("[ACCEPTANCE START] MixAMonster — Recette Automatique Studio (10 parcours)")
print("==============================================================================")

local passedCount = 0
for _, t in ipairs(TESTS) do
	local ok, res = pcall(t.fn)
	if ok then
		passedCount += 1
		print(string.format("[ACCEPTANCE PASS] #%d %s — %s", t.num, t.name, tostring(res)))
	else
		warn(string.format("[ACCEPTANCE FAIL] #%d %s — %s", t.num, t.name, tostring(res)))
	end
end

cleanupAllMockPlayers()

print("==============================================================================")
print(string.format("[ACCEPTANCE SUMMARY] %d/%d PASSED", passedCount, #TESTS))
print("==============================================================================")
