--!strict
--[[
	WorldBuilder.luau
	Construit le monde 3D complet de MixAMonster dans Workspace/MixAMonsterWorld :
	- Place centrale (0, 0, 0) rayon 42 studs : Stèle Météo, Boutique, Laboratoire de Fusion, SpawnLocation
	- 4 Terrains visitables (64x64 studs) aux 4 axes cardinaux orientés face à la place centrale
	- 12 socles par terrain (GameConfig.PLOT_SLOT_OFFSETS), 2 couveuses, balise météo, panneau nominatif, allées lumineuses
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))

local WorldBuilder = {}

----------------------------------------------------------------------
-- Constantes & Helpers
----------------------------------------------------------------------

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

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

local FALLBACK_INCUBATOR_OFFSETS: { [number]: Vector3 } = {
	[1] = Vector3.new(0, 0, 0),
	[2] = Vector3.new(0, 0, -21),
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

local function addFloatingSign(parent: BasePart, text: string, subText: string?, yOffset: number, accentColor: Color3, maxDistance: number?): TextLabel
	local bb = Instance.new("BillboardGui")
	bb.Name = "WorldSign"
	bb.Adornee = parent
	bb.Size = UDim2.fromOffset(230, if subText then 62 else 42)
	bb.StudsOffsetWorldSpace = Vector3.new(0, yOffset, 0)
	bb.MaxDistance = maxDistance or 95
	bb.LightInfluence = 0
	bb.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 28, 42)
	bg.BackgroundTransparency = 0.14
	bg.Parent = bb

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = bg

	local st = Instance.new("UIStroke")
	st.Color = accentColor
	st.Thickness = 2
	st.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Name = "TitleLabel"
	lbl.Size = UDim2.new(1, -12, 0, if subText then 32 else 36)
	lbl.Position = UDim2.new(0, 6, 0, 3)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = text
	lbl.TextColor3 = Color3.fromRGB(248, 250, 252)
	lbl.TextScaled = true
	lbl.Parent = bg

	if subText then
		local sub = Instance.new("TextLabel")
		sub.Name = "SubLabel"
		sub.Size = UDim2.new(1, -12, 0, 20)
		sub.Position = UDim2.new(0, 6, 0, 36)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.GothamMedium
		sub.Text = subText
		sub.TextColor3 = accentColor
		sub.TextScaled = true
		sub.Parent = bg
	end

	return lbl
end

local function addInteractable(part: BasePart, actionName: string, promptAction: string, promptObject: string, maxDist: number?)
	part:SetAttribute("WorldAction", actionName)

	local cd = Instance.new("ClickDetector")
	cd.MaxActivationDistance = maxDist or 48
	cd.Parent = part

	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = promptAction
	pp.ObjectText = promptObject
	pp.HoldDuration = 0
	pp.MaxActivationDistance = math.min(maxDist or 18, 20)
	pp.RequiresLineOfSight = false
	pp.Parent = part
end

----------------------------------------------------------------------
-- Construction de la Place Centrale
----------------------------------------------------------------------

