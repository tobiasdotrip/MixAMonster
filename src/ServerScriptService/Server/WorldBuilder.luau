--!strict
--[[
	WorldBuilder.luau
	Construit le monde 3D complet de MixAMonster dans Workspace/MixAMonsterWorld :
	- Place centrale (0, 0, 0) rayon 42 studs : Stèle Météo, Boutique, Laboratoire de Fusion, SpawnLocation
	- 4 Terrains "Serre d'élevage en plein air" (64x64 studs) aux 4 axes cardinaux orientés face à la place centrale
	- 12 socles par terrain (GameConfig.PLOT_SLOT_OFFSETS), conduits de cuivre, arceaux de serre,
	  balise météo locale (-22, 0, 14), point d'apparition décalé (spawnLocalCFrame) et améliorations visuelles.
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))

local WorldBuilder = {}

----------------------------------------------------------------------
-- Constantes & Palette "Serre d'élevage en plein air"
----------------------------------------------------------------------

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local PALETTE = {
	meadowSoft = hex("#70C858"),
	meadowDeep = hex("#55B965"),
	meadowOuter = hex("#69BA56"),
	terraceIvory = hex("#E3BF85"),
	stoneTrim = hex("#BF865B"),
	ceramicIvory = hex("#F4EDE0"),
	copper = hex("#C87941"),
	copperBright = hex("#E09652"),
	sage = hex("#6FA872"),
	sageGlow = hex("#7BC97F"),
	mossStone = hex("#7B9C72"),
	sproutFresh = hex("#9AD866"),
	slateFrame = hex("#3D4E63"),
	navyPanel = hex("#1B2638"),
	glassTint = hex("#DDF4FF"),
	warmLamp = hex("#FDE68A"),
	woodPlanter = hex("#8C5E3C"),
	cyanArc = hex("#3AD6FF"),
	borealViolet = hex("#A66BFF"),
	amberWarm = hex("#FFAA33"),
}

local FALLBACK_SLOT_OFFSETS: { [number]: Vector3 } = {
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
}

local PLOT_DEFINITIONS = {
	{ index = 1, nameFr = "Terrain 1 — Clairière", center = Vector3.new(0, 0, -96) },
	{ index = 2, nameFr = "Terrain 2 — Brise", center = Vector3.new(96, 0, 0) },
	{ index = 3, nameFr = "Terrain 3 — Braise", center = Vector3.new(0, 0, 96) },
	{ index = 4, nameFr = "Terrain 4 — Nébuleuse", center = Vector3.new(-96, 0, 0) },
}

