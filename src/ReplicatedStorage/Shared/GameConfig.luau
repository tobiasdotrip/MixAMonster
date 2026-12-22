--!strict
-- GameConfig.luau
-- Configuration partagee de MixAMonster, strictement alignee sur
-- docs/EconomyTables.json, docs/ContentTables.json et docs/CONTRACTS.md.

export type SpeciesDef = {
	id: string,
	nameFr: string,
	category: string,
	family: string,
	isConductive: boolean,
	baseCoinsPerSec: string,
	sourceType: string,
	sourceId: string,
	codexOrder: number,
	description: string,
	loreHint: string,
	primaryColorHex: string,
	secondaryColorHex: string,
	accentColorHex: string,
}

export type EggPoolEntry = {
	speciesId: string,
	weightBps: number,
}

export type EggDef = {
	id: string,
	nameFr: string,
	themeFr: string,
	cost: string,
	incubationSeconds: number,
	safetyIncubationSeconds: number?,
	pool: { EggPoolEntry },
	alwaysAvailable: boolean,
	isSafetyFallback: boolean,
}

export type RecipeDef = {
	id: string,
	tier: number,
	parentA: string,
	parentB: string,
	resultSpeciesId: string,
	targetWeightBps: number,
	parentAWeightBps: number,
	parentBWeightBps: number,
	firstFusionGuaranteed: boolean,
	clueId: string,
	hintFr: string,
}

export type MutationDef = {
	id: string,
	nameFr: string,
	colorHex: string,
	icon: string,
	multNum: number,
	multDen: number,
	baseBps: number,
	stormBonusBps: number,
	arcBonusBps: number,
	blizzardBonusBps: number,
	zone2BonusBps: number,
	borealExtraBonusBps: number,
	incubatorTier: string,
	order: number,
}

export type SizeDef = {
	id: string,
	nameFr: string,
	multNum: number,
	multDen: number,
	scale: number,
	baseBps: number,
	hatchSpeedBonusPct: number,
	hatchSpeedCapPct: number,
	arcRangeBonusStuds: number,
	secondaryEffectFr: string,
}

export type WeatherDef = {
	id: string,
	nameFr: string,
	colorHex: string,
	description: string,
	naturalDurationSeconds: number,
	allowsConductiveArc: boolean,
	beaconAvailable: boolean,
	beaconDurationSeconds: number,
	beaconCooldownSeconds: number,
	beaconCost: string?,
	requiresUpgrade: string?,
}

export type ClueDef = {
	id: string,
	titleFr: string,
	textFr: string,
	category: string,
	targetRecipeId: string?,
}

local GameConfig = {}

-- ============================================================================
-- Constantes generales & economie hors ligne / arc conducteur
-- ============================================================================

GameConfig.OFFLINE_RATE_NUM = 1
GameConfig.OFFLINE_RATE_DEN = 2
GameConfig.OFFLINE_CAP_SECONDS = 14400
GameConfig.OFFLINE_MIN_SECONDS = 60

GameConfig.ARC_MAX_DISTANCE = 18
GameConfig.ARC_TITANIC_BONUS = 4
GameConfig.ARC_EGG_RADIUS = 16
GameConfig.ARC_PRE_DUAL_CLIMATE_MULT_NUM = 125
GameConfig.ARC_PRE_DUAL_CLIMATE_MULT_DEN = 100

GameConfig.LINEAGE_LOG_MAX = 200
GameConfig.STARTING_PLOT_SLOTS = 4
GameConfig.MAX_PLOT_SLOTS = 12
GameConfig.EGG_BAR_SIZE = 5
GameConfig.MAX_CREATURE_LEVEL = 50
GameConfig.MAX_PLOTS_IN_WORLD = 4

GameConfig.GENERATION_BONUS = table.freeze({
	perGenerationNum = 10,
	perGenerationDen = 100,
	maxEffectiveGeneration = 50,
})

-- ============================================================================
-- 12 Especes (ordre canonique CONTRACTS.md §3.2, baseCoinsPerSec = EconomyTables.json)
-- ============================================================================

GameConfig.SPECIES_ORDER = table.freeze({
	"brindille",
	"braison",
	"voltine",
	"givreau",
	"ferroc",
	"lumelle",
	"pinflamme",
	"foudroche",
	"vapeurix",
	"sylvamp",
	"pyrotonnerre",
	"astralys",
})

