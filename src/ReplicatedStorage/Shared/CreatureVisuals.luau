--!strict
--[[
	CreatureVisuals.luau
	Modèles 3D stylisés provisoires pour les 12 espèces et 3 œufs de MixAMonster,
	système visuel des 5 mutations cumulables (respectant ArtDirection.md et reducedMotion)
	et étiquettes BillboardGui compactes en français.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local BigInt = require(SharedFolder:WaitForChild("BigInt"))

local CreatureVisuals = {}

----------------------------------------------------------------------
-- Utilitaires couleurs & primitives
----------------------------------------------------------------------

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local SIZE_SCALES: { [string]: number } = {
	Tiny = 0.72,
	Normal = 1.0,
	Titanic = 1.55,
}

local SIZE_LABELS_FR: { [string]: { name: string, color: Color3 } } = {
	Tiny = { name = "Minuscule", color = hex("#6EE7B7") },
	Normal = { name = "Normale", color = hex("#E2E8F0") },
	Titanic = { name = "Titanesque", color = hex("#FBBF24") },
}

local MUTATION_META: { [string]: { nameFr: string, icon: string, color: Color3 } } = {
	Golden = { nameFr = "Doré", icon = "★", color = hex("#F5C542") },
	Frozen = { nameFr = "Givré", icon = "❄", color = hex("#6FD8FF") },
	Electric = { nameFr = "Électrique", icon = "⚡", color = hex("#FFE14D") },
	Galaxy = { nameFr = "Galaxie", icon = "✨", color = hex("#A66BFF") },
	Void = { nameFr = "Néant", icon = "◉", color = hex("#522B7A") },
}

local function saveOriginalAppearance(part: BasePart)
	part:SetAttribute("OrigColor", part.Color)
	part:SetAttribute("OrigMaterial", part.Material.Name)
	part:SetAttribute("OrigReflectance", part.Reflectance)
	part:SetAttribute("OrigTransparency", part.Transparency)
end

local function makePart(props: {
	name: string,
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	reflectance: number?,
	castShadow: boolean?,
	mutationTarget: boolean?,
	mutationAccent: boolean?,
	preserveFace: boolean?,
	meshType: Enum.MeshType?,
	meshScale: Vector3?,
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
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.castShadow ~= nil then
		p.CastShadow = props.castShadow
	else
		p.CastShadow = (p.Material ~= Enum.Material.Neon and p.Transparency < 0.5)
	end

	if props.meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = props.meshType
		if props.meshScale then
			mesh.Scale = props.meshScale
		end
		mesh.Parent = p
	end

	if props.mutationTarget then
		p:SetAttribute("MutationTarget", true)
	end
	if props.mutationAccent then
		p:SetAttribute("MutationAccent", true)
	end
	if props.preserveFace then
		p:SetAttribute("PreserveFace", true)
	end

	saveOriginalAppearance(p)
	p.Parent = props.parent
	return p
end

local function makeWedge(props: {
	name: string,
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	mutationTarget: boolean?,
	mutationAccent: boolean?,
}): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = props.name
	w.Size = props.size
	w.CFrame = props.cf
	w.Color = props.color
	w.Material = props.material or Enum.Material.SmoothPlastic
	w.Transparency = props.transparency or 0
	w.Anchored = true
	w.CanCollide = false
	w.CanQuery = false
	w.CanTouch = false
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.CastShadow = (w.Material ~= Enum.Material.Neon and w.Transparency < 0.5)

	if props.mutationTarget then
		w:SetAttribute("MutationTarget", true)
	end
	if props.mutationAccent then
		w:SetAttribute("MutationAccent", true)
	end

	saveOriginalAppearance(w)
	w.Parent = props.parent
	return w
end

local function makeAttachment(name: string, parent: Instance, pos: Vector3): Attachment
	local att = Instance.new("Attachment")
	att.Name = name
	att.Position = pos
	att.Parent = parent
	return att
end

-- Ajoute des yeux expressifs protégés (`PreserveFace = true`), toujours face à -Z
local function addExpressiveFace(head: Part, headCenter: Vector3, eyeSpreadX: number, eyeYOffset: number, eyeZOffset: number, eyeSize: number, eyeColor: Color3, pupilRingColor: Color3?)
	local function detail(name: string, cf: CFrame, size: Vector3, color: Color3)
		makePart({
			name = name, parent = head.Parent :: Instance, cf = cf, size = size, color = color,
			meshType = Enum.MeshType.Sphere, castShadow = false, preserveFace = true,
		})
	end
	local round = head:FindFirstChildOfClass("SpecialMesh") ~= nil
	local ink = pupilRingColor or eyeColor
	for _, side in {-1, 1} do
		local suffix = if side < 0 then "Left" else "Right"
		local eye = CFrame.new(headCenter + Vector3.new(side*eyeSpreadX, eyeYOffset, -eyeZOffset))
			* CFrame.Angles(0, if round then -side*0.36 else 0, 0)
		detail("Eye"..suffix, eye, Vector3.new(1.13,1.35,0.65)*eyeSize, ink)
		detail("EyeHighlight"..suffix, eye*CFrame.new(-0.06,0.075,-eyeSize*0.3), Vector3.new(0.13,0.14,0.075), Color3.new(1,1,1))
		detail("EyeHighlightSmall"..suffix, eye*CFrame.new(0.06,-0.072,-eyeSize*0.3), Vector3.new(0.058,0.058,0.03), eyeColor:Lerp(Color3.new(1,1,1),0.72))
		local cheek = eye*CFrame.new(side*0.14,-eyeSize*0.75,if round then 0.1 else -0.02)
		detail("Cheek"..suffix, cheek, Vector3.new(0.29,0.13,0.11), hex("#FF907E"))
		local smile = CFrame.new(headCenter + Vector3.new(side*0.07,-0.15,-head.Size.Z*0.5))
		detail("Smile"..suffix, smile*CFrame.Angles(0,0,side*0.37), Vector3.new(0.18,0.065,0.065), hex("#442535"))
	end
end

----------------------------------------------------------------------
-- Construction des 12 espèces (silhouettes distinctes, empreinte Normal <= 4.0 studs)
----------------------------------------------------------------------

type SpeciesBuildResult = {
	body: Part,
	head: Part,
	height: number,
	width: number,
	depth: number,
	headTopPos: Vector3,
	hornLeftPos: Vector3,
	hornRightPos: Vector3,
	bodyCenter: Vector3,
}

local SPECIES_BUILDERS: { [string]: (model: Model, features: Folder) -> SpeciesBuildResult } = {}

-- 1. BRINDILLE (Base flora) : bourgeon-tronc rond à deux feuilles en V
SPECIES_BUILDERS.brindille = function(model, features)
	local bark = hex("#8C5E3C")
	local leaf = hex("#4FBF67")
	local bud = hex("#A3E65E")
	local cream = hex("#F2EAD3")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.2, 1.55, 2.2),
		cf = CFrame.new(0, 1.05, 0),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "Belly",
		parent = features,
		size = Vector3.new(1.5, 1.15, 1.2),
		cf = CFrame.new(0, 1.0, -0.62),
		color = cream,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- 4 petites pattes rondes en bois
	for _, ox in ipairs({ -0.62, 0.62 }) do
		for _, oz in ipairs({ -0.52, 0.52 }) do
			makePart({
				name = "Foot",
				parent = features,
				size = Vector3.new(0.55, 0.58, 0.55),
				cf = CFrame.new(ox, 0.29, oz) * CFrame.Angles(0, 0, math.rad(90)),
				color = bark,
				shape = Enum.PartType.Cylinder,
				mutationTarget = true,
			})
		end
	end
	local headCenter = Vector3.new(0, 2.1, -0.08)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.9, 1.55, 1.85),
		cf = CFrame.new(headCenter),
		color = leaf,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.42, 0.05, 0.85, 0.32, hex("#2A1F1A"))

	-- Double feuille épaisse en V sur la tête
	makePart({
		name = "LeafLeft",
		parent = features,
		size = Vector3.new(1.25, 0.22, 0.72),
		cf = CFrame.new(-0.62, 3.05, 0) * CFrame.Angles(0, math.rad(15), math.rad(38)),
		color = leaf,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	makePart({
		name = "LeafRight",
		parent = features,
		size = Vector3.new(1.25, 0.22, 0.72),
		cf = CFrame.new(0.62, 3.05, 0) * CFrame.Angles(0, math.rad(-15), math.rad(-38)),
		color = bud,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- Petite tige-queue avec bourgeon
	makePart({
		name = "TailStem",
		parent = features,
		size = Vector3.new(0.28, 0.75, 0.28),
		cf = CFrame.new(0, 1.25, 1.15) * CFrame.Angles(math.rad(-35), 0, 0),
		color = bark,
		mutationTarget = true,
	})
	makePart({
		name = "TailBud",
		parent = features,
		size = Vector3.new(0.5, 0.5, 0.5),
		cf = CFrame.new(0, 1.62, 1.38),
		color = bud,
		shape = Enum.PartType.Ball,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 3.4,
		width = 2.6,
		depth = 2.8,
		headTopPos = Vector3.new(0, 1.05, 0),
		hornLeftPos = Vector3.new(-0.85, 0.65, 0),
		hornRightPos = Vector3.new(0.85, 0.65, 0),
		bodyCenter = Vector3.new(0, 1.3, 0),
	}
end

-- 2. BRAISON (Base ember) : cœur de braise crépitant avec crête 3 flammes
SPECIES_BUILDERS.braison = function(model, features)
	local emberRed = hex("#E84A2F")
	local flameOrg = hex("#FF8A2B")
	local flameYel = hex("#FFD447")
	local charcoal = hex("#3D2D30")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.1, 1.8, 2.2),
		cf = CFrame.new(0, 1.2, 0.08) * CFrame.Angles(math.rad(-8), 0, 0),
		color = emberRed,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Plastron charbon & fissure de braise
	makePart({
		name = "Plastron",
		parent = features,
		size = Vector3.new(1.35, 1.2, 0.85),
		cf = CFrame.new(0, 1.12, -0.78),
		color = charcoal,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "EmberCore",
		parent = features,
		size = Vector3.new(0.65, 0.55, 0.3),
		cf = CFrame.new(0, 1.15, -1.12),
		color = flameYel,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- 2 jambes trapues
	for _, ox in ipairs({ -0.65, 0.65 }) do
		makePart({
			name = "Leg",
			parent = features,
			size = Vector3.new(0.65, 0.75, 0.8),
			cf = CFrame.new(ox, 0.38, -0.05),
			color = charcoal,
			meshType = Enum.MeshType.Sphere,
			mutationTarget = true,
		})
	end
	local headCenter = Vector3.new(0, 2.35, -0.2)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.9, 1.65, 1.85),
		cf = CFrame.new(headCenter),
		color = emberRed,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.42, 0.04, 0.86, 0.34, flameYel, charcoal)

	-- 2 petites cornes charbon
	for _, sx in ipairs({ -1, 1 }) do
		makeWedge({
			name = sx < 0 and "HornLeft" or "HornRight",
			parent = features,
			size = Vector3.new(0.32, 0.65, 0.38),
			cf = CFrame.new(sx * 0.68, 3.05, -0.1) * CFrame.Angles(0, 0, math.rad(-sx * 24)),
			color = charcoal,
			mutationAccent = true,
		})
	end
	-- Crête 3 flammes Neon
	makeWedge({
		name = "FlameCrestMid",
		parent = features,
		size = Vector3.new(0.45, 0.95, 0.55),
		cf = CFrame.new(0, 3.45, -0.15),
		color = flameYel,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	makeWedge({
		name = "FlameCrestFront",
		parent = features,
		size = Vector3.new(0.38, 0.68, 0.45),
		cf = CFrame.new(0, 3.22, -0.58) * CFrame.Angles(math.rad(-20), 0, 0),
		color = flameOrg,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	makeWedge({
		name = "FlameCrestBack",
		parent = features,
		size = Vector3.new(0.38, 0.72, 0.45),
		cf = CFrame.new(0, 3.2, 0.32) * CFrame.Angles(math.rad(22), 0, 0),
		color = flameOrg,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	-- Queue flamme
	makePart({
		name = "TailBase",
		parent = features,
		size = Vector3.new(0.55, 0.55, 1.0),
		cf = CFrame.new(0, 1.0, 1.25) * CFrame.Angles(math.rad(25), 0, 0),
		color = emberRed,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "TailFlame",
		parent = features,
		size = Vector3.new(0.65, 0.9, 0.65),
		cf = CFrame.new(0, 1.48, 1.72),
		color = flameOrg,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 3.8,
		width = 2.6,
		depth = 3.4,
		headTopPos = Vector3.new(0, 1.25, 0),
		hornLeftPos = Vector3.new(-0.75, 0.75, 0),
		hornRightPos = Vector3.new(0.75, 0.75, 0),
		bodyCenter = Vector3.new(0, 1.4, 0),
	}
end

-- 3. PINFLAMME (Hybride T1 flora_ember) : héritage immédiat Brindille (2 grandes feuilles en V) + Braison (pomme de pin braise + flamme)
SPECIES_BUILDERS.pinflamme = function(model, features)
	local bark = hex("#8C5E3C")
	local leaf = hex("#4FBF67")
	local bud = hex("#A3E65E")
	local emberRed = hex("#E84A2F")
	local flameOrg = hex("#FF8A2B")
	local flameYel = hex("#FFD447")
	local charcoal = hex("#3D2D30")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.55, 2.3, 2.45),
		cf = CFrame.new(0, 1.5, 0),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Écailles de pomme de pin boisée traversées par deux rainures de braises incandescentes (héritage Braison)
	makePart({
		name = "PineScaleRing1",
		parent = features,
		size = Vector3.new(2.8, 0.52, 2.7),
		cf = CFrame.new(0, 1.08, 0),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "EmberGroove1",
		parent = features,
		size = Vector3.new(2.62, 0.3, 2.52),
		cf = CFrame.new(0, 1.48, 0),
		color = emberRed,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	makePart({
		name = "PineScaleRing2",
		parent = features,
		size = Vector3.new(2.45, 0.48, 2.35),
		cf = CFrame.new(0, 1.88, 0),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "EmberGroove2",
		parent = features,
		size = Vector3.new(2.15, 0.24, 2.08),
		cf = CFrame.new(0, 2.18, 0),
		color = flameOrg,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- Cœur de braise frontal (clin d'œil direct au plastron de Braison)
	makePart({
		name = "EmberChestPlate",
		parent = features,
		size = Vector3.new(1.05, 0.9, 0.55),
		cf = CFrame.new(0, 1.45, -1.05),
		color = charcoal,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "EmberChestCore",
		parent = features,
		size = Vector3.new(0.55, 0.48, 0.28),
		cf = CFrame.new(0, 1.48, -1.24),
		color = flameYel,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- Pieds robustes en bois
	for _, ox in ipairs({ -0.75, 0.75 }) do
		makePart({
			name = "Foot",
			parent = features,
			size = Vector3.new(0.75, 0.65, 0.9),
			cf = CFrame.new(ox, 0.33, -0.05),
			color = bark,
			meshType = Enum.MeshType.Sphere,
			mutationTarget = true,
		})
	end
	-- Collerette de 4 feuilles vertes de Brindille
	for i = 0, 3 do
		local ang = math.rad(i * 90 + 45)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		makePart({
			name = "CollarLeaf" .. i,
			parent = features,
			size = Vector3.new(1.18, 0.22, 0.72),
			cf = CFrame.lookAt(Vector3.new(0, 2.46, 0) + dir * 1.1, Vector3.new(0, 2.25, 0) + dir * 2.2),
			color = if i % 2 == 0 then leaf else bud,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 2.98, -0.08)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.95, 1.55, 1.9),
		cf = CFrame.new(headCenter),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.44, 0.02, 0.88, 0.34, flameYel, hex("#2A1F1A"))

	-- Deux grandes feuilles vertes en V emblématiques de Brindille encadrant la flamme
	makePart({
		name = "BrindilleLeafLeft",
		parent = features,
		size = Vector3.new(1.48, 0.24, 0.82),
		cf = CFrame.new(-0.98, 3.82, -0.04) * CFrame.Angles(0, math.rad(14), math.rad(42)),
		color = leaf,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	makePart({
		name = "BrindilleLeafRight",
		parent = features,
		size = Vector3.new(1.48, 0.24, 0.82),
		cf = CFrame.new(0.98, 3.82, -0.04) * CFrame.Angles(0, math.rad(-14), math.rad(-42)),
		color = bud,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})

	-- Panache de flamme vive de Braison couronnant le sommet entre les 2 feuilles en V
	makePart({
		name = "FlamePlumeBase",
		parent = features,
		size = Vector3.new(1.05, 0.92, 1.05),
		cf = CFrame.new(0, 3.92, -0.05),
		color = flameOrg,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	makeWedge({
		name = "FlamePlumeTip",
		parent = features,
		size = Vector3.new(0.68, 0.95, 0.68),
		cf = CFrame.new(0, 4.44, -0.05),
		color = flameYel,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	-- Queue-pomme de pin lanterne
	makePart({
		name = "LanternTail",
		parent = features,
		size = Vector3.new(0.72, 0.85, 0.72),
		cf = CFrame.new(0, 1.45, 1.55),
		color = flameOrg,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 4.7,
		width = 3.2,
		depth = 3.4,
		headTopPos = Vector3.new(0, 1.4, 0),
		hornLeftPos = Vector3.new(-0.92, 0.68, 0),
		hornRightPos = Vector3.new(0.92, 0.68, 0),
		bodyCenter = Vector3.new(0, 1.65, 0),
	}
end

-- 4. VOLTINE (Base volt, CONDUCTEUR) : créature vive à 2 grandes cornes conductrices en cuivre
SPECIES_BUILDERS.voltine = function(model, features)
	local voltYel = hex("#FFE14D")
	local cyanArc = hex("#3AD6FF")
	local slate = hex("#2A3347")
	local copper = hex("#D9843B")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(1.75, 1.9, 1.85),
		cf = CFrame.new(0, 1.25, 0),
		color = voltYel,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Bande isolante ardoise au torse
	makePart({
		name = "SlateBand",
		parent = features,
		size = Vector3.new(1.82, 0.45, 1.9),
		cf = CFrame.new(0, 1.0, 0),
		color = slate,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Pattes ardoise
	for _, ox in ipairs({ -0.58, 0.58 }) do
		makePart({
			name = "Paw",
			parent = features,
			size = Vector3.new(0.55, 0.65, 0.75),
			cf = CFrame.new(ox, 0.32, -0.08),
			color = slate,
			meshType = Enum.MeshType.Sphere,
			mutationTarget = true,
		})
	end
	local headCenter = Vector3.new(0, 2.45, -0.1)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.8, 1.55, 1.75),
		cf = CFrame.new(headCenter),
		color = voltYel,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.4, 0.04, 0.82, 0.33, slate)

	-- 2 longues cornes-antennes paratonnerres en cuivre + sphères cyan Neon
	for _, sx in ipairs({ -1, 1 }) do
		local rodCf = CFrame.new(sx * 0.72, 3.45, 0) * CFrame.Angles(0, 0, math.rad(-sx * 24))
		makePart({
			name = sx < 0 and "ConductorHornLeft" or "ConductorHornRight",
			parent = features,
			size = Vector3.new(1.35, 0.24, 0.24),
			cf = rodCf * CFrame.Angles(0, 0, math.rad(90)),
			color = copper,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			reflectance = 0.2,
			mutationAccent = true,
		})
		makePart({
			name = sx < 0 and "ConductorTipLeft" or "ConductorTipRight",
			parent = features,
			size = Vector3.new(0.45, 0.45, 0.45),
			cf = CFrame.new(sx * 1.0, 4.08, 0),
			color = cyanArc,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			mutationAccent = true,
		})
	end
	-- Queue éclair en Z
	makePart({
		name = "TailBolt1",
		parent = features,
		size = Vector3.new(0.28, 0.85, 0.34),
		cf = CFrame.new(0, 1.3, 1.15) * CFrame.Angles(math.rad(-40), 0, 0),
		color = voltYel,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	makePart({
		name = "TailBolt2",
		parent = features,
		size = Vector3.new(0.28, 0.9, 0.34),
		cf = CFrame.new(0, 1.85, 1.48) * CFrame.Angles(math.rad(30), 0, 0),
		color = cyanArc,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 4.2,
		width = 2.6,
		depth = 3.0,
		headTopPos = Vector3.new(0, 1.15, 0),
		hornLeftPos = Vector3.new(-1.0, 1.62, 0.1),
		hornRightPos = Vector3.new(1.0, 1.62, 0.1),
		bodyCenter = Vector3.new(0, 1.4, 0),
	}
end

-- 5. GIVREAU (Base frost) : cristal de givre rond à collerette de glaçons
SPECIES_BUILDERS.givreau = function(model, features)
	local iceBlue = hex("#6FD8FF")
	local snow = hex("#EDF8FF")
	local indigo = hex("#3B6FA8")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.4, 1.95, 2.3),
		cf = CFrame.new(0, 1.15, 0),
		color = snow,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "FrostBelly",
		parent = features,
		size = Vector3.new(1.65, 1.35, 1.1),
		cf = CFrame.new(0, 1.05, -0.78),
		color = iceBlue,
		material = Enum.Material.Ice,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	for _, ox in ipairs({ -0.68, 0.68 }) do
		makePart({
			name = "Foot",
			parent = features,
			size = Vector3.new(0.68, 0.45, 0.85),
			cf = CFrame.new(ox, 0.23, -0.1),
			color = indigo,
			meshType = Enum.MeshType.Sphere,
			mutationTarget = true,
		})
	end
	local headCenter = Vector3.new(0, 2.35, -0.05)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(2.0, 1.6, 1.9),
		cf = CFrame.new(headCenter),
		color = snow,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.44, 0.04, 0.88, 0.32, indigo)

	-- Petites oreilles rondes
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = "Ear",
			parent = features,
			size = Vector3.new(0.55, 0.55, 0.45),
			cf = CFrame.new(sx * 0.78, 3.05, 0),
			color = snow,
			shape = Enum.PartType.Ball,
			mutationTarget = true,
		})
	end
	-- Collerette de 5 cristaux de glace facettés
	for i = 0, 4 do
		local ang = math.rad(i * 72 + 18)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		makeWedge({
			name = "IceCollar" .. i,
			parent = features,
			size = Vector3.new(0.42, 0.95, 0.55),
			cf = CFrame.lookAt(Vector3.new(0, 1.98, 0) + dir * 1.15, Vector3.new(0, 1.65, 0) + dir * 2.2),
			color = iceBlue,
			material = Enum.Material.Ice,
			transparency = 0.18,
			mutationAccent = true,
		})
	end
	-- Crête dorsale de 3 glaçons
	for i = 1, 3 do
		makeWedge({
			name = "DorsalCrystal" .. i,
			parent = features,
			size = Vector3.new(0.36, 0.75 + (i == 2 and 0.25 or 0), 0.45),
			cf = CFrame.new(0, 2.95 - i * 0.45, 0.75 + i * 0.25) * CFrame.Angles(math.rad(35), 0, 0),
			color = iceBlue,
			material = Enum.Material.Ice,
			transparency = 0.15,
			mutationAccent = true,
		})
	end

	return {
		body = body,
		head = head,
		height = 3.5,
		width = 2.9,
		depth = 2.9,
		headTopPos = Vector3.new(0, 0.95, 0),
		hornLeftPos = Vector3.new(-0.9, 0.65, 0),
		hornRightPos = Vector3.new(0.9, 0.65, 0),
		bodyCenter = Vector3.new(0, 1.4, 0),
	}
end

-- 6. FERROC (Base mineral, CONDUCTEUR) : golem aimanté à bornes cuivre sur les épaules
SPECIES_BUILDERS.ferroc = function(model, features)
	local basalt = hex("#545B69")
	local slateLight = hex("#8690A2")
	local amber = hex("#FF9F38")
	local copper = hex("#D47A3A")
	local pyrite = hex("#E8B84B")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.3, 2.0, 1.9),
		cf = CFrame.new(0, 1.65, 0),
		color = basalt,
		material = Enum.Material.Slate,
		mutationTarget = true,
	})
	-- Cœur ambre lumineux
	makePart({
		name = "AmberCore",
		parent = features,
		size = Vector3.new(0.85, 0.85, 0.25),
		cf = CFrame.new(0, 1.68, -0.92) * CFrame.Angles(0, 0, math.rad(45)),
		color = amber,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	-- Jambes bloc
	for _, ox in ipairs({ -0.68, 0.68 }) do
		makePart({
			name = "Leg",
			parent = features,
			size = Vector3.new(0.72, 0.85, 0.9),
			cf = CFrame.new(ox, 0.43, 0),
			color = basalt,
			material = Enum.Material.Slate,
			mutationTarget = true,
		})
	end
	-- Épaules / Poings aimantés flottants
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = sx < 0 and "ArmLeft" or "ArmRight",
			parent = features,
			size = Vector3.new(0.75, 1.25, 0.8),
			cf = CFrame.new(sx * 1.58, 1.52, -0.1),
			color = slateLight,
			material = Enum.Material.Slate,
			mutationTarget = true,
		})
		-- Bornes conductrices cuivre poli sur les épaules
		makePart({
			name = sx < 0 and "ConductorPoleLeft" or "ConductorPoleRight",
			parent = features,
			size = Vector3.new(1.15, 0.42, 0.42),
			cf = CFrame.new(sx * 1.05, 3.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = copper,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			reflectance = 0.25,
			mutationAccent = true,
		})
		makePart({
			name = sx < 0 and "ConductorCapLeft" or "ConductorCapRight",
			parent = features,
			size = Vector3.new(0.52, 0.52, 0.52),
			cf = CFrame.new(sx * 1.05, 3.68, 0),
			color = pyrite,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 2.85, -0.12)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.55, 1.1, 1.45),
		cf = CFrame.new(headCenter),
		color = slateLight,
		material = Enum.Material.Slate,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.38, 0.04, 0.72, 0.3, amber, hex("#232833"))

	return {
		body = body,
		head = head,
		height = 3.9,
		width = 3.9,
		depth = 2.6,
		headTopPos = Vector3.new(0, 0.85, 0),
		hornLeftPos = Vector3.new(-1.05, 0.83, 0.12),
		hornRightPos = Vector3.new(1.05, 0.83, 0.12),
		bodyCenter = Vector3.new(0, 1.65, 0),
	}
end

-- 7. LUMELLE (Base ether) : lanterne d'éther flottante avec voiles et croissants dorés
SPECIES_BUILDERS.lumelle = function(model, features)
	local lavender = hex("#A66BFF")
	local pink = hex("#FF8CE0")
	local starGold = hex("#FDE68A")
	local pearl = hex("#F4EEFF")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(1.75, 1.9, 1.75),
		cf = CFrame.new(0, 1.7, 0),
		color = lavender,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Voiles rose nébuleuse latéraux
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = sx < 0 and "VeilLeft" or "VeilRight",
			parent = features,
			size = Vector3.new(0.24, 1.45, 0.95),
			cf = CFrame.new(sx * 1.12, 1.58, 0.1) * CFrame.Angles(0, 0, math.rad(sx * 24)),
			color = pink,
			material = Enum.Material.Glass,
			transparency = 0.25,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 2.85, -0.05)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.65, 1.45, 1.6),
		cf = CFrame.new(headCenter),
		color = pearl,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.38, 0.04, 0.78, 0.32, hex("#3F2E78"))

	-- 2 croissants dorés flottants + anneau dorsal
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = sx < 0 and "CrescentLeft" or "CrescentRight",
			parent = features,
			size = Vector3.new(0.32, 0.92, 0.32),
			cf = CFrame.new(sx * 1.18, 3.05, 0) * CFrame.Angles(0, 0, math.rad(-sx * 22)),
			color = starGold,
			material = Enum.Material.Neon,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
	end
	makePart({
		name = "StarHalo",
		parent = features,
		size = Vector3.new(1.9, 1.9, 0.16),
		cf = CFrame.new(0, 2.7, 0.95),
		color = starGold,
		material = Enum.Material.Neon,
		transparency = 0.35,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 3.9,
		width = 2.8,
		depth = 2.6,
		headTopPos = Vector3.new(0, 0.95, 0),
		hornLeftPos = Vector3.new(-1.1, 0.35, 0),
		hornRightPos = Vector3.new(1.1, 0.35, 0),
		bodyCenter = Vector3.new(0, 1.85, 0),
	}
end

-- 8. FOUDROCHE (Hybride T1 volt_mineral, CONDUCTEUR) : golem paratonnerre aux fentes plasma cyan
SPECIES_BUILDERS.foudroche = function(model, features)
	local basalt = hex("#545B69")
	local slateLight = hex("#8690A2")
	local cyanArc = hex("#3AD6FF")
	local voltYel = hex("#FFE14D")
	local copper = hex("#D9843B")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.6, 2.25, 2.1),
		cf = CFrame.new(0, 1.95, 0),
		color = basalt,
		material = Enum.Material.Slate,
		mutationTarget = true,
	})
	-- Fentes électriques cyan
	makePart({
		name = "PlasmaFissureH",
		parent = features,
		size = Vector3.new(2.7, 0.25, 2.18),
		cf = CFrame.new(0, 1.95, 0),
		color = cyanArc,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	makePart({
		name = "PlasmaFissureV",
		parent = features,
		size = Vector3.new(0.28, 1.75, 2.18),
		cf = CFrame.new(0, 1.95, 0),
		color = voltYel,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	-- Jambes & Bras rocheux en lévitation légère
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = "Leg",
			parent = features,
			size = Vector3.new(0.82, 0.95, 0.95),
			cf = CFrame.new(sx * 0.78, 0.5, 0),
			color = basalt,
			material = Enum.Material.Slate,
			mutationTarget = true,
		})
		makePart({
			name = "FloatingArm",
			parent = features,
			size = Vector3.new(0.82, 1.45, 0.85),
			cf = CFrame.new(sx * 1.62, 1.9, -0.1),
			color = slateLight,
			material = Enum.Material.Slate,
			mutationTarget = true,
		})
		-- Double antenne paratonnerre en Z
		makePart({
			name = sx < 0 and "ConductorSpireLeft" or "ConductorSpireRight",
			parent = features,
			size = Vector3.new(1.5, 0.34, 0.34),
			cf = CFrame.new(sx * 1.25, 3.65, 0) * CFrame.Angles(0, 0, math.rad(90 - sx * 18)),
			color = copper,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			reflectance = 0.25,
			mutationAccent = true,
		})
		makePart({
			name = sx < 0 and "ConductorOrbLeft" or "ConductorOrbRight",
			parent = features,
			size = Vector3.new(0.55, 0.55, 0.55),
			cf = CFrame.new(sx * 1.48, 4.42, 0),
			color = voltYel,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 3.35, -0.12)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.7, 1.25, 1.55),
		cf = CFrame.new(headCenter),
		color = slateLight,
		material = Enum.Material.Slate,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.42, 0.04, 0.78, 0.34, cyanArc, hex("#1D2432"))

	-- Queue éclair rigide
	makePart({
		name = "LightningTail",
		parent = features,
		size = Vector3.new(0.32, 1.15, 0.36),
		cf = CFrame.new(0, 1.85, 1.45) * CFrame.Angles(math.rad(-35), 0, 0),
		color = voltYel,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 4.7,
		width = 3.9,
		depth = 3.2,
		headTopPos = Vector3.new(0, 0.95, 0),
		hornLeftPos = Vector3.new(-1.48, 1.07, 0.12),
		hornRightPos = Vector3.new(1.48, 1.07, 0.12),
		bodyCenter = Vector3.new(0, 2.0, 0),
	}
end

-- 9. VAPEURIX (Hybride T1 ember_frost) : geyser cristallin aux nuages de vapeur sculptés
SPECIES_BUILDERS.vapeurix = function(model, features)
	local emberRed = hex("#E84A2F")
	local flameOrg = hex("#FF8A2B")
	local iceBlue = hex("#6FD8FF")
	local steamWhite = hex("#EDF8FF")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.25, 2.15, 2.3),
		cf = CFrame.new(0, 1.45, 0),
		color = emberRed,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	makePart({
		name = "HotCore",
		parent = features,
		size = Vector3.new(1.15, 1.15, 0.65),
		cf = CFrame.new(0, 1.42, -0.92),
		color = flameOrg,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	for _, ox in ipairs({ -0.68, 0.68 }) do
		makePart({
			name = "Leg",
			parent = features,
			size = Vector3.new(0.68, 0.72, 0.85),
			cf = CFrame.new(ox, 0.36, -0.05),
			color = emberRed,
			meshType = Enum.MeshType.Sphere,
			mutationTarget = true,
		})
	end
	local headCenter = Vector3.new(0, 2.85, -0.15)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.9, 1.55, 1.85),
		cf = CFrame.new(headCenter),
		color = emberRed,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.42, 0.04, 0.88, 0.34, hex("#A5F3E8"), hex("#3D2D30"))

	-- Collerette de cristaux de glace + crête glacée
	for i = 0, 4 do
		local ang = math.rad(i * 72 + 18)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		makeWedge({
			name = "FrostSpike" .. i,
			parent = features,
			size = Vector3.new(0.38, 0.95, 0.48),
			cf = CFrame.lookAt(Vector3.new(0, 2.35, 0) + dir * 1.15, Vector3.new(0, 2.6, 0) + dir * 2.1),
			color = iceBlue,
			material = Enum.Material.Ice,
			transparency = 0.16,
			mutationAccent = true,
		})
	end
	-- Nuages de vapeur sculptés aux épaules et queue
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = "SteamCloudMain" .. (sx < 0 and "L" or "R"),
			parent = features,
			size = Vector3.new(1.05, 0.88, 0.95),
			cf = CFrame.new(sx * 1.38, 2.35, 0.12),
			color = steamWhite,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
		makePart({
			name = "SteamCloudPuff" .. (sx < 0 and "L" or "R"),
			parent = features,
			size = Vector3.new(0.72, 0.65, 0.72),
			cf = CFrame.new(sx * 1.58, 2.85, 0.25),
			color = steamWhite,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
	end
	makePart({
		name = "SteamTail",
		parent = features,
		size = Vector3.new(0.95, 0.95, 1.05),
		cf = CFrame.new(0, 1.65, 1.55),
		color = steamWhite,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 4.2,
		width = 3.8,
		depth = 3.4,
		headTopPos = Vector3.new(0, 1.05, 0),
		hornLeftPos = Vector3.new(-1.1, 0.55, 0),
		hornRightPos = Vector3.new(1.1, 0.55, 0),
		bodyCenter = Vector3.new(0, 1.6, 0),
	}
end

-- 10. SYLVAMP (Hybride T1 flora_ether) : lanterne forestière flottante
SPECIES_BUILDERS.sylvamp = function(model, features)
	local bark = hex("#8C5E3C")
	local leaf = hex("#4FBF67")
	local lavender = hex("#A66BFF")
	local pink = hex("#FF8CE0")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(1.95, 2.15, 1.95),
		cf = CFrame.new(0, 1.75, 0),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- 2 grandes feuilles vertes en V autour du corps
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = sx < 0 and "WingLeafLeft" or "WingLeafRight",
			parent = features,
			size = Vector3.new(1.45, 0.24, 0.9),
			cf = CFrame.new(sx * 1.15, 2.55, 0.08) * CFrame.Angles(0, 0, math.rad(-sx * 32)),
			color = leaf,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
		-- Lanternes suspendues violettes-roses
		makePart({
			name = sx < 0 and "LanternLeft" or "LanternRight",
			parent = features,
			size = Vector3.new(0.55, 0.72, 0.55),
			cf = CFrame.new(sx * 1.48, 1.85, -0.05),
			color = pink,
			material = Enum.Material.Neon,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 3.2, -0.05)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(2.05, 1.6, 2.0),
		cf = CFrame.new(headCenter),
		color = lavender,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.44, -0.02, 0.94, 0.34, hex("#FDE68A"), hex("#2B1B4C"))

	-- Cloche florale lumineuse sur le sommet
	makePart({
		name = "FloralBell",
		parent = features,
		size = Vector3.new(1.2, 0.85, 1.2),
		cf = CFrame.new(0, 4.12, 0),
		color = pink,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- Filaments lumineux dessous
	for i = -1, 1 do
		makePart({
			name = "Filament" .. i,
			parent = features,
			size = Vector3.new(0.16, 0.7, 0.16),
			cf = CFrame.new(i * 0.4, 0.65, 0),
			color = lavender,
			material = Enum.Material.Neon,
			mutationAccent = true,
		})
	end

	return {
		body = body,
		head = head,
		height = 4.6,
		width = 3.5,
		depth = 2.8,
		headTopPos = Vector3.new(0, 1.35, 0),
		hornLeftPos = Vector3.new(-1.1, 0.55, 0),
		hornRightPos = Vector3.new(1.1, 0.55, 0),
		bodyCenter = Vector3.new(0, 1.9, 0),
	}
end

-- 11. PYROTONNERRE (Hybride T2 flora_ember_volt, CONDUCTEUR) : pin plasma massif à paratonnerres cuivre
SPECIES_BUILDERS.pyrotonnerre = function(model, features)
	local bark = hex("#8C5E3C")
	local emberRed = hex("#E84A2F")
	local flameOrg = hex("#FF8A2B")
	local voltYel = hex("#FFE14D")
	local cyanArc = hex("#3AD6FF")
	local copper = hex("#D9843B")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.75, 2.7, 2.55),
		cf = CFrame.new(0, 2.05, 0),
		color = bark,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Écailles de bois-braise & cœur solaire
	makePart({
		name = "PlasmaCore",
		parent = features,
		size = Vector3.new(1.25, 1.25, 0.5),
		cf = CFrame.new(0, 2.1, -1.15),
		color = flameOrg,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	makePart({
		name = "EmberArmor",
		parent = features,
		size = Vector3.new(2.9, 0.55, 2.65),
		cf = CFrame.new(0, 1.5, 0),
		color = emberRed,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = "Leg",
			parent = features,
			size = Vector3.new(0.85, 0.95, 1.0),
			cf = CFrame.new(sx * 0.85, 0.48, -0.05),
			color = bark,
			meshType = Enum.MeshType.Sphere,
			mutationTarget = true,
		})
		-- Feuilles dorées-cuivrées au cou
		makePart({
			name = "GoldLeaf" .. (sx < 0 and "L" or "R"),
			parent = features,
			size = Vector3.new(1.2, 0.25, 0.85),
			cf = CFrame.new(sx * 1.25, 3.15, -0.15) * CFrame.Angles(0, 0, math.rad(-sx * 24)),
			color = copper,
			material = Enum.Material.Metal,
			meshType = Enum.MeshType.Sphere,
			mutationAccent = true,
		})
		-- Anneau conducteur cyan au poignet/épaule
		makePart({
			name = "ArcRing" .. (sx < 0 and "L" or "R"),
			parent = features,
			size = Vector3.new(0.22, 0.68, 0.68),
			cf = CFrame.new(sx * 1.65, 2.0, -0.2) * CFrame.Angles(0, 0, math.rad(90)),
			color = cyanArc,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
			mutationAccent = true,
		})
		-- Grands paratonnerres cuivre + pointes plasma
		makePart({
			name = sx < 0 and "ConductorTowerLeft" or "ConductorTowerRight",
			parent = features,
			size = Vector3.new(1.9, 0.34, 0.34),
			cf = CFrame.new(sx * 1.18, 4.35, 0.05) * CFrame.Angles(0, 0, math.rad(90 - sx * 22)),
			color = copper,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			reflectance = 0.28,
			mutationAccent = true,
		})
		makePart({
			name = sx < 0 and "ConductorTipLeft" or "ConductorTipRight",
			parent = features,
			size = Vector3.new(0.58, 0.58, 0.58),
			cf = CFrame.new(sx * 1.52, 5.25, 0.05),
			color = voltYel,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 3.7, -0.15)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(2.05, 1.65, 1.95),
		cf = CFrame.new(headCenter),
		color = emberRed,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.46, 0.04, 0.94, 0.36, voltYel, hex("#2A1F1A"))

	-- Crinière de flammes
	makeWedge({
		name = "ManeFlame",
		parent = features,
		size = Vector3.new(0.9, 1.25, 0.9),
		cf = CFrame.new(0, 4.8, -0.1),
		color = flameOrg,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	-- Queue double éclair enflammé
	makePart({
		name = "DoubleBoltTail1",
		parent = features,
		size = Vector3.new(0.36, 1.25, 0.4),
		cf = CFrame.new(-0.22, 1.9, 1.6) * CFrame.Angles(math.rad(-35), 0, math.rad(12)),
		color = flameOrg,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})
	makePart({
		name = "DoubleBoltTail2",
		parent = features,
		size = Vector3.new(0.36, 1.25, 0.4),
		cf = CFrame.new(0.22, 2.1, 1.72) * CFrame.Angles(math.rad(-35), 0, math.rad(-12)),
		color = cyanArc,
		material = Enum.Material.Neon,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 5.5,
		width = 3.9,
		depth = 3.8,
		headTopPos = Vector3.new(0, 1.45, 0),
		hornLeftPos = Vector3.new(-1.52, 1.55, 0.2),
		hornRightPos = Vector3.new(1.52, 1.55, 0.2),
		bodyCenter = Vector3.new(0, 2.15, 0),
	}
end

-- 12. ASTRALYS (Hybride T2 ether_frost) : cerf-fleur astral flottant à ailes cristal & anneau planétaire
SPECIES_BUILDERS.astralys = function(model, features)
	local indigo = hex("#3F2E78")
	local lavender = hex("#A66BFF")
	local pink = hex("#FF8CE0")
	local iceBlue = hex("#6FD8FF")
	local starGold = hex("#FDE68A")
	local pearl = hex("#F4EEFF")

	local body = makePart({
		name = "Body",
		parent = model,
		size = Vector3.new(2.05, 2.5, 2.05),
		cf = CFrame.new(0, 2.15, 0),
		color = indigo,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	-- Cœur de nébuleuse chaude
	makePart({
		name = "NebulaHeart",
		parent = features,
		size = Vector3.new(0.95, 1.05, 0.55),
		cf = CFrame.new(0, 2.25, -0.88),
		color = pink,
		material = Enum.Material.Neon,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- Grandes ailes en cristaux de glace facettés (empreinte <= 3.9 studs)
	for _, sx in ipairs({ -1, 1 }) do
		makeWedge({
			name = sx < 0 and "CrystalWingUpperLeft" or "CrystalWingUpperRight",
			parent = features,
			size = Vector3.new(0.32, 1.65, 1.25),
			cf = CFrame.new(sx * 1.42, 2.95, 0.35) * CFrame.Angles(math.rad(15), math.rad(sx * 72), math.rad(-sx * 24)),
			color = iceBlue,
			material = Enum.Material.Ice,
			transparency = 0.16,
			mutationAccent = true,
		})
		makeWedge({
			name = sx < 0 and "CrystalWingLowerLeft" or "CrystalWingLowerRight",
			parent = features,
			size = Vector3.new(0.28, 1.2, 0.95),
			cf = CFrame.new(sx * 1.22, 1.85, 0.45) * CFrame.Angles(math.rad(-15), math.rad(sx * 78), math.rad(sx * 18)),
			color = lavender,
			material = Enum.Material.Glass,
			transparency = 0.2,
			mutationAccent = true,
		})
	end
	local headCenter = Vector3.new(0, 3.85, -0.1)
	local head = makePart({
		name = "Head",
		parent = model,
		size = Vector3.new(1.85, 1.55, 1.8),
		cf = CFrame.new(headCenter),
		color = pearl,
		meshType = Enum.MeshType.Sphere,
		mutationTarget = true,
	})
	addExpressiveFace(head, headCenter, 0.42, 0.04, 0.86, 0.34, lavender, indigo)

	-- Couronne cerf-fleur astrale (ramures florales dorées)
	for _, sx in ipairs({ -1, 1 }) do
		makePart({
			name = sx < 0 and "AstralAntlerLeft" or "AstralAntlerRight",
			parent = features,
			size = Vector3.new(0.24, 1.15, 0.24),
			cf = CFrame.new(sx * 0.68, 4.95, 0) * CFrame.Angles(0, 0, math.rad(-sx * 28)),
			color = starGold,
			material = Enum.Material.Neon,
			mutationAccent = true,
		})
		makePart({
			name = sx < 0 and "AstralStarLeft" or "AstralStarRight",
			parent = features,
			size = Vector3.new(0.45, 0.45, 0.45),
			cf = CFrame.new(sx * 0.95, 5.45, 0),
			color = pink,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			mutationAccent = true,
		})
	end
	-- Grand anneau planétaire doré incliné
	makePart({
		name = "PlanetaryRing",
		parent = features,
		size = Vector3.new(3.35, 0.16, 3.35),
		cf = CFrame.new(0, 2.35, 0) * CFrame.Angles(math.rad(20), 0, math.rad(-16)),
		color = starGold,
		material = Enum.Material.Neon,
		transparency = 0.35,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})
	-- Traîne comète-vapeur prismatique
	makePart({
		name = "CometTrail",
		parent = features,
		size = Vector3.new(0.85, 0.85, 1.25),
		cf = CFrame.new(0, 1.15, 1.15) * CFrame.Angles(math.rad(-25), 0, 0),
		color = iceBlue,
		material = Enum.Material.Neon,
		transparency = 0.28,
		meshType = Enum.MeshType.Sphere,
		mutationAccent = true,
	})

	return {
		body = body,
		head = head,
		height = 5.6,
		width = 3.9,
		depth = 3.6,
		headTopPos = Vector3.new(0, 1.55, 0),
		hornLeftPos = Vector3.new(-0.95, 1.6, 0.1),
		hornRightPos = Vector3.new(0.95, 1.6, 0.1),
		bodyCenter = Vector3.new(0, 2.25, 0),
	}
end

----------------------------------------------------------------------
-- Mise à l'échelle homogène autour du pivot Y = 0
----------------------------------------------------------------------

local function scaleModelAroundRoot(model: Model, rootPart: Part, scale: number)
	if math.abs(scale - 1.0) < 0.001 then
		return
	end
	local origin = rootPart.CFrame
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc ~= rootPart then
			local rel = origin:ToObjectSpace(desc.CFrame)
			local scaledPos = rel.Position * scale
			local rot = rel - rel.Position
			desc.Size = desc.Size * scale
			desc.CFrame = origin * (CFrame.new(scaledPos) * rot)
		elseif desc:IsA("Attachment") then
			desc.Position = desc.Position * scale
		end
	end
end

----------------------------------------------------------------------
-- BillboardGui compact (nom FR, taille, mutations icône+couleur, revenu/s)
----------------------------------------------------------------------

local function formatIncomeShort(coinsPerSecVal: any): string
	if coinsPerSecVal == nil then
		return ""
	end
	local bi = nil
	if type(coinsPerSecVal) == "string" then
		bi = BigInt.tryParse(coinsPerSecVal)
	elseif type(coinsPerSecVal) == "number" then
		bi = BigInt.fromNumber(math.max(0, math.floor(coinsPerSecVal)))
	elseif type(coinsPerSecVal) == "table" then
		bi = coinsPerSecVal
	end
	if not bi then
		return ""
	end
	return "+" .. BigInt.formatCompactFloor(bi) .. "/s"
end

local COMPACT_TAG_SIZE = UDim2.fromOffset(156, 45)
local DETAIL_TAG_SIZE = UDim2.fromOffset(200, 46)

local function applyBillboardDisplayMode(bb: BillboardGui, detailed: boolean)
	local label = bb:FindFirstChild("CompactCard")
	if label and label:IsA("TextLabel") then
		label.TextSize = if detailed then 20 else 16
		label.TextColor3 = if detailed then hex("FFE55B") else Color3.new(1, 1, 1)
	end
	bb.Size = if detailed then DETAIL_TAG_SIZE else COMPACT_TAG_SIZE
	bb.MaxDistance = if detailed then 48 else 52
end

function CreatureVisuals.setBillboardDetailed(model: Model, detailed: boolean)
	if not model or not model:IsA("Model") then
		return
	end
	local isDetailed = detailed == true
	model:SetAttribute("BillboardDetailed", isDetailed)
	local bb = model:FindFirstChild("CreatureTag", true)
	if bb and bb:IsA("BillboardGui") then
		applyBillboardDisplayMode(bb, isDetailed)
	end
end

function CreatureVisuals.updateBillboard(model: Model, creatureData: any, coinsPerSecStr: string?)
	local old = model:FindFirstChild("CreatureTag", true)
	if old then
		old:Destroy()
	end

	local head = model:FindFirstChild("Head")
	local adornee: BasePart? = if head and head:IsA("BasePart") then head else model.PrimaryPart
	if not adornee then
		return
	end

	local speciesId = tostring(creatureData.speciesId or model:GetAttribute("SpeciesId") or "brindille")
	local speciesDef = GameConfig.SPECIES and GameConfig.SPECIES[speciesId]
	local nameFr = if speciesDef and speciesDef.nameFr then speciesDef.nameFr else speciesId
	local sizeId = tostring(creatureData.size or model:GetAttribute("Size") or "Normal")
	local isDetailed = model:GetAttribute("BillboardDetailed") == true

	local incSource = coinsPerSecStr or creatureData.coinsPerSec or (speciesDef and speciesDef.baseCoinsPerSec)
	local incText = formatIncomeShort(incSource)

	local scale = SIZE_SCALES[sizeId] or 1.0
	local bb = Instance.new("BillboardGui")
	bb.Name = "CreatureTag"
	bb.Adornee = adornee
	bb.Size = if isDetailed then DETAIL_TAG_SIZE else COMPACT_TAG_SIZE
	bb.StudsOffsetWorldSpace = Vector3.new(0, 1.65 * scale + 1.95, 0)
	bb.SizeOffset = Vector2.new(0, if sizeId == "Titanic" then 0.14 else 0.34)
	bb.MaxDistance = if isDetailed then 48 else 52
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.ResetOnSpawn = false
	bb.Parent = adornee

	local compactCard = Instance.new("TextLabel")
	compactCard.Name = "CompactCard"
	compactCard.BackgroundTransparency = 1
	compactCard.Size = UDim2.new(1, 0, 0, 22)
	compactCard.TextColor3 = Color3.new(1, 1, 1)
	compactCard.Font = Enum.Font.FredokaOne
	compactCard.TextSize = 16
	compactCard.Text = (if speciesDef and speciesDef.isConductive then "⚡ " else "")
		.. nameFr
		.. "  ·  Niv. "
		.. tostring(creatureData.level or 1)
	compactCard.Visible = true
	compactCard.Parent = bb
	local stroke = Instance.new("UIStroke", compactCard)
	stroke.Color = hex("143250")
	stroke.Thickness = 2
	local rate = compactCard:Clone()
	rate.Name = "Rate"
	rate.Text = incText
	rate.Visible = true
	rate.TextColor3 = hex("A5FF86")
	rate.Position = UDim2.new(0, 9, 0, 20)
	rate.Parent = compactCard

	applyBillboardDisplayMode(bb, isDetailed)
end

----------------------------------------------------------------------
-- Rendu cumulable des 5 mutations (ArtDirection.md §5)
----------------------------------------------------------------------

local function restoreOriginalMaterials(model: Model)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			local origColor = desc:GetAttribute("OrigColor")
			local origMat = desc:GetAttribute("OrigMaterial")
			local origRef = desc:GetAttribute("OrigReflectance")
			if typeof(origColor) == "Color3" then
				desc.Color = origColor
			end
			if type(origMat) == "string" then
				local ok, mat = pcall(function()
					return (Enum.Material :: any)[origMat]
				end)
				if ok and mat then
					desc.Material = mat
				end
			end
			if type(origRef) == "number" then
				desc.Reflectance = origRef
			end
		end
	end
end

function CreatureVisuals.getDominantMutation(mutations: { string }?): string?
	if not mutations then
		return nil
	end
	for i = #GameConfig.MUTATION_ORDER, 1, -1 do
		local id = GameConfig.MUTATION_ORDER[i]
		if table.find(mutations, id) then
			return id
		end
	end
	return nil
end

function CreatureVisuals.applyMutationsVisual(model: Model, mutations: { string }, reducedMotion: boolean?)
	local isReduced = reducedMotion == true

	local oldFolder = model:FindFirstChild("MutationVisuals")
	if oldFolder then
		oldFolder:Destroy()
	end
	local oldHighlight = model:FindFirstChild("MutationHighlight")
	if oldHighlight then
		oldHighlight:Destroy()
	end
	-- Nettoie tout ParticleEmitter de mutation residuel sur les attachments
	for _, desc in ipairs(model:GetDescendants()) do
		if
			desc:IsA("ParticleEmitter")
			and (
				desc.Name == "FrozenFlakes"
				or desc.Name == "GalaxyDust"
				or desc.Name == "VoidOrbs"
				or desc.Name == "ElectricSparks"
				or desc.Name == "GoldenSparkles"
			)
		then
			desc:Destroy()
		end
	end

	restoreOriginalMaterials(model)

	local has: { [string]: boolean } = {}
	local count = 0
	if type(mutations) == "table" then
		for _, m in ipairs(mutations) do
			if MUTATION_META[m] and not has[m] then
				has[m] = true
				count += 1
			end
		end
	end

	local dominantSurface = if count > 0 then CreatureVisuals.getDominantMutation(mutations) else nil
	model:SetAttribute("SurfaceMutation", dominantSurface)
	model:SetAttribute("HasGalaxy", has.Galaxy == true)
	if count == 0 then
		return
	end

	local rootPart = model.PrimaryPart or model:FindFirstChild("RootPart")
	local body = model:FindFirstChild("Body")
	local head = model:FindFirstChild("Head")
	if not (rootPart and rootPart:IsA("BasePart")) then
		return
	end

	local sizeId = tostring(model:GetAttribute("Size") or "Normal")
	local scale = SIZE_SCALES[sizeId] or 1.0

	local bounds = model:GetAttribute("VisualSize") :: Vector3
	local height = bounds.Y
	local origin = rootPart.CFrame
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			local preserveFace = desc:GetAttribute("PreserveFace") == true
			if preserveFace then
				-- Garantie lisibilité des yeux sur corps sombre Void / Galaxy
				if (has.Void or has.Galaxy) and (desc.Name == "EyeLeft" or desc.Name == "EyeRight") then
					desc.Material = Enum.Material.Neon
					desc.Color = if has.Void then hex("#FFF7CC") else hex("#B8F2FF")
				end
			else
				local isTarget = desc:GetAttribute("MutationTarget") == true
				local isAccent = desc:GetAttribute("MutationAccent") == true

				if dominantSurface == "Void" then
					if isTarget then
						desc.Color = hex("#1E1033")
						desc.Material = Enum.Material.SmoothPlastic
						desc.Reflectance = 0.05
					elseif isAccent and has.Golden then
						-- Harmonie or sur néant
						desc.Color = hex("#F5C542")
						desc.Material = Enum.Material.Metal
						desc.Reflectance = 0.28
					elseif isAccent and has.Galaxy then
						desc.Color = hex("#A66BFF")
						desc.Material = Enum.Material.Neon
					end
				elseif dominantSurface == "Galaxy" then
					if isTarget then
						desc.Color = hex("#2B1C54")
						desc.Material = Enum.Material.SmoothPlastic
						desc.Reflectance = 0.08
					elseif isAccent and has.Golden then
						-- Harmonie or sur nuit stellaire
						desc.Color = hex("#F5C542")
						desc.Material = Enum.Material.Metal
						desc.Reflectance = 0.28
					elseif isAccent then
						desc.Color = hex("#A66BFF")
					end
				elseif dominantSurface == "Electric" then
					if isTarget or isAccent then
						desc.Color = if isAccent then hex("#FFE927") else hex("#0789FA")
					end
				elseif dominantSurface == "Golden" then
					if isTarget then
						desc.Color = hex("#F5C542")
						desc.Material = Enum.Material.Metal
						desc.Reflectance = 0.25
					elseif isAccent then
						desc.Color = hex("#D49B2A")
						desc.Material = Enum.Material.Metal
						desc.Reflectance = 0.2
					end
				elseif dominantSurface == "Frozen" then
					if isTarget then
						desc.Color = desc.Color:Lerp(hex("#8CE4FF"), 0.58)
						desc.Material = Enum.Material.Ice
						desc.Reflectance = 0.14
					elseif isAccent then
						desc.Color = desc.Color:Lerp(hex("#8CE4FF"), 0.28)
					end
				end
			end
		end
	end

	-- 2. Canal Contour Highlight : priorité Void > Electric > Golden
	if has.Void or has.Electric or has.Golden then
		local hl = Instance.new("Highlight")
		hl.Name = "MutationHighlight"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		if has.Void then
			hl.OutlineColor = hex("#D98CFF")
			hl.FillColor = hex("#522B7A")
			hl.FillTransparency = 0.88
			hl.OutlineTransparency = 0.05
		elseif has.Electric then
			hl.OutlineColor = hex("#FFE14D")
			hl.FillColor = hex("#3AD6FF")
			hl.FillTransparency = 0.92
			hl.OutlineTransparency = 0.1
		else
			hl.OutlineColor = hex("#FFF2B2")
			hl.FillColor = hex("#F5C542")
			hl.FillTransparency = 0.92
			hl.OutlineTransparency = 0.15
		end
		hl.Parent = model
	end

	-- 3. Canal Accessoires géométriques empilables (ancres dédiées sans collision)
	local mutFolder = Instance.new("Folder")
	mutFolder.Name = "MutationVisuals"
	mutFolder.Parent = model

	local headAtt = if head then head:FindFirstChild("HeadAttachment") :: Attachment? else nil
	local hornL = if head then head:FindFirstChild("HornLeftAttachment") :: Attachment? else nil
	local hornR = if head then head:FindFirstChild("HornRightAttachment") :: Attachment? else nil
	local bodyAtt = if body then body:FindFirstChild("BodyAttachment") :: Attachment? else nil
	local rootAtt = rootPart:FindFirstChild("RootAttachment") :: Attachment?

	local ratePerEmitter = if isReduced then 0 else math.max(2, math.min(6, math.floor(16 / count)))

	-- GOLDEN : couronne-étoile dorée flottante au-dessus de HeadAttachment
	if has.Golden and headAtt then
		local top = height + (if model:GetAttribute("SpeciesId")=="pinflamme" then 0.58*scale else 0)
		local crownCenter = rootPart.Position + Vector3.new(0, top + 0.12 * scale, 0)
		local crownRing = makePart({
			name = "GoldenCrownRing",
			parent = mutFolder,
			size = Vector3.new(1.18 * scale, 0.32 * scale, 1.18 * scale),
			cf = CFrame.new(crownCenter),
			color = hex("#F5C542"),
			material = Enum.Material.Metal,
			reflectance = 0.3,
			meshType = Enum.MeshType.Sphere,
			castShadow = false,
		})
		for i = -1, 1 do
			local tip = if i == 0 then 0.4 else 0.31
			makePart({
				name = "GoldenCrownStar",
				parent = mutFolder,
				size = Vector3.new(tip, tip, tip) * scale,
				cf = origin * CFrame.new(i * 0.42 * scale, top + 0.29 * scale, 0) * CFrame.Angles(0, 0, math.pi / 4),
				color = if i == 0 then hex("#FFBA10") else hex("#FFF082"),
				material = Enum.Material.Neon,
				castShadow = false,
			})
		end
		if ratePerEmitter > 0 then
			local pe = Instance.new("ParticleEmitter")
			pe.Name = "GoldenSparkles"
			pe.Color = ColorSequence.new(hex("#FFF2B2"), hex("#F5C542"))
			pe.Size =
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16 * scale), NumberSequenceKeypoint.new(1, 0) })
			pe.Lifetime = NumberRange.new(0.9, 1.3)
			pe.Rate = ratePerEmitter
			pe.Speed = NumberRange.new(0.8, 1.6)
			pe.SpreadAngle = Vector2.new(35, 35)
			pe.LightEmission = 0.7
			pe.Parent = crownRing
		end
	end

	if has.Frozen then
		local function crystal(cf: CFrame, length: number, width: number)
			for _, side in { -1, 1 } do
				makeWedge({
					name = "FrozenFootCrystal",
					parent = mutFolder,
					size = Vector3.new(width * 1.25, length, width) * scale,
					cf = cf
						* CFrame.new(side * width * scale / 2, length * scale / 2, 0)
						* CFrame.Angles(0, -side * math.pi / 2, 0),
					color = if side < 0 then hex("#269BE6") else hex("#88EDFF"),
					material = Enum.Material.Ice,
					transparency = 0.06,
				})
			end
		end
		for _, side in { -1, 1 } do
			local foot = origin * CFrame.new(side * bounds.X * 0.36, 0, -0.1 * bounds.Z)
			crystal(foot * CFrame.Angles(0, 0, -side * 0.22), 1.09, 0.34)
			crystal(foot * CFrame.Angles(0, 0, -side * 0.86), 0.94, 0.26)
			local wing = origin * CFrame.new(side * bounds.X * 0.23, height * 0.21, 0.09 * bounds.Z)
			crystal(wing * CFrame.Angles(0, 0, -side * 0.69), 1.83, 0.38)
		end
		if ratePerEmitter > 0 and rootAtt then
			local frozenEmitterPart = makePart({
				name = "FrozenEmitterAnchor",
				parent = mutFolder,
				size = Vector3.new(0.2, 0.2, 0.2),
				cf = CFrame.new(rootAtt.WorldPosition),
				color = hex("#6FD8FF"),
				transparency = 1,
				castShadow = false,
			})
			local pe = Instance.new("ParticleEmitter")
			pe.Name = "FrozenFlakes"
			pe.Color = ColorSequence.new(hex("#EDF8FF"), hex("#6FD8FF"))
			pe.Size = NumberSequence.new(0.14 * scale, 0.04 * scale)
			pe.Lifetime = NumberRange.new(1.0, 1.5)
			pe.Rate = ratePerEmitter
			pe.Speed = NumberRange.new(0.4, 1.1)
			pe.SpreadAngle = Vector2.new(80, 80)
			pe.LightEmission = 0.35
			pe.Parent = frozenEmitterPart
		end
	end

	-- Les deux éclairs restent visibles en ViewportFrame, qui ne rend pas les Beam.
	if has.Electric and hornL and hornR then
		for idx, side in { -1, 1 } do
			local arcBase = origin * CFrame.new(side * bounds.X * 0.52, height * 0.54, 0)
			local ring = makePart({
				name = "ElectricHornCoil" .. idx,
				parent = mutFolder,
				size = Vector3.new(0.46 * scale, 0.14 * scale, 0.46 * scale),
				cf = arcBase,
				color = hex("#FFE14D"),
				material = Enum.Material.Neon,
				meshType = Enum.MeshType.Sphere,
				castShadow = false,
			})
			if ratePerEmitter > 0 and idx == 1 then
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "ElectricSparks"
				pe.Color = ColorSequence.new(hex("#FFE14D"), hex("#3AD6FF"))
				pe.Size = NumberSequence.new(0.15 * scale, 0)
				pe.Lifetime = NumberRange.new(0.25, 0.45)
				pe.Rate = ratePerEmitter
				pe.Speed = NumberRange.new(1.5, 3.0)
				pe.SpreadAngle = Vector2.new(180, 180)
				pe.LightEmission = 1
				pe.Parent = ring
			end
			local points = {
				Vector3.new(0, 0, 0),
				Vector3.new(side * 0.64, 0.86, 0),
				Vector3.new(side * 0.13, 0.73, 0),
				Vector3.new(side * 0.64, 1.46, 0),
			}
			for i = 1, 3 do
				local a = arcBase:PointToWorldSpace(points[i] * scale)
				local b = arcBase:PointToWorldSpace(points[i + 1] * scale)
				makePart({
					name = "ElectricZigzag" .. ((idx - 1) * 3 + i),
					parent = mutFolder,
					size = Vector3.new(0.14 * scale, 0.21 * scale, (a - b).Magnitude + 0.1 * scale),
					cf = CFrame.lookAt((a + b) * 0.5, b),
					color = if i == 2 then hex("#12A8FF") else hex("#FFCE00"),
					material = Enum.Material.Neon,
					castShadow = false,
				})
			end
		end

		local arc = Instance.new("Beam")
		arc.Name = "ElectricHornArc"
		arc.Attachment0 = hornL
		arc.Attachment1 = hornR
		arc.Color = ColorSequence.new(hex("#FFE14D"), hex("#3AD6FF"))
		arc.Width0 = 0.14 * scale
		arc.Width1 = 0.14 * scale
		arc.CurveSize0 = 0.45 * scale
		arc.CurveSize1 = -0.45 * scale
		arc.FaceCamera = true
		arc.LightEmission = 1
		arc.Transparency = NumberSequence.new(0.62)
		arc.TextureSpeed = if isReduced then 0 else 2.2
		arc.Parent = mutFolder
	end

	if has.Galaxy and bodyAtt then
		local core = origin * CFrame.new(0, height * 0.255, -bounds.Z * 0.46)
		local radius = math.min(0.108 * height, 0.175 * bounds.X)
		local function disc(name: string, diameter: number, offset: number, color: string, material: Enum.Material)
			makePart({
				name = name,
				parent = mutFolder,
				cf = core * CFrame.new(0, 0, offset * radius),
				size = Vector3.new(diameter, diameter, 0.28) * radius,
				color = hex(color),
				material = material,
				meshType = Enum.MeshType.Sphere,
				castShadow = false,
			})
		end
		disc("GalaxyCorona", 2.4, 0, "#953BFF", Enum.Material.Neon)
		disc("GalaxyHorizon", 2.12, -0.05, "#FFAFDA", Enum.Material.Neon)
		disc("GalaxyCore", 1.76, -0.11, "#060219", Enum.Material.SmoothPlastic)
		local orbit = core * CFrame.Angles(-0.075, 0, -0.24)
		mutFolder:SetAttribute("OrbitPivot", origin:ToObjectSpace(orbit))
		for i = 0, 15 do
			local a = math.pi * i / 8
			local cf = orbit
				* CFrame.new(1.87 * math.cos(a) * radius, 0, 1.87 * math.sin(a) * radius)
				* CFrame.Angles(0, -a, 0)
			makePart({
				name = "GalaxyOrbitalSeg" .. i,
				parent = mutFolder,
				size = Vector3.new(0.27, 0.18, 0.8) * radius,
				cf = cf,
				color = if i < 8 then hex("#8B4EFF") elseif i < 12 then hex("#FF64B1") else hex("#6FEEFF"),
				material = Enum.Material.Neon,
				castShadow = false,
			})
		end
		for i = 0, 3 do
			local x = (if i % 2 == 0 then -1 else 1) * (0.55 + i * 0.05)
			makePart({
				name = "GalaxyStar" .. i,
				parent = mutFolder,
				size = Vector3.one * (0.21 * scale),
				cf = origin
					* CFrame.new(x * bounds.X, (0.32 + i * 0.14) * height, 0)
					* CFrame.Angles(0, 0, math.pi / 4),
				color = hex("#FFCB6A"),
				material = Enum.Material.Neon,
				castShadow = false,
			})
		end
		if ratePerEmitter > 0 then
			local galaxyEmitterPart = makePart({
				name = "GalaxyEmitterAnchor",
				parent = mutFolder,
				size = Vector3.new(0.2, 0.2, 0.2),
				cf = CFrame.new(bodyAtt.WorldPosition),
				color = hex("#A66BFF"),
				transparency = 1,
				castShadow = false,
			})
			local pe = Instance.new("ParticleEmitter")
			pe.Name = "GalaxyDust"
			pe.Color = ColorSequence.new(hex("#A66BFF"), hex("#FDE68A"))
			pe.Size = NumberSequence.new(0.14 * scale, 0)
			pe.Lifetime = NumberRange.new(1.1, 1.8)
			pe.Rate = ratePerEmitter
			pe.Speed = NumberRange.new(0.4, 0.9)
			pe.SpreadAngle = Vector2.new(120, 120)
			pe.LightEmission = 0.85
			pe.Parent = galaxyEmitterPart
		end
	end

	if has.Void then
		local function eclipse(name: string, cf: CFrame, size: Vector3, color: string, opacity: number)
			makePart({
				name = name,
				parent = mutFolder,
				cf = cf,
				size = size,
				color = hex(color),
				material = if opacity == 1 then Enum.Material.SmoothPlastic else Enum.Material.Neon,
				transparency = 1 - opacity,
				meshType = Enum.MeshType.Sphere,
				castShadow = false,
			})
		end
		local ring = origin * CFrame.new(0, 0.07 * scale, 0)
		eclipse("VoidOuterGlow", ring, Vector3.new(3.1, 0.085, 3.1) * scale, "#48EBFF", 0.86)
		eclipse(
			"VoidBaseCore",
			ring * CFrame.new(0, 0.04 * scale, 0),
			Vector3.new(2.84, 0.09, 2.84) * scale,
			"#120932",
			1
		)
		local diameter = math.min(4.05 * scale, math.max(bounds.X * 1.26, height * 0.93))
		local halo = origin * CFrame.new(0, height * 0.54, bounds.Z * 0.37)
		eclipse("VoidEclipseDisc", halo, Vector3.new(diameter, diameter, 0.13 * scale), "#08061C", 1)
		eclipse(
			"VoidEclipseRim",
			halo * CFrame.new(0, 0, 0.065 * scale),
			Vector3.new(diameter * 1.05, diameter * 1.05, 0.06 * scale),
			"#CB66FF",
			0.98
		)
		eclipse(
			"VoidCorona",
			halo * CFrame.new(0, 0, 0.09 * scale),
			Vector3.new(diameter * 1.13, diameter * 1.13, 0.04 * scale),
			"#367BFF",
			0.46
		)
		local belt = halo * CFrame.Angles(0, 0, 0.32)
		for i = 0, 11 do
			local angle = i * math.pi / 6
			local cf = halo * CFrame.Angles(0, 0, angle) * CFrame.new(0, diameter * 0.555, 0)
			local f = if i % 3 == 0 then 1.25 else 0.7
			eclipse(
				"VoidRay",
				cf,
				Vector3.new(0.115, 0.71, 0.105) * scale * f,
				if i % 3 == 0 then "#FED966" else "#5DB4FF",
				0.9
			)
		end
		eclipse(
			"VoidBelt",
			belt * CFrame.new(0, 0, -0.13 * scale),
			Vector3.new(diameter * 1.42, 0.11 * scale, 0.13 * scale),
			"#86F8FF",
			0.94
		)
		eclipse(
			"VoidBeltGlow",
			belt * CFrame.new(0, 0, -0.09 * scale),
			Vector3.new(diameter * 1.52, 0.26 * scale, 0.13 * scale),
			"#AC71FF",
			0.62
		)
		for _, side in { -1, 1 } do
			for i = 0, 2 do
				local dist = math.min(1.87 * scale, diameter * (0.46 + i * 0.047))
				local cf = origin * CFrame.new(side * dist, height * (0.32 + i * 0.23), 0.17 * bounds.Z)
				local w = if i == 1 then 0.34 else 0.23
				makePart({
					name = "VoidShard",
					parent = mutFolder,
					cf = cf * CFrame.Angles(0, 0, math.pi / 4),
					size = Vector3.new(w, w, w) * scale,
					color = if i == 1 then hex("#FFBA3E") else hex("#4CEAFF"),
					material = Enum.Material.Neon,
					castShadow = false,
				})
			end
		end
		if ratePerEmitter > 0 and rootAtt then
			local voidEmitterPart = makePart({
				name = "VoidEmitterAnchor",
				parent = mutFolder,
				size = Vector3.new(0.2, 0.2, 0.2),
				cf = CFrame.new(rootAtt.WorldPosition),
				color = hex("#522B7A"),
				transparency = 1,
				castShadow = false,
			})
			local pe = Instance.new("ParticleEmitter")
			pe.Name = "VoidOrbs"
			pe.Color = ColorSequence.new(hex("#522B7A"), hex("#D98CFF"))
			pe.Size = NumberSequence.new(0.18 * scale, 0.04 * scale)
			pe.Lifetime = NumberRange.new(1.2, 1.8)
			pe.Rate = math.max(2, ratePerEmitter - 1)
			pe.Speed = NumberRange.new(0.6, 1.2)
			pe.SpreadAngle = Vector2.new(35, 35)
			pe.LightEmission = 0.6
			pe.Parent = voidEmitterPart
		end
	end
end

----------------------------------------------------------------------
-- Création du modèle complet d'une créature
----------------------------------------------------------------------

-- Volumes des GLB en studs pour les accessoires et le cadrage. X et Z restent sous 6,5 en Titanic.
local meshSizes: { [string]: Vector3 } = {
	brindille = Vector3.new(1.95, 3.65, 2.4),
	braison = Vector3.new(2.42, 3.95, 2.7),
	pinflamme = Vector3.new(2.97, 4.25, 3.9),
	voltine = Vector3.new(3.24, 3.9, 3.3),
	givreau = Vector3.new(2.85, 3.35, 3.9),
	ferroc = Vector3.new(2.7, 4.2, 1.8),
	lumelle = Vector3.new(3.21, 3.98, 2.99),
	foudroche = Vector3.new(2.83, 3.8, 3.9),
	vapeurix = Vector3.new(2.78, 3.8, 3.9),
	sylvamp = Vector3.new(2.5, 4.3, 1.94),
	pyrotonnerre = Vector3.new(2.74, 4.9, 3.28),
	astralys = Vector3.new(3.9, 5.1, 2),
}

function CreatureVisuals.createCreatureModel(creatureData: any): Model
	local speciesId = tostring(creatureData.speciesId or "brindille")
	local sizeId = tostring(creatureData.size or "Normal")
	local scale = SIZE_SCALES[sizeId] or 1.0
	local speciesDef = GameConfig.SPECIES and GameConfig.SPECIES[speciesId]

	local model = Instance.new("Model")
	model.Name = speciesId

	local rootPart = Instance.new("Part")
	rootPart.Name = "RootPart"
	rootPart.Size = Vector3.new(1, 0.2, 1)
	rootPart.CFrame = CFrame.new(0, 0, 0)
	rootPart.Transparency = 1
	rootPart.Anchored = true
	rootPart.CanCollide = false
	rootPart.CanQuery = false
	rootPart.CanTouch = false
	rootPart.CastShadow = false
	rootPart.Parent = model
	model.PrimaryPart = rootPart

	makeAttachment("RootAttachment", rootPart, Vector3.new(0, 0, 0))

	local features = Instance.new("Folder")
	features.Name = "Features"
	features.Parent = model

	local builder = SPECIES_BUILDERS[speciesId] or SPECIES_BUILDERS.brindille
	local built = builder(model, features)

	-- Les 4 autres attachments contractuels sur Body et Head
	makeAttachment("BodyAttachment", built.body, Vector3.new(0, 0, 0))
	makeAttachment("HeadAttachment", built.head, built.headTopPos)
	makeAttachment("HornLeftAttachment", built.head, built.hornLeftPos)
	makeAttachment("HornRightAttachment", built.head, built.hornRightPos)

	-- Hitbox transparente pour clic/toucher fiable (y compris en Tiny et Titanic)
	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Size = Vector3.new(built.width, built.height, built.depth)
	hitbox.CFrame = CFrame.new(0, built.height * 0.5, 0)
	hitbox.Transparency = 1
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanQuery = true
	hitbox.CanTouch = false
	hitbox.CastShadow = false
	hitbox.Parent = model

	-- Attributs de sélection et d'identification
	local creatureId = tostring(creatureData.id or "")
	local ownerUserId = tonumber(creatureData.ownerUserId) or 0
	model:SetAttribute("SpeciesId", speciesId)
	model:SetAttribute("VisualSize", (meshSizes[speciesId] or meshSizes.brindille)*scale)
	model:SetAttribute("Size", sizeId)
	model:SetAttribute("Generation", tonumber(creatureData.generation) or 1)
	model:SetAttribute("IsConductive", (speciesDef and speciesDef.isConductive == true) or false)
	if creatureId ~= "" then
		model:SetAttribute("CreatureId", creatureId)
		hitbox:SetAttribute("CreatureId", creatureId)
	end
	if ownerUserId ~= 0 then
		model:SetAttribute("OwnerUserId", ownerUserId)
		hitbox:SetAttribute("OwnerUserId", ownerUserId)
	end
	hitbox:SetAttribute("SpeciesId", speciesId)
	hitbox:SetAttribute("WorldAction", "InspectCreature")

	local cd = Instance.new("ClickDetector")
	cd.Name = "ClickDetector"
	cd.MaxActivationDistance = 52
	cd.Parent = hitbox

	-- Applique l'échelle de taille (Tiny 0.72 / Normal 1.0 / Titanic 1.55)
	scaleModelAroundRoot(model, rootPart, scale)

	-- Garantit une hitbox cliquable/tactile confortable même pour Tiny
	hitbox.Size = Vector3.new(
		math.max(hitbox.Size.X, 3.2),
		math.max(hitbox.Size.Y, 3.2),
		math.max(hitbox.Size.Z, 3.2)
	)
	hitbox.CFrame = CFrame.new(0, hitbox.Size.Y * 0.5, 0)

	-- Applique les mutations cumulables
	CreatureVisuals.applyMutationsVisual(model, creatureData.mutations or {}, creatureData.reducedMotion == true)

	-- Étiquette BillboardGui compacte
	CreatureVisuals.updateBillboard(model, creatureData, creatureData.coinsPerSec)

	return model
end

----------------------------------------------------------------------
-- Modèles d'œufs stylisés (egg_meadow, egg_storm, egg_abyss)
----------------------------------------------------------------------

function CreatureVisuals.createEggModel(eggId: string, arcCharged: boolean?): Model
	local id = tostring(eggId or "egg_meadow")
	local model = Instance.new("Model")
	model.Name = id
	model:SetAttribute("EggId", id)
	model:SetAttribute("ArcCharged", arcCharged == true)

	local rootPart = Instance.new("Part")
	rootPart.Name = "RootPart"
	rootPart.Size = Vector3.new(1.6, 0.2, 1.6)
	rootPart.CFrame = CFrame.new(0, 0, 0)
	rootPart.Transparency = 1
	rootPart.Anchored = true
	rootPart.CanCollide = false
	rootPart.CanQuery = false
	rootPart.CastShadow = false
	rootPart.Parent = model
	model.PrimaryPart = rootPart
	makeAttachment("RootAttachment", rootPart, Vector3.new(0, 0, 0))

	local shellColor = hex("#F4EDE0")
	local shellMat = Enum.Material.SmoothPlastic
	local crackColor = hex("#FFD447")
	local pawColor = hex("#68C76E")
	if id == "egg_storm" then
		shellColor = hex("#2A3347")
		crackColor = hex("#3AD6FF")
		pawColor = hex("#FFE14D")
	elseif id == "egg_abyss" then
		shellColor = hex("#545B69")
		shellMat = Enum.Material.Slate
		crackColor = hex("#FF8CE0")
		pawColor = hex("#A66BFF")
	end

	-- Coque héroïque (~2.3 x 2.9 x 2.3, hauteur totale ~3.2 studs)
	local shell = makePart({
		name = "Shell",
		parent = model,
		size = Vector3.new(2.3, 2.9, 2.3),
		cf = CFrame.new(0, 1.5, 0),
		color = shellColor,
		material = shellMat,
		meshType = Enum.MeshType.Sphere,
	})
	makeAttachment("BodyAttachment", shell, Vector3.new(0, 0, 0))

	-- Petite fissure lumineuse en silhouette d'œuf fendu sur la face avant (-Z)
	makePart({
		name = "EggCrack1",
		parent = model,
		size = Vector3.new(0.55, 0.1, 0.12),
		cf = CFrame.new(-0.22, 1.72, -1.09) * CFrame.Angles(0, math.rad(12), math.rad(28)),
		color = crackColor,
		material = Enum.Material.Neon,
		castShadow = false,
	})
	makePart({
		name = "EggCrack2",
		parent = model,
		size = Vector3.new(0.52, 0.1, 0.12),
		cf = CFrame.new(0.18, 1.66, -1.11) * CFrame.Angles(0, math.rad(-10), math.rad(-32)),
		color = crackColor,
		material = Enum.Material.Neon,
		castShadow = false,
	})
	makePart({
		name = "EggCrack3",
		parent = model,
		size = Vector3.new(0.42, 0.09, 0.12),
		cf = CFrame.new(0.5, 1.78, -1.02) * CFrame.Angles(0, math.rad(-26), math.rad(22)),
		color = crackColor,
		material = Enum.Material.Neon,
		castShadow = false,
	})

	-- Petite patte / bourgeon animable dépassant sous la coquille quand l'œuf est prêt (masquée par défaut)
	local peekingPaw = makePart({
		name = "PeekingPaw",
		parent = model,
		size = Vector3.new(0.52, 0.36, 0.62),
		cf = CFrame.new(0.46, 0.52, -0.84) * CFrame.Angles(0, math.rad(-18), math.rad(10)),
		color = pawColor,
		meshType = Enum.MeshType.Sphere,
		transparency = 1,
		castShadow = false,
	})
	peekingPaw:SetAttribute("OrigTransparency", 0)

	if id == "egg_meadow" then
		for i, pos in { Vector3.new(-0.45, 1.96, -0.99), Vector3.new(0.23, 2.26, -0.93), Vector3.new(0.56, 1.84, -0.96) } do
			local size = if i == 2 then 0.57 else 0.34
			makePart({
				name = "SeedSpot" .. i,
				parent = model,
				size = Vector3.new(size, size, size * 0.6),
				cf = CFrame.lookAt(pos, Vector3.new(0, 1.5, 0)),
				color = hex("#45BB72"),
				meshType = Enum.MeshType.Sphere,
			})
		end
		-- Base mousse verte + veine ambre + pousse fraîche au sommet
		makePart({
			name = "MossBase",
			parent = model,
			size = Vector3.new(2.38, 0.88, 2.38),
			cf = CFrame.new(0, 0.78, 0),
			color = hex("#4FBF67"),
			meshType = Enum.MeshType.Sphere,
		})
		makePart({
			name = "EmberVein",
			parent = model,
			size = Vector3.new(2.34, 0.26, 2.34),
			cf = CFrame.new(0, 1.56, 0) * CFrame.Angles(math.rad(12), 0, math.rad(-10)),
			color = hex("#FF8A2B"),
			material = Enum.Material.Neon,
			meshType = Enum.MeshType.Sphere,
		})
		makePart({
			name = "SproutLeaf",
			parent = model,
			size = Vector3.new(0.88, 0.18, 0.48),
			cf = CFrame.new(0.34, 3.06, 0) * CFrame.Angles(0, 0, math.rad(28)),
			color = hex("#A3E65E"),
			meshType = Enum.MeshType.Sphere,
		})
		makePart({
			name = "SproutLeaf2",
			parent = model,
			size = Vector3.new(0.76, 0.16, 0.42),
			cf = CFrame.new(-0.3, 3.02, 0) * CFrame.Angles(0, 0, math.rad(-32)),
			color = hex("#4FBF67"),
			meshType = Enum.MeshType.Sphere,
		})
	elseif id == "egg_storm" then
		-- Anneau conducteur cuivre + zigzag jaune + 4 cristaux de glace en bas
		makePart({
			name = "CopperBand",
			parent = model,
			size = Vector3.new(2.44, 0.34, 2.44),
			cf = CFrame.new(0, 1.58, 0),
			color = hex("#D9843B"),
			material = Enum.Material.Metal,
			reflectance = 0.25,
			meshType = Enum.MeshType.Sphere,
		})
		makePart({
			name = "VoltRing",
			parent = model,
			size = Vector3.new(2.38, 0.18, 2.38),
			cf = CFrame.new(0, 2.02, 0) * CFrame.Angles(math.rad(16), 0, math.rad(16)),
			color = hex("#FFE14D"),
			material = Enum.Material.Neon,
			meshType = Enum.MeshType.Sphere,
		})
		for i = 0, 3 do
			local a = math.rad(i * 90 + 45)
			makeWedge({
				name = "IceShard" .. i,
				parent = model,
				size = Vector3.new(0.38, 0.86, 0.48),
				cf = CFrame.new(math.cos(a) * 1.08, 0.54, math.sin(a) * 1.08) * CFrame.Angles(0, -a, math.rad(18)),
				color = hex("#6FD8FF"),
				material = Enum.Material.Ice,
				transparency = 0.18,
			})
		end
	else
		-- egg_abyss : arêtes cuivre + cœur lavande-rose + anneau orbital doré
		makePart({
			name = "AbyssCore",
			parent = model,
			size = Vector3.new(1.02, 1.14, 2.42),
			cf = CFrame.new(0, 1.56, 0),
			color = hex("#A66BFF"),
			material = Enum.Material.Neon,
			meshType = Enum.MeshType.Sphere,
		})
		makePart({
			name = "CopperRidge",
			parent = model,
			size = Vector3.new(2.46, 0.3, 0.38),
			cf = CFrame.new(0, 1.56, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = hex("#D47A3A"),
			material = Enum.Material.Metal,
			reflectance = 0.25,
		})
		makePart({
			name = "OrbitalRing",
			parent = model,
			size = Vector3.new(2.96, 0.14, 2.96),
			cf = CFrame.new(0, 1.66, 0) * CFrame.Angles(math.rad(22), 0, math.rad(-18)),
			color = hex("#FDE68A"),
			material = Enum.Material.Neon,
			transparency = 0.25,
			meshType = Enum.MeshType.Sphere,
		})
	end

	-- Marque de charge électrique directement sur la coque (anneaux + éclairs épousant l'œuf, sans gros panneau)
	if arcCharged == true then
		local ringR = 1.38
		for i = 0, 7 do
			local a = math.rad(i * 45)
			makePart({
				name = "ArcChargeHalo" .. i,
				parent = model,
				size = Vector3.new(0.11, 0.11, 0.68),
				cf = CFrame.new(math.cos(a) * ringR, 1.52, math.sin(a) * ringR) * CFrame.Angles(0, -a, math.rad(14)),
				color = if i % 2 == 0 then hex("#3AD6FF") else hex("#FFE14D"),
				material = Enum.Material.Neon,
				castShadow = false,
			})
		end
		-- 3 éclairs néon épousant les flancs de la coque
		for bIdx = 1, 3 do
			local ang = math.rad((bIdx - 1) * 120 + 25)
			local bx = math.cos(ang) * 1.18
			local bz = math.sin(ang) * 1.18
			makePart({
				name = "ArcShellBolt" .. tostring(bIdx),
				parent = model,
				size = Vector3.new(0.1, 0.85, 0.1),
				cf = CFrame.new(bx, 1.65, bz) * CFrame.Angles(math.rad(18), -ang, math.rad(24)),
				color = if bIdx % 2 == 1 then hex("#FFE14D") else hex("#3AD6FF"),
				material = Enum.Material.Neon,
				castShadow = false,
			})
		end

		-- Tout petit badge discret décalé sur le côté (ne masque jamais l'œuf)
		local bb = Instance.new("BillboardGui")
		bb.Name = "ArcChargedBadge"
		bb.Adornee = shell
		bb.Size = UDim2.fromOffset(92, 22)
		bb.StudsOffsetWorldSpace = Vector3.new(1.15, 0.95, 0)
		bb.MaxDistance = 26
		bb.LightInfluence = 0
		bb.Parent = shell

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(16, 26, 46)
		lbl.BackgroundTransparency = 0.15
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = "⚡ Chargé"
		lbl.TextColor3 = hex("#FFE14D")
		lbl.TextSize = 12
		lbl.Parent = bb

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 7)
		c.Parent = lbl
		local st = Instance.new("UIStroke")
		st.Color = hex("#3AD6FF")
		st.Thickness = 1.4
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = lbl
	end

	-- Hitbox cliquable/tactile généreuse
	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Size = Vector3.new(3.4, 3.6, 3.4)
	hitbox.CFrame = CFrame.new(0, 1.8, 0)
	hitbox.Transparency = 1
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanQuery = true
	hitbox.CastShadow = false
	hitbox:SetAttribute("EggId", id)
	hitbox:SetAttribute("WorldAction", "HatchEgg")
	hitbox.Parent = model

	local cd = Instance.new("ClickDetector")
	cd.MaxActivationDistance = 42
	cd.Parent = hitbox

	return model
end

return CreatureVisuals