local function makePart(props: {
	name: string,
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	canCollide: boolean?,
	canQuery: boolean?,
	castShadow: boolean?,
	reflectance: number?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.name
	p.Size = props.size
	p.CFrame = props.cf
	p.Color = props.color
	p.Material = props.material or Enum.Material.SmoothPlastic
	if props.shape then
		p.Shape = props.shape
	end
	p.Transparency = props.transparency or 0
	p.Reflectance = props.reflectance or 0
	p.Anchored = true
	p.CanCollide = if props.canCollide ~= nil then props.canCollide else true
	if props.canQuery ~= nil then
		p.CanQuery = props.canQuery
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.castShadow ~= nil then
		p.CastShadow = props.castShadow
	else
		p.CastShadow = (p.Material ~= Enum.Material.Neon and p.Transparency < 0.5)
	end
	p.Parent = props.parent
	return p
end

-- Enseigne élégante pour les édifices majeurs de la Place Centrale (palette serre ivoire/bleu nuit/cuivre)
local function addPlazaSign(parent: BasePart, title: string, offset: number, accent: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Name = "WorldSign"
	bb.Adornee = parent
	bb.Size = UDim2.fromOffset(98, 26)
	bb.StudsOffsetWorldSpace = Vector3.new(0, offset, 0)
	bb.MaxDistance = 48
	bb.LightInfluence = 0
	bb.Parent = parent

	local label = Instance.new("TextLabel")
	label.Name = "TitleLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = PALETTE.navyPanel
	label.Font = Enum.Font.GothamBold
	label.Text = title
	label.TextSize = 16
	label.TextColor3 = PALETTE.ceramicIvory
	label.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = label
	local border = Instance.new("UIStroke")
	border.Color = accent
	border.Thickness = 2
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = label
end

-- Petit repère local discret pour les postes du terrain (1 ligne, MaxDistance = 22, jamais au-dessus de l'œuf)
local function addCompactLocalMarker(parent: BasePart, text: string, worldOffset: Vector3, accentColor: Color3): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "LocalMarker"
	bb.Adornee = parent
	bb.Size = UDim2.fromOffset(140, 26)
	bb.StudsOffsetWorldSpace = worldOffset
	bb.MaxDistance = 22
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Name = "MarkerLabel"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = PALETTE.navyPanel
	lbl.BackgroundTransparency = 0.2
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = text
	lbl.TextColor3 = PALETTE.ceramicIvory
	lbl.TextSize = 12
	lbl.Parent = bb

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = lbl

	local st = Instance.new("UIStroke")
	st.Color = accentColor
	st.Thickness = 1.4
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = lbl

	return bb
end

local function addInteractable(part: BasePart, actionName: string, promptAction: string, promptObject: string, maxDist: number?)
	part:SetAttribute("WorldAction", actionName)

	local cd = Instance.new("ClickDetector")
	cd.MaxActivationDistance = maxDist or 48
	cd.Parent = part

	local pp = Instance.new("ProximityPrompt")
	pp.Style = Enum.ProximityPromptStyle.Custom
	pp.Exclusivity = Enum.ProximityPromptExclusivity.OneGlobally
	pp.ActionText = promptAction
	pp.ObjectText = promptObject
	pp.HoldDuration = 0
	pp.MaxActivationDistance = math.min(maxDist or 18, 20)
	pp.RequiresLineOfSight = false
	pp.Parent = part
end

-- Petite pousse décorative en spirale (pour jardinières et socles moussus futurs)
local function buildSpiralSprout(parent: Instance, baseCf: CFrame, scale: number, namePrefix: string): Folder
	local sproutFolder = Instance.new("Folder")
	sproutFolder.Name = namePrefix
	sproutFolder.Parent = parent

	makePart({
		name = "Stem",
		parent = sproutFolder,
		size = Vector3.new(0.14 * scale, 0.55 * scale, 0.14 * scale),
		cf = baseCf * CFrame.new(0, 0.27 * scale, 0) * CFrame.Angles(math.rad(8), 0, math.rad(-6)),
		color = PALETTE.sage,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	makePart({
		name = "LeafA",
		parent = sproutFolder,
		size = Vector3.new(0.55 * scale, 0.12 * scale, 0.34 * scale),
		cf = baseCf * CFrame.new(-0.24 * scale, 0.52 * scale, 0.04 * scale) * CFrame.Angles(0, math.rad(18), math.rad(26)),
		color = PALETTE.meadowSoft,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	makePart({
		name = "LeafB",
		parent = sproutFolder,
		size = Vector3.new(0.48 * scale, 0.12 * scale, 0.3 * scale),
		cf = baseCf * CFrame.new(0.22 * scale, 0.62 * scale, -0.05 * scale) * CFrame.Angles(0, math.rad(-22), math.rad(-30)),
		color = PALETTE.sproutFresh,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	makePart({
		name = "SpiralCurl",
		parent = sproutFolder,
		size = Vector3.new(0.24 * scale, 0.24 * scale, 0.24 * scale),
		cf = baseCf * CFrame.new(0.03 * scale, 0.72 * scale, 0),
		color = PALETTE.sproutFresh,
		shape = Enum.PartType.Ball,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	return sproutFolder
end

-- Conduit de cuivre incrusté dans la terrasse entre deux points locaux du terrain
local function buildCopperConduit(parent: Instance, origin: CFrame, localA: Vector3, localB: Vector3, name: string, width: number)
	local pA = Vector3.new(localA.X, 0.05, localA.Z)
	local pB = Vector3.new(localB.X, 0.05, localB.Z)
	local delta = pB - pA
	local length = delta.Magnitude
	if length < 0.2 then
		return
	end
	local mid = (pA + pB) * 0.5
	local localCf = CFrame.lookAt(mid, pB)

	makePart({
		name = name .. "_Copper",
		parent = parent,
		size = Vector3.new(width, 0.08, length),
		cf = origin * localCf,
		color = PALETTE.copper,
		material = Enum.Material.Metal,
		reflectance = 0.22,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	local glow = makePart({
		name = name .. "_Glow",
		parent = parent,
		size = Vector3.new(width * 0.38, 0.09, math.max(0.2, length - 0.3)),
		cf = origin * localCf * CFrame.new(0, 0.015, 0),
		color = PALETTE.amberWarm,
		material = Enum.Material.Neon,
		transparency = 0.82,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	glow:SetAttribute("BaseTransparency", 0.82)
	glow:SetAttribute("BaseColor", PALETTE.amberWarm)
end

-- Arceau léger de serre ouverte (structure fine ardoise + verre + raccords cuivre)
local function buildGreenhouseArch(parent: Instance, origin: CFrame, localCf: CFrame, span: number, height: number, name: string)
	local archFolder = Instance.new("Folder")
	archFolder.Name = name
	archFolder.Parent = parent

	local halfSpan = span * 0.5
	local postH = height * 0.62

	-- 2 montants fins ardoise + socles cuivre
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = "PostBase",
			parent = archFolder,
			size = Vector3.new(0.85, 0.65, 0.85),
			cf = origin * localCf * CFrame.new(sx * halfSpan, 0.32, 0),
			color = PALETTE.terraceIvory,
			canCollide = true,
		})
		makePart({
			name = "PostCopperCollar",
			parent = archFolder,
			size = Vector3.new(0.62, 0.28, 0.62),
			cf = origin * localCf * CFrame.new(sx * halfSpan, 0.78, 0),
			color = PALETTE.copper,
			material = Enum.Material.Metal,
			reflectance = 0.24,
			canCollide = false,
		})
		makePart({
			name = "Post",
			parent = archFolder,
			size = Vector3.new(0.36, postH, 0.36),
			cf = origin * localCf * CFrame.new(sx * halfSpan, 0.8 + postH * 0.5, 0),
			color = PALETTE.slateFrame,
			material = Enum.Material.Metal,
			reflectance = 0.14,
			canCollide = false,
		})
		-- Bras oblique vers le sommet de l'arceau
		local topY = 0.8 + postH
		local apexY = height
		local pStart = Vector3.new(sx * halfSpan, topY, 0)
		local pEnd = Vector3.new(sx * halfSpan * 0.28, apexY, 0)
		local segLen = (pEnd - pStart).Magnitude
		local segMid = (pStart + pEnd) * 0.5
		local segCf = CFrame.lookAt(segMid, pEnd)
		makePart({
			name = "ArchRib",
			parent = archFolder,
			size = Vector3.new(0.3, 0.3, segLen + 0.12),
			cf = origin * localCf * segCf,
			color = PALETTE.slateFrame,
			material = Enum.Material.Metal,
			reflectance = 0.16,
			canCollide = false,
			castShadow = false,
		})
		-- Touche de verre serre très légère sous l'arceau
		makePart({
			name = "GlassPane",
			parent = archFolder,
			size = Vector3.new(0.08, 1.05, math.max(0.5, segLen - 0.4)),
			cf = origin * localCf * segCf * CFrame.new(0, -0.45, 0),
			color = PALETTE.glassTint,
			material = Enum.Material.Glass,
			transparency = 0.76,
			canCollide = false,
			canQuery = false,
			castShadow = false,
		})
	end

	-- Traverse faîtière + médaillon cuivre
	makePart({
		name = "ArchCrown",
		parent = archFolder,
		size = Vector3.new(span * 0.3, 0.28, 0.34),
		cf = origin * localCf * CFrame.new(0, height, 0),
		color = PALETTE.slateFrame,
		material = Enum.Material.Metal,
		canCollide = false,
		castShadow = false,
	})
	makePart({
		name = "CopperApex",
		parent = archFolder,
		size = Vector3.new(0.65, 0.65, 0.65),
		cf = origin * localCf * CFrame.new(0, height + 0.05, 0),
		color = PALETTE.copper,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Ball,
		reflectance = 0.28,
		canCollide = false,
		castShadow = false,
	})
end

-- Petite jardinière pierre/bois + feuillage doux
local function buildPlanter(parent: Instance, origin: CFrame, localCf: CFrame, name: string)
	local pf = Instance.new("Folder")
	pf.Name = name
	pf.Parent = parent

	makePart({
		name = "Box",
		parent = pf,
		size = Vector3.new(3.6, 1.05, 1.8),
		cf = origin * localCf * CFrame.new(0, 0.52, 0),
		color = PALETTE.terraceIvory,
		canCollide = true,
	})
	makePart({
		name = "Trim",
		parent = pf,
		size = Vector3.new(3.8, 0.16, 2.0),
		cf = origin * localCf * CFrame.new(0, 1.04, 0),
		color = PALETTE.copper,
		material = Enum.Material.Metal,
		reflectance = 0.2,
		canCollide = false,
	})
	makePart({
		name = "Soil",
		parent = pf,
		size = Vector3.new(3.1, 0.2, 1.35),
		cf = origin * localCf * CFrame.new(0, 1.0, 0),
		color = PALETTE.woodPlanter,
		canCollide = false,
		castShadow = false,
	})
	for idx, ox in ipairs({ -0.95, 0, 0.95 }) do
		makePart({
			name = "Shrub" .. idx,
			parent = pf,
			size = Vector3.new(1.05, 0.78 + (idx == 2 and 0.24 or 0), 0.95),
			cf = origin * localCf * CFrame.new(ox, 1.35, 0),
			color = if idx == 2 then PALETTE.sproutFresh else PALETTE.meadowSoft,
			shape = Enum.PartType.Ball,
			canCollide = false,
			canQuery = false,
			castShadow = false,
		})
	end
	buildSpiralSprout(pf, origin * localCf * CFrame.new(0, 1.65, 0), 0.9, "PlanterSprout")
end

----------------------------------------------------------------------
-- Construction de la Place Centrale
----------------------------------------------------------------------

local function buildCentralPlaza(worldFolder: Folder): (BasePart, BasePart, BasePart)
	local plazaFolder = Instance.new("Folder")
	plazaFolder.Name = "CentralPlaza"
	plazaFolder.Parent = worldFolder

	-- Disque principal rayon 42 studs (diamètre 84), pierre ivoire lumineuse, dessus à Y = 0
	makePart({
		name = "PlazaFloor",
		parent = plazaFolder,
		size = Vector3.new(1.2, 84, 84),
		cf = CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.terraceIvory,
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	})
	-- Bordure pierre chaude extérieure rayon 43.5
	makePart({
		name = "PlazaRim",
		parent = plazaFolder,
		size = Vector3.new(0.8, 87, 87),
		cf = CFrame.new(0, -0.65, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.stoneTrim,
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	})
	-- Anneau décoratif cuivre + pierre autour du centre
	makePart({
		name = "PlazaCenterRing",
		parent = plazaFolder,
		size = Vector3.new(0.14, 18.4, 18.4),
		cf = CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.copper,
		material = Enum.Material.Metal,
		reflectance = 0.2,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
	})
	makePart({
		name = "PlazaCenterInner",
		parent = plazaFolder,
		size = Vector3.new(0.16, 17.2, 17.2),
		cf = CFrame.new(0, 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.ceramicIvory,
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
	})

	-- SpawnLocation propre sur la place
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "PlazaSpawn"
	spawnLoc.Size = Vector3.new(8, 0.5, 8)
	spawnLoc.CFrame = CFrame.new(0, 0.25, 22)
	spawnLoc.Color = PALETTE.stoneTrim
	spawnLoc.Material = Enum.Material.SmoothPlastic
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Neutral = true
	spawnLoc.Duration = 0
	spawnLoc.TopSurface = Enum.SurfaceType.Smooth
	spawnLoc.Parent = plazaFolder

	-- 1. STÈLE MÉTÉO à (0, 0, 0)
	local steleFolder = Instance.new("Folder")
	steleFolder.Name = "WeatherStele"
	steleFolder.Parent = plazaFolder

	makePart({
		name = "SteleBase",
		parent = steleFolder,
		size = Vector3.new(1.2, 8.5, 8.5),
		cf = CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.slateFrame,
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	})
	local weatherStelePart = makePart({
		name = "WeatherSteleCore",
		parent = steleFolder,
		size = Vector3.new(3.2, 9.5, 3.2),
		cf = CFrame.new(0, 5.8, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = PALETTE.ceramicIvory,
		material = Enum.Material.SmoothPlastic,
	})
	makePart({
		name = "WeatherOrb",
		parent = steleFolder,
		size = Vector3.new(3.0, 3.0, 3.0),
		cf = CFrame.new(0, 12.2, 0),
		color = PALETTE.cyanArc,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		canCollide = false,
	})
	addPlazaSign(weatherStelePart, "Météo", 10.1, PALETTE.cyanArc)
	addInteractable(weatherStelePart, "OpenWeather", "Météo", "Stèle Météo", 45)

	-- 2. BOUTIQUE D'ŒUFS & AMÉLIORATIONS à (-28, 0, -24)
	local shopOrigin = CFrame.lookAt(Vector3.new(-28, 0, -24), Vector3.new(0, 0, 0))
	local shopFolder = Instance.new("Folder")
	shopFolder.Name = "ShopKiosk"
	shopFolder.Parent = plazaFolder

	makePart({
		name = "ShopPlatform",
		parent = shopFolder,
		size = Vector3.new(15, 0.8, 11),
		cf = shopOrigin * CFrame.new(0, 0.4, 0),
		color = PALETTE.ceramicIvory,
	})
	local shopPart = makePart({
		name = "ShopCounter",
		parent = shopFolder,
		size = Vector3.new(11.5, 3.2, 3.6),
		cf = shopOrigin * CFrame.new(0, 2.4, -1.5),
		color = PALETTE.terraceIvory,
	})
	makePart({
		name = "ShopCounterAccent",
		parent = shopFolder,
		size = Vector3.new(11.8, 0.36, 3.9),
		cf = shopOrigin * CFrame.new(0, 4.08, -1.5),
		color = PALETTE.copper,
		material = Enum.Material.Metal,
		reflectance = 0.25,
		canCollide = false,
	})
	for _, ox in ipairs({ -5.2, 5.2 }) do
		makePart({
			name = "ShopPillar",
			parent = shopFolder,
			size = Vector3.new(0.75, 8.2, 0.75),
			cf = shopOrigin * CFrame.new(ox, 4.9, -2.5),
			color = PALETTE.slateFrame,
			material = Enum.Material.Metal,
		})
	end
	for i = -4, 4 do
		local stripe = if i%2 == 0 then hex("#FF6E52") else PALETTE.ceramicIvory
		local roof = shopOrigin * CFrame.new(i*1.52, 9.2, -1.6) * CFrame.Angles(math.rad(-12), 0, 0)
		makePart({
			name = "ShopCanopy", parent = shopFolder,
			size = Vector3.new(1.52, 0.62, 7.8), cf = roof, color = stripe,
		})
		makePart({
			name = "AwningTrim", parent = shopFolder,
			size = Vector3.new(1.52, 1.52, 1.52), cf = roof * CFrame.new(0, -0.22, -3.76),
			shape = Enum.PartType.Ball, color = stripe, canCollide = false, canQuery = false,
		})
	end
	local displayEggs = {
		{ id = "egg_meadow", x = -3.6 },
		{ id = "egg_storm", x = 0 },
		{ id = "egg_abyss", x = 3.6 },
	}
	for _, d in ipairs(displayEggs) do
		local ok, eggModel = pcall(CreatureVisuals.createEggModel, d.id, d.id == "egg_storm")
		if ok and eggModel then
			eggModel.Name = "Display_" .. d.id
			for _, desc in ipairs(eggModel:GetDescendants()) do
				if desc:IsA("ClickDetector") then
					desc:Destroy()
				elseif desc:IsA("BillboardGui") then
					desc.Enabled = false
				elseif desc:IsA("BasePart") then
					desc:SetAttribute("WorldAction", "OpenShop")
				end
			end
			eggModel:PivotTo(shopOrigin * CFrame.new(d.x, 4.3, -1.5))
			eggModel.Parent = shopFolder
		end
	end

	addPlazaSign(shopPart, "Œufs", 10, PALETTE.amberWarm)
	addInteractable(shopPart, "OpenShop", "Boutique", "Boutique", 48)

	-- 3. LABORATOIRE DE FUSION à (28, 0, -24)
	local labOrigin = CFrame.lookAt(Vector3.new(28, 0, -24), Vector3.new(0, 0, 0))
	local labFolder = Instance.new("Folder")
	labFolder.Name = "FusionLab"
	labFolder.Parent = plazaFolder

	makePart({
		name = "LabPlatform",
		parent = labFolder,
		size = Vector3.new(16, 0.9, 13),
		cf = labOrigin * CFrame.new(0, 0.45, 0),
		color = PALETTE.ceramicIvory,
	})
	local labPart = makePart({
		name = "LabConsole",
		parent = labFolder,
		size = Vector3.new(6.5, 3.0, 2.8),
		cf = labOrigin * CFrame.new(0, 2.4, -3.2),
		color = PALETTE.slateFrame,
	})
	makePart({
		name = "LabConsoleScreen",
		parent = labFolder,
		size = Vector3.new(5.4, 1.5, 0.3),
		cf = labOrigin * CFrame.new(0, 3.2, -4.65) * CFrame.Angles(math.rad(18), 0, 0),
		color = PALETTE.cyanArc,
		material = Enum.Material.Neon,
		canCollide = false,
	})
	local vatColors = { { -4.4, PALETTE.cyanArc }, { 4.4, PALETTE.amberWarm } }
	for idx, v in ipairs(vatColors) do
		local vx = v[1] :: number
		local vc = v[2] :: Color3
		makePart({
			name = "FusionVatBase" .. idx,
			parent = labFolder,
			size = Vector3.new(1.0, 4.4, 4.4),
			cf = labOrigin * CFrame.new(vx, 1.4, 1.2) * CFrame.Angles(0, 0, math.rad(90)),
			color = PALETTE.slateFrame,
			shape = Enum.PartType.Cylinder,
		})
		makePart({
			name = "FusionVatGlass" .. idx,
			parent = labFolder,
			size = Vector3.new(5.8, 3.8, 3.8),
			cf = labOrigin * CFrame.new(vx, 4.8, 1.2) * CFrame.Angles(0, 0, math.rad(90)),
			color = PALETTE.glassTint,
			material = Enum.Material.Glass,
			transparency = 0.52,
			shape = Enum.PartType.Cylinder,
			canCollide = false,
		})
		makePart({
			name = "FusionVatCore" .. idx,
			parent = labFolder,
			size = Vector3.new(4.6, 1.6, 1.6),
			cf = labOrigin * CFrame.new(vx, 4.8, 1.2) * CFrame.Angles(0, 0, math.rad(90)),
			color = vc,
			material = Enum.Material.Neon,
			transparency = 0.25,
			shape = Enum.PartType.Cylinder,
			canCollide = false,
		})
	end
	makePart({
		name = "FusionEnergyBridge",
		parent = labFolder,
		size = Vector3.new(9.2, 0.5, 0.9),
		cf = labOrigin * CFrame.new(0, 8.1, 1.2),
		color = PALETTE.borealViolet,
		material = Enum.Material.Neon,
		canCollide = false,
	})
	makePart({
		name = "LabGlassDome",
		parent = labFolder,
		size = Vector3.new(5.6, 5.6, 5.6),
		cf = labOrigin * CFrame.new(0, 5.4, 1.2),
		color = PALETTE.glassTint,
		material = Enum.Material.Glass,
		transparency = 0.62,
		shape = Enum.PartType.Ball,
		canCollide = false,
	})

	addPlazaSign(labPart, "Fusion", 10, PALETTE.cyanArc)
	addInteractable(labPart, "OpenLab", "Fusionner", "Laboratoire de Fusion", 52)

	return labPart, shopPart, weatherStelePart
end

----------------------------------------------------------------------
-- Synchronisation visuelle des socles & améliorations de terrain
----------------------------------------------------------------------

local function applySlotVisualState(pad: BasePart, unlocked: boolean)
	local padDisc = pad:FindFirstChild("SlotDisc")
	local copperTrim = pad:FindFirstChild("SlotCopperTrim")
	local ring = pad:FindFirstChild("SlotRing")
	local mossDisc = pad:FindFirstChild("MossStoneDisc")
	local sprout = pad:FindFirstChild("MossSprout")

	if padDisc and padDisc:IsA("BasePart") then
		padDisc.Color = hex("#F6D6A9")
		padDisc.Transparency = if unlocked then 0 else 1
	end
	if copperTrim and copperTrim:IsA("BasePart") then
		copperTrim.Transparency = if unlocked then 0 else 1
	end
	if ring and ring:IsA("BasePart") then
		ring.Color = PALETTE.sageGlow
		ring.Transparency = if unlocked then 0.25 else 1
	end
	if mossDisc and mossDisc:IsA("BasePart") then
		mossDisc.Transparency = if unlocked then 1 else 0
	end
	if sprout then
		for _, desc in ipairs(sprout:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Transparency = if unlocked then 1 else 0
			end
		end
	end
end

function WorldBuilder.updatePlotSlotVisuals(plotData: any, unlockedSlots: number, dualMutationZone: boolean?)
	if not plotData or not plotData.slotParts then
		return
	end
	for slotIdx, part in pairs(plotData.slotParts) do
		if part and part:IsA("BasePart") then
			local unlocked = slotIdx <= unlockedSlots
			part:SetAttribute("Unlocked", unlocked)
			applySlotVisualState(part, unlocked)
		end
	end
end

function WorldBuilder.updatePlotUpgradesVisuals(plotData: any, profile: any)
	if not plotData or not plotData.folder then
		return
	end
	local upgrades = if profile and type(profile.upgrades) == "table" then profile.upgrades else {}
	local unlockedSlots = tonumber(upgrades.plotSlots) or GameConfig.STARTING_PLOT_SLOTS or 4
	local resonanceLevel = tonumber(upgrades.resonanceLevel) or 0
	local dualMutationZone = upgrades.dualMutationZone == true
	local dualClimate = upgrades.dualClimateIncubator == true

	WorldBuilder.updatePlotSlotVisuals(plotData, unlockedSlots, dualMutationZone)

	local folder: Folder = plotData.folder

	-- 3. resonanceLevel >= 1 : lueur douce progressive dans les conduits de cuivre du terrain
	local conduits = folder:FindFirstChild("CopperConduits")
	if conduits then
		local tRes = math.clamp(resonanceLevel / 10, 0, 1)
		local glowTrans = if resonanceLevel >= 1 then (0.58 - tRes * 0.42) else 0.88
		local glowColor = if resonanceLevel >= 12 then PALETTE.cyanArc else PALETTE.amberWarm:Lerp(PALETTE.warmLamp, tRes * 0.5)
		for _, desc in ipairs(conduits:GetChildren()) do
			if desc:IsA("BasePart") and string.sub(desc.Name, -5) == "_Glow" then
				desc:SetAttribute("BaseTransparency", glowTrans)
				desc:SetAttribute("BaseColor", glowColor)
				if conduits:GetAttribute("ArcLit") ~= true then
					desc.Transparency = glowTrans
					desc.Color = glowColor
				end
			end
		end
	end

	-- 4. dualClimateIncubator == true : double anneau boréal sur la Balise Météo
	local beacon = plotData.weatherBeaconPart
	if beacon and beacon:IsA("BasePart") then
		local bRings = beacon:FindFirstChild("BeaconBorealRings")
		if bRings then
			for _, desc in ipairs(bRings:GetChildren()) do
				if desc:IsA("BasePart") then
					desc.Transparency = if dualClimate then 0.2 else 1
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Construction des 4 Terrains Visitables (64x64 studs — Serre en plein air)
----------------------------------------------------------------------

local function buildPlot(worldFolder: Folder, plotDef: { index: number, nameFr: string, center: Vector3 })
	local plotIndex = plotDef.index
	-- Orientation garantie : local +Z fait face à la place centrale (0, 0, 0)
	local origin = CFrame.lookAt(plotDef.center, Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.pi, 0)

	local folder = Instance.new("Folder")
	folder.Name = "Plot_" .. tostring(plotIndex)
	folder:SetAttribute("PlotIndex", plotIndex)
	folder.Parent = worldFolder

	-- Allée en pierre ivoire reliant la place centrale (r=42) à l'entrée du terrain (r=64)
	local dirToPlot = plotDef.center.Unit
	local walkwayCenter = dirToPlot * 53
	local walkwayCf = CFrame.lookAt(walkwayCenter, plotDef.center)
	makePart({
		name = "Walkway",
		parent = folder,
		size = Vector3.new(10, 0.6, 26),
		cf = walkwayCf * CFrame.new(0, -0.32, 0),
		color = PALETTE.terraceIvory,
	})
	for _, sx in ipairs({ -4.7, 4.7 }) do
		makePart({
			name = "WalkwayBorder",
			parent = folder,
			size = Vector3.new(0.45, 0.18, 24.8),
			cf = walkwayCf * CFrame.new(sx, 0.04, 0),
			color = PALETTE.copper,
			material = Enum.Material.Metal,
			reflectance = 0.2,
			canCollide = false,
		})
	end

	-- Surface 64x64 studs du terrain : prairie douce chaleureuse, dessus exactement à Y = 0
	makePart({
		name = "PlotGround",
		parent = folder,
		size = Vector3.new(64, 1.2, 64),
		cf = origin * CFrame.new(0, -0.6, 0),
		color = PALETTE.meadowSoft,
	})
	-- Bandes de prairie légèrement plus profonde en bordure pour structurer le jardin
	local meadowStripDefs = {
		{ Vector3.new(62, 0.04, 6), Vector3.new(0, 0.01, -28) },
		{ Vector3.new(6, 0.04, 56), Vector3.new(-28, 0.01, 0) },
		{ Vector3.new(6, 0.04, 56), Vector3.new(28, 0.01, 0) },
	}
	for idx, ms in ipairs(meadowStripDefs) do
		makePart({
			name = "MeadowBand_" .. idx,
			parent = folder,
			size = ms[1],
			cf = origin * CFrame.new(ms[2]),
			color = PALETTE.meadowDeep,
			canCollide = false,
			canQuery = false,
			castShadow = false,
		})
	end

	-- Terrasse centrale circulaire en pierre ivoire/crème autour des 4 socles initiaux (#1..#4)
	makePart({
		name = "CentralTerraceRim",
		parent = folder,
		size = Vector3.new(0.08, 29.0, 29.0),
		cf = origin * CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.stoneTrim,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	makePart({
		name = "CentralTerrace",
		parent = folder,
		size = Vector3.new(0.1, 27.6, 27.6),
		cf = origin * CFrame.new(0, 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.terraceIvory,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	-- Allée d'accès dallée de l'entrée (+Z) jusqu'à la terrasse centrale
	makePart({
		name = "EntryPath",
		parent = folder,
		size = Vector3.new(7.4, 0.09, 19.5),
		cf = origin * CFrame.new(0, 0.025, 22.0),
		color = PALETTE.terraceIvory,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})

	-- Conduits de cuivre incrustés au sol reliant les socles initiaux (#1..#4) et intermédiaires vers le centre
	local slotOffsets = GameConfig.PLOT_SLOT_OFFSETS or FALLBACK_SLOT_OFFSETS
	local inc1Offset = Vector3.zero
	local inc2Offset = Vector3.new(0, 0, -21)

	local conduitsFolder = Instance.new("Folder")
	conduitsFolder.Name = "CopperConduits"
	conduitsFolder.Parent = folder

	for sIdx = 1, 4 do
		local off = slotOffsets[sIdx] or FALLBACK_SLOT_OFFSETS[sIdx]
		buildCopperConduit(conduitsFolder, origin, off, inc1Offset, "Conduit_Slot" .. tostring(sIdx), 0.52)
	end
	-- Conduits secondaires plus fins entre socles initiaux (carré conducteur) et vers Zone 2
	buildCopperConduit(conduitsFolder, origin, slotOffsets[1], slotOffsets[2], "Conduit_Pair12", 0.34)
	buildCopperConduit(conduitsFolder, origin, slotOffsets[3], slotOffsets[4], "Conduit_Pair34", 0.34)
	buildCopperConduit(conduitsFolder, origin, slotOffsets[1], slotOffsets[3], "Conduit_Pair13", 0.34)
	buildCopperConduit(conduitsFolder, origin, slotOffsets[2], slotOffsets[4], "Conduit_Pair24", 0.34)
	buildCopperConduit(conduitsFolder, origin, inc1Offset, inc2Offset, "Conduit_Zone2", 0.32)

	-- Bordures basses en pierre claire autour du terrain
	local borderDefs = {
		{ Vector3.new(65.6, 0.7, 1.3), Vector3.new(0, 0.12, -32.2) },
		{ Vector3.new(1.3, 0.7, 65.6), Vector3.new(-32.2, 0.12, 0) },
		{ Vector3.new(1.3, 0.7, 65.6), Vector3.new(32.2, 0.12, 0) },
		-- Bordure avant (+Z) largement ouverte pour l'entrée et le cadrage
		{ Vector3.new(25, 0.7, 1.3), Vector3.new(-20.2, 0.12, 32.2) },
		{ Vector3.new(25, 0.7, 1.3), Vector3.new(20.2, 0.12, 32.2) },
	}
	for idx, b in ipairs(borderDefs) do
		makePart({
			name = "Border" .. idx,
			parent = folder,
			size = b[1],
			cf = origin * CFrame.new(b[2]),
			color = PALETTE.stoneTrim,
		})
	end

	-- 4 Arceaux légers de serre ouverte sur les bords latéraux et arrière (JAMAIS devant la caméra d'arrivée !)
	local greenhouseFolder = Instance.new("Folder")
	greenhouseFolder.Name = "GreenhouseStructure"
	greenhouseFolder.Parent = folder

	buildGreenhouseArch(greenhouseFolder, origin, CFrame.new(-29.2, 0, -6) * CFrame.Angles(0, math.rad(90), 0), 14, 9.5, "GreenhouseArch_LeftBack")
	buildGreenhouseArch(greenhouseFolder, origin, CFrame.new(29.2, 0, -6) * CFrame.Angles(0, math.rad(90), 0), 14, 9.5, "GreenhouseArch_RightBack")
	buildGreenhouseArch(greenhouseFolder, origin, CFrame.new(-14.5, 0, -29.2), 13, 9.2, "GreenhouseArch_RearLeft")
	buildGreenhouseArch(greenhouseFolder, origin, CFrame.new(14.5, 0, -29.2), 13, 9.2, "GreenhouseArch_RearRight")

	-- Petites jardinières & pousses en spirale décoratives le long des bords
	buildPlanter(greenhouseFolder, origin, CFrame.new(-27.2, 0, 18) * CFrame.Angles(0, math.rad(90), 0), "Planter_LeftFront")
	buildPlanter(greenhouseFolder, origin, CFrame.new(27.2, 0, 18) * CFrame.Angles(0, math.rad(90), 0), "Planter_RightFront")
	buildPlanter(greenhouseFolder, origin, CFrame.new(-25.5, 0, -27.2), "Planter_RearLeft")
	buildPlanter(greenhouseFolder, origin, CFrame.new(25.5, 0, -27.2), "Planter_RearRight")

	-- Lanternes de coin douces (ardoise + cuivre + boule chaude)
	for _, cx in ipairs({ -30.8, 30.8 }) do
		for _, cz in ipairs({ -30.8, 30.8 }) do
			makePart({
				name = "CornerPost",
				parent = folder,
				size = Vector3.new(0.7, 4.2, 0.7),
				cf = origin * CFrame.new(cx, 2.1, cz),
				color = PALETTE.slateFrame,
				material = Enum.Material.Metal,
			})
			makePart({
				name = "CornerCap",
				parent = folder,
				size = Vector3.new(1.0, 0.25, 1.0),
				cf = origin * CFrame.new(cx, 4.25, cz),
				color = PALETTE.copper,
				material = Enum.Material.Metal,
				canCollide = false,
			})
			makePart({
				name = "CornerLamp",
				parent = folder,
				size = Vector3.new(1.25, 1.25, 1.25),
				cf = origin * CFrame.new(cx, 4.9, cz),
				color = PALETTE.warmLamp,
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
				canCollide = false,
			})
		end
	end

	-- Point d'apparition décalé à droite pour ne JAMAIS masquer le socle #1 !
	-- L'avatar arrive en (5.5, *, 13.5) orienté vers (-1.5, *, 2.0) : vue trois quarts immédiate sur l'œuf prêt et Brindille.
	local spawnLocalCFrame = CFrame.lookAt(Vector3.new(5.5, 4.0, 13.5), Vector3.new(-1.5, 4.0, 2.0))
	local spawnMarkerLocalCf = CFrame.lookAt(Vector3.new(5.5, 0.1, 13.5), Vector3.new(-1.2, 0.1, 1.5))

	local spawnMarker = makePart({
		name = "PlotSpawnPoint",
		parent = folder,
		size = Vector3.new(3.2, 0.16, 3.2),
		cf = origin * spawnMarkerLocalCf,
		color = PALETTE.terraceIvory,
		transparency = 0.85,
		canCollide = false,
		canQuery = false,
		castShadow = false,
	})
	spawnMarker:SetAttribute("PlotIndex", plotIndex)

	-- Panneau nominatif élégant à l'entrée (décalé loin à droite pour laisser le cadrage totalement dégagé)
	local signPost = makePart({
		name = "PlotSignPost",
		parent = folder,
		size = Vector3.new(0.6, 4.6, 0.6),
		cf = origin * CFrame.new(14.5, 2.3, 29.2),
		color = PALETTE.slateFrame,
		material = Enum.Material.Metal,
	})
	local signBoard = makePart({
		name = "PlotSignBoard",
		parent = folder,
		size = Vector3.new(7.4, 3.1, 0.45),
		cf = origin * CFrame.new(14.5, 4.9, 29.2),
		color = PALETTE.navyPanel,
	})
	signBoard:SetAttribute("PlotIndex", plotIndex)
	signPost:SetAttribute("PlotIndex", plotIndex)
	addInteractable(signBoard, "InspectPlot", "Voir le terrain", plotDef.nameFr, 42)

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "SignGui"
	surfaceGui.Face = Enum.NormalId.Back -- +Z local fait face à la place centrale
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 40
	surfaceGui.LightInfluence = 0
	surfaceGui.Parent = signBoard

	local signBg = Instance.new("Frame")
	signBg.Size = UDim2.fromScale(1, 1)
	signBg.BackgroundColor3 = PALETTE.navyPanel
	signBg.BorderSizePixel = 0
	signBg.Parent = surfaceGui

	local signStroke = Instance.new("UIStroke")
	signStroke.Color = PALETTE.copper
	signStroke.Thickness = 4
	signStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	signStroke.Parent = signBg

	local signLabel = Instance.new("TextLabel")
	signLabel.Name = "OwnerLabel"
	signLabel.Size = UDim2.new(1, -18, 1, -16)
	signLabel.Position = UDim2.new(0, 9, 0, 8)
	signLabel.BackgroundTransparency = 1
	signLabel.Font = Enum.Font.GothamBold
	signLabel.Text = plotDef.nameFr .. "\nTerrain libre"
	signLabel.TextColor3 = PALETTE.ceramicIvory
	signLabel.TextScaled = true
	signLabel.TextWrapped = true
	signLabel.Parent = signBg

	-- 12 Socles d'emplacements (coordonnées exactes GameConfig.PLOT_SLOT_OFFSETS)
	local slotParts: { [number]: BasePart } = {}

	local slotsFolder = Instance.new("Folder")
	slotsFolder.Name = "Slots"
	slotsFolder.Parent = folder

	for slotIndex = 1, 12 do
		local offset = slotOffsets[slotIndex] or FALLBACK_SLOT_OFFSETS[slotIndex]
		local unlockedAtStart = slotIndex <= 4
		-- Repère droit (UpVector = +Y), orienté pour que -Z (visage de la créature) regarde l'entrée du terrain
		local slotCf = origin * CFrame.new(offset + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, math.pi, 0)

		local pad = makePart({
			name = "Slot_" .. tostring(slotIndex),
			parent = slotsFolder,
			size = Vector3.new(5.4, 0.4, 5.4),
			cf = slotCf,
			color = PALETTE.ceramicIvory,
			transparency = 1,
			castShadow = false,
		})
		pad:SetAttribute("PlotIndex", plotIndex)
		pad:SetAttribute("SlotIndex", slotIndex)
		pad:SetAttribute("Unlocked", unlockedAtStart)
		pad:SetAttribute("WorldAction", "SelectSlot")

		-- Socle actif : céramique ivoire avec liseré cuivre & anneau sauge discret
		local padDisc = makePart({
			name = "SlotDisc",
			parent = pad,
			size = Vector3.new(0.38, 5.3, 5.3),
			cf = slotCf * CFrame.Angles(0, 0, math.rad(90)),
			color = PALETTE.ceramicIvory,
			shape = Enum.PartType.Cylinder,
			transparency = if unlockedAtStart then 0 else 1,
			canCollide = false,
			canQuery = false,
		})
		padDisc:SetAttribute("PlotIndex", plotIndex)

		local copperTrim = makePart({
			name = "SlotCopperTrim",
			parent = pad,
			size = Vector3.new(0.16, 5.58, 5.58),
			cf = slotCf * CFrame.new(0, -0.06, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = PALETTE.copper,
			material = Enum.Material.Metal,
			reflectance = 0.24,
			shape = Enum.PartType.Cylinder,
			transparency = if unlockedAtStart then 0 else 1,
			canCollide = false,
			canQuery = false,
			castShadow = false,
		})
		copperTrim:SetAttribute("PlotIndex", plotIndex)

		local ring = makePart({
			name = "SlotRing",
			parent = pad,
			size = Vector3.new(0.08, 5.88, 5.88),
			cf = slotCf * CFrame.new(0, -0.14, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = PALETTE.sageGlow,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
			transparency = if unlockedAtStart then 0.25 else 1,
			canCollide = false,
			canQuery = false,
			castShadow = false,
		})
		ring:SetAttribute("PlotIndex", plotIndex)

		-- État verrouillé (#5..#12) : pierre moussue plate affleurante (#7B9C72, hauteur 0.12) + petite pousse en spirale
		local mossDisc = makePart({
			name = "MossStoneDisc",
			parent = pad,
			size = Vector3.new(0.12, 4.6, 4.6),
			cf = slotCf * CFrame.new(0, -0.14, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = PALETTE.mossStone,
			shape = Enum.PartType.Cylinder,
			transparency = if unlockedAtStart then 1 else 0,
			canCollide = false,
			canQuery = false,
			castShadow = false,
		})
		mossDisc:SetAttribute("PlotIndex", plotIndex)

		local sprout = buildSpiralSprout(pad, slotCf * CFrame.new(0, -0.08, 0), 0.85, "MossSprout")
		if unlockedAtStart then
			for _, desc in ipairs(sprout:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Transparency = 1
				end
			end
		end

		pad:GetAttributeChangedSignal("Unlocked"):Connect(function()
			applySlotVisualState(pad, pad:GetAttribute("Unlocked") == true)
		end)

		addInteractable(pad, "SelectSlot", "Socle " .. slotIndex, "", 12)
		local prompt = pad:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Enabled = false
		end
		local click = pad:FindFirstChildOfClass("ClickDetector")
		if click then
			click.MaxActivationDistance = 48
		end

		slotParts[slotIndex] = pad
	end

	-- Balise Météo locale à (-22, 0, 14) alignée sur ContentTables.json
	local beaconCf = origin * CFrame.new(-22, 0, 14)
	local beaconBase = makePart({
		name = "WeatherBeaconBase",
		parent = folder,
		size = Vector3.new(0.9, 4.4, 4.4),
		cf = beaconCf * CFrame.new(0, 0.45, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.terraceIvory,
		shape = Enum.PartType.Cylinder,
	})
	local weatherBeaconPart = makePart({
		name = "WeatherBeaconTower",
		parent = folder,
		size = Vector3.new(6.4, 0.85, 0.85),
		cf = beaconCf * CFrame.new(0, 4.0, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALETTE.copper,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		reflectance = 0.24,
	})
	makePart({
		name = "WeatherBeaconOrb",
		parent = weatherBeaconPart,
		size = Vector3.new(1.85, 1.85, 1.85),
		cf = beaconCf * CFrame.new(0, 7.8, 0),
		color = PALETTE.cyanArc,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		canCollide = false,
	})
	-- Double anneau boréal sur la Balise Météo (visible dès dualClimateIncubator == true)
	local beaconBoreal = Instance.new("Folder")
	beaconBoreal.Name = "BeaconBorealRings"
	beaconBoreal.Parent = weatherBeaconPart
	for idxR, col in ipairs({ PALETTE.cyanArc, PALETTE.borealViolet }) do
		local tilt = if idxR == 1 then math.rad(24) else math.rad(-24)
		for s = 0, 5 do
			local a = math.rad(s * 60)
			local r = 1.65 + (idxR - 1) * 0.35
			local ringCf = beaconCf * CFrame.new(0, 7.8, 0) * CFrame.Angles(tilt, 0, tilt * 0.5)
			makePart({
				name = "BeaconBorealSeg_" .. idxR .. "_" .. s,
				parent = beaconBoreal,
				size = Vector3.new(0.1, 0.1, 0.9),
				cf = ringCf * CFrame.new(math.cos(a) * r, 0, math.sin(a) * r) * CFrame.Angles(0, -a, 0),
				color = col,
				material = Enum.Material.Neon,
				transparency = 1,
				canCollide = false,
				canQuery = false,
				castShadow = false,
			})
		end
	end

	beaconBase:SetAttribute("PlotIndex", plotIndex)
	weatherBeaconPart:SetAttribute("PlotIndex", plotIndex)
	-- Petit repère local discret posé bas près de la base de la balise
	addCompactLocalMarker(beaconBase, "Balise Météo", Vector3.new(0, 1.4, 0), PALETTE.copper)
	addInteractable(weatherBeaconPart, "OpenWeather", "Météo", "Balise Météo", 42)

	return {
		plotIndex = plotIndex,
		origin = origin,
		spawnLocalCFrame = spawnLocalCFrame,
		folder = folder,
		slotParts = slotParts,
		weatherBeaconPart = weatherBeaconPart,
		signLabel = signLabel,
	}
end

----------------------------------------------------------------------
-- Point d'entrée contractuel : WorldBuilder.buildWorld()
----------------------------------------------------------------------

function WorldBuilder.buildWorld()
	local existing = Workspace:FindFirstChild("MixAMonsterWorld")
	if existing then
		existing:Destroy()
	end

	-- Masque/désactive proprement le Baseplate par défaut sans toucher à Terrain
	local defaultBaseplate = Workspace:FindFirstChild("Baseplate")
	if defaultBaseplate and defaultBaseplate:IsA("BasePart") then
		defaultBaseplate.Transparency = 1
		defaultBaseplate.CanCollide = false
		defaultBaseplate.CanQuery = false
		defaultBaseplate.Locked = true
	end

	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "MixAMonsterWorld"
	worldFolder.Parent = Workspace

	-- Sol prairie douce large sous toute la carte (Y = -1.2 à -3.2)
	makePart({
		name = "MeadowGround",
		parent = worldFolder,
		size = Vector3.new(420, 2.0, 420),
		cf = CFrame.new(0, -2.2, 0),
		color = PALETTE.meadowOuter,
		material = Enum.Material.SmoothPlastic,
		castShadow = false,
	})

	local labPart, shopPart, weatherStelePart = buildCentralPlaza(worldFolder)

	local plots = {}
	for _, def in ipairs(PLOT_DEFINITIONS) do
		plots[def.index] = buildPlot(worldFolder, def)
	end

	return {
		plots = plots,
		labPart = labPart,
		shopPart = shopPart,
		weatherStelePart = weatherStelePart,
		updatePlotSlotVisuals = WorldBuilder.updatePlotSlotVisuals,
		updatePlotUpgradesVisuals = WorldBuilder.updatePlotUpgradesVisuals,
	}
end

return WorldBuilder