GameConfig.SPECIES = table.freeze({
	brindille = table.freeze({
		id = "brindille",
		nameFr = "Brindille",
		category = "base",
		family = "flora",
		isConductive = false,
		baseCoinsPerSec = "2",
		sourceType = "egg",
		sourceId = "egg_meadow",
		codexOrder = 1,
		description = "Un petit esprit végétal curieux dont la pousse sur la tête frémit dès que des pièces tintent sur le terrain.",
		loreHint = "Éclot dans un Œuf de Clairière. S'entend étonnamment bien avec la chaleur douce d'un Braison.",
		primaryColorHex = "#4FBF67",
		secondaryColorHex = "#A3E65E",
		accentColorHex = "#F2EAD3",
	}),
	braison = table.freeze({
		id = "braison",
		nameFr = "Braison",
		category = "base",
		family = "ember",
		isConductive = false,
		baseCoinsPerSec = "3",
		sourceType = "egg",
		sourceId = "egg_meadow",
		codexOrder = 2,
		description = "Une boule de charbon tiède et joviale qui crépite doucement comme un feu de camp bienveillant.",
		loreHint = "Éclot dans un Œuf de Clairière. Réagit vivement au contact de la flore ou du givre.",
		primaryColorHex = "#E84A2F",
		secondaryColorHex = "#FF8A2B",
		accentColorHex = "#FFD447",
	}),
	voltine = table.freeze({
		id = "voltine",
		nameFr = "Voltine",
		category = "base",
		family = "volt",
		isConductive = true,
		baseCoinsPerSec = "8",
		sourceType = "egg",
		sourceId = "egg_storm",
		codexOrder = 3,
		description = "Un vif lutin de foudre aux antennes en paratonnerre qui adore capter les orages avec un compagnon conducteur.",
		loreHint = "Éclot dans un Œuf d'Orage. Espèce conductrice : placez-en deux près de ton œuf sous un Orage.",
		primaryColorHex = "#FFE14D",
		secondaryColorHex = "#3AD6FF",
		accentColorHex = "#D9843B",
	}),
	givreau = table.freeze({
		id = "givreau",
		nameFr = "Givreau",
		category = "base",
		family = "frost",
		isConductive = false,
		baseCoinsPerSec = "10",
		sourceType = "egg",
		sourceId = "egg_storm",
		codexOrder = 4,
		description = "Une petite créature cristalline paisible qui sème un givre étincelant partout où elle sautille.",
		loreHint = "Éclot dans un Œuf d'Orage. Sa rencontre avec une flamme douce libère des nuages de vapeur.",
		primaryColorHex = "#6FD8FF",
		secondaryColorHex = "#EDF8FF",
		accentColorHex = "#A5F3E8",
	}),
	ferroc = table.freeze({
		id = "ferroc",
		nameFr = "Ferroc",
		category = "base",
		family = "mineral",
		isConductive = true,
		baseCoinsPerSec = "32",
		sourceType = "egg",
		sourceId = "egg_abyss",
		codexOrder = 5,
		description = "Un golem miniature taillé dans du minerai magnétique pur, calme, massif et remarquablement conducteur.",
		loreHint = "Éclot dans un Œuf de Nébuleuse. Espèce conductrice : s'harmonise puissamment avec la foudre.",
		primaryColorHex = "#545B69",
		secondaryColorHex = "#8690A2",
		accentColorHex = "#FF9F38",
	}),
	lumelle = table.freeze({
		id = "lumelle",
		nameFr = "Lumelle",
		category = "base",
		family = "ether",
		isConductive = false,
		baseCoinsPerSec = "40",
		sourceType = "egg",
		sourceId = "egg_abyss",
		codexOrder = 6,
		description = "Un papillon de lune qui veille sur une perle de lumière. Ses ailes étoilées battent au rythme de sa respiration.",
		loreHint = "Éclot dans un Œuf de Nébuleuse. Sa lueur éthérée réveille les essences végétales les plus simples.",
		primaryColorHex = "#A66BFF",
		secondaryColorHex = "#FF8CE0",
		accentColorHex = "#FDE68A",
	}),
	pinflamme = table.freeze({
		id = "pinflamme",
		nameFr = "Pinflamme",
		category = "hybrid_t1",
		family = "flora_ember",
		isConductive = false,
		baseCoinsPerSec = "12",
		sourceType = "recipe",
		sourceId = "rec_pinflamme",
		codexOrder = 7,
		description = "Un petit panda roux qui abrite une flamme entre ses oreilles. Il la protège avec ses pattes quand le vent souffle.",
		loreHint = "Fusion de deux essences de la Clairière : la pousse verte et la braise vive.",
		primaryColorHex = "#8C5E3C",
		secondaryColorHex = "#4FBF67",
		accentColorHex = "#FF8A2B",
	}),
	vapeurix = table.freeze({
		id = "vapeurix",
		nameFr = "Vapeurix",
		category = "hybrid_t1",
		family = "ember_frost",
		isConductive = false,
		baseCoinsPerSec = "36",
		sourceType = "recipe",
		sourceId = "rec_vapeurix",
		codexOrder = 8,
		description = "Un esprit de brume chaude et de cristaux fondants qui flotte au-dessus du sol dans un nuage irisé.",
		loreHint = "Né du contraste entre une flamme de Clairière et un cristal d'Orage.",
		primaryColorHex = "#E84A2F",
		secondaryColorHex = "#6FD8FF",
		accentColorHex = "#EDF8FF",
	}),
	sylvamp = table.freeze({
		id = "sylvamp",
		nameFr = "Sylvamp",
		category = "hybrid_t1",
		family = "flora_ether",
		isConductive = false,
		baseCoinsPerSec = "130",
		sourceType = "recipe",
		sourceId = "rec_sylvamp",
		codexOrder = 9,
		description = "Un arbrisseau bioluminescent dont chaque feuille porte une petite lanterne suspendue.",
		loreHint = "Fusionne la flore de la Clairière avec la lueur éthérée de la Nébuleuse.",
		primaryColorHex = "#4FBF67",
		secondaryColorHex = "#A66BFF",
		accentColorHex = "#FF8CE0",
	}),
	foudroche = table.freeze({
		id = "foudroche",
		nameFr = "Foudroche",
		category = "hybrid_t1",
		family = "volt_mineral",
		isConductive = true,
		baseCoinsPerSec = "110",
		sourceType = "recipe",
		sourceId = "rec_foudroche",
		codexOrder = 10,
		description = "Un colosse de basalte parcouru de veines de plasma qui canalise la foudre avec une stabilité souveraine.",
		loreHint = "L'union des deux espèces conductrices de base : foudre d'Orage et minerai de Nébuleuse.",
		primaryColorHex = "#545B69",
		secondaryColorHex = "#FFE14D",
		accentColorHex = "#3AD6FF",
	}),
	pyrotonnerre = table.freeze({
		id = "pyrotonnerre",
		nameFr = "Pyrotonnerre",
		category = "hybrid_t2",
		family = "flora_ember_volt",
		isConductive = true,
		baseCoinsPerSec = "320",
		sourceType = "recipe",
		sourceId = "rec_pyrotonnerre",
		codexOrder = 11,
		description = "Un phénix sylvestre électrisé né d'un premier hybride et d'un éclair, véritable condensateur vivant.",
		loreHint = "Hybride de palier 2 : combinez votre premier hybride de Clairière avec l'énergie d'Orage.",
		primaryColorHex = "#E84A2F",
		secondaryColorHex = "#FFE14D",
		accentColorHex = "#3AD6FF",
	}),
	astralys = table.freeze({
		id = "astralys",
		nameFr = "Astralys",
		category = "hybrid_t2",
		family = "ether_frost",
		isConductive = false,
		baseCoinsPerSec = "650",
		sourceType = "recipe",
		sourceId = "rec_astralys",
		codexOrder = 12,
		description = "Fleur cosmique née de deux lignées hybrides, dont les pétales reflètent des constellations entières.",
		loreHint = "Hybride suprême de palier 2 : mariez l'arbrisseau-lanterne et l'esprit de vapeur.",
		primaryColorHex = "#A66BFF",
		secondaryColorHex = "#6FD8FF",
		accentColorHex = "#FDE68A",
	}),
}) :: { [string]: SpeciesDef }

-- ============================================================================
-- 3 Oeufs (couts & durees = EconomyTables.json)
-- ============================================================================

GameConfig.EGG_ORDER = table.freeze({
	"egg_meadow",
	"egg_storm",
	"egg_abyss",
})