local function buildCentralPlaza(worldFolder: Folder): (BasePart, BasePart, BasePart)
	local plazaFolder = Instance.new("Folder")
	plazaFolder.Name = "CentralPlaza"
	plazaFolder.Parent = worldFolder

	-- Disque principal rayon 42 studs (diamètre 84), dessus exactement à Y = 0
	makePart({
		name = "PlazaFloor",
		parent = plazaFolder,
		size = Vector3.new(1.2, 84, 84),
		cf = CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = hex("#EEF2F7"),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	})
	-- Bordure pierre extérieure rayon 43.5
	makePart({
		name = "PlazaRim",
		parent = plazaFolder,
		size = Vector3.new(0.8, 87, 87),
		cf = CFrame.new(0, -0.65, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = hex("#B8C4D4"),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	})
	-- Anneau décoratif cyan autour du centre
	makePart({
		name = "PlazaCenterRing",
		parent = plazaFolder,
		size = Vector3.new(0.14, 18, 18),
		cf = CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = hex("#DCE3EC"),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
	})

	-- SpawnLocation propre sur la place
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "PlazaSpawn"
	spawnLoc.Size = Vector3.new(8, 0.5, 8)
	spawnLoc.CFrame = CFrame.new(0, 0.25, 22)
	spawnLoc.Color = hex("#DCE3EC")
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
		color = hex("#4A5D75"),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Cylinder,
	})
	local weatherStelePart = makePart({
		name = "WeatherSteleCore",
		parent = steleFolder,
		size = Vector3.new(3.2, 9.5, 3.2),
		cf = CFrame.new(0, 5.8, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = hex("#F5F7FA"),
		material = Enum.Material.SmoothPlastic,
	})
	makePart({
		name = "WeatherOrb",
		parent = steleFolder,
		size = Vector3.new(3.0, 3.0, 3.0),
		cf = CFrame.new(0, 12.2, 0),
		color = hex("#3AD6FF"),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		canCollide = false,
	})
	addFloatingSign(weatherStelePart, "Stèle Météo", "Cycle météo & Balise", 7.8, hex("#3AD6FF"))
	addInteractable(weatherStelePart, "OpenWeather", "Consulter", "Stèle Météo", 45)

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
		color = hex("#EEF2F7"),
	})
	local shopPart = makePart({
		name = "ShopCounter",
		parent = shopFolder,
		size = Vector3.new(11.5, 3.2, 3.6),
		cf = shopOrigin * CFrame.new(0, 2.4, -1.5),
		color = hex("#F5F7FA"),
	})
	makePart({
		name = "ShopCounterAccent",
		parent = shopFolder,
		size = Vector3.new(11.8, 0.45, 3.9),
		cf = shopOrigin * CFrame.new(0, 4.1, -1.5),
		color = hex("#FFAA33"),
		material = Enum.Material.Neon,
		canCollide = false,
	})
	-- Piliers et auvent lumineux
	for _, ox in ipairs({ -5.2, 5.2 }) do
		makePart({
			name = "ShopPillar",
			parent = shopFolder,
			size = Vector3.new(0.8, 8.2, 0.8),
			cf = shopOrigin * CFrame.new(ox, 4.9, -2.5),
			color = hex("#4A5D75"),
		})
	end
	makePart({
		name = "ShopCanopy",
		parent = shopFolder,
		size = Vector3.new(13.2, 0.9, 6.2),
		cf = shopOrigin * CFrame.new(0, 9.2, -1.6) * CFrame.Angles(math.rad(-8), 0, 0),
		color = hex("#4FBF67"),
	})
	-- 3 présentoirs d'œufs décoratifs sur le comptoir
	local displayEggs = {
		{ id = "egg_meadow", x = -3.6 },
		{ id = "egg_storm", x = 0 },
		{ id = "egg_abyss", x = 3.6 },
	}
	for _, d in ipairs(displayEggs) do
		local ok, eggModel = pcall(CreatureVisuals.createEggModel, d.id, d.id == "egg_storm")
		if ok and eggModel then
			eggModel.Name = "Display_" .. d.id
			-- Retire le ClickDetector interne pour rediriger vers la Boutique
			for _, desc in ipairs(eggModel:GetDescendants()) do
				if desc:IsA("ClickDetector") then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc:SetAttribute("WorldAction", "OpenShop")
				end
			end
			eggModel:PivotTo(shopOrigin * CFrame.new(d.x, 4.35, -1.5))
			eggModel.Parent = shopFolder
		end
	end

	addFloatingSign(shopPart, "Boutique d'Œufs", "Œufs • Terrain • Améliorations", 7.8, hex("#FFAA33"))
	addInteractable(shopPart, "OpenShop", "Ouvrir la Boutique", "Boutique", 48)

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
		color = hex("#EEF2F7"),
	})
	local labPart = makePart({
		name = "LabConsole",
		parent = labFolder,
		size = Vector3.new(6.5, 3.0, 2.8),
		cf = labOrigin * CFrame.new(0, 2.4, -3.2),
		color = hex("#4A5D75"),
	})
	makePart({
		name = "LabConsoleScreen",
		parent = labFolder,
		size = Vector3.new(5.4, 1.5, 0.3),
		cf = labOrigin * CFrame.new(0, 3.2, -4.65) * CFrame.Angles(math.rad(18), 0, 0),
		color = hex("#3AD6FF"),
		material = Enum.Material.Neon,
		canCollide = false,
	})
	-- Deux cuves lumineuses de fusion (Parent A cyan, Parent B ambre) + dôme de verre central
	local vatColors = { { -4.4, hex("#3AD6FF") }, { 4.4, hex("#FFAA33") } }
	for idx, v in ipairs(vatColors) do
		local vx = v[1] :: number
		local vc = v[2] :: Color3
		makePart({
			name = "FusionVatBase" .. idx,
			parent = labFolder,
			size = Vector3.new(1.0, 4.4, 4.4),
			cf = labOrigin * CFrame.new(vx, 1.4, 1.2) * CFrame.Angles(0, 0, math.rad(90)),
			color = hex("#4A5D75"),
			shape = Enum.PartType.Cylinder,
		})
		makePart({
			name = "FusionVatGlass" .. idx,
			parent = labFolder,
			size = Vector3.new(5.8, 3.8, 3.8),
			cf = labOrigin * CFrame.new(vx, 4.8, 1.2) * CFrame.Angles(0, 0, math.rad(90)),
			color = hex("#BCEBFF"),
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
	-- Arche énergétique reliant les 2 cuves
	makePart({
		name = "FusionEnergyBridge",
		parent = labFolder,
		size = Vector3.new(9.2, 0.5, 0.9),
		cf = labOrigin * CFrame.new(0, 8.1, 1.2),
		color = hex("#A66BFF"),
		material = Enum.Material.Neon,
		canCollide = false,
	})
	makePart({
		name = "LabGlassDome",
		parent = labFolder,
		size = Vector3.new(5.6, 5.6, 5.6),
		cf = labOrigin * CFrame.new(0, 5.4, 1.2),
		color = hex("#BCEBFF"),
		material = Enum.Material.Glass,
		transparency = 0.62,
		shape = Enum.PartType.Ball,
		canCollide = false,
	})

	addFloatingSign(labPart, "Laboratoire de Fusion", "Prévisualisation exacte & Hybrides", 7.8, hex("#3AD6FF"))
	addInteractable(labPart, "OpenLab", "Ouvrir le Laboratoire", "Laboratoire de Fusion", 52)

	return labPart, shopPart, weatherStelePart
end

----------------------------------------------------------------------
-- Construction des 4 Terrains Visitables (64x64 studs)
----------------------------------------------------------------------

function WorldBuilder.updatePlotSlotVisuals(plotData: any, unlockedSlots: number, dualMutationZone: boolean?)
	if not plotData or not plotData.slotParts then
		return
	end
	for slotIdx, part in pairs(plotData.slotParts) do
		if part and part:IsA("BasePart") then
			local unlocked = slotIdx <= unlockedSlots
			part.Color = if unlocked then hex("#EEF2F7") else hex("#7C8798")
			part.Transparency = if unlocked then 0 else 0.25
			part:SetAttribute("Unlocked", unlocked)
			local ring = part:FindFirstChild("SlotRing")
			if ring and ring:IsA("BasePart") then
				ring.Color = if unlocked then hex("#4FBF67") else hex("#64748B")
				ring.Transparency = if unlocked then 0.2 else 0.65
			end
			local lockTag = part:FindFirstChild("SlotLockGui")
			if lockTag and lockTag:IsA("SurfaceGui") then
				lockTag.Enabled = not unlocked
			end
		end
	end
	if plotData.incubatorParts and plotData.incubatorParts[2] then
		local inc2 = plotData.incubatorParts[2]
		local unlocked2 = dualMutationZone == true
		inc2.Color = if unlocked2 then hex("#A66BFF") else hex("#64748B")
		inc2.Transparency = if unlocked2 then 0 else 0.35
		inc2:SetAttribute("Unlocked", unlocked2)
	end
end

local function buildPlot(worldFolder: Folder, plotDef: { index: number, nameFr: string, center: Vector3 })
	local plotIndex = plotDef.index
	-- Orientation garantie : local +Z fait face à la place centrale (0, 0, 0)
	local origin = CFrame.lookAt(plotDef.center, Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.pi, 0)

	local folder = Instance.new("Folder")
	folder.Name = "Plot_" .. tostring(plotIndex)
	folder:SetAttribute("PlotIndex", plotIndex)
	folder.Parent = worldFolder

	-- Allée lumineuse reliant la place centrale (r=42) à l'entrée du terrain (r=64)
	local dirToPlot = plotDef.center.Unit
	local walkwayCenter = dirToPlot * 53
	local walkwayCf = CFrame.lookAt(walkwayCenter, plotDef.center)
	makePart({
		name = "Walkway",
		parent = folder,
		size = Vector3.new(10, 0.6, 26),
		cf = walkwayCf * CFrame.new(0, -0.32, 0),
		color = hex("#EEF2F7"),
	})
	for _, sx in ipairs({ -4.7, 4.7 }) do
		makePart({
			name = "WalkwayGlow",
			parent = folder,
			size = Vector3.new(0.45, 0.22, 24.5),
			cf = walkwayCf * CFrame.new(sx, 0.04, 0),
			color = hex("#3AD6FF"),
			material = Enum.Material.Neon,
			canCollide = false,
		})
	end

	-- Surface 64x64 studs du terrain (#68C76E clairière lumineuse, dessus à Y = 0)
	makePart({
		name = "PlotGround",
		parent = folder,
		size = Vector3.new(64, 1.2, 64),
		cf = origin * CFrame.new(0, -0.6, 0),
		color = hex("#68C76E"),
	})
	-- Bordures pierre claire (#DCE3EC)
	local borderDefs = {
		{ Vector3.new(66, 0.9, 1.4), Vector3.new(0, 0.1, -32.3) },
		{ Vector3.new(1.4, 0.9, 66), Vector3.new(-32.3, 0.1, 0) },
		{ Vector3.new(1.4, 0.9, 66), Vector3.new(32.3, 0.1, 0) },
		-- Bordure avant (+Z) ouverte au centre pour l'entrée
		{ Vector3.new(26, 0.9, 1.4), Vector3.new(-20, 0.1, 32.3) },
		{ Vector3.new(26, 0.9, 1.4), Vector3.new(20, 0.1, 32.3) },
	}
	for idx, b in ipairs(borderDefs) do
		makePart({
			name = "Border" .. idx,
			parent = folder,
			size = b[1],
			cf = origin * CFrame.new(b[2]),
			color = hex("#DCE3EC"),
		})
	end
	-- Lanternes de coin douces
	for _, cx in ipairs({ -31, 31 }) do
		for _, cz in ipairs({ -31, 31 }) do
			makePart({
				name = "CornerPost",
				parent = folder,
				size = Vector3.new(1.1, 4.5, 1.1),
				cf = origin * CFrame.new(cx, 2.25, cz),
				color = hex("#4A5D75"),
			})
			makePart({
				name = "CornerLamp",
				parent = folder,
				size = Vector3.new(1.5, 1.5, 1.5),
				cf = origin * CFrame.new(cx, 5.0, cz),
				color = hex("#FDE68A"),
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
				canCollide = false,
			})
		end
	end

	-- Marqueur SpawnPoint local (0, 0, 21)
	local spawnMarker = makePart({
		name = "PlotSpawnPoint",
		parent = folder,
		size = Vector3.new(4, 0.2, 4),
		cf = origin * CFrame.new(0, 0.1, 21),
		color = hex("#EEF2F7"),
		transparency = 0.65,
		canCollide = false,
		castShadow = false,
	})
	spawnMarker:SetAttribute("PlotIndex", plotIndex)

	-- Panneau nominatif à l'entrée (décalé à droite pour ne pas masquer la caméra au spawn)
	local signPost = makePart({
		name = "PlotSignPost",
		parent = folder,
		size = Vector3.new(0.8, 5.2, 0.8),
		cf = origin * CFrame.new(12.5, 2.6, 28),
		color = hex("#4A5D75"),
	})
	local signBoard = makePart({
		name = "PlotSignBoard",
		parent = folder,
		size = Vector3.new(8.2, 3.6, 0.5),
		cf = origin * CFrame.new(12.5, 5.4, 28),
		color = hex("#1E293B"),
	})
	signBoard:SetAttribute("PlotIndex", plotIndex)
	signPost:SetAttribute("PlotIndex", plotIndex)
	addInteractable(signBoard, "InspectPlot", "Inspecter le terrain", plotDef.nameFr, 42)

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "SignGui"
	surfaceGui.Face = Enum.NormalId.Back -- +Z local fait face à la place centrale
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 40
	surfaceGui.LightInfluence = 0
	surfaceGui.Parent = signBoard

	local signBg = Instance.new("Frame")
	signBg.Size = UDim2.fromScale(1, 1)
	signBg.BackgroundColor3 = Color3.fromRGB(22, 30, 46)
	signBg.BorderSizePixel = 0
	signBg.Parent = surfaceGui

	local signLabel = Instance.new("TextLabel")
	signLabel.Name = "OwnerLabel"
	signLabel.Size = UDim2.new(1, -16, 1, -16)
	signLabel.Position = UDim2.new(0, 8, 0, 8)
	signLabel.BackgroundTransparency = 1
	signLabel.Font = Enum.Font.GothamBold
	signLabel.Text = plotDef.nameFr .. "\nTerrain libre"
	signLabel.TextColor3 = Color3.fromRGB(248, 250, 252)
	signLabel.TextScaled = true
	signLabel.TextWrapped = true
	signLabel.Parent = signBg

	-- 12 Socles d'emplacements (coordonnées exactes GameConfig.PLOT_SLOT_OFFSETS)
	local slotOffsets = GameConfig.PLOT_SLOT_OFFSETS or FALLBACK_SLOT_OFFSETS
	local slotParts: { [number]: BasePart } = {}

	local slotsFolder = Instance.new("Folder")
	slotsFolder.Name = "Slots"
	slotsFolder.Parent = folder

	for slotIndex = 1, 12 do
		local offset = slotOffsets[slotIndex] or FALLBACK_SLOT_OFFSETS[slotIndex]
		local unlockedAtStart = slotIndex <= 4
		-- Repère droit (UpVector = +Y) et orienté pour que -Z (visage de la créature) regarde l'entrée du terrain
		local slotCf = origin * CFrame.new(offset + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, math.pi, 0)

		local pad = makePart({
			name = "Slot_" .. tostring(slotIndex),
			parent = slotsFolder,
			size = Vector3.new(5.4, 0.4, 5.4),
			cf = slotCf,
			color = if unlockedAtStart then hex("#EEF2F7") else hex("#7C8798"),
			transparency = 1,
			castShadow = false,
		})
		pad:SetAttribute("PlotIndex", plotIndex)
		pad:SetAttribute("SlotIndex", slotIndex)
		pad:SetAttribute("Unlocked", unlockedAtStart)
		pad:SetAttribute("WorldAction", "SelectSlot")

		local padDisc = makePart({
			name = "SlotDisc",
			parent = pad,
			size = Vector3.new(0.4, 5.4, 5.4),
			cf = slotCf * CFrame.Angles(0, 0, math.rad(90)),
			color = if unlockedAtStart then hex("#EEF2F7") else hex("#7C8798"),
			shape = Enum.PartType.Cylinder,
			transparency = if unlockedAtStart then 0 else 0.28,
			canCollide = false,
		})
		padDisc:SetAttribute("PlotIndex", plotIndex)

		local ring = makePart({
			name = "SlotRing",
			parent = pad,
			size = Vector3.new(0.14, 5.8, 5.8),
			cf = slotCf * CFrame.new(0, -0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = if unlockedAtStart then hex("#4FBF67") else hex("#64748B"),
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
			transparency = if unlockedAtStart then 0.2 else 0.65,
			canCollide = false,
			castShadow = false,
		})
		ring:SetAttribute("PlotIndex", plotIndex)

		-- Numéro / cadenas sur le dessus du socle (Face Top car pad est droit)
		local sg = Instance.new("SurfaceGui")
		sg.Name = "SlotLockGui"
		sg.Face = Enum.NormalId.Top
		sg.Enabled = not unlockedAtStart
		sg.LightInfluence = 0
		sg.Parent = pad

		local lockLbl = Instance.new("TextLabel")
		lockLbl.Size = UDim2.fromScale(1, 1)
		lockLbl.BackgroundTransparency = 1
		lockLbl.Font = Enum.Font.GothamBold
		lockLbl.Text = "🔒 #" .. tostring(slotIndex)
		lockLbl.TextColor3 = Color3.fromRGB(226, 232, 240)
		lockLbl.TextScaled = true
		lockLbl.Parent = sg

		-- Synchronise automatiquement le visuel dès que PlotService met à jour l'attribut Unlocked
		pad:GetAttributeChangedSignal("Unlocked"):Connect(function()
			local isUnlocked = pad:GetAttribute("Unlocked") == true
			padDisc.Color = if isUnlocked then hex("#EEF2F7") else hex("#7C8798")
			padDisc.Transparency = if isUnlocked then 0 else 0.28
			ring.Color = if isUnlocked then hex("#4FBF67") else hex("#64748B")
			ring.Transparency = if isUnlocked then 0.2 else 0.65
			sg.Enabled = not isUnlocked
		end)

		local cd = Instance.new("ClickDetector")
		cd.MaxActivationDistance = 48
		cd.Parent = pad

		slotParts[slotIndex] = pad
	end

	-- 2 Couveuses (incubator_1 à (0,0,0), incubator_2 à (0,0,-21))
	local incOffsets = GameConfig.INCUBATOR_OFFSETS or FALLBACK_INCUBATOR_OFFSETS
	local incubatorParts: { [number]: BasePart } = {}

	for incIdx = 1, 2 do
		local incOffset = incOffsets[incIdx] or FALLBACK_INCUBATOR_OFFSETS[incIdx]
		local isMain = (incIdx == 1)
		local incCf = origin * CFrame.new(incOffset) * CFrame.Angles(0, math.pi, 0)

		-- Base droite (UpVector = +Y) pour que PlotService place les œufs verticalement sur le dessus
		local incPad = makePart({
			name = "Incubator_" .. tostring(incIdx),
			parent = folder,
			size = Vector3.new(6.4, 0.7, 6.4),
			cf = incCf * CFrame.new(0, 0.35, 0),
			color = if isMain then hex("#F5F7FA") else hex("#64748B"),
			transparency = 1,
			castShadow = false,
		})
		incPad:SetAttribute("PlotIndex", plotIndex)
		incPad:SetAttribute("IncubatorIndex", incIdx)
		incPad:SetAttribute("Unlocked", isMain)

		local incDisc = makePart({
			name = "IncubatorDisc_" .. tostring(incIdx),
			parent = incPad,
			size = Vector3.new(0.7, 6.4, 6.4),
			cf = incCf * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = if isMain then hex("#F5F7FA") else hex("#64748B"),
			shape = Enum.PartType.Cylinder,
			transparency = if isMain then 0 else 0.35,
			canCollide = false,
		})

		local incGlow = makePart({
			name = "IncubatorGlow_" .. tostring(incIdx),
			parent = incPad,
			size = Vector3.new(0.2, 5.2, 5.2),
			cf = incCf * CFrame.new(0, 0.68, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = if isMain then hex("#FFAA33") else hex("#A66BFF"),
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
			transparency = if isMain then 0.25 else 0.55,
			canCollide = false,
		})

		-- Dôme en verre léger au-dessus de la couveuse
		local incDome = makePart({
			name = "IncubatorDome_" .. tostring(incIdx),
			parent = incPad,
			size = Vector3.new(5.0, 5.0, 5.0),
			cf = incCf * CFrame.new(0, 2.2, 0),
			color = hex("#BCEBFF"),
			material = Enum.Material.Glass,
			transparency = if isMain then 0.72 else 0.85,
			shape = Enum.PartType.Ball,
			canCollide = false,
			castShadow = false,
		})

		if not isMain then
			incPad:GetAttributeChangedSignal("Unlocked"):Connect(function()
				local u = incPad:GetAttribute("Unlocked") == true
				incDisc.Color = if u then hex("#F5F7FA") else hex("#64748B")
				incDisc.Transparency = if u then 0 else 0.35
				incGlow.Transparency = if u then 0.2 else 0.6
				incDome.Transparency = if u then 0.72 else 0.88
			end)
		end

		local att = Instance.new("Attachment")
		att.Name = "IncubatorCenterAttachment"
		att.Position = Vector3.new(0, 1.8, 0)
		att.Parent = incPad

		local labelText = if isMain then "Couveuse Principale" else "Zone de Mutation 2"
		local subText = if isMain then "Éclosion & Arc Conducteur" else "Post-Dc (+Galaxy/+Void)"
		addFloatingSign(incPad, labelText, subText, 5.2, if isMain then hex("#FFAA33") else hex("#A66BFF"), if isMain then 75 else 30)
		addInteractable(incPad, "InteractIncubator", "Utiliser", labelText, 42)

		incubatorParts[incIdx] = incPad
	end

	-- Balise Météo locale à (-22, 0, 14) alignée sur ContentTables.json
	local beaconCf = origin * CFrame.new(-22, 0, 14)
	local beaconBase = makePart({
		name = "WeatherBeaconBase",
		parent = folder,
		size = Vector3.new(1.0, 4.4, 4.4),
		cf = beaconCf * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = hex("#4A5D75"),
		shape = Enum.PartType.Cylinder,
	})
	local weatherBeaconPart = makePart({
		name = "WeatherBeaconTower",
		parent = folder,
		size = Vector3.new(6.8, 0.9, 0.9),
		cf = beaconCf * CFrame.new(0, 4.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = hex("#D9843B"),
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		reflectance = 0.22,
	})
	makePart({
		name = "WeatherBeaconOrb",
		parent = weatherBeaconPart,
		size = Vector3.new(2.0, 2.0, 2.0),
		cf = beaconCf * CFrame.new(0, 8.2, 0),
		color = hex("#3AD6FF"),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		canCollide = false,
	})
	beaconBase:SetAttribute("PlotIndex", plotIndex)
	weatherBeaconPart:SetAttribute("PlotIndex", plotIndex)
	addFloatingSign(weatherBeaconPart, "Balise Météo", "Micro-Orage • Blizzard • Boréale", 6.2, hex("#FFE14D"))
	addInteractable(weatherBeaconPart, "OpenWeather", "Activer la Balise", "Balise Météo", 42)

	return {
		plotIndex = plotIndex,
		origin = origin,
		folder = folder,
		slotParts = slotParts,
		incubatorParts = incubatorParts,
		weatherBeaconPart = weatherBeaconPart,
		signLabel = signLabel,
	}
end

----------------------------------------------------------------------
-- Point d'entrée contractuel : WorldBuilder.buildWorld()
----------------------------------------------------------------------

function WorldBuilder.buildWorld()
	-- Nettoie un ancien MixAMonsterWorld si existant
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

	-- Sol prairie large sous toute la carte (Y = -1.2 à -3.2) pour éviter toute chute hors carte
	makePart({
		name = "MeadowGround",
		parent = worldFolder,
		size = Vector3.new(420, 2.0, 420),
		cf = CFrame.new(0, -2.2, 0),
		color = hex("#57B665"),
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
	}
end

return WorldBuilder