GameConfig.EGGS = table.freeze({
	egg_meadow = table.freeze({
		id = "egg_meadow",
		nameFr = "Œuf de Clairière",
		themeFr = "Flore / Braise",
		cost = "25",
		incubationSeconds = 10,
		safetyIncubationSeconds = 5,
		alwaysAvailable = true,
		isSafetyFallback = true,
		pool = table.freeze({
			table.freeze({ speciesId = "brindille", weightBps = 5000 }),
			table.freeze({ speciesId = "braison", weightBps = 5000 }),
		}),
	}),
	egg_storm = table.freeze({
		id = "egg_storm",
		nameFr = "Œuf d'Orage",
		themeFr = "Foudre / Givre",
		cost = "250",
		incubationSeconds = 25,
		safetyIncubationSeconds = nil,
		alwaysAvailable = true,
		isSafetyFallback = false,
		pool = table.freeze({
			table.freeze({ speciesId = "voltine", weightBps = 5500 }),
			table.freeze({ speciesId = "givreau", weightBps = 4500 }),
		}),
	}),
	egg_abyss = table.freeze({
		id = "egg_abyss",
		nameFr = "Œuf de Nébuleuse",
		themeFr = "Minéral / Éther",
		cost = "2500",
		incubationSeconds = 45,
		safetyIncubationSeconds = nil,
		alwaysAvailable = true,
		isSafetyFallback = false,
		pool = table.freeze({
			table.freeze({ speciesId = "ferroc", weightBps = 5500 }),
			table.freeze({ speciesId = "lumelle", weightBps = 4500 }),
		}),
	}),
}) :: { [string]: EggDef }

-- ============================================================================
-- 6 Recettes de fusion (commutatives)
-- ============================================================================

GameConfig.RECIPE_ORDER = table.freeze({
	"rec_pinflamme",
	"rec_foudroche",
	"rec_vapeurix",
	"rec_sylvamp",
	"rec_pyrotonnerre",
	"rec_astralys",
})

GameConfig.RECIPES = table.freeze({
	rec_pinflamme = table.freeze({
		id = "rec_pinflamme",
		tier = 1,
		parentA = "brindille",
		parentB = "braison",
		resultSpeciesId = "pinflamme",
		targetWeightBps = 8000,
		parentAWeightBps = 1000,
		parentBWeightBps = 1000,
		firstFusionGuaranteed = true,
		clueId = "clue_rec_pinflamme",
		hintFr = "Deux compagnons de la Clairière — feuille et braise — éveillent une flamme sylvestre.",
	}),
	rec_foudroche = table.freeze({
		id = "rec_foudroche",
		tier = 1,
		parentA = "voltine",
		parentB = "ferroc",
		resultSpeciesId = "foudroche",
		targetWeightBps = 8000,
		parentAWeightBps = 1000,
		parentBWeightBps = 1000,
		firstFusionGuaranteed = false,
		clueId = "clue_rec_foudroche",
		hintFr = "Les deux conducteurs de base unis forment un pilier de foudre minérale.",
	}),
	rec_vapeurix = table.freeze({
		id = "rec_vapeurix",
		tier = 1,
		parentA = "braison",
		parentB = "givreau",
		resultSpeciesId = "vapeurix",
		targetWeightBps = 8000,
		parentAWeightBps = 1000,
		parentBWeightBps = 1000,
		firstFusionGuaranteed = false,
		clueId = "clue_rec_vapeurix",
		hintFr = "Lorsque la braise rencontre le givre, une vapeur irisée prend vie.",
	}),
	rec_sylvamp = table.freeze({
		id = "rec_sylvamp",
		tier = 1,
		parentA = "brindille",
		parentB = "lumelle",
		resultSpeciesId = "sylvamp",
		targetWeightBps = 8000,
		parentAWeightBps = 1000,
		parentBWeightBps = 1000,
		firstFusionGuaranteed = false,
		clueId = "clue_rec_sylvamp",
		hintFr = "Une jeune pousse éclairée par une lanterne de Nébuleuse devient un arbre lumineux.",
	}),
	rec_pyrotonnerre = table.freeze({
		id = "rec_pyrotonnerre",
		tier = 2,
		parentA = "pinflamme",
		parentB = "voltine",
		resultSpeciesId = "pyrotonnerre",
		targetWeightBps = 7500,
		parentAWeightBps = 1250,
		parentBWeightBps = 1250,
		firstFusionGuaranteed = false,
		clueId = "clue_rec_pyrotonnerre",
		hintFr = "Chargez l'hybride Pinflamme avec l'éclair d'une Voltine pour forger un conducteur ardent.",
	}),
	rec_astralys = table.freeze({
		id = "rec_astralys",
		tier = 2,
		parentA = "sylvamp",
		parentB = "vapeurix",
		resultSpeciesId = "astralys",
		targetWeightBps = 7500,
		parentAWeightBps = 1250,
		parentBWeightBps = 1250,
		firstFusionGuaranteed = false,
		clueId = "clue_rec_astralys",
		hintFr = "Unissez deux hybrides majeurs — Sylvamp et Vapeurix — pour faire éclore la fleur astrale.",
	}),
}) :: { [string]: RecipeDef }

function GameConfig.findRecipe(speciesA: string, speciesB: string): RecipeDef?
	if speciesA == speciesB then
		return nil
	end
	for _, recipe in pairs(GameConfig.RECIPES) do
		if (recipe.parentA == speciesA and recipe.parentB == speciesB)
			or (recipe.parentA == speciesB and recipe.parentB == speciesA)
		then
			return recipe
		end
	end
	return nil
end

-- ============================================================================
-- 5 Mutations cumulables
-- ============================================================================

GameConfig.MUTATION_ORDER = table.freeze({
	"Golden",
	"Frozen",
	"Electric",
	"Galaxy",
	"Void",
})

GameConfig.MUTATION_INHERIT_BOTH_BPS = 7500
GameConfig.MUTATION_INHERIT_ONE_BPS = 3500
GameConfig.MUTATION_MAX_COUNT = 5
GameConfig.MUTATION_SPONTANEOUS_CAP_BPS = 9500

GameConfig.MUTATION_SYNERGY_BPS = table.freeze({
	[0] = 10000,
	[1] = 10000,
	[2] = 11500,
	[3] = 13000,
	[4] = 14500,
	[5] = 16000,
})

GameConfig.MUTATIONS = table.freeze({
	Golden = table.freeze({
		id = "Golden",
		nameFr = "Doré",
		colorHex = "#F5C542",
		icon = "★",
		multNum = 5,
		multDen = 2,
		baseBps = 800,
		stormBonusBps = 0,
		arcBonusBps = 0,
		blizzardBonusBps = 0,
		zone2BonusBps = 0,
		borealExtraBonusBps = 0,
		incubatorTier = "common",
		order = 1,
	}),
	Frozen = table.freeze({
		id = "Frozen",
		nameFr = "Givré",
		colorHex = "#6FD8FF",
		icon = "❄",
		multNum = 3,
		multDen = 1,
		baseBps = 600,
		stormBonusBps = 0,
		arcBonusBps = 0,
		blizzardBonusBps = 2400,
		zone2BonusBps = 0,
		borealExtraBonusBps = 0,
		incubatorTier = "common",
		order = 2,
	}),
	Electric = table.freeze({
		id = "Electric",
		nameFr = "Électrique",
		colorHex = "#FFE14D",
		icon = "⚡",
		multNum = 5,
		multDen = 1,
		baseBps = 500,
		stormBonusBps = 1000,
		arcBonusBps = 3500,
		blizzardBonusBps = 0,
		zone2BonusBps = 0,
		borealExtraBonusBps = 0,
		incubatorTier = "common",
		order = 3,
	}),
	Galaxy = table.freeze({
		id = "Galaxy",
		nameFr = "Galaxie",
		colorHex = "#A66BFF",
		icon = "✨",
		multNum = 8,
		multDen = 1,
		baseBps = 250,
		stormBonusBps = 0,
		arcBonusBps = 0,
		blizzardBonusBps = 250,
		zone2BonusBps = 250,
		borealExtraBonusBps = 0,
		incubatorTier = "rare",
		order = 4,
	}),
	Void = table.freeze({
		id = "Void",
		nameFr = "Néant",
		colorHex = "#522B7A",
		icon = "◉",
		multNum = 20,
		multDen = 1,
		baseBps = 100,
		stormBonusBps = 0,
		arcBonusBps = 0,
		blizzardBonusBps = 0,
		zone2BonusBps = 150,
		borealExtraBonusBps = 400,
		incubatorTier = "void",
		order = 5,
	}),
}) :: { [string]: MutationDef }

-- ============================================================================
-- 3 Tailles
-- ============================================================================

GameConfig.SIZE_ORDER = table.freeze({
	"Tiny",
	"Normal",
	"Titanic",
})

GameConfig.SIZES = table.freeze({
	Tiny = table.freeze({
		id = "Tiny",
		nameFr = "Minuscule",
		multNum = 9,
		multDen = 10,
		scale = 0.72,
		baseBps = 2000,
		hatchSpeedBonusPct = 8,
		hatchSpeedCapPct = 32,
		arcRangeBonusStuds = 0,
		secondaryEffectFr = "Accélère l'incubation locale de +8 % par créature placée (cumulable jusqu'à +32 %).",
	}),
	Normal = table.freeze({
		id = "Normal",
		nameFr = "Normale",
		multNum = 1,
		multDen = 1,
		scale = 1.00,
		baseBps = 7200,
		hatchSpeedBonusPct = 0,
		hatchSpeedCapPct = 0,
		arcRangeBonusStuds = 0,
		secondaryEffectFr = "Équilibré.",
	}),
	Titanic = table.freeze({
		id = "Titanic",
		nameFr = "Titanesque",
		multNum = 5,
		multDen = 2,
		scale = 1.55,
		baseBps = 800,
		hatchSpeedBonusPct = 0,
		hatchSpeedCapPct = 0,
		arcRangeBonusStuds = 4,
		secondaryEffectFr = "Augmente de +4 studs la portée d'arc conducteur si l'espèce est conductrice.",
	}),
}) :: { [string]: SizeDef }

GameConfig.SIZE_FUSION_WEIGHTS_BPS = table.freeze({
	[0] = table.freeze({ Tiny = 2000, Normal = 7200, Titanic = 800 }),
	[1] = table.freeze({ Tiny = 1500, Normal = 6900, Titanic = 1600 }),
	[2] = table.freeze({ Tiny = 1000, Normal = 6200, Titanic = 2800 }),
})

-- ============================================================================
-- 4 Meteos & Cycle naturel
-- ============================================================================

GameConfig.WEATHER_ORDER = table.freeze({
	"clear",
	"storm",
	"blizzard",
	"boreal",
})

GameConfig.WEATHER = table.freeze({
	clear = table.freeze({
		id = "clear",
		nameFr = "Calme",
		colorHex = "#87CEEB",
		description = "Ciel limpide et taux spontanés standards.",
		naturalDurationSeconds = 180,
		allowsConductiveArc = false,
		beaconAvailable = false,
		beaconDurationSeconds = 0,
		beaconCooldownSeconds = 0,
		beaconCost = nil,
		requiresUpgrade = nil,
	}),
	storm = table.freeze({
		id = "storm",
		nameFr = "Orage",
		colorHex = "#FFE14D",
		description = "Éclairs actifs : +10 % sur Électrique, et +35 % supplémentaires (total 50 %) si un arc conducteur charge ton œuf.",
		naturalDurationSeconds = 120,
		allowsConductiveArc = true,
		beaconAvailable = true,
		beaconDurationSeconds = 120,
		beaconCooldownSeconds = 180,
		beaconCost = "150",
		requiresUpgrade = nil,
	}),
	blizzard = table.freeze({
		id = "blizzard",
		nameFr = "Blizzard",
		colorHex = "#6FD8FF",
		description = "Champ givrant sur le terrain : +24 % sur Givré (total 30 %) et +2.5 % sur Galaxie (total 5 %).",
		naturalDurationSeconds = 120,
		allowsConductiveArc = false,
		beaconAvailable = true,
		beaconDurationSeconds = 120,
		beaconCooldownSeconds = 180,
		beaconCost = "200",
		requiresUpgrade = nil,
	}),
	boreal = table.freeze({
		id = "boreal",
		nameFr = "Tempête Boréale",
		colorHex = "#8C52FF",
		description = "Bi-climat post-Dc : combine Orage (arc conducteur inclus) et Blizzard, plus +4 % sur Néant (total 5 %).",
		naturalDurationSeconds = 0,
		allowsConductiveArc = true,
		beaconAvailable = true,
		beaconDurationSeconds = 180,
		beaconCooldownSeconds = 240,
		beaconCost = "1000000000000000000000000000000000",
		requiresUpgrade = "dualClimateIncubator",
	}),
}) :: { [string]: WeatherDef }

GameConfig.WEATHER_CYCLE = table.freeze({
	table.freeze({ weatherId = "clear", durationSeconds = 180 }),
	table.freeze({ weatherId = "storm", durationSeconds = 120 }),
	table.freeze({ weatherId = "clear", durationSeconds = 180 }),
	table.freeze({ weatherId = "blizzard", durationSeconds = 120 }),
})

-- ============================================================================
-- Indices du Carnet (ContentTables.json)
-- ============================================================================

GameConfig.CLUES = table.freeze({
	clue_first_hatch = table.freeze({
		id = "clue_first_hatch",
		titleFr = "Première éclosion",
		textFr = "Choisis un œuf puis touche un socle libre.",
		category = "onboarding",
		targetRecipeId = nil,
	}),
	clue_rec_pinflamme = table.freeze({
		id = "clue_rec_pinflamme",
		titleFr = "L'étincelle de la Clairière",
		textFr = "Au Laboratoire, unissez Brindille et Braison pour créer votre premier hybride garanti : Pinflamme.",
		category = "recipe",
		targetRecipeId = "rec_pinflamme",
	}),
	clue_arc_electric = table.freeze({
		id = "clue_arc_electric",
		titleFr = "L'arc conducteur",
		textFr = "Place deux monstres ⚡ près de ton œuf pendant un orage.",
		category = "signature",
		targetRecipeId = nil,
	}),
	clue_blizzard_frozen = table.freeze({
		id = "clue_blizzard_frozen",
		titleFr = "Souffle de Blizzard",
		textFr = "Faites éclore un œuf ou lancez une fusion pendant un Blizzard pour porter la chance de Givré à 30 %.",
		category = "weather",
		targetRecipeId = nil,
	}),
	clue_rec_vapeurix = table.freeze({
		id = "clue_rec_vapeurix",
		titleFr = "Choc thermique",
		textFr = "Essayez de marier une flamme de la Clairière (Braison) avec un cristal d'Orage (Givreau).",
		category = "recipe",
		targetRecipeId = "rec_vapeurix",
	}),
	clue_rec_pyrotonnerre = table.freeze({
		id = "clue_rec_pyrotonnerre",
		titleFr = "Hybride de seconde lignée",
		textFr = "Les hybrides peuvent eux-mêmes fusionner ! Tentez Pinflamme + Voltine au Laboratoire.",
		category = "recipe",
		targetRecipeId = "rec_pyrotonnerre",
	}),
	clue_rec_foudroche = table.freeze({
		id = "clue_rec_foudroche",
		titleFr = "Pilier conducteur",
		textFr = "Combinez les deux espèces conductrices de base : Voltine et Ferroc.",
		category = "recipe",
		targetRecipeId = "rec_foudroche",
	}),
	clue_rec_sylvamp = table.freeze({
		id = "clue_rec_sylvamp",
		titleFr = "Lanterne végétale",
		textFr = "Associez Brindille à la lueur de Lumelle pour réveiller Sylvamp.",
		category = "recipe",
		targetRecipeId = "rec_sylvamp",
	}),
	clue_rec_astralys = table.freeze({
		id = "clue_rec_astralys",
		titleFr = "Fleur des constellations",
		textFr = "L'apogée du Laboratoire : unissez deux hybrides distincts, Sylvamp et Vapeurix.",
		category = "recipe",
		targetRecipeId = "rec_astralys",
	}),
	clue_multi_mutation = table.freeze({
		id = "clue_multi_mutation",
		titleFr = "Synergie de lignée",
		textFr = "Fusionnez deux parents portant des mutations différentes pour cumuler 2 à 5 mutations et activer jusqu'à +60 % de synergie.",
		category = "genetics",
		targetRecipeId = nil,
	}),
}) :: { [string]: ClueDef }

GameConfig.TUTORIAL_STEPS = table.freeze({
	[0] = table.freeze({
		step = 0,
		id = "hatch_starter_1",
		titleFr = "Éclore le 1er œuf",
		hudHintFr = "Choisis ton premier œuf et pose-le sur un socle.",
		guideTarget = "plot_slots",
	}),
	[1] = table.freeze({
		step = 1,
		id = "hatch_starter_2",
		titleFr = "Éclore le 2e œuf",
		hudHintFr = "Pose le deuxième œuf sur un autre socle.",
		guideTarget = "plot_slots",
	}),
	[2] = table.freeze({
		step = 2,
		id = "first_fusion_pinflamme",
		titleFr = "Première fusion au Laboratoire",
		hudHintFr = "Prends Brindille et Braison dans le sac puis va au labo.",
		guideTarget = "central_lab",
	}),
	[3] = table.freeze({
		step = 3,
		id = "free_play_codex_lead",
		titleFr = "Exploration libre",
		hudHintFr = "Carnet débloqué : achetez un Œuf d'Orage pour découvrir les monstres conducteurs.",
		guideTarget = "codex_next_clue",
	}),
})

-- ============================================================================
-- Geometrie terrain : 12 socles (ContentTables.json)
-- ============================================================================

GameConfig.PLOT_SLOT_OFFSETS = table.freeze({
	[1] = Vector3.new(-7, 0, 7),
	[2] = Vector3.new(7, 0, 7),
	[3] = Vector3.new(-7, 0, -7),
	[4] = Vector3.new(7, 0, -7),
	[5] = Vector3.new(-14, 0, 0),
	[6] = Vector3.new(14, 0, 0),
	[7] = Vector3.new(0, 0, 14),
	[8] = Vector3.new(0, 0, -14),
	[9] = Vector3.new(-8, 0, -21),
	[10] = Vector3.new(8, 0, -21),
	[11] = Vector3.new(-17, 0, 11),
	[12] = Vector3.new(17, 0, 11),
})

function GameConfig.eggOnSlot(profile: any, slot: number)
	for _, egg in profile.pendingEggs or {} do
		if egg.slotIndex == slot then
			return egg
		end
	end
	return nil
end

function GameConfig.slotFree(profile: any, slot: number): boolean
	if GameConfig.eggOnSlot(profile, slot) then
		return false
	end
	for _, creature in profile.creatures do
		if creature.slotIndex == slot then
			return false
		end
	end
	return true
end

function GameConfig.freeEggKey(eggs: { any }): number?
	local taken = {}
	for _, egg in eggs do
		if egg.quickSlot then
			taken[egg.quickSlot] = true
		end
	end
	for key = 1, GameConfig.EGG_BAR_SIZE do
		if not taken[key] then
			return key
		end
	end
	return nil
end

-- ============================================================================
-- Upgrades & Deblocages Post-Dc (strictement alignes sur EconomyTables.json)
-- ============================================================================

local PLOT_SLOTS_UPGRADES = table.freeze({
	table.freeze({ slotCount = 5, cost = "100" }),
	table.freeze({ slotCount = 6, cost = "1200" }),
	table.freeze({ slotCount = 7, cost = "18000" }),
	table.freeze({ slotCount = 8, cost = "300000" }),
	table.freeze({ slotCount = 9, cost = "6000000" }),
	table.freeze({ slotCount = 10, cost = "200000000" }),
	table.freeze({ slotCount = 11, cost = "250000000000000" }),
	table.freeze({ slotCount = 12, cost = "500000000000000000000" }),
})

local INCUBATOR_LEVEL_UPGRADES = table.freeze({
	[1] = table.freeze({ level = 1, cost = "0", speedBonusPct = 0, commonMutBonusBps = 0, rareMutBonusBps = 0, voidMutBonusBps = 0 }),
	[2] = table.freeze({ level = 2, cost = "200", speedBonusPct = 15, commonMutBonusBps = 40, rareMutBonusBps = 15, voidMutBonusBps = 10 }),
	[3] = table.freeze({ level = 3, cost = "3500", speedBonusPct = 30, commonMutBonusBps = 80, rareMutBonusBps = 30, voidMutBonusBps = 20 }),
	[4] = table.freeze({ level = 4, cost = "60000", speedBonusPct = 50, commonMutBonusBps = 120, rareMutBonusBps = 45, voidMutBonusBps = 30 }),
	[5] = table.freeze({ level = 5, cost = "1200000", speedBonusPct = 70, commonMutBonusBps = 160, rareMutBonusBps = 60, voidMutBonusBps = 40 }),
	[6] = table.freeze({ level = 6, cost = "30000000", speedBonusPct = 90, commonMutBonusBps = 200, rareMutBonusBps = 75, voidMutBonusBps = 50 }),
	[7] = table.freeze({ level = 7, cost = "1000000000", speedBonusPct = 110, commonMutBonusBps = 240, rareMutBonusBps = 90, voidMutBonusBps = 60 }),
	[8] = table.freeze({ level = 8, cost = "50000000000", speedBonusPct = 130, commonMutBonusBps = 280, rareMutBonusBps = 105, voidMutBonusBps = 70 }),
	[9] = table.freeze({ level = 9, cost = "3000000000000", speedBonusPct = 150, commonMutBonusBps = 320, rareMutBonusBps = 120, voidMutBonusBps = 80 }),
	[10] = table.freeze({ level = 10, cost = "2000000000000000", speedBonusPct = 175, commonMutBonusBps = 360, rareMutBonusBps = 140, voidMutBonusBps = 95 }),
	[11] = table.freeze({ level = 11, cost = "200000000000000000000", speedBonusPct = 200, commonMutBonusBps = 400, rareMutBonusBps = 160, voidMutBonusBps = 110 }),
	[12] = table.freeze({ level = 12, cost = "200000000000000000000000000", speedBonusPct = 225, commonMutBonusBps = 450, rareMutBonusBps = 180, voidMutBonusBps = 125 }),
	[13] = table.freeze({ level = 13, cost = "5000000000000000000000000000000000", speedBonusPct = 250, commonMutBonusBps = 500, rareMutBonusBps = 210, voidMutBonusBps = 150 }),
	[14] = table.freeze({ level = 14, cost = "500000000000000000000000000000000000000000000", speedBonusPct = 275, commonMutBonusBps = 550, rareMutBonusBps = 240, voidMutBonusBps = 175 }),
	[15] = table.freeze({ level = 15, cost = "5000000000000000000000000000000000000000000000000000000", speedBonusPct = 300, commonMutBonusBps = 600, rareMutBonusBps = 280, voidMutBonusBps = 200 }),
})

local LINEAGE_AMP_UPGRADES = table.freeze({
	[0] = table.freeze({ level = 0, cost = "0", baseMultNum = "1", baseMultDen = "1" }),
	[1] = table.freeze({ level = 1, cost = "2500", baseMultNum = "3", baseMultDen = "2" }),
	[2] = table.freeze({ level = 2, cost = "35000", baseMultNum = "9", baseMultDen = "4" }),
	[3] = table.freeze({ level = 3, cost = "500000", baseMultNum = "7", baseMultDen = "2" }),
	[4] = table.freeze({ level = 4, cost = "8000000", baseMultNum = "6", baseMultDen = "1" }),
	[5] = table.freeze({ level = 5, cost = "150000000", baseMultNum = "11", baseMultDen = "1" }),
	[6] = table.freeze({ level = 6, cost = "3500000000", baseMultNum = "22", baseMultDen = "1" }),
	[7] = table.freeze({ level = 7, cost = "100000000000", baseMultNum = "45", baseMultDen = "1" }),
	[8] = table.freeze({ level = 8, cost = "3500000000000", baseMultNum = "100", baseMultDen = "1" }),
	[9] = table.freeze({ level = 9, cost = "250000000000000", baseMultNum = "250", baseMultDen = "1" }),
	[10] = table.freeze({ level = 10, cost = "300000000000000000", baseMultNum = "650", baseMultDen = "1" }),
	[11] = table.freeze({ level = 11, cost = "500000000000000000000", baseMultNum = "1800", baseMultDen = "1" }),
	[12] = table.freeze({ level = 12, cost = "10000000000000000000000000", baseMultNum = "5000", baseMultDen = "1" }),
	[13] = table.freeze({ level = 13, cost = "500000000000000000000000000000", baseMultNum = "15000", baseMultDen = "1" }),
	[14] = table.freeze({ level = 14, cost = "1000000000000000000000000000000000000", baseMultNum = "45000", baseMultDen = "1" }),
	[15] = table.freeze({ level = 15, cost = "100000000000000000000000000000000000000000", baseMultNum = "135000", baseMultDen = "1" }),
	[16] = table.freeze({ level = 16, cost = "10000000000000000000000000000000000000000000000", baseMultNum = "400000", baseMultDen = "1" }),
	[17] = table.freeze({ level = 17, cost = "1000000000000000000000000000000000000000000000000000", baseMultNum = "1200000", baseMultDen = "1" }),
	[18] = table.freeze({ level = 18, cost = "100000000000000000000000000000000000000000000000000000000", baseMultNum = "3600000", baseMultDen = "1" }),
	[19] = table.freeze({ level = 19, cost = "10000000000000000000000000000000000000000000000000000000000000", baseMultNum = "11000000", baseMultDen = "1" }),
	[20] = table.freeze({ level = 20, cost = "100000000000000000000000000000000000000000000000000000000000000000", baseMultNum = "35000000", baseMultDen = "1" }),
})

local RESONANCE_LEVEL_UPGRADES = table.freeze({
	[0] = table.freeze({ level = 0, cost = "0", multNum = "1", multDen = "1", era = "starter" }),
	[1] = table.freeze({ level = 1, cost = "500", multNum = "3", multDen = "2", era = "early" }),
	[2] = table.freeze({ level = 2, cost = "5000", multNum = "5", multDen = "2", era = "early" }),
	[3] = table.freeze({ level = 3, cost = "50000", multNum = "5", multDen = "1", era = "early" }),
	[4] = table.freeze({ level = 4, cost = "500000", multNum = "12", multDen = "1", era = "early" }),
	[5] = table.freeze({ level = 5, cost = "5000000", multNum = "30", multDen = "1", era = "mid" }),
	[6] = table.freeze({ level = 6, cost = "60000000", multNum = "80", multDen = "1", era = "mid" }),
	[7] = table.freeze({ level = 7, cost = "800000000", multNum = "230", multDen = "1", era = "mid" }),
	[8] = table.freeze({ level = 8, cost = "12000000000", multNum = "700", multDen = "1", era = "mid" }),
	[9] = table.freeze({ level = 9, cost = "200000000000", multNum = "2200", multDen = "1", era = "mid" }),
	[10] = table.freeze({ level = 10, cost = "4000000000000", multNum = "8000", multDen = "1", era = "pre_dc" }),
	[11] = table.freeze({ level = 11, cost = "85000000000000", multNum = "120000", multDen = "1", era = "pre_dc" }),
	[12] = table.freeze({ level = 12, cost = "1800000000000000", multNum = "1700000", multDen = "1", era = "pre_dc" }),
	[13] = table.freeze({ level = 13, cost = "38000000000000000", multNum = "25000000", multDen = "1", era = "pre_dc" }),
	[14] = table.freeze({ level = 14, cost = "800000000000000000", multNum = "370000000", multDen = "1", era = "pre_dc" }),
	[15] = table.freeze({ level = 15, cost = "17000000000000000000", multNum = "5500000000", multDen = "1", era = "pre_dc" }),
	[16] = table.freeze({ level = 16, cost = "360000000000000000000", multNum = "81000000000", multDen = "1", era = "pre_dc" }),
	[17] = table.freeze({ level = 17, cost = "7500000000000000000000", multNum = "1200000000000", multDen = "1", era = "pre_dc" }),
	[18] = table.freeze({ level = 18, cost = "160000000000000000000000", multNum = "17000000000000", multDen = "1", era = "pre_dc" }),
	[19] = table.freeze({ level = 19, cost = "3400000000000000000000000", multNum = "260000000000000", multDen = "1", era = "pre_dc" }),
	[20] = table.freeze({ level = 20, cost = "71000000000000000000000000", multNum = "3800000000000000", multDen = "1", era = "pre_dc" }),
	[21] = table.freeze({ level = 21, cost = "1500000000000000000000000000", multNum = "56000000000000000", multDen = "1", era = "pre_dc" }),
	[22] = table.freeze({ level = 22, cost = "32000000000000000000000000000", multNum = "820000000000000000", multDen = "1", era = "pre_dc" }),
	[23] = table.freeze({ level = 23, cost = "670000000000000000000000000000", multNum = "12000000000000000000", multDen = "1", era = "pre_dc" }),
	[24] = table.freeze({ level = 24, cost = "14000000000000000000000000000000", multNum = "180000000000000000000", multDen = "1", era = "pre_dc" }),
	[25] = table.freeze({ level = 25, cost = "300000000000000000000000000000000", multNum = "2600000000000000000000", multDen = "1", era = "pre_dc" }),
	[26] = table.freeze({ level = 26, cost = "25000000000000000000000000000000000", multNum = "6000000000000000000000", multDen = "1", era = "post_dc" }),
	[27] = table.freeze({ level = 27, cost = "6000000000000000000000000000000000000", multNum = "18000000000000000000000", multDen = "1", era = "post_dc" }),
	[28] = table.freeze({ level = 28, cost = "93000000000000000000000000000000000000", multNum = "110000000000000000000000", multDen = "1", era = "post_dc" }),
	[29] = table.freeze({ level = 29, cost = "1400000000000000000000000000000000000000", multNum = "710000000000000000000000", multDen = "1", era = "post_dc" }),
	[30] = table.freeze({ level = 30, cost = "23000000000000000000000000000000000000000", multNum = "4500000000000000000000000", multDen = "1", era = "post_dc" }),
	[31] = table.freeze({ level = 31, cost = "350000000000000000000000000000000000000000", multNum = "28000000000000000000000000", multDen = "1", era = "post_dc" }),
	[32] = table.freeze({ level = 32, cost = "250000000000000000000000000000000000000000000", multNum = "110000000000000000000000000", multDen = "1", era = "post_td" }),
	[33] = table.freeze({ level = 33, cost = "4200000000000000000000000000000000000000000000", multNum = "890000000000000000000000000", multDen = "1", era = "post_td" }),
	[34] = table.freeze({ level = 34, cost = "71000000000000000000000000000000000000000000000", multNum = "7100000000000000000000000000", multDen = "1", era = "post_td" }),
	[35] = table.freeze({ level = 35, cost = "1200000000000000000000000000000000000000000000000", multNum = "57000000000000000000000000000", multDen = "1", era = "post_td" }),
	[36] = table.freeze({ level = 36, cost = "20000000000000000000000000000000000000000000000000", multNum = "460000000000000000000000000000", multDen = "1", era = "post_td" }),
	[37] = table.freeze({ level = 37, cost = "340000000000000000000000000000000000000000000000000", multNum = "3700000000000000000000000000000", multDen = "1", era = "post_td" }),
	[38] = table.freeze({ level = 38, cost = "5700000000000000000000000000000000000000000000000000", multNum = "30000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[39] = table.freeze({ level = 39, cost = "96000000000000000000000000000000000000000000000000000", multNum = "240000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[40] = table.freeze({ level = 40, cost = "1600000000000000000000000000000000000000000000000000000", multNum = "1900000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[41] = table.freeze({ level = 41, cost = "27000000000000000000000000000000000000000000000000000000", multNum = "16000000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[42] = table.freeze({ level = 42, cost = "460000000000000000000000000000000000000000000000000000000", multNum = "130000000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[43] = table.freeze({ level = 43, cost = "7800000000000000000000000000000000000000000000000000000000", multNum = "1000000000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[44] = table.freeze({ level = 44, cost = "130000000000000000000000000000000000000000000000000000000000", multNum = "8100000000000000000000000000000000000", multDen = "1", era = "post_td" }),
	[45] = table.freeze({ level = 45, cost = "2200000000000000000000000000000000000000000000000000000000000", multNum = "65000000000000000000000000000000000000", multDen = "1", era = "pre_vg" }),
	[46] = table.freeze({ level = 46, cost = "37000000000000000000000000000000000000000000000000000000000000", multNum = "520000000000000000000000000000000000000", multDen = "1", era = "pre_vg" }),
	[47] = table.freeze({ level = 47, cost = "630000000000000000000000000000000000000000000000000000000000000", multNum = "4200000000000000000000000000000000000000", multDen = "1", era = "pre_vg" }),
	[48] = table.freeze({ level = 48, cost = "11000000000000000000000000000000000000000000000000000000000000000", multNum = "34000000000000000000000000000000000000000", multDen = "1", era = "post_vg" }),
	[49] = table.freeze({ level = 49, cost = "180000000000000000000000000000000000000000000000000000000000000000", multNum = "270000000000000000000000000000000000000000", multDen = "1", era = "post_vg" }),
	[50] = table.freeze({ level = 50, cost = "3000000000000000000000000000000000000000000000000000000000000000000", multNum = "2200000000000000000000000000000000000000000", multDen = "1", era = "scientific" }),
})

local STABILIZER_TIERS = table.freeze({
	[1] = table.freeze({
		tier = 1,
		cost = "100000000000000000000000000000000000",
		lineageMultNum = "25",
		lineageMultDen = "1",
		fusionFeeSecondsOfIncome = 30,
		fusionMinFee = "10000000000000000000000000000000000",
	}),
	[2] = table.freeze({
		tier = 2,
		cost = "2000000000000000000000000000000000000000",
		lineageMultNum = "80",
		lineageMultDen = "1",
		fusionFeeSecondsOfIncome = 25,
		fusionMinFee = "10000000000000000000000000000000000000",
	}),
	[3] = table.freeze({
		tier = 3,
		cost = "2000000000000000000000000000000000000000000000",
		lineageMultNum = "250",
		lineageMultDen = "1",
		fusionFeeSecondsOfIncome = 20,
		fusionMinFee = "10000000000000000000000000000000000000000000",
	}),
	[4] = table.freeze({
		tier = 4,
		cost = "2000000000000000000000000000000000000000000000000000",
		lineageMultNum = "800",
		lineageMultDen = "1",
		fusionFeeSecondsOfIncome = 16,
		fusionMinFee = "10000000000000000000000000000000000000000000000000",
	}),
	[5] = table.freeze({
		tier = 5,
		cost = "2000000000000000000000000000000000000000000000000000000000",
		lineageMultNum = "2500",
		lineageMultDen = "1",
		fusionFeeSecondsOfIncome = 12,
		fusionMinFee = "10000000000000000000000000000000000000000000000000000000",
	}),
	[6] = table.freeze({
		tier = 6,
		cost = "2000000000000000000000000000000000000000000000000000000000000000",
		lineageMultNum = "8000",
		lineageMultDen = "1",
		fusionFeeSecondsOfIncome = 10,
		fusionMinFee = "10000000000000000000000000000000000000000000000000000000000000",
	}),
})

GameConfig.UPGRADES = table.freeze({
	plotSlots = PLOT_SLOTS_UPGRADES,
	incubatorLevel = INCUBATOR_LEVEL_UPGRADES,
	lineageAmpFormula = table.freeze({
		maxSpecies = 12,
		diversityDenominator = 144,
		plotBaseOffset = 6,
	}),
	lineageAmpLevel = LINEAGE_AMP_UPGRADES,
	resonanceLevel = RESONANCE_LEVEL_UPGRADES,
	stabilizerTier = STABILIZER_TIERS,
	dualMutationZone = table.freeze({
		id = "dualMutationZone",
		nameFr = "Zone de Double Mutation",
		unlockCost = "1000000000000000000000000000000000",
		extraIncubatorSlots = 1,
		zone2GalaxyBonusBps = 250,
		zone2VoidBonusBps = 150,
		crossResonanceMinMutations = 2,
		crossResonanceBaseMultNum = 10,
		crossResonanceBaseMultDen = 1,
		crossResonanceGalaxyExtraMultNum = 2,
		crossResonanceGalaxyExtraMultDen = 1,
		crossResonanceVoidExtraMultNum = 3,
		crossResonanceVoidExtraMultDen = 1,
	}),
	traitStabilizer = table.freeze({
		id = "traitStabilizer",
		nameFr = "Stabilisateur de Traits",
		unlockCost = "100000000000000000000000000000000000",
		guaranteePct = 100,
		minGeneration = 2,
		tiers = STABILIZER_TIERS,
	}),
	dualClimateIncubator = table.freeze({
		id = "dualClimateIncubator",
		nameFr = "Balise Bi-Climat",
		unlockCost = "1000000000000000000000000000000000000000000",
		unlocksWeather = "boreal",
		hybridT2MultNum = 40,
		hybridT2MultDen = 1,
		hybridT2BorealSynergyMultNum = 2,
		hybridT2BorealSynergyMultDen = 1,
		conductiveT1MultNum = 25,
		conductiveT1MultDen = 1,
		conductiveT2ExtraMultNum = 15,
		conductiveT2ExtraMultDen = 10,
		arcGlobalMultStormNum = 3,
		arcGlobalMultStormDen = 1,
		arcGlobalMultBorealNum = 5,
		arcGlobalMultBorealDen = 1,
	}),
	weatherBeacon = table.freeze({
		cooldownSeconds = 180,
		localOnly = true,
		triggers = table.freeze({
			storm = table.freeze({
				weatherId = "storm",
				durationSeconds = 120,
				cooldownSeconds = 180,
				cost = "150",
				requiresUpgrade = nil,
			}),
			blizzard = table.freeze({
				weatherId = "blizzard",
				durationSeconds = 120,
				cooldownSeconds = 180,
				cost = "200",
				requiresUpgrade = nil,
			}),
			boreal = table.freeze({
				weatherId = "boreal",
				durationSeconds = 180,
				cooldownSeconds = 240,
				cost = "1000000000000000000000000000000000",
				requiresUpgrade = "dualClimateIncubator",
			}),
		}),
	}),
})

return table.freeze(GameConfig)
